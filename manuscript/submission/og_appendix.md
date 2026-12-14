# Appendixes

Supplemental digital content for: Private Equity Ownership and Medicaid Appointment Access in Obstetrics and Gynecology

## Appendix 1. Supplemental Methods

### Cohort Identification and Matching

PE-backed OB-GYN clinics were identified using the PitchBook financial database to track acquisitions by major women's-health platforms, and each platform's active clinician roster was compiled from its public consumer directory. To construct a clean counterfactual, control candidates were drawn from the CMS Doctors and Clinicians registry and matched 1-to-1 to PE clinicians using a propensity-score matching pipeline. The comparison arm is therefore non-PE, not strictly independent: hospital-system and other large-organization settings were not excluded, and organization size was recorded only as a flag. We use "non-PE" for the comparison arm throughout and "independent" only for controls in organizations of 10 or fewer members, which a sensitivity analysis isolates; 23 of the 200 fielded controls met that definition by resolved organization size.

Three eligibility rules define the analytic population. They were specified after the cohort had been matched and fielded (statistical analysis plan amendment of 2026-08-24) and are applied at analysis, not before matching. A clinician is eligible with an MD or DO credential, an obstetrics and gynecology primary taxonomy code (the 207V family), and a platform other than five that cannot supply the appointment the study requests: four fertility practices, which are subspecialty referral settings, and one obstetric hospitalist group, which has no outpatient clinic. The platform rule is separate from the taxonomy rule because a clinician at a fertility platform can carry a generalist OB-GYN taxonomy. Separately, when the candidate pool was assembled, clinicians not observed practicing within two years of the most recent year covered by the CMS activity file had been excluded as likely to have left the practice. Forty-five of the 400 fielded clinicians (41 PE, 4 control) do not meet these rules. They were called with the rest of the cohort, and the primary analyses are restricted to the 156 pairs in which both members are eligible; a sensitivity analysis repeats them on all 200 pairs.

Each PE clinician was then matched 1-to-1 to a control drawn from the same state and within a 10-mile radius, requiring at least two eligible candidates inside that radius so that the selected control was chosen among alternatives rather than taken as the only option. Among those candidates, the control with the closest propensity score was selected. Propensity scores came from a logistic model of PE status on credential (MD vs. DO), gender, years in practice, and Open Payments activity as a proxy for industry engagement; state and the 10-mile radius were enforced as hard constraints on the candidate pool, while credential, gender, years in practice, and Open Payments entered through the score rather than as separate calipers. Gender was therefore balanced through the score and not matched exactly: 126 of the 200 fielded pairs, and 97 of the 156 analyzed pairs, are of the same gender. To limit within-office clustering, exactly one clinician was randomly selected per physical office location, defined by a normalized street address. From a matched pool of 511 pairs, we fielded 200 pairs (400 clinicians) in 26 U.S. states. Distances were measured between practice cities, not street addresses. Address-level de-duplication does not guarantee independent scheduling: the 400 fielded clinicians are reached through 398 distinct registered telephone numbers but only 387 distinct practice lines, because 11 lines are shared scheduling numbers serving 24 clinicians. In three matched pairs the PE clinician and the matched control share a practice line, and no fielded pair shares a street address. These relationships are recorded as analytic variables and addressed in prespecified sensitivity analyses (the public study repository). Because PE ownership was geographically concentrated, most heavily in Florida, the fielded sample was drawn to maximize representation across states rather than by simple random selection, so that no single market dominated the cohort.

### Contextual Covariates and Geographic Linkage

Neighborhood social vulnerability was measured with the Centers for Disease Control and Prevention/Agency for Toxic Substances and Disease Registry Social Vulnerability Index (CDC/ATSDR SVI), 2022 release, overall summary percentile ranking (`RPL_THEMES`). A pre-fielding audit of the covariate file established that the SVI values initially attached to the cohort could not be traced to any geographic linkage and were distributionally inconsistent with a percentile ranking; they were also absent for 94 of 200 control clinicians and no PE clinicians, so that missingness was almost perfectly associated with exposure (Fisher exact test, *P* = 5.1 × 10⁻³⁵). The variable was therefore reconstructed from source geography before any call was placed.

