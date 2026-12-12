# Covariate balance between the two arms of the fielded roster, as standardized mean differences.
# Used by make_balance_figure.R; unit-tested in tests/testthat/test-balance.R. No side effects.

#' (mean PE - mean control) / sqrt((var PE + var control) / 2), on the non-missing values.
smd <- function(x, is_pe) {
  a <- x[is_pe & !is.na(x)]; b <- x[!is_pe & !is.na(x)]
  (mean(a) - mean(b)) / sqrt((stats::var(a) + stats::var(b)) / 2)
}

# The roster covariates the figure may show, with their labels.
BALANCE_COVARIATES <- c(
  CDC_SVI_real = "CDC Social Vulnerability Index (tract)",
  Medicaid_Fee_Index = "Medicaid-to-Medicare fee index",
  PE_Concentration_15mi = "PE-roster clinicians within 15 miles",
  HQ_Distance_Miles = "Distance to platform headquarters",
  Tract_Pct_Female_Private = "Tract women with private insurance, %",
  Tract_Pct_Female_Medicaid = "Tract women with Medicaid, %",
  Tract_Pct_Female_Medicare = "Tract women with Medicare, %",
  Tract_Pct_Female_Uninsured = "Tract women uninsured, %",
  County_OBGYN_Count = "County OB/GYN count",
  County_Medicare_Enrollment = "County Medicare enrollment",
  County_Medicaid_Enrollment = "County Medicaid enrollment")

#' One row per covariate: n and mean by arm, and the SMD. A column the manifest marks
#' unreliable is left out, whatever `covariates` asks for.
#' @param roster the fielded roster (PE_or_Not and the covariate columns)
#' @param unreliable column names to exclude (from the manifest's "Unreliable" notes)
balance_table <- function(roster, unreliable = character(0), covariates = BALANCE_COVARIATES) {
  covariates <- covariates[!names(covariates) %in% unreliable]
  is_pe <- roster$PE_or_Not == "PE"
  rows <- lapply(names(covariates), function(v) {
    x <- suppressWarnings(as.numeric(roster[[v]]))
    data.frame(column = v, covariate = covariates[[v]],
               n_pe = sum(is_pe & !is.na(x)), n_control = sum(!is_pe & !is.na(x)),
               mean_pe = mean(x[is_pe], na.rm = TRUE), mean_control = mean(x[!is_pe], na.rm = TRUE),
               smd = smd(x, is_pe), stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  out[order(abs(out$smd)), ]
}
