# libraries
library(tidyverse)
library(here)

# configuration
chance <- 50
trials_per_session <- 16
above_chance_cutoff <- qbinom(0.95, trials_per_session, 0.5) + 1

# data
button_press <- read_csv(
  here("data", "tidy", "button_press_trials.csv"),
  col_types = cols(participant = col_character())
) %>%
  mutate(
    test = factor(test, levels = c("pre", "post"), labels = c("Pre-test", "Post-test")),
    stress = factor(stress, levels = c("paroxytone", "oxytone"), labels = c("Paroxytone", "Oxytone"))
  )

# accuracy per participant
accuracy_participant <- button_press %>%
  group_by(participant, test) %>%
  summarize(
    trials = n(),
    correct = sum(accuracy),
    percent_correct = 100 * mean(accuracy),
    .groups = "drop"
  )

accuracy_participant_stress <- button_press %>%
  group_by(participant, test, stress) %>%
  summarize(
    trials = n(),
    correct = sum(accuracy),
    percent_correct = 100 * mean(accuracy),
    .groups = "drop"
  )

participants_both_tests <- accuracy_participant %>%
  count(participant) %>%
  filter(n == 2) %>%
  pull(participant)

# descriptive statistics
describe_accuracy <- function(data) {
  data %>%
    summarize(
      participants = n(),
      mean = mean(percent_correct),
      sd = sd(percent_correct),
      median = median(percent_correct),
      minimum = min(percent_correct),
      maximum = max(percent_correct),
      .groups = "drop"
    )
}

descriptives_test <- accuracy_participant %>%
  group_by(test) %>%
  describe_accuracy()

descriptives_test_stress <- accuracy_participant_stress %>%
  group_by(test, stress) %>%
  describe_accuracy()

descriptives_both_tests <- accuracy_participant %>%
  filter(participant %in% participants_both_tests) %>%
  group_by(test) %>%
  describe_accuracy()

above_chance <- accuracy_participant %>%
  group_by(test) %>%
  summarize(
    participants = n(),
    above_chance = sum(correct >= above_chance_cutoff),
    all_correct = sum(correct == trials),
    .groups = "drop"
  )

accuracy_wide <- accuracy_participant %>%
  select(participant, test, correct) %>%
  pivot_wider(names_from = test, values_from = correct)

print(descriptives_test)
print(descriptives_test_stress)
print(descriptives_both_tests)
print(above_chance)

# figure
theme_set(
  theme_minimal(base_size = 12) +
    theme(plot.caption = element_text(hjust = 0), plot.caption.position = "plot")
)

test_labels <- descriptives_test %>%
  mutate(label = paste0(test, "\n(n = ", participants, ")")) %>%
  select(test, label) %>%
  deframe()

figure_accuracy <- accuracy_participant_stress %>%
  ggplot(aes(x = test, y = percent_correct, color = stress, group = stress)) +
  stat_summary(fun = mean, geom = "line", position = position_dodge(width = 0.2)) +
  stat_summary(fun.data = mean_se, geom = "pointrange", position = position_dodge(width = 0.2), size = 0.7) +
  scale_x_discrete(labels = test_labels) +
  scale_color_manual(values = c(Paroxytone = "#0072B2", Oxytone = "#D55E00"), name = "Verb stress") +
  coord_cartesian(ylim = c(chance, 100)) +
  labs(
    x = NULL,
    y = "Accuracy (% correct)",
    caption = "Points: mean of the participants. Bars: ± 1 standard error."
  )

print(figure_accuracy)

ggsave(here("figures", "accuracy_by_test_and_stress.png"), figure_accuracy, width = 5.5, height = 4, dpi = 300, bg = "white")
