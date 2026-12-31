# test-propose-gate.R: proposals registered before they are tested, a gate
# on held-out tasks, and a sign-off that changes nothing.

gate_runs <- function(n_tasks = 72, new_rate = 1, ref_rate = 1, new_usd = 0.01, ref_usd = 0.02,
                      started = format(Sys.time() + 5, "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"),
                      prefix = "h") {
  set.seed(1)
  rows <- lapply(seq_len(n_tasks), function(i) {
    t <- sprintf("%s%02d", prefix, i)
    data.frame(arm = c("new", "reference"), task = t, cluster = paste0("c", (i - 1) %/% 2),
               seed = 1L, correct = c(i / n_tasks <= new_rate, i / n_tasks <= ref_rate),
               status = "passed", spent_usd = c(new_usd, ref_usd), started = started,
               stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}
prop <- function(...) {
  hr_propose("cheaper", hr_contrast("new", "reference", margin = 0.1),
             change = list(prompt = "short"), hypothesis = "Shorter prompts pass as often.",
             search_tasks = c("s01", "s02"), max_usd = 5, ...)
}

test_that("a proposal is hashed and time-stamped, and checks its arguments", {
  p <- prop()
  expect_s3_class(p, "hr_proposal")
  expect_match(p$hash, "^[0-9a-f]+$")
  expect_output(print(p), "new vs reference, margin 0.1")
  expect_error(hr_propose("x", list(), "c", "h", max_usd = 1), class = "gr_bad_setting")
  expect_error(hr_propose("x", hr_contrast("a", "b", 0.1), "c", "", max_usd = 1),
               class = "gr_bad_setting")
  expect_error(hr_propose("x", hr_contrast("a", "b", 0.1), "c", "h", max_usd = Inf),
               class = "gr_bad_setting")
})

test_that("a held-out experiment that holds up passes, and a sign-off records it", {
  p <- prop()
  g <- hr_gate(p, gate_runs(new_rate = 1, ref_rate = 1))
  expect_s3_class(g, "hr_gate")
  expect_identical(g$verdict, "pass")
  expect_identical(g$tasks, 72L)
  expect_identical(g$clusters, 36L)
  expect_equal(g$cost[["new"]], 0.01)
  expect_output(print(g), "PASS")
  s <- hr_signoff(g, by = "A. Person", note = "Read the runs.")
  expect_s3_class(s, "hr_signoff")
  expect_identical(s$gate_hash, g$hash)
  expect_identical(s$proposal_hash, p$hash)
  expect_error(hr_signoff(g, by = ""), class = "gr_bad_setting")
})

test_that("a worse or dearer arm fails, and a failed gate cannot be signed", {
  p <- prop()
  worse <- hr_gate(p, gate_runs(new_rate = 0.5, ref_rate = 1))
  expect_identical(worse$verdict, "fail")
  expect_match(worse$reasons[1], "lower end")
  expect_error(hr_signoff(worse, by = "A. Person"), class = "hr_gate_failed")
  dear <- hr_gate(p, gate_runs(new_usd = 0.04))
  expect_identical(dear$verdict, "fail")
  expect_match(dear$reasons, "did not cost less")
  tampered <- dear
  tampered$verdict <- "pass"
  expect_error(hr_signoff(tampered, by = "A. Person"), class = "hr_gate_changed")
})

test_that("the gate refuses what would make its verdict meaningless", {
  p <- prop()
  changed <- p
  changed$contrast$margin <- 0.5
  expect_error(hr_gate(changed, gate_runs()), class = "hr_proposal_changed")
  early <- gate_runs(started = "2000-01-01T00:00:00.000Z")
  expect_error(hr_gate(p, early), class = "hr_registration_after_scoring")
  reused <- gate_runs(prefix = "s")
  expect_error(hr_gate(p, reused), class = "hr_gate_not_heldout")
  costly <- gate_runs(new_usd = 1, ref_usd = 1)
  expect_error(hr_gate(p, costly), class = "hr_gate_over_budget")
  one_arm <- gate_runs()
  one_arm <- one_arm[one_arm$arm == "new", ]
  expect_error(hr_gate(p, one_arm), class = "gr_bad_setting")
})

# A real experiment of two hr_config() arms, so the gate has its manifest and
# arm hashes. `tasks` run offline.
rule_study <- function(rule = hr_signoff_rule("no-worse", by = "A. Person", max_margin = 0.1),
                       search_tasks = "s01", n = 40L, usd = c(new = 0.001, reference = 0.002), ref = hr_config("laptop"),
                       env = parent.frame()) {
  new <- do.call(hr_config, c(list("laptop"), ref$values[ref$given],
                              list(context.strategy = "clear_then_summary")))
  p <- hr_propose("summary", hr_contrast("new", "reference", margin = 0.1,
                                         cost_test = !anyNA(usd)),
                  change = list(context.strategy = "clear_then_summary"),
                  hypothesis = "As good.", search_tasks = search_tasks, max_usd = 5,
                  signoff_rule = rule)
  arms <- list(new = new, reference = ref)
  tasks <- stats::setNames(lapply(seq_len(n), function(i) list(q = i)), sprintf("h%02d", seq_len(n)))
  ex <- hr_experiment(arms, tasks, function(arm, task, seed, run_dir) {
    is_new <- identical(arm$values$context.strategy, "clear_then_summary")
    list(correct = TRUE, status = "passed",
         spent_usd = usd[[if (is_new) "new" else "reference"]])
  }, withr::local_tempdir(.local_envir = env), seeds = 1L)
  list(p = p, ex = ex, arms = arms, rule = rule)
}

test_that("a rule registered with the proposal signs a gate that checked everything", {
  s <- rule_study()
  g <- hr_gate(s$p, s$ex, arms = s$arms)
  expect_identical(g$verdict, "pass")
  so <- hr_signoff(g, rule = s$rule)
  expect_identical(so$decided_by, "rule")
  expect_identical(so$by, "no-worse")
  expect_match(so$reason, "A. Person")
  expect_output(print(so), "signed by the rule no-worse")
  expect_error(hr_signoff(g, by = "A. Person", rule = s$rule), "not both", class = "gr_bad_setting")
  # A person may still sign it, and the record then holds no change.
  expect_null(hr_signoff(g, by = "A. Person")[["change"]])

  withr::defer(hr_unregister_profile("signed"))
  hr_register_profile("signed", so, objective = "cost")
  row <- hr_profiles()[hr_profiles()$name == "signed", ]
  expect_identical(row$decided_by, "rule")
  expect_identical(row$settings, "context.strategy")
  expect_identical(row$quality_loss, 0)
  changed <- so
  changed$change <- list(context.strategy = "none")
  expect_error(hr_register_profile("x", changed), "changed after", class = "gr_bad_setting")
  expect_error(hr_register_profile("x", hr_signoff(g, by = "A. Person")), "made by a rule",
               class = "gr_bad_setting")
  # It may not take the place of what a person registered.
  hr_register_profile("signed", list(context.strategy = "clear_then_summary"), by = "A. Person")
  expect_error(hr_register_profile("signed", so), "may not", class = "gr_bad_setting")
})

test_that("a rule refuses what it cannot check, and a person may still sign", {
  refused <- function(g, rule, why) {
    expect_error(hr_signoff(g, rule = rule), why, class = "hr_signoff_rule_failed")
  }
  s <- rule_study()
  g <- hr_gate(s$p, s$ex, arms = s$arms)
  # Not the rule registered: a looser one made afterwards, or none registered.
  refused(g, hr_signoff_rule("no-worse", by = "A. Person", max_margin = 0.5), "not the rule registered")
  plain <- rule_study(rule = NULL)
  refused(hr_gate(plain$p, plain$ex, arms = plain$arms), s$rule, "not the rule registered")
  # The arms not given, a plain table of runs, or a lower confidence.
  refused(hr_gate(s$p, s$ex), s$rule, "not checked against the proposed change")
  bare <- as.data.frame(lapply(s$ex, identity), stringsAsFactors = FALSE)
  refused(hr_gate(s$p, bare, arms = s$arms), s$rule, "own list")
  refused(hr_gate(s$p, s$ex, arms = s$arms, conf = 0.9), s$rule, "confidence")
  # Spend that was not recorded.
  expect_warning(dear <- rule_study(usd = c(new = NA_real_, reference = NA_real_)), "what they cost")
  g_dear <- hr_gate(dear$p, dear$ex, arms = dear$arms)
  refused(g_dear, dear$rule, "what it cost")
  expect_s3_class(hr_signoff(g_dear, by = "A. Person"), "hr_signoff")
  # A cap that was off in the arms, though the runs do not say so.
  open <- rule_study(ref = hr_config("laptop", budget.max_steps = Inf))
  refused(hr_gate(open$p, open$ex, arms = open$arms), open$rule, "a cap was off")
  # Too few clusters for the rule.
  many <- rule_study(rule = hr_signoff_rule("big", by = "A. Person", max_margin = 0.1,
                                            min_clusters = 100))
  refused(hr_gate(many$p, many$ex, arms = many$arms), many$rule, "cluster")
})

test_that("a rule cannot be registered for what only a person may accept", {
  rule <- hr_signoff_rule("r", by = "A. Person")
  pr <- function(change = list(context.strategy = "clear_then_summary"), search = "s01",
                 margin = 0.05) {
    hr_propose("x", hr_contrast("a", "b", margin = margin), change = change, hypothesis = "h",
               search_tasks = search, max_usd = 1, signoff_rule = rule)
  }
  expect_s3_class(pr(), "hr_proposal")
  expect_error(pr(search = character(0)), "held-out", class = "gr_bad_setting")
  expect_error(pr(change = "rewrite the grader"), "needs a person", class = "gr_bad_setting")
  expect_error(pr(change = list(budget.max_usd = 100)), "may not change", class = "gr_bad_setting")
  expect_error(pr(change = list(verifier.kind = "x")), "may not change", class = "gr_bad_setting")
  expect_error(pr(margin = 0.2), "wider", class = "gr_bad_setting")
  expect_error(hr_signoff_rule("r", by = hr_decider("m", "model")), "Only a person",
               class = "gr_bad_setting")
  expect_error(hr_signoff_rule("r"), class = "gr_bad_setting")
  expect_error(hr_signoff_rule("r", by = "P", min_conf = 0.8), class = "gr_bad_setting")
  # A proposal without a rule keeps its record.
  expect_null(prop()$signoff_rule)
})

test_that("an errored run is kept, and a new folder under the same proposal answers it", {
  s <- rule_study()
  broken <- TRUE
  study <- function(dir) {
    hr_experiment(s$arms, stats::setNames(lapply(1:40, function(i) list(q = i)), sprintf("h%02d", 1:40)),
                  function(arm, task, seed, run_dir) {
                    if (broken && task$q <= 2) stop("no connection")
                    new <- identical(arm$values$context.strategy, "clear_then_summary")
                    list(correct = TRUE, status = "passed", spent_usd = if (new) 0.001 else 0.002)
                  }, dir, seeds = 1L)
  }
  first <- withr::local_tempdir()
  g <- hr_gate(s$p, study(first), arms = s$arms)
  expect_identical(g$verdict, "fail")
  expect_match(g$reasons, "4 run\\(s\\) .* does not repeat them: make the study again in a new folder",
               all = FALSE)
  broken <- FALSE
  # The same folder again repeats nothing.
  again <- study(first)
  expect_equal(nrow(again), 80L)
  expect_identical(sum(again$status == "error"), 4L)
  expect_identical(hr_gate(s$p, again, arms = s$arms)$verdict, "fail")
  # Left out or counted as wrong, a person may sign it and the rule may not.
  for (how in c("drop", "count_wrong")) {
    left <- hr_gate(s$p, again, arms = s$arms, errors = how)
    expect_identical(left$verdict, "pass")
    expect_error(hr_signoff(left, rule = s$rule), class = "hr_signoff_rule_failed")
    expect_identical(hr_signoff(left, by = "A. Person")$decided_by, "person")
  }
  whole <- hr_gate(s$p, study(withr::local_tempdir()), arms = s$arms)
  expect_identical(whole$verdict, "pass")
  expect_identical(hr_signoff(whole, rule = s$rule)$decided_by, "rule")
})

test_that("a proposal's change and the gate's arms take each name once", {
  propose <- function(change) {
    hr_propose("x", hr_contrast("a", "b", margin = 0.05), change = change, hypothesis = "h", max_usd = 1)
  }
  expect_error(propose(list(prompt = "a", prompt = "b")), "'prompt'", class = "gr_bad_setting")
  p <- propose(list(prompt = "a", other = "a"))
  expect_identical(p$change, list(prompt = "a", other = "a"))
  expect_error(harnessr:::improve_check_change(p, list(a = hr_config(), b = hr_config(), a = hr_config()),
                                               data.frame(arm = "a")), "'a'", class = "gr_bad_setting")
})

test_that("a 64-bit integer cost or start time is held against the budget and the registration as its value", {
  p <- hr_propose("cheaper", hr_contrast("new", "reference", margin = 0.1, cost_test = FALSE),
                  change = "shorter", hypothesis = "As good.", search_tasks = "s01", max_usd = 5)
  runs <- gate_runs(n_tasks = 40)
  runs$spent_usd <- as_int64(rep(1, 80))
  expect_error(hr_gate(p, runs), "spent 80 US dollars", class = "hr_gate_over_budget")
  runs$spent_usd <- as_int64(rep(c(1, 0), c(2, 78)))
  g <- hr_gate(p, runs)
  expect_equal(g$spent_usd, 2)
  runs$started <- as_int64(rep(1e9, 80))
  expect_error(hr_gate(p, runs), class = "hr_registration_after_scoring")
})

test_that("a printed proposal says its search tasks are those the change was found on", {
  p <- function(tasks) hr_propose("p", hr_contrast("new", "old", margin = 0.05), "a change", "it helps",
                                  search_tasks = tasks, max_usd = 1)
  expect_output(print(p(c("t1", "t2"))), "found on 2 search task(s), which its test may not use", fixed = TRUE)
  expect_output(print(p(character(0))), "no search tasks named", fixed = TRUE)
})
