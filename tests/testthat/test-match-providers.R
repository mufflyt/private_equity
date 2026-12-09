# R/match_providers.R replaces the Python NPI matchers (match_all_providers.py,
# nppes_matcher.py). Each block pins one defect the Python code had, against a synthetic
# NPPES candidate table, so it runs offline.

source(file.path(testthat::test_path("..", ".."), "R", "match_providers.R"))

# Valid-checksum NPIs (npi_luhn_ok TRUE) for synthetic candidates.
NPI_A <- "1003038688"; NPI_B <- "1234567893"; NPI_C <- "1912969700"
NPI_BAD <- "1003038680"

cand <- function(...) {
  d <- data.frame(npi = NPI_A, first = "JUAN", middle = "", last = "DE LA CRUZ", suffix = "",
                  credential = "MD", taxonomy = "207V00000X", state = "FL",
                  stringsAsFactors = FALSE)
  a <- list(...); for (n in names(a)) d[[n]] <- a[[n]]
  d
}
roster <- function(name, state = "FL") { r <- parse_roster_name(name); r$state <- state; r }

test_that("source()-ing the matcher defines functions and has no side effects", {
  e <- new.env()
  sys.source(file.path(testthat::test_path("..", ".."), "R", "match_providers.R"), envir = e)
  expect_true(all(vapply(mget(ls(e), envir = e), is.function, logical(1))))
  expect_setequal(ls(e), c("parse_roster_name", "score_candidates", "decide_match",
                           "resolve_contested", "nppes_query", "nppes_results_to_candidates",
                           "fetch_nppes_candidates", "match_provider"))
})

test_that("particle surnames stay whole", {
  p <- parse_roster_name(c("Juan de la Cruz, MD", "Martin Van Buren, MD", "Ana Del Rio, DO"))
  expect_equal(p$last, c("DE LA CRUZ", "VAN BUREN", "DEL RIO"))
  expect_equal(p$first, c("JUAN", "MARTIN", "ANA"))
  expect_equal(p$degree, c("MD", "MD", "DO"))
})

test_that("a generational suffix is never glued into the surname", {
  p <- parse_roster_name(c("Martin Van Buren Jr., M.D.", "Dr. Ana Leyva Jr MD", "Robert Smith III, MD"))
  expect_equal(p$last, c("VAN BUREN", "LEYVA", "SMITH"))
  expect_equal(p$suffix, c("JR", "JR", "III"))
  expect_false(any(grepl("JR|III", p$last)))
  expect_equal(p$degree, c("MD", "MD", "MD"))
})

test_that("credential text is read by degree token, not substring", {
  p <- parse_roster_name(c("Pat Smith, MEDICAL DIRECTOR", "Pat Smith, PharmD", "Pat Smith, M.D., FACOG",
                           "Pat Smith, D.O.", "Pat Smith, MD, PhD", "Jane Roe"))
  expect_equal(p$degree, c(NA, NA, "MD", "DO", "MD", NA))
  expect_equal(p$first, rep(c("PAT", "JANE"), c(5, 1)))
  expect_equal(p$last, rep(c("SMITH", "ROE"), c(5, 1)))
  expect_equal(p$credential[1], "MEDICAL DIRECTOR")
})

test_that("a 'Do' surname is not eaten as the DO degree", {
  p <- parse_roster_name("Tran Do, MD")
  expect_equal(p$last, "DO"); expect_equal(p$first, "TRAN"); expect_equal(p$degree, "MD")
})

test_that("mid-level roster credentials are excluded before any query", {
  p <- parse_roster_name(c("Cindy Joslyn, CNM", "Ann Lee, NP", "Bo Kim, PA-C", "Sue Ray, WHNP-BC",
                           "Kay Orr, MD", "Jane Roe"))
  expect_equal(p$midlevel, c(TRUE, TRUE, TRUE, TRUE, FALSE, FALSE))
  d <- decide_match(roster("Cindy Joslyn, CNM"), cand(first = "CINDY", last = "JOSLYN"))
  expect_true(is.na(d$npi)); expect_equal(d$match_status, "excluded: mid-level credential")
  called <- FALSE
  m <- match_provider("Cindy Joslyn, CNM", "MA", fetch = function(...) { called <<- TRUE; cand() })
  expect_false(called); expect_true(is.na(m$npi))
})

test_that("a CNM or NP taxonomy is rejected even when NPPES credential says MD", {
  s <- score_candidates(roster("Juan de la Cruz, MD"),
                        rbind(cand(taxonomy = "367A00000X"), cand(taxonomy = "363L00000X"),
                              cand(taxonomy = "207V00000X|367A00000X"), cand(taxonomy = "363A00000X")))
  expect_equal(s$reject_reason, rep("not a physician record", 4))
  expect_false(any(s$eligible))
})

