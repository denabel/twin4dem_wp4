# =============================================================================
# office_holding source: France, Conseil constitutionnel -> court
#   members in office since 2000, from a hand-made list (conseil-constitutionnel.fr,
#   checked against Wikipedia)
# Called by scripts/institutional/office_holding.R; leaves `office_table` (standard format,
# see there). Uses court_file from office_holding.R.
#
# Input: data/raw/institutional/office_holding/fr_conseil_constitutionnel_members_2000.csv
#        (semicolon, dates DD.MM.YYYY, end dates = last day in office)
# Rules:
#   - One row per member. Presidents get a separate row for the presidency (is_head = TRUE),
#     with member rows before / after it if the membership is longer.
#   - Former Presidents of the Republic (members by right) count only while they actually
#     sat (sitting_from / sitting_to_last_day), not for their legal lifelong membership.
#   - End dates known only to the month: the office ends before that month
#     (valid_to = first day of the month, see contract).
# office_key: FR_CC_<slug>_<member | president | member_after>
# =============================================================================

cc_members_file <- "data/raw/institutional/office_holding/fr_conseil_constitutionnel_members_2000.csv"
data_state      <- "17.12.2026"
src_system      <- "Conseil constitutionnel (conseil-constitutionnel.fr)"

cc_court <- read_csv(court_file, col_types = cols(.default = col_character())) |>
  filter(institution_id == make_id("institution", "FR_ju_cc"))
if (nrow(cc_court) != 1) stop("Expected exactly one court row for the Conseil constitutionnel in ", court_file)

dmy <- function(x) as.Date(x, format = "%d.%m.%Y")
# last day in office; for an end date known only to the month, the day before that month
last_day <- function(date, precision) if_else(!is.na(precision) & precision == "month", dmy(date) - 1, dmy(date))

cc <- read_delim(cc_members_file, delim = ";", col_types = cols(.default = col_character())) |>
  mutate(ex_officio   = ex_officio == "True",
         # members by right (former Presidents of the Republic): only while they actually sat
         start        = dmy(if_else(ex_officio, sitting_from, valid_from)),
         end_last_day = if_else(ex_officio, last_day(sitting_to_last_day, sitting_to_precision),
                                            last_day(valid_to_last_day, to_precision)),
         head_from    = dmy(president_from),
         head_last    = dmy(president_to_last_day),
         member_role  = if_else(ex_officio, "Membre de droit du Conseil constitutionnel",
                                            "Membre du Conseil constitutionnel"))

# split each membership into: member before presidency / presidency / member after presidency
no_head <- filter(cc, is.na(head_from)) |>
  mutate(segment = "member", seg_from = start, seg_last = end_last_day, is_head = FALSE, role = member_role)
before  <- filter(cc, !is.na(head_from), start < head_from) |>
  mutate(segment = "member", seg_from = start, seg_last = head_from - 1, is_head = FALSE, role = member_role)
head    <- filter(cc, !is.na(head_from)) |>
  mutate(segment = "president", seg_from = head_from, seg_last = head_last, is_head = TRUE,
         role = "Président du Conseil constitutionnel")
after   <- filter(cc, !is.na(head_from), !is.na(head_last), is.na(end_last_day) | end_last_day > head_last) |>
  mutate(segment = "member_after", seg_from = head_last + 1, seg_last = end_last_day, is_head = FALSE,
         role = member_role)

office_table <- bind_rows(no_head, before, head, after) |>
  transmute(office_key        = paste0("FR_CC_", cc_slug, "_", segment),
            person_source     = "FR_CC",
            person_source_uid = cc_slug,
            institution_type  = "court",
            institution_instance_id = cc_court$court_id,
            instance_label    = "Conseil constitutionnel",
            role, is_head,
            start             = seg_from,
            end_last_day      = seg_last,
            start_with_instance = FALSE,
            source_system     = src_system,
            data_state        = data_state,
            # extra columns for the crosswalk
            cc_slug, appointed_by, source_url)
message("FR_CC: ", nrow(office_table), " Conseil constitutionnel rows (", n_distinct(office_table$cc_slug),
        " members, ", sum(office_table$is_head), " presidencies)")
