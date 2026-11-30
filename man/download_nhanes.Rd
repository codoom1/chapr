\name{download_nhanes}
\alias{download_nhanes}
\alias{download_prepare_nhanes}
\title{Download and Optionally Prepare NHANES PAM Recordings}
\description{Download participant archives for NHANES 2011-12 or 2013-14,
with per-participant status and optional extraction.}
\usage{
download_nhanes(participant_id, cycle, dest_dir = "data/raw",
  extract = TRUE, overwrite = TRUE, retries = 3L,
  timeout = 300, quiet = FALSE)
download_prepare_nhanes(participant_id, cycle, raw_dir = "data/raw",
  output_dir = "data/processed", timezone, overwrite = TRUE, quiet = FALSE)
}
\arguments{
\item{participant_id}{One or more numeric participant ID strings, such as
\code{"62163"}. Duplicate IDs are processed once.}
\item{cycle}{One supported cycle string: \code{"2011-12"} or \code{"2013-14"}.}
\item{dest_dir, raw_dir}{Root for cycle/participant archives and extracted files.}
\item{extract}{Logical; extract downloaded archives when \code{TRUE}.
Archives are retained. Use \code{TRUE} before passing a download manifest to
\code{prepare_accelerometer()}.}
\item{overwrite}{Logical; defaults to \code{TRUE}, downloading a fresh archive
and replacing managed extractions. Set \code{FALSE} to reuse valid cached
archives and extractions. In \code{download_prepare_nhanes()}, this also controls
replacement of prepared daily files.}
\item{retries}{Number of retries after the first download attempt.}
\item{timeout}{Download timeout in seconds.}
\item{quiet}{Suppress download progress. For \code{download_prepare_nhanes()},
also suppress preparation progress messages.}
\item{output_dir}{Root for prepared daily acceleration RDS files.}
\item{timezone}{Named Olson timezone corresponding to the recording clock.}
}
\value{\code{download_nhanes()} returns a \code{chap_manifest} data frame with
attribute \code{stage = "download"}, one row per unique requested participant,
and columns:
\describe{
\item{subject_id, cycle, url}{Requested participant, cycle, and source URL.}
\item{archive, extracted_dir}{Absolute archive and extraction paths; unavailable
paths are \code{NA}. Extraction paths are also \code{NA} when disabled.}
\item{sha256}{Archive checksum for successful downloads.}
\item{status, error}{\code{"success"} or \code{"failed"}, with an error
message for failures and \code{NA} on success.}
}
\code{download_prepare_nhanes()} returns the prepared manifest described in
\code{\link{prepare_accelerometer}} for successful participants. Both functions
write files as a side effect.}
\details{Complete archives are retained and reused when \code{overwrite = FALSE}. Interrupted downloads use temporary files;
archives are validated before being cached. Extraction markers record checksums.
Preparation uses the general prepare_accelerometer function with the NHANES
adapter at 80 Hz. A failed participant produces a manifest row and warning;
successful participants are retained. Always inspect \code{status} and
\code{error}. The combined helper fails during preparation if no participant
download succeeded. Archive validation checks readability, not identity against
an externally supplied publisher checksum. Actual network downloads are not run
in examples or checks.}
\seealso{\code{\link{prepare_accelerometer}}, \code{\link{chapr-workflow}},
\code{\link{chapr-troubleshooting}}}
\examples{
\dontrun{
# Downloads participant archives; requires internet and sufficient disk space.
root <- file.path(tempdir(), "chapr-nhanes")
downloads <- download_nhanes(
  participant_id = "62163", cycle = "2011-12",
  dest_dir = file.path(root, "raw"), overwrite = FALSE
)
downloads[, c("subject_id", "status", "error")]

# Prepare successfully downloaded recordings. Match the recording's clock.
prepared <- prepare_accelerometer(
  downloads, output_dir = file.path(root, "prepared"), timezone = "UTC"
)

# Alternatively, download and prepare in one call, reusing cached archives.
combined <- download_prepare_nhanes(
  participant_id = "62163", cycle = "2011-12",
  raw_dir = file.path(root, "raw"),
  output_dir = file.path(root, "combined"), timezone = "UTC", overwrite = FALSE
)
}
}
