# doc-ingest-clean.R: AXIS 1b, an ordered, inspectable cleaning pipeline.
#
# WHY THIS FILE EXISTS
# Cleaning in the old code was four hard-coded lines in `parse_text()` plus a
# `filter_text()` helper, and the combination was broken in ways that were
# invisible from the outside:
#
#   1. ORDER. `parse_text()` ran `str_replace_all(text, "\\d+", " ")` BEFORE
#      calling `filter_text()`, whose patterns are `^\s*Page\s+\d+.*$` and
#      `^\s*(Figure|Table)\s+\d+.*$`. After digit removal "Page 1" is "Page  ",
#      so `\d+` could never match. With default settings the entire documented
#      boilerplate-removal feature was dead code.
#   2. DEFAULTS. `remove_numbers = TRUE` was the DEFAULT, and `answer_question()`
#      never forwarded an override. Every document lost every digit before the
#      model saw it: "revenue of 45 million in 2019" arrived as "revenue of
#      million in". Any question about a figure, date, percentage or section
#      number was unanswerable by construction.
#   3. REGEX. `sub("(?mi)References.*", "", text, perl = TRUE)` was documented as
#      "cut off everything from References to end". With `(?m)` but no `(?s)`,
#      `.` does not cross newlines, so it deleted the heading line and left the
#      whole reference list. And because the `sub()` was unanchored while its
#      `grepl()` guard was anchored, "See References section for details about
#      method X." lost the rest of that sentence instead.
#   4. REGEX ENGINE. `gsub("[^[:alnum:]\\s]", "", x)` without `perl = TRUE` uses
#      TRE, where `\s` inside a bracket expression is not a shorthand. It is
#      the two literal characters `\` and `s`. So the pattern stripped spaces
#      too, and `www\.[^\s]+` stopped matching at the first letter "s":
#      "www.nasa.gov" became the fragment "sa.gov".
#
# Every cleaner here is a named, individually toggleable step; the pipeline
# order is explicit and enforced; each step reports what it changed.

#' Register a cleaning step
#'
#' @param name Step name.
#' @param fn Function of `(text, opts)` returning cleaned text. `opts` holds
#'   what [gr_clean()] was given, and `.blocks`, the whole document's blocks.
#'   A `"block"` step also finds `.index`, the position in `.blocks` of the
#'   block it was given.
#' @param stage `"early"` (structure-preserving, e.g. boilerplate removal) or
#'   `"late"` (destructive normalisation, e.g. digit stripping). Early steps
#'   always run before late steps, whatever order you list them in.
#' @param description One-line description.
#' @param default_on Whether the step is enabled by the standard preset.
#' @param scope `"block"` (default) applies the step to each text block
#'   independently. `"document"` applies it once to all blocks joined together,
#'   which a step needs when it works from position or repetition across the
#'   whole document (dropping a trailing bibliography, or detecting a running
#'   head by how often a line recurs). Applied per block, a document-scoped
#'   step would never fire. harnessr matches its result back to the blocks
#'   line by line, so such a step should remove whole lines, or cut
#'   the text short (at the start of a line or inside one), and leave the
#'   lines it keeps as they were: each block then keeps whichever of its lines
#'   survived. A step that rewrites text inside lines is matched line for line
#'   when it keeps every line; otherwise it is applied to each block on its
#'   own, with a `gr_clean_unmapped` warning.
#' @return Invisibly, `name`.
#' @seealso [gr_cleaners()], [gr_clean()], [gr_ingest_spec()],
#'   `vignette("extending")`, section "Getting text in: extractors and cleaners"
#' @family ingest functions
#' @export
#' @examples
#' gr_register_cleaner("drop_confidential", stage = "early",
#'   description = "Remove CONFIDENTIAL banner lines",
#'   fn = function(x, o) gsub("(?mi)^\\s*CONFIDENTIAL.*$", "", x, perl = TRUE))
#'
#' gr_clean("CONFIDENTIAL - DRAFT\n\nThe real content of the document.",
#'          steps = c("drop_confidential", "collapse_whitespace"))
gr_register_cleaner <- function(name, fn, stage = c("early", "late"), description = "",
                                default_on = FALSE, scope = c("block", "document")) {
  stage <- match.arg(stage); scope <- match.arg(scope)
  if (!is.function(fn)) gr_abort("`fn` must be a function of (text, opts).")
  registry_set("cleaners", name, list(name = name, fn = fn, stage = stage, scope = scope,
                                      description = description, default_on = default_on,
                                      registered = registration_stamp()), state = gr_state)
}

#' List registered cleaners
#'
#' `default_on` marks the steps the `"standard"` preset runs. Steps are always
#' applied `"early"` stage first, whatever order you list them in.
#'
#' Two steps work only from what the document itself contains. `hyphenation`
#' cannot tell a word split at a line end from a compound broken at its own
#' hyphen ("placebo-" / "controlled"); it keeps the hyphen when the document
#' writes the compound whole somewhere, and otherwise joins the two halves.
#' A hyphen left hanging before a joining word ("pre-" / "and
#' post-intervention") is kept, with a space after it, and a word broken at a
#' soft hyphen is always joined.
#' `headers_footers` finds running heads by where they stand on their pages
#' (a PDF's, form feeds in text, or `.pages` given to [gr_clean()]). Without
#' pages there is no position to go by, and what it does is set by
#' `cleaner_opts$header_no_pages`: `"attached"` (the default) takes a short
#' line with a letter in it repeated as the first or last line of blocks of
#' two or more lines, and never a line that is the whole of its block, since
#' a repeated answer ("Yes"), sub-heading ("Methods") or list item looks the
#' same; `"edges"` takes those too, as every release before this did; `"off"`
#' takes nothing. Under `"attached"` the line must also recur as a running
#' head does: at least half of its copies stand `cleaner_opts$header_min_gap`
#' lines or more (15 by default) after the copy before, and a line that ends
#' in a colon is never taken. An answer under each question of a checklist,
#' or a speaker's name over each turn of an interview, is so kept.
#' `header_min_gap = 0` asks for neither.
#'
#' `page_numbers` drops a line that is only a number and a full stop ("12.")
#' when the line is the first or last on a page the caller knows (a PDF's, or
#' `.pages` given to [gr_clean()]) and the line before it does not run on
#' into it. Text with no pages (inline text, txt, md, html, docx) keeps such
#' a line: it is as likely an answer, a year or a list value.
#' `cleaner_opts$page_number_stop = "always"` drops it without a page, as
#' every release before this did. A line that is only "\[12\]" is kept when
#' the line before runs on into it (a citation), when a line of text follows
#' it directly (the label of a list entry) and, where pages are known, when
#' it is not the first or last line of its page. "page 14" or "p. 14" in
#' lower case is kept when the line before runs on into it.
#' `cleaner_opts$page_number_lines = "always"` drops all of these wherever
#' they stand, as before.
#'
#' `captions` drops a caption's first line and the lines it wraps onto: up to
#' three lines that follow directly and start with a lower-case letter, until
#' one ends a sentence. `cleaner_opts$caption_wrapped = "keep"` drops the
#' first line alone, as before.
#'
#' `urls` takes an address out and leaves the sentence it stands in: a closing
#' bracket the address did not open, the punctuation after it, and Chinese,
#' Japanese or Korean text that follows with no space.
#'
#' `references` cuts at a References, Bibliography or Works cited heading on
#' its own line, indented or not, since PDF and plain text indent headings. In
#' Markdown a line indented four or more spaces is code, not a heading, so for
#' a Markdown file (`.source_type` `"md"`, which [gr_ingest()] gives when the
#' md extractor read the file) the heading may be indented three spaces at
#' most. Text passed to [gr_clean()] without `.source_type` is treated as
#' PDF and plain text are.
#'
#' @return A data frame with `name`, `stage`, `scope`, `default_on` and
#'   `description`.
#'   The last two columns are `version` and `contract`, `NA` for a cleaner
#'   registered with [gr_register_cleaner()] and filled for one registered with
#'   [hr_register()].
#' @seealso [gr_clean()], [gr_register_cleaner()], [gr_ingest_spec()],
#'   `vignette("ingest")`, section "Cleaning"
#' @family ingest functions
#' @export
#' @examples
#' gr_cleaners()
#' # The steps the "standard" preset runs:
#' subset(gr_cleaners(), default_on)$name
gr_cleaners <- function() {
  reg <- registry_get("cleaner")
  if (!length(reg)) return(data.frame())
  df <- do.call(rbind, lapply(reg, function(e) data.frame(
    name = e$name, stage = e$stage, scope = e$scope %||% "block", default_on = e$default_on,
    description = e$description, stringsAsFactors = FALSE)))
  df <- df[order(df$stage != "early", df$name), , drop = FALSE]
  rownames(df) <- NULL
  with_contract(df, reg)
}

