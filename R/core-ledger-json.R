# core-ledger-json.R: a trace, and the values in it, written as JSON.

#' Serialise an object to JSON
#'
#' `as_json()` writes traces, answers, chunk sets and documents in one shape,
#' with `auto_unbox` and `null = "null"`, so a missing field appears as
#' `null`. Assigning `NULL` into an R list deletes the key, and without this
#' rule a field such as `final_answer` would drop out of the JSON when a call
#' fails.
#'
#' @param x Object to serialise. Methods exist for [gr_answer], `gr_trace`,
#'   [gr_chunks] and [gr_document]; anything else (a review stage such as a
#'   screening or an extraction, a corpus, a comparison, a list of answers)
#'   falls back to a plain `jsonlite` conversion, in which a trace, answer,
#'   chunk set or document found at any depth is written as its own method
#'   writes it, and any other environment, a function, or a client (which
#'   holds the API key), none of which is data, is written as `null`. A
#'   benchmark from [hr_benchmark()] is written as its rows only, without
#'   its column types, attributes or traces; [hr_bench_save()] writes all of
#'   them, and [hr_bench_read()] reads them back. In a table of any object, an
#'   infinite cost per correct or solved item (dollars or tokens were spent and
#'   nothing was right), or bound of one, is written as the string `"Inf"`,
#'   and one that is not known as `null`.
#' @param pretty Whether to indent.
#' @param ... Passed to `jsonlite::toJSON()`, whose `auto_unbox`, `null`, `na`
#'   and `force` are `TRUE`, `"null"`, `"null"` and `TRUE` here unless given.
#' @return A `json`-classed character string. `NULL` fields are written as
#'   `null` rather than dropped, and each number is written with as many
#'   significant digits as it takes to read back as the same number: 15 for
#'   most, 16 or 17 for the few that need them (`jsonlite::toJSON()` on its own
#'   rounds to four decimal places, and its `digits = NA` keeps 15 significant
#'   digits). Pass `digits` to round them. Otherwise a vector of length one is
#'   written as a scalar, except in the fields of a trace that list things (a
#'   comparison's `recipes`, the scores a ranking kept, the cleaning steps an
#'   ingest ran), which are arrays at every length.
#' @seealso [hr_trace_summary()], [gr_answer], [hr_bench_save()],
#'   `vignette("sharing")`, section "Trace files"
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "45.2 million dollars")
#' ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#'
#' # The answer and every prompt and response of the run.
#' txt <- as_json(ans)
#' names(jsonlite::fromJSON(txt))
as_json <- function(x, pretty = TRUE, ...) UseMethod("as_json")

#' @export
as_json.default <- function(x, pretty = TRUE, ..., digits = NA, auto_unbox = TRUE, null = "null",
                            na = "null", force = TRUE) {
  # Every number as it is, unless the caller asks to round. jsonlite's own
  # default rounds every number to four decimal places, so a p-value of 0.00003
  # was written as 0 and an effect of 0.84321 as 0.8432. That happened in an
  # extraction's answer text, in the corpus summary built from it, in the audit
  # report and in every export, while the typed table, read from the record
  # itself, kept the real values. And jsonlite's `digits = NA` is not full precision but 15
  # significant digits, which changed a 16-digit identifier (1234567890123456
  # came out as 1.23456789012346e+15) and an amount like 12345678901234.56,
  # both of which the four-decimal default had written exactly. So `digits = NA`
  # here means exact: 15 digits, which is what jsonlite writes and is exact for
  # nearly every number, and more only for a number that needs them.
  exact <- length(digits) == 1L && is.na(digits) && !inherits(digits, "AsIs")
  # The ones that were changed, for the methods of the objects inside `x`.
  given <- list(auto_unbox = auto_unbox, null = null, na = na, force = force)
  usual <- list(auto_unbox = TRUE, null = "null", na = "null", force = TRUE)
  given <- given[!mapply(identical, given, usual)]
  big <- new.env(parent = emptyenv())
  x <- json_ready(x, digits = digits, ..., given = given, big = big)
  if (isTRUE(big$found)) {
    # A long id inside an object that has a method of its own.
    return(with_json_integers(x, as_json.default, pretty = pretty, ..., digits = digits, auto_unbox = auto_unbox,
                              null = null, na = na, force = force))
  }
  out <- jsonlite::toJSON(x, pretty = pretty, auto_unbox = auto_unbox, null = null,
                          na = na, force = force, digits = if (exact) NA else digits, ...)
  if (!exact || !needs_more_digits(x)) return(out)
  shortest_numbers(jsonlite::toJSON(x, pretty = pretty, auto_unbox = auto_unbox, null = null,
                                    na = na, force = force, digits = I(17), ...), int64_digits(x))
}

