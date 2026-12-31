# test-flow-save.R: a flow that saves each finished step and goes on after a
# stop.

saving <- function(dir, log, fail = character(0), add = 1, ...) {
  one <- function(n, extra = 1) hr_step(n, build = function(p) function(input, ctx) {
    log$ran <- c(log$ran, ctx$step)
    if (ctx$step %in% log$fail) stop("stopped on purpose")
    input + p$add
  }, params = list(add = extra), schema = hr_schema(hr_param("add", "number", default = 1)))
  log$fail <- fail
  hr_flow(one("a"), one("b", add), one("c"), name = "saves", save_dir = dir, ...)
}
new_log <- function() new.env(parent = emptyenv())

test_that("a flow goes on from the last step it finished", {
  dir <- withr::local_tempdir()
  log <- new_log()
  expect_error(saving(dir, log, fail = "c")$run(1, list()), "on purpose")
  expect_identical(log$ran, c("a", "b", "c"))
  log$ran <- NULL
  tr <- hr_trace()
  expect_identical(saving(dir, log)$run(1, list(trace = tr)), 4)
  expect_identical(log$ran, "c")
  said <- vapply(tr$steps, function(s) s$detail$outcome, "")
  expect_identical(said, c("saved", "saved", "ran"))
  # Finished: nothing runs. Another item or draw is another run.
  log$ran <- NULL
  expect_identical(saving(dir, log)$run(1, list()), 4)
  expect_null(log$ran)
  expect_identical(saving(dir, log)$run(2, list()), 5)
  expect_identical(length(log$ran), 3L)
  log$ran <- NULL
  saving(dir, log)$run(1, list(draw_index = 2))
  expect_identical(length(log$ran), 3L)
  expect_length(list.files(dir), 3L)
})

test_that("a step whose settings changed runs again, with those after it", {
  dir <- withr::local_tempdir()
  log <- new_log()
  saving(dir, log)$run(1, list())
  log$ran <- NULL
  expect_identical(saving(dir, log, add = 5)$run(1, list()), 8)
  expect_identical(log$ran, c("b", "c"))
  # A change that ends in the same result does not run what follows again.
  same <- function(k) hr_flow(a = hr_step("a", function(input, ctx) k * 0),
                              b = hr_step("b", function(input, ctx) {
                                log$ran <- c(log$ran, "b")
                                input
                              }), name = "same", save_dir = dir)
  log$ran <- NULL
  same(1)$run(1, list())
  same(2)$run(1, list())
  expect_identical(log$ran, "b")
  # So does another model.
  log$ran <- NULL
  client <- function(m) structure(list(api = "x", base_url = "y", model = m), class = "gr_client")
  saving(dir, log)$run(1, list(client = client("m1")))
  saving(dir, log)$run(1, list(client = client("m1")))
  saving(dir, log)$run(1, list(client = client("m2")))
  expect_identical(length(log$ran), 6L)
})

test_that("loops, branches and joins give the same after any stop", {
  build <- function(dir, stop_at = Inf) {
    seen <- 0
    step <- function(n, f) {
      force(f)
      hr_step(n, function(input, ctx) {
        f
        seen <<- seen + 1
        if (seen > stop_at) stop("cut")
        f(input, ctx)
      })
    }
    hr_flow(a = step("a", function(i, c) i),
            left = hr_node(step("left", function(i, c) i + 1), after = "a"),
            right = hr_node(step("right", function(i, c) NULL), after = "a"),
            join = hr_node(step("join", function(i, c) i$left + length(i)), after = c("left", "right")),
            work = step("work", function(i, c) i + c$results$a),
            more = hr_node(step("more", function(i, c) i * 2), back_to = "work", max_times = 6,
                           when = function(x) x < 60),
            end = hr_node(step("end", function(i, c) list(i, names(c$results), c$results)), after = "work"),
            name = "all", max_usd = 1, save_dir = dir)
  }
  whole <- build(NULL)$run(3, list())
  total <- 12
  for (k in 0:total) {
    dir <- withr::local_tempdir()
    if (k < total) expect_error(build(dir, k)$run(3, list()), "cut")
    expect_identical(build(dir)$run(3, list()), whole)
  }
  # One step at a time, each attempt gets one further.
  dir <- withr::local_tempdir()
  tries <- 0
  repeat {
    got <- tryCatch(build(dir, 1)$run(3, list()), error = function(e) NULL)
    tries <- tries + 1
    if (!is.null(got) || tries > 50) break
  }
  expect_identical(got, whole)
  expect_identical(tries, total)
})

test_that("save = FALSE runs each time, and a file that cannot be read is run again", {
  dir <- withr::local_tempdir()
  n <- 0
  now <- hr_step("now", function(input, ctx) n <<- n + 1)
  f <- hr_flow(now = hr_node(now, save = FALSE), name = "live", save_dir = dir)
  f$run(1, list())
  f$run(1, list())
  expect_identical(n, 2)
  log <- new_log()
  saving(dir, log)$run(1, list())
  file <- list.files(dir, "^c-.*rds$", recursive = TRUE, full.names = TRUE)
  expect_length(file, 1L)
  writeLines("not a data file", file)
  log$ran <- NULL
  expect_identical(saving(dir, log)$run(1, list()), 4)
  expect_identical(log$ran, "c")
  expect_error(hr_node(now, save = NA), "`save`", class = "hr_bad_flow")
  expect_error(hr_flow(now, name = "f", save_dir = 1), "save_dir", class = "hr_bad_flow")
})

