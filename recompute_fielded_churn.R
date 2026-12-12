# Recompute clinic-level churn for the fielded cohort directly from the warehouse.
#
# WHY THIS EXISTS, AND WHAT IT IS NOT.
#
# calculate_cohort_churn.R enriches pe_obgyn_study_database.csv (the full matched study
# database) and writes pe_obgyn_study_database_with_churn.csv. That input does not exist on
# this machine and cannot be rebuilt: it is written by build_matched_control_group_psm.R from
# pe_obgyn_providers_active.csv, whose own upstream (the scraped PE practice directories) is
# also gone. So the with-churn file cannot be regenerated.
#
# What IS reachable is the churn calculation itself, for the 600 fielded clinicians, because
# data/covariates/npi_geography.csv carries the NPPES street + ZIP for every one of them --
# exactly the (Address, Zip) key the churn query needs.
#
# This is therefore a REPRODUCIBILITY CHECK, not a replacement artifact. The churn arithmetic
# is copied verbatim from calculate_cohort_churn.R so that any disagreement is about the data,
# not about the method. It writes to a non-canonical filename and touches nothing else.

suppressMessages({library(dplyr); library(readr); library(DBI); library(duckdb)})
source("R/pe_warehouse.R")

GEO   <- "data/covariates/npi_geography.csv"
SHEET <- "pe_obgyn_final_calling_sheet_300.csv"
OUT   <- "pe_obgyn_fielded_churn_recomputed.csv"

stopifnot(file.exists(GEO), file.exists(SHEET))

geo <- read.csv(GEO, colClasses = "character")
geo <- geo[nzchar(trimws(geo$street)) & nzchar(trimws(geo$zip5)), ]
cat(sprintf("Fielded NPIs with a usable NPPES address: %d of %d\n",
            nrow(geo), nrow(read.csv(GEO, colClasses = "character"))))

unique_offices <- geo %>% distinct(Address = street, Zip = zip5)
cat(sprintf("Unique clinic locations to query: %d\n", nrow(unique_offices)))

con <- pe_nber_warehouse(required_tables = "temporal_obgyn_only_all_years")
zips_to_query  <- unique(substr(trimws(unique_offices$Zip), 1, 5))
zip_filter_str <- paste0("'", zips_to_query, "'", collapse = ", ")

cat("Pre-fetching ZIP-level records from the warehouse...\n")
historical_data <- dbGetQuery(con, sprintf("
  SELECT year, npi, first_name, last_name, practice_address_street, practice_address_zip
  FROM temporal_obgyn_only_all_years
  WHERE SUBSTR(practice_address_zip, 1, 5) IN (%s)
", zip_filter_str))
dbDisconnect(con, shutdown = TRUE)
cat(sprintf("Fetched %s provider-year records.\n", format(nrow(historical_data), big.mark = ",")))

historical_data$addr_norm <- historical_data$practice_address_street %>%
  mysterycall:::mysterycall_normalize_directionals() %>%
  mysterycall:::mysterycall_normalize_suffix() %>%
  mysterycall:::mysterycall_strip_suite()
historical_data$zip_clean <- substr(trimws(historical_data$practice_address_zip), 1, 5)

office_churn_metrics <- data.frame()
for (i in seq_len(nrow(unique_offices))) {
  off <- unique_offices[i, ]
  addr_norm_target <- off$Address %>%
    mysterycall:::mysterycall_normalize_directionals() %>%
    mysterycall:::mysterycall_normalize_suffix() %>%
    mysterycall:::mysterycall_strip_suite()
  zip_clean <- substr(trimws(off$Zip), 1, 5)

  df <- historical_data %>% filter(addr_norm == !!addr_norm_target & zip_clean == !!zip_clean)

  if (nrow(df) == 0) {
    office_churn_metrics <- rbind(office_churn_metrics, data.frame(
      Address = off$Address, Zip = off$Zip, Mean_Annual_Churn = NA,
      Total_Exits = NA, Total_Entries = NA, Max_Staff_Count = NA))
    next
  }

  years <- sort(unique(df$year))
  churn_rates <- numeric(); total_joined <- 0; total_left <- 0; staff_counts <- numeric()
  for (j in seq_along(years)) {
    current_npis <- df$npi[df$year == years[j]]
    staff_counts <- c(staff_counts, length(current_npis))
    if (j > 1) {
      prev_npis <- df$npi[df$year == years[j - 1]]
      joined <- sum(!current_npis %in% prev_npis)
      left   <- sum(!prev_npis %in% current_npis)
      total_joined <- total_joined + joined
      total_left   <- total_left + left
      baseline_staff <- length(prev_npis)
      churn_rates <- c(churn_rates,
                       if (baseline_staff > 0) (joined + left) / baseline_staff else 0.0)
    }
  }
  office_churn_metrics <- rbind(office_churn_metrics, data.frame(
    Address = off$Address, Zip = off$Zip,
    Mean_Annual_Churn = if (length(churn_rates) > 0) round(mean(churn_rates), 3) else 0.0,
    Total_Exits = total_left, Total_Entries = total_joined,
    Max_Staff_Count = if (length(staff_counts) > 0) max(staff_counts) else 0))
}

out <- geo %>%
  select(NPI, Address = street, Zip = zip5) %>%
  left_join(office_churn_metrics, by = c("Address", "Zip"))
write_csv(out, OUT)
cat(sprintf("\nWrote %s (%d rows; %d offices matched, %d unmatched)\n", OUT, nrow(out),
            sum(!is.na(office_churn_metrics$Mean_Annual_Churn)),
            sum(is.na(office_churn_metrics$Mean_Annual_Churn))))

# ---- agreement with the churn already carried in the fielded sheet -------------------
sheet <- read.csv(SHEET, check.names = FALSE, colClasses = c(NPI = "character"))
cmp <- sheet %>%
  select(NPI, sheet_churn = Mean_Annual_Churn, sheet_exits = Total_Exits,
         sheet_entries = Total_Entries, sheet_staff = Max_Staff_Count) %>%
  inner_join(out %>% select(NPI, new_churn = Mean_Annual_Churn, new_exits = Total_Exits,
                            new_entries = Total_Entries, new_staff = Max_Staff_Count),
             by = "NPI")
both <- cmp %>% filter(!is.na(sheet_churn), !is.na(new_churn))
cat(sprintf("\nComparable NPIs (churn present in both): %d of %d\n", nrow(both), nrow(cmp)))
if (nrow(both) > 0) {
  cat(sprintf("Mean_Annual_Churn identical: %d (%.1f%%)\n",
              sum(abs(both$sheet_churn - both$new_churn) < 1e-9),
              100 * mean(abs(both$sheet_churn - both$new_churn) < 1e-9)))
  cat(sprintf("Max absolute difference:     %.4f\n", max(abs(both$sheet_churn - both$new_churn))))
  cat(sprintf("Total_Exits identical:       %d (%.1f%%)\n",
              sum(both$sheet_exits == both$new_exits),
              100 * mean(both$sheet_exits == both$new_exits)))
  cat(sprintf("Max_Staff_Count identical:   %d (%.1f%%)\n",
              sum(both$sheet_staff == both$new_staff),
              100 * mean(both$sheet_staff == both$new_staff)))
}
