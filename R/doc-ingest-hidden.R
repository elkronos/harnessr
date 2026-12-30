# doc-ingest-hidden.R: text a reader of the document does not see but a
# model would, found at ingest.
#
# Text can be hidden from a person and still reach the model: characters that
# do not print or that reorder what prints, HTML a browser does not show
# (and HTML marked aria-hidden, which is shown and only reported),
# Word runs marked hidden, PDF text too small to read or placed off the page.
# Under hidden_text = "flag" each finding is recorded on the document
# (stats$hidden_text), in the trace and as a warning; under "drop" it is also
# taken out of the text. It reports what it finds and makes no safety
# claim: white text on a white
# background in a PDF, text behind an image, and text the same colour as an
# HTML page's background need rendering to see and are not found.

#' Characters that print nothing or reorder what prints. U+200C (ZWNJ) and
#' U+200D (ZWJ) are left out: Persian, Indic scripts and emoji sequences use
#' them, as the control_chars cleaner's comment says.
#' @noRd
.gr_hidden_char_classes <- local({
  # Built from code points: R refuses bidi controls written in its source,
  # even as escapes.
  ch <- function(...) intToUtf8(c(...), multiple = TRUE)
  rng <- function(a, b) paste0(intToUtf8(a), "-", intToUtf8(b))
  cls <- function(...) paste0("[", paste0(c(...), collapse = ""), "]")
  list(
    bidi_control = cls(rng(0x202a, 0x202e), rng(0x2066, 0x2069), ch(0x200e, 0x200f, 0x061c)),
    zero_width = cls(ch(0x200b), rng(0x2060, 0x2064), ch(0xfeff, 0x180e)),
    tag_characters = cls(ch(0xe0001), rng(0xe0020, 0xe007f))
  )
})

#' One empty findings table, the shape every finder returns.
#' @noRd
hidden_empty <- function() {
  data.frame(kind = character(0), page = integer(0), chars = integer(0), text = character(0),
             removed = logical(0), stringsAsFactors = FALSE)
}

#' Findings from the parts a finder gathered, as one table.
#' @noRd
hidden_rows <- function(kind, page, text, removed, chars = nchar(text)) {
  if (!length(kind) || !length(text)) return(hidden_empty())
  n <- length(text)
  data.frame(kind = rep_len(kind, n), page = rep_len(as.integer(page), n),
             chars = rep_len(as.integer(chars), n),
             text = substr(hidden_chars_strip(text), 1L, 200L),
             removed = rep_len(as.logical(removed), n),
             stringsAsFactors = FALSE)
}

#' Text with every character of .gr_hidden_char_classes taken out, so what a
#' finding shows carries none of what it reports.
#' @noRd
hidden_chars_strip <- function(text) {
  for (pat in .gr_hidden_char_classes) text <- gsub(pat, "", text, perl = TRUE)
  text
}

#' Find, and under `mode = "drop"` remove, the characters of
#' .gr_hidden_char_classes in each of `text`. A run of tag characters, which
#' spell ASCII out of sight (U+E0041 is a hidden "A"), is reported with the
#' text it spells; other characters are reported with the words around them.
#' @return list(text, found): the text, with the characters removed under
#'   "drop", and a findings table, one row per block and class.
#' @noRd
hidden_chars_scan <- function(text, page, mode) {
  found <- list()
  for (cls in names(.gr_hidden_char_classes)) {
    pat <- .gr_hidden_char_classes[[cls]]
    hit <- grepl(pat, text, perl = TRUE)
    for (i in which(hit)) {
      m <- gregexpr(pat, text[i], perl = TRUE)[[1]]
      shown <- if (cls == "tag_characters") {
        codes <- utf8ToInt(paste(regmatches(text[i], list(m))[[1]], collapse = ""))
        paste0("spells: ", intToUtf8(codes - 0xE0000L))
      } else {
        at <- m[1]
        ctx <- substr(text[i], max(1L, at - 40L), at + 40L)
        paste0("near: ", gsub(pat, "<?>", ctx, perl = TRUE))
      }
      found[[length(found) + 1L]] <- hidden_rows(cls, page[i], shown, mode == "drop",
                                                 chars = length(m))
    }
    if (mode == "drop" && any(hit)) text[hit] <- gsub(pat, "", text[hit], perl = TRUE)
  }
  list(text = text, found = if (length(found)) do.call(rbind, found) else hidden_empty())
}

