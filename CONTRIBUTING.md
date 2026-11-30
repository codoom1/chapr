# Development and release preparation

This guide is for contributors and maintainers. Package users should start with
the [README](README.md) or `help("chapr-workflow", package = "chapr")`.

## Development setup

Work from the package source directory containing `DESCRIPTION`. If using the
development `renv.lock`, run `renv::restore()` and restart R after activation.
Users of the distributed package do not need this environment.

Install the local source package in R:

```r
install.packages(".", repos = NULL, type = "source")
```

Restart R after updating a loaded package. The torch computation runtime is
required for model tests and the installed demo, but not for preparation tests.

## Validation

Run these commands in a terminal from the package source directory:

```bash
R CMD build .
R CMD check --no-manual chapr_0.1.0.tar.gz
Rscript tests/workflow.R
Rscript tools/test-models.R
```

`R CMD check` runs synthetic preparation and metadata tests without network
downloads or checkpoint weights. `tools/test-models.R` requires the runtime and
verified local files in `model-assets/`. It checks both models against frozen
synthetic outputs, exclusions, threshold boundaries, cross-day context, gap
segmentation, padding, and checksum rejection. It replaces its own outputs under
`data/tmp/chapr-package-validation/`.

Public examples belong in the installed help or `demo/`. The installed demo must
work outside the source directory using only installed resources and published
checkpoints. Run it with:

```r
demo("chapr", package = "chapr", ask = FALSE)
```

The source-only `tools/example-workflow.R` remains available for local checkpoint
validation. It is not the public entry point.

## Package distribution

The package source archive and model release are separate artifacts. The built
`chapr_0.1.0.tar.gz` can be distributed and installed without cloning this
repository. Keep the archive in `dist/` synchronized with the checked source.

The package repository is `codoom1/chapr`; `codoom1/CHAP2R` hosts checkpoints.
Public installation uses `remotes::install_github("codoom1/chapr")`. Keep the
complete source, including `DESCRIPTION`, `NAMESPACE`, `R/`, `man/`, `inst/`, and
`demo/`, available in this repository. Verify unauthenticated installation after
changes to the repository layout or visibility. Alternatively,
publish the checked package archive as a downloadable release asset and document
its exact URL. Do not advertise CRAN availability or a package release URL until
it exists and has been verified.

The distributed archive must include help pages, `demo/`, example annotations,
and the model registry. It must exclude development `renv` files, `.Rprofile`,
participant/generated data, local checkpoints, and validation output.

Check the built archive by installing it into a separate library and running the
demo from an otherwise empty working directory. Verify that the installed
package is the tested artifact and that no source-checkout paths are used.

## Checkpoint releases

Checkpoint versions are independent of R package versions. Keep filenames and
SHA-256 hashes consistent across `inst/model-registry.json`, the release assets,
and the local validation manifest. Publish new weights under a new version;
update the default URL, registry, documentation, and numerical fixtures together.
Mirrors must serve byte-identical files for an existing pinned version.

Record model attribution, scientific references, and checkpoint redistribution
terms in the model card using verified information. Do not infer model-weight
licensing from the R package's software license.
