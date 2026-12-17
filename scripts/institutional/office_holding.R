# =============================================================================
# TWIN4DEM – office_holding (France)
# Part 1: government offices   (institution_type = "cabinet"), since Fillon I (2007)
# Part 2: National Assembly    (institution_type = "chamber"), legislatures XII-XVII (2002-)
#         deputies + presidents of the Assembly
# Part 3: Senate               (institution_type = "chamber"), Senate periods since 1998
#         senators from the Senate open data (data.senat.fr)
#
# Input : data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#         data/raw/institutional/office_holding/fr_cabinet_amo_government.csv
#           (manual mapping: our cabinet code <-> AMO30 government uid, one row per cabinet)
#         data/constitutional/cabinet/cabinet_v0_1_0.csv
#         data/constitutional/chamber/chamber_v0_1_0.csv
#         data/institutional/person/person_v0_1_0.csv
#         data/institutional/person/person_crosswalk_v0_1_0.csv   (AMO30 ID / Senate matricule -> person_id)
#         data/raw/institutional/person/ODSEN_ELUSEN.csv         (Senate mandates)
# Output: data/institutional/office_holding/office_holding_v0_1_0.csv            (contract columns)
#         data/institutional/office_holding/office_holding_crosswalk_v0_1_0.csv  (names, sources, district)
#
# Rules (see "Zur Info" in the doc of open points):
#   - AMO30 dateFin is the last day in office -> valid_to = dateFin + 1 (half-open interval).
#   - Every office is clipped to the term of its cabinet / legislature.
#   - Cabinet: one row per AMO30 office of type MINISTERE ("en mission" excluded); the
#     prime minister starts with the cabinet (our cabinet start = appointment of the PM).
#   - Chamber: one row per AMO30 mandate of type ASSEMBLEE (role "Député"); start =
#     taking office (datePriseFonction), else dateDebut. Presidents of the Assembly get
#     an extra row (role "Président de l'Assemblée nationale", is_head = TRUE).
#   - Senate: one row per Senate mandate and Senate period (a 6-year mandate spans two
#     periods of the chamber table, because half of the Senate is renewed every 3 years).
#     The Senate end date is the last day in office, like in AMO30.
# ID rule: office_holding_id = make_id("office_holding", "FR_AN_<mandate uid>")
#          Senate: make_id("office_holding", "FR_SE_<mandate id>_<year of the Senate period>")
# =============================================================================

library(dplyr)
library(readr)
library(purrr)
library(jsonlite)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_zip        <- "data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"
mapping_file     <- "data/raw/institutional/office_holding/fr_cabinet_amo_government.csv"
contract_version <- "0_1_0"
cabinet_file     <- paste0("data/constitutional/cabinet/cabinet_v", contract_version, ".csv")
chamber_file     <- paste0("data/constitutional/chamber/chamber_v", contract_version, ".csv")
person_file      <- paste0("data/institutional/person/person_v", contract_version, ".csv")
person_cw_file   <- paste0("data/institutional/person/person_crosswalk_v", contract_version, ".csv")
senate_mandates  <- "data/raw/institutional/person/ODSEN_ELUSEN.csv"
output_file      <- paste0("data/institutional/office_holding/office_holding_v", contract_version, ".csv")
crosswalk_file   <- paste0("data/institutional/office_holding/office_holding_crosswalk_v", contract_version, ".csv")
data_state       <- "10.12.2026"
source_system    <- "Assemblée nationale open data (AMO30)"


# 1. Unzip
if (!file.exists(input_zip)) stop("Input file not found: ", input_zip)
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
json_dir <- file.path(tmp, "json")

txt <- function(x) if (is.character(x) && length(x) == 1 && x != "") x else NA_character_
as_list <- function(x) if (!is.null(names(x))) list(x) else x

# clip an office to the term of its instance (cabinet or legislature)
clip_to_instance <- function(df) {
  df |>
    mutate(
      valid_from = pmax(valid_from, inst_from),
      valid_to   = end_last_day + 1,
      valid_to   = case_when(is.na(inst_to)  ~ valid_to,             # instance still running
                             is.na(valid_to) ~ inst_to,              # office open, instance ended
                             TRUE            ~ pmin(valid_to, inst_to))
    )
}