Reconstruction proceeded from each clinician's NPPES practice street address to a 2020 census tract using the U.S. Census Bureau batch geocoder, and from tract to `RPL_THEMES` using the CDC/ATSDR 2022 state files; the 2020 tract vintage is required because the 2022 SVI release is published on 2020 boundaries. Addresses the geocoder could not place were resolved, in order, by retrying with suite designators removed, by a second geocoder accepted only where it matched the address itself (rooftop or street-level, in the same state, with the same house number), and otherwise by an area-weighted mean over the census tracts intersecting the ZIP Code Tabulation Area. The linkage method is retained as an analytic variable so that geographic precision can be modeled or used as an exclusion criterion.

Reconstruction recovered SVI for 198 of 200 PE clinicians and 200 of 200 controls, 392 from an address-level census tract (343 distinct tracts) and 6 from the ZIP Code Tabulation Area mean, leaving 198 of 200 matched pairs complete. Missingness in the reconstructed variable is independent of exposure (Fisher exact test, *P* = 0.50). The standardized mean difference between arms on the measure is −0.15 (Welch *P* = 0.14). The original values are retained unmodified for provenance and are not used in any analysis. Additional tract- and county-level variables present in the source file were determined by the same audit to be simulated rather than measured; they are excluded from all analyses reported here. The audit, the reconstruction, and its validation are documented in full in the public study repository.

### Statistical Analysis

The hypotheses, outcomes and primary models were fixed before any call was placed. The analytic population was defined by amendment on the first day of calling, and three sensitivity analyses were added after data collection and before any outcome was examined by ownership; each is identified where it is reported.

All primary and secondary models are fitted on the analytic population: the 156 matched pairs in which both clinicians are eligible (statistical analysis plan amendment of 2026-08-24). The 44 pairs with an ineligible member were called but enter only the sensitivity analysis that repeats the primary analyses on all 200 pairs. The two co-primary estimands, the Medicaid obtainment odds ratio and the wait-time interaction, form one family and are adjusted for multiplicity together by the Holm method at a two-sided α of 0.05; unadjusted and Holm-adjusted *P* values are both reported. Secondary and sensitivity analyses are not adjusted.

The primary obtainment estimand is the difference in appointment obtainment between PE-backed and non-PE clinicians among Medicaid calls only, estimated with a mixed-effects logistic model containing the reconstructed Social Vulnerability Index percentile and a random intercept for the matched pair. Because each clinician contributes exactly one Medicaid call, no clinician-level random effect is identifiable in this model. The absolute difference in obtainment is reported alongside the odds ratio.

The primary wait-time estimand is the ownership-by-insurance interaction, estimated with a negative-binomial GLMM using the *lme4*[@bates2015lme4] and *glmmTMB*[@brooks2017glmmtmb] packages in R. Fixed effects are clinic ownership (PE vs. non-PE), insurance type (Medicaid vs. commercial), their interaction, and the reconstructed CDC/ATSDR Social Vulnerability Index percentile; random intercepts for the matched pair and the individual clinician account for correlation within pairs and repeated measures.

The ownership-by-insurance interaction for obtainment is reported as a secondary analysis. Because commercial acceptance is nearly universal, that interaction is identified almost entirely from the Medicaid arm and is expected to be imprecise. In simulation under the anticipated cell proportions at 200 pairs, the primary Medicaid obtainment contrast reached essentially complete power, whereas the obtainment interaction reached approximately 40 percent and failed to return an estimable standard error in roughly one simulated dataset in eight.

Seven sensitivity analyses were specified before fielding, five of which are described here; the sixth repeats the primary analyses on all 200 pairs and the seventh restricts eligibility to taxonomy alone. Three further sensitivity analyses were added by statistical analysis plan amendment after data collection was complete and before any outcome analysis by exposure was performed: excluding pairs whose control belongs to an organization of more than 10 members, adjusting for practice size and rural-urban commuting area, and treating the private equity platform as a cluster. First, the primary wait-time model is refitted excluding the three matched pairs in which the PE clinician and the matched control share a practice telephone line, for which a caller reaches the same scheduling system in both arms. Second, inference is recalculated treating the normalized practice line rather than the individual clinician as the clustering unit (387 units rather than 400). Third, the analysis is restricted to the 192 pairs in which both members carry an address-level census tract linkage. Fourth, the primary estimand is reported without the SVI covariate, so that the contribution of the geographic reconstruction to the result is visible. Fifth, the analysis is restricted to pairs with complete validated covariate information, to quantify the effect of residual missingness; this is not offered as a remedy for the arm-dependent missingness in the original covariate, which was repaired at source.

