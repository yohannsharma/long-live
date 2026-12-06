# Issue #24: Hyperparameter tuning across models
#
# Every model script (R/07-R/11, R/15-R/18) tunes on the same 5
# country-grouped folds saved in model_data$fold_id (#12). This script:
#
#   1. Checks that the folds really are shared and country-grouped.
#   2. Collects the setting each script chose, the grid it searched, and
#      whether the choice sits on the edge of that grid
#      -> output/tables/tuning_summary.csv
#   3. Puts every model's CV error on one basis: the mean of the 5 per-fold
#      RMSEs. All scripts already report that, except ridge / lasso / elastic
#      net (R/09), whose cv.glmnet error pools all rows into one MSE. Those
#      three are refit here on each fold at their chosen alpha and lambda.
#   4. Checks why the tree models' test RMSE (1.46-1.76) is so much lower
#      than their CV RMSE (2.47-2.62), i.e. whether anything from 2015-2019
#      leaks into training -> output/tables/tuning_unseen_country_test.csv
#
# Run after R/07-R/11 and R/15-R/18 (it reads their CV tables).

source("R/06_evaluate.R")

model_data <- readRDS("data/processed/model_data.rds")
feature_spec <- readRDS("data/processed/feature_spec.rds")

train <- model_data$train
test <- model_data$test
fold_id <- model_data$fold_id

# ---- 1. The folds are shared and country-grouped ---------------------------

stopifnot(
  length(fold_id) == nrow(train),
  !anyNA(fold_id),
  length(unique(fold_id)) == 5,
  # every country sits in exactly one fold
  all(tapply(fold_id, train$iso3c, function(x) length(unique(x))) == 1),
  # and that fold matches the saved country -> fold table
  all(fold_id == model_data$folds$fold[match(train$iso3c,
                                             model_data$folds$iso3c)])
)
cat("Folds: 5 country-grouped folds,",
    paste(table(fold_id), collapse = " / "), "training rows\n")

# ---- 2 + 3. Chosen settings and comparable CV RMSE --------------------------

read_table <- function(name) read.csv(file.path("output/tables", name))

# TRUE when the chosen value is the smallest or largest value tried
on_edge <- function(value, grid) {
  length(unique(grid)) > 1 && (value == min(grid) || value == max(grid))
}

describe_edges <- function(chosen, grids) {
  edges <- names(chosen)[mapply(on_edge, chosen, grids[names(chosen)])]
  if (length(edges) == 0) "no" else paste(edges, collapse = ", ")
}

rows <- list()
add_row <- function(model, script, features, tuned, grid_size, chosen,
                    grids, cv_rmse, cv_rmse_basis = "mean of 5 fold RMSEs") {
  rows[[length(rows) + 1]] <<- data.frame(
    model = model,
    script = script,
    features = features,
    tuned = tuned,
    settings_tried = grid_size,
    chosen = if (length(chosen) == 0) "none (no hyperparameters)" else
      paste(names(chosen), unlist(chosen), sep = " = ", collapse = ", "),
    chosen_on_grid_edge = if (length(chosen) == 0) "n/a" else
      describe_edges(chosen, grids),
    cv_rmse = cv_rmse,
    cv_rmse_basis = cv_rmse_basis
  )
}

base4 <- "4 base"
ext15 <- "15 extended"

# OLS (R/07): nothing to tune
ols <- read_table("ols_cv_summary.csv")
add_row("OLS_4_predictors", "R/07", base4, "-", 1, list(), list(),
        ols$mean_RMSE)

# Polynomial (R/08): degree 1-3
poly <- read_table("polynomial_cv_summary.csv")
best <- poly[which.min(poly$mean_RMSE), ]
add_row("Polynomial", "R/08", base4, "degree", nrow(poly),
        list(degree = best$degree), list(degree = poly$degree),
        best$mean_RMSE)

# Ridge / lasso / elastic net (R/09): refit each fold at the chosen settings
reg <- read_table("regularized_cv_summary.csv")
lambda_grid <- exp(seq(log(1000), log(0.0001), length.out = 200))
base_predictors <- c("log_gdp_pc", "sec_enroll", "u5_mort", "log_pop")
x_scaled <- as.matrix(model_data$train_scaled[, base_predictors])
y <- model_data$train_scaled$life_exp

glmnet_fold_rmse <- function(alpha, lambda) {
  sapply(sort(unique(fold_id)), function(k) {
    held_out <- fold_id == k
    fit <- glmnet::glmnet(x_scaled[!held_out, ], y[!held_out],
                          alpha = alpha, lambda = lambda,
                          family = "gaussian", standardize = FALSE)
    predicted <- as.numeric(predict(fit, newx = x_scaled[held_out, ]))
    sqrt(mean((y[held_out] - predicted)^2))
  })
}

