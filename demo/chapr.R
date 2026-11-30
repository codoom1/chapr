# Run from any working directory: demo("chapr", package = "chapr", ask = FALSE)
# Requires the torch runtime. Missing wrist weights download on first use.
library(chapr)
if (!torch::torch_is_installed()) {
  stop("Install the computation runtime with torch::install_torch(), restart R if prompted, then rerun this demo.",
       call. = FALSE)
}

pause_for_demo <- function(next_stage) {
  if (interactive()) {
    invisible(readline(paste0("\nPress Enter to continue to ", next_stage, "... ")))
  }
}

cat("\nCHAP posture prediction: a guided example\n")
cat("Inspect the displayed results at each stage, then press Enter to continue.\n")
cat("All recordings and annotations in this example are synthetic.\n")

# A new temporary directory keeps each run independent of existing outputs.
root <- tempfile("chapr-demo-")
cat("\nInput: 23 minutes of acceleration at 10 Hz, measured in g.\n")
seconds <- (0:13799) / 10
recording <- data.frame(
  timestamp = 1577836800 + seconds,
  X = 0.1 * sin(seconds),
  Y = 0.1 * cos(seconds),
  Z = 1 + 0.05 * sin(seconds / 2)
)
print(head(recording))
cat("Samples:", nrow(recording), "\n")
pause_for_demo("Stage 1: prepare the recording")

cat("\nStage 1: prepare the recording\n")
cat("prepare_accelerometer() writes one acceleration file per recording day.\n")
prepared <- prepare_accelerometer(
  recording, output_dir = file.path(root, "prepared"),
  subject_id = "example01", input_frequency = 10, timezone = "UTC"
)
print(prepared)
cat("The manifest above lists the prepared files for the next stage.\n")
pause_for_demo("Stage 2: preprocess and annotate")

cat("\nStage 2: preprocess and annotate\n")
cat("preprocess_chap() creates 10-second windows and applies supplied logs.\n")
# Synthetic annotations demonstrate exclusion handling; no sleep is inferred.
sleep <- data.frame(
  ID = "example01", StartSleep = "2020-01-01 00:07:00",
  EndSleep = "2020-01-01 00:08:00"
)
nonwear <- data.frame(
  ID = "example01", Date.nw.start = "2020-01-01", Time.nw.start = "00:15",
  Date.nw.end = "2020-01-01", Time.nw.end = "00:16"
)
cat("\nSleep interval:\n")
print(sleep)
cat("\nNon-wear interval:\n")
print(nonwear)
processed <- preprocess_chap(
  prepared, output_dir = file.path(root, "preprocessed"), timezone = "UTC",
  sleep_logs = sleep, non_wear_logs = nonwear
)
day <- readRDS(processed$path[1])
cat("\nWindow dimensions (windows, samples, axes):\n")
print(dim(day$data))
cat("Sleep windows:", sum(day$sleeping), "\n")
cat("Non-wear windows:", sum(day$non_wear), "\n")
cat("Eligible windows:", sum(day$sleeping == 0 & day$non_wear == 0), "\n")
pause_for_demo("Stage 3: predict posture")

cat("\nStage 3: predict posture\n")
cat("predict_chap() uses the wrist model and excludes flagged windows.\n")
results <- predict_chap(
  processed, placement = "wrist", output_dir = file.path(root, "predictions"),
  device = "cpu", include_segment = TRUE
)
predictions <- read.csv(results$path[1])
print(results)
print(head(predictions))
cat("\nPredictions per continuous eligible segment:\n")
print(table(predictions$segment)) # Three segments of 42 windows each
cat("Probability represents P(not-sitting); values >= 0.5 are not-sitting.\n")
cat("Demo produced", nrow(predictions), "predictions.\n")
cat("Temporary output directory:", root, "\n")
cat("Objects recording, prepared, processed, results, and predictions remain available for inspection.\n")
# Synthetic outputs illustrate the interface, not accuracy in participant data.
