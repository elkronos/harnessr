# test-core-store.R: the run store. Files, uids and hashes; runs, benchmarks
# and records put and read back; the two sides; masking and replay; the
# writer guard; several writers at once; and the readers' column types.

store_tmp <- function(holds = "runs", mask = FALSE, env = parent.frame()) {
  dir <- withr::local_tempdir("store", .local_envir = env)
  hr_store(file.path(dir, "s"), holds = holds, mask = mask)
}

store_answer <- function(m, p) {
  sprintf("Reply to: %s", messages_text(m))
}

messages_text <- function(m) paste(vapply(m, function(x) x$content, character(1)), collapse = " | ")

store_run <- function(prompts = c("What was revenue?", "And costs?"), cl = NULL) {
  cl <- cl %||% hr_mock_client(store_answer)
  tr <- hr_trace()
  for (q in prompts) invisible(hr_call(cl, q, trace = tr))
  tr
}

`%||%` <- function(a, b) if (is.null(a)) b else a

# A trace as the canonical JSON of what hr_trace_save() writes, so two
# traces with their keys in another order compare equal.
store_trace_text <- function(tr) {
  harnessr:::canonical_json(jsonlite::parse_json(
    harnessr:::as_json.default(harnessr:::trace_save_list(tr), pretty = FALSE),
    simplifyVector = FALSE))
}

store_reference <- function() {
  hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
               labels = c("Paris", "Lima", "N'Djamena", "Suva"),
               cluster = c("a", "a", "b", "b"), split = "test")
}

store_bench <- function(model = NULL, runs = 5) {
  capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
  answer <- function(messages, params) {
    capitals[[sub("Capital of ", "", messages[[1]]$content)]]
  }
  cl <- if (is.null(model)) hr_mock_client(answer)
        else hr_backend_client(answer, model = model, id = "store-test")
  ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
  short <- hr_arm("short", function(item, ctx) {
    ctx$call(paste0("Capital of ", item), max_output = 20)$text
  })
  hr_benchmark(list(ask, short), store_reference(), runs = runs, client = cl)
}

store_validation <- function(cfg) {
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- c(rep(TRUE, 54), rep(FALSE, 6), rep(TRUE, 12), rep(FALSE, 48))
  hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 0)
}

store_config <- function(model = "mock-model") {
  hr_judge_config(model, "Does the response give the reference's answer?", mode = "grade")
}

store_file <- function(s, dir, uid) file.path(s$path, dir, paste0(uid, ".json"))

# Change one byte of a file: the digit after `after`, to another digit.
store_bend <- function(path, after) {
  b <- readBin(path, "raw", file.size(path))
  at <- grepRaw(after, b, fixed = TRUE)[1] + length(charToRaw(after))
  b[at] <- if (b[at] == charToRaw("1")) charToRaw("2") else charToRaw("1")
  writeBin(b, path)
}

# ---- canonical text -------------------------------------------------------------

test_that("the store's canonical writer gives canonical_json()'s text", {
  # But for a slash after a <, as vignette("sharing") says.
  tag <- list(a = "<b>x</b> 1/2")
  expect_identical(harnessr:::store_canonical(tag), '{"a":"<b>x</b> 1/2"}')
  expect_identical(harnessr:::canonical_json(tag), '{"a":"<b>x<\\/b> 1/2"}')
  same <- function(x) {
    expect_identical(harnessr:::store_canonical(x), harnessr:::canonical_json(x))
  }
  same(list(b = I(1:3), a = list(z = 0.1 + 0.2, y = NULL, w = I("a")),
            c = stats::setNames(list(), character(0)), d = list(), e = NA, f = 1e15, g = -0,
            h = I(c(1.5, NA)), i = c(TRUE, NA), j = NA_integer_, k = c("a", NA),
            l = 100000, m = 1 / 3, n = 2^53 + 2, o = -1e-300, Z = 2, "a b" = character(0)))
  same(list("été" = "café\r\n", "e" = 1, "É" = 2,
            x = "\u0001\b\f\t\n\r\"\\/\u007f "))
  same(jsonlite::parse_json(harnessr:::as_json.default(
    harnessr:::trace_save_list(store_run()), pretty = FALSE), simplifyVector = FALSE))
  set.seed(42)
  leaf <- function() {
    switch(sample(5, 1),
           stats::runif(sample(0:3, 1)) * 10^sample(-8:17, 1),
           sample(c(TRUE, FALSE, NA), sample(1:3, 1), TRUE),
           sample(c("x", "ü\n", NA, "q\"\\", "\t"), sample(1:2, 1), TRUE),
           as.integer(sample(-5:5, sample(1:3, 1))),
           NULL)
  }
  tree <- function(d) {
    if (d > 3 || stats::runif(1) < 0.4) return(leaf())
    k <- sample(0:3, 1)
    out <- lapply(seq_len(k), function(i) tree(d + 1))
    if (k && stats::runif(1) < 0.6) names(out) <- sample(c(letters, "é", "B"), k)
    out
  }
  for (i in 1:200) same(tree(0))
  expect_error(harnessr:::store_canonical(list(a = Inf)), class = "hr_canonical_unsupported")
  expect_error(harnessr:::store_canonical(list(a = factor("x"))), class = "hr_canonical_unsupported")
  expect_error(harnessr:::store_canonical(list(a = c(x = 1))), class = "hr_canonical_unsupported")
})

# ---- the store ------------------------------------------------------------------

test_that("hr_store() creates a store, opens it again and checks its settings", {
  dir <- withr::local_tempdir("store")
  path <- file.path(dir, "s")
  s <- hr_store(path)
  expect_s3_class(s, "hr_store")
  expect_identical(s[c("holds", "content", "mask")],
                   list(holds = "runs", content = "full", mask = FALSE))
  meta <- jsonlite::parse_json(paste(readLines(file.path(path, "store.json")), collapse = ""))
  expect_identical(meta$format, "harnessr-store")
  expect_identical(meta$hr_schema_version, 1L)
  expect_true(all(dir.exists(file.path(path, c("runs", "steps", "benches", "objects")))))
  expect_identical(hr_store(path)$created_utc, s$created_utc)
  expect_identical(hr_store(path, create = FALSE)$path, s$path)
  expect_output(print(s), "runs side, content full, not masked")

  expect_error(hr_store(path, holds = "heldout"), class = "hr_store_settings_differ")
  expect_error(hr_store(path, mask = TRUE), class = "hr_store_settings_differ")
  expect_error(hr_store(file.path(dir, "none"), create = FALSE), class = "hr_store_not_found")
  writeLines("x", file.path(dir, "other.txt"))
  expect_error(hr_store(dir), class = "hr_store_not_store")
  expect_error(hr_store(file.path(dir, "n"), content = "hashed"), class = "hr_store_not_yet")
  expect_false(dir.exists(file.path(dir, "n")))
  expect_error(hr_store(NA_character_), class = "gr_bad_setting")
})

test_that("a store holds the mask setting it was created with", {
  local_registries()
  hr_options(mask_secrets = TRUE)
  s <- store_tmp(mask = hr_options("mask_secrets"))
  expect_true(s$mask)
  expect_output(print(s), "masked")
  expect_true(hr_store(s$path)$mask)
})

# ---- runs -----------------------------------------------------------------------

