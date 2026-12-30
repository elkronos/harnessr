# test-fix-gates.R: fixes to the two gates. hr_gate(): the check that runs
# were made after the proposal was registered (stamps of different precision,
# stamps that cannot be read, runs with no stamp) and the decision when the
# difference does not vary between tasks, or varies in very few of them.
# hr_gate_threshold(): the bound at a threshold with no error among clustered
# items, where the sequence of tests starts, and items all in one cluster.

fg_prop <- function(margin = 0.1) {
  hr_propose("fix-gates", hr_contrast("new", "ref", margin = margin),
             change = list(x = 1), hypothesis = "As good.", max_usd = 50)
}
fg_runs <- function(n = 40, started = NULL, new = TRUE, ref = TRUE) {
  d <- data.frame(arm = rep(c("new", "ref"), n), task = rep(sprintf("h%03d", seq_len(n)), each = 2),
                  spent_usd = rep(c(0.01, 0.02), n), stringsAsFactors = FALSE)
  d$correct <- as.vector(rbind(rep_len(new, n), rep_len(ref, n)))
  if (!is.null(started)) d$started <- started
  d
}
# A proposal as if registered at `at` (a UTC time with milliseconds), with a
# hash that matches, so no test waits on or reads the clock.
fg_registered <- function(at, margin = 0.1) {
  p <- unclass(fg_prop(margin))
  p$registered_at <- at
  p$hash <- harnessr:::proposal_hash(p)
  structure(p, class = "hr_proposal")
}
fg_cal <- function(p, correct, cluster) {
  g <- data.frame(score = rep(c(0.9, 0.1), 10), correct = rep(c(TRUE, FALSE), 10),
                  answerable = rep(c(TRUE, FALSE), c(15, 5)))
  key <- list(served_model = "m", version = "1", task = "qa", format = "pdf",
              prompt_hash = "abc", effort = NA, module = "x")
  cal <- hr_calibrate_signal("demo", g, key, method = "none", seed = 1, B = 0)
  cal$data <- data.frame(item_id = as.character(seq_along(p)), cluster = as.character(cluster),
                         score = p, correct = correct, answerable = TRUE,
                         half = "calibration", p = p, stringsAsFactors = FALSE)
  cal$grid <- 0.5
  cal
}

# ---- finding 60: stamps of different precision ---------------------------------

test_that("a run stamped to the second, in the second the proposal was registered, is accepted", {
  p <- fg_registered("2026-12-14T10:00:00.183Z")
  # hr_experiment() writes whole seconds in local time: 10 ms later is still
  # second 00, which parses as 183 ms before the registration.
  expect_identical(hr_gate(p, fg_runs(started = "2026-12-14T04:00:00-0600"))$verdict, "pass")
  expect_identical(hr_gate(p, fg_runs(started = "2026-12-14T10:00:00Z"))$verdict, "pass")
  expect_true(hr_gate(p, fg_runs(started = "2026-12-14T10:00:00Z"))$registration_checked)
  # The second before is refused, at either precision.
  expect_error(hr_gate(p, fg_runs(started = "2026-12-14T03:59:59-0600")),
               class = "hr_registration_after_scoring")
  # A stamp with a fraction is compared exactly.
  expect_error(hr_gate(p, fg_runs(started = "2026-12-14T10:00:00.100Z")),
               class = "hr_registration_after_scoring")
  expect_identical(hr_gate(p, fg_runs(started = "2026-12-14T10:00:00.200Z"))$verdict, "pass")
  # One early run among later ones is enough to refuse.
  mixed <- c("2026-12-14T09:59:59Z", rep("2026-12-14T10:00:05Z", 79))
  expect_error(hr_gate(p, fg_runs(started = mixed)), class = "hr_registration_after_scoring")
})

# ---- finding 63: the registration check fails closed -----------------------------

