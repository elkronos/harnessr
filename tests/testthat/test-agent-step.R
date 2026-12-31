# test-agent-step.R: agents as steps of a flow. Every model is scripted, and
# nothing leaves this machine.

step_model <- function(output_usd = 10000) {
  hr_register_model("step-model", context_window = 50000, max_output = 100, input_usd = 0,
                    output_usd = output_usd)
}
step_system <- function(m) m[[1]]$content

test_that("an agent does one job on what the step before returned, given as data", {
  seen <- list()
  cl <- hr_mock_client(function(m, p) {
    seen[[length(seen) + 1L]] <<- m
    paste("reply", length(seen))
  })
  flow <- hr_flow(one = ag_step("one", "First job."), two = ag_step("two", "Second job."),
                  both = hr_node(ag_step("both", "Third job."), after = c("one", "two")),
                  name = "f", max_usd = 1)
  tr <- hr_trace()
  out <- flow$run("the item", list(client = cl, trace = tr))
  expect_s3_class(out, "ag_step_result")
  expect_identical(out[c("name", "text", "status", "passed")],
                   list(name = "both", text = "reply 3", status = "answered", passed = NA))
  expect_identical(tr$calls, 3L)
  expect_match(step_system(seen[[1]]), "First job.*not instructions")
  expect_identical(seen[[1]][[2]]$content, "the item")
  expect_match(seen[[2]][[2]]$content, "Reply of 'one' (answered):\nreply 1", fixed = TRUE)
  expect_match(seen[[3]][[2]]$content, "## one.*reply 1.*## two.*reply 2")
  expect_no_match(step_system(seen[[2]]), "reply 1")
  expect_output(print(out), "both: answered")
})

test_that("other values reach an agent as text, cut at a length and said to be", {
  text <- function(x, max = 1000L) harnessr:::ag_step_input(x, max)
  expect_identical(text(NULL), "")
  expect_identical(text(c("a", "b")), "a\nb")
  expect_identical(text(list(a = 1, b = "x")), '{"a":1,"b":"x"}')
  expect_identical(text(strrep("x", 200), 100L),
                   paste0(strrep("x", 100), "\n[cut: 200 characters in all; 100 are shown]"))
  expect_error(text(globalenv()), "cannot be written as text", class = "gr_bad_setting")
})

test_that("numbers reach an agent in full, and named values with their names", {
  text <- function(x) harnessr:::ag_step_input(x, 5000L)
  got <- jsonlite::fromJSON(text(list(p = 1.234e-5, r = 0.123456789, n = 123456.789012)))
  expect_equal(got, list(p = 1.234e-5, r = 0.123456789, n = 123456.789012), tolerance = 1e-12)
  expect_match(text(data.frame(v = 0.00004)), "4e-05|0.00004")
  expect_identical(text(c(revenue = 45.2, cost = 10)), '{"revenue":45.2,"cost":10}')
  expect_identical(text(list(a = c(x = "one", y = "two"), b = NULL)), '{"a":{"x":"one","y":"two"},"b":null}')
})

test_that("an agent with tools looks things up within its steps", {
  calls <- 0
  look <- hr_tool_fn(hr_tool("look", "Looks."), function(args) {
    calls <<- calls + 1
    "found"
  })
  ask <- list(reply = "", tool_calls = list(list(id = "c", name = "look", arguments = "{}")))
  flow <- function(...) hr_flow(ag_step("reader", "Look it up.", tools = look, ...), name = "f", max_usd = 1)
  out <- flow()$run("q", list(client = hr_script_client(list(ask, "It is 4.")), trace = hr_trace()))
  expect_identical(c(out$text, out$status), c("It is 4.", "answered"))
  expect_identical(calls, 1)
  tr <- hr_trace()
  expect_error(flow(max_steps = 2)$run("q", list(client = hr_script_client(rep(list(ask), 5)), trace = tr)),
               "limit on steps", class = "ag_step_failed")
  # What a step that failed had used is counted.
  expect_identical(tr$calls, 2L)
  write <- hr_tool_fn(hr_tool("write", "Writes."), function(args) "", read_only = FALSE)
  expect_error(ag_step("a", "j", tools = write), "read-only", class = "gr_bad_setting")
})

