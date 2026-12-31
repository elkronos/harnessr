# doc-extract-fields.R: a goal expressed as fields rather than as a sentence.
#
# WHY THIS FILE EXISTS
# "Read this paper and tell me about it" is a worse instruction than "extract the
# design, the number randomised, the primary outcome and the effect size", and
# not because the model minds vagueness. The difference is in the OUTPUT: a
# paragraph about one paper cannot be joined to a paragraph about two hundred
# others, and a table can.
#
# So the useful version of "make it goal-driven" is not a fuzzier prompt. It is
# a typed schema: a goal is a set of fields, extraction fills them, and the
# result is a data frame you can sort, count, filter and publish. Everything a
# corpus-scale reading task actually needs (screening, evidence tables,
# synthesis) is built on that shape.
#
# Two things the types buy beyond tidiness. A field that was LOOKED FOR AND NOT
# REPORTED is distinguishable from one the run failed to reach, which is the
# same distinction `is_not_found()` draws for answers and matters just as much
# here: "not reported" is a finding. And each filled field carries the chunk and
# the quoted span it came from, so `gr_verify_evidence()` applies to an
# extraction table exactly as it does to an answer.

.gr_field_types <- c("string", "integer", "number", "boolean", "enum")

#' Describe one field of an extraction schema
#'
#' @param description What to look for, in the words you would use to a research
#'   assistant. This is the whole instruction the model gets for this field, so
#'   "Number of participants randomised, not the number analysed" earns its
#'   length.
#' @param type One of `"string"`, `"integer"`, `"number"`, `"boolean"` or
#'   `"enum"`. An `"integer"` value above `.Machine$integer.max` is kept as a
#'   whole double, so that column is a double whenever one such value is
#'   present. A value that carries more than one number, such as "120 (60 per
#'   arm)", is recorded as missing rather than run together, and so is one
#'   that reads more than one way: a scale word or suffix ("3 million",
#'   "12k", "$1.2 B"), a comma that is neither between groups of three digits nor after
#'   a lone zero ("1,5"; "1,204" and "0,85" are read), a superscript or a
#'   fraction character after the number, a dash between a word and the number
#'   with a space on each side ("change - 45"), a fraction in an
#'   integer field, a bound ("<5", "at least $30"), and a boolean that is not
#'   a plain yes or no ("unclear").
#'   [gr_extract()] counts such a value in `n_unverified` rather than reporting
#'   the field as not reported. Digits of other scripts (Arabic-Indic,
#'   Persian, full-width) and a typeset minus sign are read as they are meant,
#'   and so is a sign before a currency mark ("-$3,400").
#'
#'   A `K`, `M`, `B` or `T` after a number is a scale as often as a unit, with
#'   or without a space, so an answer such as "1.2 B" or "3T" is missing unless
#'   `description` or the quotation shows that the letter is a unit or part of
#'   a name: 3 for "3 T" in a field for a field strength, 5 for "5 M" beside
#'   "5 M NaCl", 40 for "40 B cells". A currency at the number, or a field that
#'   asks for money or a count, overrules a unit. So name the quantity in
#'   `description`, with its unit or currency ("Tower height, in metres",
#'   "Annual budget, in US dollars"): a field that names none has more such
#'   answers missing. The letter is never converted, the words are looked for in
#'   English only.
#' @param values For `type = "enum"`, the permitted values. A declared value
#'   is kept as written, including one such as `"null"` or `"none"` that would
#'   otherwise read as missing.
#' @param scale For a number or integer field, the scale you want the number
#'   in: `"one"` (in full), `"thousand"`, `"million"`, `"billion"` or
#'   `"trillion"`. It is added to the instruction the model gets ("Give the
#'   number in millions."), and [gr_extract()] verifies a value beside
#'   "$1.2B" only at that scale: 1200 for `"million"`, 1.2 for `"billion"`.
#'   `NULL` (default) goes by what `description` or the field's name says
#'   ("Revenue in billions", "(USD bn)", "thousands of members"), and where
#'   that names no scale, or more than one, wants the number in full:
#'   1200000000. No value is converted: one at another scale is kept and is not
#'   verified. Without `scale` the instruction is unchanged, so set `"one"` to
#'   have the model asked for every zero.
#' @return A `gr_field`.
#' @seealso [gr_fields()], [gr_extract()],
#'   `vignette("review")`, section "The protocol"
#' @export
#' @examples
#' gr_field("Number of participants randomised", type = "integer")
#' gr_field("Overall direction of the result", type = "enum",
#'          values = c("positive", "null", "mixed", "negative"))
#' gr_field("Annual revenue, in US dollars", type = "number", scale = "million")
gr_field <- function(description, type = "string", values = NULL, scale = NULL) {
  whole_args()
  type <- tryCatch(match.arg(as_chr1(type), .gr_field_types), error = function(e) {
    gr_abort(sprintf("`type` must be one of %s.",
                     paste0("\"", .gr_field_types, "\"", collapse = ", ")), class = "gr_bad_field")
  })
  if (identical(type, "enum") && !length(values)) {
    gr_abort("A field of type 'enum' needs `values`.", class = "gr_bad_field")
  }
  if (!is_nonblank(description)) {
    gr_abort(paste0("Every field needs a `description`. It is the entire instruction the model ",
                    "gets for that field, so a bare name is not enough."),
             class = "gr_bad_field")
  }
  if (!is.null(scale)) {
    if (!type %in% c("number", "integer")) {
      gr_abort("`scale` is for a field of type 'number' or 'integer'.", class = "gr_bad_field")
    }
    if (!is.character(scale) || length(scale) != 1L || !scale %in% names(.gr_field_scales)) {
      gr_abort(sprintf("`scale` must be one of %s.",
                       paste(dQuote(names(.gr_field_scales), q = FALSE), collapse = ", ")),
               class = "gr_bad_field")
    }
  }
  # Labelled UTF-8, as a message is. Under a non-UTF-8 locale a description or
  # value typed in a script is UTF-8 bytes marked "unknown": the schema then
  # went out with "r<c3><a9>duit" as the permitted value, and a reply that
  # gave the value as declared did not match it and was recorded as unreadable.
  # Without a scale there is no entry for it: a field then has the hash it had
  # before there was one.
  structure(c(list(description = mark_utf8(as_chr1(description)), type = type,
                   values = if (length(values)) {
                     mark_utf8(number_cells(values))
                   }),
              if (!is.null(scale)) list(scale = scale)),
            class = "gr_field")
}

#' as.character(), with a number written the same whatever `options(OutDec)`
#' and `options(scipen)` are: as_chr1() holds both. A date is left to its own
#' method.
#' @noRd
number_cells <- function(v) {
  v <- whole_numbers(v)
  if (!is.double(v) || is.object(v)) return(as.character(v))
  vapply(v, as_chr1, "", default = NA_character_, USE.NAMES = FALSE)
}

