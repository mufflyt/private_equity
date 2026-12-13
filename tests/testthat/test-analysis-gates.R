# Tests for the gates themselves.
#
# A gate that cannot fail is decoration. Every test here constructs the defect the gate exists
# to stop and asserts that it throws, then asserts the clean case passes. The defects are the
# real ones from this project, not invented ones.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
p <- function(...) file.path(root, ...)
# Same setup as tests/run_blocking.R, so the file also runs on its own via test_file().
if (!exists("read_sap", mode = "function")) {
  source(p("R", "pe_helpers.R"))
  source(p("R", "analysis_gates.R"))
}
testthat::skip_if_not(file.exists(p("pe_obgyn_final_calling_sheet_200_dedup.csv")),
                      "needs the gitignored cohort CSV pe_obgyn_final_calling_sheet_200_dedup.csv (data test)")

sheet <- utils::read.csv(p("pe_obgyn_final_calling_sheet_200_dedup.csv"), check.names = FALSE)
sheet$CDC_SVI_real <- suppressWarnings(as.numeric(sheet$CDC_SVI_real))
sheet$SIMULATED_CDC_SVI <- suppressWarnings(as.numeric(sheet$SIMULATED_CDC_SVI))
man <- read_manifest(p("analysis_manifest.csv"))
sap <- read_sap(p("SAP.lock"))

# ---------------------------------------------------------------- manifest

test_that("BVA: the manifest declares every column of the fielded sheet", {
  undeclared <- setdiff(names(sheet), man$column)
  expect_length(undeclared, 0L)
})

test_that("BVA: the manifest uses only recognised statuses and families", {
  expect_true(all(man$status %in% c("measured", "derived", "simulated", "identifier", "outcome")))
  expect_true(all(man$family %in% c("percentile", "proportion", "count", "continuous",
                                    "identifier", "categorical")))
  expect_true(all(nzchar(trimws(man$source))),
              info = "a declared column with a blank source declares nothing")
})

test_that("semantic: the manifest agrees with the audit about what is simulated", {
  sim <- man$column[man$status == "simulated"]
  expect_true(all(paste0("SIMULATED_", c("CDC_SVI", "Tract_Pct_Female_Private",
                    "Tract_Pct_Female_Medicaid", "Tract_Pct_Female_Medicare",
                    "Tract_Pct_Female_Uninsured", "County_OBGYN_Count",
                    "County_Medicare_Enrollment", "County_Medicaid_Enrollment")) %in% sim))
  # No column may carry a measurement-sounding name while being simulated.
  expect_true(all(grepl("^SIMULATED_", sim)),
              info = sprintf("simulated column without the prefix: %s",
                             paste(sim[!grepl("^SIMULATED_", sim)], collapse = ", ")))
  expect_false("CDC_SVI_real" %in% sim)
  expect_equal(man$status[man$column == "CDC_SVI_real"], "measured")
})

# ---------------------------------------------------------------- provenance gate

test_that("adversarial: the provenance gate rejects a simulated covariate", {
  expect_error(gate_provenance(sheet, "SIMULATED_CDC_SVI", man), "Simulated variable")
})

test_that("adversarial: the provenance gate rejects an undeclared column", {
  set.seed(20261213)
  d <- sheet; d$invented_score <- runif(nrow(d))
  expect_error(gate_provenance(d, "invented_score", man), "absent from analysis_manifest")
})

test_that("the provenance gate accepts the reconstructed covariate", {
  expect_true(gate_provenance(sheet, "CDC_SVI_real", man))
})

test_that("adversarial: the percentile family check rejects the simulated column's shape", {
  # Reproduces the generator: Normal, clamped to [0.01, 0.99].
  set.seed(1)
  v <- pmax(0.01, pmin(0.99, rnorm(400, 0.434, 0.193)))
  expect_error(gate_family(v, "fake_svi", "percentile"))
  # A genuine percentile rank must pass.
  expect_true(gate_family(runif(400), "real_svi", "percentile"))
})

