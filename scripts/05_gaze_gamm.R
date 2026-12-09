# libraries
library(tidyverse)
library(here)
library(mgcv)

# configuration
bin_width <- 50
window_start <- -200
window_end <- 600
estimate_time <- 200
time_knots <- 8
random_knots <- 5
moments <- c("Suffix onset", "Subject noun onset")
stress_colors <- c("Paroxytone" = "#0072B2", "Oxytone" = "#D55E00")

# data
gaze_bins <- read_csv(here("data", "tidy", "gaze_bins.csv.gz"), show_col_types = FALSE)

trials <- distinct(gaze_bins, participant, test, trial, item, stress)

scores <- read_csv(here("data", "tidy", "working_memory_scores.csv"), show_col_types = FALSE) %>%
  filter(participant %in% trials$participant)

working_memory <- scores %>%
  filter(nback_valid) %>%
  transmute(participant, working_memory = as.numeric(scale(nback_score)))

inhibition <- scores %>%
  filter(flanker_valid) %>%
  transmute(participant, inhibition = as.numeric(scale(flanker_effect_ms)))

# total minutes of game play between the pre-test and the post-test
playtime_minutes <- read_csv(here("data", "raw", "game_playtime.csv"), show_col_types = FALSE) %>%
  group_by(participant) %>%
  summarise(playtime_minutes = sum(minutes), playtime_days = sum(minutes > 0), .groups = "drop")

playtime <- playtime_minutes %>%
  transmute(participant, playtime = as.numeric(scale(playtime_minutes)))

# one row per 50 ms bin of each trial, coded as a look to the target or to the distractor
gamm_data <- gaze_bins %>%
  filter(time >= window_start, time < window_end, target != distractor) %>%
  left_join(working_memory, by = "participant") %>%
  left_join(inhibition, by = "participant") %>%
  left_join(playtime, by = "participant") %>%
  arrange(moment, session, trial, time) %>%
  group_by(moment, session, trial) %>%
  mutate(trial_start = row_number() == 1) %>%
  ungroup() %>%
  mutate(
    target_look = as.integer(target > distractor),
    oxytone = as.numeric(stress == "oxytone"),
    post = as.numeric(test == "post"),
    oxytone_post = oxytone * post,
    stress_ordered = factor(stress, levels = c("paroxytone", "oxytone"), ordered = TRUE),
    test_ordered = factor(test, levels = c("pre", "post"), ordered = TRUE),
    participant = factor(participant),
    item = factor(item)
  )

contrasts(gamm_data$stress_ordered) <- "contr.treatment"
contrasts(gamm_data$test_ordered) <- "contr.treatment"

write_csv(gamm_data, here("data", "tidy", "gaze_gamm_data.csv.gz"))

# model formulas, with binary difference smooths for stress, test and their interaction
fixed_terms <- paste(
  "s(time, k = time_knots) + s(time, by = oxytone, k = time_knots) +",
  "s(time, by = post, k = time_knots) + s(time, by = oxytone_post, k = time_knots)"
)
score_terms <- paste(
  "+ s(time, by = score, k = time_knots) + s(time, by = score_post, k = time_knots) +",
  "s(time, by = score_oxytone, k = time_knots)"
)
random_terms <- paste(
  "+ s(time, participant, bs = 'fs', m = 1, k = random_knots) +",
  "s(time, participant, by = stress_ordered, bs = 'fs', m = 1, k = random_knots) +",
  "s(time, participant, by = test_ordered, bs = 'fs', m = 1, k = random_knots) +",
  "s(item, bs = 're')"
)

# logistic gamm with an AR1 error model for the bins of each trial
fit_gamm <- function(data, with_score = FALSE) {
  model_formula <- as.formula(paste("target_look ~", fixed_terms, if (with_score) score_terms, random_terms))
  model_without_ar1 <- bam(model_formula, data = data, family = binomial, discrete = TRUE)
  residuals_without_ar1 <- resid(model_without_ar1)
  same_trial <- !data$trial_start[-1]
  rho <- cor(residuals_without_ar1[-1][same_trial], residuals_without_ar1[-nrow(data)][same_trial])
  bam(model_formula, data = data, family = binomial, discrete = TRUE,
      rho = rho, AR.start = data$trial_start)
}

