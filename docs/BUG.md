# BUG.md — Defect and Feature Log

**Project:** ASDS 6301 Final Project — Household Spending Regression

## Rules for this file

- Add new entries at the bottom. This log is append-only.
- Do not delete or change an old entry. To correct an entry, add a new entry that refers to it.
- Start each entry with a timestamp: `YYYY-MM-DD HH:MM` (America/Chicago).
- Give each entry an ID: `Bnn` for a bug, `Fnn` for a feature.
- Use the correct template for each entry.

### Bug template

- **Symptom:** what the user sees.
- **Repro Steps:** the steps that cause the problem.
- **Root Cause:** why it occurs.
- **Fix:** what changed, and in which file.
- **Verification:** how you confirmed the fix.

### Feature template

- **Goal:** what the feature must do.
- **Scope:** what is included and what is not included.
- **Design:** the method.
- **Steps:** the work items.
- **Status:** `Planned`, `In Progress`, `Done` or `Dropped`.
- **Open Questions:** items that are not decided.

---

## 2026-12-04 17:46 — F01 — Bootstrap the R regression pipeline

- **Goal:** Make a reproducible R pipeline from the raw FMLI file to the report tables and figures.
- **Scope:**
  - Included: cleaning, EDA, OLS, diagnostics, model selection, regularization, survey weights, category models.
  - Not included: other quarters, the MEMI and MTBI files, causal analysis.
- **Design:**
  - 4 scripts, each with one task.
  - Each script reads `fmli_clean.rds` and writes to `figures/` and `tables/`.
- **Steps:**
  - Script 01: cleaning. Done.
  - Script 02: EDA and diagnostics. Done.
  - Script 03: selection, weights, Rubin's rules. Done.
  - Script 04: two-part models. Done.
- **Status:** Done
- **Open Questions:**
  - Keep 4 scripts or make 1 combined file?
  - Add `log_income:tenure` to the final model?

## 2026-12-06 22:58 — B01 — Plots not visible in RStudio

- **Symptom:** Script 02 runs with no error, but the Plots pane shows nothing.
- **Repro Steps:** Run script 02 in RStudio.
- **Root Cause:** `save_png()` opened a `png()` device only. The plots went to files, not to the screen.
- **Fix:** In script 03, `save_png()` evaluates the plot 2 times: one time on the screen and one time in the PNG file.
- **Verification:** The user saw the E1 and G1 plots in the Plots pane.

## 2026-12-06 22:58 — B02 — Outputs written to OneDrive Documents

- **Symptom:** The figures and tables were not in Downloads or Documents.
- **Repro Steps:** Run the scripts in RStudio with the default working directory.
- **Root Cause:** The default working directory was `C:/Users/saari/OneDrive/Documents`.
- **Fix:** The user moved the work to `C:/Users/saari/Downloads/ASDS-6303-Fnl-Project`. Script 04 calls `setwd()` with this path.
- **Verification:** `device_list_dir` shows all 13 figures and 20 tables in the project folder.

## 2026-12-06 23:13 — B03 — Survey-weighted SEs half of the correct value (found before release)

- **Symptom:** The design-based SE for `log_income` was 0.0054. The HC3 SE was 0.0125.
- **Repro Steps:** Use `svrepdesign(type = "BRR")` with the 2025 replicate weights.
- **Root Cause:**
  - From 2025 data, BLS uses Fay's BRR with k = 0.5.
  - The replicate weights are never 0. Standard BRR expects about half of them to be 0.
  - `type = "BRR"` leaves out the factor of 4 in the variance.
- **Fix:** Script 03 uses `type = "Fay", rho = 0.5`. See D10.
- **Verification:** The SE is now 0.0107, which is similar to HC3. The user's run gives the same value.

## 2026-12-06 23:13 — B04 — Rubin's rules used implausible imputed incomes (found before release)

- **Symptom:** The pooled elasticity was 0.299. The single-imputation value was 0.349.
- **Repro Steps:** Pool the 5 imputations with `log(pmax(FINCBTXk, 1))` on the $1,000-floor sample.
- **Root Cause:**
  - 31 households have mean income at or above $1,000, but one imputation below $1,000.
  - These points bring back the leverage problem from script 02.
- **Fix:**
  - Script 03 keeps the households where all 5 imputations are at or above $1,000 (n = 4,302).
  - It compares single and pooled results on the same sample.
- **Verification:** Single 0.361, pooled 0.339, fraction of missing information 0.038.

## 2026-12-06 23:13 — B05 — Duplicate rows in exclusions log (found before release)

- **Symptom:** Each time script 03 runs, it adds the $1,000-floor row again.
- **Repro Steps:** Run script 03 2 times.
- **Root Cause:** The script used `rbind()` without first removing the old row.
- **Fix:** Script 03 removes rows that match `< \$1,000` before it adds the row.
- **Verification:** 2 runs in sequence give 4 rows in `exclusions_log.csv`.

## 2026-12-06 23:20 — B06 — CV RMSE differs from the reference run

- **Symptom:** The user's CV RMSE is different in the 4th decimal (for example, 0.4625 and 0.4627).
- **Repro Steps:** Run script 03 on Windows with glmnet 4.1-10. The reference run used Linux with glmnet 4.1-8.
- **Root Cause:** The R and package versions are different. The fold assignment and the glmnet results change a little.
- **Fix:** No fix is necessary. The rank order of the models is the same. Report the user's values.
- **Verification:** All other tables (weights, Rubin's rules, exclusions) are the same.

## 2026-12-06 23:28 — B07 — Elasticity plot drawn in one cell of a grid

- **Symptom:** In the Plots pane, plot K1 fills only the top-left part of the area.
- **Repro Steps:** Run script 04. Plot J1 sets `par(mfrow = c(2, 3))`. Then plot K1 runs.
- **Root Cause:**
  - `save_png()` did not reset `par()` on the screen device, so the 2×3 grid stayed.
  - A first fix saved and restored `par()`, but it saved the grid that was already stuck there.
- **Fix:**
  - Script 04 calls `graphics.off()` at the start.
  - `save_png()` sets `par(mfrow = c(1, 1))` before each plot and restores `par()` after it.
  - The K1 legend moved, so it does not cover the bars.
- **Verification:** The user's screenshot shows K1 in the full pane.

## 2026-12-06 23:35 — B08 — Scripts 03 and 04 not in project folder

- **Symptom:** The folder has 1 code file. It has scripts 01 and 02 only.
- **Repro Steps:** List the files in `ASDS-6303-Fnl-Project`.
- **Root Cause:** Scripts 03 and 04 ran from RStudio tabs that were not saved in the folder.
- **Fix:** Open. Save the 2 scripts into the project folder.
- **Verification:** Open. Check that 4 scripts (or 1 file with all 4) are in the folder.

## 2026-12-06 23:39 — F02 — Two-part models for spending categories

- **Goal:** Model apparel, furnishings and food away from home, which have many zero values.
- **Scope:**
  - Included: logistic part, log-OLS part, elasticities, bootstrap CIs, CV comparison with `log(y + 1)` OLS.
  - Not included: survey weights in the category models, Tweedie GLM.
- **Design:** See D12.
- **Steps:** Script 04, Parts I to L. Done.
- **Status:** Done
- **Open Questions:**
  - Add survey weights to the category models?
  - The furnishings part-2 R² is only 0.08. Report it as a limitation?
