#!/usr/bin/env Rscript
# PE_Concentration_15mi on the fielded roster: the number of distinct clinicians on the private
# equity roster, other than the clinician themself, practising within 15 miles.
#
#     Rscript build_pe_concentration.R          (after build_svi_covariate.R; needs the network)
#
# Recomputed 2026-12-12. The stored column reproduced exactly from Latitude/Longitude values in
# pe_obgyn_study_database_with_churn.csv that belong to other clinicians, counted the roster's
# 1,537 rows rather than its clinicians, and included 258 rows with no identifier.
#
# Coordinates, both for the fielded clinician and for the roster, are address-level only
# (Census street interpolation, or an ArcGIS rooftop/street match that passes
# geocode_address_level()). A fielded clinician without one is missing, not zero. Roster
# clinicians without one are not counted; the script reports how many, and prints a sensitivity
# count that adds city centroids. Definition and edge cases: pe_concentration() in
# R/geocode_checks.R. Only this one column of the roster is rewritten, as text.

source("R/artifact_inputs.R"); stop_if_geography_frozen()
source("R/pe_helpers.R"); source("R/geocode_checks.R"); source("R/geocode_sources.R")
WORK <- file.path("scratch", "pe_roster"); dir.create(WORK, showWarnings = FALSE, recursive = TRUE)
rd <- function(f) read.csv(f, colClasses = "character", check.names = FALSE, na.strings = character(0))

roster_path <- "pe_obgyn_final_calling_sheet_200_dedup.csv"
sheet <- rd(roster_path)
check <- tempfile(); write.csv(sheet, check, row.names = FALSE)
stopifnot("the roster must survive a read/write unchanged" = tools::md5sum(check) == tools::md5sum(roster_path))
index <- read.csv(file.path("data", "covariates", "fielded_coordinates.csv"), colClasses = c(NPI = "character"))
index <- index[match(sheet$NPI, index$NPI), ]
stopifnot("coordinates must cover the roster" = !anyNA(index$NPI))

# ---- the private equity roster: one row per identified clinician
pe <- rd("pe_obgyn_providers_active.csv")
pe <- pe[nzchar(pe$NPI) & !duplicated(pe$NPI), ]
pe$street <- trimws(pe[["NPPES Address 1"]]); pe$city <- trimws(pe[["NPPES City"]])
pe$state <- toupper(trimws(pe[["NPPES State"]])); pe$zip <- zip5(pe[["NPPES Zip"]])
pe$key <- paste(pe$street, pe$city, pe$state, pe$zip, sep = "|")
addr <- pe[!duplicated(pe$key), c("street", "city", "state", "zip", "key")]
addr <- cbind(id = seq_len(nrow(addr)), addr)
message(sprintf("PE roster: %d identified clinicians at %d distinct addresses.", nrow(pe), nrow(addr)))

# ---- address -> coordinate: Census batch, then ArcGIS for what is left
batch_in <- file.path(WORK, "addresses_in.csv"); batch_out <- file.path(WORK, "geocoded_out.csv")
write.table(addr[, c("id", "street", "city", "state", "zip")], batch_in, sep = ",", row.names = FALSE,
            col.names = FALSE, qmethod = "double", na = "")
