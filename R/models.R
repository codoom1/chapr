# The only two supported models; files are pinned by version and SHA-256.
chap_model_info <- function() {
  jsonlite::fromJSON(system.file("model-registry.json", package = "chapr"), simplifyDataFrame = TRUE)
}
chap_model_cache <- function() {
  getOption("chapr.cache_dir", tools::R_user_dir("chapr", "cache"))
}
model_record <- function(placement) {
  placement <- match.arg(placement, c("hip", "wrist"))
  registry <- chap_model_info()
  registry[registry$placement == placement, , drop = FALSE]
}
model_path <- function(record, cache_dir) file.path(cache_dir, record$version, record$filename)
install_chap_models <- function(placement = c("hip", "wrist"), source_dir = NULL,
                                cache_dir = chap_model_cache(),
                                base_url = getOption("chapr.model_base_url",
                                  "https://github.com/codoom1/CHAP2R/releases/download/checkpoints-v1.0.0"),
                                overwrite = FALSE, quiet = FALSE) {
  if (!is.logical(quiet) || length(quiet) != 1L || is.na(quiet))
    stop("quiet must be TRUE or FALSE.", call. = FALSE)
  placement <- match.arg(placement, c("hip", "wrist"), several.ok = TRUE)
  rows <- lapply(placement, function(place) {
    rec <- model_record(place)
    target <- model_path(rec, cache_dir)
    if (file.exists(target) && !overwrite) {
      if (!identical(sha256_file(target), rec$sha256)) stop("Cached checkpoint failed checksum: ", target, call. = FALSE)
    } else {
      dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
      tmp <- tempfile("checkpoint-", tmpdir = dirname(target))
      on.exit(unlink(tmp), add = TRUE)
      if (!is.null(source_dir)) {
        if (!file.copy(file.path(source_dir, rec$filename), tmp)) stop("Checkpoint copy failed.", call. = FALSE)
      } else {
        if (!nzchar(base_url)) stop("Checkpoint hosting is not configured. Supply source_dir, or set options(chapr.model_base_url = <versioned release asset URL>).", call. = FALSE)
        url <- paste0(sub("/$", "", base_url), "/", rec$filename)
        if (utils::download.file(url, tmp, mode = "wb", method = "libcurl", quiet = quiet) != 0L) stop("Checkpoint download failed.", call. = FALSE)
      }
      if (!identical(sha256_file(tmp), rec$sha256)) stop("Downloaded checkpoint failed SHA-256 verification.", call. = FALSE)
      if (!replace_file(tmp, target)) stop("Could not install checkpoint.", call. = FALSE)
    }
    rec$path <- absolute_path(target)
    rec
  })
  do.call(rbind, rows)
}