#' @export
print.gr_field <- function(x, ...) {
  cat(sprintf("<gr_field %s%s> %s\n", x$type,
              if (length(x$values)) sprintf("(%s)", paste(x$values, collapse = "/")) else
                if (is.null(x$scale)) "" else sprintf(" (scale %s)", x$scale),
              substr(x$description, 1, 90)))
  invisible(x)
}

#' Build an extraction schema
#'
#' Describe a goal as the fields you want filled. Each argument is either a
#' description (a string field) or a [gr_field()].
#'
#' @param ... Named fields. A bare string is shorthand for
#'   `gr_field(string, type = "string")`.
#' @return A `gr_fields` object.
#'
#' @section Naming the fields:
#' The names become column names, so keep them short. The *descriptions* carry
#' the instruction: an ambiguous description produces disagreements that look
#' like model errors.
#'
#' Give every field its own name. It must start with a letter, hold only
#' letters, digits, `.` and `_`, and not end in `__quote`. The extraction table
#' uses these names itself, so you cannot: `document`, `document_id`, `status`,
#' `duplicate_of`, `error`, `n_filled`, `n_unverified`, `conflicts`,
#' `model_picks`, `unknown_fields`, `field`, `chunk_id`, `page`, `section`,
#' `quote`, `verified` and `match`. A name that breaks a rule is an error of
#' class `gr_bad_field`.
#'
#' @seealso [gr_field()], [gr_extract()], [gr_protocol()],
#'   `vignette("review")`, section "Extraction: `resolve`, `agreement_columns`, `require_quote` and `require_sign`"
#' @export
#' @examples
#' fields <- gr_fields(
#'   design  = "The study design, e.g. randomised controlled trial, cohort, case series",
#'   n       = gr_field("Number of participants randomised, not the number analysed",
#'                      type = "integer"),
#'   outcome = gr_field("Direction of the primary result",
#'                      type = "enum", values = c("positive", "null", "mixed")),
#'   funded  = gr_field("Whether industry funding is declared", type = "boolean")
#' )
#' fields
#' names(fields)
gr_fields <- function(...) {
  spec <- list(...)
  if (!length(spec)) gr_abort("`gr_fields()` needs at least one field.", class = "gr_bad_field")
  if (is.null(names(spec)) || any(!nzchar(names(spec)))) {
    gr_abort("Every field must be named; the names become column names.", class = "gr_bad_field")
  }
  if (anyDuplicated(names(spec))) {
    gr_abort(sprintf("Duplicate field name(s): %s.",
                     paste(unique(names(spec)[duplicated(names(spec))]), collapse = ", ")),
             class = "gr_bad_field")
  }
  check_field_names(names(spec))
  out <- lapply(spec, function(f) if (inherits(f, "gr_field")) f else gr_field(f))
  structure(out, class = "gr_fields")
}

# Names the extraction table uses for its own bookkeeping. A field called
# `status` would be silently overwritten by the run status, which is the sort of
# thing you discover after the run rather than before it.
.gr_reserved_fields <- c("document", "document_id", "status", "duplicate_of",
                         "error", "n_filled", "n_unverified", "conflicts", "model_picks",
                         "unknown_fields", "field", "chunk_id", "page", "section", "quote",
                         "verified", "match")

#' Reject a field name before it becomes a broken column.
#'
#' Three separate collisions, all silent if unchecked. A name that is not a
#' syntactic R name comes back from `data.frame()` renamed, so the column the
#' user asked for is not the column they get. A name ending `__quote` collides
#' with the companion span `fields_schema()` adds for every field, and a name the
#' extraction table already uses for bookkeeping is overwritten.
#' @noRd
check_field_names <- function(nms) {
  bad <- nms[!grepl("^[A-Za-z][A-Za-z0-9_.]*$", nms)]
  if (length(bad)) {
    gr_abort(sprintf(paste0("Field name(s) %s cannot be used: a name becomes a JSON key and a ",
                            "column name, so it must start with a letter and contain only ",
                            "letters, digits, '.' and '_'."),
                     paste(sQuote(bad, q = FALSE), collapse = ", ")), class = "gr_bad_field")
  }
  q <- nms[grepl("__quote$", nms)]
  if (length(q)) {
    gr_abort(sprintf(paste0("Field name(s) %s cannot end in '__quote': every field gets a ",
                            "'<name>__quote' companion holding the sentence it came from, and ",
                            "the two would collide."),
                     paste(sQuote(q, q = FALSE), collapse = ", ")), class = "gr_bad_field")
  }
  r <- intersect(nms, .gr_reserved_fields)
  if (length(r)) {
    gr_abort(sprintf(paste0("Field name(s) %s are reserved: the extraction table uses them for ",
                            "%s. Rename the field."),
                     paste(sQuote(r, q = FALSE), collapse = ", "),
                     paste(.gr_reserved_fields, collapse = ", ")), class = "gr_bad_field")
  }
  invisible(nms)
}

#' @export
print.gr_fields <- function(x, ...) {
  cat(sprintf("<gr_fields> %d field(s)\n", length(x)))
  for (nm in names(x)) {
    cat(sprintf("  %-14s %-9s %s\n", nm, x[[nm]]$type, substr(x[[nm]]$description, 1, 60)))
  }
  invisible(x)
}

#' The JSON schema for one extraction pass.
#'
#' Every field is nullable so that a chunk that does not mention the sample
#' size can say so, rather than being pushed into
#' inventing one. Reconciliation then treats null as "this chunk had nothing",
#' which is a different thing from "the document does not report it". The
#' second is only known once every chunk has been asked.
#' @noRd
fields_schema <- function(fields) {
  props <- lapply(fields, function(f) {
    base <- switch(f$type,
                   string  = list(type = c("string", "null")),
                   integer = list(type = c("integer", "null")),
                   number  = list(type = c("number", "null")),
                   boolean = list(type = c("boolean", "null")),
                   enum    = list(type = c("string", "null"), enum = as.list(c(f$values, NA))))
    base$description <- field_instruction(f)
    base
  })
  # A quoted span per field, so a filled value can be checked against the chunk
  # it came from. gr_verify_evidence() gives an answer the same guarantee.
  quotes <- lapply(fields, function(f) list(type = c("string", "null"),
                                            description = "The exact sentence this value came from, copied verbatim, or null."))
  names(quotes) <- paste0(names(fields), "__quote")
  list(type = "object", additionalProperties = FALSE,
       required = as.list(c(names(props), names(quotes))),
       properties = c(props, quotes))
}

#' @noRd
fields_prompt <- function(fields) {
  lines <- vapply(names(fields), function(nm) {
    f <- fields[[nm]]
    sprintf("- %s (%s%s): %s", nm, f$type,
            if (length(f$values)) sprintf("; one of %s", paste(f$values, collapse = ", ")) else "",
            field_instruction(f))
  }, character(1), USE.NAMES = FALSE)
  paste(lines, collapse = "\n")
}

