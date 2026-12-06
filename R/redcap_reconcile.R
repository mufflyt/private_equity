# =============================================================================
# R/redcap_reconcile.R -- the spreadsheet -> REDCap mapping, as pure functions.
#
# WHY THIS FILE EXISTS. The caller's spreadsheet ("Caller Study Research- Final list.xlsx")
# records each encounter in four columns -- Date Called, Outcome, Notes, Insurance Script --
# while REDCap stores the same encounter across contacted1, calldate1, exclusions,
# medicaid_status, appdate and notes. Nothing wrote the translation down, so every attempt to
# upload the sheet has had to re-invent it, and a re-invented mapping is how the primary
# outcome gets silently lost: the sheet keeps the APPOINTMENT DATE in its Notes column, so the
# obvious Notes -> notes mapping leaves appdate empty and destroys wait time for every row.
#
# The mapping below was not designed. It was DERIVED from the 272 encounters that Taylor had
# already keyed into REDCap by hand: for each of those, the sheet's Outcome/Notes and the
# REDCap codes she chose are both known, so the translation is observable rather than guessed.
# Counts in the comments are the observed agreement at derivation time (2026-12-02, REDCap
# export of 278 records). tests/testthat/test-master-reconciliation.R re-derives the mapping
# from the live export and fails if the rules stop reproducing her coding.
#
# These functions are deliberately pure and vectorised: the builder, the post-import verifier
# and the tests must all apply ONE copy of the rules, or the verifier certifies something
# other than what was imported.
# =============================================================================

suppressMessages({library(dplyr); library(stringr)})

# Slots 1-400 are the Medicaid arm, 401-800 the Blue Cross/Blue Shield arm. This is the
# structure build_200_redcap_import.R created and redcap_slot_crosswalk_400.csv records; the
# sheet's "Insurance Script" column agrees with it on all 800 rows, so either can be used and
# disagreement between them is an error worth raising rather than reconciling.
N_CLINICIANS <- 400L
SLOT_MAX     <- 800L

# Excel's day zero on the Mac/Windows 1900 system as R sees it. Serial 46336 is 2026-11-10.
EXCEL_EPOCH <- as.Date("1899-12-30")

arm_of_slot <- function(slot) {
  dplyr::if_else(as.integer(slot) <= N_CLINICIANS, "Medicaid", "Blue Cross/Blue Shield")
}

# The sheet's free-text Outcome, normalised. "refused" and "Refused" are the same outcome;
# one row of 800 carries the lowercase spelling.
normalize_outcome <- function(x) {
  o <- stringr::str_squish(tolower(as.character(x)))
  dplyr::if_else(is.na(o) | o == "", NA_character_, o)
}

# ---------------------------------------------------------------- exclusions
#
# `exclusions` is the one REDCap field the sheet's Outcome column cannot supply. "Excluded"
# (138 rows) is a bucket; the REASON is in the Notes prose, and Taylor coded it by reading
# that prose. The patterns below reproduce her coding on every excluded row she had entered.
#
# ORDER IS LOAD-BEARING. "not accepting new patients" contains neither a specialty nor a
# system name, but "Kaiser only; not accepting new patients" contains both, and she coded
# closed-system ahead of specialty. Patterns are tried top to bottom and the first hit wins.
#
# Note the choice list has NO code 4 -- it runs 0,1,2,3,5,6,7,8,9,10. A mapping that assumes
# contiguity emits 4 and REDCap rejects the whole batch.
EXCLUSION_RULES <- tibble::tribble(
  ~code, ~pattern,                                                              ~why,
  1L,    "kaiser|closed (medical )?system|military|concierge|no insurance",      "Closed medical system",
  2L,    "on hold|hold time|> ?5 ?min|more than (five|5) min",                   "Greater than 5 minutes on hold",
  9L,    "not accepting new|not taking new|no new patient",                      "Not accepting new patients",
  8L,    "voicemail|voice mail|answering machine",                               "Went to voicemail",
  5L,    "no answer|did not answer|busy signal|busy|never answered|no response", "Phone not answered or busy on repeat calls",
  10L,   "midlevel|mid-level|nurse practitioner|see (an? )?np|see (a )?pa first", "Must see midlevel first",
  7L,    "referral (is )?required|need(s)? (a )?referral|referral only",          "Referral required before scheduling",
  6L,    "personal (cell|phone)|cell phone|physician.s personal",                "Physician's personal phone",
  # Everything below is one failure: the number reached an office that is not the expected
  # general-OBGYN practice. Taylor coded all of these 3, including the subspecialty names
  # (hospitalist/REI/MFM/MIGS/urogyn are OBGYN but not the generalist office the protocol
  # samples) and the "provider has left / practice closed / wrong number" variants.
  # "midwife" reads either as a wrong-provider-type office (3) or as "must see midlevel before
  # seeing physician" (10), and the two land in different rows of the manuscript's exclusion
  # table. PI adjudication 2026-12-02: code 3, consistent with how every other provider-type
  # mismatch was coded (urogyn, MFM, REI, dermatology). Affects slots 380 and 780, both arms of
  # the same physician.
  3L,    paste0("midwife|hospitalist|\\brei\\b|\\bmfm\\b|\\bmigs\\b|urogyn|urolog|pediatric|",
                "emergency medicine|family medicine|internal medicine|gyn onc|heme onc|",
                "radiolog|thoracic|neurolog|colorectal|general surgery|infectious disease|",
                "wrong spec(i|ia)l|wrong speciliaty|fertility|not at (the )?clinic|",
                "no longer at|not at practice|provider not at|practice closed|left (the )?practice|",
                "dermatolog|breast surgery|\\bpag\\b|",
                "wrong number|incorrect location|does not see"),                "Wrong office/specialty for the study"
)

