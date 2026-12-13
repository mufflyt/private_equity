#!/usr/bin/env Rscript
# Build pe_obgyn_fielded_call_outcomes.csv from the raw REDCap export.
#
# Named distinctly from pe_obgyn_study_database.csv on purpose. That filename is already the
# established, widely-referenced output of the MATCHING pipeline (build_matched_control_group_
# psm.R) -- the pre-calling matched-candidate database with Gender/Years_in_Practice/
# Open_Payments_Years/Matcher_Latitude/Matcher_Longitude, read by 20+ files across this repo
# including inst/frozen/PROVENANCE.md and test-table1-balance.R. An earlier version of this
# script used that same name for this file (the post-calling REDCap-outcomes database) --
# a real naming collision, not a hypothetical one: had both scripts been run in the same
# checkout, whichever ran second would have silently overwritten the other's output, and if
# that happened after real calling finished it would have destroyed real, unrecoverable
# fielded outcomes data. Caught and fixed before either file existed for real.
#
# This is the merge script primary_analysis.Rmd already names as a dependency it does not
# improvise. It does not exist until calling finishes -- there is no raw REDCap export in this
# repo yet, so this script fails closed the same way primary_analysis.Rmd does.
#
# Derivation is delegated to mysterycall::mysterycall_prepare_calls() wherever possible rather
# than reimplemented: it resolves calldate1/contacted1/contacted2/appdate/exclusions into
# `appt_offered` (obtainment) and `business_days_until_appointment` (via
# mysterycall_count_business_days()) using the exact REDCap field names and exclusion codes
# this study's own data dictionary defines (logistic_include_codes = c(0,7,9,10) is
# mysterycall's own default and matches this study's codes exactly -- not re-decided here).
#
# What this script still has to do itself, because mysterycall_prepare_calls() has no reason to
# know about it: resolve the blinded record_id back to an NPI via the slot crosswalk, merge in
# the fielded sheet's covariates, and decode two REDCap fields prepare_calls() does not touch
# (transfers, holdtime).

suppressMessages({library(readr); library(dplyr); library(tidyr)})

root <- normalizePath(".", mustWork = TRUE)
source(file.path(root, "R", "pe_helpers.R"))
source(file.path(root, "R", "analysis_gates.R"))
source(file.path(root, "R", "import_checks.R"))

# Production defaults. Each path can be overridden by an environment variable so the SYNTHETIC
# rehearsal (rehearsal/run_rehearsal.R) can run this exact script on a synthetic export in a temp
# copy; production never sets them.
env_path <- function(var, default) { v <- Sys.getenv(var, ""); if (nzchar(v)) v else default }
RAW_EXPORT_PATH <- env_path("PE_REDCAP_EXPORT", file.path(root, "redcap", "redcap_raw_export_800.csv"))
CROSSWALK_PATH  <- env_path("PE_CROSSWALK",     file.path(root, "redcap", "redcap_slot_crosswalk_400.csv"))
SHEET_PATH      <- env_path("PE_ROSTER",        file.path(root, "pe_obgyn_final_calling_sheet_200_dedup.csv"))
ORG_PATH        <- env_path("PE_ORG_SIZE",      file.path(root, "data", "covariates", "control_org_classification.csv"))
RUCA_PATH       <- env_path("PE_RUCA",          file.path(root, "data", "covariates", "ruca_tract.csv"))
SCHEDULE_PATH   <- env_path("PE_CALL_SCHEDULE",   file.path(root, "redcap", "redcap_call_schedule_800.csv"))
RETIRED_PATH    <- env_path("PE_RETIRED_RECORDS", file.path(root, "config", "redcap_retired_records.csv"))
ADJUDICATED_PATH <- env_path("PE_ADJUDICATED_EXCLUSIONS", file.path(root, "config", "redcap_adjudicated_exclusions.csv"))
OUT_PATH        <- env_path("PE_IMPORT_OUT",    file.path(root, "pe_obgyn_fielded_call_outcomes.csv"))
REPORT_PATH     <- sub("\\.csv$", "_import_report.md", OUT_PATH)