#' The declarations of an inline style attribute, as list(property, value),
#' both lower case and trimmed, in the order they are written. Comments,
#' quoted strings and what is inside brackets are taken out first, so a ";"
#' or ":" in a url() or a font name does not start a declaration. A value
#' loses its "!important".
#'
#' Comments, strings and unquoted url() are taken out in one pass from left
#' to right, so the one that opens first wins, as in a browser: a "/*" in a
#' string or a url is no comment, and a quote in a comment opens no string.
#' A comment may hold a line break. A string may hold an escaped quote and
#' ends at a line break that is not escaped. Taking them out one kind after
#' the other let a "/*" in a string swallow a real `display:none` after it.
#' White space is any of CSS's, form feed too.
#' @noRd
html_style_declarations <- function(style) {
  none <- list(property = character(0), value = character(0))
  if (length(style) != 1L || is.na(style)) return(none)
  s <- tolower(style)
  s <- gsub(html_style_skip, " ", s, perl = TRUE)
  # Innermost brackets first, until none is left.
  repeat {
    t <- gsub("\\([^()]*\\)", " ", s, perl = TRUE)
    if (identical(t, s)) break
    s <- t
  }
  decl <- strsplit(s, ";", fixed = TRUE)[[1]]
  at <- regexpr(":", decl, fixed = TRUE)
  decl <- decl[at > 0L]
  at <- at[at > 0L]
  if (!length(decl)) return(none)
  value <- substr(decl, at + 1L, nchar(decl))
  value <- sub("![[:space:]]*important[[:space:]]*$", "", value, perl = TRUE)
  list(property = trimws(substr(decl, 1L, at - 1L), whitespace = "[[:space:]]"),
       value = trimws(gsub("[[:space:]]+", " ", value)))
}

#' What html_style_declarations() takes out before it splits a style: a
#' comment, a double or single quoted string, or a url() with no quotes.
#' @noRd
html_style_skip <- paste0(
  "(?s)/\\*.*?(?:\\*/|\\z)",
  "|\"(?:\\\\(?:\r\n|.)|[^\"\\\\\n\r\f])*\"?",
  "|'(?:\\\\(?:\r\n|.)|[^'\\\\\n\r\f])*'?",
  "|url\\((?:\\\\.|[^)\"'\\\\])*\\)")

#' Why a node's own style hides it, or NA: display:none, visibility:hidden,
#' visibility:collapse, content-visibility:hidden or a font size of zero in
#' an inline style attribute.
#'
#' The style is read as declarations and the property name is compared
#' whole. Looking for "visibility:hidden" anywhere in the style read
#' `backface-visibility: hidden`, which hides nothing, as hidden, and under
#' "drop" deleted the visible text of the element. A custom property
#' (`--display: none`) hides nothing either.
#'
#' Any declaration that hides counts, also when a later one of the same
#' property shows the element again: the finder does not work out which of
#' two declarations a browser would keep. The `font` shorthand, `opacity`
#' and sizes that are small but not zero are not read.
#' @noRd
html_style_hides <- function(style) {
  vapply(as.character(style), function(st) {
    d <- html_style_declarations(st)
    val <- function(property) d$value[d$property == property]
    if ("none" %in% val("display")) return("display:none")
    vis <- val("visibility")
    if ("hidden" %in% vis) return("visibility:hidden")
    if ("collapse" %in% vis) return("visibility:collapse")
    # The element's box stays, what is inside it is not drawn.
    if ("hidden" %in% val("content-visibility")) return("content-visibility:hidden")
    # Zero with any unit or none: 0, 0px, 0.0em, .0rem, 0%.
    if (any(grepl("^[+-]?(0+(\\.0*)?|\\.0+)([a-z]+|%)?$", val("font-size"), perl = TRUE))) {
      return("font-size:0")
    }
    NA_character_
  }, character(1), USE.NAMES = FALSE)
}

