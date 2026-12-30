# hr_effort_escalate(): a limit on raises that is not an integer.

fix2_escalate_model <- function() {
  hr_register_model("fix2-esc", context_window = 100000, max_output = 4000,
                    input_usd = 1, output_usd = 1, reasoning = TRUE)
  "fix2-esc"
}

test_that("max_escalations = Inf is kept as no limit, never as NA", {
  expect_no_warning(pol <- hr_effort_escalate(max_escalations = Inf))
  expect_identical(pol$max_escalations, Inf)
  expect_false(is.na(pol$max_escalations))
  out <- capture.output(print(pol))
  expect_true(any(grepl("no limit on raises", out, fixed = TRUE)))
})

test_that("a whole number above the integer range is kept, never as NA", {
  expect_no_warning(pol <- hr_effort_escalate(max_escalations = 1e10))
  expect_identical(pol$max_escalations, 1e10)
  out <- capture.output(print(pol))
  expect_true(any(grepl("at most 10000000000 time(s) a run", out, fixed = TRUE)))
})

test_that("a limit in the integer range is stored and printed as before", {
  pol <- hr_effort_escalate(max_escalations = 2)
  expect_identical(pol$max_escalations, 2L)
  expect_identical(hr_effort_escalate()$max_escalations, 1L)
  expect_identical(hr_effort_escalate(max_escalations = 0)$max_escalations, 0L)
  expect_identical(hr_effort_escalate(max_escalations = .Machine$integer.max)$max_escalations,
                   .Machine$integer.max)
  out <- capture.output(print(pol))
  expect_true(any(grepl("at most 2 time(s) a run", out, fixed = TRUE)))
})

test_that("limits that are not a count are still refused", {
  for (bad in list(-Inf, NaN, NA_real_, NA_integer_, 1.5, -1, c(1, 2), "1", NULL, TRUE)) {
    expect_error(hr_effort_escalate(max_escalations = bad), class = "gr_bad_setting")
  }
})

test_that("with no limit every stage after a trigger is raised, without an error", {
  model <- fix2_escalate_model()
  efforts <- character(0)
  cut <- hr_mock_client(function(m, p) {
    efforts <<- c(efforts, p$effort %||% NA_character_)
    gr_result(TRUE, text = "x", finish_reason = "length")
  })
  pol <- hr_effort_escalate(max_escalations = Inf)
  tr <- hr_trace()
  labels <- c("extract.a", "merge.a", "check.a", "final.a")
  for (lab in labels) {
    r <- hr_call(cut, "hi", model = model, trace = tr, label = lab, effort = pol)
    expect_true(r$ok)
  }
  expect_identical(efforts, c("low", "high", "high", "high"))
  log <- hr_effort_log(tr)
  expect_identical(nrow(log), 3L)
  expect_identical(log$stage, labels[-1])
  expect_identical(log$resolved, c(FALSE, FALSE, FALSE))
})

test_that("the default limit of one raise still goes back to base", {
  model <- fix2_escalate_model()
  efforts <- character(0)
  cut <- hr_mock_client(function(m, p) {
    efforts <<- c(efforts, p$effort %||% NA_character_)
    gr_result(TRUE, text = "x", finish_reason = "length")
  })
  pol <- hr_effort_escalate()
  tr <- hr_trace()
  for (lab in c("extract.a", "merge.a", "check.a")) {
    hr_call(cut, "hi", model = model, trace = tr, label = lab, effort = pol)
  }
  expect_identical(efforts, c("low", "high", "low"))
  expect_identical(nrow(hr_effort_log(tr)), 1L)
})

test_that("a trace under a policy with no limit saves and reads back", {
  model <- fix2_escalate_model()
  cut <- hr_mock_client(function(m, p) gr_result(TRUE, text = "x", finish_reason = "length"))
  pol <- hr_effort_escalate(max_escalations = Inf)
  tr <- hr_trace()
  for (lab in c("extract.a", "merge.a", "check.a")) {
    hr_call(cut, "hi", model = model, trace = tr, label = lab, effort = pol)
  }
  path <- tempfile(fileext = ".json")
  on.exit(unlink(path), add = TRUE)
  hr_trace_save(tr, path)
  back <- hr_trace_read(path)
  expect_identical(hr_effort_log(back)$stage, hr_effort_log(tr)$stage)
})

# A batch of requests, each with a trace of its own as in a worker process.
# With a replay client the items run in this process, so no worker is needed.
fix2_escalate_batch <- function(tr, label, send, n = 3L) {
  harnessr:::gr_lapply(seq_len(n), function(i, trace) send(trace, label), parallel = TRUE,
                       workers = 2, trace = tr, client = structure(list(), class = "gr_replay_client"))
}

