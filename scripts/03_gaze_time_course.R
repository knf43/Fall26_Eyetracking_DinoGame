# libraries
library(tidyverse)
library(here)

# configuration
bin_width <- 50
window_start <- -500
window_end <- 750
stress_colors <- c("Paroxytone" = "#0072B2", "Oxytone" = "#D55E00")

# data
trials <- read_csv(here("data", "tidy", "gaze_trials.csv"), show_col_types = FALSE) %>%
  filter(trial_type == "experimental") %>%
  select(participant, test, trial, stress, ms_word2_C1V1, ms_word3_suffix)

samples <- bind_rows(
  read_csv(here("data", "tidy", "gaze_samples_pre.csv.gz"), show_col_types = FALSE),
  read_csv(here("data", "tidy", "gaze_samples_post.csv.gz"), show_col_types = FALSE)
) %>%
  filter(aoi != "missing") %>%
  inner_join(trials, by = c("participant", "test", "trial"))

# time course in 50 ms bins from each moment
time_course <- samples %>%
  pivot_longer(c(ms_word2_C1V1, ms_word3_suffix), names_to = "moment", values_to = "moment_ms") %>%
  mutate(
    moment = recode(moment, ms_word2_C1V1 = "Subject noun onset", ms_word3_suffix = "Suffix onset"),
    bin = round((ms - moment_ms) / bin_width) * bin_width
  ) %>%
  filter(bin >= window_start, bin <= window_end) %>%
  group_by(moment, participant, test, stress, bin) %>%
  summarise(
    samples_on_screen = n(),
    percent_target = 100 * mean(aoi == "target"),
    percent_distractor = 100 * mean(aoi == "distractor"),
    .groups = "drop"
  ) %>%
  mutate(
    test = factor(test, levels = c("pre", "post"), labels = c("Pre-test", "Post-test")),
    stress = factor(str_to_title(stress), levels = c("Paroxytone", "Oxytone"))
  )

write_csv(time_course, here("data", "tidy", "gaze_time_course.csv"))

# group means
time_course_means <- time_course %>%
  group_by(moment, test, stress, bin) %>%
  summarise(
    participants = n(),
    mean_target = mean(percent_target),
    se_target = sd(percent_target) / sqrt(participants),
    .groups = "drop"
  )

# figures
plot_time_course <- function(selected_moment) {
  time_course_means %>%
    filter(moment == selected_moment) %>%
    ggplot(aes(x = bin, y = mean_target, color = stress, fill = stress)) +
    geom_hline(yintercept = 50, linetype = "dashed", color = "grey50") +
    geom_vline(xintercept = 0, color = "grey50") +
    geom_ribbon(aes(ymin = mean_target - se_target, ymax = mean_target + se_target),
                alpha = 0.2, color = NA) +
    geom_line(linewidth = 0.8) +
    facet_wrap(~test) +
    scale_color_manual(values = stress_colors) +
    scale_fill_manual(values = stress_colors) +
    scale_x_continuous(breaks = seq(window_start, window_end, 250)) +
    labs(
      x = paste("Time from", str_to_lower(selected_moment), "(ms)"),
      y = "Target fixations (%)",
      color = NULL, fill = NULL
    ) +
    theme_minimal(base_size = 12) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
}

figure_suffix <- plot_time_course("Suffix onset")
figure_suffix
ggsave(here("figures", "time_course_suffix_onset.png"), figure_suffix,
       width = 7, height = 4, dpi = 300, bg = "white")

figure_noun <- plot_time_course("Subject noun onset")
figure_noun
ggsave(here("figures", "time_course_subject_noun_onset.png"), figure_noun,
       width = 7, height = 4, dpi = 300, bg = "white")
