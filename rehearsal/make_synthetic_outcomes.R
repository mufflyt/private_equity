#!/usr/bin/env Rscript
# Deterministic SYNTHETIC call-outcomes generator for the pre-outcome rehearsal.
#
# NOTHING WRITTEN HERE IS A RESEARCH FINDING. Every clinician, NPI, call and outcome is
# invented; no real person is represented. Every row carries
#   synthetic = "SYNTHETIC - NOT RESEARCH FINDINGS"
# and primary_analysis.Rmd refuses a file with that column in the production root.
#
# Writes into `out_dir` (default rehearsal/output/):
#   SYNTHETIC_pe_obgyn_fielded_call_outcomes.csv      the main rehearsal file (gate-clean)
#   SYNTHETIC_pe_obgyn_study_database.csv             matching covariates for Table 1
#   SYNTHETIC_variant_duplicate_row.csv               validation: one call row duplicated
#   SYNTHETIC_variant_invalid_npi.csv                 validation: one NPI fails the checksum
#   SYNTHETIC_variant_unexpected_level.csv            validation: payer level "Medicare"
#   SYNTHETIC_variant_missing_outcome.csv             validation: 2 calls with obtained NA
#
# Coverage in the main file: obtained and not obtained; each clinician called twice (Medicaid and BCBS) so npi and pair clusters repeat; shared
# phone lines (within a practice, and 2 pairs whose members share one line); PE and non-PE;
# 12 PE platforms, two holding about half the PE arm; a sparse cell (RUCA 10, 3 clinicians);
# separation (every RUCA 10 call obtained an appointment); 44 of 200 pairs outside the analytic
# population, so the SAP.lock restriction to 156 pairs is exercised.

SYNTH_LABEL <- "SYNTHETIC - NOT RESEARCH FINDINGS"

