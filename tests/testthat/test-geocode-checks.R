# The linkage checks in R/geocode_checks.R, and the contracts that keep them in force.
#
# What these prevent. On 2026-12-12 the census tract recorded for 237 of 400 fielded clinicians
# was in a different state from the clinician's address: a saved geocoder output from an
# earlier ordering of the roster had been joined back by row number. Two distance columns
# (HQ_Distance_Miles, PE_Concentration_15mi) had been computed from coordinates that belonged
# to other clinicians. Nothing failed, because nothing asked whether a value belonged to the
# row it sat on. Needs no cohort data and no network.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
source(file.path(root, "R", "geocode_checks.R"))

addr <- data.frame(id = 1:4, street = c("1 Main St", "22 Oak Ave", "333 Pine Rd", "4 Elm Ct"),
                   city = c("Newark", "Miami", "Detroit", "Austin"), state = c("NJ", "FL", "MI", "TX"),
                   zip = c("07102", "33101", "48201", "78701"), stringsAsFactors = FALSE)
echo <- paste(addr$street, addr$city, addr$state, addr$zip, sep = ", ")
prefix <- c(NJ = "34", FL = "12", MI = "26", TX = "48")

# ---------------------------------------------------------------- the saved-output check

test_that("output produced from these addresses is accepted, in any row order", {
  expect_true(check_geocode_echo(addr$id, echo, addr))
  o <- c(3, 1, 4, 2)                                    # the geocoder does not return rows in order
  expect_true(check_geocode_echo(addr$id[o], echo[o], addr))
  expect_true(check_geocode_echo(as.character(addr$id), toupper(echo), addr))   # ids arrive as text
})

test_that("output from another ordering of the roster is refused", {
  # The defect itself: same addresses, same ids 1..n, but each id now names a different clinician.
  expect_error(check_geocode_echo(addr$id, echo[c(2, 1, 3, 4)], addr), "not produced from the current addresses")
  expect_error(check_geocode_echo(addr$id, rev(echo), addr), "not produced from the current addresses")
})

test_that("output for a different roster is refused", {
  expect_error(check_geocode_echo(addr$id[1:3], echo[1:3], addr), "not produced")        # a shorter sheet
  expect_error(check_geocode_echo(c(1, 2, 3, 9), echo, addr), "not produced")            # an id not on it
  moved <- addr; moved$street[2] <- "99 New St"
  expect_error(check_geocode_echo(addr$id, echo, moved), "not produced")                 # one address changed
  rezip <- addr; rezip$zip[1] <- "70102"
  expect_error(check_geocode_echo(addr$id, echo, rezip), "not produced")                 # one ZIP changed
})

# ---------------------------------------------------------------- the tract-state check

test_that("a tract in its address's state passes, and an unplaced address is not an error", {
  expect_true(check_tract_state(c("34013000100", "12086000100", NA, "48453000100"), addr$state, prefix))
})

test_that("a tract in another state is refused, naming the row", {
  expect_error(check_tract_state(c("34013000100", "26163000100", NA, NA), addr$state, prefix),
               "1 address\\(es\\) were placed in a tract outside their own state; first: row 2, FL -> 26163000100")
  # every row shifted by one, as a mis-joined output produces
  expect_error(check_tract_state(c("12086000100", "26163000100", "48453000100", "34013000100"),
                                 addr$state, prefix), "4 address")
})

# ---------------------------------------------------------------- ZIP repair

test_that("a ZIP that lost its leading zeros is restored before it is cut to five digits", {
  expect_equal(zip5(c("07102", "7102", "501", "33101")), c("07102", "07102", "00501", "33101"))
  expect_equal(zip5(c("07032-3101", "070323101", "70323101")), rep("07032", 3))   # ZIP+4, zero lost
  expect_equal(zip5(c("331011234", "33101-1234")), rep("33101", 2))
  expect_equal(zip5(c(NA, "", "N/A")), c("", "", ""))
})

# ---------------------------------------------------------------- contracts on the code

