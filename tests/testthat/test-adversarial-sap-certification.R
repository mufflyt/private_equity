# Pre-outcome certification of the statistical analysis plan: structured SAP.lock keys, the
# sensitivity registry, the freeze check, production/rehearsal isolation, and tamper detection.
# Fixtures are temporary copies; the real SAP.lock is never modified. Synthetic data only.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
source(file.path(root, "R", "analysis_gates.R"))
LOCK <- file.path(root, "SAP.lock")
SAP <- read_sap(LOCK)
rd <- function(f) paste(readLines(file.path(root, f), warn = FALSE), collapse = "\n")

# A tampered copy of SAP.lock. rehash = TRUE re-hashes the copy, so the hash gate passes and the
# test isolates the content gate.
tampered <- function(edit, rehash = TRUE) {
  f <- tempfile(fileext = ".lock")
  ln <- edit(readLines(LOCK, warn = FALSE))
  writeLines(ln, f)
  if (rehash) sap_write_hash(f)
  f
}
sub_line <- function(pattern, replacement) function(ln) sub(pattern, replacement, ln)

test_that("version bumped, original kept, hash verifies", {
  expect_identical(trimws(SAP[["version"]]), "2026-12-11")
  expect_identical(trimws(SAP[["version_original"]]), "2026-08-10")
  rec <- sub(".*= *", "", grep("^# *sha256", readLines(LOCK), value = TRUE))
  expect_identical(sap_hash(LOCK), rec)
})

test_that("approved decisions are machine-readable keys", {
  expect_identical(trimws(SAP[["access_unconditional_horizon_unit"]]), "business days")
  expect_match(SAP[["svi_missing_rule"]], "^median fill")
  expect_identical(trimws(SAP[["ci_level"]]), "0.95")
  expect_match(SAP[["cell_means_type"]], "^conditional estimated marginal means: random effects at zero, svi_z at its sample mean")
  expect_match(SAP[["cell_means_function"]], "pe_cell_means", fixed = TRUE)
  expect_match(SAP[["absolute_difference_function"]], "pe_absolute_difference", fixed = TRUE)
})

test_that("the registry holds 10 sensitivities: 7 prespecified, 3 by amendment", {
  reg <- sap_sensitivity_registry(SAP)
  expect_identical(reg$id, paste0("sensitivity_", 1:10))
  expect_equal(sum(grepl("^prespecified", reg$origin)), 7)
  expect_equal(sum(grepl("^amendment", reg$origin)), 3)
  expect_true(all(grepl("^amendment", reg$origin[8:10])))
  expect_false(anyDuplicated(reg$subset[reg$subset != "analytic_population"]) > 0)
})

test_that("every amendment record is complete and PI-confirmed", {
  ids <- grep("^amendment_[0-9]+_id$", names(SAP), value = TRUE)
  expect_equal(length(ids), 14)
  for (i in sub("_id$", "", ids)) for (k in c("date", "section", "decision", "rationale",
      "outcome_data_absent_evidence", "affected_functions", "pi_confirmation")) {
    v <- SAP[[paste0(i, "_", k)]]
    expect_true(!is.null(v) && nzchar(trimws(v)), info = paste(i, k))
  }
  pic <- unlist(SAP[grep("_pi_confirmation$", names(SAP))])
  expect_true(all(startsWith(pic, "confirmed by PI 2026-12-11: no study-team member had seen any fielded call outcome")))
})

test_that("primary_analysis.Rmd fits exactly the registered sensitivities through the gates", {
  rmd <- rd("primary_analysis.Rmd")
  fitted <- unique(regmatches(rmd, gregexpr('"sensitivity_[0-9]+"', rmd))[[1]])
  expect_setequal(gsub('"', "", fitted), paste0("sensitivity_", 1:10))
  expect_match(rmd, "gate_sensitivity_fit(id, f_ob, f_wt, subset, sap = SAP)", fixed = TRUE)
  expect_match(rmd, "gate_sensitivity_registry(sens_attempted, sap = SAP)", fixed = TRUE)
  expect_false(grepl("f_ob = obtained ~", rmd, fixed = TRUE))  # no formula typed at a call site
})

