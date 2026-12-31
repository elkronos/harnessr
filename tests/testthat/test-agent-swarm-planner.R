# test-agent-swarm-planner.R: a model that divides a task for a swarm arm,
# within limits a person sets. The planner and the agents are scripted, and
# every run is offline.

plan_repo <- function(extra = list()) {
  harnessr:::ag_toy_repo(c(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "R/b.R" = "g <- function(x) x * 1\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" =
      "test_that('both', { expect_equal(f(1), 2); expect_equal(g(2), 4) })\n"), extra))
}

# A client that answers the planner with `plan` (a list to send as JSON, or
# text) and makes the edits of the part whose word its own part holds. An
# agent with no part makes both.
plan_client <- function(plan, usage = c(50L, 10L), hook = function() NULL) {
  seen <- new.env(parent = emptyenv())
  seen$planner <- list()
  seen$agents <- character(0)
  use <- list(input = usage[1], output = usage[2])
  fix <- list(ADDER = ag_tc("c1", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1"),
              DOUBLER = ag_tc("c2", "edit", path = "R/b.R", old_text = "x * 1", new_text = "x * 2"))
  cl <- hr_mock_client(function(messages, params) {
    if (startsWith(messages[[1]]$content, "You decide how many coding agents")) {
      seen$planner <- c(seen$planner, list(messages[[2]]$content))
      hook()
      if (inherits(plan, "gr_result")) return(plan)
      text <- if (is.character(plan)) plan else as.character(jsonlite::toJSON(plan, auto_unbox = TRUE))
      return(gr_result(TRUE, text, finish_reason = "stop", usage = use))
    }
    all <- paste(unlist(lapply(messages, `[[`, "content")), collapse = "\n")
    if (any(vapply(messages, function(m) identical(m$role, "tool"), NA))) {
      return(gr_result(TRUE, "Finished.", finish_reason = "stop", usage = use))
    }
    seen$agents <- c(seen$agents, all)
    mine <- sub("# What the others do.*", "", sub(".*# Your part", "", all))
    do <- if (grepl("# Your part", all, fixed = TRUE)) {
      fix[vapply(names(fix), grepl, NA, x = mine, fixed = TRUE)]
    } else fix
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = unname(do), usage = use)
  })
  list(client = cl, seen = seen)
}

two <- list(parts = list(list(name = "Add one", prompt = "Make ADDER add one."),
                         list(name = "double", prompt = "Make DOUBLER double.")), why = "Two files.")

plan_go <- function(plan, planner = ag_swarm_planner(), config = hr_config("automated"), hidden = NULL,
                    dir = withr::local_tempdir(.local_envir = parent.frame()), repo = plan_repo(),
                    x = plan_client(plan), ...) {
  task <- ag_task(repo, "Fix f and g.", test = "testthat", id = "toy", hidden = hidden)
  rec <- ag_experiment_runner(x$client, model = "mock-model", ...)(
    ag_swarm_arm(config, planner), task, 1L, dir)
  list(rec = rec, dir = dir, seen = x$seen, repo = repo,
       json = jsonlite::fromJSON(file.path(dir, "swarm.json"), simplifyVector = FALSE))
}

test_that("a model may divide a task, and its parts are merged and tested", {
  skip_if_no_agent()
  got <- plan_go(two)
  expect_true(got$rec$correct)
  expect_identical(got$rec$swarm_plan, "divided")
  expect_equal(c(got$rec$swarm_parts, got$rec$swarm_merged), c(2, 2))
  expect_identical(names(got$json$parts), c("add-one", "double"))
  expect_identical(got$json$plan_why, "Two files.")
  # One request to plan, and two for each part.
  expect_equal(c(got$rec$calls, got$rec$steps), c(5, 4))
  expect_equal(got$rec$tokens_in + got$rec$tokens_out, 5 * 60)
  # Each agent is told its part, what the others do, and the whole task.
  expect_length(got$seen$agents, 2L)
  expect_match(got$seen$agents[1], "# Your part\nMake ADDER add one.", fixed = TRUE)
  expect_match(got$seen$agents[1], "# What the others do\n- Make DOUBLER double.", fixed = TRUE)
  expect_match(got$seen$agents[1], "# The whole task\nFix f and g.", fixed = TRUE)
  expect_true(file.exists(file.path(got$dir, "planner.json")))
})

