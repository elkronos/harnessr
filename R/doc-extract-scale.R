# doc-extract-scale.R: the scale a number field asks for, and whether the
# number of an answer is at it: 1.2 beside "$1.2B" is right for a field in
# billions and wrong for one that asks for the number in full.
#
# The scale is declared (`scale` of gr_field()) or named in the field's
# description, and never guessed from how large a number looks.

#' The scales a field may declare, and what each multiplies by.
#' @noRd
.gr_field_scales <- c(one = 1, thousand = 1e3, million = 1e6, billion = 1e9, trillion = 1e12)

#' A field's description as the model gets it: with how to write the number,
#' where the field declares its scale. Said only there, since a sentence for
#' every number field would change each such request, and with it the key a
#' recorded reply is found by.
#' @noRd
field_instruction <- function(field) {
  if (is.null(field$scale)) return(field$description)
  how <- if (identical(field$scale, "one")) "in full, with every zero" else paste0("in ", field$scale, "s")
  text <- trimws(field$description)
  paste0(text, if (!grepl("[.!?]$", text)) ".", " Give the number ", how, ".")
}

#' The scale words a number is followed by, as fold_numerals() leaves them:
#' the multiplier of each and the pattern of any. Not "hundred", which is part
#' of a number, nor in English "mil", a thousandth of an inch.
#' @noRd
scale_words <- function(mil = FALSE) {
  by <- .gr_digit_scale[!names(.gr_digit_scale) %in% c("hundred", "k", "m", "mn", "b", "bn", "tn", if (!mil) "mil")]
  latin <- grepl("^[a-z]", names(by), perl = TRUE)
  list(by = by, pattern = paste0("(?:(?:", paste(names(by)[latin], collapse = "|"), ")s?(?!\\p{L})|[",
                                 paste(names(by)[!latin], collapse = ""), "])"))
}

#' What the groups of a pattern match in `s`, one row for each match.
#' @noRd
captured <- function(pattern, s) {
  m <- gregexpr(pattern, s, perl = TRUE)[[1L]]
  at <- attr(m, "capture.start")
  if (m[1L] < 0L) return(at[0L, , drop = FALSE])
  matrix(substring(s, at, at + attr(m, "capture.length") - 1L), nrow = nrow(at))
}

#' The multiplier of the scale a field asks for: the one it declares, else the
#' one its name or description names ("in billions", "(USD bn)", "thousands of
#' members"), else 1. Naming two scales is taken as naming none.
#' @noRd
field_scale <- function(name, field) {
  if (!is.null(field$scale)) return(.gr_field_scales[[field$scale]])
  # The last word of a name is read as if in brackets: "revenue_bn".
  own <- sub("\\s(\\S+)\\s*$", " (\\1)", field_words(name, NULL), perl = TRUE)
  s <- fold_numerals(paste(own, ";", as_chr1(field$description, "")))
  words <- scale_words()
  scale <- paste0("(", words$pattern, "|(?:bn|mn|mln|bln|trn)(?!\\p{L}))(?!-)")
  codes <- paste0(.gr_money$strong, "|", .gr_money$mid, "|", .gr_money$weak)
  money <- paste0("(?:\\p{Sc}|(?<!\\p{L})(?:", codes, "|", .gr_money$coin, ")(?!\\p{L}))")
  s <- gsub(paste0("(?i)(?<!\\p{L})(?:not|never|rather than|instead of) (?:(?:given|reported|expressed|stated|",
                   "written) )?(?:in )?", scale), " ", s, perl = TRUE)
  forms <- c(
    paste0("(?<!\\p{L})(?:in|en|em) (?:the |metric )?", scale),
    paste0("(?<!per )(?:[(\\[,;:]\\s*|(?<!\\p{L})or )", scale),
    paste0(money, "[\\s,(]*", scale),
    paste0(money, "[\\s(]*(mm|tn|[kmbt])(?![\\p{L}-])"),
    paste0("(?<!\\p{L})(?<!tens of )(?<!hundreds of )", scale, "(?<=s) of(?!\\p{L})"),
    paste0("(?:", money, "\\s*'?|\\(\\s*'?|(?<![0-9])'|(?<!\\p{L})in )(000)s?(?![0-9])"),
    # "MEUR", "k$" and, for a thousand euros, "TEUR".
    paste0("(?<![\\p{L}\\p{N}])([kmt])(?=\\p{Sc}|(?:", .gr_money$strong, ")(?!\\p{L}))"),
    "(?<![0-9])([\u4e07\u842c\u4ebf\u5104])(?=[\u5143\u5186\u4eba])")
  got <- lapply(paste0("(?i)", forms), function(f) captured(f, s)[, 1L])
  got[[7L]] <- chartr("t", "k", got[[7L]])
  got <- unlist(got)
  by <- c(words$by, .gr_digit_scale[.gr_money_scale], "000" = 1e3)
  names(by)[length(words$by) + seq_along(.gr_money_scale)] <- names(.gr_money_scale)
  got <- unique(unname(by[ifelse(got %in% names(by), got, sub("s$", "", got))]))
  if (length(got) == 1L) got else 1
}

