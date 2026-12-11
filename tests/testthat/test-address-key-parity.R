# Guards the defect found in cycle 1: build_matched_control_group_psm.R carried its own
# copy of the office-key logic and drifted from the shared helper. The two must agree on
# every address in the study database, or office_id and the de-dup blocking disagree
# about what counts as one office.

test_that("semantic: the PSM script's address key IS R/pe_helpers.R's address_key()", {
  # The drift this file was written against (two hand-synced suite regexes) is now impossible
  # by construction: the matcher calls the shared helper and carries no regex of its own.
  src <- readLines(testthat::test_path("..", "..", "build_matched_control_group_psm.R"))
  code <- src[!grepl("^\\s*#", src)]
  expect_true(any(grepl("address_key <- address_key(pe_matched_all)", code, fixed = TRUE)),
              info = "office_id must be keyed by the shared address_key()")
  expect_false(any(grepl("get_address_key", code, fixed = TRUE)),
               info = "the private copy of the office key must not come back")
  expect_false(any(grepl("SUITES|SUITE|STES|STE", code, fixed = TRUE)),
               info = "no private suite regex: suite stripping lives in mysterycall")
  helpers <- readLines(testthat::test_path("..", "..", "R", "pe_helpers.R"))
  expect_true(any(grepl("mysterycall::mysterycall_street_address_key", helpers, fixed = TRUE)))
})

test_that("adversarial: PSM seeds its office sampling once, not per iteration", {
  src <- readLines(testthat::test_path("..", "..", "build_matched_control_group_psm.R"))
  loop_start <- grep("^for \\(office in pe_unique_offices\\)", src)
  expect_length(loop_start, 1L)
  loop_end <- length(src)
  # Comments are prose about the code, not the code. A comment explaining why the stream is
  # seeded once mentions set.seed by name and must not be read as a re-seed.
  src[grepl("^\\s*#", src)] <- ""
  inside <- src[loop_start:loop_end]
  brace <- cumsum(lengths(regmatches(inside, gregexpr("\\{", inside)))) -
           cumsum(lengths(regmatches(inside, gregexpr("\\}", inside))))
  body_end <- which(brace == 0L)[1]
  expect_false(any(grepl("set.seed", inside[seq_len(body_end)], fixed = TRUE)),
               info = "re-seeding inside the loop makes every office draw the same permutation")
  expect_true(any(grepl("set\\.seed", src[seq_len(loop_start - 1L)])),
              info = "the stream must still be seeded for reproducibility")
})
