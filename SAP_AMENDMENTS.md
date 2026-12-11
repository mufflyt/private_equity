# Amendments to the statistical analysis plan

`SAP.lock` is hash-locked and is not edited here. Each entry below was a proposed change that
alters or adds to a pre-specified analysis; on approval it was copied into the amendments block
of `SAP.lock` and the file was re-hashed with
`Rscript -e 'source("R/analysis_gates.R"); sap_write_hash()'`.

All entries below were approved by the PI on 2026-12-11. They were specified after data
collection was complete and before any outcome analysis by exposure was performed (see the
Erratum and the Chronology at the end of this file). The 2026-08 plan elements recorded in
`SAP.lock` remain prespecified.

PI attestation (2026-12-11, corrected by amendment 19; it replaces the earlier confirmation
quoted under the Erratum): "Data collection was complete (2026-12-03) and pooled data-quality summaries of outcome fields existed when the amendments of 2026-12-10 and 2026-12-11 were approved. At that time no one on the study team had seen any outcome compared by ownership (private equity versus independent) or by payer, and no outcome model had been run." Each
amendment carries it as `amendment_<n>_pi_confirmation` in `SAP.lock`.

Format: date | section | change | reason | status.

## 2026-12-10 | covariate handling | median fill of svi_z
Status: approved by PI 2026-12-11.
Change: `primary_analysis.Rmd` fills missing `CDC_SVI_real` with the sample median before
standardising to `svi_z`. The plan does not name an imputation. Five clinicians in the fielded
frame lack `CDC_SVI_real`. sensitivity_5 (complete case) now filters on the raw SVI, so it drops
those clinicians instead of dropping nothing.
Reason: the fill was undeclared and made sensitivity_5 a no-op.

## 2026-12-10 | sensitivity analyses | every sensitivity fitted for both primaries
Status: approved by PI 2026-12-11.
Change: sensitivities 1 to 7 are fitted for the obtainment primary (`pe`, Medicaid calls) as well
as the wait-time primary (`pe:medicaid`). sensitivity_6's wording ("repeat the primary analyses")
already implies this; the code fitted only the wait-time model.

## 2026-12-10 | sensitivity analyses | sensitivity_8, large-organisation controls
Status: approved by PI 2026-12-11.
Change: refit both primaries excluding pairs whose control has a resolved organisation size above
10 members (the flag in `build_control_org_classification.R`). Eligibility is unchanged.
Reason: the control arm is non-PE, not independent: hospital-system settings were never excluded.
Requires `org_size_resolved` in the fielded file; the analysis skips with a message otherwise.

## 2026-12-10 | sensitivity analyses | sensitivity_9, practice size and RUCA
Status: approved by PI 2026-12-11.
Change: refit both primaries adding `log(practice_size)` (clinicians_per_phone) and `factor(ruca)`.
Requires a `RUCA` column in the fielded file, which does not exist yet; the analysis skips with
a message until it does.

## 2026-12-10 | sensitivity analyses | sensitivity_10, PE platform clustering
Status: approved by PI 2026-12-11.
Change: for both primaries, leave-one-platform-out refits and a platform-level cluster bootstrap
(200 resamples, percentile interval). Each pair takes its PE member's platform.
Reason: 12 platforms, two of which hold 102 of 200 PE clinicians; no model treats platform as a
cluster.

## 2026-12-10 | unconditional access | horizon unit and interval
Status: approved by PI 2026-12-11.
Change: the estimand `access_unconditional_*` is now computed (PE minus non-PE cumulative access
at the horizon, Medicaid calls) with a 95% percentile interval from 2000 resamples of matched
pairs. `access_unconditional_horizon = 90` carries no unit in the plan. The code reads it as 90
BUSINESS days, because the outcome is `business_days_until_appointment`.
Decision (PI, 2026-12-11): the horizon is 90 BUSINESS days. The code already applies it to
`business_days` (derived from `business_days_until_appointment`), so nothing is recomputed.

## 2026-12-10 | secondary results | commercial-arm ownership contrast
Status: approved by PI 2026-12-11.
Change: the commercial-arm p-value in the Abstract is the `pe` main effect of the secondary
obtainment model (medicaid = 0). The plan names no such key. It is recorded as a secondary,
exploratory result, computed from the model object, never as a pre-specified test.

## 2026-12-10 | multiplicity | Holm adjustment across the two primary outcomes
Status: approved by PI 2026-12-11.
The plan has two primary outcomes (obtainment, wait time), each at alpha 0.05, and says nothing
about multiplicity. Options:
1. Report both unadjusted, with a statement that each primary is tested at 0.05 and the
   family-wise error rate is not controlled.
2. Holm adjustment across the two primaries.
3. Designate one outcome as the single primary; the other becomes key secondary.
Decision (PI, 2026-12-11): option 2. The two primary p-values (obtainment `pe` among Medicaid
calls; wait time `pe:medicaid`) are Holm-adjusted as a family of two, `p.adjust(c(p_obtain,
p_wait), "holm")`, by `holm_primaries()` in `R/pe_review_helpers.R`. Each adjusted p is reported
next to its raw p and judged at alpha 0.05. Secondary, sensitivity and exploratory results are
not adjusted.

## 2026-12-11 | shared settings | ci_level = 0.95
Status: approved by PI 2026-12-11.
Change: `ci_level = 0.95` in `SAP.lock`. A clarification consistent with alpha 0.05, not a change.
Reason: no approved document stated the confidence level.
PI attestation: see the corrected PI attestation (2026-12-11, amendment 19) at the top of this file.

