# 8. Conclusion: Michael (slides 20–22, about 2.5 min)

---

## Slide 20: Answer to the question

**Slide:** Three bullets:
1. **How accurately?** About 1.5 years off when forecasting countries already in the data (96% of the variation explained); about 2.5 years for a country the model has never seen.
2. **Which indicators?** Under-5 mortality first, GDP per capita second, confirmed by two methods and in every time window and dataset.
3. **Are complex models worth it?** Curves plus good features, yes. A bigger network on its own, no.

**Say:**

> So, back to our question.
>
> How accurately can we predict life expectancy? For countries we already have data on, our random forest forecasts 2015 through 2019 within about a year and a half, and explains 96 percent of the variation. For a country the model has never seen, expect about two and a half years.
>
> Which indicators matter most? Child mortality, then GDP per capita. Two different methods agree, and so does every time window and every version of the data. Over time, GDP has been catching up as child deaths fall everywhere.
>
> And are complex models worth it? It depends what kind of complex. Letting the model bend and giving it region and year paid off: the random forest cut the baseline's error almost in half. But just making a model bigger didn't: the tiny neural network beat the bigger ones, and the advantage on brand-new countries is a lot smaller than the test score suggests.

**Notes:**
- Best test model: random forest, RMSE 1.459, R² 0.957; 46% lower error than the OLS baseline (2.713). Best on CV: XGBoost, 2.46.
- "New country" numbers (`tuning_unseen_country_test.csv`): XGBoost 2.44, forest 2.51, OLS extended 2.65.
- Time windows: the standardized GDP coefficient went 0.26 → 0.47 from 2000–04 to 2015–19; mortality's importance roughly halved in the tree models.
- These are predictive associations, not causes. Lowering child mortality doesn't automatically add the years the model says; it travels with better health systems overall.

---

## Slide 21: Did we hit our goals?

**Slide:** Scorecard against the proposal's success criteria (✅ met, ❌ not met):

| Goal from the proposal | Result |
|---|---|
| Best model R² ≥ 0.90 and RMSE ≤ 3.0 years on the test set | ✅ Random forest: R² 0.96, RMSE 1.46 |
| A nonlinear or ensemble model beats linear by ≥ 10% | ✅ Random forest 46%; polynomial 14% |
| All 10 models trained and tuned on identical splits | ✅ Same years, same 5 country folds |
| Top 2 predictors confirmed by 2 methods | ✅ Permutation importance and SHAP: under-5 mortality, then GDP |
| Importance compared across 4 time windows | ✅ Mortality is #1 in every window; GDP rising |
| CV RMSE within 20% of test RMSE | ❌ for the ensembles (forest +78%, XGBoost +62%); ✅ for the 4-predictor models (12–17%) |
| ≥ 8 publication-quality figures | ✅ |

**Say:**

> We set measurable goals in our proposal, so here's the scorecard. We hit almost all of them: the accuracy target, a better-than-linear model, all ten models on the same splits, two methods agreeing on the top predictors, and the time-window comparison.
>
> The one we missed is the most interesting. For the tree models, cross-validation and test disagree by a lot more than 20 percent. That's the country-familiarity effect: they're much better at forecasting countries they've seen than at predicting new ones. We think that's worth reporting rather than hiding.

**Notes:**
- CV vs. test gap = CV RMSE / test RMSE − 1: forest 2.600 / 1.459 = +78%; XGBoost 2.465 / 1.524 = +62%; gradient boosting 2.616 / 1.760 = +49%; OLS extended 2.970 / 2.218 = +34%; OLS 3.039 / 2.713 = +12%; polynomial 2.745 / 2.339 = +17%; neural net 2.691 / 2.356 = +14%.
- "10 models" = OLS, polynomial, ridge, lasso, elastic net, decision tree, random forest, gradient boosting, XGBoost, neural network. Plus OLS and lasso with the extended features.
- Figures: well over 8 (EDA, residuals, importance, SHAP, case studies, time windows, robustness).

---

## Slide 22: Limitations, next steps, contributions

**Slide:** Two columns.

*Limitations*
- Only one health indicator, and it's about children: it misses adult mortality (HIV, Russia, the US)
- 127 of about 215 countries; the dropped countries turned out to be harder to predict, so our errors are on the optimistic side
- Test scores reward knowing a country already; new countries are harder
- Predictive associations, not causes

*Next steps*
- Add an adult-health indicator (adult mortality, HIV prevalence)
- Rerun without under-5 mortality, to see what else carries the signal
- Retune gradient boosting and the decision tree past their grid edges

*Who did what*: see notes.

**Say:**

> A few honest limitations. Our only health indicator is about children, which is exactly why we miss countries where adults die young, like Lesotho, Russia and the US. Patchy education data cost us 89 countries, and those turned out to be harder to predict, so our error numbers are a bit optimistic for the whole world. And these are associations, not causes.
>
> If we kept going, the first thing we'd add is an adult-health indicator like HIV prevalence.
>
> Thanks for watching. All of our code, data and figures are on GitHub.

**Notes:**
- **Contributions** (edit to match what you want to claim; this matches the issue assignments):
  - **Yohann:** data download and cleaning, robustness datasets, EDA fixes (PR #36), extended features (#39), tuning consistency (#24), time windows (#27), robustness (#29).
  - **Josh:** linear, polynomial and regularized models (PR #37), decision tree, random forest, gradient boosting, XGBoost (#19–#22), model comparison (#25), slides (#31).
  - **Michael:** EDA, neural network (#23), residual analysis (#40), feature importance and SHAP (#26), case studies (#28), final report (#30), presentation scripts.
  - **Aiden** (dropped the class): early EDA figures (PR #38).
- Grid edges (`tuning_edge_check.csv`): one step further would improve gradient boosting 2.62 → 2.51 and the decision tree 3.14 → 3.02 on CV. Neither would change the ranking.
- Repo: github.com/yohannsharma/long-live.
