# test-routing-calibration.R: the effective-window cut-off of auto routing,
# and gr_route_calibrate(). Offline: every reply is scripted.

# Short documents of one fact, and long ones that bury the fact in filler.
cal_root <- function() {
  root <- tempfile("cal-")
  dir.create(root)
  filler <- paste(rep("The committee met and discussed routine matters at length.", 400),
                  collapse = " ")
  for (i in 1:3) {
    writeLines(sprintf("Plant %d produced %d units in 2024.", i, 100 * i),
               file.path(root, sprintf("short%d.txt", i)))
    writeLines(c(filler, sprintf("Depot %d stored %d crates in 2024.", i, 700 + i), filler),
               file.path(root, sprintf("long%d.txt", i)))
  }
  root
}

cal_specs <- function() {
  s <- lapply(1:3, function(i) list(
    id = sprintf("s%d", i), document = sprintf("short%d.txt", i),
    question = sprintf("How many units did plant %d produce?", i),
    answers = sprintf("%d", 100 * i), quote = sprintf("Plant %d produced %d units in 2024.", i, 100 * i)))
  l <- lapply(1:3, function(i) list(
    id = sprintf("l%d", i), document = sprintf("long%d.txt", i),
    question = sprintf("How many crates did depot %d store?", i),
    answers = sprintf("%d", 700 + i), quote = sprintf("Depot %d stored %d crates in 2024.", i, 700 + i)))
  c(s, l)
}

# A model that reads well only in short prompts: it finds the fact when the
# request holds under 35,000 characters, and answers NOT_IN_DOCUMENT in a long
# one. So whole-document reading is right on the short documents and wrong
# on the long ones, and retrieval is right on both.
short_reader <- function() {
  hr_mock_client(function(messages, params) {
    txt <- paste(vapply(messages, function(m) m$content, character(1)), collapse = "\n")
    if (nchar(txt) > 35000) return("NOT_IN_DOCUMENT")
    m <- regmatches(txt, regexpr("(produced [0-9]+ units|stored [0-9]+ crates)", txt))
    if (!length(m)) return("NOT_IN_DOCUMENT")
    gsub("[^0-9]", "", m)
  })
}

test_that("auto_threshold is checked and off by default", {
  expect_identical(hr_options("auto_threshold"), "fixed")
  expect_error(hr_options(auto_threshold = "window"), class = "gr_bad_option")
  old <- hr_options(auto_threshold = "effective_window")
  on.exit(hr_options(old))
  expect_identical(hr_options("auto_threshold"), "effective_window")
})

test_that("the effective window sets the cut-off only when asked and recorded", {
  local_registries()
  hr_register_model("cal-model", context_window = 200000L, max_output = 8000L,
                    input_usd = 1, output_usd = 1)
  expect_identical(harnessr:::auto_cutoff("cal-model")$threshold, "fixed")
  old <- hr_options(auto_threshold = "effective_window")
  on.exit(hr_options(old), add = TRUE)
  cut <- harnessr:::auto_cutoff("cal-model")
  expect_identical(cut$threshold, "fixed (no effective window recorded)")
  expect_identical(cut$cutoff, 50000)
  hr_register_model("cal-model", effective_window = 12000L)
  cut <- harnessr:::auto_cutoff("cal-model")
  expect_identical(cut$threshold, "effective_window")
  expect_identical(cut$cutoff, 12000)
  # The smallest window of the run's models decides.
  hr_register_model("cal-model-2", context_window = 200000L, max_output = 8000L,
                    input_usd = 1, output_usd = 1, effective_window = 8000L)
  expect_identical(harnessr:::auto_cutoff(c("cal-model", "cal-model-2"))$cutoff, 8000)
  # And the choice follows it: 20,000 tokens is under 50,000 but over 12,000.
  fast <- list(read = list(max_answer_tokens = 500L))
  tr <- hr_trace()
  expect_identical(harnessr:::pick_auto_recipe(20000, fast, models = "cal-model", trace = tr),
                   "thorough")
  hr_options(auto_threshold = "fixed")
  expect_identical(harnessr:::pick_auto_recipe(20000, fast, models = "cal-model"), "fast")
})