if (!file.exists(batch_out) || file.info(batch_out)$size == 0) {
  status <- system(sprintf(paste("curl -s -m 900 --form addressFile=@%s --form benchmark=Public_AR_Current",
                                 "--form vintage=Census2020_Current",
                                 "https://geocoding.geo.census.gov/geocoder/geographies/addressbatch --output %s"),
                           shQuote(batch_in), shQuote(batch_out)))
  if (status != 0 || !file.exists(batch_out)) stop("Census batch geocoder call failed.")
}
geo <- read.csv(batch_out, header = FALSE, colClasses = "character")
check_geocode_echo(geo[[1]], geo[[2]], addr)          # the saved output must be for these addresses
geo <- geo[order(as.integer(geo[[1]])), ]
xy <- strsplit(ifelse(geo[[3]] == "Match", geo[[6]], ","), ",")
addr$lon <- suppressWarnings(as.numeric(vapply(xy, `[`, "", 1)))
addr$lat <- suppressWarnings(as.numeric(vapply(xy, `[`, "", 2)))
addr$precision <- ifelse(is.na(addr$lat), "none", "street interpolation")
addr$address_level <- !is.na(addr$lat)
arc_cache <- file.path(WORK, "arcgis_out.csv")
arc <- if (file.exists(arc_cache)) rd(arc_cache) else NULL
for (i in which(is.na(addr$lat))) {
  hit <- arc[arc$key == addr$key[i], , drop = FALSE]
  if (!length(hit) || !nrow(hit)) {
    a <- arcgis_geocode(addr$street[i], addr$city[i], addr$state[i], addr$zip[i])
    hit <- data.frame(key = addr$key[i], lat = a$lat, lon = a$lon, addr_type = a$addr_type, score = a$score,
                      state = a$state, match_addr = a$match_addr, stringsAsFactors = FALSE)
    arc <- rbind(arc, hit); write.csv(arc, arc_cache, row.names = FALSE)
  }
  if (is.na(as.numeric(hit$lat))) next
  addr$lat[i] <- as.numeric(hit$lat); addr$lon[i] <- as.numeric(hit$lon)
  addr$precision[i] <- geocode_precision(hit$addr_type)
  addr$address_level[i] <- geocode_address_level(addr$precision[i], as.numeric(hit$score), addr$state[i],
                                                 hit$state, house_number(addr$street[i]), house_number(hit$match_addr))
}
pe <- merge(pe, addr[, c("key", "lat", "lon", "precision", "address_level")], by = "key", sort = FALSE)
message("Roster clinicians by coordinate precision (address-level ones are counted):")
print(table(pe$precision, address_level = pe$address_level))

# ---- the count
strict_targets <- transform(pe, lat = ifelse(address_level, lat, NA))
strict_index   <- transform(index, lat = ifelse(address_level, lat, NA))
new <- pe_concentration(strict_index, strict_targets)
# Sensitivity only: every coordinate obtained, plus the city centroid where there is none.
gz <- mysterycall::city_state_to_lat_long; key <- function(c, s) paste(gsub("[^A-Z]", "", toupper(c)), s)
centroid <- function(d, city, state) { j <- match(key(city, state), key(gz$city, gz$state))
  d$lon <- ifelse(is.na(d$lat), gz$long[j], d$lon); d$lat <- ifelse(is.na(d$lat), gz$lat[j], d$lat); d }
loose <- pe_concentration(centroid(index, sheet$City, sheet$State), centroid(pe, pe$city, pe$state))

old <- suppressWarnings(as.numeric(sheet$PE_Concentration_15mi))
sheet$PE_Concentration_15mi <- ifelse(is.na(new), "", as.character(new))
write.csv(sheet, roster_path, row.names = FALSE)
write.csv(data.frame(NPI = sheet$NPI, arm = sheet$PE_or_Not, stored_before = old, recomputed = new,
                     sensitivity_with_centroids = loose),
          file.path("data", "covariates", "pe_concentration_15mi.csv"), row.names = FALSE)

q <- function(x) round(quantile(x, c(0, .25, .5, .75, 1), na.rm = TRUE))
cat(sprintf("\nPE_Concentration_15mi rewritten: %d clinicians with a value, %d missing (no address-level coordinate).\n",
            sum(!is.na(new)), sum(is.na(new))))
for (a in c("PE", "Non-PE")) { k <- sheet$PE_or_Not == a
  cat(a, "\n"); print(rbind(stored_before = q(old[k]), recomputed = q(new[k]), with_centroids = q(loose[k]))) }
cat(sprintf("Recomputed vs stored: Spearman %.2f; identical %d of %d. Recomputed vs with-centroids: Spearman %.2f.\n",
            cor(old, new, use = "complete.obs", method = "spearman"), sum(old == new, na.rm = TRUE), sum(!is.na(new)),
            cor(loose, new, use = "complete.obs", method = "spearman")))
