# test-agent-swarm-tool.R: several agents at once on work of your own, and the
# check that their patches work together. Every agent is scripted, and every
# run is offline; the tests with two workers start two R sessions here.

tool_repo <- function(extra = list()) {
  harnessr:::ag_toy_repo(c(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "R/b.R" = "g <- function(x) x * 1\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" =
      "test_that('both', { expect_equal(f(1), 2); expect_equal(g(2), 4) })\n"), extra))
}

# A client whose agents make the edit a word of their prompt names. It holds
# all it needs, so a worker can use it; `log` counts the requests in a file.
tool_client <- function(log = tempfile("log-"), usage = c(50L, 10L), hook = NULL, plan = NULL) {
  force(log); force(usage); force(hook); force(plan)
  call <- function(...) {
    list(id = "c1", name = "edit", arguments = as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE)))
  }
  fix <- list(ADDER = call(path = "R/a.R", old_text = "x + 0", new_text = "x + 1"),
              WRONG = call(path = "R/a.R", old_text = "x + 0", new_text = "x + 5"),
              DOUBLER = call(path = "R/b.R", old_text = "x * 1", new_text = "x * 2"))
  environment(call) <- globalenv()
  hr_mock_client(function(messages, params) {
    all <- paste(unlist(lapply(messages, `[[`, "content")), collapse = "\n")
    all <- sub("# What the others do.*", "", all)
    use <- list(input = usage[1], output = usage[2])
    if (startsWith(messages[[1]]$content, "You decide how many coding agents")) {
      cat("PLAN\n", file = log, append = TRUE)
      return(gr_result(TRUE, plan, finish_reason = "stop", usage = use))
    }
    word <- names(fix)[vapply(names(fix), grepl, NA, x = all, fixed = TRUE)]
    cat(paste(if (length(word)) word[1] else "NONE", Sys.getpid(), "\n"), file = log, append = TRUE)
    if (!is.null(hook)) hook(word)
    if (any(vapply(messages, function(m) identical(m$role, "tool"), NA)) || !length(word)) {
      return(gr_result(TRUE, "Finished.", finish_reason = "stop", usage = use))
    }
    gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = unname(fix[word]), usage = use)
  })
}
lines_in <- function(f) if (file.exists(f)) length(readLines(f)) else 0L

two_tasks <- function(repo, a = "Make ADDER add one.", b = "Make DOUBLER double.") {
  list(ag_task(repo, a, id = "add"), ag_task(repo, b, id = "double"))
}
small <- function(...) hr_config("automated", budget.max_usd = 1, ...)
here_dir <- function(env = parent.frame()) file.path(withr::local_tempdir(.local_envir = env), "swarm")

test_that("two agents work at once, and their patches are combined and tested", {
  skip_if_no_agent()
  repo <- tool_repo()
  log <- withr::local_tempfile()
  s <- ag_swarm(two_tasks(repo), tool_client(log), small(), here_dir(), max_usd = 2,
                model = "mock-model")
  expect_s3_class(s, "ag_swarm")
  expect_identical(s$task, c("add", "double"))
  expect_identical(s$status, c("submitted", "submitted"))
  expect_identical(s$changed, c(TRUE, TRUE))
  expect_identical(s$files, c("R/a.R", "R/b.R"))
  expect_identical(s$overlaps, c("", ""))
  expect_identical(s$tries, c(1L, 1L))
  expect_true(all(file.exists(file.path(s$run_dir, "report.html"))))
  # In two sessions, neither of them this one.
  pids <- unique(vapply(strsplit(readLines(log), " "), `[`, "", 2))
  expect_length(pids, 2L)
  expect_false(as.character(Sys.getpid()) %in% pids)
  expect_output(print(s), "2 of 2 task(s) finished", fixed = TRUE)
  before <- lines_in(log)
  got <- ag_swarm_combine(s, test = "testthat")
  expect_identical(got$status, "passed")
  expect_identical(got$merged, c("add", "double"))
  expect_length(got$left_out, 0L)
  expect_null(got$delivered)
  expect_output(print(got), "passed: 2 patch(es) merged (add, double)", fixed = TRUE)
  expect_identical(lines_in(log), before)
  # The folder stands for the swarm, and a second check gets its own folder.
  again <- ag_swarm_combine(attr(s, "dir"), test = "testthat", deliver = "branch")
  expect_false(identical(again$run_dir, got$run_dir))
  expect_match(again$delivered$branch, "^harnessr/")
  expect_length(harnessr:::ag_git(c("-C", repo, "status", "--porcelain")), 0L)
})

