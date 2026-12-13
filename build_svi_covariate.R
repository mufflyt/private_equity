# Reconstruct the CDC Social Vulnerability Index for every fielded clinician from real data.
#
# WHY THIS EXISTS. The CDC_SVI column currently in pe_obgyn_final_calling_sheet_200_dedup.csv is not
# a measurement. It is Normal(0.434, 0.193) truncated to [0.01, 0.99]: a Kolmogorov-Smirnov test
# against that Normal returns p = 0.985 while a test against the Uniform returns p < 0.001, and
# six rows sit at exactly 0.010 with one at exactly 0.990 -- the floor and ceiling of a
# pmax/pmin. A real SVI overall percentile rank is approximately UNIFORM on [0,1] by
# construction, because it IS a percentile rank. The sibling Tract_* and County_* columns were
# generated the same way by apply_demographic_covariates.R, which says so in its own header.
#
# So the 94 controls missing SVI were never the whole problem. The 306 rows that HAVE a value
# have a simulated one. This script replaces the column for all 400 fielded clinicians with the
# published value, using only public sources:
#
#   1. NPPES practice address  ->  2020 census tract, via the Census Bureau batch geocoder
#   2. 2020 census tract       ->  RPL_THEMES, via CDC/ATSDR SVI 2022 state files
#
# RPL_THEMES is the overall summary percentile ranking across all four SVI themes, which is the
# quantity the analysis plan names. CDC codes unavailable tracts as -999; those become NA here
# rather than being carried as a numeric -999 into a model.
#
# Output columns are written under NEW names (CDC_SVI_real, SVI_tract_fips, SVI_source). The
# simulated CDC_SVI column is left in place and untouched, so that nothing downstream silently
# changes meaning; swapping the analysis over to the real column is a separate, visible edit.

suppressMessages({
  library(dplyr)
  library(readr)
})

ROOT       <- "."

# The sheet and the address source are arguments, not constants. They were hardcoded to
# pe_obgyn_final_calling_sheet_200_dedup.csv, which is NOT the fielded cohort -- it shares only 153 of
# the 400 clinicians in the live REDCap dropdown. Running this against the wrong sheet produced
# a real SVI column for the wrong people, which is why the fielded 400 still had none.
# Addresses come from the study database, which must contain every fielded NPI: the plain
# pe_obgyn_study_database.csv covers 263 of 400 and fails the stopifnot below; the _with_churn
# build covers all 400.
#
# Usage:
#   Rscript build_svi_covariate.R                                    # legacy defaults
#   Rscript build_svi_covariate.R --sheet=FILE.csv --db=FILE.csv     # explicit
argval <- function(flag, default) {
  a <- commandArgs(trailingOnly = TRUE)
  v <- sub(paste0("^", flag, "="), "", grep(paste0("^", flag, "="), a, value = TRUE))
  if (length(v)) v[1] else default
}
SHEET      <- file.path(ROOT, argval("--sheet", "pe_obgyn_final_calling_sheet_200_dedup.csv"))
STUDY_DB   <- file.path(ROOT, argval("--db",    "pe_obgyn_study_database.csv"))
WORK       <- file.path(ROOT, "scratch", "svi")
SVI_YEAR   <- "2022"

dir.create(WORK, showWarnings = FALSE, recursive = TRUE)
source(file.path(ROOT, "R", "pe_helpers.R"))
source(file.path(ROOT, "R", "artifact_inputs.R")); stop_if_geography_frozen(ROOT)
source(file.path(ROOT, "R", "geocode_sources.R"))  # arcgis_geocode(), census_tract_at()
source(file.path(ROOT, "R", "geocode_checks.R"))   # zip5(), check_geocode_echo(), check_tract_state()

sheet <- read.csv(SHEET, colClasses = "character", check.names = FALSE)
db    <- read.csv(STUDY_DB, colClasses = "character", check.names = FALSE)

idx <- match(npi_key(sheet$NPI), npi_key(db$NPI))
stopifnot(!anyNA(idx))