for (model_name in c("Ridge", "Lasso", "Elastic_Net")) {
  tried <- reg[reg$model == model_name, ]
  best <- tried[which.min(tried$cv_RMSE), ]
  fold_rmse <- glmnet_fold_rmse(best$alpha, best$best_lambda)
  chosen <- list(alpha = best$alpha, lambda = signif(best$best_lambda, 3))
  grids <- list(alpha = if (model_name == "Elastic_Net") c(0.25, 0.5, 0.75)
                        else best$alpha,
                lambda = signif(range(lambda_grid), 3))
  add_row(model_name, "R/09", base4,
          if (model_name == "Elastic_Net") "alpha, lambda" else "lambda",
          nrow(tried) * length(lambda_grid), chosen, grids, mean(fold_rmse),
          "mean of 5 fold RMSEs (recomputed here; R/09 reports pooled RMSE)")
}

# Neural network (R/10): hidden units x weight decay
nn <- read_table("nn_cv_summary.csv")
best <- nn[which.min(nn$mean_RMSE), ]
add_row("Neural_Network", "R/10", base4, "size, decay", nrow(nn),
        list(size = best$size, decay = best$decay),
        list(size = nn$size, decay = nn$decay), best$mean_RMSE)

# Extended OLS / lasso (R/11)
ext <- read_table("extended_baselines_comparison.csv")
for (model_name in c("OLS_extended", "Lasso_extended")) {
  row <- ext[ext$model == model_name, ]
  if (model_name == "OLS_extended") {
    add_row(model_name, "R/11", ext15, "-", 1, list(), list(), row$cv_RMSE)
  } else {
    # R/11 doesn't save the chosen lambda; repeat its cv.glmnet call
    x_ext <- as.matrix(model_data$train_scaled[, c(
      base_predictors, "year", feature_spec$interaction, feature_spec$dummies
    )])
    cv_lasso <- glmnet::cv.glmnet(
      x_ext, y, alpha = 1, lambda = lambda_grid, foldid = fold_id,
      family = "gaussian", type.measure = "mse", standardize = FALSE,
      grouped = FALSE, keep = TRUE
    )
    best_index <- which(cv_lasso$lambda == cv_lasso$lambda.min)
    oof <- cv_lasso$fit.preval[, best_index]
    fold_rmse <- tapply(seq_along(y), fold_id,
                        function(i) sqrt(mean((y[i] - oof[i])^2)))
    stopifnot(abs(mean(fold_rmse) - row$cv_RMSE) < 1e-6)
    add_row(model_name, "R/11", ext15, "lambda", length(lambda_grid),
            list(lambda = signif(cv_lasso$lambda.min, 3)),
            list(lambda = signif(range(lambda_grid), 3)), row$cv_RMSE)
  }
}

# Tree models (R/15-R/18): each CV table is sorted best first
tree_tables <- list(
  Decision_Tree     = list("R/15", "decision_tree_cv.csv"),
  Random_Forest     = list("R/16", "random_forest_cv.csv"),
  Gradient_Boosting = list("R/17", "gradient_boosting_cv.csv"),
  XGBoost           = list("R/18", "xgboost_cv.csv")
)
for (model_name in names(tree_tables)) {
  tried <- read_table(tree_tables[[model_name]][[2]])
  params <- setdiff(names(tried), "mean_cv_rmse")
  best <- tried[which.min(tried$mean_cv_rmse), ]
  add_row(model_name, tree_tables[[model_name]][[1]], ext15,
          paste(params, collapse = ", "), nrow(tried),
          as.list(best[params]), as.list(tried[params]), best$mean_cv_rmse)
}

summary_table <- do.call(rbind, rows)
results <- read_table("model_results.csv")
results <- results[results$dataset_variant == "main", ]
summary_table$test_rmse <- results$RMSE[match(summary_table$model,
                                              results$model)]
stopifnot(!anyNA(summary_table$test_rmse))

cat("\nTuning summary:\n")
print(summary_table[, c("model", "chosen", "chosen_on_grid_edge",
                        "cv_rmse", "test_rmse")],
      row.names = FALSE, digits = 3)

write.csv(summary_table, "output/tables/tuning_summary.csv", row.names = FALSE)

