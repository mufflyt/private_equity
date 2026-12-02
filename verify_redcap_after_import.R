#!/usr/bin/env Rscript
# =============================================================================
# verify_redcap_after_import.R -- prove that what is in REDCap is what we meant to put there.
#
# Run it TWICE: once before the import to get a clean baseline (every planned row reported as
# "absent", nothing reported as "drift"), and again after, when the only acceptable result is
# zero drift and zero unexpected records.
#
#   Rscript verify_redcap_after_import.R                                  # newest migration dir
#   Rscript verify_redcap_after_import.R --dir=recovery/migration_...     # a specific one
#   Rscript verify_redcap_after_import.R --export=FILE                    # offline
#
# Exits non-zero on drift, so it can gate a migration rather than merely describe one.
#
# WHAT "DRIFT" MEANS HERE: for every encounter the master dataset claims a value for, REDCap
# must hold that same value. The comparison is deliberately asymmetric -- REDCap holding a
# value the master leaves blank is NOT drift (Taylor keeps entering calls, and the master is a
# snapshot), while the master holding a value REDCap lost IS. That asymmetry is the whole
# point: it catches data loss without failing on ordinary progress.
# =============================================================================

suppressMessages({library(readr); library(dplyr); library(tidyr); library(stringr)})

here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
if (length(here) == 0 || is.na(here) || here == "") here <- "."
source(file.path(here, "R", "pe_helpers.R"))
source(file.path(here, "R", "redcap_reconcile.R"))

args <- commandArgs(trailingOnly = TRUE)
DIR  <- sub("^--dir=", "", grep("^--dir=", args, value = TRUE))
EXP  <- sub("^--export=", "", grep("^--export=", args, value = TRUE))

if (length(DIR) != 1) {
  cands <- sort(list.dirs(file.path(here, "recovery"), recursive = FALSE))
  cands <- cands[grepl("migration_", basename(cands))]
  if (!length(cands)) stop("No recovery/migration_* directory. Run build_master_reconciled_dataset.R first.", call. = FALSE)
  DIR <- utils::tail(cands, 1)
}
master_f <- list.files(DIR, "^03_master_reconciled_dataset.*\\.csv$", full.names = TRUE)
stopifnot("no master dataset in that directory" = length(master_f) == 1)

