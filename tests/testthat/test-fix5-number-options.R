# The same work under options(OutDec = ","), under options(scipen = 100) and
# with neither: records, keys, prompts and files must not follow the way the
# session prints numbers.

number_options <- list(default = list(OutDec = ".", scipen = 0), comma = list(OutDec = ","),
                       wide = list(scipen = 100), sci = list(scipen = -9))

# What `f` returns in the default session, after checking that it returns the
# same under each other option.
same_everywhere <- function(f) {
  got <- lapply(number_options, function(o) {
    withr::with_options(o, suppressMessages(suppressWarnings(f())))
  })
  for (nm in names(got)[-1L]) expect_identical(got[[nm]], got$default, info = nm)
  got$default
}

no_quiet <- function(expr) suppressMessages(suppressWarnings(expr))
no_arms <- list(base = list(k = 1), alt = list(k = 2))
no_tasks <- stats::setNames(lapply(1:6, function(i) list(q = i)), letters[1:6])
no_unknown <- function(arm, task, seed, run_dir) list(correct = seed %% 2 == 0, spent_usd = NA_real_)
no_dir <- function(env = parent.frame()) withr::local_tempdir(.local_envir = env)

test_that("runs of unknown cost count toward the budget, and the record is the same", {
  got <- same_everywhere(function() {
    d <- no_dir()
    ex <- hr_experiment(no_arms, no_tasks, no_unknown, d, seeds = 1:2, max_usd = 2, run_usd = 0.35)
    mf <- jsonlite::fromJSON(file.path(d, "experiment.json"), simplifyVector = FALSE)
    list(rows = nrow(ex), spent = attr(ex, "spent_usd"), stopped = attr(ex, "stopped"),
         budget = mf$budget)
  })
  expect_identical(got$rows, 5L)
  expect_equal(got$spent, 1.75)
  expect_identical(got$stopped, "budget")
  # The text a session with no option set has always written.
  expect_identical(got$budget$run_usd, "0.35")
  expect_identical(got$budget$run_usd_log, list(list(after = 0L, run_usd = "0.35")))
})

test_that("runs of unknown cost count toward the budget with parallel workers", {
  skip_on_cran()
  ex <- withr::with_options(number_options$comma, no_quiet(
    hr_experiment(no_arms, no_tasks, no_unknown, no_dir(), seeds = 1L, max_usd = 2,
                  run_usd = 0.35, workers = 2)))
  expect_identical(nrow(ex), 5L)
  expect_equal(attr(ex, "spent_usd"), 1.75)
  expect_identical(attr(ex, "stopped"), "budget")
})

test_that("an experiment begun under one option goes on under another", {
  runner <- structure(function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = NA_real_),
                      details = list(temperature = 0.2, n = 100000, name = "m"))
  go <- function(d, n) {
    no_quiet(hr_experiment(no_arms, no_tasks[seq_len(n)], runner, d, seeds = 1L, max_usd = 2,
                           run_usd = 0.35))
  }
  for (first in names(number_options)) for (second in setdiff(names(number_options), first)) {
    d <- no_dir()
    withr::with_options(number_options[[first]], go(d, 1L))
    ex <- withr::with_options(number_options[[second]], go(d, 6L))
    expect_identical(nrow(ex), 5L, info = paste(first, second))
    expect_equal(attr(ex, "spent_usd"), 1.75, info = paste(first, second))
  }
})

test_that("an interrupted attempt keeps the most it can have cost", {
  got <- same_everywhere(function() {
    d <- no_dir()
    n <- 0
    runner <- function(arm, task, seed, run_dir) {
      n <<- n + 1
      if (n == 2) stop(structure(class = c("interrupt", "condition"),
                                 list(message = "cut", call = NULL)))
      list(correct = TRUE, spent_usd = 0.1)
    }
    go <- function(...) hr_experiment(no_arms, no_tasks[1:2], runner, d, seeds = 1L, max_usd = 9, ...)
    tryCatch(go(run_usd = 0.35), interrupt = function(e) NULL)
    f <- list.files(file.path(d, ".experiment-pending"), full.names = TRUE)
    list(held = jsonlite::fromJSON(f)$run_usd, spent = attr(go(run_usd = 0.5), "spent_usd"))
  })
  expect_identical(got$held, "0.35")
  expect_equal(got$spent, 0.35 + 4 * 0.1)
})

