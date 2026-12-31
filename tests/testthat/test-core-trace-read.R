# test-core-trace-read.R: hr_trace_read(), the read-only guard on a trace
# read back, and the atomic hr_trace_save() that writes utc_offset.

# A run with two model calls, an embeddings request, an absorbed child trace,
# a signal and a local step, recorded under a governor at registered prices.
tr_run <- function(env = parent.frame()) {
  local_registries(env)
  hr_register_model("tr-chat", context_window = 128000L, max_output = 4096L,
                    input_usd = 2.5, output_usd = 10)
  hr_register_model("tr-embed", context_window = 8192L, max_output = 1L,
                    input_usd = 0.02, output_usd = 0)
  cl <- hr_backend_client(function(m, p) paste("reply to", m[[length(m)]]$content),
                          embed = function(texts, params) {
                            matrix(seq_len(length(texts) * 3L), nrow = length(texts))
                          })
  tr <- hr_trace(governor = hr_governor(max_calls = 20, allowed_models = c("tr-chat", "tr-embed")))
  hr_call(cl, "What was revenue?", model = "tr-chat", trace = tr)
  hr_embed(cl, c("alpha beta", "gamma delta"), model = "tr-embed", trace = tr)
  child <- hr_trace()
  hr_call(cl, "And costs?", model = "tr-chat", trace = child)
  harnessr:::trace_absorb(tr, child)
  hr_signal("confidence", 0.8, trace = tr)
  harnessr:::trace_note(tr, "local.step", list(n = 1L))
  list(cl = cl, tr = tr)
}

tr_saved <- function(tr) {
  f <- withr::local_tempfile(fileext = ".json", .local_envir = parent.frame())
  hr_trace_save(tr, f)
  f
}

# What a write must leave alone: the trace's content and its fields.
tr_snap <- function(y) {
  list(json = as.character(as_json(y)), fields = sort(ls(y, all.names = TRUE)),
       governor = y$governor)
}

test_that("hr_trace_save() writes utc_offset, which as_json() leaves out", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  j <- jsonlite::read_json(f)
  expect_equal(j$utc_offset, run$tr$utc_offset)
  expect_null(jsonlite::parse_json(as_json(run$tr))$utc_offset)
})

test_that("hr_trace_save() writes through a temporary file and a rename", {
  run <- tr_run()
  f <- withr::local_tempfile(fileext = ".json")
  writeLines("old content", f)
  # The temporary name is taken: the write fails, and the file is untouched.
  tmp <- paste0(f, ".tmp-", Sys.getpid())
  dir.create(tmp)
  withr::defer(unlink(tmp, recursive = TRUE))
  expect_error(hr_trace_save(run$tr, f), class = "hr_trace_unsaved")
  expect_identical(readLines(f), "old content")
  unlink(tmp, recursive = TRUE)
  hr_trace_save(run$tr, f)
  expect_true(jsonlite::validate(paste(readLines(f), collapse = "\n")))
  expect_length(list.files(dirname(f), pattern = paste0("^", basename(f), "\\.tmp-")), 0L)
})

test_that("hr_trace_save() keeps the permissions of the file it replaces", {
  skip_on_os("windows")
  old_umask <- Sys.umask("022")
  withr::defer(Sys.umask(old_umask))
  run <- tr_run()
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(run$tr, f)
  Sys.chmod(f, "600", use_umask = FALSE)
  hr_trace_save(run$tr, f)
  expect_identical(format(file.mode(f)), "600")
})

test_that("hr_trace_save() writes through a symbolic link and keeps it", {
  skip_on_os("windows")
  run <- tr_run()
  d <- withr::local_tempdir()
  real <- file.path(d, "real.json")
  writeLines("x", real)
  link <- file.path(d, "latest.json")
  # A relative link, as `ln -s real.json latest.json` makes.
  withr::with_dir(d, file.symlink("real.json", "latest.json"))
  hr_trace_save(run$tr, link)
  expect_identical(Sys.readlink(link), "real.json")
  expect_identical(jsonlite::read_json(real)$run_id, run$tr$run_id)
  expect_setequal(list.files(d), c("real.json", "latest.json"))
})

