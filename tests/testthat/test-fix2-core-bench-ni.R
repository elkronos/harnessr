# test-fix2-core-bench-ni.R: designs for arms that mostly agree. The closed
# form of hr_mdd() and hr_n_needed() is held to the bound the report gives
# when no item is discordant, and hr_design_study() sizes a study by the
# gate's own rule. Offline: every reply is scripted.

fix2_design <- function(margin, p_disc, ...) {
  client <- hr_mock_client(function(messages, params) {
    jsonlite::toJSON(list(hypothesis = "A short prompt passes as often.",
                          new = list(name = "short", settings = list(prompt = "short")),
                          reference = list(name = "long", settings = list(prompt = "long")),
                          margin = margin, rationale = "Cost."), auto_unbox = TRUE)
  })
  hr_design_study(client, "Is a short prompt enough?", list(prompt = list("short", "long")),
                  p_disc = p_disc, tasks_available = 1e5, run_usd = 0.01, max_usd = 1e5, ...)
}

# One experiment with equal arms: each task discordant with chance p_disc.
fix2_runs <- function(n, p_disc) {
  disc <- stats::runif(n) < p_disc
  side <- stats::runif(n) < 0.5
  data.frame(arm = rep(c("short", "long"), each = n), task = rep(paste0("t", seq_len(n)), 2),
             correct = c(ifelse(disc, side, TRUE), ifelse(disc, !side, TRUE)), spent_usd = 0.01)
}

fix2_proposal <- function(margin) {
  hr_propose("short", hr_contrast("short", "long", margin = margin, cost_test = FALSE),
             change = list(prompt = "short"), hypothesis = "h", max_usd = 1e6)
}

test_that("hr_mdd() is held to the report's bound when no discordant item is likely", {
  d <- hr_mdd(18, p_disc = 0.02)
  # The bound hr_report() gives 18 items with none discordant.
  bound <- -harnessr:::paired_items_interval(0, 0, 18, 17, 0.025)[["lower"]]
  expect_equal(d$floor, bound)
  expect_gt(d$floor, 0.19)
  expect_equal(d$mdd, bound)
  expect_identical(d$set_by, "floor")
  expect_equal(d$p_none, 0.98^18)
  expect_equal(d$expected_discordant, 0.36)
  expect_match(d$note, "fewer than 5")
  expect_lt(d$mdd_formula, 0.10)
  expect_gt(hr_mdd(34, p_disc = 0.04)$mdd, 0.10)
  expect_output(print(d), "no discordant item")
  expect_output(print(d), "Note: ")
})

test_that("zero_floor = FALSE gives the closed form of hr_mdd(), as before", {
  old <- hr_mdd(18, p_disc = 0.02, zero_floor = FALSE)
  expect_equal(old$mdd, old$mdd_formula)
  expect_equal(old$mdd, (old$t_alpha + old$t_power) * sqrt(0.02 / 18))
  expect_identical(old$set_by, "formula")
  expect_error(hr_mdd(18, p_disc = 0.02, zero_floor = NA), class = "gr_bad_setting")
  expect_error(hr_n_needed(0.1, p_disc = 0.02, zero_floor = "yes"), class = "gr_bad_setting")
})

test_that("a design where some item is nearly always discordant keeps its MDD", {
  d <- hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2)
  expect_identical(d$set_by, "formula")
  expect_equal(d$mdd, d$mdd_formula)
  expect_identical(d$note, "")
  expect_equal(d$mdd, hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2, zero_floor = FALSE)$mdd)
  # A wide floor does not bind when a run with no discordant item is rare.
  few <- hr_mdd(20, p_disc = 0.5)
  expect_gt(few$mdd, few$floor)
  expect_identical(few$set_by, "formula")
})

