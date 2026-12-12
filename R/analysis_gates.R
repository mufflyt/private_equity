# Gates that stop the analysis rather than report on it afterwards.
#
# This repository already had roughly 640 test assertions when these were written, and the
# analysis would still run with 85 of them failing. Tests report; gates block. Every function
# here throws.
#
# Each gate corresponds to a defect that actually occurred in this project:
#
#   gate_provenance    CDC_SVI and seven sibling columns were rnorm() draws presented as
#                      measurements. Nothing about the values revealed it.
#   gate_missingness   CDC_SVI was present for 200/200 PE clinicians and 106/200 controls;
#                      a complete-case fit would have deleted 47% of the control arm on a
#                      basis related to exposure.
#   key_join_index     The NPI float suffix, the ZIP leading-zero loss, and a sprintf("%02s")
#                      that pads with spaces each produced a silent zero-row or partial join.
#                      The coverage check itself is mysterycall::mysterycall_safe_left_join();
#                      only the key normalisation is local.
#   gate_sap           A power analysis reported a 2-df joint test of "any ownership effect"
#                      as though it were the 1-df interaction the plan names.
#   gate_clustering    400 clinicians are reached through 385 practice lines; two matched
#                      pairs put both arms on one line.
#   gate_analytic_n    The power calculation gave all 800 calls a wait time. The study will
#                      observe about 622, and the identifying cell falls from 200 to ~82.
#   gate_population    SAP.lock was amended to name an analytic_population and nothing applied
#                      it. The plan read as restricted while the fit was unrestricted, which is
#                      invisible in the output -- the same shape as the gate_sap defect.
#
# Sourcing this file has no side effects.

suppressMessages(library(mysterycall))

GATE_ROOT <- tryCatch(normalizePath(file.path(dirname(sys.frame(1)$ofile), "..")),
                      error = function(e) getwd())

gate_fail <- function(gate, ...) {
  msg <- paste0(...)
  stop(sprintf("\n\n  GATE FAILED: %s\n  %s\n\n  This gate blocks the analysis deliberately. ",
               gate, gsub("\n", "\n  ", msg)),
       "Fix the data or the code.\n  Do not relax the gate to get a run to complete.\n",
       call. = FALSE)
}

gate_pass <- function(gate, ...) {
  message(sprintf("  [pass] %-22s %s", gate, paste0(...)))
  invisible(TRUE)
}

# ---------------------------------------------------------------------------- manifest

#' Read the provenance manifest.
#'
#' Every column that reaches a model must be declared here with a status and a distributional
#' family. A column that is not declared is not usable, which inverts the default: silence
#' means "unknown provenance", not "fine".
read_manifest <- function(path = file.path(GATE_ROOT, "analysis_manifest.csv")) {
  if (!file.exists(path)) gate_fail("manifest", "No provenance manifest at ", path)
  m <- utils::read.csv(path, colClasses = "character", check.names = FALSE)
  need <- c("column", "status", "family", "source")
  miss <- setdiff(need, names(m))
  if (length(miss)) gate_fail("manifest", "Manifest lacks columns: ", paste(miss, collapse = ", "))
  ok_status <- c("measured", "derived", "simulated", "identifier", "outcome")
  bad <- setdiff(unique(m$status), ok_status)
  if (length(bad)) gate_fail("manifest", "Unknown status value(s): ", paste(bad, collapse = ", "),
                             "\nAllowed: ", paste(ok_status, collapse = ", "))
  m
}

#' Gate 1. Provenance.
#'
#' @param df       the analytic data frame
#' @param analytic character vector of columns that will enter a model
#' @param manifest as returned by read_manifest()
gate_provenance <- function(df, analytic, manifest = read_manifest()) {
  undeclared <- setdiff(analytic, manifest$column)
  if (length(undeclared)) {
    gate_fail("provenance",
              "Analytic variable(s) absent from analysis_manifest.csv:\n    ",
              paste(undeclared, collapse = "\n    "),
              "\n\n  A variable with no declared source cannot be distinguished from a ",
              "simulation.\n  Add it to the manifest with its status, family and source.")
  }
  rows <- manifest[match(analytic, manifest$column), , drop = FALSE]

  sim <- rows$column[rows$status == "simulated"]
  if (length(sim)) {
    gate_fail("provenance",
              "Simulated variable(s) entering a model:\n    ",
              paste(sprintf("%s  (%s)", sim, rows$source[rows$status == "simulated"]),
                    collapse = "\n    "),
              "\n\n  These are not measurements. Source them or remove them from the model.")
  }

  present <- intersect(analytic, names(df))
  if (length(present) != length(analytic)) {
    gate_fail("provenance", "Analytic variable(s) missing from the data frame: ",
              paste(setdiff(analytic, names(df)), collapse = ", "))
  }

  for (i in seq_len(nrow(rows))) gate_family(df[[rows$column[i]]], rows$column[i], rows$family[i])
  gate_pass("provenance", sprintf("%d analytic variable(s) declared and measured", length(analytic)))
}

#' Distributional contract implied by a variable's declared family.
#'
#' A percentile rank is uniform on [0,1] by construction, which is the property the simulated
#' CDC_SVI column failed: it rejected uniformity at P < 0.001 while failing to reject normality
#' at P = 0.985. The uniformity check is deliberately lenient (P > 0.001) so that a genuinely
#' non-representative sample of tracts does not trip it; it is aimed at a generated column, not
#' at sampling variation.
gate_family <- function(x, nm, family) {
  v <- suppressWarnings(as.numeric(x))
  v <- v[!is.na(v)]
  if (!length(v) && family %in% c("percentile", "proportion", "count", "continuous")) {
    gate_fail("family", nm, " has no non-missing numeric values")
  }
  chk <- function(cond, why) if (!isTRUE(cond)) gate_fail("family", nm, " (", family, "): ", why)

  switch(family,
    percentile = {
      chk(all(v >= 0 & v <= 1), sprintf("values outside [0,1]: min %.4f max %.4f", min(v), max(v)))
      clamp <- (isTRUE(all.equal(min(v), 0.01)) || isTRUE(all.equal(max(v), 0.99)))
      chk(!clamp, "extremes sit exactly on 0.01 / 0.99, the signature of a pmax/pmin clamp")
      chk(mean(v == min(v)) < 0.02 && mean(v == max(v)) < 0.02,
          "more than 2% of values pile on an extreme, which a percentile rank does not do")
      if (length(v) >= 30) {
        p <- suppressWarnings(stats::ks.test(v, "punif", 0, 1)$p.value)
        chk(p > 0.001, sprintf("rejects Uniform(0,1) at P = %.3g; a percentile rank should not", p))
      }
    },
    proportion = chk(all(v >= 0 & v <= 100), "values outside [0,100]"),
    count      = {
      chk(all(v >= 0), "negative count")
      chk(all(abs(v - round(v)) < 1e-8), "non-integer count")
    },
    continuous  = chk(all(is.finite(v)), "non-finite values"),
    identifier  = invisible(NULL),
    categorical = invisible(NULL),
    gate_fail("family", nm, ": unknown family '", family, "'")
  )
  invisible(TRUE)
}

