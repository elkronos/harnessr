# doc-bench-qa.R: a reference of questions about documents, and the scorer
# that judges a gr_answer against it.
#
# Answers are free text, so an exact match would score "Revenue was 45.2
# million dollars" wrong against "45.2 million". The scorer instead asks
# whether the answer contains an accepted string, after folding the ways the
# same figure is written. A question the document cannot answer is right only
# when the reader said so, and only when nothing stopped the run from
# looking.

#' A reference of questions about documents
#'
#' Builds an [hr_reference()] whose items are questions about documents, for
#' benchmarking reading recipes with [gr_arm()] and scoring them with
#' [gr_scorer_answer()].
#'
#' Each item's payload, what an arm is given, is a list of `question` and
#' `document`. Its label is the list of acceptable answers, any one of
#' which an answer must contain to be right. An unanswerable item, one the
#' document does not answer, is labelled `"NOT_IN_DOCUMENT"`: the reader is
#' right when it says the document does not hold the answer. Only the label
#' marks an item unanswerable, so an arm cannot read it from the payload. An answer given
#' as `"NOT_IN_DOCUMENT"` marks its item unanswerable too. An item that is
#' neither unanswerable nor given an answer has no label, and every run on it
#' is scored `NA`.
#'
#' Items are clustered by document by default, since questions about one
#' document share its errors: a document given as a path or address is its
#' own cluster name, and text or chunks are named by a hash of their content.
#'
#' @param questions The questions, a character vector. Its names, when every
#'   question has one, are the item ids; otherwise the ids are `q1`, `q2`,
#'   and so on, zero-padded to a common width so they sort in order (`q01`
#'   to `q10` for ten questions).
#' @param documents The document each question is about: a character vector
#'   of file paths, web addresses or text (one per question, or one for all),
#'   or a list whose elements may also be chunks from [gr_segment()].
#' @param answers The acceptable answers, one element per question: a
#'   character vector with one answer each, or a list whose elements are
#'   character vectors of alternatives. `NA` or an empty element for a
#'   question with no answer (an unanswerable one, or one not yet labelled).
#'   Numbers are taken as text.
#' @param split The split of each item, one per item or one for all; see
#'   [hr_reference()]. When `split` is not given, every item goes in `"dev"`.
#' @param cluster The cluster of each item, one per item or one for all. By
#'   default, the document.
#' @param unanswerable Which questions the document does not answer: `NULL`
#'   for none, a logical vector (one per question, or one for all), item ids,
#'   or positions.
#' @return An [hr_reference()].
#' @seealso [gr_arm()], [gr_scorer_answer()], [hr_benchmark()],
#'   `vignette("evaluate")`, section "References and splits"
#' @family harness
#' @export
#' @examples
#' ref <- gr_qa_reference(
#'   questions = c(revenue = "What was revenue in 2024?",
#'                 units = "How many units did Sheffield produce?",
#'                 ceo = "Who is the chief executive?"),
#'   documents = gr_example(),
#'   answers = list(c("45.2 million", "45,200,000"), "12,400", NA),
#'   unanswerable = "ceo", split = "test")
#' ref
#' ref$labels$ceo
gr_qa_reference <- function(questions, documents, answers, split, cluster = documents,
                            unanswerable = NULL) {
  whole_args()
  if (!is.character(questions) || !length(questions) || anyNA(questions) ||
      any(!nzchar(trimws(questions)))) {
    gr_abort("`questions` must be a character vector of non-blank questions.",
             class = "hr_bad_reference")
  }
  n <- length(questions)
  ids <- names(questions)
  if (is.null(ids) || anyNA(ids) || any(!nzchar(trimws(ids)))) {
    ids <- sprintf("q%0*d", nchar(as.character(n)), seq_len(n))
  }
  questions <- unname(to_utf8(questions))

  docs <- qa_documents(documents, n)
  if (missing(cluster)) {
    cluster <- vapply(docs, document_cluster, character(1))
  }
  labels <- qa_answers(answers, n)
  absent <- qa_unanswerable(unanswerable, n, ids)
  for (i in seq_len(n)) {
    given <- labels[[i]]
    sentinel <- vapply(given, is_not_found, logical(1))
    if (any(sentinel) && !all(sentinel)) {
      gr_abort(sprintf(paste0("Item '%s' gives both NOT_IN_DOCUMENT and an answer; an item is ",
                              "either answerable or not."), ids[i]), class = "hr_bad_reference")
    }
    if (length(given) && all(sentinel)) absent[i] <- TRUE
    if (absent[i] && length(given) && !all(sentinel)) {
      gr_abort(sprintf("Item '%s' is marked unanswerable but has answers: %s.", ids[i],
                       paste(sprintf("'%s'", given), collapse = ", ")),
               class = "hr_bad_reference")
    }
    labels[[i]] <- if (absent[i]) .NOT_FOUND else if (length(given)) given else NA_character_
  }
  # The payload is what the arm sees, so it holds no part of the label:
  # whether an item is unanswerable is in its label alone.
  items <- lapply(seq_len(n), function(i) {
    list(question = questions[[i]], document = docs[[i]])
  })
  names(items) <- ids
  args <- list(items = items, labels = labels, cluster = cluster)
  if (!missing(split)) args$split <- split
  do.call(hr_reference, args)
}