#' Run the cleaning pipeline over a character vector
#'
#' Call it apart from [gr_ingest()] to see what a cleaning configuration does
#' to your own text before you commit a run to it. No reading strategy can
#' recover text that cleaning removed.
#'
#' @param text Character vector of block texts.
#' @param steps Character vector of cleaner names (see [gr_cleaners()]), or
#'   `NULL` for the `default_on` set. Unlike [gr_ingest_spec()]'s `clean`
#'   argument this does not accept preset names. `gr_clean()` reorders the
#'   steps so every `"early"` cleaner runs before every `"late"` one. The reordering keeps digit removal from running before the page
#'   and figure filters that need digits to match.
#' @param opts Named list passed to every step. Each step also finds in it
#'   `.blocks`, all the blocks as they stand before that step, for a step that
#'   decides by what the rest of the document says (as `hyphenation` and
#'   `headers_footers` do); `.index`, for a step applied block by block, the
#'   position in `.blocks` of the block it was given; and `.pages`, a page per
#'   block, where the caller gives one ([gr_ingest()] does: without it
#'   `page_numbers` keeps a line that is only a number and a full stop, and
#'   `headers_footers` takes fewer lines, see [gr_cleaners()]); and
#'   `.source_type`, the name of the
#'   extractor that read the file (`"md"`, `"pdf"`, `"txt"` ...), which
#'   [gr_ingest()] gives for a file and which `references` reads (see
#'   [gr_cleaners()]). For a Markdown file [gr_ingest()] also gives
#'   `.indented`, a logical per block, `TRUE` where the file indented the
#'   block's first line four or more spaces; the extractor takes that indent
#'   off the text.
#' @return The cleaned character vector, with a `"gr_clean_log"` attribute
#'   recording characters removed per step.
#' @export
#' @seealso [gr_cleaners()] for the step names, [gr_register_cleaner()],
#'   [gr_ingest_spec()] to use a configuration in a real run,
#'   `vignette("ingest")`, section "Seeing what cleaning removed"
#' @family ingest functions
#' @examples
#' # Listed late-then-early, but page_numbers still runs first; otherwise
#' # remove_numbers would remove the "1" and leave "Page" as body text.
#' out <- gr_clean(c("Page 1", "Revenue rose to 45.2 million in 2024."),
#'                 steps = c("remove_numbers", "page_numbers"))
#' out[]
#'
#' # Every step reports what it took out.
#' vapply(attr(out, "gr_clean_log"), function(s) s$chars_removed, integer(1))
gr_clean <- function(text, steps = NULL, opts = list()) {
  whole_args()
  text <- vapply(text %||% character(0), as_chr1, character(1), USE.NAMES = FALSE)
  if (!length(text)) return(text)
  opts_once(opts, "opts")
  # Several cleaners match UTF-8 literals: the ligatures, the smart quotes, the
  # en/em dashes in `page_numbers`, the zero-width characters in `control_chars`.
  # A pattern marked UTF-8 does not match unmarked bytes in a non-UTF-8 locale,
  # so those steps silently did nothing on some machines: the SAME document came
  # out 8 tokens longer, chunked differently, and cost a different amount purely
  # because of the locale R started in. Label once, here, so every step below
  # sees the same text everywhere.
  text <- mark_utf8(text)
  reg <- registry_get("cleaner")
  # The writer guard's marker: hr_store_put() refuses to run while a cleaner's fn
  # runs (store_guard(), core-store-file.R).
  .hr_fn_frame <- TRUE
  if (is.null(steps)) {
    steps <- names(reg)[vapply(reg, function(e) isTRUE(e$default_on), logical(1))]
  }
  steps <- steps[nzchar(steps)]
  unknown <- setdiff(steps, names(reg))
  if (length(unknown)) {
    gr_abort(sprintf("Unknown cleaner(s): %s. Available: %s.",
                     paste(unknown, collapse = ", "), paste(sort(names(reg)), collapse = ", ")))
  }
  # Enforce stage order: structure-aware steps before destructive ones. This is
  # the fix for the digits-before-page-numbers bug: the user cannot reorder
  # these into a broken sequence even by asking for it.
  stages <- vapply(steps, function(s) reg[[s]]$stage, character(1), USE.NAMES = FALSE)
  steps <- steps[order(stages != "early", seq_along(steps))]

  log <- list()
  sep <- "\n\n"
  for (s in steps) {
    before <- sum(nchar(text))
    # What a step may know of the rest of the document: the blocks as they
    # stand (and, from gr_ingest(), their pages in `.pages`), and for a step
    # applied block by block an environment to keep what it works out from
    # them in, once for all the blocks.
    step_opts <- opts
    step_opts[[".blocks"]] <- text
    if (identical(reg[[s]]$scope %||% "block", "document")) {
      # Decide on the whole document, but report per block, so the caller's
      # block-aligned provenance (page, section, block_id) stays valid. A block
      # the cleaner removed comes back as "" and is dropped by the caller.
      #
      # Block-wise application would make these steps no-ops entirely: a
      # bibliography heading and its entries are separate blocks, and a running
      # head only looks like one when you can see the whole document at once.
      joined <- paste(text, collapse = sep)
      cleaned <- as_chr1(reg[[s]]$fn(joined, step_opts))
      mapped <- map_document_step(text, joined, cleaned)
      if (is.null(mapped)) {
        # Re-running a document-level decision on one block cannot repeat it
        # (a running head needs the other pages to be seen as one), so this is
        # a fallback, and it says so rather than passing for the real thing.
        gr_warn(sprintf(paste0("The document-scoped cleaner '%s' rewrote text inside lines, so its ",
                               "result could not be matched back to the blocks it came from. It ",
                               "was applied to each block on its own instead."), s),
                class = "gr_clean_unmapped")
        mapped <- vapply(text, function(bt) as_chr1(reg[[s]]$fn(bt, step_opts)), character(1),
                         USE.NAMES = FALSE)
      }
      text <- mapped
    } else {
      step_opts[[".memo"]] <- new.env(parent = emptyenv())
      # `.index`: which of `.blocks` the step is on, so it can look up the
      # block's page in `.pages` and its neighbours (page_numbers does).
      text <- vapply(seq_along(text), function(b) {
        step_opts[[".index"]] <- b
        as_chr1(reg[[s]]$fn(text[b], step_opts))
      }, character(1), USE.NAMES = FALSE)
    }
    # One record for each run: a step may be listed twice.
    log[[length(log) + 1L]] <- list(step = s, stage = reg[[s]]$stage, scope = reg[[s]]$scope %||% "block",
                     chars_removed = before - sum(nchar(text)))
  }
  if (length(log)) names(log) <- steps
  attr(text, "gr_clean_log") <- log
  text
}

