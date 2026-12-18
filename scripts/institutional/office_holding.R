# =============================================================================
# TWIN4DEM – office_holding (all countries)
# Builds the office_holding table from several sources.
#
# Sources: listed in `office_sources` below. Each source is an adapter script in
#   scripts/institutional/office_holding_sources/ that reads raw data and leaves a
#   "standard office table" in an object called `office_table`.
#   To add a source (or a country): write the adapter, add one row to `office_sources`.
#   Nothing else in this script changes.
#   Adapters can use cabinet_file, chamber_file and court_file defined below.
#
# Standard office table, one row per office (time window in one cabinet/chamber/court):
#   office_key               unique text key of the office, source first (FR_AN_<mandate uid>);
#                            office_holding_id = make_id("office_holding", office_key)
#   person_source,           the person's source and ID in that source, as in the person
#   person_source_uid          crosswalk (FR_AN + AMO30 ID, FR_SE + matricule, FR_CC + slug)
#   institution_type         cabinet / chamber / court
#   institution_instance_id  cabinet_id / chamber_id / court_id
#   instance_label           readable name of the instance (for the crosswalk and the summary)
#   role, is_head
#   start, end_last_day      dates; end_last_day = last day in office (empty = still in office)
#   start_with_instance      TRUE: the office starts with its instance (French PM)
#   source_system, data_state (DD.MM.YYYY)
#   seat_key                 optional: the seat the office belongs to (e.g. a constituency),
#                            so that predecessor and successor can be linked; empty = no seat
#   any further columns are kept in the crosswalk only.
#
# Rules (same for all sources):
#   - valid_to = end_last_day + 1 (half-open interval).
#   - Every office is clipped to the term of its cabinet / chamber / court.
#   - A deceased person's office ends at the latest the day after death.
#   - Handovers: sources sometimes give as end date the day on which the next office starts
#     (not the last day in office), so that two offices overlap by exactly one day. The earlier
#     office then ends when the next one starts, if (1) the same person moves to another role
#     in the same cabinet/chamber/court, or (2) the next office is on the same seat (seat_key).
#     Only overlaps of exactly one day are corrected; longer ones are kept and listed.
#   - A one-day office that another office of the same person replaces on the same day (an
#     office renamed on its first day) is dropped.
#   - Offices that lie completely outside their instance are dropped.
#
# Output: data/institutional/office_holding/office_holding_v0_1_0.csv            (contract columns)
#         data/institutional/office_holding/office_holding_crosswalk_v0_1_0.csv  (sources, details)
# =============================================================================

library(dplyr)
library(readr)
library(purrr)
library(jsonlite)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

office_sources <- tribble(
  ~source,     ~path,
  "FR_AMO30",  "scripts/institutional/office_holding_sources/fr_amo30.R",
  "FR_SENATE", "scripts/institutional/office_holding_sources/fr_senate.R",
  "FR_CC",     "scripts/institutional/office_holding_sources/fr_cc.R"
)

contract_version <- "0_1_0"
cabinet_file     <- paste0("data/constitutional/cabinet/cabinet_v", contract_version, ".csv")
chamber_file     <- paste0("data/constitutional/chamber/chamber_v", contract_version, ".csv")
court_file       <- paste0("data/constitutional/court/court_v", contract_version, ".csv")
person_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
person_cw_file   <- paste0("data/institutional/person/person_crosswalk_v", contract_version, ".csv")
output_file      <- paste0("data/institutional/office_holding/office_holding_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/office_holding/office_holding_crosswalk_v", contract_version, ".csv")

std_cols <- c("office_key", "person_source", "person_source_uid", "institution_type",
              "institution_instance_id", "instance_label", "role", "is_head", "start", "end_last_day",
              "start_with_instance", "source_system", "data_state")


# 1. Read the sources
read_office_source <- function(src, path) {
  if (!file.exists(path)) stop("Source ", src, ": file not found: ", path)
  env <- new.env()
  sys.source(path, envir = env)
  if (!exists("office_table", envir = env, inherits = FALSE)) stop(path, " did not create `office_table`")
  x <- env$office_table
  missing <- setdiff(std_cols, names(x))
  if (length(missing) > 0) stop("Source ", src, " lacks columns: ", paste(missing, collapse = ", "))
  if (!"seat_key" %in% names(x)) x$seat_key <- NA_character_
  x |>
    mutate(across(c(office_key, person_source, person_source_uid, institution_type,
                    institution_instance_id, instance_label, role, source_system, data_state,
                    seat_key), as.character),
           across(c(is_head, start_with_instance), as.logical),
           across(c(start, end_last_day), as.Date),
           office_source = src)
}
oh <- map2(office_sources$source, office_sources$path, read_office_source) |> list_rbind()