effects_table <- function(model, labels) {
  summary(model)$s.table %>%
    as_tibble(rownames = "term") %>%
    filter(term %in% names(labels)) %>%
    transmute(
      key = str_remove(term, "^s\\(time\\):?"),
      effect = unname(labels[term]),
      edf,
      chi_square = Chi.sq,
      p = `p-value`
    )
}

# model estimates without the random effects
prediction_times <- seq(window_start, window_end - bin_width, 10)

prediction_grid <- function(oxytone = 0, post = 0, score = 0) {
  tibble(
    time = prediction_times, oxytone = oxytone, post = post, oxytone_post = oxytone * post,
    score = score, score_post = score * post, score_oxytone = score * oxytone,
    participant = gamm_data$participant[1], item = gamm_data$item[1],
    stress_ordered = gamm_data$stress_ordered[1], test_ordered = gamm_data$test_ordered[1]
  )
}

fixed_design <- function(model, grid) {
  grid$participant <- model$model$participant[1]
  grid$item <- model$model$item[1]
  design <- predict(model, grid, type = "lpmatrix")
  design[, str_detect(colnames(design), "participant|item")] <- 0
  design
}

predict_curve <- function(model, ...) {
  grid <- prediction_grid(...)
  design <- fixed_design(model, grid)
  estimate <- as.numeric(design %*% coef(model))
  se <- sqrt(rowSums((design %*% vcov(model)) * design))
  grid %>%
    select(time, oxytone, post, score) %>%
    mutate(probability = plogis(estimate), lower = plogis(estimate - 1.96 * se),
           upper = plogis(estimate + 1.96 * se))
}

# difference between two curves on the logit scale, with a 95% confidence interval
compare_curves <- function(model, key, context, first_label, second_label, first, second) {
  design_first <- fixed_design(model, do.call(prediction_grid, first))
  design_second <- fixed_design(model, do.call(prediction_grid, second))
  contrast <- design_first - design_second
  difference <- as.numeric(contrast %*% coef(model))
  se <- sqrt(rowSums((contrast %*% vcov(model)) * contrast))
  tibble(
    key = key, context = context, first_label = first_label, second_label = second_label,
    time = prediction_times, difference = difference,
    lower = difference - 1.96 * se, upper = difference + 1.96 * se,
    first_probability = plogis(as.numeric(design_first %*% coef(model))),
    second_probability = plogis(as.numeric(design_second %*% coef(model)))
  )
}

# time windows in which the confidence interval of a difference excludes zero
difference_windows <- function(comparisons) {
  empty <- tibble(key = character(), context = character(), first_label = character(),
                  second_label = character(), from = numeric(), to = numeric(), direction = character())
  if (!any(comparisons$lower > 0 | comparisons$upper < 0)) return(empty)
  comparisons %>%
    group_by(key) %>%
    mutate(
      significant = lower > 0 | upper < 0,
      run = cumsum(significant != lag(significant, default = first(significant)))
    ) %>%
    filter(significant) %>%
    group_by(key, context, first_label, second_label, run) %>%
    summarise(from = min(time), to = max(time),
              direction = if_else(mean(difference) > 0, "higher", "lower"), .groups = "drop") %>%
    select(-run)
}

estimates_at <- function(comparisons, selected_time) {
  comparisons %>%
    filter(time == selected_time) %>%
    select(key, first_probability, second_probability)
}

# models with an individual score, fitted to the participants who have that score
analyze_score <- function(data_all, score, label) {
  data_score <- data_all[!is.na(data_all[[score]]), ] %>%
    mutate(score = .data[[score]], score_post = score * post, score_oxytone = score * oxytone)
  model <- fit_gamm(data_score, with_score = TRUE)
  lower_label <- paste("for participants with a lower", label)
  higher_label <- paste("for participants with a higher", label)
  compare_score <- function(key, context, oxytone, post) {
    compare_curves(model, key, context, higher_label, lower_label,
                   list(oxytone = oxytone, post = post, score = 1),
                   list(oxytone = oxytone, post = post, score = -1))
  }
  comparisons <- bind_rows(
    compare_score("score_reference", "At pre-test, for paroxytone verbs", 0, 0),
    compare_score("score_pre", "At pre-test", 0.5, 0),
    compare_score("score_post", "At post-test", 0.5, 1),
    compare_score("score_paroxytone", "For paroxytone verbs", 0, 0.5),
    compare_score("score_oxytone", "For oxytone verbs", 1, 0.5)
  )
  list(
    participants = n_distinct(data_score$participant),
    observations = nrow(data_score),
    model = model,
    rho = model$AR1.rho,
    deviance_explained = summary(model)$dev.expl,
    effects = effects_table(model, c(
      "s(time):score" = paste(str_to_sentence(label), "(at pre-test, for paroxytone verbs)"),
      "s(time):score_post" = paste(str_to_sentence(label), "x Test"),
      "s(time):score_oxytone" = paste(str_to_sentence(label), "x Stress")
    )),
    curves = expand_grid(oxytone = 0:1, post = 0:1, score = c(-1, 0, 1)) %>%
      pmap_dfr(function(oxytone, post, score) predict_curve(model, oxytone, post, score)),
    comparisons = comparisons,
    windows = difference_windows(comparisons),
    estimates_200 = estimates_at(comparisons, estimate_time)
  )
}