#' @noRd
empty_record <- function(fields) {
  stats::setNames(vector("list", length(fields)), names(fields))
}

#' Words a model writes in place of a value when it has none.
#'
#' "not reported" is not among them because it is never a value, whatever
#' quote comes with it; coerce_field() drops it for every type.
#' @noRd
.gr_placeholder_words <- c("null", "na", "n/a", "none")

#' Ways of saying the document does not report a field, which a model writes
#' where a boolean or a number should be. Not a value, and not a value that
#' could not be read either (see unreadable_value()).
#' @noRd
.gr_unreported_words <- c("not reported", "not stated", "not specified", "not mentioned",
                          "not given", "not provided", "not available", "not applicable")

#' Which cells of a finished table say the study does not report the field: an
#' empty one, "NA", "n/a", or a wording of `.gr_unreported_words`, whatever its
#' case and with or without a full stop or exclamation mark after it (as
#' is_one_of_words() has them). A string field keeps such a wording as
#' its text, and a table made elsewhere may hold any of them. A category the
#' field declares (`values`) is a value, whatever it spells, as it is for
#' coerce_field().
#' @noRd
not_reported_cells <- function(v, values = NULL) {
  words <- paste(c("na", "n/a", .gr_unreported_words), collapse = "|")
  v <- as.character(v)
  silent <- is.na(v) |
    grepl(paste0("^\\s*(?:(?:", words, ")[\\s.!]*)?$"), v, ignore.case = TRUE, perl = TRUE)
  if (length(values)) {
    silent <- silent & !lower_text(trimws(v)) %in% lower_text(trimws(as.character(values)))
  }
  silent
}

#' The words a boolean field reads as TRUE and as FALSE. Anything else is not
#' an answer to a yes-or-no question.
#' @noRd
.gr_true_words <- c("true", "yes", "y", "1")

.gr_false_words <- c("false", "no", "n", "0")

#' Is `v` one string that is one of `words`, whatever its case, the space
#' around it and a full stop or exclamation mark after it ("Not reported.")?
#'
#' Matched without case rather than lower-cased: this runs for every value
#' every chunk gives and again for every stored value a table is built from,
#' and lower_text() reads its whole table of letters on each call. The words
#' are plain ASCII (no pattern characters), which a caseless match treats
#' alike in every locale.
#' @noRd
is_one_of_words <- function(v, words) {
  is.character(v) && length(v) == 1L && !is.na(v) &&
    grepl(paste0("^\\s*(?:", paste(words, collapse = "|"), ")[\\s.!]*$"), v,
          ignore.case = TRUE, perl = TRUE)
}

#' @noRd
is_placeholder_value <- function(v) is_one_of_words(v, .gr_placeholder_words)

#' Coerce one extracted value to the type its field declares.
#'
#' A model asked for an integer will sometimes return "1,204" or "about 1200".
#' Coercing here rather than at the point of use means the table has the type it
#' promises; a value that cannot be coerced becomes NA, and reconcile_fields()
#' reports it as one that could not be read (unreadable_value()) rather than
#' silently poisoning a numeric column with text.
#' @noRd
coerce_field <- function(value, field) {
  # A field sent as [] or {} parses to a zero-length list, and value[[1]] of it
  # threw "subscript out of bounds" after every chunk had been paid for: the
  # whole document failed, with every value its other chunks gave, and failed
  # the same way on every retry. One level deeper ([[]], [{}]) is no value
  # either.
  if (!length(value) || (length(value) == 1L && is.na(value))) return(NULL)
  # An array of different values ([120, 118]) is not one value, and taking its
  # first element reported the field as filled with nothing to say a second
  # value was dropped. A miss, as "120 (60 per arm)" is: see unreadable_value().
  if (several_values(value)) return(NULL)
  v <- value[[1]]
  if (is.list(v) || length(v) != 1L || is.na(v)) return(NULL)
  if (is.character(v) && !nzchar(trimws(v))) return(NULL)
  # A declared enum value is a value, whatever it spells, so membership is
  # decided before any word is read as "missing". The documented schemas use
  # values = c("positive", "null", "mixed"), and the null-word filter running
  # first recorded every null result as not reported. That dropped exactly the
  # studies a synthesis most needs to count. Anything undeclared is still NULL.
  if (identical(field$type, "enum")) {
    s <- as_chr1(v)
    return(if (s %in% field$values) s else NULL)
  }
  if (is_one_of_words(v, "not reported")) return(NULL)
  # For a number or a boolean these words cannot be the value, and a boolean
  # would otherwise read "none" as FALSE. For a string they can be: "None" is
  # the answer for declared conflicts of interest or serious adverse events.
  # Whether a string "None" is that answer or the model's way of saying it
  # found nothing depends on the sentence behind it, which only
  # reconcile_fields() can see, so it decides there.
  if (!identical(field$type, "string") && is_placeholder_value(v)) return(NULL)
  # Above .Machine$integer.max an integer field is stored as a DOUBLE, not
  # thrown away. as.integer(3e9) is NA, so a person-days or population count
  # came out as "not reported" and n_filled dropped to 0. The extraction
  # table said the document was silent about a value it had stated plainly.
  # A fraction is not a whole number, and rounding one invents it: "0,85" is
  # not 1, and "1.204" (a thousand and more, written the European way) is not
  # 1.
  whole <- function(z) if (z != round(z)) NULL else
    if (abs(z) > .Machine$integer.max) z else as.integer(z)
  switch(field$type,
    string  = as_chr1(v),
    # Only the words that answer yes or no. `%in%` against the yes-words alone
    # made every other string a confident FALSE ("unclear", "not stated",
    # and "Yes - Pfizer funded it") with a verbatim quote beside it, so
    # the evidence check passed and an industry-funded trial was counted as
    # unfunded.
    boolean = { if (is.logical(v)) return(v)
                s <- as_chr1(v)
                if (is_one_of_words(s, .gr_true_words)) TRUE
                else if (is_one_of_words(s, .gr_false_words)) FALSE else NULL },
    # Already the right type: take it as it is. Round-tripping a double through
    # as.character() to strip punctuation it does not contain costs precision
    # (as.character(1/3) is fifteen digits), and coercion runs again on values
    # that have already been coerced once.
    integer = { if (is.numeric(v) && is.finite(v)) return(whole(v))
                n <- numeric_token(as_chr1(v))
                if (is.null(n) || !is.finite(n)) NULL else whole(n) },
    number  = { if (is.numeric(v) && is.finite(v)) return(as.numeric(v))
                n <- numeric_token(as_chr1(v), exponent = TRUE)
                if (is.null(n) || !is.finite(n)) NULL else n },
    NULL)
}

