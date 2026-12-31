# core-util-misc.R: tiny helpers shared across the package.
#
# Design rule for this file: nothing here may make a network call, mutate global
# state outside `hr_state`, or return NULL where a caller is going to index into
# the result. The original codebase's most common crash class was a function
# returning NULL / character(0) into a caller that assumed character(1); the
# helpers here exist to make that impossible by construction.

#' Null-coalescing operator.
#' @noRd
`%||%` <- function(x, y) if (is.null(x)) y else x

#' Empty-coalescing: falls back when `x` is NULL, length 0, all-NA, or all-"".
#' @noRd
`%|z|%` <- function(x, y) {
  if (is.null(x) || length(x) == 0L) return(y)
  if (is.character(x) && all(is.na(x) | !nzchar(x))) return(y)
  if (all(is.na(x))) return(y)
  x
}

#' Coerce anything to a single non-NA character string.
#'
#' Guards against the `NULL` / `character(0)` / `NA` / length > 1 cases that
#' repeatedly crashed `if (!nzchar(x))` style checks in the previous codebase.
#' The text goes into prompts, so a number is written the same whatever
#' `options(OutDec)` and `options(scipen)` are.
#' @noRd
as_chr1 <- function(x, default = "") {
  if (is.null(x)) return(default)
  if (length(x) == 0L) return(default)
  x <- int64_text(x)
  x <- if (is.double(x) || is.list(x)) with_plain_numbers(as.character(x)) else as.character(x)
  x <- x[!is.na(x)]
  if (length(x) == 0L) return(default)
  if (length(x) > 1L) x <- paste(x, collapse = "\n")
  x
}

#' Coerce to a length-one numeric, never to NULL or a zero-length vector.
#'
#' `utils::modifyList()` DELETES a key whose value is NULL, and `data.frame()`
#' silently drops a zero-length column. A registry entry holding NULL or
#' `numeric(0)` therefore produced rows with different column sets, and the
#' `rbind` that builds `hr_models()` failed. Every registry field that becomes a
#' data-frame column goes through this.
#' @noRd
as_num1 <- function(x, default = NA_real_) {
  force(x)   # see clamp(): forcing inside suppressWarnings() eats the caller's warnings
  if (is.null(x) || length(x) == 0L) return(default)
  x <- suppressWarnings(as.numeric(int64_numbers(x))[1])
  if (is.na(x)) default else x
}

#' @noRd
as_int1 <- function(x, default = NA_integer_) {
  x <- as_num1(x, NA_real_)
  if (is.na(x) || is.infinite(x)) return(default)
  # The range test has to come BEFORE the coercion, not after: as.integer(3e9)
  # is NA with a warning, so the is.na() guard above ran on the value that could
  # not yet be NA and the function returned the NA its own contract says it
  # never returns. gr_screen(screen_tokens = 3e9) then marked every document in
  # the corpus "failed" with "missing value where TRUE/FALSE needed".
  if (x > .Machine$integer.max || x < -.Machine$integer.max) return(default)
  as.integer(x)
}

#' Whether `x` is a usable, non-blank single string.
#' @noRd
is_nonblank <- function(x) {
  !is.null(x) && length(x) == 1L && is.character(x) && !is.na(x) && has_visible(x)
}

#' The white space a line can be made of besides ASCII space and tab: the
#' no-break space, the Ogham space, the en quad to the hair space, the narrow
#' no-break space, the medium mathematical space and the ideographic space. As
#' the inside of a regex character class.
#' @noRd
.gr_uspace <- "\u00a0\u1680\u2000-\u200a\u202f\u205f\u3000"

#' Whether each string has a character that is not white space.
#'
#' `nzchar(trimws(x))` asked this with a regular expression, which stops with
#' "input string 1 is invalid UTF-8" on bytes in another encoding (a question
#' read from a CP1252 file), so a check that only asks whether anything is
#' there crashed the call. And trimws() strips ASCII space alone, so a line of
#' no-break or ideographic spaces, which is how HTML and Word exports and
#' Chinese and Japanese text leave a blank line, counted as content. The bytes
#' are looked at first; only a string whose first byte past ASCII space is not
#' ASCII can still be all space, and only that is read as characters. Bytes
#' that are not valid UTF-8 are content.
#' @noRd
has_visible <- function(x) {
  x <- as.character(x)
  out <- !is.na(x) & grepl("[^ \t\r\n]", x, perl = TRUE, useBytes = TRUE)
  chk <- which(out & grepl("^[ \t\r\n]*[^\\x01-\\x7f]", x, perl = TRUE, useBytes = TRUE))
  chk <- chk[validUTF8(x[chk])]
  if (length(chk)) {
    out[chk] <- grepl(sprintf("[^ \t\r\n\u2028\u2029%s]", .gr_uspace), mark_utf8(x[chk]),
                      perl = TRUE)
  }
  out
}

#' Fall back to a default when a setting is missing, and say so.
#'
#' `clamp()` maps NA to the low end of the range, which is right for a bound and
#' wrong for a setting: it silently picks whichever extreme happens to be `lo`.
#' @noRd
na_default <- function(x, default, name) {
  # Not just NA: anything that cannot become a number lands on `lo` too, and
  # `gr_read_spec(mmr = "abc")` selecting pure diversity is the same defect as
  # `mmr = NA` doing it.
  usable <- length(x) == 1L && !is.na(x) &&
    (is.numeric(x) || is.finite(suppressWarnings(as.numeric(x))))
  if (usable) return(x)
  if (!identical(x, default)) {
    gr_warn(sprintf("`%s` is missing or not a single value; using the default (%s).",
                    name, format(default)), class = "gr_bad_setting")
  }
  default
}

#' Vectorised, NA-safe isTRUE.
#' @noRd
isTRUE_vec <- function(x) !is.na(x) & as.logical(x)

#' Refuse a list that holds one name twice.
#'
#' `x[[name]]` reads the first entry of that name, so the later one was dropped
#' with no word. `where` ends the message's first half, such as "in `...`". With
#' `deep` the lists inside `x` are looked at too, each on its own. `class` is
#' the error's.
#' @noRd
refuse_repeats <- function(x, where, deep = FALSE, path = "", class = "gr_bad_setting") {
  nms <- names(x) %||% rep("", length(x))
  twice <- unique(nms[nzchar(nms) & duplicated(nms)])
  if (length(twice)) {
    gr_abort(sprintf("%s given more than once %s; give each once.",
                     paste0("'", path, twice, "'", collapse = ", "), where),
             class = class)
  }
  # The bare list: `[[` of a package_version gives the class back, without end.
  bare <- if (deep && is.list(x)) unclass(x)
  for (i in seq_along(bare)) {
    if (is.list(bare[[i]])) {
      refuse_repeats(bare[[i]], where, deep = TRUE, class = class,
                     path = if (nzchar(names(bare)[i] %||% "")) paste0(path, names(bare)[i], ".") else path)
    }
  }
  invisible(x)
}