#' Code the reason for exclusion from the sheet's Notes prose.
#'
#' @return integer vector of `exclusions` codes; NA where no rule matched, which is a row for
#'   the exception table rather than a row to guess at.
code_exclusion <- function(notes) {
  txt <- stringr::str_squish(tolower(dplyr::coalesce(as.character(notes), "")))
  out <- rep(NA_integer_, length(txt))
  for (i in seq_len(nrow(EXCLUSION_RULES))) {
    hit <- is.na(out) & stringr::str_detect(txt, EXCLUSION_RULES$pattern[i])
    out[hit] <- EXCLUSION_RULES$code[i]
  }
  out
}

# ---------------------------------------------------------------- contacted1 / medicaid_status
#
# contacted1 ("Able to contact office on first call?") observed as:
#   appointment made 120/125 -> 1 | refused 71/74 -> 1 | excluded 66/71 -> 1
#   no answer -> 0 | wrong number -> 0
# An excluded row whose reason is "nobody picked up" was not a contact, so the exclusion code
# decides it rather than the Outcome label.
derive_contacted1 <- function(outcome, exclusion_code) {
  dplyr::case_when(
    outcome %in% c("no answer", "wrong number")        ~ 0L,
    !is.na(exclusion_code) & exclusion_code %in% c(5L, 8L) ~ 0L,
    outcome %in% c("appointment made", "refused", "excluded") ~ 1L,
    TRUE                                               ~ NA_integer_
  )
}

# medicaid_status ("Does the physician accept Medicaid?") observed, with no exception that
# survives inspection:
#   BCBS arm            -> 3 ("NA as this was a Blue Cross/Blue Shield call")  86/88
#   Medicaid + appt     -> 1 (accepts)                                        55/60
#   Medicaid + refused  -> 2 (does NOT accept)  <-- this is what "Refused" means on the sheet
#   Medicaid + excluded -> 4 (unable to determine)                            42/48
#   Medicaid + no answer / wrong number -> 4
# "Refused" is NOT an exclusion: Taylor coded those exclusions=0, contacted1=1. The call
# succeeded; the answer was no. Coding them as excluded would drop the study's Medicaid-refusal
# outcome entirely.
derive_medicaid_status <- function(arm, outcome) {
  dplyr::case_when(
    arm == "Blue Cross/Blue Shield"            ~ 3L,
    outcome == "appointment made"              ~ 1L,
    outcome == "refused"                       ~ 2L,
    outcome %in% c("excluded", "no answer", "wrong number") ~ 4L,
    TRUE                                       ~ NA_integer_
  )
}

# exclusions for the non-excluded outcomes. "Appointment made" and "Refused" are both
# *included* encounters (0 = "Included where physician was able to be contacted").
derive_exclusions <- function(outcome, notes) {
  dplyr::case_when(
    outcome %in% c("appointment made", "refused") ~ 0L,
    outcome == "no answer"                        ~ 5L,
    outcome == "wrong number"                     ~ 3L,
    outcome == "excluded"                         ~ code_exclusion(notes),
    TRUE                                          ~ NA_integer_
  )
}

