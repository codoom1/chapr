# Canonical preparation layer. Prepared RDS files retain sample timestamps and gaps.
prepare_accelerometer <- function(input, output_dir = "data/processed", subject_id = NULL,
                                  input_frequency = NULL, timezone,
                                  format = c("auto", "csv", "actigraph", "nhanes"),
                                  time_col = "timestamp", axis_cols = c("X", "Y", "Z"),
                                  units = c("g", "m/s2"), start_time = NULL,
                                  overwrite = FALSE, quiet = FALSE) {
  if (!is.logical(quiet) || length(quiet) != 1L || is.na(quiet))
    stop("quiet must be TRUE or FALSE.", call. = FALSE)
  progress <- function(...) if (!quiet) message(...)
  timezone <- validate_timezone(timezone)
  format <- match.arg(format)
  units <- match.arg(units)
  if (length(axis_cols) != 3L || anyDuplicated(axis_cols)) stop("axis_cols must name three distinct columns.", call. = FALSE)
  if (inherits(input, "chap_manifest") && identical(attr(input, "stage"), "download")) {
    good <- input[input$status == "success", , drop = FALSE]
    if (!nrow(good)) stop("No successful downloads to prepare.", call. = FALSE)
    parts <- lapply(seq_len(nrow(good)), function(i) {
      progress("Preparing participant ", i, "/", nrow(good), ": ", good$subject_id[i])
      prepare_accelerometer(good$extracted_dir[i], output_dir, good$subject_id[i],
        if (is.null(input_frequency)) 80 else input_frequency, timezone,
        format = "nhanes", units = units, overwrite = overwrite, quiet = quiet)
    })
    return(new_manifest(parts, "prepared"))
  }
  # A tabular recording is a single input; paths may identify several files.
  if (is.data.frame(input)) {
    inputs <- list(input)
    paths <- "<data.frame>"
  } else {
    if (!is.character(input) || !length(input)) stop("input must be a data frame, file paths, or a directory.", call. = FALSE)
    directory_input <- length(input) == 1L && dir.exists(input)
    if (directory_input) {
      input <- sort(list.files(input, pattern = "\\.csv(\\.gz)?$", full.names = TRUE, recursive = TRUE, ignore.case = TRUE))
    }
    sensor_files <- grepl("\\.sensor\\.csv(\\.gz)?$", basename(input), ignore.case = TRUE)
    if (format == "nhanes" || (directory_input && format == "auto" && any(sensor_files))) {
      input <- input[sensor_files]
      if (!length(input)) stop("No NHANES sensor CSV files found.", call. = FALSE)
    }
    if (!length(input) || any(!file.exists(input))) stop("No input CSV files found.", call. = FALSE)
    paths <- vapply(input, absolute_path, character(1), USE.NAMES = FALSE)
    inputs <- as.list(paths)
  }
  if (is.null(subject_id)) stop("Supply subject_id for tabular or file input.", call. = FALSE)
  subject_id <- validate_id(subject_id)
  frequency <- positive_number(input_frequency, "input_frequency")
  if (abs(frequency / 10 - round(frequency / 10)) > 1e-8 || frequency < 10)
    stop("input_frequency must be an integer multiple of 10 Hz; resample other rates before preparation.", call. = FALSE)
  progress("Preparing ", subject_id, ": ", length(inputs), " input(s) at ", frequency, " Hz.")
  records <- lapply(seq_along(inputs), function(i) {
    progress("Reading input ", i, "/", length(inputs), ": ", basename(paths[i]))
    item <- inputs[[i]]
    kind <- format
    if (is.data.frame(item)) {
      df <- item
      kind <- "csv"
    } else {
      con <- if (grepl("\\.gz$", item, ignore.case = TRUE)) gzfile(item, "rt") else file(item, "rt")
      first <- readLines(con, n = 11L, warn = FALSE)
      close(con)
      if (kind == "auto") kind <- if (grepl("Data File Created By ActiGraph", first[1], fixed = TRUE)) "actigraph" else if (grepl("\\.sensor\\.csv(\\.gz)?$", basename(item), ignore.case = TRUE)) "nhanes" else "csv"
      if (kind == "actigraph") {
        if (length(first) != 11L) stop("Expected an 11-line ActiGraph header.", call. = FALSE)
        date <- sub("^Start Date[[:space:]]+", "", first[4])
        clock <- sub("^Start Time[[:space:]]+", "", first[3])
        recording_start <- as.numeric(as.POSIXct(paste(date, clock), format = "%m/%d/%Y %H:%M:%S", tz = timezone))
        df <- utils::read.csv(item, skip = 10L, check.names = FALSE)
        cols <- c("Accelerometer X", "Accelerometer Y", "Accelerometer Z")
      } else {
        df <- utils::read.csv(item, check.names = FALSE)
        cols <- axis_cols
        if (kind == "nhanes") {
          hit <- regmatches(basename(item), regexec("([0-9]{4}-[0-9]{2}-[0-9]{2})-([0-9]{2})-([0-9]{2})-([0-9]{2})-([0-9]{3})", basename(item)))[[1]]
          if (length(hit) != 6L) stop("NHANES sensor filename must contain date and time including milliseconds: ", item, call. = FALSE)
          recording_start <- clock_time(paste(hit[2], paste(hit[3:5], collapse = ":")), timezone) + as.numeric(hit[6]) / 1000
        }
      }
    }
    if (!exists("cols", inherits = FALSE)) cols <- axis_cols
    if (!all(cols %in% names(df))) stop("Missing acceleration columns in ", paths[i], call. = FALSE)
    xyz <- as.matrix(df[, cols, drop = FALSE])
    if (!is.numeric(xyz) || !nrow(xyz) || any(!is.finite(xyz))) stop("Acceleration must be finite numeric data.", call. = FALSE)
    storage.mode(xyz) <- "double"
    if (units == "m/s2") xyz <- xyz / 9.80665
    if (kind %in% c("actigraph", "nhanes")) {
      times <- recording_start + (seq_len(nrow(xyz)) - 1L) / frequency
    } else if (time_col %in% names(df)) {
      times <- clock_time(df[[time_col]], timezone)
    } else {
      if (is.null(start_time) || length(inputs) != 1L) stop("Supply a timestamp column, or start_time for a single regularly sampled recording.", call. = FALSE)
      start <- clock_time(start_time, timezone)
      if (length(start) != 1L) stop("start_time must be one timestamp.", call. = FALSE)
      times <- start + (seq_len(nrow(xyz)) - 1L) / frequency
    }
    if (length(times) != nrow(xyz) || any(!is.finite(times))) stop("Invalid or missing timestamps in ", paths[i], call. = FALSE)
    if (any(diff(times) <= 0)) stop("Timestamps must be strictly increasing within each input file.", call. = FALSE)
    list(time = times, data = xyz)
  })
  # Group pieces by calendar day without concatenating an entire study's data.
  progress("Grouping samples by recording day for ", subject_id, "...")
  days <- lapply(records, function(x) substr(format_clock(x$time, timezone), 1L, 10L))
  all_days <- sort(unique(unlist(lapply(days, unique))))
  rows <- lapply(seq_along(all_days), function(day_index) {
    day <- all_days[day_index]
    progress("Writing day ", day_index, "/", length(all_days), ": ", day)
    pieces <- lapply(seq_along(records), function(i) {
      idx <- which(days[[i]] == day)
      list(time = records[[i]]$time[idx], data = records[[i]]$data[idx, , drop = FALSE])
    })
    times <- unlist(lapply(pieces, `[[`, "time"), use.names = FALSE)
    xyz <- do.call(rbind, lapply(pieces, `[[`, "data"))
    order <- order(times)
    times <- times[order]; xyz <- xyz[order, , drop = FALSE]
    delta <- diff(times)
    tolerance <- max(1e-5, 0.02 / frequency)
    if (any(delta < 1 / frequency - tolerance)) stop("Overlapping, duplicate, or faster-than-declared samples on ", day, call. = FALSE)
    # Timing gaps are kept; preprocessing will start a new window sequence.
    object <- list(format = "chap_acceleration", format_version = 1L,
      subject_id = subject_id, timezone = timezone, input_frequency = frequency,
      units = "g", time = times, data = xyz, source = paths,
      gap_count = sum(abs(delta - 1 / frequency) > tolerance))
    path <- write_rds(object, file.path(output_dir, subject_id, paste0(day, ".rds")), overwrite)
    data.frame(subject_id = subject_id, date = day, path = path,
      input_frequency = frequency, timezone = timezone, stringsAsFactors = FALSE)
  })
  result <- new_manifest(rows, "prepared")
  progress("Preparation complete for ", subject_id, ": ", nrow(result), " daily file(s) written.")
  result
}