#' Warn when a `...` name looks like a misspelt formal.
#'
#' `gr_read_spec()` and `gr_segment_spec()` keep a `...` because a custom reader
#' or segmenter needs somewhere to put its own settings: `fields`, `include`,
#' `screen_tokens` and the rest all arrive that way. The cost is that a TYPO
#' lands there too: `gr_read_spec("retrieve", topk = 8)` is accepted in full,
#' stores a `topk` nobody reads, and leaves `top_k` at its default of 6. The run
#' then works perfectly and answers the wrong question, which is the failure this
#' package spends most of its guards trying not to have.
#'
#' R's own partial matching catches the prefix cases (`max_token` finds
#' `max_tokens`) and nothing else, so this covers the rest: a name one edit away
#' from a formal, or the same name written with different case or punctuation.
#' It warns rather than errors, because the escape hatch has to stay open for
#' the field that is new. A name given twice is an error: only the first would
#' be read.
#' @noRd
warn_near_miss <- function(dots, formals, what) {
  refuse_repeats(dots, sprintf("in the `...` of a %s spec", what))
  nms <- names(dots)
  nms <- nms[nzchar(nms %||% "")]
  if (!length(nms)) return(invisible(NULL))
  formals <- setdiff(formals, "...")
  flat <- function(x) tolower(gsub("[._]", "", x))
  hits <- lapply(nms, function(nm) {
    if (nm %in% formals) return(character(0))
    same <- formals[flat(formals) == flat(nm)]
    near <- formals[as.integer(utils::adist(nm, formals)) <= 1L]
    unique(c(same, near))
  })
  bad <- which(lengths(hits) > 0L)
  for (i in bad) {
    gr_warn(sprintf(paste0("`%s` is not a %s setting, but `%s` is. If that is a typo the ",
                           "real setting keeps its default and the run will look fine. Passed ",
                           "through as given."),
                    nms[i], what, paste(hits[[i]], collapse = "` or `")),
            class = "gr_near_miss")
  }
  invisible(NULL)
}

#' Vectorised, NA-safe "has visible content".
#' @noRd
has_content <- function(x) {
  if (is.null(x) || length(x) == 0L) return(logical(0))
  x <- vapply(x, as_chr1, character(1), USE.NAMES = FALSE)
  has_visible(x)
}

#' Safe integer sequence: `seq_len2(from, to)` is empty when `to < from`.
#'
#' Replaces the `2:length(x)` idiom, which silently counts *down* when
#' `length(x) < 2` and was a live crash in `chunk_text_semantic()`.
#' @noRd
seq_between <- function(from, to) {
  if (!is.finite(from) || !is.finite(to) || to < from) return(integer(0))
  seq.int(from, to)
}

#' Clamp a numeric into [lo, hi], announcing the change.
#'
#' Silently rewriting a user's parameter is how v1 fed documents to the model
#' backwards. Every spec constructor clamps through this, so an out-of-range
#' setting is always reported rather than quietly replaced.
#' @noRd
clamp_warn <- function(x, lo, hi, what, integer = TRUE, class = "gr_clamped") {
  x <- int64_numbers(x)
  out <- clamp(x, lo, hi)
  # Inf or a number past the integer range is NA as an integer: keep it to
  # the largest integer, so the result is a number and the warning names it.
  if (integer) out <- as.integer(clamp(out, -.Machine$integer.max, .Machine$integer.max))
  same <- tryCatch(isTRUE(all.equal(as.numeric(x), as.numeric(out))), error = function(e) FALSE)
  if (!same) {
    # An amount such as 0.00005 US dollars is named as it is written.
    show <- function(v) if (integer) format(v) else plain_show(v)
    gr_warn(sprintf("`%s` %s is outside [%s, %s]; using %s.",
                    what, show(x), show(lo), show(hi), show(out)),
            class = class)
  }
  out
}

#' Text to show with each number in it in plain digits: "0.00005" for "5e-05".
#' The text must have a point for the decimal mark, not the session's `OutDec`.
#' For text that is saved or hashed in the short form format() gives. A number
#' of 1e15 or more, or as small, stays as it is, since its digits would be
#' harder to read, and so does one that is part of a longer word.
#' @noRd
plain_digits <- function(x) {
  number <- "(?<![[:alnum:]_.+-])-?[0-9](?:[.][0-9]+)?e[+-](?:0[0-9]|1[0-4])(?![[:alnum:]_]|[.][[:alnum:]])"
  has <- !is.na(x) & validUTF8(x)
  has[has] <- grepl(number, x[has], perl = TRUE)
  if (!any(has)) return(x)
  at <- gregexpr(number, x[has], perl = TRUE)
  regmatches(x[has], at) <- lapply(regmatches(x[has], at), function(found) vapply(found, function(s) {
    n <- as.numeric(s)
    out <- with_plain_numbers(format(n, digits = 15, scientific = FALSE))
    if (as.numeric(out) == n) out else with_plain_numbers(format(n, digits = 17, scientific = FALSE))
  }, "", USE.NAMES = FALSE))
  x
}

#' One value as text to show, in plain digits and with a point.
#' @noRd
plain_show <- function(v) plain_digits(with_plain_numbers(format(v)))

#' Clamp a numeric into [lo, hi].
#' @noRd
clamp <- function(x, lo = -Inf, hi = Inf) {
  # force() FIRST, outside suppressWarnings. `x` arrives as a promise, and
  # forcing it inside suppressWarnings() swallows every warning raised while
  # EVALUATING the argument, not merely the coercion warning this is meant to
  # quiet. So `clamp_warn(na_default(mmr, 1, "mmr"), 0, 1, "mmr")` silently
  # ate na_default()'s "using the default" warning, and any other
  # clamp(f(...)) would have eaten f()'s warnings too. Same shape as
  # `expect_warning(suppressWarnings(...))` never firing: the inner handler is
  # established first and wins.
  force(x)
  x <- suppressWarnings(as.numeric(int64_numbers(x)))
  # `||` short-circuits on a scalar, so a length-2 x reached `is.na(x)` and R
  # >= 4.3 stopped with "'length = 2' in coercion to 'logical(1)'": a message
  # naming neither the setting nor the function, from inside hr_budget(), for
  # every read in the session. A setting that is not one number is a setting to
  # fix, so say so.
  if (length(x) > 1L) {
    gr_abort(sprintf("Expected a single number, got %d values.", length(x)),
             class = "gr_bad_setting")
  }
  if (length(x) == 0L || is.na(x)) x <- lo
  min(max(x, lo), hi)
}

#' Stop with a class so callers can catch package errors specifically.
#' @noRd
gr_abort <- function(msg, class = "gr_error", ...) {
  stop(structure(
    class = c(class, "gr_error", "error", "condition"),
    list(message = msg, call = user_facing_call(), ...)
  ))
}

#' The call an error names: the innermost call on the stack to a function
#' this package exports, or NULL when there is none. The caller of
#' gr_abort() is often an internal helper, such as registry_get() or
#' chain_check_order(), whose name tells the user nothing about what they
#' called.
#' @noRd
user_facing_call <- function() {
  calls <- sys.calls()
  exports <- getNamespaceExports("harnessr")
  # Skip this function and gr_abort() itself.
  for (i in rev(seq_len(max(length(calls) - 2L, 0L)))) {
    fn <- calls[[i]][[1L]]
    name <- if (is.symbol(fn)) {
      as.character(fn)
    } else if (is.call(fn) && length(fn) == 3L &&
                 (identical(fn[[1L]], as.name("::")) || identical(fn[[1L]], as.name(":::")))) {
      as.character(fn[[3L]])
    } else {
      NA_character_
    }
    if (!is.na(name) && name %in% exports) return(calls[[i]])
  }
  NULL
}

#' Emit a warning with a package class.
#' @noRd
gr_warn <- function(msg, class = "gr_warning", ...) {
  # sys.parent(), not -1: when the call is wrapped in withCallingHandlers() to
  # record it, -1 is that wrapper, and the console named it instead of the
  # function the user called.
  warning(structure(
    class = c(class, "gr_warning", "warning", "condition"),
    list(message = msg, call = sys.call(sys.parent()), ...)
  ))
  invisible(NULL)
}

