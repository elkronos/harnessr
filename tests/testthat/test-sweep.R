# test-sweep.R: hr_sweep(), the param.* columns and the hr_same_config
# warning of hr_benchmark(), and hr_sweep_check().

local_quiet <- function(env = parent.frame()) {
  old <- hr_options(verbose = FALSE, embedder = "lexical")
  withr::defer(hr_options(old), envir = env)
}
sweep_ref <- function() {
  gr_qa_reference(questions = c(revenue = "What was revenue in 2024?"),
                  documents = gr_example(), answers = list("45.2 million"), split = "test")
}
sweep_client <- function() hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
bench_quiet <- function(arms, runs = 5) {
  hr_benchmark(arms, sweep_ref(), runs = runs, client = sweep_client(),
               scorer = gr_scorer_answer())
}

# --- hr_sweep -----------------------------------------------------------------

test_that("hr_sweep() builds one arm per row of a recipe arm's settings", {
  local_quiet()
  arms <- hr_sweep(gr_arm("needle"), list(top_k = c(2, 4)))
  expect_named(arms, c("needle:top_k=2", "needle:top_k=4"))
  expect_true(all(vapply(arms, inherits, logical(1), "hr_arm")))
  expect_identical(arms[[1]]$params$top_k, 2)
  expect_identical(attr(arms[[2]], "hr_settings"), list(recipe = "needle", top_k = 4))
  # Settings the base arm already had are kept, and a row overrides them.
  base <- gr_arm("needle", list(max_tokens = 300))
  arms <- hr_sweep(base, data.frame(top_k = 3))
  expect_identical(arms[[1]]$params$max_tokens, 300)
  expect_identical(arms[[1]]$params$top_k, 3)
  # A recipe column replaces the recipe.
  arms <- hr_sweep(gr_arm("needle"), list(recipe = c("needle", "fast")))
  expect_identical(vapply(arms, function(a) a$params$recipe, ""),
                   c("needle:recipe=needle" = "needle", "needle:recipe=fast" = "fast"))
})

test_that("hr_sweep() takes a function of the grid's columns", {
  local_quiet()
  arms <- hr_sweep(function(top_k, max_tokens) {
    gr_arm("needle", list(top_k = top_k, max_tokens = max_tokens))
  }, expand.grid(top_k = c(2, 8), max_tokens = c(200, 300)))
  expect_length(arms, 4L)
  expect_identical(names(arms)[4], "needle:top_k=8,max_tokens=300")
  # A hand-written arm records the row as its settings.
  arms <- hr_sweep(function(prompt) {
    hr_arm("ask", function(item, ctx) ctx$call(paste(prompt, item))$text)
  }, list(prompt = c("Briefly:", "In detail:")))
  expect_identical(attr(arms[[2]], "hr_settings"), list(prompt = "In detail:"))
  expect_false(identical(arms[[1]]$hash, arms[[2]]$hash))
})

