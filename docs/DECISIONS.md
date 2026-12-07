# DECISIONS.md — Decision Record

**Project:** ASDS 6301 Final Project — Household Spending Regression

## Rules for this file

- Write one entry for each technical, statistical or package decision.
- Write the entry before you change the code.
- Use these fields in each entry: `Date`, `Status`, `Context`, `Options Considered`, `Choice`, `Reasoning / Trade-offs`.
- In `Options Considered`, write all the options that you did not select.
- Use one of these values for `Status`: `Accepted`, `Superseded`, `Proposed`, `Rejected`.
- Do not delete an old entry. If a decision changes, set `Status` to `Superseded` and add a new entry.

---

## D01 — Response variable and scale

- **Date:** 2026-12-04
- **Status:** Accepted
- **Context:**
  - Each interview covers 3 months. The 3 months fall across 2 calendar quarters.
  - Raw spending has a skewness of 3.25.
- **Options Considered:**
  - Raw `TOTEXPCQ` only (current quarter). Rejected: it does not include the full 3-month period.
  - Raw `TOTEXPPQ + TOTEXPCQ`. Rejected: strong right skew and unequal variance.
  - Box-Cox transform with an estimated lambda. Rejected: lambda is −0.03, so it is almost the same as log.
- **Choice:** `log(TOTEXPPQ + TOTEXPCQ)`.
- **Reasoning / Trade-offs:**
  - All values are above 0 (minimum $194), so log is safe.
  - Skewness after log is −0.07.
  - The Box-Cox 95% interval includes 0.
  - Coefficients become percent effects. This makes interpretation easy.
  - Trade-off: predictions in dollars need a retransformation (see D13).

## D02 — Income variable

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:**
  - `FINCBTAX` is reported income only.
  - If a household does not report income, `FINCBTAX` is 0.
  - BLS imputed income for 1,739 households (40%).
- **Options Considered:**
  - `FINCBTAX`. Rejected: 311 values at or below 0, and most of them come from non-response.
  - `INC_RANK`. Rejected as the main variable: it is a rank, not dollars. It has no elasticity interpretation. Kept for sensitivity checks.
  - `asinh(income)` on all households. Rejected as the main option. Kept for sensitivity checks.
- **Choice:** `FINCBTXM` (mean of the 5 BLS imputations), on the log scale.
- **Reasoning / Trade-offs:**
  - BLS recommends `FINCBTXM` as a single income variable.
  - Only 9 values are at or below 0.
  - Trade-off: the mean of the imputations makes the uncertainty look smaller than it is. D11 controls this.

## D03 — Vehicle variable

- **Date:** 2026-12-04
- **Status:** Accepted
- **Context:** `NUM_AUTO` is 0 for 2,214 households (51%).
- **Options Considered:**
  - `NUM_AUTO`. Rejected: it counts cars only. Trucks and vans are in `NUM_TVAN`.
  - `NUM_AUTO + NUM_TVAN`. Rejected: `VEHQ` gives the total directly.
- **Choice:** `VEHQ`. Use `vehicles_cap = pmin(VEHQ, 4)` in the models.
- **Reasoning / Trade-offs:**
  - `VEHQ` counts all owned vehicles.
  - The cap at 4 stops a small number of households with 5 to 17 vehicles from controlling the slope.

## D04 — Categorical recoding

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** The raw codes make too many small levels.
- **Options Considered:**
  - Raw codes as factors. Rejected: `CUTENURE` code 6 has 4 households, and `EDUC_REF` has 8 levels.
  - Drop the households with suppressed region (`REGION = "C"`, 188 households). Rejected: this removes data without a reason.
- **Choice:**
  - `tenure`: Renter (reference), Owner with mortgage (codes 1 and 3), Owner without mortgage, Other (codes 5 and 6).
  - `educ`: HS or less (reference), Some college/Assoc, Bachelor, Graduate.
  - `region`: South (reference), Northeast, Midwest, West, Suppressed.
- **Reasoning / Trade-offs:**
  - Each level has enough households for a stable estimate.
  - South is the largest region, so it is a stable reference.
  - Trade-off: the "Suppressed" region level has no geographic meaning.

## D05 — Family composition terms

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** `FAM_SIZE` equals adults plus children.
- **Options Considered:**
  - Put `fam_size`, `kids` and `adults` in one model. Rejected: exact collinearity.
  - Put `adults` and `kids` only. Rejected: it gives the same fit with a different parameterization, and the course material uses family size.
