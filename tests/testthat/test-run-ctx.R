# test-run-ctx.R: the run snapshot a parallel batch hands its workers
# (new_hr_ctx(), format_hr_ctx(), worker_item()), and the API key it carries.
#
# The parallel tests run the installed harnessr in each worker. Reinstall the
# package into the library before running them, or a worker runs the old code.

# skip_if_no_future() is in helper-parallel.R.

fake_key <- "sk-FAKE123"

# Whether the fake key appears anywhere in `x`, however it is stored.
has_fake_key <- function(x) {
  any(grepl(fake_key, deparse(x, control = "all"), fixed = TRUE))
}

# Whether the fake key appears in any file name or file under `dir`.
dir_has_fake_key <- function(dir) {
  files <- list.files(dir, recursive = TRUE, full.names = TRUE, all.files = TRUE)
  any(grepl(fake_key, files, fixed = TRUE)) ||
    any(vapply(files, function(f) {
      length(grepRaw(fake_key, readBin(f, "raw", file.size(f)), fixed = TRUE)) > 0L
    }, logical(1)))
}

test_that("new_hr_ctx() checks what it is given once, where it is built", {
  ctx <- harnessr:::new_hr_ctx(key = fake_key, parent_meta = list(run = "a"),
                               governor = hr_governor(max_calls = 3),
                               draw = list(index = 2L, scope = "armA"),
                               packages = c("harnessr", "harnessr"))
  expect_s3_class(ctx, "hr_ctx")
  expect_identical(ctx$packages, "harnessr")
  expect_error(harnessr:::new_hr_ctx(key = NA_character_), class = "gr_bad_ctx")
  expect_error(harnessr:::new_hr_ctx(key = c("a", "b")), class = "gr_bad_ctx")
  expect_error(harnessr:::new_hr_ctx(opts = "x"), class = "gr_bad_ctx")
  expect_error(harnessr:::new_hr_ctx(governor = list(max_calls = 1)), class = "gr_bad_ctx")
  expect_error(harnessr:::new_hr_ctx(packages = 1), class = "gr_bad_ctx")
  expect_error(harnessr:::format_hr_ctx(list()), class = "gr_bad_ctx")
})

test_that("format_hr_ctx() says a key is set and never shows it", {
  ctx <- harnessr:::new_hr_ctx(key = fake_key, opts = hr_options(),
                               regs = harnessr:::worker_state(),
                               parent_meta = list(run = "a"),
                               governor = hr_governor(max_calls = 3),
                               draw = list(index = 2L, scope = "armA"),
                               globals = list(helper = function() 1), packages = "harnessr")
  txt <- harnessr:::format_hr_ctx(ctx)
  expect_type(txt, "character")
  expect_false(any(grepl(fake_key, txt, fixed = TRUE)))
  expect_true("  key: set" %in% txt)
  expect_true(any(grepl("max_calls 3", txt, fixed = TRUE)))
  expect_true(any(grepl("index 2, scope armA", txt, fixed = TRUE)))
  expect_true(any(grepl("globals: helper", txt, fixed = TRUE)))
  expect_true("  key: none" %in% harnessr:::format_hr_ctx(harnessr:::new_hr_ctx()))
})

test_that("an item sets the key while it runs and puts the prior value back", {
  read_key <- function(item, trace) Sys.getenv("OPENAI_API_KEY", unset = "<unset>")
  wrapped <- harnessr:::worker_item(read_key, harnessr:::new_hr_ctx(key = fake_key), NULL)

  withr::local_envvar(OPENAI_API_KEY = NA)
  expect_identical(wrapped(1)$value, fake_key)
  expect_true(is.na(Sys.getenv("OPENAI_API_KEY", unset = NA)))

  withr::local_envvar(OPENAI_API_KEY = "sk-prior")
  expect_identical(wrapped(1)$value, fake_key)
  expect_identical(Sys.getenv("OPENAI_API_KEY"), "sk-prior")

  # An item that fails puts it back too.
  failing <- harnessr:::worker_item(function(item, trace) stop("boom"),
                                    harnessr:::new_hr_ctx(key = fake_key), NULL)
  expect_s3_class(failing(1)$error, "error")
  expect_identical(Sys.getenv("OPENAI_API_KEY"), "sk-prior")

  # A snapshot with no key leaves the environment alone.
  nokey <- harnessr:::worker_item(read_key, harnessr:::new_hr_ctx(), NULL)
  expect_identical(nokey(1)$value, "sk-prior")
})

test_that("the function a worker runs keeps the snapshot without its globals", {
  ctx <- harnessr:::new_hr_ctx(globals = list(big = seq_len(1e5)), packages = "harnessr")
  wrapped <- harnessr:::worker_item(function(item, trace) item, ctx, NULL)
  kept <- get("ctx", environment(wrapped))
  expect_s3_class(kept, "hr_ctx")
  expect_identical(kept$globals, list())
  expect_identical(kept$packages, character(0))
})