#' The documents of a QA reference, one per question.
#' @noRd
qa_documents <- function(documents, n) {
  if (inherits(documents, "gr_chunks")) documents <- list(documents)
  if (is.character(documents)) documents <- as.list(documents)
  ok <- is.list(documents) && !is.data.frame(documents) && length(documents) %in% c(1L, n)
  if (ok) {
    ok <- all(vapply(documents, function(d) {
      inherits(d, "gr_chunks") || is_nonblank(d)
    }, logical(1)))
  }
  if (!ok) {
    gr_abort(sprintf(paste0("`documents` must give each of the %d question(s) a document (a path, ",
                            "address, text or chunks from gr_segment()), or one for all."), n),
             class = "hr_bad_reference")
  }
  if (length(documents) == 1L) documents <- rep(documents, n)
  unname(documents)
}

#' The default cluster of a document: a path or address names itself, and
#' text or chunks are named by their content, so the same document is the
#' same cluster however it was passed.
#' @noRd
document_cluster <- function(d) {
  if (is.character(d) && !grepl("\n", d, fixed = TRUE) && nchar(d, type = "bytes") <= 256L &&
      (is_url(d) || file.exists(d))) {
    return(d)
  }
  content <- if (inherits(d, "gr_chunks")) d$chunks$text else d
  paste0("doc-", substr(gr_hash(enc2utf8(mark_utf8(as.character(content)))), 1, 12))
}

#' The acceptable answers, as a list with a character vector per question
#' (empty when it has none).
#' @noRd
qa_answers <- function(answers, n) {
  if (missing(answers) || is.null(answers) || is.data.frame(answers) ||
      !(is.atomic(answers) || is.list(answers)) || length(answers) != n) {
    gr_abort(sprintf(paste0("`answers` must give each of the %d question(s) its acceptable ",
                            "answers: a vector, or a list of alternatives, with NA for none."), n),
             class = "hr_bad_reference")
  }
  lapply(as.list(whole_numbers(answers)), function(a) {
    a <- qa_answer_text(a)
    a <- unname(a[!is.na(a)])
    to_utf8(a[nzchar(trimws(a))])
  })
}

#' Format each numeric answer separately so its alternatives do not change
#' its decimal places. Keep missing values for the caller's validation.
#' @noRd
qa_answer_text <- function(a) {
  if (is.null(a)) return(character(0))
  if (is.list(a)) return(unlist(lapply(a, qa_answer_text), use.names = FALSE))
  if (!is.atomic(a)) {
    gr_abort("Each element of `answers` must be text, numbers or NA.",
             class = "hr_bad_reference")
  }
  a <- whole_numbers(a)
  if (!is.numeric(a)) return(as.character(a))
  vapply(a, function(v) {
    if (is.na(v)) NA_character_
    else format(v, scientific = FALSE, trim = TRUE, digits = 15, decimal.mark = ".")
  }, character(1), USE.NAMES = FALSE)
}

