#!/usr/bin/env Rscript
# Table 1: physician characteristics, private-equity vs. independent private practice.
#
#     Rscript make_table1.R
#
# Baseline characteristics only -- reads no outcome data, so it is safe to run before the
# analysis in SAP.lock. Writes two Word tables to manuscript/:
#   table1_fielded.docx    all 400 fielded clinicians
#   table1_analytic.docx   SAP.lock's analytic population: pairs with both members eligible
#
# Covariates come from pe_obgyn_study_database_with_churn.csv, NOT pe_obgyn_study_database.csv:
# the fielded cohort was drawn from the matching run preserved in the _with_churn file
# (docs/MATCHING_LINEAGE.md), which holds all 400 clinicians. The narrower file holds 263.
# Only clinician attributes are taken from it; arm, credential and eligibility are the roster's.

suppressMessages({library(readr); library(dplyr); library(mysterycall)})
source("R/import_checks.R")   # checked_left_join(): character keys, unique right side, same rows
source("R/table1.R")          # gather_*(), table1_frame(), make_table1()
source("R/pe_helpers.R"); source("R/analysis_gates.R")   # read_sap()

chr <- function(path, ...) read_csv(path, show_col_types = FALSE, col_types = cols(...))
d <- table1_frame(
  roster = chr("pe_obgyn_final_calling_sheet_200_dedup.csv", NPI = "c"),
  db     = chr("pe_obgyn_study_database_with_churn.csv", .default = "c"),
  org    = chr("data/comparator/comparator_adjudication.csv", .default = "c"),
  # External variables; rebuild with build_table1_covariates.R (needs the external drive).
  cov    = chr("data/covariates/table1_covariates.csv", NPI = "c"))

b <- d %>% filter(age_source == "Doximity year of birth", !is.na(age_trilliant))
cat(sprintf("\nAge check, Doximity birth year vs Trilliant estimate (n = %d): median difference %.0f years, %.0f%% within 1 year, %.0f%% within 3, r = %.2f\n",
            nrow(b), median(b$age_trilliant - b$age), 100 * mean(abs(b$age_trilliant - b$age) <= 1),
            100 * mean(abs(b$age_trilliant - b$age) <= 3), cor(b$age_trilliant, b$age)))
cat("Age source, by arm:\n"); print(table(d$age_source, d$ownership))
make_table1(d, "manuscript/table1_fielded.docx")

a <- table1_analytic(d)
stopifnot("analytic pairs must equal SAP.lock analytic_population_n_pairs" =
            all(table(a$ownership) == as.integer(read_sap()[["analytic_population_n_pairs"]])))
make_table1(a, "manuscript/table1_analytic.docx")