test_that("a result with a credential in it is not saved", {
  dir <- withr::local_tempdir()
  withr::local_envvar(OPENAI_API_KEY = "sk-notreal-12345678")
  leak <- hr_step("leak", function(input, ctx) list(x = paste("key", Sys.getenv("OPENAI_API_KEY"))))
  f <- hr_flow(leak, name = "leak", save_dir = dir)
  expect_warning(f$run(1, list()), "credential", class = "hr_flow_unsaved")
  expect_length(list.files(dir, "rds$", recursive = TRUE), 0L)
})

test_that("two runs of one item cannot work in the folder at once, and the lock is let go", {
  dir <- withr::local_tempdir()
  inner <- NULL
  f <- NULL
  f <- hr_flow(hr_step("a", function(input, ctx) {
    inner <<- tryCatch(f$run(1, list()), error = identity)
    1
  }), name = "busy", save_dir = dir)
  expect_identical(f$run(1, list()), 1)
  expect_s3_class(inner, "hr_flow_busy")
  expect_length(list.files(dir, "writer", recursive = TRUE, all.files = TRUE), 0L)
})

test_that("max_usd holds every attempt together", {
  local_registries()
  hr_register_model("saved-model", context_window = 50000, max_output = 100, input_usd = 0,
                    output_usd = 10000)
  dir <- withr::local_tempdir()
  cl <- hr_mock_client(function(m, p) "word")
  flow <- function(max_usd = 3) {
    hr_flow(ask = hr_step("ask", function(input, ctx) {
      hr_call(ctx$client, "q", model = "saved-model", trace = ctx$trace)
      stop("after paying")
    }), name = "paid", max_usd = max_usd, save_dir = dir)
  }
  spent <- 0
  for (i in 1:400) {
    tr <- hr_trace()
    err <- tryCatch(flow()$run("x", list(client = cl, trace = tr)), error = identity)
    spent <- spent + tr$spent_usd
    if (tr$calls == 0L) break
  }
  expect_gt(i, 2)
  expect_lt(i, 400)
  expect_gt(spent, 1)
  expect_lte(spent, 3)
  tr <- hr_trace()
  try(flow(9)$run("x", list(client = cl, trace = tr)), silent = TRUE)
  expect_identical(tr$calls, 1L)
  expect_null(tr[["on_spend"]])
})

test_that("the ledger counts a step that was cut off", {
  read <- function(...) {
    f <- withr::local_tempfile()
    cat(..., sep = "\n", file = f)
    harnessr:::flow_spent(f)
  }
  expect_identical(read("start 0", "spent 0.5", "spent 0.75", "end 0.75"), 0.75)
  expect_identical(read("start 0", "spent 0.5"), 0.5)
  # An agent's own limit, when what it spent is not known.
  expect_identical(read("start 2", "spent 0.5"), 2)
  expect_identical(read("start 2", "end 0.1"), 0.1)
  expect_identical(read("start 0", "spent 0.5", "sp"), 0.5)
  expect_identical(read(""), 0)
})

test_that("a run whose process was killed goes on in another", {
  dir <- withr::local_tempdir()
  script <- withr::local_tempfile(fileext = ".R")
  code <- sprintf('
library(harnessr)
hr_register_model("m", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 10000)
cl <- hr_mock_client(function(m, p) "word")
ask <- function(n) hr_step(n, build = function(p) function(input, ctx) {
  r <- hr_call(ctx$client, n, model = "m", trace = ctx$trace)
  if (n == "b" && nzchar(Sys.getenv("KILL_FLOW"))) quit(save = "no", status = 9, runLast = FALSE)
  paste(input, n)
}, params = list(n = n), schema = hr_schema(hr_param("n", "string")))
f <- hr_flow(ask("a"), ask("b"), ask("c"), name = "killed", max_usd = 30, save_dir = %s)
tr <- hr_trace()
cat("GOT", f$run("x", list(client = cl, trace = tr)), tr$calls, "\n")', deparse(normalizePath(dir, "/")))
  writeLines(code, script)
  run <- function(kill) {
    withr::local_envvar(KILL_FLOW = kill, R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
    suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE))
  }
  first <- run("yes")
  expect_identical(attr(first, "status"), 9L)
  expect_length(list.files(dir, "rds$", recursive = TRUE), 1L)
  spent <- function() {
    files <- list.files(dir, "spending", recursive = TRUE, full.names = TRUE)
    vapply(files, harnessr:::flow_spent, 0, USE.NAMES = FALSE)
  }
  paid <- spent()
  expect_length(paid, 2L)
  # Both requests are known, the one of the step that was cut off too.
  expect_true(all(paid > 0))
  # Windows cannot tell that the process is gone, so the person clears its lock.
  if (.Platform$OS.type == "windows") {
    lock <- list.files(dir, "^[.]flow-writer$", recursive = TRUE, include.dirs = TRUE,
                       all.files = TRUE, full.names = TRUE)
    unlink(lock, recursive = TRUE, expand = FALSE)
  }
  second <- run("")
  expect_match(second, "^GOT x a b c 2 $", all = FALSE)
  expect_identical(length(spent()), 4L)
  expect_identical(spent()[1:2], paid)
})