if (!file.exists(RAW_EXPORT_PATH)) {
  stop(
    "\n\n  Cannot build ", basename(OUT_PATH), ": ", RAW_EXPORT_PATH, " does not exist yet.\n",
    "  This is the full REDCap 'Export Data' download of the calling instrument once calling\n",
    "  finishes -- one row per record_id, 1-800. It needs at least: record_id, contacted1,\n",
    "  calldate1, contacted2, calldate2, appdate, exclusions, transfers, holdtime, initials.\n",
    "  Place it at this path (or edit RAW_EXPORT_PATH above) and re-run.\n",
    call. = FALSE
  )
}
for (p in c(CROSSWALK_PATH, SHEET_PATH, ORG_PATH, RUCA_PATH)) {
  if (!file.exists(p)) stop("Required input not found: ", p, call. = FALSE)
}

raw       <- read_csv(RAW_EXPORT_PATH, show_col_types = FALSE, col_types = cols(.default = "c"))
crosswalk <- read_csv(CROSSWALK_PATH,  show_col_types = FALSE, col_types = cols(.default = "c"))
sheet     <- read_csv(SHEET_PATH,      show_col_types = FALSE, col_types = cols(NPI = "c", SVI_tract_fips = "c"))
org       <- read_csv(ORG_PATH,        show_col_types = FALSE, col_types = cols(npi = "c"))
ruca      <- read_csv(RUCA_PATH,       show_col_types = FALSE, col_types = cols(tract_geoid = "c"))

cat(sprintf("Raw REDCap export: %d rows. Crosswalk: %d NPIs. Fielded sheet: %d clinicians.\n",
            nrow(raw), nrow(crosswalk), nrow(sheet)))

# ---------------------------------------------------------------------------- the slot is the key
#
# REDCap's record_id is an autonumber and says nothing about the clinician. The call slot (1-800,
# which the crosswalk resolves to clinician and payer) is the code of the `physician_name`
# dropdown. Found 2026-12-12 on the first real export: 804 records, record_id equal to the slot
# on 4 of them. Joined on record_id, every outcome lands on another clinician
# (docs/APPENDIX_REDCAP_MIGRATION.md says the same). From here on `record_id` IS the slot and
# the autonumber is kept as `redcap_record_id`.
blank <- function(x) is.na(x) | !nzchar(trimws(x))
if (!"physician_name" %in% names(raw) || any(blank(raw$physician_name)))
  gate_fail("redcap merge", "The export has no slot (`physician_name`) on ",
            if ("physician_name" %in% names(raw)) sum(blank(raw$physician_name)) else nrow(raw),
            " record(s). The slot, not record_id, identifies the clinician and payer.")
raw <- raw %>% mutate(redcap_record_id = as.character(record_id), record_id = trimws(physician_name))

# A record is set aside only by an explicit, signed entry in the retired-records ledger; the
# import never chooses between two records for one slot.
retired <- if (file.exists(RETIRED_PATH))
  read_csv(RETIRED_PATH, show_col_types = FALSE, col_types = cols(.default = "c")) else
  data.frame(redcap_record_id = character(0), slot = character(0), reason = character(0),
             decided_by = character(0), decided_on = character(0))
if (nrow(retired)) {
  hit <- match(retired$redcap_record_id, raw$redcap_record_id)
  if (anyNA(hit) || any(raw$record_id[hit] != retired$slot) || any(blank(retired$reason)) ||
      any(blank(retired$decided_by)) || any(blank(retired$decided_on)))
    gate_fail("redcap merge", "config/redcap_retired_records.csv names a record that is not in the ",
              "export on that slot, or an entry lacks a reason, a name or a date.")
  cat(sprintf("Records set aside by the retired-records ledger: %d\n", nrow(retired)))
  print(as.data.frame(retired), row.names = FALSE)
  raw <- raw[!raw$redcap_record_id %in% retired$redcap_record_id, ]
}
dup_slots <- unique(raw$record_id[duplicated(raw$record_id)])
if (length(dup_slots))
  gate_fail("redcap merge", length(dup_slots), " slot(s) are held by more than one record: ",
            paste(vapply(dup_slots, function(s) sprintf("slot %s (records %s)", s,
              paste(raw$redcap_record_id[raw$record_id == s], collapse = ", ")), ""), collapse = "; "),
            "\n\n  One encounter would be counted twice. Retire one copy in REDCap, or list the record",
            "\n  to set aside in config/redcap_retired_records.csv with the investigator's reason.",
            "\n  The import does not choose.")

