# PI decisions 2026-12-11: excluded calls (option (a), one explicit reported step) and exposure
# timing (pe_obgyn_providers_active.csv with platform-level fill). Synthetic rows only.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "analysis_gates.R"))
source(file.path(root, "R", "pe_review_helpers.R"))

NPIS <- c("1234567893", "1245319599", "1000000004", "1999999984")
calls <- function() data.frame(NPI = rep(NPIS, each = 2), payer = rep(c("Medicaid", "BCBS"), 4),
                               PE_or_Not = rep(c("PE", "Non-PE"), each = 4),
                               obtained = c("1", "0", "1", "1", "0", "0", "1", "0"),
                               exclusions = "0", stringsAsFactors = FALSE)

test_that("the include set is read from mysterycall_prepare_calls(), not a second copy", {
  expect_identical(call_include_codes(), eval(formals(mysterycall::mysterycall_prepare_calls)$logistic_include_codes))
  src <- paste(readLines(file.path(root, "R", "analysis_gates.R")), collapse = "\n")
  for (lit in c("c(0L, 7L, 9L, 10L)", "c(0, 7, 9, 10)"))
    expect_false(grepl(lit, src, fixed = TRUE), info = lit)
})

test_that("an excluded call with NA passes and is counted; an included NA is refused", {
  d <- calls()
  d$exclusions[c(2, 5)] <- c("2", "3")
  d$obtained[c(2, 5)] <- NA
  r <- gate_outcome_inputs(d)
  expect_equal(r$excluded, 2L)
  expect_equal(sum(r$excluded_by$Freq), 2L)
  expect_setequal(as.character(r$excluded_by$code), c("2", "3"))
  d$obtained[3] <- NA  # included code 0
  expect_error(gate_outcome_inputs(d), "1 included call row")
  d <- calls()
  d$exclusions[4] <- "7"; d$obtained[4] <- NA  # 7 is in the include set: a missing outcome
  expect_error(gate_outcome_inputs(d), "included call row")
})

test_that("an excluded call carrying an outcome is refused as contradictory", {
  d <- calls()
  d$exclusions[6] <- "2"  # obtained stays "0"
  expect_error(gate_outcome_inputs(d), "excluded call row\\(s\\) .* carry an outcome")
})

test_that("apply_call_exclusions removes exactly the implicit-drop rows and reports by code, arm, payer", {
  set.seed(3)
  n <- 120
  d <- data.frame(NPI = sprintf("%03d", rep(1:60, each = 2)), pair = rep(1:30, each = 4),
                  payer = rep(c("Medicaid", "BCBS"), 60), PE_or_Not = rep(c("PE", "Non-PE"), each = 2, length.out = n),
                  exclusions = "0", stringsAsFactors = FALSE)
  d$obtained <- stats::rbinom(n, 1, 0.6)
  ex <- c(3, 10, 44, 77, 100)
  d$exclusions[ex] <- c("2", "2", "3", "5", "2")
  d$obtained[ex] <- NA
  kept <- apply_call_exclusions(d)
  fl <- attr(kept, "call_flow")
  expect_equal(fl$analysed_call_rows, n); expect_equal(fl$analysed_calls_excluded, 5L)
  expect_equal(fl$analysed_calls_eligible, n - 5L)
  expect_equal(sum(fl$analysed_calls_excluded_by$Freq), 5L)
  expect_true(all(c("code", "arm", "payer", "Freq") %in% names(fl$analysed_calls_excluded_by)))
  expect_false(any(grepl("^roster", names(fl))))
  # the old implicit drop: rows a model keeps after na.omit on its variables
  d$pe <- as.integer(d$PE_or_Not == "PE"); kept$pe <- as.integer(kept$PE_or_Not == "PE")
  m_old <- glmmTMB::glmmTMB(obtained ~ pe + (1 | pair), family = binomial, data = d)
  m_new <- glmmTMB::glmmTMB(obtained ~ pe + (1 | pair), family = binomial, data = kept)
  expect_identical(rownames(d)[as.integer(rownames(m_old$frame))], rownames(kept))
  expect_equal(nobs(m_old), nobs(m_new))
  expect_equal(glmmTMB::fixef(m_old)$cond, glmmTMB::fixef(m_new)$cond)
})