- **Choice:** In the full model, use `fam_size`, `kids`, `seniors` and `earners`. Let BIC select.
- **Reasoning / Trade-offs:**
  - BIC keeps `fam_size` and `earners`, and it removes `kids` and `seniors`.
  - Trade-off: VIF for `fam_size` is 6.5. The `kids` coefficient is not stable when `fam_size` is in the model.

## D06 — Income floor

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:**
  - 12 households have income below $1,000 (including $1 and $2).
  - One household has Cook's D = 0.104, which is 5 times the next largest value.
- **Options Considered:**
  - Keep all households. Rejected as the main option: these points make the income slope flatter (0.348 → 0.311).
  - Drop all points with Cook's D > 4/n (247 households). Rejected: too many households. Many are valid.
  - `asinh(income)`. Rejected: it does not fix the problem that these incomes are not plausible.
- **Choice:** For the main analysis, keep households with `income >= 1000`. The result is 4,333 households.
- **Reasoning / Trade-offs:**
  - An annual income below $1,000 is not plausible for a household that spends $1,000 to $10,000 in 3 months.
  - Model M2 in script 02 is the full-sample sensitivity check.
  - Trade-off: the rule is applied in 2 scripts (03 and 04). Keep them the same.

## D07 — Standard errors

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** The Breusch-Pagan test gives p < 2.2e-16.
- **Options Considered:**
  - Classical OLS standard errors. Rejected: they are not valid when the variance is not constant.
  - WLS with an estimated variance function. Rejected: more complex, and the result depends on the model of the variance.
- **Choice:** HC3 robust standard errors for OLS (`sandwich::vcovHC(type = "HC3")`). HC0 for logistic models.
- **Reasoning / Trade-offs:**
  - HC3 performs well when some points have high leverage.
  - Coefficients do not change. Only the standard errors change.

## D08 — Functional form of income

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** The component + residual plot for log income is curved.
- **Options Considered:**
  - Linear log income. Rejected: BIC is about 160 points worse, and the F-test gives p < 2.2e-16.
  - Natural spline with df = 5. Rejected: lowest BIC, but the elasticity curve goes up and down (0.30, 0.50, 0.29, 0.57).
  - Natural spline with df = 2 or 4. Rejected: the BIC values are almost the same as df = 3, and there is no gain.
- **Choice:** `ns(log_income, df = 3)`.
- **Reasoning / Trade-offs:**
  - df = 3 is the simplest spline that shows the curve.
  - The elasticity increases smoothly: 0.24 → 0.36 → 0.48 → 0.49 → 0.49.
  - Trade-off: there is no longer one income coefficient. Report elasticities at income percentiles.

## D09 — Final model selection

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:**
  - Full, AIC-stepwise, BIC-stepwise, lasso and elastic net have almost the same CV RMSE (about 0.4625).
- **Options Considered:**
  - Full model (22 terms). Rejected: more terms with no gain in CV.
  - Lasso at lambda.min. Rejected: same CV, but harder to interpret and no p-values.
  - Lasso at lambda.1se. Rejected: higher CV RMSE (0.4684).
  - Ridge. Rejected: higher CV RMSE (0.4645).
  - BIC-stepwise plus `log_income:tenure`. Not rejected. This is a proposed extension: CV RMSE is 0.4608 and the BIC change is −19.9.
- **Choice:** The BIC-stepwise model: spline income, `fam_size`, `earners`, `age_c`, `educ`, `tenure`, `vehicles_cap`, `region`.
- **Reasoning / Trade-offs:**
  - This is the simplest model with the best CV error.
  - All methods agree, so the result is robust.
  - Trade-off: the model removes `urban` and `sex`. The proposal names `urban`, so the report must explain why it is not in the model.

## D10 — Survey design for replicate weights

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:**
  - The file has 44 replicate weights.
  - No replicate weight is 0. The ratio to `FINLWT21` goes from 0.11 to 3.44.
- **Options Considered:**
  - `type = "BRR"`. Rejected: BLS used standard BRR until 2024 data. With this setting, all standard errors are half of the correct value.
  - Unweighted analysis only. Rejected: the proposal includes a weighted comparison.
