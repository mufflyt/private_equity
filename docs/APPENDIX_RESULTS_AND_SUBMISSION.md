# Appendix: results, the journal submission, and the PI rulings of 2026-12-13

This records what happened between the accepted database and the submission-ready manuscript
for *Obstetrics & Gynecology*. Everything below is reproducible from the repository plus the
gitignored study files on the study machine. Call-level data are not in the repository.

## 1. From accepted data to results

| Step | Where | Outcome |
|---|---|---|
| Export | REDCap 2026-12-12 (sha256 `053cc29d…0bc4`), 804 records | not modified |
| Adjudication | two signed ledgers, held with the confidential files | 4 duplicate records retired; 9 calls excluded as code 99 |
| Acceptance | `docs/APPENDIX_DATA_ACCEPTANCE.md` §7 | 800 slots, 400 physicians, 200 pairs; all checks pass |
| Pair eligibility | `primary_analysis.Rmd` (PR #66) | decided before exclusions: 156 pairs |
| Frozen analysis | `primary_analysis.Rmd`, `SAP.lock` sha256 `cdb6da72…2f03` | every gate passed |
| Supplementary and post hoc | `supplementary_sensitivity.R`, `posthoc_counterfactual.R` | labelled; online appendix only |

A single caller, a physician on the study team (Taylor Gilbert, MD, née Gatson), placed all 800
calls. The 525 calls loaded from her spreadsheet carry a date but no clock time.

## 2. Results as reported

Denominator for every obtainment and refusal figure: calls on which the caller reached a live
person at the intended office, the same for Medicaid and commercial calls.

| | PE-backed | Non-PE |
|---|---|---|
| Medicaid offered an appointment | 108 of 148 (73.0%) | 103 of 128 (80.5%) |
| Medicaid refused outright | 40 of 148 (27.0%) | 23 of 128 (18.0%) |
| Commercial offered an appointment | 154 of 154 (100%) | 130 of 132 (98.5%) |
| Commercial refused over insurance | 0 of 154 | 0 of 132 |
| Medicaid within 15 business days | 36 of 148 (24.3%) | 43 of 128 (33.6%) |
| Commercial within 15 business days | 53 of 154 (34.4%) | 45 of 132 (34.1%) |

- Primary obtainment, Medicaid calls: OR 0.65 (95% CI 0.37–1.16), Holm-adjusted *P* = .29;
  absolute difference −7.5 percentage points (−17.5 to 2.4).
- Primary wait-time interaction: IRR 1.07 (0.78–1.46), Holm-adjusted *P* = .68; adjusted mean
  waits 25.6–27.1 business days in all four cells; median 24 (IQR 10–39) among 495 offered.
- Secondary obtainment interaction: not estimable (154 of 154 commercial calls to PE-backed
  physicians obtained an appointment).

**Power.** The obtainment comparison was planned around 41% vs 72.5% obtainment (a 31.5-point
gap); 7.5 points were observed. The wait-time interaction was planned with 71% power at 200
pairs and has 68% at the 156 analysed. The study was not powered for the difference observed,
and the manuscript says so.

## 3. The submission

| File | Built by | Checked by |
|---|---|---|
| `manuscript/submission/og_manuscript.md` (text) | by hand | `build_og_submission.py` limits; `test-submission-numbers.R` |
| Table 1 (`og_table1.md`) | `make_table1.R` via `mysterycall_table1()` | no cell typed |
| Figure 1, flow of the 800 calls | `make_flow_and_map_figures.R` | `mysterycall_flow_spec()` refuses a flow that does not close |
| Figure 2, call outcomes and cumulative access | `make_flow_and_map_figures.R` | counts computed, none typed (test S5) |
| Appendix figures 6–9 | `make_outcome_figures.R`, `make_appendix_figures.R`, `posthoc_counterfactual.R` | drawn from accepted artifacts only |
| Online appendix (`og_appendix.md`) | `build_og_submission.py`, generated from `manuscript_cite.md` plus the hand-written appendix files | cannot drift from the full-length manuscript |
| Word files | `build_og_submission.py OUTPUT_DIR` (Quarto's pandoc, AMA style shipped in `manuscript/submission/`) | build fails on any pandoc warning |

`build_og_submission.py` refuses to build over the journal's limits (text 3,000 words, abstract
300, précis 25, title 100 characters, 30 references, five tables and figures combined) and
checks every "n of N (x%)". At the close of 2026-12-13: text 2,830 words, abstract 297,
18 references, five display items.

`tests/testthat/test-submission-numbers.R` (blocking) recomputes every key number from the
accepted database and result objects and requires it, identically, in the Abstract, Results and
tables; refusal rates for both insurance types come from `mysterycall_two_arm_rate()` on one
shared denominator.

## 4. PI rulings of 2026-12-13 reflected in the text

- Platforms are pooled; no platform-specific result is shown. The prespecified
  leave-one-platform-out analysis is one sentence giving its range.
- "Physicians" (or obstetrician-gynecologists), not "clinicians", for the study population. Of the
  400 called, one was a certified nurse-midwife and four had no recorded credential; all five
  were among the 45 excluded by the eligibility rules.
- No claim of priority.
- The post hoc Results subsection is removed from the manuscript and kept in
  `manuscript/submission/og_removed_posthoc.md`; the analyses remain in the online appendix.
  The 15-business-day comparison is reported descriptively with the wait-time results; the
  Limitations state it was not prespecified.
- The Abstract and Discussion lead with refusal, not delay. The Discussion compares the study
  with the urology and dermatology private equity mystery caller studies and with the PI's own
  general and subspecialty OB/GYN studies, and with the 2024 federal Medicaid managed care rule.
- The statement that the caller was unavailable for data queries is removed.

## 5. Upstream: mysterycall

Five functions were added to mysterycall from this study (mysterycall #308, #309, merged
2026-12-14 UTC): `mysterycall_rate_table()` (rates over one shared, named denominator),
`mysterycall_protocol_deviations()`, `mysterycall_eligible_pairs()`,
`mysterycall_apply_adjudication()` and `mysterycall_check_seeds()`. Each reproduces this study's
own result on its data (`docs/evidence/validate_mysterycall_guards.R`). This repository still
uses its own versions inside the frozen analysis; switching is the PI's decision.

## 6. Open before submission

Tracked in the investigator query sheet (study package, `OG_submission/`): IRB number and
determination; second author's surname and credentials; the AI-use statement; the caller's
training description; confirmation of the eligibility wording and the 511-pair matching run;
sensitivity analysis 7 (57 Medicaid calls); coauthor review. The caller has been asked to check
the findings against her records.
