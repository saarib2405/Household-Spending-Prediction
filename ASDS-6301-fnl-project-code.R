# =============================================================================
# HOW TO RUN THIS FILE
#   1. Put this file, fmli253.csv and all outputs in ONE project folder.
#   2. Best: open that folder as an RStudio Project (File > New Project >
#      Existing Directory). Then the working directory is set for you.
#      Or: uncomment the setwd() line below and point it at the folder.
#   3. Run the whole file (Ctrl+Shift+S). Scripts 01 -> 02 -> 03 -> 04 run
#      in order and write figures/, tables/ and .rds files to this folder.
#   Packages: install.packages(c("sandwich", "lmtest", "car", "glmnet", "survey"))
# =============================================================================

# setwd("C:/Users/saari/Downloads/ASDS-6303-Fnl-Project")

# Stop early with a clear message if the working directory is wrong.
if (!file.exists("fmli253.csv")) {
  stop("fmli253.csv not found in ", getwd(),
       "\nSet the working directory to the project folder (see HOW TO RUN).")
}

# =============================================================================
# ASDS 6301 Final Project — Household Spending (CE Interview Survey, FMLI 2025 Q3)
# Script 01: Cleaning and recoding
#
# Input : fmli253.csv  (BLS CE PUMD, 4,354 consumer units x 782 columns)
# Output: fmli_clean.rds  (analysis-ready data frame, factors preserved)
#         fmli_clean.csv  (same data, for anyone not using R)
#         exclusions_log.csv (how many rows each step removed)
#
# Uses base R only, so there are no packages to install.
# =============================================================================

# ---- 0. Settings ------------------------------------------------------------
in_file  <- "fmli253.csv"      # raw BLS file, in the project folder
out_rds  <- "fmli_clean.rds"
out_csv  <- "fmli_clean.csv"
out_log  <- "exclusions_log.csv"

# ---- 1. Read only the columns we need ---------------------------------------
raw <- read.csv(in_file, stringsAsFactors = FALSE, na.strings = c("", "NA", "."))
cat("Raw file:", nrow(raw), "rows x", ncol(raw), "columns\n")

wt_cols  <- sprintf("WTREP%02d", 1:44)
inc_imp  <- paste0("FINCBTX", 1:5)            # 5 multiply-imputed income values

keep <- c(
  # identifiers / design
  "NEWID", "CUID", "QINTRVMO", "FINLWT21", wt_cols,
  # spending (previous + current quarter pairs)
  "TOTEXPPQ", "TOTEXPCQ", "APPARPQ", "APPARCQ",
  "HOUSEQPQ", "HOUSEQCQ", "FDAWAYPQ", "FDAWAYCQ",
  # income
  "FINCBTAX", "FINCBTXM", inc_imp, "FINCBTXI", "FINCBT_X", "INC_RANK",
  # household characteristics
  "FAM_SIZE", "PERSLT18", "PERSOT64", "NO_EARNR",
  "AGE_REF", "AGE_REF_", "EDUC_REF", "HIGH_EDU", "SEX_REF",
  "CUTENURE", "VEHQ", "NUM_AUTO", "NUM_TVAN", "BLS_URBN", "REGION"
)
missing_cols <- setdiff(keep, names(raw))
if (length(missing_cols)) stop("Columns not found: ", paste(missing_cols, collapse = ", "))
d <- raw[, keep]
rm(raw)

# Exclusion log: every step that drops rows records itself here
excl <- data.frame(step = "Raw file", n_remaining = nrow(d), n_dropped = NA)
log_step <- function(df, label) {
  prev <- excl$n_remaining[nrow(excl)]
  excl <<- rbind(excl, data.frame(step = label, n_remaining = nrow(df),
                                  n_dropped = prev - nrow(df)))
  df
}

# ---- 2. Response variables --------------------------------------------------
# Each interview covers a 3-month reference period split across two calendar
# quarters, so the 3-month total = PQ + CQ.
d$spend_total   <- d$TOTEXPPQ + d$TOTEXPCQ
d$spend_apparel <- d$APPARPQ  + d$APPARCQ
d$spend_furnish <- d$HOUSEQPQ + d$HOUSEQCQ
d$spend_fdaway  <- d$FDAWAYPQ + d$FDAWAYCQ

d$log_spend <- log(d$spend_total)             # total is > 0 for every unit

# Category responses for the two-part model:
#   part 1 = any spending (0/1) -> logistic regression
#   part 2 = log spending among spenders -> OLS
for (v in c("apparel", "furnish", "fdaway")) {
  amt <- d[[paste0("spend_", v)]]
  d[[paste0("any_", v)]] <- as.integer(amt > 0)
  d[[paste0("log_", v)]] <- ifelse(amt > 0, log(amt), NA)
}

# ---- 3. Income --------------------------------------------------------------
# FINCBTAX is REPORTED income only: households that didn't report income are 0.
# BLS fills these in with multiple imputation (FINCBTX1-5); FINCBTXM is the
# mean of the 5 imputations and is BLS's recommended single income variable.
# FINCBTXI = imputation indicator (100 = fully reported, otherwise imputed).
d$income       <- d$FINCBTXM
d$inc_imputed  <- as.integer(d$FINCBTXI != 100)
d$inc_topcoded <- as.integer(d$FINCBT_X == "T")

cat("\nIncome <= 0 using FINCBTAX (reported):", sum(d$FINCBTAX <= 0),
    "\nIncome <= 0 using FINCBTXM (imputed): ", sum(d$FINCBTXM <= 0), "\n")

# Main analysis needs log income, so keep positive income only.
# (Sensitivity check later: refit on all rows with asinh(income) or INC_RANK.)
d <- d[d$income > 0, ]
d <- log_step(d, "Drop income <= 0 (FINCBTXM)")

d$log_income <- log(d$income)
for (k in 1:5) d[[paste0("log_inc", k)]] <- log(pmax(d[[inc_imp[k]]], 1))  # for Rubin's rules (optional)

# ---- 4. Household characteristics ------------------------------------------
# Age: topcoded at 88 (flag AGE_REF_ == "T"). Center at 50 before squaring
# so age and age^2 aren't badly collinear.
d$age          <- d$AGE_REF
d$age_topcoded <- as.integer(d$AGE_REF_ == "T")
d$age_c        <- d$AGE_REF - 50
d$age_c2       <- d$age_c^2

# Education of reference person (CE codes):
#  0 never attended, 10 grades 1-8, 11 grades 9-12 no diploma, 12 HS grad,
#  13 some college, 14 associate's, 15 bachelor's, 16 master's/prof/doctorate
d$educ <- cut(d$EDUC_REF, breaks = c(-Inf, 12, 14, 15, Inf),
              labels = c("HS or less", "Some college/Assoc", "Bachelor", "Graduate"))

