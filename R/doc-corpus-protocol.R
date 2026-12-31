# doc-corpus-protocol.R: what a review is looking for, written down before it
# starts.
#
# WHY THIS FILE EXISTS
# `gr_fields()` says what to collect. A review needs three more things said out
# loud, and needs them said BEFORE any document is read:
#
#   * which documents count (inclusion and exclusion criteria)
#   * what to collect from the ones that do (the schema)
#   * what the write-up has to cover (the outline)
#
# Not because a model cannot infer them, but because a criterion invented while
# reading is a criterion fitted to what was found. That is the difference between
# a review and a summary of whatever turned up, and it is why every reporting
# standard for evidence synthesis asks for the protocol to be registered in
# advance. A protocol object makes the three fixed, inspectable and shareable:
# it can be written to a file, diffed, and cited alongside the results.
#
# THESE TEMPLATES ARE STARTING POINTS, NOT STANDARDS. `gr_protocols()` ships
# three because a blank page is the wrong place to begin, not because the
# package is qualified to write your criteria. Every field of a built-in is meant
# to be edited.

#' Write down what a review is looking for
#'
#' A protocol fixes three decisions before you start reading:
#' which documents count, what to collect from them, and what the write-up has to
#' cover. Pass one to [gr_extract()] in place of a schema.
#'
#' @param name A short name. Becomes the registry key if you register it.
#' @param question The review question, in one sentence. Required. It has a
#'   default only so that leaving it out gives harnessr's explanation in place
#'   of R's "argument is missing".
#' @param include,exclude Criteria, one per element, each a statement a document
#'   either meets or does not. Write them so that a careful reader with no
#'   knowledge of your field could apply them: "reports a randomised comparison"
#'   is checkable, "is high quality" is not.
#' @param fields A [gr_fields()] schema: what to extract from an included
#'   document.
#' @param outline The write-up, as a named character vector: names are section
#'   headings, values say what that section has to cover. A heading with a
#'   blank value is its own description, as an unnamed heading is.
#' @param recipe The reading pipeline to default to, as in [gr_extract()].
#' @param description One line, for [gr_protocols()].
#' @param search A [gr_search()]: how the search was run. Optional, and kept
#'   with the criteria so that a saved protocol states what was searched as
#'   well as what was eligible.
#' @return A `gr_protocol`.
#'
#' @section Inclusion and exclusion stay apart:
#' `include` and `exclude` are separate, and both are kept, because a document
#' can meet an inclusion criterion and still be excluded, and a review has to
#' be able to say which. Collapsing them into one list of "criteria" loses the
#' reason, which is the part anyone auditing the review will ask for.
#'
#' @seealso [gr_protocols()] for the built-ins, [gr_register_protocol()],
#'   [gr_protocol_save()], [gr_extract()], [gr_fields()],
#'   `vignette("review")`, section "The protocol"
#' @export
#' @examples
#' p <- gr_protocol(
#'   "statins-primary",
#'   question = "Do statins reduce cardiovascular events in primary prevention?",
#'   include = c("Reports a randomised comparison",
#'               "Participants have no prior cardiovascular event",
#'               "Reports at least one cardiovascular outcome"),
#'   exclude = c("Secondary prevention only", "Not a primary research report"),
#'   fields = gr_fields(
#'     n = gr_field("Number randomised", type = "integer"),
#'     drug = "The statin studied, and the dose"
#'   ),
#'   outline = c(
#'     "Included studies" = "How many, of what design, over what period",
#'     "Findings" = "Effect on each outcome, with the range across studies"
#'   )
#' )
#' p
gr_protocol <- function(name, question = NULL, include = NULL, exclude = NULL,
                        fields = NULL, outline = NULL, recipe = "research",
                        description = "", search = NULL) {
  whole_args()
  if (!is_nonblank(name)) gr_abort("A protocol needs a `name`.", class = "gr_bad_protocol")
  if (!is_nonblank(question)) {
    gr_abort(paste0("A protocol needs a `question`. It is what the criteria and the schema are ",
                    "for, and a review whose question is implicit is one whose question moved."),
             class = "gr_bad_protocol")
  }
  if (!is.null(fields) && !inherits(fields, "gr_fields")) {
    fields <- if (is.list(fields)) do.call(gr_fields, fields) else
      gr_abort("`fields` must come from gr_fields().", class = "gr_bad_protocol")
  }
  if (!is.null(search) && !inherits(search, "gr_search")) {
    gr_abort("`search` must come from gr_search().", class = "gr_bad_protocol")
  }
  p <- list(
    name = as_chr1(name),
    question = as_chr1(question),
    include = criteria_vector(include, "include"),
    exclude = criteria_vector(exclude, "exclude"),
    fields = fields,
    outline = outline_vector(outline, protocol = TRUE),
    recipe = recipe,
    description = as_chr1(description)
  )
  # Only when there is one, so a protocol without a search is the same object
  # it always was.
  if (!is.null(search)) p$search <- search
  structure(p, class = "gr_protocol")
}

