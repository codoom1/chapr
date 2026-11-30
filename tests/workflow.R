library(chapr)
root <- tempfile("chapr-tests-")
dir.create(root)
expect_error <- function(expr) {
  failed <- tryCatch({ force(expr); FALSE }, error = function(e) TRUE)
  stopifnot(failed)
}
start <- as.numeric(as.POSIXct("2020-01-01 00:00:00", tz = "UTC"))
n <- 138L * 100L
recording <- data.frame(timestamp = start + (seq_len(n) - 1L) / 10,
                        X = sin(seq_len(n) / 10), Y = 0, Z = 1)
progress_messages <- capture.output(
  prepared <- prepare_accelerometer(recording, file.path(root, "prepared"), "dummy_logs", 10, "UTC"),
  type = "message"
)
stopifnot(inherits(prepared, "chap_manifest"), file.exists(prepared$path))
# Quiet mode suppresses progress without changing the prepared recording.
quiet_messages <- capture.output(
  quiet_prepared <- prepare_accelerometer(recording, file.path(root, "quiet"), "dummy_logs", 10, "UTC", quiet = TRUE),
  type = "message"
)
stopifnot(length(progress_messages) > 0L, length(quiet_messages) == 0L,
          identical(readRDS(prepared$path), readRDS(quiet_prepared$path)))
expect_error(prepare_accelerometer(recording, tempfile(), "dummy_logs", 10, "UTC", quiet = NA))
expect_error(prepare_accelerometer(recording, file.path(root, "prepared"), "dummy_logs", 10, "UTC", overwrite = FALSE))
# Preparation replaces existing files by default, including updated samples.
replacement <- recording
replacement$X <- replacement$X + 1
replaced <- prepare_accelerometer(replacement, file.path(root, "quiet"), "dummy_logs", 10, "UTC", quiet = TRUE)
stopifnot(identical(replaced$path, quiet_prepared$path),
          identical(readRDS(replaced$path)$data[, 1], replacement$X))
