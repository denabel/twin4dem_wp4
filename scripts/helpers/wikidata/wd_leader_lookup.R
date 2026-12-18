# =============================================================================
# wd_leader_lookup.R  (helper, NOT part of the pipeline – run by hand if needed)
#
# For every person in a party-leader raw list WITHOUT wikidata_qid, searches
# Wikidata by name, keeps humans (Q5) and returns QID, description, date of
# birth/death, citizenship and party memberships (P102), so the right person
# can be picked by hand. The chosen QID and dates are then entered in the raw list
# (dob_source "Wikidata (lookup <date>)").
#
# Run from the repo root. Output (snapshot, date in file name):
#   data/raw/institutional/party_leadership/wikidata/wd_leader_candidates_<date>.csv
#
# History: first run 18.12.2026 for FR.
# =============================================================================

library(tidyverse)
library(httr2)

leaders_file <- "data/raw/institutional/party_leadership/fr_party_leaders.csv"
out_dir      <- "data/raw/institutional/party_leadership/wikidata"
out_file     <- file.path(out_dir, paste0("wd_leader_candidates_", Sys.Date(), ".csv"))
search_lang  <- "fr"        # language for the name search

leaders <- read_csv2(leaders_file, col_types = cols(.default = col_character()))

to_look_up <- leaders |>
  filter(is.na(wikidata_qid) | wikidata_qid == "") |>
  distinct(first_name, last_name) |>
  mutate(name = str_squish(paste(first_name, last_name)))

message(nrow(to_look_up), " names to look up")

query_one <- function(name) {
  sparql <- sprintf('
SELECT ?item ?itemLabel ?itemDescription ?dob ?dod
       (GROUP_CONCAT(DISTINCT ?citLabel; separator=" | ")   AS ?citizenship)
       (GROUP_CONCAT(DISTINCT ?partyLabel; separator=" | ") AS ?parties)
WHERE {
  SERVICE wikibase:mwapi {
    bd:serviceParam wikibase:endpoint "www.wikidata.org";
                    wikibase:api "EntitySearch";
                    mwapi:search "%s";
                    mwapi:language "%s".
    ?item wikibase:apiOutputItem mwapi:item.
  }
  ?item wdt:P31 wd:Q5.
  OPTIONAL { ?item wdt:P569 ?dob. }
  OPTIONAL { ?item wdt:P570 ?dod. }
  OPTIONAL { ?item wdt:P27 ?cit. ?cit rdfs:label ?citLabel. FILTER(LANG(?citLabel) = "en") }
  OPTIONAL { ?item wdt:P102 ?party. ?party rdfs:label ?partyLabel. FILTER(LANG(?partyLabel) = "%s") }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "%s,en". }
}
GROUP BY ?item ?itemLabel ?itemDescription ?dob ?dod',
  str_replace_all(name, '"', ""), search_lang, search_lang, search_lang)

  resp <- request("https://query.wikidata.org/sparql") |>
    req_url_query(query = sparql, format = "json") |>
    req_user_agent("TWIN4DEM WP4 party leader lookup (research)") |>
    req_retry(max_tries = 3) |>
    req_perform()

  b <- resp_body_json(resp)$results$bindings
  if (length(b) == 0) return(tibble(name = name))

  map_dfr(b, function(x) tibble(
    name        = name,
    qid         = str_remove(x$item$value, ".*/"),
    label       = x$itemLabel$value %||% NA_character_,
    description = x$itemDescription$value %||% NA_character_,
    dob         = str_sub(x$dob$value %||% NA_character_, 1, 10),
    dod         = str_sub(x$dod$value %||% NA_character_, 1, 10),
    citizenship = x$citizenship$value %||% NA_character_,
    parties     = x$parties$value %||% NA_character_
  ))
}

results <- map(to_look_up$name, function(n) {
  Sys.sleep(1)                                  # be polite to the endpoint
  tryCatch(query_one(n), error = function(e) {
    message("Error for ", n, ": ", conditionMessage(e)); tibble(name = n)
  })
}, .progress = TRUE) |>
  list_rbind()

results <- results |>
  group_by(name) |>
  mutate(n_candidates = sum(!is.na(qid)),
         french = str_detect(coalesce(citizenship, ""), "France")) |>
  ungroup()

dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
write_csv(results, out_file, na = "")
message("Written: ", out_file)

results |>
  group_by(name) |>
  summarise(n_candidates = first(n_candidates), n_french = sum(french, na.rm = TRUE)) |>
  count(status = case_when(n_candidates == 0 ~ "no hit",
                           n_french == 1     ~ "exactly one French human",
                           n_french == 0     ~ "hits, none French",
                           TRUE              ~ "several French humans")) |>
  print()