base::message("=== post-import verification ===")
base::message("  migration dir: ", DIR)
master <- readr::read_csv(master_f, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
base::message(sprintf("  master       %4d encounters (sha256 %s)", nrow(master),
                      substr(artifact_sha256(master_f), 1, 16)))

if (length(EXP) == 1) {
  rc <- readr::read_csv(EXP, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
  base::message("  REDCap: ", EXP, " (offline)")
} else {
  token <- Sys.getenv("REDCAP_PE_TOKEN")
  if (!nzchar(token)) stop("No REDCAP_PE_TOKEN set and no --export=FILE given.", call. = FALSE)
  resp <- httr::POST(Sys.getenv("REDCAP_URL", "https://redcap.ucdenver.edu/api/"),
                     body = list(token = token, content = "record", format = "csv",
                                 type = "flat", returnFormat = "json"),
                     encode = "form", httr::timeout(600))
  txt <- httr::content(resp, "text", encoding = "UTF-8")
  if (httr::status_code(resp) != 200) stop("REDCap HTTP ", httr::status_code(resp), ": ", substr(txt, 1, 300))
  if (grepl('^\\s*\\{\\s*"error"', txt)) stop("REDCap API error: ", substr(txt, 1, 300))
  if (grepl("^\\s*<", txt)) stop("REDCap returned HTML, not data. Check REDCAP_URL.")
  rc <- readr::read_csv(I(txt), show_col_types = FALSE, col_types = readr::cols(.default = "c"))
}
base::message(sprintf("  REDCap       %4d records", nrow(rc)))

# ---------------------------------------------------------------- compare

# Fields the import is responsible for. calldate1/transfers/calltime/holdtime/contacted2 are
# excluded on purpose: the spreadsheet cannot supply them, so the master leaves them blank and
# comparing them would report Taylor's own manual entries as drift.
CMP <- c("contacted1", "exclusions", "medicaid_status", "appdate", "notes")

rc_long <- rc %>%
  dplyr::transmute(record_id, study_call_id = physician_name,
                   dplyr::across(dplyr::any_of(CMP))) %>%
  tidyr::pivot_longer(dplyr::any_of(CMP), names_to = "field", values_to = "redcap")

m_long <- master %>%
  dplyr::select(study_call_id, dplyr::any_of(CMP)) %>%
  tidyr::pivot_longer(dplyr::any_of(CMP), names_to = "field", values_to = "master")

cmp <- m_long %>%
  dplyr::filter(!blank(master)) %>%
  dplyr::left_join(rc_long, by = c("study_call_id", "field"), relationship = "many-to-many")

absent <- cmp %>% dplyr::filter(is.na(record_id)) %>% dplyr::distinct(study_call_id)
# A date is compared as a date: REDCap returns "2027-01-15" and the master may hold
# "2027-01-15" or an ISO datetime, and a naive string compare would call those different.
norm <- function(field, v) dplyr::if_else(field %in% c("appdate"), substr(v, 1, 10), stringr::str_squish(v))

# Records in REDCap whose slot the master does not know about at all, and slots held twice.
unexpected <- rc %>% dplyr::filter(!physician_name %in% master$study_call_id) %>%
  dplyr::select(record_id, physician_name)
dups <- rc %>% dplyr::count(physician_name, name = "records") %>% dplyr::filter(records > 1)

# A slot held by two records cannot match the master on both, because the master carries one
# value per encounter. Reporting that as drift would mean this gate can never pass while any
# duplicate exists, and would bury real drift under a known, separately-reported problem.
# They are counted once, under slot_held_by_multiple_records.
drift <- cmp %>%
  dplyr::filter(!is.na(record_id),
                !study_call_id %in% dups$physician_name,
                norm(field, master) != norm(field, redcap)) %>%
  dplyr::select(study_call_id, record_id, field, master, redcap)

report <- file.path(DIR, sprintf("07_post_import_verification_%s.csv",
                                 format(Sys.time(), "%Y-%m-%d_%H%M%S")))
readr::write_csv(dplyr::bind_rows(
  drift %>% dplyr::mutate(check = "value_drift"),
  absent %>% dplyr::mutate(check = "encounter_absent_from_redcap"),
  unexpected %>% dplyr::transmute(check = "record_with_unknown_slot", record_id,
                                  study_call_id = physician_name),
  dups %>% dplyr::transmute(check = "slot_held_by_multiple_records",
                            study_call_id = physician_name, master = as.character(records), na = "")
), report)

base::message("")
base::message(sprintf("  value drift                     %4d", nrow(drift)))
base::message(sprintf("  encounters absent from REDCap   %4d", nrow(absent)))
base::message(sprintf("  records on an unknown slot      %4d", nrow(unexpected)))
base::message(sprintf("  slots held by >1 record         %4d", nrow(dups)))
base::message("  wrote ", report)

if (nrow(drift) > 0) {
  base::message("")
  base::message("  FIRST DRIFT ROWS:")
  invisible(apply(utils::head(drift, 10), 1, function(r)
    base::message(sprintf("    slot %-4s record %-4s %-16s master=%-14s redcap=%s",
                          r[["study_call_id"]], r[["record_id"]], r[["field"]],
                          r[["master"]], r[["redcap"]]))))
}

# A duplicated slot that the reconciliation did NOT already know about is new, and the most
# likely cause is the additions file having been imported twice: forceAutoNumber=true creates a
# second copy of every row rather than updating, and REDCap has no natural key to dedupe on.
# Re-running the 525-row import against the rehearsal project produced 1329 records and 529
# doubled slots -- and this gate reported "PASS: no drift", because duplicates were excluded
# from the value comparison (so the known ones would not fail it) and never made a failure in
# their own right. Known duplicates come from the exception table; anything else fails.
known_dup <- character(0)
ex_f <- list.files(DIR, "^05_reconciliation_exceptions.*\\.csv$", full.names = TRUE)
if (length(ex_f) == 1) {
  ex <- readr::read_csv(ex_f, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
  known_dup <- unique(ex$study_call_id[ex$issue == "duplicate_redcap_record"])
}
new_dup <- setdiff(dups$physician_name, known_dup)
if (length(new_dup)) {
  base::message("")
  base::message(sprintf("  NEW duplicate slot(s) not present at reconciliation time: %d", length(new_dup)))
  base::message(sprintf("    %s%s", paste(utils::head(sort(new_dup), 15), collapse = ", "),
                        if (length(new_dup) > 15) ", ..." else ""))
  base::message("    The usual cause is the additions file imported more than once.")
}

if (nrow(drift) > 0 || nrow(unexpected) > 0 || length(new_dup) > 0) {
  base::message("")
  base::message("  FAIL: REDCap does not match the master dataset.")
  quit(status = 1)
}
base::message("")
base::message(sprintf("  PASS: no drift. %d encounters still to import.", nrow(absent)))
