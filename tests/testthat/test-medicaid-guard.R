# guard_medicaid_status(): the reported answer must never travel under the arm's name.
# Needs no cohort data.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
if (!exists("guard_medicaid_status", mode = "function")) {
  source(file.path(root, "R", "pe_helpers.R"))
  source(file.path(root, "R", "analysis_gates.R"))
}

rec <- data.frame(record_id = as.character(1:4), medicaid = c(1L, 1L, 0L, 0L),
                  medicaid_status = c("1", "2", "3", "3"))
guard <- function(df) suppressMessages({ utils::capture.output(out <- guard_medicaid_status(df)); out })

test_that("the outcome is renamed so no model can pick it up as the arm", {
  out <- guard(rec)
  expect_false("medicaid_status" %in% names(out))
  expect_equal(out$reported_accepts_medicaid, rec$medicaid_status)
  expect_equal(out$medicaid, rec$medicaid)
})

test_that("a Medicaid-arm record answering 'this was a BCBS call' is refused", {
  bad <- rec; bad$medicaid_status[1] <- "3"
  expect_error(guard(bad), "Medicaid arm but answer medicaid_status = 3")
})

test_that("a frame with no arm column is refused", {
  expect_error(guard(rec[, c("record_id", "medicaid_status")]), "No `medicaid` arm column")
})

test_that("a substantive answer on a commercial call warns but does not block", {
  odd <- rec; odd$medicaid_status[3] <- "1"
  expect_message(utils::capture.output(guard_medicaid_status(odd)), "commercial-arm record")
})
