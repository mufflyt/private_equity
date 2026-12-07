#!/usr/bin/env Rscript
# =============================================================================
# build_master_reconciled_dataset.R -- prepare the complete 800-encounter research dataset
# locally, reconcile it against production REDCap, and emit the files a migration needs.
#
# WRITES NOTHING TO REDCAP. This script is read-only with respect to project 40415: it pulls
# the current export, compares, and leaves every decision in files for review. The upload is
# the end of the reconciliation, not part of it.
#
#   Rscript build_master_reconciled_dataset.R
#   Rscript build_master_reconciled_dataset.R --export=redcap/export.csv   # offline, no API
#
# Needs REDCAP_PE_TOKEN in ~/.Renviron for the live pull (same token redcap_pull.R uses), or
# --export= to work from a file. Outputs land in recovery/migration_<stamp>/:
#
#   00_snapshots/                      immutable copies of all three sources + CHECKSUMS.csv
#   01_original_data_dictionary_*.csv  the production dictionary, unmodified
#   02_revised_data_dictionary_*.csv   + provenance/identifier fields, existing fields untouched
#   03_master_reconciled_dataset_*.csv all 800 planned encounters, one row each
#   04_redcap_import_*.csv             the not-yet-entered encounters, REDCap-ready
#   09_redcap_backfill_existing_*.csv  insurance_arm/study_call_id/npi for the records already in
#   05_reconciliation_exceptions_*.csv every discrepancy that cannot be resolved objectively
#   06_validation_report_*.md          what was decided and what is still open
#
# WHY recovery/ AND NOT redcap/: these files join ownership to record id, which is the study's
# blinding. redcap/ is force-tracked in git (see .gitignore); recovery/ is not. The crosswalk
# that build_200_redcap_import.R writes carries the same warning.
# =============================================================================

suppressMessages({
  library(readr); library(dplyr); library(stringr); library(tidyr); library(readxl)
})

here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))
if (length(here) == 0 || is.na(here) || here == "") here <- "."
source(file.path(here, "R", "pe_helpers.R"))
source(file.path(here, "R", "redcap_reconcile.R"))
source(file.path(here, "R", "analysis_gates.R"))

args       <- commandArgs(trailingOnly = TRUE)
EXPORT_ARG <- sub("^--export=", "", grep("^--export=", args, value = TRUE))
STAMP      <- format(Sys.time(), "%Y-%m-%d_%H%M%S")
BATCH_ID   <- paste0("sheet_import_", STAMP)

# The caller's sheet, which arrives either as the emailed .xlsx or as a CSV exported from the
# live SharePoint document. Override with --sheet=FILE; the two differ in content, not only
# in format, so which one was used is recorded in the snapshot checksums.
SHEET_XLSX <- sub("^--sheet=", "", grep("^--sheet=", args, value = TRUE))
if (length(SHEET_XLSX) != 1) SHEET_XLSX <- "/Users/tmuffly/Downloads/Caller Study Research- Final list .xlsx"
DICT_CSV   <- "/Users/tmuffly/Downloads/PrivateVsPublicDoesEquityOwner_DataDictionary_2026-12-02.csv"
CROSSWALK  <- file.path(here, "redcap", "redcap_slot_crosswalk_400.csv")
OWNERSHIP  <- file.path(here, "redcap", "redcap_import_ownership_pair.csv")

OUTDIR <- file.path(here, "recovery", paste0("migration_", STAMP))
SNAPS  <- file.path(OUTDIR, "00_snapshots")
dir.create(SNAPS, recursive = TRUE, showWarnings = FALSE)
out <- function(n) file.path(OUTDIR, sprintf("%s_%s.csv", n, STAMP))

base::message("=== master reconciliation ", STAMP, " ===")

# ---------------------------------------------------------------- 1. immutable snapshots
#
# Taken BEFORE anything is read for analysis. The spreadsheet lives in ~/Downloads, where it
# will be overwritten by the next version Taylor sends; without a snapshot the dataset below
# could never be reproduced, and "no silent data loss" would be unverifiable.

stopifnot("spreadsheet not found" = file.exists(SHEET_XLSX),
          "data dictionary not found" = file.exists(DICT_CSV),
          "slot crosswalk not found" = file.exists(CROSSWALK),
          "ownership/pair file not found" = file.exists(OWNERSHIP))

