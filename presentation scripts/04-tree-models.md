# 4. Tree models: Josh (slides 9–10, about 1.5 min)

> **This section waits on #19–#22** (decision tree, random forest, gradient boosting, XGBoost). Nothing in it is a result yet. Fill in the brackets from the tree scripts' output, or use the fallback at the bottom if they aren't done by recording day.

---

## Slide 9: Tree models

**Slide:** Table, the same format as slide 6:

| Model | Test RMSE (years) | R² | CV RMSE |
|---|---:|---:|---:|
| Decision tree | `[FILL IN]` | `[FILL IN]` | `[FILL IN]` |
| Random forest | `[FILL IN]` | `[FILL IN]` | `[FILL IN]` |
| Gradient boosting | `[FILL IN]` | `[FILL IN]` | `[FILL IN]` |
| XGBoost | `[FILL IN]` | `[FILL IN]` | `[FILL IN]` |

**Say** *(edit the bracketed parts)*:

> Next, tree-based models. A decision tree predicts by asking a series of yes-or-no questions, like "is child mortality below 20?". A random forest averages hundreds of trees. Gradient boosting and XGBoost build trees one after another, with each new tree fixing the last one's mistakes.
>
> Trees handle curves and interactions automatically, so we expected them to do well. `[FILL IN: best tree model]` got a test error of `[FILL IN]` years, `[better than / about the same as / worse than]` the polynomial's 2.34.

**Notes:**
- Recommended features for the trees (README, #39): the extended set without lags. That's the 4 predictors + region and income dummies + year + the GDP × education interaction.
- Tuning to mention, once known (#24): tree depth, `mtry` (features tried at each split), number of trees, learning rate.
- `[FILL IN: tuned settings for each model]`

---

## Slide 10 *(optional)*: Can trees predict the future?

**Slide:** `[FILL IN when #19–#22 land]`: the mean residual of the best tree model in the test years, or a predicted-vs-actual plot.

**Say** *(only if the results back it up)*:

> One thing we watched for: trees can't predict outside the range they were trained on. Life expectancy kept rising after 2014, so a tree can't follow that trend into the test years the way a linear model with a year term can. `[FILL IN: did the trees under-predict 2015–2019? by how much on average?]`

**Notes:**
- This is a **hypothesis from the EDA**, not a result yet. The test years average 74.1 years vs. 70.9 in training. If the best tree's mean test residual is clearly positive (it predicts too low), that supports it. If not, drop this slide.
- For comparison: the 4-predictor OLS under-predicts the test years by +0.77 on average, and OLS extended (with year) by +0.20.

---

### Fallback if the tree models aren't done

Skip slides 9 and 10 and say this at the start of section 6 instead:

> We also planned decision trees, random forests and boosting, but they weren't finished in time for this recording, so the comparison you'll see covers the regression models and the neural network.
