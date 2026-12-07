# HANDOVER.md — Session State and Continuity Log

**Project:** ASDS 6301 Final Project — Household Spending Regression (CE Interview Survey, FMLI 2025 Q3)
**Folder:** `C:/Users/saari/Downloads/ASDS-6303-Fnl-Project`

## Rules for this file

- Read this file first at the start of each session.
- Update this file last at the end of each session.
- Add the newest entry at the top. Do not change old entries.
- Use these five sections in each entry: `Done`, `In Progress`, `Broken`, `Next`, `Do Not Touch`.
- Write each item as one short bullet.

---

# Session 01 — 2026-12-06

## Done

- Checked the proposal against the data file `fmli253.csv` (4,354 rows, 782 columns).
- Found that `FINCBTAX` has 311 values at or below 0. The cause is non-response, not real zero income.
- Changed the income variable to `FINCBTXM` (mean of 5 BLS imputations). Only 9 values are at or below 0.
- Changed the vehicle variable to `VEHQ`. `NUM_AUTO` counts cars only and is 0 for 2,214 households.
- Wrote and ran script 01 (cleaning). Output: 4,345 households, no missing values in model variables.
- Wrote and ran script 02 (EDA, OLS, diagnostics). Full model R² is 0.570. Income elasticity is 0.311.
- Found 12 households with income below $1,000. These points control the leverage and the income slope.
- Wrote and ran script 03 (spline, selection, regularization, survey weights, Rubin's rules).
- Set the analysis sample to 4,333 households (income at or above $1,000).
- Selected a natural spline on log income with df = 3. The elasticity goes from 0.24 (10th percentile) to 0.49 (median and above).
- Selected the BIC-stepwise model as the final model. CV RMSE is 0.4625 (user run).
- Set the survey design to Fay's BRR (rho = 0.5). BLS uses this method from 2025 data.
- Wrote and ran script 04 (two-part models for apparel, furnishings, food away from home).
- Two-part models have 10% to 50% lower dollar-scale CV error than `log(y + 1)` OLS.
- Fixed the plot layout error in `save_png()` (script 04). Plot K1 is correct now.
- Made the governance files: `HANDOVER.md`, `DECISIONS.md`, `EXPLICITCOMMENTS.md`, `FLOW.md`, `BUG.md`, `ARCHITECTURE.md`, `CONSTRAINTS.md`.
- Confirmed the folder has 13 figures, 20 tables, 4 model or data `.rds` files and `exclusions_log.csv`.

## In Progress

- Final report write-up. Not started.
- Update of the proposal text. These facts changed:
  - Income at or below 0: 311 → 9 (`FINCBTAX` → `FINCBTXM`).
  - Vehicle variable: `NUM_AUTO` → `VEHQ`.
  - Replicate weights: standard BRR → Fay's BRR.
  - Analysis sample: 4,333 households after the $1,000 income floor.

## Broken

- Code for scripts 03 and 04 is not in the project folder. The only code file is `ASDS-6301-fnl-project-code.R`. It has scripts 01 and 02 only.
- Working directory control is not the same in all scripts:
  - Script 01 uses a full path to the CSV.
  - Scripts 02 and 03 have `setwd()` as a comment.
  - Script 04 calls `setwd()` with the full project path.
- `save_png()` in scripts 02 and 03 does not reset `par()`. A grid layout can stay in the RStudio Plots pane. The PNG files are correct.

## Next

- Save scripts 03 and 04 into the project folder.
- Decide on one code layout: 4 separate scripts (recommended) or 1 combined file.
- Use one RStudio Project in the folder. Remove full paths and `setwd()` calls.
- Run scripts 01 → 02 → 03 → 04 again from a clean R session. Compare the key values with `BUG.md` and this file.
- Write the final report: methods, results, figures, limitations.
- Decide if the `log_income:tenure` interaction goes in the final model or in an "extension" section.

## Do Not Touch

- `fmli253.csv`. This is the raw BLS file. It is read-only.
- `exclusions_log.csv`. Only scripts 01 and 03 write to it.
- The survey design settings: `type = "Fay"`, `rho = 0.5`, `mse = TRUE`.
- The seed: `set.seed(6301)`.
- The income floor of $1,000 in scripts 03 and 04. If you change it, change it in both scripts.