test_that("hr_sweep() names the known settings when a column is not one", {
  local_quiet()
  err <- tryCatch(hr_sweep(gr_arm("needle"), list(topk = 2)), error = identity)
  expect_s3_class(err, "hr_unknown_setting")
  expect_match(conditionMessage(err), "'topk' is not a setting", fixed = TRUE)
  expect_match(conditionMessage(err), "top_k", fixed = TRUE)
  expect_match(conditionMessage(err), "recipe", fixed = TRUE)
  err <- tryCatch(hr_sweep(function(top_k) gr_arm("needle", list(top_k = top_k)),
                           list(top_k = 2, mmr = 0.5)), error = identity)
  expect_s3_class(err, "hr_unknown_setting")
  expect_match(conditionMessage(err), "Known settings: top_k.", fixed = TRUE)
  # An arm from hr_arm() alone records no settings to override.
  plain <- hr_arm("plain", function(item, ctx) "x")
  expect_error(hr_sweep(plain, list(top_k = 2)), class = "hr_bad_arm")
  # A chain is swept by path; a step with no schema has no settings to sweep.
  ch <- hr_chain(s = hr_step("s", function(input, ctx) input), name = "c")
  err <- tryCatch(hr_sweep(ch, list(s.k = 1:2)), error = identity)
  expect_s3_class(err, "hr_bad_arm")
  expect_s3_class(err, "hr_unknown_setting")
  expect_match(conditionMessage(err), "'s.k' is not a setting of arm 'c'", fixed = TRUE)
  swept <- hr_sweep(function(k) hr_chain(s = hr_step("s", function(input, ctx) input),
                                         name = "c", version = as.character(k)),
                    list(k = 1:2))
  expect_length(swept, 2L)
  expect_error(hr_sweep(function(top_k) "not an arm", list(top_k = 2)), class = "hr_bad_arm")
  expect_error(hr_sweep(gr_arm("needle"), data.frame()), class = "hr_bad_arm")
  expect_error(hr_sweep(gr_arm("needle"), list(top_k = 1:2), name = c("a", "b", "c")),
               class = "hr_bad_arm")
})

test_that("hr_sweep() collapses rows that build the same configuration, with a message", {
  local_quiet()
  held <- gr_recipes("needle")$read$top_k
  expect_message(arms <- hr_sweep(gr_arm("needle"), list(top_k = c(held, held, 3))),
                 class = "hr_sweep_collapsed")
  expect_length(arms, 2L)
  # A function that ignores a column builds one arm for every value of it.
  expect_message(arms <- hr_sweep(function(top_k) {
    hr_arm("same", function(item, ctx) "x")
  }, list(top_k = 1:3)), "2 of 3 rows", class = "hr_sweep_collapsed")
  expect_named(arms, "same:top_k=1")
  # The message is shown whatever `verbose` says.
  expect_message(hr_sweep(gr_arm("needle"), list(top_k = c(4, 4))), "dropped")
})

test_that("hr_sweep() names arms by prefix or one per row", {
  local_quiet()
  expect_named(hr_sweep(gr_arm("needle"), list(top_k = 2:3), name = "k"),
               c("k:top_k=2", "k:top_k=3"))
  expect_named(hr_sweep(gr_arm("needle"), list(top_k = 2:3), name = c("low", "high")),
               c("low", "high"))
  expect_named(hr_sweep(gr_arm("needle"), list(top_k = 2), name = "only"), "only")
  # A list column carries values that are not single values.
  arms <- hr_sweep(gr_arm("fast"), data.frame(clean = I(list("standard", c("page_numbers",
                                                                           "references")))))
  expect_identical(arms[[2]]$params$clean, c("page_numbers", "references"))
  expect_match(names(arms)[2], "clean=c(\"page_numbers\", \"references\")", fixed = TRUE)
})

# --- hr_benchmark: param columns and hr_same_config ---------------------------

test_that("hr_benchmark() adds a param column per recorded setting", {
  local_quiet()
  arms <- c(hr_sweep(gr_arm("needle"), list(top_k = c(2, 3))),
            list(plain = hr_arm("plain", function(item, ctx) "45.2 million")))
  bench <- bench_quiet(arms)
  expect_true(all(c("param.recipe", "param.top_k") %in% names(bench)))
  expect_identical(unique(bench$param.top_k[bench$arm == "needle:top_k=3"]), 3)
  expect_true(all(is.na(bench$param.top_k[bench$arm == "plain"])))
  agg <- aggregate(correct ~ param.top_k, bench, mean)
  expect_identical(agg$param.top_k, c(2, 3))
  # Arms that record nothing add no columns.
  b2 <- bench_quiet(list(hr_arm("plain", function(item, ctx) "45.2 million")))
  expect_false(any(startsWith(names(b2), "param.")))
})

