archive_members <- function(path) {
  members <- withCallingHandlers(utils::untar(path, list = TRUE),
    warning = function(w) stop(conditionMessage(w), call. = FALSE))
  if (!length(members)) stop("Empty archive.", call. = FALSE)
  members
}
nhanes_url <- function(cycle) {
  if (identical(cycle, "2011-12")) return("https://ftp.cdc.gov/pub/pax_g/")
  if (identical(cycle, "2013-14")) return("https://ftp.cdc.gov/pub/pax_h/")
  stop("cycle must be '2011-12' or '2013-14'.", call. = FALSE)
}
fetch_archive <- function(url, dest, timeout, retries, quiet) {
  previous <- getOption("timeout")
  on.exit(options(timeout = previous), add = TRUE)
  options(timeout = max(timeout, previous))
  last <- "unknown download error"
  for (attempt in seq_len(retries + 1L)) {
    tmp <- tempfile("download-", tmpdir = dirname(dest))
    ok <- tryCatch({
      status <- utils::download.file(url, tmp, mode = "wb", method = "libcurl", quiet = quiet)
      if (status != 0L || !file.exists(tmp) || file.info(tmp)$size == 0) stop("Empty or incomplete archive.")
      archive_members(tmp) # Reject truncated/invalid archives before caching.
      if (!replace_file(tmp, dest)) stop("Could not save archive.")
      TRUE
    }, error = function(e) { last <<- conditionMessage(e); FALSE })
    unlink(tmp)
    if (ok) return(invisible(dest))
    if (attempt <= retries) Sys.sleep(min(2 ^ (attempt - 1L), 8))
  }
  stop("Download failed: ", last, call. = FALSE)
}
download_nhanes <- function(participant_id, cycle, dest_dir = "data/raw",
                            extract = TRUE, overwrite = FALSE, retries = 3L,
                            timeout = 300, quiet = FALSE) {
  base <- nhanes_url(cycle)
  ids <- unique(as.character(participant_id))
  if (!length(ids) || anyNA(ids) || any(!grepl("^[0-9]+$", ids))) stop("participant_id must contain numeric ID strings.", call. = FALSE)
  positive_number(timeout, "timeout")
  if (length(retries) != 1L || !is.finite(retries) || retries < 0 || retries != as.integer(retries)) stop("retries must be a nonnegative integer.", call. = FALSE)
  cycle_dir <- file.path(dest_dir, cycle)
  dir.create(cycle_dir, recursive = TRUE, showWarnings = FALSE)
  rows <- lapply(ids, function(id) {
    archive <- file.path(cycle_dir, paste0(id, ".tar.bz2"))
    extracted <- file.path(cycle_dir, id)
    url <- paste0(base, id, ".tar.bz2")
    row <- data.frame(subject_id = id, cycle = cycle, url = url,
      archive = NA_character_, extracted_dir = NA_character_, sha256 = NA_character_,
      status = "failed", error = NA_character_, stringsAsFactors = FALSE)
    tryCatch({
      cached_ok <- file.exists(archive) && tryCatch({archive_members(archive); TRUE}, error = function(e) FALSE)
      if (overwrite || !cached_ok) fetch_archive(url, archive, timeout, retries, quiet)
      members <- archive_members(archive)
      if (!length(members) || any(grepl("(^/|^[A-Za-z]:|(^|[/\\\\])\\.\\.([/\\\\]|$))", members))) stop("Unsafe or empty archive paths.")
      checksum <- sha256_file(archive)
      if (extract) {
        marker <- file.path(extracted, ".chapr-extracted")
        reusable <- file.exists(marker) && identical(readLines(marker, warn = FALSE), checksum)
        if (!reusable || overwrite) {
          if (dir.exists(extracted) && !file.exists(marker)) stop("Extraction directory already exists without a chapr marker; choose a new dest_dir.")
          tmp <- tempfile("extract-", tmpdir = cycle_dir)
          dir.create(tmp)
          on.exit(unlink(tmp, recursive = TRUE), add = TRUE)
          status <- utils::untar(archive, exdir = tmp)
          if (!identical(status, 0L)) stop("Archive extraction failed.")
          writeLines(checksum, file.path(tmp, ".chapr-extracted"))
          if (dir.exists(extracted)) unlink(extracted, recursive = TRUE)
          if (!file.rename(tmp, extracted)) stop("Could not save extracted recording.")
        }
        row$extracted_dir <- absolute_path(extracted)
      }
      row$archive <- absolute_path(archive); row$sha256 <- checksum; row$status <- "success"
      row
    }, error = function(e) {
      row$error <- conditionMessage(e)
      row
    })
  })
  result <- new_manifest(rows, "download")
  if (any(result$status == "failed")) warning("Some participants failed; inspect the manifest's status and error columns.", call. = FALSE)
  result
}
download_prepare_nhanes <- function(participant_id, cycle, raw_dir = "data/raw",
                                    output_dir = "data/processed", timezone,
                                    overwrite = FALSE, quiet = FALSE) {
  downloaded <- download_nhanes(participant_id, cycle, raw_dir, overwrite = overwrite, quiet = quiet)
  prepare_accelerometer(downloaded, output_dir = output_dir, timezone = timezone,
    format = "nhanes", input_frequency = 80, overwrite = overwrite, quiet = quiet)
}