test_that("hr_n_needed() asks for the items the bound for no discordant item needs", {
  n <- hr_n_needed(0.10, p_disc = 0.02)
  expect_identical(n$set_by, "floor")
  expect_lt(n$n_formula, 18)
  expect_gt(n$n_items, 36)
  expect_lt(n$n_items, 39)
  items <- ceiling(n$n_items)
  # At that size a run with no discordant item passes the margin, and one
  # item fewer does not.
  expect_gt(harnessr:::paired_items_interval(0, 0, items, items - 1, 0.025)[["lower"]], -0.10)
  expect_lt(harnessr:::paired_items_interval(0, 0, items - 2, items - 3, 0.025)[["lower"]], -0.10)
  # The design it returns registers: the MDD at that size is within delta.
  expect_lte(hr_mdd(items, p_disc = 0.02)$mdd, 0.10)
  expect_match(n$note, "fewer than 5")
  expect_output(print(n), "no discordant item")
  old <- hr_n_needed(0.10, p_disc = 0.02, zero_floor = FALSE)
  expect_equal(old$n_items, old$n_formula)
  expect_equal(old$n_items, n$n_formula)
})

test_that("hr_n_needed() is unchanged where the closed form already asks for more", {
  a <- hr_n_needed(0.08, m = 6, icc = 0.2, p_disc = 0.2, n_contrasts = 9)
  b <- hr_n_needed(0.08, m = 6, icc = 0.2, p_disc = 0.2, n_contrasts = 9, zero_floor = FALSE)
  expect_identical(a$set_by, "formula")
  expect_equal(a$n_items, b$n_items)
  expect_identical(a$note, "")
  # The floor never asks for more items than make a run with no discordant
  # item rarer than 1 - power.
  c1 <- hr_n_needed(0.02, p_disc = 0.9, true_diff = -0.019)
  expect_identical(c1$set_by, "formula")
  d1 <- hr_n_needed(0.3, p_disc = 0.6)
  expect_lte(d1$n_items, max(d1$n_formula, d1$n_none) + 1e-9)
})

test_that("a confirmatory margin the design cannot pass with no discordant item is refused", {
  ref <- hr_reference(paste0("q", 1:18), labels = rep("yes", 18),
                      cluster = paste0("doc", 1:18), split = "test")
  design <- hr_mdd(18, p_disc = 0.02)
  expect_error(hr_register_contrasts(ref, hr_contrast("short", "long", margin = 0.10), design),
               "no item is discordant", class = "hr_margin_below_mdd")
  # A design computed without the floor is held to it all the same.
  loose <- hr_mdd(18, p_disc = 0.02, zero_floor = FALSE)
  expect_lt(loose$mdd, 0.10)
  expect_error(hr_register_contrasts(ref, hr_contrast("short", "long", margin = 0.10), loose),
               class = "hr_margin_below_mdd")
  reg <- hr_register_contrasts(ref, list(
    hr_contrast("short", "long", margin = 0.20),
    hr_contrast("skim", "long", margin = 0.10, confirmatory = FALSE)), loose)
  expect_true(reg$mdd$zero_floor)
  expect_identical(reg$mdd$set_by, "floor")
  expect_equal(reg$contrasts$mdd_design, rep(design$mdd, 2))
})

test_that("gate_power() is the chance hr_gate() passes equal arms", {
  set.seed(11)
  for (case in list(c(18, 0.10, 0.02), c(34, 0.10, 0.04), c(46, 0.10, 0.04), c(81, 0.10, 0.10))) {
    n <- case[1]; margin <- case[2]; pd <- case[3]
    p <- fix2_proposal(margin)
    reps <- 400
    sims <- replicate(reps, {
      runs <- fix2_runs(n, pd)
      c(hr_gate(p, runs)$verdict == "pass", hr_gate(p, runs, min_width = "none")$verdict == "pass")
    })
    for (k in 1:2) {
      exact <- harnessr:::gate_power(n, pd, margin, min_width = c("exact", "none")[k])
      # Within four standard errors of the simulated share.
      expect_lt(abs(mean(sims[k, ]) - exact), 4 * sqrt(exact * (1 - exact) / reps) + 0.01)
    }
  }
  expect_true(is.na(harnessr:::gate_power(5e7, 0.5, 0.001)))
})

