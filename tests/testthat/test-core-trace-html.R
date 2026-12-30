# test-core-trace-html.R: hr_trace_html(), one trace as one HTML page.
#
# fixtures/trace-html/run.json is a trace saved by hr_trace_save() from a
# backend client, with its run id, start and step times then fixed by hand so
# the page is the same on every machine: two priced requests (one answered by
# a dated model), a failed request, a cached one, an agreement signal, two
# refusals and the budget stop. th-priced is priced below, th-reason is not.

th_fixture <- function() test_path("fixtures", "trace-html", "run.json")

# Prices for the fixture's priced model, dated, and no stale-price warning,
# so the page does not change with the month it is written in.
th_local_prices <- function(env = parent.frame()) {
  local_registries(env)
  hr_options(price_max_age_days = NULL)
  csv <- withr::local_tempfile(fileext = ".csv", .local_envir = env)
  writeLines(c("id,input_usd,output_usd,context_window,max_output,as_of",
               "th-priced,2,8,8000,500,2026-11"), csv)
  hr_load_models(csv)
  invisible(csv)
}

# Where `marker` sits in `page`, for a failure message: up to 60 characters
# either side of each place it appears.
th_context <- function(page, marker) {
  at <- gregexpr(marker, page, fixed = TRUE)[[1]]
  if (at[[1]] < 0) return("")
  paste(vapply(at, function(i) substr(page, max(1L, i - 60L), i + nchar(marker) + 60L),
               character(1)), collapse = " | ")
}

th_bytes <- function(path) {
  txt <- rawToChar(readBin(path, "raw", file.size(path)))
  Encoding(txt) <- "UTF-8"
  txt
}

th_xml <- function(path) xml2::read_html(path, encoding = "UTF-8")

# The checks every report must pass: one language, one h1, a main region, a
# caption and column scopes on every table, no script, image, frame, event
# handler or remote resource, and text in every status cell.
th_expect_safe_page <- function(path) {
  doc <- th_xml(path)
  expect_identical(xml2::xml_attr(xml2::xml_find_first(doc, "/html"), "lang"), "en")
  expect_length(xml2::xml_find_all(doc, "//h1"), 1L)
  expect_length(xml2::xml_find_all(doc, "//main"), 1L)
  tables <- xml2::xml_find_all(doc, "//table")
  expect_gt(length(tables), 0L)
  for (t in tables) {
    cap <- xml2::xml_find_first(t, "./caption")
    expect_false(inherits(cap, "xml_missing"))
    expect_true(nzchar(trimws(xml2::xml_text(cap))))
    th <- xml2::xml_find_all(t, ".//th")
    expect_gt(length(th), 0L)
    expect_true(all(xml2::xml_attr(th, "scope") %in% "col"))
  }
  for (tag in c("script", "img", "iframe", "object", "embed", "link", "a", "svg", "form",
                "base", "meta[@http-equiv]")) {
    expect_length(xml2::xml_find_all(doc, sprintf("//%s", tag)), 0L)
  }
  attrs <- xml2::xml_find_all(doc, "//@*")
  expect_false(any(grepl("^on", xml2::xml_name(attrs), ignore.case = TRUE)))
  expect_false(any(grepl("(https?:|javascript:|//)", xml2::xml_text(attrs), ignore.case = TRUE)))
  css <- paste(xml2::xml_text(xml2::xml_find_all(doc, "//style")), collapse = "\n")
  expect_false(grepl("url\\(|@import|https?:", css, ignore.case = TRUE))
  # A status is a word, whatever its colour: the status spans of the
  # requests, and the cells under a status column.
  spans <- xml2::xml_find_all(doc, "//*[contains(concat(' ', @class, ' '), ' status ')]")
  expect_true(all(nzchar(trimws(xml2::xml_text(spans)))))
  for (t in tables) {
    heads <- trimws(xml2::xml_text(xml2::xml_find_all(t, ".//th")))
    rows <- xml2::xml_find_all(t, ".//tr[td]")
    for (col in which(heads %in% c("status", "kind", "priced", "ok"))) {
      cells <- xml2::xml_find_all(rows, sprintf("./td[%d]", col))
      expect_true(all(nzchar(trimws(xml2::xml_text(cells)))))
    }
    # Every cell shows text: a missing value as a dash.
    expect_true(all(nzchar(trimws(xml2::xml_text(xml2::xml_find_all(t, ".//td"))))))
  }
  invisible(doc)
}

test_that("a report of the fixed fixture matches its snapshot, in both text modes", {
  th_local_prices()
  tr <- hr_trace_read(th_fixture())
  none <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"))
  expect_snapshot_file(none, "trace-none.html", compare = compare_file_text)
  collapsed <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"),
                             text = "collapsed")
  expect_snapshot_file(collapsed, "trace-collapsed.html", compare = compare_file_text)
})

test_that("the fixture's report shows the run, its cost, problems, requests and events", {
  th_local_prices()
  f <- hr_trace_html(th_fixture(), path = withr::local_tempfile(fileext = ".html"))
  page <- th_bytes(f)
  expect_match(page, "<h1>harnessr trace trace-html-fixture</h1>", fixed = TRUE)
  expect_match(page, "<dd>2026-11-20 15:00:00 UTC</dd>", fixed = TRUE)
  expect_match(page, "<dd>th-priced, th-reason</dd>", fixed = TRUE)
  expect_match(page, "<dd>th-priced-2026-01</dd>", fixed = TRUE)
  expect_match(page, "<dd>run.json</dd>", fixed = TRUE)
  # th-reason has no price: its cost is unknown and says so.
  expect_match(page, "no price set: cost unknown", fixed = TRUE)
  expect_match(page, "prices as of 2026-11", fixed = TRUE)
  # The failed request, both refusals and the budget stop, with reasons.
  expect_match(page, "Refusals, budget stop and errors", fixed = TRUE)
  expect_match(page, "upstream returned 502", fixed = TRUE)
  expect_match(page, "refused, not sent", fixed = TRUE)
  expect_match(page, "stopped by a limit", fixed = TRUE)
  # The link's user name, password and query are not shown.
  expect_false(grepl("user:pw", page, fixed = TRUE))
  expect_false(grepl("sig=abc", page, fixed = TRUE))
  # One closed disclosure per request; the cached one says so.
  expect_identical(lengths(regmatches(page, gregexpr("<details>", page, fixed = TRUE))), 4L)
  expect_false(grepl("<details open", page, fixed = TRUE))
  expect_match(page, "Request 5: ask.profit, th-reason, <span class=\"status ok\">ok</span>, cached",
               fixed = TRUE)
  expect_match(page, "<span class=\"status failed\">failed</span>", fixed = TRUE)
  # The signal is an event with its advisory note, and nothing is accuracy.
  expect_match(page, "advisory, uncalibrated; agreement cannot detect shared errors",
               fixed = TRUE)
  expect_false(grepl("accuracy", page, ignore.case = TRUE))
  expect_false(grepl("judge", page, ignore.case = TRUE))
  expect_match(page, "A debugging view of one run. Not a benchmark result.", fixed = TRUE)
})

test_that("every report passes the page checks: language, captions, scopes, no active content", {
  skip_if_not_installed("xml2")
  th_local_prices()
  for (text in c("none", "collapsed")) {
    f <- hr_trace_html(th_fixture(), path = withr::local_tempfile(fileext = ".html"),
                       text = text)
    th_expect_safe_page(f)
  }
  legacy <- hr_trace_html(test_path("fixtures", "legacy-0.6.0", "recording.json"),
                          path = withr::local_tempfile(fileext = ".html"), text = "collapsed")
  th_expect_safe_page(legacy)
})

test_that("hostile replies are inert text with text = \"collapsed\"", {
  skip_if_not_installed("xml2")
  hostile <- c("<script>alert('x')</script>", "<img src=x onerror=alert(1)>",
               "<a href=\"javascript:alert(1)\">click</a>",
               "<iframe src=\"https://evil.example/\"></iframe>")
  i <- 0L
  cl <- hr_mock_client(function(m, p) { i <<- i + 1L; hostile[i] })
  tr <- hr_trace()
  for (k in seq_along(hostile)) hr_call(cl, hostile[k], trace = tr, label = "<b>label</b>")
  hr_signal("x<script>", "<img src=y onerror=z>", tr)
  f <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"), text = "collapsed",
                     title = "<script>t</script>")
  doc <- th_expect_safe_page(f)
  page <- th_bytes(f)
  # Each reply is in the page as text.
  pre <- xml2::xml_text(xml2::xml_find_all(doc, "//pre"))
  for (h in hostile) expect_true(h %in% pre)
  expect_false(grepl("<script", page, fixed = TRUE))
  expect_false(grepl("<img", page, fixed = TRUE))
  expect_false(grepl("<iframe", page, fixed = TRUE))
  expect_false(grepl("<a ", page, fixed = TRUE))
  expect_match(page, "&lt;img src=x onerror=alert(1)&gt;", fixed = TRUE)
  expect_identical(xml2::xml_text(xml2::xml_find_first(doc, "//h1")), "<script>t</script>")
})

