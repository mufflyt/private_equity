# Roster quantities from their authoritative files, kept distinct from outcome-complete analysed
# counts. Values verified by the lead on 2026-12-11 against the approved roster.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "roster_counts.R"))
SAP <- mysterycall::mysterycall_read_sap(file.path(root, "SAP.lock"), verify = TRUE)
rc <- roster_counts(root)

test_that("roster counts on the approved roster", {
  expect_identical(rc$roster_fielded_physicians, 400L)
  expect_identical(rc$roster_fielded_pairs, 200L)
  expect_identical(rc$roster_planned_calls, 800L)  # distinct record ids in the call schedule
  expect_identical(rc$roster_planned_calls_per_physician, 2L)
  expect_identical(rc$roster_eligible_physicians, 355L)
  expect_identical(rc$roster_eligible_pairs, 156L)
  expect_identical(as.integer(SAP[["analytic_population_n_pairs"]]), rc$roster_eligible_pairs)
  expect_true(gate_roster_counts(rc, SAP))
})

test_that("sensitivity_8 leaves 36 of the 156 analysed pairs on the roster", {
  skip_if_not(file.exists(file.path(root, "data", "covariates", "control_org_classification.csv")),
              "needs the gitignored control_org_classification.csv (data test)")
  expect_identical(rc$roster_sensitivity_8_pairs, 36L)
})

test_that("the gate refuses a plan or schedule that disagrees with the roster", {
  bad <- SAP; bad$analytic_population_n_pairs <- "157"
  expect_error(gate_roster_counts(rc, bad), "analytic_population_n_pairs = 157")
  r2 <- rc; r2$roster_planned_calls_per_physician <- 1:2
  expect_error(gate_roster_counts(r2, SAP), "exactly 2 calls")
  r3 <- rc; r3$roster_schedule_rows <- 399L
  expect_error(gate_roster_counts(r3, SAP), "399 rows for 400")
  tmp <- tempfile(fileext = ".csv")
  sch <- utils::read.csv(file.path(root, "redcap", "redcap_call_schedule_800.csv"), colClasses = "character", check.names = FALSE)
  sch$second_record_id[1] <- ""
  utils::write.csv(sch, tmp, row.names = FALSE)
  r4 <- roster_counts(root, schedule_path = tmp)
  expect_identical(r4$roster_planned_calls, 799L)
  expect_error(gate_roster_counts(r4, SAP), "exactly 2 calls")
})

test_that("roster and analysed counts are named apart and the manuscript reads the roster ones", {
  expect_true(all(startsWith(setdiff(names(rc), "sources"), "roster_")))
  qmd <- paste(readLines(file.path(root, "manuscript", "private_equity_manuscript.qmd"), warn = FALSE), collapse = "\n")
  expect_match(qmd, "S$n_total <- RC$roster_fielded_physicians; S$n_pairs <- RC$roster_fielded_pairs", fixed = TRUE)
  expect_false(grepl("S$n_total <- nrow(", qmd, fixed = TRUE))
  expect_false(grepl("S$n_total / 2", qmd, fixed = TRUE))
  ql <- strsplit(qmd, "\n")[[1]]
  expect_false(any(grepl("RC\\$analysed|S\\$n_(total|pairs) <- [^#]*analysed", ql)))
  helpers <- paste(readLines(file.path(root, "R", "pe_review_helpers.R"), warn = FALSE), collapse = "\n")
  expect_match(helpers, "flow <- list(analysed_call_rows = nrow(db)", fixed = TRUE)
  env <- new.env(); sys.source(file.path(root, "R", "pe_review_helpers.R"), envir = env)
  expect_false(any(grepl("roster_", deparse(env$apply_call_exclusions))))
})