test_that("a sweep's arms keep their names and hashes", {
  build <- function(t) hr_arm("m", function(item, ctx) as.character(length(t)))
  got <- same_everywhere(function() {
    a <- hr_sweep(build, list(t = list(0.25, 1e5, 1 / 3, c(1e5, 0.5))))
    list(names(a), vapply(a, function(x) x$hash, ""))
  })
  expect_identical(got[[1L]], c("m:t=0.25", "m:t=100000", "m:t=0.3333333", "m:t=c(1e+05, 0.5)"))
  withr::with_options(list(digits = 3), {
    expect_identical(names(hr_sweep(build, list(t = c(0.25, 1 / 3)))), got[[1L]][c(1, 3)])
  })
})

test_that("a reference with numeric clusters and strata keeps its hash", {
  arm <- hr_arm("m", function(item, ctx) "a")
  ref <- function() {
    hr_reference(sprintf("i%d", 1:6), labels = rep(c("a", "b"), 3),
                 cluster = rep(c(100000, 0.1, 3), each = 2), split = "test",
                 strata = rep(c(0.5, 200000), 3))
  }
  got <- same_everywhere(function() list(ref()$cluster, ref()$strata, hr_hash(ref())))
  expect_identical(unname(got[[1L]]), rep(c("100000", "0.1", "3"), each = 2))
  bench <- no_quiet(hr_benchmark(arm, ref(), runs = 2, client = NULL))
  for (o in number_options) {
    now <- withr::with_options(o, no_quiet(hr_benchmark(arm, ref(), runs = 2, client = NULL)))
    expect_identical(attr(now, "reference_hash"), attr(bench, "reference_hash"))
    expect_identical(now$cluster, bench$cluster)
  }
})

test_that("a calibration record answers for the numeric key it was made with", {
  graded <- data.frame(score = rep(c(0.9, 0.1), 10), correct = rep(c(TRUE, FALSE), 10),
                       answerable = rep(c(TRUE, FALSE), c(15, 5)))
  for (version in c(1.5, 100000)) {
    key <- list(served_model = "m", version = version, task = "qa", format = "md",
                prompt_hash = "p", effort = NA, module = "i")
    cal <- no_quiet(hr_calibrate_signal("demo", graded, key, method = "none", seed = 1, B = 0))
    expect_true(same_everywhere(function() {
      isTRUE(as.logical(hr_calibration_valid(cal, key)))
    }))
    key$version <- 2.5
    expect_false(same_everywhere(function() {
      isTRUE(as.logical(hr_calibration_valid(cal, key)))
    }))
  }
})

test_that("numeric scores, ids, labels and signal values are stored alike", {
  score <- function(v, scale) {
    s <- hr_scores(data.frame(item_id = c(0.1, 2.5, 100000), rater_id = "r", value = v),
                   scale = scale)
    list(s$item_id, s$value)
  }
  expect_identical(same_everywhere(function() score(c(0.5, 1, 0.5), c("0.5", "1"))),
                   list(c("0.1", "2.5", "100000"), c("0.5", "1", "0.5")))
  expect_identical(same_everywhere(function() score(c(0.5, 1, 0.25), NULL))[[2L]],
                   c("0.5", "1", "0.25"))
  labels <- same_everywhere(function() {
    levels(harnessr:::baseline_labels(c(0.5, 100000, 0.5), 3L))
  })
  expect_identical(labels, c("0.5", "100000"))
  value <- same_everywhere(function() {
    tr <- hr_trace()
    hr_signal("a", c(0.25, 100000), tr)
    hr_signals(tr)$value
  })
  expect_identical(value, c("0.25", "100000"))
  fn <- function(item, output, label) nchar(output) > 100000 * 0.35
  same_everywhere(function() harnessr:::scorer_fn_sha256(fn))
})

