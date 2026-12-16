# test-fix2-core-transport-probe.R: hr_probe_window(register = TRUE) on a
# model id that has no registry entry of its own (a gateway's spelling of a
# registered model, an alias). The figure is stored in the entry the lookup
# used, and a probe that cannot store it never loses what it paid for.

fix2_probe_registry <- function(env = parent.frame()) {
  old <- harnessr:::hr_state$models
  withr::defer(assign("models", old, envir = harnessr:::hr_state), envir = env)
  hr_register_model("fix2-large", context_window = 64000, max_output = 4000,
                    input_usd = 1, output_usd = 2)
}

# A stand-in that recalls every code and counts its requests.
fix2_probe_recaller <- function(counter, during = NULL) {
  hr_mock_client(function(messages, params) {
    counter$n <- counter$n + 1L
    if (!is.null(during)) during()
    text <- messages[[1]]$content
    q <- regmatches(text, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", text))
    sub(".* is ", "", q)
  })
}

test_that("a gateway's spelling of a registered model stores in the bare id's entry", {
  fix2_probe_registry()
  counter <- new.env()
  counter$n <- 0L
  p <- NULL
  expect_no_error(suppressWarnings(
    p <- hr_probe_window(fix2_probe_recaller(counter), "openrouter/fix2-large", max_usd = 5,
                         lengths = c(1000, 2000), register = TRUE)))
  expect_s3_class(p, "hr_window_probe")
  expect_identical(counter$n, 6L)
  expect_identical(p$model, "openrouter/fix2-large")
  expect_identical(p$effective_window, 2000L)
  expect_identical(p$registered_as, "fix2-large")
  # Read back under both ids, and no entry was made for the gateway's id:
  # its prices stay unconfirmed.
  expect_identical(hr_model_info("fix2-large")$effective_window, 2000L)
  info <- suppressWarnings(hr_model_info("openrouter/fix2-large"))
  expect_identical(info$effective_window, 2000L)
  expect_false(info$certain)
  expect_null(harnessr:::hr_state$models[["openrouter/fix2-large"]])
  expect_output(print(p), "Stored as the effective window of 'fix2-large'", fixed = TRUE)
})

test_that("the gateway id still warns that its prices are those of the bare id", {
  fix2_probe_registry()
  counter <- new.env()
  counter$n <- 0L
  # The lookup warns more than once in a probe; one is enough here.
  suppressWarnings(expect_warning(
    hr_probe_window(fix2_probe_recaller(counter), "openrouter/fix2-large", max_usd = 5,
                    lengths = 1000, register = TRUE),
    class = "gr_unknown_model"), classes = "gr_unknown_model")
})

test_that("an alias stores in the entry of the model it names", {
  fix2_probe_registry()
  hr_register_model("gpt-4o", input_usd = 1, output_usd = 2)
  counter <- new.env()
  counter$n <- 0L
  p <- NULL
  expect_no_error(
    p <- hr_probe_window(fix2_probe_recaller(counter), "chatgpt-4o-latest", max_usd = 5,
                         lengths = c(1000, 2000), register = TRUE))
  expect_identical(counter$n, 6L)
  expect_identical(p$registered_as, "gpt-4o")
  expect_identical(hr_model_info("gpt-4o")$effective_window, 2000L)
  expect_identical(hr_model_info("chatgpt-4o-latest")$effective_window, 2000L)
  expect_null(harnessr:::hr_state$models[["chatgpt-4o-latest"]])
})

test_that("a model's own entry is used as before, and the result names it", {
  fix2_probe_registry()
  counter <- new.env()
  counter$n <- 0L
  p <- hr_probe_window(fix2_probe_recaller(counter), "fix2-large", max_usd = 5,
                       lengths = c(1000, 2000), register = TRUE)
  expect_identical(p$registered_as, "fix2-large")
  expect_identical(hr_model_info("fix2-large")$effective_window, 2000L)
  out <- paste(capture.output(print(p)), collapse = "\n")
  expect_false(grepl("Stored as", out, fixed = TRUE))
  # Not asked to store: nothing stored, and the result says so.
  hr_register_model("fix2-large", effective_window = NA_integer_)
  q <- hr_probe_window(fix2_probe_recaller(counter), "openrouter/fix2-large", max_usd = 5,
                       lengths = 1000) |> suppressWarnings()
  expect_true(is.na(q$registered_as))
  expect_true(is.na(hr_model_info("fix2-large")$effective_window))
})

test_that("nothing measured means nothing stored", {
  fix2_probe_registry()
  cl <- hr_mock_client(function(messages, params) "I do not know.")
  p <- suppressWarnings(hr_probe_window(cl, "openrouter/fix2-large", max_usd = 5,
                                        lengths = c(1000, 2000), register = TRUE))
  expect_true(is.na(p$effective_window))
  expect_true(is.na(p$registered_as))
  expect_true(is.na(hr_model_info("fix2-large")$effective_window))
})

test_that("a model with no entry to store in is refused before any request", {
  fix2_probe_registry()
  counter <- new.env()
  counter$n <- 0L
  info <- hr_model_info("fix2-large")
  info$lookup_id <- "fix2-nowhere"
  expect_true(is.na(harnessr:::probe_entry_id("fix2-nowhere", info)))
  testthat::local_mocked_bindings(probe_entry_id = function(model, info) NA_character_,
                                  .package = "harnessr")
  expect_error(
    hr_probe_window(fix2_probe_recaller(counter), "fix2-large", max_usd = 5,
                    lengths = c(1000, 2000), register = TRUE),
    class = "gr_bad_setting")
  expect_identical(counter$n, 0L)
  # Without `register` the same probe runs.
  expect_no_error(hr_probe_window(fix2_probe_recaller(counter), "fix2-large", max_usd = 5,
                                  lengths = 1000))
  expect_identical(counter$n, 3L)
})

test_that("a registry that will not take the figure warns and the result is returned", {
  fix2_probe_registry()
  counter <- new.env()
  counter$n <- 0L
  # The entry goes away while the probe runs, so storing fails at the end.
  state <- harnessr:::hr_state
  gone <- function() {
    if (counter$n == 6L) state$models[["fix2-large"]] <- NULL
  }
  p <- NULL
  expect_warning(
    p <- hr_probe_window(fix2_probe_recaller(counter, during = gone), "fix2-large", max_usd = 5,
                         lengths = c(1000, 2000), register = TRUE),
    class = "hr_probe_not_registered")
  expect_s3_class(p, "hr_window_probe")
  expect_identical(p$effective_window, 2000L)
  expect_true(is.na(p$registered_as))
  expect_gt(p$spent_usd, 0)
})
