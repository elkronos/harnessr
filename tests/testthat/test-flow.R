# test-flow.R: steps wired as a graph. Every step here is plain R or a mock
# client.

add <- function(name, by = name) hr_step(name, function(input, ctx) c(unlist(input), by))
plus <- function(name, by = 1) hr_step(name, function(input, ctx) input + by)
passes_of <- function(trace) {
  d <- lapply(trace$steps, `[[`, "detail")
  vapply(d[vapply(d, function(x) !is.null(x$flow), NA)],
         function(x) paste(x$step, x$pass, x$outcome), "")
}

test_that("a flow of plain steps runs as a chain does", {
  steps <- list(add("a"), add("b"), add("c"))
  flow <- do.call(hr_flow, c(steps, name = "line"))
  chain <- do.call(hr_chain, c(steps, name = "line"))
  expect_s3_class(flow, "hr_arm")
  expect_identical(flow$run("x", list()), chain$run("x", list()))
  expect_named(attr(flow, "hr_steps"), c("a", "b", "c"))
})

test_that("steps branch and join, each given what the steps it follows returned", {
  seen <- list()
  look <- function(name) hr_step(name, function(input, ctx) {
    seen[[name]] <<- list(input = input, results = names(ctx$results), step = ctx$step)
    paste0(name, "(", paste(names(input), unlist(input), collapse = "+"), ")")
  })
  flow <- hr_flow(split = add("split"), left = hr_node(look("left"), after = "split"),
                  right = hr_node(look("right"), after = "split"),
                  own = hr_node(look("own"), after = character(0)),
                  join = hr_node(look("join"), after = c("left", "right")), name = "f",
                  out = hr_node(look("out"), after = c("join", "own")))
  flow$run("item", list())
  expect_identical(seen$left$input, c("item", "split"))
  expect_identical(seen$own$input, "item")
  expect_named(seen$join$input, c("left", "right"))
  expect_identical(seen$left$step, "left")
  expect_setequal(seen$out$results, c("split", "left", "right", "own", "join"))
})

test_that("a step runs only when its condition holds, and what follows it is skipped too", {
  route <- function(...) hr_flow(size = plus("size", 0),
    small = hr_node(plus("small", 1), after = "size", when = function(x) x < 10),
    after_small = hr_node(plus("after_small", 1), after = "small"),
    large = hr_node(plus("large", 100), after = "size", when = function(x) x >= 10), ..., name = "route")
  expect_identical(route()$run(1, list()), 3)
  expect_identical(route()$run(10, list()), 110)
  joined <- route(join = hr_node(hr_step("join", function(input, ctx) input),
                                 after = c("after_small", "large")))
  expect_identical(joined$run(1, list()), list(after_small = 3))
  expect_identical(joined$run(10, list()), list(large = 110))
  # Two last steps that both ran are both returned; none is an error.
  both <- hr_flow(a = plus("a"), b = hr_node(plus("b"), after = "a"),
                  c = hr_node(plus("c", 2), after = "a"), name = "both")
  expect_identical(both$run(0, list()), list(b = 2, c = 3))
  none <- hr_flow(a = plus("a"), b = hr_node(plus("b"), when = function(x) FALSE), name = "none")
  expect_error(none$run(0, list()), "each was skipped", class = "hr_flow_no_result")
  odd <- hr_flow(a = plus("a"), b = hr_node(plus("b"), when = function(x) NA), name = "odd")
  expect_error(odd$run(0, list()), "TRUE or FALSE", class = "hr_bad_flow")
})

test_that("a loop goes back until it is done, or as often as it may", {
  loop <- function(max_times, at_limit = "stop") {
    hr_flow(start = plus("start", 0), check = plus("check", 0),
            more = hr_node(plus("more"), back_to = "check", when = function(x) x < 3,
                           max_times = max_times, at_limit = at_limit),
            final = plus("final", 100), name = "loop", max_usd = 1)
  }
  tr <- hr_trace()
  expect_identical(loop(3)$run(0, list(trace = tr)), 103)
  expect_identical(passes_of(tr), c("start 1 ran", "check 1 ran", "more 1 ran", "check 2 ran", "more 2 ran",
                                    "check 3 ran", "more 3 ran", "check 4 ran", "more 3 skipped",
                                    "final 1 ran"))
  expect_error(loop(2)$run(0, list()), "2 time\\(s\\)", class = "hr_flow_limit")
  expect_identical(loop(2, "go_on")$run(0, list()), 102)
  expect_identical(loop(2)$run(5, list()), 105)
  # A loop may end the flow: the step it goes back to gives the result.
  last <- hr_flow(a = plus("a", 0), more = hr_node(plus("more"), back_to = "a", when = function(x) x < 3,
                                                   max_times = 5), name = "last", max_usd = 1)
  expect_identical(last$run(0, list()), 3)
  # A set number of rounds.
  twice <- hr_flow(a = plus("a", 0), again = hr_node(plus("again"), back_to = "a", max_times = 2,
                                                     at_limit = "go_on"),
                   b = plus("b", 0), name = "twice", max_usd = 1)
  expect_identical(twice$run(0, list()), 2)
})

