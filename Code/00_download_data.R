#!/usr/bin/env Rscript
# ==============================================================================
# Script: Code/00_download_data.R
# Purpose: Download the cleaned, de-identified NetSense datasets from the public
#          NetSense Codebook site into data/raw/ so the replication pipeline can
#          be run end to end. No data are stored in this repository.
#
# Source: https://olizardo.github.io/NetSense-Codebook/  (Data Download page)
# ==============================================================================

base_url <- "https://olizardo.github.io/NetSense-Codebook"

# Large files (the network-survey CSV is ~33 MB) exceed the default 60 s limit.
options(timeout = 600)

# Files consumed by the prep and deliverables scripts, as relative paths on the
# NetSense site. Both .csv and .rds are fetched where the pipeline uses each.
files <- c(
  "Surveys/demographics_longitudinal_clean.csv",
  "Surveys/demographics_longitudinal_clean.rds",
  "Data/network_surveys_longitudinal_clean.csv",
  "Data/network_surveys_longitudinal_clean.rds",
  "Data/alter_alter_ties_longitudinal.rds",
  "Data/ego_network_metrics_longitudinal.rds"
)

dest_root <- here::here("data", "raw")
dir.create(dest_root, showWarnings = FALSE, recursive = TRUE)

for (f in files) {
  dest <- file.path(dest_root, f)
  dir.create(dirname(dest), showWarnings = FALSE, recursive = TRUE)
  url <- paste0(base_url, "/", f)
  message(sprintf("Downloading %s ...", f))
  ok <- tryCatch(
    utils::download.file(url, dest, mode = "wb", quiet = TRUE) == 0,
    error = function(e) FALSE
  )
  if (!ok) {
    stop(sprintf("Failed to download %s\n  from: %s", f, url))
  }
}

message(sprintf("Done. Raw NetSense data written to %s", dest_root))