test_that("hr_benchmark() warns hr_same_config for arms that resolve alike", {
  local_quiet()
  held <- gr_recipes("needle")$read$top_k
  arms <- list(gr_arm("needle", name = "a"), gr_arm("needle", list(top_k = held), name = "b"))
  expect_warning(bench_quiet(arms), class = "hr_same_config")
  plain <- function(nm) hr_arm(nm, function(item, ctx) "45.2 million")
  expect_warning(bench_quiet(list(plain("x"), plain("y"))), "'x' and 'y'",
                 class = "hr_same_config")
  # Different settings: no warning.
  arms <- list(gr_arm("needle", list(top_k = 2), name = "a"),
               gr_arm("needle", list(top_k = 3), name = "b"))
  expect_no_warning(bench_quiet(arms))
})

test_that("a setting held by a helper closure keeps arms apart", {
  local_quiet()
  # The run function reads only `ask`; the prompt is in ask's environment.
  mk <- function(prefix) {
    ask <- function(item, ctx) ctx$call(paste(prefix, item))$text
    function(item, ctx) ask(item, ctx)
  }
  arms <- list(hr_arm("one", mk("Answer in one word:")),
               hr_arm("long", mk("Explain at length:")))
  expect_no_warning(bench_quiet(arms))
  same <- list(hr_arm("a", mk("Briefly:")), hr_arm("b", mk("Briefly:")))
  expect_warning(bench_quiet(same), class = "hr_same_config")
  expect_no_message(swept <- hr_sweep(function(prefix) hr_arm("p", mk(prefix)),
                                      list(prefix = c("Answer in one word:",
                                                      "Explain at length:"))))
  expect_length(swept, 2L)
  # A helper that calls itself does not loop.
  rec <- function(prefix) {
    ask <- function(item, ctx, n = 0) if (n > 0) ask(item, ctx, n - 1) else
      ctx$call(paste(prefix, item))$text
    function(item, ctx) ask(item, ctx)
  }
  expect_length(hr_sweep(function(prefix) hr_arm("r", rec(prefix)),
                         list(prefix = c("A:", "B:"))), 2L)
})

# --- hr_sweep_check -----------------------------------------------------------

test_that("hr_sweep_check() reports a setting that changed nothing sent", {
  local_quiet()
  # `fast` sends the whole document in one request, so top_k is not used.
  bench <- bench_quiet(hr_sweep(gr_arm("fast"), list(top_k = c(2, 8))))
  chk <- hr_sweep_check(bench)
  expect_identical(nrow(chk), 1L)
  expect_identical(chk$arm, "fast:top_k=8")
  expect_identical(chk$same_as, "fast:top_k=2")
  expect_identical(chk$runs, 5L)
  expect_identical(chk$requests, 5L)
  expect_identical(chk$settings, "top_k: 2 vs 8")
})

test_that("hr_sweep_check() finds nothing when a setting changed the requests", {
  local_quiet()
  bench <- bench_quiet(hr_sweep(gr_arm("fast"), list(temperature = c(0, 1))))
  chk <- hr_sweep_check(bench)
  expect_identical(nrow(chk), 0L)
  expect_named(chk, c("arm", "same_as", "runs", "requests", "settings"))
  # Arms that sent no request are not reported.
  none <- bench_quiet(list(hr_arm("a", function(item, ctx) "45.2 million"),
                           hr_arm("b", function(item, ctx) "45.2 million.")))
  expect_identical(nrow(hr_sweep_check(none)), 0L)
  expect_error(hr_sweep_check(data.frame(arm = "a")), class = "gr_bad_setting")
})

test_that("a 64-bit integer column of a grid is swept as its values", {
  arms <- function(f) hr_sweep(gr_arm("needle"), data.frame(top_k = f(c(2, 8))))
  expect_identical(names(arms(as_int64)), names(arms(as.numeric)))
  expect_match(names(arms(as_int64)), "top_k=[28]$")
  listed <- hr_sweep(gr_arm("needle"), list(top_k = as_int64(c(2, 8))))
  expect_identical(names(listed), names(arms(as.numeric)))
})

