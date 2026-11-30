# Run from any working directory: demo("chapr", package = "chapr", ask = FALSE)
# Requires the torch runtime. Missing wrist weights download on first use.
library(chapr)
if (!torch::torch_is_installed()) {
  stop("Install the computation runtime with torch::install_torch(), restart R if prompted, then rerun this demo.",
       call. = FALSE)
}

# A new temporary directory keeps each run independent of existing outputs.
root <- tempfile("chapr-demo-")
seconds <- (0:13799) / 10
recording <- data.frame(
  timestamp = 1577836800 + seconds,
  X = 0.1 * sin(seconds),
  Y = 0.1 * cos(seconds),
  Z = 1 + 0.05 * sin(seconds / 2)
)

prepared <- prepare_accelerometer(
  recording, output_dir = file.path(root, "prepared"),
  subject_id = "example01", input_frequency = 10, timezone = "UTC"
)

# Synthetic annotations demonstrate exclusion handling; no sleep is inferred.
sleep <- data.frame(
  ID = "example01", StartSleep = "2020-01-01 00:07:00",
  EndSleep = "2020-01-01 00:08:00"
)
nonwear <- data.frame(
  ID = "example01", Date.nw.start = "2020-01-01", Time.nw.start = "00:15",
  Date.nw.end = "2020-01-01", Time.nw.end = "00:16"
)
processed <- preprocess_chap(
  prepared, output_dir = file.path(root, "preprocessed"), timezone = "UTC",
  sleep_logs = sleep, non_wear_logs = nonwear
)

results <- predict_chap(
  processed, placement = "wrist", output_dir = file.path(root, "predictions"),
  device = "cpu", include_segment = TRUE
)
predictions <- read.csv(results$path[1])
print(results)
print(head(predictions))
print(table(predictions$segment)) # Three segments of 42 windows each
cat("Demo produced", nrow(predictions), "predictions.\n")
cat("Temporary output directory:", root, "\n")
# Synthetic outputs illustrate the interface, not accuracy in participant data.