test_that("a failed save gives the reason, and an interrupt leaves no temporary file", {
  run <- tr_run()
  d <- withr::local_tempdir()
  afile <- file.path(d, "afile")
  writeLines("x", afile)
  # The parent of the path is a file, so the system cannot open it.
  e <- expect_error(hr_trace_save(run$tr, file.path(afile, "t.json")),
                    class = "hr_trace_unsaved")
  expect_match(conditionMessage(e), "cannot open file", fixed = TRUE)
  expect_s3_class(e$parent, "condition")

  f <- file.path(d, "t.json")
  writeLines("old", f)
  local_mocked_bindings(write_lines_raw = function(text, path) {
    writeLines("half", path)
    stop(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
  })
  got <- tryCatch(hr_trace_save(run$tr, f), interrupt = function(i) "interrupted")
  expect_identical(got, "interrupted")
  expect_identical(readLines(f), "old")
  expect_setequal(list.files(d), c("afile", "t.json"))
})

test_that("a saved run reads back with the same summary, cost and rows", {
  tr <- tr_run()$tr
  f <- tr_saved(tr)
  y <- hr_trace_read(f)
  expect_s3_class(y, c("hr_trace_saved", "gr_trace"), exact = TRUE)
  a <- hr_trace_summary(tr)
  b <- hr_trace_summary(y)
  same <- c("run_id", "calls", "cached", "steps", "tokens_in", "tokens_out", "errors",
            "embed_calls", "embed_tokens", "tokens_reasoning", "tokens_cached_in",
            "usage_estimated")
  expect_identical(b[same], a[same])
  expect_identical(b$embed_calls, 1L)
  expect_gt(b$embed_tokens, 0L)
  for (col in c("elapsed_s", "request_s", "local_s", "overhead_s")) {
    expect_lte(abs(b[[col]] - a[[col]]), 0.01 + 1e-9)
  }
  expect_identical(hr_trace_cost(y), hr_trace_cost(tr))
  expect_identical(as.data.frame(y)$usd, as.data.frame(tr)$usd)
  expect_true(all(is.finite(as.data.frame(y)$usd)))
  expect_identical(as.data.frame(y), as.data.frame(tr))
  expect_identical(hr_signals(y), hr_signals(tr))
  expect_identical(y$started, as.POSIXct(format(tr$started, "%Y-%m-%d %H:%M:%OS3", tz = "UTC"),
                                         tz = "UTC"))
  expect_identical(y$utc_offset, tr$utc_offset)
  expect_identical(y$tz, "saved")
  expect_identical(y$source, basename(f))
  expect_identical(y$legacy_version, tr$meta$readgpt)
  expect_identical(y$params_kind, "sent")
  expect_identical(y$usage_provenance, "recorded")
  expect_identical(y$masked_at_save, NA_integer_)
})

test_that("the governor is read back as an hr_governor and saved again", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  y <- hr_trace_read(f)
  expect_s3_class(y$governor, "hr_governor")
  expect_identical(y$governor$max_calls, 20L)
  expect_identical(y$governor$allowed_models, c("tr-chat", "tr-embed"))
  expect_null(y$governor$max_tokens_total)
  f2 <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(y, f2)
  expect_identical(jsonlite::read_json(f2)$governor, jsonlite::read_json(f)$governor)
})

test_that("printing and JSON agree on the saved start time", {
  j <- jsonlite::read_json(tr_saved(hr_trace()))
  stamp <- "2025-12-02T00:18:09.942Z"
  j$started <- stamp
  y <- hr_trace_read(j)
  expect_true(any(grepl(stamp, capture.output(print(y)), fixed = TRUE)))
  expect_identical(jsonlite::parse_json(as_json(y))$started, stamp)
  y$started <- as.POSIXct("2026-12-17 02:03:04", tz = "UTC")
  expect_identical(jsonlite::read_json(tr_saved(y))$started, "2026-12-17T02:03:04.000Z")

  j$started <- paste0(stamp, " trailing text")
  y <- hr_trace_read(j)
  expect_false(any(grepl("trailing text", capture.output(print(y)), fixed = TRUE)))
  expect_false(grepl("trailing text", as_json(y), fixed = TRUE))
  for (bad in list(NULL, "unreadable")) {
    j$started <- bad
    y <- hr_trace_read(j)
    expect_true(is.na(y$started))
    expect_null(jsonlite::read_json(tr_saved(y))$started)
  }
})