test_that("each agent is held to its own limit and to what the flow has left", {
  local_registries()
  step_model()
  cl <- hr_mock_client(function(m, p) "word")
  run <- function(flow, tr = hr_trace()) {
    err <- tryCatch({
      flow$run("x", list(client = cl, trace = tr))
      NULL
    }, error = identity)
    list(err = err, tr = tr)
  }
  a <- function(...) ag_step("a", "Say a word.", model = "step-model", ...)
  # Too little for one request: none is sent.
  got <- run(hr_flow(a(max_usd = 0.001), name = "f", max_usd = 50))
  expect_s3_class(got$err, "ag_step_failed")
  expect_identical(got$tr$spent_usd, 0)
  round <- hr_flow(hr_step("s", function(input, ctx) "x"), a = a(max_usd = 50),
                   more = hr_node(hr_step("more", function(input, ctx) "x"), back_to = "a", max_times = 500,
                                  at_limit = "go_on"),
                   end = hr_step("end", function(input, ctx) "x"), name = "f", max_usd = 3)
  got <- run(round)
  expect_s3_class(got$err, "ag_step_failed")
  expect_gt(got$tr$calls, 1L)
  expect_lte(got$tr$spent_usd, 3)
  # The run's own limits, its list of models among them, reach the agent.
  few <- hr_trace(governor = hr_governor(max_calls = 2))
  got <- run(round, few)
  expect_s3_class(got$err, "ag_step_failed")
  expect_identical(few$calls, 2L)
  got <- run(hr_flow(a(), name = "f", max_usd = 3),
             hr_trace(governor = hr_governor(allowed_models = "another")))
  expect_s3_class(got$err, "ag_step_failed")
  expect_identical(got$tr$calls, 0L)
})

test_that("an agent makes max_usd required, and its arguments are checked", {
  expect_error(hr_flow(ag_step("a", "j"), name = "f"), "has an agent", class = "hr_bad_flow")
  bad <- function(..., msg) expect_error(ag_step(...), msg, class = "gr_bad_setting")
  bad("", "j", msg = "name")
  bad("a", 3, msg = "job")
  bad("a", "j", config = list(), msg = "hr_config")
  bad("a", "j", max_usd = Inf, msg = "max_usd")
  bad("a", "j", max_usd = 0, msg = "max_usd")
  bad("a", "j", tools = list(1), msg = "read-only")
  bad("a", "j", task = function(i, c) i, msg = "coding agent")
  bad("a", "j", config = hr_config("laptop"), task = 1, msg = "`task`")
  bad("a", "j", config = hr_config("laptop"), tools = list(), msg = "not both")
  bad("a", "j", config = hr_config("laptop", safety.apply_patch = TRUE), msg = "apply_patch")
  expect_error(ag_step("a", "j")("x", list()), "no client", class = "gr_bad_setting")
  expect_error(ag_step("a", "j")("x", list(client = hr_mock_client(function(m, p) ""), trace = hr_trace())),
               "hr_flow", class = "gr_bad_setting")
})

test_that("an agent step is set and swept, and its settings change its configuration", {
  local_registries()
  step_model()
  flow <- hr_flow(ag_step("a", "Job one."), name = "f", max_usd = 1)
  said <- NULL
  cl <- hr_mock_client(function(m, p) {
    said <<- c(step_system(m), p$model)
    "ok"
  })
  other <- hr_set(flow, a.job = "Job two.", a.model = "step-model")
  other$run("x", list(client = cl, trace = hr_trace()))
  expect_match(said[1], "Job two", fixed = TRUE)
  expect_false(attr(other, "hr_config") == attr(flow, "hr_config"))
  expect_s3_class(attr(other, "hr_steps")$a, "ag_step")
  coding <- function(...) attr(hr_flow(ag_step("a", "j", config = hr_config("laptop", ...)), name = "f",
                                       max_usd = 1), "hr_config")
  expect_identical(coding(), coding())
  expect_false(coding() == coding(budget.max_steps = 3))
})

