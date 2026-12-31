# doc-ingest-extract.R: AXIS 1a, bytes -> structured blocks.
#
# WHY THIS FILE EXISTS
# `parse_text()` was one 70-line function that extracted, cleaned, chunked and
# cached, with every decision hard-coded. Extraction defects it carried:
#
#   * OCR triggered only when EVERY page was empty (`all(nchar(...) == 0)`), so
#     a scanned PDF with one born-digital cover page silently lost every
#     scanned page. The 20-character sanity check passed, so no warning.
#   * Page text was joined with a literal "--- Page Break ---" marker, which
#     then survived cleaning and chunking and was sent to the model as document
#     content.
#   * DOCX extraction unzipped into a tempdir it never cleaned up.
#   * Page and section provenance was destroyed at extraction time, so a citation
#     could never point back to a page.
#
# Extraction now returns *blocks*, text plus provenance (page, section, kind),
# and is a registry, so adding a format is a `gr_register_extractor()` call
# rather than a new branch in someone else's if/else ladder.

#' Register a document extractor
#'
#' Adds a reader for a file format of your own. The registration lasts until
#' the R session ends.
#'
#' @param name Short name for the extractor.
#' @param extensions Character vector of file extensions it claims, in either
#'   case, with or without the leading dot. When several extractors claim one
#'   extension, a built-in one included, harnessr uses the one you registered
#'   last.
#' @param fn Function of `(path, opts)` returning a data frame with columns
#'   `text`, and optionally `page`, `section`, `kind`. `fn` can list the pages
#'   it could not turn into text in `attr(result, "gr_unread_pages")`;
#'   harnessr then marks an answer drawn from the document partial, as it is for a PDF page
#'   that needed OCR and did not get it.
#' @param description One-line description shown by [gr_extractors()].
#' @return Invisibly, `name`.
#' @seealso [gr_extractors()], [gr_ingest()], [gr_register_cleaner()],
#'   `vignette("extending")`, section "Getting text in: extractors and cleaners"
#' @family ingest functions
#' @export
#' @examples
#' # One block per row for tab-separated files. This replaces the built-in
#' # reading of .tsv files for the rest of the session.
#' gr_register_extractor("tsv", "tsv", description = "TSV, one block per row",
#'   fn = function(path, opts) {
#'     d <- utils::read.delim(path, stringsAsFactors = FALSE)
#'     data.frame(text = apply(d, 1, paste, collapse = " | "), kind = "table")
#'   })
#' subset(gr_extractors(), name == "tsv")
gr_register_extractor <- function(name, extensions, fn, description = "") {
  if (!is.function(fn)) gr_abort("`fn` must be a function of (path, opts).")
  # Files are looked up by tools::file_ext(), which gives no dot.
  extensions <- sub("^\\.", "", tolower(trimws(extensions)))
  registry_set("extractors", name, list(name = name, extensions = extensions,
                                        fn = fn, description = description,
                                        registered = registration_stamp()), state = gr_state)
}

#' List registered extractors
#' @return A data frame with `name`, `extensions`, `description`, `needs` (the
#'   packages the extractor cannot run without, comma-separated, `""` for none)
#'   and `available` (whether they are all installed now). OCR packages are not
#'   in `needs`: a PDF with a text layer reads without them.
#'   The last two columns are `version` and `contract`, `NA` for an extractor
#'   registered with [gr_register_extractor()] and filled for one registered with
#'   [hr_register()].
#' @seealso [gr_register_extractor()], [gr_ingest()],
#'   `vignette("ingest")`, section "What harnessr can read"
#' @family ingest functions
#' @export
#' @examples
#' gr_extractors()
#'
#' # The formats this installation can read now.
#' gr_extractors()[, c("name", "needs", "available")]
gr_extractors <- function() {
  reg <- registry_get("extractor")
  if (!length(reg)) return(data.frame())
  do.call(rbind, lapply(reg, function(e) {
    need <- .gr_extractor_deps[[as_chr1(e$name)]] %||% character(0)
    data.frame(
      name = e$name, extensions = paste(e$extensions, collapse = ", "),
      description = e$description,
      needs = paste(need, collapse = ", "),
      available = !length(missing_extractor_deps(e$name)),
      version = as_chr1(e$version, NA_character_),
      contract = as_chr1(e$contract, NA_character_),
      stringsAsFactors = FALSE)
  }))
}

#' Find the extractor that claims an extension.
#'
#' LAST registration wins, matching [hr_register_model()]'s "registered entries
#' take precedence" rule. It is told by the number each registration is
#' stored with (registration_stamp()), since a name registered again keeps its
#' old place in the registry. Scanning forwards let the built-ins keep every
#' extension forever: `gr_register_extractor("my_pdf", "pdf", ...)` appeared to
#' succeed, showed up in `gr_extractors()`, and was then never called, because
#' the built-in `pdf` entry was reached first. An override that silently does
#' nothing is worse than one that is refused.
#' @noRd
extractor_for <- function(ext) {
  reg <- registry_get("extractor")
  claims <- Filter(function(e) tolower(ext) %in% e$extensions, reg)
  if (!length(claims)) return(NULL)
  when <- vapply(claims, function(e) as_num1(e$registered, 0), numeric(1))
  # The last of those with the highest number, for entries that have none.
  claims[[max(which(when == max(when)))]]
}

#' Normalise any extractor return value into the canonical block frame.
#' @noRd
as_blocks <- function(x) {
  if (is.character(x)) x <- data.frame(text = x, stringsAsFactors = FALSE)
  if (!is.data.frame(x)) gr_abort("An extractor must return a character vector or a data frame.")
  if (!"text" %in% names(x)) gr_abort("Extractor output needs a `text` column.")
  # A zero-row frame must short-circuit: `df$page <- NA_integer_` on 0 rows is
  # an error ("replacement has 1 row, data has 0"), not a no-op.
  if (!nrow(x)) {
    return(data.frame(text = character(0), page = integer(0), section = character(0),
                      kind = character(0), stringsAsFactors = FALSE))
  }
  x$text <- vapply(x$text, as_chr1, character(1), USE.NAMES = FALSE)
  if (!"page" %in% names(x))    x$page <- NA_integer_
  if (!"section" %in% names(x)) x$section <- NA_character_
  if (!"kind" %in% names(x))    x$kind <- "body"
  x <- x[has_content(x$text), c("text", "page", "section", "kind"), drop = FALSE]
  rownames(x) <- NULL
  x
}

# ---------------------------------------------------------------------------
# Built-in extractors
# ---------------------------------------------------------------------------

#' Read the encoding sample and contents from one decompressed stream.
#'
#' `readLines(encoding = "UTF-8")` LABELS the bytes as UTF-8; it does not
#' convert them. A latin1 or CP1252 file therefore arrived mislabelled, and the
#' first regex to touch it (`trimws()` inside `paragraphs_of()`) aborted the
#' whole ingest with "input string 1 is invalid UTF-8". Transcoding happened
#' later in `gr_ingest()`, which was already too late.
#'
#' A UTF-16 or UTF-32 file (Excel's "Unicode Text", Windows PowerShell output)
#' is decoded as such: told by its byte-order mark, by a zero in every other
#' byte, or by the charset a web server declared for it. `readLines()` cut
#' every line of one at its first zero byte and the file came out as three
#' characters, refused as empty "or cleaned too hard". A charset a server
#' declared is also used when the bytes are not valid UTF-8 (Shift_JIS, say);
#' otherwise latin1 and CP1252 are recognised as before. A UTF-8 byte-order
#' mark is dropped rather than kept as the text's first character.
#' @noRd
read_text_snapshot <- function(path) {
  # Work on a single snapshot. A compressed file's size and first bytes
  # on disk say nothing about its decoded length or byte-order mark.
  con <- gzfile(path, "rb")
  on.exit(close(con), add = TRUE)
  parts <- list()
  repeat {
    part <- readBin(con, "raw", 65536L)
    if (!length(part)) break
    parts[[length(parts) + 1L]] <- part
  }
  if (!length(parts)) return(list(bytes = raw(), head = raw(), from = NULL))
  bytes <- if (length(parts) == 1L) parts[[1L]] else do.call(c, parts)
  parts <- NULL
  head <- bytes[seq_len(min(length(bytes), 4096L))]
  bom <- byte_order_mark(head)
  from <- if (!is.null(bom)) bom$enc else utf16_by_zeros(head)
  if (is.null(from)) {
    declared <- charset_known(attr(path, "gr_charset", exact = TRUE))
    if (!is.null(declared) && !declared %in% .gr_utf8_names &&
        (any(bytes == as.raw(0)) || !validUTF8(rawToChar(bytes)))) from <- declared
  }
  if (!is.null(bom)) bytes <- bytes[-seq_len(bom$n)]
  if (!is.null(from) && !from %in% .gr_utf8_names) {
    # Only a zero after decoding is a NUL. Keep the decoded result raw
    # until this check because R strings cannot contain a NUL.
    check_wide_text_end(bytes, from)
    # U+FFFD as bytes with no mark: in a C locale iconv() writes a marked one
    # as "<U+FFFD>".
    decoded <- iconv(list(bytes), from = from, to = "UTF-8", sub = rawToChar(as.raw(c(0xef, 0xbf, 0xbd))),
                     toRaw = TRUE)[[1L]]
    if (!is.null(decoded)) bytes <- decoded
  }
  list(bytes = bytes, head = head, from = from)
}

#' Check the final code unit before iconv, whose treatment of truncated
#' input varies by platform. The bytes are already decompressed and the
#' byte-order mark has been removed.
#' @noRd
check_wide_text_end <- function(bytes, from) {
  enc <- toupper(gsub("[-_]", "", from))
  if (!enc %in% c("UTF16", "UTF16LE", "UTF16BE", "UTF32", "UTF32LE", "UTF32BE")) {
    return(invisible(NULL))
  }
  n <- length(bytes)
  unit <- if (startsWith(enc, "UTF16")) 2L else 4L
  if (n %% unit) {
    gr_abort(sprintf("The %s text ends after %d of the %d bytes in its final code unit.",
                     from, n %% unit, unit), class = "gr_incomplete_encoding")
  }
  if (unit == 2L && n >= 2L) {
    little <- endsWith(enc, "LE")
    if (enc == "UTF16") {
      # A declared UTF-16 without a BOM uses iconv's default byte order.
      letter <- iconv(list(as.raw(c(65L, 0L))), from, "UTF-8", toRaw = TRUE)[[1L]]
      little <- identical(letter, charToRaw("A"))
    }
    high_byte <- as.integer(bytes[if (little) n else n - 1L])
    if (high_byte >= 0xD8L && high_byte <= 0xDBL) {
      gr_abort(sprintf("The %s text ends with an incomplete surrogate pair.", from),
               class = "gr_incomplete_encoding")
    }
  }
  invisible(NULL)
}

