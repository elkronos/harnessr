# test-core-bench-file.R: hr_bench_save() and hr_bench_read(), a benchmark
# written to one JSON file and read back as the same benchmark.

# Five items in three clusters: one on the dev split, one with no label.
bf_ref <- function() {
  hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji", q5 = "Laos"),
               labels = c("Paris", "Lima", "N'Djamena", "Suva", NA),
               cluster = c("a", "a", "b", "b", "c"),
               split = c("test", "test", "test", "dev", "test"))
}

bf_client <- function() {
  capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva",
                Laos = "Vientiane")
  hr_mock_client(function(messages, params) {
    capitals[[sub("Capital of ", "", messages[[1]]$content)]]
  })
}

# Four arms: one records a signal on every run, one fails on Peru, and two
# from hr_sweep() record a setting of each type, one of them not finite. The
# arms without settings give the param columns NA of each type. The
# governor's call limit stops the last runs, so some rows are budget stops
# with refusals in their traces.
bf_bench <- function(max_calls = 60) {
  ask <- hr_arm("ask", function(item, ctx) {
    hr_signal("confidence", 0.5, trace = ctx$trace, item_id = item)
    ctx$call(paste0("Capital of ", item))$text
  })
  boom <- hr_arm("boom", function(item, ctx) {
    if (item == "Peru") stop("no answer for Peru")
    ctx$call(paste0("Capital of ", item))$text
  })
  make <- function(k, temp, flag, label) {
    hr_arm(paste0("sweep", k), function(item, ctx) ctx$call(paste0("Capital of ", item))$text,
           params = list(k = k))
  }
  grid <- data.frame(k = c(2L, 3L), temp = c(0.5, Inf), flag = c(TRUE, FALSE),
                     label = c("x", "y"), stringsAsFactors = FALSE)
  arms <- c(list(ask = ask, boom = boom), hr_sweep(make, grid))
  suppressWarnings(hr_benchmark(arms, bf_ref(), runs = 5, client = bf_client(),
                                split = c("test", "dev"),
                                governor = hr_governor(max_calls = max_calls)))
}

# A benchmark's attributes without its traces, which are environments and
# are compared field by field below.
bf_attrs <- function(b) {
  a <- attributes(b)
  a[setdiff(names(a), c("trace", "traces"))]
}

bf_roundtrip <- function(b) {
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f))
  hr_bench_save(b, f)
  hr_bench_read(f)
}

# The fields of a trace read back, all but `source`, with an environment
# among them (the effort state) as its fields.
bf_fields <- function(tr) {
  out <- mget(setdiff(ls(tr, all.names = TRUE), "source"), envir = tr)
  lapply(out, function(v) if (is.environment(v)) mget(sort(ls(v, all.names = TRUE)), envir = v) else v)
}

test_that("a benchmark comes back with its attributes, column types and NAs", {
  b <- bf_bench()
  # What the benchmark is meant to hold: failures, budget stops, unlabelled
  # items, the dev split, and param columns of each type with NAs.
  expect_true(all(c("error", "budget_stop", "wrong") %in% b$failure_kind))
  expect_true(anyNA(b$correct))
  expect_true(any(!b$reportable))
  expect_true(any(vapply(attr(b, "traces"), function(t) length(t$refusals) > 0, logical(1))))
  expect_identical(vapply(unclass(b)[c("param.k", "param.temp", "param.flag", "param.label")],
                          typeof, ""),
                   c(param.k = "integer", param.temp = "double", param.flag = "logical",
                     param.label = "character"))
  expect_true(all(vapply(unclass(b)[grep("^param\\.", names(b))], anyNA, logical(1))))
  expect_true(Inf %in% b$param.temp)
  # Doubles that are not finite numbers, and NA beside them.
  b$usd[1:4] <- c(NaN, Inf, -Inf, NA)

  back <- bf_roundtrip(b)
  expect_s3_class(back, "hr_bench")
  expect_identical(class(back), class(b))
  expect_identical(names(attributes(back)), names(attributes(b)))
  expect_identical(bf_attrs(back), bf_attrs(b))
  expect_identical(lapply(unclass(back), class), lapply(unclass(b), class))
  expect_identical(lapply(unclass(back), typeof), lapply(unclass(b), typeof))
  expect_identical(unclass(back)[names(b)], unclass(b)[names(b)])
  expect_identical(attr(back, "seed"), 1)
  expect_identical(attr(back, "runs"), 5L)
  expect_identical(attr(back, "split"), c("test", "dev"))
  expect_identical(attr(back, "arms"), attr(b, "arms"))
  expect_true(is.nan(back$usd[1]))
  expect_identical(back$usd[2:4], c(Inf, -Inf, NA))

  # Saved again, the rows and attributes are written as they were.
  f1 <- tempfile(fileext = ".json")
  f2 <- tempfile(fileext = ".json")
  on.exit(unlink(c(f1, f2)), add = TRUE)
  hr_bench_save(b, f1)
  hr_bench_save(back, f2)
  keep <- c("class", "attribute_order", "rows", "attributes")
  expect_identical(jsonlite::read_json(f2)[keep], jsonlite::read_json(f1)[keep])
})

