# ------------------------------------------------------------------------------
# Cultural network uncertainty (alter "Not sure" count) as a predictor of tie
# decay in the Model 3 (opacity-only) specification of Table 4.
#
# SESSION-ONLY / supplementary check requested 2026-11-29. Not part of the
# Table 4 pipeline. Reported as a footnote in manuscript-R2.tex and in the
# response memo. Reproduces:
#   uncertainty OR = 1.082, SE = 0.0747, z = 1.05, p = 0.292 (N = 5,321; 182 egos)
#   opacity (Model 3 check) OR = 0.921, p = 0.031  [published 0.922, p = .033]
#
# Run: Rscript --no-save --no-restore Code/uncertainty_check.R
# ------------------------------------------------------------------------------

suppressPackageStartupMessages({
  library(dplyr)
  library(lme4)
})

proj <- here::here()
raw        <- readRDS(file.path(proj, "data", "processed", "adjacent_waves.rds")) %>%
  mutate(egoid = as.character(egoid), alterid = as.character(alterid))
ego_race   <- readRDS(file.path(proj, "data", "processed", "ego_race.rds")) %>%
  mutate(sender = as.character(sender))
alter_race <- readRDS(file.path(proj, "data", "processed", "alter_race.rds")) %>%
  mutate(receiver = as.character(receiver))

# Same analytic-sample prep as Code/generate_deliverables.R (lines 30-54),
# plus the uncertainty count (alter "Not sure" == 4 across the six closed-form
# domains). "Don't know" == 5 is opacity (num_unknown, already in the data).
df_period <- raw %>%
  filter(kin == 0, campustie == 1, !is.na(alterid)) %>%
  left_join(ego_race,   by = c("egoid"   = "sender")) %>%
  left_join(alter_race, by = c("alterid" = "receiver")) %>%
  mutate(
    period              = factor(period),
    persisted           = as.numeric(tie_persist > 0),
    female_factor       = factor(female, levels = c(0, 1), labels = c("Men", "Women")),
    alterfemale_factor  = factor(alterfemale, levels = c(0, 1), labels = c("Men", "Women")),
    close_factor        = factor(ifelse(close == 4, 3, close),
                                 levels = c(3, 2, 1),
                                 labels = c("Not Close", "Somewhat Close", "Close")),
    same_dorm           = as.numeric(reltype == 3 | reltype == 4),
    is_friend           = as.numeric(reltype == 6),
    race_homophily      = case_when(
      is.na(ego_race) | is.na(alter_race) ~ "Unknown",
      ego_race == alter_race             ~ "Homophilous",
      TRUE                               ~ "Heterophilous"),
    race_homophily      = factor(race_homophily,
                                 levels = c("Heterophilous", "Homophilous", "Unknown")),
    freq_daily          = if_else(is.na(freq_factor), NA_real_,
                                  if_else(freq_factor == "Daily", 1, 0)),
    duration_c          = scale(duration_)[, 1],
    duration_sq_c       = scale(duration_^2)[, 1],
    common_alters_std   = if_else(
      wave == 6 | is.na(common_alters), 0,
      (common_alters - mean(common_alters[wave != 6], na.rm = TRUE)) /
        sd(common_alters[wave != 6], na.rm = TRUE)),
    uncert              = rowSums(
      across(c(altermusic_, altermovies_, alterbooks_,
               altersports_, altergames_, alteroutdoor_)) == 4,
      na.rm = TRUE)
  ) %>%
  filter(!is.na(same_dorm), !is.na(freq_daily))

ctrl_vars <- paste(
  "same_dorm + is_friend + race_homophily + freq_daily + female_factor +",
  "alterfemale_factor + close_factor + duration_c + duration_sq_c +",
  "common_alters_std + period")

fit <- function(pred) {
  glmer(as.formula(paste("persisted ~", pred, "+", ctrl_vars, "+ (1 | egoid)")),
        data = df_period, family = binomial,
        control = glmerControl(optimizer = "bobyqa"))
}

m3_opac <- fit("num_unknown")  # Model 3 replication check
m3_unc  <- fit("uncert")       # uncertainty check

# Direct test of the uncertainty-vs-opacity difference (Gelman's rule): enter
# both predictors in one model and contrast the two log-odds coefficients.
m_both <- glmer(
  as.formula(paste("persisted ~ num_unknown + uncert +", ctrl_vars, "+ (1 | egoid)")),
  data = df_period, family = binomial, control = glmerControl(optimizer = "bobyqa"))
b  <- fixef(m_both)
V  <- vcov(m_both)
L  <- c(num_unknown = -1, uncert = 1)
dif <- sum(L * b[c("num_unknown", "uncert")])
se_dif <- sqrt(as.numeric(t(L) %*% V[c("num_unknown", "uncert"), c("num_unknown", "uncert")] %*% L))
z_dif <- dif / se_dif
p_dif <- 2 * pnorm(-abs(z_dif))

report <- function(m, v) {
  s <- summary(m)$coefficients
  data.frame(
    predictor = v,
    OR = exp(s[v, "Estimate"]),
    SE_logit = s[v, "Std. Error"],
    z = s[v, "z value"],
    p = s[v, "Pr(>|z|)"],
    N = nobs(m),
    egos = length(unique(df_period$egoid))
  )
}

res <- rbind(report(m3_opac, "num_unknown"), report(m3_unc, "uncert"))
print(res, row.names = FALSE)

contrast <- data.frame(
  contrast = "uncert - num_unknown (logit)",
  diff = dif, SE = se_dif, z = z_dif, p = p_dif,
  OR_ratio = exp(dif),
  ci_lo = exp(dif - 1.96 * se_dif), ci_hi = exp(dif + 1.96 * se_dif))
cat("\nDirect contrast (Gelman's rule):\n")
print(contrast, row.names = FALSE)

dir.create(file.path(proj, "logs"), showWarnings = FALSE)
write.csv(res, file.path(proj, "logs", "cultural_uncertainty_check.csv"), row.names = FALSE)
write.csv(contrast, file.path(proj, "logs", "cultural_uncertainty_contrast.csv"), row.names = FALSE)