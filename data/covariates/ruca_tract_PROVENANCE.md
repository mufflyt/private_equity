# ruca_tract.csv provenance

Slim extract of the USDA Economic Research Service (ERS) 2020 Rural-Urban Commuting Area (RUCA)
codes for census tracts, restricted to the 343 distinct 2020 census tracts of the 393 roster
clinicians in `pe_obgyn_final_calling_sheet_200_dedup.csv` (`SVI_tract_fips`).

| Field | Value |
|---|---|
| Publisher | USDA Economic Research Service |
| Data product page | https://www.ers.usda.gov/data-products/rural-urban-commuting-area-codes |
| Source URL | https://www.ers.usda.gov/media/5443/2020-rural-urban-commuting-area-codes-census-tracts.csv?v=53328 |
| Original file name | 2020-rural-urban-commuting-area-codes-census-tracts.csv |
| Vintage | 2020 RUCA codes on 2020 census tracts (column `TractFIPS20`) |
| Downloaded | 2026-12-11; again 2026-12-12 (same sha256) when the extract was rebuilt for the corrected tracts |
| sha256 of the original file | e056ee1bcf387e39c220f20a506801030c1105351fa8a1bb814d0a686013a8a8 |
| Original size | 25,031,067 bytes, 85,528 tract rows |

## Why this vintage

`SVI_tract_fips` is produced by `build_svi_covariate.R` with the Census batch geocoder at
`vintage=Census2020_Current` (2020 tract boundaries; SVI 2022 is published on them). The ERS file
keys tracts both as `TractFIPS20` (2020 vintage) and `TractFIPS23`; the join uses `TractFIPS20`.
Seven roster clinicians have no tract (no geocoder matched their address itself) and so no
RUCA code, which the plan's `ruca_missing_rule` treats as missing. Rebuild the extract with
`build_ruca_extract.R` whenever the roster's tracts change.
All 343 roster tracts match `TractFIPS20` exactly (fewer would match `TractFIPS23`, the
difference being Connecticut's planning-region GEOIDs), so the vintages agree.

## Columns

- `tract_geoid`: `TractFIPS20`, 11 characters.
- `ruca_primary`: `PrimaryRUCA` as published (1 to 10; 99 would mean not coded).
- `ruca_category`: the PI's 2026-12-11 statistical analysis plan amendment for sensitivity_9:
  metropolitan (1-3), micropolitan (4-6), small town (7-9), rural (10). Code 99 or an
  unmatched tract is missing.

## Transport note

curl could not validate the ers.usda.gov TLS chain because its root, "DigiCert TLS RSA4096
Root G5", is missing from the local macOS root store. That root was fetched separately from
https://cacerts.digicert.com/DigiCertTLSRSA4096RootG5.crt.pem (validated TLS). Its sha256
fingerprint (37:1A:00:DC:05:33:B3:72:1A:7E:EB:40:E8:41:9E:70:79:9D:2B:0A:0F:2C:1D:80:69:31:65:F7:CE:C4:AD:75)
equals the root ers.usda.gov serves, and it was passed to curl with `--cacert`. Certificate
verification was not disabled.
