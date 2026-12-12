#!/usr/bin/env Rscript
# Gather the external Table 1 variables for the fielded clinicians (needs the external drive).
#
#     Rscript build_table1_covariates.R
#
# Sources and rules are documented on the gather_*() functions in R/table1.R. Writes
# data/covariates/table1_covariates.csv (gitignored), one row per fielded NPI, which
# make_table1.R reads -- so the table itself can be rebuilt without the drive.

suppressMessages(library(readr))
source("R/table1.R")

roster <- read_csv("pe_obgyn_final_calling_sheet_200_dedup.csv", show_col_types = FALSE,
                   col_types = cols(NPI = "c"))
con <- t1_connect()
cov <- gather_table1_covariates(roster$NPI, con)
DBI::dbDisconnect(con, shutdown = TRUE)
write_csv(cov, "data/covariates/table1_covariates.csv")
cat(sprintf("Wrote data/covariates/table1_covariates.csv: %d clinicians, %d columns\n",
            nrow(cov), ncol(cov)))
