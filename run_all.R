#!/usr/bin/env Rscript
# ==============================================================================
# Script: run_all.R
# Purpose: Run the full replication pipeline in order, from a fresh clone:
#            1. download the public NetSense data into data/raw/
#            2. harmonize ego/alter race
#            3. build the adjacent-waves analytic panel with embeddedness
#            4. generate all tables (Tabs/) and figures (Plots/)
#
# Run from the project root:  Rscript run_all.R
# ==============================================================================

here::here()  # fail fast if `here` is unavailable

steps <- c(
  "Code/00_download_data.R",
  "Code/prep_race.R",
  "Code/prep_all_waves.R",
  "Code/generate_deliverables.R"
)

for (step in steps) {
  message(sprintf("\n=== [%d/%d] %s ===", match(step, steps), length(steps), step))
  source(step, local = new.env())
}

message("\nAll steps completed. Tables are in Tabs/ and figures in Plots/.")