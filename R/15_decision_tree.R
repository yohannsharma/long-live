# Issue #19: Decision tree for predicting life expectancy

source("R/06_evaluate.R")

model_data <- readRDS("data/processed/model_data.rds")
train <- model_data$train
test <- model_data$test
fold_id <- model_data$fold_id

# Use the team's extended predictors without lags
feature_spec <- readRDS("data/processed/feature_spec.rds")

predictors <- c(
  "log_gdp_pc", "sec_enroll", "u5_mort", "log_pop", "year",
  feature_spec$interaction, feature_spec$dummies
)

tree_formula <- reformulate(predictors, response = "life_exp")

# Try every combination of complexity and maximum depth
tuning <- expand.grid(
  cp = c(0.001, 0.005, 0.01),
  maxdepth = c(3, 5, 8)
)

folds <- sort(unique(fold_id))
tuning$mean_cv_rmse <- NA_real_

for (i in seq_len(nrow(tuning))) {
  fold_rmse <- numeric(length(folds))

  for (k in seq_along(folds)) {
    is_validation <- fold_id == folds[k]

    tree <- rpart::rpart(
      tree_formula,
      data = train[!is_validation, ],
      method = "anova",
      control = rpart::rpart.control(
        cp = tuning$cp[i],
        maxdepth = tuning$maxdepth[i],
        xval = 0
      )
    )

    predicted <- predict(tree, newdata = train[is_validation, ])
    actual <- train$life_exp[is_validation]
    fold_rmse[k] <- sqrt(mean((actual - predicted)^2))
  }

  tuning$mean_cv_rmse[i] <- mean(fold_rmse)
}

# Show the settings with the lowest average validation error first
tuning <- tuning[order(tuning$mean_cv_rmse), ]

# Refit the winning tree on all 1,828 training rows
best <- tuning[1, ]

final_tree <- rpart::rpart(
  tree_formula,
  data = train,
  method = "anova",
  control = rpart::rpart.control(
    cp = best$cp,
    maxdepth = best$maxdepth,
    xval = 0
  )
)

# Predict life expectancy for the 581 held-out test rows
test_predictions <- as.numeric(predict(final_tree, newdata = test))

# Calculate test metrics with the team's shared evaluation helper
metrics_file <- tempfile(fileext = ".csv")
tree_result <- evaluate_model(
  actual = test$life_exp,
  predicted = test_predictions,
  model = "Decision_Tree",
  dataset_variant = "main",
  results_path = metrics_file
)
unlink(metrics_file)
print(tree_result)

# Keep one result per model and dataset when the script is rerun
results_path <- "output/tables/model_results.csv"
results <- read.csv(results_path)
previous_tree <- results$model == "Decision_Tree" &
                 results$dataset_variant == "main"
results <- rbind(results[!previous_tree, ], tree_result)
write.csv(results, results_path, row.names = FALSE)

# Save the tuning results and the fitted tree for later analysis
write.csv(tuning, "output/tables/decision_tree_cv.csv", row.names = FALSE)
dir.create("output/models", recursive = TRUE, showWarnings = FALSE)
saveRDS(final_tree, "output/models/decision_tree.rds")