test_that("calibration finds where whole-document reading stops paying", {
  # The mock model, registered with the limits an unknown model falls back
  # to, so each read does not warn that it is unknown.
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- cal_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(cal_specs(), "cal", root)
  expect_warning(cal <-
    gr_route_calibrate(set, root, short_reader(), dir, routes = c("stuff", "retrieve"),
                       buckets = c(0, 1000, Inf), max_usd = 1, model = "mock"),
    class = "gr_route_small_sample")
  expect_s3_class(cal, "gr_route_calibration")
  tab <- cal$table
  expect_setequal(tab$route, c("stuff", "retrieve"))
  short <- tab[tab$bucket == "[0,1000]", ]
  long <- tab[tab$bucket != "[0,1000]", ]
  expect_identical(short$accuracy[short$route == "stuff"], 1)
  # Three short documents of the same length are three documents, not one.
  expect_identical(short$documents[short$route == "stuff"], 3L)
  expect_identical(long$accuracy[long$route == "stuff"], 0)
  expect_identical(long$accuracy[long$route == "retrieve"], 1)
  p <- cal$proposal
  expect_identical(p$cutoff, max(short$max_tokens))
  expect_lt(p$cutoff, 1000)
  expect_identical(p$above, "retrieve")
  expect_match(p$apply, sprintf("auto_max_tokens = %dL", as.integer(p$cutoff)), fixed = TRUE)
  # It proposes and applies nothing.
  expect_equal(hr_options("auto_max_tokens"), 50000)
  expect_output(print(cal), "Nothing is applied")
})

test_that("a model good at every length gets a cut-off past every document", {
  # With a price, or `max_usd` stops the reads.
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- cal_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(cal_specs(), "cal", root)
  any_len <- hr_mock_client(function(messages, params) {
    txt <- paste(vapply(messages, function(m) m$content, character(1)), collapse = "\n")
    m <- regmatches(txt, regexpr("(produced [0-9]+ units|stored [0-9]+ crates)", txt))
    if (!length(m)) "NOT_IN_DOCUMENT" else gsub("[^0-9]", "", m)
  })
  cal <- suppressWarnings(gr_route_calibrate(set, root, any_len, dir,
                                             routes = c("stuff", "retrieve"),
                                             buckets = c(0, 1000, Inf), max_usd = 1,
                                             model = "mock"))
  expect_identical(cal$proposal$cutoff, max(cal$table$max_tokens))
  expect_true(is.na(cal$proposal$above))
})

test_that("bad settings are refused", {
  root <- cal_root()
  on.exit(unlink(root, recursive = TRUE))
  set <- gr_reading_set(cal_specs(), "cal", root)
  cl <- short_reader()
  d <- tempfile()
  expect_error(gr_route_calibrate(list(), root, cl, d), class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, routes = "retrieve"), class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, routes = c("stuff", "nope")),
               class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, buckets = c(1, Inf)), class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, max_usd = Inf), class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, tolerance = 1), class = "gr_bad_setting")
})

# One short document and one of 75 paragraphs (about 81,000 tokens, 75 chunks
# at the default segmentation), with the fact in the middle of the long one.
cap_root <- function() {
  root <- tempfile("cal-cap-")
  dir.create(root)
  para <- function(i) {
    paste(rep(sprintf("The committee met in session %d and discussed routine matters at length.",
                      i), 60), collapse = " ")
  }
  body <- vapply(1:75, para, character(1))
  writeLines(c(paste(body[1:40], collapse = "\n\n"), "", "Depot 1 stored 701 crates in 2024.", "",
               paste(body[41:75], collapse = "\n\n")), file.path(root, "long1.txt"))
  writeLines("Plant 1 produced 100 units in 2024.", file.path(root, "short1.txt"))
  root
}

cap_specs <- function() {
  list(list(id = "s1", document = "short1.txt", question = "How many units did plant 1 produce?",
            answers = "100", quote = "Plant 1 produced 100 units in 2024."),
       list(id = "l1", document = "long1.txt", question = "How many crates did depot 1 store?",
            answers = "701", quote = "Depot 1 stored 701 crates in 2024."))
}

# A model that finds the fact whenever it is in the request.
oracle_reader <- function() {
  hr_mock_client(function(messages, params) {
    txt <- paste(vapply(messages, function(m) m$content, character(1)), collapse = "\n")
    m <- regmatches(txt, regexpr("(produced [0-9]+ units|stored [0-9]+ crates)", txt))
    if (!length(m)) "NOT_IN_DOCUMENT" else gsub("[^0-9]", "", m)
  })
}

# Runs gr_route_calibrate() and returns its result with the classes of the
# warnings it raised.
cal_quietly <- function(...) {
  seen <- character(0)
  cal <- withCallingHandlers(gr_route_calibrate(...), warning = function(w) {
    seen <<- c(seen, class(w)[1])
    invokeRestart("muffleWarning")
  })
  list(cal = cal, warnings = seen)
}

