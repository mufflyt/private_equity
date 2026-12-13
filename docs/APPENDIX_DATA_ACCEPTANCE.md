# Data acceptance: the REDCap export and the PI's rulings

Counts only. Record-level detail, the caller query sheet and the exclusion ledger are private
and are not in this repository. **Status on 2026-12-13: not yet accepted; no outcome analysis
has been run.**

## 1. The record-to-clinician linkage

The export pulled through the REDCap API on 2026-12-12 (sha256 `053cc29d...0bc4`) holds 804
records. REDCap's `record_id` is an autonumber; the call slot (1 to 800) that the crosswalk
resolves to a clinician and a payer is the code of the `physician_name` dropdown.

| Evidence | Value |
|---|---|
| Records whose `record_id` equals their slot | **4 of 804** |
| `record_id` range | 1 to 807 |
| Slots present | 800 of 800 |
| The export's own NPI field equal to the crosswalk's NPI for the slot | 804 of 804 |
| The export's insurance arm equal to the crosswalk's payer for the slot | 804 of 804 |

The original import joined on `record_id`. That join was invalid: it would have attached
nearly every outcome to a different clinician. It stopped only because record numbers above
800 exist. Corrected in pull request #64; the PI accepted the correction on 2026-12-13.

## 2. Records, slots, calls, denominators

These are different quantities and were being conflated.

| Quantity | Count | Note |
|---|---:|---|
| Raw records | 804 | |
| Unique call slots | 800 | 400 clinicians, one Medicaid and one commercial slot each |
| Duplicate records | 4 | slots 7, 300, 708, 740 hold two records each |
| Records with an include code (0, 7, 9, 10) | 655 | |
| Records with another exclusion code | 142 | 138 once one record per slot is kept |
| Records with no exclusion code | 7 | |
| Appointment dates recorded | 576 | 575 on calls coded 0; 1 on an uncoded call |

**Why "142" and "145" both appeared.** Three different counts:

- 142 raw records carry an exclusion code outside the include set.
- 142 slots are dropped from the obtainment set by `mysterycall_prepare_calls()`: 138 with such
  a code, 3 uncoded and not reached, and 1 coded "included" but recorded as not reached. The
  equality with the first 142 is a coincidence.
- 145 slots are "not include-coded": the 138 plus all 7 uncoded slots. The by-ownership totals
  (69 and 76) were of this quantity.

**Appointment dates against the outcome definition.** The outcome is "an appointment date was
offered on an included, reached call". Of 576 dates, 574 satisfy that outright. Two do not and
are not counted either way until adjudicated: one sits on a call with no exclusion code, one on
a call recorded as not reached. An appointment date does not override a missing or
contradictory classification.

## 3. PI rulings on protocol deviations (2026-12-13)

Calls with the following deviations are **retained**. None was a prespecified exclusion in
`SAP.lock`. Each is flagged per call by the import (`dev_*` columns) and counted in a deviation
ledger written beside the database. Counts below are from a trial build and are provisional
until the final export.

| Deviation | Calls | Clinicians |
|---|---:|---:|
| Insurance order the reverse of the assignment | 364 | 182 |
| Two calls on the same day | 18 | 9 |
| Two calls under 48 hours apart (includes same day) | 24 | 12 |
| No call time recorded | 525 | 322 |
| Call time outside 08:00 to 17:00, or 12:00 to 13:00 (as stored; time zone unresolved) | 57 | 52 |
| No caller recorded | 525 | 322 |

**Assigned versus actual insurance order.** 212 clinicians were assigned Medicaid first and
188 commercial first. In fact the Medicaid call was first for all 391 clinicians whose calls
fell on different days; none had the commercial call first; 9 had both on one day. Medicaid
calls were placed on 24 to 25 August and 23 to 25 September 2026, commercial calls mostly two
days later. The randomised order was not implemented, and payer is confounded with call order.

**The callers' original spreadsheet** was examined. It records no call time and no caller, so
neither can be recovered from it. It was used as a contemporaneous second source for the
queries to the caller.

## 4. Supplementary and post hoc analyses (prepared, not run)

`supplementary_sensitivity.R` is separate from the frozen plan, labels every row, and refuses to
run until the primary analysis has been run.

| Label | Analysis |
|---|---|
| SUPPLEMENTARY S1 | adjust for the clinician's second call. Not estimable in these data: the second call is always the commercial one |
| SUPPLEMENTARY S2 | clinicians whose two calls were at least 48 hours apart |
| SUPPLEMENTARY S3 | clinicians whose assigned order was the order actually used |
| POST HOC P1 | incorrect telephone numbers counted as unsuccessful access attempts: obtainment across all assigned attempts, beside the primary result, which is conditional on reaching the appropriate office |