test_that("keys are masked before escaping, whatever mask_secrets says", {
  local_registries()
  hr_options(mask_secrets = FALSE)
  key <- paste0("sk-", strrep("Ab1", 8))
  cl <- hr_mock_client(function(m, p) sprintf("<k>%s&amp=1 '%s'", key, key))
  tr <- hr_trace()
  hr_call(cl, sprintf("use \"%s\" & go", key), trace = tr)
  for (text in c("none", "collapsed")) {
    f <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"), text = text)
    page <- th_bytes(f)
    expect_false(grepl("Ab1Ab1Ab1", page, fixed = TRUE))
    # The marker went through esc() after masking: shown, not read as a tag.
    expect_false(grepl("<masked>", page, fixed = TRUE))
    expect_match(page, "masked in this report: 3", fixed = TRUE)
  }
  expect_match(page, "&lt;k&gt;&lt;masked&gt;&amp;amp=1 &#39;&lt;masked&gt;&#39;", fixed = TRUE)
  expect_match(page, "use &quot;&lt;masked&gt;&quot; &amp; go", fixed = TRUE)
  # The trace itself is left as it was.
  expect_identical(tr$steps[[1]]$response, sprintf("<k>%s&amp=1 '%s'", key, key))
})

test_that("both masking counts are shown", {
  local_registries()
  key <- paste0("sk-", strrep("Zq9", 8))
  cl <- hr_mock_client(function(m, p) "fine")
  tr <- hr_trace()
  hr_call(cl, paste("key", key), trace = tr)
  dir <- withr::local_tempdir()

  hr_options(mask_secrets = TRUE)
  masked_file <- file.path(dir, "masked.json")
  hr_trace_save(tr, masked_file)
  f <- hr_trace_html(masked_file, path = withr::local_tempfile(fileext = ".html"))
  expect_match(th_bytes(f), "masked when saved: 1; masked in this report: 0", fixed = TRUE)

  hr_options(mask_secrets = FALSE)
  plain_file <- file.path(dir, "plain.json")
  hr_trace_save(tr, plain_file)
  g <- hr_trace_html(plain_file, path = withr::local_tempfile(fileext = ".html"))
  expect_match(th_bytes(g), "masked when saved: not recorded; masked in this report: 1",
               fixed = TRUE)

  h <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"))
  expect_match(th_bytes(h), "masked when saved: not saved; masked in this report: 1",
               fixed = TRUE)
})

test_that("text = \"none\" holds no prompt, reply, detail, actor, cache_dir, api_base or folder", {
  local_registries()
  hr_options(cache_dir = file.path(tempdir(), "CACHEDIRMARK"),
             api_base = "https://APIBASEMARK.example/v1")
  cl <- hr_mock_client(function(m, p) "REPLYMARK says revenue was 4.")
  tr <- hr_trace(owner = "ACTORMARK Owner", run_by = "RUNBYMARK")
  hr_call(cl, "PROMPTMARK: what was revenue?", trace = tr, label = "ask")
  hr_signal("demo.sure", "DETAILMARK", tr, item_id = "q1")
  dir <- file.path(withr::local_tempdir(), "SRCDIRMARK")
  dir.create(dir)
  src <- file.path(dir, "run.json")
  hr_trace_save(tr, src)
  markers <- c("PROMPTMARK", "REPLYMARK", "DETAILMARK", "ACTORMARK", "RUNBYMARK",
               "CACHEDIRMARK", "APIBASEMARK", "SRCDIRMARK")
  for (x in list(src, tr)) {
    f <- hr_trace_html(x, path = withr::local_tempfile(fileext = ".html"))
    page <- th_bytes(f)
    for (m in markers) {
      expect_false(grepl(m, page, fixed = TRUE), label = m, info = th_context(page, m))
    }
  }
  # The same run with text = "collapsed" holds the text, so the markers are
  # where the test looks.
  f <- hr_trace_html(src, path = withr::local_tempfile(fileext = ".html"), text = "collapsed")
  page <- th_bytes(f)
  for (m in c("PROMPTMARK", "REPLYMARK", "DETAILMARK")) {
    expect_true(grepl(m, page, fixed = TRUE), label = m)
  }
  expect_match(page, "<dd>run.json</dd>", fixed = TRUE)
})

test_that("under text = \"none\" an error quoting a withheld value shows it withheld", {
  local_registries()
  hr_options(cache_dir = file.path(tempdir(), "CACHEDIRMARK"))
  cl <- hr_mock_client(function(m, p) stop("cannot write ", hr_options("cache_dir")))
  tr <- hr_trace()
  hr_call(cl, "hi", trace = tr)
  f <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"))
  page <- th_bytes(f)
  expect_false(grepl("CACHEDIRMARK", page, fixed = TRUE))
  expect_match(page, "cannot write [withheld]", fixed = TRUE)
})

test_that("under text = \"none\" each withheld value that reaches the page is withheld", {
  local_registries()
  hr_options(api_base = "https://APIBASEMARK.example:8443/v1")
  dir <- file.path(withr::local_tempdir(), "SRCDIRMARK")
  dir.create(dir)
  dir <- normalizePath(dir, winslash = "/")
  # Each marker is quoted in an error, where the page prints errors as
  # recorded, so the page would show it if the value were not withheld.
  cl <- hr_mock_client(function(m, p) {
    stop(sprintf(paste0("cannot read %s for ACTORMARK Owner, RUNBYMARK and APPROVEDMARK; ",
                        "Could not resolve host: APIBASEMARK.example or basehostmark.invalid"),
                 dir))
  })
  # A client sent to an address of its own, as a gateway client is.
  cl$base_url <- "http://basehostmark.invalid:9/BASEURLMARK"
  tr <- hr_trace(owner = "ACTORMARK Owner", run_by = "RUNBYMARK", approved_by = "APPROVEDMARK")
  hr_call(cl, "hi", trace = tr, label = "ask")
  src <- file.path(dir, "run.json")
  hr_trace_save(tr, src)
  markers <- c("ACTORMARK", "RUNBYMARK", "APPROVEDMARK", "APIBASEMARK", "basehostmark",
               "BASEURLMARK", "SRCDIRMARK")
  page <- th_bytes(hr_trace_html(src, path = withr::local_tempfile(fileext = ".html")))
  for (m in markers) {
    expect_false(grepl(m, page, fixed = TRUE), label = m, info = th_context(page, m))
  }
  expect_match(page, "cannot read [withheld] for [withheld], [withheld] and [withheld]",
               fixed = TRUE)
  expect_match(page, "Could not resolve host: [withheld] or [withheld]", fixed = TRUE)
  expect_false(grepl("<td>base_url</td>", page, fixed = TRUE))
  # With text = "collapsed" the same page shows them, so the markers are where
  # the test looks.
  page <- th_bytes(hr_trace_html(src, path = withr::local_tempfile(fileext = ".html"),
                                 text = "collapsed"))
  for (m in markers) expect_true(grepl(m, page, fixed = TRUE), label = m)
})

