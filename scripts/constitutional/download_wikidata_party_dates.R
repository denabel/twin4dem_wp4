# =============================================================================
# One-off download: founding/dissolution dates of parties from Wikidata
# Input : PolPaL entities (for the Wikidata IDs)
# Output: data/raw/constitutional/political_party/wikidata_party_dates_<date>.csv
# Precision codes: 11 = day, 10 = month, 9 = year
# Run from the project folder twin4dem_wp4 (check with getwd())
# Required packages: dplyr, readr, httr2, jsonlite
# =============================================================================

library(dplyr)
library(readr)
library(httr2)

raw_dir <- "data/raw/constitutional/political_party/"

# 1. Wikidata IDs of all PolPaL parties
entities <- read_csv(paste0(raw_dir, "PolPaL_entities_2026-11-23_13-56.csv"),
                     col_types = cols(.default = col_character()))

qids <- unique(na.omit(entities$wikidataId[entities$entityType %in% c("PARTY", "GROUPING")]))
message(length(qids), " Wikidata IDs to query")

# 2. Query: inception (P571) and dissolution (P576), each with precision
sparql <- paste0('
SELECT ?item ?inception ?inceptionPrecision ?dissolved ?dissolvedPrecision WHERE {
  VALUES ?item { ', paste0("wd:", qids, collapse = " "), ' }
  OPTIONAL { ?item p:P571/psv:P571 [ wikibase:timeValue ?inception ;
                                     wikibase:timePrecision ?inceptionPrecision ] }
  OPTIONAL { ?item p:P576/psv:P576 [ wikibase:timeValue ?dissolved ;
                                     wikibase:timePrecision ?dissolvedPrecision ] }
}')

# 3. Send the query to Wikidata
resp <- request("https://query.wikidata.org/sparql") |>
  req_user_agent("TWIN4DEM data preparation (https://github.com/denabel/twin4dem_wp4)") |>
  req_headers(Accept = "application/sparql-results+json") |>
  req_body_form(query = sparql) |>
  req_perform()

# 4. Turn the answer into a table
bindings <- resp_body_json(resp, simplifyVector = TRUE)$results$bindings

get_value <- function(x) if (is.null(x)) NA_character_ else x$value

wd <- tibble(
  wikidataId         = sub(".*/", "", get_value(bindings$item)),
  inception          = get_value(bindings$inception),
  inceptionPrecision = get_value(bindings$inceptionPrecision),
  dissolved          = get_value(bindings$dissolved),
  dissolvedPrecision = get_value(bindings$dissolvedPrecision)
)

# 5. Save as raw data (with download date in the file name)
out_file <- paste0(raw_dir, "wikidata_party_dates_", Sys.Date(), ".csv")
write_csv(wd, out_file, na = "")

message("Saved ", nrow(wd), " rows for ", n_distinct(wd$wikidataId),
        " parties -> ", out_file)