test_that("a loop may hold another, whose count starts again", {
  flow <- hr_flow(a = plus("a", 0), b = plus("b", 0),
                  inner = hr_node(plus("inner"), back_to = "b", max_times = 2, at_limit = "go_on"),
                  c = plus("c", 0),
                  outer = hr_node(plus("outer", 10), back_to = "a", max_times = 2, at_limit = "go_on"),
                  end = plus("end", 0), name = "nested", max_usd = 1)
  tr <- hr_trace()
  expect_identical(flow$run(0, list(trace = tr)), 26)
  expect_identical(sum(startsWith(passes_of(tr), "inner") & endsWith(passes_of(tr), "ran")), 6L)
  expect_identical(sum(startsWith(passes_of(tr), "end")), 1L)
})

test_that("wiring that cannot run is refused when the flow is built", {
  bad <- function(..., msg, class = "hr_bad_flow") {
    expect_error(hr_flow(..., name = "f", max_usd = 1), msg, class = class)
  }
  a <- plus("a")
  b <- plus("b")
  third <- plus("c")
  no <- function(x) FALSE
  bad(msg = "no steps")
  bad(a, a, msg = "more than once")
  bad(a, 3, msg = "not a step")
  bad(a, b = hr_node(b, after = "z"), msg = "'z', which is not one")
  bad(hr_node(a, after = "b"), hr_node(b, after = "a"), msg = "wait for each other")
  bad(a, hr_node(b, back_to = "c", when = no, max_times = 1), third, msg = "does not come before")
  bad(a, hr_node(b, back_to = "b", when = no, max_times = 1), msg = "does not come before")
  bad(a, hr_node(b, back_to = "a", when = no, max_times = 1), hr_node(third, after = "b"), msg = "goes back to")
  bad(a, b, hr_node(plus("j"), after = c("a", "b")),
      hr_node(third, back_to = "j", when = no, max_times = 1), msg = "takes one input")
  bad(a, hr_node(b, after = "a", back_to = "a", when = no, max_times = 1),
      hr_node(third, after = "a", back_to = "a", when = no, max_times = 1), msg = "overlap")
  # z is outside the outer loop and waits for it; the inner loop waits for z.
  bad(a, b, z = hr_node(plus("z"), after = "a"),
      inner = hr_node(plus("inner"), after = c("b", "z"), back_to = "b", when = no, max_times = 1),
      outer = hr_node(plus("outer"), after = "b", back_to = "a", when = no, max_times = 1),
      end = hr_node(plus("end"), after = "z"), msg = "inside a loop|overlap")
  expect_error(hr_flow(a, hr_node(b, back_to = "a", when = no, max_times = 1), third, name = "f"),
               "needs `max_usd`", class = "hr_bad_flow")
  for (usd in list(0, -1, Inf, NA_real_, "1", c(1, 2))) {
    expect_error(hr_flow(a, name = "f", max_usd = usd), "max_usd", class = "hr_bad_flow")
  }
  for (n in list(NULL, 0, 1.5, Inf, NA, "2", c(1, 2))) {
    expect_error(hr_node(a, back_to = "b", when = no, max_times = n), "max_times", class = "hr_bad_flow")
  }
  expect_error(hr_node(a, back_to = "b", max_times = 2), "always reaches", class = "hr_bad_flow")
  expect_error(hr_node(a, max_times = 2), "back_to", class = "hr_bad_flow")
  expect_error(hr_node("a"), "hr_step", class = "hr_bad_flow")
  expect_error(hr_node(a, after = NA_character_), "after", class = "hr_bad_flow")
  expect_error(hr_node(a, when = TRUE), "when", class = "hr_bad_flow")
  expect_output(print(hr_node(a, back_to = "b", when = no, max_times = 2)), "back to b at most 2")
})

