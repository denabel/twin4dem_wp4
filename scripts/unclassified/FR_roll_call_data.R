# =============================================================================
# French National Assembly: roll-call votes (scrutins publics), terms 14–17
#
# Reads the official open data (data.assemblee-nationale.fr) and builds a
# long data set with one row per MP x vote, including names and groups.
# Flags votes whose individual records are incomplete (variable `complete`).
#
# Project: twin4dem_wp4 
#
# Required files in data/raw/roll_call/fr/  
#   Scrutins_XIV.json.zip, Scrutins_XV.json.zip, Scrutins_XVI.json.zip,
#   Scrutins_XVII.json.zip,
#   AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip
#
# Output in data/unclassified/:
#   fr_votes_l14_l17.rds    one row per MP x vote
#   fr_mps.rds              all MPs since 1997 (id, names)
#   fr_groups.rds           all parliamentary groups since 1997
#   fr_incomplete_votes.rds votes with missing individual records
# =============================================================================

# install.packages(c("here", "jsonlite", "purrr", "dplyr", "tidyr", "zip"))
library(here)
library(jsonlite)
library(purrr)
library(dplyr)
library(tidyr)


# --- 0. Paths and helpers -----------------------------------------------------

input_dir  <- here("data", "raw", "roll_call", "fr")      # ZIP files (raw data)
output_dir <- here("data", "unclassified")                 # final data sets
# Unzipped JSON files (tens of thousands) go to the session's temp folder,
# outside the project and outside OneDrive; they are deleted when R closes.
raw_dir    <- file.path(tempdir(), "fr_rollcall_raw")
dir.create(raw_dir,    showWarnings = FALSE, recursive = TRUE)
dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)

terms <- c(XIV = 14, XV = 15, XVI = 16, XVII = 17)

# `a %||% b`: use a, or b if a does not exist (fields are missing in some votes)
`%||%` <- function(a, b) if (is.null(a)) b else a

# IDs come either as plain text or wrapped as {"#text": "..."}
get_id <- function(x) if (is.list(x)) x[["#text"]] else x

# Translate French vote categories into English
recode_position <- function(x) {
  case_when(
    x %in% c("pour")                     ~ "yes",
    x %in% c("contre")                   ~ "no",
    x %in% c("abstention", "abstentions") ~ "abstain",
    x %in% c("nonVotant", "nonVotants")  ~ "not_voting",
    TRUE ~ x
  )
}

recode_vote_type <- function(x) {
  x_low <- tolower(x)
  case_when(
    grepl("congr", x_low)     ~ "congress",
    grepl("censure", x_low)   ~ "censure_motion",
    grepl("tribune", x_low)   ~ "tribune",
    grepl("solennel", x_low)  ~ "solemn",
    grepl("ordinaire", x_low) ~ "ordinary",
    TRUE ~ x
  )
}

recode_outcome <- function(x) {
  x_low <- tolower(x)
  case_when(
    grepl("^adopt", x_low) ~ "adopted",
    grepl("^rejet", x_low) ~ "rejected",
    TRUE ~ x
  )
}


# --- 1. MPs and parliamentary groups (AMO data) -------------------------------
# Parsed once; on later runs the saved output files are reused.
# Delete fr_mps.rds / fr_groups.rds in data/unclassified/ to force a re-parse
# (e.g. after downloading a newer AMO file).

mps_cache    <- file.path(output_dir, "fr_mps.rds")
groups_cache <- file.path(output_dir, "fr_groups.rds")

if (file.exists(mps_cache) && file.exists(groups_cache)) {
  mps    <- readRDS(mps_cache)
  groups <- readRDS(groups_cache)
} else {
  amo_dir <- file.path(raw_dir, "amo")
  zip::unzip(file.path(input_dir, "AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip"),
             exdir = amo_dir)

  # One file per person (PA...)
  mp_files <- list.files(amo_dir, pattern = "^PA.*\\.json$", recursive = TRUE, full.names = TRUE)
  mps <- map_dfr(mp_files, function(f) {
    a <- fromJSON(f, simplifyVector = FALSE)$acteur
    tibble(
      mp_id      = get_id(a$uid),
      first_name = a$etatCivil$ident$prenom %||% NA_character_,
      last_name  = a$etatCivil$ident$nom    %||% NA_character_,
      civility   = a$etatCivil$ident$civ    %||% NA_character_
    )
  }, .progress = "MPs")

  # One file per body (PO...); keep parliamentary groups only (codeType "GP")
  body_files <- list.files(amo_dir, pattern = "^PO.*\\.json$", recursive = TRUE, full.names = TRUE)
  groups <- map_dfr(body_files, function(f) {
    o <- fromJSON(f, simplifyVector = FALSE)$organe
    tibble(
      group_id   = get_id(o$uid),
      body_type  = o$codeType %||% NA_character_,
      group_name = o$libelle  %||% NA_character_,
      group_abbr = o$libelleAbrev %||% o$libelleAbrege %||% NA_character_,
      group_term = as.integer(o$legislature %||% NA)
    )
  }, .progress = "Groups") |>
    filter(body_type == "GP") |>
    select(-body_type)

  saveRDS(mps,    mps_cache)
  saveRDS(groups, groups_cache)
}