test_that("under text = \"none\" recorded values equal to system or purpose stay", {
  local_registries()
  # The actor's system and purpose name no one, and a name is withheld only
  # as a whole word.
  cl <- hr_mock_client(function(m, p) {
    if (!is.null(p$schema)) "{}" else stop("Market data for Mark is late")
  })
  tr <- hr_trace(system = "mock", purpose = "result", owner = "Mark")
  hr_call(cl, "hi", trace = tr, schema = list(type = "object"), schema_name = "result")
  hr_call(cl, "hi", trace = tr)
  page <- th_bytes(hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html")))
  expect_match(page, "<tr><td>model</td><td>mock-model</td>", fixed = TRUE)
  expect_match(page, "<tr><td>api</td><td>mock</td>", fixed = TRUE)
  expect_match(page, "<tr><td>schema_name</td><td>result</td>", fixed = TRUE)
  expect_match(page, "Market data for [withheld] is late", fixed = TRUE)
  expect_false(grepl("[withheld]-model", page, fixed = TRUE))
})

test_that("the legacy 0.6.0 fixture shows the version that recorded it", {
  f <- hr_trace_html(test_path("fixtures", "legacy-0.6.0", "recording.json"),
                     path = withr::local_tempfile(fileext = ".html"))
  page <- th_bytes(f)
  expect_match(page, "<dt>harnessr version</dt><dd>0.6.0.9000</dd>", fixed = TRUE)
  expect_match(page, "<dd>legacy-keys-fixture</dd>", fixed = TRUE)
})

test_that("an hr_bench is reported through its runs' traces and its own", {
  arm <- hr_arm("look", function(item, ctx) ctx$call(item, label = "answer")$text)
  ref <- hr_reference(list(q1 = "What is 2 + 2?"), "4", "4", split = "test")
  bench <- quiet(hr_benchmark(arm, ref, runs = 1, client = hr_mock_client(function(m, p) "4")))
  expect_s3_class(bench, "hr_bench")
  tr <- attr(bench, "trace")
  f <- hr_trace_html(bench, path = withr::local_tempfile(fileext = ".html"))
  page <- th_bytes(f)
  expect_match(page, sprintf("<h1>harnessr benchmark %s</h1>", tr$run_id), fixed = TRUE)
  expect_match(page, "<h2>Trace 1: the whole benchmark</h2>", fixed = TRUE)
  expect_match(page, "<h2>Trace 2: arm look, item q1, run 1</h2>", fixed = TRUE)
  expect_match(page, "Request 1: answer, ", fixed = TRUE)
  expect_false(grepl("bench.error", page, fixed = TRUE))
  # With no run traces the benchmark's own trace is reported as one trace.
  own <- bench
  attr(own, "traces") <- NULL
  page <- th_bytes(hr_trace_html(own, path = withr::local_tempfile(fileext = ".html")))
  expect_match(page, sprintf("<h1>harnessr trace %s</h1>", tr$run_id), fixed = TRUE)
  no_trace <- own
  attr(no_trace, "trace") <- NULL
  expect_error(hr_trace_html(no_trace, path = withr::local_tempfile(fileext = ".html")),
               class = "gr_bad_setting")
})

test_that("the file is UTF-8 when written under a C locale", {
  cl <- hr_mock_client(function(m, p) "café µg/L ≤ 5 中文")
  tr <- hr_trace()
  hr_call(cl, "naïve?", trace = tr, label = "café")
  cats <- c("LC_CTYPE", "LC_COLLATE", "LC_TIME", "LC_MONETARY")
  old <- vapply(cats, Sys.getlocale, character(1))
  skip_if(!all(nzchar(old)), "no locale to restore")
  withr::defer(for (k in cats) suppressWarnings(Sys.setlocale(k, old[[k]])))
  ok <- suppressWarnings(Sys.setlocale("LC_ALL", "C"))
  skip_if(!nzchar(ok), "cannot switch to the C locale here")
  expect_identical(Sys.getlocale("LC_CTYPE"), "C")
  f <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"), text = "collapsed")
  raw <- readBin(f, "raw", file.size(f))
  has <- function(s) {
    needle <- charToRaw(enc2utf8(s))
    grepl(paste(as.character(needle), collapse = ""), paste(as.character(raw), collapse = ""),
          fixed = TRUE)
  }
  expect_true(has("café µg/L ≤ 5 中文"))
  expect_true(has("naïve?"))
  expect_true(has("<meta charset=\"utf-8\">"))
  expect_true(validUTF8(rawToChar(raw)))
})

test_that("it returns the path invisibly, to a temporary file by default", {
  cl <- hr_mock_client(function(m, p) "x")
  tr <- hr_trace()
  hr_call(cl, "hi", trace = tr)
  out <- withVisible(hr_trace_html(tr))
  expect_false(out$visible)
  expect_true(file.exists(out$value))
  expect_match(out$value, "\\.html$")
  expect_identical(normalizePath(dirname(out$value)), normalizePath(tempdir()))
  unlink(out$value)
  nested <- file.path(withr::local_tempdir(), "a", "b", "report.html")
  expect_identical(hr_trace_html(tr, path = nested), nested)
  expect_true(file.exists(nested))
})

# ---- several traces ----------------------------------------------------------

# A benchmark of two arms with two draws each, on one item.
th_two_arm_bench <- function() {
  alpha <- hr_arm("alpha", function(item, ctx) ctx$call(item, label = "answer")$text)
  beta <- hr_arm("beta", function(item, ctx) {
    ctx$call(paste(item, "Check it twice."), label = "answer")$text
  })
  ref <- hr_reference(list(q1 = "What is 2 + 2?"), "4", "4", split = "test")
  quiet(hr_benchmark(list(alpha, beta), ref, runs = 2,
                     client = hr_mock_client(function(m, p) "4")))
}

# The run tables of a page: caption, then the rows as a data frame.
th_run_tables <- function(path) {
  doc <- th_xml(path)
  tables <- xml2::xml_find_all(doc, "//table[starts-with(caption, 'Runs ')]")
  out <- lapply(tables, function(t) {
    heads <- xml2::xml_text(xml2::xml_find_all(t, ".//th"))
    rows <- xml2::xml_find_all(t, ".//tr[td]")
    cells <- lapply(rows, function(r) xml2::xml_text(xml2::xml_find_all(r, "./td")))
    df <- as.data.frame(do.call(rbind, cells), stringsAsFactors = FALSE)
    names(df) <- heads
    df
  })
  names(out) <- xml2::xml_text(xml2::xml_find_all(tables, "./caption"))
  out
}

th_sections <- function(path) {
  xml2::xml_text(xml2::xml_find_all(th_xml(path), "//section/h2"))
}

test_that("a 2-arm, 2-draw benchmark gives four runs grouped by arm", {
  skip_if_not_installed("xml2")
  bench <- th_two_arm_bench()
  expect_identical(nrow(bench), 4L)
  f <- hr_trace_html(bench, path = withr::local_tempfile(fileext = ".html"))
  th_expect_safe_page(f)
  runs <- th_run_tables(f)
  expect_identical(names(runs), c("Runs of arm alpha", "Runs of arm beta"))
  expect_identical(vapply(runs, nrow, integer(1)), c(2L, 2L), ignore_attr = TRUE)
  expect_identical(runs[[1]]$run, c("1", "2"))
  expect_identical(runs[[2]]$run, c("1", "2"))
  expect_identical(unique(c(runs[[1]]$item, runs[[2]]$item)), "q1")
  expect_identical(unique(c(runs[[1]]$status, runs[[2]]$status)), "ok")
  expect_identical(c(runs[[1]]$run_id, runs[[2]]$run_id), bench$ledger_id)
  page <- th_bytes(f)
  expect_match(page, "<h3>Arm alpha</h3>", fixed = TRUE)
  expect_match(page, "<h3>Arm beta</h3>", fixed = TRUE)
  # The benchmark's own trace, then one section per run.
  expect_identical(th_sections(f), c("Trace 1: the whole benchmark",
                                     "Trace 2: arm alpha, item q1, run 1",
                                     "Trace 3: arm alpha, item q1, run 2",
                                     "Trace 4: arm beta, item q1, run 1",
                                     "Trace 5: arm beta, item q1, run 2"))
  expect_match(page, "A debugging view of 4 runs. Not a benchmark result.", fixed = TRUE)
  # Each run's captions name its trace, so no two tables share a caption.
  caps <- xml2::xml_text(xml2::xml_find_all(th_xml(f), "//caption"))
  expect_false(anyDuplicated(caps) > 0L)
})

test_that("an hr_bench_read() result is read through its runs' traces", {
  skip_if_not_installed("xml2")
  bench <- th_two_arm_bench()
  src <- withr::local_tempfile(fileext = ".json")
  hr_bench_save(bench, src)
  back <- hr_bench_read(src)
  f <- hr_trace_html(back, path = withr::local_tempfile(fileext = ".html"))
  th_expect_safe_page(f)
  runs <- th_run_tables(f)
  expect_identical(names(runs), c("Runs of arm alpha", "Runs of arm beta"))
  expect_identical(c(runs[[1]]$run_id, runs[[2]]$run_id), bench$ledger_id)
  expect_length(th_sections(f), 5L)
  expect_match(th_bytes(f), sprintf("<h1>harnessr benchmark %s</h1>", attr(bench, "trace")$run_id),
               fixed = TRUE)
})

test_that("a parsed trace is one trace; two traces, paths or a list of them are two", {
  skip_if_not_installed("xml2")
  cl <- hr_mock_client(function(m, p) "x")
  a <- hr_trace(meta = list(recipe = "arm a")); hr_call(cl, "a", trace = a)
  b <- hr_trace(); hr_call(cl, "b", trace = b)
  dir <- withr::local_tempdir()
  fa <- file.path(dir, "a.json"); hr_trace_save(a, fa)
  fb <- file.path(dir, "b.json"); hr_trace_save(b, fb)
  out <- withr::local_tempfile(fileext = ".html")
  one <- function(x) {
    page <- th_bytes(hr_trace_html(x, path = out))
    expect_match(page, "<h1>harnessr trace ", fixed = TRUE)
    expect_false(grepl("<h2>Runs</h2>", page, fixed = TRUE))
    expect_length(th_sections(out), 0L)
  }
  one(jsonlite::read_json(fa))
  one(fa)
  one(a)
  one(list(a))
  # Each returns the path it wrote.
  expect_identical(hr_trace_html(list(a), path = out), out)
  expect_identical(hr_trace_html(fa, path = out), out)
  expect_identical(hr_trace_html(jsonlite::read_json(fa), path = out), out)
  two <- function(x) {
    hr_trace_html(x, path = out)
    th_expect_safe_page(out)
    expect_match(th_bytes(out), "<h1>harnessr report of 2 traces</h1>", fixed = TRUE)
    expect_identical(th_sections(out), c("Trace 1: arm arm a", "Trace 2"))
    page <- th_bytes(out)
    for (id in c(a$run_id, b$run_id)) {
      expect_match(page, sprintf("<dt>Run</dt><dd>%s</dd>", id), fixed = TRUE)
    }
    runs <- th_run_tables(out)
    expect_identical(names(runs), c("Runs of arm arm a", "Runs with no arm recorded"))
    expect_identical(unname(vapply(runs, nrow, integer(1))), c(1L, 1L))
  }
  two(list(a, b))
  two(c(fa, fb))
  two(list(fa, b))
  two(list(jsonlite::read_json(fa), b))
  # A named list of traces, as attr(bench, "traces") is, is several too, and
  # so is a named list of paths.
  two(list(first = a, second = b))
  two(list(first = fa, second = fb))
  two(list(first = fa, second = b))
  # The folder of each path is left out under text = "none".
  hr_trace_html(c(fa, fb), path = out)
  expect_false(grepl(basename(dir), th_bytes(out), fixed = TRUE))
})

test_that("inputs that are still not traces are refused with a class", {
  cl <- hr_mock_client(function(m, p) "x")
  a <- hr_trace(); hr_call(cl, "a", trace = a)
  out <- withr::local_tempfile(fileext = ".html")
  expect_error(hr_trace_html(character(0), path = out), class = "hr_report_unsupported")
  expect_error(hr_trace_html(list(), path = out), class = "hr_report_unsupported")
  expect_error(hr_trace_html(NULL, path = out), class = "hr_report_unsupported")
  expect_error(hr_trace_html(list(list(a)), path = out), class = "hr_report_unsupported")
  expect_error(hr_trace_html(list(a, NULL), path = out), class = "hr_report_unsupported")
  expect_error(hr_trace_html(list(a, th_two_arm_bench()), path = out),
               class = "hr_report_unsupported")
  # Values hr_trace_read() cannot read are refused with the same class, and
  # keep the class hr_trace_read() gives them.
  fa <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(a, fa)
  for (x in list(42, NA_character_, list(NA), c(fa, NA), list(1, 2), list(a = fa, b = 1))) {
    expect_error(hr_trace_html(x, path = out), class = "hr_report_unsupported")
    expect_error(hr_trace_html(x, path = out), class = "gr_replay_unreadable")
  }
  expect_error(hr_trace_html(42, path = out), "cannot report `x`, as it is not a trace")
  expect_error(hr_trace_html(c(fa, NA), path = out),
               "cannot report entry 2 of `x`, as it is not a trace")
  expect_false(file.exists(out))
  expect_error(hr_trace_html(a, path = out, text = "full"))
  expect_error(hr_trace_html(a, path = out, title = c("a", "b")), class = "gr_bad_setting")
})

test_that("under text = \"none\" a withheld value cut by the 200-character event detail leaves no part", {
  local_registries()
  hr_options(api_base = "https://APIBASEMARK.example:8443/v1")
  # Pad the error so the host starts at each position around the cut, which a
  # long temp folder (as on macOS) moves in a real error.
  for (pad in seq(150L, 210L, by = 3L)) {
    msg <- paste0(strrep("x", pad), " Could not resolve host: APIBASEMARK.example")
    cl <- hr_mock_client(function(m, p) stop(msg))
    tr <- hr_trace()
    hr_call(cl, "hi", trace = tr)
    page <- th_bytes(hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html")))
    expect_false(grepl("APIBASEMARK", page, fixed = TRUE), label = paste("pad", pad),
                 info = th_context(page, "APIBASEMARK"))
    expect_false(grepl("APIBASEMA", page, fixed = TRUE), label = paste("part, pad", pad))
  }
})

test_that("text = \"none\" holds no prompt, reply or detail in a report of several traces", {
  skip_if_not_installed("xml2")
  local_registries()
  cl <- hr_mock_client(function(m, p) "REPLYMARK says 4.")
  a <- hr_trace(owner = "ACTORMARK Owner")
  hr_call(cl, "PROMPTMARK one", trace = a, label = "ask")
  hr_signal("demo.sure", "DETAILMARK", a, item_id = "q1")
  b <- hr_trace()
  hr_call(cl, "PROMPTMARK two", trace = b, label = "ask")
  f <- hr_trace_html(list(a, b), path = withr::local_tempfile(fileext = ".html"))
  th_expect_safe_page(f)
  page <- th_bytes(f)
  for (m in c("PROMPTMARK", "REPLYMARK", "DETAILMARK", "ACTORMARK")) {
    expect_false(grepl(m, page, fixed = TRUE), label = m)
  }
  g <- hr_trace_html(list(a, b), path = withr::local_tempfile(fileext = ".html"),
                     text = "collapsed")
  th_expect_safe_page(g)
  page <- th_bytes(g)
  for (m in c("PROMPTMARK one", "PROMPTMARK two", "REPLYMARK", "DETAILMARK")) {
    expect_true(grepl(m, page, fixed = TRUE), label = m)
  }
})

# The rules of a page's style sheet that hold `decl`, as their selectors.
th_selectors_with <- function(path, decl) {
  css <- paste(xml2::xml_text(xml2::xml_find_all(th_xml(path), "//style")), collapse = "\n")
  rules <- regmatches(css, gregexpr("[^{}]+\\{[^}]*\\}", css))[[1]]
  rules <- rules[grepl(decl, rules, fixed = TRUE)]
  trimws(unlist(strsplit(sub("\\{.*", "", rules), ","), use.names = FALSE))
}

test_that("a long arm name wraps in its headings, so the page still reflows", {
  skip_if_not_installed("xml2")
  long <- "retrieval_rerank_with_long_context_v2"
  arm <- hr_arm(long, function(item, ctx) ctx$call(item, label = "answer")$text)
  ref <- hr_reference(list(q1 = "What is 2 + 2?"), "4", "4", split = "test")
  bench <- quiet(hr_benchmark(arm, ref, runs = 1, client = hr_mock_client(function(m, p) "4")))
  f <- hr_trace_html(bench, path = withr::local_tempfile(fileext = ".html"))
  th_expect_safe_page(f)
  heads <- xml2::xml_find_all(th_xml(f), sprintf("//*[self::h2 or self::h3][contains(., '%s')]",
                                                 long))
  expect_setequal(xml2::xml_name(heads), c("h2", "h3"))
  # The name has no space to break at, so each of those headings must wrap
  # anywhere, as h1 does.
  wrap <- th_selectors_with(f, "overflow-wrap:anywhere")
  expect_true(all(c("h1", "h2", "h3", "h4") %in% wrap))
})

test_that("a caption is as wide as its text, so a narrow table does not wrap it", {
  skip_if_not_installed("xml2")
  bench <- th_two_arm_bench()
  f <- hr_trace_html(bench, path = withr::local_tempfile(fileext = ".html"))
  caps <- xml2::xml_text(xml2::xml_find_all(th_xml(f), "//caption"))
  expect_true("Trace 2: Summary of the run" %in% caps)
  expect_true("caption" %in% th_selectors_with(f, "min-width:max-content"))
})

test_that("each run's heading names its item, so runs on different items differ", {
  skip_if_not_installed("xml2")
  alpha <- hr_arm("alpha", function(item, ctx) ctx$call(item, label = "answer")$text)
  ref <- hr_reference(list(q1 = "What is 2 + 2?", q2 = "What is 3 + 3?"), c("4", "6"),
                      c("4", "6"), split = "test")
  bench <- quiet(hr_benchmark(alpha, ref, runs = 2, client = hr_mock_client(function(m, p) "4")))
  f <- hr_trace_html(bench, path = withr::local_tempfile(fileext = ".html"))
  heads <- th_sections(f)
  expect_identical(heads, c("Trace 1: the whole benchmark",
                            "Trace 2: arm alpha, item q1, run 1",
                            "Trace 3: arm alpha, item q1, run 2",
                            "Trace 4: arm alpha, item q2, run 1",
                            "Trace 5: arm alpha, item q2, run 2"))
  expect_false(anyDuplicated(sub("^Trace [0-9]+: ", "", heads)) > 0L)
})

test_that("the table of runs explains a dash for a cost that is unknown", {
  skip_if_not_installed("xml2")
  th_local_prices()
  note <- "A dash under usd means at least one model of that run has no price registered"
  # The fixture used th-reason, which has no price, so its cost is unknown.
  f <- hr_trace_html(c(th_fixture(), th_fixture()),
                     path = withr::local_tempfile(fileext = ".html"))
  th_expect_safe_page(f)
  runs <- th_run_tables(f)
  expect_identical(unique(unlist(lapply(runs, `[[`, "usd"))), "\u2014")
  expect_match(th_bytes(f), note, fixed = TRUE)
  # Runs on priced models have a cost, and no note.
  cl <- hr_mock_client(function(m, p) "x")
  a <- hr_trace(); hr_call(cl, "a", trace = a)
  b <- hr_trace(); hr_call(cl, "b", trace = b)
  g <- hr_trace_html(list(a, b), path = withr::local_tempfile(fileext = ".html"))
  expect_false(anyNA(suppressWarnings(as.numeric(th_run_tables(g)[[1]]$usd))))
  expect_false(grepl(note, th_bytes(g), fixed = TRUE))
})

# ---- the conversation section ------------------------------------------------

th_echo <- function() hr_mock_client(function(m, p) sprintf("ok %d", length(m)))

# A refetchable turn of about 100 tokens on the mock model.
th_big <- function(label = "Log") paste0(label, ": ", strrep("all rows passed; ", 24))

# A conversation that masks the first log at its second request, then
# restarts and sends again.
th_masked_conversation <- function(client = th_echo(), ...) {
  conv <- hr_conversation(client, system = "Rules.", condense = "mask", budget = 250,
                          mask_recent = 0, mask_keep = 0.7, ...)
  hr_add_turn(conv, th_big(), origin = "tool", title = "the build log")
  hr_say(conv, "Read the log.")
  hr_add_turn(conv, th_big("Second log"), origin = "tool")
  hr_say(conv, "And this one?")
  hr_restart(conv)
  hr_say(conv, "Go on.")
  conv
}

# A table of the page by its caption, as a data frame of its cells.
th_table <- function(path, caption) {
  t <- xml2::xml_find_first(th_xml(path), sprintf("//table[caption = \"%s\"]", caption))
  if (inherits(t, "xml_missing")) return(NULL)
  heads <- xml2::xml_text(xml2::xml_find_all(t, ".//th"))
  rows <- xml2::xml_find_all(t, ".//tr[td]")
  cells <- lapply(rows, function(r) xml2::xml_text(xml2::xml_find_all(r, "./td")))
  df <- as.data.frame(do.call(rbind, cells), stringsAsFactors = FALSE)
  names(df) <- heads
  df
}

test_that("an earlier request shows the turns it masked, after a restart cleared them", {
  skip_if_not_installed("xml2")
  conv <- th_masked_conversation()
  # The conversation now holds no mask: the restart cleared it.
  expect_false(any(as.data.frame(conv)$masked))
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  th_expect_safe_page(f)
  first <- th_table(f, "Turns carried by request 1")
  second <- th_table(f, "Turns carried by request 2")
  third <- th_table(f, "Turns carried by request 3")
  expect_identical(first$turn, c("0", "1", "2"))
  expect_true(all(first$`sent as` == "whole"))
  expect_identical(second$turn, c("0", "1", "2", "3", "4", "5"))
  expect_identical(second$`sent as`[second$turn == "1"], "masked: sent as a stub")
  expect_identical(sum(second$`sent as` == "whole"), 5L)
  expect_false("masked: sent as a stub" %in% third$`sent as`)
  expect_identical(third$turn, as.character(conv$last_sent))
  # The pinned turns the restart covers are quoted in its message.
  quoted <- conv$restart$carried
  expect_gt(length(quoted), 0L)
  expect_identical(third$`sent as`[third$turn %in% quoted],
                   rep("quoted in the restart message", length(quoted)))
  page <- th_bytes(f)
  expect_match(page, "6 turn(s): 5 whole, 1 masked, 0 in a summary, 0 quoted; no restart",
               fixed = TRUE)
  expect_match(page, "after restart 1, whose message stood for the turns before it", fixed = TRUE)
  # Now the restart's message stands for turn 1; no turn is masked.
  now <- th_table(f, "Turns of the conversation")
  expect_identical(now$now[now$id == "1"], "left out: restart 1 stands for it")
  expect_false("masked" %in% now$now)
  changes <- th_table(f, "Changes to the conversation's history")
  expect_true(all(c("conversation.mask", "conversation.restart") %in% changes$label))
  expect_identical(changes$turns[changes$label == "conversation.mask"], "1")
})

test_that("\"in the last request\" is the sent column of as.data.frame(conv)", {
  skip_if_not_installed("xml2")
  conv <- th_masked_conversation()
  hr_add_turn(conv, "A note not sent yet.")
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  now <- th_table(f, "Turns of the conversation")
  df <- as.data.frame(conv)
  expect_identical(now$id, as.character(df$id))
  expect_identical(now$`in the last request` == "yes", df$sent)
  expect_true(any(!df$sent))
  expect_identical(now$tokens, as.character(df$tokens))
  expect_identical(now$tag, df$tag)
  expect_identical(now$role, df$role)
  expect_false(any(grepl("^sent$", xml2::xml_text(xml2::xml_find_all(th_xml(f), "//th")))))
})

test_that("the ledger shows all four statuses in words", {
  skip_if_not_installed("xml2")
  conv <- hr_conversation(th_echo(), ledger = TRUE)
  hr_say(conv, "Report every figure in euros.")
  hr_say(conv, "Which baseline year?")
  hr_ledger_add(conv, "Report every figure in euros.", turns = 1)
  hr_ledger_add(conv, "Which baseline year?", turns = 3, status = "open_question")
  hr_ledger_add(conv, "Use 2022 as the baseline.", turns = 3)
  hr_ledger_supersede(conv, 3, "Use 2023 as the baseline.", turns = 3)
  hr_ledger_add(conv, "Round to one decimal.", turns = 1)
  hr_ledger_edit(conv, 5, status = "dropped")
  expect_setequal(hr_ledger(conv)$status, c("active", "open_question", "superseded", "dropped"))
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  th_expect_safe_page(f)
  items <- th_table(f, "Items of the decisions ledger")
  expect_setequal(items$status, c("active", "open question", "superseded", "dropped"))
  expect_identical(items$superseded_by[items$id == "3"], "4")
  expect_match(th_bytes(f),
               "Items by status: active 2; open question 1; superseded 1; dropped 1.",
               fixed = TRUE)
  deltas <- th_table(f, "Changes to the decisions ledger")
  expect_identical(nrow(deltas), nrow(hr_ledger(conv, "deltas")))
  # The text of the items is left out by default.
  expect_false(grepl("Round to one decimal", th_bytes(f), fixed = TRUE))
  g <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv, text = "collapsed")
  th_expect_safe_page(g)
  expect_true("Round to one decimal." %in% th_table(g, "Items of the decisions ledger")$text)
})

test_that("a conversation with no ledger gives no ledger table and no error", {
  skip_if_not_installed("xml2")
  conv <- th_masked_conversation()
  expect_null(conv$ledger)
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  page <- th_bytes(f)
  expect_false(grepl("Decisions ledger</h", page, fixed = TRUE))
  caps <- xml2::xml_text(xml2::xml_find_all(th_xml(f), "//caption"))
  expect_false(any(grepl("ledger", caps)))
  expect_match(page, "<dt>Decisions ledger</dt><dd>not kept</dd>", fixed = TRUE)
})

test_that("the report makes no model call", {
  calls <- 0L
  conv <- hr_conversation(th_echo(), system = "Rules.", condense = "mask", budget = 250,
                          mask_recent = 0, mask_keep = 0.7, ledger = TRUE)
  hr_add_turn(conv, th_big(), origin = "tool")
  hr_say(conv, "Read the log.")
  hr_ledger_add(conv, "Read every log.", turns = 2)
  hr_say(conv, "Next.")
  steps <- length(conv$trace$steps)
  # From here any request fails, and is counted.
  conv$client <- hr_mock_client(function(m, p) {
    calls <<- calls + 1L
    stop("the report made a model call")
  })
  for (text in c("none", "collapsed")) {
    f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                       conversation = conv, text = text)
    expect_true(file.exists(f))
  }
  expect_identical(calls, 0L)
  expect_identical(length(conv$trace$steps), steps)
})

