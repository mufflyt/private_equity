#!/usr/bin/env Rscript
# SYNTHETIC end-to-end rehearsal of the real analysis, before any outcome exists.
#
#   Rscript dry_run_analysis.R --rehearsal        (or: Rscript rehearsal/run_rehearsal.R)
#
# 1. Writes the deterministic SYNTHETIC outcomes (rehearsal/make_synthetic_outcomes.R).
# 2. Copies the git-tracked project files (never untracked data) into a temp directory, drops
#    the synthetic file in as pe_obgyn_fielded_call_outcomes.csv THERE, and renders the real
#    primary_analysis.Rmd there with PE_REHEARSAL=SYNTHETIC. The production root is never
#    written; only rehearsal/output/ (gitignored) receives copies.
# 3. Renders manuscript/private_equity_manuscript.qmd from those results if quarto exists.
# 4. Runs each validation variant through the same Rmd and records which gate refuses it.
# Every copied-back file is prefixed SYNTHETIC_ and every HTML title says SYNTHETIC.

if (!identical(Sys.getenv("PE_ANALYSIS_MODE"), "rehearsal"))
  stop("run_rehearsal.R runs only with PE_ANALYSIS_MODE=rehearsal (set by dry_run_analysis.R --rehearsal)", call. = FALSE)

root <- normalizePath(".")
stopifnot("run from the project root" = file.exists(file.path(root, "primary_analysis.Rmd")))
source(file.path(root, "rehearsal", "make_synthetic_outcomes.R"))
out <- file.path(root, "rehearsal", "output")
make_synthetic_outcomes(out)
log_lines <- c("SYNTHETIC REHEARSAL LOG - NOT RESEARCH FINDINGS", format(Sys.time()))
note <- function(...) {
  x <- paste0(...)
  cat(x, "\n")
  log_lines <<- c(log_lines, x)
}

stage <- function(outcomes_csv) {
  tmp <- tempfile("pe_rehearsal_")
  files <- system2("git", c("-C", shQuote(root), "ls-files"), stdout = TRUE)
  for (f in files) {
    dir.create(file.path(tmp, dirname(f)), recursive = TRUE, showWarnings = FALSE)
    file.copy(file.path(root, f), file.path(tmp, f))
  }
  # The staged primary_analysis.Rmd is the production file, unmodified (no shim).
  if (!identical(unname(tools::md5sum(file.path(tmp, "primary_analysis.Rmd"))),
                 unname(tools::md5sum(file.path(root, "primary_analysis.Rmd")))))
    stop("staged primary_analysis.Rmd differs from production", call. = FALSE)
  file.copy(outcomes_csv, file.path(tmp, "pe_obgyn_fielded_call_outcomes.csv"))
  file.copy(file.path(out, "SYNTHETIC_pe_obgyn_study_database.csv"),
            file.path(tmp, "pe_obgyn_study_database.csv"))
  tmp
}

# Main path: SYNTHETIC REDCap export -> the real import script -> the production Rmd. Pre-outcome
# real inputs the import and the manuscript need (gitignored: organisation sizes, the matching
# database) are copied into the temp copy only; the raw REDCap export is never read.
stage_import <- function(excluded_codes = integer(0), n_excluded = 0L, tag = "") {
  tmp <- stage(file.path(out, "SYNTHETIC_pe_obgyn_fielded_call_outcomes.csv"))
  unlink(file.path(tmp, "pe_obgyn_fielded_call_outcomes.csv"))
  # pe_obgyn_study_database.csv is NOT staged for the Rmd: its exposure-timing check refuses the
  # real file (column "Acquisition Year", not acquisition_year; 30 PE roster NPIs absent), a
  # production defect reported to the lead. Without it the check skips with a logged message.
  # The file is staged later, for the manuscript's Table 1 only.
  unlink(file.path(tmp, "pe_obgyn_study_database.csv"))
  for (f in c("data/covariates/control_org_classification.csv")) {
    if (!file.exists(file.path(root, f)))
      stop("rehearsal needs ", f, " (gitignored; symlink it from the main checkout)", call. = FALSE)
    file.copy(file.path(root, f), file.path(tmp, f), overwrite = TRUE)
  }
  source(file.path(root, "rehearsal", "make_synthetic_redcap_export.R"), local = TRUE)
  ex <- file.path(tmp, "rehearsal_input", "SYNTHETIC_redcap_export.csv")
  make_synthetic_redcap_export(file.path(tmp, "redcap", "redcap_slot_crosswalk_400.csv"), ex,
                               excluded_codes = excluded_codes, n_excluded = n_excluded)
  ilog <- file.path(out, sprintf("SYNTHETIC_import%s.log", tag))
  st <- system2("Rscript", c("-e", shQuote(sprintf("setwd('%s'); source('build_study_database_from_redcap.R')", tmp))),
                stdout = ilog, stderr = ilog,
                env = c(sprintf("PE_REDCAP_EXPORT=%s", ex), "PE_ANALYSIS_MODE=rehearsal"))
  note("import (build_study_database_from_redcap.R on the SYNTHETIC export): ",
       if (identical(st, 0L)) "OK" else "FAILED")
  if (!identical(st, 0L)) stop(paste(tail(readLines(ilog), 20), collapse = "\n"), call. = FALSE)
  note("output: ", basename(copy_back(tmp, "pe_obgyn_fielded_call_outcomes_import_report.md",
                                      prefix = paste0("SYNTHETIC", tag, "_"))))
  tmp
}

