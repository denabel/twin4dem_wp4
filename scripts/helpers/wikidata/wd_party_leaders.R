# =============================================================================
# wd_party_leaders.R  (helper, NOT part of the pipeline – run by hand if needed)
#
# Asks Wikidata for the chairpersons (P488) of all parties of one country in the
# political_party crosswalk, with start (P580) and end (P582) dates and
# date of birth/death. Used as a first source for the hand-kept raw list
# data/raw/institutional/party_leadership/<cc>_party_leaders.csv.
#
# Run from the repo root. Output (snapshot, date in file name):
#   data/raw/institutional/party_leadership/wikidata/wd_party_leaders_<CC>_<date>.csv
#
# History: first run 11.12.2026 as wd_leadership_test.R (FR).
# =============================================================================

library(dplyr)
library(readr)
library(httr)
library(jsonlite)

country_iso3 <- "FRA"      # country of the parties
country_cc   <- "FR"       # used in the output file name
since        <- as.Date("1997-06-12")   # keep leadership windows reaching into our period

out_dir  <- "data/raw/institutional/party_leadership/wikidata"
out_file <- file.path(out_dir, paste0("wd_party_leaders_", country_cc, "_", Sys.Date(), ".csv"))

party_cw <- read_csv("data/constitutional/political_party/political_party_crosswalk_v0_1_0.csv",
                     col_types = cols(.default = col_character()))

parties <- party_cw |>
  filter(country_iso3 == !!country_iso3, !is.na(wikidata_id)) |>
  distinct(wikidata_id, polpal_id, name_short, entity_type, wd_shared)
message(nrow(parties), " parties with a Wikidata ID (of ",
        sum(party_cw$country_iso3 == country_iso3), " entries in the crosswalk)")


# 1. Ask Wikidata
query <- paste0('
SELECT ?party ?leader ?leaderLabel ?start ?startPrec ?end ?endPrec ?dob ?dod WHERE {
  VALUES ?party { ', paste0("wd:", unique(parties$wikidata_id), collapse = " "), ' }
  ?party p:P488 ?st .
  ?st ps:P488 ?leader .
  OPTIONAL { ?st pqv:P580 ?sv . ?sv wikibase:timeValue ?start ; wikibase:timePrecision ?startPrec . }
  OPTIONAL { ?st pqv:P582 ?ev . ?ev wikibase:timeValue ?end   ; wikibase:timePrecision ?endPrec . }
  OPTIONAL { ?leader wdt:P569 ?dob . }
  OPTIONAL { ?leader wdt:P570 ?dod . }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "fr,en". }
}')

resp <- POST("https://query.wikidata.org/sparql",
             body = list(query = query), encode = "form",
             add_headers(Accept = "application/sparql-results+json"),
             user_agent("TWIN4DEM-WP4 party leadership (R)"))
stop_for_status(resp)
b <- fromJSON(content(resp, "text", encoding = "UTF-8"))$results$bindings
val <- function(col) if (is.null(b[[col]])) rep(NA_character_, nrow(b)) else b[[col]]$value

leaders <- tibble(
  wikidata_id = sub(".*/", "", val("party")),
  leader_qid  = sub(".*/", "", val("leader")),
  leader      = val("leaderLabel"),
  start       = as.Date(substr(val("start"), 1, 10)),
  start_day   = val("startPrec") == "11",          # 11 = exact day, 10 = month, 9 = year
  end         = as.Date(substr(val("end"), 1, 10)),
  end_day     = val("endPrec") == "11",
  dob         = as.Date(substr(val("dob"), 1, 10)),
  dod         = as.Date(substr(val("dod"), 1, 10))
) |>
  distinct(wikidata_id, leader_qid, start, end, .keep_all = TRUE) |>   # one row per leadership statement
  left_join(parties, by = "wikidata_id", relationship = "many-to-many") |>
  filter(is.na(end) | end >= since)


# 2. Summary
cat("\n=== Leadership windows since", format(since), "===\n")
cat("windows               :", nrow(leaders), "\n")
cat("distinct persons      :", n_distinct(leaders$leader_qid), "\n")
cat("parties with a leader :", n_distinct(leaders$polpal_id), "of", n_distinct(parties$polpal_id), "\n")
cat("start date, exact day :", sum(leaders$start_day %in% TRUE), "\n")
cat("no start date         :", sum(is.na(leaders$start)), "\n")
cat("no end date (open)    :", sum(is.na(leaders$end)), "\n")

cat("\n=== Parties WITHOUT any leader in Wikidata ===\n")
print(parties |> filter(!polpal_id %in% leaders$polpal_id) |> select(name_short, entity_type, wikidata_id), n = Inf)

dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
write_csv(arrange(leaders, name_short, start), out_file, na = "")
message("Written: ", out_file)
