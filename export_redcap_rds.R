#!/usr/bin/env Rscript
# Turn the CSV from export_redcap_for_exploratory.py into an .rds for Exploratory.io.
#
#   Rscript export_redcap_rds.R                       # newest outputs/redcap_40415_*.csv
#   Rscript export_redcap_rds.R outputs/<file>.csv
#
# Separate from the Python exporter on purpose: this machine's ~/R/library is built for R 4.6
# while /Library/Frameworks/R.framework/Versions/Current points at 4.4, so library() segfaults
# here. Run this from Exploratory's own R console, or after switching Current to 4.6.
args <- commandArgs(trailingOnly = TRUE)
src  <- if (length(args)) args[1] else {
  f <- sort(Sys.glob("outputs/redcap_40415_*.csv")); if (!length(f)) stop("No export CSV found.")
  utils::tail(f, 1)
}
d <- utils::read.csv(src, stringsAsFactors = FALSE, check.names = FALSE, na.strings = "")

# Types the GUI needs: real Dates for the date axis, factors for the groupings, numbers numeric.
for (v in intersect(c("calldate1", "calldate2", "appdate"), names(d)))
  d[[v]] <- as.Date(d[[v]])
for (v in intersect(c("calltime", "holdtime", "calendar_days_to_appointment", "slot"), names(d)))
  d[[v]] <- suppressWarnings(as.numeric(d[[v]]))
for (v in intersect(c("insurance_arm", "contacted1", "contacted2", "exclusions",
                      "medicaid_status", "transfers", "centralnumber", "backup_called",
                      "initials"), names(d)))
  d[[v]] <- factor(d[[v]])

out <- sub("\\.csv$", ".rds", src)
saveRDS(d, out)
cat(sprintf("  %d rows x %d cols -> %s\n", nrow(d), ncol(d), out))
