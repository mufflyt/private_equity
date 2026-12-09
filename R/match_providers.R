# NPI matching for scraped PE roster names, rebuilt on mysterynpi.
#
# Supersedes the matching logic in match_all_providers.py and nppes_matcher.py, which:
#   - gave a tie to whichever NPPES result came back first,
#   - accepted a name-only (score 0) match,
#   - retried nationwide when the in-state search returned nothing,
#   - never compared middle names, nicknames, generational suffixes or the NPI checksum,
#   - read "MEDICAL" in a credential string as an MD degree.
#
# Everything that decides is a pure function over a candidate table, so it is testable
# offline (tests/testthat/test-match-providers.R). The only network call is
# fetch_nppes_candidates(), which queries ONE state and never falls back to nationwide.
# Sourcing this file defines functions and nothing else.

# Parse one free-text roster name ("Juan de la Cruz Jr., M.D., FACOG") into name parts
# plus the credential text. Name parts come from mysterynpi::parse_person (suffix pulled
# first, particles kept in the surname); the credential is the text after the first comma
# that is not part of the name.
parse_roster_name <- function(x) {
  x <- ifelse(is.na(x), "", as.character(x))
  # "First Last, CREDS": parse only the part before the comma, or parse_person reads a
  # credential such as "MEDICAL DIRECTOR" as the given name of a "Last, First" string.
  # A single token before the comma is a genuine "Last, First" and is left whole.
  pre <- sub(",.*$", "", x)
  p <- mysterynpi::parse_person(ifelse(grepl(",", x) & lengths(strsplit(trimws(pre), "\\s+")) >= 2, pre, x))
  # shortcut: credential = everything after the name's first comma, or trailing tokens beyond
  # the parsed name when there is no comma; upgrade if a roster puts credentials mid-string.
  core <- mysterynpi::extract_suffix(sub("^\\s*(dr\\.?|doctor)\\s+", "", x, ignore.case = TRUE))$name
  n_name <- lengths(strsplit(trimws(paste(p$first, p$middle, p$last)), "\\s+"))
  cred <- ifelse(grepl(",", core), sub("^[^,]*,", "", core),
                 vapply(seq_along(core), function(i) {
                   tk <- strsplit(trimws(core[i]), "\\s+")[[1]]
                   if (length(tk) > n_name[i]) paste(tk[-seq_len(n_name[i])], collapse = " ") else ""
                 }, character(1)))
  cred <- trimws(cred)
  data.frame(first = p$first, middle = p$middle, last = p$last, suffix = p$suffix,
             credential = cred, degree = mysterynpi::physician_degree(cred),
             # FALSE = credential names a mid-level and no physician degree
             midlevel = !is.na(cred) & nzchar(cred) &
               (mysterynpi::is_physician_record("", cred) %in% FALSE),
             stringsAsFactors = FALSE)
}

# Score every NPPES candidate for one roster person. `roster` is one row of
# parse_roster_name() plus `state`; `cands` has columns npi, first, middle, last, suffix,
# credential, taxonomy (pipe-joined NUCC codes), state (LOCATION address state).
# Returns `cands` with evidence columns, `eligible`, `reject_reason` and `score`.
score_candidates <- function(roster, cands) {
  n <- nrow(cands)
  if (!n) return(cbind(cands, eligible = logical(0), reject_reason = character(0),
                       score = numeric(0)))
  rep_n <- function(v) rep(ifelse(is.na(v), "", v), n)
  ev <- mysterynpi::npi_match_evidence(rep_n(roster$first), rep_n(roster$last),
                                       cands$first, cands$last,
                                       roster_state = rep_n(roster$state),
                                       candidate_state = cands$state)
  cands$surname_verdict <- ev$surname_verdict
  cands$given_verdict   <- ev$given_verdict
  cands$state_verdict   <- ev$state_verdict
  cands$nickname_verdict <- mysterynpi::nickname_agreement(rep_n(roster$first), cands$first)
  cands$middle_verdict  <- mysterynpi::middle_agreement(mysterynpi::middle_tokens(rep_n(roster$middle)),
                                                        mysterynpi::middle_tokens(cands$middle))
  cands$suffix_verdict  <- mysterynpi::suffix_agreement(rep_n(roster$suffix), cands$suffix)
  cands$luhn_ok         <- mysterynpi::npi_luhn_ok(as.character(cands$npi))
  cands$is_physician    <- mysterynpi::is_physician_record(cands$taxonomy, cands$credential)
  cand_deg <- mysterynpi::physician_degree(cands$credential)
  deg_conflict <- !is.na(roster$degree) & roster$degree != "MD/DO" & !is.na(cand_deg) &
                  cand_deg != "MD/DO" & cand_deg != roster$degree

  # First failing rule wins, so the reason names the decisive defect.
  reason <- ifelse(!(cands$luhn_ok %in% TRUE), "invalid NPI checksum",
            ifelse(!(cands$is_physician %in% TRUE), "not a physician record",
            ifelse(deg_conflict, "MD/DO conflict",
            ifelse(cands$state_verdict != "corroborates", "not in stated state",
            ifelse(cands$surname_verdict != "corroborates", "surname does not agree",
            ifelse(cands$given_verdict != "corroborates" &
                   cands$nickname_verdict != "corroborates", "given name does not agree",
            ifelse(cands$middle_verdict == "conflicts", "middle name conflicts",
            ifelse(cands$suffix_verdict == "conflicts", "suffix conflicts", NA_character_))))))))
  is_obgyn <- grepl("(^|\\|)207V", toupper(ifelse(is.na(cands$taxonomy), "", cands$taxonomy)))
  cands$score <- 2 * is_obgyn + 3 * (cands$state_verdict == "corroborates") +
                 (cands$middle_verdict == "corroborates")
  # A name-only candidate (score 0) is never acceptable, whatever else agrees.
  reason[is.na(reason) & cands$score <= 0] <- "name-only match"
  cands$reject_reason <- reason
  cands$eligible <- is.na(reason)
  cands
}