Wait time is defined conditional on obtaining an appointment. Because obtainment itself differs by insurance and by ownership, conditional wait-time comparisons are made within a selected subgroup, and the selection is heaviest in the PE Medicaid cell. We therefore pre-specify an unconditional access analysis among Medicaid calls in which failure to obtain an appointment is ranked as the worst access outcome rather than treated as missing data. Variance components and intraclass correlation coefficients are reported as exploratory: with two calls per clinician they are weakly identified. All tests were two-sided at α = 0.05.

### Sample Size and Power

The sample size was evaluated by simulation for the primary wait-time estimand, the ownership-by-insurance interaction, tested alone at a two-sided α of 0.05. Each replicate reproduced the fielded design — one Medicaid and one commercial call per clinician, two clinicians per matched pair — and was analyzed with the same negative-binomial GLMM specified above, with a clinician random intercept. Wait times were drawn negative-binomial with dispersion solved at a reference mean of 23 business days, under wait-time standard deviations of 10 and 20 days. Two hundred replicates were run per cell, and all fits converged.

Because no published estimate of a private-equity-by-insurance interaction in obstetric and gynecologic wait times exists, the assumed magnitude was anchored to the closest available simulated-patient study. Nie et al. reported a mean wait of 17.5 days at private equity-acquired urology practices versus 21.4 days at non-acquired practices (*P* = .017), a ratio of 1.22.[@nie2022urology] That study reported the ownership and insurance main effects separately and did not estimate their interaction for wait time; the figure is therefore used as the magnitude of the published private equity-associated wait-time difference in the closest mystery-caller study, not as a previously observed interaction. Its access outcome does exhibit the effect modification hypothesized here (Medicaid availability 52.1% at acquired versus 66.8% at non-acquired practices; adjusted odds ratio 0.55, 95% CI 0.37 to 0.83), which is why an interaction of this order is plausible. Conservative (1.10) and larger (1.35) scenarios were carried alongside.

If every call yielded a wait time, 200 matched pairs would give 87% power at the anchored magnitude and a standard deviation of 10 days. Wait times are observed only when a clinic offers a date, however, and under the anticipated obtainment proportions the 800 placed calls are expected to yield approximately 622 observed wait times, with the private equity-Medicaid cell that identifies the interaction falling from 200 calls to approximately 82. Repeating the simulation with calls retained at their cell-specific obtainment probability gives 71% power at 200 pairs. The primary analyses, however, are restricted to the 156 pairs in which both members are eligible (SAP amendment of 2026-08-24), and at 156 pairs power is 83% with every call observed and **68% with obtainment censoring**, which is the figure that describes the study as analyzed: if the true interaction equals the anchored magnitude, the study has a 68% probability of detecting it at α = 0.05. Power reaches 81% at 244 pairs, the largest sample the matched pool can supply without dialing any office for two different pairs. Under the conservative scenario no attainable sample size exceeds 30% power, and under the larger scenario the design is saturated at both sizes; the anchored scenario is therefore the only one in which the sample size decision has consequence.

The minimum interaction detectable with 80% power at the fielded design, before censoring, is an incidence rate ratio of approximately 1.19, corresponding to a differential Medicaid wait-time penalty of roughly 5.7 business days. Dispersion is the binding constraint throughout: at a wait-time standard deviation of 20 days, power at the anchored magnitude falls to 41% at 200 pairs and reaches only 58% at 400. The full simulation grid, the censoring-aware results, and the derivation of the attainable ceiling are reported in the public study repository.

## Appendix 2. Call Disposition, Adjudication, and Protocol Deviations

All 800 planned calls were made, to 400 clinicians. On 653, the caller reached a live person at the intended office, and the call was scored as appointment offered or not offered. The other 147 calls (77 to PE-backed and 70 to non-PE clinicians; *P* = 0.58) were excluded: 129 reached a number that did not correspond to the expected office or specialty, 5 reached a closed medical system, 2 were not answered, 1 went to voicemail, 1 exceeded five minutes on hold, and 9 were excluded by the principal investigator because the record was incomplete or internally contradictory (7 with no exclusion code and 2 with contradictory fields). The caller was not available to resolve data queries; these 9 exclusions and the choice between duplicate records for 4 calls were made by rules set before any outcome was examined by ownership. The eligibility rules, which were applied after fielding, removed 41 PE clinicians (18 in excluded platforms and 29 without an OB-GYN primary taxonomy, 8 of them both, and 2 others) and 4 non-PE clinicians. Because the analysis is by matched pair, the 44 pairs that contained one or both of these 45 clinicians were left out of the primary analyses, which left 156 pairs. In those 156 pairs, a live person at the intended office was reached on 562 calls (276 Medicaid, 286 commercial), involving 288 of the 312 clinicians (all 156 PE-backed and 132 of 156 non-PE), and 284 clinicians (154 PE-backed, 130 non-PE) were offered at least one appointment; 154 pairs contributed at least one Medicaid call and 122 contributed both.

