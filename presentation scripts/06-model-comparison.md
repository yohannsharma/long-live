# 6. Model comparison: Josh (slide 14, about 1.5 min)

---

## Slide 14: Model comparison

**Slide:** Table, sorted by test RMSE (from `output/tables/tuning_summary.csv`, which puts every model's CV on the same basis):

| Model | Features | Test RMSE | Test R² | CV RMSE |
|---|---|---:|---:|---:|
| **Random forest** | 15 | **1.46** | **0.96** | 2.60 |
| XGBoost | 15 | 1.52 | 0.95 | **2.46** |
| Gradient boosting | 15 | 1.76 | 0.94 | 2.62 |
| OLS extended | 15 | 2.22 | 0.90 | 2.97 |
| Lasso extended | 15 (keeps 8) | 2.34 | 0.89 | 2.86 |
| Polynomial | 4 | 2.34 | 0.89 | 2.75 |
| Neural network | 4 | 2.36 | 0.89 | 2.69 |
| Decision tree | 15 | 2.51 | 0.87 | 3.14 |
| OLS (baseline) | 4 | 2.71 | 0.85 | 3.04 |
| Ridge / Lasso / Elastic net | 4 | 2.72–2.73 | 0.85 | 3.03–3.04 |

**Say:**

> Here's everything side by side.
>
> The ensemble tree models win on both scores. Random forest is best on the future test years at 1.46. XGBoost is best on cross-validation, meaning on countries it's never seen, at 2.46.
>
> Two patterns. First, the biggest gains came from letting the model bend and giving it more features. The best models do both. Second, look at how far apart the two columns are for the trees. As we just saw, a lot of their test advantage comes from already knowing each country. On a brand-new country, our best linear model and our best trees all land between about 2.4 and 2.7 years.
>
> So if you're forecasting countries you already track, use a random forest. If you need to predict a country you've never seen, the gain over plain linear regression with good features is small.

**Notes:**
- Exact values (test RMSE / R² / CV): random forest 1.459 / 0.957 / 2.600; XGBoost 1.524 / 0.953 / 2.465; gradient boosting 1.760 / 0.938 / 2.616; OLS extended 2.218 / 0.901 / 2.970; Lasso extended 2.337 / 0.890 / 2.855; polynomial 2.339 / 0.890 / 2.745; neural net 2.356 / 0.888 / 2.691; decision tree 2.506 / 0.873 / 3.142; OLS 2.713 / 0.852 / 3.039.
- CV RMSE here is the mean of the 5 per-fold RMSEs for every model (#24 recomputed ridge, lasso and elastic net on this basis).
- Every model was trained and tested on identical splits: same years, same 5 country folds.
- "New country" numbers (`tuning_unseen_country_test.csv`): XGBoost 2.44, forest 2.51, OLS extended 2.65.
- Random forest vs. OLS baseline on the test set: 1.459 / 2.713 = 46% lower error.
