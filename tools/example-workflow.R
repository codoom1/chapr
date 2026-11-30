# Run from the package root: Rscript tools/example-workflow.R
library(chapr)
invisible(install_chap_models(source_dir = "model-assets"))
root <- file.path("data", "tmp", "chapr-example")
# Synthetic 23-minute recording in g. No participant data are downloaded.
n <- 23L * 60L * 10L
seconds <- (seq_len(n) - 1L) / 10
recording <- data.frame(
  timestamp = as.numeric(as.POSIXct("2020-01-01 00:00:00", tz = "UTC")) + seconds,
  X = 0.1 * sin(seconds), Y = 0.1 * cos(seconds), Z = 1 + 0.05 * sin(seconds / 2)
)
prepared <- prepare_accelerometer(
  recording, file.path(root, "prepared"), "dummy_logs", 10, "UTC", overwrite = TRUE
)
logs <- system.file("extdata", package = "chapr")
processed <- preprocess_chap(
  prepared, file.path(root, "preprocessed"), timezone = "UTC",
  sleep_logs = file.path(logs, "sleep_logs.csv"),
  non_wear_logs = file.path(logs, "non_wear_times.csv"), overwrite = TRUE
)
results <- predict_chap(
  processed, placement = "wrist", output_dir = file.path(root, "predictions"),
  device = "cpu", include_segment = TRUE, overwrite = TRUE
)
print(results)
print(utils::head(utils::read.csv(results$path)))