Protocol deviations were common and all affected calls were retained. Among all 800 calls, the insurance order was the reverse of the assignment for 183 clinicians (366 calls: 170 PE, 196 non-PE); because the Medicaid call was always first, these are the clinicians assigned to receive the commercial call first. The two calls were made on the same day for 7 clinicians and less than 48 hours apart for 10. No call time was recorded for 525 calls (240 PE, 285 non-PE), and the caller was not recorded for the same 525. Of the 275 calls with a recorded time, 56 (36 PE, 20 non-PE) were outside the planned calling hours.

## Appendix 3. Leave-One-Platform-Out Sensitivity Analysis

| Platform omitted | Calls left | Pairs left | Obtainment OR (95% CI) | Interaction IRR (95% CI) |
|:------------------|:--------:|:--------:|:--------------------:|:--------------------:|
| None (primary analysis) | 276 | 154 | 0.65 (0.37 to 1.16) | 1.07 (0.78 to 1.46) |
| Platform A | 189 | 107 | 1.01 (0.50 to 2.03) | 1.33 (0.91 to 1.95) |
| Platform B | 194 | 108 | 0.50 (0.26 to 0.97) | 1.01 (0.69 to 1.46) |
| Platform C | 246 | 137 | 0.59 (0.32 to 1.10) | 1.06 (0.76 to 1.47) |
| Platform D | 250 | 138 | 0.61 (0.33 to 1.12) | 1.12 (0.81 to 1.53) |
| Platform E | 256 | 143 | 0.81 (0.44 to 1.47) | 1.00 (0.73 to 1.38) |
| Platform F | 257 | 143 | 0.58 (0.31 to 1.08) | 1.04 (0.76 to 1.43) |
| Platform G | 266 | 149 | 0.59 (0.32 to 1.07) | 1.04 (0.76 to 1.42) |
| Platform H | 274 | 153 | 0.68 (0.38 to 1.21) | 1.07 (0.78 to 1.46) |

*Note:* Each row refits the two frozen primary models without the pairs of one PE platform. Calls and pairs left are those in the obtainment model. Platforms are lettered in order of size; several contributed few clinicians, and no platform-specific result is interpreted. Intervals are Wald intervals from each refit and are not adjusted for multiplicity. The platform-level cluster bootstrap interval for the full analysis was 0.30 to 1.69 for the OR and 0.84 to 1.49 for the IRR (173 and 189 of 200 resamples converged).

## Appendix 4. Supplementary and Post Hoc Analyses

End-to-end access, which counts a call that reached a wrong number or specialty as a failure to obtain an appointment, was examined post hoc. In the analyzed pairs, wrong numbers occurred on 24 of 156 Medicaid calls to non-PE clinicians and 2 of 156 to PE clinicians, and end-to-end obtainment was 103 of 152 (67.8%) and 108 of 150 (72.0%), respectively (OR 1.23, 95% CI 0.75 to 2.03). This imbalance arose from the eligibility rules and not from the directories: among all 200 fielded pairs wrong numbers were balanced (30 non-PE, 35 PE), and 33 of the 35 PE wrong numbers were calls to clinicians whom the eligibility rules later removed. Among all 200 fielded pairs, end-to-end obtainment was 130 of 193 (67.4%) for non-PE and 114 of 194 (58.8%) for PE clinicians, and conditional obtainment was 130 of 163 (79.8%) and 114 of 159 (71.7%).

In supplementary analyses that were not prespecified, restricting to clinicians whose two calls were at least 48 hours apart gave an OR of 0.64 (95% CI 0.36 to 1.15) and an interaction IRR of 1.08 (95% CI 0.79 to 1.47); restricting to clinicians whose assigned order was the order used gave an OR of 0.76 (95% CI 0.36 to 1.62) and an IRR of 1.23 (95% CI 0.79 to 1.90). An effect of call order could not be estimated separately from insurance type. In a post hoc analysis that counted calls reaching an incorrect telephone number as failures to obtain an appointment, in place of excluding them, the OR was 1.23 (95% CI 0.75 to 2.03; *P* = 0.42).