#' Record the package's warnings as they are raised, without muffling them.
#'
#' A warning printed at the console is gone once the script moves on, and in a
#' run over a folder it cannot be tied to the document that raised it. Results
#' keep their own copy: `record` is a calling handler for `gr_warning`, and
#' `get()` returns the messages named by each condition's most specific class.
#' The warning still reaches the console as before.
#' @noRd
warning_recorder <- function() {
  env <- new.env(parent = emptyenv())
  env$msg <- character(0)
  env$cls <- character(0)
  list(
    record = function(w) {
      # One valid string per warning, whatever the message was: a zero-length
      # or two-element message would otherwise shift every name after it, and
      # bytes in another encoding would break printing later.
      env$msg <- c(env$msg, to_utf8(as_chr1(conditionMessage(w))))
      env$cls <- c(env$cls, class(w)[1])
      invisible(NULL)
    },
    get = function() stats::setNames(env$msg, env$cls)
  )
}

#' Verbosity-aware message.
#' @noRd
gr_msg <- function(...) {
  if (length(hr_state$watches)) watch_all(list(event = "note", label = "message", note = paste0(...)))
  if (isTRUE(hr_options("verbose"))) message(...)
  invisible(NULL)
}

#' Label bytes that ARE valid UTF-8 as UTF-8, without converting anything.
#'
#' `enc2utf8()` is a no-op on an unlabelled string in a non-UTF-8 locale, and
#' `validUTF8()` then trusts the absent label. That is the same trap that made
#' `to_utf8()`'s transcoding path dead code. Anything that decodes code points
#' (`utf8ToInt`, a `(*UCP)` regex) needs the label to be right, or it silently
#' falls back to counting bytes and gives a different answer on a different
#' machine. Cheap: it touches only the strings that need it.
#' @noRd
mark_utf8 <- function(x) {
  if (!length(x)) return(x)
  x <- as.character(x)
  need <- !is.na(x) & Encoding(x) != "UTF-8" & validUTF8(x)
  if (any(need)) { tmp <- x[need]; Encoding(tmp) <- "UTF-8"; x[need] <- tmp }
  x
}

#' Text sorted by its bytes, as sort(method = "radix") does, NA left out.
#'
#' A radix sort stops when its first element is not ASCII and carries no
#' encoding mark, as names from list.files() and text from read.csv() do.
#' The keys are marked here (as bytes when they are not valid UTF-8); the
#' text comes back as it was given, so a file name still opens its file.
#' @noRd
sort_radix <- function(x) {
  x <- x[!is.na(x)]
  key <- mark_utf8(x)
  bad <- Encoding(key) == "unknown" & !validUTF8(key)
  if (any(bad)) Encoding(key[bad]) <- "bytes"
  x[order(key, method = "radix")]
}

#' enc2utf8() that leaves bytes it cannot read as they are.
#'
#' In a UTF-8 session an unlabelled string is UTF-8 already. When its bytes
#' are not valid, a recent R returns it unchanged, while R 4.1 writes each bad
#' byte as the text `<e9>`, which no later check can tell from real text.
#' @noRd
keep_utf8 <- function(x) {
  x <- as.character(x)
  if (!isTRUE(l10n_info()[["UTF-8"]])) return(enc2utf8(x))
  bad <- !is.na(x) & Encoding(x) == "unknown" & !validUTF8(x)
  x[!bad] <- enc2utf8(x[!bad])
  x
}

#' Text as UTF-8 where it can be read as text, and its bytes where not.
#'
#' enc2utf8() reads an unlabelled string in the session's encoding, so in a C
#' locale it writes each byte that is not ASCII as a code such as `<c3>`, also
#' in text that was UTF-8 all along (from readLines(), Sys.getenv() or a
#' tool). So such text is only labelled. A string labelled latin1, or in the
#' encoding of a session that has one, is converted. NA stays NA.
#' @noRd
readable_utf8 <- function(x) {
  x <- label_utf8(as.character(x))
  enc <- Encoding(x)
  c_locale <- Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")
  conv <- enc == "latin1" | (enc == "unknown" & !c_locale)
  if (any(conv)) x[conv] <- keep_utf8(x[conv])
  x
}

#' Coerce text to valid UTF-8, whatever it arrived as.
#'
#' Latin-1 and CP1252 exports are common in the documents this package targets,
#' and a non-UTF-8 locale marks even ASCII-adjacent strings "unknown". Either
#' made the perl regexes throw "input string 1 is invalid UTF-8" from deep
#' inside cleaning, with no class and no guidance.
#' @noRd
to_utf8 <- function(x) {
  if (!length(x)) return(character(0))
  x <- as.character(x)

  # LABEL FIRST. `enc2utf8()` treats an UNMARKED string as *native*, so in a
  # non-UTF-8 locale it re-encodes bytes that were already perfectly valid
  # UTF-8, corrupting them and leaving the result neither valid UTF-8 nor
  # labelled. Everything downstream then diverged by locale: the ligature and
  # smart-quote cleaners stopped matching, `utf8ToInt()` fell back to counting
  # bytes, and the SAME document produced a different token count, different
  # chunk boundaries and a different cost estimate on a different machine.
  out <- mark_utf8(x)

  # Anything R has explicitly labelled latin1 is converted, not just relabelled.
  lat <- which(Encoding(out) == "latin1")
  if (length(lat)) out <- mark_utf8(replace(out, lat, enc2utf8(out[lat])))

  # Whatever is still not valid UTF-8 is genuinely mis-encoded bytes.
  bad <- which(is.na(out) | !validUTF8(out))
  if (length(bad)) {
    pending <- x[bad]
    fixed <- rep(NA_character_, length(bad))
    fixed[is.na(pending)] <- ""
    # CP1252 before latin1: the two agree except on 0x80-0x9F, where Windows
    # text means smart quotes, dashes and ellipses and latin1 means C1 control
    # characters. latin1 maps all 256 bytes, so it is the catch-all.
    for (from in c("CP1252", "latin1")) {
      todo <- which(is.na(fixed))
      if (!length(todo)) break
      cand <- suppressWarnings(iconv(pending[todo], from = from, to = "UTF-8"))
      good <- !is.na(cand) & validUTF8(cand)
      if (any(good)) fixed[todo[good]] <- cand[good]
    }
    # Last resort: drop the bytes that cannot be interpreted at all. Lossy, but
    # a document with three mangled characters beats an aborted run.
    todo <- which(is.na(fixed))
    if (length(todo)) {
      cand <- suppressWarnings(iconv(pending[todo], from = "UTF-8", to = "UTF-8", sub = ""))
      fixed[todo] <- ifelse(is.na(cand), "", cand)
    }
    out <- replace(out, bad, fixed)
  }
  out[is.na(out)] <- ""
  # Label again, then normalise newlines, then label once more: every base-R
  # string operation between here and the caller can drop the mark in a
  # non-UTF-8 locale.
  mark_utf8(normalise_newlines(mark_utf8(out)))
}

#' Normalise CRLF and lone CR to LF.
#'
#' Every structural regex in this package (paragraph splitting, heading
#' detection, page-number and running-head removal) is anchored on `\n`. A file
#' saved on Windows arrives as `\r\n`, so `\n[ \t]*\n` never matched and the
#' whole document became a single block: one chunk, one enormous prompt, and
#' every structure-aware segmenter silently degraded to `stuff`.
#' @noRd
normalise_newlines <- function(x) {
  if (!length(x)) return(x)
  # useBytes: CR and LF are ASCII, so this substitution is byte-safe, and it is
  # reached from paths that have not been transcoded yet. A regex engine given
  # not-yet-valid UTF-8 aborts the whole ingest with "input string 1 is invalid
  # UTF-8". Bail out early when there is nothing to do, which is the common case.
  if (!any(grepl("\r", x, fixed = TRUE, useBytes = TRUE))) return(x)
  enc <- Encoding(x)
  out <- gsub("\r\n?", "\n", x, perl = TRUE, useBytes = TRUE)
  Encoding(out) <- enc
  out
}

