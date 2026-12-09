# =============================================================================
# TWIN4DEM – office_holding (France)
# Part 1: government offices (institution_type = "cabinet"), since Fillon I (2007)
#
# Input : data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#         data/constitutional/cabinet/cabinet_v0_1_0.csv
#         data/institutional/person/person_v0_1_0.csv
#         data/raw/institutional/office_holding/fr_cabinet_amo_government.csv
#           (manual mapping: cabinet code <-> AMO30 government uid, one row per cabinet)
# Output: data/institutional/office_holding/office_holding_v0_1_0.csv            (contract columns)
#         data/institutional/office_holding/office_holding_crosswalk_v0_1_0.csv  (names, sources)
#
# Rules:
#   - One row per office in AMO30 of type MINISTERE (Ministre, Ministre délégué,
#     Secrétaire d'État, Premier ministre, ...); "en mission" is not a government office.
#   - Each office belongs to an AMO30 government; the mapping file links that
#     government to our cabinet (no common key exists: our cabinet table comes from
#     Wikipedia, AMO30 has its own numbers). New governments need a new row there.
#   - AMO30 dateFin is the last day in office -> valid_to = dateFin + 1 (half-open interval).
#   - Every office is clipped to the term of its cabinet. The prime minister starts
#     with the cabinet (our cabinet start = appointment of the PM).
# ID rule: office_holding_id = make_id("office_holding", "FR_AN_<mandate uid>")
# =============================================================================

library(dplyr)
library(readr)
library(purrr)
library(jsonlite)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_zip        <- "data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"
contract_version <- "0_1_0"
cabinet_file     <- paste0("data/constitutional/cabinet/cabinet_v", contract_version, ".csv")
person_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
output_file      <- paste0("data/institutional/office_holding/office_holding_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/office_holding/office_holding_crosswalk_v", contract_version, ".csv")
data_state       <- "09.12.2026"
source_system    <- "Assemblée nationale open data (AMO30)"
mapping_file     <- "data/raw/institutional/office_holding/fr_cabinet_amo_government.csv"


# 1. Unzip
if (!file.exists(input_zip)) stop("Input file not found: ", input_zip)
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
json_dir <- file.path(tmp, "json")

txt <- function(x) if (is.character(x) && length(x) == 1 && x != "") x else NA_character_
as_list <- function(x) if (!is.null(names(x))) list(x) else x


# 2. Organs: governments and ministries
read_organ <- function(f) {
  o <- read_json(f)$organe
  if (!o$codeType %in% c("GOUVERNEMENT", "MINISTERE")) return(NULL)
  tibble(organ_uid    = txt(o$uid),
         organ_type   = o$codeType,
         organ_label  = txt(o$libelle),
         organ_short  = txt(o$libelleAbrege),
         parent_uid   = txt(o$organeParent),
         organ_start  = txt(o$viMoDe$dateDebut),
         organ_end    = txt(o$viMoDe$dateFin))
}
organs <- list.files(file.path(json_dir, "organe"), full.names = TRUE) |>
  map(read_organ, .progress = TRUE) |> list_rbind()

governments <- filter(organs, organ_type == "GOUVERNEMENT") |>
  transmute(gov_uid = organ_uid, gov_start = as.Date(organ_start))
ministries  <- filter(organs, organ_type == "MINISTERE") |>
  transmute(ministry_uid = organ_uid, ministry_label = organ_label,
            ministry_short = organ_short, gov_uid = parent_uid)


# 3. Offices: MINISTERE mandates of all persons
read_offices <- function(f) {
  a <- read_json(f)$acteur
  m <- keep(as_list(a$mandats$mandat), ~ .x$typeOrgane == "MINISTERE")
  if (length(m) == 0) return(NULL)
  tibble(mandate_uid  = map_chr(m, ~ txt(.x$uid)),
         an_uid       = txt(a$uid$`#text`),
         quality      = map_chr(m, ~ txt(.x$infosQualite$codeQualite)),
         ministry_uid = map_chr(m, ~ txt(.x$organes$organeRef)),
         start        = map_chr(m, ~ txt(.x$dateDebut)),
         end_last_day = map_chr(m, ~ txt(.x$dateFin)))
}
offices <- list.files(file.path(json_dir, "acteur"), full.names = TRUE) |>
  map(read_offices, .progress = TRUE) |> list_rbind() |>
  filter(quality != "en mission") |>
  left_join(ministries, by = "ministry_uid") |>
  mutate(start = as.Date(start), end_last_day = as.Date(end_last_day))

if (anyNA(offices$gov_uid)) stop("Offices without a government in AMO30: ",
                                 paste(offices$mandate_uid[is.na(offices$gov_uid)], collapse = ", "))
message(nrow(offices), " government offices in AMO30")


