# Issue #27: How do the models and importances change across time windows?
#
# The proposal splits 2000-2019 into four windows: 2000-04, 2005-09, 2010-14
# and 2015-19. Inside each window we refit three models from scratch:
#   - OLS_extended   (R/11): the best linear model
#   - Random_Forest  (R/16): the best model overall
#   - XGBoost        (R/18): the runner-up
# The forest and XGBoost reuse the winning settings from their CV tables.
#
# Each window is scored with the project's 5 country-grouped CV folds (#12):
# a model never sees any year of the countries it is scored on. All rows,
# including 2015-2019, are used here only to describe how the relationships
# shift over time; the main train/test comparison in model_results.csv is
# unchanged.
#
# Per window we report:
#   1. Out-of-fold RMSE, MAE and R2 for each model       -> time_windows_metrics.csv
#   2. Grouped permutation importance (rise in CV RMSE
#      when one indicator is shuffled in the held-out
#      fold, mean of 10 shuffles)                         -> time_windows_importance.csv
#   3. Standardized OLS coefficients for the four base
#      indicators (1 SD change, scaled within the window) -> time_windows_coefficients.csv
#
# Caveats: windows are small (575-627 rows) and the 2000-04 window is the
# thinnest (2000 has 83 rows), so window-to-window differences of a few tenths
# of a year are within noise. GDP, enrollment and child mortality are highly
# correlated, so importance shows how much a model relies on an indicator,
# not a causal effect.

source("R/06_evaluate.R")
library(ggplot2)

set.seed(475)
n_repeats <- 10

model_data <- readRDS("data/processed/model_data.rds")
feature_spec <- readRDS("data/processed/feature_spec.rds")

all_rows <- rbind(model_data$train, model_data$test)

# Country -> CV fold, as assigned in R/05_split_scale.R
fold_of <- setNames(model_data$folds$fold, model_data$folds$iso3c)
all_rows$fold <- unname(fold_of[all_rows$iso3c])
stopifnot(!anyNA(all_rows$fold))

windows <- data.frame(
  window = c("2000-04", "2005-09", "2010-14", "2015-19"),
  start  = c(2000, 2005, 2010, 2015),
  end    = c(2004, 2009, 2014, 2019)
)

base_features <- c("log_gdp_pc", "sec_enroll", "u5_mort", "log_pop")
predictors <- c(
  base_features, "year",
  feature_spec$interaction, feature_spec$dummies
)

# Indicators are shuffled as whole concepts (same grouping as R/13):
# the GDP x enrollment interaction is rebuilt after shuffling either part,
# and region / income dummies move together.
concepts <- list(
  "GDP per capita"       = "log_gdp_pc",
  "Secondary enrollment" = "sec_enroll",
  "Under-5 mortality"    = "u5_mort",
  "Population"           = "log_pop",
  "Year"                 = "year",
  "Region"               = grep("^region_", feature_spec$dummies, value = TRUE),
  "Income group"         = grep("^income_", feature_spec$dummies, value = TRUE)
)

# Winning settings from the main CV runs (rows are sorted best first)
rf_best <- read.csv("output/tables/random_forest_cv.csv")[1, ]
xgb_best <- read.csv("output/tables/xgboost_cv.csv")[1, ]

# ---- Model wrappers: fit on a data frame, return a predict function --------

# lm drops a dummy that is all zero in the training fold (North America is
# Canada only); treat that coefficient as 0 so prediction still works.
fit_ols <- function(df) {
  fit <- lm(reformulate(predictors, response = "life_exp"), data = df)
  beta <- coef(fit)
  beta[is.na(beta)] <- 0
  function(newdata) {
    x <- model.matrix(delete.response(terms(fit)), newdata)
    as.numeric(x %*% beta)
  }
}

fit_rf <- function(df) {
  forest <- ranger::ranger(
    formula = reformulate(predictors, response = "life_exp"),
    data = df[, c("life_exp", predictors)],
    mtry = min(rf_best$mtry, length(predictors)),
    num.trees = rf_best$num.trees,
    seed = 475,
    num.threads = 1
  )
  function(newdata) predict(forest, data = newdata[, predictors])$predictions
}

