# core-verify-verifier.R: the verifier kind.
#
# A verifier checks one candidate and says whether it holds: a test suite
# passes, a quote appears in its source. It returns a verdict, never a score:
# "passed", "failed", or "error" when it could not tell. The difference
# matters. A test run that ran no tests did not pass; it is an error, so a
# loop that stops on "passed" does not stop on a suite that found nothing.
#
# Verifiers are a core kind, kept in hr_state$verifiers and registered with
# hr_register("verifier", ...). Three are built in: "tests", "quote" and the
# advisory "entailment" (core-verify-entailment.R). Each
# verifier may carry controls: a candidate it must pass and one it must fail.
# Its conformance check runs both, so a verifier that passes everything, or
# fails everything, is caught before it is trusted.

.hr_verdict_status <- c("passed", "failed", "error")

#' A verifier's verdict
#'
#' `hr_verdict()` builds what a verifier returns: whether the candidate
#' passed, failed, or could not be checked, with a line saying why.
#'
#' @param status `"passed"`, `"failed"` or `"error"`. An error means the
#'   verifier could not tell, such as a test run that ran no tests.
#' @param detail One line saying why, for a person or a model.
#' @param evidence Anything the verifier wants to keep with the verdict, such
#'   as the command result of a test run. `NULL` for none.
#' @return An object of class `hr_verdict`: a list with `status`, `detail`
#'   and `evidence`.
#' @seealso [hr_verify()],
#'   `vignette("extending")`, section "A verifier"
#' @family harness
#' @export
#' @examples
#' hr_verdict("failed", "2 tests failed")
hr_verdict <- function(status, detail = "", evidence = NULL) {
  plain_args()
  if (!is.character(status) || length(status) != 1L || !status %in% .hr_verdict_status) {
    gr_abort("A verdict's `status` must be \"passed\", \"failed\" or \"error\".",
             class = "gr_bad_setting")
  }
  structure(list(status = status, detail = mark_utf8(as_chr1(detail, "")),
                 evidence = evidence), class = "hr_verdict")
}

#' @export
print.hr_verdict <- function(x, ...) {
  cat(sprintf("<hr_verdict> %s%s\n", x$status,
              if (nzchar(x$detail)) paste0(": ", x$detail) else ""))
  invisible(x)
}

