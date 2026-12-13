# Issue #25: Model comparison

library(dplyr)
library(ggplot2)

# Load previously calculated model results
results <- read.csv("output/tables/model_results.csv")

# Select models evaluated on the main dataset
main_results <- results %>%
  filter(dataset_variant == "main") %>%
  select(model, RMSE, MAE, R2)

# Rank models by lowest test RMSE
comparison <- main_results %>%
  arrange(RMSE) %>%
  mutate(rank = row_number()) %>%
  select(rank, model, RMSE, MAE, R2)

# Check that each model appears exactly once
stopifnot(nrow(comparison) == 14, !anyDuplicated(comparison$model))

# Save comparison table
write.csv(comparison, "output/tables/model_comparison.csv", row.names = FALSE)

# Display rounded results
print(comparison %>% mutate(across(c(RMSE, MAE, R2), ~ round(.x, 4))))

# --------------------------------------------------
# Generate model comparison figure
# --------------------------------------------------

library(tidyr)

# Format model names for readability
plot_data <- comparison %>%
  mutate(
    model = gsub("_", " ", model),
    model = factor(model, levels = rev(model))
  )

# Reshape data for plotting
plot_data <- plot_data %>%
  pivot_longer(
    cols = c(RMSE, MAE, R2),
    names_to = "metric",
    values_to = "value"
  )

# Set metric order and display names
plot_data$metric <- factor(
  plot_data$metric,
  levels = c("RMSE", "MAE", "R2"),
  labels = c(
    "RMSE (Lower is better)",
    "MAE (Lower is better)",
    "R² (Higher is better)"
  )
)

# Create comparison figure
comparison_plot <- ggplot(
  plot_data,
  aes(x = value, y = model, fill = metric)
) +
  geom_col(width = 0.7) +
  geom_text(
    aes(label = sprintf("%.3f", value)),
    hjust = -0.15,
    size = 3.2
  ) +
  facet_wrap(
    ~ metric,
    scales = "free_x",
    nrow = 1
  ) +
  scale_fill_manual(
    values = c("#4472C4", "#ED7D31", "#548235")
  ) +
  scale_x_continuous(
    expand = expansion(mult = c(0, 0.25))
  ) +
  labs(
    title = "Model Performance Comparison",
    subtitle = "Test-set results (2015–2019), ranked by RMSE",
    x = NULL,
    y = NULL,
    caption = paste(
      "RMSE and MAE are measured in years.",
      "Lagged models use 580 test observations",
      "and all other models use 581."
    )
  ) +
  theme_minimal(base_size = 12) +
  theme(
    legend.position = "none",
    plot.title = element_text(face = "bold", size = 18),
    plot.subtitle = element_text(size = 12),
    strip.text = element_text(face = "bold"),
    panel.grid.major.y = element_blank(),
    panel.grid.minor = element_blank(),
    axis.text.y = element_text(size = 10),
    plot.caption = element_text(size = 9)
  )

# Save comparison figure
dir.create(
  "output/figures",
  recursive = TRUE,
  showWarnings = FALSE
)

ggsave(
  filename = "output/figures/model_comparison.png",
  plot = comparison_plot,
  width = 15,
  height = 8,
  dpi = 300
)

# --------------------------------------------------
# Residual analysis for tree and boosting models
# --------------------------------------------------

library(rpart)
library(ranger)
library(gbm)
library(xgboost)

# Load prepared test data
model_data <- readRDS("data/processed/model_data.rds")
feature_spec <- readRDS("data/processed/feature_spec.rds")

test <- model_data$test

predictors <- c(
  "log_gdp_pc", "sec_enroll", "u5_mort", "log_pop", "year",
  feature_spec$interaction, feature_spec$dummies
)

# Load previously trained models
tree <- readRDS("output/models/decision_tree.rds")
forest <- readRDS("output/models/random_forest.rds")
boost <- readRDS("output/models/gradient_boosting.rds")
xgb <- xgboost::xgb.load("output/models/xgboost.ubj")