test_that("a trace round trips through the store as hr_trace_read() reads its file", {
  s <- store_tmp()
  tr <- store_run()
  before <- harnessr:::as_json.default(harnessr:::trace_save_list(tr))
  uid <- hr_store_put(s, tr, name = "revenue", tags = c("a", "b"))
  expect_match(uid, "^[0-9a-f]{64}$")
  # The trace in the session is left as it was.
  expect_identical(harnessr:::as_json.default(harnessr:::trace_save_list(tr)), before)
  expect_true(file.exists(store_file(s, "runs", uid)))
  expect_true(file.exists(store_file(s, "steps", uid)))

  back <- hr_store_get(s, uid)
  expect_s3_class(back, c("hr_trace_saved", "gr_trace"), exact = TRUE)
  expect_identical(back$store_uid, uid)
  expect_true(back$replayable)
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  expect_identical(store_trace_text(back), store_trace_text(hr_trace_read(f)))
  expect_identical(hr_trace_summary(back)$calls, 2L)
  expect_error(hr_call(hr_mock_client(store_answer), "x", trace = back),
               class = "gr_trace_readonly")
  # The run read back, put again, is the same run.
  expect_identical(hr_store_put(s, back, name = "revenue", tags = c("a", "b")), uid)
  expect_identical(nrow(hr_store_runs(s, all = TRUE)), 1L)

  row <- hr_store_runs(s)
  expect_identical(nrow(row), 1L)
  expect_identical(row$uid, uid)
  expect_identical(row$run_id, tr$run_id)
  expect_identical(row$name, "revenue")
  expect_identical(row$tags, "a, b")
  expect_identical(row$calls, 2L)
  expect_identical(row$tokens_in, as.integer(tr$tokens_in))
  expect_identical(row$n_steps, 2L)
  expect_equal(as.numeric(row$started_utc), as.numeric(tr$started), tolerance = 0.002)
})

test_that("a put is idempotent and changes no random state", {
  s <- store_tmp()
  tr <- store_run()
  set.seed(9)
  seed <- .Random.seed
  uid <- hr_store_put(s, tr)
  expect_identical(.Random.seed, seed)
  expect_identical(hr_store_put(s, tr), uid)
  expect_identical(.Random.seed, seed)
  expect_length(list.files(file.path(s$path, "runs")), 1L)
  expect_length(list.files(file.path(s$path, "steps")), 1L)
  # A name or tag is part of what the uid covers.
  expect_false(identical(hr_store_put(s, tr, name = "other"), uid))
})

test_that("a run's uid covers its steps", {
  s <- store_tmp()
  f <- withr::local_tempfile(fileext = ".json")
  tr <- store_run("q", hr_mock_client(function(m, p) "AAAA"))
  hr_trace_save(tr, f)
  a <- hr_store_put(s, hr_trace_read(f))
  # The same trace with another reply: every header field is the same.
  txt <- readLines(f, warn = FALSE)
  writeLines(gsub("AAAA", "BBBB", txt, fixed = TRUE), f)
  b <- hr_store_put(s, hr_trace_read(f))
  expect_false(identical(a, b))
  expect_length(list.files(file.path(s$path, "runs")), 2L)
  expect_identical(hr_store_get(s, a)$steps[[1]]$response, "AAAA")
  expect_identical(hr_store_get(s, b)$steps[[1]]$response, "BBBB")

  # Steps changed with their hash changed to match, in both files, no
  # longer match the header's uid.
  sp <- store_file(s, "steps", a)
  rp <- store_file(s, "runs", a)
  steps_txt <- rawToChar(readBin(sp, "raw", file.size(sp)))
  old <- jsonlite::parse_json(steps_txt)$steps_sha256
  edited <- charToRaw(gsub("AAAA", "CCCC", steps_txt, fixed = TRUE))
  new <- digest::digest(harnessr:::store_hashed_bytes(edited, harnessr:::store_unhashed("steps")),
                        algo = "sha256", serialize = FALSE)
  writeBin(charToRaw(gsub(old, new, rawToChar(edited), fixed = TRUE)), sp)
  head_txt <- rawToChar(readBin(rp, "raw", file.size(rp)))
  writeBin(charToRaw(gsub(old, new, head_txt, fixed = TRUE)), rp)
  expect_identical(harnessr:::store_read_file(sp, "steps")$steps[[1]]$response, "CCCC")
  expect_error(hr_store_get(s, a), class = "hr_store_corrupt")
  expect_error(hr_store_runs(s), class = "hr_store_corrupt")
})

test_that("a later snapshot supersedes the earlier one", {
  s <- store_tmp()
  cl <- hr_mock_client(store_answer)
  tr <- store_run("first", cl)
  first <- hr_store_put(s, tr)
  invisible(hr_call(cl, "second", trace = tr))
  second <- hr_store_put(s, tr)
  expect_false(identical(first, second))
  runs <- hr_store_runs(s)
  expect_identical(nrow(runs), 1L)
  expect_identical(runs$uid, second)
  expect_identical(runs$supersedes, first)
  expect_identical(runs$calls, 2L)
  all <- hr_store_runs(s, all = TRUE)
  expect_identical(nrow(all), 2L)
  expect_identical(all$supersedes[all$uid == second], first)
  expect_true(is.na(all$supersedes[all$uid == first]))
  # The latest snapshot put again is the same run.
  expect_identical(hr_store_put(s, tr), second)
  expect_identical(nrow(hr_store_runs(s, all = TRUE)), 2L)
  # Another run with its own id is a row of its own.
  hr_store_put(s, store_run("third", cl))
  expect_identical(nrow(hr_store_runs(s)), 2L)
})

test_that("the same trace under another name or tags is a run of its own", {
  s <- store_tmp()
  tr <- store_run()
  a <- hr_store_put(s, tr, name = "baseline")
  b <- hr_store_put(s, tr, name = "shared")
  c <- hr_store_put(s, tr, name = "shared", tags = "team")
  expect_false(any(duplicated(c(a, b, c))))
  runs <- hr_store_runs(s)
  expect_setequal(runs$uid, c(a, b, c))
  expect_true(all(is.na(runs$supersedes)))
  expect_identical(hr_store_runs(s, name = "baseline")$uid, a)
  # A later snapshot under a new name still supersedes the earlier one.
  invisible(hr_call(hr_mock_client(store_answer), "More?", trace = tr))
  d <- hr_store_put(s, tr, name = "later")
  all <- hr_store_runs(s, all = TRUE)
  expect_true(all$supersedes[all$uid == d] %in% c(a, b, c))
  expect_identical(nrow(hr_store_runs(s)), 3L)
})

test_that("erasing a run takes every snapshot, and a benchmark's run the benchmark", {
  # What "Erasing a run" in ?hr_store_put says.
  s <- store_tmp()
  cl <- hr_mock_client(store_answer)
  tr <- store_run("Patient Jane Doe", cl)
  first <- hr_store_put(s, tr)
  invisible(hr_call(cl, "More?", trace = tr))
  second <- hr_store_put(s, tr)
  unlink(c(store_file(s, "runs", second), store_file(s, "steps", second)))
  expect_match(hr_store_steps(s)$prompt, "Jane Doe", fixed = TRUE)
  chain <- hr_store_runs(s, all = TRUE)$uid
  unlink(c(store_file(s, "runs", chain), store_file(s, "steps", chain)))
  expect_identical(nrow(hr_store_steps(s)), 0L)

  b <- hr_store_put(s, store_bench())
  kids <- hr_store_runs(s, parent_uid = b)$uid
  unlink(c(store_file(s, "runs", kids[1]), store_file(s, "steps", kids[1])))
  expect_error(hr_store_bench(s, b), class = "hr_store_corrupt")
  unlink(c(store_file(s, "benches", b), store_file(s, "runs", kids), store_file(s, "steps", kids)))
  expect_identical(nrow(hr_store_runs(s, all = TRUE)), 0L)
  expect_identical(nrow(hr_store_scores(s)), 0L)
})

test_that("erasing a run by its run_id takes its copies under another name", {
  # What "Erasing a run" in ?hr_store_put says about a copy with no supersedes.
  s <- store_tmp()
  cl <- hr_mock_client(store_answer)
  tr <- store_run("Patient Jane Doe", cl)
  a <- hr_store_put(s, tr, name = "baseline")
  invisible(hr_call(cl, "More?", trace = tr))
  b <- hr_store_put(s, tr, name = "baseline")
  copy <- hr_store_put(s, tr, name = "shared")
  other <- hr_store_put(s, store_run("Unrelated", cl), name = "other")
  runs <- hr_store_runs(s, all = TRUE)
  id <- runs$run_id[runs$uid == a]
  found <- hr_store_runs(s, all = TRUE, run_id = id)$uid
  expect_setequal(found, c(a, b, copy))
  unlink(c(store_file(s, "runs", found), store_file(s, "steps", found)))
  expect_identical(hr_store_runs(s, all = TRUE)$uid, other)
  expect_false(any(grepl("Jane", hr_store_steps(s)$prompt, fixed = TRUE)))
})

