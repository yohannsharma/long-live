# Issue #26: Which indicators matter most? Permutation importance
#
# For each model: shuffle one indicator across the 2015-2019 test rows (which
# breaks its link to life expectancy), predict again, and measure how much the
# test RMSE rises. A big rise means the model relies on that indicator.
# Repeated 30 times with different shuffles; we report the mean and SD.
#
# Indicators are shuffled as whole concepts, not single columns:
#   - GDP per capita and secondary enrollment: the GDP x education
#     interaction is rebuilt from the shuffled values, exactly as
#     R/04_features.R and R/05_split_scale.R build it.
#   - Region and income group: all of their dummy columns move together, so
#     every row still has exactly one region and one income group.
# The unscaled and standardized copies of each row are shuffled with the same
# permutation, so every model sees the same shuffled data.
#
# Caveat: GDP, enrollment and under-5 mortality are strongly correlated
# (0.76-0.84). Shuffling one while the others stay put creates combinations
# that never occur (rich country, very high child mortality), and when one is
# shuffled the model can partly lean on the others. Read the ranking as "how
# much this model relies on the indicator", not as a causal effect.
#
# SHAP values for the tree models (#26's other item) are in R/22_shap.R.

source("R/model_predictions.R")
library(ggplot2)

set.seed(475)
n_repeats <- 30

model_data <- readRDS("data/processed/model_data.rds")
spec <- readRDS("data/processed/feature_spec.rds")

test <- model_data$test
test_scaled <- model_data$test_scaled

# The four most accurate models fitted before the tree models (test RMSE
# 2.22-2.36). Tree-model importance: R/21 (permutation) and R/22 (SHAP).
model_ids <- c("OLS_extended", "Polynomial", "Lasso_extended", "Neural_Network")

# Parameters to rebuild the standardized interaction (R/05_split_scale.R)
ix_row <- grepl("^log_gdp_x_sec_enroll", model_data$scaler$column)
ix_mean <- model_data$scaler$mean[ix_row]
ix_sd <- model_data$scaler$sd[ix_row]
stopifnot(length(ix_mean) == 1)

rebuild_interaction <- function(df, df_scaled) {
  df$log_gdp_x_sec_enroll <- df$log_gdp_pc * df$sec_enroll
  df_scaled$log_gdp_x_sec_enroll <-
    (df_scaled$log_gdp_pc * df_scaled$sec_enroll - ix_mean) / ix_sd
  list(df = df, df_scaled = df_scaled)
}

# Sanity check: the rebuild reproduces the stored interaction columns
check <- rebuild_interaction(test, test_scaled)
stopifnot(
  max(abs(check$df$log_gdp_x_sec_enroll - test$log_gdp_x_sec_enroll)) < 1e-8,
  max(abs(check$df_scaled$log_gdp_x_sec_enroll -
            test_scaled$log_gdp_x_sec_enroll)) < 1e-8
)

indicator_groups <- list(
  "Under-5 mortality"    = "u5_mort",
  "GDP per capita"       = "log_gdp_pc",
  "Secondary enrollment" = "sec_enroll",
  "Population"           = "log_pop",
  "Year"                 = "year",
  "Region"               = c("region", grep("^region_", spec$dummies, value = TRUE)),
  "Income group"         = c("income", grep("^income_", spec$dummies, value = TRUE))
)

# Which indicators each model can use at all
uses_indicator <- function(id, indicator) {
  if (id %in% c("OLS_extended", "Lasso_extended")) return(TRUE)
  indicator %in% c("Under-5 mortality", "GDP per capita",
                   "Secondary enrollment", "Population")
}

rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))

baseline_pred <- predict_models(test, test_scaled, model_ids)
baseline_rmse <- sapply(baseline_pred, rmse, actual = test$life_exp)

reported <- read.csv("output/tables/model_results.csv")
for (id in model_ids) {
  expected <- reported$RMSE[reported$model == id & reported$dataset_variant == "main"]
  stopifnot(abs(baseline_rmse[[id]] - expected) < 1e-6)
}

cat("Baseline test RMSE:\n")
print(round(baseline_rmse, 3))

# --------------------------------------------------
# Shuffle each indicator n_repeats times
# --------------------------------------------------

results <- data.frame()

for (indicator in names(indicator_groups)) {

  cols <- indicator_groups[[indicator]]
  rebuild <- any(cols %in% c("log_gdp_pc", "sec_enroll"))
  active <- model_ids[sapply(model_ids, uses_indicator, indicator = indicator)]

  if (length(active) == 0) next

  increases <- replicate(n_repeats, {
    perm <- sample(nrow(test))
    df <- test
    df_scaled <- test_scaled
    for (col in cols) {
      df[[col]] <- test[[col]][perm]
      df_scaled[[col]] <- test_scaled[[col]][perm]
    }
    if (rebuild) {
      rebuilt <- rebuild_interaction(df, df_scaled)
      df <- rebuilt$df
      df_scaled <- rebuilt$df_scaled
    }
    preds <- predict_models(df, df_scaled, active)
    sapply(active, function(id) rmse(df$life_exp, preds[[id]]) - baseline_rmse[[id]])
  })

  increases <- matrix(increases, nrow = length(active),
                      dimnames = list(active, NULL))

  results <- rbind(results, data.frame(
    model = active,
    indicator = indicator,
    rmse_increase = rowMeans(increases),
    rmse_increase_sd = apply(increases, 1, sd),
    baseline_rmse = baseline_rmse[active]
  ))

  cat(sprintf("%-22s done\n", indicator))
}

