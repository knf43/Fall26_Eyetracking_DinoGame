# libraries
library(tidyverse)
library(here)

# raw results files from experiment builder
results_files <- list.files(
  here("data", "raw"),
  pattern = "_RESULTS_FILE.txt$",
  full.names = TRUE
)

# experimental trials
button_press <- results_files %>%
  set_names(str_remove(basename(.), "_RESULTS_FILE.txt")) %>%
  map(read_tsv, col_types = cols(.default = col_character())) %>%
  list_rbind(names_to = "session") %>%
  filter(practiceornot == "experimental") %>%
  transmute(
    participant = str_sub(session, 1, 3),
    test = if_else(str_length(session) == 3, "pre", "post"),
    version = as.integer(version),
    trial = as.integer(Trial_Index_),
    item = id,
    verb,
    sentence,
    stress = if_else(cond == "1", "paroxytone", "oxytone"),
    key_pressed = KEY_PRESSED,
    correct_key = correctresponse,
    accuracy = as.integer(ACCURACY)
  ) %>%
  arrange(participant, desc(test), trial)

# tidy data
write_csv(button_press, here("data", "tidy", "button_press_trials.csv"))