# Housing tenure (CE codes):
#  1 owner w/ mortgage, 2 owner w/o mortgage, 3 owner mortgage not reported,
#  4 renter, 5 occupied without cash rent, 6 student housing
d$tenure <- factor(
  ifelse(d$CUTENURE %in% c(1, 3), "Owner, mortgage",
         ifelse(d$CUTENURE == 2,          "Owner, no mortgage",
                ifelse(d$CUTENURE == 4,          "Renter", "Other"))),
  levels = c("Renter", "Owner, mortgage", "Owner, no mortgage", "Other"))

d$sex   <- factor(d$SEX_REF, levels = 1:2, labels = c("Male", "Female"))
d$urban <- factor(d$BLS_URBN, levels = 1:2, labels = c("Urban", "Rural"))

# REGION: "C" = suppressed by BLS for confidentiality. Kept as its own level
# so those households aren't silently dropped.
d$region <- factor(d$REGION, levels = c("1", "2", "3", "4", "C"),
                   labels = c("Northeast", "Midwest", "South", "West", "Suppressed"))
d$region <- relevel(d$region, ref = "South")   # largest group as reference

# Vehicles: use VEHQ (all owned vehicles). NUM_AUTO is cars only and misses
# trucks/vans (NUM_TVAN), which is why it's 0 for half the file.
d$vehicles <- d$VEHQ
d$vehicles_cap <- pmin(d$VEHQ, 4)               # 4+ grouped; a handful own 5-17

# Family composition. FAM_SIZE = adults + kids, so don't put FAM_SIZE,
# PERSLT18 and an adults count in the same model (exact collinearity).
d$fam_size  <- d$FAM_SIZE
d$kids      <- d$PERSLT18
d$seniors   <- d$PERSOT64
d$earners   <- d$NO_EARNR
d$adults    <- d$FAM_SIZE - d$PERSLT18

# ---- 5. Final checks --------------------------------------------------------
model_vars <- c("log_spend", "log_income", "fam_size", "kids", "seniors",
                "earners", "age_c", "educ", "tenure", "sex", "urban",
                "region", "vehicles", "FINLWT21")
na_counts <- colSums(is.na(d[, model_vars]))
if (any(na_counts > 0)) print(na_counts[na_counts > 0]) else cat("\nNo missing values in model variables.\n")

d <- d[complete.cases(d[, model_vars]), ]
d <- log_step(d, "Drop missing in model variables")

# ---- 6. Quick sanity summaries ---------------------------------------------
cat("\nFinal analysis sample:", nrow(d), "consumer units\n\n")
print(summary(d[, c("spend_total", "income", "age", "fam_size", "vehicles")]))
cat("\nSkewness of spending, raw vs log:\n")
skew <- function(x) mean((x - mean(x))^3) / sd(x)^3
print(round(c(raw = skew(d$spend_total), log = skew(d$log_spend)), 2))
for (f in c("educ", "tenure", "sex", "urban", "region")) {
  cat("\n", f, ":\n", sep = ""); print(table(d[[f]]))
}
cat("\nShare with zero spending by category:\n")
print(round(1 - colMeans(d[, c("any_apparel", "any_furnish", "any_fdaway")]), 3))
cat("\nIncome imputed:", sum(d$inc_imputed), " | Income topcoded:", sum(d$inc_topcoded),
    " | Age topcoded:", sum(d$age_topcoded), "\n")
cat("Correlation, log_spend vs log_income:", round(cor(d$log_spend, d$log_income), 3), "\n")

print(excl)

# ---- 7. Save ----------------------------------------------------------------
drop_raw <- c("TOTEXPPQ", "TOTEXPCQ", "APPARPQ", "APPARCQ", "HOUSEQPQ",
              "HOUSEQCQ", "FDAWAYPQ", "FDAWAYCQ")
d <- d[, setdiff(names(d), drop_raw)]
saveRDS(d, out_rds)
write.csv(d, out_csv, row.names = FALSE)
write.csv(excl, out_log, row.names = FALSE)
cat("\nSaved:", out_rds, "|", out_csv, "|", out_log, "\n")





# =============================================================================
# ASDS 6301 Final Project — Household Spending (CE Interview Survey, FMLI 2025 Q3)
# Script 02: EDA, base OLS model, and diagnostics
#
# Input : fmli_clean.rds  (from 01_clean_fmli.R)
# Output: figures/*.png              plots for the report
#         tables/ols_coefficients.csv   coefficients with HC3 robust SEs
#         tables/influential_points.csv flagged households
#         tables/model_fit_summary.csv  fit stats for M1/M2/M3
#         m2_full_ols.rds               fitted full model (reused in script 03)
#
# Packages: sandwich, lmtest, car  (MASS and splines come with R)
#   install.packages(c("sandwich", "lmtest", "car"))
# =============================================================================

library(sandwich)   # HC3 robust covariance
library(lmtest)     # coeftest(), bptest()
library(car)        # vif(), crPlots()
library(MASS)       # boxcox()

# setwd("C:/Users/saari/path/to/project")   # folder that holds fmli_clean.rds
d <- readRDS("fmli_clean.rds")
dir.create("figures", showWarnings = FALSE)
dir.create("tables",  showWarnings = FALSE)
n <- nrow(d)
cat("Loaded", n, "consumer units\n")

save_png <- function(file, expr, w = 900, h = 650) {
  png(file.path("figures", file), width = w, height = h, res = 110)
  on.exit(dev.off())
  expr
}

# =============================================================================
# PART A — Exploratory analysis
# =============================================================================

# A1. Response: raw vs log spending ------------------------------------------
save_png("A1_spending_raw_vs_log.png", {
  par(mfrow = c(1, 2))
  hist(d$spend_total / 1000, breaks = 60, col = "grey80", border = "white",
       main = "Total spending (3 months)", xlab = "Thousand $")
  hist(d$log_spend, breaks = 50, col = "steelblue", border = "white",
       main = "log(Total spending)", xlab = "log $")
})

# A2. Main relationship: log spending vs log income ---------------------------
save_png("A2_logspend_vs_logincome.png", {
  plot(d$log_income, d$log_spend, pch = 16, cex = 0.4,
       col = adjustcolor("steelblue", 0.35),
       xlab = "log(family income before taxes, imputed mean)",
       ylab = "log(total 3-month spending)",
       main = "Spending vs income (log-log)")
  abline(lm(log_spend ~ log_income, data = d), col = "darkorange", lwd = 2)
  lines(lowess(d$log_income, d$log_spend, f = 0.3), col = "black", lwd = 2, lty = 2)
  legend("topleft", c("Linear fit", "LOWESS"), col = c("darkorange", "black"),
         lty = c(1, 2), lwd = 2, bty = "n")
})
# Check: if LOWESS bends away from the line at the low end, that's the
# very-low-income households (some report ~$1). Revisit in Part D.