# ---------------------------------------------------------------------------- missingness

#' Gate 2. Missingness must not depend on exposure.
#'
#' This gate was documented as delegating to mysterycall::mysterycall_gate_missingness(),
#' "promoted into the package from this file". No such export has ever existed -- not in the
#' package namespace, not in its sources. Every call therefore raised "not an exported object
#' from 'namespace:mysterycall'", which gate_missingness caught and re-threw as a gate failure.
#' The gate did not check missingness; it failed closed on a typo, and its own tests recorded
#' the resulting error text as though it were the finding. See the commit that restored this.
#'
#' The implementation is local until the promotion actually happens. test-analysis-gates.R
#' asserts that the phantom name is absent from both this file and the package namespace, so
#' if the function is ever really added, that test fails and asks for the delegation back.
#'
#' A covariate that is wholly present or wholly absent is skipped: it carries no missingness
#' pattern that could depend on anything, so it is evidence neither way.
gate_missingness <- function(df, analytic, arm_col = "PE_or_Not", alpha = 0.01) {
  if (!arm_col %in% names(df)) gate_fail("missingness", "No arm column '", arm_col, "'")
  arms <- sort(unique(as.character(df[[arm_col]])))
  if (length(arms) != 2L)
    gate_fail("missingness", arm_col, " must have exactly 2 levels; found ",
              length(arms), " (", paste(arms, collapse = ", "), ")")

  rows <- lapply(analytic, function(v) {
    if (!v %in% names(df)) gate_fail("missingness", "No column '", v, "' to test")
    na     <- is.na(df[[v]])
    n_miss <- vapply(arms, function(a) sum(na & df[[arm_col]] == a), integer(1))
    n_tot  <- vapply(arms, function(a) sum(df[[arm_col]] == a), integer(1))
    degenerate <- !any(na) || all(na)
    p <- if (degenerate) NA_real_ else suppressWarnings(
      stats::fisher.test(matrix(c(n_miss, n_tot - n_miss), nrow = 2L))$p.value)
    data.frame(variable  = v,
               arms      = paste(arms,   collapse = " / "),
               missing   = paste(n_miss, collapse = " / "),
               n         = paste(n_tot,  collapse = " / "),
               p_value   = p,
               dependent = isTRUE(p < alpha),
               stringsAsFactors = FALSE)
  })
  out <- tibble::as_tibble(do.call(rbind, rows))

  bad <- out[out$dependent, , drop = FALSE]
  if (nrow(bad)) {
    detail <- sprintf("%s: missing %s of %s across %s -- missingness depends on %s (Fisher P = %.3g)",
                      bad$variable, bad$missing, bad$n, bad$arms, arm_col, bad$p_value)
    gate_fail("missingness", paste(detail, collapse = "\n"),
              "\n\nA complete-case fit would delete those rows on a basis related to exposure, ",
              "so the loss is not ignorable and the estimate is not the one the plan names. ",
              "Reconstruct the covariate, or drop it from the model and say so.")
  }
  gate_pass("missingness", sprintf("independent of arm for %d covariate(s)", length(analytic)))
  invisible(out)
}

#' Gate 6. The fitted data must be the population the plan declares.
#'
#' SAP.lock can name an analytic_population -- a restriction of the fielded frame that the
#' primary estimand refers to. A named population that nothing applies is worse than no
#' population at all: the plan reads as restricted while the fit is unrestricted, and the
#' difference is invisible in the output. That is the same failure shape as gate_sap, where a
#' 2-df joint test was reported as the 1-df interaction the plan named.
#'
#' sap_restrict() applies the restriction. gate_population() refuses to certify data that has
#' not had it applied, so the restriction cannot be skipped by forgetting to call the first one.
#' Both are no-ops when SAP.lock declares no population, so a plan without one is unaffected.
sap_restrict <- function(df, sap = read_sap(), pair_col = "Matched Pair ID") {
  col <- sap[["analytic_population_column"]]
  if (is.null(col) || !nzchar(trimws(col))) return(df)
  col <- trimws(col)
  if (!col %in% names(df))
    gate_fail("population", "SAP names analytic_population_column '", col,
              "' but the data has no such column")
  if (!pair_col %in% names(df))
    gate_fail("population", "no pair column '", pair_col, "' to restrict on")
  ok <- toupper(trimws(as.character(df[[col]]))) %in% "TRUE"
  whole <- tapply(ok, df[[pair_col]], all)
  keep  <- as.character(df[[pair_col]]) %in% names(whole)[whole]
  message(sprintf("  [pass] %-22s %d of %d pairs retained (%d of %d rows)",
                  "population", sum(whole), length(whole), sum(keep), length(keep)))
  df[keep, , drop = FALSE]
}

gate_population <- function(df, sap = read_sap(), pair_col = "Matched Pair ID") {
  col <- sap[["analytic_population_column"]]
  if (is.null(col) || !nzchar(trimws(col))) return(invisible(TRUE))
  col <- trimws(col)
  if (!col %in% names(df))
    gate_fail("population", "SAP names analytic_population_column '", col,
              "' but the data has no such column")
  bad <- sum(!toupper(trimws(as.character(df[[col]]))) %in% "TRUE")
  if (bad > 0L)
    gate_fail("population", sprintf(
      "%d of %d rows are outside the declared analytic population.\n%s = %s\n",
      bad, nrow(df), "analytic_population", sap[["analytic_population"]]),
      "Call sap_restrict() before fitting. The plan names a restricted population; ",
      "fitting the whole frame reports a different estimand than the one pre-specified.")
  declared <- suppressWarnings(as.integer(sap[["analytic_population_n_pairs"]]))
  if (!is.na(declared) && pair_col %in% names(df)) {
    have <- length(unique(df[[pair_col]]))
    if (have != declared)
      gate_fail("population", sprintf(
        "SAP declares analytic_population_n_pairs = %d; the data carries %d. ", declared, have),
        "Either the frame changed or the declaration is stale; both require an amendment.")
  }
  gate_pass("population", sprintf("restricted as declared (%s)", sap[["analytic_population"]]))
  invisible(TRUE)
}

# ---------------------------------------------------------------------------- joins
#
# There is no local join gate any more. mysterycall already exports the canonical ones:
#
#     mysterycall::mysterycall_safe_left_join(left, right, by, min_coverage = , ...)
#     mysterycall::mysterycall_safe_inner_join()
#     mysterycall::mysterycall_safe_semi_join()
#     mysterycall::mysterycall_safe_anti_join()
#     mysterycall::mysterycall_assert_unique_keys(.data, key_cols)
#
# They cover more than the local assert_join() did -- key uniqueness on the right-hand side,
# a duplication ceiling, and an optional written report -- and they are tested in the package.
# See docs/CANONICAL_SOURCES_AUDIT.md (A4).
#
# `key_join_index()` remains only because the study joins by a repaired key rather than by a
# shared column: the NPI is stored as "1003038688.0" in one artifact and "1003038688" in
# another, so the key has to be normalised on both sides before any join verb can see it. It
# delegates the coverage check to mysterycall rather than reimplementing it.

