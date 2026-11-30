load_chap_weights <- function(model, checkpoint_path, device = NULL) {
  if (!file.exists(checkpoint_path)) {
    stop("Checkpoint not found: ", checkpoint_path)
  }

  ext <- tolower(tools::file_ext(checkpoint_path))

  if (ext != "rds") stop("Unsupported checkpoint extension: .", ext, " (use .rds)")
  arr_state <- readRDS(checkpoint_path)

  if (is.list(arr_state) && !is.null(arr_state$model)) {
    arr_state <- arr_state$model
  }
  if (is.list(arr_state) && !is.null(arr_state$state_dict)) {
    arr_state <- arr_state$state_dict
  }
  if (is.list(arr_state) && !is.null(arr_state$model_state_dict)) {
    arr_state <- arr_state$model_state_dict
  }

  model_keys <- names(model$state_dict())

  alt_keys <- function(k) {
    c(
      k,
      sub("_l1_reverse$", "_l0_reverse", k),
      sub("_l1$", "_l0", k),
      sub("_l0_reverse$", "_l1_reverse", k),
      sub("_l0$", "_l1", k)
    )
  }

  to_tensor <- function(x) {
    if (inherits(x, "torch_tensor")) {
      t <- x$to(dtype = torch_float())
    } else {
      t <- torch_tensor(x, dtype = torch_float())
    }
    if (!is.null(device)) t <- t$to(device = device)
    t
  }

  aligned <- list()
  missing <- character(0)

  for (k in model_keys) {
    cands <- unique(alt_keys(k))
    hit <- cands[cands %in% names(arr_state)]
    if (length(hit) == 0L) {
      missing <- c(missing, k)
      next
    }
    aligned[[k]] <- to_tensor(arr_state[[hit[1]]])
  }

  if (length(missing) > 0L) {
    stop("Missing state keys after remap: ", paste(missing, collapse = ", "))
  }

  model$load_state_dict(aligned, strict = TRUE)
  model$eval()
  model
}



as_nhwc3 <- function(x) {
  d <- dim(x)
  if (length(d) == 4L) {
    if (d[4] == 1L) {
      return(x[, , , 1, drop = TRUE])
    }
    stop("Unexpected 4D shape for x. Expected last dim == 1.")
  }
  if (length(d) == 3L) return(x)
  stop("Unexpected x shape. Expected 3D or 4D tensor-like array.")
}





segment_predict <- function(model, x, bi_lstm_win_size, padding = "drop", downsample_window = 0.1, device = NULL, return_probabilities = FALSE, threshold = 0.5, batch_n_seq = 64L, quiet = TRUE) {
  if (!padding %in% c("drop", "zero", "wrap")) {
    stop("padding must be one of: drop, zero, wrap")
  }
  if (!is.numeric(threshold) || length(threshold) != 1L || is.na(threshold) || threshold < 0 || threshold > 1) {
    stop("threshold must be a single numeric value between 0 and 1")
  }

  empty_result <- function() {
    if (return_probabilities) {
      return(list(prediction = integer(0), probability = numeric(0)))
    }
    integer(0)
  }

  x <- as_nhwc3(x)
  n <- dim(x)[1]
  border <- n %% bi_lstm_win_size

  wrapped <- FALSE
  zeroed <- FALSE
  deficit <- 0L

  if (border != 0L) {
    if (padding == "drop") {
      keep <- seq_len(n - border)
      x <- x[keep, , , drop = FALSE]
    } else {
      deficit <- bi_lstm_win_size - border
      if (padding == "zero") {
        x_pad <- array(0, dim = c(deficit, dim(x)[2], dim(x)[3]))
        x <- abind::abind(x, x_pad, along = 1)
        zeroed <- TRUE
      }
      if (padding == "wrap") {
        if (n < bi_lstm_win_size) {
          stop("Cannot use wrap padding when segment length is shorter than bi_lstm_win_size")
        }
        x_last_p1 <- x[seq_len(n - border), , , drop = FALSE]
        x_last_p2 <- x[(n - bi_lstm_win_size + 1L):n, , , drop = FALSE]
        x <- abind::abind(x_last_p1, x_last_p2, along = 1)
        wrapped <- TRUE
      }
    }
  }

  if (dim(x)[1] == 0L) return(empty_result())

  n_windows <- dim(x)[1]
  n_seq <- n_windows %/% bi_lstm_win_size
  if (n_seq == 0L) return(empty_result())

  preds <- integer(0)
  probs_all <- numeric(0)
  batch_n_seq <- max(1L, as.integer(batch_n_seq))
  n_batches <- ceiling(n_seq / batch_n_seq)
  progress_every <- max(1L, n_batches %/% 10L)

  flatten_seq_order <- function(m) {
    if (is.null(dim(m))) return(as.numeric(m))
    as.numeric(t(m))
  }

  for (b in seq_len(n_batches)) {
    seq_start <- (b - 1L) * batch_n_seq + 1L
    seq_end <- min(n_seq, b * batch_n_seq)
    idx_start <- (seq_start - 1L) * bi_lstm_win_size + 1L
    idx_end <- seq_end * bi_lstm_win_size
    chunk <- x[idx_start:idx_end, , , drop = FALSE] # [batch_seq*win, 100, 3]

    t_in <- torch_tensor(chunk, dtype = torch_float())
    if (!is.null(device)) t_in <- t_in$to(device = device)
    t_in <- t_in$unsqueeze(4)$permute(c(1, 4, 2, 3)) # [batch_seq*win, 1, 100, 3]

    out <- model(t_in)
    prob <- torch_sigmoid(out)
    probs_vec <- flatten_seq_order(as.array(prob$cpu()))
    pred <- (prob >= threshold)$to(dtype = torch_int())
    preds <- c(preds, as.integer(flatten_seq_order(as.array(pred$cpu()))))
    probs_all <- c(probs_all, probs_vec)
    if (!quiet && (b == 1L || b == n_batches || (b %% progress_every) == 0L)) {
      message("  Inference batch ", b, "/", n_batches, " complete.")
    }
  }

  if (padding == "wrap" && wrapped) {
    preds <- c(preds[seq_len(length(preds) - bi_lstm_win_size)], tail(preds, border))
    probs_all <- c(probs_all[seq_len(length(probs_all) - bi_lstm_win_size)], tail(probs_all, border))
  } else if (padding == "zero" && zeroed && deficit > 0L) {
    preds <- head(preds, length(preds) - deficit)
    probs_all <- head(probs_all, length(probs_all) - deficit)
  }


  if (return_probabilities) {
    return(list(prediction = preds, probability = probs_all))
  }

  preds
}



