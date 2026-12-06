# 8. Conclusion: Michael (slides 19–21, about 2 min)

---

## Slide 19: Answer to the question

**Slide:** Three bullets:
1. **How accurately?** About 2.2 years off for future years; 90% of the variation explained.
2. **Which indicators?** Under-5 mortality first, GDP per capita second, then region.
3. **Are complex models worth it?** Curves, yes. Big models, no.

**Say:**

> So, back to our question.
>
> How accurately can we predict life expectancy? Our best model is off by about 2.2 years when predicting 2015 through 2019, and explains 90 percent of the variation between countries.
>
> Which indicators matter most? Child mortality, then GDP per capita, then region. Education matters, but mostly travels with the other two.
>
> And are complex models worth it? Letting the model bend was worth it: about a 14 percent gain over a straight line. Making it bigger wasn't. The tiny neural network beat the bigger ones, and it only tied a simple polynomial. `[FILL IN when trees land: one line on how the trees did]`

**Notes:**
- Best test model: OLS extended, RMSE 2.218, R² 0.901. Best 4-predictor model: polynomial, 2.339 (13.8% better than OLS).
- These are predictive associations, not causes. Lowering child mortality doesn't automatically add the years the model says; it travels with better health systems overall.

---

## Slide 20: Did we hit our goals?

**Slide:** Scorecard against the proposal's success criteria (✅ met, ❌ not met, ⏳ pending):

| Goal from the proposal | Result |
|---|---|
| Best model R² ≥ 0.90 and RMSE ≤ 3.0 years on the test set | ✅ OLS extended: R² 0.901, RMSE 2.22 |
| A nonlinear model beats linear by ≥ 10% | ✅ Polynomial 13.8%, neural net 13.2% |
| CV RMSE within 20% of test RMSE | ✅ for OLS (12%), polynomial (17%), neural net (14%). ❌ for OLS extended (34%) |
| Top 2 predictors confirmed by 2 methods | ⏳ Permutation importance done; SHAP waits on the tree models `[FILL IN]` |
| Importance compared across 4 time windows | ⏳ #27 `[FILL IN]` |
| All 10 models trained on identical splits | ⏳ 6 of 10 + 2 extended; trees #19–#22 `[FILL IN]` |
| ≥ 8 publication-quality figures | ✅ |

**Say:**

> We set measurable goals in our proposal, so here's the scorecard. We hit the big accuracy target: R-squared of at least 0.90 and error under 3 years. A curved model beat the straight line by more than 10 percent. And for the four-predictor models, cross-validation and test agreed within 20 percent.
>
> The one miss is interesting: the extended model's cross-validation error is 34 percent above its test error. That's the year effect again. It helps forecasting, not new countries.
>
> `[FILL IN: one line on the pending goals: trees, SHAP, time windows. Either "done" or "next steps".]`

**Notes:**
- CV vs. test gap = CV RMSE / test RMSE − 1: OLS 3.039 / 2.713 = +12%; polynomial 2.745 / 2.339 = +17%; neural net 2.691 / 2.356 = +14%; OLS extended 2.970 / 2.218 = +34%.
- Neural net vs. OLS: 2.356 / 2.713 = 13.2% lower.
- Update this table on recording day. If a pending item is still unfinished, either change it to ❌ or move it to slide 21's next steps.

---

## Slide 21: Limitations, next steps, contributions

**Slide:** Two columns.

*Limitations*
- Only one health indicator, and it's about children: it misses adult mortality (HIV, Russia, the US)
- 127 of about 215 countries; patchy education data dropped many poorer and smaller countries
- Cross-validation can't measure forecasting ability; only the test years do
- Predictive associations, not causes

*Next steps*
- A curved model with the extended features
- Add an adult-health indicator (e.g., adult mortality, HIV prevalence)
- `[FILL IN: whatever of trees / SHAP / time windows / robustness isn't done]`

*Who did what*: see notes.

**Say:**

> A few honest limitations. Our only health indicator is about children, which is exactly why we miss countries where adults die young. Patchy education data cost us 89 countries, many of them poorer and smaller. And these are associations, not causes.
>
> If we kept going, the first thing we'd try is a curved model with region and year, since those fix different problems. And we'd add an adult-health indicator like HIV prevalence.
>
> Thanks for watching. All of our code, data and figures are on GitHub.

**Notes:**
- **Contributions** (edit to match what you want to claim; this matches the issue assignments):
  - **Yohann:** data download and cleaning, robustness datasets, EDA fixes (PR #36), extended features (#39), tuning (#24), time windows (#27), robustness (#29).
  - **Josh:** linear, polynomial and regularized models (PR #37), tree and boosting models (#19–#22), model comparison (#25), slides (#31).
  - **Michael:** EDA, neural network (#23), residual analysis (#40), feature importance (#26), case studies (#28), final report (#30).
  - **Aiden** (dropped the class): early EDA figures (PR #38).
- Repo: github.com/yohannsharma/long-live.