#' Match `x` into `table` on a normalised key, verifying coverage with mysterycall.
#'
#' @param key_fun applied to both sides before matching, e.g. `npi_key`
#' @param min_match required match rate; passed to mysterycall as `min_coverage`
key_join_index <- function(x, table, min_match = 1.0, label = "join", key_fun = identity) {
  lhs <- data.frame(.key = key_fun(x), stringsAsFactors = FALSE)
  rhs <- data.frame(.key = key_fun(table), stringsAsFactors = FALSE)
  rhs <- rhs[!duplicated(rhs$.key), , drop = FALSE]
  rhs$.present <- TRUE

  joined <- tryCatch(
    mysterycall::mysterycall_safe_left_join(
      lhs, rhs, by = ".key",
      min_coverage = min_match,
      label_left  = label,
      label_right = paste0(label, " (reference)")),
    error = function(e) gate_fail("join", label, ": ", conditionMessage(e),
                                  "\n\n  A partial join is how the NPI float suffix and the ZIP ",
                                  "zero-truncation reached the data.\n  Check for type coercion ",
                                  "and padding before widening the tolerance."))

  rate <- mean(!is.na(joined$.present))
  gate_pass("join", sprintf("%s matched %.1f%% of %d keys", label, 100 * rate, nrow(lhs)))
  match(lhs$.key, rhs$.key)
}

# ---------------------------------------------------------------------------- SAP lock

# The plan reader, the formula gate and the hash are mysterycall's (mysterycall_read_sap(),
# mysterycall_gate_sap(), mysterycall_sap_hash()); these wrappers only supply this repo's
# default path. read_sap() now also VERIFIES the recorded hash, so an edited plan fails at
# read time rather than only in the blocking runner.
#
# mysterycall_sap_hash() hashes the file text (every line except the "# sha256 =" line, each
# newline-terminated), not a serialized R object as the local sap_hash() did, so the hash
# recorded before 2026-12 does not verify under it. SAP.lock was re-hashed with the package
# function when this delegation landed; the plan body is unchanged.
read_sap <- function(path = file.path(GATE_ROOT, "SAP.lock"), verify = TRUE) {
  if (!file.exists(path)) gate_fail("sap", "No frozen SAP at ", path)
  mysterycall::mysterycall_read_sap(path, verify = verify)
}

#' Gate 4. The model about to be fitted must be the model the plan names.
gate_sap <- function(formula, key, family = NULL, sap = read_sap()) {
  term <- mysterycall::mysterycall_gate_sap(formula, key, family = family, sap = sap)
  gate_pass("sap", sprintf("%s matches the frozen plan", key))
  invisible(term)
}

#' Every assumed magnitude must cite a source.
gate_sourced_constants <- function(sap = read_sap()) {
  consts <- grep("^effect_.*[^e]$|^effect_.*_irr$", names(sap), value = TRUE)
  consts <- consts[!grepl("_source$", consts)]
  missing <- consts[!paste0(consts, "_source") %in% names(sap)]
  if (length(missing)) {
    gate_fail("constants", "Assumed magnitude(s) with no recorded source: ",
              paste(missing, collapse = ", "),
              "\n\n  The superseded 1.167 interaction was invented rather than derived. ",
              "Cite or remove.")
  }
  empty <- consts[vapply(paste0(consts, "_source"),
                         function(k) !nzchar(trimws(sap[[k]])), logical(1))]
  if (length(empty)) gate_fail("constants", "Empty source for: ", paste(empty, collapse = ", "))
  gate_pass("constants", sprintf("%d assumed magnitude(s) sourced", length(consts)))
}

sap_hash <- function(path = file.path(GATE_ROOT, "SAP.lock")) mysterycall::mysterycall_sap_hash(path)

sap_write_hash <- function(path = file.path(GATE_ROOT, "SAP.lock")) {
  h <- sap_hash(path)
  ln <- readLines(path, warn = FALSE)
  ln <- ln[!grepl("^# *sha256", ln)]
  writeLines(c(ln, sprintf("# sha256 = %s", h)), path)
  message("SAP.lock hash written: ", h)
  invisible(h)
}

# ---------------------------------------------------------------------------- structure

#' Gate 5. The declared clustering unit must exist and must describe the data.
gate_clustering <- function(df, unit, expect_n = NULL, max_size = NULL) {
  if (!unit %in% names(df)) gate_fail("clustering", "No clustering column '", unit, "'")
  k <- df[[unit]]
  if (any(is.na(k) | !nzchar(trimws(as.character(k))))) {
    gate_fail("clustering", unit, " has blank values; those rows would silently form one cluster")
  }
  n <- length(unique(k))
  sz <- max(table(k))
  if (!is.null(expect_n) && n != expect_n) {
    gate_fail("clustering", sprintf("%s yields %d clusters; %d were expected", unit, n, expect_n))
  }
  if (!is.null(max_size) && sz > max_size) {
    gate_fail("clustering", sprintf("largest %s cluster holds %d rows; the limit is %d",
                                    unit, sz, max_size))
  }
  gate_pass("clustering", sprintf("%s: %d clusters, largest %d rows", unit, n, sz))
}

#' Gate 6. The analytic sample must be the size the design implies.
#'
#' `expected` is a named vector of cell counts. A deviation beyond `tol` means the analysis is
#' fitting something other than the design that was powered.
gate_analytic_n <- function(observed, expected, tol = 0.05, label = "analytic N") {
  nm <- union(names(observed), names(expected))
  o <- as.numeric(observed[nm]); o[is.na(o)] <- 0
  e <- as.numeric(expected[nm]); e[is.na(e)] <- 0
  rel <- ifelse(e > 0, abs(o - e) / e, ifelse(o > 0, Inf, 0))
  bad <- which(rel > tol)
  if (length(bad)) {
    gate_fail("analytic n",
              label, " departs from the powered design:\n    ",
              paste(sprintf("%-24s observed %6.0f  expected %6.0f  (%.0f%%)",
                            nm[bad], o[bad], e[bad], 100 * rel[bad]), collapse = "\n    "),
              "\n\n  Power was computed for the expected counts. If the observed counts are ",
              "correct,\n  the power statement must be recomputed before the result is ",
              "interpreted.")
  }
  gate_pass("analytic n", sprintf("%s within %.0f%% of the powered design", label, 100 * tol))
}

# ---------------------------------------------------------------------------- preflight

