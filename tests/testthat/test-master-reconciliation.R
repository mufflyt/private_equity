# Targets build_master_reconciled_dataset.R and R/redcap_reconcile.R: the claim that the
# 800-encounter master dataset loses nothing the spreadsheet or REDCap held, and that the
# import file cannot be rejected by REDCap or duplicate an existing record.
#
# The mapping gate (last block) is the important one. The spreadsheet -> REDCap translation was
# derived from the 272 encounters Taylor had already keyed in by hand; these tests re-derive it
# from whatever export is on disk and fail if the rules stop reproducing her coding. That turns
# a set of regexes into a checkable claim rather than a layer of guesses.

repo <- normalizePath(file.path(dirname(attr(body(function() NULL), "srcfile")$filename %||% "."), "..", ".."),
                      mustWork = FALSE)
if (!dir.exists(file.path(repo, "R"))) repo <- normalizePath(".", mustWork = FALSE)
while (!file.exists(file.path(repo, "R", "pe_helpers.R")) && dirname(repo) != repo) repo <- dirname(repo)

p <- function(...) file.path(repo, ...)
source(p("R", "pe_helpers.R"))
source(p("R", "redcap_reconcile.R"))
suppressMessages({library(dplyr); library(stringr)})

read_q <- function(f) utils::read.csv(f, check.names = FALSE, colClasses = "character")

# The artifact tests need a migration directory; the pure-function tests do not. Skipping the
# WHOLE file when recovery/ is absent meant none of this ran in CI -- recovery/ is gitignored,
# so CI never has one, and the date parsing, exclusion coding and code encoders went untested
# on every commit. Only the artifact tests skip now.
mig <- sort(list.dirs(p("recovery"), recursive = FALSE))
mig <- mig[grepl("migration_", basename(mig))]
HAVE_ARTIFACTS <- length(mig) > 0L
need_artifacts <- function() {
  if (!HAVE_ARTIFACTS) testthat::skip("no recovery/migration_* directory; run build_master_reconciled_dataset.R")
}
DIR <- if (HAVE_ARTIFACTS) utils::tail(mig, 1) else NA_character_
one     <- function(pat) { f <- list.files(DIR, pat, full.names = TRUE); stopifnot(length(f) == 1); f }
if (HAVE_ARTIFACTS) {
  master  <- read_q(one("^03_master_reconciled_dataset.*csv$"))
  import  <- read_q(one("^04_redcap_import.*csv$"))
  excepts <- read_q(one("^05_reconciliation_exceptions.*csv$"))
  dict0   <- read_q(one("^01_original_data_dictionary.*csv$"))
  dict1   <- read_q(one("^02_revised_data_dictionary.*csv$"))
  sheet   <- read_q(list.files(file.path(DIR, "00_snapshots"), "^source_spreadsheet.*csv$", full.names = TRUE))
  rcexp   <- read_q(list.files(file.path(DIR, "00_snapshots"), "^source_redcap_export.*csv$", full.names = TRUE))
}

# ---------------------------------------------------------------- structure (3)

testthat::test_that("the master dataset is exactly the 800 planned encounters, once each", {
  need_artifacts()
  testthat::expect_equal(nrow(master), 800L)
  testthat::expect_equal(sort(as.integer(master$study_call_id)), 1:800)
  testthat::expect_false(any(duplicated(master$study_call_id)))
})

testthat::test_that("every encounter carries its ownership and matched-pair assignment", {
  need_artifacts()
  # Without these the exposure variable is absent and the study has no comparison to make.
  testthat::expect_false(any(blank(master$ownership)))
  testthat::expect_false(any(blank(master$pair_id)))
  testthat::expect_true(all(master$ownership %in% c("1", "2", "3")))
  # 400 clinicians in 200 matched pairs, both arms each: every pair id appears 4 times.
  testthat::expect_true(all(table(master$pair_id) == 4L))
})

