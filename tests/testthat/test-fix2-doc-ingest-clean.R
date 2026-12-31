# test-fix2-doc-ingest-clean.R
#
# Two faults in what the extractors hand to the default cleaning: superscripts
# and subscripts of Word and HTML joined to the text before them, and the
# cells of a tab separated file run together.

F2_W <- 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'

f2_run <- function(text, script = NULL, style = NULL) {
  rpr <- c(if (!is.null(style)) sprintf('<w:rStyle w:val="%s"/>', style),
           if (!is.null(script)) sprintf('<w:vertAlign w:val="%s"/>', script))
  sprintf('<w:r>%s<w:t xml:space="preserve">%s</w:t></w:r>',
          if (length(rpr)) paste0("<w:rPr>", paste(rpr, collapse = ""), "</w:rPr>") else "", text)
}

f2_para <- function(...) {
  x <- xml2::read_xml(sprintf("<w:document %s><w:body><w:p>%s</w:p></w:body></w:document>",
                              F2_W, paste0(..., collapse = "")))
  ns <- xml2::xml_ns(x)
  list(p = xml2::xml_find_first(x, "//w:p", ns), ns = ns)
}

# An unzipped Word file, which is what docx_blocks() reads.
f2_docx_dir <- function(body, styles = NULL, footnotes = NULL, env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  dir.create(file.path(dir, "word"))
  writeLines(sprintf("<w:document %s><w:body>%s</w:body></w:document>", F2_W, body),
             file.path(dir, "word", "document.xml"))
  if (!is.null(styles)) {
    writeLines(sprintf("<w:styles %s>%s</w:styles>", F2_W, styles),
               file.path(dir, "word", "styles.xml"))
  }
  if (!is.null(footnotes)) {
    writeLines(sprintf("<w:footnotes %s>%s</w:footnotes>", F2_W, footnotes),
               file.path(dir, "word", "footnotes.xml"))
  }
  dir
}

f2_html <- function(body, spec = gr_ingest_spec(), env = parent.frame()) {
  f <- withr::local_tempfile(fileext = ".html", .local_envir = env)
  writeLines(paste0("<html><body>", body, "</body></html>"), f)
  quiet(gr_ingest(f, spec, cache = FALSE))
}

f2_text_file <- function(lines, ext, spec = gr_ingest_spec(), env = parent.frame()) {
  f <- withr::local_tempfile(fileext = ext, .local_envir = env)
  writeLines(lines, f)
  quiet(gr_ingest(f, spec, cache = FALSE))
}

# -- superscripts and subscripts ---------------------------------------------

test_that("a Word superscript after a number is an exponent, not more digits", {
  skip_if_not_installed("xml2")
  d <- f2_para(f2_run("The dose was 5 x 10"), f2_run("6", "superscript"),
               f2_run(" cells per kg; clearance 1.73 m"), f2_run("2", "superscript"),
               f2_run("."))
  txt <- docx_para_text(d$p, d$ns)
  expect_identical(txt, "The dose was 5 x 10⁶ cells per kg; clearance 1.73 m².")
  expect_false(grepl("106", txt, fixed = TRUE))
  expect_false(isTRUE(span_match("The dose was 5 x 106 cells per kg", txt)$verified))
  expect_true(isTRUE(span_match("The dose was 5 x 10⁶ cells per kg", txt)$verified))
  # The earlier reading stays reachable.
  expect_identical(docx_para_text(d$p, d$ns, scripts = NULL),
                   "The dose was 5 x 106 cells per kg; clearance 1.73 m2.")
})

test_that("a Word superscript cut into several runs is one superscript", {
  skip_if_not_installed("xml2")
  d <- f2_para(f2_run("2"), f2_run("1", "superscript"), f2_run("0", "superscript"),
               f2_run(" = 1024 and 10"), f2_run("−", "superscript"),
               f2_run("6", "superscript"), f2_run(" mol"))
  expect_identical(docx_para_text(d$p, d$ns), "2¹⁰ = 1024 and 10⁻⁶ mol")
})

test_that("a Word footnote mark typed as a superscript is not part of the number", {
  skip_if_not_installed("xml2")
  d <- f2_para(f2_run("We enrolled 482"), f2_run("1", "superscript"),
               f2_run(" patients, as reported"), f2_run("2,3", "superscript"), f2_run("."))
  txt <- docx_para_text(d$p, d$ns)
  expect_identical(txt, "We enrolled 482¹ patients, as reported²,³.")
  expect_false(grepl("4821", txt, fixed = TRUE))
})

