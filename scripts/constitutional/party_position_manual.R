# =============================================================================
# TWIN4DEM – manual input for party_position.R
# Writes: data/raw/constitutional/party_position/party_position_manual.csv
# One row per cabinet and party. Rules:
#   - cabinet start (start_date) as in ParlGov for overrides, otherwise official start
#   - a manual row replaces the ParlGov row for the same cabinet and party
#   - cabinets not in ParlGov (after 2021/22) are added with all parties with seats
#   - until: from this date the party is opposition until the cabinet ends
#   - independent = party tolerates the government (check with WP5)
# Sources: German Wikipedia pages of the cabinets (Infobox "Partei(en)"),
#          see notes per row.
# =============================================================================

library(dplyr)
library(tibble)
library(readr)

# polpalId lookup from our own party crosswalk (country + PolPaL short name).
# If a short name exists twice in a country (party and grouping, e.g. UDF, PR),
# the PARTY is used.
crosswalk_file <- "data/constitutional/political_party/political_party_crosswalk_v0_1_0.csv"

lookup <- read_csv(crosswalk_file, col_types = cols(.default = col_character())) |>
  transmute(country = country_iso3, party_short = name_short, polpalId = polpal_id, entity_type) |>
  arrange(entity_type != "PARTY") |>
  distinct(country, party_short, .keep_all = TRUE) |>
  select(-entity_type)

# helper: one row per party for a cabinet
cab_rows <- function(country, cabinet_name, start_date,
                     majority = character(), opposition = character(),
                     independent = character(), until = NA_character_,
                     note = NA_character_) {
  tibble(
    country      = country,
    cabinet_name = cabinet_name,
    start_date   = start_date,
    party_short  = c(majority, independent, opposition),
    position     = c(rep("majority",    length(majority)),
                     rep("independent", length(independent)),
                     rep("opposition",  length(opposition))),
    until        = until,
    note         = note
  ) |>
    left_join(lookup, by = c("country", "party_short")) |>
    relocate(polpalId, .before = party_short)
}

