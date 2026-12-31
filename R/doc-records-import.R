# doc-records-import.R: the search, as the reference manager exported it.
#
# WHY THIS FILE EXISTS
# Everything else in this package starts from a folder of documents, which is
# already past the step that decides whether a review can be reproduced. A
# folder cannot say which databases were searched, with what query, on what
# date, how many records came back, or which of them were never obtained. Those
# are PRISMA items 6, 7 and 16, and no amount of care downstream substitutes for
# them: a review that cannot state its search is not a systematic review however
# good its extraction is.
#
# A reference-manager export says all of it, and is the file every researcher
# already has. Reading it also fixes something subtler. `gr_synthesise()` cites
# by author and year, and until now those came from asking a model to read a
# title page, so the one part of a citation that must be exactly right was the
# part with the loosest guarantee. From an export they are data. The model is
# never shown them and never asserts them; they are joined on afterwards.
#
# WHY NOT synthesisr OR revtools
# Both are good and both are heavier than this needs to be. RIS is one tag per
# line and BibTeX is braces; the parsing is not the hard part. The hard part is
# the dialect drift between what Scopus, Web of Science, PubMed, Scholar and
# EndNote each call the same field, and a dependency does not remove that. It
# moves it somewhere this package cannot see. Everything here is base R.

#' RIS tags, mapped to the fields this package uses.
#'
#' A record type may use several tags for one idea and databases disagree about
#' which. Order matters: the first tag present wins, so the more specific tag is
#' listed first.
#' @noRd
.gr_ris_map <- list(
  type     = "TY",
  authors  = c("AU", "A1", "A2", "A3", "A4"),
  # DP is the drift this map exists for: it is "database provider" in the RIS
  # specification and "date of publication" in what PubMed exports. Listed last
  # among the year aliases, so a file carrying a real PY is unaffected, and the
  # four-digit rule below rejects it if it really was a provider name.
  year     = c("PY", "Y1", "DA", "DP"),
  title    = c("TI", "T1", "BT"),
  # T2 is the journal for an article and the book for a chapter; JO/JF/JA are
  # what the older exporters use, and Scopus emits both.
  venue    = c("JO", "JF", "JA", "T2", "T3", "SO"),
  volume   = "VL",
  issue    = c("IS", "CP"),
  pages    = c("SP", "BP"),
  doi      = c("DO", "DI"),
  abstract = c("AB", "N2"),
  keywords = "KW",
  url      = c("UR", "L1", "L2"),
  # Where the PDF is, when the manager wrote one out. EndNote and Zotero both
  # use L1; Mendeley uses a "file" tag in BibTeX.
  file     = c("L1", "LK"),
  database = "DB",
  accession = c("AN", "ID")
)

#' BibTeX fields, likewise.
#' @noRd
.gr_bib_map <- list(
  authors  = "author",
  year     = c("year", "date"),
  title    = "title",
  venue    = c("journal", "booktitle", "journaltitle", "publisher"),
  volume   = "volume",
  issue    = c("number", "issue"),
  pages    = "pages",
  doi      = "doi",
  abstract = "abstract",
  keywords = c("keywords", "keyword"),
  url      = "url",
  file     = "file",
  database = c("database", "source")
)

#' The columns every record set has, whatever it was read from.
#' @noRd
.gr_record_cols <- c("record_id", "type", "authors", "year", "title", "venue",
                     "volume", "issue", "pages", "doi", "abstract", "keywords",
                     "url", "file", "database", "accession", "source_file")

#' @noRd
empty_records <- function() {
  out <- as.data.frame(stats::setNames(
    replicate(length(.gr_record_cols), character(0), simplify = FALSE), .gr_record_cols),
    stringsAsFactors = FALSE)
  out$record_id <- integer(0)
  out
}

#' The tags the RIS specification defines.
#' @noRd
.gr_ris_tags <- c(
  "TY", "ER", "A1", "A2", "A3", "A4", "AB", "AD", "AN", "AU", "AV", "BT", "C1", "C2", "C3",
  "C4", "C5", "C6", "C7", "C8", "CA", "CN", "CP", "CT", "CY", "DA", "DB", "DI", "DO", "DP",
  "ED", "EP", "ET", "ID", "IS", "J1", "J2", "JA", "JF", "JO", "KW", "L1", "L2", "L3", "L4",
  "LA", "LB", "LK", "M1", "M2", "M3", "N1", "N2", "NV", "OP", "PB", "PP", "PY", "RI", "RN",
  "RP", "SE", "SN", "SO", "SP", "ST", "T1", "T2", "T3", "TA", "TI", "TT", "U1", "U2", "U3",
  "U4", "U5", "UR", "VL", "VO", "Y1", "Y2")

#' The tag of each RIS line, and its value; NA for a line that is not a tag.
#'
#' A tag line is "AU  - Smith, J.": exactly two characters, two spaces and a
#' hyphen. The pattern this replaced took zero to two spaces and tags of up to
#' four characters, so a wrapped abstract line was read as a tag: "ER-positive
#' tumours ..." ended the record there, and the year and DOI after it were
#' lost, and "HER2-negative disease ..." was cut out of the abstract as a tag of
#' its own. One space before the hyphen is still read, but only for a tag the
#' RIS specification defines and only with a space or nothing after the
#' hyphen, which is not how a wrapped sentence looks. An `ER` with nothing
#' after it ends a record however it is spaced.
#' @noRd
ris_tags <- function(lines) {
  std <- grepl("^[A-Z][A-Z0-9]  -", lines)
  known <- unique(c(.gr_ris_tags, unlist(.gr_ris_map, use.names = FALSE)))
  # Not ER: "ER - positive tumours" is a line of an abstract, and an ER that
  # ends a record has nothing after it (`end`).
  one <- !std & grepl(sprintf("^(?:%s) -(?: |$)", paste(setdiff(known, "ER"), collapse = "|")),
                      lines, perl = TRUE)
  end <- !std & !one & grepl("^ER {0,2}-[[:space:]]*$", lines)
  tag <- rep(NA_character_, length(lines))
  val <- rep(NA_character_, length(lines))
  # A start of record written otherwise: indented, in lower case, with other
  # spacing, or after an invisible character. Only a line that holds nothing
  # but the tag and a type, so no wrapped sentence is taken for one. Missed,
  # it lost the record, or joined it to the one before.
  type <- !std & !one & !end &
    grepl("^[\\s\u200b\ufeff]*(?i:TY)\\s{0,3}-\\s*[A-Za-z]{0,12}\\s*$", lines, perl = TRUE)
  hit <- std | one | end
  tag[hit] <- substr(lines[hit], 1L, 2L)
  tag[type] <- "TY"
  val[type] <- trimws(sub("^[^-]*-", "", lines[type]))
  val[std] <- trimws(substring(lines[std], 6L))
  val[one] <- trimws(substring(lines[one], 5L))
  val[end] <- ""
  list(tag = tag, val = val)
}

#' Split a RIS file into records.
#'
#' A record starts at `TY  -` and ends at `ER  -`. Both are required by the
#' format and both are routinely mangled: some exporters omit the trailing `ER`
#' on the last record, and Scholar writes `TY  - ` with no type. Splitting on
#' `ER` and tolerating a missing final one is what survives real files.
#'
#' Tagged lines outside every record are one whose `TY` was lost. With a title
#' or a DOI among them they are read as a record. Before, they were dropped
#' without a word, and the search counted one record less. They never join the
#' record after them, which would give one paper another's abstract. Only the
#' lines before the first `TY` of a file, when that record has no title or DOI
#' and they do, are its own, written out of order. The attributes `untyped` and
#' `stray` count the records read so and the blocks that held neither a title
#' nor a DOI.
#' @noRd
ris_records <- function(lines) {
  # A continuation line has no tag and belongs to the tag above. See ris_tags()
  # for what counts as a tag.
  rt <- ris_tags(lines)
  # The header and trailer lines of a file, which are no record's.
  rt$tag[rt$tag %in% c("FN", "VR", "EF")] <- NA_character_
  ends <- which(rt$tag %in% "ER")
  starts <- which(rt$tag %in% "TY")
  if (!length(starts)) return(list())
  block <- function(from, to) {
    tags <- list(); last <- NULL
    for (k in seq.int(from, length.out = to - from + 1L)) {
      if (!is.na(rt$tag[k])) {
        last <- rt$tag[k]
        tags[[last]] <- c(tags[[last]], rt$val[k])
      } else if (!is.null(last) && nzchar(trimws(lines[k]))) {
        # A wrapped abstract. Append to the tag it continues rather than
        # dropping it, which is how half an abstract goes missing.
        n <- length(tags[[last]])
        tags[[last]][n] <- paste(tags[[last]][n], trimws(lines[k]))
      }
    }
    tags
  }
  names_work <- function(tags) {
    !is.na(tag_value(tags, .gr_ris_map$title)) || !is.na(tag_value(tags, "DO"))
  }
  # Pair each start with the first end after it; a start with no end runs to the
  # next start, or to the end of the file.
  out <- list()
  untyped <- stray <- 0L
  # The tagged lines from `from` to `to`, which no record holds: one block for
  # each ER among them, and what is left before the next record. Returns that.
  outside <- function(from, to) {
    left <- NULL
    if (from > to) return(left)
    at <- from
    here <- from:to
    for (e in c(here[rt$tag[here] %in% "ER"], to + 1L)) {
      if (e > at && any(!is.na(rt$tag[at:(e - 1L)]))) {
        tags <- block(at, e - 1L)
        if (e > to) left <- tags
        else if (names_work(tags)) {
          out[[length(out) + 1L]] <<- tags
          untyped <<- untyped + 1L
        } else stray <<- stray + 1L
      }
      at <- e + 1L
    }
    left
  }
  free <- 1L
  for (i in seq_along(starts)) {
    s <- starts[i]
    nxt <- if (i < length(starts)) starts[i + 1L] - 1L else length(lines)
    # findInterval(), not ends[ends > s]: that scan grew with the file squared.
    k <- findInterval(s, ends) + 1L
    stop_at <- if (k <= length(ends)) min(ends[k] - 1L, nxt) else nxt
    tags <- block(s, max(s, stop_at))
    left <- outside(free, s - 1L)
    if (!is.null(left)) {
      if (!names_work(left)) {
        stray <- stray + 1L
      } else if (free == 1L && !names_work(tags)) {
        for (f in names(left)) tags[[f]] <- c(left[[f]], tags[[f]])
      } else {
        out[[length(out) + 1L]] <- left
        untyped <- untyped + 1L
      }
    }
    out[[length(out) + 1L]] <- tags
    free <- stop_at + 1L
  }
  left <- outside(free, length(lines))
  if (!is.null(left)) {
    if (names_work(left)) {
      out[[length(out) + 1L]] <- left
      untyped <- untyped + 1L
    } else stray <- stray + 1L
  }
  structure(out, untyped = untyped, stray = stray)
}

