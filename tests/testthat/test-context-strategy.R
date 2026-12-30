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
  expect_true("summary" %in% vapply(out$events, function(e) e$choice, ""))
  # The newest message is a result, kept whole, so its call is not folded away.
  hist <- append(coding_history()[1:6], after = 4L,
                 list(list(role = "assistant", content = strrep("I read the file. ", 40))))
  out <- hr_context_apply("clear_then_summary", hist, budget = 400, recent = 1, client = cl)
  expect_identical(asked, 2L)
  expect_true("summary" %in% vapply(out$events, function(e) e$choice, ""))
  results <- unlist(lapply(out$messages, function(m) m$tool_call_id))
  calls <- unlist(lapply(out$messages, function(m) {
    vapply(m$tool_calls %||% list(), function(cl) cl$id, "")
  }))
  expect_identical(results, "c2")
  expect_identical(calls, "c2")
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

# What a compaction changed: each change listed on the event, and the text
# read back from the prompt of the request before it.
traced_history <- function(tr, msgs = coding_history()) {
  invisible(hr_call(hr_mock_client(function(m, p) "ok"), msgs, trace = tr, label = "agent.step.1"))
  msgs
}

test_that("a compaction event lists each change and the request before it", {
  tr <- hr_trace()
  msgs <- traced_history(tr)
  out <- hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1, trace = tr)
  ev <- Filter(function(s) identical(s$label, "event.compaction"), tr$steps)
  expect_length(ev, 1L)
  d <- ev[[1]]$detail
  expect_identical(d$request_ref, "agent.step.1")
  expect_identical(d$changed, length(out$changes))
  ids <- vapply(d$changes, function(ch) ch$call_id, "")
  expect_true("c1" %in% ids)
  expect_true(all(vapply(d$changes, function(ch) ch$action, "") == "stubbed"))
  c1 <- d$changes[[match("c1", ids)]]
  expect_identical(c1$index, 4L)
  expect_identical(c1$sha256, digest::digest(msgs[[4]]$content, algo = "sha256",
                                              serialize = FALSE))
  expect_identical(d$tokens_changed, sum(vapply(d$changes, function(ch) ch$tokens, 1L)))
})

test_that("hr_context_removed() reads the full text back", {
  tr <- hr_trace()
  msgs <- traced_history(tr)
  hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1, trace = tr)
  gone <- hr_context_removed(tr)
  expect_true(nrow(gone) >= 1L)
  expect_true(all(gone$found))
  expect_true(all(is.na(gone$why_missing)))
  expect_identical(gone$text[gone$call_id %in% "c1"], long_output())
  # Saved and read back, the same.
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  back <- hr_context_removed(hr_trace_read(f))
  expect_identical(back$text, gone$text)
  expect_identical(back$found, gone$found)
})

test_that("without an earlier request the text is missing, and says why", {
  tr <- hr_trace()
  hr_context_apply("clear_tool_outputs", coding_history(), budget = 400, recent = 1, trace = tr)
  gone <- hr_context_removed(tr)
  expect_true(nrow(gone) >= 1L)
  expect_false(any(gone$found))
  expect_true(all(gone$why_missing == "no_request"))
  expect_true(all(is.na(gone$request_ref)))
})

test_that("no compaction gives an empty table with the columns", {
  tr <- hr_trace()
  hr_context_apply("clear_tool_outputs", list(list(role = "user", content = "Hi")),
                   budget = 10000, trace = tr)
  gone <- hr_context_removed(tr)
  expect_identical(nrow(gone), 0L)
  expect_identical(names(gone), c("step", "request_ref", "index", "role", "source", "call_id",
                                  "tokens", "action", "found", "why_missing", "text"))
  expect_error(hr_context_removed(list()), class = "gr_bad_setting")
})

test_that("folded messages are recorded as summarised", {
  cl <- hr_mock_client(function(m, p) "Read c1 and ran c2; line 3 fails.")
  tr <- hr_trace()
  msgs <- traced_history(tr)
  out <- hr_context_apply("clear_then_summary", msgs, budget = 300, recent = 1, keep = 0.2,
                          trigger = 0.3, client = cl, trace = tr)
  expect_true("summary" %in% vapply(out$events, function(e) e$choice, ""))
  acts <- vapply(out$changes, function(ch) ch$action, "")
  expect_true("summarised" %in% acts)
  ev <- Filter(function(s) identical(s$label, "event.compaction"), tr$steps)[[1]]
  # The summary request came after; the reference is the request before.
  expect_identical(ev$detail$request_ref, "agent.step.1")
})