test_that("a start time that cannot be read is refused, not skipped", {
  p <- fg_registered("2026-12-14T10:00:00.183Z")
  expect_error(hr_gate(p, fg_runs(started = "2020-01-01 10:00")),
               class = "hr_gate_started_unreadable")
  expect_error(hr_gate(p, fg_runs(started = "last Tuesday")), class = "hr_gate_started_unreadable")
  expect_error(hr_gate(p, fg_runs(started = TRUE)), class = "hr_gate_started_unreadable")
  one_bad <- c("soon", rep("2026-12-14T10:00:05Z", 79))
  expect_error(hr_gate(p, fg_runs(started = one_bad)), class = "hr_gate_started_unreadable")
})

test_that("a numeric start time is read as seconds since 1970", {
  p <- fg_registered("2026-12-14T10:00:00.183Z")
  reg <- as.numeric(as.POSIXct("2026-12-14 10:00:00", tz = "UTC"))
  expect_error(hr_gate(p, fg_runs(started = 1577836800)), class = "hr_registration_after_scoring")
  expect_error(hr_gate(p, fg_runs(started = reg + 0.1)), class = "hr_registration_after_scoring")
  expect_identical(hr_gate(p, fg_runs(started = reg + 60))$verdict, "pass")
  early <- as.POSIXct("2020-01-01 10:00:00", tz = "UTC")
  expect_error(hr_gate(p, fg_runs(started = early)), class = "hr_registration_after_scoring")
  expect_equal(as.numeric(harnessr:::improve_parse_time(1577836800)), 1577836800)
})

test_that("runs with no start time are decided, and the gate and the signature say so", {
  p <- fg_registered("2026-12-14T10:00:00.183Z")
  none <- hr_gate(p, fg_runs())
  expect_false(none$registration_checked)
  expect_identical(none$runs_unstamped, 80L)
  expect_match(none$notes, "80 of 80 run\\(s\\) carry no start time", all = FALSE)
  expect_output(print(none), "note: 80 of 80")
  s <- hr_signoff(none, by = "A. Person")
  expect_false(s$registration_checked)
  expect_output(print(s), "could not check")

  some <- hr_gate(p, fg_runs(started = c(NA, "", rep("2026-12-14T10:00:05Z", 78))))
  expect_false(some$registration_checked)
  expect_identical(some$runs_unstamped, 2L)

  all_stamped <- hr_gate(p, fg_runs(started = "2026-12-14T10:00:05Z"))
  expect_true(all_stamped$registration_checked)
  expect_identical(all_stamped$runs_unstamped, 0L)
  expect_false(any(grepl("start time", all_stamped$notes)))
  s <- hr_signoff(all_stamped, by = "A. Person")
  expect_true(s$registration_checked)
  expect_false(any(grepl("could not check", capture.output(print(s)))))
})

# ---- runs that do not say what they cost -------------------------------------------