# ---------------------------------------------------------------- registry gate behaviour
test_that("gate_sensitivity_fit accepts each registered spec and refuses a changed one", {
  F_OB <- obtained ~ pe + svi_z + (1 | pair)
  F_WT <- business_days ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi)
  expect_true(gate_sensitivity_fit("sensitivity_1", F_OB, F_WT, "exclude_same_phone_pairs", SAP))
  expect_true(gate_sensitivity_fit("sensitivity_4", obtained ~ pe + (1 | pair),
                                   business_days ~ pe * medicaid + (1 | pair) + (1 | npi),
                                   "analytic_population", SAP))
  expect_error(gate_sensitivity_fit("sensitivity_4", F_OB, F_WT, "analytic_population", SAP),
               "differs from its registered spec in: obtainment, wait_time")
  expect_error(gate_sensitivity_fit("sensitivity_1", F_OB, F_WT, "all_pairs_unrestricted", SAP),
               "registered spec in: subset")
  expect_error(gate_sensitivity_fit("sensitivity_11", F_OB, F_WT, "x", SAP), "not registered")
})

test_that("gate_sensitivity_registry refuses missing, unregistered and duplicated fits", {
  ids <- paste0("sensitivity_", 1:10)
  expect_true(gate_sensitivity_registry(ids, SAP))
  expect_error(gate_sensitivity_registry(ids[-8], SAP), "Missing: sensitivity_8")
  expect_error(gate_sensitivity_registry(c(ids, "sensitivity_11"), SAP), "unregistered: sensitivity_11")
  expect_error(gate_sensitivity_registry(c(ids, "sensitivity_3"), SAP), "duplicated: sensitivity_3")
  expect_error(gate_sensitivity_registry(character(0), SAP), "Missing")
})

# ---------------------------------------------------------------- tamper tests
test_that("tamper: SAP.lock edited without re-hash is refused at read time", {
  f <- tampered(sub_line("^multiplicity_alpha +=.*", "multiplicity_alpha = 0.10"), rehash = FALSE)
  expect_error(read_sap(f))
})

test_that("tamper: a primary model formula change is caught by gate_sap", {
  f <- tampered(sub_line("^(obtainment_primary_formula +=).*", "\\1 obtained ~ pe + (1 | pair)"))
  expect_error(gate_sap(obtained ~ pe + svi_z + (1 | pair), "obtainment_primary_formula",
                        sap = read_sap(f)))
})

test_that("tamper: a changed multiplicity family or method is refused", {
  source(file.path(root, "R", "pe_review_helpers.R"))
  p <- c(obtainment_primary_estimand = 0.01, waittime_primary_estimand = 0.03)
  f <- tampered(sub_line("^(multiplicity_family_primary +=).*", "\\1 obtainment_primary_estimand"))
  expect_error(holm_primaries(p, read_sap(f)), "multiplicity_family_primary")
  f <- tampered(sub_line("^(multiplicity_method +=).*", "\\1 none"))
  expect_error(holm_primaries(p, read_sap(f)), "approved method is holm")
})

test_that("tamper: dropping, adding, duplicating or re-subsetting a sensitivity is caught", {
  ids <- paste0("sensitivity_", 1:10)
  # drop one: the analysis still fits it, so it becomes unregistered
  f <- tampered(function(ln) ln[!grepl("^sensitivity_9(_| |=)", ln)])
  expect_error(gate_sensitivity_registry(ids, read_sap(f)), "unregistered: sensitivity_9")
  # add one: registered but never fitted
  f <- tampered(function(ln) {
    i <- max(grep("^sensitivity_10_subset", ln))
    append(ln, c("sensitivity_11 = extra", "sensitivity_11_origin = amendment (not approved)",
                 "sensitivity_11_obtainment_formula = primary", "sensitivity_11_waittime_formula = primary",
                 "sensitivity_11_subset = extra"), i)
  })
  expect_error(gate_sensitivity_registry(ids, read_sap(f)), "Missing: sensitivity_11")
  # duplicate one: the parser refuses an ambiguous plan
  f <- tampered(function(ln) append(ln, "sensitivity_3_subset = other", max(grep("^sensitivity_3_subset", ln))))
  expect_error(read_sap(f), "more than once")
  # change a subset: the fit-time gate refuses
  f <- tampered(sub_line("^(sensitivity_1_subset +=).*", "\\1 all_pairs_unrestricted"))
  expect_error(gate_sensitivity_fit("sensitivity_1", obtained ~ pe + svi_z + (1 | pair),
                                    business_days ~ pe * medicaid + svi_z + (1 | pair) + (1 | npi),
                                    "exclude_same_phone_pairs", read_sap(f)), "subset")
  # an incomplete record is refused outright
  f <- tampered(function(ln) ln[!grepl("^sensitivity_5_origin", ln)])
  expect_error(sap_sensitivity_registry(read_sap(f)), "sensitivity_5_origin")
})

