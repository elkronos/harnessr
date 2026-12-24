# Line endings, which differ between systems.

test_that("code in a page saved with Windows line endings has plain line breaks", {
  skip_if_not_installed("xml2")
  p <- withr::local_tempfile(fileext = ".html")
  writeBin(charToRaw(paste0("<html><body><pre>def f():\r\n    return 1</pre><table><tr><td>Ex</td>",
                            "<td><pre>a\r\n  b</pre></td></tr><tr><td>c</td><td>d</td></tr></table>",
                            "</body></html>")), p)
  expect_identical(harnessr:::extract_html(p, list())$text,
                   c("def f():\n    return 1", "Ex | a\n  b", "c | d"))
  # A carriage return written as a reference reaches the text on every system.
  writeLines("<html><body><pre>one&#13;&#10;two&#13;three</pre></body></html>", p)
  expect_identical(harnessr:::extract_html(p, list())$text, "one\ntwo\nthree")
})
