#!/usr/bin/env Rscript
# SUPPLEMENTARY and POST HOC analyses. NOT part of the frozen statistical analysis plan.
#
#     Rscript supplementary_sensitivity.R        (only after the primary analysis has been run)
#
# SAP.lock is not changed by anything here, and nothing here replaces a primary, secondary or
# registered sensitivity result. Every row this script writes carries its label:
#
#   SUPPLEMENTARY (protocol adherence; PI ruling 2026-12-13, specified before any outcome was
#   examined by ownership). Calls with protocol deviations are retained in the primary analysis.
#     S1  call order      both primary models with an indicator for the clinician's second call.
#                         In the data as collected the Medicaid call was always first, so this
#                         indicator is the complement of payer and S1 cannot be estimated; it
#                         is kept so that the attempt and its failure are on the record.
#     S2  call interval   both primary models restricted to clinicians whose two calls were at
#                         least 48 hours apart (two or more calendar days)
#     S3  assigned order  both primary models restricted to clinicians called in the assigned order
#
#   POST HOC (PI direction 2026-12-13, specified before any outcome was examined by ownership).
#     P1  incorrect telephone numbers counted as unsuccessful access attempts. The primary
#         analysis, per SAP.lock, removes a call coded 3 (number did not correspond to the
#         expected office): obtainment CONDITIONAL ON REACHING THE APPROPRIATE OFFICE. P1 keeps
#         those calls with obtained = 0: obtainment ACROSS ALL ASSIGNED ACCESS ATTEMPTS.
#
# It refuses to run before primary_analysis_results.rds exists, so these cannot be seen first.

suppressMessages({library(readr); library(dplyr); library(glmmTMB)})
source("R/pe_helpers.R"); source("R/analysis_gates.R"); source("R/pe_review_helpers.R")
if (!file.exists("primary_analysis_results.rds") && Sys.getenv("PE_SUPPLEMENTARY_REHEARSAL") != "SYNTHETIC")
  stop("Run the frozen primary analysis first; supplementary analyses are read after it.", call. = FALSE)
DB_PATH <- Sys.getenv("PE_IMPORT_OUT", "pe_obgyn_fielded_call_outcomes.csv")
sap <- read_sap()
raw_db <- read_csv(DB_PATH, show_col_types = FALSE)

design_of <- function(db) db %>% transmute(
  npi = as.character(NPI), pair = `Matched Pair ID`, pe = as.integer(PE_or_Not == "PE"),
  medicaid = as.integer(payer == "Medicaid"), obtained = as.integer(obtained),
  business_days = as.integer(business_days_until_appointment),
  svi = suppressWarnings(as.numeric(CDC_SVI_real)), called_second = as.integer(called_second),
  dev_under_48h, dev_order_reversed, order_actual_first) %>%
  mutate(svi_z = as.numeric(scale(ifelse(is.na(svi), median(svi, na.rm = TRUE), svi))))   # svi_missing_rule

# SAP.lock: the analytic population is the pairs in which BOTH members are eligible. That is a
# property of the pair, so it is decided on all 800 call rows BEFORE any call is excluded;
# decided afterwards, a pair whose ineligible member has no surviving call would be let in.
ANALYTIC_PAIRS <- raw_db %>% group_by(`Matched Pair ID`) %>% filter(all(Eligible %in% TRUE)) %>%
  pull(`Matched Pair ID`) %>% unique()
stopifnot("the analytic population is the plan's" =
            length(ANALYTIC_PAIRS) == as.integer(sap[["analytic_population_n_pairs"]]))
eligible_pairs <- function(db) db[db$`Matched Pair ID` %in% ANALYTIC_PAIRS, ]
base <- design_of(eligible_pairs(apply_call_exclusions(raw_db)))

f_ob <- stats::as.formula(sap[["obtainment_primary_formula"]]); f_wt <- stats::as.formula(sap[["waittime_primary_formula"]])
fit_ob <- function(d, f = f_ob) glmmTMB(f, family = binomial, data = d[d$medicaid == 1 & !is.na(d$obtained), ])
fit_wt <- function(d, f = f_wt) glmmTMB(f, family = nbinom2, data = d[d$obtained %in% 1 & !is.na(d$business_days), ])
row <- function(id, label, class, model, fit, term) {
  if (inherits(fit, "error")) return(data.frame(id, label, class, model, term, estimate = NA, lo = NA, hi = NA, p = NA,
                                                n_calls = NA, n_pairs = NA, note = conditionMessage(fit)))
  co <- summary(fit)$coefficients$cond; b <- co[term, "Estimate"]; se <- co[term, "Std. Error"]
  data.frame(id, label, class, model, term, estimate = exp(b), lo = exp(b - 1.96 * se), hi = exp(b + 1.96 * se),
             p = co[term, "Pr(>|z|)"], n_calls = nrow(fit$frame), n_pairs = dplyr::n_distinct(fit$frame$pair),
             note = if (isTRUE(fit$sdr$pdHess)) "converged" else "NOT CONVERGED")
}
both <- function(id, label, class, d, f_o = f_ob, f_w = f_wt) rbind(
  row(id, label, class, "obtainment (Medicaid calls), odds ratio", tryCatch(fit_ob(d, f_o), error = identity), "pe"),
  row(id, label, class, "wait time (obtained calls), interaction IRR", tryCatch(fit_wt(d, f_w), error = identity), "pe:medicaid"))

out <- rbind(
  both("S1", "adjusted for whether the call was the clinician's second", "SUPPLEMENTARY", base,
       update(f_ob, . ~ . + called_second), update(f_wt, . ~ . + called_second)),
  both("S2", "clinicians whose two calls were at least 48 hours apart", "SUPPLEMENTARY", base[!base$dev_under_48h, ]),
  both("S3", "clinicians called in the assigned insurance order", "SUPPLEMENTARY",
       base[!is.na(base$order_actual_first) & !base$dev_order_reversed, ]))

# P1: all assigned access attempts. Code 3 is put back with obtained = 0; every other approved
# exclusion is removed as in the primary analysis.
all_attempts <- raw_db %>% mutate(wrong_number = suppressWarnings(as.integer(exclusions)) %in% 3L,
                                  obtained = ifelse(wrong_number, 0L, obtained),
                                  exclusions = ifelse(wrong_number, 0L, exclusions))
p1 <- design_of(eligible_pairs(apply_call_exclusions(all_attempts)))
out <- rbind(out, row("P1", "incorrect telephone numbers counted as unsuccessful access attempts (all assigned attempts)",
                      "POST HOC", "obtainment (Medicaid calls), odds ratio", tryCatch(fit_ob(p1), error = identity), "pe"))

write_csv(out, Sys.getenv("PE_SUPPLEMENTARY_OUT", "supplementary_sensitivity_results.csv"))
cat("\nSUPPLEMENTARY and POST HOC analyses. Not part of SAP.lock. Primary results are unchanged.\n\n")
print(as.data.frame(out), row.names = FALSE, digits = 3)