#' Gate 7. Geographic joins on `tract_geoid` must share one Census vintage.
#'
#' ACS tract boundaries change at each redistricting; a 2010-vintage GEOID and a 2020-vintage
#' GEOID can be the same 11 digits in shape while identifying different geography. There is no
#' vintage column anywhere in this pipeline -- `tract_geoid` is a bare string on both sides of
#' every join -- so a future re-fetch on the wrong vintage would produce a join that succeeds
#' (same format, no error) while silently attaching each clinician's covariates to the wrong
#' tract. The only thing that would reveal that today is the match rate collapsing, which is
#' exactly what this gate checks instead of waiting for someone to notice.
#'
#' @param min_overlap required fraction of `left`'s distinct GEOIDs found in `right`
gate_tract_geoid_vintage <- function(left, right, left_col = "tract_geoid",
                                     right_col = "tract_geoid", min_overlap = 0.90,
                                     label = "tract_geoid vintage") {
  l <- as.character(left[[left_col]]); l <- l[nzchar(l) & !is.na(l)]
  r <- as.character(right[[right_col]]); r <- r[nzchar(r) & !is.na(r)]
  if (!length(l)) gate_fail(label, "left side has no non-empty ", left_col, " values")

  bad_len <- unique(nchar(l))[!unique(nchar(l)) %in% 11L]
  if (length(bad_len)) {
    gate_fail(label, "GEOID(s) not 11 characters (state+county+tract): lengths ",
              paste(bad_len, collapse = ", "),
              "\n\n  A short GEOID is usually a dropped leading zero, not a genuine mismatch, ",
              "but either way\n  it cannot be a valid 2020-vintage census tract identifier.")
  }

  overlap <- length(intersect(unique(l), r)) / length(unique(l))
  if (overlap < min_overlap) {
    gate_fail(label,
              sprintf("only %.1f%% of %d distinct GEOIDs on the left are found on the right ",
                      100 * overlap, length(unique(l))),
              "(need >= ", sprintf("%.0f%%", 100 * min_overlap), ").",
              "\n\n  Real 2010-vs-2020 tract boundaries overlap at a small fraction of this rate ",
              "because\n  redistricting splits and merges most tracts. This collapse is the ",
              "signature of joining\n  across a vintage boundary, not of ordinary missing data. ",
              "Check which vintage each side\n  was fetched on (search for 'vintage=' / ",
              "'Census2020_Current' / the ACS survey year) before\n  treating this as a coverage ",
              "problem to patch over.")
  }
  # Per state as well: one lost state hides under a healthy overall rate. Connecticut's 2022
  # relabel (counties -> planning regions) dropped every CT clinician at 97.4% overall
  # overlap. Convert CT GEOIDs with mufflyaccess::ct_tract_to_planning_region() first.
  tryCatch(mufflyaccess::assert_tract_geoid_coverage(
             data.frame(g = l), data.frame(g = r), left_col = "g", right_col = "g",
             min_overlap = min_overlap, context = label),
           error = function(e) gate_fail(label, conditionMessage(e)))
  gate_pass(label, sprintf("%.1f%% GEOID overlap (%d distinct)", 100 * overlap, length(unique(l))))
}

# ---------------------------------------------------------------------------- power-curve output

#' Gate 8. A power-curve results table must be internally arithmetic-consistent and finite.
#'
#' Every power scenario in this pipeline is defined by a physician count, an arm count and a
#' calls-per-physician count that are supposed to multiply together; a scenario where they do
#' not is a scenario where someone edited one column (typically `Pairs`, to explore a new grid)
#' without regenerating the derived ones. Power itself is a probability: an NA/NaN/Inf value or
#' one outside [0,1] means a fit failed silently rather than a real result of 0 or 1.
#'
#' This does NOT check which denominator (e.g. all 800 calls vs. an obtainment-adjusted count)
#' is scientifically correct for a given scenario -- that is an estimand choice made at the call
#' site, not something a generic integrity check can decide. It only checks that whatever
#' denominator a row claims is the one its own other columns imply.
# Delegated to mysterycall::mysterycall_gate_power_curve() (finite power in [0,1], physicians =
# 2 x pairs, calls = arms x physicians); this wrapper only supplies this repo's column names.
gate_power_curve_integrity <- function(df, pairs_col = "Pairs", physicians_col = "Physicians",
                                       calls_col = "Total_Calls", power_col = "Power",
                                       arms = 2L, label = "power curve") {
  mysterycall::mysterycall_gate_power_curve(df, pairs_col = pairs_col,
                                            physicians_col = physicians_col,
                                            calls_col = calls_col, power_col = power_col,
                                            per_unit = 2, arms = arms)
  gate_pass(label, sprintf("%d row(s) finite, in-range, and arithmetic-consistent", nrow(df)))
}

# ---------------------------------------------------------------------------- manifest sources

#' Gate 9. Every non-simulated, non-identifier manifest entry must cite a real source.
#'
#' `read_manifest()` already requires the `source` column to exist; it does not require it to
#' be non-empty or non-placeholder. A column marked "measured" with a blank or "TBD" source is
#' indistinguishable, to gate_provenance(), from one with a real citation -- it would pass
#' gate_provenance() while still being untraceable to anyone reading the manifest. This is the
#' check that closes that gap, run over the whole manifest rather than only the columns a given
#' model happens to use.
gate_manifest_sources_populated <- function(manifest = read_manifest(),
                                            placeholder = c("TBD", "TODO", "UNKNOWN", "?", "N/A", "NA")) {
  cited_statuses <- c("measured", "derived", "outcome")
  rows <- manifest[manifest$status %in% cited_statuses, , drop = FALSE]
  blank <- rows$column[!nzchar(trimws(rows$source))]
  vague <- rows$column[toupper(trimws(rows$source)) %in% toupper(placeholder)]
  bad <- union(blank, vague)
  if (length(bad)) {
    gate_fail("manifest sources",
              "Column(s) with status in {", paste(cited_statuses, collapse = ", "),
              "} but no real source:\n    ", paste(bad, collapse = "\n    "),
              "\n\n  A manifest entry that says 'measured' with an empty or placeholder source ",
              "is exactly the\n  gap that let CDC_SVI enter the model as a measurement while ",
              "actually being rnorm().\n  Cite the real source or change the status to ",
              "'simulated'.")
  }
  gate_pass("manifest sources", sprintf("%d/%d cited-status column(s) have a real source",
                                        nrow(rows) - length(bad), nrow(rows)))
}

