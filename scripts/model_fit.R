# marginal and conditional R2 of a mixed-effects model (Nakagawa & Schielzeth, 2013)
model_fit <- function(model) {
  fixed_variance <- var(as.numeric(lme4::getME(model, "X") %*% lme4::fixef(model)))
  residual_variance <- if (lme4::isGLMM(model)) pi^2 / 3 else sigma(model)^2
  random_scale <- if (lme4::isGLMM(model)) 1 else sigma(model)^2
  random_design <- as.matrix(lme4::getME(model, "Z") %*% lme4::getME(model, "Lambda"))
  random_variance <- mean(rowSums(random_design^2)) * random_scale
  total_variance <- fixed_variance + random_variance + residual_variance
  tibble::tibble(
    marginal = fixed_variance / total_variance,
    conditional = (fixed_variance + random_variance) / total_variance
  )
}
