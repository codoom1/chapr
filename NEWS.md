# chapr 0.1.0

- All functions with an overwrite argument now default to TRUE. Downloads and
  model installation fetch fresh copies; use overwrite = FALSE for cache reuse
  or to preserve existing preparation, preprocessing, and prediction outputs.
- prepare_accelerometer() replaces existing prepared daily files by default.
  Set overwrite = FALSE to preserve existing outputs.
- Prediction reports checkpoint loading, participants, daily inputs, inference
  batches, and output counts. Use quiet = TRUE to suppress prediction and model
  download progress.
- Preprocessing reports daily input/output progress and window eligibility
  counts by default. Use quiet = TRUE to suppress progress messages.
- Acceleration preparation reports input, participant, and daily output progress
  by default. Use quiet = TRUE to suppress progress, including through the
  combined NHANES download/preparation helper.
- NHANES preparation excludes companion log CSVs and reads only sensor CSV or
  CSV.gz files, including during automatic directory discovery.
- The installed demo presents intermediate results and pauses before each stage
  in interactive R sessions; noninteractive runs continue without input.
- Public-user setup no longer assumes a source checkout or maintainer renv
  environment. An installed demo runs the annotated workflow from any directory.
- Expanded package reference with getting-started, data-format, and
  troubleshooting guides; explicit return schemas, annotation rules, sequence
  padding behavior, and reproducibility guidance.
- Help pages include synthetic preparation, annotation, and prediction workflows,
  checkpoint installation examples, and NHANES download examples.
- Model installation uses the published CHAP2R checkpoint release by default;
  no download URL configuration is required.
- General acceleration preparation for tabular, CSV, ActiGraph, and NHANES inputs.
- NHANES archive download and preparation with reusable manifests.
- Fixed 10 Hz / 10-second preprocessing, sleep/non-wear logs, valid dates, and
  independent reference intervals.
- Hip all-adults and corrected SOL wrist CNN-BiLSTM inference only.
- Versioned checkpoints, checksum verification, offline cache installation,
  recording-gap segmentation, and cross-day sequence carry.
