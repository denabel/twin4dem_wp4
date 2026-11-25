# Project-wide namespace for all TWIN4DEM IDs.
# PROPOSAL – to be confirmed by WP5. Never change once IDs are imported.
TWIN4DEM_NS <- "6EB6C017-CEE7-4AE1-B0DD-4AC4A767D358"

# Prefixes and keys:
#
#   table        prefix        key                                  example text
#   -----------  ------------  -----------------------------------  ----------------------
#   country      country       ISO 3166-1 alpha-2                   country:CZ
#   institution  institution   institution code from raw data       institution:FR_EX_PRES
#                              (ISO2 + branch + short name)
#   chamber      chamber       chamber code from raw data           chamber:FR_LE_NA_XI
#                              (institution code + period)
#   cabinet      cabinet       cabinet code from raw data           cabinet:FR_EX_CM_RAFFARIN_1
#                              (institution code + PM name + no.)
#   political_party  polpal    PolPaL polpalId                      polpal:1691


# Builds a stable UUID from a prefix and one or more key parts,
# e.g. make_id("country", "CZ") -> UUID of the text "country:CZ"
make_id <- function(prefix, ...) {
  parts <- list(...)
  parts <- lapply(parts, function(x) toupper(trimws(as.character(x))))
  if (any(vapply(parts, function(x) any(is.na(x) | x == ""), logical(1)))) {
    stop("make_id(): a key part is empty or NA.")
  }
  text <- do.call(paste, c(list(prefix), parts, sep = ":"))
  uuid::UUIDfromName(TWIN4DEM_NS, text)
}