#!/usr/bin/env Rscript
# =============================================================================
# build_migration_package.R -- assemble the final package: one manifest, one instruction
# sheet, absolute paths, and a checksum for every file anyone will upload.
#
#   Rscript build_migration_package.R [--dir=recovery/migration_...]
#
# Run it LAST, after the builder, the adjudication and the independent validation. It writes:
#   11_SHA256_MANIFEST_<stamp>.csv   every artifact, its absolute path, size and sha256
#   12_MIGRATION_INSTRUCTIONS_<stamp>.md  the rehearsal and production sequence
#
# It also prunes superseded copies: each of the analysis scripts is re-runnable and stamps its
# own output, so a directory that has been iterated holds several 08_*/10_* files. Only the
# newest of each prefix belongs in a manifest -- a manifest listing two versions of the
# adjudication table is a manifest nobody can act on.
# =============================================================================

suppressMessages({library(readr); library(dplyr); library(stringr)})

here <- normalizePath(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])))
source(file.path(here, "R", "pe_helpers.R"))

args <- commandArgs(trailingOnly = TRUE)
DIR  <- sub("^--dir=", "", grep("^--dir=", args, value = TRUE))
if (length(DIR) != 1) {
  cands <- sort(list.dirs(file.path(here, "recovery"), recursive = FALSE))
  cands <- cands[grepl("migration_", basename(cands))]
  if (!length(cands)) stop("No recovery/migration_* directory.", call. = FALSE)
  DIR <- utils::tail(cands, 1)
}
DIR   <- normalizePath(DIR)
STAMP <- format(Sys.time(), "%Y-%m-%d_%H%M%S")
base::message("=== migration package ", STAMP, " ===")
base::message("  ", DIR)

# ---------------------------------------------------------------- prune superseded copies

files <- list.files(DIR, pattern = "\\.(csv|md)$", full.names = TRUE)
prefix <- stringr::str_match(basename(files), "^(\\d{2}_[a-z_A-Z]+?)_\\d{4}-\\d{2}-\\d{2}_\\d{6}")[, 2]
keep <- files[is.na(prefix)]
for (p in unique(stats::na.omit(prefix))) {
  grp <- sort(files[!is.na(prefix) & prefix == p])
  keep <- c(keep, utils::tail(grp, 1))
  old <- utils::head(grp, -1)
  if (length(old)) { file.remove(old); base::message(sprintf("  pruned %d superseded %s", length(old), p)) }
}

# ---------------------------------------------------------------- the manifest

ROLES <- c(
  "01_original_data_dictionary"     = "FROZEN original REDCap data dictionary (do not edit)",
  "02_revised_data_dictionary"      = "UPLOAD THIS to Draft Mode: additive dictionary, 18 original fields byte-identical + 13 new",
  "03_master_reconciled_dataset"    = "Canonical 800-encounter research dataset",
  "04_redcap_import"                = "UPLOAD THIS: additions, 524 new encounters (forceAutoNumber=true, overwriteBehavior=normal)",
  "05_reconciliation_exceptions"    = "Every discrepancy, with how it was resolved or who must decide",
  "06_validation_report"            = "What the reconciliation decided",
  "07_post_import_verification"     = "Output of verify_redcap_after_import.R",
  "08_adjudication_table"           = "Open decisions, one row each, with both sides' values",
  "08_adjudication"                 = "The same decisions, to read",
  "08_duplicate_field_compare"      = "The six duplicated slots, field by field",
  "08_arm_misfiled_candidates"      = "Records whose medicaid_status contradicts their slot's arm",
  "09_redcap_updates_repoint"       = "UPLOAD THIS (after PI approval): re-points 4 misfiled records, record_id preserved",
  "09_redcap_backfill_existing"     = "UPLOAD THIS: insurance_arm/study_call_id/npi for records already in REDCap (overwriteBehavior=normal, NO forceAutoNumber)",
  "10_independent_validation"       = "Independent validation report (does not use the migration's functions)",
  "10_independent_measurements"     = "The independent script's own per-encounter dataset",
  "10_independent_discrepancies"    = "Where the independent measurement disagrees with the master"
)

man <- tibble::tibble(absolute_path = sort(keep)) %>%
  dplyr::mutate(
    file   = basename(absolute_path),
    prefix = stringr::str_match(file, "^(\\d{2}_[a-z_A-Z]+?)_\\d{4}-\\d{2}-\\d{2}")[, 2],
    role   = dplyr::coalesce(unname(ROLES[prefix]), "supporting artifact"),
    bytes  = file.size(absolute_path),
    sha256 = vapply(absolute_path, artifact_sha256, character(1))
  ) %>% dplyr::select(file, role, bytes, sha256, absolute_path)

