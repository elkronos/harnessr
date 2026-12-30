# core-util-hash.R: stable hashes of R values, for cache keys.

#' Deterministic content hash, with a pure-R fallback when digest is absent.
#'
#' xxhash64 of the serialised parts, with the package's functions named as
#' readgpt's (see env_identity()). Frozen: the old response-cache and replay
#' keys in core-legacy-keys.R are made with it, and so are the keys that have
#' not yet moved to hr_hash() (the ingest cache, the embedding cache, the
#' corpus store). Changing it would orphan every one of them. Never returns NA.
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
#' count, and so do the slots of an S4 object. Each of these is written in a
#' form that no other value can spell, and a value that needed none of them
#' hashes as it did before, so keys made by an earlier version are still found. `exact = FALSE` gives the earlier
#' serialisation, in which those pairs shared a hash: use it only to
#' recompute a key that was stored before the change.
#'
#' Attributes other than names, dimensions and factor levels are not hashed,
#' and a classed value such as a date goes in as `as.character()` prints it.
#' A date-time goes in as its instant, in UTC, whatever its time zone or the
#' session's. An environment goes in by its name when it has one (the global
#' environment, a package), and otherwise by what it holds, as it is
#' when hashed. To read that, a promise not yet used (from `delayedAssign()`)
#' is evaluated; an active binding is not, and goes in as its name alone, as
#' does a value that cannot be read. A function goes in with the name of its environment, or its
#' address when that has no name, so that hash holds for one session. An
#' external pointer goes in as its class alone. Numbers are written the same
#' whatever `options(OutDec)` and `options(scipen)` are, and text with no declared encoding whose bytes are
#' valid UTF-8 is read as UTF-8. The code of a function goes in as
#' `deparse()` writes it, with its numbers in full, which depends on the
#' locale when the code holds text that is not ASCII. A call, a formula or an
#' expression goes in as its code too, the same in every locale and whether
#' or not `options(keep.source)` is on.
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
  hash_sha256(hash_parts(x, envid = env_name, exact = exact, mark = TRUE))
}

#' hr_hash() for a value whose hash is kept and checked later, maybe in
#' another session: a reference's items, a proposal's change. An environment
#' with no name goes in as its class alone, since what it holds changes as it
#' is used, and a function in a slot of an S4 object as its code, since its
#' address is another one in every session. A value that holds neither has the
#' hash hr_hash() gives it.
#' @noRd
hash_kept <- function(x) {
  seen <- new.env(parent = emptyenv())
  seen$kept <- TRUE
  hash_sha256(hash_parts(x, envid = env_name, exact = TRUE, mark = TRUE, seen = seen))
}

