# libraries
library(tidyverse)
library(here)
library(lme4)

# configuration
bin_width <- 50
window_start <- -200
window_end <- 600
estimate_time <- 200
moments <- c("Suffix onset", "Subject noun onset")
stress_colors <- c("Paroxytone" = "#0072B2", "Oxytone" = "#D55E00")
proportion_breaks <- c(0.12, 0.27, 0.50, 0.73, 0.88)

# data
trials <- read_csv(here("data", "tidy", "gaze_trials.csv"), show_col_types = FALSE) %>%
  filter(trial_type == "experimental") %>%
  transmute(participant, test, trial, stress, item = str_sub(item, 1, 3),
            ms_word2_C1V1, ms_word3_suffix)

samples <- bind_rows(
  read_csv(here("data", "tidy", "gaze_samples_pre.csv.gz"), show_col_types = FALSE),
  read_csv(here("data", "tidy", "gaze_samples_post.csv.gz"), show_col_types = FALSE)
) %>%
  filter(aoi %in% c("target", "distractor")) %>%
  inner_join(trials, by = c("participant", "test", "trial"))

scores <- read_csv(here("data", "tidy", "working_memory_scores.csv"), show_col_types = FALSE) %>%
  filter(participant %in% trials$participant)

working_memory <- scores %>%
  filter(nback_valid) %>%
  transmute(participant, working_memory = as.numeric(scale(nback_score)))

inhibition <- scores %>%
  filter(flanker_valid) %>%
  transmute(participant, inhibition = as.numeric(scale(flanker_effect_ms)))

# linear, quadratic and cubic orthogonal polynomials of time
time_terms <- tibble(time = seq(window_start, window_end, bin_width))
time_terms <- bind_cols(
  time_terms,
  as_tibble(unclass(poly(time_terms$time, 3))[, 1:3], .name_repair = ~ c("ot1", "ot2", "ot3"))
)

# empirical logit of target fixations in each 50 ms bin of each trial
elog_data <- samples %>%
  pivot_longer(c(ms_word2_C1V1, ms_word3_suffix), names_to = "moment", values_to = "moment_ms") %>%
  mutate(
    moment = recode(moment, ms_word2_C1V1 = "Subject noun onset", ms_word3_suffix = "Suffix onset"),
    time = round((ms - moment_ms) / bin_width) * bin_width
  ) %>%
  filter(time >= window_start, time <= window_end) %>%
  group_by(moment, participant, test, stress, item, trial, time) %>%
  summarise(target = sum(aoi == "target"), distractor = sum(aoi == "distractor"), .groups = "drop") %>%
  mutate(
    elog = log((target + 0.5) / (distractor + 0.5)),
    stress_sum = if_else(stress == "oxytone", 1, -1),
    test_sum = if_else(test == "post", 1, -1),
    test = factor(test, levels = c("pre", "post"), labels = c("Pre-test", "Post-test")),
    stress = factor(str_to_title(stress), levels = c("Paroxytone", "Oxytone"))
  ) %>%
  left_join(time_terms, by = "time") %>%
  left_join(working_memory, by = "participant") %>%
  left_join(inhibition, by = "participant") %>%
  mutate(participant = factor(participant))

write_csv(elog_data, here("data", "tidy", "gaze_growth_curve_data.csv.gz"))

# model formulas
random_effects <- "+ (1 + stress_sum + ot1 | participant) + (1 | item)"
formula_time <- "elog ~ ot1 + ot2 + ot3"
formula_stress <- "elog ~ (ot1 + ot2 + ot3) * stress_sum"
formula_test <- paste(formula_stress, "+ (ot1 + ot2 + ot3) * test_sum")
formula_stress_test <- "elog ~ (ot1 + ot2 + ot3) * stress_sum * test_sum"

