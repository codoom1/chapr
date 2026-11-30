\name{chapr-troubleshooting}
\alias{chapr-troubleshooting}
\title{Troubleshooting Installation and Prediction}
\description{Resolve common setup, input, and prediction errors, and collect
the information needed to reproduce an issue.}
\section{Commands and package loading}{
\describe{
\item{A terminal shows a continuation prompt after an R command}{
\code{chapr::install_chap_models()} is R code. Run it in an R console. In a
terminal, use \code{Rscript -e 'chapr::install_chap_models()'}. Press Ctrl+C
first to leave an unfinished shell command.}
\item{Could not find function}{Load \code{library(chapr)}, or use the explicit
namespace, for example \code{chapr::install_chap_models()}.}
\item{There is no package called chapr}{Install chapr into the current session's library using
\code{remotes::install_github("codoom1/chapr")} after installing \code{remotes}.
Alternatively, install a distributed source archive with
\code{install.packages(file.choose(), repos = NULL, type = "source")}. Select
the downloaded \file{chapr_<version>.tar.gz}, not a checkpoint file. A \code{renv} project
uses its own library; installation elsewhere does not necessarily make a package
available inside the project.}
\item{An update does not appear}{Restart R after reinstalling so the session
loads the updated namespace and documentation.}
}
}
\section{Dependencies, runtime, and models}{
\describe{
\item{renv reports recorded but uninstalled packages}{Restart R after renv
activation, run \code{renv::restore()}, then \code{renv::status()}. A consistent
lockfile does not itself load chapr or install the separate torch runtime.}
\item{Torch runtime is missing}{Run \code{torch::install_torch()}, restart R
if prompted, and check \code{torch::torch_is_installed()}.}
\item{No progress from model installation}{With \code{overwrite = FALSE}, existing checkpoint files are
checksum-verified and reused. A successful call returns model information and
local paths; it need not download anything.}
\item{HTTP 404 during a model download}{Check the exact asset URL, release tag,
filename capitalization, publication status, and repository access. The default
installer uses unauthenticated downloads. A browser's signed-in access does not
establish that the same URL is publicly accessible. Do not disable checksum
verification to resolve an access error.}
\item{Checkpoint checksum failed}{The file differs from the registry. Restore
it from the pinned release or verified local assets with
\code{install_chap_models(overwrite = TRUE)}. Custom mirrors must serve the
same bytes. Do not substitute an older wrist checkpoint or a Python checkpoint.}
\item{CUDA is unavailable}{Use \code{device = "cpu"}, or leave
\code{device = "auto"} to select CPU when CUDA is unavailable.}
}
}
\section{Data and prediction errors}{
\describe{
\item{Object processed not found}{Create it with
\code{processed <- preprocess_chap(prepared, timezone = "UTC")} after
preparing your recording. The variable name is an example, not a built-in data
object. See \code{\link{chapr-workflow}} for the complete sequence.}
\item{No complete 10-second windows}{Each continuous run in a prepared daily
file needs at least 10 seconds at the declared sample rate. Inspect gaps,
timestamps, frequency, and recording duration.}
\item{No eligible predictions}{Inspect sleep/non-wear flags and sequence
lengths. The default \code{padding = "drop"} requires at least 42 contiguous
eligible windows per sequence. \code{padding = "zero"} retains shorter tails
with artificial zero context; consider whether that is appropriate for the
analysis. Completely excluded recordings still have no predictions.}
\item{Output exists}{File-writing functions replace existing outputs by
default. This error occurs when \code{overwrite = FALSE}; use a new directory
or allow replacement with \code{overwrite = TRUE}. After changing logs, rerun both preprocessing and
prediction.}
\item{Unexpected timestamps or exclusions}{Check timezone consistency, exact
subject IDs, annotation column order, overnight end dates, and valid-day
restrictions. See \code{\link{chapr-data-formats}}.}
\item{Expected a prepared or preprocessed manifest}{Pass each stage's returned
manifest to the next stage. A prepared RDS is not a preprocessed RDS. Restore
saved manifests with \code{readRDS()} and verify that their paths still exist.}
}
}
\section{Reproducibility information}{
Record \code{sessionInfo()}, \code{packageVersion("chapr")},
\code{chap_model_info()}, and the full error message. For a prediction issue,
also record placement, timezone, frequency, padding, threshold, annotation
schemas, and the companion metadata JSON. A minimal synthetic example helps
reproduce the problem without sharing participant recordings.
}
\seealso{\code{\link{chapr-workflow}}, \code{\link{chapr-data-formats}},
\code{\link{install_chap_models}}, \code{\link{predict_chap}}}
\examples{
packageVersion("chapr")
chap_model_info()[, c("placement", "model", "version")]
chap_model_cache()
}