# 2. Read AMO30: organs (governments, ministries) and the mandates we need
read_organ <- function(f) {
  o <- read_json(f)$organe
  if (!o$codeType %in% c("GOUVERNEMENT", "MINISTERE")) return(NULL)
  tibble(organ_uid   = txt(o$uid),
         organ_type  = o$codeType,
         organ_label = txt(o$libelle),
         organ_short = txt(o$libelleAbrege),
         parent_uid  = txt(o$organeParent),
         organ_start = txt(o$viMoDe$dateDebut))
}
organs <- list.files(file.path(json_dir, "organe"), full.names = TRUE) |>
  map(read_organ, .progress = TRUE) |> list_rbind()

governments <- filter(organs, organ_type == "GOUVERNEMENT") |>
  transmute(gov_uid = organ_uid, gov_start = as.Date(organ_start))
ministries  <- filter(organs, organ_type == "MINISTERE") |>
  transmute(ministry_uid = organ_uid, ministry_label = organ_label,
            ministry_short = organ_short, gov_uid = parent_uid)

# one row per mandate of type MINISTERE, ASSEMBLEE, or presidency of the Assembly (BUREAU)
read_mandates <- function(f) {
  a <- read_json(f)$acteur
  m <- keep(as_list(a$mandats$mandat), function(x) {
    x$typeOrgane %in% c("MINISTERE", "ASSEMBLEE") ||
      (x$typeOrgane == "BUREAU" && isTRUE(txt(x$infosQualite$codeQualite) %in% c("Président", "Présidente")))
  })
  if (length(m) == 0) return(NULL)
  tibble(mandate_uid  = map_chr(m, ~ txt(.x$uid)),
         an_uid       = txt(a$uid$`#text`),
         type         = map_chr(m, "typeOrgane"),
         quality      = map_chr(m, ~ txt(.x$infosQualite$codeQualite)),
         organ_uid    = map_chr(m, ~ txt(.x$organes$organeRef)),
         legislature  = map_chr(m, ~ txt(.x$legislature)),
         start        = map_chr(m, ~ txt(.x$dateDebut)),
         taking_office= map_chr(m, ~ txt(.x$mandature$datePriseFonction)),
         end_last_day = map_chr(m, ~ txt(.x$dateFin)),
         end_cause    = map_chr(m, ~ txt(.x$mandature$causeFin)),
         department   = map_chr(m, ~ txt(.x$election$lieu$departement)),
         dep_number   = map_chr(m, ~ txt(.x$election$lieu$numDepartement)),
         constituency = map_chr(m, ~ txt(.x$election$lieu$numCirco)))
}
mandates <- list.files(file.path(json_dir, "acteur"), full.names = TRUE) |>
  map(read_mandates, .progress = TRUE) |> list_rbind() |>
  mutate(across(c(start, taking_office, end_last_day), as.Date))


# ---------------------------------------------------------------------------
# PART 1: government offices -> cabinet
# ---------------------------------------------------------------------------
offices <- mandates |>
  filter(type == "MINISTERE", quality != "en mission") |>
  rename(ministry_uid = organ_uid) |>
  left_join(ministries, by = "ministry_uid")

if (anyNA(offices$gov_uid)) stop("Offices without a government in AMO30: ",
                                 paste(offices$mandate_uid[is.na(offices$gov_uid)], collapse = ", "))

# link AMO30 governments to our cabinets via the mapping file
mapping <- read_csv2(mapping_file, col_types = cols(.default = col_character()))
gov_match <- mapping |>
  transmute(gov_uid = amo_gov_uid, cabinet_id = make_id("cabinet", trimws(cabinet_code))) |>
  inner_join(
    read_csv(cabinet_file, col_types = cols(.default = col_character())) |>
      transmute(cabinet_id, inst_name = name, inst_from = as.Date(valid_from), inst_to = as.Date(valid_to)),
    by = "cabinet_id")

missing_cab <- setdiff(mapping$amo_gov_uid, gov_match$gov_uid)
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

oh_cabinet <- offices |>
  inner_join(gov_match, by = "gov_uid") |>
  mutate(institution_instance_id = cabinet_id,
         institution_type        = "cabinet",
         is_head                 = quality == "Premier ministre",
         valid_from              = start,
         role = paste0(quality, ifelse(is.na(ministry_short) | is_head, "", paste0(": ", ministry_short)))) |>
  clip_to_instance() |>
  mutate(valid_from = if_else(is_head, inst_from, valid_from))   # PM starts with the cabinet