#' Pull one field out of a tag list, following the alias order.
#' @noRd
tag_value <- function(tags, aliases, collapse = "; ") {
  for (a in aliases) {
    v <- tags[[a]]
    if (is.null(v)) next
    v <- as.character(v)
    # The parsers trim what they read, so trimws(), two regex passes a call, is
    # only run on a value that needs it. It was most of the time of an import.
    if (any(grepl("^[ \t\r\n]|[ \t\r\n]$", v))) v <- trimws(v)
    v <- v[nzchar(v)]
    if (length(v)) return(paste(v, collapse = collapse))
  }
  NA_character_
}

#' The four digits read as a year, wherever they stand in a field.
#' @noRd
.gr_record_year <- "(?:1[6-9]|20)[0-9]{2}"

#' The year field of a tag list: the first alias that holds a year, or, where
#' none does, the first that holds anything. "in press" in one tag must not
#' hide the date another gives.
#' @noRd
tag_year <- function(tags, aliases) {
  for (a in aliases) {
    v <- tag_value(tags, a)
    if (grepl(.gr_record_year, v, perl = TRUE, useBytes = TRUE)) return(v)
  }
  tag_value(tags, aliases)
}

#' One data frame from the parsed records, each a named list of single strings.
#'
#' Each column is built once. A data frame per record, bound at the end, cost
#' about a millisecond a record: 20,000 records took most of half a minute.
#' @noRd
records_frame <- function(rows, source_file) {
  fields <- unique(unlist(lapply(rows, names), use.names = FALSE))
  cols <- lapply(fields, function(f) {
    vapply(rows, function(r) {
      v <- r[[f]]
      if (is.null(v)) NA_character_ else as.character(v)[1]
    }, character(1), USE.NAMES = FALSE)
  })
  names(cols) <- fields
  cols$source_file <- rep(source_file, length(rows))
  as.data.frame(cols, stringsAsFactors = FALSE)
}

#' "211-219" from the first page and the last, which RIS keeps in two tags. A
#' first page that is already a range, or is the last page too, stays as it is.
#' @noRd
ris_page_range <- function(first, last) {
  if (is.na(first) || is.na(last) || identical(first, last) ||
      grepl("[-\u2010-\u2015]", first, perl = TRUE)) return(first)
  paste0(first, "-", last)
}

#' Say that records were read although the line that starts one was missing, or
#' that lines belong to no record. `what` names the missing line.
#' @noRd
warn_records_mended <- function(source_file, untyped, what, stray = 0L) {
  said <- c(
    if (untyped) sprintf("%d record(s) have no %s and were read from their other fields",
                         untyped, what),
    if (stray) sprintf("%d group(s) of fields have no title and no DOI and were left out", stray))
  if (length(said)) {
    gr_warn(sprintf("In '%s', %s. Check the export.", source_file, paste(said, collapse = "; ")),
            class = "gr_export_mended")
  }
}

#' @noRd
records_from_ris <- function(lines, source_file) {
  recs <- ris_records(lines)
  if (!length(recs)) return(empty_records())
  warn_records_mended(source_file, attr(recs, "untyped"), "line 'TY  -'", attr(recs, "stray"))
  # Two titles in one tag are two records whose TY and ER are both missing.
  twice <- sum(vapply(recs, function(r) length(r[["TI"]]) > 1L || length(r[["T1"]]) > 1L,
                      logical(1)))
  if (twice) {
    gr_warn(sprintf(paste0("%d record(s) in '%s' have more than one title, so each may be two ",
                           "records that lost the lines between them. Check the export."),
                    twice, source_file), class = "gr_export_mended")
  }
  rows <- lapply(recs, function(tags) {
    vals <- lapply(names(.gr_ris_map), function(f) tag_value(tags, .gr_ris_map[[f]]))
    names(vals) <- names(.gr_ris_map)
    vals$year <- tag_year(tags, .gr_ris_map$year)
    vals$pages <- ris_page_range(vals$pages, tag_value(tags, "EP"))
    vals
  })
  finish_records(records_frame(rows, source_file))
}

#' MEDLINE tags (PubMed's own format), mapped as .gr_ris_map maps RIS.
#'
#' Authors and the DOI are not here: they need more than the first tag present
#' (see records_from_medline()).
#' @noRd
.gr_medline_map <- list(
  type     = "PT",
  year     = c("DP", "DEP"),
  title    = c("TI", "BTI"),
  venue    = c("JT", "TA"),
  volume   = "VI",
  issue    = "IP",
  pages    = "PG",
  abstract = "AB",
  keywords = c("OT", "MH"),
  accession = "PMID"
)

#' Split a PubMed file (.nbib, "PubMed" format in PubMed's Save menu) into
#' records.
#'
#' This is what PubMed's "Send to: Citation manager" writes, and it is not RIS:
#' a record starts at `PMID- `, tags are padded to four characters ("FAU - ",
#' "LID - "), and a long value continues on lines indented by six spaces. Read
#' as RIS it had no `TY` and gave no records, so the most searched database in
#' health reviews dropped out of "records identified" behind a warning that
#' blamed the file.
#' @noRd
medline_records <- function(lines) {
  tagged <- grepl("^[A-Z](?:[A-Z0-9]{3}|[A-Z0-9]{2} |[A-Z0-9]  )-(?: |$)", lines, perl = TRUE)
  tag <- ifelse(tagged, trimws(substr(lines, 1L, 4L)), NA_character_)
  val <- ifelse(tagged, trimws(substring(lines, 6L)), NA_character_)
  starts <- which(tag %in% "PMID")
  if (!length(starts)) return(list())
  # A blank line parts two records. A block after one with a title of its own,
  # where the record already has one, is a record whose PMID line was lost;
  # so is a titled block before the first PMID. Read on, its fields joined the
  # record before it.
  first <- which(!is.na(tag) & c(TRUE, !nzchar(trimws(lines[-length(lines)]))))
  lost <- first[!first %in% starts]
  if (length(lost)) {
    from <- c(0L, starts)[findInterval(lost, starts) + 1L]
    marks <- sort(unique(c(first, starts)))
    to <- c(marks, length(lines) + 1L)[findInterval(lost, marks) + 1L] - 1L
    # A chapter has a title (TI) and its book's (BTI): one of each is no second
    # record.
    again <- lapply(c("TI", "BTI"), function(t) {
      n <- cumsum(tag %in% t)
      n[to] > c(0L, n)[lost] & (from == 0L | c(0L, n)[lost] > c(0L, n)[from + 1L])
    })
    lost <- lost[again[[1]] | again[[2]]]
  }
  starts <- sort(c(starts, lost))
  ends <- c(starts[-1L] - 1L, length(lines))
  out <- lapply(seq_along(starts), function(i) {
    tg <- character(0); vl <- character(0)
    for (k in starts[i]:ends[i]) {
      if (!is.na(tag[k])) {
        tg <- c(tg, tag[k]); vl <- c(vl, val[k])
      } else if (length(tg) && grepl("^[[:space:]]", lines[k]) && nzchar(trimws(lines[k]))) {
        # A continuation, which PubMed indents. An unindented line that is not
        # a tag is not part of any field.
        vl[length(vl)] <- paste(vl[length(vl)], trimws(lines[k]))
      }
    }
    list(tag = tg, val = vl)
  })
  structure(out, untyped = length(lost))
}

#' @noRd
records_from_medline <- function(lines, source_file) {
  recs <- medline_records(lines)
  if (!length(recs)) return(empty_records())
  warn_records_mended(source_file, attr(recs, "untyped"), "line 'PMID- '")
  rows <- lapply(recs, function(r) {
    tags <- split(r$val, factor(r$tag, levels = unique(r$tag)))
    vals <- lapply(names(.gr_medline_map), function(f) tag_value(tags, .gr_medline_map[[f]]))
    names(vals) <- names(.gr_medline_map)
    vals$year <- tag_year(tags, .gr_medline_map$year)
    # Authors in the order they are listed: the full names (FAU) where the
    # record has them, else the short ones (AU), with a group author (CN) where
    # it stands in the list.
    au <- if ("FAU" %in% r$tag) c("FAU", "CN") else c("AU", "CN")
    who <- trimws(r$val[r$tag %in% au])
    vals$authors <- if (length(who[nzchar(who)])) paste(who[nzchar(who)], collapse = "; ") else NA_character_
    # "LID - 10.1000/xyz [doi]" and "AID - S0140-6736(20)30183-5 [pii]": the
    # DOI is the identifier marked as one.
    ids <- trimws(r$val[r$tag %in% c("LID", "AID")])
    doi <- sub("[[:space:]]*\\[doi\\]$", "", ids[grepl("\\[doi\\]$", ids)])
    vals$doi <- if (length(doi)) doi[1] else NA_character_
    vals
  })
  finish_records(records_frame(rows, source_file))
}

#' `@string`, `@preamble` and `@comment` are not records. They match the same
#' `@word{` opener, and each one became a row with all seventeen fields NA,
#' which dedupe_records() cannot collapse, because an NA key matches nothing,
#' and nothing else filters. JabRef, Mendeley and publisher exports all emit
#' them, so "records identified" (the first number of a PRISMA flow diagram)
#' came out too high by however many the file happened to carry.
#' @noRd
.gr_bib_skip <- c("string", "preamble", "comment")