testthat::test_that("the arm split is 400/400 and follows the slot number", {
  need_artifacts()
  testthat::expect_equal(sum(master$insurance_arm == "Medicaid"), 400L)
  slot <- as.integer(master$study_call_id)
  testthat::expect_true(all((slot <= 400) == (master$insurance_arm == "Medicaid")))
})

# ---------------------------------------------------------------- no data loss (4)

testthat::test_that("no non-empty spreadsheet Notes cell is dropped", {
  need_artifacts()
  # source_notes is the verbatim cell. This is the test that would have caught the original
  # failure mode: Notes being consumed into appdate and then discarded.
  s <- sheet[!is.na(sheet$`REDCap ID`) & !blank(sheet$Notes), ]
  m <- master[match(s$`REDCap ID`, master$study_call_id), ]
  testthat::expect_equal(nrow(s), sum(!blank(m$source_notes)))
  testthat::expect_equal(str_squish(s$Notes), str_squish(m$source_notes))
})

testthat::test_that("every appointment date recoverable from the sheet survives into appdate", {
  need_artifacts()
  # The primary outcome. Any row where the sheet holds a parseable date but the master's
  # appdate is blank is a lost appointment, unless it was raised as an exception.
  s    <- sheet[!is.na(sheet$`REDCap ID`), ]
  got  <- parse_appointment_date(s$Notes)
  have <- !is.na(got)
  m    <- master[match(s$`REDCap ID`[have], master$study_call_id), ]
  lost <- m$study_call_id[blank(m$appdate)]
  testthat::expect_true(all(lost %in% excepts$study_call_id),
                        info = paste("silently lost appointment dates at slots:",
                                     paste(setdiff(lost, excepts$study_call_id), collapse = ", ")))
})

testthat::test_that("no value already in REDCap is overwritten or dropped by the master", {
  need_artifacts()
  # REDCap is the authority, so for every record it holds, the master must agree on every
  # field the master claims. Disagreement means the authority rule was not applied.
  # Restricted to slots held by exactly ONE record. Six slots were entered twice and the two
  # copies disagree on medicaid_status; the master necessarily matches only one of them, and
  # which one is the PI's call -- all six are in the exception table as duplicate_redcap_record.
  solo <- names(which(table(rcexp$physician_name) == 1L))
  rc1  <- rcexp[rcexp$physician_name %in% solo, ]
  for (f in c("contacted1", "exclusions", "medicaid_status")) {
    j <- merge(rc1[, c("physician_name", f)], master[, c("study_call_id", f)],
               by.x = "physician_name", by.y = "study_call_id", suffixes = c("_rc", "_m"))
    keep <- !blank(j[[paste0(f, "_rc")]])
    testthat::expect_equal(j[[paste0(f, "_m")]][keep], j[[paste0(f, "_rc")]][keep],
                           info = paste("master disagrees with REDCap on", f))
  }
})

testthat::test_that("every sheet outcome is represented, and nothing is invented", {
  need_artifacts()
  s <- sheet[!is.na(sheet$`REDCap ID`) & !blank(sheet$Outcome), ]
  m <- master[match(s$`REDCap ID`, master$study_call_id), ]
  testthat::expect_false(any(blank(m$call_outcome)))
  testthat::expect_equal(m$call_outcome, normalize_outcome(s$Outcome))
  # Nothing in the master that the sheet and REDCap both lack.
  invented <- master[master$data_source == "not_yet_called" & !blank(master$contacted1), ]
  testthat::expect_equal(nrow(invented), 0L)
})

# ---------------------------------------------------------------- the import is safe (5)

testthat::test_that("the import never touches a slot REDCap already holds", {
  need_artifacts()
  # The 6 slots in REDCap but unmarked on the sheet are exactly how a naive upload
  # double-enters calls. Nothing else in this suite catches that.
  testthat::expect_equal(intersect(import$physician_name, rcexp$physician_name), character(0))
})

