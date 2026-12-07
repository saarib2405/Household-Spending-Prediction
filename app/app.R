# =============================================================================
# ASDS 6301 — Household Spending Predictor (one-page Shiny app)
#
# Uses the SAVED models only — no dataset needed:
#   final_model.rds     (script 03: total spending, BIC-stepwise spline model)
#   twopart_models.rds  (script 04: apparel, furnishings, food away from home)
#
# Put app.R + those two .rds files in one folder, open app.R, click "Run App".
# Packages: install.packages(c("shiny", "bslib"))   (splines ships with R)
#
# Deploy:  rsconnect::deployApp("path/to/folder",
#            appFiles = c("app.R", "final_model.rds", "twopart_models.rds"))
# =============================================================================

library(shiny)
library(bslib)
library(splines)   # needed so predict() can rebuild the ns() income spline

# ---- Load saved models ------------------------------------------------------
m_total  <- readRDS("final_model.rds")
twopart  <- readRDS("twopart_models.rds")
smear_total <- mean(exp(residuals(m_total)))   # Duan smearing: log -> mean dollars

cats <- c(apparel = "Apparel & services",
          furnish = "Furnishings & equipment",
          fdaway  = "Food away from home")
lv <- m_total$xlevels                          # factor levels the model was fit with

# Check the models only need inputs this page asks for
needed <- unique(c(all.vars(delete.response(terms(m_total))),
                   unlist(lapply(twopart, function(f) all.vars(delete.response(terms(f$m2)))))))
missing_inputs <- setdiff(needed, c("log_income", "fam_size", "earners", "age_c",
                                    "educ", "tenure", "vehicles_cap", "region"))
if (length(missing_inputs))
  stop("The saved models use variables this page doesn't ask for: ",
       paste(missing_inputs, collapse = ", "))

dollars <- function(x) paste0("$", formatC(round(x), format = "d", big.mark = ","))

# ---- UI ---------------------------------------------------------------------
ui <- page_sidebar(
  title = "Household Spending Predictor — CE Interview Survey 2025 Q3",
  theme = bs_theme(bootswatch = "flatly"),
  sidebar = sidebar(
    width = 300,
    numericInput("income",   "Annual income before taxes ($)", 75000, min = 1000, step = 5000),
    numericInput("age",      "Age of reference person", 45, min = 16, max = 88),
    numericInput("fam_size", "Family size", 3, min = 1, max = 15),
    numericInput("earners",  "Number of earners", 2, min = 0, max = 10),
    numericInput("vehicles", "Vehicles owned", 2, min = 0, max = 20),
    selectInput("educ",   "Education",      lv$educ,   "Bachelor"),
    selectInput("tenure", "Housing tenure", lv$tenure, "Owner, mortgage"),
    selectInput("region", "Region",         lv$region, "South")
  ),
  layout_columns(
    col_widths = c(6, 6), fill = FALSE,
    value_box("Predicted total spending (3 months)", textOutput("total"),
              p(textOutput("total_note", inline = TRUE))),
    value_box("Same household, per year (approx.)", textOutput("annual"),
              p("3-month prediction × 4"))
  ),
  card(
    card_header("Spending by category (3 months)"),
    tableOutput("cat_table"),
    p(class = "text-muted small",
      "Two-part model: chance the household spends anything in the category × ",
      "expected amount if it does.")
  )
)

# ---- Server -----------------------------------------------------------------
server <- function(input, output, session) {

  household <- reactive({
    validate(
      need(isTRUE(input$income >= 1000), "Income must be at least $1,000 (the model's sample floor)."),
      need(isTRUE(input$age >= 16 && input$age <= 88), "Age must be between 16 and 88."),
      need(isTRUE(input$fam_size >= 1), "Family size must be at least 1."),
      need(isTRUE(input$earners >= 0 && input$earners <= input$fam_size),
           "Earners must be between 0 and family size."),
      need(isTRUE(input$vehicles >= 0), "Vehicles can't be negative.")
    )
    data.frame(
      log_income   = log(input$income),
      fam_size     = input$fam_size,
      earners      = input$earners,
      age_c        = input$age - 50,                 # same centering as script 01
      vehicles_cap = min(input$vehicles, 4),          # 4+ grouped, as in script 01
      educ   = factor(input$educ,   levels = lv$educ),
      tenure = factor(input$tenure, levels = lv$tenure),
      region = factor(input$region, levels = lv$region)
    )
  })

  total <- reactive(exp(predict(m_total, household())) * smear_total)

  output$total  <- renderText(dollars(total()))
  output$annual <- renderText(dollars(4 * total()))
  output$total_note <- renderText(
    paste0("Typical household like this: ", dollars(exp(predict(m_total, household())))))

  output$cat_table <- renderTable({
    nd <- household()
    do.call(rbind, lapply(names(cats), function(v) {
      f <- twopart[[v]]
      p   <- predict(f$m1, nd, type = "response")       # P(any spending)
      amt <- exp(predict(f$m2, nd)) * f$smear           # amount if spending
      data.frame(Category = cats[[v]],
                 `Chance of any spending` = sprintf("%.0f%%", 100 * p),
                 `Amount if spending`     = dollars(amt),
                 `Expected spending`      = dollars(p * amt),
                 check.names = FALSE)
    }))
  }, striped = TRUE, width = "100%")
}

shinyApp(ui, server)
