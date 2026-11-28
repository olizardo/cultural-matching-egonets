# Cultural Matching and the Persistence of Social Ties

This repository contains the replication materials—code and a download/build pipeline—for the paper **"Cultural Matching and the Persistence of Social Ties"** by Omar Lizardo. The manuscript, response memos, and peer-review materials are maintained separately (on Overleaf and locally) and are not part of this repository.

The cleaned, de-identified NetSense data are **not** stored here. They are downloaded on demand from the public NetSense Codebook site (https://olizardo.github.io/NetSense-Codebook/) by `Code/00_download_data.R`, so the repository stays data-free while the full analysis remains reproducible.

The project examines how cultural matching (shared tastes in music, movies, books, sports, games, outdoor activities) predicts the persistence of social ties over time using longitudinal egocentric network data from the NetSense study. It introduces a discrete-time survival analysis framework to evaluate the main effects of cultural matching and cultural network opacity, alongside interactions with subjective tie closeness.

---

## Repository Structure

```text
├── Code/
│   ├── 00_download_data.R          # Downloads raw NetSense data from the public site into data/raw/
│   ├── prep_race.R                 # Ego and alter race harmonizer
│   ├── prep_all_waves.R            # Data preparation and structural embeddedness pipeline
│   └── generate_deliverables.R     # Standalone R script producing all tables and plots (primary entry point)
├── data/                           # Created locally (data/raw download + data/processed build); not tracked
├── Plots/                          # Figures written by generate_deliverables.R
├── Tabs/                           # Regression and descriptive tables written by generate_deliverables.R
├── renv.lock                       # renv lockfile pinning exact package versions
├── run_all.R                       # One-command wrapper running all four steps in order
└── README.md
```

---

## Prerequisites & Installation

To run the replication workflow, you will need **R** (>= 4.2.0). Restore the exact package versions used in this project with `renv`:

```R
renv::restore()
```

The primary dependencies include `tidyverse`, `lme4`, `survival`, `marginaleffects`, and `here`.

---

## How to Reproduce the Findings

1. **Clone the Repository**: Clone this repository to your local machine or download it as a ZIP file.
2. **Open the Project**: Open the working directory in your editor (e.g., Positron or RStudio) so paths resolve relative to the project root via the `here` package.
3. **Install Dependencies**: Run `renv::restore()`.
4. **Run the Pipeline**:
   ```bash
   Rscript run_all.R
   ```
   `run_all.R` runs the four steps below in order. To run them individually:
   ```bash
   Rscript Code/00_download_data.R  # pull NetSense data from the public site into data/raw/
   Rscript Code/prep_race.R         # build data/processed/ego_race.rds and alter_race.rds
   Rscript Code/prep_all_waves.R    # build data/processed/adjacent_waves.rds
   Rscript Code/generate_deliverables.R
   ```
   The final script fits mixed-effects discrete-time survival models and writes tables and figures directly to the `Tabs/` and `Plots/` directories.

---

## Reproducibility Note: Supplementary Diagnostics

`Code/generate_deliverables.R` prints three supplementary figures to the console during the run that are cited in the manuscript and response letter but are not written to any file in `Tabs/`:

* **Node persistence / ego panel retention** (right after the analytic panel is built): unique egos in the full NetSense network-survey population, mean/median waves completed, and the shares completing ≥ 4 and ≥ 6 of the 8 waves. Requires `network_surveys_longitudinal_clean.rds`.
* **Normalized closure ratio** (a second structural-embeddedness metric alongside the raw common-alters count reported in Table 1): mean, SD, and range.
* **Structural embeddedness OR restricted to waves with a measured alter-alter matrix** (excludes Wave 6, when the acquaintance grid was not administered).

These three figures are recomputed from source on every pipeline run; check the console/log output of `Rscript Code/generate_deliverables.R` against the manuscript if they need to be re-verified.

---

## License & Citation

If you use the materials or code in this repository, please cite the forthcoming paper appropriately.