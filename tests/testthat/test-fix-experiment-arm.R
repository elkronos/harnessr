# Covers fixes to hr_experiment() (R/core-bench-experiment.R) and to the arm
# hash of hr_arm() (R/core-bench-arm.R):
#   - a run that does not say what it cost (spent_usd NA or negative) and the
#     experiment's budget, on the first call and on a restart;
#   - a record appended after a last line that a crash cut off;
#   - a task whose content changes under the same id between calls;
#   - an arm's hash when the run function reads a value from outside its own
#     environment, or through a helper function, with a helper's own state
#     (what it writes with <<-) left out and mutual helpers followed once;
#   - a last line cut inside a multi-byte character.
# Everything here is offline: the runners are plain functions.

fx_dir <- function(env = parent.frame()) {
  d <- tempfile("fix-exp-")
  withr::defer(unlink(d, recursive = TRUE), envir = env)
  d
}

fx_lines <- function(d) {
  f <- file.path(d, "results.jsonl")
  if (!file.exists(f)) return(character(0))
  x <- readLines(f, warn = FALSE)
  x[nzchar(x)]
}

# ---- a run of unknown cost ---------------------------------------------------

test_that("a run with NA spend counts as run_usd toward the budget", {
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE, spent_usd = NA_real_)
  }
  arms <- list(a = list(x = 1), b = list(x = 2))
  tasks <- list(t1 = list(answer = 1))
  expect_warning(
    ex <- hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 5, run_usd = 1),
    class = "hr_experiment_unknown_spend")
  expect_equal(n, 4L)
  expect_equal(nrow(ex), 4L)
  expect_identical(attr(ex, "stopped"), "done")
  expect_equal(attr(ex, "spent_usd"), 4)
  expect_equal(attr(ex, "spend_unknown"), 4L)
  # The cost is written as unknown, not as a made-up number.
  expect_true(all(is.na(ex$spent_usd)))
})

test_that("unknown spend stops at the budget, and a restart stands at the same place", {
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE, spent_usd = NA_real_)
  }
  arms <- list(a = list(x = 1), b = list(x = 2))
  tasks <- list(t1 = list(answer = 1))
  ex <- suppressWarnings(
    hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 3, run_usd = 1))
  expect_equal(n, 3L)
  expect_identical(attr(ex, "stopped"), "budget")
  expect_equal(attr(ex, "spent_usd"), 3)
  # The restart counts the three written runs as the first call did.
  ex2 <- suppressWarnings(
    hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 3, run_usd = 1))
  expect_equal(n, 3L)
  expect_identical(attr(ex2, "stopped"), "budget")
  expect_equal(attr(ex2, "spent_usd"), 3)
  expect_equal(nrow(attr(ex2, "not_started")), 1L)
  expect_warning(
    expect_warning(
      hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 3, run_usd = 1),
      class = "hr_experiment_budget"),
    class = "hr_experiment_unknown_spend")
})

test_that("unknown spend under a budget with no run_usd starts no further run", {
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE, spent_usd = NA_real_)
  }
  arms <- list(a = list(x = 1), b = list(x = 2))
  tasks <- list(t1 = list(answer = 1))
  expect_warning(
    ex <- hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 5),
    class = "hr_experiment_unknown_spend")
  expect_equal(n, 1L)
  expect_identical(attr(ex, "stopped"), "budget")
  expect_equal(nrow(attr(ex, "not_started")), 3L)
  # The run that was done is kept.
  expect_equal(length(fx_lines(d)), 1L)
  # A restart without run_usd is as blind as the first call was.
  ex2 <- suppressWarnings(hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 5))
  expect_equal(n, 1L)
  expect_identical(attr(ex2, "stopped"), "budget")
  # With run_usd the budget is known again and the rest is run.
  ex3 <- suppressWarnings(
    hr_experiment(arms, tasks, runner, d, seeds = 1:2, max_usd = 5, run_usd = 1))
  expect_equal(n, 4L)
  expect_identical(attr(ex3, "stopped"), "done")
  expect_equal(attr(ex3, "spent_usd"), 4)
})

test_that("without a budget unknown spend counts as 0 and is reported", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) {
    list(correct = TRUE, spent_usd = if (seed == 1L) NA_real_ else 0.5)
  }
  expect_warning(
    ex <- hr_experiment(list(a = list(x = 1)), list(t1 = list()), runner, d, seeds = 1:2),
    class = "hr_experiment_unknown_spend")
  expect_equal(attr(ex, "spent_usd"), 0.5)
  expect_equal(attr(ex, "spend_unknown"), 1L)
})

test_that("a negative spend is unknown, never a credit to the budget", {
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE, spent_usd = -10)
  }
  ex <- suppressWarnings(
    hr_experiment(list(a = list(x = 1)), list(t1 = list(), t2 = list(), t3 = list()), runner,
                  d, seeds = 1L, max_usd = 2, run_usd = 1))
  expect_equal(n, 2L)
  expect_identical(attr(ex, "stopped"), "budget")
  expect_equal(attr(ex, "spent_usd"), 2)
})

