# Certification of the statistical analysis plan

Supplementary appendix, 2026-12-11. It records what was certified when the statistical analysis
plan was frozen (tag `sap-freeze-2026-12-11` on f23ba94), the erratum of the same day, the
evidence from a SYNTHETIC end-to-end rehearsal, and what remains open. Every number from the
rehearsal is SYNTHETIC - NOT RESEARCH FINDINGS: it comes from invented call outcomes and says
nothing about the study's results. No outcome model has been run on study data.

## 1. Purpose

The statistical analysis plan (`SAP.lock`) names the models, estimands, multiplicity rule and
sensitivity analyses, and the analysis refuses to run a model the plan does not name. This
appendix documents how the December 2026 amendments were made executable, gated and rehearsed,
so that a reader can check the plan against the code without trusting either.

## 2. What was certified, and what was not

Certified (plan approval): the frozen plan in `SAP.lock` and the code that enforces it.
Specifically, every methodology key is machine-readable and hash-locked; every amendment carries
a dated record and the PI's attestation; the freeze check (`sap_freeze_ready()`) passes; the
gates listed in the README refuse the defects they name; and the whole pipeline (REDCap export,
import, analysis file, manuscript) ran end to end on SYNTHETIC data with the analysis file
byte-identical to production.

Not certified (production-data readiness): the real outcomes file has not been built or analysed
in this repository, and the open items in section 10 remain open. The certification says the
plan is fixed and executable, not that the study's data are ready for the analysis.

The December amendments were specified after data collection was complete and before any
outcome analysis by exposure was performed. The 2026-08 plan elements are prespecified.

## 3. Amendments

| No. | Date | Section | Decision |
|---|---|---|---|
| 1 | 2026-08-24 | analytic population | primary analyses restricted to pairs with both members eligible; sensitivity_6 and sensitivity_7 added |
| 2 | 2026-08-24 | unconditional access | the unconditional access analysis named in the plan |
| 3 | 2026-08-24 | analytic population | taxonomy test on the primary taxonomy code (157 to 156 pairs) |
| 4 | 2026-12-10 | covariate handling | median fill of missing SVI before standardising |
| 5 | 2026-12-10 | sensitivity analyses | sensitivities 1 to 7 fitted for both primaries |
| 6 | 2026-12-10 | sensitivity analyses | sensitivity_8, large-organisation controls |
| 7 | 2026-12-10 | sensitivity analyses | sensitivity_9, practice size and RUCA |
| 8 | 2026-12-10 | sensitivity analyses | sensitivity_10, PE platform clustering |
| 9 | 2026-12-10 | unconditional access | 90 business days; 95% percentile interval, 2000 pair resamples |
| 10 | 2026-12-10 | secondary results | commercial-arm contrast reported as exploratory |
| 11 | 2026-12-10 | multiplicity | Holm across the two primary outcomes |
| 12 | 2026-12-11 | shared settings | ci_level = 0.95 |
| 13 | 2026-12-11 | adjusted cell means | conditional estimated marginal means |
| 14 | 2026-12-11 | adjusted cell means | computed with emmeans |
| 15 | 2026-12-11 | sensitivity analyses | RUCA: USDA ERS 2020, four categories |
| 16 | 2026-12-11 | sensitivity analyses | sensitivity_8 unchanged, sample size reported |
| 17 | 2026-12-11 | exposure timing | providers file, platform-level fill, refusal rule |
| 18 | 2026-12-11 | analytic population | excluded calls removed by one explicit, reported step |
| 19 | 2026-12-11 | provenance | erratum: chronology of amendments relative to data collection |

Amendments 4 to 11 were drafted on 2026-12-10 and approved by the PI on 2026-12-11. The full
text of each is in `SAP.lock` and `SAP_AMENDMENTS.md`.

## 4. Rehearsal design

`Rscript dry_run_analysis.R --rehearsal` sets `PE_ANALYSIS_MODE=rehearsal` and:

1. writes a deterministic SYNTHETIC REDCap export of 800 records keyed through the real slot
   crosswalk, with invented outcomes and a few calls excluded under approved codes, every row
   marked `synthetic = "SYNTHETIC - NOT RESEARCH FINDINGS"`;
2. copies the git-tracked project into a temporary directory and runs the real import,
   `build_study_database_from_redcap.R`, on that export and the real roster;
3. renders the unmodified `primary_analysis.Rmd`, whose md5 is checked against production before
   the render (no shim);
4. renders the manuscript from those results, and runs invalid-input variants through the same
   file.