# Decide one roster person. Never awards a tie: two or more eligible candidates at the top
# score are "ambiguous" and get no NPI. Returns a one-row data.frame.
decide_match <- function(roster, cands) {
  out <- function(npi, status, score = NA_real_, confidence = "unmatched", n_rivals = 0L)
    data.frame(npi = npi, match_status = status, match_score = score,
               confidence = confidence, n_rivals = n_rivals, stringsAsFactors = FALSE)
  if (isTRUE(roster$midlevel)) return(out(NA_character_, "excluded: mid-level credential"))
  if (!nzchar(roster$first) || !nzchar(roster$last)) return(out(NA_character_, "failed parsing"))
  if (!nrow(cands)) return(out(NA_character_, "no candidates"))
  s <- score_candidates(roster, cands)
  el <- s[s$eligible, , drop = FALSE]
  el <- el[!duplicated(el$npi), , drop = FALSE]
  if (!nrow(el)) return(out(NA_character_, paste("no eligible candidate:",
                                                 paste(unique(s$reject_reason), collapse = "; "))))
  top <- el[el$score == max(el$score), , drop = FALSE]
  won <- if (nrow(top) == 1L) top$npi else NA_character_
  rivals <- mysterynpi::count_rivals(
    data.frame(id = "r", vetoed = el$npi),
    data.frame(id = "r", candidate = won))$n_rivals
  if (is.na(won)) return(out(NA_character_, "ambiguous: tied candidates", max(el$score),
                             "ambiguous", as.integer(rivals)))
  ev <- mysterynpi::npi_match_evidence(roster$first, roster$last, top$first, top$last,
                                       roster_state = roster$state, candidate_state = top$state)
  out(won, "matched", top$score,
      mysterynpi::grade_npi_match_confidence(ev, query_tier = 1L), as.integer(rivals))
}

# Two roster people that resolved to the SAME NPI are contested. Keep the claimant that
# strictly dominates on score (mysterynpi::award_contested, strict_dominance); a tie on
# score leaves the NPI unawarded for everyone. `decisions` needs id, npi, match_score.
resolve_contested <- function(decisions) {
  hit <- !is.na(decisions$npi)
  dup <- hit & decisions$npi %in% decisions$npi[hit][duplicated(decisions$npi[hit])]
  if (!any(dup)) return(decisions)
  con <- data.frame(id = decisions$id[dup], candidate = decisions$npi[dup],
                    rank = -decisions$match_score[dup], stringsAsFactors = FALSE)
  keep <- mysterynpi::award_contested(con, policy = "strict_dominance")
  lose <- dup & !(paste(decisions$id, decisions$npi) %in% paste(keep$id, keep$candidate))
  decisions$npi[lose] <- NA_character_
  decisions$match_status[lose] <- "ambiguous: contested NPI"
  decisions$confidence[lose] <- "ambiguous"
  decisions
}

# ---------------------------------------------------------------- thin network layer

# Build the NPPES API query. The state is mandatory and is never dropped: a nationwide
# retry is how the Python matcher attached out-of-state namesakes.
nppes_query <- function(first, last, state) {
  if (is.na(state) || !nzchar(trimws(state))) stop("nppes_query: a state is required; no nationwide search.")
  list(version = "2.1", first_name = first, last_name = last,
       enumeration_type = "NPI-1", state = toupper(trimws(state)), limit = 200)
}

# Flatten NPPES API `results` (parsed with simplifyVector = FALSE) into the candidate table.
nppes_results_to_candidates <- function(results) {
  rows <- lapply(results, function(r) {
    b <- r$basic; g <- function(x) if (is.null(x)) "" else as.character(x)
    loc <- Filter(function(a) identical(a$address_purpose, "LOCATION"), r$addresses)
    data.frame(npi = g(r$number), first = g(b$first_name), middle = g(b$middle_name),
               last = g(b$last_name), suffix = g(b$name_suffix), credential = g(b$credential),
               taxonomy = paste(vapply(r$taxonomies, function(t) g(t$code), ""), collapse = "|"),
               state = if (length(loc)) g(loc[[1]]$state) else "", stringsAsFactors = FALSE)
  })
  if (!length(rows)) return(data.frame(npi = character(0), first = character(0), middle = character(0),
                                       last = character(0), suffix = character(0),
                                       credential = character(0), taxonomy = character(0),
                                       state = character(0)))
  do.call(rbind, rows)
}

fetch_nppes_candidates <- function(first, last, state) {
  r <- httr::GET("https://npiregistry.cms.hhs.gov/api/", query = nppes_query(first, last, state),
                 httr::timeout(15))
  httr::stop_for_status(r)
  nppes_results_to_candidates(
    jsonlite::fromJSON(httr::content(r, "text", encoding = "UTF-8"), simplifyVector = FALSE)$results)
}

# End to end for one roster name; network via fetch_nppes_candidates().
match_provider <- function(name, state, fetch = fetch_nppes_candidates) {
  roster <- parse_roster_name(name); roster$state <- state
  if (isTRUE(roster$midlevel) || !nzchar(roster$first) || !nzchar(roster$last))
    return(decide_match(roster, nppes_results_to_candidates(list())))
  decide_match(roster, fetch(roster$first, roster$last, state))
}