#' Split a BibTeX file into entries.
#'
#' Brace-counting rather than a regex: a title containing braces (BibTeX's way
#' to protect capitalisation, so `{DNA}` is common) breaks any regex that
#' assumes the first `}` ends the field.
#'
#' In bytes, not characters. Once one letter anywhere in the file is not ASCII
#' the text is UTF-8, and R finds every character position it reports or takes
#' (gregexpr(), regmatches(), substr()) by walking from the start of the
#' string: a library of 8,000 entries with one accented name in it took 200 s
#' against 16 s for the same file in ASCII, with nothing to show it was not
#' hung. Braces and "@" are ASCII, so a byte offset never falls inside a
#' character. Each entry is still counted from its own opening brace: its
#' closing brace is the first brace after it that returns the depth to where it
#' was before the entry opened.
#'
#' The parenthesis form, `@article( key, ... )`, is valid BibTeX and is read
#' too. Only the brace form was, and the other was dropped without a word.
#'
#' Each body is named by its type in lower case. With `strings = TRUE` the
#' `@string` bodies are returned too, in their place among the entries, for the
#' macros they define.
#' @noRd
bib_entries <- function(txt, strings = FALSE) {
  txt <- paste(txt, collapse = "\n")
  starts <- gregexpr("@[A-Za-z]+[[:space:]]*[{(]", txt, perl = TRUE, useBytes = TRUE)[[1]]
  if (starts[1] == -1L) return(list())
  b <- charToRaw(txt)
  open <- as.integer(starts + attr(starts, "match.length") - 1L)
  paren <- b[open] == as.raw(0x28L)
  types <- tolower(vapply(seq_along(starts), function(k) {
    sub("[[:space:]]*[{(]$", "", rawToChar(b[(starts[k] + 1L):open[k]]))
  }, character(1)))
  brace <- which(b == as.raw(0x7bL) | b == as.raw(0x7dL))
  depth <- cumsum(ifelse(b[brace] == as.raw(0x7bL), 1L, -1L))     # after each brace
  at_depth <- split(seq_along(brace), depth)
  lines_at <- which(b == as.raw(0x0aL))
  # Brace depth after the byte at each position.
  depth_at <- function(p) {
    k <- findInterval(p, brace)
    ifelse(k == 0L, 0L, depth[pmax(k, 1L)])
  }
  # An entry may be written @article( ... ) as well as @article{ ... }. It
  # closes at the first ")" outside every brace and outside a quoted value, so
  # "(2nd ed.)" in a title does not end it.
  if (any(paren)) {
    rpar <- which(b == as.raw(0x29L))
    rpar_depth <- depth_at(rpar)
    quote <- which(b == as.raw(0x22L))
    # An umlaut written `\"u` is text, as bib_fields() reads it.
    esc <- quote > 1L & b[pmax(quote - 1L, 1L)] == as.raw(0x5cL) &
      as.integer(b[pmin(quote + 1L, length(b))]) %in% c(65:90, 97:123)
    quote <- quote[!esc]
    quote_depth <- depth_at(quote)
  }
  paren_close <- function(o) {
    base <- depth_at(o)
    cand <- rpar[rpar > o & rpar_depth == base]
    if (!length(cand)) return(NA_integer_)
    q <- quote[quote > o & quote_depth == base]
    ok <- findInterval(cand, q) %% 2L == 0L
    if (any(ok)) cand[which(ok)[1]] else NA_integer_
  }
  # Whether a marker begins its line and a key with its comma, or a field,
  # follows it.
  heads_line <- function(k) {
    from <- c(0L, lines_at)[findInterval(starts[k], lines_at) + 1L] + 1L
    lead <- if (from < starts[k]) rawToChar(b[from:(starts[k] - 1L)]) else ""
    if (grepl("[^[:space:]]", lead, perl = TRUE, useBytes = TRUE)) return(FALSE)
    grepl("^.[[:space:]]*[^[:space:],=\"{}]*[[:space:]]*[,=]",
          rawToChar(b[open[k]:min(length(b), open[k] + 400L)]), perl = TRUE, useBytes = TRUE)
  }
  out <- vector("list", length(starts))
  last_close <- 0L
  for (idx in seq_along(starts)) {
    macro <- identical(types[idx], "string")
    if (types[idx] %in% .gr_bib_skip && !(strings && macro)) next
    if (paren[idx]) {
      # "@who (2020)" inside an abstract is a sentence, not an entry.
      if (starts[idx] < last_close) next
      close <- paren_close(open[idx])
    } else {
      # Nor is "@mention{user}" inside one: it became a record with no title.
      # An entry that begins its own line is still read, since one stray brace
      # can make an entry seem to enclose all those after it.
      if (starts[idx] < last_close && !heads_line(idx)) next
      o <- match(open[idx], brace)
      # Depth moves one step at a time, so the first later brace at one level
      # below the opening brace is where it closes.
      v <- at_depth[[as.character(depth[o] - 1L)]]
      j <- if (is.null(v)) 0L else findInterval(o, v) + 1L
      close <- if (j >= 1L && j <= length(v)) brace[v[j]] else NA_integer_
    }
    body <- if (is.na(close) || close - 1L < open[idx] + 1L) "" else
      mark_utf8(rawToChar(b[(open[idx] + 1L):(close - 1L)]))
    if (paren[idx]) {
      # Text between entries is a comment in BibTeX, and "see @smith (2019)" in
      # one has no field. With no "name = value" it is not read as an entry.
      probe <- if (is.na(close)) rawToChar(b[open[idx]:min(length(b), open[idx] + 400L)]) else body
      if (!grepl("=", probe, fixed = TRUE, useBytes = TRUE)) next
    }
    if (is.na(close)) {
      if (macro) next                             # no record is lost with it
      # Silently dropping it removed a study from the review (from the counts,
      # from screening and from the flow diagram) with nothing to notice.
      gr_warn(sprintf(paste0("A BibTeX @%s entry beginning on line %d has no closing ",
                             "%s and was skipped; check the file for an unbalanced '%s'."),
                      types[idx], findInterval(starts[idx], lines_at) + 1L,
                      if (paren[idx]) "parenthesis" else "brace",
                      if (paren[idx]) "(" else "{"),
              class = "gr_bib_unterminated")
      next
    }
    last_close <- max(last_close, close)
    out[[idx]] <- body
  }
  names(out) <- types
  out[!vapply(out, is.null, logical(1))]
}

#' Split one entry's body into its `name = value` fields.
#'
#' The same depth counting bib_entries() uses, not a regex. The regex this
#' replaced allowed one level of braces inside a value, and real exports nest
#' deeper: `M{\"{u}}ller` (how Web of Science and BibDesk write an umlaut) and
#' `{{DNA}}` are two. The value then fell back to "up to the first comma", the
#' rest of it was rescanned for fields, and the last one seen won. As a result an
#' author list lost everyone after the first accented name, a title stopped at
#' its comma, and "year = 1999" in an abstract replaced the real year.
#'
#' A separator counts only at brace depth zero and outside a quoted value; a
#' quote inside braces (`{\"u}`) does not end one, and neither does one written
#' `\"`, which is not valid BibTeX but is how a hand-typed umlaut looks. Values
#' joined with `#` are concatenated. The first occurrence of a field wins, as it
#' does in BibTeX. A value ends where its braces or quotes close, so a
#' hand-edited file that left out the comma before the next field still reads
#' that field.
#'
#' `macros` holds the texts that `@string` blocks define, by lower-case name. A
#' bare part that is one of those names stands for its text; a braced or quoted
#' part never does.
#' @noRd
bib_fields <- function(body, macros = list()) {
  ch <- strsplit(body, "", fixed = TRUE)[[1]]
  n <- length(ch)
  if (!n) return(list())
  step <- (ch == "{") - (ch == "}")
  depth <- cumsum(step) - step                  # depth before each character
  # Quotes that open or close a value. An umlaut written `\"` makes it text:
  # counting `author="M\"uller, J."` as three quotes flipped the parity for the
  # rest of the entry, and its title and year were lost. Only when a letter or
  # a brace follows, as one does an accent: a value that ends in a backslash
  # ("... a line break\\") still closes at its quote.
  q <- ch == "\"" & depth == 0L &
    !(c("", ch[-n]) == "\\" & grepl("^[[:alpha:]{]$", c(ch[-1L], "")))
  inq <- (cumsum(q) - q) %% 2L == 1L
  top <- depth == 0L & !inq & !q
  ws <- grepl("^[[:space:]]$", ch)
  # The first of the sorted positions `x` that comes after `v`, or NA.
  after <- function(x, v) {
    k <- findInterval(v, x) + 1L
    if (k > length(x)) NA_integer_ else x[k]
  }
  eq_or_comma <- which(top & (ch == "=" | ch == ","))
  closes <- which(ch == "}" & depth == 1L)       # a brace that returns to depth zero
  quotes <- which(q)
  # A bare (unbraced, unquoted) value runs to the next comma, `#` or line end,
  # as the regex this replaced read it: `journal = Nature Medicine,` is two
  # words, not "Nature". It stops early only where the next word is the name of
  # a field (`year = 2022 month = jan`, a missing comma).
  stops <- which(ch == "\n" | ch == "\r" | (top & (ch == "," | ch == "#")))
  solid <- which(!ws)
  text <- function(a, b) if (a > b) "" else paste(ch[a:b], collapse = "")
  tags <- list()
  i <- 1L
  while (i <= n) {
    s <- after(eq_or_comma, i - 1L)
    if (is.na(s)) break
    # A comma before any "=": the citation key, or stray text.
    if (ch[s] == ",") { i <- s + 1L; next }
    nm <- tolower(sub("^.*[[:space:]]", "", trimws(text(i, s - 1L))))
    parts <- character(0)
    v <- after(solid, s)
    e <- n
    while (!is.na(v)) {
      if ((ch[v] == "{" && top[v]) || q[v]) {
        # An unclosed quote runs to the end of the entry rather than losing it.
        e <- after(if (q[v]) quotes else closes, v)
        parts <- c(parts, if (is.na(e)) text(v + 1L, n) else text(v + 1L, e - 1L))
        if (is.na(e)) e <- n
      } else if (top[v] && ch[v] %in% c(",", "#")) {
        e <- v - 1L                             # "name = ," is an empty value
      } else {
        e <- after(stops, v); e <- if (is.na(e)) n else e - 1L
        nxt <- regexpr("[[:space:]]+[[:alnum:]_:.+-]+[[:space:]]*=", text(v, e))
        if (nxt > 0L) e <- v + nxt - 2L
        while (e > v && ws[e]) e <- e - 1L
        bare <- text(v, e)
        parts <- c(parts, macros[[tolower(bare)]] %||% bare)
      }
      nx <- after(solid, e)
      v <- if (!is.na(nx) && ch[nx] == "#" && top[nx]) after(solid, nx) else NA_integer_
    }
    if (grepl("^[[:alnum:]_:.+-]+$", nm) && is.null(tags[[nm]])) {
      tags[[nm]] <- paste(parts, collapse = "")
    }
    nx <- after(solid, e)
    i <- if (is.na(nx)) n + 1L else if (ch[nx] == "," && top[nx]) nx + 1L else nx
  }
  tags
}

