# =============================================================================
# TWIN4DEM – political_party (from PolPaL)
# Inputs (data/raw/constitutional/political_party/):
#   - PolPaL entities                      -> parties, names, countries
#   - PolPaL linkage PolPaL <-> PartyFacts -> to find PartyFacts years
#   - PartyFacts core parties              -> year_last for the period filter
#   - Wikidata party dates                 -> exact founding/dissolution dates
#                                             (see download_wikidata_party_dates.R)
#   - polpal_manual_active_in_period.csv   -> manual decision for parties
#                                             without any other information
#   - polpal_manual_dates.csv              -> checked dates that override Wikidata
# Study period: 1997-06-12 until today
# Output: data/constitutional/political_party/political_party_v0_1_0.csv
#         + crosswalk with all PolPaL/PartyFacts/Wikidata details
# ID rules: political_party_id = make_id("polpal", <polpalId>)
#           country_id         = make_id("country", <ISO2>)
# =============================================================================

library(dplyr)
library(readr)
library(tidyr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

raw_dir <- "data/raw/constitutional/political_party/"

entities_file   <- paste0(raw_dir, "PolPaL_entities_2026-11-23_13-56.csv")
linkage_file    <- paste0(raw_dir, "PolPaL_partyfacts-coreparties-2023_2026-11-23_13-57.csv")
partyfacts_file <- paste0(raw_dir, "partyfacts-core-parties_2026-11-23.csv")
wikidata_file   <- paste0(raw_dir, "wikidata_party_dates_2026-11-26.csv")
manual_file       <- paste0(raw_dir, "polpal_manual_active_in_period.csv")
manual_dates_file <- paste0(raw_dir, "polpal_manual_dates.csv")

# Study period: from the start of the first chamber in the data until today
period_start <- as.Date("1997-06-12")

# Data state for record_updated_at / source_system (latest download)
data_state        <- "26.11.2026"
source_system_txt <- "PolPaL entities 2026-11-23; dates: Wikidata 2026-11-26"

contract_version <- "0_1_0"
output_file    <- paste0("data/constitutional/political_party/political_party_v", contract_version, ".csv")
crosswalk_file <- paste0("data/constitutional/political_party/political_party_crosswalk_v", contract_version, ".csv")
country_file   <- paste0("data/constitutional/country/country_v", contract_version, ".csv")

# 1. Read (everything as text)
entities   <- read_csv(entities_file,   col_types = cols(.default = col_character()))
linkage    <- read_csv(linkage_file,    col_types = cols(.default = col_character()))
partyfacts <- read_csv(partyfacts_file, col_types = cols(.default = col_character()))
wikidata   <- read_csv(wikidata_file,   col_types = cols(.default = col_character()))
manual     <- read_csv2(manual_file,    col_types = cols(.default = col_character()))
manual_dates <- read_csv2(manual_dates_file, col_types = cols(.default = col_character()))


# 2a. Select parties and assign one TWIN4DEM country
# PolPaL uses ISO3 codes; our country IDs use ISO2
iso3_to_iso2 <- c(CZE = "CZ", HUN = "HU", FRA = "FR", NLD = "NL")

party_country <- entities |>
  filter(entityType %in% c("PARTY", "GROUPING")) |>
  select(polpalId, countries) |>
  separate_longer_delim(countries, delim = "||") |>
  filter(countries %in% names(iso3_to_iso2)) |>
  group_by(polpalId) |>
  summarise(n_countries = n(), country_iso3 = first(countries), .groups = "drop")

if (any(party_country$n_countries > 1)) {
  stop("Some parties belong to more than one TWIN4DEM country: ",
       paste(party_country$polpalId[party_country$n_countries > 1], collapse = ", "))
}

parties <- entities |>
  filter(entityType %in% c("PARTY", "GROUPING")) |>
  inner_join(select(party_country, polpalId, country_iso3), by = "polpalId") |>
  mutate(iso2 = unname(iso3_to_iso2[country_iso3]))


# 2b. Information on when each party was active

# (1) Wikidata: exact dates only (precision 11 = day)
#     founding    = earliest exact inception date
#     dissolution = latest exact dissolution date
earliest_exact <- function(date, precision) {
  d <- date[precision %in% "11" & !is.na(date)]
  if (length(d) == 0) as.Date(NA) else min(d)
}
latest_exact <- function(date, precision) {
  d <- date[precision %in% "11" & !is.na(date)]
  if (length(d) == 0) as.Date(NA) else max(d)
}
all_values <- function(date_text, precision) {
  keep <- !is.na(date_text)
  if (!any(keep)) return(NA_character_)
  paste(unique(paste0(substr(date_text[keep], 1, 10), " (p", precision[keep], ")")),
        collapse = " | ")
}

wd_dates <- wikidata |>
  mutate(
    inception_date = as.Date(substr(inception, 1, 10)),
    dissolved_date = as.Date(substr(dissolved, 1, 10))
  ) |>
  group_by(wikidataId) |>
  summarise(
    wd_founded       = earliest_exact(inception_date, inceptionPrecision),
    wd_dissolved     = latest_exact(dissolved_date, dissolvedPrecision),
    wd_inception_all = all_values(inception, inceptionPrecision),
    wd_dissolved_all = all_values(dissolved, dissolvedPrecision),
    .groups = "drop"
  )

# Wikidata items used by more than one PolPaL party (e.g. predecessor and
# successor with the same Wikidata item) cannot be assigned reliably -> not used.
# Groupings that share their Wikidata item with a party never use it
# (the item describes the party, not the alliance).
shared_wd <- parties |>
  filter(entityType == "PARTY", !is.na(wikidataId)) |>
  count(wikidataId) |>
  filter(n > 1) |>
  pull(wikidataId)

party_qids <- parties |>
  filter(entityType == "PARTY", !is.na(wikidataId)) |>
  pull(wikidataId)

# (2) PartyFacts years via the PolPaL linkage
pf_years <- linkage |>
  filter(!is.na(polpalId)) |>
  select(polpalId, partyfacts_id = entryEntityId) |>
  inner_join(select(partyfacts, partyfacts_id, year_first, year_last),
             by = "partyfacts_id") |>
  group_by(polpalId) |>
  summarise(
    partyfacts_ids      = paste(partyfacts_id, collapse = "|"),
    pf_year_first       = paste(year_first, collapse = "|"),
    pf_year_last        = paste(year_last, collapse = "|"),
    pf_active_in_period = any(is.na(year_last) |
                                as.integer(year_last) >= as.integer(format(period_start, "%Y"))),
    .groups = "drop"
  )

# (3) Manual decision for parties without any other information
#     (and manual date corrections, see polpal_manual_dates.csv)
manual_decision <- manual |>
  transmute(polpalId,
            manual_active_in_period = active_in_period == "TRUE",
            manual_note = note)

# Combine. Order of sources for the period decision:
#   1. Wikidata exact dissolution date (if not shared), corrected by manual dates
#   2. PartyFacts year_last
#   3. manual decision
parties <- parties |>
  left_join(wd_dates, by = "wikidataId") |>
  left_join(pf_years, by = "polpalId") |>
  left_join(manual_decision, by = "polpalId") |>
  left_join(rename(manual_dates, md_founded = date_founded,
                   md_dissolved = date_dissolved, date_note = note),
            by = "polpalId") |>
  mutate(
    wd_shared    = !is.na(wikidataId) &
                   (wikidataId %in% shared_wd |
                   (entityType == "GROUPING" & wikidataId %in% party_qids)),
    wd_founded   = if_else(wd_shared, as.Date(NA), wd_founded),
    wd_dissolved = if_else(wd_shared, as.Date(NA), wd_dissolved),
    # manual date corrections override Wikidata
    wd_founded   = coalesce(as.Date(md_founded), wd_founded),
    wd_dissolved = coalesce(as.Date(md_dissolved), wd_dissolved),
    info_source = case_when(
      !is.na(wd_dissolved)            ~ "wikidata",
      !is.na(pf_active_in_period)     ~ "partyfacts",
      !is.na(manual_active_in_period) ~ "manual",
      TRUE                            ~ "missing"
    ),
    active_in_period = case_when(
      info_source == "wikidata"   ~ wd_dissolved > period_start,
      info_source == "partyfacts" ~ pf_active_in_period,
      info_source == "manual"     ~ manual_active_in_period
    )
  )

# Stop if a party has no information at all
if (any(parties$info_source == "missing")) {
  print(select(filter(parties, info_source == "missing"), polpalId, nameShort, country_iso3))
  stop("Parties without time information (see above) – add them to ", manual_file)
}


# 2c. Keep parties active in the study period and build IDs
# Dates: exact (day-precision) Wikidata dates or manual corrections; otherwise empty
# (= unknown, as allowed by the contract). All values go to the crosswalk.
parties_out <- parties |>
  filter(active_in_period) |>
  mutate(
    political_party_id = make_id("polpal", polpalId),
    country_id         = make_id("country", iso2),
    name_display       = trimws(coalesce(nameEnglish, name)),
    date_founded       = format(wd_founded, "%Y-%m-%d"),
    date_dissolved     = format(wd_dissolved, "%Y-%m-%d"),
    source_system      = source_system_txt,
    record_updated_at  = to_iso_timestamp(data_state)
  )


# 3. Check
stopifnot(
  "A polpalId appears more than once" = !anyDuplicated(parties_out$polpalId),
  "A party has no name" = !anyNA(parties_out$name_display)
)

# Founding must be before dissolution
bad_dates <- parties_out |>
  filter(!is.na(wd_founded), !is.na(wd_dissolved), wd_founded >= wd_dissolved)
if (nrow(bad_dates) > 0) {
  print(select(bad_dates, polpalId, nameShort, date_founded, date_dissolved))
  stop("Founding date is not before dissolution date (see above).")
}

# Same name twice in one country? (not an error, but worth a look)
same_name <- parties_out |>
  group_by(iso2, name_display) |>
  filter(n() > 1) |>
  ungroup()
if (nrow(same_name) > 0) {
  print(select(same_name, polpalId, iso2, name_display))
  warning("Some parties share a name within a country (see above).")
}

# Foreign key check: every country_id must exist in the country table
country <- read_csv(country_file, col_types = cols(.default = col_character()))
missing_country <- anti_join(parties_out, country, by = "country_id")
if (nrow(missing_country) > 0) {
  stop("Country missing in ", country_file, ": ",
       paste(unique(missing_country$iso2), collapse = ", "))
}


# 4. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

# Delivery file – only the contract's columns, in the contract's order
parties_out |>
  transmute(
    political_party_id,
    name = name_display,
    date_founded,
    date_dissolved,
    country_id,
    source_system,
    record_updated_at
  ) |>
  arrange(country_id, name) |>
  write_csv(output_file, na = "")

# Crosswalk – everything else, keyed by political_party_id
parties_out |>
  transmute(
    political_party_id,
    polpal_id     = polpalId,
    country_iso3,
    entity_type   = entityType,
    name_short    = nameShort,
    name_english  = nameEnglish,
    name_original = name,
    info_source,
    partyfacts_ids,
    pf_year_first,
    pf_year_last,
    wikidata_id   = wikidataId,
    wd_shared,
    wd_inception_all,
    wd_dissolved_all,
    date_note,
    manual_note,
    wikipedia_url = wikipediaUrl
  ) |>
  arrange(country_iso3, polpal_id) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(parties_out), " parties -> ", output_file, " + crosswalk")
print(count(parties_out, info_source))