# 2. Setup and baseline models: Josh (slides 5–7, about 2.5 min)

---

## Slide 5: How we test the models

**Slide:** Two parts.
1. A timeline: **train 2000–2014** (1,828 rows) | **test 2015–2019** (581 rows).
2. A grouped-CV diagram: countries split into 5 groups; train on 4 groups, validate on 1, rotate.

Metrics: RMSE (years), MAE (years), R².

**Say:**

> Before any models, here's how we graded them, because it's easy to fool yourself here.
>
> Our main test is predicting the future. Every model trains on 2000 through 2014 and gets tested on 2015 through 2019, years it has never seen.
>
> For tuning, we used cross-validation grouped by country. If the same country is in both training and validation, the model can basically memorize it, since a country's 2010 and 2011 numbers are nearly identical. So we split the countries into five groups, and each model is always graded on countries it hasn't seen.
>
> Our main score is RMSE: roughly how many years off a prediction is, on average. Lower is better.

**Notes:**
- **RMSE** = square root of the average squared error. It's in years. Big misses count extra because they're squared.
- **MAE** = average absolute error in years. **R²** = share of the variation in life expectancy the model explains.
- Folds: 5, grouped by country, seed 475, the same folds for every model (`cv_folds.csv`).
- The test set is used **once** per model, at the end. All tuning uses only the training years.
- Predictors are standardized (mean 0, SD 1) for the regularized models and the neural net, using training-year means only, so no test information leaks in.

---

## Slide 6: Straight lines vs. curves

**Slide:** Table (test set, 2015–2019):

| Model | Test RMSE (years) | R² |
|---|---:|---:|
| Linear regression (OLS) | 2.71 | 0.85 |
| Polynomial (degree 2) | **2.34** | **0.89** |
| Ridge | 2.72 | 0.85 |
| Lasso | 2.73 | 0.85 |
| Elastic net | 2.73 | 0.85 |

**Say:**

> We started with the classics. Plain linear regression, our baseline, is off by about 2.7 years on the future test years, and explains 85 percent of the variation.
>
> Then polynomial regression, which adds squared terms so the line can bend. That cuts the error to 2.3 years, about 14 percent better. That's the curve from the scatterplots paying off.
>
> Ridge, lasso and elastic net all landed right on top of plain regression, at about 2.7.

**Notes:**
- Exact values (`model_results.csv`): OLS 2.713 / R² 0.852; polynomial 2.339 / 0.890; ridge 2.715; lasso 2.727; elastic net 2.729.
- Polynomial: degree 2 won the grouped CV (CV RMSE: degree 1 = 3.04, degree 2 = 2.75, degree 3 = 2.87). Degree 3 started overfitting.
- 2.339 / 2.713 = 13.8% lower than OLS. That beats the proposal's "at least 10%" goal.

---

## Slide 7 *(optional)*: Why regularization didn't help

**Slide:** "Lasso set secondary enrollment's coefficient to 0." A small bar chart or table of the lasso coefficients (`output/tables/lasso_coefficients.csv`).

**Say:**

> Why didn't regularization help? Regularization fights overfitting, but with only four predictors and 1,800 rows there wasn't much overfitting to fight.
>
> The interesting part is what lasso threw away: secondary enrollment, set to zero. That's not because education doesn't matter. It's because GDP and child mortality already carry most of the same information.

**Notes:**
- **Regularization** = a penalty on big coefficients. Ridge shrinks them all; lasso can shrink some to exactly zero (dropping the feature); elastic net mixes the two.
- The penalty strength (lambda) was picked by grouped CV (`regularized_cv_summary.csv`).
- CV RMSE for ridge / lasso / elastic net is 3.04 / 3.03 / 3.03, basically the same as OLS (3.04). `R/09` prints a pooled version (~3.16); `tuning_summary.csv` (#24) recomputes them the same way as every other model.
