# Do the numbers in the Abstract, the Results, the tables and the figures of the journal
# submission agree with one another and with the accepted data?
#
# Ported from the peer review of the PI's urogynecology mystery caller study (that repository:
# tests/test_saboteurs_peer_review.R, verify_cross_document.R), where reviewers found a percentage
# on the wrong denominator, a breakdown that did not sum, one statistic printed with two values,
# and two arms compared on different denominators. Each of those is a check here:
#   S1  every "n of N (x%)" is arithmetically right
#   S2  breakdowns sum to their totals (calls, exclusions, the flow)
#   S3  each key number is RECOMPUTED from the data and must appear, identically, in every
#       section that reports it (Abstract, Results, tables)
#   S4  refusal rates for Medicaid and commercial calls share ONE denominator, computed by
#       mysterycall::mysterycall_two_arm_rate(), and the text prints that denominator for both
root <- normalizePath(file.path(testthat::test_path(), "..", ".."))
p <- function(...) file.path(root, ...)
need <- c("pe_obgyn_fielded_call_outcomes.csv", "primary_analysis_results.rds", "redcap/redcap_raw_export_800.csv")
skip_if_not(all(file.exists(p(need))), "needs the accepted database, the result object and the REDCap export (study machine only)")
suppressMessages({library(dplyr); library(readr)})

ms <- paste(readLines(p("manuscript", "submission", "og_manuscript.md"), warn = FALSE), collapse = "\n")
t1 <- paste(readLines(p("manuscript", "submission", "og_table1.md"), warn = FALSE), collapse = "\n")
cut <- function(a, b) sub(paste0("(?s).*\n", a, "(.*?)\n", b, ".*"), "\\1", ms, perl = TRUE)
SEC <- list(Abstract = cut("## Abstract", "## Introduction"), Results = cut("## Results", "## Discussion"),
            Discussion = cut("## Discussion", "## References"), Tables = paste(cut("## Tables", "## Figure Legends"), t1),
            Legends = sub("(?s).*\n## Figure Legends", "", ms, perl = TRUE))
stopifnot(all(nchar(unlist(SEC)) > 200))

d <- read_csv(p("pe_obgyn_fielded_call_outcomes.csv"), show_col_types = FALSE, guess_max = 5000,
              col_types = cols(NPI = "c", redcap_record_id = "c")) %>%
  group_by(`Matched Pair ID`) %>% mutate(analysed = all(Eligible %in% TRUE)) %>% ungroup()
raw <- read_csv(p("redcap", "redcap_raw_export_800.csv"), show_col_types = FALSE, col_types = cols(.default = "c"))
d$medicaid_status <- raw$medicaid_status[match(d$redcap_record_id, raw$record_id)]
r <- readRDS(p("primary_analysis_results.rds"))
a <- d[d$analysed, ]; a$reached <- !is.na(a$obtained); s <- a[a$reached, ]
of <- function(x, n, digits = 1) sprintf(paste0("%d of %d (%.", digits, "f%%)"), x, n, 100 * x / n)
slash <- function(x, n) sprintf("%d/%d (%.1f)", x, n, 100 * x / n)
cell <- function(pay, own) s[s$payer == pay & s$PE_or_Not == own, ]
# "108 of 148 (73.0%)" may be printed with its unit: "108 of 148 calls (73.0%)"
here_of <- function(x, n, where) for (w in where)
  expect_true(grepl(sprintf("%d of %d( Medicaid)?( calls)? \\(%.1f%%\\)", x, n, 100 * x / n), SEC[[w]]), info = sprintf("'%s' is not in the %s", of(x, n), w))
here <- function(text, where) for (w in where) expect_true(grepl(text, SEC[[w]], fixed = TRUE), info = sprintf("'%s' is not in the %s", text, w))

test_that("S1: every 'n of N (x%)' and 'n/N (x)' in the submission is arithmetically right", {
  all_text <- paste(ms, t1)
  m <- rbind(do.call(rbind, regmatches(all_text, gregexec("([0-9]+) of ([0-9]+)[^()0-9]{0,40}\\(([0-9]+\\.[0-9])%\\)", all_text))[[1]] |> t() |> list()),
             do.call(rbind, regmatches(all_text, gregexec("([0-9]+)/([0-9]+) \\(([0-9]+\\.[0-9])\\)", all_text))[[1]] |> t() |> list()))
  expect_gt(nrow(m), 15L)
  bad <- m[abs(100 * as.numeric(m[, 2]) / as.numeric(m[, 3]) - as.numeric(m[, 4])) > 0.051, 1]
  expect_identical(unname(bad), character(0))
})

test_that("S2: the call counts partition and the flow closes", {
  expect_equal(nrow(d), 800L); expect_equal(nrow(a), 624L)
  expect_equal(sum(!is.na(d$obtained)) + sum(is.na(d$obtained)), 800L)
  here("All 800 planned calls", "Results"); here("653 (82%)", "Results"); here("The other 147 calls", "Results")
  expect_equal(sum(!is.na(d$obtained)), 653L); expect_equal(sum(is.na(d$obtained)), 147L)
  lost <- table(d$exclusions[is.na(d$obtained)])
  expect_equal(unname(c(lost["3"], lost["1"], lost["5"], lost["8"], lost["2"], lost["99"])), c(129L, 5L, 2L, 1L, 1L, 9L))
  expect_equal(nrow(s), 562L); expect_equal(sum(s$obtained), 495L)
  expect_equal(nrow(s) - sum(s$obtained), sum(s$obtained == 0 & s$exclusions == 0) + sum(s$obtained == 0 & s$exclusions == 9))
  for (n in c("562 calls", "288 clinicians", "284 clinicians")) here(n, "Results")
  expect_equal(n_distinct(s$NPI), 288L); expect_equal(n_distinct(s$NPI[s$obtained == 1]), 284L)
})

