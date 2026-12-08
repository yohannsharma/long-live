# Issue #26 (second half): SHAP values for the tree models
#
# Permutation importance (R/13) asks "how much worse does the model get when
# an indicator is scrambled?". SHAP asks a different question: for each
# country-year, how many years did each indicator push this prediction above
# or below the model's average prediction? The pushes add up exactly to the
# prediction:
#
#   prediction = average prediction + SHAP(GDP) + SHAP(mortality) + ...
#
# Averaging |SHAP| over the 2015-2019 test rows gives an importance in years
# that comes from a completely different method than shuffling, so the two
# can confirm each other (the proposal's "top 2 predictors supported by at
# least 2 interpretation methods").
#
# Models: random forest (best test RMSE) and XGBoost (best CV RMSE). Both use
# exact TreeSHAP: the treeshap package for the forest, XGBoost's built-in
# predcontrib for XGBoost. Run R/16 and R/18 first (they save the models).
#
# Indicators are reported as the same concepts as R/13: the region dummies are
# summed within each row before taking |SHAP| (likewise income group). The
# GDP x education interaction is its own feature in these models, so it gets
# its own row rather than being split between GDP and education.

library(ggplot2)
library(ranger)   # predict() method for the saved forest

model_data <- readRDS("data/processed/model_data.rds")
feature_spec <- readRDS("data/processed/feature_spec.rds")

train <- model_data$train
test <- model_data$test

# Same predictors, same order as R/16 and R/18
predictors <- c(
  "log_gdp_pc", "sec_enroll", "u5_mort", "log_pop", "year",
  feature_spec$interaction, feature_spec$dummies
)

forest <- readRDS("output/models/random_forest.rds")
xgb <- xgboost::xgb.load("output/models/xgboost.ubj")

x_train <- train[, predictors]
x_test <- test[, predictors]

rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))

pred_forest <- predict(forest, data = test)$predictions
pred_xgb <- as.numeric(predict(xgb, as.matrix(x_test)))

# The loaded models must be the ones in model_results.csv
reported <- read.csv("output/tables/model_results.csv")
reported <- reported[reported$dataset_variant == "main", ]
stopifnot(
  abs(rmse(test$life_exp, pred_forest) -
        reported$RMSE[reported$model == "Random_Forest"]) < 1e-6,
  abs(rmse(test$life_exp, pred_xgb) -
        reported$RMSE[reported$model == "XGBoost"]) < 1e-6
)

# --------------------------------------------------
# 1. SHAP values on the 581 test rows
# --------------------------------------------------

unified <- treeshap::ranger.unify(forest, x_train)
shap_forest <- treeshap::treeshap(unified, x_test, verbose = FALSE)$shaps
shap_forest <- as.matrix(shap_forest[, predictors])

# predcontrib returns one column per feature plus a final "BIAS" column
contrib <- predict(xgb, as.matrix(x_test), predcontrib = TRUE)
shap_xgb <- contrib[, predictors]
bias_xgb <- contrib[, ncol(contrib)]

# Exactness check: average prediction + SHAP values = each prediction
base_forest <- mean(predict(forest, data = train)$predictions)
stopifnot(
  max(abs(bias_xgb + rowSums(shap_xgb) - pred_xgb)) < 1e-3,
  # treeshap's baseline is the forest's mean prediction over x_train
  max(abs(base_forest + rowSums(shap_forest) - pred_forest)) < 1e-3
)

# --------------------------------------------------
# 2. Mean |SHAP| per indicator (concepts as in R/13)
# --------------------------------------------------

concepts <- list(
  "Under-5 mortality"    = "u5_mort",
  "GDP per capita"       = "log_gdp_pc",
  "Secondary enrollment" = "sec_enroll",
  "GDP x education"      = feature_spec$interaction,
  "Population"           = "log_pop",
  "Year"                 = "year",
  "Region"               = grep("^region_", feature_spec$dummies, value = TRUE),
  "Income group"         = grep("^income_", feature_spec$dummies, value = TRUE)
)
stopifnot(setequal(unlist(concepts), predictors))

concept_shap <- function(shap) {
  sapply(concepts, function(cols) rowSums(shap[, cols, drop = FALSE]))
}

summarise_shap <- function(shap, model) {
  per_row <- concept_shap(shap)
  data.frame(
    model = model,
    indicator = colnames(per_row),
    mean_abs_shap = colMeans(abs(per_row)),
    row.names = NULL
  )
}

shap_summary <- rbind(
  summarise_shap(shap_forest, "Random forest"),
  summarise_shap(shap_xgb, "XGBoost")
)
shap_summary$rank <- ave(-shap_summary$mean_abs_shap, shap_summary$model,
                         FUN = function(x) rank(x, ties.method = "first"))
shap_summary <- shap_summary[order(shap_summary$model, shap_summary$rank), ]

cat("=== Mean |SHAP| on the 2015-2019 test rows (years) ===\n")
print(shap_summary, row.names = FALSE, digits = 3)