# Calls the investigator ruled out because the record cannot determine the outcome (no exclusion
# code, or fields that contradict one another, and no caller to ask). The REDCap code is kept in
# exclusions_redcap; the call takes ADJUDICATED_CODE, which is outside the include set, so every
# downstream step treats it as an excluded call and reports it. Signed entries only.
ADJUDICATED_CODE <- "99"
raw$exclusions_redcap <- raw$exclusions
adjudicated <- if (file.exists(ADJUDICATED_PATH))
  read_csv(ADJUDICATED_PATH, show_col_types = FALSE, col_types = cols(.default = "c")) else
  data.frame(slot = character(0), reason = character(0), decided_by = character(0), decided_on = character(0))
if (nrow(adjudicated)) {
  if (!all(adjudicated$slot %in% raw$record_id) || anyDuplicated(adjudicated$slot) ||
      any(blank(adjudicated$reason)) || any(blank(adjudicated$decided_by)) || any(blank(adjudicated$decided_on)))
    gate_fail("redcap merge", "The adjudicated-exclusions ledger names a slot that is not in the export, ",
              "names one twice, or an entry lacks a reason, a name or a date.")
  stopifnot(!as.integer(ADJUDICATED_CODE) %in% call_include_codes())
  raw$exclusions[raw$record_id %in% adjudicated$slot] <- ADJUDICATED_CODE
  cat(sprintf("Calls excluded by the adjudicated-exclusions ledger (code %s): %d\n", ADJUDICATED_CODE, nrow(adjudicated)))
  print(as.data.frame(table(reason = adjudicated$reason)), row.names = FALSE)
}

# Records loaded from the callers' spreadsheet have no call TIME, so `calldate1` is blank and
# the call date is in `source_call_date` (docs/APPENDIX_REDCAP_MIGRATION.md). The wait is
# counted in business days from the call DATE, so either source serves; which one is recorded.
if ("source_call_date" %in% names(raw))
  raw <- raw %>% mutate(
    call_date_source = ifelse(!blank(calldate1), "calldate1",
                              ifelse(!blank(source_call_date), "source_call_date", NA_character_)),
    calldate1 = ifelse(blank(calldate1), source_call_date, calldate1))

# ---------------------------------------------------------------------------- record_id -> NPI
#
# redcap_slot_crosswalk_400.csv is wide: one row per NPI, with medicaid_record_id and
# bcbs_record_id as separate columns (the blinded-slot design in R/pe_helpers.R's
# assign_blinded_slots() assigns two non-adjacent slots per clinician, not two adjacent rows).
# Reshape to long so it joins onto one-row-per-record_id raw export data.
stopifnot("crosswalk must have medicaid_record_id, bcbs_record_id, NPI, pair_id, ownership" =
         all(c("medicaid_record_id", "bcbs_record_id", "NPI", "pair_id", "ownership") %in%
             names(crosswalk)))

crosswalk_long <- bind_rows(
  crosswalk %>% transmute(record_id = medicaid_record_id, NPI, pair_id, ownership, payer = "Medicaid"),
  crosswalk %>% transmute(record_id = bcbs_record_id,     NPI, pair_id, ownership, payer = "BCBS")
)
stopifnot("crosswalk_long must have exactly 2 rows (Medicaid, BCBS) per NPI" =
         all(table(crosswalk_long$NPI) == 2L))

raw_ids <- as.character(raw$record_id)
xwalk_ids <- as.character(crosswalk_long$record_id)
unmatched <- setdiff(raw_ids, xwalk_ids)
if (length(unmatched)) {
  gate_fail("redcap merge",
           sprintf("%d raw record_id(s) not found in the crosswalk: %s",
                   length(unmatched), paste(head(unmatched, 10), collapse = ", ")),
           "\n\n  Every record_id in a real REDCap export for this instrument must be one of\n",
           "  the 800 slots assign_blinded_slots() assigned. An unmatched id means either the\n",
           "  wrong crosswalk file or a REDCap project mismatch -- do not proceed past this.")
}

