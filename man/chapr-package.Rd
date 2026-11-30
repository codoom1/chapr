\name{chapr-package}
\alias{chapr-package}
\alias{chapr}
\docType{package}
\title{Accelerometer Preparation and CHAP Posture Prediction}
\description{Download NHANES recordings, standardize triaxial acceleration,
preprocess 10-second windows, and predict sitting versus not-sitting using
one hip or one wrist CNN-BiLSTM checkpoint.}
\details{The hip model is \code{CHAP_ALL_ADULTS}. The wrist model is the corrected
\code{CHAP2_SOL_WRIST_FT}. Both take acceleration in g at 10 Hz, in 10-second
windows grouped into 42-window sequences. Prediction probabilities represent
P(not-sitting). Sleep and non-wear are supplied annotations, not predictions.
All timestamps use an explicitly declared recording timezone.}
\section{User guides}{
For an installed synthetic demonstration, run
\code{demo("chapr", package = "chapr", ask = FALSE)} after setting up the
torch runtime. It works from any working directory.
\describe{
\item{\code{\link{chapr-workflow}}}{Installation, model setup, and a complete
synthetic workflow. Start here for first use.}
\item{\code{\link{chapr-data-formats}}}{Raw acceleration, timezones, annotation
schemas, manifests, and output columns.}
\item{\code{\link{chapr-troubleshooting}}}{Setup, download, and prediction
errors, with reproducibility guidance.}
}
}
\section{Function reference}{
\tabular{ll}{
\code{\link{download_nhanes}} \tab Download NHANES participant archives. \cr
\code{\link{download_prepare_nhanes}} \tab Download and prepare NHANES data. \cr
\code{\link{prepare_accelerometer}} \tab Write daily acceleration RDS files. \cr
\code{\link{preprocess_chap}} \tab Create model windows and attach annotations. \cr
\code{\link{predict_chap}} \tab Write posture predictions and provenance. \cr
\code{\link{install_chap_models}} \tab Install and verify checkpoints. \cr
\code{\link{chap_model_info}} \tab Inspect the checkpoint registry. \cr
\code{\link{chap_model_cache}} \tab Locate the persistent checkpoint cache. \cr
}
}
\seealso{\code{\link{chapr-workflow}}, \code{\link{chapr-data-formats}},
\code{\link{chapr-troubleshooting}}}
\keyword{package}
\examples{
# Complete synthetic preparation workflow; no participant downloads needed.
root <- tempfile("chapr-workflow-")
seconds <- (0:4199) / 10
recording <- data.frame(
  timestamp = 1577836800 + seconds,
  X = 0.1 * sin(seconds), Y = 0.1 * cos(seconds), Z = 1
)
prepared <- prepare_accelerometer(
  recording, file.path(root, "prepared"), "example", 10, "UTC"
)
processed <- preprocess_chap(
  prepared, file.path(root, "processed"), timezone = "UTC"
)
processed

\dontrun{
# Requires installed torch runtime; checkpoints download if missing.
install_chap_models()
results <- predict_chap(
  processed, placement = "wrist", output_dir = file.path(root, "predictions"),
  device = "cpu"
)
head(read.csv(results$path[1]))
}
unlink(root, recursive = TRUE)
}
