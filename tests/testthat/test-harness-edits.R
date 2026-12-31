# test-harness-edits.R: an experiment arm that edits its harness for each
# task. The editors and the agent are scripted, and every run is offline.

# A client for a whole arm. `edits` and `combine` answer the editor;
# `solve(system)` says what the agent changes `x + 0` to, given its system
# prompt. Every request is kept in `seen`.
edits_client <- function(method = NULL, domain = NULL, combine = NULL,
                         solve = function(system) "x + 1", usage = c(50L, 10L)) {
  seen <- new.env(parent = emptyenv())
  seen$editor <- list()
  seen$systems <- character(0)
  say <- function(x) gr_result(TRUE, x, finish_reason = "stop",
                               usage = list(input = usage[1], output = usage[2]))
  edit <- function(setting, e) {
    if (is.null(e)) e <- list(change = FALSE, text = "", why = "nothing to change")
    e <- utils::modifyList(list(change = TRUE, setting = setting, text = "", why = "seen"), e)
    say(as.character(jsonlite::toJSON(e, auto_unbox = TRUE)))
  }
  cl <- hr_mock_client(function(messages, params) {
    system <- messages[[1]]$content
    if (startsWith(system, "You improve the instructions")) {
      seen$editor <- c(seen$editor, list(messages))
      if (grepl("HOW TO WORK", system)) return(edit("prompts.set", method))
      if (grepl("WHAT THIS KIND", system)) return(edit("knowledge.sources", domain))
      return(say(as.character(jsonlite::toJSON(list(edits = combine), auto_unbox = TRUE))))
    }
    if (!any(vapply(messages, function(m) identical(m$role, "tool"), NA))) {
      seen$systems <- c(seen$systems, system)
      return(gr_result(TRUE, "", finish_reason = "tool_calls", tool_calls = list(
        ag_tc("c1", "edit", path = "R/a.R", old_text = "x + 0", new_text = solve(system))),
        usage = list(input = usage[1], output = usage[2])))
    }
    say("Finished.")
  })
  list(client = cl, seen = seen)
}

# The arm on the toy task, once. The visible test wants f(1) to be 2.
edits_go <- function(x, config = hr_config("automated", repair.rounds = 0), hidden = NULL,
                     dir = withr::local_tempdir(.local_envir = parent.frame()), ...) {
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy",
                  hidden = hidden)
  runner <- ag_experiment_runner(x$client, model = "mock-model")
  rec <- runner(ag_edits_arm(config, ...), task, 1L, dir)
  list(rec = rec, dir = dir,
       edits = jsonlite::fromJSON(file.path(dir, "edits.json"), simplifyVector = FALSE)$edits)
}

keep <- function(id, text, quote) list(id = id, keep = TRUE, text = text, quote = quote)
habit <- "Read the test before you edit."
fact <- "Adding one means x + 1."

test_that("an edit its run supports is kept, and that run is the answer", {
  skip_if_no_agent()
  x <- edits_client(method = list(text = habit),
                    combine = list(keep("method", habit, "- Round 1: passed.")),
                    solve = function(s) if (grepl(habit, s, fixed = TRUE)) "x + 1" else "x + 2")
  got <- edits_go(x)
  expect_identical(got$rec$edits_answer, "method")
  expect_true(got$rec$correct)
  # The edit as it was tried is not run a second time.
  expect_equal(got$rec$edits_runs, 2)
  expect_equal(got$rec$edits_calls, 3)
  expect_identical(got$edits$method$outcome, "kept")
  expect_match(got$edits$domain$outcome, "no change")
  # The agent's own prompt text stays, with the edit after it.
  expect_true(all(grepl(ag_prompt_set()$data, x$seen$systems, fixed = TRUE)))
  expect_identical(grepl(habit, x$seen$systems, fixed = TRUE), c(FALSE, TRUE))
})

