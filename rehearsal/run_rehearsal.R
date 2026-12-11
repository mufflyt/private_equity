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
  # TEMP-COPY-ONLY SHIM, logged in every run. mysterycall 1.7.0's mysterycall_marginal_effects()
  # refuses glmmTMB fits ("must be a glm, glmerMod, or mysterycall_poisson_model"), so the real
  # Rmd stops at [cell-means] on any data. To exercise everything downstream, the staged copy
  # computes those cell means with emmeans instead. The production Rmd is not edited.
  rmd <- readLines(file.path(tmp, "primary_analysis.Rmd"), warn = FALSE)
  rmd <- gsub("mysterycall::mysterycall_marginal_effects(", "rehearsal_marginal_effects(", rmd, fixed = TRUE)
  shim <- c("", "```{r rehearsal-shim}",
            "rehearsal_marginal_effects <- function(model, term, data, type = 'response')",
            "  as.data.frame(emmeans::emmeans(model, specs = term, type = type))",
            "```", "")
  at <- grep("^# Status", rmd)[1]
  writeLines(c(rmd[seq_len(at - 1)], shim, rmd[at:length(rmd)]), file.path(tmp, "primary_analysis.Rmd"))
  file.copy(outcomes_csv, file.path(tmp, "pe_obgyn_fielded_call_outcomes.csv"))
  file.copy(file.path(out, "SYNTHETIC_pe_obgyn_study_database.csv"),
            file.path(tmp, "pe_obgyn_study_database.csv"))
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
tmp <- stage(file.path(out, "SYNTHETIC_pe_obgyn_fielded_call_outcomes.csv"))
note("Staged tracked files in ", tmp)
note("SHIM (temp copy only): mysterycall_marginal_effects() replaced by emmeans in [cell-means] ",
     "and [absolute-difference]; mysterycall 1.7.0 refuses glmmTMB fits there.")
r <- render_rmd(tmp, file.path(out, "SYNTHETIC_primary_analysis_render.log"))
note("primary_analysis.Rmd render: ", if (r$ok) "OK" else "FAILED")
if (!r$ok) note(paste(tail(r$log, 25), collapse = "\n"))
tracked <- system2("git", c("-C", shQuote(root), "ls-files"), stdout = TRUE)
made <- setdiff(list.files(tmp, recursive = TRUE), c(tracked, "pe_obgyn_fielded_call_outcomes.csv",
                                                     "pe_obgyn_study_database.csv"))
for (f in c(made, "manuscript/PROVENANCE.csv")) note("output: ", basename(copy_back(tmp, f)))

if (r$ok) {
  res <- readRDS(file.path(tmp, "primary_analysis_results.rds"))
  note("Holm (Table 4 p_holm): ", paste(sprintf("%s raw %.4g holm %.4g", res$table4$Model,
                                                 res$table4$p, res$table4$p_holm), collapse = "; "))
  s <- unique(res$sensitivities$Sensitivity)
  note("sensitivities fitted (", length(s), "): ", paste(s, collapse = " | "))
  note("sensitivity rows with NA estimate: ", sum(is.na(res$sensitivities$Estimate)))
  note("platform sensitivity (sensitivity_10): ",
       if (is.null(res$platform_sensitivity)) "SKIPPED" else "fitted for both primaries")
  skips <- grep("skipped", r$log, value = TRUE)
  if (length(skips)) note("skip messages: ", paste(skips, collapse = " | "))
  passes <- unique(sub("^\\s*\\[pass\\]\\s*(\\S+).*", "\\1", grep("\\[pass\\]", r$log, value = TRUE)))
  note("gates passed: ", paste(passes, collapse = ", "))

  # ---------------------------------------------------------------- manuscript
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