#' Which questions are unanswerable, as one logical per question.
#' @noRd
qa_unanswerable <- function(unanswerable, n, ids) {
  if (is.null(unanswerable)) return(rep(FALSE, n))
  unanswerable <- whole_numbers(unanswerable)
  if (is.logical(unanswerable) && !anyNA(unanswerable) && length(unanswerable) %in% c(1L, n)) {
    return(rep_len(unanswerable, n))
  }
  if (is.character(unanswerable) && !anyNA(unanswerable) && all(unanswerable %in% ids)) {
    return(ids %in% unanswerable)
  }
  if (is.numeric(unanswerable) && !anyNA(unanswerable) && all(unanswerable == round(unanswerable)) &&
      all(unanswerable >= 1 & unanswerable <= n)) {
    return(seq_len(n) %in% unanswerable)
  }
  gr_abort(paste0("`unanswerable` must be NULL, a logical per question (or one for all), ",
                  "item ids or positions."), class = "hr_bad_reference")
}

#' Score a reading recipe's answer against acceptable answers
#'
#' An [hr_scorer()] for the [gr_answer]s that [gr_arm()] returns, against a
#' reference from [gr_qa_reference()]. An answer is right when its text
#' contains any of the item's acceptable answers, after both are folded the
#' same way: lower case, runs of white space as one space, curly apostrophes
#' and quotation marks as straight ones, and thousands
#' separators dropped between digits, so `"1,204"`, `"1 204"` (with a
#' no-break or thin space) and `"1204"` are the same. A number in a label is
#' written in plain digits, so the label `100000` accepts `"100,000"`. A
#' number is matched whole: `"45.2"` is not found in `"145.2"` or `"45.25"`,
#' and `"12"` is not found in `".12"` (the decimal 0.12), in
#' `"-12"` or in `"-$12"`, which the label `-12` matches. A unit written
#' against a number does not hide it (`"45.2m"` and `"5mg"` contain `"45.2"` and
#' `"5"`), and a hyphen between two numbers is a range, not a minus sign
#' (`"12-15"` contains `"15"`). A number matches by its value however its
#' decimals are written (`"0.6"` matches `".6"` and `"0.600"`), except that
#' three digits after a point following a whole part above 0 are left as
#' written: `"5.000"` is five thousand in many locales.
#' An exponent is part of its number (`"1"` does not match `"1e+05"`, and
#' `"5"` does not match `"5 x 10^3"`).
#' On an unanswerable
#' item, labelled `"NOT_IN_DOCUMENT"`, the answer is right when
#' [is_not_found()] says it reports the document does not hold the answer.
#'
#' An answer that is not right gets the first of these failure kinds that
#' applies:
#' \describe{
#'   \item{`"parse_failure"`}{There is no answer text: the output is not one
#'     value, or is a list with no `answer` or `text` of one value, or that
#'     value is `NA` or blank. A number, a factor or a logical is read as
#'     text, as it is in a label.}
#'   \item{`"budget_stop"`}{The answer is `partial` and notes that a limit
#'     stopped it: the spending limit (`cost_cap_reached`), the call limit
#'     (`call_cap_reached`), or another limit that refused a request
#'     (`limit_refused`).}
#'   \item{`"refusal"`}{A model refused a request of the run: a step of the
#'     answer's trace finished with reason `"refusal"` or `"content_filter"`,
#'     or the output is a refused [gr_result].}
#'   \item{`"error"`}{The reader reported a failed outcome, or, on an
#'     unanswerable item, it found nothing and some of its requests failed.}
#'   \item{`"not_in_document"`}{An answer was expected and the reader said
#'     the document does not hold one.}
#'   \item{`"wrong"`}{Anything else, an answer to an unanswerable question
#'     included.}
#' }
#' An output that carries its own `failure_kind` keeps it, and a failed
#' [gr_result] is an `"error"`, as with [hr_scorer_exact()]. A stopped or
#' refused run that still found an acceptable answer is right. A not-found
#' answer from a run that was stopped or refused is that stop on an
#' unanswerable item as well: a reader that ran out of budget did not look.
#' The same holds when requests of the read failed, as when 3 of 10 chunks came
#' back with an error: the answer may stand in what was not read, so "not
#' found" is not right. The answer's `outcome` is still `"not_found"`. In an
#' ensemble, one member that lost no request and found nothing is enough.
#' A failed plan in `preview`, search step in `iterative` or embeddings request
#' does not count: the reader went on to read without it. A failed scoring
#' request in `rerank` does.
#'
#' The `outcome` is the answer's folded text.
#'
#' @return An [hr_scorer()] named `"answer_contains"`.
#' @seealso [gr_qa_reference()], [gr_arm()], [hr_benchmark()], [hr_scorer()],
#'   `vignette("evaluate")`, section "Arms and scorers"
#' @family harness
#' @export
#' @examples
#' s <- gr_scorer_answer()
#' item <- list(question = "How many units?", document = gr_example())
#' s$fn(item, "Sheffield produced 12,400 units.", "12400")$correct
#' s$fn(item, "NOT_IN_DOCUMENT", "12400")$failure_kind
#' s$fn(item, "NOT_IN_DOCUMENT", "NOT_IN_DOCUMENT")$correct
gr_scorer_answer <- function() {
  hr_scorer(score_answer, name = "answer_contains")
}