#' `strsplit(x, pattern, perl = TRUE)[[1]]` for one string, in time in
#' proportion to its length.
#'
#' strsplit() with a Perl pattern starts again on what is left after each
#' piece, and took time in proportion to the length times the number of
#' pieces: 16,000 paragraphs took six seconds to find, and a long block as
#' long to cut into sentences. The places are marked in one pass with gsub()
#' instead, which also keeps what comes before each place in view of a
#' look-behind, and the marks are split on as bytes. A string that already
#' holds the mark is split the old way.
#' @noRd
split_perl <- function(x, pattern) {
  if (is.na(x) || grepl("\u0004", x, fixed = TRUE, useBytes = TRUE)) {
    return(strsplit(x, pattern, perl = TRUE)[[1]])
  }
  out <- strsplit(gsub(pattern, "\u0004", x, perl = TRUE), "\u0004", fixed = TRUE,
                  useBytes = TRUE)[[1]]
  # Split as bytes, the pieces come back unlabelled.
  if (identical(Encoding(x), "latin1")) {
    Encoding(out) <- "latin1"
    out
  } else mark_utf8(out)
}

#' Split text into words, dropping the empty leading token that
#' `strsplit(" a", "\\s+")` produces.
#' @noRd
words_of <- function(text) {
  text <- as_chr1(text)
  if (!has_visible(text)) return(character(0))
  if (validUTF8(text)) {
    w <- unlist(strsplit(text, "[[:space:]]+"), use.names = FALSE)
    return(w[nzchar(w)])
  }
  # Bytes that are not valid UTF-8 are split as bytes, at the ASCII spaces: a
  # regex reading them as characters stops the call, and R 4.1's strsplit()
  # does not split such a string even when told to read bytes.
  bytes <- charToRaw(text)
  space <- bytes %in% as.raw(c(9:13, 32L))
  vapply(split(bytes[!space], cumsum(space)[!space]), rawToChar, "", USE.NAMES = FALSE)
}

#' Cosine similarity between two numeric vectors. Returns 0 (not NaN) for
#' zero-norm inputs.
#'
#' Vectors of different lengths raise `hr_dim_mismatch`. Both used to be cut
#' to the shorter length, so a 512-dimension lexical vector against a
#' 1536-dimension API one gave a plausible score from two unrelated spaces,
#' and retrieval ranked on it without a word.
#' @noRd
cosine_similarity <- function(a, b) {
  if (is.null(a) || is.null(b)) return(0)
  check_same_dim(length(a), length(b))
  n <- length(a)
  if (n == 0L) return(0)
  a <- as.numeric(a); b <- as.numeric(b)
  da <- sqrt(sum(a * a)); db <- sqrt(sum(b * b))
  if (!is.finite(da) || !is.finite(db) || da == 0 || db == 0) return(0)
  as.numeric(sum(a * b) / (da * db))
}

#' Stop with `hr_dim_mismatch` unless two vector lengths agree.
#' @noRd
check_same_dim <- function(n_a, n_b) {
  if (n_a != n_b) {
    gr_abort(sprintf(paste0("Cannot compare vectors of %d and %d dimensions: they come from ",
                            "different embedding spaces."), n_a, n_b),
             class = "hr_dim_mismatch", dims = c(n_a, n_b))
  }
  invisible(TRUE)
}

#' Generate a run identifier without touching the global RNG stream.
#'
#' The previous code called `set.seed()` inside `compute_embedding()`, silently
#' destroying reproducibility of anything else in the user's session. Nothing in
#' this package may call `set.seed()`; where randomness is needed, use a
#' local, restored RNG (see `with_private_rng()`).
#'
#' Two ids made in the same millisecond were told apart only by the clock
#' going into the hash, which R before 4.3 turned into text to the whole
#' second; and the counter meant to separate them was never counted. Two
#' clients built back to back then shared a `.client_id`, the identity the
#' response cache keys on, and one was served the other's answers. The counter
#' now goes up on every call, so no two ids of a session hash the same input.
#' `now` is for tests.
#' @noRd
gr_new_id <- function(prefix = "run", now = Sys.time()) {
  hr_state$counter <- (hr_state$counter %||% 0) + 1
  paste0(prefix, "_", format(now, "%Y%m%d%H%M%OS3"), "_",
         substr(gr_hash(list(format(now, "%Y%m%d%H%M%OS6"), Sys.getpid(), hr_state$counter)),
                1, 6))
}

#' A `bit64::integer64` vector as ordinary numbers, or as text when one is past
#' 15 digits, which a double may round; anything else as it is.
#'
#' data.table, readr and database drivers return whole numbers in this class.
#' is.numeric() is TRUE for it, but the values are stored in the bits of a
#' double, so arithmetic that does not know the class reads 1 as 5e-324. The
#' bits are read here, so 'bit64' need not be installed.
#' @noRd
plain_int64 <- function(v) {
  if (!inherits(v, "integer64")) return(v)
  nm <- names(v)
  bits <- readBin(writeBin(as.double(unclass(v)), raw(), endian = "little"), "integer",
                  n = 2L * length(v), size = 4L, endian = "little")
  # readBin() gives the lowest 32-bit integer as NA.
  bits <- as.double(bits)
  bits[is.na(bits)] <- -2^31
  odd <- seq_along(v) * 2L - 1L
  low <- bits[odd]
  low[low < 0] <- low[low < 0] + 2^32
  high <- bits[odd + 1L]
  # The lowest 64-bit value is the class's NA.
  gone <- high == -2^31 & low == 0
  out <- high * 2^32 + low
  if (any(abs(out[!gone]) >= 1e15)) {
    # Digits by halves, each exact in a double: the last six, and the rest.
    neg <- high < 0
    h <- ifelse(neg, -high - 1, high)
    l <- ifelse(neg, 2^32 - low, low)
    part <- h * 967296 + l
    top <- h * 4294 + floor(part / 1e6)
    last <- part - floor(part / 1e6) * 1e6
    txt <- ifelse(top > 0, sprintf("%.0f%06.0f", top, last), sprintf("%.0f", last))
    out <- ifelse(neg, paste0("-", txt), txt)
  }
  out[gone] <- NA
  dim(out) <- dim(v)
  if (is.null(dim(v))) names(out) <- nm else dimnames(out) <- dimnames(v)
  out
}

#' A `bit64::integer64` vector of quantities as ordinary numbers, whatever its
#' size; anything else as it is. For ids and labels use int64_text() or
#' plain_int64(), which keep every digit.
#' @noRd
int64_numbers <- function(v) {
  if (!inherits(v, "integer64")) return(v)
  v <- plain_int64(v)
  storage.mode(v) <- "double"
  v
}

#' A `bit64::integer64` vector of ids as text with every digit; anything else
#' as it is.
#' @noRd
int64_text <- function(v) {
  if (!inherits(v, "integer64")) return(v)
  stats::setNames(split_id_text(v), names(v))
}

#' A data frame with its `bit64::integer64` columns as plain_int64() gives
#' them. Done before rows are taken: with 'bit64' not loaded, `[` drops the
#' class and leaves the raw bits.
#' @noRd
int64_columns <- function(df) {
  for (i in which(vapply(df, inherits, logical(1), "integer64"))) df[[i]] <- plain_int64(df[[i]])
  df
}

#' Arguments and columns that hold amounts, so a 64-bit integer there stays a
#' number however large it is. Anything else may be an id, whose digits count.
#' @noRd
.int64_amounts <- c("spent_usd", "usd", "seconds", "tokens", "tokens_in", "tokens_out", "tokens_cached",
                    "tokens_reasoning", "calls", "steps", "denials", "max_usd", "run_usd", "max_cost_usd",
                    "max_calls", "max_tokens_total", "input_tokens", "output_tokens", "cached_input_tokens")