# ---------------------------------------------------------------- freeze check
test_that("freeze check passes on the real plan and refuses UNRESOLVED keys (fixture)", {
  expect_true(sap_freeze_ready(SAP))
  fx <- SAP
  fx$ci_level <- "UNRESOLVED: which level"
  expect_error(sap_freeze_ready(fx), "UNRESOLVED: ci_level")
  fx <- SAP
  fx$cell_means_type <- "UNRESOLVED: conditional or marginal"
  expect_error(sap_freeze_ready(fx), "cell_means_type")
})

test_that("freeze check refuses a PENDING or missing PI confirmation (fixture)", {
  fx <- SAP
  fx$amendment_4_pi_confirmation <- "PENDING"
  expect_error(sap_freeze_ready(fx), "amendment_4_pi_confirmation")
  fx$amendment_4_pi_confirmation <- NULL
  expect_error(sap_freeze_ready(fx), "amendment_4_pi_confirmation")
  fx <- fx[!grepl("^amendment_", names(fx))]
  expect_error(sap_freeze_ready(fx), "No amendment records")
  fx <- SAP
  fx$multiplicity_method <- "UNRESOLVED: which correction"
  expect_error(sap_freeze_ready(fx), "multiplicity_method")
})

# ---------------------------------------------------------------- mode isolation
mk_root <- function(where = tempfile("pe_mode_"), git = FALSE, synthetic = TRUE, marker = TRUE) {
  dir.create(where, recursive = TRUE, showWarnings = FALSE)
  if (git) dir.create(file.path(where, ".git"))
  df <- data.frame(NPI = c("1234567893", "1245319599"), obtained = c(1L, 0L))
  if (synthetic) df$synthetic <- if (marker) SYNTHETIC_MARKER else "something else"
  p <- file.path(where, OUTCOMES_FILE)
  utils::write.csv(df, p, row.names = FALSE)
  list(root = where, path = p, df = df)
}

test_that("default mode is production; an unknown mode is refused", {
  old <- Sys.getenv("PE_ANALYSIS_MODE", NA)
  on.exit(if (is.na(old)) Sys.unsetenv("PE_ANALYSIS_MODE") else Sys.setenv(PE_ANALYSIS_MODE = old))
  Sys.unsetenv("PE_ANALYSIS_MODE")
  expect_identical(analysis_mode(), "production")
  Sys.setenv(PE_ANALYSIS_MODE = "demo")
  expect_error(analysis_mode(), "production or rehearsal")
})

test_that("production refuses an absent file, a synthetic column, a marker, temp or rehearsal roots", {
  expect_error(gate_analysis_mode(tempfile(), file.path(tempfile(), OUTCOMES_FILE), NULL, "production"),
               "absent")
  r <- mk_root()  # temp, no .git, synthetic
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "production"), "rehearsal or temporary")
  r <- mk_root(file.path(tempfile(), "rehearsal", "x"), git = TRUE)
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "production"), "rehearsal or temporary")
  r <- mk_root(git = FALSE, synthetic = FALSE)
  assign("in_rehearsal_area", function(path) FALSE, envir = environment(gate_analysis_mode))
  on.exit(source(file.path(root, "R", "analysis_gates.R"), local = environment(gate_analysis_mode)), add = TRUE)
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "production"), "no .git")
})

test_that("production refuses a path other than the fixed outcomes path", {
  r <- mk_root(git = TRUE, synthetic = FALSE)
  other <- file.path(r$root, "copy.csv")
  file.copy(r$path, other)
  expect_error(gate_analysis_mode(r$root, other, r$df, "production"), "must be read from")
})

test_that("production data rule: synthetic column refused regardless of location", {
  # Exercise the synthetic check in isolation from the location checks.
  in_rehearsal_area_real <- in_rehearsal_area
  r <- mk_root(git = TRUE, synthetic = TRUE)
  env <- environment(gate_analysis_mode)
  assign("in_rehearsal_area", function(path) FALSE, envir = env)
  on.exit(assign("in_rehearsal_area", in_rehearsal_area_real, envir = env), add = TRUE)
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "production"), "synthetic column, attribute, path or the SYNTHETIC marker")
  df2 <- data.frame(NPI = "1", note = SYNTHETIC_MARKER)
  expect_error(gate_analysis_mode(r$root, r$path, df2, "production"), "SYNTHETIC marker")
  clean <- data.frame(NPI = "1", obtained = 1L)
  expect_true(gate_analysis_mode(r$root, r$path, clean, "production"))
})

