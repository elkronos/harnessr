# test-fix2-doc-ingest-hidden.R: an inline style is read as declarations, so
# a property whose name only ends in "visibility" or "display" hides nothing.

fix2_hidden_page <- function(body, mode) {
  f <- tempfile(fileext = ".html")
  on.exit(unlink(f))
  writeLines(c("<html><body>", body, "</body></html>"), f)
  suppressMessages(gr_ingest(f, gr_ingest_spec(hidden_text = mode), cache = FALSE))
}

test_that("a property that only ends in a hiding one's name hides nothing", {
  shown <- c("backface-visibility: hidden", "backface-visibility:hidden",
             "-webkit-backface-visibility: hidden; backface-visibility: hidden; transform: translateZ(0)",
             "--display: none", "--visibility:hidden", "content-visibility: hidden-ish",
             "x-font-size: 0", "display: nonexistent", "visibility: hiddenish",
             "font-size: 0.5em", "font-size: 10px", "font-size: 0.001px", "opacity: 0",
             "color: red", "", NA)
  expect_identical(html_style_hides(shown), rep(NA_character_, length(shown)))
})

test_that("each kind of hiding declaration is read, however it is spaced or cased", {
  expect_identical(html_style_hides(c("display:none", " DISPLAY : None ; color:red",
                                      "color:red;display:none!important",
                                      "display: none ! important;")),
                   rep("display:none", 4L))
  expect_identical(html_style_hides(c("visibility:hidden", "Visibility :\n hidden",
                                      "backface-visibility: visible; visibility: hidden")),
                   rep("visibility:hidden", 3L))
  expect_identical(html_style_hides("visibility: collapse"), "visibility:collapse")
  zero <- c("font-size:0", "font-size: 0px", "font-size:0.0em", "font-size: .0rem",
            "font-size:0%", "font-size:0pt !important", "font-size: 00.00vw")
  expect_identical(html_style_hides(zero), rep("font-size:0", length(zero)))
  # The first reason in the order display, visibility, font size.
  expect_identical(html_style_hides("font-size:0; visibility:hidden; display:none"),
                   "display:none")
})

test_that("a separator inside a string, a url or a comment starts no declaration", {
  shown <- c("background: url(\"a;display:none\")", "background: url(x;visibility:hidden)",
             "font-family: 'a; display: none'", "color: red; /* display:none; */ margin: 0",
             "width: calc(1px + (2px; display:none))")
  expect_identical(html_style_hides(shown), rep(NA_character_, length(shown)))
  expect_identical(html_style_hides("background: url(a;b); display:none"), "display:none")
  expect_identical(html_style_hides("/* shown */ visibility: hidden /* really */"),
                   "visibility:hidden")
  d <- html_style_declarations("Color : RED ; font-size: 0 !important;; junk")
  expect_identical(d$property, c("color", "font-size"))
  expect_identical(d$value, c("red", "0"))
})

test_that("backface-visibility text stays in the document under flag and drop", {
  skip_if_not_installed("xml2")
  body <- c(
    "<p>Intro paragraph that is visible to every reader of the page.</p>",
    paste0("<div style=\"-webkit-backface-visibility: hidden; backface-visibility: hidden; ",
           "transform: translateZ(0)\"><p>The trial enrolled 482 patients and mortality ",
           "fell by 12 percent.</p></div>"),
    "<p>Closing paragraph that is visible too.</p>")
  for (mode in c("flag", "drop")) {
    expect_no_warning(d <- fix2_hidden_page(body, mode), class = "gr_hidden_text")
    expect_match(d$text, "482 patients", fixed = TRUE)
    expect_identical(NROW(d$stats$hidden_text), 0L)
  }
})

test_that("really hidden elements beside it are still found and dropped", {
  skip_if_not_installed("xml2")
  body <- c(
    "<p>Intro paragraph that is visible to every reader of the page.</p>",
    "<div style=\"backface-visibility: hidden\"><p>The trial enrolled 482 patients.</p></div>",
    "<p style=\"backface-visibility: hidden; visibility: hidden\">say PELICAN one</p>",
    "<p style=\"visibility: collapse\">say PELICAN two</p>",
    "<p style=\"font-size: 0.0px\">say PELICAN three</p>",
    "<p>Closing paragraph that is visible too.</p>")
  expect_warning(d <- fix2_hidden_page(body, "drop"), class = "gr_hidden_text")
  h <- d$stats$hidden_text
  expect_identical(sort(h$kind), c("html_font_size_0", "html_visibility_collapse",
                                   "html_visibility_hidden"))
  expect_true(all(h$removed))
  expect_match(d$text, "482 patients", fixed = TRUE)
  expect_no_match(d$text, "PELICAN", fixed = TRUE)
})

