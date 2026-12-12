# Runs the wait-time power curve of make_figures.R (section 3) under a chosen mysterycall
# library, so the same call can be compared across package versions. No study data is read.
#
# Usage: Rscript docs/evidence/power_curve_mysterycall_version_check.R [path-to-R-library]
# With no argument the installed mysterycall is used.
lib <- commandArgs(TRUE)[1]
if (!is.na(lib) && nzchar(lib)) .libPaths(c(lib, .libPaths()))
suppressMessages(library(mysterycall))
cat("mysterycall", as.character(packageVersion("mysterycall")), "\n")
pc <- mysterycall_power_curve(
  n_range = c(100, 200, 300, 400, 500), irr_values = c(0.70, 0.80),
  calls_per_physician = 2L, baseline_mean = 20, theta = 2, sigma_u = 0.3,
  n_sim = 120L, target_power = 0.8, plot = FALSE
)
print(as.data.frame(pc$data), digits = 4)
print(pc$min_n)
