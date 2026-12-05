# 6. Model comparison: Josh (slide 14, about 1 min)

> **#25.** The table below is filled in for every model finished so far. Add the tree rows when #19–#22 land and update the "Say" lines if a tree model wins.

---

## Slide 14: Model comparison

**Slide:** Table, sorted by test RMSE (from `output/tables/model_results.csv` and `extended_baselines_comparison.csv`):

| Model | Features | Test RMSE | Test R² | CV RMSE |
|---|---|---:|---:|---:|
| **OLS extended** | 15 | **2.22** | **0.90** | 2.97 |
| Lasso extended | 15 (keeps 8) | 2.34 | 0.89 | 2.86 |
| Polynomial | 4 | 2.34 | 0.89 | 2.75 |
| Neural network | 4 | 2.36 | 0.89 | **2.69** |
| OLS (baseline) | 4 | 2.71 | 0.85 | 3.04 |
| Ridge / Lasso / Elastic net | 4 | 2.72–2.73 | 0.85 | — |
| `[FILL IN: tree models]` | | | | |

**Say:**

> Here's everything side by side.
>
> On the future test years, the winner is linear regression with the extended features, at 2.2 years. But look at the last column. On cross-validation, where the models predict countries they've never seen, the neural network and the polynomial win.
>
> Why the difference? The year feature helps a lot with predicting the future, and it's only in the extended model. It doesn't help at all with predicting a new country from the same years. So "best model" depends on the question: forecasting ahead favors the extended linear model; generalizing to new countries favors the curved models.
>
> `[FILL IN if trees are done: "The tree models came in at ___, ___."]`

**Notes:**
- Exact values: OLS extended 2.218 / 0.901 / CV 2.970; Lasso extended 2.337 / 0.890 / CV 2.855; polynomial 2.339 / 0.890 / CV 2.745; neural net 2.356 / 0.888 / CV 2.691; OLS 2.713 / 0.852 / CV 3.039.
- The "—" for ridge, lasso and elastic net CV is on purpose: their CV RMSE (~3.16) was computed a little differently from the others, so it isn't comparable in this column.
- Every model was trained and tested on identical splits (same years, same 5 country folds).
- The obvious next model to try: a curved model **with** the extended features. Curvature and extra features fix different misses (see section 7).
