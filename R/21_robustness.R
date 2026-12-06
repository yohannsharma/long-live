# Issue #29: Robustness checks on the prim, noedu and gap7 datasets
#
# The main dataset keeps 127 countries because the 30%-missing rule drops
# countries with patchy secondary-enrollment data. Three alternative datasets
# (R/02_clean_wdi.R) test whether that choice changes the conclusions:
#   - prim:  primary instead of secondary enrollment (155 countries)
#   - noedu: no education indicator at all (189 countries)
#   - gap7:  secondary enrollment, but gaps of up to 7 years are interpolated
#            instead of 3, so fewer countries are dropped (147, includes the US)
# To separate "more countries" from "no education indicator", we also refit
# on the main countries with education removed (main_no_edu).
#
# For each dataset we refit the three best models with the settings chosen on
# the main dataset (OLS extended, random forest, XGBoost; see R/20), using the
# dataset's own train/test split and country-grouped folds, and report:
#   - test RMSE / MAE / R2 on 2015-2019, and grouped CV RMSE on 2000-2014
#                                                 -> robustness_metrics.csv
#   - permutation importance on the test rows (10 shuffles, same concept
#     grouping as R/13) and each indicator's rank -> robustness_importance.csv
#   - the US residual in noedu and gap7, the datasets that include it
#                                                 -> robustness_usa.csv
# Test metrics for prim / noedu / gap7 are also added to model_results.csv.

source("R/06_evaluate.R")
library(ggplot2)

set.seed(475)
n_repeats <- 10

region_cols <- c(
  "region_europe_central_asia", "region_latin_america_caribbean",
  "region_middle_east_north_africa_afghanistan_pakistan",
  "region_north_america", "region_south_asia", "region_sub_saharan_africa"
)
income_cols <- c("income_lower_middle_income", "income_upper_middle_income",
                 "income_high_income")

datasets <- list(
  main        = list(file = "model_data.rds",       edu = "sec_enroll"),
  main_no_edu = list(file = "model_data.rds",       edu = NULL),
  prim        = list(file = "model_data_prim.rds",  edu = "prim_enroll"),
  noedu       = list(file = "model_data_noedu.rds", edu = NULL),
  gap7        = list(file = "model_data_gap7.rds",  edu = "sec_enroll")
)

# Winning settings from the main dataset
rf_best <- read.csv("output/tables/random_forest_cv.csv")[1, ]
xgb_best <- read.csv("output/tables/xgboost_cv.csv")[1, ]

make_predictors <- function(edu) {
  interaction <- if (is.null(edu)) NULL else paste0("log_gdp_x_", edu)
  c("log_gdp_pc", edu, "u5_mort", "log_pop", "year", interaction,
    region_cols, income_cols)
}

make_models <- function(predictors) {
  list(
    OLS_extended = function(tr) {
      fit <- lm(reformulate(predictors, response = "life_exp"), data = tr)
      beta <- coef(fit)
      beta[is.na(beta)] <- 0   # a dummy can be all 0 in a CV fold
      function(nd) {
        as.numeric(model.matrix(delete.response(terms(fit)), nd) %*% beta)
      }
    },
    Random_Forest = function(tr) {
      forest <- ranger::ranger(
        reformulate(predictors, response = "life_exp"),
        data = tr[, c("life_exp", predictors)],
        # mtry = 15 on main = every predictor; noedu has 13
        mtry = min(rf_best$mtry, length(predictors)),
        num.trees = rf_best$num.trees, seed = 475, num.threads = 1
      )
      function(nd) predict(forest, data = nd[, predictors])$predictions
    },
    XGBoost = function(tr) {
      booster <- xgboost::xgb.train(
        params = list(objective = "reg:squarederror", eta = xgb_best$eta,
                      max_depth = xgb_best$max_depth, seed = 475L,
                      nthread = 1L),
        data = xgboost::xgb.DMatrix(as.matrix(tr[, predictors]),
                                    label = tr$life_exp),
        nrounds = xgb_best$nrounds, verbose = 0
      )
      function(nd) as.numeric(predict(booster, as.matrix(nd[, predictors])))
    }
  )
}

rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))

metrics <- list()
importance <- list()
usa <- list()