test_that("S3: obtainment counts agree across the Abstract, the Results and Table 2", {
  for (own in c("PE", "Non-PE")) {
    x <- cell("Medicaid", own); here_of(sum(x$obtained), nrow(x), "Results"); here(slash(sum(x$obtained), nrow(x)), "Tables")
    here(sprintf("%d of %d", sum(x$obtained), nrow(x)), "Abstract")
    y <- cell("BCBS", own); here(sprintf("%d of %d", sum(y$obtained), nrow(y)), c("Abstract", "Results"))
  }
  here("73.0%", "Discussion"); here("80.5%", "Discussion")
})

test_that("S3: the primary estimates agree across the Abstract, the Results and the tables", {
  e <- readRDS(p("primary_analysis_effects.rds")); f2 <- function(x) sprintf("%.2f", x)
  ob <- e[e$term == "pe", ]; wt <- e[e$term == "pe:medicaid" & grepl("wait", e$analysis), ]
  ci <- function(z) sprintf("%s–%s", f2(z$ci_lower), f2(z$ci_upper))
  for (z in list(ob, wt)) { here(f2(z$estimate), c("Abstract", "Results", "Tables")); here(ci(z), c("Abstract", "Results", "Tables"))
    here(sub("^0", "", sprintf("=%.2f", z$p_holm)) |> sub(pattern = "=0", replacement = "=", fixed = TRUE), c("Abstract", "Results", "Tables")) }
  ad <- readRDS(p("primary_analysis_absolute_difference.rds"))$medicaid_by_ownership
  here(sprintf("−%.1f", abs(100 * ad$estimate)), c("Abstract", "Results", "Tables"))
  here(sprintf("−%.1f to %.1f", abs(100 * ad$asymp.LCL), 100 * ad$asymp.UCL), c("Abstract", "Results", "Tables"))
  cm <- readRDS(p("primary_analysis_cell_means.rds"))$wait_time
  for (v in sprintf("%.1f", cm$response)) here(v, c("Abstract", "Results", "Tables"))
  here(as.character(sum(s$obtained)), c("Abstract", "Results"))
})

test_that("S4: Medicaid and commercial refusals are reported on one shared denominator", {
  # The denominator is "the caller reached a live person at the intended office", for both insurance types.
  a$refused <- mysterycall::mysterycall_medicaid_refused(a$medicaid_status, ifelse(a$payer == "Medicaid", "Medicaid", "BCBS"), non_medicaid = "zero") %in% TRUE & a$reached
  # the instrument's refusal code agrees with the outcome coding used in the analysis
  expect_identical(a$refused[a$payer == "Medicaid"], (a$reached & a$obtained %in% 0 & a$exclusions %in% 0)[a$payer == "Medicaid"])
  for (pay in c("Medicaid", "BCBS")) {
    tab <- mysterycall::mysterycall_two_arm_rate(a[a$payer == pay, ], arm_col = "PE_or_Not", event_col = "refused", denominator_col = "reached")
    for (i in seq_len(nrow(tab))) {
      expect_equal(tab$denominator[i], nrow(cell(pay, tab$arm[i])))          # the same calls the obtainment analysis uses
      if (pay == "Medicaid") here_of(tab$events[i], tab$denominator[i], c("Results", "Abstract"))
      else here(sprintf("%d of %d", tab$events[i], tab$denominator[i]), "Results")
    }
  }
  expect_match(SEC$Results, "On the same denominator, commercial callers", fixed = TRUE)
  expect_match(cut("## Methods", "## Results"), "reached a live person at the intended office", fixed = TRUE)
  expect_match(cut("## Methods", "## Results"), "This denominator is the same for Medicaid and commercial calls", fixed = TRUE)
})

test_that("S3: the 15-business-day counts (post hoc) are the data's and appear in the Results and Abstract", {
  for (pay in c("Medicaid", "BCBS")) for (own in c("PE", "Non-PE")) {
    x <- cell(pay, own); k <- sum(x$obtained == 1 & x$business_days_until_appointment <= 15, na.rm = TRUE)
    here_of(k, nrow(x), "Results")
    if (pay == "Medicaid") here(sprintf("%.1f%%", 100 * k / nrow(x)), "Abstract")
  }
  k <- sum(s$obtained == 1 & s$business_days_until_appointment <= 15, na.rm = TRUE)
  expect_true(abs(k / nrow(s) - 1 / 3) < 0.03, info = "the Discussion says about one in three callers who reached a live person")
})

test_that("S5: the figures are drawn from the same counts the text reports", {
  fig <- readLines(p("make_flow_and_map_figures.R"), warn = FALSE)
  expect_true(any(grepl("mysterycall_flow_spec(", fig, fixed = TRUE)), info = "the flow must be arithmetic-checked before it is drawn")
  expect_false(any(grepl("\\b(800|624|562|495|147|148|128|154|132)\\b", grep("^\\s*#|stopifnot", fig, value = TRUE, invert = TRUE))),
               info = "a count is typed into the figure script instead of computed")
  for (g in c("fig_flow.png", "fig_call_outcomes_and_access.png")) expect_true(file.exists(p("figures", g)), info = g)
  here("624 calls placed (156 per group)", "Legends")
  expect_equal(as.integer(table(a$payer, a$PE_or_Not)), rep(156L, 4))
})