test_that("a store that keeps no text keeps only the counts of a compaction", {
  tr <- hr_trace()
  msgs <- traced_history(tr)
  hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1, trace = tr)
  dir <- withr::local_tempdir("ctx-none")
  s <- hr_store(file.path(dir, "s"), content = "none")
  hr_store_put(s, tr)
  files <- list.files(file.path(dir, "s"), recursive = TRUE, full.names = TRUE)
  bytes <- paste(vapply(files, function(f) rawToChar(readBin(f, "raw", file.size(f))), ""),
                 collapse = "")
  sha <- digest::digest(msgs[[4]]$content, algo = "sha256", serialize = FALSE)
  expect_false(grepl(sha, bytes, fixed = TRUE))
  expect_false(grepl("agent.step.1", bytes, fixed = TRUE))
})

test_that("a rejected summary is logged once and not paid for again until there is more to fold", {
  asked <- 0L
  cl <- hr_mock_client(function(m, p) {
    asked <<- asked + 1L
    strrep("a summary longer than what it replaces ", 6000)
  })
  hist <- c(coding_history(), list(list(role = "user", content = strrep("more words ", 300))))
  tr <- hr_trace()
  rejected <- function() sum(vapply(tr$steps, function(s) {
    identical(s$label, "event.guard") && identical(s$detail$guard, "summary")
  }, logical(1)))
  for (i in 1:3) {
    out <- hr_context_apply("clear_then_summary", hist, budget = 400, recent = 1, client = cl,
                            trace = tr)
  }
  expect_identical(asked, 1L)
  expect_identical(rejected(), 1L)
  expect_match(out$events[[length(out$events)]]$reason, "grown little")
  # Far more to fold: asked again.
  more <- c(coding_history(), list(list(role = "assistant", content = strrep("other words ", 6000))),
            list(list(role = "user", content = strrep("more words ", 300))))
  hr_context_apply("clear_then_summary", more, budget = 400, recent = 1, client = cl, trace = tr)
  expect_identical(asked, 2L)
  expect_identical(rejected(), 2L)
})

test_that("the context settings reach a run, and leave the default hash alone", {
  late <- c("context.keep_fraction", "context.keep_recent", "context.keep_steps",
            "context.summary_max_tokens", "context.summary_effort")
  expect_true(all(late %in% names(harnessr:::config_late_defaults())))
  expect_identical(harnessr:::config_late_defaults()[late], hr_config("laptop")$values[late])
  expect_identical(hr_config_hash(hr_config("laptop", context.keep_recent = 4)),
                   hr_config_hash(hr_config("laptop")))
  expect_false(identical(hr_config_hash(hr_config("laptop", context.keep_steps = 2)),
                         hr_config_hash(hr_config("laptop"))))
  expect_error(hr_config("laptop", context.summary_max_tokens = 1.5), class = "gr_bad_setting")

  seen <- NULL
  cl <- hr_mock_client(function(m, p) {
    seen <<- p
    "SUMMARY: short."
  })
  hist <- c(coding_history(), list(list(role = "user", content = strrep("more words ", 300))))
  suppressWarnings(hr_context_apply("clear_then_summary", hist, budget = 400, recent = 1,
                                    client = cl, summary_max_output = 700, summary_effort = "low",
                                    summary_model = "gpt-5.6-terra"))
  expect_identical(as.integer(seen$max_output), 700L)
  expect_identical(seen$effort, "low")
})

test_that("keeping whole steps never cuts between a call and its result", {
  role <- function(...) lapply(c(...), function(r) list(role = r, content = "x"))
  msgs <- role("system", "user", "assistant", "tool", "tool", "assistant", "tool", "tool", "tool")
  keep <- harnessr:::ag_recent
  expect_identical(keep(msgs, 4L, 0L), 4L)
  expect_equal(keep(msgs, 2L, 1L), 4)
  expect_equal(keep(msgs, 2L, 2L), 7)
  expect_equal(keep(msgs, 8L, 1L), 8)
  expect_equal(keep(msgs, 2L, 9L), 7)
  expect_identical(keep(msgs[1:2], 4L, 2L), 4L)
})
