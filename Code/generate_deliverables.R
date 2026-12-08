#!/usr/bin/env Rscript
# ==============================================================================
# Script: Code/generate_deliverables.R
# Purpose: Standalone reproducible pipeline generating all manuscript tables
#          (Tabs/*.tex) and publication figures (Plots/*.png) for the Cultural
#          Matching Egonets project.
# ==============================================================================

suppressPackageStartupMessages({
  library(tidyverse)
  library(lme4)
  library(survival)
  library(marginaleffects)
  library(here)
})

message("[1/5] Ingesting and preparing analytical data...")

# Prefer a local data/raw/ populated by Code/00_download_data.R; fall back to a
# local NetSense checkout if present.
raw_dir <- if (dir.exists(here("data", "raw"))) here("data", "raw") else
  "/home/omarlizardo/projects/NETWORKS/NetSense"

ego_race <- readRDS(here("data", "processed", "ego_race.rds")) %>% 
  mutate(sender = as.character(sender))

alter_race <- readRDS(here("data", "processed", "alter_race.rds")) %>% 
  mutate(receiver = as.character(receiver))

df_period <- readRDS(here("data", "processed", "adjacent_waves.rds")) %>%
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

dir.create(here("Tabs"), showWarnings = FALSE, recursive = TRUE)
dir.create(here("Plots"), showWarnings = FALSE, recursive = TRUE)
dir.create(here("logs"), showWarnings = FALSE, recursive = TRUE)

# ------------------------------------------------------------------------------
# DIAGNOSTIC: Node Persistence / Ego Survey Retention (Section 3.1, Response
# to Reviewers Point 8). "Waves completed" is defined at the level of the
# *network* survey instrument (i.e., whether an ego submitted a nomination
# roster in a given wave) -- not the demographics survey, which is a distinct
# instrument with different completion patterns. This reproduces the panel
# retention figures cited in the manuscript (N unique egos, mean/median waves
# completed, and the shares completing >= 4 and >= 6 of the 8 survey waves).
# ------------------------------------------------------------------------------
nets_rds_path <- file.path(raw_dir, "Data", "network_surveys_longitudinal_clean.rds")
if (file.exists(nets_rds_path)) {
  nets_raw <- readRDS(nets_rds_path)
  waves_per_ego <- nets_raw %>%
    mutate(egoid = sub("\\.0+$", "", as.character(sender))) %>%
    filter(!is.na(sender)) %>%
    distinct(egoid, wave) %>%
    count(egoid, name = "n_waves")
  n_ego_pop <- nrow(waves_per_ego)
  n_ge4 <- sum(waves_per_ego$n_waves >= 4)
  n_ge6 <- sum(waves_per_ego$n_waves >= 6)
  message(sprintf(
    "      Diagnostic: node persistence across the full NetSense network-survey population (N = %d egos): Mean = %.2f waves, Median = %.0f waves, >=4 waves: %d (%.1f%%), >=6 waves: %d (%.1f%%)",
    n_ego_pop, mean(waves_per_ego$n_waves), median(waves_per_ego$n_waves), n_ge4, 100 * n_ge4 / n_ego_pop, n_ge6, 100 * n_ge6 / n_ego_pop
  ))
  # Note: this counts a wave as "completed" if the ego appears at least once
  # as a sender in that wave's roster, after excluding rows with a missing
  # sender ID (588 rows; leaving them in would inflate the unique-ego count
  # to 189 via a spurious "NA" ego). With NA senders excluded, this exactly
  # reproduces the manuscript's reported N = 188, mean = 5.12, median = 5,
  # 80.3% (>= 4 waves), and 48.9% (>= 6 waves).
}

# ==============================================================================
# SECTION 1: DESCRIPTIVE STATISTICS (TABLES 1 & 2)
# ==============================================================================
message("[2/5] Generating descriptive tables (Tabs/desc_cont.tex, Tabs/desc_cat.tex)...")

# Table 1: Continuous Variables
# Derive every matching/mismatch variant used downstream so Table 1 reports them all.
# (Same per-domain logic as the Table 8 decomposition in Section 6; computed here on
# df_period so the descriptives precede the models.)
df_period <- df_period %>%
  mutate(
    pos_like_music = as.numeric(!is.na(egomusic_) & !is.na(altermusic_) & ((egomusic_ == 1 & altermusic_ == 1) | (egomusic_ == 2 & altermusic_ == 2))),
    pos_like_movies = as.numeric(!is.na(egomovies_) & !is.na(altermovies_) & ((egomovies_ == 1 & altermovies_ == 1) | (egomovies_ == 2 & altermovies_ == 2))),
    pos_like_books = as.numeric(!is.na(egobooks_) & !is.na(alterbooks_) & ((egobooks_ == 1 & alterbooks_ == 1) | (egobooks_ == 2 & alterbooks_ == 2))),
    pos_like_sports = as.numeric(!is.na(egosports_) & !is.na(altersports_) & ((egosports_ == 1 & altersports_ == 1) | (egosports_ == 2 & altersports_ == 2))),
    pos_like_games = as.numeric(!is.na(egogames_) & !is.na(altergames_) & ((egogames_ == 1 & altergames_ == 1) | (egogames_ == 2 & altergames_ == 2))),
    pos_like_outdoor = as.numeric(!is.na(egooutdoor_) & !is.na(alteroutdoor_) & ((egooutdoor_ == 1 & alteroutdoor_ == 1) | (egooutdoor_ == 2 & alteroutdoor_ == 2))),
    shared_pos_likes_exact = rowSums(cbind(pos_like_music, pos_like_movies, pos_like_books, pos_like_sports, pos_like_games, pos_like_outdoor), na.rm = TRUE),
    high_like_music = as.numeric(!is.na(egomusic_) & !is.na(altermusic_) & egomusic_ == 1 & altermusic_ == 1),
    high_like_movies = as.numeric(!is.na(egomovies_) & !is.na(altermovies_) & egomovies_ == 1 & altermovies_ == 1),
    high_like_books = as.numeric(!is.na(egobooks_) & !is.na(alterbooks_) & egobooks_ == 1 & alterbooks_ == 1),
    high_like_sports = as.numeric(!is.na(egosports_) & !is.na(altersports_) & egosports_ == 1 & altersports_ == 1),
    high_like_games = as.numeric(!is.na(egogames_) & !is.na(altergames_) & egogames_ == 1 & altergames_ == 1),
    high_like_outdoor = as.numeric(!is.na(egooutdoor_) & !is.na(alteroutdoor_) & egooutdoor_ == 1 & alteroutdoor_ == 1),
    shared_high_likes = rowSums(cbind(high_like_music, high_like_movies, high_like_books, high_like_sports, high_like_games, high_like_outdoor), na.rm = TRUE),
    dislike_music = as.numeric(!is.na(egomusic_) & !is.na(altermusic_) & egomusic_ == 3 & altermusic_ %in% 3:4),
    dislike_movies = as.numeric(!is.na(egomovies_) & !is.na(altermovies_) & egomovies_ == 3 & altermovies_ %in% 3:4),
    dislike_books = as.numeric(!is.na(egobooks_) & !is.na(alterbooks_) & egobooks_ == 3 & alterbooks_ %in% 3:4),
    dislike_sports = as.numeric(!is.na(egosports_) & !is.na(altersports_) & egosports_ == 3 & altersports_ %in% 3:4),
    dislike_games = as.numeric(!is.na(egogames_) & !is.na(altergames_) & egogames_ == 3 & altergames_ %in% 3:4),
    dislike_outdoor = as.numeric(!is.na(egooutdoor_) & !is.na(alteroutdoor_) & egooutdoor_ == 3 & alteroutdoor_ %in% 3:4),
    shared_dislikes = rowSums(cbind(dislike_music, dislike_movies, dislike_books, dislike_sports, dislike_games, dislike_outdoor), na.rm = TRUE),
    mismatch_music = as.numeric((egomusic_ == 1 & altermusic_ == 3) | (egomusic_ == 3 & altermusic_ == 1)),
    mismatch_movies = as.numeric((egomovies_ == 1 & altermovies_ == 3) | (egomovies_ == 3 & altermovies_ == 1)),
    mismatch_books = as.numeric((egobooks_ == 1 & alterbooks_ == 3) | (egobooks_ == 3 & alterbooks_ == 1)),
    mismatch_sports = as.numeric((egosports_ == 1 & altersports_ == 3) | (egosports_ == 3 & altersports_ == 1)),
    mismatch_games = as.numeric((egogames_ == 1 & altergames_ == 3) | (egogames_ == 3 & altergames_ == 1)),
    mismatch_outdoor = as.numeric((egooutdoor_ == 1 & alteroutdoor_ == 3) | (egooutdoor_ == 3 & alteroutdoor_ == 1)),
    num_mismatch = rowSums(cbind(mismatch_music, mismatch_movies, mismatch_books, mismatch_sports, mismatch_games, mismatch_outdoor), na.rm = TRUE)
  )

cont_vars <- list(
  "Closed-Form Cultural Matching" = df_period$num_match_closed,
  "Open-Ended Activity Matching" = df_period$open_match_count,
  "Shared Positive Interests (Exact)" = df_period$shared_pos_likes_exact,
  "Shared Strong Interests (High)" = df_period$shared_high_likes,
  "Shared Disinterest / Dislikes" = df_period$shared_dislikes,
  "Known Cultural Mismatch (1 vs 3)" = df_period$num_mismatch,
  "Cultural Network Opacity" = df_period$num_unknown,
  "Structural Embeddedness (Common Alters)" = df_period$common_alters,
  "Tie Duration (Years)" = df_period$duration_
)

cont_stats <- map_dfr(names(cont_vars), function(var_name) {
  v <- na.omit(cont_vars[[var_name]])
  tibble(
    Variable = var_name,
    Mean = sprintf("%.2f", mean(v)),
    SD = sprintf("%.2f", sd(v)),
    Min = sprintf("%.2f", min(v)),
    Max = sprintf("%.2f", max(v))
  )
})

desc_cont_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Descriptive Statistics (Continuous Variables)\\label{tbl-descriptives-cont}},",
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "colspec={Q[]Q[]Q[]Q[]Q[]},",
  "hline{2}={1-5}{solid, black, 0.05em},",
  "hline{1}={1-5}{solid, black, 0.08em},",
  paste0("hline{", nrow(cont_stats) + 2, "}={1-5}{solid, black, 0.08em},"),
  "column{1}={}{halign=l},",
  "column{2-5}={}{halign=r},",
  "}                     %% tabularray inner close",
  "& Mean & SD & Min & Max \\\\"
)

for (i in seq_len(nrow(cont_stats))) {
  r <- cont_stats[i, ]
  desc_cont_lines <- c(desc_cont_lines, sprintf("%s & \\num{%s} & \\num{%s} & \\num{%s} & \\num{%s} \\\\",
                                                r$Variable, r$Mean, r$SD, r$Min, r$Max))
}
desc_cont_lines <- c(desc_cont_lines, "\\end{talltblr}", "\\end{table}")
writeLines(desc_cont_lines, here("Tabs", "desc_cont.tex"))