test_that("BVA: the family check catches out-of-range and non-integer values", {
  expect_error(gate_family(c(0.5, 1.5), "x", "percentile"), "outside")
  expect_error(gate_family(c(1, 2, -3), "x", "count"), "negative")
  expect_error(gate_family(c(1, 2.5), "x", "count"), "non-integer")
  expect_error(gate_family(1, "x", "not_a_family"), "unknown family")
})

# ---------------------------------------------------------------- missingness gate

test_that("adversarial: the missingness gate reproduces and rejects the original SVI pattern", {
  # The shipped defect: SVI present for 200/200 PE and 106/200 control. It is CONSTRUCTED here
  # rather than read from the sheet. It used to be read from pe_obgyn_final_calling_sheet_200.csv,
  # which is not the fielded roster -- so this test was asserting a property of a cohort nobody
  # is calling, and it would have gone green for the wrong reason the moment that file changed.
  # The defect is historical; the gate that catches it must not be.
  set.seed(20261213)
  d <- data.frame(PE_or_Not = rep(c("Non-PE", "PE"), each = 200),
                  shipped_svi = c(c(runif(106), rep(NA_real_, 94)), runif(200)))
  expect_error(gate_missingness(d, "shipped_svi"), "depends on PE_or_Not")
  # The message must carry the per-arm counts, not only a p-value, so the reader can see the
  # pattern rather than take the test's word for it.
  msg <- tryCatch(gate_missingness(d, "shipped_svi"), error = conditionMessage)
  expect_match(msg, "94 / 0")
  expect_match(msg, "complete-case")
})

test_that("the fielded cohort no longer carries that pattern", {
  # What the fix actually bought. SIMULATED_CDC_SVI is complete on the fielded sheet, and the
  # reconstructed column's gaps are 0 control / 2 PE, which is not exposure-dependent.
  # CONTRACT CHANGED 2026-12-12: 5 gaps became 2 when the tract linkage was rebuilt.
  expect_false(any(is.na(sheet$SIMULATED_CDC_SVI)))
  out <- gate_missingness(sheet, "CDC_SVI_real")
  expect_false(any(out$dependent))
  expect_equal(sum(is.na(sheet$CDC_SVI_real)), 2L)
})

test_that("the missingness gate accepts the reconstructed covariate", {
  out <- gate_missingness(sheet, "CDC_SVI_real")
  expect_s3_class(out, "tbl_df")
  expect_false(any(out$dependent))
})

test_that("semantic: the missingness gate ignores a covariate that is wholly present or absent", {
  d <- sheet; d$all_there <- 1; d$none_there <- NA_real_
  out <- gate_missingness(d, c("all_there", "none_there"))
  expect_false(any(out$dependent))
})

# ---------------------------------------------------------------- join gate

test_that("adversarial: the join gate catches the float-suffix and zero-truncation defects", {
  expect_error(key_join_index(c("1003038688", "1144280553"),
                              c("1003038688.0", "1144280553.0"), label = "npi"))
  expect_error(key_join_index(c("01604", "06880"), c("1604", "6880"), label = "zip"))
})

test_that("the join gate passes when the key function repairs the type", {
  idx <- key_join_index(c("1003038688", "1144280553"),
                        c("1003038688.0", "1144280553.0"), label = "npi", key_fun = npi_key)
  expect_equal(idx, c(1L, 2L))
})

test_that("BVA: the join gate honours a partial-match tolerance exactly at the boundary", {
  expect_true(is.integer(key_join_index(c("a", "b"), "a", min_match = 0.5, label = "half")))
  expect_error(key_join_index(c("a", "b"), "a", min_match = 0.51, label = "half"))
})

test_that("semantic: the join coverage check is the canonical one, not a local reimplementation", {
  src <- readLines(p("R", "analysis_gates.R"), warn = FALSE)
  expect_true(any(grepl("mysterycall_safe_left_join", src, fixed = TRUE)),
              info = "coverage must be checked by mysterycall, not by local arithmetic")
  expect_false(any(grepl("^assert_join <- function", src)),
               info = "the local join gate was replaced by the canonical one and must not return")
})

