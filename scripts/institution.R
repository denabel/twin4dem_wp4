# =============================================================================
# TWIN4DEM – institution
# Input : data/raw/constitutional/institution/institution_v0_1_0.csv
#         (institution_id = code like "FR_ex_pres", country_id = ISO2)
# Output: data/constitutional/institution/institution_v0_1_0.csv
# ID rules: institution_id = make_id("institution", <code>)
#           country_id     = make_id("country", <ISO2>)
# =============================================================================

library(dplyr)
library(readr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_file       <- "data/raw/constitutional/institution/institution_v0_1_0.csv"
contract_version <- "0_1_0"
output_file      <- paste0("data/constitutional/institution/institution_v", contract_version, ".csv")
country_file     <- paste0("data/constitutional/country/country_v", contract_version, ".csv")

# Used where source_system is empty in the raw data
# TODO: replace with the actual source
default_source <- "TODO"

# 1. Read (everything as text)
institution_raw <- read_csv2(input_file, col_types = cols(.default = col_character()))


# 2. Prepare
institution <- institution_raw |>
  mutate(
    code              = trimws(institution_id),
    iso2              = toupper(trimws(country_id)),
    institution_id    = make_id("institution", code),
    country_id        = make_id("country", iso2),
    name              = trimws(name),
    branch            = tolower(trimws(branch)),
    source_system     = coalesce(source_system, default_source),
    record_updated_at = to_iso_timestamp(record_updated_at)
  )

# 3. Check
stopifnot(
  "Some required fields are empty" =
    !anyNA(select(institution, institution_id, name, branch, country_id,
                  source_system, record_updated_at)),
  "An institution code appears more than once" = !anyDuplicated(institution$code),
  "branch must be executive, legislative or judicial" =
    all(institution$branch %in% c("executive", "legislative", "judicial")),
  "Institution code does not start with its country code" =
    all(startsWith(toupper(institution$code), paste0(institution$iso2, "_")))
)

# Foreign key check: every country_id must exist in the country table
country <- read_csv(country_file, col_types = cols(.default = col_character()))
missing_country <- anti_join(institution, country, by = "country_id")
if (nrow(missing_country) > 0) {
  stop("Country missing in ", country_file, ": ",
       paste(unique(missing_country$iso2), collapse = ", "))
}

if (any(institution$source_system == "TODO")) {
  warning("source_system is still 'TODO' – fill in default_source before delivery.")
}


institution |>
  select(institution_id, name, branch, country_id, source_system, record_updated_at) |>
  write_csv(output_file, na = "")

