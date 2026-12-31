# Rotated pages, dropped running lines, and the host a request is pinned to.

# A PDF with one page per element of `pages`, each a character vector of
# lines, upright as displayed whatever `rot` is.
fix4_pdf <- function(pages, rot = 0) {
  n <- length(pages)
  obj <- c("<< /Type /Catalog /Pages 2 0 R >>",
           sprintf("<< /Type /Pages /Kids [%s] /Count %d >>",
                   paste(sprintf("%d 0 R", 2 * seq_len(n) + 2), collapse = " "), n),
           "<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>")
  for (i in seq_len(n)) {
    y <- 60 + 14 * seq_along(pages[[i]])
    at <- if (rot == 90) sprintf("0 1 -1 0 %d 40", y)
          else if (rot == 270) sprintf("0 -1 1 0 %d 752", 612 - y)
          else sprintf("1 0 0 1 40 %d", 792 - y)
    s <- paste(sprintf("BT /F1 10 Tf %s Tm (%s) Tj ET", at, pages[[i]]), collapse = "\n")
    obj <- c(obj, sprintf(paste0("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Rotate %d ",
                                 "/Resources << /Font << /F1 3 0 R >> >> /Contents %d 0 R >>"),
                          rot, 2L * i + 3L),
             sprintf("<< /Length %d >>\nstream\n%s\nendstream", nchar(s), s))
  }
  out <- "%PDF-1.4\n"
  off <- integer(0)
  for (i in seq_along(obj)) {
    off[i] <- nchar(out)
    out <- paste0(out, i, " 0 obj\n", obj[i], "\nendobj\n")
  }
  out <- paste0(out, "xref\n0 ", length(obj) + 1, "\n0000000000 65535 f \n",
                paste(sprintf("%010d 00000 n \n", off), collapse = ""),
                "trailer << /Size ", length(obj) + 1, " /Root 1 0 R >>\nstartxref\n", nchar(out),
                "\n%%EOF\n")
  path <- tempfile(fileext = ".pdf")
  writeBin(charToRaw(out), path)
  path
}

test_that("hidden_text = \"drop\" keeps the visible words of a page turned on its side", {
  skip_if_not_installed("pdftools")
  lines <- sprintf(paste("Row %d of this landscape page runs on past the width of an upright page",
                         "and ends with the words for each withdrawal %d."), 1:4, 1:4)
  for (rot in c(90, 270)) {
    f <- fix4_pdf(list(lines), rot)
    expect_gt(max(pdftools::pdf_data(f)[[1]]$x), 612)
    for (mode in c("flag", "drop")) {
      expect_no_warning(doc <- suppressMessages(
        gr_ingest(f, gr_ingest_spec(hidden_text = mode), cache = FALSE)))
      expect_identical(nrow(doc$stats$hidden_text), 0L)
      expect_match(doc$text, "for each withdrawal 4", fixed = TRUE)
    }
  }
})

test_that("the lines dropped as running heads are listed in the document's stats", {
  skip_if_not_installed("pdftools")
  who <- sprintf("Participant %d", 101:104)
  body <- c("Blood pressure was taken by nurse Abel in May.", "The pulse was judged normal by Dr Oke.",
            "Weight had fallen since the spring visit.", "No complaint was made on that day at all.")
  f <- fix4_pdf(lapply(1:4, function(i) c(who[i], "", body[i])))
  doc <- suppressMessages(gr_ingest(f, cache = FALSE))
  expect_no_match(doc$text, "Participant 103", fixed = TRUE)
  expect_identical(doc$stats$running_lines, data.frame(page = 1:4, text = who))
  expect_output(print(doc), "4 line(s) dropped", fixed = TRUE)
  for (sp in list(gr_ingest_spec(layout = "raw"), gr_ingest_spec(layout_opts = list(min_pages = 99)))) {
    kept <- suppressMessages(gr_ingest(f, sp, cache = FALSE))
    expect_match(kept$text, "Participant 103", fixed = TRUE)
    expect_null(kept$stats[["running_lines"]])
  }
})

test_that("a request goes to the host that was checked, however it was written", {
  to <- function(url) harnessr:::url_with_host(url, harnessr:::url_host(url)$name)
  expect_identical(to("http://a.example.:8080/x?y=1#z"), "http://a.example:8080/x?y=1#z")
  expect_identical(to("https://me:pw@a.example./x"), "https://me:pw@a.example/x")
  expect_identical(to("http://a\u3002example/x"), "http://a.example/x")
  expect_identical(to("http://\uff41.example"), "http://a.example")
  # Already the checked host, an IPv6 address, and a name that would turn into
  # another host once written out.
  for (u in c("https://Example.org/a", "http://a%62.example/", "http://[2001:db8::1]:80/x",
              "http://localhost%2f./x", "http://x%40localhost./x", "https://b\u00fccher.example/a")) {
    expect_identical(to(u), u)
  }
})

test_that("a host with a trailing dot is held to the address that was checked", {
  seen <- list()
  testthat::local_mocked_bindings(
    GET = function(url, ...) {
      opts <- unlist(lapply(list(...), function(a) if (inherits(a, "request")) a$options),
                     recursive = FALSE)
      seen <<- list(url = url, resolve = opts$resolve)
      structure(list(status_code = 200L, headers = list()), class = "response")
    },
    status_code = function(x) x$status_code,
    headers = function(x) x$headers,
    .package = "httr")
  harnessr:::url_download("http://start.example.:8080/ok", withr::local_tempfile(),
                          allow_local = FALSE, lookup = function(host) "93.184.216.34")
  expect_identical(seen$url, "http://start.example:8080/ok")
  expect_identical(seen$resolve, "start.example:8080:93.184.216.34")
})

