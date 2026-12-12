#!/usr/bin/env Rscript
# =============================================================================
# Join the real ACS tract and CMS county covariates onto the fielded cohort
# (pe_obgyn_final_calling_sheet_200_dedup.csv), keyed on SVI_tract_fips.
#
# This is the join first done by hand in commit 43b04ec; this script reproduces that
# join exactly (all 400 rows, every covariate column) and adds the Connecticut fix:
# SVI_tract_fips comes from the Census 2020 geocoder, which returns county-based CT
# tract GEOIDs (09001...), while ACS 2022 and the CMS county file key Connecticut by
# planning region (09110-09190). Joined raw, the six fielded clinicians with a CT tract
# had blank tract shares and blank enrollment counts.
#
# Offline: reads only files committed under data/covariates/. Updates the sheet in place.
# Columns written: Tract_Female_Total, Tract_Pct_Female_*, County_OBGYN_Count,
# County_FIPS, County_Medicare_Enrollment, County_Medicaid_Enrollment. County_FIPS is the
# geocoded county (County_OBGYN_Count is still keyed by the old CT counties).
# =============================================================================

source("R/analysis_gates.R")
sheet_path <- "pe_obgyn_final_calling_sheet_200_dedup.csv"
rd <- function(p) utils::read.csv(p, colClasses = "character", check.names = FALSE,
                                  na.strings = character(0))
sh  <- rd(sheet_path)
fi  <- rd("data/covariates/tract_female_insurance.csv")
cnt <- rd("data/covariates/county_obgyn_count.csv")
enr <- rd("data/covariates/county_enrollment.csv")

# The county is the tract's first five digits (blank where the address has no tract), so it
# cannot drift from the tract it sits beside.
sh$County_FIPS <- substr(sh$SVI_tract_fips, 1, 5)
tract <- mufflyaccess::ct_tract_to_planning_region(sh$SVI_tract_fips)
# tract_female_insurance.csv was fetched for the states in npi_geography.csv (the 300-pair
# frame), so a few fielded states are absent from it altogether. That is a fetch-scope gap
# (fixed by re-running R/fetch_acs_female_insurance.R with those states, which needs the
# network), not a vintage mismatch, so those rows are reported and left blank rather than
# allowed to fail the per-state vintage check.
in_scope <- substr(tract, 1, 2) %in% substr(fi$tract_geoid, 1, 2)
if (any(!in_scope))
  message(sprintf("%d fielded row(s) with tracts in state FIPS %s have no ACS pull; left blank.",
                  sum(!in_scope), paste(sort(unique(substr(tract[!in_scope], 1, 2))), collapse = ", ")))
gate_tract_geoid_vintage(data.frame(tract_geoid = tract[in_scope]), fi,
                         label = "fielded SVI_tract_fips -> tract_female_insurance")
enr_county <- ifelse(substr(tract, 1, 2) == "09", substr(tract, 1, 5), sh$County_FIPS)

pick <- function(key, tbl, by, col) {
  i <- match(key, tbl[[by]])
  ifelse(is.na(i), "", tbl[[col]][i])
}
sh$Tract_Female_Total         <- pick(tract, fi, "tract_geoid", "female_total")
sh$Tract_Pct_Female_Private   <- pick(tract, fi, "tract_geoid", "pct_female_private")
sh$Tract_Pct_Female_Medicaid  <- pick(tract, fi, "tract_geoid", "pct_female_medicaid")
sh$Tract_Pct_Female_Medicare  <- pick(tract, fi, "tract_geoid", "pct_female_medicare")
sh$Tract_Pct_Female_Uninsured <- pick(tract, fi, "tract_geoid", "pct_female_uninsured")
sh$County_OBGYN_Count         <- pick(sh$County_FIPS, cnt, "county_fips", "county_obgyn_count")
sh$County_Medicare_Enrollment <- pick(enr_county, enr, "county_fips", "county_medicare_enrollment")
sh$County_Medicaid_Enrollment <- pick(enr_county, enr, "county_fips", "county_medicaid_enrollment")

utils::write.csv(sh, sheet_path, row.names = FALSE)
cat(sprintf("Tract covariates present: %d of %d; county enrollment present: %d of %d\n",
            sum(nzchar(sh$Tract_Pct_Female_Private)), nrow(sh),
            sum(nzchar(sh$County_Medicare_Enrollment)), nrow(sh)))