fit_xgb <- function(df) {
  dtrain <- xgboost::xgb.DMatrix(
    data = as.matrix(df[, predictors]),
    label = df$life_exp
  )
  booster <- xgboost::xgb.train(
    params = list(
      objective = "reg:squarederror",
      eta = xgb_best$eta,
      max_depth = xgb_best$max_depth,
      seed = 475L,
      nthread = 1L
    ),
    data = dtrain,
    nrounds = xgb_best$nrounds,
    verbose = 0
  )
  function(newdata) {
    as.numeric(predict(booster, as.matrix(newdata[, predictors])))
  }
}

models <- list(
  OLS_extended  = fit_ols,
  Random_Forest = fit_rf,
  XGBoost       = fit_xgb
)

rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))

shuffle_concept <- function(df, cols) {
  idx <- sample(nrow(df))
  df[, cols] <- df[idx, cols, drop = FALSE]
  df$log_gdp_x_sec_enroll <- df$log_gdp_pc * df$sec_enroll
  df
}

# Sanity check: the rebuild formula matches the stored interaction column
stopifnot(max(abs(all_rows$log_gdp_pc * all_rows$sec_enroll -
                    all_rows$log_gdp_x_sec_enroll)) < 1e-8)

# ---- Fit every model in every window and fold ------------------------------

metrics <- list()
importance <- list()
coefficients <- list()

for (w in seq_len(nrow(windows))) {
  win <- windows[w, ]
  df <- all_rows[all_rows$year >= win$start & all_rows$year <= win$end, ]
  folds <- sort(unique(df$fold))

  cat(sprintf("\n%s: %d rows, %d countries\n",
              win$window, nrow(df), length(unique(df$iso3c))))

  for (model_name in names(models)) {
    oof <- rep(NA_real_, nrow(df))
    # Rows = folds, columns = concepts; sum of squared errors after shuffling
    shuffled_sse <- matrix(0, nrow = n_repeats, ncol = length(concepts),
                           dimnames = list(NULL, names(concepts)))

    for (k in folds) {
      is_validation <- df$fold == k
      predict_fn <- models[[model_name]](df[!is_validation, ])
      validation <- df[is_validation, ]
      oof[is_validation] <- predict_fn(validation)

      for (r in seq_len(n_repeats)) {
        for (concept in names(concepts)) {
          shuffled <- shuffle_concept(validation, concepts[[concept]])
          shuffled_sse[r, concept] <- shuffled_sse[r, concept] +
            sum((validation$life_exp - predict_fn(shuffled))^2)
        }
      }
    }

    stopifnot(!anyNA(oof))
    result <- evaluate_model(
      actual = df$life_exp,
      predicted = oof,
      model = model_name,
      dataset_variant = "main",
      results_path = tempfile(fileext = ".csv")
    )
    metrics[[length(metrics) + 1]] <- data.frame(
      window = win$window,
      model = model_name,
      rows = nrow(df),
      countries = length(unique(df$iso3c)),
      cv_rmse = result$RMSE,
      cv_mae = result$MAE,
      cv_r2 = result$R2
    )

    base_rmse <- rmse(df$life_exp, oof)
    rise <- sqrt(shuffled_sse / nrow(df)) - base_rmse
    importance[[length(importance) + 1]] <- data.frame(
      window = win$window,
      model = model_name,
      indicator = names(concepts),
      rmse_increase = colMeans(rise),
      rmse_increase_sd = apply(rise, 2, sd),
      row.names = NULL
    )
    cat(sprintf("  %-14s CV RMSE %.3f  R2 %.3f\n",
                model_name, result$RMSE, result$R2))
  }

  # Standardized OLS on the four base indicators, fitted on the whole window
  z <- df
  z[, c("life_exp", base_features)] <- scale(df[, c("life_exp", base_features)])
  coef_fit <- summary(lm(reformulate(base_features, response = "life_exp"),
                         data = z))$coefficients
  coefficients[[w]] <- data.frame(
    window = win$window,
    term = base_features,
    std_coef = coef_fit[base_features, "Estimate"],
    std_error = coef_fit[base_features, "Std. Error"],
    row.names = NULL
  )
}

metrics <- do.call(rbind, metrics)
importance <- do.call(rbind, importance)
coefficients <- do.call(rbind, coefficients)