## 5. Open before acceptance

- Caller queries: four duplicated slots, seven uncoded records, one refusal with an appointment
  date, two commercial calls with a Medicaid answer, and two further contradictions and fifteen
  date conflicts found against the spreadsheet.
- Final export, checksum, reconciliation, signed checklist.

## 6. Clarification of 2026-12-13: when pair eligibility is decided

`primary_analysis.Rmd` removed excluded calls and then kept the pairs in which every remaining
row was eligible. A pair whose ineligible member had no surviving call was thereby admitted: 181
pairs on a trial build, where the plan's analytic population is 156. The principal investigator
approved the correction on 2026-12-13: the document now identifies the eligible pairs on every
fielded call row before the exclusion step. This clarifies how the frozen plan is carried out.
`SAP.lock` (sha256 `cdb6da72…`), the analytic cohort of 156 pairs, and the tags
`sap-freeze-2026-12-11` and `sap-freeze-2026-12-11-e1` are unchanged.

## 7. Adjudication without the caller (PI ruling, 2026-12-13)

The person who made the calls could not be reached to answer the queries. The principal
investigator set the rules below before any outcome was examined by ownership, and they were
applied identically to both arms. Nothing was changed in REDCap; the export is the one of
2026-12-12 (sha256 `053cc29d…0bc4`). The two signed ledgers are held with the confidential
study files, not in this repository, because each row concerns one call.

| Problem | Rule | Calls |
|---|---|---|
| Two records on one slot, identical | keep one copy | 1 slot |
| Two records on one slot, one agrees with the original spreadsheet | keep that record | 2 slots |
| Two records on one slot, neither fully agrees | exclude the call | 1 slot |
| No exclusion code recorded | outcome not determinable; exclude the call | 6 further calls |
| Fields that contradict one another (refusal with an appointment date; not reached with an appointment date) | exclude the call; the date is not counted | 2 calls |
| Spreadsheet and REDCap disagree on outcome or dates | REDCap stands; conflicts are counted, not edited | 1 outcome, 15 and 29 dates |
| Medicaid answer filled in on a commercial call | ignored; outcome unchanged | 2 calls |
| Caller identity and call time | remain missing | 525 calls |

Nine calls carry adjudication code 99 in `exclusions`, with the REDCap code kept in
`exclusions_redcap`. Code 99 is outside the include set, so the analysis treats these as
excluded calls and reports them.

### Accepted database

| Check | Result |
|---|---|
| 800 slots, each held by one record | pass |
| Slots 1 to 400 Medicaid, commercial slot = Medicaid slot + 400 | pass |
| 400 clinicians, one call per payer, arm as on the roster | pass |
| 200 pairs, one PE and one control each | pass |
| Outcome present exactly on include-coded calls; a wait time exactly where an appointment was obtained | pass |

| Denominator | All fielded | Analytic population |
|---|---|---|
| Pairs | 200 | 156 (all with at least one included call) |
| Calls with an outcome | 653 (322 Medicaid, 331 commercial) | 562 (276 Medicaid, 286 commercial) |
| Calls with a wait time | 573 | 495 |
| Pairs with both, one, no Medicaid call included | | 122, 32, 2 |

Calls without an outcome: 147 (77 PE, 70 control; *P* = 0.58): wrong number or office 129,
adjudicated 9, closed medical system 5, not answered or busy 2, voicemail 1, hold over five
minutes 1.

Deviations, all retained (calls / clinicians): order reverse of assignment 366 / 183; same day
14 / 7; under 48 hours 20 / 10; no call time 525 / 322; outside the calling window 56 / 52; no
caller recorded 525 / 322.

## 8. The frozen analysis was run (2026-12-13)

After acceptance, `primary_analysis.Rmd` was rendered unmodified on the accepted database at
commit `286513d`, under `SAP.lock` sha256 `cdb6da72…2f03`. Every gate passed. Call-level outputs
stay out of the repository.

| Analysis | Estimate (95% CI) | *P* | Holm *P* | Calls | Pairs |
|---|---|---|---|---|---|
| Primary obtainment, Medicaid calls, OR for PE | 0.65 (0.37 to 1.16) | 0.15 | 0.29 | 276 | 154 |
| Primary wait time, ownership-by-insurance IRR | 1.07 (0.78 to 1.46) | 0.68 | 0.68 | 495 | 156 |
| Secondary obtainment interaction | not estimable (every commercial call to a PE clinician obtained an appointment) | | | 562 | 156 |

The supplementary and post hoc analyses (`supplementary_sensitivity.R`) were run afterwards and
are reported in the manuscript under those labels. The call-order adjustment is not reported:
the Medicaid call was first for all 393 clinicians whose calls fell on different days, so order
cannot be separated from insurance type.