# --- 2. Parsers for a single vote ---------------------------------------------

# Normalise a list of voters: the JSON contains a single object when there is
# one voter, a list when there are several, and (term 14) sometimes plain text
# for empty categories.
as_voter_list <- function(x) {
  if (is.null(x) || !is.list(x) || is.null(x$votant)) return(list())
  v <- x$votant
  if (!is.list(v)) return(list())
  if (!is.null(v$acteurRef)) list(v) else keep(v, is.list)
}

# Individual votes: one row per MP
parse_vote <- function(s) {
  group_list <- s$ventilationVotes$organe$groupes$groupe
  if (is.null(group_list)) return(NULL)
  if (!is.null(group_list$organeRef)) group_list <- list(group_list)  # only one group

  map_dfr(group_list, function(g) {
    nominal <- g$vote$decompteNominatif
    categories <- list(
      pour       = nominal$pours       %||% nominal$pour,
      contre     = nominal$contres     %||% nominal$contre,
      abstention = nominal$abstentions %||% nominal$abstention,
      nonVotant  = nominal$nonVotants  %||% nominal$nonVotant
    )

    imap_dfr(categories, function(cat, label) {
      voters <- as_voter_list(cat)
      if (length(voters) == 0) return(NULL)
      tibble(
        mp_id          = map_chr(voters, ~ .x$acteurRef %||% NA_character_),
        by_proxy       = map_chr(voters, ~ as.character(.x$parDelegation %||% NA)),
        position       = label,
        group_id       = g$organeRef %||% NA_character_,
        group_position = g$vote$positionMajoritaire %||% NA_character_
      )
    })
  }) |>
    mutate(
      vote_id     = s$uid,
      vote_number = as.integer(s$numero),
      date        = as.Date(s$dateScrutin),
      vote_type   = s$typeVote$libelleTypeVote %||% NA_character_,
      outcome     = s$sort$code %||% NA_character_,
      title       = s$titre %||% NA_character_,
      .before     = 1
    )
}

# Official totals of a vote (used for the completeness check in step 5)
parse_totals <- function(s) {
  d <- s$syntheseVote$decompte
  tibble(
    vote_id         = s$uid,
    official_yes     = as.integer(d$pour        %||% 0),
    official_no      = as.integer(d$contre      %||% 0),
    official_abstain = as.integer(d$abstentions %||% 0)
  )
}


# --- 3. Read one parliamentary term -------------------------------------------
# Two archive formats: one JSON file per vote (terms 15–17) or one large JSON
# file containing all votes (term 14). Both are detected automatically.

read_term <- function(roman, term) {
  message("\n=== Term ", term, " (", roman, ") ===")
  zipfile <- file.path(input_dir, paste0("Scrutins_", roman, ".json.zip"))
  exdir   <- file.path(raw_dir, paste0("votes_", roman))
  if (!file.exists(zipfile)) stop("File missing: ", zipfile)

  zip::unzip(zipfile, exdir = exdir)
  files <- list.files(exdir, pattern = "\\.json$", recursive = TRUE, full.names = TRUE)
  message(length(files), " JSON file(s) found")

  # per vote: individual votes + official totals; a broken vote is skipped
  parse_both <- possibly(function(s) list(votes = parse_vote(s), totals = parse_totals(s)),
                         otherwise = list(votes = NULL, totals = NULL))

  if (length(files) == 1) {
    j <- fromJSON(files, simplifyVector = FALSE)
    vote_list <- j$scrutins$scrutin %||% j$scrutin
    if (!is.null(vote_list$uid)) vote_list <- list(vote_list)
    parsed <- map(vote_list, parse_both, .progress = roman)
    n_expected <- length(vote_list)
  } else {
    parsed <- map(files, ~ parse_both(fromJSON(.x, simplifyVector = FALSE)$scrutin),
                  .progress = roman)
    n_expected <- length(files)
  }

  votes  <- bind_rows(map(parsed, "votes"))
  totals <- bind_rows(map(parsed, "totals"))

  message("Votes expected: ", n_expected, " | parsed: ", n_distinct(votes$vote_id))
  list(votes  = votes  |> mutate(term = term, .before = 1),
       totals = totals |> mutate(term = term, .before = 1))
}

