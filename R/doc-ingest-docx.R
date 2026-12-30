# doc-ingest-docx.R: the text of a Word file, in the order and shape a reader
# sees.
#
# A .docx is a zip of XML parts, and the text is in word/document.xml. Reading
# every paragraph element there, as the first version did, got three things
# wrong:
#
#   - A table is paragraphs inside cells, so every cell became a paragraph of
#     its own: a row of a results table came out as four unrelated lines, with
#     each value separated from its label.
#   - Footnotes and endnotes live in word/footnotes.xml and word/endnotes.xml,
#     which were never opened, so whatever a document put in its notes was not
#     in the text at all.
#   - No heading was ever recognised. The style was read without its namespace,
#     which always gives NA, so no Word file had sections. The rule it meant to
#     apply, a style ID starting "Heading", would still have missed most
#     documents written in another language: Word translates the ID (a German
#     "Heading 1" is "berschrift1") and keeps the style's NAME in English, and
#     word/styles.xml maps one to the other.
#
# Nothing here needs more than xml2, which the extractor already required.

#' The WordprocessingML namespace a part uses: the usual one, or the one "strict"
#' Open XML files use.
#' @noRd
docx_ns <- function(x) {
  uris <- unname(xml2::xml_ns(x))
  w <- uris[grepl("wordprocessingml(/2006)?/main$", uris)][1]
  c(w = if (is.na(w)) "http://schemas.openxmlformats.org/wordprocessingml/2006/main" else w)
}

#' Characters of the Symbol font, which Word's Insert Symbol uses for Greek
#' letters and mathematical signs, by their code in that font. A `w:sym` run
#' names the font and the code rather than holding the character.
#' @noRd
.gr_symbol_font <- c(
  "20" = " ", "21" = "!", "22" = "\u2200", "23" = "#", "24" = "\u2203", "25" = "%", "26" = "&",
  "27" = "\u220b", "28" = "(", "29" = ")", "2A" = "\u2217", "2B" = "+", "2C" = ",",
  "2D" = "\u2212", "2E" = ".", "2F" = "/",
  "30" = "0", "31" = "1", "32" = "2", "33" = "3", "34" = "4", "35" = "5", "36" = "6", "37" = "7",
  "38" = "8", "39" = "9", "3A" = ":", "3B" = ";", "3C" = "<", "3D" = "=", "3E" = ">", "3F" = "?",
  "40" = "\u2245", "4A" = "\u03d1", "56" = "\u03c2", "5B" = "[", "5C" = "\u2234", "5D" = "]",
  "5E" = "\u22a5", "5F" = "_", "6A" = "\u03d5", "76" = "\u03d6",
  "7B" = "{", "7C" = "|", "7D" = "}", "7E" = "\u223c",
  "41" = "\u0391", "42" = "\u0392", "43" = "\u03a7", "44" = "\u0394", "45" = "\u0395",
  "46" = "\u03a6", "47" = "\u0393", "48" = "\u0397", "49" = "\u0399", "4B" = "\u039a",
  "4C" = "\u039b", "4D" = "\u039c", "4E" = "\u039d", "4F" = "\u039f", "50" = "\u03a0",
  "51" = "\u0398", "52" = "\u03a1", "53" = "\u03a3", "54" = "\u03a4", "55" = "\u03a5",
  "57" = "\u03a9", "58" = "\u039e", "59" = "\u03a8", "5A" = "\u0396",
  "61" = "\u03b1", "62" = "\u03b2", "63" = "\u03c7", "64" = "\u03b4", "65" = "\u03b5",
  "66" = "\u03c6", "67" = "\u03b3", "68" = "\u03b7", "69" = "\u03b9", "6B" = "\u03ba",
  "6C" = "\u03bb", "6D" = "\u03bc", "6E" = "\u03bd", "6F" = "\u03bf", "70" = "\u03c0",
  "71" = "\u03b8", "72" = "\u03c1", "73" = "\u03c3", "74" = "\u03c4", "75" = "\u03c5",
  "77" = "\u03c9", "78" = "\u03be", "79" = "\u03c8", "7A" = "\u03b6",
  "A3" = "\u2264", "A5" = "\u221e", "AB" = "\u2194", "AC" = "\u2190", "AD" = "\u2191",
  "AE" = "\u2192", "AF" = "\u2193", "B0" = "\u00b0", "B1" = "\u00b1", "B3" = "\u2265",
  "B4" = "\u00d7", "B5" = "\u221d", "B7" = "\u2022", "B8" = "\u00f7", "B9" = "\u2260",
  "BA" = "\u2261", "BB" = "\u2248", "D6" = "\u221a", "D7" = "\u22c5", "D8" = "\u00ac",
  "D9" = "\u2227", "DA" = "\u2228", "E5" = "\u2211"
)