# formulas that add an individual score, its interaction with test and its interaction with stress
score_formulas <- function(score) {
  main <- paste0(formula_stress_test, " + (ot1 + ot2 + ot3) * ", score)
  with_test <- paste0(main, " + (ot1 + ot2 + ot3) * ", score, ":test_sum")
  with_stress <- paste0(with_test, " + (ot1 + ot2 + ot3) * ", score, ":stress_sum")
  list(main = main, with_test = with_test, with_stress = with_stress)
}

fit_model <- function(fixed_effects, data) {
  lmer(as.formula(paste(fixed_effects, random_effects)), data = data, REML = FALSE,
       control = lmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 2e5)))
}

compare_models <- function(models) {
  comparison <- do.call(anova, unname(models))
  tibble(
    added = names(models),
    parameters = comparison$npar,
    chi_square = comparison$Chisq,
    df = comparison$Df,
    p = comparison$`Pr(>Chisq)`
  ) %>%
    filter(!is.na(chi_square))
}

fixed_effects_table <- function(model) {
  coef(summary(model)) %>%
    as_tibble(rownames = "term") %>%
    transmute(term, estimate = Estimate, se = `Std. Error`, t = `t value`,
              p = 2 * (1 - pnorm(abs(t))))
}

predict_fixed <- function(model, grid) {
  design <- model.matrix(delete.response(terms(model, fixed.only = TRUE)), grid)
  grid %>%
    mutate(
      estimate = as.numeric(design %*% fixef(model)),
      se = sqrt(diag(design %*% as.matrix(vcov(model)) %*% t(design))),
      probability = plogis(estimate),
      lower = plogis(estimate - 1.96 * se),
      upper = plogis(estimate + 1.96 * se)
    )
}

condition_grid <- expand_grid(
  test = factor(c("Pre-test", "Post-test"), levels = c("Pre-test", "Post-test")),
  stress = factor(c("Paroxytone", "Oxytone"), levels = c("Paroxytone", "Oxytone")),
  time = time_terms$time
) %>%
  mutate(stress_sum = if_else(stress == "Oxytone", 1, -1),
         test_sum = if_else(test == "Post-test", 1, -1)) %>%
  left_join(time_terms, by = "time")

# models with an individual score, fitted to the participants who have that score
analyze_score <- function(data_all, score, label) {
  data_score <- data_all[!is.na(data_all[[score]]), ]
  formulas <- score_formulas(score)
  models <- list(
    fit_model(formula_stress_test, data_score),
    fit_model(formulas$main, data_score),
    fit_model(formulas$with_test, data_score),
    fit_model(formulas$with_stress, data_score)
  ) %>%
    set_names(c("Stress x Test", label, paste(label, "x Test"), paste(label, "x Stress")))
  full_model <- models[[4]]
  grid <- expand_grid(condition_grid, score_value = c(-1, 0, 1))
  grid[[score]] <- grid$score_value
  list(
    participants = n_distinct(data_score$participant),
    singular = isSingular(full_model),
    comparisons = compare_models(models),
    fixed_effects = fixed_effects_table(full_model),
    predictions = predict_fixed(full_model, grid)
  )
}

# models
analyze_moment <- function(selected_moment) {
  data_all <- filter(elog_data, moment == selected_moment)

  models <- list(
    "Time" = fit_model(formula_time, data_all),
    "Stress" = fit_model(formula_stress, data_all),
    "Test" = fit_model(formula_test, data_all),
    "Stress x Test" = fit_model(formula_stress_test, data_all)
  )

  predictions <- predict_fixed(models[["Stress x Test"]], condition_grid)

  list(
    participants = n_distinct(data_all$participant),
    observations = nrow(data_all),
    model = models[["Stress x Test"]],
    singular = isSingular(models[["Stress x Test"]]),
    comparisons = compare_models(models),
    fixed_effects = fixed_effects_table(models[["Stress x Test"]]),
    predictions = predictions,
    working_memory = analyze_score(data_all, "working_memory", "Working memory"),
    inhibition = analyze_score(data_all, "inhibition", "Inhibition"),
    estimates_200 = filter(predictions, time == estimate_time),
    observed = data_all %>%
      group_by(test, stress, time) %>%
      summarise(estimate = mean(elog), .groups = "drop")
  )
}

