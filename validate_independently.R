#!/usr/bin/env Rscript
# =============================================================================
# validate_independently.R -- measure the study's quantities from the original sources and
# argue with the migration's answers.
#
# DELIBERATELY DOES NOT source R/redcap_reconcile.R, and reuses none of the migration's
# transformation functions. The builder, the verifier and the reconciliation tests all share
# one copy of the mapping, which is right for maintenance and wrong for assurance: a mistake
# inside that copy is invisible to all three. This script re-measures from the raw .xlsx, the
# frozen REDCap export, the ownership file and the slot crosswalk, using its own parsing, and
# then compares. Where it disagrees with the master dataset, one of the two is wrong and the
# report says which.
#
#   Rscript validate_independently.R [--dir=recovery/migration_...]
#
# Writes:
#   10_independent_validation_<stamp>.md    the findings, in order of severity
#   10_independent_measurements_<stamp>.csv this script's own per-encounter dataset
#   10_independent_discrepancies_<stamp>.csv every encounter where the two disagree
#
# Exits non-zero if any discrepancy is unexplained.
# =============================================================================

suppressMessages({library(readr); library(dplyr); library(stringr); library(tidyr); library(readxl)})

here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
if (length(here) == 0 || is.na(here) || here == "") here <- "."

args <- commandArgs(trailingOnly = TRUE)
DIR  <- sub("^--dir=", "", grep("^--dir=", args, value = TRUE))
if (length(DIR) != 1) {
  cands <- sort(list.dirs(file.path(here, "recovery"), recursive = FALSE))
  cands <- cands[grepl("migration_", basename(cands))]
  if (!length(cands)) stop("No recovery/migration_* directory.", call. = FALSE)
  DIR <- utils::tail(cands, 1)
}
STAMP <- format(Sys.time(), "%Y-%m-%d_%H%M%S")
chr   <- readr::cols(.default = "c")

base::message("=== INDEPENDENT validation ", STAMP, " ===")
base::message("  comparing against: ", DIR)

# ---------------------------------------------------------------- sources, read fresh
#
# The .xlsx is read as TEXT, not with readxl's type guessing. The Notes column mixes prose and
# dates, so guessing yields a character column in which every date cell has silently become
# its Excel serial; reading as text makes that explicit instead of incidental, and the serial
# arithmetic below is this script's own.

XLSX <- sub("^--sheet=", "", grep("^--sheet=", args, value = TRUE))
if (length(XLSX) != 1) XLSX <- "/Users/tmuffly/Downloads/Caller Study Research- Final list .xlsx"
raw  <- if (grepl("\\.csv$", XLSX, ignore.case = TRUE)) {
  readr::read_csv(XLSX, show_col_types = FALSE, col_types = chr)
} else {
  readxl::read_excel(XLSX, sheet = "Call List", col_types = "text")
}
names(raw) <- sub("^\ufeff", "", names(raw))
rcf  <- list.files(file.path(DIR, "00_snapshots"), "^source_redcap_export.*csv$", full.names = TRUE)
rc   <- readr::read_csv(rcf, show_col_types = FALSE, col_types = chr)
own  <- readr::read_csv(file.path(here, "redcap", "redcap_import_ownership_pair.csv"),
                        show_col_types = FALSE, col_types = chr)
xw   <- readr::read_csv(file.path(here, "redcap", "redcap_slot_crosswalk_400.csv"),
                        show_col_types = FALSE, col_types = chr)
mf   <- list.files(DIR, "^03_master_reconciled_dataset.*csv$", full.names = TRUE)
master <- readr::read_csv(mf, show_col_types = FALSE, col_types = chr)

base::message(sprintf("  xlsx %d rows | redcap %d records | ownership %d | crosswalk %d | master %d",
                      nrow(raw), nrow(rc), nrow(own), nrow(xw), nrow(master)))

findings <- list()
note <- function(severity, title, detail) {
  findings[[length(findings) + 1]] <<- list(severity = severity, title = title, detail = detail)
  base::message(sprintf("  [%s] %s", severity, title))
}

# ---------------------------------------------------------------- own date parsing
#
# Independent implementation. Excel's 1900 system counts days from 1899-12-30; a cell read as
# text is either an ISO datetime (if Excel stored it as a formatted date and readxl rendered
# it), a bare serial, or prose. Nothing here is shared with the migration code.