#' The character a `w:sym` run stands for. Symbol-font codes are looked up; a
#' code outside the private-use range that fonts like Symbol and Wingdings map
#' into is the character itself. Anything else is a space, so the words either
#' side of it do not run together.
#' @noRd
docx_symbol <- function(font, code) {
  code <- toupper(as_chr1(code, ""))
  n <- suppressWarnings(strtoi(code, 16L))
  if (is.na(n)) return(" ")
  if (grepl("^symbol$", as_chr1(font, ""), ignore.case = TRUE)) {
    key <- sprintf("%02X", n %% 256L)
    if (!is.na(.gr_symbol_font[key])) return(unname(.gr_symbol_font[key]))
    return(" ")
  }
  if (n >= 0xE000 && n <= 0xF8FF) " " else intToUtf8(n)
}

#' The text of a paragraph as it reads: runs in order, a tab or a line break as
#' a space, a non-breaking hyphen as a hyphen, a symbol as its character, and an
#' equation as a line of text (see `docx_math_text()`). The reading set over a
#' word (furigana, `w:rt`) is left out: read before the word, it was joined to
#' it. A character a run holds in two forms (`mc:AlternateContent`, for some
#' emoji and symbols) is read from the fallback, the form in plain text. Text in a text box
#' belongs to the box, which is read on its own, text a tracked change moved
#' away is read where it was moved to, and nothing a tracked change deleted is
#' read: not its text, nor a symbol, a hyphen or an equation.
#'
#' Equations were not read at all: their text is in the Office Math namespace
#' (`m:r/m:t`), not in `w:r` runs, so an effect size typed with the equation
#' editor ("OR = 0.62 (95% CI 0.48 to 0.80)") vanished from the sentence around
#' it, and a paragraph holding only a display equation vanished whole.
#'
#' `depth` is how many text boxes the paragraph sits inside: a run belongs to it
#' when it sits inside exactly as many, and one inside more is in a text box the
#' paragraph anchors.
#'
#' A run set as a superscript or subscript (`w:vertAlign`, on the run or in
#' its character style) is read as one, see `resolve_scripts()`: joined to the
#' text before it, the exponent of "5 x 10" and a superscript 6 read "106", a
#' number the document never gave. `scripts` is the character styles that set
#' one (`docx_script_styles()`), or NULL to read every run as plain text, as
#' was done before.
#' @noRd
docx_para_text <- function(p, ns, depth = 0L, scripts = character(0)) {
  if (!"m" %in% names(ns)) ns <- c(ns, m = .gr_math_ns)
  if (!"mc" %in% names(ns)) ns <- c(ns, mc = .gr_compat_ns)
  own <- sprintf(paste("count(ancestor::w:txbxContent) = %d and not(ancestor::w:moveFrom)",
                       "and not(ancestor::w:del) and not(ancestor::w:rt)"), as.integer(depth))
  # One query, so runs and equations come back in document order.
  run <- paste0(".//w:r[", own, " and not(ancestor::m:oMath)]")
  bits <- xml2::xml_find_all(p, paste0(
    run, "/*[self::w:t or self::w:tab or self::w:ptab or self::w:br or self::w:cr ",
    "or self::w:noBreakHyphen or self::w:sym] | ",
    run, "/mc:AlternateContent/mc:Fallback/*[self::w:t or self::w:sym] | ",
    ".//m:oMath[", own, " and not(ancestor::m:oMath)]"), ns)
  if (!length(bits)) return("")
  kind <- xml2::xml_name(bits)
  txt <- rep(" ", length(bits))
  is_t <- kind == "t"
  txt[is_t] <- xml2::xml_text(bits[is_t])
  marked <- FALSE
  if (!is.null(scripts) && any(is_t)) {
    # Set on the run itself, or by its character style; "baseline" on the run
    # undoes the style.
    how <- xml2::xml_find_chr(bits[is_t], "string(ancestor::w:r[1]/w:rPr/w:vertAlign/@w:val)", ns)
    if (length(scripts)) {
      style <- xml2::xml_find_chr(bits[is_t], "string(ancestor::w:r[1]/w:rPr/w:rStyle/@w:val)", ns)
      from_style <- !nzchar(how) & style %in% names(scripts)
      how[from_style] <- unname(scripts[style[from_style]])
    }
    sup <- which(is_t)[how == "superscript"]
    sub <- which(is_t)[how == "subscript"]
    txt[sup] <- paste0(.gr_script_marks[["sup_open"]], txt[sup], .gr_script_marks[["sup_close"]])
    txt[sub] <- paste0(.gr_script_marks[["sub_open"]], txt[sub], .gr_script_marks[["sub_close"]])
    marked <- length(sup) + length(sub) > 0L
  }
  txt[kind == "noBreakHyphen"] <- "-"
  for (i in which(kind == "sym")) {
    txt[i] <- docx_symbol(xml2::xml_attr(bits[[i]], "w:font", ns),
                          xml2::xml_attr(bits[[i]], "w:char", ns))
  }
  for (i in which(kind == "oMath")) {
    eq <- docx_math_text(bits[[i]], ns)
    # Two equations of one display block, one after the other, are kept apart.
    txt[i] <- paste0(if (i > 1L && kind[i - 1L] == "oMath") " ", eq)
  }
  out <- gsub("[ \t]+", " ", keep_numbers_apart(paste(txt, collapse = "")))
  if (marked) resolve_scripts(out) else out
}