test_that("a model may leave the task to one agent, whose run is the answer", {
  skip_if_no_agent()
  one <- list(parts = list(), why = "It is small.")
  for (plan in list(one, list(parts = two$parts[1], why = "One piece."))) {
    got <- plan_go(plan)
    expect_true(got$rec$correct)
    expect_identical(got$rec$swarm_plan, "one")
    expect_equal(c(got$rec$swarm_parts, got$rec$swarm_merged, got$rec$calls), c(1, 0, 3))
    expect_true(is.na(got$rec$swarm_note))
    # It gets the task as one agent would, without a word on parts.
    expect_no_match(got$seen$agents, "# Your part", fixed = TRUE)
    expect_false(dir.exists(file.path(got$dir, "merged")))
  }
  # Its hidden tests decide, as for one agent.
  hidden <- list("tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 7))\n")
  got <- plan_go(one, hidden = hidden)
  expect_false(got$rec$correct)
  expect_identical(got$rec$stop_reason, "hidden_tests")
  # Its change is handed over when the runner says so.
  got <- plan_go(one, deliver = "branch")
  expect_length(harnessr:::ag_git(c("-C", got$repo, "branch", "--list", "harnessr/*")), 1L)
})

test_that("a plan outside the person's limits is refused whole", {
  skip_if_no_agent()
  part <- function(prompt, ...) list(name = "a", prompt = prompt, ...)
  plan <- function(...) list(parts = list(...), why = "w")
  withr::local_envvar(TOY_API_KEY = "sk-toy-0123456789abcdefghij")
  cases <- list(
    `above the 2 allowed` = plan(part("ADDER"), part("DOUBLER"), part("More")),
    `longer than 2000 characters` = plan(part("ADDER"), part(strrep("a ", 1500))),
    `holds no text` = plan(part("ADDER"), part(" ")),
    `a part named budget.max_usd` = plan(part("ADDER"), part("DOUBLER", budget.max_usd = 100)),
    `value of a credential` = plan(part("ADDER"), part("Use sk-toy-0123456789abcdefghij.")),
    `not the JSON asked for` = "Use nine agents!",
    `the request failed` = gr_result(FALSE, error = "no such model", status = 404L))
  for (why in names(cases)) {
    got <- plan_go(cases[[why]], ag_swarm_planner(max_agents = 2))
    expect_identical(got$rec$swarm_plan, "refused", info = why)
    expect_match(got$rec$swarm_note, why, fixed = TRUE)
    # One agent still does the task.
    expect_true(got$rec$correct, info = why)
    expect_equal(got$rec$swarm_parts, 1, info = why)
    expect_false(any(grepl("sk-toy", readLines(file.path(got$dir, "swarm.json")))), info = why)
  }
})

test_that("a name a model gives is made safe, and two alike are told apart", {
  read <- function(...) {
    names(harnessr:::ag_swarm_plan_read(list(why = "w", parts = lapply(list(...), function(n) {
      list(name = n, prompt = "Do it.")
    })), 9L)$parts)
  }
  expect_identical(read("../../etc", "a b", "A b", "", "..."), c("etc", "a-b", "a-b-1", "part", "part-1"))
})