# ---------------------------------------------------------------- appointment date
#
# THE LOAD-BEARING RECOVERY. For 562 of 579 "Appointment made" rows the sheet's Notes cell is
# an Excel datetime holding the APPOINTMENT date, not a note. 104 of the 108 that Taylor had
# also keyed into REDCap match her appdate exactly; the 4 that differ are year typos in the
# sheet that she fixed on entry (2017-01-12 -> 2027-01-12, 2016-10-12 -> 2026-10-12), which is
# why REDCap outranks the sheet wherever both hold a value.
#
# 17 appointment-made rows have Notes that is prose, a bare integer, or empty. Those are not
# guessed; a date is parsed only where the cell is unambiguous, and the rest become exceptions.
#
#' @param notes_raw the Notes cell as read, which may already be a Date/POSIXct from Excel
#' @return Date vector, NA where no unambiguous date is present
parse_appointment_date <- function(notes_raw) {
  if (inherits(notes_raw, "POSIXct") || inherits(notes_raw, "Date")) return(as.Date(notes_raw))
  # "9//28/26" is a slipped keystroke, not an ambiguous date. Collapsing the repeat is a
  # normalisation, not an interpretation, so it is safe to do before matching.
  txt <- stringr::str_replace_all(stringr::str_squish(as.character(notes_raw)), "/{2,}", "/")
  out <- as.Date(rep(NA, length(txt)))

  # An ISO datetime, which is how readxl renders a real Excel date cell read as text.
  iso <- stringr::str_match(txt, "^(\\d{4}-\\d{2}-\\d{2})")[, 2]
  out[!is.na(iso)] <- as.Date(iso[!is.na(iso)])

  # AN EXCEL SERIAL. The Notes column holds both prose and dates, so readxl types the whole
  # column character -- and a date cell then arrives as its serial number ("46336"), not as a
  # date. 562 of the 579 appointment dates look like this. Parsing them as prose finds no date
  # and silently drops the primary outcome for 456 encounters, which is exactly what the first
  # run of this pipeline did.
  #
  # Bounded to the study window so that a bare number which is NOT a date cannot become one:
  # the sheet also holds stray integers, and an unbounded serial conversion maps any of them
  # to a plausible-looking date. Anything outside the window stays NA and becomes an exception.
  ser <- suppressWarnings(as.numeric(txt))
  lo  <- as.numeric(as.Date("2026-01-01") - EXCEL_EPOCH)
  hi  <- as.numeric(as.Date("2029-12-31") - EXCEL_EPOCH)
  ok  <- is.na(out) & !is.na(ser) & stringr::str_detect(txt, "^[0-9]+(\\.[0-9]+)?$") &
         ser >= lo & ser <= hi
  out[ok] <- EXCEL_EPOCH + floor(ser[ok])

  # A US date embedded in prose: "847-808-8884; 10/8/26", "10/26/2026; florida?". Requires a
  # day component -- a bare "10/26" has no year and is left for review. The month/day guard
  # keeps phone fragments and "9//28/26" typos from parsing into a plausible wrong date.
  md <- stringr::str_match(txt, "(?<!\\d)(\\d{1,2})/(\\d{1,2})/(\\d{2,4})(?!\\d)")
  ok <- is.na(out) & !is.na(md[, 1])
  if (any(ok)) {
    mm <- as.integer(md[ok, 2]); dd <- as.integer(md[ok, 3]); yy <- as.integer(md[ok, 4])
    yy <- dplyr::if_else(yy < 100L, yy + 2000L, yy)
    good <- mm >= 1 & mm <= 12 & dd >= 1 & dd <= 31
    cand <- as.Date(sprintf("%04d-%02d-%02d", yy, mm, dd), optional = TRUE)
    cand[!good] <- NA
    out[which(ok)] <- cand
  }
  out
}

# A Notes cell that yielded an appointment date is not also a note. Keeping the raw cell in
# `source_notes` means the recovery is reversible by hand; dropping it is the silent loss.
notes_is_date_only <- function(notes_raw, parsed) {
  if (inherits(notes_raw, "POSIXct") || inherits(notes_raw, "Date")) return(!is.na(parsed))
  txt <- dplyr::coalesce(stringr::str_squish(as.character(notes_raw)), "")
  # Either rendering of a pure date cell: ISO text, or the bare Excel serial.
  !is.na(parsed) & stringr::str_detect(txt, "^(\\d{4}-\\d{2}-\\d{2}[ 0-9:]*|[0-9]+(\\.[0-9]+)?)$")
}

#' Read the sheet's "Date Called" column, whichever way the export rendered it.
#'
#' The .xlsx read through readxl yields a POSIXct (or an Excel serial inside a mixed column);
#' the same column exported from SharePoint as CSV yields "8/24/2026". One study, one column,
#' three renderings -- so the parse is explicit rather than left to as.Date(), which throws on
#' "8/24/2026" instead of returning NA and takes the whole run with it.
parse_sheet_date <- function(x) {
  if (inherits(x, "POSIXct") || inherits(x, "Date")) return(as.Date(x))
  txt <- stringr::str_squish(as.character(x))
  out <- as.Date(rep(NA_real_, length(txt)), origin = "1970-01-01")
  iso <- stringr::str_detect(txt, "^\\d{4}-\\d{2}-\\d{2}") & !is.na(txt)
  out[iso] <- as.Date(substr(txt[iso], 1, 10))
  us <- is.na(out) & !is.na(txt)
  if (any(us)) out[us] <- parse_appointment_date(txt[us])
  out
}