- **Choice:** `svrepdesign(type = "Fay", rho = 0.5, mse = TRUE, combined.weights = TRUE)`.
- **Reasoning / Trade-offs:**
  - BLS uses Fay's BRR with k = 0.5 from 2025 data.
  - Variance = 4/44 × the sum of squared replicate differences.
  - Source: https://www.bls.gov/cex/ce-standarderrors.htm
  - The weighted and unweighted coefficients are less than 1.2 standard errors apart, so the conclusions do not change.

## D11 — Uncertainty from imputed income

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** Income is imputed for 40% of households. `FINCBTXM` hides the variation between imputations.
- **Options Considered:**
  - Use `FINCBTXM` only. Rejected as the only analysis: the standard errors are too small.
  - Use Rubin's rules as the main analysis. Rejected: the spline and stepwise steps are difficult to pool.
- **Choice:**
  - Main analysis: `FINCBTXM`.
  - Sensitivity check: Rubin's rules on the linear-income model, with households where all 5 imputations are at or above $1,000 (4,302 households).
- **Reasoning / Trade-offs:**
  - Pooled elasticity is 0.339. With `FINCBTXM` on the same sample, it is 0.361.
  - The fraction of missing information is 0.038. It is small, so the imputation does not change the conclusions.

## D12 — Model for category spending

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** Zero spending: apparel 24%, furnishings 43%, food away from home 12%.
- **Options Considered:**
  - OLS on `log(y + 1)`. Rejected: it puts a spike at 0 in the distribution. It also predicts mean spending 63% to 86% too high.
  - Tobit model. Rejected: the zeros are not censored values. They are real "no purchase" outcomes.
  - Tweedie GLM. Rejected: it is outside the course scope and its coefficients are harder to explain.
- **Choice:** Two-part model:
  - Part 1: logistic regression for any spending.
  - Part 2: OLS on log spending, for spenders only.
- **Reasoning / Trade-offs:**
  - Dollar-scale CV RMSE is 10% to 50% lower than `log(y + 1)` OLS.
  - The mean prediction is within 3% of the actual mean.
  - The elasticity divides into the extensive part (who buys) and the intensive part (how much).
  - Trade-off: the model has 2 parts to report for each category.

## D13 — Retransformation to dollars

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** `exp(predicted log)` gives the median, not the mean.
- **Options Considered:**
  - Naive `exp()`. Rejected: it predicts the mean about 11% too low for total spending.
  - Normal-theory correction `exp(sigma^2 / 2)`. Rejected: the residuals are not normal (excess kurtosis 2.29).
- **Choice:** Duan smearing estimator, `mean(exp(residuals))`.
- **Reasoning / Trade-offs:**
  - It does not need normal residuals.
  - The factor is 1.12 for total spending, 1.59 for apparel, 2.96 for furnishings and 1.46 for food away.

## D14 — Data scope

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** BLS has other quarters and other CE files.
- **Options Considered:**
  - Combine more quarters. Rejected: the same household can be interviewed up to 4 times, so the rows are not independent.
  - Add the MEMI and MTBI files. Rejected: they need joins and they are outside the scope of the proposal.
- **Choice:** Use only the FMLI 2025 Q3 file (`fmli253.csv`).
- **Reasoning / Trade-offs:**
  - 4,333 households is enough for about 20 predictors.
  - Trade-off: the results apply to one quarter only. Seasonal effects are not in the model.

## D15 — Packages

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** The scripts must run on a Windows RStudio installation without many packages.
- **Options Considered:**
  - tidyverse for cleaning. Rejected: it is not necessary, and it adds dependencies.
  - `pROC` for AUC. Rejected: the Mann-Whitney formula is 3 lines of base R.
- **Choice:** Base R, `MASS`, `splines`, `sandwich`, `lmtest`, `car`, `glmnet`, `survey`.
- **Reasoning / Trade-offs:** The packages are few, they are standard, and they install from CRAN.

## D16 — Plot output

- **Date:** 2026-12-06
- **Status:** Accepted
- **Context:** The user must see each plot in RStudio and also have a PNG file for the report.
- **Options Considered:**
  - PNG files only. Rejected: the user could not see the plots.
  - Plots pane only. Rejected: there are no files for the report.
- **Choice:** `save_png()` draws each plot 2 times: one time in the Plots pane and one time in a PNG file.
- **Reasoning / Trade-offs:**
  - The function must reset `par()` before and after each plot (see BUG B07).
  - Trade-off: each plot takes 2 times longer.