#' Run a verifier on a candidate
#'
#' `hr_verify()` runs a registered verifier, or a verifier function, on one
#' candidate and returns its verdict. A verifier that stops with an error, or
#' returns something other than a verdict, gives a verdict of `"error"`
#' rather than stopping the caller.
#'
#' These verifiers are built in:
#'
#' \describe{
#'   \item{`"tests"`}{Runs a test command with [hr_step_command()] under
#'     `parse = "testthat"`. The candidate is a list with `argv` (the
#'     command), and optionally `wd` and `timeout`. It passes when the run
#'     reports no failures and at least one passing expectation; a run that
#'     reports no expectations at all is an `"error"`, not a pass. The
#'     command result is the verdict's evidence.}
#'   \item{`"quote"`}{The candidate is a list with `quote` and `source`. It
#'     passes when the quote appears in the source, with runs of white space
#'     counted as one space. Letter case, typographic quote marks and dashes,
#'     no-break spaces and one sentence mark added at the end of the quote do
#'     not count as differences. The quote must stand as whole words and
#'     whole numbers: `"2.1 million"` is not found in `"12.1 million"`, nor
#'     `"200'000"` in `"1'200'000"`, or the same grouped with no-break
#'     spaces, nor `"can"` in `"can't"`. A source that is missing (`NA`)
#'     is an `"error"`. Give
#'     `ctx = list(match = "exact")` for the plain test, which takes the
#'     quote as a run of characters, case and all. An empty quote is an
#'     `"error"`.}
#'   \item{`"entailment"`}{Advisory. The candidate is a list with `claim`
#'     and `source` (a passage); `ctx` gives the `client`, and optionally
#'     `model`, `trace` and `max_output`. One fresh-context call asks whether
#'     the passage entails the claim, contradicts it or neither, and for the
#'     passage's words that decide it. Those words are checked like a quote:
#'     a verdict the model cannot back with a verbatim quote counts as not
#'     entailed. It passes when the passage entails the claim and fails
#'     otherwise; the verdict's evidence holds `entailment`
#'     (`"entailed"`, `"not_entailed"` or `"contradicted"`), the model's own
#'     verdict, the quote, whether it verified and the reason. Model checks
#'     pass many wrong answers, so use it to advise, never as the only gate,
#'     and validate it on labelled pairs with [hr_judge_validate()] using a
#'     judge from another model family before relying on it.}
#' }
#'
#' Register a verifier of your own with
#' `hr_register("verifier", name, fn = function(candidate, ctx) ...)`. Give
#' it `controls = list(pass = ..., fail = ...)`, a candidate it must pass and
#' one it must fail, and its conformance check runs both.
#'
#' @param verifier The name of a registered verifier, or a function of
#'   `(candidate, ctx)` that returns an [hr_verdict()].
#' @param candidate What to check, in the form the verifier takes.
#' @param ctx A list of anything else the verifier needs. Empty by default.
#' @return An [hr_verdict()].
#' @seealso [hr_verdict()], [hr_register()], [hr_modules()],
#'   `vignette("extending")`, section "A verifier"
#' @family harness
#' @export
#' @examples
#' hr_verify("quote", list(quote = "net income rose",
#'                         source = "In 2024 net   income rose by 4%."))
#' hr_verify("quote", list(quote = "net income fell", source = "Net income rose."))
hr_verify <- function(verifier, candidate, ctx = list()) {
  plain_args()
  fn <- if (is.function(verifier)) verifier
        else if (is_nonblank(verifier)) registry_get("verifier", verifier)$fn
        else gr_abort("`verifier` must be a verifier's name or a function.",
                      class = "gr_bad_setting")
  if (!is.list(ctx)) gr_abort("`ctx` must be a list.", class = "gr_bad_setting")
  refuse_repeats(ctx, "in `ctx`")
  got <- tryCatch(fn(candidate, ctx), error = function(e) {
    hr_verdict("error", paste("The verifier stopped:", conditionMessage(e)))
  })
  if (!inherits(got, "hr_verdict")) {
    return(hr_verdict("error", sprintf("The verifier returned an object of class %s, not a verdict.",
                                       paste(class(got), collapse = "/"))))
  }
  got
}

#' The `set` of the verifier kind: file a verifier under `name`. `fn` is a
#' function of (candidate, ctx). `controls`, when given, is a list with a
#' `pass` and a `fail` candidate, which the conformance check runs.
#' @noRd
register_verifier <- function(name, fn, ..., description = "", calls = NULL, version = NULL,
                              contract = NA_character_, controls = NULL) {
  if (!is_nonblank(name)) gr_abort("A verifier's name must be a non-empty string.",
                                   class = "gr_bad_setting")
  if (...length()) {
    gr_abort(sprintf("A verifier takes no settings of its own: got %s.",
                     paste(names(list(...)), collapse = ", ")), class = "gr_bad_setting")
  }
  if (!is.function(fn) || length(formals(fn)) < 2L) {
    gr_abort("A verifier must be a function of (candidate, ctx).", class = "gr_bad_setting")
  }
  if (!is.character(description) || length(description) != 1L || is.na(description)) {
    gr_abort("`description` must be one string.", class = "gr_bad_setting")
  }
  if (!is.null(calls) && (!is.character(calls) || anyNA(calls) || !all(has_visible(calls)))) {
    gr_abort("`calls` must be a character vector of call label stems.", class = "gr_bad_setting")
  }
  if (!is.null(controls) && !is.function(controls) &&
      (!is.list(controls) || !all(c("pass", "fail") %in% names(controls)))) {
    gr_abort("`controls` must be a list with a `pass` and a `fail` candidate, or a function that returns one.",
             class = "gr_bad_setting")
  }
  # Kept as a function, so the listing leaves it out like the verifier itself.
  if (!is.null(controls) && !is.function(controls)) {
    fixed <- controls
    controls <- function() fixed
  }
  entry <- list(name = name, fn = fn, description = description,
                calls = unique(calls %||% character(0)),
                has_controls = !is.null(controls), controls = controls,
                version = version, contract = as_chr1(contract, NA_character_),
                code = module_code(list(fn), contract))
  registry_set("verifiers", name, entry, state = hr_state)
}

