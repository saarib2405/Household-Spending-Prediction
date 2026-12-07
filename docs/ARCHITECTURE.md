# ARCHITECTURE.md — System Map

**Project:** ASDS 6301 Final Project — Household Spending Regression
**Related files:** [FLOW.md](FLOW.md) · [DECISIONS.md](DECISIONS.md) · [CONSTRAINTS.md](CONSTRAINTS.md)

## Rules for this file

- Keep this file to one page.
- Update this file when you add, remove or rename a module.
- For the call order, see `FLOW.md`. Do not copy it here.

---

## Purpose

- Explain the variation in US household spending with multiple linear regression in R.
- Data: BLS Consumer Expenditure Interview Survey, FMLI file, 2025 Q3.
- Main result: the income elasticity of spending, which increases with income.

## Folder layout (actual)

```
ASDS-6303-Fnl-Project/
├── fmli253.csv                  raw data (read-only)
├── 01_clean_fmli.R              cleaning and recoding
├── 02_eda_ols_diagnostics.R     EDA, base OLS, diagnostics
├── 03_model_selection_weights.R spline, selection, weights, Rubin's rules
├── 04_two_part_categories.R     category models
├── fmli_clean.rds / .csv        clean data
├── exclusions_log.csv           sample-size log
├── m2_full_ols.rds              full-sample OLS (script 02)
├── final_model.rds              final model (script 03)
├── twopart_models.rds           category models (script 04)
├── figures/                     13 PNG files
├── tables/                      20 CSV files
└── *.md                         governance files
```

- Note: at this time, scripts 01 and 02 are in one file (`ASDS-6301-fnl-project-code.R`). Scripts 03 and 04 are not in the folder (BUG B08).

## Modules and what each one owns

- **`fmli253.csv`**
  - Owns: the raw data. Do not change it.
- **Script 01 (cleaning)**
  - Owns: all variable definitions and recodes, the first exclusions (income ≤ 0) and `exclusions_log.csv` (created).
  - Writes: `fmli_clean.rds`, `fmli_clean.csv`, `exclusions_log.csv`.
- **Script 02 (diagnostics)**
  - Owns: the full-sample model M2, the assumption checks and the influence analysis.
  - Writes: figures A1–D1, 6 tables, `m2_full_ols.rds`.
- **Script 03 (selection and weights)**
  - Owns: the $1,000 income floor (also used in script 04), the spline choice, the final model, the survey design and Rubin's rules.
  - Writes: figures E1 and G1, 8 tables, `final_model.rds`. Appends 1 row to `exclusions_log.csv`.
- **Script 04 (categories)**
  - Owns: the two-part models, the category elasticities and the CV comparison with `log(y + 1)`.
  - Writes: figures I1, J1 and K1, 6 tables, `twopart_models.rds`.
- **`figures/` and `tables/`**
  - Owns: nothing. All files are made again when a script runs. Do not edit them by hand.

## Trust and leakage boundaries

- **Raw input boundary:**
  - Only script 01 reads `fmli253.csv`.
  - All other scripts read `fmli_clean.rds`.
- **Variable definition boundary:**
  - Only script 01 defines variables.
  - Scripts 02–04 must not recode the variables again.
- **Sample boundary:**
  - The $1,000 floor is applied in scripts 03 and 04 with the same rule.
  - Script 02 uses all 4,345 households as a sensitivity check.
- **CV boundary:**
  - In script 03, all models use the same 10 folds.
  - The glmnet lambda is selected inside each training fold (nested CV), so the test fold does not affect the lambda.
  - In script 04, the logistic and log-OLS models and the Duan smearing factor are fitted on the training folds only.
- **Weight boundary:**
  - `FINLWT21` and `WTREP01–44` are used only in `svrepdesign()`.
  - They are not predictors.
- **Imputation boundary:**
  - The main models use `FINCBTXM`.
  - `FINCBTX1–5` are used only for Rubin's rules (script 03, Part H3).

## Packages

- Base R, `MASS`, `splines`, `sandwich`, `lmtest`, `car`, `glmnet`, `survey`.
- Do not add a package without a new entry in `DECISIONS.md` (see `CONSTRAINTS.md`).
