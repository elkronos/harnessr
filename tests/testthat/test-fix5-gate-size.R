# test-fix5-gate-size.R: blank clusters, the planned number of seeds, and a
# study sized for the rule that is to sign it. Offline: every reply is
# scripted and every runner is a function.

fix5_design <- function(rule = NULL, margin = 0.1, p_disc = 0.05, ...) {
  client <- hr_mock_client(function(messages, params) sprintf(paste0(
    '{"hypothesis":"h","new":{"name":"new","settings":{"context.strategy":"clear_then_summary"}},',
    '"reference":{"name":"old","settings":{"context.strategy":"clear_tool_outputs"}},',
    '"margin":%s,"rationale":"r"}'), format(margin)))
  hr_design_study(client, "Q?", list(context.strategy = list("clear_tool_outputs",
                                                             "clear_then_summary")),
                  p_disc = p_disc, tasks_available = 1000, run_usd = 0.01, max_usd = 50,
                  base = hr_config("laptop"), search_tasks = "s1", signoff_rule = rule, ...)
}

fix5_run <- function(sp, seeds = sp$experiment$seeds, n = sp$n_tasks,
                     dir = withr::local_tempdir(.local_envir = env), env = parent.frame()) {
  a <- sp$experiment
  a$seeds <- seeds
  tasks <- stats::setNames(lapply(seq_len(n), function(i) list(q = i)), sprintf("h%03d", seq_len(n)))
  do.call(hr_experiment, c(a, list(
    tasks = tasks, dir = dir, runner = function(arm, task, seed, run_dir) {
      new <- identical(arm$values$context.strategy, "clear_then_summary")
      list(correct = TRUE, status = "passed", spent_usd = if (new) 0.001 else 0.002)
    })))
}

fix5_rule <- function(...) hr_signoff_rule("r", by = "A. Person", max_margin = 0.3, ...)

test_that("a blank cluster label counts as missing", {
  p <- hr_propose("n", hr_contrast("new", "old", margin = 0.1), change = "words",
                  hypothesis = "h", search_tasks = "s1", max_usd = 5)
  runs <- expand.grid(arm = c("new", "old"), task = sprintf("h%02d", 1:40), seed = 1:2,
                      stringsAsFactors = FALSE)
  runs$correct <- TRUE
  runs$spent_usd <- 0.01
  gate <- function(blank) {
    runs$cluster <- ifelse(runs$task %in% c("h01", "h02"), "docA", blank)
    hr_gate(p, runs)
  }
  want <- gate(NA)
  expect_identical(want$clusters, 39L)
  for (blank in c("", " ", "\t")) {
    g <- gate(blank)
    expect_identical(g$clusters, 39L)
    expect_identical(c(g$lower, g$upper, g$verdict), c(want$lower, want$upper, want$verdict))
  }
  # Blank on one run and named on another is one label, as with NA.
  runs$cluster <- ifelse(runs$task == "h01" & runs$seed == 1, "docA", "")
  expect_identical(hr_gate(p, runs)$clusters, 40L)
  # A real label still counts, and two of them are still an error.
  runs$cluster <- rep(c("a", "b"), each = 2, length.out = nrow(runs))
  expect_identical(hr_gate(p, runs)$clusters, 2L)
  runs$cluster <- as.character(runs$seed)
  expect_error(hr_gate(p, runs), class = "hr_gate_cluster_conflict")
})

test_that("a rule signs at the planned number of seeds and at no other", {
  rule <- fix5_rule()
  sp <- fix5_design(rule, seeds = 2)$spec
  expect_identical(sp$proposal$seeds, 2L)
  expect_output(print(sp$proposal), "held-out task(s), 2 seed(s) each", fixed = TRUE)
  dir <- withr::local_tempdir()
  for (k in 1:3) {
    # The same folder, gated again as seeds are added.
    g <- hr_gate(sp$proposal, fix5_run(sp, seq_len(k), dir = dir), arms = sp$experiment$arms)
    expect_identical(g$verdict, "pass")
    expect_identical(c(g$seeds, g$planned_seeds), c(k, 2L))
    note <- any(grepl(sprintf("planned 2 seed(s) a task and this is %d", k), g$notes, fixed = TRUE))
    if (k == 2L) {
      expect_false(note)
      expect_identical(hr_signoff(g, rule = rule)$decided_by, "rule")
    } else {
      expect_true(note)
      expect_error(hr_signoff(g, rule = rule),
                   sprintf("%d seed\\(s\\) a task and the proposal planned 2", k),
                   class = "hr_signoff_rule_failed")
    }
    expect_identical(hr_signoff(g, by = "A. Person")$decided_by, "person")
  }
  # The seeds are part of what was registered.
  moved <- sp$proposal
  moved$seeds <- 3L
  expect_error(hr_gate(moved, dir), class = "hr_proposal_changed")
})