test_that("a runner with known or no spend is counted as before, with no warning", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) {
    if (seed == 1L) list(correct = TRUE) else list(correct = TRUE, spent_usd = 0.25)
  }
  expect_no_warning(
    ex <- hr_experiment(list(a = list(x = 1)), list(t1 = list()), runner, d, seeds = 1:2))
  expect_equal(attr(ex, "spent_usd"), 0.25)
  expect_equal(attr(ex, "spend_unknown"), 0L)
})

# ---- a cut-off last line -----------------------------------------------------

test_that("a record written after a cut-off line is on its own line and is kept", {
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE, spent_usd = 1)
  }
  arms <- list(a = list(x = 1))
  two <- list(t1 = list(), t2 = list())
  three <- list(t1 = list(), t2 = list(), t3 = list())
  hr_experiment(arms, two, runner, d, seeds = 1L)
  expect_equal(n, 2L)
  # A crash leaves the start of a third record and no newline.
  f <- file.path(d, "results.jsonl")
  con <- file(f, open = "ab")
  writeBin(charToRaw(substr(fx_lines(d)[1], 1, 40)), con)
  close(con)
  ex <- suppressWarnings(hr_experiment(arms, three, runner, d, seeds = 1L))
  expect_equal(n, 3L)
  expect_equal(nrow(ex), 3L)
  expect_setequal(ex$task, c("t1", "t2", "t3"))
  # The fragment stays one unreadable line; the new record follows it.
  expect_equal(length(fx_lines(d)), 4L)
  # Nothing is run or paid for a second time.
  ex2 <- suppressWarnings(hr_experiment(arms, three, runner, d, seeds = 1L))
  expect_equal(n, 3L)
  expect_equal(attr(ex2, "spent_usd"), 3)
  expect_warning(hr_experiment_read(d), class = "hr_experiment_partial_line")
})

test_that("appending to a file that ends in a newline adds no blank line", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  hr_experiment(list(a = list(x = 1)), list(t1 = list(), t2 = list()), runner, d, seeds = 1:2)
  raw <- readLines(file.path(d, "results.jsonl"), warn = FALSE)
  expect_equal(length(raw), 4L)
  expect_true(all(nzchar(raw)))
})

# ---- a task changed under the same id ----------------------------------------

test_that("a task whose content changed under the same id is refused", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) list(correct = task$answer == 2)
  hr_experiment(list(a = list(x = 1)), list(t1 = list(answer = 2)), runner, d, seeds = 1:2)
  expect_error(
    hr_experiment(list(a = list(x = 1), b = list(x = 2)), list(t1 = list(answer = 3)),
                  runner, d, seeds = 1:2),
    class = "hr_experiment_changed")
  # Nothing was run on the changed task.
  expect_equal(length(fx_lines(d)), 2L)
})

test_that("an unchanged task restarts, and arms, tasks and seeds can still be added", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  # A function in a task is hashed as its code, so a task rebuilt is the same.
  mk <- function() list(t1 = list(answer = 2, check = function(x) x > 1))
  hr_experiment(list(a = list(x = 1)), mk(), runner, d, seeds = 1L)
  ex <- hr_experiment(list(a = list(x = 1), b = list(x = 2)),
                      c(mk(), list(t2 = list(answer = 5))), runner, d, seeds = 1:2)
  expect_equal(nrow(ex), 8L)
  mf <- attr(ex, "manifest")
  expect_setequal(names(mf$task_hashes), c("t1", "t2"))
  expect_setequal(unlist(mf$tasks), c("t1", "t2"))
})

test_that("tasks_changed turns the refusal into a warning or switches it off", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  arms <- list(a = list(x = 1))
  hr_experiment(arms, list(t1 = list(answer = 2)), runner, d, seeds = 1L)
  first <- attr(hr_experiment_read(d), "manifest")$task_hashes$t1
  expect_warning(
    hr_experiment(arms, list(t1 = list(answer = 3)), runner, d, seeds = 1:2,
                  tasks_changed = "warning"),
    class = "hr_experiment_task_changed")
  expect_no_warning(
    ex <- hr_experiment(arms, list(t1 = list(answer = 3)), runner, d, seeds = 1:3,
                        tasks_changed = "ignore"))
  expect_equal(nrow(ex), 3L)
  # The hash first recorded stands, so the default still refuses.
  expect_identical(attr(ex, "manifest")$task_hashes$t1, first)
  expect_error(hr_experiment(arms, list(t1 = list(answer = 3)), runner, d, seeds = 1:3),
               class = "hr_experiment_changed")
  expect_error(hr_experiment(arms, list(t1 = list()), runner, d, tasks_changed = "maybe"))
})

test_that("a task that carries its own hash is recorded under it", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  arms <- list(a = list(x = 1))
  hr_experiment(arms, list(t1 = list(path = "/tmp/one", hash = "v1")), runner, d, seeds = 1L)
  ex <- hr_experiment(arms, list(t1 = list(path = "/tmp/two", hash = "v1")), runner, d,
                      seeds = 1:2)
  expect_equal(nrow(ex), 2L)
  expect_identical(attr(ex, "manifest")$task_hashes$t1, "v1")
  expect_error(
    hr_experiment(arms, list(t1 = list(path = "/tmp/two", hash = "v2")), runner, d, seeds = 1:2),
    class = "hr_experiment_changed")
})