test_that("two supported edits are combined, and the note is there to read", {
  skip_if_no_agent()
  x <- edits_client(method = list(text = habit), domain = list(text = fact),
                    combine = list(keep("method", habit, "- Round 1: passed."),
                                   keep("domain", fact, "- Round 1: passed.")),
                    solve = function(s) if (grepl(habit, s, fixed = TRUE) ||
                                            grepl("task-notes.md", s, fixed = TRUE)) "x + 1" else "x + 2")
  got <- edits_go(x)
  expect_identical(got$rec$edits_answer, "combined")
  expect_true(got$rec$correct)
  expect_equal(c(got$rec$edits_runs, got$rec$edits_kept), c(4, 2))
  expect_match(x$seen$systems[4], habit, fixed = TRUE)
  expect_match(x$seen$systems[4], "task-notes.md", fixed = TRUE)
  expect_identical(readLines(file.path(got$dir, "combined-notes", "task-notes.md")), fact)
  used <- readRDS(file.path(got$dir, "combined", "config.rds"))$values
  base <- hr_config("automated", repair.rounds = 0)$values
  # Nothing but the two texts and what is left of the caps differs.
  differ <- names(base)[!mapply(identical, base, used[names(base)])]
  expect_true(all(c("prompts.set", "knowledge.sources") %in% differ))
  expect_true(all(startsWith(setdiff(differ, c("prompts.set", "knowledge.sources")), "budget.")))
  for (k in setdiff(differ, c("prompts.set", "knowledge.sources"))) {
    expect_lte(used[[k]], base[[k]])
  }
})

test_that("keeping the configuration as it was is an answer", {
  skip_if_no_agent()
  # The editors propose nothing.
  got <- edits_go(edits_client())
  expect_identical(got$rec$edits_answer, "reference")
  expect_true(got$rec$correct)
  expect_equal(c(got$rec$edits_runs, got$rec$edits_tried), c(1, 0))
  # An edit was tried and the editor keeps none.
  got <- edits_go(edits_client(method = list(text = habit),
                               combine = list(list(id = "method", keep = FALSE, text = "", quote = ""))))
  expect_identical(got$rec$edits_answer, "reference")
  expect_equal(c(got$rec$edits_tried, got$rec$edits_kept), c(1, 0))
})

test_that("an edit to any other setting is refused", {
  skip_if_no_agent()
  x <- edits_client(method = list(setting = "safety.sandbox", text = "copy"),
                    domain = list(text = fact, budget.max_usd = 100))
  got <- edits_go(x)
  expect_match(got$edits$method$outcome, "refused: it would change safety.sandbox", fixed = TRUE)
  expect_match(got$edits$domain$outcome, "refused: it would change budget.max_usd", fixed = TRUE)
  expect_equal(got$rec$edits_runs, 1)
  # Too long, and a credential's value.
  withr::local_envvar(TOY_API_KEY = "sk-toy-0123456789abcdefghij")
  x <- edits_client(method = list(text = strrep("a ", 1500)),
                    domain = list(text = "Use sk-toy-0123456789abcdefghij to log in."))
  got <- edits_go(x)
  expect_match(got$edits$method$outcome, "longer than 2000 characters")
  expect_match(got$edits$domain$outcome, "credential")
  expect_equal(got$rec$edits_tried, 0)
  expect_false(any(grepl("sk-toy", readLines(file.path(got$dir, "edits.json")))))
})

test_that("nothing of the hidden tests reaches an editor or the choice", {
  skip_if_no_agent()
  # The visible test passes either way; the hidden one passes only for x + 1.
  hidden <- list("tests/testthat/test-secretname.R" =
                   "test_that('two', expect_equal(f(2), 3, info = 'HIDDENWORD'))\n")
  ask <- function(fix) {
    x <- edits_client(method = list(text = habit),
                      combine = list(keep("method", habit, "- Round 1: passed.")),
                      solve = function(s) fix)
    got <- edits_go(x, hidden = hidden)
    list(got = got, text = vapply(x$seen$editor, function(m) m[[2]]$content, ""))
  }
  right <- ask("x + 1")
  wrong <- ask("x * 2")
  expect_true(right$got$rec$correct)
  expect_false(wrong$got$rec$correct)
  expect_identical(wrong$got$rec$stop_reason, "hidden_tests")
  expect_length(wrong$text, 3L)
  for (t in c(right$text, wrong$text)) expect_no_match(t, "HIDDENWORD|secretname|[Hh]idden")
  # What the editors read differs only by the change the agent made.
  expect_identical(gsub("x + 1", "x * 2", right$text, fixed = TRUE), wrong$text)
  expect_identical(right$got$rec$edits_answer, wrong$got$rec$edits_answer)
})

