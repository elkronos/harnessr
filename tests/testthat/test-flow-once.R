# test-flow-once.R: which value of ctx$once() a flow with a folder gives, over
# arms, attempts and workers. "Fresh" is the same run in an empty folder.

# A step that notes that it ran, with a setting `k` when one is given, and that
# fails after its work when its name is in log$fail.
once_step <- function(log, n, f, k = NULL) {
  force(f)
  build <- function(p) function(input, ctx) {
    log$ran <- c(log$ran, n)
    got <- f(input, ctx, p$k)
    if (n %in% log$fail) stop("stopped on purpose")
    got
  }
  if (is.null(k)) return(hr_step(n, build = build))
  hr_step(n, build = build, params = list(k = k), schema = hr_schema(hr_param("k", "string")))
}
once_log <- function() list2env(list(ran = NULL, fail = NULL, say = "first"), parent = emptyenv())
asks <- function(says, key = "V", ...) function(input, ctx, k) ctx$once(key, function() says(input, ctx, k), ...)
late <- asks(function(input, ctx, k) "made late")
# What a run returned and which of its steps ran.
once_run <- function(flow, log, item = "i", ctx = list()) {
  log$ran <- NULL
  list(flow$run(item, ctx), as.character(log$ran))
}
# Steps that run together run here one after another, those in `first` first, so
# that who asks first is known.
one_by_one <- function(first, env = parent.frame()) {
  testthat::local_mocked_bindings(flow_together = function(jobs, base, workers) {
    of <- c(intersect(first, names(jobs)), setdiff(names(jobs), first))
    done <- lapply(jobs[of], function(job) {
      tryCatch(list(value = harnessr:::flow_do(job, base)), error = function(e) list(error = e))
    })
    done[names(jobs)]
  }, .package = "harnessr", .env = env)
}
bench_said <- function(flow, grid, items = list(q1 = "a")) {
  said <- list()
  flow <- hr_flow(flow, zz = hr_node(hr_step("zz", function(input, ctx) {
    said[[length(said) + 1L]] <<- c(ctx$arm, ctx$item_id, input)
    input
  }), save = FALSE), name = "benched")
  ref <- hr_reference(items, stats::setNames(rep("x", length(items)), names(items)), "x", split = "test")
  suppressWarnings(suppressMessages(hr_benchmark(hr_sweep(flow, grid), ref, runs = 1, client = hr_mock_client("x"))))
  said
}

test_that("a value made from what a benchmark tells a step is that of the arm and the item", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) input, k = "one")
  grid <- data.frame(s.k = c("one", "two"))
  made <- list(params = function(ctx) ctx$params$s.k, arm = function(ctx) ctx$arm, item = function(ctx) ctx$item_id)
  for (what in names(made)) {
    from <- made[[what]]
    m <- once_step(log, "m", asks(function(input, ctx, k) paste("from", from(ctx))))
    r <- once_step(log, "r", late)
    fl <- hr_flow(s, m, r, name = "told", save_dir = withr::local_tempdir())
    got <- bench_said(fl, grid, list(q1 = "a", q2 = "a"))
    expect_length(got, 4L)
    for (one in got) {
      arm <- one[1]
      right <- switch(what, arm = arm, item = one[2], params = if (grepl("two", arm)) "two" else "one")
      expect_identical(one[3], paste("from", right))
    }
    expect_identical(sum(log$ran == "s"), 2L)
    # Each is still there for its own arm and item.
    log$ran <- NULL
    expect_identical(bench_said(fl, grid, list(q1 = "a", q2 = "a")), got)
    expect_null(log$ran)
  }
})

