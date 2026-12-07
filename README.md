# Household Spending — CE Interview Survey (FMLI 2025 Q3)

ASDS 6301 final project, UT Arlington. This project models how U.S. households' 3-month spending depends on income and household characteristics, using the BLS Consumer Expenditure Interview Survey public-use microdata (FMLI file, 2025 Q3, 4,354 consumer units).

**Live app:** [Household Spending Predictor](https://connect.posit.cloud/saarib2405/content/01a252c8-7c2e-14cd-74dc-09af3ea5342d). Enter a household's details to get its predicted total spending, plus apparel, furnishings and food-away-from-home spending.

## Key results

- **Sample:** 4,333 households after dropping income ≤ $0 (9) and income below $1,000 (12 implausible, high-leverage points).
- **Transform:** Box-Cox λ ≈ 0, so spending is modeled on the log scale.
- **Income effect is not constant.** A natural spline in log income (df = 3) beats a linear term by about 160 BIC points. The income elasticity of spending rises from **0.24** at the 10th income percentile to about **0.49** from the median up.
- **Final model:** BIC-stepwise spline model (income spline, family size, earners, age, education, housing tenure, vehicles, region). 10-fold CV RMSE is 0.4625 on the log scale, so a typical prediction is within a factor of about 1.6 in dollars. R² for the full linear model is 0.58.
- **Robustness:** HC3 robust SEs; survey weights (Fay's BRR, 44 replicates) change the income coefficient by under 1 SE; Rubin's rules over the 5 BLS income imputations give an elasticity of 0.34.
- **Spending categories (two-part models):** a logistic part for *any* spending plus OLS on log amount for spenders. On the dollar scale this cuts CV error by 10–50% compared with OLS on log(y + 1). The income elasticities of apparel (0.41), furnishings (0.44) and food away from home (0.40) are all close to that of total spending (0.41).

## Repository layout

| Path | What it is |
|---|---|
| `ASDS-6301-fnl-project-code.R` | Full analysis: script 01 (cleaning) → 02 (EDA, OLS, diagnostics) → 03 (splines, selection, lasso, survey weights, imputation) → 04 (two-part category models) |
| `app/` | The deployed Shiny app (`app.R`) and the two saved models it uses |
| `figures/` | Plots written by the analysis code |
| `tables/` | Result tables written by the analysis code |
| `fmli253.csv` | Raw BLS FMLI file (2025 Q3) |
| `fmli_clean.csv`, `fmli_clean.rds` | Cleaned analysis data (output of script 01) |
| `final_model.rds`, `twopart_models.rds`, `m2_full_ols.rds` | Saved models |
| `exclusions_log.csv` | Rows removed at each cleaning step |
| `docs/` | Working notes: decisions, data issues, design and session log |

## How to run

**Analysis.** Open the repo folder as an RStudio Project, then run `ASDS-6301-fnl-project-code.R` top to bottom. It writes `figures/`, `tables/` and the `.rds` files.

```r
install.packages(c("sandwich", "lmtest", "car", "glmnet", "survey"))
```

**App.** It needs only the files in `app/`, not the dataset.

```r
install.packages(c("shiny", "bslib"))
shiny::runApp("app")
```

## Data

U.S. Bureau of Labor Statistics, Consumer Expenditure Surveys, Public Use Microdata: <https://www.bls.gov/cex/pumd.htm>. Standard-error method: <https://www.bls.gov/cex/ce-standarderrors.htm>.

## Author

Syed Saarib Rasheed — MS Applied Statistics & Data Science, UT Arlington