#' LaTeX accent commands, each with the letters it composes with.
#'
#' `from` and `to` are the letters and what each becomes under that accent,
#' from Unicode's canonical compositions. The letters include ones that already
#' carry an accent, so the second of two stacked accents composes as well: a
#' Vietnamese letter has two ("Nguy{\\~{\\^e}}n" is "Nguy\u1ec5n"), and so does
#' Pinyin's u-umlaut with a tone. An accent on a letter that has no composed
#' form keeps the combining mark after it.
#' @noRd
.gr_tex_accents <- local({
  # The Vietnamese letters that take a second accent.
  viet <- "\u00e2\u00ea\u00f4\u0103\u01a1\u01b0\u00c2\u00ca\u00d4\u0102\u01a0\u01af"
  acc <- list(
    list(cmd = "'", mark = "\u0301",
         from = paste0("acegiklmnoprsuwyzACEGIKLMNOPRSUWYZ", viet, "\u00fc\u00dc\u00e7\u00c7"),
         to = paste0("\u00e1\u0107\u00e9\u01f5\u00ed\u1e31\u013a\u1e3f\u0144\u00f3\u1e55\u0155",
                     "\u015b\u00fa\u1e83\u00fd\u017a\u00c1\u0106\u00c9\u01f4\u00cd\u1e30\u0139",
                     "\u1e3e\u0143\u00d3\u1e54\u0154\u015a\u00da\u1e82\u00dd\u0179",
                     "\u1ea5\u1ebf\u1ed1\u1eaf\u1edb\u1ee9\u1ea4\u1ebe\u1ed0\u1eae\u1eda\u1ee8",
                     "\u01d8\u01d7\u1e09\u1e08")),
    list(cmd = "`", mark = "\u0300", from = paste0("aeinouwyAEINOUWY", viet, "\u00fc\u00dc"),
         to = paste0("\u00e0\u00e8\u00ec\u01f9\u00f2\u00f9\u1e81\u1ef3\u00c0\u00c8\u00cc\u01f8",
                     "\u00d2\u00d9\u1e80\u1ef2",
                     "\u1ea7\u1ec1\u1ed3\u1eb1\u1edd\u1eeb\u1ea6\u1ec0\u1ed2\u1eb0\u1edc\u1eea",
                     "\u01dc\u01db")),
    list(cmd = "^", mark = "\u0302",
         from = paste0("aceghijosuwyzACEGHIJOSUWYZ", "\u1ea1\u1eb9\u1ecd\u1ea0\u1eb8\u1ecc"),
         to = paste0("\u00e2\u0109\u00ea\u011d\u0125\u00ee\u0135\u00f4\u015d\u00fb\u0175\u0177",
                     "\u1e91\u00c2\u0108\u00ca\u011c\u0124\u00ce\u0134\u00d4\u015c\u00db\u0174",
                     "\u0176\u1e90", "\u1ead\u1ec7\u1ed9\u1eac\u1ec6\u1ed8")),
    list(cmd = "\"", mark = "\u0308", from = "aehiotuwxyAEHIOUWXY",
         to = paste0("\u00e4\u00eb\u1e27\u00ef\u00f6\u1e97\u00fc\u1e85\u1e8d\u00ff\u00c4\u00cb",
                     "\u1e26\u00cf\u00d6\u00dc\u1e84\u1e8c\u0178")),
    list(cmd = "~", mark = "\u0303", from = paste0("aeinouvyAEINOUVY", viet),
         to = paste0("\u00e3\u1ebd\u0129\u00f1\u00f5\u0169\u1e7d\u1ef9\u00c3\u1ebc\u0128\u00d1",
                     "\u00d5\u0168\u1e7c\u1ef8",
                     "\u1eab\u1ec5\u1ed7\u1eb5\u1ee1\u1eef\u1eaa\u1ec4\u1ed6\u1eb4\u1ee0\u1eee")),
    list(cmd = "=", mark = "\u0304", from = "aegiouyAEGIOUY\u00fc\u00dc",
         to = paste0("\u0101\u0113\u1e21\u012b\u014d\u016b\u0233\u0100\u0112\u1e20\u012a\u014c",
                     "\u016a\u0232\u01d6\u01d5")),
    list(cmd = ".", mark = "\u0307", from = "cegzCEGIZ",
         to = "\u010b\u0117\u0121\u017c\u010a\u0116\u0120\u0130\u017b"),
    list(cmd = "u", mark = "\u0306", from = "aegiouAEGIOU\u1ea1\u1ea0",
         to = "\u0103\u0115\u011f\u012d\u014f\u016d\u0102\u0114\u011e\u012c\u014e\u016c\u1eb7\u1eb6"),
    list(cmd = "v", mark = "\u030c", from = "acdeghijklnorstuzACDEGHIKLNORSTUZ\u00fc\u00dc",
         to = paste0("\u01ce\u010d\u010f\u011b\u01e7\u021f\u01d0\u01f0\u01e9\u013e\u0148\u01d2",
                     "\u0159\u0161\u0165\u01d4\u017e\u01cd\u010c\u010e\u011a\u01e6\u021e\u01cf",
                     "\u01e8\u013d\u0147\u01d1\u0158\u0160\u0164\u01d3\u017d\u01da\u01d9")),
    list(cmd = "H", mark = "\u030b", from = "ouOU", to = "\u0151\u0171\u0150\u0170"),
    list(cmd = "c", mark = "\u0327", from = "cegklnrstCEGKLNRST",
         to = paste0("\u00e7\u0229\u0123\u0137\u013c\u0146\u0157\u015f\u0163\u00c7\u0228\u0122",
                     "\u0136\u013b\u0145\u0156\u015e\u0162")),
    list(cmd = "k", mark = "\u0328", from = "aeiouAEIOU",
         to = "\u0105\u0119\u012f\u01eb\u0173\u0104\u0118\u012e\u01ea\u0172"),
    list(cmd = "r", mark = "\u030a", from = "auAU", to = "\u00e5\u016f\u00c5\u016e"),
    list(cmd = "d", mark = "\u0323", from = paste0("adehiklmnorstuyzADEHIKLMNORSTUYZ", viet),
         to = paste0("\u1ea1\u1e0d\u1eb9\u1e25\u1ecb\u1e33\u1e37\u1e43\u1e47\u1ecd\u1e5b\u1e63",
                     "\u1e6d\u1ee5\u1ef5\u1e93\u1ea0\u1e0c\u1eb8\u1e24\u1eca\u1e32\u1e36\u1e42",
                     "\u1e46\u1ecc\u1e5a\u1e62\u1e6c\u1ee4\u1ef4\u1e92",
                     "\u1ead\u1ec7\u1ed9\u1eb7\u1ee3\u1ef1\u1eac\u1ec6\u1ed8\u1eb6\u1ee2\u1ef0")),
    # The hook above, from the vietnam package.
    list(cmd = "h", mark = "\u0309", from = paste0("aeiouyAEIOUY", viet),
         to = paste0("\u1ea3\u1ebb\u1ec9\u1ecf\u1ee7\u1ef7\u1ea2\u1eba\u1ec8\u1ece\u1ee6\u1ef6",
                     "\u1ea9\u1ec3\u1ed5\u1eb3\u1edf\u1eed\u1ea8\u1ec2\u1ed4\u1eb2\u1ede\u1eec"))
  )
  # Any letter, so an accent over one that already has one is read too.
  base <- "(\\\\[ij](?![A-Za-z])|\\p{L})"
  lapply(acc, function(a) {
    cmd <- a$cmd
    # A symbol accent may be followed by its letter directly (\'a); a letter
    # accent needs a brace or a space, or it is a different command (\vspace).
    re <- if (grepl("^[A-Za-z]$", cmd)) {
      sprintf("\\\\%s(?:[[:space:]]*\\{[[:space:]]*%s[[:space:]]*\\}|[[:space:]]+%s)", cmd, base, base)
    } else {
      sprintf("\\\\\\%s[[:space:]]*(?:\\{[[:space:]]*%s[[:space:]]*\\}|%s)", cmd, base, base)
    }
    from <- strsplit(a$from, "")[[1]]
    to <- strsplit(a$to, "")[[1]]
    stopifnot(length(from) == length(to))
    list(re = re, mark = a$mark, from = from, to = to)
  })
})

#' LaTeX commands that are letters in their own right.
#' @noRd
.gr_tex_letters <- list(
  cmd = c("ss", "ae", "AE", "oe", "OE", "aa", "AA", "o", "O", "l", "L", "i", "j",
          "ohorn", "OHORN", "uhorn", "UHORN"),
  to = c("\u00df", "\u00e6", "\u00c6", "\u0153", "\u0152", "\u00e5", "\u00c5", "\u00f8",
         "\u00d8", "\u0142", "\u0141", "\u0131", "\u0237", "\u01a1", "\u01a0", "\u01b0", "\u01af"))

#' LaTeX commands that only set how text looks. The first take the text in
#' braces and go when a brace follows; the second are switches and go with the
#' space after them.
#' @noRd
.gr_tex_format <- c(
  paste0("(?<!\\\\)\\\\(?:emph|underline|text(?:it|bf|sc|rm|tt|sl|sf|up|md|normal|superscript|subscript)|",
         "math(?:rm|it|bf|sf))[[:space:]]*(?=\\{)"),
  paste0("(?<!\\\\)\\\\(?:em|it|bf|sc|rm|tt|sl|sf|itshape|slshape|scshape|bfseries)",
         "(?![A-Za-z])[[:space:]]*"))