#' The rules a verifier's conformance check applies to its two verdicts.
#' @noRd
verifier_rules <- function() {
  is_verdict <- function(v) inherits(v, "hr_verdict") && v$status %in% .hr_verdict_status
  list(
    returns_verdict = function(out) {
      ok <- is_verdict(out$pass) && is_verdict(out$fail)
      list(ok = ok, detail = if (ok) "" else "a control did not return an hr_verdict")
    },
    passes_control = function(out) {
      if (!is_verdict(out$pass)) return(NA)
      list(ok = identical(out$pass$status, "passed"),
           detail = sprintf("the passing control gave '%s'%s", out$pass$status,
                            if (nzchar(out$pass$detail)) paste0(": ", out$pass$detail) else ""))
    },
    fails_control = function(out) {
      if (!is_verdict(out$fail)) return(NA)
      list(ok = identical(out$fail$status, "failed"),
           detail = sprintf("the failing control gave '%s'%s", out$fail$status,
                            if (nzchar(out$fail$detail)) paste0(": ", out$fail$detail) else ""))
    })
}

#' The `check` of the verifier kind. The controls come from `input` when
#' given, as list(pass =, fail =), else from the entry. A verifier with no
#' controls cannot be checked, and says so.
#' @noRd
check_verifier <- function(name, client = NULL, input = NULL, ...) {
  entry <- registry_get("verifier", name)
  controls <- input %||% entry$controls
  if (is.null(controls)) {
    gr_abort(sprintf(paste0("Verifier '%s' has no controls to check it with: give ",
                            "input = list(pass = , fail = )."), name),
             class = "gr_bad_setting")
  }
  if (is.function(controls)) controls <- controls()
  if (!is.null(attr(controls, "dir"))) on.exit(unlink(attr(controls, "dir"), recursive = TRUE), add = TRUE)
  ctx <- list(client = client)
  hr_check_module(entry$fn, function() {
    list(pass = entry$fn(controls$pass, ctx), fail = entry$fn(controls$fail, ctx))
  }, rules = verifier_rules(), kind = "verifier", name = name)
}

#' The verdict on a test run's result
#'
#' `hr_tests_verdict()` judges a parsed testthat run, wherever it ran: on
#' this machine through [hr_step_command()], or in a sandbox. A run that
#' reported no expectations, ran out of memory or ended some other way is
#' an error, not a pass, because it shows nothing about the code. The
#' built-in `"tests"` verifier and the coding agent's test gate both use it.
#'
#' @param res A command result with `parse = "testthat"`: a list with
#'   `status` (`"passed"`, `"failed"` or another), `counts` (with `pass` and
#'   `fail`) and, from a sandbox, `oom` (whether it ran out of memory).
#' @return An [hr_verdict()], with `res` as its evidence.
#' @seealso [hr_verify()], [hr_step_command()]
#' @family harness
#' @export
#' @examples
#' hr_tests_verdict(list(status = "failed", counts = c(pass = 4L, fail = 1L)))$detail
#' hr_tests_verdict(list(status = "passed", counts = c(pass = 0L, fail = 0L)))$status
hr_tests_verdict <- function(res) {
  plain_args()
  if (!is.list(res)) gr_abort("`res` must be a command result (a list).", class = "gr_bad_setting")
  counts <- res$counts
  if (isTRUE(res$oom)) {
    return(hr_verdict("error", paste(
      "The test run ran out of memory, which says nothing about the code;",
      "give the run more memory."), evidence = res))
  }
  if (!identical(res$status, "passed") && !identical(res$status, "failed")) {
    return(hr_verdict("error", paste0(sprintf("The test run ended with status '%s'.",
                                              as_chr1(res$status, "unknown")),
                                      tests_output_tail(res)), evidence = res))
  }
  pass <- if (is.null(counts)) 0 else tests_count(counts, "pass")
  fail <- if (is.null(counts)) 0 else tests_count(counts, "fail")
  if (is.na(pass) || is.na(fail)) {
    return(hr_verdict("error", "The test run's counts could not be read.", evidence = res))
  }
  if (pass + fail == 0) {
    return(hr_verdict("error", "The test run reported no expectations, so it shows nothing.",
                      evidence = res))
  }
  # The counts decide: a result that says "passed" beside a failure count is
  # a failed run, whoever built it.
  if (identical(res$status, "failed") || fail > 0) {
    return(hr_verdict("failed", sprintf("%.0f failed, %.0f passed.", fail, pass), evidence = res))
  }
  hr_verdict("passed", sprintf("%.0f passed.", pass), evidence = res)
}

