# core-util-html.R: HTML and file helpers for reports written as pages.
#
# The audit report was the first caller, and these lived in
# doc-audit-report.R. They call only core functions (as_chr1(), gr_hash(),
# mark_utf8()), so any report, core or document layer, can use them without
# crossing the boundary that test-boundary.R checks.

#' Write UTF-8 text that is still UTF-8 on a machine with no UTF-8 locale.
#'
#' Two traps: `file(path, encoding = "UTF-8")` does
#' not mean "write UTF-8"; it means "re-encode from the native encoding on the
#' way out", so handing it strings that are already UTF-8 makes R convert them
#' through a C locale that cannot represent them. The result is "invalid char
#' string in output conversion", and the em dash silently lost. A binary connection plus
#' `useBytes = TRUE` writes the bytes that are there.
#'
#' And a connection passed inline to `writeLines()` is never closed, so the last
#' buffer is not flushed: the first attempt produced a report that stopped, mid
#' tag, at exactly 4096 bytes.
#' @noRd
write_utf8_lines <- function(lines, path) {
  con <- file(path, open = "wb")
  on.exit(close(con), add = TRUE)
  writeLines(mark_utf8(lines), con, useBytes = TRUE)
  invisible(path)
}

#' Escape text for HTML.
#'
#' Everything in this report is text somebody else wrote: a document, or a
#' model's reply to one. Interpolating that into HTML unescaped breaks the page
#' on the first angle bracket in a chemical formula, and turns a report meant to
#' be *shared* into a way of running whatever the document happened to contain.
#' `&` first, or the escapes escape each other.
#' @noRd
esc <- function(x) {
  x <- vapply(x, function(e) as_chr1(e, ""), character(1), USE.NAMES = FALSE)
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  x <- gsub(">", "&gt;", x, fixed = TRUE)
  x <- gsub('"', "&quot;", x, fixed = TRUE)
  gsub("'", "&#39;", x, fixed = TRUE)
}

#' A data frame as an HTML table.
#'
#' `flag` is a named list of predicates over a column; rows where one holds are
#' marked. It is how the report shows the parts of a run that went wrong without
#' the reader having to compare columns by eye.
#'
#' `caption`, when given, is written as the table's `<caption>`, escaped, so a
#' screen reader can name the table. `scope = TRUE` writes each header cell as
#' `<th scope="col">`, which ties every cell to its column header. With both at
#' their defaults the output is what it was before either existed.
#' @noRd
html_table <- function(df, numeric_cols = character(0), flag = list(), caption = NULL,
                       scope = FALSE) {
  if (!is.data.frame(df) || !nrow(df)) return("<p class='sub'>(nothing)</p>")
  # A document fetched from the web is named by its address, and an error
  # about it quotes the address; either can carry the link's credentials.
  # Here, because every table of documents in the report passes through.
  for (nm in intersect(c("document", "duplicate_of"), names(df))) {
    if (is.character(df[[nm]]) || is.factor(df[[nm]])) df[[nm]] <- report_url(df[[nm]])
  }
  for (nm in intersect(c("error", "warnings"), names(df))) {
    if (is.character(df[[nm]]) || is.factor(df[[nm]])) df[[nm]] <- report_url_text(df[[nm]])
  }
  cell <- function(v, col) {
    txt <- ifelse(is.na(v), "<span class='sub'>&mdash;</span>", esc(full_number(v)))
    cls <- if (col %in% numeric_cols) " class=\"num\"" else ""
    if (!is.null(flag[[col]])) {
      hit <- tryCatch(flag[[col]](v), error = function(e) rep(FALSE, length(v)))
      hit[is.na(hit)] <- FALSE
      txt[hit] <- sprintf("<span class='flag'>%s</span>", txt[hit])
    }
    sprintf("<td%s>%s</td>", cls, txt)
  }
  cells <- lapply(names(df), function(col) cell(df[[col]], col))
  body <- do.call(paste0, cells)
  th <- if (isTRUE(scope)) "<th scope=\"col\">%s</th>" else "<th>%s</th>"
  c("<table>",
    if (!is.null(caption)) sprintf("<caption>%s</caption>", esc(paste(caption, collapse = " "))),
    sprintf("<tr>%s</tr>", paste0(sprintf(th, esc(names(df))), collapse = "")),
    sprintf("<tr>%s</tr>", body), "</table>")
}

#' Numbers as text in full: 100000 and not "1e+05", with a point for the
#' decimal mark whatever `OutDec` is. Only a number of 1e15 or more, or below
#' 1e-5, keeps an exponent. Anything else is returned as it is.
#' @noRd
full_number <- function(v) {
  if (!is.numeric(v) || is.object(v)) return(v)
  vapply(v, function(z) {
    if (is.na(z)) return(NA_character_)
    format(z, digits = 15L, trim = TRUE, decimal.mark = ".",
           scientific = is.finite(z) && z != 0 && (abs(z) < 1e-5 || abs(z) >= 1e15))
  }, character(1), USE.NAMES = FALSE)
}