test_that("every flow that can be built comes to an end, and each last step runs once", {
  set.seed(1)
  built <- 0
  for (i in 1:300) {
    n <- sample(3:7, 1)
    nodes <- lapply(seq_len(n), function(k) {
      after <- if (k > 1L) paste0("s", sort(sample(k - 1L, min(k - 1L, sample(2, 1))))) else character(0)
      back <- if (k > 1L && runif(1) < 0.4) paste0("s", sample(k - 1L, 1))
      step <- hr_step(paste0("s", k), function(input, ctx) 1)
      if (is.null(back)) hr_node(step, after = after) else
        hr_node(step, after = after, back_to = back, max_times = 2, at_limit = "go_on")
    })
    flow <- tryCatch(do.call(hr_flow, c(nodes, name = "f", max_usd = 1)), hr_bad_flow = function(e) NULL)
    if (is.null(flow)) next
    built <- built + 1
    tr <- hr_trace()
    expect_no_error(flow$run(0, list(trace = tr)))
    ran <- sub(" .*", "", grep("ran$", passes_of(tr), value = TRUE))
    steps <- attr(flow, "hr_steps")
    expect_setequal(ran, names(steps))
    follows <- unlist(lapply(nodes, `[[`, "after"))
    back <- names(steps)[!vapply(nodes, function(x) is.null(x$back_to), NA)]
    expect_true(all(table(ran)[setdiff(names(steps), c(follows, back))] == 1L))
  }
  expect_gt(built, 50)
})

test_that("what steps take and return is checked along the wiring, not the order written", {
  kind <- function(name, input = NULL, output = NULL) {
    hr_step(name, function(input, ctx) input, input = input, output = output)
  }
  expect_warning(hr_flow(kind("read", "chunks", "answer"), name = "f"), class = "hr_chain_gap")
  expect_error(hr_flow(kind("read", "document", "answer"), kind("cut", "document"), name = "f"),
               "returns the answer", class = "hr_bad_flow")
  # Beside the answer, not after it.
  expect_silent(hr_flow(kind("read", "document", "answer"),
                        cut = hr_node(kind("cut", "document", "chunks"), after = character(0)), name = "f"))
  expect_error(hr_flow(kind("a", NULL, "answer"), kind("b", NULL, "answer"),
                       c = hr_node(kind("c", "answer"), after = c("a", "b")), name = "f"),
               "named list", class = "hr_bad_flow")
})

test_that("a held step's result reaches no other step", {
  held <- hr_step_command("tests", c(file.path(R.home("bin"), "Rscript"), "-e", "1"), held = TRUE)
  expect_s3_class(hr_flow(plus("a"), held, name = "f"), "hr_arm")
  late <- list("hr_held_not_last")
  expect_error(hr_flow(plus("a"), held, plus("b"), name = "f"), class = "hr_held_not_last")
  expect_error(hr_flow(plus("a"), held, b = hr_node(plus("b"), after = "a"), name = "f"),
               class = "hr_held_not_last")
  expect_error(hr_flow(plus("a"), held, b = hr_node(plus("b"), back_to = "a", when = function(x) FALSE,
                                                   max_times = 1), end = hr_node(plus("end"), after = "a"),
                       name = "f", max_usd = 1), class = "hr_held_not_last")
})

test_that("max_usd holds one run of the flow, on top of the run's own limits", {
  hr_register_model("flow-model", context_window = 50000, max_output = 100, input_usd = 0,
                    output_usd = 10000)
  sent <- 0
  cl <- hr_mock_client(function(m, p) {
    sent <<- sent + 1
    "word"
  })
  ask <- hr_step("ask", function(input, ctx) {
    r <- ctx$call("again?", model = "flow-model", max_output = 10)
    if (!isTRUE(r$ok)) stop("refused: ", r$error)
    input
  })
  flow <- function(max_usd) {
    hr_flow(first = plus("first", 0), ask, more = hr_node(plus("more", 0), back_to = "ask",
      max_times = 50, at_limit = "go_on"), end = plus("end", 0), name = "spend", max_usd = max_usd)
  }
  run <- function(f, tr) {
    f$run(1, list(trace = tr, call = function(m, ...) hr_call(cl, m, ..., trace = tr)))
  }
  tr <- hr_trace()
  expect_error(run(flow(0.35), tr), "refused")
  expect_lte(tr$spent_usd, 0.35)
  expect_gt(sent, 1)
  expect_lt(sent, 50)
  # The trace is as it was, and a second run has the same amount again.
  expect_null(tr$governor)
  before <- sent
  expect_error(run(flow(0.35), tr), "refused")
  expect_gt(sent, before)
  # A stricter limit of the run stays, and comes back.
  gov <- hr_governor(max_calls = 2)
  tr <- hr_trace(governor = gov)
  sent <- 0
  expect_error(run(flow(5), tr), "refused")
  expect_identical(sent, 2)
  expect_identical(tr$governor, gov)
})