Production mode refuses everything the rehearsal produces (a synthetic column, attribute, path or
value, a temporary or rehearsal location), and rehearsal mode refuses the production checkout.
The evidence below is from the rehearsal at commit b112e13; the analysis file, `SAP.lock` content
used by the analysis, the import script and `R/` were byte-identical at the frozen commit.

## 5. Rehearsal evidence (SYNTHETIC - NOT RESEARCH FINDINGS)

### Sensitivity analyses 1 to 9

All models: optimizer code 0, Hessian positive-definite, converged. Estimates are odds ratios
(obtainment) and incidence rate ratios (wait time). Source:
`docs/evidence/SYNTHETIC_sensitivity_evidence.csv`.

| Sensitivity | Model | Calls | Pairs | Physicians | Optimizer code | Hessian positive-definite | Estimate |
|---|---|---|---|---|---|---|---|
| sensitivity_1 | obtainment (OR, pe) | 306 | 153 | 306 | 0 | TRUE | 0.3452 |
| sensitivity_1 | wait time (IRR, pe:medicaid) | 381 | 149 | 261 | 0 | TRUE | 1.7057 |
| sensitivity_2 | obtainment (OR, pe) | 312 | 156 | 312 | 0 | TRUE | 0.3335 |
| sensitivity_2 | wait time (IRR, pe:medicaid) | 390 | 152 | 266 | 0 | TRUE | 1.7275 |
| sensitivity_3 | obtainment (OR, pe) | 296 | 148 | 296 | 0 | TRUE | 0.3482 |
| sensitivity_3 | wait time (IRR, pe:medicaid) | 370 | 144 | 252 | 0 | TRUE | 1.7267 |
| sensitivity_4 | obtainment (OR, pe) | 312 | 156 | 312 | 0 | TRUE | 0.3335 |
| sensitivity_4 | wait time (IRR, pe:medicaid) | 390 | 152 | 266 | 0 | TRUE | 1.7542 |
| sensitivity_5 | obtainment (OR, pe) | 307 | 154 | 307 | 0 | TRUE | 0.3413 |
| sensitivity_5 | wait time (IRR, pe:medicaid) | 385 | 150 | 262 | 0 | TRUE | 1.7795 |
| sensitivity_6 | obtainment (OR, pe) | 397 | 200 | 397 | 0 | TRUE | 0.3596 |
| sensitivity_6 | wait time (IRR, pe:medicaid) | 508 | 196 | 343 | 0 | TRUE | 1.7040 |
| sensitivity_7 | obtainment (OR, pe) | 58 | 29 | 58 | 0 | TRUE | 0.4131 |
| sensitivity_7 | wait time (IRR, pe:medicaid) | 74 | 29 | 49 | 0 | TRUE | 1.7762 |
| sensitivity_8 | obtainment (OR, pe) | 72 | 36 | 72 | 0 | TRUE | 0.7036 |
| sensitivity_8 | wait time (IRR, pe:medicaid) | 92 | 35 | 63 | 0 | TRUE | 1.1688 |
| sensitivity_9 | obtainment (OR, pe) | 312 | 156 | 312 | 0 | TRUE | 0.3310 |
| sensitivity_9 | wait time (IRR, pe:medicaid) | 390 | 152 | 266 | 0 | TRUE | 1.7381 |

### Sensitivity analysis 10 (PE platform clustering)

The 156 analysed pairs contain 8 platforms; the other 4 on the roster are platforms the protocol
excludes. Each primary had 8 leave-one-platform-out refits, all finite. The platform bootstrap
kept 173 of 200 resamples for obtainment and 199 of 200 for wait time. The 27 failed obtainment
resamples were each refused by the convergence gate inside the refit (reproduced with the same
seed: exactly 27), and are recorded as missing, not replaced. The stored result keeps the
denominator (`boot_ok`, `B`) beside the interval: obtainment 173 of 200, interval -1.721 to
-0.781 on the log-odds scale; wait time 199 of 200, interval 0.448 to 0.655 on the log scale.

### Holm-adjusted primary p-values

Obtainment: raw 9.903e-06, Holm 1.981e-05. Wait time: raw 0.0004342, Holm 0.0004342. Secondary
obtainment is not in the family.

### Call flow

800 call rows; 6 excluded under approved codes (codes 1, 2 and 3; one of each code in each arm,
split across the two payers); 794 eligible; 156 analysed pairs.

### Invalid inputs refused before any fit