test_that("a read-then-save round trip keeps `started` byte-identical", {
  # Stamps whose millisecond reads back as a double just below it, which a
  # second save used to truncate to the millisecond before.
  stamps <- c("2025-12-02T00:18:09.942Z", "2026-01-15T12:34:56.123Z",
              "2026-03-01T23:59:59.999Z", "2026-07-04T08:00:00.001Z")
  j <- jsonlite::read_json(tr_saved(hr_trace()))
  for (s in stamps) {
    j$started <- s
    f2 <- withr::local_tempfile(fileext = ".json")
    hr_trace_save(hr_trace_read(j), f2)
    expect_identical(jsonlite::read_json(f2)$started, s)
    f3 <- withr::local_tempfile(fileext = ".json")
    hr_trace_save(hr_trace_read(f2), f3)
    expect_identical(jsonlite::read_json(f3)$started, s)
  }
  # Live traces, read back and saved again, any number of times.
  for (i in 1:50) {
    f <- tr_saved(hr_trace())
    f2 <- withr::local_tempfile(fileext = ".json")
    hr_trace_save(hr_trace_read(f), f2)
    expect_identical(jsonlite::read_json(f2)$started, jsonlite::read_json(f)$started)
  }
  # A `started` changed after the read is written as the new time.
  j$started <- "2026-07-04T08:00:00.001Z"
  y <- hr_trace_read(j)
  y$started <- y$started + 60
  f4 <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(y, f4)
  expect_match(jsonlite::read_json(f4)$started, "^2026-07-04T08:01:00\\.00[01]Z$")
})

test_that("the summary's counters win over the steps, which are the fallback", {
  run <- tr_run()
  j <- jsonlite::read_json(tr_saved(run$tr))
  j$summary$calls <- 99L
  j$summary$tokens_in <- 1234L
  y <- hr_trace_read(j)
  expect_identical(y$calls, 99L)
  expect_identical(y$tokens_in, 1234L)
  j$summary <- NULL
  z <- hr_trace_read(j)
  expect_identical(z$calls, run$tr$calls)
  expect_identical(z$cached, run$tr$cached)
  expect_identical(z$tokens_in, run$tr$tokens_in)
  expect_identical(z$tokens_out, run$tr$tokens_out)
  expect_identical(z$embed_tokens, run$tr$embed_tokens)
})

test_that("a local-only trace without utc_offset shows its documented difference", {
  tr <- hr_trace()
  tr$started <- tr$started - 5
  harnessr:::trace_note(tr, "local.step")
  live <- hr_trace_summary(tr)
  expect_gt(live$elapsed_s, 4)
  f <- tr_saved(tr)
  # Saved now, the offset places the local step.
  expect_lte(abs(hr_trace_summary(hr_trace_read(f))$elapsed_s - live$elapsed_s), 0.01 + 1e-9)
  # Without the field, as in a file saved before it existed, it cannot.
  j <- jsonlite::read_json(f)
  j$utc_offset <- NULL
  j$steps[[1]]$ended_utc <- NULL
  y <- hr_trace_read(j)
  expect_identical(y$tz, "unknown")
  s <- hr_trace_summary(y)
  expect_identical(s$elapsed_s, s$request_s + s$local_s)
  expect_gt(abs(s$elapsed_s - live$elapsed_s), 4)
})

test_that("the 0.6.0 recording loads with its version, NA fields and tags", {
  f <- test_path("fixtures", "legacy-0.6.0", "recording.json")
  y <- hr_trace_read(f)
  expect_identical(y$legacy_version, "0.6.0.9000")
  expect_identical(y$source, "recording.json")
  expect_identical(y$utc_offset, NA_real_)
  expect_identical(y$masked_at_save, NA_integer_)
  expect_null(y$governor)
  expect_identical(y$refusals, list())
  expect_identical(y$tz, "inferred")
  expect_identical(y$usage_provenance, "recorded")
  expect_identical(y$params_kind, "sent")
  expect_identical(y$calls, 6L)
  expect_identical(hr_trace_summary(y)$tokens_out, 101L)
  expect_s3_class(as.data.frame(y), "data.frame")
})

