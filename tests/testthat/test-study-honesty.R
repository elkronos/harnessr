# test-study-honesty.R: a study runs what its arms say and reports what the
# caps did. Covers a runner's `model` or `sandbox` standing in for an arm's
# own, the model and caps on each record, and capped runs, caps off, the
# missing held-out check and the proposed change in the report, the findings,
# the gate and the sign-off. Offline.

skip_unless_agent <- function() {
  skip_if(!nzchar(Sys.which("git")), "git is not installed")
}

honest_task <- function() {
  ag_task(harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n")), "Look at f.", id = "t1")
}

test_that("a runner's model never replaces an arm's own", {
  skip_unless_agent()
  local_registries()
  hr_register_model("mock-b", context_window = 100000, max_output = 4000)
  done <- hr_mock_client(function(m, p) "Done.")
  arms <- list(a = hr_config("automated"), b = hr_config("automated", model.actor = "mock-b"))
  d <- withr::local_tempdir()
  err <- expect_error(
    hr_experiment(arms, list(t1 = honest_task()), ag_experiment_runner(done, model = "mock-model"),
                  file.path(d, "x"), seeds = 1L), class = "ag_arm_overridden")
  expect_match(conditionMessage(err), "b set model.actor", fixed = TRUE)
  expect_false(dir.exists(file.path(d, "x")))
  # Called on its own, the runner refuses too.
  expect_error(ag_experiment_runner(done, model = "mock-model")(arms$b, honest_task(), 1L, d),
               class = "ag_arm_overridden")
  # Without `model`, each arm is asked of its own model, and the record says so.
  arms$a <- hr_config("automated", model.actor = "mock-model")
  ex <- hr_experiment(arms, list(t1 = honest_task()), ag_experiment_runner(done),
                      file.path(d, "y"), seeds = 1L)
  expect_identical(ex$model[match(c("a", "b"), ex$arm)], c("mock-model", "mock-b"))
})

test_that("a runner's sandbox may stand in for a shared one, not for a tested one", {
  chk <- harnessr:::ag_check_arms
  one <- hr_config("laptop", safety.sandbox = "container")
  two <- hr_config("laptop", safety.sandbox = "copy")
  expect_null(chk(list(a = one, b = one), sandbox = "copy"))
  expect_error(chk(list(a = one, b = two), sandbox = "copy"), class = "ag_arm_overridden")
  expect_null(chk(list(a = one, b = two)))
})

test_that("a run's record names the caps that were off", {
  skip_unless_agent()
  cfg <- hr_config("automated", budget.max_steps = Inf)
  run <- ag_experiment_runner(hr_mock_client(function(m, p) "Done."), model = "mock-model")
  rec <- run(cfg, honest_task(), 1L, withr::local_tempdir())
  expect_match(rec$caps_off, "budget.max_steps", fixed = TRUE)
  expect_false(rec$usd_cap_unenforced)
  expect_true(is.na(run(hr_config("automated"), honest_task(), 1L,
                        withr::local_tempdir())$caps_off))
})

capped_runs <- function(n = 40L) {
  t <- sprintf("h%02d", seq_len(n))
  one <- function(arm) data.frame(arm = arm, arm_hash = arm, task = t, cluster = t, seed = 1L,
                                  correct = TRUE, status = "passed", spent_usd = 0.01,
                                  cap_hit = NA_character_, caps_off = NA_character_,
                                  usd_cap_unenforced = FALSE,
                                  started = format(Sys.time() + 5, "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"),
                                  stringsAsFactors = FALSE)
  out <- rbind(one("new"), one("reference"))
  out$spent_usd[out$arm == "reference"] <- 0.02
  out
}

test_that("capped runs and caps off are counted per arm, and scores stay", {
  d <- capped_runs()
  plain <- harnessr:::exp_caps(d)
  expect_identical(plain$capped, c(0L, 0L))
  expect_null(harnessr:::exp_caps_notes(plain))
  d$status[1:2] <- "budget"
  d$cap_hit[1:2] <- c("max_usd", "max_steps")
  d$correct[1:2] <- FALSE
  d$caps_off[41:43] <- "budget.max_steps;budget.max_usd"
  d$usd_cap_unenforced[41] <- TRUE
  caps <- harnessr:::exp_caps(d)
  expect_identical(caps$capped, c(2L, 0L))
  expect_identical(caps$capped_by, c("max_steps, max_usd", ""))
  expect_identical(caps$caps_off_runs, c(0L, 3L))
  expect_identical(caps$caps_off, c("", "budget.max_steps, budget.max_usd"))
  f <- hr_findings(d)
  expect_identical(f$caps, caps)
  expect_match(paste(f$findings, collapse = " "), "3 of 40 run(s) had no limit", fixed = TRUE)
  expect_identical(f$arms$pass_rate, c(38 / 40, 1))
})

test_that("an experiment report says what the caps did", {
  runner <- function(arm, task, seed, run_dir) {
    hit <- arm$cap && task$n == 1
    list(correct = !hit, status = if (hit) "budget" else "passed", spent_usd = 0.01,
         cap_hit = if (hit) "max_steps" else NA)
  }
  ex <- hr_experiment(list(ref = list(cap = FALSE), tight = list(cap = TRUE)),
                      list(a = list(n = 1), b = list(n = 2), c = list(n = 3)), runner,
                      withr::local_tempdir(), seeds = 1:2)
  r <- suppressWarnings(hr_experiment_report(ex, "ref", B = 100))
  expect_identical(r$caps$capped[r$caps$arm == "tight"], 2L)
  expect_match(paste(r$notes, collapse = " "), "a cap (max_steps) stopped 2 of 6", fixed = TRUE)
})

honest_prop <- function(change = "shorter prompt", search = "s1") {
  hr_propose("p", hr_contrast("new", "reference", margin = 0.1), change = change,
             hypothesis = "It passes as often.", search_tasks = search, max_usd = 5)
}

test_that("a gate and its signature say when no held-out check was made", {
  g <- hr_gate(honest_prop(search = character(0)), capped_runs())
  expect_identical(g$verdict, "pass")
  expect_false(g$heldout_checked)
  expect_output(print(g), "no held-out check")
  s <- hr_signoff(g, by = "A. Person")
  expect_false(s$heldout_checked)
  expect_output(print(s), "no held-out check")
  ok <- hr_gate(honest_prop(), capped_runs())
  expect_true(ok$heldout_checked)
  expect_no_match(paste(ok$notes, collapse = " "), "held-out")
})

test_that("the signature carries the caps", {
  d <- capped_runs()
  d$caps_off[1] <- "budget.max_usd"
  s <- hr_signoff(hr_gate(honest_prop(), d), by = "A. Person")
  expect_identical(s$caps_off, "budget.max_usd")
  expect_identical(s$capped_runs, 0L)
  expect_output(print(s), "no limit on budget.max_usd", fixed = TRUE)
})

test_that("a gate given the arms checks that they differ by the proposed change alone", {
  ref <- hr_config("automated")
  new <- hr_config("automated", repair.rounds = 1L)
  d <- capped_runs()
  d$arm_hash <- ifelse(d$arm == "new", hr_config_hash(new), hr_config_hash(ref))
  p <- honest_prop(list(repair.rounds = 1L))
  expect_true(hr_gate(p, d, arms = list(new = new, reference = ref))$change_checked)
  expect_false(hr_gate(p, d)$change_checked)
  wrong <- function(change, arms, runs = d) {
    expect_error(hr_gate(honest_prop(change), runs, arms = arms), class = "hr_gate_change_differs")
  }
  wrong(list(repair.rounds = 2L), list(new = new, reference = ref))
  wrong(list(repair.rounds = 1L), list(new = ref, reference = ref))
  more <- hr_config("automated", repair.rounds = 1L, budget.max_steps = 7L)
  d2 <- d
  d2$arm_hash[d2$arm == "new"] <- hr_config_hash(more)
  wrong(list(repair.rounds = 1L), list(new = more, reference = ref), d2)
  expect_error(hr_gate(p, d, arms = list(new = new)), class = "gr_bad_setting")
})

test_that("a gate tells a proposed map from one with the same values under other names", {
  ref <- hr_config("automated")
  new <- hr_config("automated", controller.rules = list(feature = "p1"))
  d <- capped_runs()
  d$arm_hash <- ifelse(d$arm == "new", hr_config_hash(new), hr_config_hash(ref))
  gate <- function(map) {
    hr_gate(honest_prop(list(controller.rules = map)), d, arms = list(new = new, reference = ref))
  }
  expect_error(gate(list(bugfix = "p1")), class = "hr_gate_change_differs")
  expect_true(gate(list(feature = "p1"))$change_checked)
  # hr_config() takes a named vector for a map, and so does the proposal.
  expect_true(gate(c(feature = "p1"))$change_checked)
})