test_that("MEDICAL in the NPPES credential is not an MD", {
  s <- score_candidates(roster("Juan de la Cruz, DO"), cand(credential = "MEDICAL DOCTOR", taxonomy = ""))
  expect_equal(s$reject_reason, "not a physician record")
  s2 <- score_candidates(roster("Juan de la Cruz, DO"), cand(credential = "MEDICAL", taxonomy = "207V00000X"))
  expect_true(s2$eligible)  # no degree named, so no MD/DO conflict is invented
})

test_that("MD vs DO conflicts are refused, MD/DO dual degree is not a conflict", {
  s <- score_candidates(roster("Juan de la Cruz, MD"),
                        rbind(cand(credential = "DO"), cand(credential = "MD, DO"), cand(credential = "M.D.")))
  expect_equal(s$reject_reason, c("MD/DO conflict", NA, NA))
  s2 <- score_candidates(roster("Juan de la Cruz, DO"), cand(credential = "MD"))
  expect_equal(s2$reject_reason, "MD/DO conflict")
})

test_that("Luhn-invalid NPIs are rejected", {
  s <- score_candidates(roster("Juan de la Cruz, MD"),
                        rbind(cand(npi = NPI_BAD), cand(npi = "0123456789"), cand(npi = NPI_A)))
  expect_equal(s$luhn_ok, c(FALSE, FALSE, TRUE))
  expect_equal(s$reject_reason, c("invalid NPI checksum", "invalid NPI checksum", NA))
  d <- decide_match(roster("Juan de la Cruz, MD"), cand(npi = NPI_BAD))
  expect_true(is.na(d$npi))
})

test_that("ties are never awarded to the first result", {
  d <- decide_match(roster("Juan de la Cruz, MD"), rbind(cand(npi = NPI_A), cand(npi = NPI_B)))
  expect_true(is.na(d$npi))
  expect_equal(d$match_status, "ambiguous: tied candidates")
  expect_equal(d$confidence, "ambiguous")
  expect_equal(d$n_rivals, 2L)
  # order of results must not matter
  d2 <- decide_match(roster("Juan de la Cruz, MD"), rbind(cand(npi = NPI_B), cand(npi = NPI_A)))
  expect_true(is.na(d2$npi))
})

test_that("the same NPI repeated is one candidate, not a tie", {
  d <- decide_match(roster("Juan de la Cruz, MD"), rbind(cand(), cand()))
  expect_equal(d$npi, NPI_A); expect_equal(d$match_status, "matched"); expect_equal(d$n_rivals, 0L)
})

test_that("a strictly better candidate wins and lower ones are rivals", {
  d <- decide_match(roster("Juan de la Cruz, MD"),
                    rbind(cand(npi = NPI_A, taxonomy = "207R00000X"), cand(npi = NPI_B)))
  expect_equal(d$npi, NPI_B); expect_equal(d$match_score, 5); expect_equal(d$n_rivals, 1L)
  expect_equal(d$confidence, "high")
})

test_that("a middle name that agrees breaks a tie; one that conflicts vetoes", {
  r <- roster("Juan Carlos de la Cruz, MD")
  expect_equal(r$middle, "CARLOS")
  d <- decide_match(r, rbind(cand(npi = NPI_A, middle = "CARLOS"), cand(npi = NPI_B)))
  expect_equal(d$npi, NPI_A); expect_equal(d$match_score, 6)
  s <- score_candidates(r, cand(middle = "PEDRO"))
  expect_equal(s$reject_reason, "middle name conflicts")
  s2 <- score_candidates(r, cand(middle = "C"))
  expect_equal(s2$middle_verdict, "corroborates")
})

test_that("nicknames corroborate, different given names do not", {
  s <- score_candidates(roster("Bob Smith, MD"),
                        rbind(cand(first = "ROBERT", last = "SMITH"), cand(first = "RICHARD", last = "SMITH"),
                              cand(first = "B", last = "SMITH")))
  expect_equal(s$nickname_verdict, c("corroborates", "conflicts", "corroborates"))
  expect_equal(s$reject_reason, c(NA, "given name does not agree", NA))
})

test_that("suffix conflict (father vs son) vetoes", {
  s <- score_candidates(roster("Robert Smith Jr., MD"),
                        rbind(cand(first = "ROBERT", last = "SMITH", suffix = "SR"),
                              cand(first = "ROBERT", last = "SMITH", suffix = "JR"),
                              cand(first = "ROBERT", last = "SMITH", suffix = "")))
  expect_equal(s$suffix_verdict, c("conflicts", "corroborates", "uninformative"))
  expect_equal(s$reject_reason, c("suffix conflicts", NA, NA))
})

