# test-core-util-html.R: the HTML and file helpers in R/core-util-html.R.
#
# They moved from the audit report to the core so any report can use them.
# html_table() gained an optional caption and column scope; with both left at
# their defaults it writes what it wrote before.

test_that("the HTML helpers sit in the core layer", {
  layers <- boundary_layers()
  moved <- c("esc", "html_table", "report_url", "report_url_text", "write_utf8_lines")
  expect_identical(layers$layer[match(moved, layers$name)], rep("core", length(moved)))
})

test_that("html_table() writes a caption and column scopes only when asked", {
  df <- data.frame(document = c("a.txt", NA), n = c(1L, 2L), stringsAsFactors = FALSE)
  plain <- c("<table>", "<tr><th>document</th><th>n</th></tr>",
             "<tr><td>a.txt</td><td class=\"num\">1</td></tr>",
             "<tr><td><span class='sub'>&mdash;</span></td><td class=\"num\">2</td></tr>",
             "</table>")
  expect_identical(harnessr:::html_table(df, numeric_cols = "n"), plain)
  expect_identical(harnessr:::html_table(df, numeric_cols = "n", caption = NULL, scope = FALSE),
                   plain)

  both <- harnessr:::html_table(df, numeric_cols = "n", caption = "Rows & <counts>",
                                scope = TRUE)
  expect_identical(both, c("<table>", "<caption>Rows &amp; &lt;counts&gt;</caption>",
                           "<tr><th scope=\"col\">document</th><th scope=\"col\">n</th></tr>",
                           plain[3:5]))

  cap <- harnessr:::html_table(df, caption = "Only a caption")
  expect_identical(cap[2], "<caption>Only a caption</caption>")
  expect_false(any(grepl("scope=", cap, fixed = TRUE)))
  sc <- harnessr:::html_table(df, scope = TRUE)
  expect_false(any(grepl("<caption>", sc, fixed = TRUE)))
  expect_identical(sc[2], "<tr><th scope=\"col\">document</th><th scope=\"col\">n</th></tr>")

  # An empty table is still the "(nothing)" line, caption or not.
  expect_identical(harnessr:::html_table(df[0, ], caption = "Empty", scope = TRUE),
                   "<p class='sub'>(nothing)</p>")
})

test_that("html_table() still hides URL credentials, with a caption and scopes", {
  df <- data.frame(
    document = c("https://alice:s3cret@files.example.org/p.pdf?X-Amz-Signature=TOKEN1",
                 "local.txt"),
    error = c("Fetching 'https://bob:pw2@h.example.org/x?t=TOKEN2' returned HTTP 403.", NA),
    stringsAsFactors = FALSE)
  for (args in list(list(), list(caption = "Every document", scope = TRUE))) {
    h <- paste(do.call(harnessr:::html_table, c(list(df), args)), collapse = "\n")
    for (secret in c("alice", "s3cret", "TOKEN1", "bob", "pw2", "TOKEN2")) {
      expect_false(grepl(secret, h, fixed = TRUE), info = secret)
    }
    expect_match(h, "https://files.example.org/p.pdf?[query hidden ", fixed = TRUE)
    expect_match(h, "https://h.example.org/x?[query hidden ", fixed = TRUE)
    expect_match(h, "<td>local.txt</td>", fixed = TRUE)
  }
})

test_that("write_utf8_lines() writes UTF-8 bytes as they are under a C locale", {
  text <- c("caf\u00e9 \u00b5g/L \u2264 5", "\u4e2d\u6587 and \u2014 dashes", "plain")
  want <- charToRaw(enc2utf8(paste0(paste(text, collapse = "\n"), "\n")))

  # LC_ALL as Sys.setlocale() sets it: these four categories, each restored on
  # its own so the rest of the suite runs in the locale it started in.
  cats <- c("LC_CTYPE", "LC_COLLATE", "LC_TIME", "LC_MONETARY")
  old <- vapply(cats, Sys.getlocale, character(1))
  skip_if(!all(nzchar(old)), "no locale to restore")
  withr::defer(for (k in cats) suppressWarnings(Sys.setlocale(k, old[[k]])))
  ok <- suppressWarnings(Sys.setlocale("LC_ALL", "C"))
  skip_if(!nzchar(ok), "cannot switch to the C locale here")
  expect_identical(Sys.getlocale("LC_CTYPE"), "C")

  path <- withr::local_tempfile(fileext = ".txt")
  expect_identical(harnessr:::write_utf8_lines(text, path), path)
  got <- readBin(path, "raw", file.size(path))
  expect_identical(got, want)
})

test_that("a password that holds an \"@\" is hidden whole", {
  url <- harnessr:::report_url
  expect_identical(url("https://ann:Tr0u@b4dor@proxy.example:8443/v1/chat"),
                   "https://proxy.example:8443/v1/chat")
  expect_match(url("ann:Tr0u@b4dor@files.example.org/p?t=1"), "^files[.]example[.]org/p[?]\\[query")
  text <- harnessr:::report_url_text("Could not reach 'https://ann:a@b@c@h.example/v1'.")
  expect_identical(text, "Could not reach 'https://h.example/v1'.")
  expect_identical(harnessr:::report_url_hosts("https://ann:Tr0u@b4dor@proxy.example:8443/v1"),
                   c("proxy.example:8443", "proxy.example"))
  # An "@" in the path is not a user name.
  same <- c("https://h.example/@ann/post", "https://h.example/a@b", "notes@home.txt")
  expect_identical(url(same), same)
})