test_that("the default call cap lets a piecewise route finish a long document", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- cap_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(cap_specs(), "cal-cap", root)
  got <- cal_quietly(set, root, oracle_reader(), dir, routes = c("stuff", "map_reduce"),
                     max_usd = 1, model = "mock")
  cal <- got$cal
  expect_false("gr_route_cap_stopped" %in% got$warnings)
  # Sized from the long document, above the runner's own default of 50.
  expect_gt(cal$caps$max_calls, 75)
  runs <- as.data.frame(cal$experiment)
  expect_false(any(runs$status == "budget"))
  long <- cal$table[cal$table$max_tokens > 64000, ]
  expect_identical(long$stopped, c(0L, 0L))
  expect_identical(long$runs, c(1L, 1L))
  expect_identical(long$accuracy[long$route == "map_reduce"], 1)
  expect_true(is.na(cal$proposal$stopped_at))
})

test_that("a run a cap stopped is not scored as wrong, and the proposal stops there", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- cap_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(cap_specs(), "cal-cap", root)
  got <- cal_quietly(set, root, oracle_reader(), dir, routes = c("stuff", "map_reduce"),
                     buckets = c(0, 4000, Inf), max_usd = 1, model = "mock", max_calls = 50)
  cal <- got$cal
  expect_true("gr_route_cap_stopped" %in% got$warnings)
  expect_identical(cal$caps$max_calls, 50)
  tab <- cal$table
  long <- tab[tab$max_tokens > 64000, ]
  mr <- long[long$route == "map_reduce", ]
  # The refused run is counted as stopped, not as a wrong answer.
  expect_identical(mr$stopped, 1L)
  expect_identical(mr$runs, 0L)
  expect_true(is.na(mr$accuracy))
  expect_identical(long$accuracy[long$route == "stuff"], 1)
  # The routes were not compared on the long document, so the cut-off is the
  # short bucket's, not the long document's length, and no route is named.
  p <- cal$proposal
  expect_identical(p$stopped_at, mr$bucket)
  expect_identical(p$cutoff, max(tab$max_tokens[tab$bucket == "[0,4000]"]))
  expect_lt(p$cutoff, 4000)
  expect_true(is.na(p$above))
  expect_output(print(cal), "The proposal stops before")
})

test_that("stopped runs are kept apart in the table and the proposal", {
  runs <- data.frame(
    arm = rep(c("stuff", "retrieve", "map_reduce"), each = 4),
    task = rep(c("a", "b", "c", "d"), 3),
    correct = c(TRUE, TRUE, TRUE, FALSE,  TRUE, TRUE, TRUE, TRUE,  TRUE, TRUE, FALSE, FALSE),
    status = c("passed", "passed", "passed", "failed",  rep("passed", 4),
               "passed", "passed", "budget", "budget"),
    spent_usd = 0, stringsAsFactors = FALSE)
  tokens <- c(a = 100, b = 200, c = 5000, d = 6000)
  tab <- harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf))
  cell <- function(b, r) tab[tab$bucket == b & tab$route == r, ]
  expect_identical(cell("(1000,Inf]", "map_reduce")$stopped, 2L)
  expect_identical(cell("(1000,Inf]", "map_reduce")$runs, 0L)
  expect_true(is.na(cell("(1000,Inf]", "map_reduce")$accuracy))
  expect_identical(cell("(1000,Inf]", "stuff")$accuracy, 0.5)
  expect_identical(cell("[0,1000]", "map_reduce")$stopped, 0L)
  p <- harnessr:::route_proposal(tab, "m", 0.05)
  expect_identical(p$cutoff, 200)
  expect_identical(p$stopped_at, "(1000,Inf]")
  # The route a cap stopped is not offered above the cut-off; the one that
  # ran in full is.
  expect_identical(p$above, "retrieve")
  # With no stopped run the proposal is what it was.
  runs$status[runs$status == "budget"] <- "failed"
  p2 <- harnessr:::route_proposal(harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf)),
                                  "m", 0.05)
  expect_identical(p2$cutoff, 200)
  expect_true(is.na(p2$stopped_at))
  expect_identical(p2$above, "retrieve")
})

test_that("a bad max_calls is refused", {
  root <- cal_root()
  on.exit(unlink(root, recursive = TRUE))
  set <- gr_reading_set(cal_specs(), "cal", root)
  cl <- short_reader()
  d <- tempfile()
  expect_error(gr_route_calibrate(set, root, cl, d, max_calls = 0), class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, max_calls = "many"), class = "gr_bad_setting")
  expect_error(gr_route_calibrate(set, root, cl, d, max_calls = c(1, 2)), class = "gr_bad_setting")
})

