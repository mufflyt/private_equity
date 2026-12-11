# ROSTER quantities: who was fielded and planned, computed from their authoritative files. They
# describe the design, not the outcome-complete analysed population, and are named roster_* so
# they cannot be printed under an analysed label. Outcome-complete counts (after approved call
# exclusions and the missing-outcome rule) live in primary_analysis_results.rds as analysed_*.
# Sourcing this file has no side effects.

#' @param root Project root.
#' @param org_path Organisation-size file for the sensitivity_8 count (gitignored); NA if absent.
#' @return Named list of roster counts with the file each came from.
roster_counts <- function(root = ".",
                          roster_path = file.path(root, "pe_obgyn_final_calling_sheet_200_dedup.csv"),
                          schedule_path = file.path(root, "redcap", "redcap_call_schedule_800.csv"),
                          org_path = file.path(root, "data", "covariates", "control_org_classification.csv")) {
  r <- utils::read.csv(roster_path, colClasses = "character", check.names = FALSE)
  sch <- utils::read.csv(schedule_path, colClasses = "character", check.names = FALSE)
  pair <- r[["Matched Pair ID"]]
  elig <- toupper(trimws(r$Eligible)) == "TRUE"
  both <- tapply(elig, pair, all)
  ids <- c(sch$first_record_id, sch$second_record_id)
  ids <- ids[!is.na(ids) & nzchar(trimws(ids))]
  per_physician <- (nzchar(sch$first_record_id) & !is.na(sch$first_record_id)) +
                   (nzchar(sch$second_record_id) & !is.na(sch$second_record_id))
  s8 <- NA_integer_
  if (file.exists(org_path)) {
    org <- utils::read.csv(org_path, colClasses = "character")
    size <- suppressWarnings(as.numeric(org$org_size_resolved[match(r$NPI, org$npi)]))
    analysed <- names(both)[both]
    large <- unique(pair[r$PE_or_Not == "Non-PE" & !is.na(size) & size > 10 & pair %in% analysed])
    s8 <- length(analysed) - length(large)
  }
  list(roster_fielded_physicians = length(unique(r$NPI)),
       roster_fielded_pairs = length(unique(pair)),
       roster_planned_calls = length(unique(ids)),
       roster_planned_calls_per_physician = sort(unique(per_physician)),
       roster_schedule_rows = nrow(sch),
       roster_eligible_physicians = sum(elig),
       roster_eligible_pairs = sum(both),
       roster_sensitivity_8_pairs = s8,
       sources = c(physicians = basename(roster_path), pairs = basename(roster_path),
                   planned_calls = basename(schedule_path), eligible = basename(roster_path),
                   sensitivity_8 = basename(org_path)))
}

#' Fail closed if the roster disagrees with the plan or the schedule.
gate_roster_counts <- function(rc, sap) {
  declared <- suppressWarnings(as.integer(sap[["analytic_population_n_pairs"]]))
  bad <- c(
    if (!identical(declared, as.integer(rc$roster_eligible_pairs)))
      sprintf("SAP.lock analytic_population_n_pairs = %s but the roster has %d pairs with both members eligible",
              declared, rc$roster_eligible_pairs),
    if (!identical(rc$roster_planned_calls_per_physician, 2L))
      "the call schedule does not plan exactly 2 calls per physician",
    if (rc$roster_schedule_rows != rc$roster_fielded_physicians)
      sprintf("the call schedule has %d rows for %d roster physicians", rc$roster_schedule_rows,
              rc$roster_fielded_physicians))
  if (length(bad)) stop("roster counts: ", paste(bad, collapse = "; "), call. = FALSE)
  invisible(TRUE)
}