## 2026-12-11 | adjusted cell means | conditional means, computed with emmeans
Status: approved by PI 2026-12-11.
Change: the adjusted cell means are conditional estimated marginal means (random effects at
zero, `svi_z` at its sample mean, response scale), for the four pe-by-medicaid cells of the
wait-time primary and the secondary obtainment model, and the absolute obtainment difference is
PE minus independent among Medicaid calls with a delta-method interval at `ci_level`. Computed by
`pe_cell_means()` and `pe_absolute_difference()` (emmeans) in place of
`mysterycall_marginal_effects()`. Keys: `cell_means_*`, `absolute_difference_*`.
Reason: mysterycall 1.7.0's `mysterycall_marginal_effects()` refuses glmmTMB fits, so the
analysis could not complete; the plan did not define the adjusted means. No model, estimand or
denominator changes.
PI attestation: see the corrected PI attestation (2026-12-11, amendment 19) at the top of this file.

## 2026-12-11 | sensitivity analyses | RUCA coding for sensitivity_9
Status: approved by PI 2026-12-11.
Change: `RUCA` in sensitivity_9 is the USDA ERS 2020 tract-level primary RUCA code
(`data/covariates/ruca_tract.csv`, joined on `SVI_tract_fips`, same 2020 tract vintage) collapsed
to four categories: metropolitan (1-3), micropolitan (4-6), small town (7-9), rural (10).
`factor(ruca)` is on those categories. Code 99 or an unmatched tract is missing; the registered
subset already drops missing. Keys: `ruca_source`, `ruca_coding`, `ruca_missing_rule`.
Reason: the plan named `factor(ruca)` without a source, vintage or coding.
PI attestation: see the corrected PI attestation (2026-12-11, amendment 19) at the top of this file.

## 2026-12-11 | sensitivity analyses | sensitivity_8 unchanged, sample size reported
Status: approved by PI 2026-12-11.
Change: none to the analysis; the threshold stays at 10 members. On the roster it leaves 36 of
the 156 analysed pairs, and that sample size is reported with the result. Key:
`sensitivity_reporting`.
Reason: the small remaining sample must be visible, not hidden.
PI attestation: see the corrected PI attestation (2026-12-11, amendment 19) at the top of this file.

## 2026-12-11 | exposure timing | source, platform-level fill, refusal rule
Status: approved by PI 2026-12-11.
Change: `check_exposure_timing()` reads `Acquisition Year` from `pe_obgyn_providers_active.csv`
(all 200 PE roster clinicians are in it). A clinician with no year takes the year of its
`Platform/Practice` when that platform has exactly one distinct year in the file; the fill is a
flagged derived value (`year_source = platform`) and the source file is not modified. A
multi-year platform is not filled. A clinician still without a year is listed by NPI as exposure
timing unknown, reported, and kept. Only a documented acquisition after the call is refused;
controls are unaffected. Keys: `exposure_timing_*`.
Reason: the matching database the check read lacked the column and 30 PE roster clinicians.
PI attestation: see the corrected PI attestation (2026-12-11, amendment 19) at the top of this file.

## 2026-12-11 | analytic population | excluded calls handled by one explicit step
Status: approved by PI 2026-12-11.
Change: calls with valid, previously approved exclusion codes (outside the include set of
`mysterycall_prepare_calls()`) may have a missing outcome; `gate_outcome_inputs()` allows them and
refuses a missing outcome on an included call, and refuses an excluded call that carries an
outcome. `apply_call_exclusions()` removes the excluded calls once, before every model,
sensitivity analysis and denominator table, and reports them by code, arm and payer; the import
report carries the same table. The definition eligible = non-excluded rows is unchanged; this
makes it explicit. Key: `call_exclusion_rule`.
PI attestation: see the corrected PI attestation (2026-12-11, amendment 19) at the top of this file.

## Erratum, 2026-12-11 (amendment 19): chronology of amendments relative to data collection

This corrects an inaccurate provenance claim. It changes no method: every formula, family,
estimand, subset, multiplicity rule, horizon, confidence level, cell-means definition, RUCA coding,
exposure-timing rule, exclusion rule and sensitivity registration in `SAP.lock` is unchanged.

What was wrong. Until this erratum, this file, `SAP.lock` and the manuscript sources stated that
the December 2026 amendments were made "before any outcome data existed" (here: "All entries were
written before any call outcome existed (pe_obgyn_fielded_call_outcomes.csv is not yet built)",
written 2026-12-10). Every amendment carried the PI confirmation sentence given on 2026-12-11:
"confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome (obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment was approved." The `outcome_data_absent_evidence` values cited only
that `pe_obgyn_fielded_call_outcomes.csv` had never been committed, which shows that one file name
was never committed and nothing more.

What the repository record shows. Data collection was complete in REDCap on 2026-12-03 (README,
2026-12-03). Pooled outcome processing in quality assurance began 2026-12-02 (CHANGELOG commits
7493946 and 5d6ca00, 2026-12-02). A raw REDCap export file was created on a study computer on
2026-12-06.

Corrected PI attestation (2026-12-11): "Data collection was complete (2026-12-03) and pooled data-quality summaries of outcome fields existed when the amendments of 2026-12-10 and 2026-12-11 were approved. At that time no one on the study team had seen any outcome compared by ownership (private equity versus independent) or by payer, and no outcome model had been run."

PI wording decision: the December amendments are described as specified after data collection
was complete and before any outcome analysis by exposure was performed. They are not described
as pre-outcome and not as post hoc. The 2026-08 plan elements remain labelled prespecified.

## Chronology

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
