# Adversarial tests for the 2026-12 delegation of local helpers to mufflyaccess / mysterycall
# and for the fixes that came with it: the Nominatim User-Agent, the single fail-closed
# subspecialty classifier, the Connecticut tract conversion, NPI and ZIP keys, the street key,
# haversine NA handling, city/state geocoding and transfers decoding.
#
# Each block names the defect it guards. Run with the rest of the suite (tests/run_tests.R).

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
p <- function(...) file.path(root, ...)
rd <- function(path) utils::read.csv(path, colClasses = "character", check.names = FALSE,
                                     na.strings = character(0))

# Pull one top-level function definition out of a script without running the script.
defs_of <- function(file, name) {
  ex <- parse(file, keep.source = FALSE)
  Filter(function(e) is.call(e) && identical(e[[1]], as.name("<-")) &&
           identical(e[[2]], as.name(name)), as.list(ex))
}
fn_from <- function(file, name) {
  d <- defs_of(file, name)
  if (!length(d)) stop("no definition of ", name, " in ", file)
  env <- new.env(parent = globalenv())
  eval(d[[length(d)]], env)          # the LAST definition is the one a script run would use
  get(name, env)
}

# ============================================================== 1. privacy: request headers

test_that("privacy: no request header or URL in R or Python code carries an email address", {
  files <- c(list.files(root, "\\.(R|py|Rmd)$", recursive = TRUE, full.names = TRUE))
  files <- files[!grepl("/(tests|scratch|archive|\\.venv)/", files)]
  email <- "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
  hits <- character(0)
  for (f in files) {
    ln <- readLines(f, warn = FALSE)
    req <- grepl("User-Agent|user_agent|add_headers|headers|GET\\(|requests\\.|https?://", ln)
    bad <- req & grepl(email, ln)
    if (any(bad)) hits <- c(hits, sprintf("%s:%d", sub(paste0(root, "/"), "", f), which(bad)))
  }
  expect_equal(hits, character(0),
               info = "an email address sits in a request header or URL sent to a third party")
})

test_that("privacy: the Nominatim fallback identifies the project, not a person", {
  src <- readLines(p("R", "fetch_npi_geography_fallback.R"), warn = FALSE)
  ua  <- grep("^NOMINATIM_UA <-", src, value = TRUE)
  expect_length(ua, 1L)
  expect_match(ua, '"private-equity-access-study/1.0"', fixed = TRUE)
  expect_false(grepl("@", ua, fixed = TRUE))
  expect_true(any(grepl("`User-Agent` = NOMINATIM_UA", src, fixed = TRUE)),
              info = "the request must send the constant, not a second literal")
  expect_false(any(grepl("grace-ent-research", src, fixed = TRUE)))
})

# ============================================================== 2. subspecialty classifier

PSM <- p("build_matched_control_group_psm.R")

test_that("subspecialty: exactly one get_subspecialty_from_tax() definition in the matcher", {
  # A second, fail-open copy mid-file once replaced the fail-closed one for every later use.
  expect_length(defs_of(PSM, "get_subspecialty_from_tax"), 1L)
})

test_that("subspecialty: blanks are Unknown, never Generalist", {
  f <- fn_from(PSM, "get_subspecialty_from_tax")
  expect_equal(f(NA), "Unknown")
  expect_equal(f(NA_character_), "Unknown")
  expect_equal(f(""), "Unknown")
  expect_equal(f("   "), "Unknown")
  expect_equal(f("\t"), "Unknown")
})

test_that("subspecialty: anything outside the 207V family is Not OB-GYN", {
  f <- fn_from(PSM, "get_subspecialty_from_tax")
  expect_equal(f("208800000X"), "Not OB-GYN")   # urology
  expect_equal(f("208000000X"), "Not OB-GYN")   # pediatrics
  expect_equal(f("207P00000X"), "Not OB-GYN")   # emergency medicine
  expect_equal(f("367A00000X"), "Not OB-GYN")   # midwife
  expect_equal(f("363LW0102X"), "Not OB-GYN")   # women's health NP
  expect_equal(f("207"), "Not OB-GYN")
})

