# Issue #40: Residuals by model, income group and region
#
# Where is each model accurate and where does it fail? This script reloads the
# fitted models saved by R/07-R/11, predicts the 2015-2019 test set, and breaks
# the errors down by income group, region and country.
#
# Residual = actual - predicted. Positive means the model UNDER-predicted
# life expectancy; negative means it over-predicted.
#
# Run R/07-R/11 first (they save the models to output/models/, which is not in
# Git). Tree and boosting models (#19-#22) can be added to `model_specs` below
# once their scripts save a model.

library(ggplot2)
library(patchwork)
library(glmnet)
library(nnet)

model_data <- readRDS("data/processed/model_data.rds")

predictors <- c("log_gdp_pc", "sec_enroll", "u5_mort", "log_pop")
required_cols <- c("life_exp", predictors)

valid_rows <- function(df) {
  values <- as.matrix(df[, required_cols, drop = FALSE])
  rowSums(!is.finite(values)) == 0
}

keep <- valid_rows(model_data$test) & valid_rows(model_data$test_scaled)
test <- model_data$test[keep, , drop = FALSE]
test_scaled <- model_data$test_scaled[keep, , drop = FALSE]

x_test_scaled <- as.matrix(test_scaled[, predictors, drop = FALSE])

# Extended feature set from R/11_extended_baselines.R (#39), in the same
# column order the Lasso was fitted with. The lag versions are left out: they
# gained nothing and drop one test row, which would break the like-for-like
# comparison across models.
feature_spec <- readRDS("data/processed/feature_spec.rds")
extended_predictors <- c(predictors, "year", feature_spec$interaction,
                         feature_spec$dummies)
x_test_ext_scaled <- as.matrix(test_scaled[, extended_predictors, drop = FALSE])
stopifnot(all(is.finite(x_test_ext_scaled)))

# --------------------------------------------------
# 1. Model registry: file, display name, how to predict
# --------------------------------------------------

predict_nn <- function(fit) {
  preds <- sapply(fit$nets, function(n) as.numeric(predict(n, x_test_scaled)))
  preds <- matrix(preds, nrow = nrow(x_test_scaled))
  rowMeans(preds) * fit$y_sd + fit$y_mean
}

model_specs <- list(
  list(id = "OLS_4_predictors", label = "OLS",
       file = "ols_4_predictors.rds",
       predict = function(m) as.numeric(predict(m, newdata = test))),
  list(id = "Polynomial", label = "Polynomial",
       file = "polynomial_model.rds",
       predict = function(m) as.numeric(predict(m, newdata = test))),
  list(id = "Ridge", label = "Ridge",
       file = "ridge_model.rds",
       predict = function(m) as.numeric(predict(m, newx = x_test_scaled))),
  list(id = "Lasso", label = "Lasso",
       file = "lasso_model.rds",
       predict = function(m) as.numeric(predict(m, newx = x_test_scaled))),
  list(id = "Elastic_Net", label = "Elastic net",
       file = "elastic_net_model.rds",
       predict = function(m) as.numeric(predict(m, newx = x_test_scaled))),
  list(id = "Neural_Network", label = "Neural network",
       file = "neural_network_model.rds",
       predict = predict_nn),
  list(id = "OLS_extended", label = "OLS extended",
       file = "ols_extended.rds",
       predict = function(m) as.numeric(predict(m, newdata = test))),
  list(id = "Lasso_extended", label = "Lasso extended",
       file = "lasso_extended_model.rds",
       predict = function(m) as.numeric(predict(m, newx = x_test_ext_scaled)))
)

# --------------------------------------------------
# 2. Predict the test set with every model
# --------------------------------------------------

reported <- read.csv("output/tables/model_results.csv")

residuals <- do.call(rbind, lapply(model_specs, function(spec) {

  path <- file.path("output/models", spec$file)
  if (!file.exists(path)) {
    stop("Missing ", path, ". Run the model scripts (R/07-R/11) first.")
  }

  predicted <- spec$predict(readRDS(path))

  # Sanity check: must reproduce the RMSE the model script reported
  rmse <- sqrt(mean((test$life_exp - predicted)^2))
  expected <- reported$RMSE[reported$model == spec$id &
                              reported$dataset_variant == "main"]
  if (length(expected) == 1 && abs(rmse - expected) > 1e-6) {
    stop(spec$id, ": RMSE ", rmse, " does not match model_results.csv (",
         expected, "). Re-run its model script.")
  }

  data.frame(
    model = spec$label,
    country = test$country,
    iso3c = test$iso3c,
    year = test$year,
    region = as.character(test$region),
    income = as.character(test$income),
    u5_mort = test$u5_mort,
    log_gdp_pc = test$log_gdp_pc,
    actual = test$life_exp,
    predicted = predicted,
    residual = test$life_exp - predicted
  )
}))

