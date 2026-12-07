# CONSTRAINTS.md — Hard Rules and Scope Limits

**Project:** ASDS 6301 Final Project — Household Spending Regression

## How to use this file

- Each rule is mandatory.
- `NEVER` means: do not do this.
- `ALWAYS` means: do this each time.
- `ONLY` means: do this in this condition, and in no other condition.
- If a task needs you to break a rule, use the Stop-and-Ask Protocol at the end of this file.

---

## 1. Data integrity and leakage

- NEVER change, overwrite, sort or save `fmli253.csv`.
- ONLY script 01 reads `fmli253.csv`.
- ONLY script 01 defines or recodes variables.
- ALWAYS use `FINCBTXM` as the income variable in the models.
- NEVER use `FINCBTAX` as a predictor. Non-response in this variable shows as 0.
- ALWAYS use `VEHQ` for vehicles. NEVER use `NUM_AUTO` alone.
- NEVER use `FDHOMEPQ` or `FDHOMECQ`. They are 0 for all households in this file.
- ALWAYS calculate 3-month spending as `PQ + CQ`.
- ALWAYS apply the same income floor (`income >= 1000`) in scripts 03 and 04.
- ALWAYS record each row exclusion in `exclusions_log.csv`.
- NEVER use the survey weights or the replicate weights as predictors.
- NEVER combine this file with other quarters. The same household can occur in more than one quarter.
- NEVER use test-fold data to select lambda, to fit a model or to calculate a smearing factor.

## 2. Model and evaluation

- ALWAYS set `set.seed(6301)` before you make folds or bootstrap samples.
- ALWAYS use the same 10 folds for all models in one CV comparison.
- ALWAYS report HC3 robust standard errors for OLS models.
- ALWAYS report HC0 robust standard errors for logistic models.
- ALWAYS set the survey design as `type = "Fay"`, `rho = 0.5`, `mse = TRUE`, `combined.weights = TRUE`.
- NEVER use `type = "BRR"` with 2025 or later CE data.
- ALWAYS use Duan smearing when you convert a log prediction to dollars.
- ALWAYS use the two-part model for a category with more than 10% zero spending.
- NEVER use `log(y + 1)` as the main model for category spending.
- ALWAYS describe the results as associations. NEVER describe them as causal effects.
- ALWAYS report the full-sample model (M2, script 02) as a sensitivity check for the income floor.
- ONLY change the spline df after you add a new entry in `DECISIONS.md`.

## 3. Protected files

- `fmli253.csv`: read-only. Do not change it.
- `exclusions_log.csv`: ONLY scripts 01 and 03 write to it.
- `figures/` and `tables/`: ONLY the scripts write to these folders. Do not edit their files by hand.
- `DECISIONS.md` and `BUG.md`: append only. Do not delete old entries.
- `HANDOVER.md`: add new entries at the top only. Do not change old entries.

## 4. Dependencies

- ONLY use these packages: base R, `MASS`, `splines`, `sandwich`, `lmtest`, `car`, `glmnet`, `survey`.
- NEVER add a package without a new entry in `DECISIONS.md`.
- NEVER call `install.packages()` inside a script. Write the install command as a comment in the script header.
- ALWAYS write the packages of each script in its header.

## 5. Code and run rules

- ALWAYS run the scripts in the order 01 → 02 → 03 → 04.
- ALWAYS run all scripts from the project folder as the working directory.
- ALWAYS follow `EXPLICITCOMMENTS.md` when you write or change code.
- ALWAYS update `FLOW.md` when a script reads or writes a new file.
- ALWAYS update `HANDOVER.md` at the end of each session.

---

## Stop-and-Ask Protocol

- Use this protocol if an instruction needs you to break a rule in this file.
- Step 1: Stop. Do not change files. Do not run code.
- Step 2: Tell the user which rule the instruction breaks. Give the section and the rule.
- Step 3: Tell the user the result if the rule is broken, in 1 or 2 sentences.
- Step 4: Give a different method that obeys the rule, if one exists.
- Step 5: Wait for the user to confirm. Continue ONLY after the user confirms.
- Step 6: After the user confirms, add an entry in `DECISIONS.md` that records the exception.
