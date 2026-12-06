# Presentation scripts: final presentation (pre-recorded)

Scripts to read for the recorded final presentation, with speaker notes and the backup numbers behind every claim. Each file is one section, in presentation order. Each slide in a file has:

- **Slide**: the title and what goes on it (figures are already in `output/figures/`).
- **Say**: the script, written to be read out loud. Read it as is, or put it in your own words.
- **Notes**: definitions, where the numbers come from, and answers to likely questions. Don't read these out.

No results are made up. Every number comes from a table in `output/tables/` on `main` (updated 2026-12-06, after the tree models #19–#22, time windows #27, tuning #24, robustness #29 and SHAP #26 were added). Every planned analysis is now in, so there are no fill-in placeholders left.

## Length and speakers

The time limit for the presentation isn't written down anywhere in the repo or the proposal. With every slide, the spoken text is about 2,600 words, which is **about 18 minutes** at roughly 140 words per minute. Cutting the three *(optional)* slides brings it to about 16.5 minutes. If the limit is shorter, cut those first.

The speaker split below follows who did the work. It's only a suggestion, so swap sections around if you want.

| # | File | Speaker | Slides | About |
|---|---|---|---|---|
| 1 | [01-intro-and-data.md](01-intro-and-data.md) | Yohann | 1–4 | Title, question, data and cleaning, what the EDA showed |
| 2 | [02-setup-and-baselines.md](02-setup-and-baselines.md) | Josh | 5–7 | Train/test split, grouped CV, metrics; linear, polynomial and regularized models |
| 3 | [03-neural-network.md](03-neural-network.md) | Michael | 8 | Neural network |
| 4 | [04-tree-models.md](04-tree-models.md) | Josh | 9–10 | Decision tree, random forest, gradient boosting, XGBoost; is 1.46 too good? |
| 5 | [05-extended-features.md](05-extended-features.md) | Yohann | 11–13 | Region, income, year, interaction; time windows; robustness |
| 6 | [06-model-comparison.md](06-model-comparison.md) | Josh | 14 | All models side by side |
| 7 | [07-where-models-miss.md](07-where-models-miss.md) | Michael | 15–19 | Residuals, permutation importance, SHAP, country case studies |
| 8 | [08-conclusion.md](08-conclusion.md) | Michael | 20–22 | Answer to the question, success criteria, limitations, contributions |

Time per person, all slides: Yohann ≈ 5 min, Josh ≈ 5 min, Michael ≈ 8.5 min. To even it out, hand slide 21 (scorecard) to Josh and slide 22 (limitations) to Yohann. That makes it roughly 6 / 6 / 6.5.

## Slide list (for building the deck, #31)

| Slide | Title | Visual |
|---|---|---|
| 1 | Predicting Life Expectancy Using World Development Indicators | Title, team names, CptS 475 |
| 2 | The question | Research question text + the 4 indicators |
| 3 | The data | Funnel: all WDI countries → 127 countries, 2,409 country-years |
| 4 | What the data looks like | `output/figures/scatter_predictors.png` |
| 5 | How we test the models | Timeline: train 2000–2014 / test 2015–2019, plus grouped CV diagram |
| 6 | Straight lines vs. curves | Small table: OLS, polynomial, ridge, lasso, elastic net |
| 7 | *(optional)* Regularization | Lasso drops secondary enrollment |
| 8 | Neural network | Small table: winner vs. polynomial |
| 9 | Tree models | Table: tree, forest, boosting, XGBoost |
| 10 | Is 1.46 too good to be true? | Table: seen vs. new countries (`tuning_unseen_country_test.csv`) |
| 11 | Adding region, income and year | Ablation table (`extended_feature_ablation.csv`) |
| 12 | Time windows | `output/figures/time_windows_importance.png` + coefficient table |
| 13 | *(optional)* Robustness | `output/figures/robustness_rmse.png` |
| 14 | Model comparison | Table: every model, test RMSE / R² / CV RMSE |
| 15 | Where the models miss | `output/figures/residuals_rmse_by_group.png` |
| 16 | *(optional)* Why curves help | `output/figures/residuals_vs_predictors.png` |
| 17 | Which indicators matter | `output/figures/feature_importance_permutation.png` |
| 18 | A second opinion: SHAP | `output/figures/shap_importance.png` (optional: `shap_dependence_u5_mort.png`) |
| 19 | Country case studies | `output/figures/case_studies.png` |
| 20 | Answer to the question | 3 bullets |
| 21 | Did we hit our goals? | Success-criteria scorecard (from the proposal) |
| 22 | Limitations and next steps, contributions | Bullets + who did what |

## Recording tips

- Record one clip per section, then stitch them together in slide order. Re-recording a single section is easier than redoing the whole thing.
- Keep the slide on screen that matches what you're saying. Each **Slide** line tells you which one.
- Say numbers the way people say them: "two point two years", not "two point two one seven six".
- Pronunciation: **Lesotho** = leh-SOO-too, **Eswatini** = eh-swah-TEE-nee, **Cabo Verde** = KAH-boo VUR-dee.
- Pause for a beat after each "the big takeaway is" line. That's what people will remember.

## Words you'll say (plain English)

| Term | What it means |
|---|---|
| **RMSE** | Root mean squared error: about how many years a model's prediction is off, on average. Big misses count extra. Lower is better. |
| **R²** | The share of the differences in life expectancy that the model explains. 0.90 = 90%. |
| **Residual** | Actual minus predicted. Positive = the model guessed too low; negative = too high. |
| **Grouped cross-validation (CV)** | Split the *countries* into 5 groups. Train on 4 groups, test on the 5th, and rotate. Each model is always graded on countries it has never seen. |
| **Test set** | The years 2015–2019, kept aside until the end. This measures predicting the future. |
| **Polynomial** | Linear regression plus squared terms, so the fitted line can bend. |
| **Regularization (ridge / lasso / elastic net)** | A penalty that shrinks a model's coefficients. Lasso can shrink some all the way to zero, which drops that feature. |
| **Permutation importance** | Shuffle one indicator so it becomes noise, then see how much worse the model gets. A big jump means the model relies on it. |
| **SHAP** | Splits each prediction into how many years each indicator pushed it up or down from the average. Averaging the size of those pushes gives an importance score in years. |
| **Random forest / boosting** | Many decision trees combined: a forest averages them; boosting builds them one after another, each fixing the last one's mistakes. |
| **Interaction (GDP × education)** | A feature that lets the effect of education depend on how rich a country is. |
