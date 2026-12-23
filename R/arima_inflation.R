# ------------------------------------------------------------------
# Kenya headline inflation: ARIMA modelling and forecasting
# Run from the project root:  Rscript R/arima_inflation.R
#
# Design: all model identification (stationarity tests, ACF/PACF,
# candidate comparison) uses ONLY data up to SPLIT_DATE. Months after
# SPLIT_DATE are used once, to test the forecasts.
# ------------------------------------------------------------------

suppressPackageStartupMessages({
  library(forecast)
  library(tseries)
  library(ggplot2)
})

DATA_FILE  <- "data/kenya_inflation.csv"
OUT_DIR    <- "outputs"
SPLIT_DATE <- as.Date("2025-12-01")   # last month of the training sample
HORIZON    <- 12                      # months forecast beyond the last observation
PRIMARY    <- "ARIMA(2,0,1)(0,0,1)[12]"   # chosen from pre-2026 diagnostics (see README)
set.seed(1)
dir.create(OUT_DIR, showWarnings = FALSE)

# Readable label such as "ARIMA(2,0,1)(0,0,1)[12]" from a fitted model
model_label <- function(f) {
  a <- f$arma   # p, q, P, Q, period, d, D
  base <- sprintf("ARIMA(%d,%d,%d)", a[1], a[6], a[2])
  if (a[3] + a[4] + a[7] > 0) {
    base <- paste0(base, sprintf("(%d,%d,%d)[%d]", a[3], a[7], a[4], a[5]))
  }
  base
}

# Refit the same specification on a different sample
refit <- function(f, data) {
  a <- f$arma
  Arima(data, order = c(a[1], a[6], a[2]),
        seasonal = list(order = c(a[3], a[7], a[4]), period = a[5]))
}

# ---- 1. Load and validate the data -------------------------------
if (!file.exists(DATA_FILE)) {
  stop("Data file not found. See data/README.md for how to create ", DATA_FILE)
}
raw <- read.csv(DATA_FILE, stringsAsFactors = FALSE)
stopifnot(all(c("date", "inflation") %in% names(raw)))

raw$date <- as.Date(raw$date)
stopifnot(!anyNA(raw$date), !anyNA(raw$inflation))
raw$date <- as.Date(format(raw$date, "%Y-%m-01"))      # normalise to month start
raw <- raw[order(raw$date), ]

if (anyDuplicated(raw$date) > 0) stop("Duplicate months in the data.")
all_months <- seq(min(raw$date), max(raw$date), by = "month")
if (length(all_months) != nrow(raw)) {
  stop("Missing months in the data: ",
       paste(format(setdiff(all_months, raw$date), "%Y-%m"), collapse = ", "))
}

y <- ts(raw$inflation,
        start = c(as.integer(format(min(raw$date), "%Y")),
                  as.integer(format(min(raw$date), "%m"))),
        frequency = 12)

n_train <- sum(raw$date <= SPLIT_DATE)
HOLDOUT <- length(y) - n_train
stopifnot(n_train >= 60, HOLDOUT >= 3)
train <- subset(y, end   = n_train)
test  <- subset(y, start = n_train + 1)

cat("Full sample :", format(min(raw$date), "%b %Y"), "to",
    format(max(raw$date), "%b %Y"), "|", length(y), "observations\n")
cat("Training    : through", format(SPLIT_DATE, "%b %Y"), "|", n_train, "observations\n")
cat("Test window :", HOLDOUT, "months (",
    format(min(raw$date[raw$date > SPLIT_DATE]), "%b %Y"), "to",
    format(max(raw$date), "%b %Y"), ")\n\n")

# ---- 2. Look at the series ---------------------------------------
p_series <- autoplot(y) +
  geom_vline(xintercept = as.numeric(time(y))[n_train], linetype = "dashed") +
  labs(title = "Kenya headline inflation (12-month rate)",
       subtitle = "Dashed line: end of training sample",
       x = NULL, y = "Per cent") +
  theme_minimal()
ggsave(file.path(OUT_DIR, "01_series.png"), p_series,
       width = 8, height = 4.5, dpi = 150)

# ---- 3. Stationarity tests (training sample only) ----------------
dtrain <- diff(train)
run <- function(f, x) suppressWarnings(f(x))
adf_l <- run(adf.test,  train); kpss_l <- run(kpss.test, train)
adf_d <- run(adf.test, dtrain); kpss_d <- run(kpss.test, dtrain)

stationarity <- data.frame(
  series    = rep(c("Level", "First difference"), each = 2),
  test      = rep(c("ADF", "KPSS"), 2),
  null_hyp  = rep(c("Unit root", "Stationary"), 2),
  statistic = round(c(adf_l$statistic, kpss_l$statistic,
                      adf_d$statistic, kpss_d$statistic), 3),
  p_value   = c(adf_l$p.value, kpss_l$p.value,
                adf_d$p.value, kpss_d$p.value)
)
print(stationarity)
write.csv(stationarity, file.path(OUT_DIR, "stationarity_tests.csv"),
          row.names = FALSE)
cat("ndiffs (ADF):", ndiffs(train, test = "adf"),
    "| ndiffs (KPSS):", ndiffs(train, test = "kpss"), "\n\n")

# ---- 4. ACF / PACF (training sample only) ------------------------
png(file.path(OUT_DIR, "02_acf_pacf.png"), width = 1400, height = 1000, res = 150)
par(mfrow = c(2, 2))
Acf(train,   main = "ACF: level");            Pacf(train,   main = "PACF: level")
Acf(dtrain,  main = "ACF: first difference"); Pacf(dtrain,  main = "PACF: first difference")
dev.off()

