# private_equity

[![gates](https://github.com/mufflyt/private_equity/actions/workflows/gates.yml/badge.svg)](https://github.com/mufflyt/private_equity/actions/workflows/gates.yml)
[![Analysis plan](https://img.shields.io/badge/analysis%20plan-SAP.lock-critical.svg)](SAP.lock)
[![Changelog](https://img.shields.io/badge/changelog-NEWS.md-lightgrey.svg)](NEWS.md)
[![Sources audit](https://img.shields.io/badge/audit-CANONICAL__SOURCES-orange.svg)](docs/CANONICAL_SOURCES_AUDIT.md)

*A national mystery-caller study of **400 OB/GYN physicians in 200 within-state matched pairs across 26 states**, asking whether private-equity ownership changes whether, and how soon, a new patient is offered a gynecology appointment — and whether that falls harder on Medicaid. The analysis is complete and the manuscript is prepared for* Obstetrics & Gynecology.

**[→ Frozen statistical analysis plan](SAP.lock)**
&nbsp;·&nbsp; [Analysis gates](R/analysis_gates.R)
&nbsp;·&nbsp; [Canonical sources audit](docs/CANONICAL_SOURCES_AUDIT.md)
&nbsp;·&nbsp; [Manuscript](manuscript/)

```mermaid
flowchart LR
  A["PitchBook universe<br/>4,394 companies"] --> B["OB/GYN filter<br/>72 companies · 179 deals"]
  B --> C["Directory scrape + NPPES match<br/>1,537 providers"]
  C --> D["Study database<br/>938 PE · 459 control"]
  D --> E["1:1 propensity match<br/>459 pairs, within state, 10 mi"]
  E --> F["Fielded draw<br/>200 pairs · 26 states"]
  F --> G["REDCap<br/>800 calls, 2 insurance arms"]
```

| Stage | Result |
|---|---|
| PitchBook company / deal universe | 4,394 companies, 5,664 deals scraped |
| OB/GYN-relevant PE universe | 72 companies, 179 deals after keyword filter and manual de-noising |
| Provider directories → NPI | 1,537 clinicians matched to CMS NPPES, MD/DO enforced, mid-levels excluded |
| Study database | 1,397 clinicians (938 PE-eligible, 459 controls), 62 columns |
| Propensity-score matched pool | 459 pairs (918 clinicians), 1:1, same state, 10-mile caliper |
| **Fielded sample** | **200 pairs · 400 clinicians · 26 states · 398 distinct practice lines** |
| **Planned calls** | **800** (each clinician called once as Medicaid, once as Blue Cross/Blue Shield) |
| Eligible (analytic population) | 355 eligible clinicians; **156 pairs** with both members eligible (`SAP.lock` `analytic_population_n_pairs`) |
| sensitivity_8 sample | 36 of the 156 analysed pairs remain after excluding large-organisation controls |
| Expected analytic n (planned) | ~622 completed calls; the identifying interaction cell falls to ~82 |
| **Analysed** (2026-12-13) | **562 calls reached a live person in the 156 pairs; 495 with an appointment**; the PE-Medicaid wait cell holds 108 |
| **In REDCap** (2026-12-03) | **all 800 encounters**, 804 records; the 4 duplicated slots were resolved by signed adjudication on 2026-12-13 |

> **The frozen analysis has been run (2026-12-13).** The REDCap export was accepted under the
> PI's signed adjudication rules ([acceptance](docs/APPENDIX_DATA_ACCEPTANCE.md)) and
> `primary_analysis.Rmd` ran unmodified with every gate passing. Among calls that reached a live
> person, Medicaid callers were offered an appointment at 73.0% of PE-backed and 80.5% of non-PE
> practices (OR 0.65, 95% CI 0.37–1.16; Holm *P* = .29); 27.0% and 18.0% were refused outright,
> and no commercially insured caller was refused. Waits did not differ (interaction IRR 1.07,
> 0.78–1.46; Holm *P* = .68). The result is inconclusive; the study was not powered for a gap
> of this size. The submission manuscript, its checks and the PI's rulings are in
> [the results and submission appendix](docs/APPENDIX_RESULTS_AND_SUBMISSION.md). The design
> figures below describe the sampling frame, not outcomes.

## Figures

Figures 1, 2, 6 and 7 are rebuilt from committed artifacts by `make_readme_figures.py`, figure 3 by `make_balance_figure.R`; figures 4 and 5 by `make_contract_figures.py`. No simulated
column is plotted anywhere in them, and no figure hard-codes a number it displays: every value is counted from the repository at build time. `test-readme-figures.R`
requires every figure the README references to exist and to be no older than the artifact it is drawn from.

### 1. From PitchBook universe to fielded calls
![Sampling funnel](figures/fig_readme_sampling_funnel.png)
*Figure 1: Row counts in each committed pipeline artifact. Two orders of magnitude separate the scraped universe from the 400 clinicians who will actually be called.*

### 2. Geographic distribution of the fielded sample
![Fielded sample geography](figures/fig_readme_fielded_geography.png)
*Figure 2: 200 matched pairs across 26 states. Matching is within state, so the PE and control arms carry identical state counts by construction. Florida (41 pairs) remains the largest market even after the round-robin cap.*

### 3. Covariate balance after matching
![Covariate balance](figures/fig_readme_covariate_balance.png)
*Figure 3: Standardized mean differences between the 200 private equity and 200 private practice clinicians, from `make_balance_figure.R`; the numbers behind it are in [`figures/fig_readme_covariate_balance.md`](figures/fig_readme_covariate_balance.md). County measures and the state fee index are balanced. Five measures fall outside ±0.10: tract women with Medicare (−0.22), with Medicaid (−0.19) and with private insurance (0.15), the CDC Social Vulnerability Index (−0.15) and nearby private equity clinicians (−0.11). Matching used credential, gender, years in practice and Open Payments years only, so these were not balanced by design; the pair random effect and `svi_z` are what the frozen models use for them. `HQ_Distance_Miles` is not shown because it is marked unreliable.*

### 4. Six frozen contracts, each checked on every commit
![Contract map](figures/fig_readme_contract_map.svg)
*Figure 4: What each contract governs, with entry counts read from the files themselves. `SAP.lock` freezes the model and `analysis_manifest.csv` freezes every column; the four added since cover the rows, the software, CI itself, and every number the manuscript prints.*

### 5. What CI blocks a commit on
![Gate coverage](figures/fig_readme_gate_coverage.svg)
*Figure 5: Expectations per blocking test file. All of it runs without cohort data, which is why it runs on a CI runner rather than only on a machine that happens to hold the fielded sample. The full blocking set, including the data-dependent files, runs locally through `hooks/pre-commit`.*

### 6. Does the control arm meet the prespecified comparator?
![Comparator status](figures/fig_readme_comparator_status.png)
*Figure 6: Adjudication of all 200 fielded controls and all 459 controls in the eligible matched universe against CMS enrollment records, from `data/comparator/comparator_adjudication.csv`. Affirmative evidence of independent private practice exists for **23 of 200** fielded controls. The redraw option is worse, not better. Detail in [Supplementary Appendix S3](manuscript/appendix_comparator_validation.md).*

### 7. The office a caller reaches is not the organization that owns it
![Practice scale](figures/fig_readme_practice_scale.png)
*Figure 7: Clinicians at the sampled office against clinicians in the owning organization nationally, for fielded controls with a resolved organization. The medians differ by a factor of 31 (8 against 248). This is why organization size is kept as two separate measurements and is never used to define independence — a 30-physician physician-owned group can be independent while a 4-physician hospital-owned clinic is not.*

## What the study asks

A cross-sectional **mystery-caller** design. A single trained caller, a physician, posed as a new patient and requested
the first available new-patient appointment, twice per clinician: once presenting Medicaid,
once presenting Blue Cross/Blue Shield. The comparison is private-equity-backed practices
against independent practices matched within the same state and local market.

Two outcomes, both pre-specified:

- **Obtainment** — was an appointment obtained at all? PE vs independent, Medicaid calls only.
- **Wait time** — business days to the first available appointment, and specifically whether
  the PE penalty differs by insurance (the `pe × medicaid` interaction).

COMIRB exempt. PI: Tyler Muffly, MD. Co-investigator and caller: Taylor Gilbert, MD (née Gatson). The protocol is
`manuscript/COMIRB_Protocol_PE_OBGYN_2026-07-05.docx`.

## The fielded sample

400 clinicians, 200 within-state matched pairs, drawn from the 511-pair matching run preserved in `pe_obgyn_study_database_with_churn.csv` (see [`docs/MATCHING_LINEAGE.md`](docs/MATCHING_LINEAGE.md); the 459-pair file is a different run).

| | |
|---|---|
| Ownership arm | 200 PE-backed · 200 independent controls |
| Credential | 315 MD · 43 DO · 41 unrecorded · 1 CNM |
| Subspecialty | 400 generalist OB/GYN (subspecialty sites excluded by design) |
| Time zone | 304 Eastern · 64 Central · 18 Pacific · 10 Mountain · 4 unrecorded |
| Phone line verification | 276 confirmed in 2+ databases · 124 in NPPES only |
| Distinct practice lines | 398 — two lines are each shared by two clinicians |

Matching is 1:1 within state on a 10-mile caliper, over gender, MD/DO, years in practice, and
Open Payments. Because pairs are matched within state, the PE and control arms carry identical
state counts by construction — which is why Figure 2 shows pairs rather than two bars.

## Field protocol

Each clinician is called twice, and the two calls are deliberately separated:

- **Two insurance arms.** One call presenting Medicaid, one presenting Blue Cross/Blue Shield.
  REDCap records 1–400 are the Medicaid calls; 401–800 are the commercial calls.
- **Which arm goes first alternates** by clinician rather than being fixed, so order effects do
  not load onto one insurance type. In the reference schedule the split is 187 Medicaid-first
  and 213 commercial-first, and it is close to balanced across the ownership arms.
- **At least 48 hours between a clinician's two calls**, so the second call does not reach
  someone who remembers the first.
- Callers request the first available new-patient appointment and record business days to that
  date, hold time, transfers, and whether an appointment was obtained at all.

**In the field the assigned order was not followed:** the Medicaid call came first for all 393
physicians whose two calls fell on different days, so insurance type is confounded with call
order. Every deviation is flagged per call by the import and reported in the manuscript.

Callers must remain blinded to ownership. Record numbering previously leaked it — see
[Known issues](#known-issues) — and is now assigned by `assign_blinded_slots()`.

## The frozen analysis plan

[`SAP.lock`](SAP.lock) records the models, and the analysis reads it and **refuses to run if the
model it is about to fit does not match**. It was first locked on 2026-08-10, before any call,
and amended on 2026-08-24, also before any call was placed; those elements are prespecified.
Further amendments were specified on 2026-12-10 and approved by the PI on 2026-12-11, after data
collection was complete and before any outcome analysis by exposure was performed. The plan was
frozen on 2026-12-11 (tag [`sap-freeze-2026-12-11`](https://github.com/mufflyt/private_equity/releases/tag/sap-freeze-2026-12-11)
on f23ba94), and an erratum the same day (amendment 19, `SAP.lock` version 2026-12-11-e1)
corrected the record of when the December amendments were made relative to data collection; it
changed no method. `SAP.lock` holds 19 amendment records; the history, with dates, is in
[`SAP_AMENDMENTS.md`](SAP_AMENDMENTS.md) and
[`docs/APPENDIX_STATISTICAL_ANALYSIS_PLAN_CERTIFICATION.md`](docs/APPENDIX_STATISTICAL_ANALYSIS_PLAN_CERTIFICATION.md).

| | Model | Family | Estimand |
|---|---|---|---|
| Primary obtainment | `obtained ~ pe + svi_z + (1｜pair)` | binomial | `pe` (OR), Medicaid calls only |
| Primary wait time | `business_days ~ pe * medicaid + svi_z + (1｜pair) + (1｜npi)` | nbinom2 | `pe:medicaid` (IRR) |
| Secondary obtainment | `obtained ~ pe * medicaid + svi_z + (1｜pair) + (1｜npi)` | binomial | `pe:medicaid` (OR) |

α = 0.05, two-sided, with a Holm adjustment across the two primary outcomes; 95% confidence
intervals. Clustering on `npi`, with `phone_id` as a sensitivity analysis. Adjusted cell means are
conditional estimated marginal means (random effects at zero, `svi_z` at its sample mean)
computed with `emmeans`. The unconditional access horizon is 90 business days.

Every assumed magnitude must carry a source; an unsourced constant is a gate failure. The
primary effect size, IRR 1.22, comes from Nie J et al. *Urology* 2022;164:112-117, and the
plan states explicitly that this is the published PE-associated wait-time difference and
**not** a previously observed PE-by-insurance interaction.

Ten sensitivity analyses are registered in `SAP.lock`: seven prespecified (sensitivity_1 to
sensitivity_7) and three added by amendment (sensitivity_8 large-organisation controls,
sensitivity_9 practice size and RUCA, coded as four USDA ERS 2020 categories, sensitivity_10 PE
platform clustering). Each is fitted from its registered formulas and subset for both primaries.

**What the freeze certifies, and what it does not.** The tag certifies the plan: the models,
estimands, multiplicity rule, sensitivity registry and gates, rehearsed end to end on SYNTHETIC
data through the real import and the unmodified analysis file. It does not certify the
production data: the real outcomes file has not been built or analysed here, and the open items
in the certification appendix remain open.

## Gates, not just tests

`R/analysis_gates.R` exists because the repository once had ~640 passing test assertions and
the analysis would still run with 85 of them failing. **Tests report; gates block.** Each gate
corresponds to a defect that actually occurred here:

| Gate | The defect it stops |
|---|---|
| `gate_provenance` | `CDC_SVI` and seven sibling columns were `rnorm()` draws presented as measurements |
| `gate_missingness` | SVI present for 200/200 PE and 106/200 controls — complete-case would delete 47% of the control arm on a basis related to exposure |
| `key_join_index` | NPI float suffix, ZIP leading-zero loss, and `sprintf("%02s")` space-padding each caused silent partial joins |
| `gate_sap` | A power analysis reported a 2-df joint test as though it were the 1-df interaction the plan names |
| `gate_clustering` | 400 clinicians were once reached through 385 practice lines, with two pairs putting both arms on one line — the dedup step fixed this, and the gate keeps it fixed |
| `gate_analytic_n` | The power calculation gave all 800 calls a wait time; ~622 will be observed |
| `gate_population` | `SAP.lock` named a restricted analytic population and nothing applied it |
| `gate_business_days_correct` | The primary outcome was once computed in calendar days |
| `gate_convergence` | A model that failed to converge prints a table indistinguishable from one that converged |
| `gate_analysis_mode` | Refuses synthetic rows, a rehearsal or temporary location, or a non-checkout root in production; refuses the production checkout and unmarked rows in rehearsal |
| `gate_outcome_inputs` | Refuses duplicate call rows, a payer outside Medicaid/BCBS, an NPI failing the checksum, a missing outcome on an included call, and an outcome on an excluded call |
| `gate_sensitivity_fit` / `gate_sensitivity_registry` | A sensitivity could be skipped while being counted as attempted; each fit must match its registered formulas and subset, and every registered sensitivity must store a converged result |
| `sap_freeze_ready` | Refuses to certify the plan while a primary-methodology key is UNRESOLVED or an amendment lacks the PI's confirmation |

Calls excluded under the instrument's approved exclusion codes are removed by one explicit,
reported step (`apply_call_exclusions()`), and exposure timing reads acquisition years from
`pe_obgyn_providers_active.csv` with a flagged platform-level fill.

Development is frozen as of 2026-12-12. The repository is public (it was private for one day,
2026-12-12 to 2026-12-13):
[`docs/APPENDIX_FIELDING_FREEZE.md`](docs/APPENDIX_FIELDING_FREEZE.md) records that
history, the frozen geographic artifacts, the verified environment and the
readiness of the REDCap import. [`docs/INDEX.md`](docs/INDEX.md) says which documents are
current and which are historical.

Because the cohort files are not in the repository, CI cannot run the data-dependent files.
`Rscript tests/write_verification_receipt.R` runs the complete suite locally and records the
commit, the sha256 of every input file and each file's result in
[`docs/verification/`](docs/verification/). The logic those files apply to the cohort (roster
linkage, results-file staleness, covariate balance, Table 1) is also unit-tested in CI on
made-up data.

The blocking subset is listed in [`tests/BLOCKING`](tests/BLOCKING) with promotion as a one-line
edit. CI runs the data-independent subset (1367 expectations passed across 34 files on
2026-12-13) because most cohort CSVs are gitignored; the full set runs locally through
`hooks/pre-commit` (2257 passed, 0 failed, 32 skipped across 53 files on 2026-12-13).

### Six frozen contracts

A gate blocks; a **contract** states, in a file a non-programmer can audit, what the gate is
enforcing. When a contract and the world disagree, the diff says which guarantee moved.

| Contract | Governs | Enforced by |
|---|---|---|
| [`SAP.lock`](SAP.lock) | The model: formula, family, subset, estimand, reporting scale | `gate_sap()`, `test-estimand-drift.R` |
| [`analysis_manifest.csv`](analysis_manifest.csv) | Every column: provenance, status, family | `gate_provenance()` |
| [`config/row_contract.yml`](config/row_contract.yml) | Every **row**: counts, keys, pair balance, id coverage, cross-artifact agreement | `test-row-contract.R` |
| [`config/dependencies.lock`](config/dependencies.lock) | The **software** the analysis ran on | `test-dependency-lockfile.R` |
| [`config/ci_contract.yml`](config/ci_contract.yml) | **CI itself**: triggers, commands, timeouts, gates that may never leave | `test-ci-contract.R` |
| [`manuscript/manuscript_claims.csv`](manuscript/manuscript_claims.csv) | Every **published number**: artifact, locator, provenance, source | `test-manuscript-claims.R` |

Four of them found a real defect on the day they were written — a REDCap form name belonging to
a different study, six unregistered Abstract placeholders, a committable outcome export, and a
YAML quirk that had made every CI trigger assertion pass vacuously. See
[`docs/APPENDIX_REPOSITORY_CONTRACTS.md`](docs/APPENDIX_REPOSITORY_CONTRACTS.md) for what each
found, the two mistakes that generalise, and where the contracts deliberately do not reach.

## Pipeline

Three tracks, each independently runnable, in the order below.

### Track A — PitchBook company / deal universe (defines the PE exposure)

1. `extract.py` *(or `extract_applescript.py`)* — scrape company/deal tables from a logged-in
   Chrome session → `companies_export.csv`, `deals_export.csv`
2. `filter_pe_obgyn.py` — keyword-filter to OB/GYN-relevant rows
3. `clean_data.py` — de-noise and drop false positives → `pe_obgyn_companies_clean.csv`,
   `pe_obgyn_deals_clean.csv`

### Track B — Provider directory → NPI-matched PE cohort

4. `fetch_html_directories.py` — download PE-owned practice directory pages → `scraped_texts/`
5. `parse_scraped_directories.py` — parse providers + PE metadata → `discovered_providers.json`
6. `match_all_providers.py` — match to CMS NPPES, enforce MD/DO and state validation, exclude
   mid-levels, enrich

`nppes_matcher.py` is an earlier prototype, superseded by `match_all_providers.py`.
Both Python matchers are superseded for NPI matching by `R/match_providers.R` (mysterynpi-based:
ties and name-only matches are refused, the search never leaves the stated state); see
`docs/MATCHING_LINEAGE.md`. The existing roster was produced by the Python version.

### Track C — Matched controls and the fielded sample

7. `export_control_candidates.py` + `build_matched_control_group_psm.R` — draw independent
   private-practice controls from the CMS Doctors and Clinicians registry and 1:1
   propensity-score match within a 10-mile, same-state radius on gender, MD/DO, years in
   practice, and Open Payments
8. `subsample_300_pairs.R` / `build_200_redcap_import.R` — collapse to one clinician per office
   and draw a geographically balanced sample by round-robin across states, capping Florida
9. `build_balanced_google_sheet.R` — write the caller list in Google Sheets import format
10. `run_geographic_sensitivity_analysis.R` — refit at 3-mile and 5-mile match radii
11. `calculate_cohort_churn.R` — clinic-level clinician entries, exits, and annual churn
    2013–2024 from address-normalized matches in the 83.7 GB DuckDB database

### REDCap

`redcap_pull.R` fetches the outcome export from the REDCap API (project 40415) into `redcap/`,
producing `redcap_raw_export_800.csv` — the input `build_study_database_from_redcap.R` names and
which, until now, nothing produced. It is the only script here that touches the network.

```sh
Rscript redcap_pull.R                        # needs REDCAP_PE_TOKEN in ~/.Renviron
Rscript build_study_database_from_redcap.R   # merge into the analytic frame
```

REDCap answers **HTTP 200** both for a bad token (JSON error body) and for a moved instance (an
HTML login page), and both parse as a valid zero-row CSV — so the pull checks the payload, not
just the status. Its outputs are gitignored by name: a real export carries `initials`, REDCap's
*"Name of person completing form"*.

`generate_redcap_data_dictionary.py` / `update_redcap_dictionary.py` build the call instrument.
`build_200_redcap_import.R` produces `redcap_import_ready_200.csv` and
`redcap_physician_name_choices.txt` — the 800 physician-by-insurance dropdown choices,
ids 1–400 Medicaid and 401–800 Blue Cross/Blue Shield, contiguous, no gaps.

#### Migrating the callers' spreadsheet into REDCap

Calls are recorded in a workbook that stores an encounter in four free-text columns, while
REDCap stores it across six coded fields. `R/redcap_reconcile.R` holds that translation as pure
functions, **derived** from the 272 encounters already keyed in by hand rather than invented.

```sh
Rscript build_master_reconciled_dataset.R --sheet='…/Research- Final Call list.xlsx'
Rscript adjudicate_exceptions.R          # open decisions, duplicates, misfiled records
Rscript validate_independently.R         # re-measures without the pipeline's own functions
Rscript build_migration_package.R        # SHA-256 manifest + upload instructions
Rscript verify_redcap_after_import.R     # run before AND after; exits non-zero on drift
```

Two traps that cost real data and are now guarded:

- The sheet's `REDCap ID` column is the **`physician_name` dropdown code (1–800), not the
  `record_id`**, which is autonumbered. Joining on `record_id` attaches outcomes to the wrong
  physician.
- The **appointment date lives in the sheet's `Notes` column**, and `readxl` hands it over as an
  Excel serial because the column mixes prose with dates. `Notes → notes` leaves `appdate` empty
  and destroys the primary outcome.

Always import with `overwriteBehavior=normal`; `overwrite` **erases** every field the sheet
cannot supply. Outputs land in `recovery/`, which is gitignored in full — those files pair
ownership with record ids. Full detail, including the live-probed API behaviour matrix, is in
[`docs/APPENDIX_REDCAP_MIGRATION.md`](docs/APPENDIX_REDCAP_MIGRATION.md).

#### Checking what is live

`qc_redcap.py` asks whether REDCap is internally coherent, using **only REDCap** — no
spreadsheet, no master dataset — so unlike the migration verifier it keeps working every day
after collection moves on. 28 checks over cross-field contradictions, structural problems and
suspicious entry patterns; exits 1 on any HIGH finding.

```sh
REDCAP_PE_TOKEN=... python3 qc_redcap.py     # writes outputs/qc_redcap_<stamp>.csv
python3 qc_redcap.py --selftest              # every check must fire on synthetic records
python3 export_redcap_for_exploratory.py     # labelled CSV for Exploratory.io
```

Findings go to the caller to fix **in REDCap, not in the spreadsheet** — REDCap is what the
analysis reads. See [`docs/APPENDIX_REDCAP_QC.md`](docs/APPENDIX_REDCAP_QC.md).

### Figures and manuscript

`make_figures.R`, `make_figures2.R`, `make_polish.R`, `fig3_simr.R` build the study figures
into `figures/` using the `mysterycall` package's Green Journal styling.
`make_readme_figures.py` builds design figures 1-2 above (needs `matplotlib`);
`make_balance_figure.R` builds figure 3 (R, `ggplot2`);
`make_contract_figures.py` builds figures 4-5 as stdlib-only SVG. `manuscript/` holds the
pandoc-sourced manuscript; see `manuscript/README.md`.

The journal submission lives in `manuscript/submission/`: `og_manuscript.md` is the text,
`build_og_submission.py OUTPUT_DIR` checks the journal limits and writes the Word manuscript
and online appendix, `make_flow_and_map_figures.R` draws Figures 1-2 (participant flow;
call outcomes and cumulative access), and `make_appendix_figures.R`,
`make_outcome_figures.R` and `posthoc_counterfactual.R` draw the appendix figures.
`tests/testthat/test-submission-numbers.R` recomputes every key number and requires it
identically in the Abstract, Results and tables.

`make_table1.R` builds Table 1, physician characteristics by ownership, from the functions in
`R/table1.R`. It reads no outcome data. It writes two Word tables, which are gitignored and
rebuilt on demand: `manuscript/table1_fielded.docx` (all 400 fielded clinicians) and
`manuscript/table1_analytic.docx` (the plan's analytic population, the 156 pairs in which both
clinicians are eligible). The unit is the clinician. Continuous rows are medians with the 25th
and 75th percentiles, and any row with missing values states how many clinicians it rests on.
The P values are independent-samples tests on matched pairs, are descriptive, and are not part
of the frozen plan's hypothesis tests. The external variables (age, Medicare billing and
prescribing, hospital affiliations, industry payments and others) are gathered once by
`build_table1_covariates.R`, which needs the external data drive.

## Data sources

| Source | Role | Access |
|---|---|---|
| **PitchBook** | Company and deal universe; defines which platforms count as PE-backed | Licensed; authenticated session required. Exports are gitignored and cannot be redistributed |
| **CMS NPPES** | NPI identity, credential, taxonomy, practice address and phone | Public API, no key |
| **CMS Doctors and Clinicians** | Control-arm sampling frame; second phone source | Public download |
| **Platform websites** | Provider rosters for PE-owned practices | Public pages, scraped to `scraped_texts/` |
| **CDC SVI** | Neighborhood social vulnerability, the `svi_z` model covariate | Public — **see Known issues, the committed values are simulated** |
| **ACS** | Census-tract payer mix among women | Public API, needs `CENSUS_API_KEY` |
| **AHRF / CMS enrollment** | County OB/GYN supply, Medicare and Medicaid enrollment | Public |
| **KFF** | State Medicaid-to-Medicare fee index | Public |
| **CMS Open Payments** | Matching covariate | Public |
| **ABOG crosswalk** | Subspecialty certification; first-pass NPI resolution | Local file, optional enrichment |
| **NBER DuckDB (83.7 GB)** | Historical clinician churn 2013–2024 by normalized address | Local, optional |

`mysterycall` exports tested fetchers for the ACS, AHRF, CMS enrollment, and churn layers. The
study re-implemented them locally and then bypassed them — this is the origin of the simulated
covariates. See [`docs/CANONICAL_SOURCES_AUDIT.md`](docs/CANONICAL_SOURCES_AUDIT.md).

## Which file is which

Several artifacts have similar names and **different rosters**. This has already caused one
near-miss, so read this before treating any of them as the sample.

| File | Rows | What it actually is |
|---|---|---|
| `pe_obgyn_final_calling_sheet_200_dedup.csv` | 400 | **The fielded sample.** Matches the loaded REDCap dictionary 400/400. Carries `PE_or_Not` and `Matched Pair ID` |
| `pe_obgyn_final_calling_sheet_200.csv` | 400 | A **later, different** draw. Overlaps the fielded sample by only 153 clinicians. Has `CDC_SVI_real` and `SIMULATED_CDC_SVI` split out |
| `redcap_call_schedule_800.csv` | 400 | Arm order and 48-hour spacing for the **later** roster. Its record ids do **not** address the loaded REDCap project — only 14 of 400 resolve correctly |
| `pe_obgyn_matched_calling_list.csv` | 918 | The full 459-pair matched pool the fielded sample was drawn from |
| `data/comparator/comparator_adjudication.csv` | 1,845 | **Comparator adjudication.** One row per clinician across the fielded frame, the eligible universe and the PE roster: resolved organisation, national and local practice size, PE-platform link, three-state independence classification. Built by `pecos/build_comparator_adjudication.py`; see [Appendix S3](manuscript/appendix_comparator_validation.md) |
| `data/comparator/pecos_source_manifest.csv` | 23 | Every PECOS/DAC input with byte count, row count and sha256. Records that `pecos_data/` is a **2019** snapshot despite its file timestamps |
| `pe_obgyn_study_database.csv` | 1,397 | PE-eligible clinicians plus controls, 62 columns, pre-matching |
| `redcap_physician_name_choices.txt` | 800 | The REDCap dropdown string, ids 1–400 Medicaid and 401–800 commercial |
| `redcap/redcap_slot_crosswalk_400.csv` | 400 | Slot → NPI, physician, pair and ownership. The canonical definition of all 800 encounters |
| `redcap/redcap_import_ownership_pair.csv` | 800 | Slot → `ownership` code and `pair_id`. Its `record_id` column is the **slot**, not a REDCap record id |
| `recovery/migration_<stamp>/` | — | The migration package: frozen snapshots, master dataset, import files, manifest. **Gitignored in full** — pairs ownership with record ids |

If you need one sentence: **`pe_obgyn_final_calling_sheet_200_dedup.csv` is the study; the
others are neighbours.**

## Known issues

**Four encounters are entered twice in REDCap** (resolved for analysis on 2026-12-13 by a
signed adjudication ledger; REDCap itself is unchanged). Slots 7, 300, 708 and 740 each
hold two records. They disagree on `calldate1` and, in three cases, on `medicaid_status`. Until
one copy of each is retired they double-count an encounter in any analysis. Duplicates were
still being created during the 2026-12-02 migration work — the 279th record made the seventh.
Three of the original seven were resolved by the migration's re-points. Four further records had
been filed under the wrong insurance arm of the right physician and were recovered; see
[`docs/APPENDIX_REDCAP_MIGRATION.md`](docs/APPENDIX_REDCAP_MIGRATION.md).

**Three fields are populated on imported records only, and cannot be fixed.** `calldate1`,
`transfers` and `calltime` are blank on the 525 migrated encounters: the call sheet never
recorded them, and inventing a call timestamp is exactly what `source_call_date` exists to
avoid. Everything else the migration added is now complete across all 804 records — see
*Evening up the two halves* in
[`docs/APPENDIX_REDCAP_MIGRATION.md`](docs/APPENDIX_REDCAP_MIGRATION.md).

**The call instrument has no date bounds.** `calldate1`, `calldate2` and `appdate` accept any
year, which is how a block of 43 encounters came to carry a 2025 call date for a study that
began in 2026. `test-redcap-instrument.R` has asserted this since August. The reconciliation
repairs it downstream; adding `Text Validation Min`/`Max` would stop it at entry, but that
modifies existing fields and needs an explicit decision.

**The control arm contains private-equity practices.** Validated against Medicare enrollment
records in 2026-08 ([Supplementary Appendix S3](manuscript/appendix_comparator_validation.md),
[audit](docs/COMPARATOR_ADJUDICATION.md)). **59 of 200 fielded controls (29.5%)** bill through a
CMS organization that also contains a clinician from this study's own PE roster — Axia Women's
Health, Women's Care Enterprises, Unified Women's Healthcare, Femwell, Advantia, Nova, CCRM.
No control NPI appears in the roster itself (0 of 200, against 200 of 200 for the PE arm), so
exposure assignment is internally consistent per clinician; the roster is simply not a census of
platform practices. The bias runs toward the null. **Redrawing from the eligible universe makes
it worse** (47.9%), so this is not fixable by re-sampling. Undecided; nothing has been changed.

**The comparator is not what the protocol prespecified.** COMIRB protocol v2 (2026-07-05)
names the comparator as **independent private practices** — in its title, design, objectives,
inclusion criteria, and explicitly: "control candidates were drawn from the CMS Doctors and
Clinicians registry, restricted to independent private practices". `SAP.lock` says "PE vs
independent". That criterion was never enforced: the matcher never reads `num_org_mem`, and
`get_practice_setting()` admits on both its empty branch and its fall-through while the next
line filters *to* the admitting category.

Under the resolved classification, of the 200 fielded controls:

| Independence ceiling | Controls qualifying | Pairs lost if excluded pairwise |
|---|---:|---:|
| Solo (≤ 1 clinician) | **0** | 200 |
| ≤ 5 | 16 | 184 |
| ≤ 10 | **23** | 177 |
| ≤ 25 | 33 | 167 |
| ≤ 50 | 47 | 153 |
| ≤ 100 | 58 | 142 |

Median organisation size is 252 and the maximum is 7,694. 27 controls have no organisation
size recorded at all.

This is a **potential protocol deviation, not a plumbing defect**, and nothing has been
rematched. The defensible label for the current arm is *non-PE*, not *independent*, until
either a different prespecified definition is recovered or the cohort decision is taken.
`test-comparator-definition.R` pins the counts at each threshold so any decision starts from
numbers, and forces a recount if organisation size ever becomes enforced.

**Organisation classification is now deterministic.** `control_candidates_raw.csv` holds
31,011 rows for 20,111 NPIs — a clinician appears once per group affiliation, which is the
registry's real structure — and 110 of the 200 fielded controls have several, with conflicting
sizes and facility names. Whether such a control was "independent" depended on which row was
read; two independent implementations of the same count differed by two records for exactly
that reason. `build_control_org_classification.R` resolves one classification per NPI by the
**maximum** organisation size across its rows, on the principle that affiliation with a
566-member system is not undone by also appearing under a 12-member group. Every conflicting
source row is preserved, 174 NPIs whose rows straddle the threshold are flagged `ambiguous`,
and the rule is written into the artifact. This is a measurement artifact: it changes no pair.

**The matcher is now row-order invariant, for future runs only.** Each office is sorted by NPI
before the seeded shuffle, so the permutation depends on the seed and the office membership
rather than on the order rows arrived in. The frozen 200 pairs are **not** regenerated.


**Two manuscript figures depicted outcomes that have not been measured.**
`manuscript/generate_figures.R` built the study's two primary-outcome figures from numbers
typed into the script. Figure 1's appointment-obtainment rates were literals with confidence
intervals — PE Medicaid 41.0% against independent 72.5%. Figure 2 was `rlnorm()` draws around
typed medians — PE Medicaid 36.8 business days against 23.4. When those figures were built no
call had been placed and no REDCap outcome export existed. Calls have since begun, but the
analysis in `SAP.lock` has still never been run, so the figures remain simulated. The outputs
were named `figure1.png` and `figure2.png`, in `manuscript/`, with titles that read as
findings, and nothing in the script said otherwise.

This repository already forbids exactly this for columns: `CDC_SVI` became `SIMULATED_CDC_SVI`
so that no fielded artifact asserts a measurement that was not made. The same rule now applies
to figures. The outputs are `SIMULATED_figure1_obtainment.png` and
`SIMULATED_figure2_wait_times.png`, their titles and subtitles say so on their face, and
`test-artifact-vintage.R` fails if either marking is removed while no outcome export exists.
Nothing was deleted. When real outcomes arrive, drop the literals, read the export, drop the
prefix.

**The manuscript describes a different cohort.** Figure 1's STROBE flow gave 544 for both the
de-clustering and the matching stage — a number matching nothing in the current pipeline — and
then 200 for the fielded cohort, switching from clinicians to pairs halfway down without
saying so. Corrected to the verifiable counts: 1,537 scraped, 1,279 unique NPIs, 918 matched
(459 pairs), 400 fielded (200 pairs). `De-clustered (1/Office) = 544` is **not** verifiable
against any committed artifact and was left as found rather than invented; it needs the value
that step actually produced. The Methods said 23 states; the cohort spans 26.

**Eight analysis artifacts predate the cohort.** Both dry-run analysis outputs and six power
and sensitivity results, dated 5 July to 10 August, against a cohort recovered and corrected
on 23–24 August. The previous check named four of them, so it had been looking at half the
problem. The set is pinned by test, so a ninth fails; re-running them is separate work.


Open problems, recorded rather than quietly carried.

**The roster divergence is resolved.** Every test and script now reads
`pe_obgyn_final_calling_sheet_200_dedup.csv`, the cohort in the live REDCap dropdown. 34 files
were repointed. They had been reading `pe_obgyn_final_calling_sheet_200.csv`, which shares only
153 of the 400 fielded clinicians — so the gates were asserting properties of a cohort nobody
is calling, and several of their constants turned out to describe that other roster. Those
contracts were updated to the fielded cohort's real values rather than deleted, and the tests
that reproduce a historical defect now construct it in code instead of reading it from
whichever sheet happens to be on disk.

**The frozen coordinate reference does not cover the cohort it is named for.**
`inst/frozen/geo_reference_fielded_cohort.csv` holds 918 NPIs — the 459-pair matched pool — and
is treated as immutable because it is the coordinate set the 10-mile caliper actually used. The file is
kept outside git; `inst/frozen/PROVENANCE.md` gives its checksum and how to retrieve it. It
covers 227 of the fielded 400. The same 227 are the fielded clinicians present in
`pe_obgyn_matched_calling_list.csv`. So 173 of the cohort being called are not in the matched
pool the frozen reference documents, and their caliper provenance is not established by it.
`tests/testthat/test-frozen-geo-reference.R` now asserts that identity — the covered set is
*exactly* the pool-derived subset — which pins the shortfall to a known cause rather than
leaving it as an unexplained gap, and still fails loudly if a pool member ever lacks a frozen
coordinate.

**How that ambiguity arose.** The live REDCap
dropdown is the ground truth for who is fielded, and
[`recover_fielded_400_from_redcap.py`](recover_fielded_400_from_redcap.py) reconstructs the
cohort from it — recovering all 400 physicians, all 200 pairs, and the full PE/Non-PE split
from the ordering contract in `build_200_redcap_import.R`. That script was written because the
generated sheets were believed lost to the blanket `.gitignore`. One of them is not lost:
`pe_obgyn_final_calling_sheet_200_dedup.csv` survives on external backup and matches the live
dropdown **400/400 by NPI**, carrying the covariates the reconstruction cannot recover. The
similarly named `pe_obgyn_final_calling_sheet_200.csv` matches the dropdown on only 153 of 400
and is a different draw. Reconciling the recovered file against the reconstruction is the
remaining step.

**`svi_z` is now computable — resolved.** The frozen plan names `CDC_SVI_real`, which the
fielded cohort did not have: it carried only the simulated draw, and the real column existed
for 150 of 400 on a *different* roster. `build_svi_covariate.R` was hardcoded to that other
sheet, which is why running it had never fixed the fielded 400. It now takes `--sheet` and
`--db`, and rebuilt against the fielded cohort it geocodes the NPPES practice addresses to 2020
census tracts and joins CDC/ATSDR SVI 2022 `RPL_THEMES`.

**Corrected 2026-12-12.** The tract first recorded for 237 of 400 clinicians lay in a different
state from the clinician's address: a saved geocoder output from an earlier ordering of the
roster had been joined back by row number. The linkage was rebuilt. The script now checks the
saved output against the addresses, requires every tract to lie in its address's state, no
longer falls back to stored coordinates (which were also misassigned), pads ZIP+4 codes that
lost a leading zero, and converts Connecticut tracts to planning regions. Addresses the Census
geocoder cannot place go to a second geocoder (ArcGIS), whose answer assigns a tract only when
it matched the address itself: rooftop or street-level, score 90 or more, same state, same
house number. Current result: **393 of 400** addresses placed in a tract (354 Census batch,
9 Census retry, 30 ArcGIS rooftop); 7 not placed (4 ZIP centroids, 3 street-name or place
matches), of which 5 take the ZIP-level mean and 2 are unresolved. Detail in
[`docs/APPENDIX_GEOGRAPHIC_CERTIFICATION.md`](docs/APPENDIX_GEOGRAPHIC_CERTIFICATION.md).

Result: real SVI for **398 of 400**, and the two gaps are both PE (Fisher *P* = 0.50). 198 of
200 pairs are complete. The standardized mean difference between arms is −0.15. KS against
Uniform(0,1) returns p = 0.10, where the simulated column it replaces returned p < 0.001
against Uniform and 0.985 against Normal. The 7 clinicians without a tract have no tract-level
insurance, county or rural-urban values. Both gates now pass on
it, and `gate_family()` still correctly rejects the simulated column.

The eight simulated columns in the fielded sheet were also renamed to `SIMULATED_*`, completing
a rename decided on 2026-08-10 that this sheet predated. That matters more now than it did
then: a column called `CDC_SVI` sitting beside a real `CDC_SVI_real` is a trap.

**Exposure-dependent missingness remains, but not in the models.** The 94-control / 0-PE block
across eleven columns is in `pe_obgyn_final_calling_sheet_200.csv`, the roster that is *not*
fielded. On the fielded cohort the remaining imbalances are the four churn columns (119 / 76)
and `Credentials` (0 / 41). Neither appears in the frozen models, so neither blocks the primary
analysis — but a complete-case fit that reached for them would still delete rows on a basis
related to exposure, and `gate_missingness()` will block if one is added.

**Record numbering leaked the exposure — fixed.** Every odd record id was a control and every
even one PE, across all 200 pairs without exception, with pair members adjacent in the
dropdown. The cause was in `build_200_redcap_import.R`, which numbered rows after
`arrange(pair, PE_or_Not)`; "Non-PE" sorts before "PE", so the ordering itself encoded the
arm. Record ids are now assigned by `assign_blinded_slots()`, which guarantees each arm holds
exactly half the odd and half the even ids and no pair lands on consecutive ids.
Written up in full in [`docs/APPENDIX_RECORD_BLINDING.md`](docs/APPENDIX_RECORD_BLINDING.md),
and the rebuilt artifacts are committed under [`redcap/`](redcap/).
`tests/testthat/test-blinded-slot-assignment.R` reconstructs the old ordering, proves it
leaks, and holds the new one to both invariants across 40 seeds; it needs no cohort CSV, so
CI enforces it. The permutation is seeded but no longer derivable from the sheet, so the
build now writes `redcap_slot_crosswalk_400*.csv` — the only record of which id is which
clinician, and the one file that must never travel with the caller's materials.

**Shared practice lines are now measured, not guessed — resolved.** `SAP.lock` names
`phone_id` and `same_phone_within_pair` for two of its five sensitivities, and neither column
existed on the fielded sheet, so neither sensitivity was computable. `build_phone_cluster_vars.R`
was hardcoded to the unfielded roster; it now takes `--sheet` and `--db`, and the fielded sheet
carries all nine clustering columns.

What they show: **387 practice lines for 400 clinicians** — 376 carry one clinician, 9 carry
two, 2 carry three — so 387 effective independent units rather than 400. Three pairs place
both arms on one line (`pair_367`, `pair_370`, `pair_487`), which is exactly what
sensitivity_1 excludes. Separately, two *dialed* numbers are shared, so two offices receive
four calls rather than two: `(305) 665-1133` across pairs 124 and 128, `(609) 926-8353` across
pairs 457 and 501. Those were masked until the corrupt NPPES digits were corrected — the
sample never had 400 distinct lines. Both cross pairs, so `same_phone_within_pair` does not
flag them and clustering on `phone_id` is the sensitivity that does.

**43 of the 400 cannot supply the appointment the study asks for — 40 of them PE-arm.**
What began as 41 blank credentials and one CNM turned out to be three overlapping problems,
found by checking all 400 NPIs against the NPI Registry rather than only the 42 that looked
wrong. Credentials are now backfilled from NPPES (350 MD, 45 DO), and the sheet carries
`NPPES_Taxonomy`, `Taxonomy_Is_OBGYN`, `Platform`, `Platform_Excluded` and a combined
`Eligible` flag so the problem is in the data rather than in a memo.

| Reason | n | Arm |
|---|---|---|
| Primary taxonomy is outside the CMS 207V OB-GYN family | 33 | 29 PE / 4 control |
| Platform is one of the five the protocol excludes | 18 | PE only |
| Credential is still not MD or DO | 2 | PE |

**Root cause of the taxonomy cases: a classifier that failed open.**
`get_subspecialty_from_tax()` returned `"Generalist"` for any taxonomy it did not recognise,
and its caller filters *to* `"Generalist"`. So the filter meant to retain generalist OB-GYNs
excluded the four OB-GYN subspecialties exactly as intended, and admitted every specialty
outside obstetrics and gynecology entirely — urologists, pediatricians, emergency physicians,
a radiologist, a dermatologist, a thoracic surgeon, a neurologist, a colorectal surgeon, a
midwife. It inverted its own purpose for everything it did not recognise. The family test is
now positive: a taxonomy must be inside 207V to earn any OB-GYN label, and `Unknown` and
`Not OB-GYN` are distinct from `Generalist` so neither survives the filter.

Four OB-GYN **subspecialists** also reached the frame (three FPMRS, one gynecologic
oncologist) through the same non-pool path. They are obstetrics and gynecology, so the
eligibility rule retains them; the count is pinned by a test so a change is visible. The
platform cases are US Fertility (6), IVI RMA Global (5), Kindbody (5) and OB Hospitalist
Group (2) — fertility clinics and an inpatient hospitalist group, none of which schedules a
routine new-patient OB/GYN visit.

Eligible clinicians: **159 of 200 PE, 196 of 200 control. 156 of 200 pairs have both members
eligible.** That imbalance is the danger: an office that does not provide the service will
refuse or redirect, and concentrated 10-to-1 in the PE arm it will read as reduced access at
private-equity practices. It biases the primary outcome in the direction the study is looking.

**Root cause, corrected 2026-08-24: the cohort came from a different matching run.** An earlier
version of this section said 173 clinicians "bypassed the stage that applies the exclusion".
That was wrong, and the lineage pass in [`docs/MATCHING_LINEAGE.md`](docs/MATCHING_LINEAGE.md)
establishes what actually happened. Two matching runs exist. The fielded cohort comes from a
511-pair run preserved in `pe_obgyn_study_database_with_churn.csv`, which matches all 200
fielded pairs by label *and membership*. `pe_obgyn_matched_calling_list.csv` is a **different**
459-pair run that reuses the same `pair_N` labels for different clinicians — only 6 of 182
shared labels agree, so that column is not a join key between artifacts.

The 511-pair run **did not apply the platform exclusion**: 23 excluded-platform clinicians
carry a pair group in it, 18 of whom reached the fielded frame. The 459-pair run applied it
completely (0). The caliper was enforced in the 459-pair run — 0 of 459 pairs at or beyond 10
miles, maximum 9.976 — but in the fielded run 2 of the 88 testable pairs exceed it and 112
pairs cannot be tested at all.

That is a documented protocol rule demonstrably not applied, which is the one condition that
constitutes grounds to reconsider the pair assignments. **Nothing has been changed**; the
frame, pairs, numbering, caller materials and REDCap are untouched pending that decision.

**Resolved by pre-specification, before any call.** `SAP.lock` was amended 2026-08-24 to add
`analytic_population`: the primary analyses run on the 157 pairs whose members are both
eligible, with `sensitivity_6` reporting all 200 pairs beside it and `sensitivity_7`
restricting on taxonomy alone. The amendment is recorded in the file's amendments block and
the hash regenerated. It narrows the population and touches no formula, family, estimand or
alpha, and it was made on 2026-08-24, before any call was placed, so it cannot have been chosen
to favour a result. The frame is called as fielded; the estimand refers to the population it was always
meant to refer to.

**Two phone numbers were corrupt upstream — now fixed.** Records 42 (Dr. Julia Cooper, South
Miami FL) and 360 (Dr. Marc Siegel, Somers Point NJ) carried area codes beginning with 0. The
NPI Registry itself serves `056-651-1333` and `099-268-3536` for these NPIs; in both cases the
true number is those digits rotated one place, corroborated by a second database and by the
area code matching the city. Corrected to `(305) 665-1133` and `(609) 926-8353` in the calling
sheets and the REDCap dropdown; the `NPPES Phone` columns were left untouched as the faithful
record of what the registry returned. A rotation that happens to yield a *plausible* area code,
on a clinician with no second phone source, would not be detectable here.

**The mysterycall gazetteer build used to construct the cohort no longer exists.** Re-resolving
through the current build reproduces 82.2% of persisted coordinates, max discrepancy 54
degrees. The coordinate set the 10-mile caliper actually used is therefore frozen and hashed
in [`inst/frozen/`](inst/frozen/) and treated as immutable.

## Repository layout

```
R/                    analysis_gates.R (blocking gates), pe_helpers.R
tests/                58 testthat files; BLOCKING lists the subset that must pass
inst/frozen/          immutable geo reference for the fielded cohort + PROVENANCE.md
docs/                 audits and appendices, incl. APPENDIX_REDCAP_MIGRATION.md and _QC.md
manuscript/           COMIRB protocol, Green Journal drafts, references, figure scripts
figures/              study figures and the three README design figures
hooks/                pre-commit runs the full blocking set locally
scratch/              audit and exploration scripts
recovery/             migration packages (gitignored in full -- unblinded)
outputs/              QC findings and GUI exports (gitignored -- study data)
SAP.lock              the frozen analysis plan; changing it changes the study
```

## Reproducing

```bash
pip install -r requirements.txt        # pandas, requests, beautifulsoup4, websocket-client, duckdb
python make_readme_figures.py          # rebuild figures 1, 2, 6 and 7 (matplotlib)
Rscript make_balance_figure.R          # rebuild figure 3, covariate balance (ggplot2)
Rscript tests/run_blocking.R           # blocking gates, needs the local data
Rscript tests/run_blocking.R --no-data # the data-independent subset CI runs
Rscript dry_run_analysis.R --rehearsal # SYNTHETIC end-to-end rehearsal in a temp copy
```

The rehearsal writes a SYNTHETIC REDCap export through the real slot crosswalk, runs the real
import (`build_study_database_from_redcap.R`, whose input paths can be overridden by
`PE_REDCAP_EXPORT` and related environment variables), renders the unmodified
`primary_analysis.Rmd` (md5-checked) and the manuscript, and copies outputs, all prefixed
`SYNTHETIC_`, to `rehearsal/output/` (gitignored). It needs the gitignored
`control_org_classification.csv`, `pe_obgyn_providers_active.csv` and
`pe_obgyn_study_database.csv`. The production import is `Rscript build_study_database_from_redcap.R`
with the raw REDCap export at its default path; it writes an import report beside its output.

R scripts depend on `mysterycall`, `readr`, `dplyr`, `tidyr`, `stringr`, `readxl`, `ggplot2`,
`MASS`, `simr`, `testthat`, `httr` and `digest`. The CMS NPI Registry API is public and needs no key.

**Not reproducible from a clean checkout.** Bulk and derived data (provider rosters, scraped
HTML, the study database) are gitignored — they regenerate from the scripts, and some derive
from licensed sources (PitchBook) or contain provider data that should not be redistributed.
Track A additionally requires an authenticated PitchBook session. The frozen geo reference in
`inst/frozen/` cannot be regenerated at all.

### Optional local enrichment

`match_all_providers.py` adds columns when these are present and silently falls back to `N/A`:
a local DuckDB database, an ABOG subspecialty crosswalk CSV, and an R script for name-based
gender inference. Paths are hardcoded — adjust for your machine.

## Supplementary appendices

| Appendix | Subject |
|---|---|
| [S1](manuscript/appendix_power.md) | Statistical power |
| [S2](manuscript/appendix_data_provenance.md) | Covariate provenance, reconstruction, and observational independence |
| [S3](manuscript/appendix_comparator_validation.md) | Comparator validation against Medicare enrollment records |
| [S4](manuscript/appendix_analytic_provenance.md) | Analytic output provenance and model diagnostics |
| [Certification](docs/APPENDIX_STATISTICAL_ANALYSIS_PLAN_CERTIFICATION.md) | Certification of the statistical analysis plan: amendments, chronology, SYNTHETIC rehearsal evidence, roster quantities, open items |
| [mysterycall 1.7.1 and housekeeping](docs/APPENDIX_MYSTERYCALL_1_7_1_AND_POST_FREEZE_HOUSEKEEPING.md) | Power curve identical under mysterycall 1.7.0 and 1.7.1; the provenance sidecar is tracked; the frozen geographic reference is recovered and kept outside git |

## Changelog

[`NEWS.md`](NEWS.md) for highlights, [`CHANGELOG.md`](CHANGELOG.md) for the detailed log.
Dates are absolute; entries are grouped by date rather than semantic version.

## Citation

Muffly T, Gatson T. *Private vs. Public: Does Equity Ownership Influence OB/GYN Appointment
Wait Times?* University of Colorado / Denver Health. COMIRB exempt. Repository:
<https://github.com/mufflyt/private_equity>

Licensed [MIT](LICENSE) — analysis code only. The [`redcap/`](redcap/) directory and
`pe_obgyn_final_calling_sheet_200_dedup.csv` carry provider data and are restricted to the
study team regardless of the code license; see their notes in [`.gitignore`](.gitignore).
