# A parallel batch that ends before it returns: Ctrl+C stops the run, a worker
# that dies is an error, and either way the requests already sent are counted.

bs_skip <- function() {
  skip_on_os("windows")
  skip_on_cran()
  skip_if_not_installed("future")
  skip_if_not_installed("future.apply")
}

bs_model <- function() hr_register_model("bs-m", 100000, 500, 2, 10)

bs_text <- function(n) {
  paste(sprintf("Part %d. %s", seq_len(n), strrep("Sales fell in the south. ", 20)),
        collapse = "\n\n")
}

bs_read <- list(reader = "map_reduce", parallel = TRUE, workers = 2)

test_that("Ctrl+C in a parallel batch stops the run, and what it sent is counted", {
  bs_skip()
  # In an R process of its own, which is signalled by process id from the
  # third request on, for half a second, as an impatient person does.
  # Each worker then waits, so nothing else is sent. A signal that comes
  # outside the read is passed over there, or it would end the script.
  script <- withr::local_tempfile(fileext = ".R")
  result <- withr::local_tempfile(fileext = ".rds")
  writeLines(c(
    sprintf(".libPaths(%s)", paste(deparse(.libPaths()), collapse = "")),
    "suppressMessages(library(harnessr))",
    "globalCallingHandlers(interrupt = function(e) tryInvokeRestart('resume'))",
    "hr_register_model('bs-m', 100000, 500, 2, 10)",
    "file.create(log <- tempfile())",
    "h <- local({ log <- log; parent <- Sys.getpid(); function(m, p) {",
    "  cat('s\\n', file = log, append = TRUE)",
    "  n <- length(readLines(log))",
    "  if (n == 3L) system(paste('for i in 1 2 3 4 5 6 7 8 9 10 11 12; do kill -INT',",
    "                            parent, '; sleep 0.05; done'), wait = FALSE)",
    "  if (n >= 3L) Sys.sleep(8)",
    "  'Sales fell.' } })",
    "dir.create(d <- tempfile())",
    sprintf("for (i in 1:2) writeLines(paste('Doc', i, %s), file.path(d, paste0(i, '.txt')))",
            deparse1(bs_text(12))),
    "rec <- gr_recipe('q', segment = list(method = 'paragraph', max_tokens = 150),",
    "  read = list(reader = 'map_reduce', parallel = TRUE, workers = 2))",
    "tr <- hr_trace()",
    paste("end <- tryCatch({ gr_read_many(d, 'What?', rec, client = hr_backend_client(h,",
          "model = 'bs-m'), trace = tr); 'ran on' }, interrupt = function(e) 'stopped',",
          "error = function(e) 'error')"),
    # Past the last signal.
    "Sys.sleep(1)",
    paste("saveRDS(list(end = end, sent = length(readLines(log)), calls = tr$calls,",
          "usd = tr$spent_usd, workers = future::nbrOfWorkers(),"),
    sprintf("  left = length(list.files(tempdir(), '^hr-batch-'))), %s)", deparse1(result))), script)
  # To a file: a worker left behind would hold a pipe open.
  said <- withr::local_tempfile()
  suppressWarnings(system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", shQuote(script)),
                           stdout = said, stderr = said, timeout = 60,
                           env = paste0("R_LIBS=", shQuote(paste(.libPaths(), collapse = ":")))))
  expect_true(file.exists(result), info = paste(utils::tail(readLines(said), 5), collapse = "\n"))
  skip_if_not(file.exists(result))
  r <- readRDS(result)
  expect_identical(r$end, "stopped")
  # Nothing after the batch was sent: two workers, stopped at 3 or 4. A
  # request noted but stopped before its handler ran is counted too.
  expect_true(r$sent %in% 3:4)
  expect_true(r$calls >= r$sent && r$calls <= 4L)
  expect_gt(r$usd, 0)
  expect_identical(r$left, 0L)
  # The plan is the caller's again.
  expect_equal(as.numeric(r$workers), 1)
})