#' `x` with everything jsonlite cannot write replaced by what can be.
#'
#' Every review stage keeps its trace, an environment, in `$trace`, and a
#' corpus or a comparison keeps answers that each hold one, so as_json() on
#' any of them, or on a list holding an answer, failed with "cannot unclass an
#' environment". Only the four classed methods swapped the trace out. This
#' function works at any depth: a trace becomes trace_as_list(); an object
#' inside `x` that has an as_json() method of its own (an answer, a chunk set,
#' a document) is written by that method, so it has the same shape wherever it
#' sits; and any other environment, a function, or a client (which holds the
#' API key) becomes `null`, since none of them is data. `x` itself is left to
#' the method that was called. An infinite cost per right answer in a table
#' becomes "Inf" (json_infinite_costs()).
#'
#' Every string is labelled UTF-8 on the way (json_utf8()), and a byte that is
#' not UTF-8 is written as its hex code, so the JSON always parses. jsonlite reads an
#' unlabelled string as the session's encoding, so under a non-UTF-8 locale
#' (LC_ALL=C in cron or a container) a question typed in a script, or read with
#' readLines(), was written as "caf<c3><a9>": in a saved trace's meta, in the
#' criteria a screening records, in a document label. Only the JSON changes;
#' the objects are left as they are, since other code compares them with
#' strings of the caller's that carry no label either.
#'
#' `...` goes to those methods, and so does `given`, the arguments of toJSON()
#' that as_json() has values of its own for and was given others. `big`, an
#' environment, gets `found = TRUE` when a whole number no double holds came
#' back from such a method; without it that number is read as a double.
#' @noRd
json_ready <- function(x, ..., given = list(), big = NULL) {
  own <- new.env(parent = emptyenv())
  has_method <- function(cls) {
    if (is.null(own[[cls]])) {
      own[[cls]] <- !is.null(utils::getS3method("as_json", cls, optional = TRUE))
    }
    own[[cls]]
  }
  walk <- function(v, depth) {
    if (is.environment(v)) {
      return(if (inherits(v, "gr_trace")) walk(trace_as_list(v), depth + 1L) else NULL)
    }
    # A client is not data either, and it carries the API key: written out, a
    # list that held one put the key in the JSON.
    if (is.function(v) || inherits(v, "gr_client")) return(NULL)
    if (is.character(v)) return(json_utf8(v))
    if (is.factor(v)) {
      attr(v, "levels") <- json_utf8(attr(v, "levels", exact = TRUE))
      return(v)
    }
    if (!is.list(v) || !length(v)) return(v)
    cls <- attr(v, "class", exact = TRUE)
    if (depth > 0L && !is.null(cls) && any(vapply(cls, has_method, logical(1)))) {
      # Written by its own method and read back as plain lists, which keeps
      # every JSON type (an array stays a list, so stays an array) and lets the
      # whole document be indented as one.
      own_json <- do.call(as_json, c(list(v, pretty = FALSE, ...), given))
      read <- if (is.null(big)) jsonlite::parse_json(own_json, simplifyVector = FALSE) else parse_json_exact(own_json)
      if (!is.null(big) && has_json_integer(read)) big$found <- TRUE
      return(json_as_read(read,
                          given[["auto_unbox"]] %||% TRUE, given[["null"]] %||% "null"))
    }
    if (is.data.frame(v)) v <- json_infinite_costs(v)
    # unclass(), so no `[` or as.list() method of the object's class gets a
    # say: as.list() splits a POSIXlt into its times.
    out <- lapply(unclass(v), walk, depth = depth + 1L)
    attributes(out) <- attributes(v)
    # The names are keys in the JSON: a list of answers is keyed by document.
    nm <- attr(out, "names", exact = TRUE)
    if (!is.null(nm)) attr(out, "names") <- json_utf8(nm)
    out
  }
  walk(x, 0L)
}