test_that("an experiment written before task hashes were kept restarts and gains them", {
  d <- fx_dir()
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE)
  arms <- list(a = list(x = 1))
  hr_experiment(arms, list(t1 = list(answer = 2)), runner, d, seeds = 1L)
  f <- file.path(d, "experiment.json")
  mf <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  mf$task_hashes <- NULL
  writeLines(jsonlite::toJSON(mf, auto_unbox = TRUE, pretty = TRUE), f)
  ex <- hr_experiment(arms, list(t1 = list(answer = 2)), runner, d, seeds = 1:2)
  expect_equal(nrow(ex), 2L)
  expect_true(nzchar(attr(ex, "manifest")$task_hashes$t1))
  expect_error(hr_experiment(arms, list(t1 = list(answer = 9)), runner, d, seeds = 1:2),
               class = "hr_experiment_changed")
})

# ---- the arm hash ------------------------------------------------------------

test_that("an arm built by a factory has a new hash when an outer prompt changes", {
  build <- function(prompt) {
    PROMPT <- prompt
    make <- function(name) hr_arm(name, function(item, ctx) paste(PROMPT, item))
    make("a")
  }
  expect_false(identical(build("Answer briefly:")$hash, build("Answer at length:")$hash))
  expect_identical(build("Answer briefly:")$hash, build("Answer briefly:")$hash)
})

test_that("an arm that reads a prompt through a helper has a new hash when it changes", {
  build <- function(prompt) {
    PROMPT <- prompt
    ask <- function(item) paste(PROMPT, item)
    hr_arm("a", function(item, ctx) ask(item))
  }
  expect_false(identical(build("Answer briefly:")$hash, build("Answer at length:")$hash))
  expect_identical(build("Answer briefly:")$hash, build("Answer briefly:")$hash)
})

test_that("the same holds for a prompt in the global environment", {
  nm <- "FX_ARM_PROMPT_7c1e"
  withr::defer(suppressWarnings(rm(list = c(nm, "fx_arm_ask_7c1e", "fx_arm_make_7c1e"),
                                   envir = globalenv())))
  g <- globalenv()
  assign(nm, "Answer briefly:", envir = g)
  eval(quote(fx_arm_make_7c1e <- function(name) {
    harnessr::hr_arm(name, function(item, ctx) paste(FX_ARM_PROMPT_7c1e, item))
  }), g)
  eval(quote(fx_arm_ask_7c1e <- function(item) paste(FX_ARM_PROMPT_7c1e, item)), g)
  helper_arm <- function() {
    eval(quote(harnessr::hr_arm("a", function(item, ctx) fx_arm_ask_7c1e(item))), g)
  }
  skip_if_not(identical(environment(get("fx_arm_make_7c1e", g)), g))
  f1 <- get("fx_arm_make_7c1e", g)("a")$hash
  h1 <- helper_arm()$hash
  assign(nm, "Answer at length:", envir = g)
  expect_false(identical(get("fx_arm_make_7c1e", g)("a")$hash, f1))
  expect_false(identical(helper_arm()$hash, h1))
  assign(nm, "Answer briefly:", envir = g)
  expect_identical(get("fx_arm_make_7c1e", g)("a")$hash, f1)
  expect_identical(helper_arm()$hash, h1)
})

test_that("the nearest value of a name is the one hashed, as R would read it", {
  build <- function(inner) {
    PROMPT <- "outer"
    make <- function() {
      if (inner) PROMPT <- "inner"
      hr_arm("a", function(item, ctx) paste(PROMPT, item))
    }
    make()
  }
  expect_false(identical(build(TRUE)$hash, build(FALSE)$hash))
})

test_that("a value the code does not read, and a base function, leave the hash alone", {
  build <- function(unused) {
    OTHER <- unused
    PROMPT <- "p"
    make <- function() hr_arm("a", function(item, ctx) paste(PROMPT, toupper(item)))
    make()
  }
  expect_identical(build(1)$hash, build(2)$hash)
})

# ---- second round: state, mutual helpers, a line cut inside a character ------

test_that("a helper's own state, written with <<-, is not part of the arm hash", {
  mkclient <- function() {
    n <- 0L
    log <- list()
    memo <- list()
    function(x) {
      n <<- n + 1L
      log[[n]] <<- x
      memo$last <<- x
      names(log)[n] <<- "call"
      "ans"
    }
  }
  c1 <- mkclient()
  mk <- function(client) hr_arm("a", function(item, ctx) client(item))
  a <- mk(c1)
  # The helper is used, as an experiment or a person trying it out would.
  a$run("i1", list())
  a$run("i2", list())
  expect_equal(environment(c1)$n, 2L)
  expect_identical(mk(c1)$hash, a$hash)
  expect_identical(hr_arm("a", a$run)$hash, a$hash)
  # A fresh helper, never used, is the same arm too.
  expect_identical(mk(mkclient())$hash, a$hash)
})