#' Gate 10. A computed business-days-to-appointment column must match the canonical calculator.
#'
#' There is no local business-day arithmetic in this pipeline, and there should not be: getting
#' Mon-Fri-excluding-federal-holidays counting right by hand is exactly the kind of thing that
#' looks correct on a spot check and is quietly wrong on the case that matters (a call placed the
#' Friday before a federal Monday holiday, a same-day appointment, a multi-week span). The
#' canonical calculator is mysterycall_count_business_days(): start_date exclusive, end_date
#' inclusive, `end_date < start_date` or either NA returns NA, `end_date == start_date` returns 0.
#' This gate does not recompute the arithmetic itself; it re-derives the column from the raw
#' dates via that canonical function and asserts agreement, so a hand-rolled `as.numeric(appt -
#' call)` (which counts calendar days, includes weekends, and is off by the inclusive/exclusive
#' boundary) fails loudly instead of silently corrupting the primary outcome.
#'
#' @param df           data frame holding the raw dates and the already-computed column
#' @param call_col     column of call dates (Date, POSIXct, or "YYYY-MM-DD" character)
#' @param appt_col     column of appointment dates, same accepted types
#' @param computed_col column already claiming to hold business days from call_col to appt_col
#' @param calendar     passed through to mysterycall_count_business_days(); NULL uses its
#'                     built-in 2021-2036 US federal holiday calendar
gate_business_days_correct <- function(df, call_col = "call_date", appt_col = "appointment_date",
                                       computed_col = "business_days_until_appointment",
                                       calendar = NULL, label = "business days") {
  need <- c(call_col, appt_col, computed_col)
  miss <- setdiff(need, names(df))
  if (length(miss)) gate_fail(label, "missing column(s): ", paste(miss, collapse = ", "))

  want <- mysterycall::mysterycall_count_business_days(df[[call_col]], df[[appt_col]],
                                                       calendar = calendar)
  got  <- suppressWarnings(as.numeric(df[[computed_col]]))

  both_na <- is.na(want) & is.na(got)
  mism <- which(!both_na & (is.na(want) != is.na(got) | want != got))
  if (length(mism)) {
    show <- head(mism, 10)
    gate_fail(label,
              sprintf("%d/%d row(s) disagree with mysterycall_count_business_days(); row(s): %s%s",
                      length(mism), nrow(df), paste(show, collapse = ", "),
                      if (length(mism) > 10) ", ..." else ""),
              "\n\n  Detail for the first mismatch (row ", mism[1], "): ", call_col, " = ",
              as.character(df[[call_col]][mism[1]]), ", ", appt_col, " = ",
              as.character(df[[appt_col]][mism[1]]), ", stored ", computed_col, " = ",
              format(got[mism[1]]), ", canonical value = ", format(want[mism[1]]),
              "\n\n  Recompute ", computed_col, " with mysterycall::mysterycall_business_days() ",
              "or\n  mysterycall::mysterycall_count_business_days() rather than manual date ",
              "arithmetic.")
  }
  gate_pass(label, sprintf("%d row(s) match mysterycall_count_business_days()", nrow(df)))
}

# ---------------------------------------------------------------------------- overdispersion

#' Gate 11. A fitted Poisson model must not be overdispersed; if it is, say so and name the fix.
#'
#' Wait time, hold time, transfer count and calls-per-office are all counts in this study, and
#' count data this heterogeneous (physician-level random effects, insurance-arm heterogeneity,
#' a small number of clinics driving many calls) is routinely overdispersed -- which is exactly
#' why the frozen analysis plan already specifies glmmTMB(..., family = nbinom2) rather than
#' Poisson (SAP.lock; see also run_new_power_analysis.R's header note on the glm.nb-vs-glmmTMB
#' choice). A Poisson fit understates standard errors under overdispersion, which overstates
#' significance -- a silent false positive, not a crash, which is why this needs to be a gate
#' and not just a reviewer's habit of remembering to check.
#'
#' Delegates the actual dispersion arithmetic to `mysterycall::mysterycall_overdispersion_test()`
#' rather than recomputing the Pearson chi-square/df statistic locally -- this gate originally
#' reimplemented that math from scratch, which turned out to duplicate a canonical function that
#' already existed in mysterycall (same statistic, same default 1.5 threshold, same remedy),
#' undetected until an audit compared the two. `threshold` now defaults to
#' `mysterycall::mysterycall_overdispersion_threshold()` so the two never drift apart again.
#'
#' Only fires for a Poisson family. A model already fit as negative-binomial (family name
#' matching "Negative Binomial" or "nbinom", e.g. MASS::glm.nb or glmmTMB(family = nbinom2))
#' passes without comment, since that is already the recommended remedy, not the defect.
#'
#' @param model     a fitted model with `family()`, `residuals(type = "pearson")` and
#'                  `df.residual()` methods (glm, MASS::glm.nb, glmmTMB, ...)
#' @param threshold dispersion ratio above which a Poisson fit is flagged
gate_overdispersion <- function(model, threshold = mysterycall::mysterycall_overdispersion_threshold(),
                                label = "overdispersion") {
  fam <- tryCatch(family(model)$family, error = function(e) NA_character_)
  if (is.na(fam)) {
    gate_fail(label, "could not determine the model's family via family(model)$family; ",
              "pass a glm, MASS::glm.nb, or glmmTMB object")
  }
  if (grepl("negative binomial|nbinom", fam, ignore.case = TRUE)) {
    gate_pass(label, sprintf("family '%s' is already negative-binomial; not applicable", fam))
    return(invisible(TRUE))
  }
  if (!grepl("poisson", fam, ignore.case = TRUE)) {
    gate_pass(label, sprintf("family '%s' is neither Poisson nor negative-binomial; not applicable", fam))
    return(invisible(TRUE))
  }

  chk <- mysterycall::mysterycall_overdispersion_test(model)

  if (chk$phi > threshold) {
    gate_fail(label,
              sprintf("Pearson dispersion ratio %.2f exceeds the threshold of %.2f for a Poisson fit",
                      chk$phi, threshold),
              "\n\n  ", chk$sentence,
              "\n\n  Refit with MASS::glm.nb(...) or glmmTMB(..., family = nbinom2), which this ",
              "study's own\n  frozen plan already specifies for its count outcomes. Do not raise ",
              "`threshold` to make\n  this pass -- that hides the same problem it is built to catch.")
  }
  gate_pass(label, sprintf("Pearson dispersion ratio %.2f (Poisson fit, threshold %.2f)",
                           chk$phi, threshold))
}

#' Run every gate that can be run before a model is fitted.
#'
#' Call this at the top of an analysis script. It throws on the first failure.
analysis_preflight <- function(df, analytic, arm_col = "PE_or_Not",
                               clustering_unit = NULL, expected_cells = NULL,
                               observed_cells = NULL, manifest = read_manifest(),
                               sap = read_sap()) {
  message("\n=== analysis preflight ===")
  gate_sourced_constants(sap)
  gate_provenance(df, analytic, manifest)
  gate_missingness(df, analytic, arm_col)
  if (!is.null(clustering_unit)) gate_clustering(df, clustering_unit)
  gate_population(df, sap)
  if (!is.null(expected_cells) && !is.null(observed_cells)) {
    gate_analytic_n(observed_cells, expected_cells)
  }
  svi <- sap[["svi_column"]]
  if (!is.null(svi) && !svi %in% analytic) {
    message(sprintf("  [note] SAP names %s as the deprivation covariate; it is not in this model.",
                    svi))
  }
  message("=== preflight passed ===\n")
  invisible(TRUE)
}