make_synthetic_outcomes <- function(out_dir = file.path("rehearsal", "output"), seed = 20261211L) {
  set.seed(seed)
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  n_pair <- 200L

  # Invented NPIs that pass the Luhn check, starting at 1 like real type-1 NPIs.
  luhn_ok <- function(x) {
    d <- as.integer(strsplit(paste0("80840", x), "")[[1]])
    d <- rev(d)
    i <- seq_along(d) %% 2 == 0
    d[i] <- d[i] * 2
    d[d > 9] <- d[d > 9] - 9
    sum(d) %% 10 == 0
  }
  npis <- character(0)
  cand <- 1900000000
  while (length(npis) < 2 * n_pair) {
    cand <- cand + 7
    s <- sprintf("%.0f", cand)
    if (luhn_ok(s)) npis <- c(npis, s)
  }

  cl <- data.frame(
    NPI = npis,
    `Matched Pair ID` = rep(sprintf("SYN%03d", seq_len(n_pair)), each = 2),
    PE_or_Not = rep(c("PE", "Non-PE"), n_pair),
    State = rep(sample(c("CO", "TX", "FL", "AZ", "GA", "NC"), n_pair, replace = TRUE), each = 2),
    check.names = FALSE, stringsAsFactors = FALSE)
  pe <- cl$PE_or_Not == "PE"

  # Analytic population: 156 of 200 pairs eligible on both sides; the other 44 lose one member,
  # mostly PE-arm (platform exclusion or non-OB/GYN taxonomy), as in the real frame.
  bad_pairs <- sample(n_pair, 44)
  cl$Taxonomy_Is_OBGYN <- TRUE
  cl$Platform_Excluded <- FALSE
  for (k in seq_along(bad_pairs)) {
    row <- 2 * bad_pairs[k] - (if (k <= 40) 1 else 0)   # 40 PE-side, 4 control-side
    if (k %% 2 == 0 && pe[row]) cl$Platform_Excluded[row] <- TRUE else cl$Taxonomy_Is_OBGYN[row] <- FALSE
  }
  cl$Eligible <- cl$Taxonomy_Is_OBGYN & !cl$Platform_Excluded

  # 12 platforms, two large; controls carry none.
  plat <- sample(sprintf("Synthetic Platform %02d", 1:12), n_pair, replace = TRUE,
                 prob = c(0.26, 0.25, rep(0.049, 10)))
  cl$Platform <- ifelse(pe, plat[ceiling(seq_len(2 * n_pair) / 2)], NA)

  # Practice phone lines: mostly one per clinician, some shared within a practice, and two
  # pairs whose members share a line.
  cl$phone_id <- sprintf("PH%04d", seq_len(2 * n_pair))
  shared <- sample(which(pe), 15)
  cl$phone_id[shared] <- cl$phone_id[shared - 2]
  both <- c(5L, 77L)
  cl$phone_id[2 * both] <- cl$phone_id[2 * both - 1]
  same_pair <- tapply(cl$phone_id, cl$`Matched Pair ID`, function(p) p[1] == p[2])
  cl$same_phone_within_pair <- unname(same_pair[cl$`Matched Pair ID`])
  cl$clinicians_per_phone <- as.integer(table(cl$phone_id)[cl$phone_id])

  # SVI: uniform percentile rank, 5 missing spread across arms; mostly tract-level linkage.
  cl$CDC_SVI_real <- round(stats::runif(2 * n_pair, 0.02, 0.98), 4)
  cl$CDC_SVI_real[c(11, 40, 151, 222, 309)] <- NA
  cl$SVI_geocode_via <- ifelse(stats::runif(2 * n_pair) < 0.9, "census tract (address-level)",
                               "ZCTA area-weighted (address unplaceable)")
  cl$SVI_geocode_via[is.na(cl$CDC_SVI_real)] <- NA

  # RUCA: a sparse level (10) held by 3 clinicians; organisation size for controls.
  cl$RUCA <- sample(c(1, 1, 1, 2, 4, 7), 2 * n_pair, replace = TRUE)
  ruca10 <- c(60L, 200L, 333L)
  cl$RUCA[ruca10] <- 10
  cl$org_size_resolved <- ifelse(pe, NA, sample(c(1:8, 12, 25, 60), 2 * n_pair, replace = TRUE))

  # Random effects on the model scale.
  re_pair <- rep(stats::rnorm(n_pair, 0, 0.7), each = 2)
  re_npi  <- stats::rnorm(2 * n_pair, 0, 0.6)

  calls <- cl[rep(seq_len(nrow(cl)), each = 2), ]
  calls$payer <- rep(c("Medicaid", "BCBS"), nrow(cl))
  med <- calls$payer == "Medicaid"
  pe2 <- calls$PE_or_Not == "PE"
  i_cl <- rep(seq_len(nrow(cl)), each = 2)

  lp <- ifelse(med, ifelse(pe2, -0.4, 1.0), ifelse(pe2, 3.0, 3.2)) + re_pair[i_cl] + re_npi[i_cl]
  calls$obtained <- as.integer(stats::runif(nrow(calls)) < stats::plogis(lp))
  calls$obtained[calls$RUCA == 10] <- 1L          # separation inside the sparse RUCA cell

  base <- as.Date("2027-01-11")
  calls$call_date <- base + sample(0:4, nrow(calls), replace = TRUE)
  mu <- exp(log(ifelse(med, ifelse(pe2, 30, 22), ifelse(pe2, 14, 12))) +
            0.5 * re_pair[i_cl] + 0.5 * re_npi[i_cl])
  gap <- pmax(1L, stats::rnbinom(nrow(calls), size = 3, mu = mu * 7 / 5))
  calls$appointment_date <- as.Date(ifelse(calls$obtained == 1, calls$call_date + gap, NA),
                                    origin = "1970-01-01")
  calls$business_days_until_appointment <- mysterycall::mysterycall_count_business_days(
    calls$call_date, calls$appointment_date)
  calls$hold_time <- round(stats::rexp(nrow(calls), 1 / 90))
  calls$transfers <- stats::rpois(nrow(calls), 0.6)

  calls$synthetic <- SYNTH_LABEL
  rownames(calls) <- NULL
  w <- function(d, f) utils::write.csv(d, file.path(out_dir, f), row.names = FALSE, na = "")
  w(calls, "SYNTHETIC_pe_obgyn_fielded_call_outcomes.csv")

  # Matching covariates for the manuscript's Table 1 and the exposure-timing check.
  db <- cl[, c("NPI", "Matched Pair ID", "PE_or_Not", "State")]
  db$Credentials <- sample(c("MD", "DO"), nrow(db), replace = TRUE, prob = c(0.85, 0.15))
  db$Gender <- sample(c("Female", "Male"), nrow(db), replace = TRUE, prob = c(0.7, 0.3))
  db$Years_in_Practice <- sample(3:35, nrow(db), replace = TRUE)
  db$Open_Payments_Years <- sample(0:7, nrow(db), replace = TRUE)
  db$acquisition_year <- ifelse(db$PE_or_Not == "PE", sample(2016:2024, nrow(db), TRUE), NA)
  db$synthetic <- SYNTH_LABEL
  w(db, "SYNTHETIC_pe_obgyn_study_database.csv")

  # Validation variants, each one defect away from the main file.
  w(rbind(calls, calls[10, ]), "SYNTHETIC_variant_duplicate_row.csv")
  v <- calls
  v$NPI[v$NPI == v$NPI[1]] <- "1234567890"         # fails the NPI Luhn check
  w(v, "SYNTHETIC_variant_invalid_npi.csv")
  v <- calls
  miss <- c(101L, 602L)                             # two calls whose result was never recorded
  v$obtained[miss] <- NA
  v$appointment_date[miss] <- NA
  v$business_days_until_appointment[miss] <- NA
  w(v, "SYNTHETIC_variant_missing_outcome.csv")
  v <- calls
  v$payer[3] <- "Medicare"                          # a level the design never presents
  w(v, "SYNTHETIC_variant_unexpected_level.csv")

  stopifnot(all(calls$synthetic == SYNTH_LABEL), nrow(calls) == 800L,
            sum(tapply(cl$Eligible, cl$`Matched Pair ID`, all)) == 156L,
            !luhn_ok("1234567890"), all(vapply(npis, luhn_ok, logical(1))))
  invisible(calls)
}

if (sys.nframe() == 0L) make_synthetic_outcomes()