test_that("a Word superscript with no digit, and baseline text, read as before", {
  skip_if_not_installed("xml2")
  d <- f2_para(f2_run("On the 1"), f2_run("st", "superscript"), f2_run(" visit, Drug"),
               f2_run("TM", "superscript"), f2_run(" 5"), f2_run("0", "baseline"),
               f2_run(" mg"))
  expect_identical(docx_para_text(d$p, d$ns), "On the 1st visit, DrugTM 50 mg")
})

test_that("a Word superscript that is not a whole number is written with a caret", {
  skip_if_not_installed("xml2")
  d <- f2_para(f2_run("x"), f2_run("2n", "superscript"), f2_run(" and y"),
               f2_run("n+1", "superscript"), f2_run(" and 10"), f2_run("0.5", "superscript"),
               f2_run(" and a note"), f2_run("[4]", "superscript"))
  expect_identical(docx_para_text(d$p, d$ns), "x^2n and y^(n+1) and 10^0.5 and a note[4]")
})

test_that("a Word subscript is marked only where it touches a digit", {
  skip_if_not_installed("xml2")
  d <- f2_para(f2_run("H"), f2_run("2", "subscript"), f2_run("O and FEV"),
               f2_run("1", "subscript"), f2_run(" and t"), f2_run("max", "subscript"),
               f2_run("; binary 101"), f2_run("2", "subscript"), f2_run(" and x"),
               f2_run("1", "subscript"), f2_run("2."))
  expect_identical(docx_para_text(d$p, d$ns),
                   "H2O and FEV1 and tmax; binary 101₂ and x₁2.")
})

test_that("a Word character style that sets a superscript is read, through basedOn too", {
  skip_if_not_installed("xml2")
  styles <- paste0(
    '<w:style w:type="character" w:styleId="Sup"><w:name w:val="Sup"/>',
    '<w:rPr><w:vertAlign w:val="superscript"/></w:rPr></w:style>',
    '<w:style w:type="character" w:styleId="Mark"><w:name w:val="Mark"/>',
    '<w:basedOn w:val="Sup"/></w:style>',
    '<w:style w:type="character" w:styleId="Strong"><w:name w:val="Strong"/></w:style>')
  body <- paste0("<w:p>", f2_run("A titre of 10"), f2_run("4", style = "Mark"),
                 f2_run(" in 12", style = "Strong"), f2_run(" of 30"),
                 f2_run("5", "baseline", style = "Sup"), "</w:p>",
                 "<w:tbl><w:tr><w:tc><w:p>", f2_run("3 x 10"), f2_run("9", "superscript"),
                 "</w:p></w:tc><w:tc><w:p>", f2_run("per L"), "</w:p></w:tc></w:tr></w:tbl>",
                 '<w:p><w:r><w:footnoteReference w:id="1"/></w:r></w:p>')
  notes <- paste0('<w:footnote w:id="1"><w:p>', f2_run("Area 1.9 m"),
                  f2_run("2", "superscript"), "</w:p></w:footnote>")
  dir <- f2_docx_dir(body, styles, notes)
  expect_identical(unname(docx_script_styles(file.path(dir, "word", "styles.xml"))[c("Sup", "Mark")]),
                   c("superscript", "superscript"))
  b <- docx_blocks(dir)
  expect_identical(b$text, c("A titre of 10⁴ in 12 of 305", "3 x 10⁹ | per L",
                             "[Footnote 1] Area 1.9 m²"))
  plain <- docx_blocks(dir, scripts = "plain")
  expect_identical(plain$text, c("A titre of 104 in 12 of 305", "3 x 109 | per L",
                                 "[Footnote 1] Area 1.9 m2"))
})