test_that("no caller takes an interrupted batch for the failure of one part", {
  bs_skip()
  local_registries()
  bs_model()
  # What future.apply raises on Ctrl+C, at the first batch, with no signal and
  # no worker. Later batches run here.
  batches <- 0L
  local_mocked_bindings(plan = function(...) "sequential", .package = "future")
  local_mocked_bindings(future_lapply = function(X, FUN, ...) {
    batches <<- batches + 1L
    if (batches == 1L) stop(getExportedValue("future", "FutureInterruptError")("interrupted"))
    lapply(X, FUN)
  }, .package = "future.apply")
  sent <- 0L
  cl <- hr_backend_client(function(m, p) {
    sent <<- sent + 1L
    "Sales fell."
  }, model = "bs-m")
  file <- withr::local_tempfile(fileext = ".txt", lines = bs_text(4))
  rec <- gr_recipe("q", segment = list(method = "paragraph", max_tokens = 150), read = bs_read)
  one <- function(read, tr) {
    gr_read(gr_segment(gr_ingest(file), rec$segment), "What?", cl, read, trace = tr)
  }
  stopped <- function(expr) {
    batches <<- 0L
    sent <<- 0L
    end <- tryCatch({
      quiet(expr)
      "ran on"
    }, interrupt = function(e) "stopped", error = function(e) conditionMessage(e))
    c(end, batches, sent)
  }
  cut <- c("stopped", "1", "0")
  expect_identical(stopped(one(utils::modifyList(bs_read, list(
    reader = "ensemble", members = c("map_reduce", "refine"))), NULL)), cut)
  expect_identical(stopped(gr_compare(file, "What?", list(
    a = rec, b = gr_recipe("b", segment = list(method = "paragraph", max_tokens = 200),
                           read = bs_read)), client = cl)), cut)
  tool <- hr_tool_fn(hr_tool("rd", "Read"), function(a) {
    one(bs_read, NULL)
    "read"
  })
  actor <- hr_script_client(list(list(reply = "", tool_calls = list(
    list(id = "1", name = "rd", arguments = "{}"))), "a second request"))
  expect_identical(stopped(hr_tool_loop(actor, list(list(role = "user", content = "go")), tool,
                                        model = "bs-m", max_usd = 1)), cut)
  arm <- hr_arm("par", function(item, ctx) one(bs_read, ctx$trace))
  ref <- hr_reference(list(i1 = "a?", i2 = "b?"), list(i1 = "x", i2 = "y"),
                      cluster = c(i1 = "i1", i2 = "i2"), split = c(i1 = "test", i2 = "test"))
  expect_identical(stopped(hr_benchmark(arms = list(arm), reference = ref, client = cl,
                                        runs = 1L)), cut)
  dir <- withr::local_tempdir()
  runner <- function(arm, task, seed, run_dir) {
    tr <- hr_trace()
    one(bs_read, tr)
    list(correct = TRUE, status = "passed", spent_usd = tr$spent_usd)
  }
  experiment <- function() {
    hr_experiment(list(a = hr_arm("a", function(item, ctx) 1)), list(t1 = "x"), runner,
                  dir = file.path(dir, "e"), seeds = 1:2, max_usd = 10, run_usd = 1)
  }
  expect_identical(stopped(experiment()), cut)
  # The interrupted run is run again, not kept as one that failed.
  again <- quiet(experiment())
  expect_identical(again$seed, 1:2)
  expect_identical(again$status, c("passed", "passed"))
})