test_that("a key asked with and without `shared` is two values, with and without a folder", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) {
    if (k != "none") ctx$once("V", function() paste("k is", k))
    input
  }, k = "one")
  w <- once_step(log, "w", asks(function(input, ctx, k) "for all", shared = TRUE))
  both <- once_step(log, "both", function(input, ctx, k) paste(input, "and", ctx$once("V", function() "made late")))
  for (dir in list(NULL, withr::local_tempdir())) {
    fl <- hr_flow(s, w, both, name = "two-ways", save_dir = dir)
    for (k in c("one", "two", "none")) {
      expect_identical(hr_set(fl, s.k = k)$run("i", list()),
                       paste("for all and", if (k == "none") "made late" else paste("k is", k)))
    }
  }
})

test_that("a shared value is not made from one that is not shared", {
  log <- once_log()
  within <- function(...) once_step(log, "s", function(input, ctx, k) {
    ctx$once("V", function() paste("k is", k))
    ctx$once("all", function() paste("from", ctx$once("V", function() "late", ...)), shared = TRUE)
  }, k = "one")
  for (dir in list(NULL, withr::local_tempdir())) {
    expect_error(hr_flow(within(), name = "misuse", save_dir = dir)$run("i", list()), "shared = TRUE",
                 class = "gr_bad_setting")
    expect_identical(hr_flow(within(shared = TRUE), name = "right", save_dir = dir)$run("i", list()), "from late")
  }
  # The other way round is fine, and so is what follows a make() that failed.
  once <- harnessr:::run_once()
  expect_error(once("all", function() stop("no luck"), shared = TRUE), "no luck")
  expect_identical(once("V", function() once("all", function() "all", shared = TRUE)), "all")
})

test_that("a step that is not saved makes its value again, and a step that read it has the new one", {
  log <- once_log()
  a <- once_step(log, "a", function(input, ctx, k) {
    said <- paste(log$say, ctx$once("V", function() log$say))
    paste(said, ctx$once("V2", function() paste("of", ctx$once("V", function() "late"))))
  })
  told <- NULL
  look <- once_step(log, "look", function(input, ctx, k) {
    told <<- input
    "same"
  })
  fl <- hr_flow(hr_node(a, save = FALSE), look, once_step(log, "w", late), name = "again",
                save_dir = withr::local_tempdir())
  expect_identical(once_run(fl, log), list("first", c("a", "look", "w")))
  log$say <- "second"
  expect_identical(once_run(fl, log)[[1]], "second")
  expect_identical(told, "second second of second")
  # A new value that is the same leaves what read it as it is.
  expect_identical(once_run(fl, log), list("second", "a"))
})

test_that("a folder of an earlier version is used only where no step asked for a value", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) {
    if (k != "none") ctx$once("V", function() paste("made with", k))
    input
  }, k = "one")
  w <- once_step(log, "w", function(input, ctx, k) if (is.null(ctx$ask)) late(input, ctx, k) else input)
  # As that version wrote it: no step file says what it was made from.
  as_before <- function(dir, asked) {
    for (f in list.files(dir, "rds$", recursive = TRUE, full.names = TRUE)) {
      got <- readRDS(f)
      unlink(f)
      if (!startsWith(basename(f), "once-")) saveRDS(got[c("value", "print")], sub("(-[0-9a-f]{24})-.*$", "\\1.rds", f))
    }
    if (asked) saveRDS(list(value = "made with one"), file.path(list.files(dir, full.names = TRUE), paste0(
      "once-", substr(hr_hash("V"), 1L, 24L), ".rds")))
  }
  dir <- withr::local_tempdir()
  fl <- hr_flow(s, w, name = "old", save_dir = dir)
  fl$run("i", list())
  as_before(dir, asked = TRUE)
  expect_identical(once_run(hr_set(fl, s.k = "two"), log), list("made with two", c("s", "w")))
  expect_identical(once_run(fl, log), list("made with one", c("s", "w")))
  expect_identical(once_run(fl, log), list("made with one", character(0)))

  dir <- withr::local_tempdir()
  plain <- hr_set(hr_flow(s, w, name = "old", save_dir = dir), s.k = "none")
  plain$run("i", list(ask = FALSE))
  as_before(dir, asked = FALSE)
  expect_identical(once_run(plain, log, ctx = list(ask = FALSE)), list("i", character(0)))
})

