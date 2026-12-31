# doc-extract-letter.R: the letter after a number in the answer to a number
# field: "1.2 B", "3 T", "180m", "Zone 2B".
#
# The letter is a scale as often as a unit, and the bare number is only right
# for a unit. So the answer is refused unless the field or the quotation shows
# that the letter is a unit or part of a name, and a currency at the number, or
# a field that asks for money or a count, overrules a unit. Whether a space
# parts the two never matters. amounts() finds the numbers and their currency.

#' What a field's name or description says when a letter is a unit.
#'
#' Short lists of general words: the quantities each letter measures, as it is
#' written (a `K` may be kelvin, a `k` is a thousand but for that word), the
#' things that have a name with a letter in it, and the words of a count.
#' @noRd
.gr_letter_field <- local({
  mass <- "tonnes?|tons?|mass|weight|load|capacity"
  time <- "in (?:months|minutes)|duration|follow[- ]?up|time[- ]?points?|how long"
  list(
    T = paste0("tesla|field strength|applied field|magnet(?:ic)?|scanner|mri|", mass), t = mass,
    K = "kelvin|temperatures?", k = "kelvin",
    M = paste0("molar(?:ity)?|concentrations?|age|", time),
    m = paste0("met(?:re|er)s?|lengths?|heights?|widths?|depths?|thickness|distances?|diameter|altitude|",
               "elevation|spans?|", time),
    B = "bytes?|memory|storage|header|payload|packet|cache", b = "beats?|heart rate|pulse",
    name = "codes?|names?|identifiers?|zone|stage|grade|class|section|table",
    count = paste0("number of|how many|counts?|population|headcount|users|subscribers|employees|people|persons|",
                   "parameters?|tokens?"))
})

#' What the quotation says straight after the letter, or shortly before the
#' number, when the letter is a unit. After an M, the formula of a salt, a base
#' or an acid: it opens with a metal, "NH4", "HCl" or "H2", so that "5 M US
#' adults" has none.
#' @noRd
.gr_letter_after <- list(
  T = "scans?|scanners?|mri|magnets?|(?:magnetic )?fields?", t = "trucks?|per",
  K = NULL, k = NULL,
  M = paste0("(?-i:(?:Na|K|Li|Mg|Ca|Mn|Zn|Cu|Fe|Ni|Cs|NH4)(?:\\(|(?:Cl|Br|I|F|O|H|S|N|C|P)[0-9]*)+|HCl|H2SO4)|",
             "urea|tris|buffer|solution"),
  m = "tall|high|long|wide|deep|thick|away|apart|walk", B = NULL, b = "min")

.gr_letter_before <- list(T = "tesla|magnet(?:ic)?|mri|scan(?:s|ner|ners|ned)?|field strength",
                          K = "temperatures?|cooled|heated|annealed|kelvin")

.gr_letter_named <- paste0(
  "(?i)(?<!\\p{L})(?:zone|form|fig\\.?|figure|table|class|stage|grade|section|article|rule|part|phase|type|appendix|",
  "gate|room|route|block|building|hepatitis)[\\s\\h]*$")