#' The elements of a parsed HTML page a browser does not show, as they are
#' marked in the page itself: the `hidden` attribute, or an inline style that
#' hides them. Only the outermost of nested hidden elements is reported.
#' Under `mode = "drop"` they are removed from `doc`. Hiding done by a style
#' sheet, a script or a colour is not found.
#'
#' `aria-hidden="true"` is reported too, as `html_aria_hidden`, but never
#' removed: it takes an element out of what a screen reader says and leaves
#' it on the screen, so its text is text a reader does see. Removing it
#' deleted visible figures and kept the screen-reader wording beside them.
#' An element that is both `aria-hidden` and hidden by its own attribute or
#' style is reported as hidden; a hidden element inside an `aria-hidden` one
#' is reported, and removed, on its own.
#' @noRd
html_hidden_nodes <- function(doc, mode) {
  cand <- xml2::xml_find_all(doc, "//*[@hidden or @aria-hidden or @style]")
  if (!length(cand)) return(hidden_empty())
  why <- vapply(cand, function(n) {
    if (!is.na(xml2::xml_attr(n, "hidden"))) return("hidden attribute")
    st <- xml2::xml_attr(n, "style")
    by_style <- if (is.na(st)) NA_character_ else html_style_hides(st)
    if (!is.na(by_style)) return(by_style)
    ah <- xml2::xml_attr(n, "aria-hidden")
    if (!is.na(ah) && tolower(trimws(ah)) == "true") return("aria-hidden")
    NA_character_
  }, character(1))
  hid <- cand[!is.na(why)]
  why <- why[!is.na(why)]
  if (!length(hid)) return(hidden_empty())
  # Shown on screen: reported, never removed.
  shown <- why == "aria-hidden"
  # The outermost only: a hidden element inside a hidden one is already in
  # its text. An aria-hidden element does not hide what is inside it, so a
  # hidden element is inner only to another hidden one, and an aria-hidden
  # element to any other.
  paths <- xml2::xml_path(hid)
  # paste0() of no paths and "/" is "/", which every path starts with, so the
  # other paths are checked only when there are some.
  inner <- vapply(seq_along(paths), function(i) {
    others <- paths[if (shown[i]) -i else setdiff(which(!shown), i)]
    length(others) > 0L && any(startsWith(paths[i], paste0(others, "/")))
  }, logical(1))
  hid <- hid[!inner]
  why <- why[!inner]
  shown <- shown[!inner]
  squash <- function(nodes) trimws(gsub("[[:space:]]+", " ", xml2::xml_text(nodes)))
  text <- squash(hid)
  if (mode == "drop") {
    xml2::xml_remove(hid[!shown])
    # What an aria-hidden element still holds once the hidden elements inside
    # it are gone.
    if (any(shown)) text[shown] <- squash(hid[shown])
  }
  keep <- nzchar(text)
  if (!any(keep)) return(hidden_empty())
  hidden_rows(paste0("html_", gsub("[^a-z0-9]+", "_", why[keep])), NA_integer_,
              text[keep], mode == "drop" & !shown[keep])
}

