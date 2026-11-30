# Predictions are computed in sequence batches; a short tail is carried across
# adjacent day files, and flushed only at a real gap or metadata exclusion.
predict_chap <- function(input, placement, output_dir = "data/predictions",
                          device = "auto", threshold = 0.5, padding = "drop",
                          include_probability = TRUE, include_segment = FALSE,
                          include_reference = FALSE, overwrite = FALSE,
                          cache_dir = chap_model_cache(), timezone = NULL,
                          quiet = FALSE) {
  if (!is.logical(quiet) || length(quiet) != 1L || is.na(quiet))
    stop("quiet must be TRUE or FALSE.", call. = FALSE)
  progress <- function(...) if (!quiet) message(...)
  placement <- match.arg(placement, c("hip", "wrist"))
  padding <- match.arg(padding, c("drop", "zero", "wrap"))
  device <- match.arg(tolower(device), c("auto", "cpu", "cuda"))
  if (!is.numeric(threshold) || length(threshold) != 1L || !is.finite(threshold) || threshold < 0 || threshold > 1) stop("threshold must be between 0 and 1.", call. = FALSE)
  if (!torch::torch_is_installed()) stop("Torch runtime is missing. Run torch::install_torch(), then restart R.", call. = FALSE)
  rec <- model_record(placement)
  path <- model_path(rec, cache_dir)
  if (!file.exists(path)) {
    progress("Downloading checkpoint: ", rec$model)
    install_chap_models(placement, cache_dir = cache_dir, quiet = quiet)
  }
  progress("Verifying checkpoint: ", rec$model)
  if (!identical(sha256_file(path), rec$sha256)) stop("Checkpoint SHA-256 verification failed.", call. = FALSE)
  if (device == "auto") device <- if (torch::cuda_is_available()) "cuda" else "cpu"
  if (device == "cuda" && !torch::cuda_is_available()) stop("CUDA is unavailable; use device = 'cpu'.", call. = FALSE)
  progress("Loading ", rec$model, " on ", device, "...")
  compute <- torch::torch_device(device)
  constructor <- chap_architecture()
  model <- constructor(amp_factor = 2L, bi_lstm_win_size = 42L, num_classes = 2L)
  model <- load_chap_weights(model, path, compute)
  files <- input_files(input, "preprocessed")
  # Lightweight file index (one RDS at a time) also supports old project RDS files.
  index <- lapply(seq_along(files), function(i) {
    file <- files[i]
    progress("Indexing preprocessed file ", i, "/", length(files), ": ", basename(file))
    day <- readRDS(file)
    id <- if (!is.null(day$subject_id)) day$subject_id else basename(dirname(file))
    tz <- if (!is.null(day$timezone)) day$timezone else timezone
    if (is.null(tz)) stop("Supply timezone for legacy RDS inputs lacking timezone metadata.", call. = FALSE)
    validate_timezone(tz)
    if (!is.null(timezone) && !identical(tz, timezone)) stop("Input timezone does not match timezone argument.", call. = FALSE)
    validate_day(day)
    list(path = file, id = validate_id(id), timezone = tz, first = day$time[1L], last = tail(day$time, 1L))
  })
  rows <- list()
  subjects <- unique(vapply(index, `[[`, character(1), "id"))
  for (subject_index in seq_along(subjects)) {
    id <- subjects[subject_index]
    progress("Predicting participant ", subject_index, "/", length(subjects), ": ", id)
    entries <- index[vapply(index, function(x) x$id == id, logical(1))]
    entries <- entries[order(vapply(entries, `[[`, numeric(1), "first"))]
    zones <- unique(vapply(entries, `[[`, character(1), "timezone"))
    if (length(zones) != 1L) stop("A subject's files must use a single timezone.", call. = FALSE)
    tz <- zones[1L]
    if (length(entries) > 1L && any(vapply(entries[-1L], `[[`, numeric(1), "first") <= vapply(entries[-length(entries)], `[[`, numeric(1), "last"))) stop("Subject RDS files overlap in time.", call. = FALSE)
    # Validate destinations before producing any output for this subject.
    expected_days <- unique(unlist(lapply(entries, function(e) substr(format_clock(c(e$first, e$last), tz), 1L, 10L))))
    subject_dir <- file.path(output_dir, id, rec$model)
    for (date in expected_days) {
      check_output(file.path(subject_dir, paste0(date, ".csv")), overwrite)
      check_output(file.path(subject_dir, paste0(date, ".metadata.json")), overwrite)
    }
    emitted <- list(); carry <- NULL; segment_id <- 0L; active <- FALSE
    previous_time <- NULL
    empty_piece <- function() list(x = array(numeric(0), c(0L, 100L, 3L)), time = numeric(0), label = integer(0))
    append_piece <- function(a, b) {
      if (is.null(a) || !length(a$time)) return(b)
      list(x = abind::abind(a$x, b$x, along = 1L), time = c(a$time, b$time), label = c(a$label, b$label))
    }
    slice_piece <- function(x, indices) list(x = x$x[indices, , , drop = FALSE], time = x$time[indices], label = x$label[indices])
    emit <- function(piece, mode) {
      if (!length(piece$time)) return(invisible(NULL))
      progress("Processing ", length(piece$time), " windows for ", id,
        ", segment ", segment_id, " (padding: ", mode, ").")
      result <- torch::with_no_grad({
        segment_predict(model, piece$x, bi_lstm_win_size = 42L, padding = mode,
          device = compute, return_probabilities = TRUE, threshold = threshold, quiet = quiet)
      })
      n <- length(result$prediction)
      if (!n) return(invisible(NULL))
      out <- data.frame(timestamp = format_clock(piece$time[seq_len(n)], tz), stringsAsFactors = FALSE)
      if (include_segment) out <- data.frame(segment = rep(segment_id, n), out)
      if (include_reference) out$reference_label <- ifelse(piece$label[seq_len(n)] == -1L, NA_character_, ifelse(piece$label[seq_len(n)] == 0L, "sitting", "not-sitting"))
      if (include_probability) out$probability <- result$probability
      out$prediction <- ifelse(result$prediction == 0L, "sitting", "not-sitting")
      emitted[[length(emitted) + 1L]] <<- out
      invisible(NULL)
    }
    flush <- function() {
      if (active) {
        if (!is.null(carry) && length(carry$time)) emit(carry, padding)
        carry <<- NULL; active <<- FALSE; segment_id <<- segment_id + 1L
      }
    }
    for (entry_index in seq_along(entries)) {
      entry <- entries[[entry_index]]
      progress("Reading day ", entry_index, "/", length(entries), " for ", id,
        ": ", basename(entry$path))
      day <- readRDS(entry$path)
      flags <- day$sleeping == 1L | day$non_wear == 1L
      progress("  ", length(flags), " windows: ", sum(flags), " excluded, ",
        sum(!flags), " eligible.")
      # Each contiguous block has one flag value and no missing 10-second steps.
      breaks <- c(TRUE, diff(day$time) > 10.001 | diff(day$time) < 9.999 | diff(flags) != 0L)
      groups <- split(seq_along(day$time), cumsum(breaks))
      for (indices in groups) {
        if (!is.null(previous_time) && abs(day$time[indices[1L]] - previous_time - 10) > 0.001) flush()
        if (flags[indices[1L]]) {
          flush()
        } else {
          active <- TRUE
          piece <- list(x = day$data[indices, , , drop = FALSE], time = day$time[indices], label = day$label[indices])
          carry <- append_piece(carry, piece)
          # Wrap padding requires the final complete sequence as context, so
          # keep up to 83 windows until the true end of a segment.
          complete <- length(carry$time) %/% 42L
          if (padding == "wrap") complete <- max(0L, complete - 1L)
          if (complete > 0L) {
            n <- complete * 42L
            emit(slice_piece(carry, seq_len(n)), "drop")
            carry <- if (n < length(carry$time)) slice_piece(carry, seq.int(n + 1L, length(carry$time))) else empty_piece()
          }
        }
        previous_time <- tail(day$time[indices], 1L)
      }
    }
    flush()
    if (!length(emitted)) stop("No eligible predictions for subject ", id, "; check flags, recording length, and padding.", call. = FALSE)
    output <- do.call(rbind, emitted)
    dates <- substr(output$timestamp, 1L, 10L)
    for (date in unique(dates)) {
      out <- output[dates == date, , drop = FALSE]
      csv <- file.path(subject_dir, paste0(date, ".csv"))
      progress("Writing predictions: ", id, " / ", date, " (", nrow(out), " rows).")
      check_output(csv, overwrite)
      utils::write.csv(out, csv, row.names = FALSE, na = "")
      metadata <- list(package_version = as.character(utils::packageVersion("chapr")),
        model = rec$model, model_version = rec$version, checkpoint_sha256 = rec$sha256,
        placement = placement, timezone = tz, threshold = threshold, padding = padding,
        probability = "P(not-sitting)", threshold_equality = "not-sitting",
        device = device, source_files = vapply(entries, `[[`, character(1), "path"))
      jsonlite::write_json(metadata, file.path(subject_dir, paste0(date, ".metadata.json")), auto_unbox = TRUE, pretty = TRUE)
      rows[[length(rows) + 1L]] <- data.frame(subject_id = id, date = date,
        path = absolute_path(csv), model = rec$model, predictions = nrow(out), stringsAsFactors = FALSE)
    }
    progress("Prediction complete for ", id, ": ", nrow(output), " rows written.")
  }
  result <- new_manifest(rows, "predictions")
  progress("Prediction complete: ", sum(result$predictions), " rows across ",
    nrow(result), " daily file(s).")
  result
}
validate_day <- function(day) {
  required <- c("time", "data", "sleeping", "non_wear", "label")
  if (!all(required %in% names(day))) stop("RDS lacks required day fields.", call. = FALSE)
  n <- length(day$time)
  if (!n || !identical(as.integer(dim(day$data)), c(as.integer(n), 100L, 3L)) || any(!is.finite(day$data)) || any(!is.finite(day$time)) || any(diff(day$time) <= 0)) stop("Invalid timestamps or acceleration shape; expected [window, 100, 3].", call. = FALSE)
  for (key in c("sleeping", "non_wear", "label")) {
    values <- day[[key]]; allowed <- if (key == "label") c(-1L, 0L, 1L) else c(0L, 1L)
    if (length(values) != n || anyNA(values) || any(!values %in% allowed)) stop("Invalid ", key, " flags or labels.", call. = FALSE)
  }
  if (!is.null(day$input_frequency) && day$input_frequency != 10L) stop("Prediction requires 10 Hz preprocessed data.", call. = FALSE)
}
