# =============================================================================
# TWIN4DEM – person (France)
# Input : data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#           Open data of the Assemblée nationale ("Historique des députés"):
#           all deputies since 2002, government members since 2007 and many senators.
#           One JSON file per person (acteur/PAxxxx.json).
#         data/raw/institutional/person/ODSEN_GENERAL.csv, ODSEN_ELUSEN.csv
#           Open data of the Sénat (data.senat.fr): all senators and their mandates.
#           Senators with a mandate since 01.10.1998 are matched to the AMO30 persons
#           (same name + date of birth, or same last name + date of birth within 7 days);
#           senators without a match are added as new persons.
#         data/raw/institutional/person/fr_person_register.csv (ID register, read AND written)
# Output: data/institutional/person/person_v0_1_0.csv            (contract columns)
#         data/institutional/person/person_crosswalk_v0_1_0.csv  (source codes, Senate matricule, match type)
# ID rule: person_id = make_id("person", "FR_AN_<uid>"), e.g. FR_AN_PA1001
#          senators not in AMO30: make_id("person", "FR_SE_<matricule>"), e.g. FR_SE_83008P
#          ID register: a person keeps the code it got when it first appeared, even if it
#          later shows up in another source (e.g. a senator who becomes a deputy).
# =============================================================================

library(dplyr)
library(readr)
library(purrr)
library(jsonlite)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_zip        <- "data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"
contract_version <- "0_1_0"
output_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/person/person_crosswalk_v", contract_version, ".csv")
country_file     <- paste0("data/constitutional/country/country_v", contract_version, ".csv")
senate_general   <- "data/raw/institutional/person/ODSEN_GENERAL.csv"
senate_mandates  <- "data/raw/institutional/person/ODSEN_ELUSEN.csv"
data_state       <- "10.12.2026"   # download date of the source files
source_system    <- "Assemblée nationale open data (AMO30)"
source_senate    <- "Sénat open data (data.senat.fr)"
register_file    <- "data/raw/institutional/person/fr_person_register.csv"
senate_from      <- as.Date("1998-10-01")   # first Senate period in the chamber table
max_dob_diff     <- 7                       # days, for the fallback match


# 1. Unzip the person files into a temporary folder
if (!file.exists(input_zip)) {
  stop("Input file not found: ", input_zip, "\nFiles in that folder: ",
       paste(list.files(dirname(input_zip)), collapse = ", "))
}
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
files <- list.files(file.path(tmp, "json", "acteur"), pattern = "\\.json$", full.names = TRUE)
if (length(files) == 0) stop("No person files found after unzipping ", input_zip)
message(length(files), " person files")


# 2. Read one person file -> one row
# Empty fields in AMO30 are objects like {"@xsi:nil": "true"}; txt() turns them into NA.
txt <- function(x) if (is.character(x) && length(x) == 1 && x != "") x else NA_character_
as_list <- function(x) if (!is.null(names(x))) list(x) else x   # single mandate -> list of one

read_person <- function(f) {
  a  <- read_json(f)$acteur
  ec <- a$etatCivil
  mandats <- as_list(a$mandats$mandat)

  # district: most recent deputy mandate (department + constituency);
  # for persons who were only senators: the department of the most recent Senate mandate
  district <- NA_character_
  for (type in c("ASSEMBLEE", "SENAT")) {
    m <- keep(mandats, ~ .x$typeOrgane == type)
    if (length(m) == 0) next
    starts <- map_chr(m, ~ coalesce(txt(.x$dateDebut), ""))
    lieu <- m[[order(starts, decreasing = TRUE)[1]]]$election$lieu
    dep  <- txt(lieu$departement)
    num  <- txt(lieu$numDepartement)
    circ <- txt(lieu$numCirco)
    if (is.na(dep) && is.na(num)) next
    district <- paste0(if (!is.na(dep)) dep else "Département",
                       if (!is.na(num)) paste0(" (", num, ")") else "",
                       if (!is.na(circ)) paste0(", circonscription ", circ) else "")
    break
  }

  tibble(
    an_uid       = txt(a$uid$`#text`),
    first_name   = txt(ec$ident$prenom),
    last_name    = txt(ec$ident$nom),
    dob          = txt(ec$infoNaissance$dateNais),
    dod          = txt(ec$dateDeces),
    district     = district,
    office_types = paste(sort(intersect(map_chr(mandats, "typeOrgane"),
                                        c("ASSEMBLEE", "SENAT", "GOUVERNEMENT"))), collapse = "+")
  )
}

persons <- map(files, read_person, .progress = TRUE) |> list_rbind()


