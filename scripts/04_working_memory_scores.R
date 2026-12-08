# libraries
library(tidyverse)
library(here)

# configuration
flanker_minimum_accuracy <- 60

# working memory files
working_memory_folder <- here("data", "raw", "working_memory")
lab_files <- list.files(working_memory_folder, pattern = "^\\d{3}_scores_.*\\.csv$", full.names = TRUE)
online_files <- list.files(working_memory_folder, pattern = "^\\d{3}_nback_flanker_online_.*\\.csv$", full.names = TRUE)

# the online file has the same scores table as the lab file under the line ## scores
read_online_scores <- function(file) {
  lines <- read_lines(file) %>% str_remove("^﻿")
  sections <- str_which(lines, "^##")
  first <- sections[lines[sections] == "## scores"] + 1
  last <- min(sections[sections > first]) - 1
  read_csv(I(lines[first:last]), col_types = cols(.default = col_character()))
}

block_scores <- bind_rows(
  lab_files %>%
    set_names(basename(.)) %>%
    map(read_csv, col_types = cols(.default = col_character())) %>%
    list_rbind(names_to = "file") %>%
    mutate(source = "lab"),
  online_files %>%
    set_names(basename(.)) %>%
    map(read_online_scores) %>%
    list_rbind(names_to = "file") %>%
    mutate(source = "online")
) %>%
  mutate(
    file_date = str_extract(file, "\\d{4}-\\d{2}-\\d{2}_\\d{4}"),
    across(c(n_trials, hits, misses, false_alarms, accuracy_pct,
             rt_compatible_ms, rt_incompatible_ms, flanker_effect_ms), as.numeric)
  ) %>%
  group_by(participant) %>%
  filter(file_date == max(file_date)) %>%
  ungroup()

# n-back score from the two blocks after the training block
nback_scores <- block_scores %>%
  filter(task == "nback", block != "training") %>%
  group_by(participant, source, file_date) %>%
  summarise(
    nback_targets = sum(hits + misses),
    nback_hits = sum(hits),
    nback_false_alarms = sum(false_alarms),
    nback_nontargets = sum(n_trials) - nback_targets,
    .groups = "drop"
  ) %>%
  mutate(
    nback_hit_rate = nback_hits / nback_targets,
    nback_false_alarm_rate = nback_false_alarms / nback_nontargets,
    nback_score = nback_hit_rate - nback_false_alarm_rate,
    nback_valid = nback_hits > 0
  )

# flanker scores
flanker_scores <- block_scores %>%
  filter(task == "flanker") %>%
  transmute(participant, flanker_accuracy = accuracy_pct, flanker_effect_ms,
            flanker_valid = flanker_accuracy >= flanker_minimum_accuracy)

# one row per participant
working_memory <- nback_scores %>%
  full_join(flanker_scores, by = "participant") %>%
  arrange(participant)

write_csv(working_memory, here("data", "tidy", "working_memory_scores.csv"))
