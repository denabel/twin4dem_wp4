# =============================================================================
# TWIN4DEM – party_leadership source adapter: France, party leaders (hand-kept raw list)
# Called by scripts/institutional/party_leadership.R; returns the standard leadership
# table (see party_leadership.R).
#
# Input : data/raw/institutional/party_leadership/fr_party_leaders.csv
#         (semicolon-separated, dates DD.MM.YYYY; one row per leadership window;
#         valid_to = handover date, i.e. already the exclusive end of the window;
#         dates known only to the month/year are set to the first day, see
#         from_precision / to_precision)
# Persons: source FR_PL, source_uid = Wikidata QID, else a name slug
#          (same rule as person_sources/fr_party_leaders.R)
# =============================================================================

library(dplyr)
library(readr)

leaders_file <- "data/raw/institutional/party_leadership/fr_party_leaders.csv"
data_state   <- "18.12.2026"   # date of the last check of the raw list

de_date <- function(x) as.Date(x, format = "%d.%m.%Y")
slug    <- function(x) gsub("(^-|-$)", "", gsub("[^a-z0-9]+", "-",
                         tolower(stringi::stri_trans_general(x, "Latin-ASCII"))))

leadership_table <- read_csv2(leaders_file, col_types = cols(.default = col_character())) |>
  mutate(person_source     = "FR_PL",
         person_source_uid = coalesce(na_if(wikidata_qid, ""), slug(paste(first_name, last_name))),
         valid_from        = de_date(valid_from),
         valid_to          = de_date(valid_to),
         top_leadership    = top_leadership == "TRUE",
         # party + person + start is unique; the role is left out so that a corrected
         # spelling of the role does not change the ID
         leadership_key    = paste("FR_PL", polpal_id, person_source_uid,
                                   coalesce(format(valid_from, "%Y-%m-%d"), "open"), sep = "_"),
         source_system     = "Wikipedia party articles (see crosswalk), compiled by WP4",
         data_state        = data_state) |>
  select(leadership_key, person_source, person_source_uid, polpal_id, party_label = party,
         role, top_leadership, valid_from, valid_to, from_precision, to_precision,
         source_system, data_state, first_name, last_name, source_url, note)