#' One count of a test run, as a whole number that is not negative. `NA`
#' when `counts` does not hold it as exactly that: the name is missing, or
#' the value is `NA`, text, a fraction or more than one number.
#' @noRd
tests_count <- function(counts, name) {
  if (!(is.list(counts) || is.atomic(counts)) || !name %in% names(counts)) return(NA_real_)
  n <- counts[[name]]
  if (!is.numeric(n) || length(n) != 1L || !is.finite(n) || n < 0 || n != floor(n)) {
    return(NA_real_)
  }
  as.numeric(n)
}

#' The built-in "tests" verifier: a testthat run through hr_step_command().
#' @noRd
verifier_tests <- function(candidate, ctx) {
  if (!is.list(candidate) || !is.character(candidate$argv) || !length(candidate$argv)) {
    return(hr_verdict("error", "The candidate needs `argv`, the test command."))
  }
  step <- hr_step_command("verify", candidate$argv, parse = "testthat",
                          timeout = candidate$timeout %||% 60, wd = candidate$wd)
  hr_tests_verdict(step(list(), list())$check)
}

#' Controls for the "tests" verifier: a test file that passes and one that
#' fails, written to a temporary directory and run with Rscript.
#' @noRd
verifier_tests_controls <- function() {
  dir <- tempfile("hr-verify-")
  dir.create(dir)
  rscript <- file.path(R.home("bin"), "Rscript")
  one <- function(file, body) {
    path <- file.path(dir, file)
    writeLines(c("library(testthat)", body), path)
    list(argv = c(rscript, "-e",
                  sprintf("testthat::test_file('%s', reporter = 'check')",
                          gsub("\\\\", "/", path))),
         timeout = 120)
  }
  structure(list(pass = one("test-pass.R", "test_that('one', expect_equal(1 + 1, 2))"),
                 fail = one("test-fail.R", "test_that('one', expect_equal(1 + 1, 3))")),
            dir = dir)
}