#' The body of gr_scorer_answer().
#' @noRd
score_answer <- function(item, output, label) {
  fail <- function(kind, seen = NA_character_) {
    list(correct = FALSE, outcome = seen, failure_kind = kind)
  }
  # A refused reply is a refusal, not an error, before the generic check.
  if (inherits(output, "gr_result") && !isTRUE(output$ok) &&
      is_refusal_reason(output$finish_reason)) {
    return(fail("refusal"))
  }
  given <- output_failure(output)
  if (!is.na(given)) return(fail(given))
  text <- output_text(output)
  if (is.na(text) || !nzchar(trimws(text))) return(fail("parse_failure"))
  seen <- fold_answer(text)

  accepted <- label_text(qa_answer_text(label))
  accepted <- accepted[!is.na(accepted) & nzchar(trimws(accepted))]
  sentinel <- vapply(accepted, is_not_found, logical(1))
  # Only the label says an item is unanswerable: the item is what the arm is
  # given, and must not tell it.
  absent_ok <- any(sentinel)
  wanted <- unique(fold_answer(accepted[!sentinel]))
  if (!absent_ok && !length(wanted)) {
    return(list(correct = NA, outcome = seen, failure_kind = NA_character_))
  }
  stop <- answer_stop(output)
  found <- !is_not_found(text)
  # Matched without the citation markers: the id in "[chunk 3]" is not an
  # answer, nor is the page or section a marker carries.
  body <- fold_answer(strip_cite_markers(text))
  if (found && any(vapply(wanted, contains_answer, logical(1), text = body))) {
    return(list(correct = TRUE, outcome = seen, failure_kind = NA_character_))
  }
  if (!found && absent_ok && is.na(stop)) {
    if (read_with_failures(output)) return(fail("error", seen))
    return(list(correct = TRUE, outcome = seen, failure_kind = NA_character_))
  }
  if (!is.na(stop)) return(fail(stop, seen))
  fail(if (!found && length(wanted)) "not_in_document" else "wrong", seen)
}

#' TRUE when requests of the read behind `output` failed, so part of the
#' document was not looked at. From the reader's notes, as failed_note() counts
#' them; an ensemble names the members that lost no request, and one is enough.
#' @noRd
read_with_failures <- function(output) {
  notes <- if (is.list(output)) as.list(output[["notes", exact = TRUE]])
  if (length(notes[["clean_members", exact = TRUE]])) return(FALSE)
  !is.null(failed_note(list(notes = notes)))
}

#' The text without its citation markers, "[chunk 3]" and "[study 1, 2]"
#' with any page or section they carry, each replaced by a space.
#' @noRd
strip_cite_markers <- function(text) {
  for (word in c("chunk", "study")) {
    text <- gsub(cite_grammar(word)$marker, " ", text, perl = TRUE, ignore.case = TRUE)
  }
  text
}