# Table 2: Categorical Variables
n_tot <- nrow(df_period)
cat_rows <- tribble(
  ~Category, ~Level, ~N, ~Pct,
  "Tie Persisted (Protection from Tie Decay)", "0 (Decayed)", sum(df_period$persisted == 0), mean(df_period$persisted == 0) * 100,
  "Tie Persisted (Protection from Tie Decay)", "1 (Persisted)", sum(df_period$persisted == 1), mean(df_period$persisted == 1) * 100,
  "Ego Gender Identity", "Men", sum(df_period$female_factor == "Men", na.rm = TRUE), mean(df_period$female_factor == "Men", na.rm = TRUE) * 100,
  "Ego Gender Identity", "Women", sum(df_period$female_factor == "Women", na.rm = TRUE), mean(df_period$female_factor == "Women", na.rm = TRUE) * 100,
  "Alter Gender Identity", "Men", sum(df_period$alterfemale_factor == "Men", na.rm = TRUE), mean(df_period$alterfemale_factor == "Men", na.rm = TRUE) * 100,
  "Alter Gender Identity", "Women", sum(df_period$alterfemale_factor == "Women", na.rm = TRUE), mean(df_period$alterfemale_factor == "Women", na.rm = TRUE) * 100,
  "Subjective Closeness", "Not Close", sum(df_period$close_factor == "Not Close", na.rm = TRUE), mean(df_period$close_factor == "Not Close", na.rm = TRUE) * 100,
  "Subjective Closeness", "Somewhat Close", sum(df_period$close_factor == "Somewhat Close", na.rm = TRUE), mean(df_period$close_factor == "Somewhat Close", na.rm = TRUE) * 100,
  "Subjective Closeness", "Close", sum(df_period$close_factor == "Close", na.rm = TRUE), mean(df_period$close_factor == "Close", na.rm = TRUE) * 100,
  "Interaction Frequency", "Weekly", sum(df_period$freq_daily == 0, na.rm = TRUE), mean(df_period$freq_daily == 0, na.rm = TRUE) * 100,
  "Interaction Frequency", "Daily", sum(df_period$freq_daily == 1, na.rm = TRUE), mean(df_period$freq_daily == 1, na.rm = TRUE) * 100,
  "Race Homophily", "Heterophilous", sum(df_period$race_homophily == "Heterophilous", na.rm = TRUE), mean(df_period$race_homophily == "Heterophilous", na.rm = TRUE) * 100,
  "Race Homophily", "Homophilous", sum(df_period$race_homophily == "Homophilous", na.rm = TRUE), mean(df_period$race_homophily == "Homophilous", na.rm = TRUE) * 100,
  "Race Homophily", "Unknown", sum(df_period$race_homophily == "Unknown", na.rm = TRUE), mean(df_period$race_homophily == "Unknown", na.rm = TRUE) * 100
)

desc_cat_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Descriptive Statistics (Categorical Variables)\\label{tbl-descriptives-cat}},",
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "colspec={Q[]Q[]Q[]Q[]},",
  "hline{2}={1-4}{solid, black, 0.05em},",
  "hline{1}={1-4}{solid, black, 0.08em},",
  paste0("hline{", nrow(cat_rows) + 2, "}={1-4}{solid, black, 0.08em},"),
  "column{1,2}={}{halign=l},",
  "column{3,4}={}{halign=r},",
  "}                     %% tabularray inner close",
  "Variable & Category & N & Percent \\\\"
)

curr_cat <- ""
for (i in seq_len(nrow(cat_rows))) {
  r <- cat_rows[i, ]
  var_label <- if (r$Category != curr_cat) { curr_cat <- r$Category; r$Category } else { "" }
  desc_cat_lines <- c(desc_cat_lines, sprintf("%s & %s & \\num{%d} & \\num{%.1f}\\%% \\\\",
                                              var_label, r$Level, r$N, r$Pct))
}
desc_cat_lines <- c(desc_cat_lines, "\\end{talltblr}", "\\end{table}")
writeLines(desc_cat_lines, here("Tabs", "desc_cat.tex"))

# ------------------------------------------------------------------------------
# Table: Longitudinal Taste Stability & Consistency (Tabs/taste_stability.tex)
# ------------------------------------------------------------------------------
message("      Generating taste stability table (Tabs/taste_stability.tex)...")

demo_rds_path <- file.path(raw_dir, "Surveys", "demographics_longitudinal_clean.rds")
if (file.exists(demo_rds_path)) {
  demo_rds <- readRDS(demo_rds_path)
  
  ego_taste_long <- demo_rds %>%
    mutate(egoid = sub("\\.0+$", "", as.character(sender))) %>%
    filter(!is.na(sender)) %>%
    select(egoid, matches("^interestitems[1-6]_[1-3]$")) %>%
    pivot_longer(
      cols = matches("^interestitems[1-6]_[1-3]$"),
      names_to = c("domain_num", "wave"),
      names_pattern = "interestitems([1-6])_([1-3])",
      values_to = "interest"
    ) %>%
    mutate(
      wave = as.numeric(wave),
      domain = case_when(
        domain_num == "1" ~ "Music",
        domain_num == "2" ~ "Movies",
        domain_num == "3" ~ "Books",
        domain_num == "4" ~ "Sports",
        domain_num == "5" ~ "Games",
        domain_num == "6" ~ "Outdoor"
      ),
      interest_num = case_when(
        interest == "Very much" ~ 3,
        interest == "Somewhat" ~ 2,
        interest %in% c("Not that much", "Not at all") ~ 1,
        TRUE ~ NA_real_
      )
    )
  
  icc_df <- ego_taste_long %>%
    filter(!is.na(interest_num)) %>%
    group_by(domain) %>%
    group_modify(~ {
      fit <- lmer(interest_num ~ 1 + (1 | egoid), data = .x)
      vc <- as.data.frame(VarCorr(fit))
      var_ego <- vc$vcov[vc$grp == "egoid"]
      var_res <- vc$vcov[vc$grp == "Residual"]
      icc <- var_ego / (var_ego + var_res)
      tibble(ICC = icc)
    })
  
  stability_list <- list()
  for (d in c("Sports", "Books", "Outdoor", "Movies", "Games", "Music")) {
    d_data <- ego_taste_long %>% filter(domain == d) %>% select(egoid, wave, interest_num) %>%
      pivot_wider(names_from = wave, values_from = interest_num, names_prefix = "W")
    
    sub_12 <- d_data %>% select(W1, W2) %>% drop_na()
    r_12 <- cor(sub_12$W1, sub_12$W2)
    ex_12 <- mean(sub_12$W1 == sub_12$W2) * 100
    w1_12 <- mean(abs(sub_12$W1 - sub_12$W2) <= 1) * 100
    
    sub_23 <- d_data %>% select(W2, W3) %>% drop_na()
    r_23 <- cor(sub_23$W2, sub_23$W3)
    ex_23 <- mean(sub_23$W2 == sub_23$W3) * 100
    w1_23 <- mean(abs(sub_23$W2 - sub_23$W3) <= 1) * 100
    
    sub_13 <- d_data %>% select(W1, W3) %>% drop_na()
    r_13 <- cor(sub_13$W1, sub_13$W3)
    ex_13 <- mean(sub_13$W1 == sub_13$W3) * 100
    w1_13 <- mean(abs(sub_13$W1 - sub_13$W3) <= 1) * 100
    
    avg_r_adj <- mean(c(r_12, r_23))
    avg_ex_adj <- mean(c(ex_12, ex_23))
    avg_w1_adj <- mean(c(w1_12, w1_23))
    
    stability_list[[d]] <- tibble(
      domain = d,
      r_adj = avg_r_adj,
      exact_adj = avg_ex_adj,
      within1_adj = avg_w1_adj,
      r_w1w3 = r_13,
      exact_w1w3 = ex_13,
      within1_w1w3 = w1_13
    )
  }
  ego_stab <- bind_rows(stability_list) %>% left_join(icc_df, by = "domain")
  
  alter_t_t1 <- readRDS(here("data", "processed", "adjacent_waves.rds")) %>%
    distinct(egoid, alterid, wave, .keep_all = TRUE) %>%
    filter(tie_persist == 1) %>%
    select(egoid, alterid, wave, altermusic_, altermovies_, alterbooks_, altersports_, altergames_, alteroutdoor_) %>%
    inner_join(
      readRDS(here("data", "processed", "adjacent_waves.rds")) %>%
        distinct(egoid, alterid, wave, .keep_all = TRUE) %>%
        select(egoid, alterid, wave, 
               t1_altermusic = altermusic_,
               t1_altermovies = altermovies_,
               t1_alterbooks = alterbooks_,
               t1_altersports = altersports_,
               t1_altergames = altergames_,
               t1_alteroutdoor = alteroutdoor_) %>%
        mutate(wave = wave - 1),
      by = c("egoid", "alterid", "wave")
    )
  
  alter_stab_list <- list()
  n_alter_valid <- integer(0)  # valid rating pairs per domain, for the table note
  for (domain_name in c("Sports", "Books", "Outdoor", "Movies", "Games", "Music")) {
    d_lower <- tolower(domain_name)
    v_t <- alter_t_t1[[paste0("alter", d_lower, "_")]]
    v_t1 <- alter_t_t1[[paste0("t1_alter", d_lower)]]
    valid <- !is.na(v_t) & !is.na(v_t1) & v_t < 5 & v_t1 < 5
    n_alter_valid[domain_name] <- sum(valid)
    r_alt <- cor(v_t[valid], v_t1[valid])
    exact_alt <- mean(v_t[valid] == v_t1[valid]) * 100
    within1_alt <- mean(abs(v_t[valid] - v_t1[valid]) <= 1) * 100
    alter_stab_list[[domain_name]] <- tibble(
      domain = domain_name,
      r_alter = r_alt,
      exact_alter = exact_alt,
      within1_alter = within1_alt
    )
  }
  alter_stab <- bind_rows(alter_stab_list)
  full_stab_table <- ego_stab %>% left_join(alter_stab, by = "domain")
  
  stab_table_lines <- c(
    "\\begin{table}[htbp]",
    "\\centering",
    "\\begin{talltblr}[         %% tabularray outer open",
    "caption={Longitudinal Stability and Test-Retest Consistency of Cultural Tastes across Waves\\label{tbl-taste-stability}},",
    sprintf("note{a}={ICC (Intraclass Correlation Coefficient) estimated from two-level random intercept models decomposing between-ego versus within-ego variance across Waves 1--3. $r_{\\text{adj}}$, Exact, and $\\pm 1$ report mean adjacent wave-to-wave test-retest correlations and agreement percentages. $r_{\\text{W1}\\to\\text{W3}}$ reports multi-year stability across a 1.5-year span. Alter stability metrics are computed across consecutive waves for persisting dyads ($N = %s$ persisting dyad-waves; complete ego-alter rating pairs per domain range from %d to %d).}",
            format(nrow(alter_t_t1), big.mark = ","), min(n_alter_valid), max(n_alter_valid)),
    "]                     %% tabularray outer close",
    "{                     %% tabularray inner open",
    "colspec={Q[l,1.8cm]Q[r,1.1cm]Q[r,1.2cm]Q[r,1.2cm]Q[r,1.2cm]Q[r,1.4cm]Q[r,1.2cm]Q[r,1.2cm]},",
    "hline{2}={1-8}{solid, black, 0.05em},",
    "hline{1}={1-8}{solid, black, 0.08em},",
    "hline{8}={1-8}{solid, black, 0.08em},",
    "column{1}={}{halign=l},",
    "column{2-8}={}{halign=r},",
    "}                     %% tabularray inner close",
    "& \\SetCell[c=5]{c} Ego Self-Reported Tastes & & & & & \\SetCell[c=2]{c} Alter Perceived Tastes & \\\\",
    "Domain & ICC & $r_{\\text{adj}}$ & Exact (\\%) & $\\pm 1$ (\\%) & $r_{\\text{W1}\\to\\text{W3}}$ & $r_{\\text{alter}}$ & $\\pm 1$ (\\%) \\\\"
  )
  for (i in seq_len(nrow(full_stab_table))) {
    r <- full_stab_table[i, ]
    stab_table_lines <- c(stab_table_lines, sprintf(
      "%s & \\num{%.2f} & \\num{%.2f} & \\num{%.1f} & \\num{%.1f} & \\num{%.2f} & \\num{%.2f} & \\num{%.1f} \\\\",
      r$domain, r$ICC, r$r_adj, r$exact_adj, r$within1_adj, r$r_w1w3, r$r_alter, r$within1_alter
    ))
  }
  stab_table_lines <- c(stab_table_lines, "\\end{talltblr}", "\\end{table}")
  writeLines(stab_table_lines, here("Tabs", "taste_stability.tex"))
}

