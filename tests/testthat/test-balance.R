# Covariate balance (R/balance.R), on made-up data. Needs no cohort data.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
source(file.path(root, "R", "balance.R"))

roster <- data.frame(PE_or_Not = rep(c("PE", "Non-PE"), each = 4),
                     CDC_SVI_real = c(0.2, 0.4, 0.6, NA, 0.4, 0.6, 0.8, 1.0),
                     Medicaid_Fee_Index = rep(c(0.6, 0.7), 4),
                     HQ_Distance_Miles = c(1, 2, 3, 4, 100, 200, 300, 400))

test_that("the standardized difference is the mean difference over the pooled SD, on non-missing values", {
  x <- roster$CDC_SVI_real; pe <- roster$PE_or_Not == "PE"
  by_hand <- (mean(c(0.2, 0.4, 0.6)) - mean(c(0.4, 0.6, 0.8, 1.0))) /
    sqrt((var(c(0.2, 0.4, 0.6)) + var(c(0.4, 0.6, 0.8, 1.0))) / 2)
  expect_equal(smd(x, pe), by_hand)
  expect_equal(smd(roster$Medicaid_Fee_Index, pe), 0)          # identical arms
  expect_equal(smd(x, !pe), -by_hand)                          # sign follows PE minus control
})

test_that("the table reports n by arm and leaves out a column marked unreliable", {
  cols <- BALANCE_COVARIATES[c("CDC_SVI_real", "Medicaid_Fee_Index", "HQ_Distance_Miles")]
  b <- balance_table(roster, unreliable = "HQ_Distance_Miles", covariates = cols)
  expect_setequal(b$column, c("CDC_SVI_real", "Medicaid_Fee_Index"))
  svi <- b[b$column == "CDC_SVI_real", ]
  expect_equal(c(svi$n_pe, svi$n_control), c(3L, 4L))          # the missing value is not counted
  expect_equal(svi$mean_pe, 0.4)
  expect_equal(b$column[1], "Medicaid_Fee_Index")              # ordered by absolute difference
  expect_true("HQ_Distance_Miles" %in% balance_table(roster, covariates = cols)$column)
})

test_that("the figure script excludes unreliable covariates and plots from the printed table", {
  src <- readLines(file.path(root, "make_balance_figure.R"), warn = FALSE)
  expect_true(any(grepl("^b <- balance_table\\(roster, unreliable\\)", src)))
  expect_true(any(grepl("^p <- ggplot\\(b,", src)))
  man <- utils::read.csv(file.path(root, "analysis_manifest.csv"), colClasses = "character")
  shown <- readLines(file.path(root, "figures", "fig_readme_covariate_balance.md"), warn = FALSE)
  for (col in man$column[grepl("^Unreliable", man$notes)])
    expect_false(any(grepl(BALANCE_COVARIATES[[col]], shown, fixed = TRUE)), info = col)
})
