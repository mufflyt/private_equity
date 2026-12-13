# Staleness of generated results files is decided by content, never by modification date
# (R/artifact_inputs.R). Needs no cohort data: it works on a throwaway copy of a tiny project,
# and on the tracked results files, their generator and config/artifact_inputs.csv.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
source(file.path(root, "R", "artifact_inputs.R"))

# A tiny project: one generator, one results file, recorded.
project <- function() {
  d <- tempfile("proj"); dir.create(file.path(d, "config"), recursive = TRUE)
  writeLines(c("n_sims <- 200", "irr <- 1.22"), file.path(d, "make.R"))
  writeLines(c("pairs,power", "156,0.68"), file.path(d, "power_results.csv"))
  record_artifact_inputs("power_results.csv", "make.R", root = d)
  d
}
problems <- function(d, ...) artifact_problems(read_artifact_ledger(d), d, ...)

test_that("the tracked results files are the outputs of their recorded inputs", {
  # This is the fresh-clone case: CI checks the repository out and runs this.
  expect_identical(artifact_problems(read_artifact_ledger(root), root,
                                     artifacts = c("power_analysis_new_results.csv",
                                                   "power_censored_results.csv")), character(0))
})

test_that("an unchanged project passes, and so does a fresh copy of it", {
  d <- project(); on.exit(unlink(d, recursive = TRUE))
  expect_identical(problems(d), character(0))
  clone <- tempfile("clone"); dir.create(clone); on.exit(unlink(clone, recursive = TRUE), add = TRUE)
  file.copy(list.files(d, full.names = TRUE), clone, recursive = TRUE)   # new files, new dates
  expect_identical(problems(clone), character(0))
})

test_that("changing only modification dates changes nothing", {
  # What a branch switch does: the input becomes newer than the output. And the reverse.
  d <- project(); on.exit(unlink(d, recursive = TRUE))
  Sys.setFileTime(file.path(d, "power_results.csv"), as.POSIXct("2020-01-01", tz = "UTC"))
  Sys.setFileTime(file.path(d, "make.R"), Sys.time() + 86400)
  expect_identical(problems(d), character(0))
  Sys.setFileTime(file.path(d, "make.R"), as.POSIXct("2019-01-01", tz = "UTC"))
  Sys.setFileTime(file.path(d, "power_results.csv"), Sys.time() + 86400)
  expect_identical(problems(d), character(0))
})

test_that("changing a scientific input invalidates the results file, whatever the dates say", {
  d <- project(); on.exit(unlink(d, recursive = TRUE))
  writeLines(c("n_sims <- 200", "irr <- 1.35"), file.path(d, "make.R"))
  Sys.setFileTime(file.path(d, "make.R"), as.POSIXct("2019-01-01", tz = "UTC"))   # older than the output
  expect_match(problems(d), "power_results.csv is stale: its input make.R has changed")
  record_artifact_inputs("power_results.csv", "make.R", root = d)                  # regenerate and record
  expect_identical(problems(d), character(0))
})

test_that("a results file edited by hand, a missing input and an unregistered file are each reported", {
  d <- project(); on.exit(unlink(d, recursive = TRUE))
  writeLines(c("pairs,power", "156,0.80"), file.path(d, "power_results.csv"))
  expect_match(problems(d), "differs from the output that was recorded")
  d2 <- project(); on.exit(unlink(d2, recursive = TRUE), add = TRUE)
  unlink(file.path(d2, "make.R"))
  expect_match(problems(d2), "stale: its input make.R")
  writeLines("x", file.path(d2, "new_results.csv"))
  expect_true("new_results.csv has no recorded inputs" %in% problems(d2))
  expect_false("new_results.csv has no recorded inputs" %in% problems(d2, known_stale = "new_results.csv"))
})

test_that("the generator records its inputs, and no test decides staleness by date", {
  gen <- readLines(file.path(root, "run_new_power_analysis.R"), warn = FALSE)
  expect_true(any(grepl("^source\\(\"R/artifact_inputs.R\"\\); record_artifact_inputs\\(OUT_FILE", gen)))
  for (f in list.files(file.path(root, "tests", "testthat"), pattern = "[.]R$", full.names = TRUE)) {
    if (basename(f) == "test-artifact-inputs.R") next          # this file names the pattern
    src <- readLines(f, warn = FALSE); src <- src[!grepl("^\\s*#", src)]
    expect_false(any(grepl("file.info(", src, fixed = TRUE)) && any(grepl("$mtime", src, fixed = TRUE)),
                 info = basename(f))
  }
})

# ---------------------------------------------------------------- frozen artifacts

freeze <- utils::read.csv(file.path(root, "config", "geographic_freeze.csv"), colClasses = "character")

test_that("the tracked frozen artifacts match their checksums on this checkout", {
  # The roster and the tracked covariate files. Private files are absent in CI and are checked
  # where they exist (test-svi-provenance.R requires them).
  expect_true(all(c("pe_obgyn_final_calling_sheet_200_dedup.csv", "data/covariates/ruca_tract.csv")
                  %in% freeze$artifact[freeze$tracked == "yes"]))
  expect_identical(frozen_artifact_problems(freeze, root), character(0))
})

test_that("a changed frozen artifact is reported; an absent private one only where it is required", {
  d <- tempfile("frz"); dir.create(d); on.exit(unlink(d, recursive = TRUE))
  writeLines("a,b", file.path(d, "roster.csv")); writeLines("x", file.path(d, "coords.csv"))
  f <- data.frame(artifact = c("roster.csv", "coords.csv"), tracked = c("yes", "private"),
                  sha256 = c(.sha256(file.path(d, "roster.csv")), .sha256(file.path(d, "coords.csv"))),
                  stringsAsFactors = FALSE)
  expect_identical(frozen_artifact_problems(f, d, require_private = TRUE), character(0))
  Sys.setFileTime(file.path(d, "roster.csv"), as.POSIXct("2020-01-01", tz = "UTC"))
  expect_identical(frozen_artifact_problems(f, d), character(0))                    # a date is not a change
  writeLines("a,c", file.path(d, "roster.csv"))
  expect_match(frozen_artifact_problems(f, d), "roster.csv differs from the frozen artifact")
  writeLines("a,b", file.path(d, "roster.csv")); unlink(file.path(d, "coords.csv"))
  expect_identical(frozen_artifact_problems(f, d), character(0))                    # CI: private file absent
  expect_match(frozen_artifact_problems(f, d, require_private = TRUE), "coords.csv is missing")
  unlink(file.path(d, "roster.csv"))
  expect_match(frozen_artifact_problems(f, d), "roster.csv is missing")             # a tracked one never may be
})

test_that("the geocoding scripts refuse to run on frozen geography before they touch the network", {
  for (f in c("build_svi_covariate.R", "build_pe_concentration.R")) {
    src <- readLines(file.path(root, f), warn = FALSE); code <- ifelse(grepl("^\\s*#", src), "", src)
    guard <- grep("stop_if_geography_frozen(", code, fixed = TRUE)
    net <- grep("curl |geocoding.geo.census.gov|arcgis_geocode\\(", code)
    expect_true(length(guard) == 1L && length(net) > 0L && guard < min(net), info = f)
  }
  d <- tempfile("frz"); dir.create(file.path(d, "config"), recursive = TRUE); on.exit(unlink(d, recursive = TRUE))
  expect_true(stop_if_geography_frozen(d))                                           # nothing frozen yet
  writeLines("artifact,sha256,tracked", file.path(d, "config", "geographic_freeze.csv"))
  expect_error(stop_if_geography_frozen(d), "The geographic artifacts are frozen")
})