#' A web address as the report may show it: without a user name and password,
#' and with its query string and fragment replaced by a short fingerprint.
#'
#' Presigned and tokenised links (S3, GCS and Azure signatures, download
#' tokens) carry their credentials in the query, and the address was copied
#' whole into the document column, the headings and the fetch errors of a
#' report written to be handed to other people. The fingerprint keeps two
#' addresses that differ only in the query apart without showing either.
#'
#' Applied to an address with a scheme, and to one without a scheme that
#' starts with a dotted host followed by a path or a query, which is how a
#' corpus labels a fetched document (corpus_label() drops the scheme). There
#' only the query is hidden, not a "#" and what follows it, which in a file
#' name is part of the name. Anything else, a file name included, is returned
#' as it is.
#' @noRd
report_url <- function(x) {
  x <- as.character(x)
  out <- x
  # Vectorised, and one fingerprint per distinct query: every table of
  # documents in the report passes through here, some with thousands of rows.
  m <- regexpr("^[[:space:]]*https?://", x, ignore.case = TRUE)
  n <- ifelse(!is.na(m) & m > 0L, attr(m, "match.length"), 0L)
  rest <- substring(x, n + 1L)
  host <- "^([^/?#[:space:]]+@)?[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+(:[0-9]+)?[/?]"
  hit <- !is.na(x) & (n > 0L | grepl(host, rest, perl = TRUE))
  if (!any(hit)) return(out)
  scheme <- substr(x[hit], 1L, n[hit])
  # The user name and password, which sit before the last "@" ahead of the
  # path: a password may hold one itself.
  r <- sub("^[^/?#[:space:]]*@", "", rest[hit], perl = TRUE)
  at <- ifelse(n[hit] > 0L, regexpr("[?#]", r), regexpr("?", r, fixed = TRUE))
  q <- at > 0L
  if (any(q)) {
    hidden <- substring(r[q], at[q])
    u <- unique(hidden)
    fp <- vapply(u, function(h) substr(gr_hash(h), 1L, 6L), character(1), USE.NAMES = FALSE)
    r[q] <- paste0(substr(r[q], 1L, at[q] - 1L),
                   sprintf("?[query hidden %s]", fp[match(hidden, u)]))
  }
  out[hit] <- paste0(scheme, r)
  out
}

#' A web address as a trace keeps it: without its user name and password, and
#' with its query as the fingerprint report_url() gives. That follows a space
#' in place of the "?", so report_url() and this function leave a kept address
#' as it is. An address with neither is unchanged.
#' @noRd
stored_url <- function(x) {
  sub("?[query hidden ", " [query hidden ", report_url(x), fixed = TRUE)
}

#' A web address in running text, as a Perl regular expression. Its parts:
#' * `end`, what closes an address: an angle bracket, or a quote that no
#'   letter or digit follows, with the backslashes JSON text puts before one;
#' * `user`, the optional "name:password@". The password runs to the last "@"
#'   before a space, "/", "?" or "#", since it may hold "@" and quotes. It does
#'   not start at a port that closes the address ("https://a.org:80","b@c.org")
#'   and does not go on past an "@" whose host closes it, so an e-mail address
#'   further on in the text is not taken for the host;
#' * the rest, up to a space, a quote or an angle bracket.
#'
#' (*UCP) makes every space of Unicode a space, such as the ideographic one:
#' without it two addresses with one between them were read as one. The dot in
#' `host` is the first one, so a long host is read once, not once for each dot.
#' @noRd
.hr_url_in_text <- local({
  end <- "(?:[<>]|\\\\*['\"](?![a-z0-9]))"
  part <- "[^\\s/?#@:'\"<>\\\\]"
  label <- "[^\\s/?#@:'\"<>\\\\.]"
  host <- paste0("(?:\\[[^]\\s/?#@'\"<>]+\\]|localhost|", label, "*+\\.", part, "++|", part,
                 "++(?=:[0-9]))(?::[0-9]{1,5})?")
  word <- "[^\\s/?#@]*+"
  user <- paste0("(?:[^]\\s/?#@'\"<>:[]|'(?=[a-z0-9]))*+:(?![0-9]{1,5}", end, ")",
                 word, "(?:@(?!", host, end, ")", word, ")*@")
  paste0("(*UCP)https?://(?:", user, ")?[^\\s'\"<>]+")
})

#' `x` with every web address in it shown as report_url() shows one: for error
#' and warning text, which quotes the address it failed to fetch.
#'
#' A quote or an angle bracket ends an address, except inside a user name and
#' password, where one can be part of the password.
#' @noRd
report_url_text <- function(x) {
  x <- as.character(x)
  if (!any(grepl("://", x, fixed = TRUE, useBytes = TRUE))) return(x)
  # A stray byte would make the search below fail; what is shown is valid.
  x <- mask_valid_utf8(x)
  has <- !is.na(x) & grepl("https?://", x, ignore.case = TRUE)
  if (!any(has)) return(x)
  m <- gregexpr(.hr_url_in_text, x[has], ignore.case = TRUE, perl = TRUE)
  found <- regmatches(x[has], m)
  shown <- report_url(unlist(found, use.names = FALSE))
  regmatches(x[has], m) <- unname(split(shown, factor(rep(seq_along(found), lengths(found)),
                                                      levels = seq_along(found))))
  x
}
