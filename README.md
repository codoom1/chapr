# chapr

**Prepare accelerometer recordings and predict sitting versus not-sitting in R.**

chapr supports hip and wrist recordings, with tools for importing raw acceleration,
applying sleep and non-wear logs, and running CHAP posture models. Data can come
from CSV files, supported ActiGraph exports, or NHANES accelerometer recordings.

## Installation

Requires R 4.1.0 or later.

```r
install.packages("remotes")
remotes::install_github("codoom1/chapr")
library(chapr)
```

Dependencies install automatically. Installation is faster when precompiled packages are available; otherwise, R may compile them, which can take several minutes or longer.

When first loading chapr in an interactive R session, accept any prompt from
torch to install its runtime. Initial setup and the first prediction need an
internet connection to download the runtime and required model weights.

If runtime setup is not offered or fails, see the installation guidance in
`help("chapr-troubleshooting", package = "chapr")`.

## Try an example

Run a complete example using synthetic data:

```r
demo("chapr", package = "chapr", ask = FALSE)
```

The example prepares acceleration, applies sleep and non-wear intervals, and
writes posture predictions. In an interactive R session, it displays results
and pauses before each stage; press Enter to continue. It prints the output
location when finished.

## Use your own data

Provide a CSV with a timestamp column and three acceleration columns. This
example assumes 30 Hz data measured in g, with columns `timestamp`, `X`, `Y`, and
`Z`:

```r
library(chapr)

prepared <- prepare_accelerometer(
  input = "recording.csv",
  subject_id = "participant01",
  input_frequency = 30,
  timezone = "UTC"
)

processed <- preprocess_chap(
  input = prepared,
  timezone = "UTC"
)

results <- predict_chap(
  input = processed,
  placement = "wrist"
)

predictions <- read.csv(results$path[1])
head(predictions)
```

Set the sampling frequency and timezone to match your recording. Use
`placement = "hip"` for hip recordings. Input must be raw triaxial acceleration
sampled at an integer multiple of 10 Hz. Character timestamps use
`YYYY-MM-DD HH:MM:SS`; numeric timestamps are Unix seconds.

Sleep logs, non-wear intervals, valid-day lists, and reference labels can be
supplied to `preprocess_chap()`. See its help page for the required formats.

For NHANES data, replace the preparation step with:

```r
prepared <- download_prepare_nhanes(
  participant_id = "62163",
  cycle = "2011-12",
  timezone = "UTC"
)
```

Use the timezone matching the recording clock, then continue with preprocessing
and prediction as above.

## Prediction output

Predictions are saved as daily CSV files. Each retained 10-second window has:

| Column | Meaning |
|---|---|
| `timestamp` | Start of the window in the recording timezone. |
| `probability` | Probability of not-sitting. |
| `prediction` | `sitting` or `not-sitting`; the default threshold is 0.5. |

Rerunning a step replaces its existing files. Set `overwrite = FALSE` to retain them.

Sleep and non-wear windows identified by supplied logs are excluded. The models
use seven-minute sequences; incomplete sequence tails are omitted by default.
See `?predict_chap` for output and padding options.

## Documentation

```r
help("chapr-workflow", package = "chapr")        # Getting started
help("chapr-data-formats", package = "chapr")    # Inputs and annotations
help("chapr-troubleshooting", package = "chapr") # Common issues
```

Use `help(package = "chapr")` to browse the function reference.
Report bugs or request features through [GitHub Issues](https://github.com/codoom1/chapr/issues).
