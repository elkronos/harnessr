# test-context-strategy.R: the context strategy kind. Cleared tool results
# keep their call ids, a tool result never loses its call, the constraints
# are restated after compaction, and a conversation condenses through the
# kind.

long_output <- function(n = 80) paste(rep("line of output that goes on", n), collapse = "\n")

coding_history <- function() {
  list(list(role = "system", content = "You fix bugs."),
       list(role = "user", content = "Fix the failing test."),
       list(role = "assistant", content = "",
            tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
       list(role = "tool", tool_call_id = "c1", content = long_output()),
       list(role = "assistant", content = "",
            tool_calls = list(list(id = "c2", name = "run_tests", arguments = "{}"))),
       list(role = "tool", tool_call_id = "c2", content = long_output()),
       list(role = "assistant", content = "The test fails on line 3."))
}

test_that("the core registers the strategy kind and its built-ins", {
  expect_true("context_strategy" %in% names(harnessr:::hr_kinds()))
  m <- hr_modules("context_strategy")
  expect_identical(m$name, c("clear_then_summary", "clear_tool_outputs", "none",
                             "state_snapshot", "summary"))
  expect_identical(m$messages, c(TRUE, TRUE, TRUE, TRUE, FALSE))
  expect_identical(m$conversations, c(TRUE, TRUE, TRUE, FALSE, TRUE))
})

test_that("below the trigger nothing changes and nothing is restated", {
  msgs <- list(list(role = "user", content = "Hi"))
  out <- hr_context_apply("clear_tool_outputs", msgs, budget = 10000,
                          constraints = hr_constraints("Never edit tests/."))
  expect_false(out$changed)
  expect_length(out$messages, 1L)
  expect_identical(out$events, list())
})

test_that("cleared stubs keep their ids, and the calls stay", {
  out <- hr_context_apply("clear_tool_outputs", coding_history(), budget = 400, recent = 1)
  expect_true(out$changed)
  m <- out$messages
  expect_identical(m[[4]]$tool_call_id, "c1")
  expect_match(m[[4]]$content, "^\\[Tool output cleared: the result of call c1")
  expect_identical(m[[3]]$tool_calls[[1]]$id, "c1")
  expect_lt(out$tokens_after, out$tokens_before)
  ev <- out$events[[1]]
  expect_identical(ev$point, "compaction")
  expect_identical(ev$choice, "clear_tool_outputs")
  expect_true("c1" %in% ev$cleared)
  # The history given is not changed.
  expect_identical(nchar(coding_history()[[4]]$content), nchar(long_output()))
  # Cleared once, a stub is not cleared again.
  again <- hr_context_apply("clear_tool_outputs", m, budget = 400, recent = 1)
  expect_identical(again$messages[[4]]$content, m[[4]]$content)
})

test_that("the constraints are restated once, at the end, after compaction", {
  cons <- hr_constraints("Never edit files under tests/.", "Run the tests before finishing.")
  out <- hr_context_apply("clear_tool_outputs", coding_history(), budget = 400, recent = 1,
                          constraints = cons)
  last <- out$messages[[length(out$messages)]]
  expect_identical(last$role, "user")
  expect_match(last$content, "^Constraints that still hold:")
  expect_match(last$content, "Never edit files under tests/", fixed = TRUE)
  expect_true(any(vapply(out$events, function(e) e$choice, "") == "restate_constraints"))
  # Applied again to its own output, the old restatement is replaced, not added to.
  again <- hr_context_apply("clear_tool_outputs", out$messages, budget = 400, recent = 1,
                            constraints = cons)
  n_cons <- sum(vapply(again$messages, function(m) {
    startsWith(m$content, "Constraints that still hold:")
  }, logical(1)))
  expect_identical(n_cons, 1L)
})

test_that("clear_then_summary folds the oldest messages and keeps calls with their results", {
  local_registries()
  asked <- 0L
  cl <- hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    expect_match(messages[[2]]$content, "called read_file c1")
    "Read a.R; it sets x to 1."
  })
  hist <- c(coding_history(), list(list(role = "user", content = strrep("more words ", 300))))
  out <- hr_context_apply("clear_then_summary", hist, budget = 400, recent = 1, client = cl,
                          constraints = hr_constraints("Never edit tests/."))
  expect_identical(asked, 1L)
  roles <- vapply(out$messages, function(m) m$role, "")
  expect_identical(roles[1], "system")
  expect_match(out$messages[[2]]$content, "^Summary of earlier work:")
  results <- unlist(lapply(out$messages, function(m) m$tool_call_id))
  calls <- unlist(lapply(out$messages, function(m) {
    vapply(m$tool_calls %||% list(), function(cl) cl$id, "")
  }))
  expect_true(all(results %in% calls))
  expect_true("summary" %in% vapply(out$events, function(e) e$choice, ""))
})