test_that("a derived flow keeps its folder", {
  dir <- withr::local_tempdir()
  log <- new_log()
  f <- saving(dir, log)
  expect_identical(attr(hr_set(f, b.add = 3), "hr_flow")$save_dir, dir)
  expect_identical(attr(f, "hr_config"), attr(saving(NULL, log), "hr_config"))
})

test_that("the limit holds in a session that writes decimals with a comma", {
  dir <- withr::local_tempdir()
  f <- file.path(dir, "spending-000001.txt")
  withr::with_options(list(OutDec = ","), harnessr:::flow_note(f, "end", 0.75))
  expect_identical(harnessr:::flow_spent(f), 0.75)
})

test_that("a step that did not begin counts as nothing spent", {
  dir <- withr::local_tempdir()
  costly <- ag_step("costly", "Work.", max_usd = 2, client = hr_mock_client(function(m, p) "done"))
  flow <- hr_flow(a = hr_step("a", function(input, ctx) input), costly = hr_node(costly, after = "a"),
                  other = hr_node(hr_step("other", function(input, ctx) input), after = "a",
                                  when = function(x) stop("cannot say")),
                  name = "f", max_usd = 3, save_dir = dir, workers = 2)
  expect_error(flow$run("x", list()), "cannot say")
  ledgers <- list.files(dir, "^spending", recursive = TRUE, full.names = TRUE)
  expect_identical(sum(vapply(ledgers, harnessr:::flow_spent, 0)), 0)
})

test_that("arms of a sweep share saved steps, and each has its own limit and questions", {
  local_registries()
  hr_register_model("swept-model", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 10000)
  dir <- withr::local_tempdir()
  ask <- hr_step("ask", build = function(p) function(input, ctx) {
    for (i in seq_len(p$k)) hr_call(ctx$client, paste("q", i), model = "swept-model", trace = ctx$trace)
    "right"
  }, params = list(k = 1L), schema = hr_schema(hr_param("k", "integer", default = 1L)))
  flow <- hr_flow(ask, name = "swept", max_usd = 1.1, save_dir = dir)
  ref <- hr_reference(items = list(q = "q?"), labels = c(q = "right"), cluster = "q", split = "dev")
  bench <- function(flow, grid) {
    suppressWarnings(hr_benchmark(hr_sweep(flow, grid), ref, split = "dev", runs = 1, scorer = hr_scorer_exact(),
                                  client = hr_mock_client(function(m, p) "word")))
  }
  # Each request sets 1 aside and costs 0.04, so three fit only when nothing else counts.
  b <- bench(flow, data.frame(ask.k = 1:3))
  expect_identical(b$correct, rep(TRUE, 3))
  wait <- hr_step("s", build = function(p) function(input, ctx) paste(input, p$k), params = list(k = 1L),
                  schema = hr_schema(hr_param("k", "integer", default = 1L)))
  flow <- hr_flow(wait, send = hr_node(hr_step("send", function(input, ctx) input), wait_for = "person"),
                  name = "asks", save_dir = dir)
  bench(flow, data.frame(s.k = 1:2))
  asked <- hr_flow_waiting(dir)
  expect_setequal(unlist(asked$input), c("q? 1", "q? 2"))
  hr_flow_answer(dir, "send", run = asked$run[1])
  expect_identical(nrow(hr_flow_waiting(dir)), 1L)
})

test_that("what steps pass to each other in an environment does not make a finished step run again", {
  dir <- withr::local_tempdir()
  sh <- new.env()
  ran <- new.env()
  ran$steps <- character()
  build <- function() {
    hr_flow(a = hr_step("a", function(input, ctx) {
      ran$steps <- c(ran$steps, "a")
      sh$found <- paste(input, "found")
      input
    }), b = hr_step("b", function(input, ctx) {
      ran$steps <- c(ran$steps, "b")
      sh$found
    }), name = "shares", save_dir = dir)
  }
  run <- function() {
    ref <- hr_reference(list(i = "x"), labels = c(i = "x found"), cluster = "i", split = "dev")
    suppressWarnings(hr_benchmark(list(build()), ref, split = "dev", runs = 1,
                                  scorer = hr_scorer_exact(), client = NULL))
  }
  expect_identical(run()$outcome, "x found")
  expect_identical(ran$steps, c("a", "b"))
  run()
  expect_identical(ran$steps, c("a", "b"))
})