#' The character styles of a Word file that set their text as a superscript or
#' a subscript, by style ID: a named vector of "superscript" and "subscript".
#' A style takes the setting of the style it is based on unless it has its
#' own. Empty when the file has no styles part or no such style.
#' @noRd
docx_script_styles <- function(path) {
  none <- stats::setNames(character(0), character(0))
  if (!file.exists(path)) return(none)
  s <- tryCatch(xml2::read_xml(path), error = function(e) NULL)
  if (is.null(s)) return(none)
  ns <- docx_ns(s)
  styles <- xml2::xml_find_all(s, "//w:style[@w:type='character']", ns)
  if (!length(styles)) return(none)
  id <- xml2::xml_attr(styles, "w:styleId", ns)
  how <- xml2::xml_find_chr(styles, "string(./w:rPr/w:vertAlign/@w:val)", ns)
  based <- xml2::xml_find_chr(styles, "string(./w:basedOn/@w:val)", ns)
  # Resolved a fixed number of times, so a chain that loops cannot hang the
  # extractor.
  for (pass in seq_len(10L)) {
    missing <- !nzchar(how) & nzchar(based) & based %in% id
    if (!any(missing)) break
    how[missing] <- how[match(based[missing], id)]
    based[missing] <- based[match(based[missing], id)]
  }
  keep <- !is.na(id) & how %in% c("superscript", "subscript")
  stats::setNames(how[keep], id[keep])
}

