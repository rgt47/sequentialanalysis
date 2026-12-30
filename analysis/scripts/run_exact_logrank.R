# Exact continuous logrank monitoring against Bayesian monitoring.
# Writes analysis/data/derived_data/exact_logrank_<stage>.rds.
# Usage: Rscript analysis/scripts/run_exact_logrank.R [stage] [cores]
# Stages: design, matched, normal, sims, staggered, timing, cost. With no
# stage, all run in that order. 'design' must exist before 'sims' and
# 'staggered'. Run 'timing' and 'cost' on an otherwise idle machine.

suppressMessages({
  library(dplyr)
  library(purrr)
  library(tidyr)
})
root <- rprojroot::find_root(rprojroot::has_file('DESCRIPTION'))
scripts <- file.path(root, 'analysis', 'scripts')
source(file.path(scripts, 'exact_logrank.R'))
load_exact_logrank(scripts)

seed <- 20261229
RNGkind("L'Ecuyer-CMRG")
set.seed(seed)
t0 <- proc.time()[['elapsed']]
stage <- function(x) {
  message(round(proc.time()[['elapsed']] - t0), ' s: ', x)
}
args <- commandArgs(trailingOnly = TRUE)
stages <- c('design', 'matched', 'normal', 'sims', 'staggered', 'timing',
  'cost')
if (length(args) && args[1] != 'all') stages <- match.arg(args[1], stages)
cores <- max(1, min(8, parallel::detectCores() - 2))
if (length(args) > 1) cores <- as.integer(args[2])
path <- function(s) {
  file.path(root, 'analysis', 'data', 'derived_data',
    paste0('exact_logrank_', s, '.rds'))
}
pmap_par <- function(tbl, f) {
  out <- parallel::mclapply(seq_len(nrow(tbl)),
    function(i) do.call(f, as.list(tbl[i, ])),
    mc.cores = cores, mc.preschedule = FALSE)
  bad <- keep(out, inherits, 'try-error')
  if (length(bad)) stop(bad[[1]])
  bind_rows(out)
}

h <- 1e-4
hr1 <- 0.5
flat <- 10
beta_fut <- 0.05
skeptical <- log(2) / qnorm(0.975)
alloc <- tibble(scenario = c('1:1', '1:3'), n_c = c(150, 75),
  n_t = c(150, 225))

fixed_events <- function(n_c, n_t) {
  for (d in 60:180) {
    b <- design_spending(n_c, n_t, d, hr1, look = look_events(1, d),
      futility = FALSE)
    if (oc(b, n_c, n_t, hr1)[['reject']] >= 0.9) return(d)
  }
  stop('no event count reaches the target power')
}
alloc$d_fixed <- map2_int(alloc$n_c, alloc$n_t, fixed_events)
meta <- list(seed = seed, h = h, hr1 = hr1, skeptical = skeptical,
  beta_fut = beta_fut, r = R.version.string, platform = R.version$platform)

rules <- tribble(
  ~rule, ~kind, ~k, ~prior_sd, ~gamma, ~first,
  'fixed', 'spend', 1, NA, NA, 1,
  'spend5', 'spend', 5, NA, NA, 1,
  'spend20', 'spend', 20, NA, NA, 1,
  'spend_all', 'spend', Inf, NA, NA, 1,
  'flat99', 'bayes', Inf, flat, 0.99, 1,
  'flat99_min20', 'bayes', Inf, flat, 0.99, 20,
  'flat_cal', 'bayes', Inf, flat, NA, 1,
  'skep99', 'bayes', Inf, skeptical, 0.99, 1,
  'skep99_min20', 'bayes', Inf, skeptical, 0.99, 20,
  'skep_cal', 'bayes', Inf, skeptical, NA, 1,
  'skep_cal20', 'bayes', 20, skeptical, NA, 1
)

build <- function(rule, n_c, n_t, d, futility, h) {
  r <- rules[rules$rule == rule, ]
  look <- look_events(min(r$k, d), d) & seq_len(d) >= r$first
  futility <- futility && r$k > 1
  if (r$kind == 'spend') {
    b <- design_spending(n_c, n_t, d, hr1, look = look, h = h,
      futility = futility, beta = beta_fut)
    b$gamma <- NA_real_
  } else {
    g <- r$gamma
    if (is.na(g)) {
      g <- calibrate_gamma(n_c, n_t, d, r$prior_sd, look = look, h = h)
    }
    pp <- if (!futility) NA else if (is.na(r$gamma)) {
      calibrate_pp(n_c, n_t, d, r$prior_sd, g, hr1, beta_fut,
        look = look)
    } else 0.05
    b <- design_bayes(n_c, n_t, d, r$prior_sd, g, pp, look, futility)
    b$gamma <- g
    b$pp <- pp
  }
  b
}