# ---------------------------------------------------------------- impossible call years
#
# The sheet's "Date Called" column carries a one-year typo across a whole block: slots 344-386
# all read 2025-09-23. REDCap settles it -- 18 of the 19 encounters in that block that were
# keyed in by hand hold calldate1 = 2026-09-23, and project 40415 was not created until
# 2026-07-05, so a 2025 call could not have happened.
#
# This matters because the 24 rows in that block which are NOT in REDCap take their anchor
# from the sheet, and 16 of them have an appointment date: left uncorrected they import a wait
# time inflated by exactly 365 days, which is a plausible-looking number in the study's primary
# outcome. The correction is applied only where adding a year lands inside the study window,
# so an unrelated stray date is left alone and surfaces as an exception instead.
PROJECT_START <- as.Date("2026-07-05")   # project 40415 creation_time
STUDY_END     <- as.Date("2027-12-31")

#' @return the corrected Date vector; `call_year_corrected()` reports which ones moved.
correct_impossible_call_year <- function(d) {
  d <- as.Date(d)
  bumped <- d + 365L
  impossible <- !is.na(d) & d < PROJECT_START & bumped >= PROJECT_START & bumped <= STUDY_END
  # +365 rather than a calendar year: the sheet's typo is a mistyped digit, and every affected
  # date is in a non-leap span, so the weekday and day-of-month both line up with the REDCap
  # siblings (2025-09-23 -> 2026-09-23). A calendar-year bump would agree here anyway; this
  # form is used because it is what the sibling evidence actually shows.
  dplyr::if_else(impossible, bumped, d)
}

call_year_corrected <- function(d) {
  d <- as.Date(d); !is.na(d) & d != correct_impossible_call_year(d)
}

#' Wait time, the study's primary outcome, in BUSINESS days.
#'
#' SAP.lock prespecifies `business_days ~ pe * medicaid + ...`. Calendar days are a different
#' quantity: across the 578 computable encounters on 2026-12-02 the two agreed on only 48, and
#' calendar days overstated the outcome by 13.3 days on average (median 35 vs 24). Fitting the
#' frozen model to calendar days would inflate every wait time by roughly half.
#'
#' The arithmetic is NOT done here. R/analysis_gates.R is explicit that there is no local
#' business-day arithmetic in this pipeline and there should not be -- Mon-Fri excluding federal
#' holidays is the kind of thing that looks right on a spot check and is quietly wrong on the
#' case that matters (a call the Friday before a federal Monday, a same-day appointment).
#' mysterycall_count_business_days() is the canonical calculator: start exclusive, end
#' inclusive, NA for a missing or reversed pair, 0 for same day.
business_days_until <- function(call_date, appointment_date) {
  mysterycall::mysterycall_count_business_days(as.Date(call_date), as.Date(appointment_date))
}

# ---------------------------------------------------------------- coded new fields
#
# The provenance fields added by the revised dictionary are REDCap radios, so the import must
# carry their CODES, not their labels. The 2026-12-02 rehearsal against the test project failed
# on exactly this: the import wrote "Medicaid"/"appointment made"/"spreadsheet_import" and
# REDCap rejected all four fields with "The value is not a valid category". The batch is atomic,
# so nothing landed -- which is why the rehearsal is run before production rather than instead
# of it.
#
# A value OUTSIDE the choice list fails loudly like that. A value inside it but meaning the
# wrong thing is accepted in silence, so test-master-reconciliation.R checks these against the
# emitted dictionary rather than against a second copy of the list.
code_insurance_arm <- function(arm) {
  dplyr::case_when(arm == "Medicaid" ~ "1", arm == "Blue Cross/Blue Shield" ~ "2",
                   TRUE ~ NA_character_)
}
code_call_outcome <- function(outcome) {
  dplyr::case_when(outcome == "appointment made" ~ "1", outcome == "refused" ~ "2",
                   outcome == "excluded" ~ "3", outcome == "no answer" ~ "4",
                   outcome == "wrong number" ~ "5", TRUE ~ NA_character_)
}
code_data_source <- function(x) {
  dplyr::case_when(x == "redcap_manual_entry" ~ "1", x == "spreadsheet_import" ~ "2",
                   x == "both" ~ "3", TRUE ~ NA_character_)
}
code_reconciliation_status <- function(x) {
  dplyr::case_when(x == "reconciled" ~ "1", x == "needs_review" ~ "2",
                   x == "not_yet_called" ~ "3", TRUE ~ NA_character_)
}
