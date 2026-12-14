# Which document to trust

**Current and authoritative** (kept in step with the repository):

| Document | Covers |
|---|---|
| `README.md` | the study, the pipeline, the gates, known issues |
| `SAP.lock` | the frozen statistical analysis plan (hash-checked; tags `sap-freeze-2026-12-11`, `-e1`) |
| `docs/APPENDIX_RESULTS_AND_SUBMISSION.md` | results, the journal submission build and its checks, the PI rulings of 2026-12-13 |
| `docs/APPENDIX_FIELDING_FREEZE.md` | confidentiality, frozen artifacts, environment, REDCap readiness, as of the 2026-12-12 freeze |
| `docs/APPENDIX_GEOGRAPHIC_CERTIFICATION.md` | what every geographic value rests on |
| `docs/verification/` | receipts of the complete suite run on the cohort files |
| `config/geographic_freeze.csv`, `config/artifact_inputs.csv`, `config/dependencies.lock` | checksums and versions |
| `analysis_manifest.csv` | every roster column, its source and whether it is reliable |
| `CHANGELOG.md`, `NEWS.md` | what changed and when |
| `manuscript/manuscript_cite.md`, `private_equity_manuscript.qmd`, `appendix_*.md`, `manuscript_claims.csv` | the manuscript and its registered claims |
| `docs/MATCHING_LINEAGE.md`, `docs/COMPARATOR_ADJUDICATION.md`, `docs/SCIENTIFIC_CI_LAWS.md`, `docs/APPENDIX_REPOSITORY_CONTRACTS.md`, `docs/APPENDIX_DEPENDENCIES.md`, `docs/APPENDIX_DEIDENTIFICATION.md`, `docs/APPENDIX_RECORD_BLINDING.md` | standing design and governance |

**Historical** (records of what was found and done at a date; not edited afterwards, so their
counts describe that date):

| Document | Date and subject |
|---|---|
| `TESTING_LEDGER.md` | the adversarial testing cycles, 2026-08 |
| `docs/CANONICAL_SOURCES_AUDIT.md` | the 2026-08 audit that found the simulated covariates |
| `docs/MANUSCRIPT_PROVENANCE_AUDIT.md` | the 2026-08 manuscript audit, with dated addenda |
| `docs/APPENDIX_STATISTICAL_ANALYSIS_PLAN_CERTIFICATION.md` | the 2026-12-11 plan freeze |
| `docs/APPENDIX_MYSTERYCALL_1_7_1_AND_POST_FREEZE_HOUSEKEEPING.md` | 2026-12-11 housekeeping |
| `docs/APPENDIX_REDCAP_MIGRATION.md`, `docs/APPENDIX_REDCAP_QC.md` | the REDCap migration and its checks |
| `docs/PRIOR_ANALYSIS_SURVEY.md`, `docs/ESTIMAND_DRIFT_REPORT.md` | surveys at their dates |
| `inst/frozen/PROVENANCE.md` | the frozen matching coordinates |

**Geographic linkage counts.** Any count of geocoded addresses, tracts or SVI coverage in a
historical document predates the rebuild of 2026-12-12 and is superseded. The current figures
are: 393 of 400 clinicians with an address-level tract (354 Census batch, 9 Census retry, 30
ArcGIS rooftop), 343 distinct tracts, SVI for 398 of 400, 192 of 200 pairs address-linked in
both members.
