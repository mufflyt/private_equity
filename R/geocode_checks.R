# Fail-closed checks for build_svi_covariate.R, kept here so they can be unit-tested without the
# network or the cohort (tests/testthat/test-geocode-checks.R).
#
# Why they exist: on 2026-12-12 the census tract recorded for 237 of 400 fielded clinicians was
# found to lie in a different state from the clinician's address. A saved geocoder output from an
# earlier ordering of the roster had been joined back by row number. Sourcing has no side effects.

#' Five-digit ZIP from whatever the source holds. A ZIP that passed through a numeric column
#' loses its leading zeros, and so does a ZIP+4 ("70323101" is 07032-3101): pad to 5 or to 9
#' digits before cutting, or the first five digits name a ZIP in another state.
zip5 <- function(x) {
  d <- gsub("\\D", "", ifelse(is.na(x), "", x))
  w <- ifelse(nchar(d) > 5, 9L, 5L)
  substr(ifelse(nzchar(d), paste0(strrep("0", pmax(0L, w - nchar(d))), d), d), 1, 5)
}

#' The geocoder output must be the output for THESE addresses, in this order. The batch geocoder
#' echoes each input address beside its id, so the echo is compared with the address now on
#' that row. Stops otherwise; returns TRUE invisibly.
#' @param id,echo the output's id and echoed-address columns
#' @param addr data frame with id, street, city, state, zip, one row per clinician
check_geocode_echo <- function(id, echo, addr) {
  squash <- function(x) gsub("[^A-Z0-9]", "", toupper(x))
  o <- order(as.integer(id))
  ok <- length(id) == nrow(addr) && identical(as.integer(id)[o], as.integer(addr$id)) &&
    all(squash(echo[o]) == squash(paste(addr$street, addr$city, addr$state, addr$zip)))
  if (!ok) stop("The saved geocoder output was not produced from the current addresses. ",
                "Delete it and re-run.", call. = FALSE)
  invisible(TRUE)
}

#' Every tract must lie in the state of the address it was geocoded from. Stops otherwise.
#' @param tract 11-digit tract GEOID, NA where the address was not placed
#' @param state two-letter state of each address
#' @param state_prefix named vector, state abbreviation -> two-digit state FIPS
check_tract_state <- function(tract, state, state_prefix) {
  bad <- which(!is.na(tract) & substr(tract, 1, 2) != state_prefix[state])
  if (length(bad))
    stop(sprintf("%d address(es) were placed in a tract outside their own state; first: row %d, %s -> %s",
                 length(bad), bad[1], state[bad[1]], tract[bad[1]]), call. = FALSE)
  invisible(TRUE)
}

# ---------------------------------------------------------------- contracts, as functions
#
# Each returns the problems it finds as a character vector (empty = none), so the same logic
# runs on the real files, on a made-up roster in CI, and on a deliberately broken copy.

STATE_FIPS <- c(AL="01",AK="02",AZ="04",AR="05",CA="06",CO="08",CT="09",DE="10",DC="11",FL="12",
  GA="13",HI="15",ID="16",IL="17",IN="18",IA="19",KS="20",KY="21",LA="22",ME="23",MD="24",
  MA="25",MI="26",MN="27",MS="28",MO="29",MT="30",NE="31",NV="32",NH="33",NJ="34",NM="35",
  NY="36",NC="37",ND="38",OH="39",OK="40",OR="41",PA="42",RI="44",SC="45",SD="46",TN="47",
  TX="48",UT="49",VT="50",VA="51",WA="53",WV="54",WI="55",WY="56")

# How a clinician's SVI value was obtained. Anything else on the roster is a defect.
LINKAGE_METHODS <- c("address (batch)", "address (retry, suite stripped)",
                     "address (ArcGIS, rooftop)", "address (ArcGIS, street interpolation)",
                     "ZCTA area-weighted (address unplaceable)")

#' build_svi_covariate.R must check the saved geocoder output before using it, check tract
#' states before writing, and must not read coordinates from the address source.
#' @param src the script's lines
tract_script_violations <- function(src) {
  code <- ifelse(grepl("^\\s*#", src), "", src)
  # Calls are matched at the start of a line: unanchored, a name in a trailing comment counts.
  at <- function(pat) { i <- grep(pat, code); if (length(i)) min(i) else Inf }
  write_at <- at("^write\\.csv\\(sheet")
  as.character(c(if (!is.finite(write_at)) "the script no longer writes the sheet where expected",
    if (!(at("^check_geocode_echo\\(") < at("^geo\\$tract_fips <-")))
      "the saved geocoder output is used before check_geocode_echo()",
    if (!(at("^check_tract_state\\(") < write_at))
      "the roster is written before check_tract_state()",
    if (any(grepl("col_ci(db", code, fixed = TRUE)) || any(grepl("stored coordinate", code, fixed = TRUE)))
      "coordinates are read from the address source (the removed stored-coordinate fallback)"))
}

#' Columns named in `cols` that a file's code (not its comments) mentions.
columns_read <- function(src, cols) {
  code <- src[!grepl("^\\s*#", src)]
  cols[vapply(cols, function(col) any(grepl(col, code, fixed = TRUE)), logical(1))]
}