#' @export
print.gr_protocol <- function(x, ...) {
  cat(sprintf("<gr_protocol '%s'>\n", x$name))
  cat(sprintf("  question : %s\n", x$question))
  show <- function(label, v) {
    if (!length(v)) return(invisible(NULL))
    cat(sprintf("  %-9s: %s\n", label, v[[1]]))
    for (s in v[-1]) cat(sprintf("  %-9s  %s\n", "", s))
  }
  show("include", x$include)
  show("exclude", x$exclude)
  if (!is.null(x$fields)) {
    cat(sprintf("  fields   : %s\n", paste(names(x$fields), collapse = ", ")))
  }
  if (length(x$outline)) {
    cat(sprintf("  outline  : %s\n", paste(names(x$outline), collapse = " / ")))
  }
  if (inherits(x$search, "gr_search")) {
    cat(sprintf("  search   : %s\n", paste(names(x$search$databases), collapse = ", ")))
  }
  cat(sprintf("  recipe   : %s\n", as_chr1(x$recipe, "research")))
  invisible(x)
}

#' Register a protocol
#'
#' @param name Registry key.
#' @param protocol A [gr_protocol()].
#' @return The name, invisibly.
#' @seealso [gr_protocols()], [gr_protocol()],
#'   `vignette("review")`, section "The protocol"
#' @export
#' @examples
#' p <- gr_protocol("mine", question = "What did each report conclude?",
#'                  fields = gr_fields(conclusion = "The report's own conclusion"))
#' gr_register_protocol("mine", p)
#' gr_protocols("mine")$question
gr_register_protocol <- function(name, protocol) {
  if (!inherits(protocol, "gr_protocol")) {
    gr_abort("`protocol` must come from gr_protocol().", class = "gr_bad_protocol")
  }
  protocol$name <- as_chr1(name)
  registry_set("protocols", name, protocol, state = gr_state)
}

#' Protocols that ship with the package, and any you have registered
#'
#' Four starting points. They are templates: harnessr supplies the shape of a
#' protocol, and you supply the criteria. Edit every field of a built-in before
#' you use it.
#'
#' \describe{
#'   \item{`bibliography`}{Who wrote it, what it is called, where it appeared.
#'     No screening (everything is included), so it is the cheapest way to
#'     turn a folder into a reference list you can check.}
#'   \item{`evidence_table`}{One row per study: design, population, comparison,
#'     outcome, effect. No synthesis outline; the table is the output.}
#'   \item{`claims`}{The same ground as `evidence_table`, coded so studies can be
#'     compared mechanically rather than only read: `design` and `finding` are
#'     enums, each paired with the paper's own wording or figures so the coding
#'     can be checked. `finding` is relative to *your* question, so replace it
#'     before you use the template.}
#'   \item{`systematic_review`}{Criteria, a schema and a write-up outline, in
#'     the shape a report following a standard like PRISMA expects. You fill
#'     it in.}
#' }
#'
#' @param name A protocol name, or omit to list them all.
#' @return With `name`, a [gr_protocol()]. Without, a data frame of `name`,
#'   `question`, `description`, `version` and `contract`; the last two are
#'   `NA` for a protocol registered with [gr_register_protocol()] and filled
#'   for one registered with [hr_register()].
#' @seealso [gr_protocol()], [gr_register_protocol()], [gr_extract()],
#'   `vignette("review")`, section "The protocol"
#' @export
#' @examples
#' gr_protocols()
#' gr_protocols("bibliography")$fields
gr_protocols <- function(name = NULL) {
  if (is.null(name)) {
    return(with_contract(registry_table("protocols", c("question", "description"),
                                        state = gr_state), registry_get("protocol")))
  }
  p <- registry_get("protocol", name, "protocols")
  # The protocol itself, without what hr_register() kept with it.
  p$version <- NULL
  p$contract <- NULL
  p
}