test_that("hr_design_study() sizes arms that mostly agree by the gate's rule", {
  d <- fix2_design(0.10, 0.02)
  expect_identical(d$n_formula, 18L)
  expect_identical(d$n_floor, 36L)
  expect_gte(d$n_tasks, 36L)
  expect_gte(d$power, 0.8)
  expect_identical(d$power_target, 0.8)
  expect_true(d$set_by %in% c("floor", "power"))
  expect_match(d$note, "fewer than 5")
  expect_identical(d$runs, d$n_tasks * 2L)
  expect_output(print(d), "Size set by")
  expect_output(print(d), "Note: ")
  # hr_gate() passes equal arms at that size about as often as promised.
  set.seed(3)
  p <- fix2_proposal(0.10)
  pass <- mean(replicate(300, hr_gate(p, fix2_runs(d$n_tasks, 0.02))$verdict == "pass"))
  expect_gt(pass, 0.72)
  for (case in list(c(0.10, 0.04), c(0.05, 0.02), c(0.05, 0.05), c(0.10, 0.10))) {
    e <- fix2_design(case[1], case[2])
    expect_gte(e$power, 0.8)
    expect_gte(e$n_tasks, max(e$n_formula, e$n_floor))
    # One step fewer would not reach the power asked for.
    if (e$set_by == "power") {
      expect_lt(harnessr:::gate_power(e$n_tasks - 1L, case[2], case[1]), 0.8)
    }
  }
  expect_identical(fix2_design(0.05, 0.02)$n_floor, 72L)
})

test_that("size_by = \"formula\" keeps the earlier sizing and reports the gate's power", {
  old <- fix2_design(0.10, 0.02, size_by = "formula")
  expect_identical(old$n_tasks, 18L)
  expect_identical(old$n_tasks,
                   as.integer(ceiling(hr_n_needed(0.10, p_disc = 0.02, zero_floor = FALSE)$n_items)))
  expect_identical(old$set_by, "formula")
  expect_lt(old$power, 0.05)
  expect_match(old$note, "below the 0.8 asked for")
  expect_true(old$runnable)
  expect_error(fix2_design(0.10, 0.02, size_by = "guess"))
  expect_error(fix2_design(0.10, 0.02, power = 1), class = "gr_bad_setting")
})

test_that("a higher power asks for more tasks, and a large design is unchanged", {
  a <- fix2_design(0.10, 0.04)
  b <- fix2_design(0.10, 0.04, power = 0.95)
  expect_gt(b$n_tasks, a$n_tasks)
  expect_gte(b$power, 0.95)
  big <- fix2_design(0.10, 0.30)
  expect_identical(big$n_tasks, big$n_formula)
  expect_identical(big$set_by, "formula")
  expect_identical(big$note, "")
  expect_identical(big$n_tasks, fix2_design(0.10, 0.30, size_by = "formula")$n_tasks)
})

test_that("a margin too small to size fails at once, before any enumeration", {
  t1 <- system.time(
    expect_error(harnessr:::design_size(1e-6, 0.5, 0.8, "gate"), class = "gr_bad_setting"))
  expect_lt(t1[["elapsed"]], 1)
  t2 <- system.time(expect_identical(harnessr:::gate_power(4e12, 0.5, 1e-6), NA_real_))
  expect_lt(t2[["elapsed"]], 1)
  t3 <- system.time(expect_identical(harnessr:::gate_power(4e8, 0.5, 1e-4), NA_real_))
  expect_lt(t3[["elapsed"]], 1)
  t4 <- system.time(
    expect_error(harnessr:::design_size(1e-7, 0.5, 0.8, "formula"), class = "gr_bad_setting"))
  expect_lt(t4[["elapsed"]], 1)
  expect_error(harnessr:::design_size(1e-12, 0.5, 0.8, "gate"), class = "gr_bad_setting")
  # A design that can be enumerated is not refused by the early check.
  expect_false(is.na(harnessr:::gate_power(5889, 0.30, 0.02)))
  expect_false(is.na(harnessr:::gate_power(20000, 0.30, 0.02)))
})