test_that("text = \"none\" leaves out every turn's text; the page checks pass with a conversation", {
  skip_if_not_installed("xml2")
  local_registries()
  key <- paste0("sk-", strrep("Kq7", 8))
  cl <- hr_mock_client(function(m, p) "REPLYMARK noted.")
  conv <- hr_conversation(cl, system = "SYSTEMMARK rules.", ledger = TRUE)
  hr_add_turn(conv, sprintf("TOOLMARK output with %s & more", key), origin = "tool")
  hr_say(conv, "PROMPTMARK: <script>alert(1)</script>")
  hr_ledger_add(conv, "LEDGERMARK item", turns = 2, reason = "REASONMARK")
  markers <- c("SYSTEMMARK", "TOOLMARK", "PROMPTMARK", "REPLYMARK", "LEDGERMARK", "REASONMARK")
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  th_expect_safe_page(f)
  page <- th_bytes(f)
  for (m in markers) expect_false(grepl(m, page, fixed = TRUE), label = m)
  expect_false(grepl("Text of turn", page, fixed = TRUE))
  g <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv, text = "collapsed")
  th_expect_safe_page(g)
  page <- th_bytes(g)
  for (m in markers) expect_true(grepl(m, page, fixed = TRUE), label = m)
  expect_match(page, "<summary>Text of turn 1 (user)</summary>", fixed = TRUE)
  # Masked before it was escaped, in the turn as in the request.
  expect_false(grepl("Kq7Kq7", page, fixed = TRUE))
  expect_match(page, "TOOLMARK output with &lt;masked&gt; &amp; more", fixed = TRUE)
  expect_match(page, "masked in this section: 1", fixed = TRUE)
  expect_match(page, "PROMPTMARK: &lt;script&gt;alert(1)&lt;/script&gt;", fixed = TRUE)
})