#' Is the letter of one row of amounts() a "scale" or a "unit", or is it
#' "unknown"?
#' @noRd
letter_reading <- function(a, name, field) {
  s <- field_words(name, field)
  asks <- function(what) !is.null(what) && grepl(paste0("(?i)(?<!\\p{L})(?:", what, ")(?!\\p{L})"), s, perl = TRUE)
  after <- function(what) {
    !is.null(what) && grepl(paste0("(?i)^[\\s\\h]*/?(?:", what, ")(?![\\p{L}\\p{N}-])"), a$after, perl = TRUE)
  }
  if (a$scaled) return("scale")
  whole <- a$value == round(a$value)
  capital <- a$token %in% c("K", "M", "B", "T")
  # "40 B cells", "31 B-ALL patients", "Zone 2B", "72 b.p.m.", "500 B.C.",
  # but "2.7 b.y." is billions of years.
  part <- (a$token %in% c("B", "T") && whole &&
             (grepl(paste0("(?i)^[\\s\\h]*-?", .gr_money$cell), a$after, perl = TRUE) ||
                grepl("^-\\p{Lu}", a$after, perl = TRUE))) ||
    (capital && whole && a$value < 1000 && grepl(.gr_letter_named, a$before, perl = TRUE)) ||
    grepl("^\\.\\h?(?!y)\\p{L}(?!\\p{L})", a$after, perl = TRUE)
  if (part) return(if (money_field(name, field) && !whole) "scale" else "unit")
  # A prefix of "b" scales base pairs, and of anything else it is a unit's.
  if (a$letter %in% c("kb", "mb", "gb")) return(if (asks("base pairs?|bases|bp|nucleotides")) "scale" else "unit")
  if (money_field(name, field) || asks(.gr_letter_field$count) || a$token == "MM") return("scale")
  if (a$letter == "mm" || (a$token %in% c("m", "t", "b") && grepl("^/\\p{L}", a$after, perl = TRUE)) ||
      after(.gr_letter_after[[a$token]])) return("unit")
  # "1.2M particles", "80B transistors": what follows is what is counted.
  if (a$token != "m" && a$token != "t" &&
      grepl(paste0("^[\\s\\h]+(?!(?:versus|this|thus|plus|less|across|does|unless|always|samples|solutions)\\b)",
                   "\\p{Ll}{3,}s(?!\\p{L})"), a$after, perl = TRUE)) return("scale")
  near <- .gr_letter_before[[a$token]]
  if (asks(.gr_letter_field[[a$token]]) || (capital && asks(.gr_letter_field$name)) ||
      (!is.null(near) && grepl(paste0("(?i)(?<!\\p{L})(?:", near, ")(?!\\p{L})"), a$before, perl = TRUE))) {
    return("unit")
  }
  "unknown"
}

#' An answer without the letter after its number where that is a unit or part
#' of a name, NULL where the answer is refused, and as it is where it has no
#' such letter. The letter is judged where the quotation has the same amount,
#' by its value ("1.20 B" is "$1.2 B"), and else in the answer itself.
#' @noRd
letter_answer <- function(raw, quote, name, field) {
  if (!isTRUE(field$type %in% c("integer", "number")) || !is.character(raw) || length(raw) != 1L) return(raw)
  own <- amounts(fold_number_marks(to_utf8(raw)))
  # "5 MLN" and "45 TN" are left to numeric_token().
  if (nrow(own) != 1L || (own$token %in% c("MLN", "TN") && !own$scaled && !money_field(name, field))) return(raw)
  at <- amounts(fold_number_marks(to_utf8(as_chr1(quote, ""))))
  at <- at[which(at$value == own$value & at$letter == own$letter), ]
  if (!nrow(at)) at <- own
  read <- unique(vapply(seq_len(nrow(at)), function(i) letter_reading(at[i, ], name, field), character(1)))
  if (any(read == "scale") || !any(read == "unit")) return(NULL)
  raw <- fold_number_marks(to_utf8(raw))
  paste(substr(raw, 1L, own$from - 1L), substring(raw, own$to))
}

#' `value` where a number of the quotation gives it in full, by a letter that is
#' no unit there: 1.2e12 for "1.2 T" in a field that asks for money. Else NULL.
#' @noRd
letter_value <- function(value, quote, name, field) {
  if (!isTRUE(field$type %in% c("integer", "number"))) return(NULL)
  v <- abs(suppressWarnings(as.numeric(value)))
  a <- amounts(fold_number_marks(to_utf8(as_chr1(quote, ""))))
  full <- a$value * .gr_digit_scale[.gr_money_scale[a$letter]]
  a <- a[which(abs(full - v) <= 8 * .Machine$double.eps * v), ]
  for (i in seq_len(nrow(a))) if (letter_reading(a[i, ], name, field) != "unit") return(v)
  NULL
}
