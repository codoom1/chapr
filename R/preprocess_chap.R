preprocess_chap <- function(input, output_dir = "data/preprocessed", timezone,
                            sleep_logs = NULL, non_wear_logs = NULL,
                            valid_days = NULL, reference_labels = NULL,
                            overwrite = FALSE, quiet = FALSE) {
  if (!is.logical(quiet) || length(quiet) != 1L || is.na(quiet))
    stop("quiet must be TRUE or FALSE.", call. = FALSE)
  progress <- function(...) if (!quiet) message(...)
  timezone <- validate_timezone(timezone)
  files <- input_files(input, "prepared")
  progress("Preprocessing ", length(files), " daily file(s).")
  progress("Reading annotation logs...")
  sleep <- read_intervals(sleep_logs, "sleep", timezone)
  non_wear <- read_intervals(non_wear_logs, "non-wear", timezone)
  valid <- read_valid_dates(valid_days)
  reference <- read_references(reference_labels, timezone)
  rows <- lapply(seq_along(files), function(i) {
    file <- files[i]
    progress("Reading prepared file ", i, "/", length(files), ": ", basename(file))
    rec <- readRDS(file)
    if (!identical(rec$format, "chap_acceleration") || !identical(rec$units, "g")) stop("Expected a prepared chap_acceleration RDS in g: ", file, call. = FALSE)
    if (!identical(rec$timezone, timezone)) stop("Prepared data timezone differs from preprocessing timezone.", call. = FALSE)
    id <- validate_id(rec$subject_id)
    frequency <- positive_number(rec$input_frequency, "input_frequency")
    if (frequency < 10 || abs(frequency / 10 - round(frequency / 10)) > 1e-8) stop("Input frequency must be an integer multiple of 10 Hz.", call. = FALSE)
    stride <- as.integer(round(frequency / 10))
    tolerance <- max(1e-5, 0.02 / frequency)
    if (!length(rec$time) || nrow(rec$data) != length(rec$time) || ncol(rec$data) != 3L || any(!is.finite(rec$time)) || any(!is.finite(rec$data)) || any(diff(rec$time) <= 0)) stop("Invalid prepared sample data.", call. = FALSE)
    progress("Building 10-second windows for ", id, " (", frequency, " Hz input)...")
    runs <- cumsum(c(TRUE, abs(diff(rec$time) - 1 / frequency) > tolerance))
    pieces <- lapply(unique(runs), function(run) {
      indices <- which(runs == run)
      windows <- length(indices) %/% (frequency * 10L)
      if (windows == 0L) return(NULL)
      n_samples <- as.integer(windows * 100L)
      indices <- indices[seq_len(n_samples * stride)]
      xyz <- rowsum(rec$data[indices, , drop = FALSE], rep(seq_len(n_samples), each = stride), reorder = FALSE) / stride
      times <- rec$time[indices[seq.int(1L, length(indices), by = stride)]]
      sleeping <- interval_flags(times, sleep, id)
      nw <- interval_flags(times, non_wear, id)
      if (!is.null(valid)) {
        valid_dates <- valid$date[valid$subject_id == id]
        if (length(valid_dates)) nw[!substr(format_clock(times, timezone), 1L, 10L) %in% valid_dates] <- 1L
      }
      labels <- rep(-1L, n_samples)
      if (!is.null(reference)) for (i in which(reference$ID == id)) {
        labels[times >= reference$start[i] & times <= reference$end[i]] <- reference$label[i]
      }
      mode_window <- function(values) vapply(split(values, rep(seq_len(windows), each = 100L)), function(v) {
        counts <- table(v); as.integer(names(counts)[which.max(counts)])
      }, integer(1))
      list(time = times[seq.int(1L, n_samples, by = 100L)],
        data = aperm(array(as.vector(xyz), dim = c(100L, windows, 3L)), c(2L, 1L, 3L)),
        sleeping = unname(mode_window(sleeping)), non_wear = unname(mode_window(nw)),
        label = unname(mode_window(labels)), run = rep(run, windows))
    })
    pieces <- Filter(Negate(is.null), pieces)
    if (!length(pieces)) stop("Recording has no complete 10-second windows: ", file, call. = FALSE)
    times <- unlist(lapply(pieces, `[[`, "time"), use.names = FALSE)
    object <- list(format = "chap_preprocessed_day", format_version = 2L,
      subject_id = id, timezone = timezone, input_frequency = 10L,
      window_seconds = 10L, units = "g", time = times,
      data = do.call(abind::abind, c(lapply(pieces, `[[`, "data"), list(along = 1L))),
      sleeping = unlist(lapply(pieces, `[[`, "sleeping"), use.names = FALSE),
      non_wear = unlist(lapply(pieces, `[[`, "non_wear"), use.names = FALSE),
      label = unlist(lapply(pieces, `[[`, "label"), use.names = FALSE),
      source = absolute_path(file),
      preprocessing = list(package_version = as.character(utils::packageVersion("chapr")),
        sample_frequency = frequency, downsample = "non-overlapping mean",
        metadata = list(sleep = sleep, non_wear = non_wear, valid_days = valid, reference = reference)))
    day <- unique(substr(format_clock(times, timezone), 1L, 10L))
    if (length(day) != 1L) stop("Prepared files must contain one local calendar day.", call. = FALSE)
    progress("Writing day ", i, "/", length(files), ": ", id, " / ", day)
    path <- write_rds(object, file.path(output_dir, id, paste0(day, ".rds")), overwrite)
    progress("Wrote ", length(times), " windows: ", sum(object$sleeping == 1L),
      " sleep, ", sum(object$non_wear == 1L), " non-wear, ",
      sum(object$sleeping == 0L & object$non_wear == 0L), " eligible for prediction.")
    data.frame(subject_id = id, date = day, path = path, input_frequency = 10L,
      timezone = timezone, stringsAsFactors = FALSE)
  })
  if (!is.null(valid)) {
    ids <- unique(vapply(files, function(f) readRDS(f)$subject_id, character(1)))
    missing <- setdiff(ids, valid$subject_id)
    if (length(missing)) warning("No valid-day records for: ", paste(missing, collapse = ", "), "; their dates were not restricted.", call. = FALSE)
  }
  result <- new_manifest(rows, "preprocessed")
  progress("Preprocessing complete: ", nrow(result), " daily file(s) written.")
  result
}
input_files <- function(input, stage) {
  if (inherits(input, "chap_manifest")) {
    if (!identical(attr(input, "stage"), stage)) stop("Expected a ", stage, " manifest.", call. = FALSE)
    files <- input$path
  } else if (is.character(input)) {
    files <- if (length(input) == 1L && dir.exists(input)) sort(list.files(input, pattern = "\\.rds$", full.names = TRUE, recursive = TRUE)) else input
  } else stop("input must be a manifest, RDS paths, or a directory.", call. = FALSE)
  if (!length(files) || any(!file.exists(files))) stop("No readable input RDS files.", call. = FALSE)
  if (anyDuplicated(normalizePath(files))) stop("Duplicate input files.", call. = FALSE)
  files
}