test_that("clear_then_summary without a client stops after clearing and says so", {
  hist <- c(coding_history(), list(list(role = "user", content = strrep("more words ", 300))))
  out <- hr_context_apply("clear_then_summary", hist, budget = 400, recent = 1)
  ev <- out$events[[length(out$events)]]
  expect_identical(ev$choice, "summary_skipped")
  expect_match(ev$reason, "no client")
})

test_that("each strategy that takes messages passes its conformance check", {
  for (nm in c("none", "clear_tool_outputs", "state_snapshot")) {
    res <- harnessr:::check_kind("context_strategy", nm)
    expect_true(all(res$ok %in% c(TRUE, NA)), info = paste(nm, paste(res$detail, collapse = ";")))
    expect_identical(attr(res, "contract"), harnessr:::hr_contract_version())
  }
  cl <- hr_mock_client(function(messages, params) "A summary.")
  res <- harnessr:::check_kind("context_strategy", "clear_then_summary", client = cl)
  expect_true(all(res$ok %in% c(TRUE, NA)), info = paste(res$detail, collapse = ";"))
  expect_error(harnessr:::check_kind("context_strategy", "summary"), "conversations only")
})

test_that("the check catches a strategy that drops a call and keeps its result", {
  local_registries()
  hr_register("context_strategy", "careless", fn = function(messages, ctx) {
    keep <- vapply(messages, function(m) is.null(m$tool_calls), logical(1))
    list(messages = messages[keep], events = list(list(point = "compaction", choice = "drop")))
  })
  res <- harnessr:::check_kind("context_strategy", "careless")
  expect_false(res$ok[res$rule == "results_have_calls"])
  # The restatement is the harness's work, not the strategy's: it holds even here.
  expect_true(res$ok[res$rule == "restates_constraints"])
})

test_that("settings and registrations are checked", {
  local_registries()
  expect_error(hr_context_apply("clear_tool_outputs", "x", budget = 0), class = "gr_bad_setting")
  expect_error(hr_context_apply("clear_tool_outputs", "x", budget = 10, trigger = 0.5, keep = 0.6),
               class = "gr_bad_setting")
  expect_error(hr_context_apply("nope", "x", budget = 10), class = "gr_unknown_method")
  expect_error(hr_context_apply("summary", "x", budget = 10), "conversations only")
  expect_error(hr_constraints(""), class = "gr_bad_setting")
  expect_output(print(hr_constraints("a")), "- a")
  expect_error(hr_register("context_strategy", "x", fn = function(m) m), class = "gr_bad_setting")
  expect_error(hr_register("context_strategy", "x", fn = NULL), class = "gr_bad_setting")
})