testthat::test_that("the import carries no value REDCap would reject", {
  need_artifacts()
  # Verified live against project 40415 on 2026-12-02: every out-of-range code is refused and
  # the whole batch is rolled back, so one bad cell costs the entire upload.
  ok <- function(v, allowed) all(blank(v) | v %in% allowed)
  testthat::expect_true(ok(import$contacted1, c("0", "1", "99")))
  testthat::expect_true(ok(import$medicaid_status, as.character(1:4)))
  # The choice list runs 0,1,2,3,5,6,7,8,9,10. There is NO code 4.
  testthat::expect_true(ok(import$exclusions, as.character(c(0:3, 5:10))))
  testthat::expect_false(any(import$exclusions == "4", na.rm = TRUE))
  testthat::expect_true(all(as.integer(import$physician_name) %in% 1:800))
  testthat::expect_true(ok(import$ownership, c("1", "2", "3")))
  d <- import$appdate[!blank(import$appdate)]
  testthat::expect_true(all(grepl("^\\d{4}-\\d{2}-\\d{2}$", d)))
})

testthat::test_that("no blank cell in the import is the literal string NA", {
  need_artifacts()
  # readr::write_csv defaults to na = "NA". With that default the first build emitted "NA" into
  # 451 notes cells and 71 appdate cells: REDCap stores the text "NA" in a free-text field
  # (silent corruption) and rejects it in a date field (the whole batch fails). Blank must be
  # blank -- and with overwriteBehavior=normal a blank is ignored rather than erasing anything.
  raw <- readLines(one("^04_redcap_import.*csv$"))
  testthat::expect_false(any(grepl('(^|,)"?NA"?(,|$)', raw)))
  for (f in c("appdate", "notes", "contacted1", "exclusions", "medicaid_status")) {
    testthat::expect_false(any(import[[f]] == "NA"), info = f)
  }
})

testthat::test_that("the import fabricates no call timestamp", {
  need_artifacts()
  # calldate1 is datetime_mdy and the sheet has no time component. Emitting 00:00 for 524 rows
  # would invent the anchor the primary outcome is measured from.
  testthat::expect_false("calldate1" %in% names(import))
  testthat::expect_true(all(blank(master$calldate1[master$data_source == "spreadsheet_import"])))
})

testthat::test_that("the import uses a placeholder record id, not a real one", {
  need_artifacts()
  # A blank record_id is rejected outright ("The record id field (record_id) is missing"), and
  # a real-looking id without forceAutoNumber would OVERWRITE production records 1..N.
  testthat::expect_true(all(as.integer(import$record_id) >= 90000L))
  testthat::expect_false(any(import$record_id %in% rcexp$record_id))
})

testthat::test_that("every row held back from the import has a stated reason", {
  need_artifacts()
  held <- master$study_call_id[master$data_source != "not_yet_called" &
                               !master$study_call_id %in% import$study_call_id &
                               master$in_redcap == "FALSE"]
  testthat::expect_true(all(held %in% excepts$study_call_id))
})

# ---------------------------------------------------------------- the dictionary (2)

testthat::test_that("the revised dictionary preserves every existing field, in order", {
  need_artifacts()
  # A renamed field orphans its data; a reordered choice list silently re-labels it.
  n <- nrow(dict0)
  testthat::expect_true(nrow(dict1) > n)
  testthat::expect_equal(dict1[[1]][seq_len(n)], dict0[[1]])
  for (col in c("Field Type", "Choices, Calculations, OR Slider Labels")) {
    testthat::expect_equal(dict1[[col]][seq_len(n)], dict0[[col]], info = col)
  }
})

testthat::test_that("the proposed fields do not collide with existing names", {
  need_artifacts()
  added <- dict1[[1]][-seq_len(nrow(dict0))]
  testthat::expect_equal(intersect(added, dict0[[1]]), character(0))
  testthat::expect_false(any(duplicated(dict1[[1]])))
})

# ---------------------------------------------------------------- migration certification (4)

testthat::test_that("the revised dictionary preserves EVERY attribute, not just name and type", {
  need_artifacts()
  # Branching logic, validation bounds, the required flag, the identifier flag and annotations
  # all change how REDCap treats data already collected. Checking only name/type/choices would
  # pass a dictionary that quietly dropped a branching rule or a validation bound.
  n <- nrow(dict0)
  for (col in names(dict0)) {
    testthat::expect_identical(dict1[[col]][seq_len(n)], dict0[[col]], info = col)
  }
})

