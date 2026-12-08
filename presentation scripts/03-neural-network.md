# 3. Neural network: Michael (slide 8, about 1 min)

---

## Slide 8: Neural network

**Slide:** A simple diagram: 4 inputs → 2 hidden units → 1 output. Next to it, a small table:

| | Test RMSE | CV RMSE |
|---|---:|---:|
| Polynomial | 2.34 | 2.75 |
| Neural network (2 hidden units) | 2.36 | **2.69** |

Caption: "Bigger networks did worse." (The tree models in the next section, which use 15 features, beat it.)

**Say:**

> Next, a neural network. Think of it as a panel of judges: each hidden unit scores the country its own way, and the network learns how much to trust each one. That lets it bend to follow curves on its own, without us telling it where.
>
> We tried networks from 1 to 8 hidden units, with different amounts of penalty to keep them smooth. The winner was tiny: just 2 hidden units with the strongest penalty. Bigger networks memorized the training countries and did worse on new ones.
>
> On the test years it tied the polynomial, 2.36 years against 2.34. On cross-validation, which tests unseen countries, it was the best of the four-predictor models, at 2.69.
>
> The takeaway: with only four inputs and 1,800 rows, there isn't much left for a neural network to discover that a simple curve hasn't already found.

**Notes:**
- Code: `R/10_neural_network.R`, R package `nnet` (one hidden layer). Inputs and life expectancy are standardized for training; predictions are converted back to years.
- **Hidden unit** = one weighted sum of the inputs, passed through an S-shaped curve. Several S-curves combined can trace a bend.
- **Weight decay** = a penalty on big weights, the same idea as ridge regression. Bigger decay means a smoother, simpler model.
- Grid: size 1, 2, 4, 8 × decay 0.01, 0.1, 0.3, 1, scored by grouped CV (`nn_cv_summary.csv`). Winner: size 2, decay 1, CV RMSE 2.69. Size 8: CV RMSE 2.80–3.21.
- The first grid's best was at the edge (smallest size, biggest decay), so we widened it until the winner had worse options on both sides.
- Neural nets start from random weights, so we train 5 with different seeds and average them. That keeps the result from depending on luck.
- Test: RMSE 2.356, R² 0.888.