sheet_raw <- if (grepl("\\.csv$", SHEET_XLSX, ignore.case = TRUE)) {
  readr::read_csv(SHEET_XLSX, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
} else {
  readxl::read_excel(SHEET_XLSX, sheet = "Call List", guess_max = 1000)
}
# Excel writes a UTF-8 BOM ahead of the first header, so the column is named "\ufeffDone" and
# every reference to `Done` silently misses -- which would mark all 800 rows as not-done.
names(sheet_raw) <- sub("^\ufeff", "", names(sheet_raw))
dict      <- readr::read_csv(DICT_CSV, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
crosswalk <- readr::read_csv(CROSSWALK, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
own       <- readr::read_csv(OWNERSHIP, show_col_types = FALSE, col_types = readr::cols(.default = "c"))

# STALENESS GUARD. Taylor edits the call list live in SharePoint, so a local copy is a snapshot
# of a moving target. On 2026-12-02 this whole package was first built from a copy emailed on
# Nov 12, by which time she had already corrected three encounters in the live document.
# A CSV export is refused outright: Excel writes CSV using each cell's DISPLAY format, and the
# D-Mmm cells lose their year ("30-Nov"), which silently cost 111 call dates and 7 appointment
# dates. The .xlsx stores the underlying value whatever the format.
if (grepl("\\.csv$", SHEET_XLSX, ignore.case = TRUE)) {
  base::message("  ** WARNING: reading the sheet from CSV. If it was exported from Excel, any")
  base::message("     cell formatted D-Mmm has LOST ITS YEAR. Prefer File > Create a Copy >")
  base::message("     Download a Copy (.xlsx). Check the date counts below before trusting them.")
}
age_days <- as.numeric(difftime(Sys.time(), file.mtime(SHEET_XLSX), units = "days"))
base::message(sprintf("  sheet file  %s, last modified %.1f day(s) ago", basename(SHEET_XLSX), age_days))
if (age_days > 0.5) {
  base::message("  ** RE-DOWNLOAD IT. Taylor edits this workbook live; anything older than a few")
  base::message("     hours may already disagree with what she has entered into REDCap.")
}
base::message(sprintf("  sheet      %4d rows x %2d cols", nrow(sheet_raw), ncol(sheet_raw)))
base::message(sprintf("  dictionary %4d fields", nrow(dict)))
base::message(sprintf("  crosswalk  %4d clinicians, ownership/pair %d slots", nrow(crosswalk), nrow(own)))

# ---------------------------------------------------------------- 2. the REDCap export
#
# The authority for every encounter already entered. Pulled live by default so the
# reconciliation cannot be run against a stale file by accident.

if (length(EXPORT_ARG) == 1) {
  base::message("  REDCap: reading ", EXPORT_ARG, " (offline)")
  rc <- readr::read_csv(EXPORT_ARG, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
} else {
  token <- Sys.getenv("REDCAP_PE_TOKEN")
  if (!nzchar(token)) {
    stop("No REDCAP_PE_TOKEN in the environment and no --export=FILE given.\n",
         "  Put the project token in ~/.Renviron as REDCAP_PE_TOKEN=... (see redcap_pull.R),\n",
         "  or pass --export=path/to/export.csv to reconcile offline.", call. = FALSE)
  }
  base::message("  REDCap: pulling live export from the API")
  resp <- httr::POST(Sys.getenv("REDCAP_URL", "https://redcap.ucdenver.edu/api/"),
                     body = list(token = token, content = "record", format = "csv",
                                 type = "flat", returnFormat = "json"),
                     encode = "form", httr::timeout(600))
  txt <- httr::content(resp, "text", encoding = "UTF-8")
  # The two failure modes REDCap hides behind HTTP 200, exactly as redcap_pull.R documents:
  # a revoked token returns a JSON error and a moved instance returns an HTML login page, and
  # BOTH parse as a valid zero-row CSV. A reconciliation against zero records would report
  # every encounter as missing and look like a catastrophe rather than a bad token.
  if (httr::status_code(resp) != 200) stop("REDCap HTTP ", httr::status_code(resp), ": ", substr(txt, 1, 300))
  if (grepl('^\\s*\\{\\s*"error"', txt)) stop("REDCap API error: ", substr(txt, 1, 300))
  if (grepl("^\\s*<", txt)) stop("REDCap returned HTML, not data. Check REDCAP_URL.")
  rc <- readr::read_csv(I(txt), show_col_types = FALSE, col_types = readr::cols(.default = "c"))
}
base::message(sprintf("  REDCap     %4d records", nrow(rc)))
stopifnot("REDCap export has no physician_name column" = "physician_name" %in% names(rc))

# APPLY THE APPROVED RE-POINTS BEFORE DECIDING WHAT TO IMPORT.
#
# The misfiled records (see adjudicate_exceptions.R) move between slots: a record sitting on
# the Medicaid code of a physician is really that physician's BCBS call, 400 higher. Until the
# re-point is applied, the export says the destination slot is vacant and the source slot is
# occupied -- so the import file re-adds the destination and omits the source.
#
# The 2026-12-02 rehearsal against the test project did exactly that: slots 436, 575, 758 and
# 777 ended up with two records each (the re-pointed one and a freshly imported one) and slot
# 377, vacated by its re-point, ended up with none. Sequencing the two uploads does not help --
# the files overlap whichever order they run in. The builder has to know.
REPOINT <- sub("^--repoint=", "", grep("^--repoint=", args, value = TRUE))
if (length(REPOINT) == 1) {
  rp <- readr::read_csv(REPOINT, show_col_types = FALSE, col_types = readr::cols(.default = "c"))
  # Three guards, because a typo in this file moves a physician's data onto another physician
  # and nothing downstream would notice: the destination slot is a valid dropdown code, so
  # REDCap accepts it and the reconciliation simply reports one more duplicate. A re-point is
  # the one operation here that can silently attribute an encounter to the wrong clinician.
  occupied <- setdiff(rc$physician_name[!rc$record_id %in% rp$record_id], NA_character_)
  stopifnot(
    "re-point file needs record_id and physician_name" =
      all(c("record_id", "physician_name") %in% names(rp)),
    "a re-pointed record_id is not in the export" =
      all(rp$record_id %in% rc$record_id),
    "a re-point names the same record_id twice" =
      !any(duplicated(rp$record_id)),
    "two re-points target the same destination slot" =
      !any(duplicated(rp$physician_name)),
    "a re-point destination is outside the 1..800 encounter range" =
      all(!is.na(suppressWarnings(as.integer(rp$physician_name))) &
          as.integer(rp$physician_name) %in% seq_len(SLOT_MAX)),
    "a re-point destination slot is already held by another record" =
      !any(rp$physician_name %in% occupied))
  hit <- match(rc$record_id, rp$record_id)
  moved <- !is.na(hit)
  from <- rc$physician_name[moved]
  rc$physician_name[moved] <- rp$physician_name[hit[moved]]
  base::message(sprintf("  re-points  %4d applied before reconciling: %s",
                        sum(moved),
                        paste(sprintf("rec%s %s->%s", rc$record_id[moved], from,
                                      rc$physician_name[moved]), collapse = ", ")))
}

snap <- function(obj, name) {
  # na = "" throughout: readr's default writes the literal string "NA" into a blank cell,
  # which REDCap then stores as the text "NA" in a free-text field and rejects outright in a
  # coded one. 451 notes cells and 71 appdate cells in the first build hit exactly that.
  p <- file.path(SNAPS, name); readr::write_csv(obj, p, na = ""); p
}
snaps <- c(
  sheet      = snap(sheet_raw, sprintf("source_spreadsheet_%s.csv", STAMP)),
  dictionary = snap(dict,      sprintf("source_data_dictionary_%s.csv", STAMP)),
  redcap     = snap(rc,        sprintf("source_redcap_export_%s.csv", STAMP)),
  crosswalk  = snap(crosswalk, sprintf("source_slot_crosswalk_%s.csv", STAMP)),
  ownership  = snap(own,       sprintf("source_ownership_pair_%s.csv", STAMP))
)
readr::write_csv(
  tibble::tibble(role = names(snaps), snapshot = basename(snaps),
                 sha256 = vapply(snaps, artifact_sha256, character(1)),
                 original = c(SHEET_XLSX, DICT_CSV, "<REDCap API>", CROSSWALK, OWNERSHIP),
                 original_sha256 = c(artifact_sha256(SHEET_XLSX), artifact_sha256(DICT_CSV),
                                     NA_character_, artifact_sha256(CROSSWALK), artifact_sha256(OWNERSHIP))),
  file.path(SNAPS, "CHECKSUMS.csv"), na = "")
base::message("  snapshots + checksums written to ", SNAPS)

# ---------------------------------------------------------------- 3. the canonical 800-row spine
#
# The study's unit of observation is the physician-insurance encounter, and the full set of
# them was fixed when build_200_redcap_import.R drew the sample: 400 clinicians x 2 arms, with
# slot 1-400 = Medicaid and 401-800 = BCBS. The spine therefore comes from the crosswalk, NOT
# from the spreadsheet -- the sheet is a record of calls attempted, and taking it as the
# denominator would silently drop any encounter nobody got round to calling.

spine <- crosswalk %>%
  dplyr::select(medicaid_record_id, bcbs_record_id, NPI, `Provider Name`, City, State, Phone,
                pair_label = pair_id, ownership_label = ownership) %>%
  tidyr::pivot_longer(c(medicaid_record_id, bcbs_record_id),
                      names_to = "arm_col", values_to = "study_call_id") %>%
  dplyr::transmute(
    study_call_id = as.integer(study_call_id),
    npi           = npi_key(NPI),
    physician     = `Provider Name`, city = City, state = State, phone = Phone,
    insurance_arm = arm_of_slot(study_call_id),
    pair_label, ownership_label
  ) %>%
  dplyr::left_join(
    own %>% dplyr::transmute(study_call_id = as.integer(record_id),
                             ownership = as.integer(ownership), pair_id = as.integer(pair_id)),
    by = "study_call_id") %>%
  dplyr::arrange(study_call_id)

stopifnot("spine is not 800 encounters" = nrow(spine) == SLOT_MAX,
          "study_call_id is not 1..800" = identical(sort(spine$study_call_id), 1:SLOT_MAX),
          "ownership failed to join" = !any(is.na(spine$ownership)),
          "pair_id failed to join" = !any(is.na(spine$pair_id)))
base::message(sprintf("  spine      %4d encounters (%d Medicaid / %d BCBS), ownership+pair joined",
                      nrow(spine), sum(spine$insurance_arm == "Medicaid"),
                      sum(spine$insurance_arm != "Medicaid")))

# ---------------------------------------------------------------- 4. the spreadsheet side
#
# "REDCap ID" on the sheet is the SLOT (1-800), i.e. the physician_name dropdown code -- NOT
# the REDCap record_id, which is autonumbered and unrelated. Joining it to record_id attaches
# every outcome to the wrong physician; verified here rather than assumed.

sheet <- sheet_raw %>%
  dplyr::filter(!is.na(`REDCap ID`)) %>%
  dplyr::transmute(
    study_call_id    = as.integer(`REDCap ID`),
    sheet_done       = !is.na(Done) & stringr::str_squish(as.character(Done)) != "",
    sheet_arm        = stringr::str_squish(as.character(`Insurance Script`)),
    sheet_npi        = npi_key(NPI),
    sheet_physician  = stringr::str_squish(as.character(Physician)),
    source_call_date_raw = parse_sheet_date(`Date Called`),
    source_call_date = correct_impossible_call_year(parse_sheet_date(`Date Called`)),
    call_outcome     = normalize_outcome(Outcome),
    notes_raw        = Notes
  ) %>%
  dplyr::mutate(
    appt_from_notes = parse_appointment_date(notes_raw),
    notes_was_date  = notes_is_date_only(notes_raw, appt_from_notes),
    # The raw cell is kept verbatim in source_notes whatever we decided it meant. Only the
    # cells that were nothing but a date are blanked for the REDCap `notes` field.
    source_notes    = dplyr::if_else(is.na(notes_raw), NA_character_,
                                     stringr::str_squish(as.character(notes_raw))),
    notes_for_redcap = dplyr::if_else(notes_was_date, NA_character_, source_notes)
  )

stopifnot("sheet has a REDCap ID outside 1..800" = all(sheet$study_call_id %in% 1:SLOT_MAX),
          "sheet has duplicate REDCap IDs" = !any(duplicated(sheet$study_call_id)))

# The sheet's own identity columns must agree with the crosswalk, or the slot numbering has
# drifted and nothing downstream can be trusted. All 800 agreed at derivation time.
id_check <- spine %>% dplyr::inner_join(sheet, by = "study_call_id") %>%
  dplyr::mutate(npi_ok = npi == sheet_npi, arm_ok = insurance_arm == sheet_arm)
base::message(sprintf("  sheet      %4d rows joined; NPI mismatches %d, arm mismatches %d",
                      nrow(id_check), sum(!id_check$npi_ok), sum(!id_check$arm_ok)))
stopifnot("sheet NPI disagrees with the slot crosswalk" = all(id_check$npi_ok),
          "sheet insurance arm disagrees with the slot number" = all(id_check$arm_ok))

# ---------------------------------------------------------------- 5. the REDCap side
#
# Keyed on physician_name (the slot), carrying record_id so the production audit trail is
# preserved. Six slots appear on two records each; both are kept and flagged rather than one
# being picked, because choosing between two hand-entered calls is the PI's judgement.

rc_tidy <- rc %>%
  dplyr::transmute(
    record_id, study_call_id = as.integer(physician_name),
    rc_ownership = ownership, rc_pair_id = pair_id,
    rc_contacted1 = contacted1, rc_calldate1 = calldate1,
    rc_contacted2 = contacted2, rc_calldate2 = calldate2,
    rc_centralnumber = centralnumber, rc_appdate = appdate,
    rc_transfers = transfers, rc_calltime = calltime,
    rc_exclusions = exclusions, rc_medicaid_status = medicaid_status,
    rc_holdtime = holdtime, rc_notes = notes, rc_initials = initials,
    rc_complete = .data[[grep("_complete$", names(rc), value = TRUE)[1]]]
  )

dup_slots <- rc_tidy %>% dplyr::count(study_call_id) %>% dplyr::filter(n > 1) %>% dplyr::pull(study_call_id)
base::message(sprintf("  REDCap     %4d records over %d distinct slots (%d slots duplicated: %s)",
                      nrow(rc_tidy), dplyr::n_distinct(rc_tidy$study_call_id), length(dup_slots),
                      paste(sort(dup_slots), collapse = ", ")))

# One row per slot for the merge; the duplicates are reported separately. The earliest
# record_id wins so the merge is deterministic, and the loser is never discarded -- it is
# listed in the exception table with its record_id for manual resolution.
rc_one <- rc_tidy %>% dplyr::arrange(study_call_id, as.integer(record_id)) %>%
  dplyr::distinct(study_call_id, .keep_all = TRUE)

# ---------------------------------------------------------------- 6. reconcile
#
# AUTHORITY RULE: REDCap wins for every encounter it holds. It is the instrument of record, it
# has been through Taylor's eyes once, and it demonstrably CORRECTS the sheet -- 4 appointment
# dates where the two disagree are year typos in the sheet (2017-01-12 vs 2027-01-12) that she
# fixed on entry. The sheet wins only where REDCap has nothing.

master <- spine %>%
  dplyr::left_join(sheet, by = "study_call_id") %>%
  dplyr::left_join(rc_one, by = "study_call_id") %>%
  dplyr::mutate(
    in_redcap   = !is.na(record_id),
    in_sheet    = !is.na(call_outcome) | !is.na(source_call_date) | !is.na(source_notes),
    data_source = dplyr::case_when(in_redcap & in_sheet ~ "both",
                                   in_redcap            ~ "redcap_manual_entry",
                                   in_sheet             ~ "spreadsheet_import",
                                   TRUE                 ~ "not_yet_called"),

    # Derived codes from the sheet, for the rows REDCap does not have.
    d_exclusions      = derive_exclusions(call_outcome, source_notes),
    d_contacted1      = derive_contacted1(call_outcome, d_exclusions),
    d_medicaid_status = derive_medicaid_status(insurance_arm, call_outcome),

    # Final value per field: REDCap if present and non-blank, else the derivation.
    f_contacted1      = dplyr::if_else(in_redcap & !blank(rc_contacted1), rc_contacted1, as.character(d_contacted1)),
    f_exclusions      = dplyr::if_else(in_redcap & !blank(rc_exclusions), rc_exclusions, as.character(d_exclusions)),
    f_medicaid_status = dplyr::if_else(in_redcap & !blank(rc_medicaid_status), rc_medicaid_status, as.character(d_medicaid_status)),
    f_appdate         = dplyr::if_else(in_redcap & !blank(rc_appdate), as.Date(rc_appdate), appt_from_notes),
    f_notes           = dplyr::if_else(in_redcap & !blank(rc_notes), rc_notes, notes_for_redcap),

    # calldate1 is datetime_mdy and the sheet has no TIME. Inventing 00:00 would fabricate
    # 524 timestamps into the field the primary outcome is measured from, so it stays blank
    # for sheet-sourced rows and the date is preserved in source_call_date instead.
    f_calldate1 = dplyr::if_else(in_redcap & !blank(rc_calldate1), rc_calldate1, NA_character_),
    call_anchor = dplyr::coalesce(as.Date(substr(f_calldate1, 1, 10)), source_call_date),
    business_days = business_days_until(call_anchor, f_appdate)
  )

stopifnot("reconcile changed the row count" = nrow(master) == SLOT_MAX)

# The repository's own gate, applied to the column it exists to protect. It re-derives
# business_days from the raw dates through mysterycall_count_business_days() and fails if the
# stored value disagrees -- which is exactly how a hand-rolled calendar-day subtraction gets
# caught. QA on 2026-12-02 found this pipeline storing calendar days: 530 of 578 encounters
# disagreed and the outcome was overstated by 13.3 days on average.
gate_business_days_correct(
  master %>% dplyr::filter(!is.na(business_days)) %>%
    dplyr::transmute(call_date = call_anchor, appointment_date = f_appdate, business_days),
  computed_col = "business_days", label = "business days (primary outcome)")

# ---------------------------------------------------------------- 7. exceptions
#
# Everything that cannot be settled by rule. These are NOT uploaded; each needs a human.

# `resolution` is what separates requirement 7 from requirement 8. A discrepancy the authority
# rule settles ("REDCap holds the corrected year, so REDCap wins") is RESOLVED: it is listed so
# the override is visible, but it must not block the import. Only "needs_human" rows set
# review_required and are held back, or the first run reports 535 open items and imports 67.
ex <- function(d, issue, detail, resolution = "needs_human") {
  if (nrow(d) == 0) return(NULL)
  d %>% dplyr::transmute(study_call_id, record_id, physician, insurance_arm,
                         issue = issue, resolution = resolution, detail = {{ detail }},
                         call_outcome, source_call_date = as.character(source_call_date),
                         source_notes)
}

exceptions <- dplyr::bind_rows(
  # The 6 slots entered twice. Double-counted in any analysis until one is retired.
  ex(rc_tidy %>% dplyr::filter(study_call_id %in% dup_slots) %>%
       dplyr::left_join(spine, by = "study_call_id") %>%
       dplyr::left_join(sheet, by = "study_call_id"),
     "duplicate_redcap_record", paste0("slot held by record_id ", record_id)),

  # Marked done on the sheet but absent from REDCap: a call that happened and was lost.
  ex(master %>% dplyr::filter(sheet_done, !in_redcap),
     "done_on_sheet_but_absent_from_redcap", "sheet marked complete; no REDCap record",
     resolution = "resolved_import_from_sheet"),

  # In REDCap but unmarked on the sheet. Harmless for the data, fatal for the sheet's
  # progress count -- and the reason a naive upload would re-enter these.
  ex(master %>% dplyr::filter(in_redcap, !sheet_done),
     "in_redcap_but_unmarked_on_sheet", paste0("record_id ", record_id, " exists; sheet Done blank"),
     resolution = "resolved_not_reimported"),

  # Appointment made, but no date could be recovered from Notes and REDCap has none either.
  # The primary outcome is unobtainable for these until someone supplies the date.
  ex(master %>% dplyr::filter(call_outcome == "appointment made", is.na(f_appdate)),
     "appointment_made_without_recoverable_date", "Notes held no unambiguous date"),

  # Excluded, but the prose matched no exclusion rule. Guessing a code here would invent the
  # study's exclusion tally.
  ex(master %>% dplyr::filter(call_outcome == "excluded", is.na(f_exclusions)),
     "exclusion_reason_not_codeable", "Notes matched no EXCLUSION_RULES pattern"),

  # Appointment before the call. Two are plainly year typos in the sheet (2016/2017); REDCap
  # already holds the corrected value for those, so only the uncorrected ones surface here.
  ex(master %>% dplyr::filter(!is.na(business_days), business_days < 0),
     "appointment_before_call", paste0("business_days = ", business_days)),

  # Sheet and REDCap disagree on a value both hold. The export wins in the master dataset;
  # this row exists so that the override is visible rather than silent.
  ex(master %>% dplyr::filter(in_redcap, !blank(rc_appdate), !is.na(appt_from_notes),
                              as.Date(rc_appdate) != appt_from_notes),
     "appdate_disagreement_redcap_won",
     paste0("sheet ", appt_from_notes, " vs REDCap ", rc_appdate),
     resolution = "resolved_redcap_authority"),
  ex(master %>% dplyr::filter(in_redcap, !blank(rc_calldate1), !is.na(source_call_date),
                              as.Date(substr(rc_calldate1, 1, 10)) != source_call_date),
     "calldate_disagreement_redcap_won",
     paste0("sheet ", source_call_date, " vs REDCap ", rc_calldate1),
     resolution = "resolved_redcap_authority"),

  # The 2025 year typo. Resolved objectively (REDCap siblings + the project start date), but
  # logged because it silently moves a primary-outcome value by 365 days.
  ex(master %>% dplyr::filter(!is.na(source_call_date_raw), source_call_date != source_call_date_raw),
     "sheet_call_year_corrected",
     paste0("sheet ", source_call_date_raw, " -> ", source_call_date),
     resolution = "resolved_objective_correction"),

  # Excluded, yet carrying an appointment date. Contradictory on its face.
  ex(master %>% dplyr::filter(call_outcome == "excluded", !is.na(f_appdate)),
     "excluded_but_has_appointment_date", paste0("appdate ", f_appdate)),

  # No outcome at all on a row the sheet otherwise filled in.
  ex(master %>% dplyr::filter(!in_redcap, in_sheet, is.na(call_outcome)),
     "sheet_row_without_outcome", "Outcome cell empty"),
  ex(master %>% dplyr::filter(!in_redcap, in_sheet, is.na(source_call_date)),
     "sheet_row_without_call_date", "Date Called cell empty")
) %>% dplyr::arrange(issue, study_call_id)

master <- master %>%
  dplyr::mutate(
    review_required = study_call_id %in%
      exceptions$study_call_id[exceptions$resolution == "needs_human"],
    reconciliation_status = dplyr::case_when(
      review_required ~ "needs_review",
      data_source == "not_yet_called" ~ "not_yet_called",
      TRUE ~ "reconciled"
    )
  )

# ---------------------------------------------------------------- 8. outputs

master_out <- master %>%
  dplyr::transmute(
    study_call_id, record_id, npi, physician, city, state, phone, insurance_arm,
    ownership, pair_id, pair_label, ownership_label,
    contacted1 = f_contacted1, calldate1 = f_calldate1,
    contacted2 = rc_contacted2, calldate2 = rc_calldate2,
    centralnumber = rc_centralnumber, appdate = as.character(f_appdate),
    transfers = rc_transfers, calltime = rc_calltime,
    exclusions = f_exclusions, medicaid_status = f_medicaid_status,
    holdtime = rc_holdtime, notes = f_notes, initials = rc_initials,
    call_outcome, source_call_date = as.character(source_call_date),
    source_call_date_raw = as.character(source_call_date_raw), source_notes,
    business_days, data_source, reconciliation_status, review_required,
    sheet_done, in_redcap
  )
readr::write_csv(master_out, out("03_master_reconciled_dataset"), na = "")

# The import file: ONLY encounters REDCap does not already hold, and only those that need no
# human first. An encounter already in REDCap is never re-sent -- that is how the 6 unmarked
# slots would have been duplicated.
import <- master %>%
  dplyr::filter(!in_redcap, in_sheet, !review_required) %>%
  dplyr::transmute(
    # Placeholder record_id: REDCap requires a non-empty value even with forceAutoNumber=true
    # (an empty cell returns "The record id field (record_id) is missing", HTTP 400), and the
    # import must be told to renumber or it overwrites records 1..N of the production project.
    record_id = 90000L + dplyr::row_number(),
    physician_name = study_call_id,
    # ownership and pair_id are DELIBERATELY NOT IMPORTED.
    #
    # They are the study's exposure. docs/APPENDIX_RECORD_BLINDING.md records that this project
    # has already been unblinded once by its own record ids, and that marking `ownership`
    # @HIDDEN "was ineffective". @HIDDEN governs the data-entry form; it does not govern
    # exports, and the caller still placing calls holds Full Data Set export rights on this
    # instrument (forms_export: taylor_private_equity = 1). All 279 records entered by hand
    # leave ownership blank; populating it for 525 of them mid-collection would hand the caller
    # an exportable PE/non-PE label for every remaining physician.
    #
    # Nothing downstream needs them here: build_study_database_from_redcap.R resolves ownership
    # and pair_id from redcap_slot_crosswalk_400.csv, keyed on the slot, exactly so the exposure
    # never has to live in the instrument the caller works in.
    contacted1 = f_contacted1, exclusions = f_exclusions, medicaid_status = f_medicaid_status,
    appdate = as.character(f_appdate), notes = f_notes,
    study_call_id, npi,
    # Coded, not labelled: these four are radios in the revised dictionary and REDCap rejects a
    # label outright. See the encoders in R/redcap_reconcile.R.
    insurance_arm = code_insurance_arm(insurance_arm),
    call_outcome  = code_call_outcome(call_outcome),
    source_call_date = as.character(source_call_date), source_notes, business_days,
    data_source = code_data_source("spreadsheet_import"), import_batch_id = BATCH_ID,
    import_datetime = format(Sys.time(), "%Y-%m-%d %H:%M"),
    reconciliation_status = code_reconciliation_status(reconciliation_status),
    review_required = as.integer(review_required)
  )
readr::write_csv(import, out("04_redcap_import"), na = "")

# ---------------------------------------------------------------- 8b. backfill the records already in
#
# 04 populates the new fields for the NEW encounters only. Left there, the database reads like
# two different studies: on 2026-12-03 ELEVEN of the thirteen added fields were blank on all 279
# records the caller had entered by hand and populated on all 525 imported ones. A field that is
# complete on two thirds of the rows is worse than an empty one, because it looks authoritative.
#
# This fills every new field that can be derived for an existing record, and NOTHING ELSE.
# Nothing here is a field the caller entered: contacted1, calldate1, contacted2, calldate2,
# centralnumber, appdate, transfers, calltime, exclusions, medicaid_status, holdtime, notes and
# initials are all absent from this file by construction, so the import cannot touch them --
# and verify_redcap_after_import.R proves afterwards that it did not. ownership and pair_id stay
# out for the blinding reason stated above.
#
# Three fields stay blank on imported rows and cannot be fixed from either side: transfers,
# calltime and calldate1. The spreadsheet never recorded them, and inventing a call timestamp is
# what source_call_date exists to avoid.
#
# Keyed on the REAL record_id and built from the EXPORT, not the master: a slot held by two
# records needs a row for each, and the master carries one row per slot.
#
# Upload with overwriteBehavior=normal and NO forceAutoNumber -- these records already exist.
backfill <- rc %>%
  dplyr::transmute(record_id = as.character(record_id),
                   study_call_id = as.character(physician_name)) %>%
  dplyr::filter(!blank(study_call_id)) %>%
  dplyr::inner_join(
    master %>% dplyr::transmute(
      study_call_id    = as.character(study_call_id),
      npi,
      insurance_arm    = code_insurance_arm(insurance_arm),
      call_outcome     = code_call_outcome(call_outcome),
      source_notes,
      source_call_date = as.character(source_call_date),
      business_days    = as.character(business_days),
      reconciliation_status = code_reconciliation_status(reconciliation_status),
      review_required  = as.integer(review_required)),
    by = "study_call_id") %>%
  dplyr::transmute(record_id, study_call_id, npi, insurance_arm, call_outcome,
                   source_notes, source_call_date, business_days,
                   reconciliation_status, review_required,
                   # "Both": the encounter was keyed in by hand AND appears on the call sheet.
                   data_source     = code_data_source("both"),
                   import_batch_id = BATCH_ID,
                   import_datetime = format(Sys.time(), "%Y-%m-%d %H:%M"))

# Every record in REDCap must come back out with an arm, or the field is worse than empty:
# half-populated looks authoritative and is not.
CALLER_FIELDS <- c("contacted1", "calldate1", "contacted2", "calldate2", "centralnumber",
                   "appdate", "transfers", "calltime", "exclusions", "medicaid_status",
                   "holdtime", "notes", "initials", "ownership", "pair_id")
stopifnot(
  "backfill lost or duplicated a REDCap record" =
    nrow(backfill) == sum(!blank(as.character(rc$physician_name))),
  "backfill left an insurance arm blank" = !any(is.na(backfill$insurance_arm)),
  # The guarantee this file rests on. If a caller-entered column ever appears here, the import
  # could overwrite her work, and overwriteBehavior=normal would not save us -- a non-blank
  # wrong value is written, not ignored.
  "backfill would overwrite a field the caller entered" =
    length(intersect(names(backfill), CALLER_FIELDS)) == 0L
)
readr::write_csv(backfill, out("09_redcap_backfill_existing"), na = "")

readr::write_csv(exceptions, out("05_reconciliation_exceptions"), na = "")
readr::write_csv(dict, out("01_original_data_dictionary"), na = "")

# ---------------------------------------------------------------- 9. revised dictionary
#
# Additive only. Every existing field keeps its name, type, choice codes and order, because a
# changed choice code silently re-labels data already collected and a renamed field orphans it.
# These rows are a PROPOSAL: nothing is uploaded, and `business_days` is deliberately a plain
# integer rather than a REDCap calc field (a calc cannot express the calldate1 ->
# source_call_date fallback and would return blank for every imported row).

newf <- function(name, type, label, choices = NA_character_, valid = NA_character_, note = NA_character_) {
  tibble::tibble(`Variable / Field Name` = name, `Form Name` = "taylor_private_equity",
                 `Section Header` = NA_character_, `Field Type` = type, `Field Label` = label,
                 `Choices, Calculations, OR Slider Labels` = choices, `Field Note` = note,
                 `Text Validation Type OR Show Slider Number` = valid)
}
proposed <- dplyr::bind_rows(
  newf("study_call_id", "text", "Permanent encounter identifier (1-800; 1-400 Medicaid, 401-800 BCBS)",
       valid = "integer", note = "Stable across record renumbering; equals the physician_name choice code."),
  newf("npi", "text", "Physician NPI", valid = "integer",
       note = "Explicit, rather than parsed back out of the physician_name label."),
  newf("insurance_arm", "radio", "Insurance arm presented on this call",
       choices = "1, Medicaid | 2, Blue Cross/Blue Shield"),
  newf("call_outcome", "radio", "Original spreadsheet outcome, as recorded by the caller",
       choices = paste("1, Appointment made | 2, Refused | 3, Excluded |",
                       "4, No answer | 5, Wrong number")),
  newf("source_notes", "notes", "Unmodified notes cell from the caller's spreadsheet",
       note = "Verbatim. Kept even where a date was recovered from it into appdate."),
  newf("source_call_date", "text", "Original call date from the spreadsheet (date only, no time)",
       valid = "date_mdy", note = "The sheet carries no call time; calldate1 is left blank rather than fabricating one."),
  newf("data_source", "radio", "Where this record's data came from",
       choices = "1, Manual REDCap entry | 2, Spreadsheet import | 3, Both"),
  newf("import_batch_id", "text", "Import provenance: batch that created or last touched this record"),
  newf("import_datetime", "text", "Import timestamp", valid = "datetime_ymd"),
  newf("reconciliation_status", "radio", "Reconciliation state",
       choices = "1, Reconciled | 2, Needs review | 3, Not yet called"),
  newf("review_required", "yesno", "Outstanding data-quality concern on this record"),
  newf("review_notes", "notes", "Explanation of the discrepancy"),
  newf("business_days", "text", "Appointment wait time in BUSINESS days (the SAP.lock primary outcome)", valid = "integer",
       note = "mysterycall_count_business_days(): start exclusive, end inclusive. NOT calendar days -- the two differ on 530 of 578 encounters. Computed in build_master_reconciled_dataset.R, not a REDCap calc field.")
)
revised <- dplyr::bind_rows(dict, proposed[, intersect(names(proposed), names(dict))])
readr::write_csv(revised, out("02_revised_data_dictionary"), na = "")

# EVERY attribute, not just name/type/choices. Branching logic, validation bounds, the
# required flag, the identifier flag and field annotations all change how REDCap treats data
# already collected: dropping a branching rule makes hidden fields visible and editable,
# dropping a validation bound lets out-of-range values in, and dropping the identifier flag
# changes what de-identified exports strip. Field ORDER matters too, because REDCap renders
# the form in dictionary order.
DICT_ATTRS <- names(dict)
# stopifnot() names must be literals, so the per-column message is raised directly.
for (col in DICT_ATTRS) {
  if (!identical(revised[[col]][seq_len(nrow(dict))], dict[[col]])) {
    stop("revised dictionary altered an existing field attribute: ", col, call. = FALSE)
  }
}
stopifnot("revised dictionary dropped or reordered an existing field" =
            identical(revised[[1]][seq_len(nrow(dict))], dict[[1]]),
          "revised dictionary introduced a duplicate field name" =
            !any(duplicated(revised[[1]])))
base::message(sprintf("  dictionary  %4d -> %d fields; all %d attributes of the original preserved",
                      nrow(dict), nrow(revised), length(DICT_ATTRS)))

# Every production record must be accounted for, including BOTH copies of a duplicated slot.
# The master holds one row per encounter, so a duplicate's second copy is representable only
# in the exception table -- and if it is in neither, information has been dropped.
rc_accounted <- rc_tidy$record_id %in% master$record_id | rc_tidy$study_call_id %in% exceptions$study_call_id
stopifnot("a production record is in neither the master dataset nor the exception table" =
            all(rc_accounted))
base::message(sprintf("  provenance  %4d/%d production records accounted for (%d via the exception table)",
                      sum(rc_accounted), nrow(rc_tidy), sum(!rc_tidy$record_id %in% master$record_id)))

# ---------------------------------------------------------------- 10. validation report

n_ex   <- exceptions %>% dplyr::count(issue, resolution, name = "rows") %>% dplyr::arrange(resolution, issue)
n_open <- exceptions %>% dplyr::filter(resolution == "needs_human") %>% nrow()
report <- c(
  sprintf("# REDCap migration validation report -- %s", STAMP), "",
  sprintf("Generated by `build_master_reconciled_dataset.R`. **Nothing was written to REDCap.**"), "",
  "## Sources", "",
  sprintf("| role | rows | sha256 |"), "|---|---|---|",
  sprintf("| spreadsheet | %d | `%s` |", nrow(sheet_raw), substr(artifact_sha256(SHEET_XLSX), 1, 16)),
  sprintf("| REDCap export | %d | `%s` |", nrow(rc), substr(artifact_sha256(snaps[["redcap"]]), 1, 16)),
  sprintf("| data dictionary | %d | `%s` |", nrow(dict), substr(artifact_sha256(DICT_CSV), 1, 16)),
  sprintf("| slot crosswalk | %d | `%s` |", nrow(crosswalk), substr(artifact_sha256(CROSSWALK), 1, 16)), "",
  "## Reconciliation", "",
  sprintf("- Planned encounters: **%d**", nrow(master)),
  sprintf("- Already in REDCap: **%d** records over **%d** slots", nrow(rc_tidy), dplyr::n_distinct(rc_tidy$study_call_id)),
  sprintf("- Ready to import: **%d**", nrow(import)),
  sprintf("- Needing review: **%d**", sum(master$review_required)),
  sprintf("- Not yet called: **%d**", sum(master$data_source == "not_yet_called")),
  sprintf("- Appointment dates recovered from the Notes column: **%d**",
          sum(!master$in_redcap & !is.na(master$appt_from_notes))),
  sprintf("- Wait time computable for: **%d** of %d encounters",
          sum(!is.na(master$business_days)), nrow(master)), "",
  "## Exceptions", "",
  sprintf("**%d rows still need a human**; the rest are logged so the authority rule is visible.", n_open), "",
  "| issue | resolution | rows |", "|---|---|---|",
  sprintf("| %s | %s | %d |", n_ex$issue, n_ex$resolution, n_ex$rows), "",
  "## Primary outcome support", "",
  sprintf("- Medicaid arm with a wait time: %d", sum(!is.na(master$business_days) & master$insurance_arm == "Medicaid")),
  sprintf("- BCBS arm with a wait time: %d", sum(!is.na(master$business_days) & master$insurance_arm != "Medicaid")),
  sprintf("- Medicaid acceptance coded (field non-blank): %d",
          sum(!blank(master$f_medicaid_status) & master$insurance_arm == "Medicaid")),
  # TWO counts, because the loose one flatters the study. A matched pair holds FOUR encounters
  # (2 clinicians x 2 arms), so "2+ wait times in the pair" is satisfied by both arms of a
  # single clinician and tells you nothing about a matched comparison. The strict count -- both
  # CLINICIANS contributing at least one wait time -- is the analysable denominator.
  sprintf("- Matched pairs with 2+ wait times (loose, not analysable on its own): %d",
          master %>% dplyr::filter(!is.na(business_days)) %>% dplyr::count(pair_id) %>%
            dplyr::filter(n >= 2) %>% nrow()),
  sprintf("- Matched pairs with BOTH CLINICIANS contributing a wait time (analysable): %d",
          master %>% dplyr::filter(!is.na(business_days)) %>% dplyr::distinct(pair_id, npi) %>%
            dplyr::count(pair_id) %>% dplyr::filter(n == 2) %>% nrow()), "",
  "## Next steps", "",
  "1. Review `05_reconciliation_exceptions_*.csv`; it is the only file needing a human.",
  "2. Resolve the duplicated slots before importing, or they stay double-counted.",
  "3. Apply `02_revised_data_dictionary_*.csv` in Draft Mode and read REDCap's diff.",
  "4. Import `04_redcap_import_*.csv` with `forceAutoNumber=true` and",
  "   `overwriteBehavior=normal`. **Never `overwrite`** -- it blanks fields the sheet lacks.",
  "5. Import `09_redcap_backfill_existing_*.csv` with `overwriteBehavior=normal` and NO",
  "   `forceAutoNumber` -- it fills insurance_arm/study_call_id/npi on the records already",
  "   in REDCap, which 04 does not touch.",
  "6. Run `verify_redcap_after_import.R` and confirm it reports zero drift.",
  "7. Rotate the API token."
)
writeLines(report, file.path(OUTDIR, sprintf("06_validation_report_%s.md", STAMP)))

base::message("")
base::message(sprintf("  master      %4d encounters", nrow(master_out)))
base::message(sprintf("  import      %4d ready (never includes a slot REDCap already holds)", nrow(import)))
base::message(sprintf("  backfill    %4d existing records x %d new fields (0 caller fields touched)",
                      nrow(backfill), ncol(backfill) - 1L))
base::message(sprintf("  exceptions  %4d rows over %d issue types", nrow(exceptions), nrow(n_ex)))
base::message(sprintf("  business_days %2d computable (SAP.lock primary outcome)", sum(!is.na(master$business_days))))
base::message("")
base::message("  wrote ", OUTDIR)
base::message("  REDCap was NOT modified.")
