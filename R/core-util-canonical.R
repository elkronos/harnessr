# core-util-canonical.R: canonical JSON, and SHA-256 over it.

#' The canonical JSON text of a plain R value.
#'
#' One rule for every portable hash (`rubric_sha256`, `record_sha256`, the
#' store's uids), so another language can rebuild the same bytes with a
#' standard JSON writer and a standard sort. The rules:
#'
#' - A list with names is an object; its keys are sorted by their UTF-8 bytes
#'   (the C locale order) at every level. A list without names is an array.
#'   An empty list is `[]`, and an empty list with an empty names attribute
#'   (`setNames(list(), character(0))`, what `jsonlite::parse_json("{}")`
#'   returns) is `{}`.
#' - An atomic vector of length one is a scalar. Any other length, or a vector
#'   marked with [I()], is an array, so a format's array fields stay arrays at
#'   length one and zero: the format's normaliser marks them.
#' - No whitespace outside strings.
#' - Numbers as as_json() writes them. An integer is written in full. A double
#'   is written as C's `printf("%.15g")` writes it, or with `%.16g` or `%.17g`
#'   when 15 significant digits do not read back as the same double: `3`,
#'   `0.1`, `0.3333333333333333`, `1e+15`, `1e-07`. So a whole number below
#'   1e15 has no decimal point and no exponent. Minus zero is written `0`.
#' - Logicals as `true` and `false`.
#' - Strings converted to UTF-8 with enc2utf8(), CRLF changed to LF, and
#'   escaped as jsonlite writes them: `"` as `\"`, `\` as `\\`, backspace,
#'   form feed, LF, CR and tab as `\b`, `\f`, `\n`, `\r` and `\t`, and the other
#'   control characters below U+0020 as `\u00XX` with lowercase hex. Every
#'   other character, `/`, DEL and non-ASCII included, is written as its UTF-8
#'   bytes.
#' - `NA` of any type and `NULL` are `null`. A format that writes a missing
#'   string as `""` replaces it in its own normaliser first, which is also
#'   where format-specific trimming belongs.
#'
#' Anything else is refused with class `hr_canonical_unsupported`: a value
#' with a class other than `AsIs` (a factor, a date, a data frame), an atomic
#' vector with names, a list with some names blank, duplicate keys, `NaN` or an
#' infinite number, a string that is not valid UTF-8, a function, an
#' environment, or nesting deeper than 100 levels.
#'
#' vignette("runs"), section "Files harnessr writes", repeats these rules with
#' test vectors, and test-core-canonical.R checks the two agree.
#'
#' @param x A plain value: `NULL`, a logical, integer, double or character
#'   vector, or a list of those.
#' @return One string, labelled UTF-8, with no trailing newline.
#' @noRd
canonical_json <- function(x) {
  mark_utf8(canonical_value(x, 0L))
}

#' The canonical text of one value, `depth` levels down.
#' @noRd
canonical_value <- function(x, depth) {
  if (depth > 100L) canonical_refuse("it is nested more than 100 levels deep")
  if (is.null(x)) return("null")
  cls <- attr(x, "class", exact = TRUE)
  if (!is.null(cls) && !identical(cls, "AsIs")) {
    canonical_refuse(sprintf("it holds a value of class %s", cls[1]))
  }
  if (is.list(x)) return(canonical_list(x, depth))
  if (!is.atomic(x) || is.complex(x) || is.raw(x)) {
    canonical_refuse(sprintf("it holds a value of type %s", typeof(x)))
  }
  if (!is.null(attr(x, "names", exact = TRUE))) {
    canonical_refuse("it holds an atomic vector with names; use a list for an object")
  }
  x <- unclass(x)
  attributes(x) <- NULL
  as_array <- !is.null(cls) || length(x) != 1L
  txt <- if (!length(x)) "[]" else canonical_atomic(x)
  if (as_array) txt else substr(txt, 2L, nchar(txt) - 1L)
}

#' An object or an array, from a list.
#' @noRd
canonical_list <- function(x, depth) {
  nms <- attr(x, "names", exact = TRUE)
  vals <- vapply(unclass(x), canonical_value, character(1), depth = depth + 1L,
                 USE.NAMES = FALSE)
  if (is.null(nms)) return(paste0("[", paste(vals, collapse = ","), "]"))
  if (!length(vals)) return("{}")
  if (anyNA(nms) || !all(nzchar(nms))) {
    canonical_refuse("it holds a list with some names blank")
  }
  keys <- canonical_strings(nms)
  if (anyDuplicated(keys)) {
    canonical_refuse(sprintf("it holds the key \"%s\" twice", keys[anyDuplicated(keys)]))
  }
  ord <- order(utf8_byte_keys(keys), method = "radix")
  key_txt <- canonical_string_array(keys[ord])
  paste0("{", paste0(key_txt, ":", vals[ord], collapse = ","), "}")
}

#' An atomic vector as a JSON array.
#' @noRd
canonical_atomic <- function(x) {
  if (is.character(x)) return(paste0("[", paste(canonical_string_array(canonical_strings(x)),
                                                collapse = ","), "]"))
  if (is.double(x)) {
    bad <- is.nan(x) | is.infinite(x)
    if (any(bad)) canonical_refuse("it holds NaN or an infinite number")
    x[!is.na(x) & x == 0] <- 0
    out <- jsonlite::toJSON(x, digits = NA, na = "null")
    if (needs_more_digits(x)) {
      out <- shortest_numbers(jsonlite::toJSON(x, digits = I(17), na = "null"))
    }
    return(as.character(out))
  }
  as.character(jsonlite::toJSON(x, na = "null"))
}

#' Strings as UTF-8 with LF line ends, refused when not valid UTF-8.
#' @noRd
canonical_strings <- function(x) {
  x <- enc2utf8(label_utf8(x))
  ok <- is.na(x) | validUTF8(x)
  if (!all(ok)) canonical_refuse("it holds a string that is not valid UTF-8")
  x <- gsub("\r\n", "\n", x, fixed = TRUE, useBytes = TRUE)
  mark_utf8(x)
}

#' Each string written as a JSON string, `NA` as `null`.
#' @noRd
canonical_string_array <- function(x) {
  vapply(x, function(s) {
    if (is.na(s)) return("null")
    as.character(jsonlite::toJSON(s, auto_unbox = TRUE))
  }, character(1), USE.NAMES = FALSE)
}

#' A sort key per string that orders the strings by their UTF-8 bytes: the
#' bytes as hex, which sorts the same way in any locale.
#' @noRd
utf8_byte_keys <- function(x) {
  vapply(x, function(s) paste(as.character(charToRaw(s)), collapse = ""),
         character(1), USE.NAMES = FALSE)
}

#' @noRd
canonical_refuse <- function(why) {
  gr_abort(sprintf("This value has no canonical JSON form: %s.", why),
           class = "hr_canonical_unsupported")
}

#' SHA-256 of bytes, as 64 lowercase hex digits with no prefix.
#'
#' `x` is a raw vector (file bytes) or one string, hashed as its UTF-8 bytes.
#' @noRd
sha256_hex <- function(x) {
  if (is.character(x)) x <- charToRaw(enc2utf8(x))
  digest::digest(x, algo = "sha256", serialize = FALSE)
}

#' SHA-256 of the canonical JSON text of `x`: what every `*_sha256` field
#' over a value holds.
#' @noRd
canonical_sha256 <- function(x) sha256_hex(canonical_json(x))