test_that("a Word file with no superscript reads exactly as before", {
  skip_if_not_installed("xml2")
  dir <- f2_docx_dir(paste0("<w:p>", f2_run("Plain 106 cells and H2O."), "</w:p>"))
  expect_identical(docx_blocks(dir)$text, docx_blocks(dir, scripts = "plain")$text)
  expect_null(docx_part_scripts(xml2::read_xml(file.path(dir, "word", "document.xml")),
                                c(w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"),
                                character(0)))
})

test_that("an HTML superscript after a number is an exponent, not more digits", {
  skip_if_not_installed("xml2")
  d <- f2_html(paste0("<p>The dose was 5 x 10<sup>6</sup> cells per kg, and 2<sup>10</sup> ",
                      "= 1024. Area 1.73 m<sup>2</sup>. Rate 3 s<sup>-1</sup>.</p>"))
  expect_identical(d$text, paste0("The dose was 5 x 10⁶ cells per kg, and 2¹⁰ ",
                                  "= 1024. Area 1.73 m². Rate 3 s⁻¹."))
  expect_false(isTRUE(span_match("The dose was 5 x 106 cells per kg", d$text)$verified))
  fl <- gr_field("dose", "number", "cells per kg")
  expect_false(isTRUE(quote_backs_value(106, "106 cells per kg", d$text, fl)))
  expect_true(isTRUE(quote_backs_value(5e6, "5 x 10⁶ cells per kg", d$text, fl)))
})

test_that("an HTML footnote mark is not part of the number or word before it", {
  skip_if_not_installed("xml2")
  d <- f2_html(paste0("<p>We enrolled 482<sup><a href='#n1'>1</a></sup> patients in ",
                      "2019<sup>2</sup>. Mortality fell<sup>[3]</sup> by the 1<sup>st</sup> ",
                      "year<sup>4,5</sup>.</p>"))
  expect_identical(d$text, paste0("We enrolled 482¹ patients in 2019². Mortality ",
                                  "fell[3] by the 1st year⁴,⁵."))
  expect_true(isTRUE(span_match("We enrolled 482", d$text)$verified))
})

test_that("HTML scripts are read in headings and table cells, nested ones once", {
  skip_if_not_installed("xml2")
  d <- f2_html(paste0("<h2>Dose per m<sup>2</sup></h2>",
                      "<table><tr><th>Count</th><th>Unit</th></tr>",
                      "<tr><td>4 x 10<sup>-3</sup></td><td>x<sup>a<sup>2</sup></sup></td></tr></table>",
                      "<p>H<sub>2</sub>O, 101<sub>2</sub>, t<sub>max</sub>.</p>"))
  expect_identical(d$blocks$text, c("Dose per m²", "Count | Unit", "4 x 10⁻³ | x^a2",
                                    "H2O, 101₂, tmax."))
  expect_identical(d$blocks$kind, c("heading", "table", "table", "body"))
  expect_identical(d$blocks$section[4], "Dose per m²")
})

test_that("scripts = \"plain\" in cleaner_opts reads HTML scripts as before", {
  skip_if_not_installed("xml2")
  body <- "<p>The dose was 5 x 10<sup>6</sup> cells; H<sub>2</sub>O; 101<sub>2</sub>.</p>"
  d <- f2_html(body, gr_ingest_spec(cleaner_opts = list(scripts = "plain")))
  expect_identical(d$text, "The dose was 5 x 106 cells; H2O; 1012.")
  f <- withr::local_tempfile(fileext = ".html")
  writeLines(paste0("<html><body>", body, "</body></html>"), f)
  expect_warning(
    bad <- suppressMessages(gr_ingest(f, gr_ingest_spec(cleaner_opts = list(scripts = "loud")),
                                      cache = FALSE)),
    class = "gr_bad_setting")
  expect_match(bad$text, "10⁶", fixed = TRUE)
})

test_that("a page with no script reads the same either way", {
  skip_if_not_installed("xml2")
  body <- "<h1>Title</h1><p>Plain 106 cells<br>and H2O.</p><table><tr><td>a</td><td>b</td></tr></table>"
  a <- f2_html(body)
  b <- f2_html(body, gr_ingest_spec(cleaner_opts = list(scripts = "plain")))
  expect_identical(a$blocks$text, b$blocks$text)
})

test_that("resolve_scripts() leaves text without marks alone and drops stray marks", {
  m <- .gr_script_marks
  expect_identical(resolve_scripts(c("10 6", NA, "")), c("10 6", NA, ""))
  expect_identical(resolve_scripts(paste0("a", m[["sup_open"]], "b 10")), "ab 10")
  expect_identical(resolve_scripts(paste0("10", m[["sup_open"]], " 6 ", m[["sup_close"]], "x")),
                   "10 ⁶ x")
})

# -- tab separated files -------------------------------------------------------

f2_tsv <- c("study\tdrug dose\tdeaths treated\tdeaths control",
            "Smith 2020\t10 mg\t\t14",
            "Jones 2021\t\t7\t")

test_that("the cells of a .tsv stay apart, and an empty cell stays visible", {
  d <- f2_text_file(f2_tsv, ".tsv")
  expect_identical(d$text, paste("study | drug dose | deaths treated | deaths control",
                                 "Smith 2020 | 10 mg | | 14",
                                 "Jones 2021 | | 7 |", sep = "\n\n"))
  # One block per row, as an HTML or Word table gives.
  expect_identical(d$blocks$text, c("study | drug dose | deaths treated | deaths control",
                                    "Smith 2020 | 10 mg | | 14", "Jones 2021 | | 7 |"))
  expect_identical(d$blocks$kind, rep("table", 3L))
  expect_identical(d$blocks$table_id, rep(1L, 3L))
  expect_identical(d$blocks$table_rows, c("1", "2", "3"))
  # Every row still has its four cells.
  cells <- lengths(strsplit(paste0(d$blocks$text, " "), "|", fixed = TRUE))
  expect_identical(cells, c(4L, 4L, 4L))
})

test_that("a .tsv keeps its cells under every cleaning preset, none included", {
  for (preset in c("none", "minimal", "standard", "academic")) {
    d <- f2_text_file(f2_tsv, ".tsv", gr_ingest_spec(clean = preset))
    rows <- d$blocks$text
    expect_identical(lengths(regmatches(rows, gregexpr("|", rows, fixed = TRUE))), c(3L, 3L, 3L),
                     info = preset)
    expect_false(grepl("\t", d$text, fixed = TRUE), info = preset)
  }
})

test_that("a .tsv with a title, a blank line and an empty first cell", {
  d <- f2_text_file(c("Table 2. Deaths by arm", "arm\tn\tdeaths", "\t120\t9", "", "\t\t",
                      "Source: registry", "a\tb\r"), ".tsv")
  expect_identical(d$blocks$text, c("Table 2. Deaths by arm", "arm | n | deaths", "| 120 | 9",
                                    "Source: registry", "a | b"))
  expect_identical(d$blocks$kind, c("body", "table", "table", "body", "table"))
  expect_identical(d$blocks$table_id, c(NA, 1L, 1L, NA, 2L))
  expect_identical(d$blocks$table_rows, c(NA, "1", "2", NA, "1"))
})

test_that("a .tsv longer than one chunk is cut between rows, each chunk with its own rows", {
  rows <- c("id\tname\tvalue", sprintf("%d\titem %d\t%d", 1:400, 1:400, (1:400) * 3L))
  d <- f2_text_file(rows, ".tsv")
  expect_identical(nrow(d$blocks), 401L)
  ch <- suppressMessages(gr_segment(d))
  ch <- if (is.data.frame(ch)) ch else ch$chunks
  expect_gt(nrow(ch), 1L)
  want <- gsub("\t", " | ", rows, fixed = TRUE)
  first <- integer(0); last <- integer(0)
  for (i in seq_len(nrow(ch))) {
    got <- strsplit(ch$text[i], "\n+", perl = TRUE)[[1]]
    # Whole rows only, each on its own line, in file order.
    at <- match(got, want)
    expect_false(anyNA(at), info = i)
    expect_identical(at, seq(at[1], at[length(at)]), info = i)
    # The chunk names the rows it holds, not the whole table.
    expect_identical(ch$table_rows[i], paste0(at[1], "-", at[length(at)]), info = i)
    first <- c(first, at[1]); last <- c(last, at[length(at)])
  }
  expect_identical(first[1], 1L)
  expect_identical(last[length(last)], 401L)
  # No row is lost between two chunks.
  expect_true(all(first[-1] <= last[-length(last)] + 1L))
})

test_that("a .tsv with no tab, and an empty one, read as plain text", {
  d <- f2_text_file(c("one column", "of values", "", "and a second paragraph here"), ".tsv")
  expect_identical(d$blocks$text, c("one column\nof values", "and a second paragraph here"))
  expect_identical(unique(d$blocks$kind), "body")
  expect_identical(nrow(tab_table_blocks(character(0))), 0L)
  expect_identical(nrow(tab_table_blocks(c("", "\t\t"))), 0L)
})

test_that("tab_cells = \"never\" reads a .tsv as before, and .txt is not touched by default", {
  old <- paste("study drug dose deaths treated deaths control", "Smith 2020 10 mg 14",
               "Jones 2021 7", sep = "\n")
  d <- f2_text_file(f2_tsv, ".tsv", gr_ingest_spec(cleaner_opts = list(tab_cells = "never")))
  expect_identical(d$text, old)
  expect_identical(d$blocks$kind, "body")
  expect_identical(f2_text_file(f2_tsv, ".txt")$text, old)
  expect_identical(f2_text_file(gsub("\t", ",", f2_tsv), ".csv")$text,
                   paste(gsub("\t", ",", f2_tsv), collapse = "\n"))
})

test_that("tab_cells = \"always\" reads the tabs of any text file as cell edges", {
  d <- f2_text_file(c("\tIndented title", f2_tsv, "Total\t\t7\t14\t"), ".txt",
                    gr_ingest_spec(cleaner_opts = list(tab_cells = "always")))
  expect_identical(d$blocks$text,
                   c("Indented title",
                     "study | drug dose | deaths treated | deaths control",
                     "Smith 2020 | 10 mg | | 14", "Jones 2021 | | 7",
                     "Total | | 7 | 14"))
  expect_identical(d$blocks$kind, c("body", rep("table", 4L)))
  expect_identical(d$blocks$table_rows, c(NA, "1", "2", "3", "4"))
  f <- withr::local_tempfile(fileext = ".tsv")
  writeLines(f2_tsv, f)
  expect_warning(
    bad <- suppressMessages(gr_ingest(f, gr_ingest_spec(cleaner_opts = list(tab_cells = "maybe")),
                                      cache = FALSE)),
    class = "gr_bad_setting")
  expect_identical(bad$blocks$kind, rep("table", 3L))
})

# A Word paragraph with equations. These need xml2, which is optional: without
# it there is no Word file to read, and nothing to check.
f2_word_text <- function(...) {
  x <- xml2::read_xml(sprintf(
    "<w:document %s xmlns:m=\"%s\"><w:body><w:p>%s</w:p></w:body></w:document>", F2_W,
    "http://schemas.openxmlformats.org/officeDocument/2006/math", paste0(..., collapse = "")))
  ns <- xml2::xml_ns(x)
  docx_para_text(xml2::xml_find_first(x, "//w:p", ns), ns)
}
f2_math <- function(...) paste0("<m:oMath>", ..., "</m:oMath>")
f2_mrun <- function(text) sprintf("<m:r><m:t>%s</m:t></m:r>", text)
f2_frac <- function(num, den) {
  paste0("<m:f><m:num>", num, "</m:num><m:den>", den, "</m:den></m:f>")
}
f2_has_xml2 <- function() requireNamespace("xml2", quietly = TRUE)

test_that("a part of a Word fraction keeps its brackets when its first and last are two pairs", {
  expect_true(in_one_bracket("(n1 - 1)"))
  expect_true(in_one_bracket("((a + b)c)"))
  expect_false(in_one_bracket("(n1 - 1) + (n2 - 1)"))
  expect_false(in_one_bracket("a + b"))
  if (f2_has_xml2()) {
    frac <- function(den) f2_word_text(f2_math(f2_frac(f2_mrun("x"), f2_mrun(den))))
    expect_identical(frac("(n1 - 1) + (n2 - 1)"), "x/((n1 - 1) + (n2 - 1))")
    expect_identical(frac("((a + b)c)"), "x/((a + b)c)")
    expect_identical(frac("(a + b)"), "x/(a + b)")
    expect_identical(frac("a + b"), "x/(a + b)")
  }
})

test_that("a whole number before a Word fraction is not run into its numerator", {
  half <- f2_frac(f2_mrun("1"), f2_mrun("2"))
  if (f2_has_xml2()) {
    expect_identical(f2_word_text(f2_run("Dose "), f2_math(f2_mrun("2"), half), f2_run(" mg")),
                     "Dose 2 1/2 mg")
    expect_identical(f2_word_text(f2_run("Dose 2"), f2_math(half), f2_run(" mg")), "Dose 2 1/2 mg")
    expect_identical(f2_word_text(f2_math(f2_mrun("2"), "<w:ins>", half, "</w:ins>")), "2 1/2")
    expect_identical(f2_word_text(f2_math(half, f2_mrun("3"))), "1/2 3")
    # One number that Word split over several runs stays one, and a name or a
    # sign before a fraction gets no space.
    expect_identical(f2_word_text(f2_math(f2_mrun("1"), f2_mrun("2"), half)), "12 1/2")
    expect_identical(f2_word_text(f2_run("1"), f2_math(f2_mrun("2"))), "12")
    expect_identical(f2_word_text(f2_math(f2_mrun("x="), half)), "x=1/2")
    expect_identical(f2_word_text(f2_math(f2_mrun("2"), f2_frac(f2_mrun("x"), f2_mrun("3")))), "2x/3")
  } else {
    expect_type(half, "character")
  }
})

test_that("what a tracked change deleted from a Word file is not read, whatever it is", {
  del <- function(...) paste0("<w:del>", ..., "</w:del>")
  ins <- function(...) paste0("<w:ins>", ..., "</w:ins>")
  gone <- paste0(del("<w:r><w:sym w:font=\"Symbol\" w:char=\"F0B1\"/></w:r>"),
                 del("<w:r><w:noBreakHyphen/></w:r>"), del(f2_math(f2_mrun("x=99"))))
  if (f2_has_xml2()) {
    expect_identical(f2_word_text(f2_run("Mean 5 mg "), del(f2_math(f2_mrun("p=0.04"))),
                                  ins(f2_math(f2_mrun("p=0.40")))), "Mean 5 mg p=0.40")
    expect_identical(f2_word_text(f2_run("Dose 5"), gone, f2_run(" mg")), "Dose 5 mg")
    ref <- function(id) sprintf("<w:r><w:footnoteReference w:id=\"%s\"/></w:r>", id)
    note <- function(id, text) sprintf("<w:footnote w:id=\"%s\"><w:p>%s</w:p></w:footnote>", id, f2_run(text))
    dir <- f2_docx_dir(paste0("<w:p>", f2_run("Result."), del(ref("1")), ref("2"), "</w:p>"),
                       footnotes = paste0(note("1", "Withdrawn."), note("2", "Kept."), note("3", "Loose.")))
    expect_identical(docx_blocks(dir)$text, c("Result.", "[Footnote 1] Kept.", "[Footnote 2] Loose."))
  } else {
    expect_type(gone, "character")
  }
})

test_that("images of a Word file that cannot be read by OCR are counted in a warning", {
  local_missing_package("tesseract")
  media <- c("word/document.xml", "word/media/image1.png", "word/media/image2.JPG",
             "word/media/drawing.emf", "docProps/thumbnail.jpeg")
  expect_identical(which(docx_image_parts(media)), 2:3)
  if (f2_has_xml2() && nzchar(Sys.which("zip"))) {
    dir <- f2_docx_dir(paste0("<w:p>", f2_run("A typed cover, with the scanned report after it."), "</w:p>"))
    pack <- function() {
      out <- withr::local_tempfile(fileext = ".docx", .local_envir = parent.frame())
      withr::with_dir(dir, utils::zip(out, files = list.files(".", recursive = TRUE), flags = "-q"))
      out
    }
    read <- function(f, ocr) suppressMessages(gr_ingest(f, gr_ingest_spec(ocr = ocr), cache = FALSE))
    plain <- pack()
    expect_no_warning(read(plain, "auto"))
    dir.create(file.path(dir, "word", "media"))
    writeLines("not really a picture", file.path(dir, "word", "media", "image1.png"))
    f <- pack()
    for (ocr in c("auto", "always")) {
      expect_warning(doc <- read(f, ocr), "1 image", class = "gr_ocr_unavailable")
      expect_identical(names(doc$warnings), "gr_ocr_unavailable")
      expect_match(doc$text, "A typed cover", fixed = TRUE)
    }
    expect_no_warning(read(f, "never"))
  }
})

test_that("a number after a Word fraction or script is kept apart from it, whatever wraps it", {
  half <- f2_frac(f2_mrun("1"), f2_mrun("2"))
  three <- f2_mrun("3")
  box <- function(...) paste0("<m:box><m:boxPr/><m:e>", ..., "</m:e></m:box>")
  ins <- function(...) paste0("<w:ins>", ..., "</w:ins>")
  sup <- paste0("<m:sSup><m:e>", f2_mrun("10"), "</m:e><m:sup>", f2_mrun("2"), "</m:sup></m:sSup>")
  mark <- "<w:bookmarkStart w:id=\"1\" w:name=\"b\"/><w:bookmarkEnd w:id=\"1\"/>"
  if (f2_has_xml2()) {
    expect_identical(f2_word_text(f2_math(ins(half), three)), "1/2 3")
    expect_identical(f2_word_text(f2_math(box(half), three)), "1/2 3")
    expect_identical(f2_word_text(f2_math(ins(box(half)), ins(three))), "1/2 3")
    expect_identical(f2_word_text(f2_run("Take "), f2_math(half), f2_run("3 mg")), "Take 1/2 3 mg")
    expect_identical(f2_word_text(f2_run("Take "), f2_math(ins(half)), f2_run("3"), f2_run("0 mg")),
                     "Take 1/2 30 mg")
    # A bookmark, which has no text, hides neither side of the fraction.
    expect_identical(f2_word_text(f2_run("2"), f2_math(mark, half, mark), f2_run("3")), "2 1/2 3")
    expect_identical(f2_word_text(f2_math(box("", f2_mrun("2")), box(half))), "2 1/2")
    # The figures of an exponent end with it.
    expect_identical(f2_word_text(f2_math(sup, three)), "10^2 3")
    expect_identical(f2_word_text(f2_math(sup), f2_run("3 mg")), "10^2 3 mg")
    # No space where no number follows, and none inside one number.
    expect_identical(f2_word_text(f2_math(half, f2_mrun("."))), "1/2.")
    expect_identical(f2_word_text(f2_math(half, f2_mrun("x"))), "1/2x")
    expect_identical(f2_word_text(f2_math(half), f2_run(" mg")), "1/2 mg")
    expect_identical(f2_word_text(f2_math(ins(f2_mrun("1")), f2_mrun("2"))), "12")
    expect_identical(f2_word_text(f2_math(f2_frac(half, three))), "(1/2)/3")
    expect_identical(f2_word_text(f2_math(f2_frac(paste0(f2_mrun("2"), half), three))), "(2 1/2)/3")
  } else {
    expect_type(half, "character")
  }
})

test_that("a number after a formula on a web page is kept apart from it", {
  half <- "<math><mfrac><mn>1</mn><mn>2</mn></mfrac></math>"
  if (f2_has_xml2()) {
    page <- function(...) {
      harnessr:::html_blocks(xml2::read_html(paste0("<html><body>", ..., "</body></html>")))$text
    }
    expect_identical(page("<p>Take ", half, "3 mg</p>"), "Take 1/2 3 mg")
    expect_identical(page("<p>Take 2", half, "<b>3</b> mg</p>"), "Take 2 1/2 3 mg")
    expect_identical(page("<h2>Take ", half, "3 mg</h2>"), "Take 1/2 3 mg")
    expect_identical(page("<p>Take ", half, ". Then rest.</p>"), "Take 1/2. Then rest.")
    expect_identical(page("<p>Take ", half, " mg</p>"), "Take 1/2 mg")
  } else {
    expect_type(half, "character")
  }
})

# ---------------------------------------------------------------------------
# Word runs, symbols and equations that lost text or its meaning. xml2 reads
# these; without it no Word file is read at all, and there is nothing to check.
# ---------------------------------------------------------------------------

f2_word_text <- function(...) {
  x <- xml2::read_xml(sprintf(paste0(
    '<w:document %s xmlns:m="http://schemas.openxmlformats.org/officeDocument/2006/math" ',
    'xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006">',
    "<w:body><w:p>%s</w:p></w:body></w:document>"), F2_W, paste0(..., collapse = "")))
  ns <- harnessr:::docx_ns(x)
  harnessr:::docx_para_text(xml2::xml_find_first(x, "//w:p", ns), ns)
}

test_that("the reading set over a word is not joined to the word", {
  if (!requireNamespace("xml2", quietly = TRUE)) return(succeed())
  expect_identical(f2_word_text(
    f2_run("see "), "<w:r><w:ruby><w:rubyPr/><w:rt>", f2_run("reading"), "</w:rt><w:rubyBase>",
    f2_run("BASE"), "</w:rubyBase></w:ruby></w:r>", f2_run(" end")), "see BASE end")
  html <- "<p>In this text see <ruby>BASE<rp>(</rp><rt>reading</rt><rp>)</rp></ruby> end</p>"
  expect_match(f2_html(html)$text, "see BASE end", fixed = TRUE)
})

test_that("an absolute-position tab in Word keeps the words either side of it apart", {
  if (!requireNamespace("xml2", quietly = TRUE)) return(succeed())
  expect_identical(f2_word_text("<w:r><w:t>Total</w:t><w:ptab/><w:t>120</w:t></w:r>"), "Total 120")
})

test_that("text a Word run holds only in its fallback is read, once", {
  if (!requireNamespace("xml2", quietly = TRUE)) return(succeed())
  alt <- function(choice, fallback) paste0(
    "<mc:AlternateContent><mc:Choice Requires='x'>", choice, "</mc:Choice><mc:Fallback>", fallback,
    "</mc:Fallback></mc:AlternateContent>")
  expect_identical(f2_word_text(f2_run("A"), "<w:r>", alt("<w:drawing/>", "<w:t>EMOJI</w:t>"), "</w:r>",
                                f2_run("B")), "AEMOJIB")
  expect_identical(f2_word_text(f2_run("A"), "<w:r>", alt(
    "<w:t>z</w:t>", '<w:sym w:font="Symbol" w:char="F061"/>'), "</w:r>"), "A\u03b1")
  # Its run's superscript is still one.
  expect_identical(f2_word_text(f2_run("10"), '<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr>',
                                alt("<w:drawing/>", "<w:t>6</w:t>"), "</w:r>"), "10\u2076")
  # A text box is in the fallback too, and is not this paragraph's text.
  box <- paste0("<w:txbxContent><w:p>", f2_run("box"), "</w:p></w:txbxContent>")
  expect_identical(f2_word_text(f2_run("A"), "<w:r>", alt(
    paste0("<w:drawing>", box, "</w:drawing>"), paste0("<w:pict>", box, "</w:pict>")), "</w:r>"), "A")
})

test_that("a fraction with a superscript or subscript keeps its brackets", {
  if (!requireNamespace("xml2", quietly = TRUE)) return(succeed())
  r <- function(s) sprintf("<m:r><m:t>%s</m:t></m:r>", s)
  frac <- paste0("<m:f><m:num>", r("2"), "</m:num><m:den>", r("3"), "</m:den></m:f>")
  part <- function(tag, x) sprintf("<m:%s>%s</m:%s>", tag, x, tag)
  eq <- function(tag, base, ...) f2_word_text(part("oMath", part(tag, paste0(part("e", base), ...))))
  sup <- part("sup", r("3")); sub <- part("sub", r("1"))
  expect_identical(eq("sSup", frac, sup), "(2/3)^3")
  expect_identical(eq("sSub", frac, sub), "(2/3)_1")
  expect_identical(eq("sSubSup", frac, sub, sup), "(2/3)_1^3")
  expect_identical(eq("sSup", paste0(r("a+"), frac), sup), "a+(2/3)^3")
  # As the page shows them.
  expect_identical(eq("sSup", r("a+b"), sup), "a+b^3")
  expect_identical(eq("sSup", r("5 x 10"), sup), "5 x 10^3")
  expect_identical(eq("sSup", part("d", part("e", frac)), sup), "(2/3)^3")

  html <- function(x) {
    sub("^The value given is ", "", f2_html(paste0("<p>The value given is <math>", x, "</math></p>"))$text)
  }
  half <- "<mfrac><mn>2</mn><mn>3</mn></mfrac>"
  expect_identical(html(paste0("<msup>", half, "<mn>3</mn></msup>")), "(2/3)^3")
  expect_identical(html(paste0("<msup><mrow><mi>a</mi><mo>+</mo>", half, "</mrow><mn>3</mn></msup>")),
                   "a+(2/3)^3")
  expect_identical(html(paste0("<msub>", half, "<mn>1</mn></msub>")), "(2/3)_1")
  expect_identical(html(paste0("<msubsup>", half, "<mn>1</mn><mn>3</mn></msubsup>")), "(2/3)_1^3")
  expect_identical(html(paste0("<msup><mrow><mo>(</mo>", half, "<mo>)</mo></mrow><mn>3</mn></msup>")),
                   "(2/3)^3")
  expect_identical(html("<msub><mi>k</mi><mn>1</mn></msub>"), "k1")
})

test_that("Symbol-font digits, brackets and signs are read as what they show", {
  sym <- function(code) harnessr:::docx_symbol("Symbol", code)
  same <- c(0x21, 0x23, 0x25, 0x26, 0x28, 0x29, 0x2B, 0x2C, 0x2E:0x3F, 0x5B, 0x5D, 0x5F, 0x7B:0x7D)
  for (n in same) {
    expect_identical(sym(sprintf("F0%02X", n)), intToUtf8(n))
    expect_identical(sym(sprintf("%04X", n)), intToUtf8(n))
  }
  expect_identical(sym("F07E"), "\u223c")
  expect_identical(sym("F02A"), "\u2217")
  expect_identical(sym("F05E"), "\u22a5")
  expect_identical(sym("F0FF"), " ")
  # Every code from the space to the tilde but the radical's extender.
  codes <- setdiff(0x21:0x7E, 0x60)
  expect_false(any(vapply(sprintf("F0%02X", codes), sym, "") == " "))
})
