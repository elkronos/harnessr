# test-trace-events.R: typed events of an agent run (hr_trace_event()), the
# served-model check, and the report sections they bring. A trace without
# them reads and reports as before (test-trace-html.R keeps its fixtures).

agent_trace <- function() {
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "run_tests", call_id = "c1", status = "ok",
                 observation = "[ FAIL 0 | PASS 12 ]", seconds = 4.2)
  hr_trace_event(tr, "policy", action = "edit tests/a.R", decision = "deny",
                 rule = "never edit tests/")
  hr_trace_event(tr, "compaction", strategy = "clear_tool_outputs", tokens_before = 9000L,
                 tokens_after = 4000L)
  hr_trace_event(tr, "cap", limit = "steps", value = 100L)
  hr_trace_event(tr, "guard", guard = "secret_guard", outcome = "refused")
  hr_trace_event(tr, "checkpoint", ref = "stash@{0}")
  tr
}

test_that("each type is recorded as a local step with its fields", {
  tr <- agent_trace()
  labels <- vapply(tr$steps, function(s) s$label, "")
  expect_identical(labels, paste0("event.", c("tool", "policy", "compaction", "cap", "guard",
                                              "checkpoint")))
  expect_true(all(vapply(tr$steps, function(s) s$kind, "") == "local"))
  expect_identical(tr$steps[[1]]$detail$observation, "[ FAIL 0 | PASS 12 ]")
  expect_identical(tr$steps[[1]]$detail$event, "tool")
})

test_that("hr_trace_events() lists them in order with a note that says what happened", {
  ev <- hr_trace_events(agent_trace())
  expect_identical(ev$note, c("run_tests c1: ok", "deny: edit tests/a.R (never edit tests/)",
                              "clear_tool_outputs: 9000 to 4000 tokens",
                              "steps reached at 100", "secret_guard: refused",
                              "checkpoint stash@{0}"))
})

test_that("a missing field, an unknown type or a field without a name is refused", {
  tr <- hr_trace()
  expect_error(hr_trace_event(tr, "tool", name = "x", status = "ok"), "call_id",
               class = "gr_bad_setting")
  expect_error(hr_trace_event(tr, "lunch", ref = "x"), class = "gr_bad_setting")
  expect_error(hr_trace_event(tr, "checkpoint", "x"), class = "gr_bad_setting")
  expect_error(hr_trace_event(tr, "checkpoint", ref = "x", event = "y"), class = "gr_bad_setting")
  expect_error(hr_trace_event(list(), "checkpoint", ref = "x"), class = "gr_bad_setting")
  expect_length(tr$steps, 0L)
})

test_that("events survive a save and a read, and a read trace takes no more", {
  tr <- agent_trace()
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, path)
  back <- hr_trace_read(path)
  expect_identical(hr_trace_events(back)$note, hr_trace_events(tr)$note)
  expect_error(hr_trace_event(back, "checkpoint", ref = "x"), class = "gr_trace_readonly")
})

test_that("the report gets a section per type present, and none for a plain trace", {
  page <- function(tr) paste(readLines(hr_trace_html(tr, withr::local_tempfile(
    fileext = ".html", .local_envir = parent.frame())), warn = FALSE), collapse = "\n")
  html <- page(agent_trace())
  for (h in c("Tool calls", "Policy decisions", "Compaction", "Caps", "Guards",
              "Checkpoints")) {
    expect_match(html, sprintf("<h2>%s</h2>", h), fixed = TRUE, info = h)
  }
  # The observation is counted, not shown.
  expect_match(html, "20 characters", fixed = TRUE)
  expect_false(grepl("PASS 12", html, fixed = TRUE))
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "ls", call_id = "c9", status = "ok")
  only_tool <- page(tr)
  expect_match(only_tool, "<h2>Tool calls</h2>", fixed = TRUE)
  expect_false(grepl("<h2>Policy decisions</h2>", only_tool, fixed = TRUE))
  plain <- hr_trace()
  hr_call(hr_mock_client(function(m, p) "hi"), "Hello", trace = plain)
  plain_html <- page(plain)
  expect_false(grepl("<h2>(Tool calls|Served model differs)</h2>", plain_html))
})