test_that("trimmed copies of a saved trace load, tagged where fields are missing", {
  run <- tr_run()
  j <- jsonlite::read_json(tr_saved(run$tr))
  for (f in c("summary", "refusals", "governor", "utc_offset", "masked")) j[[f]] <- NULL
  j$steps <- lapply(j$steps, function(s) {
    for (f in c("served_model", "params_sent", "started_utc", "ended_utc")) s[[f]] <- NULL
    s$tokens$provenance <- NULL
    s$params$effort <- NULL
    s
  })
  y <- hr_trace_read(j)
  expect_null(y$governor)
  expect_identical(y$refusals, list())
  expect_identical(y$usage_provenance, "unknown_legacy")
  expect_identical(y$params_kind, "requested")
  expect_identical(y$tz, "unknown")
  expect_identical(y$calls, run$tr$calls)
  expect_s3_class(as.data.frame(y), "data.frame")
  expect_s3_class(hr_trace_summary(y), "data.frame")
  expect_output(print(y), "gr_trace")
  j$meta <- NULL
  expect_identical(hr_trace_read(j)$legacy_version, NA_character_)
  j$meta <- list(harnessr = "9.9.9", readgpt = "0.6.0")
  expect_identical(hr_trace_read(j)$legacy_version, "9.9.9")
})

test_that("refusals survive the round trip", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "ok")
  tr <- hr_trace(governor = hr_governor(max_calls = 1))
  hr_call(cl, "one", trace = tr)
  expect_false(hr_call(cl, "two", trace = tr)$ok)
  y <- hr_trace_read(tr_saved(tr))
  expect_length(y$refusals, 1L)
  expect_identical(y$refusals[[1]]$limit, "calls")
  expect_true(y$budget_stop)
  expect_identical(y$stop_reason, "calls")
})

test_that("bad input fails with the reader's classes", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  expect_error(hr_trace_read(file.path(tempdir(), "no-such-trace.json")),
               class = "gr_file_not_found")
  expect_error(hr_trace_read(jsonlite::fromJSON(f)), class = "gr_replay_unreadable")
  expect_error(hr_trace_read(list(steps = list(), f = function() 1)),
               class = "gr_replay_unreadable")
  expect_error(hr_trace_read(list(steps = list(), meta = new.env())),
               class = "gr_replay_unreadable")
  j <- jsonlite::read_json(f)
  j$spent_usd <- "a lot"
  expect_error(hr_trace_read(j), "spent_usd", class = "gr_replay_unreadable")
  j <- jsonlite::read_json(f)
  j$governor$max_calls <- "ten"
  expect_error(hr_trace_read(j), "governor\\$max_calls", class = "gr_replay_unreadable")
  j <- jsonlite::read_json(f)
  j$hr_schema_version <- 1L
  expect_error(hr_trace_read(j), class = "hr_file_newer")
})

test_that("malformed steps, errors and refusals fail with gr_replay_unreadable", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  j <- jsonlite::read_json(f)
  bad <- function(j, field) {
    expect_error(hr_trace_read(j), field, class = "gr_replay_unreadable")
    g <- withr::local_tempfile(fileext = ".json")
    jsonlite::write_json(j, g, auto_unbox = TRUE, null = "null", digits = NA)
    expect_error(hr_trace_read(g), field, class = "gr_replay_unreadable")
  }
  k <- j
  k$steps <- list(1, 2)
  bad(k, "steps\\[\\[1\\]\\]")
  k <- j
  k$steps[[2]] <- "a step"
  bad(k, "steps\\[\\[2\\]\\]")
  k <- j
  k$errors <- list(1)
  bad(k, "errors\\[\\[1\\]\\]")
  k <- j
  k$refusals <- list(list(limit = "calls"), "refused")
  bad(k, "refusals\\[\\[2\\]\\]")
  # The summary holds every counter, and the steps were still read for them.
  k <- j
  expect_false(is.null(k$summary$tokens_in))
  k$steps[[1]]$tokens <- "lots"
  bad(k, "steps\\[\\[1\\]\\]\\$tokens")
})