#' Save a protocol to a file, and read one back
#'
#' Write a protocol down before the reading starts, share it with whoever
#' checks the work, and cite it with the results. `gr_protocol_save()` writes
#' it as JSON, which is exact and needs no extra package.
#'
#' The round trip is lossless for everything a protocol *is*, the search
#' included when one was given to [gr_protocol()]. `recipe` is the one thing it
#' may not be: a `gr_recipe` object is written as its name, because a file that
#' pinned every clean and segmentation setting would pin them, unannounced,
#' for a reader on a different version. Two outline sections with one heading cannot
#' both be keys of the file's outline, so the second is written as
#' "Findings.1", with a warning; give each section its own heading. Anything
#' else attached to the object (`p$notes <- ...`) is not written, and saving
#' warns that it is not.
#'
#' The file is UTF-8 whatever the session's encoding, and is read as UTF-8.
#' A criterion with an accent or a symbol in it (the greater-than-or-equal
#' sign of "aged 18 or over") therefore survives a C locale or a Windows
#' session in a single-byte code page: in the file, in the criteria sent to
#' the screening model and in the audit report. If the decoded file contains
#' a NUL character, `gr_protocol_read()` stops with `gr_bad_protocol` because
#' cutting a line short could lose a criterion. It stops the same way on a key
#' a protocol does not have, such as "exclusion" for "exclude".
#'
#' @param protocol A [gr_protocol()].
#' @param path File path. `gr_protocol_save()` replaces a file already there
#'   without asking, so give each version of a protocol its own file.
#'   `gr_protocol_read()` also accepts a JSON string.
#' @return `gr_protocol_save()` returns `path` invisibly;
#'   `gr_protocol_read()` returns a `gr_protocol`.
#' @seealso [gr_protocol()], [gr_protocols()],
#'   `vignette("review")`, section "The protocol"
#' @export
#' @examples
#' p <- gr_protocols("bibliography")
#' f <- tempfile(fileext = ".json")
#' gr_protocol_save(p, f)
#' identical(gr_protocol_read(f)$question, p$question)
gr_protocol_save <- function(protocol, path) {
  if (!inherits(protocol, "gr_protocol")) {
    gr_abort("`protocol` must come from gr_protocol().", class = "gr_bad_protocol")
  }
  known <- .gr_protocol_keys
  extra <- setdiff(names(protocol)[!vapply(protocol, is.null, logical(1))], known)
  if (length(extra)) {
    gr_warn(sprintf("%s %s not part of a protocol and %s not saved. Only %s are written.",
                    paste(sprintf("'%s'", extra), collapse = ", "),
                    if (length(extra) > 1L) "are" else "is", if (length(extra) > 1L) "were" else "was",
                    paste(known, collapse = ", ")), class = "gr_protocol_unsaved")
  }
  dup <- unique(names(protocol$outline)[duplicated(names(protocol$outline))])
  if (length(dup)) {
    gr_warn(sprintf(paste0("The outline has %s more than once. A file's outline cannot hold ",
                           "one heading twice, so the copies are saved as %s."),
                    paste(sprintf("'%s'", dup), collapse = ", "),
                    paste(sprintf("'%s.1'", dup), collapse = ", ")), class = "gr_duplicate_heading")
  }
  write_utf8_lines(as.character(as_json(utf8_deep(protocol_as_list(protocol)), pretty = TRUE)), path)
  invisible(path)
}