test_that("a tool's numeric result reaches the model in the same text", {
  half <- hr_tool_fn(hr_tool("half", "Half.", list(type = "object",
                                                   properties = list(a = list(type = "number")))),
                     function(args) args$a / 2)
  sent <- same_everywhere(function() {
    cl <- hr_script_client(list(list(reply = "", tool_calls = list(
      list(id = "c1", name = "half", arguments = "{\"a\": 0.7}"))), "Done."))
    hr_tool_loop(cl, list(list(role = "user", content = "x")), half)
    m <- cl$calls()[[2L]]$messages
    m[[length(m)]]$content
  })
  expect_identical(sent, "0.35")

  ag_tool("probe_numbers", function(x, how = "value") c(0.35, x), "Numbers.",
          args = list(x = "number", how = list(type = "number", enum = list(0.5, 1))))
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg[["probe_numbers"]] <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  })
  fn <- harnessr:::ag_state$tools[["probe_numbers"]]$fn
  expect_identical(same_everywhere(function() fn(list(x = 2), list())$text), "[1] 0.35 2.00")
  expect_identical(same_everywhere(function() fn(list(x = 2, how = 3), list())$text),
                   "`how` must be one of \"0.5\", \"1\".")
})

test_that("a calibration arm keeps its folder name and its proposal", {
  arm <- same_everywhere(function() {
    harnessr:::ag_calibrate_arm_name(list(context.trigger_fraction = 0.55, tokens = 100000,
                                          rounds = 2L, tools.catalog = "bash_only"))
  })
  expect_identical(arm, paste0("context.trigger_fraction-0.55__tokens-1e_05__rounds-2__",
                               "tools.catalog-bash_only"))
  report <- list(comparisons = data.frame(arm = "a", label = "detected: better", estimate = 0.3,
                                          lower = 0.1, upper = 0.5),
                 rerun = list(estimate = 0), report = list(runs = 2L, n_items = 4L))
  props <- same_everywhere(function() {
    harnessr:::ag_calibrate_proposals(report, list(a = list(context.trigger_fraction = 0.55)),
                                      hr_config("automated"), NULL, 1:2)
  })
  expect_identical(props$proposed, "0.55")
  expect_false(grepl(",", props$current, fixed = TRUE))
  # A proposed value is the value that was tested, not a rounded one.
  few <- withr::with_options(list(digits = 3), {
    harnessr:::ag_calibrate_proposals(report, list(a = list(context.trigger_fraction = 0.55125)),
                                      hr_config("automated"), NULL, 1:2)
  })
  expect_identical(few$proposed, "0.55125")
})

test_that("numbers of a study table reach the prompt alike, and a recording replays", {
  tab <- data.frame(document = paste0("d", 1:2, ".pdf"), document_id = c("h1", "h2"),
                    status = "ok", duplicate_of = NA_character_, n_filled = 1L, n_unverified = 0L,
                    conflicts = NA_character_, ratio = c(1.234, 0.125), n = c(100000, 64),
                    stringsAsFactors = FALSE)
  write_up <- function(client) {
    gr_synthesise(tab, question = "Q?", outline = c(Findings = "what"), client = client,
                  cite_style = "marker")
  }
  reply <- "The ratio was 1.234 in one trial [study 1] and 0.125 in another [study 2]."
  got <- same_everywhere(function() {
    sent <- NULL
    s <- write_up(hr_mock_client(function(m, p) {
      sent <<- c(sent, vapply(m, function(x) x$content, ""))
      reply
    }))
    list(sent = sent, backed = s$figures$backed)
  })
  expect_true(any(grepl("ratio: 1.234", got$sent, fixed = TRUE)))
  expect_true(length(got$backed) > 0L && all(got$backed))
  rec <- no_quiet(write_up(hr_mock_client(function(m, p) reply)))
  text <- same_everywhere(function() write_up(hr_replay_client(rec$trace))$sections$text)
  expect_identical(text, rec$sections$text)
  expect_match(paste(text, collapse = " "), "1.234", fixed = TRUE)
})