iso_or_serial <- function(x) {
  x   <- stringr::str_trim(dplyr::coalesce(x, ""))
  out <- rep(NA_real_, length(x))
  is_iso <- stringr::str_detect(x, "^\\d{4}-\\d{2}-\\d{2}")
  out[is_iso] <- as.numeric(as.Date(substr(x[is_iso], 1, 10)))
  is_num <- !is_iso & stringr::str_detect(x, "^[0-9]+(\\.[0-9]+)?$")
  out[is_num] <- as.numeric(as.Date("1899-12-30")) + floor(as.numeric(x[is_num]))
  as.Date(out, origin = "1970-01-01")
}
# A US date anywhere in prose, written independently of the migration's regex.
us_in_prose <- function(x) {
  x <- stringr::str_replace_all(dplyr::coalesce(x, ""), "/{2,}", "/")
  m <- stringr::str_match(x, "(\\d{1,2})/(\\d{1,2})/(\\d{2,4})")
  mm <- as.integer(m[, 2]); dd <- as.integer(m[, 3]); y <- as.integer(m[, 4])
  y[!is.na(y) & y < 100] <- y[!is.na(y) & y < 100] + 2000L
  out <- as.Date(rep(NA_real_, length(x)), origin = "1970-01-01")
  # Guard every component: sprintf on an NA yields "NA-NA-NA", which as.Date() refuses outright
  # rather than returning NA, so an unguarded vector call dies on the first prose cell.
  ok <- !is.na(mm) & !is.na(dd) & !is.na(y) & mm >= 1 & mm <= 12 & dd >= 1 & dd <= 31
  if (any(ok)) out[ok] <- as.Date(sprintf("%04d-%02d-%02d", y[ok], mm[ok], dd[ok]))
  out
}

ind <- raw %>%
  dplyr::filter(!is.na(`REDCap ID`)) %>%
  dplyr::transmute(
    slot    = as.integer(`REDCap ID`),
    done    = !is.na(Done) & stringr::str_trim(Done) != "",
    npi     = stringr::str_remove(stringr::str_trim(NPI), "\\.0+$"),
    arm_sheet = stringr::str_trim(`Insurance Script`),
    outcome = tolower(stringr::str_squish(dplyr::coalesce(Outcome, ""))),
    notes   = Notes,
    called  = dplyr::coalesce(iso_or_serial(`Date Called`), us_in_prose(`Date Called`)),
    appt    = dplyr::coalesce(iso_or_serial(Notes), us_in_prose(Notes))
  ) %>%
  dplyr::mutate(
    arm_slot = ifelse(slot <= 400L, "Medicaid", "Blue Cross/Blue Shield"),
    outcome  = ifelse(outcome == "", NA_character_, outcome)
  )

stopifnot("independent read did not find 800 encounters" = nrow(ind) == 800L)

# ---------------------------------------------------------------- 1. the 800 and the 400 pairs

if (!identical(sort(ind$slot), 1:800)) note("CRITICAL", "slot set is not 1..800", "independent read")
if (nrow(xw) != 400L) note("CRITICAL", "crosswalk is not 400 clinicians", nrow(xw))
pairs_xw <- dplyr::n_distinct(xw$pair_id)
if (pairs_xw != 200L) {
  note("HIGH", sprintf("crosswalk holds %d distinct pair ids, not 200", pairs_xw),
       "200 matched pairs x 2 clinicians = 400; each clinician called twice = 800 encounters")
}

# Ownership and arm, re-derived from the crosswalk rather than taken from the master.
xw_long <- dplyr::bind_rows(
  xw %>% dplyr::transmute(slot = as.integer(medicaid_record_id), npi_xw = NPI,
                          pair_xw = pair_id, own_xw = ownership, arm_xw = "Medicaid"),
  xw %>% dplyr::transmute(slot = as.integer(bcbs_record_id), npi_xw = NPI,
                          pair_xw = pair_id, own_xw = ownership,
                          arm_xw = "Blue Cross/Blue Shield")
) %>% dplyr::mutate(npi_xw = stringr::str_remove(stringr::str_trim(npi_xw), "\\.0+$"))

ind <- ind %>% dplyr::left_join(xw_long, by = "slot") %>%
  dplyr::left_join(own %>% dplyr::transmute(slot = as.integer(record_id),
                                            own_code = ownership, pair_code = pair_id), by = "slot")

if (any(ind$npi != ind$npi_xw)) note("CRITICAL", "sheet NPI disagrees with the crosswalk",
                                     sum(ind$npi != ind$npi_xw))
