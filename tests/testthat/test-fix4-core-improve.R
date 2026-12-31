# The gate's input checks, the planned size a rule needs, and what
# hr_findings(), hr_monitor() and hr_draft_patch() read.

fix4_prop <- function(margin = 0.1, change = "words", ...) {
  hr_propose("p", hr_contrast("new", "old", margin = margin, cost_test = FALSE), change = change,
             hypothesis = "h", search_tasks = "s1", max_usd = 1000, ...)
}
fix4_runs <- function(new, old, seeds = 1L, ...) {
  n <- length(new)
  one <- data.frame(arm = rep(c("new", "old"), each = n), task = rep(paste0("h", seq_len(n)), 2),
                    correct = c(new, old), spent_usd = 0.01, status = "passed",
                    stringsAsFactors = FALSE)
  do.call(rbind, lapply(seeds, function(s) cbind(one, seed = s, ...)))
}

test_that("a run given twice is refused, with a seed column to tell it by", {
  runs <- fix4_runs(rep(c(TRUE, TRUE, FALSE), 20), rep(TRUE, 60), seeds = 1:2)
  p <- fix4_prop()
  expect_identical(hr_gate(p, runs)$verdict, "fail")
  extra <- runs[runs$arm == "new" & runs$correct, ]
  expect_error(hr_gate(p, rbind(runs, extra[rep(seq_len(nrow(extra)), 12), ])), "960 run",
               class = "hr_gate_duplicate_runs")
  # Another arm's repeats are not the gate's business.
  other <- transform(runs[runs$arm == "old", ], arm = "third")
  expect_identical(hr_gate(p, rbind(runs, other, other))$estimate, hr_gate(p, runs)$estimate)
  # Without seeds, or with none recorded, several rows a task are its runs.
  plain <- runs[setdiff(names(runs), "seed")]
  expect_identical(hr_gate(p, plain)$tasks, 60L)
  runs$seed <- NA
  expect_identical(hr_gate(p, runs)$tasks, 60L)
})

test_that("a task in two clusters is refused, and a missing label is filled from its other runs", {
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  p <- fix4_prop()
  i <- as.integer(sub("h", "", runs$task))
  runs$cluster <- ifelse(runs$arm == "new", paste0("fine", i), paste0("coarse", i %% 4))
  expect_error(hr_gate(p, runs), "h1, h2", class = "hr_gate_cluster_conflict")
  expect_error(hr_gate(p, runs[rev(seq_len(nrow(runs))), ]), class = "hr_gate_cluster_conflict")
  runs$cluster <- factor(paste0("g", i %/% 2))
  whole <- hr_gate(p, runs)
  runs$cluster[runs$arm == "new"] <- NA
  expect_identical(hr_gate(p, runs)$clusters, whole$clusters)
})