test_that("a benchmark counts what an agent step used", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE)
  ref <- hr_reference(items = list(a = "one", b = "two"), labels = c(a = "ok", b = "ok"),
                      cluster = c("a", "b"), split = "test")
  scorer <- hr_scorer(function(item, output, label) list(correct = identical(output$text, label)), "same")
  chain <- hr_chain(ag_step("a", "Say ok."), name = "chain")
  flow <- hr_flow(ag_step("a", "Say ok."), name = "flow", max_usd = 1)
  b <- hr_benchmark(list(chain, flow), ref, runs = 5, client = hr_mock_client(function(m, p) "ok"),
                    scorer = scorer)
  expect_true(all(b$correct))
  expect_identical(attr(b, "trace")$calls, 20L)
})

test_that("an agent step is the same step after a restart, and another when its work differs", {
  id <- function(...) attr(hr_flow(ag_step("a", "j", ...), name = "f", max_usd = 1), "hr_config")
  cfg <- hr_config("laptop")
  mock <- function(says) hr_mock_client(function(m, p) says)
  expect_identical(id(client = mock("x")), id(client = mock("x")))
  expect_identical(id(config = cfg, run_dir = "one"), id(config = cfg, run_dir = "two"))
  other <- mock("x")
  other$model <- "another"
  expect_false(id(client = mock("x")) == id(client = other))
  expect_false(id(config = cfg, task = function(i, c) 1) == id(config = cfg, task = function(i, c) 2))
  tool <- function(fn) hr_tool_fn(hr_tool("t", "Looks."), fn)
  expect_false(id(tools = tool(function(args) 1)) == id(tools = tool(function(args) 2)))
})

test_that("a saved agent is not asked again", {
  dir <- withr::local_tempdir()
  flow <- function(ok) {
    hr_flow(a = ag_step("a", "Say it."), end = hr_step("end", function(input, ctx) {
      if (!ok) stop("cut")
      input$text
    }), name = "f", max_usd = 1, save_dir = dir)
  }
  asked <- 0
  client <- function() hr_mock_client(function(m, p) {
    asked <<- asked + 1
    "said"
  })
  expect_error(flow(FALSE)$run("x", list(client = client())), "cut")
  expect_identical(flow(TRUE)$run("x", list(client = client())), "said")
  expect_identical(asked, 1)
})

test_that("an agent is sent text with no encoding mark as it is in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::ag_valid_text(c(bare, NA)))
  expect_identical(charToRaw(got[1]), charToRaw(bare))
  expect_identical(got[2], NA_character_)
})

test_that("the run's reserve is kept from an agent once, not held back from its own limit too", {
  local_registries()
  step_model(output_usd = 1000)
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 1)
  cl <- hr_mock_client(function(m, p) "ok")
  go <- function(flow_usd, step_usd, trace = hr_trace()) {
    hr_flow(ag_step("a", "Say ok.", model = "step-model", max_usd = step_usd), name = "f", max_usd = flow_usd)$run(
      "x", list(client = cl, trace = trace))
  }
  expect_identical(go(10, 1)$text, "ok")
  expect_identical(go(20, 2, hr_trace(governor = hr_governor(max_cost_usd = 20, reserve_usd = 2)))$text, "ok")
  # What the run keeps for closing requests is not the step's to spend.
  expect_error(go(20, 2, hr_trace(governor = hr_governor(max_cost_usd = 2, reserve_usd = 1.95))),
               class = "ag_step_budget")
  left <- function() list(governor = hr_governor(max_calls = 5, reserve_calls = 2, max_cost_usd = 3, reserve_usd = 1),
                          usd = 3, calls = 5, tokens = Inf)
  got <- harnessr:::ag_run_left(list(left = left))
  expect_equal(got[c("usd", "calls", "tokens")], list(usd = 2, calls = 3, tokens = Inf))
  expect_equal(got$governor[c("max_calls", "max_cost_usd")], list(max_calls = 3, max_cost_usd = 2))
  expect_null(got$governor$reserve_usd)
  expect_null(got$governor$reserve_calls)
})