test_that("an experiment restarts with an arm rebuilt after its helper was used", {
  d <- fx_dir()
  mkclient <- function() {
    n <- 0L
    function(x) {
      n <<- n + 1L
      "ans"
    }
  }
  c1 <- mkclient()
  mk <- function(client) hr_arm("a", function(item, ctx) client(item))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = identical(arm$run(task, list()), "ans"))
  }
  tasks <- list(t1 = list(q = 1))
  hr_experiment(list(a = mk(c1)), tasks, runner, d, seeds = 1L)
  expect_equal(environment(c1)$n, 1L)
  ex <- hr_experiment(list(a = mk(c1)), tasks, runner, d, seeds = 1:2)
  expect_equal(nrow(ex), 2L)
})

test_that("a setting beside the state is still hashed, and so is state another name reads", {
  build <- function(prompt) {
    PROMPT <- prompt
    count <- 0L
    hr_arm("a", function(item, ctx) {
      count <<- count + 1L
      paste(PROMPT, item)
    })
  }
  a <- build("x")
  a$run("i", list())
  expect_identical(hr_arm("a", a$run)$hash, a$hash)
  expect_false(identical(a$hash, build("y")$hash))
  # The names `<<-` writes, by the root of the left side.
  f <- function() {
    n <<- 1
    log[[2]] <<- 1
    memo$k <<- 1
    names(seen)[1] <<- "a"
    1 ->> right
    local_only <- 1
    g <- function(z = (dflt <<- 2)) inner <<- z
  }
  expect_setequal(harnessr:::fp_written(f),
                  c("n", "log", "memo", "seen", "right", "inner", "dflt"))
  expect_identical(harnessr:::fp_written(function(x) x + 1), character(0))
})

test_that("a helper that calls itself, or holds state, is stable after the arm has run", {
  build <- function(prompt) {
    PROMPT <- prompt
    count <- 0L
    walk <- function(n) if (n <= 0L) PROMPT else walk(n - 1L)
    tick <- function() count <<- count + 1L
    hr_arm("a", function(item, ctx) {
      tick()
      walk(2L)
    })
  }
  a <- build("x")
  h <- a$hash
  a$run("item", list())
  a$run("item", list())
  expect_identical(hr_arm("a", a$run)$hash, h)
  expect_silent(harnessr:::check_arms(list(a)))
})

test_that("helpers that all call each other are each followed once", {
  build <- function(prompt, n = 12L) {
    PROMPT <- prompt
    e <- environment()
    nms <- sprintf("h%02d", seq_len(n))
    for (nm in nms) {
      others <- setdiff(nms, nm)
      body <- parse(text = sprintf("{ %s; PROMPT }",
                                   paste(sprintf("%s(x)", others), collapse = "; ")))[[1]]
      assign(nm, eval(call("function", as.pairlist(alist(x = )), body), e), envir = e)
    }
    hr_arm("a", function(item, ctx) h01(item))
  }
  # One visit per helper: one per path would be millions of visits and
  # would not finish. The visits are counted, so the clock is not used.
  visits <- 0L
  testthat::local_mocked_bindings(
    fp_written = function(f) {
      visits <<- visits + 1L
      character(0)
    }, .package = "harnessr")
  a <- build("x")
  expect_s3_class(a, "hr_arm")
  expect_equal(visits, 13L)
  expect_identical(a$hash, build("x")$hash)
  expect_false(identical(a$hash, build("y")$hash))
})

test_that("a value reached through two helpers is hashed whichever is followed first", {
  build <- function(prompt) {
    PROMPT <- prompt
    ask <- function(item) paste(PROMPT, item)
    one <- function(item) ask(item)
    two <- function(item) ask(item)
    hr_arm("a", function(item, ctx) c(one(item), two(item)))
  }
  expect_identical(build("p")$hash, build("p")$hash)
  expect_false(identical(build("p")$hash, build("q")$hash))
})

test_that("a last line cut inside a multi-byte character is left out, not fatal", {
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE, spent_usd = 1)
  }
  arms <- list(a = list(x = 1))
  hr_experiment(arms, list(t1 = list()), runner, d, seeds = 1L)
  f <- file.path(d, "results.jsonl")
  con <- file(f, open = "ab")
  writeBin(c(charToRaw("{\"arm\":\""), as.raw(c(0xc3, 0xa9, 0xc3))), con)
  close(con)
  expect_warning(got <- hr_experiment_read(d), class = "hr_experiment_partial_line")
  expect_equal(nrow(got), 1L)
  ex <- suppressWarnings(
    hr_experiment(arms, list(t1 = list(), t2 = list()), runner, d, seeds = 1L))
  expect_equal(n, 2L)
  expect_setequal(ex$task, c("t1", "t2"))
  expect_equal(attr(ex, "spent_usd"), 2)
  # A file that holds only such a fragment reads as empty.
  d2 <- fx_dir()
  dir.create(d2)
  writeBin(as.raw(c(0x7b, 0xc3)), file.path(d2, "results.jsonl"))
  expect_warning(none <- hr_experiment_read(d2), class = "hr_experiment_partial_line")
  expect_equal(nrow(none), 0L)
})