snaps <- list.files(file.path(DIR, "00_snapshots"), full.names = TRUE)
man <- dplyr::bind_rows(man, tibble::tibble(
  file = basename(snaps), role = "FROZEN immutable source snapshot",
  bytes = file.size(snaps), sha256 = vapply(snaps, artifact_sha256, character(1)),
  absolute_path = snaps))

man_path <- file.path(DIR, sprintf("11_SHA256_MANIFEST_%s.csv", STAMP))
readr::write_csv(man, man_path, na = "")
base::message(sprintf("  manifest    %d artifacts", nrow(man)))

ap <- function(pat) {
  f <- man$absolute_path[grepl(pat, man$file)]
  if (!length(f)) "(not generated -- run the matching script)" else f[1]
}

# ---------------------------------------------------------------- instructions

n_import  <- nrow(readr::read_csv(ap("^04_redcap_import"), show_col_types = FALSE))
n_repoint <- if (grepl("^\\(not", ap("^09_redcap_updates_repoint"))) 0L else
  nrow(readr::read_csv(ap("^09_redcap_updates_repoint"), show_col_types = FALSE))

md <- c(
sprintf("# REDCap migration instructions -- %s", STAMP), "",
"**Production project 40415 has not been modified.** Nothing below has been executed.",
"", "## Files", "",
"| role | absolute path |", "|---|---|",
sprintf("| Frozen original dictionary | `%s` |", ap("^01_original_data_dictionary")),
sprintf("| Frozen raw-code REDCap export | `%s` |", ap("^source_redcap_export")),
sprintf("| Frozen source spreadsheet | `%s` |", ap("^source_spreadsheet")),
sprintf("| **Revised dictionary (upload)** | `%s` |", ap("^02_revised_data_dictionary")),
sprintf("| **Import: additions (upload)** | `%s` |", ap("^04_redcap_import")),
sprintf("| **Import: updates / re-point (upload)** | `%s` |", ap("^09_redcap_updates_repoint")),
sprintf("| **Import: backfill existing records (upload)** | `%s` |", ap("^09_redcap_backfill_existing")),
sprintf("| Canonical master dataset | `%s` |", ap("^03_master_reconciled_dataset")),
sprintf("| Adjudication table | `%s` |", ap("^08_adjudication_table")),
sprintf("| Independent validation report | `%s` |", ap("^10_independent_validation")),
sprintf("| SHA-256 manifest | `%s` |", man_path), "",
"## Before you start", "",
"1. **Rotate the API token.** The one used during development was exposed in a chat transcript",
"   and has proven import and delete rights on production.",
"2. Put the new token in `~/.Renviron` as `REDCAP_PE_TOKEN=...`. Never on a command line.",
"3. Confirm the manifest: `shasum -a 256 <file>` must match the `sha256` column.", "",
"## Stage 1 -- rehearsal in a copied project", "",
"The API cannot create a project: `content=project&action=import` returns HTTP 403, *\"You must",
"have been granted a 64-character Super API Token\"*. Use the web interface instead.",
"",
"1. Open project 40415 -> **Other Functionality** -> **Copy Project**.",
"2. Name it `TEST - Private vs Public - Migration Rehearsal 2026-12-02`.",
"3. Tick **Copy records** if your IRB permits it; otherwise copy structure only and import the",
"   frozen export first, which makes the rehearsal start from the same baseline either way.",
"4. Generate an API token for the TEST project. Export it as `REDCAP_PE_TOKEN` for the steps",
"   below, and keep it distinct from the production token so a mistyped command cannot reach 40415.",
"", "## Stage 2 -- apply the dictionary (TEST project)", "",
"1. **Project Setup** -> **Enter Draft Mode**.",
"2. **Data Dictionary** -> upload the revised dictionary above.",
"3. Read REDCap's proposed-changes diff. It must report **13 fields added and 0 modified,**",
"   **0 deleted**. Anything else means the wrong file: stop and re-check the manifest.",
"4. Commit the changes (an admin may have to approve them on a project in production status).",
"", sprintf("## Stage 3 -- import the records (TEST project): %d additions, %d updates", n_import, n_repoint), "",
"**Additions.** API, or Data Import Tool with the equivalent settings:", "",
"```",
"curl -s -X POST https://redcap.ucdenver.edu/api/ \\",
"  --data-urlencode \"token=$REDCAP_PE_TOKEN\" \\",
"  -d content=record -d action=import -d format=csv -d type=flat \\",
"  -d overwriteBehavior=normal -d forceAutoNumber=true \\",
"  -d returnContent=auto_ids -d returnFormat=json \\",
sprintf("  --data-urlencode \"data@%s\"", ap("^04_redcap_import")),
"```", "",
"- `forceAutoNumber=true` is REQUIRED. The file carries placeholder ids from 90001; without",
"  the flag REDCap would write onto real records 90001+, and with a blank id column it rejects",
"  the batch outright (`The record id field (record_id) is missing`, HTTP 400).",
"- `overwriteBehavior=normal` is REQUIRED. With `overwrite`, blank cells ERASE existing values;",
"  this was confirmed live on 2026-12-02 by wiping and restoring a disposable test record.",
"- **Save the returned `auto_ids` mapping.** It is the only link between a placeholder id and",
"  the record id REDCap assigned. If the response is lost to a gateway timeout the import may",
"  still have COMMITTED -- check the record count before retrying, and reconstruct the mapping",
"  from `study_call_id` rather than re-importing.",
"- **Never import the additions file twice.** `forceAutoNumber=true` creates a second copy of",
"  every row; there is no natural key to dedupe on. A re-run of the 525-row file produced 1329",
"  records and 529 doubled slots. `verify_redcap_after_import.R` now fails on any new duplicate.",
"- The batch is atomic: one bad cell rolls the whole thing back, so a failure leaves nothing",
"  half-applied -- but if you split the file, each batch commits independently.", "",
"**Updates (needs PI approval first).** Re-points 4 records whose data sits on the wrong",
"physician: no `forceAutoNumber`, because the existing record ids must be preserved.", "",
"```",
"curl -s -X POST https://redcap.ucdenver.edu/api/ \\",
"  --data-urlencode \"token=$REDCAP_PE_TOKEN\" \\",
"  -d content=record -d action=import -d format=csv -d type=flat \\",
"  -d overwriteBehavior=normal -d returnContent=count -d returnFormat=json \\",
sprintf("  --data-urlencode \"data@%s\"", ap("^09_redcap_updates_repoint")),
"```", "",
"**Backfill of the records already in REDCap.** Fills `insurance_arm`, `study_call_id` and",
"`npi` on the hand-entered records, which the additions file never touches -- without it the",
"insurance arm is populated for the imported encounters only, and a half-populated field reads",
"as authoritative. Same shape as the re-point: real record ids, so NO `forceAutoNumber`. It",
"writes only those three fields plus provenance, so re-running it is harmless.", "",
"```",
"curl -s -X POST https://redcap.ucdenver.edu/api/ \\",
"  --data-urlencode \"token=$REDCAP_PE_TOKEN\" \\",
"  -d content=record -d action=import -d format=csv -d type=flat \\",
"  -d overwriteBehavior=normal -d returnContent=count -d returnFormat=json \\",
sprintf("  --data-urlencode \"data@%s\"", ap("^09_redcap_backfill_existing")),
"```", "",
"## Stage 4 -- verify the TEST project independently", "",
"```",
sprintf("cd %s", here),
"Rscript verify_redcap_after_import.R            # against the live TEST export",
"Rscript validate_independently.R               # re-measures from the raw sources",
"```", "",
"`verify_redcap_after_import.R` exits non-zero on drift and detects:",
"",
"| it detects | how |",
"|---|---|",
"| Missing encounters | master claims a value, no record holds the slot |",
"| Unexpected encounters | a record on a slot outside 1..800 |",
"| Duplicate identities | any slot held by more than one record |",
"| Incorrect field values | field-by-field compare on contacted1/exclusions/medicaid_status/appdate/notes |",
"| Lost original information | asymmetric compare: REDCap missing a value the master holds is a failure |",
"| Incorrect ownership | ownership and pair_id re-derived from the crosswalk, not copied |",
"| Incorrect wait times | `business_days` re-derived through mysterycall_count_business_days() |",
"| Silently ignored import columns | a column in the import file absent from the export |",
"",
"Acceptance for the rehearsal: **0 drift, 0 unknown slots, 0 new duplicates**, and the",
sprintf("independent validator reporting no CRITICAL finding and %d computable BUSINESS-day wait times.", 578L),
"", "## Stage 5 -- production", "",
"Only after Stage 4 passes and the PI has signed off the adjudication table.",
"",
"1. Export and archive production: records (raw codes) + dictionary. Keep the sha256.",
"2. Repeat Stages 2 and 3 against project 40415.",
"3. Re-run Stage 4 against production.",
"4. Archive the manifest, the returned `auto_ids` mapping, and the verification output.",
"",
"**Do not** delete production records, re-create the project, or import the 5 encounters the",
"adjudication table marks as blocking until those decisions are made.", ""
)
inst <- file.path(DIR, sprintf("12_MIGRATION_INSTRUCTIONS_%s.md", STAMP))
writeLines(md, inst)

base::message("  wrote ", basename(man_path))
base::message("  wrote ", basename(inst))
base::message(sprintf("  package root: %s", DIR))