test_that("a flow is derived, set and swept as a chain is", {
  by <- hr_schema(hr_param("by", "integer", default = 1L, min = 0, max = 9))
  grow <- hr_step("grow", function(input, ctx) input + ctx$step_params$by, schema = by)
  flow <- hr_flow(plus("start", 0), grow, back = hr_node(plus("back", 0), back_to = "grow",
                    when = function(x) x < 4, max_times = 9), end = plus("end", 0),
                  name = "grow", max_usd = 2)
  expect_identical(flow$run(0, list()), 4)
  expect_identical(hr_settings(flow)$param, "by")
  three <- hr_set(flow, grow.by = 3L)
  expect_identical(three$run(0, list()), 6)
  expect_identical(attr(three, "hr_flow")$max_usd, 2)
  arms <- hr_sweep(flow, data.frame(grow.by = c(1L, 3L)))
  expect_identical(vapply(arms, function(a) a$run(0, list()), 0), c(4, 6), ignore_attr = TRUE)
  expect_false(is.null(attr(arms[[2]], "hr_flow")))
  # A plain step keeps the wiring, NULL drops, and a new step goes last.
  expect_identical(hr_flow(flow, end = plus("end", 100), name = "x")$run(0, list()), 104)
  expect_identical(hr_flow(flow, back = NULL, name = "x")$run(0, list()), 1)
  expect_identical(hr_flow(flow, last = plus("last", 5), name = "x")$run(0, list()), 9)
  expect_identical(hr_flow(flow, start = NULL, name = "x")$run(0, list()), 4)
  expect_error(hr_flow(flow, grow = NULL, name = "x"), "not one of its steps", class = "hr_bad_flow")
  expect_error(hr_flow(flow, nope = NULL, name = "x"), "no step 'nope'", class = "hr_bad_flow")
  expect_error(hr_chain(flow, name = "x"), "hr_flow", class = "hr_bad_chain")
  chain <- hr_chain(plus("a"), plus("b"), plus("c"), name = "c")
  expect_identical(hr_flow(chain, b = NULL, name = "x")$run(0, list()), 2)
  # The configuration follows the wiring and the conditions.
  config <- function(...) attr(hr_flow(flow, ..., name = "x"), "hr_config")
  node <- function(limit, times) hr_node(plus("back", 0), back_to = "grow",
                                         when = function(x) x < limit, max_times = times)
  same <- config(back = node(4, 9))
  expect_identical(config(back = node(4, 9)), same)
  expect_false(config(back = node(4, 8)) == same)
  expect_false(config(back = node(5, 9)) == same)
  expect_false(config(back = node(4, 9), max_usd = 3) == same)
})

test_that("a benchmark runs a flow beside a chain and counts a run at its limit as failed", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE)
  ref <- hr_reference(items = list(a = 1, b = 3), labels = c(a = 3, b = 3), cluster = c("a", "b"),
                      split = "test")
  scorer <- hr_scorer(function(item, output, label) list(correct = identical(output, label)), "same")
  flow <- hr_flow(plus("start", 0), hr_node(plus("more"), back_to = "start", when = function(x) x < 3,
                                            max_times = 1), plus("end", 0), name = "short", max_usd = 1)
  chain <- hr_chain(plus("add", 2), name = "chain")
  b <- hr_benchmark(list(flow, chain), ref, runs = 5, client = hr_mock_client(function(m, p) ""),
                    scorer = scorer)
  got <- function(arm, item) b$correct[b$arm == arm & b$item == item]
  expect_true(all(got("short", "b")))
  expect_false(any(got("short", "a")))
  expect_identical(unique(b$failure_kind[b$arm == "short" & b$item == "a"]), "error")
  expect_true(all(got("chain", "a")))
})