testthat::test_that("every production record is accounted for, including duplicate copies", {
  need_artifacts()
  # The master holds one row per encounter, so the second copy of a duplicated slot can only
  # be represented in the exception table. In neither = information dropped.
  accounted <- rcexp$record_id %in% master$record_id |
               rcexp$physician_name %in% excepts$study_call_id
  testthat::expect_true(all(accounted),
                        info = paste("unaccounted record_ids:",
                                     paste(rcexp$record_id[!accounted], collapse = ", ")))
  # Not a hardcoded count: Taylor keeps entering calls, so pinning the number makes this fail
  # on ordinary progress. What must hold is that the export is non-empty and every record in it
  # is represented somewhere.
  testthat::expect_gt(nrow(rcexp), 0L)
})

testthat::test_that("the re-point update file preserves record ids and targets vacant slots", {
  need_artifacts()
  f <- list.files(DIR, "^09_redcap_updates_repoint.*csv$", full.names = TRUE)
  if (!length(f)) testthat::skip("adjudicate_exceptions.R has not been run")
  rp <- read_q(f[1])
  # It must UPDATE, never create: every record_id already exists, and no placeholder ids.
  testthat::expect_true(all(rp$record_id %in% rcexp$record_id))
  testthat::expect_false(any(as.integer(rp$record_id) >= 90000L))
  # The destination slot must be empty, or the re-point would collide with a real record.
  testthat::expect_equal(intersect(rp$physician_name, rcexp$physician_name), character(0))
  # And it must move between arms of the SAME physician: slots differ by exactly 400.
  from <- rcexp$physician_name[match(rp$record_id, rcexp$record_id)]
  testthat::expect_true(all(abs(as.integer(rp$physician_name) - as.integer(from)) == 400L))
})

testthat::test_that("a matched pair is only counted complete when both clinicians contribute", {
  need_artifacts()
  # A pair holds FOUR encounters (2 clinicians x 2 arms), so "2+ wait times in this pair" is
  # satisfied by both arms of ONE clinician and is not a matched comparison. The loose count
  # overstated the analysable pairs by 39 (176 vs 137) in the 2026-12-02 build.
  w <- master[!blank(master$business_days), ]
  loose  <- sum(table(w$pair_id) >= 2L)
  strict <- sum(table(unique(w[, c("pair_id", "npi")])$pair_id) == 2L)
  testthat::expect_lte(strict, loose)
  testthat::expect_gt(strict, 100L)
  # The report must not quote the loose number alone.
  rep <- readLines(list.files(DIR, "^06_validation_report.*md$", full.names = TRUE))
  testthat::expect_true(any(grepl("BOTH CLINICIANS", rep)))
})

# ---------------------------------------------------------------- the derived mapping (3)

testthat::test_that("the derived mapping still reproduces the hand-entered coding", {
  need_artifacts()
  # THE GATE. If Taylor's later entries contradict these rules, the rules are wrong for the
  # remaining rows too, and this fails before the import rather than after.
  j <- merge(rcexp, master[, c("study_call_id", "call_outcome", "source_notes", "insurance_arm")],
             by.x = "physician_name", by.y = "study_call_id")
  j <- j[!blank(j$call_outcome), ]

  want_excl <- derive_exclusions(j$call_outcome, j$source_notes)
  cmp <- !blank(j$exclusions) & !is.na(want_excl)
  agree <- mean(j$exclusions[cmp] == as.character(want_excl[cmp]))
  testthat::expect_gt(agree, 0.80)

  want_ms <- derive_medicaid_status(j$insurance_arm, j$call_outcome)
  cmp2 <- !blank(j$medicaid_status) & !is.na(want_ms)
  testthat::expect_gt(mean(j$medicaid_status[cmp2] == as.character(want_ms[cmp2])), 0.85)

  want_c1 <- derive_contacted1(j$call_outcome, want_excl)
  cmp3 <- !blank(j$contacted1) & !is.na(want_c1)
  testthat::expect_gt(mean(j$contacted1[cmp3] == as.character(want_c1[cmp3])), 0.85)
})