#' What `docx_para_text()` needs to read the scripts of one part of a Word
#' file: the script styles, or NULL when the part sets no superscript or
#' subscript at all, which is most files, so reading them costs nothing more.
#' @noRd
docx_part_scripts <- function(x, ns, styles) {
  if (is.null(styles)) return(NULL)
  if (!inherits(xml2::xml_find_first(x, "//w:r/w:rPr/w:vertAlign", ns), "xml_missing")) {
    return(styles)
  }
  if (!length(styles)) return(NULL)
  used <- unique(xml2::xml_attr(xml2::xml_find_all(x, "//w:r/w:rPr/w:rStyle", ns), "w:val", ns))
  if (any(used %in% names(styles))) styles else NULL
}

#' The namespace of `mc:AlternateContent`, which holds one thing in two forms.
#' @noRd
.gr_compat_ns <- "http://schemas.openxmlformats.org/markup-compatibility/2006"

#' The Office Math namespace, in which Word writes equations.
#' @noRd
.gr_math_ns <- "http://schemas.openxmlformats.org/officeDocument/2006/math"

#' A number followed at once by a name, such as "2n", in the text of a formula.
#' @noRd
.gr_math_product <- "^[0-9.]+[^0-9.() ][^() ]*$"

#' Is all of `s` inside one pair of parentheses, so it needs no other? Both
#' "(a + b)" and "((a + b)c)" are; "(a) + (b)" starts with one pair and ends
#' with another.
#' @noRd
in_one_bracket <- function(s) {
  ch <- strsplit(s, "", fixed = TRUE)[[1]]
  n <- length(ch)
  if (n < 2L || ch[1L] != "(" || ch[n] != ")") return(FALSE)
  open <- cumsum((ch == "(") - (ch == ")"))
  open[n] == 0L && all(open[-n] > 0L)
}

#' The parts of an equation's node that are read: not its properties, and not
#' what a tracked change deleted or moved away.
#' @noRd
docx_math_kids <- function(x) {
  k <- xml2::xml_children(x)
  nm <- xml2::xml_name(k)
  k[!grepl("Pr$", nm) & !nm %in% c("del", "moveFrom")]
}