test_that("the folder of a batch's notes goes, whenever the interrupt or the last note comes", {
  bs_skip()
  local_registries()
  bs_model()
  folders <- function() list.files(tempdir(), "^hr-batch-")
  before <- folders()
  # An interrupt just after the first step of the clean-up on exit: the first
  # call here is where the error is caught, the second puts the plan back, and the
  # third starts the clean-up.
  real <- harnessr:::hold_interrupts
  calls <- 0L
  local_mocked_bindings(hold_interrupts = function(expr) {
    out <- real(expr)
    calls <<- calls + 1L
    if (calls == 3L) {
      signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
    }
    out
  })
  made <- character(0)
  local_mocked_bindings(plan = function(...) "sequential", .package = "future")
  local_mocked_bindings(future_lapply = function(X, FUN, ...) {
    made <<- setdiff(folders(), before)
    stop(getExportedValue("future", "FutureInterruptError")("interrupted"))
  }, .package = "future.apply")
  file <- withr::local_tempfile(fileext = ".txt", lines = bs_text(4))
  seg <- quiet(gr_segment(gr_ingest(file), list(method = "paragraph", max_tokens = 150)))
  cl <- hr_backend_client(function(m, p) "Sales fell.", model = "bs-m")
  end <- tryCatch(quiet(gr_read(seg, "What?", cl, bs_read, trace = hr_trace())),
                  interrupt = function(e) "stopped")
  expect_identical(end, "stopped")
  expect_length(made, 1L)
  expect_gte(calls, 4L)
  expect_identical(folders(), before)
  # A worker told to stop writes for a moment longer.
  d <- withr::local_tempdir()
  writeLines("x", file.path(d, "a"))
  system(sprintf("i=0; while [ $i -lt 20000 ]; do i=$((i+1)); : > %s/w$i; done 2>/dev/null",
                 shQuote(d)), wait = FALSE, ignore.stderr = TRUE)
  harnessr:::batch_notes_drop(d)
  expect_false(dir.exists(d))
  expect_silent(harnessr:::batch_notes_drop(NULL))
})

test_that("an interrupt during the clean-up waits for it, and is reported", {
  int <- function() withRestarts({
    signalCondition(structure(class = c("interrupt", "condition"),
                              list(message = "", call = NULL)))
    stop("not resumed")
  }, resume = function() NULL)
  done <- FALSE
  expect_true(harnessr:::hold_interrupts({
    int()
    int()
    done <- TRUE
  }))
  expect_true(done)
  expect_false(harnessr:::hold_interrupts(NULL))
  expect_error(harnessr:::hold_interrupts(stop("mine")), "mine")
})

