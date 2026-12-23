## Major Milestone Process Mining per trust powerpoint  ##

# Clear console ----
cat("\f")
start_time <- proc.time()

# Libraries ----
library(tidyverse)
library(readxl)
library(flextable)
library(knitr)
library(rmarkdown)
library(lubridate)
library(bupaR)
library(edeaR)
library(eventdataR)
library(processcheckR)
library(processmapR)

options(dplyr.summarise.inform = FALSE)

# Title slide text  ----
tumour <- "Gynae - Uterus"

# Make sure the Output folder exists ----
dir.create("outputs", showWarnings = FALSE)

# Reference PowerPoint template ----
ref_doc <- normalizePath(
  file.path(getwd(), "assets", "WMCA_Process_Mining_template.pptx"),
  mustWork = TRUE
)
cat("Using reference PowerPoint:", ref_doc, "\n")
# Run the pathway code  ----
cat("Running pathway code...\n")

# Functions later used for creating columns in major milestone table
get_stage <- function(x) sub("-[^-]*$", "", x)
get_site <- function(x) sub("^.*-", "", x)
major <- c("RTT Start", "FirstSeen", "Diagnosis", "Decision to Treat")

# MAJOR MILESTONES ONLY
data_major <- data_process6 |>
  filter(!grepl("^(IPT Request|IPT Received|Consultant Upgrade)", Stage))

# Check if patients remain same
n_distinct(data_process6$CwtPatientRecordId) == n_distinct(data_major$CwtPatientRecordId)

# make list of unique dtt site
dtt_sites <- data_major |>
  as.data.frame() |>
  pull(OrganisationSiteIdentifierOfProviderCancerDecisionToTreat) |>
  unique() |>
  na.omit()

# make steps table from data major using process matrix
matrix_wmca <- data_major |>
  process_matrix(performance(median, "days")) |>
  as.data.frame()

# add DTT site column to table and fill all rows with WMCA
matrix_wmca$DTT_Site <- "ALL WMCA"

# make a list called results and it has table per group WMCA first, then each DTT site with steps using process matrix
results <- list(matrix_wmca)

for (s in dtt_sites) {
  site_data <- filter(data_major, OrganisationSiteIdentifierOfProviderCancerDecisionToTreat == s)
  
  site_matrix <- site_data |>
    process_matrix(performance(median, "days")) |>
    as.data.frame()
  
  site_matrix$DTT_Site <- s
  results[[length(results) + 1]] <- site_matrix
}

# bind all tables
pathway_matrix <- bind_rows(results) |>
  # remove the Start and End rows created during process matrix
  filter(antecedent != "Start", consequent != "End") |>
  # create columns
  mutate(
    From = as.character(antecedent),
    To = as.character(consequent),
    From_site = get_site(From),
    To_site = get_site(To),
    From_stage = get_stage(From),
    To_stage = get_stage(To),
    Threshold_days = case_when(
      From_stage == "RTT Start" & To_stage == "FirstSeen" ~ 9,
      From_stage == "FirstSeen" & To_stage == "Diagnosis" ~ 19,
      From_stage == "Diagnosis" & To_stage == "Decision to Treat" ~ 3,
      From_stage == "Decision to Treat" & !To_stage %in% major ~ 31
    ),
    Delayed = flow_time > Threshold_days
  ) |>
  arrange(DTT_Site != "ALL WMCA", DTT_Site, desc(n * flow_time))

# create WMCA table
table_wmca_all <- pathway_matrix |>
  filter(DTT_Site == "ALL WMCA") |>
  select(From, To, n, flow_time, Threshold_days, Delayed)

# create table of different dtt sites
table_dtt_all <- pathway_matrix |>
  filter(DTT_Site != "ALL WMCA") |>
  select(DTT_Site, From, To, n, flow_time, Threshold_days, Delayed)

# keep only delayed values
table_wmca_delayed <- table_wmca_all |>
  filter(Delayed %in% TRUE) |>
  select(From, To, n, flow_time)

table_dtt_delayed <- table_dtt_all |>
  filter(Delayed %in% TRUE) |>
  select(DTT_Site, From, To, n, flow_time)

cat("Finished pathway code.\n")



# Build one PowerPoint: one slide per DTT site ----
cat("Building report...\n")

rmarkdown::render("scripts/Gynae_Uterus_Process_Mining_Powerpoint_Deep_Dive.rmd",
                  output_file   = "Gynae_Uterus_Process_Mining_Deep_Dive.pptx",
                  output_dir = "outputs/",
                  quiet = TRUE
)

cat("Report created in /outputs\n")

# Timing ----
end_time <- proc.time()
elapsed <- end_time["elapsed"] - start_time["elapsed"]
minutes <- as.integer(elapsed %/% 60)
seconds <- as.integer(elapsed %% 60)
cat("Duration:", minutes, "m", seconds, "s\n")