#' Is `raw`, which coerce_field() made nothing of, a value the model gave all
#' the same?
#'
#' TRUE for "120 (60 per arm)" in an integer field, "unclear" in a boolean one
#' or an undeclared enum value; FALSE for nothing at all, a placeholder
#' ("null", "N/A") or a way of saying the field is not reported. A field left
#' empty for such a value is not a field the document does not report: the
#' model found something there, and nothing here could read it.
#'
#' TRUE as well for an array or object of different values ([120, 118]): the
#' model gave more than the one value the field holds (several_values()).
#' @noRd
unreadable_value <- function(raw) {
  if (!length(raw)) return(FALSE)
  if (several_values(raw)) return(TRUE)
  v <- raw[[1]]
  if (is.list(v) || length(v) != 1L || is.na(v)) return(FALSE)
  if (!is.character(v)) return(TRUE)
  nzchar(trimws(v)) && !is_one_of_words(v, c(.gr_placeholder_words, .gr_unreported_words))
}

#' Does `value`, one field of a reply, hold more than one distinct value?
#'
#' A JSON array or object where one value was asked for. Missing and blank
#' elements are not values, and the same value given twice ([120, 120]) is
#' one value.
#' @noRd
several_values <- function(value) {
  if (length(value) < 2L && !is.list(value)) return(FALSE)
  flat <- unlist(value, use.names = FALSE)
  if (length(flat) < 2L) return(FALSE)
  flat <- trimws(as.character(flat))
  length(unique(flat[!is.na(flat) & nzchar(flat)])) > 1L
}

#' The one number in a string, or nothing.
#'
#' `gsub("[^0-9.+-]", "", x)` deleted the separators along with the words, so
#' every digit in the value was glued into a single number: "120 (60 per arm)"
#' became 12060, "482 (Table 1)" became 4821, and "1,204 randomised; 1,180
#' analysed" became 12041180. Those are fabricated figures, and they were the
#' worst kind, because the quote they came with was verbatim, so the evidence
#' check passed, `n_unverified` stayed 0, and the audit report certified a
#' number that appears nowhere in the paper.
#'
#' A value carrying more than one number is a value this field did not get.
#' Returning nothing makes it a miss, which is counted and reported. There is no
#' reading of "120 (60 per arm)" under which 12060 is better than a miss.
#'
#' The same holds for a number written in a way that reads two ways, and one
#' that reads one way only once its spelling is folded:
#'
#' * digits of other scripts (Arabic-Indic, Persian, full-width, Devanagari,
#'   Bengali) are read as the digits they are, and a minus sign (U+2212), an
#'   en dash or a full-width hyphen before a number as a minus: "HR" U+2212
#'   "0.2" lost its sign, and the direction of the effect with it;
#' * ".03" is 0.03, as APA style writes it, not 3;
#' * a comma is a thousands separator only between groups of three digits
#'   ("1,204"), and a decimal comma only after a lone zero ("0,85"); any other
#'   ("1,5", "12,50") could be either, and is a miss rather than 15 or 1250;
#' * a number followed by a scale word or suffix ("3 million", "12k", "2.5
#'   bn", "$1.2B", 3 followed by U+4E07) is a miss: 3 is not the value, and which unit
#'   the field wants (millions, or people) is not something this can know. A
#'   letter after a space is one too where it scales money ("$3 T", "5 m
#'   dollars"), and a B always is but in a name ("40 B cells"): see amounts().
#'   gr_extract() has letter_answer() judge the letter first, by the field and
#'   the quotation;
#' * a hyphen or dash joined to a letter, a digit or a combining mark on its
#'   left ("COVID-19", "Week-12", "pre-2010") is a miss: it is as often part of
#'   a name as a minus, and read as a sign it made -19 participants, which the
#'   quote check passed because that check drops signs. A sign after a space, a
#'   bracket or "=" is still a sign ("about -3 points"), and so is a true minus
#'   sign (U+2212) joined to a word, which is never a hyphen. A minus sign
#'   that opens an exponent ("1.2e" U+2212 "3") belongs to its number;
#' * a bound is a miss: "<5", ">100", a number after U+2264, U+2265 or U+00B1,
#'   "at least 30", "up to 12", "more than 5", "5+", "5 or more", "5% or more",
#'   "5 mg or more", "5 or older". 5 is where the value stops, not the value,
#'   and a suppressed small cell ("<5") became a count of 5. An approximation ("about 1,200", "~50") still reads as its
#'   number: it states the value, to the precision the document gives;
#' * "minus" or "negative" before a number is its sign: "minus 5" read as 5;
#' * a currency mark between the number and what comes before it changes
#'   nothing: "-$3,400" and "minus $5" are negative, and "<$5" is a bound. A
#'   dash with a space after it is a minus only where a value can start (at the
#'   beginning, or after a bracket, "=" or ":"). After a word it may only
#'   separate ("Net change - $45"), so that is a miss;
#' * a superscript or a fraction character after the number is part of the
#'   value: 5 and U+00BD is not 5, and 10 with a superscript 3 is not 10. It
#'   may also be a footnote mark, so the value is a miss.
#' @noRd
numeric_token <- function(x, exponent = FALSE) {
  x <- as_chr1(x, "")
  if (grepl("[^\\x01-\\x7f]", x, perl = TRUE, useBytes = TRUE)) {
    if (!identical(Encoding(x), "UTF-8")) x <- to_utf8(x)
    # A true minus sign stands apart from the word before it, so the test for
    # a joined hyphen below does not take it for one once both are "-". One
    # that opens an exponent ("1.2e" U+2212 "3") stays inside its number.
    x <- gsub("(?<=[\\p{L}\\p{N}\\p{M}])(?<![\\p{N}.][eE])\u2212", " \u2212", x, perl = TRUE)
    # A no-break or thin space, which "\\s" does not match, is a space to every
    # test below: before a scale word, and after a sign, a bound or a currency.
    x <- gsub("\\h", " ", x, perl = TRUE)
  }
  x <- fold_number_marks(x)
  # An answer that is an amount of money, or whose letter is a B that is no
  # part of a name: B is no unit, whatever currency follows it.
  a <- amounts(x)
  if (nrow(a) == 1L && (a$scaled || (a$letter == "b" && !a$named))) return(NULL)
  x <- money_scales(x)
  # Every run of digits and the marks that sit inside a number, taken whole,
  # so the grammar below judges the run as written: a pattern that stopped
  # where the grammar did cut "1,5" into a plausible 1 and 5, or glued it into
  # 15.
  pat <- paste0("[-+]?(?:[0-9]|\\.[0-9])[0-9.,]*", if (exponent) "(?:[eE][-+]?[0-9]+)?")
  m <- gregexpr(pat, x, perl = TRUE)[[1]]
  if (m[1] < 0L || length(m) != 1L) return(NULL)
  body <- substr(x, m, m + attr(m, "match.length") - 1L)
  # A hyphen joined to the word before it is not known to be a minus. A word
  # may end in a combining mark (a decomposed accent, a vowel sign).
  if (startsWith(body, "-") && m > 1L &&
      grepl("^[\\p{L}\\p{N}\\p{M}]$", substr(x, m - 1L, m - 1L), perl = TRUE)) return(NULL)
  # A full stop or comma after the number ends the sentence or the clause.
  while (endsWith(body, ".") || endsWith(body, ",")) body <- substr(body, 1L, nchar(body) - 1L)
  end <- m + nchar(body) - 1L
  # The run holds an "e" only as the start of its exponent.
  exp <- ""
  if (exponent && grepl("[eE]", body)) {
    at <- regexpr("[eE]", body)
    exp <- substring(body, at)
    body <- substr(body, 1L, at - 1L)
  }
  sign <- ""
  if (startsWith(body, "-") || startsWith(body, "+")) {
    sign <- substr(body, 1L, 1L)
    body <- substring(body, 2L)
  }
  if (grepl(",", body, fixed = TRUE)) {
    body <- if (grepl("^[1-9][0-9]{0,2}(?:,[0-9]{3})+(?:\\.[0-9]+)?$", body, perl = TRUE)) {
      gsub(",", "", body, fixed = TRUE)
    } else if (grepl("^0,[0-9]+$", body, perl = TRUE)) {
      sub(",", ".", body, fixed = TRUE)
    } else return(NULL)
  } else if (!grepl("^(?:[0-9]+(?:\\.[0-9]+)?|\\.[0-9]+)$", body, perl = TRUE)) {
    return(NULL)
  }
  tail <- substring(x, end + 1L)
  if (scaled_after(tail)) return(NULL)
  if (nzchar(tail) && grepl(.gr_raised_after, tail, perl = TRUE)) return(NULL)
  if (nzchar(tail) && grepl(.gr_bound_after, tail, ignore.case = TRUE, perl = TRUE)) return(NULL)
  if (m > 1L) {
    head <- sub(.gr_currency_before, "", substr(x, 1L, m - 1L), ignore.case = TRUE, perl = TRUE)
    if (!nzchar(sign) && grepl("-\\s*$", head, perl = TRUE)) {
      before <- sub("-\\s*$", "", head, perl = TRUE)
      # Joined to a word, or a spaced dash after one: not known to be a minus.
      if (grepl("[\\p{L}\\p{N}\\p{M}]$", before, perl = TRUE)) return(NULL)
      if (!endsWith(head, "-") && !grepl("(?:^|[(\\[=:])\\s*$", before, perl = TRUE)) return(NULL)
      sign <- "-"
      head <- before
    }
    if (grepl(.gr_minus_word, head, ignore.case = TRUE, perl = TRUE)) {
      # "minus -5" says the sign twice, and which is meant is a guess.
      if (nzchar(sign)) return(NULL)
      sign <- "-"
      head <- sub(.gr_minus_word, "", head, ignore.case = TRUE, perl = TRUE)
    }
    if (grepl(.gr_bound_before, head, ignore.case = TRUE, perl = TRUE)) return(NULL)
  }
  as.numeric(paste0(sign, body, exp))
}