test_that("a mock batch never sets the key, and the worker's value is what it was", {
  skip_if_no_future()
  withr::local_envvar(OPENAI_API_KEY = NA)
  withr::local_options(harnessr.api_key = fake_key)
  cl <- hr_mock_client(function(messages, params) {
    Sys.getenv("OPENAI_API_KEY", unset = "<unset>")
  })
  got <- harnessr:::gr_lapply(1:4, function(i, trace) {
    list(seen = hr_call(cl, "hi", trace = trace)$text,
         after = Sys.getenv("OPENAI_API_KEY", unset = "<unset>"), pid = Sys.getpid())
  }, parallel = TRUE, workers = 2, client = cl)
  expect_false(any(vapply(got, `[[`, integer(1), "pid") == Sys.getpid()))
  expect_identical(vapply(got, `[[`, character(1), "seen"), rep("<unset>", 4))
  expect_identical(vapply(got, `[[`, character(1), "after"), rep("<unset>", 4))
  expect_true(is.na(Sys.getenv("OPENAI_API_KEY", unset = NA)))
})

test_that("a worker's key does not outlive its item", {
  skip_if_no_future()
  withr::local_envvar(OPENAI_API_KEY = NA)
  old_plan <- future::plan()
  on.exit(future::plan(old_plan), add = TRUE)
  future::plan(future::multisession, workers = 2)
  wrapped <- harnessr:::worker_item(function(item, trace) {
    Sys.getenv("OPENAI_API_KEY", unset = "<unset>")
  }, harnessr:::new_hr_ctx(key = fake_key), NULL)
  # The item and then a read of the environment, both in one worker process.
  got <- future::value(future::future({
    during <- wrapped(1)$value
    list(during = during, after = Sys.getenv("OPENAI_API_KEY", unset = "<unset>"),
         pid = Sys.getpid())
  }, packages = "harnessr", seed = TRUE))
  expect_false(identical(got$pid, Sys.getpid()))
  expect_identical(got$during, fake_key)
  expect_identical(got$after, "<unset>")
})

test_that("a backend handler that reads the environment gets the key in parallel", {
  skip_if_no_future()
  local_registries()
  withr::local_envvar(OPENAI_API_KEY = NA)
  withr::local_options(harnessr.api_key = fake_key)
  # The handler answers whether it saw the key, never the key itself, so the
  # scans below look only at what harnessr recorded.
  cl <- hr_backend_client(function(messages, params) {
    if (identical(Sys.getenv("OPENAI_API_KEY"), "sk-FAKE123")) "key seen" else "no key"
  }, model = "gpt-4o", id = "ctx-backend")
  cache_dir <- withr::local_tempdir("ctx-cache")
  cl <- hr_cache_client(cl, hr_cache(cache_dir))
  tr <- hr_trace()
  got <- harnessr:::gr_lapply(1:4, function(i, trace) {
    list(text = hr_call(cl, sprintf("item %d", i), trace = trace)$text, pid = Sys.getpid())
  }, parallel = TRUE, workers = 2, trace = tr, client = cl)
  expect_false(any(vapply(got, `[[`, integer(1), "pid") == Sys.getpid()))
  expect_identical(vapply(got, `[[`, character(1), "text"), rep("key seen", 4))
  expect_identical(tr$calls, 4L)
  # This process's environment is as it was.
  expect_true(is.na(Sys.getenv("OPENAI_API_KEY", unset = NA)))

  # The key is in none of what the run recorded or keyed.
  expect_false(has_fake_key(tr$config))
  expect_false(grepl(fake_key, as_json(tr), fixed = TRUE))
  expect_gt(length(list.files(cache_dir, recursive = TRUE)), 0L)
  expect_false(dir_has_fake_key(cache_dir))

  # A key mixed into a cache key is hashed, so the scan above cannot see it.
  # The same prompts run here with no key must give the same cache entries.
  withr::local_options(harnessr.api_key = NULL)
  keyless_dir <- withr::local_tempdir("ctx-cache-keyless")
  cl2 <- hr_cache_client(hr_backend_client(function(messages, params) "no key",
                                           model = "gpt-4o", id = "ctx-backend"),
                         hr_cache(keyless_dir))
  harnessr:::gr_lapply(1:4, function(i, trace) {
    hr_call(cl2, sprintf("item %d", i), trace = trace)$text
  }, parallel = FALSE, trace = hr_trace(), client = cl2)
  entries <- function(dir) sort(basename(list.files(dir, recursive = TRUE)))
  expect_identical(entries(cache_dir), entries(keyless_dir))
})