#' Read lines only after checking the decoded bytes for embedded NULs.
#' @noRd
read_text_lines <- function(path, opts = list()) {
  bytes <- read_text_snapshot(path)$bytes
  if (!length(bytes)) return(character(0))
  n <- sum(bytes == as.raw(0))
  if (n > 0) {
    what <- sprintf("%d NUL character%s", n, if (n == 1L) "" else "s")
    if (extract_opt(opts, "nul_bytes", c("error", "remove"), strict = TRUE) == "error") {
      gr_abort(sprintf(paste0("The text contains %s. Removing NUL characters can join words or ",
                              "digits. Check the file or set cleaner_opts = list(nul_bytes = ",
                              '"remove") in gr_ingest_spec().'), what),
               class = "gr_embedded_nul", count = n)
    }
    gr_warn(sprintf("Removed %s from the text. Check for joined words or digits.", what),
            class = "gr_embedded_nul", count = n)
    bytes <- bytes[bytes != as.raw(0)]
  }
  # Convert each line separately to preserve the existing treatment of
  # files that mix UTF-8 and single-byte encodings.
  input <- rawConnection(bytes)
  on.exit(close(input), add = TRUE)
  to_utf8(readLines(input, warn = FALSE))
}

#' Names under which a charset is UTF-8, or read as it (ASCII is a subset).
#' @noRd
.gr_utf8_names <- c("utf-8", "us-ascii", "ascii")

#' The encoding a byte-order mark at the start of `head` gives, and how many
#' bytes the mark is; NULL when there is none.
#' @noRd
byte_order_mark <- function(head) {
  starts <- function(b) length(head) >= length(b) && identical(head[seq_along(b)], as.raw(b))
  if (starts(c(0xff, 0xfe, 0x00, 0x00))) return(list(enc = "UTF-32LE", n = 4L))
  if (starts(c(0x00, 0x00, 0xfe, 0xff))) return(list(enc = "UTF-32BE", n = 4L))
  if (starts(c(0xef, 0xbb, 0xbf))) return(list(enc = "UTF-8", n = 3L))
  if (starts(c(0xff, 0xfe))) return(list(enc = "UTF-16LE", n = 2L))
  if (starts(c(0xfe, 0xff))) return(list(enc = "UTF-16BE", n = 2L))
  NULL
}

#' UTF-16 with no byte-order mark, told by where its zero bytes fall: text in
#' a Latin script has one in nearly every other byte, and the bytes between
#' are characters of text. A binary file has zeros anywhere (a Word 97 file's
#' header has them in every other byte for a while), so a short sample, or one
#' whose other bytes are not text, is not taken for it. NULL when the bytes do
#' not look like it.
#' @noRd
utf16_by_zeros <- function(head) {
  n <- length(head) - length(head) %% 2L
  if (n < 32L) return(NULL)
  odd <- head[seq(1L, n, 2L)]
  even <- head[seq(2L, n, 2L)]
  text <- function(b) {
    b <- as.integer(b)
    mean(b %in% c(9L, 10L, 13L) | (b >= 32L & b <= 126L) | b >= 160L) >= 0.9
  }
  zero <- as.raw(0)
  if (mean(even == zero) >= 0.9 && mean(odd == zero) <= 0.02 && text(odd)) return("UTF-16LE")
  if (mean(odd == zero) >= 0.9 && mean(even == zero) <= 0.02 && text(even)) return("UTF-16BE")
  NULL
}

#' A declared charset, lower-cased, when iconv can convert from it; else NULL.
#' @noRd
charset_known <- function(x) {
  x <- lower_text(trimws(gsub("[\"']", "", as_chr1(x, ""))))
  if (!nzchar(x)) return(NULL)
  if (x %in% c("utf8", "unicode-1-1-utf-8")) x <- "utf-8"
  # As browsers do: a page labelled latin1 is Windows-1252, whose curly quotes
  # and dashes latin1 reads as control characters.
  if (x %in% c("iso-8859-1", "iso8859-1", "iso_8859-1", "latin1", "l1", "cp819")) {
    x <- "windows-1252"
  }
  ok <- tryCatch({ iconv("", x, "UTF-8"); TRUE }, error = function(e) FALSE,
                 warning = function(w) FALSE)
  if (ok) x else NULL
}

#' The encoding to parse an HTML page's bytes in.
#'
#' A byte-order mark first. Then UTF-8 when the bytes are valid UTF-8: text in
#' any other encoding almost never is, and a page saved as UTF-8 under an old
#' declaration is read right. A page that says it is UTF-8 and names no other
#' charset, but holds a byte that is not, is UTF-8 all the same (`mend`: see
#' mend_utf8()): one stray byte sent the whole page to Windows-1252, and every
#' accented letter on it came out as two characters. Then the charset the server declared (`declared`,
#' from the Content-Type), then the page's own `<meta>` or XML declaration,
#' then UTF-16 told by its zero bytes, and failing all of those Windows-1252,
#' which is what a browser assumes. Left to itself, libxml2 read every page as
#' UTF-8 whatever it declared, so a Windows-1252 page lost every accented
#' letter, micro sign, dash and curly quote to U+FFFD.
#'
#' A page's own declaration of UTF-16 or UTF-32 is not believed when the page
#' holds no zero byte: one that can be read as ASCII shows that it is neither.
#' Such a page is taken for UTF-8, as a browser takes it. A server's
#' declaration stands, since a UTF-16 page in Chinese can hold no zero byte.
#' @noRd
html_encoding <- function(bytes, declared = NULL) {
  head <- bytes[seq_len(min(length(bytes), 8192L))]
  bom <- byte_order_mark(head)
  zero <- any(bytes == as.raw(0))
  if (!is.null(bom)) {
    if (identical(bom$enc, "UTF-8") && !zero && !validUTF8(rawToChar(bytes))) bom$mend <- TRUE
    return(bom)
  }
  if (!zero && validUTF8(rawToChar(bytes))) return(list(enc = "UTF-8", n = 0L))
  txt <- rawToChar(head[head != as.raw(0)])
  own <- function(pattern) {
    m <- regmatches(txt, regexpr(pattern, txt, ignore.case = TRUE, perl = TRUE, useBytes = TRUE))
    if (length(m)) sub("^.*=[[:space:]]*[\"']?", "", m, perl = TRUE, useBytes = TRUE)
  }
  meta <- own("<meta[^>]*charset[[:space:]]*=[[:space:]]*[\"']?[A-Za-z0-9._:-]+")
  xml <- own("<\\?xml[^>]*encoding[[:space:]]*=[[:space:]]*[\"']?[A-Za-z0-9._:-]+")
  says_utf8 <- FALSE
  wide <- "^(utf-?(16|32)|ucs-?[24]|unicode|iso-10646)"
  if (!zero) {
    if (!is.null(meta) && grepl(wide, meta, ignore.case = TRUE)) meta <- "utf-8"
    if (!is.null(xml) && grepl(wide, xml, ignore.case = TRUE)) xml <- "utf-8"
  }
  for (cs in c(declared, meta, xml)) {
    cs <- charset_known(cs)
    if (identical(cs, "utf-8")) says_utf8 <- TRUE
    if (!is.null(cs) && !cs %in% .gr_utf8_names) return(list(enc = cs, n = 0L))
  }
  if (zero) {
    u <- utf16_by_zeros(head)
    if (!is.null(u)) return(list(enc = u, n = 0L))
  }
  if (says_utf8 && !zero) return(list(enc = "UTF-8", n = 0L, mend = TRUE))
  list(enc = "windows-1252", n = 0L)
}

#' The bytes of a page that is UTF-8 but for some of them, as valid UTF-8.
#'
#' Read piece by piece, as a text file is read line by line: a piece that is
#' valid stays, and one that is not is read as Windows-1252 (to_utf8()). So a
#' page that says UTF-8 and is Windows-1252 throughout is read right too. A
#' piece ends at a tag as well as at a line's end, since a page may be written
#' on one line.
#' @noRd
mend_utf8 <- function(bytes) {
  piece <- cumsum(bytes %in% charToRaw("<\n"))
  text <- vapply(split(bytes, piece), rawToChar, character(1), USE.NAMES = FALSE)
  charToRaw(paste(to_utf8(text), collapse = ""))
}

#' A setting an extractor reads: an entry of the spec, or of its
#' `cleaner_opts`, the named list a caller can put any entry in. The first of
#' `choices` is the default; a value that is none of them warns and uses it.
#' @noRd
extract_opt <- function(opts, name, choices, strict = FALSE) {
  v <- opts[[name, exact = TRUE]]
  if (is.null(v)) {
    more <- opts[["cleaner_opts", exact = TRUE]]
    if (is.list(more)) v <- more[[name, exact = TRUE]]
  }
  if (is.null(v)) return(choices[1])
  # Dropping characters requires an explicit choice. Taking the first
  # usable value from a vector can accidentally opt a caller in.
  if (strict && (!is.character(v) || length(v) != 1L || is.na(v) || !v %in% choices)) {
    gr_abort(sprintf("Set `%s` to one of %s.", name, paste(dQuote(choices), collapse = ", ")),
             class = "gr_bad_setting")
  }
  v <- as_chr1(v, "")
  if (v %in% choices) return(v)
  gr_warn(sprintf("`%s` must be one of %s; using \"%s\".", name,
                  paste0("\"", choices, "\"", collapse = ", "), choices[1]),
          class = "gr_bad_setting")
  choices[1]
}