model_levels <- sapply(model_specs, `[[`, "label")
residuals$model <- factor(residuals$model, levels = model_levels)

cat("Test rows per model:", nrow(test), "\n")

# --------------------------------------------------
# 3. Error by income group and region
# --------------------------------------------------

summarise_errors <- function(df, group_type, group_col) {
  groups <- split(df, list(df$model, df[[group_col]]), drop = TRUE)
  do.call(rbind, lapply(groups, function(g) {
    data.frame(
      model = as.character(g$model[1]),
      group_type = group_type,
      group = g[[group_col]][1],
      n_rows = nrow(g),
      n_countries = length(unique(g$iso3c)),
      RMSE = sqrt(mean(g$residual^2)),
      MAE = mean(abs(g$residual)),
      mean_residual = mean(g$residual)
    )
  }))
}

residuals$all <- "All countries"

by_group <- rbind(
  summarise_errors(residuals, "overall", "all"),
  summarise_errors(residuals, "income", "income"),
  summarise_errors(residuals, "region", "region")
)
residuals$all <- NULL

by_group$model <- factor(by_group$model, levels = model_levels)
by_group <- by_group[order(by_group$group_type, by_group$group,
                           by_group$model), ]
by_group$model <- as.character(by_group$model)
rownames(by_group) <- NULL

cat("\n=== RMSE BY INCOME GROUP ===\n")
print(by_group[by_group$group_type == "income",
               c("model", "group", "n_countries", "RMSE", "mean_residual")],
      row.names = FALSE, digits = 3)

cat("\n=== RMSE BY REGION ===\n")
print(by_group[by_group$group_type == "region",
               c("model", "group", "n_countries", "RMSE", "mean_residual")],
      row.names = FALSE, digits = 3)

# --------------------------------------------------
# 4. Countries with the largest errors (feeds #28)
# --------------------------------------------------

by_country <- do.call(rbind, lapply(
  split(residuals, list(residuals$model, residuals$iso3c), drop = TRUE),
  function(g) data.frame(
    model = as.character(g$model[1]),
    country = g$country[1],
    iso3c = g$iso3c[1],
    region = g$region[1],
    income = g$income[1],
    n_years = nrow(g),
    RMSE = sqrt(mean(g$residual^2)),
    mean_residual = mean(g$residual)
  )
))

worst <- do.call(rbind, lapply(split(by_country, by_country$model), function(d) {
  d <- d[order(-d$RMSE), ]
  d$rank <- seq_len(nrow(d))
  head(d, 10)
}))
worst$model <- factor(worst$model, levels = model_levels)
worst <- worst[order(worst$model, worst$rank), ]
worst$model <- as.character(worst$model)
rownames(worst) <- NULL

cat("\n=== 10 LARGEST COUNTRY ERRORS (Polynomial) ===\n")
print(worst[worst$model == "Polynomial",
            c("rank", "country", "income", "RMSE", "mean_residual")],
      row.names = FALSE, digits = 3)

# --------------------------------------------------
# 5. Save tables
# --------------------------------------------------

dir.create("output/tables", recursive = TRUE, showWarnings = FALSE)
dir.create("output/figures", recursive = TRUE, showWarnings = FALSE)

write.csv(residuals, "output/tables/residuals_test.csv", row.names = FALSE)
write.csv(by_group, "output/tables/residuals_by_group.csv", row.names = FALSE)
write.csv(worst, "output/tables/residuals_worst_countries.csv",
          row.names = FALSE)

# --------------------------------------------------
# 6. Figures
# --------------------------------------------------
# Three representative models: the straight-line baseline, the curve
# (polynomial) and the straight line with more features (OLS extended). The
# neural network tracks the polynomial closely, and ridge, lasso and elastic
# net are within 0.02 years of OLS, so they are in the tables but left off the
# figures. These three colors are the first three slots of a
# colorblind-checked categorical palette.

fig_models <- c("OLS", "Polynomial", "OLS extended")
fig_colors <- c("OLS" = "#257de0", "Polynomial" = "#f47230",
                "OLS extended" = "#00b894")

text_main <- "#191919"
text_muted <- "#666666"
grid_col <- "#e6e6e6"