#' The runs of a Word document marked hidden (`w:vanish` in the run's
#' properties, not switched off with `w:val="0"` or `"false"`). Under
#' `mode = "drop"` they are removed from the parsed part.
#' @noRd
docx_hidden_runs <- function(x, ns, mode) {
  runs <- xml2::xml_find_all(x, "//w:r[w:rPr/w:vanish]", ns)
  if (!length(runs)) return(hidden_empty())
  off <- vapply(runs, function(r) {
    v <- xml2::xml_attr(xml2::xml_find_first(r, "./w:rPr/w:vanish", ns), "w:val", ns)
    !is.na(v) && tolower(v) %in% c("0", "false", "off")
  }, logical(1))
  runs <- runs[!off]
  if (!length(runs)) return(hidden_empty())
  text <- vapply(runs, function(r) {
    # With what docx_para_text() reads from a run's fallback.
    paste(xml2::xml_text(xml2::xml_find_all(r, paste0(
      "./w:t | ./*[local-name()='AlternateContent']/*[local-name()='Fallback']/w:t"), ns)),
      collapse = "")
  }, character(1))
  keep <- nzchar(trimws(text))
  if (mode == "drop") xml2::xml_remove(runs)
  hidden_rows("docx_vanish", NA_integer_, text[keep], mode == "drop")
}

#' Words of a PDF's text layer set too small to read (under `min_height`
#' points tall) or placed wholly outside the page, from pdftools::pdf_data().
#' Consecutive hidden words on a page are one finding. Under `mode = "drop"`
#' each finding is taken out of its page's text where hidden_run_cut() can
#' tell which words of the text are the hidden ones (`context` is the most
#' words either side it reads to tell); a finding it cannot place stays in
#' the text and is reported with `removed = FALSE`.
#' @return list(pages, found).
#' @noRd
pdf_hidden_words <- function(path, pages, mode, min_height = 2, context = 3L) {
  data <- tryCatch(pdftools::pdf_data(path), error = function(e) NULL)
  size <- tryCatch(pdftools::pdf_pagesize(path), error = function(e) NULL)
  if (is.null(data) || is.null(size)) return(list(pages = pages, found = hidden_empty()))
  found <- list()
  for (i in seq_along(data)) {
    d <- data[[i]]
    if (!is.data.frame(d) || !nrow(d) || i > nrow(size)) next
    # pdf_pagesize() gives the page before /Rotate is applied and pdf_data()
    # the words after it, so on a page turned on its side the two are swapped.
    # The longer side bounds both: a word past it is outside either way up.
    w <- h <- max(size$width[i], size$height[i])
    tiny <- d$height < min_height
    outside <- d$x + d$width <= 0 | d$y + d$height <= 0 | d$x >= w | d$y >= h
    hid <- tiny | outside
    if (!any(hid)) next
    runs <- rle(hid)
    end <- cumsum(runs$lengths)
    start <- end - runs$lengths + 1L
    # The page's words still in its text, by their row in `d`: a run taken
    # out of the text is taken out of these too, so the two stay in step.
    live <- seq_len(nrow(d))
    for (k in which(runs$values)) {
      idx <- start[k]:end[k]
      words <- d$text[idx]
      txt <- paste(words, collapse = " ")
      if (!nzchar(trimws(txt))) next
      kind <- if (all(tiny[idx])) "pdf_tiny_text" else "pdf_off_page"
      removed <- FALSE
      if (mode == "drop" && i <= length(pages)) {
        cut <- hidden_run_cut(pages[i], d$text[live], hid[live], which(live %in% idx), context)
        if (!is.null(cut)) {
          pages[i] <- cut
          live <- setdiff(live, idx)
          removed <- TRUE
        }
      }
      found[[length(found) + 1L]] <- hidden_rows(kind, i, txt, removed)
    }
  }
  list(pages = pages, found = if (length(found)) do.call(rbind, found) else hidden_empty())
}