test_that("subspecialty: the four 207V subspecialties and the generalist code", {
  f <- fn_from(PSM, "get_subspecialty_from_tax")
  expect_equal(f("207V00000X"), "Generalist")
  expect_equal(f("207VG0400X"), "Generalist")
  expect_equal(f("207VE0102X"), "Reproductive Endocrinology/Infertility")
  expect_equal(f("207VX0201X"), "Gynecologic Oncology")
  expect_equal(f("207VM2500X"), "Maternal-Fetal Medicine")
  expect_equal(f("207VF0040X"), "Female Pelvic Medicine and Reconstructive Surgery")
  expect_equal(f(" 207vm2500x "), "Maternal-Fetal Medicine",
               info = "case and whitespace must not change the label")
})

# ============================================================== 3. Connecticut tracts

OLD_CT <- c("09001", "09003", "09005", "09007", "09009", "09011", "09013", "09015")

test_that("CT: every old county converts to a planning-region GEOID from the crosswalk", {
  xw <- mufflyaccess::ct_tract_crosswalk()
  for (cty in OLD_CT) {
    one <- xw[substr(xw$tract_geoid_2020, 1, 5) == cty, ][1, ]
    got <- mufflyaccess::ct_tract_to_planning_region(one$tract_geoid_2020)
    expect_equal(got, one$tract_geoid_2022, info = cty)
    expect_equal(mufflyaccess::ct_tract_vintage_of(one$tract_geoid_2020), 2020L, info = cty)
    expect_equal(mufflyaccess::ct_tract_vintage_of(got), 2022L, info = cty)
    expect_match(got, "^091[1-9]0", info = cty)
    expect_equal(substr(got, 6, 11), substr(one$tract_geoid_2020, 6, 11),
                 info = paste(cty, "tract suffix is preserved"))
  }
})

test_that("CT: conversion is idempotent and leaves non-CT, NA and planning-region codes alone", {
  f <- mufflyaccess::ct_tract_to_planning_region
  x <- c("09001010101", "09190010101", "08031000102", "36061000100", NA)
  once <- f(x)
  expect_equal(once, c("09190010101", "09190010101", "08031000102", "36061000100", NA))
  expect_equal(f(once), once)
  expect_equal(f(character(0)), character(0))
})

test_that("CT: the real cohort's CT tracts all match ACS only after conversion", {
  geo <- rd(p("data", "covariates", "npi_geography.csv"))
  fi  <- rd(p("data", "covariates", "tract_female_insurance.csv"))
  ct  <- geo$tract_geoid[substr(geo$tract_geoid, 1, 2) == "09"]
  expect_equal(length(ct), 14L)
  expect_true(all(substr(ct, 1, 5) %in% OLD_CT))
  expect_equal(sum(ct %in% fi$tract_geoid), 0L)
  expect_equal(sum(mufflyaccess::ct_tract_to_planning_region(ct) %in% fi$tract_geoid), 14L)
})

test_that("CT: the gate fails per state on a raw CT join and passes after conversion", {
  fi <- data.frame(tract_geoid = c("09190010101", "09110010101", paste0("080310001", 10:39)))
  raw <- data.frame(tract_geoid = c("09001010101", paste0("080310001", 10:39)))
  expect_error(gate_tract_geoid_vintage(raw, fi), "state 09",
               info = "30 of 31 match overall (96.8%), so only the per-state check can fail it")
  ok <- raw; ok$tract_geoid <- mufflyaccess::ct_tract_to_planning_region(ok$tract_geoid)
  expect_error(gate_tract_geoid_vintage(ok, fi), NA)
})