test_that("settings that agree to seven digits are swept under names that tell them apart", {
  arm <- function(v, k = 1) hr_arm("x", function(item, ctx) v, params = list(k = k))
  close <- c(0.12345671, 0.12345672, 0.5)
  expect_identical(names(hr_sweep(arm, list(v = close))), c("x:v=0.12345671", "x:v=0.12345672", "x:v=0.5"))
  expect_identical(names(hr_sweep(arm, list(v = close[1:2]), name = "y")), c("y:v=0.12345671", "y:v=0.12345672"))
  # Fifteen digits are not always enough, in one value or in several.
  near <- c(0.1, 0.1 + 2^-56)
  expect_length(unique(names(hr_sweep(arm, list(v = near)))), 2L)
  expect_length(unique(names(hr_sweep(arm, list(v = list(c(near[1], 1), c(near[2], 1)))))), 2L)
  bench <- structure(data.frame(arm = c("a", "b"), param.v = close[1:2], param.k = 1:2),
                     class = c("hr_bench", "data.frame"))
  expect_identical(harnessr:::sweep_setting_diff(bench, c("param.v", "param.k"), "b", "a"),
                   "v: 0.12345671 vs 0.12345672; k: 1 vs 2")
  # Names given by hand are not changed.
  expect_error(hr_sweep(arm, list(v = close[1:2]), name = c("a", "a")), "repeated: a", class = "hr_bad_arm")
})

test_that("a date that was swept is a date in the benchmark's column, as text", {
  local_quiet()
  arm <- function(d) hr_arm("x", function(item, ctx) format(d))
  col <- function(d) unique(bench_quiet(hr_sweep(arm, data.frame(d = d)))$param.d)
  expect_identical(col(as.Date("2026-01-01") + 0:1), c("2026-01-01", "2026-01-02"))
  expect_identical(col(as.POSIXct("2026-01-01 10:30:00", tz = "UTC")), "2026-01-01 10:30:00 UTC")
  # An arm without the setting has none, and so has a missing date.
  sets <- list(a = list(d = as.Date("2026-01-01")), b = list(d = as.Date(NA)), c = list(k = 1))
  arms <- lapply(sets, function(s) harnessr:::arm_annotate(hr_arm("m", function(item, ctx) 1), settings = s))
  out <- harnessr:::bench_param_columns(data.frame(arm = c("c", "b", "a")), arms)
  expect_identical(out$param.d, c(NA, NA, "2026-01-01"))
  expect_identical(out$param.k, c(1, NA, NA))
})

test_that("a time difference is swept with its unit", {
  local_quiet()
  arm <- function(d) hr_arm("x", function(item, ctx) format(d), params = list(d = format(d)))
  waits <- as.difftime(c(5, 6), units = "mins")
  for (grid in list(data.frame(d = waits), list(d = waits))) {
    arms <- hr_sweep(arm, grid)
    expect_identical(names(arms), c("x:d=5 mins", "x:d=6 mins"))
    # What the arm was given, not only what it is called.
    expect_identical(arms[[1]]$params$d, "5 mins")
    expect_identical(unique(bench_quiet(arms)$param.d), c("5 mins", "6 mins"))
  }
  # A column's own names are not a setting's.
  named <- data.frame(k = 1:2)
  named$d <- c(a = 1, b = 2)
  expect_identical(names(hr_sweep(arm, named["d"])), c("x:d=1", "x:d=2"))
  expect_identical(harnessr:::sweep_row(named, 2L), list(k = 2L, d = 2))
})