#' @rdname gr_protocol_save
#' @export
gr_protocol_read <- function(path) {
  from_file <- length(path) == 1L && !grepl("[{}]", path) && file.exists(path)
  txt <- if (from_file) {
    # Read as UTF-8, which is what gr_protocol_save() writes. A file written
    # by an older version in a single-byte code page is transcoded rather
    # than read as mojibake.
    paste(to_utf8(read_import_lines(path, "gr_bad_protocol")), collapse = "\n")
  } else {
    mark_utf8(as_chr1(path))
  }
  txt <- sub("^\ufeff", "", txt)                               # a byte-order mark
  # A file's text is only parsed: fromJSON() would follow an address in it.
  read <- if (from_file) jsonlite::parse_json else jsonlite::fromJSON
  raw <- tryCatch(read(txt, simplifyVector = FALSE),
                  error = function(e) NULL)
  if (!is.list(raw)) {
    gr_abort("Could not read a protocol from that path or string: it is not JSON.",
             class = "gr_bad_protocol")
  }
  check_protocol_keys(names(raw), .gr_protocol_keys, "The protocol")
  fields <- raw[["fields", exact = TRUE]]
  for (i in seq_along(fields)) {
    check_protocol_keys(names(fields[[i]]), .gr_protocol_field_keys,
                        sprintf("Field '%s' of the protocol", as_chr1(names(fields)[i], i)))
  }
  search <- raw[["search", exact = TRUE]]
  if (is.list(search)) {
    check_protocol_keys(names(search), .gr_protocol_search_keys, "The search of the protocol")
    for (d in search[["databases", exact = TRUE]]) {
      check_protocol_keys(names(d), .gr_protocol_database_keys, "A database of the protocol's search")
    }
  }
  as_protocol(raw)
}

# --- internals -------------------------------------------------------------

# What gr_protocol_save() writes, for a protocol and for the parts of one.
.gr_protocol_keys <- c("name", "question", "description", "include", "exclude", "fields",
                       "outline", "recipe", "search")
.gr_protocol_field_keys <- c("description", "type", "values", "scale")
.gr_protocol_search_keys <- c("databases", "limits", "registration", "other", "notes")
.gr_protocol_database_keys <- c("source", "query", "date")

#' Stop on a key a protocol does not have. Passed over, "exclusion" for
#' "exclude" screened a corpus without its exclusion criteria. "$schema" is
#' for the editor the file was written in.
#' @noRd
check_protocol_keys <- function(keys, known, what) {
  bad <- setdiff(keys, c(known, "$schema"))
  if (length(bad)) {
    gr_abort(sprintf("%s has %s, which is not read. The keys are %s.", what,
                     paste(sprintf("'%s'", bad), collapse = ", "), paste(known, collapse = ", ")),
             class = "gr_bad_protocol")
  }
}

#' @noRd
criteria_vector <- function(x, what) {
  if (is.null(x) || !length(x)) return(character(0))
  v <- vapply(x, as_chr1, character(1), USE.NAMES = FALSE)
  v <- trimws(v)
  v <- v[nzchar(v)]
  if (!length(v)) return(character(0))
  unname(v)
}

#' The outline, as headings pointing at what each heading must cover.
#'
#' A bare character vector is accepted and each element becomes its own heading
#' with itself as the brief, because "Methods", "Findings", "Limitations" is a
#' perfectly good outline and demanding names for it is bureaucracy.
#'
#' A heading is how a section is told apart, in a saved protocol and in the
#' claims gr_outline() assigns to each, and `protocol = TRUE` (a protocol being
#' built) says when one is used twice. It also keeps a heading given a blank
#' brief, with the heading as its brief: the section was dropped with nothing
#' said. gr_synthesise() drops such a heading, as its help says.
#' @noRd
outline_vector <- function(x, protocol = FALSE) {
  if (is.null(x) || !length(x)) return(character(0))
  v <- vapply(x, as_chr1, character(1), USE.NAMES = FALSE)
  nms <- names(x)
  if (is.null(nms)) nms <- rep("", length(v))
  nms[!nzchar(trimws(nms))] <- v[!nzchar(trimws(nms))]
  if (protocol) v[!nzchar(trimws(v))] <- nms[!nzchar(trimws(v))]
  keep <- nzchar(trimws(v))
  out <- stats::setNames(unname(v[keep]), nms[keep])
  dup <- unique(names(out)[duplicated(names(out))])
  if (protocol && length(dup)) {
    gr_warn(sprintf(paste0("The outline has %s more than once. Sections are told apart by ",
                           "heading, so give each its own."),
                    paste(sprintf("'%s'", dup), collapse = ", ")), class = "gr_duplicate_heading")
  }
  out
}

#' Every string in a nested list, and every name, labelled UTF-8.
#'
#' jsonlite reads an unlabelled string as native, and in a C locale that turns
#' the UTF-8 bytes of a typed criterion into "<c3><a9>" text.
#' @noRd
utf8_deep <- function(x) {
  nm <- names(x)
  x <- if (is.list(x)) lapply(x, utf8_deep) else if (is.character(x)) mark_utf8(x) else x
  if (!is.null(nm)) names(x) <- mark_utf8(nm)
  x
}

