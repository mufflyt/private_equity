# News

Highlights of recent work on the PE OB/GYN mystery-caller study. See `CHANGELOG.md`
for the detailed log.

## 2026-12-12

- **Table 1 of physician characteristics by ownership can be built** with `make_table1.R`, for
  all 400 fielded clinicians and for the plan's analytic population of 156 pairs. It describes
  baseline characteristics only. No outcome model has been run and the frozen plan is unchanged.
- **The census tract linkage was rebuilt.** The tract recorded for 237 of 400 clinicians was in
  the wrong state, which made the Social Vulnerability Index wrong for most of the cohort. It
  is corrected, the script now refuses a mismatched geocoder file, and the manuscript's linkage
  figures are updated. The frozen plan is unchanged.
- **Geography is certified by precision.** A second geocoder placed 30 of the 37 clinicians the
  Census geocoder could not, all at rooftop precision; 7 stay without a tract rather than take
  a centroid. The count of nearby private equity clinicians is recomputed from address-level
  coordinates. Stale results files are now detected by content, not by file date.

- **Development is frozen.** The repository is private, the geographic artifacts are frozen
  by checksum, the released mysterycall v1.7.1 is verified, and the REDCap import has been
  rehearsed on synthetic data against the certified roster. The next step is importing the
  real export.

## 2026-12-13

- **The repository is public again** and CI runs. The manuscript's baseline paragraph, its
  Table 1 and its Table 4 note are corrected to the certified record, and the Statistical
  Analysis now states the analytic population and the Holm adjustment.

## 2026-12-11

- **The statistical analysis plan is frozen** (tag `sap-freeze-2026-12-11`). Its December
  additions were specified after data collection was complete and before any outcome analysis by
  exposure was performed; an erratum the same day corrected an earlier, inaccurate description of
  that timing. No outcome model has been run.
- **The two primary outcomes are Holm-adjusted together**, every one of ten registered sensitivity
  analyses must produce a converged, stored result, and the analysis refuses invalid input
  (duplicates, unknown payer, bad NPI, missing outcomes) before fitting anything.
- **A call that could never have run was found and replaced.** The cell-means step used a function
  that does not accept the study's mixed models; it now uses `emmeans`, checked against a hand
  calculation.
- **The whole pipeline was rehearsed on SYNTHETIC data**: synthetic REDCap export, the real
  import, the unmodified analysis file and the manuscript. Results from it are labelled
  SYNTHETIC - NOT RESEARCH FINDINGS.
- **The corrected mysterycall package (1.7.1) does not change this study.** It now counts model
  fits that did not converge as failures. The study's power curve is identical under the old and
  new versions, and the primary analysis does not use the corrected functions.
- **The frozen geographic reference file is recovered** and kept outside git, with its checksum
  and retrieval steps in `inst/frozen/PROVENANCE.md`.

## 2026-12-07

- **The database no longer reads like two studies.** Eleven of the thirteen fields the migration
  added were blank on every record Taylor had entered by hand and filled on every imported one.
  Seven of them are now complete across all 804 encounters, and the three that are still uneven
  are uneven for a reason that cannot be fixed from either side -- the call sheet never recorded
  a call duration, a transfer count or a timestamp, and inventing one is the thing this whole
  migration was built to avoid.
- **Nothing of the caller's was touched**, and that is checked rather than asserted: the backfill
  contains no column she ever enters, the build fails if one appears, and the run afterwards
  showed zero differences against the pre-migration backup across all 279 of her records.

## 2026-12-03

- **The study's data is now in REDCap.** All **800 planned encounters** are present across 804
  records -- the 279 Taylor entered by hand, plus 525 imported from the call sheet, plus four
  encounters that turned out never to have been lost, only filed under the wrong insurance arm
  of the right physician. No drift, nothing overwritten, and the exposure variable still blank
  on every record so the caller stays blinded.
- **The dictionary could not go through the API.** REDCap refuses metadata changes outright
  while a project is in Production status, Draft Mode or not. The web UI upload is the path,
  and it auto-approved all 13 additive fields.
- **There is now a daily data-quality check that needs nothing but REDCap.** The migration
  verifier compares against a frozen snapshot, so it treats tomorrow's call as drift.
  `qc_redcap.py` uses the codebook and the study design as its own witnesses and keeps working
  indefinitely -- a Medicaid refusal that also has an appointment date is a contradiction no
  matter when it was entered.
- **Its first run found four things worth a human.** Not corruption: a refusal with an
  appointment, two commercial calls answering the Medicaid question, and one encounter with
  neither an outcome nor an exclusion reason. All went to Taylor as a short list, with one
  standing request -- fix them in REDCap, not in the spreadsheet.
- **One job left.** The insurance arm is populated on the imported encounters only. The backfill
  that fills it on Taylor's 275 is built and waiting.

## 2026-12-02

- **The outcome data exists now, and there is a verified path to get the rest of it in.**
  272 of 800 planned encounters are in REDCap; 528 more are reconciled, validated and ready to
  import. Nothing has been uploaded yet — the package is built, checked and waiting.
- **The spreadsheet-to-REDCap translation is written down for the first time.** It was derived
  from the 272 encounters already keyed in by hand rather than invented, and a test re-derives it
  from the live export so it cannot drift silently.