| Variant | Refused by |
|---|---|
| duplicate call row | `gate_outcome_inputs`: duplicated call row (same NPI and payer) |
| NPI failing the checksum | `gate_outcome_inputs`: NPI fails the Luhn checksum |
| payer "Medicare" | `gate_outcome_inputs`: payer outside the approved set |
| missing outcome on an included call | `gate_outcome_inputs`: missing or non-binary outcome |

## 6. Roster quantities and their sources

Computed by `R/roster_counts.R` and asserted by `tests/testthat/test-roster-counts.R`. These are
roster quantities, kept apart from the outcome-complete analysed counts (named `analysed_*`).

| Quantity | Value | Authoritative source |
|---|---|---|
| fielded physicians | 400 | `pe_obgyn_final_calling_sheet_200_dedup.csv` |
| fielded matched pairs | 200 | same |
| planned calls | 800 (2 per physician) | `redcap/redcap_call_schedule_800.csv` |
| eligible physicians | 355 | roster `Eligible` |
| pairs with both members eligible | 156 | roster; equals `SAP.lock` `analytic_population_n_pairs` |
| pairs remaining in sensitivity_8 | 36 | roster and `control_org_classification.csv` |

## 7. Manuscript counts and their sources

| Printed count | Variable | Source |
|---|---|---|
| matched pairs fielded | `S$n_pairs` | roster (`roster_fielded_pairs`) |
| fielded clinicians | `S$n_total` | roster (`roster_fielded_physicians`) |
| PE and independent clinicians | `S$n_pe`, `S$n_indep` | roster `PE_or_Not` |
| states in the matched pool | `S$n_states` | `pe_obgyn_study_database.csv`, the whole pool |
| pairs with both members eligible | `N_ANALYSED` | `SAP.lock` `analytic_population_n_pairs` |
| Table 1 | `t1_data` | roster joined to the matching database with a checked join |
| obtainment and wait-time cells | `S$bcbs_*`, `S$med_*`, `S$gap_*` | `primary_analysis_results.rds` (analysed) |
| effect estimates, P, Holm P | `S$ob_*`, `S$wt_*`, `S$holm_*` | fitted models; `holm_primaries()` |
| sensitivity counts | `S$n_sens_*` | `SAP.lock` registry |
| power | `pw_at()` | `power_analysis_new_results.csv`, `power_censored_results.csv` |

## 8. Import report on the real roster (aggregate)

See `docs/evidence/SYNTHETIC_import_report_aggregate.md`. In brief: every join kept 800 rows;
the roster covariates and RUCA joins had no unmatched keys; the organisation-size join left the
200 PE clinicians unmatched by design. Missingness by arm: Platform 0 of 200 PE (controls have no
platform by design); clinicians_per_phone 0 and 0; org_size_resolved 27 of 200 controls; RUCA 0
and 0. RUCA categories: metropolitan 197 PE and 195 controls, micropolitan 2 and 5, rural 1 and 0.

## 9. Defects found by the rehearsal, and how each was fixed

| Defect | How it was found | Fix |
|---|---|---|
| The cell-means step called `mysterycall_marginal_effects()`, which does not accept glmmTMB fits, so the analysis could not complete on any data | the first rehearsal stopped at the cell-means chunk | `pe_cell_means()` and `pe_absolute_difference()` with emmeans, tested against a hand calculation (`docs/evidence/cell_means_reproducible_example.R`) |
| sensitivity_8 and sensitivity_9 could be skipped while being counted as attempted | review of the registry gate | the gate counts only stored, converged results; missing data stops the analysis |
| `gate_outcome_inputs()` would have refused valid excluded calls (outcome missing by design) | reading the import against the gate | excluded calls pass and are counted; one explicit step removes them |
| the exposure-timing check expected a column the matching database does not have, and that file lacked 30 PE roster clinicians | the rehearsal through the real import | source changed to `pe_obgyn_providers_active.csv` with a flagged platform-level fill |
| Table 1 and the fielded counts read the 1397-row matching database | the rehearsal's manuscript render | counts read the roster; Table 1 is the roster joined with a checked join |

### Chronology (verbatim from SAP_AMENDMENTS.md)

The single account of the plan's history, in date order.

1. 2026-08-10: the statistical analysis plan is first locked (`SAP.lock` version 2026-08-10).
2. 2026-08-24: amendments for the analytic population, the unconditional access analysis and the
   taxonomy correction, each recorded in its own text as made before any call was placed.
3. Data collection: calls are placed and recorded in REDCap.
4. 2026-12-02: pooled data-quality processing of outcome fields in quality assurance (CHANGELOG
   commits 7493946, 5d6ca00).