# Seven NPPES ZIPs have lost a leading zero somewhere upstream -- 1604 for Worcester MA,
# 6880 for Westport CT, 8901 for New Brunswick NJ. This is the same coercion-through-numeric
# defect as the NPI float suffix, and an unpadded ZIP either fails to geocode or, worse,
# geocodes to a different place. Restore the pad rather than dropping the rows.
# zip5() restores them; it lives in R/geocode_checks.R with the other linkage checks.

addr <- data.frame(
  id     = seq_len(nrow(sheet)),
  street = trimws(db[["NPPES Address 1"]][idx]),
  city   = trimws(db[["NPPES City"]][idx]),
  state  = toupper(trimws(db[["NPPES State"]][idx])),
  zip    = zip5(db[["NPPES Zip"]][idx]),
  stringsAsFactors = FALSE
)
stopifnot(all(nzchar(addr$street)), all(nzchar(addr$city)),
          all(nchar(addr$state) == 2L), all(nchar(addr$zip) == 5L))

message(sprintf("Geocoding %d fielded clinicians from NPPES practice addresses.", nrow(addr)))

# ---------------------------------------------------------------- 1. address -> tract
#
# The batch endpoint takes an unlabelled CSV and returns one row per input id. vintage
# Census2020_Current is required: SVI 2022 is published on 2020 tract boundaries, so geocoding
# against a different vintage would join to the wrong geography.

batch_in  <- file.path(WORK, "addresses_in.csv")
batch_out <- file.path(WORK, "geocoded_out.csv")

write.table(addr, batch_in, sep = ",", row.names = FALSE, col.names = FALSE,
            qmethod = "double", na = "")

if (!file.exists(batch_out) || file.info(batch_out)$size == 0) {
  cmd <- sprintf(paste("curl -s -m 900 --form addressFile=@%s --form benchmark=Public_AR_Current",
                       "--form vintage=Census2020_Current",
                       "https://geocoding.geo.census.gov/geocoder/geographies/addressbatch",
                       "--output %s"),
                 shQuote(batch_in), shQuote(batch_out))
  status <- system(cmd)
  if (status != 0 || !file.exists(batch_out)) stop("Census batch geocoder call failed.")
}

geo <- read.csv(batch_out, header = FALSE, colClasses = "character")
# Returned layout, 12 columns: id, input address, match status, match type, matched address,
# "lon,lat", tigerline id, side, STATE, COUNTY, TRACT, BLOCK.
stopifnot(ncol(geo) == 12L)
names(geo)[c(1, 3, 9, 10, 11)] <- c("id", "status", "state_fips", "county_fips", "tract_code")

geo$id <- as.integer(geo$id)
geo <- geo[order(geo$id), ]

# The saved output is joined back by row number, so it must be the output for THESE addresses.
# A file left from an earlier ordering of the sheet attached each tract to the wrong clinician:
# found 2026-12-12, 237 of 400 fielded clinicians carried a tract in another state. The geocoder
# echoes each input address, so the echo is compared with the address now on that row.
check_geocode_echo(geo$id, geo[[2]], addr)

# Zero-padding is a minefield in base R, and the pipeline has hit both sides of it:
#   * sprintf("%02s", "3") zero-pads strings correctly on current R (4.x), but the 0 flag
#     for the %s conversion was historically unreliable across versions, which is what
#     silently produced a zero-row join on the first attempt.
#   * formatC(x, width, flag = "0") does NOT zero-pad character input on ANY version --
#     the flag applies only to numeric input; strings are space-padded. An earlier version
#     of this line used formatC and was itself wrong for short strings, surviving only
#     because the Census batch geocoder returns pre-padded fixed-width STATE/COUNTY/TRACT
#     fields, which made the padding a no-op.
# The only formulation that means the same thing on every R version for digit strings is
# numeric conversion plus a numeric format, so that is what is used here and everywhere
# else in this pipeline.
pad <- function(x, w) sprintf(paste0("%0", w, "d"), as.integer(trimws(x)))