expect_error(prepare_accelerometer(recording, tempfile(), "../escape", 10, "UTC"))
expect_error(prepare_accelerometer(recording, tempfile(), "dummy_logs", 25, "UTC"))
expect_error(prepare_accelerometer(recording, tempfile(), "dummy_logs", 10, "invalid/zone"))
duplicate <- recording; duplicate$timestamp[2] <- duplicate$timestamp[1]
expect_error(prepare_accelerometer(duplicate, tempfile(), "dummy_logs", 10, "UTC"))
fixtures <- system.file("extdata", package = "chapr")
sleep <- file.path(fixtures, "sleep_logs.csv")
nonwear <- file.path(fixtures, "non_wear_times.csv")
reference <- data.frame(ID = "dummy_logs", start = "2020-01-01 00:00:00", end = "2020-01-01 00:06:59", label = 0)
logged_messages <- capture.output(
  logged <- preprocess_chap(prepared, file.path(root, "logged"), "UTC", sleep, nonwear, reference_labels = reference),
  type = "message"
)
alternate_messages <- capture.output(
  alternate <- preprocess_chap(prepared, file.path(root, "alternate"), "UTC", file.path(fixtures, "sleep_intervals.csv"), nonwear, reference_labels = reference, quiet = TRUE),
  type = "message"
)
stopifnot(length(logged_messages) > 0L, length(alternate_messages) == 0L)
expect_error(preprocess_chap(prepared, tempfile(), "UTC", quiet = NA))
baseline <- preprocess_chap(prepared, file.path(root, "baseline"), "UTC")
a <- readRDS(logged$path); b <- readRDS(alternate$path); c <- readRDS(baseline$path)
stopifnot(identical(a, b), identical(dim(a$data), c(138L, 100L, 3L)))
stopifnot(identical(which(a$sleeping == 1L), 43:48), identical(which(a$non_wear == 1L), 91:96))
stopifnot(all(a$label[1:42] == 0L), all(a$label[43:138] == -1L))
stopifnot(all(c$sleeping == 0L), all(c$non_wear == 0L), identical(a$data, c$data))
# Rerunning preprocessing updates existing files by default when logs change.
updated <- preprocess_chap(prepared, file.path(root, "alternate"), "UTC", quiet = TRUE)
stopifnot(identical(updated$path, alternate$path), identical(readRDS(updated$path), c))
expect_error(preprocess_chap(prepared, file.path(root, "alternate"), "UTC", overwrite = FALSE, quiet = TRUE))
expect_error(preprocess_chap(prepared, tempfile(), "America/New_York"))
bad_sleep <- data.frame(ID = "dummy_logs", StartSleep = "2020-01-01 00:08:00", EndSleep = "2020-01-01 00:07:00")
expect_error(preprocess_chap(prepared, tempfile(), "UTC", sleep_logs = bad_sleep))
expect_error(preprocess_chap(prepared, tempfile(), "UTC", reference_labels = rbind(reference, reference)))
valid <- data.frame(ID = "dummy_logs", Date.valid.day = "2020-01-02")
excluded <- preprocess_chap(prepared, file.path(root, "excluded"), "UTC", valid_days = valid)
stopifnot(all(readRDS(excluded$path)$non_wear == 1L))
# Non-overlapping means, unit conversion, timestamp-less input, and custom axes.
raw <- data.frame(ax = rep(c(0, 3, 6), 100L), ay = 0, az = 9.80665)
means <- prepare_accelerometer(raw, tempfile(), "00001", 30, "UTC", axis_cols = c("ax", "ay", "az"), units = "m/s2", start_time = start)
processed <- preprocess_chap(means, tempfile(), "UTC")
day <- readRDS(processed$path)
stopifnot(max(abs(day$data[1,,1] - 3 / 9.80665)) < 1e-12, all(day$data[1,,3] == 1))
# A CSV ID with leading zeros stays a string during metadata parsing.
zeros <- file.path(root, "zeros.csv")
writeLines(c("ID,StartSleep,EndSleep", "00001,2020-01-01 00:00:00,2020-01-01 00:00:09"), zeros)
zero_logged <- preprocess_chap(means, tempfile(), "UTC", sleep_logs = zeros)
stopifnot(readRDS(zero_logged$path)$sleeping == 1L)
# A gap restarts windows, instead of joining samples across missing time.
gap <- recording[1:400, ]; gap$timestamp[201:400] <- gap$timestamp[201:400] + 60
pg <- prepare_accelerometer(gap, tempfile(), "gap", 10, "UTC")
gd <- readRDS(preprocess_chap(pg, tempfile(), "UTC")$path)
stopifnot(length(gd$time) == 4L, identical(diff(gd$time), c(10, 70, 10)))
# Local calendar boundaries (not UTC boundaries) determine prepared day files.
midnight <- recording[1:200, ]
midnight$timestamp <- as.numeric(as.POSIXct("2020-01-01 23:59:50", tz = "America/New_York")) + (0:199) / 10
pm <- prepare_accelerometer(midnight, tempfile(), "midnight", 10, "America/New_York")
stopifnot(identical(pm$date, c("2020-01-01", "2020-01-02")))
multi_day <- preprocess_chap(pm, tempfile(), "America/New_York", quiet = TRUE)
stopifnot(nrow(multi_day) == 2L, identical(multi_day$date, pm$date))
# NHANES adapter, offline archive download, cache reuse, and extraction.
raw_dir <- file.path(root, "raw", "2011-12"); dir.create(raw_dir, recursive = TRUE)
sensor_dir <- file.path(root, "sensors"); dir.create(sensor_dir)
sensor_name <- "62163_2020-01-01-00-00-00-000.sensor.csv.gz"
con <- gzfile(file.path(sensor_dir, sensor_name), "wt")
utils::write.csv(data.frame(X = rep(0, 800L), Y = 0, Z = 1), con, row.names = FALSE); close(con)
# Real archives also contain companion logs that are not acceleration inputs.
log_name <- "62163_Logs.csv"
writeLines(c("event,time", "start,2020-01-01"), file.path(sensor_dir, log_name))
dir.create(file.path(sensor_dir, "nested"))
second_sensor <- file.path("nested", "GT3XPLUS-AccelerationCalibrated.TEST.2020-01-01-00-00-10-000-P0000.sensor.csv")
utils::write.csv(data.frame(X = rep(0, 800L), Y = 0, Z = 1),
                 file.path(sensor_dir, second_sensor), row.names = FALSE)
archive <- file.path(raw_dir, "62163.tar.bz2")
old <- setwd(sensor_dir)
utils::tar(archive, files = c(sensor_name, second_sensor, log_name), compression = "bzip2", tar = "internal")
setwd(old)
downloaded <- download_nhanes("62163", "2011-12", file.path(root, "raw"), quiet = TRUE, overwrite = FALSE)
stopifnot(downloaded$status == "success", file.exists(downloaded$archive), dir.exists(downloaded$extracted_dir))
again <- download_nhanes("62163", "2011-12", file.path(root, "raw"), quiet = TRUE, overwrite = FALSE)
stopifnot(identical(downloaded$sha256, again$sha256))
np <- prepare_accelerometer(downloaded, tempfile(), timezone = "UTC")
stopifnot(np$input_frequency == 80, nrow(readRDS(np$path)$data) == 1600L,
          length(readRDS(np$path)$source) == 2L,
          !any(grepl("Logs", readRDS(np$path)$source)))
