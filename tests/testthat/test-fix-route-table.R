# test-fix-route-table.R: the table and the proposal of gr_route_calibrate():
# a length bucket with no documents is not stepped across, and `documents`
# counts documents, not questions. Offline: every reply is scripted.

# One short document with one question and one long document (about 80,000
# tokens) with two questions: nothing lies between 4,000 and 64,000 tokens.
gap_root <- function() {
  root <- tempfile("cal-gap-")
  dir.create(root)
  para <- function(i) {
    paste(rep(sprintf("The committee met in session %d and discussed routine matters at length.",
                      i), 60), collapse = " ")
  }
  body <- vapply(1:75, para, character(1))
  writeLines(c(paste(body[1:40], collapse = "\n\n"), "", "Depot 1 stored 701 crates in 2024.", "",
               "Yard 1 parked 88 wagons in 2024.", "",
               paste(body[41:75], collapse = "\n\n")), file.path(root, "long1.txt"))
  writeLines("Plant 1 produced 100 units in 2024.", file.path(root, "short1.txt"))
  root
}

gap_specs <- function() {
  list(list(id = "s1", document = "short1.txt", question = "How many units did plant 1 produce?",
            answers = "100", quote = "Plant 1 produced 100 units in 2024."),
       list(id = "l1", document = "long1.txt", question = "How many crates did depot 1 store?",
            answers = "701", quote = "Depot 1 stored 701 crates in 2024."),
       list(id = "l2", document = "long1.txt", question = "How many wagons did yard 1 park?",
            answers = "88", quote = "Yard 1 parked 88 wagons in 2024."))
}

# A model that answers the question asked whenever its fact is in the request.
gap_reader <- function() {
  hr_mock_client(function(messages, params) {
    txt <- paste(vapply(messages, function(m) m$content, character(1)), collapse = "\n")
    pat <- if (grepl("wagons did", txt)) "parked [0-9]+ wagons"
           else "(produced [0-9]+ units|stored [0-9]+ crates)"
    m <- regmatches(txt, regexpr(pat, txt))
    if (!length(m)) "NOT_IN_DOCUMENT" else gsub("[^0-9]", "", m)
  })
}

gap_calibrate <- function(...) {
  seen <- character(0)
  cal <- withCallingHandlers(gr_route_calibrate(...), warning = function(w) {
    seen <<- c(seen, class(w)[1])
    invokeRestart("muffleWarning")
  })
  list(cal = cal, warnings = seen)
}

test_that("the cut-off does not step across a bucket with no documents", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- gap_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(gap_specs(), "cal-gap", root)
  got <- gap_calibrate(set, root, gap_reader(), dir, routes = c("stuff", "retrieve"),
                       max_usd = 1, model = "mock")
  cal <- got$cal
  tab <- cal$table
  expect_setequal(unique(tab$bucket), c("[0,4000]", "(64000,Inf]"))
  p <- cal$proposal
  # Nothing measured 4,000 to 64,000 tokens: the cut-off is the short
  # document's length, not the long one's, and the gap is named.
  expect_identical(p$cutoff, max(tab$max_tokens[tab$bucket == "[0,4000]"]))
  expect_lt(p$cutoff, 4000)
  expect_identical(p$gap_at, "(4000,16000]")
  expect_true(is.na(p$stopped_at))
  expect_true("gr_route_bucket_gap" %in% got$warnings)
  expect_output(print(cal), "The proposal stops below (4000,16000]", fixed = TRUE)
  # One long document with two questions is one document, in two runs.
  long <- tab[tab$bucket == "(64000,Inf]", ]
  expect_identical(long$documents, c(1L, 1L))
  expect_identical(long$runs, c(2L, 2L))
})

test_that("buckets the set fills leave no gap, and empty buckets at the end are not one", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- gap_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(gap_specs(), "cal-gap", root)
  got <- gap_calibrate(set, root, gap_reader(), dir, routes = c("stuff", "retrieve"),
                       buckets = c(0, 4000, 1e6, 2e6, Inf), max_usd = 1, model = "mock")
  p <- got$cal$proposal
  expect_false("gr_route_bucket_gap" %in% got$warnings)
  expect_true(is.na(p$gap_at))
  expect_identical(p$cutoff, max(got$cal$table$max_tokens))
  expect_gt(p$cutoff, 64000)
})