#' A table with each infinite cost per right answer as the string "Inf".
#'
#' JSON has no infinite number, so jsonlite writes null, which is also what a
#' cost that is not known becomes. The same cost sits in several tables under
#' several names (hr_report()'s `cost`, hr_experiment_report()'s
#' `comparisons`, gr_compare()'s `summary`), so it is done here, by name, for
#' all of them. A column with no infinite cost is not touched.
#' @noRd
json_infinite_costs <- function(x) {
  for (i in grep("(usd|tokens)_per_(correct|solved)(_lower|_upper)?$", names(x))) {
    v <- x[[i]]
    if (is.numeric(v) && any(v %in% Inf)) {
      # Each cell marked as one value, so that it stays one with `auto_unbox` off.
      cells <- lapply(v, jsonlite::unbox)
      cells[v %in% Inf] <- list(jsonlite::unbox("Inf"))
      x[[i]] <- cells
    }
  }
  x
}

#' `x`, JSON read with parse_json(), so that writing it again with these
#' arguments of toJSON() gives the JSON it was read from. With `auto_unbox`
#' off a scalar would come out as an array, and with `null = "list"` a `null`
#' as an empty object. At as_json()'s own values `x` needs nothing.
#' @noRd
json_as_read <- function(x, auto_unbox, null) {
  null_kept <- identical(null, "null")
  if (isTRUE(auto_unbox) && null_kept) return(x)
  walk <- function(v) {
    if (is.null(v)) return(if (null_kept) NULL else jsonlite::unbox(NA))
    if (!is.list(v)) return(jsonlite::unbox(v))
    v[] <- lapply(v, walk)
    v
  }
  walk(x)
}

#' `x`, a character vector, as text jsonlite writes as valid JSON: labelled
#' as label_utf8() labels it, and with each byte that is not UTF-8 written as
#' its hex code in angle brackets, such as `<e9>` (mask_valid_utf8()).
#'
#' jsonlite copies the bytes of a string as they are, so one byte of Latin-1
#' in raw command output, kept in a trace's meta or in a step, gave a file
#' that hr_trace_save() wrote without a word and hr_trace_read() could not
#' parse, and hr_store_put() and hr_trace_html() stopped on it. A string
#' declared as bytes stopped as_json() itself. A string labelled latin1 is
#' left to jsonlite, which converts it, and valid text is not touched. The
#' names of `x` are treated the same way.
#' @noRd
json_utf8 <- function(x) {
  fix <- function(s) {
    s <- label_utf8(s)
    enc <- Encoding(s)
    odd <- !is.na(s) & (enc == "bytes" | (enc != "latin1" & !validUTF8(s)))
    if (!any(odd)) return(s)
    tmp <- s[odd]
    # The bytes label off first: a string that carries it cannot be converted,
    # and one that is valid UTF-8 under it only needs its label.
    Encoding(tmp) <- "unknown"
    s[odd] <- label_utf8(mask_valid_utf8(label_utf8(tmp)))
    s
  }
  if (!is.character(x) || !length(x)) return(x)
  at <- attributes(x)
  x <- fix(x)
  attributes(x) <- at
  nm <- attr(x, "names", exact = TRUE)
  if (!is.null(nm)) attr(x, "names") <- fix(nm)
  x
}

#' `x`, a character vector, with each string that is valid UTF-8 but carries
#' no label labelled UTF-8, its names likewise, and nothing else changed.
#'
#' mark_utf8() keeping attributes (names, dim, I()), and leaving alone a string
#' R has labelled latin1 or bytes, which jsonlite converts itself. ASCII is
#' unaffected, as it always is.
#' @noRd
label_utf8 <- function(x) {
  lab <- function(s) {
    need <- !is.na(s) & Encoding(s) == "unknown" & validUTF8(s)
    if (any(need)) { tmp <- s[need]; Encoding(tmp) <- "UTF-8"; s[need] <- tmp }
    s
  }
  if (!length(x)) return(x)
  x <- lab(x)
  nm <- attr(x, "names", exact = TRUE)
  if (!is.null(nm)) attr(x, "names") <- lab(nm)
  x
}