test_that("CT: the 300-pair sheet carries tract and enrollment covariates for every CT clinician", {
  sh <- rd(p("pe_obgyn_final_calling_sheet_300.csv"))
  ct <- sh[sh$State == "CT", ]
  expect_equal(nrow(ct), 14L)
  for (col in c("Tract_Pct_Female_Private", "Tract_Pct_Female_Medicaid",
                "Tract_Pct_Female_Medicare", "Tract_Pct_Female_Uninsured",
                "County_Medicare_Enrollment", "County_Medicaid_Enrollment")) {
    expect_true(all(nzchar(ct[[col]])), info = col)
  }
  expect_equal(ct$Tract_Pct_Female_Private[ct$NPI == "1851354534"], "5.1")
  expect_equal(ct$County_Medicare_Enrollment[ct$NPI == "1184727265"], "207057")
})

test_that("CT: the fielded sheet's CT-tract rows carry tract and enrollment covariates", {
  sh <- rd(p("pe_obgyn_final_calling_sheet_200_dedup.csv"))
  ct <- sh[substr(sh$SVI_tract_fips, 1, 2) == "09", ]
  expect_equal(nrow(ct), 6L)
  expect_true(all(nzchar(ct$Tract_Pct_Female_Private)))
  expect_true(all(nzchar(ct$County_Medicare_Enrollment)))
  expect_true(all(substr(ct$County_FIPS, 1, 5) %in% OLD_CT),
              info = "County_FIPS stays the geocoded county; only the join key converts")
  expect_true(all(nzchar(ct$County_OBGYN_Count)),
              info = "OB/GYN counts are keyed by the old CT county and must still join")
})

test_that("CT: the join scripts convert at the join and gate the result", {
  for (f in c("R/replace_fake_covariates.R", "R/join_fielded_covariates.R")) {
    src <- readLines(p(f), warn = FALSE)
    code <- src[!grepl("^\\s*#", src)]
    expect_true(any(grepl("mufflyaccess::ct_tract_to_planning_region(", code, fixed = TRUE)), info = f)
    expect_true(any(grepl("gate_tract_geoid_vintage(", code, fixed = TRUE)), info = f)
  }
  g <- readLines(p("R", "analysis_gates.R"), warn = FALSE)
  expect_true(any(grepl("mufflyaccess::assert_tract_geoid_coverage(", g, fixed = TRUE)))
})

test_that("CT: both geocoding passes request one Census vintage", {
  a <- readLines(p("R", "fetch_npi_geography.R"), warn = FALSE)
  b <- readLines(p("R", "fetch_npi_geography_fallback.R"), warn = FALSE)
  vint <- function(x) unique(sub('.*vintage = "([^"]+)".*', "\\1", grep('vintage = "', x, value = TRUE)))
  expect_equal(vint(a), "Census2020_Current")
  expect_equal(vint(b), "Census2020_Current")
})

# ============================================================== 4. NPI keys

test_that("NPI: pandas float NPIs survive and match the integer spelling", {
  expect_equal(npi_key("1003038688.0"), "1003038688")
  expect_equal(npi_key("1003038688.00"), "1003038688")
  expect_equal(npi_key("1003038688.000000"), "1003038688")
  expect_equal(npi_key(" 1912969700.0 "), "1912969700")
  expect_equal(npi_key(1003038688), "1003038688")
  expect_equal(npi_key(c("1003038688.0", "1003038688")), c("1003038688", "1003038688"))
  expect_equal(npi_key(factor("1912969700.0")), "1912969700")
})

test_that("NPI: values that cannot be an NPI are NA, not a key that might join", {
  expect_true(is.na(npi_key("1.003038688e9")))         # scientific notation lost digits
  expect_true(is.na(npi_key("1003038688.5")))          # a real fractional part
  expect_true(is.na(npi_key("10030386880")))           # 11 digits
  expect_true(is.na(npi_key("ABC1003038")))            # letters
  expect_true(is.na(npi_key("")))
  expect_true(is.na(npi_key(NA)))
  expect_equal(length(npi_key(character(0))), 0L)
})

test_that("NPI: the delegation is a pure wrapper over mufflyaccess::canon_npi", {
  x <- c("1003038688.0", "1912969700", " 1234567893 ", NA, "")
  expect_equal(npi_key(x), mufflyaccess::canon_npi(x, verbose = FALSE))
  expect_silent(npi_key(c("abc", "1.0e9")))
})

