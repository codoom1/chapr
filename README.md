# chapr

Prepare triaxial accelerometer data and predict sitting versus not-sitting in R.
Only two checkpoints are supported: **CHAP_ALL_ADULTS for hip** and the updated
**CHAP2_SOL_WRIST_FT for wrist**, corrected for mismatched training timestamps.
Choose placement explicitly; the package selects the model.

## Contents

- [Installation](#installation)
- [Quick start](#quick-start)
- [Study data and NHANES](#three-stage-workflow)
- [Annotations](#sleep-non-wear-and-reference-logs)
- [Prediction output](#prediction-output)
- [Function reference](#function-reference)
- [Troubleshooting](#troubleshooting)
- [Reproducibility and validation](#reproducibility-and-validation)

## Installation

Requires **R 4.1.0 or later**. Install from a supplied chapr source archive
(`chapr_0.1.0.tar.gz`). Run these commands in an **R console**; the file picker
lets you select the downloaded archive without changing your working directory:

```r
install.packages(c("torch", "abind", "jsonlite", "digest"))
install.packages(file.choose(), repos = NULL, type = "source")
library(chapr)
```

For a noninteractive session, replace `file.choose()` with the archive's path.
An R source installation may require development tools for dependencies when
suitable binary packages are unavailable on your platform.

The R package, torch computation runtime, and checkpoint files are separate
components. You do not need a copy of the development repository, the maintainer's
`renv` environment, or any particular working directory. If you manage your own
project with `renv`, install chapr and its dependencies inside that project.

The checkpoint release linked below distributes **model weights**. It is not an
R package archive and cannot be used to install chapr itself.

For prediction, install the computation runtime once, restarting R if prompted:

```r
torch::install_torch()
```

Then install the checkpoints:

```r
chapr::install_chap_models()
```

No options or download URL configuration are required. Checkpoints come from the
published [CHAP2R checkpoints-v1.0.0 release](https://github.com/codoom1/CHAP2R/releases/tag/checkpoints-v1.0.0).
Both downloads and cached files are SHA-256 verified. The persistent cache is
outside the package library; reinstalling the package does not require
redownloading unchanged weights. A cached installation returns model information
and paths without download progress.

```r
chapr::chap_model_info()  # versions, checksums, and model input requirements
chapr::chap_model_cache() # persistent checkpoint directory
```

For offline model installation, download both `.rds` files from the checkpoint
release on a connected computer, then copy them to a directory on the target
computer. Select either checkpoint in that directory:

```r
checkpoint_dir <- dirname(file.choose())
chapr::install_chap_models(source_dir = checkpoint_dir)
```

An offline installation still needs the R package dependencies and torch runtime
installed beforehand. A custom model mirror can be supplied with `base_url` or
the `chapr.model_base_url` option; its files must match the packaged checksums.
Preparation and preprocessing need neither the computation runtime nor
checkpoint files.

## Quick start

This self-contained example creates seven minutes of synthetic acceleration,
prepares it, builds model windows, and predicts posture. It uses no participant
data. Install the torch runtime as described above before running prediction.
Synthetic predictions demonstrate the interface, not model accuracy.

```r
library(chapr)

# Temporary output directory; use a persistent study directory for real analyses.
root <- tempfile("chapr-demo-")
seconds <- (0:4199) / 10
recording <- data.frame(
  timestamp = 1577836800 + seconds,
  X = 0.1 * sin(seconds),
  Y = 0.1 * cos(seconds),
  Z = 1 + 0.05 * sin(seconds / 2)
)

prepared <- prepare_accelerometer(
  input = recording,
  output_dir = file.path(root, "prepared"),
  subject_id = "example01",
  input_frequency = 10,
  timezone = "UTC"
)

processed <- preprocess_chap(
  input = prepared,
  output_dir = file.path(root, "preprocessed"),
  timezone = "UTC"
)

results <- predict_chap(
  input = processed,
  placement = "wrist",
  output_dir = file.path(root, "predictions"),
  device = "cpu"
)

predictions <- read.csv(results$path[1])
head(predictions)
nrow(predictions) # 42 rows, one per retained 10-second window
```

Each stage returns a **manifest**, a data frame indexing files on disk. The
manifest is not the acceleration array or prediction table. Pass it to the next
stage, or inspect a referenced file with `readRDS()` or `read.csv()` as appropriate.
`processed` is created by preprocessing; it is not a built-in package object.

The two supported placements select these fixed checkpoints:

| `placement` | Checkpoint | Input |
|---|---|---|
| `"hip"` | `CHAP_ALL_ADULTS` | Hip triaxial acceleration |
| `"wrist"` | `CHAP2_SOL_WRIST_FT` | Wrist triaxial acceleration; corrected SOL fine-tuned weights |

Both use acceleration in g at 10 Hz, 10-second windows, and 42-window sequences.
For an annotated workflow with synthetic sleep and non-wear intervals, run the
**installed demonstration** from any working directory:

```r
demo("chapr", package = "chapr", ask = FALSE)
```

It constructs all input data, writes 126 wrist predictions into a new temporary
directory, and prints the output location. The demo needs the torch runtime and
downloads the wrist checkpoint on first use if it is not already cached. No
participant recordings or development files are required.

## Three-stage workflow

For NHANES 2011-12 or 2013-14 recordings:

```r
prepared <- download_prepare_nhanes(
  participant_id = "62163", cycle = "2011-12", timezone = "America/New_York"
)
processed <- preprocess_chap(prepared, timezone = "America/New_York")
results <- predict_chap(processed, placement = "wrist")
```

The timezone is illustrative: use the timezone matching the recording clock.
Use `download_nhanes()` separately to retain a download manifest, then pass it
to `prepare_accelerometer()`. Manifests are data frames and can be saved with
`saveRDS()` to resume later. Inspect download `status` and `error` columns for
failed participants; successful downloads are retained.

For another study, provide a data frame or CSV with timestamps and three axes:

```r
prepared <- prepare_accelerometer(
  "recording.csv", subject_id = "participant01", input_frequency = 30,
  timezone = "UTC", time_col = "timestamp", axis_cols = c("X", "Y", "Z"),
  units = "g"
)
processed <- preprocess_chap(prepared, timezone = "UTC")
results <- predict_chap(processed, placement = "hip")
```

Character timestamps use `YYYY-MM-DD HH:MM:SS` (fractional seconds accepted);
numeric timestamps are Unix seconds. POSIXct columns are accepted in data frames.
Use `units = "m/s2"` to convert to g. For a single regular recording without
timestamps, supply `start_time`. ActiGraph-style CSV exports are detected from
their headers; use `format = "actigraph"` to select that adapter explicitly.
NHANES sensor filenames supply piece start times, including milliseconds.

This version accepts input rates that are integer multiples of 10 Hz and
averages non-overlapping sample groups to 10 Hz. Resample other rates upstream.
Inputs must be raw triaxial acceleration, not activity counts or summary epochs.
Supporting a file format does not establish accuracy for every device or study.
Duplicate/overlapping samples fail validation; timing gaps remain explicit.

## Sleep, non-wear, and reference logs

Pass CSV paths or data frames to preprocessing:

```r
processed <- preprocess_chap(
  prepared, timezone = "UTC", sleep_logs = "sleep_logs.csv",
  non_wear_logs = "non_wear_times.csv", valid_days = "valid_days.csv",
  reference_labels = "reference_labels.csv"
)
```

All four annotations are optional. Use one interval per row for interval logs
and one subject-date pair per row for valid days. Match subject IDs exactly. CSV IDs retain leading zeroes. Use 24-hour local times, valid
start/end dates, and the next calendar date for overnight intervals. Do not
include missing dates/times. CSV headers and order must match these examples.

Sleep: five-column dates are `MM/DD/YYYY` and times are `HH:MM`:

```csv
ID,Date.in.bed,Time.in.bed,Date.out.bed,Time.out.bed
participant01,01/07/2020,22:30,01/08/2020,06:45
```

Or use the three-column sleep format:

```csv
ID,StartSleep,EndSleep
participant01,2020-01-07 22:30:00,2020-01-08 06:45:00
```

Non-wear dates accept `MM/DD/YYYY` or `YYYY-MM-DD`; times use `HH:MM`:

```csv
ID,Date.nw.start,Time.nw.start,Date.nw.end,Time.nw.end
participant01,01/07/2020,12:00,01/07/2020,13:00
```

Valid days use the same date formats. For listed subjects, every unlisted date
is flagged as non-wear; subjects absent from this file receive a warning and no
date restriction:

```csv
ID,Date.valid.day
participant01,2020-01-07
participant01,2020-01-08
```

Reference intervals use numeric label `0` for sitting and `1` for not-sitting:

```csv
ID,start,end,label
participant01,2020-01-07 12:00:00,2020-01-07 12:00:59,0
```

Reference intervals must not overlap. These are generic reference intervals;
convert vendor-specific annotation exports to this schema first.

Interval endpoints are inclusive. Each 10-second window receives its most
common annotation evaluated at the retained 10 Hz sample timestamps; ties use
the smaller numeric code. A sleep/non-wear tie resolves to 0; a reference tie
can resolve to the missing code -1. Sleep flags
exclude the whole recorded in-bed interval, including any awake time within it.
No sleep/non-wear is detected automatically when logs are absent. After changing
logs, rerun preprocessing and prediction. Installed example logs are available
through `system.file("extdata", package = "chapr")`.

## Prediction output

```r
results <- predict_chap(
  processed, placement = "wrist", include_segment = TRUE,
  include_reference = TRUE, device = "cpu"
)
```

CSV files are written to
`data/predictions/<subject>/<model>/<date>.csv`, alongside provenance JSON files.
Default columns are `timestamp,probability,prediction`.

- `probability` is **P(not-sitting)**. At the default threshold, `< 0.5` means
  sitting and `>= 0.5` means not-sitting.
- `reference_label` is optional and independent of predictions. Missing
  annotations are `NA`, written as empty CSV cells; prediction still works.
- `segment` is an optional zero-based continuous awake/wear segment ID.

Sleep, non-wear, and missing-time gaps break segments. Adjacent day files share
sequence context. `padding = "drop"` omits incomplete 42-window tails;
`"zero"` pads them, while `"wrap"` requires at least 42 windows per segment.
Use `threshold`, `include_probability`, `output_dir`, and `overwrite` to adjust
behavior. Existing outputs are preserved unless `overwrite = TRUE`.

Compatible legacy day RDS files are accepted by `predict_chap()` with an explicit
`timezone` when metadata are absent. New prepared files and preprocessed files
are distinct formats; use their returned manifests to connect the stages.

## Function reference

| Function | Purpose |
|---|---|
| `download_nhanes()` | Download and optionally extract participant archives; return download status. |
| `download_prepare_nhanes()` | Download and prepare supported NHANES recordings. |
| `prepare_accelerometer()` | Validate raw acceleration, convert units, and write daily RDS files. |
| `preprocess_chap()` | Downsample to 10 Hz, build windows, and attach optional annotations. |
| `predict_chap()` | Write daily posture predictions and provenance JSON. |
| `install_chap_models()` | Install and verify one or both supported checkpoints. |
| `chap_model_info()` | Inspect checkpoint versions, checksums, and input requirements. |
| `chap_model_cache()` | Return the persistent checkpoint cache path. |

The installed package includes cross-linked guides and function examples:

```r
help("chapr", package = "chapr")
help("chapr-workflow", package = "chapr")
help("chapr-data-formats", package = "chapr")
help("chapr-troubleshooting", package = "chapr")
help("predict_chap", package = "chapr")

# Runs the preparation examples without network access or model inference.
example("prepare_accelerometer", package = "chapr")
```

Examples that require downloads, model inference, or separately downloaded files are
marked for manual execution in the help pages.

## Troubleshooting

| Symptom | Action |
|---|---|
| `could not find function` | Run `library(chapr)` or use `chapr::function_name()`. |
| `object 'processed' not found` | Run preparation and preprocessing first; see the complete quick start. |
| Terminal shows `>` after an R command | Press Ctrl+C. Use an R console, or `Rscript -e 'chapr::install_chap_models()'` in the terminal. |
| Model installation shows paths but no progress | Cached files were verified and reused; this is a successful result. |
| HTTP 404 downloading a checkpoint | Check the release tag, exact asset filename, publication status, and unauthenticated access. |
| Checkpoint checksum mismatch | Restore from the pinned release with `install_chap_models(overwrite = TRUE)`. |
| Missing torch runtime | Run `torch::install_torch()`, restart R if prompted, and check `torch::torch_is_installed()`. |
| `No eligible predictions` | Inspect exclusions and segment lengths; default padding drops tails shorter than 42 windows. |
| `Output exists` | Choose a new output directory or deliberately set `overwrite = TRUE`. |
| Updated functions or help do not appear | Restart R after installing the updated package in the library used by your session. |

See `help("chapr-troubleshooting", package = "chapr")` for more detail. A 404
alone does not establish whether an asset is missing or access is restricted.

## Reproducibility and validation

Use persistent output directories for study analyses. Save each manifest and
retain the files it references:

```r
saveRDS(prepared, "prepared-manifest.rds")
saveRDS(processed, "preprocessed-manifest.rds")
saveRDS(results, "prediction-manifest.rds")
sessionInfo()
```

Record the input frequency, timezone, units, placement, annotation files,
threshold, and padding policy. Prediction JSON files preserve package/model
versions, checkpoint checksum, computation device, settings, and source paths.
They do not contain hashes of every input file or replace a study data-management
record. When reporting an issue, include the full error, `sessionInfo()`, and a
minimal synthetic example where possible.

For source development, tests, and release preparation, see
[CONTRIBUTING.md](CONTRIBUTING.md). These steps are for maintainers and are not
required to use the installed package.
