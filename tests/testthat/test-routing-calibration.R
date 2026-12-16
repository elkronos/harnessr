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
    answers = as.character(100 * i), quote = sprintf("Plant %d produced %d units in 2024.", i, 100 * i)))
  l <- lapply(1:3, function(i) list(
    id = sprintf("l%d", i), document = sprintf("long%d.txt", i),
    question = sprintf("How many crates did depot %d store?", i),
    answers = as.character(700 + i), quote = sprintf("Depot %d stored %d crates in 2024.", i, 700 + i)))
  c(s, l)
}

# A model that reads well only in short prompts: it finds the fact when the
# request holds under 30,000 characters, and answers NOT_IN_DOCUMENT in a long
# one. So whole-document reading is right on the short documents and wrong
# on the long ones, and retrieval is right on both.
short_reader <- function() {
  hr_mock_client(function(messages, params) {
    txt <- paste(vapply(messages, function(m) m$content, character(1)), collapse = "\n")
    if (nchar(txt) > 30000) return("NOT_IN_DOCUMENT")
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
  on.exit(hr_options(old))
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
  on.exit(unlink(c(root, dir), recursive = TRUE))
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
  root <- cal_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE))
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
