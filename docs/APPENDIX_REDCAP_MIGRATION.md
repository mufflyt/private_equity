# Appendix: the spreadsheet → REDCap migration

How the callers' spreadsheet was reconciled into REDCap project 40415, what was found wrong on
the way, and what the REDCap API actually does when you push bad data at it.

Written 2026-12-02. **The migration has since been performed.** Production project 40415 now
holds 804 records over all 800 planned encounters. What follows describes how it was built and
what went wrong on the way; see [Result](#result) at the end for the final state.

## The gap

Calls were recorded in two places that never agreed on a format. The caller's workbook holds one
row per encounter with four free-text columns — `Date Called`, `Outcome`, `Notes`,
`Insurance Script`. REDCap stores the same encounter across six coded fields — `contacted1`,
`calldate1`, `exclusions`, `medicaid_status`, `appdate`, `notes`.

Nothing wrote the translation between them down. Every attempt to upload therefore had to
re-invent it, and a re-invented mapping is how a primary outcome disappears: the sheet keeps the
**appointment date in its Notes column**, so the obvious `Notes → notes` mapping leaves `appdate`
empty and destroys wait time for every row it touches.

A second gap sat underneath it. The sheet's `REDCap ID` column is the `physician_name` dropdown
code (1–800), **not** the REDCap `record_id`, which is autonumbered and unrelated. Joining on
`record_id` attaches every outcome to the wrong physician. The two columns look
interchangeable and are not.

## The mapping was derived, not designed

`R/redcap_reconcile.R` holds the translation. It was not invented. For the 272 encounters that
had already been keyed into REDCap by hand, both the sheet entry and the REDCap codes chosen for
it are known, so the mapping is **observable**:

| sheet `Outcome` | → | REDCap |
|---|---|---|
| Appointment made | | `contacted1=1`, `exclusions=0`, `appdate` from Notes |
| Refused | | `contacted1=1`, `exclusions=0`, `medicaid_status=2` |
| Excluded | | `contacted1=1`, `exclusions` from the Notes prose |
| No answer / Wrong number | | `contacted1=0` |

Two findings here change the science rather than the plumbing:

- **"Refused" is not an exclusion.** All 71 were coded `exclusions=0, contacted1=1`. The call
  succeeded; the answer was no. Coding them as excluded deletes the Medicaid-refusal outcome.
- **`exclusions` has no code 4.** The list runs 0,1,2,3,5,6,7,8,9,10. A mapping that assumes
  contiguity emits 4 and REDCap rejects the entire batch.

`tests/testthat/test-master-reconciliation.R` re-derives the mapping from whatever export is on
disk and fails if the rules stop reproducing the hand coding. That turns a set of regexes into a
checkable claim.

## Three corruptions found

### 1. Excel serials, 456 appointment dates

The Notes column mixes prose and dates, so `readxl` types the whole column `character` — and
every date cell arrives as its **serial number** (`"46336"`), not a date. Parsing the column as
prose finds no date at all. The first build of this pipeline silently lost **456 appointment
dates**, which is the entire primary outcome for those encounters.

Serial decoding is corroborated rather than asserted: where REDCap independently holds an
`appdate`, the decoded serial matches it in 112 of 117 cases.

### 2. A one-year typo across 43 encounters

Slots 344–386 all read `2025-09-23` on the sheet. REDCap settles it — 18 of the 19 encounters in
that block that were keyed in by hand hold `2026-09-23`, and the project was not created until
2026-07-05, so a 2025 call could not have happened. Sixteen of the not-yet-entered encounters in
that block would have imported a wait time inflated by **exactly 365 days**.

`test-redcap-instrument.R` has asserted since August that `calldate1` has no maximum date *"so a
mistyped year is accepted"*. The gate was right and nothing acted on it. See
[Known limits](#known-limits) for why the fix was not to add the bound.

### 3. `readr::write_csv` writes the string `"NA"`

The default is `na = "NA"`, so a blank cell becomes the literal text `NA`. REDCap stores that as
the text "NA" in a free-text field (silent) and rejects it in a coded one (loud). The first
import file carried it in 451 `notes` cells and 71 `appdate` cells. Every write in the pipeline
now passes `na = ""`, and a test reads the emitted file back to confirm it.

### A fourth, from the export format

A CSV exported from Excel renders each cell by its **display format**. 111 `Date Called` cells
are formatted `D-Mmm`, so the CSV says `30-Nov` and the year is gone permanently. Always take
the workbook (**File → Create a Copy → Download a Copy**), never **Export → Download as CSV**.
`build_master_reconciled_dataset.R` warns when handed a `.csv`.

## Four encounters recovered

Slots 436, 575, 758 and 777 were reported as "done on the sheet but absent from REDCap". They
are not absent. Each sits under the **Medicaid slot code of the same physician, 400 lower**,
because the caller picked the wrong entry from an 800-item dropdown where both arms of a
physician read almost identically.

The evidence is not circumstantial:

1. the record's `medicaid_status` is 3 — literally *"NA as this was a Blue Cross/Blue Shield
   call"* — while the slot it sits on is in the Medicaid range (1–400);
2. the partner slot (slot + 400) holds no record at all;
3. the partner's sheet row says an appointment was made; and
4. the record's `appdate` equals the partner row's appointment date **exactly, in all four cases**.

The fix is an update that preserves `record_id`, never a delete and re-create, so the production
audit trail survives.

## What the REDCap API actually does

Probed live against project 40415 on 2026-12-02 using a disposable record that was created,
verified field by field, and deleted. The project was returned to its exact prior state.

| probe | result |
|---|---|
| All 17 data fields written and read back | **byte-exact**, every field type |
| `physician_name=9999` (not a choice) | rejected, prior value kept |
| `transfers=99`, `contacted1=2`, `medicaid_status=0`, `centralnumber=7` | rejected, prior value kept |
| `calltime=abc`, `holdtime=12.5` | rejected — integer validation is enforced |
| `initials=X7` | rejected — `alpha_only` is enforced |
| `calldate1=13/45/2026`, `appdate=not-a-date` | rejected |
| **Batch atomicity** — 3 rows, middle one invalid | **all-or-nothing**; zero records created |
| Blank cells, `overwriteBehavior=normal` | **ignored**; existing values preserved |
| Blank cells, `overwriteBehavior=overwrite` | **ERASED** `calltime` and `notes` |
| `record_id` blank with `forceAutoNumber=true` | HTTP 400, *"The record id field (record_id) is missing"* |
| `content=project&action=import` (create a project) | HTTP 403 — needs a 64-char Super API Token |

Three consequences that govern the upload:

- **Always `overwriteBehavior=normal`.** `overwrite` is the one switch that destroys data, and
  the spreadsheet cannot supply `transfers`, `calltime`, `holdtime`, `contacted2` or
  `centralnumber` — so with `overwrite` those blanks would wipe hand-entered values.
- **Additions need `forceAutoNumber=true` AND a non-empty placeholder `record_id`.** The import
  file uses 90001+. Without the flag REDCap writes onto real records 90001+; with a blank id it
  rejects the batch outright. The returned `auto_ids` mapping is the only link between
  placeholder and assigned id — capture it.
- **A batch is atomic, but only per call.** One bad cell rolls the whole file back; split the
  file and each part commits independently.

Record ids **are** reused: auto-numbering is `max(record_id)+1`, so deleting the highest record
frees its id for the next import.

## Independence of the verification

`validate_independently.R` deliberately does **not** source `R/redcap_reconcile.R` and reuses
none of the migration's transformation functions.

The builder, the post-import verifier and the reconciliation tests all share one copy of the
mapping. That is correct for maintenance and wrong for assurance: a mistake inside that copy is
invisible to all three. The independent script re-reads the raw workbook, the frozen export, the
ownership file and the slot crosswalk, re-implements its own date parsing, and compares.

It earned its place immediately by catching an overstatement in the migration's own report. A
matched pair holds **four** encounters (2 clinicians × 2 arms), so "2+ wait times in the pair" is
satisfied by both arms of a single clinician and is not a matched comparison at all. The loose
count said 176 analysable pairs. The strict count — both clinicians contributing — is **137**.

## The scripts

| script | role |
|---|---|
| `build_master_reconciled_dataset.R` | snapshots the sources, reconciles, emits the package |
| `adjudicate_exceptions.R` | open decisions, duplicate field-by-field compare, misfiling detection |
| `validate_independently.R` | re-measures from raw sources without the migration's functions |
| `verify_redcap_after_import.R` | post-import gate; exits non-zero on drift |
| `build_migration_package.R` | SHA-256 manifest and migration instructions |
| `R/redcap_reconcile.R` | the mapping, as pure functions, shared by the first four |

```sh
Rscript build_master_reconciled_dataset.R --sheet='…/Research- Final Call list.xlsx'
Rscript adjudicate_exceptions.R
Rscript validate_independently.R --sheet='…/Research- Final Call list.xlsx'
Rscript build_migration_package.R
Rscript verify_redcap_after_import.R      # before and after the upload
```

Outputs land in `recovery/migration_<stamp>/`, which is **gitignored in full**. The blanket
`*.csv` rule did not cover the `.md` reports, which name individual physicians and pair
ownership to record ids — the study's blinding. The whole directory is excluded rather than a
`*.md` rule, because the next artifact added there will be some other extension.

## Known limits

- **The instrument still has no date bounds.** Adding `Text Validation Min`/`Max` to `calldate1`,
  `calldate2` and `appdate` would stop the next year typo at entry rather than in a downstream
  repair. Doing so **modifies existing fields**, which the revised dictionary deliberately does
  not do — it is additive only, and the tests enforce that. It needs an explicit decision and is
  left out of this migration.
- **`business_days` is computed locally, not as a REDCap calc field.** `calldate1` is `datetime_mdy`
  and the sheet has no call *time*; emitting `00:00` would fabricate the anchor the primary
  outcome is measured from. So `calldate1` stays blank for sheet-sourced rows, the date lives in
  `source_call_date`, and a calc field cannot express that fallback. It is **business** days,
  via `mysterycall_count_business_days()` — `SAP.lock` prespecifies `business_days`, and QA on
  2026-12-02 caught this field holding calendar days instead: the two agreed on only 48 of 578
  encounters and calendar days overstated the outcome by 13.3 days on average (median 35 vs 24).
  `gate_business_days_correct()` now runs inside the builder and fails the build on a
  hand-rolled subtraction.
- **Seven slots hold two records each** (7, 36, 175, 300, 358, 708, 740). They do not block the
  import but double-count an encounter until a copy is retired. Duplicates were still being
  created during this work — the 279th record created the seventh.
- **The exposure is not imported.** `ownership` and `pair_id` are deliberately absent from the
  import file. `docs/APPENDIX_RECORD_BLINDING.md` records that this project was unblinded once
  by its own record ids and that marking `ownership` `@HIDDEN` "was ineffective" — `@HIDDEN`
  governs the data-entry form, not exports, and the caller still placing calls holds Full Data
  Set export rights on this instrument. Every hand-entered record leaves `ownership` blank, and
  `build_study_database_from_redcap.R` resolves both fields from the slot crosswalk, so the
  exposure never has to live in the instrument the caller works in.
- **`business_days` is populated only on imported records** (450 of the 578 computable). The
  279 records entered by hand are not updated, because updating them is not needed: the
  analysis recomputes the outcome from `calldate1` and `appdate`. The field is a convenience,
  not the source of truth.
- **A full rehearsal HAS been performed** against a copied project (PID 41910) on
  2026-12-02: dictionary, re-points and 525 additions, ending at 804 records / 800 unique
  encounters, 0 drift. Production 40415 has still never been written to.
- **The source workbook is edited live.** Any package is a snapshot of a moving target; re-pull
  and rebuild immediately before uploading.

## Result

Executed against production 40415 on 2026-12-02, in this order:

| step | how | outcome |
|---|---|---|
| Revised dictionary | **web UI, Draft Mode** — the metadata API refuses while a project is in Production status (`"This method cannot be used while the project is in Production status"`) | 18 → 31 fields; all 18 original fields byte-identical across all 18 attributes, verified against the pre-migration backup |
| 4 re-points | API, no `forceAutoNumber` | record ids 130/134/145/198 preserved, moved to slots 758/777/436/575; `appdate` and `calltime` untouched |
| 525 additions | API, `forceAutoNumber=true`, `overwriteBehavior=normal`, chunked at 75 | 804 records, new ids 283–807 |

Final state: **804 records, 800/800 unique encounters, no missing slots**, 0 value drift, 0
records on unknown slots, and `ownership`/`pair_id` populated on **0** records. The only
duplicated slots are the four that pre-dated the migration (7, 300, 708, 740). The independent
validator reports 0 field-level disagreements and no CRITICAL finding.

A pre-migration backup — records (raw and labelled), dictionary, project info, users, with
`SHA256SUMS.txt` — is in `PRE_MIGRATION_BACKUP_*` inside the migration directory. Note that
restoring it does **not** undo the import: the floor it protects is the 279-record state. To
reverse the migration you delete record ids 283–807 using `13_production_id_mapping.csv`.

### Still open

- ~~The backfill has not been uploaded.~~ **Applied 2026-12-07.** See *Evening up the two
  halves* below.
- **Four duplicated slots** (7, 300, 708, 740) still double-count an encounter each.
- Ongoing data quality is a different question from migration correctness; see
  [`APPENDIX_REDCAP_QC.md`](APPENDIX_REDCAP_QC.md).

## Evening up the two halves (2026-12-07)

After the migration the database read like two different studies. **Eleven of the thirteen new
fields were blank on all 279 hand-entered records and populated on all 525 imported ones** — a
field complete on two thirds of the rows is worse than an empty one, because it looks
authoritative.

`09_redcap_backfill_existing_*.csv` now fills every new field that can be derived for an
existing record, not just the original three:

| now complete on all 804 | still uneven, and why |
|---|---|
| `study_call_id`, `npi`, `insurance_arm` | `calldate1`, `transfers`, `calltime` — blank on imported rows. The spreadsheet never recorded them, and inventing a call timestamp is what `source_call_date` exists to avoid. |
| `call_outcome`, `data_source` | `business_days` 578/804 — only encounters with an appointment have a wait time. Not a gap. |
| `reconciliation_status`, `review_required` | `initials` 279/804 — see below. |

**The guarantee this file rests on:** it contains no column the caller ever enters. `contacted1`,
`calldate1`, `contacted2`, `calldate2`, `centralnumber`, `appdate`, `transfers`, `calltime`,
`exclusions`, `medicaid_status`, `holdtime`, `notes`, `initials`, `ownership` and `pair_id` are
absent by construction, and a `stopifnot` in the builder fails the build if one ever appears.
`overwriteBehavior=normal` would not save us there — a non-blank wrong value is written, not
ignored. Verified after the run: **0 caller-field differences across all 279 records** against
the pre-migration backup.

### A trap in verifying this

The first comparison reported `notes` changed on 7 records. It had not. Reading a CSV with
`open(path)` instead of `open(path, newline='')` makes Python translate `\r\n` to `\n` inside
quoted fields, while an API response read as a string keeps `\r\n`. The diff was in the
reader, not the data. Any check that compares a saved export against a live one must open the
file with `newline=''`.

### Two attribution questions left for the PI

Neither is a defect; both are decisions about what a field means.

- **`initials` is blank on the 525 imported records.** The field is "Name of person completing
  form". Taylor placed those calls, but the migration completed the forms. Filling it would
  attribute form entry to a person who did not do it; leaving it blank makes the field read
  279/804. `data_source` already distinguishes the two origins.
- **Form status is Incomplete on the 525.** Taylor's own records are Complete (273) or
  Incomplete (6). Marking the imported ones Complete asserts a human checked them.