test_that("a run of unknown cost is not counted as free in silence", {
  noc <- function(margin = 0.1, max_usd = 50) {
    hr_propose("fix-gates", hr_contrast("new", "ref", margin = margin, cost_test = FALSE),
               change = list(x = 1), hypothesis = "As good.", max_usd = max_usd)
  }
  known <- hr_gate(noc(), fg_runs())
  expect_true(known$budget_checked)
  expect_identical(known$spend_unknown, 0L)
  expect_false(any(grepl("what they cost", known$notes)))
  expect_true(hr_signoff(known, by = "A. Person")$budget_checked)
  expect_false(any(grepl("budget", capture.output(print(hr_signoff(known, by = "A. Person"))))))

  # One NA, NaN or negative spend: each is unknown, by the rule hr_experiment() uses.
  for (bad in list(NA_real_, NaN, -1)) {
    runs <- fg_runs()
    runs$spent_usd[2] <- bad
    g <- hr_gate(noc(), runs)
    expect_false(g$budget_checked)
    expect_identical(g$spend_unknown, 1L)
    expect_match(g$notes, "1 of 80 run\\(s\\) do not say what they cost", all = FALSE)
    expect_identical(g$verdict, "pass")
    # The known spend only: 40 * 0.01 + 39 * 0.02. A negative spend does not lower it.
    expect_equal(g$spent_usd, 40 * 0.01 + 39 * 0.02)
    expect_equal(unname(g$cost), c(0.01, 0.02))
  }
  expect_output(print(g), "note: 1 of 80 run\\(s\\) do not say what they cost")
  s <- hr_signoff(g, by = "A. Person")
  expect_false(s$budget_checked)
  expect_output(print(s), "could not check the proposal's budget")

  # An infinite spend is not unknown: it is refused as over the budget, as before.
  inf <- fg_runs()
  inf$spent_usd[2] <- Inf
  expect_error(hr_gate(noc(), inf), class = "hr_gate_over_budget")
  expect_error(hr_gate(fg_prop(), inf), class = "hr_gate_over_budget")
  # Minus infinity is a negative spend: unknown.
  inf$spent_usd[2] <- -Inf
  expect_identical(hr_gate(noc(), inf)$spend_unknown, 1L)

  # A factor is read by its labels, not its level codes: 40 runs at 1000 and
  # 40 at 2000 are over any budget here, and small labels sum as written.
  fac <- fg_runs()
  fac$spent_usd <- factor(rep(c("1000", "2000"), 40))
  expect_error(hr_gate(noc(), fac), class = "hr_gate_over_budget")
  fac$spent_usd <- factor(rep(c("0.01", "0.02"), 40))
  g <- hr_gate(noc(), fac)
  expect_true(g$budget_checked)
  expect_equal(g$spent_usd, 40 * 0.01 + 40 * 0.02)
  expect_equal(harnessr:::exp_spend(factor(c("1000", "x")))$usd, c(1000, 0))
  # A factor of labels that are not numbers, a logical and a list column
  # say nothing about cost.
  lab <- fg_runs()
  lab$spent_usd <- factor(rep(c("low", "high"), 40))
  lgl <- fg_runs()
  lgl$spent_usd <- TRUE
  lst <- fg_runs()
  lst$spent_usd <- I(c(list(NULL), as.list(rep(0.01, 79))))
  for (runs in list(lab, lgl, lst)) {
    g <- hr_gate(noc(), runs)
    expect_false(g$budget_checked)
    expect_identical(g$spend_unknown, 80L)
    expect_equal(g$spent_usd, 0)
  }

  # A negative spend does not make room under the budget: 79 runs at 1 are
  # over a budget of 50 whatever the 80th claims.
  over <- fg_runs()
  over$spent_usd <- 1
  over$spent_usd[1] <- -40
  expect_error(hr_gate(noc(), over), class = "hr_gate_over_budget")
  # The known spend alone over the budget is refused, with unknown runs or not.
  over$spent_usd[1] <- NA
  expect_error(hr_gate(noc(), over), class = "hr_gate_over_budget")

  # Every spend unknown, and a table with no spent_usd column.
  all_na <- fg_runs()
  all_na$spent_usd <- NA_real_
  none <- fg_runs()
  none$spent_usd <- NULL
  txt <- fg_runs()
  txt$spent_usd <- "unknown"
  for (runs in list(all_na, none, txt)) {
    g <- hr_gate(noc(), runs)
    expect_false(g$budget_checked)
    expect_identical(g$spend_unknown, 80L)
    expect_equal(g$spent_usd, 0)
    expect_true(all(is.na(g$cost)))
    expect_false(any(is.nan(g$cost)))
    expect_identical(g$verdict, "pass")
  }
  # The fields are part of what the signature covers.
  tampered <- g
  tampered$budget_checked <- TRUE
  expect_error(hr_signoff(tampered, by = "A. Person"), class = "hr_gate_changed")
})