test_that("patches that touch one file are named, and a conflict makes no branch", {
  skip_if_no_agent()
  repo <- tool_repo()
  tasks <- list(ag_task(repo, "Make ADDER add one.", id = "add"), ag_task(repo, "Be WRONG.", id = "wrong"),
                ag_task(repo, "Make DOUBLER double.", id = "double"))
  s <- ag_swarm(tasks, tool_client(), small(), here_dir(), max_usd = 3, workers = 1, model = "mock-model")
  expect_identical(s$overlaps, c("wrong", "add", ""))
  expect_output(print(s), "also changed by wrong")
  got <- ag_swarm_combine(s, test = "testthat", deliver = "branch")
  expect_identical(got$status, "passed")
  expect_match(got$left_out$wrong, "conflicts in R/a.R")
  expect_null(got$delivered)
  # Naming the tasks accepts the part of the work they are.
  got <- ag_swarm_combine(s, c("add", "double"), test = "testthat", deliver = "branch")
  expect_match(got$delivered$branch, "^harnessr/")
  got <- ag_swarm_combine(s, c("wrong", "double"), test = "testthat", deliver = "branch")
  expect_identical(got$status, "failed")
  expect_null(got$delivered)
  expect_error(ag_swarm_combine(s, "nobody", test = "testthat"), class = "gr_bad_setting")
  expect_error(ag_swarm_combine(s), "Give `test`", class = "gr_bad_setting")
  expect_error(ag_swarm_combine(tempdir()), class = "gr_bad_setting")
})

test_that("the budget holds, and the same call goes on without repeating a run", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 1)
  repo <- tool_repo()
  log <- withr::local_tempfile()
  dir <- here_dir()
  tasks <- c(two_tasks(repo), list(ag_task(repo, "Nothing.", id = "none")))
  # 10.2 cents for a run, which makes two requests.
  go <- function(max_usd, ...) {
    ag_swarm(tasks, tool_client(log, usage = c(50000L, 1000L)), small(), dir, max_usd = max_usd,
             workers = 1, model = "mock-model", ...)
  }
  expect_warning(s <- go(1.05), class = "hr_experiment_budget")
  expect_identical(s$status, c("submitted", "not_started", "not_started"))
  expect_equal(s$spent_usd, c(0.102, 0, 0))
  expect_output(print(s), "not_started  double: raise `max_usd`", fixed = TRUE)
  sent <- lines_in(log)
  s <- go(3)
  expect_identical(s$status, rep("submitted", 3))
  expect_identical(s$changed, c(TRUE, TRUE, FALSE))
  expect_output(print(s), "none: no change was made")
  expect_identical(lines_in(log), sent + 4L)
  expect_equal(attr(s, "spent_usd"), 0.306)
  go(3)
  expect_identical(lines_in(log), sent + 4L)
})

test_that("a task that failed is tried again only when asked, once a call", {
  skip_if_no_agent()
  repo <- tool_repo()
  dir <- here_dir()
  broken <- withr::local_tempfile()
  file.create(broken)
  client <- tool_client(hook = function(word) if ("ADDER" %in% word && file.exists(broken)) stop("no network"))
  go <- function(...) ag_swarm(two_tasks(repo), client, small(), dir, max_usd = 4, workers = 1,
                               model = "mock-model", ...)
  s <- go(retry = "error")
  # A failure of this call waits for the next.
  expect_identical(s$status, c("error", "submitted"))
  expect_identical(s$tries, c(1L, 1L))
  expect_match(s$error[1], "no network")
  expect_true(is.na(s$error[2]))
  expect_output(print(s), "error        add: .*no network")
  got <- ag_swarm_combine(s, test = c(file.path(R.home("bin"), "Rscript"), "-e", "1"), test_parse = "exit",
                          deliver = "branch")
  expect_identical(got$status, "passed")
  expect_match(got$left_out$add, "ended as error")
  expect_null(got$delivered)
  expect_identical(go()$tries, c(1L, 1L))
  expect_identical(go(retry = "error")$tries, c(2L, 1L))
  unlink(broken)
  s <- go(retry = "error")
  expect_identical(s$status, c("submitted", "submitted"))
  expect_identical(s$tries, c(3L, 1L))
  expect_match(s$run_dir[1], "seed-3$")
  expect_identical(go(retry = "error")$tries, c(3L, 1L))
})