render_rmd <- function(tmp, log_file) {
  status <- system2("Rscript", c("-e", shQuote(sprintf(
    "setwd('%s'); rmarkdown::render('primary_analysis.Rmd', quiet = TRUE)", tmp))),
    stdout = log_file, stderr = log_file, env = c("PE_REHEARSAL=SYNTHETIC", "PE_ANALYSIS_MODE=rehearsal"))
  list(ok = identical(status, 0L), log = readLines(log_file, warn = FALSE))
}

mark_html <- function(path) {
  h <- readLines(path, warn = FALSE)
  h <- sub("<title>", "<title>SYNTHETIC - NOT RESEARCH FINDINGS: ", h, fixed = TRUE)
  h <- sub("<h1 class=\"title toc-ignore\">", "<h1 class=\"title toc-ignore\">SYNTHETIC - NOT RESEARCH FINDINGS: ", h, fixed = TRUE)
  writeLines(h, path)
}

copy_back <- function(tmp, rel, prefix = "SYNTHETIC_") {
  dest <- file.path(out, paste0(prefix, basename(rel)))
  file.copy(file.path(tmp, rel), dest, overwrite = TRUE)
  if (grepl("\\.html$", dest)) mark_html(dest)
  dest
}

# ---------------------------------------------------------------- main rehearsal
tmp <- stage_import()
note("Staged tracked files in ", tmp)
note("primary_analysis.Rmd staged unmodified (md5 matches production; no shim)")
r <- render_rmd(tmp, file.path(out, "SYNTHETIC_primary_analysis_render.log"))
note("primary_analysis.Rmd render: ", if (r$ok) "OK" else "FAILED")
if (!r$ok) note(paste(tail(r$log, 25), collapse = "\n"))
tracked <- system2("git", c("-C", shQuote(root), "ls-files"), stdout = TRUE)
made <- setdiff(list.files(tmp, recursive = TRUE), c(tracked, "pe_obgyn_study_database.csv",
                                                     "data/covariates/control_org_classification.csv",
                                                     "rehearsal_input/SYNTHETIC_redcap_export.csv",
                                                     "pe_obgyn_fielded_call_outcomes_import_report.md"))
for (f in c(made, "manuscript/PROVENANCE.csv")) note("output: ", basename(copy_back(tmp, f)))