#' Is `value` at the scale its field asks for, by the numbers of the quotation
#' that a scale follows?
#'
#' TRUE where one of them, in full, is the value at that scale: 1.2 or 1200
#' beside "$1.2B" for a field in billions or in millions. FALSE where the value
#' is one of them at another scale, as 1.2 and 1200 are for a field that names
#' none. NA where no scale stands at the number, or the value is none of them
#' at any scale (120), so that this says nothing. Of a range
#' ("$3.1-3.3B") the scale is both ends', unless the first number is the larger
#' ("$10 to $4.7 trillion"). A letter is a scale where
#' letter_reading() does not take it for a unit.
#' @noRd
at_field_scale <- function(value, quote, name, field) {
  if (!isTRUE(field$type %in% c("integer", "number"))) return(NA)
  v <- abs(suppressWarnings(as.numeric(value)))
  s <- fold_number_marks(to_utf8(as_chr1(quote, "")))
  a <- amounts(s)
  a <- a[vapply(seq_len(nrow(a)), function(i) letter_reading(a[i, ], name, field) != "unit", logical(1)), ]
  s <- fold_numerals(write_scales(s, a))
  lang <- quote_language(s, folded = TRUE)
  words <- scale_words(mil = !identical(lang, "en"))
  if (!grepl(words$pattern, s, perl = TRUE)) return(NA)
  spelled <- paste0("(?:", paste(c(names(.gr_number_words), names(.gr_fraction_words), "hundred", "an?"),
                                 collapse = "|"), ")")
  number <- paste0(
    "((?<![0-9.,/^])", .gr_money$number, "(?: ?[", paste(names(.gr_fraction_signs), collapse = ""),
    "]| and an? (?:half|quarter))?|(?<!\\p{L})", spelled, "(?:[ -]+(?:(?:and|of) )?", spelled, ")*(?!\\p{L}))")
  money <- paste0("(?i:[a-z]{0,3}\\p{Sc} ?|(?:", .gr_money$strong, "|", .gr_money$mid, "|", .gr_money$weak, ") ?)?")
  # Not a year before a dash: "2020 - 5 million users".
  year <- "(?!(?:19|20)[0-9]{2}(?![0-9.,]))"
  scaled <- paste0("(?:between ", money, year, number, " and |", year, number, " ?(?:-|to) ?)?", money, number,
                   "[*_)\\s-]*(", words$pattern, ")")
  g <- captured(scaled, s)
  if (!nrow(g)) return(NA)
  low <- paste0(g[, 1L], g[, 2L])
  numbers <- function(x) quote_numbers(paste(x, collapse = " ; "), lang = lang)
  # A range goes up, so in "between six hundred and two thousand" and in
  # "$10 to $4.7 trillion" the scale is the second number's alone.
  own <- nzchar(low) & vapply(seq_along(low), function(i) {
    isTRUE(max(numbers(low[i]), -Inf) > max(numbers(g[i, 3L]), -Inf))
  }, logical(1))
  shared <- nzchar(low) & !own
  bare <- c(low[shared], g[, 3L])
  full <- lapply(paste(bare, c(g[shared, 4L], g[, 4L])), numbers)
  bare <- lapply(bare, numbers)
  # Is `x` one of the amounts in full? Each is read beside its own number, as
  # quote_numbers() gives "1000 thousand" as 1000 too. Zero is zero at any scale.
  amount <- function(x) {
    any(mapply(function(f, b) value_among(x, f) && (x == 0 || !value_among(x, b)), full, bare))
  }
  asked <- v * field_scale(name, field)
  if (amount(asked)) return(TRUE)
  rest <- numbers(c(gsub(scaled, " ; ", s, perl = TRUE), low[own]))
  if (value_among(v, rest) || v %in% a$value[counted_letters(a, name, field)]) return(NA)
  if (value_among(v, unlist(full))) return(FALSE)
  # 4700 beside "$4.7 billion" is the amount in millions, unless the quotation
  # has the number the field asks for elsewhere.
  if (!value_among(asked, rest) && any(vapply(v * .gr_field_scales, amount, logical(1)))) FALSE else NA
}