test_that("the planner sees the task and the file names, and nothing of the hidden tests", {
  skip_if_no_agent()
  hidden <- list("tests/testthat/test-a.R" = "test_that('HIDDENWORD', expect_equal(f(2), 3))\n",
                 "tests/testthat/test-secretname.R" = "test_that('g', expect_equal(g(3), 6))\n")
  got <- plan_go(two, hidden = hidden)
  expect_true(got$rec$correct)
  asked <- got$seen$planner[[1]]
  expect_match(asked, "Fix f and g.", fixed = TRUE)
  expect_match(asked, "R/b.R", fixed = TRUE)
  expect_no_match(paste(asked, got$seen$agents, collapse = "\n"), "HIDDENWORD|secretname|test-a[.]R|[Hh]idden")
  # Names, not what is in the files.
  expect_no_match(asked, "function(x)", fixed = TRUE)
  # A long list is cut, and says so.
  many <- stats::setNames(as.list(rep("x\n", 450)), sprintf("data/f%03d.txt", 1:450))
  asked <- plan_go(two, repo = plan_repo(many))$seen$planner[[1]]
  expect_match(asked, "(54 more not shown)", fixed = TRUE)
})

test_that("the planner's request counts toward the caps, which no plan can raise", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 1)
  got <- plan_go(two, x = plan_client(two, usage = c(50000L, 1000L)))
  expect_equal(got$rec$spent_usd, 5 * 0.051)
  expect_equal(got$rec$swarm_plan_usd, 0.051)
  expect_equal(as.numeric(readLines(file.path(got$dir, "spent_usd.txt"))), got$rec$spent_usd)
  got <- plan_go(two, config = hr_config("automated", budget.max_calls = 4))
  expect_lte(got$rec$calls, 4)
  caps <- vapply(c("add-one", "double"), function(n) {
    as.numeric(readRDS(file.path(got$dir, "parts", n, "config.rds"))$values[["budget.max_calls"]])
  }, 0)
  # Three are left after the plan: one for the first part, then two.
  expect_equal(unname(caps), c(1, 2))
  # The plan took the last call. The tests still judge the task as it is.
  for (plan in list(two, list(parts = list(), why = "w"))) {
    got <- plan_go(plan, config = hr_config("automated", budget.max_calls = 1))
    expect_equal(got$rec$calls, 1)
    expect_false(got$rec$correct)
    expect_equal(got$rec$swarm_started, 0)
    expect_match(got$rec$swarm_note, "budget.max_calls", fixed = TRUE)
  }
})

test_that("a request to stop while the planner works ends the arm", {
  skip_if_no_agent()
  for (plan in list(two, list(parts = list(), why = "w"))) {
    dir <- withr::local_tempdir()
    got <- plan_go(NULL, dir = dir, x = plan_client(plan, hook = function() hr_request_stop(dir)))
    expect_identical(got$rec$status, "stopped")
    expect_false(got$rec$correct)
    expect_length(got$seen$agents, 0L)
  }
})

test_that("the planner's model, client and limits are the person's", {
  skip_if_no_agent()
  expect_error(ag_swarm_planner(1), class = "gr_bad_setting")
  expect_error(ag_swarm_planner(2.5), class = "gr_bad_setting")
  expect_error(ag_swarm_planner(Inf), class = "gr_bad_setting")
  expect_error(ag_swarm_planner(model = 1), class = "gr_bad_setting")
  expect_error(ag_swarm_planner(client = "x"), class = "gr_bad_setting")
  expect_output(print(ag_swarm_planner(3)), "up to 3 agents")
  cfg <- hr_config("automated")
  hash <- function(...) ag_swarm_arm(cfg, ag_swarm_planner(...))$hash
  expect_identical(hash(), hash(4))
  expect_false(identical(hash(), hash(3)))
  expect_false(identical(hash(), hash(model = "other")))
  expect_output(print(ag_swarm_arm(cfg, ag_swarm_planner())), "among up to 4 agents")
  # Its own client answers the plan, and the run's client does the work.
  local_registries()
  hr_register_model("mock-planner", context_window = 128000, max_output = 4096)
  own <- plan_client(two)
  got <- plan_go(list(parts = list(), why = "w"), ag_swarm_planner(model = "mock-planner", client = own$client))
  expect_identical(got$rec$swarm_plan, "divided")
  expect_length(got$seen$planner, 0L)
  # A real planner with no price is refused before anything is sent.
  dir <- withr::local_tempdir()
  real <- hr_client(base_url = "http://127.0.0.1:9", api_key = "none", model = "no-price-model", api = "chat")
  expect_error(plan_go(two, ag_swarm_planner(client = real), dir = dir), class = "ag_unsafe")
  expect_length(list.files(dir), 0L)
})