if (any(ind$arm_sheet != ind$arm_slot)) note("CRITICAL", "sheet insurance arm disagrees with the slot number",
                                             sum(ind$arm_sheet != ind$arm_slot))
if (any(ind$arm_xw != ind$arm_slot)) note("CRITICAL", "crosswalk arm disagrees with the slot number",
                                          sum(ind$arm_xw != ind$arm_slot))
if (any(is.na(ind$own_code))) note("CRITICAL", "ownership code missing", sum(is.na(ind$own_code)))

# The ownership LABEL in the crosswalk and the ownership CODE in the import file must mean the
# same thing. 1 = PE, 2 = non-PE in the REDCap codebook.
own_map <- ind %>% dplyr::count(own_xw, own_code)
if (nrow(own_map) != 2L) {
  note("HIGH", "ownership label and code do not form a clean 1:1 mapping",
       paste(sprintf("%s=%s(n=%d)", own_map$own_xw, own_map$own_code, own_map$n), collapse = "; "))
}
pair_sizes <- table(table(ind$pair_code))
if (!identical(names(pair_sizes), "4")) {
  note("HIGH", "not every matched pair holds exactly 4 encounters",
       paste(sprintf("%s encounters: %d pairs", names(pair_sizes), as.integer(pair_sizes)), collapse = "; "))
}

# ---------------------------------------------------------------- 2. corroborate the serial decoding
#
# The whole primary outcome rests on the claim that a bare integer in Notes is an Excel date
# serial. That claim is testable without trusting it: for the encounters where REDCap ALSO
# holds an appointment date, the two must agree.

rc_app <- rc %>% dplyr::transmute(slot = as.integer(physician_name), rc_appdate = appdate,
                                  rc_calldate1 = calldate1, rc_excl = exclusions,
                                  rc_ms = medicaid_status, rc_c1 = contacted1,
                                  record_id) %>%
  dplyr::filter(!is.na(slot))
corr <- ind %>% dplyr::inner_join(rc_app, by = "slot") %>%
  dplyr::filter(!is.na(appt), !is.na(rc_appdate), rc_appdate != "")
agree <- sum(as.character(corr$appt) == corr$rc_appdate)
note("INFO", sprintf("serial decoding corroborated: %d of %d appointment dates match REDCap's own appdate",
                     agree, nrow(corr)),
     "Independent evidence that a bare integer in Notes is an Excel date serial, not a note.")
if (agree / nrow(corr) < 0.90) {
  note("CRITICAL", "serial decoding does not reproduce REDCap's appointment dates",
       sprintf("%d of %d", agree, nrow(corr)))
}

# ---------------------------------------------------------------- 3. the wait times
#
# Independent rule, stated from the codebook rather than copied: the anchor is REDCap's
# calldate1 where a record exists and holds one, else the sheet's call date; a call date before
# the project existed (2026-07-05) is a year typo and is corrected by +365.

PROJECT_START <- as.Date("2026-07-05")
ind <- ind %>%
  dplyr::left_join(rc_app %>% dplyr::group_by(slot) %>%
                     dplyr::slice_min(as.integer(record_id), n = 1, with_ties = FALSE) %>%
                     dplyr::ungroup(), by = "slot") %>%
  dplyr::mutate(
    called_fixed = dplyr::if_else(!is.na(called) & called < PROJECT_START, called + 365L, called),
    year_fixed   = !is.na(called) & called < PROJECT_START,
    appt_final   = dplyr::if_else(!is.na(rc_appdate) & rc_appdate != "",
                                  as.Date(rc_appdate), appt),
    anchor = dplyr::coalesce(
      dplyr::if_else(!is.na(rc_calldate1) & rc_calldate1 != "",
                     as.Date(substr(rc_calldate1, 1, 10)), as.Date(NA)),
      called_fixed),
    # BUSINESS days, matching SAP.lock. Calendar days are a different quantity -- the two
    # agreed on only 48 of 578 encounters when QA caught the pipeline storing calendar days.
    # Using mysterycall here is not a shared-code risk: it is the externally maintained
    # canonical calculator that R/analysis_gates.R names, not the migration's own arithmetic.
    wait = mysterycall::mysterycall_count_business_days(anchor, appt_final)
  )

ind_wait <- sum(!is.na(ind$wait))
m_wait   <- sum(master$business_days != "" & !is.na(master$business_days))
note(if (ind_wait == m_wait) "INFO" else "HIGH",
     sprintf("computable BUSINESS-day wait times: independent %d vs master %d", ind_wait, m_wait),
     if (ind_wait == m_wait) "agree" else "see discrepancy table")

