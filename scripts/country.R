# =============================================================================
# TWIN4DEM – country
# Input : data/raw/constitutional/country/country_v0_1_0.csv
#         (country_id = ISO2 code, e.g. "CZ")
# Output: data/constitutional/country/country.csv
# ID rule: country_id = make_id("country", <ISO2>)
# =============================================================================

library(dplyr)
library(readr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_file  <- "data/raw/constitutional/country/country_v0_1_0.csv"
contract_version <- "0_1_0"
output_file      <- paste0("data/constitutional/country/country_v", contract_version, ".csv")


# 1. Read (everything as text)
country_raw <- read_csv2(input_file, col_types = cols(.default = col_character()))

# 2. Prepare
country <- country_raw |>
  mutate(
    iso2              = toupper(trimws(country_id)),
    country_id        = make_id("country", iso2),
    name              = trimws(name),
    source_system     = trimws(source_system),
    record_updated_at = to_iso_timestamp(record_updated_at)
  )

# 3. Check
stopifnot(
  "Every ISO code must have exactly two letters" = all(grepl("^[A-Z]{2}$", country$iso2)),
  "Some required fields are empty" =
    !anyNA(select(country, country_id, name, source_system, record_updated_at)),
  "An ISO code appears more than once" = !anyDuplicated(country$iso2)
)


country |>
  select(country_id, name, source_system, record_updated_at) |>
  write_csv(output_file, na = "")