summarize_rule <- function(b, n_c, n_t, hrs) {
  err <- c(type1(b, n_c, n_t, h, -1), type1(b, n_c, n_t, h, 1))
  map_dfr(hrs, function(hr) {
    bind_cols(tibble(hr = hr), bind_rows(oc(b, n_c, n_t, hr, h)))
  }) |>
    mutate(error_lo = err[1], error_hi = err[2], gamma = b$gamma,
      pp_min = b$pp %||% NA_real_)
}

hrs <- c(1, 0.8, 0.65, 0.5, 0.35)
pick <- function(sc, rl, fu) {
  same_max |>
    filter(scenario == sc, rule == rl, futility == fu, hr == 1) |>
    pull(boundary) |>
    pluck(1)
}
finite <- function(x) pmax(pmin(x, 1e6), -1e6)

if ('design' %in% stages) {
  stage('Operating characteristics at a common maximum')
  same_max <- expand_grid(alloc, rule = rules$rule,
    futility = c(TRUE, FALSE)) |>
    pmap_par(function(scenario, n_c, n_t, d_fixed, rule, futility) {
      b <- build(rule, n_c, n_t, d_fixed, futility, h)
      summarize_rule(b, n_c, n_t, hrs) |>
        mutate(scenario, rule, futility, d_max = d_fixed,
          boundary = list(tibble(event = seq_len(d_fixed), eff = b$eff,
            fut = b$fut)))
    })
  saveRDS(list(alloc = alloc, rules = rules, same_max = same_max,
    meta = meta), path('design'))
}

if ('matched' %in% stages) {
  stage('Maximum events chosen for 90 percent power')
  matched <- expand_grid(alloc, futility = c(TRUE, FALSE),
    rule = rules$rule[is.na(rules$gamma)]) |>
    pmap_par(function(scenario, n_c, n_t, d_fixed, futility, rule) {
      power <- function(d) {
        b <- build(rule, n_c, n_t, d, futility, 1e-3)
        oc(b, n_c, n_t, hr1, 1e-3)[['reject']]
      }
      top <- 240
      d <- d_fixed
      while (d <= top && power(d) < 0.9) d <- d + 8
      if (d > top) {
        return(tibble(scenario, rule, futility, d_max = NA_real_))
      }
      while (d > d_fixed && power(d - 1) >= 0.9) d <- d - 1
      b <- build(rule, n_c, n_t, d, futility, h)
      summarize_rule(b, n_c, n_t, hrs) |>
        mutate(scenario, rule, futility, d_max = d)
    })
  saveRDS(matched, path('matched'))
}

if ('normal' %in% stages) {
  stage('Large-sample boundary applied to the exact distribution')
  normal <- expand_grid(alloc, k = c(5, 20, Inf)) |>
    pmap_par(function(scenario, n_c, n_t, d_fixed, k) {
      v <- n_c * n_t / (n_c + n_t)^2
      look <- look_events(min(k, d_fixed), d_fixed)
      e <- normal_spending(d_fixed, v,
        of_spend(seq_len(d_fixed) / d_fixed, 0.025), look, 0.01)
      p <- run_lr(n_c, n_t, d_fixed, 1, eff = e, look = look, h = h)$p_eff
      early <- seq_len(d_fixed) <= d_fixed / 2
      tibble(scenario, k, error = sum(p),
        planned_early = of_spend(max(which(early)) / d_fixed, 0.025),
        error_early = sum(p[early]))
    })
  saveRDS(normal, path('normal'))
}

if ('sims' %in% stages) {
  stage('Simulation checks')
  same_max <- readRDS(path('design'))$same_max
  sim_rules <- c('fixed', 'spend20', 'spend_all', 'flat_cal', 'skep_cal')
  n_rep <- 40000
  sims <- expand_grid(alloc, hr = c(1, 0.5), futility = c(TRUE, FALSE)) |>
    pmap_par(function(scenario, n_c, n_t, d_fixed, hr, futility) {
      b <- map(sim_rules, \(r) pick(scenario, r, futility))
      e <- finite(sapply(b, \(x) x$eff))
      f <- finite(sapply(b, \(x) x$fut))
      g <- same_max |>
        filter(.data$scenario == .env$scenario, rule == 'skep_cal') |>
        pull(gamma) |>
        first()
      x <- lr_simulate(n_rep, n_c, n_t, d_fixed, hr, e, f, skeptical, g,
        f[, 5])
      map_dfr(seq_len(6), function(j) {
        m <- x[, 3 * j - 2:0]
        rej <- m[, 1] == 1
        tibble(rule = c(sim_rules, 'skep_cox')[j], reject = mean(rej),
          se_reject = sd(rej) / sqrt(n_rep), events = mean(m[, 2]),
          se_events = sd(m[, 2]) / sqrt(n_rep), log_hr = mean(m[, 3]),
          median_log_hr = median(m[, 3]), capped = mean(abs(m[, 3]) >= 6),
          se_log_hr = sd(m[, 3]) / sqrt(n_rep),
          log_hr_reject = mean(m[rej, 3]),
          se_log_hr_reject = sd(m[rej, 3]) / sqrt(sum(rej)))
      }) |>
        mutate(scenario, hr, futility, n_rep = n_rep)
    })
  saveRDS(sims, path('sims'))
}