#' Take one run of hidden words out of a page's text, or return NULL when
#' the text does not say which of its words they are.
#'
#' `words` are the page's words in pdf_data() order, `hid` marks the hidden
#' ones, and `at` are the positions of the run, which are consecutive. The
#' text has no coordinates, so the run is found in it as whole words, and it
#' is cut only where that cannot be a visible copy of the same words:
#'
#' - the text holds the run as many times as `words` does (otherwise the two
#'   do not line up, and nothing is cut); and
#' - either every copy in `words` is hidden, so whichever the text shows
#'   first is a hidden one, or the run together with up to `context` of the
#'   words beside it occurs once in `words` and once in the text.
#'
#' Deleting the first match of the words anywhere on the page took out a
#' visible "approve" and left the hidden one, with `removed = TRUE`.
#' @noRd
hidden_run_cut <- function(page, words, hid, at, context = 3L) {
  n <- length(words)
  if (!length(at) || is.na(page) || anyNA(words)) return(NULL)
  s <- at[1L]; e <- at[length(at)]
  esc <- function(w) gsub("([][{}()+*^$|\\\\.?])", "\\\\\\1", w)
  gap <- "[[:space:]]+"
  # Where `seq` starts in `words`, every time it occurs.
  starts_of <- function(seq) {
    len <- length(seq)
    if (len > n) return(integer(0))
    from <- seq_len(n - len + 1L)
    for (j in seq_len(len)) from <- from[words[from + j - 1L] == seq[j]]
    from
  }
  # The run with `b` words before it and `a` after: its matches in the text,
  # with the run itself as the one capture.
  in_text <- function(b, a) {
    pat <- paste0("(?<!\\S)",
                  if (b > 0L) paste0(paste(esc(words[(s - b):(s - 1L)]), collapse = gap), gap),
                  "(", paste(esc(words[s:e]), collapse = gap), ")",
                  if (a > 0L) paste0("(?=", gap, paste(esc(words[(e + 1L):(e + a)]), collapse = gap),
                                     "(?!\\S))")
                  else "(?!\\S)")
    m <- gregexpr(pat, page, perl = TRUE)[[1]]
    if (m[1L] < 0L) return(NULL)
    list(n = length(m), start = attr(m, "capture.start")[1L, 1L],
         length = attr(m, "capture.length")[1L, 1L])
  }
  cut_at <- function(m) {
    paste0(substr(page, 1L, m$start - 1L), substr(page, m$start + m$length, nchar(page)))
  }
  bare <- in_text(0L, 0L)
  copies <- starts_of(words[s:e])
  if (is.null(bare) || bare$n != length(copies)) return(NULL)
  all_hidden <- all(vapply(copies, function(j) all(hid[j:(j + e - s)]), logical(1)))
  if (bare$n == 1L || all_hidden) return(cut_at(bare))
  # A `context` that cannot be read means no neighbouring words: the run stays.
  context <- suppressWarnings(as.integer(context))
  context <- if (length(context) == 1L && !is.na(context)) max(0L, context) else 0L
  for (c in seq_len(context)) {
    b <- min(c, s - 1L); a <- min(c, n - e)
    for (side in list(c(b, a), c(b, 0L), c(0L, a))) {
      if (!any(side > 0L)) next
      if (length(starts_of(words[(s - side[1L]):(e + side[2L])])) != 1L) next
      m <- in_text(side[1L], side[2L])
      if (!is.null(m) && m$n == 1L) return(cut_at(m))
    }
  }
  NULL
}

#' What gr_ingest() records for the hidden text it found: the warning, with a
#' count by kind, and nothing when there is none. The warning carries no
#' call, so the console does not name this internal function.
#' @noRd
hidden_warn <- function(found, mode, label) {
  if (!nrow(found)) return(invisible(NULL))
  by <- table(factor(found$kind, levels = unique(found$kind)))
  msg <- sprintf(paste0("'%s' holds text a reader would not see: %s. %s See ",
                        "`stats$hidden_text` of the document."),
                 label, paste(sprintf("%d %s", as.integer(by), names(by)), collapse = ", "),
                 if (mode == "drop") sprintf("%d of %d were removed.", sum(found$removed),
                                             nrow(found))
                 else "It was kept (hidden_text = \"flag\").")
  # aria-hidden text is on the screen: say so, since the first sentence does
  # not hold for it.
  if (any(found$kind == "html_aria_hidden")) {
    msg <- paste(msg, paste0("html_aria_hidden text is hidden from screen readers only: it is ",
                             "shown on the page, and is reported but never removed."))
  }
  warning(structure(class = c("gr_hidden_text", "gr_warning", "warning", "condition"),
                    list(message = msg, call = NULL)))
  invisible(NULL)
}
