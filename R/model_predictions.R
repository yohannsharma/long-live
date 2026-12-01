# Shared helper: load the saved models and predict any rows.
#
# Used by R/13_feature_importance.R and R/14_case_studies.R. Each model script
# (R/07-R/11) saves its fitted model to output/models/ (not in Git), so run
# those first.
#
# predict_models(df, df_scaled, ids) returns a named list of prediction
# vectors in years, one per model id. `df` is the unscaled version of the rows
# (lm models) and `df_scaled` the standardized version (glmnet, neural net),
# with rows in the same order.

library(glmnet)
library(nnet)

base_predictors <- c("log_gdp_pc", "sec_enroll", "u5_mort", "log_pop")

.feature_spec <- readRDS("data/processed/feature_spec.rds")

# Same columns, same order as R/11_extended_baselines.R
extended_predictors <- c(base_predictors, "year", .feature_spec$interaction,
                         .feature_spec$dummies)

model_registry <- list(
  OLS_4_predictors = list(label = "OLS", file = "ols_4_predictors.rds",
                          type = "lm"),
  Polynomial       = list(label = "Polynomial", file = "polynomial_model.rds",
                          type = "lm"),
  Lasso            = list(label = "Lasso", file = "lasso_model.rds",
                          type = "glmnet", cols = base_predictors),
  Neural_Network   = list(label = "Neural network",
                          file = "neural_network_model.rds", type = "nnet"),
  OLS_extended     = list(label = "OLS extended", file = "ols_extended.rds",
                          type = "lm"),
  Lasso_extended   = list(label = "Lasso extended",
                          file = "lasso_extended_model.rds", type = "glmnet",
                          cols = extended_predictors)
)

.model_cache <- new.env()

load_model <- function(id) {
  if (is.null(.model_cache[[id]])) {
    path <- file.path("output/models", model_registry[[id]]$file)
    if (!file.exists(path)) {
      stop("Missing ", path, ". Run the model scripts (R/07-R/11) first.")
    }
    .model_cache[[id]] <- readRDS(path)
  }
  .model_cache[[id]]
}

predict_one <- function(id, df, df_scaled) {
  spec <- model_registry[[id]]
  m <- load_model(id)

  switch(spec$type,
    lm = as.numeric(predict(m, newdata = df)),
    glmnet = as.numeric(predict(
      m, newx = as.matrix(df_scaled[, spec$cols, drop = FALSE])
    )),
    nnet = {
      x <- as.matrix(df_scaled[, base_predictors, drop = FALSE])
      preds <- sapply(m$nets, function(n) as.numeric(predict(n, x)))
      preds <- matrix(preds, nrow = nrow(x))
      rowMeans(preds) * m$y_sd + m$y_mean
    }
  )
}

predict_models <- function(df, df_scaled, ids = names(model_registry)) {
  stopifnot(nrow(df) == nrow(df_scaled))
  setNames(lapply(ids, predict_one, df = df, df_scaled = df_scaled), ids)
}

model_label <- function(id) {
  vapply(id, function(i) model_registry[[i]]$label, character(1))
}