if ('staggered' %in% stages) {
  stage('Staggered entry')
  same_max <- readRDS(path('design'))$same_max
  stag <- expand_grid(alloc, accrual = c(0.5, 2), shape = c(0.5, 1, 2)) |>
    pmap_par(function(scenario, n_c, n_t, d_fixed, accrual, shape) {
      rl <- c('fixed', 'spend_all', 'skep_cal')
      b <- map(rl, \(r) pick(scenario, r, FALSE))
      n <- 20000
      x <- lr_staggered(n, n_c, n_t, d_fixed, 1,
        finite(sapply(b, \(x) x$eff)), finite(sapply(b, \(x) x$fut)),
        accrual, shape)
      tibble(scenario, accrual, shape, rule = rl,
        reject = colMeans(x[, c(1, 3, 5)]), n_rep = n) |>
        mutate(se = sqrt(reject * (1 - reject) / n))
    })
  saveRDS(stag, path('staggered'))
}

if ('timing' %in% stages) {
  stage('Work and time')
  timing <- map_dfr(c(50, 100, 200, 400), function(d) {
    sec <- system.time(
      b <- design_spending(d, d, d, hr1, h = h, futility = FALSE)
    )[['elapsed']]
    w <- run_lr(d, d, d, 1, eff = b$eff, h = h, mode = 1)$cells
    tibble(events = d, n = 2 * d, seconds = sec, updates = w,
      error_lo = type1(b, d, d, h, -1), error_hi = type1(b, d, d, h, 1))
  })
  saveRDS(timing, path('timing'))
}

if ('cost' %in% stages) {
  stage('Recursion passes and time for each method')
  # Counting calls to the compiled recursion keeps the published number of
  # passes tied to the code rather than to a hand count.
  passes <- 0
  recursion <- lr_recursion
  lr_recursion <- function(...) {
    passes <<- passes + 1
    recursion(...)
  }
  timed <- function(f) {
    passes <<- 0
    sec <- system.time(value <- f())[['elapsed']]
    list(value = value, seconds = sec, passes = passes)
  }
  a <- alloc[alloc$scenario == '1:1', ]
  d <- a$d_fixed
  reps <- 3
  one_run <- function(rule) {
    r <- rules[rules$rule == rule, ]
    if (r$kind == 'spend') {
      e <- timed(\() design_spending(a$n_c, a$n_t, d, hr1, h = h,
        futility = FALSE))
      f <- timed(\() run_lr(a$n_c, a$n_t, d, hr1, eff = e$value$eff,
        beta_cum = of_spend(seq_len(d) / d, beta_fut), h = h))
      g <- pp <- NA_real_
    } else if (!is.na(r$gamma)) {
      g <- r$gamma
      pp <- 0.05
      e <- timed(\() type1(design_bayes(a$n_c, a$n_t, d, r$prior_sd, g,
        futility = FALSE), a$n_c, a$n_t, h))
      f <- timed(\() design_bayes(a$n_c, a$n_t, d, r$prior_sd, g, pp))
    } else {
      e <- timed(\() calibrate_gamma(a$n_c, a$n_t, d, r$prior_sd, h = h))
      g <- e$value
      f <- timed(\() calibrate_pp(a$n_c, a$n_t, d, r$prior_sd, g, hr1,
        beta_fut, h = h))
      pp <- f$value
    }
    tibble(rule, pass_eff = e$passes, pass_fut = f$passes,
      seconds = e$seconds + f$seconds, gamma = g, pp_min = pp)
  }
  cost <- map_dfr(c('spend_all', 'flat99', 'skep99', 'flat_cal', 'skep_cal'),
    function(rule) {
      map_dfr(seq_len(reps), \(i) one_run(rule)) |>
        summarize(across(c(pass_eff, pass_fut, gamma, pp_min), first),
          range = max(seconds) - min(seconds), seconds = median(seconds),
          .by = rule)
    }) |>
    mutate(reps = reps, events = d)
  saveRDS(cost, path('cost'))
}

stage('Done')
