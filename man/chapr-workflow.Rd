\name{chapr-workflow}
\alias{chapr-workflow}
\title{Getting Started with chapr}
\description{A complete workflow from raw triaxial acceleration to daily posture
predictions. Start here when using chapr for the first time.}
\section{Installation and one-time setup}{
Run R commands in an R console. Install \code{remotes} with
\code{install.packages("remotes")}, then install the package with
\code{remotes::install_github("codoom1/chapr")}. Required R dependencies are
installed as needed. The public package source is at
\url{https://github.com/codoom1/chapr}. No prescribed working directory or renv
environment is required.

Alternatively, install a supplied \file{chapr_<version>.tar.gz} archive with
\code{install.packages(file.choose(), repos = NULL, type = "source")} after
installing \code{torch}, \code{abind}, \code{jsonlite}, and \code{digest}.

Load \code{library(chapr)} after installation. In an interactive R session,
torch can offer to install its computation runtime when first loaded; accept
the setup prompt. Prediction downloads the required model checkpoint if it is
not already installed. Initial runtime setup and checkpoint downloads require
internet access.

For a noninteractive session, or when automatic runtime setup is unavailable,
run \code{torch::install_torch()} explicitly and restart R if prompted. The
\code{TORCH_INSTALL=1} environment setting can also enable torch's automatic
runtime setup in noninteractive processes when set before torch is loaded.
See \code{\link{chapr-troubleshooting}} for installation failures.

Checkpoints can optionally be installed in advance with
\code{chapr::install_chap_models()}. Use \code{overwrite = FALSE} to verify
and reuse cached checkpoints instead of reinstalling them.
Preparation and preprocessing do not need runtime or model installation;
torch's interactive setup can be disabled with \code{TORCH_INSTALL=0} before
loading the package when only those stages are needed.
}
\section{Installed demonstration}{
After setup, run \code{demo("chapr", package = "chapr", ask = FALSE)} from any
working directory. This installed demonstration creates a 23-minute synthetic
recording, applies example sleep/non-wear intervals, and writes 126 wrist
predictions into a new temporary directory. In interactive R sessions it shows
the input, prepared manifest, window/annotation counts, and predictions, pausing
before each stage until Enter is pressed. The \code{ask = FALSE} argument skips
R's initial demo prompt; the stage pauses remain. Noninteractive scripts run
without pauses. The example objects remain available for inspection afterwards.
It requires the torch runtime and
downloads the wrist checkpoint if it is absent from the cache. All example data
are constructed by the demo; no participant recordings or source files are needed.
}
\section{Choose a model}{
\tabular{ll}{
Recording placement \tab Checkpoint \cr
Hip \tab \code{CHAP_ALL_ADULTS} \cr
Wrist \tab \code{CHAP2_SOL_WRIST_FT} (corrected SOL fine-tuned weights) \cr
}
Pass \code{placement = "hip"} or \code{placement = "wrist"} to
\code{predict_chap()}. The synthetic example below uses the wrist model to
demonstrate the interface; synthetic predictions do not measure model accuracy.
}
\section{Workflow and files}{
\enumerate{
\item \code{prepare_accelerometer()} reads acceleration, converts units to g,
and writes daily prepared RDS files.
\item \code{preprocess_chap()} averages samples to 10 Hz, creates 10-second
windows, and attaches optional annotations.
\item \code{predict_chap()} excludes flagged sleep and non-wear windows and
writes daily prediction CSVs with provenance JSON files.
}
Each function returns a \code{chap_manifest}, a data frame containing output
paths and stage-specific metadata. Pass the returned object directly into the
next stage. The manifest is an index; the acceleration and predictions live in
the files it references. Save manifests with \code{saveRDS()} and restore them
with \code{readRDS()} while keeping the referenced files available.
}
\section{Use your own recording}{
Replace the synthetic data frame in the example with a CSV path. Set
\code{input_frequency} to the actual sampling rate, \code{axis_cols} to the
three acceleration columns in X/Y/Z order, and \code{timezone} to the recording
clock's timezone. Character timestamps use \code{YYYY-MM-DD HH:MM:SS}; numeric
timestamps are Unix seconds. Use \code{units = "m/s2"} for acceleration in
metres per second squared. Rates must be integer multiples of 10 Hz.

Call \code{download_prepare_nhanes()} to download and prepare NHANES recordings,
or use \code{download_nhanes()} separately to inspect download status before
preparation. See \code{\link{download_nhanes}} for examples.
}
\section{Interpret the output}{
One prediction row represents one retained 10-second window. Its timestamp is
the window's start, formatted in the recording timezone. The probability is
\strong{P(not-sitting)}. At the default threshold, values below 0.5 produce
\code{sitting}; values at or above 0.5 produce \code{not-sitting}.

The default sequence is 42 windows, or seven minutes. With
\code{padding = "drop"}, an incomplete sequence at the end of an eligible
segment is omitted. Sleep, non-wear, and time gaps break segments. Calendar day
boundaries alone do not break prediction context when windows are contiguous.
See \code{\link{predict_chap}} for padding choices and output columns.
}
\seealso{\code{\link{chapr-data-formats}}, \code{\link{chapr-troubleshooting}},
\code{\link{prepare_accelerometer}}, \code{\link{preprocess_chap}},
\code{\link{predict_chap}}, \code{\link{install_chap_models}}}
\examples{
library(chapr)

# Seven minutes of synthetic acceleration in g at 10 Hz.
root <- tempfile("chapr-start-")
seconds <- (0:4199) / 10
recording <- data.frame(
  timestamp = 1577836800 + seconds,
  X = 0.1 * sin(seconds),
  Y = 0.1 * cos(seconds),
  Z = 1 + 0.05 * sin(seconds / 2)
)

prepared <- prepare_accelerometer(
  input = recording, output_dir = file.path(root, "prepared"),
  subject_id = "example01", input_frequency = 10, timezone = "UTC"
)
processed <- preprocess_chap(
  input = prepared, output_dir = file.path(root, "preprocessed"),
  timezone = "UTC"
)
processed[, c("subject_id", "date", "path")]

\dontrun{
# Requires the torch runtime; missing checkpoints download automatically.
results <- predict_chap(
  input = processed, placement = "wrist",
  output_dir = file.path(root, "predictions"), device = "cpu"
)
predictions <- read.csv(results$path[1])
head(predictions)
nrow(predictions) # 42 rows: one complete seven-minute sequence

# Keep these files to resume or audit a real analysis.
saveRDS(processed, file.path(root, "preprocessed-manifest.rds"))
saveRDS(results, file.path(root, "prediction-manifest.rds"))
}

# This example uses temporary files. Real analyses should use a study directory.
unlink(root, recursive = TRUE)
}