test_that("the conversation's label and ledger are masked before they are escaped", {
  skip_if_not_installed("xml2")
  local_registries()
  key <- paste0("sk-", strrep("Kq7", 8))
  conv <- hr_conversation(hr_mock_client(function(m, p) "noted."), ledger = TRUE,
                          label = paste0("<script>c&", key))
  hr_say(conv, "Hello.")
  hr_ledger_add(conv, paste0("item <", key), turns = 1, reason = paste0("reason &", key),
                rejected = paste0("option <", key))
  # A change the ledger turned down, as one a model proposes can be, with
  # the key in its reason and its text.
  conv_ledger_record(conv, list(op = "add", text = paste0("delta &", key)), by = "model",
                     applied = FALSE, why = paste0("why <", key))
  pages <- list()
  for (text in c("none", "collapsed")) {
    f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                       conversation = conv, text = text)
    th_expect_safe_page(f)
    page <- th_bytes(f)
    expect_false(grepl("Kq7Kq7", page, fixed = TRUE), label = text)
    expect_match(page, "<dt>Label</dt><dd>&lt;script&gt;c&amp;&lt;masked&gt;</dd>",
                 fixed = TRUE)
    # The label, the item's text, reason and rejected option, and the two
    # changes' text and reason: masked whatever the page shows of them.
    expect_match(page, "masked in this section: 7", fixed = TRUE)
    pages[[text]] <- page
  }
  items <- th_table(f, "Items of the decisions ledger")
  expect_identical(items$text, "item <<masked>")
  expect_identical(items$reason, "reason &<masked>")
  expect_identical(items$rejected, "option <<masked>")
  deltas <- th_table(f, "Changes to the decisions ledger")
  expect_identical(deltas$text, c("item <<masked>", "delta &<masked>"))
  expect_identical(deltas$why[2], "why <<masked>")
  expect_match(pages$collapsed, "item &lt;&lt;masked&gt;", fixed = TRUE)
})