test_that("numbers a model or a caller gives for a field are kept", {
  expect_identical(same_everywhere(function() {
    gr_field("Dose", "enum", values = c(0.5, 1, 100000))$values
  }), c("0.5", "1", "1e+05"))
  fields <- gr_fields(dose = gr_field("Dose given", "enum", values = c("0.5", "1", "2.5")),
                      note = gr_field("Effect", "string"))
  doc <- withr::local_tempfile(fileext = ".txt")
  writeLines("The dose was 0.5 mg daily. The effect was 0.35.", doc)
  got <- same_everywhere(function() {
    cl <- hr_mock_client(function(m, p) {
      paste0("{\"dose\":0.5,\"dose_quote\":\"The dose was 0.5 mg daily.\",",
             "\"note\":0.35,\"note_quote\":\"The effect was 0.35.\"}")
    })
    as.data.frame(gr_extract(doc, fields, "Doses", client = cl)$table)[c("dose", "note")]
  })
  expect_identical(got$dose, "0.5")
  expect_identical(got$note, "0.35")
})

test_that("a sheet with fractional numbers reads back whole", {
  decision <- c(rep("include", 6), rep("exclude", 30))
  screened <- structure(list(table = data.frame(document = sprintf("d%03d.pdf", seq_along(decision)),
                                                decision = decision, reason = "because")),
                        class = "gr_screening")
  bytes <- same_everywhere(function() {
    path <- withr::local_tempfile(fileext = ".csv")
    gr_reference(screened, n = 7, of = "stacked", seed = 1, blind = FALSE, path = path)
    list(rows = nrow(utils::read.csv(path, fileEncoding = "UTF-8-BOM")),
         bytes = readBin(path, "raw", file.size(path)))
  })
  expect_identical(bytes$rows, 13L)
  cells <- harnessr:::number_cells
  expect_identical(same_everywhere(function() cells(c(a = 0.2333, b = NA, c = 1e5, d = 1 / 3))),
                   c("0.2333", NA, "1e+05", as.character(1 / 3)))
  expect_identical(cells(as.Date("2026-01-02")), "2026-01-02")
  expect_identical(cells(c(TRUE, NA)), c("TRUE", NA))
  expect_identical(cells(3L), "3")
})

test_that("a fractional page is written with a point", {
  expect_identical(same_everywhere(function() harnessr:::page_text(c(1.5, 100000, NA, 3))),
                   c("1.5", "100000", NA, "3"))
})

test_that("the error about a changed margin names the registered margin in full", {
  d <- no_dir()
  go <- function(margin) {
    hr_experiment(no_arms, no_tasks[1:2], function(arm, task, seed, run_dir) TRUE, d, seeds = 1L,
                  contrasts = hr_contrast("alt", "base", margin = margin))
  }
  no_quiet(go(0.12345678))
  for (o in c(number_options, list(few = list(digits = 3)))) {
    withr::with_options(o, expect_error(go(0.2), "registered with margin 0.12345678;", fixed = TRUE,
                                        class = "hr_experiment_changed"))
  }
})

# The value of `f()` in a session with a decimal comma, and the warnings it gave.
no_comma <- function(f) {
  said <- character()
  value <- withr::with_options(list(OutDec = ","), withCallingHandlers(f(), warning = function(w) {
    said <<- c(said, conditionMessage(w))
    invokeRestart("muffleWarning")
  }))
  list(value = value, warnings = said)
}

test_that("a count with a comma for thousands gives no warning under a decimal comma", {
  probe <- structure(list(
    model = "m", context_window = 200000L, effective_window = 7500L,
    results = data.frame(length = c(8000L, 16000L), correct = c(TRUE, FALSE)),
    estimate_usd = 0.125, spent_usd = 0.024, stopped_at = 16000L, stop_reason = "recall",
    refused_at = NA_integer_, registered_as = NA_character_), class = "hr_window_probe")
  short <- probe
  short$effective_window <- NA_integer_
  short$stop_reason <- "budget"
  short$refused_at <- 32000L
  works <- list(
    function() hr_dialogue_check(n_facts = 5)$items,
    function() gr_condensation_check(n_facts = 5, n_documents = 1, paragraphs = 10)$items,
    function() capture.output(print(probe)),
    function() capture.output(print(short)),
    function() harnessr:::ag_report_tokens(list(tokens_in = 12000, tokens_cached = 1, tokens_cache_write = 2,
                                                tokens_out = 3000)))
  for (i in seq_along(works)) {
    got <- no_comma(works[[i]])
    expect_identical(got$warnings, character(), info = i)
    expect_identical(got$value, works[[i]](), info = i)
  }
  expect_match(capture.output(print(probe)), "Spent 0.024 US dollars (estimate 0.125)", fixed = TRUE, all = FALSE)
})