#' Stop if a fitted model did not actually converge.
#'
#' Taken from the ENT mystery-caller analysis
#' (`~/Documents/mystery_shopper/final_ENT_results_of_Marcos_code1.Rmd`), where the lesson is
#' recorded as a comment rather than as code: `#GLMM did not fucking converge`, next to the
#' model call it is commented out beside. In a prior study of very nearly this design, the
#' mixed model failed to converge and the only thing that caught it was a person noticing.
#'
#' That is the whole argument for this gate. `summary()` on a non-converged fit prints a
#' coefficient table that looks exactly like a converged one -- estimates, standard errors,
#' p-values, no warning at the point of use. Those standard errors are what
#' `primary_analysis.Rmd` now exponentiates into the Abstract's 95% intervals. A false
#' convergence therefore does not produce an obviously broken result; it produces a publishable
#' one that is wrong, which is the failure mode this repository exists to prevent.
#'
#' Three conditions, each checked separately so the message says which one failed:
#'   * the optimiser reported success (`fit$fit$convergence == 0`);
#'   * the Hessian is positive-definite (`fit$sdr$pdHess`), without which the standard errors
#'     are not trustworthy even though they are printed;
#'   * no random-effect standard deviation has collapsed to the boundary, which is the singular
#'     fit that makes a pair or clinician term meaningless while the model still "converges".
#'
#' @param model A fitted glmmTMB model.
#' @param label Name used in the gate message.
#' @param sd_floor Random-effect SD at or below which the fit is treated as singular.
#' @return Invisibly `TRUE`; otherwise stops.
gate_convergence <- function(model, label = deparse(substitute(model)), sd_floor = 1e-4) {
  conv <- tryCatch(model$fit$convergence, error = function(e) NULL)
  if (is.null(conv))
    gate_fail("convergence", label, ": fit carries no convergence code; cannot verify it converged")
  if (!identical(as.integer(conv), 0L))
    gate_fail("convergence", label, ": optimiser returned convergence code ", conv,
              " (0 required). The printed coefficient table is not usable.")

  pd <- tryCatch(model$sdr$pdHess, error = function(e) NULL)
  if (is.null(pd))
    gate_fail("convergence", label, ": no sdreport; standard errors cannot be verified")
  if (!isTRUE(pd))
    gate_fail("convergence", label, ": Hessian is not positive-definite. Standard errors are ",
              "printed but not trustworthy, and they are what the reported 95% intervals are ",
              "built from.")

  vc <- tryCatch(unlist(lapply(glmmTMB::VarCorr(model)$cond, function(m) sqrt(diag(as.matrix(m))))),
                 error = function(e) NULL)
  if (length(vc)) {
    bad <- vc[vc <= sd_floor]
    if (length(bad))
      gate_fail("convergence", label, ": singular fit -- random-effect SD at the boundary for ",
                paste(names(bad), collapse = ", "), ". That grouping term is estimating nothing, ",
                "so the clustering the design depends on is not in the model.")
  }
  gate_pass("convergence", label, " converged (code 0, positive-definite Hessian, no boundary SD)")
  invisible(TRUE)
}

# ---------------------------------------------------------------------------- registry and freeze
# The statistical analysis plan's sensitivity registry (sensitivity_<k>_* keys in SAP.lock) and
# the freeze check. Added 2026-12-11; encodes approved decisions only.

norm_formula <- function(x) gsub("\\s+", "", paste(deparse(x), collapse = ""))

#' Registered sensitivities: one row per sensitivity_<k> with origin, formulas and subset.
sap_sensitivity_registry <- function(sap = read_sap()) {
  ids <- grep("^sensitivity_[0-9]+$", names(sap), value = TRUE)
  ids <- ids[order(as.integer(sub("sensitivity_", "", ids)))]
  need <- c("origin", "obtainment_formula", "waittime_formula", "subset")
  miss <- unlist(lapply(ids, function(i) {
    k <- paste0(i, "_", need)
    k[!vapply(k, function(x) !is.null(sap[[x]]) && nzchar(trimws(sap[[x]])), logical(1))]
  }))
  stray <- setdiff(sub("_(origin|obtainment_formula|waittime_formula|subset)$", "",
                       grep("^sensitivity_[0-9]+_", names(sap), value = TRUE)), ids)
  if (length(miss) || length(stray))
    gate_fail("sensitivity registry", "Incomplete registry in SAP.lock. Missing: ",
              paste(miss, collapse = ", "), "; spec without a sensitivity: ",
              paste(unique(stray), collapse = ", "))
  data.frame(id = ids,
             origin = vapply(ids, function(i) sap[[paste0(i, "_origin")]], ""),
             obtainment_formula = vapply(ids, function(i) sap[[paste0(i, "_obtainment_formula")]], ""),
             waittime_formula = vapply(ids, function(i) sap[[paste0(i, "_waittime_formula")]], ""),
             subset = vapply(ids, function(i) sap[[paste0(i, "_subset")]], ""),
             row.names = NULL, stringsAsFactors = FALSE)
}

#' A sensitivity about to be fitted must be registered and match its registered spec.
gate_sensitivity_fit <- function(id, f_ob, f_wt, subset, sap = read_sap()) {
  reg <- sap_sensitivity_registry(sap)
  if (!id %in% reg$id) gate_fail("sensitivity registry", id, " is not registered in SAP.lock")
  r <- reg[reg$id == id, ]
  want <- function(v, key) if (identical(trimws(v), "primary")) sap[[key]] else v
  chk <- c(
    obtainment = norm_formula(f_ob) == gsub("\\s+", "", want(r$obtainment_formula, "obtainment_primary_formula")),
    wait_time  = norm_formula(f_wt) == gsub("\\s+", "", want(r$waittime_formula, "waittime_primary_formula")),
    subset     = identical(subset, r$subset))
  if (!all(chk))
    gate_fail("sensitivity registry", id, " differs from its registered spec in: ",
              paste(names(chk)[!chk], collapse = ", "))
  invisible(TRUE)
}

#' Ids whose fitted results exist: a sensitivity counts as executed only if it stored rows with
#' a finite estimate (sensitivities 1-9, one row per primary in `sens_table$sensitivity_id`), or,
#' for sensitivity_10, leave-one-platform-out and bootstrap output with finite estimates for both
#' primaries. A name pushed onto a list proves nothing; stored results do.
sensitivity_fitted_ids <- function(sens_table, platform_sens = NULL) {
  ids <- character(0)
  if (!is.null(sens_table) && nrow(sens_table)) {
    if (!"sensitivity_id" %in% names(sens_table))
      gate_fail("sensitivity registry", "sens_table has no sensitivity_id column")
    # A model that did not converge is not a fitted result: when the table records convergence,
    # every model of the sensitivity must have converged with a finite estimate.
    good <- is.finite(sens_table$Estimate)
    if ("converged" %in% names(sens_table)) good <- good & sens_table$converged %in% TRUE
    ok <- if ("converged" %in% names(sens_table)) tapply(good, sens_table$sensitivity_id, all)
          else tapply(good, sens_table$sensitivity_id, any)
    ids <- names(ok)[ok]
  }
  plat_ok <- function(x) !is.null(x) && is.finite(x$estimate) && NROW(x$leave_one_out) > 0 &&
    any(is.finite(x$leave_one_out$estimate)) && isTRUE(x$boot_ok > 0)
  if (!is.null(platform_sens) && plat_ok(platform_sens$obtainment) && plat_ok(platform_sens$wait_time))
    ids <- c(ids, "sensitivity_10")
  ids
}