# A3. Log spending by categorical predictors -----------------------------------
save_png("A3_boxplots_factors.png", {
  par(mfrow = c(2, 2), mar = c(7, 4, 3, 1))
  boxplot(log_spend ~ tenure, d, las = 2, col = "grey85", main = "Housing tenure", xlab = "")
  boxplot(log_spend ~ educ,   d, las = 2, col = "grey85", main = "Education", xlab = "")
  boxplot(log_spend ~ region, d, las = 2, col = "grey85", main = "Region", xlab = "")
  boxplot(log_spend ~ vehicles_cap, d, col = "grey85", main = "Vehicles (4 = 4+)", xlab = "")
}, w = 1000, h = 850)

# A4. Correlations among numeric predictors ----------------------------------
num_vars <- c("log_spend", "log_income", "fam_size", "kids", "seniors",
              "earners", "age", "vehicles_cap")
cor_mat <- round(cor(d[, num_vars]), 2)
print(cor_mat)
write.csv(cor_mat, "tables/correlation_matrix.csv")
# Expect fam_size ~ kids and fam_size ~ earners to be fairly high, and age
# ~ seniors as well. VIF in Part C tells us whether it actually matters.

# =============================================================================
# PART B — Models
# =============================================================================

# B1. Is log the right transformation? Box-Cox on raw spending ---------------
# lambda near 0 => log is justified.
save_png("B1_boxcox.png", {
  bc <- boxcox(spend_total ~ log_income + fam_size + age_c + tenure, data = d,
               lambda = seq(-0.5, 0.5, 0.01))
  title("Box-Cox profile likelihood")
})
bc_fit <- boxcox(spend_total ~ log_income + fam_size + age_c + tenure, data = d,
                 lambda = seq(-0.5, 0.5, 0.01), plotit = FALSE)
lambda_hat <- bc_fit$x[which.max(bc_fit$y)]
cat("\nBox-Cox lambda-hat:", lambda_hat, "\n")

# B2. M1 — simple: income only ------------------------------------------------
m1 <- lm(log_spend ~ log_income, data = d)

# B3. M2 — full model ----------------------------------------------------------
# fam_size and kids together = effect of an extra adult (fam_size) and the
# extra effect of that person being a child (kids). Don't add 'adults' too.
f_full <- log_spend ~ log_income + fam_size + kids + seniors + earners +
  age_c + age_c2 + educ + sex + tenure + vehicles_cap + urban + region
m2 <- lm(f_full, data = d)
summary(m2)

# B4. Robust (HC3) standard errors --------------------------------------------
# Spending variance usually grows with income, so test for it, and report
# HC3 SEs either way.
bp <- bptest(m2)
print(bp)
ct <- coeftest(m2, vcov = vcovHC(m2, type = "HC3"))
print(ct)

coef_tab <- data.frame(
  term       = rownames(ct),
  estimate   = ct[, 1],
  se_ols     = sqrt(diag(vcov(m2))),
  se_hc3     = ct[, 2],
  t_hc3      = ct[, 3],
  p_hc3      = ct[, 4],
  # In a log-y model, a 1-unit change in x (or a factor level vs reference)
  # changes spending by 100*(exp(b)-1) percent. For log_income the
  # coefficient itself is the income elasticity.
  pct_effect = 100 * (exp(ct[, 1]) - 1),
  row.names  = NULL
)
coef_tab[, -1] <- round(coef_tab[, -1], 4)
write.csv(coef_tab, "tables/ols_coefficients.csv", row.names = FALSE)

b_inc <- coef(m2)["log_income"]
cat(sprintf("\nIncome elasticity of spending: %.3f  (a 10%% rise in income -> %.1f%% more spending)\n",
            b_inc, 100 * (1.10^b_inc - 1)))

# B5. Nested comparison: does the full model beat income alone? ---------------
print(anova(m1, m2))

# =============================================================================
# PART C — Assumption checks
# =============================================================================

# C1. Standard 4-panel residual plots ------------------------------------------
save_png("C1_residual_panels.png", { par(mfrow = c(2, 2)); plot(m2) }, w = 1000, h = 900)

# C2. Residuals vs log income (heteroskedasticity / curvature) ----------------
save_png("C2_resid_vs_logincome.png", {
  plot(d$log_income, rstandard(m2), pch = 16, cex = 0.4,
       col = adjustcolor("grey30", 0.4),
       xlab = "log income", ylab = "Standardized residual",
       main = "Residuals vs log income")
  abline(h = c(-3, 0, 3), lty = c(2, 1, 2), col = c("red", "black", "red"))
  lines(lowess(d$log_income, rstandard(m2)), col = "darkorange", lwd = 2)
})

# C3. Component + residual plots (linearity of numeric predictors) ------------
save_png("C3_crplots.png", {
  crPlots(m2, terms = ~ log_income + age_c + fam_size + vehicles_cap,
          layout = c(2, 2), main = "Component + residual plots")
}, w = 1000, h = 900)

# C4. Multicollinearity -------------------------------------------------------
# car::vif gives GVIF for factors; compare GVIF^(1/(2*Df)) to ~sqrt(5)=2.2.
# age_c and age_c2 will show moderate VIF by construction — that's expected.
vifs <- vif(m2)
print(round(vifs, 2))
write.csv(round(vifs, 3), "tables/vif.csv")

# C5. Normality of residuals --------------------------------------------------
# With n > 4000, formal tests (Shapiro caps at 5000) reject for tiny
# departures, so judge from the QQ plot. Report skewness/kurtosis.
r <- rstandard(m2)
cat("\nResidual skewness:", round(mean(r^3), 3),
    " | excess kurtosis:", round(mean(r^4) - 3, 3), "\n")

# =============================================================================
# PART D — Influential observations
# =============================================================================
p   <- length(coef(m2))
inf <- data.frame(
  NEWID       = d$NEWID,
  income      = d$income,
  spend_total = d$spend_total,
  leverage    = hatvalues(m2),
  stud_resid  = rstudent(m2),
  cooks_d     = cooks.distance(m2)
)
inf$hi_lev  <- inf$leverage   > 2 * p / n
inf$outlier <- abs(inf$stud_resid) > 3
inf$hi_cook <- inf$cooks_d    > 4 / n

cat("\nHigh leverage:", sum(inf$hi_lev),
    "| |studentized resid| > 3:", sum(inf$outlier),
    "| Cook's D > 4/n:", sum(inf$hi_cook), "\n")

flagged <- inf[inf$hi_cook, ]
flagged <- flagged[order(-flagged$cooks_d), ]
write.csv(flagged, "tables/influential_points.csv", row.names = FALSE)
cat("\nTop 10 by Cook's distance:\n")
print(head(flagged, 10), row.names = FALSE)

save_png("D1_influence.png", {
  influencePlot(m2, main = "Influence plot (bubble size = Cook's D)")
})

