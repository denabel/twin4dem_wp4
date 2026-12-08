# =============================================================================
# TWIN4DEM – person (France)
# Input : data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#         Open data of the Assemblée nationale ("Historique des députés"):
#         all deputies since 2002, government members since 2007 and senators
#         who sat in joint bodies. One JSON file per person (acteur/PAxxxx.json).
# Output: data/institutional/person/person_v0_1_0.csv            (contract columns)
#         data/institutional/person/person_crosswalk_v0_1_0.csv  (source codes, for matching)
# ID rule: person_id = make_id("person", "FR_AN_<uid>"), e.g. FR_AN_PA1001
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
data_state       <- "08.12.2026"   # download date of the AMO30 file
source_system    <- "Assemblée nationale open data (AMO30)"


# 1. Unzip the person files into a temporary folder
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
files <- list.files(file.path(tmp, "json", "acteur"), pattern = "\\.json$", full.names = TRUE)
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
  transmute(person_id, person_code, source = "AN", source_uid = an_uid,
            first_name, last_name, dob = format(dob, "%Y-%m-%d"), office_types) |>
  write_csv(crosswalk_file, na = "")

message("Done: ", nrow(person), " persons -> ", output_file)
print(count(person, office_types, sort = TRUE))
cat("without date of birth:", sum(is.na(person$dob)), "| with date of death:", sum(!is.na(person$dod)),
    "| without district:", sum(is.na(person$district)), "\n")