test_that("a stored run replays strictly with the client never called", {
  s <- store_tmp()
  calls <- 0L
  cl <- hr_mock_client(function(m, p) {
    calls <<- calls + 1L
    store_answer(m, p)
  })
  tr <- store_run(c("What was revenue?", "And costs?", "What was revenue?"), cl)
  expect_identical(calls, 3L)
  rp <- hr_replay_client(hr_store_get(s, hr_store_put(s, tr)), strict = TRUE)
  again <- vapply(c("What was revenue?", "And costs?", "What was revenue?"),
                  function(q) hr_call(rp, q)$text, character(1), USE.NAMES = FALSE)
  expect_identical(again, vapply(tr$steps, function(st) st$response, character(1)))
  expect_identical(calls, 3L)
  expect_identical(rp$stats()$misses, 0L)
  expect_error(hr_call(rp, "Something new"), class = "gr_replay_miss")
})

test_that("masking counts what mask_secrets_walk() counts and keeps the replay keys", {
  s <- store_tmp(mask = TRUE)
  key <- "sk-abcdefghijklmnopqrstuvwxyz0123456789"
  calls <- 0L
  cl <- hr_mock_client(function(m, p) {
    calls <<- calls + 1L
    paste("Your key", key, "was seen.")
  })
  tr <- store_run(paste("Use", key, "to answer."), cl)
  want <- harnessr:::mask_secrets_walk(harnessr:::trace_save_list(tr))$n
  expect_gt(want, 0L)
  uid <- hr_store_put(s, tr)
  row <- hr_store_runs(s)
  expect_identical(row$masked, want)
  expect_true(row$mask)
  expect_true(row$replayable)
  steps <- hr_store_steps(s, uid)
  expect_identical(steps$replay_key, vapply(tr$steps, function(st) st$replay_key, character(1)))
  expect_false(any(grepl(key, readLines(store_file(s, "steps", uid)), fixed = TRUE)))
  expect_false(any(grepl(key, readLines(store_file(s, "runs", uid)), fixed = TRUE)))
  expect_match(steps$prompt, "<masked>", fixed = TRUE)
  # The session's trace keeps its text, and the masked run still replays: the
  # key a step recorded was taken from the prompt as it was sent.
  expect_match(tr$steps[[1]]$prompt[[1]]$content, key, fixed = TRUE)
  back <- hr_store_get(s, uid)
  expect_identical(back$masked_at_save, want)
  rp <- hr_replay_client(back, strict = TRUE)
  expect_identical(hr_call(rp, paste("Use", key, "to answer."))$text,
                   "Your key <masked> was seen.")
  expect_identical(calls, 1L)
  # A store without masking writes the text as it was.
  plain <- store_tmp()
  hr_store_put(plain, tr)
  expect_identical(hr_store_runs(plain)$masked, 0L)
  expect_true(any(grepl(key, readLines(store_file(plain, "steps", hr_store_runs(plain)$uid)),
                        fixed = TRUE)))
})

test_that("a 0.6.0 recording in a masked store replays strictly, or is marked unreplayable", {
  local_registries()
  harnessr::hr_options(verbose = FALSE)
  rec <- file.path(legacy_keys_dir(), "recording.json")
  s <- store_tmp(mask = TRUE)
  uid <- hr_store_put(s, hr_trace_read(rec))
  expect_true(hr_store_runs(s)$replayable)
  rp <- hr_replay_client(hr_store_get(s, uid), strict = TRUE)
  warned <- 0L
  out <- withCallingHandlers(legacy_keys_calls(rp), hr_legacy_key = function(w) {
    warned <<- warned + 1L
    invokeRestart("muffleWarning")
  })
  texts <- vapply(out, function(r) if (inherits(r, "gr_result")) r$text else r$result$text,
                  character(1))
  recorded <- jsonlite::fromJSON(rec, simplifyVector = FALSE)
  expect_identical(texts, vapply(recorded$steps, function(st) st$response, character(1)))
  expect_identical(rp$stats()$legacy_hits, 6L)
  expect_gte(warned, 1L)

  # A key in a prompt of a step with no replay key: masking it would break the
  # lookup by prompt, so the run is stored as unreplayable.
  bent <- recorded
  bent$steps[[1]]$prompt[[1]]$content <- "Use sk-abcdefghijklmnopqrstuvwxyz0123456789 now."
  uid2 <- hr_store_put(s, hr_trace_read(jsonlite::toJSON(bent, auto_unbox = TRUE, null = "null")))
  row <- hr_store_runs(s, uid = uid2)
  expect_false(row$replayable)
  back <- hr_store_get(s, uid2)
  expect_false(back$replayable)
  expect_error(hr_replay_client(back), class = "hr_store_unreplayable")
  # Unmasked, the same recording replays.
  plain <- store_tmp()
  expect_true(hr_store_runs(plain, uid = hr_store_put(plain, hr_trace_read(
    jsonlite::toJSON(bent, auto_unbox = TRUE, null = "null"))))$replayable)
})

test_that("a price changed after the run leaves the stored cost as it was", {
  local_registries()
  hr_register_model("store-priced", input_usd = 1, output_usd = 2,
                    context_window = 100000, max_output = 4000)
  cl <- hr_backend_client(store_answer, model = "store-priced", id = "store-test")
  tr <- store_run(c("What was revenue?", "And costs?"), cl)
  spent <- tr$spent_usd
  expect_gt(spent, 0)
  s <- store_tmp()
  uid <- hr_store_put(s, tr)
  hr_register_model("store-priced", input_usd = 9, output_usd = 9,
                    context_window = 100000, max_output = 4000)
  expect_gt(sum(hr_trace_cost(tr)$usd), spent)
  expect_equal(hr_store_runs(s)$spent_usd, spent)
  expect_equal(hr_store_get(s, uid)$spent_usd, spent)
  expect_equal(sum(hr_store_steps(s, uid)$budget_usd), spent)
})

# ---- benchmarks -----------------------------------------------------------------

test_that("a benchmark round trips through the store as through its own file", {
  s <- store_tmp()
  bench <- store_bench()
  uid <- hr_store_put(s, bench, name = "capitals")
  expect_identical(hr_store_put(s, bench, name = "capitals"), uid)
  expect_length(list.files(file.path(s$path, "benches")), 1L)
  expect_length(list.files(file.path(s$path, "runs")), nrow(bench))

  back <- hr_store_bench(s, uid)
  f <- withr::local_tempfile(fileext = ".json")
  hr_bench_save(bench, f)
  file_back <- hr_bench_read(f)
  expect_s3_class(back, "hr_bench")
  expect_identical(names(attributes(back)), names(attributes(bench)))
  plain <- function(b) {
    at <- attributes(b)
    at[c("trace", "traces")] <- NULL
    attributes(b) <- at
    b
  }
  expect_identical(plain(back), plain(bench))
  expect_identical(store_trace_text(attr(back, "trace")), store_trace_text(attr(file_back, "trace")))
  expect_identical(names(attr(back, "traces")), names(attr(bench, "traces")))
  expect_identical(vapply(attr(back, "traces"), store_trace_text, character(1)),
                   vapply(attr(file_back, "traces"), store_trace_text, character(1)))
  expect_identical(hr_store_get(s, uid)$correct, bench$correct)
  expect_identical(hr_report(back)$accuracy, hr_report(bench)$accuracy)
  expect_identical(hr_signals(back), hr_signals(bench))

  runs <- hr_store_runs(s)
  expect_true(all(runs$parent_uid == uid))
  expect_setequal(runs$run_id, names(attr(bench, "traces")))
})