test_that("the ledger counts every time its step was run", {
  dir <- withr::local_tempdir()
  f <- file.path(dir, "spending-000001.txt")
  read <- function(...) {
    writeLines(c(...), f)
    harnessr:::flow_spent(f)
  }
  expect_identical(read("start 0", "end 0", "spent 0.25", "end 0.5"), 0.5)
  expect_identical(read("start 0", "spent 0.25", "end 0.25", "start 0", "spent 0.5", "end 0.5"), 0.75)
  # The second run was cut off: what it said so far, or its own limit.
  expect_identical(read("start 0", "end 0.25", "spent 0.5"), 0.75)
  expect_identical(read("start 2", "end 0.25", "start 1", "spent 0.5"), 1.25)
  # A step that is run again says so, with the most it can spend.
  unlink(f, expand = FALSE)
  harnessr:::flow_note(f, "start", 2)
  tr <- hr_trace()
  job <- list(name = "s", x = 1, ledger = f, most = 2, fn = function(input, ctx) {
    seen <<- c(seen, harnessr:::flow_spent(f))
    ctx$trace$spent_usd <- ctx$trace$spent_usd + 0.5
  })
  seen <- numeric(0)
  harnessr:::flow_do(job, list(trace = tr))
  harnessr:::flow_do(job, list(trace = tr))
  expect_identical(seen, c(2, 2.5))
  expect_identical(harnessr:::flow_spent(f), 1)
})

test_that("an item is the same however R holds it, and in another locale", {
  dir <- withr::local_tempdir()
  n <- 0
  count <- hr_step("count", function(input, ctx) {
    n <<- n + 1
    n
  })
  flow <- hr_flow(count, name = "held", save_dir = dir)
  same <- list(list(1:3, c(1L, 2L, 3L)), list(as.character(1:3 + 0), c("1", "2", "3")))
  for (pair in same) {
    expect_identical(pair[[1]], pair[[2]])
    expect_identical(flow$run(pair[[1]], list()), flow$run(pair[[2]], list()))
  }
  expect_identical(n, 2)
  # What a step returned, too: the step after it is not run again.
  second <- 0
  chain <- function(value) {
    hr_flow(a = hr_node(hr_step("a", function(input, ctx) if (value) 1:3 else c(1L, 2L, 3L)), save = FALSE),
            b = hr_step("b", function(input, ctx) second <<- second + 1), name = "chain", save_dir = dir)
  }
  chain(TRUE)$run("x", list())
  chain(FALSE)$run("x", list())
  expect_identical(second, 1)
  # Another process, in the C locale: the same print.
  script <- withr::local_tempfile(fileext = ".R")
  writeLines("cat('GOT', harnessr:::flow_print(list(a = 'hello', b = 1:3)), '\\n')", script)
  withr::local_envvar(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep), LC_ALL = "C")
  out <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE)
  expect_match(out, paste("GOT", harnessr:::flow_print(list(a = "hello", b = 1:3))), all = FALSE, fixed = TRUE)
})

test_that("a step runs again when it gets the item in place of what came before", {
  dir <- withr::local_tempdir()
  up <- hr_step("up", function(input, ctx) toupper(input))
  say <- hr_step("say", function(input, ctx) paste("got", paste(names(input), unlist(input), collapse = " ")))
  flow <- function(...) hr_flow(up = up, say = hr_node(say, ...), name = "given", save_dir = dir)
  expect_identical(flow(after = "up")$run("abc", list()), "got  ABC")
  expect_identical(flow(after = "up", input = "item")$run("abc", list()), "got  abc")
  expect_identical(flow(after = "up")$run("abc", list()), "got  ABC")
  # So is a question to a person: an answer about one is not one about the other.
  asks <- function(...) hr_flow(up = up, say = hr_node(say, after = "up", wait_for = "person", ...),
                                name = "asks", save_dir = dir)
  expect_error(asks()$run("abc", list()), class = "hr_flow_waits")
  hr_flow_answer(dir, "say")
  expect_identical(asks()$run("abc", list()), "got  ABC")
  expect_error(asks(input = "item")$run("abc", list()), class = "hr_flow_waits")
  expect_identical(hr_flow_waiting(dir)$input, list("abc"))
})

test_that("identical items are one item, however each was made", {
  same <- function(a, b) {
    expect_identical(a, b)
    expect_identical(harnessr:::flow_print(a), harnessr:::flow_print(b))
  }
  # Rows taken from a table, and the same table read from a file.
  d <- data.frame(id = 1:4, name = c("a", "b", "c", "d"), keep = c(TRUE, TRUE, TRUE, FALSE))
  part <- d[d$keep, ]
  csv <- withr::local_tempfile(fileext = ".csv")
  utils::write.csv(part, csv, row.names = FALSE)
  same(part, utils::read.csv(csv))
  dir <- withr::local_tempdir()
  n <- 0
  flow <- hr_flow(hr_step("count", function(input, ctx) n <<- n + 1), name = "made", save_dir = dir)
  flow$run(part, list())
  flow$run(utils::read.csv(csv), list())
  expect_identical(n, 1)
  # A vector that grew, a table put in order, and attributes set in another order.
  x <- numeric(0)
  for (i in 1:40) x[i] <- i + 0.5
  same(x, 1:40 + 0.5)
  o <- d[order(-d$id), ]
  rownames(o) <- NULL
  same(o, data.frame(id = 4:1, name = c("d", "c", "b", "a"), keep = c(FALSE, TRUE, TRUE, TRUE)))
  same(structure(1:2, a = 1, b = "x"), structure(1:2, b = "x", a = 1))
  # Text in two encodings, numbers with two bit patterns, and a compiled function.
  utf8 <- c(b = "caf\u00e9", a = NA)
  same(iconv(utf8, "UTF-8", "latin1"), utf8)
  same(c(0 / 0, NA, -0), c(NaN, NA, 0))
  f <- function(x, ...) x[, 1] + sum(...)
  same(f, compiler::cmpfun(f))
  same(eval(parse(text = "function(a, b = 2) { a + b }", keep.source = TRUE)),
       eval(parse(text = "function(a, b = 2) { a + b }", keep.source = FALSE)))
})