#' Does every geographic value on the roster belong to the clinician on its row?
#' @param roster data frame with State, `Matched Pair ID`, SVI_tract_fips, SVI_geocode_via,
#'   County_FIPS (all character; blank or NA where there is no tract)
#' @param ruca_tracts tract GEOIDs in the rural-urban extract
#' @param min_state,min_pair share of tracts in the roster's state, and of pairs whose two
#'   tracts share a state. Near-total rather than total: a few clinicians have an NPPES
#'   practice address in a different state from the office that was called.
roster_linkage_problems <- function(roster, ruca_tracts, min_state = 0.95, min_pair = 0.90,
                                    methods = LINKAGE_METHODS) {
  blank <- function(x) is.na(x) | !nzchar(x)
  tract <- roster$SVI_tract_fips; has <- !blank(tract)
  st <- ifelse(has, substr(tract, 1, 2), NA)
  in_state <- mean(st[has] == STATE_FIPS[roster$State[has]])
  # Pairs are matched within state, so this holds whatever the City and State labels say.
  same <- tapply(st, roster[["Matched Pair ID"]], function(x) if (anyNA(x)) NA else x[1] == x[2])
  via <- roster$SVI_geocode_via
  as.character(c(if (!any(has)) "no clinician has a tract",
    if (any(has) && in_state < min_state)
      sprintf("only %.0f%% of tracts lie in the clinician's state", 100 * in_state),
    if (any(!is.na(same)) && mean(same, na.rm = TRUE) < min_pair)
      sprintf("only %.0f%% of matched pairs have both tracts in one state", 100 * mean(same, na.rm = TRUE)),
    if (!identical(roster$County_FIPS[has], substr(tract[has], 1, 5)))
      "County_FIPS is not the first five digits of the tract",
    if (!setequal(ruca_tracts, unique(tract[has])))
      "the rural-urban extract does not cover exactly the roster's tracts",
    if (any(!blank(via) & !via %in% methods))
      paste("unknown linkage method:", paste(setdiff(unique(via[!blank(via)]), methods), collapse = "; ")),
    if (any(grepl("^address", via) & !has))
      "a value is recorded as address-level but has no tract"))
}

# ---------------------------------------------------------------- precision of a geocode
#
# Obtaining a coordinate is not the same as obtaining one precise enough to name a census
# tract. ArcGIS reports how it matched in Addr_type; only a match to the address itself
# (rooftop/parcel, or interpolation along the street segment) may assign a tract or enter a
# distance. A ZIP or city centroid, a street-name match or a named place may not.
geocode_precision <- function(addr_type) {
  a <- tolower(ifelse(is.na(addr_type), "", addr_type))
  ifelse(a %in% c("pointaddress", "subaddress"), "rooftop",
  ifelse(a == "streetaddress", "street interpolation",
  ifelse(grepl("^postal", a), "ZIP centroid",
  ifelse(a %in% c("locality", "city"), "city centroid",
  ifelse(nzchar(a), "other (street name, intersection or place)", "none")))))
}

#' May this geocode assign a census tract and enter a distance? Address-level precision, a high
#' match score, the same state, and the same house number as the address that was asked for.
#' @param house_in,house_out leading house number of the input and of the matched address
geocode_address_level <- function(precision, score, state_in, state_out, house_in, house_out,
                                  min_score = 90) {
  ok <- precision %in% c("rooftop", "street interpolation") & !is.na(score) & score >= min_score &
    !is.na(state_out) & state_in == state_out & !is.na(house_in) & nzchar(house_in) &
    !is.na(house_out) & house_in == house_out
  ifelse(is.na(ok), FALSE, ok)
}

#' Leading house number of a street address ("1240 S Lapeer Rd" -> "1240"; none -> "").
house_number <- function(x) { m <- regmatches(x, regexpr("^\\s*[0-9]+", x)); out <- rep("", length(x))
  out[grepl("^\\s*[0-9]+", x)] <- trimws(m); out }

# ---------------------------------------------------------------- PE concentration
#
#' PE_Concentration_15mi: for each index clinician, the number of DISTINCT private-equity-roster
#' clinicians, other than the index clinician, whose practice address lies within `radius`
#' haversine miles (earth radius 3,959 miles; a clinician exactly at the radius is counted).
#' A roster clinician listed more than once is counted once. A roster row with no coordinate
#' is not counted. An index clinician with no coordinate gets NA, not zero.
#' @param index,targets data frames with NPI, lat, lon
pe_concentration <- function(index, targets, radius = 15) {
  targets <- targets[!is.na(targets$lat) & !is.na(targets$lon) & !is.na(targets$NPI) & nzchar(targets$NPI), ]
  vapply(seq_len(nrow(index)), function(i) {
    if (is.na(index$lat[i]) || is.na(index$lon[i])) return(NA_integer_)
    t <- targets[targets$NPI != index$NPI[i], ]
    if (!nrow(t)) return(0L)
    d <- mysterycall::mysterycall_haversine_miles(index$lat[i], index$lon[i], t$lat, t$lon)
    length(unique(t$NPI[d <= radius]))
  }, integer(1))
}