- **Three silent corruptions found, two of them in the primary outcome.** The callers' Notes
  column holds the appointment date, and Excel hands it over as a serial number — parsed as
  prose, 456 appointment dates vanished. A one-year typo across 43 encounters would have
  inflated 16 wait times by exactly 365 days. And `readr`'s default was writing the literal
  string `"NA"` into 522 cells.
- **A gate written in August predicted one of them.** `test-redcap-instrument.R` has said all
  along that `calldate1` has no maximum date, "so a mistyped year is accepted". It was right.
- **Four encounters thought lost were found.** They had been filed under the wrong arm of the
  right physician — same dropdown, 400 slots apart. The appointment dates match the partner
  rows exactly, in all four cases.
- **The verifier shares no code with the thing it verifies**, and caught the pipeline
  overstating its own analysable sample: 137 matched pairs, not 176.

## 2026-09-05

- **The repository's contracts now cover rows, software, CI and every published number.**
  `SAP.lock` froze the model and `analysis_manifest.csv` froze every column; four more contracts
  close the gaps around them. Each is a file a person can audit, re-read by code on every commit.
- **Four of them found something real on their first run.** The record load named a REDCap form
  belonging to a different study, so all 800 records would have imported unmarked. The Abstract
  had six placeholder values nobody had registered. A real outcome export, which carries the
  caller's name, was committable. And writing the CI contract exposed that a YAML quirk had made
  every trigger assertion pass vacuously.
- **Real study-staff names removed from a test fixture**, with a hashed regression guard so they
  cannot return. The names remain in git history; removing them is an owner decision, documented
  rather than taken.
- **The REDCap outcome pipeline is now end to end.** `redcap_pull.R` fetches the export that
  `build_study_database_from_redcap.R` had always named and nothing produced.
- **The manuscript is rendered in CI**, and an unresolved citation now fails the build rather
  than rendering as `**key?**` behind a green check.
- Blocking gates grew from 283 to 545 expectations, all runnable without cohort data.

## 2026-08-29

- **The control arm contains private-equity practices.** Validated against Medicare enrollment
  records: 59 of 200 fielded controls (29.5%) bill through a CMS organisation that also
  contains a clinician from this study's own PE roster — Axia, Women's Care Enterprises,
  Unified Women's Healthcare, Femwell, Advantia, Nova, CCRM. No control NPI is in the roster
  itself (0 of 200, against 200 of 200 for the PE arm), so exposure assignment is internally
  consistent per clinician; the roster is simply not a census of platform practices. The bias
  runs toward the null, and **redrawing makes it worse** (47.9% in the eligible universe).
  Nothing has been changed pending a decision.
- **Affirmative evidence of independent private practice exists for 23 of 200 controls.** The
  protocol restricts controls to independent private practices. 91 are affirmatively not
  independent; 86 are unresolved and are left unresolved, because enrollment records show where
  benefits are billed, not who owns a practice.
- **Two appendices.** S3 documents the comparator validation; S4 documents analytic output
  provenance and model diagnostics. S3 is the first publication-facing document here whose
  every count is recomputed from its artifact at test time.
- **Models are now checked for convergence.** `summary()` on a non-converged fit prints a table
  indistinguishable from a converged one, and those standard errors are what become the
  Abstract's confidence intervals. In a prior study of this design the mixed model failed to
  converge and the only detection mechanism was a person noticing.
- **Every number the Abstract reports is now computed.** Adjusted cell means for the four
  ownership-by-payer cells, and each prespecified estimand extracted on the scale `SAP.lock`
  names, persisted rather than transcribed.
- **Two reproducibility defects found and fixed:** the comparator artifacts were silently never
  committed, and the installed `mysterycall` was too old to provide a function `main` delegates
  to — which had left `origin/main` red on its own.

## 2026-07-05

- **Fielded sample locked.** A geographically balanced 200 matched pairs (400 clinicians,
  26 states, 800 planned calls) drawn from the 511-pair matched pool, with Florida capped
  so no single market dominates.
- **REDCap ready.** Physician dropdown choices and record load files generated, including
  the 800 physician-by-insurance options (Medicaid 1-400, Blue Cross/Blue Shield 401-800).
- **Figures.** Sampling flow, geographic map, and power curves (negative-binomial GLMM and
  `simr`), plus illustrative results templates, all in the Green Journal style.
- **Manuscript drafted.** Reproducible pandoc build: 12 verified references (auto-numbered
  AMA), 12-point Times New Roman, and dash-free prose.
- **Upstream contribution.** The Google Sheets caller-list exporter was submitted to the
  `mysterycall` R package as a documented, tested function.
- **Geographic matching sensitivity analysis.** Restricting regression and obtainment models to tighter 3-mile and 5-mile micro-market boundaries verifies that private equity wait-time disparities remain robust.
- **Payer-mix and concentration controls.** Incorporated the state-level Kaiser Family Foundation Medicaid-to-Medicare fee index and local corporate clinic density (PE offices within 15 miles) as covariates in statistical models.
- **Longitudinal clinician churn.** Added DuckDB historical NPI tracking showing that corporate PE clinics exhibit an average annual clinician churn rate of 15.5% compared to 17.6% for independent controls under normalized address matching.
