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

boost_formula <- reformulate(predictors, response = "life_exp")

tuning <- expand.grid(
  shrinkage = c(0.03, 0.1),
  interaction.depth = c(1, 3),
  n.trees = c(200, 500)
)

print(tuning, row.names = FALSE)

folds <- sort(unique(fold_id))
tuning$mean_cv_rmse <- NA_real_

for (i in seq_len(nrow(tuning))) {
  fold_rmse <- numeric(length(folds))

  for (k in seq_along(folds)) {
    is_validation <- fold_id == folds[k]
    validation <- train[is_validation, ]

    # Use the same seed across settings for a given fold
    set.seed(475 + k)

    boost <- gbm::gbm(
      formula = boost_formula,
      data = train[!is_validation, ],
      distribution = "gaussian",
      shrinkage = tuning$shrinkage[i],
      interaction.depth = tuning$interaction.depth[i],
      n.trees = tuning$n.trees[i],
      n.cores = 1,
      verbose = FALSE
    )

    predicted <- predict(
      boost,
      newdata = validation,
      n.trees = tuning$n.trees[i]
    )

    fold_rmse[k] <- sqrt(mean((validation$life_exp - predicted)^2))
  }

  tuning$mean_cv_rmse[i] <- mean(fold_rmse)
}

# Show the settings with the lowest mean validation error first
tuning <- tuning[order(tuning$mean_cv_rmse), ]
print(tuning, row.names = FALSE)

# Fit the selected model on all 1,828 training rows
best <- tuning[1, ]
set.seed(475)

final_boost <- gbm::gbm(
  formula = boost_formula,
  data = train,
  distribution = "gaussian",
  shrinkage = best$shrinkage,
  interaction.depth = best$interaction.depth,
  n.trees = best$n.trees,
  n.cores = 1,
  verbose = FALSE
)

# Predict life expectancy for the 581 held-out test rows
test_predictions <- as.numeric(
  predict(final_boost, newdata = test, n.trees = best$n.trees)
)

# Calculate test metrics with the team's shared helper
metrics_file <- tempfile(fileext = ".csv")
boost_result <- evaluate_model(
  actual = test$life_exp,
  predicted = test_predictions,
  model = "Gradient_Boosting",
  dataset_variant = "main",
  results_path = metrics_file
)
unlink(metrics_file)
print(boost_result)

# Keep one gradient boosting result when the script is rerun
results_path <- "output/tables/model_results.csv"
results <- read.csv(results_path)
previous_boost <- results$model == "Gradient_Boosting" &
                  results$dataset_variant == "main"
results <- rbind(results[!previous_boost, ], boost_result)
write.csv(results, results_path, row.names = FALSE)

# Save the tuning table and fitted model
write.csv(tuning, "output/tables/gradient_boosting_cv.csv", row.names = FALSE)
dir.create("output/models", recursive = TRUE, showWarnings = FALSE)
saveRDS(final_boost, "output/models/gradient_boosting.rds")