#' The built-in "quote" verifier: the quote appears in its source.
#'
#' By default (`ctx$match` of "words") both sides are folded with
#' quote_fold(), one sentence mark at the end of the quote is optional, and
#' a place where the quote is cut out of a longer word or number does not
#' count (quote_edges_ok()). `ctx$match = "exact"` is the plain test: the
#' quote as a run of characters after white space is squashed.
#' @noRd
verifier_quote <- function(candidate, ctx) {
  squash <- function(x) trimws(gsub("[[:space:]]+", " ", to_utf8(as_chr1(x, ""))))
  if (!is.list(candidate)) return(hr_verdict("error", "The candidate needs `quote` and `source`."))
  match <- if (is.list(ctx)) ctx[["match", exact = TRUE]] %||% "words" else "words"
  if (!is.character(match) || length(match) != 1L || !match %in% c("words", "exact")) {
    return(hr_verdict("error", "`ctx$match` must be \"words\" or \"exact\"."))
  }
  fold <- if (match == "exact") identity else quote_fold
  q <- squash(fold(candidate[["quote", exact = TRUE]]))
  if (!nzchar(q)) return(hr_verdict("error", "The quote is empty."))
  # By exact name: `$` would read `source_url` for a missing `source`.
  source <- candidate[["source", exact = TRUE]]
  if (is.null(source)) return(hr_verdict("error", "The candidate has no `source`."))
  # A missing source is none, not the text "NA" that paste() makes of it.
  gone <- is.na(source)
  if (length(gone) && all(gone)) return(hr_verdict("error", "The source is missing."))
  source <- paste(source[!gone], collapse = "\n")
  src <- squash(fold(source))
  found <- if (match == "exact") grepl(q, src, fixed = TRUE) else {
    # The quote as given, then without a sentence mark the model added.
    tries <- unique(c(q, trimws(sub("[.,;:!?]$", "", q))))
    # The same text with its em dashes kept: one is never a minus sign.
    marks <- squash(quote_fold(source, em = "\u2014"))
    chars <- function(x) strsplit(x, "", fixed = TRUE)[[1L]]
    # And with the spaces that can stand inside a number kept apart from the
    # plain one. A run of spaces is one plain space, as it is in `src`.
    nb <- .hr_quote_joiner
    joins <- quote_fold(source, nb = nb)
    joins <- gsub(sprintf("[[:space:]%s]*[[:space:]][[:space:]%s]*|%s{2,}", nb, nb, nb), " ", joins)
    joins <- gsub(sprintf("^[ %s]+|[ %s]+$", nb, nb), "", joins)
    src <- chars(src)
    marks <- chars(marks)
    joins <- chars(joins)
    em <- grepl("^[\u2014\u2015]", squash(candidate[["quote", exact = TRUE]]))
    any(vapply(tries[nzchar(tries)], function(one) {
      quote_in_words(one, src, marks, em, joins)
    }, logical(1)))
  }
  if (found) hr_verdict("passed", "The quote appears in the source.")
  else hr_verdict("failed", "The quote does not appear in the source.")
}

#' Fold what a faithful quote may differ in: letter case, typographic quote
#' marks and dashes, and spaces that are not the plain one. Core keeps its
#' own small fold because it cannot call the document layer's matcher. `em` is
#' what an em dash or a horizontal bar becomes, and `nb` what a no-break,
#' figure or thin space does.
#' @noRd
quote_fold <- function(x, em = "-", nb = " ") {
  x <- to_utf8(as_chr1(x, ""))
  x <- gsub("[\u2018\u2019\u201a\u201b\u2032]", "'", x)
  x <- gsub("[\u201c\u201d\u201e\u201f\u2033]", "\"", x)
  x <- gsub("[\u2010\u2011\u2012\u2013\u2212]", "-", x)
  x <- gsub("[\u2014\u2015]", em, x)
  x <- gsub("[\u00a0\u2007\u2009\u202f]", nb, x)
  fold_answer_case(x)
}

#' What stands for a no-break, figure or thin space in the copy of a source
#' that keeps them: a character for private use, so no text holds it.
#' @noRd
.hr_quote_joiner <- "\ue000"

#' Whether `q` appears in `src` at a place where it stands as whole words
#' and whole numbers. Both are already folded and squashed. `src`, and
#' `marks`, which is `src` with its em dashes kept, are vectors of single
#' characters: substr() walks a non-ASCII text from its start for each place.
#' `em` says that the quote itself was given with an em dash first. `joins`
#' is `src` with .hr_quote_joiner for each space that can stand in a number.
#' @noRd
quote_in_words <- function(q, src, marks = src, em = FALSE, joins = src) {
  q <- strsplit(q, "", fixed = TRUE)[[1L]]
  for (i in find_all(q, src)) if (quote_edges_ok(q, src, i, marks, em, joins)) return(TRUE)
  FALSE
}

#' Every position of `needle` in `text`, overlapping ones included. Both are
#' vectors of single characters.
#' @noRd
find_all <- function(needle, text) {
  at <- which(text == needle[1L])
  for (j in seq_along(needle)[-1L]) at <- at[which(text[at + j - 1L] == needle[j])]
  at
}