5. 2026-12-03: data collection complete in REDCap.
6. 2026-12-06: a file named `redcap/redcap_raw_export_800.csv` is created on another study
   computer (filesystem metadata: 95,899 bytes, created and last modified 2026-12-06 13:34:50 local
   time, gitignored and never committed). Its size is consistent with 800 records but says nothing
   about whether outcome fields are filled. It was not opened, copied, summarised or analysed by
   the certification process. In the main local checkout, `data/redcap/` holds an API pull dated
   2026-09-04 16:59 whose two record files are 2 bytes each (no records returned at that time);
   those files were not opened either.
7. 2026-12-10 and 2026-12-11: the amendments above are drafted (2026-12-10) and approved by the PI
   (2026-12-11): SVI median fill, both primaries, sensitivity_8, sensitivity_9, sensitivity_10,
   access horizon, commercial arm, multiplicity, then ci_level, conditional cell means with
   emmeans, RUCA coding, sensitivity_8 sample-size reporting, exposure timing, excluded calls.
8. 2026-12-11, first PI confirmations (SUPERSEDED by item 10): given separately and in this
   order, for amendments 1 to 11 and then, after the raw-export file had been observed, for
   amendments 12 to 18, each in the words "confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome (obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment was approved." On the same day the PI stated
   about the raw-export file: "to the PI's knowledge the file is empty or a pre-fielding export
   and contains no real call outcomes", not verified by inspection; the file remains unopened.
9. 2026-12-11: the statistical analysis plan is frozen at commit f23ba94 (tag
   `sap-freeze-2026-12-11`, which stays in place).
10. 2026-12-11: this erratum (amendment 19, `SAP.lock` version 2026-12-11-e1) with the corrected
    PI attestation quoted above.

Tracked outcome tabulations that predate the December amendments:

- `CHANGELOG.md` lines 96-100 (commit 7493946, 2026-12-02): 456 appointment dates decoded from
  the call sheet's Notes column; agreement with REDCap `appdate` in 112 of 117 overlapping cases.
- `CHANGELOG.md` lines 114-116 (commit 7493946, 2026-12-02): "176 complete matched pairs"
  versus a strict count of 137 pairs with both clinicians contributing.
- `CHANGELOG.md` lines 164-166 (commit 5d6ca00, 2026-12-02): business and calendar days agreed
  on 48 of 578 encounters; calendar days exceeded business days by 13.3 days on average (median
  35 versus 24).
- `CHANGELOG.md` lines 11-17 (commit 9dd518f, 2026-12-07): record counts of 279 hand-entered
  and 525 imported records, 804 in total.
- `R/redcap_reconcile.R` lines 101-125 (commit 1008125, 2026-12-02): code-concordance counts in
  comments, pooled (appointment made 120/125, refused 71/74, excluded 66/71) and partial counts by
  insurance type from a subset of rows (BCBS 86/88; Medicaid with appointment 55/60; Medicaid
  excluded 42/48); none by practice ownership.

No tracked file summarises any outcome by practice ownership.

The file's existence on 2026-12-06, before the 2026-12-11 amendments, does not by itself establish that any investigator had access to or knowledge of call outcomes. The PI's dated confirmations are recorded separately above as the PI's own statements.

## 10. Open publication-readiness items

- REDCap instrument findings: `calldate1`, `calldate2` and `appdate` accept any date (README,
  Known issues; `test-redcap-instrument.R`).
- Fielded-frame eligibility findings B and C (`docs/MATCHING_LINEAGE.md`): the geographic input
  is explained but not reproducible (B), and the matching run that produced the fielded frame did
  not apply the platform exclusion (C; `test-fielded-frame-eligibility.R` is advisory).
- Table 1: 137 of the 400 fielded clinicians have no matching-database record, so their gender,
  years in practice and Open Payments years are Unknown.
- Figure 3: `manuscript/strobe_diagram.R` stops on the unresolved "De-clustered (1/Office)" stage.
- One file the tests need is kept outside git: `inst/frozen/geo_reference_fielded_cohort.csv`
  (custody and retrieval in `inst/frozen/PROVENANCE.md`). The other file formerly listed here,
  `pe_obgyn_study_database.provenance.txt`, has been tracked since pull request #51. See
  `docs/APPENDIX_MYSTERYCALL_1_7_1_AND_POST_FREEZE_HOUSEKEEPING.md`.
- `manuscript/generate_figures.R` still labels the two SIMULATED placeholder figures "No calls
  have been placed; no outcome data exists."
