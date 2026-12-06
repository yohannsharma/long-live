# 5. Extended features, time windows, robustness: Yohann (slides 11–13, about 3 min)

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
> Each one helps a little on its own. The biggest single gain is the interaction, which lets the effect of education depend on how rich a country is. Put them all together and plain linear regression drops from 2.71 years to 2.22. That's the best of the linear models, and it explains 90 percent of the variation. These are the same 15 features the tree models use.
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

**Slide:** `output/figures/time_windows_importance.png`, plus this small table (standardized OLS coefficient, `time_windows_coefficients.csv`):

| | 2000–04 | 2005–09 | 2010–14 | 2015–19 |
|---|---:|---:|---:|---:|
| Under-5 mortality | −0.76 | −0.78 | −0.69 | −0.64 |
| GDP per capita (log) | 0.26 | 0.32 | 0.41 | 0.47 |

**Say:**

> We also asked whether these relationships change over time. So we refit the models separately on four five-year windows, from 2000 to 2019.
>
> Child mortality is the top predictor in every window, but it matters less over time. In the tree models its importance roughly halves. As child deaths fell worldwide, countries became more alike on it, so it separates them less.
>
> GDP picks up the slack. Its effect nearly doubles, from 0.26 to 0.47 on a standardized scale. By the late 2010s, income explains more of the remaining gaps between countries than child survival does.

**Notes:**
- Code: `R/19_time_windows.R` (#27). Refits OLS extended, random forest and XGBoost inside each window and scores them with the same 5 country-grouped folds.
- **Standardized coefficient** = how many standard deviations life expectancy moves when the indicator moves one standard deviation. It lets you compare indicators measured in different units.
- Importance (rise in CV RMSE when shuffled), 2000–04 → 2015–19:
  - Under-5 mortality: OLS 6.61 → 4.59; forest 10.12 → 5.49; XGBoost 9.30 → 5.34.
  - GDP per capita: OLS 1.22 → 2.38; forest 0.92 → 1.31; XGBoost 0.94 → 1.37.
- **The trees' edge fades over time.** CV RMSE in 2000–04: XGBoost 2.48 vs. OLS 3.10. In 2015–19: OLS 2.41 vs. XGBoost 2.67 and forest 2.79. The spread of life expectancy shrinks (SD 9.0 → 7.0 years), so there's less curve for the trees to exploit.
- Secondary enrollment stays minor and adds nothing to the trees after 2005. Its small negative OLS coefficient comes from overlapping with GDP and child mortality; it is not evidence that school lowers life expectancy.
- Caveats: each window has only 575–627 rows, so differences of a few tenths of a year are noise. 2015–19 is the test period; here it's only used to describe change, not to pick models.
- Context only, not model variables: the HIV/AIDS treatment rollout in southern Africa (Lesotho, Eswatini in section 7), the 2008 financial crisis.

---

## Slide 13 *(optional)*: Robustness: does the cleaning change the answer?

**Slide:** `output/figures/robustness_rmse.png`.

**Say:**

> Last, our cleaning dropped 89 countries, so we checked whether that changed the answer. We reran the three best models on bigger versions of the data: one with primary instead of secondary enrollment, one with no education indicator, and one where longer gaps were filled in.
>
> The conclusions held every time. Child mortality was number one and GDP number two in all 15 combinations, and the tree models beat linear regression on every dataset.
>
> Two other findings. Dropping the education indicator barely mattered, because GDP and child mortality already carry what it adds. And the countries our cleaning dropped turn out to be harder to predict, so our error numbers are on the optimistic side for the whole world.

**Notes:**
- Code: `R/21_robustness.R` (#29). Hyperparameters were tuned on the main dataset only.
- Test RMSE (CV in brackets):

  | Dataset | Countries | OLS ext | Forest | XGBoost |
  |---|---:|---:|---:|---:|
  | main | 127 | 2.22 (2.97) | 1.46 (2.60) | 1.52 (2.46) |
  | main, no education | 127 | 2.36 (3.05) | 1.46 (2.61) | 1.54 (2.56) |
  | prim (primary enrollment) | 155 | 2.52 (3.02) | 1.70 (2.63) | 1.70 (2.51) |
  | noedu (no education) | 189 | 2.55 (3.08) | 2.05 (2.84) | 1.87 (2.86) |
  | gap7 (gaps ≤ 7 yrs filled) | 147 | 2.46 (3.06) | 1.66 (2.60) | 1.74 (2.48) |

- **"main, no education"** separates "more countries" from "no education indicator". Same 127 countries, minus enrollment: forest 1.46 → 1.46. So noedu's higher error comes from the 62 extra countries, not from losing education.
- **gap7** brings back 20 countries including the US. CV barely moves, so the 30% missing-data rule didn't change the conclusions.
- **US** (gap7 and noedu, where it's in training): every model predicts 2015–2019 too high, by 0.7–2.6 years (actual 78.6). Same direction as the case study in section 7.