# The raw REDCap export carries its own ownership/pair_id fields (real REDCap fields, per the
# data dictionary -- hidden from the caller's view, not absent from the database). These collide
# by name with the crosswalk's own ownership/pair_id columns, which are authoritative (the
# crosswalk is "the only record of which id is which clinician" -- see
# docs/APPENDIX_RECORD_BLINDING.md). Rename the raw export's copies rather than let a join
# silently suffix or shadow one of them, and use both as an extra three-way cross-check below.
raw <- raw %>% rename(redcap_ownership_field = ownership, redcap_pair_id_field = pair_id)

merged <- raw %>%
  mutate(record_id = as.character(record_id)) %>%
  checked_left_join(crosswalk_long %>% mutate(record_id = as.character(record_id)),
                    by = "record_id", label = "raw export x crosswalk (record_id)")

# Three-way cross-check: crosswalk vs the raw export's own (caller-hidden) fields vs the
# fielded sheet's PE_or_Not/Matched Pair ID, all for the same NPI. All three are supposed to
# describe the same clinician; a disagreement means something upstream is stale and must be
# found, not adjudicated by silently preferring one file over another.
check <- merged %>%
  distinct(NPI, ownership, pair_id, redcap_ownership_field, redcap_pair_id_field) %>%
  inner_join(sheet %>% distinct(NPI = as.character(NPI), PE_or_Not, `Matched Pair ID`),
            by = "NPI")
xwalk_pe_label  <- ifelse(check$ownership == "PE", "PE", "Non-PE")
raw_pe_label    <- ifelse(is.na(check$redcap_ownership_field), NA_character_,
                          c("1" = "PE", "2" = "Non-PE")[as.character(check$redcap_ownership_field)])
disagree <- check[
  xwalk_pe_label != check$PE_or_Not |
  check$pair_id  != check$`Matched Pair ID` |
  (!is.na(raw_pe_label) & raw_pe_label != check$PE_or_Not) |
  (!is.na(check$redcap_pair_id_field) & check$redcap_pair_id_field != check$`Matched Pair ID`),
  , drop = FALSE]
if (nrow(disagree)) {
  gate_fail("redcap merge",
           sprintf("%d NPI(s) disagree on ownership or pair id across the crosswalk, the raw",
                   nrow(disagree)),
           " REDCap export's own fields, and ", basename(SHEET_PATH), ".",
           "\n\n  These three sources are supposed to describe the same 400 clinicians. A",
           " disagreement means one of them is stale -- find out which before trusting any.")
}

# ---------------------------------------------------------------------------- derive outcomes
#
# mysterycall_prepare_calls() does the real work: resolves the second-call-attempt contact
# logic, applies this study's own exclusion-code inclusion rule (its default,
# logistic_include_codes = c(0,7,9,10), already matches this study's data dictionary), and
# computes business_days_until_appointment via mysterycall_count_business_days(). Not
# reimplemented here.
prepared <- mysterycall::mysterycall_prepare_calls(merged)

cat("\n--- Waterfall ---\n"); print(prepared$waterfall)
cat("\n--- Exclusion summary ---\n"); print(prepared$exclusion_summary)

obtained_by_id <- prepared$logistic_data %>%
  transmute(record_id = as.character(record_id), obtained = appt_offered)
waittime_by_id <- prepared$waittime_data %>%
  transmute(record_id = as.character(record_id), business_days_until_appointment,
           calendar_days)

# ---------------------------------------------------------------------------- transfers, hold time
#
# transfers is decoded by mysterycall::mysterycall_decode_redcap_transfers() (tested in
# tests/testthat/test-decode-redcap-transfers.R) -- not reimplemented here.
#
# holdtime/calltime are validated as integer *seconds* in the data dictionary (min 0, max
# 1000). SAP.lock's >5-minute-hold exclusion (code 2) is stated in minutes, so hold_time is
# converted to minutes here for a consistent unit across the study database.
tr <- mysterycall::mysterycall_decode_redcap_transfers(merged$transfers)