# ---- 3b. Edge check: one step past the edge of each grid -------------------
#
# Several choices sit on the edge of their grid, so a better setting might lie
# just outside it. Try one step further on the same folds, with each script's
# own fitting code, and see whether CV RMSE improves. The chosen setting is
# included in every grid and must reproduce the saved CV RMSE exactly. The
# saved models are not changed. (Random forest's mtry = 15 already uses every
# predictor, so only its tree count can grow.)

mean_fold_rmse <- function(fit_and_predict, data = train) {
  mean(sapply(sort(unique(fold_id)), function(k) {
    held_out <- fold_id == k
    predicted <- fit_and_predict(data[!held_out, ], data[held_out, ], k)
    sqrt(mean((data$life_exp[held_out] - predicted)^2))
  }))
}

predictors_ext <- c(
  base_predictors, "year", feature_spec$interaction, feature_spec$dummies
)
tree_formula <- reformulate(predictors_ext, response = "life_exp")

edge_grids <- list(
  Decision_Tree = list(
    grid = expand.grid(cp = c(0.001, 0.0005, 0.0001), maxdepth = c(8, 12, 20)),
    run = function(s) mean_fold_rmse(function(tr, va, k) {
      tree <- rpart::rpart(tree_formula, data = tr, method = "anova",
                           control = rpart::rpart.control(
                             cp = s$cp, maxdepth = s$maxdepth, xval = 0))
      predict(tree, newdata = va)
    })
  ),
  Neural_Network = list(
    grid = expand.grid(size = 2, decay = c(1, 3, 10)),
    run = function(s) mean_fold_rmse(function(tr, va, k) {
      x <- as.matrix(tr[, base_predictors])
      y_mean <- mean(tr$life_exp)
      y_sd <- sd(tr$life_exp)
      preds <- sapply(475 + 0:4, function(seed) {
        set.seed(seed)
        net <- nnet::nnet(x = x, y = (tr$life_exp - y_mean) / y_sd,
                          size = s$size, decay = s$decay, linout = TRUE,
                          maxit = 2000, trace = FALSE)
        as.numeric(predict(net, as.matrix(va[, base_predictors])))
      })
      rowMeans(matrix(preds, nrow = nrow(va))) * y_sd + y_mean
    }, data = model_data$train_scaled)
  ),
  Random_Forest = list(
    grid = expand.grid(mtry = 15, num.trees = c(500, 1000)),
    run = function(s) mean_fold_rmse(function(tr, va, k) {
      forest <- ranger::ranger(tree_formula, data = tr, mtry = s$mtry,
                               num.trees = s$num.trees, seed = 475,
                               num.threads = 1)
      predict(forest, data = va)$predictions
    })
  ),
  Gradient_Boosting = list(
    grid = expand.grid(shrinkage = c(0.03, 0.01), interaction.depth = c(3, 5),
                       n.trees = c(500, 1000)),
    run = function(s) mean_fold_rmse(function(tr, va, k) {
      set.seed(475 + k)
      boost <- gbm::gbm(tree_formula, data = tr, distribution = "gaussian",
                        shrinkage = s$shrinkage,
                        interaction.depth = s$interaction.depth,
                        n.trees = s$n.trees, n.cores = 1, verbose = FALSE)
      predict(boost, newdata = va, n.trees = s$n.trees)
    })
  ),
  XGBoost = list(
    grid = expand.grid(eta = c(0.1, 0.2), max_depth = c(4, 6),
                       nrounds = c(100, 50)),
    run = function(s) mean_fold_rmse(function(tr, va, k) {
      booster <- xgboost::xgb.train(
        params = list(objective = "reg:squarederror", eta = s$eta,
                      max_depth = s$max_depth, seed = 475L, nthread = 1L),
        data = xgboost::xgb.DMatrix(as.matrix(tr[, predictors_ext]),
                                    label = tr$life_exp),
        nrounds = s$nrounds, verbose = 0
      )
      as.numeric(predict(booster, as.matrix(va[, predictors_ext])))
    })
  )
)

edge_check <- do.call(rbind, lapply(names(edge_grids), function(model_name) {
  grid <- edge_grids[[model_name]]$grid
  grid$cv_rmse <- sapply(seq_len(nrow(grid)), function(i) {
    edge_grids[[model_name]]$run(grid[i, , drop = FALSE])
  })
  current <- summary_table$cv_rmse[summary_table$model == model_name]
  # Row 1 of every grid is the setting the model script chose
  stopifnot(abs(grid$cv_rmse[1] - current) < 1e-6)
  best <- grid[which.min(grid$cv_rmse), ]
  params <- setdiff(names(grid), "cv_rmse")
  cat(sprintf("Edge check %-17s current %.3f  best %.3f\n",
              model_name, current, best$cv_rmse))
  data.frame(
    model = model_name,
    current = summary_table$chosen[summary_table$model == model_name],
    current_cv_rmse = current,
    settings_tried = nrow(grid),
    best_in_wider_grid = paste(params, unlist(best[params]), sep = " = ",
                               collapse = ", "),
    best_cv_rmse = best$cv_rmse,
    cv_rmse_change = best$cv_rmse - current
  )
}))

