# test-core-store-none.R: a store created with content = "none". Planted
# text appears in no byte of the store, no replay key or content hash is
# written, the readers give the numbers a full store gives, replay and
# hr_bench_outputs() refuse, and records are refused.

none_tmp <- function(content = "none", env = parent.frame()) {
  dir <- withr::local_tempdir("store-none", .local_envir = env)
  hr_store(file.path(dir, "s"), content = content)
}

# Every marker planted below. Each is text that must not reach the store.
none_markers <- c(prompt = "PROMPTMARK", response = "RESPMARK", meta = "METAQMARK",
                  path = "PATHMARK", actor = "ACTORMARK", turn = "TURNMARK",
                  error = "ERRMARK", ledger = "LEDGERMARK",
                  config = "CONFIGMARK", label = "LABELMARK", outcome = "outcomemark",
                  version = "VERSIONMARK", scorer = "SCORERNAMEMARK",
                  rowname = "ROWMARK", detail = "DETAILMARK")

none_reply <- function(m, p) {
  last <- m[[length(m)]]$content
  if (grepl("FAILME", last, fixed = TRUE)) stop("ERRMARK: the provider failed")
  sprintf("RESPMARK reply to %s", last)
}

# A run with a marker in every place a run keeps text: the prompt and reply,
# meta (a question and a document path), every actor field, a conversation
# turn and its ledger, an error, a step label, a setting and, through a
# folded-in child trace, a step's `source`, and text under the keys of a
# local step's detail that the allowlist keeps for their numbers.
none_run <- function(cl) {
  tr <- hr_trace(meta = list(question = "METAQMARK: what was revenue?",
                             source = "/home/someone/PATHMARK.pdf"),
                 system = "ACTORMARK-system", owner = "ACTORMARK-owner",
                 run_by = "ACTORMARK-run-by", purpose = "ACTORMARK-purpose",
                 approved_by = "ACTORMARK-approver")
  invisible(hr_call(cl, "PROMPTMARK: what was revenue?", trace = tr, label = "LABELMARK"))
  invisible(hr_call(cl, "FAILME", trace = tr))
  conv <- hr_conversation(cl, trace = tr, ledger = TRUE)
  invisible(hr_say(conv, "TURNMARK: report every figure in euros."))
  hr_ledger_add(conv, "LEDGERMARK: figures in euros.", turns = 1)
  invisible(hr_say(conv, "TURNMARK: what was revenue?"))
  child <- hr_trace(meta = list(source = "/docs/PATHMARK-2.pdf", recipe = "PATHMARK-recipe"))
  invisible(hr_call(cl, "PROMPTMARK: and costs?", trace = child))
  harnessr:::trace_absorb(tr, child)
  harnessr:::trace_note(tr, "summarise", list(
    n = 3L, level = "DETAILMARK", turns = "DETAILMARK turn text",
    quotes = list(list(id = 1L, text = "DETAILMARK quote")), id = list(n = "DETAILMARK")))
  tr
}

none_bench <- function(cl) {
  ref <- hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
                      labels = c("Paris", "Lima", "N'Djamena", "Suva"),
                      cluster = c("a", "a", "b", "b"), split = "test")
  run <- function(item, ctx) {
    paste("outcomemark", ctx$call(paste0("PROMPTMARK capital of ", item))$text)
  }
  ask <- hr_arm("ask", run, version = "VERSIONMARK: Jane Doe's arm")
  ask2 <- hr_arm("ask2", run, derived_from = "ask", version = "VERSIONMARK 2")
  sc <- hr_scorer(function(item, output, label) {
    list(correct = grepl(label, output, fixed = TRUE), outcome = output)
  }, name = "SCORERNAMEMARK")
  hr_benchmark(list(ask, ask2), ref, runs = 5, client = cl, scorer = sc)
}