test_that("semantic: the missingness gate does not delegate to a function that does not exist", {
  # CONTRACT CHANGED, deliberately. This test used to assert the opposite: that the gate
  # delegates to mysterycall::mysterycall_gate_missingness(), "promoted into the package".
  # That export has never existed. Every call raised "not an exported object", the gate
  # caught it and re-threw it as a gate failure, and this file then asserted properties of
  # that error text. Gate 2 never tested missingness at all.
  #
  # The gate is local again. Both halves below are live: if the function is genuinely added
  # to mysterycall, the second expectation fails and asks for the delegation to come back.
  src <- readLines(p("R", "analysis_gates.R"), warn = FALSE)
  # Code only. The comment above the gate names the phantom function on purpose, to record
  # what went wrong, and must not itself trip this check.
  code <- src[!grepl("^\\s*#", src)]
  expect_false(any(grepl("mysterycall_gate_missingness", code, fixed = TRUE)),
               info = "calling a non-existent export makes the gate throw instead of check")
  expect_false("mysterycall_gate_missingness" %in% getNamespaceExports("mysterycall"),
               info = "this now exists upstream: promote gate_missingness and restore delegation")
})

test_that("the missingness gate reports counts, n and a p-value per covariate", {
  # Phone_Database_Matches is complete in both arms; CDC_SVI_real is missing 3 and 3.
  out <- gate_missingness(sheet, c("CDC_SVI_real", "Phone_Database_Matches"))
  expect_setequal(names(out),
                  c("variable", "arms", "missing", "n", "p_value", "dependent"))
  expect_equal(nrow(out), 2L)
  expect_type(out$dependent, "logical")
  expect_false(any(out$dependent))
})

test_that("the covariate block is complete on the fielded cohort", {
  # CONTRACT CHANGED. This asserted the 94-control / 0-PE block across eleven columns. That
  # block is real, but it is in pe_obgyn_final_calling_sheet_200.csv -- the roster that is NOT
  # fielded. On the cohort actually being called these columns are complete, so asserting the
  # defect here would fail for the right reason and mislead for the wrong one.
  block <- c("SIMULATED_CDC_SVI", "Medicaid_Fee_Index", "PE_Concentration_15mi",
             "HQ_Distance_Miles")
  # CONTRACT CHANGED 2026-12-12. PE_Concentration_15mi was complete because it was computed
  # from coordinates that belonged to other clinicians. Recomputed from address-level
  # coordinates it is missing for the 7 clinicians who have none (3 PE, 4 control): accurate
  # missingness rather than a count from a centroid. It must not grow, and the gate below still
  # requires that it not depend on exposure.
  for (v in setdiff(block, "PE_Concentration_15mi")) {
    expect_false(any(is.na(sheet[[v]])),
                 info = sprintf("%s has gone missing on the fielded sheet", v))
  }
  expect_equal(sum(is.na(sheet$PE_Concentration_15mi)), 7L)
  out <- gate_missingness(sheet, block)
  expect_false(any(out$dependent))
})

test_that("BVA: the missingness gate honours alpha at the boundary", {
  d <- sheet
  # 8 of 200 missing in one arm, 1 of 200 in the other: Fisher P is small but not extreme.
  d$edge <- 1
  d$edge[d$PE_or_Not == "Non-PE"][1:8] <- NA
  d$edge[d$PE_or_Not == "PE"][1] <- NA
  p <- suppressWarnings(stats::fisher.test(matrix(c(8L, 1L, 192L, 199L), nrow = 2L))$p.value)
  expect_false(gate_missingness(d, "edge", alpha = p / 2)$dependent)
  expect_error(gate_missingness(d, "edge", alpha = p * 2), "depends on PE_or_Not")
})