testthat::test_that("business_days is the SAP.lock outcome, not calendar days", {
  need_artifacts()
  m <- master[!blank(master$business_days), ]
  anchor <- ifelse(!blank(m$calldate1), substr(m$calldate1, 1, 10), m$source_call_date)
  # Re-derived through the canonical calculator, exactly as gate_business_days_correct() does.
  testthat::expect_equal(as.integer(m$business_days),
                         as.integer(mysterycall::mysterycall_count_business_days(
                           as.Date(anchor), as.Date(m$appdate))))
  # And it must NOT be calendar days. They agreed on only 48 of 578 rows on 2026-12-02, so a
  # pipeline that silently reverted would show near-total agreement here.
  cal <- as.integer(as.Date(m$appdate) - as.Date(anchor))
  testthat::expect_lt(mean(as.integer(m$business_days) == cal), 0.5)
  # Every computable wait time needs both ends; none may be derived from a blank.
  testthat::expect_false(any(blank(m$appdate)))
  testthat::expect_false(any(blank(anchor)))
})

testthat::test_that("a wait time exists for both arms of enough matched pairs to analyse", {
  need_artifacts()
  m <- master[!blank(master$business_days), ]
  both <- sum(table(m$pair_id) >= 2L)
  testthat::expect_gt(both, 100L)
})

# ---------------------------------------------------------------- adversarial (5)

testthat::test_that("an Excel serial outside the study window is not read as a date", {
  # The Notes column mixes prose, dates and stray integers. An unbounded serial conversion
  # turns any number into a plausible date -- including "46295" vs a phone fragment.
  testthat::expect_equal(parse_appointment_date("46336"), as.Date("2026-11-10"))
  testthat::expect_true(is.na(parse_appointment_date("1234")))       # 1903, out of window
  testthat::expect_true(is.na(parse_appointment_date("9732926")))    # phone fragment
  testthat::expect_true(is.na(parse_appointment_date("")))
  testthat::expect_true(is.na(parse_appointment_date(NA)))
})

testthat::test_that("a date embedded in prose is recovered, and a non-date is not", {
  testthat::expect_equal(parse_appointment_date("847-808-8884; 10/8/26"), as.Date("2026-10-08"))
  testthat::expect_equal(parse_appointment_date("9//28/26"), as.Date("2026-09-28"))
  testthat::expect_equal(parse_appointment_date("10/26/2026; florida?"), as.Date("2026-10-26"))
  testthat::expect_true(is.na(parse_appointment_date("not accepting new patients")))
  testthat::expect_true(is.na(parse_appointment_date("13/45/2026")))  # impossible month/day
})

testthat::test_that("exclusion rule order puts the closed system ahead of the specialty", {
  # "Kaiser only; MFM" matches both patterns. Taylor coded closed-system first.
  testthat::expect_equal(code_exclusion("Kaiser only; MFM"), 1L)
  testthat::expect_equal(code_exclusion("Kaiser"), 1L)
  testthat::expect_equal(code_exclusion("MFM"), 3L)
  testthat::expect_equal(code_exclusion("not accepting new patients"), 9L)
  testthat::expect_equal(code_exclusion("no answer x 2"), 5L)
  testthat::expect_equal(code_exclusion("midwife"), 3L)    # PI adjudication 2026-12-02
})

testthat::test_that("'Refused' is an included encounter, not an exclusion", {
  # Coding refusals as excluded would delete the study's Medicaid-refusal outcome.
  testthat::expect_equal(derive_exclusions("refused", NA), 0L)
  testthat::expect_equal(derive_medicaid_status("Medicaid", "refused"), 2L)
  testthat::expect_equal(derive_contacted1("refused", 0L), 1L)
  testthat::expect_equal(derive_medicaid_status("Blue Cross/Blue Shield", "refused"), 3L)
})