# D2. Does dropping influential points change the story? ----------------------
# Sensitivity check only — keep the full sample as the main result unless a
# point is a clear data error.
m2_noinf <- update(m2, data = d[!inf$hi_cook, ])
cmp <- data.frame(
  full        = round(coef(m2), 4),
  no_influent = round(coef(m2_noinf), 4)
)
cmp$pct_change <- round(100 * (cmp$no_influent - cmp$full) / abs(cmp$full), 1)
print(cmp)
write.csv(cmp, "tables/sensitivity_drop_influential.csv")

# D3. Very low incomes — the likely source of the left-tail leverage ----------
cat("\nHouseholds with income < $1,000:", sum(d$income < 1000), "\n")
m3 <- update(m2, data = d[d$income >= 1000, ])
cat("Income elasticity, all:", round(coef(m2)["log_income"], 3),
    " | income >= $1,000:", round(coef(m3)["log_income"], 3), "\n")

# =============================================================================
# PART E — Fit summary + save
# =============================================================================
fit_row <- function(m, name) {
  s <- summary(m)
  data.frame(model = name, n = nobs(m), k = length(coef(m)) - 1,
             r2 = round(s$r.squared, 4), adj_r2 = round(s$adj.r.squared, 4),
             sigma = round(s$sigma, 4), AIC = round(AIC(m), 1), BIC = round(BIC(m), 1))
}
fit_tab <- rbind(fit_row(m1, "M1: log income only"),
                 fit_row(m2, "M2: full"),
                 fit_row(m3, "M3: full, income >= $1k"))
print(fit_tab)
write.csv(fit_tab, "tables/model_fit_summary.csv", row.names = FALSE)

saveRDS(m2, "m2_full_ols.rds")
cat("\nDone. Figures in ./figures, tables in ./tables\n")




# =============================================================================
# ASDS 6301 Final Project — Household Spending (CE Interview Survey, FMLI 2025 Q3)
# Script 03: Model refinement, model selection, regularization, survey weights
#
# Input : fmli_clean.rds  (from 01_clean_fmli.R)
# Output: figures/E*–H*.png
#         tables/spline_vs_linear.csv, tables/interaction_tests.csv,
#         tables/cv_comparison.csv, tables/glmnet_coefficients.csv,
#         tables/weighted_vs_unweighted.csv, tables/rubin_income.csv,
#         tables/final_model_coefficients.csv
#         final_model.rds
#
# Packages: sandwich, lmtest, glmnet, survey   (splines comes with R)
#   install.packages(c("glmnet", "survey"))
# =============================================================================

library(splines)    # ns()
library(sandwich)
library(lmtest)
library(glmnet)     # ridge / lasso / elastic net
library(survey)     # replicate-weight design

# setwd("C:/Users/saari/path/to/project")
d_all <- readRDS("fmli_clean.rds")
dir.create("figures", showWarnings = FALSE)
dir.create("tables",  showWarnings = FALSE)
set.seed(6301)

save_png <- function(file, expr, w = 900, h = 650) {
  expr_sub <- substitute(expr)
  eval(expr_sub, parent.frame())                       # show in Plots pane
  png(file.path("figures", file), width = w, height = h, res = 110)
  on.exit(dev.off())
  eval(expr_sub, parent.frame())                       # save to file
}

# =============================================================================
# PART E — Analysis sample + income functional form
# =============================================================================

# E0. Income floor ------------------------------------------------------------
# Script 02 showed 12 households with income < $1,000 (incl. $1 and $2)
# dominate leverage/Cook's D and flatten the income slope. These are
# implausible annual incomes for households spending $1K-$10K a quarter, so
# the main analysis excludes them; script 02's M2 is the full-sample check.
d <- d_all[d_all$income >= 1000, ]
cat("Main analysis sample:", nrow(d), "(dropped", nrow(d_all) - nrow(d),
    "with income < $1,000)\n")
excl <- read.csv("exclusions_log.csv")
excl <- excl[!grepl("< \\$1,000", excl$step), ]   # so re-running doesn't add duplicate rows
excl <- rbind(excl, data.frame(step = "Drop income < $1,000 (implausible, high leverage)",
                               n_remaining = nrow(d), n_dropped = nrow(d_all) - nrow(d)))
write.csv(excl, "exclusions_log.csv", row.names = FALSE)

# Base covariates (everything except income)
covs <- "fam_size + kids + seniors + earners + age_c + age_c2 + educ + sex +
         tenure + vehicles_cap + urban + region"

# E1. Linear vs spline in log income ------------------------------------------
# The component+residual plot bent upward at high income. Natural cubic
# splines let the slope change; compare df = 2..5 by AIC/BIC and F-test.
f_lin <- as.formula(paste("log_spend ~ log_income +", covs))
m_lin <- lm(f_lin, data = d)

spl_fits <- lapply(2:5, function(k)
  lm(as.formula(paste0("log_spend ~ ns(log_income, df = ", k, ") + ", covs)), data = d))
names(spl_fits) <- paste0("ns_df", 2:5)

spl_tab <- data.frame(
  model  = c("linear", names(spl_fits)),
  adj_r2 = round(c(summary(m_lin)$adj.r.squared,
                   sapply(spl_fits, function(m) summary(m)$adj.r.squared)), 4),
  AIC    = round(c(AIC(m_lin), sapply(spl_fits, AIC)), 1),
  BIC    = round(c(BIC(m_lin), sapply(spl_fits, BIC)), 1)
)
print(spl_tab)
write.csv(spl_tab, "tables/spline_vs_linear.csv", row.names = FALSE)

# Nested F-test: linear is nested in ns(df=3) (ns spans linear functions)
print(anova(m_lin, spl_fits$ns_df3))

# Choosing df: every spline beats linear by ~150+ BIC points, but df 3-5 are
# within ~4 BIC points of each other (no real difference). df = 5 gives a
# wiggly, non-monotone elasticity curve (overfitting income heaping), while
# df = 3 gives a smooth one. Use df = 3: simplest spline that captures the
# curvature. (Print the df = 5 elasticities yourself to see the wiggle.)
cat("Spline df with lowest BIC:", (2:5)[which.min(sapply(spl_fits, BIC))], "\n")
best_df <- 3
cat("Spline df used:", best_df, "\n")
inc_term <- paste0("ns(log_income, df = ", best_df, ")")

# E2. Plot: fitted income effect, linear vs spline ----------------------------
save_png("E1_income_linear_vs_spline.png", {
  grid_inc <- seq(quantile(d$log_income, 0.005), quantile(d$log_income, 0.995), length.out = 200)
  nd <- d[rep(1, 200), ]                 # hold other covariates at row 1 values
  nd$log_income <- grid_inc
  m_spl <- spl_fits[[paste0("ns_df", best_df)]]
  p_lin <- predict(m_lin, nd); p_spl <- predict(m_spl, nd)
  p_lin <- p_lin - mean(p_lin); p_spl <- p_spl - mean(p_spl)   # center for comparison
  plot(grid_inc, p_spl, type = "l", lwd = 2, col = "steelblue",
       xlab = "log income", ylab = "Partial effect on log spending (centered)",
       main = "Income effect: linear vs natural spline")
  lines(grid_inc, p_lin, lwd = 2, lty = 2, col = "darkorange")
  suppressWarnings(rug(d$log_income, col = adjustcolor("grey40", 0.2)))
  legend("topleft", c(paste0("Spline (df = ", best_df, ")"), "Linear"),
         col = c("steelblue", "darkorange"), lty = c(1, 2), lwd = 2, bty = "n")
})