# ---------------------------------------------------------------------------- assemble
#
# Every raw row is kept (the source population), with obtained / business_days_until_appointment
# NA where mysterycall_prepare_calls() excluded the record from that dataset -- not dropped, so
# the source/eligible/analytic distinction stays auditable rather than collapsing to only the
# analytic rows.
study_db <- merged %>%
  transmute(record_id, redcap_record_id, NPI, pair_id, ownership, payer,
           synthetic        = if ("synthetic" %in% names(merged)) synthetic else NULL,
           call_date_source = if ("call_date_source" %in% names(merged)) call_date_source else NULL,
           call_date       = calldate1,
           appointment_date = appdate,
           hold_time        = suppressWarnings(as.numeric(holdtime)) / 60,
           calltime_seconds = suppressWarnings(as.numeric(calltime)),
           exclusions       = suppressWarnings(as.integer(exclusions)),
           exclusions_redcap = suppressWarnings(as.integer(exclusions_redcap))) %>%
  mutate(transfers = tr$transfers, transfers_censored = tr$transfers_censored) %>%
  checked_left_join(obtained_by_id, by = "record_id", label = "obtainment (record_id)") %>%
  checked_left_join(waittime_by_id, by = "record_id", label = "wait time (record_id)") %>%
  checked_left_join(sheet %>% mutate(NPI = as.character(NPI)) %>%
            select(NPI, `Matched Pair ID`, PE_or_Not, State, phone_id, same_phone_within_pair,
                   SVI_geocode_via, Eligible, Taxonomy_Is_OBGYN, Platform_Excluded,
                   CDC_SVI_real, SVI_tract_fips, Platform, clinicians_per_phone),
            by = "NPI", label = "roster covariates (NPI)", require_all = TRUE) %>%
  # Organisation size (sensitivity_8). Controls only by construction; a PE NPI has no row.
  checked_left_join(org %>% transmute(NPI = npi, org_size_resolved),
                    by = "NPI", label = "org_size_resolved (NPI)") %>%
  # RUCA (sensitivity_9): USDA ERS 2020 tract codes, same 2020 vintage as SVI_tract_fips; the
  # four PI-approved categories go in RUCA, the published code in RUCA_primary.
  checked_left_join(ruca %>% transmute(SVI_tract_fips = tract_geoid, RUCA_primary = ruca_primary,
                                       RUCA = ruca_category),
                    by = "SVI_tract_fips", label = "RUCA (SVI_tract_fips)")

# Every roster clinician must be present with exactly one call per payer; nobody dropped.
roster_npi <- unique(as.character(sheet$NPI))
calls_per_npi <- table(study_db$NPI)
missing_npi <- setdiff(roster_npi, names(calls_per_npi))
bad_count <- names(calls_per_npi)[calls_per_npi != 2L]
if (length(missing_npi) || length(bad_count) || nrow(study_db) != 2L * length(roster_npi))
  gate_fail("redcap merge", length(missing_npi), " roster NPI(s) absent from the output (",
            paste(head(missing_npi, 5), collapse = ", "), "); ", length(bad_count),
            " NPI(s) without exactly 2 calls (", paste(head(bad_count, 5), collapse = ", "),
            "); ", nrow(study_db), " rows for ", length(roster_npi), " roster clinicians.")

# ---------------------------------------------------------------------------- QC gates
#
# Real, already-tested guards -- not written for the first time here. exclusion_col must hold
# a label whose success value equals contact_value, not the raw integer code (0-10), so build
# the binary label the guard expects rather than pass the integer column directly.
study_db <- study_db %>%
  mutate(reason_for_exclusions = ifelse(exclusions == 0L, "Able to contact", "Not able to contact"))

guard <- mysterycall::mysterycall_guard_contaminated_wait(
  study_db, wait_col = "business_days_until_appointment",
  appointment_col = "appointment_date", exclusion_col = "reason_for_exclusions",
  contact_value = "Able to contact", action = "error"
)

gate_business_days_correct(study_db %>% filter(!is.na(business_days_until_appointment)))

n_source   <- nrow(study_db)
n_eligible <- sum(!is.na(study_db$obtained))
n_analytic <- sum(!is.na(study_db$business_days_until_appointment))
stopifnot("source >= eligible >= analytic must hold" = n_source >= n_eligible &&
         n_eligible >= n_analytic)