#' An equation as one line of text.
#'
#' Its text is read in order, with the structure that decides what the
#' figures mean written out: a fraction as "num/den", a superscript as "^", a
#' subscript as "_", a root as "sqrt()", brackets as the brackets it shows, a
#' matrix as rows in "[...]". Joining the text alone made a fraction 1/2 read
#' as "12" and a squared term "I2", a number the document never gave. Text a
#' tracked change deleted, or moved away, is not read. Parts in parentheses are
#' wrapped when they are more than one number or name, so "(a + b)/2" keeps
#' its meaning. So is a product under a fraction bar, "1/(2n)", and a fraction
#' with a superscript or subscript: 2/3 cubed is "(2/3)^3". Any other base is
#' written as the page shows it, "a+b^2".
#'
#' A number beside a fraction, or after a superscript or subscript, is kept
#' apart from it: "2" and 1/2 is "2 1/2". The number may be in the text around
#' the equation, so the marks that say where those end are left in, and the
#' caller takes them out with `keep_numbers_apart()`. Two parts that are both
#' plain text are joined as they are: Word may split one number over several
#' runs.
#' @noRd
docx_math_text <- function(node, ns) {
  part <- function(x, name) {
    k <- xml2::xml_find_first(x, paste0("./m:", name), ns)
    if (inherits(k, "xml_missing")) "" else rd(k)
  }
  edge <- .gr_number_edge
  wrap <- function(s) {
    s <- trimws(keep_numbers_apart(s))
    if (!nzchar(s) || grepl("^[[:alnum:].]+$", s) || in_one_bracket(s)) s
    else paste0("(", s, ")")
  }
  prop <- function(x, path, default) {
    k <- xml2::xml_find_first(x, path, ns)
    if (inherits(k, "xml_missing")) return(default)
    as_chr1(xml2::xml_attr(k, "m:val", ns), default)
  }
  # What a script stands on. Of several parts it stands on the last.
  base <- function(x) {
    e <- xml2::xml_find_first(x, "./m:e", ns)
    if (inherits(e, "xml_missing")) return("")
    k <- docx_math_kids(e)
    n <- length(k)
    if (!n || xml2::xml_name(k[[n]]) != "f") return(rd(e))
    paste0(paste(vapply(k[-n], rd, character(1)), collapse = ""), wrap(rd(k[[n]])))
  }
  script <- function(mark, s) if (nzchar(trimws(s))) paste0(mark, wrap(s), edge) else ""
  rd <- function(x) {
    nm <- xml2::xml_name(x)
    switch(nm,
      t = xml2::xml_text(x),
      tab = , br = , cr = " ",
      f = {
        num <- part(x, "num"); den <- part(x, "den")
        bar <- if (identical(prop(x, "./m:fPr/m:type", ""), "noBar")) ", " else "/"
        den <- wrap(den)
        if (bar == "/" && grepl(.gr_math_product, den)) den <- paste0("(", den, ")")
        paste0(edge, wrap(num), bar, den, edge)
      },
      sSup = paste0(base(x), script("^", part(x, "sup"))),
      sSub = paste0(base(x), script("_", part(x, "sub"))),
      sSubSup = paste0(base(x), script("_", part(x, "sub")), script("^", part(x, "sup"))),
      sPre = paste0(script("_", part(x, "sub")), script("^", part(x, "sup")), " ", part(x, "e")),
      rad = {
        deg <- trimws(part(x, "deg"))
        if (nzchar(deg)) paste0("root(", deg, ", ", part(x, "e"), ")")
        else paste0("sqrt(", part(x, "e"), ")")
      },
      d = {
        es <- vapply(xml2::xml_find_all(x, "./m:e", ns), rd, character(1))
        paste0(prop(x, "./m:dPr/m:begChr", "("),
               paste(es, collapse = prop(x, "./m:dPr/m:sepChr", "|")),
               prop(x, "./m:dPr/m:endChr", ")"))
      },
      nary = paste0(prop(x, "./m:naryPr/m:chr", "\u222b"), script("_", part(x, "sub")),
                    script("^", part(x, "sup")), " ", part(x, "e")),
      func = {
        arg <- part(x, "e")
        paste0(part(x, "fName"), if (!grepl("^[([]", keep_numbers_apart(arg))) " ", arg)
      },
      # A mean's bar and a hat are combining marks, so "x-bar" is not read as x.
      bar = paste0(part(x, "e"),
                   if (identical(prop(x, "./m:barPr/m:pos", "bot"), "top")) "\u0305" else "\u0332"),
      acc = paste0(part(x, "e"), prop(x, "./m:accPr/m:chr", "\u0302")),
      limLow = paste0(part(x, "e"), script("_", part(x, "lim"))),
      limUpp = paste0(part(x, "e"), script("^", part(x, "lim"))),
      eqArr = paste(vapply(xml2::xml_find_all(x, "./m:e", ns), rd, character(1)), collapse = "; "),
      m = paste0("[", paste(vapply(xml2::xml_find_all(x, "./m:mr", ns), function(r) {
        paste(vapply(xml2::xml_find_all(r, "./m:e", ns), rd, character(1)), collapse = ", ")
      }, character(1)), collapse = "; "), "]"),
      paste(vapply(docx_math_kids(x), rd, character(1)), collapse = ""))
  }
  trimws(gsub("[ \t]+", " ", rd(node)))
}

