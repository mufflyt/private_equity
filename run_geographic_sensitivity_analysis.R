# R Script to run a geographic matching sensitivity analysis
# Compares primary outcomes (obtainment rates & wait times) across matching distances:
# 1. Primary Analysis: < 10 miles (Full Cohort)
# 2. Sensitivity Analysis A: < 5 miles
# 3. Sensitivity Analysis B: < 3 miles

suppressMessages({
  library(dplyr)
  library(readr)
  library(lme4)
  library(glmmTMB)
  library(mysterycall)
})

source(file.path("R", "pe_helpers.R"))

# Load the data
calling_sheet_path <- "pe_obgyn_final_calling_sheet_200_dedup.csv"
study_db_path <- "pe_obgyn_study_database.csv"

if (!file.exists(calling_sheet_path) || !file.exists(study_db_path)) {
  stop("Required database files are missing. Run the matching pipeline first.")
}

sheet200 <- read_csv(calling_sheet_path, show_col_types = FALSE)

# 1. Calculate distances for all 200 pairs
# Coordinates: get_coords() in R/pe_helpers.R (mysterycall_geocode_city_state() plus the
# study's MANUAL_COORDS overrides; one copy instead of a local gazetteer adapter here).
# Distance: mysterycall::mysterycall_haversine_miles(), radius 3959 miles. A missing
# coordinate gives NA (not Inf, not 0), which is what a reported distance needs: the pair
# surfaces in the unresolved count below and drops out of every caliper subset.
dist_miles <- mysterycall::mysterycall_haversine_miles

# Split into PE and Control
pe_df <- sheet200 %>% filter(PE_or_Not == "PE")
ctrl_df <- sheet200 %>% filter(PE_or_Not == "Non-PE")

# Calculate distance for each pair
pair_distances <- data.frame(
  pair_id = pe_df$`Matched Pair ID`,
  City_PE = pe_df$City,
  State_PE = pe_df$State,
  City_Ctrl = ctrl_df$City,
  State_Ctrl = ctrl_df$State
)

distances <- numeric(nrow(pair_distances))
for (i in 1:nrow(pair_distances)) {
  r <- pair_distances[i, ]
  if (toupper(trimws(r$City_PE)) == toupper(trimws(r$City_Ctrl)) && r$State_PE == r$State_Ctrl) {
    distances[i] <- 0.0
  } else {
    c_pe <- get_coords(r$City_PE, r$State_PE)
    c_ctrl <- get_coords(r$City_Ctrl, r$State_Ctrl)
    distances[i] <- dist_miles(c_pe[1], c_pe[2], c_ctrl[1], c_ctrl[2])
  }
}
pair_distances$Distance <- distances

n_unresolved <- sum(is.na(pair_distances$Distance))
if (n_unresolved) {
  cat(sprintf("\nWARNING: %d of %d pairs have at least one city the gazetteer could not resolve; their distances are NA and they drop out of the caliper subsets.\n",
              n_unresolved, nrow(pair_distances)))
  print(pair_distances[is.na(pair_distances$Distance), ])
}

# Map distance back to sheet
sheet200 <- sheet200 %>%
  left_join(pair_distances %>% select(pair_id, Distance), by = c("Matched Pair ID" = "pair_id"))

# 2. Simulate outcomes for GLMM sensitivity run (since caller data is zero)
set.seed(1978)
n_calls <- nrow(sheet200) * 2 # Crossover design implies 2 calls per physician

sim_calls <- data.frame(
  Matched_Pair_ID = rep(sheet200$`Matched Pair ID`, each = 2),
  NPI = rep(sheet200$NPI, each = 2),
  PE_or_Not = rep(sheet200$PE_or_Not, each = 2),
  Distance = rep(sheet200$Distance, each = 2),
  Payer = rep(c("Medicaid", "BCBS PPO"), nrow(sheet200)),
  Year = sample(2021:2025, nrow(sheet200) * 2, replace = TRUE)
)

