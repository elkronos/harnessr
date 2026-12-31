# core-util-hash.R: stable hashes of R values, for cache keys.

#' Deterministic content hash, with a pure-R fallback when digest is absent.
#'
#' xxhash64 of the serialised parts, with the package's functions named as
#' readgpt's (see env_identity()). Frozen: the old response-cache and replay
#' keys in core-legacy-keys.R are made with it, and so are the keys that have
#' not yet moved to hr_hash() (the ingest cache, the embedding cache, the
#' corpus store). Changing it would orphan every one of them. Never returns NA.
#' An integer64 goes in with every digit, the text it always had with 'bit64'
#' loaded: a key made without it was of the raw bits, rounded, so two large ids
#' shared one and a later session missed it. Such an entry is made again once.
#' @noRd
gr_hash <- function(x) {
  s <- with_plain_numbers(paste(hash_parts(x, exact = FALSE), collapse = "\u0001"))
  if (requireNamespace("digest", quietly = TRUE)) {
    return(digest::digest(s, algo = "xxhash64"))
  }
  hash_fallback(s)
}

#' Evaluate `expr` with numbers written as R writes them by default.
#'
#' as.character(), format() and deparse() follow `options(OutDec)` and
#' `options(scipen)`: 0.35 became "0,35" and 1e+05 became "100000". A key is
#' made from that text, so a session that set either option found nothing a
#' session without it had cached or recorded. Both options are put back.
#' @noRd
with_plain_numbers <- function(expr) {
  old <- options(OutDec = ".", scipen = 0)
  on.exit(options(old))
  force(expr)
}

#' The options a number is written by in a new session. A function that words a
#' sentence to be stored or reported sets them for its length, so that the
#' sentence is the same in every session; `digits` is what format() reads.
#' @noRd
.hr_number_options <- list(OutDec = ".", scipen = 0, digits = 7)

