# =============================================================================
# TWIN4DEM – party_leadership (all countries)
# Builds the party_leadership table from several sources.
#
# Sources: listed in `leadership_sources` below. Each source is an adapter script in
#   scripts/institutional/party_leadership_sources/ that reads raw data and leaves a
#   "standard leadership table" in an object called `leadership_table`.
#   To add a source (or a country): write the adapter, add one row to `leadership_sources`.
#   Nothing else in this script changes.
#
# Standard leadership table, one row per leadership window:
#   leadership_key       unique text key, source first; party_leadership_id =
#                        make_id("party_leadership", leadership_key)
#   person_source,       the person's source and ID in that source, as in the person
#   person_source_uid      crosswalk (FR_PL + Wikidata QID)
#   polpal_id            PolPaL ID of the party; political_party_id = make_id("polpal", polpal_id)
#   party_label          readable party name (crosswalk only)
#   role                 title in the source (crosswalk only: the contract has no roles)
#   top_leadership       TRUE = the party's top leadership (president, first/national
#                        secretary, co-leaders, interim and collegial leaderships, a secretary
#                        general who ran the party); FALSE = rows kept in the raw list only
#   valid_from, valid_to dates, half-open [valid_from, valid_to); empty = open-ended
#   from_precision,      day / month / year (crosswalk only)
#   to_precision
#   source_system, data_state (DD.MM.YYYY)
#   any further columns are kept in the crosswalk only.
#
# Selection:
#   - only top_leadership = TRUE
#   - only windows still running on or after leaders_from (valid_from is not clipped)
#   - groupings (entity_type GROUPING in the political_party crosswalk) only if
#     include_groupings = TRUE
# Rules: valid_from < valid_to; a deceased person's leadership ends at the latest the day
#   after death (open-ended ones are capped there, with a message).
#
# Output: data/institutional/party_leadership/party_leadership_v0_1_0.csv            (contract columns)
#         data/institutional/party_leadership/party_leadership_crosswalk_v0_1_0.csv  (sources, details)
# =============================================================================

