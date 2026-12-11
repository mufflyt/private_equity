# Power at the analysed sample. SAP.lock restricts the primary analyses to 156 eligible pairs,
# but the manuscript reported power only for the 200 fielded pairs, from a hand-typed number.
# These tests pin that the grid carries the analysed size, that the censoring-aware file
# reproduces the appendix's 0.690 at 200 pairs, and that the manuscript reads every power
# figure in that paragraph from the results files instead of typing it.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
p <- function(...) file.path(root, ...)

sap_ln     <- grep("^analytic_population_n_pairs", readLines(p("SAP.lock")), value = TRUE)
N_ANALYSED <- as.integer(sub(".*= *", "", sap_ln))
unc <- utils::read.csv(p("power_analysis_new_results.csv"))
cen <- utils::read.csv(p("power_censored_results.csv"))
qmd <- readLines(p("manuscript", "private_equity_manuscript.qmd"))

# Pull pw_at() out of the manuscript chunk so the test exercises the code the manuscript runs.
chunk_start <- grep("^```\\{r power-numbers\\}", qmd)
chunk_end   <- chunk_start + which(qmd[(chunk_start + 1):length(qmd)] == "```")[1]
chunk       <- qmd[(chunk_start + 1):(chunk_end - 1)]
pw_env <- new.env()
fn_lines <- chunk[grep("^pw_at <-", chunk):(grep("^}", chunk)[1])]
eval(parse(text = fn_lines), envir = pw_env)
pw_at <- pw_env$pw_at

test_that("the analysed size from SAP.lock is a cell in both power grids", {
  expect_identical(N_ANALYSED, 156L)
  expect_true(all(c("primary", "conservative", "larger") %in% unc$Scenario[unc$Pairs == N_ANALYSED]))
  expect_equal(sum(unc$Pairs == N_ANALYSED), 6L)
  expect_equal(sum(cen$Pairs == N_ANALYSED & cen$Scenario == "primary" & cen$SD == 10), 1L)
  gate_env <- new.env()
  sys.source(p("R", "analysis_gates.R"), envir = gate_env)
  expect_no_error(gate_env$gate_power_curve_integrity(cen))
  expect_true(all(cen$Usable_Fits == 200L))
})

test_that("invariant: censoring never adds power, and 156 pairs never beat 200", {
  for (n in unique(cen$Pairs)) {
    expect_lt(cen$Power[cen$Pairs == n & cen$Scenario == "primary" & cen$SD == 10],
              unc$Power[unc$Pairs == n & unc$Scenario == "primary" & unc$SD == 10] + 2 * sqrt(0.25 / 200))
  }
  tol <- 2 * sqrt(0.25 / 200)
  at <- function(d, n) d$Power[d$Pairs == n & d$Scenario == "primary" & d$SD == 10]
  expect_lt(at(cen, N_ANALYSED), at(cen, 200) + tol)
  expect_lt(at(unc, N_ANALYSED), at(unc, 200) + tol)
})

test_that("calibration: the censoring-aware run reproduces the appendix's 0.690 at 200 pairs", {
  # Two Monte Carlo standard errors (0.033 each per the appendix) either side.
  v <- cen$Power[cen$Pairs == 200 & cen$Scenario == "primary" & cen$SD == 10]
  expect_equal(v, 0.690, tolerance = 2 * 0.033 / 0.690)
})

test_that("the manuscript power paragraph pulls its numbers from the results files", {
  para_start <- grep("^If every call yielded a wait time", qmd)
  para_end   <- grep("full simulation grid and censoring-aware results", qmd)
  expect_length(para_start, 1L)
  para <- paste(qmd[para_start:para_end], collapse = " ")
  expect_false(grepl("\\b(69|87|41)% power|\\*\\*69%", para),
               info = "a typed power figure has come back into the paragraph")
  expect_true(grepl("pw_at(pw_cen, N_ANALYSED)", para, fixed = TRUE))
  expect_true(grepl("pw_at(pw_unc, N_ANALYSED)", para, fixed = TRUE))
  expect_true(grepl("analysed", para))
})

test_that("adversarial: pw_at refuses a missing or duplicated cell instead of guessing", {
  expect_identical(pw_at(unc, 200), sprintf("%.0f%%", 100 * unc$Power[unc$Pairs == 200 & unc$SD == 10 & unc$Scenario == "primary"]))
  expect_error(pw_at(unc, 157), "no single cell")
  expect_error(pw_at(unc[0, ], 156), "no single cell")
  expect_error(pw_at(rbind(unc, unc), 156), "no single cell")
  expect_error(pw_at(unc, NA_integer_), "no single cell")
  expect_error(pw_at(unc, 156, scen = "missing"), "no single cell")
  expect_identical(pw_at(transform(unc, Power = 0), 156), "0%")
  expect_identical(pw_at(transform(unc, Power = 1), 156), "100%")
})