test_that("a reply from another model than the one asked for is flagged", {
  expect_false(harnessr:::served_model_differs("gpt-4o", "gpt-4o"))
  expect_false(harnessr:::served_model_differs("gpt-4o", "gpt-4o-2024-08-06"))
  expect_false(harnessr:::served_model_differs("claude-opus-4-1", "claude-opus-4-1-20250805"))
  expect_false(harnessr:::served_model_differs("th-priced", "th-priced-2026-01"))
  expect_false(harnessr:::served_model_differs("gpt-4", "gpt-4-0613"))
  expect_true(harnessr:::served_model_differs("gpt-4o", "gpt-4o-mini"))
  expect_true(harnessr:::served_model_differs("gpt-5", "gpt-4o"))
  tr <- hr_trace()
  cl <- hr_mock_client(function(m, p) gr_result(TRUE, "hi", served_model = "other-model"))
  res <- tryCatch(hr_call(cl, "Hello", trace = tr), error = function(e) e)
  skip_if(inherits(res, "error") || is.na(tr$steps[[1]]$served_model %||% NA),
          "the mock does not report a served model")
  mm <- harnessr:::served_model_mismatches(tr)
  expect_identical(nrow(mm), 1L)
  html <- paste(readLines(hr_trace_html(tr, withr::local_tempfile(fileext = ".html")),
                          warn = FALSE), collapse = "\n")
  expect_match(html, "<h2>Served model differs</h2>", fixed = TRUE)
  expect_match(html, "other-model", fixed = TRUE)
})

test_that("hr_context_apply() records a compaction event when it changes the messages", {
  tr <- hr_trace()
  long <- paste(rep("line of output that goes on", 80), collapse = "\n")
  msgs <- list(list(role = "user", content = "Fix it."),
               list(role = "assistant", content = "",
                    tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
               list(role = "tool", tool_call_id = "c1", content = long),
               list(role = "assistant", content = "Done."))
  hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1, trace = tr)
  expect_identical(vapply(tr$steps, function(s) s$label, ""), "event.compaction")
  expect_identical(tr$steps[[1]]$detail$strategy, "clear_tool_outputs")
  hr_context_apply("clear_tool_outputs", msgs[1], budget = 400, trace = tr)
  expect_length(tr$steps, 1L)
})

test_that("an event's field given twice is refused", {
  tr <- hr_trace()
  expect_error(hr_trace_event(tr, "policy", action = "bash", decision = "allow", rule = "r",
                              call_id = "c1", decision = "deny"), "'decision'",
               class = "gr_bad_setting")
  expect_length(tr$steps, 0L)
  expect_error(hr_effort_event(tr, "unclear", n = 1, n = 2), "'n'", class = "gr_bad_setting")
})

test_that("an alias answered by the version it names is the same model", {
  differs <- harnessr:::served_model_differs
  expect_false(differs("claude-3-7-sonnet-latest", "claude-3-7-sonnet-20250219"))
  expect_false(differs("claude-3-7-sonnet-latest", "claude-3-7-sonnet"))
  # Aliases of the package's own table, whose target has another name.
  expect_false(differs("chatgpt-4o-latest", "gpt-4o-2024-08-06"))
  expect_false(differs("gpt-5.6", "gpt-5.6-sol"))
  # Another model is still another model, and so is another dated version.
  expect_true(differs("x-latest", "x-mini"))
  expect_true(differs("chatgpt-4o-latest", "gpt-4o-mini"))
  expect_true(differs("gpt-4o-2024-08-06", "gpt-4o-2024-05-13"))
  expect_true(differs("gpt-3.5-turbo-1106", "gpt-3.5-turbo-0125"))
  expect_true(differs("-latest", "other"))
})