#' Mark the fields of `x` named in `fields` as arrays, so as_json() writes
#' them as arrays whatever their length.
#'
#' `auto_unbox` writes every length-one vector as a scalar, so a field that
#' holds a list of things was a string with one and an array with two, and a
#' consumer that iterated over it broke on the one. [I()] keeps the brackets.
#' @noRd
json_arrays <- function(x, fields) {
  if (!is.list(x)) return(x)
  for (f in intersect(fields, names(x))) {
    v <- x[[f]]
    if (!is.null(v) && is.atomic(v) && !inherits(v, "AsIs")) x[[f]] <- I(v)
  }
  x
}

#' Does `x` hold a double that 15 significant digits do not write exactly?
#'
#' The common case is no, and then as_json() serialises once. Dates and times
#' are skipped: jsonlite writes them as strings. So are 64-bit integers, which
#' it writes digit for digit.
#' @noRd
needs_more_digits <- function(x) {
  doubles <- function(el) {
    # Before the list test, and unclass() in it: a POSIXlt is a list, and
    # lapply() on one hands back more POSIXlt, which recursed until the C
    # stack ran out on any object holding a date-time of that kind.
    if (inherits(el, c("Date", "POSIXt", "integer64"))) return(NULL)
    if (is.list(el)) return(unlist(lapply(unclass(el), doubles), use.names = FALSE))
    if (is.double(el)) return(as.vector(el[is.finite(el)]))
    NULL
  }
  v <- doubles(x)
  length(v) > 0L && any(json_reads(sprintf("%.15g", v)) != v)
}

#' The digits of every 64-bit integer in `x` that is too long for a double to
#' be sure to hold, as jsonlite writes them.
#' @noRd
int64_digits <- function(x) {
  if (inherits(x, "integer64")) {
    v <- int64_text(x)
    return(unname(v[!is.na(v) & nchar(v) > 15L]))
  }
  if (is.list(x)) unlist(lapply(unclass(x), int64_digits), use.names = FALSE)
}

#' Numbers written as JSON text, read back as a JSON reader reads them.
#'
#' Not as.numeric(): R's own reader is not correctly rounded on every platform
#' (on arm64, where a long double is a double, "1e-300" reads as the double
#' below the nearest one), so it cannot say whether a number survives the trip
#' through a file. jsonlite's reader is, and it is what reads the text back.
#' @noRd
json_reads <- function(s) {
  if (!length(s)) return(numeric(0))
  as.numeric(jsonlite::parse_json(paste0("[", paste(s, collapse = ","), "]"),
                                  simplifyVector = TRUE))
}

#' Which bytes of valid JSON text are inside a string, its opening quote
#' included and its closing quote not. Counted from the bytes rather than
#' matched: a string pattern gives up on a string with millions of escapes.
#' @noRd
json_in_string <- function(b) {
  quote_at <- which(b == as.raw(0x22))
  slash <- which(b == as.raw(0x5c))
  if (length(slash) && length(quote_at)) {
    # A quote after an odd run of backslashes is escaped. For each backslash,
    # how many end at it; for each quote, the run that ends right before it.
    first <- c(TRUE, diff(slash) != 1L)
    k <- seq_along(slash)
    run <- k - cummax(ifelse(first, k, 0L)) + 1L
    last <- findInterval(quote_at, slash)
    after <- last > 0L
    after[after] <- slash[last[after]] == quote_at[after] - 1L
    escaped <- after
    escaped[after] <- run[last[after]] %% 2L == 1L
    quote_at <- quote_at[!escaped]
  }
  mark <- integer(length(b))
  mark[quote_at] <- 1L
  cumsum(mark) %% 2L == 1L
}

#' JSON text with each whole number a double would change put in quotes, after
#' `mark`, so that a parser gives its digits as text. Such numbers are ids. A
#' number inside a string, one with a point or an exponent, and one a double
#' holds exactly are left as they are. `json` that is not a string comes back
#' as it is.
#' @noRd
json_quote_big <- function(json, mark = "") {
  if (!is.character(json) || length(json) != 1L || is.na(json) ||
      !grepl("[0-9]{16}", json, useBytes = TRUE)) return(json)
  bare <- charToRaw(json)
  bare[json_in_string(bare)] <- as.raw(0x22)
  m <- gregexpr("(?<![0-9.eE+-])-?[0-9]{16,}(?![0-9.eE+-])", rawToChar(bare), perl = TRUE, useBytes = TRUE)
  n <- regmatches(json, m)[[1]]
  if (!length(n)) return(json)
  # Text that is not JSON (a leading zero, say) is left for the parser to refuse.
  lost <- grepl("^-?[1-9]", n) & sprintf("%.0f", suppressWarnings(as.numeric(n))) != n
  n[lost] <- paste0("\"", mark, n[lost], "\"")
  regmatches(json, m) <- list(n)
  mark_utf8(json)
}