test_that("with a cost test, an arm with a run of unknown cost fails the gate", {
  expect_identical(hr_gate(fg_prop(), fg_runs())$verdict, "pass")
  for (bad in list(NA_real_, -1)) {
    for (row in 1:2) {
      runs <- fg_runs()
      runs$spent_usd[row] <- bad
      g <- hr_gate(fg_prop(), runs)
      expect_identical(g$verdict, "fail")
      expect_identical(g$reasons, "the cost per run is not known for every run")
      expect_false(g$budget_checked)
      expect_error(hr_signoff(g, by = "A. Person"), class = "hr_gate_failed")
    }
  }
  # The case that passed before: nearly every reference run of unknown cost,
  # and the one known cost above the new arm's.
  runs <- fg_runs()
  runs$spent_usd[runs$arm == "ref"][-1] <- NA
  g <- hr_gate(fg_prop(), runs)
  expect_identical(g$verdict, "fail")
  expect_identical(g$spend_unknown, 39L)
  # Every spend unknown: one reason, the one that says why.
  runs$spent_usd <- NA_real_
  g <- hr_gate(fg_prop(), runs)
  expect_identical(g$reasons, "the cost per run is not known for every run")
  # A known dearer arm with an unknown run gets both reasons.
  runs <- fg_runs()
  runs$spent_usd[runs$arm == "new"] <- 0.05
  runs$spent_usd[2] <- NA
  g <- hr_gate(fg_prop(), runs)
  expect_identical(g$reasons, c("the cost per run is not known for every run",
                                "the new arm did not cost less per run"))
  # A run of another arm with no cost does not touch the contrast. What the
  # experiment spent is then not known, so its budget was not checked.
  other <- rbind(fg_runs(), data.frame(arm = "third", task = "h001", spent_usd = NA, correct = TRUE))
  g <- hr_gate(fg_prop(), other)
  expect_identical(g$verdict, "pass")
  expect_identical(g$spend_unknown, 0L)
  expect_false(g$budget_checked)
})

test_that("a signature on a gate result with no budget_checked says the budget was not checked", {
  g <- unclass(hr_gate(fg_prop(), fg_runs()))
  g$budget_checked <- NULL
  g$hash <- NULL
  g$hash <- harnessr:::hr_hash(g)
  s <- hr_signoff(structure(g, class = "hr_gate"), by = "A. Person")
  expect_false(s$budget_checked)
})

# ---- finding 61: no variation between tasks ---------------------------------------

test_that("two tasks with no variation do not pass a small margin", {
  g <- hr_gate(fg_prop(0.01), fg_runs(2))
  expect_identical(g$verdict, "fail")
  expect_identical(g$interval, "exact")
  # 1 - 0.025^(1/2), the Clopper-Pearson bound at 0 of 2.
  expect_equal(g$lower, -(1 - 0.025^(1 / 2)), tolerance = 1e-12)
  expect_equal(g$upper, 1 - 0.025^(1 / 2), tolerance = 1e-12)
  expect_match(g$reasons, "does not vary between clusters, and 2 cluster\\(s\\) are too few")
  expect_match(g$notes, "exact bound on 2 cluster", all = FALSE)
  expect_error(hr_signoff(g, by = "A. Person"), class = "hr_gate_failed")
})

test_that("with no variation the exact bound decides, by the number of clusters", {
  # Margin 0.10 at conf 0.95: 1 - 0.025^(1/C) < 0.10 from C = 36.
  expect_identical(hr_gate(fg_prop(0.1), fg_runs(35))$verdict, "fail")
  ok <- hr_gate(fg_prop(0.1), fg_runs(36))
  expect_identical(ok$verdict, "pass")
  expect_equal(ok$lower, -(1 - 0.025^(1 / 36)), tolerance = 1e-12)
  expect_output(print(ok), "note: the difference does not vary")
  # Clusters count, not tasks: 40 tasks in 20 clusters are 20 units.
  cl <- fg_runs(40)
  cl$cluster <- rep(sprintf("c%02d", 1:20), each = 4)
  g <- hr_gate(fg_prop(0.1), cl)
  expect_identical(g$verdict, "fail")
  expect_equal(g$lower, -(1 - 0.025^(1 / 20)), tolerance = 1e-12)
  # A looser confidence level needs fewer clusters.
  expect_identical(hr_gate(fg_prop(0.1), fg_runs(35), conf = 0.9)$verdict, "pass")
  # The new arm worse on every task by the same amount: the bound is -1.
  worse <- hr_gate(fg_prop(0.1), fg_runs(40, new = FALSE))
  expect_identical(worse$verdict, "fail")
  expect_equal(c(worse$estimate, worse$lower), c(-1, -1))
  # Better on every task: no cluster is worse, so the same bound on C.
  better <- hr_gate(fg_prop(0.1), fg_runs(40, ref = FALSE))
  expect_equal(better$lower, -(1 - 0.025^(1 / 40)), tolerance = 1e-12)
  expect_equal(better$upper, 1)
})

