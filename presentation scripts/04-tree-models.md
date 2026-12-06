# 4. Tree models: Josh (slides 9–10, about 2.5 min)

---

## Slide 9: Tree models

**Slide:** Table (test set 2015–2019; CV = held-out countries, 2000–2014):

| Model | Test RMSE (years) | R² | CV RMSE |
|---|---:|---:|---:|
| Decision tree | 2.51 | 0.87 | 3.14 |
| **Random forest** | **1.46** | **0.96** | 2.60 |
| Gradient boosting | 1.76 | 0.94 | 2.62 |
| XGBoost | 1.52 | 0.95 | **2.46** |

For comparison: polynomial 2.34, OLS extended 2.22.

**Say:**

> Next, tree-based models. A decision tree predicts by asking a series of yes-or-no questions, like "is child mortality below 20?". A random forest averages hundreds of trees, each built a little differently. Gradient boosting and XGBoost build trees one after another, and each new tree fixes the mistakes of the ones before it.
>
> Trees handle curves and interactions on their own, and we gave them all 15 extended features. A single tree was only middling, at 2.5 years. But the ensembles were a big jump. Random forest is off by just 1.46 years on the future test years and explains 96 percent of the variation. XGBoost is right behind at 1.52, and it has the best cross-validation score of any model, at 2.46.

**Notes:**
- Code: `R/15_decision_tree.R`, `R/16_random_forest.R`, `R/17_gradient_boosting.R`, `R/18_xgboost.R` (#19–#22). Packages: rpart, ranger, gbm, xgboost.
- Features: the 15 extended predictors without lags (4 base + year + GDP × education + region and income dummies).
- Chosen settings (grouped CV):
  - Decision tree: cp 0.001, depth 8.
  - Random forest: mtry 15 (every predictor considered at each split), 500 trees.
  - Gradient boosting: learning rate 0.03, depth 3, 500 trees.
  - XGBoost: eta 0.1, depth 4, 100 rounds.
- Exact values (`model_results.csv`): tree 2.506 / 0.873; forest 1.459 / 0.957; boosting 1.760 / 0.938; XGBoost 1.524 / 0.953.
- **Grid edges (#24, `tuning_edge_check.csv`):** one step past the grid, the decision tree would improve 3.14 → 3.02 and gradient boosting 2.62 → 2.51. The forest, XGBoost and the neural net were already at their best. None of this changes the ranking.
- **Single tree vs. forest:** one deep tree overfits its training data; averaging 500 different trees cancels most of that out.

---

## Slide 10: Is 1.46 too good to be true?

**Slide:** Table (`output/tables/tuning_unseen_country_test.csv`):

| Model | CV RMSE | Test RMSE, countries it has seen | Test RMSE, new countries |
|---|---:|---:|---:|
| OLS extended | 2.97 | 2.22 | 2.65 |
| Random forest | 2.60 | **1.46** | 2.51 |
| XGBoost | 2.46 | 1.52 | **2.44** |

**Say:**

> When a score looks that good, you should ask whether something's leaking. So we checked.
>
> No leak: the training and test years don't overlap, and life expectancy is never used as an input. What's going on is the test set itself. It's later years of the *same* countries the model trained on, and a flexible forest basically learns each country's own level from its earlier years.
>
> So we rescored 2015 through 2019 with each country left out of training. Now random forest's error goes up to 2.5 years, right where its cross-validation was. The trees are still the best on brand-new countries, but by about 0.15 to 0.2 years over linear regression, not 0.7.
>
> The takeaway: for forecasting countries we already have data on, the forest is great. For a country it's never seen, every model is off by about two and a half years.

**Notes:**
- Leak check is in `R/20_tuning_summary.R` (#24, Yohann). "New countries" = each country's 2015–2019 rows predicted by a model trained without that country, using the same 5 folds as CV.
- Gap between CV and test: forest +78%, XGBoost +62%, gradient boosting +49%, vs. +34% for OLS extended. That's the "CV within 20% of test" goal we miss (slide 20).
- Year importance is exactly 0 for the random forest and XGBoost on the test set: a tree treats every year after 2014 as 2014, so shuffling 2015–2019 changes nothing. Trees can't extend a time trend; they get by on knowing each country's level instead.