# Local elasticity (slope of the spline) at income percentiles — easy to report
m_spl <- spl_fits[[paste0("ns_df", best_df)]]
pct <- c(0.10, 0.25, 0.50, 0.75, 0.90)
el <- sapply(quantile(d$log_income, pct), function(x0) {
  nd <- d[c(1, 1), ]; nd$log_income <- c(x0 - 0.01, x0 + 0.01)
  diff(predict(m_spl, nd)) / 0.02
})
el_tab <- data.frame(percentile = paste0(100 * pct, "th"),
                     income = round(exp(quantile(d$log_income, pct))),
                     elasticity = round(el, 3))
cat("\nLocal income elasticity from the spline model:\n"); print(el_tab, row.names = FALSE)
write.csv(el_tab, "tables/spline_elasticities.csv", row.names = FALSE)

# =============================================================================
# PART F — Interactions + selection
# =============================================================================

# F1. Theory-driven interactions (test each against the spline model) ---------
#   Does the income effect differ by tenure? by education? Does family size
#   matter more for renters?
base_f <- paste("log_spend ~", inc_term, "+", covs)
m_base <- lm(as.formula(base_f), data = d)
ints <- c("log_income:tenure", "log_income:educ", "fam_size:tenure", "log_income:urban")
int_tab <- do.call(rbind, lapply(ints, function(term) {
  m_int <- update(m_base, as.formula(paste(". ~ . +", term)))
  a <- anova(m_base, m_int)
  data.frame(interaction = term, df = a$Df[2], F = round(a$F[2], 2),
             p = signif(a$`Pr(>F)`[2], 3), dBIC = round(BIC(m_int) - BIC(m_base), 1))
}))
print(int_tab)   # dBIC < 0 means BIC prefers adding it
write.csv(int_tab, "tables/interaction_tests.csv", row.names = FALSE)

# F2. Stepwise selection by AIC and BIC ---------------------------------------
# step() treats each factor and the ns() block as single terms.
m_step_aic <- step(m_base, direction = "both", trace = 0)
m_step_bic <- step(m_base, direction = "both", trace = 0, k = log(nrow(d)))
cat("\nAIC-stepwise keeps:\n"); print(attr(terms(m_step_aic), "term.labels"))
cat("\nBIC-stepwise keeps:\n"); print(attr(terms(m_step_bic), "term.labels"))
cat("\nBIC drops:", paste(setdiff(attr(terms(m_base), "term.labels"),
                                  attr(terms(m_step_bic), "term.labels")), collapse = ", "), "\n")

# =============================================================================
# PART G — Regularization + 10-fold CV comparison
# =============================================================================

# G1. Design matrix for glmnet (same terms as the spline base model) ----------
X <- model.matrix(as.formula(base_f), data = d)[, -1]   # drop intercept column
y <- d$log_spend
folds <- sample(rep(1:10, length.out = nrow(d)))         # same folds for every model

cv_ridge <- cv.glmnet(X, y, alpha = 0,   foldid = folds)
cv_lasso <- cv.glmnet(X, y, alpha = 1,   foldid = folds)
cv_enet  <- cv.glmnet(X, y, alpha = 0.5, foldid = folds)

save_png("G1_lasso_cv_and_path.png", {
  par(mfrow = c(1, 2))
  plot(cv_lasso); title("Lasso: 10-fold CV error", line = 2.5)
  plot(cv_lasso$glmnet.fit, xvar = "lambda", label = TRUE)
  abline(v = log(c(cv_lasso$lambda.min, cv_lasso$lambda.1se)), lty = 2)
  title("Lasso coefficient paths", line = 2.5)
}, w = 1200, h = 600)

glm_coef <- data.frame(
  term        = rownames(coef(cv_lasso)),
  ridge_min   = round(as.vector(coef(cv_ridge, s = "lambda.min")), 4),
  lasso_min   = round(as.vector(coef(cv_lasso, s = "lambda.min")), 4),
  lasso_1se   = round(as.vector(coef(cv_lasso, s = "lambda.1se")), 4),
  enet_min    = round(as.vector(coef(cv_enet,  s = "lambda.min")), 4)
)
print(glm_coef)
write.csv(glm_coef, "tables/glmnet_coefficients.csv", row.names = FALSE)
cat("Lasso (1se) sets to zero:",
    paste(glm_coef$term[glm_coef$lasso_1se == 0], collapse = ", "), "\n")

# G2. One CV table for every candidate (same folds) ---------------------------
cv_rmse_lm <- function(formula) {
  pred <- numeric(nrow(d))
  for (k in 1:10) {
    fit <- lm(formula, data = d[folds != k, ])
    pred[folds == k] <- predict(fit, d[folds == k, ])
  }
  sqrt(mean((y - pred)^2))
}
cv_rmse_glmnet <- function(alpha, s) {
  pred <- numeric(nrow(d))
  for (k in 1:10) {
    tr <- folds != k
    fit <- cv.glmnet(X[tr, ], y[tr], alpha = alpha, nfolds = 10)  # inner CV picks lambda
    pred[!tr] <- predict(fit, X[!tr, ], s = s)
  }
  sqrt(mean((y - pred)^2))
}

cv_tab <- data.frame(
  model = c("M1: log income only", "Full, linear income", "Full, spline income",
            "Stepwise AIC", "Stepwise BIC", "Stepwise BIC + log_income:tenure",
            "Ridge (lambda.min)", "Lasso (lambda.min)", "Lasso (lambda.1se)", "Elastic net 0.5"),
  n_terms = c(1, length(coef(m_lin)) - 1, length(coef(m_base)) - 1,
              length(coef(m_step_aic)) - 1, length(coef(m_step_bic)) - 1,
              length(coef(m_step_bic)) - 1 + 3,
              ncol(X), sum(glm_coef$lasso_min[-1] != 0), sum(glm_coef$lasso_1se[-1] != 0),
              sum(glm_coef$enet_min[-1] != 0)),
  cv_rmse = c(cv_rmse_lm(log_spend ~ log_income), cv_rmse_lm(f_lin),
              cv_rmse_lm(as.formula(base_f)),
              cv_rmse_lm(formula(m_step_aic)), cv_rmse_lm(formula(m_step_bic)),
              cv_rmse_lm(update(formula(m_step_bic), . ~ . + log_income:tenure)),
              cv_rmse_glmnet(0, "lambda.min"), cv_rmse_glmnet(1, "lambda.min"),
              cv_rmse_glmnet(1, "lambda.1se"), cv_rmse_glmnet(0.5, "lambda.min"))
)
cv_tab$cv_rmse <- round(cv_tab$cv_rmse, 4)
# On the log scale, RMSE 0.47 means a typical prediction is off by a factor
# of about exp(0.47) = 1.6 in dollars.
cv_tab$typical_error_factor <- round(exp(cv_tab$cv_rmse), 3)
print(cv_tab)
write.csv(cv_tab, "tables/cv_comparison.csv", row.names = FALSE)