test_that("a benchmark read back and put into the same store returns its own uid", {
  s <- store_tmp()
  bench <- store_bench()
  uid <- hr_store_put(s, bench, name = "capitals", tags = "nightly")
  n_runs <- nrow(hr_store_runs(s))
  back <- hr_store_bench(s, uid)
  expect_identical(hr_store_put(s, back, name = "capitals", tags = "nightly"), uid)
  expect_identical(nrow(hr_store_runs(s, all = TRUE)), n_runs)
  expect_length(list.files(file.path(s$path, "benches")), 1L)
  # Its runs are counted once.
  expect_equal(sum(hr_store_runs(s)$calls), as.integer(attr(bench, "trace")$calls))

  # Changed rows are another benchmark.
  edited <- back
  edited$correct[1] <- !edited$correct[1]
  expect_false(identical(hr_store_put(s, edited, name = "capitals", tags = "nightly"), uid))
  expect_length(list.files(file.path(s$path, "benches")), 2L)
})

test_that("a benchmark's runs add up to its cost once", {
  local_registries()
  hr_register_model("store-priced", input_usd = 1, output_usd = 2,
                    context_window = 100000, max_output = 4000)
  bench <- store_bench("store-priced")
  parent <- attr(bench, "trace")
  expect_gt(parent$spent_usd, 0)
  s <- store_tmp()
  uid <- hr_store_put(s, bench)
  runs <- hr_store_runs(s)
  expect_identical(nrow(runs), nrow(bench))
  expect_equal(sum(runs$spent_usd), parent$spent_usd)
  expect_identical(sum(runs$calls), as.integer(parent$calls))
  back <- hr_store_bench(s, uid)
  expect_equal(attr(back, "trace")$spent_usd, parent$spent_usd)
  expect_identical(attr(back, "trace")$calls, as.integer(parent$calls))
})

test_that("hr_store_scores() lists the score rows of stored benchmarks", {
  s <- store_tmp()
  bench <- store_bench()
  uid <- hr_store_put(s, bench)
  sc <- hr_store_scores(s)
  expect_identical(nrow(sc), nrow(bench))
  expect_identical(unique(sc$bench_uid), uid)
  expect_identical(unique(sc$scorer), attr(bench, "scorer"))
  expect_identical(sc$correct, bench$correct)
  expect_identical(sc$ledger_id, bench$ledger_id)
  expect_false("accuracy" %in% names(sc))
  expect_identical(nrow(hr_store_scores(s, bench = uid)), nrow(bench))
  expect_error(hr_store_scores(s, bench = strrep("0", 64)), class = "hr_store_missing")

  dev <- bench
  dev$reportable <- FALSE
  dev$reportable[1:3] <- TRUE
  uid2 <- hr_store_put(s, dev)
  expect_identical(nrow(hr_store_scores(s, bench = uid2)), 3L)
  expect_identical(nrow(hr_store_scores(s, bench = uid2, reportable_only = FALSE)), nrow(dev))
})

# ---- records --------------------------------------------------------------------

test_that("a stored validation record is valid, and the scorer treats it as a file record", {
  s <- store_tmp("heldout")
  cfg <- store_config()
  v <- store_validation(cfg)
  uid <- hr_store_put(s, v)
  back <- hr_store_get(s, uid)
  expect_s3_class(back, "hr_judge_validation")
  expect_identical(back$origin, "file")
  expect_identical(back$record_sha256, harnessr:::validation_record_sha256(v))
  expect_true(isTRUE(hr_judge_valid(back, cfg)))
  expect_false(isTRUE(hr_judge_valid(back, store_config("other-model"))))
  cl <- hr_mock_client(function(m, p) "{\"verdict\": \"pass\"}")
  expect_error(hr_scorer_judge(cfg, back, cl), class = "hr_judge_unverified")
  sc <- hr_scorer_judge(cfg, back, cl, trust = TRUE)
  expect_identical(sc$trace$meta$validation$origin, "file")
  obj <- hr_store_objects(s)
  expect_identical(obj$kind, "judge_validation")
  expect_identical(obj$portable_sha256, back$record_sha256)
  expect_identical(hr_store_put(s, back), uid)
})

test_that("a stored contrast registration is checked by its record_sha256 in hr_report()", {
  n_clusters <- 40
  ref <- hr_reference(sprintf("q%04d", seq_len(n_clusters * 10)),
                      labels = rep("yes", n_clusters * 10),
                      cluster = rep(sprintf("doc%03d", seq_len(n_clusters)), each = 10),
                      split = "test")
  design <- hr_mdd(400, n_clusters = 40, icc = 0.1, p_disc = 0.2)
  reg <- hr_register_contrasts(ref, hr_contrast("new", "ref", margin = 0.10), design)
  s <- store_tmp()
  uid <- hr_store_put(s, reg)
  back <- hr_store_get(s, uid)
  expect_identical(back$origin, "file")
  expect_match(back$record_sha256, "^[0-9a-f]{64}$")
  set.seed(5)
  one <- function(arm, p) {
    g <- expand.grid(run = 1:5, i = seq_along(ref$ids))
    data.frame(cluster = ref$cluster[g$i], item = ref$ids[g$i], arm = arm, run = g$run,
               split = "test", reportable = TRUE, correct = stats::runif(nrow(g)) < p,
               usd = 0.001, stringsAsFactors = FALSE)
  }
  d <- rbind(one("new", 0.8), one("ref", 0.8))
  attr(d, "reference_hash") <- ref$hash
  expect_no_error(r <- hr_report(d, registration = back, B = 200))
  expect_identical(r$ni, hr_report(d, registration = reg, B = 200)$ni)
  bent <- back
  bent$contrasts$margin <- 0.2
  expect_error(hr_report(d, registration = bent, B = 200), class = "hr_registration_changed")
  expect_identical(hr_store_put(s, back), uid)
})

test_that("a rubric is split: the rubric on the runs side, its records on the heldout side", {
  r <- hr_rubric("Does the response give the reference's answer?",
                 anchors = c(pass = "States the same figure as the reference.",
                             fail = "States another figure, or none."))
  cfg <- hr_judge_config("mock-model", r, mode = "grade")
  human <- rep(c("pass", "fail"), c(60, 60))
  judge <- c(rep("pass", 54), rep("fail", 6), rep("pass", 12), rep("fail", 48))
  v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 0)
  shared <- hr_rubric_attach(r, v)

  runs <- store_tmp()
  expect_warning(uid <- hr_store_put(runs, shared), class = "hr_store_split")
  back <- hr_store_get(runs, uid)
  expect_s3_class(back, "hr_rubric")
  expect_identical(back$rubric_sha256, r$rubric_sha256)
  expect_length(back$validations, 0L)
  expect_identical(hr_store_objects(runs)$rubric_sha256, r$rubric_sha256)
  expect_identical(hr_store_put(runs, r), uid)

  held <- store_tmp("heldout")
  vuid <- hr_store_put(held, shared)
  expect_length(vuid, 1L)
  obj <- hr_store_objects(held)
  expect_identical(obj$kind, "judge_validation")
  expect_identical(obj$rubric_sha256, r$rubric_sha256)
  expect_true(isTRUE(hr_judge_valid(hr_store_get(held, vuid), cfg)))
  expect_error(hr_store_put(held, r), class = "hr_store_wrong_side")
})

test_that("a review sample round trips with its inclusion probabilities", {
  bench <- store_bench()
  rs <- hr_review_sample(bench, 6, strata = "arm", unit = "run", seed = 3)
  s <- store_tmp("heldout")
  back <- hr_store_get(s, hr_store_put(s, rs))
  expect_identical(back, rs)
  expect_identical(attr(back, "strata")$inclusion_prob, attr(rs, "strata")$inclusion_prob)
})