test_that("rows that differ only in a unit or a time zone are both kept", {
  local_quiet()
  waits <- list(as.difftime(1, units = "mins"), as.difftime(1, units = "hours"))
  noon <- list(as.POSIXct("2026-01-01 12:00:00", tz = "UTC"),
               as.POSIXct("2026-01-01 12:00:00", tz = "Etc/GMT+5"))
  arms <- list(
    recorded = function(d) hr_arm("m", function(item, ctx) format(d), params = list(d = d)),
    captured = function(d) hr_arm("m", function(item, ctx) format(d)),
    nested = function(d) { h <- function() list(d)[[1]]; hr_arm("m", function(item, ctx) format(h())) },
    chain = function(d) hr_chain(say = hr_step("say", function(input, ctx) format(d)), name = "m"))
  for (nm in names(arms)) {
    expect_no_message(got <- hr_sweep(arms[[nm]], list(d = waits)), class = "hr_sweep_collapsed")
    expect_named(got, c("m:d=1 mins", "m:d=1 hours"), info = nm)
    expect_no_message(got <- hr_sweep(arms[[nm]], list(d = noon)), class = "hr_sweep_collapsed")
    expect_length(got, 2L)
    expect_match(names(got)[1], "^m:d=2026-01-01 12:00:00 UTC$", info = nm)
    # One instant in two zones, as the other class of date-time.
    lt <- list(as.POSIXlt(noon[[1]]), as.POSIXlt(noon[[1]], tz = "Etc/GMT+5"))
    expect_no_message(got <- hr_sweep(arms[[nm]], list(d = lt)), class = "hr_sweep_collapsed")
    expect_length(got, 2L)
    # A row that repeats another, or that the arm ignores, is still dropped.
    expect_message(got <- hr_sweep(arms[[nm]], list(d = waits[c(1, 1)])), class = "hr_sweep_collapsed")
    expect_named(got, "m:d=1 mins", info = nm)
  }
  expect_message(got <- hr_sweep(function(d) hr_arm("m", function(item, ctx) "a"), list(d = waits)),
                 class = "hr_sweep_collapsed")
  expect_length(got, 1L)
  # Whole and double days are one date.
  days <- list(structure(20454L, class = "Date"), structure(20454, class = "Date"))
  expect_message(hr_sweep(arms$recorded, list(d = days)), class = "hr_sweep_collapsed")
  # The benchmark's own warning reads the same comparison.
  two <- list(a = arms$captured(waits[[1]]), b = arms$captured(waits[[2]]))
  expect_no_warning(harnessr:::warn_same_config(two), class = "hr_same_config")
  expect_warning(harnessr:::warn_same_config(two[c(1, 1)]), class = "hr_same_config")
  # An arm with no such value has the configuration hash it had.
  plain <- hr_arm("m", function(item, ctx) "a", params = list(k = 1))
  parts <- harnessr:::arm_parts(plain, values = TRUE)[c("run", "params", "derived_from", "version")]
  expect_identical(harnessr:::arm_config(plain), hr_hash(parts))
})

test_that("a printed arm gives a setting with its unit", {
  arm <- hr_arm("m", function(item, ctx) "a",
                params = list(d = as.difftime(5, units = "mins"), on = as.Date("2026-01-01"),
                              at = as.POSIXct("2026-01-01 12:00:00", tz = "UTC"), f = factor("x"), k = 0.5))
  expect_output(print(arm), "d = 5 mins, on = 2026-01-01, at = 2026-01-01 12:00:00 UTC, f = x, k = 0.5", fixed = TRUE)
})

