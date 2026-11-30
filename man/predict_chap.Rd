\name{predict_chap}
\alias{predict_chap}
\title{Predict Posture with the Hip or Wrist CHAP Model}
\description{Use the all-adults hip checkpoint or corrected SOL fine-tuned wrist
checkpoint. Output probability is the probability of not-sitting.}
\usage{
predict_chap(input, placement, output_dir = "data/predictions",
  device = "auto", threshold = 0.5, padding = "drop",
  include_probability = TRUE, include_segment = FALSE,
  include_reference = FALSE, overwrite = TRUE,
  cache_dir = chap_model_cache(), timezone = NULL, quiet = FALSE)
}
\arguments{
\item{input}{A preprocessed manifest from \code{preprocess_chap()}, character
vector of preprocessed RDS paths, or directory searched recursively for RDS
files. Prepared raw RDS files are not prediction inputs.}
\item{placement}{Required: hip or wrist. Selects the corresponding fixed model.}
\item{output_dir}{Prediction root; subject/model subdirectories are created.}
\item{device}{\code{"auto"}, \code{"cpu"}, or \code{"cuda"}.
\code{"auto"} selects CUDA when available and CPU otherwise.}
\item{threshold}{Probability threshold between 0 and 1. Equality is not-sitting.}
\item{padding}{\code{"drop"}, \code{"zero"}, or \code{"wrap"} for incomplete
42-window sequences. See Sequence handling below; padding changes the context
used to predict tail windows.}
\item{include_probability}{Include P(not-sitting), enabled by default.}
\item{include_segment}{Include zero-based continuous awake/wear segment IDs.}
\item{include_reference}{Include independent reference_label annotations;
missing references are NA (empty CSV cells).}
\item{overwrite}{Logical; replace existing prediction CSVs and metadata.
Defaults to \code{TRUE}. Set \code{FALSE} to stop when a destination already exists.}
\item{cache_dir}{Directory containing checksum-verified model files.}
\item{timezone}{Required for compatible legacy RDS files without timezone metadata.
Otherwise read from preprocessing metadata.}
\item{quiet}{Logical; suppress prediction and checkpoint download progress when
\code{TRUE}. Defaults to \code{FALSE}. Errors and warnings are still reported.}
}
\value{A \code{chap_manifest} data frame with attribute
\code{stage = "predictions"} and one row per emitted subject-day CSV. Columns
are \code{subject_id}, \code{date}, \code{path} (absolute CSV path),
\code{model}, and \code{predictions} (number of emitted rows). A companion
metadata JSON is written alongside each CSV. Read predictions with
\code{read.csv(results$path[1])}; the returned object is a file manifest rather
than the prediction table itself.}
\details{Daily CSVs are accompanied by metadata JSON files containing the model
version, checksum, threshold, timezone, device, and source files. Sleep, non-wear,
and timing gaps break segments. Sequence tails carry across adjacent days;
incomplete tails at actual segment ends follow the padding policy. Model weights
are checked against the packaged registry; arbitrary checkpoints are unsupported.
Torch's backend must be installed separately with torch::install_torch().}
\section{Progress reporting}{
Messages identify checkpoint verification and model loading, input indexing,
participants and daily files, eligible/excluded window counts, inference batches,
and daily outputs. Batch counts refer to each inference call within a continuous
segment, not to a percentage of the entire recording. Large operations can take
time between messages. Completion is reported after prediction and metadata
files have been written. Set \code{quiet = TRUE} to suppress progress without
changing predictions. Torch runtime setup may emit its own messages.
}
\section{Sequence handling}{
Only windows with both sleep and non-wear flags equal to zero are eligible.
Sleep, non-wear, and timing gaps terminate a continuous segment. Eligible
windows across adjacent daily files retain context when their timestamps are
contiguous and their subject/timezone agree. Files for a subject may not overlap.

Each model sequence contains 42 windows, or seven minutes. At the end of a
segment, \code{"drop"} discards a tail shorter than 42 windows;
\code{"zero"} fills missing context with zeros and emits only real windows;
\code{"wrap"} uses the final complete 42-window context to predict the tail
and requires at least 42 windows in each eligible segment. A segment of 50
windows produces 42 rows with \code{"drop"}, or 50 with \code{"zero"} or
\code{"wrap"}. A 20-window segment produces no rows with \code{"drop"},
20 with \code{"zero"}, and an error with \code{"wrap"}.

If no rows are eligible for a subject, the function raises an error rather than
writing an empty prediction file. A date containing only excluded or dropped
windows has no emitted CSV. Padding preserves row coverage by changing sequence
context; it does not establish accuracy for short recordings.
}
\section{Output columns}{
\describe{
\item{timestamp}{Window start in local \code{YYYY-MM-DD HH:MM:SS} format;
the timezone is recorded in the companion JSON.}
\item{probability}{P(not-sitting), included by default.}
\item{prediction}{\code{sitting} when probability is below \code{threshold};
\code{not-sitting} otherwise, including equality.}
\item{segment}{Optional zero-based eligible-segment ID within each subject.}
\item{reference_label}{Optional independent annotation: \code{sitting},
\code{not-sitting}, or \code{NA}, written as an empty cell.}
}
Files use \file{<output_dir>/<subject>/<model>/<date>.csv} and
\file{<date>.metadata.json}. Existing destinations are replaced by default. Set
\code{overwrite = FALSE} to protect them. See \code{\link{chapr-data-formats}} for provenance
fields and internal annotation codes.
}
\seealso{\code{\link{preprocess_chap}}, \code{\link{install_chap_models}},
\code{\link{chapr-workflow}}, \code{\link{chapr-troubleshooting}}}
\examples{
# Fifty windows: one complete 42-window sequence plus an eight-window tail.
root <- tempfile("chapr-predict-")
seconds <- (0:4999) / 10
x <- data.frame(timestamp = 1577836800 + seconds,
                X = 0.1 * sin(seconds), Y = 0.1 * cos(seconds), Z = 1)
prepared <- prepare_accelerometer(
  x, file.path(root, "prepared"), "example", 10, "UTC"
)
processed <- preprocess_chap(
  prepared, file.path(root, "processed"), timezone = "UTC"
)

\dontrun{
# One-time setup: install the runtime and checkpoints if needed.
# If installing the runtime, restart R and rerun this example afterwards.
torch::install_torch()
install_chap_models()

results <- predict_chap(
  processed, placement = "wrist", output_dir = file.path(root, "wrist"),
  device = "cpu", include_segment = TRUE
)
predictions <- read.csv(results$path[1])
head(predictions) # probability is P(not-sitting)
nrow(predictions) # 42: default padding drops the eight-window tail

# Choose the hip checkpoint explicitly for a hip recording.
hip_results <- predict_chap(
  processed, placement = "hip", output_dir = file.path(root, "hip"),
  device = "cpu"
)

# Keep incomplete sequence tails with zero padding; use a separate output.
padded <- predict_chap(
  processed, placement = "wrist", output_dir = file.path(root, "padded"),
  device = "cpu", padding = "zero", include_reference = TRUE
)
nrow(read.csv(padded$path[1])) # 50: zero padding retains all real windows
}
unlink(root, recursive = TRUE)
}
