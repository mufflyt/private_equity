# Release freeze, 2026-12-12

The state of the study repository when development stopped: who can see it, what is frozen,
which environment it was verified in, and whether the REDCap import is ready. Current and
authoritative. `docs/INDEX.md` says which other documents are current and which are historical.

## 1. Confidentiality

> **Update, 2026-12-13: the repository is public again, by the principal investigator's decision.**
> Reasons given: private-equity ownership of a practice is public information, so the ownership
> labels are not confidential and are not a matter for the IRB; and a private repository could
> not run continuous integration on this account. Data collection was complete (2026-12-03)
> before either change, so the record-id crosswalk no longer bears on caller blinding. The
> history below is kept as the record of what happened on 2026-12-12. No outcome data, raw
> export or caller identity is in the repository, and none may be added.

**The repository was made private on 2026-12-12.** It had been public. Its own `.gitignore`
comments describe it as private and single-owner, and on that assumption it tracks files
restricted to the study team.

Identity when changed: `mufflyt/private_equity`, not a fork, default branch `main`, created
2026-07-05, MIT licence, one collaborator (the owner).

| Consequence of the change | Finding |
|---|---|
| GitHub Pages | none published; nothing to unpublish |
| Forks | 0; nothing detached |
| Stars and watchers | 0 |
| Collaborators | owner only; no access lost |
| Continuous integration | still runs; a private repository draws on the account's Actions minutes (a run is about 4 minutes). The three packages CI installs from GitHub are public, so it needs no token |
| Branch protection | none was configured |
| History and tags | unchanged; `sap-freeze-2026-12-11` and `sap-freeze-2026-12-11-e1` verified on the remote afterwards |

**Historical public exposure.** Changing visibility stops new access. It does not establish
that earlier exposure has been undone: anyone who cloned or downloaded the repository keeps what
they took, and third-party caches or archives may hold copies. History has not been rewritten.

| File | Restricted content | Tracked since |
|---|---|---|
| `pe_obgyn_final_calling_sheet_200_dedup.csv` | the fielded roster with the ownership label (`PE_or_Not`), pair assignment and platform | 2026-08-24 (3e3bf20) |
| `redcap/redcap_slot_crosswalk_400.csv` | blinded record id to clinician, with ownership and pair | 2026-08-24 (c18220c) |
| `redcap/redcap_import_ownership_pair.csv` | record id, ownership, pair | 2026-08-24 (c18220c) |
| `redcap/obsolete/OBSOLETE_DO_NOT_USE_*` | an earlier dictionary that leaked ownership, and old ids | 2026-08-24 (c18220c) |
| `redcap/pe_mystery_caller_call_sheet_400.csv`, `redcap_call_schedule_800.csv`, `redcap_import_ready_200.csv`, `Taylor_PE_Call_Tracker_400_Physicians.xlsx` | the calling sheets and schedule | 2026-08-24 (c18220c) |
| `pe_obgyn_final_calling_sheet_300.csv` | a superseded roster with the ownership label | 2026-07-05 (b275d30) |
| `data/comparator/comparator_adjudication.csv` | organisation and independence adjudication for named clinicians | 2026-08-25 (9824915) |

What is not known: when the repository first became public, and who accessed it. GitHub's
traffic record for the 14 days before the change shows 3 page views by 3 visitors and 445 clones
by 128 distinct cloners; CI checkouts are counted as clones, so that figure is an upper bound on
outside copies, not a count of them. Clinician names, NPIs and practice telephone numbers are
public NPPES data. The study-specific content is the ownership classification, the pair
assignment and the record-id crosswalk, which is what blinds a caller to exposure.

No outcome data, staff initials or REDCap export has ever been committed.

## 2. Frozen geographic artifacts

`config/geographic_freeze.csv` lists the accepted roster and geographic artifacts with their
sha256. Tracked ones are checked on every CI run; private ones are checked wherever the cohort
files exist (`test-artifact-inputs.R`, `test-svi-provenance.R`).

| Artifact | In repository |
|---|---|
| `pe_obgyn_final_calling_sheet_200_dedup.csv` (the roster) | yes |
| `data/covariates/ruca_tract.csv`, `tract_female_insurance.csv`, `county_enrollment.csv`, `county_obgyn_count.csv` | yes |
| `data/covariates/fielded_coordinates.csv` (coordinate, source and precision per clinician) | private |
| `data/covariates/pe_concentration_15mi.csv`, `geocode_recovery.csv` | private |
| `data/covariates/frozen_geocoding/` (the raw Census and ArcGIS replies) | private |
| `inst/frozen/geo_reference_fielded_cohort.csv` (the coordinates matching used) | private |

**Two kinds of reproducibility.** The frozen artifact is reproducible exactly: its checksum is
recorded and tested. A new request to an external geocoder is not: on 2026-12-12 two Census
batch runs on the same 400 addresses matched 353 and 354. So the geocoding scripts
(`build_svi_covariate.R`, `build_pe_concentration.R`) now refuse to run unless given
`--regeocode`, and unchanged addresses are not geocoded again. Anyone who does re-run them must
update the freeze and its tests in the same change.

**`HQ_Distance_Miles` is uncertified.** It was computed from coordinates that belong to other
clinicians, is marked unreliable in `analysis_manifest.csv`, has not been recomputed, is not in
`SAP.lock`, and a blocking test stops any table, analysis or manuscript code from reading it.

## 3. Clinicians whose NPPES address is not where they were called

Every geographic value on the roster is derived from the clinician's **NPPES practice address**.
The office that was called is the roster's `City`, `State` and telephone number. For most
clinicians these are the same place. They are not for:

| Group | Clinicians | Arm | In the 156 analytic pairs |
|---|---:|---|---:|
| NPPES address in a different state from the office called | 12 (11 with a tract) | all PE | 9 pairs |
| Same state, NPPES address more than 50 miles from the called city | 10 | — | — |

For the 11 with a tract, the NPPES address is a median of 718 miles (range 14 to 1,024) from
the called office's city.

**Variables that describe the NPPES address, not the office called**, for these clinicians:

| Variable | Basis |
|---|---|
| `SVI_tract_fips`, `SVI_geocode_via`, `CDC_SVI_real` (and so `svi_z`) | tract of the NPPES address |
| `Tract_Female_Total`, `Tract_Pct_Female_*` | same tract |
| `County_FIPS`, `County_OBGYN_Count`, `County_Medicare_Enrollment`, `County_Medicaid_Enrollment` | county of that tract |
| `RUCA`, `RUCA_primary` (joined at import) | same tract |
| `PE_Concentration_15mi` | 15 miles around the NPPES address |
| `Medicaid_Fee_Index` | constant within NPPES state, so it follows the NPPES state |

`State`, `City`, the telephone clustering variables, `Platform` and the pair assignment
describe the office called and are unaffected.

**Evaluation: flag as uncertain, do not set to missing.** Setting the 11 to missing would
make SVI missing for 13 clinicians, all of them PE, which is exactly the exposure-dependent
missingness the missingness gate exists to stop. It would barely move balance (SVI
standardized difference −0.147 as is, −0.146 with them missing). And `CDC_SVI_real` is the
covariate named in the frozen plan, defined in the Methods as the index of the NPPES practice
address; replacing or blanking it for some clinicians is a change to the frozen analysis and
was not made. The values are therefore kept, and the limitation is recorded here and belongs
in the manuscript's limitations. The group is derivable without a new roster column: a tract
whose state prefix differs from the roster's `State`. Whether an office address exists for
these clinicians (the scraped platform address) was not investigated.

## 4. Computational environment

| | Continuous integration | Local verification |
|---|---|---|
| R | 4.4.2 (the version `config/dependencies.lock` records) | 4.5.2 |
| mysterycall | 1.7.1 (CI installs the default branch, which is the v1.7.1 release, f6c6010) | 1.7.0 installed; 1.7.1 in a separate library |
| What runs | the 33 data-independent blocking files | all 51 blocking files |

**Compatibility with the released mysterycall v1.7.1 was verified locally** by installing the
v1.7.1 tag into a separate library and running, against it: the complete blocking suite
(2,095 passed, 0 failed, the same as under 1.7.0), the REDCap import on a synthetic export, and
the Table 1 check (identical text to the tables built under 1.7.0). The lockfile now records
mysterycall 1.7.1.

**Reconciliation.** The two environments differ in R version and in several CRAN package
versions (`Rscript R/dependency_lock.R --drift` lists them: 26 of 39 recorded packages differ on
the local machine). The suite passes in both. No simulation was repeated: the power results'
only input is their script, whose checksum is unchanged (`config/artifact_inputs.csv`). The
verification receipt in `docs/verification/` records the R version, the package versions, the
lockfile checksum, the commit and the checksum of every input for the run it describes.

**Rounding.** One convention, documented in `validate_table1.R`: a percentage is `n / N * 100`
in double precision, printed to one decimal with R's formatting. That is what
`mysterycall_table1()` does. Under it 249 of 400 prints as 62.3. The independent check used to
compute `100 * n / N`, which is exactly 62.25 and prints as 62.2; that was the one reported
discrepancy, and it is gone. Counts are exact either way.

## 5. REDCap import readiness

`build_study_database_from_redcap.R` was run, unmodified, on the certified roster and a
**synthetic** export in a temporary copy (`test-adversarial-import-integration.R`, now a
blocking data test). Every outcome in that run is invented and labelled
`SYNTHETIC - NOT RESEARCH FINDINGS`; the production analysis refuses such a file. No live REDCap
record was read or written and no statistical analysis was run.

| Checked | Result |
|---|---|
| Record identifiers | 800, unique, exactly the crosswalk's; each resolves to the crosswalk's clinician |
| Call assignments | every clinician has one Medicaid and one commercial record |
| Clinician identity | the 400 roster NPIs, each twice |
| Ownership and pair | equal to the roster's for all 800 records; 200 PE and 200 private practice |
| Analytic population | 156 pairs with both members eligible; 312 clinicians (156 per arm); 624 records |
| Certified covariates | `CDC_SVI_real`, `SVI_tract_fips`, `SVI_geocode_via` equal the roster's |
| Missingness rules | every included call has an outcome; a wait time exists only where an appointment was obtained; RUCA is missing for exactly the 7 clinicians without a tract |
| Referential integrity | every join keeps 800 rows; a duplicated crosswalk row, a roster NPI absent from the crosswalk and a duplicated organisation key each stop the import |

**Not done here.** The real export is not in this checkout, so the real analysis database
(`pe_obgyn_fielded_call_outcomes.csv`) has not been built. `SAP.lock` records that data
collection was complete on 2026-12-03 and that a raw export was created on a study computer on
2026-12-06. The next step is to place that export at `redcap/redcap_raw_export_800.csv` and run
the import.

## 6. Publication artifacts

Both validated Table 1 Word documents are preserved, gitignored, at
`manuscript/table1_fielded.docx` (400 clinicians, 200 per arm) and
`manuscript/table1_analytic.docx` (312 clinicians, 156 per arm). `Rscript validate_table1.R`
recomputes every cell and P value and stops on any difference.