#' What ends the text before a number that is a bound, not a value: a
#' comparison sign ("<", ">=", U+2264, U+2265), plus-or-minus (U+00B1, "+/-")
#' or a comparison word. What opens the text after one: "+" or "or more",
#' also after a percent sign or a currency mark, and "or more" after one word,
#' the unit. And the words before a number that are its minus sign.
#' @noRd
.gr_bound_before <- paste0(
  "(?:[<>\u2264\u2265\u2266\u2267\u2a7d\u2a7e\u00b1]=?|=<|\\+/?|(?<![\\p{L}\\p{M}])",
  "(?:at least|at most|up to|(?:more|fewer|less|greater) than|over|under|above|below))\\s*$")

.gr_bound_after <- local({
  than <- "(?:more|fewer|less|greater|over|under|above|below)"
  any <- "(?:more|fewer|less|greater|over|under|above|below|higher|lower|older|younger)"
  end <- "(?![\\p{L}\\p{M}])"
  paste0("^\\s?\\+|^\\s?[%\\p{Sc}]\\+|",
         "^\\s*(?:or|and) ", than, end, "|",
         # After a unit or a sign, "and" opens a bound only where the text ends
         # there: "30 men and fewer women" is 30 men.
         "^\\s*(?:[%\\p{Sc}]\\s*|[\\p{L}\\p{M}/]+ )?(?:or ", any, end, "|and ", any,
         "\\s*(?:$|[.,;:)]))")
})

#' What says that the letter after a number scales an amount of money, as
#' patterns that amounts() puts together, all read in any case.
#'
#' Codes come in three kinds, by what else they name in a paper. `strong` ones
#' name nothing else. `mid` ones do beside a unit ("At 300 K ILs show", "At 6 m
#' AUD patients"), and `weak` ones do before it as well ("SAR 1.5 T", "COP 5
#' m") or are words ("try", "won"). MAD and PEN, a deviation and a device, are
#' in none. `noun` is what follows an amount, after up to two adjectives known by
#' their endings ("Thai baht", "New Taiwan dollars"), so that no list of
#' countries is needed. Not "real", "mark" or "crown", words of their own.
#' `cell` is what a B or a T names a kind of.
#' @noRd
.gr_money <- local({
  sp <- "\\h*+(?:\\r?\\n\\h*+)?"
  gap <- "[\\s\\h]+"
  adjective <- paste0(
    "(?:(?:\\p{L}{3,}(?:an|ese|ish|ic|i)|thai|czech|swiss|french|US|U\\.S\\.|UK|hong", gap, "kong|",
    "(?:new|south)", gap, "\\p{L}+)", gap, "){0,2}")
  coin <- paste0(
    "dollars?|euros?|sterling(?!", gap, "silver)|yen|yuan|renminbi|rupees?|rupiahs?|francs?|pesos?|reais|",
    "kron(?:er?|or|a|ur)|koruna?s?|roubles?|rubles?|liras?|lire|zlot(?:ys?|ych)|forints?|hryvnias?|shekels?|",
    "dirhams?|dinars?|riyals?|rials?|ringgit|bahts?|taka|naira|cedis?|shillings?|tenge")
  list(
    sp = sp,
    strong = "USD|EUR|JPY|CNY|RMB|NZD|HKD|KRW|TWD|MXN|BRL|ZAR|NOK|DKK|VND|UAH|NGN|KES|CZK|HUF",
    mid = "GBP|AUD|SGD|SEK|THB|IDR|MYR|RUB|ILS",
    weak = paste0("CHF|CAD|INR|PLN|SAR|TRY|COP|AED|CLP|PHP|ARS|RON|BGN|ISK|EGP|PKR|LKR|BDT|GHS|QAR|KWD|",
                  "BHD|OMR|JOD|CNH|kr\\.?|RM|won|rand|dong"),
    coin = coin,
    adjective = adjective,
    noun = paste0(adjective, "(?:", coin, "|pounds?)"),
    number = paste0("(?:[0-9]{1,3}(?:[ '\u2019\u00a0\u2007\u2009\u202f][0-9]{3}(?![0-9]))+(?:[.,][0-9]+)?|",
                    "[0-9][0-9.,]*|\\.[0-9]+)"),
    sign = "(?:US|AU|CA|NZ|HK|SG|NT|MX|A|C|S|R)?\\p{Sc}",
    cell = paste0(
      "(?:cells?|lymphocytes?|lymphoblasts?|blasts?|lineage|vitamins?|lines?|symptoms?|virus|scans?|subunits?|",
      "chains?|domains?|mesons?|readers?|splines?|strains?|alleles?|antigens?|epitopes?|mode|shirts?)",
      "(?![\\p{L}\\p{N}])"))
})

