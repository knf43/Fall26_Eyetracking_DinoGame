# libraries
library(tidyverse)
library(here)
library(lme4)

# functions
source(here("scripts", "model_fit.R"))

# configuration
interest_area_reports <- c(
  "Suffix onset" = "interest_area_suffix_onset_200to210.txt",
  "Subject noun onset" = "interest_area_subject_noun_onset_200to210.txt"
)

# data viewer interest area reports
read_interest_area_report <- function(file) {
  read_tsv(here("data", "dataviewer", file), na = ".", guess_max = 5000, show_col_types = FALSE) %>%
    filter(practiceornot == "experimental") %>%
    transmute(
      session = RECORDING_SESSION_LABEL,
      trial = TRIAL_INDEX,
      area = recode(IA_LABEL, TARGET_IA = "target_ms", DISTRACTOR_IA = "distractor_ms"),
      dwell_time = IA_DWELL_TIME
    ) %>%
    pivot_wider(names_from = area, values_from = dwell_time)
}

trials <- read_csv(here("data", "tidy", "gaze_bins.csv.gz"), show_col_types = FALSE) %>%
  distinct(moment, session, participant, test, trial, item, stress)

# picture fixated from 200 to 210 ms after each moment
interest_area_data <- map_dfr(interest_area_reports, read_interest_area_report, .id = "moment") %>%
  right_join(trials, by = c("moment", "session", "trial")) %>%
  mutate(
    across(c(target_ms, distractor_ms), ~ replace_na(.x, 0)),
    fixation = case_when(
      target_ms > distractor_ms ~ "Target",
      distractor_ms > target_ms ~ "Distractor",
      TRUE ~ "Neither picture"
    ),
    stress_sum = if_else(stress == "oxytone", 1, -1),
    test_sum = if_else(test == "post", 1, -1),
    test = factor(test, levels = c("pre", "post"), labels = c("Pre-test", "Post-test")),
    stress = factor(str_to_title(stress), levels = c("Paroxytone", "Oxytone")),
    participant = factor(participant)
  )

write_csv(interest_area_data, here("data", "tidy", "gaze_interest_area.csv"))

# descriptive statistics
interest_area_descriptives <- interest_area_data %>%
  group_by(moment, test, stress) %>%
  summarise(
    trials = n(),
    target = sum(fixation == "Target"),
    distractor = sum(fixation == "Distractor"),
    neither = sum(fixation == "Neither picture"),
    proportion_target = target / (target + distractor),
    .groups = "drop"
  )

# models of target fixations on the trials with a fixation on one of the two pictures
fit_interest_area_model <- function(selected_moment) {
  model_data <- interest_area_data %>%
    filter(moment == selected_moment, fixation != "Neither picture") %>%
    mutate(target_fixation = as.integer(fixation == "Target"))
  model <- glmer(target_fixation ~ stress_sum * test_sum + (1 | participant) + (1 | item),
                 data = model_data, family = binomial,
                 control = glmerControl(optimizer = "bobyqa"))
  list(
    observations = nrow(model_data),
    participants = n_distinct(model_data$participant),
    fit = model_fit(model),
    singular = isSingular(model),
    fixed_effects = coef(summary(model)) %>%
      as_tibble(rownames = "term") %>%
      transmute(term, estimate = Estimate, se = `Std. Error`, z = `z value`, p = `Pr(>|z|)`)
  )
}

interest_area_results <- names(interest_area_reports) %>% set_names() %>% map(fit_interest_area_model)