test_that("an interrupted swarm goes on from the same commit, and its spend counts", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 1)
  repo <- tool_repo()
  start <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  dir <- here_dir()
  once <- withr::local_tempfile()
  client <- tool_client(usage = c(50000L, 1000L), hook = function(word) {
    if ("DOUBLER" %in% word && !file.exists(once) ) {
      file.create(once)
      stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    }
  })
  go <- function() ag_swarm(two_tasks(repo), client, small(), dir, max_usd = 4, workers = 1, model = "mock-model")
  expect_error(suppressMessages(go()), "interrupted", class = "ag_swarm_interrupted")
  harnessr:::ag_git(c("-C", repo, "commit", "--quiet", "--allow-empty", "-m", "moved on"))
  s <- suppressWarnings(go())
  expect_identical(s$status, c("submitted", "submitted"))
  for (d in s$run_dir) expect_identical(jsonlite::fromJSON(file.path(d, "result.json"))$base_commit, start)
  expect_gte(attr(s, "spent_usd"), 0.204)
})

test_that("an interrupt asks every running agent to stop", {
  # Characters a search pattern would read; Windows allows no * in a name.
  dir <- withr::local_tempdir(if (.Platform$OS.type == "windows") "swarm [a]" else "swarm [a]*")
  run <- function(n) {
    d <- file.path(dir, "runs", "swarm", n, "seed-1")
    dir.create(d, recursive = TRUE)
    d
  }
  going <- run("going")
  done <- run("done")
  file.create(file.path(done, "result.json"))
  expect_message(harnessr:::ag_swarm_halt(dir), "make the same call again")
  expect_true(file.exists(file.path(going, "STOP")))
  expect_false(file.exists(file.path(done, "STOP")))
  # One that resumed by itself has a result.json from before that.
  again <- run("again")
  writeLines('{"status": "error"}', file.path(again, "result.json"))
  saveRDS(list(segment = 1L), file.path(again, "checkpoint.rds"))
  suppressMessages(harnessr:::ag_swarm_halt(dir))
  expect_true(file.exists(file.path(again, "STOP")))
})

test_that("a worker has this session's options, models, tools and prompt sets", {
  skip_if_no_agent()
  local_registries()
  withr::defer(hr_options(old))
  old <- hr_options(offline_only = TRUE, temperature = 0.3)
  hr_register_model("mock-model", context_window = 50000, max_output = 3000, input_usd = 1, output_usd = 2)
  ag_tool("house_rules", function() "Two spaces.", description = "The house rules")
  base <- ag_prompt_set()
  ag_prompt_set("swarm-test", list(repo = paste(base$repo, "SWARMSET")))
  repo <- tool_repo()
  seen <- withr::local_tempfile()
  client <- tool_client(hook = function(word) {
    # One piece, so one write: two workers write here at once, and cat() writes
    # several pieces one by one, which mixed their lines.
    cat(paste0(paste(harnessr::hr_options("offline_only"), harnessr::hr_options("temperature"),
                     harnessr::hr_model_info("mock-model")$output_usd, Sys.getenv("SWARM_OWN")), "\n"),
        file = seen, append = TRUE)
  })
  cfg <- small(tools.extra = "house_rules", prompts.set = "swarm-test")
  s <- ag_swarm(two_tasks(repo), client, cfg, here_dir(), max_usd = 2, model = "mock-model",
                worker_setup = function() {
                  Sys.setenv(SWARM_OWN = "set")
                  # A setup cannot turn a person's own switch off.
                  harnessr::hr_options(offline_only = FALSE)
                })
  expect_identical(s$status, c("submitted", "submitted"))
  expect_true(all(grepl("^TRUE 0.3 2 set", readLines(seen))))
  expect_match(paste(readLines(file.path(s$run_dir[1], "run.json")), collapse = ""), "house_rules")
  # What cannot be sent stops the swarm before a run.
  hr_register("verifier", "mine", fn = function(candidate, ctx) hr_verdict("passed", "ok"))
  log <- withr::local_tempfile()
  expect_error(ag_swarm(two_tasks(repo), tool_client(log), small(verifier.kind = "mine"), here_dir(),
                        max_usd = 2, model = "mock-model"),
               "not registered", class = "hr_experiment_workers")
  expect_identical(lines_in(log), 0L)
})