#' The word for each letter, or group of them, that scales an amount, or base
#' pairs ("22 kb").
#' @noRd
.gr_money_scale <- c(
  k = "thousand", m = "million", mn = "million", mln = "million", mm = "million", b = "billion",
  bn = "billion", bln = "billion", bil = "billion", t = "trillion", tn = "trillion", trn = "trillion",
  trln = "trillion", tril = "trillion", kb = "thousand", mb = "million", gb = "billion")

#' The currencies a sign or a bound is read across ("-SGD 45", "<EUR 5"):
#' of the weak codes only those that are seldom a word or an abbreviation.
#' @noRd
.gr_currency_codes <- paste0(.gr_money$strong, "|", .gr_money$mid, "|CHF|CAD|INR|PLN")

#' A currency mark or code that ends the text before a number, and what after a
#' number is part of it: superscripts and fraction characters.
#' @noRd
.gr_currency_before <- paste0(
  "(?<!\\+)(?:(?<![\\p{L}\\p{M}])(?:US|AU|CA|NZ|HK|SG|NT|MX|A|C|S|R)?\\$|\\p{Sc}|(?<![\\p{L}\\p{M}])",
  "(?:", .gr_currency_codes, "|Rs\\.?|Rp\\.?))\\s*$")

#' Every number in `x` that a letter follows which may scale it: "$1.2 B",
#' "2.5T", "3 T", "5 MEUR", "$5-M". The one finder of them for every reader.
#'
#' One row each: where the number ends and the text after the letter starts
#' (`from`, `to`), its `value`, the `letter` in lower case and as written
#' (`token`), whether the letter is a scale (`scaled`), whether it is part of a
#' name, never a scale ("40 B cells", "$20 T-shirts": `named`), and up to 60
#' characters on each side (`before`, `after`).
#'
#' T, K, m and t are units as often as scales, so the evidence they need is
#' stronger than B's or a capital M's: a currency mark, a code that names
#' nothing else or a currency's noun, but not "SAR" or "won" beside them, which
#' "At 3 T SAR was higher" has. "2.5 tn", "3 mln", "3 bln", "3 trn" and "3
#' trln" need no currency, though not in capitals: "45 TN" counts true negatives
#' and "5 MLN" lymph nodes.
#'
#' A space may be a no-break or a thin one, as typeset text has it, or a run
#' with one line break at most, as the text of a PDF has. Positions in long
#' text are slow to find, so it is read in windows that overlap.
#' @noRd
amounts <- function(x) {
  if (is.na(x) || !grepl(.gr_amount_likely, x, perl = TRUE)) return(amounts_in(""))
  x <- to_utf8(x)
  cp <- utf8ToInt(x)
  n <- length(cp)
  if (n <= 3000L) return(amounts_in(x))
  size <- 2000L
  do.call(rbind, lapply(seq.int(1L, n, by = size), function(at) {
    first <- max(1L, at - 100L)
    a <- amounts_in(intToUtf8(cp[first:min(n, at + size + 99L)]))
    a$from <- a$from + first - 1L
    a$to <- a$to + first - 1L
    a[a$from >= at & a$from < at + size, ]
  }))
}

#' A digit and, past spaces, bold marks or a hyphen, a letter that may scale
#' it: what amounts() asks first, since most text has none.
#' @noRd
.gr_amount_likely <- "[0-9](?:\\*\\*|\\))?[\\s\\h]*+[-\u2010\u2011]?[kKmMbBtTG]"