test_that("a worker that dies is an error of its document, and its batch is counted", {
  bs_skip()
  local_registries()
  bs_model()
  withr::local_envvar(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
  dir <- withr::local_tempdir()
  log <- withr::local_tempfile()
  writeLines(sub("Part 3[.]", "FATAL", bs_text(6)), file.path(dir, "1.txt"))
  writeLines(bs_text(5), file.path(dir, "2.txt"))
  h <- local({
    log <- log
    function(m, p) {
      cat("s\n", file = log, append = TRUE)
      if (any(grepl("FATAL", vapply(m, function(x) x$content, "")))) {
        tools::pskill(Sys.getpid(), tools::SIGKILL)
        Sys.sleep(5)
      }
      "Sales fell."
    }
  })
  tr <- hr_trace()
  # A replacement worker must not leave a socket for the garbage collector.
  sockets <- function() {
    ids <- getAllConnections()
    ids[vapply(ids, function(id) inherits(getConnection(id), "sockconn"), logical(1))]
  }
  before <- sockets()
  res <- quiet(gr_read_many(dir, "What?", gr_recipe(
    "q", segment = list(method = "paragraph", max_tokens = 150), read = bs_read),
    client = hr_backend_client(h, model = "bs-m"), trace = tr))
  expect_length(setdiff(sockets(), before), 0L)
  expect_identical(res$summary$status, c("failed", "ok"))
  sent <- length(readLines(log))
  expect_true(tr$calls >= sent && tr$calls <= sent + 2L)
  expect_gt(res$summary$calls[1], 0L)
  expect_length(list.files(tempdir(), "^hr-batch-"), 0L)
})

test_that("a batch that returns is recorded as before and leaves nothing behind", {
  bs_skip()
  local_registries()
  bs_model()
  withr::local_envvar(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
  chunks <- quiet(gr_segment(gr_ingest(bs_text(5)), list(method = "paragraph", max_tokens = 150)))
  run <- function(parallel) {
    tr <- hr_trace(run_id = "r")
    withr::with_seed(3, {
      quiet(gr_read(chunks, "What?", hr_mock_client("Sales fell."),
                    utils::modifyList(bs_read, list(parallel = parallel)), trace = tr))
      drawn <- stats::runif(1)
    })
    timed <- c("at", "started_utc", "ended_utc", "seconds", "detail")
    list(steps = lapply(tr$steps, function(s) s[setdiff(names(s), timed)]),
         fields = sort(ls(tr)), usd = tr$spent_usd, errors = tr$errors, drawn = drawn)
  }
  expect_identical(run(TRUE), run(FALSE))
  expect_length(list.files(tempdir(), "^hr-batch-"), 0L)
})

test_that("a dropped temperature is warned of once, whether or not the read is parallel", {
  bs_skip()
  local_registries()
  withr::local_envvar(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep))
  chunks <- quiet(gr_segment(gr_ingest(bs_text(5)), list(method = "paragraph", max_tokens = 150)))
  told <- function(model, parallel) {
    n <- 0L
    withCallingHandlers(
      suppressMessages(gr_read(chunks, "What?", hr_backend_client(function(m, p) "Sales fell.",
                                                                  model = model),
                               utils::modifyList(bs_read, list(parallel = parallel,
                                                               temperature = 0.3)))),
      warning = function(w) {
        if (inherits(w, "hr_temperature_dropped")) n <<- n + 1L
        invokeRestart("muffleWarning")
      })
    n
  }
  for (m in c("bs-r1", "bs-r2")) {
    hr_register_model(m, 100000, 5000, 1, 2, reasoning = TRUE, supports_temperature = FALSE)
  }
  expect_identical(c(told("bs-r1", TRUE), told("bs-r1", FALSE)), c(1L, 0L))
  expect_identical(c(told("bs-r2", FALSE), told("bs-r2", TRUE)), c(1L, 0L))
})

# The notes themselves, with no worker: an item run in this process.
bs_item <- function(handler, notes, trace = hr_trace()) {
  client <- hr_backend_client(handler, model = "bs-m")
  item <- harnessr:::worker_item(function(x, trace) {
    hr_call(client, paste("private-prompt", x), max_output = 100, trace = trace)$text
  }, harnessr:::new_hr_ctx(governor = harnessr:::batch_share(trace, 1L), notes = notes),
  NULL)
  item("one")
}

test_that("an item notes the most a request can cost, then what it did, and no text", {
  local_registries()
  bs_model()
  notes <- withr::local_tempdir()
  recovered <- function() {
    tr <- hr_trace(meta = list(recipe = "q"))
    harnessr:::batch_recover(notes, tr)
    tr
  }
  during <- NULL
  out <- bs_item(function(m, p) {
    during <<- recovered()
    "private-reply"
  }, notes)
  expect_identical(out$value, "private-reply")
  expect_false("in_flight" %in% ls(out$trace))
  # While the request is on its way: its prompt and its full output cap.
  expect_identical(during$calls, 1L)
  expect_identical(during$tokens_out, 100L)
  expect_match(during$steps[[1]]$error, "may have been billed")
  # Once it has ended: what it cost.
  after <- recovered()
  expect_identical(after$calls, 1L)
  expect_equal(after$spent_usd, out$trace$spent_usd)
  expect_identical(after$steps[[1]]$tokens, out$trace$steps[[1]]$tokens)
  expect_identical(after$steps[[1]]$started_utc, out$trace$steps[[1]]$started_utc)
  expect_identical(after$steps[[1]]$recipe, "q")
  expect_equal(sum(hr_trace_cost(after)$cost_usd), sum(hr_trace_cost(out$trace)$cost_usd))
  files <- list.files(notes, full.names = TRUE)
  expect_length(files, 1L)
  kept <- paste(utils::capture.output(dput(readRDS(files))), collapse = "\n")
  expect_false(grepl("private", kept, fixed = TRUE))
  # A folder the worker cannot see changes nothing.
  gone <- file.path(notes, "gone")
  expect_identical(bs_item(function(m, p) "ok", gone)$value, "ok")
  expect_false(dir.exists(gone))
  empty <- hr_trace()
  harnessr:::batch_recover(gone, empty)
  harnessr:::batch_recover(NULL, empty)
  expect_identical(empty$calls, 0L)
})

test_that("only an interrupt of this process counts as one", {
  skip_if_not_installed("future")
  cut <- getExportedValue("future", "FutureInterruptError")
  dead <- cut("a worker died")
  attr(dead, "future") <- structure(new.env(), class = "Future")
  expect_true(harnessr:::batch_interrupted(cut("interrupted")))
  expect_false(harnessr:::batch_interrupted(dead))
  expect_false(harnessr:::batch_interrupted(simpleError("other")))
})