test_that("row names, factors, a subset and a benchmark with no traces come back", {
  b <- bf_bench()
  sub <- b[c(7, 2, 30), ]
  back <- bf_roundtrip(sub)
  expect_identical(bf_attrs(back), bf_attrs(sub))
  expect_identical(.row_names_info(back, 0L), .row_names_info(sub, 0L))

  named <- b
  row.names(named) <- paste0("r", seq_len(nrow(b)))
  named$arm <- factor(named$arm, levels = c("sweep3", "ask", "boom", "sweep2", "unused"))
  named$arm[3] <- NA
  attr(named, "note") <- list(a = 1:2, b = list(c = NULL, d = c(x = "y")), e = NA_character_)
  back <- bf_roundtrip(named)
  expect_identical(bf_attrs(back), bf_attrs(named))
  expect_identical(back$arm, named$arm)

  # Canonical JSON writes a CRLF line end inside a string as LF.
  crlf <- b
  crlf$outcome[1] <- "Paris\r\nFrance"
  expect_identical(bf_roundtrip(crlf)$outcome[1], "Paris\nFrance")

  bare <- b
  attr(bare, "trace") <- NULL
  attr(bare, "traces") <- NULL
  back <- bf_roundtrip(bare)
  expect_identical(attributes(back), attributes(bare))
})

test_that("the traces come back as hr_trace_read() reads them, as records", {
  b <- bf_bench()
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f))
  hr_bench_save(b, f)
  back <- hr_bench_read(f)
  traces <- attr(back, "traces")
  expect_identical(names(traces), names(attr(b, "traces")))
  expect_identical(names(traces), back$ledger_id)
  for (tr in c(list(attr(back, "trace")), traces)) {
    expect_s3_class(tr, "hr_trace_saved")
    expect_identical(tr$source, basename(f))
  }
  # Each trace is what hr_trace_read() gives for the file hr_trace_save()
  # writes for it.
  g <- tempfile(fileext = ".json")
  on.exit(unlink(g), add = TRUE)
  originals <- c(list(attr(b, "trace")), unname(attr(b, "traces")))
  for (i in seq_along(originals)) {
    hr_trace_save(originals[[i]], g)
    expect_identical(bf_fields(c(list(attr(back, "trace")), unname(traces))[[i]]),
                     bf_fields(hr_trace_read(g)))
  }
  hr_trace_save(attr(b, "trace"), g)
  expect_identical(hr_trace_summary(attr(back, "trace")), hr_trace_summary(hr_trace_read(g)))
  # A record: nothing more is recorded on it.
  expect_error(hr_call(bf_client(), "Capital of Peru", trace = traces[[1]]),
               class = "gr_trace_readonly")
})

test_that("a benchmark read back gives the same report, signals, effort check and summary", {
  b <- bf_bench(max_calls = 500)
  back <- bf_roundtrip(b)
  expect_identical(hr_report(back, B = 200), hr_report(b, B = 200))
  sig <- hr_signals(b)
  expect_gt(nrow(sig), 0L)
  expect_identical(hr_signals(back), sig)
  expect_identical(hr_sweep_check(back), hr_sweep_check(b))

  # An escalation policy's raises are read from the run traces.
  ref <- hr_reference(sprintf("q%02d", 1:8), labels = rep("yes", 8),
                      cluster = sprintf("c%02d", rep(1:4, each = 2)), split = "test")
  cl <- hr_mock_client(function(m, p) {
    hard <- grepl("q0[12]", m[[1]]$content)
    if (grepl("first", m[[1]]$content) && hard) {
      return(gr_result(TRUE, "cut", finish_reason = "length"))
    }
    if (hard && identical(p$effort, "low")) "no" else "yes"
  })
  at <- function(name, effort) {
    hr_arm(name, function(item, ctx) {
      hr_call(ctx$client, paste("first", item), model = "gpt-5.6-luna", trace = ctx$trace,
              label = "task.draft", effort = effort)
      hr_call(ctx$client, paste("final", item), model = "gpt-5.6-luna", trace = ctx$trace,
              label = "task.final", effort = effort)$text
    })
  }
  eb <- suppressWarnings(hr_benchmark(list(at("low", "low"), at("high", "high"),
                                           at("escalate", hr_effort_escalate())),
                                      ref, runs = 5, client = cl,
                                      governor = hr_governor(max_calls = 500)))
  eback <- bf_roundtrip(eb)
  chk <- hr_effort_check(eb, "escalate", margin = 0.05, cost_test = FALSE, B = 200)
  expect_gt(chk$cost$escalations[chk$cost$arm == "escalate"], 0)
  expect_identical(hr_effort_check(eback, "escalate", margin = 0.05, cost_test = FALSE, B = 200),
                   chk)

  # The dialogue check counts summaries from the run traces.
  dchk <- hr_dialogue_check(n_facts = 3, n_lures = 1)
  reader <- hr_mock_client(function(messages, params) {
    paste("Noted.", paste(vapply(messages, function(m) m$content, ""), collapse = " "))
  })
  db <- suppressWarnings(hr_benchmark(dchk$arms, dchk$reference, runs = 1, client = reader,
                                      scorer = dchk$scorer))
  dback <- bf_roundtrip(db)
  expect_identical(hr_dialogue_summary(dchk, dback), hr_dialogue_summary(dchk, db))
})

