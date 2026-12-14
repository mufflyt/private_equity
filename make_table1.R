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

# The in-text Table 1 of the journal submission: five characteristics of the analysed clinicians,
# from the same mysterycall_table1() call. Written as markdown so that no cell is ever typed.
short <- c("credential", "gender", "age", "years", "open_payments")
t1s <- mysterycall::mysterycall_table1(a, covariates = short, stratify_by = "ownership", cont_stats = "median_iqr",
                                        variable_labels = table1_labels()[short], p_value = TRUE, unit_col = "NPI")$table
pe <- grep("^Private equity", names(t1s), value = TRUE); non <- grep("^Private practice", names(t1s), value = TRUE)
stopifnot(length(pe) == 1, length(non) == 1)
n_of <- function(x) sub(".*N=([0-9]+).*", "\\1", x)
first <- !duplicated(t1s$variable); cont <- t1s$level == "Median [IQR]"
rows <- unlist(lapply(which(first), function(i) {
  p <- sub("^0", "", ifelse(is.na(t1s$p_value[i]), "", t1s$p_value[i]))
  if (cont[i]) sprintf("| %s, median [IQR] | %s | %s | %s |", t1s$variable[i], t1s[[non]][i], t1s[[pe]][i], p)
  else c(sprintf("| %s | | | %s |", t1s$variable[i], p),
         vapply(which(t1s$variable == t1s$variable[i]), function(k) sprintf("| \u00a0\u00a0\u00a0%s | %s | %s | |", t1s$level[k], t1s[[non]][k], t1s[[pe]][k]), "")) }))
miss <- vapply(short[vapply(a[short], is.numeric, TRUE)], function(v) sum(is.na(a[[v]][a$ownership == "Private equity"])), 0L)
miss_non <- vapply(names(miss), function(v) sum(is.na(a[[v]][a$ownership != "Private equity"])), 0L)
note <- paste0(vapply(names(miss)[miss + miss_non > 0], function(v) sprintf("%s was missing for %d private equity\u2013backed and %d non\u2013private equity physicians.",
                                                                          table1_labels()[[v]], miss[[v]], miss_non[[v]]), ""), collapse = " ")
writeLines(c("**Table 1.** Baseline Characteristics of Analyzed Physicians", "",
             sprintf("| Characteristic | Non\u2013private equity (n=%s) | Private equity\u2013backed (n=%s) | *P* |", n_of(non), n_of(pe)),
             "|:-------------------------------|:---------------:|:---------------:|:-----:|", rows, "",
             paste("Data are n (%) or median [interquartile range]. *P* values are from \u03c7\u00b2 and Wilcoxon rank-sum tests, do not account for matching, and are descriptive.",
                   note)),
           "manuscript/submission/og_table1.md")
cat("\nWrote manuscript/submission/og_table1.md\n")