# =============================================================================
# PART H — Final model, survey weights, imputed income
# =============================================================================

# H1. Final model = BIC-stepwise spline model (simplest model within noise of
# the best CV RMSE). Check the CV table: if another model wins clearly,
# swap it in here.
final_f <- formula(m_step_bic)
m_final <- lm(final_f, data = d)
ct_final <- coeftest(m_final, vcov = vcovHC(m_final, type = "HC3"))
print(ct_final)
fin_tab <- data.frame(term = rownames(ct_final), estimate = ct_final[, 1],
                      se_hc3 = ct_final[, 2], p_hc3 = ct_final[, 4],
                      pct_effect = 100 * (exp(ct_final[, 1]) - 1), row.names = NULL)
fin_tab[, -1] <- round(fin_tab[, -1], 4)
write.csv(fin_tab, "tables/final_model_coefficients.csv", row.names = FALSE)

# H2. Survey-weighted version -------------------------------------------------
# CE has 44 replicate weights. Starting with 2025 data, BLS builds them with
# Fay's BRR (k = 0.5): every replicate weight is positive (check: none are 0
# in this file, unlike standard BRR where half are 0).
# Variance = 4/44 * sum((theta_r - theta)^2)  -> type = "Fay", rho = 0.5.
# Using type = "BRR" here would understate every SE by half.
# Source: https://www.bls.gov/cex/ce-standarderrors.htm
des <- svrepdesign(data = d, weights = ~FINLWT21,
                   repweights = "WTREP[0-9]+", type = "Fay", rho = 0.5,
                   combined.weights = TRUE, mse = TRUE)
m_w <- svyglm(final_f, design = des)

# Compare on a linear-income version too, so the income term is ONE number
f_lin_final <- update(final_f, as.formula(paste(". ~ . -", inc_term, "+ log_income")))
m_u_lin <- lm(f_lin_final, data = d)
m_w_lin <- svyglm(f_lin_final, design = des)
ct_u <- coeftest(m_u_lin, vcov = vcovHC(m_u_lin, type = "HC3"))
ct_w <- summary(m_w_lin)$coefficients
wt_tab <- data.frame(
  term          = rownames(ct_u),
  b_unweighted  = round(ct_u[, 1], 4),  se_hc3   = round(ct_u[, 2], 4),
  b_weighted    = round(ct_w[, 1], 4),  se_fay   = round(ct_w[, 2], 4),
  row.names = NULL)
wt_tab$diff_in_se_units <- round((wt_tab$b_weighted - wt_tab$b_unweighted) / wt_tab$se_fay, 2)
print(wt_tab)
write.csv(wt_tab, "tables/weighted_vs_unweighted.csv", row.names = FALSE)
# Read: |diff_in_se_units| < ~2 for most terms means weighting doesn't change
# the conclusions; big gaps hint at effects that vary with the characteristics
# BLS weights on (age, race, region, tenure, family size, urbanicity).

# H3. Imputed income: Rubin's rules over the 5 BLS imputations -----------------
# FINCBTXM averages the imputations, which understates uncertainty for the
# 40% of households with imputed income. Fit once per imputation and pool.
# Use the same $1,000 floor for every imputation: keep households whose 5
# imputed incomes are ALL >= $1,000, and compare single vs pooled on that
# same sample. (Otherwise individual imputations near $0 bring back the
# leverage problem from script 02.)
min_imp <- apply(d[, paste0("FINCBTX", 1:5)], 1, min)
d_mi <- d[min_imp >= 1000, ]
cat("\nRubin's rules sample:", nrow(d_mi), "(", nrow(d) - nrow(d_mi),
    "more dropped: an individual imputation < $1,000)\n")
m_single_mi <- lm(f_lin_final, data = d_mi)
fits_mi <- lapply(1:5, function(k) {
  dk <- d_mi; dk$log_income <- dk[[paste0("log_inc", k)]]
  lm(f_lin_final, data = dk)
})
Q  <- sapply(fits_mi, function(m) coef(m)["log_income"])
U  <- sapply(fits_mi, function(m) vcovHC(m, type = "HC3")["log_income", "log_income"])
Qbar <- mean(Q); Ubar <- mean(U); B <- var(Q); Tvar <- Ubar + (1 + 1/5) * B
rubin <- data.frame(
  estimate      = c("FINCBTXM (single)", "Rubin pooled (5 imputations)"),
  elasticity    = round(c(coef(m_single_mi)["log_income"], Qbar), 4),
  se            = round(c(sqrt(vcovHC(m_single_mi, type = "HC3")["log_income", "log_income"]),
                          sqrt(Tvar)), 4),
  frac_missing_info = c(NA, round((1 + 1/5) * B / Tvar, 3)))
print(rubin)
write.csv(rubin, "tables/rubin_income.csv", row.names = FALSE)

# H4. Back to dollars: Duan smearing ------------------------------------------
# exp(predicted log) estimates the MEDIAN; multiply by the smearing factor
# to estimate the MEAN in dollars.
smear <- mean(exp(residuals(m_final)))
cat("\nDuan smearing factor:", round(smear, 4), "\n")
ex <- d[1:3, ]
ex_pred <- data.frame(NEWID = ex$NEWID, actual = round(ex$spend_total),
                      naive = round(exp(predict(m_final, ex))),
                      smeared = round(exp(predict(m_final, ex)) * smear))
print(ex_pred)

saveRDS(m_final, "final_model.rds")
cat("\nDone. Final model saved to final_model.rds\n")









# =============================================================================
# ASDS 6301 Final Project — Household Spending (CE Interview Survey, FMLI 2025 Q3)
# Script 04: Two-part models for retail spending categories
#
# Categories: apparel & services, household furnishings & equipment,
#             food away from home  (3-month totals, PQ + CQ)
#
# Why two parts? Many households report $0 in a category during the 3-month
# window (apparel 24%, furnishings 43%, food away 12%). log(0) is undefined,
# and log(y + 1) piles the zeros into a spike that breaks OLS assumptions.
# So split the question:
#   Part 1: Does the household spend anything?   logistic regression
#   Part 2: If yes, how much?                    OLS on log(spending), y > 0
#   Combined: E[y | x] = P(y > 0 | x) * E[y | y > 0, x]
#
# Input : fmli_clean.rds  (from 01_clean_fmli.R)
# Output: figures/I*.png, J*.png
#         tables/twopart_part1_logit.csv, tables/twopart_part2_ols.csv,
#         tables/twopart_fit.csv, tables/category_income_elasticities.csv,
#         tables/twopart_vs_log1p.csv
#
# Packages: sandwich, lmtest   (splines comes with R)
# =============================================================================