# ---- the package's own task makers and calibrations ----------------------

test_that("an ag_task()'s hash follows its content, not the place of its repository", {
  skip_if_no_agent()
  r1 <- ag_toy_fix_repo()
  r2 <- ag_toy_fix_repo()
  mk <- function(repo, prompt = "Make f add one.", ...) {
    ag_task(repo, prompt, test = "testthat", id = "t1", ...)
  }
  a <- mk(r1)
  b <- mk(r2)
  expect_false(identical(a$repo, b$repo))
  expect_match(a$hash, "^[0-9a-f]+$")
  expect_identical(a$hash, b$hash)
  expect_identical(harnessr:::exp_task_hash(a), harnessr:::exp_task_hash(b))
  # Everything else a task is made of moves the hash.
  other <- list(mk(r1, prompt = "Make f add two."),
                ag_task(r1, "Make f add one.", test = c("Rscript", "t.R"), id = "t1"),
                mk(r1, ref = "main"), mk(r1, protected = "R/b.R"),
                mk(r1, hidden = list("tests/testthat/test-a.R" = "x\n")),
                mk(r1, hidden = list("tests/testthat/test-a.R" = "x\n"), replaced = "keep"),
                mk(r1, family = "bugfix"), mk(r1, size = "small"), mk(r1, tags = "k"),
                mk(r1, cluster = "c"))
  h <- vapply(other, function(t) t$hash, "")
  expect_false(a$hash %in% h)
  expect_identical(anyDuplicated(h), 0L)

  # hr_experiment() resumes with the task rebuilt on the other clone, and
  # still refuses the same id with another prompt.
  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE)
  }
  arms <- list(a = list(x = 1))
  hr_experiment(arms, list(t1 = a), runner, d, seeds = 1L)
  ex <- hr_experiment(arms, list(t1 = b), runner, d, seeds = 1:2)
  expect_equal(n, 2L)
  expect_equal(nrow(ex), 2L)
  expect_error(hr_experiment(arms, list(t1 = mk(r2, prompt = "Make f add two.")), runner, d,
                             seeds = 1:3), class = "hr_experiment_changed")
  expect_equal(n, 2L)
})

fx_reading <- function(env = parent.frame()) {
  root <- tempfile("fix-read-")
  dir.create(root)
  withr::defer(unlink(root, recursive = TRUE), envir = env)
  writeLines("Plant 1 produced 100 units in 2024.", file.path(root, "a.txt"))
  writeLines("Depot 2 stored 702 crates in 2024.", file.path(root, "b.txt"))
  specs <- list(
    list(id = "q1", document = "a.txt", question = "How many units did plant 1 produce?",
         answers = "100", quote = "Plant 1 produced 100 units in 2024."),
    list(id = "q2", document = "b.txt", question = "How many crates did depot 2 store?",
         answers = "702", quote = "Depot 2 stored 702 crates in 2024."))
  list(root = root, set = gr_reading_set(specs, "fix-read", root))
}

test_that("a reading task's hash follows its question and document, not the folder", {
  fx <- fx_reading()
  moved <- tempfile("fix-read-moved-")
  dir.create(moved)
  withr::defer(unlink(moved, recursive = TRUE))
  file.copy(list.files(fx$root, full.names = TRUE), moved)
  t1 <- gr_reading_tasks(fx$set, fx$root)
  t2 <- gr_reading_tasks(fx$set, moved)
  expect_false(identical(t1$q1$document, t2$q1$document))
  expect_identical(lapply(t1, `[[`, "hash"), lapply(t2, `[[`, "hash"))
  expect_false(identical(t1$q1$hash, t1$q2$hash))
  expect_identical(harnessr:::exp_task_hash(t1$q1), t1$q1$hash)

  d <- fx_dir()
  n <- 0L
  runner <- function(arm, task, seed, run_dir) {
    n <<- n + 1L
    list(correct = TRUE)
  }
  arms <- list(a = list(x = 1))
  hr_experiment(arms, t1, runner, d, seeds = 1L)
  hr_experiment(arms, t2, runner, d, seeds = 1:2)
  expect_equal(n, 4L)

  # A document edited in place is other work under the same id: only its
  # question is refused, and a document that is gone is not the same either.
  cat("A later note.\n", file = file.path(moved, "a.txt"), append = TRUE)
  t3 <- gr_reading_tasks(fx$set, moved)
  expect_false(identical(t3$q1$hash, t1$q1$hash))
  expect_identical(t3$q2$hash, t1$q2$hash)
  expect_error(hr_experiment(arms, t3, runner, d, seeds = 1:3), class = "hr_experiment_changed")
  expect_equal(n, 4L)
  unlink(file.path(moved, "b.txt"))
  t4 <- gr_reading_tasks(fx$set, moved)
  expect_false(identical(t4$q2$hash, t1$q2$hash))
})

# A model that answers at once: every run of a calibration ends "failed"
# after one request, which is all these tests need.
fx_idle_model <- function() {
  hr_mock_client(function(messages, params) {
    gr_result(TRUE, "Nothing to change.", finish_reason = "stop",
              usage = list(input = 10L, output = 2L))
  })
}