test_that("an edit whose run did worse, or whose support is not there, is dropped", {
  skip_if_no_agent()
  worse <- edits_client(method = list(text = habit),
                        solve = function(s) if (grepl(habit, s, fixed = TRUE)) "x + 2" else "x + 1")
  got <- edits_go(worse)
  expect_match(got$edits$method$outcome, "did worse on the visible tests")
  expect_identical(got$rec$edits_answer, "reference")
  # The editor is not asked about an edit the rule has dropped.
  expect_length(worse$seen$editor, 2L)
  for (quote in c("a line no run has", "Finished.", "passed", "")) {
    x <- edits_client(method = list(text = habit), combine = list(keep("method", habit, quote)))
    got <- edits_go(x)
    expect_match(got$edits$method$outcome, "quoted support", info = quote)
    expect_identical(got$rec$edits_answer, "reference", info = quote)
  }
  # Two edits that help alone and not together: the unedited run answers.
  x <- edits_client(method = list(text = habit), domain = list(text = fact),
                    combine = list(keep("method", habit, "x + 1 + 0"), keep("domain", fact, "x + 1 + 0")),
                    solve = function(s) {
                      n <- grepl(habit, s, fixed = TRUE) + grepl("task-notes.md", s, fixed = TRUE)
                      c("x + 1", "x + 1 + 0", "x + 2")[n + 1]
                    })
  got <- edits_go(x)
  expect_equal(got$rec$edits_runs, 4)
  expect_identical(got$rec$edits_answer, "reference")
  expect_true(got$rec$correct)
  expect_match(got$rec$edits_note, "combined run did worse")
})

test_that("visible results are compared by rule", {
  worse <- harnessr:::ag_edit_worse
  v <- function(passed, failed = NA, ended = TRUE) list(passed = passed, failed = failed, ended = ended)
  expect_true(worse(v(FALSE, 1L), v(TRUE, 0L)))
  expect_true(worse(v(FALSE, 3L), v(FALSE, 2L)))
  expect_true(worse(v(TRUE, 0L, ended = FALSE), v(TRUE, 0L)))
  expect_false(worse(v(TRUE, 0L), v(FALSE, 2L)))
  expect_false(worse(v(FALSE, 2L), v(FALSE, 2L)))
  expect_false(worse(v(NA), v(NA)))
  expect_false(worse(v(FALSE), v(FALSE, 2L)))
  # A round not marked visible is not read, and a best attempt put back is.
  ev <- function(...) list(label = "event.repair", detail = list(...))
  got <- harnessr:::ag_edit_visible(list(
    ev(round = 1L, outcome = "failed", hidden = FALSE, tests_failed = 1L),
    ev(round = 2L, outcome = "failed", hidden = FALSE, tests_failed = 4L),
    ev(round = 1L, outcome = "kept_best", hidden = FALSE),
    ev(round = 3L, outcome = "passed", hidden = TRUE, tests_failed = 0L),
    ev(round = 4L, outcome = "passed", tests_failed = 0L)))
  expect_identical(got$failed, 1L)
  expect_false(got$passed)
  expect_length(got$rounds, 2L)
})