test_that("with variation the t interval is used as before", {
  runs <- fg_runs(40, new = rep(c(TRUE, TRUE, TRUE, FALSE), 10), ref = rep(c(TRUE, FALSE), 20))
  g <- hr_gate(fg_prop(0.1), runs)
  d <- rep(c(0, 1, 0, 0), 10)
  se <- sqrt(sum((d - mean(d))^2) / 40^2 * 40 / 39)
  expect_identical(g$interval, "t")
  expect_equal(g$lower, mean(d) - stats::qt(0.975, 39) * se, tolerance = 1e-12)
  expect_false(any(grepl("exact bound", g$notes)))
})

test_that("a t interval resting on very few clusters that differ is no narrower than the exact bound", {
  # Margin 0.10, conf 0.95. 31 tasks, the new arm worse on one: the t
  # interval alone gave lower = -0.0981 and passed, where 35 tasks all tied
  # fail. The floor is 1 - 0.025^(1/31) = 0.1122, so lower = -1/31 - 0.1122.
  one_loss <- hr_gate(fg_prop(0.1), fg_runs(31, new = c(FALSE, rep(TRUE, 30))))
  expect_identical(one_loss$interval, "t, widened")
  expect_equal(one_loss$lower, -1 / 31 - (1 - 0.025^(1 / 31)), tolerance = 1e-12)
  expect_equal(one_loss$upper, -1 / 31 + (1 - 0.025^(1 / 31)), tolerance = 1e-12)
  expect_identical(one_loss$verdict, "fail")
  expect_match(one_loss$reasons, "no narrower than the exact bound for no variation on 31 cluster")
  expect_match(one_loss$notes, "so its half-width is that bound, 0.1122", all = FALSE)
  expect_output(print(one_loss), "note: the t interval is narrower than the exact bound")
  expect_identical(hr_gate(fg_prop(0.1), fg_runs(34, new = c(FALSE, rep(TRUE, 33))))$verdict, "fail")
  # 13 tasks, 12 tied and the new arm better on one: +1/13 - (1 - 0.025^(1/13)).
  one_win <- hr_gate(fg_prop(0.1), fg_runs(13, ref = c(FALSE, rep(TRUE, 12))))
  expect_identical(one_win$interval, "t, widened")
  expect_equal(one_win$lower, 1 / 13 - (1 - 0.025^(1 / 13)), tolerance = 1e-12)
  expect_identical(one_win$verdict, "fail")
  # Worse data never passes where better data on the same tasks fails: 36
  # tied pass, 36 with one task worse fail, 36 with one better pass.
  expect_identical(hr_gate(fg_prop(0.1), fg_runs(36))$verdict, "pass")
  expect_identical(hr_gate(fg_prop(0.1), fg_runs(36, new = c(FALSE, rep(TRUE, 35))))$verdict, "fail")
  expect_identical(hr_gate(fg_prop(0.1), fg_runs(36, ref = c(FALSE, rep(TRUE, 35))))$verdict, "pass")
  # The ends stay within -1 and 1.
  tiny <- hr_gate(fg_prop(0.1), fg_runs(2, new = c(FALSE, TRUE)))
  expect_equal(c(tiny$lower, tiny$upper), c(-1, 1))
  # An ordinary result is untouched: 20 tasks, 10 wins, t interval as computed by hand.
  d <- rep(c(1, 0), 10)
  g <- hr_gate(fg_prop(0.1), fg_runs(20, ref = rep(c(FALSE, TRUE), 10)))
  expect_identical(g$interval, "t")
  expect_equal(g$lower, 0.5 - stats::qt(0.975, 19) * sqrt(sum((d - 0.5)^2) / 20^2 * 20 / 19),
               tolerance = 1e-12)
  expect_false(any(grepl("narrower", g$notes)))
})

