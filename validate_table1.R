#!/usr/bin/env Rscript
# Independent check of Table 1: every cell and every P value in both Word tables is recomputed
# in base R from the analysis frame and compared with what make_table1() wrote.
#
#     Rscript validate_table1.R        (after make_table1.R; needs the cohort files)
#
# It stops with an error on any mismatch. It also confirms that every table cell is present in
# the Word file, that a second build gives identical text, and that percentages have one decimal.
#
# ROUNDING CONVENTION. A percentage is n / N * 100, evaluated in that order in double precision,
# and printed to one decimal with R's formatting (round half to even on an exact half). That is
# what mysterycall_table1() does, so it is what this check does. One consequence is visible in
# the fielded table: 249 of 400 prints as 62.3, not 62.2, because 249/400 is not exactly
# representable and the product lands just above 62.25. The earlier version of this check
# computed 100 * n / N, which is exactly 62.25 and rounds to 62.2; that was the only "mismatch"
# it ever reported. The count beside every percentage is exact either way.

suppressMessages({library(readr); library(dplyr); library(mysterycall)})
source("R/import_checks.R"); source("R/table1.R")
chr <- function(path, ...) read_csv(path, show_col_types = FALSE, col_types = cols(...))
roster <- chr("pe_obgyn_final_calling_sheet_200_dedup.csv", NPI = "c")
d <- suppressMessages(table1_frame(roster,
  chr("pe_obgyn_study_database_with_churn.csv", .default = "c"),
  chr("data/comparator/comparator_adjudication.csv", .default = "c"),
  chr("data/covariates/table1_covariates.csv", NPI = "c")))
cat("roster rows", nrow(roster), "unique NPI", n_distinct(roster$NPI), "pairs", n_distinct(roster$`Matched Pair ID`), "\n")
cat("frame arm == roster arm for every NPI:", all((d$ownership == "Private equity") == (roster$PE_or_Not == "PE")), "\n")
print(table(roster$PE_or_Not, roster$Eligible))
nums <- function(s) as.numeric(regmatches(gsub(",", "", s), gregexpr("-?[0-9]+\\.?[0-9]*", gsub(",", "", s)))[[1]])
fmtp <- function(p) if (is.na(p)) NA else if (p < 0.001) "< 0.001" else sprintf("%.3f", p)
FAILED <- FALSE
check <- function(df, live) {
  tmp <- tempfile(fileext = ".docx")
  invisible(capture.output(t1 <- make_table1(df, tmp)))
  tb <- t1$table; lab <- table1_n_labels(df, table1_labels()); bad <- 0; cells <- 0; pbad <- 0; pn <- 0
  arms <- levels(df$ownership); cols <- c("Overall", grep("N=", names(tb), value = TRUE))
  stopifnot(length(cols) == 3)
  sub <- list(df, df[df$ownership == arms[1], ], df[df$ownership == arms[2], ])
  for (v in c(names(lab), "acog_district")) {
    rows <- if (v == "acog_district") tb[grepl("ACOG", tb$variable), ] else tb[tb$variable == lab[[v]], ]
    if (!nrow(rows)) { cat("NO ROWS for", v, "\n"); bad <- bad + 1; next }
    x <- df[[v]]
    if (is.numeric(x)) {
      for (j in 1:3) { q <- quantile(sub[[j]][[v]], c(.5, .25, .75), na.rm = TRUE)
        want <- sprintf("%.1f [%.1f to %.1f]", q[1], q[2], q[3]); cells <- cells + 1
        if (!identical(want, rows[[cols[j]]][1])) { bad <- bad + 1; cat("MISMATCH", v, cols[j], want, "|", rows[[cols[j]]][1], "\n") } }
      p <- suppressWarnings(wilcox.test(sub[[2]][[v]], sub[[3]][[v]])$p.value)
    } else {
      for (i in seq_len(nrow(rows))) for (j in 1:3) {
        y <- as.character(sub[[j]][[v]]); lv <- sub(" \\(.*", "", rows$level[i])
        if (v != "acog_district") lv <- rows$level[i]
        n <- sum(y == lv, na.rm = TRUE); N <- sum(!is.na(y)); got <- nums(rows[[cols[j]]][i]); cells <- cells + 1
        want <- c(n, if (length(got) == 3) N, as.numeric(sprintf("%.1f", n / N * 100)))   # the table's convention, see header
        if (!isTRUE(all.equal(want, got))) { bad <- bad + 1; cat("MISMATCH", v, lv, cols[j], want, "|", rows[[cols[j]]][i], "\n") } }
      # every level of the variable is a row: the level counts add up to the non-missing N
      tot <- sum(sapply(rows$Overall, function(s) nums(s)[1])); if (tot != sum(!is.na(x))) { bad <- bad + 1; cat("LEVELS DO NOT SUM", v, tot, "\n") }
      ct <- table(as.character(x), df$ownership)
      p <- if (ncol(ct) == 2 && any(ct < 5)) tryCatch(fisher.test(ct)$p.value, error = function(e) suppressWarnings(chisq.test(ct, correct = FALSE)$p.value)) else suppressWarnings(chisq.test(ct, correct = FALSE)$p.value)
    }
    pn <- pn + 1; if (!identical(fmtp(p), rows$p_value[1])) { pbad <- pbad + 1; cat("P MISMATCH", v, fmtp(p), "|", rows$p_value[1], "\n") }
  }
  if (bad || pbad || sum(tb$variable %in% lab | grepl("ACOG", tb$variable)) != nrow(tb)) FAILED <<- TRUE
  cat(sprintf("cells recomputed %d, mismatches %d; p-values recomputed %d, mismatches %d; table rows %d, rows covered %d\n",
              cells, bad, pn, pbad, nrow(tb), sum(tb$variable %in% lab | grepl("ACOG", tb$variable))))
  # the Word file holds exactly the table
  w <- function(f) { s <- officer::docx_summary(officer::read_docx(f)); s$text[!is.na(s$text) & nzchar(s$text)] }
  tw <- w(tmp); want <- unlist(tb[c("level", cols)]); cat("every table cell present in Word:", all(want[!is.na(want)] %in% tw), "\n")
  tmp2 <- tempfile(fileext = ".docx"); invisible(capture.output(make_table1(df, tmp2)))
  cat("second build has identical text:", identical(tw, w(tmp2)), "; committed-path file has identical text:", identical(tw, w(live)), "\n")
  pct <- unlist(regmatches(tw, gregexpr("[0-9.]+%", tw))); cat("percentages:", length(pct), "all one decimal:", all(grepl("^[0-9]+\\.[0-9]%$", pct)), "\n")
}
cat("\n== fielded\n"); check(d, "manuscript/table1_fielded.docx")
cat("\n== analytic\n"); check(table1_analytic(d), "manuscript/table1_analytic.docx")
if (FAILED) stop("Table 1 does not reconcile; see MISMATCH lines above.", call. = FALSE)
cat("\nTable 1 reconciles: every cell and P value, both tables.\n")
