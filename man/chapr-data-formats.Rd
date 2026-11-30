\name{chapr-data-formats}
\alias{chapr-data-formats}
\title{Input Data, Annotations, and Output Formats}
\description{Data contracts for chapr's preparation, preprocessing, and
prediction stages. Use these schemas when adapting a study's exports.}
\section{Raw acceleration}{
Supply a data frame, CSV paths, or a directory of CSV or CSV.gz files to
\code{prepare_accelerometer()}. One ordinary call represents one subject;
a download manifest can represent multiple NHANES participants.
Acceleration must have three finite numeric axes in X/Y/Z order. Input units
are g or \code{m/s2}; the latter are divided by 9.80665 during preparation.
Activity counts and aggregated activity epochs are not raw acceleration.

The default columns are \code{timestamp,X,Y,Z}. For example:
\preformatted{timestamp,X,Y,Z
1577836800.0,0.00,0.10,1.00
1577836800.1,0.01,0.10,1.00}
The two rows illustrate the schema, not a sufficient prediction recording.
Numeric timestamps are Unix seconds; character timestamps use
\code{YYYY-MM-DD HH:MM:SS} with optional fractional seconds. POSIXct columns
are accepted in data frames and retain their underlying instants.
For a single regularly sampled input without timestamps, provide
\code{start_time}. The declared input frequency must be at least 10 Hz and an
integer multiple of 10. Duplicate, overlapping, and faster-than-declared samples
are rejected; timing gaps remain explicit.

The ActiGraph adapter expects its supported 11-line export header and columns
\code{Accelerometer X}, \code{Accelerometer Y}, and \code{Accelerometer Z}.
Its date and time header fields supply the recording start. NHANES sensor
filenames supply start dates and times including milliseconds, with regular
samples reconstructed at the declared frequency. File support alone does not
establish predictive accuracy for a particular device, placement, or population.
}
\section{Timezones and subject identifiers}{
Specify a named timezone such as \code{"UTC"} or
\code{"America/New_York"}, matching the recording clock. Use the same timezone
for preparation, preprocessing, and logs. Daily file boundaries follow local
calendar dates. Changing a timezone argument is not a correction for a study's
unknown clock offset; establish the clock convention before analysis.

Subject identifiers may contain letters, digits, underscores, and hyphens.
Annotation IDs must match recording IDs exactly. CSV annotation IDs are read as
strings to preserve leading zeros. When constructing data frames, enter IDs
such as \code{"00001"} as character strings.
}
\section{Optional annotation schemas}{
Supply CSV paths or data frames to \code{preprocess_chap()}. Use the displayed
column names and order. Reference headers are case-sensitive. Intervals require
an end later than the start; both endpoints are inclusive. For overnight logs,
enter the following calendar date explicitly. All datetimes must be valid and
nonmissing.

\strong{Sleep:} use either of these schemas. The five-column schema uses
\code{MM/DD/YYYY} dates and 24-hour \code{HH:MM} times:
\preformatted{ID,Date.in.bed,Time.in.bed,Date.out.bed,Time.out.bed
example01,01/07/2020,22:30,01/08/2020,06:45}
The three-column schema uses full datetimes:
\preformatted{ID,StartSleep,EndSleep
example01,2020-01-07 22:30:00,2020-01-08 06:45:00}
The whole supplied interval is flagged, including awake time within an in-bed
interval. The package does not infer physiological sleep.

\strong{Non-wear:} dates accept \code{MM/DD/YYYY} or \code{YYYY-MM-DD};
times use 24-hour \code{HH:MM}:
\preformatted{ID,Date.nw.start,Time.nw.start,Date.nw.end,Time.nw.end
example01,2020-01-07,12:00,2020-01-07,13:00}

\strong{Valid days:} use one subject-date pair per row, with either date format
above. For a listed subject, unlisted dates are flagged as non-wear. Subjects
absent from this table receive a warning and no date restriction:
\preformatted{ID,Date.valid.day
example01,2020-01-07
example01,2020-01-08}

\strong{Reference labels:} use numeric 0 for sitting and 1 for not-sitting.
These intervals must not overlap or share an endpoint for a subject:
\preformatted{ID,start,end,label
example01,2020-01-07 12:00:00,2020-01-07 12:00:59,0}
References are independent annotations; missing references do not prevent
prediction. Convert vendor-specific annotation exports to this schema first.
}
\section{Windowing and annotation aggregation}{
Preprocessing averages non-overlapping groups of samples to 10 Hz and builds
100-sample windows. A time gap restarts window construction. Incomplete windows
at the end of each continuous run in a daily file are discarded. Raw windows
are not joined across daily preparation files.

Annotations are evaluated at the retained 10 Hz sample timestamps. Each window
receives the most common value; ties use the smaller numeric code. Thus a
sleep/non-wear tie resolves to 0, and a reference tie may resolve to the missing
code -1. Absence of logs produces zero sleep/non-wear flags, not automatic
detection. After changing annotations, rerun preprocessing and prediction.
}
\section{Manifests and RDS files}{
Manifests inherit from \code{data.frame} and have an attribute \code{stage}.
Their paths are absolute. Prepared and preprocessed manifests contain
\code{subject_id}, \code{date}, \code{path}, \code{input_frequency}, and
\code{timezone}. The prepared frequency is the raw rate; the preprocessed
frequency is 10 Hz. See \code{\link{download_nhanes}} and
\code{\link{predict_chap}} for their stage-specific manifest columns.

Prepared and preprocessed RDS files are distinct formats. Prepared files contain
a sample-by-axis matrix and sample timestamps. Preprocessed files contain
\code{data} with dimensions window by 100 by 3; \code{time} contains window
start times in Unix seconds; \code{sleeping} and \code{non_wear} contain 0/1
flags; \code{label} contains -1 (missing), 0 (sitting), or 1 (not-sitting).
Both formats include subject, timezone, source, and format metadata.
}
\section{Prediction files}{
The layout is \file{<output_dir>/<subject>/<model>/<date>.csv} with a companion
\file{<date>.metadata.json}. Default CSV columns are:
\describe{
\item{timestamp}{Window start as local \code{YYYY-MM-DD HH:MM:SS}. The timezone
is recorded in the companion JSON, not embedded in the CSV string.}
\item{probability}{Numeric P(not-sitting). Omitted when
\code{include_probability = FALSE}.}
\item{prediction}{\code{sitting} or \code{not-sitting}. Equality to the
threshold is classified as not-sitting.}
}
Optional \code{segment} values are zero-based continuous eligible-segment IDs
within a subject. Optional \code{reference_label} values are \code{sitting},
\code{not-sitting}, or missing (empty CSV cells). JSON metadata records the
package and checkpoint versions, checkpoint checksum, placement, timezone,
threshold, padding, computation device, and source files. Excluded windows have
no output rows; the CSV is not a complete record of wear time or missingness.
}
\seealso{\code{\link{chapr-workflow}}, \code{\link{prepare_accelerometer}},
\code{\link{preprocess_chap}}, \code{\link{predict_chap}}}