test_that("token counts summed from the steps are whole past the integer range", {
  run <- tr_run()
  j <- jsonlite::read_json(tr_saved(run$tr))
  j$summary <- NULL
  chat <- which(vapply(j$steps, function(st) {
    is.list(st$tokens) && !identical(st$kind, "embedding") && !identical(st$kind, "local")
  }, logical(1)))
  expect_gte(length(chat), 2L)
  for (i in chat) j$steps[[i]]$tokens$input <- 2e9
  expect_no_warning(y <- hr_trace_read(j))
  expect_identical(y$tokens_in, 2e9 * length(chat))
})

test_that("a summary count above the integer range falls back to the steps", {
  run <- tr_run()
  j <- jsonlite::read_json(tr_saved(run$tr))
  calls <- hr_trace_read(j)$calls
  k <- j
  k$summary <- NULL
  from_steps <- hr_trace_read(k)$calls
  j$summary$calls <- 1e12
  expect_no_warning(y <- hr_trace_read(j))
  expect_identical(y$calls, from_steps)
  expect_false(is.na(y$calls))
  j$summary$calls <- .Machine$integer.max
  expect_identical(hr_trace_read(j)$calls, .Machine$integer.max)
  j$masked <- 1e12
  expect_error(hr_trace_read(j), "masked", class = "gr_replay_unreadable")
})

test_that("text, parsed lists, answers and traces are read too", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  txt <- paste(readLines(f), collapse = "\n")
  expect_identical(hr_trace_read(txt)$source, "<text>")
  expect_identical(hr_trace_read(jsonlite::read_json(f))$source, "<object>")
  expect_identical(hr_trace_read(run$tr)$calls, run$tr$calls)
  expect_identical(hr_trace_read(list(answer = "x", trace = run$tr))$run_id, run$tr$run_id)
})

test_that("a replay of a trace read back replays strictly", {
  run <- tr_run()
  rp <- hr_replay_client(hr_trace_read(tr_saved(run$tr)))
  expect_identical(hr_call(rp, "What was revenue?", model = "tr-chat")$text,
                   "reply to What was revenue?")
  expect_identical(rp$stats()$misses, 0L)
  expect_error(hr_call(rp, "Never asked", model = "tr-chat"), class = "gr_replay_miss")
})

test_that("a trace read back saves again under its run_id", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  y <- hr_trace_read(f)
  f2 <- withr::local_tempfile(fileext = ".json")
  expect_identical(hr_trace_save(y, f2), f2)
  a <- jsonlite::read_json(f)
  b <- jsonlite::read_json(f2)
  expect_identical(b$run_id, run$tr$run_id)
  expect_identical(b$steps, a$steps)
  expect_identical(b$utc_offset, a$utc_offset)
  expect_identical(b$summary$calls, a$summary$calls)
})

test_that("every write to a trace read back fails and leaves it unchanged", {
  run <- tr_run()
  # A client that counts what reaches it: the entry points refuse before
  # they send, so the count stays at 0 through every refusal below.
  sent <- 0L
  cl <- hr_backend_client(function(m, p) {
    sent <<- sent + 1L
    "ok"
  }, embed = function(texts, params) {
    sent <<- sent + 1L
    matrix(1, nrow = length(texts), ncol = 3L)
  })
  y <- hr_trace_read(tr_saved(run$tr))
  before <- tr_snap(y)
  ro <- function(expr) {
    expect_error(expr, class = "gr_trace_readonly")
    expect_identical(sent, 0L)
  }
  ro(harnessr:::trace_note(y, "x"))
  ro(harnessr:::trace_push_steps(y, list(list(step = 99L, label = "x"))))
  ro(harnessr:::trace_record(y, "x", list(), gr_result(TRUE, text = "x", model = "tr-chat")))
  ro(harnessr:::model_call(cl, "more", model = "tr-chat", trace = y))
  ro(hr_call(cl, "more", model = "tr-chat", trace = y))
  ro(hr_effort_event(y, "disagreement"))
  ro(harnessr:::trace_absorb(y, hr_trace()))
  ro(harnessr:::trace_mark_recovered(y, 1L))
  ro(harnessr:::trace_stamp(y, 1L, source = "elsewhere.txt"))
  ro(harnessr:::trace_inherit_draw(y, hr_trace()))
  cnd <- structure(class = c("gr_budget_refusal", "condition"),
                   list(message = "refused", call = NULL, limit = "calls", label = "call",
                        model = "tr-chat", worst_usd = 0))
  ro(harnessr:::governor_refuse(y, cnd))
  ro(harnessr:::effort_state(y))
  ro(harnessr:::bench_ctx(cl, y, 1L, "item-1", list(name = "arm", params = list())))
  ro(hr_embed(cl, "more text", model = "tr-embed", trace = y))
  ro(hr_signal("more", 1, trace = y))
  ro(gr_lapply(1:2, function(i, trace) {
    sent <<- sent + 1L
    i
  }, trace = y))
  ro(hr_judge(c("a", "b"), cl, mode = "select", rubric = "Pick the better one.", trace = y))
  expect_identical(tr_snap(y), before)
})

