# Table 1 (R/table1.R): the gatherers, run against a throwaway in-memory DuckDB, and the frame,
# analytic-population and label functions, run on a made-up roster.
# Needs no cohort data and no external drive.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
source(file.path(root, "R", "import_checks.R"))
source(file.path(root, "R", "table1.R"))

# No skip_if_not_installed(): this file is blocking, so a missing duckdb must fail, not skip.
# Each test gets its own database, closed by on.exit() whether the test passes or fails.
with_con <- function(f) {
  con <- DBI::dbConnect(duckdb::duckdb())
  on.exit(DBI::dbDisconnect(con, shutdown = TRUE))
  f(con)
}
npis <- c("1111111111", "2222222222", "3333333333")

test_that("age takes Doximity birth year, then Trilliant, then years in practice + 26", {
  a <- t1_canonical_age(birth_year = c(1976, NA, NA, NA), trilliant_age = c(60, 41, NA, NA),
                        years_in_practice = c(30, 10, 20, NA), ref_year = 2026)
  expect_equal(a$age, c(50, 41, 46, NA))
  expect_equal(a$age_source, c("Doximity year of birth", "Trilliant estimate",
                               "Graduation year + 26", "None"))
})

test_that("Part B: joins a numeric NPI column, leaves non-billers out, pools E/M lines", with_con(function(con) {
  DBI::dbWriteTable(con, "medicare_part_b_2023", data.frame(
    Rndrng_NPI = c(1111111111, 9999999999), Tot_Benes = c(50, 70), Tot_Srvcs = c(100, 10),
    Tot_Sbmtd_Chrg = c(20000, 1), Tot_Mdcr_Alowd_Amt = c(8000, 1), Bene_Avg_Risk_Scre = c(0.8, 1)))
  DBI::dbWriteTable(con, "medicare_part_b_by_service_2023", data.frame(
    Rndrng_NPI = c(1111111111, 1111111111, 1111111111, 2222222222),
    HCPCS_Cd = c("99213", "99214", "58558", "99213"), Tot_Srvcs = c(60, 40, 5, 30)))
  b <- gather_part_b(con, npis)
  one <- b[b$NPI == "1111111111", ]
  expect_equal(one$partb_charge_per_service, 200)
  expect_equal(c(one$em_visits, one$em_high), c(100, 40))        # the procedure line is not a visit
  two <- b[b$NPI == "2222222222", ]
  expect_true(is.na(two$partb_benes))                             # suppressed, not zero
  expect_equal(c(two$em_visits, two$em_high), c(30, 0))           # visits but no level 4-5 line
  expect_false("3333333333" %in% b$NPI)
  expect_false("9999999999" %in% b$NPI)                           # not on the NPI list
}))

test_that("hospitals: one row per clinician, for-profit outranks non-profit", with_con(function(con) {
  DBI::dbWriteTable(con, "hosp_afl_2023_12", data.frame(
    npi = c("1111111111", "1111111111", "2222222222", "2222222222"),
    ccn = c("A", "B", "B", "B"), facility_type = c("Hospital", "Hospital", "Hospital", "Home health agency")))
  DBI::dbWriteTable(con, "cms_hospital_info", data.frame(
    facility_id = c("A", "B"), hospital_overall_rating = c("2", "4"),
    hospital_ownership = c("Proprietary", "Voluntary non-profit - Private")))
  h <- gather_hospitals(con, npis)
  expect_false(anyDuplicated(h$NPI) > 0)
  expect_equal(h$hosp_n[h$NPI == "1111111111"], 2)
  expect_equal(h$hosp_ownership[h$NPI == "1111111111"], "For-profit")
  expect_equal(h$hosp_star_rating[h$NPI == "1111111111"], 3)
  expect_equal(h$hosp_n[h$NPI == "2222222222"], 1)               # the home health row is not a hospital
  expect_equal(h$hosp_ownership[h$NPI == "2222222222"], "Non-profit")
}))

test_that("the connection is closed even when the code using it fails", {
  leaked <- NULL
  expect_error(with_con(function(con) { leaked <<- con; stop("boom") }), "boom")
  expect_false(DBI::dbIsValid(leaked))
})

# ---- the frame: two pairs, four clinicians, the second pair with an ineligible member

roster <- data.frame(check.names = FALSE,
  NPI = c("1", "2", "3", "4"), PE_or_Not = c("PE", "Non-PE", "PE", "Non-PE"),
  `Matched Pair ID` = c("a", "a", "b", "b"), Eligible = c(TRUE, TRUE, FALSE, TRUE),
  State = "NJ", Credentials = c("MD", "DO", "CNM", NA), Subspecialty_Taxonomy = "Generalist",
  Phone_Verification_Status = "Verified", Max_Staff_Count = c(2, 4, NA, 6),
  Platform = c("Axia Women's Health", NA, "Axia Women's Health / Sub", NA))
