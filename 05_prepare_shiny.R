# =============================================================================
# ASDS 6301 Final Project — Household Spending (CE Interview Survey, FMLI 2025 Q3)
# Script 05: Build the small model bundle that the Shiny app uses
#
# Input : final_model.rds (from script 03), fmli_clean.rds (from script 01)
# Output: shiny_app/model_bundle.rds
#
# WHY a bundle instead of shipping final_model.rds?
#   final_model.rds stores the full data and QR matrix (~0.8 MB) and the app
#   only needs the formula terms, factor levels and coefficients (a few KB).
#   No household-level data goes into the deployed app.
# =============================================================================

library(splines)   # the terms object contains ns(); needed to rebuild it

m <- readRDS("final_model.rds")
d <- readRDS("fmli_clean.rds")
d <- d[d$income >= 1000, ]          # INVARIANT: same sample as script 03 (D06)

bundle <- list(
  terms     = delete.response(terms(m)),   # keeps the spline knots (predvars)
  xlevels   = m$xlevels,
  contrasts = m$contrasts,
  coef      = coef(m),
  smear     = mean(exp(residuals(m))),     # Duan smearing factor (D13)
  cv_rmse   = 0.4625,                      # 10-fold CV RMSE, script 03
  adj_r2    = summary(m)$adj.r.squared,
  n         = nobs(m),
  income_q  = quantile(d$income, c(0.01, 0.5, 0.99)),
  built     = Sys.Date()
)

dir.create("shiny_app", showWarnings = FALSE)
saveRDS(bundle, "shiny_app/model_bundle.rds")

# Check: the bundle must reproduce predict(m) exactly
mf <- model.frame(bundle$terms, d[1:50, ], xlev = bundle$xlevels)
X  <- model.matrix(bundle$terms, mf, contrasts.arg = bundle$contrasts)
stopifnot(isTRUE(all.equal(as.vector(X %*% bundle$coef),
                           as.vector(predict(m, d[1:50, ])))))
cat("Saved shiny_app/model_bundle.rds (",
    round(file.size("shiny_app/model_bundle.rds") / 1024, 1), "KB ) — check passed\n")