# ---- 5. Candidate models, fitted on the training sample ----------
# d = 0 is used throughout: the level ACF decays and the tests are
# borderline-stationary. A d = 1 version is included as a robustness check.
fits <- list(
  Arima(train, order = c(1, 0, 0)),
  Arima(train, order = c(4, 0, 0)),
  Arima(train, order = c(2, 0, 1)),
  Arima(train, order = c(2, 0, 1), seasonal = list(order = c(0, 0, 1), period = 12)),
  auto.arima(train, d = 0, allowdrift = FALSE,
             stepwise = FALSE, approximation = FALSE)
)
names(fits) <- vapply(fits, model_label, "")
fits <- fits[!duplicated(names(fits))]
if (!PRIMARY %in% names(fits)) stop("PRIMARY model not among candidates.")

# Robustness check (different d, so its AICc is not comparable with the others)
robust <- Arima(train, order = c(2, 1, 1), seasonal = list(order = c(0, 0, 1), period = 12))
fits_all <- c(fits, setNames(list(robust), paste(model_label(robust), "[d=1 check]")))

ljung <- function(f) {
  Box.test(residuals(f), lag = 24, type = "Ljung-Box",
           fitdf = sum(f$arma[1:4]))$p.value
}
fc <- lapply(fits_all, forecast, h = HOLDOUT)

score <- function(f, col) round(accuracy(f, test)["Test set", col], 3)
comparison <- data.frame(
  model      = names(fits_all),
  AICc       = round(vapply(fits_all, function(f) f$aicc, 0), 1),
  LjungBox_p = round(vapply(fits_all, ljung, 0), 3),
  RMSE_test  = vapply(fc, score, 0, col = "RMSE"),
  MAE_test   = vapply(fc, score, 0, col = "MAE"),
  row.names  = NULL
)
comparison$AICc[grepl("d=1 check", comparison$model)] <- NA

bench <- list(Naive = naive(train, h = HOLDOUT),
              ETS   = forecast(ets(train), h = HOLDOUT))
bench_tab <- data.frame(
  model = names(bench), AICc = NA, LjungBox_p = NA,
  RMSE_test = vapply(bench, score, 0, col = "RMSE"),
  MAE_test  = vapply(bench, score, 0, col = "MAE"),
  row.names = NULL
)
comparison <- rbind(comparison, bench_tab)
print(comparison)
write.csv(comparison, file.path(OUT_DIR, "model_comparison.csv"), row.names = FALSE)

best_aicc <- names(fits)[which.min(vapply(fits, function(f) f$aicc, 0))]
cat("\nLowest training AICc among d = 0 candidates:", best_aicc, "\n")
cat("Pre-specified primary model:", PRIMARY, "\n\n")

# ---- 6. Residual diagnostics for the primary model ---------------
primary_fit <- fits[[PRIMARY]]
print(summary(primary_fit))

png(file.path(OUT_DIR, "03_residual_diagnostics.png"),
    width = 1400, height = 1000, res = 150)
checkresiduals(primary_fit)
dev.off()

# ---- 7. Test-window results --------------------------------------
fcp <- fc[[PRIMARY]]
months <- raw$date[raw$date > SPLIT_DATE]
detail <- data.frame(
  month    = format(months, "%Y-%m"),
  actual   = round(as.numeric(test), 2),
  forecast = round(as.numeric(fcp$mean), 2),
  lo95     = round(as.numeric(fcp$lower[, 2]), 2),
  hi95     = round(as.numeric(fcp$upper[, 2]), 2),
  naive    = round(as.numeric(bench$Naive$mean), 2)
)
detail$error       <- round(detail$actual - detail$forecast, 2)
detail$inside_95pc <- detail$actual >= detail$lo95 & detail$actual <= detail$hi95
print(detail)
write.csv(detail, file.path(OUT_DIR, "test_window_detail.csv"), row.names = FALSE)

p_holdout <- autoplot(fcp, include = 36) +
  autolayer(test, series = "Actual") +
  labs(title = paste("Test-window forecast:", PRIMARY),
       x = NULL, y = "Per cent") +
  theme_minimal()
ggsave(file.path(OUT_DIR, "04_holdout_forecast.png"), p_holdout,
       width = 8, height = 4.5, dpi = 150)

# ---- 8. Refit on the full sample and forecast ahead --------------
final_fit <- refit(primary_fit, y)
fc_final  <- forecast(final_fit, h = HORIZON, level = c(80, 95))

future_dates <- seq(max(raw$date), by = "month", length.out = HORIZON + 1)[-1]
forecast_tab <- data.frame(
  month = format(future_dates, "%Y-%m"),
  point = round(as.numeric(fc_final$mean), 2),
  lo80  = round(as.numeric(fc_final$lower[, 1]), 2),
  hi80  = round(as.numeric(fc_final$upper[, 1]), 2),
  lo95  = round(as.numeric(fc_final$lower[, 2]), 2),
  hi95  = round(as.numeric(fc_final$upper[, 2]), 2)
)
print(forecast_tab)
write.csv(forecast_tab, file.path(OUT_DIR, "forecast_next_12_months.csv"),
          row.names = FALSE)

p_final <- autoplot(fc_final, include = 60) +
  labs(title = paste0("Forecast: ", model_label(final_fit)),
       x = NULL, y = "Per cent") +
  theme_minimal()
ggsave(file.path(OUT_DIR, "05_final_forecast.png"), p_final,
       width = 8, height = 4.5, dpi = 150)

writeLines(capture.output(sessionInfo()), file.path(OUT_DIR, "session_info.txt"))
cat("\nDone. Results saved to", OUT_DIR, "\n")