#' Plain text as blocks, one per paragraph.
#'
#' A tab separated file (`.tsv`) is a table, and its tabs are the edges of the
#' cells. Read as running text, the default cleaning made every run of tabs one
#' space: a cell of two words ran into the next, and an empty cell vanished, so
#' the values after it moved one column to the left and nothing said so. Its
#' rows are read as table rows instead (see `tab_table_blocks()`).
#'
#' `tab_cells`, an entry of the spec's `cleaner_opts`, says which files are
#' read that way: "tsv" (the default) only a file whose name ends in .tsv,
#' "always" any plain text file with tabs inside its lines, and "never" none,
#' as before.
#' @noRd
extract_txt <- function(path, opts) {
  lines <- read_text_lines(path, opts)
  mode <- extract_opt(opts, "tab_cells", c("tsv", "always", "never"))
  tsv <- identical(tolower(tools::file_ext(as_chr1(path, ""))), "tsv")
  if ((identical(mode, "always") || (identical(mode, "tsv") && tsv)) &&
      any(grepl("\t", lines, fixed = TRUE, useBytes = TRUE))) {
    return(as_blocks(tab_table_blocks(lines, indent = !tsv)))
  }
  as_blocks(data.frame(text = paragraphs_of(paste(lines, collapse = "\n")),
                       stringsAsFactors = FALSE))
}

#' The lines of a tab separated text as blocks.
#'
#' A line with a tab is a row: its cells are joined with " | ", the form the
#' rows of an HTML or Word table take, and an empty cell stays as an empty
#' field between two dividers. Each row is its own block of kind `table`, as
#' the rows of an HTML or Word table are, so a long table is cut between rows
#' and each chunk names the rows it holds. Rows in an unbroken run of table
#' blocks are numbered as one table. Lines without a tab (a title above the
#' table, a note under it) are `body` and are grouped into paragraphs: a blank
#' line, or a line of nothing but tabs and spaces, ends a paragraph.
#'
#' With `indent` (a text file that is not a .tsv), tabs at the start of a line
#' are its indentation and those at its end are stray, so only the tabs
#' between two pieces of text divide cells.
#' @noRd
tab_table_blocks <- function(lines, indent = FALSE) {
  empty <- data.frame(text = character(0), kind = character(0), stringsAsFactors = FALSE)
  if (!length(lines)) return(empty)
  lines <- mark_utf8(strsplit(normalise_newlines(paste(lines, collapse = "\n")), "\n",
                              fixed = TRUE)[[1]])
  blank <- !has_visible(lines)
  if (indent) lines <- sub("[ \t]+$", "", lines, perl = TRUE)
  row <- !blank & grepl(if (indent) "[^ \t][ \t]*\t" else "\t", lines, perl = TRUE)
  if (indent) {
    lead <- regmatches(lines[row], regexpr("^[ \t]*", lines[row], perl = TRUE))
    rest <- substring(lines[row], nchar(lead) + 1L)
    lines[row] <- paste0(lead, gsub(" *\t *", " | ", rest, perl = TRUE))
  } else {
    lines[row] <- sub(" +$", "", gsub(" *\t *", " | ", lines[row], perl = TRUE), perl = TRUE)
  }
  n <- length(lines)
  what <- ifelse(blank, 0L, ifelse(row, 2L, 1L))
  # A row always starts a block; a body line starts one after a blank line
  # or a row.
  starts <- !blank & (row | what != c(0L, what[-n]))
  if (!any(starts)) return(empty)
  id <- cumsum(starts)[!blank]
  text <- vapply(split(lines[!blank], id), paste, character(1), collapse = "\n",
                 USE.NAMES = FALSE)
  data.frame(text = mark_utf8(sub("[ \t]+$", "", text, perl = TRUE)),
             kind = ifelse(row[starts], "table", "body"), stringsAsFactors = FALSE)
}

#' Marks put round the text of a superscript or a subscript while a paragraph
#' is put together, and taken out again by `resolve_scripts()`. Private use
#' characters, which no text is written in.
#' @noRd
.gr_script_marks <- c(sup_open = "\uf8f0", sup_close = "\uf8f1",
                      sub_open = "\uf8f2", sub_close = "\uf8f3")

#' The mark put where a number written as a fraction, a script or a formula
#' starts or ends, while a paragraph is put together. A number on the other
#' side of it is another number. Private use, as the script marks are.
#' @noRd
.gr_number_edge <- "\uf8f4"

#' Takes out the marks of `.gr_number_edge`, leaving a space where one stands
#' between two numbers: "2" and the fraction 1/2 is "2 1/2", not "21/2", and
#' 1/2 and "3 mg" is "1/2 3 mg", not "1/23 mg". Done on the joined text, so it
#' does not matter what wraps the fraction or which side of it the number is.
#' @noRd
keep_numbers_apart <- function(s) {
  if (!grepl(.gr_number_edge, s, fixed = TRUE)) return(s)
  s <- gsub(paste0("(?<=[0-9])", .gr_number_edge, "+(?=\\.?[0-9])"), " ", s, perl = TRUE)
  gsub(.gr_number_edge, "", s, fixed = TRUE)
}

#' Superscripts and subscripts as text that still says what they are.
#'
#' Word and HTML set a superscript by markup, and the text alone loses it:
#' "5 x 10" and a superscript 6 read "5 x 106", "2" and a superscript 10 read
#' "210", and a footnote mark after "482" reads "4821". Each is a number the
#' document never gave, and the quote check then found it in the text. So the
#' text between the marks the extractors leave (`.gr_script_marks`) is written
#' as follows.
#'
#' A superscript with a digit in it:
#'   - a whole number, signed or not, or a list or range of them (footnote
#'     marks "1,2", "3-5"): the Unicode superscript digits and signs, which is
#'     what the page shows, and which the number readers and the quote check
#'     already read as an exponent after "10" and a footnote mark elsewhere;
#'   - anything else that starts with a letter, a digit or a sign ("2n",
#'     "n+1", "0.5"): "^" and the text, in brackets when it is more than
#'     letters and digits, as `docx_math_text()` writes an equation's;
#'   - text already in brackets ("[1]", "(2)") is left as it is.
#' A superscript with no digit (the "st" of "1st", a trade mark, a dagger) is
#' left as it is too: it cannot make a number.
#'
#' A subscript is written the same way, with Unicode subscripts and "_", but
#' only where it touches a digit before or after it, where joining the two
#' makes a different number. Elsewhere it is joined as before ("H2O", "CO2",
#' "FEV1", "IC50"), which is how such names are written in plain text and
#' searched for.
#' @noRd
resolve_scripts <- function(s) {
  m <- .gr_script_marks
  any_mark <- paste0("[", m[["sup_open"]], "-", m[["sub_close"]], "]")
  hit <- grepl(any_mark, s, perl = TRUE)
  if (!any(hit)) return(s)
  x <- s[hit]
  # Runs of one kind next to each other are one script: Word cuts a run
  # wherever the formatting or the editing history changes.
  x <- gsub(paste0(m[["sup_close"]], m[["sup_open"]], "|", m[["sub_close"]], m[["sub_open"]]),
            "", x, perl = TRUE)
  inner <- paste0("[^", m[["sup_open"]], "-", m[["sub_close"]], "]*")
  digits <- "0123456789+\u2212-"
  rewrite <- function(x, pattern, to, caret) {
    at <- gregexpr(pattern, x, perl = TRUE)
    regmatches(x, at) <- lapply(regmatches(x, at), function(found) {
      if (!length(found)) return(found)
      body <- substr(found, 2L, nchar(found) - 1L)
      core <- trimws(body)
      out <- body
      whole <- grepl("^[-+\u2212]?[0-9]+(?:\\s*[,;\u2013-]\\s*[0-9]+)*$", core, perl = TRUE)
      # The sign in front is the script's own; a hyphen between two numbers
      # of a list is a range and stays a hyphen.
      sign <- ifelse(whole & grepl("^[-+\u2212]", core, perl = TRUE), substr(core, 1L, 1L), "")
      tail <- substring(core, nchar(sign) + 1L)
      out[whole] <- paste0(chartr(digits, to, sign[whole]),
                           chartr("0123456789", substr(to, 1L, 10L), tail[whole]))
      other <- !whole & grepl("[0-9]", core, perl = TRUE) &
        grepl("^[\\p{L}\\p{N}+\u2212-]", core, perl = TRUE)
      bare <- grepl("^[\\p{L}\\p{N}.]+$", core, perl = TRUE)
      out[other] <- paste0(caret, ifelse(bare[other], core[other], paste0("(", core[other], ")")))
      # The spaces the markup held round the script are kept.
      changed <- whole | other
      out[changed] <- paste0(sub("(?s)[^ \n].*$", "", body[changed], perl = TRUE), out[changed],
                             sub("(?s)^.*[^ \n]", "", body[changed], perl = TRUE))
      out
    })
    x
  }
  x <- rewrite(x, paste0(m[["sup_open"]], inner, m[["sup_close"]]),
               "\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079\u207a\u207b\u207b", "^")
  sub_run <- paste0(m[["sub_open"]], inner, m[["sub_close"]])
  x <- rewrite(x, paste0("(?<=\\p{Nd})", sub_run, "|", sub_run, "(?=\\p{Nd})"),
               "\u2080\u2081\u2082\u2083\u2084\u2085\u2086\u2087\u2088\u2089\u208a\u208b\u208b", "_")
  # What is left is a subscript away from any digit, read as plain text, and
  # a mark whose pair fell in another block.
  s[hit] <- gsub(any_mark, "", x, perl = TRUE)
  s
}

