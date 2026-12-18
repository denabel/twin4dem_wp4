# =============================================================================
# TWIN4DEM – court
# Input : data/raw/constitutional/court/court_v0_1_0.csv
#         (court_id = code like "FR_ju_cc_1",
#          institution_id = code like "FR_ju_cc")
# Output: data/constitutional/court/court_v0_1_0.csv
# ID rules: court_id       = make_id("court", <court code>)
#           institution_id = make_id("institution", <institution code>)
# Court codes: <institution code>_<number>, never renumbered.
# One row per period with the same number of seats (size).
# =============================================================================

library(dplyr)
library(readr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_file       <- "data/raw/constitutional/court/court_v0_1_0.csv"
contract_version <- "0_1_0"
output_file      <- paste0("data/constitutional/court/court_v", contract_version, ".csv")
institution_file <- paste0("data/constitutional/institution/institution_v", contract_version, ".csv")

# 1. Read (everything as text)
court_raw <- read_csv2(input_file, col_types = cols(.default = col_character()))

# 2. Prepare
court <- court_raw |>
  mutate(
    court_code        = trimws(court_id),
    institution_code  = trimws(institution_id),
    court_id          = make_id("court", court_code),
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
    !anyNA(select(court, court_id, institution_id, size, valid_from,
                  source_system, record_updated_at)),
  "A court code appears more than once" = !anyDuplicated(court$court_code),
  "size must be a positive number" = all(court$size > 0),
  "valid_from must be before valid_to" =
    all(is.na(court$valid_to) | court$valid_from < court$valid_to)
)

# No overlapping periods for the same institution
overlaps <- court |>
  inner_join(court, by = "institution_id", suffix = c("_a", "_b"),
             relationship = "many-to-many") |>
  filter(
    court_code_a < court_code_b,
    valid_from_a < coalesce(valid_to_b, "9999-12-31"),
    valid_from_b < coalesce(valid_to_a, "9999-12-31")
  )
if (nrow(overlaps) > 0) {
  print(select(overlaps, court_code_a, court_code_b))
  stop("Overlapping periods found (see above).")
}

# Foreign key check + branch check against the institution table
institution <- read_csv(institution_file, col_types = cols(.default = col_character()))
court_inst <- left_join(court, select(institution, institution_id, branch),
                        by = "institution_id")
if (anyNA(court_inst$branch)) {
  stop("Institution missing in ", institution_file, ": ",
       paste(unique(court_inst$institution_code[is.na(court_inst$branch)]),
             collapse = ", "))
}
if (any(court_inst$branch != "judicial")) {
  stop("Courts must belong to a judicial institution: ",
       paste(unique(court_inst$institution_code[court_inst$branch != "judicial"]),
             collapse = ", "))
}


# 4. Write (only the contract's columns, in the contract's order)
dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)

court |>
  select(court_id, institution_id, size, valid_from, valid_to,
         source_system, record_updated_at) |>
  write_csv(output_file, na = "")

message("Done: ", nrow(court), " courts -> ", output_file)