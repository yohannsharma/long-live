# Issue #39: Baselines with region, income group and the other engineered features
#
# The baselines (#14-#16) use only log_gdp_pc, sec_enroll, u5_mort and log_pop.
# This script refits OLS and Lasso with the features 04_features.R already
# built, on the same country-grouped folds, so we can see whether they help:
#
#   base           the 4 baseline predictors
#   extended       base + region + income group + year + GDP x education
#   extended_lags  extended + the 1-year lags (*_lag1)
#
# OLS uses the unscaled data and Lasso the standardized data; both use the 0/1
# region/income dummy columns rather than factors. North America is Canada
# only, so in the CV fold that holds Canada out the training rows have no North
# America at all: lm() then can't estimate that dummy (NA coefficient), and
# predict_lm() treats it as 0 instead of failing on an unseen factor level.
#
# Lag rows: each country's first year has no lag, so extended_lags drops those
# rows (131 training rows, 1 test row). Its test set is therefore one row
# smaller than the others; the comparison table reports n_test.
#
# Caveats when reading coefficients:
#   - income group is the CURRENT WDI classification, fixed per country, so it
#     acts as a country-level label rather than a time-varying predictor.
#   - North America is Canada only (11 training rows).
#   - In the unscaled data the raw GDP x education product correlates ~0.97
#     with sec_enroll, so OLS coefficients on those two are unstable (the
#     predictions are fine). The scaled data used by Lasso centers first.
#
# Output: rows in output/tables/model_results.csv
#           (OLS_extended, OLS_extended_lags, Lasso_extended, Lasso_extended_lags)
#         output/tables/extended_baselines_comparison.csv
#         output/tables/extended_cv_folds.csv
#         output/tables/lasso_extended_coefficients.csv
#         output/tables/extended_feature_ablation.csv
#         output/models/ols_extended*.rds, lasso_extended*_model.rds

library(glmnet)
source("R/06_evaluate.R")

# --------------------------------------------------
# 1. Load prepared data and feature names
# --------------------------------------------------

model_data <- readRDS("data/processed/model_data.rds")
spec <- readRDS("data/processed/feature_spec.rds")

results_path <- "output/tables/model_results.csv"