cat("\nCV RMSE by window (years):\n")
print(reshape(metrics[, c("window", "model", "cv_rmse")],
              idvar = "window", timevar = "model", direction = "wide"),
      row.names = FALSE, digits = 3)

cat("\nStandardized OLS coefficients (base indicators only):\n")
print(reshape(coefficients[, c("window", "term", "std_coef")],
              idvar = "term", timevar = "window", direction = "wide"),
      row.names = FALSE, digits = 3)

write.csv(metrics, "output/tables/time_windows_metrics.csv", row.names = FALSE)
write.csv(importance, "output/tables/time_windows_importance.csv",
          row.names = FALSE)
write.csv(coefficients, "output/tables/time_windows_coefficients.csv",
          row.names = FALSE)

# ---- Figure: CV error and importance by window -----------------------------

text_main <- "#1f2933"
text_muted <- "#616e7c"
grid_col <- "#e4e7eb"
model_colours <- c(OLS_extended = "#7b8794", Random_Forest = "#2f6f9f",
                   XGBoost = "#d9822b")
model_labels <- c(OLS_extended = "OLS (extended)",
                  Random_Forest = "Random forest", XGBoost = "XGBoost")

theme_windows <- theme_minimal(base_size = 11) +
  theme(
    text = element_text(colour = text_main),
    axis.text = element_text(colour = text_muted),
    panel.grid.minor = element_blank(),
    panel.grid.major.x = element_blank(),
    panel.grid.major.y = element_line(colour = grid_col, linewidth = 0.3),
    plot.title = element_text(face = "bold", size = 12),
    plot.title.position = "plot",
    plot.caption = element_text(colour = text_muted, size = 8, hjust = 0),
    plot.caption.position = "plot",
    strip.text = element_text(face = "bold", hjust = 0),
    legend.position = "top",
    legend.justification = "left",
    legend.title = element_blank()
  )

fig_rmse <- ggplot(metrics, aes(window, cv_rmse, colour = model,
                                group = model)) +
  geom_line(linewidth = 0.8) +
  geom_point(size = 2.2) +
  scale_colour_manual(values = model_colours, labels = model_labels) +
  scale_y_continuous(limits = c(2, 3.25)) +
  labs(
    title = "Prediction error within each time window",
    subtitle = paste0("Models refit inside each window; RMSE from 5 ",
                      "country-grouped CV folds (held-out countries)."),
    x = NULL, y = "CV RMSE (years)",
    caption = "Source: World Bank WDI; main dataset."
  ) +
  theme_windows

ggsave("output/figures/time_windows_rmse.png", fig_rmse,
       width = 7.5, height = 4.5, dpi = 300, bg = "white")

importance$indicator <- factor(importance$indicator,
                               levels = rev(names(concepts)))
# Reverse so the earliest window is the top bar in each group
importance$window <- factor(importance$window, levels = rev(windows$window))
importance$model_label <- factor(model_labels[importance$model],
                                 levels = model_labels)

fig_importance <- ggplot(importance,
                         aes(rmse_increase, indicator, fill = window)) +
  geom_col(position = position_dodge(width = 0.8), width = 0.75) +
  facet_wrap(~ model_label, nrow = 1) +
  scale_fill_manual(values = c("2000-04" = "#c6dbef", "2005-09" = "#6baed6",
                               "2010-14" = "#2171b5", "2015-19" = "#08306b")) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.05))) +
  labs(
    title = "Which indicators matter in each time window",
    subtitle = paste0("Rise in CV RMSE (years) when one indicator is ",
                      "shuffled in the held-out fold. Mean of 10 shuffles."),
    x = "Rise in CV RMSE (years)", y = NULL,
    caption = paste0(
      "GDP, enrollment and child mortality are strongly correlated, so a ",
      "model can partly lean on the others when one is shuffled.\n",
      "Source: World Bank WDI; main dataset."
    )
  ) +
  theme_windows +
  theme(panel.grid.major.x = element_line(colour = grid_col, linewidth = 0.3),
        panel.grid.major.y = element_blank()) +
  guides(fill = guide_legend(reverse = TRUE))

ggsave("output/figures/time_windows_importance.png", fig_importance,
       width = 10, height = 5.5, dpi = 300, bg = "white")

cat("\nTime-window analysis completed successfully!\n")
