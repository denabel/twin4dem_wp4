# Prepare a political_party CSV from PartyFacts core parties for Czechia,
# Hungary, France, and the Netherlands.
#
# Output files:
#   1) political_party_partyfacts.csv  Contract-shaped ingestion file.
#   2) political_party_partyfacts_crosswalk.csv  Audit/provenance fields that
#      do not belong in the current political_party contract.
#

library(readr)
library(dplyr)
library(stringr)
library(uuid)

# PartyFacts documents ISO-style country codes in its core-party export.
partyfacts_core_url <- "https://partyfacts.herokuapp.com/download/core-parties-csv/"

# Use core parties for one row per PartyFacts party identity.
partyfacts_downloaded_at <- format(Sys.time(), tz = "UTC", format = "%Y-%m-%dT%H:%M:%SZ")

country_id_map <- c(
  CZE = "CZ",
  HUN = "HU",
  FRA = "FR",
  NLD = "NL"
)

uuid_pattern <- paste0(
  "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-",
  "[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
)
if (any(!str_detect(unname(country_id_map), uuid_pattern))) {
  stop(
    "Replace every country_id_map placeholder with the corresponding existing ",
    "country.country_id UUID before running this script."
  )
}

# Period restriction.
filter_start_year <- 2000L

raw <- read_csv(
  partyfacts_core_url,
  locale = locale(encoding = "UTF-8"),
  na = c("", "NA", "NaN"),
  show_col_types = FALSE,
  progress = FALSE
)

required_partyfacts_columns <- c(
  "country", "partyfacts_id", "name", "name_english", "name_short",
  "name_other", "year_first", "year_last", "wikipedia", "description",
  "comment", "modified"
)
missing_columns <- setdiff(required_partyfacts_columns, names(raw))
if (length(missing_columns) > 0L) {
  stop(
    "The PartyFacts export is missing expected columns: ",
    paste(missing_columns, collapse = ", "),
    ". Review the current PartyFacts download/codebook before proceeding."
  )
}

# Restrict to the four requested countries and rows with a usable PartyFacts ID.
parties <- raw |>
  mutate(
    country = as.character(country),
    partyfacts_id = as.character(partyfacts_id),
    year_first = suppressWarnings(as.integer(year_first)),
    year_last = suppressWarnings(as.integer(year_last)),
    across(c(name, name_english, name_short, name_other, wikipedia,
             description, comment, modified), as.character)
  ) |>
  filter(country %in% names(country_id_map), !is.na(partyfacts_id), partyfacts_id != "")

if (!is.null(filter_start_year)) {
  parties <- parties |>
    filter(
      (is.na(year_first) | year_first <= as.integer(format(Sys.Date(), "%Y"))),
      is.na(year_last) | year_last >= as.integer(filter_start_year)
    )
}

if (nrow(parties) == 0L) {
  stop("No PartyFacts core-party records matched CZE, HUN, FRA, and NLD.")
}

# Deterministic UUID v5: same PartyFacts ID always maps to the same local ID.
# Keep this namespace constant across runs and projects. Do not change it after
# IDs have been imported into the database.
party_uuid_namespace <- "6c8e7a2d-42b6-5d13-9a01-7bdc0a4a82e1"
parties <- parties |>
  mutate(
    political_party_id = UUIDfromName(
      namespace = party_uuid_namespace,
      name = paste0("partyfacts:", partyfacts_id),
      type = "sha1",
      output = "string"
    )
  )

# The contract asks for calendar dates, while PartyFacts supplies years. Current
# approach leaves the optional date fields blank and preserve the
# original year values in the crosswalk output for manual review/contract change.
# PartyFacts year_last can denote dissolution or the last observation in a
# source dataset, so it is not translated automatically into date_dissolved.
contract_csv <- parties |>
  mutate(
    name_original = na_if(str_squish(name), ""),
    name_short = na_if(str_squish(name_short), ""),
    name = na_if(str_squish(name_english), ""),
    country_id = unname(country_id_map[country]),
    date_founded = if_else(
      is.na(year_first),
      NA_character_,
      paste0(year_first, "-01-01")
    ),
    date_dissolved = if_else(
      is.na(year_last),
      NA_character_,
      paste0(year_last, "-12-31")
    ),
    source_system = "PartyFacts core parties",
    source_url = coalesce(
      na_if(str_squish(wikipedia), ""),
      partyfacts_core_url
    ),
    record_updated_at = partyfacts_downloaded_at
  ) |>
  transmute(
    political_party_id,
    name,
    name_short,
    name_original,
    date_founded,
    date_dissolved,
    country_id,
    source_system,
    source_url,
    record_updated_at
  ) |>
  arrange(country_id, name, political_party_id)

crosswalk_csv <- parties |>
  transmute(
    political_party_id,
    partyfacts_id,
    country_iso3 = country,
    name_original = name,
    name_english,
    name_short,
    name_other,
    year_first,
    year_last,
    partyfacts_modified = modified,
    wikipedia_url = wikipedia,
    description,
    comment,
    partyfacts_download_url = partyfacts_core_url,
    downloaded_at_utc = partyfacts_downloaded_at
  ) |>
  arrange(country_iso3, name_original, partyfacts_id)

# Out
write_csv(contract_csv, "./data/constitutional/political_party/political_party.csv", na = "")
write_csv(crosswalk_csv, "./data/constitutional/political_party/political_party_partyfacts_crosswalk.csv", na = "")