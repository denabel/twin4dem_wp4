# =============================================================================
# TWIN4DEM – person (all countries)
# Builds the person table from several sources and keeps the person codes stable.
#
# Sources: listed in `person_sources` below, in order of priority. Each source delivers
#   a "standard source table" (columns below), either
#   - from an adapter script in scripts/institutional/person_sources/ that reads raw
#     data and leaves the table in an object called `source_table`, or
#   - directly as a CSV in that format (for hand-made sources).
#   To add a source (or a country): write the adapter or the CSV, add one row to
#   `person_sources`. Nothing else in this script changes.
#
# Standard source table, one row per person in that source:
#   country        ISO2 code (FR, CZ, HU, NL)
#   source         short code, country first: FR_AN, FR_SE, FR_CC, later e.g. CZ_PSP
#   source_uid     the person's ID in that source (unique within the source)
#   first_name, last_name, dob, dod (dates), district (free text, may be empty),
#   office_types   free text, e.g. "ASSEMBLEE+GOUVERNEMENT"
#   source_system  name of the source for the contract column
#   data_state     download / collection date, DD.MM.YYYY
#
# Matching (only within the same country), source by source in the order of the list:
#   1. same first name, last name and date of birth as a person from an earlier source
#   2. else same last name, fitting first name (equal, or one the beginning of the other:
#      Jean ~ Jean-Louis) and date of birth at most max_dob_diff days apart, if there is
#      exactly one such person (the first name keeps twins apart: Jean-Louis and Bernard
#      Debré, both born 30.09.1944)
#   3. else a new person.
#   Names are compared without accents and case. A person keeps name, source_system
#   and data_state of the source it first appeared in (its "primary" record).
#   District and date of death: the first one found in the order of the list, so an
#   empty field of the primary record is filled from a later source.
#   dob_wins_on_close_match = TRUE: for matches of type 2 that source's date of birth is
#   taken (Senate: checked against Wikipedia on 10.12.2026, the Senate date was right in
#   every case).
#
# ID rule: person_code = "<source>_<source_uid>" of the primary record (FR_AN_PA1001,
#          FR_SE_83008P, FR_CC_guy-canivet); person_id = make_id("person", person_code).
# ID register (data/raw/institutional/person/person_register.csv, read AND written; until
#   Dec 2026 fr_person_register.csv, which is read once if the new file does not exist yet):
#   one row per source ID with the person code it belongs to. A person keeps the code it
#   got when it first appeared, even if it later shows up in another source; rows are
#   never deleted.
#
# Output: data/institutional/person/person_v0_1_0.csv            (contract columns)
#         data/institutional/person/person_crosswalk_v0_1_0.csv  (one row per source ID)
# =============================================================================

