# Project-wide namespace for all TWIN4DEM IDs.
# PROPOSAL – to be confirmed by WP5. Never change once IDs are imported.
TWIN4DEM_NS <- "6EB6C017-CEE7-4AE1-B0DD-4AC4A767D358"

# Prefixes and keys:
#
#   table             prefix          key                                  example text
#   -----------       ------------    -----------------------------------  ----------------------
#   country           country         ISO 3166-1 alpha-2                   country:CZ
#   institution       institution     institution code from raw data       institution:FR_EX_PRES
#                                     (ISO2 + branch + short name)
#   chamber           chamber         chamber code from raw data           chamber:FR_LE_NA_XI
#                                     (institution code + period)
#   cabinet           cabinet         cabinet code from raw data           cabinet:FR_EX_CM_RAFFARIN_1
#                                     (institution code + PM name + no.)
#   political_party   polpal          PolPaL polpalId                      polpal:1691
#   party_position    party_position  PolPaL polpalId + valid_from         party_position:1691:2002-05-06
#                                     (one row per position window)
#   court             court           court code from raw data             court:FR_JU_CC_1
#                                     (institution code + no.)
#   person            person          person code from the ID register     person:FR_AN_PA1001
#                                     (data/raw/institutional/person/      person:FR_SE_83008P
#                                     fr_person_register.csv);
#                                     ISO2 + source + source id of the
#                                     source where the person FIRST
#                                     appeared (AN = Assemblée nationale
#                                     open data, uid PAxxxx; SE = Sénat
#                                     open data, matricule). The code
#                                     never changes, even if the person
#                                     later appears in another source.
#   office_holding    office_holding  ISO2 + source + mandate id           office_holding:FR_AN_PM423365
#                                     (AN: AMO30 mandate uid, one row per  office_holding:FR_SE_1234_2017
#                                     mandate; SE: Senate mandate id +
#                                     year of the Senate period, one row
#                                     per mandate and period)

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