#' Turn LaTeX accents in a BibTeX value into the letters they spell.
#'
#' Scholar, JabRef and BibDesk write "Dvo{\\v{r}}{\\'a}k"; a database writes
#' "Dvo\u0159\u00e1k". Stripping the braces and keeping the rest gave
#' "Dvo\\vr\\'ak", which is nobody's name: it went into citations as that, and
#' its key "dvovrak" matched neither the database's record nor a filename. The
#' symbol accents (\\" and \\') vanished from keys by luck; the letter ones
#' (\\v, \\c, \\H, \\k, \\u) left a stray letter inside the surname.
#'
#' The passes repeat until nothing changes, so stacked accents are read from
#' the inside out: one pass left "Nguy\\~\u00ean". A letter command ends at a
#' non-letter; the space after it is dropped ("Stra\\ss e") unless an empty
#' group ended it ("Pawe\\l{} Nowak"), which in LaTeX keeps the space. Eating
#' that one too stored "Pawe\u0142Nowak", and "Wei\\ss{} and Smith" as one author.
#'
#' Formatting commands go last, while the braces that end them are still there:
#' "\\emph{in vivo}" without its braces is "\\emphin vivo".
#' @noRd
bib_unlatex <- function(v) {
  if (is.na(v) || !grepl("\\", v, fixed = TRUE)) return(v)
  for (pass in 1:4) {
    before <- v
    for (a in .gr_tex_accents) {
      m <- gregexpr(a$re, v, perl = TRUE)
      if (m[[1]][1] == -1L) next
      regmatches(v, m) <- list(vapply(regmatches(v, m)[[1]], function(s) {
        b <- sub(a$re, "\\1\\2", s, perl = TRUE)
        b <- sub("^\\\\", "", b)                  # \i and \j are the dotless letters
        k <- match(b, a$from)
        if (is.na(k)) paste0(b, a$mark) else a$to[k]
      }, character(1), USE.NAMES = FALSE))
    }
    for (k in seq_along(.gr_tex_letters$cmd)) {
      v <- gsub(sprintf("\\\\%s(?![A-Za-z])(?:\\{\\}|[[:space:]]*)", .gr_tex_letters$cmd[k]),
                .gr_tex_letters$to[k], v, perl = TRUE)
    }
    if (identical(v, before) || !grepl("\\", v, fixed = TRUE)) break
  }
  for (re in .gr_tex_format) v <- gsub(re, "", v, perl = TRUE)
  mark_utf8(v)
}

#' Split a BibTeX name list on " and " at brace depth zero.
#'
#' Braces are how BibTeX says "one name": `{Centers for Disease Control and
#' Prevention}` is one author. Splitting after the braces had been stripped
#' made it two, "Centers for Disease Control" and "Prevention", and the
#' citation read "(Control & Prevention, 2020)".
#' @noRd
bib_split_names <- function(v) {
  if (is.na(v)) return(v)
  # In any case, as BibTeX reads it.
  m <- gregexpr("[[:space:]]+and[[:space:]]+", v, perl = TRUE, ignore.case = TRUE)[[1]]
  if (m[1] == -1L) return(v)
  ch <- strsplit(v, "", fixed = TRUE)[[1]]
  depth <- cumsum((ch == "{") - (ch == "}"))
  top <- depth[m] == 0L
  if (!any(top)) return(v)
  at <- as.integer(m[top]); len <- attr(m, "match.length")[top]
  substring(v, c(1L, at + len), c(at - 1L, nchar(v)))
}

#' The "~" that BibTeX prints as a space. Each line but the last matches a "~"
#' that is something else, with the text that shows it, and passes over it.
#' @noRd
.gr_bib_tie <- paste0(
  "(?:",
  # An escaped character, so "\\~" stays and the tie of "10\\%~of" is found.
  "\\\\.",
  # An address, up to a space or the brace or quote that closes it.
  "|(?i:[a-z][a-z0-9+.-]*://|www\\.)[^\\s{}\"<>]*",
  # A home folder in an address written without its start ("x.org/~smith").
  "|/~+",
  # "About", where a word opens: "~50 patients", "(~20 boys)". Not "{~}".
  "|(?<![^\\s\\p{Z}\\p{Ps}])[\"'`\\p{Pi}]*~++(?!\\})",
  ")(*SKIP)(*FAIL)|~+")

#' @noRd
records_from_bib <- function(txt, source_file) {
  entries <- bib_entries(txt, strings = TRUE)
  # Each entry is read with the macros defined above it, as BibTeX reads them:
  # `journal = jcp` was recorded as the journal "jcp".
  macros <- list()
  read <- vector("list", length(entries))
  for (i in seq_along(entries)) {
    read[[i]] <- bib_fields(entries[[i]], macros)
    if (names(entries)[i] == "string") macros[names(read[[i]])] <- read[[i]]
  }
  read <- read[names(entries) != "string"]
  if (!length(read)) return(empty_records())
  clean <- function(v, nm) {
    # Not in a path or a link, where "\o" is a folder, not a letter.
    if (!nm %in% c("file", "url", "doi")) {
      v <- mark_utf8(bib_unlatex(v))
      # A tie is a space, and so is a line break with its indentation.
      v <- gsub(.gr_bib_tie, " ", v, perl = TRUE)
      v <- gsub("[[:space:]]+", " ", v, perl = TRUE)
      if (nm == "pages") v <- gsub("-{2,}", "-", v, perl = TRUE)
    }
    # Capitalisation-protecting braces are not part of the value, and the
    # characters BibTeX makes you escape are not meant to keep their
    # backslash: "Memory {\\&} Cognition" is "Memory & Cognition".
    v <- gsub("\\\\([&%$#_{}])", "\\1", v, perl = TRUE)
    trimws(gsub("[{}]", "", v))
  }
  rows <- lapply(read, function(fields) {
    tags <- lapply(names(fields), function(nm) {
      v <- trimws(fields[[nm]])
      if (!identical(nm, "author")) return(clean(v, nm))
      # BibTeX joins authors with " and "; RIS gives one per line. Normalise to
      # the RIS shape so downstream sees one convention. Split while the
      # braces that hold one name together are still there.
      who <- bib_split_names(v)
      # "and others" ends a list that names only some of the authors.
      n <- length(who)
      if (n > 1L && grepl("^[[:space:]]*others[[:space:]]*$", who[n], ignore.case = TRUE)) {
        who[n] <- "et al."
      }
      a <- vapply(who, clean, character(1), nm = nm, USE.NAMES = FALSE)
      paste(a[!is.na(a) & nzchar(a)], collapse = "; ")
    })
    names(tags) <- names(fields)
    vals <- lapply(names(.gr_bib_map), function(f) tag_value(tags, .gr_bib_map[[f]]))
    names(vals) <- names(.gr_bib_map)
    vals$year <- tag_year(tags, .gr_bib_map$year)
    c(vals, list(type = NA_character_, accession = NA_character_))
  })
  finish_records(records_frame(rows, source_file))
}

#' The DOI in a field, bare and in lower case; NA where there is none.
#'
#' The DOI is found, not uncovered by stripping known prefixes. Three shapes
#' were known (bare, "https://doi.org/" and "doi:"), and anything else was set
#' to NA: "https://www.doi.org/10.1000/abc", "DOI 10.1000/abc", a resolver
#' behind a library proxy, and "10.1000%2Fabc". A trailing full stop or
#' PubMed's " [doi]" was kept as part of the DOI. Either way the record no
#' longer matched the plain DOI of the same paper in another export.
#'
#' Percent escapes are decoded, the DOI runs from "10.NNNN/" to the next space
#' or quote, and what follows a DOI in running text is dropped: "[doi]", a full
#' stop, comma or semicolon, and a closing bracket that nothing opened (so the
#' last bracket of "10.1016/0022-2836(75)" stays).
#'
#' In a web address the DOI also ends at a "?" or "#", or at an "&" when it is
#' itself a value in the address's query. That is settled before the escapes
#' are decoded, since a link writes those characters of a DOI as escapes. In a
#' bare DOI they are part of it. So is the "#" that some older DOIs have as
#' their check character ("...3.0.CO;2-#"), which links often leave unescaped.
#' @noRd
normalise_doi <- function(x) {
  x <- as.character(x)
  link <- which(!is.na(x) & grepl("://|doi\\.org/", x, ignore.case = TRUE) & grepl("[?#]", x))
  if (length(link)) {
    lead <- "(?i)((?:://|\\bdoi\\.org/)[^[:space:]\"]*"
    id <- "(?<![0-9.])10\\.[0-9]{4,9}(?:/|%2F)"
    # The DOI up to a "?", "#" or "&", and on past what belongs to it: the check character of an
    # older DOI (";2-#"), a "<" or ">" written as an entity, and whatever `also` names. Possessive
    # (*+), so that a "#" once taken as part of the DOI is not given back to serve as its end.
    body <- function(also = "") {
      paste0("[^[:space:]\"?#&]*+(?:(?:(?<=;[12]-|%3B[12]-)#|&(?:lt|gt|#0*6[02]|#x0*3[ce]);", also,
             ")[^[:space:]\"?#&]*+)*+")
    }
    x[link] <- sub(paste0(lead, "?", id, body("|&"), ")[?#][^[:space:]\"]*"), "\\1", x[link], perl = TRUE)
    # Here the DOI is itself a value in the query, as in "?id=10.1000/x&type=pdf".
    x[link] <- sub(paste0(lead, "[?&][^=&[:space:]\"/]+=", id, body(), ")&[^[:space:]\"]*"), "\\1", x[link],
                   perl = TRUE)
  }
  esc <- which(!is.na(x) & grepl("%[0-9A-Fa-f]{2}", x))
  for (i in esc) {
    x[i] <- tryCatch(mark_utf8(utils::URLdecode(x[i])), error = function(e) x[i],
                     warning = function(w) x[i])
  }
  m <- regexpr("(?<![0-9.])10\\.[0-9]{4,9}/[^[:space:]\"]+", x, perl = TRUE)
  out <- rep(NA_character_, length(x))
  hit <- !is.na(m) & m > 0L
  out[hit] <- substring(x[hit], m[hit], m[hit] + attr(m, "match.length")[hit] - 1L)
  # Literal, not a class: "[^\\]]" is two things to match, not "anything but ]".
  count <- function(v, ch) nchar(v) - nchar(gsub(ch, "", v, fixed = TRUE))
  repeat {
    before <- out
    out <- sub("\\[doi\\]$", "", out, ignore.case = TRUE)
    out <- sub("[.,;]+$", "", out)
    cut <- hit & ((grepl("\\)$", out) & count(out, ")") > count(out, "(")) |
                    (grepl("\\]$", out) & count(out, "]") > count(out, "[")))
    out[cut] <- substr(out[cut], 1L, nchar(out[cut]) - 1L)
    if (identical(out, before)) break
  }
  out[hit & !grepl("^10\\.[0-9]{4,9}/.", out)] <- NA_character_
  lower_text(out)
}

