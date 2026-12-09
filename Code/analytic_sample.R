# ==============================================================================
# Script: Code/analytic_sample.R  (helper, not run standalone)
# Purpose: Build the analytic dyad-period sample shared by the deliverables
#          pipeline (Code/generate_deliverables.R) and the supplementary
#          uncertainty check (Code/uncertainty_check.R). Single definition so
#          the two cannot drift.
# Inputs:  the adjacent-waves panel (data/processed/adjacent_waves.rds contents)
#          plus the ego/alter race lookups from Code/prep_race.R.
# Output:  a data frame of analytic dyad-periods with derived covariates
#          (persisted, closeness factor, homophily, duration terms, embeddedness).
# ==============================================================================

prep_analytic_sample <- function(raw, ego_race, alter_race) {
  raw %>%
    mutate(egoid = as.character(egoid), alterid = as.character(alterid)) %>%
    filter(kin == 0, campustie == 1, !is.na(alterid)) %>%
    left_join(ego_race, by = c("egoid" = "sender")) %>%
    left_join(alter_race, by = c("alterid" = "receiver")) %>%
    mutate(
      period = factor(period),
      persisted = as.numeric(tie_persist > 0),
      female_factor = factor(female, levels = c(0, 1), labels = c("Men", "Women")),
      alterfemale_factor = factor(alterfemale, levels = c(0, 1), labels = c("Men", "Women")),
      close_factor = factor(ifelse(close == 4, 3, close), levels = c(3, 2, 1), labels = c("Not Close", "Somewhat Close", "Close")),
      same_dorm = as.numeric(reltype == 3 | reltype == 4),
      is_friend = as.numeric(reltype == 6),
      race_homophily = case_when(
        is.na(ego_race) | is.na(alter_race) ~ "Unknown",
        ego_race == alter_race ~ "Homophilous",
        TRUE ~ "Heterophilous"
      ),
      race_homophily = factor(race_homophily, levels = c("Heterophilous", "Homophilous", "Unknown")),
      freq_daily = if_else(is.na(freq_factor), NA_real_, if_else(freq_factor == "Daily", 1, 0)),
      duration_c = scale(duration_)[, 1],
      duration_sq_c = scale(duration_^2)[, 1],
      common_alters_std = if_else(wave == 6 | is.na(common_alters), 0,
                                  (common_alters - mean(common_alters[wave != 6], na.rm = TRUE)) / sd(common_alters[wave != 6], na.rm = TRUE))
    ) %>%
    filter(!is.na(same_dorm), !is.na(freq_daily))
}
