# FLOW.md — Execution and Data Flow

**Project:** ASDS 6301 Final Project — Household Spending Regression

## Rules for this file

- Update this file each time an execution path changes.
- Update this file each time a script reads or writes a new file.
- Keep the `Current Modification Target` section correct for the active task.

---

## Current Modification Target

- **File:** none (no code change is active).
- **Active task:** project documentation (governance files).
- **Next code target:**
  - Save scripts 03 and 04 into the project folder.
  - Make the working-directory control the same in all 4 scripts.

---

## Run order

- Run the scripts in this order: 01 → 02 → 03 → 04.
- Run all scripts in the same working directory (the project folder).
- Scripts 02, 03 and 04 each need `fmli_clean.rds` from script 01.
- Scripts 02, 03 and 04 do not need the outputs of each other.
- Script 03 needs `exclusions_log.csv` from script 01.

---

## Execution diagram

```
fmli253.csv  (raw BLS file, read-only)
   |
   v
[01_clean_fmli.R]
   read.csv() -> select 87 columns
   |-- build responses: spend_total, log_spend, spend_<cat>, any_<cat>, log_<cat>
   |-- income = FINCBTXM ; drop income <= 0          --> log_step()  (-9)
   |-- log_income, log_inc1..5
   |-- recode: educ, tenure, sex, urban, region, vehicles(VEHQ), age_c
   |-- complete.cases()                              --> log_step()  (-0)
   |
   +--> fmli_clean.rds   (4,345 rows)  ---------------------+
   +--> fmli_clean.csv                                       |
   +--> exclusions_log.csv  (3 rows)  -----------+          |
                                                 |          |
         +---------------------------------------+----------+----------------+
         |                                       |                           |
         v                                       v                           v
[02_eda_ols_diagnostics.R]          [03_model_selection_weights.R]   [04_two_part_categories.R]
   n = 4,345 (all)                     d = income >= 1000 (n = 4,333)   d = income >= 1000 (n = 4,333)
   PART A  EDA plots                   + appends row to exclusions_log  PART I  descriptives
     -> A1, A2, A3                     PART E  lm linear vs ns(df 2..5)   -> I1
   PART B  boxcox(), m1, m2 (lm)         -> E1, spline_vs_linear.csv    PART J  per category:
     coeftest(HC3), bptest()             -> spline_elasticities.csv        glm(binomial)  part 1
     -> B1, ols_coefficients.csv       PART F  anova() interactions        lm(log y>0)    part 2
   PART C  plot(m2), crPlots(), vif()    step() AIC / BIC                  Duan smearing
     -> C1, C2, C3, vif.csv              -> interaction_tests.csv        -> J1, twopart_*.csv
   PART D  hatvalues, rstudent,        PART G  model.matrix -> glmnet   PART K  elasticities
     cooks.distance, update(m2)          cv.glmnet ridge/lasso/enet       numerical derivative
     -> D1, influential_points.csv       cv_rmse_lm / cv_rmse_glmnet      bootstrap B = 200
     -> sensitivity_drop_infl..csv       (same 10 folds)                -> K1, category_income_
   PART E  fit table                     -> G1, glmnet_coefficients.csv     elasticities.csv
     -> model_fit_summary.csv            -> cv_comparison.csv           PART L  10-fold CV
     -> m2_full_ols.rds                PART H  final lm (BIC terms)       two-part vs log1p
                                         coeftest(HC3)                  -> twopart_vs_log1p.csv
                                         svrepdesign(Fay, rho 0.5)      -> twopart_models.rds
                                         svyglm()
                                         Rubin's rules (5 imputations)
                                         Duan smearing
                                         -> final_model_coefficients.csv
                                         -> weighted_vs_unweighted.csv
                                         -> rubin_income.csv
                                         -> final_model.rds
```

---

## Shared functions (defined again in each script)

- `save_png(file, expr)`: draws in the Plots pane and saves `figures/<file>`. Defined in scripts 02, 03 and 04.
- `log_step(df, label)`: adds a row to `excl`. Defined in script 01 only.
- `fit_row(m, name)`: returns one row of fit statistics. Defined in script 02 only.
- `cv_rmse_lm()` and `cv_rmse_glmnet()`: 10-fold CV RMSE on the log scale. Defined in script 03 only.
- `auc(p, y)`: Mann-Whitney AUC. Defined in script 04 only.
- `shift(df, by)`: moves `log_income` by a small step for numerical elasticities. Defined in script 04 only.

---

## Where it can fail

- **Wrong working directory:** `readRDS("fmli_clean.rds")` fails, or the outputs go to a different folder (B02).
- **Package not installed:** `library()` stops the script. Install `sandwich`, `lmtest`, `car`, `glmnet`, `survey`.
- **`exclusions_log.csv` missing:** script 03 stops at `read.csv("exclusions_log.csv")`. Run script 01 first.
- **Plots pane too small:** `plot.new()` gives the error "figure margins too large". Make the pane larger. The PNG files are not affected.
- **Different R or package version:** CV RMSE can change in the 4th decimal. This is not an error (B06).
- **Income floor changed in one script only:** scripts 03 and 04 use different samples, and the elasticities do not agree.
