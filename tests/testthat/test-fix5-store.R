# Fixes in the store and the readers of a trace:
# - store_hashed_bytes() (R/core-store-file.R) finds strings by counting bytes;
# - hr_store_scores() (R/core-store-read.R) on a benchmark with factor columns;
# - a step without a reply that has a response id;
# - hr_decisions() and hr_module_indicators() read a field by its exact name.

fx5_store <- function(env = parent.frame()) hr_store(withr::local_tempdir(.local_envir = env))

fx5_run <- function(reply = "ok", ...) {
  tr <- hr_trace(...)
  invisible(hr_call(hr_mock_client(function(m, p) reply), "hi", trace = tr))
  tr
}

# A trace whose first step had `edit` done to it, read back from its file.
fx5_edited <- function(edit, trace = fx5_run()) {
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(trace, path)
  obj <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  obj$steps[[1]] <- edit(obj$steps[[1]])
  writeLines(jsonlite::toJSON(obj, auto_unbox = TRUE, null = "null", digits = NA), path)
  suppressWarnings(hr_trace_read(path))
}

# The reference: one byte at a time, as a JSON reader goes.
fx5_in_string <- function(b) {
  b <- as.integer(b)
  out <- logical(length(b))
  inside <- FALSE
  skip <- FALSE
  for (i in seq_along(b)) {
    if (inside) {
      if (skip) skip <- FALSE
      else if (b[i] == 0x5c) skip <- TRUE
      else if (b[i] == 0x22) inside <- FALSE
    } else if (b[i] == 0x22) {
      inside <- TRUE
    }
    out[i] <- inside
  }
  out
}

test_that("strings are found in JSON text as a byte by byte reading finds them", {
  scan <- harnessr:::json_in_string
  withr::local_seed(41)
  ch <- c("\"", "\\", "a", "{", "}", "[", "]", ",", ":", "\n", "\u00e9")
  word <- function() paste(sample(ch, sample(0:12, 1), TRUE), collapse = "")
  same <- vapply(1:1500, function(i) {
    x <- stats::setNames(list(word(), list(1, word(), TRUE)), c(paste0("k", word()), "b"))
    b <- charToRaw(as.character(jsonlite::toJSON(x, auto_unbox = TRUE)))
    identical(scan(b), fx5_in_string(b))
  }, logical(1))
  expect_true(all(same))
  for (x in c("{}", "{\"a\":\"\"}", "{\"a\":\"\\\\\"}", "{\"a\":\"\\\\\\\"\",\"b\":[\"\\\\\\\\\"]}")) {
    expect_identical(scan(charToRaw(x)), fx5_in_string(charToRaw(x)))
  }
})

test_that("a hash is computed over the same bytes whatever the strings hold", {
  bytes <- function(x) charToRaw(paste0(x, "\n"))
  hashed <- function(x, drop) rawToChar(harnessr:::store_hashed_bytes(bytes(x), drop))
  expect_identical(hashed("{\"a\":\"x,\\\"uid\\\":1}\",\"uid\":\"u\",\"b\":{\"uid\":2}}", "uid"),
                   "{\"a\":\"x,\\\"uid\\\":1}\",\"b\":{\"uid\":2}}")
  expect_identical(hashed("{\"uid\":\"\\\\\",\"b\":\"\"}", "uid"), "{\"b\":\"\"}")
  # Far more escapes than the pattern that was used could match.
  long <- strrep("},\\n", 6e6)
  out <- harnessr:::store_hashed_bytes(bytes(paste0("{\"a\":\"", long, "\",\"uid\":\"u\"}")), "uid")
  expect_identical(out, charToRaw(paste0("{\"a\":\"", long, "\"}")))
})

test_that("numbers are shortened after a string with many escapes, and never inside one", {
  short <- function(x) as.character(harnessr:::shortest_numbers(x))
  expect_identical(short("{\"a\":\"0.10000000000000001\\\\\",\"b\":[0.10000000000000001,-5,null]}"),
                   "{\"a\":\"0.10000000000000001\\\\\",\"b\":[0.1,-5,null]}")
  expect_identical(short("[]"), "[]")
  long <- paste0("{\"a\":\"", strrep("},\\n", 6e6), "\",\"b\":")
  expect_identical(expect_no_warning(short(paste0(long, "0.10000000000000001}"))),
                   paste0(long, "0.1}"))
})

