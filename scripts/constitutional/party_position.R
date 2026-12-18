# =============================================================================
# TWIN4DEM – party_position (from ParlGov cabinets via PolPaL linkage)
# Inputs (data/raw/constitutional/party_position/):
#   - parlgov_view_cabinet_2024.csv            -> cabinets x parties, cabinet_party flag
#   - PolPaL_parlgov-cabinets-2024_*.csv       -> ParlGov party_id -> polpalId
#   - party_position_manual.csv                -> corrections, toleration, cabinets after ParlGov
# Position rules:
#   majority    = party in cabinet
#   independent = party tolerates the cabinet (manual file only)
#   opposition  = any other party with seats (as listed by ParlGov / manual file)
# Study period: 1997-06-12 until today
# Output: data/constitutional/party_position/party_position_v0_1_0.csv
# ID rules: party_position_id  = make_id("party_position", <polpalId>, <valid_from>)
#           political_party_id = make_id("polpal", <polpalId>)
# =============================================================================

library(dplyr)
library(readr)
library(tidyr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

raw_dir <- "data/raw/constitutional/party_position/"

parlgov_file <- paste0(raw_dir, "parlgov_view_cabinet_2024.csv")
linkage_file <- paste0(raw_dir, "PolPaL_parlgov-cabinets-2024_2026-11-30_13-41.csv")
manual_file  <- paste0(raw_dir, "party_position_manual.csv")

period_start <- as.Date("1997-06-12")
countries    <- c("CZE", "FRA", "HUN", "NLD")

# From these dates on, only the manual file is used (ParlGov rows dropped)
manual_from <- c(FRA = "2022-06-19")   # ParlGov Borne II misses the NUPES parties

data_state        <- "01.12.2026"
source_system_txt <- "ParlGov 2024 via PolPaL linkage; manual additions"

contract_version <- "0_1_0"
output_file <- paste0("data/constitutional/party_position/party_position_v", contract_version, ".csv")
party_file  <- paste0("data/constitutional/political_party/political_party_v", contract_version, ".csv")


# 1. Read (everything as text)
parlgov <- read_csv(parlgov_file, col_types = cols(.default = col_character()))
linkage <- read_csv(linkage_file, col_types = cols(.default = col_character()))
manual  <- read_csv2(manual_file, col_types = cols(.default = col_character()))


# 2. Link ParlGov rows (cabinet x party) to PolPaL IDs
linkage_small <- linkage |>
  filter(countrycodePolpal %in% countries) |>
  mutate(start_date = format(as.Date(paste(entryYear, entryMonth, entryDay, sep = "-")),
                             "%Y-%m-%d")) |>
  select(country = countrycodePolpal, start_date, party_id = entryEntityId, polpalId)

pg <- parlgov |>
  filter(country_name_short %in% countries) |>
  rename(country = country_name_short) |>
  left_join(linkage_small, by = c("country", "start_date", "party_id")) |>
  # Drop rows without polpalId:
  #  - placeholders (none, one-seat, etc, divers droite/gauche/centre, ex-dro)
  #  - MIM (Martinique, 1-2 seats, not in PolPaL)
  #  - AOV for Kok I (1994-98, not linked in PolPaL; only 1997-98 in our period)
  filter(!is.na(polpalId)) |>
  transmute(country,
            start_date = as.Date(start_date),
            polpalId,
            position = if_else(cabinet_party == "1", "majority", "opposition"),
            until    = as.Date(NA),
            source   = "parlgov")


# 2b. France: use the cabinet start dates of our own cabinet table where ParlGov differs
#     (ParlGov date -> our date; e.g. Philippe I starts 2017-05-15, not 2017-06-14)
fr_date_fix <- c("2002-05-07" = "2002-05-06",   # Raffarin I
                 "2004-03-30" = "2004-03-31",   # Raffarin III
                 "2007-05-18" = "2007-05-17",   # Fillon I
                 "2014-08-26" = "2014-08-25",   # Valls II
                 "2017-06-14" = "2017-05-15",   # Philippe I
                 "2017-06-21" = "2017-06-19",   # Philippe II
                 "2022-05-20" = "2022-05-16")   # Borne
pg <- pg |>
  mutate(start_date = if_else(country == "FRA" & format(start_date) %in% names(fr_date_fix),
                              as.Date(fr_date_fix[format(start_date)]),
                              start_date))


# 3. Combine with the manual file
man <- manual |>
  transmute(country,
            start_date = as.Date(start_date),
            polpalId,
            position,
            until  = as.Date(until),
            source = "manual")

# 3a. Drop ParlGov rows where only the manual file counts
for (cn in names(manual_from)) {
  pg <- filter(pg, !(country == cn & start_date >= as.Date(manual_from[[cn]])))
}

# 3b. Manual rows replace ParlGov rows for the same cabinet and party (overrides)
rows <- pg |>
  anti_join(man, by = c("country", "start_date", "polpalId")) |>
  bind_rows(man)


# 4. Cabinet periods: a cabinet ends when the next one in the same country starts
cabinets <- rows |>
  distinct(country, start_date) |>
  arrange(country, start_date) |>
  group_by(country) |>
  mutate(end_date = lead(start_date)) |>   # NA for the last cabinet (= still in office)
  ungroup() |>
  filter(is.na(end_date) | end_date > period_start)

rows <- rows |>
  inner_join(cabinets, by = c("country", "start_date"))

# 4a. Split rows with 'until': position until that date, opposition afterwards
rows <- bind_rows(
  filter(rows, is.na(until)),
  rows |> filter(!is.na(until)) |> mutate(end_date = until),
  rows |> filter(!is.na(until)) |> mutate(start_date = until, position = "opposition")
) |>
  select(-until)


# 5. Time windows per party: merge consecutive cabinets with the same position
positions <- rows |>
  # one position per cabinet and party (majority > independent > opposition)
  group_by(country, start_date, end_date, polpalId) |>
  summarise(position = case_when(any(position == "majority")    ~ "majority",
                                 any(position == "independent") ~ "independent",
                                 TRUE                           ~ "opposition"),
            source = paste(sort(unique(source)), collapse = "+"),
            .groups = "drop") |>
  arrange(polpalId, start_date) |>
  group_by(polpalId) |>
  mutate(
    # new window if: first cabinet, position changes, or gap to previous cabinet
    new_window = is.na(lag(position)) |
      position != lag(position) |
      start_date != lag(end_date),
    window = cumsum(new_window)
  ) |>
  group_by(country, polpalId, window, position) |>
  summarise(
    valid_from = min(start_date),
    valid_to   = if (any(is.na(end_date))) as.Date(NA) else max(end_date),
    n_cabinets = n(),
    source     = paste(sort(unique(unlist(strsplit(source, "\\+")))), collapse = "+"),
    .groups = "drop"
  ) |>
  mutate(valid_from = pmax(valid_from, period_start))


# 6. IDs and contract columns
positions_out <- positions |>
  mutate(
    party_position_id  = make_id("party_position", polpalId, format(valid_from, "%Y-%m-%d")),
    political_party_id = make_id("polpal", polpalId),
    source_system      = source_system_txt,
    record_updated_at  = to_iso_timestamp(data_state)
  )


# 7. Checks
stopifnot(
  "party_position_id not unique" = !anyDuplicated(positions_out$party_position_id),
  "valid_from not before valid_to" =
    all(is.na(positions_out$valid_to) | positions_out$valid_from < positions_out$valid_to)
)

# No overlapping windows for the same party
overlaps <- positions_out |>
  inner_join(positions_out, by = "polpalId", suffix = c("_a", "_b"), relationship = "many-to-many") |>
  filter(party_position_id_a != party_position_id_b,
         valid_from_a < coalesce(valid_to_b, as.Date("9999-12-31")),
         valid_from_b < coalesce(valid_to_a, as.Date("9999-12-31")))
if (nrow(overlaps) > 0) {
  print(select(overlaps, polpalId, valid_from_a, valid_to_a, position_a,
               valid_from_b, valid_to_b, position_b))
  stop("Overlapping positions for the same party (see above).")
}

# Foreign key check: every party must exist in the political_party table.
# Parties that are not there (not active in the study period according to
# political_party_polpal.R) are dropped and listed.
party <- read_csv(party_file, col_types = cols(.default = col_character()))
missing_party <- anti_join(positions_out, party, by = "political_party_id")
if (nrow(missing_party) > 0) {
  print(select(missing_party, country, polpalId, position, valid_from, valid_to))
  message("Dropped (party not in ", party_file, "): see above.")
  positions_out <- semi_join(positions_out, party, by = "political_party_id")
}


# 8. Write (only the contract's columns, in the contract's order)
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

positions_out |>
  arrange(country, polpalId, valid_from) |>
  transmute(
    party_position_id,
    political_party_id,
    position,
    valid_from = format(valid_from, "%Y-%m-%d"),
    valid_to   = format(valid_to, "%Y-%m-%d"),
    source_system,
    record_updated_at
  ) |>
  write_csv(output_file, na = "")

message("Done: ", nrow(positions_out), " position windows -> ", output_file)
print(count(positions_out, country, position))