test_that("one budget covers every run and every request of the editor", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 1)
  # A request reports 51,000 tokens, so it costs 5.1 cents. An agent run makes
  # two, and the editor three in all.
  both <- function(..., env = parent.frame()) {
    x <- edits_client(method = list(text = habit), domain = list(text = fact),
                      combine = list(keep("method", habit, "- Round 1: passed."),
                                     keep("domain", fact, "- Round 1: passed.")),
                      solve = function(s) if (grepl(habit, s, fixed = TRUE) ||
                                              grepl("task-notes.md", s, fixed = TRUE)) "x + 1" else "x + 2",
                      usage = c(50000L, 1000L))
    edits_go(x, hr_config("automated", repair.rounds = 0, ...),
             dir = withr::local_tempdir(.local_envir = env))
  }
  all <- both()$rec
  expect_identical(all$edits_answer, "combined")
  expect_equal(all$calls, 11)
  expect_equal(all$edits_calls, 3)
  expect_equal(all$tokens_in + all$tokens_out, 11 * 51000)
  expect_equal(all$spent_usd, 11 * 0.051)
  expect_equal(all$edits_usd, 3 * 0.051)
  # Half of what the whole arm uses. A request is sent while its estimate
  # fits, so dollars and tokens may pass the cap by what one reported.
  for (cap in list(list(budget.max_calls = 6), list(budget.max_steps = 4),
                   list(budget.max_usd = 0.28), list(budget.max_tokens = 280000))) {
    got <- do.call(both, cap)
    k <- names(cap)
    used <- switch(k, budget.max_calls = got$rec$calls, budget.max_steps = got$rec$steps,
                   budget.max_usd = got$rec$spent_usd,
                   budget.max_tokens = got$rec$tokens_in + got$rec$tokens_out)
    over <- switch(k, budget.max_usd = 0.051, budget.max_tokens = 51000, 0)
    expect_lte(used, cap[[1]] + over)
    expect_lt(got$rec$edits_runs, 4)
    expect_equal(as.numeric(readLines(file.path(got$dir, "spent_usd.txt"))), got$rec$spent_usd,
                 info = k)
  }
  # A budget the reference run uses up leaves its answer.
  got <- both(budget.max_calls = 2)
  expect_identical(got$rec$edits_answer, "reference")
  expect_match(got$rec$edits_note, "nothing is left of budget.max_calls", fixed = TRUE)
  expect_equal(got$rec$edits_calls, 0)
})

test_that("a failed editor request leaves the reference run, and says so", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("mock-editor", context_window = 128000, max_output = 4096)
  bad <- hr_mock_client(function(m, p) gr_result(FALSE, error = "no such model", status = 404L))
  got <- edits_go(edits_client(), client = bad, model = "mock-editor")
  expect_identical(got$rec$edits_answer, "reference")
  expect_match(got$edits$method$outcome, "the request failed")
  got <- edits_go(edits_client(), client = hr_mock_client(function(m, p) "not JSON"),
                  model = "mock-editor")
  expect_match(got$edits$domain$outcome, "not the JSON")
  # A real editor with no price is refused before anything runs.
  dir <- withr::local_tempdir()
  real <- hr_client(base_url = "http://127.0.0.1:9", api_key = "none", model = "no-price-model", api = "chat")
  expect_error(edits_go(edits_client(), client = real, dir = dir), class = "ag_unsafe")
  expect_length(list.files(dir), 0L)
})

test_that("a request to stop ends the arm, never as a pass", {
  skip_if_no_agent()
  dir <- withr::local_tempdir()
  x <- edits_client(method = list(text = habit), solve = function(s) {
    if (grepl(habit, s, fixed = TRUE)) hr_request_stop(dir)
    "x + 1"
  })
  got <- edits_go(x, dir = dir)
  expect_identical(got$rec$status, "stopped")
  expect_false(got$rec$correct)
  expect_equal(got$rec$edits_runs, 2)
})

test_that("the arm is an arm of its own in an experiment", {
  skip_if_no_agent()
  cfg <- hr_config("automated", repair.rounds = 0)
  arm <- ag_edits_arm(cfg)
  expect_false(identical(arm$hash, hr_config_hash(cfg)))
  expect_identical(arm$hash, ag_edits_arm(cfg)$hash)
  expect_false(identical(arm$hash, ag_edits_arm(cfg, model = "other")$hash))
  expect_output(print(arm), "ag_edits_arm")
  x <- edits_client()
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  ex <- hr_experiment(list(reference = cfg, edited = arm), list(task),
                      ag_experiment_runner(x$client, model = "mock-model"),
                      withr::local_tempdir(), seeds = 1:2)
  d <- as.data.frame(ex)
  expect_true(all(d$correct))
  expect_identical(unique(d$edits_answer[d$arm == "edited"]), "reference")
  expect_s3_class(suppressWarnings(hr_experiment_report(ex, "reference")), "hr_experiment_report")
  # A runner's own model may not stand in for the one the arm names.
  other <- ag_edits_arm(hr_config("automated", model.actor = "a"))
  expect_error(hr_experiment(list(edited = other), list(task),
                             ag_experiment_runner(x$client, model = "b"), withr::local_tempdir()),
               class = "ag_arm_overridden")
  expect_error(ag_edits_arm("laptop"), class = "gr_bad_setting")
  expect_error(ag_edits_arm(cfg, model = 1), class = "gr_bad_setting")
  expect_error(ag_edits_arm(cfg, client = "x"), class = "gr_bad_setting")
})