test_that("an event's detail is the same for a trace and its file, in every session", {
  tr <- hr_trace()
  hr_trace_event(tr, "compaction", strategy = "x", tokens_before = 100000, tokens_after = 5)
  hr_trace_event(tr, "setup", key = "k", value = c(1, 0.25, 10, 1e15, -0), source = "default")
  hr_trace_event(tr, "setup", key = "k", value = list(100000, "a"), source = "default")
  f <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  got <- same_everywhere(function() list(hr_trace_events(tr)$detail, hr_trace_events(f)$detail))
  expect_identical(got[[1]], got[[2]])
  expect_match(got[[1]][1], "tokens_before=100000;", fixed = TRUE)
  expect_match(got[[1]][2], "value=1,0.25,10,1e+15,0;", fixed = TRUE)
  expect_match(got[[1]][3], "100000", fixed = TRUE)
})

test_that("the reports write every number with a point", {
  tr <- hr_trace()
  harnessr:::trace_record(tr, "x", list(list(role = "user", content = "Q")),
                          list(ok = TRUE, text = "a", model = "gpt-4o-mini", elapsed_s = 1.25,
                               usage = list(input = 300L, output = 10L)))
  tr$steps[[1]]$elapsed_s <- 1.25
  hr_trace_event(tr, "setup", key = "k", value = c(1, 0.25, 100000), source = "default")
  page <- function() {
    f <- withr::local_tempfile(fileext = ".html")
    hr_trace_html(tr, f)
    readLines(f, encoding = "UTF-8")
  }
  got <- same_everywhere(page)
  expect_match(got, "0.25", fixed = TRUE, all = FALSE)
  expect_match(got, "$0.0000", fixed = TRUE, all = FALSE)
  expect_identical(no_comma(function() harnessr:::request_table(tr))$value, harnessr:::request_table(tr))
  chance <- data.frame(chance = c(0.25, NA))
  expect_identical(no_comma(function() harnessr:::figure_rows_shown(chance))$value$chance, c("0.25", NA))
})

test_that("the methods paragraph gives settings in full, with a point", {
  tr <- hr_trace()
  tr$steps <- list(list(kind = "local", label = "preflight", detail = list(
    reader = "retrieve", settings = list(min_score = 0.123456789, mmr = 0.5, cuts = c(0.1, 12.25), top_k = 8L))))
  harnessr:::trace_record(tr, "x", list(list(role = "user", content = "Q")),
                          list(ok = TRUE, text = "a", model = "m", usage = list(input = 3000L, output = 1000L)))
  text <- as.character(gr_methods_text(tr))
  expect_match(text, "min_score = 0.123456789; mmr = 0.5; cuts = 0.1, 12.25; top_k = 8", fixed = TRUE)
  expect_match(text, "3,000 prompt token(s)", fixed = TRUE)
  expect_identical(no_comma(function() as.character(gr_methods_text(tr))), list(value = text, warnings = character()))
  arm <- function(cut) hr_arm("m", function(item, ctx) "a", params = list(cut = cut))
  bench <- no_quiet(hr_benchmark(hr_sweep(arm, list(cut = c(0.123456789, 0.5)), name = c("a", "b")),
                                 hr_reference(c("i", "j"), labels = c("a", "b"), cluster = c("i", "j"),
                                              split = "test"),
                                 runs = 1, client = NULL))
  text <- as.character(gr_methods_text(bench))
  expect_match(text, "'a' (cut = 0.123456789)", fixed = TRUE)
  expect_identical(no_comma(function() as.character(gr_methods_text(bench)))$value, text)
})

test_that("a stage's settings and a refused revision's reason have a point", {
  work <- function() {
    list(harnessr:::stage_settings(list(bands = c(about = 0.1, over = 0.25)))$bands,
         harnessr:::figure_guard("The effect was -0.41 in one study.", "The effect was 0.41 in one study.")$reason)
  }
  got <- no_comma(work)$value
  expect_identical(got[[1]], "about=0.10, over=0.25")
  expect_match(got[[2]], "changed the sign of 0.41", fixed = TRUE)
})