#' A stable hash of an R value
#'
#' The SHA-256 hash, as 64 hex digits, of a deterministic serialisation of
#' `x` that carries names at every depth. The same value gives the same hash
#' in every session, on every platform and in every locale, so it can name a
#' cache entry or version a set of tasks.
#'
#' The serialisation follows the package's older hash with two differences. A
#' function's environment goes in under its own name, so the package's
#' functions hash as harnessr's. And the digest is of the UTF-8 bytes of the
#' joined parts, so a string's declared encoding cannot change the hash.
#' xxhash64, the older key, was too short to rule out a collision over a
#' long-lived response cache. When digest is not installed a pure-R hash is
#' used instead. Never `NA`.
#'
#' Values that differ hash apart. A missing string is not the text `"NA"`, a
#' double is written in full where 15 digits do not give it back, an empty
#' vector is not an empty string, and names, dimensions and factor levels all
#' count. Each of these is written in a form that no other value can spell,
#' and a value that needed none of them hashes as it did before, so keys made
#' by an earlier version are still found. `exact = FALSE` gives the earlier
#' serialisation, in which those pairs shared a hash: use it only to
#' recompute a key that was stored before the change.
#'
#' Attributes other than names, dimensions and factor levels are not hashed,
#' and a classed value such as a date goes in as `as.character()` prints it.
#' An environment, an S4 object or an external pointer goes in by its class
#' only, so two of one class hash alike: what one holds may change as it is
#' used, and a stored hash must not. Put what matters of it in a list. A list
#' is read at any depth. A 64-bit integer (class `integer64`) goes in with
#' every digit, whether or not 'bit64' is loaded and whatever `exact` is.
#' A date-time goes in as its instant, in UTC, whatever its time zone or the
#' session's. Numbers are written the same whatever `options(OutDec)` and
#' `options(scipen)` are, and text with no declared encoding whose bytes are
#' valid UTF-8 is read as UTF-8. The code of a function goes in as
#' `deparse()` writes it, with its numbers in full, which depends on the
#' locale when the code holds text that is not ASCII. A call, a formula or an
#' expression goes in as its code too, the same in every locale and whether
#' or not `options(keep.source)` is on.
#'
#' The functions that take data turn 64-bit integers into ordinary numbers, or
#' into text when a number could not hold every digit. A value of that class
#' that an arm's function finds in its own surroundings is left as it is, so
#' convert it there.
#'
#' @param x Any R value.
#' @param exact `TRUE`, the default, tells apart the values described above.
#'   `FALSE` hashes as earlier versions did.
#' @return One string of 64 hex digits.
#' @seealso [hr_config_hash()]
#' @export
#' @examples
#' hr_hash(list(a = 1, b = "x"))
#' identical(hr_hash(list(a = 1)), hr_hash(list(a = 1)))
hr_hash <- function(x, exact = TRUE) {
  if (!isTRUE(exact) && !isFALSE(exact)) {
    gr_abort("`exact` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  # Before the state below is set: `x` may itself be made with hr_hash().
  force(x)
  one <- function() {
    s <- with_plain_numbers(paste(hash_parts(x, envid = env_name, exact = exact, mark = TRUE),
                                  collapse = "\u0001"))
    if (!requireNamespace("digest", quietly = TRUE)) return(hash_fallback(s))
    digest::digest(charToRaw(enc2utf8(s)), algo = "sha256", serialize = FALSE)
  }
  .hash_state$moved <- FALSE
  h <- one()
  if (.hash_state$moved && !.hash_state$form) hash_remember(h, one)
  h
}

#' What hr_hash() keeps between calls. `form` is the serialisation in use: 0
#' the present one, 1 the one before it, and 2 the one before it with an
#' integer64 as R prints it when 'bit64' is not loaded. `moved` says that the
#' value being hashed holds something an earlier form wrote otherwise. `other`
#' says that an earlier form wrote a part as the present one writes another
#' value, and `own` that it wrote something the present one never does. `was`
#' has, by hash, the hashes of the same value in forms 1 and 2, then any others
#' an earlier version gave it (see hash_given()).
#' @noRd
.hash_state <- list2env(list(form = 0L, moved = FALSE, other = FALSE, own = FALSE,
                             was = new.env(parent = emptyenv())),
                        parent = emptyenv())

#' Keep the hashes an earlier version gave the value whose hash is `h`, for
#' hash_same(). `one()` makes the hash in the form in use. A hash within a
#' value (a step's, in a chain) stands for its earlier one too.
#'
#' An earlier hash that is the present hash of another value is not kept: the
#' raw bits of a missing integer64 read "0", so a 0 changed to NA would pass as
#' the same value. What an earlier version saved of such a value is refused.
#' @noRd
hash_remember <- function(h, one) {
  if (!is.null(.hash_state$was[[h]])) return(invisible(NULL))
  on.exit(.hash_state$form <- 0L)
  was <- vapply(1:2, function(form) {
    .hash_state$form <- form
    .hash_state$other <- .hash_state$own <- FALSE
    # The earlier form may stop on a class it could not take apart.
    out <- tryCatch(one(), error = function(e) h)
    if (.hash_state$other && !.hash_state$own) h else out
  }, "")
  if (any(was != h)) assign(h, was, envir = .hash_state$was)
  invisible(NULL)
}

#' The hashes an earlier version gave the value whose hash is `h`, as far as
#' this session has made `h` itself; empty when it is the same.
#' @noRd
hash_earlier <- function(h) {
  if (!is.character(h) || length(h) != 1L || is.na(h) || !nzchar(h)) return(character())
  setdiff(.hash_state$was[[h]], h)
}

#' Whether two hashes, one made now and one that was stored, are of one value.
#' The stored one may be from a version that wrote the value otherwise: it is
#' accepted, or a saved reference or experiment would be refused as changed.
#' @noRd
hash_same <- function(a, b) {
  identical(a, b) || (is_nonblank(a) && is_nonblank(b) && (b %in% hash_earlier(a) || a %in% hash_earlier(b)))
}

#' Give back to hash_earlier() what a saved object carries of it: `was` is what
#' .hash_state$was had for `h` when the object was made. A session that only
#' reads the object back has not hashed the value itself.
#' @noRd
hash_recall <- function(h, was) {
  if (is_nonblank(h) && is.character(was) && length(was) >= 2L && !anyNA(was)) {
    held <- .hash_state$was[[h]]
    assign(h, c(held, if (is.null(held)) was else setdiff(was, held)), envir = .hash_state$was)
  }
  invisible(h)
}

#' Let hash_earlier() know that an earlier version kept the 64-bit integers of
#' the value whose hash is `h` as they were given, and hashed it with them:
#' `given` is that hash. Its two forms go first, since the hash of what holds
#' `h` was made with one of them. Returns all that hash_earlier() has for `h`,
#' for hash_recall().
#' @noRd
hash_given <- function(h, given) {
  if (identical(h, given)) return(.hash_state$was[[h]])
  was <- .hash_state$was[[given]] %||% c(given, given)
  assign(h, c(was, setdiff(.hash_state$was[[h]], was)), envir = .hash_state$was)
  .hash_state$was[[h]]
}

#' The hash `h`, or the one an earlier version gave the same value when only
#' that one is in use, as `used()` says of each.
#' @noRd
hash_known <- function(h, used) {
  for (one in c(h, hash_earlier(h))) if (used(one)) return(one)
  h
}

#' A deterministic serialisation that carries names at every depth.
#'
#' The previous one was `str(x, max.level = 3L)` joined to
#' `as.character(unlist(x, use.names = TRUE))`, and neither half could see a
#' name nested four levels down: `str()` stops printing at level 3, and
#' `as.character()` drops the names attribute, so `use.names = TRUE` was inert.
#' Two JSON schemas differing only in a leaf's name therefore hashed
#' identically, and since the schema is part of the response-cache key, asking
#' for `{result:{headcount}}` after `{result:{revenue}}` returned the revenue
#' figure under the headcount question, marked `cached = TRUE`. The same
#' primitive keys the ingest cache, the corpus store and gr_compare()'s
#' distinctness check, so the blindness was latent in all of them.
#'
#' `envid` names a function's environment: env_identity() for gr_hash(),
#' env_name() for hr_hash().
#'
#' `exact` closes the collisions the first form left. as.character() wrote a
#' missing string as the text NA and a double to 15 digits, an empty vector
#' as an empty string, and nothing for dimensions or factor levels. Names
#' went in unquoted, so c(a = "x") read as the string "[a]x", a list name
#' "1" read as the first unnamed element, and a list name holding "=" could
#' pass for a value. Each case is now written with U+0003, which
#' hash_escape() keeps out of every real string, so no value can spell
#' another, and a value that hits none of the cases serialises as before.
#' gr_hash() is frozen and passes `exact = FALSE`.
#'
#' A list is taken apart here only for gr_hash() and for the earlier form of
#' hr_hash() (see .hash_state), which stop at 32 levels and take an element with
#' the `[[` of the list's class; hash_walk() does it for hr_hash().
#'
#' `mark` puts each string through hash_text() before it is joined to
#' others, so a C locale gives the hash a UTF-8 one does. gr_hash() hashes
#' the encoding labels too, so it leaves this off.
#' @noRd
hash_parts <- function(x, prefix = "", depth = 0L, envid = env_identity, exact = TRUE,
                       mark = FALSE) {
  tag <- if (mark) hash_text else identity
  if (depth > 32L) {
    if (exact) .hash_state$own <- TRUE
    return(paste0(prefix, "=<depth>"))
  }
  if (is.null(x)) return(paste0(prefix, "=<null>"))
  if (exact) x <- hash_utc(x)
  if (is.list(x)) {
    if (exact && !.hash_state$form) return(hash_walk(x, prefix, envid, mark))
    # What fn_fingerprint() gave this function in an earlier version.
    if (exact && !is.null(attr(x, "hash_was", exact = TRUE))) {
      x <- attr(x, "hash_was", exact = TRUE)
      .hash_state$own <- TRUE
    }
    if (exact && hash_other_elements(x, unclass(x))) .hash_state$other <- TRUE
    # The attribute, not dim(): that gives a data frame's size, which its
    # class and columns say already.
    shape <- if (exact && !is.null(attr(x, "dim", exact = TRUE))) hash_shape(x, tag) else ""
    if (!length(x)) return(paste0(prefix, "=<empty:", class(x)[1], ">", shape))
    nms <- names(x)
    if (is.null(nms)) nms <- rep("", length(x))
    nms <- hash_escape(nms)
    if (exact) nms <- hash_list_names(nms)
    nms <- tag(nms)
    return(c(paste0(sprintf("%s=<%s:%d>", prefix, class(x)[1], length(x)), shape),
             unlist(lapply(seq_along(x), function(i) {
               hash_parts(x[[i]],
                          paste0(prefix, "/", if (nzchar(nms[i])) nms[i] else i),
                          depth + 1L, envid, exact, mark)
             }), use.names = FALSE)))
  }
  if (is.function(x)) {
    # as.character() cannot turn a function into text, so every function used
    # to serialise as the bare word "function" and any two hashed alike. A
    # cleaner fixed and registered again under its old name was then served
    # from the ingest cache as the broken one had left it. The code is hashed
    # (deparse() leaves out source references and byte code), and so is where
    # it runs: the same code in two closures can hold different values. A
    # named environment (the global one, a package) goes in by name, so a key
    # built from one is the same in every session; any other by identity.
    return(paste0(prefix, "=function:", paste(if (exact) hash_code(x) else deparse(x), collapse = "\n"),
                  "@", envid(environment(x))))
  }
  if (exact && is.language(x) && !is.name(x)) {
    # as.character() writes f(x) and f("x") alike. Its text goes in as ASCII,
    # since deparse() writes any other character by the locale.
    return(paste0(prefix, "=", class(x)[1], ":\u0003q", paste(hash_code(fp_ascii_code(x)), collapse = "\n")))
  }
  v <- hash_escape(tryCatch(hash_as_text(x, exact), error = function(e) class(x)[1]))
  nms <- hash_escape(names(x))
  if (!exact) {
    v <- tag(v)
    nms <- tag(nms)
    return(paste0(prefix, "=", class(x)[1], ":",
                  if (is.null(nms)) "" else paste0("[", paste(nms, collapse = ","), "]"),
                  paste(v, collapse = "\u0002")))
  }
  v <- hash_values(x, v)
  if (is.null(nms)) {
    # An unnamed value that opens with "[" would read as a block of names.
    if (length(v) && isTRUE(startsWith(v[1], "["))) v[1] <- paste0("\u0003", v[1])
  } else {
    nms[is.na(nms)] <- "\u0003NA"
    nms <- gsub(",", "\u0003c", nms, fixed = TRUE, useBytes = TRUE)
    nms <- gsub("]", "\u0003b", nms, fixed = TRUE, useBytes = TRUE)
  }
  v <- tag(v)
  nms <- tag(nms)
  paste0(prefix, "=", class(x)[1], ":",
         if (is.null(nms)) "" else paste0("[", paste(nms, collapse = ","), "]"),
         hash_shape(x, tag),
         if (length(v) || hash_plain_number(x)) paste(v, collapse = "\u0002") else "\u0003<0>")
}

#' hash_parts() for a list, at any depth.
#'
#' The elements are those of the bare list: `[[` of some classes gives the class
#' back (a package_version, a person), so every version read as the same endless
#' nest and hashed alike. The parts still to write are a stack and not calls in
#' calls, so a deep list does not run out of them. Each stays in a list of one,
#' since an empty argument cannot be put in a variable.
#' @noRd
hash_walk <- function(x, prefix, envid, mark) {
  tag <- if (mark) hash_text else identity
  todo <- list(list(x))
  at <- prefix
  level <- 0L
  top <- 1L
  out <- list()
  while (top > 0L) {
    one <- todo[[top]]
    pre <- at[top]
    deep <- level[top]
    todo[top] <- list(NULL)
    top <- top - 1L
    if (deep > 32L) .hash_state$moved <- TRUE
    if (!is.list(one[[1L]]) || inherits(one[[1L]], "POSIXlt")) {
      out[[length(out) + 1L]] <- hash_parts(one[[1L]], pre, 0L, envid, TRUE, mark)
      next
    }
    x <- one[[1L]]
    if (!is.null(attr(x, "hash_was", exact = TRUE))) .hash_state$moved <- TRUE
    bare <- unclass(x)
    n <- length(bare)
    if (hash_other_elements(x, bare)) .hash_state$moved <- TRUE
    shape <- if (!is.null(attr(x, "dim", exact = TRUE))) hash_shape(x, tag) else ""
    out[[length(out) + 1L]] <- if (n) paste0(sprintf("%s=<%s:%d>", pre, class(x)[1], n), shape) else
      paste0(pre, "=<empty:", class(x)[1], ">", shape)
    if (!n) next
    nms <- names(bare)
    if (is.null(nms)) nms <- rep("", n)
    nms <- tag(hash_list_names(hash_escape(nms)))
    # The first element goes on top.
    to <- top + n:1
    todo[to] <- lapply(seq_len(n), function(i) bare[i])
    at[to] <- paste0(pre, "/", ifelse(nzchar(nms), nms, seq_len(n)))
    level[to] <- deep + 1L
    top <- top + n
  }
  unlist(out, use.names = FALSE)
}

#' Whether the class of a list has methods that give it other elements than the
#' bare list has, which is what the earlier form of hr_hash() read.
#' @noRd
hash_other_elements <- function(x, bare) {
  if (!is.object(x) || identical(oldClass(x), "data.frame")) return(FALSE)
  tryCatch(length(x) != length(bare) || !identical(names(x), names(bare)) ||
             !all(vapply(seq_along(bare), function(i) identical(x[[i]], bare[[i]]), NA)),
           error = function(e) TRUE)
}

#' The class of the first thing in `x`, a list at any depth, that hr_hash()
#' takes by its class alone, or NULL. A key that holds one would be the key of
#' any other of that class too.
#' @noRd
hash_blind <- function(x) {
  todo <- list(list(x))
  top <- 1L
  while (top > 0L) {
    one <- todo[[top]]
    todo[top] <- list(NULL)
    top <- top - 1L
    if (typeof(one[[1L]]) %in% c("environment", "externalptr", "weakref", "S4", "object") ||
        (isS4(one[[1L]]) && !is.function(one[[1L]]))) return(class(one[[1L]])[1L])
    if (is.list(one[[1L]])) {
      bare <- unclass(one[[1L]])
      todo[top + seq_along(bare)] <- lapply(seq_along(bare), function(i) bare[i])
      top <- top + length(bare)
    }
  }
  NULL
}

#' as.character(), with every digit of an integer64: with 'bit64' loaded that is
#' what as.character() gives, and without it the raw bits, rounded. In an
#' earlier form a hash that is known by another goes in as that one, which only
#' the `exact` serialisation has two of.
#' @noRd
hash_as_text <- function(x, exact = TRUE) {
  form <- .hash_state$form
  if (inherits(x, "integer64")) {
    .hash_state$moved <- TRUE
    now <- split_id_text(x)
    if (form != 2L) return(now)
    raw <- as.character(unclass(x))
    # The bits of some ids are those of a whole number or of NA, the text of another id.
    id <- is.na(raw) | grepl("^-?[0-9]+$", raw)
    if (!all(id)) .hash_state$own <- TRUE
    if (!identical(raw[id], now[id])) .hash_state$other <- TRUE
    return(raw)
  }
  if (exact && is.character(x) && length(x) == 1L && length(.hash_state$was) && nchar(x, "bytes") %in% 64L) {
    was <- .hash_state$was[[x]]
    if (!is.null(was)) {
      .hash_state$moved <- TRUE
      if (form > 0L) x[] <- was[[form]]
    }
  }
  as.character(x)
}

#' A date-time on the UTC clock. as.character() writes the clock time of the
#' value's zone, or of the session's when it has none, and leaves the zone
#' out: one instant had two hashes and two instants could share one.
#' @noRd
hash_utc <- function(x) {
  if (inherits(x, "POSIXlt")) x <- as.POSIXct(x)
  if (inherits(x, "POSIXct")) attr(x, "tzone") <- "UTC"
  x
}

#' Code as deparse() writes it, and once more in full when that text rounds a
#' number: deparse() keeps 15 digits, so two functions that differ in the last
#' digits of a constant had one text. Code with no such number keeps the plain
#' text, and so its old key. What parse() keeps of the source with an
#' expression is left out: with it the text would follow options(keep.source)
#' and the line the code is on.
#' @noRd
hash_code <- function(x) {
  text <- deparse(x)
  if (any(grepl("srcfile|srcref", text, ignore.case = TRUE, useBytes = TRUE)) && !is.primitive(x)) {
    x <- utils::removeSource(x)
    text <- deparse(x)
  }
  if (!code_rounds(x)) return(text)
  c(text, "\u0003n", deparse(x, control = c("keepNA", "keepInteger", "niceNames", "showAttributes",
                                           "digits17")))
}

#' Whether code holds a number that 15 digits do not give back.
#' @noRd
code_rounds <- function(x) {
  if (is.primitive(x)) return(FALSE)
  if (is.function(x)) return(code_rounds(formals(x)) || code_rounds(body(x)))
  if (is.complex(x)) return(code_rounds(c(Re(x), Im(x))))
  if (is.double(x)) {
    x <- as.numeric(x)
    x <- x[is.finite(x)]
    return(any(as.numeric(sprintf("%.15g", x)) != x))
  }
  if (!is.call(x) && !is.pairlist(x) && !is.expression(x) && !is.list(x)) return(FALSE)
  x <- as.list(unclass(x))
  # An empty argument, as in x[1, ], cannot be put in a variable.
  for (i in seq_along(x)) {
    if (!identical(x[[i]], quote(expr = )) && code_rounds(x[[i]])) return(TRUE)
  }
  FALSE
}

#' Text as UTF-8, labelled, whatever locale the session is in.
#'
#' In a C locale paste() and enc2utf8() read text with no declared encoding
#' (a line from readLines(), a file name) as bytes of the session's own, and
#' wrote an e with an acute accent as "<c3><a9>"; paste() wrote one declared
#' latin1 as "<e9>". So the first is labelled when its bytes are valid UTF-8
#' and the second is converted. A UTF-8 session joins the same bytes with or
#' without this.
#' @noRd
hash_text <- function(x) {
  if (!is.character(x)) return(x)
  x <- fp_mark_utf8(x)
  lat <- which(Encoding(x) == "latin1")
  if (length(lat)) x[lat] <- enc2utf8(x[lat])
  x
}

#' The names of a list's elements, written so that none can pass for
#' something else: a missing name for the name "NA", a name of digits for the
#' index of an unnamed element, or a name holding "=" for the end of the name
#' and the start of a value. `nms` has been through hash_escape().
#' @noRd
hash_list_names <- function(nms) {
  nms[is.na(nms)] <- "\u0003NA"
  nms <- gsub("=", "\u0003e", nms, fixed = TRUE, useBytes = TRUE)
  idx <- grepl("^[0-9]+$", nms, useBytes = TRUE)
  nms[idx] <- paste0("\u0003#", nms[idx])
  nms
}

#' The elements of an atomic vector as text, each value apart from every
#' other. `v` is as.character(x) after hash_escape().
#'
#' A number that is missing still reads "NA": no number prints that way, and
#' the class is written beside it. Anything else that is missing gets a
#' marker no string can equal. A double that as.character() rounded (it
#' keeps 15 significant digits) is written with 17, which always reads back
#' exactly; one that 15 digits give back keeps its text and so its old key.
#' An empty vector that is not a number is marked in hash_parts(), apart
#' from one empty string.
#' @noRd
hash_values <- function(x, v) {
  if (length(v) != length(x)) return(v)
  if (is.double(x) && is.null(oldClass(x))) {
    back <- suppressWarnings(as.numeric(v))
    off <- which(is.finite(x) & (is.na(back) | back != x))
    if (length(off)) v[off] <- sprintf("%.17g", x[off])
  } else if (is.complex(x) && is.null(oldClass(x))) {
    back <- suppressWarnings(as.complex(v))
    off <- which(is.finite(x) & (is.na(back) | back != x))
    if (length(off)) v[off] <- sprintf("%.17g%+.17gi", Re(x[off]), Im(x[off]))
  } else if (!hash_plain_number(x)) {
    v[is.na(v)] <- "\u0003NA"
  }
  v
}

#' Whether `x` is a number or a logical: as text it is never "NA" unless
#' missing and never empty, so it needs no marker for either.
#' @noRd
hash_plain_number <- function(x) is.numeric(x) || is.logical(x) || is.complex(x)

#' The dimensions of an array and the levels of a factor, for hash_parts():
#' empty for a value that has neither. `tag` labels text (see hash_parts()).
#' @noRd
hash_shape <- function(x, tag = identity) {
  d <- dim(x)
  lv <- if (is.factor(x)) levels(x)
  paste0(
    if (!is.null(d)) paste0("\u0003d", paste(d, collapse = ","), ";"),
    if (!is.null(lv)) {
      lv <- hash_escape(lv)
      lv[is.na(lv)] <- "\u0003NA"
      lv <- tag(lv)
      paste0("\u0003l", length(lv), ";", paste(lv, collapse = "\u0002"), "\u0002")
    })
}

#' Escape the characters hash_parts() and gr_hash() join with.
#'
#' The elements of a vector are joined with U+0002 and the parts with U+0001,
#' so a string holding either could stand for two: one message whose content
#' was "Say A<U+0002>user<U+0002>Say B" hashed as the two messages "Say A" and
#' "Say B", and the response cache and the replay served one prompt's answer
#' for the other. So U+0003 escapes itself and the two separators, which is
#' reversible, and so never maps two inputs to one. A string with none of the
#' three is left as it is, and every key it was in stays what it was: saved
#' caches, recordings and stores are still found.
#' @noRd
hash_escape <- function(v) {
  if (!length(v)) return(v)
  hit <- which(grepl("[\\x01-\\x03]", v, perl = TRUE, useBytes = TRUE))
  if (!length(hit)) return(v)
  e <- v[hit]
  enc <- Encoding(e)
  e <- gsub("\u0003", "\u0003\u0003", e, fixed = TRUE, useBytes = TRUE)
  e <- gsub("\u0001", "\u00031", e, fixed = TRUE, useBytes = TRUE)
  e <- gsub("\u0002", "\u00032", e, fixed = TRUE, useBytes = TRUE)
  # Only ASCII bytes changed, so the declared encoding still holds.
  Encoding(e) <- enc
  v[hit] <- e
  v
}

#' What a function's environment is, for gr_hash(): env_name(), with this
#' package named readgpt.
#'
#' The package was called readgpt when the gr_hash() keys were made, and every
#' one that hashes one of its functions includes this name. Hashing the old
#' name keeps them stable: the old cache and replay keys, which the legacy
#' lookup recomputes exactly, and the keys not yet moved to hr_hash().
#' @noRd
env_identity <- function(env) {
  nm <- env_name(env)
  if (identical(nm, "harnessr")) "readgpt" else nm
}

#' What a function's environment is, for a hash: its name when it has one,
#' otherwise its address.
#' @noRd
env_name <- function(env) {
  if (is.null(env)) return("<primitive>")
  nm <- environmentName(env)
  if (nzchar(nm)) return(nm)
  utils::capture.output(print.default(env))[1]
}

#' @noRd
hash_fallback <- function(s) {
  # Deliberately not a hand-rolled hash. The previous fallback was an FNV-1a
  # loop seeded above .Machine$integer.max, so bitwXor() returned NA on the
  # first byte and EVERY input hashed identically. Every cache key collided
  # and gr_ingest() returned the first document it had ever seen, whatever file
  # or settings you asked for. A weak replacement risks the same class of
  # silent wrong-document bug, so cache-key hashing has one implementation and
  # `digest` is a hard dependency.
  gr_abort(paste0("The 'digest' package is required for cache-key hashing but is not ",
                  "installed. Install it (install.packages('digest')), or disable ",
                  "caching with hr_options(cache_documents = FALSE, cache_embeddings = FALSE)."),
           class = "gr_missing_dep")
}