#' Which paragraph styles are headings, by style ID.
#'
#' A style is a heading when its name is one of Word's built-in heading names
#' ("heading 1" to "heading 9", "Title"), or when it sets an outline level,
#' directly or through the style it is based on. That second rule is what a
#' custom heading style ("Chapter", based on "Heading 1") relies on. NULL when
#' the file has no styles part.
#' @noRd
docx_heading_styles <- function(path) {
  if (!file.exists(path)) return(NULL)
  s <- tryCatch(xml2::read_xml(path), error = function(e) NULL)
  if (is.null(s)) return(NULL)
  ns <- docx_ns(s)
  styles <- xml2::xml_find_all(s, "//w:style[@w:type='paragraph']", ns)
  if (!length(styles)) return(logical(0))
  attr_of <- function(xpath) {
    vapply(styles, function(st) {
      node <- xml2::xml_find_first(st, xpath, ns)
      if (inherits(node, "xml_missing")) NA_character_
      else as_chr1(xml2::xml_attr(node, "w:val", ns), NA_character_)
    }, character(1))
  }
  id <- xml2::xml_attr(styles, "w:styleId", ns)
  name <- tolower(attr_of("./w:name"))
  based <- attr_of("./w:basedOn")
  level <- suppressWarnings(as.integer(attr_of("./w:pPr/w:outlineLvl")))
  # An outline level is inherited through basedOn. Resolved a fixed number of
  # times, so a chain that loops cannot hang the extractor.
  for (pass in seq_len(10L)) {
    missing <- is.na(level) & !is.na(based)
    if (!any(missing)) break
    level[missing] <- level[match(based[missing], id)]
  }
  head <- grepl("^(heading [1-9]|title)$", name) | (!is.na(level) & level <= 8L)
  stats::setNames(head, id)
}

#' Footnotes or endnotes by ID. The separators Word keeps in the same part carry
#' a `w:type` and are not notes.
#' @noRd
docx_notes <- function(path, what, scripts = character(0), hidden = "off") {
  if (!file.exists(path)) return(list())
  x <- tryCatch(xml2::read_xml(path), error = function(e) NULL)
  if (is.null(x)) return(list())
  ns <- docx_ns(x)
  notes <- xml2::xml_find_all(x, sprintf("//w:%s[not(@w:type) or @w:type='normal']", what), ns)
  if (!length(notes)) return(list())
  found <- if (hidden != "off") docx_hidden_runs(x, ns, hidden)
  ns <- c(ns, mc = .gr_compat_ns)
  scripts <- docx_part_scripts(x, ns, scripts)
  txt <- vapply(notes, function(n) {
    paras <- xml2::xml_find_all(n, ".//w:p[not(ancestor::mc:Fallback)]", ns)
    trimws(paste(vapply(paras, docx_para_text, character(1), ns = ns, scripts = scripts),
                 collapse = " "))
  }, character(1))
  ids <- xml2::xml_attr(notes, "w:id", ns)
  keep <- nzchar(txt) & !is.na(ids)
  out <- stats::setNames(as.list(txt[keep]), ids[keep])
  if (!is.null(found)) attr(out, "gr_hidden") <- found
  out
}