# 4. Link AMO30 governments to our cabinets via the mapping file
gov_match <- read_csv2(mapping_file, col_types = cols(.default = col_character())) |>
  transmute(gov_uid = amo_gov_uid, cabinet_id = make_id("cabinet", trimws(cabinet_code)), cabinet_code) |>
  inner_join(
    read_csv(cabinet_file, col_types = cols(.default = col_character())) |>
      transmute(cabinet_id, cabinet_name = name, cab_from = as.Date(valid_from), cab_to = as.Date(valid_to)),
    by = "cabinet_id")

missing_cab <- setdiff(read_csv2(mapping_file, col_types = cols(.default = col_character()))$amo_gov_uid,
                       gov_match$gov_uid)
if (length(missing_cab) > 0) stop("Cabinet code in ", mapping_file, " not found in ", cabinet_file,
                                  " (AMO30 government: ", paste(missing_cab, collapse = ", "), ")")
if (anyDuplicated(gov_match$gov_uid) || anyDuplicated(gov_match$cabinet_id)) {
  stop("A government or a cabinet appears twice in ", mapping_file)
}
unmapped <- setdiff(unique(offices$gov_uid), gov_match$gov_uid)
if (length(unmapped) > 0) {
  print(filter(governments, gov_uid %in% unmapped))
  stop("AMO30 governments without a row in ", mapping_file, " (see above): add them there.")
}


# 5. Build office-holding rows: clip to the cabinet term
oh <- offices |>
  inner_join(select(gov_match, gov_uid, cabinet_id, cabinet_name, cab_from, cab_to), by = "gov_uid") |>
  mutate(
    is_head    = quality %in% c("Premier ministre"),
    valid_from = if_else(is_head, cab_from, pmax(start, cab_from)),
    valid_to   = end_last_day + 1,
    valid_to   = case_when(is.na(cab_to)   ~ valid_to,              # cabinet still in office
                           is.na(valid_to) ~ cab_to,                # office open, cabinet ended
                           TRUE            ~ pmin(valid_to, cab_to)),
    role       = paste0(quality, ifelse(is.na(ministry_short) | is_head, "", paste0(": ", ministry_short)))
  )

empty <- filter(oh, !is.na(valid_to), valid_from >= valid_to)
if (nrow(empty) > 0) {
  message("Dropped ", nrow(empty), " offices that lie completely outside their cabinet term:")
  print(select(empty, an_uid, role, start, end_last_day, cabinet_name))
  oh <- anti_join(oh, empty, by = "mandate_uid")
}


# 6. IDs and contract columns
oh <- oh |>
  mutate(
    office_holding_id       = make_id("office_holding", paste0("FR_AN_", mandate_uid)),
    person_id               = make_id("person", paste0("FR_AN_", an_uid)),
    institution_instance_id = cabinet_id,
    institution_type        = "cabinet",
    source_system           = source_system,
    record_updated_at       = to_iso_timestamp(data_state)
  )


# 7. Checks
stopifnot(
  "office_holding_id not unique" = !anyDuplicated(oh$office_holding_id),
  "Some required fields are empty" =
    !anyNA(select(oh, office_holding_id, person_id, institution_instance_id, institution_type,
                  source_system, record_updated_at)),
  "valid_from must be before valid_to" = all(is.na(oh$valid_to) | oh$valid_from < oh$valid_to),
  "office outside its cabinet" =
    all(oh$valid_from >= oh$cab_from & (is.na(oh$cab_to) | (!is.na(oh$valid_to) & oh$valid_to <= oh$cab_to)))
)

person <- read_csv(person_file, col_types = cols(.default = col_character()))
missing_person <- setdiff(oh$person_id, person$person_id)
if (length(missing_person) > 0) stop(length(missing_person), " persons missing in ", person_file)

# a deceased person may not hold an office (end at the latest the day after death)
dead <- oh |>
  inner_join(transmute(person, person_id, name, dod = as.Date(dod)), by = "person_id") |>
  filter(!is.na(dod), is.na(valid_to) | valid_to > dod + 1)
if (nrow(dead) > 0) { print(select(dead, name, dod, role, valid_from, valid_to)); stop("Offices after death (see above).") }


# 8. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

oh |>
  arrange(valid_from, person_id) |>
  transmute(office_holding_id, person_id, institution_instance_id, institution_type,
            role, is_head,
            valid_from = format(valid_from, "%Y-%m-%d"), valid_to = format(valid_to, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

oh |>
  left_join(select(person, person_id, name), by = "person_id") |>
  arrange(valid_from, name) |>
  transmute(office_holding_id, person_id, name, an_uid, mandate_uid, cabinet_name,
            quality, ministry_label, amo_start = start, amo_end_last_day = end_last_day,
            valid_from, valid_to) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(oh), " government offices -> ", output_file)
print(count(oh, cab_from, cabinet_name) |> select(-cab_from), n = Inf)
print(count(oh, quality, sort = TRUE))