test_that("hr_conversation() refuses a trace read back before setting its governor", {
  local_registries()
  sent <- 0L
  cl <- hr_mock_client(function(m, p) {
    sent <<- sent + 1L
    "ok"
  })
  tr <- hr_trace()
  hr_call(cl, "one", trace = tr)
  sent <- 0L
  y <- hr_trace_read(tr_saved(tr))
  expect_null(y$governor)
  before <- tr_snap(y)
  expect_error(hr_conversation(cl, trace = y, governor = hr_governor(max_calls = 3)),
               class = "gr_trace_readonly")
  expect_identical(sent, 0L)
  expect_null(y$governor)
  expect_identical(tr_snap(y), before)
})

test_that("the budget stops refuse a trace read back that is over its limits", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "ok")
  tr <- hr_trace(governor = hr_governor(max_calls = 1))
  hr_call(cl, "one", trace = tr)
  j <- jsonlite::read_json(tr_saved(tr))
  y <- hr_trace_read(j)
  before <- tr_snap(y)
  # trace_can_call() at a budget stop.
  expect_error(harnessr:::trace_can_call(y), class = "gr_trace_readonly")
  expect_identical(tr_snap(y), before)
  # The parallel batch's stop, for a run past its call limit.
  j$summary$calls <- 5L
  z <- hr_trace_read(j)
  before <- tr_snap(z)
  expect_error(harnessr:::batch_collect(list(), z, list()), class = "gr_trace_readonly")
  expect_identical(tr_snap(z), before)
  expect_false(z$budget_stop)
})

test_that("reading functions still work on a trace read back", {
  run <- tr_run()
  y <- hr_trace_read(tr_saved(run$tr))
  expect_s3_class(hr_effort_log(y), "data.frame")
  expect_true(harnessr:::trace_can_call(hr_trace_read(tr_saved(hr_trace()))))
  expect_output(print(y), "gr_trace")
})

test_that("an escalation policy's state is saved and read back, so the effort log is kept", {
  cl <- hr_mock_client(function(m, p) {
    if (grepl("draft", m[[1]]$content)) return(gr_result(TRUE, "cut", finish_reason = "length"))
    if (identical(p$effort, "low")) "no" else "yes"
  })
  pol <- hr_effort_escalate(replies = c(unclear = "Not sure"))
  tr <- hr_trace()
  hr_call(cl, "draft one", model = "gpt-5.6-luna", trace = tr, label = "task.draft", effort = pol)
  hr_call(cl, "final one", model = "gpt-5.6-luna", trace = tr, label = "task.final", effort = pol)
  log <- hr_effort_log(tr)
  expect_identical(nrow(log), 1L)
  f <- tr_saved(tr)
  saved <- jsonlite::read_json(f)
  expect_identical(saved$effort_state$raised_for, list("truncated"))
  expect_identical(saved$effort_state$replies, list(unclear = "Not sure"))
  y <- hr_trace_read(f)
  expect_identical(hr_effort_log(y), log)
  st <- get("effort_state", envir = tr)
  back <- get("effort_state", envir = y)
  expect_identical(mget(sort(ls(back)), envir = back), mget(sort(ls(st)), envir = st))
  # Saved again from the trace read back, the field is the same.
  expect_identical(jsonlite::read_json(tr_saved(y))$effort_state, saved$effort_state)

  # A trace no policy ran on writes no field, as before.
  plain <- hr_trace()
  hr_call(cl, "final two", trace = plain)
  expect_null(jsonlite::read_json(tr_saved(plain))$effort_state)
  expect_identical(nrow(hr_effort_log(hr_trace_read(tr_saved(plain)))), 0L)

  # A field of the wrong type is refused, naming it.
  j <- saved
  j$effort_state$raised_for <- "truncated"
  expect_error(hr_trace_read(as.character(jsonlite::toJSON(j, auto_unbox = TRUE, null = "null"))),
               "effort_state\\$raised_for", class = "gr_replay_unreadable")
  j <- saved
  j$effort_state$log[[1]]$calls <- "two"
  expect_error(hr_trace_read(as.character(jsonlite::toJSON(j, auto_unbox = TRUE, null = "null"))),
               "effort_state\\$log\\[\\[1\\]\\]\\$calls", class = "gr_replay_unreadable")
})