test_that("a frozen benchmark read back gives the drift check the RDS route gives", {
  ref <- hr_reference(sprintf("q%03d", 1:12), labels = rep("yes", 12),
                      cluster = rep(sprintf("doc%02d", 1:4), each = 3), split = "test")
  client <- function(wrong) {
    hr_mock_client(function(messages, params) {
      if (messages[[1]]$content %in% wrong) "no" else "yes"
    })
  }
  arm <- hr_arm("echo", function(item, ctx) ctx$call(item)$text)
  frozen <- hr_benchmark(arm, ref, runs = 5, client = client("q002"))
  rds <- tempfile(fileext = ".rds")
  on.exit(unlink(rds))
  saveRDS(frozen, rds)
  via_rds <- readRDS(rds)
  via_file <- bf_roundtrip(frozen)
  run <- function(fz) {
    d <- hr_drift_check(fz, arm, client = client(c("q002", "q005", "q009")), reference = ref,
                        alert = 0.05, B = 300)
    d$live <- as.data.frame(unclass(d$live))[, c("item", "run", "correct", "outcome")]
    d
  }
  from_rds <- run(via_rds)
  expect_equal(from_rds$accuracy$change, -2 / 12)
  expect_identical(run(via_file), from_rds)
})

test_that("hr_bench_read() reads JSON text and refuses what is not a benchmark file", {
  b <- bf_bench()
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f))
  hr_bench_save(b, f)
  txt <- paste(readLines(f, encoding = "UTF-8"), collapse = "\n")
  back <- hr_bench_read(txt)
  expect_identical(bf_attrs(back), bf_attrs(b))
  expect_identical(attr(back, "trace")$source, "<text>")

  obj <- jsonlite::parse_json(txt)
  expect_identical(obj$format, "harnessr-bench")
  expect_identical(obj$hr_schema_version, 1L)
  write_obj <- function(o) {
    as.character(jsonlite::toJSON(o, auto_unbox = TRUE, null = "null", digits = NA))
  }
  # Fields of your own go under `extra`, which the reader ignores.
  expect_identical(bf_attrs(hr_bench_read(write_obj(c(obj, list(extra = list(by = "me")))))),
                   bf_attrs(b))
  # Unknown fields anywhere else are refused.
  expect_error(hr_bench_read(write_obj(c(obj, list(note = "x")))),
               class = "hr_file_unknown_field")
  bad <- obj
  bad$rows$columns[[1]]$unit <- "m"
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_unknown_field")
  bad <- obj
  bad$attributes[[1]]$value$extra <- 1
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_unknown_field")
  bad <- obj
  bad$traces$extra <- 1
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_unknown_field")
  # A newer version, another format, a value of the wrong type, a column of
  # the wrong length.
  newer <- obj
  newer$hr_schema_version <- 2L
  err <- expect_error(hr_bench_read(write_obj(newer)), class = "hr_file_newer")
  expect_identical(err$found, 2L)
  other <- obj
  other$format <- "harnessr-rubric"
  expect_error(hr_bench_read(write_obj(other)), class = "hr_file_wrong_format")
  bad <- obj
  bad$rows$columns[[4]]$values[[1]] <- "one"
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_invalid")
  bad <- obj
  bad$rows$columns[[1]]$values <- bad$rows$columns[[1]]$values[-1]
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_invalid")
  bad <- obj
  bad$class <- list("data.frame")
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_invalid")
  bad <- obj
  bad$traces$values[[1]] <- list(steps = list())
  expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_invalid")
  # Attribute names R treats specially are refused, not applied.
  specials <- list(dim = list(type = "integer", values = list(1L, length(b))),
                   dim = list(type = "integer", values = list(7L)),
                   dimnames = list(type = "null"),
                   levels = list(type = "character", values = list("a")),
                   tsp = list(type = "double", values = list(1, 2, 3)))
  for (i in seq_along(specials)) {
    bad <- obj
    nm <- names(specials)[[i]]
    bad$attributes <- c(bad$attributes, list(list(name = nm, value = specials[[i]])))
    bad$attribute_order <- c(bad$attribute_order, list(nm))
    expect_error(hr_bench_read(write_obj(bad)), class = "hr_file_invalid", info = nm)
  }
  bad <- obj
  bad$traces$values[[1]] <- "{\"steps\": 3}"
  expect_error(hr_bench_read(write_obj(bad)), class = "gr_replay_unreadable")
  # An RDS file, a missing file, a URL.
  rds <- tempfile(fileext = ".rds")
  on.exit(unlink(rds), add = TRUE)
  saveRDS(b, rds)
  expect_error(hr_bench_read(rds), class = "hr_file_rds")
  expect_error(hr_bench_read(tempfile()), class = "hr_file_unreadable")
  expect_error(hr_bench_read("https://example.org/bench.json"), class = "hr_file_url")
  expect_error(hr_bench_read(list()), class = "hr_file_error")
})

