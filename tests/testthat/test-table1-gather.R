# The Table 1 gatherers (R/table1.R), run against a throwaway in-memory DuckDB.
# Needs no cohort data and no external drive.

root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
source(file.path(root, "R", "table1.R"))
testthat::skip_if_not_installed("duckdb")

con <- DBI::dbConnect(duckdb::duckdb())
withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), testthat::teardown_env())
npis <- c("1111111111", "2222222222", "3333333333")

test_that("age takes Doximity birth year, then Trilliant, then years in practice + 26", {
  a <- t1_canonical_age(birth_year = c(1976, NA, NA, NA), trilliant_age = c(60, 41, NA, NA),
                        years_in_practice = c(30, 10, 20, NA), ref_year = 2026)
  expect_equal(a$age, c(50, 41, 46, NA))
  expect_equal(a$age_source, c("Doximity year of birth", "Trilliant estimate",
                               "Graduation year + 26", "None"))
})

test_that("Part B: joins a numeric NPI column, leaves non-billers out, pools E/M lines", {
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
})

test_that("hospitals: one row per clinician, for-profit outranks non-profit", {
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
})