fx_cal_tasks <- function(prompt = "Make f add one.", repo = ag_toy_fix_repo()) {
  list(t1 = ag_task(repo, prompt, test = "testthat", id = "t1"),
       t2 = ag_task(repo, prompt, test = "testthat", id = "t2"))
}

test_that("ag_calibrate() resumes on a new clone and passes `tasks_changed` on", {
  skip_if_no_agent()
  d <- fx_dir()
  cal <- function(tasks, ...) {
    ag_calibrate(fx_idle_model(), "mock-model", tasks, grid = list(repair.rounds = 1),
                 dir = d, max_usd = 5, base = hr_config("automated", repair.rounds = 0),
                 seeds = 1:3, pairing_tasks = 1L, ...)
  }
  first <- cal(fx_cal_tasks())
  lines <- function() length(readLines(file.path(d, "grid", "results.jsonl")))
  n <- lines()
  expect_equal(n, nrow(first$experiment))

  # The same tasks on a repository made again elsewhere: resumed, nothing
  # run again.
  again <- cal(fx_cal_tasks())
  expect_equal(lines(), n)
  expect_equal(nrow(again$experiment), n)

  # Other content under the same ids: refused by default, as hr_experiment()
  # does, and the argument is the way through.
  changed <- fx_cal_tasks(prompt = "Make f add two.")
  expect_error(cal(changed), class = "hr_experiment_changed")
  # "warning" is heard although the calibration hides other warnings: once
  # for the pairing task and once for each task of the grid.
  seen <- list()
  withCallingHandlers(
    warned <- cal(changed, tasks_changed = "warning"),
    warning = function(w) {
      seen[[length(seen) + 1L]] <<- w
      invokeRestart("muffleWarning")
    })
  expect_s3_class(warned, "ag_calibration")
  expect_length(seen, 3L)
  expect_true(all(vapply(seen, inherits, logical(1), "hr_experiment_task_changed")))
  expect_no_warning(quiet <- cal(changed, tasks_changed = "ignore"))
  expect_s3_class(quiet, "ag_calibration")
  expect_equal(lines(), n)
  expect_error(cal(changed, tasks_changed = "never"), class = "gr_bad_setting")
  expect_error(cal(changed, tasks_changed = NA), class = "gr_bad_setting")
})

test_that("gr_route_calibrate() resumes under a moved folder and passes `tasks_changed` on", {
  fx <- fx_reading()
  d <- fx_dir()
  reader <- function() {
    hr_mock_client(function(messages, params) {
      txt <- paste(vapply(messages, function(m) m$content, character(1)), collapse = "\n")
      m <- regmatches(txt, regexpr("(produced [0-9]+ units|stored [0-9]+ crates)", txt))
      if (!length(m)) return("NOT_IN_DOCUMENT")
      gsub("[^0-9]", "", m)
    })
  }
  cal <- function(root, ...) {
    suppressWarnings(gr_route_calibrate(fx$set, root, reader(), dir = d,
                                        routes = c("stuff", "retrieve"), ...),
                     classes = c("gr_route_small_sample", "gr_route_bucket_gap"))
  }
  first <- cal(fx$root)
  lines <- function() length(readLines(file.path(d, "results.jsonl")))
  n <- lines()
  expect_equal(n, 4L)

  moved <- tempfile("fix-read-moved-")
  dir.create(moved)
  withr::defer(unlink(moved, recursive = TRUE))
  file.copy(list.files(fx$root, full.names = TRUE), moved)
  again <- cal(moved)
  expect_equal(lines(), n)
  expect_equal(nrow(again$experiment), n)

  # A document edited under the same question: refused by default, and the
  # argument is the way through.
  cat("A later note.\n", file = file.path(moved, "a.txt"), append = TRUE)
  expect_error(cal(moved), class = "hr_experiment_changed")
  expect_warning(warned <- cal(moved, tasks_changed = "warning"),
                 class = "hr_experiment_task_changed")
  expect_s3_class(warned, "gr_route_calibration")
  expect_no_warning(quiet <- cal(moved, tasks_changed = "ignore"))
  expect_s3_class(quiet, "gr_route_calibration")
  expect_equal(lines(), n)
  expect_error(cal(moved, tasks_changed = "never"), class = "gr_bad_setting")
  expect_error(cal(moved, tasks_changed = NA), class = "gr_bad_setting")
})