library(splines)
library(sandwich)
library(lmtest)

d_all <- readRDS("fmli_clean.rds")
dir.create("figures", showWarnings = FALSE)
dir.create("tables",  showWarnings = FALSE)
set.seed(6301)

# Draws each plot in RStudio's Plots pane AND saves it as a PNG.
# Resets the layout before and after, so a 2x3 grid from one plot never
# leaks into the next one.
graphics.off()                                   # clear any old plots/grids
save_png <- function(file, expr, w = 900, h = 650) {
  expr_sub <- substitute(expr)
  op <- par(no.readonly = TRUE)
  par(mfrow = c(1, 1))
  eval(expr_sub, parent.frame())                 # show in Plots pane
  par(op)
  png(file.path("figures", file), width = w, height = h, res = 110)
  on.exit(dev.off())
  eval(expr_sub, parent.frame())                 # save to figures/
}

# Same analysis sample and predictors as the final total-spending model
# (script 03: income >= $1,000; BIC-stepwise terms; spline df = 3), so the
# category results can be compared directly with total spending.
d <- d_all[d_all$income >= 1000, ]
rhs <- "ns(log_income, df = 3) + fam_size + earners + age_c + educ + tenure +
        vehicles_cap + region"
cats <- c(apparel = "Apparel & services",
          furnish = "Furnishings & equipment",
          fdaway  = "Food away from home")
cat("Sample:", nrow(d), "households\n\n")

# =============================================================================
# PART I — Describe the categories
# =============================================================================
desc <- do.call(rbind, lapply(names(cats), function(v) {
  y <- d[[paste0("spend_", v)]]
  data.frame(category = cats[v], pct_zero = round(100 * mean(y == 0), 1),
             mean_all = round(mean(y)), median_spenders = round(median(y[y > 0])),
             mean_spenders = round(mean(y[y > 0])), max = round(max(y)))
}))
print(desc, row.names = FALSE)
write.csv(desc, "tables/category_descriptives.csv", row.names = FALSE)

save_png("I1_category_distributions.png", {
  par(mfrow = c(2, 3))
  for (v in names(cats)) {
    y <- d[[paste0("spend_", v)]]
    hist(log1p(y), breaks = 50, col = "grey80", border = "white",
         main = paste(cats[v], "\nlog(y + 1): note the spike at 0"), xlab = "log(y + 1)")
  }
  for (v in names(cats)) {
    y <- d[[paste0("spend_", v)]]
    hist(log(y[y > 0]), breaks = 40, col = "steelblue", border = "white",
         main = paste(cats[v], "\nlog(y), spenders only"), xlab = "log(y)")
  }
}, w = 1300, h = 850)

# =============================================================================
# PART J — Fit the two-part model for each category
# =============================================================================