# models
analyze_moment <- function(selected_moment) {
  data_all <- filter(gamm_data, moment == selected_moment)
  model <- fit_gamm(data_all)
  compare_conditions <- function(key, context, first_label, second_label, first, second) {
    compare_curves(model, key, context, first_label, second_label, first, second)
  }
  comparisons <- bind_rows(
    compare_conditions("stress_pre", "At pre-test", "for paroxytone verbs", "for oxytone verbs",
                       list(oxytone = 0, post = 0), list(oxytone = 1, post = 0)),
    compare_conditions("stress_post", "At post-test", "for paroxytone verbs", "for oxytone verbs",
                       list(oxytone = 0, post = 1), list(oxytone = 1, post = 1)),
    compare_conditions("test_paroxytone", "For paroxytone verbs", "at post-test", "at pre-test",
                       list(oxytone = 0, post = 1), list(oxytone = 0, post = 0)),
    compare_conditions("test_oxytone", "For oxytone verbs", "at post-test", "at pre-test",
                       list(oxytone = 1, post = 1), list(oxytone = 1, post = 0))
  )
  curves <- expand_grid(oxytone = 0:1, post = 0:1) %>%
    pmap_dfr(function(oxytone, post) predict_curve(model, oxytone, post))
  list(
    participants = n_distinct(data_all$participant),
    observations = nrow(data_all),
    data = data_all,
    model = model,
    rho = model$AR1.rho,
    deviance_explained = summary(model)$dev.expl,
    effects = effects_table(model, c(
      "s(time):oxytone" = "Stress (at pre-test)",
      "s(time):post" = "Test (for paroxytone verbs)",
      "s(time):oxytone_post" = "Stress x Test"
    )),
    curves = curves,
    comparisons = comparisons,
    windows = difference_windows(comparisons),
    estimates_200 = filter(curves, time == estimate_time),
    observed = data_all %>%
      group_by(oxytone, post, time) %>%
      summarise(proportion = mean(target_look), .groups = "drop"),
    working_memory = analyze_score(data_all, "working_memory", "working memory score"),
    inhibition = analyze_score(data_all, "inhibition", "flanker effect"),
    playtime = analyze_score(data_all, "playtime", "game playtime")
  )
}

results <- moments %>% set_names() %>% map(analyze_moment)

# figures
label_conditions <- function(data) {
  data %>%
    mutate(
      test = factor(post, levels = 0:1, labels = c("Pre-test", "Post-test")),
      stress = factor(oxytone, levels = 0:1, labels = c("Paroxytone", "Oxytone"))
    )
}

plot_gamm <- function(selected_moment) {
  result <- results[[selected_moment]]
  ggplot(label_conditions(result$curves), aes(x = time, y = probability, color = stress, fill = stress)) +
    geom_hline(yintercept = 0.5, linetype = "dashed", color = "grey50") +
    geom_vline(xintercept = estimate_time, linetype = "dotted", color = "grey50") +
    geom_ribbon(aes(ymin = lower, ymax = upper), alpha = 0.2, color = NA) +
    geom_line(linewidth = 0.8) +
    geom_point(data = label_conditions(result$observed), aes(y = proportion), size = 1.2) +
    facet_wrap(~test) +
    scale_color_manual(values = stress_colors) +
    scale_fill_manual(values = stress_colors) +
    scale_x_continuous(breaks = seq(window_start, window_end, 200)) +
    labs(
      x = paste("Time from", str_to_lower(selected_moment), "(ms)"),
      y = "Proportion of target looks",
      color = NULL, fill = NULL
    ) +
    theme_minimal(base_size = 12) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
}