test_that("an experiment takes a planned swarm beside one agent", {
  skip_if_no_agent()
  cfg <- hr_config("automated")
  x <- plan_client(two)
  tasks <- list(ag_task(plan_repo(), "Fix f and g.", test = "testthat", id = "toy"),
                ag_task(plan_repo(), "Fix g and f.", test = "testthat", id = "other"))
  ex <- hr_experiment(list(one = cfg, swarm = ag_swarm_arm(cfg, ag_swarm_planner())), tasks,
                      ag_experiment_runner(x$client, model = "mock-model"), withr::local_tempdir(), seeds = 1)
  d <- as.data.frame(ex)
  expect_true(all(d$correct))
  expect_identical(d$swarm_plan[d$arm == "swarm"], c("divided", "divided"))
  expect_s3_class(suppressWarnings(hr_experiment_report(ex, "one")), "hr_experiment_report")
})

test_that("a part a model names 'prompt' is a part like any other", {
  plan <- list(why = "two", parts = list(list(name = "prompt", prompt = "Improve the prompt text."),
                                         list(name = "docs", prompt = "Write docs.")))
  got <- harnessr:::ag_swarm_plan_read(plan, 4L)
  expect_null(got$problem)
  expect_identical(lapply(got$parts, `[[`, "prompt"),
                   list(prompt = "Improve the prompt text.", docs = "Write docs."))
  # One part given in place of a list is still refused.
  expect_error(harnessr:::ag_swarm_parts(list(prompt = "Do it.", tests = "testthat"), "toy"),
               "not one part", class = "gr_bad_setting")
})

test_that("the planner sees the whole repository's files when the task names a folder in it", {
  skip_if_no_agent()
  repo <- harnessr:::ag_toy_repo(list("DESCRIPTION" = "Package: toy\n", "R/a.R" = "f <- 1\n",
                                      "tests/testthat/test-a.R" = "1\n", "tests/testthat/test-b.R" = "1\n"))
  listed <- function(task) {
    text <- harnessr:::ag_swarm_plan_text(task, 2L)
    strsplit(sub("^.*\n# The files\n", "", text), "\n", fixed = TRUE)[[1]]
  }
  hidden <- list("tests/testthat/test-a.R" = "2\n")
  top <- listed(ag_task(repo, "Fix f.", hidden = hidden, test = "testthat"))
  expect_identical(top, c("DESCRIPTION", "R/a.R", "tests/testthat/test-b.R"))
  # The folder's own files come first, so a long list is not cut before them.
  expect_identical(listed(ag_task(file.path(repo, "tests"), "Fix f.", hidden = hidden, test = "testthat")),
                   c("tests/testthat/test-b.R", "DESCRIPTION", "R/a.R"))
})

test_that("a planner's limit past the integer range is held at the largest integer", {
  expect_no_warning(p <- ag_swarm_planner(max_agents = 3e9))
  expect_identical(p$max_agents, .Machine$integer.max)
  expect_identical(ag_swarm_planner(max_agents = 3)$max_agents, 3L)
})

test_that("the refusal of a budget that leaves the planner nothing names the cap in plain digits", {
  skip_if_no_agent()
  x <- plan_client(two)
  task <- ag_task(plan_repo(), "Fix f and g.", test = "testthat", id = "toy")
  for (cap in c(100000, 0.00005)) {
    err <- expect_error(
      ag_swarm(task, x$client, hr_config("automated", budget.max_usd = cap), max_usd = cap,
               planner = ag_swarm_planner(), model = "mock-model", dir = withr::local_tempdir()),
      class = "gr_bad_setting")
    expect_match(conditionMessage(err), sprintf("above %s, the dollar cap", format(cap, scientific = FALSE)),
                 fixed = TRUE)
  }
  expect_length(x$seen$planner, 0L)
})
