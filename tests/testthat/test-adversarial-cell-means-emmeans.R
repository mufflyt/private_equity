# Behavioural tests for pe_cell_means() and pe_absolute_difference() on SYNTHETIC glmmTMB fits
# (statistical analysis plan amendment, PI 2026-12-11: conditional estimated marginal means,
# random effects at zero, svi_z at its sample mean). SYNTHETIC - NOT RESEARCH FINDINGS.
skip_if_not_installed("glmmTMB")
skip_if_not_installed("emmeans")
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "pe_review_helpers.R"))
suppressPackageStartupMessages(library(glmmTMB))

# Same generator as the PI's reference script (mre_int.R); pe and medicaid integer 0/1, as in
# primary_analysis.Rmd's design block.
set.seed(20261211)
n_pair <- 100
d <- expand.grid(pair = factor(1:n_pair), pe = 0:1, medicaid = 0:1)
d$npi <- factor(paste(d$pair, d$pe))
d$svi_z <- rnorm(n_pair)[d$pair]
u <- rnorm(n_pair, 0, 0.5)[d$pair] + rnorm(nlevels(d$npi), 0, 0.5)[d$npi]
d$obtained <- rbinom(nrow(d), 1, plogis(2.5 - 0.3 * d$pe - 0.7 * d$medicaid -
                                         1.5 * d$pe * d$medicaid + 0.2 * d$svi_z + u))
ds <- subset(d, obtained == 1)
ds$business_days <- rnbinom(nrow(ds), size = 2, mu = exp(2.4 + 0.1 * ds$pe + 0.2 * ds$medicaid +
                                                          0.5 * ds$pe * ds$medicaid + 0.1 * ds$svi_z))
dm <- subset(d, medicaid == 1)
fit_wt <- glmmTMB(business_days ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi), family = nbinom2, data = ds)
fit_ob2 <- glmmTMB(obtained ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi), family = binomial, data = d)
fit_ob1 <- glmmTMB(obtained ~ pe + svi_z + (1 | pair), family = binomial, data = dm)
g <- expand.grid(pe = 0:1, medicaid = 0:1)
lin <- function(b, svi) with(g, b[1] + b["pe"] * pe + b["medicaid"] * medicaid +
                                  b["pe:medicaid"] * pe * medicaid + b["svi_z"] * svi)

test_that("wait-time cell means: four rows, equal exp(fixef) at mean svi_z to 1e-8", {
  m <- pe_cell_means(fit_wt)
  expect_equal(nrow(m), 4L)
  expect_equal(m$pe, g$pe)
  expect_equal(m$medicaid, g$medicaid)
  expect_equal(m$response, unname(exp(lin(fixef(fit_wt)$cond, mean(ds$svi_z)))), tolerance = 1e-8)
  expect_true(all(m$asymp.LCL < m$response & m$response < m$asymp.UCL))
})

test_that("obtainment cell means: four rows, equal plogis(fixef) at mean svi_z to 1e-8", {
  m <- pe_cell_means(fit_ob2)
  expect_equal(nrow(m), 4L)
  expect_equal(m$prob, unname(plogis(lin(fixef(fit_ob2)$cond, mean(d$svi_z)))), tolerance = 1e-8)
  expect_true(all(m$prob > 0 & m$prob < 1))
})

test_that("absolute difference equals the plogis difference by hand; PE minus independent", {
  a <- pe_absolute_difference(fit_ob1, level = 0.95)
  b <- fixef(fit_ob1)$cond
  s <- mean(dm$svi_z)
  hand <- plogis(b[1] + b["pe"] + b["svi_z"] * s) - plogis(b[1] + b["svi_z"] * s)
  expect_equal(nrow(a), 1L)
  expect_equal(a$estimate, unname(hand), tolerance = 1e-8)
  expect_match(as.character(a$contrast), "pe1 - pe0")
  # delta-method interval at the requested level
  z <- stats::qnorm(0.975)
  expect_equal(a$asymp.LCL, a$estimate - z * a$SE, tolerance = 1e-8)
  expect_equal(a$asymp.UCL, a$estimate + z * a$SE, tolerance = 1e-8)
  w90 <- pe_absolute_difference(fit_ob1, level = 0.90)
  expect_lt(w90$asymp.UCL - w90$asymp.LCL, a$asymp.UCL - a$asymp.LCL)
})

test_that("the helpers fix the cells with at = 0:1 (integer coding must not be averaged)", {
  flat <- function(f) gsub("\\s+", " ", paste(deparse(f), collapse = " "))
  src <- flat(pe_cell_means)
  expect_match(src, "at = list(pe = 0:1, medicaid = 0:1)", fixed = TRUE)
  expect_match(flat(pe_absolute_difference), "at = list(pe = 0:1)", fixed = TRUE)
})

test_that("primary_analysis.Rmd uses the helpers and no longer calls mysterycall_marginal_effects", {
  rmd <- paste(readLines(file.path(root, "primary_analysis.Rmd"), warn = FALSE), collapse = "\n")
  expect_false(grepl("mysterycall::mysterycall_marginal_effects(", rmd, fixed = TRUE))
  expect_match(rmd, "mm_wait <- pe_cell_means(fit_wt_primary)", fixed = TRUE)
  expect_match(rmd, "mm_obtain <- pe_cell_means(fit_ob_secondary)", fixed = TRUE)
  expect_match(rmd, 'abs_diff <- pe_absolute_difference(fit_ob_primary, level = as.numeric(SAP[["ci_level"]]))', fixed = TRUE)
  rr <- paste(readLines(file.path(root, "rehearsal", "run_rehearsal.R"), warn = FALSE), collapse = "\n")
  expect_false(grepl("rehearsal_marginal_effects", rr, fixed = TRUE))
})