testthat::test_that("a notes cell that was only a date is not also written to notes", {
  need_artifacts()
  testthat::expect_true(notes_is_date_only("46336", as.Date("2026-11-10")))
  testthat::expect_true(notes_is_date_only("2026-11-10 00:00:00", as.Date("2026-11-10")))
  testthat::expect_false(notes_is_date_only("10/8/26; call back", as.Date("2026-10-08")))
  # ...and the raw cell is still kept, so the recovery is reversible by hand.
  # Only for sheet-sourced rows: where REDCap holds the record, `notes` is Taylor's own note
  # and has nothing to do with what the sheet's cell happened to contain.
  serial_rows <- master[grepl("^[0-9]{5}$", master$source_notes) & master$in_redcap == "FALSE", ]
  if (nrow(serial_rows) > 0) testthat::expect_true(all(blank(serial_rows$notes)))
})

testthat::test_that("an impossible call year is corrected, a plausible one is left alone", {
  need_artifacts()
  # Slots 344-386 all read 2025-09-23 on the sheet; 18 REDCap siblings in that block hold
  # 2026-09-23 and the project did not exist until 2026-07-05. Uncorrected, 16 imported
  # encounters carry a wait time inflated by exactly 365 days.
  testthat::expect_equal(correct_impossible_call_year(as.Date("2025-09-23")), as.Date("2026-09-23"))
  testthat::expect_equal(correct_impossible_call_year(as.Date("2026-09-23")), as.Date("2026-09-23"))
  # Too old to rescue by one year: left alone and surfaced as an exception instead.
  testthat::expect_equal(correct_impossible_call_year(as.Date("2016-10-12")), as.Date("2016-10-12"))
  testthat::expect_true(is.na(correct_impossible_call_year(as.Date(NA))))
  testthat::expect_true(call_year_corrected(as.Date("2025-09-23")))
  testthat::expect_false(call_year_corrected(as.Date("2026-09-23")))
})

testthat::test_that("no wait time in the master exceeds a year or is unexplained-negative", {
  need_artifacts()
  w <- suppressWarnings(as.integer(master$business_days[!blank(master$business_days)]))
  testthat::expect_false(any(w > 365L))
  neg <- master$study_call_id[!blank(master$business_days) &
                              suppressWarnings(as.integer(master$business_days)) < 0L]
  testthat::expect_true(all(neg %in% excepts$study_call_id))
})

# ---------------------------------------------------------------- QA, 2026-12-02 rehearsal (3)

testthat::test_that("the code encoders agree with the dictionary they will be imported against", {
  need_artifacts()
  # THE SILENT FAILURE. A value outside the choice list is rejected loudly -- the rehearsal hit
  # that and the batch rolled back. A value INSIDE the list but meaning the wrong thing is
  # accepted, and nothing downstream can tell. Swapping Medicaid and BCBS here would
  # mislabel the study's exposure on 525 encounters with no error anywhere.
  #
  # So the encoders are checked against the emitted dictionary, not against a copy of the list.
  lab <- function(field, code) {
    ch <- dict1[dict1[[1]] == field, "Choices, Calculations, OR Slider Labels"][[1]]
    parts <- strsplit(ch, "\\|")[[1]]
    hit <- parts[startsWith(trimws(parts), paste0(code, ","))]
    trimws(sub("^[^,]+,", "", hit))
  }
  testthat::expect_equal(lab("insurance_arm", code_insurance_arm("Medicaid")), "Medicaid")
  testthat::expect_equal(lab("insurance_arm", code_insurance_arm("Blue Cross/Blue Shield")),
                         "Blue Cross/Blue Shield")
  testthat::expect_equal(lab("call_outcome", code_call_outcome("appointment made")), "Appointment made")
  testthat::expect_equal(lab("call_outcome", code_call_outcome("refused")), "Refused")
  testthat::expect_equal(lab("call_outcome", code_call_outcome("excluded")), "Excluded")
  testthat::expect_equal(lab("call_outcome", code_call_outcome("no answer")), "No answer")
  testthat::expect_equal(lab("call_outcome", code_call_outcome("wrong number")), "Wrong number")
  testthat::expect_equal(lab("data_source", code_data_source("spreadsheet_import")), "Spreadsheet import")
  testthat::expect_equal(lab("reconciliation_status", code_reconciliation_status("reconciled")), "Reconciled")
  testthat::expect_equal(lab("reconciliation_status", code_reconciliation_status("needs_review")), "Needs review")
  # An unknown input must be NA, never a plausible default that would mislabel the row.
  testthat::expect_true(is.na(code_call_outcome("something new")))
  testthat::expect_true(is.na(code_insurance_arm("Medicare")))
})