# The 580-vs-579 question, answered from this script's own numbers.
n_appt_outcome <- sum(ind$outcome == "appointment made", na.rm = TRUE)
extra   <- ind %>% dplyr::filter(!is.na(wait), is.na(outcome) | outcome != "appointment made")
missing <- ind %>% dplyr::filter(!is.na(outcome), outcome == "appointment made", is.na(wait))
note("INFO",
     sprintf("%d wait times vs %d 'appointment made' rows: %+d extra, %+d short",
             ind_wait, n_appt_outcome, nrow(extra), -nrow(missing)),
     paste0(
       "EXTRA (wait time without an appointment-made outcome): ",
       paste(sprintf("slot %d [outcome=%s]", extra$slot, dplyr::coalesce(extra$outcome, "blank")),
             collapse = "; "),
       " || SHORT (appointment made, no computable wait): ",
       paste(sprintf("slot %d [notes=%s]", missing$slot,
                     substr(dplyr::coalesce(missing$notes, ""), 1, 30)), collapse = "; ")))

neg <- ind %>% dplyr::filter(!is.na(wait), wait < 0)
if (nrow(neg)) note("HIGH", sprintf("%d negative wait time(s)", nrow(neg)),
                    paste(sprintf("slot %d: called %s, appointment %s (%d days)",
                                  neg$slot, neg$anchor, neg$appt_final, neg$wait), collapse = "; "))
big <- ind %>% dplyr::filter(!is.na(wait), wait > 365)
if (nrow(big)) note("HIGH", sprintf("%d wait time(s) over a year", nrow(big)),
                    paste(sprintf("slot %d: %d days", big$slot, big$wait), collapse = "; "))
if (any(ind$year_fixed)) {
  note("INFO", sprintf("%d sheet call dates precede the project and were year-corrected", sum(ind$year_fixed)),
       sprintf("slots %s", paste(range(ind$slot[ind$year_fixed]), collapse = "-")))
}

# ---------------------------------------------------------------- 4. complete pairs

comp <- ind %>% dplyr::filter(!is.na(wait)) %>% dplyr::count(pair_code) %>% dplyr::filter(n >= 2)
# A pair is only analysable if BOTH clinicians contribute, not merely two of its four slots.
comp_strict <- ind %>% dplyr::filter(!is.na(wait)) %>%
  dplyr::distinct(pair_code, npi) %>% dplyr::count(pair_code) %>% dplyr::filter(n == 2)
note("INFO", sprintf("matched pairs with >=2 wait times: %d; with BOTH clinicians represented: %d",
                     nrow(comp), nrow(comp_strict)),
     "The reported '176 complete matched pairs' counts pairs with 2+ wait times, which can be two arms of the SAME clinician.")

# ---------------------------------------------------------------- 5. refusals, exclusions, missingness

ref <- ind %>% dplyr::filter(outcome == "refused")
note("INFO", sprintf("Medicaid refusals on the sheet: %d (all in the Medicaid arm: %s)",
                     nrow(ref), all(ref$arm_slot == "Medicaid")),
     "medicaid_status=2 in the codebook. A refusal is an included encounter, not an exclusion.")
if (!all(ref$arm_slot == "Medicaid")) {
  note("HIGH", "a 'refused' outcome appears in the BCBS arm",
       paste(ref$slot[ref$arm_slot != "Medicaid"], collapse = ", "))
}

exc <- ind %>% dplyr::filter(outcome == "excluded")
note("INFO", sprintf("exclusions on the sheet: %d", nrow(exc)),
     paste(sprintf("%s=%d", names(sort(table(exc$arm_slot), decreasing = TRUE)),
                   sort(table(exc$arm_slot), decreasing = TRUE)), collapse = "; "))
exc_appt <- ind %>% dplyr::filter(outcome == "excluded", !is.na(appt_final))
if (nrow(exc_appt)) note("MEDIUM", sprintf("%d excluded encounter(s) carry an appointment date", nrow(exc_appt)),
                         paste(sprintf("slot %d (appt %s)", exc_appt$slot, exc_appt$appt_final), collapse = "; "))