# Runs stages given as c(label = how): "one" request or a "batch". A stage
# named in `cut` has its replies cut off. Returns what went out and the log.
fix2_escalate_run <- function(stages, cut, max_escalations = 5, batched = TRUE, meta = list()) {
  model <- fix2_escalate_model()
  sent <- data.frame(label = character(0), effort = character(0))
  pol <- hr_effort_escalate(max_escalations = max_escalations)
  tr <- hr_trace(meta = meta)
  now <- NULL
  cl <- hr_mock_client(function(m, p) {
    sent[nrow(sent) + 1L, ] <<- list(now, p$effort %||% NA_character_)
    gr_result(TRUE, text = "x", finish_reason = if (now %in% cut) "length" else "stop")
  })
  send <- function(trace, label) {
    now <<- label
    hr_call(cl, "hi", model = model, trace = trace, label = label, effort = pol)$text
  }
  for (lab in names(stages)) {
    if (stages[[lab]] == "one") send(tr, lab)
    else if (batched) fix2_escalate_batch(tr, lab, send)
    else for (i in 1:3) send(tr, lab)
  }
  notes <- vapply(Filter(function(s) identical(s$kind, "local"), tr$steps), function(s) s$label, "")
  list(sent = sent, log = hr_effort_log(tr), notes = notes, trace = tr)
}

test_that("a parallel batch is raised, counted and logged as the same requests in turn", {
  cases <- list(
    # The stage before the batch was cut: the batch goes out raised, once.
    list(c(s.one = "one", s.two = "one", s.three = "batch", s.four = "one"), "s.two"),
    # The first stage is a batch, and so is the next.
    list(c(s.one = "batch", s.two = "batch", s.three = "one"), "s.one"),
    # The batch itself is cut, raised already or not.
    list(c(s.one = "one", s.two = "batch", s.three = "one"), c("s.one", "s.two")),
    # Two batches in one stage, and a batch in the stage of the request before.
    list(c(s.one = "one", s.two = "one", s.two.level2 = "batch", s.two.level3 = "batch",
           s.three = "one"), "s.one"),
    # Nothing fired.
    list(c(s.one = "one", s.two = "batch", s.three = "one"), character(0)))
  for (case in cases) {
    for (most in c(1, 5)) {
      a <- fix2_escalate_run(case[[1]], case[[2]], most, batched = FALSE)
      b <- fix2_escalate_run(case[[1]], case[[2]], most)
      expect_identical(b$sent, a$sent)
      expect_identical(b$log, a$log)
      expect_identical(b$notes, a$notes)
    }
  }
  first <- fix2_escalate_run(cases[[1]][[1]], "s.two")
  expect_identical(first$sent$effort, c("low", "low", "high", "high", "high", "low"))
  expect_identical(first$log$stage, "s.three")
  expect_identical(first$log$calls, 3L)
  # The items' traces took the run's standing with them; the run's meta did not.
  expect_null(first$trace$meta$effort_batch)
})

test_that("a batch under no escalation policy leaves nothing of one on the run", {
  model <- fix2_escalate_model()
  cl <- hr_mock_client(function(m, p) gr_result(TRUE, text = "x", finish_reason = "length"))
  tr <- hr_trace()
  fix2_escalate_batch(tr, "s.one", function(trace, label) {
    hr_call(cl, "hi", model = model, trace = trace, label = label, effort = "low")$text
  })
  expect_null(harnessr:::effort_state_list(tr))
  expect_identical(tr$calls, 3L)
})

test_that("a raise made on a trace is in the effort log of the trace it is folded into", {
  model <- fix2_escalate_model()
  cl <- hr_mock_client(function(m, p) gr_result(TRUE, text = "x", finish_reason = "length"))
  pol <- hr_effort_escalate()
  send <- function(tr, labels) for (lab in labels) {
    hr_call(cl, "hi", model = model, trace = tr, label = lab, effort = pol)
  }
  child <- hr_trace()
  send(child, c("map.answer", "reduce"))
  parent <- hr_trace()
  send(parent, c("plan.a", "plan.b"))
  own <- hr_effort_log(parent)
  state <- harnessr:::effort_state_list(parent)
  harnessr:::trace_absorb(parent, child)
  # The run's own state is as it was, so its next stage goes out as it would.
  expect_identical(harnessr:::effort_state_list(parent), state)
  log <- hr_effort_log(parent)
  expect_identical(log, rbind(own, hr_effort_log(child)))
  expect_identical(log$stage, c("plan.b", "reduce"))
  expect_identical(sum(hr_decisions(parent)$point == "effort_escalate"), 2L)
  # A run that made no request of its own, folded in twice over.
  outer <- hr_trace()
  harnessr:::trace_absorb(outer, child)
  top <- hr_trace()
  harnessr:::trace_absorb(top, outer)
  expect_identical(hr_effort_log(top), hr_effort_log(child))
  # In order: what was folded in before the run's own first raise comes first.
  send(outer, c("plan.a", "plan.b"))
  expect_identical(hr_effort_log(outer)$stage[[1]], "reduce")
  # Saved and read back.
  for (tr in list(parent, top)) {
    path <- tempfile(fileext = ".json")
    hr_trace_save(tr, path)
    expect_identical(hr_effort_log(hr_trace_read(path)), hr_effort_log(tr))
    unlink(path, expand = FALSE)
  }
  plain <- hr_trace()
  harnessr:::trace_absorb(plain, hr_trace())
  expect_false("effort_folded" %in% names(harnessr:::trace_save_list(plain)))
})