test_that("NPI: every committed NPI column keys identically under the old and new helper", {
  old <- function(x) sub("\\.0+$", "", trimws(as.character(x)))
  for (f in c("pe_obgyn_final_calling_sheet_300.csv", "pe_obgyn_final_calling_sheet_200_dedup.csv",
              "data/covariates/npi_geography.csv")) {
    v <- rd(p(f))$NPI
    expect_equal(npi_key(v), old(v), info = f)
  }
})

# ============================================================== 5. ZIPs and the office key

row <- function(addr, city = "MIAMI", state = "FL", zip = "33130") {
  data.frame(`NPPES Address 1` = addr, `NPPES City` = city, `NPPES State` = state,
             `NPPES Zip` = zip, check.names = FALSE, stringsAsFactors = FALSE)
}

test_that("ZIP: leading zeros survive and short ZIPs are rejected", {
  expect_match(address_key(row("1 MAIN ST", "BOSTON", "MA", "02134")), "_02134$")
  expect_match(address_key(row("1 MAIN ST", "BOSTON", "MA", "02134-1234")), "_02134$")
  expect_match(address_key(row("1 MAIN ST", "BOSTON", "MA", "021341234")), "_02134$")
  expect_match(address_key(row("1 MAIN ST", "NEWARK", "NJ", "07102.0")), "_07102$")
  expect_true(is.na(address_key(row("1 MAIN ST", "BOSTON", "MA", "2134"))))
  expect_true(is.na(address_key(row("1 MAIN ST", "BOSTON", "MA", "2134.0"))))
  expect_true(is.na(address_key(row("1 MAIN ST", "BOSTON", "MA", ""))))
})

test_that("address: FL / NO / STE / UNIT never swallow a street name", {
  k <- function(a) address_key(row(a))
  keys <- c(k("100 FLAGLER ST"), k("100 FLAMINGO AVE"), k("100 FLORIDA BLVD"),
            k("100 NOLAN RD"), k("100 NORTH RD"), k("100 STERLING WAY"),
            k("100 UNITY WAY"), k("100 UNIVERSITY DR"), k("100 FLOOR ST"))
  expect_false(anyNA(keys))
  expect_equal(length(unique(keys)), length(keys))
  expect_equal(k("100 FLAGLER ST"), "100FLAGLERST_MIAMI_FL_33130")
  expect_equal(k("100 UNITY WAY"), "100UNITYWAY_MIAMI_FL_33130")
})

test_that("address: unit designators are stripped so one building is one office", {
  k <- function(a) address_key(row(a))
  base <- k("100 FLAGLER ST")
  expect_equal(k("100 FLAGLER ST FL 3"), base)
  expect_equal(k("100 FLAGLER ST, Suite 400"), base)
  expect_equal(k("100 FLAGLER ST STE 210"), base)
  expect_equal(k("100 Flagler Street Suite 2"), base)
  expect_equal(k("100 FLAGLER ST # MP326"), base)
  expect_equal(k("200 UNITY WAY UNIT 5"), k("200 UNITY WAY"))
  expect_equal(k("200 Unity Way, Apt 7"), k("200 UNITY WAY"))
})

test_that("address: suffix and directional spellings key to one office (intended change)", {
  k <- function(a) address_key(row(a))
  expect_equal(k("1801 N. UNIVERSITY DRIVE"), k("1801 N UNIVERSITY DR"))
  expect_equal(k("601 N FLAMINGO ROAD"), k("601 N. FLAMINGO RD."))
  expect_equal(k("8880 ROYAL PALM BOULEVARD"), k("8880 ROYAL PALM BLVD"))
  expect_equal(k("1100 NORTH SAN FRANCISCO ST."), k("1100 N SAN FRANCISCO ST STE B"))
  expect_false(identical(k("100 MAIN ST"), k("101 MAIN ST")))
  expect_false(identical(k("100 MAIN ST"), k("100 OAK ST")))
})

