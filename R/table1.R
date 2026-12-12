# Table 1 (physician characteristics, private equity vs. private practice): the functions that
# gather each external variable, assemble them, and build the table.
#
#   t1_connect()                    read-only connection to the warehouse on the external drive
#   gather_<source>(con, npis)      one data frame per source, keyed by NPI, only NPIs it found
#   gather_table1_covariates()      every source joined onto the NPI list, one row per NPI
#   table1_frame()                  roster + matching database + covariates -> analysis columns
#   table1_analytic()               the plan's analytic population: pairs with both members eligible
#   table1_labels(), make_table1()  row labels, and the table itself via mysterycall_table1()
#
# The unit is the clinician: one row per NPI throughout, never one row per call.
#
# Baseline characteristics only: nothing here reads outcome data.
# Callers: build_table1_covariates.R (gather, needs the drive) and make_table1.R (table, does not).

suppressMessages({library(DBI); library(dplyr)})

T1_DRIVE     <- "/Volumes/MufflySamsung"
T1_REF_YEAR  <- 2026   # year the calls were made; age and years in practice are as of this year
T1_TRILLIANT <- "hpt_prices/trilliant/20260721/lake/data/main/directory_provider/*.parquet"

# ---------------------------------------------------------------------------- connection

# shortcut: connects directly because researchpaths is not installed here; switch to
# pe_nber_warehouse() (R/pe_warehouse.R) once it is. read_only cannot create a database.
t1_connect <- function(path = Sys.getenv("PE_NBER_DUCKDB",
                                         file.path(T1_DRIVE, "DuckDB/nber_my_duckdb.duckdb"))) {
  if (!file.exists(path)) stop("Warehouse not found at ", path, "; is the external drive mounted?",
                               call. = FALSE)
  DBI::dbConnect(duckdb::duckdb(), path, read_only = TRUE)
}

# Every gatherer joins a source to the NPI list on a numeric key, because sources store NPI
# variously as text, integer and zero-padded text. In the SQL, {on:x.col} stands for that join
# condition on column x.col; the NPI list is the table t1_npis.
.t1_query <- function(con, npis, sql, ...) {
  duckdb::duckdb_register(con, "t1_npis", data.frame(npi = as.character(npis)), overwrite = TRUE)
  sql <- gsub("\\{on:([^}]+)\\}", "TRY_CAST(\\1 AS BIGINT) = CAST(t1_npis.npi AS BIGINT)",
              sprintf(sql, ...))
  out <- DBI::dbGetQuery(con, sql)
  out$NPI <- as.character(out$NPI)
  out
}

# ---------------------------------------------------------------------------- gatherers

# Trilliant provider directory (snapshot 2026-06-25): estimated age, medical school, graduation
# year, practice sites, patient panel mix. Trilliant's age is graduation year + 26 for the
# median clinician, so it is not independent of years in practice.
gather_trilliant <- function(con, npis, glob = file.path(Sys.getenv("TRILLIANT_LAKE_ROOT", T1_DRIVE),
                                                         T1_TRILLIANT)) {
  if (!length(Sys.glob(glob))) stop("Trilliant provider directory not found at ", glob, call. = FALSE)
  .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, provider_estimated_age AS tr_age,
           provider_medical_school_name AS tr_school,
           provider_medical_school_graduation_year AS tr_grad_year,
           provider_practices_total AS tr_practice_sites, panel_median_age,
           100 * panel_percent_female AS panel_pct_female,
           100 * panel_percent_age_20_44 AS panel_pct_20_44,
           100 * (panel_percent_age_65_84 + panel_percent_age_85_plus) AS panel_pct_65_plus
    FROM t1_npis JOIN read_parquet('%s') t ON {on:t.provider_npi}", glob)
}

# Doximity 2024: year of birth, the canonical source for age.
gather_doximity <- function(con, npis) {
  .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, d.year_of_birth AS dox_birth_year
    FROM t1_npis JOIN doximity_2024_medical_school d ON {on:d.NPI}")
}