#' Normalise whatever the parsers produced into the standard frame.
#' @noRd
finish_records <- function(df) {
  for (nm in .gr_record_cols) if (is.null(df[[nm]])) df[[nm]] <- NA_character_
  df <- df[, .gr_record_cols, drop = FALSE]
  for (nm in setdiff(.gr_record_cols, "record_id")) {
    v <- mark_utf8(as.character(df[[nm]]))
    v[!nzchar(trimws(v))] <- NA_character_
    df[[nm]] <- v
  }
  # A year is whatever four digits the field contains: exporters write "2019",
  # "2019/03/12", "2019 Mar" and "c2019" for the same year.
  df$year <- sub(sprintf(".*?(%s).*", .gr_record_year), "\\1", df$year, perl = TRUE)
  df$year[!grepl("^[0-9]{4}$", df$year)] <- NA_character_
  # One shape, so two records for one paper can be recognised as one paper.
  held <- df$doi
  df$doi <- normalise_doi(df$doi)
  lost <- !is.na(held) & is.na(df$doi)
  if (any(lost)) {
    src <- unique(df$source_file[lost])
    src <- src[!is.na(src)]
    gr_warn(sprintf(paste0("%d DOI field(s)%s held text that is not a DOI and were left empty ",
                           "(for example '%s'). Those records can only be matched by title."),
                    sum(lost),
                    if (length(src)) sprintf(" in %s", paste(sprintf("'%s'", src), collapse = ", ")) else "",
                    substr(held[lost][1], 1L, 60L)),
            class = "gr_doi_unread")
  }
  df$record_id <- seq_len(nrow(df))
  rownames(df) <- NULL
  df
}

#' Read a search export, and say what the search found
#'
#' Reads RIS or BibTeX exports from one or more databases, removes the records
#' that are the same work, and matches what is left to the documents you have on
#' disk. It is the step before [gr_screen()], and it is where a review's numbers
#' come from: how many records were identified, how many duplicates went, how
#' many reports were sought and how many were never obtained.
#'
#' Nothing here calls a model. A DOI says exactly which paper a record is, and
#' whether two records are one paper.
#'
#' @section Starting from an export:
#' A folder of PDFs cannot say which databases were searched, with what query,
#' on what date, or how many records came back (PRISMA items 6, 7 and 16), and
#' no later stage can recover them. It also cannot say what is
#' *missing*: a record with no PDF is "report not retrieved", which is a finding
#' about the review, and a folder leaves it out.
#'
#' An export also supplies citations. [gr_synthesise()] cites by author and
#' year, and without an export those come from a model reading a title page.
#' Author and year must be exact, and a model's reading is the loosest
#' guarantee in the pipeline. An export supplies them as recorded data.
#'
#' @section After screening on abstracts:
#' `gr_screen(screen_on = "abstracts")` returns the records it kept as
#' `$forward`, a record set of its own. Once their full texts are downloaded,
#' `gr_records(screened$forward, files = "pdfs")` matches the files to those
#' records. The counts carry on from the search: records excluded on their
#' abstract, reports sought, reports retrieved.
#'
#' @param exports Paths to `.ris`, `.txt`, `.bib`, `.bibtex` or `.nbib` files,
#'   or directories containing them. Several exports from several databases is
#'   the normal case and is what the duplicate counts are for. The format is
#'   read from the content, not the extension: RIS, BibTeX, or PubMed's own
#'   format (what its "Send to: Citation manager" writes, usually `.nbib`).
#'   Lines that are not valid UTF-8 after decoding are read as Windows-1252,
#'   with a warning naming the file. A NUL character can cut a title or DOI
#'   short, so the whole export is skipped with a `gr_export_unreadable`
#'   warning if its decoded text contains one. Or a `gr_records`, to match its
#'   records to `files` without reading the exports again; `dedupe` then does
#'   nothing, and a record that has a file keeps it unless `files` gives it
#'   another.
#' @param files A directory of documents, or a character vector of paths, to
#'   match records against. Optional: a record set is useful before anything has
#'   been downloaded. A path the export gives is tried first: a plain path,
#'   Mendeley's `:path:pdf`, or Zotero's list of attachments
#'   (`title:path:type`, joined by `;`), of which the first PDF on disk is
#'   taken. A file name that two works give is matched only by its path,
#'   folders included. When that fails, no later attachment is tried in its
#'   place.
#' @param search A [gr_search()] describing how the export was produced.
#'   Optional; supply it because a review has to report the search.
#' @param dedupe `"doi"` matches on the DOI; `"doi+title"` (the default) falls
#'   back to normalised title and year when a DOI cannot settle it, which is
#'   what catches the same conference paper indexed twice, or indexed once with
#'   its DOI and once without. The title fallback also needs the first author's
#'   surname to agree as a whole name ("Smith, J." and "Smith JA" agree, "Li" and
#'   "Lin" do not) and the first initials not to differ ("Wang, L." and
#'   "Wang, H." are two people), or, when a record has no authors, the venue. An
#'   organisation agrees with its acronym ("WHO" and "World Health
#'   Organization"). Between two records without DOIs, a surname that is the
#'   other record's given name ("Li, W." and "Li Wei") also agrees when the
#'   initial bears it out and the venues do not disagree. It ignores titles
#'   shorter than 12 letters ("Reply", "Editorial") and never merges records
#'   carrying two different DOIs. A record without a DOI is merged with one that
#'   has a DOI, and a title with fewer than 12 Latin letters or digits is merged
#'   at all, only when the venues do not disagree and the surname (not a given
#'   name) or the venue confirms it. The records that fit best are
#'   merged first, and one that fits two different works equally well is merged
#'   with neither, whatever the order of the records. The kept row takes any field it lacks (the
#'   DOI, the journal) from the rows merged into it. `"none"` keeps everything.
#'   Records with one DOI whose titles and first authors are both plainly
#'   different, as in a conference supplement exported under a single DOI, are
#'   kept apart, and records merged on a DOI although their titles differ are
#'   named, each with a warning of class `gr_shared_doi`.
#' @return An object of class `gr_records`:
#'   \describe{
#'     \item{`records`}{One row per distinct work, with `duplicate_of` naming the
#'       row a dropped record repeats, `file` the document matched to it, and
#'       `retrieved` whether one was found. A duplicate's file path counts
#'       towards the row it repeats, which is where the match is reported; a
#'       second copy the duplicate's own path points to is shown on the
#'       duplicate's row.}
#'     \item{`counts`}{A data frame of `stage` and `n`: records identified,
#'       duplicates removed, records screened (the distinct records), reports
#'       sought, reports retrieved and reports not retrieved.}
#'     \item{`by_database`}{How many records each database gave, before
#'       duplicates were removed. An export that names no database is counted
#'       under its file name.}
#'     \item{`search`}{The `gr_search()`, or `NULL`.}
#'     \item{`export_file`}{The file each row's export named, as it was written
#'       there.}
#'     \item{`left_records`}{Only in the part of a set that a screening of
#'       titles and abstracts kept: the rows it did not keep. When files are
#'       matched later, one that belongs to such a row goes to no kept one. A
#'       file that fits such a row and a kept one as well goes to the kept
#'       one, with a warning (class `gr_file_contested`): check it.}
#'     \item{`unmatched_files`}{Documents on disk that no record claims, usually
#'       a sign the export and the folder are out of step.}
#'   }
#' @references
#' Page, M. J. and others (2021). The PRISMA 2020 statement: an updated
#' guideline for reporting systematic reviews. *BMJ*, n71.
#' \doi{10.1136/bmj.n71}
#' @seealso [gr_search()], [gr_screen()], [gr_flow()], [gr_inventory()],
#'   `vignette("review")`, section "From a search to a review"
#' @family corpus functions
#' @export
#' @examples
#' ris <- tempfile(fileext = ".ris")
#' writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - A trial of spacing",
#'              "PY  - 2019", "DO  - 10.1000/abc", "ER  - "), ris)
#' recs <- gr_records(ris)
#' recs
#' recs$records[, c("authors", "year", "title", "doi", "retrieved")]
gr_records <- function(exports, files = NULL, search = NULL,
                       dedupe = c("doi+title", "doi", "none")) {
  whole_args()
  dedupe <- match.arg(dedupe)
  if (!is.null(search) && !inherits(search, "gr_search")) {
    gr_abort("`search` must come from gr_search().", class = "gr_bad_search")
  }
  if (inherits(exports, "gr_records")) return(rematch_records(exports, files, search))
  paths <- export_paths(exports)
  if (!length(paths)) {
    gr_abort(paste0("No export files found. Pass .ris, .bib or .txt files from a reference ",
                    "manager, or a directory containing them."), class = "gr_no_exports")
  }
  parsed <- lapply(paths, read_export)
  recs <- do.call(rbind, parsed)
  recs$record_id <- seq_len(nrow(recs))
  rownames(recs) <- NULL
  if (!nrow(recs)) gr_abort("Those exports contain no records.", class = "gr_no_exports")

  identified <- nrow(recs)
  # `source_file` is already a basename. basename() again translated it to the
  # native encoding, and in a C locale an export named "\u00c9vora.ris" aborted
  # the whole call.
  by_db <- table(ifelse(is.na(recs$database), recs$source_file, recs$database))

  recs$duplicate_of <- dedupe_records(recs, dedupe)
  distinct <- is.na(recs$duplicate_of)
  recs <- merge_duplicate_fields(recs)

  export_file <- recs$file
  matched <- match_files(recs, files)
  recs$file <- matched$file
  recs$retrieved <- !is.na(recs$file)
  # A duplicate is not separately "not retrieved": it is the same work as a row
  # that either was or was not. Counting it again would inflate both numbers.
  recs$retrieved[!distinct] <- NA

  counts <- data.frame(
    stage = c("records identified", "duplicates removed", "records screened",
              "reports sought", "reports retrieved", "reports not retrieved"),
    n = c(identified, sum(!distinct), sum(distinct), sum(distinct),
          sum(distinct & recs$retrieved %in% TRUE),
          sum(distinct & recs$retrieved %in% FALSE)),
    stringsAsFactors = FALSE)

  structure(list(records = recs, counts = counts, by_database = by_db,
                 search = search, exports = paths,
                 unmatched_files = matched$unmatched, dedupe = dedupe,
                 export_file = export_file),
            class = "gr_records")
}

