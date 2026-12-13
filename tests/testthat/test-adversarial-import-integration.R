# The REDCap import (build_study_database_from_redcap.R) carries the four baseline covariates
# and fails closed. Runs the REAL import script on the ACTUAL roster and a SYNTHETIC REDCap export
# in an isolated temp copy; nothing is written to the project root. SYNTHETIC - NOT RESEARCH FINDINGS.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "import_checks.R"))
source(file.path(root, "R", "analysis_gates.R"))

test_that("checked_left_join refuses bad keys and counts unmatched ones", {
  x <- data.frame(k = c("a", "b", "c"), v = 1:3, stringsAsFactors = FALSE)
  y <- data.frame(k = c("a", "b"), w = c(10, 20), stringsAsFactors = FALSE)
  out <- checked_left_join(x, y, by = "k", label = "t1")
  expect_equal(nrow(out), 3L)
  expect_equal(JOIN_LOG$unmatched_keys[JOIN_LOG$join == "t1"], 1L)
  expect_error(checked_left_join(x, rbind(y, y[1, ]), by = "k", label = "t2"), "duplicated key")
  expect_error(checked_left_join(x, y, by = "k", label = "t3", require_all = TRUE), "no match")
  yn <- data.frame(k = c(1, 2), w = 1:2)
  expect_error(checked_left_join(x, yn, by = "k", label = "t4"), "not character")
  expect_error(checked_left_join(x, y, by = "zz", label = "t5"), "no key column")
})

org_src <- file.path(root, "data", "covariates", "control_org_classification.csv")
skip_if_not(file.exists(org_src),
            "needs the gitignored control_org_classification.csv (data test; symlink it from the main checkout)")

