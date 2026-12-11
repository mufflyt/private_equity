# R Script to calculate geographic distances between matched pairs with different cities
# Resolves missing coordinate cities using manual overrides

library(mysterycall)
library(dplyr)

source(file.path("R", "pe_helpers.R"))

# Coordinates: get_coords() in R/pe_helpers.R (mysterycall_geocode_city_state() plus the
# study's MANUAL_COORDS overrides; one copy instead of a local gazetteer adapter here).
# Distance: mysterycall::mysterycall_haversine_miles(), radius 3959 miles. A missing
# coordinate gives NA (not Inf, not 0), which is what a reported distance needs: the pair
# surfaces in the unresolved count below and drops out of every caliper subset.
dist_miles <- mysterycall::mysterycall_haversine_miles

# Load the calling sheet
df <- read.csv("pe_obgyn_final_calling_sheet_300.csv", stringsAsFactors = FALSE, check.names = FALSE)

# Split into PE and Non-PE
pe_df <- df[df$PE_or_Not == "PE", ]
control_df <- df[df$PE_or_Not == "Non-PE", ]

# Merge on Matched Pair ID
merged <- merge(
  pe_df[, c("Matched Pair ID", "Provider Name", "City", "State", "Phone")],
  control_df[, c("Matched Pair ID", "Provider Name", "City", "State", "Phone")],
  by = "Matched Pair ID",
  suffixes = c("_PE", "_Control")
)

# Filter to different cities or states
different_cities <- merged[toupper(trimws(merged$City_PE)) != toupper(trimws(merged$City_Control)) |
                             toupper(trimws(merged$State_PE)) != toupper(trimws(merged$State_Control)), ]

cat(sprintf("Found %d matched pairs with different cities or states out of 300 total pairs.\n\n", nrow(different_cities)))

distances <- numeric()
pe_lats <- numeric()
pe_lons <- numeric()
control_lats <- numeric()
control_lons <- numeric()

for (i in 1:nrow(different_cities)) {
  row <- different_cities[i, ]
  coords_pe <- get_coords(row$City_PE, row$State_PE)
  coords_control <- get_coords(row$City_Control, row$State_Control)
  
  pe_lats[i] <- coords_pe[1]
  pe_lons[i] <- coords_pe[2]
  control_lats[i] <- coords_control[1]
  control_lons[i] <- coords_control[2]
  
  distances[i] <- dist_miles(coords_pe[1], coords_pe[2], coords_control[1], coords_control[2])
}

different_cities$Latitude_PE <- pe_lats
different_cities$Longitude_PE <- pe_lons
different_cities$Latitude_Control <- control_lats
different_cities$Longitude_Control <- control_lons
different_cities$Distance_Miles <- round(distances, 2)

# Unresolvable cities must surface, not pass silently: a pair with no real coordinate
# cannot have a real distance, and how many of them there are is part of the output.
n_unresolved <- sum(is.na(different_cities$Distance_Miles))
if (n_unresolved) {
  cat(sprintf("WARNING: %d pair(s) have at least one city the gazetteer could not resolve; their distances are NA.\n",
              n_unresolved))
  print(different_cities[is.na(different_cities$Distance_Miles),
                         c("Matched Pair ID", "City_PE", "State_PE", "City_Control", "State_Control")])
}

# Sort by distance
different_cities <- different_cities[order(different_cities$Distance_Miles, na.last = TRUE), ]

# Save to CSV
write.csv(different_cities, "pe_obgyn_fallback_distances_300.csv", row.names = FALSE)
cat("Fallback distances exported to: pe_obgyn_fallback_distances_300.csv\n\n")

# Print complete table
print_cols <- c("Matched Pair ID", "City_PE", "State_PE", "City_Control", "State_Control", "Distance_Miles")
print(different_cities[, print_cols])

cat("\nSummary of distances (miles):\n")
print(summary(different_cities$Distance_Miles))