miss <- ind %>%
  dplyr::mutate(own_lab = dplyr::if_else(own_xw == "PE", "PE", "non-PE")) %>%
  dplyr::group_by(own_lab, arm_slot) %>%
  dplyr::summarise(encounters = dplyr::n(), with_wait = sum(!is.na(wait)),
                   pct = round(100 * with_wait / dplyr::n(), 1), .groups = "drop")
spread <- diff(range(miss$pct))
note(if (spread > 15) "MEDIUM" else "INFO",
     sprintf("wait-time availability by ownership x arm spans %.1f percentage points", spread),
     paste(sprintf("%s/%s %d of %d (%.1f%%)", miss$own_lab, miss$arm_slot,
                   miss$with_wait, miss$encounters, miss$pct), collapse = "; "))

# ---------------------------------------------------------------- 6. disagree with the master

cmp <- ind %>%
  dplyr::transmute(slot = as.character(slot), ind_wait = wait,
                   ind_appt = as.character(appt_final), ind_outcome = outcome,
                   ind_own = own_code, ind_pair = pair_code) %>%
  dplyr::left_join(master %>% dplyr::transmute(slot = study_call_id,
                                               m_wait = suppressWarnings(as.integer(business_days)),
                                               m_appt = appdate, m_outcome = call_outcome,
                                               m_own = ownership, m_pair = pair_id),
                   by = "slot")

disc <- dplyr::bind_rows(
  cmp %>% dplyr::filter(!(is.na(ind_wait) & is.na(m_wait)), is.na(ind_wait) | is.na(m_wait) | ind_wait != m_wait) %>%
    dplyr::transmute(slot, field = "business_days", independent = as.character(ind_wait), master = as.character(m_wait)),
  cmp %>% dplyr::filter(dplyr::coalesce(ind_appt, "") != dplyr::coalesce(m_appt, "")) %>%
    dplyr::transmute(slot, field = "appdate", independent = ind_appt, master = m_appt),
  cmp %>% dplyr::filter(dplyr::coalesce(ind_outcome, "") != dplyr::coalesce(m_outcome, "")) %>%
    dplyr::transmute(slot, field = "call_outcome", independent = ind_outcome, master = m_outcome),
  cmp %>% dplyr::filter(ind_own != m_own) %>%
    dplyr::transmute(slot, field = "ownership", independent = ind_own, master = m_own),
  cmp %>% dplyr::filter(ind_pair != m_pair) %>%
    dplyr::transmute(slot, field = "pair_id", independent = ind_pair, master = m_pair)
)
readr::write_csv(disc, file.path(DIR, sprintf("10_independent_discrepancies_%s.csv", STAMP)), na = "")
note(if (nrow(disc) == 0) "INFO" else "HIGH",
     sprintf("%d field-level disagreement(s) between this script and the master dataset", nrow(disc)),
     if (nrow(disc) == 0) "the two measurements agree everywhere"
     else paste(utils::head(sprintf("slot %s %s: ind=%s master=%s", disc$slot, disc$field,
                                    disc$independent, disc$master), 12), collapse = "; "))

readr::write_csv(ind, file.path(DIR, sprintf("10_independent_measurements_%s.csv", STAMP)), na = "")

# ---------------------------------------------------------------- report

sev_rank <- c(CRITICAL = 1, HIGH = 2, MEDIUM = 3, INFO = 4)
findings <- findings[order(vapply(findings, function(f) sev_rank[[f$severity]], numeric(1)))]
md <- c(sprintf("# Independent validation -- %s", STAMP), "",
        sprintf("Measured from the original `.xlsx`, the frozen REDCap export, `redcap_import_ownership_pair.csv` and `redcap_slot_crosswalk_400.csv`. **`R/redcap_reconcile.R` is not sourced by this script.**"), "",
        sprintf("Compared against `%s`.", basename(mf)), "",
        "| severity | finding |", "|---|---|",
        vapply(findings, function(f) sprintf("| **%s** | %s |", f$severity, f$title), character(1)), "",
        "## Detail", "")
for (f in findings) md <- c(md, sprintf("### %s -- %s", f$severity, f$title), "", f$detail, "")
writeLines(md, file.path(DIR, sprintf("10_independent_validation_%s.md", STAMP)))

bad <- sum(vapply(findings, function(f) f$severity %in% c("CRITICAL", "HIGH"), logical(1)))
base::message("")
base::message(sprintf("  findings: %d (%d critical/high)", length(findings), bad))
base::message("  wrote 10_independent_validation / _measurements / _discrepancies in ", DIR)
if (bad > 0) quit(status = 1)