test_that("items that differ are different items", {
  loop <- function(v) {
    e <- new.env(parent = emptyenv())
    e$self <- e
    e$v <- v
    e
  }
  # In an environment of their own, since this one changes as the test runs.
  free <- function(f, ...) `environment<-`(f, list2env(list(...), parent = globalenv()))
  make <- function(k) free(function(x) x + k, k = k)
  items <- list(
    NULL, list(), list(NULL), character(0), "", NA_character_, "NA", c("a", "b"), "ab", c("a", "", "b"), 1L, 1, TRUE,
    "1", NA, NA_integer_, NA_real_, NaN, 1 + 1e-15, 1i, as.raw(1), c(a = 1), c(b = 1), list(1, 2), list(list(1), 2),
    list(1, list(2)), list(a = 1), pairlist(a = 1), matrix(1:4, 2), 1:4, matrix(1:4, 1),
    factor("a"), factor("a", c("a", "b")),
    as.Date("2026-01-01"), as_int64(-1), as_int64(-2), as_int64(0), as_int64(NA), data.frame(a = 1),
    data.frame(a = 1, row.names = "r"), quote(a), quote(a + b), quote(a - b), quote(f(x = a)), quote(f(y = a)),
    quote(x[1, ]), quote(x[, 1]), expression(a), eval(quote(~a), globalenv()), sum, max, make(1), make(2),
    free(function(x) x), free(function(x = 1) x), free(function(y) y), globalenv(), baseenv(), emptyenv(),
    asNamespace("stats"), loop(1), loop(2), list("a", 1L), list(1L, "a")
  )
  prints <- vapply(items, harnessr:::flow_print, "")
  expect_identical(anyDuplicated(prints), 0L)
  expect_identical(vapply(items, harnessr:::flow_print, ""), prints)
  expect_identical(harnessr:::flow_print(loop(1)), harnessr:::flow_print(loop(1)))
  # Reading the value leaves it as it was.
  e <- loop(1)
  attr(e, "note") <- "kept"
  harnessr:::flow_print(e)
  expect_identical(attr(e, "note"), "kept")
  # An argument that was not given, or that fails, is no error, and deep values are read.
  late <- (function(a, b, ...) function() NULL)(stop("late"), , 1)
  expect_identical(harnessr:::flow_print(late), harnessr:::flow_print(late))
  deep <- list()
  for (i in 1:20000) deep <- list(deep)
  expect_match(harnessr:::flow_print(deep), "^[0-9a-f]{32}$")
})

test_that("a step runs again when it gets a list of one output in place of the output", {
  dir <- withr::local_tempdir()
  say <- hr_step("say", function(input, ctx) paste(if (is.list(input)) "list" else "plain", unlist(input)))
  parts <- function(...) {
    hr_flow(a = hr_node(hr_step("a", function(input, ctx) toupper(input)), after = character(0)),
            b = hr_node(hr_step("b", function(input, ctx) "B"), after = character(0), when = function(x) FALSE),
            say = hr_node(say, ...), name = "shape", save_dir = dir)
  }
  both <- parts(after = c("a", "b"))
  one <- hr_flow(both, b = NULL, say = hr_node(say, after = "a"), name = "shape")
  expect_identical(both$run("abc", list()), "list ABC")
  expect_identical(one$run("abc", list()), "plain ABC")
  expect_identical(both$run("abc", list()), "list ABC")
  # A merge of one part gets a list too.
  up <- hr_step("up", function(input, ctx) toupper(input))
  split <- hr_step("split", function(input, ctx) input)
  merged <- hr_flow_split(split = split, parts = list(a = up), merge = say, name = "merged", save_dir = dir)
  plain <- hr_flow(split = split, a = up, merge = say, name = "merged", save_dir = dir)
  expect_identical(merged$run("abc", list()), "list ABC")
  expect_identical(plain$run("abc", list()), "plain ABC")
})

test_that("a step that finished beside one whose process died is saved, and not run again", {
  dir <- withr::local_tempdir()
  log <- file.path(withr::local_tempdir(), "ran.txt")
  one <- function(name) hr_node(hr_step(name, function(input, ctx) {
    cat(paste0(ctx$step, "\n"), file = log, append = TRUE)
    paste(input, ctx$step)
  }), after = character(0))
  flow <- hr_flow(good = one("good"), bad = one("bad"),
                  end = hr_node(hr_step("end", function(input, ctx) input), after = c("good", "bad")),
                  name = "dies", workers = 2, max_usd = 1, save_dir = dir)
  ran <- function() trimws(readLines(log))
  # The first step runs to its end, then the process of the second is gone.
  with_mocked_bindings(
    expect_error(flow$run("x", list()), "a worker died"),
    gr_lapply = function(x, fn, ...) {
      fn(x[[1]], hr_trace())
      stop("a worker died")
    }, .package = "harnessr")
  expect_identical(ran(), "good")
  with_mocked_bindings(
    expect_identical(flow$run("x", list()), list(good = "x good", bad = "x bad")),
    gr_lapply = function(x, fn, ...) lapply(x, fn, trace = hr_trace()), .package = "harnessr")
  expect_identical(ran(), c("good", "bad"))
})