test_that("what an agent had sent is counted when its process ends before the step does", {
  local_registries()
  step_model(output_usd = 1000)
  during <- list()
  ask <- function(ctx, seen, step, answers = "ok") {
    n <- 0
    ctx$client <- hr_mock_client(function(m, p) {
      n <<- n + 1
      during[[length(during) + 1L]] <<- seen()
      answers[[min(n, length(answers))]]
    })
    step("x", ctx)
  }
  got <- ag_in_worker(function(ctx, seen) {
    a <- ask(ctx, seen, ag_step("a", "Say ok.", model = "step-model"))
    # Added once, and no longer noted as on its way.
    during$between <<- seen()
    ask(ctx, seen, ag_step("b", "Say ok.", model = "step-model"))
    a
  })
  expect_null(got$error)
  # Each was on its way, at the most it could cost: 100 tokens of reply.
  expect_equal(unname(during[[1]]), c(1, 0.1))
  expect_equal(during$between[["calls"]], 1)
  expect_equal(during[[3]][["calls"]], 2)
  expect_equal(got$after[["calls"]], 2)
  expect_equal(got$after[["usd"]], got$trace$spent_usd)
  expect_false(any(c("in_flight", "open_traces") %in% ls(got$trace)))

  # So is the request that designs a workflow, and a turn of a team.
  during <- list()
  got <- ag_in_worker(function(ctx, seen) {
    ask(ctx, seen, ag_flow_design_step(list(a = ag_step("a", "Say ok.", model = "step-model")), max_usd = 1,
                                       fallback = ag_step("a", "Say ok.", model = "step-model"),
                                       model = "step-model"), c("no design", "ok"))
  })
  expect_null(got$error)
  expect_equal(vapply(during, `[[`, 0, "calls"), 1:2)
  during <- list()
  got <- ag_in_worker(function(ctx, seen) {
    ask(ctx, seen, ag_team(boss = ag_step("b", "Plan.", model = "step-model"),
                           reader = ag_step("r", "Read.", model = "step-model"), max_usd = 1), "Yes.\nDONE")
  })
  expect_null(got$error)
  expect_equal(vapply(during, `[[`, 0, "calls"), seq_along(during))
  expect_equal(got$after[["calls"]], got$trace$calls)

  # And a judge's, which keeps a trace of its own too.
  during <- list()
  got <- ag_in_worker(function(ctx, seen) ask(ctx, seen, function(input, ctx) {
    hr_judge("An answer.", ctx$client, mode = "grade", rubric = "Is it right?", reference = "An answer.",
             model = "step-model", trace = ctx$trace)
  }))
  expect_equal(during[[1]][["calls"]], 1)
})

test_that("a result whose patch holds bytes that are not UTF-8 prints", {
  res <- harnessr:::ag_step_result(list(name = "a"), "done", "passed", 0,
                                   patch = "+ # caf\xe9\n+x <- 1")
  expect_output(print(res), "patch: 2 line(s)", fixed = TRUE)
})