for (dataset in names(datasets)) {
  md <- readRDS(file.path("data/processed", datasets[[dataset]]$file))
  edu <- datasets[[dataset]]$edu
  predictors <- make_predictors(edu)
  train <- md$train
  test <- md$test
  fold_id <- md$fold_id

  stopifnot(
    all(predictors %in% names(train)),
    !anyNA(train[, c("life_exp", predictors)]),
    !anyNA(test[, c("life_exp", predictors)]),
    length(fold_id) == nrow(train),
    all(tapply(fold_id, train$iso3c, function(x) length(unique(x))) == 1)
  )

  concepts <- list(
    "GDP per capita"    = "log_gdp_pc",
    "Education"         = edu,
    "Under-5 mortality" = "u5_mort",
    "Population"        = "log_pop",
    "Year"              = "year",
    "Region"            = region_cols,
    "Income group"      = income_cols
  )
  concepts <- concepts[lengths(concepts) > 0]

  # Shuffle a concept across the test rows; rebuild the interaction from
  # the shuffled GDP or education values
  shuffle <- function(df, cols) {
    idx <- sample(nrow(df))
    df[, cols] <- df[idx, cols, drop = FALSE]
    if (!is.null(edu)) {
      df[[paste0("log_gdp_x_", edu)]] <- df$log_gdp_pc * df[[edu]]
    }
    df
  }
  if (!is.null(edu)) {
    stopifnot(max(abs(train$log_gdp_pc * train[[edu]] -
                        train[[paste0("log_gdp_x_", edu)]])) < 1e-8)
  }

  cat(sprintf("\n%s: %d train / %d test rows, %d countries\n", dataset,
              nrow(train), nrow(test), length(unique(train$iso3c))))

  models <- make_models(predictors)
  for (model_name in names(models)) {
    # Grouped CV on the training years, with this dataset's own folds
    cv_rmse <- mean(sapply(sort(unique(fold_id)), function(k) {
      predict_fn <- models[[model_name]](train[fold_id != k, ])
      rmse(train$life_exp[fold_id == k], predict_fn(train[fold_id == k, ]))
    }))

    predict_fn <- models[[model_name]](train)
    predicted <- predict_fn(test)
    result <- evaluate_model(test$life_exp, predicted, model_name, dataset,
                             results_path = tempfile(fileext = ".csv"))

    metrics[[length(metrics) + 1]] <- data.frame(
      dataset = dataset,
      model = model_name,
      education = if (is.null(edu)) "none" else edu,
      countries = length(unique(train$iso3c)),
      n_train = nrow(train),
      n_test = nrow(test),
      cv_rmse = cv_rmse,
      test_rmse = result$RMSE,
      test_mae = result$MAE,
      test_r2 = result$R2
    )
    cat(sprintf("  %-14s CV %.3f  test RMSE %.3f  R2 %.3f\n", model_name,
                cv_rmse, result$RMSE, result$R2))

    rise <- sapply(names(concepts), function(concept) {
      replicate(n_repeats, rmse(test$life_exp,
                                predict_fn(shuffle(test, concepts[[concept]]))))
    }) - result$RMSE
    imp <- data.frame(
      dataset = dataset,
      model = model_name,
      indicator = names(concepts),
      rmse_increase = colMeans(rise),
      rmse_increase_sd = apply(rise, 2, sd),
      row.names = NULL
    )
    imp$rank <- rank(-imp$rmse_increase, ties.method = "first")
    importance[[length(importance) + 1]] <- imp

    if ("USA" %in% test$iso3c) {
      is_us <- test$iso3c == "USA"
      usa[[length(usa) + 1]] <- data.frame(
        dataset = dataset,
        model = model_name,
        us_test_years = sum(is_us),
        us_actual_mean = mean(test$life_exp[is_us]),
        us_predicted_mean = mean(predicted[is_us]),
        us_mean_residual = mean(test$life_exp[is_us] - predicted[is_us])
      )
    }
  }
}

metrics <- do.call(rbind, metrics)
importance <- do.call(rbind, importance)
usa <- do.call(rbind, usa)

# The main-dataset rows must reproduce the saved test results
saved <- read.csv("output/tables/model_results.csv")
saved_main <- saved[saved$dataset_variant == "main", ]
main_rows <- metrics[metrics$dataset == "main", ]
stopifnot(all(abs(main_rows$test_rmse -
                    saved_main$RMSE[match(main_rows$model,
                                          saved_main$model)]) < 1e-6))