#' Whether the quote found at character `i` of `src` is cut out of a longer
#' word or number there. A quote that starts or ends in a letter or digit
#' must not touch another letter or digit, and a number must not go on past
#' a decimal or thousands mark: "2.1 million" in "12.1 million", "5%" in
#' "25%" and "rose by 2" in "rose by 2.5%" are all cuts. An apostrophe or a
#' no-break space is a thousands mark where one to three digits stand before
#' it and three after it ("1'200'000"); a plain space may part two numbers
#' ("in 2020 200 units"), so it is none. A letter with a combining accent
#' after it is one letter, so "cafe" is a cut of the same word with the accent
#' as a character of its own. "can" is a cut of "can't", which says the
#' opposite; a word before any other ending with an apostrophe ("the company"
#' in "the company's") is not. A cut too is a number that
#' lost its minus sign ("5%" from "-5%"), and one that took a joining dash
#' for a sign ("-10%" from "5%-10%"); quote_dash() tells the two apart. An em
#' dash is never a sign, so a quote may start with one only when it was given
#' with one. All but `i` and `em` are vectors of single characters.
#' @noRd
quote_edges_ok <- function(q, src, i, marks = src, em = FALSE, joins = src) {
  ch <- function(x, k) if (k < 1L || k > length(x)) "" else x[[k]]
  word <- function(c) grepl("^[\\p{L}\\p{N}]$", c, perl = TRUE)
  digit <- function(c) grepl("^[0-9]$", c)
  mark <- function(c) c %in% c(".", ",")
  n <- length(q)
  first <- q[1L]; last <- q[n]
  before <- ch(src, i - 1L); after <- ch(src, i + n)
  number <- "[$\u20ac\u00a3\u00a5]?[.,]?[0-9]"
  start <- paste(q[seq_len(min(n, 4L))], collapse = "")
  if (ch(marks, i - 1L) == "-" && grepl(paste0("^", number), start) &&
      quote_dash(src, i - 1L) == "sign") {
    return(FALSE)
  }
  # The sign may stand before the currency: "5 million" from "-$5 million".
  if (digit(first) && before %in% c("$", "\u20ac", "\u00a3", "\u00a5") &&
      ch(marks, i - 2L) == "-" && quote_dash(src, i - 2L) == "sign") {
    return(FALSE)
  }
  if (!em && grepl(paste0("^-", number), start) &&
      (ch(marks, i) == "\u2014" || quote_dash(src, i) == "joins")) {
    return(FALSE)
  }
  accent <- function(c) grepl("^\\p{M}$", c, perl = TRUE)
  # The letter that an accent at `k` of `x` belongs to, or what stands at `k`.
  base <- function(x, k) {
    while (accent(ch(x, k))) k <- k - 1L
    ch(x, k)
  }
  end <- word(base(src, i + n - 1L))
  if (accent(first) || (word(first) && word(base(src, i - 1L)))) return(FALSE)
  if (end && (word(after) || accent(after))) return(FALSE)
  if (end && after == "'" && ch(src, i + n + 1L) == "t" &&
      !word(ch(src, i + n + 2L)) && !accent(ch(src, i + n + 2L))) {
    return(FALSE)
  }
  # A number that goes on: "2" before ".5", "1" after "12.", and the same
  # with the mark on the quote's side.
  if (digit(first) && mark(before) && digit(ch(src, i - 2L))) return(FALSE)
  if (digit(last) && mark(after) && digit(ch(src, i + n + 1L))) return(FALSE)
  if (mark(first) && digit(ch(q, 2L)) && digit(before)) return(FALSE)
  if (mark(last) && n > 1L && digit(q[n - 1L]) && digit(after)) return(FALSE)
  # The same for a mark that is one only between groups of digits.
  groups <- function(k) {
    if (!ch(joins, k) %in% c("'", .hr_quote_joiner)) return(FALSE)
    run <- function(step) {
      m <- 0L
      while (m < 4L && digit(ch(src, k + step * (m + 1L)))) m <- m + 1L
      m
    }
    run(-1L) %in% 1:3 && run(1L) == 3L
  }
  if ((digit(first) && groups(i - 1L)) || (digit(last) && groups(i + n))) return(FALSE)
  if ((first == "'" && groups(i)) || (last == "'" && groups(i + n - 1L))) return(FALSE)
  TRUE
}