# Side by side with permutation importance for the same two models
# (R/21's main-dataset rows, which use the same concepts, minus the
# interaction, which R/21 shuffles together with GDP and education)
perm <- read.csv("output/tables/robustness_importance.csv")
perm <- perm[perm$dataset == "main" &
               perm$model %in% c("Random_Forest", "XGBoost"), ]
cat("\nPermutation importance ranks for comparison (R/21, main dataset):\n")
print(perm[order(perm$model, perm$rank), c("model", "indicator", "rank")],
      row.names = FALSE)

# Do the trees under-predict the test years? (they can't extend the trend)
cat(sprintf(
  "\nMean test residual (actual - predicted): forest %.2f, XGBoost %.2f years\n",
  mean(test$life_exp - pred_forest), mean(test$life_exp - pred_xgb)
))

dir.create("output/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("output/figures", recursive = TRUE, showWarnings = FALSE)
write.csv(shap_summary, "output/tables/shap_importance.csv", row.names = FALSE)

# Per-row values for the forest, for anyone who wants to look at one country
shap_rows <- cbind(
  test[, c("country", "iso3c", "year", "life_exp")],
  predicted = pred_forest,
  round(concept_shap(shap_forest), 4)
)
write.csv(shap_rows, "output/tables/shap_values_random_forest.csv",
          row.names = FALSE)

# --------------------------------------------------
# 3. Figures
# --------------------------------------------------

bar_col <- "#257de0"
text_main <- "#191919"
text_muted <- "#666666"
grid_col <- "#e6e6e6"

base_theme <- theme_minimal(base_size = 11) +
  theme(
    text = element_text(colour = text_main),
    axis.text = element_text(colour = text_muted),
    panel.grid.minor = element_blank(),
    plot.title = element_text(face = "bold", size = 12),
    plot.title.position = "plot",
    plot.caption = element_text(colour = text_muted, size = 8, hjust = 0),
    plot.caption.position = "plot",
    strip.text = element_text(face = "bold", hjust = 0)
  )

# 3a. Bar chart: mean |SHAP| per indicator, one panel per model
order_forest <- shap_summary$indicator[shap_summary$model == "Random forest"]
plot_data <- shap_summary
plot_data$indicator <- factor(plot_data$indicator, levels = rev(order_forest))

fig_bar <- ggplot(plot_data, aes(x = mean_abs_shap, y = indicator)) +
  geom_col(fill = bar_col, width = 0.65) +
  geom_text(aes(label = sprintf("%.2f", mean_abs_shap)),
            hjust = -0.2, size = 3, colour = text_main) +
  facet_wrap(~ model, nrow = 1) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.2))) +
  labs(
    title = "Which indicators move the tree models' predictions: SHAP",
    subtitle = paste0(
      "Mean absolute SHAP value on the 2015-2019 test rows: how many years ",
      "each indicator moves a typical prediction."
    ),
    x = "Mean |SHAP| (years)", y = NULL,
    caption = paste0(
      "Region and income group: their dummy columns are summed within each ",
      "row first. GDP x education is its own feature in these models.\n",
      "Exact TreeSHAP (treeshap for the forest, XGBoost's built-in ",
      "contributions). Source: World Bank WDI; main dataset."
    )
  ) +
  base_theme +
  theme(panel.grid.major.y = element_blank(),
        panel.grid.major.x = element_line(colour = grid_col, linewidth = 0.3))

ggsave("output/figures/shap_importance.png", fig_bar,
       width = 9, height = 4.6, dpi = 300, bg = "white")

# 3b. Dependence plot: the forest's SHAP for under-5 mortality vs. its value.
# Shows the shape the forest learned for the top indicator.
dep <- data.frame(u5_mort = test$u5_mort,
                  shap = concept_shap(shap_forest)[, "Under-5 mortality"])

fig_dep <- ggplot(dep, aes(x = u5_mort, y = shap)) +
  geom_hline(yintercept = 0, colour = text_muted, linewidth = 0.4) +
  geom_point(shape = 21, size = 2.2, fill = bar_col, colour = "white",
             stroke = 0.4, alpha = 0.85) +
  scale_x_log10(breaks = c(2, 5, 10, 20, 50, 100)) +
  labs(
    title = "How under-5 mortality moves the random forest's prediction",
    subtitle = paste0(
      "Each dot is one test country-year (2015-2019).
Above 0 = under-5 ",
      "mortality pushes predicted life expectancy up; below 0 = down."
    ),
    x = "Under-5 mortality (deaths per 1,000 births, log scale)",
    y = "SHAP for under-5 mortality (years)",
    caption = "Source: World Bank WDI; main dataset."
  ) +
  base_theme +
  theme(panel.grid.major = element_line(colour = grid_col, linewidth = 0.3))

ggsave("output/figures/shap_dependence_u5_mort.png", fig_dep,
       width = 7, height = 4.6, dpi = 300, bg = "white")

cat("\nSHAP analysis completed successfully!\n")