auc <- function(p, y) {                       # Mann-Whitney AUC, no packages
  r <- rank(p); n1 <- sum(y == 1); n0 <- sum(y == 0)
  (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}

fits <- list(); p1_tab <- list(); p2_tab <- list(); fit_tab <- list()

for (v in names(cats)) {
  any_v <- paste0("any_", v); log_v <- paste0("log_", v); amt_v <- paste0("spend_", v)
  
  # ---- Part 1: logistic, any spending ----
  m1 <- glm(as.formula(paste(any_v, "~", rhs)), family = binomial, data = d)
  ct1 <- coeftest(m1, vcov = vcovHC(m1, type = "HC0"))   # robust SEs for GLM
  p1_tab[[v]] <- data.frame(category = cats[v], term = rownames(ct1),
                            estimate = round(ct1[, 1], 4), se_robust = round(ct1[, 2], 4),
                            odds_ratio = round(exp(ct1[, 1]), 3), p = signif(ct1[, 4], 3),
                            row.names = NULL)
  
  # ---- Part 2: OLS on log spending among spenders ----
  dpos <- d[d[[amt_v]] > 0, ]
  m2 <- lm(as.formula(paste(log_v, "~", rhs)), data = dpos)
  ct2 <- coeftest(m2, vcov = vcovHC(m2, type = "HC3"))
  p2_tab[[v]] <- data.frame(category = cats[v], term = rownames(ct2),
                            estimate = round(ct2[, 1], 4), se_hc3 = round(ct2[, 2], 4),
                            pct_effect = round(100 * (exp(ct2[, 1]) - 1), 2),
                            p = signif(ct2[, 4], 3), row.names = NULL)
  
  # Duan smearing factor for part 2 (retransform log -> dollars)
  smear <- mean(exp(residuals(m2)))
  fits[[v]] <- list(m1 = m1, m2 = m2, smear = smear)
  
  fit_tab[[v]] <- data.frame(
    category    = cats[v],
    n_total     = nrow(d), n_spenders = nrow(dpos),
    part1_AUC   = round(auc(fitted(m1), d[[any_v]]), 3),
    part1_McFadden_R2 = round(1 - m1$deviance / m1$null.deviance, 3),
    part2_R2    = round(summary(m2)$r.squared, 3),
    part2_adjR2 = round(summary(m2)$adj.r.squared, 3),
    part2_BP_p  = signif(bptest(m2)$p.value, 3),
    smearing    = round(smear, 3))
}

p1_tab  <- do.call(rbind, p1_tab);  write.csv(p1_tab, "tables/twopart_part1_logit.csv", row.names = FALSE)
p2_tab  <- do.call(rbind, p2_tab);  write.csv(p2_tab, "tables/twopart_part2_ols.csv",  row.names = FALSE)
fit_tab <- do.call(rbind, fit_tab); write.csv(fit_tab, "tables/twopart_fit.csv",       row.names = FALSE)
cat("Fit summary:\n"); print(fit_tab, row.names = FALSE)

# Readable side-by-side of the non-income terms (income is a spline; its
# effect is summarized as elasticities in Part K instead)
show_terms <- function(tab, col) {
  w <- reshape(tab[!grepl("ns\\(|Intercept", tab$term), c("category", "term", col)],
               idvar = "term", timevar = "category", direction = "wide")
  names(w) <- sub(paste0(col, "\\."), "", names(w)); w
}
cat("\nPart 1 odds ratios (any spending):\n");        print(show_terms(p1_tab, "odds_ratio"), row.names = FALSE)
cat("\nPart 2 % effects (amount, spenders only):\n"); print(show_terms(p2_tab, "pct_effect"), row.names = FALSE)

# Part 2 residual check, one panel per category
save_png("J1_part2_residuals.png", {
  par(mfrow = c(2, 3))
  for (v in names(cats)) {
    m2 <- fits[[v]]$m2
    plot(fitted(m2), rstandard(m2), pch = 16, cex = 0.4, col = adjustcolor("grey30", 0.4),
         main = paste(cats[v], "- resid vs fitted"), xlab = "Fitted", ylab = "Std. residual")
    abline(h = 0, col = "red"); lines(lowess(fitted(m2), rstandard(m2)), col = "darkorange", lwd = 2)
  }
  for (v in names(cats)) {
    qqnorm(rstandard(fits[[v]]$m2), pch = 16, cex = 0.4, main = paste(cats[v], "- QQ"))
    qqline(rstandard(fits[[v]]$m2), col = "red")
  }
}, w = 1300, h = 850)

# =============================================================================
# PART K — Income elasticities: total vs each category
# =============================================================================
# Combined prediction for household i:
#   E[y] = P(y > 0) * exp(xb_part2) * smear
# Elasticity = d log E[y] / d log income, split into
#   extensive margin  (more households start spending)  = d log P / d log inc
#   intensive margin  (spenders spend more)             = d xb_part2 / d log inc
# Average over all households (an "average elasticity"), using a small
# numerical step in log income.
h <- 0.01
shift <- function(df, by) { df$log_income <- df$log_income + by; df }

elas <- do.call(rbind, lapply(names(cats), function(v) {
  m1 <- fits[[v]]$m1; m2 <- fits[[v]]$m2
  p_hi <- predict(m1, shift(d,  h), type = "response")
  p_lo <- predict(m1, shift(d, -h), type = "response")
  ext  <- mean((log(p_hi) - log(p_lo)) / (2 * h))
  int  <- mean((predict(m2, shift(d, h)) - predict(m2, shift(d, -h))) / (2 * h))
  data.frame(category = cats[v], extensive = round(ext, 3),
             intensive = round(int, 3), total = round(ext + int, 3))
}))

# Total spending model from script 03 for reference (same sample and terms)
m_tot <- lm(as.formula(paste("log_spend ~", rhs)), data = d)
e_tot <- mean((predict(m_tot, shift(d, h)) - predict(m_tot, shift(d, -h))) / (2 * h))
elas <- rbind(elas, data.frame(category = "TOTAL spending (script 03)",
                               extensive = NA, intensive = round(e_tot, 3),
                               total = round(e_tot, 3)))
# Bootstrap 95% CIs for the category totals (resample households, refit both parts)
B <- 200
boot_el <- sapply(names(cats), function(v) {
  replicate(B, {
    db <- d[sample(nrow(d), replace = TRUE), ]
    m1 <- glm(as.formula(paste0("any_", v, " ~ ", rhs)), family = binomial, data = db)
    m2 <- lm(as.formula(paste0("log_", v, " ~ ", rhs)), data = db[db[[paste0("spend_", v)]] > 0, ])
    mean((log(predict(m1, shift(db, h), type = "response")) -
            log(predict(m1, shift(db, -h), type = "response"))) / (2 * h)) +
      mean((predict(m2, shift(db, h)) - predict(m2, shift(db, -h))) / (2 * h))
  })
})
elas$ci_low  <- c(round(apply(boot_el, 2, quantile, 0.025), 3), NA)
elas$ci_high <- c(round(apply(boot_el, 2, quantile, 0.975), 3), NA)
cat("\nAverage income elasticities (extensive + intensive = total):\n")
print(elas, row.names = FALSE)
write.csv(elas, "tables/category_income_elasticities.csv", row.names = FALSE)
# Reading it: elasticity > total-spending elasticity means the category's
# budget share RISES with income (more "luxury-like"); lower means its share
# falls (more "necessity-like").

save_png("K1_category_elasticities.png", {
  el <- elas[1:3, ]
  par(mar = c(4, 4.5, 3, 1))
  bp <- barplot(t(as.matrix(el[, c("extensive", "intensive")])),
                names.arg = c("Apparel", "Furnishings", "Food away"),
                col = c("grey70", "steelblue"), border = NA, ylim = c(0, 0.8),
                ylab = "Average income elasticity",
                main = "Income elasticity by category (two-part model)")
  arrows(bp, el$ci_low, bp, el$ci_high, angle = 90, code = 3, length = 0.05)
  abline(h = e_tot, lty = 2, col = "darkorange", lwd = 2)
  legend("topleft", bty = "n", cex = 0.85,
         legend = c("Intensive: amount if spending", "Extensive: P(any spending)",
                    paste0("Total spending elasticity (", round(e_tot, 2), ")"), "Bootstrap 95% CI"),
         fill = c("steelblue", "grey70", NA, NA), border = NA,
         lty = c(NA, NA, 2, 1), col = c(NA, NA, "darkorange", "black"), lwd = c(NA, NA, 2, 1))
})

# =============================================================================
# PART L — Does the two-part model beat a naive log(y + 1) OLS?
# =============================================================================
# 10-fold CV on the DOLLAR scale (what a retailer would care about):
#   two-part:  P * exp(xb) * smear
#   log1p OLS: (exp(xb) * smear_log1p) - 1
folds <- sample(rep(1:10, length.out = nrow(d)))
cmp <- do.call(rbind, lapply(names(cats), function(v) {
  y <- d[[paste0("spend_", v)]]
  pred_tp <- pred_l1 <- numeric(nrow(d))
  d$l1p <- log1p(y)
  for (k in 1:10) {
    tr <- d[folds != k, ]; te <- d[folds == k, ]
    m1 <- glm(as.formula(paste0("any_", v, " ~ ", rhs)), family = binomial, data = tr)
    m2 <- lm(as.formula(paste0("log_", v, " ~ ", rhs)), data = tr[tr[[paste0("spend_", v)]] > 0, ])
    pred_tp[folds == k] <- predict(m1, te, type = "response") *
      exp(predict(m2, te)) * mean(exp(residuals(m2)))
    ml <- lm(as.formula(paste("l1p ~", rhs)), data = tr)
    pred_l1[folds == k] <- exp(predict(ml, te)) * mean(exp(residuals(ml))) - 1
  }
  data.frame(category = cats[v],
             RMSE_twopart = round(sqrt(mean((y - pred_tp)^2))),
             RMSE_log1p   = round(sqrt(mean((y - pred_l1)^2))),
             MAE_twopart  = round(mean(abs(y - pred_tp))),
             MAE_log1p    = round(mean(abs(y - pred_l1))),
             mean_actual  = round(mean(y)),
             mean_pred_twopart = round(mean(pred_tp)),
             mean_pred_log1p   = round(mean(pred_l1)))
}))
cat("\n10-fold CV, dollar scale:\n"); print(cmp, row.names = FALSE)
write.csv(cmp, "tables/twopart_vs_log1p.csv", row.names = FALSE)

saveRDS(fits, "twopart_models.rds")
cat("\nDone. Two-part models saved to twopart_models.rds\n")