test_that("adversarial: no script defines a name an attached canonical package exports", {
  # The defect that produced the simulated covariates: extract_demographic_covariates.R defined
  # four functions under names mysterycall exports, so which definition won depended on source
  # order. See docs/CANONICAL_SOURCES_AUDIT.md (A1, A9).
  canon <- getNamespaceExports("mysterycall")
  files <- list.files(root, pattern = "\\.R$", full.names = TRUE)
  files <- c(files, list.files(file.path(root, "R"), pattern = "\\.R$", full.names = TRUE))
  offenders <- character(0)
  for (f in files) {
    src <- readLines(f, warn = FALSE)
    defs <- trimws(sub("\\s*<-\\s*function.*$", "",
                       grep("^\\s*[A-Za-z._][A-Za-z0-9._]*\\s*<-\\s*function", src, value = TRUE)))
    hit <- intersect(defs, canon)
    if (length(hit)) offenders <- c(offenders, sprintf("%s: %s", basename(f),
                                                       paste(hit, collapse = ", ")))
  }
  expect_length(offenders, 0L)
})

# ---------------------------------------------------------------- SAP lock

test_that("BVA: the frozen plan names a formula, an estimand and a family for each model", {
  for (k in c("waittime_primary", "obtainment_primary", "obtainment_secondary")) {
    for (suffix in c("_formula", "_family", "_estimand")) {
      expect_true(nzchar(trimws(sap[[paste0(k, suffix)]])),
                  info = sprintf("SAP.lock lacks %s%s", k, suffix))
    }
  }
})

test_that("semantic: the frozen wait-time estimand is the interaction, not a joint test", {
  expect_equal(sap[["waittime_primary_estimand"]], "pe:medicaid")
  expect_true(grepl("pe \\* medicaid", sap[["waittime_primary_formula"]]))
  expect_equal(sap[["svi_column"]], "CDC_SVI_real",
               info = "the plan must name the reconstructed covariate, not the simulated one")
})

test_that("adversarial: gate_sap rejects the 2-df joint-test substitution", {
  # Dropping the ownership main effect AND the interaction is the substitution that was
  # actually made and reported as though it were the interaction.
  expect_error(gate_sap(business_days ~ medicaid + svi_z + (1 | pair) + (1 | npi),
                        "waittime_primary", sap = sap), "does not match the frozen")
  # Dropping only the covariate is also a different model and must not slip through.
  expect_error(gate_sap(business_days ~ pe * medicaid + (1 | pair) + (1 | npi),
                        "waittime_primary", sap = sap), "does not match the frozen")
})

test_that("gate_sap accepts the specified model and is insensitive to whitespace", {
  expect_equal(gate_sap(business_days ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi),
                        "waittime_primary", family = "nbinom2", sap = sap), "pe:medicaid")
})

test_that("adversarial: gate_sap rejects the right formula fitted with the wrong family", {
  expect_error(gate_sap(business_days ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi),
                        "waittime_primary", family = "poisson", sap = sap), "family")
})

test_that("adversarial: every assumed magnitude in the plan carries a source", {
  expect_true(gate_sourced_constants(sap))
  stripped <- sap[setdiff(names(sap), "effect_primary_irr_source")]
  expect_error(gate_sourced_constants(stripped), "no recorded source")
})

test_that("adversarial: the frozen plan has not been edited without rehashing", {
  recorded <- sub(".*= *", "", grep("^# *sha256", readLines(p("SAP.lock"), warn = FALSE),
                                    value = TRUE)[1])
  expect_true(nzchar(recorded), info = "SAP.lock carries no hash; run sap_write_hash()")
  expect_equal(sap_hash(p("SAP.lock")), recorded,
               info = "SAP.lock was edited without regenerating its hash")
})

# ---------------------------------------------------------------- structure gates

test_that("adversarial: the clustering gate rejects a unit with blank values", {
  d <- sheet; d$phone_id[3] <- NA
  expect_error(gate_clustering(d, "phone_id"), "blank values")
})