# 3. Prepare contract columns
person <- persons |>
  mutate(
    person_code       = paste0("FR_AN_", an_uid),
    person_id         = make_id("person", person_code),
    name              = trimws(paste(first_name, last_name)),
    country_id        = make_id("country", "FR"),
    influence         = NA_real_,
    dob               = as.Date(dob),
    dod               = as.Date(dod),
    source_system     = source_system,
    record_updated_at = to_iso_timestamp(data_state)
  )


# 3b. Senate: match senators to the AMO30 persons, add the others
# The Senate CSVs start with comment lines ("% ...") and are latin1-encoded.
# Columns are taken by position, so accents in the headers do not matter.
read_senate <- function(f, cols) {
  n_comment <- sum(startsWith(readLines(f, n = 50, encoding = "latin1"), "%"))
  x <- read_csv(f, skip = n_comment + 1, col_names = FALSE, locale = locale(encoding = "latin1"),
                col_types = cols(.default = col_character()))
  x <- x[, unlist(cols)]
  names(x) <- names(cols)
  x
}
to_date <- function(x) as.Date(substr(x, 1, 10))
norm    <- function(x) tolower(stringi::stri_trans_general(trimws(x), "Latin-ASCII"))

sen_general <- read_senate(senate_general, list(matricule = 1, last_name = 3, first_name = 4,
                                                dob = 6, dod = 7, district = 11)) |>
  mutate(dob = to_date(dob), dod = to_date(dod))
sen_mandates <- read_senate(senate_mandates, list(matricule = 1, mandate_id = 6,
                                                  start = 8, end_last_day = 11)) |>
  mutate(start = to_date(start), end_last_day = to_date(end_last_day))

# senators with at least one mandate in our period
senators <- sen_general |>
  filter(matricule %in% sen_mandates$matricule[is.na(sen_mandates$end_last_day) |
                                                 sen_mandates$end_last_day >= senate_from])

amo_keys <- person |> transmute(person_id, ln = norm(last_name), fn = norm(first_name), amo_dob = dob)
sen_keys <- senators |> transmute(matricule, ln = norm(last_name), fn = norm(first_name), dob)

# step 1: same first name, last name and date of birth
match_exact <- sen_keys |>
  inner_join(amo_keys, by = c("ln", "fn", "dob" = "amo_dob")) |>
  transmute(matricule, person_id, match_type = "exact")

# step 2: same last name, date of birth at most max_dob_diff days apart, only one candidate
match_close <- sen_keys |>
  filter(!matricule %in% match_exact$matricule) |>
  inner_join(amo_keys, by = "ln", relationship = "many-to-many") |>
  filter(!person_id %in% match_exact$person_id,
         !is.na(dob), !is.na(amo_dob), abs(as.numeric(dob - amo_dob)) <= max_dob_diff) |>
  group_by(matricule) |> filter(n() == 1) |> ungroup() |>
  transmute(matricule, person_id, match_type = "last name + date of birth +/- 7 days")

matches <- bind_rows(match_exact, match_close)
if (anyDuplicated(matches$person_id)) stop("Two senators matched to the same person")

message("Senate: ", nrow(senators), " senators since ", senate_from, ", ",
        nrow(match_exact), " matched exactly, ", nrow(match_close), " matched by last name + date of birth, ",
        nrow(senators) - nrow(matches), " added as new persons")
if (nrow(match_close) > 0) {
  message("Please check these matches:")
  print(match_close |>
          left_join(select(senators, matricule, sen_first = first_name, sen_last = last_name, sen_dob = dob), by = "matricule") |>
          left_join(select(person, person_id, amo_first = first_name, amo_last = last_name, amo_dob = dob), by = "person_id") |>
          select(matricule, sen_first, sen_last, sen_dob, amo_first, amo_last, amo_dob))
}

# matched persons: Senate matricule into the crosswalk; date of death from the Senate if AMO30 has none.
# For the fuzzy matches the date of birth differs by a few days; checked against Wikipedia
# (10.12.2026), the Senate date was right in every case -> take the Senate date there.
person <- person |>
  left_join(matches, by = "person_id") |>
  left_join(select(senators, matricule, sen_dob = dob, sen_dod = dod), by = "matricule") |>
  mutate(dob_source = case_when(match_type == "exact" | is.na(match_type) ~ if_else(is.na(dob), NA_character_, "AN"),
                                TRUE ~ "SE"),
         dob = if_else(!is.na(match_type) & match_type != "exact" & !is.na(sen_dob), sen_dob, dob),
         dod_source = case_when(!is.na(dod)     ~ "AN",
                                !is.na(sen_dod) ~ "SE"),
         dod = coalesce(dod, sen_dod)) |>
  select(-sen_dob, -sen_dod)