if (anyNA(oh$office_key) || anyDuplicated(oh$office_key)) stop("office_key empty or not unique")
bad_type <- setdiff(oh$institution_type, c("cabinet", "chamber", "court"))
if (length(bad_type) > 0) stop("Unknown institution_type: ", paste(bad_type, collapse = ", "))


# 2. person_id from the person crosswalk (ID register)
persons <- read_csv(person_cw_file, col_types = cols(.default = col_character())) |>
  transmute(person_source = source, person_source_uid = source_uid, person_id)
oh <- left_join(oh, persons, by = c("person_source", "person_source_uid"))
if (anyNA(oh$person_id)) {
  print(count(filter(oh, is.na(person_id)), office_source, person_source))
  stop(sum(is.na(oh$person_id)), " offices without a person in ", person_cw_file, ": run person.R first")
}


# 3. Clip to the term of the cabinet / chamber / court
read_instances <- function(file, type, id_col) {
  read_csv(file, col_types = cols(.default = col_character())) |>
    transmute(institution_type = type, institution_instance_id = .data[[id_col]],
              inst_from = as.Date(valid_from), inst_to = as.Date(valid_to))
}
instances <- bind_rows(
  read_instances(cabinet_file, "cabinet", "cabinet_id"),
  read_instances(chamber_file, "chamber", "chamber_id"),
  if (file.exists(court_file)) read_instances(court_file, "court", "court_id")
)
oh <- left_join(oh, instances, by = c("institution_type", "institution_instance_id"))
if (anyNA(oh$inst_from)) {
  print(count(filter(oh, is.na(inst_from)), office_source, institution_type, instance_label))
  stop("Offices whose cabinet/chamber/court is not in the contract tables (see above).")
}

oh <- oh |>
  mutate(valid_from = if_else(start_with_instance, inst_from, pmax(start, inst_from)),
         valid_to   = end_last_day + 1,
         valid_to   = case_when(is.na(inst_to)  ~ valid_to,             # instance still running
                                is.na(valid_to) ~ inst_to,              # office open, instance ended
                                TRUE            ~ pmin(valid_to, inst_to)))


# 4. Death rule, empty intervals, IDs
# Sources sometimes end the mandate of a deceased person one day too late (end = day after
# death). The contract allows valid_to = day after death at the latest -> cap there.
person <- read_csv(person_file, col_types = cols(.default = col_character()))
oh <- oh |>
  left_join(transmute(person, person_id, dod = as.Date(dod)), by = "person_id") |>
  mutate(capped   = !is.na(dod) & (is.na(valid_to) | valid_to > dod + 1),
         valid_to = if_else(capped, dod + 1, valid_to))
if (any(oh$capped)) message(sum(oh$capped), " offices capped at the day after death")

# Handovers with an overlap of exactly one day (see rules above).
# For each office: is there another office in the same group that starts on its last day?
one_day_overlap <- function(x, by) {
  x |>
    filter(!is.na(valid_to), if_all(all_of(by), ~ !is.na(.x))) |>
    select(office_key, all_of(by), valid_from, valid_to) |>
    inner_join(x |> select(next_key = office_key, all_of(by), next_from = valid_from),
               by = by, relationship = "many-to-many") |>
    filter(next_key != office_key, next_from > valid_from, next_from == valid_to - 1) |>
    distinct(office_key, new_to = next_from)
}
fix_person <- one_day_overlap(oh, c("person_id", "institution_instance_id"))
fix_seat   <- one_day_overlap(oh, c("seat_key", "institution_instance_id"))
fix <- bind_rows(mutate(fix_person, handover = "same person"),
                 mutate(fix_seat,   handover = "same seat")) |>
  group_by(office_key, new_to) |>
  summarise(handover = paste(sort(unique(handover)), collapse = " + "), .groups = "drop")
oh <- oh |>
  left_join(fix, by = "office_key") |>
  mutate(valid_to = coalesce(new_to, valid_to)) |>
  select(-new_to)
message(nrow(fix), " offices end one day earlier at a handover (",
        nrow(fix_person), " same person, ", nrow(fix_seat), " same seat)")

# Renamed office on the same day: a row of exactly one day and another row of the same person
# in the same cabinet/chamber/court that starts on the same day and lasts longer (e.g. a
# ministry renamed on its first day). The one-day row is dropped.
same_day <- oh |>
  filter(!is.na(valid_to), valid_to == valid_from + 1) |>
  select(office_key, person_id, institution_instance_id, valid_from, role) |>
  inner_join(oh |> select(other_key = office_key, person_id, institution_instance_id,
                          valid_from, other_to = valid_to, other_role = role),
             by = c("person_id", "institution_instance_id", "valid_from")) |>
  filter(other_key != office_key, is.na(other_to) | other_to > valid_from + 1) |>
  distinct(office_key, .keep_all = TRUE)