results <- moments %>% set_names() %>% map(analyze_moment)

# figures
plot_growth_curve <- function(selected_moment) {
  result <- results[[selected_moment]]
  ggplot(result$predictions, aes(x = time, y = estimate, color = stress, fill = stress)) +
    geom_hline(yintercept = 0, color = "white", linewidth = 3) +
    geom_vline(xintercept = estimate_time, color = "white", linewidth = 3) +
    geom_ribbon(aes(ymin = estimate - se, ymax = estimate + se), alpha = 0.25, color = NA) +
    geom_line(linewidth = 0.8) +
    geom_point(data = result$observed, size = 1.5) +
    facet_wrap(~test) +
    scale_color_manual(values = stress_colors) +
    scale_fill_manual(values = stress_colors) +
    scale_x_continuous(breaks = seq(window_start, window_end, 200)) +
    scale_y_continuous(breaks = qlogis(proportion_breaks), labels = proportion_breaks) +
    labs(
      x = paste("Time from", str_to_lower(selected_moment), "(ms)"),
      y = "Empirical logit of target fixations\n(labeled as proportion)",
      color = NULL, fill = NULL
    ) +
    theme_grey(base_size = 12) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
}

plot_score <- function(selected_moment, score, label) {
  results[[selected_moment]][[score]]$predictions %>%
    mutate(score_value = factor(score_value, levels = c(-1, 0, 1),
                                labels = c("-1 SD", "Mean", "+1 SD"))) %>%
    ggplot(aes(x = time, y = estimate, color = stress, linetype = score_value)) +
    geom_hline(yintercept = 0, color = "white", linewidth = 3) +
    geom_vline(xintercept = estimate_time, color = "white", linewidth = 3) +
    geom_line(linewidth = 0.8) +
    facet_grid(stress ~ test) +
    scale_color_manual(values = stress_colors, guide = "none") +
    scale_x_continuous(breaks = seq(window_start, window_end, 200)) +
    scale_y_continuous(breaks = qlogis(proportion_breaks), labels = proportion_breaks) +
    labs(
      x = paste("Time from", str_to_lower(selected_moment), "(ms)"),
      y = "Empirical logit of target fixations\n(labeled as proportion)",
      linetype = label
    ) +
    theme_grey(base_size = 12) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
}

figure_growth_curve_suffix <- plot_growth_curve("Suffix onset")
figure_growth_curve_suffix
ggsave(here("figures", "growth_curve_suffix_onset.png"), figure_growth_curve_suffix,
       width = 7, height = 4, dpi = 300)

figure_growth_curve_noun <- plot_growth_curve("Subject noun onset")
figure_growth_curve_noun
ggsave(here("figures", "growth_curve_subject_noun_onset.png"), figure_growth_curve_noun,
       width = 7, height = 4, dpi = 300)

figure_working_memory_suffix <- plot_score("Suffix onset", "working_memory", "Working memory")
figure_working_memory_suffix
ggsave(here("figures", "growth_curve_working_memory_suffix_onset.png"), figure_working_memory_suffix,
       width = 7, height = 5, dpi = 300)

figure_working_memory_noun <- plot_score("Subject noun onset", "working_memory", "Working memory")
figure_working_memory_noun
ggsave(here("figures", "growth_curve_working_memory_subject_noun_onset.png"), figure_working_memory_noun,
       width = 7, height = 5, dpi = 300)

figure_inhibition_suffix <- plot_score("Suffix onset", "inhibition", "Flanker effect")
figure_inhibition_suffix
ggsave(here("figures", "growth_curve_inhibition_suffix_onset.png"), figure_inhibition_suffix,
       width = 7, height = 5, dpi = 300)

figure_inhibition_noun <- plot_score("Subject noun onset", "inhibition", "Flanker effect")
figure_inhibition_noun
ggsave(here("figures", "growth_curve_inhibition_subject_noun_onset.png"), figure_inhibition_noun,
       width = 7, height = 5, dpi = 300)