test_that("address: missing parts give NA and two unknowns never collide", {
  expect_true(is.na(address_key(row(""))))
  expect_true(is.na(address_key(row(NA))))
  expect_true(is.na(address_key(row("N/A"))))
  expect_true(is.na(address_key(row("SUITE 400"))), info = "designator only is no street")
  expect_true(is.na(address_key(row("1 MAIN ST", city = ""))))
  expect_true(is.na(address_key(row("1 MAIN ST", state = "NAN"))))
})

test_that("street_sans_unit: the one suite stripper, shared by every caller", {
  expect_equal(street_sans_unit(c("100 Flagler St Ste 400", "200 Unity Way #5", NA, "")),
               c("100 FLAGLER ST", "200 UNITY WAY", "", ""))
  for (f in c("build_svi_covariate.R", "R/fetch_npi_geography_fallback.R")) {
    src <- readLines(p(f), warn = FALSE)
    expect_true(any(grepl("<- street_sans_unit$", src)), info = f)
    expect_false(any(grepl("\\\\b\\(ste\\|suite|\\\\b\\(SUITE\\|STE", src)), info = f)
  }
})

# ============================================================== 6. haversine

test_that("haversine: the distance scripts use the package and keep NA as NA", {
  d <- mysterycall::mysterycall_haversine_miles
  expect_equal(d(39.7392, -104.9903, 39.7392, -104.9903), 0)
  expect_equal(round(d(39.7392, -104.9903, 40.0150, -105.2705), 1), 24.2)
  expect_equal(d(40.7128, -74.0060, 34.0522, -118.2437), d(34.0522, -118.2437, 40.7128, -74.0060))
  expect_true(is.na(d(NA, -104.99, 40.01, -105.27)))
  expect_true(is.na(d(39.73, NA, 40.01, -105.27)))
  expect_equal(is.na(d(39.7392, -104.9903, c(40.0150, NA), c(-105.2705, -105))), c(FALSE, TRUE))
  for (f in c("calculate_pair_distances.R", "run_geographic_sensitivity_analysis.R")) {
    src <- readLines(p(f), warn = FALSE)
    expect_true(any(grepl("dist_miles <- mysterycall::mysterycall_haversine_miles", src, fixed = TRUE)), info = f)
    expect_false(any(grepl("geosphere", src, fixed = TRUE)), info = f)
  }
})

test_that("haversine: swapped latitude and longitude is an error, not a distance", {
  d <- mysterycall::mysterycall_haversine_miles
  expect_error(d(-104.9903, 39.7392, 40.0150, -105.2705))
  expect_error(d(39.7392, -104.9903, -105.2705, 40.0150))
  expect_error(d(91, 0, 0, 0))
  expect_error(d(0, 181, 0, 0))
})

test_that("haversine: the matcher's wrapper turns NA into Inf so a missing point is never nearest", {
  h <- fn_from(PSM, "haversine_distance")
  expect_equal(h(39.7392, -104.9903, NA, -105.27), Inf)
  expect_equal(h(NA, NA, NA, NA), Inf)
  expect_equal(round(h(39.7392, -104.9903, 40.0150, -105.2705), 1), 24.2)
  dists <- c(h(39.7, -105, 39.8, -105), h(39.7, -105, NA, NA))
  expect_equal(which.min(dists), 1L)
  expect_false(any(dists < 0))
})

# ============================================================== 7. city/state geocoding

test_that("geocode: manual overrides apply and the package table resolves the rest", {
  g <- geocode_city_state(c("Toms River", "OCEAN", "Denver", "Nowhere Town"),
                          c("NJ", "NJ", "co", "ZZ"))
  expect_equal(g$lat[1:2], c(39.9537, 40.2373))
  expect_equal(g$lon[1:2], c(-74.1979, -74.0304))
  expect_false(is.na(g$lat[3]))
  expect_true(is.na(g$lat[4]) && is.na(g$lon[4]))
  expect_equal(nrow(MANUAL_COORDS), 15L)
  expect_equal(get_coords("Toms River", "NJ"), c(39.9537, -74.1979))
})