cat("\nTest RMSE by dataset (years):\n")
print(reshape(metrics[, c("dataset", "model", "test_rmse")],
              idvar = "dataset", timevar = "model", direction = "wide"),
      row.names = FALSE, digits = 3)

cat("\nImportance ranks (1 = most important):\n")
print(reshape(importance[, c("dataset", "model", "indicator", "rank")],
              idvar = c("model", "indicator"), timevar = "dataset",
              direction = "wide"),
      row.names = FALSE)

cat("\nUnited States, 2015-2019 test years:\n")
print(usa, row.names = FALSE, digits = 3)

write.csv(metrics, "output/tables/robustness_metrics.csv", row.names = FALSE)
write.csv(importance, "output/tables/robustness_importance.csv",
          row.names = FALSE)
write.csv(usa, "output/tables/robustness_usa.csv", row.names = FALSE)

# Add the prim / noedu / gap7 rows to the shared results table
variant_rows <- metrics[metrics$dataset %in% c("prim", "noedu", "gap7"), ]
new_rows <- data.frame(
  model = variant_rows$model,
  dataset_variant = variant_rows$dataset,
  RMSE = variant_rows$test_rmse,
  MAE = variant_rows$test_mae,
  R2 = variant_rows$test_r2
)
replaced <- paste(saved$model, saved$dataset_variant) %in%
  paste(new_rows$model, new_rows$dataset_variant)
write.csv(rbind(saved[!replaced, ], new_rows[, names(saved)]),
          "output/tables/model_results.csv", row.names = FALSE)

# ---- Figure: test and CV RMSE by dataset ------------------------------------

text_main <- "#1f2933"
text_muted <- "#616e7c"
grid_col <- "#e4e7eb"
model_colours <- c(OLS_extended = "#7b8794", Random_Forest = "#2f6f9f",
                   XGBoost = "#d9822b")
model_labels <- c(OLS_extended = "OLS (extended)",
                  Random_Forest = "Random forest", XGBoost = "XGBoost")

dataset_labels <- with(
  metrics[!duplicated(metrics$dataset), ],
  setNames(sprintf("%s\n%d countries, %s", dataset, countries,
                   ifelse(education == "none", "no education", education)),
           dataset)
)

plot_data <- rbind(
  data.frame(metrics[, c("dataset", "model")], measure = "Test RMSE, 2015-19",
             value = metrics$test_rmse),
  data.frame(metrics[, c("dataset", "model")],
             measure = "CV RMSE, held-out countries", value = metrics$cv_rmse)
)
plot_data$dataset <- factor(dataset_labels[plot_data$dataset],
                            levels = rev(dataset_labels))
plot_data$measure <- factor(plot_data$measure,
                            levels = c("Test RMSE, 2015-19",
                                       "CV RMSE, held-out countries"))

fig <- ggplot(plot_data, aes(value, dataset, colour = model)) +
  geom_point(size = 2.6, position = position_dodge(width = 0.5)) +
  facet_wrap(~ measure, nrow = 1) +
  scale_colour_manual(values = model_colours, labels = model_labels) +
  labs(
    title = "Robustness: the same models on the alternative datasets",
    subtitle = paste0("Settings chosen on the main dataset; each dataset ",
                      "uses its own 2000-14 / 2015-19 split and folds."),
    x = "RMSE (years)", y = NULL,
    caption = paste0(
      "main_no_edu = the main dataset's 127 countries with secondary ",
      "enrollment removed.\nSource: World Bank WDI."
    )
  ) +
  theme_minimal(base_size = 11) +
  theme(
    text = element_text(colour = text_main),
    axis.text = element_text(colour = text_muted),
    panel.grid.minor = element_blank(),
    panel.grid.major.y = element_blank(),
    panel.grid.major.x = element_line(colour = grid_col, linewidth = 0.3),
    plot.title = element_text(face = "bold", size = 12),
    plot.title.position = "plot",
    plot.caption = element_text(colour = text_muted, size = 8, hjust = 0),
    plot.caption.position = "plot",
    strip.text = element_text(face = "bold", hjust = 0),
    legend.position = "top",
    legend.justification = "left",
    legend.title = element_blank()
  )

ggsave("output/figures/robustness_rmse.png", fig,
       width = 9, height = 5, dpi = 300, bg = "white")

cat("\nRobustness checks completed successfully!\n")