#' Fold an answer for matching: lower case, white space runs as one space,
#' thousands separators between digits dropped, and a typeset minus sign
#' written as "-".
#'
#' A comma, no-break space, narrow no-break space or thin space is a
#' separator when a digit comes before it and exactly three digits after, so
#' "1,204,000" folds to "1204000" while "2023,2024" and "1,2" stay as they
#' are. A plain space is left alone: "in 2023 1 204 cases" would otherwise
#' join two numbers.
#'
#' A minus sign (U+2212) and a small or full-width hyphen-minus fold to "-",
#' as fold_number_marks() does for extraction. So does a hyphen, figure dash
#' or en dash right before a digit: after a digit it joins a range, as "-"
#' does, and elsewhere it is a sign.
#' A minus sign and a space before a number is a sign where nothing can be
#' subtracted from: at the start of a one-line reply, after an opening bracket,
#' a comparison sign or a colon, and after a word such as "was" or "by".
#' Elsewhere ("5 \u2212 12", "Arm A \u2212 12 patients") it stays apart.
#'
#' Curly apostrophes and quotation marks fold to the straight ones.
#' @noRd
fold_answer <- function(x) {
  x <- enc2utf8(mark_utf8(as.character(x)))
  # Written as escapes, so the pattern is UTF-8 text and PCRE matches it by
  # character whatever the session's encoding.
  seps <- "\u00a0\u202f\u2009"
  x <- gsub(paste0("(?<=[0-9])[,", seps, "](?=[0-9]{3}(?![0-9]))"), "", x, perl = TRUE)
  # A minus sign set apart from its number, before white space is folded so a
  # list that uses it as a bullet can be told from a reply that starts with it.
  gap <- paste0("\u2212[ ", seps, "]+(?=[0-9])")
  x <- gsub(paste0("^\\s*", gap, "(?![\\s\\S]*\\n)"), "\u2212", x, perl = TRUE)
  x <- gsub(paste0("(?i)(", .gr_before_sign, "[ ", seps, "]*)", gap), "\\1\u2212", x, perl = TRUE)
  x <- gsub(paste0("[\\s", seps, "]+"), " ", x, perl = TRUE)
  x <- gsub("[\u2018\u2019]", "'", x, perl = TRUE)
  x <- gsub("[\u201c\u201d]", "\"", x, perl = TRUE)
  x <- gsub("[\u2212\ufe63\uff0d]|[\u2010\u2011\u2012\u2013](?=[0-9])", "-", x, perl = TRUE)
  lower_text(trimws(x))
}

#' What a sign may follow with nothing there to subtract from: an opening
#' bracket, a comparison sign or a colon, and a word such as "was" or "by".
#' @noRd
.gr_before_sign <- paste0("(?:[(\\[{<>=~:\u2264\u2265\u2248]|",
                          "\\b(?:is|was|are|were|be|of|by|to|from|at|than|about))")

#' Folded text with a number's sign and its multiplication sign in one form.
#'
#' A sign before a currency mark or code moves to the number ("-$12" as
#' "$-12"), so it is seen as the sign it is. After a letter, a digit, "%" or
#' another currency mark the hyphen joins a range or a word ("$10-$12",
#' "pre-$12") and stays, as it does after another hyphen (a dash typed as "--")
#' and in "+/-$12". The word in "minus $12" is that sign at the start of
#' the text or after what .gr_before_sign matches; elsewhere it may subtract.
#'
#' A multiplication sign (U+00D7) before a power of ten is written "x".
#' @noRd
number_forms <- function(x) {
  mark <- paste0("((?:(?:us|au|ca|nz|hk|[acsr])?\\$|\\p{Sc}|",
                 "(?:usd|eur|gbp|jpy|cny|inr|chf|cad|aud|nzd|sek|nok|dkk)))",
                 " ?(?=[.]?[0-9])")
  x <- gsub(paste0("(^|", .gr_before_sign, " ?)minus ", mark), "\\1\\2-", x, perl = TRUE)
  x <- gsub(paste0("(?<![\\p{L}\\p{N}\\p{M}\\p{Sc}%-]|[+]/)[-\u2010-\u2013]", mark), "\\1-", x,
            perl = TRUE)
  gsub(paste0("(?<=[0-9])( ?)\u00d7(?= ?10(?: ?\\^|\\*\\*|<sup>|",
              "[\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079]))"), "\\1x", x, perl = TRUE)
}