test_that("min_width = \"none\" keeps the plain t interval, and the gate says so", {
  runs <- fg_runs(31, new = c(FALSE, rep(TRUE, 30)))
  d <- c(-1, rep(0, 30))
  g <- hr_gate(fg_prop(0.1), runs, min_width = "none")
  expect_identical(g$min_width, "none")
  expect_identical(g$interval, "t")
  expect_equal(g$lower, mean(d) - stats::qt(0.975, 30) * sqrt(sum((d - mean(d))^2) / 31^2 * 31 / 30),
               tolerance = 1e-12)
  expect_identical(g$verdict, "pass")
  expect_match(g$notes, "min_width = \"none\" it was not widened", all = FALSE)
  expect_identical(hr_gate(fg_prop(0.1), runs)$min_width, "exact")
  # No variation still takes the exact bound: the option is about the t interval only.
  tied <- hr_gate(fg_prop(0.01), fg_runs(2), min_width = "none")
  expect_identical(c(tied$interval, tied$verdict), c("exact", "fail"))
  expect_error(hr_gate(fg_prop(0.1), runs, min_width = "wide"))
})

test_that("the floor also binds on differences smaller than one task, from several seeds", {
  # 20 tasks, 2 seeds each: 4 tasks at -0.5, 4 at +0.5, 12 tied. Estimate 0,
  # se = sqrt(2 / 400 * 20 / 19), t half-width 0.1518; the floor on 20
  # clusters is 1 - 0.025^(1/20) = 0.1684. Margin 0.16 lies between them.
  runs <- data.frame(arm = rep(c("new", "ref"), each = 40),
                     task = rep(rep(sprintf("h%02d", 1:20), each = 2), 2),
                     spent_usd = 0.01, stringsAsFactors = FALSE)
  runs$correct <- c(rep(c(TRUE, FALSE), 4), rep(TRUE, 32),
                    rep(TRUE, 8), rep(c(TRUE, FALSE), 4), rep(TRUE, 24))
  p <- hr_propose("seeds", hr_contrast("new", "ref", margin = 0.16, cost_test = FALSE),
                  change = list(x = 1), hypothesis = "As good.", max_usd = 5)
  g <- hr_gate(p, runs)
  expect_equal(g$estimate, 0)
  expect_identical(g$interval, "t, widened")
  expect_equal(g$lower, -(1 - 0.025^(1 / 20)), tolerance = 1e-12)
  expect_identical(g$verdict, "fail")
  plain <- hr_gate(p, runs, min_width = "none")
  expect_equal(plain$lower, -stats::qt(0.975, 19) * sqrt(2 / 400 * 20 / 19), tolerance = 1e-12)
  expect_identical(plain$verdict, "pass")
})

# ---- finding 62: no error among clustered items ------------------------------------

test_that("with no error among clustered items the bound counts clusters", {
  # 300 items at p = 0.9, none wrong, in 10 documents of 30. alpha = 0.10,
  # delta = 0.05: n_min = 29. On items, ucb = 1 - 0.05^(1/300) = 0.00994.
  # On the 10 documents, ucb = 1 - 0.05^(1/10) = 0.2589, above alpha.
  cal <- fg_cal(rep(0.9, 300), rep(TRUE, 300), rep(1:10, each = 30))
  out <- hr_gate_threshold(cal, "stop", alpha = 0.10)
  g <- out$gate
  expect_identical(g$status, "none passed")
  expect_identical(g$zero_errors, "clusters")
  expect_equal(g$path$clusters, 10)
  expect_equal(g$path$deff, 30)
  expect_equal(g$path$ucb, 1 - 0.05^(1 / 10), tolerance = 1e-10)
  expect_identical(out$status, "advisory")
  expect_match(out$reasons, "no error among 300 items in 10 clusters", all = FALSE)

  # 30 documents of 10: 30 >= n_min, ucb = 1 - 0.05^(1/30) = 0.0950.
  many <- hr_gate_threshold(fg_cal(rep(0.9, 300), rep(TRUE, 300), rep(1:30, each = 10)),
                            "stop", alpha = 0.10)$gate
  expect_identical(many$status, "passed")
  expect_equal(many$ucb, 1 - 0.05^(1 / 30), tolerance = 1e-10)
  expect_equal(many$n_eff, 30)

  # Every item its own cluster: the Clopper-Pearson bound on items, unchanged.
  solo <- hr_gate_threshold(fg_cal(rep(0.9, 300), rep(TRUE, 300), 1:300), "stop", alpha = 0.10)
  expect_identical(solo$gate$status, "passed")
  expect_equal(solo$gate$deff, 1)
  expect_equal(solo$gate$ucb, 1 - 0.05^(1 / 300), tolerance = 1e-10)
  expect_false(any(grepl("^gate: ", solo$notes)))
})