test_that("a proposal that records no seeds works as before", {
  rule <- fix5_rule()
  sp <- fix5_design(rule)$spec
  # As a design registered it before seeds were recorded.
  old <- sp$proposal
  old$seeds <- NULL
  old$hash <- harnessr:::proposal_hash(old)
  g <- hr_gate(old, fix5_run(sp, 1:3), arms = sp$experiment$arms)
  expect_false(any(c("seeds", "planned_seeds") %in% names(g)))
  expect_false(any(grepl("seed(s) a task", g$notes, fixed = TRUE)))
  expect_identical(hr_signoff(g, rule = rule)$decided_by, "rule")
  # A hand-written proposal has the fields it had, and a fixed one its hash.
  p <- hr_propose("n", hr_contrast("new", "old", margin = 0.1), change = "words",
                  hypothesis = "h", max_usd = 5)
  expect_false(any(c("n_tasks", "seeds") %in% names(p)))
  p$registered_at <- "2026-01-01T00:00:00.000Z"
  expect_identical(harnessr:::proposal_hash(p),
                   "d92af08e58379c04464b08c645c87d1e373697efaf6df40b8cb3bb9e600f7320")
})

test_that("runs with no seed column are counted by the row", {
  sp <- fix5_design()$spec
  runs <- data.frame(arm = rep(c("new", "old"), each = sp$n_tasks),
                     task = rep(sprintf("h%03d", seq_len(sp$n_tasks)), 2),
                     correct = TRUE, spent_usd = 0.001)
  expect_identical(hr_gate(sp$proposal, runs)$seeds, 1L)
  twice <- hr_gate(sp$proposal, rbind(runs, runs))
  expect_identical(twice$seeds, 2L)
  expect_match(twice$notes, "planned 1 seed\\(s\\) a task and this is 2", all = FALSE)
})

test_that("a design with a rule is sized so that the rule can sign it", {
  small <- fix5_design(margin = 0.2)
  expect_lt(small$n_tasks, 30L)
  rule <- fix5_rule()
  d <- fix5_design(rule, margin = 0.2)
  expect_identical(d$n_tasks, 30L)
  expect_identical(d$set_by, "rule")
  expect_gte(d$power, 0.8)
  expect_output(print(d), "Size set by the fewest clusters the sign-off rule asks for")
  g <- hr_gate(d$spec$proposal, fix5_run(d$spec), arms = d$spec$experiment$arms)
  expect_identical(hr_signoff(g, rule = rule)$decided_by, "rule")
  expect_identical(fix5_design(fix5_rule(min_clusters = 100))$n_tasks, 100L)

  strict <- fix5_rule(min_conf = 0.99)
  s <- fix5_design(strict, p_disc = 0.02)
  expect_gt(s$n_tasks, fix5_design(p_disc = 0.02)$n_tasks)
  expect_match(s$note, "give hr_gate() conf = 0.99", fixed = TRUE)
  g <- hr_gate(s$spec$proposal, fix5_run(s$spec), conf = 0.99, arms = s$spec$experiment$arms)
  expect_identical(hr_signoff(g, rule = strict)$decided_by, "rule")
})

test_that("a size the rule set is not called the closed form", {
  # Too many tasks for the exact power to be computed.
  size <- harnessr:::design_size(0.1, 0.9, 0.8, "gate", min_tasks = 1e6)
  expect_identical(size$n_tasks, 1000000L)
  expect_identical(size$set_by, "rule")
  expect_true(is.na(size$power))
  expect_match(size$note, "the size is the fewest clusters the rule asks for", fixed = TRUE)
})

test_that("a rule that is already met moves nothing", {
  for (case in list(c(0.1, 0.05), c(0.1, 0.15), c(0.05, 0.05), c(0.05, 0.2))) {
    a <- fix5_design(margin = case[1], p_disc = case[2])
    b <- fix5_design(fix5_rule(), margin = case[1], p_disc = case[2])
    expect_gte(a$n_tasks, 30L)
    a$spec <- b$spec <- NULL
    expect_identical(b, a)
  }
})

test_that("the closed form is kept, and says when the rule cannot sign it", {
  d <- fix5_design(fix5_rule(), p_disc = 0.02, size_by = "formula")
  expect_identical(d$n_tasks, 18L)
  expect_false(d$runnable)
  expect_null(d$spec)
  expect_match(d$why, "the sign-off rule asks for 30 clusters and it has 18 tasks", all = FALSE)
  expect_true(fix5_design(p_disc = 0.02, size_by = "formula")$runnable)
  expect_error(fix5_design(list(min_conf = 0.95)), "hr_signoff_rule", class = "gr_bad_setting")
})
