# =============================================================================
# TWIN4DEM – person source adapter: France, party leaders (hand-kept raw list)
# Called by scripts/institutional/person.R; returns the standard person source table
# (see person.R, section "Standard source table").
#
# Input : data/raw/institutional/party_leadership/fr_party_leaders.csv
#         (semicolon-separated, dates DD.MM.YYYY; compiled from Wikipedia, dates of
#         birth/death from Wikidata, see the columns dob_source and note)
#         Only persons with at least one top-leadership window (top_leadership = TRUE)
#         that reaches into our period (valid_to empty or after leaders_from) are kept,
#         so every person here also appears in party_leadership.
# Source code: FR_PL, source_uid = Wikidata QID (e.g. Q157); persons without a QID get
#              a name slug (e.g. isabelle-helene-lerner-sultana)
# A person with several rows (several windows or parties) is taken once, with the name
#   of its first row in the list.
# =============================================================================

library(dplyr)
library(readr)

leaders_file <- "data/raw/institutional/party_leadership/fr_party_leaders.csv"
leaders_from <- as.Date("2000-01-01")   # same value as in party_leadership.R
data_state   <- "18.12.2026"            # date of the last check of the raw list

de_date <- function(x) as.Date(x, format = "%d.%m.%Y")
slug    <- function(x) gsub("(^-|-$)", "", gsub("[^a-z0-9]+", "-",
                         tolower(stringi::stri_trans_general(x, "Latin-ASCII"))))

pl <- read_csv2(leaders_file, col_types = cols(.default = col_character())) |>
  mutate(valid_to = de_date(valid_to))

source_table <- pl |>
  filter(top_leadership == "TRUE", is.na(valid_to) | valid_to > leaders_from) |>
  mutate(source_uid = coalesce(na_if(wikidata_qid, ""), slug(paste(first_name, last_name)))) |>
  distinct(source_uid, .keep_all = TRUE) |>
  transmute(country       = "FR",
            source        = "FR_PL",
            source_uid,
            first_name, last_name,
            dob           = de_date(dob),
            dod           = de_date(dod),
            district      = NA_character_,
            office_types  = "PARTY_LEADER",
            source_system = "Wikipedia/Wikidata, party leaders compiled by WP4",
            data_state    = data_state)
message("FR_PL: ", nrow(source_table), " party leaders since ", leaders_from,
        " (", sum(is.na(source_table$dob)), " without date of birth)")