#' Parse JSON to be written again by wire_json(), with every whole number kept
#' digit for digit: one a double would change is text of class
#' `hr_json_integer`, which wire_json() writes without quotes.
#' @noRd
parse_json_exact <- function(json) {
  mark <- json_free_mark(json)
  text <- json_quote_big(json, mark)
  out <- jsonlite::parse_json(text, simplifyVector = FALSE)
  if (identical(text, json)) return(out)
  walk <- function(v) {
    if (is.list(v)) {
      v[] <- lapply(v, walk)
    } else if (is.character(v) && startsWith(v, mark)) {
      v <- structure(substring(v, nchar(mark) + 1L), class = "hr_json_integer")
    }
    v
  }
  walk(out)
}

#' JSON text of a trace as plain lists, with each whole number no double holds
#' as the text of its digits: what a reader of the trace gets, and what a store
#' writes, whose hash a reader works out again from what it parsed.
#' @noRd
parse_trace_json <- function(json) {
  jsonlite::parse_json(json_quote_big(as.character(json)), simplifyVector = FALSE)
}

#' A trace, or its list, as plain lists of the types its JSON reads back as.
#' @noRd
trace_as_read <- function(x) parse_trace_json(as_json.default(x, pretty = FALSE))

#' Whether `x` holds a number of parse_json_exact()'s own class.
#' @noRd
has_json_integer <- function(x) {
  if (is.list(x)) any(vapply(unclass(x), has_json_integer, NA)) else inherits(x, "hr_json_integer")
}

#' `x` written by `write`, a function that gives JSON, with each number of
#' parse_json_exact()'s own class as its digits. A vector or a matrix of that
#' class is written as one of ordinary numbers is, missing values included.
#' @noRd
with_json_integers <- function(x, write, ...) {
  text <- unlist(x)
  mark <- json_free_mark(c(as.character(text), names(text)))
  tag <- function(v, column = FALSE) {
    if (inherits(v, "hr_json_integer")) {
      gone <- is.na(v)
      oldClass(v) <- setdiff(oldClass(v), "hr_json_integer")
      v[] <- paste0(mark, v)
      # A missing cell of a column is left to jsonlite, which may leave it out.
      if (column && is.null(dim(v))) v[gone] <- NA
      return(if (length(v) == 1L && !column && !is.object(v) && is.null(dim(v))) jsonlite::unbox(v) else v)
    }
    if (!is.list(v)) return(v)
    at <- attributes(v)
    v <- lapply(unclass(v), tag, column = is.data.frame(v))
    attributes(v) <- at
    v
  }
  out <- write(tag(x), ...)
  text <- gsub(paste0("\"", mark, "(-?[0-9]+)\""), "\\1", as.character(out), useBytes = TRUE)
  gone <- paste0("\"", mark, "NA\"")
  if (any(grepl(gone, text, fixed = TRUE, useBytes = TRUE))) {
    # As `write` writes a number that is missing.
    text <- gsub(gone, as.character(write(jsonlite::unbox(NA_real_), ...)), text, fixed = TRUE, useBytes = TRUE)
  }
  text <- mark_utf8(text)
  attributes(text) <- attributes(out)
  text
}

#' A string that is nowhere in `json`, to mark a number with.
#' @noRd
json_free_mark <- function(json) {
  i <- 0L
  repeat {
    mark <- sprintf("harnessr-integer-%d:", i)
    if (!any(grepl(mark, json, fixed = TRUE, useBytes = TRUE))) return(mark)
    i <- i + 1L
  }
}