test_that("no function the reader or the writer reaches calls readRDS()", {
  ns <- asNamespace("harnessr")
  seen <- character(0)
  todo <- c("hr_bench_read", "hr_bench_save")
  while (length(todo)) {
    fn <- todo[1]
    todo <- todo[-1]
    if (fn %in% seen) next
    seen <- c(seen, fn)
    calls <- all.names(body(get(fn, envir = ns)))
    todo <- c(todo, setdiff(intersect(calls, ls(ns, all.names = TRUE)), seen))
    todo <- todo[vapply(todo, function(n) is.function(get(n, envir = ns)), logical(1))]
    expect_false(any(c("readRDS", "unserialize", "load", "lazyLoad") %in% calls),
                 info = fn)
  }
  expect_true(all(c("envelope_read", "read_plain_json", "trace_from_json", "bench_from_file") %in%
                    seen))
})

test_that("values a benchmark file has no type for are refused before anything is written", {
  b <- bf_bench()
  f <- tempfile(fileext = ".json")
  dated <- b
  dated$when <- as.Date("2026-11-30")
  expect_error(hr_bench_save(dated, f), class = "hr_bench_unsupported")
  odd <- b
  attr(odd, "fn") <- function() 1
  expect_error(hr_bench_save(odd, f), class = "hr_bench_unsupported")
  expect_false(file.exists(f))
  # A factor with an NA level: the reader takes only strings as levels.
  na_level <- b
  na_level$z <- factor(rep(c("a", NA, "b", "a"), length.out = nrow(b)), exclude = NULL)
  expect_true(anyNA(levels(na_level$z)))
  expect_error(hr_bench_save(na_level, f), class = "hr_bench_unsupported")
  expect_false(file.exists(f))
  # Attributes R treats specially on a data frame.
  specials <- list(dim = c(1L, length(b)), levels = "x", tsp = c(1, length(b), 1))
  for (a in names(specials)) {
    special <- b
    attr(special, a) <- specials[[a]]
    expect_error(hr_bench_save(special, f), class = "hr_bench_unsupported", info = a)
    expect_false(file.exists(f))
  }
  expect_error(hr_bench_save(as.data.frame(unclass(b)), f), class = "hr_bad_bench")
  expect_error(hr_bench_save(b, NA_character_), class = "gr_bad_setting")
  # The writer holds to the reader's limit, 256 MB: past it, nothing is
  # written.
  expect_identical(harnessr:::.hr_bench_max_bytes, 256 * 1024^2)
  local_mocked_bindings(.hr_bench_max_bytes = 2000)
  expect_error(hr_bench_save(b, f), class = "hr_file_too_large")
  expect_false(file.exists(f))
})

test_that("with mask_secrets on, the traces in the file are masked and the rows are not", {
  key <- paste0("sk-", strrep("a", 40))
  ref <- hr_reference(list(q1 = "France"), labels = "Paris", cluster = "a", split = "test")
  cl <- hr_mock_client(function(m, p) "Paris")
  arm <- hr_arm("leak", function(item, ctx) {
    ctx$call(paste("Capital of", item, "key", key))
    key
  })
  b <- suppressWarnings(hr_benchmark(arm, ref, runs = 1, client = cl))
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  hr_options(mask_secrets = TRUE)
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  hr_bench_save(b, f)
  txt <- paste(readLines(f), collapse = "\n")
  obj <- jsonlite::parse_json(txt)
  for (tr in c(list(obj$trace), obj$traces$values)) {
    expect_false(grepl(key, tr, fixed = TRUE))
    expect_gt(jsonlite::parse_json(tr)$masked, 0L)
  }
  back <- hr_bench_read(f)
  expect_identical(back$outcome, b$outcome)
  expect_gt(attr(back, "traces")[[1]]$masked_at_save, 0L)
})