dir.create("output/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("output/models", recursive = TRUE, showWarnings = FALSE)

base_predictors <- c("log_gdp_pc", "sec_enroll", "u5_mort", "log_pop")
extra_numeric <- c("year", spec$interaction)
lag_predictors <- spec$lags

# Region and income enter as the 0/1 dummy columns in both model families
feature_sets <- list(
  base = base_predictors,
  extended = c(base_predictors, extra_numeric, spec$dummies),
  extended_lags = c(base_predictors, extra_numeric, spec$dummies, lag_predictors)
)
ols_feature_sets <- feature_sets
lasso_feature_sets <- feature_sets

stopifnot(all(unlist(ols_feature_sets) %in% names(model_data$train)))
stopifnot(all(unlist(lasso_feature_sets) %in% names(model_data$train_scaled)))
stopifnot(length(model_data$fold_id) == nrow(model_data$train))

# --------------------------------------------------
# 2. Helpers
# --------------------------------------------------

# Rows where the outcome and every predictor are present and finite
complete_rows <- function(df, predictors) {
  values <- as.matrix(df[, c("life_exp", predictors), drop = FALSE])
  rowSums(!is.finite(values)) == 0
}

# predict() for lm that treats inestimable (NA) coefficients as 0
predict_lm <- function(fit, newdata) {
  beta <- coef(fit)
  beta[is.na(beta)] <- 0
  x <- model.matrix(delete.response(terms(fit)), newdata)
  as.numeric(x %*% beta)
}

metrics <- function(actual, predicted) {
  errors <- actual - predicted
  ss_tot <- sum((actual - mean(actual))^2)
  data.frame(
    RMSE = sqrt(mean(errors^2)),
    MAE = mean(abs(errors)),
    R2 = if (ss_tot == 0) NA_real_ else 1 - sum(errors^2) / ss_tot
  )
}

# Replace this model's previous row so reruns don't duplicate it
drop_previous_result <- function(model_name) {
  if (file.exists(results_path)) {
    existing <- read.csv(results_path)
    existing <- existing[
      !(existing$model == model_name & existing$dataset_variant == "main"),
      ,
      drop = FALSE
    ]
    write.csv(existing, results_path, row.names = FALSE)
  }
}

lambda_grid <- exp(seq(log(1000), log(0.0001), length.out = 200))

comparison <- data.frame()
cv_folds_all <- data.frame()
lasso_coefficients <- data.frame()

# --------------------------------------------------
# 3. OLS for each feature set
# --------------------------------------------------

for (set_name in names(ols_feature_sets)) {

  predictors <- ols_feature_sets[[set_name]]
  model_name <- if (set_name == "base") "OLS_4_predictors" else paste0("OLS_", set_name)

  train_keep <- complete_rows(model_data$train, predictors)
  test_keep <- complete_rows(model_data$test, predictors)

  train <- model_data$train[train_keep, , drop = FALSE]
  test <- model_data$test[test_keep, , drop = FALSE]
  fold_id <- model_data$fold_id[train_keep]

  stopifnot(length(unique(fold_id)) == 5)
  stopifnot(all(tapply(fold_id, train$iso3c, function(x) length(unique(x))) == 1))

  model_formula <- reformulate(predictors, response = "life_exp")

  cat("\n====================================\n")
  cat(model_name, "| train", nrow(train), "| test", nrow(test), "\n")
  cat("====================================\n")

  # Country-grouped CV on the existing folds
  cv_results <- data.frame()

  for (fold in sort(unique(fold_id))) {
    cv_fit <- lm(model_formula, data = train[fold_id != fold, , drop = FALSE])
    validation <- train[fold_id == fold, , drop = FALSE]
    cv_results <- rbind(
      cv_results,
      cbind(
        data.frame(model = model_name, fold = fold, n_validation = nrow(validation)),
        metrics(validation$life_exp, predict_lm(cv_fit, validation))
      )
    )
  }

  print(cv_results, row.names = FALSE)

  # Final fit on all training rows, evaluated on the test set
  final_model <- lm(model_formula, data = train)
  predictions <- predict_lm(final_model, test)

  # The 4-predictor baseline is already recorded by 07_linear_regression.R;
  # it is refit here only for the comparison table.
  if (set_name == "base") {
    test_results <- metrics(test$life_exp, predictions)
  } else {
    drop_previous_result(model_name)
    test_results <- evaluate_model(
      actual = test$life_exp,
      predicted = predictions,
      model = model_name,
      dataset_variant = "main",
      results_path = results_path
    )
    saveRDS(final_model, paste0("output/models/", tolower(model_name), ".rds"))

    cat("\nCoefficients:\n")
    print(summary(final_model)$coefficients)
  }

  cv_folds_all <- rbind(cv_folds_all, cv_results)

  comparison <- rbind(
    comparison,
    data.frame(
      model = model_name,
      family = "OLS",
      feature_set = set_name,
      n_features = sum(!is.na(coef(final_model))) - 1,
      n_train = nrow(train),
      n_test = nrow(test),
      cv_RMSE = mean(cv_results$RMSE),
      cv_RMSE_sd = sd(cv_results$RMSE),
      test_RMSE = test_results$RMSE,
      test_MAE = test_results$MAE,
      test_R2 = test_results$R2
    )
  )
}

# --------------------------------------------------
# 4. Lasso for each feature set (standardized data)
# --------------------------------------------------

for (set_name in names(lasso_feature_sets)) {

  predictors <- lasso_feature_sets[[set_name]]
  model_name <- if (set_name == "base") "Lasso" else paste0("Lasso_", set_name)

  train_keep <- complete_rows(model_data$train_scaled, predictors)
  test_keep <- complete_rows(model_data$test_scaled, predictors)

  train <- model_data$train_scaled[train_keep, , drop = FALSE]
  test <- model_data$test_scaled[test_keep, , drop = FALSE]
  fold_id <- as.integer(factor(model_data$fold_id[train_keep]))

  x_train <- as.matrix(train[, predictors, drop = FALSE])
  x_test <- as.matrix(test[, predictors, drop = FALSE])

  cat("\n====================================\n")
  cat(model_name, "| train", nrow(train), "| test", nrow(test), "\n")
  cat("====================================\n")

  # Same tuning setup as 09_regularized_regression.R
  cv_model <- cv.glmnet(
    x = x_train,
    y = train$life_exp,
    alpha = 1,
    lambda = lambda_grid,
    foldid = fold_id,
    family = "gaussian",
    type.measure = "mse",
    standardize = FALSE,
    grouped = FALSE,
    keep = TRUE
  )

  best_lambda <- cv_model$lambda.min
  best_index <- which(cv_model$lambda == best_lambda)

  # Per-fold RMSE from the out-of-fold predictions at the chosen lambda
  oof <- cv_model$fit.preval[, best_index]
  cv_results <- do.call(rbind, lapply(sort(unique(fold_id)), function(fold) {
    in_fold <- fold_id == fold
    cbind(
      data.frame(model = model_name, fold = fold, n_validation = sum(in_fold)),
      metrics(train$life_exp[in_fold], oof[in_fold])
    )
  }))

  print(cv_results, row.names = FALSE)
  cat("Lambda:", best_lambda, "\n")

  final_model <- glmnet(
    x = x_train,
    y = train$life_exp,
    alpha = 1,
    lambda = best_lambda,
    family = "gaussian",
    standardize = FALSE
  )

  predictions <- as.numeric(predict(final_model, newx = x_test))

  # The base Lasso is already recorded by 09_regularized_regression.R
  if (set_name == "base") {
    test_results <- metrics(test$life_exp, predictions)
  } else {
    drop_previous_result(model_name)
    test_results <- evaluate_model(
      actual = test$life_exp,
      predicted = predictions,
      model = model_name,
      dataset_variant = "main",
      results_path = results_path
    )
    saveRDS(final_model, paste0("output/models/", tolower(model_name), "_model.rds"))
  }

  # Which terms survive? Coefficients are in years per training-set SD
  # (per 1 unit for the 0/1 dummies).
  coefficient_matrix <- as.matrix(coef(final_model))
  lasso_coefficients <- rbind(
    lasso_coefficients,
    data.frame(
      model = model_name,
      feature = rownames(coefficient_matrix),
      coefficient = as.numeric(coefficient_matrix[, 1]),
      selected = as.numeric(coefficient_matrix[, 1]) != 0
    )
  )

  cv_folds_all <- rbind(cv_folds_all, cv_results)

  comparison <- rbind(
    comparison,
    data.frame(
      model = model_name,
      family = "Lasso",
      feature_set = set_name,
      n_features = sum(coefficient_matrix[-1, 1] != 0),
      n_train = nrow(train),
      n_test = nrow(test),
      cv_RMSE = mean(cv_results$RMSE),
      cv_RMSE_sd = sd(cv_results$RMSE),
      test_RMSE = test_results$RMSE,
      test_MAE = test_results$MAE,
      test_R2 = test_results$R2
    )
  )
}

# --------------------------------------------------
# 5. Compare with the 4-predictor baselines
# --------------------------------------------------

# Percent change in test RMSE against the same family's base model
base_rmse <- comparison$test_RMSE[comparison$feature_set == "base"]
names(base_rmse) <- comparison$family[comparison$feature_set == "base"]
comparison$test_RMSE_change_pct <-
  100 * (comparison$test_RMSE / base_rmse[comparison$family] - 1)

write.csv(comparison, "output/tables/extended_baselines_comparison.csv", row.names = FALSE)
write.csv(cv_folds_all, "output/tables/extended_cv_folds.csv", row.names = FALSE)
write.csv(lasso_coefficients, "output/tables/lasso_extended_coefficients.csv", row.names = FALSE)

cat("\n=== BASE vs. EXTENDED FEATURE SETS ===\n")
print(
  transform(
    comparison[, c("model", "n_features", "n_test", "cv_RMSE", "test_RMSE",
                   "test_MAE", "test_R2", "test_RMSE_change_pct")],
    cv_RMSE = round(cv_RMSE, 3),
    test_RMSE = round(test_RMSE, 3),
    test_MAE = round(test_MAE, 3),
    test_R2 = round(test_R2, 3),
    test_RMSE_change_pct = round(test_RMSE_change_pct, 1)
  ),
  row.names = FALSE
)

cat("\n=== TERMS DROPPED BY LASSO (extended sets) ===\n")
dropped <- lasso_coefficients[
  lasso_coefficients$model != "Lasso" &
    lasso_coefficients$feature != "(Intercept)" &
    !lasso_coefficients$selected,
  c("model", "feature")
]
if (nrow(dropped) == 0) cat("None: every term kept a nonzero coefficient.\n") else print(dropped, row.names = FALSE)

# --------------------------------------------------
# 6. Which feature group drives the change? (OLS)
# --------------------------------------------------

# Add one group at a time to the 4 baseline predictors. Grouped CV measures
# generalization to unseen countries; the test set measures generalization to
# later years, so a feature can help one and not the other (e.g. year).
# mean_test_residual > 0 means the model under-predicts 2015-2019.

region_dummies <- grep("^region_", spec$dummies, value = TRUE)
income_dummies <- grep("^income_", spec$dummies, value = TRUE)

ablation_sets <- list(
  base = base_predictors,
  plus_year = c(base_predictors, "year"),
  plus_region = c(base_predictors, region_dummies),
  plus_income = c(base_predictors, income_dummies),
  plus_interaction = c(base_predictors, spec$interaction),
  extended_without_year = c(base_predictors, spec$dummies, spec$interaction),
  extended = feature_sets$extended
)

ablation <- do.call(rbind, lapply(names(ablation_sets), function(set_name) {
  model_formula <- reformulate(ablation_sets[[set_name]], response = "life_exp")
  train <- model_data$train
  test <- model_data$test
  fold_id <- model_data$fold_id

  cv_rmse <- sapply(sort(unique(fold_id)), function(fold) {
    cv_fit <- lm(model_formula, data = train[fold_id != fold, , drop = FALSE])
    validation <- train[fold_id == fold, , drop = FALSE]
    metrics(validation$life_exp, predict_lm(cv_fit, validation))$RMSE
  })

  fit <- lm(model_formula, data = train)
  predictions <- predict_lm(fit, test)

  data.frame(
    feature_set = set_name,
    cv_RMSE = mean(cv_rmse),
    test_RMSE = metrics(test$life_exp, predictions)$RMSE,
    mean_test_residual = mean(test$life_exp - predictions)
  )
}))

write.csv(ablation, "output/tables/extended_feature_ablation.csv", row.names = FALSE)

cat("\n=== OLS: ADDING ONE FEATURE GROUP AT A TIME ===\n")
print(
  transform(
    ablation,
    cv_RMSE = round(cv_RMSE, 3),
    test_RMSE = round(test_RMSE, 3),
    mean_test_residual = round(mean_test_residual, 3)
  ),
  row.names = FALSE
)

cat("\nIssue #39 completed successfully!\n")
