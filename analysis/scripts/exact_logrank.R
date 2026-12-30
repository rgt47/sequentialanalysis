# Exact continuous monitoring of the logrank score, and Bayesian
# posterior-probability monitoring on the same statistic.
#
# 'Exact' means: conditional on the numbers at risk, and with all
# patients followed on one time scale, the arm of each successive event
# has a known probability. No large-sample approximation is used.
# Compile first with load_exact_logrank().

load_exact_logrank <- function(dir) {
  Rcpp::sourceCpp(file.path(dir, 'exact_logrank.cpp'), env = globalenv())
}

# One-sided Lan-DeMets O'Brien-Fleming-type spending function.
of_spend <- function(t, alpha) {
  2 * (1 - pnorm(qnorm(1 - alpha / 2) / sqrt(pmin(t, 1))))
}

look_events <- function(k, d_max) {
  look <- logical(d_max)
  # Multiply before dividing: i / k * d_max can round above an integer,
  # and ceiling() then skips that event.
  look[ceiling(seq_len(k) * d_max / k)] <- TRUE
  stopifnot(length(look) == d_max, sum(look) == k)
  look
}

run_lr <- function(n_c, n_t, d_max, hr, eff = rep(Inf, d_max),
                   fut = rep(-Inf, d_max), alpha_cum = NULL,
                   beta_cum = NULL, look = rep(TRUE, d_max),
                   h = 1e-3, mode = 0) {
  eff[!look] <- Inf
  fut[!look] <- -Inf
  lr_recursion(
    n_c, n_t, d_max, hr, pmin(eff, 1e6), pmax(fut, -1e6),
    !is.null(alpha_cum), alpha_cum %||% numeric(d_max),
    !is.null(beta_cum), beta_cum %||% numeric(d_max), look, h, mode
  )
}

# Efficacy boundary from alpha spending, computed without the futility
# rule, so the type I error holds even if futility is overruled. The
# recursion rounds U up, so the computed error is an upper bound.
design_spending <- function(n_c, n_t, d_max, hr1, alpha = 0.025,
                            beta = 0.1, look = rep(TRUE, d_max),
                            h = 1e-3, futility = TRUE) {
  frac <- seq_len(d_max) / d_max
  e <- run_lr(n_c, n_t, d_max, 1, alpha_cum = of_spend(frac, alpha),
    look = look, h = h, mode = 1)$eff
  f <- rep(-Inf, d_max)
  if (futility) {
    f <- run_lr(n_c, n_t, d_max, hr1, eff = e,
      beta_cum = of_spend(frac, beta), look = look, h = h)$fut
  }
  list(eff = e, fut = f)
}

# Posterior for beta = -log(hazard ratio), prior N(0, prior_sd^2), with
# U ~ N(beta * v * d, v * d) and v = pc * (1 - pc). This is the usual
# normal approximation for the log hazard ratio. The futility rule stops
# when the predictive probability of success at d_max is below pp_min,
# from event fut_first onward.
design_bayes <- function(n_c, n_t, d_max, prior_sd, gamma, pp_min = 0.05,
                         look = rep(TRUE, d_max), futility = TRUE,
                         fut_first = 20) {
  v <- n_c * n_t / (n_c + n_t)^2
  d <- seq_len(d_max)
  prec <- 1 / prior_sd^2 + v * d
  e <- qnorm(gamma) * sqrt(prec)
  f <- rep(-Inf, d_max)
  if (futility) {
    left <- v * (d_max - d)
    s <- sqrt(left + left^2 / prec)
    f <- (e[d_max] + qnorm(pp_min) * s) / (1 + left / prec)
    f[d_max] <- -Inf
    f[d < fut_first] <- -Inf
  }
  e[!look] <- Inf
  f[!look] <- -Inf
  list(eff = e, fut = pmin(f, e - 1e-6))
}

# Predictive-probability cutoff for which the futility rule stops a
# trial with probability `beta` when the hazard ratio is hr1. This
# matches the total beta spent by design_spending().
calibrate_pp <- function(n_c, n_t, d_max, prior_sd, gamma, hr1,
                         beta = 0.1, look = rep(TRUE, d_max), h = 1e-3) {
  lo <- -8
  hi <- 0
  while (hi - lo > 1e-3) {
    mid <- (lo + hi) / 2
    b <- design_bayes(n_c, n_t, d_max, prior_sd, gamma, pnorm(mid), look)
    if (oc(b, n_c, n_t, hr1, h)[['p_futility']] > beta) hi <- mid else lo <- mid
  }
  pnorm(lo)
}

type1 <- function(b, n_c, n_t, h = 1e-3, mode = 1) {
  d <- length(b$eff)
  sum(run_lr(n_c, n_t, d, 1, eff = b$eff, look = is.finite(b$eff) |
    is.finite(b$fut), h = h, mode = mode)$p_eff)
}

calibrate_gamma <- function(n_c, n_t, d_max, prior_sd, alpha = 0.025,
                            look = rep(TRUE, d_max), h = 1e-3) {
  tol <- if (h < 1e-3) 1e-4 else 1e-3
  err <- function(z) {
    b <- design_bayes(n_c, n_t, d_max, prior_sd, pnorm(z), look = look,
      futility = FALSE)
    type1(b, n_c, n_t, h)
  }
  lo <- 0.5
  hi <- 6
  while (hi - lo > tol) {
    mid <- (lo + hi) / 2
    if (err(mid) > alpha) lo <- mid else hi <- mid
  }
  pnorm(hi)
}

oc <- function(b, n_c, n_t, hr, h = 1e-3, mode = 0) {
  d <- length(b$eff)
  r <- run_lr(n_c, n_t, d, hr, eff = b$eff, fut = b$fut, h = h, mode = mode)
  stop_p <- r$p_eff + r$p_fut
  stop_p[d] <- stop_p[d] + r$p_end
  stopifnot(abs(sum(stop_p) - 1) < 1e-8)
  cum <- cumsum(stop_p)
  c(reject = sum(r$p_eff), events = sum(stop_p * seq_len(d)),
    median_events = which(cum >= 0.5)[1], p_futility = sum(r$p_fut))
}