test_that("a key set as an option reaches the items of a batch, and does not stay", {
  withr::local_envvar(OPENAI_API_KEY = NA, ANTHROPIC_API_KEY = NA)
  withr::local_options(harnessr.api_key = fake_key)
  key_of <- function(cl) harnessr:::messages_key_value(cl$api_key)
  # Without the future packages the batch runs here, and says so.
  batch <- function(cl) suppressWarnings(harnessr:::gr_lapply(1:4, function(i, trace) {
    key_of(cl)
  }, parallel = TRUE, workers = 2, client = cl), classes = "gr_parallel_unavailable")
  cl <- hr_client(model = "m", api = "messages")
  expect_identical(batch(cl), rep(list(fake_key), 4))
  # A client's own key comes first.
  own <- hr_client(model = "m", api = "messages", api_key = "sk-own")
  expect_identical(batch(own), rep(list("sk-own"), 4))

  # As in a worker: the option is there for the item alone.
  ctx <- harnessr:::new_hr_ctx(key_option = fake_key)
  expect_false(any(grepl(fake_key, harnessr:::format_hr_ctx(ctx), fixed = TRUE)))
  wrapped <- harnessr:::worker_item(function(item, trace) {
    if (item == 2) stop("boom")
    getOption("harnessr.api_key")
  }, ctx, NULL)
  withr::local_options(harnessr.api_key = NULL)
  expect_identical(wrapped(1)$value, fake_key)
  expect_null(getOption("harnessr.api_key"))
  expect_s3_class(wrapped(2)$error, "error")
  expect_null(getOption("harnessr.api_key"))
})

test_that("a key set after the workers started reaches a Messages client, and does not stay", {
  withr::local_envvar(OPENAI_API_KEY = NA, ANTHROPIC_API_KEY = NA)
  withr::local_options(harnessr.api_key = NULL)
  # A plan that is already running, as in an app whose user gives the key
  # later. Without the future packages the batch runs here, and says so.
  if (requireNamespace("future", quietly = TRUE)) {
    old_plan <- future::plan()
    on.exit(future::plan(old_plan), add = TRUE)
    future::plan(future::multisession, workers = 2)
    future::value(lapply(1:2, function(i) future::future(i)))
  }
  Sys.setenv(ANTHROPIC_API_KEY = fake_key)
  batch <- function(cl) {
    suppressWarnings(harnessr:::gr_lapply(1:4, function(i, trace) {
      harnessr:::messages_key_value(cl$api_key)
    }, parallel = TRUE, workers = 2, client = cl), classes = "gr_parallel_unavailable")
  }
  expect_identical(batch(hr_client(model = "m", api = "messages")), rep(list(fake_key), 4))
  # A client's own key comes first.
  own <- hr_client(model = "m", api = "messages", api_key = "sk-own")
  expect_identical(batch(own), rep(list("sk-own"), 4))
  # A mock sends no key, so a worker is given none, and the items above left
  # none behind.
  if (requireNamespace("future.apply", quietly = TRUE)) {
    mock <- hr_mock_client(function(messages, params) "x")
    seen <- harnessr:::gr_lapply(1:4, function(i, trace) {
      Sys.getenv("ANTHROPIC_API_KEY", unset = "<unset>")
    }, parallel = TRUE, workers = 2, client = mock)
    expect_identical(seen, rep(list("<unset>"), 4))
  }
})

test_that("an item is given the Anthropic key for as long as it runs", {
  withr::local_envvar(ANTHROPIC_API_KEY = NA)
  ctx <- harnessr:::new_hr_ctx(key_anthropic = fake_key)
  expect_true("  key: set" %in% harnessr:::format_hr_ctx(ctx))
  expect_false(any(grepl(fake_key, harnessr:::format_hr_ctx(ctx), fixed = TRUE)))
  expect_error(harnessr:::new_hr_ctx(key_anthropic = NA_character_), class = "gr_bad_ctx")
  now <- function() Sys.getenv("ANTHROPIC_API_KEY", unset = "<unset>")
  wrapped <- harnessr:::worker_item(function(item, trace) {
    if (item == 2) stop("boom")
    now()
  }, ctx, NULL)
  expect_identical(wrapped(1)$value, fake_key)
  expect_identical(now(), "<unset>")
  expect_s3_class(wrapped(2)$error, "error")
  expect_identical(now(), "<unset>")
  # A key the worker had is put back.
  Sys.setenv(ANTHROPIC_API_KEY = "sk-before")
  wrapped <- harnessr:::worker_item(function(item, trace) now(), ctx, NULL)
  expect_identical(wrapped(1)$value, fake_key)
  expect_identical(now(), "sk-before")
})