test_that("a run records its settings in full, with a point", {
  cfg <- hr_config("automated", budget.max_usd = 2.123456789)
  got <- same_everywhere(function() {
    changed <- harnessr:::ag_settings_changed(cfg)
    list(harnessr:::ag_setup_text(c(0.25, 1234567.8)), harnessr:::ag_setup_text(list(0.25, "a")),
         changed$value[changed$setting == "budget.max_usd"],
         harnessr:::format_settings(list(a = 0.123456789, b = c(0.5, 12.25), c = TRUE)))
  })
  expect_identical(got[[1]], "0.25,1234567.8")
  expect_match(got[[2]], "^0.25,a *$")
  expect_identical(got[[3]], "2.123456789")
  expect_identical(got[[4]], "a=0.123456789, b=0.5+12.25, c=TRUE")
})

test_that("the methods paragraph writes very large and very small settings the same in every session", {
  tr <- hr_trace()
  tr$steps <- list(list(kind = "local", label = "preflight", detail = list(
    reader = "retrieve", settings = list(max_tokens = 100000, min_score = 1e-5, cuts = c(0.5, 1e5)))))
  text <- same_everywhere(function() as.character(gr_methods_text(tr)))
  expect_match(text, "max_tokens = 1e+05; min_score = 1e-05; cuts = 0.5, 1e+05", fixed = TRUE)
  arm <- function(cut) hr_arm("m", function(item, ctx) "a", params = list(cut = cut))
  told <- function(cuts) {
    ref <- hr_reference(c("i", "j"), labels = c("a", "b"), cluster = c("i", "j"), split = "test")
    arms <- hr_sweep(arm, list(cut = cuts), name = c("a", "b"))
    same_everywhere(function() as.character(gr_methods_text(hr_benchmark(arms, ref, runs = 1, client = NULL))))
  }
  expect_match(told(c(1e5, 1e-5)), "'a' (cut = 1e+05) and 'b' (cut = 1e-05)", fixed = TRUE)
  # A column that also holds a vector is text, with its numbers in full.
  expect_match(told(list(0.123456789, c(1, 2))), "'a' (cut = 0.123456789) and 'b' (cut = c(1, 2))", fixed = TRUE)
})

test_that("a stage records very large and very small settings the same in every session", {
  got <- same_everywhere(function() {
    list(harnessr:::stage_settings(list(max_tokens = 1e5, min_score = 1e-5, bands = c(about = 0.1, over = 0.25))),
         harnessr:::figure_guard("The change was -100,000 in one study.",
                                 "The change was 100,000 in one study.")$reason)
  })
  expect_identical(got[[1]], list(max_tokens = "1e+05", min_score = "1e-05", bands = "about=0.10, over=0.25"))
  expect_match(got[[2]], "changed the sign of 1e+05", fixed = TRUE)
})

test_that("why a moderator was cleared is the same text in every session", {
  used <- data.frame(study = 1:4, dose = c(0.1, 0.35, 0.2, 0.4), size = c(1, 1e5, 2, 1234567.891))
  claims <- data.frame(claim = c("a", "b"), moderator = c("dose", "size"), note = NA_character_)
  claims$.support <- list(1:2, 1:2)
  claims$.contradict <- list(3:4, 3:4)
  got <- same_everywhere(function() harnessr:::claims_moderators(claims, used))
  expect_identical(got$dropped$detail, c(
    "dose: its values overlap (0.1 to 0.35 supporting, 0.2 to 0.4 contradicting)",
    "size: its values overlap (1 to 1e+05 supporting, 2 to 1234567.891 contradicting)"))
  expect_match(got$claims$note[1], "(0.1 to 0.35 supporting", fixed = TRUE)
})