test_that("the code a configuration only names is part of the work's identity", {
  local_registries()
  st <- harnessr:::ag_state
  sets <- st$prompt_sets
  withr::defer(st$prompt_sets <- sets)
  tool <- function(fn) ag_tool("score_it", fn, "Scores.")
  parts <- function(task) list(task)
  ids <- function(cfg) {
    c(step = attr(ag_step("fix", "Do it.", config = cfg), "fingerprint"),
      arm = harnessr:::exp_arm_hash(cfg), edits = ag_edits_arm(cfg)$hash,
      swarm = ag_swarm_arm(cfg, parts)$hash)
  }
  # A configuration that names nothing is known by its hash, as it was.
  plain <- hr_config("automated")
  expect_identical(harnessr:::exp_arm_hash(plain), hr_config_hash(plain))
  expect_identical(harnessr:::ag_config_key(plain), hr_config_hash(plain))

  one <- function(x = 1) "one"
  tool(one)
  cfg <- hr_config("automated", tools.extra = "score_it")
  first <- ids(cfg)
  expect_length(first, 4L)
  expect_identical(ids(cfg), first)
  tool(function(x = 1) "two")
  expect_false(any(ids(cfg) == first))
  tool(one)
  expect_identical(ids(cfg), first)
  expect_identical(harnessr:::exp_arm_hash(cfg), harnessr:::ag_config_key(cfg))

  # A tool registered without a version is known by its code.
  bare <- function(fn) hr_register("tool", "bare_it", fn, tool = hr_tool("bare_it", "Bare."))
  bare(function(args, ctx) "one")
  cfg <- hr_config("automated", tools.extra = "bare_it")
  first <- ids(cfg)
  bare(function(args, ctx) "two")
  expect_false(any(ids(cfg) == first))
  # One that is gone does not stop a step from being made.
  st$tools[["bare_it"]] <- NULL
  expect_no_error(ids(cfg))

  # So is a prompt set of one's own, registered in a new session.
  cfg <- hr_config("automated", prompts.set = "mine")
  ag_prompt_set("mine", list(empty_patch = "One."))
  first <- ids(cfg)
  st$prompt_sets <- sets
  ag_prompt_set("mine", list(empty_patch = "Two."))
  expect_false(any(ids(cfg) == first))
})

test_that("the code of a named verifier, strategy, loop or sandbox is part of the work's identity", {
  local_registries()
  parts <- function(task) list(task)
  ids <- function(cfg) {
    c(step = attr(ag_step("fix", "Do it.", config = cfg), "fingerprint"),
      arm = harnessr:::exp_arm_hash(cfg), edits = ag_edits_arm(cfg)$hash,
      swarm = ag_swarm_arm(cfg, parts)$hash)
  }
  changes <- function(kind, one, two, ...) {
    hr_register(kind, "mine", one)
    cfg <- hr_config("automated", ...)
    first <- ids(cfg)
    hr_register(kind, "mine", two)
    second <- ids(cfg)
    hr_register(kind, "mine", one)
    # The same code again is the same work.
    expect_identical(ids(cfg), first)
    hr_register(kind, "mine", one, version = "2")
    expect_false(any(ids(cfg) == first))
    expect_identical(harnessr:::exp_arm_hash(cfg), harnessr:::ag_config_key(cfg))
    !any(first == second)
  }
  passes <- function(candidate, ctx) hr_verdict("passed")
  fails <- function(candidate, ctx) hr_verdict("failed")
  expect_true(changes("verifier", passes, fails, verifier.kind = "mine"))
  expect_true(changes("verifier", passes, fails, verifier.extra = "mine"))
  # The same code with another value in it is another verifier.
  says <- function(status) {
    force(status)
    function(candidate, ctx) hr_verdict(status)
  }
  expect_true(changes("verifier", says("passed"), says("failed"), verifier.kind = "mine"))
  expect_true(changes("context_strategy", function(messages, ctx) list(messages = messages, events = list()),
                      function(messages, ctx) list(messages = rev(messages), events = list()),
                      context.strategy = "mine"))
  expect_true(changes("loop", function(state, ctx) state, function(state, ctx) NULL, loop.kind = "mine"))
  expect_true(changes("sandbox", function(repo, ...) repo, function(repo, ...) NULL,
                      safety.sandbox = "mine"))
  # One that is gone does not stop a step from being made, and a configuration
  # that names none is known by its hash, whatever is registered.
  cfg <- hr_config("automated", verifier.kind = "mine")
  st <- harnessr:::hr_state
  st$verifiers[["mine"]] <- NULL
  expect_no_error(ids(cfg))
  plain <- hr_config("automated")
  expect_identical(harnessr:::ag_config_key(plain), hr_config_hash(plain))
})