test_that("zero_errors = \"items\" keeps the bound on items, and the record notes it", {
  cal <- fg_cal(rep(0.9, 300), rep(TRUE, 300), rep(1:10, each = 30))
  out <- hr_gate_threshold(cal, "stop", alpha = 0.10, zero_errors = "items")
  expect_identical(out$gate$status, "passed")
  expect_identical(out$gate$zero_errors, "items")
  expect_equal(out$gate$deff, 1)
  expect_equal(out$gate$ucb, 1 - 0.05^(1 / 300), tolerance = 1e-10)
  expect_match(out$notes, "no error among 300 items in 10 clusters", all = FALSE)
  # Gating again with the default drops the note with the pass.
  again <- hr_gate_threshold(out, "stop", alpha = 0.10)
  expect_identical(again$gate$status, "none passed")
  expect_false(any(grepl("zero_errors", again$notes)))
  expect_error(hr_gate_threshold(cal, "stop", alpha = 0.10, zero_errors = "docs"))
})

test_that("the miss-rate bound counts clusters too when no wrong item is acted on", {
  # 60 wrong items at p = 0.2, in 6 documents of 10, and 60 right ones at
  # 0.9. At t = 0.5 none of the wrong items is acted on: k = 0 of n = 60.
  p <- rep(c(0.2, 0.9), each = 60)
  correct <- rep(c(FALSE, TRUE), each = 60)
  cal <- fg_cal(p, correct, c(rep(1:6, each = 10), 101:160))
  g <- hr_gate_threshold(cal, "exclude", "miss_rate", alpha = 0.2)$gate
  expect_equal(c(g$path$n, g$path$k, g$path$clusters), c(60, 0, 6))
  expect_equal(g$path$ucb, 1 - 0.05^(1 / 6), tolerance = 1e-10)
  expect_identical(g$status, "none passed")
})

test_that("a threshold that passes on items all in one cluster keeps the record advisory", {
  cal <- fg_cal(rep(0.9, 300), rep(TRUE, 300), "c")
  cal$reasons <- character(0)
  out <- hr_gate_threshold(cal, "stop", alpha = 0.10)
  expect_identical(out$gate$status, "passed")
  expect_equal(out$gate$deff, 1)
  expect_match(out$reasons, "^gate: the 300 items behind the threshold are in one cluster",
               all = FALSE)
  expect_identical(out$status, "advisory")
  expect_false(any(grepl("one cluster", out$notes)))
  # With errors too: one cluster gives no spread to measure at any k.
  some <- fg_cal(rep(0.9, 300), rep(c(FALSE, TRUE), c(5, 295)), "c")
  some$reasons <- character(0)
  some <- hr_gate_threshold(some, "stop", alpha = 0.10)
  expect_identical(some$gate$status, "passed")
  expect_identical(some$status, "advisory")
  # The person who chose zero_errors = "items" gets a note, and the record gates.
  items <- hr_gate_threshold(cal, "stop", alpha = 0.10, zero_errors = "items")
  expect_match(items$notes, "300 items behind the threshold are in one cluster", all = FALSE)
  expect_identical(items$status, "gating")
  # The same items, each its own cluster (the default with no cluster column), gate.
  solo <- fg_cal(rep(0.9, 300), rep(TRUE, 300), 1:300)
  solo$reasons <- character(0)
  expect_identical(hr_gate_threshold(solo, "stop", alpha = 0.10)$status, "gating")
  # Gating again replaces the reason, it does not pile up.
  again <- hr_gate_threshold(out, "stop", alpha = 0.10)
  expect_identical(sum(grepl("one cluster", again$reasons)), 1L)
})

