# Appendix: continuous data-quality checking of REDCap 40415

`qc_redcap.py` asks a different question from the migration's verifier, and the difference is
the point.

| script | question | needs |
|---|---|---|
| `verify_redcap_after_import.R` | *Did the migration land what it meant to?* | the master dataset and a migration directory |
| `qc_redcap.py` | *Is what is in REDCap internally coherent?* | **nothing but REDCap** |

The verifier was built for one day. It compares REDCap against a frozen snapshot, so it stops
being meaningful the moment Taylor enters another call — a new record is "drift" to it. This
check uses REDCap as its own witness: the codebook says which values are legal, the study
design says which combinations make sense. It can be run any day, forever, and it keeps working
after the migration is a memory.

```sh
REDCAP_PE_TOKEN=... python3 qc_redcap.py        # live, via the API
python3 qc_redcap.py --export=FILE.csv          # offline, on a saved export
python3 qc_redcap.py --selftest                 # synthetic records, every check must fire
```

Writes `outputs/qc_redcap_<stamp>.csv`, one row per finding, and prints a ranked summary.
**Exits 1 on any HIGH finding**, so it can gate.

## What it checks

Nothing here needs the spreadsheet. Each check is a contradiction visible from inside the data.

**Contradictions between fields**

- a Medicaid refusal (`medicaid_status = 2`) that also carries an appointment date
- a BCBS-arm record answering the Medicaid question with anything but "NA, this was a BCBS call"
- an office recorded as unreached that nonetheless has transfers, a call time, or an appointment
- a record with neither an outcome nor an exclusion reason — the encounter says nothing at all
- a hold time over the protocol's five-minute ceiling that was not excluded for it

**Structural problems**

- a slot held by more than one record (double-counts an encounter in any analysis)
- a record whose `physician_name` is outside 1–800
- forms left marked incomplete

**Entry patterns that are usually a mistake**

- identical call timestamps across different records, which is what copying a row looks like
- a second call attempt logged against an office that answered the first time
- an appointment date written into free-text `notes` instead of the `appdate` field
- `initials` spelling variants (`TG` vs `TaylorGilbert`) — harmless, but they fragment any
  per-caller summary

## Why the severities matter more than the count

A run against production on 2026-12-02 returned 79 findings, of which 4 were HIGH. Most of the
volume is `identical_call_timestamp` (48), which is a *pattern worth a look*, not a defect — a
caller working through a batch genuinely can log several calls in the same minute.

Triage the HIGH rows; read the MEDIUM rows as a list of questions. The script deliberately does
not try to decide which of a contradictory pair is wrong: that is the caller's memory, not an
inference.

## The rule that makes this work

Findings go back to **Taylor to fix in REDCap, never in the spreadsheet.** REDCap is the record
the analysis reads; a spreadsheet edit is invisible to the study, and when the two disagree
someone has to reconcile them by hand — which is the entire reason
[`APPENDIX_REDCAP_MIGRATION.md`](APPENDIX_REDCAP_MIGRATION.md) exists. The sheet is fine as a
worklist. The answer has to land in REDCap.

## Getting the data into a GUI

`export_redcap_for_exploratory.py` writes a labelled, typed CSV for Exploratory.io. Coded
radios become their codebook **labels**, because "Yes they accept Medicaid" groups and charts
correctly in a GUI and `1` does not; the raw code is kept alongside for the three fields the
analysis keys on, so nothing is lost.

`export_redcap_rds.R` converts that CSV to `.rds` in one line. It is a separate script rather
than part of the exporter for an environment reason worth writing down: on this machine
`~/R/library` is built for R 4.6 while the framework's `Current` symlink points at 4.4, so
`library()` segfaults from the command line. Run it from Exploratory's own R console, or after
repointing `Current`.

Both write into `outputs/`, which is gitignored along with `redcap_exports/` — these are study
data carrying physician identity and the caller's initials.