test_that("the audit report and the flow table are the same in every session", {
  saved <- function(name) readRDS(test_path("fixtures", "stages", paste0(name, ".rds")))
  screening <- saved("screening")
  screening$stopping <- list(target = 0.95, alpha = 0.05)
  left <- which(is.na(screening$table$duplicate_of %||% rep(NA, nrow(screening$table))))[1]
  screening$table$decision[left] <- NA
  screening$table$error[left] <- "not screened: the stopping rule held"
  synthesis <- saved("synthesis")
  synthesis$claims$claims$sign_p <- rep(0.0625, nrow(synthesis$claims$claims))
  flow <- same_everywhere(function() gr_flow(screening))
  expect_match(flow$note, "(recall target 0.95, alpha 0.05)", fixed = TRUE, all = FALSE)
  page <- same_everywhere(function() {
    f <- withr::local_tempfile(fileext = ".html")
    gr_audit_report(f, screening = screening, synthesis = synthesis, open = FALSE)
    # This line has the time the report was written.
    grep("Report written", readLines(f, encoding = "UTF-8"), value = TRUE, invert = TRUE, fixed = TRUE)
  })
  expect_match(page, "0.0625", fixed = TRUE, all = FALSE)
  expect_match(page, "recall target 0.95, alpha 0.05", fixed = TRUE, all = FALSE)
  expect_identical(same_everywhere(function() harnessr:::format_sign_p(c(0.0625, 1, NA))), c("0.0625", "1", "NA"))
})

test_that("a calibration's notes and its part of the report are the same in every session", {
  tab <- data.frame(document = sprintf("d%02d", 1:20), document_id = NA_character_,
                    decision = rep(c("include", "exclude"), 10), status = "ok",
                    duplicate_of = NA_character_, error = NA_character_)
  ref <- data.frame(document = tab$document, sampled_from = "all", human_decision = tab$decision)
  notes <- same_everywhere(function() {
    cal <- gr_calibrate(tab, ref, min_positives = 100000)
    cal$projected <- list(frame_n = 100000, lost = 3, lower = 1, upper = 9)
    old <- cal
    old$adequacy <- NULL
    list(cal$adequacy$note, gr_upgrade_stage(old)$adequacy$note,
         grep("excluded record", harnessr:::doc_plain_numbers(harnessr:::audit_calibration(cal)), value = TRUE))
  })
  expect_match(notes[[1]], "below the 1e+05 this calibration", fixed = TRUE)
  expect_match(notes[[2]], "below the 1e+05 this calibration", fixed = TRUE)
  expect_match(notes[[3]], "all 1e+05 excluded record", fixed = TRUE)
  bound <- same_everywhere(function() {
    list(gr_screen_sample_size(prevalence = 0.0015, frame_n = 1000)$note,
         harnessr:::screen_stop_when(0.95, 0.05)(
           lapply(1:200, function(i) list(duplicate_of = NA_character_, status = "ok", document = paste0("d", i))),
           stats::setNames(lapply(rep(c("include", "exclude"), c(20, 180)),
                                  function(d) list(notes = list(decision = d))), paste0("d", 1:200)), 240L))
  })
  expect_match(bound[[1]], "about 1.5 eligible records", fixed = TRUE)
  expect_match(bound[[2]], "recall below 0.95 rejected at p = 0[.][0-9]+, under 0.05")
})

test_that("the limit that stopped a read is named the same in every session", {
  ans <- list(notes = list(cost_cap_reached = 0.35), evidence = NULL)
  got <- same_everywhere(function() {
    list(harnessr:::partial_reasons(ans), harnessr:::limit_note(ans)$limit, harnessr:::fmt_usd(0.0012))
  })
  expect_identical(got, list("stopped at the $0.35 spending limit", "$0.35 spending limit", "0.0012"))
})

test_that("a refused request names its spending limit the same in every session", {
  got <- same_everywhere(function() {
    tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.35))
    request <- list(model = "m", label = "x", input_tokens = 100000, max_output = 5, worst_usd = 0.5)
    conditionMessage(harnessr:::governor_check(tr, request))
  })
  expect_match(got, "100000 prompt tokens", fixed = TRUE)
  expect_match(got, "of its $0.35 limit", fixed = TRUE)
})

# The digits option too, which format() reads where no digits are named.
same_with_digits <- function(f) {
  got <- same_everywhere(f)
  withr::with_options(list(digits = 3), expect_identical(suppressMessages(suppressWarnings(f())), got))
  got
}

