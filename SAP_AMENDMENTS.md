# Proposed amendments to the statistical analysis plan

`SAP.lock` is hash-locked and is not edited here. Each entry below is a proposed change that
alters or adds to a pre-specified analysis. None takes effect in the plan until the PI approves
it; on approval, copy the entry into the amendments block of `SAP.lock` and re-hash with
`Rscript -e 'source("R/analysis_gates.R"); sap_write_hash()'`. All entries were written before
any call outcome existed (pe_obgyn_fielded_call_outcomes.csv is not yet built).

Format: date | section | change | reason | status.

## 2026-12-10 | covariate handling | median fill of svi_z
Status: proposed, pending PI approval.
Change: `primary_analysis.Rmd` fills missing `CDC_SVI_real` with the sample median before
standardising to `svi_z`. The plan does not name an imputation. Five clinicians in the fielded
frame lack `CDC_SVI_real`. sensitivity_5 (complete case) now filters on the raw SVI, so it drops
those clinicians instead of dropping nothing.
Reason: the fill was undeclared and made sensitivity_5 a no-op.

## 2026-12-10 | sensitivity analyses | every sensitivity fitted for both primaries
Status: proposed, pending PI approval.
Change: sensitivities 1 to 7 are fitted for the obtainment primary (`pe`, Medicaid calls) as well
as the wait-time primary (`pe:medicaid`). sensitivity_6's wording ("repeat the primary analyses")
already implies this; the code fitted only the wait-time model.

## 2026-12-10 | sensitivity analyses | sensitivity_8, large-organisation controls
Status: proposed, pending PI approval.
Change: refit both primaries excluding pairs whose control has a resolved organisation size above
10 members (the flag in `build_control_org_classification.R`). Eligibility is unchanged.
Reason: the control arm is non-PE, not independent: hospital-system settings were never excluded.
Requires `org_size_resolved` in the fielded file; the analysis skips with a message otherwise.

## 2026-12-10 | sensitivity analyses | sensitivity_9, practice size and RUCA
Status: proposed, pending PI approval.
Change: refit both primaries adding `log(practice_size)` (clinicians_per_phone) and `factor(ruca)`.
Requires a `RUCA` column in the fielded file, which does not exist yet; the analysis skips with
a message until it does.

## 2026-12-10 | sensitivity analyses | sensitivity_10, PE platform clustering
Status: proposed, pending PI approval.
Change: for both primaries, leave-one-platform-out refits and a platform-level cluster bootstrap
(200 resamples, percentile interval). Each pair takes its PE member's platform.
Reason: 12 platforms, two of which hold 102 of 200 PE clinicians; no model treats platform as a
cluster.

## 2026-12-10 | unconditional access | horizon unit and interval
Status: proposed, pending PI approval.
Change: the estimand `access_unconditional_*` is now computed (PE minus non-PE cumulative access
at the horizon, Medicaid calls) with a 95% percentile interval from 2000 resamples of matched
pairs. `access_unconditional_horizon = 90` carries no unit in the plan. The code reads it as 90
BUSINESS days, because the outcome is `business_days_until_appointment`. FLAG: the PI should
confirm business rather than calendar days.

## 2026-12-10 | secondary results | commercial-arm ownership contrast
Status: proposed, pending PI approval.
Change: the commercial-arm p-value in the Abstract is the `pe` main effect of the secondary
obtainment model (medicaid = 0). The plan names no such key. It is recorded as a secondary,
exploratory result, computed from the model object, never as a pre-specified test.

## 2026-12-10 | Multiplicity across the two primary outcomes: DECISION NEEDED
Status: proposed, pending PI approval. No correction has been chosen.
The plan has two primary outcomes (obtainment, wait time), each at alpha 0.05, and says nothing
about multiplicity. Options:
1. Report both unadjusted, with a statement that each primary is tested at 0.05 and the
   family-wise error rate is not controlled.
2. Holm adjustment across the two primaries.
3. Designate one outcome as the single primary; the other becomes key secondary.
The manuscript carries a Limitations placeholder until this is decided.
