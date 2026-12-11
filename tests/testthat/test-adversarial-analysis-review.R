# Adversarial tests for the December 2026 analysis review (SAP_AMENDMENTS.md). Synthetic data.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "pe_review_helpers.R"))
rmd <- paste(readLines(file.path(root, "primary_analysis.Rmd"), warn = FALSE), collapse = "\n")

fake_pairs <- function(n_pairs = 20, platforms = c("A", "B", "C"), p_pe = 0.3, p_ctrl = 0.7) {
  set.seed(1)
  d <- data.frame(pair = rep(seq_len(n_pairs), each = 2), pe = rep(1:0, n_pairs))
  d$npi <- paste0("9", sprintf("%09d", seq_len(nrow(d))))
  d$platform <- rep(rep_len(platforms, n_pairs), each = 2)
  d$obtained <- as.integer(stats::runif(nrow(d)) < ifelse(d$pe == 1, p_pe, p_ctrl))
  d$business_days <- ifelse(d$obtained == 1, sample(1:120, nrow(d), TRUE), NA)
  d
}
diff_fit <- function(d) mean(d$obtained[d$pe == 1]) - mean(d$obtained[d$pe == 0])

test_that("one_row_per_npi keeps one row per clinician", {
  calls <- data.frame(NPI = c(1, 1, 2, 2, 3), payer = c("Medicaid", "BCBS", "Medicaid", "BCBS", "BCBS"))
  out <- one_row_per_npi(calls)
  expect_equal(nrow(out), 3)
  expect_false(anyDuplicated(out$NPI) > 0)
  expect_equal(nrow(one_row_per_npi(calls[0, ])), 0)
  expect_error(one_row_per_npi(data.frame(NPI = c(1, NA))), "missing")
  expect_error(one_row_per_npi(data.frame(x = 1)), "No column")
})

test_that("Table 1 is built from one row per NPI", {
  expect_match(rmd, "data       = one_row_per_npi(db_eligible)", fixed = TRUE)
})

test_that("platform_sensitivity drops each platform once and bootstraps platforms", {
  d <- fake_pairs()
  r <- platform_sensitivity(d, diff_fit, B = 50)
  expect_equal(r$leave_one_out$dropped, c("A", "B", "C"))
  expect_true(all(r$leave_one_out$n_rows < nrow(d)))
  expect_equal(r$estimate, diff_fit(d))
  expect_length(r$boot_ci, 2)
  expect_lte(r$boot_ci[1], r$boot_ci[2])
  expect_equal(r$boot_ok, 50)
})

test_that("platform_sensitivity survives failing fits and rejects hostile input", {
  d <- fake_pairs()
  boom <- function(d) stop("no convergence")
  r <- platform_sensitivity(d, boom, B = 20)
  expect_true(is.na(r$estimate))
  expect_true(all(is.na(r$boot_ci)))
  expect_error(platform_sensitivity(d, diff_fit, platform_col = "nope"), "No column")
  d1 <- d
  d1$platform <- "A"
  expect_error(platform_sensitivity(d1, diff_fit), "two platforms")
  d2 <- d
  d2$platform[3] <- NA
  expect_error(platform_sensitivity(d2, diff_fit), "blank")
  d3 <- d
  d3$platform <- factor(d3$platform)
  expect_equal(nrow(platform_sensitivity(d3, diff_fit, B = 10)$leave_one_out), 3)
})

test_that("bootstrapped platforms drawn twice become separate clusters", {
  d <- fake_pairs()
  seen <- 0
  probe <- function(x) {
    seen <<- max(seen, max(table(x$pair)))
    0
  }
  platform_sensitivity(d, probe, B = 30)
  expect_equal(seen, 2)
})

test_that("access_contrast matches a hand count and its CI covers it", {
  d <- data.frame(pair = rep(1:4, each = 2), pe = rep(1:0, 4),
                  obtained = c(1, 1, 0, 1, 1, 1, 0, 0),
                  business_days = c(10, 5, NA, 95, 200, 3, NA, NA))
  r <- access_contrast(d, horizon = 90, B = 200)
  # PE: reached 1 of 4 (10 days); non-PE: reached 2 of 4 (5, 3; 95 is past the horizon).
  expect_equal(r$p_pe, 0.25)
  expect_equal(r$p_nonpe, 0.5)
  expect_equal(r$difference, -0.25)
  expect_lte(r$ci_lower, r$difference)
  expect_gte(r$ci_upper, r$difference)
  expect_equal(r$n_pairs, 4)
})