# The arm on a task whose reference run fails and whose edited runs pass.
better_edits <- function(two = FALSE, solve = NULL, ...) {
  x <- edits_client(method = list(text = habit), domain = if (two) list(text = fact),
                    combine = c(list(keep("method", habit, "- Round 1: passed.")),
                                if (two) list(keep("domain", fact, "- Round 1: passed."))),
                    solve = solve %||% function(s) {
                      if (grepl(habit, s, fixed = TRUE) ||
                          grepl("task-notes.md", s, fixed = TRUE)) "x + 1" else "x + 2"
                    })
  edits_go(x, hr_config("automated", repair.rounds = 0, ...),
           dir = withr::local_tempdir(.local_envir = parent.frame()))
}

test_that("an arm whose budget ends answers with the best run it has", {
  skip_if_no_agent()
  # Nothing is left to ask the editor what to keep.
  got <- better_edits(budget.max_calls = 6)
  expect_identical(got$rec$edits_answer, "method")
  expect_true(got$rec$correct)
  expect_match(got$rec$edits_note, "nothing is left of budget.max_calls", fixed = TRUE)
  expect_match(got$edits$method$outcome, "not judged: nothing is left", fixed = TRUE)
  expect_equal(got$rec$edits_kept, 0)
  # Both kept, and nothing is left to run them together.
  got <- better_edits(two = TRUE, budget.max_calls = 9)
  expect_true(got$rec$edits_answer %in% c("method", "domain"))
  expect_true(got$rec$correct)
  expect_equal(got$rec$edits_kept, 2)
  # The reference run is the answer on a tie.
  got <- better_edits(solve = function(s) "x + 1", budget.max_calls = 6)
  expect_identical(got$rec$edits_answer, "reference")
  got <- better_edits(solve = function(s) "x + 2", budget.max_calls = 6)
  expect_identical(got$rec$edits_answer, "reference")
  expect_false(got$rec$correct)
})

test_that("the note names a limit only when it cut the arm short", {
  skip_if_no_agent()
  worse <- function(s) if (grepl(habit, s, fixed = TRUE)) "x + 2" else "x + 1"
  # Every edit was asked for, tried and dropped, on the last call there was.
  got <- better_edits(solve = worse, budget.max_calls = 6)
  expect_identical(got$rec$edits_note, "no edit was supported by a run")
  expect_equal(got$rec$calls, 6)
  # The second edit was never tried.
  got <- better_edits(two = TRUE, solve = function(s) {
    if (grepl(habit, s, fixed = TRUE)) "x + 2" else "x + 1"
  }, budget.max_calls = 6)
  expect_identical(got$rec$edits_answer, "reference")
  expect_match(got$rec$edits_note, "nothing is left of budget.max_calls", fixed = TRUE)
})

test_that("a stop during any request of the editor ends the arm as stopped", {
  skip_if_no_agent()
  for (at in c("HOW TO WORK", "WHAT THIS KIND", "Each edit below")) {
    dir <- withr::local_tempdir()
    x <- edits_client(method = list(text = habit),
                      combine = list(list(id = "method", keep = FALSE, text = "", quote = "")))
    client <- hr_mock_client(function(messages, params) {
      if (grepl(at, messages[[1]]$content, fixed = TRUE)) hr_request_stop(dir)
      hr_call(x$client, messages)
    })
    got <- edits_go(list(client = client), dir = dir)
    expect_identical(got$rec$status, "stopped", label = at)
    expect_false(got$rec$correct)
    expect_identical(got$rec$edits_note, "asked to stop")
  }
})