test_that("a model may divide one task, asked once for a folder", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 1)
  repo <- tool_repo()
  log <- withr::local_tempfile()
  dir <- here_dir()
  plan <- paste0('{"parts": [{"name": "add", "prompt": "Make ADDER add one."},',
                 '{"name": "double", "prompt": "Make DOUBLER double."}], "why": "Two files."}')
  client <- tool_client(log, usage = c(50000L, 1000L), plan = plan)
  hidden <- list("tests/testthat/test-a.R" = "test_that('h', { expect_equal(f(4), 5); expect_equal(g(5), 10) })\n")
  task <- ag_task(repo, "Fix f and g.", test = "testthat", id = "both", hidden = hidden)
  go <- function(max_usd = 4, ...) ag_swarm(task, client, small(), dir, max_usd = max_usd, workers = 1,
                                             model = "mock-model", planner = ag_swarm_planner(3), ...)
  s <- go()
  expect_identical(s$task, c("add", "double"))
  expect_equal(attr(s, "spent_usd"), 5 * 0.051)
  expect_output(print(s), "planner: divided the task")
  # The task's own tests judge the whole, and its hidden ones reached no part.
  got <- ag_swarm_combine(s)
  expect_identical(got$status, "passed")
  expect_match(got$rounds[[1]]$detail, "hidden")
  go()
  expect_identical(sum(readLines(log) == "PLAN"), 1L)
  # Another planner is another swarm.
  expect_error(ag_swarm(task, client, small(), dir, max_usd = 4, model = "mock-model"), class = "ag_swarm_changed")
  # Nothing left for the planner.
  dir <- here_dir()
  expect_error(go(1), "leaves nothing for the planner", class = "gr_bad_setting")
  # One agent for the whole task, with its tests.
  client <- tool_client(plan = '{"parts": [], "why": "Small."}')
  dir <- here_dir()
  s <- go()
  expect_identical(s$task, "both")
  expect_output(print(s), "one agent for the whole task")
})

test_that("a swarm that could not run is refused with nothing sent or written", {
  skip_if_no_agent()
  repo <- tool_repo()
  log <- withr::local_tempfile()
  dir <- here_dir()
  no <- function(tasks = two_tasks(repo), config = small(), max_usd = 3, class = "gr_bad_setting",
                 client = tool_client(log), ...) {
    expect_error(ag_swarm(tasks, client, config, dir, max_usd = max_usd, ...), class = class)
    expect_false(file.exists(dir))
  }
  no(list())
  no(list("a"))
  no(list(ag_task(repo, "a"), ag_task(repo, "b")))
  no(list(ag_task(repo, "a", id = "x"), ag_task(tool_repo(), "b", id = "y")))
  no(max_usd = Inf)
  no(max_usd = 0.5)
  no(workers = 5)
  no(retry = "sometimes")
  no(worker_setup = "x")
  no(planner = ag_swarm_planner())
  no(planner = "x")
  no(config = list(add = small()))
  no(config = hr_config("automated", budget.max_usd = Inf), class = "ag_unsafe")
  no(config = hr_config("laptop", safety.apply_patch = TRUE, budget.max_usd = 1))
  no(config = small(tools.extra = "no_such_tool"), class = "gr_error")
  real <- hr_client(base_url = "http://127.0.0.1:9", api_key = "none", model = "no-price-model", api = "chat")
  no(client = real, class = "ag_unsafe")
  expect_error(ag_swarm(two_tasks(repo), tool_client(log), small(), max_usd = 3), "Give `dir`")
  expect_error(ag_swarm(two_tasks(repo), tool_client(log), small(), dir), "Give `max_usd`")
  # Two starting points.
  first <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  harnessr:::ag_git(c("-C", repo, "commit", "--quiet", "--allow-empty", "-m", "next"))
  no(list(ag_task(repo, "a", id = "x", ref = first), ag_task(repo, "b", id = "y")))
  # A folder with something else in it is left alone.
  other <- withr::local_tempdir()
  writeLines("mine", file.path(other, "notes.txt"))
  expect_error(ag_swarm(two_tasks(repo), tool_client(log), small(), other, max_usd = 3), class = "gr_bad_setting")
  expect_identical(list.files(other), "notes.txt")
  expect_identical(lines_in(log), 0L)
})

