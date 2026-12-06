# Issue #20: Random forest for predicting life expectancy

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

forest_formula <- reformulate(predictors, response = "life_exp")

tuning <- expand.grid(
  mtry = c(3, 7, length(predictors)),
  num.trees = c(200, 500)
)

folds <- sort(unique(fold_id))
tuning$mean_cv_rmse <- NA_real_

for (i in seq_len(nrow(tuning))) {
  fold_rmse <- numeric(length(folds))

  for (k in seq_along(folds)) {
    is_validation <- fold_id == folds[k]

    forest <- ranger::ranger(
      formula = forest_formula,
      data = train[!is_validation, ],
      mtry = tuning$mtry[i],
      num.trees = tuning$num.trees[i],
      seed = 475,
      num.threads = 1
    )

    validation <- train[is_validation, ]
    predicted <- predict(forest, data = validation)$predictions
    fold_rmse[k] <- sqrt(mean((validation$life_exp - predicted)^2))
  }

  tuning$mean_cv_rmse[i] <- mean(fold_rmse)
}

# Put the settings with the lowest mean validation error first
tuning <- tuning[order(tuning$mean_cv_rmse), ]
print(tuning, row.names = FALSE)

# Fit the winning forest on all 1,828 training rows
best <- tuning[1, ]

final_forest <- ranger::ranger(
  formula = forest_formula,
  data = train,
  mtry = best$mtry,
  num.trees = best$num.trees,
  seed = 475,
  num.threads = 1
)

# Predict life expectancy for the 581 held-out test rows
test_predictions <- predict(final_forest, data = test)$predictions

# Calculate test metrics using the team's shared helper
metrics_file <- tempfile(fileext = ".csv")
forest_result <- evaluate_model(
  actual = test$life_exp,
  predicted = test_predictions,
  model = "Random_Forest",
  dataset_variant = "main",
  results_path = metrics_file
)
unlink(metrics_file)
print(forest_result)

# Update the shared table, keeping one row for this model and dataset
results_path <- "output/tables/model_results.csv"
results <- read.csv(results_path)
previous_forest <- results$model == "Random_Forest" &
                   results$dataset_variant == "main"
results <- rbind(results[!previous_forest, ], forest_result)
write.csv(results, results_path, row.names = FALSE)

# Save the tuning table and fitted model
write.csv(tuning, "output/tables/random_forest_cv.csv", row.names = FALSE)
dir.create("output/models", recursive = TRUE, showWarnings = FALSE)
saveRDS(final_forest, "output/models/random_forest.rds")