if (r$ok) {
  res <- readRDS(file.path(tmp, "primary_analysis_results.rds"))
  note("Holm (Table 4 p_holm): ", paste(sprintf("%s raw %.4g holm %.4g", res$table4$Model,
                                                 res$table4$p, res$table4$p_holm), collapse = "; "))
  # Per-sensitivity evidence: one row per model, from the stored results (not asserted).
  st <- res$sensitivities
  ev <- data.frame(sensitivity_id = st$sensitivity_id, model = st$Outcome, expected_models = 2L,
                   n_calls = st$n_calls, n_pairs = st$n_pairs, n_physicians = st$n_physicians,
                   opt_code = st$opt_code, pdHess = st$pdHess, converged = st$converged,
                   estimate = st$Estimate, stringsAsFactors = FALSE)
  ps <- res$platform_sensitivity
  if (!is.null(ps)) for (nm in names(ps)) {
    x <- ps[[nm]]
    ev[nrow(ev) + 1L, ] <- list("sensitivity_10", sprintf("%s: %d leave-one-platform-out refits (%d finite), bootstrap %d/%d finite",
                                nm, nrow(x$leave_one_out), sum(is.finite(x$leave_one_out$estimate)), x$boot_ok, x$B),
                                2L, NA, NA, NA, NA, NA, is.finite(x$estimate), x$estimate)
  }
  ev$artifact <- "SYNTHETIC_primary_analysis_results.rds"
  ev_path <- file.path(out, "SYNTHETIC_sensitivity_evidence.csv")
  utils::write.csv(ev, ev_path, row.names = FALSE)
  note("output: ", basename(ev_path))
  for (i in seq_len(nrow(ev)))
    note(sprintf("  %s | %s | calls %s pairs %s physicians %s | opt %s pdHess %s converged %s | estimate %.4f",
                 ev$sensitivity_id[i], ev$model[i], ev$n_calls[i], ev$n_pairs[i], ev$n_physicians[i],
                 ev$opt_code[i], ev$pdHess[i], ev$converged[i], ev$estimate[i]))
  note("sensitivities with stored fitted results: ", paste(res$sensitivities_fitted, collapse = ", "))
  note("sensitivity rows with NA estimate: ", sum(is.na(res$sensitivities$Estimate)))
  note("platform sensitivity (sensitivity_10): ",
       if (is.null(res$platform_sensitivity)) "SKIPPED" else "fitted for both primaries")
  skips <- grep("skipped", r$log, value = TRUE)
  if (length(skips)) note("skip messages: ", paste(skips, collapse = " | "))
  passes <- unique(sub("^\\s*\\[pass\\]\\s*(\\S+).*", "\\1", grep("\\[pass\\]", r$log, value = TRUE)))
  note("gates passed: ", paste(passes, collapse = ", "))

  # ---------------------------------------------------------------- manuscript
  file.copy(file.path(root, "pe_obgyn_study_database.csv"), file.path(tmp, "pe_obgyn_study_database.csv"),
            overwrite = TRUE)
  note("staged pe_obgyn_study_database.csv for the manuscript (Table 1) after the Rmd render")
  if (nzchar(Sys.which("quarto"))) {
    qlog <- file.path(out, "SYNTHETIC_manuscript_render.log")
    st <- system2("quarto", c("render", shQuote(file.path(tmp, "manuscript", "private_equity_manuscript.qmd")),
                              "--to", "html"), stdout = qlog, stderr = qlog,
                  env = c("PE_REHEARSAL=SYNTHETIC", "PE_ANALYSIS_MODE=rehearsal"))
    note("manuscript render: ", if (identical(st, 0L)) "OK" else "FAILED")
    if (!identical(st, 0L)) note(paste(tail(readLines(qlog, warn = FALSE), 25), collapse = "\n"))
    html <- file.path("manuscript", "private_equity_manuscript.html")
    if (file.exists(file.path(tmp, html))) note("output: ", basename(copy_back(tmp, html)))
  } else {
    note("manuscript render: BLOCKED BY INFRASTRUCTURE (quarto not on PATH)")
  }
}

# ---------------------------------------------------------------- excluded-call variant
# Calls excluded by mysterycall_prepare_calls() (code 2, hold over 5 minutes) keep obtained = NA in
# the import's output by design. Recorded here so the treatment of such rows is visible.
tx <- stage_import(excluded_codes = 2L, n_excluded = 4L, tag = "_variant_excluded_code_2")
rx <- render_rmd(tx, file.path(out, "SYNTHETIC_variant_excluded_code_2_render.log"))
if (rx$ok) note("variant excluded_code_2: rendered to completion") else {
  i <- grep("GATE FAILED|^Error|^! ", rx$log)
  note("variant excluded_code_2: REFUSED: ", paste(head(trimws(rx$log[sort(unique(c(i, i + 1L)))]), 4), collapse = " | "))
}
unlink(tx, recursive = TRUE)

# ---------------------------------------------------------------- validation variants
for (v in c("duplicate_row", "invalid_npi", "unexpected_level", "missing_outcome")) {
  csv <- file.path(out, sprintf("SYNTHETIC_variant_%s.csv", v))
  tv <- stage(csv)
  rv <- render_rmd(tv, file.path(out, sprintf("SYNTHETIC_variant_%s_render.log", v)))
  if (rv$ok) {
    note("variant ", v, ": NOT REFUSED (rendered to completion)")
  } else {
    i <- grep("GATE FAILED|^Error|^! ", rv$log)
    gl <- c(rv$log[sort(unique(c(i, i + 1L)))], grep("Quitting from", rv$log, value = TRUE))
    note("variant ", v, ": REFUSED: ", paste(head(trimws(gl[nzchar(trimws(gl))]), 4), collapse = " | "))
  }
  unlink(tv, recursive = TRUE)
}

unlink(tmp, recursive = TRUE)
writeLines(log_lines, file.path(out, "SYNTHETIC_rehearsal_log.txt"))