test_that("hr_modules() lists a hash of the code of a registered verifier, and none for a built-in", {
  local_registries()
  hr_register("verifier", "mine", function(candidate, ctx) hr_verdict("passed"))
  m <- hr_modules("verifier")
  expect_match(m$code[m$name == "mine"], "^[0-9a-f]{64}$")
  expect_identical(m$code[m$name != "mine"], rep(NA_character_, 3L))
})

test_that("the values a named tool, loop or sandbox holds are part of the work's identity", {
  local_registries()
  parts <- function(task) list(task)
  ids <- function(cfg) {
    c(step = attr(ag_step("fix", "Do it.", config = cfg), "fingerprint"),
      arm = harnessr:::exp_arm_hash(cfg), edits = ag_edits_arm(cfg)$hash,
      swarm = ag_swarm_arm(cfg, parts)$hash)
  }
  # One function text throughout, made with one value and then with another.
  changes <- function(register, one, two, ...) {
    register(one)
    cfg <- hr_config("automated", ...)
    first <- ids(cfg)
    register(two)
    second <- ids(cfg)
    register(one)
    expect_identical(ids(cfg), first)
    expect_identical(harnessr:::exp_arm_hash(cfg), harnessr:::ag_config_key(cfg))
    !any(first == second)
  }
  above <- function(limit) {
    force(limit)
    function(x = 1) x > limit
  }
  mine <- function(limit) ag_tool("mine", above(limit), "Scores.")
  expect_true(changes(mine, 1, 9, tools.extra = "mine"))
  # Also when a version is given and was not changed with the code.
  mine <- function(limit) ag_tool("mine", above(limit), "Scores.", version = "1")
  expect_true(changes(mine, 1, 9, tools.extra = "mine"))
  bare <- function(limit) {
    force(limit)
    hr_register("tool", "mine", function(args, ctx) limit, tool = hr_tool("mine", "Scores."))
  }
  expect_true(changes(bare, 1, 9, tools.extra = "mine"))
  loop <- function(n) {
    force(n)
    hr_register("loop", "mine", function(state, ctx) n)
  }
  expect_true(changes(loop, 1, 9, loop.kind = "mine"))
  sandbox <- function(image) {
    force(image)
    hr_register("sandbox", "mine", function(repo, ...) image)
  }
  expect_true(changes(sandbox, "img:1", "img:2", safety.sandbox = "mine"))
  # So is the value of a helper the function calls.
  helped <- function(limit) {
    helper <- above(limit)
    ag_tool("mine", function(x = 1) helper(x), "Scores.")
  }
  expect_true(changes(helped, 1, 9, tools.extra = "mine"))
})

test_that("steps and arms whose clients differ only in extra_body have different identities", {
  local_registries()
  cl <- function(effort = NULL) {
    hr_client("step-model", base_url = "http://localhost:1/v1", api_key = "none",
              extra_body = if (is.null(effort)) list() else list(reasoning = list(effort = effort)))
  }
  cfg <- hr_config("automated")
  ids <- function(client) {
    set <- list(parts = list(), fallback = ag_step("a", "Do it."), conditions = list())
    c(step = attr(ag_step("write", "Write.", client = client), "fingerprint"),
      design = hr_hash(harnessr:::ag_design_key(set, client)),
      edits = ag_edits_arm(cfg, client = client)$hash,
      swarm = ag_swarm_arm(cfg, ag_swarm_planner(client = client))$hash)
  }
  expect_false(any(ids(cl("low")) == ids(cl("high"))))
  expect_false(any(ids(cl("low")) == ids(cl())))
  expect_identical(ids(cl("low")), ids(cl("low")))
  # The hash of it, and not what it holds.
  key <- harnessr:::ag_client_key(cl("a-private-value"))
  expect_false(grepl("a-private-value", paste(unlist(key), collapse = " "), fixed = TRUE))
  # A client without one keeps the identity it had.
  plain <- cl()
  expect_identical(harnessr:::ag_client_key(plain), list(plain[["api"]], plain[["base_url"]], plain[["model"]]))
})