#' Whether folded `text` contains folded `needle` as a whole word or
#' number: a needle that starts (ends) with a letter or digit must not have
#' a letter or digit right before (after) it, so "no" is not found in "not".
#' A needle that ends with a digit may be followed by a letter, since a unit
#' is often written against a number ("45.2m", "5mg"), but not by a digit or
#' a decimal part (".5", ",5"). A decimal part of zeros only is the same
#' number, so "5" is found in "5.0"; three zeros after a point are left as a
#' clash, since "5.000" is five thousand in many locales. A needle that
#' starts with a digit must not follow a decimal point or comma, with or without a digit before it, so
#' "12" is not found in ".12" or "1.12"; nor a minus sign, so "12" is not
#' found in "-12". A hyphen with a digit right before it joins a range, so
#' "15" is found in "12-15". A needle of digits with a hyphen and a digit on
#' both sides is the middle of a date, so "12" is not found in "2023-12-05".
#' A fraction character after a number is part of it, so "5" is not found in
#' "5" and U+00BD. A sign before a currency mark is the number's (see
#' number_forms()), so "12" is not found in "-$12" and "-12" is.
#' A decimal matches by value (see plain_decimals()).
#' @noRd
contains_answer <- function(needle, text) {
  if (!nzchar(needle)) return(FALSE)
  needle <- number_forms(needle)
  text <- number_forms(text)
  if (contains_written(needle, text)) return(TRUE)
  # The same number written another way.
  plain <- c(plain_decimals(needle), plain_decimals(text))
  !identical(plain, c(needle, text)) && contains_written(plain[1L], plain[2L])
}

#' Folded text with each decimal in one form: a digit before the point and
#' no zeros at the end ("0.600" and ".6" as "0.6", "5.0" as "5"). A part of
#' a longer run of digits and points (a version, a date) is left alone, and
#' so are three digits after a whole part above 0, which may be thousands.
#' @noRd
plain_decimals <- function(x) {
  x <- gsub("(?<![0-9.,a-z])[.](?=[0-9]+(?![0-9.,]*[.,][0-9]))", "0.", x, perl = TRUE)
  alone <- "(?<![0-9.,])"
  end <- "(?![0-9]|[.,][0-9])"
  x <- gsub(paste0(alone, "(0+[.][0-9]*[1-9])0+", end), "\\1", x, perl = TRUE)
  x <- gsub(paste0(alone, "([0-9]+)[.](?![0-9]{3}", end, ")([0-9]*[1-9])0+", end),
            "\\1.\\2", x, perl = TRUE)
  gsub(paste0(alone, "([0-9]+)[.](?!000", end, ")0+", end), "\\1", x, perl = TRUE)
}

#' Patterns for a power of ten in folded text: `after` a number that is
#' multiplied by one ("5" in "5 x 10^3"), `raised` after the ten itself,
#' `product` before a ten that multiplies, and `before` the digits of the
#' exponent. The power is written with "^", "**", "<sup>" or raised digits.
#' "5 x 10 cm" has none, "**10**" is bold text, and a raised digit after a
#' ten that multiplies nothing may be a footnote mark: none is an exponent.
#' @noRd
.gr_times_ten <- local({
  caret <- "(?: ?\\^ ?[({]?[-+\u2212]?[0-9]|\\*\\*[({]?[-+]?[0-9])"
  small <- "(?:<sup>|[\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079])"
  times <- "(?:[x*\u00d7\u00b7\u22c5\u2219]|\\\\times|\\\\cdot)"
  list(after = paste0("^(?:[.]0*|,0+)? ?", times, " ?10(?:", caret, "|", small, ")"),
       raised = paste0("^", caret),
       raised_small = paste0("^", small),
       product = paste0("[0-9][.]? ?", times, " ?$"),
       before = "(?<![0-9.,])10(?: ?\\^ ?|\\*\\*|<sup>)[({]?[-+]?$")
})

#' Every position of `needle` in `text`, overlapping ones included: gregexpr()
#' goes on after the end of a match, so it finds "no no" in "xno no no" only
#' inside the first word. The core's find_all() is not exported.
#' @noRd
overlapping_matches <- function(needle, text) {
  literal <- paste0("\\Q", gsub("\\E", "\\E\\\\E\\Q", needle, fixed = TRUE), "\\E")
  at <- as.integer(gregexpr(paste0("(?=", literal, ")"), text, perl = TRUE)[[1L]])
  at[at > 0L]
}

