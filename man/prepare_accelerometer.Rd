\name{prepare_accelerometer}
\alias{prepare_accelerometer}
\title{Prepare Triaxial Acceleration from Supported Inputs}
\description{Convert timestamped tables, CSVs, ActiGraph exports, or NHANES sensor
files into daily RDS recordings in g. Original timestamps and gaps are preserved.}
\usage{
prepare_accelerometer(input, output_dir = "data/processed", subject_id = NULL,
  input_frequency = NULL, timezone,
  format = c("auto", "csv", "actigraph", "nhanes"), time_col = "timestamp",
  axis_cols = c("X", "Y", "Z"), units = c("g", "m/s2"),
  start_time = NULL, overwrite = TRUE, quiet = FALSE)
}
\arguments{
\item{input}{A data frame, character vector of CSV or CSV.gz paths, directory
searched recursively for those files, or download manifest returned by
\code{download_nhanes(extract = TRUE)}. Ordinary table/file inputs represent a
single subject; download manifests may contain several subjects.}
\item{output_dir}{Root directory for prepared daily RDS files. Files are written
under \file{<output_dir>/<subject_id>/<date>.rds}; directories are created.}
\item{subject_id}{One identifier for table or file inputs; required unless IDs
come from a download manifest. Use letters, digits, underscores, or hyphens.}
\item{input_frequency}{Raw sample rate in Hz, an integer multiple of 10.
NHANES download manifests default to 80 Hz.}
\item{timezone}{Named Olson timezone matching the recording clock. Required.}
\item{format}{Input adapter. \code{"auto"} recognizes supported ActiGraph
headers and NHANES sensor filenames; otherwise it reads an ordinary CSV.
Data frames use the ordinary tabular adapter.}
\item{time_col}{Timestamp column for tabular input. Numeric values are Unix seconds;
character values use YYYY-MM-DD HH:MM:SS, with optional fractional seconds.}
\item{axis_cols}{Names of three acceleration columns in X/Y/Z order.}
\item{units}{Input units: g or metres per second squared.}
\item{start_time}{One timestamp, in the same representation as \code{time_col},
for a single regularly sampled ordinary input lacking a timestamp column.
Ignored when a timestamp column or device-header start time is available.}
\item{overwrite}{Logical; replace existing prepared daily outputs. Defaults to
\code{TRUE}, allowing preparation to be rerun in the same output directory.
Set \code{FALSE} to stop if a destination already exists.}
\item{quiet}{Logical; suppress preparation progress messages when \code{TRUE}.
By default, reports inputs read, day files being written, and completion.}
}
\value{A \code{chap_manifest} data frame with \code{stage = "prepared"} as an
attribute and one row per subject-day file. Columns are \code{subject_id},
\code{date} (local YYYY-MM-DD), \code{path} (absolute RDS path),
\code{input_frequency} (raw Hz), and \code{timezone}. Pass this object to
\code{preprocess_chap()}; save it with \code{saveRDS()} to resume a workflow.
The function writes files as a side effect.}
\details{Tabular timestamps must increase strictly. Duplicate or overlapping
samples fail validation. Other sampling rates must be resampled upstream.
For NHANES, filenames supply start times; samples within each piece are regular.
The NHANES adapter selects only \file{*.sensor.csv} and
\file{*.sensor.csv.gz} files, ignoring companion logs. Automatic directory
discovery also selects only sensor files when they are present. An explicit
NHANES input with no sensor files raises an error.
Prepared data are grouped by local calendar day. Acceleration remains at the
raw frequency at this stage; downsampling happens in \code{preprocess_chap()}.
Multiple files for one subject are ordered by timestamp before daily output.
Preparation reads the supplied raw inputs into memory; a directory is not a
streaming interface for an arbitrarily large study. Process subjects separately
when sizing a workflow for available memory.}
\section{Progress reporting}{
Progress messages identify the subject, each input being read, the grouping
stage, and each daily output being written. Download manifests also report
participant counts. Messages mark the start of each operation; a large file or
day can take time before the next message appears. A completion message is
emitted only after all daily files for that subject have been written.
Set \code{quiet = TRUE} to suppress progress in scripts. Errors and warnings
are still reported; output files and the returned manifest are unchanged.
}
\seealso{\code{\link{chapr-data-formats}}, \code{\link{download_nhanes}},
\code{\link{preprocess_chap}}, \code{\link{chapr-workflow}}}
\examples{
# Ten seconds of synthetic raw acceleration sampled at 30 Hz, in g.
root <- tempfile("chapr-prepare-")
x <- data.frame(timestamp = 1577836800 + (0:299) / 30,
                X = 0, Y = 0, Z = 1)
prepared <- prepare_accelerometer(
  x, output_dir = file.path(root, "table"), subject_id = "example",
  input_frequency = 30, timezone = "UTC"
)
prepared
head(readRDS(prepared$path[1])$data)

# The same input can be read from a CSV with custom axis names.
csv <- file.path(root, "recording.csv")
names(x)[2:4] <- c("ax", "ay", "az")
write.csv(x, csv, row.names = FALSE)
from_csv <- prepare_accelerometer(
  csv, output_dir = file.path(root, "csv"), subject_id = "example",
  input_frequency = 30, timezone = "UTC", axis_cols = c("ax", "ay", "az")
)

# Without a timestamp column, supply the start of a regular recording.
regular <- prepare_accelerometer(
  x[c("ax", "ay", "az")], output_dir = file.path(root, "regular"),
  subject_id = "example", input_frequency = 30, timezone = "UTC",
  axis_cols = c("ax", "ay", "az"), start_time = 1577836800
)
unlink(root, recursive = TRUE)
}
