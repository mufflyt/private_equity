#!/usr/bin/env Rscript
# Private-data verification receipt.
#
#     Rscript tests/write_verification_receipt.R
#
# The cohort files are not in the public repository, so CI can only run the data-independent
# blocking files. This runs the COMPLETE blocking suite on a machine that holds the cohort and
# writes what it verified to docs/verification/: when, at which commit, against which input
# files (by sha256), and the result for every test file. The receipt holds file names,
# checksums and counts only -- no clinician data -- so it is committed.
# It refuses to write a receipt for a failing suite or an uncommitted working tree.

git <- function(...) trimws(system2("git", c(...), stdout = TRUE))
dirty <- git("status", "--porcelain", "--untracked-files=no")
if (length(dirty)) stop("Commit or stash first: a receipt must name the commit it verified.\n  ",
                        paste(dirty, collapse = "\n  "), call. = FALSE)
out <- suppressWarnings(system2("Rscript", "tests/run_blocking.R", stdout = TRUE, stderr = TRUE))
total <- grep("^=== [0-9]+ passed", out, value = TRUE)
if (!length(total) || !grepl(", 0 failed, ", total) || !grepl("0 configuration gate\\(s\\) failed", total))
  stop("The blocking suite did not pass; no receipt written.\n  ", paste(tail(out, 15), collapse = "\n  "), call. = FALSE)

inputs <- c("pe_obgyn_final_calling_sheet_200_dedup.csv", "SAP.lock", "tests/BLOCKING",
            "pe_obgyn_study_database.csv", "pe_obgyn_study_database_with_churn.csv",
            "pe_obgyn_providers_active.csv", "pe_obgyn_matched_calling_list.csv",
            "data/comparator/comparator_adjudication.csv", "data/covariates/ruca_tract.csv",
            "data/covariates/tract_female_insurance.csv", "data/covariates/county_enrollment.csv",
            "data/covariates/county_obgyn_count.csv", "data/covariates/fielded_coordinates.csv",
            "data/covariates/pe_concentration_15mi.csv", "data/covariates/table1_covariates.csv",
            "config/artifact_inputs.csv", "config/geographic_freeze.csv", "config/dependencies.lock",
            "redcap/redcap_slot_crosswalk_400.csv", "power_censored_results.csv", "power_analysis_new_results.csv",
            "redcap/redcap_call_schedule_800.csv", "inst/frozen/geo_reference_fielded_cohort.csv")
sha <- vapply(inputs, function(f) if (file.exists(f)) digest::digest(file = f, algo = "sha256") else "ABSENT", "")
tracked <- vapply(inputs, function(f) length(git("ls-files", "--", f)) > 0, logical(1))
files <- grep("^\\s+\\[(ok  |FAIL)\\] test-", out, value = TRUE)
# Every package the lockfile names, at the version installed here.
source("R/dependency_lock.R")
lock <- read_lockfile("config/dependencies.lock")$deps
lock <- lock[lock$source != "pypi", ]
here <- vapply(lock$name, function(p) if (requireNamespace(p, quietly = TRUE))
  as.character(utils::packageVersion(p)) else "not installed", "")
stamp <- format(Sys.time(), "%Y-%m-%dT%H%M%SZ", tz = "UTC")
md <- c(
  sprintf("# Private-data verification receipt, %s", stamp), "",
  "The complete blocking suite, run on a machine that holds the cohort files. CI runs only the",
  "data-independent subset; the files marked `data` in `tests/BLOCKING` ran here.", "",
  "| | |", "|---|---|",
  sprintf("| Time (UTC) | %s |", stamp),
  sprintf("| Commit | `%s` (%s) |", git("rev-parse", "HEAD"), git("rev-parse", "--abbrev-ref", "HEAD")),
  "| Working tree | clean (tracked files) |",
  sprintf("| R | %s |", paste(R.version$major, R.version$minor, sep = ".")),
  sprintf("| mysterycall | %s |", as.character(utils::packageVersion("mysterycall"))),
  sprintf("| Result | %s |", gsub("^=== | ===$", "", total)), "",
  "## Environment", "",
  sprintf("R %s on %s. `config/dependencies.lock` records R %s; CI runs that version.",
          paste(R.version$major, R.version$minor, sep = "."), R.version$platform,
          read_lockfile("config/dependencies.lock")$meta$r_version), "",
  "| Package | Lockfile | Installed here |", "|---|---|---|",
  sprintf("| %s | %s | %s |", lock$name, lock$version, here), "",
  "## Input files", "",
  "`private` files are gitignored and exist only on the study team's machines.", "",
  "| File | In repository | sha256 |", "|---|---|---|",
  sprintf("| `%s` | %s | `%s` |", inputs, ifelse(tracked, "yes", "private"), sha), "",
  "## Result by test file", "", "```", sub("^\\s+", "", files), "```", "",
  "## Skipped", "", "```", sub("^\\s+", "", grep("SKIPPED:", out, value = TRUE)), "```")
dir.create(file.path("docs", "verification"), showWarnings = FALSE)
path <- file.path("docs", "verification", sprintf("RECEIPT_%s.md", stamp))
writeLines(md, path)
cat("Wrote", path, "\n", total, "\n")
