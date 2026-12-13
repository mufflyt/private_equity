# Geographic certification of the fielded roster (2026-12-12)

What each geographic value on `pe_obgyn_final_calling_sheet_200_dedup.csv` rests on, after the
corrections of 2026-12-12. Counts only; clinician-level coordinates and the per-address
evaluation stay in gitignored files (`data/covariates/fielded_coordinates.csv`,
`data/covariates/geocode_recovery.csv`, `data/covariates/pe_concentration_15mi.csv`).

## 1. What was wrong

| Value | Defect | Scale |
|---|---|---|
| `SVI_tract_fips` and everything keyed on it | A saved geocoder output from an earlier ordering of the roster was joined back by row number | 237 of 400 tracts in another state |
| `HQ_Distance_Miles` | Computed from `Latitude`/`Longitude` in `pe_obgyn_study_database_with_churn.csv`, which do not belong to the clinician on their row | 384 of 393 more than 50 miles from the clinician's city |
| `PE_Concentration_15mi` | Same coordinates; counted the PE roster's 1,537 rows, not its clinicians, including 258 rows with no identifier | reproduces exactly from the wrong coordinates, 400 of 400 |

The matching coordinates (`Matcher_Latitude`/`Matcher_Longitude`) were checked and are right;
every pair checked is within the 10-mile caliper. The propensity model uses credential, gender,
years in practice and Open Payments years only, so none of these defects reached matching,
cohort membership or sampling.

## 2. Precision rules

A coordinate is not automatically precise enough to name a census tract.

| Precision | Assign a census tract | Enter a 15-mile count |
|---|---|---|
| Rooftop or parcel | yes | yes |
| Street-address interpolation | yes | yes |
| ZIP centroid | no | sensitivity only |
| City centroid | no | sensitivity only |
| Street name, intersection or named place | no | sensitivity only |
| None | missing | missing |

A match from the second geocoder is address-level only if it is rooftop or street interpolation,
scores 90 or more, is in the same state as the address, and carries the same house number
(`geocode_address_level()` in `R/geocode_checks.R`, unit-tested).

## 3. Fielded clinicians: coordinate by source and precision

| Source | Precision | Clinicians | Tract and distance |
|---|---|---:|---|
| Census batch geocoder | street interpolation | 354 | yes |
| Census single-address geocoder (suite stripped; current, then 2020 address ranges) | street interpolation | 9 | yes |
| ArcGIS World geocoder | rooftop | 30 | yes |
| ArcGIS World geocoder | ZIP centroid | 4 | no |
| ArcGIS World geocoder | street name, intersection or place | 3 | no |
| **Total** | | **400** | **393 yes, 7 no** |

## 4. The 37 addresses the Census geocoder could not place

**Warehouse table first.** `geocoded_addresses` in the research warehouse, matched on normalized
street and ZIP (never row position), holds 17 of the 37: 11 marked `ArcGIS_World` and 6 marked
`City_Centroid_Dataset`. The table records no match type or score, so it cannot by itself
certify precision. It was used as a cross-check: 10 of its 11 ArcGIS coordinates lie within 0.1
mile of the fresh match (the eleventh within 0.12); its city centroids lie 0.7 to 2.7 miles
from the fresh rooftop match and were not used.

**Then the isochrones method.** The ArcGIS World single-line lookup used by `geocode_arcgis()`
in the isochrones project, with the match score, state and ZIP kept.

| ArcGIS result | n | PE | Control | Lowest score | State agrees | House number agrees | Tract assigned |
|---|---:|---:|---:|---:|---:|---:|---|
| Rooftop | 30 | 14 | 16 | 97.3 | 30 | 30 | yes |
| ZIP centroid | 4 | 0 | 4 | 84.0 | 4 | 0 | no |
| Street name, intersection or place | 3 | 3 | 0 | 93.2 | 3 | 1 | no |

For the 30 recovered: the tract read for the point lies in the address's state for 30 of 30 and
intersects the address's ZIP code area for 29 of 30.

**Remaining.** Seven clinicians have no tract. Five take the ZIP-level SVI mean and two have no
SVI value (both PE). Accurate missingness was preferred to a centroid.

## 5. Linkage after recovery

| | PE | Control | Total |
|---|---:|---:|---:|
| Address, Census batch | 179 | 174 | 353 |
| Address, Census retry | 3 | 6 | 9 |
| Address, ArcGIS rooftop | 14 | 16 | 30 |
| ZIP-level mean (includes one batch tract with no published SVI) | 2 | 4 | 6 |
| Unresolved | 2 | 0 | 2 |

Tracts: 343 distinct. Tract in the roster's own state: 382 of 393; the other 11 clinicians have an
NPPES practice address in a different state from the office that was called. Pairs with
address-level linkage in both members: 192 of 200 (150 of the 156 analytic pairs). SVI
standardized mean difference between arms: −0.15 (Welch *P* = 0.14).

## 6. `PE_Concentration_15mi`

**Definition** (`pe_concentration()`, unit-tested): for each fielded clinician, the number of
distinct clinicians on the private equity roster, other than the clinician, whose practice
address is within 15 haversine miles (earth radius 3,959 miles; exactly 15 counts).

| Element | Rule |
|---|---|
| Numerator | distinct roster NPIs within the radius; a clinician listed twice counts once |
| Denominator | none: it is a count, not a rate |
| Roster | `pe_obgyn_providers_active.csv`: 1,537 rows, 1,279 identified clinicians, 794 distinct addresses; the 258 rows with no identifier are not counted |
| Index clinician | excluded from their own count |
| Roster coordinates | address-level for 1,266 of 1,279 (1,179 Census street interpolation, 87 ArcGIS rooftop); the other 13 are not counted |
| Missing index coordinate | missing, not zero (7 clinicians) |
| Units | miles |

| | Stored before | Recomputed | Sensitivity, adding centroids |
|---|---|---|---|
| PE, median (25th to 75th) | 4 (1 to 10) | 20 (7 to 40) | 20 (6 to 40) |
| Control, median (25th to 75th) | 3 (0 to 7) | 22 (7 to 48) | 22 (7 to 48) |

Recomputed against stored: Spearman 0.46, identical for 50 of 393. Recomputed against the
centroid sensitivity: Spearman 1.00, so the 13 uncounted roster clinicians and the 7 missing
index clinicians do not move the picture. Balance: standardized mean difference −0.11
(Wilcoxon *P* = 0.49). The column is not in the frozen plan and was never used in matching.

## 7. Frozen, and not done

- These artifacts are frozen by checksum and the geocoding scripts no longer run without
  `--regeocode`; see `docs/APPENDIX_FIELDING_FREEZE.md`, which also covers the clinicians whose
  NPPES address is not where they were called.
- `HQ_Distance_Miles` is still marked unreliable and is not recomputed.
- The stale `Latitude`/`Longitude` and both distance columns remain in the gitignored
  `pe_obgyn_study_database_with_churn.csv` and the superseded 300 and 200 sheets.