#' After fitting: the sensitivities that stored fitted results must equal the registry exactly.
#' Refuses a registered sensitivity with no fitted result (omitted, skipped, or attempted but
#' failed), an unregistered one, and one fitted more than once (more than one row per primary).
gate_sensitivity_registry <- function(sens_table, platform_sens = NULL, sap = read_sap()) {
  reg <- sap_sensitivity_registry(sap)$id
  stored <- if (!is.null(sens_table) && nrow(sens_table)) sens_table$sensitivity_id else character(0)
  n <- table(stored)
  dup <- names(n)[n > 2]
  fitted <- sensitivity_fitted_ids(sens_table, platform_sens)
  no_result <- setdiff(unique(stored), fitted)
  miss <- setdiff(reg, fitted)
  extra <- setdiff(c(unique(stored), fitted), reg)
  if (length(dup) || length(miss) || length(extra))
    gate_fail("sensitivity registry",
              "Fitted sensitivities do not match SAP.lock. Missing: ", paste(miss, collapse = ", "),
              if (length(no_result)) paste0(" (stored rows but no fitted result: ",
                                            paste(no_result, collapse = ", "), ")"),
              "; unregistered: ", paste(extra, collapse = ", "),
              "; duplicated: ", paste(dup, collapse = ", "))
  gate_pass("sensitivity registry", sprintf("%d registered sensitivities fitted with stored results",
                                            length(reg)))
}

#' Freeze check: the plan is not certifiable while any primary-methodology key is UNRESOLVED
#' or any amendment lacks the PI's explicit no-outcome-access confirmation. Passing tests do
#' not substitute for either.
sap_freeze_ready <- function(sap = read_sap()) {
  core <- grep(paste0("^(obtainment_primary|waittime_primary|obtainment_secondary|access_unconditional|",
                      "analytic_population|multiplicity|alpha$|sided$|svi|ci_level$|sensitivity_|cell_means_|absolute_difference_)"),
               names(sap), value = TRUE)
  unres <- core[grepl("^\\s*UNRESOLVED", unlist(sap[core]))]
  am <- grep("^amendment_[0-9]+_id$", names(sap), value = TRUE)
  pic <- sub("_id$", "_pi_confirmation", am)
  bad_pic <- pic[!pic %in% names(sap) |
                 !vapply(pic, function(k) isTRUE(grepl("^confirmed by PI", sap[[k]])), logical(1))]
  if (length(unres) || length(bad_pic) || !length(am))
    gate_fail("freeze", "The statistical analysis plan is not ready to freeze.",
              if (length(unres)) paste0("\n  UNRESOLVED: ", paste(unres, collapse = ", ")),
              if (length(bad_pic)) paste0("\n  PI confirmation missing or PENDING: ", paste(bad_pic, collapse = ", ")),
              if (!length(am)) "\n  No amendment records.")
  gate_pass("freeze", sprintf("%d amendment(s) confirmed; no UNRESOLVED key", length(am)))
}

# ---------------------------------------------------------------------------- analysis mode
# Synthetic isolation by explicit mode. Production (the default) reads the outcomes CSV only from
# <root>/pe_obgyn_fielded_call_outcomes.csv in a real checkout (one with .git), never from a
# rehearsal/ or temporary directory, and refuses synthetic rows. Rehearsal mode (set only by
# dry_run_analysis.R --rehearsal) runs only in a copy without .git, under rehearsal/ or the temp
# directory, and requires every row to carry the SYNTHETIC marker. Outputs go to `root`, so each
# mode writes only where it is allowed to read.

SYNTHETIC_MARKER <- "SYNTHETIC - NOT RESEARCH FINDINGS"
OUTCOMES_FILE    <- "pe_obgyn_fielded_call_outcomes.csv"

analysis_mode <- function() {
  m <- Sys.getenv("PE_ANALYSIS_MODE", "production")
  if (!m %in% c("production", "rehearsal"))
    gate_fail("mode", "PE_ANALYSIS_MODE must be production or rehearsal, not '", m, "'")
  m
}

in_rehearsal_area <- function(path) {
  p <- normalizePath(path, mustWork = FALSE)
  tmp <- normalizePath(tempdir(), mustWork = FALSE)
  grepl("/rehearsal(/|$)", p) || startsWith(p, dirname(tmp)) || startsWith(p, "/tmp") ||
    startsWith(p, "/private/tmp") || startsWith(p, "/var/folders") || startsWith(p, "/private/var/folders")
}

#' Gate the outcomes input (and, by implication, the output root) for the current mode.
#' Call with the data already read; `path` must be the file that was read.
gate_analysis_mode <- function(root, path, df = NULL, mode = analysis_mode()) {
  root <- normalizePath(root, mustWork = FALSE)
  expected <- file.path(root, OUTCOMES_FILE)
  if (!file.exists(path)) gate_fail("mode", "Outcomes file absent: ", path)
  if (!identical(normalizePath(path), normalizePath(expected, mustWork = FALSE)))
    gate_fail("mode", "Outcomes must be read from ", expected, ", not ", path)
  has_syn <- !is.null(df) && ("synthetic" %in% names(df) ||
    !is.null(attr(df, "synthetic")) ||
    any(vapply(df, function(x) !is.null(attr(x, "synthetic")) ||
                 (is.character(x) && any(grepl("SYNTHETIC", x, fixed = TRUE), na.rm = TRUE)), logical(1))))
  if (mode == "production") {
    if (in_rehearsal_area(root))
      gate_fail("mode", "Production run from a rehearsal or temporary directory: ", root)
    if (!file.exists(file.path(root, ".git")))
      gate_fail("mode", "Production run outside the project checkout (no .git at ", root, ")")
    if (grepl("synthetic", basename(path), ignore.case = TRUE) || has_syn)
      gate_fail("mode", "The outcomes file carries a synthetic column, attribute, path or the SYNTHETIC marker. ",
                "Synthetic data never enters a production analysis.")
  } else {
    if (file.exists(file.path(root, ".git")))
      gate_fail("mode", "Rehearsal refuses the production checkout (", root, "); it runs in a copy")
    if (!in_rehearsal_area(root))
      gate_fail("mode", "Rehearsal must run under rehearsal/ or the temporary directory, not ", root)
    if (is.null(df) || !"synthetic" %in% names(df) || !all(df$synthetic == SYNTHETIC_MARKER))
      gate_fail("mode", "Rehearsal accepts only rows marked synthetic = '", SYNTHETIC_MARKER, "'")
  }
  gate_pass("mode", sprintf("%s: outcomes from %s", mode, path))
}

# ---------------------------------------------------------------------------- outcome inputs
# Fail-closed checks on the outcomes file, run before any model is fitted. They refuse input; they
# never recode, drop or impute, so no model, estimand or denominator changes. On the fielded frame
# every clinician has exactly one Medicaid and one BCBS call (build_study_database_from_redcap.R)
# and all 400 NPIs pass the checksum, so valid data passes unchanged.

APPROVED_PAYERS <- c("Medicaid", "BCBS")