test_that("a lower run_usd on a restart does not reprice runs of unknown cost", {
  tasks <- stats::setNames(lapply(1:30, function(i) list(i = i)), paste0("t", 1:30))
  study <- function(dir, run_usd, cost = NA_real_, max_usd = 3.1) {
    runner <- function(arm, task, seed, run_dir) {
      list(correct = TRUE, spent_usd = if (task$i == 1L) cost else 0.15)
    }
    suppressWarnings(hr_experiment(list(a = list(x = 1)), tasks, runner, dir, seeds = 1L,
                                   max_usd = max_usd, run_usd = run_usd))
  }
  d <- fx_dir()
  expect_equal(nrow(study(d, 3)), 1L)
  for (i in 1:2) {
    again <- study(d, 0.2)
    expect_equal(nrow(again), 1L)
    expect_equal(attr(again, "spent_usd"), 3)
  }
  expect_warning(expect_warning(
    hr_experiment(list(a = list(x = 1)), tasks, function(...) list(correct = TRUE), d,
                  seeds = 1L, max_usd = 3.1, run_usd = 0.2),
    "in force when it was made, not the one given now: 1 at 3 US dollars", class = "hr_experiment_unknown_spend"),
    class = "hr_experiment_budget")
  # Through a call without run_usd the higher figure is kept too.
  study(d, NULL)
  expect_equal(attr(study(d, 0.2), "spent_usd"), 3)
  # A larger budget still buys the rest, at the lower price.
  expect_gt(nrow(study(d, 0.2, max_usd = 4)), 1L)
  # A run of known cost is counted at that cost.
  k <- fx_dir()
  study(k, 3, cost = 0.1)
  expect_equal(attr(study(k, 0.2, cost = 0.1), "spent_usd"), 0.1 + 0.15 * 19)
  # A folder with no run yet forgets a run_usd that was a slip.
  e <- fx_dir()
  study(e, 300)
  expect_equal(attr(study(e, 3), "spent_usd"), 3)
})

test_that("a cost given as a factor or as text is read by its value", {
  tasks <- stats::setNames(lapply(1:12, function(i) list(i = i)), paste0("t", 1:12))
  go <- function(cost) {
    suppressWarnings(hr_experiment(list(a = list(x = 1)), tasks, function(arm, task, seed, run_dir) {
      list(correct = TRUE, spent_usd = cost)
    }, fx_dir(), seeds = 1L, max_usd = 10, run_usd = 2))
  }
  for (cost in list(2, "2.00", factor("2.00"))) {
    ex <- go(cost)
    expect_equal(nrow(ex), 5L)
    expect_equal(ex$spent_usd, rep(2, 5))
  }
  # What is no number is unknown, and counts as the most a run can cost.
  for (cost in list(factor("$2.00"), list(1, 2), list(1:2))) {
    ex <- go(cost)
    expect_equal(nrow(ex), 5L)
    expect_true(all(is.na(ex$spent_usd)))
  }
  tb <- data.frame(arm = "a", task = c("x", "y", "z"), seed = 1L, correct = TRUE, status = "passed",
                   spent_usd = factor(c("0.75", "0.10", "-1")), tokens_in = factor(c("900", "50", "7")))
  b <- hr_experiment_bench(tb)
  expect_equal(b$usd, c(0.75, 0.10, NA))
  expect_equal(b$tokens_in, c(900, 50, 7))
  expect_equal(hr_experiment_metrics(tb)$tokens_in, mean(c(900, 50, 7)))
})

test_that("metrics keep a missing group apart from one named NA", {
  tasks <- list(t1 = list(family = "NA"), t2 = list(), t3 = list(family = "x"))
  ex <- hr_experiment(list(a = list(x = 1)), tasks, function(arm, task, seed, run_dir) {
    list(correct = identical(task$family, "NA"), spent_usd = 1)
  }, fx_dir(), seeds = 1:2)
  m <- hr_experiment_metrics(ex, by = "family")
  expect_identical(m$family, c("NA", NA, "x"))
  expect_equal(m$runs, c(2, 2, 2))
  expect_equal(m$solved, c(1, 0, 0))
  expect_equal(nrow(hr_experiment_metrics(ex, by = c("arm", "family"))), 3L)
  expect_equal(nrow(hr_experiment_metrics(ex, by = character(0))), 1L)
})

test_that("a tag that would be read as two is refused before anything runs", {
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0.01)
  d <- file.path(fx_dir(), "new")
  tasks <- list(t1 = list(tags = c("ok", "R;Mac")))
  expect_error(hr_experiment(list(a = list(x = 1)), tasks, runner, d, seeds = 1L),
               "'t1' has a tag", class = "gr_bad_setting")
  expect_false(dir.exists(d))
  # A folder that already has one goes on: the tag is in the task's hash.
  dir.create(d, recursive = TRUE)
  writeLines("{}", file.path(d, "experiment.json"))
  expect_warning(ex <- hr_experiment(list(a = list(x = 1)), tasks, runner, d, seeds = 1L),
                 class = "hr_experiment_tags")
  expect_equal(nrow(ex), 1L)
})

# One arm over `n` tasks whose runs never say what they cost, except where
# `known` says so. Returns the experiment, its warnings muffled.
fx_blind <- function(dir, n, run_usd, max_usd = NULL, stop_at = NULL, known = NULL, ...) {
  runner <- function(arm, task, seed, run_dir) {
    if (identical(task$i, stop_at)) {
      stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    }
    list(correct = TRUE, spent_usd = if (task$i %in% known) 0.5 else NA_real_)
  }
  tasks <- stats::setNames(lapply(seq_len(n), function(i) list(i = i)), paste0("t", seq_len(n)))
  suppressWarnings(hr_experiment(list(a = list(x = 1)), tasks, runner, dir, seeds = 1L,
                                 max_usd = max_usd, run_usd = run_usd, ...))
}
fx_spent <- function(...) attr(fx_blind(...), "spent_usd")

