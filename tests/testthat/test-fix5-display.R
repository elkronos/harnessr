# Fixes in what is shown of a run:
# - report_url_text() (R/core-util-html.R): a password with a quote or an
#   angle bracket in it, and text next to an address;
# - an address with a password in a printed client, result and trace, and in
#   the events and parameters of hr_trace_html();
# - unknown token counts in the timeline;
# - token totals too large for an integer in hr_trace_cost().

fx5_shown <- function(x) harnessr:::report_url_text(x)

test_that("a user name and password are hidden whatever the password holds", {
  hidden <- c(
    "https://u:pw@h.org/x" = "https://h.org/x",
    "at 'https://u:p'w@h.org/x' failed" = "at 'https://h.org/x' failed",
    "\"https://u:p\"w@h.org/x\"" = "\"https://h.org/x\"",
    "https://u:p<w>@h.org/x" = "https://h.org/x",
    "https://u:p@q'r@h.org/x end" = "https://h.org/x end",
    "https://u:80'x@h.org/z" = "https://h.org/z",
    "https://u:12@h.org:8080/z" = "https://h.org:8080/z",
    "https://o'b:pw@h.org/x" = "https://h.org/x",
    "https://user@h.org/x" = "https://h.org/x",
    "https://:pw@h.org" = "https://h.org",
    "https://u:p'w@[::1]:80/x" = "https://[::1]:80/x",
    "HTTP://U:P@H.org/" = "HTTP://H.org/",
    "https://h.org/a and https://u:p@k.org" = "https://h.org/a and https://k.org")
  expect_identical(fx5_shown(names(hidden)), unname(hidden))
})

test_that("text next to an address is kept", {
  same <- c(
    "see 'https://a.org','me@b.org'",
    "{\"url\":\"https://a.org\",\"m\":\"x@y.org\"}",
    "{\"url\":\"https://a.org:80\",\"m\":\"x@y.org\"}",
    "{\"url\":\"http://server:11434\",\"m\":\"x@y.org\"}",
    "{\"url\":\"https://[::1]:80\",\"m\":\"x@y.org\"}",
    "<a href='https://a.org/x'>mail me@b.org</a>",
    "<https://a.org:80>me@b.org", "https://a.org:80, me@b.org",
    "https://[::1]:80/x", "x://y and me@b.org", "https:// and me@b.org",
    "mail me@b.org: a://b", "no address", "", NA)
  expect_identical(fx5_shown(same), same)
  expect_identical(fx5_shown("{\"url\":\"https://u:pw@a.org\",\"m\":\"x@y.org\"}"),
                   "{\"url\":\"https://a.org\",\"m\":\"x@y.org\"}")
  expect_identical(fx5_shown("{\"url\":\"https://u:p'w@gw:80\",\"m\":\"x@y.org\"}"),
                   "{\"url\":\"https://gw:80\",\"m\":\"x@y.org\"}")
  expect_identical(fx5_shown("'https://u:p@h.org','https://v:q@i.org'"),
                   "'https://h.org','https://i.org'")
  expect_match(fx5_shown("https://a.org/x?sig=abc end"),
               "^https://a\\.org/x\\?\\[query hidden [0-9a-f]{6}\\] end$")
})

test_that("JSON text inside JSON text and any space of Unicode end an address", {
  json <- "{\\\"url\\\":\\\"https://a.org:80\\\",\\\"m\\\":\\\"x@y.org\\\"}"
  expect_identical(fx5_shown(json), json)
  expect_identical(fx5_shown(sub("https://", "https://u:p'w@", json, fixed = TRUE)), json)
  for (space in c("\u2003", "\u3000")) {
    expect_identical(fx5_shown(paste0("https://a.org", space, "https://u:pw@b.org")),
                     paste0("https://a.org", space, "https://b.org"))
  }
})

