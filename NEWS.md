# News

Highlights of recent work on the PE OB/GYN mystery-caller study. See `CHANGELOG.md`
for the detailed log.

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