cat(sprintf("\nPopulations: %d source rows | %d eligible (logistic) | %d analytic (wait-time)\n",
           n_source, n_eligible, n_analytic))

# ---------------------------------------------------------------------------- protocol deviations
#
# PI ruling, 2026-12-13: calls with these deviations are RETAINED. None was a prespecified
# exclusion in SAP.lock. Each is flagged per call here and quantified in the deviation ledger;
# nothing is dropped. Clock times are as stored (the local time zone is not resolved).
schedule <- read_csv(SCHEDULE_PATH, show_col_types = FALSE, col_types = cols(.default = "c"))
assigned_first <- setNames(ifelse(grepl("medicaid", tolower(schedule$first_arm)), "Medicaid", "BCBS"),
                           crosswalk_long$NPI[match(schedule$first_record_id, crosswalk_long$record_id)])
raw_time <- merged$calldate1[match(study_db$record_id, merged$record_id)]
has_time <- !is.na(raw_time) & grepl("[0-9]{1,2}:[0-9]{2}", raw_time)
hour <- suppressWarnings(as.integer(sub(".*[ T]([0-9]{1,2}):[0-9]{2}.*", "\\1", raw_time)))
initials <- if ("initials" %in% names(merged)) merged$initials[match(study_db$record_id, merged$record_id)] else NA
study_db <- study_db %>%
  mutate(call_day = as.Date(substr(call_date, 1, 10))) %>%
  group_by(NPI) %>%
  mutate(interval_days = if (n() == 2 && !anyNA(call_day)) as.integer(abs(diff(call_day))) else NA_integer_,
         order_actual_first = if (n() == 2 && !anyNA(call_day) && call_day[1] != call_day[2])
           payer[which.min(call_day)] else NA_character_) %>%
  ungroup() %>%
  mutate(order_assigned_first = unname(assigned_first[NPI]),
         dev_order_reversed   = !is.na(order_actual_first) & order_actual_first != order_assigned_first,
         dev_same_day         = interval_days %in% 0L,
         dev_under_48h        = !is.na(interval_days) & interval_days < 2L,
         dev_call_time_missing = !has_time,
         dev_outside_window   = has_time & (hour < 8L | hour >= 17L | hour == 12L),
         dev_caller_missing   = is.na(initials) | !nzchar(trimws(initials)),
         called_second        = !is.na(order_actual_first) & payer != order_actual_first) %>%
  select(-call_day)
dev_cols <- grep("^dev_", names(study_db), value = TRUE)
dev_ledger <- do.call(rbind, lapply(dev_cols, function(v) data.frame(
  deviation = v, calls = sum(study_db[[v]]), clinicians = n_distinct(study_db$NPI[study_db[[v]]]),
  calls_pe = sum(study_db[[v]] & study_db$PE_or_Not == "PE"),
  calls_non_pe = sum(study_db[[v]] & study_db$PE_or_Not != "PE"),
  calls_medicaid = sum(study_db[[v]] & study_db$payer == "Medicaid"),
  calls_commercial = sum(study_db[[v]] & study_db$payer != "Medicaid"), disposition = "retained (PI ruling 2026-12-13)")))
write_csv(dev_ledger, sub("\\.csv$", "_deviation_ledger.csv", OUT_PATH))
cat("\n--- Protocol deviations (all retained) ---\n"); print(as.data.frame(dev_ledger), row.names = FALSE)

write_csv(study_db, OUT_PATH)
write_import_report(REPORT_PATH, study_db, JOIN_LOG,
                    include_codes = call_include_codes(),
                    denominators = c(source = n_source, eligible = n_eligible, analytic = n_analytic,
                                     analytic_pairs = sum(tapply(study_db$Eligible %in% TRUE,
                                                                 study_db$`Matched Pair ID`, all))))
record_output_provenance(
  basename(OUT_PATH),
  c(basename(RAW_EXPORT_PATH), basename(CROSSWALK_PATH), basename(SHEET_PATH)),
  "build_study_database_from_redcap.R", "derived",
  path = file.path(root, "manuscript", "PROVENANCE.csv")
)
cat(sprintf("\nWrote %s (%d rows, %d columns).\n", OUT_PATH, nrow(study_db), ncol(study_db)))