#' The files matched to the records a screening kept, with the records that
#' left (`left`, see records_kept()) allowed to claim theirs.
#'
#' Matched alone, a kept record took the file of an excluded paper with the
#' same surname and year, which two such records in one set are left without. A
#' file that is an excluded record's goes to no kept one. Where the names fit
#' both, the kept record keeps it, since the folder often holds the kept papers
#' alone, and it is said: only the text can tell.
#' @noRd
contested_files <- function(recs, matched, left, files) {
  if (is.null(left) || !nrow(left)) return(matched)
  mine <- seq_len(nrow(recs))
  all_recs <- rbind(recs[names(left)], left)
  full <- match_files(all_recs, files)$file
  theirs <- full[-mine]
  got <- full[mine]
  alone <- is.na(got) & !is.na(matched$file)
  got[alone] <- matched$file[alone]
  got[alone & (got %in% theirs | duplicated(got))] <- NA_character_
  doubt <- which(alone & !is.na(got))
  if (length(doubt)) {
    gr_warn(sprintf(paste0("%d file(s) fit a record that was kept and one that was not, and went ",
                           "to the one kept: %s. Check that each is the right paper, or put the ",
                           "DOI or title in its name."), length(doubt),
                    paste(sprintf("'%s' (record %d)", basename(utils::head(got[doubt], 5)),
                                  utils::head(recs$record_id[doubt], 5)), collapse = ", ")),
            class = "gr_file_contested")
  }
  list(file = got, unmatched = union(matched$unmatched, setdiff(matched$file[!is.na(matched$file)],
                                                                got)))
}

#' Match a record set's records to files again, as gr_records() given the set
#' does: the files are new, everything the search found is not.
#' @noRd
rematch_records <- function(x, files, search = NULL) {
  if (!is.null(search)) x$search <- search
  if (is.null(files)) return(x)
  recs <- x$records
  before <- recs$file
  # The path as the export wrote it, not the file found last time: it is the
  # best evidence there is, and it is gone from `file` once nothing matched it.
  recs$file <- x[["export_file", exact = TRUE]] %||% before
  matched <- match_files(recs, files)
  matched <- contested_files(recs, matched, x[["left_records", exact = TRUE]], files)
  recs$file <- ifelse(is.na(matched$file), before, matched$file)
  x$records <- recs
  # A file a record keeps from before is claimed, though the new match, which
  # found the record two files, gave it to nobody. The folder may be given in
  # another form than last time, so whole paths are compared.
  whole <- function(p) tryCatch(normalizePath(p, winslash = "/", mustWork = FALSE),
                                error = function(e) p)
  claimed <- whole(matched$unmatched) %in% whole(recs$file[!is.na(recs$file)])
  x$unmatched_files <- matched$unmatched[!claimed]
  recount_reports(x)
}

#' The report counts of a record set, from its rows: sought, retrieved and
#' not. The rows above them (what the search found) stay as they are.
#' @noRd
recount_reports <- function(x) {
  r <- x$records
  own <- is.na(r$duplicate_of)
  r$retrieved <- ifelse(own, !is.na(r$file), NA)
  x$records <- r
  report <- c("reports sought", "reports retrieved", "reports not retrieved")
  x$counts <- rbind(
    x$counts[!x$counts$stage %in% report, , drop = FALSE],
    data.frame(stage = report,
               n = c(sum(own), sum(own & !is.na(r$file)), sum(own & is.na(r$file))),
               stringsAsFactors = FALSE))
  rownames(x$counts) <- NULL
  x
}

#' The part of a record set a screening of its abstracts kept.
#'
#' `keep` are the `record_id`s kept. Their duplicates stay beside them, because
#' a duplicate's path or DOI can be what finds the paper's file. The records
#' that left are counted by their decision (`left`), so an unclear one or a
#' failed call is never reported as an exclusion. They stay in `left_records`,
#' because a file in the folder can still be one of theirs (contested_files()).
#' @noRd
records_kept <- function(x, keep, left) {
  r <- x$records
  at <- r$record_id %in% keep | r$duplicate_of %in% keep
  gone <- r[!at, , drop = FALSE]
  gone$file <- if (is.null(x$export_file)) gone$file else x$export_file[!at]
  before <- x[["left_records", exact = TRUE]]
  gone <- if (is.null(before)) gone else rbind(before, gone[names(before)])
  rownames(gone) <- NULL
  x$left_records <- if (nrow(gone)) gone
  x$records <- r[at, , drop = FALSE]
  rownames(x$records) <- NULL
  x$export_file <- x$export_file[at]
  left <- c("records excluded" = sum(left %in% "exclude"),
            "records left unclear" = sum(left %in% "unclear"),
            "records already included" = sum(left %in% "include"),
            "records with no decision" = sum(is.na(left)))
  for (stage in names(left)) {
    row <- match(stage, x$counts$stage)
    if (!is.na(row)) {
      x$counts$n[row] <- x$counts$n[row] + left[[stage]]
    } else if (left[[stage]] > 0L || stage == "records excluded") {
      x$counts <- rbind(x$counts, data.frame(stage = stage, n = as.integer(left[[stage]]),
                                             stringsAsFactors = FALSE))
    }
  }
  recount_reports(x)
}

#' A record set's titles and abstracts as sources to screen, one text per
#' distinct record, with what read_corpus() needs to know about them.
#'
#' Each text says when the export had no title or no abstract, so the model
#' does not take a missing one for a short one. It always holds a line break,
#' so none can be read as a path or an address.
#' @noRd
abstract_sources <- function(x, rows = which(is.na(x$records$duplicate_of))) {
  r <- x$records[rows, , drop = FALSE]
  said <- function(v) {
    v <- trimws(as.character(v))
    ifelse(is.na(v) | !nzchar(v), "(not in the export)", v)
  }
  structure(as.list(sprintf("Title: %s\n\nAbstract: %s", said(r$title), said(r$abstract))),
            abstracts = TRUE, record_set = x, record_id = r$record_id,
            labels = sprintf("record %d", r$record_id))
}

#' @noRd
export_paths <- function(exports) {
  ext <- c("ris", "bib", "bibtex", "txt", "nbib")
  in_dir <- function(d) {
    f <- doc_list_files(d, full.names = TRUE, no.. = TRUE)
    f <- f[!dir.exists(f)]
    f <- f[tolower(tools::file_ext(f)) %in% ext]
    # Byte order, not sort(): sort() follows LC_COLLATE, so "adams" came before
    # "Baker" on a laptop and after it under cron or R CMD check. The export
    # order decides record_id and which copy of a duplicated work is the one
    # kept, and a record set should not depend on the machine that read it.
    # mark_utf8(), not enc2utf8(): in a C locale enc2utf8() rewrites the
    # unlabelled UTF-8 bytes of "\u00c9vora.ris" as the text "<c3><89>vora.ris",
    # which sorts before "Baker".
    f[order(mark_utf8(f), method = "radix")]
  }
  if (is.character(exports) && length(exports) == 1L && !is.na(exports) && dir.exists(exports)) {
    return(in_dir(exports))
  }
  p <- as.character(unlist(exports, use.names = FALSE))
  p <- p[!is.na(p)]
  missing <- p[!file.exists(p)]
  if (length(missing)) {
    gr_abort(sprintf("Export file(s) not found: %s.",
                     paste(sprintf("'%s'", missing), collapse = ", ")),
             class = "gr_no_exports")
  }
  # A folder among several paths is read as it is on its own. Taken as a file,
  # it failed to open, contributed nothing and still counted as an export:
  # gr_records(c("exports/wos", "pubmed.ris")) read none of Web of Science.
  folder <- dir.exists(p)
  if (any(folder)) {
    p <- unlist(lapply(seq_along(p), function(i) {
      if (!folder[i]) return(p[i])
      f <- in_dir(p[i])
      if (!length(f)) {
        gr_warn(sprintf(paste0("The folder '%s' holds no .ris, .bib, .bibtex, .txt or .nbib ",
                               "files. It contributed no records."), p[i]),
                class = "gr_unknown_export")
      }
      f
    }), use.names = FALSE)
  }
  # A file named twice, or on its own and found again in a folder, is one
  # export, not two: reading it twice would count its records twice as
  # "identified".
  real <- vapply(p, function(x) tryCatch(normalizePath(x, winslash = "/", mustWork = FALSE),
                                         error = function(e) x), character(1), USE.NAMES = FALSE)
  p[!duplicated(real)]
}

#' Read a reference export or protocol without losing the end of a line.
#'
#' Check decoded bytes before readLines() can truncate a line at a NUL.
#' Leave single-byte conversion to the caller so read_export() can still
#' count the affected lines and warn about them.
#' @noRd
read_import_lines <- function(path, nul_class) {
  bytes <- read_text_snapshot(path)$bytes
  if (any(bytes == as.raw(0))) {
    gr_abort("The decoded text contains a NUL character.", class = nul_class)
  }
  input <- rawConnection(bytes)
  on.exit(close(input), add = TRUE)
  readLines(input, warn = FALSE, encoding = "UTF-8")
}

