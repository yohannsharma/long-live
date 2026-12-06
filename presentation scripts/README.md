# Presentation scripts: final presentation (pre-recorded)

Scripts to read for the recorded final presentation, with speaker notes and the backup numbers behind every claim. Each file is one section, in presentation order. Each slide in a file has:

- **Slide**: the title and what goes on it (figures are already in `output/figures/`).
- **Say**: the script, written to be read out loud. Read it as is, or put it in your own words.
- **Notes**: definitions, where the numbers come from, and answers to likely questions. Don't read these out.

Anything still waiting on an open issue is marked **`[FILL IN when #NN lands]`** and has a fallback line to use if that work isn't done by recording day. No results are made up. Every number here comes from a table in `output/tables/` or from the README on `main` as of 2026-12-05.

## Length and speakers

The time limit for the presentation isn't written down anywhere in the repo or the proposal. These scripts are sized for about **15 minutes**, at roughly 140 words per minute. If the limit is shorter, cut the slides marked *(optional)* first.

The speaker split below follows who did the work. It's only a suggestion, so swap sections around if you want.

| # | File | Speaker | Slides | About |
|---|---|---|---|---|
| 1 | [01-intro-and-data.md](01-intro-and-data.md) | Yohann | 1–4 | Title, question, data and cleaning, what the EDA showed |
| 2 | [02-setup-and-baselines.md](02-setup-and-baselines.md) | Josh | 5–7 | Train/test split, grouped CV, metrics; linear, polynomial and regularized models |
| 3 | [03-neural-network.md](03-neural-network.md) | Michael | 8 | Neural network |
| 4 | [04-tree-models.md](04-tree-models.md) | Josh | 9–10 | Decision tree, random forest, gradient boosting, XGBoost **(fill in)** |
| 5 | [05-extended-features.md](05-extended-features.md) | Yohann | 11–13 | Region, income, year, interaction; time windows and robustness **(partly fill in)** |
| 6 | [06-model-comparison.md](06-model-comparison.md) | Josh | 14 | All models side by side, and CV vs. test **(add tree rows)** |
| 7 | [07-where-models-miss.md](07-where-models-miss.md) | Michael | 15–18 | Residuals, feature importance, country case studies |
| 8 | [08-conclusion.md](08-conclusion.md) | Michael | 19–21 | Answer to the question, success criteria, limitations, contributions |

Spoken words come to about 2,100 (≈ 15 min). By person: Yohann ≈ 4 min, Josh ≈ 4 min (a bit more once the tree results are in), Michael ≈ 7 min. Michael's share is longest because sections 7–8 cover the analysis and the wrap-up. Hand slide 19 or 21 to someone else to even it out.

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
| 8 | Neural network | Small table: size × decay winner, test RMSE vs. polynomial |
| 9 | Tree models | **Fill in**: tree/forest/boosting/XGBoost results |
| 10 | *(optional)* Can trees predict the future? | **Fill in**: tree predictions in the test years |
| 11 | Adding region, income and year | Ablation table (from `extended_feature_ablation.csv`) |
| 12 | Time windows | **Fill in** (#27) |
| 13 | *(optional)* Robustness datasets | **Fill in** (#29) |
| 14 | Model comparison | Table: test RMSE / R² / CV RMSE for every model |
| 15 | Where the models miss | `output/figures/residuals_rmse_by_group.png` |
| 16 | *(optional)* Why curves help | `output/figures/residuals_vs_predictors.png` |
| 17 | Which indicators matter | `output/figures/feature_importance_permutation.png` |
| 18 | Country case studies | `output/figures/case_studies.png` |
| 19 | Answer to the question | 3 bullets |
| 20 | Did we hit our goals? | Success-criteria scorecard (from the proposal) |
| 21 | Limitations and next steps, contributions | Bullets + who did what |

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
| **Interaction (GDP × education)** | A feature that lets the effect of education depend on how rich a country is. |