test_that("a long text with addresses is read whole, in time that grows with its length", {
  took <- function(n) {
    x <- c(paste0("https://u:pw@", strrep("a.", n)),
           paste0("https://u:pw", strrep("@b", n), "@h.org"))
    system.time(shown <- expect_no_warning(fx5_shown(x)))[["elapsed"]] +
      if (any(grepl("pw", shown, fixed = TRUE))) Inf else 0
  }
  # Read again for each dot of the host, this took about a minute.
  expect_lt(took(2.5e5), 20)
})

test_that("a stray byte does not stop the search", {
  x <- rawToChar(c(charToRaw("https://u:pw@h.org "), as.raw(0xff)))
  expect_identical(expect_no_warning(fx5_shown(x)), "https://h.org <ff>")
})

test_that("a printed client shows its address without the password", {
  shown <- function(url) {
    utils::capture.output(print(hr_client("gpt-4o-mini", api_key = "k", base_url = url)))[1]
  }
  expect_match(shown("https://bob:hunter22@gw.org/v1"), "base_url=https://gw.org/v1", fixed = TRUE)
  expect_match(shown("https://gw.org:8080/v1"), "base_url=https://gw.org:8080/v1", fixed = TRUE)
  cl <- hr_client("gpt-4o-mini", api_key = "k", base_url = "https://bob:hunter22@gw.org/v1")
  expect_identical(cl$base_url, "https://bob:hunter22@gw.org/v1")
})

test_that("a run that failed at an address with a password shows it nowhere", {
  url <- "https://bob:hunt'er22@gw.org/v1"
  err <- sprintf("cannot open '%s'", url)
  tr <- hr_trace()
  res <- suppressWarnings(hr_call(hr_mock_client(function(m, p) stop(err)), "hi", trace = tr))
  expect_false(res$ok)
  expect_match(res$error, url, fixed = TRUE)
  tr$steps[[1]]$params_sent$base_url <- url
  before <- list(tr$steps, tr$errors)
  printed <- c(utils::capture.output(print(res)), utils::capture.output(print(tr)))
  expect_false(any(grepl("er22", printed, fixed = TRUE)))
  expect_length(grep("cannot open 'https://gw.org/v1'", printed, fixed = TRUE), 2L)
  # Cut to 160 characters after the password is taken out, not before.
  long <- tr$errors[[1]]
  long$error <- paste0(strrep("x", 140), " https://bob:", strrep("s", 40), "@gw.org/v1")
  cut <- hr_trace()
  cut$errors <- list(long)
  expect_false(any(grepl("sss", utils::capture.output(print(cut)), fixed = TRUE)))
  for (text in c("none", "collapsed")) {
    out <- withr::local_tempfile(fileext = ".html")
    suppressWarnings(hr_trace_html(tr, out, text = text))
    page <- paste(readLines(out, warn = FALSE), collapse = "\n")
    expect_false(grepl("er22", page, fixed = TRUE))
    expect_identical(grepl("<td>https://gw.org/v1</td>", page, fixed = TRUE), text == "collapsed")
  }
  # Only what is shown changes.
  expect_identical(list(tr$steps, tr$errors), before)
})

test_that("printed errors without an address are as they were", {
  tr <- hr_trace()
  res <- suppressWarnings(hr_call(hr_mock_client(function(m, p) stop("HTTP 401 for me@b.org")),
                                  "hi", trace = tr))
  expect_match(utils::capture.output(print(res))[1], "HTTP 401 for me@b.org", fixed = TRUE)
  expect_true(any(grepl("first error:.*HTTP 401 for me@b.org", utils::capture.output(print(tr)))))
})

