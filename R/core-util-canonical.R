# core-util-canonical.R: canonical JSON, SHA-256 over it, and the envelope and
# reader that every new file format shares.

#' The canonical JSON text of a plain R value.
#'
#' One rule for every portable hash (`rubric_sha256`, `record_sha256`; the
#' store's uids differ in one point, see store_canonical()), so another
#' language can rebuild the same bytes with a standard JSON writer and a
#' standard sort. The rules:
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
#' - Numbers as as_json() writes them, by value whatever their type: as C's
#'   `printf("%.15g")` writes them, or with `%.16g` or `%.17g` when 15
#'   significant digits do not read back as the same double: `3`, `0.1`,
#'   `0.3333333333333333`, `1e+15`, `1e-07`. So a whole number below 1e15 has
#'   no decimal point and no exponent, and an integer and a double of the same
#'   value are written alike. Minus zero is written `0`.
#' - Logicals as `true` and `false`.
#' - Strings converted to UTF-8 with enc2utf8(), CRLF changed to LF, and
#'   escaped as jsonlite writes them: `"` as `\"`, `\` as `\\`, backspace,
#'   form feed, LF, CR and tab as `\b`, `\f`, `\n`, `\r` and `\t`, and the other
#'   control characters below U+0020 as `\u00XX` with lowercase hex. A `/`
#'   straight after a `<` is `\/`, as jsonlite writes it so that JSON inside a
#'   page cannot end a script. Hashes already on file, and the judge
#'   configurations whose hash holds a rubric's, rest on it, so it stays. Every
#'   other character, any other `/`, DEL and non-ASCII included, is written as
#'   its UTF-8 bytes.
#' - `NA` of any type and `NULL` are `null`. A format that writes a missing
#'   string as `""` replaces it in its own normaliser first, which is also
#'   where format-specific trimming belongs.
#'
#' Anything else is refused with class `hr_canonical_unsupported`: a value
#' with a class other than `AsIs` (a factor, a date, a data frame), a value
#' with any other attribute besides `names` on a list (a matrix's `dim`, for
#' one), an atomic vector with names, a list with some names blank, duplicate keys, `NaN` or an
#' infinite number, a string that is not valid UTF-8, a function, an
#' environment, or nesting deeper than 100 levels.
#'
#' vignette("sharing"), section "Files harnessr writes", repeats these rules with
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
  if (is.list(x)) {
    other <- setdiff(names(attributes(x)), c("class", "names"))
    if (length(other)) {
      canonical_refuse(sprintf("it holds a list with the attribute `%s`", other[1]))
    }
    return(canonical_list(x, depth))
  }
  if (!is.atomic(x) || is.complex(x) || is.raw(x)) {
    canonical_refuse(sprintf("it holds a value of type %s", typeof(x)))
  }
  if (!is.null(attr(x, "names", exact = TRUE))) {
    canonical_refuse("it holds an atomic vector with names; use a list for an object")
  }
  other <- setdiff(names(attributes(x)), c("class", "names"))
  if (length(other)) {
    canonical_refuse(sprintf("it holds a value with the attribute `%s`", other[1]))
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
#'
#' A string with no declared encoding that is valid UTF-8 is read as UTF-8
#' (label_utf8()). One that is not is converted from the session's encoding
#' only in a Latin-1 session; elsewhere, and for a string declared as bytes,
#' it is refused: in the C locale enc2utf8() would write a byte 0xff as the
#' four characters `<ff>`, and the hash would cover text nobody wrote.
#' @noRd
canonical_strings <- function(x) {
  x <- label_utf8(x)
  enc <- Encoding(x)
  odd <- !is.na(x) & !validUTF8(x) &
    (enc == "bytes" | (enc == "unknown" & !isTRUE(l10n_info()[["Latin-1"]])))
  if (any(odd)) canonical_refuse("it holds a string that is not valid UTF-8")
  x <- enc2utf8(x)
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
#' `x` is a raw vector (file bytes) or one string, hashed as its UTF-8 bytes
#' (utf8_raw()). A string that is not valid UTF-8 is refused with class
#' `hr_canonical_unsupported`.
#' @noRd
sha256_hex <- function(x) {
  if (is.character(x)) {
    x <- utf8_raw(x)
    if (!validUTF8(rawToChar(x))) {
      gr_abort("Only UTF-8 text can be hashed as text; pass its bytes as a raw vector.",
               class = "hr_canonical_unsupported")
    }
  }
  digest::digest(x, algo = "sha256", serialize = FALSE)
}

#' The UTF-8 bytes of one string, the same in any locale.
#'
#' A string declared UTF-8 or bytes, and one with no declared encoding that is
#' valid UTF-8 (label_utf8()), gives its bytes unchanged. A Latin-1 string, and
#' in a Latin-1 session an undeclared string that is not valid UTF-8, is
#' converted with enc2utf8(). Any other string keeps its bytes for the caller
#' to check with validUTF8(): in the C locale enc2utf8() would write the byte
#' 0xc3 as the four characters `<c3>`.
#' @noRd
utf8_raw <- function(x) {
  x <- label_utf8(x)
  enc <- Encoding(x)
  if (enc == "latin1" ||
      (enc == "unknown" && !validUTF8(x) && isTRUE(l10n_info()[["Latin-1"]]))) {
    x <- enc2utf8(x)
  }
  charToRaw(x)
}

#' SHA-256 of the canonical JSON text of `x`: what every `*_sha256` field
#' over a value holds.
#' @noRd
canonical_sha256 <- function(x) sha256_hex(canonical_json(x))

#' The fields every new file format carries besides its body.
#' @noRd
.hr_envelope_fields <- c("format", "hr_schema_version", "harnessr")

#' The value a stored `*_sha256` covers by default: the envelope without that
#' field and without `harnessr`, since the package version that wrote a file
#' says nothing about its content.
#' @noRd
envelope_hashed <- function(obj, field) {
  obj[setdiff(names(obj), c(field, "harnessr"))]
}

#' A file envelope: `format`, `hr_schema_version`, `harnessr` (the package
#' version) and the body's fields beside them.
#'
#' @param format The format name, such as `"harnessr-rubric"`.
#' @param version The format's `hr_schema_version`, a whole number.
#' @param body A named list of the format's fields. It may not use the
#'   envelope's own names.
#' @param sha256_field When the format stores a SHA-256, the field to store it
#'   in; `sha256_of(envelope)` gives the value it covers.
#' @return A named list, ready for canonical_json().
#' @noRd
envelope_make <- function(format, version, body, sha256_field = NULL,
                          sha256_of = function(obj) envelope_hashed(obj, sha256_field)) {
  if (length(body) && (is.null(names(body)) || !all(nzchar(names(body))))) {
    gr_abort("An envelope body must be a list with a name for every field.",
             class = "hr_canonical_unsupported")
  }
  clash <- intersect(names(body), c(.hr_envelope_fields, sha256_field))
  if (length(clash)) {
    gr_abort(sprintf("An envelope body cannot hold the field %s: the envelope sets it.",
                     paste0("`", clash, "`", collapse = ", ")),
             class = "hr_canonical_unsupported")
  }
  env <- c(list(format = format, hr_schema_version = as.integer(version),
                harnessr = as.character(utils::packageVersion("harnessr"))),
           body)
  if (!is.null(sha256_field)) env[[sha256_field]] <- canonical_sha256(sha256_of(env))
  env
}

#' Write a file envelope as canonical JSON and a final newline.
#'
#' The file is written to a temporary name beside `path` and renamed over it,
#' so a reader never sees half a file. Arguments as envelope_make(), and
#' `max_bytes`: a file larger than this is refused with class
#' `hr_file_too_large` before anything is written, so a writer never leaves a
#' file its reader refuses.
#' @return `path`, invisibly.
#' @noRd
envelope_write <- function(path, format, version, body, sha256_field = NULL,
                           sha256_of = function(obj) envelope_hashed(obj, sha256_field),
                           max_bytes = Inf) {
  env <- envelope_make(format, version, body, sha256_field, sha256_of)
  bytes <- charToRaw(enc2utf8(paste0(canonical_json(env), "\n")))
  if (length(bytes) > max_bytes) {
    file_refuse(sprintf("The file would be %.0f bytes, over the limit of %.0f. Nothing was written.",
                        length(bytes), max_bytes),
                "hr_file_too_large", size = length(bytes), max_bytes = max_bytes)
  }
  tmp <- file.path(dirname(path), paste0(".tmp-", basename(path), "-", Sys.getpid()))
  on.exit(if (file.exists(tmp)) unlink(tmp, expand = FALSE), add = TRUE)
  writeBin(bytes, tmp)
  if (!file.rename(tmp, path)) {
    if (!file.copy(tmp, path, overwrite = TRUE)) {
      gr_abort(sprintf("Could not write %s.", path), class = "hr_file_write_failed")
    }
  }
  invisible(path)
}

#' Stop with one of the reader's classes, each also of class `hr_file_error`.
#' @noRd
file_refuse <- function(msg, class, ...) {
  gr_abort(msg, class = c(class, "hr_file_error"), ...)
}

#' Whether a raw vector starts like an R serialisation, an RDS or RData file.
#'
#' gzip, bzip2 and xz (how saveRDS() compresses), the three serialize()
#' headers, and save()'s RDX and RDA headers.
#' @noRd
looks_like_rds <- function(b) {
  starts <- function(sig) length(b) >= length(sig) && identical(b[seq_along(sig)], sig)
  sigs <- list(as.raw(c(0x1f, 0x8b)), charToRaw("BZh"),
               as.raw(c(0xfd, 0x37, 0x7a, 0x58, 0x5a, 0x00)),
               charToRaw("X\n"), charToRaw("A\n"), charToRaw("B\n"),
               charToRaw("RDX"), charToRaw("RDA"))
  any(vapply(sigs, starts, logical(1)))
}

#' Refuse anything in `x` that is not plain data: what parse_json() can
#' return, so `NULL`, logical, integer, double and character vectors with no
#' attributes, and lists whose only attribute is `names`. An object that holds
#' one key twice is refused with `hr_file_invalid`: the envelope's checks and a
#' stored SHA-256 would see only the first.
#' @return `x`, invisibly.
#' @noRd
plain_data_check <- function(x, depth = 0L) {
  bad <- function(what) {
    file_refuse(sprintf("This is not plain data: it holds %s.", what), "hr_file_not_plain")
  }
  if (depth > 100L) bad("nesting more than 100 levels deep")
  if (is.null(x)) return(invisible(x))
  if (is.function(x)) bad("a function")
  if (is.environment(x)) bad("an environment")
  if (isS4(x)) bad("an S4 object")
  if (is.raw(x)) bad("raw bytes")
  at <- names(attributes(x))
  if (length(at) && (!is.list(x) || any(at != "names"))) {
    extra <- setdiff(at, if (is.list(x)) "names")
    bad(sprintf("a value with the attribute `%s`", extra[1]))
  }
  if (is.list(x)) {
    nms <- attr(x, "names", exact = TRUE)
    if (anyDuplicated(nms)) {
      file_refuse(sprintf("The input holds the key \"%s\" twice in one object.",
                          nms[anyDuplicated(nms)]),
                  "hr_file_invalid")
    }
    for (el in x) plain_data_check(el, depth + 1L)
    return(invisible(x))
  }
  if (!(is.logical(x) || is.integer(x) || is.double(x) || is.character(x))) {
    bad(sprintf("a value of type %s", typeof(x)))
  }
  invisible(x)
}

#' Whether these bytes start, after an optional UTF-8 byte order mark and
#' blanks, with an opening brace or square bracket. A string holding such bytes
#' is JSON text and not a path.
#' @noRd
looks_like_json_text <- function(b) {
  if (length(b) >= 3L && identical(b[1:3], as.raw(c(0xef, 0xbb, 0xbf)))) b <- b[-(1:3)]
  first <- b[!b %in% charToRaw(" \t\n\r\f\v")][1]
  !is.na(first) && first %in% charToRaw("[{")
}

#' Read plain data from a JSON file, JSON text or bytes, and nothing else.
#'
#' `x` is a path, a string whose first non-blank character is an opening brace
#' or square bracket, raw
#' bytes, or a list already parsed (which only gets the plain-data check). The
#' reader parses with jsonlite::parse_json() and never calls readRDS(),
#' eval(), source() or a template, follows no path named in the file and
#' fetches no URL. Each refusal has its own class, and all have class
#' `hr_file_error`:
#'
#' - `hr_file_url`: `x` is a URL;
#' - `hr_file_too_large`: more than `max_bytes` bytes (5 MB by default);
#' - `hr_file_rds`: an R serialisation (RDS, RData or serialize() output);
#' - `hr_file_unreadable`: no such file, not UTF-8, a NUL byte, or not JSON;
#' - `hr_file_not_plain`: a parsed list holding a function, an environment or
#'   another value that is not plain data;
#' - `hr_file_invalid`: an object that holds one key twice.
#'
#' A UTF-8 byte order mark at the start is dropped, from a file, from bytes and
#' from text. Text is read as its UTF-8 bytes (utf8_raw()), so text, the same
#' bytes and a file holding them read alike in any locale.
#' @return The parsed value, with `simplifyVector = FALSE`: objects as named
#'   lists, arrays as unnamed lists.
#' @noRd
read_plain_json <- function(x, max_bytes = 5 * 1024^2) {
  if (is.list(x) || is.function(x) || is.environment(x)) return(plain_data_check(x))
  if (is.raw(x)) {
    bytes <- x
  } else {
    if (!is.character(x) || length(x) != 1L || is.na(x)) {
      file_refuse("Give a path, JSON text or raw bytes.", "hr_file_unreadable")
    }
    text_bytes <- utf8_raw(x)
    if (looks_like_json_text(text_bytes)) {
      bytes <- text_bytes
    } else {
      if (grepl("^[A-Za-z][A-Za-z0-9+.-]*://", x)) {
        file_refuse(sprintf("%s is a URL; harnessr reads only local files.", x), "hr_file_url")
      }
      if (!file.exists(x) || dir.exists(x)) {
        file_refuse(sprintf("No file at %s.", x), "hr_file_unreadable")
      }
      size <- file.info(x)$size
      if (!is.na(size) && size > max_bytes) {
        file_refuse(sprintf("%s is %.0f bytes, over the limit of %.0f.", x, size, max_bytes),
                    "hr_file_too_large", size = size, max_bytes = max_bytes)
      }
      bytes <- readBin(x, "raw", n = max_bytes + 1)
    }
  }
  if (length(bytes) > max_bytes) {
    file_refuse(sprintf("The input is over the limit of %.0f bytes.", max_bytes),
                "hr_file_too_large", size = length(bytes), max_bytes = max_bytes)
  }
  if (looks_like_rds(bytes)) {
    file_refuse("This is an R serialisation (RDS or RData), not JSON. harnessr does not read those from files.",
                "hr_file_rds")
  }
  if (length(bytes) >= 3L && identical(bytes[1:3], as.raw(c(0xef, 0xbb, 0xbf)))) {
    bytes <- bytes[-(1:3)]
  }
  if (any(bytes == as.raw(0L))) {
    file_refuse("The input holds a NUL byte, so it is not JSON text.", "hr_file_unreadable")
  }
  txt <- rawToChar(bytes)
  if (!validUTF8(txt)) file_refuse("The input is not valid UTF-8.", "hr_file_unreadable")
  Encoding(txt) <- "UTF-8"
  val <- tryCatch(jsonlite::parse_json(txt, simplifyVector = FALSE),
                  error = function(e) {
                    file_refuse(sprintf("The input is not JSON: %s", conditionMessage(e)),
                                "hr_file_unreadable")
                  })
  plain_data_check(val)
  val
}

#' Read a file envelope and check it.
#'
#' read_plain_json() first, with its refusals. Then, each with its class (and
#' class `hr_file_error`):
#'
#' - `hr_file_invalid`: not a JSON object; an object that holds one key twice;
#'   `hr_schema_version` not one whole number from 1 to 2147483647 (R's
#'   largest integer); `harnessr` not one string; `extra` not an object; a
#'   missing or malformed stored SHA-256; a value the stored SHA-256 would
#'   cover that has no canonical JSON form, such as an infinite number or an
#'   empty key;
#' - `hr_file_wrong_format`: `format` is not `format`;
#' - `hr_file_newer`: `hr_schema_version` is newer than `version`, the newest
#'   this reader knows. The condition carries `found` and `known`;
#' - `hr_file_unknown_field`: a top-level field that is not an envelope field,
#'   not in `known` and not `extra`; a format keeps fields it does not define
#'   under `extra`;
#' - `hr_file_corrupt`: the stored SHA-256 in `sha256_field` differs from the
#'   one computed again with `sha256_of`.
#'
#' @param x As read_plain_json().
#' @param format The expected format name.
#' @param version The newest `hr_schema_version` this reader knows.
#' @param known The body's field names.
#' @param sha256_field,sha256_of As envelope_make(); `NULL` when the format
#'   stores no SHA-256.
#' @param max_bytes As read_plain_json().
#' @return The envelope as a named list.
#' @noRd
envelope_read <- function(x, format, version, known = character(), sha256_field = NULL,
                          sha256_of = function(obj) envelope_hashed(obj, sha256_field),
                          max_bytes = 5 * 1024^2) {
  obj <- read_plain_json(x, max_bytes = max_bytes)
  if (!is.list(obj) || is.null(names(obj))) {
    file_refuse("The file is not a JSON object.", "hr_file_invalid")
  }
  if (!identical(obj[["format"]], format)) {
    found <- if (is.character(obj[["format"]]) && length(obj[["format"]]) == 1L) obj[["format"]] else "none"
    file_refuse(sprintf("The file's format is %s, not %s.", found, format),
                "hr_file_wrong_format", found = found, expected = format)
  }
  v <- obj[["hr_schema_version"]]
  if (!is.numeric(v) || length(v) != 1L || is.na(v) || v < 1 || v != round(v) ||
      v > .Machine$integer.max) {
    file_refuse(sprintf("`hr_schema_version` must be one whole number from 1 to %d.",
                        .Machine$integer.max),
                "hr_file_invalid")
  }
  if (v > version) {
    file_refuse(sprintf(paste("The file has hr_schema_version %d, newer than %d, the newest",
                              "this version of harnessr reads. Update harnessr to read it."),
                        as.integer(v), as.integer(version)),
                "hr_file_newer", found = as.integer(v), known = as.integer(version))
  }
  if (!is.character(obj[["harnessr"]]) || length(obj[["harnessr"]]) != 1L) {
    file_refuse("`harnessr` must be one string: the package version that wrote the file.",
                "hr_file_invalid")
  }
  unknown <- setdiff(names(obj), c(.hr_envelope_fields, known, sha256_field, "extra"))
  if (length(unknown)) {
    file_refuse(sprintf("The file has fields this format does not define: %s. Put your own fields under `extra`.",
                        paste0("`", unknown, "`", collapse = ", ")),
                "hr_file_unknown_field", fields = unknown)
  }
  if ("extra" %in% names(obj) && (!is.list(obj[["extra"]]) || is.null(names(obj[["extra"]])))) {
    file_refuse("`extra` must be a JSON object.", "hr_file_invalid")
  }
  if (!is.null(sha256_field)) {
    stored <- obj[[sha256_field]]
    if (!is.character(stored) || length(stored) != 1L || !grepl("^[0-9a-f]{64}$", stored)) {
      file_refuse(sprintf("`%s` must be 64 lowercase hex digits.", sha256_field), "hr_file_invalid")
    }
    computed <- tryCatch(canonical_sha256(sha256_of(obj)),
                         hr_canonical_unsupported = function(e) {
                           file_refuse(sprintf("The file's `%s` cannot be checked. %s",
                                               sha256_field, conditionMessage(e)),
                                       "hr_file_invalid")
                         })
    if (!identical(computed, stored)) {
      file_refuse(sprintf("The file's content does not match its `%s`: it was changed or damaged.",
                          sha256_field),
                  "hr_file_corrupt")
    }
  }
  obj
}