geo$tract_fips <- ifelse(
  geo$status == "Match" & nzchar(geo$state_fips) & nzchar(geo$county_fips) & nzchar(geo$tract_code),
  paste0(pad(geo$state_fips, 2), pad(geo$county_fips, 3), pad(geo$tract_code, 6)),
  NA_character_)
stopifnot(all(is.na(geo$tract_fips) | nchar(geo$tract_fips) == 11L))

message(sprintf("  batch pass matched: %d/%d; usable tract FIPS: %d",
                sum(geo$status == "Match"), nrow(geo), sum(!is.na(geo$tract_fips))))

geo$method <- ifelse(is.na(geo$tract_fips), NA_character_, "address (batch)")

# The coordinate each address was placed at, and how precisely. The batch output carries
# "lon,lat" for a match (interpolated along the TIGER street segment). Kept for distance
# calculations; written to a gitignored file at the end, never to the roster.
xy <- strsplit(ifelse(is.na(geo$tract_fips), ",", geo[[6]]), ",")
geo$lon <- suppressWarnings(as.numeric(vapply(xy, `[`, "", 1)))
geo$lat <- suppressWarnings(as.numeric(vapply(xy, `[`, "", 2)))
geo$coord_source <- ifelse(is.na(geo$lat), NA_character_, "Census batch geocoder")
geo$precision    <- ifelse(is.na(geo$lat), "none", "street interpolation")
geo$score <- NA_real_; geo$matched_state <- NA_character_; geo$matched_address <- NA_character_

# ---------------------------------------------------------------- 1b. second pass
#
# The batch endpoint fails on a minority of addresses, usually because of a suite designator
# or an abbreviation it will not parse. Retry those one at a time against the single-address
# endpoint with the suite stripped.

# Suite stripping is street_sans_unit() in R/pe_helpers.R (mysterycall's street key), the
# one stripper the repo uses; the local regex here missed "#" designators.
strip_suite <- street_sans_unit

geo_url <- function(street, city, state, zip, benchmark = "Public_AR_Current", vintage = "Census2020_Current") {
  sprintf(paste0("https://geocoding.geo.census.gov/geocoder/geographies/address",
                 "?street=%s&city=%s&state=%s&zip=%s",
                 "&benchmark=%s&vintage=%s&layers=Census+Tracts&format=json"),
          utils::URLencode(street, reserved = TRUE), utils::URLencode(city, reserved = TRUE),
          state, zip, benchmark, vintage)
}

# The tract and the matched coordinate from a single-address reply; all NA when unplaced.
pull_match <- function(url) {
  txt <- tryCatch(paste(readLines(url, warn = FALSE), collapse = ""), error = function(e) "")
  m <- regmatches(txt, regexpr('"GEOID":"[0-9]{11}"', txt))
  if (!length(m)) return(list(geoid = NA_character_, lon = NA_real_, lat = NA_real_))
  num <- function(k) as.numeric(sub(sprintf('.*"coordinates":\\{[^}]*"%s":(-?[0-9.]+).*', k), "\\1", txt))
  list(geoid = sub('"GEOID":"([0-9]{11})"', "\\1", m), lon = num("x"), lat = num("y"))
}

# There is no stored-coordinate fallback. One existed; it read Latitude/Longitude from the
# address source, and in pe_obgyn_study_database_with_churn.csv those columns do not belong to
# the clinician on their row (found 2026-12-12), so it placed addresses in other states. An
# address neither pass can place gets the ZIP-level index in section 2b and no tract.

