## Appendix 5. Post Hoc Model-Standardized (Counterfactual) Estimates

This analysis was not in the statistical analysis plan. It was requested after the primary results were known and is reported as post hoc. It refits nothing: it uses the fitted primary obtainment model (Medicaid calls; ownership, the Social Vulnerability Index, and a random intercept for matched pair) and sets ownership to PE-backed, and then to non-PE, for the same calls. Each call keeps its own vulnerability index and its pair's estimated intercept. Intervals are the 2.5th and 97.5th percentiles of 10,000 draws of the fixed effects from their estimated sampling distribution, with pair intercepts held at their estimates; observed counts are treated as fixed.

| Population | Quantity | Estimate (95% CI) |
|:--------------------------|:------------------------------------|:------------------:|
| All 276 analyzed Medicaid calls | Obtainment if every clinician were PE-backed | 73.2% (64.2–80.6) |
| | Obtainment if every clinician were non-PE | 80.7% (71.1–87.4) |
| | Difference, PE-backed minus non-PE | −7.5 points (−17.2 to 2.9) |
| The 148 Medicaid calls to PE-backed clinicians | Observed obtainment | 108/148 (73.0%) |
| | Obtainment had the same calls gone to non-PE clinicians | 80.7% (71.1–87.4) |
| | Additional appointments under that scenario | 11 (−3 to 21) |

The standardized difference agrees with the absolute difference reported from the same model in the primary analysis (−7.5 percentage points; 95% CI, −17.5 to 2.4). These estimates describe what the fitted model implies. They are counterfactual only under the assumptions that the model is correctly specified and that there is no unmeasured confounding of ownership and appointment access; the study design supports neither assumption, and the confidence intervals include no difference.

![**Appendix 5 Figure.** Observed Medicaid obtainment for the 148 calls to private equity (PE)–backed clinicians, and model-standardized obtainment had the same calls gone to non-PE clinicians. Error bars are a Wilson 95% CI (observed) and a 95% simulation interval (standardized). Post hoc.](../../figures/fig_posthoc_counterfactual.png){width=3.5in}
