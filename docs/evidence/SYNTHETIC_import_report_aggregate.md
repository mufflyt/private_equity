# SYNTHETIC import report (aggregate tables only)

SYNTHETIC - NOT RESEARCH FINDINGS. Produced by `build_study_database_from_redcap.R` running on
a SYNTHETIC REDCap export (800 records keyed through the real slot crosswalk) and the real
approved roster, during the rehearsal of 2026-12-11. Only aggregate tables are reproduced here;
the clinician-level output and the unmatched-key examples are not. Rows marked "synthetic" in
the source column depend on the invented outcomes; the others describe the real roster.

## Joins

| Join | Rows in | Rows out | Right rows | Unmatched keys | Source of the counts |
|---|---|---|---|---|---|
| raw export x crosswalk (record_id) | 800 | 800 | 800 | 0 | synthetic export, real crosswalk |
| obtainment (record_id) | 800 | 800 | 800 | 0 | synthetic |
| wait time (record_id) | 800 | 800 | 511 | 289 | synthetic (calls without an appointment) |
| roster covariates (NPI) | 800 | 800 | 400 | 0 | real roster |
| org_size_resolved (NPI) | 800 | 800 | 20111 | 200 | real; the 200 unmatched NPIs are the PE arm, which the organisation file does not cover by design |
| RUCA (SVI_tract_fips) | 800 | 800 | 319 | 0 | real roster tracts, USDA ERS 2020 |

## Covariate missingness by arm (real roster, clinicians)

| Covariate | Missing PE | Missing Non-PE |
|---|---|---|
| Platform | 0 of 200 | 200 of 200 (controls have no platform, by design) |
| clinicians_per_phone | 0 of 200 | 0 of 200 |
| org_size_resolved | 200 of 200 (by design) | 27 of 200 |
| RUCA | 0 of 200 | 0 of 200 |
| CDC_SVI_real | 3 of 200 | 2 of 200 |

## RUCA categories (real roster, clinicians)

| Category | PE | Non-PE |
|---|---|---|
| metropolitan | 197 | 195 |
| micropolitan | 2 | 5 |
| small town | 0 | 0 |
| rural | 1 | 0 |

Among the 312 clinicians of the 156 analysed pairs: 306 metropolitan, 6 micropolitan.

## Duplicate identifiers

Duplicated record_id: 0. Duplicated NPI x payer: 0.
