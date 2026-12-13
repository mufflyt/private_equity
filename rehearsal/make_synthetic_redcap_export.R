# Deterministic SYNTHETIC REDCap raw export for the rehearsal of the import.
#
# NOTHING WRITTEN HERE IS A RESEARCH FINDING. The 800 records are keyed through the real slot
# crosswalk (redcap/redcap_slot_crosswalk_400.csv) so the real import script
# (build_study_database_from_redcap.R) can be run end to end on the approved roster before any
# call is made; every call outcome is invented. Every row carries
#   synthetic = "SYNTHETIC - NOT RESEARCH FINDINGS"
# which the import carries through and production primary_analysis.Rmd refuses.
#
# Field names and codes follow the data dictionary
# (redcap/PrivateVsPublicDoesEquityOwner_DataDictionary_2026-08-24_blinded.csv). Only exclusion
# codes inside mysterycall_prepare_calls()'s logistic_include_codes (0, 7, 9, 10) are used unless
# `excluded_codes` asks for others, so the default export yields no NA outcome.

SYNTH_LABEL_EXPORT <- "SYNTHETIC - NOT RESEARCH FINDINGS"

make_synthetic_redcap_export <- function(crosswalk_path, out_path, seed = 20261211L,
                                         excluded_codes = integer(0), n_excluded = 0L) {
  set.seed(seed)
  xw <- utils::read.csv(crosswalk_path, colClasses = "character", check.names = FALSE)
  need <- c("medicaid_record_id", "bcbs_record_id", "NPI", "pair_id", "ownership")
  if (!all(need %in% names(xw)))
    stop("crosswalk lacks: ", paste(setdiff(need, names(xw)), collapse = ", "), call. = FALSE)
  n <- nrow(xw)
  pe <- xw$ownership == "PE"
  pair_re <- stats::rnorm(length(unique(xw$pair_id)), 0, 0.6)[match(xw$pair_id, unique(xw$pair_id))]
  npi_re <- stats::rnorm(n, 0, 0.5)
  rec <- rbind(data.frame(i = seq_len(n), record_id = xw$medicaid_record_id, medicaid = 1L),
               data.frame(i = seq_len(n), record_id = xw$bcbs_record_id, medicaid = 0L))
  k <- nrow(rec)
  pe_r <- pe[rec$i]
  lp <- 1.6 - 0.3 * pe_r - 0.8 * rec$medicaid - 0.9 * pe_r * rec$medicaid + pair_re[rec$i] + npi_re[rec$i]
  obtained <- stats::rbinom(k, 1, stats::plogis(lp)) == 1L
  # Calls on weekdays of 2027-01-11 to 2027-01-15; waits in business days.
  call_day <- as.Date("2027-01-11") + sample(0:4, k, replace = TRUE)
  # Wait times share the pair and clinician random effects (scaled), so the clustering the
  # wait-time model estimates exists in the synthetic data and its convergence gate can pass.
  wait_bd <- stats::rnbinom(k, size = 4, mu = exp(2.3 + 0.1 * pe_r + 0.2 * rec$medicaid +
                                                     0.4 * pe_r * rec$medicaid +
                                                     0.8 * pair_re[rec$i] + 0.8 * npi_re[rec$i]))
  add_bd <- function(d, b) { while (b > 0) { d <- d + 1; if (!format(d, "%u") %in% c("6", "7")) b <- b - 1 }; d }
  appdate <- ifelse(obtained, vapply(seq_len(k), function(j) format(add_bd(call_day[j], wait_bd[j])), ""), "")
  exclusions <- rep("0", k)
  # A few included-but-not-wait-time codes (7, 9, 10) on calls that obtained nothing.
  inc <- sample(which(!obtained), min(6L, sum(!obtained)))
  exclusions[inc] <- as.character(rep(c(7L, 9L, 10L), length.out = length(inc)))
  if (n_excluded > 0L) {
    ex <- sample(setdiff(seq_len(k), inc), n_excluded)
    exclusions[ex] <- as.character(rep(excluded_codes, length.out = n_excluded))
    appdate[ex] <- ""
  }
  second <- sample(seq_len(k), round(0.05 * k))
  out <- data.frame(
    # As in production: record_id is an autonumber unrelated to the slot; the slot is the code
    # of the physician_name dropdown. (Until 2026-12-12 this generator wrote the slot into
    # record_id, which is why the rehearsal never noticed the import was keyed on the wrong field.)
    record_id = as.character(sample(seq_len(k) + 7L)),
    physician_name = rec$record_id,
    ownership = ifelse(pe_r, "1", "2"),
    pair_id = xw$pair_id[rec$i],
    contacted1 = ifelse(seq_len(k) %in% second, "0", "1"),
    calldate1 = format(call_day),
    contacted2 = ifelse(seq_len(k) %in% second, "1", ""),
    calldate2 = ifelse(seq_len(k) %in% second, format(call_day), ""),
    centralnumber = "0",
    appdate = appdate,
    transfers = sample(c("1", "1", "2", "3", "4"), k, replace = TRUE),
    calltime = as.character(sample(60:600, k, replace = TRUE)),
    exclusions = exclusions,
    medicaid_status = ifelse(rec$medicaid == 1L, ifelse(obtained, "1", "2"), "3"),
    holdtime = as.character(sample(0:280, k, replace = TRUE)),
    notes = "", initials = "SYN", reminders = "",
    synthetic = SYNTH_LABEL_EXPORT, stringsAsFactors = FALSE)
  out <- out[order(as.integer(out$record_id)), ]
  dir.create(dirname(out_path), recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(out, out_path, row.names = FALSE)
  invisible(out)
}