test_that("a token total past the integer range is read back, listed and reported whole", {
  usage <- list(input = 2e9, output = 1L)
  cl <- hr_mock_client(function(m, p) gr_result(TRUE, "ok", usage = usage))
  tr <- hr_trace()
  for (i in 1:2) suppressWarnings(hr_call(cl, "x", trace = tr))
  expect_identical(tr$tokens_in, 4e9)
  y <- expect_no_warning(hr_trace_read(tr_saved(tr)))
  expect_identical(y$tokens_in, 4e9)
  expect_identical(y$tokens_out, 2L)
  expect_identical(hr_trace_summary(y)$tokens_in, 4e9)
  # A total that is no whole number, or below 0, is counted from the steps.
  for (bad in list(1.5, -1, "many")) {
    j <- jsonlite::read_json(tr_saved(tr))
    j$summary$tokens_in <- bad
    expect_identical(hr_trace_read(j)$tokens_in, 4e9)
  }
  # In a store's table of runs, beside a run of ordinary size.
  dir <- withr::local_tempdir()
  st <- hr_store(file.path(dir, "s"))
  hr_store_put(st, tr)
  small <- hr_trace()
  hr_call(hr_mock_client("ok"), "x", trace = small)
  hr_store_put(st, small)
  runs <- expect_no_warning(hr_store_runs(st))
  expect_setequal(runs$tokens_in, c(4e9, small$tokens_in))
  expect_true(is.integer(runs$tokens_out))
  # In the tables of a report and of a corpus.
  page <- withr::local_tempfile(fileext = ".html")
  suppressWarnings(hr_trace_html(list(tr, small), page))
  html <- paste(readLines(page, warn = FALSE), collapse = "\n")
  runs_table <- sub("<h2.*", "", sub(".*<h2>Runs</h2>", "", html))
  expect_match(runs_table, "4000000000", fixed = TRUE)
  row <- expect_no_warning(harnessr:::corpus_row("d", "ok", trace = tr))
  expect_identical(row$tokens_in, 4e9)
  expect_identical(harnessr:::corpus_row("d", "ok", trace = small)$tokens_in, small$tokens_in)
  cost <- suppressMessages(expect_no_warning(harnessr:::audit_cost(screening = list(trace = tr))))
  expect_match(paste(cost, collapse = "\n"), "4000000000", fixed = TRUE)
})

test_that("a benchmark run's token total past the integer range is kept", {
  usage <- list(input = 2e9, output = 1L)
  cl <- hr_mock_client(function(m, p) gr_result(TRUE, "yes", usage = usage))
  arm <- hr_arm("two", function(item, ctx) {
    ctx$call("first")
    ctx$call("second")$text
  })
  ref <- hr_reference(items = list(a = "x"), labels = "yes", cluster = "c", split = "test")
  b <- suppressWarnings(hr_benchmark(list(arm), ref, runs = 1, client = cl,
                                     governor = hr_governor(max_tokens_total = Inf, max_cost_usd = Inf)))
  expect_equal(as.data.frame(b)$tokens_in, 4e9)
})