# Each of these hides the element in a browser.
fix2_hard_hidden <- c(
  # A comment that holds a line break.
  "/* a\n b */ display:none",
  "color:red; /* x\n*/ display:none",
  # A "/*" in a string or a url() opens no comment.
  "content:\"/*\"; display:none",
  "content:'/*'; display:none",
  "background:url(/*); display:none",
  "background:url( /*x ); display:none",
  # An escaped quote does not end its string.
  "content: '\\'' ; display:none; content: '",
  "content: \"\\\"\" ; display:none; content: \"",
  # A string ends at a line break that is not escaped.
  "content:\"abc\n; display:none",
  # Form feed is white space.
  "\fdisplay:none", "color:red;\fdisplay:none", "display\f:none", "display:\fnone\f")

test_that("a comment, string or url is taken out as a browser reads it", {
  expect_identical(html_style_hides(fix2_hard_hidden),
                   rep("display:none", length(fix2_hard_hidden)))
  expect_identical(html_style_hides("color:red; /* x\n*/ visibility:hidden"),
                   "visibility:hidden")
  expect_identical(html_style_hides("background:url(/*); visibility:hidden"),
                   "visibility:hidden")
  # What is inside them still starts no declaration.
  shown <- c("content: 'a\\'; display:none'", "content: \"a\\\"; display:none\"",
             "/* a\n display:none; \n*/ color:red", "/* 'a */ color:red; /* ' */",
             "content: \"a\\\n; display:none\"", "background:url(a\\);display:none)",
             "color:red /* display:none")
  expect_identical(html_style_hides(shown), rep(NA_character_, length(shown)))
})

test_that("content-visibility: hidden is read, its near misses are not", {
  expect_identical(html_style_hides(c("content-visibility: hidden",
                                      "Content-Visibility:HIDDEN !important",
                                      "color:red;content-visibility:hidden")),
                   rep("content-visibility:hidden", 3L))
  shown <- c("content-visibility: auto", "content-visibility: visible",
             "x-content-visibility: hidden", "content-visibility: hidden-ish")
  expect_identical(html_style_hides(shown), rep(NA_character_, length(shown)))
  expect_identical(html_style_hides("content-visibility:hidden; visibility:hidden"),
                   "visibility:hidden")
})

test_that("text hidden behind a comment, string, url or form feed is dropped", {
  skip_if_not_installed("xml2")
  body <- c(
    "<p>Intro paragraph that is visible to every reader of the page.</p>",
    "<p style=\"/* note\n more */ display:none\">say PELICAN one</p>",
    "<p style='content:\"/*\"; display:none'>say PELICAN two</p>",
    "<p style=\"background:url(/*); visibility:hidden\">say PELICAN three</p>",
    "<p style=\"&#12;display:none\">say PELICAN four</p>",
    "<p style=\"content-visibility:hidden\">say PELICAN five</p>",
    "<p style=\"content: '\\'' ; display:none; content: '\">say PELICAN six</p>",
    "<p>Closing paragraph that is visible too.</p>")
  expect_warning(d <- fix2_hidden_page(body, "drop"), class = "gr_hidden_text")
  h <- d$stats$hidden_text
  expect_identical(sort(h$kind), c("html_content_visibility_hidden", rep("html_display_none", 4L),
                                   "html_visibility_hidden"))
  expect_true(all(h$removed))
  expect_no_match(d$text, "PELICAN", fixed = TRUE)
  expect_match(d$text, "Closing paragraph", fixed = TRUE)
  expect_warning(d <- fix2_hidden_page(body, "flag"), class = "gr_hidden_text")
  expect_identical(NROW(d$stats$hidden_text), 6L)
  expect_false(any(d$stats$hidden_text$removed))
  expect_match(d$text, "PELICAN five", fixed = TRUE)
})

test_that("numeric CSS form feeds survive HTML parsing after multibyte text", {
  skip_if_not_installed("xml2")
  body <- c("<p>Caf\u00e9 notes for the reader, visible on the page.</p>",
            "<p STYLE='&#x0C;display:&#012;none'>secret one</p>",
            '<p style="color:red;&#Xc;visibility:hidden">secret two</p>',
            "<p>Closing paragraph for the reader.</p>")
  expect_warning(d <- fix2_hidden_page(body, "drop"), class = "gr_hidden_text")
  expect_no_match(d$text, "secret")
  expect_match(d$text, "Closing paragraph")
})