#' Exclusion codes mysterycall_prepare_calls() keeps in the logistic (eligible) set, read from that
#' function's own default: the same source build_study_database_from_redcap.R uses (it calls
#' mysterycall_prepare_calls() with the default). Not a second copy of the codes.
call_include_codes <- function() eval(formals(mysterycall::mysterycall_prepare_calls)$logistic_include_codes)

gate_outcome_inputs <- function(df) {
  need <- c("NPI", "payer", "obtained")
  miss <- setdiff(need, names(df))
  if (length(miss)) gate_fail("outcome inputs", "Missing column(s): ", paste(miss, collapse = ", "))
  npi <- trimws(as.character(df$NPI))
  key <- paste(npi, df$payer, sep = "|")
  dup <- unique(key[duplicated(key)])
  if (length(dup))
    gate_fail("outcome inputs", length(dup), " duplicated call row(s) (same NPI and payer): ",
              paste(utils::head(dup, 5), collapse = ", "),
              "\n  Each clinician has one call per payer. Fix the merge; do not de-duplicate here.")
  bad_pay <- unique(df$payer[is.na(df$payer) | !df$payer %in% APPROVED_PAYERS])
  if (length(bad_pay))
    gate_fail("outcome inputs", "payer outside the approved set (",
              paste(APPROVED_PAYERS, collapse = ", "), "): ", paste(bad_pay, collapse = ", "),
              "\n  It is refused, not recoded.")
  ok <- mysterynpi::npi_luhn_ok(npi)
  if (!all(ok %in% TRUE))
    gate_fail("outcome inputs", sum(!ok %in% TRUE), " NPI(s) fail the Luhn checksum: ",
              paste(utils::head(npi[!ok %in% TRUE], 5), collapse = ", "))
  # Option (a), PI-approved 2026-12-11: a call excluded under an approved code (outside the
  # include set mysterycall_prepare_calls() uses, read from that function) may carry obtained = NA;
  # an included call may not. An excluded call that carries an outcome is contradictory.
  ob <- suppressWarnings(as.integer(as.character(df$obtained)))
  code <- if ("exclusions" %in% names(df)) suppressWarnings(as.integer(as.character(df$exclusions))) else rep(0L, nrow(df))
  inc <- call_include_codes()
  excluded <- !is.na(code) & !code %in% inc
  bad <- !excluded & (is.na(ob) | !ob %in% 0:1)
  if (any(bad))
    gate_fail("outcome inputs", sum(bad), " included call row(s) with a missing or ",
              "non-binary outcome (obtained). Refused before fitting: a model would drop them silently.")
  contra <- excluded & !is.na(df$obtained) & nzchar(as.character(df$obtained))
  if (any(contra))
    gate_fail("outcome inputs", sum(contra), " excluded call row(s) (code outside ",
              paste(inc, collapse = "/"), ") carry an outcome; an excluded call has none.")
  by <- if (any(excluded)) as.data.frame(table(code = code[excluded],
                                              arm = if ("PE_or_Not" %in% names(df)) df$PE_or_Not[excluded] else "unknown",
                                              payer = df$payer[excluded]), stringsAsFactors = FALSE)
  if (!is.null(by)) by <- by[by$Freq > 0, ]
  message(sprintf("Outcome inputs: %d call rows, %d excluded by approved code (outcome NA allowed), %d included.",
                  nrow(df), sum(excluded), sum(!excluded)))
  if (!is.null(by) && nrow(by)) print(by, row.names = FALSE)
  gate_pass("outcome inputs", sprintf("%d call rows: unique, approved payers, valid NPIs, outcomes present on %d included calls",
                                      nrow(df), sum(!excluded)))
  invisible(list(excluded = sum(excluded), included = sum(!excluded), excluded_by = by))
}

# ---------------------------------------------------------------------------- medicaid guard

# `medicaid_status` is NOT the payer arm. The arm is the one a call was placed under (the
# physician_name dropdown code); `medicaid_status` is what the office answered when asked, an
# outcome measured after the exposure. Substituting one for the other conditions the interaction
# on its own outcome and does not error.
#
# Expects `df$medicaid` (1 = Medicaid arm, 0 = commercial) and `df$record_id`. Renames
# `medicaid_status` to `reported_accepts_medicaid` and fails on a Medicaid-arm record answering
# option 3 ("NA as this was a Blue Cross/Blue Shield call").
#
# Rescued from the never-landed redcap_to_analytic.R. Not called by any pipeline script yet:
# build_study_database_from_redcap.R names the arm `payer`, so wiring it in needs that mapping.
guard_medicaid_status <- function(df) {
  if ("medicaid_status" %in% names(df)) {
    df$reported_accepts_medicaid <- df$medicaid_status
    df$medicaid_status <- NULL
  }
  if (!"medicaid" %in% names(df)) {
    gate_fail("medicaid guard", "No `medicaid` arm column; it must be derived from the ",
              "dropdown code before this guard can run.")
  }
  if ("medicaid_status" %in% names(df)) {
    gate_fail("medicaid guard",
              "`medicaid_status` is still in the frame alongside `medicaid`.\n",
              "  It is an outcome (what the office said), not the assigned arm. It travels as\n",
              "  `reported_accepts_medicaid` so that no model can pick it up by mistake.")
  }

  rs <- suppressWarnings(as.integer(df$reported_accepts_medicaid))
  # Option 3 asserts the call was commercial. Where it lands on a Medicaid-arm call, one
  # of the two is wrong and the record's arm is not trustworthy.
  contradictory <- which(rs == 3L & df$medicaid == 1L)
  # The mirror: a substantive Medicaid answer (1 = accepts, 2 = does not) recorded on a
  # commercial call, where the question was not asked.
  misplaced <- which(rs %in% c(1L, 2L) & df$medicaid == 0L)

  if (length(contradictory)) {
    gate_fail("medicaid guard",
              sprintf("%d record(s) are on the Medicaid arm but answer medicaid_status = 3 ", length(contradictory)),
              "(\"NA as this was a Blue Cross/Blue Shield call\").\n  record_id: ",
              paste(utils::head(df$record_id[contradictory], 15), collapse = ", "),
              "\n\n  The dropdown code and the caller's own answer disagree about which arm this\n",
              "  call was. Resolve in REDCap; do not pick one here.")
  }
  if (length(misplaced)) {
    message(sprintf("  [warn] medicaid guard        %d commercial-arm record(s) carry a substantive ",
                    length(misplaced)),
            "medicaid_status answer;\n                              the question is not asked on that arm. record_id: ",
            paste(utils::head(df$record_id[misplaced], 10), collapse = ", "))
  }

  # Print the 2x2 so that a substitution is visible rather than merely prevented: the arm
  # column is 400/400 by design, the reported column never is.
  tab <- table(arm = ifelse(df$medicaid == 1L, "Medicaid arm", "Commercial arm"),
               reported = ifelse(is.na(rs), "(blank)", as.character(rs)))
  message("  [info] medicaid guard        arm (design) x medicaid_status (outcome):")
  print(tab)
  gate_pass("medicaid guard", "arm derived from the dropdown code; outcome renamed")
  df
}