for (v in c("Mean_Annual_Churn", "PE_Concentration_15mi", "CDC_SVI_real", "Tract_Pct_Female_Private",
            "Tract_Pct_Female_Medicaid", "Tract_Pct_Female_Medicare", "Tract_Pct_Female_Uninsured",
            "County_OBGYN_Count", "County_Medicaid_Enrollment", "County_Medicare_Enrollment",
            "Medicaid_Fee_Index")) roster[[v]] <- 0.5
db <- data.frame(check.names = FALSE, NPI = roster$NPI, Gender = "Female",
  `Years in Practice` = c("10", "20", NA, "30"), `US vs. IMG` = "US", `Open Payments Years` = "3",
  `ACOG District` = c("3", "3", NA, "3"), `Practice Setting` = "Private Practice",
  Telehealth = c("Y", "N", NA, "N"), `Medicare Assignment` = "Y", `Medical School` = "X",
  `PE Owner` = c("Fund (80% stake)", NA, "Axia Women's Health / Sub", NA))
org <- data.frame(npi = roster$NPI, dac_national_clinicians = "5", dac_local_clinicians = "2")
cov <- data.frame(NPI = roster$NPI, dox_birth_year = c(1976, NA, NA, NA), tr_age = c(60, 41, NA, NA),
  tr_grad_year = c(NA, NA, 2006, NA), tr_school = NA_character_, op_years = 1, op_payments = c(0, 2, 0, 1),
  op_ownership = FALSE, medicaid_roster = c(TRUE, FALSE, FALSE, FALSE), hosp_n = c(0, 1, 2, 0),
  partb_billed = TRUE, dac_telehealth = NA_character_, dac_assignment = NA_character_)
for (v in c("op_dollars", "licence_states", "hosp_star_rating", "partd_claims", "partd_drug_cost",
            "partd_benes", "tr_practice_sites", "panel_median_age", "panel_pct_female",
            "panel_pct_20_44", "panel_pct_65_plus", "partb_benes", "partb_services",
            "partb_charge_per_service", "partb_allowed_per_service", "partb_hcc_risk", "em_visits",
            "em_high")) cov[[v]] <- 1
cov$hosp_ownership <- "Non-profit"
frame <- function(r = roster) suppressMessages(table1_frame(r, db, org, cov))

test_that("the frame is one row per clinician, with the roster's arms", {
  d <- frame()
  expect_equal(d$NPI, roster$NPI)
  expect_equal(as.character(d$ownership), c("Private equity", "Private practice")[1 + (roster$PE_or_Not == "Non-PE")])
  expect_equal(d$age, c(50, 41, NA, 56))                  # birth year, Trilliant, years + 26, none
  expect_equal(d$years, c(10, 20, 20, 30))                # the gap filled from graduation year
  expect_equal(d$credential, c("MD", "DO", "DO", "MD"))   # the table's stated recode
  # a row holding the platform's name as its owner takes the platform's owner; controls have none
  expect_equal(d$pe_owner, rep(c("Fund (Axia Women's Health)", "None (private practice)"), 2))
  expect_equal(d$telehealth, c("Yes", "No", "Not recorded", "No"))   # missing is a level, not dropped
  expect_equal(as.character(d$acog_district[3]), "District III")     # read off the state
  expect_true(is.na(d$staff[3]))                          # a missing number stays missing
})

test_that("a clinician listed twice, or a pair that is not one of each arm, is refused", {
  expect_error(frame(rbind(roster, roster[1, ])), "each clinician once")
  bad <- roster; bad$PE_or_Not[2] <- "PE"
  expect_error(frame(bad), "one PE and one Non-PE")
})

test_that("the analytic population keeps only pairs with both members eligible", {
  a <- table1_analytic(frame())
  expect_equal(a$NPI, c("1", "2"))                        # clinician 4 is eligible; its pair is not
  expect_equal(as.vector(table(a$ownership)), c(1L, 1L))
})

test_that("a continuous row with missing values states how many clinicians it rests on", {
  l <- table1_n_labels(frame(), table1_labels())
  expect_equal(unname(l["staff"]),
               "Peak OB/GYN staff at address, 2013-2024 (n = 1 private equity, 2 private practice)")
  expect_equal(l["years"], table1_labels()["years"])      # nothing missing, label untouched
  expect_equal(names(l), names(table1_labels()))
})

test_that("every labelled row is a column of the frame", {
  expect_true(all(names(table1_labels()) %in% names(frame())))
})