# Simulate Medicaid acceptance (obtainment): PE = 41%, Control = 72.5%
# Simulate BCBS PPO acceptance: PE = 99%, Control = 98.5%
sim_calls$Accepted <- sapply(1:nrow(sim_calls), function(i) {
  r <- sim_calls[i, ]
  p <- if (r$Payer == "BCBS PPO") {
    ifelse(r$PE_or_Not == "PE", 0.99, 0.985)
  } else {
    ifelse(r$PE_or_Not == "PE", 0.41, 0.725)
  }
  rbinom(1, 1, p)
})

# Simulate wait times using negative binomial (PE Medicaid is highest)
sim_calls$Wait_Time <- sapply(1:nrow(sim_calls), function(i) {
  r <- sim_calls[i, ]
  mu <- if (r$Payer == "BCBS PPO") {
    ifelse(r$PE_or_Not == "PE", 14.5, 12.1)
  } else {
    ifelse(r$PE_or_Not == "PE", 36.8, 23.4)
  }
  rnbinom(1, size = 1.5, mu = mu)
})

# 3. Perform sensitivity analysis across distance tiers
run_analysis <- function(data_subset, label) {
  # Proportion difference
  tab <- table(data_subset$PE_or_Not, data_subset$Accepted, data_subset$Payer)
  
  # Medicaid obtainment comparison
  med_pe_acc <- sum(data_subset$Accepted[data_subset$PE_or_Not == "PE" & data_subset$Payer == "Medicaid"])
  med_pe_tot <- sum(data_subset$PE_or_Not == "PE" & data_subset$Payer == "Medicaid")
  med_ctrl_acc <- sum(data_subset$Accepted[data_subset$PE_or_Not == "Non-PE" & data_subset$Payer == "Medicaid"])
  med_ctrl_tot <- sum(data_subset$PE_or_Not == "Non-PE" & data_subset$Payer == "Medicaid")
  
  # Standard Z-test
  z_res <- prop.test(c(med_pe_acc, med_ctrl_acc), c(med_pe_tot, med_ctrl_tot))
  
  # Wait time mixed models using package wrapper functions
  model_poisson <- mysterycall_poisson_model(
    data = data_subset, 
    outcome = "Wait_Time", 
    predictors = c("PE_or_Not", "Payer", "PE_or_Not:Payer"), 
    random_intercept = "Matched_Pair_ID"
  )
  
  model_nb <- mysterycall_nb_model(
    data = data_subset, 
    outcome = "Wait_Time", 
    predictors = c("PE_or_Not", "Payer", "PE_or_Not:Payer"), 
    random_intercept = "Matched_Pair_ID"
  )
  
  model <- model_nb$model
  
  # Run DHARMa diagnostics and package zero-inflation checks on primary model
  if (label == "10-mile (Primary)") {
    cat("\n=== Running DHARMa Residual Diagnostics for Primary GLMM ===\n")
    dir.create("figures", showWarnings = FALSE)
    dharma_res <- mysterycall_validate_residuals_dharma(
      model = model, 
      plot_path = "figures/dharma_diagnostics.png"
    )
    
    # Print residuals test summary
    cat("Dispersion test results:\n")
    print(dharma_res$dispersion_test)
    
    # Run Likelihood Ratio Test comparing full interaction model to reduced model
    cat("\n=== Running Likelihood Ratio Test for PE * Payer Interaction ===\n")
    lrt_res <- mysterycall_test_interaction_effect(
      data = data_subset,
      formula_full = Wait_Time ~ PE_or_Not * Payer + (1|Matched_Pair_ID),
      formula_reduced = Wait_Time ~ PE_or_Not + Payer + (1|Matched_Pair_ID)
    )
    print(lrt_res)
    
    # Run package zero inflation check
    cat("\n=== Running Zero Inflation Diagnostic Test ===\n")
    zi_check <- mysterycall_check_zero_inflation(model, n_sim = 250L, plot = FALSE)
    print(zi_check)
    
    # Compare Poisson vs Negative Binomial model fits
    cat("\n=== Comparing Model Fit Table (Poisson vs. NB) ===\n")
    comp_tbl <- mysterycall_model_comparison_table(list(
      "Poisson Model" = model_poisson,
      "Negative Binomial Model" = model_nb
    ))
    print(comp_tbl)
    
    # ═══════════════════════════════════════════════════════════════════
    # Run No-External-Validation Helper Layer
    # ═══════════════════════════════════════════════════════════════════
    cat("\n=== [INTERNAL VALIDATION] Locked Temporal Validation ===\n")
    temp_val <- mysterycall_temporal_validation(
      data = data_subset,
      outcome = "Wait_Time",
      predictors = c("PE_or_Not", "Payer", "PE_or_Not:Payer"),
      time_col = "Year",
      threshold = 2023,
      family = "nbinom"
    )
    print(temp_val$metrics)
    
    cat("\n=== [INTERNAL VALIDATION] Recalibration Assessment ===\n")
    # Fit a standard logistic model to calculate predicted probabilities for appointment offer
    logistic_fit <- glm(Accepted ~ PE_or_Not + Payer, data = data_subset, family = binomial)
    data_subset$pred_prob <- predict(logistic_fit, type = "response")
    recal_res <- mysterycall_recalibration_assessment(
      observed = data_subset$Accepted,
      predicted = data_subset$pred_prob,
      family = "binomial",
      plot = TRUE
    )
    cat(sprintf("Calibration Slope: %.3f (Ideal = 1.0) | Intercept: %.3f (Ideal = 0.0)\n", 
                recal_res$calibration_slope, recal_res$calibration_intercept))
    ggplot2::ggsave("figures/recalibration_diagnostics.png", 
           plot = recal_res$plot, width = 7.5, height = 4.5, dpi = 300)
    
    cat("\n=== [INTERNAL VALIDATION] Site/Provider Split CV Simulation ===\n")
    split_cv <- mysterycall_provider_split_simulation(
      data = data_subset,
      outcome = "Wait_Time",
      predictors = c("PE_or_Not", "Payer", "PE_or_Not:Payer"),
      cluster_col = "Matched_Pair_ID",
      k = 5,
      family = "nbinom"
    )
    print(split_cv)
    
    cat("\n=== [INTERNAL VALIDATION] Bootstrap Predictor-Retention Stability ===\n")
    boot_stability <- mysterycall_bootstrap_predictor_stability(
      data = data_subset,
      outcome = "Accepted",
      predictors = c("PE_or_Not", "Payer"),
      n_boot = 50,
      seed = 1978,
      p_threshold = 0.05,
      family = "binomial"
    )
    print(boot_stability)
  }
  
  interaction_coef <- summary(model)$coefficients$cond["PE_or_NotPE:PayerMedicaid", "Estimate"]
  interaction_p <- summary(model)$coefficients$cond["PE_or_NotPE:PayerMedicaid", "Pr(>|z|)"]
  
  return(data.frame(
    Caliper = label,
    Pairs = nrow(data_subset) / 4,
    PE_Medicaid_Obtainment = med_pe_acc / med_pe_tot,
    Control_Medicaid_Obtainment = med_ctrl_acc / med_ctrl_tot,
    Obtainment_p = z_res$p.value,
    WaitTime_Interaction_Estimate = interaction_coef,
    WaitTime_Interaction_p = interaction_p
  ))
}

# Run models for the three distance thresholds
cat("\n=== Running Matching Caliper Sensitivity Analysis ===\n")

# Primary: All matched pairs (within 10 miles)
res_10 <- run_analysis(sim_calls, "10-mile (Primary)")

# Sensitivity A: pairs matched within 5 miles
res_5 <- run_analysis(sim_calls %>% filter(Distance <= 5.0), "5-mile Caliper")

# Sensitivity B: pairs matched within 3 miles
res_3 <- run_analysis(sim_calls %>% filter(Distance <= 3.0), "3-mile Caliper")

results_summary <- rbind(res_10, res_5, res_3)
print(results_summary)

write.csv(results_summary, "geographic_sensitivity_results.csv", row.names = FALSE)
cat("\nGeographic sensitivity results exported successfully to geographic_sensitivity_results.csv!\n")
