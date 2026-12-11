# Fail-closed input gates on the outcomes file (duplicate calls, unapproved payer, NPI checksum,
# missing outcome, synthetic provenance). Behavioural tests on SYNTHETIC rows only; invented NPIs.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "analysis_gates.R"))

# Four invented NPIs that pass the Luhn checksum (verified below), two calls each.
NPIS <- c("1234567893", "1245319599", "1000000004", "1999999984")
good <- function() data.frame(NPI = rep(NPIS, each = 2), payer = rep(c("Medicaid", "BCBS"), 4),
                              obtained = c(1L, 0L, 1L, 1L, 0L, 0L, 1L, 0L), stringsAsFactors = FALSE)

test_that("fixture NPIs are checksum-valid and valid input passes unchanged", {
  expect_true(all(mysterynpi::npi_luhn_ok(NPIS)))
  d <- good()
  expect_type(gate_outcome_inputs(d), "list")
  expect_identical(d, good())
})

test_that("duplicate call rows are refused, not de-duplicated", {
  d <- good()
  expect_error(gate_outcome_inputs(rbind(d, d[3, ])), "duplicated call row")
  d$NPI[3] <- paste0(" ", d$NPI[3])  # whitespace does not hide a duplicate
  expect_error(gate_outcome_inputs(rbind(d, good()[3, ])), "duplicated call row")
})

test_that("a payer outside the approved set is refused, not recoded", {
  for (bad in c("Medicare", "medicaid", "", NA)) {
    d <- good()
    d$payer[2] <- bad
    expect_error(gate_outcome_inputs(d), "payer outside the approved set", info = format(bad))
  }
  d <- good()
  d$payer <- factor(d$payer, levels = c("Medicaid", "BCBS", "Medicare"))
  d$payer[2] <- "Medicare"
  expect_error(gate_outcome_inputs(d), "Medicare")
})

test_that("an NPI failing the Luhn checksum, short, or missing is refused", {
  for (bad in c("1234567890", "123456789", "abcdefghij", NA)) {
    d <- good()
    d$NPI[c(1, 2)] <- bad
    expect_error(gate_outcome_inputs(d), "Luhn checksum", info = format(bad))
  }
  d <- good()
  d$NPI <- as.numeric(d$NPI)  # numeric NPIs that are valid still pass
  expect_type(gate_outcome_inputs(d), "list")
})

test_that("a missing or non-binary outcome is refused before fitting", {
  for (bad in list(NA, 2L, "yes", -1L)) {
    d <- good()
    d$obtained <- as.character(d$obtained)
    d$obtained[5] <- as.character(bad)
    expect_error(gate_outcome_inputs(d), "missing or non-binary outcome", info = format(bad))
  }
  d <- good()
  d$obtained <- NULL
  expect_error(gate_outcome_inputs(d), "Missing column")
  expect_error(gate_outcome_inputs(good()[0, ]), NA)  # empty frame: nothing to refuse
})

test_that("production refuses every synthetic provenance marker", {
  r <- tempfile("pe_prod_")
  dir.create(file.path(r, ".git"), recursive = TRUE)
  p <- file.path(r, OUTCOMES_FILE)
  utils::write.csv(good(), p, row.names = FALSE)
  env <- environment(gate_analysis_mode)
  orig <- get("in_rehearsal_area", envir = env)
  assign("in_rehearsal_area", function(path) FALSE, envir = env)  # isolate the data rules
  on.exit(assign("in_rehearsal_area", orig, envir = env), add = TRUE)
  expect_true(gate_analysis_mode(r, p, good(), "production"))
  d <- good(); d$synthetic <- "x"
  expect_error(gate_analysis_mode(r, p, d, "production"), "synthetic")
  d <- good(); attr(d, "synthetic") <- TRUE
  expect_error(gate_analysis_mode(r, p, d, "production"), "synthetic")
  d <- good(); attr(d$obtained, "synthetic") <- TRUE
  expect_error(gate_analysis_mode(r, p, d, "production"), "synthetic")
  d <- good(); d$note <- "row is SYNTHETIC"
  expect_error(gate_analysis_mode(r, p, d, "production"), "SYNTHETIC")
  # path markers: a rehearsal/ directory or the temp directory (real location rule)
  assign("in_rehearsal_area", orig, envir = env)
  expect_error(gate_analysis_mode(r, p, good(), "production"), "rehearsal or temporary")
})

test_that("primary_analysis.Rmd runs the input gate before any model fit", {
  rmd <- readLines(file.path(root, "primary_analysis.Rmd"), warn = FALSE)
  g <- grep("^gate_outcome_inputs\\(db\\)", rmd)
  expect_length(g, 1)
  expect_lt(g, min(grep("glmmTMB\\(", rmd)))
  expect_lt(min(grep("gate_analysis_mode\\(root, DB_PATH, db\\)", rmd)), min(grep("glmmTMB\\(", rmd)))
})