test_that("the clustering gate reports the structure the audit found", {
  # 387 practice lines for 400 fielded clinicians: 376 lines carry one, 9 carry two, 2 carry
  # three. The 385 / max 4 figures this used to assert belong to the unfielded roster.
  expect_true(gate_clustering(sheet, "phone_id", expect_n = 387L, max_size = 3L))
  expect_error(gate_clustering(sheet, "phone_id", expect_n = 400L), "387 clusters")
})

test_that("adversarial: the analytic-N gate catches obtainment censoring", {
  # The powered design assumed all 800 calls yield a wait time; roughly 622 will.
  powered  <- c(ctrl_bcbs = 200, ctrl_medicaid = 200, pe_bcbs = 200, pe_medicaid = 200)
  realised <- c(ctrl_bcbs = 197, ctrl_medicaid = 145, pe_bcbs = 198, pe_medicaid = 82)
  expect_error(gate_analytic_n(realised, powered), "departs from the powered design")
  expect_true(gate_analytic_n(powered, powered))
})

# ---------------------------------------------------------------- wiring

test_that("semantic: the analysis script runs the preflight before it fits anything", {
  src <- readLines(p("dry_run_analysis.R"), warn = FALSE)
  pre <- grep("analysis_preflight\\(", src)
  fit <- grep("glmmTMB\\(", src)
  expect_true(length(pre) > 0L, info = "the analysis does not call the preflight")
  expect_true(length(fit) > 0L)
  expect_true(min(pre) < min(fit),
              info = "the preflight must run before the first model is fitted")
})

test_that("semantic: the analysis reads its covariate and estimand from the frozen plan", {
  src <- paste(readLines(p("dry_run_analysis.R"), warn = FALSE), collapse = "\n")
  expect_true(grepl('SVI_COL <- SAP[["svi_column"]]', src, fixed = TRUE),
              info = "the deprivation covariate must come from SAP.lock, not a literal")
  expect_true(grepl("gate_sap(F_WT", src, fixed = TRUE))
  expect_false(grepl('as.numeric(CDC_SVI)', src, fixed = TRUE),
               info = "the simulated column must not be read by name anywhere in the analysis")
})

# ---------------------------------------------------------------- population gate

test_that("adversarial: the population gate catches a plan that names a restriction nothing applies", {
  # The defect: SAP.lock was amended on 2026-08-24 to name analytic_population, and no script
  # applied it. The plan read as restricted while the fit was unrestricted, and nothing in the
  # output showed the difference. This is the gate_sap failure shape, one level up.
  expect_error(gate_population(sheet, sap), "outside the declared analytic population")
})

test_that("the population gate accepts data that has been restricted", {
  expect_true(gate_population(sap_restrict(sheet, sap), sap))
})

test_that("semantic: the restriction keeps whole pairs and matches the declared count", {
  r <- sap_restrict(sheet, sap)
  expect_equal(length(unique(r[["Matched Pair ID"]])),
               as.integer(sap[["analytic_population_n_pairs"]]))
  expect_true(all(r$Eligible == "TRUE"))
  # A pair is kept only if BOTH members survive; a half-pair would break the (1 | pair) term.
  expect_true(all(table(r[["Matched Pair ID"]]) == 2L))
  expect_setequal(unique(r$PE_or_Not), c("PE", "Non-PE"))
})

test_that("BVA: a stale declared pair count is itself a gate failure", {
  s2 <- sap; s2[["analytic_population_n_pairs"]] <- "999"
  expect_error(gate_population(sap_restrict(sheet, sap), s2), "declares analytic_population_n_pairs")
})

test_that("semantic: both helpers are no-ops when the plan declares no population", {
  s2 <- sap; s2[["analytic_population_column"]] <- ""
  expect_equal(nrow(sap_restrict(sheet, s2)), nrow(sheet))
  expect_true(gate_population(sheet, s2))
})