#' Read one export, choosing the parser by content rather than by extension.
#'
#' Exporters are careless with extensions: Web of Science writes RIS into a
#' `.txt`, and a `.txt` from Scholar is BibTeX. Looking at the first line is
#' more reliable than trusting the name.
#'
#' The lines are made UTF-8 first. `readLines(encoding = "UTF-8")` only labels
#' the bytes, and an EndNote export saved as "ANSI" on Windows is Windows-1252:
#' with an accent in its first sixty lines every test below failed on it and
#' the file was dropped as "not RIS", and with one further down the parser
#' stopped gr_records() with "input string 2 is invalid in this locale". It is
#' read as Windows-1252, the one guess to_utf8() makes, and a warning names the
#' file, since a file in another encoding would come out with the wrong
#' letters.
#' @noRd
read_export <- function(path) {
  # R warns with the reason a file cannot be opened and then fails
  # with "cannot open the connection"; the warning is the part worth saying.
  held <- list()
  lines <- tryCatch(withCallingHandlers(
    read_import_lines(path, "gr_export_unreadable"),
    warning = function(w) { held[[length(held) + 1L]] <<- w; invokeRestart("muffleWarning") }),
    error = function(e) { held[[length(held) + 1L]] <<- e; NULL })
  if (is.null(lines)) {
    # An empty frame with no warning of the package's own was how an export
    # that could not be opened dropped out of "records identified" unnoticed.
    gr_warn(sprintf("'%s' could not be read (%s). It contributed no records.", basename(path),
                    conditionMessage(held[[1]])), class = "gr_export_unreadable")
    return(empty_records())
  }
  for (w in held) warning(w)                  # a file that did read keeps its warnings
  if (!length(lines)) return(empty_records())
  bad <- sum(!validUTF8(lines))
  lines <- to_utf8(lines)
  lines[1] <- sub("^\ufeff", "", lines[1])                     # a byte-order mark
  if (bad) {
    gr_warn(sprintf(paste0("'%s' is not UTF-8: %d line(s) were read as Windows-1252 (Latin-1). ",
                           "Check the accented names in its records, or export it again as UTF-8."),
                    basename(path), bad), class = "gr_export_encoding")
  }
  head_lines <- utils::head(lines, 60)
  head_txt <- paste(head_lines, collapse = "\n")
  if (grepl("^[[:space:]]*@[[:alpha:]]+[[:space:]]*\\{", head_txt) ||
      grepl("\n[[:space:]]*@[[:alpha:]]+[[:space:]]*\\{", head_txt)) {
    return(records_from_bib(lines, basename(path)))
  }
  if (any(ris_tags(head_lines)$tag %in% "TY")) {
    return(records_from_ris(lines, basename(path)))
  }
  if (any(grepl("^PMID- ", head_lines))) {
    return(records_from_medline(lines, basename(path)))
  }
  # An entry in parentheses, "@article(key, ...)". After the others, and only
  # with a key and its comma, so a wrapped line of another format that starts
  # "@name (" is not taken for one.
  if (any(grepl("^[[:space:]]*@[[:alpha:]]+[[:space:]]*\\([[:space:]]*[^][:space:],(){}]+[[:space:]]*,",
                head_lines))) {
    told <- FALSE
    recs <- withCallingHandlers(records_from_bib(lines, basename(path)),
                                gr_bib_unterminated = function(w) told <<- TRUE)
    # "@smith (2019, p. 4)" in a file of notes passes the test and is no
    # entry. A file that gave nothing is reported below, unless the parser has
    # already said why.
    if (nrow(recs) || told) return(recs)
  }
  gr_warn(sprintf(paste0("'%s' does not look like RIS, BibTeX or PubMed: no 'TY  -', no ",
                         "'@article{' and no 'PMID- '. It contributed no records."), basename(path)),
          class = "gr_unknown_export")
  empty_records()
}

#' @export
print.gr_records <- function(x, ...) {
  cat(sprintf("<gr_records> %d record(s) from %d export(s)\n",
              nrow(x$records), length(x$exports)))
  if (length(x$by_database)) {
    cat(sprintf("  %s\n", paste(sprintf("%s %d", names(x$by_database),
                                        as.integer(x$by_database)), collapse = ", ")))
  }
  for (i in seq_len(nrow(x$counts))) {
    cat(sprintf("  %-24s %d\n", x$counts$stage[i], x$counts$n[i]))
  }
  gone <- x$counts$n[x$counts$stage == "reports not retrieved"]
  if (length(gone) && gone > 0L) {
    cat(sprintf("  ! %d record(s) have no document. They are part of the review and are\n", gone))
    cat("    reported as sought-but-not-retrieved, not quietly dropped.\n")
  }
  if (length(x$unmatched_files)) {
    cat(sprintf("  ! %d file(s) on disk match no record: %s\n", length(x$unmatched_files),
                paste(utils::head(basename(x$unmatched_files), 3), collapse = ", ")))
  }
  if (is.null(x$search)) {
    cat("  no gr_search() attached: the review cannot report what was searched\n")
  }
  invisible(x)
}

#' Record how the search was run
#'
#' Every review must state how its search ran, and no tool can infer it:
#' which databases were searched, with what query, on what date, and what limits
#' were applied. PRISMA items 6 and 7 ask for it, and item 7 asks for the full
#' strategy for at least one database *so that it could be repeated*.
#'
#' `gr_search()` computes nothing. It keeps the search record with the run. It
#' reaches [gr_flow()] and the audit
#' report, and, given to [gr_protocol()] as `search`, it round-trips through
#' [gr_protocol_save()] alongside the criteria, so what was searched and what
#' was eligible are one artifact.
#'
#' @param databases Named character vector or list: name of each source, value
#'   the query string run against it. The query matters most; a review reporting
#'   "we searched PubMed" without it cannot be repeated.
#' @param dates When each search was run, as `YYYY-MM-DD`. One value, or one per
#'   database: in order, or named by database, in any order. A database returns different records over time, so a review
#'   reports the date.
#' @param limits Limits applied: language, publication years, study design
#'   filters. Free text; a review states them whatever they were. A named
#'   value is kept as `"name: value"`.
#' @param registration Registration identifier (a PROSPERO number, say), or
#'   `NA` and say so. PRISMA item 24 asks either way.
#' @param other Any further sources: reference lists checked, experts contacted,
#'   registers, preprint servers, hand-searched journals. Names are kept as
#'   in `limits`.
#' @param notes Anything else the methods section has to say.
#' @return An object of class `gr_search`.
#' @seealso [gr_records()], [gr_protocol()], [gr_flow()],
#'   `vignette("review")`, section "From a search to a review"
#' @family corpus functions
#' @export
#' @examples
#' gr_search(
#'   databases = c(PubMed = "(spaced practice[tiab]) AND (retention[tiab])",
#'                 Scopus = "TITLE-ABS-KEY(\"spaced practice\" AND retention)"),
#'   dates = "2026-02-14",
#'   limits = "English; 2000 onwards; primary studies only",
#'   registration = "PROSPERO CRD42026000000",
#'   other = "Reference lists of included studies hand-searched"
#' )
gr_search <- function(databases, dates = NULL, limits = NULL, registration = NA_character_,
                      other = NULL, notes = NULL) {
  whole_args()
  db <- unlist(databases, use.names = TRUE)
  if (!length(db) || is.null(names(db)) || any(!nzchar(names(db)))) {
    gr_abort(paste0("`databases` must be named: the name is the source and the value is the ",
                    "query run against it. A review that reports which databases it searched ",
                    "but not what it asked them cannot be repeated, which is what PRISMA ",
                    "item 7 is for."), class = "gr_bad_search")
  }
  db <- vapply(db, as_chr1, character(1))
  if (any(!nzchar(trimws(db)))) {
    gr_abort(sprintf("No query given for %s.",
                     paste(sprintf("'%s'", names(db)[!nzchar(trimws(db))]), collapse = ", ")),
             class = "gr_bad_search")
  }
  named <- names(dates)
  dates <- if (is.null(dates)) NA_character_ else unname(as.character(dates)) # R before 4.3 keeps names on dates
  if (length(dates) > 1L && length(dates) != length(db)) {
    gr_abort("`dates` must be one value, or one per database.", class = "gr_bad_search")
  }
  # Named dates go to the databases by name, whatever their order: taken by
  # position, one database was reported with another's search date.
  if (length(dates) > 1L && !is.null(named) && !identical(named, names(db))) {
    if (anyNA(named) || anyDuplicated(named) || !setequal(named, names(db))) {
      odd <- setdiff(union(named, names(db)), intersect(named, names(db)))
      gr_abort(sprintf(paste0("`dates` is named, but its names are not those of `databases`, each ",
                              "once%s. Name each date by its database, or leave them unnamed to ",
                              "give them in order."),
                       if (length(odd)) paste0(": ", paste(sprintf("'%s'", utils::head(odd, 5)),
                                                           collapse = ", ")) else ""),
               class = "gr_bad_search")
    }
    dates <- dates[match(names(db), named)]
  }
  bad <- dates[!is.na(dates) & !grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", dates)]
  if (length(bad)) {
    gr_warn(sprintf("Search date(s) %s are not YYYY-MM-DD. They are recorded as given.",
                    paste(sprintf("'%s'", bad), collapse = ", ")), class = "gr_bad_search_date")
  }
  structure(list(
    databases = db,
    dates = rep(dates, length.out = length(db)),
    limits = if (is.null(limits)) NA_character_ else named_text(limits),
    registration = as_chr1(registration, NA_character_),
    other = if (is.null(other)) character(0) else named_text(other),
    notes = if (is.null(notes)) NA_character_ else as_chr1(notes)
  ), class = "gr_search")
}

#' Values as text, each named one as "name: value", so what it is goes wherever
#' the text does. Without names, as.character().
#' @noRd
named_text <- function(v) {
  text <- as.character(v)
  if (is.null(names(v))) return(text)
  named <- !is.na(text) & !is.na(names(v)) & nzchar(names(v))
  text[named] <- paste0(names(v)[named], ": ", text[named])
  text
}

#' @export
print.gr_search <- function(x, ...) {
  cat(sprintf("<gr_search> %d source(s)\n", length(x$databases)))
  for (i in seq_along(x$databases)) {
    cat(sprintf("  %s%s\n    %s\n", names(x$databases)[i],
                if (is.na(x$dates[i])) "" else sprintf("  (searched %s)", x$dates[i]),
                substr(x$databases[i], 1, 100)))
  }
  if (!is.na(x$limits[1])) cat(sprintf("  limits : %s\n", paste(x$limits, collapse = "; ")))
  for (o in x$other) cat(sprintf("  also   : %s\n", o))
  cat(sprintf("  registration: %s\n",
              if (is.na(x$registration)) "NOT REGISTERED; say so in the report"
              else x$registration))
  invisible(x)
}
