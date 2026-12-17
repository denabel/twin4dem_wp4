# =============================================================================
# TWIN4DEM – person source adapter: France, Sénat (data.senat.fr)
# Called by scripts/institutional/person.R; returns the standard person source table
# (see person.R, section "Standard source table").
#
# Input : data/raw/institutional/person/ODSEN_GENERAL.csv  (all senators)
#         data/raw/institutional/person/ODSEN_ELUSEN.csv   (their mandates)
#         Only senators with a mandate since senate_from are kept.
# Source code: FR_SE, source_uid = Senate matricule (e.g. 83008P)
# =============================================================================

library(dplyr)
library(readr)

senate_general  <- "data/raw/institutional/person/ODSEN_GENERAL.csv"
senate_mandates <- "data/raw/institutional/person/ODSEN_ELUSEN.csv"
senate_from     <- as.Date("1998-10-01")   # first Senate period in the chamber table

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

sen_general <- read_senate(senate_general, list(matricule = 1, last_name = 3, first_name = 4,
                                                dob = 6, dod = 7, district = 11)) |>
  mutate(dob = to_date(dob), dod = to_date(dod))
sen_mandates <- read_senate(senate_mandates, list(matricule = 1, mandate_id = 6,
                                                  start = 8, end_last_day = 11)) |>
  mutate(start = to_date(start), end_last_day = to_date(end_last_day))

# senators with at least one mandate in our period
in_period <- sen_mandates$matricule[is.na(sen_mandates$end_last_day) |
                                      sen_mandates$end_last_day >= senate_from]

source_table <- sen_general |>
  filter(matricule %in% in_period) |>
  transmute(country       = "FR",
            source        = "FR_SE",
            source_uid    = matricule,
            first_name, last_name, dob, dod, district,
            office_types  = "SENAT",
            source_system = "Sénat open data (data.senat.fr)",
            data_state    = "10.12.2026")   # download date of the source files
message("FR_SE: ", nrow(source_table), " senators with a mandate since ", senate_from)
