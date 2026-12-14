# Validation of the four mysterycall guards (mysterycall #309) on this study's accepted data.
# Each must reproduce what this repository found by its own code. Study machine only (reads gitignored
# files). Run from the repository root with the mysterycall source checkout at ~/mysterycall:
#     Rscript docs/evidence/validate_mysterycall_guards.R
# Result on 2026-12-13: identical deviation counts, 156 eligible pairs, refusal after exclusions,
# refusal of the raw export without a ledger, the same nine adjudicated calls, zero unseeded draws.
suppressMessages({pkgload::load_all("~/mysterycall", quiet = TRUE); library(readr); library(dplyr)})
d <- read_csv("pe_obgyn_fielded_call_outcomes.csv", show_col_types = FALSE, guess_max = 5000, col_types = cols(NPI = "c", redcap_record_id = "c"))
raw <- read_csv("redcap/redcap_raw_export_800.csv", show_col_types = FALSE, col_types = cols(.default = "c"))
i <- match(d$redcap_record_id, raw$record_id)
d$called <- ifelse(is.na(raw$calldate1[i]) | raw$calldate1[i] == "", raw$source_call_date[i], raw$calldate1[i]); d$caller <- raw$initials[i]
o <- mysterycall_protocol_deviations(d, "NPI", "payer", "called", assigned_first_col = "order_assigned_first", caller_col = "caller",
                                     group_col = "PE_or_Not", excluded_hours = 12L)
print(attr(o, "ledger")[, 1:3])
old <- c(dev_order_reversed = sum(d$dev_order_reversed), dev_same_day = sum(d$dev_same_day), dev_under_min_gap = sum(d$dev_under_48h),
         dev_call_time_missing = sum(d$dev_call_time_missing), dev_outside_window = sum(d$dev_outside_window), dev_caller_missing = sum(d$dev_caller_missing))
new <- setNames(attr(o, "ledger")$calls, attr(o, "ledger")$deviation)
cat("deviations agree with the study's own flags:", identical(unname(new[names(old)]), unname(old)), "\n"); print(rbind(old, new = new[names(old)]))
k <- mysterycall_eligible_pairs(d, "Matched Pair ID", "Eligible", rows_per_pair = 4, expected_pairs = 156); cat("eligible pairs:", length(k), "\n")
r <- try(mysterycall_eligible_pairs(d[!is.na(d$obtained), ], "Matched Pair ID", "Eligible", rows_per_pair = 4), silent = TRUE); cat("after exclusions ->", if (inherits(r, "try-error")) "refused" else "ACCEPTED", "\n")
A <- Sys.getenv("PE_ADJUDICATION_DIR", "../private_equity_manuscript_package/adjudication")
ret <- read_csv(file.path(A, "redcap_retired_records.csv"), show_col_types = FALSE, col_types = cols(.default = "c")); names(ret)[1:2] <- c("record", "key")
exc <- read_csv(file.path(A, "redcap_adjudicated_exclusions.csv"), show_col_types = FALSE, col_types = cols(.default = "c")); names(exc)[1] <- "key"
r0 <- try(mysterycall_apply_adjudication(raw, "record_id", "physician_name", exclusion_col = "exclusions"), silent = TRUE); cat("no ledger ->", if (inherits(r0, "try-error")) "refused (duplicates)" else "ACCEPTED", "\n")
adj <- mysterycall_apply_adjudication(raw, "record_id", "physician_name", ret, exc, exclusion_col = "exclusions")
cat("rows", nrow(adj), "code 99:", sum(adj$exclusions == "99", na.rm = TRUE), "; matches study database:", identical(sort(adj$physician_name[adj$exclusions %in% "99"]), sort(as.character(d$record_id[d$exclusions == 99]))), "\n")
s <- mysterycall_check_seeds("."); cat("unseeded draws in private_equity:", nrow(s), "\n"); if (nrow(s)) print(s)
