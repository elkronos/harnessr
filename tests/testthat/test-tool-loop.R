# test-tool-loop.R: hr_tool_loop() runs read-only tools under caps.
# Offline: every reply is scripted.

add_tool <- function() {
  hr_tool_fn(hr_tool("add", "Add two numbers.",
                     list(type = "object",
                          properties = list(a = list(type = "number"), b = list(type = "number")),
                          required = list("a", "b"))),
             function(args) as.character(args$a + args$b))
}
call_of <- function(id, name = "add", args = '{"a": 2, "b": 3}') {
  list(reply = "", tool_calls = list(list(id = id, name = name, arguments = args)))
}
ask <- list(list(role = "user", content = "What is 2 + 3?"))

test_that("a tool call runs, its result goes back, and the answer ends the loop", {
  seen <- NULL
  cl <- hr_script_client(list(call_of("c1"), "The sum is 5."))
  out <- hr_tool_loop(cl, ask, add_tool(), model = "mock-model")
  expect_s3_class(out, "hr_tool_loop")
  expect_identical(out$stop, "answered")
  expect_identical(out$text, "The sum is 5.")
  expect_identical(out$steps, 2L)
  expect_identical(out$calls$name, "add")
  expect_true(out$calls$ok)
  tool_msg <- Filter(function(m) identical(m$role, "tool"), out$messages)
  expect_length(tool_msg, 1L)
  expect_identical(tool_msg[[1]]$content, "5")
  expect_identical(tool_msg[[1]]$tool_call_id, "c1")
  ev <- hr_trace_events(out$trace)
  expect_true("event.tool" %in% ev$label)
  expect_output(print(out), "answered after 2 step")
})

test_that("a write tool is refused before anything is sent", {
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; "x" })
  writer <- hr_tool_fn(hr_tool("write_file", "Write a file."), function(args) "ok",
                       read_only = FALSE)
  expect_error(hr_tool_loop(cl, ask, list(add_tool(), writer)), "read-only",
               class = "gr_bad_setting")
  expect_identical(sent, 0L)
  expect_error(hr_tool_loop(cl, ask, list(hr_tool("x", "y"))), class = "gr_bad_setting")
  expect_error(hr_tool_fn("add", identity), class = "gr_bad_setting")
  expect_error(hr_tool_loop(cl, ask, add_tool(), max_steps = 0), class = "gr_bad_setting")
  expect_error(hr_tool_loop(cl, ask, add_tool(), max_usd = Inf), class = "gr_bad_setting")
})

test_that("the step cap stops a model that never answers", {
  cl <- hr_script_client(lapply(1:10, function(i) call_of(paste0("c", i))))
  out <- hr_tool_loop(cl, ask, add_tool(), model = "mock-model", max_steps = 3)
  expect_identical(out$stop, "steps")
  expect_identical(out$steps, 3L)
  expect_identical(nrow(out$calls), 3L)
  expect_identical(out$text, "")
  ev <- hr_trace_events(out$trace)
  expect_true("event.cap" %in% ev$label)
})

test_that("the dollar and token caps stop the loop before a request passes them", {
  local_registries()
  hr_register_model("loop-model", context_window = 100000L, max_output = 1000L,
                    input_usd = 1000, output_usd = 1000)
  cl <- hr_script_client(lapply(1:10, function(i) call_of(paste0("c", i))))
  out <- hr_tool_loop(cl, ask, add_tool(), model = "loop-model", max_usd = 0.01,
                      max_output = 100)
  expect_identical(out$stop, "cost")
  expect_identical(out$steps, 0L)
  out <- hr_tool_loop(cl, ask, add_tool(), model = "mock-model", max_tokens = 5,
                      max_output = 100)
  expect_identical(out$stop, "tokens")
  # The trace's own governor comes back as it was.
  tr <- hr_trace(governor = hr_governor(max_calls = 50))
  hr_tool_loop(hr_script_client(list("done")), ask, add_tool(), model = "mock-model", trace = tr)
  expect_identical(tr$governor$max_calls, 50)
  expect_identical(tr$governor$max_cost_usd, hr_governor(max_calls = 50)$max_cost_usd)
})

test_that("bad calls come back to the model as errors and do not stop the loop", {
  boom <- hr_tool_fn(hr_tool("boom", "Fails."), function(args) stop("no such row"))
  cl <- hr_script_client(list(
    call_of("c1", name = "nope"),
    call_of("c2", args = "not json"),
    call_of("c3", name = "boom", args = "{}"),
    "Gave up."))
  out <- hr_tool_loop(cl, ask, list(add_tool(), boom), model = "mock-model")
  expect_identical(out$stop, "answered")
  expect_identical(out$calls$ok, c(FALSE, FALSE, FALSE))
  msgs <- vapply(Filter(function(m) identical(m$role, "tool"), out$messages),
                 function(m) m$content, character(1))
  expect_match(msgs[1], "no tool named 'nope'")
  expect_match(msgs[2], "JSON object")
  expect_match(msgs[3], "no such row")
})

