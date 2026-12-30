# The script directory is absent from an installed package, and Rcpp
# needs a compiler, so these tests run only from the source tree.
root <- tryCatch(rprojroot::find_root(rprojroot::has_file('DESCRIPTION')),
  error = function(e) '')
scripts <- file.path(root, 'analysis', 'scripts')
if (!file.exists(file.path(scripts, 'exact_logrank.cpp')) ||
    !requireNamespace('Rcpp', quietly = TRUE)) {
  exit_file('exact logrank sources or Rcpp not available')
}
source(file.path(scripts, 'exact_logrank.R'))
load_exact_logrank(scripts)

d <- 14
s <- seq_len(d)
b <- list(eff = 0.95 * sqrt(s) + 0.013, fut = s / 20 - 1.6071)
for (n in list(c(10, 10), c(6, 18))) for (hr in c(1, 0.5)) {
  e <- lr_enumerate(n[1], n[2], d, hr, b$eff, b$fut)
  r <- run_lr(n[1], n[2], d, hr, b$eff, b$fut, h = 1e-5)
  expect_true(max(abs(c(r$p_eff, r$p_fut) - e)) < 1e-12,
    info = 'recursion equals complete enumeration')
}

gs <- normal_spending(5, 0.25, of_spend((1:5) / 5, 0.025), rep(TRUE, 5),
  0.005)
expect_equal(gs / sqrt((1:5) / 4), c(4.877, 3.357, 2.680, 2.290, 2.031),
  tolerance = 2e-3, info = 'published five-look spending boundary')

sp <- design_spending(40, 40, 40, 0.4)
o <- oc(sp, 40, 40, 0.4)
expect_true(o[['p_futility']] <= 0.1 + 1e-6, info = 'beta spent <= 0.10')

x <- lr_simulate(20000, 40, 40, 40, 0.4, cbind(pmin(sp$eff, 1e6)),
  cbind(pmax(sp$fut, -1e6)), 0, 0.99, rep(-1e6, 40))
expect_true(abs(mean(x[, 1]) - o[['reject']]) < 4 * sqrt(0.25 / 20000),
  info = 'simulated power matches the recursion')
lo <- type1(sp, 40, 40, mode = -1)
hi <- type1(sp, 40, 40, mode = 1)
expect_true(lo <= hi && hi <= 0.025, info = 'error bound respects alpha')

g <- calibrate_gamma(40, 40, 40, prior_sd = 0.35)
by <- design_bayes(40, 40, 40, 0.35, g, futility = FALSE)
expect_true(type1(by, 40, 40) <= 0.025, info = 'calibrated threshold')
expect_true(type1(by, 40, 40) > 0.02, info = 'calibration is not slack')

# The score at the last event must match the usual logrank numerator.
if (requireNamespace('survival', quietly = TRUE)) {
  set.seed(4)
  time <- rexp(60)
  arm <- rep(c(1, 0), each = 30)
  o <- order(time)
  x <- arm[o]
  at_c <- rev(cumsum(rev(x)))
  u <- sum(x - at_c / (60:1))
  f <- survival::survdiff(survival::Surv(time, rep(1, 60)) ~ arm)
  expect_equal(u, (f$obs - f$exp)[2], tolerance = 1e-8,
    info = 'score matches survdiff')
}

# Closed-form futility boundary against the predictive probability found
# by integrating over the posterior for the treatment effect.
sd0 <- log(2) / qnorm(0.975)
b <- design_bayes(150, 150, 91, sd0, 0.99, 0.05)
for (d in c(20, 45, 80)) {
  prec <- 1 / sd0^2 + d / 4
  left <- (91 - d) / 4
  pp <- integrate(function(x) {
    dnorm(x, b$fut[d] / prec, 1 / sqrt(prec)) *
      pnorm(b$eff[91], b$fut[d] + x * left, sqrt(left), lower.tail = FALSE)
  }, -8, 8, rel.tol = 1e-10, subdivisions = 1000)$value
  expect_equal(pp, 0.05, tolerance = 1e-6,
    info = 'futility boundary has predictive probability 0.05')
}

# A look at every event must include every event. Rounding once skipped
# some of them, for example event 25 of 91.
expect_true(all(vapply(50:240, function(d) all(look_events(d, d)),
  logical(1))), info = 'no event is skipped when every event is a look')
expect_equal(which(look_events(5, 91)), c(19, 37, 55, 73, 91),
  info = 'five looks are placed at the rounded-up fractions')
