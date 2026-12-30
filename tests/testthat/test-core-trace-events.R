# test-core-trace-events.R: hr_trace_events(), one row per event of a trace
# that is not a request: local steps whatever their label, errors at their
# step, refusals after the requests they counted, and the budget stop last.

ev_cols <- c("step", "at", "at_utc", "kind", "label", "detail", "note")

# Two tool logs past the mask trigger, a ledger item and a restart, played
# by a script of three replies.
ev_conversation <- function() {
  big <- function(label) paste0(label, ": ", strrep("all rows passed; ", 24))
  cl <- hr_script_client(list("Noted.", "Noted again.", "Revenue was 4.2 million."))
  conv <- hr_conversation(cl, system = "Rules.", condense = "mask", budget = 250,
                          mask_recent = 0, mask_keep = 0.7, ledger = TRUE)
  hr_add_turn(conv, big("Log"), origin = "tool", title = "the build log")
  hr_say(conv, "Read the log.")
  hr_ledger_add(conv, "Report every figure in euros.", turns = 2)
  hr_add_turn(conv, big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  hr_restart(conv)
  hr_say(conv, "What was revenue?")
  expect_identical(cl$remaining(), 0L)
  conv
}

test_that("a scripted conversation lists its ledger, mask and restart in order", {
  conv <- ev_conversation()
  ev <- hr_trace_events(conv$trace)
  expect_named(ev, ev_cols)
  expect_identical(ev$label, c("conversation.ledger", "conversation.mask",
                               "conversation.restart"))
  expect_identical(ev$kind, rep("local", 3))
  # Each row points at its step, and no request is a row.
  expect_identical(ev$step, c(2L, 4L, 5L))
  labels <- vapply(conv$trace$steps, function(s) s$label, "")
  expect_identical(labels[ev$step], ev$label)
  expect_identical(nrow(ev), sum(vapply(conv$trace$steps,
                                        function(s) identical(s$kind, "local"), logical(1))))
  expect_match(ev$detail[1], "op=add", fixed = TRUE)
  expect_match(ev$detail[2], "turns=1", fixed = TRUE)
  expect_match(ev$detail[3], "left_out=1,3,4", fixed = TRUE)
  expect_true(all(is.na(ev$note)))
})

test_that("core labels pass through: effort, bench.error, embed and truncate", {
  local_registries()
  hr_register_model("ev-reason", context_window = 128000L, max_output = 4096L, reasoning = TRUE,
                    input_usd = 1, output_usd = 1)
  pol <- hr_effort_escalate()
  cl <- hr_backend_client(function(m, p) {
    if (identical(p$effort, "low")) return(gr_result(TRUE, "Partial", finish_reason = "length"))
    paste("done at", p$effort)
  }, embed = function(texts, params) matrix(seq_len(length(texts) * 3L), nrow = length(texts)))
  tr <- hr_trace()
  hr_call(cl, "first", model = "ev-reason", trace = tr, label = "plan.draft", effort = pol)
  hr_effort_event(tr, "unclear")
  hr_call(cl, "second", model = "ev-reason", trace = tr, label = "plan.final", effort = pol)
  hr_call(cl, "third", model = "ev-reason", trace = tr, label = "plan.after", effort = pol)
  hr_embed(cl, c("alpha beta", "gamma delta"), model = "ev-reason", trace = tr)
  hr_truncate(paste(rep("word", 200), collapse = " "), 10, trace = tr, where = "plan.input")
  ev <- hr_trace_events(tr)
  local <- Filter(function(s) identical(s$kind, "local"), tr$steps)
  expect_identical(ev$label, vapply(local, function(s) s$label, ""))
  expect_true(all(c("effort.event", "effort.escalate", "effort.resolve", "embed",
                    "truncate") %in% ev$label))
  expect_identical(ev$step, vapply(local, function(s) s$step, 1L))

  ref <- hr_reference(list(q1 = "France"), "Paris", "a", split = "test")
  broken <- hr_arm("broken", function(item, ctx) stop("no route"))
  b <- hr_benchmark(broken, ref, runs = 5, client = NULL)
  bev <- hr_trace_events(attr(b, "traces")[[1]])
  expect_identical(bev$label, "bench.error")
  expect_identical(bev$detail, "message=no route")
})

test_that("document-layer labels pass through without the function knowing them", {
  reader <- hr_mock_client(function(m, p) {
    '{"can_answer": true, "answer": "45.2 million dollars", "next_query": ""}'
  })
  ch <- quiet(gr_segment(gr_example(), list(method = "sentence", max_tokens = 150)))
  read <- quiet(gr_read(ch, "What was revenue?", reader, "iterative"))
  ev <- hr_trace_events(read)
  local <- Filter(function(s) identical(s$kind, "local"), read$trace$steps)
  expect_identical(ev$label, vapply(local, function(s) s$label, ""))
  expect_true(all(c("preflight", "iterative.stop", "signal") %in% ev$label))
  ans <- quiet(answer_document(gr_example(), "What was revenue?", "thorough",
                               client = hr_mock_client(function(m, p) "45.2 million")))
  expect_true(all(c("ingest", "segment", "preflight") %in% hr_trace_events(ans)$label))
  # Any label, including one nobody has used before, is listed as written.
  tr <- hr_trace()
  harnessr:::trace_note(tr, "rerank.select", list(kept = 3L))
  harnessr:::trace_note(tr, "my.own.step", list(path = "/tmp/x.txt"))
  expect_identical(hr_trace_events(tr)$label, c("rerank.select", "my.own.step"))
  # The function body names none of the document layer's labels.
  body <- paste(deparse(hr_trace_events), collapse = "\n")
  for (lab in c("preflight", "iterative.stop", "segment", "ingest", "rerank")) {
    expect_false(grepl(lab, body, fixed = TRUE), info = lab)
  }
})

test_that("an error sits at its step and a refusal follows its calls, with no time", {
  n <- 0L
  cl <- hr_mock_client(function(m, p) {
    n <<- n + 1L
    if (n == 2L) gr_result(FALSE, error = "server said no", status = 500L) else "fine"
  })
  tr <- hr_trace(governor = hr_governor(max_calls = 3))
  hr_call(cl, "one", trace = tr, label = "first")
  hr_signal("demo.sure", TRUE, tr)
  hr_call(cl, "two", trace = tr, label = "second")
  harnessr:::trace_note(tr, "between", list(n = 1L))
  hr_call(cl, "three", trace = tr, label = "third")
  hr_call(cl, "four", trace = tr, label = "fourth")
  harnessr:::trace_note(tr, "after", list(n = 2L))
  ev <- hr_trace_events(tr)
  expect_identical(ev$kind, c("local", "error", "local", "refusal", "local", "budget_stop"))
  expect_identical(ev$label, c("signal", "second", "between", "fourth", "after", "calls"))
  # The error is at the step of the request that failed.
  expect_identical(ev$step[2], 3L)
  expect_false(tr$steps[[3]]$ok)
  expect_identical(ev$detail[2], "server said no")
  expect_identical(ev$at[2], tr$steps[[3]]$at)
  # The refusal counted three requests, so it follows the third (step 5).
  expect_identical(tr$refusals[[1]]$calls, 3L)
  expect_identical(ev$step[4], NA_integer_)
  expect_true(is.na(ev$at[4]) && is.na(ev$at_utc[4]))
  expect_match(ev$detail[4], "call cap reached", fixed = TRUE)
  expect_identical(ev$note[4], "not sent")
  # The budget stop is last, with no time.
  expect_identical(ev$detail[6], "stop_reason=calls")
  expect_true(is.na(ev$at[6]) && is.na(ev$at_utc[6]))
})

test_that("refusals before any request, past the requests, and a recovered error", {
  tr <- hr_trace()
  harnessr:::trace_note(tr, "a", list())
  tr$refusals <- list(list(label = "early", calls = 0L, message = "no"),
                      list(label = "folded", calls = 9L, message = "child"))
  tr$errors <- list(list(step = 1L, label = "a", error = "x", recovered = TRUE))
  tr$budget_stop <- TRUE
  tr$stop_reason <- "cost"
  ev <- hr_trace_events(tr)
  expect_identical(ev$label, c("early", "a", "a", "folded", "cost"))
  expect_identical(ev$kind, c("refusal", "local", "error", "refusal", "budget_stop"))
  expect_identical(ev$note[3], "recovered by a fallback")
  # A local step with no detail has NA detail.
  expect_true(is.na(ev$detail[2]))
})

test_that("a refusal follows a local step recorded before it in the same trace", {
  cl <- hr_mock_client(function(m, p) "ok")
  tr <- hr_trace(governor = hr_governor(max_calls = 1))
  hr_call(cl, "one", trace = tr, label = "first")
  hr_signal("demo.sure", TRUE, tr)
  hr_call(cl, "two", trace = tr, label = "second")
  harnessr:::trace_note(tr, "after", list())
  expect_identical(tr$refusals[[1]]$after_step, 2L)
  ev <- hr_trace_events(tr)
  expect_identical(ev$kind, c("local", "refusal", "local", "budget_stop"))
  expect_identical(ev$label, c("signal", "second", "after", "calls"))
  # The saved file gives the same order.
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  expect_identical(hr_trace_events(f), ev)
})

test_that("a refusal folded in from a child trace keeps its place among the parent's steps", {
  cl <- hr_mock_client(function(m, p) "ok")
  parent <- hr_trace()
  for (i in 1:3) hr_call(cl, paste("p", i), trace = parent, label = paste0("item1.", i))
  harnessr:::trace_note(parent, "item1.done", list())
  child <- hr_trace(governor = hr_governor(max_calls = 1))
  hr_call(cl, "c1", trace = child, label = "item2.a")
  hr_call(cl, "c2", trace = child, label = "item2.b")
  # The child's count of calls (1) is within the parent's three requests.
  expect_identical(child$refusals[[1]]$calls, 1L)
  harnessr:::trace_absorb(parent, child)
  harnessr:::trace_note(parent, "end", list())
  expect_identical(parent$refusals[[1]]$after_step, 5L)
  ev <- hr_trace_events(parent)
  expect_identical(ev$kind, c("local", "refusal", "local", "budget_stop"))
  expect_identical(ev$label, c("item1.done", "item2.b", "end", "calls"))
  # A child refusal saved with no after_step is placed after the child's
  # request its count ends at, in the parent's numbering.
  p2 <- hr_trace()
  for (i in 1:3) hr_call(cl, paste("p", i), trace = p2, label = paste0("item1.", i))
  harnessr:::trace_note(p2, "item1.done", list())
  old <- hr_trace()
  hr_call(cl, "c1", trace = old, label = "item2.a")
  harnessr:::trace_note(old, "item2.note", list())
  old$refusals <- list(list(label = "item2.b", calls = 1L, message = "no"))
  harnessr:::trace_absorb(p2, old)
  expect_identical(p2$refusals[[1]]$after_step, 5L)
  expect_identical(hr_trace_events(p2)$label, c("item1.done", "item2.b", "item2.note"))
})

test_that("refusals from a benchmark's runs follow the steps of the runs before them", {
  cl <- hr_mock_client(function(m, p) "Paris")
  ref <- hr_reference(list(q1 = "France?", q2 = "Again?"), c("Paris", "Paris"),
                      c("a", "b"), split = "test")
  arm <- hr_arm("two", function(item, ctx) {
    hr_call(ctx$client, "a", trace = ctx$trace, label = "first")
    hr_signal("mid", TRUE, ctx$trace)
    hr_call(ctx$client, "b", trace = ctx$trace, label = "second")$text
  })
  b <- suppressWarnings(suppressMessages(
    hr_benchmark(arm, ref, runs = 2, client = cl, governor = hr_governor(max_calls = 1))))
  tr <- attr(b, "trace")
  # Run 1 sent its first request and noted its signal; every later request
  # was refused.
  expect_length(tr$steps, 2L)
  ev <- hr_trace_events(tr)
  expect_identical(ev$kind, c("local", rep("refusal", 4), "budget_stop"))
  expect_identical(ev$label, c("signal", "second", "first", "first", "first", "calls"))
})

test_that("at_utc is NA exactly when no offset is known", {
  tr <- hr_trace()
  harnessr:::trace_note(tr, "a", list(n = 1L))
  harnessr:::trace_note(tr, "b", list(n = 2L))
  obj <- jsonlite::parse_json(as_json(tr), simplifyVector = FALSE)
  # A file from 0.7.0: local steps only, with no time in UTC, and no utc_offset.
  obj$steps <- lapply(obj$steps, function(s) s[names(s) != "ended_utc"])
  bare <- hr_trace_read(obj)
  expect_identical(bare$tz, "unknown")
  ev <- hr_trace_events(bare)
  expect_false(anyNA(ev$at))
  expect_true(all(is.na(ev$at_utc)))
  # With an offset saved, every local step is placed.
  obj$utc_offset <- -21600
  placed <- hr_trace_events(hr_trace_read(obj))
  expect_false(anyNA(placed$at_utc))
  expect_identical(attr(placed$at_utc, "tzone"), "UTC")
  want <- as.POSIXct(placed$at, format = "%Y-%m-%dT%H:%M:%OS", tz = "UTC") + 21600
  expect_equal(as.numeric(placed$at_utc), as.numeric(want))
  # A live trace knows its offset; it places a step at the moment it was noted.
  t0 <- Sys.time()
  live <- hr_trace_events(tr)
  expect_false(anyNA(live$at_utc))
  expect_lt(abs(as.numeric(live$at_utc[1]) - as.numeric(t0)), 60)
  # Inferred from a request's at and ended_utc when the file holds no offset.
  cl <- hr_mock_client(function(m, p) "ok")
  tr2 <- hr_trace()
  hr_call(cl, "x", trace = tr2)
  harnessr:::trace_note(tr2, "a", list())
  obj2 <- jsonlite::parse_json(as_json(tr2), simplifyVector = FALSE)
  obj2$steps[[2]]$ended_utc <- NULL
  inferred <- hr_trace_read(obj2)
  expect_identical(inferred$tz, "inferred")
  expect_false(anyNA(hr_trace_events(inferred)$at_utc))
})

test_that("signal rows carry the advisory note, and agreement signals the shared-error line", {
  tr <- hr_trace()
  hr_signal("demo.sure", TRUE, tr, item_id = "q1")
  hr_signal("demo.vote_agreement", c(0.9, 0.2), tr, item_id = c("a", "b"),
            refs = list(round = 1:2))
  harnessr:::trace_note(tr, "not.a.signal", list(signal = "agreement"))
  ev <- hr_trace_events(tr)
  expect_identical(ev$note, c("advisory, uncalibrated",
                              "advisory, uncalibrated; agreement cannot detect shared errors",
                              NA))
  expect_identical(ev$detail[1], "signal=demo.sure; type=logical; value=TRUE; item_id=q1")
  expect_identical(ev$detail[2], paste0("signal=demo.vote_agreement; type=numeric; ",
                                        "value=0.9,0.2; item_id=a,b; refs.round=1,2"))
})

test_that("detail is one line of at most 200 characters, masked under mask_secrets", {
  tr <- hr_trace()
  harnessr:::trace_note(tr, "long", list(text = paste(rep("word\nline\t", 100), collapse = "")))
  key <- paste0("sk-", strrep("a", 30))
  harnessr:::trace_note(tr, "keyed", list(header = paste("Bearer", key)))
  ev <- hr_trace_events(tr)
  expect_identical(nchar(ev$detail[1]), 200L)
  expect_match(ev$detail[1], "\\.\\.\\.$")
  expect_false(grepl("[\n\t]", ev$detail[1]))
  expect_match(ev$detail[2], key, fixed = TRUE)
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  hr_options(mask_secrets = TRUE)
  masked <- hr_trace_events(tr)
  expect_false(grepl(key, masked$detail[2], fixed = TRUE))
  expect_match(masked$detail[2], "<masked>", fixed = TRUE)
  # A key that crosses the 200-character cut is masked before the cut, so
  # no part of it is left.
  long_key <- paste0("sk-", strrep("b", 40))
  tr2 <- hr_trace()
  harnessr:::trace_note(tr2, "keyed", list(pad = strrep("x", 179), key = long_key))
  d <- hr_trace_events(tr2)$detail
  expect_lte(nchar(d), 200L)
  expect_match(d, "key=<masked>", fixed = TRUE)
  expect_false(grepl("sk-b", d, fixed = TRUE))
})

test_that("a trace with no events gives zero rows with the documented columns and types", {
  for (tr in list(hr_trace(), hr_trace_read(as_json(hr_trace())))) {
    ev <- hr_trace_events(tr)
    expect_identical(nrow(ev), 0L)
    expect_named(ev, ev_cols)
    expect_type(ev$step, "integer")
    expect_type(ev$at, "character")
    expect_s3_class(ev$at_utc, "POSIXct")
    expect_identical(attr(ev$at_utc, "tzone"), "UTC")
    for (f in c("kind", "label", "detail", "note")) expect_type(ev[[f]], "character")
  }
  # A run of requests only has no events either.
  cl <- hr_mock_client(function(m, p) "ok")
  tr <- hr_trace()
  hr_call(cl, "x", trace = tr)
  expect_identical(nrow(hr_trace_events(tr)), 0L)
})

test_that("live and loaded traces give the same events, from a path, text, list or answer", {
  conv <- ev_conversation()
  tr <- conv$trace
  hr_signal("demo.vote_agreement", c(0.9, 0.2), tr, item_id = c("a", "b"),
            refs = list(round = 1:2))
  tr$refusals <- list(list(label = "late", calls = 2L, message = "no"))
  tr$errors <- list(list(step = 3L, label = "conversation", error = "x"))
  tr$budget_stop <- TRUE
  tr$stop_reason <- "calls"
  live <- hr_trace_events(tr)
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  expect_identical(hr_trace_events(f), live)
  expect_identical(hr_trace_events(hr_trace_read(f)), live)
  expect_identical(hr_trace_events(paste(readLines(f), collapse = "\n")), live)
  expect_identical(hr_trace_events(jsonlite::read_json(f)), live)
  expect_identical(hr_trace_events(list(answer = "a", trace = tr)), live)
  # Steps: request, ledger, request, mask, restart, request, signal. The
  # error is at step 3 and the refusal follows the second request, step 3.
  expect_identical(live$kind, c("local", "error", "refusal", "local", "local", "local",
                                "budget_stop"))
  expect_error(hr_trace_events(tempfile(fileext = ".json")), class = "gr_file_not_found")
  expect_error(hr_trace_events(data.frame(step = 1)), class = "gr_replay_unreadable")
})

test_that("hr_trace_events() lives in a core file", {
  layers <- boundary_layers()
  expect_identical(layers$layer[layers$name == "hr_trace_events"], "core")
})

test_that("a local step is placed by its own UTC time when the clocks change during a run", {
  tr <- hr_trace()
  hr_call(hr_mock_client("ok"), "x", trace = tr)
  trace_note(tr, "a", list(n = 1L))
  hr_call(hr_mock_client("ok"), "y", trace = tr)
  # A local step holds both stamps, of one moment.
  st <- tr$steps[[2]]
  expect_match(st$ended_utc, "^\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d\\.\\d{3}Z$")
  expect_equal(as.numeric(hr_trace_events(tr)$at_utc[1]), parse_utc_stamp(st$ended_utc))
  # New York, 1 November 2026: clocks go back an hour at 06:00 UTC.
  put <- function(i, at, utc) {
    tr$steps[[i]]$at <- paste0("2026-11-01T", at, ".000")
    tr$steps[[i]]$ended_utc <- paste0("2026-11-01T", utc, ".000Z")
  }
  put(1, "01:50:00", "05:50:00")
  put(2, "01:49:00", "05:49:00")
  put(3, "01:10:00", "06:10:00")
  tr$started <- as.POSIXct("2026-11-01 05:40:00", tz = "UTC")
  utc <- function(x) format(hr_trace_events(x)$at_utc, "%H:%M:%S", tz = "UTC")
  expect_identical(utc(tr), "05:49:00")
  expect_identical(utc(hr_trace_read(as_json(tr))), "05:49:00")
  # The last step a local one, before the change.
  tr$steps <- tr$steps[c(1, 3, 2)]
  put(2, "01:10:00", "05:41:00")
  expect_identical(hr_trace_summary(tr)$elapsed_s, 600)
  # A step saved without the field is placed by the one offset of the trace.
  tr$steps <- tr$steps[c(1, 3)]
  tr$steps[[2]]$ended_utc <- NULL
  expect_identical(utc(tr), "05:49:00")
})

test_that("an error is placed by its request's own UTC time when the clocks change during a run", {
  tr <- hr_trace()
  hr_call(hr_mock_client("ok"), "x", trace = tr)
  hr_call(hr_mock_client(function(m, p) stop("network down")), "y", trace = tr)
  trace_note(tr, "a", list(n = 1L))
  hr_call(hr_mock_client("ok"), "z", trace = tr)
  expect_equal(as.numeric(hr_trace_events(tr)$at_utc[1]), parse_utc_stamp(tr$steps[[2]]$ended_utc))
  # New York, 1 November 2026: clocks go back an hour at 06:00 UTC.
  put <- function(i, at, utc) {
    tr$steps[[i]]$at <- paste0("2026-11-01T", at, ".000")
    tr$steps[[i]]$ended_utc <- paste0("2026-11-01T", utc, ".000Z")
  }
  put(1, "01:48:00", "05:48:00")
  put(2, "01:50:00", "05:50:00")
  put(3, "01:55:00", "05:55:00")
  put(4, "01:10:00", "06:10:00")
  for (x in list(tr, hr_trace_read(as_json(tr)))) {
    ev <- hr_trace_events(x)
    expect_identical(ev$kind, c("error", "local"))
    expect_identical(format(ev$at_utc, "%H:%M:%S", tz = "UTC"), c("05:50:00", "05:55:00"))
  }
  # An error of a step the trace does not hold has no time, and moves no other.
  tr$errors <- c(list(list(step = 0L, label = "x", error = "e")), tr$errors)
  expect_identical(format(hr_trace_events(tr)$at_utc, "%H:%M:%S", tz = "UTC"),
                   c(NA, "05:50:00", "05:55:00"))
})