#' A protocol as a plain list, for JSON.
#'
#' `gr_fields` is a list of `gr_field` objects, and a class attribute does not
#' survive JSON. Written out field by field so the file says what it means.
#' @noRd
protocol_as_list <- function(p) {
  out <- list(
    name = p$name,
    question = p$question,
    description = p$description,
    include = as.list(p$include),
    exclude = as.list(p$exclude),
    fields = if (is.null(p$fields)) NULL else lapply(p$fields, function(f) {
      out <- list(description = f$description, type = f$type)
      if (length(f$values)) out$values <- as.list(f$values)
      out$scale <- f$scale
      out
    }),
    # A `gr_recipe` is written as its NAME. Pinning every clean and segmentation
    # setting into a shared file would silently pin them for whoever reads it,
    # on whatever version they have. A protocol says what to look for, not how
    # this machine happened to chunk.
    outline = as.list(p$outline),
    recipe = if (inherits(p$recipe, "gr_recipe")) p$recipe$name else as_chr1(p$recipe, "research")
  )
  s <- p$search
  if (inherits(s, "gr_search")) {
    # One entry per database, not an object keyed by name: two searches of one
    # database on two dates are two entries, and a key cannot repeat.
    out$search <- list(
      databases = lapply(seq_along(s$databases), function(i) list(
        source = names(s$databases)[i], query = unname(s$databases[i]), date = s$dates[i])),
      limits = as.list(s$limits), registration = s$registration,
      other = as.list(s$other), notes = s$notes)
  }
  out
}

#' A gr_search back from the list protocol_as_list() wrote.
#' @noRd
search_from_list <- function(s) {
  if (!is.list(s)) {
    gr_abort("The search of the protocol must be an object, as gr_protocol_save() writes it.",
             class = "gr_bad_protocol")
  }
  chr <- function(v) vapply(v, function(e) if (is.null(e)) NA_character_ else as_chr1(e, NA_character_),
                            character(1), USE.NAMES = FALSE)
  db <- s$databases %||% list()
  for (i in seq_along(db)) {
    if (!is.list(db[[i]])) {
      gr_abort(sprintf(paste0("Database %d of the protocol's search must be an object with ",
                              "'source', 'query' and 'date'."), i), class = "gr_bad_protocol")
    }
  }
  dates <- chr(lapply(db, `[[`, "date"))
  lim <- chr(s$limits)
  gr_search(databases = stats::setNames(chr(lapply(db, `[[`, "query")), chr(lapply(db, `[[`, "source"))),
            dates = if (all(is.na(dates))) NULL else dates,
            limits = if (!length(lim) || all(is.na(lim))) NULL else lim,
            registration = if (is.null(s$registration)) NA_character_ else as_chr1(s$registration),
            other = chr(s$other), notes = if (is.null(s$notes)) NULL else as_chr1(s$notes))
}

#' @noRd
as_protocol <- function(x) {
  if (inherits(x, "gr_protocol")) return(x)
  if (!is.list(x)) gr_abort("Expected a gr_protocol or a named list.", class = "gr_bad_protocol")
  flat <- function(v) if (is.null(v)) NULL else vapply(v, as_chr1, character(1))
  fields <- if (!length(x$fields)) NULL else {
    do.call(gr_fields, lapply(stats::setNames(seq_along(x$fields), names(x$fields)), function(i) {
      f <- x$fields[[i]]
      # A bare string is a description, as gr_fields() takes it.
      if (is.character(f) && length(f) == 1L) return(gr_field(f))
      if (!is.list(f)) {
        gr_abort(sprintf(paste0("Field '%s' of the protocol must be a description, or an object ",
                                "with 'description', 'type', 'values' and 'scale'."),
                         as_chr1(names(x$fields)[i], i)), class = "gr_bad_protocol")
      }
      gr_field(as_chr1(f$description), type = as_chr1(f$type, "string"),
               values = if (length(f$values)) unlist(f$values, use.names = FALSE) else NULL,
               scale = f$scale)
    }))
  }
  outline <- if (!length(x$outline)) NULL else {
    stats::setNames(vapply(x$outline, as_chr1, character(1), USE.NAMES = FALSE),
                    names(x$outline))
  }
  gr_protocol(name = as_chr1(x$name, "protocol"), question = as_chr1(x$question),
              include = flat(x$include), exclude = flat(x$exclude),
              fields = fields, outline = outline,
              recipe = as_chr1(x$recipe, "research"),
              description = as_chr1(x$description),
              search = if (inherits(x$search, "gr_search")) x$search
                       else if (length(x$search)) search_from_list(x$search))
}