test_that("settings that differ in what their text leaves out are arms with names and param values of their own", {
  local_quiet()
  arm <- function(d) hr_arm("m", function(item, ctx) format(d), params = list(d = d))
  noon <- function(tz) as.POSIXct("2026-01-01 12:00:00", tz = tz)
  got <- hr_sweep(arm, list(d = list(noon("Asia/Shanghai"), noon("America/Chicago"))))
  want <- c("2026-01-01 12:00:00 +0800 Asia/Shanghai", "2026-01-01 12:00:00 -0600 America/Chicago")
  expect_named(got, paste0("m:d=", want))
  expect_identical(unique(bench_quiet(got)$param.d), want)
  factory <- function(p) function(x) paste(p, x)
  pairs <- list(units = list(structure(1, unit = "mg"), structure(1, unit = "g")),
                zones = list(noon("UTC"), noon("Etc/UTC")), types = list(1L, 1), text = list("1", 1),
                closures = list(factory("a"), factory("b")))
  for (nm in names(pairs)) {
    run <- function(d) hr_arm("m", function(item, ctx) "a", params = list(d = d))
    got <- hr_sweep(run, list(d = pairs[[nm]]))
    expect_length(got, 2L)
    col <- unique(bench_quiet(got)$param.d)
    expect_identical(names(got), paste0("m:d=", col), info = nm)
    # Named by hand, the column still tells them apart.
    byhand <- hr_sweep(run, list(d = pairs[[nm]]), name = c("one", "two"))
    expect_identical(unique(bench_quiet(byhand)$param.d), col, info = nm)
  }
  # The mark is of the value, so it does not move with the rest of the arm.
  mark <- function(add) names(hr_sweep(function(d) hr_arm("m", function(item, ctx) add, params = list(d = d)),
                                       list(d = pairs$units)))
  expect_identical(mark(1), mark(2))
  expect_match(mark(1), "^m:d=1 #[0-9a-f]{6}$")
  # Names and values that were apart stay as they were.
  got <- hr_sweep(function(d, k) hr_arm("m", function(item, ctx) "a", params = list(d = d, k = k)),
                  data.frame(d = c(1, 1, 2), k = c("a", "b", "a")))
  expect_named(got, c("m:d=1,k=a", "m:d=1,k=b", "m:d=2,k=a"))
  expect_identical(unique(bench_quiet(got)$param.d), c(1, 2))
  # Alike in every value, and still two configurations.
  n <- 0
  got <- hr_sweep(function(d) {
    n <<- n + 1
    hr_arm("m", function(item, ctx) "a", params = list(n = n))
  }, data.frame(d = c(1, 1)))
  expect_match(names(got), "^m:d=1 #[0-9a-f]{6}$")
  expect_identical(paste0("m:d=", unique(bench_quiet(got)$param.d)), names(got))
})

test_that("a param column that mixes numbers and text has a number as the arm's name has it", {
  local_quiet()
  arm <- function(k) hr_arm("a", function(item, ctx) "a", params = list(k = k))
  got <- hr_sweep(arm, list(k = list(100000, "all", 0.35)))
  expect_named(got, c("a:k=100000", "a:k=all", "a:k=0.35"))
  expect_identical(unique(bench_quiet(got)$param.k), c("100000", "all", "0.35"))
  col <- function(...) {
    arms <- lapply(list(...), function(v) harnessr:::arm_annotate(hr_arm("m", function(item, ctx) 1), settings = list(k = v)))
    names(arms) <- letters[seq_along(arms)]
    harnessr:::bench_param_columns(data.frame(arm = names(arms)), arms)$param.k
  }
  expect_identical(col(TRUE, 100000, NA), c("TRUE", "100000", NA))
  # One kind of value keeps its type, whatever is missing.
  expect_identical(col(NA, 100000, 2L), c(NA, 100000, 2))
  expect_identical(col(NA, "a"), c(NA, "a"))
})

test_that("64-bit integers in a list column of a grid name and set the arms as their values", {
  local_quiet()
  base <- function(n) hr_arm("m", function(item, ctx) n, params = list(n = n))
  arms <- function(k) hr_sweep(base, list(n = list(k(1), k(2))))
  expect_identical(names(arms(as_int64)), names(arms(as.numeric)))
  expect_identical(arms(as_int64)[[2]]$run(NULL, NULL), 2)
})

test_that("the error for a `base` that cannot be swept names every function that makes one", {
  for (base in list("needle", hr_arm("plain", function(item, ctx) item))) {
    e <- expect_error(hr_sweep(base, list(k = 1)), class = "hr_bad_arm")
    for (f in c("gr_arm()", "hr_chain()", "hr_flow()")) expect_match(conditionMessage(e), f, fixed = TRUE)
  }
})