#' amounts() for one window of text.
#' @noRd
amounts_in <- function(x) {
  p <- .gr_money
  sp <- p$sp
  code <- paste0(p$strong, "|", p$mid)
  end <- "(?![\\p{L}\\p{N}])"
  # The letters alone, or glued to a code ("5 MEUR"): in capitals for those that
  # may end a unit ("300 msek"). Not past a full stop ("It cost $5. T cells").
  pattern <- paste0(
    "(?<![0-9.,])(", p$number, ")(?<![.,])(?:\\*\\*|\\))?", sp, "[-\u2010\u2011]?(",
    "(?:(?i:mm|[mb]ln|trl?n|bil|tril|[mbt]n)|[kMG]b|[kKmMbBtT])", end, "|(?:[kK]|[mMbBtT][nN]?)(?=(?:(?i:",
    p$strong, ")|", p$mid, ")", end, "))")
  m <- gregexpr(pattern, x, perl = TRUE)[[1L]]
  if (m[1L] < 0L) {
    return(data.frame(from = integer(0), to = integer(0), value = numeric(0), letter = character(0),
                      token = character(0), scaled = logical(0), named = logical(0), before = character(0),
                      after = character(0)))
  }
  start <- attr(m, "capture.start")
  size <- attr(m, "capture.length")
  number <- substring(x, start[, 1L], start[, 1L] + size[, 1L] - 1L)
  as_written <- substring(x, start[, 2L], start[, 2L] + size[, 2L] - 1L)
  letter <- tolower(as_written)
  from <- as.integer(start[, 1L] + size[, 1L])
  to <- as.integer(start[, 2L] + size[, 2L])
  before <- substring(x, pmax(1L, m - 60L), m - 1L)
  after <- substring(x, to, to + 60L)
  glued <- from == start[, 2L]
  between <- substring(x, from, start[, 2L] - 1L)
  hyphen <- grepl("[-\u2010\u2011]$", between, perl = TRUE)
  # "$(18.7)M" is one amount; "a fee ($5) M Smith" is not.
  apart <- startsWith(between, ")") & !endsWith(before, "(")

  # Between a currency and the number: bold marks, a sign, "~" and the first
  # end of a range ("$3 to 4 m", "$50 K to 100 K").
  up_to <- paste0("[*_(]*", sp, "[-+~\u2212\u2248]?", sp, "(?:", p$number, sp, "(?:[kmbt]n?\\b)?", sp,
                  "(?:[-\u2013]|to\\b)", sp, ")?[*_(]*$")
  comes_before <- function(what) {
    grepl(paste0("(?i)(?<![\\p{L}\\p{M}])(?:", what, ")", up_to), before, perl = TRUE)
  }
  comes_after <- function(what) {
    grepl(paste0("(?i)^", sp, "(?:[-\u2010\u2011]?(?:", what, ")", end, "|\\((?:", what, ")\\))"), after,
          perl = TRUE)
  }
  marked <- grepl(paste0("(?i)\\p{Sc}(?:US|AU|CA|NZ|HK|SG|A|C|S)?", up_to), before, perl = TRUE) |
    comes_before(paste0(code, "|Rs\\.?|Rp\\.?"))
  strong <- marked | comes_after(paste0(p$strong, "|", p$noun)) |
    grepl(paste0("(?i)^", sp, "(?:", p$sign, "(?!", sp, "[0-9])|\\(", p$sign, "\\))"), after, perl = TRUE)

  # A code that names something else too. Beside a letter that is a unit too
  # it needs more: the end of the clause.
  unit <- as_written %in% c("T", "t", "K", "k", "m") | letter == "mm"
  closed <- "[\\s\\h]*(?:[.,;:)]|$)"
  ends_with <- function(what) grepl(paste0("(?i)^[\\s\\h(-]*(?:", what, ")", closed), after, perl = TRUE)
  joined <- grepl("^\\p{L}", after, perl = TRUE)
  mid <- comes_after(p$mid) & (!unit | joined | ends_with(p$mid))
  weak <- (comes_before(p$weak) | comes_after(paste0(p$adjective, "(?:", p$weak, ")"))) & !unit |
    ends_with("won") | grepl("(?i)^[\\s\\h]*(?:south[\\s\\h]+)?korean[\\s\\h]+won\\b", after, perl = TRUE)

  # "128 B-scans", "40 B cells", "$20 T-shirts": the letter is part of a name.
  # "$1.2 B cell therapy market" is an amount: the mark stands before it.
  hyphened <- !glued & grepl("^[-\u2010\u2011][\\p{L}\\p{N}]", after, perl = TRUE) &
    !comes_after(paste0(code, "|", p$weak, "|", p$noun))
  named <- (hyphened & !(marked & letter == "b")) |
    (!marked & letter %in% c("b", "t") & grepl(paste0("(?i)^[\\s\\h]*", p$cell), after, perl = TRUE))
  own <- (as_written == "tn" & !glued) |
    (letter %in% c("mln", "bln", "trn", "trln") & as_written != toupper(as_written))
  scaled <- (strong | mid | weak | own) & !named

  # As numeric_token() reads it: "1,200" is 1200, and "1.20" is 1.2.
  value <- gsub("[ '\u2019\u00a0\u2007\u2009\u202f]", "", number, perl = TRUE)
  grouped <- grepl("^[1-9][0-9]{0,2}(?:,[0-9]{3})+(?:\\.[0-9]+)?$", value, perl = TRUE)
  value[grouped] <- gsub(",", "", value[grouped], fixed = TRUE)
  value <- suppressWarnings(as.numeric(sub(",", ".", value, fixed = TRUE)))
  # "5 TEUR" is five thousand euros, the T of the German "tausend".
  letter[letter == "t" & joined] <- "k"
  out <- data.frame(from = from, to = to, value = value, letter = letter, token = as_written, scaled = scaled,
                    named = named, before = before, after = after)
  # After a hyphen a letter means nothing without a currency ("3-T", "5-m").
  out[(!hyphen | scaled) & !apart, ]
}

#' `x` with the letters that scale an amount of money written out: "$1.2 B" as
#' "$1.2 billion", "$2.5T" as "$2.5 trillion", "1.2 m EUR" as "1.2 million EUR",
#' and "$5-million" as "$5 million". The one reading of them for every reader of
#' figures; amounts() decides which are scales.
#' "1.2b" and "2.5tn" with no currency are left, and are read with "k" and "bn".
#' @noRd
money_scales <- function(x) {
  odd <- !is.na(x) & !validUTF8(x)
  if (any(odd)) x[odd] <- to_utf8(x[odd])
  for (i in which(!is.na(x) & grepl(.gr_amount_likely, x, perl = TRUE))) {
    s <- gsub("(?i)(?<=[0-9])[-\u2010\u2011](?=(?:thousand|million|billion|trillion)s?(?!\\p{L}))", " ", x[i],
              perl = TRUE)
    a <- amounts(s)
    a <- a[a$scaled, ]
    x[i] <- write_scales(s, a)
  }
  x
}

#' `s` with the letter of each row of its amounts() written out as its word.
#' @noRd
write_scales <- function(s, a) {
  if (!nrow(a)) return(s)
  cp <- utf8ToInt(to_utf8(s))
  from <- c(1L, a$to)
  to <- c(a$from - 1L, length(cp))
  kept <- vapply(seq_along(from), function(k) {
    if (to[k] < from[k]) "" else intToUtf8(cp[from[k]:to[k]])
  }, character(1))
  # "3 MEUR" is "3 million EUR".
  gap <- ifelse(grepl("^\\p{L}", kept[-1L], perl = TRUE), " ", "")
  shut <- ifelse(cp[a$from] == 41L, ")", "")
  paste0(kept, c(paste0(shut, " ", .gr_money_scale[a$letter], gap), ""), collapse = "")
}

#' A field's name, as words, and its description.
#' @noRd
field_words <- function(name, field) {
  s <- gsub("(?<=[a-z])(?=[A-Z])", " ", as_chr1(name, ""), perl = TRUE)
  paste(gsub("[_.]", " ", s, perl = TRUE), as_chr1(field$description, ""))
}

#' Does a field ask for an amount of money, by its name or its description?
#'
#' Then a letter after a number in its answer is a scale and no unit, which
#' the sentence itself often cannot say ("Debt was 1.2 T"). A currency settles
#' it ("Cost of the 3 tesla scanner in US dollars"); a word such as "cost" or
#' "loan" does unless a unit is asked for too ("Duration of the loan in
#' months"). A field this does not know is judged by the text alone.
#' @noRd
money_field <- function(name, field) {
  s <- field_words(name, field)
  has <- function(what, any_case = TRUE) {
    grepl(paste0(if (any_case) "(?i)", "(?<!\\p{L})(?:", what, ")(?!\\p{L})"), s, perl = TRUE)
  }
  if (grepl("\\p{Sc}", s, perl = TRUE) || has("usd|eur|gbp") || has(.gr_money$coin) ||
      has(paste0(.gr_money$strong, "|", .gr_money$mid), any_case = FALSE)) return(TRUE)
  has(paste0(
    "revenues?|costs?|prices?|budgets?|incomes?|sales|fund(?:s|ing)?|expenditures?|spend(?:ing)?|expenses?|debts?|",
    "profits?|turnover|earnings|salar(?:y|ies)|wages?|gdp|loans?|payments?|valuation|assets|liabilities|cash|",
    "grants?|investments?|fees?|tax(?:es)?|market\\s+cap(?:itali[sz]ation)?|donations?|subsid(?:y|ies)|savings|",
    "dividends?|rents?|exports|imports|money|monetary|currency|",
    "amount\\s+(?:paid|awarded|invested|raised|spent|owed)")) &&
    !has(paste0(
      "met(?:re|er)s?|tesla|kelvin|molar(?:ity)?|tonnes?|field\\s+strength|magnet(?:ic)?|temperature|distance|",
      "concentration|height|length|width|depth|duration|follow[- ]?up|time[- ]*points?|in\\s+(?:months|minutes)"))
}

