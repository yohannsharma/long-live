source("R/06_evaluate.R")

model_data <- readRDS("data/processed/model_data.rds")
feature_spec <- readRDS("data/processed/feature_spec.rds")

train <- model_data$train
test <- model_data$test
fold_id <- model_data$fold_id

predictors <- c(
  "log_gdp_pc", "sec_enroll", "u5_mort", "log_pop", "year",
  feature_spec$interaction, feature_spec$dummies
)

# XGBoost takes the predictors and target separately
x_train <- as.matrix(train[, predictors, drop = FALSE])
y_train <- train$life_exp

# Try two learning rates, two tree depths, and two boosting round counts
tuning <- expand.grid(
  eta = c(0.03, 0.10),
  max_depth = c(2, 4),
  nrounds = c(100, 300)
)

cat("Training rows:", nrow(x_train), "\n")
cat("Predictor columns:", ncol(x_train), "\n")
print(tuning, row.names = FALSE)

folds <- sort(unique(fold_id))
tuning$mean_cv_rmse <- NA_real_

for (i in seq_len(nrow(tuning))) {
  fold_rmse <- numeric(length(folds))

  for (k in seq_along(folds)) {
    is_validation <- fold_id == folds[k]

    # Give XGBoost the predictors and life expectancy for the training folds
    dtrain <- xgboost::xgb.DMatrix(
      data = x_train[!is_validation, , drop = FALSE],
      label = y_train[!is_validation]
    )

    model <- xgboost::xgb.train(
      params = list(
        objective = "reg:squarederror",
        eta = tuning$eta[i],
        max_depth = tuning$max_depth[i],
        seed = 475L,
        nthread = 1L
      ),
      data = dtrain,
      nrounds = tuning$nrounds[i],
      verbose = 0
    )

    # Predict life expectancy for the countries held out in this fold
    predicted <- predict(model, x_train[is_validation, , drop = FALSE])
    actual <- y_train[is_validation]
    fold_rmse[k] <- sqrt(mean((actual - predicted)^2))
  }

  tuning$mean_cv_rmse[i] <- mean(fold_rmse)
}

# Put the settings with the lowest mean validation error first
tuning <- tuning[order(tuning$mean_cv_rmse), ]
print(tuning, row.names = FALSE)

# Fit the winning settings on all 1,828 training rows
best <- tuning[1, ]
dtrain_full <- xgboost::xgb.DMatrix(data = x_train, label = y_train)

final_xgb <- xgboost::xgb.train(
  params = list(
    objective = "reg:squarederror",
    eta = best$eta,
    max_depth = best$max_depth,
    seed = 475L,
    nthread = 1L
  ),
  data = dtrain_full,
  nrounds = best$nrounds,
  verbose = 0
)

# Predict the 581 test rows using the same predictors in the same order
x_test <- as.matrix(test[, predictors, drop = FALSE])
test_predictions <- as.numeric(predict(final_xgb, x_test))

# Calculate test metrics with the team's shared helper
metrics_file <- tempfile(fileext = ".csv")
xgb_result <- evaluate_model(
  actual = test$life_exp,
  predicted = test_predictions,
  model = "XGBoost",
  dataset_variant = "main",
  results_path = metrics_file
)
unlink(metrics_file)
print(xgb_result)

# Keep one XGBoost result in the shared table when the script is rerun
results_path <- "output/tables/model_results.csv"
results <- read.csv(results_path)
previous_xgb <- results$model == "XGBoost" &
                results$dataset_variant == "main"
results <- rbind(results[!previous_xgb, ], xgb_result)
write.csv(results, results_path, row.names = FALSE)

# Save all eight tuning results and the fitted model
write.csv(tuning, "output/tables/xgboost_cv.csv", row.names = FALSE)
dir.create("output/models", recursive = TRUE, showWarnings = FALSE)
xgboost::xgb.save(final_xgb, "output/models/xgboost.ubj")