test_that("the sequence starts at a threshold with enough clusters when one exists", {
  # alpha = 0.10, delta = 0.05: n_min = 29. At t = 0.9: 40 items in 4
  # documents, none wrong, so a bound on clusters is 1 - 0.05^(1/4) = 0.527
  # and cannot pass. At t = 0.5: 340 items in 34 documents, none wrong,
  # ucb = 1 - 0.05^(1/34) = 0.0843.
  p <- c(rep(0.95, 40), rep(0.6, 300))
  cl <- c(rep(1:4, each = 10), rep(5:34, each = 10))
  cal <- fg_cal(p, rep(TRUE, 340), cl)
  cal$grid <- c(0.9, 0.5)
  cal$reasons <- character(0)
  out <- hr_gate_threshold(cal, "stop", alpha = 0.10)
  g <- out$gate
  expect_identical(g$status, "passed")
  expect_equal(g$threshold, 0.5)
  expect_equal(g$path$clusters, c(4, 34))
  expect_equal(g$path$tested, c(FALSE, TRUE))
  expect_equal(g$ucb, 1 - 0.05^(1 / 34), tolerance = 1e-10)
  expect_identical(out$status, "gating")
  # The start does not look at the labels: with errors at the loose
  # threshold it is tested first all the same, and fails on its own bound.
  bad <- fg_cal(p, c(rep(TRUE, 40), rep(c(FALSE, TRUE), c(60, 240))), cl)
  bad$grid <- c(0.9, 0.5)
  gb <- hr_gate_threshold(bad, "stop", alpha = 0.10)$gate
  expect_equal(gb$path$tested, c(FALSE, TRUE))
  expect_identical(gb$status, "none passed")
  # zero_errors = "items" starts on items, as before.
  gi <- hr_gate_threshold(cal, "stop", alpha = 0.10, zero_errors = "items")$gate
  expect_equal(gi$path$tested, c(TRUE, TRUE))
  expect_equal(gi$threshold, 0.5)
  # No threshold with n_min clusters: the start falls back to items, and the
  # reason says clusters are too few.
  few <- fg_cal(p, rep(TRUE, 340), c(rep(1:4, each = 10), rep(5:14, each = 30)))
  few$grid <- c(0.9, 0.5)
  few <- hr_gate_threshold(few, "stop", alpha = 0.10)
  expect_equal(few$gate$path$tested, c(TRUE, FALSE))
  expect_identical(few$gate$status, "none passed")
  expect_match(few$reasons, "no error among 40 items in 4 clusters", all = FALSE)
  # The miss rate has the same units at every threshold: its start is unchanged.
  mr <- fg_cal(c(rep(0.2, 60), rep(0.9, 60)), rep(c(FALSE, TRUE), each = 60),
               c(rep(1:6, each = 10), 101:160))
  mr$grid <- c(0.95, 0.5)
  expect_equal(hr_gate_threshold(mr, "exclude", "miss_rate", alpha = 0.2)$gate$path$tested,
               c(TRUE, FALSE))
})

test_that("the design effect helper counts clusters only at k = 0", {
  deff <- harnessr:::gate_deff
  expect_equal(deff(c(0, 0, 0), c(10, 20, 30)), 20)
  expect_equal(deff(c(0, 0, 0), c(10, 20, 30), "items"), 1)
  expect_equal(deff(c(0, 0, 0), c(1, 1, 1)), 1)
  expect_equal(deff(0, 60), 1)
  # With errors the estimate is as before, whatever `zero` says.
  expect_equal(deff(c(6, 6, rep(0, 8)), rep(20, 10)), 796 / 141, tolerance = 1e-12)
  expect_equal(deff(c(6, 6, rep(0, 8)), rep(20, 10), "items"), 796 / 141, tolerance = 1e-12)
})