test_that("each task may have its own configuration, and a changed one is refused", {
  skip_if_no_agent()
  repo <- tool_repo()
  dir <- here_dir()
  go <- function(config) ag_swarm(two_tasks(repo), tool_client(), config, dir, max_usd = 4, workers = 1,
                                  model = "mock-model")
  s <- go(list(add = small(), double = hr_config("automated", budget.max_usd = 2)))
  caps <- vapply(s$run_dir, function(d) readRDS(file.path(d, "config.rds"))$values[["budget.max_usd"]], 0)
  expect_equal(unname(caps), c(1, 2))
  expect_error(go(small()), class = "ag_swarm_changed")
})

test_that("a real model's patches are combined only in a sandbox that isolates", {
  skip_if_no_agent()
  s <- ag_swarm(two_tasks(tool_repo()), tool_client(), small(), here_dir(), max_usd = 3, workers = 1,
                model = "mock-model")
  # As the run of a real model would have recorded it.
  f <- file.path(s$run_dir[1], "run.json")
  writeLines(sub('"offline": true', '"offline": false', readLines(f)), f)
  expect_error(ag_swarm_combine(s, test = "testthat"), "does not", class = "ag_unsafe")
})

test_that("the files of a patch are read with the old names of moved ones", {
  skip_if_no_agent()
  sb <- ag_sandbox(tool_repo())
  withr::defer(sb$dispose())
  text <- sb$read("R/a.R")
  sb$remove("R/a.R")
  sb$write("R/new name.R", text)
  expect_identical(harnessr:::ag_swarm_files(sb$diff()), c("R/a.R", "R/new name.R"))
  expect_identical(harnessr:::ag_swarm_files(""), character(0))
})

test_that("a key set as an option reaches the workers, and a missing key stops the swarm", {
  local_registries()
  withr::defer(hr_options(old))
  old <- hr_options()
  withr::local_envvar(OPENAI_API_KEY = NA, ANTHROPIC_API_KEY = NA)
  withr::local_options(harnessr.api_key = "sk-FAKE123")
  tasks <- list(a = list(id = "a"))
  configs <- list(a = small())
  seen <- NULL
  setup <- harnessr:::ag_swarm_setup(tasks, configs, tool_client(), "mock-model", NULL,
                                     function() seen <<- getOption("harnessr.api_key"))
  # A worker starts without the option.
  options(harnessr.api_key = NULL)
  setup()
  expect_identical(seen, "sk-FAKE123")

  hr_register_model("real-model", context_window = 50000, max_output = 3000, input_usd = 1, output_usd = 1)
  ready <- function(...) {
    harnessr:::ag_swarm_ready(tasks, configs, hr_client(model = "real-model", ...), "real-model",
                              "container")
  }
  for (api in c("responses", "messages")) {
    options(harnessr.api_key = NULL)
    expect_error(ready(api = api), "No API key", class = "gr_auth_error")
    expect_no_error(ready(api = api, api_key = "sk-own"))
    expect_no_error(ready(api = api, headers = c(`x-gateway` = "abc")))
    options(harnessr.api_key = "sk-FAKE123")
    expect_no_error(ready(api = api))
  }
  # Each API reads its own variable.
  options(harnessr.api_key = NULL)
  Sys.setenv(ANTHROPIC_API_KEY = "sk-ant")
  expect_no_error(ready(api = "messages"))
  expect_error(ready(), class = "gr_auth_error")
  # A blank key that was given is no key, and nothing takes its place.
  Sys.setenv(OPENAI_API_KEY = "sk-other")
  options(harnessr.api_key = "sk-FAKE123")
  for (api in c("responses", "messages")) {
    expect_error(ready(api = api, api_key = ""), "empty `api_key`", class = "gr_auth_error")
    expect_error(ready(api = api, api_key = " "), "No API key", class = "gr_auth_error")
    expect_no_error(ready(api = api, api_key = "", headers = c(`x-gateway` = "abc")))
  }
})

test_that("a planner whose own limit is below the session's reserve is asked", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, reserve_usd = 0.5, reserve_calls = 1000, max_calls = 2000)
  task <- ag_task(tool_repo(), "Fix f and g.", test = "testthat", id = "both")
  client <- tool_client(plan = '{"parts": [], "why": "Small."}')
  dir <- here_dir()
  dir.create(dir)
  got <- harnessr:::ag_swarm_divide(list(plan_usd = 0), dir, task, small(), ag_swarm_planner(3), client,
                                    "mock-model", max_usd = 1.2)
  expect_identical(names(got$tasks), "both")
  expect_length(client$calls(), 1L)
})