todo <- which(is.na(geo$tract_fips))
if (length(todo)) {
  message(sprintf("  second pass on %d unplaced addresses...", length(todo)))
  for (i in todo) {
    g <- pull_match(geo_url(strip_suite(addr$street[i]), addr$city[i], addr$state[i], addr$zip[i]))
    # The 2020 address ranges still hold some streets the current ranges dropped; the tract
    # geography (2020) is the same either way.
    if (is.na(g$geoid)) g <- pull_match(geo_url(strip_suite(addr$street[i]), addr$city[i], addr$state[i],
                                                addr$zip[i], "Public_AR_Census2020", "Census2020_Census2020"))
    if (!is.na(g$geoid)) {
      geo$tract_fips[i] <- g$geoid; geo$method[i] <- "address (retry, suite stripped)"
      geo$lon[i] <- g$lon; geo$lat[i] <- g$lat
      geo$coord_source[i] <- "Census single-address geocoder"; geo$precision[i] <- "street interpolation"
    }
  }
  message(sprintf("  after second pass: %d/%d placed", sum(!is.na(geo$tract_fips)), nrow(geo)))
}

# ---------------------------------------------------------------- 1c. third pass, ArcGIS
#
# The Census address ranges do not cover every address (hospital campuses, newer streets). The
# ArcGIS World geocoder is asked for what is left. Its answer assigns a tract only when it is a
# match to the address itself: rooftop or street interpolation, score of 90 or more, in the
# same state, with the same house number (geocode_address_level()). The tract is then read
# from the Census Bureau for that point, on the same 2020 boundaries. A ZIP or city centroid,
# a street-name match or a named place is recorded with its precision and assigns nothing:
# accurate missingness is preferred to false precision.
todo <- which(is.na(geo$tract_fips))
if (length(todo)) {
  message(sprintf("  third pass (ArcGIS) on %d unplaced addresses...", length(todo)))
  for (i in todo) {
    a <- arcgis_geocode(addr$street[i], addr$city[i], addr$state[i], addr$zip[i])
    if (is.na(a$lat)) next
    geo$lon[i] <- a$lon; geo$lat[i] <- a$lat; geo$coord_source[i] <- "ArcGIS World geocoder"
    geo$precision[i] <- geocode_precision(a$addr_type); geo$score[i] <- a$score
    geo$matched_state[i] <- a$state; geo$matched_address[i] <- a$match_addr
    if (geocode_address_level(geo$precision[i], a$score, addr$state[i], a$state,
                              house_number(addr$street[i]), house_number(a$match_addr))) {
      g <- census_tract_at(a$lon, a$lat)
      if (!is.na(g)) { geo$tract_fips[i] <- g
                       geo$method[i] <- sprintf("address (ArcGIS, %s)", geo$precision[i]) }
    }
  }
  message(sprintf("  after third pass: %d/%d placed", sum(!is.na(geo$tract_fips)), nrow(geo)))
  print(table(geo$method, useNA = "ifany"))
}

# ---------------------------------------------------------------- 2. tract -> SVI
#
# CDC publishes one file per state. Fetch only the states the cohort actually spans.

state_name <- c(
  AL="Alabama", AK="Alaska", AZ="Arizona", AR="Arkansas", CA="California", CO="Colorado",
  CT="Connecticut", DE="Delaware", DC="DistrictofColumbia", FL="Florida", GA="Georgia",
  HI="Hawaii", ID="Idaho", IL="Illinois", IN="Indiana", IA="Iowa", KS="Kansas", KY="Kentucky",
  LA="Louisiana", ME="Maine", MD="Maryland", MA="Massachusetts", MI="Michigan",
  MN="Minnesota", MS="Mississippi", MO="Missouri", MT="Montana", NE="Nebraska", NV="Nevada",
  NH="NewHampshire", NJ="NewJersey", NM="NewMexico", NY="NewYork", NC="NorthCarolina",
  ND="NorthDakota", OH="Ohio", OK="Oklahoma", OR="Oregon", PA="Pennsylvania",
  RI="RhodeIsland", SC="SouthCarolina", SD="SouthDakota", TN="Tennessee", TX="Texas",
  UT="Utah", VT="Vermont", VA="Virginia", WA="Washington", WV="WestVirginia",
  WI="Wisconsin", WY="Wyoming")

states <- sort(unique(addr$state))
message(sprintf("Fetching CDC SVI %s for %d states.", SVI_YEAR, length(states)))