#' What the dash at character `k` of `src`, with a number after it, is, from
#' what stands before it: "sign" for a minus sign ("(-5%)", "|-5%|", "3,-5"),
#' "joins" for a dash between two things ("5%-10%", "COVID-19"), or "" when
#' neither is plain. Markdown emphasis and its escape are stepped over, so
#' "**-5%**" holds a sign and "**5%**-10%" a range. A currency sign, a
#' quotation mark or a backtick that ends something ("5\u20ac-10\u20ac",
#' "5'-10'") joins; one that starts something ("$-5 million") does not. After
#' a space ("5 \u20ac-10 \u20ac") a currency sign joins when the number after
#' the dash has the same sign behind it.
#' @noRd
quote_dash <- function(src, k) {
  ch <- function(k) if (k < 1L) "" else src[[k]]
  k <- k - 1L
  dash <- k + 1L
  while (ch(k) %in% c("*", "_", "\\")) k <- k - 1L
  one <- ch(k); two <- ch(k - 1L)
  if (grepl("^[\\p{L}\\p{N}%\u2030\u00b0\u00a2)\\]]$", one, perl = TRUE)) return("joins")
  if (one %in% c("$", "\u20ac", "\u00a3", "\u00a5")) {
    if (grepl("^[0-9]$", two)) return("joins")
    after <- paste(src[seq.int(dash + 1L, min(length(src), dash + 24L))], collapse = "")
    if (two == " " && grepl("^[0-9]$", ch(k - 2L)) &&
        startsWith(sub("^[0-9.,]+ ?", "", after), one)) return("joins")
  }
  if (one %in% c("'", "\"", "`") && grepl("^[\\p{L}\\p{N}%)\\]]$", two, perl = TRUE)) return("joins")
  # "+/-0.1" gives a spread, not a negative number.
  if (one == "/" && two == "+") return("")
  if (grepl("^$|^[ (\\[{<>=~:\"'`|,;/$\u20ac\u00a3\u00a5\u2264\u2265\u2248\u00b1\u2192\u2022]$", one,
            perl = TRUE)) {
    return("sign")
  }
  ""
}

#' Register the built-in verifiers, run by .onLoad().
#' @noRd
register_builtin_verifiers <- function() {
  register_verifier("tests", verifier_tests,
                    description = "A testthat run passes, with at least one expectation.",
                    controls = verifier_tests_controls)
  register_verifier("quote", verifier_quote,
                    description = "A quote appears in its source text.",
                    controls = list(pass = list(quote = "net income rose",
                                                source = "In 2024 net income rose by 4%."),
                                    fail = list(quote = "net income fell",
                                                source = "In 2024 net income rose by 4%.")))
  register_verifier("entailment", verifier_entailment,
                    description = paste0("A model reads whether a passage supports a claim, ",
                                         "backed by a verbatim quote. Advisory."),
                    calls = "verify.entailment", controls = verifier_entailment_controls)
  invisible(NULL)
}

#' The last lines a test run printed, for the verdict on a run that ended
#' some other way than passing or failing: without them the verdict says
#' that the run broke but not why. Standard error first, else standard
#' output; at most 400 characters, from the end.
#' @noRd
tests_output_tail <- function(res) {
  out <- c(as_chr1(res$stderr, ""), as_chr1(res$stdout, ""), as_chr1(res$output, ""))
  out <- out[nzchar(trimws(out))]
  if (!length(out)) return("")
  text <- gsub("\\s+", " ", trimws(out[[1L]]))
  if (nchar(text) > 400L) text <- paste0("...", substr(text, nchar(text) - 399L, nchar(text)))
  paste0(" It printed: ", text)
}