#' Markdown (and R Markdown, Quarto) as blocks, read line by line.
#'
#' A heading line is a block of its own, and the `section` of what follows it.
#' A fenced code block (``` or ~~~) is one `code` block, blank lines and all,
#' and a `#` line inside it is code, not a heading. Cutting the text into
#' paragraphs first and then asking whether each one was a heading missed a
#' heading with text on the very next line ("## Methods" / "We randomised..."),
#' which stayed in the section before it, and took an R comment standing alone
#' in a chunk ("# Fit the model") for a heading that relabelled the rest of the
#' report.
#' @noRd
extract_md <- function(path, opts) {
  lines <- read_text_lines(path, opts)
  n <- length(lines)
  if (!n) return(as_blocks(data.frame(text = character(0))))
  # Fences first: which lines open or close one. A closing fence is the
  # opener's character, at least as long, with nothing after it; a backtick
  # fence's info string has no backticks. An unclosed fence runs to the end.
  fence_at <- regexpr("^ {0,3}(`{3,}|~{3,})", lines, perl = TRUE)
  in_code <- logical(n)
  opens <- logical(n)
  open <- NULL
  fence_end <- fence_at + attr(fence_at, "match.length") - 1L
  for (i in which(fence_at > 0L)) {
    mark <- trimws(substr(lines[i], fence_at[i], fence_end[i]))
    rest <- substring(lines[i], fence_end[i] + 1L)
    if (is.null(open)) {
      if (startsWith(mark, "`") && grepl("`", rest, fixed = TRUE)) next
      open <- list(at = i, mark = mark)
      opens[i] <- TRUE
    } else if (substr(mark, 1L, 1L) == substr(open$mark, 1L, 1L) &&
               nchar(mark) >= nchar(open$mark) && !nzchar(trimws(rest))) {
      in_code[open$at:i] <- TRUE
      open <- NULL
    }
  }
  if (!is.null(open)) in_code[open$at:n] <- TRUE
  blank <- !in_code & !nzchar(trimws(lines))
  heading <- !in_code & grepl("^ {0,3}#{1,6}[ \t]+[^ \t]", lines, perl = TRUE)
  # A block starts at a fence that opens, at a heading, and at the first line
  # of prose after a blank line, a heading or a code block.
  prev <- function(x) c(TRUE, x[-n])
  starts <- (in_code & opens) |
    (!in_code & !blank & (heading | prev(blank) | prev(heading) | prev(in_code)))
  keep <- !blank
  id <- cumsum(starts)[keep]
  text <- vapply(split(lines[keep], id), paste, character(1), collapse = "\n")
  text <- sub("[ \t\n]+$", "", text)
  first <- which(keep & starts)
  # Prose loses the indent of its first line, as it did when cut into
  # paragraphs; code keeps it.
  text[!in_code[first]] <- sub("^[ \t]+", "", text[!in_code[first]])
  kind <- ifelse(in_code[first], "code",
                 ifelse(heading[first], "heading",
                        ifelse(grepl("^\\s*\\|.*\\|", text), "table", "body")))
  # Each block carries the last heading at or above it, the closing #s of a
  # heading ("## Methods ##") left out.
  title <- trimws(sub("[ \t]+#+$", "", sub("^ {0,3}#+[ \t]+", "", text)))
  last <- cummax(ifelse(kind == "heading", seq_along(kind), 0L))
  section <- ifelse(last > 0L, title[pmax(last, 1L)], NA_character_)
  out <- as_blocks(data.frame(text = unname(text), section = unname(section), kind = kind,
                              stringsAsFactors = FALSE))
  # Which prose blocks started four or more spaces (or a tab) in: in Markdown
  # an indented code block or the rest of a list item, never a heading. The
  # indent is taken off above, so gr_ingest() hands this to the cleaners as
  # `.indented` (the `references` cleaner reads it). Every block has content,
  # so as_blocks() kept them all and this lines up with its rows.
  indented <- !in_code[first] & grepl("^(?: {4}| {0,3}\t)", lines[first], perl = TRUE)
  if (length(indented) == nrow(out)) attr(out, "gr_indented") <- unname(indented)
  out
}

#' @noRd
extract_html <- function(path, opts) {
  if (!requireNamespace("xml2", quietly = TRUE)) {
    gr_abort("Reading HTML needs the 'xml2' package.", class = "gr_missing_dep")
  }
  bytes <- readBin(path, "raw", file.info(path)$size)
  if (!length(bytes)) return(as_blocks(data.frame(text = character(0))))
  enc <- html_encoding(bytes, attr(path, "gr_charset", exact = TRUE))
  if (enc$n) bytes <- bytes[-seq_len(enc$n)]
  if (isTRUE(enc$mend)) bytes <- mend_utf8(bytes)
  mode <- as_chr1(opts[["hidden_text", exact = TRUE]], "off")
  # Some libxml2 builds replace a form-feed reference with a non-space.
  # CSS treats form feeds as line feeds. Keep the substitution inside
  # quoted style attributes and leave the page's other bytes alone.
  if (!identical(mode, "off") && !any(bytes == as.raw(0))) {
    page <- rawToChar(bytes)
    ff <- "&#(?:0*12|[xX]0*[cC]);"
    if (grepl(ff, page, perl = TRUE, useBytes = TRUE)) {
      pattern <- "(?i)[\\t\\r\\n\\f ]style\\s*=\\s*(?:\"[^\"]*\"|'[^']*')"
      at <- gregexpr(pattern, page, perl = TRUE, useBytes = TRUE)
      styles <- regmatches(page, at)[[1L]]
      if (length(styles)) {
        regmatches(page, at) <- list(gsub(ff, "&#10;", styles, perl = TRUE, useBytes = TRUE))
        bytes <- charToRaw(page)
      }
    }
  }
  # An encoding libxml2 cannot use, or bytes it will not take in that one, are
  # read as a browser would read them instead.
  doc <- NULL
  for (e in unique(c(enc$enc, "windows-1252", "ISO-8859-1"))) {
    doc <- tryCatch(xml2::read_html(bytes, encoding = e), error = function(err) NULL)
    if (!is.null(doc)) break
  }
  if (is.null(doc)) doc <- xml2::read_html(bytes)
  # Not content: code, styling, page chrome by the package's long-standing
  # choice, what shows only without scripts, the choices of a drop-down, and the
  # reading set over a word (<rt>), which would be joined to the word.
  xml2::xml_remove(xml2::xml_find_all(doc, paste0(
    "//script|//style|//nav|//footer|//noscript|//template|//svg|//select|//rt|//rp")))
  hidden <- if (!identical(mode, "off")) html_hidden_nodes(doc, mode)
  out <- as_blocks(html_blocks(doc, scripts = extract_opt(opts, "scripts", c("mark", "plain"))))
  if (!is.null(hidden)) attr(out, "gr_hidden") <- hidden
  out
}

#' Elements a browser starts on a line of their own. Text anywhere else (in a
#' span, a link, or straight inside a div) runs on with the text around it.
#' @noRd
.gr_html_block_tags <- c(
  "address", "article", "aside", "blockquote", "body", "caption", "center", "dd", "details",
  "dialog", "dir", "div", "dl", "dt", "fieldset", "figcaption", "figure", "form", "h1", "h2",
  "h3", "h4", "h5", "h6", "header", "hgroup", "hr", "legend", "li", "main", "menu", "ol", "p",
  "pre", "section", "summary", "table", "tbody", "td", "tfoot", "th", "thead", "tr", "ul")