test_that("the gate reads its columns by their exact names", {
  p <- fix4_prop()
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  runs$seed <- NULL
  base <- hr_gate(p, runs)
  later <- format(Sys.time() + 60, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  stamped <- hr_gate(p, transform(runs, started_upload = later))
  expect_false(stamped$registration_checked)
  expect_identical(stamped$runs_unstamped, 80L)
  expect_false(hr_signoff(stamped, by = "A. Person")$registration_checked)
  expect_identical(hr_gate(p, transform(runs, started_by = "me"))$verdict, "pass")
  expect_identical(hr_gate(p, transform(runs, cluster_size = 3))$clusters, base$clusters)
  expect_identical(hr_gate(p, transform(runs, seed_model = arm))$tasks, base$tasks)
})

test_that("count_wrong counts a stopped run as wrong even when it was scored as right", {
  p <- fix4_prop()
  runs <- fix4_runs(rep(TRUE, 60), rep(TRUE, 60))
  runs$status[1:30] <- rep(c("budget", "error"), 15)
  g <- hr_gate(p, runs, errors = "count_wrong")
  expect_equal(g$estimate, -0.5)
  expect_identical(g$verdict, "fail")
  # `capped` still decides for the runs a cap stopped.
  kept <- hr_gate(p, runs, errors = "count_wrong", capped = "as_scored")
  expect_equal(kept$estimate, -0.25)
})

test_that("the arms are not checked when a run carries no hash of its arm", {
  arms <- list(old = hr_config("laptop"),
               new = hr_config("laptop", context.strategy = "clear_then_summary"))
  p <- fix4_prop(change = list(context.strategy = "clear_then_summary"))
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  g <- hr_gate(p, runs, arms = arms)
  expect_false(g$change_checked)
  expect_true(any(grepl("80 of 80 run(s) carry no hash", g$notes, fixed = TRUE)))
  expect_false(hr_signoff(g, by = "A. Person")$change_checked)
  # A longer name is not the hash.
  expect_false(hr_gate(p, transform(runs, arm_hash_old = "x"), arms = arms)$change_checked)
  runs$arm_hash <- ifelse(runs$arm == "new", hr_config_hash(arms$new), hr_config_hash(arms$old))
  g <- hr_gate(p, runs, arms = arms)
  expect_true(g$change_checked)
  expect_false(any(grepl("no hash", g$notes)))
  runs$arm_hash[3] <- NA
  expect_false(hr_gate(p, runs, arms = arms)$change_checked)
})

# A design's proposal records its planned size; the same folder is then
# gated at `sizes`.
fix4_planned <- function(sizes, env = parent.frame()) {
  rule <- hr_signoff_rule("r", by = "A. Person", max_margin = 0.1)
  client <- hr_mock_client(function(messages, params) paste0(
    '{"hypothesis":"h","new":{"name":"new","settings":{"context.strategy":"clear_then_summary"}},',
    '"reference":{"name":"old","settings":{"context.strategy":"clear_tool_outputs"}},',
    '"margin":0.1,"rationale":"r"}'))
  sp <- hr_design_study(client, "Q?", list(context.strategy = list("clear_tool_outputs",
                                                                   "clear_then_summary")),
                        p_disc = 0.05, tasks_available = 500, run_usd = 0.01, max_usd = 5,
                        base = hr_config("laptop"), search_tasks = "s1", signoff_rule = rule)$spec
  dir <- withr::local_tempdir(.local_envir = env)
  gates <- lapply(sizes(sp$n_tasks), function(n) {
    tasks <- stats::setNames(lapply(seq_len(n), function(i) list(q = i)), sprintf("h%03d", seq_len(n)))
    ex <- do.call(hr_experiment, c(sp$experiment, list(
      tasks = tasks, dir = dir, runner = function(arm, task, seed, run_dir) {
        new <- identical(arm$values$context.strategy, "clear_then_summary")
        list(correct = TRUE, status = "passed", spent_usd = if (new) 0.001 else 0.002)
      })))
    hr_gate(sp$proposal, ex, arms = sp$experiment$arms)
  })
  list(gates = gates, rule = rule, n = sp$n_tasks, proposal = sp$proposal)
}

test_that("a rule signs only at the planned size, and a person is told", {
  s <- fix4_planned(function(n) c(n - 5L, n, n + 5L))
  expect_identical(s$proposal$n_tasks, s$n)
  expect_output(print(s$proposal), sprintf("planned on %d held-out task", s$n))
  for (g in s$gates[c(1, 3)]) {
    expect_identical(g$verdict, "pass")
    expect_true(any(grepl(sprintf("planned %d task(s) and this is %d", s$n, g$tasks), g$notes,
                          fixed = TRUE)))
    expect_error(hr_signoff(g, rule = s$rule), "planned", class = "hr_signoff_rule_failed")
    expect_identical(hr_signoff(g, by = "A. Person")$decided_by, "person")
  }
  at <- s$gates[[2]]
  expect_false(any(grepl("planned", at$notes)))
  expect_identical(hr_signoff(at, rule = s$rule)$decided_by, "rule")
  # The planned size is part of what was registered.
  moved <- s$proposal
  moved$n_tasks <- s$n + 5L
  expect_error(hr_gate(moved, fix4_runs(TRUE, TRUE)), class = "hr_proposal_changed")
  # A proposal without one keeps its record.
  expect_false("n_tasks" %in% names(fix4_prop()))
  # With a rule and no planned size, the gate says what it cannot show.
  bare <- fix4_prop(change = list(context.strategy = "clear_then_summary"), signoff_rule = s$rule)
  g <- hr_gate(bare, fix4_runs(rep(TRUE, 40), rep(TRUE, 40)))
  expect_true(any(grepl("records no planned number of tasks", g$notes)))
})

test_that("a study too small for its margin is not told to add tasks to it", {
  p <- fix4_prop()
  tied <- hr_gate(p, fix4_runs(rep(TRUE, 20), rep(TRUE, 20)))
  one <- hr_gate(p, fix4_runs(c(FALSE, rep(TRUE, 29)), rep(TRUE, 30)))
  expect_identical(c(tied$interval, one$interval), c("exact", "t, widened"))
  for (g in list(tied, one)) {
    expect_match(g$reasons[1], "register a new proposal and test it on new tasks", fixed = TRUE)
    expect_no_match(g$reasons[1], "more tasks are needed")
  }
})

test_that("findings read a cost by its label, and an unknown cost is not free", {
  runs <- data.frame(arm = "a", task = c("x", "y"), seed = 1L, correct = TRUE, status = "passed",
                     spent_usd = factor(c("0.75", "0.10")))
  tab <- hr_findings(runs)$arms
  expect_equal(c(tab$mean_usd, tab$total_usd), c(0.425, 0.85))
  runs$spent_usd <- NA_real_
  tab <- hr_findings(runs)$arms
  expect_identical(c(tab$mean_usd, tab$total_usd), c(NA_real_, NA_real_))
  # Negative and infinite are unknown, as they are to hr_experiment_metrics().
  runs <- rbind(runs, runs)
  runs$spent_usd <- c(2, -1, Inf, NA)
  f <- hr_findings(runs)
  expect_equal(c(f$arms$mean_usd, f$arms$total_usd), c(2, 2))
  expect_true(any(grepl("3 of 4 run(s) of arm a do not say what they cost", f$findings,
                        fixed = TRUE)))
})

test_that("findings over many tasks are the same as task by task", {
  set.seed(3)
  runs <- expand.grid(seed = 1:3, task = paste0("t", 30:1), arm = c("b", "a"),
                      stringsAsFactors = FALSE)
  runs$correct <- stats::runif(nrow(runs)) < 0.4
  runs$correct[7:9] <- NA
  f <- hr_findings(runs)
  got <- runs[!is.na(runs$correct), ]
  tab <- stats::aggregate(correct ~ task + arm, got, function(v) c(length(v), sum(v)))
  mixed <- tab[tab$correct[, 2] > 0 & tab$correct[, 2] < tab$correct[, 1], ]
  expect_setequal(paste(f$unstable$arm, f$unstable$task, f$unstable$runs, f$unstable$passed),
                  paste(mixed$arm, mixed$task, mixed$correct[, 1], mixed$correct[, 2]))
  expect_identical(f$unstable$task[f$unstable$arm == "a"],
                   intersect(unique(got$task), f$unstable$task[f$unstable$arm == "a"]))
  expect_setequal(f$all_failed, setdiff(got$task, got$task[got$correct]))
})

test_that("the monitor takes a negative cost as unknown", {
  runs <- data.frame(passed = TRUE, spent_usd = rep(c(0.1, 0.11), 20))
  runs$spent_usd[21:38] <- -1
  expect_warning(m <- hr_monitor(runs, window = 20), "18 negative", class = "gr_warning")
  expect_false("usd_per_run" %in% m$drifted)
  expect_equal(m$table$recent[m$table$metric == "usd_per_run"], 0.105)
})

test_that("a patch keeps the executable bit of the file it changes", {
  skip_if_not(nzchar(Sys.which("git")), "needs git")
  skip_on_os("windows")
  repo <- withr::local_tempdir()
  f <- file.path(repo, "run.sh")
  writeLines(c("#!/bin/sh", "echo a"), f)
  Sys.chmod(f, "0755")
  new <- list("run.sh" = "#!/bin/sh\necho b\n", "new.sh" = "echo c\n")
  patch <- hr_draft_patch(new, repo, withr::local_tempdir(), "x", why = "w")
  expect_false(any(grepl("^(old|new) mode", readLines(patch))))
  expect_true("new file mode 100644" %in% readLines(patch))
  expect_identical(system2("git", c("-C", shQuote(repo), "apply", shQuote(patch))), 0L)
  expect_identical(readLines(f), c("#!/bin/sh", "echo b"))
  expect_identical(format(file.mode(f)), "755")
  # A file that cannot be written to is still drafted.
  Sys.chmod(f, "0555")
  expect_true(file.exists(hr_draft_patch(list("run.sh" = "x\n"), repo, withr::local_tempdir(), "y",
                                         why = "w")))
})

test_that("the note on capped runs says what the gate did with them", {
  p <- fix4_prop()
  runs <- fix4_runs(rep(TRUE, 60), rep(TRUE, 60))
  runs$status[1:10] <- "budget"
  said <- function(...) grepl("scored on what they had done", paste(hr_gate(p, runs, ...)$notes, collapse = " "))
  expect_true(said(capped = "as_scored"))
  expect_false(said(capped = "wrong"))
  expect_false(said(capped = "drop"))
  expect_false(said(errors = "count_wrong"))
  expect_false(said())
})

test_that("hr_report() reads a cost held as a factor by its value", {
  d <- expand.grid(item = paste0("t", 1:12), run = 1:2, arm = c("a", "b"), stringsAsFactors = FALSE)
  d$cluster <- d$item
  d$failure_kind <- NA_character_
  d$correct <- rep(c(TRUE, FALSE, TRUE), length.out = nrow(d))
  d$usd <- ifelse(d$arm == "a", 0.5, 0.25)
  said <- function(x) utils::capture.output(print(suppressWarnings(hr_report(x, B = 100))))
  plain <- said(d)
  d$usd <- factor(d$usd)
  expect_match(paste(plain, collapse = " "), "0.5", fixed = TRUE)
  expect_identical(said(d), plain)
})

test_that("tasks lost to an error are not taken for another study size", {
  rule <- hr_signoff_rule("r", by = "A. Person", max_margin = 0.1)
  p <- fix4_prop(signoff_rule = rule, change = list(context.strategy = "clear_then_summary"))
  p$n_tasks <- 40L
  p$hash <- harnessr:::proposal_hash(p)
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  runs$status[3:4] <- "error"
  g <- hr_gate(p, runs)
  expect_match(g$notes, "planned 40 task\\(s\\) and 2 of them were left out", all = FALSE)
  expect_false(any(grepl("second look", g$notes)))
  expect_error(hr_signoff(g, rule = rule), class = "hr_gate_failed")
  left <- hr_gate(p, runs, errors = "drop")
  expect_error(hr_signoff(left, rule = rule), "38 task\\(s\\) and the proposal planned 40",
               class = "hr_signoff_rule_failed")
  # Fewer tasks than planned were given at all: that is another size.
  few <- hr_gate(p, runs[!runs$task %in% c("h3", "h4"), ])
  expect_match(few$notes, "planned 40 task\\(s\\) and this is 38", all = FALSE)
  # Run again, the study is the planned one.
  runs$status <- "passed"
  expect_false(any(grepl("planned", hr_gate(p, runs)$notes)))
})

test_that("the gate compares the proposed change as the arm holds it, not as it prints", {
  check <- function(change, new, old = hr_config("laptop")) {
    runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
    runs$arm_hash <- ifelse(runs$arm == "new", hr_config_hash(new), hr_config_hash(old))
    hr_gate(fix4_prop(change = change), runs, arms = list(new = new, old = old))$change_checked
  }
  # The value as a person writes it, which hr_config() resolves.
  for (change in list(list(tools.output_tokens = 1e5), list(tools.output_tokens = 100000L),
                      list(context.max_tokens = "window"), list(context.max_tokens = Inf),
                      list(budget.max_usd = 1 / 3),
                      list(controller.rules = list(bugfix = "p1", docs = "p2")),
                      list(controller.rules = c(bugfix = "p1", docs = "p2")))) {
    expect_true(check(change, do.call(hr_config, c(list("laptop"), change))), info = names(change))
  }
  # Values that print alike and are not the same.
  differs <- function(change, ...) {
    expect_error(check(change, hr_config("laptop", ...)), names(change),
                 class = "hr_gate_change_differs")
  }
  differs(list(controller.rules = list(bugfix = "p1")), controller.rules = list(feature = "p1"))
  differs(list(budget.max_usd = 2), budget.max_usd = 2.00000001)
  # What hr_config() does not take is still told as a difference.
  differs(list(tools.output_tokens = "many"), tools.output_tokens = 1000)
  differs(list(no.such = 1))
  # The arm's other settings are not part of the question.
  expect_error(check(list(repair.rounds = 1), hr_config("laptop", repair.rounds = 1, budget.max_usd = 1)),
               "budget.max_usd", class = "hr_gate_change_differs")
})

test_that("a seed or a task id held as a double is the same as one held as an integer", {
  p <- fix4_prop()
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40), seeds = 100000L)
  attr(runs, "manifest") <- list(tasks = as.list(paste0("h", 1:40)), seeds = list(100000L))
  whole <- hr_gate(p, runs)
  expect_identical(whole$runs_not_started, 0L)
  runs$seed <- as.numeric(runs$seed)
  g <- hr_gate(p, runs)
  expect_identical(g$runs_not_started, 0L)
  expect_identical(g$verdict, "pass")
  attr(runs, "manifest")$seeds <- list(100000)
  expect_identical(hr_gate(p, runs)$runs_not_started, 0L)
  # The seeds of the runs and of those not started are counted once each.
  left <- data.frame(arm = "new", task = "h1", seed = 100000L)
  meant <- harnessr:::improve_meant(structure(runs, manifest = NULL, not_started = left), c("new", "old"))
  expect_identical(harnessr:::improve_seeds(runs, meant), 1L)
  # A task id that is a number: the search task is found among the runs.
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  runs$task <- as.numeric(sub("h", "", runs$task)) * 100000
  p <- hr_propose("p", hr_contrast("new", "old", margin = 0.1), change = "words", hypothesis = "h",
                  search_tasks = "100000", max_usd = 1000)
  expect_error(hr_gate(p, runs), "100000", class = "hr_gate_not_heldout")
})

