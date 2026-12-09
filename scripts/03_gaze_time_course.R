# libraries
library(tidyverse)
library(here)

# configuration
bin_width <- 50
interest_period_start <- -500
stress_colors <- c("Paroxytone" = "#0072B2", "Oxytone" = "#D55E00")
time_course_reports <- c(
  "Suffix onset" = "time_course_suffix_onset.txt",
  "Subject noun onset" = "time_course_subject_noun_onset.txt"
)

# data viewer time course reports
read_time_course_report <- function(file) {
  read_tsv(here("data", "dataviewer", file), na = ".", guess_max = 5000, show_col_types = FALSE) %>%
    filter(practiceornot == "experimental") %>%
    transmute(
      session = RECORDING_SESSION_LABEL,
      participant = if_else(session > 999, session %/% 10, session),
      test = if_else(session > 999, "post", "pre"),
      trial = TRIAL_INDEX,
      item = str_extract(id, "^[^_]+"),
      stress = if_else(cond == 1, "paroxytone", "oxytone"),
      time = interest_period_start + BIN_INDEX * bin_width,
      target = AVERAGE_IA_1_SAMPLE_COUNT,
      distractor = AVERAGE_IA_2_SAMPLE_COUNT,
      elsewhere_on_screen = AVERAGE_IA_0_SAMPLE_COUNT,
      off_screen = AVERAGE_OFF_SCREEN_SAMPLE_COUNT,
      blink = AVERAGE_BLINK_SAMPLE_COUNT
    )
}

gaze_bins <- map_dfr(time_course_reports, read_time_course_report, .id = "moment")

write_csv(gaze_bins, here("data", "tidy", "gaze_bins.csv.gz"))

# where the gaze was, as a percentage of all samples
gaze_location <- gaze_bins %>%
  group_by(moment) %>%
  summarise(across(c(target, distractor, elsewhere_on_screen, off_screen, blink), sum), .groups = "drop") %>%
  pivot_longer(-moment, names_to = "location", values_to = "samples") %>%
  group_by(moment) %>%
  mutate(percent = 100 * samples / sum(samples)) %>%
  ungroup()

# percentage of on-screen samples on the target for each participant
time_course <- gaze_bins %>%
  group_by(moment, participant, test, stress, time) %>%
  summarise(
    samples_on_screen = sum(target + distractor + elsewhere_on_screen),
    percent_target = 100 * sum(target) / samples_on_screen,
    percent_distractor = 100 * sum(distractor) / samples_on_screen,
    .groups = "drop"
  ) %>%
  filter(samples_on_screen > 0) %>%
  mutate(
    test = factor(test, levels = c("pre", "post"), labels = c("Pre-test", "Post-test")),
    stress = factor(str_to_title(stress), levels = c("Paroxytone", "Oxytone"))
  )

write_csv(time_course, here("data", "tidy", "gaze_time_course.csv"))

# group means
time_course_means <- time_course %>%
  group_by(moment, test, stress, time) %>%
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
    ggplot(aes(x = time, y = mean_target, color = stress, fill = stress)) +
    geom_hline(yintercept = 50, linetype = "dashed", color = "grey50") +
    geom_vline(xintercept = 0, color = "grey50") +
    geom_ribbon(aes(ymin = mean_target - se_target, ymax = mean_target + se_target),
                alpha = 0.2, color = NA) +
    geom_line(linewidth = 0.8) +
    facet_wrap(~test) +
    scale_color_manual(values = stress_colors) +
    scale_fill_manual(values = stress_colors) +
    scale_x_continuous(breaks = seq(-500, 500, 250)) +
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