cat("\nEdge check (one step past each grid edge):\n")
print(edge_check[, c("model", "best_in_wider_grid", "current_cv_rmse",
                     "best_cv_rmse", "cv_rmse_change")],
      row.names = FALSE, digits = 3)
write.csv(edge_check, "output/tables/tuning_edge_check.csv", row.names = FALSE)

# ---- 4. Leak check: the CV-vs-test gap for the tree models -----------------
#
# (a) Structural checks: training and test years don't overlap, the outcome
#     is never a predictor, and the only time-shifted columns are 1-year lags
#     of predictors (no lagged or future life expectancy).
# predictors_ext (the 15 extended predictors) is defined in section 3b
stopifnot(
  max(train$year) == 2014, min(test$year) == 2015,
  !"life_exp" %in% predictors_ext,
  !any(grepl("life_exp", c(predictors_ext, feature_spec$lags)))
)

# (b) The CV folds hold out whole countries, while the test set holds out
#     later years of countries the model has already seen. A flexible model
#     can learn each country's level from its 2000-2014 rows, which helps on
#     the test set but not in CV. To measure that, score the 2015-2019 rows
#     the CV way: for each fold, train on 2000-2014 rows of the other
#     countries only and predict the held-out countries' 2015-2019 rows.
#     If the gap is country familiarity, test RMSE on unseen countries should
#     rise back to about the CV level. If something from 2015-2019 leaked
#     into training, it would stay low.

rf_best <- read_table("random_forest_cv.csv")[1, ]
xgb_best <- read_table("xgboost_cv.csv")[1, ]

fit_predict <- list(
  OLS_extended = function(tr, te) {
    fit <- lm(reformulate(predictors_ext, response = "life_exp"), data = tr)
    beta <- coef(fit)
    beta[is.na(beta)] <- 0   # North America dummy is all 0 without Canada
    as.numeric(model.matrix(delete.response(terms(fit)), te) %*% beta)
  },
  Random_Forest = function(tr, te) {
    forest <- ranger::ranger(
      reformulate(predictors_ext, response = "life_exp"),
      data = tr[, c("life_exp", predictors_ext)],
      mtry = rf_best$mtry, num.trees = rf_best$num.trees,
      seed = 475, num.threads = 1
    )
    predict(forest, data = te[, predictors_ext])$predictions
  },
  XGBoost = function(tr, te) {
    booster <- xgboost::xgb.train(
      params = list(objective = "reg:squarederror", eta = xgb_best$eta,
                    max_depth = xgb_best$max_depth, seed = 475L,
                    nthread = 1L),
      data = xgboost::xgb.DMatrix(as.matrix(tr[, predictors_ext]),
                                  label = tr$life_exp),
      nrounds = xgb_best$nrounds, verbose = 0
    )
    as.numeric(predict(booster, as.matrix(te[, predictors_ext])))
  }
)

test_fold <- model_data$folds$fold[match(test$iso3c, model_data$folds$iso3c)]
stopifnot(!anyNA(test_fold))

unseen <- do.call(rbind, lapply(names(fit_predict), function(model_name) {
  seen_pred <- fit_predict[[model_name]](train, test)
  unseen_pred <- rep(NA_real_, nrow(test))
  for (k in sort(unique(fold_id))) {
    unseen_pred[test_fold == k] <-
      fit_predict[[model_name]](train[fold_id != k, ], test[test_fold == k, ])
  }
  data.frame(
    model = model_name,
    cv_rmse = summary_table$cv_rmse[summary_table$model == model_name],
    test_rmse_seen_countries = sqrt(mean((test$life_exp - seen_pred)^2)),
    test_rmse_unseen_countries = sqrt(mean((test$life_exp - unseen_pred)^2))
  )
}))

# The seen-country column must reproduce the saved test results
stopifnot(all(abs(unseen$test_rmse_seen_countries -
                    results$RMSE[match(unseen$model, results$model)]) < 1e-6))

cat("\nLeak check: test RMSE for countries seen vs. unseen in training\n")
print(unseen, row.names = FALSE, digits = 3)

write.csv(unseen, "output/tables/tuning_unseen_country_test.csv",
          row.names = FALSE)

cat("\nTuning summary completed successfully!\n")
