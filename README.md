# TWIN4DEM WP4 data

This repository prepares data inputs for the [TWIN4DEM project](https://github.com/TWIN4DEM-project). 
Each subfolder of [`data/constitutional/`](data/constitutional) and [`data/institutional/`](data/institutional) 
takes its name from the data contract it supports. The schema definitions live in the separate 
[TWIN4DEM data contracts repository](https://github.com/TWIN4DEM-project/twin4dem-data-contracts).

## Repository layout by data contract

The layout pairs each data contract’s prepared files with its tracked inputs and R scripts.

| Data contract | Prepared folder and files | Raw folder and files | R scripts |
| --- | --- | --- | --- |
| constitutional/`cabinet` | [`data/constitutional/cabinet/`](data/constitutional/cabinet)<br>[`cabinet_v0_1_0.csv`](data/constitutional/cabinet/cabinet_v0_1_0.csv) | [`data/raw/constitutional/cabinet/`](data/raw/constitutional/cabinet)<br>[`cabinet_v0_1_0.csv`](data/raw/constitutional/cabinet/cabinet_v0_1_0.csv) | [`cabinet.R`](scripts/cabinet.R) |
| constitutional/`chamber` | [`data/constitutional/chamber/`](data/constitutional/chamber)<br>[`chamber_v0_1_0.csv`](data/constitutional/chamber/chamber_v0_1_0.csv) | [`data/raw/constitutional/chamber/`](data/raw/constitutional/chamber)<br>[`chamber_v0_1_0.csv`](data/raw/constitutional/chamber/chamber_v0_1_0.csv) | [`chamber.R`](scripts/chamber.R) |
| constitutional/`country` | [`data/constitutional/country/`](data/constitutional/country)<br>[`country_v0_1_0.csv`](data/constitutional/country/country_v0_1_0.csv) | [`data/raw/constitutional/country/`](data/raw/constitutional/country)<br>[`country_v0_1_0.csv`](data/raw/constitutional/country/country_v0_1_0.csv) | [`country.R`](scripts/country.R) |
| constitutional/`institution` | [`data/constitutional/institution/`](data/constitutional/institution)<br>[`institution_v0_1_0.csv`](data/constitutional/institution/institution_v0_1_0.csv) | [`data/raw/constitutional/institution/`](data/raw/constitutional/institution)<br>[`institution_v0_1_0.csv`](data/raw/constitutional/institution/institution_v0_1_0.csv) | [`institution.R`](scripts/institution.R) |
| constitutional/`party_position` | [`data/constitutional/party_position/`](data/constitutional/party_position)<br>[`party_position_v0_1_0.csv`](data/constitutional/party_position/party_position_v0_1_0.csv) | [`data/raw/constitutional/party_position/`](data/raw/constitutional/party_position)<br>[`PolPaL_parlgov-cabinets-2024_2026-11-30_13-41.csv`](data/raw/constitutional/party_position/PolPaL_parlgov-cabinets-2024_2026-11-30_13-41.csv)<br>[`PolPaL_parlgov-parties-2024_2026-11-30_13-41.csv`](data/raw/constitutional/party_position/PolPaL_parlgov-parties-2024_2026-11-30_13-41.csv)<br>[`parlgov_view_cabinet_2024.csv`](data/raw/constitutional/party_position/parlgov_view_cabinet_2024.csv)<br>[`party_position_manual.csv`](data/raw/constitutional/party_position/party_position_manual.csv) | [`party_position.R`](scripts/party_position.R)<br>[`party_position_manual.R`](scripts/party_position_manual.R) |
| constitutional/`political_party` | [`data/constitutional/political_party/`](data/constitutional/political_party)<br>[`political_party_v0_1_0.csv`](data/constitutional/political_party/political_party_v0_1_0.csv)<br>[`political_party_crosswalk_v0_1_0.csv`](data/constitutional/political_party/political_party_crosswalk_v0_1_0.csv) | [`data/raw/constitutional/political_party/`](data/raw/constitutional/political_party)<br>[`PolPaL_entities_2026-11-23_13-56.csv`](data/raw/constitutional/political_party/PolPaL_entities_2026-11-23_13-56.csv)<br>[`PolPaL_partyfacts-coreparties-2023_2026-11-23_13-57.csv`](data/raw/constitutional/political_party/PolPaL_partyfacts-coreparties-2023_2026-11-23_13-57.csv)<br>[`partyfacts-core-parties_2026-11-23.csv`](data/raw/constitutional/political_party/partyfacts-core-parties_2026-11-23.csv)<br>[`polpal_manual_active_in_period.csv`](data/raw/constitutional/political_party/polpal_manual_active_in_period.csv)<br>[`polpal_manual_dates.csv`](data/raw/constitutional/political_party/polpal_manual_dates.csv)<br>[`wikidata_party_dates_2026-11-26.csv`](data/raw/constitutional/political_party/wikidata_party_dates_2026-11-26.csv) | [`political_party_polpal.R`](scripts/political_party_polpal.R)<br>[`download_wikidata_party_dates.R`](scripts/download_wikidata_party_dates.R) |
| institutional/`office_holding` | [`data/institutional/office_holding/`](data/institutional/office_holding)<br>[`office_holding_v0_1_0.csv`](data/institutional/office_holding/office_holding_v0_1_0.csv)<br>[`office_holding_crosswalk_v0_1_0.csv`](data/institutional/office_holding/office_holding_crosswalk_v0_1_0.csv) | [`data/raw/institutional/office_holding/`](data/raw/institutional/office_holding)<br>[`fr_cabinet_amo_government.csv`](data/raw/institutional/office_holding/fr_cabinet_amo_government.csv) | [`office_holding.R`](scripts/institutional/office_holding.R) |
| institutional/`party_membership` | [`data/institutional/party_membership/`](data/institutional/party_membership)<br>[`party_membership_v0_1_0.csv`](data/institutional/party_membership/party_membership_v0_1_0.csv)<br>[`party_membership_crosswalk_v0_1_0.csv`](data/institutional/party_membership/party_membership_crosswalk_v0_1_0.csv) | [`data/raw/institutional/party_membership/`](data/raw/institutional/party_membership)<br>[`fr_amo_parpol_polpal.csv`](data/raw/institutional/party_membership/fr_amo_parpol_polpal.csv) | [`party_membership.R`](scripts/institutional/party_membership.R) |
| institutional/`person` | [`data/institutional/person/`](data/institutional/person)<br>[`person_v0_1_0.csv`](data/institutional/person/person_v0_1_0.csv)<br>[`person_crosswalk_v0_1_0.csv`](data/institutional/person/person_crosswalk_v0_1_0.csv) | [`data/raw/institutional/person/`](data/raw/institutional/person)<br>[`AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip`](data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip)<br>[`ODSEN_ELUSEN.csv`](data/raw/institutional/person/ODSEN_ELUSEN.csv)<br>[`ODSEN_GENERAL.csv`](data/raw/institutional/person/ODSEN_GENERAL.csv)<br>[`fr_person_register.csv`](data/raw/institutional/person/fr_person_register.csv) | [`person.R`](scripts/institutional/person.R) |

| Other location | Files and purpose |
| --- | --- |
| [`scripts/helpers/`](scripts/helpers) | [`ids.R`](scripts/helpers/ids.R)<br>[`utils.R`](scripts/helpers/utils.R)<br>Shared ID generation and date formatting |
| [`scripts/unclassified/`](scripts/unclassified) | [`FR_roll_call_data.R`](scripts/unclassified/FR_roll_call_data.R)<br>French National Assembly roll-call preparation |
| [`data/unclassified/`](data/unclassified) | [`fr_incomplete_votes.rds`](data/unclassified/fr_incomplete_votes.rds)<br>[`fr_votes_l14_l17.rds`](data/unclassified/fr_votes_l14_l17.rds)<br>French National Assembly roll-call data and completeness checks |

## Prepared data tables

Counts and column names come from the files checked into [`main` at commit `975c918`](https://github.com/denabel/twin4dem_wp4/tree/975c91835ba98acb79887418a43cce4ba31a32a9), 
checked on 14 December 2026. Parentheses after country codes give row counts. 

### Constitutional

| File | Unit of observation | Observations | Country coverage | Variables |
| --- | --- | ---: | --- | --- |
| [`cabinet_v0_1_0.csv`](data/constitutional/cabinet/cabinet_v0_1_0.csv) | Cabinet term | 21 | FR (21) | `cabinet_id`, `name`, `institution_id`, `size`, `valid_from`, `valid_to`, `source_system`, `record_updated_at` |
| [`chamber_v0_1_0.csv`](data/constitutional/chamber/chamber_v0_1_0.csv) | Legislative chamber period | 17 | FR (17) | `chamber_id`, `institution_id`, `size`, `valid_from`, `valid_to`, `source_system`, `record_updated_at` |
| [`country_v0_1_0.csv`](data/constitutional/country/country_v0_1_0.csv) | Country | 4 | FR (1), HU (1), CZ (1), NL (1) | `country_id`, `name`, `source_system`, `record_updated_at` |
| [`institution_v0_1_0.csv`](data/constitutional/institution/institution_v0_1_0.csv) | Political institution | 8 | FR (8) | `institution_id`, `name`, `branch`, `country_id`, `source_system`, `record_updated_at` |
| [`party_position_v0_1_0.csv`](data/constitutional/party_position/party_position_v0_1_0.csv) | Continuous period with the same party position | 205 | FR (56), HU (36), CZ (59), NL (54) | `party_position_id`, `political_party_id`, `position`, `valid_from`, `valid_to`, `source_system`, `record_updated_at` |
| [`political_party_v0_1_0.csv`](data/constitutional/political_party/political_party_v0_1_0.csv) | PolPaL party or grouping | 167 | FR (54), HU (37), CZ (45), NL (31) | `political_party_id`, `name`, `date_founded`, `date_dissolved`, `country_id`, `source_system`, `record_updated_at` |
| [`political_party_crosswalk_v0_1_0.csv`](data/constitutional/political_party/political_party_crosswalk_v0_1_0.csv) | PolPaL party or grouping with source IDs and date provenance | 167 | FR (54), HU (37), CZ (45), NL (31) | `political_party_id`, `polpal_id`, `country_iso3`, `entity_type`, `name_short`, `name_english`, `name_original`, `info_source`, `partyfacts_ids`, `pf_year_first`, `pf_year_last`, `wikidata_id`, `wd_shared`, `wd_inception_all`, `wd_dissolved_all`, `date_note`, `manual_note`, `wikipedia_url` |

The [PolPaL political party table](data/constitutional/political_party/political_party_v0_1_0.csv) includes parties and groupings (electoral alliances) active since 12 June 1997 and supplies the `political_party_id` used by [`party_position`](data/constitutional/party_position/party_position_v0_1_0.csv) and [`party_membership`](data/institutional/party_membership/party_membership_v0_1_0.csv). In the party position table, `majority` means the party is part of the cabinet, `independent` means it supports or tolerates the cabinet from outside (e.g. a confidence-and-supply or toleration agreement; coded manually), and `opposition` covers the other parties with seats included in the source.

### Institutional

| File | Unit of observation | Observations | Country coverage | Variables |
| --- | --- | ---: | --- | --- |
| [`office_holding_v0_1_0.csv`](data/institutional/office_holding/office_holding_v0_1_0.csv) | Person’s period in a cabinet or chamber role | 8,403 | FR (8,403) | `office_holding_id`, `person_id`, `institution_instance_id`, `institution_type`, `role`, `is_head`, `valid_from`, `valid_to`, `source_system`, `record_updated_at` |
| [`office_holding_crosswalk_v0_1_0.csv`](data/institutional/office_holding/office_holding_crosswalk_v0_1_0.csv) | Office-holding period with source IDs and mandate details | 8,403 | FR (8,403) | `office_holding_id`, `person_id`, `name`, `an_uid`, `senate_matricule`, `mandate_uid`, `institution_type`, `instance`, `role`, `ministry_label`, `department`, `dep_number`, `constituency`, `end_cause`, `source_start`, `amo_taking_office`, `source_end_last_day`, `valid_from`, `valid_to` |
| [`party_membership_v0_1_0.csv`](data/institutional/party_membership/party_membership_v0_1_0.csv) | Deputy’s period of financial affiliation with a PolPaL party or grouping | 2,165 | FR (2,165) | `party_membership_id`, `person_id`, `political_party_id`, `valid_from`, `valid_to`, `source_system`, `record_updated_at` |
| [`party_membership_crosswalk_v0_1_0.csv`](data/institutional/party_membership/party_membership_crosswalk_v0_1_0.csv) | Financial affiliation period with source record IDs and processing details | 2,165 | FR (2,165) | `party_membership_id`, `person_id`, `name`, `an_uid`, `political_party_id`, `polpal_id`, `polpal_short`, `entity_type`, `amo_parties`, `n_records`, `n_gaps_closed`, `first_record_uid`, `shortened_by_next`, `capped_at_death`, `valid_from`, `valid_to` |
| [`person_v0_1_0.csv`](data/institutional/person/person_v0_1_0.csv) | Person | 3,329 | FR (3,329) | `person_id`, `name`, `country_id`, `district`, `influence`, `dob`, `dod`, `source_system`, `record_updated_at` |
| [`person_crosswalk_v0_1_0.csv`](data/institutional/person/person_crosswalk_v0_1_0.csv) | Person with source IDs and matching details | 3,329 | FR (3,329) | `person_id`, `person_code`, `source`, `source_uid`, `an_uid`, `senate_matricule`, `match_type`, `first_name`, `last_name`, `dob`, `dob_source`, `dod_source`, `office_types` |

In `office_holding`, `institution_type` determines whether `institution_instance_id` points to a cabinet or a chamber period. A Senate mandate that spans more than one chamber period is split into one row per period. The person register preserves assigned codes across updates, including when a person later appears in a second source.

The party membership table covers 1,586 French National Assembly deputies from December 2012. It records the party or grouping each deputy designated for public party funding (*rattachement financier*). Formal party membership can differ from this designation. The script combines consecutive records for the same person and party, including gaps of up to 200 days.

### Unclassified

| File | Unit of observation | Observations | Country coverage | Variables |
| --- | --- | ---: | --- | --- |
| [`fr_incomplete_votes.rds`](data/unclassified/fr_incomplete_votes.rds) | Roll call whose recorded individual votes differ from the official totals | 744 | FR (terms 14–16) | `term`, `vote_id`, `vote_number`, `date`, `vote_type`, `title`, `official_yes`, `recorded_yes`, `official_no`, `recorded_no`, `official_abstain`, `recorded_abstain`, `missing_records` |
| [`fr_votes_l14_l17.rds`](data/unclassified/fr_votes_l14_l17.rds) | MP × roll call | 2,705,991 | FR (terms 14–17) | `term`, `vote_id`, `vote_number`, `date`, `vote_type`, `outcome`, `title`, `mp_id`, `first_name`, `last_name`, `civility`, `position`, `by_proxy`, `group_id`, `group_name`, `group_abbr`, `group_position`, `group_imputed`, `complete` |

## Raw input tables

These counts describe the complete checked-in extracts, before filtering for the four project countries. Country tags from the raw sources can include historical entities. Senate export headers are shown as supplied.

### Constitutional inputs

| File | Observations | Country coverage | Variables |
| --- | ---: | --- | --- |
| [`cabinet_v0_1_0.csv`](data/raw/constitutional/cabinet/cabinet_v0_1_0.csv) | 21 | FR | `cabinet_id`, `name`, `institution_id`, `size`, `valid_from`, `valid_to`, `source_system`, `source_url`, `record_updated_at` |
| [`chamber_v0_1_0.csv`](data/raw/constitutional/chamber/chamber_v0_1_0.csv) | 17 | FR | `chamber_id`, `institution_id`, `period_type`, `period_label`, `size`, `valid_from`, `valid_to`, `source_system`, `source_url`, `record_updated_at` |
| [`country_v0_1_0.csv`](data/raw/constitutional/country/country_v0_1_0.csv) | 4 | FR, HU, CZ, NL | `country_id`, `name`, `source_system`, `record_updated_at` |
| [`institution_v0_1_0.csv`](data/raw/constitutional/institution/institution_v0_1_0.csv) | 8 | FR | `institution_id`, `name`, `branch`, `country_id`, `source_system`, `record_updated_at` |
| [`PolPaL_parlgov-cabinets-2024_2026-11-30_13-41.csv`](data/raw/constitutional/party_position/PolPaL_parlgov-cabinets-2024_2026-11-30_13-41.csv) | 12,652 | 37 distinct source country codes, including FR, HU, CZ, NL | `countrycodePolpal`, `entryEntityId`, `entryEntityIdVar`, `entryEntityNameShort`, `entryEntityNameShortVar`, `entryEntityNameEnglish`, `entryEntityNameEnglishVar`, `entryEntityName`, `entryEntityNameVar`, `entryCountry`, `entryCountryVar`, `entryYear`, `entryYearVar`, `entryMonth`, `entryMonthVar`, `entryDay`, `entryDayVar`, `polpalId`, `nameShort`, `nameEnglish`, `name`, `entityType`, `multipleLinks`, `linkStartYear`, `linkStartMonth`, `linkStartDay`, `linkEndYear`, `linkEndMonth`, `linkEndDay`, `projectKey`, `datasetKey`, `versionKey`, `dateDownloaded`, `usedFile`, `uniqueObservationId` |
| [`PolPaL_parlgov-parties-2024_2026-11-30_13-41.csv`](data/raw/constitutional/party_position/PolPaL_parlgov-parties-2024_2026-11-30_13-41.csv) | 1,723 | 37 distinct source country codes, including FR, HU, CZ, NL | `countrycodePolpal`, `entryEntityId`, `entryEntityIdVar`, `entryEntityNameShort`, `entryEntityNameShortVar`, `entryEntityNameEnglish`, `entryEntityNameEnglishVar`, `entryEntityName`, `entryEntityNameVar`, `entryCountry`, `entryCountryVar`, `entryYear`, `entryYearVar`, `entryMonth`, `entryMonthVar`, `entryDay`, `entryDayVar`, `polpalId`, `nameShort`, `nameEnglish`, `name`, `entityType`, `multipleLinks`, `linkStartYear`, `linkStartMonth`, `linkStartDay`, `linkEndYear`, `linkEndMonth`, `linkEndDay`, `projectKey`, `datasetKey`, `versionKey`, `dateDownloaded`, `usedFile`, `uniqueObservationId` |
| [`parlgov_view_cabinet_2024.csv`](data/raw/constitutional/party_position/parlgov_view_cabinet_2024.csv) | 12,659 | 37 distinct source country codes, including FR, HU, CZ, NL | `country_name_short`, `country_name`, `election_date`, `start_date`, `cabinet_name`, `caretaker`, `cabinet_party`, `prime_minister`, `seats`, `election_seats_total`, `party_name_short`, `party_name`, `party_name_english`, `left_right`, `country_id`, `election_id`, `cabinet_id`, `previous_cabinet_id`, `party_id` |
| [`party_position_manual.csv`](data/raw/constitutional/party_position/party_position_manual.csv) | 146 | FR, HU, CZ, NL | `country`, `cabinet_name`, `start_date`, `polpalId`, `party_short`, `position`, `until`, `note` |
| [`PolPaL_entities_2026-11-23_13-56.csv`](data/raw/constitutional/political_party/PolPaL_entities_2026-11-23_13-56.csv) | 343 | FR, HU, CZ, NL, plus source tags AUH, CZS, SVK | `polpalId`, `nameShort`, `nameEnglish`, `name`, `entityType`, `wikipediaUrl`, `wikidataId`, `countries` |
| [`PolPaL_partyfacts-coreparties-2023_2026-11-23_13-57.csv`](data/raw/constitutional/political_party/PolPaL_partyfacts-coreparties-2023_2026-11-23_13-57.csv) | 303 | FR, HU, CZ, NL | `countrycodePolpal`, `entryEntityId`, `entryEntityIdVar`, `entryEntityNameShort`, `entryEntityNameShortVar`, `entryEntityNameEnglish`, `entryEntityNameEnglishVar`, `entryEntityName`, `entryEntityNameVar`, `entryCountry`, `entryCountryVar`, `entryYear`, `entryYearVar`, `entryMonth`, `entryMonthVar`, `entryDay`, `entryDayVar`, `polpalId`, `nameShort`, `nameEnglish`, `name`, `entityType`, `multipleLinks`, `linkStartYear`, `linkStartMonth`, `linkStartDay`, `linkEndYear`, `linkEndMonth`, `linkEndDay`, `projectKey`, `datasetKey`, `versionKey`, `dateDownloaded`, `usedFile`, `uniqueObservationId` |
| [`partyfacts-core-parties_2026-11-23.csv`](data/raw/constitutional/political_party/partyfacts-core-parties_2026-11-23.csv) | 7,262 | 224 distinct source country codes, including FR, HU, CZ, NL | `country`, `partyfacts_id`, `technical`, `name_short`, `name`, `name_english`, `name_other`, `year_first`, `year_last`, `share`, `share_year`, `new`, `wikipedia`, `description`, `comment`, `created`, `modified` |
| [`polpal_manual_active_in_period.csv`](data/raw/constitutional/political_party/polpal_manual_active_in_period.csv) | 77 | FR, HU, CZ, NL | `polpalId`, `country`, `nameShort`, `nameEnglish`, `active_in_period`, `note` |
| [`polpal_manual_dates.csv`](data/raw/constitutional/political_party/polpal_manual_dates.csv) | 2 | HU, CZ (via PolPaL ID) | `polpalId`, `date_founded`, `date_dissolved`, `note` |
| [`wikidata_party_dates_2026-11-26.csv`](data/raw/constitutional/political_party/wikidata_party_dates_2026-11-26.csv) | 334 | FR, HU, CZ, NL, plus AUH, CZS, SVK (via PolPaL entities) | `wikidataId`, `inception`, `inceptionPrecision`, `dissolved`, `dissolvedPrecision` |

### Institutional inputs

| File | Observations | Country coverage | Variables |
| --- | ---: | --- | --- |
| [`fr_cabinet_amo_government.csv`](data/raw/institutional/office_holding/fr_cabinet_amo_government.csv) | 17 | FR | `cabinet_code`, `cabinet_name`, `amo_gov_uid`, `amo_gov_start`, `amo_pm` |
| [`fr_amo_parpol_polpal.csv`](data/raw/institutional/party_membership/fr_amo_parpol_polpal.csv) | 59 | FR | `amo_party_uid`, `amo_label`, `amo_abbrev`, `polpal_id`, `polpal_short`, `note` |
| [`ODSEN_ELUSEN.csv`](data/raw/institutional/person/ODSEN_ELUSEN.csv) | 3,735 | FR | `Matricule`, `Qualité`, `Nom usuel`, `Prénom usuel`, `État Sénateur`, `Identifiant mandat`, `Date d'élection`, `Date de début de mandat`, `Année de début de mandat`, `Motif début de mandat`, `Date de fin de mandat`, `Année de fin de mandat`, `Motif fin de mandat`, `Commentaire` |
| [`ODSEN_GENERAL.csv`](data/raw/institutional/person/ODSEN_GENERAL.csv) | 2,012 | FR | `Matricule`, `Qualité`, `Nom usuel`, `Prénom usuel`, `État`, `Date naissance`, `Date de décès`, `Groupe politique`, `Type d'app au grp politique`, `Commission permanente`, `Circonscription`, `Fonction au Bureau du Sénat`, `Courrier électronique`, `PCS INSEE`, `Catégorie professionnelle`, `Description de la profession` |
| [`fr_person_register.csv`](data/raw/institutional/person/fr_person_register.csv) | 3,329 | FR | `person_code`, `an_uid`, `senate_matricule`, `first_name`, `last_name`, `dob`, `first_seen` |
| [`AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip`](data/raw/institutional/person/AMO30_tous_acteurs_tous_mandats_tous_organes_historique.json.zip) | 14,068 JSON records in the ZIP | FR | Nested AMO30 JSON with no shared column header. The archive contains `acteur` (3,177), `organe` (10,832) and `deport` (59) files. |

## Rebuilding the prepared tables

Run the R scripts from the repository root. Start with `country.R`, then `institution.R`, then `cabinet.R` and `chamber.R`. 
Generate the person table and crosswalk with `institutional/person.R`. Run `institutional/office_holding.R` after the cabinet, 
chamber and person scripts. It reads the AMO30 archive and the Senate exports (`ODSEN_ELUSEN.csv`, `ODSEN_GENERAL.csv`) 
under `data/raw/institutional/person/`, plus the cabinet mapping `fr_cabinet_amo_government.csv`.

For party data, `download_wikidata_party_dates.R` fetches the Wikidata founding and dissolution dates. Run it only to 
refresh the dated `wikidata_party_dates_*.csv` file; the checked-in file is sufficient otherwise. Then run 
`political_party_polpal.R` (after `country.R`), and after it `party_position.R`. Run `party_position_manual.R` after the 
PolPaL script if you need to regenerate the checked-in manual input.

Run `institutional/party_membership.R` after the person and PolPaL political party scripts. It uses their crosswalks, the AMO30 archive under `data/raw/institutional/person/`, and the French AMO30-to-PolPaL mapping.