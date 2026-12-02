#!/usr/bin/env Rscript
# =============================================================================
# adjudicate_exceptions.R -- turn the exception list into a decision list.
#
# The exception table says what is wrong. This says what to do about it, who has to decide,
# and what the alternatives cost -- one row per DECISION rather than one row per flagged
# record, so six duplicate slots are six decisions and not twelve rows to read twice.
#
#   Rscript adjudicate_exceptions.R [--dir=recovery/migration_...]
#
# Writes into the same migration directory:
#   08_adjudication_table_<stamp>.csv   every open decision, with both sides' values
#   08_duplicate_field_compare_<stamp>.csv  the six duplicated slots, field by field
#   08_adjudication_<stamp>.md          the same thing to read rather than filter
#
# CHANGES NOTHING. No REDCap write, no edit to the master dataset. A decision recorded here
# has to be applied by re-running the builder with the answer, which is what keeps the
# transformation reproducible rather than hand-patched.
# =============================================================================

suppressMessages({library(readr); library(dplyr); library(stringr); library(tidyr)})

here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
if (length(here) == 0 || is.na(here) || here == "") here <- "."
source(file.path(here, "R", "pe_helpers.R"))

args <- commandArgs(trailingOnly = TRUE)
DIR  <- sub("^--dir=", "", grep("^--dir=", args, value = TRUE))
if (length(DIR) != 1) {
  cands <- sort(list.dirs(file.path(here, "recovery"), recursive = FALSE))
  cands <- cands[grepl("migration_", basename(cands))]
  if (!length(cands)) stop("No recovery/migration_* directory. Run build_master_reconciled_dataset.R first.", call. = FALSE)
  DIR <- utils::tail(cands, 1)
}
STAMP <- format(Sys.time(), "%Y-%m-%d_%H%M%S")
rd <- function(pat, sub = NULL) {
  d <- if (is.null(sub)) DIR else file.path(DIR, sub)
  f <- list.files(d, pat, full.names = TRUE); stopifnot(length(f) == 1)
  readr::read_csv(f, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
}

base::message("=== adjudication ", STAMP, " ===")
master <- rd("^03_master_reconciled_dataset.*csv$")
excp   <- rd("^05_reconciliation_exceptions.*csv$")
sheet  <- rd("^source_spreadsheet.*csv$", "00_snapshots")
rc     <- rd("^source_redcap_export.*csv$", "00_snapshots")
import <- rd("^04_redcap_import.*csv$")

open_ex <- excp %>% dplyr::filter(resolution == "needs_human")
base::message(sprintf("  %d open rows over %d encounters",
                      nrow(open_ex), dplyr::n_distinct(open_ex$study_call_id)))

# ---------------------------------------------------------------- the duplicated slots
#
# Six slots hold two production records each. The question is not "which one is right" but
# "do the two together say more than either alone": identical copies are a clean retirement,
# complementary ones must be merged before either is retired or the merge loses a field, and
# contradictory ones need the caller's memory.

RC_FIELDS <- c("contacted1", "calldate1", "contacted2", "calldate2", "centralnumber",
               "appdate", "transfers", "calltime", "exclusions", "medicaid_status",
               "holdtime", "notes", "initials", "ownership", "pair_id")

dup_slots <- rc %>% dplyr::count(physician_name) %>% dplyr::filter(n > 1) %>% dplyr::pull(physician_name)

dup_cmp <- rc %>%
  dplyr::filter(physician_name %in% dup_slots) %>%
  dplyr::arrange(physician_name, as.integer(record_id)) %>%
  dplyr::group_by(physician_name) %>%
  dplyr::mutate(copy = paste0("copy", dplyr::row_number()), .after = record_id) %>%
  dplyr::ungroup() %>%
  dplyr::select(physician_name, record_id, copy, dplyr::any_of(RC_FIELDS)) %>%
  tidyr::pivot_longer(dplyr::any_of(RC_FIELDS), names_to = "field", values_to = "value") %>%
  dplyr::select(-record_id) %>%
  tidyr::pivot_wider(names_from = copy, values_from = value) %>%
  dplyr::mutate(
    a = dplyr::coalesce(stringr::str_squish(copy1), ""),
    b = dplyr::coalesce(stringr::str_squish(copy2), ""),
    verdict = dplyr::case_when(
      a == b                      ~ "identical",
      a == "" | b == ""           ~ "complementary",   # one copy holds a value the other lacks
      tolower(a) == tolower(b)    ~ "identical_case",
      TRUE                        ~ "CONTRADICTORY"
    )
  ) %>%
  dplyr::select(study_call_id = physician_name, field, copy1, copy2, verdict)

readr::write_csv(dup_cmp, file.path(DIR, sprintf("08_duplicate_field_compare_%s.csv", STAMP)), na = "")

dup_summary <- dup_cmp %>%
  dplyr::group_by(study_call_id) %>%
  dplyr::summarise(
    record_ids = paste(sort(as.integer(rc$record_id[rc$physician_name == dplyr::first(study_call_id)])), collapse = " + "),
    identical  = sum(verdict %in% c("identical", "identical_case")),
    complementary = sum(verdict == "complementary"),
    contradictory = sum(verdict == "CONTRADICTORY"),
    contradictory_fields = paste(field[verdict == "CONTRADICTORY"], collapse = ", "),
    complementary_fields = paste(field[verdict == "complementary"], collapse = ", "),
    .groups = "drop"
  ) %>%
  dplyr::mutate(
    classification = dplyr::case_when(
      contradictory > 0 ~ "contradictory",
      complementary > 0 ~ "complementary",
      TRUE              ~ "identical"
    )
  )

# ---------------------------------------------------------------- arm-misfiled records
#
# THE RECOVERY. Four encounters were reported as "done on the sheet but absent from REDCap"
# (slots 436, 575, 758, 777). They are not absent. Each is sitting in REDCap under the
# MEDICAID slot code of the same physician, 400 lower, because the caller picked the wrong
# physician_name entry from an 800-item dropdown where both arms of a physician read almost
# identically.
#
# The evidence is not circumstantial:
#   * the record's medicaid_status is 3, literally "NA as this was a Blue Cross/Blue Shield
#     call", while the slot it sits on is in the Medicaid range (1-400);
#   * the partner slot (slot + 400) holds no record at all;
#   * the partner's row on the spreadsheet says an appointment was made; and
#   * the record's appdate equals the partner row's appointment date EXACTLY, in all four cases.
#
# Re-pointing physician_name moves data between physicians, so this is proposed and never
# applied automatically. It is emitted as an UPDATE file that preserves record_id, because
# deleting and re-creating would destroy the production audit trail.

arm_of <- function(slot) dplyr::if_else(as.integer(slot) <= 400L, "Medicaid", "BCBS")
sheet_appt <- master %>% dplyr::select(partner = study_call_id, partner_appdate = appdate,
                                       partner_outcome = call_outcome, partner_in_redcap = in_redcap)

misfiled <- rc %>%
  dplyr::transmute(record_id, study_call_id = physician_name, medicaid_status, appdate,
                   slot_arm = arm_of(physician_name)) %>%
  dplyr::filter((slot_arm == "Medicaid" & medicaid_status == "3") |
                (slot_arm == "BCBS" & medicaid_status %in% c("1", "2", "4"))) %>%
  dplyr::mutate(partner = as.character(dplyr::if_else(slot_arm == "Medicaid",
                                                      as.integer(study_call_id) + 400L,
                                                      as.integer(study_call_id) - 400L))) %>%
  dplyr::left_join(sheet_appt, by = "partner") %>%
  dplyr::mutate(
    partner_vacant   = partner_in_redcap == "FALSE",
    appdate_matches  = !blank(appdate) & appdate == partner_appdate,
    evidence = dplyr::case_when(
      partner_vacant & appdate_matches ~ "conclusive: arm code, vacant partner, appdate matches partner exactly",
      partner_vacant                   ~ "suggestive: arm code and vacant partner, appdate does not corroborate",
      TRUE                             ~ "weak: partner slot already holds a record"
    )
  )

readr::write_csv(misfiled, file.path(DIR, sprintf("08_arm_misfiled_candidates_%s.csv", STAMP)), na = "")

# The update file. ONLY the conclusive set, record_id preserved, one column changed.
repoint <- misfiled %>%
  dplyr::filter(evidence == dplyr::first(evidence[grepl("^conclusive", evidence)])) %>%
  dplyr::transmute(record_id, physician_name = partner,
                   from_slot = study_call_id, appdate, evidence)
readr::write_csv(repoint %>% dplyr::select(record_id, physician_name),
                 file.path(DIR, sprintf("09_redcap_updates_repoint_%s.csv", STAMP)), na = "")

base::message(sprintf("  misfiled    %4d candidate(s), %d conclusive -> 09_redcap_updates_repoint",
                      nrow(misfiled), nrow(repoint)))

# ---------------------------------------------------------------- one row per decision

sheet_side <- sheet %>%
  dplyr::transmute(study_call_id = `REDCap ID`,
                   sheet_done = Done, sheet_outcome = Outcome,
                   sheet_call_date = `Date Called`, sheet_notes = Notes)

rc_side <- rc %>%
  dplyr::group_by(study_call_id = physician_name) %>%
  dplyr::summarise(
    redcap_record_ids = paste(record_id, collapse = " + "),
    redcap_values = paste(sprintf(
      "rec%s[contacted1=%s calldate1=%s appdate=%s excl=%s medicaid=%s transfers=%s calltime=%s notes=%s]",
      record_id, contacted1, calldate1, appdate, exclusions, medicaid_status, transfers, calltime,
      substr(dplyr::coalesce(notes, ""), 1, 40)), collapse = " || "),
    .groups = "drop")

PROPOSAL <- tibble::tribble(
  ~issue,                                        ~proposed_resolution,                                                            ~decision_required,                                                                 ~owner,  ~blocks_import,
  "duplicate_redcap_record",                     "Merge complementary fields into the LOWER record_id, then mark the higher one as retired in notes. Do not delete either.", "Confirm the merge direction, and adjudicate any CONTRADICTORY field in 08_duplicate_field_compare.", "PI",     FALSE,
  "appointment_before_call",                      "Hold out of the import. Sheet's appointment date precedes the call and no REDCap value corrects it.",                     "Supply the correct appointment date, or confirm the encounter is unusable.",                        "Taylor", TRUE,
  "appointment_made_without_recoverable_date",    "Hold out of the import. Outcome and notes contradict each other.",                                                        "Confirm whether an appointment was made and on what date.",                                        "Taylor", TRUE,
  "exclusion_reason_not_codeable",                "Hold out of the import. 'midwife' maps to either 3 (wrong office/provider type) or 10 (must see midlevel first).",        "Choose exclusions = 3 or 10 for these two encounters.",                                            "PI",     TRUE,
  "sheet_row_without_outcome",                    "Hold out of the import. Notes carry an appointment date but the Outcome cell is empty.",                                  "Confirm the outcome for this encounter.",                                                          "Taylor", TRUE,
  "arm_misfiled_record",                          "Re-point physician_name to the partner slot via 09_redcap_updates_repoint (record_id preserved, nothing deleted). This recovers the 4 encounters reported missing.", "Approve the re-point. Evidence: medicaid_status=3 on a Medicaid slot, partner slot vacant, appdate matches the partner's sheet date exactly.", "PI", FALSE,
  "excluded_but_has_appointment_date",            "Keep REDCap's values; no import. Record is coded exclusions=0 with an appointment date, so it reads as included.",       "Confirm whether this encounter is included (appointment made) or excluded (pediatrics).",          "Taylor", FALSE
)

# The misfiling is detected here, not by the builder, so it is added to the decision list
# explicitly. The decision is recorded against the slot the record SHOULD move to, because
# that is the encounter the study is missing.
adj <- dplyr::bind_rows(
    open_ex %>% dplyr::distinct(study_call_id, issue),
    repoint %>% dplyr::transmute(study_call_id = physician_name, issue = "arm_misfiled_record")
  ) %>%
  dplyr::distinct(study_call_id, issue) %>%
  dplyr::left_join(sheet_side, by = "study_call_id") %>%
  dplyr::left_join(rc_side,    by = "study_call_id") %>%
  dplyr::left_join(dup_summary %>% dplyr::select(study_call_id, classification,
                                                 contradictory_fields, complementary_fields),
                   by = "study_call_id") %>%
  dplyr::left_join(PROPOSAL, by = "issue") %>%
  dplyr::left_join(master %>% dplyr::select(study_call_id, physician, insurance_arm,
                                            ownership, pair_id, business_days),
                   by = "study_call_id") %>%
  dplyr::mutate(
    in_import = study_call_id %in% import$study_call_id,
    decision_id = sprintf("D%02d", dplyr::row_number())
  ) %>%
  dplyr::select(decision_id, study_call_id, issue, physician, insurance_arm, pair_id,
                sheet_outcome, sheet_call_date, sheet_notes,
                redcap_record_ids, redcap_values,
                duplicate_classification = classification,
                contradictory_fields, complementary_fields,
                proposed_resolution, decision_required, owner, blocks_import, in_import) %>%
  dplyr::arrange(issue, as.integer(study_call_id))

readr::write_csv(adj, file.path(DIR, sprintf("08_adjudication_table_%s.csv", STAMP)), na = "")
stopifnot("an open exception has no proposed resolution" = !any(is.na(adj$proposed_resolution)))

# ---------------------------------------------------------------- the four withheld
#
# 528 encounters are absent from REDCap and 524 are import-ready. The difference must be
# explained encounter by encounter, or "ready" is just a number.

withheld <- master %>%
  dplyr::filter(in_redcap == "FALSE", !study_call_id %in% import$study_call_id) %>%
  dplyr::left_join(open_ex %>% dplyr::select(study_call_id, issue, detail), by = "study_call_id") %>%
  dplyr::select(study_call_id, physician, insurance_arm, call_outcome,
                source_call_date, source_notes, appdate, business_days, issue, detail)
stopifnot("a withheld encounter has no exception explaining it" = !any(is.na(withheld$issue)),
          "withheld count does not reconcile" =
            nrow(withheld) == sum(master$in_redcap == "FALSE") - nrow(import))

# ---------------------------------------------------------------- readable form

md <- c(
  sprintf("# Adjudication -- %s", STAMP), "",
  sprintf("%d open decisions over %d encounters. **Nothing here has been applied.**",
          nrow(adj), dplyr::n_distinct(adj$study_call_id)), "",
  "## The four withheld encounters", "",
  sprintf("528 absent from REDCap, %d import-ready, %d withheld:", nrow(import), nrow(withheld)), "",
  "| slot | arm | outcome | notes | why withheld |", "|---|---|---|---|---|",
  sprintf("| %s | %s | %s | %s | %s |", withheld$study_call_id, withheld$insurance_arm,
          dplyr::coalesce(withheld$call_outcome, "(blank)"),
          substr(dplyr::coalesce(withheld$source_notes, ""), 1, 24), withheld$issue), "",
  "## The six duplicated slots", "",
  "| slot | records | identical | complementary | contradictory | verdict |", "|---|---|---|---|---|---|",
  sprintf("| %s | %s | %d | %d | %d | **%s** |", dup_summary$study_call_id, dup_summary$record_ids,
          dup_summary$identical, dup_summary$complementary, dup_summary$contradictory,
          dup_summary$classification), "",
  "Contradictory fields per slot:", "",
  sprintf("- slot %s: %s", dup_summary$study_call_id,
          dplyr::if_else(dup_summary$contradictory_fields == "", "(none)",
                         dup_summary$contradictory_fields)), "",
  "## Every open decision", ""
)
for (i in seq_len(nrow(adj))) {
  a <- adj[i, ]
  md <- c(md,
    sprintf("### %s -- slot %s (%s)", a$decision_id, a$study_call_id, a$issue), "",
    sprintf("- **Physician / arm**: %s, %s (pair %s)", a$physician, a$insurance_arm, a$pair_id),
    sprintf("- **Spreadsheet**: outcome=`%s` called=`%s` notes=`%s`",
            dplyr::coalesce(a$sheet_outcome, ""), dplyr::coalesce(a$sheet_call_date, ""),
            dplyr::coalesce(a$sheet_notes, "")),
    sprintf("- **REDCap**: %s", dplyr::coalesce(a$redcap_values, "no record")),
    sprintf("- **Proposed**: %s", a$proposed_resolution),
    sprintf("- **Decision needed from %s**: %s", a$owner, a$decision_required),
    sprintf("- **Blocks import**: %s", ifelse(a$blocks_import, "yes", "no")), "")
}
writeLines(md, file.path(DIR, sprintf("08_adjudication_%s.md", STAMP)))

base::message(sprintf("  decisions   %4d (%d block the import)", nrow(adj), sum(adj$blocks_import)))
base::message(sprintf("  duplicates  %4d slots: %s", nrow(dup_summary),
                      paste(dup_summary$study_call_id, dup_summary$classification,
                            collapse = ", ")))
base::message(sprintf("  withheld    %4d, all explained", nrow(withheld)))
base::message("  wrote 08_adjudication_table/_duplicate_field_compare/.md in ", DIR)