#' Map a document-scoped step's result back onto the blocks it was given.
#'
#' The step saw `joined`, the blocks separated by blank lines, and returned
#' `cleaned`. Keeping a block only when its WHOLE text survived deleted every
#' block the step edited in part: a paragraph that began with a running head,
#' or a conclusion with the References heading on its next line, went with the
#' line the step removed. So the result is matched line by line instead: each
#' non-blank line of `cleaned` is found, in order, among the lines of `joined`,
#' and every block keeps the lines of it that survived. A block none of whose
#' lines survived comes back as "".
#'
#' That covers a step that removes whole lines, which is what the built-in
#' ones do. A line of the result may also be the start of a line of the
#' input: the step cut the text short inside that line, and took out what
#' followed, to the end ("6 References" and the bibliography after it) or up
#' to a later line it kept (an acknowledgements section). The block the cut
#' fell in keeps what the step left of that line. So a step that removes
#' running heads AND cuts the bibliography off inside a line is mapped too;
#' only a cut that left the input a prefix of itself used to be, so that one
#' fell back and kept the whole bibliography. A line is taken as a copy of
#' the next line of the input that is the same, when there is one, and only
#' otherwise as the start of the nearest line that begins with it; a heading
#' "Results" is not mistaken for a cut running head "Results of the trial"
#' that the step dropped.
#'
#' A step that rewrites text inside lines but keeps every line is mapped line
#' for line. Anything else returns NULL, and the caller falls back.
#' @noRd
map_document_step <- function(text, joined, cleaned) {
  if (identical(cleaned, joined)) return(ifelse(has_content(text), text, ""))
  # A trailing "\n" is appended so strsplit() keeps a block's own trailing
  # empty line. With it, the lines of `joined` are exactly each block's lines
  # with one empty separator line between blocks.
  lines_of <- function(s) strsplit(paste0(s, "\n"), "\n", fixed = TRUE)[[1]]
  orig <- lines_of(joined)
  n <- vapply(text, function(t) length(lines_of(t)), integer(1), USE.NAMES = FALSE)
  owner <- rep(rbind(seq_along(text), 0L), rbind(n, 1L))
  owner <- owner[seq_len(length(owner) - 1L)]     # no separator after the last block
  if (length(owner) != length(orig)) return(NULL)
  out_lines <- lines_of(cleaned)
  blank <- !nzchar(trimws(orig))

  by_block <- function(x) split(x, factor(owner, levels = c(0L, seq_along(text))))[-1L]

  # Blank lines carry nothing to match; a step may add or drop them freely.
  # The copies of each distinct input line, in order, with a pointer to the
  # first one not yet passed: finding the next copy of a line never rescans.
  wanted <- out_lines[nzchar(trimws(out_lines))]
  first <- match(orig, orig)
  groups <- unique(first)
  copies <- split(seq_along(orig), factor(first, levels = groups))
  slot <- integer(length(orig))
  slot[groups] <- seq_along(groups)
  next_copy <- rep(1L, length(groups))
  wanted_slot <- slot[match(wanted, orig)]         # NA: no input line is the same

  kept <- rep(FALSE, length(orig))
  now <- orig                                      # what each input line keeps
  subsequence <- TRUE
  i <- 1L
  for (k in seq_along(wanted)) {
    j <- NA_integer_
    g <- wanted_slot[k]
    if (!is.na(g)) {
      at <- copies[[g]]
      while (next_copy[g] <= length(at) && at[next_copy[g]] < i) next_copy[g] <- next_copy[g] + 1L
      if (next_copy[g] <= length(at)) j <- at[next_copy[g]]
    }
    if (is.na(j)) {
      # No copy of the line left: the start of the nearest line, cut inside it.
      while (i <= length(orig) && !startsWith(orig[i], wanted[k])) i <- i + 1L
      if (i > length(orig)) { subsequence <- FALSE; break }
      j <- i
      now[j] <- wanted[k]
    }
    kept[j] <- TRUE
    i <- j + 1L
  }
  if (!subsequence) {
    # Not the input with lines taken out. The same number of lines means text
    # was rewritten in place, and each block takes back its own lines.
    if (length(out_lines) != length(orig)) return(NULL)
    return(vapply(by_block(out_lines), function(l) {
      t <- paste(l, collapse = "\n")
      if (nzchar(trimws(t))) t else ""
    }, character(1), USE.NAMES = FALSE))
  }

  idx <- by_block(seq_along(orig))
  cut <- now != orig
  vapply(seq_along(text), function(b) {
    own <- idx[[b]]
    content <- own[!blank[own]]
    if (!length(content) || !any(kept[content])) return("")
    if (all(kept[content]) && !any(cut[own])) return(text[b])
    # Not blank: a line of the result it kept (or the start of one) never is.
    paste(now[own[kept[own] | blank[own]]], collapse = "\n")
  }, character(1), USE.NAMES = FALSE)
}

# ---------------------------------------------------------------------------
# Built-in cleaners. Every regex below uses perl = TRUE so that `\s`, `\d` and
# friends mean what they look like they mean.
# ---------------------------------------------------------------------------

