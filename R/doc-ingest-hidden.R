# doc-ingest-hidden.R: text a reader of the document does not see but a
# model would, found at ingest.
#
# Text can be hidden from a person and still reach the model: characters that
# do not print or that reorder what prints, HTML a browser does not show,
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

#' Why a node's own style hides it, or NA: display:none, visibility:hidden or
#' a font size of zero in an inline style attribute.
#' @noRd
html_style_hides <- function(style) {
  s <- tolower(gsub("[[:space:]]+", "", style))
  ifelse(grepl("display:none", s, fixed = TRUE), "display:none",
         ifelse(grepl("visibility:hidden", s, fixed = TRUE), "visibility:hidden",
                ifelse(grepl("font-size:0(\\.0*)?(px|pt|em|rem|%)?(;|!|$)", s, perl = TRUE),
                       "font-size:0", NA_character_)))
}

#' The elements of a parsed HTML page a browser does not show, as they are
#' marked in the page itself: the `hidden` attribute, `aria-hidden="true"`,
#' or an inline style that hides them. Only the outermost of nested hidden
#' elements is reported. Under `mode = "drop"` they are removed from `doc`.
#' Hiding done by a style sheet, a script or a colour is not found.
#' @noRd
html_hidden_nodes <- function(doc, mode) {
  cand <- xml2::xml_find_all(doc, "//*[@hidden or @aria-hidden or @style]")
  if (!length(cand)) return(hidden_empty())
  why <- vapply(cand, function(n) {
    if (!is.na(xml2::xml_attr(n, "hidden"))) return("hidden attribute")
    ah <- xml2::xml_attr(n, "aria-hidden")
    if (!is.na(ah) && tolower(trimws(ah)) == "true") return("aria-hidden")
    st <- xml2::xml_attr(n, "style")
    if (!is.na(st)) return(html_style_hides(st))
    NA_character_
  }, character(1))
  hid <- cand[!is.na(why)]
  why <- why[!is.na(why)]
  if (!length(hid)) return(hidden_empty())
  # The outermost only: a hidden element inside a hidden one is already in
  # its text.
  paths <- xml2::xml_path(hid)
  # paste0() of no paths and "/" is "/", which every path starts with, so the
  # other paths are checked only when there are some.
  inner <- vapply(seq_along(paths), function(i) {
    others <- paths[-i]
    length(others) > 0L && any(startsWith(paths[i], paste0(others, "/")))
  }, logical(1))
  hid <- hid[!inner]
  why <- why[!inner]
  text <- trimws(gsub("[[:space:]]+", " ", xml2::xml_text(hid)))
  keep <- nzchar(text)
  if (mode == "drop") xml2::xml_remove(hid)
  if (!any(keep)) return(hidden_empty())
  hidden_rows(paste0("html_", gsub("[^a-z0-9]+", "_", why[keep])), NA_integer_,
              text[keep], mode == "drop")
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
    paste(xml2::xml_text(xml2::xml_find_all(r, "./w:t", ns)), collapse = "")
  }, character(1))
  keep <- nzchar(trimws(text))
  if (mode == "drop") xml2::xml_remove(runs)
  hidden_rows("docx_vanish", NA_integer_, text[keep], mode == "drop")
}

#' Words of a PDF's text layer set too small to read (under `min_height`
#' points tall) or placed wholly outside the page, from pdftools::pdf_data().
#' Consecutive hidden words on a page are one finding. Under `mode = "drop"`
#' each finding is taken out of its page's text where it is found there,
#' with any spacing between its words; a finding not found as a run of words
#' in the page's text stays in it and is reported with `removed = FALSE`.
#' @return list(pages, found).
#' @noRd
pdf_hidden_words <- function(path, pages, mode, min_height = 2) {
  data <- tryCatch(pdftools::pdf_data(path), error = function(e) NULL)
  size <- tryCatch(pdftools::pdf_pagesize(path), error = function(e) NULL)
  if (is.null(data) || is.null(size)) return(list(pages = pages, found = hidden_empty()))
  found <- list()
  for (i in seq_along(data)) {
    d <- data[[i]]
    if (!is.data.frame(d) || !nrow(d) || i > nrow(size)) next
    w <- size$width[i]; h <- size$height[i]
    tiny <- d$height < min_height
    outside <- d$x + d$width <= 0 | d$y + d$height <= 0 | d$x >= w | d$y >= h
    hid <- tiny | outside
    if (!any(hid)) next
    runs <- rle(hid)
    end <- cumsum(runs$lengths)
    start <- end - runs$lengths + 1L
    for (k in which(runs$values)) {
      idx <- start[k]:end[k]
      words <- d$text[idx]
      txt <- paste(words, collapse = " ")
      if (!nzchar(trimws(txt))) next
      kind <- if (all(tiny[idx])) "pdf_tiny_text" else "pdf_off_page"
      removed <- FALSE
      if (mode == "drop" && i <= length(pages)) {
        pat <- paste(vapply(words, function(s) gsub("([][{}()+*^$|\\\\.?])", "\\\\\\1", s),
                            character(1)), collapse = "[[:space:]]+")
        if (grepl(pat, pages[i], perl = TRUE)) {
          pages[i] <- sub(pat, "", pages[i], perl = TRUE)
          removed <- TRUE
        }
      }
      found[[length(found) + 1L]] <- hidden_rows(kind, i, txt, removed)
    }
  }
  list(pages = pages, found = if (length(found)) do.call(rbind, found) else hidden_empty())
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
  warning(structure(class = c("gr_hidden_text", "gr_warning", "warning", "condition"),
                    list(message = msg, call = NULL)))
  invisible(NULL)
}