test_that("a flow whose limit is below the session's reserve runs, and the run keeps its reserve", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 5, reserve_usd = 0.5)
  cl <- hr_mock_client(function(m, p) "ok")
  ask <- hr_step("ask", function(input, ctx) hr_call(ctx$client, "q", trace = ctx$trace)$ok)
  flow <- hr_flow(ask, name = "small", max_usd = 0.3)
  expect_true(flow$run("x", list(client = cl, trace = hr_trace())))
  own <- hr_trace(governor = hr_governor(max_cost_usd = 5, reserve_usd = 0))
  expect_true(flow$run("x", list(client = cl, trace = own)))
  held <- hr_step("held", function(input, ctx) ctx$trace$governor)
  gov <- hr_flow(held, name = "held", max_usd = 5)$run("x", list(trace = hr_trace()))
  expect_equal(gov$max_cost_usd - gov$reserve_usd, 4.5)
})

test_that("a step's own trace is held to what the session has left when no governor is attached", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_calls = 2, max_cost_usd = 5)
  cl <- hr_mock_client(function(m, p) "ok")
  gave <- numeric(0)
  step <- function(name) hr_step(name, function(input, ctx) {
    left <- ctx$left()
    gave <<- c(gave, left$governor$max_calls)
    own <- hr_trace(governor = left$governor)
    for (i in 1:2) hr_call(ctx$client, "q", trace = own)
    ctx$add_trace(own)
    left$calls
  })
  tr <- hr_trace()
  expect_equal(hr_flow(step("a"), step("b"), step("c"), name = "f")$run("x", list(client = cl, trace = tr)), 0)
  expect_equal(gave, c(2, 0, 0))
  expect_identical(tr$calls, 2L)
  expect_null(tr$governor)
})

test_that("an error of a step's own code names the flow and the step, and stays what it was", {
  flow <- function(f) hr_flow(hr_step("first", function(input, ctx) input), hr_step("second", f), name = "mine")
  failed <- function(f) tryCatch(flow(f)$run("x", list()), error = identity)
  e <- failed(function(input, ctx) stop("no luck"))
  expect_identical(conditionMessage(e), "Flow 'mine', step 'second': no luck")
  expect_null(conditionCall(e))
  expect_s3_class(e, "simpleError")
  # The call within the step is kept.
  e <- failed(function(input, ctx) log("a"))
  expect_match(conditionMessage(e), "^Flow 'mine', step 'second': ")
  expect_identical(conditionCall(e), quote(log("a")))
  e <- failed(function(input, ctx) stop(errorCondition("no luck", class = "own", data = 3)))
  expect_s3_class(e, "own")
  expect_identical(e$data, 3)
  # An empty message, and an error of a step's condition.
  e <- failed(function(input, ctx) stop(""))
  expect_identical(conditionMessage(e), "Flow 'mine', step 'second' failed with an empty message.")
  expect_null(conditionCall(e))
  one <- hr_step("one", function(input, ctx) input)
  fl <- hr_flow(one, two = hr_node(one, when = function(x) stop("cond bad")), name = "mine")
  e <- tryCatch(fl$run("x", list()), error = identity)
  expect_identical(conditionMessage(e), "Flow 'mine', `when` of step 'two': cond bad")
  expect_null(conditionCall(e))
  # The package's own errors say what they are about.
  e <- failed(function(input, ctx) hr_governor(max_calls = -1))
  expect_s3_class(e, "gr_error")
  expect_no_match(conditionMessage(e), "step 'second'", fixed = TRUE)
  # One the step deals with is not raised.
  expect_identical(flow(function(input, ctx) tryCatch(stop("x"), error = conditionMessage))$run("i", list()), "x")
})

test_that("print() shows how a flow is wired and the steps of a chain", {
  one <- function(n) hr_step(n, function(input, ctx) input)
  fl <- hr_flow(one("draft"), one("check"),
                fix = hr_node(one("fix"), back_to = "draft", when = function(x) FALSE, max_times = 2),
                both = hr_node(one("both"), after = c("draft", "check"), wait_for = "person"),
                name = "wired", max_usd = 3, save_dir = "kept", workers = 2)
  out <- utils::capture.output(print(fl))
  want <- c("    draft: takes the item", "    check: after draft",
            "    fix: after check, when its condition holds, back to draft at most 2 time(s), then stop",
            "    both: after draft, check, once a person says so", "  at most 3 US dollars a run",
            "  up to 2 steps at the same time", "  saved in kept")
  expect_identical(out[match(want, out)], want)
  expect_output(print(hr_chain(one("a"), one("b"), name = "c")), "steps: a, then b", fixed = TRUE)
})
