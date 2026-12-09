# libraries
library(tidyverse)
library(here)
library(lme4)

# functions
source(here("scripts", "model_fit.R"))

# configuration
outlier_sd <- 2.5

# data viewer trial report, with the interest period from sentence onset to the key press
responses <- read_tsv(here("data", "dataviewer", "trial_report_sentence_onset_to_response.txt"),
                      na = c(".", "UNDEFINED"), guess_max = 5000, show_col_types = FALSE) %>%
  filter(practiceornot == "experimental") %>%
  transmute(
    session = RECORDING_SESSION_LABEL,
    participant = as.character(if_else(session > 999, session %/% 10, session)),
    test = if_else(session > 999, "post", "pre"),
    trial = Trial_Index_,
    item = str_extract(id, "^[^_]+"),
    stress = if_else(cond == 1, "paroxytone", "oxytone"),
    accuracy = ACCURACY,
    reaction_time = IP_DURATION,
    sentence_end = end_sentence
  )

# mean time of the end of the sentence for each verb stress
sentence_end_stress <- responses %>%
  distinct(item, stress, sentence_end) %>%
  group_by(stress) %>%
  summarize(mean_sentence_end = mean(sentence_end), .groups = "drop") %>%
  deframe()

# correct responses within 2.5 standard deviations of the mean log reaction time of the session
reaction_time_correct <- responses %>%
  filter(accuracy == 1) %>%
  mutate(log_reaction_time = log(reaction_time)) %>%
  group_by(participant, test) %>%
  mutate(outlier = abs(log_reaction_time - mean(log_reaction_time)) > outlier_sd * sd(log_reaction_time)) %>%
  ungroup() %>%
  mutate(outlier = replace_na(outlier, FALSE))

reaction_time_data <- reaction_time_correct %>%
  filter(!outlier) %>%
  mutate(
    stress_sum = if_else(stress == "oxytone", 1, -1),
    test_sum = if_else(test == "post", 1, -1),
    test = factor(test, levels = c("pre", "post"), labels = c("Pre-test", "Post-test")),
    stress = factor(stress, levels = c("paroxytone", "oxytone"), labels = c("Paroxytone", "Oxytone"))
  )

write_csv(reaction_time_data, here("data", "tidy", "reaction_time_trials.csv"))

reaction_time_counts <- tibble(
  responses = nrow(responses),
  correct = nrow(reaction_time_correct),
  outliers = sum(reaction_time_correct$outlier),
  analyzed = nrow(reaction_time_data)
)

# descriptive statistics
reaction_time_participant <- reaction_time_data %>%
  group_by(participant, test, stress) %>%
  summarize(trials = n(), mean_reaction_time = mean(reaction_time), .groups = "drop")

reaction_time_descriptives <- reaction_time_participant %>%
  group_by(test, stress) %>%
  summarize(
    participants = n(),
    mean = mean(mean_reaction_time),
    sd = sd(mean_reaction_time),
    median = median(mean_reaction_time),
    .groups = "drop"
  )

print(reaction_time_counts)
print(reaction_time_descriptives)

# model
reaction_time_model <- lmer(
  log_reaction_time ~ stress_sum * test_sum + (1 | participant) + (1 | item),
  data = reaction_time_data, REML = FALSE
)

reaction_time_fit <- model_fit(reaction_time_model)

reaction_time_effects <- coef(summary(reaction_time_model)) %>%
  as_tibble(rownames = "term") %>%
  transmute(term, estimate = Estimate, se = `Std. Error`, t = `t value`,
            p = 2 * (1 - pnorm(abs(t))))

print(reaction_time_effects)

# figure
figure_reaction_time <- reaction_time_participant %>%
  ggplot(aes(x = test, y = mean_reaction_time, color = stress, group = stress)) +
  stat_summary(fun = mean, geom = "line", position = position_dodge(width = 0.2)) +
  stat_summary(fun.data = mean_se, geom = "pointrange", position = position_dodge(width = 0.2), size = 0.7) +
  scale_color_manual(values = c(Paroxytone = "#0072B2", Oxytone = "#D55E00"), name = "Verb stress") +
  labs(
    x = NULL,
    y = "Reaction time from sentence onset (ms)",
    caption = "Points: mean of the participants. Bars: ± 1 standard error."
  ) +
  theme_minimal(base_size = 12) +
  theme(plot.caption = element_text(hjust = 0), plot.caption.position = "plot")

print(figure_reaction_time)

ggsave(here("figures", "reaction_time_by_test_and_stress.png"), figure_reaction_time,
       width = 5.5, height = 4, dpi = 300, bg = "white")