test_that("a worker leaves a result to the run when it cannot judge or finish it", {
  dir <- withr::local_tempdir()
  job <- function(file, value, marks = harnessr:::flow_secret_marks(), fn = function(input, ctx) value) {
    list(name = "a", fn = fn, x = 1, params = NULL, results = list(), file = file.path(dir, file), marks = marks)
  }
  one <- harnessr:::flow_worker(list())
  got <- one(job("kept.rds", "v"), hr_trace())
  expect_true(file.exists(file.path(dir, "kept.rds")))
  expect_identical(got$print, harnessr:::flow_read(file.path(dir, "kept.rds"))$print)
  # It does not have a credential the run looks for.
  got <- one(job("blind.rds", "v", marks = "another"), hr_trace())
  expect_identical(got$value, "v")
  expect_null(got$print)
  # Its share refused it before it sent anything, so it may run again.
  tr <- hr_trace(governor = hr_governor(max_calls = 0))
  asks <- function(input, ctx) hr_call(hr_mock_client(function(m, p) "ok"), "q", trace = ctx$trace)$ok
  expect_null(one(job("refused.rds", fn = asks), tr)$print)
  # A result with a credential is not saved from here either.
  withr::local_envvar(TOY_API_KEY = "sk-toy-0123456789abcdefghij")
  expect_warning(got <- one(job("secret.rds", "has sk-toy-0123456789abcdefghij"), hr_trace()),
                 class = "hr_flow_unsaved")
  expect_type(got$print, "character")
  expect_identical(list.files(dir), "kept.rds")
})

test_that("a result that holds a credential inside JSON text is not saved", {
  dir <- withr::local_tempdir()
  withr::local_envvar(OPENAI_API_KEY = "no\"treal\\12345678")
  leak <- hr_step("leak", function(input, ctx) {
    as.character(jsonlite::toJSON(list(key = Sys.getenv("OPENAI_API_KEY")), auto_unbox = TRUE))
  })
  f <- hr_flow(leak, name = "leak", save_dir = dir)
  expect_warning(f$run(1, list()), "credential", class = "hr_flow_unsaved")
  expect_length(list.files(dir, "rds$", recursive = TRUE), 0L)
})

test_that("a saved step runs again when the client's extra_body changed, and only then", {
  dir <- withr::local_tempdir()
  ran <- 0
  # As an HTTP client would, this one answers by the fields it sends.
  go <- function(extra = list()) {
    cl <- hr_mock_client(function(m, p) {
      ran <<- ran + 1
      paste("effort", if (length(extra)) extra$reasoning$effort else "none")
    })
    cl$extra_body <- extra
    flow <- hr_flow(one = ag_step("one", "Job."), name = "effort", max_usd = 1, save_dir = dir)
    flow$run("x", list(client = cl, trace = hr_trace()))$text
  }
  effort <- function(x) list(reasoning = list(effort = x))
  expect_identical(go(effort("low")), "effort low")
  expect_identical(go(effort("high")), "effort high")
  expect_identical(go(), "effort none")
  expect_identical(ran, 3)
  # Each is still there for the client it came from.
  expect_identical(c(go(effort("low")), go(effort("high")), go()), c("effort low", "effort high", "effort none"))
  expect_identical(ran, 3)
})

test_that("ctx$once() gives an arm, or a flow with changed settings, a value of its own", {
  dir <- withr::local_tempdir()
  made <- character(0)
  s <- hr_step("s", build = function(p) function(input, ctx) {
    ctx$once("outline", function() {
      made <<- c(made, p$k)
      paste("made with", p$k)
    })
  }, params = list(k = "one"), schema = hr_schema(hr_param("k", "string")))
  uses <- hr_step("uses", function(input, ctx) {
    if (isTRUE(fail)) stop("stopped on purpose")
    paste(input, "and", ctx$once("outline", function() "made late"))
  })
  fail <- FALSE
  fl <- hr_flow(s, name = "outlines", save_dir = dir)
  ref <- hr_reference(list(q1 = "a"), "made with one", "x", split = "test")
  b <- suppressWarnings(suppressMessages(
    hr_benchmark(hr_sweep(fl, data.frame(s.k = c("one", "two"))), ref, runs = 2, client = hr_mock_client("x"))))
  right <- tapply(b$correct, b$arm, mean)
  expect_identical(sort(as.numeric(right)), c(0, 1))
  expect_identical(fl$run("b", list()), "made with one")
  expect_identical(hr_set(fl, s.k = "two")$run("b", list()), "made with two")

  # A run that goes on keeps the value of a step that is as it was, though the
  # step that asks for it again is new.
  two <- hr_flow(s, uses, name = "goes-on", save_dir = dir)
  fail <- TRUE
  expect_error(two$run("c", list()), "on purpose")
  fail <- FALSE
  made <- character(0)
  expect_identical(two$run("c", list()), "made with one and made with one")
  expect_length(made, 0L)
  expect_identical(hr_set(two, s.k = "two")$run("c", list()), "made with two and made with two")
})