# senators without a match: new persons
new_senators <- senators |>
  filter(!matricule %in% matches$matricule) |>
  transmute(
    an_uid = NA_character_, first_name, last_name, dob, dod, district,
    office_types      = "SENAT",
    matricule, match_type = "new (Senate only)",
    dob_source        = if_else(is.na(dob), NA_character_, "SE"),
    dod_source        = if_else(is.na(dod), NA_character_, "SE"),
    person_code       = paste0("FR_SE_", matricule),
    person_id         = make_id("person", person_code),
    name              = trimws(paste(first_name, last_name)),
    country_id        = make_id("country", "FR"),
    influence         = NA_real_,
    source_system     = source_senate,
    record_updated_at = to_iso_timestamp(data_state)
  )

person <- bind_rows(person, new_senators)


# 3c. ID register: reuse the code a person got when it first appeared
# The register lists every person code ever given, with all known source IDs.
# On the first run it does not exist yet and is created from the codes above.
register <- if (file.exists(register_file)) {
  read_csv(register_file, col_types = cols(.default = col_character()))
} else {
  message("No ID register yet: creating ", register_file)
  tibble(person_code = character(), an_uid = character(), senate_matricule = character(),
         first_name = character(), last_name = character(), dob = character(), first_seen = character())
}

reg_an  <- register |> filter(!is.na(an_uid))           |> select(an_uid, code_an = person_code)
reg_sen <- register |> filter(!is.na(senate_matricule)) |> select(matricule = senate_matricule, code_sen = person_code)

person <- person |>
  left_join(reg_an,  by = "an_uid") |>
  left_join(reg_sen, by = "matricule")

# a person whose AMO30 ID and Senate ID point to two different codes in the register:
# two register entries are the same person -> must be merged by hand in the register
conflict <- filter(person, !is.na(code_an), !is.na(code_sen), code_an != code_sen)
if (nrow(conflict) > 0) {
  print(select(conflict, first_name, last_name, dob, an_uid, matricule, code_an, code_sen))
  stop("Persons with two codes in ", register_file, " (see above): merge the two rows by hand.")
}

person <- person |>
  mutate(new_in_register = is.na(code_an) & is.na(code_sen),
         person_code     = coalesce(code_an, code_sen, person_code),
         person_id       = make_id("person", person_code)) |>
  select(-code_an, -code_sen)
if (anyDuplicated(person$person_code)) stop("Two persons got the same code from ", register_file)

# update the register: add new persons and newly learned source IDs; never delete a row
register_new <- person |>
  transmute(person_code, an_uid, senate_matricule = matricule, first_name, last_name,
            dob = format(dob, "%Y-%m-%d")) |>
  left_join(select(register, person_code, old_an = an_uid, old_sen = senate_matricule, first_seen),
            by = "person_code") |>
  mutate(an_uid           = coalesce(an_uid, old_an),
         senate_matricule = coalesce(senate_matricule, old_sen),
         first_seen       = coalesce(first_seen, data_state)) |>
  select(-old_an, -old_sen)

gone <- anti_join(register, register_new, by = "person_code")
if (nrow(gone) > 0) message(nrow(gone), " persons in the register are no longer in the sources ",
                            "(kept in the register, not in the output)")
register_new <- bind_rows(register_new, gone) |> arrange(person_code)

dir.create(dirname(register_file), recursive = TRUE, showWarnings = FALSE)
write_csv(register_new, register_file, na = "")
message("ID register: ", sum(person$new_in_register), " new persons, ",
        sum(!person$new_in_register), " codes reused")


# 4. Check
stopifnot(
  "Some required fields are empty" =
    !anyNA(select(person, person_id, name, country_id, source_system, record_updated_at)),
  "person_id not unique" = !anyDuplicated(person$person_id),
  "dod before dob" = all(is.na(person$dob) | is.na(person$dod) | person$dod >= person$dob)
)

country <- read_csv(country_file, col_types = cols(.default = col_character()))
if (!all(person$country_id %in% country$country_id)) stop("country_id for FR not found in ", country_file)


# 5. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

person |>
  transmute(person_id, name, country_id, district, influence,
            dob = format(dob, "%Y-%m-%d"), dod = format(dod, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

person |>
  transmute(person_id, person_code, source = if_else(is.na(an_uid), "SE", "AN"),
            source_uid = coalesce(an_uid, matricule), an_uid, senate_matricule = matricule, match_type,
            first_name, last_name, dob = format(dob, "%Y-%m-%d"), dob_source, dod_source, office_types) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(person), " persons -> ", output_file)
print(count(person, source_system))
cat("without date of birth:", sum(is.na(person$dob)), "| with date of death:", sum(!is.na(person$dod)),
    "| without district:", sum(is.na(person$district)), "\n")