#' Rewrite every number in JSON text with the fewest significant digits (15,
#' 16 or 17) that read back as the same double.
#'
#' `json` was written with 17 significant digits, which is exact for every
#' double but turns 0.1 into 0.10000000000000001; this shortens each number
#' again, to exactly what 15 digits write whenever that is exact. Strings are
#' blanked before the search, so digits inside one are never touched. Nor is a
#' number whose text is in `keep`: the digits of a 64-bit integer, which a
#' double would round (int64_digits()).
#' @noRd
shortest_numbers <- function(json, keep = NULL) {
  txt <- as.character(json)
  # Bytes, so any text inside a string passes through untouched whatever its
  # encoding. Strings are found by json_in_string(), not by the pattern: PCRE
  # gave up on a string with some ten million escapes.
  bare <- charToRaw(txt)
  bare[json_in_string(bare)] <- as.raw(0x22)
  m <- gregexpr("-?[0-9][0-9.eE+-]*", rawToChar(bare), perl = TRUE, useBytes = TRUE)
  all <- regmatches(txt, m)[[1]]
  own <- !all %in% keep
  best <- all[own]
  if (length(best)) {
    v <- json_reads(best)
    # 16 first and 15 last, so the shorter form wins where both are exact.
    for (p in c(16L, 15L)) {
      s <- sprintf("%.*g", p, v)
      ok <- json_reads(s) == v
      best[ok] <- s[ok]
    }
    all[own] <- best
    regmatches(txt, m) <- list(all)
  }
  # Labelled again: jsonlite writes UTF-8, and a byte-wise replacement can
  # hand the text back without its label.
  structure(mark_utf8(txt), class = class(json))
}

#' The trace fields that list things: a comparison's `recipes`, the models
#' "auto" weighed, the cleaning steps an ingest ran, and the scores a ranking
#' kept. A new field that lists things belongs here too.
#' @noRd
.gr_trace_arrays <- c("recipes", "models", "clean_steps", "top_scores", "scores", "chunk_ids")

#' A trace as a plain, serialisable list.
#'
#' A `gr_trace` is an environment so that nested readers can write to one shared
#' record. Environments cannot be serialised: handing one to `jsonlite::toJSON()`
#' fails with "cannot unclass an environment", which is what happened to every
#' caller that put a trace inside a larger list before encoding it. Anything that
#' embeds a trace in JSON goes through this.
#' @noRd
trace_as_list <- function(x) {
  if (is.null(x) || !inherits(x, "gr_trace")) return(NULL)
  # The fields of the meta and of a local step's detail that list things, as
  # arrays at every length (see json_arrays()): a one-recipe comparison's
  # `recipes` was a string, and a two-recipe one's an array.
  steps <- lapply(x$steps, function(st) {
    if (is.list(st) && is.list(st$detail)) st$detail <- json_arrays(st$detail, .gr_trace_arrays)
    st
  })
  out <- list(
    run_id = x$run_id,
    # In UTC and marked so: a local time with no offset cannot be placed.
    started = trace_started_stamp(x),
    meta = json_arrays(x$meta, .gr_trace_arrays),
    actor = trace_actor(x$actor),
    config = x$config,
    summary = as.list(hr_trace_summary(x)),
    steps = steps,
    errors = x$errors,
    # Whether a limit cut the run short, and which. Left out, a saved run that
    # was stopped read as one that finished, and a replay of it that went past
    # the stop was told only that it had "diverged".
    budget_stop = isTRUE(x$budget_stop),
    stop_reason = as_chr1(x$stop_reason, NA_character_),
    spent_usd = usd12(as_num1(x$spent_usd, 0)),
    replayed_usd = usd12(as_num1(x$replayed_usd, 0))
  )
  # Only when there is something to say, so a run that was never refused and
  # ran under the session's options is written as it always was.
  if (length(x$refusals)) out$refusals <- x$refusals
  if (inherits(x$governor, "hr_governor")) {
    out$governor <- unclass(x$governor)
    # Always an array, so a reader of saved traces need not handle one model
    # written as a bare string.
    if (!is.null(out$governor$allowed_models)) {
      out$governor$allowed_models <- I(out$governor$allowed_models)
    }
  }
  out
}

#' @export
as_json.gr_trace <- function(x, pretty = TRUE, ...) {
  as_json.default(trace_as_list(x), pretty = pretty, ...)
}
