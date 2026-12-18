# =============================================================================
# office_holding source: France, Assemblée nationale open data (AMO30)
#   - government offices        -> cabinet  (since Fillon I, 2007)
#   - deputies + presidents of the Assembly -> chamber (legislatures in the chamber table)
# Called by scripts/institutional/office_holding.R; leaves `office_table` (standard format,
# see there). Uses cabinet_file and chamber_file from office_holding.R.
#
# Input: data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#        data/raw/institutional/office_holding/fr_cabinet_amo_government.csv
#          (manual mapping: our cabinet code <-> AMO30 government uid, one row per cabinet)
# Rules:
#   - AMO30 dateFin is read as the last day in office. At handovers it is sometimes the day
#     the successor starts; office_holding.R corrects these one-day overlaps (seat_key below).
#   - Cabinet: one row per AMO30 office of type MINISTERE ("en mission" excluded); the prime
#     minister starts with the cabinet (our cabinet start = appointment of the PM).
#   - Chamber: one row per AMO30 mandate of type ASSEMBLEE (role "Député"); start = taking
#     office (datePriseFonction), else dateDebut. For the President of the Assembly the deputy
#     mandate is split into deputy before / president (role "Président de l'Assemblée
#     nationale", is_head = TRUE) / deputy after, so that each seat has one row at a time.
# office_key: FR_AN_<AMO30 mandate uid>; presidency: FR_AN_<uid of the presidency>;
#             deputy after the presidency: FR_AN_<mandate uid>_after
# =============================================================================

input_zip    <- "data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"
mapping_file <- "data/raw/institutional/office_holding/fr_cabinet_amo_government.csv"
data_state   <- "10.12.2026"
src_system   <- "Assemblée nationale open data (AMO30)"


# 1. Unzip
if (!file.exists(input_zip)) stop("Input file not found: ", input_zip)
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
json_dir <- file.path(tmp, "json")

txt <- function(x) if (is.character(x) && length(x) == 1 && x != "") x else NA_character_
as_list <- function(x) if (!is.null(names(x))) list(x) else x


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


# 3. Government offices -> cabinet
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
      transmute(cabinet_id, instance_label = name),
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
         start_with_instance     = is_head,     # PM starts with the cabinet
         role = paste0(quality, ifelse(is.na(ministry_short) | is_head, "", paste0(": ", ministry_short))))
message("FR_AMO30: ", nrow(oh_cabinet), " government offices")


# 4. National Assembly -> chamber
# AMO30 gives the legislature as a number; our chamber code is FR_le_na_<roman numeral>
chambers <- read_csv(chamber_file, col_types = cols(.default = col_character())) |>
  transmute(chamber_id)
na_mandates <- mandates |>
  filter(type %in% c("ASSEMBLEE", "BUREAU")) |>
  mutate(chamber_code = paste0("FR_le_na_", as.character(as.roman(as.integer(legislature)))),
         chamber_id   = make_id("chamber", chamber_code))

no_chamber <- anti_join(na_mandates, chambers, by = "chamber_id")
if (nrow(no_chamber) > 0) {
  print(count(no_chamber, legislature, chamber_code))
  stop("Legislatures without a row in ", chamber_file, " (see above).")
}

na_mandates <- na_mandates |>
  mutate(amo_start = start,
         start     = coalesce(taking_office, start),
         key_uid   = mandate_uid)
deputies <- filter(na_mandates, type == "ASSEMBLEE")
pres     <- filter(na_mandates, type == "BUREAU")

# The President of the Assembly is also a deputy. Instead of an extra row next to the deputy
# row, the deputy mandate is split into: deputy before / president (is_head) / deputy after,
# so that a seat is held by one row at a time. The presidency gets the seat of the mandate.
pres_match <- pres |>
  select(an_uid, legislature, pres_uid = mandate_uid, pres_from = start, pres_last = end_last_day) |>
  inner_join(deputies |> select(an_uid, legislature, dep_uid = mandate_uid, dep_from = start, dep_last = end_last_day),
             by = c("an_uid", "legislature"), relationship = "many-to-many") |>
  filter(dep_from <= pres_from, is.na(dep_last) | pres_from <= dep_last)
if (anyDuplicated(pres_match$pres_uid) || anyDuplicated(pres_match$dep_uid)) {
  print(pres_match); stop("A presidency matches several deputy mandates, or the other way round (see above).")
}
unmatched <- filter(pres, !mandate_uid %in% pres_match$pres_uid)
if (nrow(unmatched) > 0) {
  warning(nrow(unmatched), " presidencies without a matching deputy mandate: kept as extra rows.",
          call. = FALSE, immediate. = TRUE)
  print(select(unmatched, an_uid, legislature, start, end_last_day))
}

dep_split <- deputies |> inner_join(pres_match, by = c("mandate_uid" = "dep_uid", "an_uid", "legislature"))
dep_before <- dep_split |> filter(start < pres_from) |>
  mutate(end_last_day = pres_from - 1, end_cause = "Élection à la présidence de l'Assemblée nationale")
pres_rows  <- dep_split |>
  transmute(mandate_uid = pres_uid, key_uid = pres_uid, an_uid, type = "BUREAU", legislature,
            chamber_code, chamber_id, start = pres_from, amo_start = pres_from,
            end_cause = if_else(!is.na(pres_last) & (is.na(end_last_day) | pres_last < end_last_day),
                                "Fin de la présidence", end_cause),
            end_last_day = case_when(is.na(pres_last) ~ end_last_day,
                                     is.na(end_last_day) ~ pres_last,
                                     TRUE ~ pmin(pres_last, end_last_day)),
            department, dep_number, constituency)
dep_after  <- dep_split |> filter(!is.na(pres_last), is.na(end_last_day) | end_last_day > pres_last) |>
  mutate(start = pres_last + 1, amo_start = pres_last + 1, key_uid = paste0(mandate_uid, "_after"))

oh_chamber <- bind_rows(
  filter(deputies, !mandate_uid %in% pres_match$dep_uid),   # deputies who were never president
  dep_before, dep_after, pres_rows,
  unmatched                                                   # presidencies without a mandate
) |>
  select(-any_of(c("pres_uid", "pres_from", "pres_last", "dep_from", "dep_last"))) |>
  mutate(institution_instance_id = chamber_id,
         institution_type        = "chamber",
         is_head                 = type == "BUREAU",
         start_with_instance     = FALSE,
         role                    = if_else(is_head, "Président de l'Assemblée nationale", "Député"),
         instance_label          = paste0("Assemblée nationale, ", chamber_code))
message("FR_AMO30: ", nrow(deputies), " deputy mandates, ", nrow(pres), " presidencies (",
        nrow(pres_match), " merged into the deputy mandate)")


# 5. Standard table
office_table <- bind_rows(oh_cabinet, oh_chamber) |>
  transmute(office_key        = paste0("FR_AN_", coalesce(key_uid, mandate_uid)),
            person_source     = "FR_AN",
            person_source_uid = an_uid,
            institution_type, institution_instance_id, instance_label,
            role, is_head, start, end_last_day, start_with_instance,
            source_system     = src_system,
            data_state        = data_state,
            # seat of a deputy: department number + constituency (links deputy and substitute)
            seat_key          = if_else(institution_type == "chamber" &
                                          !is.na(dep_number) & !is.na(constituency),
                                        paste0("FR_AN_", dep_number, "_", constituency), NA_character_),
            # extra columns for the crosswalk
            amo_mandate_uid = mandate_uid, ministry_label, department, dep_number, constituency,
            end_cause, amo_start = coalesce(amo_start, start), amo_taking_office = taking_office)