test_that("a proposal that ends in the first bucket still names the route above it", {
  runs <- data.frame(
    arm = rep(c("stuff", "retrieve", "map_reduce"), each = 4),
    task = rep(c("a", "b", "c", "d"), 3),
    correct = c(TRUE, TRUE, TRUE, TRUE,  TRUE, TRUE, TRUE, TRUE,  FALSE, TRUE, TRUE, TRUE),
    status = c(rep("passed", 4), rep("passed", 4), "budget", "passed", "passed", "passed"),
    spent_usd = 0, stringsAsFactors = FALSE)
  tokens <- c(a = 100, b = 200, c = 5000, d = 6000)
  # A cap stopped map_reduce in the shortest bucket: the cut-off is 0, every
  # bucket lies above it, and the route that ran in full everywhere is named.
  tab <- harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf))
  p <- harnessr:::route_proposal(tab, "m", 0.05)
  expect_identical(p$cutoff, 0)
  expect_identical(p$stopped_at, "[0,1000]")
  expect_identical(p$above, "retrieve")
  # The same when whole-document reading fails in the shortest bucket with no
  # cap involved: the best piecewise route over every bucket is named.
  runs$status <- "passed"
  runs$correct[runs$arm == "stuff"] <- c(FALSE, FALSE, TRUE, TRUE)
  runs$correct[runs$arm == "map_reduce"] <- c(TRUE, TRUE, FALSE, FALSE)
  p2 <- harnessr:::route_proposal(harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf)),
                                  "m", 0.05)
  expect_identical(p2$cutoff, 0)
  expect_true(is.na(p2$stopped_at))
  expect_identical(p2$above, "retrieve")
  # A cap that stopped every piecewise route leaves no route to name.
  runs$status[runs$arm != "stuff" & runs$task == "a"] <- "budget"
  p3 <- harnessr:::route_proposal(harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf)),
                                  "m", 0.05)
  expect_identical(p3$cutoff, 0)
  expect_true(is.na(p3$above))
})

test_that("mean_usd is the mean cost of the scored runs", {
  runs <- data.frame(
    arm = rep(c("stuff", "map_reduce"), each = 4),
    task = rep(c("a", "b", "c", "d"), 2),
    correct = c(TRUE, TRUE, TRUE, NA,  TRUE, FALSE, FALSE, FALSE),
    status = c("passed", "passed", "passed", "error",  "passed", "budget", "budget", "budget"),
    spent_usd = c(0.1, 0.3, 0.2, 0.9,  0.4, 0, 0, 0), stringsAsFactors = FALSE)
  tokens <- c(a = 100, b = 200, c = 5000, d = 6000)
  tab <- harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf))
  cell <- function(b, r) tab[tab$bucket == b & tab$route == r, ]
  # A run refused before its first request spent nothing: it does not pull
  # the mean cost of the route down.
  expect_equal(cell("[0,1000]", "map_reduce")$mean_usd, 0.4)
  expect_identical(cell("[0,1000]", "map_reduce")$runs, 1L)
  expect_identical(cell("[0,1000]", "map_reduce")$stopped, 1L)
  # With no scored run there is no cost to report, like the accuracy.
  expect_true(is.na(cell("(1000,Inf]", "map_reduce")$mean_usd))
  expect_true(is.na(cell("(1000,Inf]", "map_reduce")$accuracy))
  # A run with no score is not in the mean either: the cost and the accuracy
  # cover the same runs.
  expect_equal(cell("(1000,Inf]", "stuff")$mean_usd, 0.2)
  expect_identical(cell("(1000,Inf]", "stuff")$runs, 1L)
  expect_equal(cell("[0,1000]", "stuff")$mean_usd, 0.2)
  # One unknown cost leaves the mean unknown; a mean of the rest is not it.
  for (unknown in c(NA, -1, Inf)) {
    runs$spent_usd[1] <- unknown
    tab <- harnessr:::route_calibration_table(runs, tokens, c(0, 1000, Inf))
    expect_identical(cell("[0,1000]", "stuff")$mean_usd, NA_real_)
    expect_equal(cell("[0,1000]", "stuff")$accuracy, 1)
    expect_equal(cell("(1000,Inf]", "stuff")$mean_usd, 0.2)
  }
})