# Generate test predictions
predictions <- list(
  Decision_Tree = as.numeric(
    predict(tree, newdata = test)
  ),

  Random_Forest = predict(
    forest, data = test
  )$predictions,

  Gradient_Boosting = as.numeric(
    predict(boost, newdata = test, n.trees = boost$n.trees)
  ),

  XGBoost = as.numeric(
    predict(xgb, as.matrix(test[, predictors]))
  )
)

# Verify predictions reproduce previously reported RMSE
for (model_name in names(predictions)) {

  predicted <- predictions[[model_name]]

  calculated_rmse <- sqrt(
    mean((test$life_exp - predicted)^2)
  )

  reported_rmse <- comparison$RMSE[
    comparison$model == model_name
  ]

  stopifnot(
    length(predicted) == nrow(test),
    length(reported_rmse) == 1,
    abs(calculated_rmse - reported_rmse) < 1e-5
  )
}

cat("All four models reproduced their reported RMSE.\n")

# Calculate residuals for each test observation
tree_residuals <- bind_rows(
  lapply(names(predictions), function(model_name) {

    data.frame(
      model = gsub("_", " ", model_name),
      iso3c = test$iso3c,
      income = as.character(test$income),
      region = as.character(test$region),
      actual = test$life_exp,
      predicted = predictions[[model_name]],
      residual = test$life_exp - predictions[[model_name]]
    )

  })
)

# --------------------------------------------------
# Summarize errors by income group and region
# --------------------------------------------------

summarise_errors <- function(data, group_column, group_type) {

  data %>%
    group_by(model, group = .data[[group_column]]) %>%
    summarise(
      n_rows = n(),
      n_countries = n_distinct(iso3c),
      RMSE = sqrt(mean(residual^2)),
      MAE = mean(abs(residual)),
      mean_residual = mean(residual),
      .groups = "drop"
    ) %>%
    mutate(group_type = .env$group_type, .after = model)
}

# Calculate overall, income and regional errors
tree_residuals$overall <- "All countries"

tree_groups <- bind_rows(
  summarise_errors(tree_residuals, "overall", "overall"),
  summarise_errors(tree_residuals, "income", "income"),
  summarise_errors(tree_residuals, "region", "region")
)

# Load existing residual analysis from issue #40
existing_groups <- read.csv(
  "output/tables/residuals_by_group.csv"
)

# Combine existing results with the four new models
all_groups <- bind_rows(existing_groups, tree_groups) %>%
  arrange(group_type, group, RMSE)

# Save combined residual analysis
write.csv(
  all_groups,
  "output/tables/model_comparison_residuals.csv",
  row.names = FALSE
)

# Display income group comparison
income_comparison <- all_groups %>%
  filter(group_type == "income") %>%
  select(model, group, RMSE) %>%
  mutate(RMSE = round(RMSE, 3)) %>%
  pivot_wider(
    names_from = group,
    values_from = RMSE
  )

print(as.data.frame(income_comparison), row.names = FALSE)

# --------------------------------------------------
# Display best-performing model by region
# --------------------------------------------------

regional_comparison <- all_groups %>%
  filter(group_type == "region") %>%
  group_by(group) %>%
  slice_min(RMSE, n = 1, with_ties = FALSE) %>%
  ungroup() %>%
  select(group, model, n_countries, RMSE, mean_residual) %>%
  mutate(
    RMSE = round(RMSE, 3),
    mean_residual = round(mean_residual, 3)
  )

cat("\nBest-performing model by region:\n")
print(as.data.frame(regional_comparison), row.names = FALSE)

# --------------------------------------------------
# Display overall prediction bias
# --------------------------------------------------

bias_comparison <- all_groups %>%
  filter(group_type == "overall") %>%
  select(model, mean_residual) %>%
  arrange(abs(mean_residual)) %>%
  mutate(mean_residual = round(mean_residual, 3))

cat("\nOverall prediction bias:\n")
print(as.data.frame(bias_comparison), row.names = FALSE)