#' The blocks of a parsed HTML page, in reading order.
#'
#' Reading a fixed list of tags (h1-h4, p, li, pre, td, blockquote) and the
#' whole text of each lost text that sat straight in a div, span or section
#' (how most pages are built) and every th and h5/h6; read a p inside an li,
#' blockquote or td twice, once through its parent; ran words either side of a
#' <br> together; and made each table cell a block of its own, a value apart
#' from its label.
#'
#' So the page is walked in document order instead. Each block-level element
#' ends the run of text before it and starts a new one, so nothing is read
#' twice and nothing between block tags is lost. Whitespace in the source is
#' layout and collapses to one space; a <br> is a line break. A heading is a
#' `heading` block and the `section` of what follows it. A table is one block
#' per row, `table`, its cells joined with " | ", with a table inside a cell read
#' as rows of its own after the row that holds it, as the Word extractor does.
#' A table that lays out the page rather than holding data is read as the rest
#' of the page is; see `is_layout` below. A cell over several columns or rows
#' keeps the ones after it in their columns (table_grid()).
#'
#' The text of a <sup> or a <sub> is read as a superscript or a subscript, see
#' `resolve_scripts()`: read as plain text, "5 x 10<sup>6</sup>" was "5 x 106".
#' `scripts = "plain"` reads it as plain text, as before. A MathML formula is
#' read as one line that says its structure (mathml_text()).
#' @noRd
html_blocks <- function(doc, scripts = "mark") {
  blocks <- .gr_html_block_tags
  scripts <- !identical(scripts, "plain")
  # Whether any script was met, and whether the walk is inside one: a script
  # inside another is part of the outer one.
  scripted <- FALSE; in_script <- FALSE
  is_script <- function(nm) {
    scripts && !in_script && (identical(nm, "sup") || identical(nm, "sub"))
  }
  script <- function(nm, pieces, read) {
    scripted <<- TRUE; in_script <<- TRUE
    pieces$add(.gr_script_marks[[paste0(nm, "_open")]])
    read()
    pieces$add(.gr_script_marks[[paste0(nm, "_close")]])
    in_script <<- FALSE
  }
  is_math <- function(nm) identical(nm, "math") || endsWith(nm, ":math")
  # Never run on to a number before or after it: "2" and the formula 1/2 are
  # "2 1/2". squish() takes the marks out.
  add_math <- function(run, node) {
    s <- mathml_text(node)
    if (nzchar(s)) run$add(paste0(.gr_number_edge, s, .gr_number_edge))
  }
  # Looked up once: xml_find_all() otherwise collects the namespaces by walking
  # the whole page on every call, once per table row.
  ns <- xml2::xml_ns(doc)
  find <- function(x, xpath) xml2::xml_find_all(x, xpath, ns)
  # Grown by doubling, as in docx_blocks(): appending one block at a time copies
  # the vectors every time.
  size <- 64L; n <- 0L
  text <- character(size); section <- character(size); kind <- character(size)
  current <- NA_character_
  emit <- function(t, k) {
    # Read first: reading the text is what finds the scripts in it.
    force(t)
    if (scripted) t <- trimws(resolve_scripts(t))
    if (!nzchar(t)) return(invisible(NULL))
    if (n == size) {
      size <<- size * 2L
      length(text) <<- size; length(section) <<- size; length(kind) <<- size
    }
    n <<- n + 1L
    text[n] <<- t
    if (identical(k, "heading")) current <<- t
    section[n] <<- current
    kind[n] <<- k
  }
  squish <- function(s) {
    s <- keep_numbers_apart(s)
    s <- gsub(" *\n *", "\n", gsub(" {2,}", " ", s, perl = TRUE), perl = TRUE)
    trimws(s)
  }
  source_text <- function(node) gsub("[ \t\r\n\f]+", " ", xml2::xml_text(node), perl = TRUE)

  # The code in a <pre>, its line breaks as "\n". A page saved with Windows line
  # endings keeps the "\r" under some versions of libxml2 and not others.
  pre_text <- function(node) trimws(gsub("\r\n?", "\n", xml2::xml_text(node), perl = TRUE))

  # All the text under a node on one line, block boundaries and line breaks
  # read as spaces: for a heading, a caption, or a table cell. A table inside
  # a cell is left to read_table(), which reads it after the row. A <pre> keeps
  # its line breaks, as it does outside a table: they are part of the code.
  flat_text <- function(node) {
    segs <- text_pieces(); run <- text_pieces()
    close_run <- function() {
      s <- run$take()
      if (nzchar(s)) s <- squish(s)
      if (nzchar(s)) segs$add(s)
    }
    rec <- function(nd) {
      for (ch in xml2::xml_contents(nd)) {
        ty <- xml2::xml_type(ch)
        if (identical(ty, "text")) {
          run$add(source_text(ch))
        } else if (identical(ty, "element")) {
          nm <- tolower(xml2::xml_name(ch))
          if (identical(nm, "table")) next
          if (is_math(nm)) {
            add_math(run, ch)
            next
          }
          if (identical(nm, "pre")) {
            close_run()
            code <- pre_text(ch)
            if (nzchar(code)) segs$add(code)
            next
          }
          if (identical(nm, "br") || nm %in% blocks) run$add(" ")
          if (is_script(nm)) script(nm, run, function() rec(ch)) else rec(ch)
          if (nm %in% blocks) run$add(" ")
        }
      }
    }
    rec(node)
    close_run()
    segs$take(" ")
  }

  # A table that lays out a page rather than holding data. Pages built on a
  # layout table (older sites, HTML e-mail, generated reports) put the
  # whole article in one cell, and reading that row by row made it one "table"
  # block with no headings, no sections and no paragraph breaks. A data
  # table's cells hold values, and keep the row format even when a value is
  # written as a <p> or two, or a cell holds a heading.
  #
  # What a cell holds is counted in paragraphs: the innermost block elements
  # in it, with a list or a table inside it counted as one. A cell of two or
  # more holds page content. A layout is then:
  #   * a table of one cell holding anything, but not a lone heading when
  #     the table sits in a cell of a data table, where it is a value too;
  #   * a stack of rows (at most one of them split into several cells, and
  #     no header cells) with a cell of page content, or with a layout table
  #     (a heading beside other content in one cell) inside one of its cells:
  #     a banner row, a navigation and content row, and a footer row;
  #   * a grid (any other table) only when one cell holds a heading beside
  #     other content and at least half of the table's text: the article.
  # A heading on its own in a cell (a header row styled as headings, the
  # label of a group of rows) is a value. Taking any heading for a layout
  # split such data tables into one block per cell, a value apart from its
  # label, and made the last header cell the section of the page after the
  # table; a single row whose cells each held one <p> was split the same way.
  # Headings in the header cells, the caption, or a table inside a cell of a
  # grid say nothing about the table around them.
  #
  # A grid laid out without such a heading (a logo and a search box above a
  # navigation and content row, say) is still read row by row: it cannot be
  # told from a data table whose cells hold paragraphs.
  heading_names <- paste0("h", 1:6)
  unit_names <- c("p", "div", "section", "article", "center", "header", "main", "aside", "figure",
                  "form", "fieldset", "address", "blockquote", "pre", heading_names)
  whole_names <- c("ul", "ol", "dl", "table")
  any_of <- function(nm) paste0("self::", nm, collapse = " or ")
  # The paragraphs of a cell of the table at nesting `%1$d`, relative to the
  # cell: its innermost blocks, not inside a list, and a list or a table
  # inside it whole.
  cell_paras <- paste0(
    ".//*[", any_of(c(unit_names, whole_names)), "][count(ancestor::table) = %1$d]",
    "[not(ancestor::*[", any_of(c("ul", "ol", "dl")), "][count(ancestor::table) = %1$d])]",
    "[", any_of(whole_names), " or not(.//*[", any_of(c(unit_names, whole_names)), "])]")
  # The cells, at that nesting, that hold two paragraphs or more; and the data
  # cells among them with a heading.
  crowded_xpath <- paste0(".//*[self::td or self::th][count(ancestor::table) = %1$d]",
                          "[count(", cell_paras, ") > 1]")
  crowded_heading_xpath <- paste0(".//td[count(ancestor::table) = %1$d]",
                                  "[.//*[", any_of(heading_names), "][count(ancestor::table) = %1$d]]",
                                  "[count(", cell_paras, ") > 1]")
  deep_heading_xpath <- paste0(".//*[", any_of(heading_names), "][count(ancestor::table) > %d]")
  block_xpath <- paste0(".//*[", any_of(c(setdiff(unit_names, heading_names), whole_names)),
                        "][not(ancestor::caption)]")
  any_heading_xpath <- paste0(".//*[", any_of(heading_names), "][not(ancestor::caption)]")
  text_size <- function(node) nchar(gsub("\\s+", "", xml2::xml_text(node), perl = TRUE))
  # Each query below is a single pass over the table. Grouping the paragraphs
  # by the path of their cell instead was quadratic in the number of rows:
  # libxml2 finds a node's path by counting the siblings before it.
  is_layout <- function(tbl, cells, level, in_data) {
    n_cells <- sum(lengths(cells))
    if (!n_cells) return(FALSE)
    if (n_cells == 1L) {
      return(length(find(tbl, block_xpath)) > 0L ||
               length(find(tbl, sprintf(crowded_xpath, level))) > 0L ||
               (!in_data && length(find(tbl, any_heading_xpath)) > 0L))
    }
    if (sum(lengths(cells) > 1L) <= 1L &&
        !length(find(tbl, sprintf(".//th[count(ancestor::table) = %d]", level)))) {
      if (length(find(tbl, sprintf(crowded_xpath, level)))) return(TRUE)
      # A layout table in one of the cells: a heading in a table inside it,
      # beside other content in its cell.
      deep <- find(tbl, sprintf(deep_heading_xpath, level))
      for (lv in sort(unique(xml2::xml_find_num(deep, "count(ancestor::table)")))) {
        if (length(find(tbl, sprintf(crowded_heading_xpath, lv)))) return(TRUE)
      }
      return(FALSE)
    }
    held <- find(tbl, sprintf(crowded_heading_xpath, level))
    length(held) > 0L && any(2L * text_size(held) >= text_size(tbl))
  }

  stray_xpath <- paste0(
    "(./node()[not(self::tr or self::thead or self::tbody or self::tfoot or self::caption ",
    "or self::colgroup or self::col)] | ",
    "./*[self::thead or self::tbody or self::tfoot]/node()[not(self::tr)] | ",
    ".//tr[count(ancestor::table) = %d]/node()[not(self::td or self::th or .//table or ",
    "self::table)])",
    "[not(self::text()) or normalize-space(.) != '']",
    "[not(.//*[(self::tr or self::td or self::th) and count(ancestor::table) = %d])]")

  read_table <- function(tbl, in_data = FALSE) {
    # Rows and cells of THIS table, however thead/tbody wrap them, and not
    # those of a table nested in one of its cells.
    level <- length(find(tbl, "ancestor-or-self::table"))
    rows <- find(tbl, sprintf(".//tr[count(ancestor::table) = %d]", level))
    cell_xpath <- sprintf(".//*[self::th or self::td][count(ancestor::table) = %d]", level)
    cells <- lapply(rows, function(row) {
      # Cells are the row's own children in all but broken markup, and asking
      # for those is much cheaper than a query per row.
      kids <- xml2::xml_children(row)
      if (all(tolower(xml2::xml_name(kids)) %in% c("td", "th"))) kids else find(row, cell_xpath)
    })
    if (is_layout(tbl, cells, level, in_data)) return(walk(tbl))
    # Markup that is in the table but in none of its rows or cells (a <p>
    # before the first row, a div after the last) is not dropped: a browser
    # shows it before the table, and so it is read there. (A table in a row
    # outside its cells is read after the row, with the ones inside them.)
    stray <- find(tbl, sprintf(stray_xpath, level, level))
    if (length(stray)) {
      visit(stray)
      flush()
    }
    for (cap in find(tbl, "./caption")) emit(flat_text(cap), "body")
    has_nested <- length(find(tbl, ".//table")) > 0L
    # A cell over several columns or rows moves the cells after it, so a value
    # read under the next arm's heading. Only a table that has one is placed.
    spans <- lapply(cells, function(x) list(
      col = cell_span(xml2::xml_attr(x, "colspan")), row = cell_span(xml2::xml_attr(x, "rowspan"), 0L)))
    place <- if (any(vapply(spans, function(s) any(s$col != 1L) || any(s$row != 1L), logical(1)))) {
      # A cell never runs past the thead, tbody or tfoot it is in.
      group <- vapply(rows, function(row) xml2::xml_path(xml2::xml_parent(row)), character(1))
      table_grid(spans, group)
    }
    for (r in seq_along(rows)) {
      vals <- vapply(cells[[r]], flat_text, character(1))
      if (any(nzchar(vals))) {
        head <- if (r == 1L) TRUE else tolower(xml2::xml_name(cells[[r]])) == "th"
        emit(paste(if (is.null(place)) vals else place(r, vals, head), collapse = " | "), "table")
      } else if (!is.null(place)) {
        place(r, vals, FALSE)
      }
      if (!has_nested) next
      for (inner in find(rows[[r]], sprintf(".//table[count(ancestor::table) = %d]", level))) {
        read_table(inner, in_data = TRUE)
      }
    }
  }

  # The run of inline text since the last block boundary.
  run <- text_pieces()
  flush <- function() {
    s <- run$take()
    if (nzchar(s)) emit(squish(s), "body")
  }
  walk <- function(node) visit(xml2::xml_contents(node))
  visit <- function(nodes) {
    for (ch in nodes) {
      ty <- xml2::xml_type(ch)
      if (identical(ty, "text")) {
        run$add(source_text(ch))
        next
      }
      if (!identical(ty, "element")) next            # comments and the like
      nm <- tolower(xml2::xml_name(ch))
      if (identical(nm, "br")) {
        run$add("\n")
      } else if (is_math(nm)) {
        add_math(run, ch)
      } else if (!nm %in% blocks) {
        # inline: part of the run
        if (is_script(nm)) script(nm, run, function() walk(ch)) else walk(ch)
      } else {
        flush()
        if (grepl("^h[1-6]$", nm)) emit(flat_text(ch), "heading")
        else if (identical(nm, "pre")) emit(pre_text(ch), "code")
        else if (identical(nm, "table")) read_table(ch)
        else walk(ch)
        flush()
      }
    }
  }
  root <- xml2::xml_find_first(doc, "//body", ns)
  if (inherits(root, "xml_missing")) root <- xml2::xml_root(doc)
  if (!inherits(root, "xml_missing")) walk(root)
  flush()

  keep <- seq_len(n)
  data.frame(text = text[keep], section = section[keep], kind = kind[keep],
             stringsAsFactors = FALSE)
}

