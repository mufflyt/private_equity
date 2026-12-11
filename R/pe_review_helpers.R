# Helpers added by the December 2026 analysis review (SAP_AMENDMENTS.md). Pure functions of a
# data frame; primary_analysis.Rmd sources this file. Nothing here reads outcome data itself.

#' One row per clinician. The fielded database has one row per call (Medicaid and BCBS), so
#' Table 1 and balance statistics built on it count every clinician twice.
one_row_per_npi <- function(df, npi_col = "NPI") {
  if (!npi_col %in% names(df)) stop("No column '", npi_col, "'", call. = FALSE)
  if (anyNA(df[[npi_col]])) stop(npi_col, " has missing values", call. = FALSE)
  df[!duplicated(as.character(df[[npi_col]])), , drop = FALSE]
}

#' Platform sensitivity: leave-one-platform-out refits and a platform-level cluster bootstrap.
#'
#' Each PE platform is a cluster (two platforms hold about half the PE clinicians). A control
#' inherits the platform of its matched PE partner, so a pair is never split across clusters.
#' `fit_fun(data)` returns the estimate (link scale) of the SAP estimand, or NA on failure.
#'
#' shortcut: replace with mysterycall_platform_sensitivity() once mysterycall merges
#' feature/exposure-study-helpers
platform_sensitivity <- function(data, fit_fun, platform_col = "platform", B = 200L,
                                 seed = 20261210L) {
  if (!platform_col %in% names(data)) stop("No column '", platform_col, "'", call. = FALSE)
  plat <- as.character(data[[platform_col]])
  if (anyNA(plat) || any(!nzchar(plat))) stop(platform_col, " has blank values", call. = FALSE)
  platforms <- sort(unique(plat))
  if (length(platforms) < 2) stop("Need at least two platforms", call. = FALSE)
  safe <- function(d) tryCatch(as.numeric(fit_fun(d))[1], error = function(e) NA_real_)
  full <- safe(data)
  loo <- data.frame(dropped = platforms,
                    estimate = vapply(platforms, function(p) safe(data[plat != p, , drop = FALSE]),
                                      numeric(1)),
                    n_rows = vapply(platforms, function(p) sum(plat != p), numeric(1)),
                    row.names = NULL, stringsAsFactors = FALSE)
  set.seed(seed)
  boot <- vapply(seq_len(B), function(b) {
    take <- sample(platforms, length(platforms), replace = TRUE)
    # Re-label so a platform drawn twice forms two clusters, not one merged one.
    d <- do.call(rbind, lapply(seq_along(take), function(i) {
      x <- data[plat == take[i], , drop = FALSE]
      if ("pair" %in% names(x)) x$pair <- paste0(x$pair, "_b", i)
      if ("npi" %in% names(x)) x$npi <- paste0(x$npi, "_b", i)
      x
    }))
    safe(d)
  }, numeric(1))
  ok <- boot[is.finite(boot)]
  ci <- if (length(ok) >= 10) unname(stats::quantile(ok, c(0.025, 0.975))) else c(NA_real_, NA_real_)
  list(estimate = full, leave_one_out = loo, boot_ci = ci, boot_ok = length(ok), B = B)
}

#' Unconditional access contrast: PE minus non-PE cumulative probability of an offered
#' appointment within `horizon`, non-obtainment counted as never reaching access. The CI
#' resamples matched pairs, the unit of the design.
#'
#' shortcut: replace with mysterycall_access_contrast() once mysterycall merges
#' feature/exposure-study-helpers
access_contrast <- function(data, horizon, time_col = "business_days", offered_col = "obtained",
                            group_col = "pe", pair_col = "pair", B = 2000L, seed = 20261210L) {
  for (nm in c(time_col, offered_col, group_col, pair_col))
    if (!nm %in% names(data)) stop("No column '", nm, "'", call. = FALSE)
  if (!is.numeric(horizon) || length(horizon) != 1 || !is.finite(horizon) || horizon < 0)
    stop("horizon must be one non-negative number", call. = FALSE)
  g <- as.integer(data[[group_col]])
  if (anyNA(g) || !all(g %in% 0:1)) stop(group_col, " must be 0/1", call. = FALSE)
  off <- as.logical(data[[offered_col]])
  tm  <- suppressWarnings(as.numeric(data[[time_col]]))
  if (any(off %in% TRUE & is.na(tm))) stop("offered rows with missing time", call. = FALSE)
  if (anyNA(off)) stop(offered_col, " has missing values", call. = FALSE)
  reached <- off & !is.na(tm) & tm <= horizon
  pr <- as.character(data[[pair_col]])
  diff_of <- function(idx) mean(reached[idx][g[idx] == 1]) - mean(reached[idx][g[idx] == 0])
  est <- diff_of(seq_along(g))
  if (!is.finite(est)) stop("both arms must be present", call. = FALSE)
  rows_by_pair <- split(seq_along(pr), pr)
  set.seed(seed)
  boot <- vapply(seq_len(B), function(b) {
    diff_of(unlist(rows_by_pair[sample(length(rows_by_pair), replace = TRUE)], use.names = FALSE))
  }, numeric(1))
  boot <- boot[is.finite(boot)]
  data.frame(horizon = horizon, p_pe = mean(reached[g == 1]), p_nonpe = mean(reached[g == 0]),
             difference = est, ci_lower = unname(stats::quantile(boot, 0.025)),
             ci_upper = unname(stats::quantile(boot, 0.975)), n_pairs = length(rows_by_pair))
}