#' @noRd
# Anchored, and on the whole word. A template's placeholders all BEGIN with
# "REPLACE" ("REPLACE THIS with your review question", "REPLACE: the
# population the review is about"), while a real protocol that happens to
# contain the string has it somewhere in the middle, as the name of a trial.
# Anchoring is the difference between catching an unedited template and
# refusing a review of the REPLACE trial.
.gr_protocol_placeholder <- "^REPLACE\\b"

#' Refuse a template that was never edited.
#'
#' `systematic_review` and `claims` ship with "REPLACE THIS with your review
#' question" as their question, because a protocol whose question is implicit is
#' one whose question moved and there is no honest default. Nothing checked, so a
#' run could screen a whole corpus against the criterion "REPLACE: the population
#' the review is about", spending the entire budget to produce a table framed by
#' an instruction to supply the framing.
#'
#' It matters most for `claims`, whose `finding` values are defined relative to
#' the question. With the placeholder still in place, "supports" and "contradicts"
#' mean nothing, and they are exactly what the claims layer reads to decide that
#' two studies disagree.
#' @noRd
check_protocol_edited <- function(protocol, what = "run it") {
  if (!inherits(protocol, "gr_protocol")) return(invisible(protocol))
  parts <- list(question = as_chr1(protocol$question),
                include = as.character(protocol$include %||% character(0)),
                exclude = as.character(protocol$exclude %||% character(0)))
  hit <- names(parts)[vapply(parts, function(v)
    any(grepl(.gr_protocol_placeholder, v)), logical(1))]
  if (!length(hit)) return(invisible(protocol))
  gr_abort(sprintf(paste0("Protocol '%s' is still a template: its %s %s with 'REPLACE'. Edit ",
                          "it before you %s. A review framed by an instruction to supply the ",
                          "framing costs exactly as much as a real one."),
                   as_chr1(protocol$name, "?"), paste(hit, collapse = " and "),
                   if (length(hit) > 1L) "start" else "starts", what),
           class = "gr_protocol_unedited")
}