script <- readLines(file.path(root, "build_svi_covariate.R"), warn = FALSE)
swap <- function(src, from, to) {       # a deliberate defect; fails loudly if the line has moved
  i <- which(src == from); stopifnot(length(i) == 1L); append(src[-i], to, after = i - 1L)
}
ECHO  <- "check_geocode_echo(geo$id, geo[[2]], addr)"
STATE <- "check_tract_state(geo$tract_fips, addr$state, state_prefix)"
WRITE <- "write.csv(sheet, SHEET, row.names = FALSE, na = \"\")"

test_that("the tract script checks the saved output before using it and tract states before writing", {
  expect_identical(tract_script_violations(script), character(0))
})

test_that("saboteur: removing or misplacing a check is detected", {
  # Each of these was applied to the real script by hand on 2026-12-12 and left the first
  # version of this test green, because it matched a name in a comment. They are kept here so
  # the contract is proven against the defects, not only against the intact script.
  expect_match(tract_script_violations(swap(script, ECHO, character(0))), "before check_geocode_echo")
  expect_match(tract_script_violations(swap(script, ECHO, paste("#", ECHO))), "before check_geocode_echo")
  moved <- swap(swap(script, STATE, character(0)), WRITE, c(WRITE, STATE))
  expect_match(tract_script_violations(moved), "written before check_tract_state")
  fallback <- c(script, 'LAT <- col_ci(db, "latitude")')
  expect_match(tract_script_violations(fallback), "stored-coordinate fallback")
})

test_that("no table, analysis or manuscript code reads a column the manifest marks unreliable", {
  man <- utils::read.csv(file.path(root, "analysis_manifest.csv"), colClasses = "character")
  bad <- man$column[grepl("^Unreliable", man$notes)]
  expect_true("HQ_Distance_Miles" %in% bad, info = "must stay marked until it is recomputed")
  for (f in c("R/table1.R", "make_table1.R", "primary_analysis.Rmd", "dry_run_analysis.R",
              "build_study_database_from_redcap.R", "manuscript/private_equity_manuscript.qmd"))
    expect_identical(columns_read(readLines(file.path(root, f), warn = FALSE), bad), character(0),
                     info = f)
})

test_that("saboteur: code that reads an unreliable column is detected, a comment is not", {
  code <- c("x <- 1", "    hq = num(HQ_Distance_Miles),")
  expect_identical(columns_read(code, c("HQ_Distance_Miles", "Other")), "HQ_Distance_Miles")
  expect_identical(columns_read("# HQ_Distance_Miles is unreliable", "HQ_Distance_Miles"), character(0))
})

# ---------------------------------------------------------------- the roster, on made-up data
#
# The same function runs on the real roster in test-svi-provenance.R, which needs the cohort
# and so cannot run in CI. Here it runs on four pairs with made-up tracts.

good <- data.frame(check.names = FALSE, stringsAsFactors = FALSE,
  State = rep(c("NJ", "FL", "MI", "TX"), each = 2), `Matched Pair ID` = rep(c("a", "b", "c", "d"), each = 2),
  SVI_tract_fips = c("34013000100", "34013000200", "12086000100", "12086000200",
                     "26163000100", "26163000200", "48453000100", ""),
  SVI_geocode_via = c(rep("address (batch)", 6), "address (retry, suite stripped)",
                      "ZCTA area-weighted (address unplaceable)"))
good$County_FIPS <- substr(good$SVI_tract_fips, 1, 5)
ruca <- good$SVI_tract_fips[nzchar(good$SVI_tract_fips)]

test_that("a roster whose values sit on the right rows has no problems", {
  expect_identical(roster_linkage_problems(good, ruca), character(0))
})

test_that("saboteur: tracts shifted onto other clinicians are detected", {
  # The defect itself: every value is real, but belongs to another row.
  shifted <- good; shifted$SVI_tract_fips <- good$SVI_tract_fips[c(3, 1, 5, 2, 7, 4, 8, 6)]
  shifted$County_FIPS <- substr(shifted$SVI_tract_fips, 1, 5)
  p <- roster_linkage_problems(shifted, ruca)
  expect_true(any(grepl("tracts lie in the clinician's state", p)))
  expect_true(any(grepl("matched pairs have both tracts in one state", p)))
})

