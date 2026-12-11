# Adversarial tests for the Holm adjustment across the two primary outcomes (statistical
# analysis plan amendment, PI 2026-12-11). Synthetic p-values only. Every numeric test executes
# holm_primaries() and compares with stats::p.adjust(method = "holm").
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "pe_review_helpers.R"))
rd <- function(f) paste(readLines(file.path(root, f), warn = FALSE), collapse = "\n")

SAP <- mysterycall::mysterycall_read_sap(file.path(root, "SAP.lock"), verify = TRUE)
FAM <- c("obtainment_primary_estimand", "waittime_primary_estimand")
pp <- function(a, b) stats::setNames(c(a, b), FAM)
ref <- function(a, b) stats::p.adjust(pp(a, b), method = "holm")

test_that("SAP.lock names holm and exactly the two primary estimands", {
  expect_identical(trimws(SAP[["multiplicity_method"]]), "holm")
  expect_identical(trimws(strsplit(SAP[["multiplicity_family_primary"]], ",")[[1]]), FAM)
  expect_identical(trimws(SAP[["multiplicity_alpha"]]), trimws(SAP[["alpha"]]))
})

test_that("values equal p.adjust holm: unordered, tied, very small, near 0.05", {
  cases <- list(c(0.03, 0.04), c(0.04, 0.03), c(0.6, 0.01), c(0.02, 0.02), c(1e-300, 1),
                c(1e-12, 3e-12), c(0.025, 0.049), c(0.0251, 0.049), c(0.024, 0.051),
                c(0.049, 0.049), c(0.05, 0.05), c(0, 0), c(1, 1), c(0.8, 0.9))
  for (x in cases) {
    h <- holm_primaries(pp(x[1], x[2]), SAP)
    expect_equal(h, ref(x[1], x[2]), info = paste(x, collapse = ","))
    expect_true(all(h >= 0 & h <= 1))
  }
  # Near 0.05: the decision flips exactly where Holm says it should.
  expect_true(all(holm_primaries(pp(0.024, 0.049), SAP) < 0.05))
  expect_false(holm_primaries(pp(0.026, 0.049), SAP)[["obtainment_primary_estimand"]] < 0.05)
  expect_equal(unname(holm_primaries(pp(0.03, 0.04), SAP)), c(0.06, 0.06))
})

test_that("random p: matches p.adjust, bounded, never below raw", {
  set.seed(11)
  for (i in 1:300) {
    x <- stats::runif(2)^3
    h <- holm_primaries(pp(x[1], x[2]), SAP)
    expect_equal(h, ref(x[1], x[2]))
    expect_true(all(h >= pp(x[1], x[2]) & h <= 1))
  }
})

test_that("names are preserved and input order does not matter", {
  x <- c(waittime_primary_estimand = 0.01, obtainment_primary_estimand = 0.2)
  h <- holm_primaries(x, SAP)
  expect_named(h, names(x))
  expect_equal(h[FAM], holm_primaries(x[FAM], SAP))
})

test_that("a single hypothesis or a wrong family is refused", {
  expect_error(holm_primaries(c(obtainment_primary_estimand = 0.01), SAP), "multiplicity_family_primary")
  expect_error(holm_primaries(c(waittime_primary_estimand = 0.01), SAP), "multiplicity_family_primary")
  expect_error(holm_primaries(c(pp(0.1, 0.2), obtainment_secondary_estimand = 0.3), SAP),
               "multiplicity_family_primary")
  expect_error(holm_primaries(c(obtainment = 0.1, wait_time = 0.2), SAP), "multiplicity_family_primary")
  expect_error(holm_primaries(c(0.1, 0.2), SAP), "multiplicity_family_primary")
  expect_error(holm_primaries(c(obtainment_primary_estimand = 0.1, obtainment_primary_estimand = 0.2), SAP),
               "multiplicity_family_primary")
  expect_error(holm_primaries(numeric(0), SAP), "multiplicity_family_primary")
})

test_that("an unavailable primary stops and cites the plan; no single-test correction", {
  expect_error(holm_primaries(pp(NA, 0.01), SAP), "unavailable for obtainment_primary_estimand.*SAP.lock")
  expect_error(holm_primaries(pp(0.01, NaN), SAP), "unavailable for waittime_primary_estimand")
})

test_that("hostile values and types are refused", {
  expect_error(holm_primaries(pp(1.01, 0.1), SAP), "\\[0, 1\\]")
  expect_error(holm_primaries(pp(0.1, -0.001), SAP), "\\[0, 1\\]")
  expect_error(holm_primaries(pp(Inf, 0.1), SAP), "\\[0, 1\\]")
  expect_error(holm_primaries(stats::setNames(c("0.1", "0.2"), FAM), SAP), "multiplicity_family_primary")
  expect_error(holm_primaries(stats::setNames(c(TRUE, FALSE), FAM), SAP), "multiplicity_family_primary")
})

test_that("method and family come from the plan: a tampered plan is refused", {
  bad <- SAP
  bad$multiplicity_method <- "bonferroni"
  expect_error(holm_primaries(pp(0.1, 0.2), bad), "approved method is holm")
  bad <- SAP
  bad$multiplicity_family_primary <- "obtainment_primary_estimand"
  expect_error(holm_primaries(pp(0.1, 0.2), bad), "multiplicity_family_primary")
  bad <- SAP
  bad$multiplicity_family_primary <- "obtainment_primary_estimand, obtainment_secondary_estimand"
  expect_error(holm_primaries(pp(0.1, 0.2), bad), "multiplicity_family_primary")
  expect_error(holm_primaries(pp(0.1, 0.2), list()), "SAP.lock")
})

test_that("primary_analysis.Rmd and the manuscript call holm_primaries() with the plan", {
  rmd <- rd("primary_analysis.Rmd")
  expect_match(rmd, "holm_primaries(\n  c(obtainment_primary_estimand = effects$p_value[1], waittime_primary_estimand = effects$p_value[2]), SAP)", fixed = TRUE)
  expect_match(rmd, "t4$p_holm <- c(holm_primaries(", fixed = TRUE)
  expect_false(grepl("p.adjust(", rmd, fixed = TRUE))
  qmd <- rd("manuscript/private_equity_manuscript.qmd")
  expect_match(qmd, "S$holm <- holm_primaries(c(obtainment_primary_estimand = S$ob_p, waittime_primary_estimand = S$wt_p), SAP)", fixed = TRUE)
  prose <- regmatches(qmd, gregexpr("Holm-adjusted \\*P\\*[^;)]*", qmd))[[1]]
  expect_gte(length(prose), 4)
  for (x in prose) expect_match(x, "`r pv(S$holm_", fixed = TRUE)
  expect_false(grepl("Holm-adjusted \\*P\\* *[=<]? *\\.?[0-9]", qmd))
  expect_false(grepl("Limitations placeholder, multiplicity", qmd, fixed = TRUE))
})

test_that("no em dash in files touched by this change", {
  for (f in c("R/pe_review_helpers.R", "SAP_AMENDMENTS.md", "SAP.lock",
              "tests/testthat/test-adversarial-holm-primaries.R"))
    expect_false(any(grepl(intToUtf8(8212L), readLines(file.path(root, f), warn = FALSE),
                         fixed = TRUE)), info = f)
})
