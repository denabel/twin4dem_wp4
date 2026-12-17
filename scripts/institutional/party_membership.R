# =============================================================================
# TWIN4DEM – party_membership (France)
# Source: Assemblée nationale open data (AMO30), organ type PARPOL
#         = "rattachement financier": the party a deputy names every year for the
#           public party financing. Available from 12/2012 on, deputies only.
#           This is not formal membership.
#
# Input : data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#         data/raw/institutional/party_membership/fr_amo_parpol_polpal.csv
#           (manual mapping: AMO30 party uid -> PolPaL id; empty polpal_id = no party)
#         data/constitutional/political_party/political_party_crosswalk_v0_1_0.csv  (polpal_id -> political_party_id, entity_type)
#         data/institutional/person/person_v0_1_0.csv
#         data/institutional/person/person_crosswalk_v0_1_0.csv     (AMO30 ID -> person_id)
# Output: data/institutional/party_membership/party_membership_v0_1_0.csv            (contract columns)
#         data/institutional/party_membership/party_membership_crosswalk_v0_1_0.csv  (names, AMO30 labels, sources)
#
# Rules:
#   - AMO30 dateFin is the last day -> valid_to = dateFin + 1 (half-open interval).
#   - Consecutive records of the same person for the same PolPaL party are merged into
#     one window (AMO30 has one record per financing year).
#   - AMO30 parties without a PolPaL id (overseas parties, "non rattaché", ...) get no row.
#   - include_groupings: some AMO30 financing labels map to a PolPaL GROUPING, not a party
#     (Ensemble, UDI, Front de Gauche). Set to FALSE to drop these rows (open WP5 question).
#   - max_gap_days: gaps up to this length between two windows of the same party are
#     closed (re-elected deputies are otherwise "without party" from the election until
#     the next yearly record in December). Set to 0 to keep the gaps.
#   - Membership ends at the latest the day after death (contract rule).
# ID rule: party_membership_id = make_id("party_membership", "FR_AN_<uid of the first AMO30 record of the window>")
# =============================================================================

library(dplyr)
library(readr)
library(purrr)
library(jsonlite)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

include_groupings <- TRUE    # FALSE = only real parties (PolPaL entity_type "PARTY")
max_gap_days      <- 200     # close gaps up to this length between two windows of the same party
# (re-elected deputies: AMO30 ends the record with the legislature and
#  starts the next one in December). 0 = keep all gaps.

input_zip        <- "data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"
mapping_file     <- "data/raw/institutional/party_membership/fr_amo_parpol_polpal.csv"
contract_version <- "0_1_0"
party_cw_file    <- paste0("data/constitutional/political_party/political_party_crosswalk_v", contract_version, ".csv")
person_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
person_cw_file   <- paste0("data/institutional/person/person_crosswalk_v", contract_version, ".csv")
output_file      <- paste0("data/institutional/party_membership/party_membership_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/party_membership/party_membership_crosswalk_v", contract_version, ".csv")
data_state       <- "11.12.2026"
source_system    <- "Assemblée nationale open data (AMO30, rattachement financier)"


# 1. Unzip
if (!file.exists(input_zip)) stop("Input file not found: ", input_zip)
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
json_dir <- file.path(tmp, "json")

txt <- function(x) if (is.character(x) && length(x) == 1 && x != "") x else NA_character_
as_list <- function(x) if (!is.null(names(x))) list(x) else x


# 2. Read AMO30: party organs and the PARPOL records of every person
read_party <- function(f) {
  o <- read_json(f)$organe
  if (o$codeType != "PARPOL") return(NULL)
  tibble(amo_party_uid = txt(o$uid), amo_label = txt(o$libelle), amo_abbrev = txt(o$libelleAbrev))
}
amo_parties <- list.files(file.path(json_dir, "organe"), full.names = TRUE) |>
  map(read_party, .progress = TRUE) |> list_rbind()

read_records <- function(f) {
  a <- read_json(f)$acteur
  m <- keep(as_list(a$mandats$mandat), ~ .x$typeOrgane == "PARPOL")
  if (length(m) == 0) return(NULL)
  tibble(record_uid    = map_chr(m, ~ txt(.x$uid)),
         an_uid        = txt(a$uid$`#text`),
         amo_party_uid = map_chr(m, ~ txt(.x$organes$organeRef)),
         start         = map_chr(m, ~ txt(.x$dateDebut)),
         end_last_day  = map_chr(m, ~ txt(.x$dateFin)))
}
records <- list.files(file.path(json_dir, "acteur"), full.names = TRUE) |>
  map(read_records, .progress = TRUE) |> list_rbind() |>
  mutate(across(c(start, end_last_day), as.Date))


# 3. Map AMO30 parties -> PolPaL -> political_party_id
mapping <- read_delim(mapping_file, delim = ";", col_types = cols(.default = col_character()))
new_parties <- anti_join(amo_parties, mapping, by = "amo_party_uid")
if (nrow(new_parties) > 0) {
  print(new_parties)
  stop("AMO30 parties missing in ", mapping_file, " (see above): add them (empty polpal_id = no party)")
}

party_cw <- read_csv(party_cw_file, col_types = cols(.default = col_character())) |>
  distinct(polpal_id, political_party_id, entity_type, polpal_short = name_short)

mapping <- mapping |>
  filter(!is.na(polpal_id)) |>
  select(amo_party_uid, polpal_id) |>
  left_join(party_cw, by = "polpal_id")
if (anyNA(mapping$political_party_id)) stop("PolPaL ids not found in ", party_cw_file, ": ",
                                            paste(mapping$polpal_id[is.na(mapping$political_party_id)], collapse = ", "))

