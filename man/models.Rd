\name{chap_model_info}
\alias{chap_model_info}
\alias{chap_model_cache}
\alias{install_chap_models}
\title{Inspect and Install the Two Supported CHAP Checkpoints}
\description{Inspect a versioned registry, locate the persistent model cache,
or install SHA-256 verified checkpoint files.}
\usage{
chap_model_info()
chap_model_cache()
install_chap_models(placement = c("hip", "wrist"), source_dir = NULL,
  cache_dir = chap_model_cache(),
  base_url = getOption("chapr.model_base_url",
    "https://github.com/codoom1/CHAP2R/releases/download/checkpoints-v1.0.0"),
  overwrite = TRUE, quiet = FALSE)
}
\arguments{
\item{placement}{Character vector containing \code{"hip"}, \code{"wrist"},
or both. Defaults to both supported checkpoints.}
\item{source_dir}{Directory containing the exact registry-named checkpoint RDS
files for offline installation. When supplied, files are copied from this
directory instead of downloaded; checksums must still match.}
\item{cache_dir}{Persistent checkpoint cache. Override globally with chapr.cache_dir.}
\item{base_url}{Exact versioned release asset directory URL. Defaults to the
published CHAP2R checkpoints-v1.0.0 release. Override with this argument or the
chapr.model_base_url option to use a mirror with matching checkpoint checksums.}
\item{overwrite}{Logical; defaults to \code{TRUE}, installing fresh copies
even when checkpoints are cached. Set \code{FALSE} to verify and reuse cached
files. Replacement files must pass checksum validation before installation.}
\item{quiet}{Logical; suppress checkpoint download progress when \code{TRUE}.
Defaults to \code{FALSE}. Errors and warnings are still reported.}
}
\value{\code{chap_model_info()} returns a data frame with one row per supported
checkpoint and columns \code{placement}, \code{model}, \code{version},
\code{filename}, \code{sha256}, \code{sequence_windows},
\code{input_frequency}, and \code{window_seconds}.

\code{chap_model_cache()} returns a single directory path; querying it does not
create the directory or install models.

\code{install_chap_models()} returns the selected registry rows with an
additional \code{path} column containing absolute installed paths. It creates
the cache as needed and installs files under \file{<cache_dir>/<version>/}.}
\details{Checkpoint version 1.0.0 pins the existing hip checkpoint and corrected
SOL wrist checkpoint. Cached files are verified before reuse with \code{overwrite = FALSE}. Package builds do
not contain weights. For offline use, download the checkpoint RDS files from
the release in advance and pass their containing directory as \code{source_dir}.
The default source is the published CHAP2R checkpoint release. The cache lives
outside the package library, so reinstalling chapr does not require downloading
unchanged weights during prediction. To verify and reuse weights explicitly,
call \code{install_chap_models(overwrite = FALSE)}; this produces no download progress.

With \code{overwrite = FALSE}, a corrupted cache file causes an error. The
default \code{overwrite = TRUE} replaces it from a verified source. Replacement files are checksum-validated
before installation. A Python checkpoint, a renamed different model, or a
modified RDS will not pass verification. No torch runtime is needed to install
or inspect checkpoint files.}
\seealso{\code{\link{predict_chap}}, \code{\link{chapr-workflow}},
\code{\link{chapr-troubleshooting}}}
\examples{
# These calls do not download files or require the torch runtime.
chap_model_info()
chap_model_cache()

\dontrun{
# Download both published checkpoints into the persistent cache.
# Existing files are replaced by default.
installed <- install_chap_models()
installed[, c("placement", "model", "path")]

# Verify and reuse installed checkpoints without downloading them again.
install_chap_models(overwrite = FALSE)

# Install only the wrist model, using a separate cache if desired.
wrist <- install_chap_models("wrist", cache_dir = tempfile("chapr-models-"))

# Offline installation: select either of the two downloaded checkpoint files.
# Both release RDS files must be in the same directory.
checkpoint_dir <- dirname(file.choose())
install_chap_models(source_dir = checkpoint_dir)
}
}