test_that("geocode: a missing or literal 'NA' city never inherits the gazetteer's NA-city row", {
  g <- geocode_city_state(c(NA, "NA", "", "  ", "N/A"), rep("NJ", 5))
  expect_true(all(is.na(g$lat)))
  expect_true(all(is.na(g$lon)))
  expect_equal(get_coords(NA, "NJ"), c(NA_real_, NA_real_))
})

test_that("geocode: no script keeps its own gazetteer adapter or override list", {
  for (f in c("build_matched_control_group_psm.R", "calculate_pair_distances.R",
              "run_geographic_sensitivity_analysis.R")) {
    src <- readLines(p(f), warn = FALSE)
    code <- src[!grepl("^\\s*#", src)]
    expect_false(any(grepl("^get_coords <- function", code)), info = f)
    expect_false(any(grepl("manual_coords", code, fixed = TRUE)), info = f)
    expect_false(any(grepl("normalize_gazetteer(", code, fixed = TRUE)), info = f)
  }
})

# ============================================================== 8. transfers

test_that("transfers: codes and labels decode identically; blanks are missing, not censored", {
  dec <- mysterycall::mysterycall_decode_redcap_transfers
  a <- dec(c(1, 2, 3, 4, NA))
  b <- dec(c("No transfers", "One transfer", "Two transfers", "More than two transfers", ""))
  expect_equal(a$transfers, c(0L, 1L, 2L, 3L, NA))
  expect_equal(b$transfers, a$transfers)
  expect_equal(b$transfers_censored, c(FALSE, FALSE, FALSE, TRUE, FALSE))
  expect_equal(dec(factor(c("4", "1")))$transfers, c(3L, 0L))
  expect_equal(dec(" more than two transfers ")$transfers, 3L)
  expect_equal(dec(c("1", "4"))$transfers_censored, c(FALSE, TRUE))
})

test_that("transfers: a column that is already a count is refused, not shifted", {
  dec <- mysterycall::mysterycall_decode_redcap_transfers
  expect_error(dec(0), "1-4")
  expect_error(dec(5), "1-4")
  expect_error(dec(2.5))
  expect_error(dec("three"))
  src <- readLines(p("build_study_database_from_redcap.R"), warn = FALSE)
  expect_true(any(grepl("mysterycall::mysterycall_decode_redcap_transfers(merged$transfers)", src, fixed = TRUE)))
  expect_false(any(grepl("^decode_redcap_transfers <- function",
                         readLines(p("R", "pe_helpers.R"), warn = FALSE))))
})

# ============================================================== 9. SAP and the other gates

test_that("SAP: the lock verifies under mysterycall_sap_hash and an edit is caught at read time", {
  expect_silent(s <- read_sap(p("SAP.lock")))
  rec <- sub(".*= *", "", grep("^# *sha256", readLines(p("SAP.lock"), warn = FALSE), value = TRUE))
  expect_equal(mysterycall::mysterycall_sap_hash(p("SAP.lock")), rec)
  tf <- tempfile(fileext = ".lock"); on.exit(unlink(tf))
  writeLines(sub("^version = ", "version = X", readLines(p("SAP.lock"), warn = FALSE)), tf)
  expect_error(read_sap(tf), "edited after it was frozen")
  expect_error(read_sap(file.path(tempdir(), "no-such.lock")), "No frozen SAP")
})

test_that("safe_pct: delegated rounding, and a non-positive denominator stays NA", {
  src <- readLines(p("R", "fetch_acs_female_insurance.R"), warn = FALSE)
  line <- grep("^safe_pct <- ", src, value = TRUE)
  expect_length(line, 1L)
  safe_pct <- eval(parse(text = line))
  expect_equal(safe_pct(c(1, 0, 5, NA, 3, 2), c(3, 0, 0, 4, NA, -1)),
               c(33.3, NA, NA, NA, NA, NA))
  expect_equal(safe_pct(50, 200), 25)
  expect_match(line, "mufflyaccess::safe_pct_manu", fixed = TRUE)
})
