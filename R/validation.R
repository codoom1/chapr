# Internal validation and file handling shared by the public functions.
scalar_text <- function(x, name) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x))
    stop(name, " must be one nonempty string.", call. = FALSE)
  x
}
validate_id <- function(x) {
  x <- scalar_text(as.character(x), "subject_id")
  if (!grepl("^[A-Za-z0-9_-]+$", x))
    stop("subject_id may contain only letters, digits, underscores, and hyphens.", call. = FALSE)
  x
}
validate_timezone <- function(x) {
  scalar_text(x, "timezone")
  if (!x %in% c("UTC", "GMT", OlsonNames())) stop("Use a named Olson timezone, such as America/New_York.", call. = FALSE)
  x
}
positive_number <- function(x, name) {
  if (!is.numeric(x) || length(x) != 1L || !is.finite(x) || x <= 0)
    stop(name, " must be a positive finite number.", call. = FALSE)
  x
}
absolute_path <- function(path) normalizePath(path, winslash = "/", mustWork = TRUE)
check_output <- function(path, overwrite) {
  if (file.exists(path) && !overwrite) stop("Output exists: ", path, "; use overwrite = TRUE to replace it.", call. = FALSE)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
}
write_rds <- function(object, path, overwrite) {
  check_output(path, overwrite)
  tmp <- tempfile("chapr-", tmpdir = dirname(path))
  on.exit(unlink(tmp), add = TRUE)
  saveRDS(object, tmp)
  if (!replace_file(tmp, path)) stop("Could not move completed RDS to ", path, call. = FALSE)
  absolute_path(path)
}
new_manifest <- function(rows, stage) {
  if (!length(rows)) stop("No usable files were produced.", call. = FALSE)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  attr(out, "stage") <- stage
  class(out) <- c("chap_manifest", "data.frame")
  out
}
clock_time <- function(x, timezone) {
  if (inherits(x, "POSIXt")) return(as.numeric(x))
  if (is.numeric(x)) return(x)
  suppressWarnings(as.numeric(as.POSIXct(as.character(x), format = "%Y-%m-%d %H:%M:%OS", tz = timezone)))
}
format_clock <- function(x, timezone) format(as.POSIXct(x, origin = "1970-01-01", tz = timezone), "%Y-%m-%d %H:%M:%S", tz = timezone)
sha256_file <- function(path) digest::digest(file = path, algo = "sha256", serialize = FALSE)

replace_file <- function(from, to) {
  # Windows cannot rename over an existing file; validate the replacement first.
  if (.Platform$OS.type == "windows" && file.exists(to)) {
    if (!file.remove(to)) return(FALSE)
  }
  file.rename(from, to)
}