test_that("the proposal walks every bucket level, and the table counts documents", {
  runs <- data.frame(
    arm = rep(c("stuff", "retrieve"), each = 4),
    task = rep(c("a", "b", "c", "d"), 2),
    correct = TRUE, status = "passed", spent_usd = 0, stringsAsFactors = FALSE)
  tokens <- c(a = 100, b = 200, c = 70000, d = 70000)
  docs <- c(a = "one.txt", b = "two.txt", c = "big.txt", d = "big.txt")
  buckets <- c(0, 1000, 16000, Inf)
  tab <- harnessr:::route_calibration_table(runs, tokens, buckets, docs)
  expect_identical(tab$documents[tab$bucket == "[0,1000]"], c(2L, 2L))
  expect_identical(tab$documents[tab$bucket == "(16000,Inf]"], c(1L, 1L))
  levels <- harnessr:::route_bucket_levels(buckets)
  p <- harnessr:::route_proposal(tab, "m", 0.05, levels)
  expect_identical(p$cutoff, 200)
  expect_identical(p$gap_at, "(1000,16000]")
  # The buckets above the gap are still above the cut-off.
  expect_identical(p$above, "retrieve")
  # A first bucket with no documents: nothing is vouched for.
  first <- harnessr:::route_proposal(tab[tab$bucket != "[0,1000]", ], "m", 0.05, levels)
  expect_identical(first$cutoff, 0)
  expect_identical(first$gap_at, "[0,1000]")
  # An empty last bucket is the end of the set, not a gap.
  last <- harnessr:::route_proposal(tab[tab$bucket == "[0,1000]", ], "m", 0.05, levels)
  expect_identical(last$cutoff, 200)
  expect_true(is.na(last$gap_at))
})

test_that("a set of long documents only gets a cut-off of 0, and is told why", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  root <- gap_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE), add = TRUE)
  set <- gr_reading_set(gap_specs()[2:3], "cal-long", root)
  seen <- list()
  cal <- withCallingHandlers(
    gr_route_calibrate(set, root, gap_reader(), dir, routes = c("stuff", "retrieve"),
                       max_usd = 1, model = "mock"),
    warning = function(w) {
      seen[[length(seen) + 1L]] <<- w
      invokeRestart("muffleWarning")
    })
  p <- cal$proposal
  expect_identical(unique(cal$table$bucket), "(64000,Inf]")
  # The shortest bucket is the empty one: nothing is vouched for.
  expect_identical(p$cutoff, 0)
  expect_identical(p$gap_at, "[0,4000]")
  gap <- Filter(function(w) inherits(w, "gr_route_bucket_gap"), seen)
  expect_length(gap, 1L)
  expect_match(conditionMessage(gap[[1]]), "shortest bucket", fixed = TRUE)
  expect_match(conditionMessage(gap[[1]]), "the cut-off is 0", fixed = TRUE)
  out <- paste(capture.output(print(cal)), collapse = "\n")
  expect_match(out, "The proposal stops below [0,4000]", fixed = TRUE)
  expect_match(out, "nothing was measured below it: the cut-off is 0", fixed = TRUE)
  # The documents are longer than the empty bucket, not shorter.
  expect_false(grepl("is that long", out, fixed = TRUE))
})

test_that("a gap above the shortest bucket is not described as the shortest", {
  runs <- data.frame(arm = rep(c("stuff", "retrieve"), each = 2), task = rep(c("a", "c"), 2),
                     correct = TRUE, status = "passed", spent_usd = 0, stringsAsFactors = FALSE)
  buckets <- c(0, 1000, 16000, Inf)
  tab <- harnessr:::route_calibration_table(runs, c(a = 100, c = 70000), buckets)
  p <- harnessr:::route_proposal(tab, "m", 0.05, harnessr:::route_bucket_levels(buckets))
  cal <- structure(list(table = tab, proposal = p, set = list(name = "s", version = "v"),
                        caps = list(max_calls = 10)), class = "gr_route_calibration")
  out <- paste(capture.output(print(cal)), collapse = "\n")
  expect_match(out, "The proposal stops below (1000,16000]: no document of the set falls in",
               fixed = TRUE)
  expect_false(grepl("shortest bucket", out, fixed = TRUE))
})

test_that("a calibration that applied its proposal resumes in the same folder", {
  local_registries()
  hr_register_model("mock", context_window = 128000L, max_output = 4096L,
                    input_usd = 0, output_usd = 0)
  old <- hr_options()
  on.exit(do.call(hr_options, old[c("auto_routes", "auto_threshold", "auto_max_tokens")]), add = TRUE)
  root <- gap_root()
  dir <- tempfile("cal-run-")
  on.exit(unlink(c(root, dir), recursive = TRUE, expand = FALSE), add = TRUE)
  set <- gr_reading_set(gap_specs()[1], "cal-apply", root)
  go <- function(...) {
    suppressMessages(gap_calibrate(set, root, gap_reader(), dir, routes = c("stuff", "retrieve"),
                                   max_usd = 1, model = "mock", apply = TRUE, ...))$cal
  }
  first <- go()
  expect_true(first$proposal$applied)
  expect_false(is.null(hr_options("auto_routes")[["mock"]]))
  expect_identical(go()$table, first$table)
  expect_identical(unique(go(seeds = 1:2)$table$runs), 2L)
  # So does one whose printed advice was followed by hand.
  hr_options(auto_threshold = "fixed", auto_max_tokens = 1234L)
  expect_identical(go()$table, first$table)
  # Another session option still counts as a changed setup.
  was <- hr_options("max_output_tokens")
  hr_options(max_output_tokens = 777L)
  on.exit(hr_options(max_output_tokens = was), add = TRUE)
  expect_error(go(), "max_output_tokens", class = "hr_experiment_changed")
})
