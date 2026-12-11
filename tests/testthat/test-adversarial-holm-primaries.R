# Adversarial tests for the Holm adjustment across the two primary outcomes (SAP.lock
# amendment, PI 2026-12-11). Synthetic p-values only.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "pe_review_helpers.R"))
rd <- function(f) paste(readLines(file.path(root, f), warn = FALSE), collapse = "\n")

test_that("Holm values match p.adjust and differ from unadjusted and Bonferroni", {
  # 0.03 and 0.04: Holm gives 0.06 and 0.06 (min p doubled, then monotone); Bonferroni gives
  # 0.06 and 0.08; none leaves them at 0.03 and 0.04.
  h <- holm_primaries(0.03, 0.04)
  expect_equal(unname(h), c(0.06, 0.06))
  expect_named(h, c("obtainment", "wait_time"))
  expect_equal(h, stats::p.adjust(c(obtainment = 0.03, wait_time = 0.04), "holm"))
  expect_equal(unname(holm_primaries(0.01, 0.5)), c(0.02, 0.5))
  expect_equal(unname(holm_primaries(0.8, 0.9)), c(1, 1))
  expect_equal(unname(holm_primaries(0.6, 0.01)), c(0.6, 0.02))
})

test_that("two-test Holm closed form: min doubled (capped at 1), max kept unless overtaken", {
  set.seed(11)
  for (i in 1:200) {
    p <- stats::runif(2)
    h <- holm_primaries(p[1], p[2])
    lo <- min(1, 2 * min(p))
    expect_equal(min(h), lo)
    expect_equal(max(h), max(max(p), lo))
    expect_true(all(h >= p))
  }
})

test_that("ordering invariance: swapping the inputs swaps the outputs", {
  set.seed(7)
  for (i in 1:50) {
    p <- stats::runif(2)
    expect_equal(unname(holm_primaries(p[1], p[2])), rev(unname(holm_primaries(p[2], p[1]))))
  }
})

test_that("ties and boundaries", {
  expect_equal(unname(holm_primaries(0.02, 0.02)), c(0.04, 0.04))
  expect_equal(unname(holm_primaries(0, 0)), c(0, 0))
  expect_equal(unname(holm_primaries(1, 1)), c(1, 1))
  expect_equal(unname(holm_primaries(0.7, 0)), c(0.7, 0))
  expect_equal(unname(holm_primaries(1e-300, 1)), c(2e-300, 1))
})

test_that("hostile inputs are refused", {
  expect_error(holm_primaries(NA_real_, 0.1), "non-missing")
  expect_error(holm_primaries(NA, 0.1))
  expect_error(holm_primaries(0.1, NA_real_), "non-missing")
  expect_error(holm_primaries(NaN, 0.1), "non-missing")
  expect_error(holm_primaries(1.01, 0.1), "\\[0, 1\\]")
  expect_error(holm_primaries(0.1, -0.001), "\\[0, 1\\]")
  expect_error(holm_primaries(Inf, 0.1), "\\[0, 1\\]")
  expect_error(holm_primaries(c(0.1, 0.2), 0.3), "exactly one")
  expect_error(holm_primaries(0.1, numeric(0)), "exactly one")
  expect_error(holm_primaries(0.1, NULL), "exactly one")
  expect_error(holm_primaries("0.1", 0.2), "exactly one")
  expect_error(holm_primaries(factor(0.1), 0.2), "exactly one")
  expect_error(holm_primaries(TRUE, 0.2), "exactly one")
})

test_that("primary_analysis.Rmd adjusts the two primaries with holm_primaries()", {
  rmd <- rd("primary_analysis.Rmd")
  expect_match(rmd, "holm_primaries(effects$p_value[1], effects$p_value[2])", fixed = TRUE)
  expect_match(rmd, "t4$p_holm <- c(holm_primaries(t4$p[1], t4$p[2]), NA_real_)", fixed = TRUE)
  expect_false(grepl("p.adjust(", rmd, fixed = TRUE))
})

test_that("the manuscript reads Holm values from holm_primaries(), never a typed number", {
  qmd <- rd("manuscript/private_equity_manuscript.qmd")
  expect_match(qmd, 'source(file.path(root, "R", "pe_review_helpers.R"))', fixed = TRUE)
  expect_match(qmd, "S$holm <- holm_primaries(S$ob_p, S$wt_p)", fixed = TRUE)
  # Every "Holm-adjusted *P*" in prose is followed by an inline r call on S$holm.
  prose <- regmatches(qmd, gregexpr("Holm-adjusted \\*P\\*[^;)]*", qmd))[[1]]
  expect_gte(length(prose), 4)
  for (x in prose) expect_match(x, '`r pv(S$holm[["', fixed = TRUE)
  expect_false(grepl("Holm-adjusted \\*P\\* *[=<]? *\\.?[0-9]", qmd))
  expect_false(grepl("Limitations placeholder, multiplicity", qmd, fixed = TRUE))
  expect_match(qmd, "adjusted together by the\\s+Holm method")
})

test_that("SAP.lock hash verifies and records the Holm decision", {
  skip_if_not_installed("mysterycall")
  expect_silent(mysterycall::mysterycall_read_sap(file.path(root, "SAP.lock"), verify = TRUE))
  lock <- rd("SAP.lock")
  expect_match(lock, 'p.adjust(c(p_obtain, p_wait),\n# "holm")', fixed = TRUE)
  expect_match(lock, "90 BUSINESS days", fixed = TRUE)
  am <- rd("SAP_AMENDMENTS.md")
  expect_match(am, "Decision (PI, 2026-12-11): option 2", fixed = TRUE)
})

test_that("no em dash in files touched by this change", {
  for (f in c("R/pe_review_helpers.R", "SAP_AMENDMENTS.md", "SAP.lock",
              "tests/testthat/test-adversarial-holm-primaries.R"))
    expect_false(any(grepl(intToUtf8(8212L), readLines(file.path(root, f), warn = FALSE),
                         fixed = TRUE)), info = f)
})