test_that("rehearsal refuses the production checkout, non-synthetic rows, and non-rehearsal roots", {
  r <- mk_root(git = TRUE)
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "rehearsal"), "refuses the production checkout")
  expect_error(gate_analysis_mode(root, file.path(root, OUTCOMES_FILE), r$df, "rehearsal"))
  r <- mk_root(synthetic = FALSE)
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "rehearsal"), "accepts only rows marked")
  r <- mk_root(marker = FALSE)
  expect_error(gate_analysis_mode(r$root, r$path, r$df, "rehearsal"), "accepts only rows marked")
  r <- mk_root()
  expect_true(gate_analysis_mode(r$root, r$path, r$df, "rehearsal"))
})

test_that("rehearsal mode is set only by dry_run_analysis.R and the runner requires it", {
  dr <- rd("dry_run_analysis.R")
  expect_match(dr, 'Sys.setenv(PE_ANALYSIS_MODE = "rehearsal")', fixed = TRUE)
  rr <- rd("rehearsal/run_rehearsal.R")
  expect_match(rr, 'identical(Sys.getenv("PE_ANALYSIS_MODE"), "rehearsal")', fixed = TRUE)
  for (f in c("primary_analysis.Rmd", "manuscript/private_equity_manuscript.qmd"))
    expect_false(grepl("PE_ANALYSIS_MODE *= *\"rehearsal\"|Sys.setenv\\(PE_ANALYSIS_MODE", rd(f)), info = f)
  expect_match(rd("primary_analysis.Rmd"), "gate_analysis_mode(root, DB_PATH, db)", fixed = TRUE)
  expect_match(rd("manuscript/private_equity_manuscript.qmd"), "gate_analysis_mode(root, OUTCOMES_PATH", fixed = TRUE)
})

test_that("the production analysis and manuscript stop when the outcomes file is absent", {
  tmp <- tempfile("pe_absent_")
  dir.create(file.path(tmp, ".git"), recursive = TRUE)
  expect_error(gate_analysis_mode(tmp, file.path(tmp, OUTCOMES_FILE), NULL, "production"), "absent")
  expect_match(rd("primary_analysis.Rmd"), "if (!file.exists(DB_PATH)) {\n  stop(", fixed = TRUE)
  expect_match(rd("manuscript/private_equity_manuscript.qmd"),
               "if (file.exists(OUTCOMES_PATH)) read_csv(", fixed = TRUE)
})

# ---------------------------------------------------------------- manuscript counts
test_that("manuscript sensitivity counts are derived from SAP.lock; typed counts agree", {
  qmd <- rd("manuscript/private_equity_manuscript.qmd")
  expect_match(qmd, "sens_origin <- sap_sensitivity_registry(SAP)$origin", fixed = TRUE)
  reg <- sap_sensitivity_registry(SAP)
  n <- c(pre = sum(grepl("^prespecified", reg$origin)), amend = sum(grepl("^amendment", reg$origin)))
  words <- c("one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten")
  for (f in c("manuscript/private_equity_manuscript.qmd", "manuscript/private_equity_cover_letter.qmd")) {
    txt <- tolower(gsub("\\s+", " ", rd(f)))
    typed_pre <- regmatches(txt, gregexpr(paste0("\\b(", paste(words, collapse = "|"), "|[0-9]+) pre-specified sensitivity"), txt))[[1]]
    for (t in typed_pre) expect_identical(sub(" .*", "", t), words[n[["pre"]]], info = paste(f, t))
    typed_am <- regmatches(txt, gregexpr(paste0("\\b(", paste(words, collapse = "|"), ") (further sensitivity analyses were )?added by (sap|statistical analysis plan) amendment"), txt))[[1]]
    for (t in typed_am) expect_identical(sub(" .*", "", t), words[n[["amend"]]], info = paste(f, t))
  }
  expect_false(grepl("\\b(Seven|seven) sensitivity analyses were specified", qmd))
})