#' `v` with every `bit64::integer64` vector in it as ordinary numbers: the
#' vector itself, the columns of a data frame and the entries of a plain list,
#' at any depth. One past 15 digits gives text, unless its name is among the
#' amounts. An object the package or another one built is left as it is: a hash
#' it carries is of its content. What holds no such vector comes back
#' unchanged.
#' @noRd
plain_values <- function(v, amounts = NULL, name = "", depth = 0L) {
  if (inherits(v, "integer64")) {
    return(if (name %in% c(.int64_amounts, amounts)) int64_numbers(v) else plain_int64(v))
  }
  if (!is.list(v) || depth > 16L || (is.object(v) && !inherits(v, c("data.frame", "AsIs")))) return(v)
  parts <- unclass(v)
  nms <- names(parts) %||% rep("", length(parts))
  hit <- FALSE
  for (i in which(vapply(parts, function(e) is.list(e) || inherits(e, "integer64"), NA))) {
    new <- plain_values(parts[[i]], amounts, nms[[i]], depth + 1L)
    if (identical(new, parts[[i]])) next
    parts[[i]] <- new
    hit <- TRUE
  }
  if (!hit) return(v)
  oldClass(parts) <- oldClass(v)
  parts
}

#' A JSON schema with its 64-bit integers as numbers: one past 15 digits keeps
#' its class, for body_values() to send every digit of it, where plain_values()
#' would make it text. A schema that holds none comes back unchanged.
#' @noRd
plain_schema <- function(schema) {
  if (identical(plain_values(schema), schema)) schema else body_values(schema, digits = FALSE)
}

#' plain_values() for the settings of an arm or a step, where one that is itself
#' a JSON schema is to reach the model as plain_schema() has it.
#' @noRd
plain_params <- function(params) {
  out <- plain_values(params)
  if (identical(out, params)) return(params)
  is_schema <- function(v) {
    is.list(v) && !is.object(v) &&
      (is.list(v[["properties"]]) || identical(v[["type"]], "object") || identical(v[["type"]], "array"))
  }
  for (i in which(vapply(unclass(params), is_schema, NA))) out[i] <- list(plain_schema(params[[i]]))
  out
}

#' The door of an export that takes data: called as its first line, it puts
#' each argument the caller gave through plain_values(). With 'bit64' not
#' loaded, `[`, unlist() and as.numeric() read a 64-bit integer as a tiny
#' fraction, so it is made an ordinary number before any of them sees it. An
#' argument that was left out, or that holds no such number, is not touched.
#' `amounts` names the arguments and columns, besides the usual ones, that are
#' quantities and not ids; `skip` those the function converts itself.
#' @noRd
plain_args <- function(amounts = NULL, skip = NULL, env = parent.frame()) {
  for (k in setdiff(ls(env, all.names = TRUE, sorted = FALSE), c("...", skip))) {
    if (eval(call("missing", as.name(k)), env)) next
    old <- get(k, envir = env, inherits = FALSE)
    if (!is.list(old) && !inherits(old, "integer64")) next
    new <- plain_values(old, amounts, k)
    if (!identical(new, old)) assign(k, new, envir = env)
  }
  invisible(NULL)
}

#' Whether any of these cluster names is NA or blank text. An unfilled cell of a
#' sheet names no cluster, and read as a name it made one cluster of every item
#' whose cluster is unknown, which narrows an interval for no reason.
#' @noRd
unnamed_cluster <- function(v) {
  anyNA(v) || ((is.character(v) || is.factor(v)) && any(!has_visible(as.character(v))))
}

#' Labels with a blank text one as NA. read.csv() leaves an unfilled cell of a
#' text column as "", which is no more a label than NA is.
#' @noRd
blank_label_na <- function(v) {
  if (is.factor(v)) {
    levels(v)[!has_visible(levels(v))] <- NA
  } else if (is.character(v)) {
    v[!has_visible(v)] <- NA
  }
  v
}