#' @noRd
register_builtin_cleaners <- function() {

  gr_register_cleaner("page_numbers", stage = "early", default_on = TRUE,
    description = paste0("Drop decorated page-number lines ('Page 4', '- 12 -', '[12]', and '12.' ",
                         "at the top or bottom of a known page unless the line before runs on ",
                         "into it); bare numbers are kept"),
    fn = function(x, o) {
      # A bare number on its own line is only treated as a page number when it
      # is DECORATED (- 12 -, [12], 12.) . An undecorated number is far more
      # often a table cell, and stripping those silently gutted numeric columns
      # under the default preset. drop_numbered_lines() says where each form
      # is taken for a page number.
      drop_numbered_lines(x, o)
    })

  gr_register_cleaner("captions", stage = "early", default_on = FALSE,
    description = paste0("Drop figure/table caption lines: 'Table 2.', 'Figure 3:', 'Fig. 3 |', ",
                         "'Table 2 Baseline ...' or the label alone, not 'Table 2 shows ...' ",
                         "(OFF by default: a caption can be the only statement of a result)"),
    fn = function(x, o) {
      # A caption's label is followed by punctuation, a title in capitals, or
      # nothing. "Table 2 shows that mortality fell ..." is a result stated in
      # the body, and matching any line that started with the label deleted
      # it: a whole paragraph of a DOCX, the first line of one in a PDF.
      # drop_caption_lines() also leaves a label the line before runs on into.
      drop_caption_lines(x, o)
    })

  gr_register_cleaner("urls", stage = "early", default_on = FALSE,
    description = "Remove URLs (OFF by default: URLs are often the answer)",
    fn = function(x, o) gsub(url_pattern(), "", x, perl = TRUE))

  gr_register_cleaner("emails", stage = "early", default_on = FALSE,
    description = "Remove email addresses",
    fn = function(x, o) {
      gsub("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "", x, perl = TRUE)
    })

  gr_register_cleaner("references", stage = "early", default_on = FALSE, scope = "document",
    description = paste0("Drop a trailing bibliography, from a References/Bibliography heading ",
                         "to the end; in a Markdown file a line indented 4 or more spaces is ",
                         "code, not a heading"),
    fn = function(x, o) {
      # Correct version of the old one-liner. The heading must be on its own
      # line, optionally numbered and optionally a Markdown heading ("##
      # References", with or without closing # marks), so a mid-sentence
      # mention of "references" is not a match; and it must start at or after
      # `references_after` (0.4 by default) of the text, that is, anywhere
      # after the first 40%, so a References entry in a table of contents
      # does not truncate the document. A line inside a fenced code block
      # ("```" or "~~~" to the matching closing fence) is code, not a heading,
      # so a "# references" comment there does not match. The first such
      # heading ends the text.
      #
      # Indentation before the heading is allowed, because PDF and plain text
      # indent headings. In Markdown a line indented four or more spaces (or a
      # tab) is an indented code block or the rest of a paragraph, never a
      # heading, so for a Markdown source (`.source_type` "md", which
      # gr_ingest() gives for a file the md extractor read) at most three
      # spaces are allowed, as extract_md() allows for its headings.
      md <- identical(o[[".source_type", exact = TRUE]], "md")
      m <- gregexpr(paste0("(?mi)^", if (md) " {0,3}" else "[ \t]*",
                           "(?:#{1,6}[ \t]+)?(?:\\d+\\.?[ \t]*)?",
                           "(references|bibliography|works cited)[ \t:]*(?:(?<=[ \t])#+[ \t]*)?\r?$"),
                    x, perl = TRUE)[[1]]
      if (m[1] == -1) return(x)
      after <- references_after(o)
      pos <- as.integer(m)
      total <- nchar(x)
      cand <- pos[pos >= total * after]
      cand <- cand[!in_code_fence(x, cand)]
      # A block the Markdown extractor took a four-space indent off still
      # started indented in the file (`.indented`, from gr_ingest()).
      if (md) cand <- cand[!at_indented_block(x, cand, o)]
      if (!length(cand)) return(x)
      substr(x, 1, max(cand[1] - 1L, 0L))
    })

  gr_register_cleaner("hyphenation", stage = "early", default_on = TRUE,
    description = paste0("Rejoin words split across line breaks by PDF layout ('mito-\\nchondria', ",
                         "'LIA-\\nBLE' in capitals); a compound the document writes with its ",
                         "hyphen elsewhere ('follow-up') keeps it; number ranges ('18-\\n65') ",
                         "and compounds ('Anglo-\\nSaxon') are left alone"),
    fn = function(x, o) {
      rejoin_hyphenated(x, compounds = function() {
        document_compounds(o[[".blocks", exact = TRUE]] %||% x, o[[".memo", exact = TRUE]])
      })
    })

  gr_register_cleaner("headers_footers", stage = "early", default_on = FALSE, scope = "document",
    description = paste0("Drop running heads and feet: short lines repeated at the top or bottom ",
                         "of many pages, or at the edge of blocks of two or more lines where ",
                         "pages are not known (cleaner_opts$header_no_pages)"),
    fn = function(x, o) drop_running_heads(x, o))

  gr_register_cleaner("collapse_whitespace", stage = "late", default_on = TRUE,
    description = "Collapse runs of spaces/tabs and 2+ consecutive blank lines, and trim block edges; preserves paragraph breaks",
    fn = function(x, o) {
      # A line of no-break or ideographic spaces is a blank line, and becomes
      # one. Inside a line those spaces are kept: "1<no-break space>200" is one
      # number, which the quotation check must be able to see.
      x <- gsub(sprintf("(?m)^[ \t%s]+$", .gr_uspace), "", x, perl = TRUE)
      x <- gsub("[ \t]+", " ", x, perl = TRUE)
      x <- gsub("[ \t]*\n[ \t]*", "\n", x, perl = TRUE)
      x <- gsub("\n{3,}", "\n\n", x, perl = TRUE)
      trimws(x)
    })

  gr_register_cleaner("control_chars", stage = "late", default_on = TRUE,
    description = "Strip control and zero-width characters that survive PDF extraction",
    fn = function(x, o) {
      # U+200C ZWNJ and U+200D ZWJ are NOT stripped: they are meaningful in
      # Indic and Persian orthography and in emoji sequences. Removing them
      # turned one family emoji into three people and mis-spelled Devanagari.
      x <- gsub("[\u200b\u200e\u200f\ufeff]", "", x, perl = TRUE)
      if (any(grepl("\u00ad", x, fixed = TRUE))) x <- soft_hyphens(x)
      gsub("[\\x00-\\x08\\x0b\\x0c\\x0e-\\x1f]", " ", x, perl = TRUE)
    })

  gr_register_cleaner("ligatures", stage = "late", default_on = TRUE,
    description = "Expand typographic ligatures and straighten smart quotes; en and em dashes are kept",
    fn = function(x, o) {
      # The en and em dash stay as they are. Written as "-" and "--" they no
      # longer matched a quotation that kept the source's dash, which the
      # check folds to one hyphen ("effects<em dash>though" against
      # "effects--though"); and "cohort-482 participants in all-was" read as
      # compounds and a minus sign to the check's word and number boundaries,
      # which know the dashes themselves for punctuation.
      from <- c("\ufb00", "\ufb01", "\ufb02", "\ufb03", "\ufb04",
                "\u201c", "\u201d", "\u2018", "\u2019", "\u2026")
      to   <- c("ff", "fi", "fl", "ffi", "ffl", "\"", "\"", "'", "'", "...")
      for (i in seq_along(from)) x <- gsub(from[i], to[i], x, fixed = TRUE)
      x
    })

  gr_register_cleaner("remove_numbers", stage = "late", default_on = FALSE,
    description = "Replace every digit with a space. OFF by default: this makes figures, dates and percentages unanswerable",
    fn = function(x, o) gsub("\\d+", " ", x, perl = TRUE))

  gr_register_cleaner("remove_punctuation", stage = "late", default_on = FALSE,
    description = "Replace punctuation with spaces. OFF by default: destroys sentence boundaries",
    # (*UCP) makes \w Unicode-aware; without it [[:alnum:]] is ASCII-only under
    # PCRE here and every accented or non-Latin letter was deleted too.
    fn = function(x, o) gsub("(*UCP)[^\\w\\s]", " ", x, perl = TRUE))

  gr_register_cleaner("ascii_only", stage = "late", default_on = FALSE,
    description = "Transliterate to ASCII (drops accents and non-Latin scripts)",
    fn = function(x, o) to_ascii(x))

  gr_register_cleaner("lowercase", stage = "late", default_on = FALSE,
    description = "Lowercase everything (loses proper-noun and acronym signal)",
    # lower_text(), not tolower(): in a C locale tolower() lowers A-Z alone, and
    # the same document came out differently on a different machine.
    fn = function(x, o) lower_text(x))

  invisible(NULL)
}

#' Soft hyphens (U+00AD) taken out of words, and written as a hyphen beside a
#' number.
#'
#' Some PDF fonts map the glyph they draw every hyphen and minus with to
#' U+00AD. Deleted there, "<U+00AD>0.41" became 0.41 and "12<U+00AD>15 years"
#' 1215 years, and the quotation check verified both. No word is broken before
#' a digit or after one, so beside a number it is the hyphen the page shows: a
#' minus, a range or a compound ("COVID<U+00AD>19", "12<U+00AD>week").
#' @noRd
soft_hyphens <- function(x) {
  number <- "(?:\\p{Sc} ?)?[.,]?\\p{Nd}"
  sp <- "[ \u00a0\u2007\u2009\u202f]"
  x <- gsub(paste0("\u00ad(?=", number, ")|(?<![\\p{L}\\p{M}])\u00ad(?=", sp, number, ")|",
                   "(?<=\\p{Nd})\u00ad(?=\\p{L}|[ \t]*\r?\n[ \t]*\\p{Nd})"),
            "-", x, perl = TRUE)
  gsub("\u00ad", "", x, fixed = TRUE)
}

#' Text in ASCII: what the `ascii_only` cleaner does.
#'
#' iconv()'s "//TRANSLIT" is the platform's: macOS wrote the accent as a quote
#' mark ("Caf'e Z\"urich"), glibc dropped it, and where a block held one
#' character iconv could not write (a Chinese one) the whole block came back
#' NA and every accented letter in it became a space ("Caf  Z rich"). So one
#' word came out two ways in one document, and differently on another
#' machine. The letters are folded here instead, the same everywhere:
#' fold_latin() takes the accents off Latin letters and spells out ligatures
#' and letters such as the sharp s, curly quotes and dashes become their ASCII
#' marks, and only what is still not ASCII becomes a space.
#' @noRd
to_ascii <- function(x) {
  x <- fold_latin(x)
  x <- gsub("[\u2018\u2019\u201a\u201b\u2032]", "'", x, perl = TRUE)
  x <- gsub("[\u201c\u201d\u201e\u201f\u2033\u00ab\u00bb]", "\"", x, perl = TRUE)
  x <- gsub("[\u2010-\u2015\u2212]", "-", x, perl = TRUE)
  x <- gsub("\u2026", "...", x, fixed = TRUE)
  gsub("[^\\x01-\\x7f]", " ", x, perl = TRUE)
}

#' Which of `lines` end a sentence: a full stop, question or exclamation
#' mark, with any closing quotes or brackets after it, at the end of the line.
#' @noRd
line_ends_sentence <- function(lines) {
  grepl("[.!?\u3002\uff01\uff1f][\"'\u201d\u2019)\\]]*[ \t]*\r?$", mark_utf8(lines), perl = TRUE)
}

#' Lines emptied of their text. One that ended in "\r" (Windows line ends)
#' keeps it, so the line ends of the text stay all of one kind.
#' @noRd
blank_line <- function(lines) ifelse(endsWith(lines, "\r"), "\r", "")

#' What the `urls` cleaner takes for a web address.
#'
#' It took everything up to the next white space. In a sentence that is the
#' closing bracket, comma or full stop after the address, and in Chinese or
#' Japanese, which put no spaces between words, the rest of the passage. An
#' address ends at white space, a quotation mark, "<" or ">", full-width
#' punctuation, a Chinese, Japanese or Korean letter, or a closing bracket
#' that it did not open; "/Speed_(film)" is whole. Stops and quotes at its end
#' belong to the sentence. A host written in those letters is read up to its
#' last dot.
#' @noRd
url_pattern <- function() {
  cjk <- "\\p{Han}\\p{Hiragana}\\p{Katakana}\\p{Hangul}\u30fb\u30fc"
  end <- paste0("\\s\"<>\u201c\u201d\u00ab\u00bb", .gr_uspace, "\u3001-\u303f",
                "\uff01-\uff0f\uff1a-\uff20\uff3b-\uff40\uff5b-\uff65", cjk)
  one <- paste0("[^", end, "()\\[\\]]")
  paste0("(?i)\\b(?:https?://|www\\.)(?:[\\p{L}\\p{N}\u30fc-]*[", cjk, "][\\p{L}\\p{N}\u30fc-]*\\.)*+",
         "(?:", one, "|(\\((?:", one, "++|(?1)|(?2))*+\\))|(\\[(?:", one, "++|(?1)|(?2))*+\\])|[(\\[])+",
         "(?<![.,;:!?'\u2018\u2019(\\[])")
}

#' A count from a cleaner's options, `default` when it is not set. One that
#' cannot be read warns and uses the default (na_default()); Inf is the
#' largest count there is.
#' @noRd
cleaner_count <- function(o, name, default) {
  v <- o[[name, exact = TRUE]]
  if (is.null(v)) return(default)
  v <- as.numeric(na_default(v, default, name))
  as.integer(min(max(v, 0), .Machine$integer.max))
}

#' One of `choices` from a cleaner's options, the first when it is not set.
#' A value that is not one of them warns and uses the first, as a number that
#' cannot be read does (na_default()).
#' @noRd
cleaner_choice <- function(o, name, choices) {
  v <- o[[name, exact = TRUE]]
  if (is.null(v)) return(choices[1L])
  if (is.character(v) && length(v) == 1L && v %in% choices) return(v)
  gr_warn(sprintf("`%s` must be one of %s; using the default (\"%s\").", name,
                  paste0("\"", choices, "\"", collapse = ", "), choices[1L]),
          class = "gr_bad_setting")
  choices[1L]
}

#' Drop the lines the `page_numbers` cleaner takes for page numbers: "Page
#' 12", "p. 12", "- 12 -", "[12]" and "12.".
#'
#' The first four went wherever they stood. A line that is only "[12]" is a
#' citation wrapped onto its own line, or the label of a reference list entry,
#' far more often than a page number, and "page 14" wraps onto a line of its
#' own inside a sentence ("the details are given on" / "page 14" / "of the
#' supplement"). Both were cut out of the text. So, unless
#' `o$page_number_lines` (`cleaner_opts`) is `"always"`, which is the rule as
#' it was:
#'
#' - "[12]" stays when the line before runs on into it (a citation) or a line
#'   of text follows it directly (a list label), and, where the block's page
#'   is known, when it is not the first or last line of that page.
#' - "page 14" and "p. 14" written in lower case stay when the line before
#'   runs on into them. "Page 14" with a capital is a foot or head whatever
#'   stands before it: a running title often does.
#' - "- 12 -" goes as before.
#'
#' Then the lines that are a number and a full stop ("12."), as a page number
#' is set, but not where the line before runs on into it.
#'
#' Hard-wrapped text puts the number a sentence ends on alone on its last line
#' ("the total enrolled was" / "1200.", "shown in Table" / "3."), and dropping
#' every such line took the value out of the sentence. The line can go when it
#' opens the block or follows a blank line, or when the line before it ends a
#' sentence; one that ends mid-sentence (a word, a comma, a colon) is being
#' continued, and keeps its number.
#'
#' That alone is not evidence of a page number: cleaning runs block by block,
#' so a block that is only "12." or "2019." always opens its block, and the
#' answers, years and list values written that way all went, under the
#' default preset and in text that has no pages at all. So the line must also
#' stand where a page number stands: the first or last line of a page the
#' caller knows (`o$.pages`, with the block's place in `o$.index` and the
#' other blocks in `o$.blocks`). Without a known page it is kept.
#' `o$page_number_stop = "always"` (`cleaner_opts`) asks for no page, which is
#' what this did before; the default is `"page_edge"`.
#' @noRd
drop_numbered_lines <- function(x, o = list()) {
  form <- c(
    page = "^[ \t]*(?i:page|p\\.)[ \t]*\\d+[ \t]*(?i:of[ \t]*\\d+)?[ \t]*\r?$",
    dash = "^[ \t]*[-\u2013\u2014][ \t]*\\d{1,4}[ \t]*[-\u2013\u2014][ \t]*\r?$",
    bracket = "^[ \t]*\\[[ \t]*\\d{1,4}[ \t]*\\][ \t]*\r?$",
    stop = "^[ \t]*\\d{1,4}[ \t]*\\.[ \t]*\r?$")
  if (!grepl(paste0("(?m)(?:", paste(form, collapse = "|"), ")"), x, perl = TRUE)) return(x)
  # A trailing "\n" makes strsplit() keep a final empty line, so pasting the
  # lines back with "\n" gives `x` again exactly.
  lines <- mark_utf8(strsplit(paste0(x, "\n"), "\n", fixed = TRUE)[[1]])
  is <- function(f) which(grepl(form[[f]], lines, perl = TRUE))
  # The line before each of `at` is text that does not end a sentence.
  run_on <- function(at) {
    prev <- c("", lines)[at]
    has_visible(prev) & !line_ends_sentence(prev)
  }
  page <- is("page"); dash <- is("dash"); bracket <- is("bracket")
  if (length(page) || length(bracket)) {
    how <- cleaner_choice(o, "page_number_lines", c("standalone", "always"))
    if (identical(how, "standalone")) {
      lower <- grepl("^[ \t]*p", lines[page], perl = TRUE)
      page <- page[!(lower & run_on(page))]
      if (length(bracket)) {
        label <- has_visible(c(lines, "")[bracket + 1L])
        edge <- page_edge_lines(lines, o)
        bracket <- bracket[!run_on(bracket) & !label & (is.null(edge) | bracket %in% edge)]
      }
    }
  }
  lines[c(page, dash, bracket)] <- blank_line(lines[c(page, dash, bracket)])
  hit <- is("stop")
  if (length(hit)) {
    when <- cleaner_choice(o, "page_number_stop", c("page_edge", "always"))
    alone <- !run_on(hit)
    if (identical(when, "page_edge")) alone <- alone & hit %in% page_edge_lines(lines, o)
    lines[hit[alone]] <- blank_line(lines[hit[alone]])
  }
  paste(lines, collapse = "\n")
}

#' Which of a block's `lines` are the first or the last line with text on the
#' block's page: the first of the first block on that page, the last of the
#' last. NULL when the block's page is not known, that is without `o$.pages`
#' (a page per block of `o$.blocks`), `o$.index` (the block's place among
#' them) or a page for this block.
#'
#' The first and last block with text on each page are worked out once for
#' the step and kept in `o$.memo` (see gr_clean()). Working them out for each
#' block that asked took time in proportion to the square of the number of
#' blocks: a numbered list of 8,000 blocks took eight seconds.
#' @noRd
page_edge_lines <- function(lines, o) {
  blocks <- o[[".blocks", exact = TRUE]]
  pages <- o[[".pages", exact = TRUE]]
  b <- o[[".index", exact = TRUE]]
  if (is.null(blocks) || is.null(b) || length(b) != 1L || is.na(b) ||
      length(pages) != length(blocks) || b < 1L || b > length(blocks)) {
    return(NULL)
  }
  memo <- o[[".memo", exact = TRUE]]
  at <- if (is.environment(memo)) memo$page_edges
  if (is.null(at)) {
    page <- suppressWarnings(as.integer(pages))
    on <- which(!is.na(page) & has_visible(blocks))
    at <- list(page = page, first = tapply(on, page[on], min), last = tapply(on, page[on], max))
    if (is.environment(memo)) memo$page_edges <- at
  }
  if (is.na(at$page[b])) return(NULL)
  shown <- which(has_visible(lines))
  if (!length(shown)) return(integer(0))
  key <- as.character(at$page[b])
  # A block with no text of its own left is still on its page.
  first <- min(b, at$first[key], na.rm = TRUE)
  last <- max(b, at$last[key], na.rm = TRUE)
  c(if (b == first) shown[1L], if (b == last) shown[length(shown)], integer(0))
}

#' Drop a block's caption lines: what the `captions` cleaner does.
#'
#' A caption starts with its label ("Table 2.", "Figure 3:", "Fig. 3 |",
#' "Table 2 Baseline ...", or the label alone). So does a line of a
#' hard-wrapped paragraph when the label happens to fall at the wrap:
#' "... we followed (see" / "Table 2). Mortality fell by 40% ...". Every such
#' line was deleted to its end, mid-paragraph, with the result it stated. A
#' line is now a caption only where one can start: it opens the block, or
#' follows a blank line, another caption, or a line that ends a sentence. And
#' a label closed by ")" is no caption while a "(" before it in the block is
#' still open: that bracket is a reference to the table.
#'
#' Most captions in PDF text are longer than a line, and only the line with
#' the label went: "Table 2. Baseline characteristics of the" was dropped and
#' "participants, by treatment arm (n = 240)" stayed, a fragment with a figure
#' in it and nothing to say what it belongs to. The lines a caption wraps onto
#' go with it: up to three lines that follow directly, each starting with a
#' lower-case letter, until one ends a sentence. A line that starts with a
#' capital or a digit stays, since a table's first row looks like that.
#' `o$caption_wrapped = "keep"` (`cleaner_opts`) drops the label's line alone,
#' as before.
#' @noRd
drop_caption_lines <- function(x, o = list()) {
  # The whole number, "3.2" as well as "3": the dot in "Table 3.2 shows ..." is
  # not the end of a label. Possessive (*+), so no match gives part of it back.
  label <- paste0("^[ \t]*(?i:figure|fig\\.|table|tbl\\.|exhibit|chart)[ \t]*",
                  "S?\\d+(?:[.\u2013-]\\d+)*+[A-Za-z]?")
  pat <- paste0(label, "(?:[ \t]*\r?$|[ \t]*[.:|)\u2013\u2014].*$|[ \t]+-[ \t].*$|[ \t]+\\p{Lu}.*$)")
  if (!grepl(paste0("(?m)", pat), x, perl = TRUE)) return(x)
  lines <- mark_utf8(strsplit(paste0(x, "\n"), "\n", fixed = TRUE)[[1]])
  hit <- grepl(pat, lines, perl = TRUE)
  closes <- grepl(paste0(label, "[ \t]*\\)"), lines, perl = TRUE)
  count <- function(ch) lengths(regmatches(lines, gregexpr(ch, lines, fixed = TRUE)))
  # Brackets opened and not yet closed before each line.
  open_before <- c(0L, cumsum(count("(") - count(")")))[seq_along(lines)]
  starts <- c(TRUE, !has_visible(lines[-length(lines)]) | line_ends_sentence(lines[-length(lines)]))
  wrapped <- identical(cleaner_choice(o, "caption_wrapped", c("drop", "keep")), "drop")
  runs_on <- !hit & grepl("^[ \t]*\\p{Ll}", lines, perl = TRUE)
  drop <- logical(length(lines))
  for (i in which(hit)) {
    can_start <- starts[i] || (i > 1L && drop[i - 1L])
    if (!can_start || (closes[i] && open_before[i] > 0L)) next
    drop[i] <- TRUE
    j <- i
    while (wrapped && j < length(lines) && j - i < 3L && runs_on[j + 1L] &&
           !line_ends_sentence(lines[j])) {
      j <- j + 1L
      drop[j] <- TRUE
    }
  }
  lines[drop] <- blank_line(lines[drop])
  paste(lines, collapse = "\n")
}

#' The compounds a document writes with a hyphen inside a line, lower case,
#' as "follow-up": each pair of words either side of a hyphen, so
#' "investigator-blinded-trial" gives "investigator-blinded" and
#' "blinded-trial". Kept in `memo` (see gr_clean()), so a document's blocks
#' are read once, not once per block.
#' @noRd
document_compounds <- function(texts, memo = NULL) {
  if (is.environment(memo) && !is.null(memo$compounds)) return(memo$compounds)
  texts <- mark_utf8(as.character(texts))
  tok <- unique(unlist(regmatches(texts, gregexpr("\\p{L}+(?:[-\u2010\u2011]\\p{L}+)+", texts,
                                                  perl = TRUE)), use.names = FALSE))
  out <- character(0)
  if (length(tok)) {
    parts <- strsplit(tok, "[-\u2010\u2011]", perl = TRUE)
    out <- unlist(lapply(parts, function(p) paste(p[-length(p)], p[-1L], sep = "-")),
                  use.names = FALSE)
    out <- unique(lower_text(mark_utf8(out)))
  }
  if (is.environment(memo)) memo$compounds <- out
  out
}

#' Whether each position of `x` is the start of a block that `.indented` in
#' `o` marks: one whose first line the Markdown extractor took an indent of
#' four or more spaces off. `x` must be the blocks in `o$.blocks` joined as
#' gr_clean() joins them, so the positions can be placed; otherwise, or
#' without `.indented`, nothing is.
#' @noRd
at_indented_block <- function(x, pos, o) {
  out <- rep(FALSE, length(pos))
  ind <- o[[".indented", exact = TRUE]]
  blocks <- o[[".blocks", exact = TRUE]]
  if (!length(pos) || !is.logical(ind) || !is.character(blocks) ||
      length(ind) != length(blocks) || !any(ind %in% TRUE) ||
      !identical(paste(blocks, collapse = "\n\n"), x)) return(out)
  starts <- cumsum(c(1L, nchar(blocks) + 2L))[seq_along(blocks)]
  pos %in% starts[ind %in% TRUE]
}

#' Whether each position of `x` lies inside a fenced Markdown code block.
#'
#' A fence is a line that starts with up to three spaces and three or more
#' backticks or tildes; the block ends at the next fence line of the same
#' character at least as long. A fence that is never closed is not taken as
#' one, so a stray run of backticks in a PDF's text does not hide every
#' heading after it.
#' @noRd
in_code_fence <- function(x, pos) {
  out <- rep(FALSE, length(pos))
  if (!length(pos)) return(out)
  f <- gregexpr("(?m)^ {0,3}(`{3,}|~{3,})", x, perl = TRUE)[[1]]
  if (f[1] == -1) return(out)
  starts <- as.integer(f)
  runs <- substring(x, starts, starts + attr(f, "match.length") - 1L)
  runs <- trimws(runs)
  i <- 1L
  while (i < length(starts)) {
    ch <- substr(runs[i], 1L, 1L)
    close <- which(seq_along(starts) > i & substr(runs, 1L, 1L) == ch &
                     nchar(runs) >= nchar(runs[i]))
    if (!length(close)) {
      i <- i + 1L
      next
    }
    j <- close[1]
    out <- out | (pos > starts[i] & pos < starts[j])
    i <- j + 1L
  }
  out
}

#' Where in a text the `references` cleaner starts looking for a bibliography
#' heading, as a share of the text: `cleaner_opts$references_after`, 0.4 when
#' it is not set. A value that cannot be read warns and uses 0.4; one outside
#' \[0, 1\] is clamped with a warning.
#' @noRd
references_after <- function(o) {
  v <- o[["references_after", exact = TRUE]]
  if (is.null(v)) return(0.4)
  clamp_warn(na_default(v, 0.4, "references_after"), 0, 1, "references_after",
             integer = FALSE)
}

#' Drop running heads and feet from a document's text: what the
#' `headers_footers` cleaner does.
#'
#' Every short line repeated three times anywhere used to go, which took the
#' repeated values of a table ("12", "Yes", "NR") with it and left the values
#' that were not repeated beside the wrong labels. A running head is known by
#' where it stands, so the lines are put back on their pages, from `.pages`
#' (the blocks' pages, which gr_ingest() gives) or form feeds. Then the PDF
#' reader's own test, drop_running_lines(), picks the lines repeated at the
#' top or bottom of many pages. Where no pages are known there is no position
#' to go by, and `o$header_no_pages` (`cleaner_opts`) says what is done:
#'
#' - `"attached"`, the default: a line is taken only when it has a letter in
#'   it and is the first or last line of a block of two or more lines, as a
#'   head is in text where pages ran together. A line that is the whole of
#'   its block is kept: the blocks are joined by blank lines, so every
#'   one-line block stood at an "edge", and every repeated answer ("Yes"),
#'   sub-heading ("Methods") and list item went. The same answer under its
#'   question, and a speaker's name over each turn of an interview, are the
#'   edge of a block of two lines too. So the line must also recur as a
#'   running head does, about a page apart: at least half of its copies stand
#'   `o$header_min_gap` lines or more (15 by default) after the copy before.
#'   And a line that ends in a colon is never taken: it introduces what
#'   follows it. `header_min_gap = 0` asks for neither, the rule as it was.
#' - `"edges"`: a line that is the whole of its block is taken too, as
#'   before. That is a guess, and takes a repeated label for a running head.
#' - `"off"`: nothing is taken without pages.
#' @noRd
drop_running_heads <- function(x, o) {
  lines <- strsplit(paste0(x, "\n"), "\n", fixed = TRUE)[[1]]
  if (length(lines) < 8L) return(x)
  max_chars <- cleaner_count(o, "header_max_chars", 80L)
  times <- max(3L, cleaner_count(o, "header_min_repeats", 3L))
  page <- line_pages(x, lines, o)
  drop <- if (!is.null(page)) {
    running_on_pages(lines, page, max_chars, times)
  } else {
    how <- cleaner_choice(o, "header_no_pages", c("attached", "edges", "off"))
    if (identical(how, "off")) return(x)
    gap <- if (identical(how, "attached")) cleaner_count(o, "header_min_gap", 15L) else 0L
    running_at_edges(lines, max_chars, times, whole = identical(how, "edges"), min_gap = gap)
  }
  if (!any(drop)) return(x)
  paste(lines[!drop], collapse = "\n")
}

#' The page of each line of `x`, a document's blocks joined by blank lines, or
#' NULL when none is known. From `.pages` when those are the blocks' pages and
#' `x` is their text; otherwise from form feeds, which pdftotext puts between
#' pages. A line between blocks, or of a block with no page, has none (NA).
#' @noRd
line_pages <- function(x, lines, o) {
  blocks <- o[[".blocks", exact = TRUE]]
  pages <- o[[".pages", exact = TRUE]]
  if (!is.null(blocks) && length(pages) == length(blocks) && any(!is.na(pages)) &&
      identical(paste(blocks, collapse = "\n\n"), x)) {
    n <- vapply(blocks, function(t) length(strsplit(paste0(t, "\n"), "\n", fixed = TRUE)[[1]]),
                integer(1), USE.NAMES = FALSE)
    owner <- rep(rbind(seq_along(blocks), 0L), rbind(n, 1L))
    owner <- owner[seq_len(length(owner) - 1L)]
    if (length(owner) == length(lines)) {
      return(ifelse(owner > 0L, suppressWarnings(as.integer(pages))[pmax(owner, 1L)], NA_integer_))
    }
  }
  ff <- grepl("\f", lines, fixed = TRUE)
  if (any(ff)) return(cumsum(ff) + 1L)
  NULL
}

#' Which lines drop_running_lines() takes for running heads and feet, once the
#' lines are put on their pages.
#' @noRd
running_on_pages <- function(lines, page, max_chars, times) {
  drop <- logical(length(lines))
  plain <- gsub("\f", "", lines, fixed = TRUE)
  on <- !is.na(page)
  idx <- split(which(on), factor(page[on], levels = unique(page[on])))
  if (length(idx) < 3L) return(drop)
  kept <- drop_running_lines(lapply(idx, function(i) plain[i]), min_pages = times,
                             max_chars = max_chars)
  for (k in seq_along(idx)) {
    own <- idx[[k]]
    keep <- kept[[k]]
    if (length(keep) == length(own)) next
    drop[own[taken_lines(plain[own], keep)]] <- TRUE
  }
  drop
}

#' Which of a page's lines are missing from `keep`, the same lines in order
#' with the running ones taken out.
#' @noRd
taken_lines <- function(lines, keep) {
  gone <- logical(length(lines))
  j <- 1L
  for (i in seq_along(lines)) {
    if (j <= length(keep) && identical(lines[i], keep[j])) j <- j + 1L
    else gone[i] <- TRUE
  }
  gone
}

#' Short lines with a letter in them, repeated `times` times or more, each
#' time at the edge of its block (the first or last line of a block of two or
#' more lines; with `whole = TRUE` also a line that is the whole of its
#' block): the running heads of text whose pages are not known. With
#' `min_gap` above 0, a line that ends in a colon is no candidate, and at
#' least half of a line's copies must stand `min_gap` lines or more after the
#' copy before.
#' @noRd
running_at_edges <- function(lines, max_chars, times, whole = FALSE, min_gap = 0L) {
  trimmed <- mark_utf8(trimws(lines))
  text <- has_visible(trimmed)
  n <- length(lines)
  above <- c(FALSE, text[-n])
  below <- c(text[-1L], FALSE)
  edge <- text & (!above | !below)
  if (!whole) edge <- edge & (above | below)
  cand <- edge & nchar(trimmed) <= max_chars & grepl("\\p{L}", trimmed, perl = TRUE)
  if (min_gap > 0L) cand <- cand & !grepl("[:\uff1a]$", trimmed, perl = TRUE)
  drop <- logical(n)
  if (!any(cand)) return(drop)
  at <- split(which(cand), trimmed[cand])
  at <- at[lengths(at) >= times]
  if (min_gap > 0L) {
    at <- at[vapply(at, function(p) mean(diff(p) >= min_gap) >= 0.5, logical(1))]
  }
  drop[cand & trimmed %in% names(at)] <- TRUE
  drop
}

#' `x` cut at each line end that breaks a word with a hyphen before a small
#' letter, without the hyphen, the line end and the blanks around it. Read
#' line by line: R 4.1 checks the whole string again at each match of a Perl
#' pattern, so one search of a long block took time with the square of it.
#' @noRd
hyphen_pieces <- function(x) {
  if (!grepl("[-\u2010\u2011][ \t]*\r?\n", x, perl = TRUE)) return(x)
  # The added "\n" makes strsplit() keep a final empty line.
  lines <- strsplit(paste0(x, "\n"), "\n", fixed = TRUE)[[1]]
  n <- length(lines)
  tail <- "(?<=\\p{L})[-\u2010\u2011][ \t]*\r?\\z"
  cut <- which(grepl(tail, lines[-n], perl = TRUE) &
                 grepl("^[ \t]*\\p{Ll}", lines[-1L], perl = TRUE))
  if (!length(cut)) return(x)
  lines[cut] <- sub(tail, "", lines[cut], perl = TRUE)
  lines[cut + 1L] <- sub("^[ \t]+", "", lines[cut + 1L], perl = TRUE)
  first <- c(1L, cut + 1L)
  last <- c(cut, n)
  vapply(seq_along(first), function(i) {
    paste(lines[first[i]:last[i]], collapse = "\n")
  }, "")
}

#' Rejoin words that PDF layout split at a line break with a hyphen.
#'
#' A letter before the hyphen and a lower-case letter after it. `\w` also
#' matched digits, so a range that wrapped at its hyphen ("aged 18-" / "65
#' years") became one wrong number, "aged 1865 years", and a quote of that
#' number then checked out against the document. In mixed-case text an
#' upper-case letter after the break is a compound ("Anglo-" / "Saxon"), not a
#' split word. `[ \t]` rather than `\s`, so the match cannot run across a
#' blank line; `\r?`, so text with Windows line ends is rejoined too.
#'
#' Text set in capitals (a disclaimer, a contract's liability clause) has
#' nothing but capitals after its breaks, so that rule never fired there:
#' "LIA-" / "BLE" stayed split, and a quote of "LIABLE" failed to check out. A
#' word of capitals broken before more capitals is rejoined as well when the
#' text around it is set in capitals, and left alone in mixed-case text, where
#' the pair is two abbreviations ("the HIV-" / "AIDS epidemic", "analysed by
#' LC-" / "MS/MS").
#'
#' What counts as the text around it: the nearest 12 letters before the pair
#' on its first line, and the nearest 12 after it on its second. A side is set
#' in capitals when those letters have at least five capitals and at most one
#' lower-case letter ("Le CONTRAT DE LI-", "(a) FOR ANY INDI-"), and mixed case
#' when they have a lower-case letter and are not set in capitals. The pair is
#' joined when either side is set in capitals, or when neither is mixed case (a
#' heading on lines of its own, "8. INDEMNI-" / "FICATION"). Judging by the one
#' nearest word, as the rule first did, joined pairs in ordinary prose whenever
#' an abbreviation stood beside them: "A PET-" / "CT scan", "Phase II HIV-" /
#' "AIDS", "LC-" / "MS/MS". A lone word of capitals broken inside mixed-case
#' text ("Please read CARE-" / "FULLY") looks exactly like "the HIV-" / "AIDS
#' epidemic" and is left split too; that is the price of keeping those apart.
#' Lines above or below the pair are not looked at: a heading in capitals on
#' the line before ("RESULTS" / "US-" / "UK trade grew") says nothing about the
#' prose that follows it.
#'
#' The block is cut into lines and only the ends of lines are looked at, so the
#' time grows with the length of the block. Matching the pairs across the whole
#' block and slicing it by character position once per pair took time in
#' proportion to the length times the number of pairs: a 2 MB block in capitals
#' took a minute.
#'
#' Not every hyphen at a line end is the break's. TeX breaks lines after the
#' hyphen of a compound too ("placebo-" / "controlled", "follow-" / "up"), and
#' deleting it made words that are not in the document, so a faithful
#' quotation of "placebo-controlled" did not check out. A split word and a
#' compound look the same at the break; what tells them apart is the rest of
#' the document. So a pair the rules above would join keeps its hyphen, on one
#' line, when the document writes that compound with the hyphen inside a line
#' somewhere (`compounds`, lower case; see document_compounds()). One it
#' writes nowhere is still joined: a limitation of the step, which a spec can
#' avoid by leaving `hyphenation` out of `clean`.
#'
#' A hyphen left hanging before a joining word is no break either: "pre-" /
#' "and post-intervention" is "pre- and post-intervention", and joining it
#' made "preand". So the hyphen stays, with one space after it, when the next
#' line starts with such a word and more text follows it (`.gr_hung_hyphen`).
#' "to", "en" and "bis" are also the last syllable of words ("pota-" / "to",
#' "wood-" / "en", "canna-" / "bis"), so they count only where the word after
#' them has a hyphen of its own ("low-" / "to middle-income").
#'
#' A soft hyphen (U+00AD) before the line break is the layout's own mark for a
#' split word, so that pair is always joined, whatever case follows.
#'
#' `compounds` is those compounds, or a function that returns them, called
#' only when the text has a break to decide; by default, the compounds of `x`
#' itself.
#' @noRd
rejoin_hyphenated <- function(x, compounds = NULL) {
  if (length(x) != 1L) {
    return(vapply(x, rejoin_hyphenated, character(1), compounds = compounds, USE.NAMES = FALSE))
  }
  if (is.na(x)) return(x)
  own <- x
  lex <- NULL
  lexicon <- function() {
    if (is.null(lex)) {
      lex <<- if (is.function(compounds)) compounds()
              else if (is.null(compounds)) document_compounds(own)
              else compounds
    }
    lex
  }
  written <- function(left, right) {
    if (!length(lexicon())) return(rep(FALSE, length(left)))
    lower_text(mark_utf8(paste(left, right, sep = "-"))) %in% lexicon()
  }
  # A soft hyphen marks a place where a word may be broken, and is never
  # part of the word: at a line end the two halves are one word.
  if (grepl("\u00ad", x, fixed = TRUE)) {
    x <- gsub("\u00ad[ \t]*\r?\n[ \t]*(?=\\p{L})", "", x, perl = TRUE)
  }
  # Cut at the breaks; each break's words are the letters that end the piece
  # before it and start the piece after it.
  pieces <- hyphen_pieces(x)
  k <- length(pieces)
  if (k > 1L) {
    hung <- grepl(.gr_hung_hyphen, pieces[-1L], perl = TRUE)
    keep <- rep(FALSE, k - 1L)
    if (length(lexicon())) {
      left <- regmatches(pieces[-k], regexpr("\\p{L}+$", pieces[-k], perl = TRUE))
      right <- regmatches(pieces[-1L], regexpr("^\\p{L}+", pieces[-1L], perl = TRUE))
      if (length(left) == k - 1L && length(right) == k - 1L) keep <- written(left, right)
    }
    glue <- ifelse(keep, "-", ifelse(hung, "- ", ""))
    x <- paste0(c(rbind(pieces[-k], glue), pieces[k]), collapse = "")
  }
  if (!grepl("\\p{Lu}[-\u2010\u2011][ \t]*\r?\n[ \t]*\\p{Lu}", x, perl = TRUE)) return(x)
  # A trailing "\n" makes strsplit() keep a final empty line, so pasting the
  # lines back with "\n" gives `x` again exactly.
  lines <- strsplit(paste0(x, "\n"), "\n", fixed = TRUE)[[1]]
  n <- length(lines)
  # A line that ends in a word of two or more capitals and a hyphen, and a line
  # that starts with a word of capitals.
  tail_at <- regexpr("(?<!\\p{L})\\p{Lu}{2,}[-\u2010\u2011][ \t]*\r?$", lines, perl = TRUE)
  head_at <- regexpr("^[ \t]*\\p{Lu}+(?!\\p{L})", lines, perl = TRUE)
  i <- which(tail_at[-n] > 0L & head_at[-1L] > 0L)
  if (!length(i)) return(x)
  before <- gsub("\\P{L}+", "", substr(lines[i], 1L, tail_at[i] - 1L), perl = TRUE)
  before <- substring(before, pmax(1L, nchar(before) - 11L))
  after <- substring(lines[i + 1L], head_at[i + 1L] + attr(head_at, "match.length")[i + 1L])
  after <- substr(gsub("\\P{L}+", "", after, perl = TRUE), 1L, 12L)
  count <- function(s, class) nchar(gsub(sprintf("[^%s]+", class), "", s, perl = TRUE))
  low_b <- count(before, "\\p{Ll}"); low_a <- count(after, "\\p{Ll}")
  capitals <- (low_b <= 1L & count(before, "\\p{Lu}") >= 5L) |
    (low_a <= 1L & count(after, "\\p{Lu}") >= 5L)
  j <- i[capitals | (low_b == 0L & low_a == 0L)]
  if (!length(j)) return(x)
  tail_word <- sub("[-\u2010\u2011][ \t]*\r?$", "",
                   substring(lines[j], tail_at[j], tail_at[j] + attr(tail_at, "match.length")[j] - 1L),
                   perl = TRUE)
  head_word <- trimws(substring(lines[j + 1L], 1L, attr(head_at, "match.length")[j + 1L]))
  keep <- written(tail_word, head_word)
  hung <- !keep & grepl(.gr_hung_hyphen, sub("^[ \t]+", "", lines[j + 1L], perl = TRUE),
                        perl = TRUE)
  lines[j] <- ifelse(keep, sub("[ \t]*\r?$", "", lines[j], perl = TRUE),
                     ifelse(hung, sub("[ \t]*\r?$", " ", lines[j], perl = TRUE),
                            sub("[-\u2010\u2011][ \t]*\r?$", "", lines[j], perl = TRUE)))
  lines[j + 1L] <- sub("^[ \t]+", "", lines[j + 1L], perl = TRUE)
  sep <- rep("\n", n - 1L)
  sep[j] <- ""
  paste0(lines, c(sep, ""), collapse = "")
}

#' What starts the line after a hyphen that was left hanging ("pre-" / "and
#' post-intervention"): a joining word and more text. See rejoin_hyphenated().
#' @noRd
.gr_hung_hyphen <- paste0(
  "^(?i:(?:and|or|nor|versus|vs\\.?|und|oder|et|ou|y|o|e)(?=[ \t]+\\S|[ \t]*\r?\n[ \t]*\\S)",
  "|(?:to|en|bis)(?=[ \t]+[\\p{L}\\p{N}]+[-\u2010\u2011]))")

#' Named cleaning presets.
#' @noRd
.gr_clean_presets <- list(
  none      = character(0),
  minimal   = c("control_chars", "collapse_whitespace"),
  standard  = c("page_numbers", "hyphenation", "control_chars", "ligatures",
                "collapse_whitespace"),
  academic  = c("page_numbers", "captions", "references", "hyphenation",
                "control_chars", "ligatures", "collapse_whitespace"),
  scan      = c("page_numbers", "headers_footers", "hyphenation", "control_chars",
                "ligatures", "collapse_whitespace"),
  # Reproduces the previous release's behaviour, digit-stripping and all, so a
  # old pipeline can be A/B'd against the new one rather than assumed
  # equivalent.
  legacy = c("page_numbers", "captions", "urls", "emails", "references",
                "remove_numbers", "collapse_whitespace")
)

#' @noRd
resolve_clean_steps <- function(clean) {
  if (is.null(clean)) return(.gr_clean_presets$standard)
  if (is.character(clean) && length(clean) == 1L && clean %in% names(.gr_clean_presets)) {
    return(.gr_clean_presets[[clean]])
  }
  if (is.character(clean)) return(clean)
  gr_abort(sprintf("`clean` must be a preset name (%s) or a character vector of cleaner names.",
                   paste(names(.gr_clean_presets), collapse = ", ")))
}