test_that("a long result is cut and says so", {
  big <- hr_tool_fn(hr_tool("big", "Returns a lot."), function(args) strrep("a", 5000))
  cl <- hr_script_client(list(call_of("c1", name = "big", args = "{}"), "ok"))
  out <- hr_tool_loop(cl, ask, big, model = "mock-model", max_result_chars = 100)
  msg <- Filter(function(m) identical(m$role, "tool"), out$messages)[[1]]$content
  expect_match(msg, "[cut: the result had 5000 characters; 100 are shown]", fixed = TRUE)
})

test_that("a failed request ends the loop with its error", {
  cl <- hr_script_client(list(list(status = 500L, reply = "")))
  out <- quiet(hr_tool_loop(cl, ask, add_tool(), model = "mock-model"))
  expect_identical(out$stop, "error")
  expect_false(is.na(out$error))
})

test_that("a reply cut off at the output cap is not reported as finished", {
  cut <- function(text) gr_result(TRUE, text, finish_reason = "length")
  script <- function(replies) {
    n <- 0L
    hr_mock_client(function(m, p) replies[[n <<- n + 1L]])
  }
  out <- hr_tool_loop(script(list(cut("The sum "))), ask, add_tool(), model = "mock-model")
  expect_identical(out$stop, "cut_off")
  expect_identical(out$text, "The sum ")
  expect_identical(out$steps, 1L)
  out <- hr_tool_loop(script(list(cut("The sum "), "is 5.")), ask, add_tool(),
                      model = "mock-model", continue_cut = TRUE)
  expect_identical(out$stop, "answered")
  expect_identical(out$text, "The sum is 5.")
  # Asked for the rest once, not again.
  out <- hr_tool_loop(script(list(cut("The "), cut("sum "), "is 5.")), ask, add_tool(),
                      model = "mock-model", continue_cut = TRUE)
  expect_identical(out$stop, "cut_off")
  expect_identical(out$text, "The sum ")
  # The rest that never came leaves the start, marked cut.
  out <- hr_tool_loop(script(list(cut("The sum "))), ask, add_tool(), model = "mock-model",
                      continue_cut = TRUE, max_steps = 1)
  expect_identical(out$stop, "cut_off")
  expect_identical(out$text, "The sum ")
  expect_error(hr_tool_loop(script(list("x")), ask, add_tool(), continue_cut = NA),
               class = "gr_bad_setting")
})

test_that("limits past the integer range work as very large ones", {
  cl <- hr_script_client(list(call_of("c1"), "The sum is 5."))
  out <- expect_no_warning(hr_tool_loop(cl, ask, add_tool(), model = "mock-model", max_steps = 3e9,
                                        max_result_chars = 3e9))
  expect_identical(out$stop, "answered")
  expect_identical(Filter(function(m) identical(m$role, "tool"), out$messages)[[1]]$content, "5")
})

test_that("a call that gives an argument twice is answered with an error, not run", {
  ran <- 0
  got <- harnessr:::tool_loop_run1(list(name = "f", arguments = '{"q": "a", "q": "b"}'),
                                   list(f = function(args) { ran <<- ran + 1; "done" }), 100)
  expect_false(got$ok)
  expect_match(got$text, "once")
  expect_identical(ran, 0)
})

test_that("a continued reply keeps its start when the model calls a tool on the way", {
  cut <- function(text) gr_result(TRUE, text, finish_reason = "length")
  run <- function(replies, ...) {
    n <- 0L
    cl <- hr_mock_client(function(m, p) replies[[n <<- n + 1L]])
    hr_tool_loop(cl, ask, add_tool(), model = "mock-model", continue_cut = TRUE, ...)
  }
  uses <- function(text = "") {
    gr_result(TRUE, text, tool_calls = list(list(id = "c1", name = "add", arguments = '{"a": 2, "b": 3}')))
  }
  out <- run(list(cut("Part one, "), uses(), "part two."))
  expect_identical(out$stop, "answered")
  expect_identical(out$text, "Part one, part two.")
  # What the model wrote beside the call is part of the reply as well.
  out <- run(list(cut("Part one, "), uses("part two, "), "part three."))
  expect_identical(out$text, "Part one, part two, part three.")
  # A cap after the call: nothing is lost and nothing comes twice.
  out <- run(list(cut("Part one, "), uses("part two, ")), max_steps = 2)
  expect_identical(out$stop, "steps")
  expect_identical(out$text, "Part one, part two, ")
  # A reply cut off after the tool call is continued once too.
  out <- run(list(cut("A"), uses("B"), cut("C"), "D"))
  expect_identical(out$stop, "answered")
  expect_identical(out$text, "ABCD")
})