test_that("ctx$once() keeps a value made before its step failed, and a shared one through a change of settings", {
  dir <- withr::local_tempdir()
  made <- 0
  fail <- TRUE
  s <- hr_step("s", build = function(p) function(input, ctx) {
    got <- ctx$once("commit", function() {
      made <<- made + 1
      made
    }, shared = p$shared)
    if (fail) stop("stopped on purpose")
    paste(p$k, got)
  }, params = list(k = "one", shared = FALSE),
  schema = hr_schema(hr_param("k", "string"), hr_param("shared", "boolean")))
  fl <- hr_flow(s, name = "commits", save_dir = dir)
  expect_error(fl$run(1, list()), "on purpose")
  fail <- FALSE
  expect_identical(fl$run(1, list()), "one 1")
  expect_identical(hr_set(fl, s.k = "two")$run(1, list()), "two 2")
  same <- hr_set(fl, s.shared = TRUE)
  expect_identical(same$run(1, list()), "one 3")
  expect_identical(hr_set(same, s.k = "two")$run(1, list()), "two 3")
})

test_that("a saved step that read a value from ctx$once() is used only in a run with that value", {
  k_is <- list(params = list(k = "one"), schema = hr_schema(hr_param("k", "string")))
  asks <- function(build) hr_step("s", build = build, params = k_is$params, schema = k_is$schema)
  # The first step returns the same in both arms: only the settled value differs.
  s <- asks(function(p) function(input, ctx) {
    if (p$k != "none") ctx$once("outline", function() paste("made with", p$k))
    input
  })
  ran <- 0
  w <- hr_step("w", function(input, ctx) {
    ran <<- ran + 1
    ctx$once("outline", function() "made late")
  })
  fl <- hr_flow(s, w, name = "later", save_dir = withr::local_tempdir())
  ref <- hr_reference(list(q1 = "a"), "made with one", "x", split = "test")
  b <- suppressWarnings(suppressMessages(
    hr_benchmark(hr_sweep(fl, data.frame(s.k = c("one", "two"))), ref, runs = 2, client = hr_mock_client("x"))))
  expect_identical(sort(as.numeric(tapply(b$correct, b$arm, mean))), c(0, 1))
  go <- function(f, k) hr_set(f, s.k = k)$run("b", list())
  said <- c("made with one", "made with two", "made late")
  ran <- 0
  expect_identical(vapply(c("one", "two", "none"), function(k) go(fl, k), "", USE.NAMES = FALSE), said)
  expect_identical(ran, 3)
  # Each result is still there for the run it belongs to.
  expect_identical(vapply(c("none", "one", "two"), function(k) go(fl, k), "", USE.NAMES = FALSE), said[c(3, 1, 2)])
  expect_identical(ran, 3)

  # So is a value made from another one, before its step failed or inside make().
  fail <- TRUE
  made <- 0
  second <- function(within) hr_step("w", function(input, ctx) {
    first <- if (!within) ctx$once("outline", function() "made late")
    got <- ctx$once("plan", function() {
      made <<- made + 1
      paste("plan", first %||% ctx$once("outline", function() "made late"))
    })
    if (fail) stop("stopped on purpose")
    got
  })
  for (within in c(FALSE, TRUE)) {
    two <- hr_flow(s, second(within), name = "plans", save_dir = withr::local_tempdir())
    fail <- TRUE
    made <- 0
    for (k in c("one", "two", "none")) expect_error(go(two, k), "on purpose")
    fail <- FALSE
    expect_identical(vapply(c("one", "two", "none"), function(k) go(two, k), "", USE.NAMES = FALSE),
                     paste("plan", said))
    expect_identical(made, 3)
  }
})

test_that("a flow inside a step passes on what its saved steps settled with ctx$once()", {
  dirs <- c(withr::local_tempdir(), withr::local_tempdir())
  ran <- character(0)
  ask <- function(n, says = n) hr_step(n, function(input, ctx) {
    ran <<- c(ran, n)
    ctx$once("outline", function() paste("made by", says))
    input
  })
  inner <- function(says) hr_flow(ask("a", says), name = "inner", save_dir = dirs[2])
  fail <- TRUE
  whole <- function(says) {
    f <- inner(says)
    hr_flow(hr_step("holds", function(input, ctx) {
      f$run(input, ctx)
      if (fail) stop("stopped on purpose")
      input
    }), hr_step("last", function(input, ctx) {
      ran <<- c(ran, "last")
      ctx$once("outline", function() "made late")
    }), name = "outer", save_dir = dirs[1])$run(1, list())
  }
  expect_error(whole("a"), "on purpose")
  fail <- FALSE
  expect_identical(whole("a"), "made by a")
  expect_identical(ran, c("a", "last"))
  expect_identical(whole("a"), "made by a")
  expect_identical(ran, c("a", "last"))
  expect_identical(whole("b"), "made by b")
  expect_identical(ran, c("a", "last", "a", "last"))
})

test_that("a flow takes a function of two arguments as ctx$once", {
  theirs <- function(key, make) paste("theirs", make())
  s <- hr_step("s", function(input, ctx) ctx$once("k", function() input, shared = TRUE))
  t <- hr_step("t", function(input, ctx) paste(input, ctx$once("j", function() "j")))
  expect_identical(hr_flow(s, t, name = "plain")$run("a", list(once = theirs)), "theirs a theirs j")
  fl <- hr_flow(s, t, name = "kept", save_dir = withr::local_tempdir())
  expect_identical(fl$run("a", list(once = theirs)), "theirs a theirs j")
})