test_that("scores, references, calibrations, reports and agreement come back identical", {
  held <- store_tmp("heldout")
  raw <- data.frame(task = c("q1", "q1", "q2"), annotator = c("ana", "ben", "ana"),
                    grade = c("pass", "fail", "pass"),
                    done = c("2026-12-01T10:00:00Z", "2026-12-01T10:02:00Z", NA))
  sc <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                  scale = c("pass", "fail"), completed = "done")
  expect_identical(hr_store_get(held, hr_store_put(held, sc)), sc)

  set.seed(1)
  n <- 400
  answerable <- rep(c(TRUE, TRUE, TRUE, FALSE), length.out = n)
  truth <- stats::runif(n, 0.2, 0.95) * answerable
  graded <- data.frame(cluster = rep(sprintf("doc%02d", 1:40), each = 10),
                       score = pmin(1, truth + 0.15), correct = stats::runif(n) < truth,
                       answerable = answerable)
  cal <- hr_calibrate_signal("gr.iterative.can_answer", graded,
                             list(served_model = "m", version = "1", task = "qa", format = "pdf",
                                  prompt_hash = "a1", effort = "low", module = "iterative"),
                             seed = 7, B = 20)
  expect_identical(hr_store_get(held, hr_store_put(held, cal)), cal)

  ref <- store_reference()
  back <- hr_store_get(held, hr_store_put(held, ref))
  expect_s3_class(back, "hr_reference")
  expect_identical(back[setdiff(names(ref), ".lock")], ref[setdiff(names(ref), ".lock")])
  expect_false(isTRUE(back$.lock$locked))
  bench <- store_bench()
  locked <- hr_store_get(held, hr_store_put(held, ref))
  expect_false(isTRUE(locked$.lock$locked))
  harnessr:::reference_lock(ref, "bench-1")
  locked <- hr_store_get(held, hr_store_put(held, ref))
  expect_true(locked$.lock$locked)
  expect_error(hr_reference_add(locked, list(q9 = "Togo"), "Lome", "c", split = "test"),
               class = "hr_reference_locked")

  runs <- store_tmp()
  rep <- hr_report(bench)
  expect_identical(hr_store_get(runs, hr_store_put(runs, rep)), rep)
  ag <- hr_agreement(data.frame(a = c(1, 0, 1, 1, 0, 1), b = c(1, 0, 0, 1, 0, 1)))
  expect_identical(hr_store_get(runs, hr_store_put(runs, ag)), ag)
  expect_setequal(hr_store_objects(runs)$kind, c("bench_report", "agreement"))
  expect_identical(hr_store_objects(held, kind = "reference")$kind, rep("reference", 2L))
})

# ---- sides and refusals ---------------------------------------------------------

test_that("each side refuses the other side's objects", {
  runs <- store_tmp()
  held <- store_tmp("heldout")
  cfg <- store_config()
  expect_error(hr_store_put(runs, store_validation(cfg)), class = "hr_store_wrong_side")
  set.seed(1)
  graded <- data.frame(cluster = rep(sprintf("d%02d", 1:20), each = 10),
                       score = stats::runif(200), correct = stats::runif(200) < 0.7,
                       answerable = rep(c(TRUE, TRUE, TRUE, FALSE), 50))
  cal <- hr_calibrate_signal("s", graded, list(served_model = "m", version = "1", task = "qa",
                                               format = "pdf", prompt_hash = "a",
                                               effort = "low", module = "x"),
                             seed = 1, B = 0)
  expect_error(hr_store_put(runs, cal), class = "hr_store_wrong_side")
  expect_error(hr_store_put(runs, store_reference()), class = "hr_store_wrong_side")
  expect_error(hr_store_put(held, store_run()), class = "hr_store_wrong_side")
  expect_error(hr_store_put(held, store_bench()), class = "hr_store_wrong_side")
  expect_length(list.files(runs$path, recursive = TRUE), 1L)
  expect_length(list.files(held$path, recursive = TRUE), 1L)
})

test_that("a heldout store refuses runs, benchmarks and records copied in by hand", {
  runs <- store_tmp()
  held <- store_tmp("heldout")
  expect_identical(nrow(hr_store_runs(held)), 0L)
  expect_identical(nrow(hr_store_scores(held)), 0L)
  expect_identical(nrow(hr_store_objects(held)), 0L)
  bench <- store_bench()
  bench_uid <- hr_store_put(runs, bench)
  run_uid <- hr_store_put(runs, store_run())
  rep_uid <- hr_store_put(runs, hr_report(bench))
  for (d in c("runs", "steps", "benches", file.path("objects", "bench_report"))) {
    dir.create(file.path(held$path, d), recursive = TRUE, showWarnings = FALSE)
    file.copy(list.files(file.path(runs$path, d), full.names = TRUE), file.path(held$path, d))
  }
  expect_error(hr_store_get(held, run_uid), class = "hr_store_wrong_side")
  expect_error(hr_store_get(held, bench_uid), class = "hr_store_wrong_side")
  expect_error(hr_store_get(held, rep_uid), class = "hr_store_wrong_side")
  expect_error(hr_store_bench(held, bench_uid), class = "hr_store_wrong_side")
  expect_error(hr_store_runs(held), class = "hr_store_wrong_side")
  expect_error(hr_store_steps(held, run_uid), class = "hr_store_wrong_side")
  expect_error(hr_store_scores(held), class = "hr_store_wrong_side")
  expect_error(hr_store_objects(held), class = "hr_store_wrong_side")
})

test_that("unknown kinds, functions, RDS files and newer files are refused", {
  s <- store_tmp()
  expect_error(hr_store_put(s, function(x) x), class = "hr_store_unknown_kind")
  expect_error(hr_store_put(s, data.frame(a = 1)), class = "hr_store_unknown_kind")
  held <- store_tmp("heldout")
  ref <- hr_reference(items = list(q1 = function() 1), labels = "x", cluster = "a")
  expect_error(hr_store_put(held, ref), class = "hr_store_unsupported")
  expect_length(list.files(file.path(held$path, "objects"), recursive = TRUE), 0L)

  uid <- hr_store_put(s, store_run())
  path <- store_file(s, "runs", uid)
  good <- readBin(path, "raw", file.size(path))
  saveRDS(list(a = 1), path)
  expect_error(hr_store_runs(s), class = "hr_file_rds")
  expect_error(hr_store_get(s, uid), class = "hr_store_corrupt")

  txt <- sub("\"hr_schema_version\":1", "\"hr_schema_version\":2", rawToChar(good), fixed = TRUE)
  writeBin(charToRaw(txt), path)
  expect_error(hr_store_runs(s), class = "hr_store_newer")
  writeBin(good, path)
  expect_identical(hr_store_runs(s)$uid, uid)

  meta <- file.path(s$path, "store.json")
  m <- readLines(meta)
  writeLines(sub("\"hr_schema_version\":1", "\"hr_schema_version\":2", m, fixed = TRUE), meta)
  expect_error(hr_store(s$path), class = "hr_store_newer")
  writeLines(m, meta)

  dir.create(file.path(s$path, "objects", "mystery"))
  file.copy(path, file.path(s$path, "objects", "mystery", basename(path)))
  expect_error(hr_store_objects(s), class = "hr_store_unknown_kind")
  odd <- file.path(s$path, "objects", "mystery", basename(path))
  file.rename(odd, file.path(dirname(odd), paste0(strrep("a", 64), ".json")))
  expect_error(hr_store_get(s, strrep("a", 64)), class = "hr_store_unknown_kind")
  expect_error(hr_store_get(s, strrep("b", 64)), class = "hr_store_missing")
  expect_error(hr_store_get(s, "abc"), class = "gr_bad_setting")
})