test_that("a folder made with another version of a tool is refused, not taken as done", {
  local_registries()
  repo <- tool_repo()
  dir <- here_dir()
  log <- withr::local_tempfile()
  run <- function(fn) {
    ag_tool("score_it", fn, "Scores.")
    ag_swarm(two_tasks(repo), tool_client(log), small(tools.extra = "score_it"), dir, max_usd = 2,
             model = "mock-model")
  }
  run(function(x = 1) "one")
  n <- lines_in(log)
  expect_gt(n, 0L)
  run(function(x = 1) "one")
  expect_identical(lines_in(log), n)
  expect_error(run(function(x = 1) "two"), class = "ag_swarm_changed")
  expect_identical(lines_in(log), n)
})

test_that("a refused call leaves the tasks on file as they were", {
  repo <- tool_repo()
  dir <- here_dir()
  tasks <- function(...) {
    list(ag_task(repo, "Make ADDER add one.", id = "add", ...), ag_task(repo, "Make DOUBLER double.", id = "double"))
  }
  go <- function(tasks) ag_swarm(tasks, tool_client(), small(), dir, max_usd = 5, workers = 1, model = "mock-model")
  s <- go(tasks(protected = "R/b.R"))
  on_file <- function() readRDS(file.path(dir, "swarm.rds"))$tasks
  first <- on_file()
  expect_error(go(c(tasks(), list(ag_task(repo, "More.", id = "more")))), class = "ag_swarm_changed")
  expect_identical(on_file(), first)
  got <- ag_swarm_combine(s, test = "true", test_parse = "exit")
  expect_no_match(paste(got$patch, collapse = "\n"), "x * 2", fixed = TRUE)
  # A call that is accepted adds its task.
  expect_identical(go(c(tasks(protected = "R/b.R"), list(ag_task(repo, "More.", id = "more"))))$task,
                   c("add", "double", "more"))
  expect_setequal(names(on_file()), c("add", "double", "more"))
})

test_that("every planner request that was cut off counts toward the budget", {
  local_registries()
  hr_register_model("mock-model", context_window = 50000, max_output = 1000, input_usd = 1, output_usd = 1)
  repo <- tool_repo()
  dir <- here_dir()
  asked <- 0
  client <- hr_mock_client(function(m, p) {
    asked <<- asked + 1
    stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  })
  go <- function() {
    tryCatch({
      ag_swarm(ag_task(repo, "Fix f and g.", id = "both"), client, small(), dir, max_usd = 4, workers = 1,
               model = "mock-model", planner = ag_swarm_planner(3))
      "ended"
    }, interrupt = function(e) "cut off", error = conditionMessage)
  }
  expect_identical(c(go(), go(), go()), rep("cut off", 3))
  # Three at up to 1 US dollar each, and one more would leave nothing for a run.
  for (i in 1:2) expect_match(go(), "leaves too little")
  expect_identical(asked, 3)
  expect_equal(readRDS(file.path(dir, "swarm.rds"))$plan_usd, 3)
})

test_that("a crash while swarm.rds is saved leaves the one before, and a bad one is named", {
  dir <- here_dir()
  file <- file.path(dir, "swarm.rds")
  task <- structure(list(repo = "r", ref = "HEAD", id = "both", hash = "h"), class = "ag_task")
  local_mocked_bindings(ag_commit_of = function(...) "c1", ag_arm_priced = function(...) NULL,
                        ag_swarm_plan = function(...) NULL, .package = "harnessr")
  kept <- harnessr:::ag_swarm_folder(dir, list(task), NULL)
  divide <- function() {
    harnessr:::ag_swarm_divide(kept, dir, task, small(), ag_swarm_planner(3),
                               hr_mock_client("x"), "mock-model", 4)
  }
  # The disk fills when half of the file is written.
  local({
    local_mocked_bindings(saveRDS = function(object, file, ...) {
      cat("half", file = file)
      stop("the disk is full")
    }, .package = "base")
    expect_error(divide(), "the disk is full")
  })
  expect_identical(readRDS(file), kept)
  expect_identical(harnessr:::ag_swarm_folder(dir, list(task), NULL), kept)
  divide()
  expect_identical(readRDS(file)$whole$id, "both")
  # A process that was killed in a new folder leaves no swarm, and one can start.
  left <- setdiff(list.files(dir, all.files = TRUE, no.. = TRUE), "plan")
  expect_identical(left, "swarm.rds")
  new <- here_dir()
  dir.create(new, recursive = TRUE)
  writeLines("half", file.path(new, ".swarm-1a2b3c.rds"))
  expect_identical(harnessr:::ag_swarm_folder(new, list(task), NULL)$base, "c1")
  # A file cut short is named in the error.
  writeBin(readBin(file, "raw", 60), file)
  expect_error(harnessr:::ag_swarm_folder(dir, list(task), NULL), "swarm.rds", fixed = TRUE)
  expect_error(ag_swarm_combine(dir), "swarm.rds", fixed = TRUE)
})

