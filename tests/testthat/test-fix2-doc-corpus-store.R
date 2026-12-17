# The gr_read_many() store key covers everything that decides how much of a
# document a request carries: the budget options and the model's limits.

fix2_store_doc <- function() {
  path <- tempfile(fileext = ".txt")
  writeLines(c("Revenue was 45.2 million.",
               sprintf("Filler sentence number %d about nothing in particular, at some length.",
                       1:6000)), path)
  path
}

fix2_store_client <- function(model = "mock-model") {
  n <- 0L
  cl <- hr_mock_client(function(m, p) {
    n <<- n + 1L
    "Revenue was 45.2 million."
  })
  cl$model <- model
  list(client = cl, calls = function() n)
}

fix2_store_run <- function(doc, h, store) {
  before <- h$calls()
  out <- suppressWarnings(suppressMessages(
    gr_read_many(doc, "What was revenue?", "fast", client = h$client, store = store)))
  list(calls = h$calls() - before, status = out$summary$status, partial = out$summary$partial)
}

fix2_store_rec <- function(...) {
  list(ingest = list(), segment = list(), read = list(reader = "stuff", ...))
}

test_that("a changed safety margin is read again, not restored", {
  local_registries()
  doc <- fix2_store_doc()
  h <- fix2_store_client()
  store <- tempfile("store")
  dir.create(store)

  first <- fix2_store_run(doc, h, store)
  expect_identical(first$calls, 1L)
  expect_false(first$partial)
  again <- fix2_store_run(doc, h, store)
  expect_identical(again$calls, 0L)
  expect_identical(again$status, "restored")

  hr_options(safety_margin = 0.5)
  tight <- fix2_store_run(doc, h, store)
  expect_identical(tight$calls, 1L)
  expect_false(identical(tight$status, "restored"))
  expect_true(tight$partial)
  # And that run is in the store under its own key.
  expect_identical(fix2_store_run(doc, h, store)$status, "restored")

  # Back at the default margin the first entry is still there.
  hr_options(safety_margin = 0.1)
  back <- fix2_store_run(doc, h, store)
  expect_identical(back$calls, 0L)
  expect_false(back$partial)
})

test_that("a re-registered context window is read again, not restored", {
  local_registries()
  hr_register_model("fix2-store-window", context_window = 128000L, max_output = 4096L)
  doc <- fix2_store_doc()
  h <- fix2_store_client("fix2-store-window")
  store <- tempfile("store")
  dir.create(store)

  first <- fix2_store_run(doc, h, store)
  expect_identical(first$calls, 1L)
  expect_false(first$partial)

  hr_register_model("fix2-store-window", context_window = 60000L, max_output = 4000L)
  small <- fix2_store_run(doc, h, store)
  expect_identical(small$calls, 1L)
  expect_true(small$partial)
  expect_identical(fix2_store_run(doc, h, store)$status, "restored")
})

test_that("the key follows each budget option and the session temperature", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  rec <- fix2_store_rec()
  key <- function() harnessr:::corpus_key("some text", "q", rec, cl)
  base <- key()
  expect_identical(key(), base)

  hr_options(safety_margin = 0.3)
  margin <- key()
  expect_false(identical(margin, base))
  hr_options(safety_margin = 0.1)
  expect_identical(key(), base)

  hr_options(min_output_tokens = 2000L)
  floor <- key()
  expect_false(identical(floor, base))
  expect_false(identical(floor, margin))
  hr_options(min_output_tokens = 256L)
  expect_identical(key(), base)

  hr_options(temperature = 0.7)
  expect_false(identical(key(), base))
  hr_options(temperature = NULL)
  expect_identical(key(), base)
})

test_that("the key follows the limits of every model the recipe names", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  rec <- fix2_store_rec(model = "fix2-store-read", skim_model = "fix2-store-skim",
                        summary_model = "fix2-store-sum")
  key <- function() harnessr:::corpus_key("some text", "q", rec, cl)
  for (id in c("fix2-store-read", "fix2-store-skim", "fix2-store-sum")) {
    hr_register_model(id, context_window = 100000L, max_output = 4000L)
  }
  base <- key()

  hr_register_model("fix2-store-read", context_window = 50000L, max_output = 4000L)
  read <- key()
  expect_false(identical(read, base))
  hr_register_model("fix2-store-skim", context_window = 100000L, max_output = 2000L)
  skim <- key()
  expect_false(identical(skim, read))
  hr_register_model("fix2-store-sum", context_window = 100000L, max_output = 4000L,
                    effective_window = 30000L)
  expect_false(identical(key(), skim))
})

test_that("a price does not change the key", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  cl$model <- "fix2-store-priced"
  rec <- fix2_store_rec()
  hr_register_model("fix2-store-priced", context_window = 100000L, max_output = 4000L)
  base <- harnessr:::corpus_key("some text", "q", rec, cl)
  hr_register_model("fix2-store-priced", context_window = 100000L, max_output = 4000L,
                    input_usd = 3, output_usd = 15)
  expect_identical(harnessr:::corpus_key("some text", "q", rec, cl), base)
})

test_that("a model at the limits the package ships adds nothing to the key", {
  local_registries()
  cl <- hr_mock_client(function(m, p) "x")
  limits <- function(id) harnessr:::corpus_model_limits(fix2_store_rec(model = id), cl)
  shipped <- harnessr:::corpus_shipped_limits()
  expect_gt(length(shipped), 0L)
  id <- names(shipped)[[1L]]
  was <- shipped[[id]]

  # Not in the registry at all: the conservative fallback.
  expect_length(limits("fix2-store-nobody"), 0L)
  # A built-in model registered to give it a price, limits as shipped.
  hr_register_model(id, context_window = was[[1L]], max_output = was[[2L]],
                    input_usd = 1, output_usd = 2)
  expect_length(limits(id), 0L)
  # The same model with a corrected window, then with a measured one.
  hr_register_model(id, context_window = was[[1L]] - 1000, max_output = was[[2L]])
  expect_identical(names(limits(id)), id)
  hr_register_model(id, context_window = was[[1L]], max_output = was[[2L]],
                    effective_window = 20000L)
  expect_identical(names(limits(id)), id)

  expect_length(harnessr:::nondefault_options(c("safety_margin", "min_output_tokens",
                                                "temperature")), 0L)
  # An id the registry refuses is the run's error, not the key's.
  hr_options(unknown_model_action = "error")
  expect_length(limits("fix2-store-nobody"), 0L)
  expect_type(harnessr:::corpus_key("some text", "q", fix2_store_rec(model = "fix2-store-nobody"),
                                    cl), "character")
})