test_that("the budget holds every arm of the experiment, and the record is of the two arms", {
  p <- hr_propose("p", hr_contrast("new", "old", margin = 0.1, cost_test = FALSE), change = "words",
                  hypothesis = "h", search_tasks = "s1", max_usd = 5)
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  other <- runs[runs$arm == "old", ]
  other$arm <- "third"
  two <- hr_gate(p, runs)
  expect_false("spent_usd_all" %in% names(two))
  other$spent_usd <- 100
  expect_error(hr_gate(p, rbind(runs, other)), "over all its arms", class = "hr_gate_over_budget")
  other$spent_usd <- 0.1
  g <- hr_gate(p, rbind(runs, other))
  expect_equal(g$spent_usd_all, 4.8)
  same <- setdiff(names(two), c("decided_at", "hash"))
  expect_identical(unclass(g)[same], unclass(two)[same])
  # A run of another arm with no known cost leaves the budget unchecked.
  other$spent_usd[1:3] <- NA
  g <- hr_gate(p, rbind(runs, other))
  expect_false(g$budget_checked)
  expect_identical(g$spend_unknown, 0L)
  expect_match(g$notes, "3 of 40 run\\(s\\) of the other arms do not say what they cost", all = FALSE)
  other$spent_usd[1] <- Inf
  expect_error(hr_gate(p, rbind(runs, other)), class = "hr_gate_over_budget")
})

test_that("a capped run counted as wrong without a score leaves the coverage unchecked", {
  p <- fix4_prop(margin = 0.3)
  runs <- fix4_runs(rep(TRUE, 40), rep(TRUE, 40))
  runs$status[1] <- "budget"
  scored <- hr_gate(p, runs, capped = "wrong")
  expect_true(scored$coverage_checked)
  runs$correct[1] <- NA
  g <- hr_gate(p, runs, capped = "wrong")
  expect_false(g$coverage_checked)
  expect_identical(g$verdict, "pass")
  expect_identical(g$runs_unscored, 0L)
  expect_identical(c(g$estimate, g$lower), c(scored$estimate, scored$lower))
  expect_output(print(hr_signoff(g, by = "A. Person")), "counted as wrong, runs that were not scored")
})
