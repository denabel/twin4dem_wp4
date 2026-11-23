# =============================================================================
# TWIN4DEM – chamber
# Input : data/raw/constitutional/chamber/chamber_v0_1_0.csv
#         (chamber_id = code like "FR_le_na_XI",
#          institution_id = code like "FR_le_na")
# Output: data/constitutional/chamber/chamber_v0_1_0.csv
# ID rules: chamber_id     = make_id("chamber", <chamber code>)
#           institution_id = make_id("institution", <institution code>)
# =============================================================================

library(dplyr)
library(readr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_file       <- "data/raw/constitutional/chamber/chamber_v0_1_0.csv"
contract_version <- "0_1_0"
output_file      <- paste0("data/constitutional/chamber/chamber_v", contract_version, ".csv")
institution_file <- paste0("data/constitutional/institution/institution_v", contract_version, ".csv")

# 1. Read (everything as text)
chamber_raw <- read_csv2(input_file, col_types = cols(.default = col_character()))

# 2. Prepare
chamber <- chamber_raw |>
  mutate(
    chamber_code      = trimws(chamber_id),
    institution_code  = trimws(institution_id),
    chamber_id        = make_id("chamber", chamber_code),
    institution_id    = make_id("institution", institution_code),
    size              = as.integer(size),
    valid_from        = to_iso_date(trimws(valid_from)),
    valid_to          = to_iso_date(trimws(valid_to)),
    source_system     = trimws(source_system),
    record_updated_at = to_iso_timestamp(record_updated_at)
  )

# 3. Check
stopifnot(
  "Some required fields are empty" =
    !anyNA(select(chamber, chamber_id, institution_id, size, valid_from,
                  source_system, record_updated_at)),
  "A chamber code appears more than once" = !anyDuplicated(chamber$chamber_code),
  "size must be a positive number" = all(chamber$size > 0),
  "valid_from must be before valid_to" =
    all(is.na(chamber$valid_to) | chamber$valid_from < chamber$valid_to)
)

# No overlapping periods for the same institution
overlaps <- chamber |>
  inner_join(chamber, by = "institution_id", suffix = c("_a", "_b"),
             relationship = "many-to-many") |>
  filter(
    chamber_code_a < chamber_code_b,
    valid_from_a < coalesce(valid_to_b, "9999-12-31"),
    valid_from_b < coalesce(valid_to_a, "9999-12-31")
  )
if (nrow(overlaps) > 0) {
  print(select(overlaps, chamber_code_a, chamber_code_b))
  stop("Overlapping periods found (see above).")
}

# Foreign key check: every institution_id must exist in the institution table
institution <- read_csv(institution_file, col_types = cols(.default = col_character()))
missing_inst <- anti_join(chamber, institution, by = "institution_id")
if (nrow(missing_inst) > 0) {
  stop("Institution missing in ", institution_file, ": ",
       paste(unique(missing_inst$institution_code), collapse = ", "))
}



chamber |>
  select(chamber_id, institution_id, size, valid_from, valid_to,
         source_system, record_updated_at) |>
  write_csv(output_file, na = "")