test_that("a value follows what its maker was given, however the steps beside it are ordered", {
  one_by_one(character(0))
  # Another setting reaches the maker only through a value that a step before it read.
  for (b_first in c(TRUE, FALSE)) {
    log <- once_log()
    b <- hr_node(once_step(log, "b", late), after = "p")
    makes <- hr_node(once_step(log, "a2", asks(function(input, ctx, k) paste("V from", input))), after = "u")
    nodes <- c(list(once_step(log, "s", function(input, ctx, k) {
      ctx$once("Q", function() paste0("Q-", k))
      input
    }, k = "one"),
    p = hr_node(once_step(log, "p", function(input, ctx, k) "p"), after = character(0)),
    u = hr_node(once_step(log, "u", asks(function(input, ctx, k) "late", key = "Q")), after = "s")),
    if (b_first) list(b = b, a2 = makes) else list(a2 = makes, b = b),
    list(end = hr_node(once_step(log, "end", function(input, ctx, k) unlist(input)), after = c("a2", "b"))))
    flow <- function(dir, k, workers) {
      hr_set(do.call(hr_flow, c(nodes, list(name = "f", save_dir = dir, workers = workers, max_usd = 1))), s.k = k)
    }
    dir <- withr::local_tempdir()
    flow(dir, "one", 2)$run("i", list())
    got <- flow(dir, "two", 1)$run("i", list())
    expect_false(any(grepl("Q-one", got)))
    expect_identical(got, flow(withr::local_tempdir(), "two", 1)$run("i", list()))
  }
  # So does another item, and what a step that is not saved returned.
  for (order in list(c("a", "b"), c("b", "a"))) for (workers in 1:2) {
    one_by_one(order)
    log <- once_log()
    nodes <- list(
      a = hr_node(once_step(log, "a", asks(function(input, ctx, k) paste("V from", input))), after = "fresh"),
      b = hr_node(once_step(log, "b", asks(function(input, ctx, k) "V from b")), after = "p"))
    nodes <- c(list(
      fresh = hr_node(once_step(log, "fresh", function(input, ctx, k) paste(input, log$say)), save = FALSE),
      p = hr_node(once_step(log, "p", function(input, ctx, k) "p"), after = character(0))), nodes[order],
      list(end = hr_node(once_step(log, "end", function(input, ctx, k) unlist(input)), after = c("a", "b"))))
    fl <- do.call(hr_flow, c(nodes, list(name = "f", save_dir = withr::local_tempdir(), workers = 2, max_usd = 1)))
    log$fail <- "a"
    expect_error(fl$run("i", list()), "on purpose")
    log$fail <- NULL
    log$say <- "second"
    got <- hr_flow(fl, name = "f", workers = workers)$run("i", list())
    expect_false(any(grepl("first", got)))
    expect_identical(got[["a"]], got[["b"]])
  }
  log <- once_log()
  fl <- hr_flow(once_step(log, "a", asks(function(input, ctx, k) paste("V from", input))),
                once_step(log, "same", function(input, ctx, k) "same"), once_step(log, "w", late),
                name = "f", save_dir = withr::local_tempdir())
  expect_identical(once_run(fl, log)[[1]], "V from i")
  expect_identical(once_run(fl, log, item = "j")[[1]], "V from j")
  expect_identical(once_run(fl, log), list("V from i", character(0)))
})