test_that("without conversation a trace's conversation steps are listed alone", {
  skip_if_not_installed("xml2")
  conv <- th_masked_conversation()
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"))
  th_expect_safe_page(f)
  page <- th_bytes(f)
  expect_match(page, "<h2>Conversation</h2>", fixed = TRUE)
  expect_false(is.null(th_table(f, "Changes to the conversation's history")))
  expect_null(th_table(f, "Turns of the conversation"))
  expect_null(th_table(f, "Turns carried by request 1"))
  # A trace without them has no conversation section.
  cl <- hr_mock_client(function(m, p) "x")
  tr <- hr_trace()
  hr_call(cl, "hi", trace = tr)
  page <- th_bytes(hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html")))
  expect_false(grepl("Conversation</h", page, fixed = TRUE))
})

test_that("in a report of several traces the conversation sits with its own trace", {
  skip_if_not_installed("xml2")
  conv <- th_masked_conversation()
  cl <- hr_mock_client(function(m, p) "x")
  other <- hr_trace()
  hr_call(cl, "hi", trace = other)
  f <- hr_trace_html(list(other, conv$trace), path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  th_expect_safe_page(f)
  doc <- th_xml(f)
  second <- xml2::xml_find_all(doc, "//section")[[2]]
  expect_identical(xml2::xml_text(xml2::xml_find_first(second, "./h3[. = 'Conversation']")),
                   "Conversation")
  expect_false(is.null(th_table(f, "Trace 2: Turns carried by request 2")))
  expect_false(grepl("not among the traces above", th_bytes(f), fixed = TRUE))
  # When its trace is not among them, the section comes last and says so.
  g <- hr_trace_html(list(other, other), path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  th_expect_safe_page(g)
  expect_match(th_bytes(g), "which is not among the traces above", fixed = TRUE)
  expect_false(is.null(th_table(g, "Turns carried by request 2")))
  # The same for a report of one trace.
  h <- hr_trace_html(other, path = withr::local_tempfile(fileext = ".html"), conversation = conv)
  th_expect_safe_page(h)
  expect_match(th_bytes(h), "which is not among the traces above", fixed = TRUE)
})

test_that("a conversation that is not an hr_conversation is refused", {
  cl <- hr_mock_client(function(m, p) "x")
  tr <- hr_trace()
  hr_call(cl, "hi", trace = tr)
  out <- withr::local_tempfile(fileext = ".html")
  expect_error(hr_trace_html(tr, path = out, conversation = list()), class = "gr_bad_setting")
  expect_error(hr_trace_html(tr, path = out, conversation = tr), class = "gr_bad_setting")
  expect_false(file.exists(out))
})

# ---- a chat saved as a report ------------------------------------------------

test_that("a chat of hr_chat_turn() turns saves as a report with the defaults", {
  skip_if_not_installed("xml2")
  local_registries()
  cl <- hr_script_client(list("REPLYMARK one: <b>bold</b> & 'quoted'",
                              "REPLYMARK two: <script>alert(1)</script>"))
  conv <- hr_conversation(cl, system = "SYSTEMMARK rules.")
  hr_chat_turn(conv, "PROMPTMARK first?")
  hr_chat_turn(conv, "PROMPTMARK second <i>?</i>")
  f <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv)
  th_expect_safe_page(f)
  page <- th_bytes(f)
  # text = "none" by default: no prompt, reply or system prompt reaches the page.
  for (m in c("SYSTEMMARK", "PROMPTMARK", "REPLYMARK")) {
    expect_false(grepl(m, page, fixed = TRUE), label = m)
  }
  expect_false(grepl("Text of turn", page, fixed = TRUE))
  # No ledger: no ledger table.
  caps <- xml2::xml_text(xml2::xml_find_all(th_xml(f), "//caption"))
  expect_false(any(grepl("ledger", caps)))
  expect_match(page, "<dt>Decisions ledger</dt><dd>not kept</dd>", fixed = TRUE)
  expect_match(page, "<dt>Condensing</dt><dd>none</dd>", fixed = TRUE)
  turns <- th_table(f, "Turns of the conversation")
  expect_identical(turns$id, c("0", "1", "2", "3", "4"))
  expect_identical(turns[["in the last request"]], c("yes", "yes", "yes", "yes", "no"))
})

test_that("model text with HTML special characters is escaped in a chat's report", {
  skip_if_not_installed("xml2")
  local_registries()
  cl <- hr_script_client(list("Use <b>bold</b> & 'quotes' \"here\" <script>alert(1)</script>"))
  conv <- hr_conversation(cl)
  hr_chat_turn(conv, "Format <i>this</i> & that?")
  g <- hr_trace_html(conv$trace, path = withr::local_tempfile(fileext = ".html"),
                     conversation = conv, text = "collapsed")
  th_expect_safe_page(g)
  page <- th_bytes(g)
  expect_match(page, paste0("Use &lt;b&gt;bold&lt;/b&gt; &amp; &#39;quotes&#39; &quot;here&quot; ",
                            "&lt;script&gt;alert(1)&lt;/script&gt;"), fixed = TRUE)
  expect_match(page, "Format &lt;i&gt;this&lt;/i&gt; &amp; that?", fixed = TRUE)
  expect_false(grepl("<b>bold</b>", page, fixed = TRUE))
  expect_false(grepl("<i>this</i>", page, fixed = TRUE))
  doc <- th_xml(g)
  expect_length(xml2::xml_find_all(doc, "//b"), 0L)
  expect_length(xml2::xml_find_all(doc, "//i"), 0L)
})

# --- the timeline ----------------------------------------------------------

th_timeline_trace <- function() {
  tr <- hr_trace()
  cl <- hr_mock_client(function(m, p) "ok")
  hr_trace_event(tr, "setup", key = "loop.kind", value = "react_min", source = "default")
  for (i in 1:3) {
    invisible(hr_call(cl, paste("question", i), trace = tr))
    hr_trace_event(tr, "tool", name = "bash", call_id = paste0("c", i),
                   status = if (i == 2) "error" else "ok")
  }
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "nudged")
  hr_trace_event(tr, "repair", round = 1L, outcome = "failed")
  tr
}

test_that("a report has no timeline unless asked, and exactly one per trace when asked", {
  skip_if_not_installed("xml2")
  tr <- th_timeline_trace()
  svgs <- function(f) length(xml2::xml_find_all(th_xml(f), "//svg"))
  f0 <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"))
  expect_identical(svgs(f0), 0L)
  expect_false(grepl("Timeline", th_bytes(f0), fixed = TRUE))
  f1 <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  expect_identical(svgs(f1), 1L)
  f2 <- hr_trace_html(list(tr, th_timeline_trace()),
                      path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  expect_identical(svgs(f2), 2L)
  ids <- xml2::xml_attr(xml2::xml_find_all(th_xml(f2), "//svg/title"), "id")
  expect_identical(anyDuplicated(ids), 0L)
  # A trace with nothing to draw gets none.
  f3 <- hr_trace_html(hr_trace(), path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  expect_identical(svgs(f3), 0L)
  # Steps, but no request and no event the timeline draws: none either.
  only <- hr_trace()
  hr_trace_event(only, "policy", action = "bash", decision = "allow", rule = "r", call_id = "c")
  f4 <- hr_trace_html(only, path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  expect_identical(svgs(f4), 0L)
  expect_error(hr_trace_html(tr, timeline = NA), class = "gr_bad_setting")
  expect_error(hr_trace_html(tr, timeline = "yes"), class = "gr_bad_setting")
})

test_that("the timeline draws each request and event once, labelled, with no active content", {
  skip_if_not_installed("xml2")
  tr <- th_timeline_trace()
  doc <- th_xml(hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"),
                              timeline = TRUE))
  svg <- xml2::xml_find_first(doc, "//svg")
  expect_identical(xml2::xml_attr(svg, "role"), "img")
  expect_identical(xml2::xml_attr(svg, "aria-labelledby"),
                   paste(xml2::xml_attr(xml2::xml_find_all(svg, "./title|./desc"), "id"),
                         collapse = " "))
  expect_match(xml2::xml_text(xml2::xml_find_first(svg, "./desc")),
               "3 request(s), 3 tool event(s), 1 guard event(s), 1 setup event(s), 1 repair event(s) over 9 steps",
               fixed = TRUE)
  marks <- xml2::xml_text(xml2::xml_find_all(svg, ".//rect/title"))
  expect_length(marks, 9L)
  expect_identical(sum(grepl("request", marks)), 3L)
  expect_true("step 5: tool bash, error" %in% marks)
  expect_true("step 8: guard repeat" %in% marks)
  expect_true("step 1: setup loop.kind" %in% marks)
  df <- as.data.frame(tr)
  expect_identical(grep("request", marks, value = TRUE),
                   sprintf("step %d: request, %d tokens in, %d out", c(2L, 4L, 6L), df$tokens_in,
                           df$tokens_out))
  # The failed tool call is drawn in the failure colour, the others are not.
  fill <- xml2::xml_attr(xml2::xml_find_all(svg, ".//rect[title]"), "fill")
  expect_identical(sum(fill == "#9b1c1c"), 1L)
  labels <- xml2::xml_text(xml2::xml_find_all(svg, ".//text"))
  expect_true(all(c("Requests (tokens)", "Tool calls", "Guards", "Run setup", "Repair rounds",
                    "Step") %in% labels))
  expect_false("Compaction" %in% labels)
  # Nothing active, and nothing remote, anywhere on the page.
  for (tag in c("script", "img", "iframe", "object", "embed", "link", "a", "form", "image",
                "foreignObject", "use")) {
    expect_length(xml2::xml_find_all(doc, sprintf("//%s", tag)), 0L)
  }
  attrs <- xml2::xml_find_all(doc, "//@*")
  expect_false(any(grepl("^on", xml2::xml_name(attrs), ignore.case = TRUE)))
  expect_false(any(grepl("(https?:|javascript:|//)", xml2::xml_text(attrs), ignore.case = TRUE)))
})

test_that("the timeline draws the cost so far when requests are priced, and masks what a mark names", {
  skip_if_not_installed("xml2")
  th_local_prices()
  f <- hr_trace_html(th_fixture(), path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  doc <- th_xml(f)
  expect_length(xml2::xml_find_all(doc, "//svg//polyline"), 1L)
  expect_true("Cost so far" %in% xml2::xml_text(xml2::xml_find_all(doc, "//svg//text")))
  # Unpriced requests alone: no cost line.
  tr <- th_timeline_trace()
  g <- hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  expect_length(xml2::xml_find_all(th_xml(g), "//svg//polyline"), 0L)
  # A key in an event's field is masked in its mark, and markup is escaped.
  key <- paste0("sk-", strrep("a", 40))
  hr_trace_event(tr, "tool", name = paste("bash", key, "<b>"), call_id = "z", status = "ok")
  page <- th_bytes(hr_trace_html(tr, path = withr::local_tempfile(fileext = ".html"),
                                 timeline = TRUE))
  expect_false(grepl(key, page, fixed = TRUE))
  expect_false(grepl("<b>", page, fixed = TRUE))
})

test_that("the timeline marks a failed request, keeps its numbers under any OutDec, and reads fields exactly", {
  skip_if_not_installed("xml2")
  tr <- hr_trace()
  bad <- hr_mock_client(function(m, p) stop("no"))
  invisible(suppressWarnings(try(hr_call(bad, "q", trace = tr), silent = TRUE)))
  hr_trace_event(tr, "tool", name = "search", call_id = "c1", status = "ok")
  # A saved trace whose tool event has no status, only a field named like it.
  file <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, file)
  lines <- readLines(file, warn = FALSE)
  at <- grep("\"status\": \"ok\"", lines)
  expect_length(at, 1L)
  lines[at] <- sub("\"status\": \"ok\"", "\"status_note\": \"WITHHELD\"", lines[at])
  writeLines(lines, file)
  withr::local_options(OutDec = ",")
  f <- hr_trace_html(file, path = withr::local_tempfile(fileext = ".html"), timeline = TRUE)
  svg <- xml2::xml_find_first(th_xml(f), "//svg")
  marks <- xml2::xml_find_all(svg, ".//rect[title]")
  titles <- xml2::xml_text(xml2::xml_find_all(marks, "./title"))
  expect_match(titles[1], "^step 1: request \\(failed\\)")
  expect_identical(xml2::xml_attr(marks[[1]], "fill"), "#9b1c1c")
  # A field whose name only starts like "status" is not the status.
  expect_identical(titles[2], "step 2: tool search")
  expect_false(grepl("WITHHELD", th_bytes(f), fixed = TRUE))
  # Every coordinate is a plain number.
  for (a in c("x", "y", "width", "height")) {
    expect_true(all(grepl("^[0-9]+([.][0-9]+)?$", xml2::xml_attr(marks, a))), info = a)
  }
  expect_match(th_bytes(f), "viewBox=\"0 0 1000 [0-9]+[.][0-9]\"")
})

test_that("the timeline's cost says what it leaves out, and places requests by position", {
  skip_if_not_installed("xml2")
  th_local_prices()
  tr <- hr_trace()
  cl <- hr_mock_client(function(m, p) "ok")
  invisible(hr_call(cl, "q", model = "th-priced", trace = tr))
  expect_warning(hr_call(cl, "q", model = "th-unknown", trace = tr), class = "gr_unknown_model")
  expect_identical(is.na(as.data.frame(tr)$usd), c(FALSE, TRUE))
  file <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, file)
  # A file whose first step lost its number still draws both requests in place.
  raw <- jsonlite::fromJSON(file, simplifyVector = FALSE)
  raw$steps[[1]]$step <- NULL
  writeLines(jsonlite::toJSON(raw, auto_unbox = TRUE, null = "null", digits = NA), file)
  doc <- th_xml(hr_trace_html(file, path = withr::local_tempfile(fileext = ".html"),
                              timeline = TRUE))
  x <- xml2::xml_attr(xml2::xml_find_all(doc, "//svg//rect[title]"), "x")
  expect_length(x, 2L)
  expect_true(all(grepl("^[0-9.]+$", x)) && as.numeric(x[1]) < as.numeric(x[2]))
  labels <- xml2::xml_text(xml2::xml_find_all(doc, "//svg//text"))
  cost <- grep("US dollars", labels, value = TRUE)
  expect_length(cost, 1L)
  expect_match(cost, "1 request(s) with no price, not counted", fixed = TRUE)
  expect_false(grepl("^0[.]0000 ", cost))
  # The line starts from nothing, so it has a point more than the requests.
  pts <- strsplit(xml2::xml_attr(xml2::xml_find_first(doc, "//svg//polyline"), "points"), " ")[[1]]
  expect_length(pts, 3L)
})

test_that("automatic reading choices show only recorded measurements or replay", {
  tr <- hr_trace()
  harnessr:::trace_note(tr, "auto_recipe", list(
    chose = "fast", tokens = 123, limit = 50000, reason = "private-note-742",
    models = "private-model-742", key = "private-key-742"))
  harnessr:::trace_note(tr, "auto_recipe", list(chose = "thorough", replayed = TRUE))
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(tr, path)
  for (mode in c("none", "collapsed")) {
    out <- hr_trace_html(path, text = mode)
    page <- th_bytes(out)
    expect_match(page, "Automatic reading choices", fixed = TRUE)
    expect_match(page, "<td>fast</td>", fixed = TRUE)
    expect_match(page, "123 tokens, limit 50000", fixed = TRUE)
    expect_match(page, "<td>thorough</td>", fixed = TRUE)
    expect_match(page, "Replay used the saved choice.", fixed = TRUE)
    if (mode == "none") expect_false(grepl("private-", page, fixed = TRUE))
    if (requireNamespace("xml2", quietly = TRUE)) th_expect_safe_page(out)
  }
  page <- th_bytes(hr_trace_html(list(hr_trace(), tr)))
  expect_match(page, "Trace 2: Automatic reading choices", fixed = TRUE)
  expect_false(grepl("Trace 1: Automatic reading choices", page, fixed = TRUE))
})

test_that("a saved answer keeps the original choice step on a shared trace", {
  local_clean_cache()
  tr <- hr_trace()
  cl <- hr_mock_client("12")
  quiet(answer_document(gr_example(), "First?", client = cl, trace = tr))
  json <- quiet(answer_document(gr_example(), "Second?", client = cl, trace = tr,
                                return = "json"))
  part <- hr_trace_read(json)
  step <- hr_decisions(tr)$step[2]
  expect_identical(hr_decisions(part)$step, step)
  expect_gt(step, length(part$steps))
  row <- sprintf('<td class="num">%d</td><td>fast</td>', step)
  expect_match(th_bytes(hr_trace_html(part)), row, fixed = TRUE)
})

# The conversation section of a report, as one text.
th_conversation_part <- function(...) {
  page <- th_bytes(hr_trace_html(...))
  sub("<h2>(Requests|Events).*$", "", sub("^.*<h[23]>Conversation</h[23]>", "", page))
}

test_that("a conversation's section holds only its own requests and changes", {
  # Both have the default label, in one trace.
  tr <- hr_trace()
  a <- hr_conversation(th_echo(), trace = tr, ledger = TRUE)
  b <- hr_conversation(th_echo(), trace = tr, system = "b", ledger = TRUE)
  hr_say(b, "One.")
  hr_say(a, "Only.")
  hr_say(b, "Two.")
  hr_say(b, "Three.")
  hr_ledger_add(b, "Use the metric system.", turns = 1L)
  part <- th_conversation_part(tr, conversation = a)
  expect_match(part, "1 request(s), in the order they were sent", fixed = TRUE)
  expect_no_match(part, "conversation.ledger", fixed = TRUE)
  part <- th_conversation_part(tr, conversation = b)
  expect_match(part, "3 request(s), in the order they were sent", fixed = TRUE)
  expect_match(part, "conversation.ledger", fixed = TRUE)
  # A conversation that has sent nothing has none, whatever the trace holds.
  idle <- hr_conversation(th_echo(), trace = tr)
  expect_match(th_conversation_part(tr, conversation = idle), "the conversation has sent none", fixed = TRUE)
  # The steps of an older trace hold no number, and are matched by label.
  for (i in seq_along(tr$steps)) tr$steps[[i]]$detail$conversation <- NULL
  expect_match(th_conversation_part(tr, conversation = a), "4 request(s), in the order", fixed = TRUE)
})

test_that("a conversation's label is withheld in its section, and its requests are still found", {
  seen <- function(label, text = "none") {
    tr <- hr_trace(owner = "Annabel")
    conv <- hr_conversation(th_echo(), trace = tr, label = label)
    hr_say(conv, "One.")
    hr_say(conv, "Two.")
    th_conversation_part(tr, conversation = conv, text = text)
  }
  part <- seen("draft for Annabel")
  expect_match(part, "<dt>Label</dt><dd>draft for [withheld]</dd>", fixed = TRUE)
  expect_no_match(part, "Annabel", fixed = TRUE)
  expect_match(part, "2 request(s), in the order they were sent", fixed = TRUE)
  # A label that is the name itself.
  part <- seen("Annabel")
  expect_no_match(part, "Annabel", fixed = TRUE)
  expect_match(part, "2 request(s), in the order they were sent", fixed = TRUE)
  # With the text shown, so is the name.
  expect_match(seen("draft for Annabel", "collapsed"), "<dd>draft for Annabel</dd>", fixed = TRUE)
  # A label that holds a key.
  key <- paste0("sk-", strrep("Kq7", 8))
  part <- seen(paste("for", key))
  expect_no_match(part, key, fixed = TRUE)
  expect_match(part, "2 request(s), in the order they were sent", fixed = TRUE)
})

test_that("a run whose only error a fallback recovered from is not a failed run", {
  one <- function(recover) {
    tr <- hr_trace()
    n <- 0L
    cl <- hr_mock_client(function(messages, params) {
      n <<- n + 1L
      if (n == 1L) gr_result(FALSE, error = "no such endpoint") else "Here."
    })
    hr_call(cl, "One?", trace = tr)
    if (recover) harnessr:::trace_mark_recovered(tr, 1L)
    hr_call(cl, "Two?", trace = tr)
    tr
  }
  status <- function(tr) {
    page <- th_bytes(hr_trace_html(list(tr, tr)))
    runs <- sub("<h2>Trace 1.*$", "", sub("^.*<h2>Runs</h2>", "", page))
    c(ok = lengths(regmatches(runs, gregexpr(">ok<", runs, fixed = TRUE))),
      failed = lengths(regmatches(runs, gregexpr(">failed<", runs, fixed = TRUE))))
  }
  expect_identical(status(one(TRUE)), c(ok = 2L, failed = 0L))
  expect_identical(status(one(FALSE)), c(ok = 0L, failed = 2L))
  # One recovered from and one not.
  both <- one(TRUE)
  hr_call(hr_mock_client(function(m, p) gr_result(FALSE, error = "down")), "Three?", trace = both)
  expect_identical(status(both), c(ok = 0L, failed = 2L))
})

test_that("conversations of another trace stay apart from a trace's own when it is added", {
  tr <- hr_trace()
  a <- hr_conversation(th_echo(), trace = tr, ledger = TRUE)
  hr_say(a, "One.")
  talk <- function(name) hr_step(name, function(input, ctx) {
    own <- hr_trace()
    talked <- hr_conversation(th_echo(), trace = own, ledger = TRUE)
    hr_say(talked, "Hello.")
    hr_ledger_add(talked, "Use the metric system.", turns = 1L)
    hr_say(talked, "Again.")
    own_note(own)
    ctx$add_trace(own)
    input
  })
  # A step of the caller's own, whose detail is not harnessr's to change.
  own_note <- function(own) harnessr:::trace_note(own, "mine", list(conversation = 1L))
  hr_flow(p = talk("p"), q = talk("q"), name = "f")$run("x", list(trace = tr))
  hr_say(a, "Two.")
  part <- th_conversation_part(tr, conversation = a)
  expect_match(part, "2 request(s), in the order they were sent", fixed = TRUE)
  expect_no_match(part, "conversation.ledger", fixed = TRUE)
  # Each keeps one number for all its steps, and the next takes a new one.
  of <- function(label) {
    unlist(lapply(Filter(function(s) identical(s$label, label), tr$steps), function(s) s$detail$conversation))
  }
  expect_identical(of("conversation"), c(1L, 2L, 2L, 3L, 3L, 1L))
  expect_identical(of("conversation.ledger"), c(2L, 3L))
  expect_identical(of("mine"), c(1L, 1L))
  b <- hr_conversation(th_echo(), trace = tr)
  hr_say(b, "Last.")
  expect_match(th_conversation_part(tr, conversation = b), "1 request(s), in the order", fixed = TRUE)
})
