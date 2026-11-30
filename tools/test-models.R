# Installed-package integration test. Run from the package root.
library(chapr)
stopifnot(dir.exists("model-assets"), dir.exists("tools/reference"))
root <- file.path("data", "tmp", "chapr-package-validation")
unlink(root, recursive = TRUE)
dir.create(root, recursive = TRUE)
cache <- file.path(root, "cache")
install_chap_models(source_dir = "model-assets", cache_dir = cache)
# Run the routine preprocessing tests too, retaining their fixture construction
# independently of the package's prediction implementation.
start <- as.numeric(as.POSIXct("2020-01-01 00:00:00", tz = "UTC"))
n <- 138L * 100L
raw <- data.frame(timestamp = start + (seq_len(n) - 1L) / 10,
                  X = 0.1 * sin((seq_len(n) - 1L) / 10),
                  Y = 0.1 * cos((seq_len(n) - 1L) / 10),
                  Z = 1 + 0.05 * sin((seq_len(n) - 1L) / 20))
prepared <- prepare_accelerometer(raw, file.path(root, "prepared"), "dummy_logs", 10, "UTC")
fixtures <- system.file("extdata", package = "chapr")
reference <- data.frame(ID = "dummy_logs", start = "2020-01-01 00:00:00", end = "2020-01-01 00:06:59", label = 0)
processed <- preprocess_chap(prepared, file.path(root, "processed"), "UTC",
  sleep_logs = file.path(fixtures, "sleep_logs.csv"),
  non_wear_logs = file.path(fixtures, "non_wear_times.csv"), reference_labels = reference)
day <- readRDS(processed$path)
# A local release mirror exercises first-use downloads without network access.
quiet_cache <- file.path(root, "quiet_cache")
previous_base_url <- getOption("chapr.model_base_url")
options(chapr.model_base_url = utils::URLencode(paste0("file://",
  if (.Platform$OS.type == "windows") "/" else "", normalizePath("model-assets", winslash = "/"))))
# Compare with frozen outputs validated against the original implementation.
for (placement in c("hip", "wrist")) {
  progress_messages <- capture.output(
    out <- predict_chap(processed, placement, file.path(root, "predictions"), device = "cpu",
      include_segment = TRUE, include_reference = TRUE, cache_dir = cache),
    type = "message"
  )
  quiet_messages <- capture.output(
    quiet_out <- predict_chap(processed, placement, file.path(root, "quiet_predictions"), device = "cpu",
      include_segment = TRUE, include_reference = TRUE, cache_dir = quiet_cache, quiet = TRUE),
    type = "message"
  )
  stopifnot(length(progress_messages) > 0L, length(quiet_messages) == 0L,
            identical(readLines(out$path), readLines(quiet_out$path)),
            identical(readLines(sub("[.]csv$", ".metadata.json", out$path)),
                      readLines(sub("[.]csv$", ".metadata.json", quiet_out$path))))
  csv <- utils::read.csv(out$path, stringsAsFactors = FALSE, na.strings = "")
  stopifnot(nrow(csv) == 126L, identical(csv$segment, rep(0:2, each = 42L)))
  stopifnot(all(csv$reference_label[1:42] == "sitting"), all(is.na(csv$reference_label[43:126])))
  stopifnot(identical(csv$timestamp, format(as.POSIXct(day$time[day$sleeping == 0 & day$non_wear == 0], origin = "1970-01-01", tz = "UTC"), "%Y-%m-%d %H:%M:%S")))
  expected <- utils::read.csv(file.path("tools", "reference", paste0(placement, ".csv")))$probability
  stopifnot(max(abs(csv$probability - expected)) < 1e-6)
  stopifnot(identical(csv$prediction, ifelse(expected >= 0.5, "not-sitting", "sitting")))
  # Threshold 0 and 1 boundary behavior and optional column schema.
  if (placement == "wrist") {
    boundary <- predict_chap(processed, placement, file.path(root, "threshold"), device = "cpu",
      threshold = 0, include_probability = FALSE, cache_dir = cache)
    boundary_csv <- utils::read.csv(boundary$path)
    stopifnot(identical(names(boundary_csv), c("timestamp", "prediction")), all(boundary_csv$prediction == "not-sitting"))
  }
  cat("PASS:", placement, "model agrees with original inference; sleep/non-wear exclusions and reference columns verified.\n")
}
options(chapr.model_base_url = previous_base_url)
# A zero-logit mock tests exact probability 0.5 through the actual inference path.
infer <- getFromNamespace("segment_predict", "chapr")
zero_model <- function(x) torch::torch_zeros(c(as.integer(x$size(1) / 42L), 42L))
boundary <- torch::with_no_grad(infer(zero_model, array(0, c(42L,100L,3L)), 42L, return_probabilities = TRUE))
stopifnot(all(boundary$probability == 0.5), all(boundary$prediction == 1L))
# Multiple inference batches report progress without changing their outputs.
batch_messages <- capture.output(
  batched <- torch::with_no_grad(infer(zero_model, array(0, c(126L,100L,3L)), 42L,
    return_probabilities = TRUE, batch_n_seq = 1L, quiet = FALSE)),
  type = "message"
)
stopifnot(length(batch_messages) == 3L, length(batched$prediction) == 126L,
          all(batched$probability == 0.5), all(batched$prediction == 1L))