test_that("a task's configuration given twice to a swarm is refused", {
  two <- list(t1 = hr_config("automated"), t1 = hr_config("automated", budget.max_usd = 0.5))
  expect_error(harnessr:::ag_swarm_configs(two, "t1", 100), "more than one", class = "gr_bad_setting")
})

test_that("a line a crash cut off does not hide what interrupted attempts cost", {
  dir <- withr::local_tempdir()
  cost <- function(...) {
    writeLines(c(...), file.path(dir, "interrupted.jsonl"))
    harnessr:::ag_swarm_interrupted_usd(dir)
  }
  expect_identical(harnessr:::ag_swarm_interrupted_usd(dir), 0)
  whole <- c('{"arm":"swarm","spent_usd":2}', '{"arm":"swarm","spent_usd":3}')
  expect_identical(cost(whole), 5)
  expect_identical(cost(whole[1], '{"arm":"swarm","spe', "", whole[2], '{"arm":"swa'), 5)
  # One that says it does not know leaves the total unknown.
  expect_identical(cost(whole, '{"arm":"swarm","spent_usd":null}'), NA_real_)
})

test_that("each task of a swarm is held at its own dollar cap", {
  local_registries()
  hr_register_model("mock-model", context_window = 50000, max_output = 1000, input_usd = 1, output_usd = 1)
  repo <- tool_repo()
  tasks <- list(ag_task(repo, "Make DOUBLER double.", id = "b"), ag_task(repo, "Nothing.", id = "a"))
  # Each makes two requests at 1 US dollar each, so 2 + 3 of 6 are asked for the second.
  s <- ag_swarm(tasks, tool_client(usage = c(1000000L, 0L)),
                list(b = hr_config("automated", budget.max_usd = 5), a = hr_config("automated", budget.max_usd = 3)),
                here_dir(), max_usd = 6, workers = 1, model = "mock-model")
  expect_equal(s$spent_usd, c(2, 2))
  expect_identical(s$status, c("submitted", "submitted"))
})

test_that("the old name of a moved file is read where git writes it quoted", {
  repo <- tool_repo()
  moved <- function(from, to) {
    paste0("diff --git ", from[1], " ", to[1], "\nsimilarity index 100%\nrename from ", from[2],
           "\nrename to ", to[2], "\n")
  }
  accent <- moved(c('"a/tests/\\303\\251.R"', '"tests/\\303\\251.R"'), c("b/R/n.R", "R/n.R"))
  expect_identical(harnessr:::ag_swarm_files(accent), c("R/n.R", "tests/\u00e9.R"))
  tab <- moved(c('"a/tests/a\\tb.R"', '"tests/a\\tb.R"'), c("b/R/n.R", "R/n.R"))
  expect_identical(harnessr:::ag_swarm_files(tab), c("R/n.R", "tests/a\tb.R"))
  expect_error(harnessr:::ag_step_start(accent, ag_task(repo, "Go on.", id = "t"), "two"),
               "changes a protected file", class = "ag_step_failed")
  # Added, removed, changed and binary files are listed once each, as before.
  sb <- ag_sandbox(repo)
  withr::defer(sb$dispose())
  sb$remove("R/a.R")
  sb$write("R/b.R", "g <- 1\n")
  sb$write("R/new.R", "h <- 1\n")
  writeBin(as.raw(c(1, 0, 2, 255)), file.path(sb$root, "x.bin"))
  expect_identical(harnessr:::ag_swarm_files(sb$diff()), c("R/a.R", "R/b.R", "R/new.R", "x.bin"))
})

