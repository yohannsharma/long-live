# 5. Extended features, time windows, robustness: Yohann (slides 11–13, about 2 min)

---

## Slide 11: Adding region, income and year

**Slide:** Table (OLS, adding one feature group at a time; from `output/tables/extended_feature_ablation.csv`):

| Features | Test RMSE | CV RMSE |
|---|---:|---:|
| 4 predictors only | 2.71 | 3.04 |
| + year | 2.63 | 3.03 |
| + region | 2.68 | 3.01 |
| + income group | 2.66 | 3.06 |
| + GDP × education | 2.48 | 2.91 |
| **All of them ("extended")** | **2.22** | 2.97 |

**Say:**

> When we got peer feedback, one question was: would adding region or income group improve the predictions? So we tested it, along with year and a GDP-times-education interaction.
>
> Each one helps a little on its own. The biggest single gain is the interaction, which lets the effect of education depend on how rich a country is. Put them all together and plain linear regression drops from 2.71 years to 2.22. That's the best test score of any model so far, and it explains 90 percent of the variation.
>
> Region is the one that answers the feedback. At the same GDP, education and child mortality, Sub-Saharan Africa still sits about 3 years lower. So yes, region adds information that our four indicators miss.

**Notes:**
- "Extended" OLS: test RMSE 2.218, R² 0.901, 15 features (`extended_baselines_comparison.csv`). Code: `R/11_extended_baselines.R` (#39).
- Lasso extended: 2.337. Lasso keeps the interaction and drops secondary enrollment itself, plus most dummies; it keeps Sub-Saharan Africa (about −3.2 years vs. East Asia & Pacific), Middle East & North Africa, and lower-middle income.
- **Year** helps the test set (2.71 → 2.63) but not CV (3.04 → 3.03). CV holds out *countries* from the same years, so a time trend has nothing to add there; the test set is *future years*, where it corrects drift. Mean test residual goes from +0.77 (too low) to +0.20.
- **1-year lags** (last year's values) added nothing: 2.218 → 2.211. Last year's numbers are nearly identical to this year's.
- Income group is the World Bank's **current** classification, fixed for each country across 2000–2019.

---

## Slide 12: Time windows

> **Waits on #27.** The proposal plan: refit the best models on four windows (2000–04, 2005–09, 2010–14, 2015–19) and compare coefficients and importance rankings, to see whether the relationships stay stable over time.

**Slide:** `[FILL IN when #27 lands]`: the importance ranking or the key coefficients in each window.

**Say** *(edit the brackets)*:

> We also asked whether these relationships change over time. We refit the models separately on four five-year windows. `[FILL IN: e.g., "Child mortality was the top predictor in every window, but GDP's effect shrank from X to Y."]`

**Notes:**
- `[FILL IN: which model was refit, what changed, what stayed the same]`
- Context only, not model variables: the 2008 financial crisis, the HIV/AIDS treatment rollout in southern Africa (relevant to Lesotho and Eswatini in section 7).

**Fallback if #27 isn't done:** skip the slide. Michael lists it under next steps in section 8.

---

## Slide 13 *(optional)*: Robustness datasets

> **Waits on #29.** Run the best models on the `prim` (primary enrollment, 155 countries), `noedu` (no education, 189) and `gap7` (gaps up to 7 years filled, 147, includes the US) datasets.

**Slide:** `[FILL IN when #29 lands]`: test RMSE on each dataset next to the main dataset.

**Say** *(edit the brackets)*:

> Finally, since our cleaning dropped 89 countries, we checked whether that changed the answer. We reran the best models on bigger versions of the data. `[FILL IN: e.g., "Accuracy was similar, and child mortality and GDP stayed on top."]`

**Notes:**
- What each dataset tests: `noedu` = does the smaller sample cost accuracy? `prim` = how much does the education conclusion depend on which education measure? `gap7` = did the 30% missing-data rule change the conclusions?
- Country counts by income group per dataset: `variant_summary.csv`.

**Fallback if #29 isn't done:** skip the slide. It goes under limitations in section 8.