library(dplyr)
library(readr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

person_sources <- tribble(
  ~source, ~type,    ~path,                                                ~dob_wins_on_close_match,
  "FR_AN", "script", "scripts/institutional/person_sources/fr_amo30.R",   FALSE,
  "FR_SE", "script", "scripts/institutional/person_sources/fr_senate.R",  TRUE
  , "FR_CC", "csv",  "data/raw/institutional/person/fr_cc_persons.csv",   FALSE
  , "FR_PL", "script", "scripts/institutional/person_sources/fr_party_leaders.R", FALSE
)

contract_version <- "0_1_0"
output_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/person/person_crosswalk_v", contract_version, ".csv")
country_file     <- paste0("data/constitutional/country/country_v", contract_version, ".csv")
register_file    <- "data/raw/institutional/person/person_register.csv"
old_register     <- "data/raw/institutional/person/fr_person_register.csv"   # name until Dec 2026
max_dob_diff     <- 7   # days, for match type 2

std_cols <- c("country", "source", "source_uid", "first_name", "last_name", "dob", "dod",
              "district", "office_types", "source_system", "data_state")
norm <- function(x) tolower(stringi::stri_trans_general(trimws(x), "Latin-ASCII"))
# first names fit if equal or one is the beginning of the other, ignoring hyphens and
# spaces ("Jean" ~ "Jean-Louis", "Jean Pierre" ~ "Jean-Pierre"); "Jean-Louis" !~ "Bernard"
first_names_fit <- function(a, b) {
  a <- gsub("[- ]", "", a); b <- gsub("[- ]", "", b)
  !is.na(a) & !is.na(b) & (a == b | startsWith(a, b) | startsWith(b, a))
}


# 1. Read the sources
read_source <- function(src, type, path) {
  if (!file.exists(path)) stop("Source ", src, ": file not found: ", path)
  x <- if (type == "script") {
    env <- new.env()
    sys.source(path, envir = env)
    if (!exists("source_table", envir = env, inherits = FALSE)) stop(path, " did not create `source_table`")
    env$source_table
  } else {
    read_csv(path, col_types = cols(.default = col_character()))
  }
  missing <- setdiff(std_cols, names(x))
  if (length(missing) > 0) stop("Source ", src, " lacks columns: ", paste(missing, collapse = ", "))
  x <- x |>
    select(all_of(std_cols)) |>
    mutate(across(-c(dob, dod), as.character),
           dob = as.Date(dob), dod = as.Date(dod))
  if (any(x$source != src)) stop("Source ", src, ": column `source` holds other values")
  if (anyNA(x$source_uid) || anyDuplicated(x$source_uid)) stop("Source ", src, ": source_uid empty or not unique")
  x
}


if (anyDuplicated(person_sources$source)) stop("Two sources in person_sources have the same code")

# 2. Match source by source
records <- NULL   # one row per source record, with the person it belongs to (pk = primary code)
for (i in seq_len(nrow(person_sources))) {
  s  <- person_sources[i, ]
  st <- read_source(s$source, s$type, s$path) |>
    mutate(order = i, ln = norm(last_name), fn = norm(first_name))

  if (is.null(records)) {
    match_exact <- match_close <- tibble(source_uid = character(), pk = character())
  } else {
    known <- records |> distinct(pk, country, ln, fn, p_dob = dob)   # all name variants per person
    known_close <- rename(known, fn_known = fn)

    # type 1: same first name, last name and date of birth
    match_exact <- st |>
      inner_join(known, by = c("country", "ln", "fn", "dob" = "p_dob"), relationship = "many-to-many") |>
      distinct(source_uid, pk)

    # type 2: same last name, fitting first name, date of birth at most max_dob_diff days apart, only one candidate
    match_close <- st |>
      filter(!source_uid %in% match_exact$source_uid) |>
      inner_join(known_close, by = c("country", "ln"), relationship = "many-to-many") |>
      filter(!pk %in% match_exact$pk,
             !is.na(dob), !is.na(p_dob), abs(as.numeric(dob - p_dob)) <= max_dob_diff,
             first_names_fit(fn, fn_known)) |>
      distinct(source_uid, pk) |>
      group_by(source_uid) |> filter(n() == 1) |> ungroup()
  }

  matches <- bind_rows(mutate(match_exact, match_type = "exact"),
                       mutate(match_close, match_type = paste0("last name + date of birth +/- ", max_dob_diff, " days")))
  if (anyDuplicated(matches$source_uid) || anyDuplicated(matches$pk)) {
    print(filter(matches, source_uid %in% source_uid[duplicated(source_uid)] | pk %in% pk[duplicated(pk)]))
    stop("Source ", s$source, ": ambiguous matches (see above)")
  }

  new <- st |>
    left_join(matches, by = "source_uid") |>
    mutate(match_type = coalesce(match_type, "primary"),
           pk         = coalesce(pk, paste0(source, "_", source_uid)),
           dob_wins   = s$dob_wins_on_close_match & match_type != "primary" & match_type != "exact")
  records <- bind_rows(records, new)

  message(s$source, ": ", nrow(st), " persons, ", nrow(match_exact), " matched exactly, ",
          nrow(match_close), " matched by last name + date of birth, ", sum(new$match_type == "primary"), " new")
  if (nrow(match_close) > 0) {
    message("Please check these matches:")
    print(new |> filter(match_type != "primary", match_type != "exact") |>
            select(source_uid, first_name, last_name, dob, pk) |>
            left_join(records |> filter(match_type == "primary") |>
                        select(pk, first_primary = first_name, last_primary = last_name, dob_primary = dob),
                      by = "pk"))
  }
}


# 3. ID register: reuse the code a person got when it first appeared
register_cols <- c("person_code", "source", "source_uid", "first_name", "last_name", "dob", "first_seen")
register <- if (file.exists(register_file)) {
  read_csv(register_file, col_types = cols(.default = col_character()))
} else if (file.exists(old_register)) {
  message("Reading the old register ", old_register, " (from now on: ", register_file, ")")
  read_csv(old_register, col_types = cols(.default = col_character()))
} else {
  message("No ID register yet: creating ", register_file)
  tibble(!!!setNames(rep(list(character()), length(register_cols)), register_cols))
}
# old layout (until Dec 2026): one column per source (an_uid, senate_matricule) -> one row per source ID
if (!"source" %in% names(register)) {
  message("Converting the ID register to one row per source ID (codes stay the same)")
  register <- bind_rows(
    register |> filter(!is.na(an_uid))           |> mutate(source = "FR_AN", source_uid = an_uid),
    register |> filter(!is.na(senate_matricule)) |> mutate(source = "FR_SE", source_uid = senate_matricule)
  ) |> select(all_of(register_cols))
}

# Reused source IDs: does a known source ID now belong to someone else? Compared with the
# name and date of birth stored in the register for that source ID.
#   last name AND date of birth differ -> stop (probably a different person)
#   only one of them differs           -> warning (e.g. name change, corrected date)
# Dates count as different if more than max_dob_diff days apart; empty values are not compared.
id_check <- records |>
  select(source, source_uid, first_name, last_name, dob) |>
  inner_join(register |> select(source, source_uid, person_code, reg_first = first_name,
                                reg_last = last_name, reg_dob = dob),
             by = c("source", "source_uid")) |>
  mutate(reg_dob   = as.Date(reg_dob),
         name_diff = !is.na(reg_last) & !is.na(last_name) & norm(last_name) != norm(reg_last),
         dob_diff  = !is.na(reg_dob) & !is.na(dob) & abs(as.numeric(dob - reg_dob)) > max_dob_diff) |>
  filter(name_diff | dob_diff)
if (nrow(id_check) > 0) {
  print(id_check |> select(source, source_uid, person_code, reg_first, reg_last, reg_dob,
                           first_name, last_name, dob), n = Inf, width = Inf)
  if (any(id_check$name_diff & id_check$dob_diff)) {
    stop("Source IDs above now belong to a person with a different last name AND date of birth ",
         "than in ", register_file, ". The source may reuse IDs. Check, then either correct the ",
         "register row or give the new person a new source_uid.")
  }
  warning(nrow(id_check), " source IDs (above) have a different last name or date of birth than in the ",
          "register. Codes are kept; please check.", call. = FALSE, immediate. = TRUE)
}

codes <- records |>
  select(pk, source, source_uid) |>
  inner_join(select(register, source, source_uid, reg_code = person_code), by = c("source", "source_uid")) |>
  distinct(pk, reg_code)
conflict <- codes |> group_by(pk) |> filter(n() > 1) |> ungroup()
if (nrow(conflict) > 0) {
  print(conflict)
  stop("Persons with two codes in ", register_file, " (see above): merge the rows by hand.")
}

# Merged by hand: if source records that the matching kept apart have the same code in the
# register, they become one person. The record from the source highest in the list stays
# the primary one.
merge_map <- records |> filter(match_type == "primary") |>
  inner_join(codes, by = "pk") |>
  group_by(reg_code) |> filter(n() > 1) |> arrange(order, .by_group = TRUE) |>
  mutate(pk_keep = first(pk)) |> ungroup() |>
  filter(pk != pk_keep) |> select(pk, pk_keep)
if (nrow(merge_map) > 0) {
  message(nrow(merge_map), " persons merged by hand in the register, please check the names:")
  print(merge_map |>
          left_join(records |> filter(match_type == "primary") |>
                      select(pk_keep = pk, first_name, last_name, dob), by = "pk_keep") |>
          left_join(records |> filter(match_type == "primary") |>
                      select(pk, merged_first = first_name, merged_last = last_name, merged_dob = dob), by = "pk"),
        width = Inf)
  records <- records |>
    left_join(merge_map, by = "pk") |>
    mutate(match_type = if_else(!is.na(pk_keep) & match_type == "primary", "register", match_type),
           pk = coalesce(pk_keep, pk)) |>
    select(-pk_keep)
  # the Senate date-of-birth rule also applies to records joined via the register, if the
  # dates are at most max_dob_diff days apart (as for a type-2 match)
  keep_dob <- records |> filter(match_type == "primary") |> select(pk, keep_dob = dob)
  records <- records |>
    left_join(keep_dob, by = "pk") |>
    left_join(select(person_sources, source, dwin = dob_wins_on_close_match), by = "source") |>
    mutate(dob_wins = if_else(match_type == "register",
                              dwin & !is.na(dob) & !is.na(keep_dob) & dob != keep_dob &
                                abs(as.numeric(dob - keep_dob)) <= max_dob_diff,
                              dob_wins)) |>
    select(-keep_dob, -dwin)
  codes <- records |>
    select(pk, source, source_uid) |>
    inner_join(select(register, source, source_uid, reg_code = person_code), by = c("source", "source_uid")) |>
    distinct(pk, reg_code)
}

# 4. One row per person
primary <- records |> filter(match_type == "primary")
dob_override <- records |> filter(dob_wins, !is.na(dob)) |>
  group_by(pk) |> slice_min(order, n = 1) |> ungroup() |> select(pk, dob_new = dob, dob_src_new = source)
dod_first <- records |> filter(!is.na(dod)) |>
  group_by(pk) |> slice_min(order, n = 1) |> ungroup() |> select(pk, dod_new = dod, dod_source = source)
# district: from the primary record; if it has none, from the next source (in list order) that has one
district_first <- records |> filter(!is.na(district), district != "") |>
  group_by(pk) |> slice_min(order, n = 1) |> ungroup() |> select(pk, district_new = district, district_source = source)

person <- primary |>
  select(pk, country, first_name, last_name, dob, district, source_system, data_state, primary_source = source) |>
  left_join(dob_override, by = "pk") |>
  left_join(dod_first, by = "pk") |>
  left_join(district_first, by = "pk") |>
  mutate(dob_source = case_when(!is.na(dob_new) ~ dob_src_new,
                                !is.na(dob)     ~ primary_source),
         dob        = coalesce(dob_new, dob),
         dod        = dod_new,
         district   = district_new) |>
  select(-dob_new, -dob_src_new, -dod_new, -district_new)


# 5. Person codes and updated ID register

person <- person |>
  left_join(codes, by = "pk") |>
  mutate(new_in_register = is.na(reg_code),
         person_code     = coalesce(reg_code, pk),
         person_id       = make_id("person", person_code),
         country_id      = make_id("country", country),
         name            = trimws(paste(first_name, last_name)),
         influence       = NA_real_,
         record_updated_at = to_iso_timestamp(data_state)) |>
  select(-reg_code)
if (anyDuplicated(person$person_code)) stop("Two persons got the same code from ", register_file)

records <- records |> left_join(select(person, pk, person_code, person_id), by = "pk")

# update the register: add new source IDs; never delete a row
# name and date of birth as in that source record (used for the reused-ID check next time)
register_new <- records |>
  transmute(person_code, source, source_uid, first_name, last_name,
            dob = format(dob, "%Y-%m-%d"), seen_now = data_state) |>
  left_join(select(register, source, source_uid, first_seen), by = c("source", "source_uid")) |>
  mutate(first_seen = coalesce(first_seen, seen_now)) |>
  select(all_of(register_cols))

gone <- anti_join(register, register_new, by = c("source", "source_uid"))
if (nrow(gone) > 0) message(nrow(gone), " source IDs in the register are no longer in the sources ",
                            "(kept in the register, not in the output)")
register_new <- bind_rows(register_new, gone) |> arrange(person_code, source)



# 6. Check
stopifnot(
  "Some required fields are empty" =
    !anyNA(select(person, person_id, name, country_id, source_system, record_updated_at)),
  "person_id not unique" = !anyDuplicated(person$person_id),
  "dod before dob" = all(is.na(person$dob) | is.na(person$dod) | person$dod >= person$dob)
)

country <- read_csv(country_file, col_types = cols(.default = col_character()))
missing_country <- setdiff(unique(person$country), unique(person$country[person$country_id %in% country$country_id]))
if (length(missing_country) > 0) stop("Countries not found in ", country_file, ": ", paste(missing_country, collapse = ", "))


# 7. Write (only after all checks passed, so a failed run leaves the register unchanged)
dir.create(dirname(register_file), recursive = TRUE, showWarnings = FALSE)
write_csv(register_new, register_file, na = "")
message("ID register: ", sum(person$new_in_register), " new persons, ",
        sum(!person$new_in_register), " codes reused")

dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

person |>
  transmute(person_id, name, country_id, district, influence,
            dob = format(dob, "%Y-%m-%d"), dod = format(dod, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

records |>
  left_join(select(person, pk, dob_source, dod_source, district_source), by = "pk") |>
  arrange(person_code, order) |>
  transmute(person_id, person_code, country, source, source_uid, match_type,
            first_name, last_name, dob = format(dob, "%Y-%m-%d"), dob_source, dod_source,
            district_source, office_types) |>
  write_csv(crosswalk_file, na = "")

# Possible duplicates (warning only): same country, same last name and birth year,
# different persons, and never in the same source (two different IDs in one source are
# two different persons, e.g. Michèle and Pierre André in AMO30). Typical cause: dates of
# birth more than max_dob_diff days apart between two sources. Only if it really is the
# same person: merge by hand in the register (give both source IDs the same person_code).
# Otherwise do nothing.
person_sources_used <- records |> distinct(person_code, source)
possible_dup <- person |>
  mutate(ln = norm(last_name), yob = format(dob, "%Y")) |>
  filter(!is.na(yob)) |>
  select(person_code, country, ln, yob)
possible_dup <- possible_dup |>
  inner_join(possible_dup, by = c("country", "ln", "yob"), suffix = c("_1", "_2"),
             relationship = "many-to-many") |>
  filter(person_code_1 < person_code_2) |>
  anti_join(person_sources_used |>
              inner_join(person_sources_used, by = "source", suffix = c("_1", "_2"),
                         relationship = "many-to-many"),
            by = c("person_code_1", "person_code_2")) |>
  select(person_code_1, person_code_2) |>
  left_join(select(person, person_code_1 = person_code, first_1 = first_name, last_1 = last_name, dob_1 = dob),
            by = "person_code_1") |>
  left_join(select(person, person_code_2 = person_code, first_2 = first_name, last_2 = last_name, dob_2 = dob),
            by = "person_code_2")
if (nrow(possible_dup) > 0) {
  warning(nrow(possible_dup), " pairs of persons from different sources look like possible duplicates ",
          "(same country, last name and birth year). Please check:", call. = FALSE, immediate. = TRUE)
  print(possible_dup, n = Inf, width = Inf)
}

message("Done: ", nrow(person), " persons -> ", output_file)
print(count(person, country, source_system))
cat("without date of birth:", sum(is.na(person$dob)), "| with date of death:", sum(!is.na(person$dod)),
    "| without district:", sum(is.na(person$district)), "\n")
