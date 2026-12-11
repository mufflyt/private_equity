# Amendments to the statistical analysis plan

`SAP.lock` is hash-locked and is not edited here. Each entry below is a proposed change that
alters or adds to a pre-specified analysis. None takes effect in the plan until the PI approves
it; on approval, copy the entry into the amendments block of `SAP.lock` and re-hash with
`Rscript -e 'source("R/analysis_gates.R"); sap_write_hash()'`. All entries were written before
any call outcome existed (pe_obgyn_fielded_call_outcomes.csv is not yet built).

All entries below were approved by the PI on 2026-12-11 and copied into the amendments block
of `SAP.lock`, which was then re-hashed.

PI confirmation (2026-12-11), applying to every entry below and to the 2026-08-24 amendments
recorded in `SAP.lock`: confirmed by PI 2026-12-11: no study-team member had seen any fielded
call outcome (obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when
this amendment was approved. Each amendment carries this as `amendment_<n>_pi_confirmation` in
`SAP.lock`.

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
PI confirmation: confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome
(obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment
was approved.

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
PI confirmation: confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome
(obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment
was approved.

## 2026-12-11 | sensitivity analyses | RUCA coding for sensitivity_9
Status: approved by PI 2026-12-11.
Change: `RUCA` in sensitivity_9 is the USDA ERS 2020 tract-level primary RUCA code
(`data/covariates/ruca_tract.csv`, joined on `SVI_tract_fips`, same 2020 tract vintage) collapsed
to four categories: metropolitan (1-3), micropolitan (4-6), small town (7-9), rural (10).
`factor(ruca)` is on those categories. Code 99 or an unmatched tract is missing; the registered
subset already drops missing. Keys: `ruca_source`, `ruca_coding`, `ruca_missing_rule`.
Reason: the plan named `factor(ruca)` without a source, vintage or coding.
PI confirmation: confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome
(obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment
was approved.

## 2026-12-11 | sensitivity analyses | sensitivity_8 unchanged, sample size reported
Status: approved by PI 2026-12-11.
Change: none to the analysis; the threshold stays at 10 members. On the roster it leaves 36 of
the 156 analysed pairs, and that sample size is reported with the result. Key:
`sensitivity_reporting`.
Reason: the small remaining sample must be visible, not hidden.
PI confirmation: confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome
(obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment
was approved.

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
PI confirmation: confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome
(obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment
was approved.

## 2026-12-11 | analytic population | excluded calls handled by one explicit step
Status: approved by PI 2026-12-11.
Change: calls with valid, previously approved exclusion codes (outside the include set of
`mysterycall_prepare_calls()`) may have a missing outcome; `gate_outcome_inputs()` allows them and
refuses a missing outcome on an included call, and refuses an excluded call that carries an
outcome. `apply_call_exclusions()` removes the excluded calls once, before every model,
sensitivity analysis and denominator table, and reports them by code, arm and payer; the import
report carries the same table. The definition eligible = non-excluded rows is unchanged; this
makes it explicit. Key: `call_exclusion_rule`.
PI confirmation: confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome
(obtained, wait time, refusal) in REDCap, spreadsheets, notes or conversation when this amendment
was approved.

## Chronology
Amendments in the order made, as recorded above and in `SAP.lock`: 2026-08-10 first lock;
2026-08-24 analytic population, unconditional access, taxonomy correction; 2026-12-10 entries
(SVI median fill, both primaries, sensitivity_8, sensitivity_9, sensitivity_10, access horizon,
commercial arm, multiplicity), approved by the PI 2026-12-11; 2026-12-11 ci_level, conditional
cell means and the emmeans tool, RUCA coding, sensitivity_8 sample-size reporting, exposure
timing, excluded calls.

2026-12-11 observation: a file named `redcap/redcap_raw_export_800.csv` was observed to exist in
the private_equity checkout on another study computer. It was not opened, copied, summarised or
analysed by the certification process; its contents and creation circumstances are unknown. The
PI's statement about outcome access is the dated confirmation sentence recorded with each
amendment, and nothing further is asserted here. Key: `chronology_2026_12_11_raw_export_observation`.

PI confirmations, 2026-12-11, given separately and in this order: (1) the pre-outcome
confirmation for amendments 1 to 11 (`amendment_1` to `amendment_11` in `SAP.lock`); (2) after
the raw-export file above had been observed, an explicit confirmation that the same pre-outcome
statement also holds for amendments 12 to 18 (`amendment_12` to `amendment_18`, the seven
decisions made after the first confirmation). The `pi_confirmation` sentences in `SAP.lock` for
those amendments stand as written.

PI statement, 2026-12-11: to the PI's knowledge the file is empty or a pre-fielding export and
contains no real call outcomes. This has not been verified by inspection; the file was not
opened, copied, summarised or analysed, and remains unopened until the statistical analysis plan
is frozen. (Recorded for the freeze record; the `SAP.lock` key
`chronology_2026_12_11_raw_export_observation` is unchanged.)

File metadata, 2026-12-11 (from filesystem metadata only; no file was opened):
1. `redcap/redcap_raw_export_800.csv` on the other study computer is 95,899 bytes, created and
   last modified 2026-12-06 13:34:50 local time, gitignored and never committed. Its size is
   consistent with 800 records but says nothing about whether outcome fields are filled. The PI's
   statement that it is empty or pre-fielding remains unverified by inspection.
2. In the main local checkout, `data/redcap/` holds an API pull dated 2026-09-04 16:59:
   `redcap_records_raw_2026-09-04_1659.csv` and `redcap_records_labels_2026-09-04_1659.csv` are
   2 bytes each (no records returned at that time), alongside a metadata file and a project-info
   file. These were not opened, and the directory was not linked into the certification worktree.

The file's existence on 2026-12-06, before the 2026-12-11 amendments, does not by itself establish that any investigator had access to or knowledge of call outcomes. The PI's dated confirmations are recorded separately above as the PI's own statements.
