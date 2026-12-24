# Keys, hashes and splits that must not depend on the session: its number
# options and its locale. Nothing here calls a model.

review_schema <- function(description = "a number", maximum = 0.35) {
  list(type = "object",
       properties = list(x = list(type = "number", maximum = maximum,
                                  description = description)),
       required = list("x"))
}

review_messages <- list(list(role = "user", content = "How much?"))

# One of each key and hash, over the numbers that print in more than one way.
review_keys <- function() {
  ns <- asNamespace("harnessr")
  cl <- hr_mock_client("x")
  cl$.client_id <- "fixed"
  out <- character(0)
  for (temp in list(NULL, 0, 0.35, 1e-5)) for (cap in c(300, 100000)) {
    for (sc in list(NULL, review_schema(), review_schema(maximum = 200000))) {
      ex <- list(top_p = 0.9, k = 100000)
      out <- c(out, ns$cache_key(cl, review_messages, "m", cap, temp, sc, "n", ex),
               ns$replay_key(review_messages, "m", NULL, temp, cap, sc, "n"),
               ns$legacy_cache_key_v2(cl, review_messages, "m", cap, temp, sc, "n", ex))
    }
  }
  c(out, hr_hash(list(0.35, 300000, 0.00002)), hr_hash(list(0.35, 1e5), exact = FALSE),
    hr_hash(eval(quote(function(x) x + 300000), globalenv())),
    ns$gr_hash(list(0.35, 300000)))
}

test_that("keys and hashes do not depend on OutDec or scipen", {
  base <- review_keys()
  # Written down, so the fix is known to have moved nothing at the defaults.
  expect_identical(hr_hash(list(0.35, 300000, 0.00002)),
                   "a32d8c0ae0b20f3240b8829649e180e1e37e37a43c2ee00a573ed4b367323c64")
  for (o in list(list(OutDec = ","), list(scipen = 999), list(scipen = -9))) {
    withr::with_options(o, {
      expect_identical(review_keys(), base)
      # The caller's options are as they were.
      expect_equal(options(names(o)), o)
    })
  }
})

test_that("a decimal cluster id stays in its split under OutDec", {
  ids <- c(0.35, 1 / 3, 12.5, 7)
  base <- suppressWarnings(hr_assign_splits(ids, seed = 1)$clusters$u)
  withr::local_options(OutDec = ",")
  expect_identical(suppressWarnings(hr_assign_splits(ids, seed = 1)$clusters$u), base)
})

test_that("a recording replays and a cache answers under other number options", {
  local_registries()
  hr_register_model("review-m", context_window = 300000, max_output = 200000, input_usd = 1,
                    output_usd = 1)
  asked <- 0L
  cl <- hr_mock_client(function(m, p) { asked <<- asked + 1L; '{"x":1}' })
  cl <- hr_cache_client(cl, hr_cache(withr::local_tempdir()))
  ask <- function(client, trace = NULL) {
    hr_call(client, "How much?", model = "review-m", temperature = 0.7, max_output = 100000,
            schema = review_schema(maximum = 100000), trace = trace)
  }
  tr <- hr_trace()
  expect_true(ask(cl, tr)$ok)
  for (o in list(list(OutDec = ","), list(scipen = 999))) withr::with_options(o, {
    expect_true(ask(cl)$cached)
    expect_true(ask(hr_replay_client(tr))$ok)
  })
  expect_identical(asked, 1L)
})

test_that("text with no label or a latin1 one hashes alike in a C locale", {
  bare <- unmarked("Z\u00fcrich.pdf")
  lat <- iconv("caf\u00e9", "UTF-8", "latin1")
  # Declared latin1, with bytes that also read as UTF-8: two characters.
  trick <- "\xc3\xa9"
  Encoding(trick) <- "latin1"
  values <- list(bare, c(bare, "Z\u00fcrich.pdf", lat), list(a = lat, b = bare), trick,
                 stats::setNames(list(1), bare), stats::setNames(c(1, 2), c(bare, "b")),
                 factor(bare))
  hashes <- function() c(vapply(values, hr_hash, ""), vapply(values, hr_hash, "", exact = FALSE))
  here <- hashes()
  expect_identical(hr_hash(bare), hr_hash("Z\u00fcrich.pdf"))
  expect_false(identical(hr_hash(trick), hr_hash("\u00e9")))
  withr::local_locale(LC_CTYPE = "C")
  expect_identical(hashes(), here)
})

test_that("a document read from a file stays in its split in a C locale", {
  ids <- c(unmarked("Z\u00fcrich.pdf"), "b.pdf", unmarked("\u00c5rhus.pdf"))
  u <- function(seed) suppressWarnings(hr_assign_splits(ids, seed = seed)$clusters$u)
  here <- c(u("s1"), u(unmarked("gr\u00fcn")))
  withr::local_locale(LC_CTYPE = "C")
  expect_identical(c(u("s1"), u(unmarked("gr\u00fcn"))), here)
})

test_that("a schema or tool in unlabelled text keeps its key and goes out whole in a C locale", {
  local_registries()
  bare <- unmarked("Stra\u00dfe")
  tool <- list(hr_tool("t", "d", parameters = review_schema(bare)))
  ns <- asNamespace("harnessr")
  # The bytes are compared, not the text: a C locale prints them its own way.
  look <- function() {
    cl <- hr_client(api_key = "sk-local-test-not-a-key", api = "chat",
                    base_url = "https://x.invalid", model = "mock-model")
    body <- quiet(ns$build_request_body(cl, review_messages, "mock-model", 100L, NULL,
                                        review_schema(bare), "n", hr_model_info("mock-model"),
                                        list(), tools = tool))
    json <- jsonlite::toJSON(body, auto_unbox = TRUE, digits = NA)
    list(ns$replay_key(review_messages, "m", schema = review_schema(bare), tools = tool),
         charToRaw(enc2utf8(as.character(json))), ns$json_sha256(review_schema(bare)))
  }
  here <- look()
  withr::local_locale(LC_CTYPE = "C")
  expect_identical(look(), here)
})
