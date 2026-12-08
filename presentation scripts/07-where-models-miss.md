# 7. Where the models miss and what matters: Michael (slides 15–19, about 4.5 min)

---

## Slide 15: Where the models miss

**Slide:** `output/figures/residuals_rmse_by_group.png` (test RMSE by income group and region for OLS, polynomial and OLS extended).

**Say:**

> One error number for the whole world hides a lot, so we broke the errors down by income group and region.
>
> Two different fixes show up. The curved models, polynomial and the neural net, help most where the straight line is worst. In Sub-Saharan Africa, error drops from 3.6 years to 2.7.
>
> The extended features fix something else: bias. Every four-predictor model guesses the Middle East and North Africa about 2.5 years too low, every time. That's not random noise; something about the region is missing. Adding region and year shrinks that to under a year, and the error there drops from about 3 years to 2.
>
> That answers the second piece of peer feedback, about where each model works best. Curves fix the shape. Region and year fix the bias. Since they fix different problems, a model that does both should do best. The tree models are exactly that, curved and with region and year, and they do have the lowest errors. Though as Josh showed, on brand-new countries their lead is small.

**Notes:**
- **Residual** = actual − predicted. Positive = the model guessed too low. The **mean residual** of a group shows which way the model leans there; **RMSE** shows how big the misses are.
- Source: `residuals_by_group.csv` (every model × group), code `R/12_residuals.R` (#40).
- Sub-Saharan Africa: OLS 3.60, polynomial 2.68, neural net 2.84, OLS extended 2.93. The extended model is still a straight line, so it doesn't fix this one.
- Middle East, North Africa, Afghanistan & Pakistan: mean residual OLS +2.48 → OLS extended +0.87; RMSE 2.96 → 2.03.
- **Catch:** the curved models do *worse* for the 11 low-income countries (OLS 1.98 → polynomial 2.56, neural net 2.92). The bend they learn at the bottom over-corrects.
- All 4-predictor models under-predict the test years overall (+0.55 to +0.77), because life expectancy kept rising and they don't know the year. OLS extended: +0.20. Random forest +0.20, XGBoost +0.17 (from `R/22_shap.R`), so the trees don't fall far behind the trend after all.
- This figure covers the regression models and the neural net (#40 was done before the trees). The trees' group-level errors weren't broken down.

---

## Slide 16 *(optional)*: Why curves help

**Slide:** `output/figures/residuals_vs_predictors.png`.

**Say:**

> This shows the same thing from another angle: the errors plotted against each predictor. If a model fits well, the line stays flat on zero. Straight-line regression curves away for low child mortality: it guesses rich, healthy countries about 3 years too low. The polynomial's line is much flatter.

**Notes:**
- A smoothed residual line that bends means the model's shape is wrong in that range.
- The neural net over-predicts below about $1,000 GDP per capita, the same low-income over-correction as on slide 15.

---

## Slide 17: Which indicators matter

**Slide:** `output/figures/feature_importance_permutation.png`, plus a small text callout for the trees (the figure doesn't include them): "Random forest / XGBoost: under-5 mortality 7.1 / 6.7, GDP 2.2 / 2.1, population 0.8 / 0.7, region 0.4 / 0.5".

**Say:**

> Now the second half of our question: which indicators matter most?
>
> We used permutation importance. Take one indicator, shuffle it randomly so it's basically noise, and see how much worse the model gets. It's like benching a player to see how much the team misses them.
>
> The top two are the same in every model. Under-5 mortality is number one by a mile: shuffle it and the error goes up by 4 to 7 years. GDP per capita is a clear second. After that it depends on the model: region for linear regression, population for the tree models. Education comes after those.
>
> Two warnings. Education looks small partly because it moves with GDP and child mortality, so when we shuffle it the model leans on the others. That means "not much extra on top of the others", not "doesn't matter". And year looks useless here only because shuffling within 2015 to 2019 barely changes anything. Its real job was lifting the whole test period.

**Notes:**
- **Permutation importance**: shuffle one indicator across the 2015–2019 test rows, predict again, record the rise in test RMSE. 30 shuffles, averaged. Code `R/13_feature_importance.R` (#26).
- Rise in test RMSE (years), `feature_importance_permutation.csv`:

  | Indicator | OLS ext | Polynomial | Lasso ext | Neural net |
  |---|---:|---:|---:|---:|
  | Under-5 mortality | 3.86 | 7.39 | 3.71 | 6.28 |
  | GDP per capita | 2.38 | 0.98 | 2.08 | 1.59 |
  | Region | 1.15 | — | 0.65 | — |
  | Secondary enrollment | 0.65 | 0.31 | 0.49 | 0.07 |
  | Income group | 0.07 | — | 0.03 | — |
  | Population | 0.04 | 0.15 | 0.06 | 0.19 |
  | Year | ~0.01 | — | ~0.01 | — |

  ("—" = that model doesn't use the indicator.)
- Region and income dummies are shuffled together, so every row still has exactly one region. When GDP or education is shuffled, the GDP × education interaction is rebuilt from the shuffled values.
- **"Isn't child mortality kind of the same thing as life expectancy?"** Partly: child deaths pull life expectancy at birth down directly. The proposal planned a check without it if it dominated; that wasn't run. Put it under next steps if asked.
- The figure shows the four models from #26 (done before the trees). For the trees, `robustness_importance.csv` (main rows, same method, 10 shuffles) gives: random forest under-5 mortality 7.15, GDP 2.16, population 0.80, region 0.42, education 0.17; XGBoost 6.70, 2.06, 0.68, 0.51, 0.13.

---

## Slide 18: A second opinion: SHAP

**Slide:** `output/figures/shap_importance.png`. Optional extra: `output/figures/shap_dependence_u5_mort.png`.

**Say:**

> We wanted a second, independent method to confirm the ranking, so for the two best tree models we used SHAP.
>
> SHAP splits each prediction into pieces. For every country and year, it says how many years each indicator pushed the prediction up or down from the average. Average the size of those pushes and you get an importance score in years.
>
> Same answer. Under-5 mortality moves a typical prediction by over 5 years, GDP by about 1.4, and everything else by under a year. Two different methods, same top two.
>
> And SHAP catches something shuffling couldn't: year. Shuffling year inside 2015 to 2019 does nothing, but SHAP shows year lifting almost every test prediction by about half a year, because the trees learned that later years mean longer lives.

**Notes:**
- Code: `R/22_shap.R` (#26). Exact TreeSHAP on the 581 test rows: the `treeshap` package for the forest, XGBoost's built-in `predcontrib` for XGBoost. Check built into the script: average prediction + SHAP values = each prediction, exactly.
- **SHAP** comes from game theory (Shapley values): treat the indicators as players on a team and split the prediction fairly between them, including every order they could have joined in. You don't need to explain the math.
- Mean |SHAP| (years), `shap_importance.csv`:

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

- The top 4 by permutation importance for the trees (mortality, GDP, population, region) are also the top 4 by SHAP, apart from year. Year is the one disagreement, and it's explained above: permutation measures what changes **within** the test years, SHAP measures the push **relative to the training average**.
- Year's SHAP value is positive in 97% of test rows (mean +0.44), so it really is a lift, not just movement.
- **Dependence plot** (optional): each dot is one test country-year. Low child mortality (2–5 per 1,000) adds about 8 years, and above about 30 the push turns negative, reaching −15 at the highest values. It's the curve from the very first scatterplot, learned by the forest.
- Region dummies are summed within each row before taking the absolute value, so "region" is one concept, like in permutation importance.

---

## Slide 19: Country case studies

**Slide:** `output/figures/case_studies.png` (actual vs. predicted, 2000–2019, six countries).

**Say:**

> Last, we looked at the countries the models get most wrong, to figure out why.
>
> Lesotho and Eswatini are predicted about 6 years too high, in every single year. Both have some of the world's highest HIV rates. HIV kills adults, but our health indicator is child mortality, so the models can't see it.
>
> Russia is the same story: about 5 years too high, because adult mortality, especially among men, is high even though child mortality is low. And the United States, which wasn't in our training data, comes out about 3 to 4 years too high for a country with its income.
>
> The misses go the other way too. Costa Rica lives about 80 years on roughly 13 thousand dollars per person, about 4 years longer than the models expect. Cabo Verde gets pulled down by the Sub-Saharan Africa label even though it's far healthier than the regional average.
>
> The big lesson: these misses happen every year, not just once. They aren't data glitches. They're built-in features of each country that our indicators can't see, mostly adult health.

**Notes:**
- Code `R/14_case_studies.R` (#28). Shaded years (2015–2019) are true predictions; earlier years are in-sample fits. Models shown: polynomial (best 4-predictor model) and OLS extended (best linear model). The trees aren't in this figure. In the gap7 and noedu robustness datasets, where the US *is* in training, every model still predicts it too high (by 0.7–2.6 years), and the trees miss by less because they've seen the US's earlier years (`robustness_usa.csv`).
- Mean test residual (actual − predicted), polynomial / OLS extended (`case_study_summary.csv`):
  - United States: −3.3 / −3.9 (2019: 78.8 years at about $61K)
  - Lesotho: −6.2 / −6.0 (in-sample 2000–2014: about −8.4)
  - Eswatini: −6.0 / −6.0 (in-sample: −7.4 / −8.3)
  - Russia: −5.7 / −5.0 (2019: 73.1 years at about $9.9K; in-sample −8.3 / −7.5)
  - Cabo Verde: +2.7 / +6.5 (the extended model's worst miss: the region dummy costs about 3 years)
  - Costa Rica: +4.3 / +4.0 (2019: 80.3 years at about $12.9K)
- **Don't say "rich Russia" or "middle-income Costa Rica".** The World Bank's current classification puts both in "high income", so describe them by GDP per capita instead.
- US possible reasons, if asked: overdoses, obesity, gun deaths, car accidents. Context only; we didn't model these.
- **Outlier cross-check:** only 3 of the 21 flagged life-expectancy outliers are in our main data (Myanmar 2008–09 cyclone, Syria 2012), all in training years, and none of them is among the big misses. So the big misses aren't caused by bad data.
