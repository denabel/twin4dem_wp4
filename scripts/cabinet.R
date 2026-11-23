# =============================================================================
# TWIN4DEM – cabinet
# Input : data/raw/constitutional/cabinet/cabinet_v0_1_0.csv
#         (cabinet_id = code like "FR_ex_cm_raffarin_1",
#          institution_id = code like "FR_ex_cm")
# Output: data/constitutional/cabinet/cabinet_v0_1_0.csv
# ID rules: cabinet_id     = make_id("cabinet", <cabinet code>)
#           institution_id = make_id("institution", <institution code>)
# Cabinet codes: <institution code>_<PM surname>[_<number>], never renumbered.
# =============================================================================

library(dplyr)
library(readr)

source("scripts/helpers/ids.R")
source("scripts/helpers/utils.R")

input_file       <- "data/raw/constitutional/cabinet/cabinet_v0_1_0.csv"
contract_version <- "0_1_0"
output_file      <- paste0("data/constitutional/cabinet/cabinet_v", contract_version, ".csv")
institution_file <- paste0("data/constitutional/institution/institution_v", contract_version, ".csv")

# 1. Read (everything as text)
cabinet_raw <- read_csv2(input_file, col_types = cols(.default = col_character()))

# 2. Prepare
cabinet <- cabinet_raw |>
  mutate(
    cabinet_code      = trimws(cabinet_id),
    institution_code  = trimws(institution_id),
    cabinet_id        = make_id("cabinet", cabinet_code),
    institution_id    = make_id("institution", institution_code),
    name              = trimws(name),
    size              = as.integer(size),
    valid_from        = to_iso_date(trimws(valid_from)),
    valid_to          = to_iso_date(trimws(valid_to)),
    source_system     = trimws(source_system),
    record_updated_at = to_iso_timestamp(record_updated_at)
  )


# 3. Check
stopifnot(
  "Some required fields are empty" =
    !anyNA(select(cabinet, cabinet_id, name, institution_id, size, valid_from,
                  source_system, record_updated_at)),
  "A cabinet code appears more than once" = !anyDuplicated(cabinet$cabinet_code),
  "size must be a positive number" = all(cabinet$size > 0),
  "valid_from must be before valid_to" =
    all(is.na(cabinet$valid_to) | cabinet$valid_from < cabinet$valid_to)
)

# No overlapping periods for the same institution
overlaps <- cabinet |>
  inner_join(cabinet, by = "institution_id", suffix = c("_a", "_b"),
             relationship = "many-to-many") |>
  filter(
    cabinet_code_a < cabinet_code_b,
    valid_from_a < coalesce(valid_to_b, "9999-12-31"),
    valid_from_b < coalesce(valid_to_a, "9999-12-31")
  )
if (nrow(overlaps) > 0) {
  print(select(overlaps, cabinet_code_a, cabinet_code_b))
  stop("Overlapping periods found (see above).")
}

# Foreign key check + branch check against the institution table
institution <- read_csv(institution_file, col_types = cols(.default = col_character()))
cabinet_inst <- left_join(cabinet, select(institution, institution_id, branch),
                          by = "institution_id")
if (anyNA(cabinet_inst$branch)) {
  stop("Institution missing in ", institution_file, ": ",
       paste(unique(cabinet_inst$institution_code[is.na(cabinet_inst$branch)]),
             collapse = ", "))
}
if (any(cabinet_inst$branch != "executive")) {
  stop("Cabinets must belong to an executive institution: ",
       paste(unique(cabinet_inst$institution_code[cabinet_inst$branch != "executive"]),
             collapse = ", "))
}


cabinet |>
  select(cabinet_id, name, institution_id, size, valid_from, valid_to,
         source_system, record_updated_at) |>
  write_csv(output_file, na = "")

