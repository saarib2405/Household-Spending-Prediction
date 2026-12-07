# EXPLICITCOMMENTS.md — Code Comment Standard

**Project:** ASDS 6301 Final Project — Household Spending Regression

## Rules

- Apply this standard each time you write or change an R script.
- Write a comment for the intent of a block, not for the syntax of a line.
- Write a comment for each pipeline invariant: a condition that must be true at that point.
- Write a comment for each contract between scripts: what a script reads and what it writes.
- Start a comment with `WHY:` when the logic depends on domain knowledge or on a non-obvious result.
- Refer to an entry in `DECISIONS.md` or `BUG.md` when one exists, for example `(D06)` or `(B03)`.
- Do not write a comment that only repeats what the code does.
- Keep each comment line to 80 characters or less.
- Use the section headers `# ---- N. Title ----` and `# PART X — Title`.

---

## 1. Script header (required in each script)

- Each script must start with a header.
- The header must give the purpose, the input files, the output files and the packages.

```r
# =============================================================================
# ASDS 6301 Final Project — Household Spending (CE Interview Survey, FMLI 2025 Q3)
# Script 03: Model refinement, model selection, regularization, survey weights
#
# Input : fmli_clean.rds  (from 01_clean_fmli.R)
# Output: tables/cv_comparison.csv, tables/weighted_vs_unweighted.csv, ...
#         final_model.rds
# Packages: sandwich, lmtest, glmnet, survey
# =============================================================================
```

## 2. Intent comments

- Write what the block must do and why it is necessary.

**Good:**

```r
# Each interview covers a 3-month reference period split across two calendar
# quarters, so the 3-month total = PQ + CQ.
d$spend_total <- d$TOTEXPPQ + d$TOTEXPCQ
```

**Bad (do not write this):**

```r
# add TOTEXPPQ and TOTEXPCQ
d$spend_total <- d$TOTEXPPQ + d$TOTEXPCQ
```

## 3. `WHY:` comments for domain logic

- Use `WHY:` when a reader can make an error without the domain fact.

**Good:**

```r
# WHY: FINCBTAX is reported income only. Non-response shows as 0, not NA.
# FINCBTXM is the mean of 5 BLS imputations (D02).
d$income <- d$FINCBTXM
```

```r
# WHY: NUM_AUTO counts cars only; trucks/vans are in NUM_TVAN. VEHQ has
# all owned vehicles (D03).
d$vehicles <- d$VEHQ
```

```r
# WHY: From 2025 data BLS builds replicate weights with Fay's BRR (k = 0.5).
# type = "BRR" makes every SE half the correct value (D10).
des <- svrepdesign(data = d, weights = ~FINLWT21,
                   repweights = "WTREP[0-9]+", type = "Fay", rho = 0.5,
                   combined.weights = TRUE, mse = TRUE)
```

## 4. Pipeline invariant comments

- Write the condition that must be true at this point in the pipeline.
- Add a check (`stopifnot()` or `stop()`) when the condition is easy to test.

**Good:**

```r
# INVARIANT: spend_total > 0 for every household, so log() is safe.
stopifnot(all(d$spend_total > 0))
d$log_spend <- log(d$spend_total)
```

```r
# INVARIANT: same income floor as script 03 (D06). Change both or neither.
d <- d_all[d_all$income >= 1000, ]
```

```r
# INVARIANT: every model in the CV table uses these same folds.
folds <- sample(rep(1:10, length.out = nrow(d)))
```

## 5. Contract comments (between scripts or functions)

- Write what the caller must give and what the function returns.
- Write the side effects, for example files or global objects that the function changes.

**Good:**

```r
# CONTRACT: log_step(df, label)
#   Caller gives: the data frame AFTER a filtering step, and a short label.
#   Returns     : df, unchanged.
#   Side effect : appends one row to the global `excl` data frame.
log_step <- function(df, label) { ... }
```

```r
# CONTRACT: save_png(file, expr)
#   Draws expr in the RStudio Plots pane, then saves it to figures/<file>.
#   Resets par() before and after, so a grid layout cannot leak (B07).
save_png <- function(file, expr, w = 900, h = 650) { ... }
```

```r
# CONTRACT: script 03 reads fmli_clean.rds from script 01.
# It needs the columns log_inc1..log_inc5 and FINCBTX1..FINCBTX5.
```

## 6. Interpretation comments for results

- Write how to read a coefficient or a test when the reading is not obvious.

**Good:**

```r
# In a log-y model, a 1-unit change in x changes spending by
# 100 * (exp(b) - 1) percent. For log_income, b is the elasticity.
pct_effect = 100 * (exp(ct[, 1]) - 1)
```

```r
# Read: |diff_in_se_units| < ~2 for most terms means weighting does not
# change the conclusions.
```

## 7. Comments that are not permitted

- Do not repeat the syntax: `# create a data frame`, `# loop over categories`, `# print the table`.
- Do not leave old code as a comment. Delete it. Git or `BUG.md` keeps the history.
- Do not write a comment that you cannot verify, for example "this is faster".
- Do not write a `TODO` without an entry in `HANDOVER.md` under `Next`.