test_that("one changed byte is hr_store_corrupt, in a header, steps and a benchmark", {
  s <- store_tmp()
  uid <- hr_store_put(s, store_run())
  store_bend(store_file(s, "runs", uid), "\"calls\":")
  expect_error(hr_store_runs(s), class = "hr_store_corrupt")
  expect_error(hr_store_get(s, uid), class = "hr_store_corrupt")

  s2 <- store_tmp()
  uid2 <- hr_store_put(s2, store_run())
  store_bend(store_file(s2, "steps", uid2), "\"input\":")
  expect_identical(nrow(hr_store_runs(s2)), 1L)
  expect_error(hr_store_get(s2, uid2), class = "hr_store_corrupt")
  expect_error(hr_store_steps(s2, uid2), class = "hr_store_corrupt")

  s3 <- store_tmp()
  b <- hr_store_put(s3, store_bench())
  store_bend(store_file(s3, "benches", b), "\"n\":")
  expect_error(hr_store_bench(s3, b), class = "hr_store_corrupt")
  expect_error(hr_store_scores(s3), class = "hr_store_corrupt")

  # A file that is no longer canonical JSON does not match its hash either.
  s4 <- store_tmp()
  uid4 <- hr_store_put(s4, store_run())
  p <- store_file(s4, "runs", uid4)
  txt <- rawToChar(readBin(p, "raw", file.size(p)))
  writeBin(charToRaw(sub("\"calls\":", "\"calls\": ", txt, fixed = TRUE)), p)
  expect_error(hr_store_runs(s4), class = "hr_store_corrupt")
})

test_that("a record holding a key is refused by a masked store", {
  held <- store_tmp("heldout", mask = TRUE)
  ref <- hr_reference(items = list(q1 = "sk-abcdefghijklmnopqrstuvwxyz0123456789"),
                      labels = "x", cluster = "a")
  expect_error(hr_store_put(held, ref), class = "hr_store_unmaskable")
  ok <- hr_store_put(held, store_reference())
  expect_match(ok, "^[0-9a-f]{64}$")
})

# ---- the writer guard -----------------------------------------------------------

test_that("a module's or step's function cannot write to a store", {
  local_registries()
  hr_options(verbose = FALSE)
  s <- store_tmp()
  putter <- function(input, ctx) {
    hr_store_put(s, store_run())
    input
  }
  # A module run by hr_check_module(): the marker in contract_run().
  chk <- hr_check_module(putter, function() putter("x", list()), kind = "step")
  expect_false(chk$ok[chk$rule == "runs"])
  expect_match(chk$detail[chk$rule == "runs"], "inside a module's or step's function",
               fixed = TRUE)

  # An arm, and a step in a chain, run by hr_benchmark().
  arm <- hr_arm("putter", function(item, ctx) {
    hr_store_put(s, store_run())
    "Paris"
  })
  bench <- suppressWarnings(hr_benchmark(arm, store_reference(), runs = 2,
                                         client = hr_mock_client(store_answer)))
  expect_true(all(bench$failure_kind == "error"))
  chain <- hr_chain(put = hr_step("put", putter), name = "chained")
  bench2 <- suppressWarnings(hr_benchmark(chain, store_reference(), runs = 2,
                                          client = hr_mock_client(store_answer)))
  expect_true(all(bench2$failure_kind == "error"))

  # A registered step called outside any marked place: the call-stack check.
  hr_register("step", "store_putter", fn = hr_step("store_putter", putter))
  step <- harnessr:::registry_get("step", "store_putter")$fn
  expect_error(step("x", list()), class = "hr_store_inside_run")

  # A registered segmenter, run by gr_segment().
  gr_register_segmenter("store_putter", function(doc, spec, client, trace) {
    hr_store_put(s, store_run())
  })
  expect_error(gr_segment(gr_example(), gr_segment_spec("store_putter")),
               class = "hr_store_inside_run")
  expect_length(list.files(file.path(s$path, "runs")), 0L)

  # The same put after the run returns is written.
  after <- hr_store_put(s, store_run())
  expect_match(after, "^[0-9a-f]{64}$")
  expect_identical(hr_store_runs(s)$uid, after)
})

test_that("each document-layer and embed site's marker refuses a put on its own", {
  local_registries()
  hr_options(verbose = FALSE)
  # With the call-stack check finding no registered function, only the
  # `.hr_fn_frame` marker of the place that runs the module can refuse.
  local_mocked_bindings(store_registered_fns = function() list(), .package = "harnessr")
  s <- store_tmp()
  put <- function() hr_store_put(s, store_run())
  runs <- function() list.files(file.path(s$path, "runs"))
  inside <- "inside a module's or step's function"

  # hr_embed(): an unregistered embedder function, and a registered one. A
  # failed embedder is reported as gr_embed_error with its message.
  emb <- function(texts, params) {
    put()
    matrix(1, length(texts), 1)
  }
  expect_error(hr_embed(hr_mock_client(), c("a", "b"), embedder = emb, fallback = "error"),
               inside)
  hr_register("embedder", "store_putter", fn = emb)
  expect_error(hr_embed(hr_mock_client(), c("a", "b"), embedder = "store_putter",
                        fallback = "error"),
               inside)

  # gr_clean(): a cleaner.
  hr_register("cleaner", "store_putter", fn = function(x, o) {
    put()
    x
  })
  expect_error(gr_clean("Some text.", steps = "store_putter"), class = "hr_store_inside_run")

  # gr_ingest(): an extractor.
  hr_register("extractor", "store_putter", extensions = "storeput", fn = function(path, opts) {
    put()
    data.frame(text = "Revenue was 45.2 million dollars in 2024.", kind = "text")
  })
  f <- withr::local_tempfile(fileext = ".storeput")
  writeLines("Some text.", f)
  expect_error(gr_ingest(f), class = "hr_store_inside_run")

  # gr_segment(): a segmenter.
  paragraph <- harnessr:::registry_get("segmenter", "paragraph")$fn
  hr_register("segmenter", "store_putter", fn = function(doc, spec, client, trace) {
    put()
    paragraph(doc, spec, client, trace)
  })
  expect_error(gr_segment(gr_example(), gr_segment_spec("store_putter")),
               class = "hr_store_inside_run")

  # gr_read(): a reader.
  hr_register("reader", "store_putter", signature = "one|1|none",
              fn = function(chunks, question, client, spec, trace) {
                put()
                new_answer("probe", "probe", question, character(0), trace)
              })
  expect_error(gr_read(gr_segment(gr_example()), "What was revenue?",
                       hr_mock_client(store_answer), list(reader = "store_putter")),
               class = "hr_store_inside_run")

  expect_length(runs(), 0L)
})

# ---- several writers ------------------------------------------------------------

test_that("writes of one uid, temporary files and several processes leave a readable store", {
  s <- store_tmp()
  tr <- store_run()
  uid <- hr_store_put(s, tr)
  # Two writes of the same file: the second leaves the first in place.
  parts <- harnessr:::store_run_parts(s, tr)
  expect_identical(harnessr:::store_write_run(s, parts), uid)
  expect_length(list.files(file.path(s$path, "runs")), 1L)
  # A temporary file left by a write that stopped part way is ignored.
  junk <- file.path(s$path, "runs", sprintf("%s.json.tmp-99999-%s", uid, uid))
  writeLines("{\"half", junk)
  expect_identical(hr_store_runs(s)$uid, uid)
  another <- hr_store_put(s, store_run("another"))
  expect_match(another, "^[0-9a-f]{64}$")
  expect_identical(nrow(hr_store_runs(s)), 2L)

  skip_if_not_installed("future")
  old_plan <- future::plan()
  on.exit(future::plan(old_plan), add = TRUE)
  future::plan(future::multisession, workers = 2)
  writer <- function(path, who) {
    future::future({
      for (i in 1:8) {
        cl <- harnessr::hr_mock_client(function(m, p) "ok")
        tr <- harnessr::hr_trace(run_id = sprintf("%s-%d", who, i))
        invisible(harnessr::hr_call(cl, sprintf("%s question %d", who, i), trace = tr))
        harnessr::hr_store_put(path, tr)
      }
      TRUE
    }, packages = "harnessr", seed = NULL)
  }
  a <- writer(s$path, "a")
  b <- writer(s$path, "b")
  seen <- integer(0)
  while (!(future::resolved(a) && future::resolved(b))) {
    seen <- c(seen, nrow(hr_store_runs(s)))
  }
  expect_true(future::value(a))
  expect_true(future::value(b))
  expect_true(all(diff(seen) >= 0))
  runs <- hr_store_runs(s)
  expect_identical(nrow(runs), 18L)
  expect_setequal(runs$run_id[grepl("^[ab]-", runs$run_id)],
                  c(sprintf("a-%d", 1:8), sprintf("b-%d", 1:8)))
  expect_length(list.files(file.path(s$path, "runs"), pattern = "tmp"), 1L)
})

