# test-flow-workers.R: steps of a flow that run at the same time.

# Workers need two optional packages. Some checks leave them out on purpose, and
# there the steps run one at a time, with a warning and the same results.
apart <- requireNamespace("future", quietly = TRUE) && requireNamespace("future.apply", quietly = TRUE)
with_workers <- function(expr) {
  told <- 0L
  got <- withCallingHandlers(expr, gr_parallel_unavailable = function(w) {
    told <<- told + 1L
    invokeRestart("muffleWarning")
  })
  if (apart) expect_identical(told, 0L) else expect_gt(told, 0L)
  got
}
fan <- function(steps, workers, ..., max_usd = 1, end = function(input, ctx) input) {
  nodes <- lapply(steps, function(s) hr_node(s, after = character(0)))
  do.call(hr_flow, c(nodes, list(end = hr_node(hr_step("end", end), after = names(steps)),
                                 name = "fan", workers = workers, max_usd = max_usd, ...)))
}
pids <- function(n) {
  stats::setNames(lapply(seq_len(n), function(i) {
    hr_step(paste0("s", i), function(input, ctx) {
      Sys.sleep(0.5)
      list(pid = Sys.getpid(), at = Sys.time(), step = ctx$step, input = input)
    })
  }), paste0("s", seq_len(n)))
}

test_that("steps that do not depend on each other run at the same time", {
  got <- with_workers(fan(pids(3), 3)$run("x", list()))
  expect_identical(names(got), c("s1", "s2", "s3"))
  ids <- vapply(got, `[[`, 0L, "pid")
  if (apart) {
    expect_identical(anyDuplicated(ids), 0L)
    expect_false(Sys.getpid() %in% ids)
  } else {
    expect_identical(unique(unname(ids)), Sys.getpid())
  }
  expect_identical(vapply(got, `[[`, "", "step", USE.NAMES = FALSE), c("s1", "s2", "s3"))
  one <- fan(pids(2), 1)$run("x", list())
  expect_identical(unique(vapply(one, `[[`, 0L, "pid", USE.NAMES = FALSE)), Sys.getpid())
})

test_that("any number of workers gives the same result, loops and branches too", {
  add <- function(n, by) hr_step(n, function(input, ctx) {
    if (is.list(input)) input <- sum(unlist(input))
    input + by + length(ctx$results)
  })
  build <- function(workers) {
    hr_flow(a = add("a", 1), b = hr_node(add("b", 2), after = "a"), c = hr_node(add("c", 3), after = "a"),
            join = hr_node(add("join", 0), after = c("b", "c")),
            again = hr_node(add("again", 1), back_to = "a", max_times = 3, when = function(x) x < 200),
            x = hr_node(add("x", 1), after = "join"),
            y = hr_node(add("y", 2), after = "join", when = function(x) x > 0),
            z = hr_node(add("z", 2), after = "join", when = function(x) x < 0),
            name = "same", max_usd = 1, workers = workers)
  }
  expect_identical(with_workers(build(3)$run(1, list())), build(1)$run(1, list()))
  expect_identical(attr(build(3), "hr_config"), attr(build(1), "hr_config"))
})

test_that("what steps ask and spend at the same time is counted, within the limit", {
  local_registries()
  hr_register_model("together", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 10000)
  cl <- hr_mock_client(function(m, p) "word")
  ask <- function(times) hr_step("ask", build = function(p) function(input, ctx) {
    for (i in seq_len(p$times)) {
      r <- hr_call(ctx$client, paste(ctx$step, i), model = "together", trace = ctx$trace)
      if (!r$ok) stop("refused")
    }
    ctx$left()$usd
  }, params = list(times = times), schema = hr_schema(hr_param("times", "integer", default = 1L)))
  tr <- hr_trace()
  steps <- list(a = ask(2L), b = ask(2L))
  left <- with_workers(fan(steps, 2, max_usd = 4)$run("x", list(client = cl, trace = tr)))
  expect_identical(tr$calls, 4L)
  expect_gt(tr$spent_usd, 0)
  # Side by side each had half, less what it spent. In turn, each had the rest.
  each <- tr$spent_usd / 2
  expect_equal(unlist(left, use.names = FALSE), if (apart) rep(2 - each, 2) else 4 - c(1, 2) * each)
  expect_length(cl$calls(), 4L)
  tr <- hr_trace()
  many <- list(a = ask(500L), b = ask(500L))
  expect_error(suppressWarnings(fan(many, 2, max_usd = 4)$run("x", list(client = cl, trace = tr))), "refused")
  expect_gt(tr$calls, 2L)
  expect_lte(tr$spent_usd, 4)
})