svi_list <- list()
for (st in states) {
  nm <- state_name[[st]]
  if (is.null(nm) || is.na(nm)) { warning("no CDC file name for state ", st); next }
  dest <- file.path(WORK, paste0(nm, ".csv"))
  if (!file.exists(dest) || file.info(dest)$size < 1000) {
    url <- sprintf("https://svi.cdc.gov/Documents/Data/%s/csv/states/%s.csv", SVI_YEAR, nm)
    if (system(sprintf("curl -sfL -m 300 %s --output %s", shQuote(url), shQuote(dest))) != 0) {
      warning("download failed for ", nm); next
    }
  }
  d <- suppressWarnings(read_csv(dest, show_col_types = FALSE,
                                 col_types = cols(.default = col_character())))
  if (!all(c("FIPS", "RPL_THEMES") %in% names(d))) { warning("unexpected columns in ", nm); next }
  svi_list[[st]] <- data.frame(tract_fips = formatC(trimws(d$FIPS), width = 11, flag = "0"),
                               rpl = suppressWarnings(as.numeric(d$RPL_THEMES)),
                               stringsAsFactors = FALSE)
}
svi <- bind_rows(svi_list)
svi$rpl[svi$rpl < 0] <- NA_real_          # CDC codes unavailable tracts as -999
svi <- svi[!duplicated(svi$tract_fips), ]
message(sprintf("  SVI tracts loaded: %d (%d with a usable RPL_THEMES)",
                nrow(svi), sum(!is.na(svi$rpl))))

# ---------------------------------------------------------------- 2b. ZIP-level fallback
#
# A residue of addresses cannot be placed by the Census geocoder at all -- its TIGER address
# ranges do not cover them, so this is not a formatting problem and retrying does not help.
# Left alone the residue is not random: it falls almost entirely in the control arm, because
# PE rows carry a usable stored coordinate and control rows carry the literal string "N/A".
# Exposure-dependent missingness in a model covariate is the specific hazard this whole
# exercise exists to remove, so accepting it would defeat the repair.
#
# These rows get an area-weighted mean SVI over the tracts intersecting their ZCTA, via the
# Census 2020 ZCTA-to-tract relationship file. That is a coarser measurement than an
# address-level tract and is recorded as such in SVI_geocode_via, so any analysis can exclude
# it or adjust for precision. ZIP and ZCTA are not identical; for five-digit residential ZIPs
# the approximation is standard.

zcta_file <- file.path(WORK, "zcta_tract_rel.txt")
if (!file.exists(zcta_file) || file.info(zcta_file)$size < 1e6) {
  system(sprintf("curl -sfL -m 600 %s --output %s",
                 shQuote("https://www2.census.gov/geo/docs/maps-data/data/rel2020/zcta520/tab20_zcta520_tract20_natl.txt"),
                 shQuote(zcta_file)))
}
rel <- read.delim(zcta_file, sep = "|", colClasses = "character", quote = "")
rel <- rel[nzchar(rel$GEOID_ZCTA5_20) & nzchar(rel$GEOID_TRACT_20), ]
rel$area <- suppressWarnings(as.numeric(rel$AREALAND_PART))
# GEOID_TRACT_20 is character here (colClasses above), and formatC space-pads character
# input regardless of flag -- the zero-padding applies to numerics only. Zero-pad explicitly.
# CDC SVI 2022 keys Connecticut by planning region; the Census 2020 geographies are county-based.
ct <- mufflyaccess::ct_tract_to_planning_region
rel$rpl  <- svi$rpl[match(ct(sprintf("%011.0f", as.numeric(rel$GEOID_TRACT_20))), svi$tract_fips)]
rel <- rel[!is.na(rel$rpl) & !is.na(rel$area) & rel$area > 0, ]
zip_svi <- tapply(seq_len(nrow(rel)), rel$GEOID_ZCTA5_20,
                  function(i) sum(rel$rpl[i] * rel$area[i]) / sum(rel$area[i]))
message(sprintf("  ZCTA-level fallback available for %d ZCTAs", length(zip_svi)))

