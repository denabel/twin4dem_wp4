# =============================================================================
# TWIN4DEM – person source adapter: France, Assemblée nationale (AMO30)
# Called by scripts/institutional/person.R; returns the standard person source table
# (see person.R, section "Standard source table").
#
# Input : data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#           Open data of the Assemblée nationale ("Historique des députés"):
#           all deputies since 2002, government members since 2007 and many senators.
#           One JSON file per person (acteur/PAxxxx.json).
# Source code: FR_AN, source_uid = AMO30 person uid (e.g. PA1001)
# =============================================================================

library(dplyr)
library(readr)
library(purrr)
library(jsonlite)

input_zip <- "data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"

if (!file.exists(input_zip)) {
  stop("Input file not found: ", input_zip, "\nFiles in that folder: ",
       paste(list.files(dirname(input_zip)), collapse = ", "))
}
tmp <- file.path(tempdir(), "amo30")
unzip(input_zip, exdir = tmp)
files <- list.files(file.path(tmp, "json", "acteur"), pattern = "\\.json$", full.names = TRUE)
if (length(files) == 0) stop("No person files found after unzipping ", input_zip)
message("FR_AN: ", length(files), " person files")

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
    source_uid   = txt(a$uid$`#text`),
    first_name   = txt(ec$ident$prenom),
    last_name    = txt(ec$ident$nom),
    dob          = txt(ec$infoNaissance$dateNais),
    dod          = txt(ec$dateDeces),
    district     = district,
    office_types = paste(sort(intersect(map_chr(mandats, "typeOrgane"),
                                        c("ASSEMBLEE", "SENAT", "GOUVERNEMENT"))), collapse = "+")
  )
}

source_table <- map(files, read_person, .progress = TRUE) |>
  list_rbind() |>
  mutate(country       = "FR",
         source        = "FR_AN",
         dob           = as.Date(dob),
         dod           = as.Date(dod),
         source_system = "Assemblée nationale open data (AMO30)",
         data_state    = "10.12.2026")   # download date of the source file