#' Run an expression with a private RNG stream, restoring the caller's state.
#'
#' The generators are R's defaults, whatever RNGkind() the session has, so a
#' seed gives the same draw in every session. A session with no state yet has
#' only its kinds, and they are put back too. A number past the range set.seed()
#' takes is refused with a class.
#' @noRd
with_private_rng <- function(seed, expr) {
  if (is.numeric(seed) && length(seed) == 1L && !is.na(seed) && abs(seed) > .Machine$integer.max) {
    gr_abort(sprintf("A seed must be one number from -%d to %d.", .Machine$integer.max,
                     .Machine$integer.max), class = "gr_bad_setting")
  }
  kinds <- RNGkind()
  had <- exists(".Random.seed", envir = globalenv(), inherits = FALSE)
  old <- if (had) get(".Random.seed", envir = globalenv(), inherits = FALSE) else NULL
  on.exit({
    suppressWarnings(RNGkind(kinds[1], kinds[2], kinds[3]))
    if (had) assign(".Random.seed", old, envir = globalenv())
    else if (exists(".Random.seed", envir = globalenv(), inherits = FALSE)) {
      rm(".Random.seed", envir = globalenv())
    }
  }, add = TRUE)
  set.seed(seed, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
  force(expr)
}

#' A path expressed relative to a directory, or NA when it is not under it.
#'
#' Both sides are normalised first: a root given as "~/docs" or with a trailing
#' slash must still match a path that `list.files()` returned in full.
#' @noRd
relative_path <- function(path, root) {
  np <- tryCatch(normalizePath(path, winslash = "/", mustWork = FALSE),
                 error = function(e) NA_character_)
  nr <- tryCatch(normalizePath(root, winslash = "/", mustWork = FALSE),
                 error = function(e) NA_character_)
  if (is.na(np) || is.na(nr)) return(NA_character_)
  nr <- sub("/+$", "", nr)
  # `startsWith(np, nr)` alone would match /docs-old against a root of /docs.
  # The separator has to be there.
  if (!startsWith(np, paste0(nr, "/"))) return(NA_character_)
  sub("^/+", "", substring(np, nchar(nr) + 1L))
}

#' @noRd
format_bytes <- function(b) {
  if (!length(b) || is.na(b)) return("unknown size")
  u <- c("B", "KB", "MB", "GB", "TB"); i <- 1L
  while (b >= 1024 && i < length(u)) { b <- b / 1024; i <- i + 1L }
  sprintf("%.1f %s", b, u[i])
}

#' Key shapes masked in stored and printed copies under
#' hr_options(mask_secrets = TRUE), as Perl regular expressions: OpenAI and
#' Anthropic keys, GitHub tokens, AWS access key ids, Google API keys, Slack
#' tokens, Hugging Face tokens, JSON web tokens and the token after "Bearer ".
#' Each needs enough characters after its prefix that ordinary words do not
#' match.
#' @noRd
.hr_secret_patterns <- c(
  "(?<![A-Za-z0-9_-])sk-[A-Za-z0-9_-]{20,}",
  "(?<![A-Za-z0-9_])gh[pousr]_[A-Za-z0-9]{30,}",
  "(?<![A-Za-z0-9_])github_pat_[A-Za-z0-9_]{20,}",
  "(?<![A-Za-z0-9])AKIA[0-9A-Z]{16}(?![0-9A-Za-z])",
  "(?<![A-Za-z0-9_-])AIza[0-9A-Za-z_-]{35}",
  "(?<![A-Za-z0-9])xox[abposr]-[A-Za-z0-9-]{10,}",
  "(?<![A-Za-z0-9_])hf_[A-Za-z0-9]{30,}",
  "(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}",
  "(?<=[Bb]earer )[A-Za-z0-9._~+/=-]{20,}")

#' What a masked string is replaced with.
#' @noRd
.hr_secret_marker <- "<masked>"

#' Replace key-shaped strings in `text` with the marker: each value in
#' `values` of 8 characters or more, as it is and as JSON text writes it, then each of
#' .hr_secret_patterns. Returns the text and how many were replaced.
#'
#' Matching needs valid UTF-8: on a string with one stray byte gregexpr()
#' finds nothing and only warns, and gsub() stops. Raw program output can
#' hold any byte, so the text and the values are made valid first
#' (mask_valid_utf8()), and a string in which something was masked comes back
#' in that valid form. With nothing to mask the text is returned as given.
#' A value that holds a stray byte is matched in that hex-code form, so text
#' that already spells the value with the hex code written out is masked too.
#' @noRd
mask_secrets <- function(text, values = character(0)) {
  if (!is.character(text) || !length(text)) return(list(text = text, n = 0L))
  given <- text
  text <- mask_valid_utf8(text)
  values <- mask_valid_utf8(as.character(values))
  n <- 0L
  count <- function(x, pat, fixed) {
    hits <- gregexpr(pat, x, fixed = fixed, perl = !fixed)
    # An NA string has no match; gregexpr() gives it NA.
    sum(vapply(hits, function(h) sum(h > 0L, na.rm = TRUE), integer(1)))
  }
  values <- unique(unlist(lapply(as.character(values), secret_forms), use.names = FALSE))
  values <- values[!is.na(values) & nchar(values) >= 8L]
  # Longest first, so a value that holds another is replaced whole.
  for (v in values[order(-nchar(values))]) {
    k <- count(text, v, TRUE)
    if (k) {
      n <- n + k
      text <- gsub(v, .hr_secret_marker, text, fixed = TRUE)
    }
  }
  for (p in .hr_secret_patterns) {
    k <- count(text, p, FALSE)
    if (k) {
      n <- n + k
      text <- gsub(p, .hr_secret_marker, text, perl = TRUE)
    }
  }
  if (!n) return(list(text = given, n = 0L))
  list(text = text, n = as.integer(n))
}

#' Text as valid UTF-8, for matching: a string marked latin1 or in the native
#' encoding is converted, and a byte that is still not UTF-8 is written as
#' its hex code in angle brackets, such as `<ff>`, so it stays visible and
#' cannot join the text on either side of it into something new. NA stays
#' NA, and names and dimensions are kept.
#' @noRd
mask_valid_utf8 <- function(text) {
  if (!is.character(text) || !length(text)) return(text)
  at <- attributes(text)
  # Convert only what needs it: a string marked latin1, or one that is not
  # valid UTF-8 as it stands. Unmarked text that is already valid UTF-8 (raw
  # program output) is left alone; enc2utf8() would read it in the native
  # encoding, and in a C locale that turns each of its bytes into a hex code.
  # In a C locale there is no native encoding to read a stray byte in: Linux
  # writes out every byte of the string as a code, Windows guesses a letter.
  native <- !Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")
  conv <- !is.na(text) & (Encoding(text) == "latin1" | (native & !validUTF8(text)))
  text[conv] <- enc2utf8(text[conv])
  bad <- !is.na(text) & !validUTF8(text)
  if (any(bad)) {
    fixed <- iconv(text[bad], "UTF-8", "UTF-8", sub = "byte")
    # iconv() gives NA only when it could not convert at all: keep nothing
    # of such a string, so no part of it is stored unmasked.
    fixed[is.na(fixed)] <- ""
    text[bad] <- fixed
  }
  attributes(text) <- at
  text
}

#' The credential variables whose values a request must never carry: those
#' command_hidden_env() takes for credentials, one a keep list shows to
#' programs too, with values of 8 characters or more. A named character
#' vector, name to value.
#' @noRd
outbound_secret_values <- function() {
  vals <- attr(command_hidden_env(), "credentials")
  vals <- vals[!is.na(vals) & nchar(vals, type = "bytes") >= 8L]
  vals
}

#' Credentials found in text
#'
#' `hr_secrets_found()` says which credential variables have their values in
#' `text`: the variables command steps hide as credentials (see
#' [hr_step_command()]), such as `OPENAI_API_KEY`, with values of 8
#' characters or more. One that `hr_options(command_env_keep = )` shows to
#' programs is still looked for. It returns their names, never their values, so a
#' caller can refuse to deliver output that carries one. It looks for the
#' value as it is and as JSON text writes it (a quote, a backslash or a line
#' break escaped): one changed on the way otherwise (base64, URL encoding,
#' split across lines) is not found, so it is a last check, not a security
#' boundary.
#'
#' @param text A character vector.
#' @return The names of the variables found, sorted; `character(0)` when none.
#' @seealso [hr_options()] (`secret_guard`, `mask_secrets`),
#'   `vignette("agent-safety")`, section "Secrets"
#' @family harness
#' @export
#' @examples
#' hr_secrets_found("no key here")
#' if (requireNamespace("withr", quietly = TRUE)) {
#'   withr::with_envvar(c(OPENAI_API_KEY = "sk-not-a-real-key-123"), {
#'     hr_secrets_found(c("ok", "the key is sk-not-a-real-key-123"))
#'   })
#' }
hr_secrets_found <- function(text) {
  if (is.null(text)) return(character(0))
  if (!is.character(text)) {
    gr_abort("`text` must be a character vector.", class = "gr_bad_setting")
  }
  vals <- outbound_secret_values()
  text <- readable_utf8(text[!is.na(text)])
  if (!length(vals) || !length(text)) return(character(0))
  hit <- vapply(vals, function(v) {
    any(vapply(secret_forms(v), function(f) {
      any(grepl(f, text, fixed = TRUE, useBytes = TRUE))
    }, logical(1)))
  }, logical(1))
  sort(unique(names(vals)[hit]))
}

#' Refuse a request that carries the value of a credential variable. The
#' error names the variables, never the values.
#'
#' It reads message content, tool calls, tool definitions, the JSON schema
#' and its name, and `extra`: any list of further body fields, such as the
#' call's extra fields and the client's `extra_body`. A value is looked for
#' as it is and as JSON text writes it (a quote, a backslash or a line break
#' escaped), and tool-call arguments are also read decoded.
#' @noRd
outbound_secret_check <- function(messages, tools = NULL, schema = NULL, schema_name = NULL,
                                  extra = NULL) {
  vals <- outbound_secret_values()
  if (!length(vals)) return(invisible(NULL))
  parts <- list()
  parts[["the messages"]] <- unlist(lapply(messages, function(m) {
    c(as_chr1(m$content, ""), m[["tool_call_id", exact = TRUE]],
      unlist(lapply(m[["tool_calls", exact = TRUE]] %||% list(), function(cl) {
        c(cl$id, cl$name, secret_list_texts(cl$arguments), secret_json_decoded(cl$arguments))
      })), m[["thinking", exact = TRUE]]$json,
      secret_json_decoded(m[["thinking", exact = TRUE]]$json))
  }), use.names = FALSE)
  if (!is.null(tools)) {
    parts[["the tools"]] <- unlist(lapply(tools, function(t) {
      c(as_chr1(t$name, ""), as_chr1(t$description, ""), secret_list_texts(t$parameters))
    }), use.names = FALSE)
  }
  parts[["the schema"]] <- c(secret_list_texts(schema), secret_list_texts(schema_name))
  parts[["the extra body fields"]] <- secret_list_texts(extra)
  # One row per part of the request, one column per value.
  hit <- vapply(vals, function(v) {
    forms <- secret_forms(v)
    vapply(parts, function(texts) {
      texts <- as.character(texts)
      texts <- readable_utf8(texts[!is.na(texts)])
      any(vapply(forms, function(f) any(grepl(f, texts, fixed = TRUE, useBytes = TRUE)),
                 logical(1)))
    }, logical(1))
  }, logical(length(parts)))
  hit <- matrix(hit, nrow = length(parts))
  if (any(hit)) {
    held <- names(parts)[rowSums(hit) > 0]
    gr_abort(sprintf(paste0("The request carries the value of %s, so it was not sent. It is in ",
                            "%s. Remove the secret from there, or turn off ",
                            "hr_options(secret_guard).%s"),
                     paste(sort(unique(names(vals)[colSums(hit) > 0])), collapse = ", "),
                     paste(held, collapse = " and "),
                     if ("the extra body fields" %in% held) {
                       " A key a gateway asks for belongs in `api_key` or `headers` of hr_client()."
                     } else ""),
             class = c("hr_secret_outbound", "gr_bad_setting"))
  }
  invisible(NULL)
}

#' Every string a request field holds, for outbound_secret_check(): the
#' values and the names of a nested list, at any depth. A value that is not
#' text (a function, an environment) holds none.
#' @noRd
secret_list_texts <- function(x) {
  if (is.null(x)) return(character(0))
  if (is.list(x)) {
    return(c(names(x), unlist(lapply(x, secret_list_texts), use.names = FALSE)))
  }
  if (!is.atomic(x)) return(character(0))
  c(names(x), as.character(x))
}

#' The strings inside JSON text, decoded, for outbound_secret_check(). Only
#' text with a backslash is decoded: without one, a value in it reads the
#' same as it does raw. Text that is not JSON gives nothing.
#' @noRd
secret_json_decoded <- function(x) {
  if (!is.character(x)) return(character(0))
  x <- x[!is.na(x) & grepl("\\", x, fixed = TRUE)]
  unlist(lapply(x, function(s) {
    tryCatch(secret_list_texts(jsonlite::parse_json(mark_utf8(s), simplifyVector = FALSE)),
             error = function(e) character(0))
  }), use.names = FALSE)
}

#' A value as JSON text writes it, without the outer quotes.
#' @noRd
secret_json_escaped <- function(v) {
  tryCatch({
    j <- as.character(jsonlite::toJSON(readable_utf8(v), auto_unbox = TRUE))
    substr(j, 2L, nchar(j) - 1L)
  }, error = function(e) v)
}

#' The forms a credential's value is looked for in: as it is, and as JSON
#' text writes it when that differs.
#' @noRd
secret_forms <- function(v) if (is.na(v)) v else unique(c(v, secret_json_escaped(v)))

#' Mask every string in a nested list as mask_secrets() does: the values, and
#' the text a value carries as an attribute that JSON writes, which is its
#' names, the row names of a data frame, the levels of a factor and the slots
#' of an S4 object. Returns the list and how many were replaced.
#'
#' Two names, or two row names, of one value that both become the marker are
#' numbered, so a JSON object made from it has no key twice. Two levels
#' become one, as two strings of a character vector read alike once masked.
#' A masked level counts once for each value that has it, as in the JSON.
#'
#' A trace repeats its text: every message is in the prompt of every later
#' request. So the distinct strings are scanned once, and only the ones
#' that hold a secret are masked one at a time for the count.
#' @noRd
mask_secrets_walk <- function(x) {
  # attr() and not names(), which a date-time list answers with its times'.
  own_names <- function(v) if (is.list(v) || is.atomic(v)) attr(v, "names", exact = TRUE)
  row_names <- function(v) {
    nms <- if (is.data.frame(v)) attr(v, "row.names", exact = TRUE)
    if (is.character(nms)) nms
  }
  # A pointer or an environment is changed in place, and neither is written.
  slots <- function(v) {
    if (isS4(v) && !typeof(v) %in% c("closure", "environment", "externalptr", "weakref")) {
      setdiff(names(attributes(v)), "class")
    }
  }
  # Build the tree once. Appending each message to a shared list
  # copies the growing list for every turn of a long conversation.
  collect <- function(v) {
    if (is.atomic(v) && is.null(attributes(v))) return(if (is.character(v)) v)
    held <- if (is.character(v)) as.vector(v) else if (is.list(v)) lapply(unclass(v), collect)
    # Most of a trace is plain lists, which have names at most.
    if (!is.object(v)) return(list(own_names(v), held))
    list(own_names(v), row_names(v), if (is.factor(v)) levels(v),
         lapply(slots(v), function(s) collect(attr(v, s, exact = TRUE))), held)
  }
  leaves <- unlist(collect(x), use.names = FALSE)
  if (!length(leaves)) return(list(value = x, n = 0L))
  # match() holds two strings equal when they are the same text in two
  # encodings; mask_secrets() gives those the same result.
  uniq <- unique(leaves)
  all <- mask_secrets(uniq)
  if (all$n == 0L) return(list(value = x, n = 0L))
  secret <- uniq[which(all$text != mask_valid_utf8(uniq))]
  each <- lapply(secret, mask_secrets)
  masked <- vapply(each, function(m) m$text, "")
  count <- vapply(each, function(m) m$n, 1L)
  # How many secrets each string holds.
  held <- function(s) {
    at <- match(s, secret, nomatch = 0L)
    k <- integer(length(at))
    k[at > 0L] <- count[at]
    k
  }
  n <- 0L
  # Names with the ones that hold a secret masked, or NULL when none does.
  mask_labels <- function(nms) {
    k <- held(nms)
    hit <- which(k > 0L)
    if (!length(hit)) return(NULL)
    n <<- n + sum(k)
    new <- make.unique(c(nms[-hit], masked[match(nms[hit], secret)]), sep = " ")
    nms[hit] <- new[length(nms) - length(hit) + seq_along(hit)]
    nms
  }
  mask_levels <- function(v) {
    new <- levels(v)
    k <- held(new)
    hit <- which(k > 0L)
    if (!length(hit)) return(v)
    n <<- n + sum(k[hit] * pmax(tabulate(v, length(new))[hit], 1L))
    new[hit] <- masked[match(new[hit], secret)]
    levels(v) <- new
    v
  }
  walk <- function(v) {
    at <- attributes(v)
    if (is.character(v)) {
      hit <- held(as.vector(v))
      if (any(hit > 0L)) {
        n <<- n + sum(hit)
        # As mask_secrets() on the whole vector: once one string is masked,
        # the others come back as valid UTF-8.
        out <- mask_valid_utf8(as.vector(v))
        hit <- hit > 0L
        out[hit] <- masked[match(as.vector(v)[hit], secret)]
        attributes(out) <- at
        v <- if (isS4(v)) asS4(out) else out
      }
    } else if (is.list(v)) {
      out <- lapply(unclass(v), walk)
      attributes(out) <- at
      v <- if (isS4(v)) asS4(out) else out
    } else if (is.factor(v)) {
      v <- mask_levels(v)
    }
    if (is.null(at)) return(v)
    if (!is.null(nms <- mask_labels(own_names(v)))) attr(v, "names") <- nms
    if (!is.object(v)) return(v)
    if (!is.null(nms <- mask_labels(row_names(v)))) attr(v, "row.names") <- nms
    for (s in slots(v)) attr(v, s) <- walk(attr(v, s, exact = TRUE))
    v
  }
  out <- walk(x)
  list(value = out, n = as.integer(n))
}

#' Whether a path is a link: "none", "link", or "broken" when it leads nowhere
#'
#' Sys.readlink() reads no link on Windows, and file.exists() says a broken
#' one exists, and that one made to a folder is a folder. There a link is told
#' by its resolved name, which is not its name in its resolved folder, and a
#' broken one by having no size and not opening, or, as a folder, by listing
#' nothing, not even itself.
#' @param path One path.
#' @noRd
path_link <- function(path, windows = .Platform$OS.type == "windows") {
  if (!windows) {
    to <- Sys.readlink(path)
    if (is.na(to) || !nzchar(to)) return("none")
    return(if (file.exists(path)) "link" else "broken")
  }
  names <- tolower(list_files(dirname(path), all.files = TRUE, no.. = TRUE))
  if (!tolower(basename(path)) %in% names) return("none")
  if (!file.exists(path)) return("broken")
  if (dir.exists(path)) {
    if (!length(list_files(path, all.files = TRUE))) return("broken")
  } else if (!isTRUE(file.size(path) > 0)) {
    opens <- tryCatch({
      readBin(path, "raw", 1L)
      TRUE
    }, error = function(e) FALSE, warning = function(w) FALSE)
    if (!opens) return("broken")
  }
  resolve <- function(p) normalizePath(p, winslash = "/", mustWork = FALSE)
  here <- paste0(sub("/$", "", resolve(dirname(path))), "/", basename(path))
  if (tolower(resolve(path)) == tolower(here)) "none" else "link"
}

#' tolower() for text of any script. On Windows tolower() turns every
#' character past U+FFFF into the same one, so there those are kept apart
#' from it and come back as they are.
#' @noRd
lower_plain <- function(x, windows = .Platform$OS.type == "windows") {
  if (!windows || !is.character(x)) return(tolower(x))
  far <- which(!is.na(x) & validUTF8(x) & grepl("[\\xF0-\\xF4]", x, perl = TRUE, useBytes = TRUE))
  out <- tolower(replace(x, far, ""))
  for (i in far) {
    cp <- utf8ToInt(mark_utf8(x[[i]]))
    near <- cp <= 0xFFFFL
    if (any(near)) {
      low <- utf8ToInt(tolower(intToUtf8(cp[near])))
      if (length(low) == sum(near)) cp[near] <- low
    }
    out[i] <- intToUtf8(cp)
  }
  out
}

#' `code` with file names as UTF-8. R on Windows writes every name in the
#' session's encoding when it lists a folder, makes a temporary name or starts a
#' program: in a C locale that garbles a name that is not ASCII, or refuses it,
#' and a listing stops at a letter Latin-1 lacks. So there, and only there, the
#' locale is UTF-8 while `code` runs.
#' @noRd
utf8_names <- function(code) {
  old <- Sys.getlocale("LC_CTYPE")
  if (.Platform$OS.type != "windows" || !old %in% c("C", "POSIX")) return(code)
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  suppressWarnings(Sys.setlocale("LC_CTYPE", ".UTF-8"))
  code
}

#' list.files() and list.dirs() for names of any script, see utf8_names().
#' @noRd
list_files <- function(..., list = list.files) { # checked: the one place
  names <- utf8_names(list(...))
  if (.Platform$OS.type == "windows" && Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")) Encoding(names) <- "UTF-8"
  names
}

#' `x` quoted for the shell, for system2(). In a C locale each byte that is not
#' ASCII is written as a code that `printf` in the shell turns back into the byte:
#' R refuses a command that holds the byte itself, with a mark or, from R 4.5 on,
#' without one. Everywhere else this is shQuote().
#' @noRd
shell_arg <- function(x) {
  if (.Platform$OS.type == "windows" || !Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")) return(shQuote(x))
  latin <- Encoding(x) == "latin1"
  if (any(latin)) x[latin] <- enc2utf8(x[latin])
  Encoding(x) <- "unknown"
  plain <- shQuote(x)
  # Not shQuote() for the others: it puts all in double quotes once one has a single one.
  vapply(seq_along(x), function(k) {
    b <- charToRaw(paste0("'", gsub("'", "'\\''", x[k], fixed = TRUE, useBytes = TRUE), "'"))
    high <- b > as.raw(0x7fL)
    if (!any(high)) return(plain[k])
    run <- rle(high)
    end <- cumsum(run$lengths)
    paste(vapply(seq_along(end), function(i) {
      at <- b[(end[i] - run$lengths[i] + 1L):end[i]]
      if (!run$values[i]) return(rawToChar(at))
      paste0("'\"$(printf '", paste(sprintf("\\%03o", as.integer(at)), collapse = ""), "')\"'")
    }, ""), collapse = "")
  }, "", USE.NAMES = FALSE)
}

#' Open a file in the browser. In a C locale R refuses to start a program with a
#' letter that is not ASCII in its command, so such a path goes as a file address
#' that is all ASCII.
#' @noRd
open_in_browser <- function(path) {
  c_locale <- .Platform$OS.type != "windows" && Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")
  b <- charToRaw(path)
  if (c_locale && any(b > as.raw(0x7fL))) {
    kept <- b %in% charToRaw("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/._~-")
    path <- paste0("file://", paste(ifelse(kept, rawToChar(b, multiple = TRUE), sprintf("%%%02X", as.integer(b))),
                                    collapse = ""))
  }
  utils::browseURL(path) # checked: ASCII by now in a C locale
}

#' system2() with `args` quoted already, for every program this layer starts. In a
#' C locale R refuses a letter that is not ASCII in the program's own path, in a
#' file its output goes to and in the file system2() writes `input` to as well, so
#' those go into the command as shell_arg() writes them.
#' @noRd
run_program <- function(command, args = character(), stdout = "", stderr = "", input = NULL, ...) {
  plain <- function(x) !is.character(x) || !any(charToRaw(x) > as.raw(0x7fL))
  if (.Platform$OS.type == "windows" || !Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")) {
    return(utf8_names(
      system2(command, args, stdout = stdout, stderr = stderr, input = input, ...) # checked: the one place
    ))
  }
  if (!plain(command)) {
    args <- c(shell_arg(command), args)
    command <- "env"
  }
  if (!is.null(input)) {
    from <- tempfile("hr-input-")
    on.exit(unlink(from, expand = FALSE), add = TRUE)
    writeLines(input, from)
    args <- c(args, "<", shell_arg(from))
  }
  if (!plain(stderr)) {
    args <- c(args, if (identical(stdout, stderr)) "2>&1" else c("2>", shell_arg(stderr)))
    stderr <- ""
  }
  if (!plain(stdout)) {
    # Before "2>&1", which sends messages to where the output goes by then.
    args <- c(">", shell_arg(stdout), args)
    stdout <- ""
  }
  system2(command, args, stdout = stdout, stderr = stderr, ...) # checked: the one place
}

#' The path of a program, "" where there is none. Sys.which() starts a program
#' itself, so in a C locale it cannot look for a name that is not ASCII.
#' @noRd
find_program <- function(name) {
  if (.Platform$OS.type == "windows" || !Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX") ||
      !any(charToRaw(name) > as.raw(0x7fL))) {
    return(utf8_names(unname(Sys.which(name)))) # checked: the one place
  }
  if (Encoding(name) == "latin1") name <- enc2utf8(name)
  Encoding(name) <- "unknown"
  dirs <- strsplit(Sys.getenv("PATH"), ":", fixed = TRUE)[[1L]]
  at <- if (grepl("/", name, fixed = TRUE, useBytes = TRUE)) name else file.path(dirs, name)
  at <- at[file.access(at, 1L) == 0L & !dir.exists(at)]
  if (length(at)) at[1L] else ""
}

#' A new name in `dir`, as tempfile(tmpdir = ) gives it. In a C locale that one
#' refuses a folder whose name is not ASCII, so only the last part of the name
#' comes from tempfile().
#' @noRd
temp_path <- function(pattern, dir, fileext = "") {
  repeat {
    path <- file.path(dir, basename(tempfile(pattern, fileext = fileext)))
    if (!file.exists(path)) return(path)
  }
}