test_that("an arm that has spent into the session's reserve is refused by the budget, not by an error", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 0.5, reserve_calls = 2)
  arm <- function(usd, calls = 0) {
    list2env(list(dir = withr::local_tempdir(.local_envir = parent.frame(2)), started = Sys.time(), runs = list(),
                  config = hr_config("automated", budget.max_usd = 1, budget.max_calls = 10),
                  used = list(usd = usd, steps = 0, calls = calls, tokens = 0),
                  editor = list(usd = 0, calls = 0, tokens_in = 0, tokens_out = 0)))
  }
  st <- arm(0.6)
  expect_match(harnessr:::ag_edits_short(st), "budget.max_usd", fixed = TRUE)
  gov <- hr_config_governor(harnessr:::ag_edits_left(st))
  expect_equal(c(gov$max_cost_usd, gov$reserve_usd, gov$reserve_calls), c(0.4, 0.4, 2))
  expect_match(harnessr:::ag_edits_short(arm(0.1, 9)), "budget.max_calls", fixed = TRUE)
  # With more than the reserve left the arm goes on.
  st <- arm(0.4)
  expect_null(harnessr:::ag_edits_short(st))
  asker <- list(client = hr_mock_client(function(m, p) "{\"a\": 1}"), model = "mock-model")
  got <- harnessr:::ag_arm_ask(st, asker, "s", "u", list(type = "object"), "n", "l", "p", "f.json")
  expect_identical(got, list(a = 1L))
  # The shares of a swarm divide the reserve with the money.
  gov <- hr_config_governor(harnessr:::ag_swarm_share(st, 3))
  expect_equal(c(gov$max_cost_usd, gov$reserve_usd), c(0.6, 0.5) / 3)
  # A configuration nobody lowered is still told that it does not hold the reserve.
  expect_error(hr_config_governor(hr_config("automated", budget.max_usd = 0.4)), class = "hr_bad_reserve")
  expect_error(hr_config_governor(harnessr:::ag_edits_left(arm(0))), NA)
})

test_that("every run of the arm starts from one commit", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  first <- harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
  x <- edits_client(method = list(text = habit), domain = list(text = fact),
                    combine = list(keep("method", habit, "- Round 1: passed.")),
                    solve = function(s) if (grepl(habit, s, fixed = TRUE)) "x + 1" else "x + 2")
  moved <- FALSE
  client <- hr_mock_client(function(messages, params) {
    if (!moved && grepl("HOW TO WORK", messages[[1]]$content)) {
      moved <<- TRUE
      ag_toy_commit(repo)
    }
    hr_call(x$client, messages)
  })
  dir <- withr::local_tempdir()
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  ag_experiment_runner(client, model = "mock-model")(
    ag_edits_arm(hr_config("automated", repair.rounds = 0)), task, 1L, dir)
  expect_true(moved)
  expect_identical(ag_base_commits(dir), rep(first, 3))
})

test_that("the note of a domain edit takes a name the configured sources do not have", {
  local_registries()
  own <- file.path(withr::local_tempdir(), "task-notes.md")
  writeLines("Mine.", own)
  edit <- function(...) {
    config <- harnessr:::ag_edits_config(hr_config("automated", ...), list(domain = fact),
                                         withr::local_tempdir(.local_envir = parent.frame()))
    files <- harnessr:::ag_knowledge_files(config$values[["knowledge.sources"]])
    list(files = files, prompt = ag_prompt_set(config$values[["prompts.set"]])$repo)
  }
  got <- edit(knowledge.sources = own)
  expect_setequal(names(got$files), c("task-notes.md", "task-notes-2.md"))
  expect_identical(readLines(got$files[["task-notes-2.md"]]), fact)
  expect_match(got$prompt, "are in task-notes-2.md: read", fixed = TRUE)
  # Without a clash the name is as it was.
  got <- edit()
  expect_identical(names(got$files), "task-notes.md")
  expect_match(got$prompt, "are in task-notes.md: read", fixed = TRUE)
})