#' Exposure timing: every PE practice acquired before its call, no control acquired on or
#' before its call. Returns NULL with a message when the acquisition data are absent.
check_exposure_timing <- function(calls, acq_path, npi_col = "NPI", arm_col = "PE_or_Not",
                                  call_col = "call_date", acq_col = "acquisition_year") {
  if (!file.exists(acq_path)) {
    message("Exposure timing check skipped: ", basename(acq_path),
            " is not present, so acquisition dates cannot be compared with call dates.")
    return(invisible(NULL))
  }
  acq <- utils::read.csv(acq_path, colClasses = "character", check.names = FALSE)
  if (!acq_col %in% names(acq) || !npi_col %in% names(acq))
    stop(basename(acq_path), " lacks ", acq_col, " or ", npi_col, call. = FALSE)
  exposure_timing_violations(calls, acq[, c(npi_col, acq_col)], npi_col, arm_col, call_col, acq_col)
}

exposure_timing_violations <- function(calls, acq, npi_col = "NPI", arm_col = "PE_or_Not",
                                       call_col = "call_date", acq_col = "acquisition_year") {
  acq <- acq[!duplicated(as.character(acq[[npi_col]])), , drop = FALSE]
  k <- match(as.character(calls[[npi_col]]), as.character(acq[[npi_col]]))
  yr <- suppressWarnings(as.integer(substr(as.character(acq[[acq_col]][k]), 1, 4)))
  call_yr <- as.integer(format(as.Date(calls[[call_col]]), "%Y"))
  pe <- calls[[arm_col]] == "PE"
  # Year precision only: a PE acquisition in the call year cannot be shown to precede the call.
  bad_pe   <- pe & (is.na(yr) | is.na(call_yr) | yr >= call_yr)
  bad_ctrl <- !pe & !is.na(yr) & (is.na(call_yr) | yr <= call_yr)
  v <- calls[bad_pe | bad_ctrl, c(npi_col, arm_col, call_col), drop = FALSE]
  if (nrow(v)) stop(sprintf("Exposure timing violated for %d call(s): %d PE not acquired before the call, %d controls acquired on or before it",
                            nrow(v), sum(bad_pe), sum(bad_ctrl)), call. = FALSE)
  invisible(TRUE)
}

#' Multiplicity adjustment across the primary family named in the statistical analysis plan.
#'
#' Method and family are read from SAP.lock (`multiplicity_method`,
#' `multiplicity_family_primary`), never chosen here. `p` is a numeric vector named by the
#' family's estimand keys (e.g. `obtainment_primary_estimand`); its names must equal the
#' family exactly. A missing primary stops: no silent single-test correction.
#' @param p Named numeric p-values, one per primary.
#' @param sap The parsed plan (a named list, as read_sap() returns).
#' @return `p` adjusted, names preserved.
holm_primaries <- function(p, sap) {
  if (!is.list(sap) || is.null(sap[["multiplicity_method"]]) ||
      is.null(sap[["multiplicity_family_primary"]]))
    stop("holm_primaries() needs the statistical analysis plan (SAP.lock) with multiplicity_method ",
         "and multiplicity_family_primary", call. = FALSE)
  method <- trimws(sap[["multiplicity_method"]])
  if (!identical(method, "holm"))
    stop("SAP.lock multiplicity_method is '", method, "'; the approved method is holm", call. = FALSE)
  fam <- trimws(strsplit(sap[["multiplicity_family_primary"]], ",")[[1]])
  if (!is.numeric(p) || is.factor(p) || is.null(names(p)) ||
      !identical(sort(names(p)), sort(fam)) || anyDuplicated(names(p)))
    stop("holm_primaries() needs one numeric p-value for each primary in SAP.lock ",
         "multiplicity_family_primary (", paste(fam, collapse = ", "), "); got: ",
         paste(names(p), collapse = ", "), call. = FALSE)
  if (anyNA(p))
    stop("primary p-value unavailable for ", paste(names(p)[is.na(p)], collapse = ", "),
         ": SAP.lock multiplicity_family_primary adjusts both primaries together; ",
         "a single-test correction is not the approved analysis", call. = FALSE)
  if (any(p < 0 | p > 1)) stop("primary p-values must be in [0, 1]", call. = FALSE)
  stats::p.adjust(p, method = method)
}

#' Adjusted cell means for the four ownership-by-payer cells (statistical analysis plan
#' amendment, PI 2026-12-11): CONDITIONAL estimated marginal means, random effects at zero and
#' svi_z at its sample mean, on the response scale, via emmeans. pe and medicaid are integer 0/1
#' in the design, so `at` is required: without it emmeans averages them into one row.
#' @return Data frame, one row per cell (pe, medicaid), with the emmeans response-scale columns.
pe_cell_means <- function(fit) {
  as.data.frame(emmeans::emmeans(fit, ~ pe * medicaid, at = list(pe = 0:1, medicaid = 0:1),
                                 type = "response"))
}

#' Absolute obtainment difference, PE minus independent, on the probability scale with a
#' delta-method confidence interval (conditional: random effects at zero, svi_z at its mean).
#' @param level Confidence level; the analysis passes SAP.lock ci_level.
#' @return One-row data frame from confint(): contrast, estimate, SE, df, lower and upper limits.
pe_absolute_difference <- function(fit, level) {
  ad <- emmeans::contrast(emmeans::regrid(emmeans::emmeans(fit, ~ pe, at = list(pe = 0:1))),
                          "revpairwise")
  as.data.frame(stats::confint(ad, level = level))
}