test_that("a refused retry, a monitor's proposal and a cost finding are worded the same in every session", {
  for (o in c(number_options, list(few = list(digits = 3)))) {
    said <- withr::with_options(o, {
      tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 1500))
      tr$started <- Sys.time() - 1234.5
      gate <- list(model = "m", label = "x", input_tokens = 1, max_output = 1)
      suppressWarnings(harnessr:::retry_check(tr, gate, list(), wait = 1234.5))
    })
    expect_match(said$message, "the pause of 1234.5 seconds", fixed = TRUE)
    # Whole seconds have no decimals, so a slow machine does not matter.
    expect_match(said$message, "it has lasted [0-9]+([.][0-9])? seconds")
  }
  said <- same_with_digits(function() {
    runs <- data.frame(correct = rep(c(TRUE, FALSE, TRUE), c(19, 11, 10)), spent_usd = 0.0123, arm = "a",
                       task = "t", seed = 1:40, status = "done")
    list(hr_monitor(runs, mode = "propose")$proposals$hypothesis, hr_findings(runs)$findings)
  })
  expect_match(said[[1]], "the pass rate moved from 0.95 to 0.5.", fixed = TRUE)
  expect_match(said[[2]], "at 0.0123 US dollars a run", fixed = TRUE, all = FALSE)
})

test_that("a gate's reasons and an admission's reasons are worded the same in every session", {
  runs <- expand.grid(arm = c("new", "reference"), task = sprintf("t%02d", 1:12), stringsAsFactors = FALSE)
  runs <- cbind(runs, cluster = runs$task, seed = 1L, status = "done", spent_usd = 0.01,
                started = "2099-01-01T00:00:00Z",
                correct = !(runs$arm == "new" & runs$task %in% c("t01", "t02", "t03", "t04")))
  g <- same_with_digits(function() {
    p <- hr_propose("p", hr_contrast("new", "reference", margin = 0.125), "c", "h", max_usd = 5)
    hr_gate(p, runs)[c("reasons", "notes")]
  })
  expect_match(g$reasons, "the lower end of the interval, -0[.][0-9]{4}, is not above minus the margin, -0[.]125",
               all = FALSE)
  alt <- list(expertise = "skilled", epsilon = 0.1625, q = 0.05)
  got <- same_with_digits(function() {
    c(harnessr:::admit_alt(list(), alt)$reason,
      harnessr:::admit_alt(list(), utils::modifyList(alt, list(epsilon = 0.1, q = 0.0725)))$reason)
  })
  expect_match(got[[1]], "at epsilon 0.1625, above the rule of thumb 0.15", fixed = TRUE)
  expect_match(got[[2]], "at q = 0.0725, above its default 0.05", fixed = TRUE)
})

test_that("the notes of a design are worded the same in every session", {
  got <- same_with_digits(function() {
    c(harnessr:::design_size(0.3, 0.1234, 0.8, "gate", conf = 0.975)$note,
      hr_mdd(20, 20, p_disc = 0.115, icc = 0)$note)
  })
  expect_match(got[[1]], "give hr_gate() conf = 0.975", fixed = TRUE)
  expect_match(got[[2]], "about 2.3 discordant", fixed = TRUE)
})

test_that("the notes of an experiment's report are worded the same in every session", {
  tasks <- stats::setNames(lapply(1:6, function(i) list(i = i)), paste0("t", 1:6))
  arms <- list(a = list(usd = 0.0101), b = list(usd = 0.0202), c = list(usd = 0.0203))
  runner <- function(arm, task, seed, run_dir) {
    list(correct = (task$i + seed) %% 3 > 0, spent_usd = arm$usd * if (seed == 2) 3 else 1, seen = seed == 3)
  }
  ex <- suppressWarnings(hr_experiment(arms, tasks, runner, no_dir(), seeds = 1:3))
  notes <- same_with_digits(function() {
    hr_experiment_report(ex, "a", margin = 0.02125, B = 100, compare_at = "usd", accept = "seen")$notes
  })
  expect_match(notes, "at level 97.5%", fixed = TRUE, all = FALSE)
  expect_match(notes, "above the 2.125-point margin", fixed = TRUE, all = FALSE)
  expect_match(notes, "On average b spent 0[.][0-9]+ and a 0[.][0-9]+, of a budget of 0[.][0-9]+", all = FALSE)
})