library(dplyr)
library(readr)
library(purrr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

leadership_sources <- tribble(
  ~source, ~path,
  "FR_PL", "scripts/institutional/party_leadership_sources/fr_party_leaders.R"
)

leaders_from      <- as.Date("2000-01-01")   # same value as in person_sources/fr_party_leaders.R
include_groupings <- TRUE

contract_version <- "0_1_0"
party_file       <- paste0("data/constitutional/political_party/political_party_v", contract_version, ".csv")
party_cw_file    <- paste0("data/constitutional/political_party/political_party_crosswalk_v", contract_version, ".csv")
person_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
person_cw_file   <- paste0("data/institutional/person/person_crosswalk_v", contract_version, ".csv")
output_file      <- paste0("data/institutional/party_leadership/party_leadership_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/party_leadership/party_leadership_crosswalk_v", contract_version, ".csv")

std_cols <- c("leadership_key", "person_source", "person_source_uid", "polpal_id", "party_label",
              "role", "top_leadership", "valid_from", "valid_to", "from_precision", "to_precision",
              "source_system", "data_state")


# 1. Read the sources
read_leadership_source <- function(src, path) {
  if (!file.exists(path)) stop("Source ", src, ": file not found: ", path)
  env <- new.env()
  sys.source(path, envir = env)
  if (!exists("leadership_table", envir = env, inherits = FALSE)) stop(path, " did not create `leadership_table`")
  x <- env$leadership_table
  missing <- setdiff(std_cols, names(x))
  if (length(missing) > 0) stop("Source ", src, " lacks columns: ", paste(missing, collapse = ", "))
  x |>
    mutate(across(c(leadership_key, person_source, person_source_uid, polpal_id, party_label, role,
                    from_precision, to_precision, source_system, data_state), as.character),
           top_leadership = as.logical(top_leadership),
           across(c(valid_from, valid_to), as.Date),
           leadership_source = src)
}
pl_all <- map2(leadership_sources$source, leadership_sources$path, read_leadership_source) |> list_rbind()

if (anyNA(pl_all$leadership_key) || anyDuplicated(pl_all$leadership_key)) {
  print(filter(pl_all, leadership_key %in% leadership_key[duplicated(leadership_key)]) |>
          select(leadership_key, role, valid_from, valid_to))
  stop("leadership_key empty or not unique (see above)")
}
if (anyNA(pl_all$polpal_id) || anyNA(pl_all$top_leadership)) stop("polpal_id or top_leadership empty")
bad_order <- filter(pl_all, !is.na(valid_from), !is.na(valid_to), valid_from >= valid_to)
if (nrow(bad_order) > 0) {
  print(select(bad_order, leadership_key, role, valid_from, valid_to))
  stop("valid_from not before valid_to in the source (see above)")
}


# 2. Parties: ID, existence, entity type
parties  <- read_csv(party_file, col_types = cols(.default = col_character()))
party_cw <- read_csv(party_cw_file, col_types = cols(.default = col_character())) |>
  distinct(polpal_id, entity_type)
pl_all <- pl_all |>
  mutate(political_party_id = make_id("polpal", polpal_id)) |>
  left_join(party_cw, by = "polpal_id")
missing_party <- filter(pl_all, !political_party_id %in% parties$political_party_id)
if (nrow(missing_party) > 0) {
  print(count(missing_party, polpal_id, party_label))
  stop("Parties not found in ", party_file, " (see above)")
}


# 3. Selection
pl <- pl_all |>
  filter(top_leadership,
         is.na(valid_to) | valid_to > leaders_from,
         include_groupings | entity_type != "GROUPING")
message(nrow(pl_all), " rows in the sources -> ", nrow(pl), " selected (",
        sum(!pl_all$top_leadership), " not top leadership, ",
        sum(pl_all$top_leadership & !is.na(pl_all$valid_to) & pl_all$valid_to <= leaders_from),
        " ended before ", leaders_from,
        if (!include_groupings) paste0(", groupings excluded") else "", ")")


# 4. person_id from the person crosswalk (ID register)
persons <- read_csv(person_cw_file, col_types = cols(.default = col_character())) |>
  transmute(person_source = source, person_source_uid = source_uid, person_id)
pl <- left_join(pl, persons, by = c("person_source", "person_source_uid"))
if (anyNA(pl$person_id)) {
  print(filter(pl, is.na(person_id)) |> select(leadership_key, person_source, person_source_uid))
  stop(sum(is.na(pl$person_id)), " leaderships without a person in ", person_cw_file,
       ": add the source to person.R and run person.R first")
}


# 5. Death rule, IDs
person <- read_csv(person_file, col_types = cols(.default = col_character()))
pl <- pl |>
  left_join(transmute(person, person_id, name, dod = as.Date(dod)), by = "person_id") |>
  mutate(capped   = !is.na(dod) & (is.na(valid_to) | valid_to > dod + 1),
         valid_to = if_else(capped, dod + 1, valid_to))
if (any(pl$capped)) {
  message(sum(pl$capped), " leaderships capped at the day after death:")
  print(filter(pl, capped) |> select(name, party_label, role, valid_from, valid_to, dod))
}
empty <- filter(pl, !is.na(valid_from), !is.na(valid_to), valid_from >= valid_to)
if (nrow(empty) > 0) {
  print(select(empty, name, party_label, role, valid_from, valid_to, dod))
  stop("Leaderships that start after the death of the person (see above): check the source")
}

timestamps <- distinct(pl, data_state) |>
  mutate(record_updated_at = map_chr(data_state, to_iso_timestamp))
pl <- pl |>
  mutate(party_leadership_id = make_id("party_leadership", leadership_key)) |>
  left_join(timestamps, by = "data_state")


# 6. Checks
stopifnot(
  "party_leadership_id not unique" = !anyDuplicated(pl$party_leadership_id),
  "Some required fields are empty" =
    !anyNA(select(pl, party_leadership_id, person_id, political_party_id, source_system, record_updated_at)),
  "valid_from must be before valid_to" =
    all(is.na(pl$valid_from) | is.na(pl$valid_to) | pl$valid_from < pl$valid_to),
  "person missing in the person table" = all(pl$person_id %in% person$person_id)
)

# same person, same party, overlapping windows: allowed by the contract, but often a
# double entry (warning only)
overlap <- pl |>
  select(party_leadership_id, person_id, political_party_id, name, party_label, role, valid_from, valid_to) |>
  inner_join(pl |> select(person_id, political_party_id, id2 = party_leadership_id, role2 = role,
                          from2 = valid_from, to2 = valid_to),
             by = c("person_id", "political_party_id"), relationship = "many-to-many") |>
  filter(party_leadership_id < id2,
         coalesce(valid_from, as.Date("1000-01-01")) < coalesce(to2, as.Date("9999-12-31")),
         coalesce(from2, as.Date("1000-01-01")) < coalesce(valid_to, as.Date("9999-12-31")))
if (nrow(overlap) > 0) {
  warning(nrow(overlap), " pairs of overlapping windows of the same person in the same party. Please check:",
          call. = FALSE, immediate. = TRUE)
  print(select(overlap, name, party_label, role, valid_from, valid_to, role2, from2, to2), n = Inf, width = Inf)
}


# 7. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

pl |>
  arrange(political_party_id, valid_from) |>
  transmute(party_leadership_id, person_id, political_party_id,
            valid_from = format(valid_from, "%Y-%m-%d"), valid_to = format(valid_to, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

extra_cols <- setdiff(names(pl), c(std_cols, "leadership_source", "political_party_id", "entity_type",
                                   "person_id", "name", "dod", "capped", "party_leadership_id",
                                   "record_updated_at"))
pl |>
  arrange(party_label, valid_from) |>
  select(party_leadership_id, person_id, name, political_party_id, polpal_id, party = party_label,
         entity_type, leadership_key, person_source, person_source_uid, role,
         valid_from, valid_to, from_precision, to_precision, capped_at_death = capped,
         source_system, all_of(extra_cols)) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(pl), " leaderships of ", n_distinct(pl$person_id), " persons in ",
        n_distinct(pl$political_party_id), " parties -> ", output_file)
print(count(pl, party_label, entity_type, sort = TRUE), n = Inf)