.gr_raised_after <-
  "^\\s*[\u00b2\u00b3\u00b9\u2070-\u207f\u00bc-\u00be\u2150-\u215e\u2189]"

.gr_minus_word <- "(?<![\\p{L}\\p{M}])(?:minus|negative)\\s*$"

#' Does `tail`, the text straight after a number, open with a scale word or
#' suffix: "million", "k", "bn", "Mio.", U+4E07 and the like?
#'
#' A space before a word and before "bn" and "mn", and none before "k", "m",
#' "b" and "tn", which after a space may be a unit ("2.5 K" of potassium, "1.2
#' m" of height), as digit_numbers() reads them. Those that are none
#' money_scales() has written out. The caller makes a no-break or thin space
#' an ordinary one first.
#' @noRd
scaled_after <- function(tail) {
  # Every scale word read here starts with one of these letters, and the one
  # pattern test is cheap where the full one is not: this runs for every
  # number every chunk gives.
  if (!nzchar(tail) ||
      !grepl("^\\s*[hHtTmMbBlLcCkK\u5343\u4e07\u842c\u4ebf\u5104]", tail, perl = TRUE)) {
    return(FALSE)
  }
  tail <- substr(tail, 1L, 24L)
  # Accents folded as the scale words are spelled ("millon" for the Spanish
  # word with its accent), and only where a Latin word follows: fold_numerals()
  # is the slow part, and no word of another script is a scale word here.
  if (grepl("[^\\x01-\\x7f]", tail, perl = TRUE, useBytes = TRUE) &&
      grepl("^\\s*\\p{Latin}", tail, perl = TRUE)) {
    tail <- fold_numerals(tail)
  }
  grepl(scale_pattern(), tail, ignore.case = TRUE, perl = TRUE)
}

#' The pattern scaled_after() matches, built once: .gr_foreign_scale is
#' defined in a file collated after this one.
#' @noRd
scale_pattern <- function() {
  if (is.null(.gr_scale_cache$pattern)) {
    words <- c("hundreds?", "thousands?", "millions?", "billions?", "trillions?", "lakhs?",
               "crores?", names(.gr_foreign_scale))
    .gr_scale_cache$pattern <- paste0(
      "^\\s*(?:", paste(words, collapse = "|"), ")(?![a-z])|^(?:[kmb]|tn)(?![a-z])|",
      "^\\s*(?:bn|mn)(?![a-z])|^\\s*[\u5343\u4e07\u842c\u4ebf\u5104]")
  }
  .gr_scale_cache$pattern
}

#' @noRd
.gr_scale_cache <- new.env(parent = emptyenv())

#' Digits of other scripts as ASCII, and the marks a typeset number carries
#' in place of ASCII ones folded to them: full-width and Arabic decimal and
#' thousands separators, and a minus sign (U+2212), a hyphen, figure or en
#' dash or a full-width or small hyphen-minus to "-". The one map of digits,
#' shared with fold_numerals().
#' @noRd
fold_number_marks <- function(x) {
  if (!grepl("[^\\x01-\\x7f]", x, perl = TRUE, useBytes = TRUE)) return(x)
  if (!identical(Encoding(x), "UTF-8")) x <- to_utf8(x)
  x <- fold_decimal_digits(x)
  gsub("[\u2010\u2011\u2012\u2013\u2212\ufe63\uff0d]", "-", x, perl = TRUE)
}

#' Fold decimal digits without changing dashes, which may mark ranges.
#' @noRd
fold_decimal_digits <- function(x) {
  if (!grepl("[^\\x01-\\x7f]", x, perl = TRUE, useBytes = TRUE)) return(x)
  x <- chartr(.gr_digit_fold$from, .gr_digit_fold$to, to_utf8(x))
  # A direction mark may separate a minus from right-to-left digits.
  x <- gsub("[\u061c\u200e\u200f]+(?=\\h*\\p{Nd})", "", x, perl = TRUE)
  # Unicode decimal digits come in ordered sets of ten. Adjacent sets
  # (such as the mathematical digits) start again at zero.
  m <- gregexpr("(?![0-9])\\p{Nd}", x, perl = TRUE)
  if (m[[1L]][1L] < 0L) return(x)
  digits <- regmatches(x, m)[[1L]]
  keys <- unique(digits)
  mapped <- vapply(keys, function(d) {
    cp <- utf8ToInt(d)
    start <- cp
    while (grepl("\\p{Nd}", intToUtf8(start - 1L), perl = TRUE)) start <- start - 1L
    as.character((cp - start) %% 10L)
  }, character(1), USE.NAMES = FALSE)
  regmatches(x, m) <- list(mapped[match(digits, keys)])
  x
}

#' Full-width, Arabic-Indic (both), Devanagari and Bengali digits, then the
#' full-width and Arabic decimal and thousands separators and percent sign,
#' and what each is in ASCII.
#' @noRd
.gr_digit_fold <- list(
  from = intToUtf8(c(0xFF10:0xFF19, 0x0660:0x0669, 0x06F0:0x06F9, 0x0966:0x096F,
                     0x09E6:0x09EF, 0xFF0E, 0xFF0C, 0x066B, 0x066C, 0xFF05, 0x066A, 0xFF0B)),
  to = paste0(strrep("0123456789", 5L), ".,.,%%+"))

#' A sample-size column read the way [numeric_token()] reads a value.
#'
#' A stored `n` is whatever the extraction put there, and that is often
#' "900 participants" rather than 900. as.numeric() makes that NA, and a weight
#' built on it then treats a large study as an unreported one.
#'
#' Vectorised, and deliberately as strict as numeric_token(): a cell holding two
#' numbers is a cell this column did not get, not an invitation to guess which
#' one is the sample size.
#' @noRd
n_column <- function(x) {
  if (is.numeric(x)) return(as.numeric(x))
  vapply(as.character(x), function(v) {
    if (is.na(v) || !nzchar(trimws(v))) return(NA_real_)
    t <- numeric_token(v)
    if (is.null(t) || !length(t) || !is.finite(t[1])) NA_real_ else as.numeric(t[1])
  }, numeric(1), USE.NAMES = FALSE)
}