results <- imap(terms, ~ read_term(roman = .y, term = .x))
votes   <- bind_rows(map(results, "votes"))
totals  <- bind_rows(map(results, "totals"))


# --- 4. Clean and enrich ------------------------------------------------------

# 4a. Types and English labels
votes <- votes |>
  mutate(
    by_proxy       = by_proxy == "true",
    position       = recode_position(position),
    group_position = recode_position(group_position),
    vote_type      = recode_vote_type(vote_type),
    outcome        = recode_outcome(outcome)
  )

# 4b. Missing group (placeholder "PO0", mainly censure motions):
#     take the group from the same MP's nearest vote in time
group_lookup <- votes |>
  filter(!is.na(group_id), group_id != "PO0") |>
  distinct(mp_id, ref_date = date, ref_group = group_id)

group_fix <- votes |>
  filter(is.na(group_id) | group_id == "PO0") |>
  distinct(vote_id, mp_id, date) |>
  left_join(group_lookup, by = "mp_id", relationship = "many-to-many") |>
  group_by(vote_id, mp_id) |>
  slice_min(abs(as.numeric(date - ref_date)), n = 1, with_ties = FALSE) |>
  ungroup() |>
  select(vote_id, mp_id, fixed_group = ref_group)

votes <- votes |>
  left_join(group_fix, by = c("vote_id", "mp_id")) |>
  mutate(
    group_imputed = !is.na(fixed_group),
    group_id      = if_else(is.na(group_id) | group_id == "PO0", fixed_group, group_id)
  ) |>
  select(-fixed_group)

# 4c. Add MP names and group labels
votes <- votes |>
  left_join(mps, by = "mp_id") |>
  left_join(select(groups, group_id, group_name, group_abbr), by = "group_id")


# --- 5. Completeness: individual records vs. official totals -------------------
# Incomplete are mainly the ordinary votes of term 14 until 02/2014 (only MPs
# deviating from their group and non-attached MPs are listed by name) and a few
# votes in terms 15 and 16.

recorded <- votes |>
  filter(position != "not_voting") |>
  count(vote_id, position) |>
  pivot_wider(names_from = position, values_from = n, values_fill = 0)

for (v in c("yes", "no", "abstain")) if (!v %in% names(recorded)) recorded[[v]] <- 0L

incomplete_votes <- totals |>
  left_join(recorded, by = "vote_id") |>
  left_join(distinct(votes, vote_id, vote_number, date, vote_type, title), by = "vote_id") |>
  mutate(missing_records = (official_yes     - coalesce(yes, 0L)) +
                           (official_no      - coalesce(no, 0L)) +
                           (official_abstain - coalesce(abstain, 0L))) |>
  filter(missing_records != 0) |>
  select(term, vote_id, vote_number, date, vote_type, title,
         official_yes, recorded_yes = yes,
         official_no, recorded_no = no,
         official_abstain, recorded_abstain = abstain,
         missing_records)

votes <- votes |>
  mutate(complete = !vote_id %in% incomplete_votes$vote_id)


# --- 6. Checks ----------------------------------------------------------------

message("\n=== Overview by term ===")
votes |>
  group_by(term) |>
  summarise(
    from          = min(date),
    to            = max(date),
    n_votes       = n_distinct(vote_id),
    n_records     = n(),
    missing_name  = sum(is.na(last_name)),
    missing_group = sum(is.na(group_abbr)),
    group_imputed = sum(group_imputed),
    incomplete_votes = n_distinct(vote_id[!complete])
  ) |>
  print(width = Inf)

count(votes, term, vote_type) |> print(n = Inf)
count(votes, term, position)  |> print(n = Inf)

message("\n=== Incomplete votes (individual records < official totals) ===")
incomplete_votes |>
  group_by(term) |>
  summarise(n_votes = n(), missing_records = sum(missing_records),
            from = min(date), to = max(date)) |>
  print()


# --- 7. Save ------------------------------------------------------------------

votes <- votes |>
  select(term, vote_id, vote_number, date, vote_type, outcome, title,
         mp_id, first_name, last_name, civility,
         position, by_proxy,
         group_id, group_name, group_abbr, group_position, group_imputed,
         complete)

saveRDS(votes,            file.path(output_dir, "fr_votes_l14_l17.rds"))
saveRDS(mps,              file.path(output_dir, "fr_mps.rds"))
saveRDS(groups,           file.path(output_dir, "fr_groups.rds"))
saveRDS(incomplete_votes, file.path(output_dir, "fr_incomplete_votes.rds"))
message("\nSaved to: ", output_dir)

# For individual-level analyses:
# votes_ind <- votes |>
#   filter(complete, vote_type %in% c("ordinary", "solemn"))