plot_differences <- function(selected_moment) {
  results[[selected_moment]]$comparisons %>%
    mutate(panel = paste0(context, ", ", str_remove(first_label, "^(for|at) "), " minus ",
                          str_remove(second_label, "^(for|at) ")),
           panel = fct_inorder(panel)) %>%
    ggplot(aes(x = time, y = difference)) +
    geom_hline(yintercept = 0, linetype = "dashed", color = "grey50") +
    geom_ribbon(aes(ymin = lower, ymax = upper), alpha = 0.2) +
    geom_line(linewidth = 0.8) +
    facet_wrap(~panel) +
    scale_x_continuous(breaks = seq(window_start, window_end, 200)) +
    labs(
      x = paste("Time from", str_to_lower(selected_moment), "(ms)"),
      y = "Difference in target looks (log odds)"
    ) +
    theme_minimal(base_size = 12) +
    theme(panel.grid.minor = element_blank())
}

plot_score <- function(selected_moment, score, label) {
  results[[selected_moment]][[score]]$curves %>%
    label_conditions() %>%
    mutate(score = factor(score, levels = c(-1, 0, 1), labels = c("-1 SD", "Mean", "+1 SD"))) %>%
    ggplot(aes(x = time, y = probability, color = stress, linetype = score)) +
    geom_hline(yintercept = 0.5, linetype = "dashed", color = "grey50") +
    geom_line(linewidth = 0.8) +
    facet_grid(stress ~ test) +
    scale_color_manual(values = stress_colors, guide = "none") +
    scale_x_continuous(breaks = seq(window_start, window_end, 200)) +
    labs(
      x = paste("Time from", str_to_lower(selected_moment), "(ms)"),
      y = "Proportion of target looks",
      linetype = label
    ) +
    theme_minimal(base_size = 12) +
    theme(legend.position = "bottom", panel.grid.minor = element_blank())
}

figure_gamm_suffix <- plot_gamm("Suffix onset")
figure_gamm_suffix
ggsave(here("figures", "gamm_suffix_onset.png"), figure_gamm_suffix,
       width = 7, height = 4, dpi = 300, bg = "white")

figure_gamm_noun <- plot_gamm("Subject noun onset")
figure_gamm_noun
ggsave(here("figures", "gamm_subject_noun_onset.png"), figure_gamm_noun,
       width = 7, height = 4, dpi = 300, bg = "white")

figure_differences_suffix <- plot_differences("Suffix onset")
figure_differences_suffix
ggsave(here("figures", "gamm_differences_suffix_onset.png"), figure_differences_suffix,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_differences_noun <- plot_differences("Subject noun onset")
figure_differences_noun
ggsave(here("figures", "gamm_differences_subject_noun_onset.png"), figure_differences_noun,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_working_memory_suffix <- plot_score("Suffix onset", "working_memory", "Working memory")
figure_working_memory_suffix
ggsave(here("figures", "gamm_working_memory_suffix_onset.png"), figure_working_memory_suffix,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_working_memory_noun <- plot_score("Subject noun onset", "working_memory", "Working memory")
figure_working_memory_noun
ggsave(here("figures", "gamm_working_memory_subject_noun_onset.png"), figure_working_memory_noun,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_inhibition_suffix <- plot_score("Suffix onset", "inhibition", "Flanker effect")
figure_inhibition_suffix
ggsave(here("figures", "gamm_inhibition_suffix_onset.png"), figure_inhibition_suffix,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_inhibition_noun <- plot_score("Subject noun onset", "inhibition", "Flanker effect")
figure_inhibition_noun
ggsave(here("figures", "gamm_inhibition_subject_noun_onset.png"), figure_inhibition_noun,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_playtime_suffix <- plot_score("Suffix onset", "playtime", "Game playtime")
figure_playtime_suffix
ggsave(here("figures", "gamm_playtime_suffix_onset.png"), figure_playtime_suffix,
       width = 7, height = 5, dpi = 300, bg = "white")

figure_playtime_noun <- plot_score("Subject noun onset", "playtime", "Game playtime")
figure_playtime_noun
ggsave(here("figures", "gamm_playtime_subject_noun_onset.png"), figure_playtime_noun,
       width = 7, height = 5, dpi = 300, bg = "white")