test_that("access_contrast edge cases: zero events, all events, hostile input", {
  d <- fake_pairs()
  none <- transform(d, obtained = 0L, business_days = NA)
  expect_equal(access_contrast(none, 90, B = 20)$difference, 0)
  all_in <- transform(d, obtained = 1L, business_days = 1)
  expect_equal(access_contrast(all_in, 90, B = 20)$difference, 0)
  expect_error(access_contrast(d, horizon = NA), "horizon")
  expect_error(access_contrast(d, horizon = c(1, 2)), "horizon")
  expect_error(access_contrast(transform(d, pe = 2L), 90), "0/1")
  expect_error(access_contrast(transform(d, pe = 1L), 90, B = 5), "both arms")
  bad <- d
  bad$business_days[bad$obtained == 1][1] <- NA
  expect_error(access_contrast(bad, 90), "missing time")
  expect_error(access_contrast(d[, -1], 90), "No column")
})

test_that("the Rmd computes the unconditional access contrast", {
  expect_match(rmd, "access_estimand <- access_contrast(d_medicaid, horizon = HORIZON", fixed = TRUE)
})

test_that("exposure timing refuses only a documented post-call PE acquisition or an acquired control", {
  calls <- data.frame(NPI = c("1", "2", "3"), PE_or_Not = c("PE", "Control", "PE"),
                      call_date = c("2026-09-01", "2026-09-01", "2026-09-01"))
  yrs <- function(npi, y) data.frame(NPI = npi, acquisition_year = as.integer(y),
                                     year_source = "clinician", stringsAsFactors = FALSE)
  expect_message(exposure_timing_violations(calls, yrs(c("1", "3"), c(2021, 2025))), "0 exposure timing unknown")
  expect_message(exposure_timing_violations(calls, yrs(c("1", "3"), c(2021, 2026))), "Exposure timing")  # same year: not shown to be after
  expect_error(exposure_timing_violations(calls, yrs(c("1", "3"), c(2021, 2027))), "1 PE acquired after the call")
  expect_error(exposure_timing_violations(calls, yrs(c("1", "2", "3"), c(2021, 2024, 2020))), "1 controls")
  expect_message(exposure_timing_violations(calls, yrs("1", 2021)), "1 exposure timing unknown \\(3\\)")
})

test_that("exposure timing skips with a message when the acquisition file is absent", {
  expect_message(r <- check_exposure_timing(data.frame(), tempfile(fileext = ".csv")), "skipped")
  expect_null(r)
  expect_match(rmd, "check_exposure_timing(db_eligible, file.path(root, \"pe_obgyn_providers_active.csv\"))", fixed = TRUE)
})

test_that("preflight clustering unit comes from the SAP, not a literal", {
  expect_false(grepl('clustering_unit = "phone_id"', rmd, fixed = TRUE))
  expect_match(rmd, 'SAP[["clustering_unit"]]', fixed = TRUE)
})

test_that("sensitivity_5 filters raw SVI, so median-filled rows are dropped", {
  expect_false(grepl("filter(!is.na(svi_z)", rmd, fixed = TRUE))
  expect_match(rmd, "filter(!is.na(svi), !is.na(pe), !is.na(medicaid))", fixed = TRUE)
})

test_that("every sensitivity is fitted for both primaries", {
  expect_false(grepl("refit_wt(", rmd, fixed = TRUE))
  n_calls <- lengths(regmatches(rmd, gregexpr("refit_both\\((d_s[0-9]|design|filter)", rmd)))
  expect_gte(n_calls, 9)
  expect_match(rmd, "list(\"obtainment (OR, pe)\", m_ob, TERM_OB_PRIMARY, d_ob, f_ob)", fixed = TRUE)
})

test_that("commercial arm is computed from the model and labelled exploratory", {
  expect_match(rmd, 'co_sec <- summary(fit_ob_secondary)$coefficients$cond', fixed = TRUE)
  expect_match(rmd, "secondary, exploratory", fixed = TRUE)
})

test_that("SAP.lock still verifies and every amendment is approved by the PI", {
  skip_if_not_installed("mysterycall")
  expect_silent(mysterycall::mysterycall_read_sap(file.path(root, "SAP.lock"), verify = TRUE))
  am <- readLines(file.path(root, "SAP_AMENDMENTS.md"), warn = FALSE)
  entries <- grep("^## 20", am)
  status <- grep("^Status: approved by PI 2026-12-11", am)
  expect_gte(length(entries), 8)
  expect_equal(length(status), length(entries))
  expect_false(any(grepl("pending PI approval", am, fixed = TRUE) |
                   grepl("DECISION NEEDED", am, fixed = TRUE)))
})

test_that("no em dash in files touched by the review", {
  for (f in c("R/pe_review_helpers.R", "SAP_AMENDMENTS.md"))
    expect_false(any(grepl("\u2014", readLines(file.path(root, f), warn = FALSE), fixed = TRUE)),
                 info = f)
})