#' A MathML formula as one line of text, as docx_math_text() writes a Word one.
#'
#' A fraction is "1/2", a superscript "10^6", a subscript of a number "482_1"
#' and of a name "k1" (as a <sub> is read), a root "sqrt(16)". Run together, a
#' fraction 1/2 read "12" and 5 x 10^6 read "5x106", numbers the page does not
#' give. An <annotation> is the formula again, in another notation, and is not
#' read.
#' @noRd
mathml_text <- function(node) {
  wrap <- function(s) {
    s <- trimws(s)
    if (!nzchar(s) || grepl("^[\\p{L}\\p{N}.]+$", s, perl = TRUE) || grepl("^\\([^()]*\\)$", s)) s
    else paste0("(", s, ")")
  }
  # A number and a name under the bar are a product: "1/2n" reads as (1/2)n.
  under <- function(s) {
    s <- wrap(s)
    if (grepl(.gr_math_product, s)) paste0("(", s, ")") else s
  }
  script <- function(mark, s) {
    s <- trimws(s)
    # A signed number needs no brackets: "10^-5".
    if (!nzchar(s)) "" else paste0(mark, if (grepl("^[-+\u2212][0-9]+$", s, perl = TRUE)) s else wrap(s))
  }
  # What a script stands on: a fraction in brackets, so 2/3 cubed is
  # "(2/3)^3". Of several parts in a row it stands on the last.
  base <- function(x) {
    k <- xml2::xml_children(x)
    n <- length(k)
    if (name(x) == "mfrac") return(wrap(rd(x)))
    if (!n || !name(x) %in% c("mrow", "mstyle", "mpadded")) return(rd(x))
    last <- base(k[[n]])
    rest <- row(k[-n])
    paste0(rest, if (grepl("[0-9]$", rest) && grepl("^[0-9.]", last)) " ", last)
  }
  below <- function(base, s) {
    if (grepl("[0-9]$", base)) script("_", s) else gsub(" ", "", s, fixed = TRUE)
  }
  # A subscript and what it stands on. After a bracket put on here it needs
  # its mark: "(2/3)_1".
  based <- function(k, s) {
    if (!length(k)) return(below("", s))
    b <- base(k[[1L]])
    paste0(b, if (identical(b, rd(k[[1L]]))) below(b, s) else script("_", s))
  }
  name <- function(x) sub("^.*:", "", tolower(xml2::xml_name(x)))
  row <- function(kids) {
    out <- ""
    for (k in seq_along(kids)) {
      s <- rd(kids[[k]])
      # Two numbers side by side are two: "2" and 1/2 is "2 1/2".
      if (grepl("[0-9]$", out) && grepl("^[0-9.]", s)) s <- paste0(" ", s)
      out <- paste0(out, s)
    }
    out
  }
  rd <- function(x) {
    k <- xml2::xml_children(x)
    nm <- name(x)
    part <- function(i) if (i <= length(k)) rd(k[[i]]) else ""
    switch(nm,
      annotation = , `annotation-xml` = , mphantom = , mprescripts = , none = "",
      mspace = " ",
      mfrac = paste0(wrap(part(1L)), "/", under(part(2L))),
      msup = , mover = paste0(if (nm == "msup" && length(k)) base(k[[1L]]) else part(1L),
        if (nm == "msup" || grepl("[\\p{L}\\p{N}]", part(2L), perl = TRUE))
        script("^", part(2L)) else part(2L)),
      msub = based(k, part(2L)),
      munder = paste0(part(1L), script("_", part(2L))),
      msubsup = paste0(based(k, part(2L)), script("^", part(3L))),
      munderover = paste0(part(1L), script("_", part(2L)), script("^", part(3L)), " "),
      msqrt = paste0("sqrt(", row(k), ")"),
      mroot = paste0("root(", part(2L), ", ", part(1L), ")"),
      mfenced = {
        a <- xml2::xml_attr(x, "open"); z <- xml2::xml_attr(x, "close")
        paste0(if (is.na(a)) "(" else a, paste(vapply(k, rd, ""), collapse = ", "),
               if (is.na(z)) ")" else z)
      },
      mtable = paste0("[", paste(vapply(k, rd, ""), collapse = "; "), "]"),
      mtr = , mlabeledtr = paste(vapply(k, rd, ""), collapse = ", "),
      if (length(k)) row(k) else gsub("[ \t\r\n\f]+", " ", trimws(xml2::xml_text(x)), perl = TRUE))
  }
  s <- gsub("[ \t\r\n\f]+", " ", rd(node), perl = TRUE)
  # Invisible times, plus, comma and function application say nothing here.
  s <- gsub("[\u2061-\u2064]", "", s, perl = TRUE)
  trimws(s)
}

#' The number of columns or rows a table cell says it covers: 1 where it does
#' not say, or says no number. `zero` is what 0 means: `rowspan="0"` runs to
#' the end of the row group, and is returned as 0.
#' @noRd
cell_span <- function(x, zero = 1L) {
  n <- suppressWarnings(as.numeric(sub("^\\s*([0-9]+).*$", "\\1", x, perl = TRUE)))
  n[is.na(n) | n < 0] <- 1
  n[n == 0] <- zero
  as.integer(pmin(n, 65534))
}

#' Puts the cells of a table with merged cells in the columns they stand in.
#'
#' `spans` is, for each row, its cells' `col` and `row` spans (cell_span()),
#' with `before`, the columns a row leaves out at its start, if it says any.
#' Returns a function to call once for each row, in order, with its number, the
#' text of its cells and which of them are headings; it gives the text of
#' every column.
#'
#' A cell merged down is repeated in each row it covers, so each names what it
#' is about. A heading over several columns is repeated in each. Any other
#' cell over several columns is followed by empty ones. A cell alone in its
#' row, as the title of a group of rows is, is given once.
#'
#' `colspan="100000"` is a page's to write: no cell is taken to cover more
#' columns than some row has cells, nor more than 100, a text of more than 200
#' characters is not repeated, and past 20000 added cells none are.
#' @noRd
table_grid <- function(spans, group = rep("", length(spans))) {
  n <- length(spans)
  # The last row of each row's group.
  last <- rep(n, n)
  if (n > 1L) for (r in rev(seq_len(n - 1L))) {
    last[r] <- if (identical(group[r], group[r + 1L])) last[r + 1L] else r
  }
  # How many cells each row shows, those merged into it from above included.
  shown <- lengths(lapply(spans, `[[`, "col")) +
    vapply(spans, function(s) as.integer(s$before %||% 0L), integer(1))
  down <- integer(n + 1L)
  for (r in seq_len(n)) {
    rs <- spans[[r]]$row
    to <- if (length(rs)) pmin(ifelse(rs == 0L, n, r + rs - 1L), last[r])
    for (e in to[to > r]) {
      down[r + 1L] <- down[r + 1L] + 1L
      down[e + 1L] <- down[e + 1L] - 1L
    }
  }
  widest <- min(100L, max(1L, shown + cumsum(down)[seq_len(n)]))
  budget <- 20000L
  held <- character(0)      # the text merged down into each column, from above
  until <- integer(0)       # the last row it covers
  function(r, vals, head) {
    head <- rep_len(head, length(vals))
    out <- character(0)
    col <- 0L
    # The columns the cells above still cover, up to the next free one.
    carry <- function() {
      while (col < length(until) && until[col + 1L] >= r) {
        col <<- col + 1L
        out[col] <<- held[col]
      }
    }
    before <- spans[[r]]$before %||% 0L
    if (before > 0L) {
      col <- min(as.integer(before), widest)
      out[seq_len(col)] <- ""
    }
    alone <- length(vals) == 1L && !any(until >= r)
    for (i in seq_along(vals)) {
      carry()
      wide <- if (alone) 1L else min(spans[[r]]$col[i], widest)
      rs <- spans[[r]]$row[i]
      to <- min(if (rs == 0L) n else r + rs - 1L, last[r])
      if (wide > 1L || to > r) {
        budget <<- budget - wide * (to - r + 1L)
        if (budget < 0L) {
          wide <- 1L
          to <- r
        }
      }
      at <- col + seq_len(wide)
      again <- if (nchar(vals[i]) <= 200L) vals[i] else ""
      out[at] <- c(vals[i], rep(if (head[i]) again else "", wide - 1L))
      if (to > r) {
        # A column not reached before is one no cell above covers.
        if (length(until) < max(at)) {
          new <- seq.int(length(until) + 1L, max(at))
          until[new] <<- 0L
          held[new] <<- ""
        }
        until[at] <<- to
        held[at] <<- c(again, rep(if (head[i]) again else "", wide - 1L))
      }
      col <- col + wide
    }
    carry()
    out
  }
}

#' A string built from many pieces, appended one at a time.
#'
#' `x <- c(x, piece)` copies `x` on every append, so a run of n pieces cost
#' O(n^2): a paragraph of 80,000 spans took 35 seconds to read, and a page of
#' 30,000 <br> lines 5. The pieces go in a vector grown by doubling instead,
#' and `take()` pastes them once, returns the string and starts over.
#' @noRd
text_pieces <- function() {
  buf <- character(16L); len <- 0L
  list(
    add = function(s) {
      if (len == length(buf)) length(buf) <<- 2L * length(buf)
      len <<- len + 1L
      buf[len] <<- s
      invisible(NULL)
    },
    take = function(collapse = "") {
      if (!len) return("")
      s <- paste(buf[seq_len(len)], collapse = collapse)
      len <<- 0L
      s
    })
}