test_that("steps beside each other hold one value after a failure and with another number of workers", {
  two <- function(log, dir, workers) {
    side <- function(n) hr_node(once_step(log, n, asks(function(input, ctx, k) paste("by", n))), after = character(0))
    hr_flow(a = side("a"), b = side("b"),
            end = hr_node(once_step(log, "end", function(input, ctx, k) unlist(input)), after = c("a", "b")),
            name = "f", save_dir = dir, workers = workers, max_usd = 1)
  }
  for (first in c("a", "b")) for (workers in 1:2) {
    one_by_one(first)
    log <- once_log()
    dir <- withr::local_tempdir()
    log$fail <- "a"
    expect_error(two(log, dir, 2)$run("i", list()), "on purpose")
    log$fail <- NULL
    got <- two(log, dir, workers)$run("i", list())
    expect_identical(got[["a"]], got[["b"]])
    # Finished with several workers: nothing runs again with as many.
    dir <- withr::local_tempdir()
    done <- two(log, dir, 2)$run("i", list())
    expect_identical(once_run(two(log, dir, 2), log), list(done, character(0)))
    got <- two(log, dir, 1)$run("i", list())
    expect_identical(got[["a"]], got[["b"]])
  }
})

test_that("real workers agree on one value after a failure and with another number of workers", {
  skip_if_not_installed("future.apply")
  flag <- withr::local_tempfile()
  file.create(flag)
  side <- function(n, wait, fails = FALSE) {
    force(n)
    hr_node(hr_step(n, function(input, ctx) {
      Sys.sleep(wait)
      got <- ctx$once("V", function() paste("by", n))
      if (fails && file.exists(flag)) stop("stopped on purpose")
      got
    }), after = character(0))
  }
  dir <- withr::local_tempdir()
  two <- function(workers) {
    hr_flow(a = side("a", 0, TRUE), b = side("b", 0.5),
            end = hr_node(hr_step("end", function(input, ctx) unlist(input)), after = c("a", "b")),
            name = "f", save_dir = dir, workers = workers, max_usd = 1)
  }
  expect_error(two(2)$run("i", list()), "on purpose")
  unlink(flag)
  got <- two(2)$run("i", list())
  expect_identical(got[["a"]], got[["b"]])
  # A finished run with as many workers runs nothing.
  tr <- hr_trace()
  expect_identical(two(2)$run("i", list(trace = tr)), got)
  expect_identical(vapply(tr$steps, function(s) s$detail$outcome, ""), rep("saved", 3L))
  one <- two(1)$run("i", list())
  expect_identical(one[["a"]], one[["b"]])
})

test_that("with one worker only the step that failed runs again, and it gets the value already made", {
  log <- once_log()
  made <- 0
  fl <- hr_flow(once_step(log, "a", asks(function(input, ctx, k) made <<- made + 1)),
                once_step(log, "b", asks(function(input, ctx, k) "late")),
                once_step(log, "c", asks(function(input, ctx, k) made <<- made + 1, key = "own")),
                name = "f", save_dir = withr::local_tempdir())
  log$fail <- "c"
  expect_error(fl$run("i", list()), "on purpose")
  log$fail <- NULL
  expect_identical(once_run(fl, log), list(2, "c"))
  expect_identical(made, 2)
})

test_that("a value made in a branch that is not taken, or in a loop, is the one of this run", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) k, k = "yes")
  fl <- hr_flow(s, maker = hr_node(once_step(log, "maker", asks(function(input, ctx, k) "by maker")),
                                   when = function(x) x == "yes"),
                r = hr_node(once_step(log, "r", late), after = character(0)),
                end = hr_node(once_step(log, "end", function(input, ctx, k) ctx$once("V", function() "by end")),
                              after = c("s", "r")),
                out = hr_node(once_step(log, "out", function(input, ctx, k) input$end), after = c("maker", "end")),
                name = "branch", save_dir = withr::local_tempdir())
  expect_identical(fl$run("i", list()), "by maker")
  expect_identical(hr_set(fl, s.k = "no")$run("i", list()), "made late")

  loop <- function(dir) hr_flow(
    once_step(log, "start", function(input, ctx, k) 0),
    once_step(log, "a", function(input, ctx, k) {
      ctx$once("V", function() paste("in loop", k))
      input + 1
    }, k = "one"),
    once_step(log, "check", function(input, ctx, k) {
      late(input, ctx, k)
      input
    }),
    back = hr_node(once_step(log, "back", function(input, ctx, k) input), after = "check", back_to = "a",
                   max_times = 3, when = function(x) x < 2),
    after = hr_node(once_step(log, "after", late), after = "check"), name = "loop", save_dir = dir, max_usd = 1)
  fl <- loop(withr::local_tempdir())
  log$fail <- "after"
  expect_error(fl$run("i", list()), "on purpose")
  log$fail <- NULL
  expect_identical(once_run(fl, log), list("in loop one", "after"))
  two <- function(f) once_run(hr_set(f, a.k = "two"), log)[[1]]
  expect_identical(two(fl), "in loop two")
  expect_identical(two(fl), two(loop(withr::local_tempdir())))
  expect_identical(once_run(fl, log), list("in loop one", character(0)))
})

