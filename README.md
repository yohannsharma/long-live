# Predicting Life Expectancy Using World Development Indicators

CPTS 475 final project — Team Long Live Humanity.

**Status (2026-12-05):** The decision tree, random forest, gradient boosting, and XGBoost models (#19–22) are implemented and evaluated. See [Project-Progress.md](Project-Progress.md) for the team’s overall progress.

**Final report:** [Google Doc](https://docs.google.com/document/d/1E-rllyWyE79FAtXLJX0wetlZHyJvg0EPXHFNeldMI3Y/edit) ([#30](https://github.com/yohannsharma/long-live/issues/30)). Sections waiting on an open issue are marked **TO DO** with the issue number and owner; replace the marker with your results.

## Setup

Open `Long-Live-Humanity.Rproj` in RStudio (this sets the working directory to the project root), then install packages once:

```r
install.packages(c("WDI", "dplyr", "tidyr", "zoo", "readr", "ggplot2", "scales", "patchwork", "glmnet", "rpart", "ranger", "gbm", "xgboost", "treeshap"))
```

The EDA scripts need ggplot2 ≥ 3.4.0 and scales ≥ 1.2.0 (check with `packageVersion("ggplot2")` and `packageVersion("scales")`).

## Pipeline

Run the scripts in order from the project root:

| Script | Does | Writes |
|---|---|---|
| `R/01_download_wdi.R` | Downloads life expectancy + 5 predictors (incl. primary enrollment as a fallback) for all countries, 2000–2019, with region/income metadata. Skips if the raw file exists (set `FORCE_DOWNLOAD <- TRUE` to refresh). | `data/raw/wdi_raw.csv` |
| `R/02_clean_wdi.R` | Removes aggregates, reports missingness, nulls implausible values, drops rows missing the outcome, flags statistical outliers for review, drops countries with >30% of any feature missing, interpolates gaps of ≤3 years, keeps complete cases, adds `log_gdp_pc` / `log_pop`. Builds the main dataset plus the robustness and US case-study variants (below). | `data/processed/wdi_clean*.{csv,rds}`, `output/tables/*.csv` |
| `R/03_eda_histograms.R` | Histograms of each variable in the main dataset (log-scale versions for GDP per capita and population), with the median marked, plus a combined panel. Prints skewness. | `output/figures/hist_*.png` |
| `R/03_eda_correlation.R` | Pearson correlation matrix of life expectancy and the numeric predictors (log GDP and population), plus the Spearman matrix. | `output/figures/correlation_matrix.png`, `output/tables/correlation_matrix{,_spearman}.csv` |
| `R/03_eda_scatter.R` | Each predictor against life expectancy, coloured by income group, with a loess smoother; one combined panel and one file per predictor. | `output/figures/scatter_*.png` |
| `R/03_eda_missingness_heatmap.R` | Each predictor with heatmap missing data percentage by year.  | `output/figures/heatmap_missing.png` |
| `R/03_eda_wdi_summary.R` | table of summary statistics for clean wdi.  | `output/tables/wdi_summary.csv` |
| `R/03_eda_trends.R` | Mean life expectancy per year by income group and by region, for the same 127 countries every year (life expectancy taken from the raw file; see the script header). | `output/figures/life_exp_trend*.png`, `output/tables/life_exp_trends.csv` |
| `R/04_features.R` | Adds model features to each variant: `year` as numeric, `region` / `income` as factors with fixed levels, and matching dummy columns (`region_*`, `income_*`). Reference levels: East Asia & Pacific, Low income. Adds the GDP × education interaction `log_gdp_x_sec_enroll` (`log_gdp_x_prim_enroll` in `prim`) and optional 1-year lags (`*_lag1`, same country, exactly the previous year; NA in a country's first year). Saves `feature_spec.rds` listing columns by role. | `data/processed/wdi_features*.{csv,rds}`, `data/processed/feature_spec.rds` |
| `R/05_split_scale.R` | Splits by year (train 2000–2014, test 2015–2019), assigns 5 cross-validation folds grouped by country (training countries only), and standardizes numeric features with means/SDs from the **training rows only**, applied unchanged to the test rows. Keeps unscaled copies for tree models. In the scaled data the interaction is rebuilt from the standardized GDP and education columns. The US case-study rows are scaled with the main training parameters. | `data/processed/model_data*.rds`, `output/tables/scaling_params.csv` |
| `R/06_evaluate.R` | Shared evaluation helper for calculating test RMSE, MAE, and R² and appending model results to a comparison CSV. | `output/tables/model_results.csv` (when called by a model script) |
| `R/07_linear_regression.R` | Fits a four-predictor OLS baseline using the existing training split and five country-grouped CV folds. | `output/tables/ols_cv_folds.csv`, `output/tables/ols_cv_summary.csv`, `output/models/ols_4_predictors.rds` |
| `R/08_polynomial_regression.R` | Compares polynomial degrees 1–3 using country-grouped CV, selects the degree with the lowest mean CV RMSE, and evaluates the selected model on the test set. | `output/tables/polynomial_cv_folds.csv`, `output/tables/polynomial_cv_summary.csv`, `output/models/polynomial_model.rds` |
| `R/09_regularized_regression.R` | Fits Ridge, Lasso, and Elastic Net using standardized features. Tunes lambda and Elastic Net alpha with country-grouped CV and records Lasso coefficients. | `output/tables/regularized_cv_summary.csv`, `output/tables/lasso_coefficients.csv`, `output/models/*_model.rds` |
| `R/10_neural_network.R` | Single-hidden-layer neural network (`nnet`, ships with R) on the four standardized predictors. Tunes hidden units and weight decay with country-grouped CV, averaging 5 random starts per configuration. Takes several minutes. | `output/tables/nn_cv_folds.csv`, `output/tables/nn_cv_summary.csv`, `output/models/neural_network_model.rds` |
| `R/11_extended_baselines.R` | Refits OLS and Lasso with the engineered features (#39): region and income dummies, `year`, the GDP × education interaction, and optionally the 1-year lags. Uses the same country-grouped folds, compares with the 4-predictor baselines, and adds one feature group at a time to show which group drives the change. | `output/tables/extended_baselines_comparison.csv`, `extended_feature_ablation.csv`, `lasso_extended_coefficients.csv`, `extended_cv_folds.csv` |
| `R/12_residuals.R` | Reloads the fitted models from `output/models/` (run R/07–R/11 first), predicts the test set, checks each RMSE against `model_results.csv`, and breaks errors down by income group, region and country. | `output/tables/residuals_test.csv`, `output/tables/residuals_by_group.csv`, `output/tables/residuals_worst_countries.csv`, `output/figures/residuals_rmse_by_group.png`, `output/figures/residuals_vs_predictors.png` |
| `R/13_feature_importance.R` | Permutation importance for the four best regression and neural-net models (the tree models came later; see R/21 and R/22): shuffles each indicator (GDP, enrollment, under-5 mortality, population, year, region, income group) across the test set 30 times and records the rise in test RMSE. Uses `R/model_predictions.R`, a shared loader for the saved models. | `output/tables/feature_importance_permutation.csv`, `output/figures/feature_importance_permutation.png` |
| `R/14_case_studies.R` | Case studies: the US (from `md$usa`) and the countries with the largest errors, with actual vs. predicted life expectancy for 2000–2019, plus a cross-check against the flagged outliers. | `output/tables/case_study_*.csv`, `output/figures/case_studies.png` |
| `R/15_decision_tree.R` | Tunes tree complexity and maximum depth using country-grouped CV. | `output/tables/decision_tree_cv.csv`, `output/models/decision_tree.rds` |
| `R/16_random_forest.R` | Tunes the number of predictors considered per split and the number of trees using country-grouped CV. | `output/tables/random_forest_cv.csv`, `output/models/random_forest.rds` |
| `R/17_gradient_boosting.R` | Tunes learning rate, tree depth, and number of trees using country-grouped CV. | `output/tables/gradient_boosting_cv.csv`, `output/models/gradient_boosting.rds` |
| `R/18_xgboost.R` | Tunes learning rate, tree depth, and boosting rounds using country-grouped CV. | `output/tables/xgboost_cv.csv`, `output/models/xgboost.ubj` |
| `R/19_time_windows.R` | Refits OLS extended, random forest and XGBoost inside each of the four time windows (2000–04, 2005–09, 2010–14, 2015–19), with country-grouped CV error, permutation importance and standardized OLS coefficients per window. Run after R/16 and R/18 (it reuses their selected settings). | `output/tables/time_windows_*.csv`, `output/figures/time_windows_*.png` |
| `R/20_tuning_summary.R` | Checks that every model is tuned on the same country-grouped folds, records each model's chosen settings with CV RMSE on one basis, tries one step past each grid edge, and checks the tree models' test results for leakage by scoring unseen countries. Run after R/07–R/11 and R/15–R/18. | `output/tables/tuning_*.csv` |
| `R/21_robustness.R` | Refits OLS extended, random forest and XGBoost on the prim, noedu and gap7 datasets (plus the main countries without education), with test and CV metrics, permutation importance ranks, and the US residual. Adds the variant rows to `model_results.csv`. | `output/tables/robustness_*.csv`, `output/figures/robustness_rmse.png` |
| `R/22_shap.R` | SHAP values (exact TreeSHAP) for random forest and XGBoost on the 2015–2019 test rows, summarised as mean \|SHAP\| per indicator with the same indicator grouping as R/13, plus a dependence plot for under-5 mortality. Checks that the loaded models reproduce `model_results.csv` and that the SHAP values add up to each prediction. Run after R/16 and R/18. | `output/tables/shap_*.csv`, `output/figures/shap_*.png` |
| `R/23_model_comparison.R` | Run after R/15–R/18 to load the four locally saved models. Uses the tables from R/11, R/12 and R/20 to compare grouped CV and test scores for 14 configurations and summarize residuals for 12 models. | `output/tables/model_comparison.csv`, `output/tables/model_comparison_residuals.csv`, `output/figures/model_comparison.png` |

What the EDA figures show is written up in [EDA-Findings.md](EDA-Findings.md). Each `R/03_eda_*.R` script has a hand-test checklist in `tests/manual/`. The figures and tables they produce are committed in `output/figures/` and `output/tables/`; re-run the scripts to regenerate them after the data changes.

Downstream scripts should load the `.rds` files (they keep `region` and `income` as factors). `wdi_features.rds` has every feature for the full 2000–2019 panel: formula models (`lm`, `rpart`, `ranger`) use the `region` / `income` factors, and matrix models (`glmnet`, `xgboost`, neural net) use the dummy columns. Both use the same reference levels, so results line up. `feature_spec.rds` holds the column names by role (`outcome`, `numeric`, `factors`, `dummies`, `interaction`, `lags`).

**Model scripts should load `data/processed/model_data.rds`** so every model uses the same split and scaling:

```r
md <- readRDS("data/processed/model_data.rds")
md$train         # Unscaled training rows, 2000–2014
md$test          # Unscaled test rows, 2015–2019
md$train_scaled  # Standardized training rows
md$test_scaled   # Test rows standardized with the training-set parameters
md$scaler        # Training means and standard deviations
md$fold_id       # Fold number for each training row
md$folds         # Country-to-fold assignments
md$usa           # US case-study rows
md$usa_scaled    # Standardized US case-study rows
```

For tuning, use the saved folds rather than making new ones, e.g. `cv.glmnet(x, y, foldid = md$fold_id)`, or loop `k in 1:5` with `md$train[md$fold_id != k, ]` as training and `md$train[md$fold_id == k, ]` as validation. All of a country's years are in one fold, so validation is always on unseen countries. Folds are built from training countries only, balanced by row count and income group, with a fixed seed (475); the assignments are also in `output/tables/cv_folds.csv`.

`life_exp` is never scaled, so errors stay in years. Dummy columns stay 0/1. Lag columns are NA in each country's first year; drop those rows (or the lag columns) in models that can't handle NA.

Income group is WDI's current classification, so it doesn't change within a country over 2000–2019. North America is only Canada in the main dataset (16 rows).


## Regression Models (Issues #13–16)

The project implements five regression models across three approaches (ordinary least squares, polynomial regression, and regularized regression) for predicting life expectancy using four World Development Indicators.

- `log_gdp_pc`: Log GDP per capita
- `sec_enroll`: Secondary school enrollment
- `u5_mort`: Under-five mortality
- `log_pop`: Log population

The target variable is `life_exp`, measured in years.

### Training and Evaluation

All regression models use the prepared main dataset stored in `data/processed/model_data.rds`.

- Training period: 2000–2014 (1,828 observations)
- Test period: 2015–2019 (581 observations)
- Cross-validation: Five folds grouped by country
- Evaluation metrics: RMSE, MAE, and R²

Country-grouped cross-validation ensures that observations from the same country are assigned to the same validation fold.

The held-out test set is not used to select model hyperparameters.

### Models

**Ordinary Least Squares (OLS)**

`R/07_linear_regression.R`

Fits a linear regression model using the four predictors. Reports five-fold cross-validation results and evaluates the fitted model on the held-out test set.

**Polynomial Regression**

`R/08_polynomial_regression.R`

Extends OLS by adding squared and cubic terms for individual predictors, without cross-predictor interaction terms.

Compares polynomial degrees 1, 2, and 3 using country-grouped cross-validation. The degree with the lowest mean validation RMSE is selected.

**Regularized Regression**

`R/09_regularized_regression.R`

Implements three regularized linear models using `glmnet`:

- Ridge (L2): alpha = 0
- Lasso (L1): alpha = 1
- Elastic Net (L1 + L2): alpha selected from 0.25, 0.5, and 0.75

Lambda is tuned using country-grouped cross-validation for each model.

Regularized regression uses `model_data$train_scaled` and `model_data$test_scaled`, which were standardized using the training-set means and standard deviations.

Because the scaling parameters were calculated using the full training period, validation-fold feature distributions contribute to the preprocessing statistics. This introduces limited preprocessing leakage within cross-validation, but not from the held-out test set.

The regularized models use `standardize = FALSE` in `glmnet` to avoid applying an additional scaling transformation.

### Running the Models

From the project root, after generating `data/processed/model_data.rds`, run:

```powershell
Rscript.exe R/07_linear_regression.R
Rscript.exe R/08_polynomial_regression.R
Rscript.exe R/09_regularized_regression.R
Rscript.exe R/10_neural_network.R
Rscript.exe R/11_extended_baselines.R
Rscript.exe R/12_residuals.R
Rscript.exe R/13_feature_importance.R
Rscript.exe R/14_case_studies.R
Rscript R/15_decision_tree.R
Rscript R/16_random_forest.R
Rscript R/17_gradient_boosting.R
Rscript R/18_xgboost.R
Rscript R/19_time_windows.R
Rscript R/20_tuning_summary.R
Rscript R/21_robustness.R
Rscript R/22_shap.R
Rscript R/23_model_comparison.R
```

The shared evaluation helper (`R/06_evaluate.R`) is loaded automatically by each model script.

### Model Results

The table reports performance on the same 581 held-out country-year observations from 2015–2019. RMSE and MAE are measured in years of life expectancy.

| Model | Test RMSE | Test MAE | Test R² |
|---|---:|---:|---:|
| OLS | 2.7128 | 2.1576 | 0.8516 |
| Polynomial (degree 2) | 2.3393 | 1.9103 | 0.8896 |
| Ridge | 2.7153 | 2.1567 | 0.8513 |
| Lasso | 2.7271 | 2.1611 | 0.8500 |
| Elastic Net | 2.7285 | 2.1624 | 0.8498 |
| Neural network (2 hidden units, decay 1) | 2.3557 | 1.9393 | 0.8881 |
| Decision tree | 2.5065 | 1.9122 | 0.8733 |
| Random forest | 1.4593 | 1.0411 | 0.9571 |
| Gradient boosting | 1.7598 | 1.4338 | 0.9375 |
| XGBoost | 1.5241 | 1.1319 | 0.9532 |

Among the six models using the four baseline predictors, polynomial regression had the lowest test RMSE (2.339 years), followed by the neural network (2.356 years).

The neural network (#23) works best when it's tiny. In cross-validation, 2 hidden units with strong weight decay did best, and larger networks were worse (8 units: CV RMSE 2.80–3.21, against 2.69; an earlier run with 16 units scored 3.48–3.82) because they overfit the training countries. With about 1,800 training rows and four inputs, a larger network has nothing extra to learn, so it doesn't beat the simpler polynomial model. Tuning results are in `nn_cv_summary.csv`.

Regularization did not substantially improve test accuracy compared with OLS. However, Lasso eliminated secondary school enrollment by assigning it a coefficient of zero.

Random forest had the lowest test RMSE (1.459 years) and MAE (1.041 years) across the models shown. XGBoost had the lowest mean country-grouped validation RMSE among the four tree and boosting models (2.465 years). The validation folds measure performance on held-out countries, while the test set measures performance on later years.

| Model | Settings selected by country-grouped CV |
|---|---|
| Decision tree | Complexity parameter `0.001`, maximum depth `8` |
| Random forest | `15` predictors considered per split, `500` trees |
| Gradient boosting | Learning rate `0.03`, depth `3`, `500` trees |
| XGBoost | Learning rate `0.10`, depth `4`, `100` boosting rounds |

Each tree and boosting script saves its tuning results in `output/tables/`, updates its row in `output/tables/model_results.csv`, and saves the fitted model locally in `output/models/`.

#### Extended feature set (#39)

The first six models in the results table use the four baseline predictors. The four tree and boosting models use the 15 extended predictors without lags.

| Model | Features | Grouped CV RMSE | Test RMSE | MAE | R² | Test RMSE vs. 4-predictor |
|---|---:|---:|---:|---:|---:|---:|
| OLS, 4 predictors | 4 | 3.039 | 2.713 | 2.158 | 0.852 | — |
| OLS extended | 15 | 2.970 | 2.218 | 1.738 | 0.901 | −18.3% |
| OLS extended + lags | 19 | 2.994 | 2.211 | 1.730 | 0.902 | −18.5% |
| Lasso, 4 predictors | 3 | 3.028 | 2.727 | 2.161 | 0.850 | — |
| Lasso extended | 8 | 2.855 | 2.337 | 1.883 | 0.890 | −14.3% |
| Lasso extended + lags | 10 | 2.858 | 2.328 | 1.879 | 0.891 | −14.6% |

"Extended" = the 4 predictors + region and income dummies + `year` + `log_gdp_x_sec_enroll`. The lag model has one fewer test row (580), since a country's first year has no lag.

Adding the extended features reduced OLS test RMSE from 2.713 to 2.218 years and raised test R² to 0.901, meeting the proposal’s 0.90 target. Adding one feature group at a time (`extended_feature_ablation.csv`) shows where the gain comes from:

- **GDP × education interaction**: the largest single improvement, on both grouped CV (3.04 → 2.91) and test (2.71 → 2.48). Lasso keeps the interaction and drops `sec_enroll` itself.
- **`year`**: helps the test set but not grouped CV. CV holds out countries from the same years, so a time trend has nothing to add there. On the test set it corrects drift: the 4-predictor model under-predicts 2015–2019 by 0.77 years on average, and the extended model by 0.20.
- **Region and income group**: small gains on their own. Lasso keeps Sub-Saharan Africa (about −3.2 years relative to East Asia & Pacific, at the same GDP, enrollment and child mortality), Middle East & North Africa, and lower-middle income, and drops the other dummies. Income group is the current WDI classification, fixed per country, and North America is Canada only.
- **1-year lags**: no meaningful gain (2.218 → 2.211), and Lasso drops two of the four. Lagged values are nearly identical to the current ones.

The four tree and boosting models (#19–22) use the 15 extended predictors without lags. Their splits on `year` can capture differences within the training period, but they cannot extend a linear time trend beyond 2014. The results describe predictive associations.

These results describe predictive associations and should not be interpreted as causal relationships.

### Model Comparison (#25)

The table ranks the 14 configurations by test RMSE for 2015–2019. Country-grouped cross-validation (CV) measures performance on countries held out during training. RMSE and MAE are in years. The two lagged models use 580 test observations and the others use 581.

![Model performance comparison](output/figures/model_comparison.png)

#### Test Results

| Test rank | Model | CV RMSE | Test RMSE | Test MAE | Test R² |
|---:|---|---:|---:|---:|---:|
| 1 | Random forest | 2.5999 | 1.4593 | 1.0411 | 0.9571 |
| 2 | XGBoost | 2.4648 | 1.5241 | 1.1319 | 0.9532 |
| 3 | Gradient boosting | 2.6162 | 1.7598 | 1.4338 | 0.9375 |
| 4 | OLS extended + lags | 2.9944 | 2.2114 | 1.7295 | 0.9015 |
| 5 | OLS extended | 2.9695 | 2.2176 | 1.7384 | 0.9008 |
| 6 | Lasso extended + lags | 2.8580 | 2.3279 | 1.8789 | 0.8909 |
| 7 | Lasso extended | 2.8551 | 2.3368 | 1.8828 | 0.8899 |
| 8 | Polynomial | 2.7455 | 2.3393 | 1.9103 | 0.8896 |
| 9 | Neural network | 2.6907 | 2.3557 | 1.9393 | 0.8881 |
| 10 | Decision tree | 3.1419 | 2.5065 | 1.9122 | 0.8733 |
| 11 | OLS | 3.0390 | 2.7128 | 2.1576 | 0.8516 |
| 12 | Ridge | 3.0362 | 2.7153 | 2.1567 | 0.8513 |
| 13 | Lasso | 3.0276 | 2.7271 | 2.1611 | 0.8500 |
| 14 | Elastic net | 3.0269 | 2.7285 | 2.1624 | 0.8498 |

CV RMSE comes from [the tuning summary](output/tables/tuning_summary.csv) for 12 models and [the extended baseline comparison](output/tables/extended_baselines_comparison.csv) for the two lagged models.

**Random forest performed best on later years for countries represented in training**, with a test RMSE of 1.459 years, an MAE of 1.041 years and an R² of 0.957. **XGBoost performed best in country-grouped CV**, with an RMSE of 2.465 years compared with 2.600 for random forest.

In the [unseen-country test from #24](output/tables/tuning_unseen_country_test.csv), XGBoost also had lower RMSE than random forest (2.436 versus 2.505 years). The reversal suggests that much of the forest's test advantage comes from familiarity with the countries. We use random forest for later-year predictions in familiar countries, XGBoost for predictions in new countries, and OLS extended as the linear baseline.

#### Model Strengths and Limitations

The residual analysis from issue #40 was extended to include the four tree and boosting models. The two lagged models were excluded from this portion of the analysis to maintain a consistent test set of 581 observations.

| Model Family | Strengths | Limitations |
|---|---|---|
| Linear Regression | OLS extended produced consistent RMSE across income groups (2.195–2.251 years) and achieved the lowest RMSE in South Asia (1.072 years). | Standard OLS struggled with nonlinear relationships and had the largest average underprediction (0.767 years). |
| Regularized Regression | Elastic net achieved the lowest RMSE among low-income countries (1.947 years), closely followed by XGBoost (1.948 years) and Lasso (1.949 years). | Regularization provided little overall improvement over standard OLS using the four baseline predictors. |
| Polynomial | Captured nonlinear relationships and reduced RMSE in Sub-Saharan Africa from 3.60 to 2.68 years compared with standard OLS. | Performed worse than standard OLS among low-income countries (2.564 vs. 1.984 years). |
| Neural network | Performed competitively with polynomial regression and achieved an RMSE of 2.161 years among upper-middle-income countries. | Had the highest RMSE among low-income countries (2.916 years), and larger network configurations performed worse during cross-validation. |
| Decision tree | Improved upon standard OLS, particularly among high-income countries (1.833 vs. 2.854 years). | Had difficulty predicting life expectancy among lower-middle-income countries (3.240 years) and performed worse overall than the ensemble tree models. |
| Random forest | Achieved the best overall test performance and the lowest RMSE among high-income and upper-middle-income countries (0.907 and 1.456 years). | Performance declined among low-income and lower-middle-income countries, and its accuracy was lower when evaluated on previously unseen countries. |
| Gradient boosting | Achieved the lowest RMSE among lower-middle-income countries (1.839 years) and in Sub-Saharan Africa (2.114 years). | Produced higher overall test errors than Random forest and XGBoost. |
| XGBoost | Achieved the second-lowest overall test RMSE and the smallest overall prediction bias (0.172 years). | Produced higher errors than Random forest among high-income and upper-middle-income countries. |

#### Regional Performance

The best-performing model varied across geographic regions.

| Region | Countries | Best Model | RMSE |
|---|---:|---|---:|
| East Asia & Pacific | 13 | Random forest | 0.984 |
| Europe & Central Asia | 42 | XGBoost | 1.147 |
| Latin America & Caribbean | 26 | Random forest | 1.300 |
| Middle East, North Africa, Afghanistan & Pakistan | 15 | Random forest | 1.033 |
| North America | 1 | XGBoost | 0.200 |
| South Asia | 5 | OLS extended | 1.072 |
| Sub-Saharan Africa | 23 | Gradient boosting | 2.114 |

Random forest achieved the lowest RMSE in three of the seven regions. XGBoost performed best in two regions, while OLS extended and Gradient boosting each performed best in one region. Regional comparisons should be interpreted cautiously for groups with limited country representation, particularly North America, which contains only Canada.

#### Prediction Bias

All 12 models included in the residual analysis underestimated life expectancy on average. XGBoost had the smallest mean residual (0.172 years), followed by Gradient boosting (0.187 years), OLS extended (0.195 years), and Random forest (0.201 years).

The ensemble tree models achieved the strongest overall predictive performance. However, the differences across income groups and geographic regions demonstrate that the most accurate model depends on the population being evaluated.

Detailed results are available in `output/tables/model_comparison.csv` and `output/tables/model_comparison_residuals.csv`.

### Where the models miss (#40)

`R/12_residuals.R` breaks the test errors down by group (residual = actual − predicted, so positive means the model predicted too low). It covers all six baselines plus the two extended models from #39 (without lags, so every model is scored on the same 581 rows).

![Test RMSE by income group and region](output/figures/residuals_rmse_by_group.png)

| Group (countries) | OLS | Polynomial | Neural net | OLS extended | Mean residual: OLS → OLS extended |
|---|---:|---:|---:|---:|---:|
| All countries (125) | 2.71 | 2.34 | 2.36 | 2.22 | +0.77 → +0.20 |
| Low income (11) | 1.98 | 2.56 | 2.92 | 2.24 | +0.28 → −0.55 |
| Lower middle income (26) | 3.19 | 2.43 | 2.41 | 2.19 | −0.58 → +0.20 |
| Upper middle income (38) | 2.33 | 2.16 | 2.16 | 2.25 | +0.36 → −0.01 |
| High income (50) | 2.85 | 2.38 | 2.35 | 2.20 | +1.78 → +0.48 |
| Sub-Saharan Africa (23) | 3.60 | 2.68 | 2.84 | 2.93 | −1.28 → +0.46 |
| Middle East, North Africa, Afghanistan & Pakistan (15) | 2.96 | 2.83 | 2.64 | 2.03 | +2.48 → +0.87 |
| Europe & Central Asia (42) | 2.65 | 2.09 | 2.17 | 1.88 | +1.63 → +0.23 |

Test RMSE in years. Every group and model, including ridge, lasso, elastic net and Lasso extended, is in `residuals_by_group.csv`.

What it shows:

- **The 4-predictor models predict too low on average** (+0.55 to +0.77 years), because the test years sit higher than the training years and none of them uses `year`. OLS extended, which adds `year`, cuts this to +0.20.
- **The curved models (polynomial, neural net) help most where straight-line OLS is worst:** Sub-Saharan Africa (3.60 → 2.68), lower-middle income (3.19 → 2.43) and high income (2.85 → 2.38). In `residuals_vs_predictors.png`, OLS under-predicts low-mortality countries by about 3 years; the polynomial residuals are much flatter.
- **The curved models do worse for the 11 low-income countries** (1.98 → 2.56 and 2.92). The bend they learn at the bottom of the range over-corrects; the neural net over-predicts below about $1,000 GDP per capita.
- **The extended features fix a different problem: group-level bias.** All the 4-predictor models under-predict the Middle East, North Africa, Afghanistan & Pakistan by about 2.2–2.5 years. With the region dummies and `year`, that falls to +0.87 and the RMSE from 2.96 to 2.03. This answers the peer-feedback question about adding region. High income (+1.78 → +0.48) and Europe & Central Asia (+1.63 → +0.23) improve the same way.
- **But OLS extended is still a straight line**, so in Sub-Saharan Africa (2.93) it does worse than the polynomial (2.68). Curvature and the extra features fix different misses, so a curved model with the extended features is the obvious next step.
- **Largest country errors** (`residuals_worst_countries.csv` has the top 10 per model): Lesotho and Eswatini are predicted too high by every model, by about 6 years for the polynomial, neural net and OLS extended and 8.7–10.5 years for the straight-line 4-predictor models (HIV/AIDS lowers life expectancy below what child mortality suggests). Russia is predicted 4.1–5.7 years too high (a high-income country with low life expectancy). OLS extended's worst miss is Cabo Verde, predicted 6.5 years too low: the Sub-Saharan Africa dummy (about −3 years) drags down a country whose life expectancy is far above the regional average. These are candidates for the case studies (#28).

### Which indicators matter most (#26)

`R/13_feature_importance.R` measures **permutation importance**: shuffle one indicator across the 2015–2019 test rows, which breaks its link to life expectancy, predict again, and record how much the test RMSE rises. Each indicator is shuffled 30 times. Indicators are shuffled as whole concepts: the GDP × education interaction is rebuilt from the shuffled values, and all of a region's or income group's dummy columns move together.

![Permutation importance](output/figures/feature_importance_permutation.png)

| Indicator | OLS extended | Polynomial | Lasso extended | Neural net |
|---|---:|---:|---:|---:|
| Under-5 mortality | 3.86 | 7.39 | 3.71 | 6.28 |
| GDP per capita | 2.38 | 0.98 | 2.08 | 1.59 |
| Region | 1.15 | not used | 0.65 | not used |
| Secondary enrollment | 0.65 | 0.31 | 0.49 | 0.07 |
| Income group | 0.07 | not used | 0.03 | not used |
| Population | 0.04 | 0.15 | 0.06 | 0.19 |
| Year | 0.01 | not used | 0.01 | not used |

Rise in test RMSE (years) when the indicator is shuffled; mean of 30 shuffles (SDs in `feature_importance_permutation.csv`).

- **Under-5 mortality is the most important indicator in every model**, then **GDP per capita**. This matches the EDA correlations (−0.91 and 0.83).
- **Region is third** in the models that use it, ahead of secondary enrollment. It carries the group-level differences found in #40, mainly the Sub-Saharan Africa and Middle East/North Africa effects.
- **Secondary enrollment matters little once GDP and child mortality are known** (0.07–0.65). It overlaps heavily with both (r = 0.76–0.84), and Lasso drops it in favor of the GDP × education interaction. This is a statement about prediction, not evidence that education doesn't matter for health.
- **Income group and population add almost nothing.** Income group is largely redundant with GDP per capita.
- **Year looks unimportant here, but that's partly how the method works.** Shuffling only swaps values within 2015–2019, while year's contribution is shifting the whole test period above the training years. The ablation in `extended_feature_ablation.csv` shows that: adding year cuts the average under-prediction from +0.77 to +0.36 years.
- The curved models lean much harder on under-5 mortality (6–7 years) than the linear ones (about 4), because they use its curved relationship with life expectancy instead of splitting the credit with GDP.

Caveat: GDP, enrollment and child mortality are strongly correlated, so shuffling one creates combinations that never occur, and a model can partly lean on the others. Read this as how much each model relies on each indicator, not as causal effects.

#### SHAP for the tree models (#26)

`R/22_shap.R` computes **SHAP values** for random forest (best test RMSE) and XGBoost (best CV RMSE). For each test country-year, SHAP splits the prediction into how many years each indicator pushed it above or below the model's average prediction; the pieces add up exactly to the prediction. Mean |SHAP| over the 581 test rows is an importance in years from a different method than shuffling. Exact TreeSHAP: `treeshap` for the forest, XGBoost's built-in `predcontrib`.

![SHAP importance](output/figures/shap_importance.png)

| Indicator | Random forest | XGBoost |
|---|---:|---:|
| Under-5 mortality | 5.46 | 5.16 |
| GDP per capita | 1.48 | 1.34 |
| Population | 0.48 | 0.60 |
| Year | 0.44 | 0.47 |
| Region | 0.37 | 0.55 |
| Secondary enrollment | 0.09 | 0.12 |
| GDP × education | 0.05 | 0.06 |
| Income group | 0.02 | 0.09 |

Mean |SHAP| on the test rows, in years (`shap_importance.csv`). Region and income dummies are summed within each row first; the GDP × education interaction is its own feature in these models.

- **SHAP confirms the permutation ranking: under-5 mortality first, GDP per capita second**, for both tree models. Together with R/13 and R/21 that makes two methods and six models agreeing on the top two, which meets the proposal's criterion.
- **For the trees, population and region come next** (permutation importance in `robustness_importance.csv` ranks them 3rd and 4th as well). Secondary enrollment, the interaction and income group each move predictions by about 0.1 year or less.
- **Year is the one place the methods disagree, and SHAP explains why.** Shuffling year within 2015–2019 changes nothing for a tree (every test year sits past the last split, so permutation importance is exactly 0), but SHAP shows year lifting test predictions by about 0.45 years relative to the training average (positive in 97% of test rows). The trees learned "later = longer" up to 2014 and carry that level forward. Their mean test residual is small (+0.20 forest, +0.17 XGBoost, vs. +0.20 for OLS extended), so the inability to extend the trend costs them little over five years.
- `shap_dependence_u5_mort.png` shows the shape the forest learned: very low child mortality (2–5 per 1,000) adds about 8 years, the push turns negative above about 30, and it reaches −15 years at the highest values in the test set.

Per-row SHAP values for the forest (by indicator) are in `shap_values_random_forest.csv`.

### Country case studies (#28)

`R/14_case_studies.R` follows the polynomial (best 4-predictor model) and OLS extended (best linear model) through the countries #40 found hardest to predict, plus the United States, which isn't in the main dataset but has 8 fully reported years (2005, 2013–2019).

![Case studies](output/figures/case_studies.png)

| Country | Life expectancy (latest) | Mean residual 2015–19: polynomial | OLS extended | Mean residual 2000–14 (OLS extended) |
|---|---:|---:|---:|---:|
| United States | 78.8 (2019) | −3.3 | −3.9 | not in training data |
| Lesotho | 53.9 (2017) | −6.2 | −6.0 | −8.4 |
| Eswatini | 56.2 (2016) | −6.0 | −6.0 | −8.4 |
| Russia | 73.1 (2019) | −5.7 | −5.0 | −7.5 |
| Cabo Verde | 75.4 (2019) | +2.7 | +6.5 | +5.5 |
| Costa Rica | 80.3 (2019) | +4.3 | +4.0 | +4.3 |

Residual = actual − predicted (negative = the model predicted too high).

- **United States: predicted 3–4 years too high.** With its GDP, enrollment and child mortality, the models expect about 82 years; the US reached 78.8. The gap widens in the test years because US life expectancy fell from 2014 to 2017, a decline widely attributed to rising drug-overdose deaths, while every predictor kept improving. The models can't see causes of adult death that don't show up in income, schooling or child mortality. Their North America effect is also learned from Canada alone.
- **Lesotho and Eswatini: predicted 6–8 years too high in every year.** They have some of the highest HIV prevalence in the world. Life expectancy fell to about 43–44 years in the mid-2000s and recovered as treatment spread, but under-5 mortality didn't track that adult mortality, so the models miss the dip and the level. This is the clearest limit of using child mortality as the health indicator.
- **Russia: predicted 5–8 years too high.** A high-income country with high child survival, but adult mortality, especially among men, is far higher than in its income peers.
- **Cabo Verde: predicted too low, and worse with the extended features** (+2.7 → +6.5). It's in Sub-Saharan Africa, and the region dummy subtracts about 3 years for that region, but Cabo Verde's life expectancy (75) is far above the regional average. A region effect is an average, and it penalizes countries that don't fit it.
- **Costa Rica: predicted about 4 years too low.** Its life expectancy (80.3) matches high-income countries on about $13K GDP per capita, so it outperforms what its indicators predict.

All six misses are persistent: the in-sample residuals for 2000–2014 have the same sign and similar size, so they're stable country characteristics the indicators don't capture, not one-off shocks.

**Outlier cross-check** (`case_study_outlier_check.csv`): only 3 of the 21 flagged life-expectancy values are in the main dataset, all in the training years (Myanmar 2008–09 after Cyclone Nargis, and Syria 2012). None of the case-study countries has a flagged value, and none of the flagged rows is among the large misses (Syria 2012 is the largest, at the 73rd–92nd percentile of absolute residuals). The other 18 flagged values, including Haiti 2010, are from countries outside the main dataset. So the big misses come from persistent country characteristics, not from shocks or bad data.

### Results across time windows (#27)

`R/19_time_windows.R` splits 2000–2019 into the proposal's four windows and refits three models from scratch inside each one: OLS extended (best linear model), random forest (best overall) and XGBoost (runner-up), with the forest and XGBoost settings chosen in R/16 and R/18. Each window is scored with the same 5 country-grouped CV folds, so a model is always scored on countries it never saw. This describes how the relationships shift over time; it doesn't change the main train/test comparison above.

![CV RMSE by time window](output/figures/time_windows_rmse.png)

| Window | Rows (countries) | OLS extended | Random forest | XGBoost | SD of life expectancy |
|---|---:|---:|---:|---:|---:|
| 2000–04 | 575 (127) | 3.10 | 2.59 | **2.48** | 9.0 |
| 2005–09 | 626 (126) | 3.09 | 2.46 | **2.38** | 8.5 |
| 2010–14 | 627 (127) | 2.88 | 2.85 | **2.71** | 7.9 |
| 2015–19 | 581 (125) | **2.41** | 2.79 | 2.67 | 7.0 |

CV RMSE in years. The 2000–04 window is the thinnest (2000 has only 83 rows, because fewer countries have complete data for that year).

![Permutation importance by time window](output/figures/time_windows_importance.png)

| Indicator | OLS extended 2000–04 → 2015–19 | Random forest 2000–04 → 2015–19 | XGBoost 2000–04 → 2015–19 |
|---|---:|---:|---:|
| Under-5 mortality | 6.61 → 4.59 | 10.12 → 5.49 | 9.30 → 5.34 |
| GDP per capita | 1.22 → 2.38 | 0.92 → 1.31 | 0.94 → 1.37 |
| Secondary enrollment | 0.40 → 0.63 | 0.14 → −0.07 | 0.13 → −0.03 |
| Region | 0.91 → 0.42 | 0.05 → 0.12 | 0.21 → 0.26 |

Rise in CV RMSE (years) when the indicator is shuffled in the held-out fold; mean of 10 shuffles. All windows are in `time_windows_importance.csv`. Population, year and income group stay below 0.7 in every window.

| Standardized OLS coefficient (4 base indicators) | 2000–04 | 2005–09 | 2010–14 | 2015–19 |
|---|---:|---:|---:|---:|
| Under-5 mortality | −0.76 | −0.78 | −0.69 | −0.64 |
| log GDP per capita | 0.26 | 0.32 | 0.41 | 0.47 |
| Secondary enrollment | −0.02 | −0.12 | −0.09 | −0.09 |
| log population | 0.08 | 0.09 | 0.11 | 0.11 |

Change in life expectancy (in SDs) per 1 SD change in the indicator, both scaled within the window.

- **Under-5 mortality is the top indicator in every window, but it matters less over time.** Its importance roughly halves in the tree models (about 10 → 5.5 years) and falls by a third for OLS. As child mortality fell worldwide, the countries became more alike on it, so it separates them less.
- **GDP per capita takes up the slack.** Its standardized OLS coefficient nearly doubles (0.26 → 0.47), and its importance rises for all three models. By 2015–19, income explains more of the remaining gaps that child survival no longer does.
- **The tree models' advantage disappears in the later windows.** In 2000–09 random forest and XGBoost beat OLS by 0.5–0.7 years, mostly from the curved child-mortality relationship. By 2015–19 OLS is best (2.41 vs. 2.67–2.79). The spread of life expectancy also narrows (SD 9.0 → 7.0 years), so there is less curvature for the trees to exploit. On a few hundred rows the forest's flexibility costs more than it gains.
- **Secondary enrollment stays minor** and adds nothing to the trees after 2005 (importance at or below zero). Its small negative OLS coefficient is because it overlaps with GDP and child mortality; it isn't evidence that schooling lowers life expectancy.
- **Year adds nothing within a window** (5 years is too short for the trend to matter).

Caveats: each window has 575–627 rows, so differences of a few tenths of a year between windows are within noise. The 2015–19 window is the test period; it is used here only to describe how the relationships shift, not to choose models. These are predictive associations, not causal effects.

### Hyperparameter tuning across models (#24)

`R/20_tuning_summary.R` checks that every model was tuned the same way and records what each one chose. Every model script (R/07–R/11, R/15–R/18) uses the same 5 country-grouped folds from `model_data$fold_id` (372 / 365 / 359 / 366 / 366 training rows; every country sits in exactly one fold). The script checks this, then puts every CV error on the same basis: the mean of the 5 per-fold RMSEs. R/09 reports ridge, lasso and elastic net with glmnet's pooled RMSE (about 3.16), so those three are refit here fold by fold at their chosen settings (about 3.03).

| Model | Features | Tuned | Settings tried | Chosen | CV RMSE | Test RMSE |
|---|---|---|---:|---|---:|---:|
| OLS | 4 base | — | 1 | — | 3.04 | 2.71 |
| Polynomial | 4 base | degree | 3 | degree 2 | 2.75 | 2.34 |
| Ridge | 4 base | lambda | 200 | lambda 0.040 | 3.04 | 2.72 |
| Lasso | 4 base | lambda | 200 | lambda 0.055 | 3.03 | 2.73 |
| Elastic net | 4 base | alpha, lambda | 600 | alpha 0.75, lambda 0.071 | 3.03 | 2.73 |
| Neural network | 4 base | size, decay | 16 | 2 units, decay 1 | 2.69 | 2.36 |
| OLS extended | 15 extended | — | 1 | — | 2.97 | 2.22 |
| Lasso extended | 15 extended | lambda | 200 | lambda 0.083 | 2.86 | 2.34 |
| Decision tree | 15 extended | cp, maxdepth | 9 | cp 0.001, depth 8 | 3.14 | 2.51 |
| Random forest | 15 extended | mtry, num.trees | 6 | mtry 15, 500 trees | 2.60 | 1.46 |
| Gradient boosting | 15 extended | shrinkage, depth, n.trees | 8 | 0.03, depth 3, 500 trees | 2.62 | 1.76 |
| XGBoost | 15 extended | eta, max_depth, nrounds | 8 | 0.1, depth 4, 100 rounds | 2.46 | 1.52 |

CV RMSE = mean of the 5 per-fold RMSEs on held-out countries, 2000–2014. Full table, with the grid-edge flags, in `tuning_summary.csv`.

**Choices on the edge of their grid.** The decision tree, neural net (decay), random forest and both boosting models picked a value at the end of their grid, so a better setting might lie just outside it. The script tries one step further on the same folds (`tuning_edge_check.csv`); the saved models are not changed:

| Model | Best one step further | CV RMSE: current → best |
|---|---|---:|
| Decision tree | cp 0.0005, depth 8 | 3.14 → 3.02 |
| Gradient boosting | shrinkage 0.01, depth 5, 1,000 trees | 2.62 → 2.51 |
| XGBoost | 50 rounds (same eta and depth) | 2.465 → 2.460 |
| Neural network | decay 1 (unchanged; 3 and 10 are worse) | 2.69 → 2.69 |
| Random forest | 500 trees (1,000 no better; mtry 15 already uses every predictor) | 2.60 → 2.60 |

The neural net, random forest and XGBoost are already at their best. The decision tree and gradient boosting would gain about 0.1 years of CV RMSE from a wider grid. The decision tree stays the weakest tree model. Gradient boosting would move between XGBoost (2.46) and random forest (2.60) on CV, so a retune is worth doing if R/17 is rerun, but it wouldn't change the conclusions.

**Is random forest's test score too good?** Its test RMSE (1.46) is far below its CV RMSE (2.60), a much bigger gap than for OLS extended (2.22 vs. 2.97). The script rules out leakage: training and test years don't overlap, life expectancy is never a predictor, and the only time-shifted columns are 1-year lags of the predictors. The gap comes from what the two scores measure. CV holds out whole countries, but the test set holds out later years of countries the model has already seen, and a flexible model learns each country's level from its 2000–2014 rows. Scoring the 2015–2019 rows the CV way, with each country's model trained without that country (`tuning_unseen_country_test.csv`):

| Model | CV RMSE | Test RMSE, seen countries | Test RMSE, unseen countries |
|---|---:|---:|---:|
| OLS extended | 2.97 | 2.22 | 2.65 |
| Random forest | 2.60 | 1.46 | 2.51 |
| XGBoost | 2.46 | 1.52 | 2.44 |

On unseen countries, random forest's error rises to its CV level. So most of its test advantage is country familiarity, not leakage. That's legitimate for forecasting countries already in the data, but for a new country the tree models beat OLS extended by 0.14–0.21 years, not 0.7.

### Robustness: alternative datasets (#29)

`R/21_robustness.R` refits the three best models on the robustness datasets, with the settings chosen on the main dataset and each dataset's own train/test split and folds. To separate "more countries" from "no education indicator", it also refits on the main countries with secondary enrollment removed (`main_no_edu`).

![RMSE on each dataset](output/figures/robustness_rmse.png)

| Dataset | Countries | Education | OLS extended | Random forest | XGBoost |
|---|---:|---|---:|---:|---:|
| main | 127 | secondary | 2.22 (2.97) | **1.46** (2.60) | 1.52 (2.46) |
| main_no_edu | 127 | none | 2.36 (3.05) | **1.46** (2.61) | 1.54 (2.56) |
| prim | 155 | primary | 2.52 (3.02) | **1.70** (2.63) | **1.70** (2.51) |
| noedu | 189 | none | 2.55 (3.08) | 2.05 (2.84) | **1.87** (2.86) |
| gap7 | 147 | secondary | 2.46 (3.06) | **1.66** (2.60) | 1.74 (2.48) |

Test RMSE, 2015–2019 (CV RMSE on held-out countries in brackets), in years. The prim / noedu / gap7 test rows are also in `model_results.csv`.

- **The main conclusions hold on every dataset.** Under-5 mortality is the most important indicator and GDP per capita the second in all 15 dataset-model combinations (`robustness_importance.csv`). The tree models beat OLS extended on every dataset, by 0.5–0.9 years on the test set.
- **Education indicator (prim, main_no_edu):** removing secondary enrollment from the main countries barely matters for the trees (random forest 1.46 → 1.46, XGBoost 1.52 → 1.54) and costs OLS 0.14 years. Primary enrollment carries almost no information (permutation importance 0.05 for OLS, 0.21 for the forest). So the results aren't sensitive to which education indicator is used, because GDP and child mortality already carry most of what it adds.
- **Sample size (noedu):** dropping education keeps 189 countries instead of 127, but errors rise (random forest CV 2.60 → 2.84, test 1.46 → 2.05). `main_no_edu` shows that's not from losing education. The 62 added countries, the ones the main dataset drops for missing enrollment data, are simply harder to predict. The main dataset trades coverage for a cleaner, easier sample, so its error figures are on the optimistic side for the full world.
- **The 30% missingness rule (gap7):** interpolating gaps of up to 7 years keeps 20 more countries, including the US. CV error is almost unchanged (random forest 2.60 vs. 2.60, XGBoost 2.48 vs. 2.46), and the importance ranking is the same at the top. The rule doesn't change the conclusions.
- **United States** (`robustness_usa.csv`): in gap7 and noedu, where it's in the training data, every model predicts the US too high in 2015–2019, by 0.7–2.6 years (actual 78.6). That matches the #28 case study. The tree models miss by less because they have seen the US's own 2000–2014 rows.

Caveat: the hyperparameters were tuned on the main dataset only. Retuning on each dataset could lower its error a little, but wouldn't change these comparisons.

### Output Files

Regression results are saved in `output/tables/`:

| File | Description |
|---|---|
| `model_results.csv` | Test RMSE, MAE, and R² for each model and dataset variant |
| `ols_cv_folds.csv` | OLS validation metrics for each country-grouped fold |
| `ols_cv_summary.csv` | OLS cross-validation summary |
| `polynomial_cv_folds.csv` | Polynomial regression validation results by degree and fold |
| `polynomial_cv_summary.csv` | Polynomial regression validation summary by degree |
| `regularized_cv_summary.csv` | Alpha, lambda, and validation RMSE for the regularized models |
| `lasso_coefficients.csv` | Coefficients from the baseline Lasso model |
| `nn_cv_folds.csv` | Neural network validation metrics by configuration and fold |
| `nn_cv_summary.csv` | Neural network validation summary by hidden units and weight decay |
| `extended_baselines_comparison.csv` | Grouped CV and test metrics for OLS and Lasso with baseline, extended, and lagged feature sets |
| `extended_feature_ablation.csv` | Change in OLS validation RMSE, test RMSE, and mean test residual as feature groups are added |
| `lasso_extended_coefficients.csv` | Extended Lasso coefficients and retained predictors for each feature set |
| `extended_cv_folds.csv` | Validation metrics for each fold of the extended OLS and Lasso models |
| `decision_tree_cv.csv` | Mean country-grouped validation RMSE for each combination of complexity and maximum depth |
| `random_forest_cv.csv` | Mean country-grouped validation RMSE for each combination of predictors per split and tree count |
| `gradient_boosting_cv.csv` | Mean country-grouped validation RMSE for each combination of learning rate, depth, and tree count |
| `xgboost_cv.csv` | Mean country-grouped validation RMSE for each combination of learning rate, depth, and boosting rounds |
| `residuals_test.csv` | Prediction and residual for each test country-year and model evaluated in #40 |
| `residuals_by_group.csv` | RMSE, MAE, and mean residual overall, by income group, and by region for the models evaluated in #40 |
| `residuals_worst_countries.csv` | Ten countries with the largest country-level RMSE for each model evaluated in #40 |
| `feature_importance_permutation.csv` | Mean and standard deviation of the increase in test RMSE after shuffling each indicator |
| `case_study_predictions.csv` | Observed and predicted life expectancy for the case-study countries |
| `case_study_summary.csv` | Country-level mean residuals by model for the training and test periods |
| `case_study_outlier_check.csv` | Flagged life-expectancy values cross-checked against model residuals |
| `time_windows_metrics.csv` | Rows, countries, and out-of-fold RMSE, MAE and R² for each model in each time window |
| `time_windows_importance.csv` | Mean and standard deviation of the rise in CV RMSE after shuffling each indicator, by window and model |
| `time_windows_coefficients.csv` | Standardized OLS coefficients and standard errors for the four base indicators in each window |
| `tuning_summary.csv` | Each model's tuned parameters, number of settings tried, chosen setting, whether it sits on a grid edge, CV RMSE (mean of fold RMSEs) and test RMSE |
| `tuning_edge_check.csv` | Best CV RMSE one step past each grid edge, compared with the current setting |
| `tuning_unseen_country_test.csv` | Test RMSE for countries seen in training vs. countries held out, for the leak check |
| `robustness_metrics.csv` | Test and CV metrics for OLS extended, random forest and XGBoost on each dataset |
| `robustness_importance.csv` | Permutation importance and rank of each indicator, by dataset and model |
| `robustness_usa.csv` | US actual vs. predicted life expectancy, 2015–2019, in the datasets that include it |
| `shap_importance.csv` | Mean absolute SHAP value and rank of each indicator on the test rows, for random forest and XGBoost |
| `shap_values_random_forest.csv` | Random forest prediction and per-indicator SHAP values for each test country-year |
| `wdi_summary.csv` | Summary statistics for the cleaned WDI data |
| `model_comparison.csv` | All 14 configurations ranked by test RMSE, with grouped CV RMSE, test MAE and R². Join on `model_id` for the original results or `model` for the residuals. |
| `model_comparison_residuals.csv` | Overall, income-group, and regional residual statistics for the 12 models evaluated on the same 581 test observations. |

Trained models are saved locally in `output/models/`. XGBoost saves `xgboost.ubj`, and the other model scripts save `.rds` files.

The model scripts replace their existing entries in `model_results.csv` when rerun, preventing duplicate model results.

## Dataset variants

The 30% missingness rule drops many countries because enrollment data is patchy, so the cleaning script writes several versions: the main dataset, three robustness checks and the US case study. All share GDP per capita, under-5 mortality and population.

| File | Education feature | Countries | Rows (train / test) |
|---|---|---|---|
| `wdi_clean.rds` (main) | secondary enrollment | 127 | 2,409 (1,828 / 581) |
| `wdi_clean_prim.rds` | primary enrollment | 155 | 2,987 (2,250 / 737) |
| `wdi_clean_noedu.rds` | none | 189 | 3,778 (2,834 / 944) |
| `wdi_clean_gap7.rds` | secondary enrollment, gaps ≤ 7 years filled, 30% rule checked after filling | 147 | 2,769 (2,120 / 649) |
| `wdi_clean_usa.rds` | US only, years with every feature reported (2005, 2013–2019) | 1 | 8 |

`gap7` is a robustness check that brings back the US and 19 other countries; `usa` is for the US case study. Each has a matching `wdi_features_*.rds` from `R/04_features.R`. See the decision in [Project-Progress.md](Project-Progress.md#decision-2026-11-05-keep-the-main-dataset-handle-the-us-in-a-case-study-and-a-robustness-check).

`output/tables/variant_summary.csv` breaks the retained countries down by income group; `countries_dropped.csv` lists every dropped country and the feature responsible.

### Which one to use

> **Decision (2026-10-28): the team's dataset is `wdi_clean.rds` (secondary enrollment).** Use it for all modeling, evaluation and figures. The other datasets are robustness checks or the US case study only.

Why:

- **It answers the research question.** The question asks which economic, educational, health and demographic indicators matter, so the education feature has to measure something. Secondary enrollment correlates 0.81 with life expectancy; primary enrollment only 0.11, because most countries sit near 100% (interquartile range ≈ 92–110%). With primary enrollment, education would look unimportant because of the measure, not the relationship.
- **It's what the proposal specified** (`SE.SEC.ENRR`), and the sample is not skewed by income: it keeps roughly half of each income group (see `variant_summary.csv`).
- **It's big enough.** 1,828 training rows is plenty for the linear, regularized and tree models; the neural network is the one model that may struggle, which the proposal's contingency plan already covers.

Run the final best models on the robustness datasets as well and report the differences (#29):

- `wdi_clean_noedu.rds` (189 countries) shows whether the 62 extra countries change accuracy or the GDP / under-5 mortality importance rankings — i.e. how much the smaller sample costs.
- `wdi_clean_prim.rds` shows how sensitive the education conclusion is to the indicator chosen.
- `wdi_clean_gap7.rds` (147 countries, includes the US) shows whether the 30% missingness rule changed the conclusions.

The US is predicted separately as a case study (#28) from `md$usa` / `md$usa_scaled` in `model_data.rds`.

## Outliers

`output/tables/outliers_flagged.csv` lists values that are plausible but unusual. They are **kept in the data**; the list is for review and for explaining large residuals. Two checks, with skewed indicators on the log scale:

- `cross_section`: more than 3 × IQR from that year's quartiles across countries.
- `yoy_jump`: a year-over-year change within a country more than 10 × IQR from the typical change. (Changes are tightly bunched, so 3 × IQR flags ordinary noise.)

Most life-expectancy jumps are real events: Haiti 2010 (earthquake), Myanmar 2008 (Cyclone Nargis), Sri Lanka 2004 (tsunami), Somalia 2011 (famine), Syria 2012, South Sudan 2014. The Central African Republic series is erratic (swings of 6–21 years most years, 31.5 in 2019) and looks like a data problem; it is only in `wdi_clean_noedu.rds`. Most `prim_enroll` cross-section flags are genuinely low-enrollment countries (e.g. Niger, Sudan, Rwanda).

## Layout

```
R/                 analysis scripts, numbered in run order
tests/manual/      hand-test checklists for scripts
data/raw/          untouched API download
data/processed/    cleaned datasets (wdi_clean*), features (wdi_features*),
                   model-ready split/scaling/folds (model_data*)
output/figures/    ggplot2 figures (EDA figures from R/03_eda_*.R)
output/tables/     cleaning, scaling, CV-fold, EDA, cross-validation, and model evaluation results
output/models/     locally saved trained models (Git-ignored)
EDA-Findings.md    written interpretations of the EDA figures
Project-Progress.md  status, decisions, closed and open issues
```