pm <- records |>
  inner_join(mapping, by = "amo_party_uid") |>          # drops "no party" records
  left_join(select(amo_parties, amo_party_uid, amo_abbrev), by = "amo_party_uid")
if (!include_groupings) pm <- filter(pm, entity_type == "PARTY")


# 4. Merge consecutive records of the same party into one window
#    A new window starts when the party changes or when the gap to the previous
#    record is longer than max_gap_days. Shorter gaps of the same party are closed.
pm <- pm |>
  mutate(valid_from = start, valid_to = end_last_day + 1) |>
  arrange(an_uid, valid_from) |>
  group_by(an_uid) |>
  mutate(prev_to    = lag(valid_to),
         prev_party = lag(political_party_id),
         gap_days   = as.numeric(valid_from - prev_to),
         new_window = is.na(prev_party) | political_party_id != prev_party |
           (!is.na(gap_days) & gap_days > max_gap_days),
         bridged    = !new_window & !is.na(gap_days) & gap_days > 0,
         window     = cumsum(new_window)) |>
  group_by(an_uid, window) |>
  summarise(political_party_id = first(political_party_id),
            polpal_id          = first(polpal_id),
            polpal_short       = first(polpal_short),
            entity_type        = first(entity_type),
            amo_parties        = paste(unique(amo_abbrev), collapse = "+"),
            first_record_uid   = first(record_uid),
            n_records          = n(),
            n_gaps_closed      = sum(bridged),
            valid_from         = min(valid_from),
            valid_to           = if (anyNA(valid_to)) as.Date(NA) else max(valid_to),
            .groups = "drop")

# overlaps between different parties: the earlier window ends when the next one starts
pm <- pm |>
  arrange(an_uid, valid_from) |>
  group_by(an_uid) |>
  mutate(next_from = lead(valid_from),
         cut       = !is.na(next_from) & (is.na(valid_to) | valid_to > next_from),
         valid_to  = if_else(cut, next_from, valid_to)) |>
  ungroup()
if (any(pm$cut)) message(sum(pm$cut), " windows shortened because the next party starts earlier")


# 5. person_id, death rule, IDs
persons <- read_csv(person_cw_file, col_types = cols(.default = col_character())) |>
  filter(source == "FR_AN") |>
  transmute(an_uid = source_uid, person_id)
pm <- left_join(pm, persons, by = "an_uid")
if (anyNA(pm$person_id)) stop(sum(is.na(pm$person_id)), " windows without a person in ", person_cw_file,
                              ": run person.R first")

person <- read_csv(person_file, col_types = cols(.default = col_character()))
pm <- pm |>
  left_join(transmute(person, person_id, name, dod = as.Date(dod)), by = "person_id") |>
  mutate(capped   = !is.na(dod) & (is.na(valid_to) | valid_to > dod + 1),
         valid_to = if_else(capped, dod + 1, valid_to))
if (any(pm$capped)) message(sum(pm$capped), " windows capped at the day after death")

empty <- filter(pm, !is.na(valid_to), valid_from >= valid_to)
if (nrow(empty) > 0) {
  message("Dropped ", nrow(empty), " empty windows:")
  print(select(empty, name, amo_parties, valid_from, valid_to))
  pm <- filter(pm, is.na(valid_to) | valid_from < valid_to)
}

pm <- pm |>
  mutate(party_membership_id = make_id("party_membership", paste0("FR_AN_", first_record_uid)),
         source_system       = source_system,
         record_updated_at   = to_iso_timestamp(data_state))


# 6. Checks
overlaps <- pm |>
  inner_join(select(pm, person_id, id_b = party_membership_id, from_b = valid_from, to_b = valid_to),
             by = "person_id", relationship = "many-to-many") |>
  filter(party_membership_id != id_b,
         valid_from < coalesce(to_b, as.Date("9999-12-31")),
         from_b < coalesce(valid_to, as.Date("9999-12-31")))
stopifnot(
  "party_membership_id not unique"     = !anyDuplicated(pm$party_membership_id),
  "Some required fields are empty"     = !anyNA(select(pm, party_membership_id, person_id, political_party_id,
                                                       source_system, record_updated_at)),
  "valid_from must be before valid_to" = all(is.na(pm$valid_to) | pm$valid_from < pm$valid_to),
  "Overlapping memberships"            = nrow(overlaps) == 0,
  "Membership after death"             = all(is.na(pm$dod) | (!is.na(pm$valid_to) & pm$valid_to <= pm$dod + 1))
)
missing_person <- setdiff(pm$person_id, person$person_id)
if (length(missing_person) > 0) stop(length(missing_person), " persons missing in ", person_file)


# 7. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

pm |>
  arrange(valid_from, person_id) |>
  transmute(party_membership_id, person_id, political_party_id,
            valid_from = format(valid_from, "%Y-%m-%d"), valid_to = format(valid_to, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

pm |>
  arrange(name, valid_from) |>
  transmute(party_membership_id, person_id, name, an_uid, political_party_id, polpal_id, polpal_short,
            entity_type, amo_parties, n_records, n_gaps_closed, first_record_uid,
            shortened_by_next = cut, capped_at_death = capped, valid_from, valid_to) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(pm), " memberships of ", n_distinct(pm$person_id), " persons -> ", output_file,
        if (include_groupings) "" else " (groupings excluded)",
        "; ", sum(pm$n_gaps_closed), " gaps of the same party closed (max_gap_days = ", max_gap_days, ")")
print(count(pm, polpal_short, entity_type, sort = TRUE), n = Inf)