# Every random draw in this repository is reproducible: a file that draws sets a seed, and a
# test block that draws sets its own, so no result depends on the order in which things ran.
# Static check of the tracked sources; it runs nothing.
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
DRAW <- paste0("\\b(sample|sample\\.int|slice_sample|sample_n|rnorm|runif|rbinom|rnbinom|rnegbin|rlnorm|rpois|rexp|",
               "rgamma|rbeta|rchisq|rmultinom|mvrnorm|rmvnorm|powerSim|powerCurve|bootMer|simulateResiduals)\\s*\\(")
# Package functions whose seed defaults to NULL: a call must pass one.
NEEDS_SEED_ARG <- "mysterycall_(bootstrap_predictor_stability|bootstrap_ci|icc|adjusted_power)\\("
SEED <- "set\\.seed\\(|with_seed\\(|local_seed\\(|\\bseed\\s*="
# Comments and quoted strings describe draws; they make none.
code <- function(lines) sub("#.*$", "", gsub("\"[^\"]*\"|'[^']*'", "\"\"", lines))
files <- system2("git", c("-C", shQuote(root), "ls-files", shQuote("*.R"), shQuote("*.Rmd"), shQuote("*.qmd")), stdout = TRUE)
files <- setdiff(files, "tests/testthat/test-seeds.R")
src <- lapply(setNames(file.path(root, files), files), function(f) code(readLines(f, warn = FALSE)))

test_that("the scan sees the repository", {
  expect_gt(length(files), 100L)
  expect_true(any(vapply(src, function(x) any(grepl(DRAW, x)), TRUE)))
})

test_that("every file that draws random numbers sets a seed", {
  draws <- names(src)[vapply(src, function(x) any(grepl(DRAW, x)), TRUE)]
  unseeded <- draws[!vapply(src[draws], function(x) any(grepl(SEED, x)), TRUE)]
  expect_identical(unseeded, character(0), info = paste("draws without a seed:", paste(unseeded, collapse = ", ")))
})

test_that("in every such file the seed comes before the first draw made outside a function", {
  late <- character(0)
  for (f in names(src)) {
    x <- src[[f]]; depth <- cumsum(lengths(regmatches(x, gregexpr("\\{", x))) - lengths(regmatches(x, gregexpr("\\}", x))))
    top <- c(0, head(depth, -1)) == 0                       # the line starts at top level
    d <- which(grepl(DRAW, x) & top); s <- which(grepl(SEED, x))
    if (length(d) && (!length(s) || min(s) > min(d))) late <- c(late, sprintf("%s:%d", f, min(d)))
  }
  expect_identical(late, character(0), info = paste("top-level draw before any seed:", paste(late, collapse = ", ")))
})

test_that("every test block that draws sets its own seed", {
  bad <- character(0)
  for (f in grep("^tests/testthat/test-", names(src), value = TRUE)) {
    x <- src[[f]]; start <- grep("^test_that\\(", x)
    for (i in seq_along(start)) {
      blk <- x[start[i]:(if (i < length(start)) start[i + 1] - 1L else length(x))]
      if (any(grepl(DRAW, blk)) && !any(grepl(SEED, blk))) bad <- c(bad, sprintf("%s:%d", f, start[i]))
    }
  }
  expect_identical(bad, character(0), info = paste("test block draws without its own seed:", paste(bad, collapse = ", ")))
})

test_that("a call to a package function whose seed defaults to NULL passes one", {
  bad <- character(0)
  for (f in names(src)) {
    x <- src[[f]]
    for (i in grep(NEEDS_SEED_ARG, x)) {
      call <- paste(x[i:min(length(x), i + 12L)], collapse = " ")      # the call's argument list
      if (!grepl("\\bseed\\s*=", call)) bad <- c(bad, sprintf("%s:%d", f, i))
    }
  }
  expect_identical(bad, character(0), info = paste("no seed argument:", paste(bad, collapse = ", ")))
})

test_that("the resampling steps of the frozen analysis carry a fixed default seed", {
  h <- src[["R/pe_review_helpers.R"]]
  for (fn in c("platform_sensitivity", "access_contrast")) {
    sig <- paste(h[grep(paste0("^", fn, " <- function"), h) + 0:2], collapse = " ")
    expect_match(sig, "seed = [0-9]+L", info = fn)
  }
  expect_gte(sum(grepl("set\\.seed\\(seed\\)", h)), 2L)
})

test_that("saboteur: the block rule catches an unseeded draw and passes a seeded one", {
  chk <- function(blk) any(grepl(DRAW, blk)) && !any(grepl(SEED, blk))
  expect_true(chk(c("test_that(1, {", "  y <- rnorm(3)", "})")))
  expect_false(chk(c("test_that(1, {", "  set.seed(1); y <- stats::rnorm(3)", "})")))
  expect_false(chk(code(c("test_that(1, {", "  # rnorm() was used here once", "})"))))
  expect_false(chk(code(c("test_that(1, {", "  expect_false(grepl(\"rnorm(\", src, fixed = TRUE))", "})"))))
})