#' The blocks of an unzipped Word file, in reading order.
#'
#' Paragraphs are `body`, or `heading` when their style is one; the heading is
#' the `section` of what follows it. A table is one block per row, `table`, its
#' cells joined with " | ", and a table inside a cell is read as rows of its own
#' after the row that holds it. A footnote or endnote is a `footnote` block
#' placed straight after the paragraph or row that first cites it, numbered in
#' the order the text cites them, so it is read with what it annotates; one that
#' nothing cites goes at the end, and one whose citation a tracked change
#' deleted is left out. A text box is read after the paragraph it is anchored to.
#'
#' `scripts` is how superscript and subscript runs are read: "mark" as what
#' they are (see `resolve_scripts()`), "plain" as ordinary text, as before.
#' @noRd
docx_blocks <- function(dir, hidden = "off", scripts = "mark") {
  x <- xml2::read_xml(file.path(dir, "word", "document.xml"))
  ns <- c(docx_ns(x), mc = .gr_compat_ns)
  # Runs marked hidden, found (and under "drop" removed) before the text is
  # read; see doc-ingest-hidden.R.
  found <- if (!identical(hidden, "off")) docx_hidden_runs(x, ns, hidden)
  heading_styles <- docx_heading_styles(file.path(dir, "word", "styles.xml"))
  script_styles <- if (!identical(scripts, "plain")) {
    docx_script_styles(file.path(dir, "word", "styles.xml"))
  }
  notes <- list(
    footnote = docx_notes(file.path(dir, "word", "footnotes.xml"), "footnote", script_styles, hidden),
    endnote = docx_notes(file.path(dir, "word", "endnotes.xml"), "endnote", script_styles, hidden))
  if (hidden != "off") {
    for (part in notes) found <- rbind(found, attr(part, "gr_hidden"))
  }
  scripts <- docx_part_scripts(x, ns, script_styles)
  cited <- list(footnote = character(0), endnote = character(0))
  label <- c(footnote = "Footnote", endnote = "Endnote")

  # Grown by doubling: appending to a vector one block at a time copied it
  # every time, which made a long document take quadratic time.
  size <- 256L; n <- 0L
  text <- character(size); section <- character(size); kind <- character(size)
  current <- NA_character_
  emit <- function(t, k) {
    if (n == size) {
      size <<- size * 2L
      length(text) <<- size; length(section) <<- size; length(kind) <<- size
    }
    n <<- n + 1L
    text[n] <<- t
    section[n] <<- current
    kind[n] <<- k
  }
  is_heading <- function(p) {
    props <- xml2::xml_find_all(p, "./w:pPr/w:outlineLvl | ./w:pPr/w:pStyle", ns)
    if (!length(props)) return(FALSE)
    nm <- xml2::xml_name(props)
    val <- xml2::xml_attr(props, "w:val", ns)
    if ("outlineLvl" %in% nm) {
      lvl <- suppressWarnings(as.integer(val[nm == "outlineLvl"][1]))
      return(!is.na(lvl) && lvl <= 8L)
    }
    id <- as_chr1(val[nm == "pStyle"][1], "")
    # A style the styles part does not define (or no styles part at all): the
    # English style IDs are all there is to go on.
    if (!id %in% names(heading_styles)) return(grepl("^Heading|^Title", id, ignore.case = TRUE))
    isTRUE(unname(heading_styles[id]))
  }
  cite_notes <- function(node) {
    kept <- "[not(ancestor::w:del) and not(ancestor::w:moveFrom)]"
    refs <- xml2::xml_find_all(node, paste0(".//w:footnoteReference", kept,
                                            " | .//w:endnoteReference", kept), ns)
    if (!length(refs)) return(invisible(NULL))
    what <- sub("Reference$", "", xml2::xml_name(refs))
    ids <- xml2::xml_attr(refs, "w:id", ns)
    for (i in seq_along(refs)) {
      w <- what[i]; id <- ids[i]
      if (is.na(id) || id %in% cited[[w]] || is.null(notes[[w]][[id]])) next
      cited[[w]] <<- c(cited[[w]], id)
      emit(sprintf("[%s %d] %s", label[[w]], length(cited[[w]]), notes[[w]][[id]]), "footnote")
    }
    invisible(NULL)
  }
  read_table <- function(tbl, depth) {
    # Rows and cells of THIS table, wherever a content control or custom XML
    # puts them, and not those of a table nested in one of its cells.
    level <- length(xml2::xml_find_all(tbl, "ancestor-or-self::w:tbl", ns))
    rows <- xml2::xml_find_all(tbl, sprintf(".//w:tr[count(ancestor::w:tbl) = %d]", level), ns)
    # Cells over several columns, and columns a row leaves out at its start.
    # A cell merged down (w:vMerge) needs no placing: Word writes an empty
    # cell in each row it covers.
    place <- if (length(xml2::xml_find_all(tbl, ".//w:gridSpan | .//w:gridBefore", ns))) {
      num <- function(nodes) cell_span(xml2::xml_attr(nodes, "w:val", ns))
      table_grid(lapply(rows, function(row) {
        cells <- xml2::xml_find_all(row, sprintf(".//w:tc[count(ancestor::w:tbl) = %d]", level), ns)
        before <- xml2::xml_find_first(row, "./w:trPr/w:gridBefore", ns)
        list(col = num(xml2::xml_find_first(cells, "./w:tcPr/w:gridSpan", ns)),
             row = rep(1L, length(cells)),
             before = if (inherits(before, "xml_missing")) 0L else num(before))
      }))
    }
    for (r in seq_along(rows)) {
      row <- rows[[r]]
      cells <- xml2::xml_find_all(row, sprintf(".//w:tc[count(ancestor::w:tbl) = %d]", level), ns)
      vals <- vapply(cells, function(cell) {
        paras <- xml2::xml_find_all(cell, sprintf(
          ".//w:p[not(ancestor::mc:Fallback) and count(ancestor::w:tbl) = %d]", level), ns)
        trimws(paste(vapply(paras, function(p) docx_para_text(
          p, ns, length(xml2::xml_find_all(p, "ancestor::w:txbxContent", ns)), scripts),
          character(1)), collapse = " "))
      }, character(1))
      if (!is.null(place)) {
        head <- r == 1L ||
          length(xml2::xml_find_all(row, "./w:trPr/w:tblHeader[not(@w:val='0' or @w:val='false')]", ns)) > 0L
        filled <- place(r, vals, head)
      } else filled <- vals
      if (any(nzchar(vals))) emit(paste(filled, collapse = " | "), "table")
      cite_notes(row)
      nested <- xml2::xml_find_all(row, sprintf(".//w:tbl[count(ancestor::w:tbl) = %d]", level), ns)
      for (inner in nested) read_table(inner, depth)
    }
  }
  walk <- function(nodes, depth) {
    for (node in nodes) {
      nm <- xml2::xml_name(node)
      if (identical(nm, "p")) {
        t <- trimws(docx_para_text(node, ns, depth, scripts))
        if (nzchar(t)) {
          if (is_heading(node)) {
            current <<- t
            emit(t, "heading")
          } else {
            emit(t, "body")
          }
        }
        cite_notes(node)
        # A text box drawn two ways (DrawingML, and VML for older readers)
        # holds its text twice; the fallback copy is not read.
        boxes <- xml2::xml_find_all(node, sprintf(paste0(
          ".//w:txbxContent[not(ancestor::mc:Fallback) and ",
          "count(ancestor::w:txbxContent) = %d]"), as.integer(depth)), ns)
        for (b in boxes) walk(xml2::xml_children(b), depth + 1L)
      } else if (identical(nm, "tbl")) {
        read_table(node, depth)
      } else if (nm %in% c("sdt", "customXml", "smartTag")) {
        inner <- xml2::xml_find_first(node, "./w:sdtContent", ns)
        walk(xml2::xml_children(if (inherits(inner, "xml_missing")) node else inner), depth)
      }
    }
  }
  body <- xml2::xml_find_first(x, "/w:document/w:body", ns)
  if (!inherits(body, "xml_missing")) walk(xml2::xml_children(body), 0L)

  # Notes nothing in the text cites, still part of the document.
  current <- NA_character_
  for (w in c("footnote", "endnote")) {
    gone <- xml2::xml_attr(xml2::xml_find_all(x, sprintf("//w:del//w:%sReference", w), ns),
                           "w:id", ns)
    for (id in setdiff(names(notes[[w]]), c(cited[[w]], gone))) {
      cited[[w]] <- c(cited[[w]], id)
      emit(sprintf("[%s %d] %s", label[[w]], length(cited[[w]]), notes[[w]][[id]]), "footnote")
    }
  }
  keep <- seq_len(n)
  out <- data.frame(text = text[keep], section = section[keep], kind = kind[keep],
                    stringsAsFactors = FALSE)
  if (!is.null(found)) attr(out, "gr_hidden") <- found
  out
}