# 84 windows split 20/64 across midnight must retain the same 42-window context.
cross <- day
cross$time <- as.numeric(as.POSIXct("2020-01-01 23:56:40", tz = "UTC")) + (0:83) * 10
cross$data <- day$data[1:84,,,drop = FALSE]
cross$sleeping <- integer(84); cross$non_wear <- integer(84); cross$label <- rep(-1L,84)
cross$subject_id <- "crossday"
input_dir <- file.path(root,"crossday"); dir.create(input_dir)
for (indices in list(1:20,21:84)) {
  piece <- cross
  for (field in c("time","sleeping","non_wear","label")) piece[[field]] <- cross[[field]][indices]
  piece$data <- cross$data[indices,,,drop=FALSE]
  date <- format(as.POSIXct(piece$time[1],origin="1970-01-01",tz="UTC"),"%Y-%m-%d")
  saveRDS(piece,file.path(input_dir,paste0(date,".rds")))
}
result <- predict_chap(input_dir,"wrist",file.path(root,"cross_predictions"),device="cpu",cache_dir=cache)
actual <- do.call(rbind,lapply(result$path,utils::read.csv))
expected <- unlist(lapply(c("2020-01-01", "2020-01-02"), function(date) {
  utils::read.csv(file.path("tools", "reference", paste0("crossday-", date, ".csv")))$probability
}), use.names = FALSE)
stopifnot(nrow(actual)==84L,max(abs(actual$probability-expected))<1e-6)
# A gap between files breaks context; zero padding keeps the 20+64 real windows.
gap_piece <- readRDS(file.path(input_dir,"2020-01-02.rds")); gap_piece$time <- gap_piece$time+60
saveRDS(gap_piece,file.path(input_dir,"2020-01-02.rds"))

gapped <- predict_chap(input_dir,"wrist",file.path(root,"gap_predictions"),device="cpu",padding="zero",include_segment=TRUE,cache_dir=cache)
gap_csv <- do.call(rbind,lapply(gapped$path,utils::read.csv))
stopifnot(nrow(gap_csv)==84L,identical(gap_csv$segment,c(rep(0L,20L),rep(1L,64L))))
failed <- tryCatch({predict_chap(input_dir,"wrist",file.path(root,"wrap_short"),device="cpu",padding="wrap",cache_dir=cache);FALSE},error=function(e) TRUE)
stopifnot(failed)
# Rerunning prediction replaces both CSV and provenance with the new settings.
updated <- predict_chap(processed, "wrist", file.path(root, "predictions"),
  device = "cpu", threshold = 0, cache_dir = cache, quiet = TRUE)
stopifnot(all(utils::read.csv(updated$path)$prediction == "not-sitting"),
          jsonlite::read_json(sub("[.]csv$", ".metadata.json", updated$path))$threshold == 0)
protected <- tryCatch({
  predict_chap(processed, "wrist", file.path(root, "predictions"), device = "cpu",
    cache_dir = cache, overwrite = FALSE, quiet = TRUE)
  FALSE
}, error = function(e) TRUE)
stopifnot(protected)
# Refuse corrupted cached checkpoints before reading them.
registry <- chap_model_info()
corrupt <- file.path(cache,"1.0.0","CHAP_ALL_ADULTS.rds")
writeLines("corrupt",corrupt)
failed <- tryCatch({install_chap_models("hip",cache_dir=cache,overwrite=FALSE);FALSE},error=function(e) TRUE)
stopifnot(failed)
install_chap_models("hip",source_dir="model-assets",cache_dir=cache)
cat("PASS: exact 0.5 threshold, cross-midnight sequence context, gap segmentation, zero/wrap padding, and checksum rejection.\n")
cat("Integration outputs:",normalizePath(root),"\n")