test_that("a key of ctx$once() with the value of a credential in it is not saved", {
  dir <- withr::local_tempdir()
  secret <- "nosuchkey-123456789"
  withr::local_envvar(OPENAI_API_KEY = secret)
  s <- hr_step("s", function(input, ctx) {
    ctx$once(list("as", Sys.getenv("OPENAI_API_KEY")), function() 1)
    ctx$once("next", function() 2)
  })
  fl <- hr_flow(s, name = "keys", save_dir = dir)
  expect_warning(got <- fl$run(1, list()), "a key with", class = "hr_flow_unsaved")
  expect_identical(got, 2)
  for (f in list.files(dir, "rds$", recursive = TRUE, full.names = TRUE)) {
    expect_length(grepRaw(secret, serialize(readRDS(f), NULL), fixed = TRUE), 0L)
  }
})

test_that("ctx$once() keeps versions apart and refuses a key whose content is not in a hash", {
  once <- harnessr:::run_once()
  expect_identical(once(list("a", package_version("1.0")), function() "one"), "one")
  expect_identical(once(list("a", package_version("2.0")), function() "two"), "two")
  expect_identical(once(list("a", package_version("1.0")), function() "three"), "one")
  setClass("hrOnceKey", representation(x = "numeric"), where = globalenv())
  on.exit(removeClass("hrOnceKey", where = globalenv()))
  expect_error(once(list("k", list(new("hrOnceKey", x = 1))), function() 1), "hrOnceKey", class = "gr_bad_setting")
  expect_error(once(list2env(list(a = 1)), function() 1), class = "gr_bad_setting")
})

test_that("a flow goes on from what an earlier version saved under its own hash of the settings", {
  dir <- tempfile("flow-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE))
  ran <- 0
  # The settings of the step hold a version, which had another hash.
  flow <- function() {
    step <- hr_step("one", function(x, ctx) {
      ran <<- ran + 1
      paste0(x, "!")
    }, params = list(needs = package_version("1.0")))
    hr_flow(one = step, name = "f", save_dir = dir)
  }
  st <- harnessr:::.hash_state
  st$form <- 1L
  on.exit(st$form <- 0L, add = TRUE)
  expect_identical(flow()$run("a", list()), "a!")
  saved <- list.files(dir, recursive = TRUE)
  st$form <- 0L
  expect_identical(flow()$run("a", list()), "a!")
  expect_identical(ran, 1)
  expect_identical(grep("^spending", basename(list.files(dir, recursive = TRUE)), value = TRUE, invert = TRUE),
                   grep("^spending", basename(saved), value = TRUE, invert = TRUE))
})

test_that("a flow with 64-bit integers goes on from what an earlier version saved, and counts what that spent", {
  # Files, since a flow read from one has environments of its own.
  log <- withr::local_tempfile()
  halt <- withr::local_tempfile()
  # `own` is what the steps' own names end in: the flow may call them otherwise.
  make <- function(dir, k, own) {
    step <- function(n) hr_step(paste0(n, own), function(input, ctx) {
      cat(paste0(ctx$step, " ", ctx$left()$usd, "\n"), file = log, append = TRUE)
      if (ctx$step == "b" && file.exists(halt)) stop("stopped on purpose")
      ctx$trace$spent_usd <- ctx$trace$spent_usd + 1
      paste(input, ctx$step)
    }, params = if (n == "a") list(k = k) else list())
    hr_flow(a = step("a"), b = step("b"), name = "whole", save_dir = dir, max_usd = 3)
  }
  ran <- function(flow) {
    unlink(log)
    flow$run("x", list(arm = flow$name, params = flow$params, trace = hr_trace()))
    if (file.exists(log)) readLines(log)
  }
  for (value in c("5", "9007199254740993")) for (own in c("", "-own")) {
    k <- as_int64(value)
    for (from_disk in c(FALSE, TRUE)) {
      dir <- withr::local_tempdir()
      file.create(halt)
      expect_error(hashed_earlier(ran(make(dir, k, own))), "on purpose")
      unlink(halt)
      # In a new session, made again or read from a file.
      flow <- from_file(make(dir, k, own))
      if (!from_disk) flow <- make(dir, k, own)
      # Of 3 US dollars the first attempt spent one, and only the second step runs.
      expect_identical(ran(flow), "b 2")
      expect_null(ran(flow))
      # Another setting is another step.
      expect_identical(ran(make(dir, as_int64("6"), own)), "a 3")
    }
  }
})

test_that("a limit of a flow in 64-bit integers has the hash an earlier version gave the flow", {
  make <- function(usd) hr_flow(hr_step("s", function(input, ctx) "a"), name = "f", max_usd = usd)
  was <- hashed_earlier(make(as_int64(5)))$hash
  expect_identical(make(as_int64(5))$hash, make(5)$hash)
  expect_false(was == make(5)$hash)
  expect_true(was %in% attr(make(as_int64(5)), "hr_hash_was"))
  expect_false(was %in% attr(make(as_int64(6)), "hr_hash_was"))
})
