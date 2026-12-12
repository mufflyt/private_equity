# Appendix: mysterycall 1.7.1 and housekeeping after the freeze (2026-12-11)

This appendix records two things that happened after the statistical analysis plan was frozen
and its erratum tagged. Neither changes the plan, a frozen file, an estimand, a model or a test.

## 1. mysterycall 1.7.1 does not change this study's power curve

### What changed in the package

`mysterycall` 1.7.1 (tag `v1.7.1`, commit `f6c6010a59398a6c4df2a4f02ba170b3b2388055`) stops
treating a model fit that did not converge as a success. In 1.7.0 several functions counted any
fit that returned without an error. In the simulation functions this could inflate power, because
a non-converged fit still returns a p-value. The package now checks the optimizer code, the
Hessian and the standard errors, counts a failing fit as failed, and reports power two ways:

- over the fits that passed the check (`power`, with `n_valid`);
- counting every failed fit as a non-rejection (`power_failures_as_nonrejections`, with `n_sim`).

### Where this study calls the corrected code

One place: `make_figures.R`, section 3, calls `mysterycall_power_curve()` to draw the wait-time
power curve. The primary analysis (`primary_analysis.Rmd`) fits its models with `glmmTMB`
directly and computes cell means with `emmeans`; it does not call any corrected function.

### Comparison

The same call was run under 1.7.0 and under the corrected code (commit `14138e18`; later commits
before the release changed only documentation and two print methods this study does not use).
Script: `docs/evidence/power_curve_mysterycall_version_check.R`. No study data is read; the
curve is a simulation from stated design parameters (2 calls per physician, baseline mean 20
business days, theta 2, between-physician SD 0.3, 120 simulations per cell).

| Physicians | Rate ratio | Power, 1.7.0 | Power, corrected | 95% interval | Valid fits | Failed fits |
|---|---|---|---|---|---|---|
| 100 | 0.7 | 0.9250 | 0.9250 | 0.8636 to 0.9600 | 120 | 0 |
| 200 | 0.7 | 1.0000 | 1.0000 | 0.9690 to 1.0000 | 120 | 0 |
| 300 | 0.7 | 1.0000 | 1.0000 | 0.9690 to 1.0000 | 120 | 0 |
| 400 | 0.7 | 1.0000 | 1.0000 | 0.9690 to 1.0000 | 120 | 0 |
| 500 | 0.7 | 1.0000 | 1.0000 | 0.9690 to 1.0000 | 120 | 0 |
| 100 | 0.8 | 0.5667 | 0.5667 | 0.4773 to 0.6519 | 120 | 0 |
| 200 | 0.8 | 0.8333 | 0.8333 | 0.7565 to 0.8894 | 120 | 0 |
| 300 | 0.8 | 0.9500 | 0.9500 | 0.8952 to 0.9769 | 120 | 0 |
| 400 | 0.8 | 0.9750 | 0.9750 | 0.9291 to 0.9915 | 120 | 0 |
| 500 | 0.8 | 0.9833 | 0.9833 | 0.9413 to 0.9954 | 120 | 0 |

### Conclusion

All ten cells are identical. No simulated fit failed, so the two definitions of power coincide
and the figure does not change. The smallest sample reaching 80% power is unchanged: 100
physicians at a rate ratio of 0.7 and 200 at 0.8. No number in the README or the manuscript
depends on this curve changing, and none was edited.

This curve is a design illustration. The power figures quoted in the manuscript (71% at 200
pairs, 68% at the 156 analysed pairs with obtainment censoring) come from the study's own power
calculation, not from this call, and are not affected.

## 2. Housekeeping after the freeze

| Pull request | Merge commit | What it did |
|---|---|---|
| #51 | `f11f547` | Tracks `pe_obgyn_study_database.provenance.txt`: three lines giving the generation time, 1,397 rows and 459 matched pairs |
| #52 | `10c56ad` | Removes the `.gitignore` exception for `inst/frozen/geo_reference_fielded_cohort.csv` and adds a custody addendum to `inst/frozen/PROVENANCE.md` |

### The frozen geographic reference

`inst/frozen/geo_reference_fielded_cohort.csv` was recorded as missing on 2026-08-24. It has
been recovered and matches the recorded SHA-256
(`4e825fc798c034944a00a7d11fd15f71f830ff528b8f024cc00493d0d1bb01bc`; 918 data rows). It is kept
outside git. `inst/frozen/PROVENANCE.md` (2026-12-11 addendum) says how to obtain it, verify it
and confirm git ignores it. It has never been committed to any branch or tag.

Tests that read it (`test-frozen-geo-reference.R`, `test-matching-provenance.R`) run where a
verified copy is present.

### What did not change

- `SAP.lock`, `primary_analysis.Rmd` and every other frozen file.
- The freeze tags: `sap-freeze-2026-12-11` (commit `f23ba945`) and `sap-freeze-2026-12-11-e1`
  (commit `5cd4a1cb`).
- Any test or any file under `R/`.