# ---- readers --------------------------------------------------------------------

store_types <- function(df) vapply(df, function(v) class(v)[1], character(1))

test_that("the readers give the documented column types, with rows or without", {
  runs_types <- c(uid = "character", run_id = "character", parent_uid = "character",
                  supersedes = "character", name = "character", tags = "character",
                  started_utc = "POSIXct", utc_offset = "numeric", system = "character",
                  owner = "character", run_by = "character", purpose = "character",
                  approved_by = "character", calls = "integer", cached = "integer",
                  tokens_in = "integer", tokens_out = "integer", embed_tokens = "integer",
                  errors = "integer", budget_stop = "logical", stop_reason = "character",
                  spent_usd = "numeric", replayed_usd = "numeric", n_steps = "integer",
                  content = "character", mask = "logical", masked = "integer",
                  replayable = "logical", stored_utc = "POSIXct")
  steps_types <- c(uid = "character", step = "integer", label = "character",
                   kind = "character", ok = "logical", cached = "logical", model = "character",
                   served_model = "character", response_id = "character",
                   finish_reason = "character", started_utc = "POSIXct", ended_utc = "POSIXct",
                   seconds = "numeric", attempts = "integer", tokens_in = "integer",
                   tokens_out = "integer", budget_usd = "numeric", draw_scope = "character",
                   ledger_id = "character", replay_key = "character", prompt = "character",
                   response = "character", error = "character", detail = "character")
  scores_types <- c(bench_uid = "character", scorer = "character", cluster = "character",
                    item = "character", arm = "character", run = "integer",
                    draw_index = "integer", split = "character", correct = "logical",
                    outcome = "character", failure_kind = "character", tokens_in = "integer",
                    tokens_out = "integer", tokens_reasoning = "integer",
                    tokens_cached = "integer", usd = "numeric", usd_provenance = "character",
                    seconds = "numeric", ledger_id = "character", self_judged = "logical",
                    reportable = "logical", priced = "logical", as_of = "character",
                    certain = "logical")
  objects_types <- c(uid = "character", kind = "character", name = "character",
                     tags = "character", stored_utc = "POSIXct",
                     portable_sha256 = "character", rubric_sha256 = "character")
  s <- store_tmp()
  expect_identical(store_types(hr_store_runs(s)), runs_types)
  expect_identical(store_types(hr_store_steps(s)), steps_types)
  expect_identical(store_types(hr_store_scores(s)), scores_types)
  expect_identical(store_types(hr_store_objects(s)), objects_types)
  expect_identical(nrow(hr_store_runs(s)), 0L)

  hr_store_put(s, store_bench())
  tr <- store_run()
  trace_note <- harnessr:::trace_note
  trace_note(tr, "local.check", list(found = 2L))
  hr_store_put(s, tr)
  hr_store_put(s, hr_agreement(data.frame(a = c(1, 0, 1), b = c(1, 0, 0))))
  expect_identical(store_types(hr_store_runs(s)), runs_types)
  expect_identical(store_types(hr_store_steps(s, kind = "all")), steps_types)
  expect_identical(store_types(hr_store_scores(s)), scores_types)
  expect_identical(store_types(hr_store_objects(s)), objects_types)
  expect_identical(attr(hr_store_runs(s)$started_utc, "tzone"), "UTC")
  local <- hr_store_steps(s, kind = "local")
  expect_identical(local$kind, "local")
  expect_identical(jsonlite::parse_json(local$detail)$found, 2L)
  expect_true(all(hr_store_steps(s)$kind == "request"))
})

test_that("hr_store_runs() filters on columns and on the start time", {
  s <- store_tmp()
  hr_store_put(s, store_run("one"), tags = "x")
  hr_store_put(s, store_run("two"))
  expect_identical(nrow(hr_store_runs(s)), 2L)
  expect_identical(nrow(hr_store_runs(s, tags = "x")), 1L)
  expect_identical(nrow(hr_store_runs(s, calls = 1L, tags = c("x", NA))), 2L)
  expect_identical(nrow(hr_store_runs(s, since = "2000-01-01")), 2L)
  expect_identical(nrow(hr_store_runs(s, since = Sys.time() + 3600)), 0L)
  expect_error(hr_store_runs(s, nope = 1), class = "gr_bad_setting")
  expect_error(hr_store_runs(s, "x"), class = "gr_bad_setting")
  expect_error(hr_store_runs(s, since = "soon"), class = "gr_bad_setting")
})

test_that("a tags filter matches each tag a run was put with", {
  s <- store_tmp()
  a <- hr_store_put(s, store_run("one"), tags = c("nightly", "a"))
  b <- hr_store_put(s, store_run("two"), tags = c("nightly", "b"))
  c <- hr_store_put(s, store_run("three"), tags = "a, b")
  d <- hr_store_put(s, store_run("four"))
  expect_setequal(hr_store_runs(s, tags = "nightly")$uid, c(a, b))
  expect_identical(hr_store_runs(s, tags = "b")$uid, b)
  expect_identical(hr_store_runs(s, tags = "a, b")$uid, c)
  expect_setequal(hr_store_runs(s, tags = c("a", NA))$uid, c(a, d))
  expect_identical(nrow(hr_store_runs(s, tags = "nightly", calls = 2L)), 0L)
  expect_identical(nrow(hr_store_runs(s, tags = "none")), 0L)
})

test_that("hr_store_runs() reads 10,000 runs within the stated bound", {
  skip_on_cran()
  s <- store_tmp()
  parts <- harnessr:::store_run_parts(s, store_run("one"))
  head <- parts$head
  head$run_id <- "@@RUN@@"
  head$trace$run_id <- "@@RUN@@"
  head$uid <- "@@UID@@"
  hashed <- harnessr:::store_canonical(head[setdiff(names(head), harnessr:::.hr_store_unhashed)])
  full <- paste0(harnessr:::store_canonical(head), "\n")
  dir <- file.path(s$path, "runs")
  for (i in seq_len(10000)) {
    id <- sprintf("synthetic-%05d", i)
    uid <- digest::digest(gsub("@@RUN@@", id, hashed, fixed = TRUE), algo = "sha256",
                          serialize = FALSE)
    txt <- gsub("@@UID@@", uid, gsub("@@RUN@@", id, full, fixed = TRUE), fixed = TRUE)
    writeBin(charToRaw(txt), file.path(dir, paste0(uid, ".json")))
  }
  # The bound NEWS.md states: 60 seconds for 10,000 runs.
  took <- system.time(runs <- hr_store_runs(s))[["elapsed"]]
  expect_identical(nrow(runs), 10000L)
  expect_setequal(runs$run_id, sprintf("synthetic-%05d", 1:10000))
  expect_lt(took, 60)
})

test_that("no function a store reader or writer reaches calls readRDS()", {
  ns <- asNamespace("harnessr")
  seen <- character(0)
  todo <- c("hr_store", "hr_store_put", "hr_store_get", "hr_store_bench", "hr_store_runs",
            "hr_store_steps", "hr_store_scores", "hr_store_objects")
  while (length(todo)) {
    fn <- todo[1]
    todo <- todo[-1]
    if (fn %in% seen) next
    seen <- c(seen, fn)
    calls <- all.names(body(get(fn, envir = ns)))
    todo <- c(todo, setdiff(intersect(calls, ls(ns, all.names = TRUE)), seen))
    todo <- todo[vapply(todo, function(n) is.function(get(n, envir = ns)), logical(1))]
    expect_false(any(c("readRDS", "unserialize", "load", "lazyLoad") %in% calls), info = fn)
  }
  expect_true(all(c("envelope_read", "read_plain_json", "trace_from_json", "store_read_file",
                    "store_hashed_bytes") %in% seen))
})

# ---- creating a store twice, limits and the run index ---------------------------

