# Changelog

All notable changes to this project. Dates are absolute. This is a research repo,
so entries are grouped by date rather than semantic version.

## 2026-12-13

### Changed

- **The repository is public again**, by the principal investigator's decision: ownership of a
  practice by a private equity firm is public information, and a private repository could not
  run CI on this account. `docs/APPENDIX_FIELDING_FREEZE.md` carries the dated note.
- **`manuscript/manuscript_cite.md`, baseline and Methods corrections.**
  - The Results no longer call baseline characteristics "well-balanced". They state what the
    certified Table 1 shows: no significant difference in credential or gender; PE clinicians
    younger, with fewer years in practice and fewer years with Open Payments records.
  - The static Table 1 is replaced with the same variables from the certified table of all 400
    fielded clinicians. The old values came from an earlier cohort and its *P* values were
    placeholders.
  - The Table 4 note no longer says the models adjust for gender, credentials, state and years
    in practice. The frozen models adjust for the Social Vulnerability Index only.
  - The Statistical Analysis now states the analytic population (156 pairs with both members
    eligible), the Holm adjustment across the two co-primary estimands, and the index term in
    the obtainment model, all as in `SAP.lock`.
- The pull request that froze the release (#62) was merged without remote CI because billing
  stopped the workflows on the private repository. That exception stands as recorded.

### Documentation at the close of 2026-12-13

- `docs/APPENDIX_RESULTS_AND_SUBMISSION.md`: from accepted data to results, the submission build
  and its checks, the PI rulings, the mysterycall additions, and what is open before submission.
- README: status, analysed denominators, the single caller, the 511-pair matching run, the
  call-order deviation, the resolved duplicate slots, and the submission build. NEWS updated.
- Two evidence scripts kept from the working session: `docs/evidence/validate_mysterycall_guards.R`
  (the mysterycall guards reproduce this study's results) and
  `docs/evidence/pubmed_citation_lookup.py` (the citation check for the added references).
- The full-length manuscript says a single caller placed the calls.

### Removed: statement that the caller was unavailable for data queries (PI direction)

- Removed from the manuscript Methods, the appendix source and the cover letter. The
  adjudication rules themselves are still reported.

### Changed: PI edits of 2026-12-13

- One caller placed every call; the Methods say so, the "no caller recorded" deviation and
  limitation are gone, and a single-caller limitation is added. Third author: Taylor Gilbert, MD.
- "Physicians" replaces "clinicians" for the study population in the submission, its appendix,
  Table 1 and the figures. The eligibility sentence states that one certified nurse-midwife and
  four people with no recorded credential were among the 45 excluded.
- Stronger Abstract conclusion; plain-language opening of the Discussion; the power paragraph
  now states that the study was not powered for the difference observed (planned gap 31.5
  points vs 7.5 observed; interaction power 71% planned, 68% as analysed).
- The post hoc Results subsection is removed from the manuscript and saved in
  `manuscript/submission/og_removed_posthoc.md`; the analyses remain in the online appendix.
  The 15-business-day comparison is reported with the wait-time results as a descriptive measure.
- The sentence on when sensitivity analyses were specified is removed. The NEJM commentary
  cited beside the JAMA research letter by the same authors is dropped.

### Removed: claims of priority (PI direction, 2026-12-13)

- The manuscript, the full-length manuscript, the computed manuscript and the cover letter no
  longer say this is the first such study or that no prior study exists.

### Changed: framing, six references and the federal wait-time standard

- Introduction and Discussion rewritten around three points: first mystery caller study of
  private equity ownership in obstetrics and gynecology; the Medicaid barrier was refusal, not
  delay; waits compared with the federal 15-business-day maximum for routine obstetric and
  gynecologic appointments in Medicaid managed care.
- POST HOC, descriptive: appointments offered within 15 business days among callers who
  reached a live person (Medicaid 36 of 148 and 43 of 128; commercial 53 of 154 and 45 of 132).
  The cross-document number test now recomputes these.
- Six references added, each citation checked against PubMed or the Federal Register: two of
  the PI's own mystery caller studies, two on private equity in physician practices, one on
  private equity hospital acquisitions and Medicaid deliveries, and the 2024 federal rule.

### Changed: Discussion compares the two published private equity mystery caller studies

- Added the dermatology study (Creadore et al., JAMA Dermatol 2021; citation checked against
  PubMed) beside the urology study, a sentence on how this analysis differs, and the
  all-attempts obtainment figures stated against the dermatology study's definition of access.

### Removed: the platform-by-platform table (PI direction, 2026-12-13)

- The leave-one-platform-out table (platforms A to H) is removed from the online appendix and
  from the full-length manuscript. Platforms are pooled everywhere. The prespecified analysis
  is still reported in one sentence as a range (OR 0.50 to 1.01), with the pooled bootstrap
  interval. Appendixes renumbered 1 to 9.

### Added: four appendix figures

- `make_appendix_figures.R`, from accepted artifacts, nothing fitted: a forest plot of the
  primary and sensitivity analyses (Appendix 8); the same clinician's two calls, by outcome and
  by wait, POST HOC and descriptive (Appendix 9); covariate balance in the 312 analysed
  clinicians (Appendix 10).
- The paired wait figure shows a 2-business-day longer Medicaid wait in both groups, which is
  the call-order artifact: the Medicaid call was placed about 2 days earlier.
- Balance in the analysed groups is weaker than Table 1 suggested: standardized differences
  exceed 0.10 on five of six characteristics. The Results now say so.

### Added: cross-document number check; Table 1 from mysterycall; clearer figures

- `tests/testthat/test-submission-numbers.R` (blocking, data): ported from the peer-review
  tests of the PI's urogynecology study. Every key number is recomputed from the accepted data
  and must appear identically in the Abstract, Results and tables; breakdowns must sum; refusal
  rates for both insurance types come from `mysterycall::mysterycall_two_arm_rate()` on one
  shared denominator. Sabotage-checked.
- The in-text Table 1 is generated by `mysterycall::mysterycall_table1()` (`make_table1.R`
  writes `manuscript/submission/og_table1.md`); no cell is typed. This corrected the non-PE
  median age, which had been rounded from 49.5 to 50.
- Figures 1 and 2 spell out every abbreviation and carry plain titles and labels.
- Table 3 no longer groups sensitivity analyses by when they were specified (PI direction).

### Changed: the live-person denominator is stated and used symmetrically

- Lesson carried over from the peer review of the PI's urogynecology mystery caller study. A
  call is scored only if the caller reached a live person at the intended office; the Methods,
  Results, Table 2, both figures and the Abstract now say so.
- Refusal rates for Medicaid and commercial calls use that same denominator (Medicaid 40 of 148
  and 23 of 128; commercial 0 of 154 and 0 of 132), and the text states that the Medicaid
  acceptance question was asked only on Medicaid calls.
- Three clinician counts are stated separately: called (312), reached on at least one call
  (288), offered at least one appointment (284). No estimate changed.

### Changed: platforms pooled; Figure 2 replaced (PI direction, 2026-12-13)

- No platform-specific result is reported: several PE platforms contribute only a few
  clinicians. Removed from the Abstract, Results, Discussion, precis, cover letter and the
  platform column of the leave-one-platform-out table. The prespecified leave-one-platform-out
  sensitivity analysis is still reported, as a range, because it is in `SAP.lock`.
- The state map is withdrawn: too few states had calls. Figure 2 is now (A) what happened to
  each of the 624 calls in the analyzed pairs and (B) cumulative access to an appointment by
  business day, by insurance and ownership, platforms pooled.

### Added: participant flow and a state-and-platform figure

- `make_flow_and_map_figures.R` draws Figure 1, the flow of the 800 calls through the study,
  with `mysterycall_flow_spec()` checking that the arithmetic closes, and Figure 2, Medicaid
  obtainment by state (`mysterymaps_geographic_map()`) and by PE platform. Every count is
  computed from the accepted database. Descriptive; nothing is fitted.
- The earlier bar chart and box plot move to Appendix 7. Display items remain five.

### Changed: submission Results rewritten in the house style of the PI's other mystery caller manuscripts

- Subsections (participants, call completion, obtainment, Medicaid nonacceptance, wait time,
  sensitivity, post hoc); call failures listed by stage; magnitudes stated in plain terms.
- Added, as description only: why Medicaid calls were not offered an appointment (refused
  outright on 40 of 148 calls to PE-backed and 23 of 128 to non-PE clinicians; two non-PE
  calls not accepting new patients), and the overall wait distribution (median 24 business
  days, IQR 10 to 39, range 1 to 179). No test, no model, no change to any estimate.

### Added: a seed before every random draw, enforced

- Audit of every tracked R, R Markdown, Quarto and Python file. Every script already seeded
  before its first draw, and the frozen analysis's two resampling steps (`platform_sensitivity`,
  `access_contrast`) carry fixed default seeds, so no reported number changes.
- Three test blocks drew random numbers under a seed set earlier in the file, or under none;
  each now sets its own. Two bootstrap calls in exploratory scripts relied on the script's seed
  because the package function's own seed defaults to NULL; each now passes one.
- `tests/testthat/test-seeds.R` (blocking, runs in CI) scans every tracked source file: a file
  that draws must set a seed, before its first top-level draw; a test block that draws must set
  its own; a call to a package function with a NULL default seed must pass one.

### Fixed: two descriptive statements found by a full number audit

- Every outcome number in the submission manuscript was recomputed from the accepted database
  and result objects; all match.
- **Matched pool.** The Methods said the fielded 200 pairs were drawn from a 459-pair pool with
  259 replacements. `docs/MATCHING_LINEAGE.md` shows the fielded cohort came from the 511-pair
  run. Corrected in both manuscripts and the claims registry. CONTRACT CHANGED: the pool-size
  test now reads the run the fielded cohort came from.
- **Platform concentration.** 95, not 96, of 156 analysed PE clinicians are in the two largest
  platforms (49 and 46); the 96 had merged a ninth label into the second platform.

### Added: POST HOC model-standardized (counterfactual) estimates

- `posthoc_counterfactual.R`, requested by the PI on 2026-12-13 after the primary results were
  known. Not in `SAP.lock`. It refits nothing: it standardizes the frozen primary obtainment
  model over the analysed Medicaid calls with ownership set each way.
- Obtainment 73.2% if every clinician were PE-backed and 80.7% if non-PE; difference -7.5 points
  (95% interval -17.2 to 2.9), agreeing with the primary absolute difference. For the 148 calls
  to PE clinicians, about 11 more appointments under the non-PE scenario (-3 to 21).
- Reported in the submission manuscript's post hoc paragraph and Appendix 6, with the caveat
  that the estimates are counterfactual only under assumptions the design cannot support.

### Added: journal-format submission for Obstetrics & Gynecology

- `manuscript/submission/og_manuscript.md` is the condensed submission text: 2,083 words of
  text, a 294-word abstract, three tables and two figures. `build_og_submission.py` checks the
  journal's limits, generates the online appendixes (`og_appendix.md`) from the full-length
  manuscript so they cannot drift from it, and writes the Word files. It fits nothing.
- **Corrected: the eligibility rules were misdescribed.** The manuscript listed a practice-
  activity rule and a website-verification rule. `SAP.lock` defines eligibility as an MD or DO
  credential, an OB-GYN primary taxonomy and a non-excluded platform. The text now says that.
- Cover letter rewritten for the actual, inconclusive result. Cover letter, title page and
  manuscript carry an AI-use disclosure for the investigators to confirm, as the journal requires.

### Changed: final manuscript preparation (investigator rulings of 2026-12-13)

- Table 1 is now the 312 analysed clinicians; all 400 fielded clinicians are Supplemental
  Table 3. Platforms stay anonymous (A to H).
- Table 4 restructured to four columns so that it renders in Word.
- Methods no longer promise analyses that were never run or planned (a McNemar test,
  administrative-barrier outcomes, a linkage precision indicator); none is in `SAP.lock`.
- The computed manuscript (`.qmd`) says "non-PE" and prints its Conclusion and Discussion from
  `manuscript_cite.md`, so the two cannot disagree. Its state count is the fielded cohort's.
- STROBE checklist references updated to the current sections.

### Added: outcome figures and the complete leave-one-platform-out table

- `make_outcome_figures.R` draws Figures 1 and 2 from `primary_analysis_results.rds` alone
  (`figures/fig_outcome_obtainment.png`, `figures/fig_outcome_wait_times.png`). It fits nothing.
  The quarantined SIMULATED figures in `manuscript/` are unchanged.
- The manuscript reports every leave-one-platform-out refit (Supplemental Table 2) with
  denominators and Wald intervals, in place of naming one platform. All sixteen point estimates
  were re-derived and match the frozen run.
- The new title is carried into the cover letter and title page.

### Changed: manuscript interpretation after scientific review

- Title and terminology: the comparison arm is "non-PE", not "independent". The Methods no
  longer say controls were restricted to independent private practices; they were not.
- Conditional access (the frozen primary) is distinguished from end-to-end access. The post hoc
  reversal in the analysed pairs is explained from the records: wrong numbers were balanced in
  the fielded cohort (30 non-PE, 35 PE), and the eligibility rules removed 33 of the 35 PE
  clinicians whose Medicaid call reached a wrong number or specialty. Descriptive end-to-end
  counts for all 200 pairs are reported.
- Reported by ownership: post-fielding eligibility exclusions (41 PE, 4 non-PE), telephone
  verification (all non-PE numbers in two or more sources; 124 of 200 PE numbers in one), and
  platform concentration with the leave-one-platform-out result.
- No model, outcome, cohort or plan was changed. No new model was fitted.

### Results: the frozen analysis was run and the manuscript reports it

- `primary_analysis.Rmd` was rendered unmodified on the accepted database; every gate passed.
  Neither co-primary contrast was statistically significant: obtainment among Medicaid calls,
  OR 0.65 (95% CI 0.37 to 1.16; Holm *P* = 0.29); wait-time interaction, IRR 1.07 (95% CI 0.78
  to 1.46; Holm *P* = 0.68). The secondary obtainment interaction was not estimable.
- `manuscript/manuscript_cite.md` reports the actual results in place of every PENDING, with
  the protocol deviations, the adjudicated exclusions and the supplementary and post hoc
  analyses under their own labels. CONTRACT CHANGED: the tests that required PENDING in the
  Abstract now require its absence.

### Added: adjudicated exclusions, and the database accepted

- The caller could not be reached for the data queries. The principal investigator ruled on
  them on 2026-12-13, before any outcome was examined by ownership
  (`docs/APPENDIX_DATA_ACCEPTANCE.md`, section 7).
- `build_study_database_from_redcap.R` reads a signed adjudicated-exclusions ledger
  (`PE_ADJUDICATED_EXCLUSIONS`). A listed call takes code 99 in `exclusions`; the REDCap code is
  kept in `exclusions_redcap`. Unsigned entries are refused. The real ledgers are not in the
  repository.
- The database was built from the export of 2026-12-12 and passed acceptance: 800 slots, 400
  clinicians, 200 pairs; 653 calls with an outcome, 573 with a wait time.

### Fixed: the analysis document decided pair eligibility after removing excluded calls

- **`primary_analysis.Rmd` removed excluded calls and then kept pairs whose remaining rows were
  all eligible.** A pair whose ineligible member had no surviving call was admitted: 181 pairs
  on a trial build, against the 156 that `SAP.lock` declares. Eligibility is a property of the
  pair, so the document now decides it on every fielded call row before the exclusion step.
  Approved by the principal investigator on 2026-12-13 as a clarification. `SAP.lock`, its
  checksum, the analytic cohort (156 pairs) and the freeze tags are unchanged.

### Fixed: the REDCap import was keyed on the wrong field

- **`build_study_database_from_redcap.R` joined the export to the crosswalk on `record_id`.**
  In production `record_id` is an autonumber; the call slot (1 to 800) is the code of the
  `physician_name` dropdown. On the first real export (804 records, pulled 2026-12-12) the two
  agree on 4 records, so every outcome would have been attached to another clinician. The
  import stopped only because record numbers above 800 exist. It now keys on the slot and
  keeps the autonumber as `redcap_record_id`. The synthetic generator had written the slot
  into `record_id`, which is why no rehearsal noticed; it now mirrors production.
- **Two records on one slot stop the import.** It names them and does not choose. A record is
  set aside only by a signed row in `config/redcap_retired_records.csv` (record, slot, reason,
  who, when), which the import checks and prints. The ledger is empty.
- **Call date.** Records loaded from the callers' spreadsheet have no call time, so `calldate1`
  is blank and the date is in `source_call_date`; the import uses it and records which source
  each call date came from.
- Tests for all three in `test-adversarial-import-integration.R` (85 expectations).

### Manuscript, from the records

- **Gender was not a matching constraint.** In the matching code as it stood when the cohort
  was drawn, gender entered the propensity score only. The Methods now say so and give the
  count: 126 of 200 fielded pairs, 97 of the 156 analysed, are same-gender.
- **Calling dates.** The export's call dates run from 2026-08-24 to 2026-09-29, all weekdays.
  "A single week in July 2026" is removed.
- **Practice lines.** From the roster: 398 dialed numbers, 387 practice lines, 11 lines
  serving 24 clinicians, 3 pairs sharing a line. The Methods and Limitations now agree with the
  Statistical Analysis.
- **Every hypothetical result is replaced by PENDING**: Précis, Abstract results and
  conclusion, the outcome Results, the Discussion's interpretation, Tables 2 to 4, the
  supplemental table and Figures 1 and 2. Eight registered placeholder claims are retired.
- CONTRACT CHANGES, at the investigator's direction: `test-manuscript-claims.R` and
  `test-manuscript-provenance.R` required the bracketed placeholders to remain; they now forbid
  any of those values before the Introduction. `test-estimand-drift.R` skips its two label
  checks while the manuscript prints no estimate, and requires the Abstract to name both
  planned scales. `test-prespecified-analyses.R` no longer looks for a sentence stating the
  result's direction.

### Data acceptance rulings and deviation ledger

- **PI rulings, 2026-12-13.** Calls with protocol deviations (reversed insurance order, under
  48 hours apart, same day, outside the calling window, no call time, no caller) are retained;
  none was a prespecified exclusion. The import flags each per call (`dev_*`, assigned and
  actual order, interval) and writes a deviation ledger. Nothing is dropped.
- **The randomised insurance order was not implemented.** The Medicaid call came first for all
  391 clinicians whose calls fell on different days. The Methods and Limitations now say so, and
  say the eligibility rules are applied at analysis, not before matching.
- `supplementary_sensitivity.R` prepares the labelled supplementary (call order, interval,
  assigned order) and post hoc (incorrect telephone numbers as failed access) analyses. It is
  not part of `SAP.lock`, has not been run on study data, and refuses to run before the primary
  analysis.
- `docs/APPENDIX_DATA_ACCEPTANCE.md` records the linkage evidence (4 of 804 record numbers equal
  the slot), the reconciliation of record, slot and exclusion counts, and the rulings.

### Open (as of the morning of 2026-12-13; all four were resolved later that day, see above)

- **`primary_analysis.Rmd` decides pair eligibility after removing excluded calls**, which
  admits 181 pairs on a trial build against the plan's 156. Not yet changed.
- The real export does not pass data acceptance: four slots hold two records each, seven
  records carry no exclusion code, one refusal carries an appointment date. These are for the
  investigator to settle in REDCap. No analysis database has been accepted and no outcome
  analysis has been run.
- The Methods describe three eligibility rules as applied before matching. In the fielded
  cohort they are applied at analysis (45 fielded clinicians are ineligible).
- ~~The Methods say each pair is matched on gender.~~ Corrected above. Originally: In the fielded cohort 126 of 200 pairs (97 of
  the 156 analysed) are same-gender. The sentence is not changed here; it needs the
  investigator's wording.
- `private_equity_manuscript.qmd` still builds its Table 1 from `pe_obgyn_study_database.csv`,
  which holds 263 of the 400 fielded clinicians (a later matching run than the one fielded).

## 2026-12-12

Pull request #54. Baseline description only; no outcome model has been run and `SAP.lock` is
unchanged.

### Added

- **Table 1 of physician characteristics, private equity vs. private practice.** `R/table1.R`
  holds one gathering function per external source, the frame builder and the table builder;
  `build_table1_covariates.R` gathers (needs the external drive) and `make_table1.R` writes
  `manuscript/table1_fielded.docx` (400 clinicians, 200 per arm) and
  `manuscript/table1_analytic.docx` (312 clinicians, 156 per arm). The analytic table is
  refused unless its pair count equals `analytic_population_n_pairs` in `SAP.lock`. The Word
  files are gitignored: they are rebuilt on demand, carry the local username in their document
  properties and summarise licensed sources.
  The first row gives the private equity owner and platform of each practice, n (%).
- **`guard_medicaid_status()`** in `R/analysis_gates.R` and **`recompute_fielded_churn.R`**,
  both recovered from a dropped stash. The guard is not yet called by any pipeline.
- **`test-medicaid-guard.R` and `test-table1-gather.R` are blocking** and run in CI, which now
  runs 30 files.

### Fixed

- **Census tracts on the fielded roster were attached to the wrong clinicians.** The tract for
  237 of 400 clinicians lay in a different state from their address, because
  `build_svi_covariate.R` reused a saved geocoder output from an earlier ordering of the roster
  and joined it back by row number. The linkage was rebuilt for all 400. This changes
  `CDC_SVI_real` (the covariate behind `svi_z` in the frozen models), `SVI_tract_fips`,
  `SVI_geocode_via`, `SVI_source`, the five `Tract_*` columns, `County_FIPS`, the three
  `County_*` columns and `data/covariates/ruca_tract.csv`. `SAP.lock` is unchanged: no model,
  rule or population changed, only the covariate's values. No outcome model has been run.
  - Now: 362 addresses placed in a tract (353 batch, 9 retry), 36 given the ZIP-level mean,
    2 unresolved (both PE). SVI is present for 398 of 400.
  - The standardized mean difference in SVI between arms is now −0.15 (it was reported as
    −0.03), and the manuscript no longer calls the arms balanced on it.
  - Pairs with address-level linkage in both members (sensitivity_3) are 165, not 195. The
    old figure also counted ZIP-level rows as address-level.
  - The 37 clinicians without a tract have no tract insurance, county or rural-urban values;
    sensitivity_9 drops them under the plan's `ruca_missing_rule`.
- **`build_svi_covariate.R` fails closed.** It checks the saved geocoder output against the
  current addresses, requires every tract to lie in its address's state, no longer falls back
  to stored coordinates (those were misassigned too), pads ZIP+4 codes that lost a leading
  zero, retries against the 2020 address ranges, and converts Connecticut tracts to the
  planning regions CDC SVI 2022 uses. `R/join_fielded_covariates.R` now derives `County_FIPS`
  from the tract.
- **`HQ_Distance_Miles` is marked unreliable** in `analysis_manifest.csv` and
  `apply_hq_distance.R`: it was computed from coordinates belonging to other clinicians. It is
  not used in any analysis or table and has not been recomputed.

### Tests added so the linkage defect cannot recur

- **`test-geocode-checks.R` (blocking, runs in CI).** The saved-output check, the tract-state
  check and the ZIP repair now live in `R/geocode_checks.R` and are unit-tested: output from
  another ordering of the roster, a shorter roster, or a changed address or ZIP is refused; a
  tract in another state is refused; a ZIP+4 that lost its zero is repaired. Two contracts on the
  code: `build_svi_covariate.R` must run both checks before it writes the roster and must have no
  stored-coordinate fallback, and no table, analysis or manuscript code may read a column the
  manifest marks unreliable.
  Each contract is a function, and "saboteur" tests apply the defect (a check removed,
  commented out or moved after the write; tracts shifted onto other rows; a stale county or
  rural-urban extract; an unknown linkage method) and require it to be reported. The roster
  check runs in CI on a made-up roster and locally on the real one.
- **`test-svi-provenance.R` (blocking, needs the cohort).** Both members of a matched pair must
  have tracts in the same state; the rural-urban extract must cover exactly the roster's tracts;
  the recorded linkage method must be a known one and agree with whether a tract exists. The
  roster as it stood before the fix fails all of these.
- **`PE_Concentration_15mi` is marked unreliable** and its row is removed from Table 1. The
  column reproduces exactly from the coordinates that belong to other clinicians, and it counts
  duplicated roster rows.
### Geographic certification

- **30 of the 37 clinicians the Census geocoder could not place now have a tract.** A third
  pass in `build_svi_covariate.R` asks the ArcGIS World geocoder (the method the isochrones
  project uses) and accepts its answer only when it matched the address itself: rooftop or
  street interpolation, score 90 or more, same state, same house number. All 30 are rooftop
  matches. The other 7 returned a ZIP centroid (4) or a street-name or place match (3) and are
  left without a tract. Address-level linkage is now 393 of 400; pairs with address-level
  linkage in both members are 192 (was 165). Roster columns changed: the thirteen linkage
  columns, for those 30 clinicians and one batch tie.
- **`PE_Concentration_15mi` is recomputed** by `build_pe_concentration.R` and returns to
  Table 1. It is the number of distinct PE-roster clinicians, other than the clinician,
  practising within 15 haversine miles, from address-level coordinates only. The median is 20
  (PE) and 22 (private practice); the stored column gave 4 and 3. Seven clinicians are missing.
  The propensity model never used this column, so matching and sampling are unaffected.
- **Coordinates are kept with their source and precision** in the gitignored
  `data/covariates/fielded_coordinates.csv`; none enter the repository.
- `build_ruca_extract.R` rebuilds the rural-urban extract from the ERS file, refusing a file
  whose sha256 is not the recorded one.
- Method, per-source counts and acceptance rules:
  `docs/APPENDIX_GEOGRAPHIC_CERTIFICATION.md`.

### Release freeze

- **The repository is private** (changed 2026-12-12). `docs/APPENDIX_FIELDING_FREEZE.md`
  records what was publicly exposed and since when; history is not rewritten.
- **Geographic artifacts are frozen by checksum** in `config/geographic_freeze.csv`: the roster
  and tracked covariate files are checked in CI, the private coordinate and raw geocoder files
  where they exist. `build_svi_covariate.R` and `build_pe_concentration.R` refuse to run
  without `--regeocode`, because a new geocoder request is not expected to reproduce the
  frozen values (two Census batch runs on one day matched 353 and 354 addresses).
- **Clinicians whose NPPES address is not the office called** (12 in another state, all PE) are
  documented with the variables that describe the NPPES address. Their values are kept and
  flagged, not set to missing, which would make SVI missingness depend on exposure.
- **mysterycall v1.7.1 is verified compatible**: the complete suite, the import rehearsal and
  Table 1 give the same results under 1.7.0 and 1.7.1. The lockfile records 1.7.1.
- **One rounding convention.** `validate_table1.R`, now committed, recomputes every Table 1
  cell and P value as `n / N * 100` printed to one decimal, as the table does; the single
  62.25% discrepancy is gone and both tables reconcile with no mismatch.
- **The REDCap import is rehearsed record for record** on the certified roster with a
  synthetic export (`test-adversarial-import-integration.R`, now blocking): 800 records, 400
  clinicians, ownership and pairs equal to the roster, 156 analytic pairs and 312 clinicians.
  The real analysis database is not built; the real export is not in this checkout.
- `docs/INDEX.md` separates current documents from historical ones. The power appendix's
  linkage paragraph is brought up to date.

### Figure and receipts

- **README Figure 3 (covariate balance) is rebuilt in R** by `make_balance_figure.R` with
  `ggplot2`, from the corrected roster. It leaves out any covariate the manifest marks
  unreliable, now includes the real CDC SVI and the recomputed PE concentration, and writes the
  numbers it plots to `figures/fig_readme_covariate_balance.md`. Five measures fall outside
  ±0.10 (tract Medicare −0.22, tract Medicaid −0.19, tract private insurance 0.15, SVI −0.15,
  PE concentration −0.11). The matplotlib version is removed from `make_readme_figures.py`.
- **`tests/write_verification_receipt.R`** runs the complete blocking suite where the cohort
  files exist and writes a receipt to `docs/verification/`: time, commit, sha256 of every input
  file and the result for each test file. It refuses a failing suite or an uncommitted tree.

### Changed

- **Staleness of results files is decided by content, not by modification date.** The guard in
  `test-artifact-vintage.R` compared each `*_results.csv` date with the roster's, so a clone, a
  branch switch or a covariate correction failed it with no input changed, and it was being
  passed by resetting dates. `config/artifact_inputs.csv` now records the sha256 of each
  results file and of every input it was generated from; `R/artifact_inputs.R` checks them and
  `run_new_power_analysis.R` records them when it runs. `test-artifact-inputs.R` (blocking,
  runs in CI) shows that a fresh copy passes, that changing only dates changes nothing, and
  that a changed input, a hand-edited output or an unregistered results file is reported. The
  baseline was recorded without re-running the power analysis: both results files and the
  script were last changed together in 999bc3a, and the only change since is the two lines
  that record inputs.

### Known limits

- Eleven clinicians have an NPPES practice address in a different state from the office that
  was called, so their SVI describes the NPPES address.
- Table 1 P values are independent-samples tests on matched pairs and are descriptive.
- Age is missing for 10 private-equity clinicians; address staffing and churn are missing for
  76 private-equity and 119 private-practice clinicians. Each affected row states its count.
- For this table one certified nurse midwife is counted as DO and four unrecorded credentials
  as MD. All five are ineligible, so only the fielded table is affected.
- The Medicaid roster row rests on rosters from a few states.

## 2026-12-11

Pull requests #42 to #49 and the freeze of the statistical analysis plan. The December amendments
were specified after data collection was complete and before any outcome analysis by exposure was
performed; the 2026-08 plan elements remain prespecified. No outcome model has been run.

### After the freeze (pull requests #51 and #52, mysterycall 1.7.1)

- **`pe_obgyn_study_database.provenance.txt` is tracked** (#51). It holds the generation time,
  1,397 rows and 459 matched pairs.
- **`inst/frozen/geo_reference_fielded_cohort.csv` is recovered and kept outside git** (#52). The
  `.gitignore` exception for it is removed; `inst/frozen/PROVENANCE.md` records its SHA-256,
  custody and retrieval. It was never committed.
- **mysterycall 1.7.1 leaves the wait-time power curve unchanged.** The package now counts
  non-converged simulated fits as failed. The `make_figures.R` power curve is identical in all
  ten cells under 1.7.0 and the corrected code, with 120 valid and 0 failed fits per cell. The
  primary analysis does not call any corrected function. Table and script:
  `docs/APPENDIX_MYSTERYCALL_1_7_1_AND_POST_FREEZE_HOUSEKEEPING.md`,
  `docs/evidence/power_curve_mysterycall_version_check.R`.
- No frozen file, test, `R/` file or freeze tag changed.

### Changed

- **Multiplicity.** The two primary p-values (obtainment `pe` among Medicaid calls; wait time
  `pe:medicaid`) are Holm-adjusted together by `holm_primaries()`, which reads the method and the
  family from `SAP.lock` and refuses a family that differs or a missing primary.
- **Unconditional access horizon** confirmed as 90 business days; **confidence level** 95%
  (`ci_level = 0.95`).
- **Ten registered sensitivity analyses** (seven prespecified, three by amendment: large-organisation
  controls, practice size and RUCA, PE platform clustering). Each is fitted from its registered
  formulas and subset; `gate_sensitivity_fit()` checks every fit and `gate_sensitivity_registry()`
  requires a stored, converged result for every registered sensitivity. Missing covariate data
  stops the analysis rather than skipping a sensitivity.
- **Adjusted cell means** are conditional estimated marginal means (random effects at zero,
  `svi_z` at its mean) computed with `emmeans` (`pe_cell_means()`, `pe_absolute_difference()`),
  replacing `mysterycall_marginal_effects()`, which does not accept glmmTMB fits, so the analysis
  could not have completed.
- **RUCA** for sensitivity_9: USDA ERS 2020 tract codes (same 2020 vintage as `SVI_tract_fips`)
  in four categories; extract and provenance in `data/covariates/ruca_tract*`.
- **Exposure timing** reads `Acquisition Year` from `pe_obgyn_providers_active.csv`; a missing
  year takes a single-year platform's year (flagged); unknown timing is reported and kept; only a
  documented post-call acquisition refuses.
- **Power text** corrected to 71% at 200 pairs and 68% with obtainment censoring at the 156
  analysed pairs.

### Added

- **Input gates before any fit** (`gate_outcome_inputs()`): duplicate call rows, a payer outside
  Medicaid/BCBS, an NPI failing the checksum, a missing outcome on an included call.
- **One explicit exclusion step** (`apply_call_exclusions()`) for calls excluded under approved
  codes, reported by code, arm and payer; it removes exactly the rows the models used to drop
  implicitly.
- **Covariates through the import**: `build_study_database_from_redcap.R` carries Platform,
  clinicians_per_phone, org_size_resolved and RUCA with checked joins (`R/import_checks.R`) and
  writes an import report.
- **Roster quantities as named, tested values** (`R/roster_counts.R`): 400 physicians, 200 pairs,
  800 planned calls, 355 eligible physicians, 156 analysed pairs, 36 pairs in sensitivity_8.
- **SYNTHETIC end-to-end rehearsal** (`dry_run_analysis.R --rehearsal`): synthetic REDCap export,
  real import, unmodified analysis file (md5-checked), manuscript render.
- **Mode isolation** (`gate_analysis_mode()`): production and rehearsal each refuse the other's
  inputs and locations.
- **Freeze check** (`sap_freeze_ready()`) and the tag `sap-freeze-2026-12-11` on f23ba94.
- `docs/APPENDIX_STATISTICAL_ANALYSIS_PLAN_CERTIFICATION.md`.

### Fixed

- **Stale tests** brought in line with the code (#47).
- **Provenance ledger** refreshed after verification: Appendix S4's analysis digest, and the
  figure3 roster digest (the figure was not regenerated; its De-clustered stage is still open).
- **Manuscript counts** now read the roster (fielded pairs and clinicians), and Table 1 is built
  from the roster with a checked join.
- **Erratum (amendment 19, `SAP.lock` 2026-12-11-e1).** Text had said the December amendments were
  made before any outcome data existed. The repository record shows collection complete on
  2026-12-03 and pooled outcome processing in quality assurance from 2026-12-02. The provenance
  text now records the PI's corrected attestation; no method changed.

## 2026-12-07

### Fixed

- **The two halves of the database did not match.** After the migration, eleven of the thirteen
  new fields were blank on all 279 hand-entered records and populated on all 525 imported ones.
  A field complete on two thirds of the rows looks authoritative and is not. The backfill now
  fills every new field derivable for an existing record -- `call_outcome`, `source_notes`,
  `source_call_date`, `business_days`, `reconciliation_status` and `review_required` on top of
  the original three -- and `study_call_id`, `npi`, `insurance_arm`, `call_outcome`,
  `data_source`, `reconciliation_status` and `review_required` are now complete on all 804.
  Applied to production; **0 caller-field differences** across all 279 records against the
  pre-migration backup. A `stopifnot` fails the build if a caller-entered column ever enters
  that file, because `overwriteBehavior=normal` does not protect against a non-blank wrong value.
- **A verification trap worth knowing.** The first check reported `notes` changed on 7 records.
  It had not: `open(path)` without `newline=''` makes Python translate `\r\n` to `\n` inside
  quoted CSV fields, while an API response read as a string keeps `\r\n`. The diff was in the
  reader. Documented in `docs/APPENDIX_REDCAP_MIGRATION.md`.

## 2026-12-03

### Added

- **Continuous data-quality checking** (`qc_redcap.py`, `docs/APPENDIX_REDCAP_QC.md`). Asks a
  different question from the migration verifier, and uses **only REDCap as its own witness**
  -- no spreadsheet, no master dataset -- so it keeps working every day after the migration is
  a memory. The verifier compares against a frozen snapshot and treats any call Taylor enters
  tomorrow as drift; this one cannot. 28 checks: cross-field contradictions (a Medicaid refusal
  carrying an appointment date, a BCBS record answering the Medicaid question, an unreached
  office with transfers or a call time), structural problems (a slot held twice, a slot outside
  1-800, incomplete forms), and entry patterns that are usually mistakes (identical call
  timestamps, an appointment date typed into free-text notes, initials spelling variants).
  Exits 1 on any HIGH finding; `--selftest` asserts every check fires against synthetic records.
- **GUI export path** (`export_redcap_for_exploratory.py`, `export_redcap_rds.R`). Coded radios
  become codebook LABELS, because "Yes they accept Medicaid" groups and charts correctly in a
  GUI and `1` does not; raw codes are kept alongside for the three fields the analysis keys on.
  Split into two scripts for an environment reason worth recording: `~/R/library` here is built
  for R 4.6 while the framework's `Current` symlink points at 4.4, so `library()` segfaults
  from the command line.
- **Backfill for the hand-entered records** (`09_redcap_backfill_existing_*.csv`, emitted by
  `build_master_reconciled_dataset.R`). `04_redcap_import` populates `study_call_id`, `npi` and
  `insurance_arm` for NEW encounters only, which would leave the insurance arm -- a new field
  nobody can derive by eye -- blank on all 275 encounters Taylor keyed in. A half-populated
  field reads as authoritative, which is worse than an empty one. Keyed on the real record_id
  and built from the export rather than the master, because a slot held by two records needs a
  row for each. **Not yet uploaded.**

### Changed

- **The migration was performed.** Production 40415 went from 279 records to **804 over all 800
  planned encounters**: dictionary 18 -> 31 fields (originals byte-identical), 4 re-points with
  record ids preserved, 525 additions. 0 value drift, 0 records on unknown slots,
  `ownership`/`pair_id` populated on 0 records. New ids 283-807, mapped in
  `13_production_id_mapping.csv`. Recorded in `docs/APPENDIX_REDCAP_MIGRATION.md`.
- **The dictionary had to go through the web UI.** REDCap's metadata API refuses outright while
  a project is in Production status -- `"This method cannot be used while the project is in
  Production status"` -- regardless of Draft Mode. Draft Mode exists for exactly this and
  auto-approved the 13 additive fields.

### Fixed

- **`outputs/` was not gitignored.** The blanket `*.csv` rule covered the exports themselves but
  not the `.md` draft naming Taylor and the slots she has to correct, nor the `.rds` of a full
  export carrying `initials`. Both were committable. The whole directory is excluded now, as
  `recovery/` already is.

## 2026-12-02

### Added

- **Spreadsheet → REDCap migration, built and verified** (`build_master_reconciled_dataset.R`,
  `adjudicate_exceptions.R`, `validate_independently.R`, `verify_redcap_after_import.R`,
  `build_migration_package.R`, `R/redcap_reconcile.R`, `docs/APPENDIX_REDCAP_MIGRATION.md`).
  The callers' workbook records an encounter in four free-text columns; REDCap stores it across
  six coded fields, and nothing wrote the translation down. `R/redcap_reconcile.R` holds it as
  pure functions **derived** from the 272 encounters already keyed in by hand, not designed:
  both sides are known for those, so the mapping is observable.
  Nothing was written to production project 40415.
- **Independent validation that shares no code with the pipeline** (`validate_independently.R`).
  Deliberately does not source `R/redcap_reconcile.R`. The builder, verifier and tests share one
  copy of the mapping — right for maintenance, wrong for assurance. It re-reads the raw workbook
  and re-implements its own parsing. Reports 0 field-level disagreement.
- **109 reconciliation tests** (`tests/testthat/test-master-reconciliation.R`). Includes a gate
  that re-derives the mapping from the live export and fails if it stops reproducing the hand
  coding, and a read-back of the emitted import file for literal `"NA"` strings.
- **`readxl` recorded in the lockfile** (`config/dependencies.lock`). The completeness gate
  caught it the same day it was introduced.

### Fixed

- **456 appointment dates were being silently dropped.** The Notes column mixes prose and dates,
  so `readxl` types it `character` and every date cell arrives as an Excel serial (`"46336"`).
  Parsed as prose, no date is found — and the Notes column *is* where the appointment date
  lives, so this was the entire primary outcome for those encounters. Decoding is corroborated
  against REDCap's own `appdate` in 112 of 117 overlapping cases.
- **A one-year typo across 43 encounters.** Slots 344–386 read `2025-09-23`; 18 of the 19 keyed
  into REDCap hold `2026-09-23`, and the project did not exist until 2026-07-05. Sixteen
  not-yet-entered encounters would have imported a wait time inflated by exactly 365 days.
  `test-redcap-instrument.R` has asserted since August that `calldate1` has no maximum date "so
  a mistyped year is accepted" — the gate was right and nothing had acted on it.
- **`readr::write_csv` was emitting the literal string `"NA"`** into 451 `notes` and 71 `appdate`
  cells (its default is `na = "NA"`). REDCap stores that as text in a free-text field and
  rejects it in a coded one. Every write now passes `na = ""`, with a test that reads the file
  back.
- **Four encounters reported missing were recovered.** Slots 436, 575, 758 and 777 sit under the
  Medicaid slot code of the same physician, 400 lower: `medicaid_status=3` on a Medicaid-range
  slot, vacant partner, and an `appdate` matching the partner's sheet date exactly in all four
  cases. Emitted as an update preserving `record_id`, never a delete and re-create.
- **"176 complete matched pairs" overstated the analysable set.** A pair holds four encounters
  (2 clinicians × 2 arms), so "2+ wait times" is satisfied by both arms of one clinician. The
  strict count — both clinicians contributing — is **137**. Caught by the independent validator
  against the pipeline's own report.
- **`recovery/` is now gitignored in full.** The blanket `*.csv` rule did not cover the `.md`
  reports, which name individual physicians and pair ownership to record ids.

### Documented

- **REDCap API behaviour, probed live** (`docs/APPENDIX_REDCAP_MIGRATION.md`). Every invalid
  value is rejected with the prior value preserved; a batch is atomic per call;
  `overwriteBehavior=overwrite` **erases** blank-celled fields where `normal` ignores them;
  `forceAutoNumber=true` still requires a non-empty placeholder `record_id`; creating a project
  over the API needs a 64-char Super API Token (HTTP 403 without). Probed with a disposable
  record that was created, verified and deleted, leaving the project in its exact prior state.

### Fixed (migration rehearsal, PID 41910)

- **The re-point and additions files overlapped.** The import is built from an export in which
  the re-point destinations are still vacant, so it re-added slots 436/575/758/777 while the
  re-points moved records into them -- four doubled slots, and slot 377 (vacated by its
  re-point) left empty. Sequencing the two uploads does not fix it. `build_master_reconciled_dataset.R`
  now takes `--repoint=` and applies the moves before deciding what to import.
- **Four new fields were imported as labels, not codes.** `insurance_arm`, `call_outcome`,
  `data_source` and `reconciliation_status` are radios; the builder wrote "Medicaid" where
  REDCap wanted "1". All 2112 cells rejected, batch rolled back atomically. Encoders added to
  `R/redcap_reconcile.R`, checked against the emitted dictionary rather than a copy of the list
  -- a value inside the choice list but meaning the wrong thing is accepted silently.
- **Re-pointing onto an occupied slot was accepted silently.** A typo in that file moves one
  physician's encounter onto another with no error anywhere. Six guards added: destination in
  1..800, destination vacant, no duplicate source or destination, record exists.
- **A 528-row import exceeds the CDN limit in front of REDCap** and returns an Akamai error
  page -- but the import still COMMITS, so the response is lost rather than the data.
  `redcap_api.py` chunks at 75 rows; each chunk is its own atomic transaction.
- **The reconciliation tests ran nowhere in CI.** The file skipped wholesale without a
  `recovery/migration_*` directory, which is gitignored and so never present in CI -- date
  parsing, exclusion coding and the encoders went untested on every commit. Only the
  artifact tests skip now, and the file is promoted to `tests/BLOCKING` (nodata).

### Fixed (QA sweep, 2026-12-02)

- **The post-import verifier passed a catastrophically duplicated database.** Re-importing the
  additions file creates a second copy of every row -- `forceAutoNumber=true` never updates,
  and REDCap has no natural key to dedupe on. The rehearsal project went to 1329 records and
  529 doubled slots, and `verify_redcap_after_import.R` reported **"PASS: no drift"** and exited
  0. Duplicates had been excluded from the value comparison so the four known ones would not
  fail the gate, and were never made a failure in their own right. It now fails on any
  duplicated slot the reconciliation did not already know about, naming them and the likely
  cause.

- **The primary outcome was being computed in CALENDAR days.** `SAP.lock` prespecifies
  `business_days ~ pe * medicaid + ...`. The two agreed on only 48 of 578 encounters; calendar
  days overstated the outcome by 13.3 days on average (median 35 vs 24), a ~47% inflation.
  R/analysis_gates.R had already written down exactly this failure -- "a hand-rolled
  `as.numeric(appt - call)` ... counts calendar days, includes weekends, and is off by the
  inclusive/exclusive boundary" -- and shipped `gate_business_days_correct()` to catch it.
  The field is now `business_days`, computed by `mysterycall_count_business_days()`, and that
  gate runs inside the builder so a regression fails the build.
- **The import carried the study's exposure into the caller's instrument.** `ownership` and
  `pair_id` were being written for 525 records. docs/APPENDIX_RECORD_BLINDING.md records that
  this project was unblinded once by its own record ids and that marking `ownership` @HIDDEN
  "was ineffective": @HIDDEN governs the data-entry form, not exports, and the caller still
  placing calls holds Full Data Set export rights on this instrument. Every hand-entered record
  leaves ownership blank. Both fields are now excluded from the import --
  `build_study_database_from_redcap.R` resolves them from the slot crosswalk, so the exposure
  never needs to live in the instrument at all.

## 2026-09-05

### Added

- **Row-level data contract** (`config/row_contract.yml`, `R/row_contract.R`). `analysis_manifest.csv`
  governs columns; nothing governed rows. Ten rule types over five artifacts plus two
  cross-artifact key agreements: row counts, uniqueness, value domains, matched-pair size AND
  balance, record-id coverage of 1..800, and that three artifacts describe the same 400
  clinicians. Runs in CI, because the calling artifacts are committed.
- **Manuscript claims registry** (`manuscript/manuscript_claims.csv`). The 2026-08-24 provenance
  audit made machine-readable: 31 claims with artifact, locator, value, provenance status, source
  and verification date. Checked in both directions on every commit.
- **Estimand drift report** (`R/estimand_drift.R`, `docs/ESTIMAND_DRIFT_REPORT.md`,
  `config/derived_estimands.csv`). Compares what `SAP.lock` names against what
  `primary_analysis.Rmd` reports and what the manuscript prints. Reads declarations only, so it
  runs where the analysis cannot.
- **Dependency lockfile** (`config/dependencies.lock`, `R/dependency_lock.R`). 39 records: 31
  CRAN, 2 GitHub with resolved SHAs, 6 PyPI, plus both interpreter versions. Completeness is
  gated; version equality deliberately is not.
- **CI contract** (`config/ci_contract.yml`). What CI must enforce, in a form a non-R-reader can
  audit: triggers, the command it must run, a step-timeout ceiling, and which test files may
  never leave `tests/BLOCKING`.
- **Manuscript rendering in CI** (`.github/workflows/manuscript.yml`). Renders
  `manuscript_cite.md` completely through pandoc and fails on an unresolved citation, which
  pandoc itself renders as `**key?**` and exits 0 on.
- **REDCap API pull** (`redcap_pull.R`). Produces `redcap/redcap_raw_export_800.csv`, the input
  `build_study_database_from_redcap.R` names and nothing produced. Checks the payload, not just
  the HTTP status.
- **Study-staff deidentification guard** (`config/staff_name_hashes.txt`,
  `tests/testthat/test-staff-deidentification.R`). Salted hashes, so the repository can detect a
  real name without containing one.
- Two README figures built from repository state (`make_contract_figures.py`), stdlib-only SVG.
- Appendices: `docs/APPENDIX_REPOSITORY_CONTRACTS.md`, `docs/APPENDIX_DEIDENTIFICATION.md`,
  `docs/APPENDIX_DEPENDENCIES.md`.

### Fixed

- **Real study-staff given names removed from a test fixture.** They sat in
  `test-pipeline-output-regression.R` as the `initials` input and again in the expected `caller`
  output. REDCap labels that field "Name of person completing form", so caller identity is data
  the study collected about a person.
- **Wrong REDCap form name in the record load.** `redcap_import_ready_200.csv` and
  `build_200_redcap_import.R` named `acost_three_dx_urogyn_2_complete`, the form of a different
  study. REDCap silently ignores a completion column for a form it does not have, so all 800
  records would have imported with none marked complete. Found by the row contract on its first
  run; project 40415 held zero records, so nothing had been loaded under the wrong name.
- **Six unregistered Abstract placeholders** declared (`MC026`-`MC031`). The audit named five in
  prose; four were registered.
- **A real REDCap export was committable.** `.gitignore` un-ignores `redcap/` wholesale, so an
  export carrying `initials` could have been committed. Re-ignored by name.
- `config/derived_estimands.csv` was silently excluded by the blanket `*.csv` rule; `config/*.csv`
  is now excepted as a class. Caught by CI.
- `matplotlib` declared in `requirements.txt`. `make_readme_figures.py` has always needed it.
- Two scanner defects in `R/dependency_lock.R`: `sprintf("%s::%s")` read as a package named `s`,
  and the scanner reading its own test fixtures back as dependencies.
- `write_drift_report()` joined an absolute path to root, writing a `tmp/` directory inside the
  repository.

### Changed

- `test-staff-deidentification.R` scans **tracked** files rather than the working tree. Once a
  legitimate gitignored REDCap export exists locally, a working-tree scan would have turned the
  gate red on every machine holding one.

### Notes

- Blocking suite grew from 283 to 545 expectations across 22 files, all runnable without cohort
  data.
- The committed REDCap data dictionary was verified field-by-field against a live API pull of
  project 40415 on 2026-09-04: 18 fields, zero differences. The project holds zero records.

## 2026-08-29

### Added

- **Comparator validation against Medicare enrollment records** (`pecos/`,
  `data/comparator/`, `docs/COMPARATOR_ADJUDICATION.md`). Reconstructs each clinician's
  organisational affiliation from PECOS reassignment and the CMS Doctors and Clinicians
  National Downloadable File, using PAC ID as the entity key and resolving the organisation at
  the *sampled office* rather than aggregating across affiliations. Adjudication table covers
  1,845 clinicians across the fielded frame, the 459-pair eligible universe, and the full PE
  roster.
- **Supplementary Appendix S3** (`manuscript/appendix_comparator_validation.md`) — the
  comparator validation, written for publication. First document here whose every reported
  count is recomputed from its artifact at test time.
- **Supplementary Appendix S4** (`manuscript/appendix_analytic_provenance.md`) — analytic
  output provenance and model diagnostics: adjusted cell means, effect estimates on the
  prespecified reporting scale, the commercial-arm derivation, and convergence gating.
- **`gate_convergence()`** (`R/analysis_gates.R`) — blocks the analysis unless every fitted
  model converged, has a positive-definite Hessian, and carries no boundary random-effect
  variance. Applied to all three prespecified fits before any quantity is read from them.
- Adjusted cell means and prespecified effect estimates in `primary_analysis.Rmd`, computed on
  the reporting scale `SAP.lock` names and persisted rather than transcribed.
- **Independent verification implementations** (`pecos/verify/`) — the PECOS chain resolved a
  second time by external sort-merge relational joins, and the DAC file parsed a third time in
  Perl, with an exact comparison tool that exits non-zero on any disagreement.
- **`docs/PRIOR_ANALYSIS_SURVEY.md`** — survey of every mystery-caller analysis on this machine
  and the external drive, what was taken from each, and what was deliberately not taken.
- README figures 4 and 5: comparator status, and sampled-office against owning-organisation
  practice size. `test-readme-figures.R` requires every referenced figure to exist, to be no
  older than the artifact it plots, and to match the README's headline counts.

### Fixed

- **Blank-organisation selection defect.** A DAC row with an empty `org_pac_id` records *no*
  organisational affiliation; the first builder selected such rows when they matched the
  sampled office, discarding the organisation-bearing rows at the same address for 74
  clinicians (29 fielded controls), one of whose only organisation was a PE platform. The
  contamination count was understated as a result.
- **Comparator artifacts were never committed.** `git add -A data/comparator` added nothing:
  `.gitignore` blankets `*.csv` and `*.json` and `git add` skips ignored paths silently. The
  scripts, the appendix, and a blocking test reading the data all shipped without the data.
- **Stale `mysterycall` install.** `assign_blinded_slots()` delegates to
  `mysterycall_assign_blinded_slots()`, added upstream in 42d66d92, but the installed build was
  from af004a1 and lacked it — 5 failures and 8 errors on `origin/main`, independent of any
  local change. Resolved by updating the installed package, not by forking the function back.
- Two provenance contracts that were satisfied by an unrelated line rather than by the thing
  they guard, and an unanchored absence assertion, all found by mutation rather than reading.

### Changed

- `manuscript/PROVENANCE.csv` now admits non-figure publication outputs and a `verified`
  status. The invariant that every figure must be registered is unchanged and asserted first;
  only the reverse direction was relaxed, and a registered output missing from disk now fails.
- `pecos/classify.py` removed in favour of `pecos/build_comparator_adjudication.py`: it carried
  the blank-organisation defect, and two live implementations of one classification is the race
  `docs/CANONICAL_SOURCES_AUDIT.md` exists to prevent.

### Known issues

- **59 of 200 fielded controls (29.5%)** bill through a CMS organisation that also contains a
  clinician from this study's own PE roster. Affirmative evidence of independent private
  practice exists for **23 of 200**. Redrawing from the eligible universe is worse (47.9%).
  Undecided; the cohort, pairs, REDCap, caller materials, `SAP.lock` and manuscript are
  unchanged.
- **18 inputs read by blocking tests are untracked**, so the suite can pass on the machine that
  built them and fail on a fresh clone — confirmed by running `origin/main` in a clean
  worktree. Enumerated by the advisory `test-blocking-inputs-tracked.R`, which prevents the
  list from growing. Several are provider rosters whose versioning is a data-governance
  decision.
- The Abstract declares co-primary outcomes; `SAP.lock` sets a single alpha with no
  multiplicity provision. Reported, not corrected.

## 2026-07-05

### Added

- Matched control pipeline: independent private-practice controls drawn from the CMS
  Doctors and Clinicians registry and 1-to-1 propensity-score matched to PE clinicians
  within a 10-mile, same-state radius (`build_matched_control_group_psm.R`,
  `export_control_candidates.py`).
- Fielded-sample selection: geographically balanced 200-pair draw via round-robin across
  states, capping Florida's over-representation (`build_200_redcap_import.R`,
  `subsample_300_pairs.R`).
- REDCap load files: `redcap_import_ready_200.csv` (records) and
  `redcap_physician_name_choices.txt` (800 physician-by-insurance dropdown choices;
  ids 1-400 Medicaid, 401-800 Blue Cross/Blue Shield, contiguous, no gaps).
- Google Sheets caller-list exporter, byte-identical R port of the earlier Python
  (`build_balanced_google_sheet.R`); contributed upstream to `mysterycall`.
- Study figures with `mysterycall` Green Journal styling: sampling/matching flow,
  geographic tile-map, negative-binomial power curves, a `simr` power curve, and
  illustrative results templates (`make_figures*.R`, `make_polish.R`, `fig3_simr.R`).
- Manuscript in `manuscript/`: reproducible pandoc source (`manuscript_cite.md`),
  verified bibliography (`references.bib`), AMA style (`ama.csl`), and a 12-point
  Times New Roman reference doc (`pandoc-reference.docx`).
- Geographic Sensitivity Analysis: added `run_geographic_sensitivity_analysis.R` script which calculates matching distances for the 200 fielded pairs and runs regression sensitivity at 10-mile, 5-mile, and 3-mile calipers.
- Longitudinal Churn Analysis: added `calculate_cohort_churn.R` script which queries the 83.7 GB NPPES DuckDB database on the external hard drive to compute historical clinician churn (entries, exits, and annual retention rates) for the 1,130 unique clinic locations in the study cohort.
- Additional Covariates: incorporated the CDC Social Vulnerability Index (SVI), state-level Medicaid-to-Medicare fee index ratios (from Kaiser Family Foundation), and local corporate practice density (within a 15-mile radius) into the statistical models, study database, and final calling sheets.
- Updated Documents: regenerated the Green Journal Word manuscript (`Manuscript_PE_OBGYN_GreenJournal_2026-07-05_19-07.docx`) and COMIRB protocol doc (`COMIRB_Protocol_PE_OBGYN_2026-07-05.docx`) to adjust the methods, tables, and regression results for the new covariates.

### Changed

- `physician_name` REDCap choices reformatted to a readable calling string
  (`Dr. Name, City, State, Phone: ..., NPI: ...`) with `id: N` shown at both ends,
  contiguous numeric codes, and one option per physician-by-insurance combination.
- Manuscript: expanded to 12 primary-source-verified references with an auto-numbered
  AMA list; set to 12-point Times New Roman throughout; prose written without en or
  em dashes (dashes retained only in references and citation ranges).

### Fixed

- Reconciled cohort counts across the manuscript (26 states, 511-pair pool, 200 fielded).
- Replaced a misattributed ophthalmology citation with the verified Braun et al.,
  *Ophthalmology* 2024 Medicare-spending study (found by code review).
- Made the manuscript reproducible from the repo by committing the pandoc source and CSL
  (previously only in an ephemeral scratchpad).