if (nrow(same_day) > 0) {
  message("Dropped ", nrow(same_day), " one-day offices replaced on the same day by another office of the same person:")
  print(select(same_day, valid_from, role, other_role), n = Inf, width = Inf)
  oh <- anti_join(oh, same_day, by = "office_key")
}

# longer overlaps (same person or same seat): kept, listed for checking
long_overlap <- function(x, by, what) {
  x |>
    filter(if_all(all_of(by), ~ !is.na(.x))) |>
    select(office_key, all_of(by), role, valid_from, valid_to) |>
    inner_join(x |> select(next_key = office_key, all_of(by), role2 = role, from2 = valid_from, to2 = valid_to),
               by = by, relationship = "many-to-many") |>
    filter(office_key < next_key,
           valid_from < coalesce(to2, as.Date("9999-12-31")),
           from2 < coalesce(valid_to, as.Date("9999-12-31"))) |>
    mutate(overlap = what)
}
long <- bind_rows(long_overlap(oh, c("person_id", "institution_instance_id"), "same person"),
                  long_overlap(oh, c("seat_key", "institution_instance_id"), "same seat"))
if (nrow(long) > 0) {
  message(nrow(long), " pairs of offices still overlap (same person or same seat). ",
          "Kept as they are, please check (e.g. a minister holding two portfolios at once):")
  print(select(long, overlap, role, valid_from, valid_to, role2, from2, to2), n = Inf, width = Inf)
}

empty <- filter(oh, !is.na(valid_to), valid_from >= valid_to)
if (nrow(empty) > 0) {
  message("Dropped ", nrow(empty), " offices that lie completely outside their cabinet/chamber/court:")
  print(select(empty, office_key, role, start, end_last_day, instance_label))
  oh <- anti_join(oh, empty, by = "office_key")
}

timestamps <- distinct(oh, data_state) |>
  mutate(record_updated_at = map_chr(data_state, to_iso_timestamp))
oh <- oh |>
  mutate(office_holding_id = make_id("office_holding", office_key)) |>
  left_join(timestamps, by = "data_state")


# 5. Checks
stopifnot(
  "office_holding_id not unique" = !anyDuplicated(oh$office_holding_id),
  "Some required fields are empty" =
    !anyNA(select(oh, office_holding_id, person_id, institution_instance_id, institution_type,
                  source_system, record_updated_at)),
  "valid_from must be before valid_to" = all(is.na(oh$valid_to) | oh$valid_from < oh$valid_to),
  "office outside its cabinet/chamber/court" =
    all(oh$valid_from >= oh$inst_from & (is.na(oh$inst_to) | (!is.na(oh$valid_to) & oh$valid_to <= oh$inst_to)))
)

missing_person <- setdiff(oh$person_id, person$person_id)
if (length(missing_person) > 0) stop(length(missing_person), " persons missing in ", person_file)

# a deceased person may not hold an office (end at the latest the day after death)
dead <- oh |>
  filter(!is.na(dod), is.na(valid_to) | valid_to > dod + 1) |>
  left_join(select(person, person_id, name), by = "person_id")
if (nrow(dead) > 0) { print(select(dead, name, dod, role, valid_from, valid_to)); stop("Offices after death (see above).") }


# 6. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

oh |>
  arrange(institution_type, valid_from, person_id) |>
  transmute(office_holding_id, person_id, institution_instance_id, institution_type,
            role, is_head,
            valid_from = format(valid_from, "%Y-%m-%d"), valid_to = format(valid_to, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

extra_cols <- setdiff(names(oh), c(std_cols, "office_source", "person_id", "inst_from", "inst_to",
                                   "dod", "capped", "valid_from", "valid_to", "office_holding_id",
                                   "record_updated_at", "seat_key", "handover"))
oh |>
  left_join(select(person, person_id, name), by = "person_id") |>
  arrange(institution_type, valid_from, name) |>
  select(office_holding_id, person_id, name, office_key, person_source, person_source_uid,
         institution_type, instance = instance_label, seat_key, role, is_head,
         source_start = start, source_end_last_day = end_last_day, valid_from, valid_to,
         shortened_at_handover = handover, source_system, all_of(extra_cols)) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(oh), " offices -> ", output_file)
print(count(oh, institution_type, inst_from, instance_label) |> select(-inst_from), n = Inf)
print(count(oh, institution_type, role = sub(":.*", "", role), sort = TRUE), n = Inf)