results$model_label <- model_label(results$model)
results$rank <- ave(-results$rmse_increase, results$model,
                    FUN = function(x) rank(x, ties.method = "first"))
results <- results[order(match(results$model, model_ids), results$rank), ]
rownames(results) <- NULL

cat("\n=== PERMUTATION IMPORTANCE: rise in test RMSE (years) ===\n")
wide <- reshape(results[, c("indicator", "model_label", "rmse_increase")],
                idvar = "indicator", timevar = "model_label",
                direction = "wide")
names(wide) <- sub("rmse_increase\\.", "", names(wide))
print(wide, row.names = FALSE, digits = 3)

dir.create("output/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("output/figures", recursive = TRUE, showWarnings = FALSE)

write.csv(results, "output/tables/feature_importance_permutation.csv",
          row.names = FALSE)

# --------------------------------------------------
# Figure: one panel per model, indicators sorted by their importance in the
# best model. One hue throughout, since the panels already name the model.
# --------------------------------------------------

indicator_order <- results$indicator[results$model == "OLS_extended"]
indicator_order <- c(indicator_order,
                     setdiff(names(indicator_groups), indicator_order))

plot_data <- results
plot_data$indicator <- factor(plot_data$indicator, levels = rev(indicator_order))
plot_data$model_label <- factor(
  plot_data$model_label,
  levels = paste0(model_label(model_ids), "\n(test RMSE ",
                  sprintf("%.2f", baseline_rmse[model_ids]), ")")
)
plot_data$model_label <- factor(
  paste0(model_label(plot_data$model), "\n(test RMSE ",
         sprintf("%.2f", plot_data$baseline_rmse), ")"),
  levels = levels(plot_data$model_label)
)

# Indicators a model doesn't use get a "not used" label instead of an empty row
not_used <- expand.grid(model = model_ids, indicator = names(indicator_groups),
                        stringsAsFactors = FALSE)
not_used <- not_used[!paste(not_used$model, not_used$indicator) %in%
                       paste(results$model, results$indicator), ]
not_used$indicator <- factor(not_used$indicator, levels = levels(plot_data$indicator))
not_used$model_label <- factor(
  paste0(model_label(not_used$model), "\n(test RMSE ",
         sprintf("%.2f", baseline_rmse[not_used$model]), ")"),
  levels = levels(plot_data$model_label)
)

bar_col <- "#257de0"
text_main <- "#191919"
text_muted <- "#666666"
grid_col <- "#e6e6e6"

fig <- ggplot(plot_data, aes(x = rmse_increase, y = indicator)) +
  geom_col(fill = bar_col, width = 0.65) +
  geom_errorbar(aes(xmin = pmax(rmse_increase - rmse_increase_sd, 0),
                    xmax = rmse_increase + rmse_increase_sd),
                width = 0.25, colour = text_muted, linewidth = 0.4) +
  # Label sits past the whisker so the two don't collide
  geom_text(aes(x = rmse_increase + rmse_increase_sd,
                label = sprintf("%.1f", rmse_increase)),
            hjust = -0.35, size = 3, colour = text_main) +
  geom_text(data = not_used, aes(x = 0, y = indicator, label = "not used"),
            hjust = 0, size = 3, colour = text_muted, fontface = "italic") +
  facet_wrap(~ model_label, nrow = 1) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.25))) +
  labs(
    title = "Which indicators the models rely on: permutation importance",
    subtitle = paste0(
      "Rise in test RMSE (years) when one indicator is shuffled across the ",
      "2015-2019 test rows. Mean of 30 shuffles; whiskers = 1 SD."
    ),
    x = "Rise in test RMSE (years)", y = NULL,
    caption = paste0(
      "GDP, enrollment and child mortality are strongly correlated, so a ",
      "model can partly lean on the others when one is shuffled.\n",
      "Year looks unimportant here because shuffling only swaps 2015-2019 ",
      "values; its gain is lifting the whole test period above the training ",
      "years (see extended_feature_ablation.csv).\n",
      "Source: World Bank WDI; main dataset."
    )
  ) +
  theme_minimal(base_size = 11) +
  theme(
    text = element_text(colour = text_main),
    axis.text = element_text(colour = text_muted),
    panel.grid.major.y = element_blank(),
    panel.grid.minor = element_blank(),
    panel.grid.major.x = element_line(colour = grid_col, linewidth = 0.3),
    plot.title = element_text(face = "bold", size = 12),
    plot.title.position = "plot",
    plot.caption = element_text(colour = text_muted, size = 8, hjust = 0),
    plot.caption.position = "plot",
    strip.text = element_text(face = "bold", hjust = 0)
  )

ggsave("output/figures/feature_importance_permutation.png", fig,
       width = 10, height = 5.2, dpi = 300, bg = "white")

cat("\nFeature importance completed successfully!\n")