stage_import <- function() {
  tmp <- tempfile("pe_import_")
  files <- c("build_study_database_from_redcap.R", "R/pe_helpers.R", "R/analysis_gates.R",
             "R/import_checks.R", "redcap/redcap_slot_crosswalk_400.csv", "redcap/redcap_call_schedule_800.csv",
             "pe_obgyn_final_calling_sheet_200_dedup.csv", "data/covariates/ruca_tract.csv",
             "rehearsal/make_synthetic_redcap_export.R", "analysis_manifest.csv", "SAP.lock")
  for (f in files) {
    dir.create(file.path(tmp, dirname(f)), recursive = TRUE, showWarnings = FALSE)
    file.copy(file.path(root, f), file.path(tmp, f))
  }
  file.copy(org_src, file.path(tmp, "data", "covariates", "control_org_classification.csv"))
  dir.create(file.path(tmp, "manuscript"), showWarnings = FALSE)
  source(file.path(tmp, "rehearsal", "make_synthetic_redcap_export.R"), local = TRUE)
  make_synthetic_redcap_export(file.path(tmp, "redcap", "redcap_slot_crosswalk_400.csv"),
                               file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv"))
  tmp
}
run_import <- function(tmp) {
  log <- file.path(tmp, "import.log")
  st <- system2("Rscript", c("-e", shQuote(sprintf("setwd('%s'); source('build_study_database_from_redcap.R')", tmp))),
                stdout = log, stderr = log,
                env = sprintf("PE_REDCAP_EXPORT=%s", file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")))
  list(ok = identical(st, 0L), log = paste(readLines(log, warn = FALSE), collapse = "\n"),
       out = file.path(tmp, "pe_obgyn_fielded_call_outcomes.csv"),
       report = file.path(tmp, "pe_obgyn_fielded_call_outcomes_import_report.md"))
}
edit_csv <- function(path, f) {
  d <- utils::read.csv(path, colClasses = "character", check.names = FALSE)
  utils::write.csv(f(d), path, row.names = FALSE)
}

test_that("baseline: real roster + synthetic export imports with all four covariates", {
  tmp <- stage_import()
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  expect_equal(nrow(d), 800L)
  expect_true(all(table(d$NPI) == 2L))
  roster <- utils::read.csv(file.path(root, "pe_obgyn_final_calling_sheet_200_dedup.csv"),
                            colClasses = "character", check.names = FALSE)
  expect_setequal(unique(d$NPI), roster$NPI)
  for (v in c("Platform", "clinicians_per_phone", "org_size_resolved", "RUCA", "RUCA_primary", "synthetic"))
    expect_true(v %in% names(d), info = v)
  expect_true(all(d$Platform[d$PE_or_Not == "PE"] != ""))
  expect_true(all(d$org_size_resolved[d$PE_or_Not == "PE"] %in% c("", NA)))
  # CONTRACT CHANGED 2026-12-12. RUCA was complete because every clinician carried a tract,
  # most of them another clinician's. After the linkage was rebuilt, the 7 clinicians whose
  # address no geocoder matched have no tract and so no RUCA (the plan's ruca_missing_rule).
  no_tract <- roster$NPI[is.na(roster$SVI_tract_fips) | !nzchar(roster$SVI_tract_fips)]
  expect_equal(length(no_tract), 7L)
  expect_true(all(d$RUCA[!d$NPI %in% no_tract] %in% c("metropolitan", "micropolitan", "small town", "rural")))
  expect_true(all(d$RUCA[d$NPI %in% no_tract] %in% c("", NA)))
  rep <- paste(readLines(r$report), collapse = "\n")
  expect_match(rep, "| RUCA (SVI_tract_fips) | 800 | 800 | 343 | 1 | NA |", fixed = TRUE)
  expect_match(rep, "analytic_pairs: 156", fixed = TRUE)
  # The output is refused by production mode and accepted by rehearsal mode.
  db <- utils::read.csv(r$out, check.names = FALSE)
  expect_error(gate_analysis_mode(tmp, r$out, db, "production"), "rehearsal or temporary|synthetic")
  expect_true(gate_analysis_mode(tmp, r$out, db, "rehearsal"))
  unlink(tmp, recursive = TRUE)
})

test_that("readiness: the database represents the frozen design, record for record", {
  # Run before any real export is imported: the real import script, the certified roster, a
  # SYNTHETIC export. Every outcome here is invented; what is checked is the structure.
  tmp <- stage_import()
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  roster <- utils::read.csv(file.path(root, "pe_obgyn_final_calling_sheet_200_dedup.csv"),
                            colClasses = "character", check.names = FALSE)
  xw <- utils::read.csv(file.path(root, "redcap", "redcap_slot_crosswalk_400.csv"),
                        colClasses = "character", check.names = FALSE)
  # Record identifiers: exactly the 800 planned, once each, each resolving to the crosswalk's NPI.
  expect_equal(anyDuplicated(d$record_id), 0L)
  expect_setequal(d$record_id, c(xw$medicaid_record_id, xw$bcbs_record_id))
  payer_of <- c(setNames(rep("medicaid", 400), xw$medicaid_record_id), setNames(rep("bcbs", 400), xw$bcbs_record_id))
  npi_of <- c(setNames(xw$NPI, xw$medicaid_record_id), setNames(xw$NPI, xw$bcbs_record_id))
  expect_identical(d$NPI, unname(npi_of[d$record_id]))
  # Call assignments: every clinician has one Medicaid and one commercial record.
  per <- table(d$NPI, tolower(d$payer))
  expect_equal(dim(per), c(400L, 2L)); expect_true(all(per == 1L))
  expect_identical(grepl("medicaid", tolower(d$payer)), unname(payer_of[d$record_id] == "medicaid"))
  # Identity, ownership and pair: the roster's, for every record.
  i <- match(d$NPI, roster$NPI)
  expect_false(anyNA(i))
  expect_identical(d$PE_or_Not, roster$PE_or_Not[i])
  expect_identical(d$ownership, roster$PE_or_Not[i])
  expect_identical(d[["Matched Pair ID"]], roster[["Matched Pair ID"]][i])
  expect_equal(as.vector(table(roster$PE_or_Not)), c(200L, 200L))
  # The certified covariates travel unchanged.
  expect_identical(d$SVI_tract_fips, ifelse(nzchar(roster$SVI_tract_fips[i]), roster$SVI_tract_fips[i], NA))
  expect_equal(as.numeric(d$CDC_SVI_real), as.numeric(roster$CDC_SVI_real[i]))
  expect_identical(d$SVI_geocode_via, ifelse(nzchar(roster$SVI_geocode_via[i]), roster$SVI_geocode_via[i], NA))
  # The analytic population: 156 pairs with both members eligible, 312 clinicians, 624 records.
  both <- tapply(toupper(roster$Eligible) == "TRUE", roster[["Matched Pair ID"]], all)
  analytic <- d[d[["Matched Pair ID"]] %in% names(both)[both], ]
  expect_equal(sum(both), 156L)
  expect_equal(length(unique(analytic$NPI)), 312L)
  expect_equal(as.vector(table(roster$PE_or_Not[roster$NPI %in% analytic$NPI])), c(156L, 156L))
  expect_equal(nrow(analytic), 624L)
  # Missingness rules: an included call has an outcome; a wait time exists only where one was obtained.
  expect_false(anyNA(d$obtained)); expect_true(all(d$obtained %in% c("0", "1")))
  expect_true(all(is.na(d$business_days_until_appointment[d$obtained == "0"]) |
                    d$business_days_until_appointment[d$obtained == "0"] == ""))
  # Nothing here can pass as real: every row says so.
  expect_true(all(d$synthetic == "SYNTHETIC - NOT RESEARCH FINDINGS"))
  unlink(tmp, recursive = TRUE)
})

# ---- the real export's shape, found 2026-12-12: record_id is an autonumber, the slot is the
# code of the physician_name dropdown, four slots held two records, and records loaded from the
# callers' spreadsheet carry their call date in source_call_date with calldate1 blank.

test_that("the import keys on the slot, not on REDCap's record number", {
  tmp <- stage_import()
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  raw <- utils::read.csv(ex, colClasses = "character", check.names = FALSE)
  expect_false(all(raw$record_id == raw$physician_name))      # the generator mirrors production
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  # each record's appointment date followed its slot to the right clinician and payer
  i <- match(d$record_id, raw$physician_name)
  expect_false(anyNA(i))
  expect_identical(d$redcap_record_id, raw$record_id[i])
  expect_identical(ifelse(is.na(d$appointment_date), "", d$appointment_date), raw$appdate[i])
  unlink(tmp, recursive = TRUE)
})

test_that("an export with no slot is refused", {
  tmp <- stage_import()
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  edit_csv(ex, function(d) { d$physician_name[3] <- ""; d })
  r <- run_import(tmp)
  expect_false(r$ok)
  expect_match(r$log, "no slot (`physician_name`) on 1 record", fixed = TRUE)
  unlink(tmp, recursive = TRUE)
})

test_that("two records on one slot stop the import; a signed ledger entry sets one aside", {
  tmp <- stage_import()
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  edit_csv(ex, function(d) { extra <- d[d$physician_name == "300", ]; extra$record_id <- "9001"; rbind(d, extra) })
  r <- run_import(tmp)
  expect_false(r$ok)
  expect_match(r$log, "1 slot\\(s\\) are held by more than one record: slot 300 \\(records [0-9]+, 9001\\)")
  expect_match(r$log, "The import does not choose", fixed = TRUE)
  expect_false(file.exists(r$out))
  led <- file.path(tmp, "config", "redcap_retired_records.csv")
  dir.create(dirname(led), showWarnings = FALSE)
  writeLines(c("redcap_record_id,slot,reason,decided_by,decided_on", "9001,300,,PI,2026-12-13"), led)
  r <- run_import(tmp)                                          # no reason given
  expect_false(r$ok); expect_match(r$log, "lacks a reason, a name or a date")
  writeLines(c("redcap_record_id,slot,reason,decided_by,decided_on", "9001,301,duplicate entry,PI,2026-12-13"), led)
  r <- run_import(tmp)                                          # wrong slot for that record
  expect_false(r$ok); expect_match(r$log, "not in the export on that slot")
  writeLines(c("redcap_record_id,slot,reason,decided_by,decided_on", "9001,300,duplicate entry,PI,2026-12-13"), led)
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  expect_match(r$log, "Records set aside by the retired-records ledger: 1", fixed = TRUE)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  expect_equal(nrow(d), 800L); expect_false("9001" %in% d$redcap_record_id)
  unlink(tmp, recursive = TRUE)
})

test_that("a signed adjudication entry excludes a call and keeps the REDCap code; unsigned is refused", {
  tmp <- stage_import()
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  slot <- with(utils::read.csv(ex, colClasses = "character"), physician_name[which(nzchar(appdate) & exclusions == "0")[1]])
  led <- file.path(tmp, "config", "redcap_adjudicated_exclusions.csv")
  dir.create(dirname(led), showWarnings = FALSE)
  writeLines(c("slot,reason,decided_by,decided_on", sprintf("%s,contradictory fields,,2026-12-13", slot)), led)
  r <- run_import(tmp)                                          # nobody signed it
  expect_false(r$ok); expect_match(r$log, "lacks a reason, a name or a date")
  writeLines(c("slot,reason,decided_by,decided_on", sprintf("%s,contradictory fields,PI,2026-12-13", slot)), led)
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  k <- d$record_id == slot
  expect_equal(d$exclusions[k], "99"); expect_equal(d$exclusions_redcap[k], "0")
  expect_true(is.na(d$obtained[k]) || d$obtained[k] == "")
  expect_true(is.na(d$business_days_until_appointment[k]) || d$business_days_until_appointment[k] == "")
  expect_identical(d$exclusions[!k], d$exclusions_redcap[!k])
  utils::capture.output(g <- suppressMessages(gate_outcome_inputs(utils::read.csv(r$out, check.names = FALSE, colClasses = c(NPI = "character")))))
  expect_gte(g$excluded, 1L)                                    # the analysis gate accepts it as an excluded call
  unlink(tmp, recursive = TRUE)
})

test_that("a spreadsheet-sourced record takes its call date from source_call_date", {
  tmp <- stage_import()
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  moved <- NULL
  edit_csv(ex, function(d) { d$source_call_date <- ""; k <- which(nzchar(d$appdate))[1:50]
    moved <<- d$physician_name[k]; d$source_call_date[k] <- d$calldate1[k]; d$calldate1[k] <- ""; d })
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  m <- d$record_id %in% moved
  expect_true(all(d$call_date_source[m] == "source_call_date"))
  expect_true(all(d$call_date_source[!m] == "calldate1"))
  expect_false(anyNA(d$business_days_until_appointment[m]))   # the wait is still computed
  unlink(tmp, recursive = TRUE)
})

test_that("protocol deviations are flagged on every call and nothing is dropped", {
  # PI ruling 2026-12-13: reversed insurance order, short intervals, same-day calls, calls
  # outside the window, missing call time and missing caller are retained, flagged and counted.
  tmp <- stage_import()
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  xw <- utils::read.csv(file.path(tmp, "redcap", "redcap_slot_crosswalk_400.csv"), colClasses = "character")
  a <- xw[1, ]; b <- xw[2, ]; cc <- xw[3, ]
  edit_csv(ex, function(d) {
    d$initials <- "AB"
    # clinician a: both calls on one day, one of them at 18:30 with no caller
    d$calldate1[d$physician_name == a$medicaid_record_id] <- "2027-01-11 18:30"
    d$calldate1[d$physician_name == a$bcbs_record_id]     <- "2027-01-11 09:00"
    d$initials[d$physician_name == a$medicaid_record_id]  <- ""
    # clinician b: one day apart
    d$calldate1[d$physician_name == b$medicaid_record_id] <- "2027-01-11 09:00"
    d$calldate1[d$physician_name == b$bcbs_record_id]     <- "2027-01-12 09:00"
    # clinician c: four days apart, Medicaid first
    d$calldate1[d$physician_name == cc$medicaid_record_id] <- "2027-01-11 09:00"
    d$calldate1[d$physician_name == cc$bcbs_record_id]     <- "2027-01-15 09:00"
    d })
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  expect_equal(nrow(d), 800L)                                   # nothing dropped
  g <- function(npi, payer, col) d[[col]][d$NPI == npi & d$payer == payer]
  expect_equal(g(a$NPI, "Medicaid", "dev_same_day"), "TRUE"); expect_equal(g(a$NPI, "Medicaid", "dev_under_48h"), "TRUE")
  expect_equal(g(a$NPI, "Medicaid", "dev_outside_window"), "TRUE"); expect_equal(g(a$NPI, "BCBS", "dev_outside_window"), "FALSE")
  expect_equal(g(a$NPI, "Medicaid", "dev_caller_missing"), "TRUE"); expect_equal(g(a$NPI, "BCBS", "dev_caller_missing"), "FALSE")
  expect_true(is.na(g(a$NPI, "Medicaid", "order_actual_first")) || g(a$NPI, "Medicaid", "order_actual_first") == "")
  expect_equal(g(b$NPI, "Medicaid", "dev_under_48h"), "TRUE"); expect_equal(g(b$NPI, "Medicaid", "dev_same_day"), "FALSE")
  expect_equal(g(cc$NPI, "Medicaid", "interval_days"), "4"); expect_equal(g(cc$NPI, "Medicaid", "dev_under_48h"), "FALSE")
  expect_equal(g(cc$NPI, "BCBS", "order_actual_first"), "Medicaid"); expect_equal(g(cc$NPI, "BCBS", "called_second"), "TRUE")
  sch <- utils::read.csv(file.path(tmp, "redcap", "redcap_call_schedule_800.csv"), colClasses = "character")
  assigned <- if (grepl("medicaid", tolower(sch$first_arm[sch$first_record_id %in% c(cc$medicaid_record_id, cc$bcbs_record_id)]))) "Medicaid" else "BCBS"
  expect_equal(g(cc$NPI, "BCBS", "order_assigned_first"), assigned)
  expect_equal(g(cc$NPI, "BCBS", "dev_order_reversed"), as.character(assigned != "Medicaid"))
  led <- utils::read.csv(sub("\\.csv$", "_deviation_ledger.csv", r$out))
  expect_setequal(led$deviation, c("dev_order_reversed", "dev_same_day", "dev_under_48h", "dev_call_time_missing",
                                   "dev_outside_window", "dev_caller_missing"))
  expect_true(all(led$disposition == "retained (PI ruling 2026-12-13)"))
  # the synthetic calls fall on five weekdays, so other clinicians are same-day by chance too
  expect_equal(led$calls[led$deviation == "dev_same_day"], sum(d$dev_same_day == "TRUE"))
  expect_gte(led$calls[led$deviation == "dev_same_day"], 2L)
  unlink(tmp, recursive = TRUE)
})

test_that("a duplicated crosswalk row stops the import", {
  tmp <- stage_import()
  edit_csv(file.path(tmp, "redcap", "redcap_slot_crosswalk_400.csv"), function(d) rbind(d, d[5, ]))
  r <- run_import(tmp)
  expect_false(r$ok)
  expect_match(r$log, "exactly 2 rows|duplicated key")
  expect_false(file.exists(r$out))
  unlink(tmp, recursive = TRUE)
})

test_that("a roster NPI missing from the crosswalk stops the import", {
  tmp <- stage_import()
  xw <- file.path(tmp, "redcap", "redcap_slot_crosswalk_400.csv")
  gone <- utils::read.csv(xw, colClasses = "character")$NPI[7]
  edit_csv(xw, function(d) d[d$NPI != gone, ])
  # its two records are no longer in the crosswalk, so drop them from the export too
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  keep <- utils::read.csv(xw, colClasses = "character")
  edit_csv(ex, function(d) d[d$physician_name %in% c(keep$medicaid_record_id, keep$bcbs_record_id), ])
  r <- run_import(tmp)
  expect_false(r$ok)
  expect_match(r$log, "roster NPI\\(s\\) absent from the output")
  expect_match(r$log, gone, fixed = TRUE)
  unlink(tmp, recursive = TRUE)
})

test_that("a duplicated org npi stops the import", {
  tmp <- stage_import()
  edit_csv(file.path(tmp, "data", "covariates", "control_org_classification.csv"),
           function(d) rbind(d, d[1, ]))
  r <- run_import(tmp)
  expect_false(r$ok)
  expect_match(r$log, "org_size_resolved \\(NPI\\)\\] 1 duplicated key")
  unlink(tmp, recursive = TRUE)
})

test_that("a tract absent from the RUCA file is reported as unmatched, not dropped", {
  tmp <- stage_import()
  rf <- file.path(tmp, "data", "covariates", "ruca_tract.csv")
  first <- utils::read.csv(rf, colClasses = "character")$tract_geoid[1]
  edit_csv(rf, function(d) d[-1, ])
  r <- run_import(tmp)
  expect_true(r$ok, info = r$log)
  d <- utils::read.csv(r$out, colClasses = "character", check.names = FALSE)
  expect_equal(nrow(d), 800L)
  hit <- d$SVI_tract_fips == first
  expect_true(any(hit))
  expect_true(all(d$RUCA[hit] %in% c("", NA)))
  rep <- paste(readLines(r$report), collapse = "\n")
  expect_match(rep, "| RUCA (SVI_tract_fips) | 800 | 800 | 342 | 2 |", fixed = TRUE)
  expect_match(rep, first, fixed = TRUE)
  unlink(tmp, recursive = TRUE)
})