#' @noRd
extract_pdf <- function(path, opts) {
  if (!requireNamespace("pdftools", quietly = TRUE)) {
    gr_abort("Reading PDFs needs the 'pdftools' package.", class = "gr_missing_dep")
  }
  pages <- pdftools::pdf_text(path)
  pages <- vapply(pages, as_chr1, character(1), USE.NAMES = FALSE)
  # Text too small to read or off the page, from the text layer, before OCR
  # and the layout pass read the pages.
  hidden_mode <- as_chr1(opts[["hidden_text", exact = TRUE]], "off")
  hidden <- NULL
  if (!identical(hidden_mode, "off")) {
    hw <- pdf_hidden_words(path, pages, hidden_mode)
    pages <- hw$pages
    hidden <- hw$found
  }
  # Pages whose text came from OCR rather than the text layer. Tesseract already
  # returns a page in reading order, so the column pass below leaves them alone.
  ocr_done <- rep(FALSE, length(pages))

  # PER-PAGE OCR decision. The old code demanded that *every* page be empty
  # before OCRing anything, so mixed scanned/digital PDFs silently lost content.
  ocr_mode <- as_chr1(opts$ocr %||% "auto")
  # as.numeric(), not as.integer(): Inf (OCR every page) is a threshold, and
  # as.integer(Inf) is NA.
  min_chars <- as.numeric(opts$ocr_min_chars %||% 40L)
  needs <- ocr_needs(pages, ocr_mode, min_chars,
                     as_chr1(opts[["ocr_trigger", exact = TRUE]], "raw_text"),
                     opts[["layout_opts", exact = TRUE]])
  confidence <- rep(NA_real_, length(pages))
  # Pages whose content never became text. They travel with the document (as
  # `stats$unread_pages`) so an answer drawn from it is marked partial: a warning
  # printed once at the console is gone by the time anyone reads the answer, and
  # a cached document does not raise it again at all.
  unread <- integer(0)
  if (any(needs)) {
    if (!requireNamespace("tesseract", quietly = TRUE) ||
        !requireNamespace("magick", quietly = TRUE)) {
      gr_warn(sprintf(paste0("%d of %d PDF pages have little or no text layer and need OCR, but ",
                             "'tesseract' and/or 'magick' are not installed. Those pages are ",
                             "being returned empty rather than silently dropped."),
                      sum(needs), length(pages)), class = "gr_ocr_unavailable")
      # Only pages that came out with no text at all. A page under the threshold
      # still has its text layer, which is read (a cover, a divider, a figure
      # with a caption); counting it as unread made most born-digital PDFs
      # partial, and under ocr = "always" every page.
      unread <- which(needs & !nzchar(trimws(pages)))
    } else {
      gr_msg(sprintf("OCR-ing %d of %d PDF page(s).", sum(needs), length(pages)))
      res <- ocr_pdf_pages(path, pages, needs, opts)
      pages <- res$pages
      unread <- res$unread
      ocr_done <- res$ocr_done
      confidence <- res$confidence %||% confidence
    }
  }

  # Reading order: running heads and feet out, two columns read one after the
  # other, and headings found so the blocks carry sections. See ingest-pdf.R.
  raw <- identical(opts[["layout", exact = TRUE]] %||% "auto", "raw")
  lines <- NULL
  running <- NULL
  if (!raw || any(!ocr_done & nchar(gsub("[[:space:]]+", "", pages)) <= 800L)) {
    # `layout_opts` changes the pass's thresholds; empty, it runs as written.
    whole <- lapply(pages, page_lines)
    lines <- do.call(drop_running_lines, c(list(whole), opts[["layout_opts", exact = TRUE]]))
    # What was taken for a running head or foot, for the document's stats: a
    # numbered heading on each page ("Participant 101") reads as one too, and
    # only this shows that it is gone from the text.
    if (!raw) running <- running_lines_table(whole, lines)
  }
  # A page that did not become text through OCR and has nothing on it once
  # its running head, foot or stamp is dropped was not read, whatever OCR was
  # set to. Counting only pages OCR was tried on and failed missed every
  # scanned page under ocr = "never", and, when OCR is not installed, every
  # scanned page with a Bates number or fax header in its text layer: the stamp
  # went as a running foot and the page added nothing, with partial = FALSE.
  # A page that is text under a short cover line or caption still counts as
  # read, as before. (800 characters: four running lines of 200 at most.)
  if (!is.null(lines)) {
    bare <- !ocr_done & !vapply(lines, function(l) any(nzchar(trimws(l))), logical(1))
    unread <- sort(unique(c(unread, which(bare))))
  }

  # Emit one block per paragraph per page. Page provenance is a real column, not
  # a "--- Page Break ---" marker glued into the text where it would be read as
  # document content.
  if (raw) {
    out <- do.call(rbind, lapply(seq_along(pages), function(i) {
      p <- paragraphs_of(pages[i])
      if (!length(p)) return(NULL)
      data.frame(text = p, page = i, section = NA_character_, kind = "body",
                 stringsAsFactors = FALSE)
    }))
  } else {
    for (i in which(!ocr_done)) {
      g <- column_gutter(lines[[i]])
      if (!is.na(g)) lines[[i]] <- reorder_columns(lines[[i]], g)
    }
    out <- pdf_page_blocks(lines, heading_matcher(pdf_outline_titles(path)))
    if (!nrow(out)) out <- NULL
  }
  out <- tag_ocr_blocks(as_blocks(out %||% data.frame(text = character(0))), ocr_done)
  # Tesseract's confidence for each page OCR read, NA for the others, for
  # gr_ingest() to put on the page's "ocr" blocks. Only under
  # ocr_confidence = TRUE, which runs the second pass that measures it.
  if (any(ocr_done) && isTRUE(opts[["ocr_confidence", exact = TRUE]])) {
    attr(out, "gr_ocr_confidence") <- confidence
  }
  attr(out, "gr_unread_pages") <- unread
  if (!is.null(running)) attr(out, "gr_running_lines") <- running
  # How many pages the file has, for a page count that does not stop at the
  # last page any block came from.
  attr(out, "gr_pages") <- length(pages)
  if (!is.null(hidden)) attr(out, "gr_hidden") <- hidden
  out
}

#' The lines the layout pass took out as running heads and feet, by page, or
#' NULL when it took none. `whole` and `kept` are the pages' lines before and
#' after.
#' @noRd
running_lines_table <- function(whole, kept) {
  gone <- lapply(seq_along(whole), function(i) {
    trimws(whole[[i]][taken_lines(whole[[i]], kept[[i]])])
  })
  if (!any(lengths(gone))) return(NULL)
  data.frame(page = rep(seq_along(gone), lengths(gone)),
             text = mark_utf8(unlist(gone, use.names = FALSE)), stringsAsFactors = FALSE)
}

#' Which pages of a PDF to OCR.
#'
#' `"never"` and `"always"` as they say. Under `"auto"`, a page with fewer
#' than `min_chars` characters: of its whole text layer with `trigger =
#' "raw_text"`, as always, or with `trigger = "after_running_lines"`, of what
#' is left once the running heads, feet and stamps the layout pass drops
#' (drop_running_lines(), with `layout_opts`) are taken out. A scanned page
#' with a 60-character fax header or Bates stamp in its text layer is then
#' OCR-ed, where the raw count took the stamp for the page's text.
#' @noRd
ocr_needs <- function(pages, mode, min_chars, trigger = "raw_text", layout_opts = NULL) {
  n <- length(pages)
  if (identical(mode, "never")) return(rep(FALSE, n))
  if (identical(mode, "always")) return(rep(TRUE, n))
  if (!identical(trigger, "after_running_lines")) return(nchar(trimws(pages)) < min_chars)
  lines <- do.call(drop_running_lines, c(list(lapply(pages, page_lines)), layout_opts))
  kept <- vapply(lines, function(l) nchar(trimws(paste(l[nzchar(trimws(l))], collapse = "\n"))),
                 numeric(1))
  kept < min_chars
}

#' Mark the blocks of the pages OCR read as kind "ocr", as the Word and image
#' extractors mark theirs, so a block says its text came from OCR. A heading
#' keeps its kind, which is what gives the blocks after it their section.
#' @noRd
tag_ocr_blocks <- function(blocks, ocr_done) {
  if (!nrow(blocks) || !any(ocr_done)) return(blocks)
  hit <- !is.na(blocks$page) & blocks$page %in% which(ocr_done) & blocks$kind != "heading"
  blocks$kind[hit] <- "ocr"
  blocks
}

#' OCR the pages of a PDF marked in `needs`.
#'
#' Returns `pages` with the OCR text in place, `unread` (pages that never
#' became text) and `ocr_done` (pages whose text came from OCR). `engine`,
#' `read_page` and `ocr` are tesseract and magick; they are arguments so the
#' mechanism can be exercised without them.
#'
#' The engine is an external pointer, and a pointer does not survive being
#' copied into another process. Built once in the caller and captured by the
#' page function, it reached every parallel worker dead, so under
#' `parallel = TRUE` every page "failed" OCR. It is still built here first, so
#' a bad `ocr_lang` stops the read as it always did, and rebuilt in any other
#' process that reads a page, once per process.
#'
#' A page whose OCR fails keeps the text layer it had. Replacing it with ""
#' threw away good text: under `ocr = "always"` a born-digital PDF whose OCR
#' failed lost every page. As when OCR is not installed, a page counts as
#' unread only when nothing of it became text. A page OCR ran on and returned
#' no text for is handled the same way: it keeps its text layer, is not in
#' `ocr_done`, and is in `unread` when it has no text. It used to lose a
#' short text layer to the empty result and count as read.
#'
#' `confidence` is tesseract's mean word confidence (0 to 100) for each page
#' OCR read, from a second pass over the same image with ocr_data(); `NA` for
#' a page not read, or when that pass fails. The pass runs only under
#' `opts$ocr_confidence = TRUE` (gr_ingest_spec(ocr_confidence = TRUE)): it
#' roughly doubles the time OCR takes, and is `NULL` otherwise.
#' @noRd
ocr_pdf_pages <- function(path, pages, needs, opts,
                          engine = function(lang) tesseract::tesseract(lang),
                          read_page = function(path, i, dpi) {
                            magick::image_read_pdf(path, pages = i, density = dpi)
                          },
                          ocr = function(img, eng) tesseract::ocr(img, engine = eng),
                          workers = NULL,
                          confidence = function(img, eng) {
                            mean(tesseract::ocr_data(img, engine = eng)$confidence)
                          }) {
  force(engine); force(read_page); force(ocr); force(confidence)
  want_conf <- isTRUE(opts[["ocr_confidence", exact = TRUE]])
  lang <- as_chr1(opts$ocr_lang %||% "eng")
  dpi <- as.numeric(opts$ocr_dpi %||% 300)
  eng <- engine(lang)
  eng_pid <- Sys.getpid()
  idx <- which(needs)
  res <- gr_lapply(idx, function(i, trace) {
    tryCatch({
      if (!identical(eng_pid, Sys.getpid())) {
        eng <<- engine(lang)
        eng_pid <<- Sys.getpid()
      }
      img <- read_page(path, i, dpi)
      text <- as_chr1(ocr(img, eng))
      conf <- if (!want_conf) NA_real_ else
        tryCatch(as_num1(confidence(img, eng), NA_real_), error = function(e) NA_real_)
      list(text = text, failed = FALSE, confidence = conf)
    }, error = function(e) {
      gr_warn(sprintf("OCR failed on page %d: %s", i, conditionMessage(e)),
              class = "gr_ocr_failed")
      list(text = "", failed = TRUE, confidence = NA_real_)
    })
  }, parallel = opts$parallel, workers = workers, label = "OCR page")
  failed <- vapply(res, function(r) isTRUE(r$failed), logical(1))
  text <- vapply(res, function(r) as_chr1(r$text), character(1))
  # OCR read a page only when it returned text. One it ran on and found
  # nothing in is treated as one it failed on: the text layer stays, the page
  # is not marked as read by OCR, and it is unread when it has no text.
  read <- !failed & !is.na(text) & nzchar(trimws(text))
  pages[idx[read]] <- text[read]
  ocr_done <- rep(FALSE, length(pages))
  ocr_done[idx[read]] <- TRUE
  conf <- rep(NA_real_, length(pages))
  conf[idx] <- vapply(res, function(r) as_num1(r$confidence, NA_real_), numeric(1))
  conf[!ocr_done] <- NA_real_
  list(pages = pages, ocr_done = ocr_done,
       unread = idx[!read & !nzchar(trimws(pages[idx]))],
       confidence = if (want_conf) conf)
}