test_that("a folder left by a store that was never finished opens", {
  dir <- withr::local_tempdir()
  half <- file.path(dir, "half")
  for (d in c("runs", "steps", "benches", "objects")) {
    dir.create(file.path(half, d), recursive = TRUE)
  }
  # The name another process writes store.json under before it is renamed.
  writeLines("{", file.path(half, ".tmp-store.json-99999"))
  expect_s3_class(hr_store(half), "hr_store")
  # A person's own folder is refused still, whatever its folders are called.
  own <- file.path(dir, "own")
  dir.create(file.path(own, "runs"), recursive = TRUE)
  writeLines("mine", file.path(own, "runs", "notes.txt"))
  expect_error(hr_store(own), class = "hr_store_not_store")
  file.rename(file.path(own, "runs", "notes.txt"), file.path(own, "steps"))
  expect_error(hr_store(own), class = "hr_store_not_store")
})

test_that("of two processes creating one store, the first to finish sets it", {
  dir <- withr::local_tempdir()
  # The other process, let in after the folders are made and before store.json.
  real <- harnessr:::utc_stamp
  path <- NULL
  first <- TRUE
  local_mocked_bindings(utc_stamp = function(...) {
    if (first) {
      first <<- FALSE
      hr_store(path, holds = "heldout")
    }
    real(...)
  }, .package = "harnessr")
  path <- file.path(dir, "a")
  expect_identical(hr_store(path)$holds, "heldout")
  first <- TRUE
  path <- file.path(dir, "b")
  expect_error(hr_store(path, holds = "runs"), class = "hr_store_settings_differ")
  expect_identical(hr_store(path)$holds, "heldout")
  expect_identical(list.files(path, pattern = "store", all.files = TRUE), "store.json")
})

test_that("a run or benchmark over a limit leaves no file behind", {
  s <- store_tmp()
  files <- function() list.files(s$path, recursive = TRUE, all.files = TRUE)
  before <- files()
  tr <- store_run("the private prompt")
  tr$meta$note <- strrep("x", 6e6)
  expect_error(hr_store_put(s, tr), "Nothing was written", class = "hr_file_too_large")
  expect_identical(files(), before)
  # The last run of a benchmark: the ones before it had been written.
  b <- store_bench()
  traces <- attr(b, "traces")
  traces[[length(traces)]]$meta$note <- strrep("x", 6e6)
  expect_error(hr_store_put(s, b), "Nothing was written", class = "hr_file_too_large")
  expect_identical(files(), before)
})

test_that("a put looks only at the headers it has not seen, and finds a changed one", {
  s <- store_tmp()
  real <- harnessr:::store_header_run_ids
  looked <- 0L
  local_mocked_bindings(store_header_run_ids = function(file) {
    looked <<- looked + 1L
    real(file)
  }, .package = "harnessr")
  for (i in 1:5) hr_store_put(s, store_run(paste("Question", i)))
  expect_identical(looked, 4L)
  # Another process's run is seen, and continued as its later snapshot.
  tr <- hr_trace(run_id = "caf\u00e9 \"one\"")
  cl <- hr_mock_client(store_answer)
  invisible(hr_call(cl, "First?", trace = tr))
  uid <- hr_store_put(s, tr)
  assign("store_run_ids", NULL, envir = harnessr:::hr_state)
  invisible(hr_call(cl, "Second?", trace = tr))
  later <- hr_store_put(s, tr)
  head <- jsonlite::read_json(store_file(s, "runs", later))
  expect_identical(head$supersedes, uid)
  # A header changed on disk is read again, and refused.
  store_bend(store_file(s, "runs", later), '"n_steps":')
  Sys.setFileTime(store_file(s, "runs", later), Sys.time() + 60)
  invisible(hr_call(cl, "Third?", trace = tr))
  expect_error(hr_store_put(s, tr), class = "hr_store_corrupt")
})

test_that("a masked store masks a run's name and tags, and refuses a record's", {
  key <- "sk-abcdefghijklmnopqrstuvwxyz0123456789"
  s <- store_tmp(mask = TRUE)
  has_key <- function() {
    files <- list.files(s$path, recursive = TRUE, full.names = TRUE)
    any(vapply(files, function(f) any(grepl(key, readLines(f, warn = FALSE), fixed = TRUE)),
               logical(1)))
  }
  tr <- store_run()
  uid <- hr_store_put(s, tr, name = paste("run", key), tags = c("a", key))
  expect_false(has_key())
  head <- jsonlite::read_json(store_file(s, "runs", uid))
  expect_identical(head$masked, 2L)
  expect_match(head$name, "^run ")
  # Put again, and put again as read back, it is the same run.
  expect_identical(hr_store_put(s, tr, name = paste("run", key), tags = c("a", key)), uid)
  expect_identical(hr_store_put(s, hr_store_get(s, uid), name = paste("run", key),
                                tags = c("a", key)), uid)
  bench <- store_bench()
  b <- hr_store_put(s, bench, name = key, tags = key)
  expect_false(has_key())
  expect_identical(hr_store_put(s, bench, name = key, tags = key), b)
  expect_identical(hr_store_put(s, hr_store_get(s, b), name = key, tags = key), b)
  h <- store_tmp(holds = "heldout", mask = TRUE)
  expect_error(hr_store_put(h, store_reference(), name = key), class = "hr_store_unmaskable")
  expect_error(hr_store_put(h, store_reference(), tags = key), class = "hr_store_unmaskable")
  expect_type(hr_store_put(h, store_reference(), name = "plain", tags = "t"), "character")
})

test_that("a later snapshot continues the copy with its own name and tags", {
  at <- 0
  real <- harnessr:::store_envelope
  # Each put a second after the one before, without waiting for it.
  local_mocked_bindings(store_envelope = function(...) {
    at <<- at + 1
    env <- real(...)
    env$stored_utc <- format(as.POSIXct("2026-01-01", tz = "UTC") + at, "%Y-%m-%dT%H:%M:%SZ")
    env
  }, .package = "harnessr")
  s <- store_tmp()
  cl <- hr_mock_client(store_answer)
  tr <- store_run("First?", cl)
  first <- hr_store_put(s, tr)
  named <- hr_store_put(s, tr, name = "x")
  tagged <- hr_store_put(s, tr, tags = "t")
  invisible(hr_call(cl, "Second?", trace = tr))
  second <- hr_store_put(s, tr)
  expect_identical(jsonlite::read_json(store_file(s, "runs", second))$supersedes, first)
  expect_setequal(hr_store_runs(s)$uid, c(second, named, tagged))
  later <- hr_store_put(s, tr, name = "x")
  expect_identical(jsonlite::read_json(store_file(s, "runs", later))$supersedes, named)
  # With no copy of its own name, it continues the latest one, as before.
  s2 <- store_tmp()
  tr <- store_run("First?", cl)
  first <- hr_store_put(s2, tr)
  invisible(hr_call(cl, "Second?", trace = tr))
  second <- hr_store_put(s2, tr, name = "y")
  expect_identical(hr_store_runs(s2)$uid, second)
})

test_that("a whole number no double holds in a run's meta reads back from the store digit for digit", {
  ticket <- "9833717013100181"
  tr <- hr_trace(meta = list(ticket = as_int64(ticket), small = as_int64(5), share = 1 / 3))
  store <- hr_store(withr::local_tempdir(), create = TRUE)
  uid <- hr_store_put(store, tr)
  expect_identical(hr_store_put(store, tr), uid)
  meta <- hr_store_get(store, uid)$meta
  expect_identical(meta[c("ticket", "small", "share")], list(ticket = ticket, small = 5L, share = 1 / 3))
  # The other readers of a trace, and a trace read and saved again.
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, path)
  for (from in list(path, as_json(tr), tr)) expect_identical(hr_trace_read(from)$meta$ticket, ticket)
  again <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(hr_trace_read(path), again)
  expect_identical(hr_trace_read(again)$meta$ticket, ticket)
  # A file that opens with a byte order mark is read as before.
  bytes <- readBin(path, "raw", file.size(path))
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), bytes), again)
  expect_identical(hr_trace_read(again)$meta$ticket, ticket)
})