message("Part 1: ", nrow(oh_cabinet), " government offices")


# ---------------------------------------------------------------------------
# PART 2: National Assembly -> chamber
# ---------------------------------------------------------------------------
chambers <- read_csv(chamber_file, col_types = cols(.default = col_character())) |>
  transmute(chamber_id, inst_from = as.Date(valid_from), inst_to = as.Date(valid_to))

# AMO30 gives the legislature as a number; our chamber code is FR_le_na_<roman numeral>
na_mandates <- mandates |>
  filter(type %in% c("ASSEMBLEE", "BUREAU")) |>
  mutate(chamber_code = paste0("FR_le_na_", as.character(as.roman(as.integer(legislature)))),
         chamber_id   = make_id("chamber", chamber_code))

no_chamber <- anti_join(na_mandates, chambers, by = "chamber_id")
if (nrow(no_chamber) > 0) {
  print(count(no_chamber, legislature, chamber_code))
  stop("Legislatures without a row in ", chamber_file, " (see above).")
}

oh_chamber <- na_mandates |>
  inner_join(chambers, by = "chamber_id") |>
  mutate(institution_instance_id = chamber_id,
         institution_type        = "chamber",
         is_head                 = type == "BUREAU",
         role                    = if_else(is_head, "Président de l'Assemblée nationale", "Député"),
         valid_from              = coalesce(taking_office, start),
         inst_name               = paste0("Assemblée nationale, ", chamber_code)) |>
  clip_to_instance()
message("Part 2: ", sum(!oh_chamber$is_head), " deputy mandates, ", sum(oh_chamber$is_head), " presidencies")


# ---------------------------------------------------------------------------
# PART 3: Senate -> chamber (one row per mandate and Senate period)
# ---------------------------------------------------------------------------
read_senate <- function(f, cols) {
  n_comment <- sum(startsWith(readLines(f, n = 50, encoding = "latin1"), "%"))
  x <- read_csv(f, skip = n_comment + 1, col_names = FALSE, locale = locale(encoding = "latin1"),
                col_types = cols(.default = col_character()))
  x <- x[, unlist(cols)]
  names(x) <- names(cols)
  x
}
sen <- read_senate(senate_mandates, list(matricule = 1, mandate_id = 6, start = 8,
                                         end_last_day = 11, end_cause = 13)) |>
  mutate(start = as.Date(substr(start, 1, 10)), end_last_day = as.Date(substr(end_last_day, 1, 10)))

# Senate periods of the chamber table (codes FR_le_se_<year>)
senate_inst <- make_id("institution", "FR_le_se")
sen_periods <- read_csv(chamber_file, col_types = cols(.default = col_character())) |>
  filter(institution_id == senate_inst) |>
  transmute(chamber_id, inst_from = as.Date(valid_from), inst_to = as.Date(valid_to),
            period_year = format(inst_from, "%Y"),
            inst_name = paste0("Sénat, période ", period_year))

# person_id for each Senate matricule (from person.R)
sen_persons <- read_csv(person_cw_file, col_types = cols(.default = col_character())) |>
  filter(source == "FR_SE") |>
  transmute(matricule = source_uid, person_id_sen = person_id)

# a mandate overlaps a period if it starts before the period ends and ends after it starts
oh_senate <- sen |>
  mutate(mandate_end = end_last_day + 1) |>
  cross_join(sen_periods) |>
  filter(start < coalesce(inst_to, as.Date("9999-12-31")),
         coalesce(mandate_end, as.Date("9999-12-31")) > inst_from) |>
  inner_join(sen_persons, by = "matricule") |>
  mutate(mandate_uid             = paste0(mandate_id, "_", chamber_id),
         institution_instance_id = chamber_id,
         institution_type        = "chamber",
         is_head                 = FALSE,
         role                    = "Sénateur",
         valid_from              = start,
         senate_matricule        = matricule,
         senate_mandate_id       = mandate_id) |>
  clip_to_instance()

unmatched_sen <- setdiff(unique(sen$matricule[is.na(sen$end_last_day) | sen$end_last_day >= min(sen_periods$inst_from)]),
                         sen_persons$matricule)
if (length(unmatched_sen) > 0) stop(length(unmatched_sen), " senators without a person in ", person_cw_file,
                                    ": run person.R first")
message("Part 3: ", nrow(oh_senate), " Senate rows (", n_distinct(oh_senate$senate_mandate_id), " mandates)")