## Appendix 5. Baseline Characteristics of All 400 Called Clinicians

| Variable | Non-PE Practice (N = 200) | PE-Backed Corporate Practice (N = 200) | *P* |
|:--|:--:|:--:|:--:|
| **Credentials** | | | 0.12 |
| MD | 182 (91.0%) | 172 (86.0%) | |
| DO | 18 (9.0%) | 28 (14.0%) | |
| **Gender** | | | 0.21 |
| Female | 126 (63.0%) | 138 (69.0%) | |
| Male | 74 (37.0%) | 62 (31.0%) | |
| Age, years, median [IQR] | 50 [43 to 59] | 47 [36 to 57]; n = 190 | 0.001 |
| Years in practice, median [IQR] | 23 [16 to 33] | 18 [10 to 30]; n = 187 | <0.001 |
| Years with Open Payments records, median [IQR] | 7 [5 to 8] | 6 [2 to 8] | <0.001 |

*Note:* Values are from the certified Table 1 of all 400 fielded clinicians (`make_table1.R`, checked cell by cell by `validate_table1.R`); the full certified tables for both cohorts are supplementary. *P* values are chi-square and Wilcoxon rank-sum tests that do not account for matching, and are descriptive. One certified nurse midwife is counted as DO and four clinicians with no recorded credential as MD; all five are ineligible and are not in the analyzed pairs.

## Appendix 6. Post Hoc Model-Standardized (Counterfactual) Estimates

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

![**Appendix 6 Figure.** Observed Medicaid obtainment for the 148 calls to private equity (PE)–backed clinicians, and model-standardized obtainment had the same calls gone to non-PE clinicians. Error bars are a Wilson 95% CI (observed) and a 95% simulation interval (standardized). Post hoc.](../../figures/fig_posthoc_counterfactual.png){width=3.5in}

## Appendix 7. Observed Obtainment and Wait Times by Ownership and Insurance

![**Appendix 7 Figure A.** Calls offered an appointment, by ownership and insurance presented, in the 156 analyzed pairs. Bars show observed proportions with Wilson 95% CIs; counts are calls offered an appointment over calls that reached the intended office. PE, private equity.](../../figures/fig_outcome_obtainment.png){width=5in}

![**Appendix 7 Figure B.** Business days from the call to the offered appointment, by ownership and insurance presented, among the 495 calls that obtained an appointment. Boxes show the median and interquartile range. PE, private equity.](../../figures/fig_outcome_wait_times.png){width=5in}

## Appendix 8. Primary and Sensitivity Analyses as a Forest Plot

![**Appendix 8 Figure.** The primary analysis and each sensitivity analysis from Table 3. Left: odds ratio for an appointment being offered to Medicaid callers, private equity versus non–private equity practices. Right: the ownership-by-insurance interaction for wait time. Bars are 95% confidence intervals on a log scale; the dashed line marks no difference. Private equity platforms are pooled.](../../figures/fig_forest_sensitivity.png){width=6.5in}

## Appendix 9. The Same Clinician's Office Called With Each Insurance (Post Hoc)

These comparisons were not in the statistical analysis plan and are descriptive. They use only clinicians for whom a live person at the intended office was reached on both the Medicaid call and the commercial call (146 private equity and 128 non–private equity clinicians).

![**Appendix 9 Figure A.** Outcome of the two calls to the same clinician's office. No office offered an appointment to the Medicaid caller only.](../../figures/fig_paired_obtainment.png){width=6in}

![**Appendix 9 Figure B.** Wait offered to the Medicaid caller and to the commercial caller by the same clinician's office, among clinicians who offered an appointment on both calls (108 private equity, 103 non–private equity). The median difference was 2 business days longer for the Medicaid caller in both groups. The Medicaid call was placed about 2 days before the commercial call, so an office that offered both callers the same appointment date produces a Medicaid wait that is 2 days longer; the difference therefore reflects call order and not insurance.](../../figures/fig_paired_waits.png){width=6.5in}

## Appendix 10. Balance of Clinician Characteristics in the Analyzed Groups

![**Appendix 10 Figure.** Standardized mean differences between the 156 private equity and 156 non–private equity clinicians analyzed. Five of the six characteristics differ by more than 0.10; the largest difference is in years with Open Payments records. Matching was performed on all 200 called pairs, and the eligibility rules removed 44 of them.](../../figures/fig_balance_analyzed.png){width=6.5in}

## References

::: {#refs}
:::