register_builtin_protocols <- function() {
  gr_register_protocol("bibliography", gr_protocol(
    "bibliography",
    question = "What is each of these documents, and who wrote it?",
    description = "Turn a folder into a checkable reference list. No screening.",
    fields = gr_fields(
      title   = "The document's own title, exactly as it is printed on it",
      authors = "The authors, in the order they are listed, as printed",
      year    = gr_field("Year of publication", type = "integer"),
      venue   = "The journal, publisher, conference or issuing body",
      doi     = "The DOI or other permanent identifier, if one is printed"
    ),
    recipe = "research"))

  gr_register_protocol("evidence_table", gr_protocol(
    "evidence_table",
    question = "What did each study do, to whom, and what did it find?",
    description = "One row per study. The table is the output; there is no write-up.",
    include = c("Reports original empirical research",
                "Reports at least one quantitative result"),
    exclude = c("Commentary, editorial or letter with no original data",
                "Protocol or registration only, with no results"),
    fields = gr_fields(
      design     = "The study design, in the paper's own words",
      population = "Who was studied: who they were, where, and how many",
      n          = gr_field("Number of participants analysed", type = "integer"),
      comparison = "What was compared with what, or NA if there is no comparison",
      outcome    = "The primary outcome, as the paper defines it",
      effect     = "The primary result, with its interval, as reported",
      direction  = gr_field("Direction of the primary result",
                            type = "enum",
                            values = c("favours intervention", "favours control",
                                       "no difference", "unclear"))
    ),
    recipe = "research"))

  # The one template shaped for a MACHINE to relate rather than a person to
  # read, and the difference is entirely where the enums are. `evidence_table`
  # records the design "in the paper's own words", which is right for a table
  # somebody reads and wrong for one that gets crosstabbed: "RCT", "randomised
  # trial" and "randomized controlled trial" become three designs, so a gap
  # analysis reports a design as absent while three of them sit in the table.
  # Every coded field here is paired with the paper's own wording, so the coding
  # can be CHECKED rather than trusted. The evidence quotes make the same
  # bargain for the values.
  gr_register_protocol("claims", gr_protocol(
    "claims",
    question = "REPLACE THIS with your review question, in one sentence.",
    description = paste0("Coded where studies must be compared, verbatim where they must be ",
                         "quoted. The input a claims-level synthesis needs."),
    include = c("Reports original empirical research bearing on the question",
                "REPLACE: the population, exposure or setting the question is about"),
    exclude = c("Commentary, editorial or letter with no original data",
                "Protocol or registration only, with no results"),
    fields = gr_fields(
      design = gr_field(
        paste0("The study design. Choose the closest value below; the paper's own wording goes ",
               "in `design_note` rather than being forced in here."),
        type = "enum",
        values = c("randomised trial", "non-randomised trial", "cohort", "case-control",
                   "cross-sectional", "case study or series", "qualitative",
                   "modelling or simulation", "secondary analysis of existing data",
                   "review or synthesis", "other")),
      design_note = paste0("The design in the paper's own words, so the coded value above can ",
                           "be checked against what the paper actually says"),
      population = "Who was studied: who they were, how many, where, and in what setting",
      n = gr_field("Number of participants or units analysed", type = "integer"),
      measure = paste0("How the main construct was MEASURED: the instrument, scale, operational ",
                       "definition or cut-off used. Not what was found with it."),
      finding = gr_field(
        paste0("What this study's primary result says about the REVIEW'S question -- not about ",
               "the study's own hypothesis, which may be a different question."),
        type = "enum",
        values = c("supports", "contradicts", "mixed", "no clear finding", "not applicable")),
      effect = paste0("The primary result with its interval or test statistic, exactly as ",
                      "reported. Do not convert it into another metric."),
      limitation = paste0("The main limitation the AUTHORS state, in their own words -- not a ",
                          "limitation you can see and they do not mention.")
    ),
    # Claims-shaped, not topic-shaped: these four headings are what a claims
    # table can actually support. gr_outline() will replace them with sections
    # derived from the claims themselves once it exists.
    outline = c(
      "What has been studied" =
        "Which populations, designs and measures this literature covers, and which it does not",
      "What it finds" =
        "The claims the evidence supports, each with the studies standing behind it",
      "Where it disagrees" =
        "The contradictions, and what distinguishes the studies on each side of them",
      "What is missing" =
        "The questions this body of work cannot answer, and why it cannot"
    ),
    recipe = "research"))

  gr_register_protocol("systematic_review", gr_protocol(
    "systematic_review",
    question = "REPLACE THIS with your review question, in one sentence.",
    description = "A template in the shape a PRISMA-style report expects. Edit every field.",
    include = c("REPLACE: the population the review is about",
                "REPLACE: the intervention or exposure",
                "REPLACE: the comparison, if the question has one",
                "REPLACE: the outcomes that make a study relevant",
                "REPLACE: the study designs that count"),
    exclude = c("Not a primary research report",
                "REPLACE: any population, setting or design ruled out in advance"),
    fields = gr_fields(
      design      = "The study design, in the paper's own words",
      setting     = "Country and setting",
      population  = "Who was studied, and how many",
      n           = gr_field("Number of participants analysed", type = "integer"),
      intervention = "What was done, to whom, for how long",
      comparison  = "What it was compared with",
      outcome     = "The primary outcome, as the paper defines it",
      effect      = "The primary result, with its interval, as reported",
      funding     = "Who funded the study, as declared",
      # Not `conflicts`: the extraction table uses that name for the fields a
      # document disagreed with itself about, and check_field_names() refuses
      # it. That is how this template found out.
      coi         = "Declared conflicts of interest"
    ),
    outline = c(
      "Included studies" =
        "How many studies, of what designs, from where, over what period",
      "Participants" =
        "Who was studied across the included studies, and how they differ",
      "Findings" =
        "The effect on each outcome, with the range across studies and where they disagree",
      "Certainty" =
        "What limits confidence: study limitations, inconsistency, imprecision",
      "Conclusions" =
        "What the body of evidence supports, and what it does not"
    ),
    recipe = "research"))
  invisible(NULL)
}