#' contains_answer() for the text as written.
#' @noRd
contains_written <- function(needle, text) {
  at <- overlapping_matches(needle, text)
  if (!length(at)) return(FALSE)
  word_start <- grepl("^[[:alnum:]]", needle)
  word_end <- grepl("[[:alnum:]]$", needle)
  digit_start <- grepl("^[0-9]", needle)
  digit_end <- grepl("[0-9]$", needle)
  signed_start <- grepl("^[-+]([.,])?[0-9]", needle)
  decimal_start <- grepl("^[.,][0-9]", needle)
  if (!word_start && !word_end && !signed_start && !decimal_start) return(TRUE)
  len <- nchar(needle)
  ten <- grepl("(^|[^0-9.,])10$", needle)
  for (s in at) {
    before <- substr(text, max(1L, s - 4L), s - 1L)
    wider <- substr(text, max(1L, s - 12L), s - 1L)
    after <- substr(text, s + len, s + len + 1L)
    rest <- substr(text, s + len, nchar(text))
    zeros <- digit_end && !grepl("[.,]", needle) &&
      grepl("^[.,](?!000(?![0-9]))0+(?![0-9])", rest, perl = TRUE)
    dated <- digit_start && digit_end && grepl("[0-9]-$", before) &&
      grepl("^-[0-9]", after)
    clash_before <- (word_start && grepl("[[:alnum:]]$", before)) ||
      ((digit_start || decimal_start) && grepl("([.,]|(^|[^0-9])[-\u2212])$", before)) ||
      ((signed_start || decimal_start) && grepl("[0-9]$", before)) ||
      ((digit_start || signed_start) &&
         (grepl("[0-9][.]?e[+-]?$", before) ||
            grepl(.gr_times_ten$before, wider, perl = TRUE)))
    exponent <- digit_end &&
      (grepl("^([.]0*|,0+)?e[+-]?[0-9]", rest) || grepl(.gr_times_ten$after, rest, perl = TRUE) ||
         (ten && grepl(.gr_times_ten$raised, rest, perl = TRUE)) ||
         (ten && grepl(.gr_times_ten$raised_small, rest, perl = TRUE) &&
            grepl(.gr_times_ten$product, wider, perl = TRUE)))
    fraction <- digit_end &&
      grepl("^ ?[\u00bc-\u00be\u2150-\u215e\u2189]", rest, perl = TRUE)
    clash_after <- if (digit_end) exponent || fraction ||
                     (!zeros && grepl("^([0-9]|[.,][0-9])", after))
                   else word_end && grepl("^[[:alnum:]]", after)
    if (!clash_before && !clash_after && !dated) return(TRUE)
  }
  FALSE
}

#' Whether a finish reason says the model refused.
#' @noRd
is_refusal_reason <- function(x) {
  x <- tolower(as_chr1(x, ""))
  x %in% c("refusal", "content_filter")
}

#' What stopped a reader before it could answer: "budget_stop" for a limit
#' noted on a partial answer, "refusal" for a refused request on its trace,
#' or "error" for a failed read, else NA.
#' @noRd
answer_stop <- function(output) {
  if (!is.list(output)) return(NA_character_)
  notes <- output[["notes", exact = TRUE]]
  notes <- if (is.list(notes)) notes else list()
  capped <- !is.null(notes[["cost_cap_reached", exact = TRUE]]) ||
    !is.null(notes[["call_cap_reached", exact = TRUE]]) ||
    !is.null(notes[["limit_refused", exact = TRUE]])
  if (isTRUE(output[["partial", exact = TRUE]]) && capped) return("budget_stop")
  tr <- if (inherits(output, "gr_answer")) answer_trace(output) else NULL
  if (inherits(tr, "gr_trace")) {
    refused <- vapply(tr$steps, function(st) {
      is.list(st) && is_refusal_reason(st[["finish_reason", exact = TRUE]])
    }, logical(1))
    if (any(refused)) return("refusal")
  }
  if (inherits(output, "gr_answer") && identical(output[["outcome", exact = TRUE]], "failed")) {
    return("error")
  }
  NA_character_
}
