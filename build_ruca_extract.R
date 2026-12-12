#!/usr/bin/env Rscript
# data/covariates/ruca_tract.csv: the USDA ERS 2020 rural-urban commuting area code for each
# census tract on the fielded roster. Re-run whenever SVI_tract_fips changes; the blocking
# suite fails if the extract and the roster's tracts differ.
#
#     Rscript build_ruca_extract.R /path/to/2020-rural-urban-commuting-area-codes-census-tracts.csv
#
# The ERS file (25 MB) is not committed. Its source URL and sha256 are in
# data/covariates/ruca_tract_PROVENANCE.md; a file with any other sha256 is refused.

ERS_SHA256 <- "e056ee1bcf387e39c220f20a506801030c1105351fa8a1bb814d0a686013a8a8"
path <- commandArgs(trailingOnly = TRUE)[1]
if (is.na(path) || !file.exists(path)) stop("Give the path to the ERS tract file.", call. = FALSE)
if (digest::digest(file = path, algo = "sha256") != ERS_SHA256)
  stop("That is not the ERS file recorded in ruca_tract_PROVENANCE.md (sha256 differs).", call. = FALSE)

ers <- read.csv(path, colClasses = "character", check.names = FALSE)
ers$TractFIPS20 <- sprintf("%011.0f", as.numeric(ers$TractFIPS20))
roster <- read.csv("pe_obgyn_final_calling_sheet_200_dedup.csv", colClasses = "character",
                   check.names = FALSE, na.strings = character(0))
tracts <- sort(unique(roster$SVI_tract_fips[nzchar(roster$SVI_tract_fips)]))
x <- ers[match(tracts, ers$TractFIPS20), ]
stopifnot("every roster tract must be in the ERS file" = !anyNA(x$TractFIPS20))
code <- as.integer(x$PrimaryRUCA)
# The plan's categories (ruca_coding in SAP.lock); code 99 is not coded and becomes missing.
out <- data.frame(tract_geoid = x$TractFIPS20, ruca_primary = code,
                  ruca_category = as.character(cut(code, c(0, 3, 6, 9, 10),
                                                   c("metropolitan", "micropolitan", "small town", "rural"))))
write.csv(out, "data/covariates/ruca_tract.csv", row.names = FALSE)
cat(sprintf("Wrote %d tracts.\n", nrow(out))); print(table(out$ruca_category, useNA = "ifany"))