test_that("primary_analysis.Rmd applies the exclusion step once, before any fit", {
  rmd <- readLines(file.path(root, "primary_analysis.Rmd"), warn = FALSE)
  a <- grep("^db <- apply_call_exclusions\\(db\\)", rmd)
  expect_length(a, 1)
  expect_lt(a, min(grep("glmmTMB\\(", rmd)))
  expect_lt(a, min(grep("db_all +<- db", rmd)))
  expect_gt(a, grep("^gate_outcome_inputs\\(db\\)", rmd))
  # pair eligibility is decided on all rows, before the exclusion step, and is what restricts
  p <- grep("^ANALYTIC_PAIRS <- unique\\(sap_restrict\\(db,", rmd)
  expect_length(p, 1)
  expect_lt(p, a)
  expect_length(grep("^db_eligible <- sap_restrict\\(db\\[.*%in% ANALYTIC_PAIRS", rmd), 1)
})

test_that("deciding pair eligibility after calls are removed admits a pair the plan excludes", {
  sap <- list(analytic_population_column = "Eligible")
  d <- data.frame(`Matched Pair ID` = c(1, 1, 2, 2), Eligible = c(TRUE, TRUE, TRUE, FALSE),
                  check.names = FALSE)
  pairs <- function(x) unique(suppressMessages(sap_restrict(x, sap))[["Matched Pair ID"]])
  expect_equal(pairs(d), 1)                 # before exclusions: the plan's answer
  expect_equal(pairs(d[-4, ]), c(1, 2))     # after the ineligible member's call is removed
})

# ---------------------------------------------------------------- exposure timing
acq <- function() data.frame(
  NPI = c("A1", "A2", "A3", "B1", "B2", "C1", "D1"),
  `Platform/Practice` = c("Alpha", "Alpha", "Alpha", "Beta", "Beta", "Gamma", "Delta"),
  `Acquisition Year` = c("2021.0", "2021.0", "", "2020.0", "2023.0", "", "2025.0"),
  check.names = FALSE, stringsAsFactors = FALSE)

test_that("a missing year is filled from a single-year platform and flagged", {
  y <- pe_acquisition_years(acq())
  expect_equal(y$acquisition_year[y$NPI == "A3"], 2021L)
  expect_identical(y$year_source[y$NPI == "A3"], "platform")
  expect_identical(y$year_source[y$NPI == "A1"], "clinician")
})

test_that("no fill on a multi-year platform; a platform with no year stays unknown", {
  a <- acq()
  a <- rbind(a, data.frame(NPI = "B3", `Platform/Practice` = "Beta", `Acquisition Year` = "",
                           check.names = FALSE))
  y <- pe_acquisition_years(a)
  expect_true(is.na(y$acquisition_year[y$NPI == "B3"]))
  expect_match(y$year_source[y$NPI == "B3"], "multi-year platform, not filled")
  expect_true(is.na(y$acquisition_year[y$NPI == "C1"]))
  expect_match(y$year_source[y$NPI == "C1"], "^unknown")
})

test_that("unknown exposure timing is reported and kept; acquisition after the call is refused", {
  ca <- data.frame(NPI = c("A3", "C1", "D1"), PE_or_Not = "PE", call_date = "2027-01-12")
  info <- NULL
  expect_message(info <- exposure_timing_violations(ca[1:2, ], pe_acquisition_years(acq())),
                 "1 with a platform-level year \\(A3\\); 1 exposure timing unknown \\(C1\\)")
  expect_identical(info$year_source[info$NPI == "A3"], "platform")
  late <- ca; late$call_date <- "2024-06-01"
  expect_error(exposure_timing_violations(late[3, ], pe_acquisition_years(acq())), "1 PE acquired after the call")
  # the source frame is never modified
  a <- acq(); before <- a; invisible(pe_acquisition_years(a)); expect_identical(a, before)
})