test_that("a saved flow in a saved flow gives each setting its own value", {
  for (inside in c(TRUE, FALSE)) {
    log <- once_log()
    dirs <- c(withr::local_tempdir(), withr::local_tempdir())
    makes <- function(k) once_step(log, "makes", function(input, ctx, own) {
      ctx$once("V", function() paste("made with", own))
      input
    }, k = k)
    reads <- once_step(log, "reads", late)
    whole <- function(k) {
      inner <- hr_flow(if (inside) makes(k) else reads, name = "inner", save_dir = dirs[2])
      holds <- once_step(log, "holds", function(input, ctx, k) inner$run(input, ctx))
      if (inside) hr_flow(holds, reads, name = "outer", save_dir = dirs[1]) else
        hr_flow(makes(k), holds, name = "outer", save_dir = dirs[1])
    }
    for (k in c("one", "two", "one")) got <- expect_identical(once_run(whole(k), log)[[1]], paste("made with", k))
    expect_null(log$ran)
  }
})

test_that("a saved step that reads what a benchmark tells it, without ctx$once(), is that of the arm and the item", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) input, k = "one")
  grid <- data.frame(s.k = c("one", "two"))
  items <- list(q1 = "a", q2 = "a")
  through <- function(ctx) ctx[["params"]][["s.k"]]
  held <- list(get = function(ctx) with(ctx, params$s.k))
  made <- list(params = function(ctx) ctx$params$s.k, helper = function(ctx) through(ctx),
               list = function(ctx) held$get(ctx), arm = function(ctx) ctx$arm, item = function(ctx) ctx$item_id)
  for (what in names(made)) {
    from <- made[[what]]
    m <- once_step(log, "m", function(input, ctx, k) paste("from", from(ctx)))
    fl <- hr_flow(s, m, name = "told", save_dir = withr::local_tempdir())
    log$ran <- NULL
    got <- bench_said(fl, grid, items)
    for (one in got) {
      right <- switch(what, arm = one[1], item = one[2], if (grepl("two", one[1])) "two" else "one")
      expect_identical(one[3], paste("from", right))
    }
    # With `ctx` given to with() or to a function found in a list, any part may be read.
    expect_identical(sum(log$ran == "m"), if (what == "list") 4L else 2L)
    log$ran <- NULL
    expect_identical(bench_said(fl, grid, items), got)
    expect_null(log$ran)
  }
  # A step that reads none of it is shared between the arms, as before.
  m <- once_step(log, "m", function(input, ctx, k) toupper(input))
  bench_said(hr_flow(s, m, name = "told", save_dir = withr::local_tempdir()), grid)
  expect_identical(sum(log$ran == "m"), 1L)
})