test_that("saboteur: a stale county, a stale rural-urban extract and an unknown method are each detected", {
  county <- good; county$County_FIPS[1] <- "12086"
  expect_match(roster_linkage_problems(county, ruca), "County_FIPS is not the first five digits")
  expect_match(roster_linkage_problems(good, ruca[-1]), "rural-urban extract")
  expect_match(roster_linkage_problems(good, c(ruca, "01001000100")), "rural-urban extract")
  method <- good; method$SVI_geocode_via[2] <- "stored coordinate"
  expect_match(roster_linkage_problems(method, ruca), "unknown linkage method: stored coordinate")
  lost <- good; lost$SVI_tract_fips[1] <- ""; lost$County_FIPS[1] <- ""
  expect_true(any(grepl("address-level but has no tract", roster_linkage_problems(lost, ruca[-1]))))
})

# ---------------------------------------------------------------- precision of a geocode

test_that("only a match to the address itself counts as address-level", {
  expect_equal(geocode_precision(c("PointAddress", "Subaddress", "StreetAddress", "Postal", "PostalExt",
                                   "Locality", "StreetName", "POI", NA)),
               c("rooftop", "rooftop", "street interpolation", "ZIP centroid", "ZIP centroid",
                 "city centroid", rep("other (street name, intersection or place)", 2), "none"))
  ok <- function(precision = "rooftop", score = 98, s_in = "NJ", s_out = "NJ", h_in = "22", h_out = "22")
    geocode_address_level(precision, score, s_in, s_out, h_in, h_out)
  expect_true(ok()); expect_true(ok(precision = "street interpolation")); expect_true(ok(score = 90))
  expect_false(ok(precision = "ZIP centroid"))      # a centroid never assigns a tract
  expect_false(ok(precision = "city centroid"))
  expect_false(ok(precision = "other (street name, intersection or place)"))
  expect_false(ok(score = 89.9)); expect_false(ok(score = NA))
  expect_false(ok(s_out = "PA")); expect_false(ok(s_out = NA))        # another state
  expect_false(ok(h_out = "24")); expect_false(ok(h_in = "")); expect_false(ok(h_out = NA))
  expect_equal(house_number(c("1240 S Lapeer Rd", "One Main St", " 22 Oak Ave", "")), c("1240", "", "22", ""))
})

# ---------------------------------------------------------------- PE concentration

test_that("the count is distinct roster clinicians within the radius, excluding the clinician", {
  # One degree of latitude is 69.1 miles at radius 3,959, so 0.2 degrees is 13.8 miles and
  # 0.22 degrees is 15.2: one inside the radius, one just outside.
  index <- data.frame(NPI = c("A", "B", "C"), lat = c(40, 40, NA), lon = c(-75, -75, -75), stringsAsFactors = FALSE)
  targets <- data.frame(stringsAsFactors = FALSE,
    NPI = c("A", "T1", "T1", "T2", "T3", "T4", ""),
    lat = c(40, 40.2, 40.2, 40.22, 40.1, NA, 40),
    lon = -75)
  n <- pe_concentration(index, targets)
  expect_equal(n[1], 2L)        # T1 once although listed twice, T3; not A itself, not T2 (outside)
  expect_equal(n[2], 3L)        # B is not on the roster, so A counts for B
  expect_true(is.na(n[3]))      # no coordinate is missing, not zero
  expect_equal(pe_concentration(index, targets, radius = 16)[1], 3L)   # T2 comes inside
  expect_equal(pe_concentration(index[1, ], targets[1, ]), 0L)         # only oneself nearby
  d <- mysterycall::mysterycall_haversine_miles(40, -75, 40.2, -75)
  expect_equal(pe_concentration(index[1, ], targets[2, ], radius = d), 1L)   # exactly at the radius counts
  expect_equal(d, 0.2 * pi / 180 * 3959, tolerance = 1e-6)             # miles, on a 3,959-mile sphere
})