test_that("surname must agree", {
  s <- score_candidates(roster("Juan de la Cruz, MD"), cand(last = "DE LEON"))
  expect_equal(s$reject_reason, "surname does not agree")
})

test_that("an out-of-state candidate is refused, never kept as a name-only match", {
  s <- score_candidates(roster("Juan de la Cruz, MD", "FL"), rbind(cand(state = "GA"), cand(state = "")))
  expect_equal(s$reject_reason, c("not in stated state", "not in stated state"))
  d <- decide_match(roster("Juan de la Cruz, MD", "FL"), cand(state = "GA", taxonomy = "207R00000X"))
  expect_true(is.na(d$npi))
  expect_match(d$match_status, "not in stated state")
})

test_that("name-only score-0 matches are refused", {
  # Even if a caller hands in a candidate that passes every name rule, a zero score is refused.
  r <- roster("Juan de la Cruz, MD", NA)
  s <- score_candidates(r, cand(taxonomy = "207R00000X"))
  expect_equal(s$score, 0)
  expect_false(s$eligible)
  d <- decide_match(r, cand(taxonomy = "207R00000X"))
  expect_true(is.na(d$npi))
})

test_that("score arithmetic: OB-GYN +2, state +3, middle +1", {
  s <- score_candidates(roster("Juan Carlos de la Cruz, MD"),
                        rbind(cand(), cand(taxonomy = "207R00000X"), cand(middle = "CARLOS"),
                              cand(taxonomy = "207RX0202X|207VG0400X")))
  expect_equal(s$score, c(5, 3, 6, 5))
})

test_that("no state, no query: the network layer never searches nationwide", {
  expect_error(nppes_query("JUAN", "DE LA CRUZ", NA), "state is required")
  expect_error(nppes_query("JUAN", "DE LA CRUZ", ""), "state is required")
  expect_error(nppes_query("JUAN", "DE LA CRUZ", "  "), "state is required")
  q <- nppes_query("JUAN", "DE LA CRUZ", " fl ")
  expect_equal(q$state, "FL"); expect_equal(q$enumeration_type, "NPI-1")
  expect_equal(q$last_name, "DE LA CRUZ")
  src <- paste(deparse(fetch_nppes_candidates), collapse = "\n")
  expect_false(grepl("state *= *NULL|\\$state *<- *NULL", src))
  expect_equal(sum(gregexpr("GET\\(", src)[[1]] > 0), 1L)
})

test_that("an empty in-state result is 'no candidates', with exactly one fetch", {
  calls <- 0L
  m <- match_provider("Juan de la Cruz, MD", "FL", fetch = function(f, l, s) {
    calls <<- calls + 1L; expect_equal(s, "FL"); nppes_results_to_candidates(list()) })
  expect_equal(calls, 1L); expect_true(is.na(m$npi)); expect_equal(m$match_status, "no candidates")
})

test_that("NPPES JSON results flatten to the candidate table", {
  res <- list(list(number = NPI_A,
                   basic = list(first_name = "JUAN", middle_name = "C", last_name = "DE LA CRUZ",
                                name_suffix = "JR.", credential = "M.D."),
                   taxonomies = list(list(code = "207V00000X"), list(code = "207VG0400X")),
                   addresses = list(list(address_purpose = "MAILING", state = "GA"),
                                    list(address_purpose = "LOCATION", state = "FL"))))
  c1 <- nppes_results_to_candidates(res)
  expect_equal(c1$npi, NPI_A); expect_equal(c1$state, "FL")
  expect_equal(c1$taxonomy, "207V00000X|207VG0400X"); expect_equal(c1$middle, "C")
  expect_equal(nrow(nppes_results_to_candidates(list())), 0L)
  d <- match_provider("Juan C. de la Cruz Jr., MD", "FL", fetch = function(...) c1)
  expect_equal(d$npi, NPI_A); expect_equal(d$match_score, 6)
})

test_that("contested NPIs go to the strictly dominant claimant only", {
  dec <- data.frame(id = c("a", "b", "c", "d", "e"), npi = c(NPI_A, NPI_A, NPI_B, NPI_B, NPI_C),
                    match_score = c(6, 5, 5, 5, 5), match_status = "matched",
                    confidence = "high", stringsAsFactors = FALSE)
  out <- resolve_contested(dec)
  expect_equal(out$npi, c(NPI_A, NA, NA, NA, NPI_C))
  expect_equal(out$match_status, c("matched", "ambiguous: contested NPI", "ambiguous: contested NPI",
                                   "ambiguous: contested NPI", "matched"))
  expect_identical(resolve_contested(dec[5, ]), dec[5, ])
})

test_that("failed parsing returns no NPI", {
  d <- decide_match(roster(""), cand())
  expect_true(is.na(d$npi)); expect_equal(d$match_status, "failed parsing")
})
