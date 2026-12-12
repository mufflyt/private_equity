# The two network lookups shared by build_svi_covariate.R and build_pe_concentration.R.
# Sourcing has no side effects. Neither is called in CI.

#' ArcGIS World Geocoding Service, single-line address. The same call the isochrones project
#' uses (geocode_arcgis() in its R/census_geocode_enhanced.R), with the match score and the
#' matched state and ZIP kept so the match can be judged; classification is geocode_precision().
arcgis_geocode <- function(street, city, state, zip) {
  na <- list(lat = NA_real_, lon = NA_real_, addr_type = NA_character_, score = NA_real_,
             match_addr = NA_character_, state = NA_character_, zip = NA_character_)
  url <- paste0("https://geocode.arcgis.com/arcgis/rest/services/World/GeocodeServer/findAddressCandidates",
                "?f=json&countryCode=USA&maxLocations=1&outFields=Match_addr,Addr_type,Score,RegionAbbr,Postal",
                "&SingleLine=", utils::URLencode(sprintf("%s, %s, %s %s", street, city, state, zip), reserved = TRUE))
  res <- tryCatch(jsonlite::fromJSON(url), error = function(e) NULL)
  if (is.null(res) || !length(res$candidates)) return(na)
  c1 <- res$candidates[1, ]
  list(lat = as.numeric(c1$location$y), lon = as.numeric(c1$location$x),
       addr_type = c1$attributes$Addr_type, score = as.numeric(c1$score),
       match_addr = c1$attributes$Match_addr, state = c1$attributes$RegionAbbr,
       zip = c1$attributes$Postal)
}

#' 2020 census tract containing a point (Census Bureau; the vintage SVI 2022 is published on).
census_tract_at <- function(lon, lat) {
  url <- sprintf(paste0("https://geocoding.geo.census.gov/geocoder/geographies/coordinates",
                        "?x=%s&y=%s&benchmark=Public_AR_Current&vintage=Census2020_Current",
                        "&layers=Census+Tracts&format=json"), lon, lat)
  txt <- tryCatch(paste(readLines(url, warn = FALSE), collapse = ""), error = function(e) "")
  m <- regmatches(txt, regexpr('"GEOID":"[0-9]{11}"', txt))
  if (length(m)) sub('"GEOID":"([0-9]{11})"', "\\1", m) else NA_character_
}