test_that("a conversation condenses through the strategy its mode names", {
  local_registries()
  used <- character(0)
  for (mode in names(harnessr:::.hr_condense_strategy)) {
    nm <- harnessr:::.hr_condense_strategy[[mode]]
    entry <- harnessr:::registry_get("context_strategy", nm)
    inner <- entry$conversation
    harnessr:::registry_set("context_strategies", nm, utils::modifyList(entry, list(
      conversation = local({
        f <- inner
        n <- nm
        function(...) { used <<- c(used, n); f(...) }
      }))), state = harnessr:::hr_state)
  }
  cl <- hr_mock_client(function(messages, params) "ok")
  for (mode in c("none", "mask")) {
    conv <- hr_conversation(cl, condense = mode, budget = 2000)
    hr_say(conv, "Hello")
  }
  expect_identical(used, c("none", "clear_tool_outputs"))
})

snapshot_history <- function() {
  call <- function(id, name, path = NULL) {
    args <- if (is.null(path)) "{}" else sprintf("{\"path\":\"%s\"}", path)
    list(role = "assistant", content = "",
         tool_calls = list(list(id = id, name = name, arguments = args)))
  }
  list(list(role = "system", content = "You fix bugs."),
       list(role = "user", content = "Fix the failing test."),
       call("c1", "view", "R/a.R"),
       list(role = "tool", tool_call_id = "c1", content = long_output()),
       call("c2", "run_tests"),
       list(role = "tool", tool_call_id = "c2", content = paste("Tests: failed.", long_output())),
       call("c3", "edit", "R/a.R"),
       list(role = "tool", tool_call_id = "c3", content = "Replaced 1 line in R/a.R."),
       call("c4", "run_tests"),
       list(role = "tool", tool_call_id = "c4", content = paste("Tests: passed.", long_output(20))),
       list(role = "assistant", content = "Done."))
}

test_that("state_snapshot clears stale results first and states the current state", {
  out <- hr_context_apply("state_snapshot", snapshot_history(), budget = 900, recent = 1,
                          keep = 0.6, constraints = hr_constraints("Never edit tests/."))
  expect_true(out$changed)
  m <- out$messages
  # The read of R/a.R and the first test run were made stale by c3 and c4.
  expect_match(m[[4]]$content, "call c1.*call c3 on R/a.R came later")
  expect_match(m[[6]]$content, "call c2.*call c4 on \\(tests\\) came later")
  expect_identical(m[[4]]$tool_call_id, "c1")
  # The latest results stay.
  expect_match(m[[10]]$content, "^Tests: passed")
  choices <- vapply(out$events, function(e) e$choice, "")
  expect_identical(choices, c("clear_stale_outputs", "state_snapshot", "restate_constraints"))
  snap <- m[[length(m) - 1L]]
  expect_identical(snap$source, "snapshot")
  expect_match(snap$content, "^State of the work so far:")
  expect_match(snap$content, "R/a.R: last edit, call c3", fixed = TRUE)
  expect_match(snap$content, "Last test run, call c4: Tests: passed.", fixed = TRUE)
  expect_match(m[[length(m)]]$content, "^Constraints that still hold:")
  expect_lt(out$tokens_after, out$tokens_before)
})

test_that("state_snapshot keeps one snapshot, and acts only past the trigger", {
  first <- hr_context_apply("state_snapshot", snapshot_history(), budget = 900, recent = 1,
                            keep = 0.6)
  again <- hr_context_apply("state_snapshot",
                            c(first$messages, list(list(role = "user", content = long_output()))),
                            budget = 900, recent = 1, keep = 0.6)
  snaps <- vapply(again$messages, function(m) identical(m$source, "snapshot"), logical(1))
  expect_identical(sum(snaps), 1L)
  quiet <- hr_context_apply("state_snapshot", snapshot_history(), budget = 1e6)
  expect_false(quiet$changed)
})

test_that("state_snapshot clears the oldest results too when stale ones are not enough", {
  out <- hr_context_apply("state_snapshot", coding_history(), budget = 400, recent = 1)
  m <- out$messages
  expect_match(m[[4]]$content, "^\\[Tool output cleared")
  expect_true("clear_tool_outputs" %in% vapply(out$events, function(e) e$choice, ""))
  expect_lte(out$tokens_after, 400)
})