# ---------------------------------------------------------------------------
# 3. Combine, drop empty intervals, IDs
# ---------------------------------------------------------------------------
# person_id from the person crosswalk (ID register): by AMO30 ID or by Senate matricule
an_persons <- read_csv(person_cw_file, col_types = cols(.default = col_character())) |>
  filter(source == "FR_AN") |>
  transmute(an_uid = source_uid, person_id_an = person_id)
oh <- bind_rows(oh_cabinet, oh_chamber, oh_senate) |>
  left_join(an_persons, by = "an_uid") |>
  mutate(person_id = coalesce(person_id_sen, person_id_an))
if (anyNA(oh$person_id)) stop(sum(is.na(oh$person_id)), " offices without a person in ", person_cw_file,
                              ": run person.R first")

# AMO30 sometimes ends the mandate of a deceased person one day too late (dateFin = day
# after death). The contract allows valid_to = day after death at the latest -> cap there.
person <- read_csv(person_file, col_types = cols(.default = col_character()))
oh <- oh |>
  left_join(transmute(person, person_id, dod = as.Date(dod)), by = "person_id") |>
  mutate(capped   = !is.na(dod) & (is.na(valid_to) | valid_to > dod + 1),
         valid_to = if_else(capped, dod + 1, valid_to))
if (any(oh$capped)) message(sum(oh$capped), " offices capped at the day after death")

empty <- filter(oh, !is.na(valid_to), valid_from >= valid_to)
if (nrow(empty) > 0) {
  message("Dropped ", nrow(empty), " offices that lie completely outside their cabinet/legislature:")
  print(select(empty, an_uid, senate_matricule, role, start, end_last_day, inst_name))
  oh <- anti_join(oh, empty, by = "mandate_uid")
}

oh <- oh |>
  mutate(office_holding_id = if_else(is.na(senate_mandate_id),
                                     make_id("office_holding", paste0("FR_AN_", mandate_uid)),
                                     make_id("office_holding", paste0("FR_SE_", senate_mandate_id, "_", period_year))),
         source_system     = source_system,
         record_updated_at = to_iso_timestamp(data_state))


# 4. Checks
stopifnot(
  "office_holding_id not unique" = !anyDuplicated(oh$office_holding_id),
  "Some required fields are empty" =
    !anyNA(select(oh, office_holding_id, person_id, institution_instance_id, institution_type,
                  source_system, record_updated_at)),
  "valid_from must be before valid_to" = all(is.na(oh$valid_to) | oh$valid_from < oh$valid_to),
  "office outside its cabinet/legislature" =
    all(oh$valid_from >= oh$inst_from & (is.na(oh$inst_to) | (!is.na(oh$valid_to) & oh$valid_to <= oh$inst_to)))
)

missing_person <- setdiff(oh$person_id, person$person_id)
if (length(missing_person) > 0) stop(length(missing_person), " persons missing in ", person_file)

# a deceased person may not hold an office (end at the latest the day after death)
dead <- oh |>
  filter(!is.na(dod), is.na(valid_to) | valid_to > dod + 1) |>
  left_join(select(person, person_id, name), by = "person_id")
if (nrow(dead) > 0) { print(select(dead, name, dod, role, valid_from, valid_to)); stop("Offices after death (see above).") }


# 5. Write
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

oh |>
  arrange(institution_type, valid_from, person_id) |>
  transmute(office_holding_id, person_id, institution_instance_id, institution_type,
            role, is_head,
            valid_from = format(valid_from, "%Y-%m-%d"), valid_to = format(valid_to, "%Y-%m-%d"),
            source_system, record_updated_at) |>
  write_csv(output_file, na = "")

oh |>
  left_join(select(person, person_id, name), by = "person_id") |>
  arrange(institution_type, valid_from, name) |>
  transmute(office_holding_id, person_id, name, an_uid, senate_matricule, mandate_uid = coalesce(senate_mandate_id, mandate_uid),
            institution_type,
            instance = inst_name, role, ministry_label,
            department, dep_number, constituency, end_cause,
            source_start = start, amo_taking_office = taking_office, source_end_last_day = end_last_day,
            valid_from, valid_to) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(oh), " offices -> ", output_file)
print(count(oh, institution_type, inst_from, inst_name) |> select(-inst_from), n = Inf)
print(count(oh, institution_type, role = sub(":.*", "", role), sort = TRUE), n = Inf)