#' @noRd
extract_docx <- function(path, opts) {
  if (!requireNamespace("xml2", quietly = TRUE)) {
    gr_abort("Reading DOCX needs the 'xml2' package.", class = "gr_missing_dep")
  }
  dir <- tempfile("harnessr_docx_")
  # The old code never removed its unzip directory; temp files leaked for the
  # life of the session.
  on.exit(unlink(dir, recursive = TRUE, force = TRUE, expand = FALSE), add = TRUE)
  want_ocr <- !identical(as_chr1(opts$ocr %||% "auto"), "never")
  ocr_media <- want_ocr && requireNamespace("tesseract", quietly = TRUE)
  docx_unzip(path, dir, media = ocr_media)
  if (want_ocr && !ocr_media) {
    listing <- tryCatch(utils::unzip(path, list = TRUE), error = function(e) NULL)
    n_img <- sum(docx_image_parts(listing$Name))
    if (n_img) {
      gr_warn(sprintf(paste0("%d image%s in '%s' %s not read: reading text in images needs ",
                             "'tesseract', which is not installed. Any text in %s is missing from ",
                             "the document."),
                      n_img, if (n_img == 1L) "" else "s", basename(path),
                      if (n_img == 1L) "was" else "were", if (n_img == 1L) "it" else "them"),
              class = "gr_ocr_unavailable")
    }
  }

  doc_xml <- file.path(dir, "word", "document.xml")
  blocks <- data.frame(text = character(0), section = character(0), kind = character(0),
                       stringsAsFactors = FALSE)
  hidden <- NULL
  if (file.exists(doc_xml)) {
    # Tables row by row, notes beside what cites them, headings by style name;
    # see ingest-docx.R.
    blocks <- docx_blocks(dir, hidden = as_chr1(opts[["hidden_text", exact = TRUE]], "off"),
                          scripts = extract_opt(opts, "scripts", c("mark", "plain")))
    hidden <- attr(blocks, "gr_hidden", exact = TRUE)
  } else if (requireNamespace("readtext", quietly = TRUE)) {
    blocks <- data.frame(text = paragraphs_of(as_chr1(readtext::readtext(path)$text)),
                         section = NA_character_, kind = "body", stringsAsFactors = FALSE)
  }

  media <- file.path(dir, "word", "media")
  if (ocr_media && dir.exists(media)) {
    imgs <- doc_list_files(media, full.names = TRUE,
                       pattern = "\\.(png|jpe?g|tiff?|bmp)$", ignore.case = TRUE)
    if (length(imgs)) {
      gr_msg(sprintf("OCR-ing %d embedded image(s) in DOCX.", length(imgs)))
      eng <- tesseract::tesseract(as_chr1(opts$ocr_lang %||% "eng"))
      ocr <- ocr_images(imgs, eng)
      ocr <- ocr[has_content(ocr)]
      if (length(ocr)) {
        blocks <- rbind(blocks, data.frame(text = ocr, section = "[embedded images]",
                                           kind = "ocr", stringsAsFactors = FALSE))
      }
    }
  }
  out <- as_blocks(blocks)
  if (!is.null(hidden)) attr(out, "gr_hidden") <- hidden
  out
}

#' OCR the images of a Word file, one string per image. An image whose OCR
#' fails gives "" and a `gr_ocr_failed` warning naming it, as a PDF page
#' does; it used to give "" with nothing said, so its text was lost unseen.
#' @noRd
ocr_images <- function(imgs, eng, ocr = function(f, eng) tesseract::ocr(f, engine = eng)) {
  vapply(imgs, function(f) tryCatch(as_chr1(ocr(f, eng)), error = function(e) {
    gr_warn(sprintf("OCR failed on embedded image '%s': %s", basename(f), conditionMessage(e)),
            class = "gr_ocr_failed")
    ""
  }), character(1), USE.NAMES = FALSE)
}

#' Which names in a Word file's listing are images OCR can read, each once.
#' @noRd
docx_image_parts <- function(name) {
  grepl("^word/media/[^/]+\\.(png|jpe?g|tiff?|bmp)$", name, ignore.case = TRUE) & !duplicated(name)
}

#' Unpack the parts of a Word file that are read: the text, styles, footnotes
#' and endnotes, and the images in word/media when they will be OCR-ed.
#'
#' The whole archive was unpacked, with no limit, before anything was read. A
#' .docx is a zip, and a zip entry of zeros compresses about 1000 to 1: a
#' 300 KB file carrying an unused 300 MB member wrote 300 MB to the temporary
#' directory to read an 11-token document, and a 10 MB one would write 10 GB.
#' Only the parts named above are unpacked now, and their sizes, as the
#' archive lists them, are added up first: text parts over `max_bytes` (512 MB,
#' the most Word itself will save) are refused, and images past it are left
#' out of OCR with a warning. The listed size is the most unzip writes for an
#' entry, so a size the archive understates cannot get past it.
#' @noRd
docx_unzip <- function(path, dir, media = FALSE, max_bytes = .gr_max_docx_bytes) {
  listing <- tryCatch(utils::unzip(path, list = TRUE), error = function(e) NULL)
  # Not a zip: nothing is unpacked, and the caller finds no document part, as
  # it did when unzip failed on it.
  if (is.null(listing) || !nrow(listing)) return(invisible(character(0)))
  name <- listing$Name
  size <- as.numeric(listing$Length)
  parts <- c("word/document.xml", "word/styles.xml", "word/footnotes.xml", "word/endnotes.xml")
  text <- name %in% parts
  if (sum(size[text]) > max_bytes) {
    gr_abort(sprintf(paste0("'%s' unpacks to %s of text, more than the %s a Word file is read ",
                            "to. It may be damaged or built to fill the disk."),
                     basename(path), format_bytes(sum(size[text])), format_bytes(max_bytes)),
             class = c("gr_too_large", "gr_unsupported_format"))
  }
  take <- unique(name[text])
  if (media) {
    img <- which(docx_image_parts(name))
    fits <- cumsum(size[img]) <= max_bytes
    if (!all(fits)) {
      gr_warn(sprintf(paste0("%d of %d images in '%s' are not OCR-ed: together they unpack to more ",
                             "than %s."), sum(!fits), length(img), basename(path),
                      format_bytes(max_bytes)), class = "gr_docx_media_skipped")
    }
    take <- c(take, name[img[fits]])
  }
  if (length(take)) utils::unzip(path, files = take, exdir = dir)
  invisible(take)
}

#' The most the text parts of a Word file may unpack to: 512 MB.
#' @noRd
.gr_max_docx_bytes <- 512 * 1024^2

#' @noRd
extract_image <- function(path, opts) {
  if (!requireNamespace("tesseract", quietly = TRUE)) {
    gr_abort("Reading images needs the 'tesseract' package.", class = "gr_missing_dep")
  }
  eng <- tesseract::tesseract(as_chr1(opts$ocr_lang %||% "eng"))
  as_blocks(data.frame(text = paragraphs_of(as_chr1(tesseract::ocr(path, engine = eng))),
                       kind = "ocr", stringsAsFactors = FALSE))
}

#' @noRd
register_builtin_extractors <- function() {
  # csv and tsv are here because gr_inventory() documents counting their tokens
  # and gr_read_many() dropped them: a folder of exported tables surveyed as
  # readable and then read as nothing. They are plain text with separators, and
  # extract_txt() is what plain text gets; it reads the tabs of a .tsv as the
  # edges of cells, which the cleaning would otherwise make spaces.
  gr_register_extractor("txt",   c("txt", "text", "log", "csv", "tsv"), extract_txt,
                        "Plain text, including delimited files")
  gr_register_extractor("md",    c("md", "markdown", "rmd", "qmd"), extract_md,
                        "Markdown, keeping heading structure")
  gr_register_extractor("html",  c("html", "htm", "xhtml"), extract_html,
                        "HTML via xml2, keeping heading structure")
  gr_register_extractor("pdf",   "pdf", extract_pdf,
                        "PDF with per-page OCR fallback and page provenance")
  gr_register_extractor("docx",  c("docx", "dotx"), extract_docx,
                        "Word: headings, tables by row, footnotes and endnotes; OCRs embedded images")
  gr_register_extractor("image", c("png", "jpg", "jpeg", "tif", "tiff", "bmp", "gif"),
                        extract_image, "Image OCR")
  invisible(NULL)
}