# CMS Doctors and Clinicians: telehealth flag and Medicare assignment. The newest table that
# lists a clinician wins. The file's column names carry trailing tabs, so they are looked up.
gather_cms_directory <- function(con, npis, tables = c("physician_compare_2025_Q2",
                                                       "physician_compare_2024_Q2")) {
  one <- function(tbl) {
    cols <- DBI::dbGetQuery(con, sprintf("DESCRIBE %s", tbl))$column_name
    tele <- cols[startsWith(cols, "Telehlth")]
    stopifnot(length(tele) == 1)
    # Several rows per clinician (one per location); telehealth at any of them counts.
    .t1_query(con, npis, "
      SELECT t1_npis.npi AS NPI,
             CASE WHEN MAX(CASE WHEN TRIM(\"%s\") = 'Y' THEN 1 ELSE 0 END) = 1 THEN 'Y' ELSE 'N' END AS dac_telehealth,
             MIN(TRIM(ind_assgn)) AS dac_assignment
      FROM t1_npis JOIN %s p ON {on:p.NPI} GROUP BY 1", tele, tbl)
  }
  out <- NULL
  for (tbl in tables) { x <- one(tbl); out <- rbind(out, x[!x$NPI %in% out$NPI, ]) }
  out
}

# Open Payments: years with any payment (the table the matching pipeline used; it reproduces the
# existing values exactly), general payments in one year, and ownership interests 2016-2022.
gather_open_payments <- function(con, npis, year = 2023) {
  years <- .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, o.years_with_payments AS op_years
    FROM t1_npis JOIN credentials.open_payments_activity o ON {on:o.npi}")
  general <- .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, COUNT(*) AS op_payments, SUM(payment_amount) AS op_dollars
    FROM t1_npis JOIN open_payments_%d_standardized o ON {on:o.npi_char} GROUP BY 1", year)
  owners <- unique(unlist(lapply(2016:2022, function(y) .t1_query(con, npis, "
    SELECT DISTINCT t1_npis.npi AS NPI
    FROM t1_npis JOIN OP_DTL_OWNRSHP_PGYR%d_P01182024 o ON {on:o.Physician_NPI}", y)$NPI)))
  full_join(years, general, by = "NPI") %>%
    full_join(data.frame(NPI = as.character(owners), op_ownership = rep(TRUE, length(owners))),
              by = "NPI")
}

# Medicare Part B (fee-for-service only): annual beneficiaries, services, charge and allowed
# amount per service, patient risk score, and office E/M visits with the level 4-5 count.
# A clinician absent from the file billed for fewer than 11 beneficiaries.
gather_part_b <- function(con, npis, year = 2023) {
  provider <- .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, Tot_Benes AS partb_benes, Tot_Srvcs AS partb_services,
           Tot_Sbmtd_Chrg / Tot_Srvcs     AS partb_charge_per_service,
           Tot_Mdcr_Alowd_Amt / Tot_Srvcs AS partb_allowed_per_service,
           Bene_Avg_Risk_Scre             AS partb_hcc_risk
    FROM t1_npis JOIN medicare_part_b_%d p ON {on:p.Rndrng_NPI}", year)
  # Lines under 11 beneficiaries are suppressed, so per-clinician shares are unreliable; the
  # table pools em_high over em_visits instead.
  em <- .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, SUM(Tot_Srvcs) AS em_visits,
           COALESCE(SUM(CASE WHEN HCPCS_Cd IN ('99204','99205','99214','99215') THEN Tot_Srvcs END), 0) AS em_high
    FROM t1_npis JOIN medicare_part_b_by_service_%d s ON {on:s.Rndrng_NPI}
    WHERE HCPCS_Cd BETWEEN '99202' AND '99205' OR HCPCS_Cd BETWEEN '99211' AND '99215'
    GROUP BY 1", year)
  full_join(provider, em, by = "NPI")
}

# Medicare Part D prescribers: claims, drug cost, beneficiaries. Absent = under 11 claims.
gather_part_d <- function(con, npis, year = 2023) {
  .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, Tot_Clms AS partd_claims, Tot_Drug_Cst AS partd_drug_cost,
           Tot_Benes AS partd_benes
    FROM t1_npis JOIN medicare_part_d_%d d ON {on:d.PRSCRBR_NPI}", year)
}

# CMS facility affiliations joined to CMS hospital info: number of hospitals, mean star rating,
# and one ownership label per clinician (for-profit if any affiliated hospital is, else
# government if any is, else non-profit).
gather_hospitals <- function(con, npis, table = "hosp_afl_2023_12") {
  .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, COUNT(DISTINCT h.ccn) AS hosp_n,
           AVG(TRY_CAST(i.hospital_overall_rating AS DOUBLE)) AS hosp_star_rating,
           CASE WHEN MAX(CASE WHEN i.hospital_ownership = 'Proprietary' THEN 1 ELSE 0 END) = 1 THEN 'For-profit'
                WHEN MAX(CASE WHEN i.hospital_ownership LIKE 'Government%%' THEN 1 ELSE 0 END) = 1 THEN 'Government'
                WHEN MAX(CASE WHEN i.hospital_ownership LIKE 'Voluntary%%' THEN 1 ELSE 0 END) = 1 THEN 'Non-profit'
           END AS hosp_ownership
    FROM t1_npis JOIN %s h ON {on:h.npi}
    LEFT JOIN cms_hospital_info i ON i.facility_id = h.ccn
    WHERE h.facility_type = 'Hospital' GROUP BY 1", table)
}

# NPPES licence panel: states in which a licence has ever been listed (not current licences).
gather_licences <- function(con, npis) {
  .t1_query(con, npis, "
    SELECT t1_npis.npi AS NPI, COUNT(DISTINCT p.state) AS licence_states
    FROM t1_npis JOIN staging.nppes_license_panel p ON {on:p.npi}
    WHERE p.state IS NOT NULL GROUP BY 1")
}

# State Medicaid provider rosters and acceptance evidence. Rosters exist for some states only
# and are thin outside NJ and NY, so absence is "not listed", never "not enrolled". Pairs are
# matched within state, so the two arms face the same coverage.
gather_medicaid_roster <- function(con, npis) {
  .t1_query(con, npis, "
    SELECT DISTINCT t1_npis.npi AS NPI, TRUE AS medicaid_roster
    FROM t1_npis JOIN state_medicaid_providers p ON {on:p.npi}
    UNION
    SELECT DISTINCT t1_npis.npi, TRUE
    FROM t1_npis JOIN medicaid_acceptance_evidence e ON {on:e.npi} WHERE e.medicaid_enrolled")
}

# ---------------------------------------------------------------------------- assembly

#' Every source joined onto the NPI list: exactly one row per NPI, in the order given.
#' A source that returns two rows for one NPI is an error, not a silent row multiplication.
gather_table1_covariates <- function(npis, con = t1_connect()) {
  npis <- as.character(npis)
  stopifnot("NPIs must be unique" = !anyDuplicated(npis))
  sources <- list(
    trilliant = gather_trilliant(con, npis),   doximity = gather_doximity(con, npis),
    cms_directory = gather_cms_directory(con, npis),
    open_payments = gather_open_payments(con, npis),
    part_b = gather_part_b(con, npis),         part_d = gather_part_d(con, npis),
    hospitals = gather_hospitals(con, npis),   licences = gather_licences(con, npis),
    medicaid = gather_medicaid_roster(con, npis))
  out <- data.frame(NPI = npis)
  for (nm in names(sources)) {
    x <- sources[[nm]]
    if (anyDuplicated(x$NPI)) stop("Source '", nm, "' returned more than one row per NPI", call. = FALSE)
    out <- left_join(out, x, by = "NPI")
    message(sprintf("  %-14s %d of %d clinicians", nm, nrow(x), length(npis)))
  }
  # Where a source lists every event, no row means none. Elsewhere absence stays missing:
  # Part B and Part D suppress small counts, and the licence panel is incomplete.
  out %>% mutate(
    op_years        = coalesce(op_years, 0),      # the rule build_matched_control_group_psm.R uses
    op_payments     = coalesce(op_payments, 0),
    op_dollars      = coalesce(op_dollars, 0),
    op_ownership    = coalesce(op_ownership, FALSE),
    hosp_n          = coalesce(hosp_n, 0),
    medicaid_roster = coalesce(medicaid_roster, FALSE),
    partb_billed    = !is.na(partb_benes))
}

#' One age per clinician. Doximity's year of birth is canonical; then Trilliant's estimate; then
#' years in practice + 26 (Trilliant's own rule, and its median gap to graduation year).
t1_canonical_age <- function(birth_year, trilliant_age, years_in_practice, ref_year = T1_REF_YEAR) {
  data.frame(
    age = coalesce(ref_year - birth_year, trilliant_age, years_in_practice + 26),
    age_source = case_when(!is.na(birth_year) ~ "Doximity year of birth",
                           !is.na(trilliant_age) ~ "Trilliant estimate",
                           !is.na(years_in_practice) ~ "Graduation year + 26",
                           TRUE ~ "None"))
}

#' The analysis frame behind Table 1: one row per fielded clinician, one column per table row.
#' @param roster the fielded calling sheet (arm, credential, eligibility, practice covariates)
#' @param db the matching-run database (pe_obgyn_study_database_with_churn.csv), all character
#' @param org comparator adjudication (organisation size)
#' @param cov gather_table1_covariates() output
table1_frame <- function(roster, db, org, cov) {
  num <- function(x) suppressWarnings(as.numeric(x))
  nr  <- function(x) coalesce(as.character(x), "Not recorded")
  stopifnot("the roster must hold each clinician once" = !anyDuplicated(roster$NPI),
            "every matched pair is one PE and one Non-PE clinician" =
              all(tapply(roster$PE_or_Not, roster$`Matched Pair ID`,
                         function(x) length(x) == 2 && setequal(x, c("PE", "Non-PE")))))
  db <- db %>% filter(NPI %in% roster$NPI) %>%
    select(NPI, Gender, `Years in Practice`, `US vs. IMG`, `Open Payments Years`, `ACOG District`,
           `Practice Setting`, Telehealth, `Medicare Assignment`, `Medical School`, `PE Owner`)
  org <- org %>% filter(npi %in% roster$NPI) %>%
    select(NPI = npi, dac_national_clinicians, dac_local_clinicians)
  # ACOG district follows from the state, so a missing district is read off the other
  # clinicians in the same state. The most common district is used: for nine clinicians the
  # database took the district from an NPPES state that differs from the state they were called in.
  state_district <- db %>% inner_join(roster %>% select(NPI, State), by = "NPI") %>%
    filter(!is.na(`ACOG District`)) %>% count(State, district_from_state = `ACOG District`) %>%
    group_by(State) %>% slice_max(n, n = 1, with_ties = FALSE) %>% ungroup() %>% select(-n)

  # One owner per platform: the most common `PE Owner` among its clinicians. A few rows carry
  # the platform's own name in `PE Owner`, and a sub-brand ("X / Y") belongs to platform X.
  platform_key <- function(x) sub(" / .*", "", x)
  platform_owner <- db %>% inner_join(roster %>% select(NPI, Platform), by = "NPI") %>%
    filter(!is.na(`PE Owner`), !is.na(Platform), platform_key(`PE Owner`) != platform_key(Platform)) %>%
    count(platform = platform_key(Platform), owner = sub(" \\(.*", "", `PE Owner`)) %>%
    group_by(platform) %>% slice_max(n, n = 1, with_ties = FALSE) %>% ungroup() %>% select(-n)

  d <- roster %>% mutate(platform = platform_key(Platform)) %>% left_join(platform_owner, by = "platform") %>%
    checked_left_join(db,  by = "NPI", label = "Table 1: roster x matching-run database (NPI)", require_all = TRUE) %>%
    checked_left_join(org, by = "NPI", label = "Table 1: roster x comparator adjudication (NPI)", require_all = TRUE) %>%
    checked_left_join(cov, by = "NPI", label = "Table 1: roster x gathered covariates (NPI)", require_all = TRUE) %>%
    left_join(state_district, by = "State")
  canon <- t1_canonical_age(d$dox_birth_year, d$tr_age, num(d$`Years in Practice`))

  out <- d %>% transmute(
    NPI, Eligible, pair = `Matched Pair ID`,
    ownership     = factor(PE_or_Not, c("PE", "Non-PE"), c("Private equity", "Private practice")),
    # Recoded for this table at the PI's instruction (2026-12-11); the roster file is unchanged.
    # The one CNM is counted as DO and the four unrecorded credentials as MD. NPPES lists the
    # CNM as a midwife. All five are ineligible, so only the fielded table is affected.
    pe_owner      = case_when(PE_or_Not != "PE" ~ "None (private practice)",
                              is.na(owner) ~ "Not recorded",
                              TRUE ~ paste0(owner, " (", platform, ")")),
    credential    = case_when(Credentials == "CNM" ~ "DO", is.na(Credentials) ~ "MD",
                              TRUE ~ Credentials),
    gender        = Gender,
    age           = canon$age, age_source = canon$age_source, age_trilliant = tr_age,
    # Gaps filled from Trilliant's graduation year, on the database's own definition.
    years         = coalesce(num(`Years in Practice`), T1_REF_YEAR - tr_grad_year),
    # The database labels a school the CMS directory lists as "Other" as US/Canada. "Other"
    # means not on CMS's list, which includes international schools, so it gets its own level.
    # shortcut: a named Trilliant school is taken as US; all 21 used were checked by eye on
    # 2026-12-11 against this frozen snapshot. Recheck if the snapshot changes.
    training      = case_when(
      `Medical School` == "Other" | (is.na(`Medical School`) & tr_school == "Other") ~ "School listed as Other",
      `US vs. IMG` == "IMG" ~ "International school",
      !is.na(`US vs. IMG`) | !is.na(tr_school) ~ "US or Canadian school",
      TRUE ~ "Not recorded"),
    subspecialty  = Subspecialty_Taxonomy,
    open_payments = coalesce(num(`Open Payments Years`), op_years),
    op_any        = ifelse(op_payments > 0, "Yes", "No"),
    op_payments, op_dollars,
    op_ownership  = ifelse(op_ownership, "Yes", "No"),
    licence_states,
    medicaid_roster = ifelse(medicaid_roster, "Listed", "Not listed"),
    hosp_any      = ifelse(hosp_n > 0, "Yes", "No"),
    hosp_n        = ifelse(hosp_n > 0, hosp_n, NA),   # count among those with any
    hosp_ownership, hosp_star_rating,
    partd_claims, partd_drug_cost, partd_benes,
    setting       = nr(`Practice Setting`),
    telehealth    = nr(recode(coalesce(Telehealth, dac_telehealth), Y = "Yes", N = "No")),
    medicare      = nr(recode(coalesce(`Medicare Assignment`, dac_assignment),
                              Y = "Accepts assignment", M = "May accept")),
    practice_sites = tr_practice_sites,
    panel_median_age, panel_pct_female, panel_pct_20_44, panel_pct_65_plus,
    phone_verify  = Phone_Verification_Status,
    org_national  = num(dac_national_clinicians),
    org_local     = num(dac_local_clinicians),
    staff         = num(Max_Staff_Count),
    churn         = 100 * num(Mean_Annual_Churn),   # rescaled: the table prints one decimal
    pe_nearby     = num(PE_Concentration_15mi),
    svi           = 100 * num(CDC_SVI_real),
    tract_private   = num(Tract_Pct_Female_Private),
    tract_medicaid  = num(Tract_Pct_Female_Medicaid),
    tract_medicare  = num(Tract_Pct_Female_Medicare),
    tract_uninsured = num(Tract_Pct_Female_Uninsured),
    county_obgyn    = num(County_OBGYN_Count),
    county_medicaid = num(County_Medicaid_Enrollment) / 1000,
    county_medicare = num(County_Medicare_Enrollment) / 1000,
    fee_index     = 100 * num(Medicaid_Fee_Index),
    partb_billed  = ifelse(partb_billed, "Yes", "No"),
    partb_benes, partb_services, partb_charge_per_service, partb_allowed_per_service,
    partb_hcc_risk = 100 * partb_hcc_risk,          # rescaled: the table prints one decimal
    em_visits, em_high,                             # em_high feeds the pooled share, not a row
    # A factor, so districts print in numeric order rather than alphabetical (IX before V).
    acog_district = {
      dist <- coalesce(`ACOG District`, district_from_state)
      factor(ifelse(is.na(dist), "Not recorded", paste("District", as.roman(num(dist)))),
             c(paste("District", as.roman(1:12)), "Not recorded")) })
  stopifnot("one row per fielded clinician" = nrow(out) == nrow(roster) && !anyDuplicated(out$NPI),
            "both arms present, none unlabelled" = !anyNA(out$ownership))
  out
}

#' Row labels, in table order. Every name is a column of table1_frame().
table1_labels <- function() c(
  pe_owner = "Private equity owner (practice platform)",
  credential = "Credential", gender = "Gender", age = "Age, years",
  years = "Years in practice",
  training = "Medical school", subspecialty = "Subspecialty (NPPES taxonomy)",
  open_payments = "Years with Open Payments records",
  op_any = "Any industry payment, 2023",
  op_payments = "Industry payments, 2023, number",
  op_dollars = "Industry payments, 2023, total $",
  op_ownership = "Ownership or investment interest reported, 2016-2022",
  licence_states = "States with a licence listed in NPPES",
  medicaid_roster = "On a state Medicaid provider roster",
  hosp_any = "Any hospital affiliation reported, 12/2023",
  hosp_n = "Affiliated hospitals, among those with any",
  hosp_ownership = "Ownership of affiliated hospitals",
  hosp_star_rating = "CMS star rating of affiliated hospitals, mean",
  partd_claims = "Part D prescription claims, 2023 annual total",
  partd_drug_cost = "Part D drug cost, 2023 annual total, $",
  partd_benes = "Part D beneficiaries prescribed for, 2023",
  setting = "Practice setting", telehealth = "Offers telehealth",
  medicare = "Medicare assignment", practice_sites = "Practice sites per clinician",
  panel_median_age = "Patient panel: median age, years",
  panel_pct_female = "Patient panel: female, %",
  panel_pct_20_44 = "Patient panel: aged 20-44, %",
  panel_pct_65_plus = "Patient panel: aged 65 or older, %",
  phone_verify = "Phone line verification",
  org_national = "Clinicians in organisation, national",
  org_local = "Clinicians at the sampled office",
  staff = "Peak OB/GYN staff at address, 2013-2024",
  churn = "Mean annual clinician churn at address, %",
  pe_nearby = "Other PE-roster clinicians practising within 15 miles",
  svi = "CDC Social Vulnerability Index, tract percentile (0-100)",
  tract_private = "Tract women with private insurance, %",
  tract_medicaid = "Tract women with Medicaid, %",
  tract_medicare = "Tract women with Medicare, %",
  tract_uninsured = "Tract women uninsured, %",
  county_obgyn = "County OB/GYN count",
  county_medicaid = "County Medicaid enrollment, thousands",
  county_medicare = "County Medicare enrollment, thousands",
  fee_index = "State Medicaid-to-Medicare fee index, %",
  partb_billed = "Billed Medicare Part B in 2023 (11+ beneficiaries)",
  partb_benes = "Distinct Medicare beneficiaries, 2023 annual total",
  partb_services = "Medicare services, 2023 annual total",
  partb_charge_per_service = "Submitted charge per Medicare service, $",
  partb_allowed_per_service = "Allowed amount per Medicare service, $",
  partb_hcc_risk = "Medicare patient HCC risk score x 100",
  em_visits = "Office visits billed to Medicare, 2023 annual total")

#' SAP.lock's analytic population: both clinicians of every pair in which both are eligible.
table1_analytic <- function(df) df[as.logical(ave(df$Eligible, df$pair, FUN = all)), ]

#' Labels with the number of clinicians contributing a value, by arm, appended to every continuous
#' row that is missing any -- so the Word table itself states what each summary is based on.
table1_n_labels <- function(df, labels) {
  for (v in names(labels)[sapply(df[names(labels)], is.numeric)]) {
    n <- tapply(!is.na(df[[v]]), df$ownership, sum)
    if (anyNA(df[[v]])) labels[v] <- sprintf("%s (n = %d private equity, %d private practice)",
                                              labels[v], n[1], n[2])
  }
  labels
}

#' Build Table 1 from a table1_frame() and write it to Word. Returns the mysterycall_table1 object.
make_table1 <- function(df, path, labels = table1_labels()) {
  stopifnot("one row per clinician" = !anyDuplicated(df$NPI))
  labels <- table1_n_labels(df, labels)
  df$acog_district <- droplevels(df$acog_district)   # no row for a district with nobody in it
  t1 <- mysterycall::mysterycall_table1(
    df, covariates = c(names(labels), "acog_district"), stratify_by = "ownership",
    cont_stats = "median_iqr", variable_labels = labels, acog_district_col = "acog_district",
    # Independent-samples tests (Wilcoxon; chi-square or Fisher). The arms are 1:1 matched
    # pairs, so read these as descriptive, not as paired tests. "Not recorded" is a tested level.
    p_value = TRUE, unit_col = "NPI", output_path = path)
  cat(sprintf("\n%s  (n = %d)\n", path, nrow(df)))
  print(knitr::kable(t1$table))
  cat("\nMissing values, by arm (continuous rows summarise the non-missing only):\n")
  miss <- sapply(df[names(labels)[sapply(df[names(labels)], is.numeric)]],
                 function(x) tapply(is.na(x), df$ownership, sum))
  print(t(miss[, colSums(miss) > 0, drop = FALSE]))
  # Level 4-5 share is pooled over visits, not a per-clinician median: CMS hides lines under 11
  # patients, so half the clinicians show a single code and a per-clinician share of 0 or 100.
  cat("\nOffice visits billed at level 4 or 5, pooled over visits, %:\n")
  print(round(100 * tapply(df$em_high, df$ownership, sum, na.rm = TRUE) /
                tapply(df$em_visits, df$ownership, sum, na.rm = TRUE), 1))
  invisible(t1)
}