testthat::test_that("every coded column in the import is a code, not a label", {
  need_artifacts()
  # The rehearsal's first import failed on all 2112 cells of these four fields because the
  # builder wrote "Medicaid" where the radio wanted "1".
  for (f in c("insurance_arm", "call_outcome", "data_source", "reconciliation_status")) {
    v <- import[[f]][!blank(import[[f]])]
    testthat::expect_true(all(grepl("^[0-9]+$", v)),
                          info = paste(f, "carries a label:", paste(utils::head(unique(v[!grepl("^[0-9]+$", v)]), 3), collapse = ", ")))
  }
})

testthat::test_that("the import and the re-point file cannot both claim a slot", {
  need_artifacts()
  # Sequencing does not fix this: the import is built from an export in which the re-point
  # destinations are still vacant, so it re-adds them while the re-point moves records in.
  # The 2026-12-02 rehearsal produced four doubled slots and one empty slot exactly this way.
  # The builder now takes --repoint and applies the moves BEFORE choosing what to import.
  f <- list.files(DIR, "^09_redcap_updates_repoint.*csv$", full.names = TRUE)
  if (!length(f)) testthat::skip("no re-point file in this migration directory")
  rp <- read_q(f[1])
  testthat::expect_equal(intersect(rp$physician_name, import$physician_name), character(0),
                         info = "a re-point destination is also in the additions file")
  # And the slot each re-pointed record VACATES must be covered: either still held by another
  # record, or present in the additions.
  from <- rcexp$physician_name[match(rp$record_id, rcexp$record_id)]
  still_held <- from %in% rcexp$physician_name[!rcexp$record_id %in% rp$record_id]
  testthat::expect_true(all(still_held | from %in% import$physician_name),
                        info = paste("vacated slot left empty:",
                                     paste(from[!(still_held | from %in% import$physician_name)], collapse = ", ")))
})

testthat::test_that("the import never carries the study's exposure into the instrument", {
  need_artifacts()
  # docs/APPENDIX_RECORD_BLINDING.md: this project was unblinded once by its own record ids,
  # and marking `ownership` @HIDDEN "was ineffective" -- @HIDDEN governs the data-entry form,
  # not exports, and the caller holds Full Data Set export rights on this instrument. Every
  # hand-entered record leaves ownership blank; the import must not be the thing that fills it.
  # build_study_database_from_redcap.R resolves ownership and pair_id from the slot crosswalk.
  testthat::expect_false("ownership" %in% names(import))
  testthat::expect_false("pair_id" %in% names(import))
  # The master dataset may hold them -- it is a local analysis artifact in gitignored
  # recovery/, not something uploaded.
  testthat::expect_true("ownership" %in% names(master))
})

testthat::test_that("re-running the additions file would not be silently idempotent", {
  need_artifacts()
  # forceAutoNumber=true means a second run of the same file creates a SECOND copy of every
  # row rather than updating. There is no natural key REDCap would dedupe on. The guard is
  # procedural -- verify_redcap_after_import.R reports slots held by more than one record --
  # so this test exists to keep study_call_id present, which is what makes that detection
  # possible at all.
  testthat::expect_true("study_call_id" %in% names(import))
  testthat::expect_false(any(blank(import$study_call_id)))
  testthat::expect_false(any(duplicated(import$study_call_id)))
})
