# =============================================================================
# office_holding source: France, Senate open data (data.senat.fr)
#   senators -> chamber, one row per Senate mandate and Senate period
# Called by scripts/institutional/office_holding.R; leaves `office_table` (standard format,
# see there). Uses chamber_file from office_holding.R.
#
# Input: data/raw/institutional/person/ODSEN_ELUSEN.csv (Senate mandates; latin1, comment
#        lines starting with "%", columns by position)
# Rules:
#   - A 6-year mandate spans two periods of the chamber table, because half of the Senate is
#     renewed every 3 years -> one row per mandate and period it overlaps.
#   - The Senate end date is the last day in office, like in AMO30.
# office_key: FR_SE_<mandate id>_<year of the Senate period>
# =============================================================================

senate_mandates <- "data/raw/institutional/person/ODSEN_ELUSEN.csv"
data_state      <- "10.12.2026"
src_system      <- "Sénat open data (data.senat.fr)"

read_senate <- function(f, cols) {
  n_comment <- sum(startsWith(readLines(f, n = 50, encoding = "latin1"), "%"))
  x <- read_csv(f, skip = n_comment + 1, col_names = FALSE, locale = locale(encoding = "latin1"),
                col_types = cols(.default = col_character()))
  x <- x[, unlist(cols)]
  names(x) <- names(cols)
  x
}
sen <- read_senate(senate_mandates, list(matricule = 1, mandate_id = 6, start = 8,
                                         end_last_day = 11, end_cause = 13)) |>
  mutate(start = as.Date(substr(start, 1, 10)), end_last_day = as.Date(substr(end_last_day, 1, 10)))

# Senate periods of the chamber table (codes FR_le_se_<year>)
senate_inst <- make_id("institution", "FR_le_se")
sen_periods <- read_csv(chamber_file, col_types = cols(.default = col_character())) |>
  filter(institution_id == senate_inst) |>
  transmute(chamber_id, p_from = as.Date(valid_from), p_to = as.Date(valid_to),
            period_year = format(p_from, "%Y"))

# a mandate overlaps a period if it starts before the period ends and ends after it starts
office_table <- sen |>
  mutate(mandate_end = end_last_day + 1) |>
  cross_join(sen_periods) |>
  filter(start < coalesce(p_to, as.Date("9999-12-31")),
         coalesce(mandate_end, as.Date("9999-12-31")) > p_from) |>
  transmute(office_key        = paste0("FR_SE_", mandate_id, "_", period_year),
            person_source     = "FR_SE",
            person_source_uid = matricule,
            institution_type  = "chamber",
            institution_instance_id = chamber_id,
            instance_label    = paste0("Sénat, période ", period_year),
            role              = "Sénateur",
            is_head           = FALSE,
            start, end_last_day,
            start_with_instance = FALSE,
            source_system     = src_system,
            data_state        = data_state,
            # extra columns for the crosswalk
            senate_mandate_id = mandate_id, end_cause)
message("FR_SENATE: ", nrow(office_table), " Senate rows (", n_distinct(office_table$senate_mandate_id), " mandates)")