#' The digest of what hash_parts() gives, which is worked out here, with
#' numbers written as R writes them by default.
#' @noRd
hash_sha256 <- function(parts) {
  s <- with_plain_numbers(paste(parts, collapse = "\u0001"))
  if (!requireNamespace("digest", quietly = TRUE)) return(hash_fallback(s))
  digest::digest(charToRaw(enc2utf8(s)), algo = "sha256", serialize = FALSE)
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
#' `seen` keeps the environments read so far, since one can hold itself. Its
#' `kept` is TRUE for hash_kept().
#'
#' `mark` puts each string through hash_text() before it is joined to
#' others, so a C locale gives the hash a UTF-8 one does. gr_hash() hashes
#' the encoding labels too, so it leaves this off.
#' @noRd
hash_parts <- function(x, prefix = "", depth = 0L, envid = env_identity, exact = TRUE,
                       mark = FALSE, seen = new.env(parent = emptyenv())) {
  tag <- if (mark) hash_text else identity
  if (depth > 32L) {
    if (!exact) return(paste0(prefix, "=<depth>"))
    return(hash_deep(x, prefix, envid, mark, seen))
  }
  if (is.null(x)) return(paste0(prefix, "=<null>"))
  if (exact) x <- hash_utc(x)
  if (is.list(x) && !length(x) && !(exact && isS4(x))) return(paste0(prefix, "=<empty:", class(x)[1], ">"))
  held <- hash_open(x, prefix, exact, tag, seen)
  if (!is.null(held)) {
    return(c(held$head, unlist(lapply(seq_along(held$kids), function(i) {
      hash_parts(held$kids[[i]], held$prefix[i], depth + 1L, envid, exact, mark, seen)
    }), use.names = FALSE)))
  }
  if (is.function(x)) {
    at <- hash_seen(environment(x), seen)
    # as.character() cannot turn a function into text, so every function used
    # to serialise as the bare word "function" and any two hashed alike. A
    # cleaner fixed and registered again under its old name was then served
    # from the ingest cache as the broken one had left it. The code is hashed
    # (deparse() leaves out source references and byte code), and so is where
    # it runs: the same code in two closures can hold different values. A
    # named environment (the global one, a package) goes in by name, so a key
    # built from one is the same in every session; any other by identity.
    return(paste0(prefix, "=function:", paste(if (exact) hash_code(x) else deparse(x), collapse = "\n"),
                  "@", if (is.na(at)) envid(environment(x)) else paste0("\u0003v", at)))
  }
  if (exact && is.language(x) && !is.name(x)) {
    # as.character() writes f(x) and f("x") alike. Its text goes in as ASCII,
    # since deparse() writes any other character by the locale.
    return(paste0(prefix, "=", class(x)[1], ":\u0003q", paste(hash_code(fp_ascii_code(x)), collapse = "\n")))
  }
  v <- hash_escape(tryCatch(as.character(x), error = function(e) class(x)[1]))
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

#' What a list, or under `exact` an S4 object or an environment, holds, for
#' hash_parts(): `head`, the line that opens it, `kids`, its elements, and
#' `prefix`, the place of each. NULL for a value that holds no others. `deep` reads the elements of a
#' list without its class: a class whose `[[` gives back the class again (a
#' package version) would never come to an end.
#' @noRd
hash_open <- function(x, prefix, exact, tag, seen, deep = FALSE) {
  if (exact && isS4(x) && !is.function(x) && typeof(x) != "environment") {
    slots <- hash_slots(x)
    if (isTRUE(seen$kept)) slots <- lapply(slots, fingerprint_value)
    return(list(head = paste0(prefix, "=<S4:", class(x)[1], ">"), kids = list(slots),
                prefix = paste0(prefix, "/\u0003s")))
  }
  if (exact && is.environment(x)) {
    head <- paste0(prefix, "=", class(x)[1], ":")
    if (nzchar(environmentName(x))) return(list(head = paste0(head, tag(hash_escape(environmentName(x))))))
    if (isTRUE(seen$kept)) return(list(head = paste0(head, "\u0003o")))
    at <- hash_seen(x, seen)
    if (!is.na(at)) return(list(head = paste0(head, "\u0003v", at)))
    hash_see(x, seen)
    return(list(head = paste0(head, "\u0003e"), kids = list(hash_bindings(x)),
                prefix = paste0(prefix, "/\u0003e")))
  }
  if (!is.list(x) || !length(x)) return(NULL)
  nms <- names(x)
  if (is.null(nms)) nms <- rep("", length(x))
  nms <- hash_escape(nms)
  if (exact) nms <- hash_list_names(nms)
  nms <- tag(nms)
  at <- if (deep) .subset2 else `[[`
  list(head = sprintf("%s=<%s:%d>", prefix, class(x)[1], length(x)),
       kids = lapply(seq_along(x), function(i) at(x, i)),
       prefix = paste0(prefix, "/", ifelse(nzchar(nms), nms, seq_along(x))))
}

#' hash_parts() for what lies more than 32 levels down, in the same form. It
#' keeps its own list of what is left to read in place of a call for each
#' level, since R runs out of stack before 200 of those.
#' @noRd
hash_deep <- function(x, prefix, envid, mark, seen) {
  tag <- if (mark) hash_text else identity
  out <- list()
  left <- list(list(x, prefix))
  while (length(left)) {
    item <- left[[length(left)]]
    left[[length(left)]] <- NULL
    held <- hash_open(hash_utc(item[[1L]]), item[[2L]], TRUE, tag, seen, deep = TRUE)
    out[[length(out) + 1L]] <- if (is.null(held)) {
      hash_parts(item[[1L]], item[[2L]], 0L, envid, TRUE, mark, seen)
    } else held$head
    # The first element last, so it is read next.
    for (i in rev(seq_along(held$kids))) {
      left[[length(left) + 1L]] <- list(held$kids[[i]], held$prefix[i])
    }
  }
  unlist(out, use.names = FALSE)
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

#' The place of an environment among those read so far, NA for a new one.
#' They are kept by address, so a value with thousands is read in one pass.
#' @noRd
hash_seen <- function(env, seen) {
  if (is.null(env) || !length(seen$envs)) return(NA_integer_)
  at <- seen$envs[[env_address(env)]]
  if (is.null(at)) NA_integer_ else at$n
}

#' Adds an environment to those read. It is kept too, so no later one can be
#' made at its address meanwhile.
#' @noRd
hash_see <- function(env, seen) {
  if (is.null(seen$envs)) seen$envs <- new.env(parent = emptyenv())
  assign(env_address(env), list(n = length(seen$envs) + 1L, env = env), envir = seen$envs)
}

#' The address of an unnamed environment, as a function made in it prints it:
#' one with a class may print as anything.
#' @noRd
env_address <- function(env) {
  f <- function() NULL
  environment(f) <- env
  utils::tail(utils::capture.output(print.default(f)), 1L)
}

#' What an environment holds, by name in byte order. An active binding is not
#' read, since that runs its code each time. A promise is: base R cannot tell
#' one that has been used from one that has not. Not read either is the class
#' definition that each object of a reference class carries.
#' @noRd
hash_bindings <- function(env) {
  nms <- fp_sort(setdiff(ls(env, all.names = TRUE, sorted = FALSE), ".refClassDef"))
  lapply(stats::setNames(nms, nms), function(nm) {
    if (bindingIsActive(as.name(nm), env)) return(as.name("active"))
    suppressWarnings(tryCatch(get(nm, envir = env, inherits = FALSE),
                              error = function(e) as.name("unread")))
  })
}

#' The slots of an S4 object by name, in byte order, and under "" the plain
#' value it extends, when it extends one.
#' @noRd
hash_slots <- function(x) {
  slots <- attributes(x)
  slots$class <- NULL
  slots <- slots[fp_sort(names(slots))]
  # Attributes come off a pointer in place, so it is left alone.
  if (typeof(x) %in% c("S4", "externalptr", "weakref")) return(slots)
  plain <- asS4(x, FALSE)
  attributes(plain) <- NULL
  c(slots, list(plain))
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
