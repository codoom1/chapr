# Read interval metadata without losing leading zeroes in subject IDs.
metadata_table <- function(input) {
  if (is.null(input)) return(NULL)
  if (is.data.frame(input)) return(input)
  utils::read.csv(input, colClasses = "character", check.names = FALSE)
}
metadata_datetime <- function(date, time, timezone, sleep = FALSE) {
  fmt <- if (sleep || grepl("/", date, fixed = TRUE)) "%m/%d/%Y" else "%Y-%m-%d"
  as.numeric(as.POSIXct(paste(date, time), format = paste(fmt, "%H:%M"), tz = timezone))
}
read_intervals <- function(input, type, timezone) {
  df <- metadata_table(input)
  if (is.null(df)) return(NULL)
  names(df) <- tolower(trimws(names(df)))
  sleep_three <- c("id", "startsleep", "endsleep")
  expected <- if (type == "sleep") c("id", "date.in.bed", "time.in.bed", "date.out.bed", "time.out.bed") else c("id", "date.nw.start", "time.nw.start", "date.nw.end", "time.nw.end")
  if (type == "sleep" && identical(names(df), sleep_three)) {
    start <- clock_time(df[[2]], timezone); end <- clock_time(df[[3]], timezone)
  } else {
    if (!identical(names(df), expected)) stop("Invalid ", type, " log headers or column order.", call. = FALSE)
    start <- mapply(metadata_datetime, as.character(df[[2]]), as.character(df[[3]]), MoreArgs = list(timezone = timezone, sleep = type == "sleep"))
    end <- mapply(metadata_datetime, as.character(df[[4]]), as.character(df[[5]]), MoreArgs = list(timezone = timezone, sleep = type == "sleep"))
  }
  ids <- as.character(df[[1]])
  if (anyNA(ids) || any(!nzchar(ids)) || any(!is.finite(start)) || any(!is.finite(end)) || any(end <= start)) stop("Log intervals require an ID and valid end times later than start times.", call. = FALSE)
  data.frame(subject_id = ids, start = unname(start), end = unname(end), row.names = NULL, stringsAsFactors = FALSE)
}
interval_flags <- function(time, intervals, subject_id) {
  out <- integer(length(time))
  if (is.null(intervals)) return(out)
  rows <- which(intervals$subject_id == subject_id)
  for (i in rows) out[time >= intervals$start[i] & time <= intervals$end[i]] <- 1L
  out
}
read_valid_dates <- function(input) {
  df <- metadata_table(input)
  if (is.null(df)) return(NULL)
  if (!identical(tolower(names(df)), c("id", "date.valid.day"))) stop("Valid-days columns must be ID,Date.valid.day.", call. = FALSE)
  dates <- vapply(as.character(df[[2]]), function(x) {
    format(as.Date(x, format = if (grepl("/", x, fixed = TRUE)) "%m/%d/%Y" else "%Y-%m-%d"), "%Y-%m-%d")
  }, character(1))
  if (anyNA(dates) || anyNA(df[[1]]) || any(!nzchar(as.character(df[[1]])))) stop("Invalid valid-day ID or date.", call. = FALSE)
  data.frame(subject_id = as.character(df[[1]]), date = dates, stringsAsFactors = FALSE)
}
read_references <- function(input, timezone) {
  df <- metadata_table(input)
  if (is.null(df)) return(NULL)
  if (!identical(names(df), c("ID", "start", "end", "label"))) stop("Reference columns must be ID,start,end,label.", call. = FALSE)
  df$start <- clock_time(df$start, timezone); df$end <- clock_time(df$end, timezone)
  df$label <- suppressWarnings(as.integer(df$label))
  if (any(!is.finite(df$start)) || any(!is.finite(df$end)) || any(df$end <= df$start) || anyNA(df$label) || any(!df$label %in% c(0L, 1L))) stop("References require valid intervals and label 0 (sitting) or 1 (not-sitting).", call. = FALSE)
  if (anyNA(df$ID) || any(!nzchar(as.character(df$ID)))) stop("Reference IDs cannot be missing.", call. = FALSE)
  df$ID <- as.character(df$ID)
  for (id in unique(df$ID)) {
    rows <- which(df$ID == id); rows <- rows[order(df$start[rows])]
    if (length(rows) > 1L && any(df$start[rows[-1L]] <= df$end[rows[-length(rows)]])) stop("Reference intervals must not overlap for a subject.", call. = FALSE)
  }
  df
}