test_that("in a C locale what a UTF-16 file cannot say becomes U+FFFD, not its code", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f, expand = FALSE))
  # A byte-order mark, "a", half of a pair, "b".
  writeBin(as.raw(c(0xff, 0xfe, 0x61, 0x00, 0x00, 0xdc, 0x62, 0x00)), f)
  here <- harnessr:::read_text_snapshot(f)$bytes
  there <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::read_text_snapshot(f)$bytes)
  expect_identical(there, here)
  expect_false(grepl("<U+", rawToChar(there), fixed = TRUE, useBytes = TRUE))
})

test_that("a page that calls itself UTF-16 and holds no zero byte is not read as UTF-16", {
  page <- function(...) c(charToRaw(paste0(...)), charToRaw("<p>caf"), as.raw(0xe9), charToRaw("</p>"))
  for (cs in c("utf-16", "UTF-16LE", "utf-16be", "utf-32")) {
    for (b in list(page("<meta charset=\"", cs, "\">"),
                   page("<?xml version=\"1.0\" encoding=\"", cs, "\"?>"))) {
      got <- harnessr:::html_encoding(b)
      expect_false(grepl("16|32", got$enc), info = cs)
      if (isTRUE(got$mend)) b <- harnessr:::mend_utf8(b)
      txt <- iconv(rawToChar(b), got$enc, "UTF-8")
      expect_match(txt, "caf\u00e9</p>", fixed = TRUE)
    }
  }
  # Another declaration on the page still counts, and so does the server's.
  both <- page("<?xml version=\"1.0\" encoding=\"windows-1251\"?><meta charset=\"utf-16\">")
  expect_identical(harnessr:::html_encoding(both)$enc, "windows-1251")
  expect_identical(harnessr:::html_encoding(page("<meta charset=\"utf-16\">"), "utf-16le")$enc, "utf-16le")
})

test_that("an extractor registered for an extension with its dot is used", {
  local_registries()
  fn <- function(path, opts) data.frame(text = "Read by the extractor registered with a dot.")
  gr_register_extractor("dotted", c(".Zzdot", " .txt"), fn)
  f <- tempfile(fileext = ".zzdot")
  g <- tempfile(fileext = ".txt")
  # add = TRUE: local_registries() puts the registry back on exit too.
  on.exit(unlink(c(f, g), expand = FALSE), add = TRUE)
  writeLines("The file's own words, which are not read.", f)
  writeLines("The file's own words, which are not read.", g)
  for (p in c(f, g)) {
    expect_match(quiet(gr_ingest(p, cache = FALSE))$text, "registered with a dot", fixed = TRUE)
  }
  ext <- subset(gr_extractors(), name == "dotted")$extensions
  expect_identical(ext, "zzdot, txt")
})

test_that("an extractor registered again is the last registration for its extension", {
  local_registries()
  says <- function(what) function(path, opts) data.frame(text = paste("This was read by", what))
  gr_register_extractor("one", "zzq", says("one"))
  gr_register_extractor("two", "zzq", says("two"))
  f <- tempfile(fileext = ".zzq")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  writeLines("words", f)
  read <- function() quiet(gr_ingest(f))$text
  expect_match(read(), "read by two", fixed = TRUE)
  expect_identical(quiet(gr_inventory(f))$files$extractor, "two")
  gr_register_extractor("one", "zzq", says("one, corrected"))
  expect_match(read(), "read by one, corrected", fixed = TRUE)
  expect_identical(quiet(gr_inventory(f))$files$extractor, "one")
  # A built-in's name registered again takes its extension back too.
  gr_register_extractor("mine", "md", says("mine"))
  gr_register_extractor("md", "md", says("md"))
  expect_identical(harnessr:::extractor_for("MD")$name, "md")
  expect_null(harnessr:::extractor_for("zznone"))
})

test_that("a product under a fraction bar is in brackets, in MathML and in Word", {
  skip_if_not_installed("xml2")
  html <- function(...) {
    x <- xml2::read_html(paste0("<html><body><math>", ..., "</math></body></html>"))
    harnessr:::mathml_text(xml2::xml_find_first(x, "//math"))
  }
  two_n <- "<mrow><mn>2</mn><mi>n</mi></mrow>"
  expect_identical(html("<mfrac><mn>1</mn>", two_n, "</mfrac>"), "1/(2n)")
  expect_identical(html("<mfrac>", two_n, "<mn>3</mn></mfrac>"), "2n/3")
  expect_identical(html("<mfrac><mn>1</mn><mn>2.5</mn></mfrac>"), "1/2.5")
  expect_identical(html("<mfrac><mi>x</mi><mi>n1</mi></mfrac>"), "x/n1")
  expect_identical(html("<msup><mn>10</mn>", two_n, "</msup>"), "10^2n")

  ns <- c(m = harnessr:::.gr_math_ns)
  word <- function(...) {
    x <- xml2::read_xml(paste0("<m:oMath xmlns:m=\"", ns, "\">", ..., "</m:oMath>"))
    harnessr:::keep_numbers_apart(harnessr:::docx_math_text(x, ns))
  }
  r <- function(s) paste0("<m:r><m:t>", s, "</m:t></m:r>")
  frac <- function(num, den, type = "bar") {
    paste0("<m:f><m:fPr><m:type m:val=\"", type, "\"/></m:fPr><m:num>", r(num), "</m:num><m:den>",
           r(den), "</m:den></m:f>")
  }
  expect_identical(word(frac("1", "2n")), "1/(2n)")
  expect_identical(word(frac("2n", "3")), "2n/3")
  expect_identical(word(frac("1", "2.5")), "1/2.5")
  expect_identical(word(frac("x", "n1")), "x/n1")
  # With no bar there is no division to misread.
  expect_identical(word(frac("n", "2k", "noBar")), "n, 2k")
})