test_that("a calibration with the per-run call cap off says so when printed", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- cap_root()
  dir <- tempfile("cal-run-")
  dir2 <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir, dir2), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(cap_specs(), "cal-cap", root)
  off <- cal_quietly(set, root, oracle_reader(), dir, routes = c("stuff", "map_reduce"),
                     max_usd = 1, model = "mock", max_calls = Inf)$cal
  expect_identical(off$caps$max_calls, Inf)
  expect_output(print(off), "The per-run call cap was off (max_calls = Inf)", fixed = TRUE)
  on <- cal_quietly(set, root, oracle_reader(), dir2, routes = c("stuff", "map_reduce"),
                    max_usd = 1, model = "mock")$cal
  expect_false(any(grepl("call cap was off", capture.output(print(on)))))
  # A calibration saved before the caps were recorded still prints.
  on$caps <- NULL
  expect_false(any(grepl("call cap was off", capture.output(print(on)))))
})

test_that("a recipe's own cut-off and route win over the model's, and those over the session's", {
  local_registries()
  for (m in c("cal-a", "cal-b")) {
    hr_register_model(m, context_window = 200000L, max_output = 8000L, input_usd = 1, output_usd = 1)
  }
  expect_identical(harnessr:::auto_route("cal-a"),
                   list(cutoff = 50000, threshold = "fixed", above = "thorough"))
  old <- hr_options(auto_routes = list("cal-a" = list(max_tokens = 9000, above = "retrieve")))
  on.exit(hr_options(old), add = TRUE)
  expect_identical(harnessr:::auto_route("cal-a"),
                   list(cutoff = 9000, threshold = "auto_routes", above = "retrieve"))
  # The other model has no entry: the least cut-off, and no agreed route.
  expect_identical(harnessr:::auto_route(c("cal-a", "cal-b"))$cutoff, 9000)
  expect_identical(harnessr:::auto_route(c("cal-a", "cal-b"))$above, "thorough")
  expect_identical(harnessr:::auto_route("cal-b")$cutoff, 50000)
  own <- gr_read_spec(auto_max_tokens = 100, auto_above = "agentic")
  expect_identical(harnessr:::auto_route("cal-a", own),
                   list(cutoff = 100, threshold = "recipe", above = "agentic"))
  for (bad in list(list(1), list(m = list(cutoff = 1)), list(m = list(above = "stuff")),
                   list(m = list(max_tokens = -1)), "x")) {
    expect_error(hr_options(auto_routes = bad), class = "gr_bad_option")
  }
  expect_error(gr_read_spec(auto_above = "stuff"), class = "gr_bad_setting")
  # Unset, the fields are not in a spec, so its keys do not move.
  expect_false(any(c("auto_max_tokens", "auto_above", "embedder") %in% names(gr_read_spec())))
})

test_that("auto reads a long document by the route set for it, and arms can differ in it", {
  local_registries()
  hr_register_model("cal-a", context_window = 200000L, max_output = 8000L, input_usd = 1,
                    output_usd = 1)
  root <- cal_root()
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  long <- file.path(root, "long1.txt")
  q <- "How many crates did depot 1 store?"
  ask <- function(...) suppressWarnings(answer_document(long, q, client = short_reader(),
                                                        model = "cal-a", ...))
  expect_identical(ask()$recipe, "fast")
  a <- ask(auto_max_tokens = 1000, auto_above = "retrieve", embedder = "lexical")
  expect_identical(a$notes$auto_recipe, "retrieve")
  expect_identical(a$answer, "701")
  expect_identical(ask(auto_max_tokens = 1000)$recipe, "thorough")
  h <- function(...) gr_arm("auto", list(...))$hash
  expect_false(identical(h(), h(auto_above = "retrieve")))
  expect_false(identical(h(embedder = "lexical"), h()))
  expect_error(gr_read_spec("retrieve", embedder = "no-such"))
})

test_that("calibration applies its proposal to the session only when asked", {
  p <- list(model = "cal-a", cutoff = 4000, above = "retrieve", apply = "x")
  old <- hr_options(auto_routes = list(other = list(max_tokens = 5)))
  on.exit(hr_options(old))
  expect_true(harnessr:::route_apply(p))
  expect_identical(hr_options("auto_routes"),
                   list(other = list(max_tokens = 5),
                        "cal-a" = list(max_tokens = 4000, above = "retrieve")))
  p$above <- "map_reduce"
  harnessr:::route_apply(p)
  expect_identical(hr_options("auto_routes")[["cal-a"]]$above, "thorough")
  p$apply <- NA_character_
  expect_warning(expect_false(harnessr:::route_apply(p)), class = "gr_route_not_applied")
})