test_that("what an earlier version saved of such a step is used for the only arm that ran in the folder", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) input, k = "one")
  m <- once_step(log, "m", function(input, ctx, k) paste("from", ctx$params$s.k))
  fl <- hr_flow(s, m, name = "told", save_dir = withr::local_tempdir())
  bench <- function(k) bench_said(fl, data.frame(s.k = k))[[1]][3]
  local({
    testthat::local_mocked_bindings(flow_reads_told = function(fn) character(0), .package = "harnessr")
    bench("one")
  })
  log$ran <- NULL
  expect_identical(bench("one"), "from one")
  expect_null(log$ran)
  expect_identical(bench("two"), "from two")
  expect_identical(bench("one"), "from one")
})

test_that("code of any form can be looked through for what it reads", {
  reads <- function(f) as.vector(harnessr:::flow_reads_told(f))
  told <- c("arm", "item_id", "params")
  expect_identical(reads(function(x, ctx) x[1, ][ctx[["item_id"]]]), "item_id")
  expect_identical(reads(function(x, ctx, id = ctx$arm) switch(x, a = , b = id)), "arm")
  expect_identical(reads(function(params, ctx) params + 1), character(0))
  expect_setequal(reads(sum), told)
})

test_that("a step that may read what a benchmark tells it without naming it counts as one that does", {
  reads <- function(f) as.vector(harnessr:::flow_reads_told(f))
  told <- c("arm", "item_id", "params")
  nm <- "params"
  one <- function(cx, k = 1) cx$client
  begins <- function(cx) cx$para
  above <- function() parent.frame()$ctx
  held <- list(f = function(cx) cx$client)
  generic <- function(model, cx) UseMethod("generic")
  nexts <- function(cx) NextMethod()
  formal <- function(model, cx) standardGeneric("formal")
  for (f in list(function(input, ctx) ctx[[nm]], function(input, ctx) ctx[[paste0("par", "ams")]],
                 function(input, ctx) Filter(is.character, ctx), function(input, ctx) unlist(ctx["client"]),
                 function(input, ctx) with(ctx, client), function(input, ctx) above(), function(input, ctx) held$f(ctx),
                 function(input, ctx) get("ctx")$client, function(input, ctx) lapply(1, one, ctx),
                 function(input, ctx) generic(1, ctx), function(input, ctx) nexts(ctx),
                 function(input, ctx) formal(1, cx = ctx), function(input, ctx) UseMethod("generic"),
                 function(input, ctx) ctx[["par", exact = FALSE]], function(input, ...) list(...)[[1]]$client,
                 function(input, ctx) {
                   y <- ctx
                   y$client
                 }, function(input, ctx) {
                   one <- function(z) z
                   one(ctx)
                 })) {
    expect_identical(reads(f), told)
  }
  expect_identical(reads(function(input, ctx) ctx$param$s.k), "params")
  expect_identical(reads(function(input, ctx) ctx$item_i), "item_id")
  expect_identical(reads(function(input, ctx) begins(ctx)), "params")
  # What names other parts only is shared by the arms.
  for (f in list(function(input, ctx) ctx$client, function(a, b) b[["results"]]$x, function(input, ctx) one(k = 2, ctx),
                 function(input, ctx) generic(1, ctx$client),
                 function(input, ctx) if (is.null(ctx)) input else ctx$item, function(input, ...) input)) {
    expect_identical(reads(f), character(0))
  }
  # So are this package's own steps, but for a function they were given.
  own <- function(s) reads(harnessr:::step_runner(s))
  expect_identical(own(gr_step("segment", method = "paragraph")), character(0))
  expect_identical(own(ag_step("a", "Work.", client = hr_mock_client("x"))), character(0))
  expect_identical(own(hr_step_command("c", "true")), character(0))
  expect_identical(own(hr_step_command("c", function(input, ctx) c("echo", ctx$arm))), "arm")
})