test_that("a step that fails does not lose the steps beside it", {
  dir <- withr::local_tempdir()
  mark <- withr::local_tempdir()
  step <- function(n) hr_step(n, function(input, ctx) {
    file.create(tempfile(paste0(ctx$step, "-"), tmpdir = mark))
    if (ctx$step == "bad" && !file.exists(file.path(mark, "ready"))) stop("stopped on purpose")
    ctx$step
  })
  flow <- function() fan(list(bad = step("bad"), good = step("good")), 2, save_dir = dir)
  expect_error(with_workers(flow()$run("x", list())), "on purpose")
  file.create(file.path(mark, "ready"))
  tr <- hr_trace()
  expect_identical(flow()$run("x", list(trace = tr)), list(bad = "bad", good = "good"))
  expect_length(list.files(mark, "^good"), 1L)
  expect_length(list.files(mark, "^bad"), 2L)
})

test_that("a benchmark's context works in a worker", {
  ref <- hr_reference(items = list(a = "one"), labels = c(a = "ok"), cluster = "a", split = "test")
  scorer <- hr_scorer(function(item, output, label) list(correct = identical(output$one, label)), "same")
  ask <- hr_step("ask", function(input, ctx) {
    ctx$note(paste0("seen_", ctx$step), 1)
    ctx$call(paste("say", ctx$step))$text
  })
  b <- with_workers(hr_benchmark(fan(list(one = ask, two = ask), 2), ref, runs = 5,
                                 client = hr_mock_client(function(m, p) "ok"), scorer = scorer))
  expect_true(all(b$correct))
  expect_identical(attr(b, "trace")$calls, 10L)
  expect_setequal(unique(hr_signals(b)$signal), c("seen_one", "seen_two"))
})

test_that("a step's helpers in the workspace go with it", {
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(c("library(harnessr)", "helper <- function(x) paste(x, word)", "word <- 'helped'",
               "s <- hr_step('s', function(input, ctx) helper(ctx$step))",
               "f <- hr_flow(a = hr_node(s, after = character(0)), b = hr_node(s, after = character(0)),",
               "             name = 'g', workers = 2, max_usd = 1)",
               "cat('GOT', unlist(f$run('x', list())), '\\n')"), script)
  withr::local_envvar(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
  out <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE)
  expect_match(out, "GOT a helped b helped", all = FALSE, fixed = TRUE)
})

test_that("`workers` is checked and kept", {
  s <- hr_step("s", function(input, ctx) input)
  for (bad in list(0, 1.5, "2", NA, 33, 1:2)) {
    expect_error(hr_flow(s, name = "f", workers = bad), "workers", class = "hr_bad_flow")
  }
  expect_error(hr_flow(s, name = "f", workers = 2), "max_usd", class = "hr_bad_flow")
  expect_identical(attr(hr_flow(hr_flow(s, name = "f", workers = 3, max_usd = 1), name = "g"), "hr_flow")$workers, 3)
})

test_that("max_usd holds every attempt when a worker's share refuses a step", {
  local_registries()
  hr_register_model("shared-model", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 10000)
  dir <- withr::local_tempdir()
  cl <- hr_mock_client(function(m, p) "word")
  # A request sets 1 aside, above a share of 0.75, and costs 0.04.
  ask <- hr_step("ask", function(input, ctx) {
    hr_call(ctx$client, "q", model = "shared-model", trace = ctx$trace)
    stop("after paying")
  })
  flow <- function() fan(list(one = ask, two = ask), 2, max_usd = 1.5, save_dir = dir)
  paid <- 0
  for (i in 1:2) {
    tr <- hr_trace()
    expect_error(with_workers(flow()$run("x", list(client = cl, trace = tr))), "after paying")
    paid <- paid + tr$spent_usd
  }
  expect_gt(paid, 0)
  ledgers <- list.files(dir, "^spending", recursive = TRUE, full.names = TRUE)
  expect_equal(sum(vapply(ledgers, harnessr:::flow_spent, 0)), paid)
})

test_that("an interrupt in a step that runs beside others is an interrupt of the flow, and its spend counts", {
  cut <- hr_step("cut", function(input, ctx) {
    hr_call(ctx$client, "One?", trace = ctx$trace)
    stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  })
  flow <- fan(list(cut = cut, other = hr_step("other", function(input, ctx) "ok")), 2)
  tr <- hr_trace()
  got <- with_workers(tryCatch(flow$run("x", list(client = hr_mock_client(function(m, p) "Yes."), trace = tr)),
                               interrupt = function(e) "interrupted"))
  expect_identical(got, "interrupted")
  expect_identical(tr$calls, 1L)
})