nd <- preprocess_chap(np, tempfile(), "UTC")
stopifnot(identical(dim(readRDS(nd$path)$data), c(2L, 100L, 3L)))
# Quiet propagates through both NHANES helpers while cached downloads are reused.
manifest_messages <- capture.output(
  quiet_np <- prepare_accelerometer(downloaded, tempfile(), timezone = "UTC", quiet = TRUE),
  type = "message"
)
combined_messages <- capture.output(
  combined <- download_prepare_nhanes("62163", "2011-12", raw_dir = file.path(root, "raw"),
    output_dir = tempfile(), timezone = "UTC", quiet = TRUE, overwrite = FALSE),
  type = "message"
)
stopifnot(length(manifest_messages) == 0L, length(combined_messages) == 0L,
          identical(readRDS(np$path), readRDS(quiet_np$path)),
          identical(readRDS(np$path), readRDS(combined$path)))
# Automatic directory discovery and explicit NHANES path lists also skip logs.
auto_nhanes <- prepare_accelerometer(downloaded$extracted_dir, tempfile(), "62163", 80, "UTC")
listed_nhanes <- prepare_accelerometer(
  list.files(sensor_dir, full.names = TRUE, recursive = TRUE),
  tempfile(), "62163", 80, "UTC", format = "nhanes"
)
stopifnot(identical(readRDS(np$path)$data, readRDS(auto_nhanes$path)$data),
          identical(readRDS(np$path)$data, readRDS(listed_nhanes$path)$data))
logs_only <- file.path(root, "logs-only"); dir.create(logs_only)
file.copy(file.path(sensor_dir, log_name), logs_only)
missing_sensor <- tryCatch(
  prepare_accelerometer(logs_only, tempfile(), "62163", 80, "UTC", format = "nhanes"),
  error = function(e) conditionMessage(e)
)
stopifnot(identical(missing_sensor, "No NHANES sensor CSV files found."))
# Malformed sensor filenames still fail validation rather than being skipped.
malformed <- file.path(root, "missing-date.sensor.csv")
file.copy(file.path(sensor_dir, second_sensor), malformed)
expect_error(prepare_accelerometer(malformed, tempfile(), "62163", 80, "UTC", format = "nhanes"))
fetch <- getFromNamespace("fetch_archive", "chapr")
copy_archive <- file.path(root, "copied.tar.bz2")
archive_url <- paste0("file://", if (.Platform$OS.type == "windows") "/" else "", normalizePath(archive, winslash = "/"))
fetch(utils::URLencode(archive_url), copy_archive, timeout = 10, retries = 0L, quiet = TRUE)
stopifnot(identical(digest::digest(file = archive, algo = "sha256"), digest::digest(file = copy_archive, algo = "sha256")))
# A failed replacement download preserves an existing completed destination.
bad_archive <- file.path(root, "invalid.tar.bz2")
writeLines("not an archive", bad_archive)
bad_url <- paste0("file://", if (.Platform$OS.type == "windows") "/" else "", normalizePath(bad_archive, winslash = "/"))
expect_error(suppressWarnings(fetch(utils::URLencode(bad_url), copy_archive, timeout = 10, retries = 0L, quiet = TRUE)))
stopifnot(identical(digest::digest(file = archive, algo = "sha256"), digest::digest(file = copy_archive, algo = "sha256")))
expect_error(download_nhanes("62163", "unsupported"))
# An ActiGraph export uses its own header start time and standard axis columns.
ag <- file.path(root, "actigraph.csv")
header <- c("Data File Created By ActiGraph", "Serial: TEST", "Start Time 00:00:00", "Start Date 01/01/2020", rep("header", 6), "Accelerometer X,Accelerometer Y,Accelerometer Z")
writeLines(c(header, rep("0,0,1", 300L)), ag)
agp <- prepare_accelerometer(ag, tempfile(), "actigraph", 30, "UTC")
stopifnot(readRDS(agp$path)$time[1L] == start)
# Registry allows exactly two placements; no external backend or weights needed.
registry <- chap_model_info()
stopifnot(identical(registry$placement, c("hip", "wrist")), all(nchar(registry$sha256) == 64L))
expect_error(install_chap_models("ensemble"))
expect_error(install_chap_models(quiet = NA))
expect_error(predict_chap(NULL, "wrist", quiet = NA))
expect_error(install_chap_models("hip", cache_dir = tempfile(), base_url = ""))
unlink(root, recursive = TRUE)
cat("PASS: preparation, metadata, units, timing gaps, calendar boundaries, NHANES adapter, offline download, and registry.\n")