# ---------------------------------------------------------------- 3. join and report

# A tract must lie in the state of the address it was geocoded from. Each state's CDC file
# gives that state's FIPS prefix.
state_prefix <- vapply(svi_list, function(d) substr(d$tract_fips[1], 1, 2), "")
check_tract_state(geo$tract_fips, addr$state, state_prefix)

ord <- match(seq_len(nrow(sheet)), geo$id)
sheet$SVI_tract_fips  <- geo$tract_fips[ord]
sheet$SVI_geocode_via <- geo$method[ord]
sheet$CDC_SVI_real    <- svi$rpl[match(ct(sheet$SVI_tract_fips), svi$tract_fips)]

fallback <- which(is.na(sheet$CDC_SVI_real))
if (length(fallback)) {
  z <- unname(zip_svi[addr$zip[fallback]])
  sheet$CDC_SVI_real[fallback]    <- z
  sheet$SVI_geocode_via[fallback] <- ifelse(is.na(z), NA_character_,
                                            "ZCTA area-weighted (address unplaceable)")
  message(sprintf("  ZCTA fallback resolved %d of %d remaining rows", sum(!is.na(z)), length(z)))
}

sheet$SVI_source <- ifelse(is.na(sheet$CDC_SVI_real), NA_character_,
                           paste0("CDC/ATSDR SVI ", SVI_YEAR, " RPL_THEMES"))

cov <- table(sheet$PE_or_Not, ifelse(is.na(sheet$CDC_SVI_real), "missing", "has SVI"))
message("\nReal SVI coverage by arm:")
print(cov)

unmatched <- which(is.na(sheet$SVI_tract_fips))
if (length(unmatched)) {
  message(sprintf("\n%d addresses the geocoder could not place; first few:", length(unmatched)))
  print(utils::head(addr[unmatched, c("street", "city", "state", "zip")], 10))
}

v <- sheet$CDC_SVI_real[!is.na(sheet$CDC_SVI_real)]
stopifnot(length(v) > 0L)
message(sprintf("\nn = %d | mean %.3f | median %.3f | min %.3f | max %.3f",
                length(v), mean(v), median(v), min(v), max(v)))
message(sprintf("KS vs Uniform(0,1): p = %.3f   (a real percentile rank should NOT reject)",
                suppressWarnings(ks.test(v, "punif", 0, 1)$p.value)))
message(sprintf("KS vs Normal:       p = %.3f   (the simulated column returned 0.985)",
                suppressWarnings(ks.test(v, "pnorm", mean(v), sd(v))$p.value)))

pairs_both <- sum(tapply(!is.na(sheet$CDC_SVI_real), sheet[["Matched Pair ID"]], all))
message(sprintf("\nComplete pairs (both members have real SVI): %d of %d",
                pairs_both, length(unique(sheet[["Matched Pair ID"]]))))

write.csv(sheet, SHEET, row.names = FALSE, na = "")

# Coordinates, with their source and precision, for every clinician. Gitignored: clinician
# identifiers with coordinates do not enter the repository. address_level marks a coordinate
# that placed a tract and may enter a distance; a centroid is kept for sensitivity use only.
coords <- data.frame(NPI = sheet$NPI[match(geo$id, seq_len(nrow(sheet)))], lat = geo$lat, lon = geo$lon,
                     source = geo$coord_source, precision = geo$precision, score = geo$score,
                     state = addr$state, matched_state = geo$matched_state,
                     matched_address = geo$matched_address,
                     address_level = !is.na(geo$tract_fips), stringsAsFactors = FALSE)
write.csv(coords, file.path(ROOT, "data", "covariates", "fielded_coordinates.csv"), row.names = FALSE, na = "")
message("\nCoordinates by source and precision:"); print(table(coords$source, coords$precision, useNA = "ifany"))
message(sprintf("\nWrote %s (CDC_SVI left untouched; new columns CDC_SVI_real, SVI_tract_fips, SVI_source).",
                basename(SHEET)))
