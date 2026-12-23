# Forecasting Kenya's Inflation with ARIMA Models

A reproducible time-series project in R. It models Kenya's monthly headline inflation
rate, selects an ARIMA specification using data through December 2025, and tests its
forecasts for January to November 2026 against naive and exponential-smoothing benchmarks.

**Author:** Pauline Mbogho

## Summary

- **Question:** Do ARIMA forecasts of Kenya's 12-month inflation rate beat naive benchmarks on data the model has not seen?
- **Answer, in this window:** Yes. The selected model, ARIMA(2,0,1)(0,0,1)[12], had a test RMSE of 0.44 percentage points against 1.94 for the naive forecast.
- **Caveat:** Much of the gain comes from the model's mean reversion, not from anticipating shocks. The test window is short (11 months) and its observations are strongly correlated, so the result is descriptive, not statistical proof. See [Limitations](#limitations).

## Data

Monthly 12-month headline inflation (year-on-year change in the CPI), January 2010 to
November 2026, 203 observations.

- Months from January 2010 to December 2025 come from the Central Bank of Kenya inflation rates
  table (https://www.centralbank.go.ke/inflation-rates/).
- Later months come from the Kenya National Bureau of Statistics (KNBS) monthly
  "Inflation YoY" figures. Overlapping months were checked against each other.
- Downloaded on 18th December 2026.

The sample starts in 2010 because KNBS has revised the CPI basket and base period over time,
and earlier data sits on an older basket. The published 12-month rates are treated as
comparable across later revisions.

See `data/README.md` for the file format.

## Method

The sample is split at December 2025. **All model identification used data through December
2025 only** (192 observations). The 2026 months (11 observations) were used once, to test
the forecasts.

### 1. Stationarity and differencing

| Series | Test | Null hypothesis | Statistic | p-value |
|---|---|---|---|---|
| Level | ADF | Unit root | -4.43 | 0.01 (or lower) |
| Level | KPSS | Stationary | 0.46 | 0.0497 |
| First difference | ADF | Unit root | -4.62 | 0.01 (or lower) |
| First difference | KPSS | Stationary | 0.04 | 0.10 (or higher) |

The evidence on differencing is mixed. The ADF test rejects a unit root in the level and KPSS
only marginally rejects stationarity, but the `ndiffs` function (which uses different ADF and
KPSS specifications) recommends one difference. Two further pieces of evidence favoured
**d = 0**:

- the ACF of the level series decays and turns negative instead of staying near 1;
- an AR(1) fitted to the level has a coefficient of 0.96 with a standard error of 0.018, which is below 1 (implied half-life of about 17 months).

The series is treated as stationary but highly persistent. A model with d = 1 is run as a
robustness check.

### 2. Candidate orders

The PACF of the level series has a large spike at lag 1 and a clear negative spike at lag 2
(about -0.4), which rules out a plain AR(1). Candidates were compared on AICc and on a
Ljung-Box test of the residuals (24 lags):

| Model (training sample) | AICc | Ljung-Box p |
|---|---|---|
| ARIMA(1,0,0) | 488.0 | 0.000 |
| ARIMA(4,0,0) | 440.7 | 0.015 |
| ARIMA(2,0,1) | 437.0 | 0.003 |
| ARIMA(2,0,1)(0,0,1)[12] | 420.3 | 0.243 |
| ARIMA(2,0,1)(0,0,2)[12] (`auto.arima`) | 419.3 | 0.213 |

ARIMA(2,0,1) gave the best non-seasonal fit but its residuals still failed the Ljung-Box
test, with a visible spike at lag 12. Adding a seasonal moving-average term at lag 12 lowered
AICc by about 17 points and the residuals then passed (p = 0.24). The seasonal MA coefficient
is -0.41 with a standard error of 0.085.

**Interpretation of the lag-12 term.** It is probably not seasonality in prices. A 12-month
rate drops last year's monthly price change out of its window and adds the new one, so each
monthly shock re-enters the series, with the opposite sign, 12 months later. Last year's
change is already known when forecasting, so the seasonal term lets the model use this
"base effect".

### 3. Primary model

**ARIMA(2,0,1)(0,0,1)[12]** was fixed as the primary model before the 2026 data were
examined. `auto.arima` preferred a second seasonal MA term (AICc lower by 1 point), but the
difference is negligible and the pre-specified model was kept.

### 4. Evaluation

Forecasts for January to November 2026 were made from the model fitted through December 2025
and compared with the actual values. Benchmarks are a naive forecast (the last observed
value, 4.49%) and an ETS model. Accuracy is measured by RMSE and MAE.

## Results

### Test-window accuracy (January to November 2026)

| Model | RMSE | MAE |
|---|---|---|
| **ARIMA(2,0,1)(0,0,1)[12] (primary)** | **0.436** | **0.331** |
| ARIMA(2,0,1)(0,0,2)[12] | 0.455 | 0.381 |
| ARIMA(2,0,1) | 0.461 | 0.354 |
| ARIMA(4,0,0) | 0.627 | 0.568 |
| ARIMA(1,0,0) | 1.523 | 1.325 |
| ARIMA(2,1,1)(0,0,1)[12] (d = 1 check) | 1.990 | 1.679 |
| Naive | 1.937 | 1.635 |
| ETS | 1.930 | 1.631 |

![Test-window forecast](outputs/04_holdout_forecast.png)

- The primary model's errors are roughly a fifth of the naive benchmark's.
- All 11 actual values fall inside the 95% prediction intervals, although the intervals are very wide.
- The largest error was in May 2026 (actual 6.68, forecast 5.75), when inflation rose by about 1.1 points in one month.
- The d = 1 version performed about as badly as the naive forecast. Because it was fixed before the test, this is reported as a check, not used to justify d = 0 after the fact.
- The seasonal term's improvement on test accuracy is small (RMSE 0.461 to 0.436). Its main benefit was in-sample fit and the residual test.

Residual diagnostics for the primary model (`outputs/03_residual_diagnostics.png`) show no
significant autocorrelation, an approximately normal distribution, and a few large outliers.

### Forecast beyond the sample (illustration only)

The primary specification, refitted on the full sample through November 2026:

| Month | Point forecast | 95% interval |
|---|---|---|
| Dec 2026 | 7.80 | 6.46 to 9.15 |
| Mar 2027 | 8.26 | 5.01 to 11.51 |
| Nov 2027 | 7.35 | 1.76 to 12.94 |

The model reverts toward a long-run mean of about 6.7%, and the intervals widen quickly. This
is an illustration of the model's output, not a prediction of Kenyan inflation. Full tables
are in `outputs/`.

## Limitations

- **The 12-month rate is overlapping by construction.** Adjacent observations share 11 of 12
  months of price changes, so the series is smooth and strongly autocorrelated, and fit
  statistics look better than they would for monthly changes.
- **Univariate model.** It uses only past inflation and cannot anticipate supply shocks such as
  food, fuel or exchange-rate movements. The largest test-window error coincided with a sharp
  one-month rise.
- **Mean reversion drove much of the result.** December 2025 inflation was below the model's
  long-run mean and inflation rose back toward it during 2026. Had inflation stayed low, the
  naive forecast would have performed better.
- **Short, single test window.** Eleven consecutive months are strongly correlated and cover one
  episode, and a formal test of forecast accuracy would have little power. A rolling-origin evaluation over
  several years would give stronger evidence.
- **The forecast was not updated during 2026.** The November forecast is 11 steps ahead from
  December 2025. In practice the model would be refitted monthly.
- **Wide prediction intervals, assumed constant variance.** The residuals suggest variability
  that is uneven over time (larger swings around 2019 to 2020), which the intervals do not
  account for.
- **The choice of d is a judgement.** Different stationarity tests gave different answers.
- **Model selection used the training sample.** The primary model was chosen after examining
  diagnostics on data through 2025, including the residual spike that motivated the lag-12 term.
- **Data sources.** The series combines two sources that report different decimal precision,
  and the CPI basket was revised during the period.

## Possible extensions

- Rolling-origin evaluation (`tsCV`), with errors compared in calm months against months with large jumps.
- Model monthly inflation (the log difference of the CPI index), which removes the overlapping-window structure.
- Add exogenous regressors (ARIMAX), such as the exchange rate or fuel prices.
- Compare against a VAR including the policy rate.

## How to reproduce

Requires R. Install the packages once:

```r
install.packages(c("forecast", "tseries", "ggplot2"))
```

From the project root:

```bash
Rscript R/arima_inflation.R
```

The script validates the data, runs all steps, and writes tables and figures to `outputs/`
(about one minute). Package and R versions are saved to `outputs/session_info.txt`.

## Repository structure

```
R/arima_inflation.R     analysis script
data/                   input data and documentation
outputs/                tables and figures produced by the script
```

Figures: `01_series.png`, `02_acf_pacf.png`, `03_residual_diagnostics.png`,
`04_holdout_forecast.png`, `05_final_forecast.png`.

## AI assistance

The R script and first drafts of this README were developed with help from Claude (Anthropic).
I chose the research question and data, built and checked the dataset, ran each step of the
analysis, interpreted the diagnostics, and made the modelling decisions.
