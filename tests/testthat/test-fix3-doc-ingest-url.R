# Fixes from the third review: R/doc-ingest-url.R.

test_that("is_url() answers for text holding bytes that are not UTF-8", {
  bad <- rawToChar(as.raw(c(charToRaw("Revenue rose in caf"), 0xe9,
                            charToRaw(" sales by 12 percent over the year."))))
  expect_false(harnessr:::is_url(bad))
  addr <- rawToChar(as.raw(c(charToRaw(" https://example.org/caf"), 0xe9, charToRaw(".pdf\n"))))
  expect_true(harnessr:::is_url(addr))
  lat <- "https://example.org/caf\xe9.pdf"
  Encoding(lat) <- "latin1"
  expect_true(harnessr:::is_url(lat))
  expect_true(harnessr:::is_url(" https://example.org/report.pdf\n"))
  expect_false(harnessr:::is_url("see https://example.org/report.pdf"))
})

test_that("a host written with fullwidth or ideographic characters is read as curl reads it", {
  local <- c("http://127。0。0。1/", "http://127．0．0．1/",
             "http://127｡0｡0｡1/", "http://１２７.0.0.1/",
             "http://ｌｏｃａｌｈｏｓｔ/",
             "http://ＬＯＣＡＬＨＯＳＴ:8080/x",
             "http://localhost。/", "http://169。254。169。254/latest")
  for (u in local) expect_true(harnessr:::url_is_local(u), info = u)
  # As fetch_url() passes it on: percent-encoded.
  for (u in local) expect_true(harnessr:::url_is_local(utils::URLencode(u)), info = u)
  expect_identical(harnessr:::url_host("http://Ｅxample。org:8443/x"),
                   list(name = "example.org", port = 8443L))
  expect_false(harnessr:::url_is_local("http://8。8。8。8/"))
  # Plain names and addresses are read as before.
  expect_identical(harnessr:::url_host("https://Example.org./x")$name, "example.org")
  expect_identical(harnessr:::url_host("http://bücher.de/")$name, "bücher.de")
  expect_true(harnessr:::url_is_local("http://127.0.0.1/"))
  expect_false(harnessr:::url_is_local("http://example.org/"))
})

test_that("a host with characters outside ASCII that cannot be looked up is refused", {
  asked <- character(0)
  none <- function(host) { asked <<- c(asked, host); NULL }
  for (u in c("http://①②⑦.0.0.1/", "http://ⓛocalhost/x?token=SECRETSIG")) {
    err <- expect_error(harnessr:::url_download(utils::URLencode(u), withr::local_tempfile(),
                                                allow_local = FALSE, lookup = none),
                        "outside ASCII", class = "gr_url_error")
    expect_no_match(conditionMessage(err), "SECRETSIG", fixed = TRUE)
  }
  expect_length(asked, 2L)
  # One that resolves to this machine is refused for that, as any name is.
  expect_error(harnessr:::url_download("http://ⓛocalhost/", withr::local_tempfile(),
                                       allow_local = FALSE, lookup = function(host) "127.0.0.1"),
               "resolves to 127.0.0.1", class = "gr_url_error")
})

test_that("an ASCII name that cannot be looked up and a resolvable one are fetched as before", {
  seen <- list()
  testthat::local_mocked_bindings(
    GET = function(url, ...) {
      seen[[length(seen) + 1L]] <<- list(url = url, opts = unlist(lapply(list(...), function(a) {
        if (inherits(a, "request")) a$options else NULL
      }), recursive = FALSE))
      structure(list(status_code = 200L, headers = list(`content-type` = "text/plain")),
                class = "response")
    },
    status_code = function(x) x$status_code,
    headers = function(x) x$headers,
    .package = "httr")
  got <- harnessr:::url_download("https://example.org/a", withr::local_tempfile(),
                                 allow_local = FALSE, lookup = function(host) NULL)
  expect_identical(got$status, 200L)
  expect_null(seen[[1]]$opts$resolve)
  got <- harnessr:::url_download("https://bücher.example/a", withr::local_tempfile(),
                                 allow_local = FALSE, lookup = function(host) "93.184.215.14")
  expect_identical(got$status, 200L)
  expect_identical(seen[[2]]$opts$resolve, "bücher.example:443:93.184.215.14")
  # The option that lifts the check lifts this refusal too.
  got <- harnessr:::url_download("https://bücher.example/a", withr::local_tempfile(),
                                 allow_local = TRUE, lookup = function(host) stop("not asked"))
  expect_identical(got$status, 200L)
})

test_that("6to4 and translated IPv6 forms of a local IPv4 address are local", {
  for (u in c("http://[2002:7f00:1::]/", "http://[2002:a9fe:a9fe::1]/", "http://[2002:c0a8:101:1::2]:8080/",
              "http://[::ffff:0:127.0.0.1]/", "http://[::ffff:0:a00:1]/")) {
    expect_true(harnessr:::url_is_local(u), info = u)
  }
  expect_true(harnessr:::ip_is_local("2002:0a00:0001::1"))
  for (u in c("http://[2002:808:808::1]/", "http://[::ffff:0:8.8.8.8]/",
              "http://[2606:2800:21f:cb07::1]/", "http://[2001:4860:4860::8888]/")) {
    expect_false(harnessr:::url_is_local(u), info = u)
  }
})

test_that("raw spaces in an address that is partly encoded are encoded too", {
  seen <- character(0)
  local_mocked_bindings(url_download = function(url, dest) {
    seen <<- c(seen, url)
    writeLines("The report says revenue rose.", dest)
    list(status = 200L, type = "text/plain")
  }, .package = "harnessr")
  ask <- function(u) {
    unlink(harnessr:::fetch_url(u), expand = FALSE)
    seen[length(seen)]
  }
  expect_identical(ask("https://x.example/a%20b/c d.txt"), "https://x.example/a%20b/c%20d.txt")
  expect_identical(ask("https://x.example/a%2520b/c d.txt"), "https://x.example/a%2520b/c%20d.txt")
  expect_identical(ask("https://x.example/a%2fb/c%2Fd.txt?q=1&r=[2]#s"),
                   "https://x.example/a%2fb/c%2Fd.txt?q=1&r=[2]#s")
  expect_identical(ask("https://x.example/a b/100%.txt"), "https://x.example/a%20b/100%25.txt")
  expect_identical(ask("https://x.example/%C3%A9/\u00e9.txt"), "https://x.example/%C3%A9/%C3%A9.txt")
})