# Every file of a store, as text read from its bytes, named by its path.
none_files <- function(s) {
  files <- list.files(s$path, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  stats::setNames(vapply(files, function(f) rawToChar(readBin(f, "raw", file.size(f))),
                         character(1)), files)
}

# The 64-hex strings a store may hold: the uids of its files and the hashes
# the store computes over its own files. Each field is named here.
none_store_hashes <- function(s) {
  out <- character(0)
  for (f in list.files(s$path, pattern = "\\.json$", recursive = TRUE, full.names = TRUE)) {
    x <- jsonlite::parse_json(paste(readLines(f, warn = FALSE), collapse = "\n"))
    out <- c(out, unlist(x[c("uid", "parent_uid", "supersedes", "child_uids", "steps_sha256")]),
             unlist(lapply(x$children, function(k) k$content_uid)))
  }
  unique(as.character(out))
}

none_hex <- function(txt) unique(unlist(regmatches(txt, gregexpr("[0-9a-f]{64}", txt))))

none_setup <- function(env = parent.frame()) {
  local_registries(env)
  hr_register_model("none-priced", input_usd = 1, output_usd = 2,
                    context_window = 100000, max_output = 4000)
  hr_options(cache_dir = file.path(tempdir(), "CONFIGMARK"),
             api_base = "https://CONFIGMARK.example.com/v1")
  hr_backend_client(none_reply, model = "none-priced", id = "store-none-test")
}

test_that("hr_store(content = \"none\") makes a store; \"hashed\" and a heldout side are refused", {
  dir <- withr::local_tempdir("store-none")
  s <- hr_store(file.path(dir, "s"), content = "none")
  expect_identical(s$content, "none")
  meta <- jsonlite::parse_json(paste(readLines(file.path(s$path, "store.json")), collapse = ""))
  expect_identical(meta$content, "none")
  expect_identical(hr_store(s$path)$content, "none")
  expect_output(print(s), "content none")
  expect_error(hr_store(s$path, content = "full"), class = "hr_store_settings_differ")
  expect_error(hr_store(file.path(dir, "h"), content = "hashed"), class = "hr_store_not_yet")
  expect_false(dir.exists(file.path(dir, "h")))
  expect_error(hr_store(file.path(dir, "x"), content = "other"), class = "gr_bad_setting")
  expect_error(hr_store(file.path(dir, "held"), content = "none", holds = "heldout"),
               class = "hr_store_content_none")
  expect_false(dir.exists(file.path(dir, "held")))
})

test_that("planted text appears in no byte of a content = \"none\" store", {
  cl <- none_setup()
  tr <- none_run(cl)
  bench <- none_bench(cl)
  # Row names a caller set, such as a participant id.
  rownames(bench) <- paste0("ROWMARK-", seq_len(nrow(bench)))
  # Every marker is in the run or the benchmark, so the check below finds a
  # marker the store keeps.
  full <- none_tmp("full")
  hr_store_put(full, tr)
  hr_store_put(full, bench)
  full_txt <- paste(none_files(full), collapse = "\n")
  for (m in none_markers) expect_true(grepl(m, full_txt, fixed = TRUE), info = m)

  s <- none_tmp()
  uid <- hr_store_put(s, tr, name = "n", tags = "t")
  invisible(hr_call(cl, "PROMPTMARK: one more", trace = tr))
  later <- hr_store_put(s, tr, name = "n", tags = "t")
  expect_true(uid %in% hr_store_runs(s, all = TRUE)$supersedes)
  hr_store_put(s, bench)
  txt <- none_files(s)
  expect_gt(length(txt), 10L)
  for (m in none_markers) {
    expect_false(any(grepl(m, txt, fixed = TRUE)), info = m)
    expect_false(any(grepl(m, names(txt), fixed = TRUE)), info = m)
  }
  expect_false(any(grepl("capital of", txt, fixed = TRUE)))
  expect_false(any(grepl("Paris", txt, fixed = TRUE)))
})

test_that("no replay key or content hash is written to a content = \"none\" store", {
  cl <- none_setup()
  tr <- none_run(cl)
  bench <- none_bench(cl)
  full <- none_tmp("full")
  hr_store_put(full, tr)
  hr_store_put(full, bench)
  # A full store holds replay keys and the reference and arm hashes.
  expect_gt(length(setdiff(none_hex(none_files(full)), none_store_hashes(full))), 0L)

  s <- none_tmp()
  uid <- hr_store_put(s, tr)
  invisible(hr_call(cl, "PROMPTMARK: one more", trace = tr))
  hr_store_put(s, tr)
  hr_store_put(s, bench)
  found <- none_hex(none_files(s))
  allowed <- none_store_hashes(s)
  expect_gt(length(found), 0L)
  expect_identical(setdiff(found, allowed), character(0))
  for (k in Filter(Negate(is.null), lapply(tr$steps, function(st) st$replay_key))) {
    expect_false(k %in% found)
  }
  expect_false(attr(bench, "reference_hash") %in% found)
})

test_that("the readers give a full store's counts, tokens, costs and times", {
  cl <- none_setup()
  tr <- none_run(cl)
  bench <- none_bench(cl)
  full <- none_tmp("full")
  none <- none_tmp()
  for (s in list(full, none)) {
    hr_store_put(s, tr)
    hr_store_put(s, bench)
  }
  num <- c("calls", "cached", "tokens_in", "tokens_out", "embed_tokens", "errors", "n_steps",
           "spent_usd", "replayed_usd", "budget_stop", "utc_offset")
  a <- hr_store_runs(full)
  b <- hr_store_runs(none)
  expect_gt(sum(a$spent_usd), 0)
  expect_equal(b[num], a[num], tolerance = 1e-12)
  expect_identical(b$started_utc, a$started_utc)
  expect_identical(b$run_id, a$run_id)
  expect_true(all(is.na(b$owner)))
  expect_false(any(b$replayable))
  expect_identical(unique(b$content), "none")

  step_cols <- c("step", "kind", "ok", "cached", "model", "served_model", "finish_reason",
                 "started_utc", "ended_utc", "seconds", "attempts", "tokens_in", "tokens_out",
                 "budget_usd")
  sa <- hr_store_steps(full, kind = "all")
  sb <- hr_store_steps(none, kind = "all")
  expect_equal(sb[step_cols], sa[step_cols], tolerance = 1e-12)
  expect_true(all(is.na(sb$prompt) & is.na(sb$response) & is.na(sb$error) & is.na(sb$label) &
                    is.na(sb$replay_key)))

  score_cols <- c("cluster", "item", "arm", "run", "draw_index", "correct", "tokens_in",
                  "tokens_out", "usd", "seconds", "ledger_id", "reportable")
  ca <- hr_store_scores(full)
  cb <- hr_store_scores(none)
  expect_equal(cb[score_cols], ca[score_cols], tolerance = 1e-12)
  expect_true(all(is.na(cb$outcome)))

  bench_uid <- function(s) unique(stats::na.omit(hr_store_runs(s)$parent_uid))
  bench_a <- hr_store_bench(full, bench_uid(full))
  bench_b <- hr_store_bench(none, bench_uid(none))
  expect_equal(bench_b$usd, bench_a$usd, tolerance = 1e-12)
  expect_identical(bench_b$correct, bench_a$correct)
  sum_cols <- c("calls", "tokens_in", "tokens_out", "errors", "steps")
  expect_equal(hr_trace_summary(attr(bench_b, "trace"))[sum_cols],
               hr_trace_summary(attr(bench_a, "trace"))[sum_cols])
  expect_equal(attr(bench_b, "trace")$spent_usd, attr(bench_a, "trace")$spent_usd,
               tolerance = 1e-12)
  expect_equal(hr_report(bench_b)$accuracy$estimate, hr_report(bench_a)$accuracy$estimate)
  expect_identical(attr(bench_b, "reference_hash"), NA_character_)
  expect_false("hash" %in% names(attr(bench_b, "arms")))
  top <- function(s) hr_store_get(s, hr_store_runs(s, parent_uid = NA)$uid)
  expect_equal(hr_trace_summary(top(none))[sum_cols], hr_trace_summary(top(full))[sum_cols])
})

test_that("replay and hr_bench_outputs() refuse a run from a content = \"none\" store", {
  cl <- none_setup()
  s <- none_tmp()
  uid <- hr_store_put(s, none_run(cl))
  back <- hr_store_get(s, uid)
  expect_false(back$replayable)
  expect_identical(back$content, "none")
  expect_error(hr_replay_client(back), class = "hr_store_unreplayable")
  expect_error(hr_replay_client(back), class = "hr_trace_no_content")
  bu <- hr_store_put(s, none_bench(cl))
  b <- hr_store_bench(s, bu)
  expect_identical(attr(b, "trace")$content, "none")
  expect_error(hr_replay_client(attr(b, "trace")), class = "hr_store_unreplayable")
  expect_error(hr_bench_outputs(b), class = "hr_trace_no_content")
  expect_error(hr_bench_outputs(b, 1), class = "hr_trace_no_content")
  # The benchmark read back, put again, is the same benchmark.
  expect_identical(hr_store_put(s, b), bu)
})

test_that("a local step keeps the numbers of its detail and no text under a kept key", {
  cl <- none_setup()
  s <- none_tmp()
  back <- hr_store_get(s, hr_store_put(s, none_run(cl)))
  local <- Filter(function(st) identical(st$kind, "local") && !is.null(st$detail$level),
                  back$steps)
  expect_length(local, 0L)
  noted <- Filter(function(st) identical(st$kind, "local") && identical(st$detail$n, 3L),
                  back$steps)
  expect_length(noted, 1L)
  expect_identical(names(noted[[1]]$detail), "n")
})

test_that("a benchmark keeps derived_from only when it names an arm of the table", {
  cl <- none_setup()
  ref <- hr_reference(items = list(q1 = "France", q2 = "Peru"), labels = c("Paris", "Lima"),
                      cluster = c("a", "b"), split = "test")
  run <- function(item, ctx) ctx$call(paste("capital of", item))$text
  arms <- list(hr_arm("ask", run), hr_arm("ask2", run, derived_from = "DERIVEDMARK"),
               hr_arm("ask3", run, derived_from = "ask", version = "2.0.0"))
  expect_warning(bench <- hr_benchmark(arms, ref, runs = 5, client = cl), "DERIVEDMARK")
  s <- none_tmp()
  b <- hr_store_bench(s, hr_store_put(s, bench))
  expect_identical(attr(b, "arms")$derived_from, c(NA, NA, "ask"))
  expect_false("version" %in% names(attr(b, "arms")))
  expect_null(attr(b, "scorer"))
  expect_false(any(grepl("DERIVEDMARK", none_files(s), fixed = TRUE)))
})

test_that("a run or benchmark from a content = \"none\" store stays \"none\" in a full store", {
  cl <- none_setup()
  s <- none_tmp()
  full <- none_tmp("full")
  back <- hr_store_get(s, hr_store_put(s, none_run(cl)))
  u2 <- hr_store_put(full, back)
  b2 <- hr_store_get(full, u2)
  expect_false(b2$replayable)
  expect_identical(b2$content, "none")
  expect_error(hr_replay_client(b2), class = "hr_store_unreplayable")
  runs <- hr_store_runs(full)
  expect_identical(runs$content[runs$uid == u2], "none")
  expect_false(runs$replayable[runs$uid == u2])
  # A full trace put into the same full store is written as full.
  u3 <- hr_store_put(full, none_run(cl))
  expect_true(hr_store_get(full, u3)$replayable)

  bench <- hr_store_bench(s, hr_store_put(s, none_bench(cl)))
  bb <- hr_store_bench(full, hr_store_put(full, bench))
  expect_identical(attr(bb, "trace")$content, "none")
  expect_error(hr_replay_client(attr(bb, "trace")), class = "hr_store_unreplayable")
  runs <- hr_store_runs(full, parent_uid = unique(stats::na.omit(hr_store_runs(full)$parent_uid)))
  expect_true(all(runs$content == "none") && !any(runs$replayable))
})

test_that("the name and tags given to hr_store_put() are written as given", {
  cl <- none_setup()
  s <- none_tmp()
  uid <- hr_store_put(s, none_run(cl), name = "NAMEMARK", tags = c("TAGMARK", "t2"))
  runs <- hr_store_runs(s)
  expect_identical(runs$name[runs$uid == uid], "NAMEMARK")
  txt <- paste(none_files(s), collapse = "\n")
  expect_true(grepl("NAMEMARK", txt, fixed = TRUE))
  expect_true(grepl("TAGMARK", txt, fixed = TRUE))
})

test_that("a content = \"none\" store refuses every kind of record", {
  s <- none_tmp()
  r <- hr_rubric("Does the response give the reference's answer?",
                 anchors = c(pass = "States the same figure.", fail = "States another figure."))
  expect_error(hr_store_put(s, r), class = "hr_store_content_none")
  ag <- hr_agreement(data.frame(a = c(1, 0, 1, 1, 0, 1), b = c(1, 0, 0, 1, 0, 1)))
  expect_error(hr_store_put(s, ag), class = "hr_store_content_none")
  ref <- hr_reference(items = list(q1 = "France"), labels = "Paris", cluster = "a")
  expect_error(hr_store_put(s, ref), class = "hr_store_wrong_side")
  expect_length(list.files(file.path(s$path, "objects"), recursive = TRUE), 0L)
})

test_that("the allowlist gives a reason for every field it keeps", {
  keep <- harnessr:::.hr_store_none_keep
  for (sec in names(keep)) {
    v <- keep[[sec]]
    expect_type(v, "character")
    if (length(v)) {
      expect_false(is.null(names(v)), info = sec)
      expect_true(all(nzchar(names(v)) & nzchar(v)), info = sec)
    }
  }
  # Fields that hold text or a hash of it are on no list.
  listed <- unlist(lapply(keep, names), use.names = FALSE)
  for (f in c("prompt", "response", "error", "label", "replay_key", "source", "recipe",
              "question", "base_url", "schema_hash", "extra_body_hash", "api_base", "cache_dir",
              "api_headers", "why", "message", "outcome", "hash", ".client_id", "version",
              "scorer")) {
    expect_false(f %in% listed, info = f)
  }
})