test_that("a save over a private file never holds the text in a readable one", {
  run <- tr_run()
  d <- withr::local_tempdir()
  f <- file.path(d, "t.json")
  writeLines("old", f)
  Sys.chmod(f, "600", use_umask = FALSE)
  # What a killed session left under the temporary name is written over.
  stale <- paste0(f, ".tmp-", Sys.getpid())
  writeLines("stale", stale)
  Sys.chmod(stale, "444", use_umask = FALSE)
  open <- NULL
  local_mocked_bindings(write_lines_raw = function(text, path) {
    open <<- c(open, file.mode(path))
    writeLines(text, path, useBytes = TRUE)
    open <<- c(open, file.mode(path))
  })
  hr_trace_save(run$tr, f)
  # Windows has no modes for a group and others.
  if (.Platform$OS.type != "windows") {
    expect_identical(format(as.octmode(open)), c("600", "600"))
    expect_identical(format(file.mode(f)), "600")
  }
  expect_identical(hr_trace_read(f)$run_id, run$tr$run_id)
  expect_identical(list.files(d), "t.json")
  # A file that cannot be written to is still replaced, and keeps its mode.
  # Windows replaces no read-only file.
  if (.Platform$OS.type != "windows") {
    Sys.chmod(f, "444", use_umask = FALSE)
    hr_trace_save(run$tr, f)
    expect_identical(format(file.mode(f)), "444")
    expect_identical(list.files(d), "t.json")
    Sys.chmod(f, "644", use_umask = FALSE)
  }
})

test_that("a masked trace saved again keeps the count of what was masked", {
  local_registries()
  key <- paste0("sk-", strrep("a1B2", 8))
  tr <- hr_trace()
  hr_call(hr_mock_client(paste("the key is", key)), "hi", trace = tr)
  f <- withr::local_tempfile(fileext = ".json")
  hr_options(mask_secrets = TRUE)
  hr_trace_save(tr, f)
  n <- hr_trace_read(f)$masked_at_save
  expect_gt(n, 0L)
  again <- function(trace) {
    g <- withr::local_tempfile(fileext = ".json")
    hr_trace_save(trace, g)
    hr_trace_read(g)$masked_at_save
  }
  expect_identical(again(hr_trace_read(f)), n)
  hr_options(mask_secrets = FALSE)
  expect_identical(again(hr_trace_read(f)), n)
  # A file saved without masking says nothing, and one masked later starts at 0.
  plain <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, plain)
  expect_identical(hr_trace_read(plain)$masked_at_save, NA_integer_)
  expect_identical(again(hr_trace_read(plain)), NA_integer_)
  hr_options(mask_secrets = TRUE)
  expect_identical(again(hr_trace_read(plain)), n)
})

test_that("the package's code loads in a C locale without a warning, and a trace keeps its text there", {
  skip_on_os("windows")
  text <- "caf\u00e9 \u2265 5"
  tr <- hr_trace(meta = list(asked = text))
  hr_call(hr_mock_client(function(m, p) text), text, trace = tr)
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  # With the mark an editor may put first.
  bytes <- readBin(f, "raw", file.size(f))
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), bytes), f)
  code <- withr::local_tempfile(fileext = ".R")
  writeLines(c("a <- commandArgs(TRUE)", "said <- character()",
               "withCallingHandlers({",
               "  ns <- suppressPackageStartupMessages(asNamespace('harnessr'))",
               "  tr <- ns$hr_trace_read(a[1])",
               "  for (n in ls(ns, all.names = TRUE)) if (!bindingIsActive(n, ns)) get(n, envir = ns)",
               "}, warning = function(w) { said <<- c(said, conditionMessage(w)); invokeRestart('muffleWarning') })",
               "cat(paste(utf8ToInt(enc2utf8(tr$meta$asked)), collapse = ' '), '\\n')",
               "cat(length(grep('native encoding', said)), '\\n')"), code)
  out <- withr::with_envvar(c(LC_ALL = "C", R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep)),
                            system2(file.path(R.home("bin"), "Rscript"), shQuote(c(code, f)), stdout = TRUE,
                                    stderr = FALSE))
  expect_identical(trimws(utils::tail(out, 2)), c(paste(utf8ToInt(text), collapse = " "), "0"))
})