theme_resid <- theme_minimal(base_size = 11) +
  theme(
    text = element_text(colour = text_main),
    axis.text = element_text(colour = text_muted),
    panel.grid.minor = element_blank(),
    panel.grid.major = element_line(colour = grid_col, linewidth = 0.3),
    plot.title = element_text(face = "bold", size = 12),
    plot.title.position = "plot",
    plot.caption.position = "plot",
    plot.caption = element_text(colour = text_muted, size = 8, hjust = 0),
    legend.position = "top",
    legend.title = element_blank(),
    strip.text = element_text(face = "bold", hjust = 0)
  )

# 6a. RMSE by income group and by region (dot plot, one row per group)

plot_groups <- function(group_type, title, order_levels = NULL) {

  d <- by_group[by_group$group_type == group_type &
                  by_group$model %in% fig_models, ]
  d$model <- factor(d$model, levels = fig_models)
  d$label <- paste0(d$group, "  (", d$n_countries, ")")

  if (is.null(order_levels)) {
    # Order groups by the polynomial model's RMSE, worst at the top
    poly <- d[d$model == "Polynomial", ]
    lab_levels <- poly$label[order(poly$RMSE)]
  } else {
    lab_levels <- unique(d$label[order(match(d$group, order_levels))])
    lab_levels <- rev(lab_levels)
  }
  d$label <- factor(d$label, levels = lab_levels)

  ggplot(d, aes(x = RMSE, y = label, fill = model)) +
    geom_line(aes(group = label), colour = grid_col, linewidth = 1.2) +
    # White ring keeps overlapping dots distinguishable
    geom_point(shape = 21, size = 3.4, colour = "white", stroke = 0.8) +
    scale_fill_manual(values = fig_colors) +
    scale_x_continuous(limits = c(0, NA),
                       expand = expansion(mult = c(0, 0.05))) +
    labs(title = title, x = "Test RMSE (years)", y = NULL) +
    theme_resid
}

income_order <- c("Low income", "Lower middle income",
                  "Upper middle income", "High income")

p_income <- plot_groups("income", "By income group", income_order)
p_region <- plot_groups("region", "By region (worst at top)")

fig_groups <- (p_income / p_region) +
  plot_layout(heights = c(4, 7), guides = "collect") +
  plot_annotation(
    title = "Where the models miss: test error by group, 2015-2019",
    caption = paste0(
      "Number of countries in brackets. North America is Canada only.\n",
      "Neural network, ridge, lasso, elastic net and Lasso extended are in ",
      "output/tables/residuals_by_group.csv.\n",
      "Source: World Bank WDI; main dataset."
    ),
    theme = theme_resid
  ) &
  theme(legend.position = "top")

ggsave("output/figures/residuals_rmse_by_group.png", fig_groups,
       width = 8, height = 7, dpi = 300, bg = "white")

# 6b. Residuals against under-5 mortality and log GDP, one panel per model

d <- residuals[residuals$model %in% fig_models, ]
d$model <- factor(d$model, levels = fig_models)

plot_vs <- function(xvar, xlab, x_scale) {
  ggplot(d, aes(x = .data[[xvar]], y = residual)) +
    geom_hline(yintercept = 0, colour = text_muted, linewidth = 0.4) +
    geom_point(colour = "#9c9c9c", alpha = 0.45, size = 1.2) +
    geom_smooth(aes(colour = model), method = "loess", formula = y ~ x,
                se = FALSE, linewidth = 1) +
    scale_colour_manual(values = fig_colors, guide = "none") +
    x_scale +
    facet_wrap(~ model, nrow = 1) +
    labs(x = xlab, y = "Residual (years)\nactual - predicted") +
    theme_resid
}

p_u5 <- plot_vs(
  "u5_mort", "Under-5 mortality per 1,000 live births (log scale)",
  scale_x_continuous(transform = "log10", breaks = c(3, 10, 30, 100))
)
p_gdp <- plot_vs(
  "log_gdp_pc", "GDP per capita (log scale, constant 2015 US$)",
  scale_x_continuous(breaks = log(c(500, 2000, 10000, 50000)),
                     labels = c("$500", "$2K", "$10K", "$50K"))
)

fig_vs <- (p_u5 / p_gdp) +
  plot_annotation(
    title = "Residuals against the two strongest predictors, 2015-2019 test set",
    subtitle = paste(
      "Above zero = model predicted too low. A flat line on zero means the",
      "model fits that range; a curve means it misses there."
    ),
    caption = "Grey points: country-years. Coloured line: loess smoother. Source: World Bank WDI; main dataset.",
    theme = theme_resid
  )

ggsave("output/figures/residuals_vs_predictors.png", fig_vs,
       width = 9, height = 6.5, dpi = 300, bg = "white")

cat("\nSaved tables to output/tables/ and figures to output/figures/.\n")
cat("Residual analysis completed successfully!\n")