test_that("the merged test of a swarm has the longest time limit of its parts and the strictest network", {
  repo <- tool_repo()
  for (limits in list(c(60, 900), c(900, 60))) {
    s <- ag_swarm(two_tasks(repo), tool_client(),
                  list(add = small(tools.timeout_s = limits[1]), double = small(tools.timeout_s = limits[2])),
                  here_dir(), max_usd = 3, workers = 1, model = "mock-model")
    if (limits[1] == 900) {
      # As a run that was allowed the network would have recorded it.
      f <- file.path(s$run_dir[1], "config.rds")
      config <- readRDS(f)
      config$values[["safety.network"]] <- TRUE
      saveRDS(config, f)
    }
    got <- ag_swarm_combine(s, test = "testthat")
    expect_identical(got$status, "passed")
    used <- readRDS(file.path(got$run_dir, "config.rds"))$values
    expect_equal(used[["tools.timeout_s"]], 900)
    expect_false(used[["safety.network"]])
  }
})

test_that("some rows of a swarm say that the cost is of the whole swarm", {
  s <- ag_swarm(two_tasks(tool_repo()), tool_client(), small(), here_dir(), max_usd = 3, workers = 1,
                model = "mock-model")
  attr(s, "spent_usd") <- 3
  first <- function(x) utils::capture.output(print(x))[1]
  expect_match(first(s), "2 of 2 task[(]s[)] finished, 3 US dollars spent$")
  expect_match(first(s[2:1, ]), "3 US dollars spent$")
  expect_match(first(s[1, ]), "1 of 1 task(s) finished, 3 US dollars spent on the whole swarm", fixed = TRUE)
  expect_match(first(s[0, ]), "0 of 0 task(s) finished, 3 US dollars spent on the whole swarm", fixed = TRUE)
})

test_that("a watch hears of the requests of agents in worker processes", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", context_window = 128000, max_output = 4096,
                    input_usd = 1, output_usd = 1)
  repo <- tool_repo()
  log <- withr::local_tempfile()
  heard <- list()
  s <- hr_watch(
    ag_swarm(two_tasks(repo), tool_client(log, usage = c(50000L, 1000L)), small(), here_dir(),
             max_usd = 2, workers = 2, model = "mock-model"),
    listener = function(e) heard[[length(heard) + 1L]] <<- e)
  expect_identical(s$status, c("submitted", "submitted"))
  asked <- Filter(function(e) e$event == "end" && !is.null(e[["usd"]]), heard)
  expect_length(asked, lines_in(log))
  last <- heard[[length(heard)]]
  expect_identical(last$event, "run_end")
  expect_identical(last$calls, lines_in(log))
  expect_equal(last$usd_total, attr(s, "spent_usd"))
  expect_identical(vapply(heard, function(e) e$seq, 1L), seq_along(heard))
  expect_identical(sum(vapply(heard, function(e) e$event, "") == "run_start"), 1L)
  # A tool call is reported too, and is no request.
  expect_true(any(vapply(heard, function(e) e$event == "end" && is.null(e[["usd"]]), NA)))
})

test_that("a merge whose test fails says so, and is no run of an agent", {
  skip_if_no_agent()
  repo <- tool_repo()
  dir <- here_dir()
  tasks <- list(ag_task(repo, "Be WRONG.", id = "wrong"), ag_task(repo, "Make DOUBLER double.", id = "double"))
  s <- ag_swarm(tasks, tool_client(), small(), dir, max_usd = 2, workers = 1, model = "mock-model")
  got <- ag_swarm_combine(s, test = "testthat")
  out <- capture.output(print(got))
  expect_true("  the tests: failed" %in% out)
  runs <- ag_diagnose(dir)$runs
  expect_identical(nrow(runs), 2L)
  expect_true(all(runs$steps > 0))
  # Asked for by its own folder, it is read.
  expect_identical(nrow(ag_diagnose(got$run_dir)$runs), 1L)
})

test_that("a swarm says once that changes are not committed", {
  skip_if_no_agent()
  repo <- tool_repo()
  writeLines("f <- function(x) x + 9", file.path(repo, "R", "a.R"))
  dir <- here_dir()
  said <- character(0)
  go <- function() withCallingHandlers(
    ag_swarm(two_tasks(repo), tool_client(), small(), dir, max_usd = 2, workers = 1, model = "mock-model"),
    message = function(m) {
      said <<- c(said, conditionMessage(m))
      invokeRestart("muffleMessage")
    })
  go()
  expect_length(grep("not committed", said), 1L)
})