test_that("the timeline writes an unknown count as unknown and a true 0 as 0", {
  title <- function(input, output) {
    tr <- hr_trace()
    invisible(hr_call(hr_mock_client(), "hi", trace = tr))
    tr$steps[[1]]$tokens$input <- input
    tr$steps[[1]]$tokens$output <- output
    out <- withr::local_tempfile(fileext = ".html")
    suppressWarnings(hr_trace_html(tr, out, timeline = TRUE))
    page <- paste(readLines(out, warn = FALSE), collapse = "\n")
    regmatches(page, regexpr("<title>step 1:[^<]*", page))
  }
  expect_identical(title(NA_integer_, 4L),
                   "<title>step 1: request, unknown tokens in, 4 out")
  expect_identical(title(NA_integer_, NA_integer_),
                   "<title>step 1: request, unknown tokens in, unknown out")
  expect_identical(title(0L, 12L), "<title>step 1: request, 0 tokens in, 12 out")
})

test_that("token totals above the integer range are numbers, and others stay integers", {
  run <- function(n) {
    tr <- hr_trace()
    for (i in seq_along(n)) invisible(hr_call(hr_mock_client(), paste("hi", i), trace = tr))
    for (i in seq_along(n)) {
      tr$steps[[i]]$tokens <- list(input = n[i], output = n[i], reasoning = n[i],
                                   cached_input = n[i])
    }
    tr
  }
  cols <- c("paid_in", "paid_out", "paid_reasoning", "paid_cached_in")
  big <- run(rep(1500000000L, 3))
  cost <- expect_no_warning(hr_trace_cost(big))
  for (col in cols) expect_identical(cost[[col]], 4.5e9)
  out <- withr::local_tempfile(fileext = ".html")
  suppressWarnings(hr_trace_html(big, out))
  expect_true(any(grepl(">4500000000<", readLines(out, warn = FALSE), fixed = TRUE)))
  cost <- hr_trace_cost(run(c(10L, 20L)))
  for (col in cols) expect_identical(cost[[col]], 30L)
  expect_identical(hr_trace_cost(run(c(10L, NA)))$paid_in, NA_integer_)
})

test_that("a comparison's token total above the integer range is a number", {
  step <- function(n) list(label = "x", kind = "request", ok = TRUE, model = "mock-model",
                           tokens = list(input = n, output = n, provenance = "reported"))
  cost <- expect_no_warning(harnessr:::recipe_cost(lapply(rep(1500000000L, 3), step)))
  expect_identical(c(cost$tokens_in, cost$tokens_out), c(4.5e9, 4.5e9))
  expect_identical(harnessr:::recipe_cost(list(step(10L), step(20L)))$tokens_in, 30L)
  expect_identical(harnessr:::recipe_cost(list())$tokens_in, 0L)
  expect_identical(harnessr:::recipe_cost(list(step(NA_integer_)))$tokens_in, NA_integer_)
})

test_that("no part of a report shows the credentials of an address an event holds", {
  url <- "https://bob:hunter2pw@ex.org/v1?token=abcq1w2e3"
  tr <- hr_trace()
  hr_trace_event(tr, "setup", key = "base_url", value = url, source = "argument")
  hr_trace_event(tr, "policy", action = paste("fetch", url), decision = "deny", rule = "r")
  hr_trace_event(tr, "tool", name = paste("get", url), call_id = "c1", status = "ok")
  hr_trace_event(tr, "setup", key = "tools.extra", value = "R/a.R?", source = "argument")
  hr_call(hr_mock_client(function(m, p) stop("cannot open ", url)), "hi", trace = tr)
  for (text in c("none", "collapsed")) for (timeline in c(FALSE, TRUE)) {
    out <- tempfile(fileext = ".html")
    suppressWarnings(hr_trace_html(tr, out, text = text, timeline = timeline))
    page <- paste(readLines(out, warn = FALSE), collapse = "\n")
    unlink(out, expand = FALSE)
    expect_false(grepl("hunter2pw|abcq1w2e3", page))
    expect_match(page, "https://ex.org/v1?[query hidden", fixed = TRUE)
    # What is no address is as it was, and a missing value is still a dash.
    expect_match(page, "<td>R/a.R?</td>", fixed = TRUE)
    expect_false(grepl("<td>NA</td>", page, fixed = TRUE))
  }
})