test_that("steps that read a part by another way than its name give each arm and item its own result", {
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) input, k = "one")
  nm <- "params"
  answer <- function(model, ctx) UseMethod("answer")
  answer.small <- function(model, ctx) ctx$params$s.k
  made <- list(params = function(ctx) ctx$param$s.k, params = function(ctx) ctx[[nm]]$s.k,
               params = function(ctx) answer(structure(list(), class = "small"), ctx),
               item = function(ctx) ctx$item_i,
               item = function(ctx) unlist(Filter(is.character, ctx)["item_id"]))
  for (i in seq_along(made)) {
    from <- made[[i]]
    m <- once_step(log, "m", function(input, ctx, k) paste("from", from(ctx)))
    fl <- hr_flow(s, m, name = "told", save_dir = withr::local_tempdir())
    for (one in bench_said(fl, data.frame(s.k = c("one", "two")), list(q1 = "a", q2 = "a"))) {
      right <- if (names(made)[i] == "item") one[2] else if (grepl("two", one[1])) "two" else "one"
      expect_identical(one[3], paste("from", right))
    }
  }
})

test_that("what an earlier version saved is used for the arm and item it was made for", {
  # As that version wrote it: no name of a file says what a step was told, and
  # no ledger that it does.
  as_before <- function(code) {
    testthat::local_mocked_bindings(flow_reads_told = function(fn) character(0), .package = "harnessr")
    code
    for (f in list.files(dir, "^spending-", recursive = TRUE, full.names = TRUE)) {
      writeLines(setdiff(readLines(f, warn = FALSE), "form 2"), f)
    }
    log$ran <- log$made <- NULL
  }
  log <- once_log()
  s <- once_step(log, "s", function(input, ctx, k) input, k = "one")
  bench <- function(m, k, items = list(q1 = "a", q2 = "a")) {
    bench_said(hr_flow(s, m, name = "told", save_dir = dir), data.frame(s.k = k), items)
  }
  said <- function(got) vapply(got, `[`, "", 3L)
  both <- c("one", "two")

  # A value of ctx$once() says whose the result is, with several arms too.
  m <- once_step(log, "m", asks(function(input, ctx, k) {
    log$made <- c(log$made, "m")
    paste("from", ctx$params$s.k, ctx$item_id)
  }))
  dir <- withr::local_tempdir()
  as_before(got <- bench(m, both))
  expect_identical(bench(m, both), got)
  expect_null(log$ran)

  # Nor is the value made again for a step that stopped after it.
  dir <- withr::local_tempdir()
  log$fail <- "m"
  run <- function() {
    hr_flow(s, m, name = "told", save_dir = dir)$run("a", list(arm = "x", params = list(s.k = "one")))
  }
  as_before(expect_error(run(), "on purpose"))
  log$fail <- NULL
  expect_match(run(), "from one")
  expect_null(log$made)

  # Without one, the only arm that ran has it, also after another arm has run.
  m <- once_step(log, "m", function(input, ctx, k) paste("from", ctx$params$s.k))
  dir <- withr::local_tempdir()
  as_before(bench(m, "one"))
  expect_identical(said(bench(m, rev(both))), rep(c("from two", "from one"), 2))
  expect_identical(sum(log$ran == "m"), 1L)

  # The first item that asks has what may be of any of them.
  m <- once_step(log, "m", function(input, ctx, k) paste("from", ctx[[paste0("item", "_id")]]))
  dir <- withr::local_tempdir()
  as_before(bench(m, "one"))
  expect_identical(said(bench(m, "one")), c("from q1", "from q2"))
  expect_identical(log$ran, "m")
  expect_identical(said(bench(m, "one")), c("from q1", "from q2"))
  expect_identical(log$ran, "m")

  # A person's answer to a question of the arm.
  m <- hr_node(once_step(log, "m", function(input, ctx, k) paste("from", ctx$params$s.k)), wait_for = "person")
  dir <- withr::local_tempdir()
  as_before({
    bench(m, "one", list(q1 = "a"))
    hr_flow_answer(dir, "m")
  })
  expect_identical(said(bench(m, "one", list(q1 = "a"))), "from one")
  expect_identical(nrow(hr_flow_waiting(dir)), 0L)
})