test_that("a loop stopped by a cap returns the text of the last reply", {
  said <- function(text) {
    list(reply = text, tool_calls = list(list(id = text, name = "add", arguments = '{"a": 2, "b": 3}')))
  }
  out <- hr_tool_loop(hr_script_client(list(said("thinking"), said("more"))), ask, add_tool(),
                      model = "mock-model", max_steps = 2)
  expect_identical(out$stop, "steps")
  expect_identical(out$text, "more")
})

test_that("a continued reply keeps the text of every tool turn on the way", {
  run <- function(replies, ...) {
    n <- 0L
    cl <- hr_mock_client(function(m, p) replies[[n <<- n + 1L]])
    hr_tool_loop(cl, ask, add_tool(), model = "mock-model", continue_cut = TRUE, ...)
  }
  cut <- function(text) gr_result(TRUE, text, finish_reason = "length")
  uses <- function(text = "") {
    gr_result(TRUE, text, tool_calls = list(list(id = "c1", name = "add", arguments = '{"a": 2, "b": 3}')))
  }
  out <- run(list(cut("A "), uses("B "), uses("C "), "D"))
  expect_identical(out$stop, "answered")
  expect_identical(out$text, "A B C D")
  expect_identical(run(list(cut("A "), uses(), uses("C "), "D"))$text, "A C D")
  expect_identical(run(list(cut("A "), uses("B "), uses("C "), uses("D "), "E"))$text, "A B C D E")
  # The same start stopped by a cap holds the same text.
  out <- run(list(cut("A "), uses("B "), uses("C ")), max_steps = 3)
  expect_identical(out$stop, "steps")
  expect_identical(out$text, "A B C ")
  # A second cut, two tool turns after the first, is continued as well.
  out <- run(list(cut("A "), uses("B "), uses("C "), cut("D "), uses("E "), uses("F "), "G"))
  expect_identical(out$text, "A B C D E F G")
  # What came before the first cut is not part of the continued reply.
  expect_identical(run(list(uses("note "), cut("A "), uses("B "), "C"))$text, "A B C")
})

test_that("a tool gets a whole number no double holds as its digits", {
  seen <- list()
  run <- function(json) {
    fn <- hr_tool_fn(hr_tool("look", "Look.", list(type = "object", properties = list(id = list(type = "integer")))),
                     function(args) {
                       seen[[length(seen) + 1L]] <<- args$id
                       "found"
                     })
    asked <- FALSE
    cl <- hr_mock_client(function(m, p) {
      if (asked) return("done")
      asked <<- TRUE
      harnessr:::gr_result(TRUE, tool_calls = list(list(id = "c1", name = "look", arguments = json)))
    })
    hr_tool_loop(cl, list(list(role = "user", content = "Go")), fn)
  }
  for (id in c("1234567890123456789", "9007199254740993", "1734307200123456", "7")) run(sprintf('{"id":%s}', id))
  run('{"id":"1234567890123456789 or so"}')
  expect_equal(seen, list("1234567890123456789", "9007199254740993", 1734307200123456, 7,
                          "1234567890123456789 or so"))
  # A tool whose result is a 64-bit integer says its value.
  expect_identical(harnessr:::tool_loop_run1(list(name = "n", arguments = "{}"),
                                             list(n = function(args) as_int64("9007199254740993")), 100)$text,
                   "9007199254740993")
})

test_that("a schema reply gives a whole number no double holds as its digits", {
  schema <- list(type = "object", properties = list(id = list(type = "integer"), n = list(type = "integer")),
                 required = list("id", "n"))
  got <- harnessr:::json_reply('{"id": 1849273645182930947, "n": 3}', schema)
  expect_true(got$ok)
  expect_identical(got$value, list(id = "1849273645182930947", n = 3L))
  got <- harnessr:::json_reply('```json\n{"id": 1849273645182930947, "n": 3}\n```', schema)
  expect_identical(got$value$id, "1849273645182930947")
  cl <- hr_mock_client(function(m, p) '{"id": 1849273645182930947, "id__quote": "Post 1849273645182930947."}')
  out <- quiet(gr_extract("Post 1849273645182930947.", gr_fields(id = "The id of the post."), client = cl))
  expect_identical(out$table$id, "1849273645182930947")
})