manual <- bind_rows(
  
  # --- France after the 2022 election (replaces ParlGov from Borne II on) ---
  cab_rows("FRA", "Borne (after 2022 election)", "2022-06-19",
           majority   = c("RE", "MoDem", "H", "PR"),
           opposition = c("LR", "UDI", "RN", "FI", "PS", "PCF", "LE"),
           note = "replaces ParlGov Borne II (NUPES parties missing there); Agir merged into RE 2022-09-17; PR: Dominique Faure minister from 2022-11-28"),
  cab_rows("FRA", "Attal", "2024-01-09",
           majority   = c("RE", "MoDem", "H", "PR"),
           opposition = c("LR", "UDI", "RN", "FI", "PS", "PCF", "LE"),
           note = "PR: Dominique Faure minister from 2024-02-08"),
  cab_rows("FRA", "Barnier", "2024-09-05",
           majority   = c("RE", "MoDem", "H", "LR", "UDI", "PR"),
           opposition = c("RN", "FI", "PS", "PCF", "LE"),
           note = "UDI 3 members (e.g. Letard, Gatel); PR: Nathalie Delattre"),
  cab_rows("FRA", "Bayrou", "2024-12-13",
           majority   = c("RE", "MoDem", "H", "LR", "UDI", "PR"),
           opposition = c("RN", "FI", "PS", "PCF", "LE"),
           note = "PR: Nathalie Delattre; PS: no censure from Feb 2025 but stays opposition"),
  cab_rows("FRA", "Lecornu I", "2025-09-09",
           majority   = c("RE", "MoDem", "H", "LR", "UDI"),
           opposition = c("RN", "FI", "PS", "PCF", "LE"),
           note = "PR no minister, left out (no clear seats in Assemblee)"),
  cab_rows("FRA", "Lecornu II", "2025-10-10",
           majority    = c("RE", "MoDem", "H"),
           independent = c("LR", "UDI"),
           opposition  = c("RN", "FI", "PS", "PCF", "LE"),
           note = "toleration: LR and UDI officially not in government, support text by text; 6 LR ministers excluded from LR; UDI minister Gatel stayed. PS no censure but stays opposition. Check with WP5"),
  
  # --- Netherlands after ParlGov (ParlGov ends with Rutte IV, 2022-01-10) ---
  cab_rows("NLD", "Schoof", "2024-07-02",
           majority   = c("VVD", "BBB"),
           opposition = c("GL", "PvdA", "D66", "CDA", "SP", "DENK", "PvdD", "FvD",
                          "SGP", "CU", "Volt", "JA21"),
           note = "parliament after 2023 election; GL and PvdA as separate parties (joint list/group GL-PvdA)"),
  cab_rows("NLD", "Schoof", "2024-07-02",
           majority = "PVV", until = "2025-06-03",
           note = "PVV left the coalition 2025-06-03"),
  cab_rows("NLD", "Schoof", "2024-07-02",
           majority = "NSC", until = "2025-08-22",
           note = "NSC left the cabinet 2025-08-22; 0 seats after 2025 election"),
  cab_rows("NLD", "Schoof (after 2025 election)", "2025-11-12",
           majority   = c("VVD", "BBB"),
           opposition = c("PVV", "D66", "GL", "PvdA", "CDA", "JA21", "FvD", "DENK",
                          "SGP", "PvdD", "CU", "SP", "50+", "Volt"),
           note = "caretaker VVD-BBB; new Tweede Kamer from 2025-11-12 (election 2025-10-29)"),
  cab_rows("NLD", "Jetten", "2026-02-23",
           majority   = c("D66", "VVD", "CDA"),
           opposition = c("PVV", "GL", "PvdA", "JA21", "FvD", "BBB", "DENK", "SGP",
                          "PvdD", "CU", "SP", "50+", "Volt"),
           note = "minority cabinet without toleration agreement; Groep Markuszower and Mona Keijzer not in PolPaL"),
  cab_rows("NLD", "Jetten (after GL-PvdA merger)", "2026-06-13",
           majority   = c("D66", "VVD", "CDA"),
           opposition = c("PVV", "Pro", "JA21", "FvD", "BBB", "DENK", "SGP",
                          "PvdD", "CU", "SP", "50+", "Volt"),
           note = "GroenLinks and PvdA merged into Progressief Nederland 2026-06-13"),
  
  # --- Czech Republic ---
  cab_rows("CZE", "Fiala", "2021-12-17",
           majority = "Pi", until = "2024-10-01",
           note = "override: Pirates left the government, ministers resigned 2024-10-01"),
  cab_rows("CZE", "Babis III", "2025-12-15",
           majority   = c("ANO", "SPD", "AUTO"),
           opposition = c("ODS", "STAN", "KDU-ČSL", "TOP09", "Pi"),
           note = "parliament after 2025 election"),
  
  # --- Hungary ---
  cab_rows("HUN", "Orban V", "2022-05-16",
           majority = "Fidesz",
           note = "override: ParlGov codes Fidesz as opposition, only the Fidesz-KDNP alliance as cabinet party"),
  cab_rows("HUN", "Magyar", "2026-05-12",
           majority   = "TISZA",
           opposition = c("Fidesz", "KDNP", "Fidesz — KDNP", "MHM"),
           note = "parliament after 2026 election: TISZA 141, Fidesz-KDNP 52, MHM 6"),
  
  # --- Toleration (overrides of ParlGov rows, same cabinet start date) ---
  cab_rows("NLD", "Rutte I", "2010-10-14",
           independent = "PVV",
           note = "toleration: PVV support agreement; withdrew support, cabinet resigned 2012-04-23 (= next ParlGov cabinet)"),
  cab_rows("CZE", "Babis II", "2018-06-27",
           independent = "KSCM", until = "2021-04-13",
           note = "toleration: KSCM supported minority government; terminated agreement 2021-04-13"),
  cab_rows("CZE", "Zeman", "1998-07-17",
           independent = "ODS",
           note = "toleration: opposition agreement (opozicni smlouva) ODS-CSSD 1998-2002"),
  cab_rows("HUN", "Bajnai", "2009-04-14",
           independent = "SzDSz",
           note = "toleration: SzDSz supported MSZP minority government")
)

# Stop if a short name was not found (typo or party not in our table)
if (anyNA(manual$polpalId)) {
  print(distinct(filter(manual, is.na(polpalId)), country, party_short))
  stop("Short name not found in ", crosswalk_file, " (see above).")
}
print(count(manual, country, position))

write_csv2(manual, "data/raw/constitutional/party_position/party_position_manual.csv", na = "")
message(nrow(manual), " rows written")