test_that("each run of unknown cost counts as the run_usd of the call that made it", {
  d <- fx_dir()
  expect_equal(fx_spent(d, 2, 3), 6)
  expect_equal(fx_spent(d, 5, 0.2), 6.6)     # lowered: three new ones at 0.2
  expect_equal(fx_spent(d, 6, 5), 11.6)      # raised: one new one at 5
  expect_equal(fx_spent(d, 8, 1), 13.6)      # and lowered again
  expect_equal(fx_spent(d, 8, 1), 13.6)
  # A figure no run was made under leaves nothing behind.
  expect_equal(fx_spent(d, 8, 300), 13.6)
  expect_equal(fx_spent(d, 9, 1), 14.6)
  # No figure now takes nothing off the runs that had one.
  expect_equal(fx_spent(d, 9, NULL), 14.6)
  expect_warning(
    hr_experiment(list(a = list(x = 1)), list(t1 = list(i = 1L)), function(...) NULL, d,
                  seeds = 1L, run_usd = 1),
    "1 at 5, 2 at 3, 3 at 1, 3 at 0.2 US dollars", class = "hr_experiment_unknown_spend")
  expect_false("run_usd" %in% names(hr_experiment_read(d)))
  # The budget holds the new runs at the new figure.
  b <- fx_dir()
  fx_blind(b, 1, 3, max_usd = 4)
  ex <- fx_blind(b, 30, 0.2, max_usd = 4)
  expect_equal(nrow(ex), 6L)
  expect_equal(attr(ex, "spent_usd"), 4)
})

test_that("runs made without a run_usd take the first one given, for good", {
  d <- fx_dir()
  expect_equal(fx_spent(d, 2, NULL), 0)
  expect_equal(fx_spent(d, 3, 2), 6)
  expect_equal(fx_spent(d, 4, 0.5), 6.5)
  # Between two figures, the larger of the one before and the one after.
  e <- fx_dir()
  fx_blind(e, 1, 3)
  fx_blind(e, 2, NULL)
  expect_equal(fx_spent(e, 3, 0.5), 6.5)
})

test_that("an interrupted run counts as the run_usd it was started under", {
  cut <- function(...) tryCatch(fx_blind(...), interrupt = function(e) NULL)
  d <- fx_dir()
  cut(d, 2, 3, stop_at = 2L)
  expect_equal(fx_spent(d, 2, 0.2), 3 + 3 + 0.2)
  cut(d, 3, 0.2, stop_at = 3L)
  expect_equal(fx_spent(d, 3, 5), 3 + 3 + 0.2 + 0.2 + 5)
  expect_equal(fx_spent(d, 3, 0.1), 11.4)
  # Not counted by the call after it, it still keeps its own figure.
  e <- fx_dir()
  cut(e, 1, 3, stop_at = 1L)
  ignored <- suppressWarnings(hr_experiment(
    list(a = list(x = 1)), list(u = list(i = 9L)), function(arm, task, seed, run_dir) {
      list(correct = TRUE, spent_usd = 0.5)
    }, e, seeds = 1L, run_usd = 0.2, interrupted = "ignore"))
  expect_equal(attr(ignored, "spent_usd"), 0.5)
  expect_equal(fx_spent(e, 1, 0.2), 0.5 + 3 + 0.2)
})

test_that("a folder without the log of run_usd counts its runs at the largest it shows", {
  strip <- function(d, held = NULL) {
    f <- file.path(d, "experiment.json")
    mf <- jsonlite::fromJSON(f, simplifyVector = FALSE)
    mf$budget$run_usd_log <- NULL
    mf$budget$run_usd_held <- held
    writeLines(jsonlite::toJSON(mf, auto_unbox = TRUE, pretty = TRUE), f)
  }
  for (held in list(NULL, "7")) for (now in c(0.5, 4)) {
    d <- fx_dir()
    fx_blind(d, 2, 3)
    strip(d, held)
    old <- max(3, as.numeric(held), now)
    expect_equal(fx_spent(d, 3, now), 2 * old + now)
    expect_equal(fx_spent(d, 4, 0.1), 2 * old + now + 0.1)
  }
  # Rows taken out by hand: which call made the rest is not known. The two
  # that are gone left their run folders, so they count as interrupted.
  d <- fx_dir()
  fx_blind(d, 3, 0.2)
  fx_blind(d, 4, 3)
  f <- file.path(d, "results.jsonl")
  writeLines(readLines(f)[3:4], f)
  expect_equal(fx_spent(d, 4, 0.1), 2 * 3 + 2 * 3 + 2 * 0.1)
})

test_that("runs on workers are priced by the call that made them", {
  skip_on_cran()
  d <- fx_dir()
  expect_equal(fx_spent(d, 2, 3, workers = 2L), 6)
  expect_equal(fx_spent(d, 5, 0.2, workers = 2L, max_usd = 6.6), 6.6)
  expect_equal(fx_spent(d, 5, 0.2, workers = 2L, max_usd = 6.6), 6.6)
})
