\name{preprocess_chap}
\alias{preprocess_chap}
\title{Preprocess Prepared Acceleration for CHAP}
\description{Average raw samples to 10 Hz and construct 10-second windows, with
optional sleep, non-wear, valid-day, and reference annotations.}
\usage{
preprocess_chap(input, output_dir = "data/preprocessed", timezone,
  sleep_logs = NULL, non_wear_logs = NULL, valid_days = NULL,
  reference_labels = NULL, overwrite = TRUE, quiet = FALSE)
}
\arguments{
\item{input}{A prepared manifest from \code{prepare_accelerometer()}, character
vector of prepared RDS paths, or directory searched recursively for RDS files.
Prepared files must contain \code{chap_acceleration} records in g.}
\item{output_dir}{Root directory for preprocessed RDS files, written under
\file{<output_dir>/<subject_id>/<date>.rds}. Keep separate from prepared inputs.}
\item{timezone}{Named Olson timezone; must match prepared inputs.}
\item{sleep_logs}{CSV path or data frame with either ID, Date.in.bed, Time.in.bed,
Date.out.bed, Time.out.bed; or ID, StartSleep, EndSleep. Five-column dates use
MM/DD/YYYY with HH:MM times. Three-column datetimes use YYYY-MM-DD HH:MM:SS.}
\item{non_wear_logs}{CSV path or data frame with ID, Date.nw.start, Time.nw.start,
Date.nw.end, Time.nw.end. Dates use MM/DD/YYYY or YYYY-MM-DD; times use HH:MM.}
\item{valid_days}{CSV path or data frame with ID, Date.valid.day. Listed subjects'
unlisted dates are flagged as non-wear. Subjects absent from the table receive
a warning and no date restriction. Dates use MM/DD/YYYY or YYYY-MM-DD.}
\item{reference_labels}{CSV path or data frame with ID, start, end, label.
Datetimes use YYYY-MM-DD HH:MM:SS or POSIXct. Labels are 0 for sitting and 1 for
not-sitting. Intervals must not overlap for a subject.}
\item{overwrite}{Logical; replace existing preprocessed outputs. Defaults to
\code{TRUE}. Set \code{FALSE} to stop when a destination already exists.}
\item{quiet}{Logical; suppress preprocessing progress messages when
\code{TRUE}. Defaults to \code{FALSE}. Errors and warnings are still reported.}
}
\value{A \code{chap_manifest} data frame with attribute
\code{stage = "preprocessed"} and one row per subject-day output. Columns are
\code{subject_id}, \code{date}, \code{path} (absolute RDS path),
\code{input_frequency} (10 Hz), and \code{timezone}. Pass it to
\code{predict_chap()}. Files contain a window-by-100-by-3 acceleration array,
window start timestamps, 0/1 sleep and non-wear flags, reference codes
(-1 missing, 0 sitting, 1 not-sitting), and preprocessing metadata.}
\details{CSV IDs are read as strings to preserve leading zeros. Interval endpoints
are inclusive. Window flags and labels use the most common downsampled sample
annotation; ties use the smallest numeric value. Missing references become -1.
No sleep or non-wear is inferred when logs are absent. Annotations attach flags;
flagged windows remain in the RDS and are excluded during prediction.
Sleep intervals flag the entire supplied in-bed period. Reference labels are
independent of predictions and do not determine the model's output.

Gaps restart windowing; incomplete raw windows at the end of each continuous
run in a daily file are dropped. Raw samples are not combined across daily
files. Data are processed one daily file at a time. An error is raised if an
input file has no complete 10-second windows. See the data-format guide for
exact annotation schemas and tie behavior.}
\section{Progress reporting}{
Messages identify each daily input, window construction, output writing, and
completion. After writing a file, the function reports window counts for sleep,
non-wear, and eligibility for prediction. Sleep and non-wear counts can overlap;
eligible windows have neither flag. A large daily input can take time between
messages. Set \code{quiet = TRUE} to suppress progress without changing outputs.
}
\seealso{\code{\link{chapr-data-formats}}, \code{\link{prepare_accelerometer}},
\code{\link{predict_chap}}, \code{\link{chapr-troubleshooting}}}
\examples{
# Create a synthetic two-minute recording at 10 Hz.
root <- tempfile("chapr-preprocess-")
x <- data.frame(timestamp = 1577836800 + (0:1199) / 10,
                X = 0, Y = 0, Z = 1)
prepared <- prepare_accelerometer(
  x, file.path(root, "prepared"), "example", 10, "UTC"
)

# Optional annotations must use the same subject ID and recording timezone.
sleep <- data.frame(
  ID = "example", StartSleep = "2020-01-01 00:00:30",
  EndSleep = "2020-01-01 00:00:59"
)
nonwear <- data.frame(
  ID = "example", Date.nw.start = "2020-01-01", Time.nw.start = "00:01",
  Date.nw.end = "2020-01-01", Time.nw.end = "00:02"
)
reference <- data.frame(
  ID = "example", start = "2020-01-01 00:00:00",
  end = "2020-01-01 00:00:29", label = 0
)
valid <- data.frame(ID = "example", Date.valid.day = "2020-01-01")
processed <- preprocess_chap(
  prepared, output_dir = file.path(root, "processed"), timezone = "UTC",
  sleep_logs = sleep, non_wear_logs = nonwear,
  valid_days = valid, reference_labels = reference
)
day <- readRDS(processed$path[1])
dim(day$data) # 12 windows, 100 samples per window, 3 axes
data.frame(time = day$time, sleep = day$sleeping,
           non_wear = day$non_wear, reference = day$label)
unlink(root, recursive = TRUE)
}