# ==============================================================================
# SECTION 2: MAIN EFFECTS MODELS (TABLE 3) & FIGURE 1 (MAIN EFFECTS PLOT)
# ==============================================================================
message("[3/5] Estimating main mixed-effects models and generating Figure 1...")

glmer_ctrl <- glmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 1e5))
# Structural embeddedness is a control in every main-effects model (Table 4).
ctrl_vars <- "same_dorm + is_friend + race_homophily + freq_daily + female_factor + alterfemale_factor + close_factor + duration_c + duration_sq_c + common_alters_std + period"

mod_closed <- glmer(
  as.formula(paste("persisted ~ num_match_closed +", ctrl_vars, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

mod_open <- glmer(
  as.formula(paste("persisted ~ num_match_closed + open_match_count +", ctrl_vars, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

mod_opac_base <- glmer(
  as.formula(paste("persisted ~ num_match_closed + open_match_count + num_unknown +", ctrl_vars, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

# Opacity-only model (no matching terms): isolates the opacity main effect
# before matching is partialled out, so its attenuation in mod_opac_base is visible.
mod_opac_only <- glmer(
  as.formula(paste("persisted ~ num_unknown +", ctrl_vars, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

# ------------------------------------------------------------------------------
# SUPPLEMENTARY DIAGNOSTICS: Structural Embeddedness (Response to Reviewers, Point 2)
# Reproduces two figures cited in the response letter/manuscript that are not
# otherwise written to any Tabs/ output: (1) the normalized closure ratio, a
# second embeddedness operationalization alongside the raw common_alters
# count, and (2) the embeddedness OR restricted to waves where the
# alter-alter acquaintance matrix was actually administered (all waves except
# Wave 6, where common_alters_std is imputed to 0 and absorbed by wave fixed
# effects).
# ------------------------------------------------------------------------------
triadic_closure_stats <- summarise(
  df_period,
  n = sum(!is.na(triadic_closure)),
  mean = mean(triadic_closure, na.rm = TRUE),
  sd = sd(triadic_closure, na.rm = TRUE),
  min = min(triadic_closure, na.rm = TRUE),
  max = max(triadic_closure, na.rm = TRUE)
)
message(sprintf(
  "      Diagnostic: normalized closure ratio (N = %d): Mean = %.3f, SD = %.3f, range [%.2f, %.2f]",
  triadic_closure_stats$n, triadic_closure_stats$mean, triadic_closure_stats$sd,
  triadic_closure_stats$min, triadic_closure_stats$max
))

mod_embed_wave_measured <- glmer(
  as.formula(paste("persisted ~ num_match_closed + open_match_count + num_unknown +", ctrl_vars, "+ (1 | egoid)")),
  data = filter(df_period, wave != 6), family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)
s_embed_wm <- summary(mod_embed_wave_measured)$coefficients
message(sprintf(
  "      Diagnostic: structural embeddedness OR restricted to waves with a measured alter-alter matrix (N = %d, excludes Wave 6): OR = %.3f, z = %.2f, p = %.4f",
  nobs(mod_embed_wave_measured), exp(s_embed_wm["common_alters_std", "Estimate"]),
  s_embed_wm["common_alters_std", "z value"], s_embed_wm["common_alters_std", "Pr(>|z|)"]
))

# Helper function to extract odds ratios, SEs, and formatting
get_coefs <- function(mod) {
  s <- summary(mod)$coefficients
  est <- s[, "Estimate"]
  se <- s[, "Std. Error"]
  pval <- s[, "Pr(>|z|)"]
  or <- exp(est)
  or_se <- or * se
  stars <- case_when(
    pval < 0.001 ~ "***",
    pval < 0.01  ~ "**",
    pval < 0.05  ~ "*",
    pval < 0.1   ~ "+",
    TRUE         ~ ""
  )
  tibble(
    term = rownames(s),
    est = est,
    se = se,
    or = or,
    or_se = or_se,
    pval = pval,
    stars = stars,
    nobs = nobs(mod),
    aic = AIC(mod),
    bic = BIC(mod)
  )
}

mods <- list(mod_closed, mod_open, mod_opac_only, mod_opac_base)
res_list <- map(mods, get_coefs)

# Audit dump: exact coefficients/p-values for every glmer/clogit in the pipeline
.coef_dump_env <- new.env(parent = emptyenv())
.coef_dump_env$frames <- list()
dump_coefs <- function(model_name, mod) {
  s <- summary(mod)$coefficients
  if ("Estimate" %in% colnames(s)) {
    .coef_dump_env$frames[[model_name]] <-
      get_coefs(mod) |> mutate(model = model_name, .before = 1)
  } else {
    # coxph/clogit layout: coef, exp(coef), se(coef), ..., z, Pr(>|z|)
    est_col <- "coef"; se_col <- "se(coef)"
    p_col <- grep("^Pr", colnames(s), value = TRUE)[1]
    .coef_dump_env$frames[[model_name]] <- tibble(
      model = model_name, term = rownames(s),
      est = s[, est_col], se = s[, se_col],
      or = exp(s[, est_col]), or_se = exp(s[, est_col]) * s[, se_col],
      pval = s[, p_col], stars = "",
      # nobs() on a clogit/coxph fit returns the event count, not the sample size
      nobs = nrow(model.frame(mod)),
      aic = tryCatch(AIC(mod), error = function(e) NA_real_),
      bic = tryCatch(BIC(mod), error = function(e) NA_real_)
    )
  }
}
dump_coefs_all <- function() {
  bind_rows(.coef_dump_env$frames) |>
    write_csv(here("logs", "model_coefficients_audit.csv"))
}
dump_coefs("main_m1_closed", mod_closed)
dump_coefs("main_m2_open", mod_open)
dump_coefs("main_m3_opacity_only", mod_opac_only)
dump_coefs("main_m4_matching_opacity", mod_opac_base)

terms_order <- c(
  "num_match_closed" = "Closed-Form Matches",
  "open_match_count" = "Open-Ended Matches",
  "num_unknown" = "Network Opacity",
  "common_alters_std" = "Structural Embeddedness (Common Alters)",
  "close_factorSomewhat Close" = "Subjective Closeness: Somewhat",
  "close_factorClose" = "Subjective Closeness: Close",
  "same_dorm" = "Roommate/Dormmate",
  "is_friend" = "Friend",
  "freq_daily" = "Frequency: Daily (vs Weekly)",
  "race_homophilyHomophilous" = "Race Homophily: Same Race",
  "duration_c" = "Tie Duration (Scaled)",
  "duration_sq_c" = "Tie Duration Sq (Scaled)"
)

table_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Odds Ratios for Protection from Tie Decay (Main Effects Models)\\label{tbl-models}},",
  "note{}={+ p \\num{< 0.1}, * p \\num{< 0.05}, ** p \\num{< 0.01}, *** p \\num{< 0.001}},",
  "note{ }={Note: All models control for ego and alter gender, structural embeddedness, non-linear tie duration, and baseline hazard variations across all 7 wave transitions; the remaining control coefficients (residential proximity, friendship, race homophily, daily contact) are omitted for space. Random intercepts for egos are included.},",
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "width=\\linewidth,",
  "colspec={X[2.5,l] X[1,c] X[1,c] X[1,c] X[1.1,c]},",
  "row{odd}={rowsep=0.5pt},",
  "row{even}={rowsep=0.5pt},",
  "hline{2}={1-5}{solid, black, 0.05em},",
  paste0("hline{", 2 * length(terms_order) + 2, "}={1-5}{solid, black, 0.05em},"),
  "hline{1}={1-5}{solid, black, 0.08em},",
  paste0("hline{", 2 * length(terms_order) + 5, "}={1-5}{solid, black, 0.08em},"),
  "}                     %% tabularray inner close",
  " & {Model 1\\\\Closed} & {Model 2\\\\+ Open} & {Model 3\\\\Opacity Only} & {Model 4\\\\+ Matches} \\\\"
)

for (t_name in names(terms_order)) {
  label <- terms_order[t_name]
  or_strs <- map_chr(res_list, function(df) {
    row <- df %>% filter(term == t_name)
    if (nrow(row) == 0) return("")
    sprintf("\\num{%.3f}%s", row$or, row$stars)
  })
  se_strs <- map_chr(res_list, function(df) {
    row <- df %>% filter(term == t_name)
    if (nrow(row) == 0) return("")
    sprintf("(\\num{%.3f})", row$or_se)
  })
  table_lines <- c(table_lines, paste(c(label, or_strs), collapse = " & ") %>% paste0(" \\\\"))
  table_lines <- c(table_lines, paste(c("", se_strs), collapse = " & ") %>% paste0(" \\\\"))
}

# Add model fit statistics
nobs_str <- paste(c("Num.Obs.", map_chr(res_list, ~ sprintf("\\num{%d}", .x$nobs[1]))), collapse = " & ") %>% paste0(" \\\\")
aic_str  <- paste(c("AIC", map_chr(res_list, ~ sprintf("\\num{%.1f}", .x$aic[1]))), collapse = " & ") %>% paste0(" \\\\")
bic_str  <- paste(c("BIC", map_chr(res_list, ~ sprintf("\\num{%.1f}", .x$bic[1]))), collapse = " & ") %>% paste0(" \\\\")

table_lines <- c(table_lines, nobs_str, aic_str, bic_str, "\\end{talltblr}", "\\end{table}")
writeLines(table_lines, here("Tabs", "main_models.tex"))

# Figure 1: Main Effects Marginal Probability Plot (Model 4, fully specified)
comp_closed <- comparisons(
  mod_opac_base,
  variables = list(num_match_closed = range(df_period$num_match_closed, na.rm = TRUE)),
  newdata = datagrid(),
  re.form = NA
) %>% as_tibble() %>% mutate(Predictor = "Closed-Form Cultural Matching (0–6)")

comp_open <- comparisons(
  mod_opac_base,
  variables = list(open_match_count = range(df_period$open_match_count, na.rm = TRUE)),
  newdata = datagrid(),
  re.form = NA
) %>% as_tibble() %>% mutate(Predictor = "Open-Ended Activity Matching (0–5)")

comp_opacity <- comparisons(
  mod_opac_base,
  variables = list(num_unknown = range(df_period$num_unknown, na.rm = TRUE)),
  newdata = datagrid(),
  re.form = NA
) %>% as_tibble() %>% mutate(Predictor = "Cultural Network Opacity (0–6)")

comp_embed_comp <- comparisons(
  mod_opac_base,
  variables = list(common_alters_std = c(0, 1)),
  newdata = datagrid(),
  re.form = NA
) %>% as_tibble() %>% mutate(Predictor = "Structural Embeddedness (+1 SD)")

comp_combined <- bind_rows(comp_closed, comp_open, comp_opacity, comp_embed_comp) %>%
  mutate(Predictor = factor(Predictor, 
                            levels = rev(c("Closed-Form Cultural Matching (0–6)", 
                                           "Open-Ended Activity Matching (0–5)", 
                                           "Cultural Network Opacity (0–6)",
                                           "Structural Embeddedness (+1 SD)")), 
                            ordered = TRUE))

p1 <- ggplot(comp_combined, aes(y = Predictor, x = estimate, fill = Predictor, color = Predictor)) +
  geom_col(width = 0.35, alpha = 0.85) +
  geom_errorbar(aes(xmin = conf.low, xmax = conf.high), width = 0.12, linewidth = 0.8, alpha = 0.25) +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1)) +
  scale_fill_manual(values = c(
    "Closed-Form Cultural Matching (0–6)" = "#1f78b4", 
    "Open-Ended Activity Matching (0–5)" = "#33a02c", 
    "Cultural Network Opacity (0–6)" = "#e31a1c",
    "Structural Embeddedness (+1 SD)" = "#ff7f00"
  )) +
  scale_color_manual(values = c(
    "Closed-Form Cultural Matching (0–6)" = "#12476b", 
    "Open-Ended Activity Matching (0–5)" = "#1e5e1a", 
    "Cultural Network Opacity (0–6)" = "#941113",
    "Structural Embeddedness (+1 SD)" = "#a65200"
  )) +
  geom_vline(xintercept = 0, linetype = "dashed", color = "gray50") +
  labs(y = NULL, x = "Average Marginal Effect on\nProbability of Protection from Tie Decay") +
  theme_minimal(base_size = 12) +
  theme(
    legend.position = "none",
    axis.text.y = element_text(face = "bold", color = "black"),
    panel.grid.major.y = element_blank(),
    panel.grid.minor = element_blank()
  )

ggsave(here("Plots", "main_effects.png"), plot = p1, width = 6.5, height = 4.2, dpi = 300)

# ==============================================================================
# SECTION 3: SUBJECTIVE CLOSENESS INTERACTIONS (FIGURE 2)
# ==============================================================================
message("[4/5] Estimating closeness interactions and generating Figure 2...")

ctrl_vars_int <- "common_alters_std + same_dorm + is_friend + race_homophily + freq_daily + female_factor * alterfemale_factor + duration_c + duration_sq_c + period"

# Full control set for the Section 6 decomposition models. ctrl_vars already
# contains structural embeddedness, so the decomposition models are nested
# versions of the fully specified main model (mod_opac_base).
ctrl_vars_full <- ctrl_vars

mod_close_int_closed <- glmer(
  as.formula(paste("persisted ~ num_match_closed * close_factor +", ctrl_vars_int, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

mod_close_int_open <- glmer(
  as.formula(paste("persisted ~ open_match_count * close_factor +", ctrl_vars_int, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

mod_close_int_unknown <- glmer(
  as.formula(paste("persisted ~ num_unknown * close_factor +", ctrl_vars_int, "+ (1 | egoid)")),
  data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

comp_int_closed <- comparisons(
  mod_close_int_closed, 
  variables = list(num_match_closed = c(0, 6)), 
  newdata = datagrid(close_factor = c("Not Close", "Somewhat Close", "Close")), 
  re.form = NA
) %>% as_tibble() %>% mutate(Cultural_Variable = "Closed-Form Cultural Matching (0–6 Domains)")

comp_int_open <- comparisons(
  mod_close_int_open, 
  variables = list(open_match_count = c(0, 5)), 
  newdata = datagrid(close_factor = c("Not Close", "Somewhat Close", "Close")), 
  re.form = NA
) %>% as_tibble() %>% mutate(Cultural_Variable = "Open-Ended Activity Matching (0–5 Activities)")

comp_int_opacity <- comparisons(
  mod_close_int_unknown, 
  variables = list(num_unknown = c(0, 6)), 
  newdata = datagrid(close_factor = c("Not Close", "Somewhat Close", "Close")), 
  re.form = NA
) %>% as_tibble() %>% mutate(Cultural_Variable = "Cultural Network Opacity (0–6 Domains)")

comp_int_combined <- bind_rows(comp_int_closed, comp_int_open, comp_int_opacity) %>%
  mutate(
    Cultural_Variable = factor(Cultural_Variable, 
                                levels = c("Closed-Form Cultural Matching (0–6 Domains)", 
                                           "Open-Ended Activity Matching (0–5 Activities)", 
                                           "Cultural Network Opacity (0–6 Domains)"), 
                                ordered = TRUE),
    close_factor = factor(close_factor, levels = c("Not Close", "Somewhat Close", "Close"), ordered = TRUE)
  )

p_int <- ggplot(comp_int_combined, aes(y = close_factor, x = estimate, fill = Cultural_Variable, color = Cultural_Variable)) +
  geom_col(width = 0.55, alpha = 0.85) +
  geom_errorbar(aes(xmin = conf.low, xmax = conf.high), width = 0.2, linewidth = 0.75, alpha = 0.25) +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1)) +
  geom_vline(xintercept = 0, linetype = "dashed", color = "gray50") +
  facet_wrap(~Cultural_Variable, ncol = 1) +
  labs(y = "Subjective Closeness", x = "Average Marginal Effect on Probability of Protection from Tie Decay") +
  scale_fill_manual(values = c(
    "Closed-Form Cultural Matching (0–6 Domains)" = "#1f78b4", 
    "Open-Ended Activity Matching (0–5 Activities)" = "#33a02c", 
    "Cultural Network Opacity (0–6 Domains)" = "#e31a1c"
  )) +
  scale_color_manual(values = c(
    "Closed-Form Cultural Matching (0–6 Domains)" = "#12476b", 
    "Open-Ended Activity Matching (0–5 Activities)" = "#1e5e1a", 
    "Cultural Network Opacity (0–6 Domains)" = "#941113"
  )) +
  theme_minimal(base_size = 11) +
  theme(
    legend.position = "none", 
    strip.text = element_text(face = "bold", size = 11, hjust = 0),
    strip.background = element_rect(fill = "gray95", color = NA),
    axis.text.y = element_text(face = "bold", color = "black"),
    axis.title.y = element_text(margin = margin(r = 6)),
    axis.title.x = element_text(margin = margin(t = 6)),
    panel.spacing = unit(1.0, "lines"),
    panel.grid.major.y = element_blank(),
    panel.grid.minor = element_blank()
  )

ggsave(here("Plots", "interaction_closeness.png"), plot = p_int, width = 6.5, height = 6.0, dpi = 300)

# Full coefficient-scale regression table for the Figure 2 interaction models
# (Reviewer 1, Point 3). Reported alongside the probability-scale contrasts in
# Tabs/closeness_contrasts.tex; product-term coefficients are not tests of
# interaction on the probability scale.
int_models <- list(
  "Closed-Form Cultural Matching" = mod_close_int_closed,
  "Open-Ended Activity Matching" = mod_close_int_open,
  "Cultural Network Opacity" = mod_close_int_unknown
)

int_coefs <- imap(int_models, function(fit, nm) {
  # broom.mixed is not a dependency; read the Wald SEs directly
  s <- summary(fit)$coefficients
  tibble(Cultural_Variable = nm, term = rownames(s),
         estimate = s[, 1], se = s[, 2], p.value = s[, 4])
}) |>
  list_rbind()

# Readable labels mirroring the main-effects table
make_term_label <- function(term) {
  tok <- c(
    "alterfemale_factorWomen"   = "Alter Female",
    "female_factorWomen"        = "Ego Female",
    "num_match_closed"          = "Closed-Form Matching",
    "open_match_count"          = "Open-Ended Activity Matching",
    "num_unknown"               = "Cultural Network Opacity",
    "close_factorSomewhat Close" = "Somewhat Close",
    "close_factorClose"         = "Close",
    "common_alters_std"         = "Structural Embeddedness",
    "same_dorm"                 = "Roommate/Dormmate",
    "is_friend"                 = "Friend",
    "race_homophilyHomophilous" = "Same Race",
    "race_homophilyUnknown"     = "Race Homophily (Unknown)",
    "freq_daily"                = "Daily Frequency",
    "duration_sq_c"             = "Tie Duration Sq",
    "duration_c"                = "Tie Duration"
  )
  out <- term
  for (k in names(tok)) out <- str_replace_all(out, fixed(k), tok[[k]])
  out <- vapply(strsplit(out, ":", fixed = TRUE),
                function(p) paste(p, collapse = " $\\times$ "), character(1))
  str_replace(out, "^periodWave ", "Wave ")
}

int_coefs <- int_coefs |> mutate(label = make_term_label(term))

fmt_star <- function(p) ifelse(is.na(p), "",
  ifelse(p < 0.001, "$^{***}$", ifelse(p < 0.01, "$^{**}$",
  ifelse(p < 0.05, "$^{*}$", ifelse(p < 0.1, "$^{+}$", "")))))
fmt_beta <- function(est, p) paste0(sprintf("%.3f", est), fmt_star(p))
fmt_se   <- function(se) sprintf("(%.3f)", se)

# Curated row order: cultural coefficients and their interactions, then controls
row_order <- c(
  "(Intercept)",
  "Closed-Form Matching", "Open-Ended Activity Matching", "Cultural Network Opacity",
  "Somewhat Close", "Close",
  "Closed-Form Matching $\\times$ Somewhat Close",
  "Closed-Form Matching $\\times$ Close",
  "Open-Ended Activity Matching $\\times$ Somewhat Close",
  "Open-Ended Activity Matching $\\times$ Close",
  "Cultural Network Opacity $\\times$ Somewhat Close",
  "Cultural Network Opacity $\\times$ Close",
  "Structural Embeddedness", "Roommate/Dormmate", "Friend",
  "Same Race", "Race Homophily (Unknown)", "Daily Frequency",
  "Ego Female", "Alter Female", "Ego Female $\\times$ Alter Female",
  "Tie Duration", "Tie Duration Sq"
)
present <- unique(int_coefs$label)
# Wave transition fixed effects and the remaining controls are in the model but
# omitted from the table (they would make it run past one page)
present <- present[!str_detect(present, "^Wave ")]
present <- present[order(match(present, row_order), na.last = TRUE)]
present <- present[present %in% row_order[seq_len(12)]]
n_cult  <- sum(present %in% row_order[seq_len(12)])
n_total <- length(present)

int_body <- unlist(lapply(present, function(lb) {
  est_cells <- character(0); se_cells <- character(0)
  for (nm in names(int_models)) {
    r <- int_coefs |> filter(Cultural_Variable == nm, label == lb)
    if (nrow(r) == 0) {
      est_cells <- c(est_cells, "--"); se_cells <- c(se_cells, "--")
    } else {
      est_cells <- c(est_cells, fmt_beta(r$estimate, r$p.value))
      se_cells  <- c(se_cells,  fmt_se(r$se))
    }
  }
  c(paste0(lb, " & ", paste(est_cells, collapse = " & "), " \\\\"),
    paste0(" & ", paste(se_cells, collapse = " & "), " \\\\"))
}))

int_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Coefficient-Scale Estimates for the Subjective Closeness Interaction Models Behind Figure \\ref{fig-closeness-interactions}\\label{tbl-interaction-closeness}},",
  "note{}={+ p \\num{< 0.1}, * p \\num{< 0.05}, ** p \\num{< 0.01}, *** p \\num{< 0.001}},",
  sprintf("note{ }={Note: All models control for ego and alter gender, structural embeddedness, residential proximity, friendship, race homophily, daily contact, non-linear tie duration, and baseline hazard variations across all 7 wave transitions (coefficients omitted for space). Random intercepts for egos are included. Product-term coefficients are conditional on the logit link and are not tests of interaction on the probability scale; see Table \\ref{tbl-closeness-contrasts} for average marginal effects and the Close--Not Close contrast. Entries are logit-scale $\\hat{\\beta}$ with standard errors in parentheses. $N = %s$ dyad-periods.},",
          format(nobs(mod_close_int_closed), big.mark = ",")),
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "width=\\linewidth,",
  "colspec={X[2.6,l] X[1,c] X[1,c] X[1,c]},",
  "row{odd}={rowsep=0.4pt},",
  "row{even}={rowsep=0.4pt},",
  "hline{1}={1-4}{solid, black, 0.08em},",
  "hline{2}={1-4}{solid, black, 0.05em},",
  if (n_cult < n_total) sprintf("hline{%d}={1-4}{solid, black, 0.05em},", 2 + 2 * n_cult),
  sprintf("hline{%d}={1-4}{solid, black, 0.08em},", 2 + 2 * n_total),
  "}                     %% tabularray inner close",
  " & {Closed-Form\\\\Matching} & {Open-Ended\\\\Activity} & {Cultural Network\\\\Opacity} \\\\",
  int_body,
  "\\end{talltblr}",
  "\\end{table}"
)

writeLines(int_lines, here("Tabs", "interaction_closeness.tex"))

# Joint likelihood ratio tests of the two product terms per measure (Section 4.2).
# Reported alongside the probability-scale contrasts: the LRT asks whether the
# interaction terms are jointly zero on the logit scale, a different question
# from whether the effect differs between closeness levels on the probability scale.
add_rhs_int <- "common_alters_std + same_dorm + is_friend + race_homophily + freq_daily + female_factor * alterfemale_factor + duration_c + duration_sq_c + close_factor + period"

lrt_int <- imap(int_models, function(fit, nm) {
  var <- switch(nm,
    "Closed-Form Cultural Matching" = "num_match_closed",
    "Open-Ended Activity Matching" = "open_match_count",
    "Cultural Network Opacity" = "num_unknown")
  m0 <- glmer(as.formula(paste("persisted ~", var, "+", add_rhs_int, "+ (1 | egoid)")),
              data = df_period, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0)
  a <- anova(m0, fit)
  tibble(Measure = nm, df = 2L, Chisq = a$Chisq[2], p = a$`Pr(>Chisq)`[2],
         AIC_additive = a$AIC[1], AIC_interaction = a$AIC[2])
}) |> list_rbind()

writeLines(c("Measure,df,Chisq,p,AIC_additive,AIC_interaction",
             sprintf("%s,%d,%.3f,%.3f,%.1f,%.1f", lrt_int$Measure, lrt_int$df,
                     lrt_int$Chisq, lrt_int$p, lrt_int$AIC_additive, lrt_int$AIC_interaction)),
           here("logs", "closeness_lrt.csv"))

# Formal probability-scale test of H3a (strong-tie amplification): average marginal
# effects (discrete change 0 -> observed maximum) by closeness level, sample-averaged,
# random effects integrated out (re.form = NA). Contrast: Close - Not Close.
mods_list <- list(
  "Closed-Form Cultural Matching" = list(fit = mod_close_int_closed, var = "num_match_closed", range = c(0, 6)),
  "Open-Ended Activity Matching" = list(fit = mod_close_int_open, var = "open_match_count", range = c(0, 5)),
  "Cultural Network Opacity" = list(fit = mod_close_int_unknown, var = "num_unknown", range = c(0, 6))
)

closeness_ame <- imap(mods_list, function(m, nm) {
  avg_comparisons(m$fit, variables = setNames(list(m$range), m$var),
                  by = "close_factor", re.form = NA)
}) |>
  imap_dfr(~ mutate(.x, Cultural_Variable = .y))

# Assert row order before positional hypothesis (levels: Not Close, Somewhat Close, Close)
stopifnot(all(table(closeness_ame$Cultural_Variable) == 3),
          all(paste0(substr(closeness_ame$close_factor, 1, 1)) %in% c("N", "S", "C")))

closeness_contrast <- imap(mods_list, function(m, nm) {
  # Close - Not Close; by levels run Not Close (b1), Somewhat Close (b2), Close (b3)
  h <- avg_comparisons(m$fit, variables = setNames(list(m$range), m$var),
                       by = "close_factor", re.form = NA, hypothesis = "b3 - b1 = 0")
  tibble(Cultural_Variable = nm, contrast = h$estimate, conf_low = h$conf.low,
         conf_high = h$conf.high, p_value = h$p.value)
}) |> list_rbind()

tab_closeness <- closeness_ame |>
  select(Cultural_Variable, close_factor, estimate, conf.low, conf.high, p.value) |>
  left_join(closeness_contrast, by = "Cultural_Variable")

# Manual talltblr (modelsummary cannot summarize a plain data.frame of estimates)
fmt_p <- function(p) cut(p, c(-Inf, 0.001, 0.01, 0.05, 0.1, Inf),
                         labels = c("***", "**", "*", "+", "")) |> as.character()
fmt_ame <- function(est, p) sprintf("\\num{%.3f}%s", est, fmt_p(p))

tab_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Average Marginal Effects by Subjective Closeness and Close--Not Close Contrast\\label{tbl-closeness-contrasts}},",
  "note{}={+ p \\num{< 0.1}, * p \\num{< 0.05}, ** p \\num{< 0.01}, *** p \\num{< 0.001}},",
  "note{ }={Note: Effects are discrete changes (0 to observed maximum of the scale), sample-averaged by closeness level, with random effects integrated out. Contrasts are Close minus Not Close.},",
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "width=\\linewidth,",
  "colspec={X[2.6,l] X[1.5,c] X[1.5,c] X[1.5,c] X[1.6,c]},",
  "row{odd}={rowsep=0.3pt},",
  "row{even}={rowsep=0.3pt},",
  "hline{1}={1-5}{solid, black, 0.08em},",
  "hline{2}={1-5}{solid, black, 0.05em},",
  "hline{5}={1-5}{solid, black, 0.08em},",
  "}                     %% tabularray inner close",
  " & Close & Somewhat Close & Not Close & Close $-$ Not Close \\\\"
)
for (nm in names(mods_list)) {
  r <- tab_closeness |> filter(Cultural_Variable == nm)
  get_row <- function(lv) {
    x <- r |> filter(close_factor == lv)
    fmt_ame(x$estimate, x$p.value)
  }
  tab_lines <- c(tab_lines,
    sprintf("%s & %s & %s & %s & %s \\\\",
            nm, get_row("Close"), get_row("Somewhat Close"), get_row("Not Close"),
            sprintf("\\num{%.3f}%s", r$contrast[1], ifelse(is.na(r$p_value[1]), "NA", fmt_p(r$p_value[1])))))
}

# Exact contrast values for the R2 number audit
writeLines(c("Cultural Variable,contrast,conf_low,conf_high,p_value",
             sprintf("%s,%.4f,%.4f,%.4f,%.4g", closeness_contrast$Cultural_Variable,
                     closeness_contrast$contrast, closeness_contrast$conf_low,
                     closeness_contrast$conf_high, closeness_contrast$p_value)),
           here("logs", "closeness_contrast_values.csv"))

tab_lines <- c(tab_lines, "\\end{talltblr}", "\\end{table}")
writeLines(tab_lines, here("Tabs", "closeness_contrasts.tex"))




# ==============================================================================
# SECTION 4: SENSITIVITY MODELS (TABLE 4) & FIGURE 3 (FE PREDICTIONS)
# ==============================================================================
message("[5/5] Estimating sensitivity models (first dissolution & ego FE), Table 4, and Figure 3...")

# Sensitivity Model 1: Absorbing First Decay (First continuous spell only)
df_period_spells <- df_period %>%
  arrange(egoid, alterid, wave) %>%
  group_by(egoid, alterid) %>%
  mutate(
    lag_wave = lag(wave),
    lag_persisted = lag(persisted),
    is_new_spell = row_number() == 1 | (!is.na(lag_persisted) & lag_persisted == 0) | (!is.na(lag_wave) & wave > lag_wave + 1),
    spell_id = cumsum(is_new_spell),
    is_first_spell = (spell_id == 1)
  ) %>%
  ungroup()

df_first <- df_period_spells %>% filter(is_first_spell)

mod_first <- glmer(
  persisted ~ num_match_closed + open_match_count + num_unknown +
    close_factor + female_factor + alterfemale_factor + same_dorm +
    is_friend + race_homophily + freq_daily + duration_c +
    duration_sq_c + period + common_alters_std + (1 | egoid),
  data = df_first,
  family = binomial,
  control = glmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 2e5))
)

# Sensitivity Model 2: Ego Fixed-Effects (Conditional Logit)
mod_fe <- clogit(
  persisted ~ num_match_closed + open_match_count + num_unknown + common_alters_std + same_dorm + is_friend + 
    race_homophily + freq_daily + alterfemale_factor + close_factor + duration_c + duration_sq_c + period + strata(egoid),
  data = df_period,
  method = "efron"
)

# Effective N for the clogit: rows in informative strata (egos with within-ego
# variation in the outcome). NB: nobs() and $nevent on a clogit/coxph fit both
# return the count of event rows (persisted ties), NOT the sample size, so the
# informative count is computed directly from the model frame.
mf_fe <- model.frame(mod_fe)
fe_strata <- mf_fe[["strata(egoid)"]]
fe_status <- mf_fe[[1]][, ncol(mf_fe[[1]])]  # Cox event indicator = tie persisted
fe_informative <- tapply(fe_status, fe_strata, function(x) { s <- sum(x); s > 0 && s < length(x) })
n_fe_informative <- sum(fe_strata %in% names(fe_informative)[fe_informative])
n_fe_egos <- sum(fe_informative)
stopifnot(n_fe_informative > 0, n_fe_egos > 0)

# Table 4: Sensitivity Models (Absorbing First Decay and Ego Fixed-Effects)
s_first <- summary(mod_first)$coefficients
s_fe <- summary(mod_fe)$coefficients
dump_coefs("absorbing_first_decay", mod_first)
dump_coefs("within_ego_clogit", mod_fe)

terms_fe <- c(
  "num_match_closed" = "Closed-Form Matches",
  "open_match_count" = "Open-Ended Matches",
  "num_unknown" = "Network Opacity",
  "common_alters_std" = "Structural Embeddedness (Common Alters)",
  "close_factorSomewhat Close" = "Subjective Closeness: Somewhat",
  "close_factorClose" = "Subjective Closeness: Close",
  "same_dorm" = "Roommate/Dormmate",
  "is_friend" = "Friend",
  "freq_daily" = "Frequency: Daily (vs Weekly)",
  "race_homophilyHomophilous" = "Race Homophily: Same Race",
  "duration_c" = "Tie Duration (Scaled)",
  "duration_sq_c" = "Tie Duration Sq (Scaled)"
)

rob_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Sensitivity Models: Absorbing First Decay and Ego Fixed-Effects\\label{tbl-robustness-models}},",
  "note{}={+ p \\num{< 0.1}, * p \\num{< 0.05}, ** p \\num{< 0.01}, *** p \\num{< 0.001}},",
  sprintf("note{ }={Note: Model 1 restricts follow-up strictly to the initial continuous tie spell until first tie decay or censoring, excluding all subsequent recurrent/rekindled spells. Model 2 stratifies the likelihood by ego (conditional logit), isolating within-ego variation; its N counts the %s dyad-periods in informative strata (%d egos with within-ego variation in the outcome), since strata without variation contribute no likelihood. Both models adjust for alter gender and wave transition fixed effects; Model 1 also includes ego gender and an ego random intercept.},",
          format(n_fe_informative, big.mark = ","), n_fe_egos),
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "width=\\linewidth,",
  "colspec={X[2.5,l] X[1.2,c] X[1.2,c]},",
  "row{odd}={rowsep=0.5pt},",
  "row{even}={rowsep=0.5pt},",
  "hline{2}={1-3}{solid, black, 0.05em},",
  paste0("hline{", 2 * length(terms_fe) + 2, "}={1-3}{solid, black, 0.05em},"),
  "hline{1}={1-3}{solid, black, 0.08em},",
  paste0("hline{", 2 * length(terms_fe) + 5, "}={1-3}{solid, black, 0.08em},"),
  "column{2-3}={}{halign=c},",
  "column{1}={}{halign=l},",
  "}                     %% tabularray inner close",
  " & Absorbing First Decay & Ego FE (clogit) \\\\"
)

for (t_name in names(terms_fe)) {
  label <- terms_fe[t_name]
  
  # Model 1 (First Dissolution)
  if (t_name %in% rownames(s_first)) {
    est1 <- exp(s_first[t_name, 1])
    se1  <- est1 * s_first[t_name, 2]
    p1   <- s_first[t_name, 4]
    star1 <- case_when(
      p1 < 0.001 ~ "***",
      p1 < 0.01  ~ "**",
      p1 < 0.05  ~ "*",
      p1 < 0.1   ~ "+",
      TRUE       ~ ""
    )
    col1_est <- sprintf("\\num{%.3f}%s", est1, star1)
    col1_se  <- sprintf("(\\num{%.3f})", se1)
  } else {
    col1_est <- ""
    col1_se  <- ""
  }
  
  # Model 2 (Ego FE)
  if (t_name %in% rownames(s_fe)) {
    est2 <- s_fe[t_name, "exp(coef)"]
    se2  <- est2 * s_fe[t_name, "se(coef)"]
    p2   <- s_fe[t_name, "Pr(>|z|)"]
    star2 <- case_when(
      p2 < 0.001 ~ "***",
      p2 < 0.01  ~ "**",
      p2 < 0.05  ~ "*",
      p2 < 0.1   ~ "+",
      TRUE       ~ ""
    )
    col2_est <- sprintf("\\num{%.3f}%s", est2, star2)
    col2_se  <- sprintf("(\\num{%.3f})", se2)
  } else {
    col2_est <- ""
    col2_se  <- ""
  }
  
  rob_lines <- c(rob_lines, sprintf("%s & %s & %s \\\\", label, col1_est, col2_est))
  rob_lines <- c(rob_lines, sprintf(" & %s & %s \\\\", col1_se, col2_se))
}

rob_lines <- c(
  rob_lines,
  sprintf("Num.Obs. & \\num{%d} & \\num{%d} \\\\", nobs(mod_first), n_fe_informative),
  sprintf("AIC & \\num{%.1f} & \\num{%.1f} \\\\", AIC(mod_first), AIC(mod_fe)),
  sprintf("BIC & \\num{%.1f} & \\num{%.1f} \\\\", BIC(mod_first), BIC(mod_fe)),
  "\\end{talltblr}",
  "\\end{table}"
)
writeLines(rob_lines, here("Tabs", "robustness_models.tex"))

# Figure 3: Counterfactual Predicted Probability Curves from Ego Fixed-Effects
vars_in_fe <- all.vars(formula(mod_fe))
df_fe_cc <- df_period[complete.cases(df_period[, vars_in_fe]), ]

rhs_formula <- ~ num_match_closed + open_match_count + num_unknown + common_alters_std + same_dorm + is_friend + 
  race_homophily + freq_daily + alterfemale_factor + close_factor + duration_c + duration_sq_c + period

beta_fe <- coef(mod_fe)
x_mat <- model.matrix(rhs_formula, data = df_fe_cc)
common_cols <- intersect(colnames(x_mat), names(beta_fe))
eta_no_alpha <- as.vector(x_mat[, common_cols] %*% beta_fe[common_cols])
df_fe_cc$eta_no_alpha <- eta_no_alpha

df_varying <- df_fe_cc %>%
  group_by(egoid) %>%
  mutate(m_i = sum(persisted), n_i = n()) %>%
  ungroup() %>%
  filter(m_i > 0, m_i < n_i)

alpha_map <- df_varying %>%
  group_by(egoid) %>%
  summarise(
    m_i = first(m_i),
    n_i = first(n_i),
    alpha = uniroot(
      function(a) sum(plogis(a + eta_no_alpha)) - m_i,
      interval = c(-20, 20)
    )$root,
    .groups = "drop"
  )

df_varying <- df_varying %>% left_join(alpha_map %>% select(egoid, alpha), by = "egoid")

get_counterfactual_me <- function(var_name, x_vals, beta_val, se_val) {
  x_actual <- df_varying[[var_name]]
  eta_other <- df_varying$alpha + df_varying$eta_no_alpha - beta_val * x_actual
  p0 <- mean(plogis(eta_other + beta_val * 0))
  
  map_dfr(x_vals, function(x) {
    eta_x <- eta_other + beta_val * x
    probs <- plogis(eta_x)
    avg_p <- mean(probs)
    me <- avg_p - p0
    grad <- mean(probs * (1 - probs) * x)
    se_me <- abs(grad) * se_val
    tibble(
      x = x,
      marginal_effect = me,
      conf_low = me - 1.96 * se_me,
      conf_high = me + 1.96 * se_me
    )
  })
}

curve_closed <- get_counterfactual_me("num_match_closed", 0:6, beta_fe["num_match_closed"], sqrt(vcov(mod_fe)["num_match_closed", "num_match_closed"])) %>%
  mutate(Predictor = "Closed-Form Cultural Matching (0–6 Domains)")

curve_open <- get_counterfactual_me("open_match_count", 0:5, beta_fe["open_match_count"], sqrt(vcov(mod_fe)["open_match_count", "open_match_count"])) %>%
  mutate(Predictor = "Open-Ended Activity Matching (0–5 Activities)")

curve_opac <- get_counterfactual_me("num_unknown", 0:6, beta_fe["num_unknown"], sqrt(vcov(mod_fe)["num_unknown", "num_unknown"])) %>%
  mutate(Predictor = "Cultural Network Opacity (0–6 Domains)")

# Log curve endpoints (0 -> max) for the manuscript number audit
curve_max <- bind_rows(curve_closed, curve_open, curve_opac) %>%
  group_by(Predictor) %>%
  summarise(max_change = last(marginal_effect) - first(marginal_effect), .groups = "drop")
writeLines(c("Predictor,max_change",
             sprintf("%s,%.4f", curve_max$Predictor, curve_max$max_change)),
           here("logs", "fe_curve_endpoints.csv"))

df_fe_me <- bind_rows(curve_closed, curve_open, curve_opac) %>%
  mutate(Predictor = factor(Predictor, levels = c(
    "Closed-Form Cultural Matching (0–6 Domains)",
    "Open-Ended Activity Matching (0–5 Activities)",
    "Cultural Network Opacity (0–6 Domains)"
  )))

p_fe <- ggplot(df_fe_me, aes(y = factor(x), x = marginal_effect, fill = Predictor, color = Predictor)) +
  geom_col(width = 0.65, alpha = 0.85) +
  geom_errorbar(aes(xmin = conf_low, xmax = conf_high), width = 0.25, linewidth = 0.7, alpha = 0.25) +
  geom_vline(xintercept = 0, linetype = "dashed", color = "gray50") +
  facet_wrap(~Predictor, scales = "free_y", ncol = 1) +
  scale_x_continuous(labels = scales::percent_format(accuracy = 1)) +
  scale_fill_manual(values = c(
    "Closed-Form Cultural Matching (0–6 Domains)" = "#1f78b4", 
    "Open-Ended Activity Matching (0–5 Activities)" = "#33a02c", 
    "Cultural Network Opacity (0–6 Domains)" = "#e31a1c"
  )) +
  scale_color_manual(values = c(
    "Closed-Form Cultural Matching (0–6 Domains)" = "#12476b", 
    "Open-Ended Activity Matching (0–5 Activities)" = "#1e5e1a", 
    "Cultural Network Opacity (0–6 Domains)" = "#941113"
  )) +
  labs(
    y = "Predictor Value (Count)",
    x = "Marginal Effect on Probability of Protection from Tie Decay (vs. 0)"
  ) +
  theme_minimal(base_size = 11) +
  theme(
    legend.position = "none",
    strip.text = element_text(face = "bold", size = 11, hjust = 0),
    strip.background = element_rect(fill = "gray95", color = NA),
    axis.text.y = element_text(face = "bold", color = "black"),
    axis.title.y = element_text(margin = margin(r = 6)),
    axis.title.x = element_text(margin = margin(t = 6)),
    panel.spacing = unit(1.0, "lines"),
    panel.grid.major.y = element_blank(),
    panel.grid.minor = element_blank()
  )

ggsave(here("Plots", "fe_predicted_probabilities.png"), plot = p_fe, width = 6.5, height = 7.0, dpi = 300)

# ==============================================================================
# SECTION 5: CROSS-CLASSIFIED & DYADIC CLUSTERING MODELS (TABLE 5 / APPENDIX)
# ==============================================================================
message("      Estimating cross-classified & dyadic clustering models (Tabs/cross_classified_models.tex)...")

df_period_cc <- df_period %>%
  mutate(
    dyad_id = if_else(egoid < alterid, paste(egoid, alterid, sep = "_"), paste(alterid, egoid, sep = "_")),
    alter_is_ego = alterid %in% unique(df_period$egoid)
  )

# Use ctrl_vars_full (adds common_alters_std) so structural embeddedness is
# estimated consistently across all four specifications in Table 5 -- the
# manuscript text and response letter both report embeddedness ORs for the
# crossed/dyad/excl.-alter-ego models, so those models must actually include it.
form_crossed <- as.formula(paste("persisted ~ num_match_closed + open_match_count + num_unknown +", ctrl_vars_full, "+ (1 | egoid) + (1 | alterid)"))
fit_crossed <- glmer(form_crossed, data = df_period_cc, family = binomial, control = glmer_ctrl, nAGQ = 0)

form_dyad <- as.formula(paste("persisted ~ num_match_closed + open_match_count + num_unknown +", ctrl_vars_full, "+ (1 | egoid) + (1 | dyad_id)"))
fit_dyad <- glmer(form_dyad, data = df_period_cc, family = binomial, control = glmer_ctrl, nAGQ = 0)

df_no_alter_ego <- df_period_cc %>% filter(!alter_is_ego)
form_no_ae <- as.formula(paste("persisted ~ num_match_closed + open_match_count + num_unknown +", ctrl_vars_full, "+ (1 | egoid)"))
fit_no_alter_ego <- glmer(form_no_ae, data = df_no_alter_ego, family = binomial, control = glmer_ctrl, nAGQ = 0)

get_full_coefs <- function(mod, name) {
  co <- summary(mod)$coefficients
  var_names <- rownames(co)
  tibble(
    Model = name,
    term = var_names,
    estimate = co[, "Estimate"],
    std_error = co[, "Std. Error"],
    p_value = co[, "Pr(>|z|)"],
    or = exp(co[, "Estimate"])
  )
}

all_mod_coefs <- bind_rows(
  get_full_coefs(mod_opac_base, "M1_Ego"),
  get_full_coefs(fit_crossed, "M2_Crossed"),
  get_full_coefs(fit_dyad, "M3_Dyad"),
  get_full_coefs(fit_no_alter_ego, "M4_Excl")
)

display_terms_cc <- c(
  "num_match_closed" = "Closed-Form Cultural Matching",
  "open_match_count" = "Open-Ended Activity Matching",
  "num_unknown" = "Cultural Network Opacity",
  "common_alters_std" = "Structural Embeddedness (Common Alters)",
  "close_factorSomewhat Close" = "Subjective Closeness: Somewhat",
  "close_factorClose" = "Subjective Closeness: Close",
  "same_dorm" = "Roommate/Dormmate",
  "is_friend" = "Friend",
  "freq_daily" = "Frequency: Daily (vs Weekly)",
  "duration_c" = "Tie Duration (Scaled)",
  "duration_sq_c" = "Tie Duration Sq (Scaled)"
)

cc_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\small",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Sensitivity Analysis: Cross-Classified Random Effects and Dyadic Clustering Models\\label{tbl-cross-classified}},",
  "note{}={+ p \\num{< 0.1}, * p \\num{< 0.05}, ** p \\num{< 0.01}, *** p \\num{< 0.001}},",
  sprintf("note{ }={Note: All models control for ego and alter gender identity, gender interaction, race homophily, structural embeddedness, and wave transition fixed effects. Model 1 is the primary hierarchical random-intercept model. Model 2 estimates crossed random intercepts for both egos and alters. Model 3 specifies random intercepts for egos and unique undirected dyads. Model 4 excludes the %d dyad-periods where alter is also a survey ego, within the complete-case modeled sample.},",
          nobs(mod_opac_base) - nobs(fit_no_alter_ego)),
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "width=\\linewidth,",
  "colspec={X[2.5,l] X[1,c] X[1,c] X[1,c] X[1.1,c]},",
  "row{odd}={rowsep=0.2pt},",
  "row{even}={rowsep=0.2pt},",
  "hline{2}={1-5}{solid, black, 0.05em},",
  paste0("hline{", 2 * length(display_terms_cc) + 2, "}={1-5}{solid, black, 0.05em},"),
  "hline{1}={1-5}{solid, black, 0.08em},",
  paste0("hline{", 2 * length(display_terms_cc) + 6, "}={1-5}{solid, black, 0.08em},"),
  "column{1}={}{halign=l},",
  "column{2-5}={}{halign=c},",
  "}                     %% tabularray inner close",
  "& {Model 1\\\\Standard} & {Model 2\\\\Crossed} & {Model 3\\\\Dyad} & {Model 4\\\\Excl. Ego-Alters} \\\\"
)

for (t in names(display_terms_cc)) {
  label <- display_terms_cc[t]
  row_ors <- c()
  row_ses <- c()
  for (m in c("M1_Ego", "M2_Crossed", "M3_Dyad", "M4_Excl")) {
    sub <- all_mod_coefs %>% filter(Model == m, term == t)
    if (nrow(sub) == 0) {
      row_ors <- c(row_ors, "")
      row_ses <- c(row_ses, "")
    } else {
      p_val <- sub$p_value
      star <- if (p_val < 0.001) "***" else if (p_val < 0.01) "**" else if (p_val < 0.05) "*" else if (p_val < 0.10) "+" else ""
      row_ors <- c(row_ors, sprintf("\\num{%.3f}%s", sub$or, star))
      row_ses <- c(row_ses, sprintf("(\\num{%.3f})", sub$std_error))
    }
  }
  cc_lines <- c(cc_lines, sprintf("%s & %s \\\\", label, paste(row_ors, collapse = " & ")))
  cc_lines <- c(cc_lines, sprintf(" & %s \\\\", paste(row_ses, collapse = " & ")))
}

# Report the actual complete-case N used by each fitted model (nobs()), not the
# raw pre-NA-drop row count of df_period_cc/df_no_alter_ego -- glmer silently
# drops rows with missing covariates, so these can differ from nrow().
n_obs <- sapply(list(mod_opac_base, fit_crossed, fit_dyad, fit_no_alter_ego), nobs)
n_egos <- sapply(list(mod_opac_base, fit_crossed, fit_dyad, fit_no_alter_ego), function(mod) length(unique(model.frame(mod)$egoid)))
var_ego_str <- sapply(list(mod_opac_base, fit_crossed, fit_dyad, fit_no_alter_ego), function(mod) {
  vc <- as.data.frame(VarCorr(mod))
  sprintf("%.3f", vc$sdcor[vc$grp == "egoid"])
})
var_alter_str <- c("", sprintf("\\num{%.3f}", as.data.frame(VarCorr(fit_crossed))$sdcor[as.data.frame(VarCorr(fit_crossed))$grp == "alterid"]),
                   sprintf("\\num{%.3f}", as.data.frame(VarCorr(fit_dyad))$sdcor[as.data.frame(VarCorr(fit_dyad))$grp == "dyad_id"]), "")

cc_lines <- c(
  cc_lines,
  sprintf("Ego Random Intercept SD ($\\sigma_u$) & \\num{%s} & \\num{%s} & \\num{%s} & \\num{%s} \\\\", var_ego_str[1], var_ego_str[2], var_ego_str[3], var_ego_str[4]),
  sprintf("Alter/Dyad Random Intercept SD & %s & %s & %s & %s \\\\", var_alter_str[1], var_alter_str[2], var_alter_str[3], var_alter_str[4]),
  sprintf("Dyad-Periods ($N$) & \\num{%d} & \\num{%d} & \\num{%d} & \\num{%d} \\\\", n_obs[1], n_obs[2], n_obs[3], n_obs[4]),
  sprintf("Unique Egos & \\num{%d} & \\num{%d} & \\num{%d} & \\num{%d} \\\\", n_egos[1], n_egos[2], n_egos[3], n_egos[4]),
  "\\end{talltblr}",
  "\\end{table}"
)

writeLines(cc_lines, here("Tabs", "cross_classified_models.tex"))

# ==============================================================================
# SECTION 6: POSITIVE LIKES VS. SHARED DISLIKES (TABLE: Tabs/dislike_models.tex)
# ==============================================================================
message("      Estimating shared likes vs. dislikes models (Tabs/dislike_models.tex)...")

df_decomposed <- df_period %>%
  mutate(
    # Exact positive likes (both 1 or both 2)
    pos_like_music = as.numeric(!is.na(egomusic_) & !is.na(altermusic_) & ((egomusic_ == 1 & altermusic_ == 1) | (egomusic_ == 2 & altermusic_ == 2))),
    pos_like_movies = as.numeric(!is.na(egomovies_) & !is.na(altermovies_) & ((egomovies_ == 1 & altermovies_ == 1) | (egomovies_ == 2 & altermovies_ == 2))),
    pos_like_books = as.numeric(!is.na(egobooks_) & !is.na(alterbooks_) & ((egobooks_ == 1 & alterbooks_ == 1) | (egobooks_ == 2 & alterbooks_ == 2))),
    pos_like_sports = as.numeric(!is.na(egosports_) & !is.na(altersports_) & ((egosports_ == 1 & altersports_ == 1) | (egosports_ == 2 & altersports_ == 2))),
    pos_like_games = as.numeric(!is.na(egogames_) & !is.na(altergames_) & ((egogames_ == 1 & altergames_ == 1) | (egogames_ == 2 & altergames_ == 2))),
    pos_like_outdoor = as.numeric(!is.na(egooutdoor_) & !is.na(alteroutdoor_) & ((egooutdoor_ == 1 & alteroutdoor_ == 1) | (egooutdoor_ == 2 & alteroutdoor_ == 2))),
    shared_pos_likes_exact = pos_like_music + pos_like_movies + pos_like_books + pos_like_sports + pos_like_games + pos_like_outdoor,
    
    # Strong high likes (both 1: Very interested)
    high_like_music = as.numeric(!is.na(egomusic_) & !is.na(altermusic_) & egomusic_ == 1 & altermusic_ == 1),
    high_like_movies = as.numeric(!is.na(egomovies_) & !is.na(altermovies_) & egomovies_ == 1 & altermovies_ == 1),
    high_like_books = as.numeric(!is.na(egobooks_) & !is.na(alterbooks_) & egobooks_ == 1 & alterbooks_ == 1),
    high_like_sports = as.numeric(!is.na(egosports_) & !is.na(altersports_) & egosports_ == 1 & altersports_ == 1),
    high_like_games = as.numeric(!is.na(egogames_) & !is.na(altergames_) & egogames_ == 1 & altergames_ == 1),
    high_like_outdoor = as.numeric(!is.na(egooutdoor_) & !is.na(alteroutdoor_) & egooutdoor_ == 1 & alteroutdoor_ == 1),
    shared_high_likes = high_like_music + high_like_movies + high_like_books + high_like_sports + high_like_games + high_like_outdoor,
    
    # Shared dislikes / disinterest (ego 3 and alter 3 or 4)
    dislike_music = as.numeric(!is.na(egomusic_) & !is.na(altermusic_) & egomusic_ == 3 & altermusic_ %in% 3:4),
    dislike_movies = as.numeric(!is.na(egomovies_) & !is.na(altermovies_) & egomovies_ == 3 & altermovies_ %in% 3:4),
    dislike_books = as.numeric(!is.na(egobooks_) & !is.na(alterbooks_) & egobooks_ == 3 & alterbooks_ %in% 3:4),
    dislike_sports = as.numeric(!is.na(egosports_) & !is.na(altersports_) & egosports_ == 3 & altersports_ %in% 3:4),
    dislike_games = as.numeric(!is.na(egogames_) & !is.na(altergames_) & egogames_ == 3 & altergames_ %in% 3:4),
    dislike_outdoor = as.numeric(!is.na(egooutdoor_) & !is.na(alteroutdoor_) & egooutdoor_ == 3 & alteroutdoor_ %in% 3:4),
    shared_dislikes = dislike_music + dislike_movies + dislike_books + dislike_sports + dislike_games + dislike_outdoor,

    # Known cultural mismatch: strong divergence, one side "Very interested" (1)
    # and the other "Not at all" (3), in either direction. Definite positions only,
    # so alter "Not Sure" (4) and "Don't Know" (5) are excluded by construction.
    mismatch_music = as.numeric((egomusic_ == 1 & altermusic_ == 3) | (egomusic_ == 3 & altermusic_ == 1)),
    mismatch_movies = as.numeric((egomovies_ == 1 & altermovies_ == 3) | (egomovies_ == 3 & altermovies_ == 1)),
    mismatch_books = as.numeric((egobooks_ == 1 & alterbooks_ == 3) | (egobooks_ == 3 & alterbooks_ == 1)),
    mismatch_sports = as.numeric((egosports_ == 1 & altersports_ == 3) | (egosports_ == 3 & altersports_ == 1)),
    mismatch_games = as.numeric((egogames_ == 1 & altergames_ == 3) | (egogames_ == 3 & altergames_ == 1)),
    mismatch_outdoor = as.numeric((egooutdoor_ == 1 & alteroutdoor_ == 3) | (egooutdoor_ == 3 & alteroutdoor_ == 1)),
    num_mismatch = rowSums(cbind(mismatch_music, mismatch_movies, mismatch_books, mismatch_sports, mismatch_games, mismatch_outdoor), na.rm = TRUE)
  )

mod_decomp1 <- glmer(
  as.formula(paste("persisted ~ shared_pos_likes_exact + shared_dislikes + open_match_count + num_unknown +", ctrl_vars_full, "+ (1 | egoid)")),
  data = df_decomposed, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

mod_decomp2 <- glmer(
  as.formula(paste("persisted ~ shared_high_likes + shared_dislikes + open_match_count + num_unknown +", ctrl_vars_full, "+ (1 | egoid)")),
  data = df_decomposed, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

# Model 4: opacity + known mismatch only (no matching terms), so the two
# cognitive-access constructs are estimated side by side. This tests that
# known disagreement and Don't-Know ignorance are separate predictors of decay.
mod_decomp3 <- glmer(
  as.formula(paste("persisted ~ num_unknown + num_mismatch +", ctrl_vars_full, "+ (1 | egoid)")),
  data = df_decomposed, family = binomial(link = "logit"), control = glmer_ctrl, nAGQ = 0
)

s_agg <- summary(mod_opac_base)$coefficients
s_d1 <- summary(mod_decomp1)$coefficients
s_d2 <- summary(mod_decomp2)$coefficients
s_d3 <- summary(mod_decomp3)$coefficients

dislike_terms <- c(
  "num_match_closed" = "Closed-Form Cultural Matching (Aggregated)",
  "shared_pos_likes_exact" = "Shared Positive Interests (Exact)",
  "shared_high_likes" = "Shared Strong Interests (High)",
  "shared_dislikes" = "Shared Disinterest / Dislikes",
  "num_mismatch" = "Known Cultural Mismatch (1 vs 3)",
  "open_match_count" = "Open-Ended Activity Matching",
  "num_unknown" = "Cultural Network Opacity",
  "common_alters_std" = "Structural Embeddedness (Common Alters)",
  "close_factorSomewhat Close" = "Subjective Closeness: Somewhat",
  "close_factorClose" = "Subjective Closeness: Close"
)

dislike_lines <- c(
  "\\begin{table}[htbp]",
  "\\centering",
  "\\small",
  "\\begin{talltblr}[         %% tabularray outer open",
  "caption={Sensitivity Analysis: Decomposing Shared Positive Interests versus Shared Disinterest\\label{tbl-dislikes}},",
  "note{}={+ p \\num{< 0.1}, * p \\num{< 0.05}, ** p \\num{< 0.01}, *** p \\num{< 0.001}},",
  sprintf("note{ }={Note: All models include controls for ego and alter gender identity, gender interaction, race homophily, wave transition fixed effects, and ego random intercepts ($N = %s$ dyad-periods across %d egos). Model 1 is the primary aggregated matching model. Model 2 decomposes closed-form matching into exact positive interest matches and shared disinterest. Model 3 isolates strong positive matches (ego reporting ``Very much'' interest and reporting that the alter shares it). Model 4 enters cultural network opacity and known cultural mismatch (domains where ego reports ``Very interested'' interest and reports that the alter is ``Not at all'' interested, in either direction) together, with no matching terms, so the two cognitive-access constructs are estimated side by side and the mismatch coefficient is not a residual of known matches. All alter ratings are ego-reported perceptions, not direct alter self-reports. Control coefficients other than structural embeddedness and subjective closeness are omitted for space.},",
          format(nobs(mod_decomp1), big.mark = ","), length(unique(model.frame(mod_decomp1)$egoid))),
  "]                     %% tabularray outer close",
  "{                     %% tabularray inner open",
  "width=\\linewidth,",
  "colspec={X[2.3,l] X[1.2,c] X[1.2,c] X[1.2,c] X[1.2,c]},",
  "row{odd}={rowsep=0.2pt},",
  "row{even}={rowsep=0.2pt},",
  "hline{2}={1-5}{solid, black, 0.05em},",
  paste0("hline{", 2 * length(dislike_terms) + 2, "}={1-5}{solid, black, 0.05em},"),
  "hline{1}={1-5}{solid, black, 0.08em},",
  paste0("hline{", 2 * length(dislike_terms) + 5, "}={1-5}{solid, black, 0.08em},"),
  "column{1}={}{halign=l},",
  "column{2-5}={}{halign=c},",
  "}                     %% tabularray inner close",
  "& {Model 1\\\\Aggregated} & {Model 2\\\\Exact Likes} & {Model 3\\\\High Likes} & {Model 4\\\\Opacity + Mismatch} \\\\"
)

for (t in names(dislike_terms)) {
  label <- dislike_terms[t]
  row_ors <- c()
  row_ses <- c()
  for (s_mat in list(s_agg, s_d1, s_d2, s_d3)) {
    if (t %in% rownames(s_mat)) {
      est <- s_mat[t, "Estimate"]
      se <- s_mat[t, "Std. Error"]
      p_val <- s_mat[t, "Pr(>|z|)"]
      or <- exp(est)
      star <- if (p_val < 0.001) "***" else if (p_val < 0.01) "**" else if (p_val < 0.05) "*" else if (p_val < 0.10) "+" else ""
      row_ors <- c(row_ors, sprintf("\\num{%.3f}%s", or, star))
      row_ses <- c(row_ses, sprintf("(\\num{%.3f})", se))
    } else {
      row_ors <- c(row_ors, "")
      row_ses <- c(row_ses, "")
    }
  }
  dislike_lines <- c(dislike_lines, sprintf("%s & %s \\\\", label, paste(row_ors, collapse = " & ")))
  dislike_lines <- c(dislike_lines, sprintf(" & %s \\\\", paste(row_ses, collapse = " & ")))
}

dislike_lines <- c(
  dislike_lines,
  sprintf("Ego Random Intercept SD ($\\sigma_u$) & \\num{%.3f} & \\num{%.3f} & \\num{%.3f} & \\num{%.3f} \\\\", 
          as.data.frame(VarCorr(mod_opac_base))$sdcor[1], as.data.frame(VarCorr(mod_decomp1))$sdcor[1], as.data.frame(VarCorr(mod_decomp2))$sdcor[1], as.data.frame(VarCorr(mod_decomp3))$sdcor[1]),
  sprintf("Dyad-Periods ($N$) & \\num{%d} & \\num{%d} & \\num{%d} & \\num{%d} \\\\", nobs(mod_opac_base), nobs(mod_decomp1), nobs(mod_decomp2), nobs(mod_decomp3)),
  sprintf("Unique Egos & \\num{%d} & \\num{%d} & \\num{%d} & \\num{%d} \\\\",
          length(unique(model.frame(mod_opac_base)$egoid)), length(unique(model.frame(mod_decomp1)$egoid)), length(unique(model.frame(mod_decomp2)$egoid)), length(unique(model.frame(mod_decomp3)$egoid))),
  "\\end{talltblr}",
  "\\end{table}"
)

writeLines(dislike_lines, here("Tabs", "dislike_models.tex"))

message("All manuscript deliverables (Tabs/ and Plots/) generated successfully!")

# ==============================================================================
# SECTION 7: TIE-SEQUENCE COMBINATORICS (Section 3 prose numbers)
# ==============================================================================
message("[6/7] Tie-sequence combinatorics over all 8 waves...")

nets_full <- readRDS(file.path(raw_dir, "Data", "network_surveys_longitudinal_clean.rds"))
dyad_hist <- nets_full %>%
  filter(!is.na(receiver)) %>%
  mutate(
    egoid = sub("\\.0+$", "", as.character(sender)),
    alterid = sub("\\.0+$", "", as.character(receiver))
  ) %>%
  # universe: every ego-alter pair ever nominated (no kin/campus filters)
  distinct(egoid, alterid, wave) %>%
  mutate(pres = 1L) %>%
  complete(nesting(egoid, alterid), wave = 1:8, fill = list(pres = 0L)) %>%
  arrange(egoid, alterid, wave) %>%
  group_by(egoid, alterid) %>%
  summarise(seq = paste(pres, collapse = ""), .groups = "drop")

seq_stats <- dyad_hist %>%
  mutate(
    ever = str_detect(seq, "1"),
    contiguous = str_detect(seq, "^0*1+0*$"),
    intermittent = ever & !contiguous
  )
n_dyads_hist <- nrow(seq_stats)
n_configs <- n_distinct(seq_stats$seq)
n_contig <- sum(seq_stats$contiguous)
n_interm <- sum(seq_stats$intermittent)

# First-spell vs recurrent share within the complete-case analytic sample
m4_complete <- complete.cases(df_period[, c("persisted","num_match_closed","open_match_count",
  "num_unknown","common_alters_std","close_factor","same_dorm","is_friend","freq_daily",
  "race_homophily","female_factor","alterfemale_factor","duration_c","duration_sq_c","period")])
cc_rows <- df_period[m4_complete, ]
cc_ids <- cc_rows %>% semi_join(
  df_period_spells %>% filter(is_first_spell) %>% select(egoid, alterid, wave),
  by = c("egoid", "alterid", "wave"))
n_cc_first <- nrow(cc_ids)
n_cc <- nrow(cc_rows)

writeLines(c(
  "metric,value",
  sprintf("dyads_with_history,%d", n_dyads_hist),
  sprintf("possible_sequences_8waves,%d", 2^8),
  sprintf("observed_sequences,%d", n_configs),
  sprintf("contiguous_dyads,%d", n_contig),
  sprintf("pct_contiguous,%.1f", 100 * n_contig / n_dyads_hist),
  sprintf("intermittent_dyads,%d", n_interm),
  sprintf("pct_intermittent,%.1f", 100 * n_interm / n_dyads_hist),
  sprintf("complete_case_dyad_periods,%d", n_cc),
  sprintf("complete_case_first_spell_rows,%d", n_cc_first),
  sprintf("pct_first_spell,%.1f", 100 * n_cc_first / n_cc),
  sprintf("complete_case_recurrent_rows,%d", n_cc - n_cc_first)
), here("logs", "tie_sequences.csv"))
message(sprintf("Sequences: %d observed of %d possible; contiguous %d/%d (%.1f%%); intermittent %d (%.1f%%); first-spell share of complete-case sample %.1f%% (%d of %d)",
                n_configs, 2^8, n_contig, n_dyads_hist, 100*n_contig/n_dyads_hist,
                n_interm, 100*n_interm/n_dyads_hist,
                100*n_cc_first/n_cc, n_cc_first, n_cc))

# ==============================================================================
# SECTION 8: RETENTION / SURVIVORSHIP SENSITIVITY (R1 #7; Section 4.3 prose)
# ==============================================================================
message("[7/7] Retention / survivorship sensitivity models...")

# "Waves completed" = ego submitted a nomination roster in that wave (the
# network survey), matching the node-persistence diagnostic defined above.
ego_resp <- nets_raw %>%
  mutate(egoid = sub("\\.0+$", "", as.character(sender))) %>%
  filter(!is.na(sender)) %>%
  distinct(egoid, wave) %>%
  semi_join(df_period %>% distinct(egoid), by = "egoid") %>%
  group_by(egoid) %>%
  summarise(last_wave = max(wave), n_waves = n(), .groups = "drop")

# (a) Right-censor transitions beyond the ego's last survey response
df_cens <- df_period %>%
  left_join(ego_resp, by = "egoid") %>%
  filter(wave + 1 <= last_wave) %>%
  select(-last_wave, -n_waves)
fit_ret_cens <- glmer(formula(mod_opac_base), data = df_cens,
                      family = binomial, control = glmer_ctrl, nAGQ = 0)

# (b) Egos with >= 4 response waves; (c) egos with >= 6 response waves
df_ret4 <- df_period %>% left_join(ego_resp, by = "egoid") %>% filter(n_waves >= 4) %>% select(-last_wave, -n_waves)
fit_ret4 <- glmer(formula(mod_opac_base), data = df_ret4,
                  family = binomial, control = glmer_ctrl, nAGQ = 0)
df_ret6 <- df_period %>% left_join(ego_resp, by = "egoid") %>% filter(n_waves >= 6) %>% select(-last_wave, -n_waves)
fit_ret6 <- glmer(formula(mod_opac_base), data = df_ret6,
                  family = binomial, control = glmer_ctrl, nAGQ = 0)

dump_coefs("retention_right_censored", fit_ret_cens)
dump_coefs("retention_4plus_waves", fit_ret4)
dump_coefs("retention_6plus_waves", fit_ret6)
message(sprintf("Retention Ns: censored %d; 4+ waves %d (%d egos); 6+ waves %d (%d egos)",
                nobs(fit_ret_cens), nobs(fit_ret4), length(unique(model.frame(fit_ret4)$egoid)),
                nobs(fit_ret6), length(unique(model.frame(fit_ret6)$egoid))))

# Dump all fitted model coefficients for the number audit
dump_coefs("wave_measured_embed", mod_embed_wave_measured)
dump_coefs("cross_classified", fit_crossed)
dump_coefs("dyad_clustered", fit_dyad)
dump_coefs("no_alter_ego", fit_no_alter_ego)
dump_coefs("dislikes_m2_positive_exact", mod_decomp1)
dump_coefs("dislikes_m3_strong", mod_decomp2)
dump_coefs("dislikes_m4_mismatch", mod_decomp3)
dump_coefs_all()