test_that("runs with quotes, backslashes and other letters are read back as they were", {
  st <- fx5_store()
  for (reply in c("plain", "a\\", "a\\\\\"},{\"uid\":\"x\",", "\u00e9\n\"", "\"")) {
    uid <- hr_store_put(st, fx5_run(reply))
    expect_identical(hr_store_get(st, uid)$steps[[1]]$response, reply)
  }
})

test_that("factor columns of score rows keep their labels", {
  local_registries()
  ref <- hr_reference(items = list(q1 = "France", q2 = "Peru"), labels = c("Paris", "Lima"),
                      cluster = c("a", "b"), split = "test")
  ask <- hr_arm("ask", function(item, ctx) ctx$call(item)$text)
  bench <- suppressMessages(suppressWarnings(
    hr_benchmark(ask, ref, runs = 2, client = hr_mock_client(function(m, p) "Paris"))))
  scores <- function(b) {
    st <- fx5_store()
    hr_store_put(st, b)
    out <- hr_store_scores(st, reportable_only = FALSE)
    out[setdiff(names(out), "bench_uid")]
  }
  plain <- scores(bench)
  expect_identical(plain$arm, rep("ask", 4))
  made <- bench
  for (col in c("arm", "cluster", "outcome", "split")) made[[col]] <- factor(made[[col]])
  made$outcome[2] <- NA
  got <- expect_no_warning(scores(made))
  want <- plain
  want$outcome[2] <- NA
  expect_identical(got, want)
  # The rows of two benchmarks bound together, one with factors.
  st <- fx5_store()
  hr_store_put(st, made)
  hr_store_put(st, bench)
  both <- expect_no_warning(hr_store_scores(st, reportable_only = FALSE))
  expect_identical(both$arm, rep("ask", 8))
  expect_identical(sort(both$cluster), rep(c("a", "b"), each = 4))
})

test_that("a response id is not shown as the reply of a step without one", {
  tr <- fx5_edited(function(s) {
    s$response <- NULL
    s$response_id <- "resp_77"
    s
  })
  st <- fx5_store()
  uid <- hr_store_put(st, tr)
  row <- hr_store_steps(st, uid)
  expect_identical(row$response, NA_character_)
  expect_identical(row$response_id, "resp_77")
  expect_identical(as.data.frame(tr)$reply, NA_character_)
  out <- withr::local_tempfile(fileext = ".html")
  suppressWarnings(hr_trace_html(tr, out, text = "collapsed"))
  page <- paste(readLines(out, warn = FALSE), collapse = "\n")
  expect_match(page, "No reply recorded.", fixed = TRUE)
  expect_false(grepl("<pre>resp_77</pre>", page, fixed = TRUE))
  # A step with a reply is read as before.
  whole <- fx5_run("the reply")
  expect_identical(as.data.frame(whole)$reply, "the reply")
  expect_identical(hr_store_steps(st, hr_store_put(st, whole))$response, "the reply")
})

test_that("a decision takes only fields with the exact name", {
  tr <- hr_trace()
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "stopped", reason_code = "E17",
                 actor_id = "x9")
  d <- hr_decisions(tr)
  expect_identical(d$reason, "the repeat guard fired")
  expect_identical(d$actor, "harness")
  tr <- hr_trace()
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "stopped", reason = "three alike",
                 actor = "user", config_key = "k")
  d <- hr_decisions(tr)
  expect_identical(c(d$reason, d$actor, d$config_key), c("three alike", "user", "k"))
})

test_that("an edited step's attempts are not its time and `events` is not `event`", {
  tr <- hr_trace()
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "stopped")
  timed <- hr_decisions(tr)
  expect_false(is.na(timed$at))
  tr$steps[[1]]$at <- NULL
  tr$steps[[1]]$attempts <- 3L
  expect_identical(hr_decisions(tr)$at, NA_character_)
  tr$steps[[1]]$detail$events <- tr$steps[[1]]$detail$event
  tr$steps[[1]]$detail$event <- NULL
  expect_identical(nrow(hr_decisions(tr)), 0L)
  expect_true(all(hr_module_indicators(tr)$fires == 0L))
})

test_that("two filters on one column are refused, not half used", {
  s <- hr_store(withr::local_tempdir())
  for (n in c("a", "b")) hr_store_put(s, hr_trace(), name = n)
  expect_error(hr_store_runs(s, name = "a", name = "b"), "`name`", class = "gr_bad_setting")
  expect_error(hr_store_runs(s, tags = "a", tags = "b"), "`tags`", class = "gr_bad_setting")
  expect_setequal(hr_store_runs(s, name = c("a", "b"))$name, c("a", "b"))
})