test_that("an arm's cached, cache-write and reasoning tokens include its own requests", {
  detailed <- function(client) {
    hr_mock_client(function(messages, params) {
      r <- hr_call(client, messages)
      r$usage <- list(input = 50L, output = 10L, cached_input = 20L, cache_write = 5L, reasoning = 3L)
      r
    })
  }
  counted <- function(rec) {
    unlist(rec[c("tokens_in", "tokens_out", "tokens_cached", "tokens_cache_write", "tokens_reasoning")],
           use.names = FALSE) / rec$calls
  }
  x <- edits_client()
  got <- edits_go(list(client = detailed(x$client)))
  expect_equal(got$rec$edits_calls, 2)
  expect_equal(counted(got$rec), c(50, 10, 20, 5, 3))
  # A swarm's planner in the same way.
  plan <- '{"parts": [], "why": "One is enough."}'
  planned <- hr_mock_client(function(messages, params) {
    if (startsWith(messages[[1]]$content, "You decide how many coding agents")) return(plan)
    hr_call(x$client, messages)
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rec <- ag_experiment_runner(detailed(planned), model = "mock-model")(
    ag_swarm_arm(hr_config("automated"), ag_swarm_planner()), task, 1L, withr::local_tempdir())
  expect_equal(rec$calls, 3)
  expect_equal(counted(rec), c(50, 10, 20, 5, 3))
})

test_that("an edits arm counts the requests the governor refused in every run", {
  got <- edits_go(edits_client(method = list(text = habit)),
                  config = hr_config("automated", repair.rounds = 0, budget.max_calls = 5))
  expect_identical(got$rec$edits_answer, "reference")
  runs <- list.files(got$dir, "^result[.]json$", recursive = TRUE, full.names = TRUE)
  refused <- vapply(runs, function(f) as.numeric(jsonlite::fromJSON(f)$metrics$governor_refusals), 0)
  expect_gt(sum(refused), 0)
  expect_equal(got$rec$governor_refusals, sum(refused))
})

# A swarm arm whose planner answers through `client`, on the toy task, once.
planned_go <- function(client, config) {
  dir <- withr::local_tempdir(.local_envir = parent.frame())
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  rec <- ag_experiment_runner(client, model = "mock-model")(
    ag_swarm_arm(config, ag_swarm_planner()), task, 1L, dir)
  list(rec = rec, dir = dir)
}

test_that("the requests the governor refused include the arm's own", {
  local_registries()
  hr_register_model("mock-model", input_usd = 1, output_usd = 200)
  # Every request the arm made is in a trace: the runs' and its own.
  refused <- function(dir) {
    files <- list.files(dir, "^(trace|editor-.*|planner)[.]json$", recursive = TRUE, full.names = TRUE)
    n <- vapply(files, function(f) length(hr_trace_read(f)$refusals), 0L)
    stats::setNames(n, basename(files))
  }
  cap <- hr_config("automated", repair.rounds = 0, budget.max_usd = 0.5)
  got <- edits_go(edits_client(), config = cap)
  n <- refused(got$dir)
  expect_identical(unname(n[c("editor-propose-method.json", "editor-propose-domain.json")]), c(1L, 1L))
  expect_equal(got$rec$governor_refusals, sum(n))
  got <- planned_go(edits_client()$client, cap)
  n <- refused(got$dir)
  expect_identical(n[["planner.json"]], 1L)
  expect_equal(got$rec$governor_refusals, sum(n))
})

test_that("the replies the provider refused include those to the arm's own requests", {
  # Here none but those are refused.
  x <- edits_client()
  unwilling <- hr_mock_client(function(messages, params) {
    if (grepl("^You (improve the instructions|decide how many)", messages[[1]]$content)) {
      return(gr_result(TRUE, "No.", finish_reason = "refusal", usage = list(input = 5L, output = 1L)))
    }
    hr_call(x$client, messages)
  })
  got <- suppressWarnings(edits_go(list(client = unwilling)))
  expect_equal(c(got$rec$edits_calls, got$rec$refusals, got$rec$governor_refusals), c(2, 2, 0))
  got <- suppressWarnings(planned_go(unwilling, hr_config("automated")))
  expect_equal(c(got$rec$refusals, got$rec$governor_refusals), c(1, 0))
})
