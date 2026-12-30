# doc-verify-figure.R: the figures a written review states, looked for in
# the rows each sentence cites.
#
# WHY THIS FILE EXISTS
# The citation check walks a sentence back to a row: `[study 3]` names a row
# that exists and that the section was given. It says nothing about what the
# sentence says that row says, and the numbers are the part of a review a
# reader copies into their own work. "d = 0.61 [study 3]" over a row reporting
# 0.41, or "1,240 participants" over a row of 1,204, passed every check the
# write-up made: the marker was honest, so the sentence was clean. And a
# revision pass could turn 0.41 into 0.61 after the fact, since the guard on
# revisions counts hedges and markers and never looks at a digit.
#
# A figure is the one part of a claim that can be checked without reading it:
# either the cited row has the number or it does not. So every figure in every
# sentence is looked for in what the writer was shown for that sentence: the
# rows it cites as render_studies() showed them, the question, the section's
# brief, and with claims the claims resting on those rows. A figure found
# nowhere is reported. It checks transcription, not truth: a figure the row
# carries can still be the wrong figure for the sentence, and the row can be
# wrong. What it rules out is the figure that came from nowhere.
#
# It is forgiving about form, because a writer that copies 0.613 as .61, 1,204
# as 1204 or 45.2 million as 45,200,000 has copied it, and a check that cried
# wolf at each of those would be switched off. It is not forgiving about
# precision: a figure is compared with what backs it at the precision the
# sentence wrote it to, so "30%" is not 0.32 rounded to 0.3, nor a pooled
# "d = 0.38" a row's 38.5% read as a proportion and rounded. Comparing rounded
# strings found both. Nothing here sends a request or changes one, so it runs
# on every write-up; and it marks no section partial, which means a citation
# that cannot be trusted.
#
# A revision gets the stricter rule. A pass may not add anything, so a figure in
# the revision that its draft did not have, in any form, is never an edit:
# figure_guard() refuses it, as strength_guard() refuses a dropped hedge.

#' Scale words a figure may carry, and the power of ten each stands for.
#'
#' Spelled out after a space ("45.2 million"), abbreviated only when glued to
#' the figure ("$45.2m", "3bn") or beside a currency ("$1.2 B", "$2.5T"; see
#' money_scales()): "5 m" is as often five metres. A scaled
#' figure is also read at its full value, so "45.2 million" in a sentence is
#' found in a row that says 45,200,000, and the other way round.
#' @noRd
.gr_figure_scale <- c(thousand = 3L, million = 6L, billion = 9L, trillion = 12L,
                      k = 3L, m = 6L, mn = 6L, b = 9L, bn = 9L, tn = 12L)

#' @noRd
.gr_figure_scale_re <- paste0("^(?:[[:space:]]*(thousand|million|billion|trillion)\\b|",
                              "(k|m|mn|b|bn|tn)\\b)")

#' A power of ten after a figure, which scales it as a word does, either way:
#' "2 x 10^-8", the same with a times sign and a superscript exponent, and
#' "2e-08" are each 0.00000002. The exponent is the one group, in ASCII or
#' superscript digits.
#' @noRd
.gr_figure_power_re <- paste0(
  "^(?|[[:space:]]*[x\u00d7\u22c5\u00b7*][[:space:]]*10",
  "(?|\\^[[:space:]]*\\(?[[:space:]]*([-+\u2212]?[0-9]{1,3})\\)?|",
  "([\u207a\u207b]?[\u2070\u00b9\u00b2\u00b3\u2074-\u2079]{1,3}))",
  "|[eE]([-+]?[0-9]{1,3}))(?![0-9])")

#' A figure in E notation, as as.character() writes a double: "1e+05",
#' "4e-05". Read whole in what backs a figure, so a numeric field of 100000,
#' shown to the writer as "1e+05", backs "100,000".
#' @noRd
.gr_figure_sci_re <- "(?<![0-9.])[0-9]+(?:\\.[0-9]+)?[eE][-+]?[0-9]+(?![0-9])"

#' What may follow a figure to make it a percentage, which is also read as a
#' proportion: "45%" in a sentence is found in a row that says 0.45.
#' @noRd
.gr_figure_pct <- "^[[:space:]]*(?:%|\uff05|per[[:space:]]?cent\\b|percent\\b|pc\\b)"

#' What may follow a figure to make it a difference in points ("a 9.4
#' percentage-point gain", "4.5 points"), which may be the difference of two
#' figures in the rows cited: "38.5% vs 29.1%". Not a percentage of anything.
#' @noRd
.gr_figure_points <- "^[[:space:]-]*(?:percentage[[:space:]-]+)?points?\\b|^[[:space:]]*pp\\b"

#' Number words a row may use where the review writes digits. Read in what
#' backs a figure only, never as a figure to check: "three trials" in a review
#' restates nothing a row has to carry, and "a 12-week trial" over a row that
#' says "twelve weeks" copied it.
#' @noRd
.gr_figure_units <- c(zero = 0L, one = 1L, two = 2L, three = 3L, four = 4L, five = 5L,
                      six = 6L, seven = 7L, eight = 8L, nine = 9L, ten = 10L, eleven = 11L,
                      twelve = 12L, thirteen = 13L, fourteen = 14L, fifteen = 15L,
                      sixteen = 16L, seventeen = 17L, eighteen = 18L, nineteen = 19L,
                      dozen = 12L, hundred = 100L)

#' @noRd
.gr_figure_tens <- c(twenty = 20L, thirty = 30L, forty = 40L, fifty = 50L, sixty = 60L,
                     seventy = 70L, eighty = 80L, ninety = 90L)

#' A figure: digits grouped in threes by commas, apostrophes ("3'500") or the
#' no-break and thin spaces, or in the Indian style ("1,20,000"), an optional
#' decimal part, or a decimal with no leading zero (".61",
#' as APA style writes a correlation). Not a sign: "-0.4" and "a fall of 0.4"
#' state the same figure, and which way it went is a word matter this does not
#' read. A range "0.32-0.90", with a hyphen or a dash, is two figures.
#' @noRd
.gr_figure_re <- paste0(
  "(?<![0-9.,])(?:[0-9]{1,3}(?:[,'\u2019\u00a0\u2009\u202f][0-9]{3})+(?![0-9])|",
  "[1-9][0-9]?(?:,[0-9]{2})+,[0-9]{3}(?![0-9])|[0-9]+)(?:\\.[0-9]+)?",
  "|(?<![0-9.])\\.[0-9]+")

#' Numbers that are conventions rather than findings, taken out before a
#' sentence is read: the level of an interval ("95% CI" restates no row), a
#' significance threshold ("p < .001", over a row reporting p = 0.0004; "p >
#' 0.10", "p value below 0.05") and a significance level ("at the 5% level").
#' Not after "=" or "of": "p = 0.05" and "a p value of 0.05" report a value.
#' Each pattern keeps what it captured and drops the number.
#' @noRd
.gr_figure_conventions <- c(
  paste0("(?i)\\b(?:80|90|95|99)(?:\\.0+)?[[:space:]]*(?:%|per[[:space:]]?cent)",
         "([[:space:]]*(?:CIs?|CrIs?|PIs?|UIs?|confidence|credible|prediction|uncertainty)\\b)"),
  paste0("(?i)(\\bp[[:space:]]*(?:-?[[:space:]]*values?)?[[:space:]]*",
         "(?:(?:was|were|is|are)[[:space:]]+)?(?:<=?|>=?|=<|=>|\u2264|\u2265|",
         "(?:less|lower|smaller|greater|higher)[[:space:]]+than|",
         "below|under|above|over|exceeding)[[:space:]]*)0?\\.(?:1|05|01|005|001|0001)0*(?![0-9])"),
  paste0("(?i)(\\bat[[:space:]]+the[[:space:]]+)(?:(?:1|5|10)(?:\\.0+)?[[:space:]]*",
         "(?:%|per[[:space:]]?cent)|0?\\.(?:1|05|01|001)0*)",
         "(?=[[:space:]]+(?:significance[[:space:]]+)?level\\b)"))

#' Words before a figure that make it approximate or a bound, and so let it
#' stand for a value near it: "about 1,200 participants" over a row of 1,204,
#' "more than 1,000" over the same. By default (gr_synthesise()'s
#' `figure_bands`) `about` is within a tenth either way; `over` up to a quarter
#' above; `under` up to a quarter below. Read only after
#' every other test has failed, so "over 12 weeks" over a row of 12 weeks is
#' found as written. A "no" or "not" before a bound turns it round: "no more
#' than 120" is at most 120. Matched on text with its white space folded.
#' @noRd
.gr_figure_qualifiers <- c(
  about = paste0("(?:\\b(?:about|approximately|approx\\.?|around|roughly|nearly|almost|",
                 "close to|some|circa|ca\\.|c\\.|an estimated|estimated)|~|\u2248|\u223c)$"),
  over = paste0("(?:(?<!\\bno )(?<!\\bnot )\\b(?:more than|over|above|exceeding|in excess of|",
                "greater than|higher than)|\\b(?:at least|upwards of|",
                "not? (?:fewer than|less than|lower than|under|below))|>=?|\u2265)$"),
  under = paste0("(?:(?<!\\bno )(?<!\\bnot )\\b(?:fewer than|less than|under|below|lower than)|",
                 "\\b(?:up to|at most|not? (?:more than|greater than|higher than|over|above|",
                 "exceeding|in excess of))|<=?|\u2264)$"))

#' @noRd
figure_none <- function() {
  list(written = character(0), value = character(0), digits = integer(0), pct = logical(0),
       points = logical(0), scale = integer(0), qualifier = character(0))
}

#' A figure written as digits, in one canonical form: no grouping, no leading
#' zeros before the point, none trailing after it. "0.61" and ".61", "45.2"
#' and "45.20", "1,204" and "1204" are the same string.
#' @noRd
figure_canon <- function(x) {
  if (!length(x)) return(character(0))
  x <- gsub("[^0-9.]", "", x)
  has <- grepl(".", x, fixed = TRUE)
  int <- sub("\\..*$", "", x)
  frac <- ifelse(has, sub("^[^.]*\\.", "", x), "")
  int <- sub("^0+", "", int)
  int[!nzchar(int)] <- "0"
  frac <- sub("0+$", "", frac)
  ifelse(nzchar(frac), paste0(int, ".", frac), int)
}

#' A canonical figure with its decimal point moved `k` places right (`k < 0`:
#' left), by moving the point in the string, so "45.2" times a million is
#' exactly 45200000 and not whatever the product of two doubles rounds to.
#' @noRd
figure_shift <- function(x, k) {
  if (!length(x) || !k) return(x)
  has <- grepl(".", x, fixed = TRUE)
  int <- sub("\\..*$", "", x)
  frac <- ifelse(has, sub("^[^.]*\\.", "", x), "")
  if (k > 0L) {
    digits <- paste0(int, frac, strrep("0", k))
    at <- nchar(int) + k
  } else {
    digits <- paste0(strrep("0", -k), int, frac)
    at <- nchar(int)
  }
  figure_canon(paste0(substr(digits, 1L, at), ".", substring(digits, at + 1L)))
}

#' A text with every citation in it taken out, so the ids are not read as
#' figures: the markers the check reads, brackets that open like one and do
#' not parse ("[studies 1 to 7]"), claim markers a writer echoes from its
#' prompt, and ids written bare in prose ("as study 12 found", "studies 11, 12
#' and 14", "studies 12 to 15").
#'
#' The bare form is not the marker's list grammar. Without its bracket nothing
#' ends the list, and in "In study 3, 860 patients" the 860 was read as a
#' second id and never checked. In prose, then, a number after a comma is an id
#' only when the word is repeated ("study 1, study 7"), or after the plural in
#' a list that closes with "and" ("studies 11, 12 and 14"), once: "in study 3,
#' 120 and 900 adults" and "studies 3 and 12, 120 and 900 adults" give 120.
#'
#' Nor is it an id where the words before say which study without its number
#' ("in this study 860 patients", "in the present study 45%"; see
#' study_described()), after a plural with one number ("the studies 860
#' patients"), or where it is a percentage or goes on as a longer figure: those
#' were taken out and never checked.
#'
#' `ids` are the studies there are. With them a bare number is an id only when
#' it is one of them: which words come before "study" cannot all be listed, and
#' "in the heart failure study 860 patients" is a figure in a review of 20
#' studies. One that is also a study's number may still be taken for its id.
#' NULL when they are not known: any number is one. `row = TRUE` reads a row of
#' the table, whose "study 12" is no citation of ours and stays; a list or a
#' range of studies in it is taken out, so that it backs no figure.
#' @noRd
figure_unmark <- function(txt, word = "study", ids = NULL, row = FALSE) {
  g <- cite_grammar(word)
  txt <- gsub(g$marker, " ", txt, perl = TRUE, ignore.case = TRUE)
  txt <- gsub(sprintf("\\[%s%s[^\\]\\[]*\\]", g$word, g$space), " ", txt, perl = TRUE,
              ignore.case = TRUE)
  txt <- gsub("\\[claims?[^]\\[]*\\]", " ", txt, perl = TRUE, ignore.case = TRUE)
  sp <- g$space
  bare <- function(w, plural, num) {
    sep <- sprintf("%s*(?:[,;&]|and)(?:%s*(?:and|&))?%s*", sp, sp, sp)
    closed <- sprintf("(?:%s*[,;]%s*%s)*%s*,?%s*(?:and|&)%s*%s", sp, sp, num, sp, sp, sp, num)
    # A plural takes a range, or a list; with one number it names no study.
    range <- sprintf("(?=[0-9]+%s*(?:[-\u2010-\u2015\u2212]|to\\b|through\\b)%s*[0-9])%s", sp, sp, num)
    several <- sprintf("\\b%s%s+(?:%s%s|%s|%s(?=%s(?:%s|%s)%s+[0-9]))", plural, sp, num, closed, range, num,
                       sep, w, plural, sp)
    # What study_described() matches is passed over whole, and no id is sought
    # in it.
    one <- if (row) "" else sprintf("|\\b%s%s+%s", w, sp, num)
    sprintf("%s(*SKIP)(*FAIL)|(?:%s%s)(?:%s(?:%s|%s)%s+%s)*", study_described(w, plural, sp),
            several, one, sep, w, plural, sp, num)
  }
  # A range in prose may be written out, and is tried first: the dash form
  # takes "12" of "12 to 15" alone and is never asked again.
  # Atomic, so that no part of a figure is taken for an id.
  whole <- sprintf("(?![0-9]|\\.[0-9]|(?:,[0-9]{2})*[,'\u2019][0-9]{3}(?![0-9])|%s*(?:%%|per%s?cent\\b))", sp, sp)
  num <- sprintf("(?>[0-9]+%s+(?:to|through)%s+[0-9]+|%s)%s", sp, sp, g$number, whole)
  plural <- if (identical(word, "study")) "studies" else paste0(word, "s")
  m <- gregexpr(bare(word, plural, num), txt, perl = TRUE, ignore.case = TRUE)
  regmatches(txt, m) <- lapply(regmatches(txt, m), function(hit) {
    if (is.null(ids) || row) return(rep(" ", length(hit)))
    # The numbers of studies there are not stay where they stood.
    vapply(hit, function(h) {
      n <- gregexpr("[0-9]+", h)
      known <- as.numeric(regmatches(h, n)[[1L]]) %in% ids
      if (all(known)) return(" ")
      regmatches(h, n) <- list(ifelse(known, "", regmatches(h, n)[[1L]]))
      h
    }, character(1), USE.NAMES = FALSE)
  })
  gsub(bare("claim", "claims", paste0("(?>[0-9]+)", whole)), " ", txt, perl = TRUE, ignore.case = TRUE)
}

#' A pattern for "study" or "studies" after words that say which one, so that a
#' number after it is a figure: "this study", "their study", "Smith's study",
#' "the present study", "a large Danish study", "a randomised, double-blind,
#' placebo-controlled study", "two studies".
#'
#' Any number of words that studies are often described by may stand between,
#' with commas or "and" among them, and one other word. A comma or "and" right
#' before "study" ends the description: "the two trials, study 12". The other
#' word is no preposition or conjunction, as in "each arm of study 12"; nor,
#' unless it comes first after "a" or "the", a verb, as in "this contradicts
#' study 12" and "the two authors cite study 12". What may follow it is less,
#' for "the review excluded study 12" names one. "The studies" alone may be
#' followed by ids: "the studies 12 to 15".
#' @noRd
study_described <- function(w, plural, sp) {
  end <- "(?![\\p{L}\\p{N}])"
  any_of <- function(...) paste0("(?:", paste(c(...), collapse = "|"), ")", end)
  number <- c("two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve")
  points <- c("this", "that", "these", "those")
  owner <- c("a", "an", "each", "every", "per", "any", "no", "another", "one", "other", "same",
             "single", "which", "what", "our", "my", "your", "their", "its", "his", "her", "whose",
             "first", "second", "third")
  # These go with the plural: "both study 12 and study 14" names two.
  several <- c("some", "all", "both", "most", "many", "few", "several", "other", number)
  plain <- c("present", "current", "whole", "entire", "full", "overall", "main", "primary", "original",
             "initial", "final", "new", "newer", "old", "older", "recent", "early", "earlier", "later",
             "previous", "prior", "large", "larger", "small", "smaller", "big", "bigger", "long",
             "longer", "short", "shorter", "randomi[sz]ed", "non-?randomi[sz]ed", "blinded",
             "unblinded", "controlled", "uncontrolled", "clinical", "observational", "experimental",
             "prospective", "retrospective", "longitudinal", "international", "national", "regional")
  usual <- c(plain, number, "one", "first", "second", "third", "fourth", "fifth", "last", "only", "own",
             "same", "other", "single", "double", "triple", "blind", "open", "label", "placebo",
             "sham", "active", "actively", "well", "pilot", "parent", "index", "largest", "smallest",
             "biggest", "longest", "eligible", "nested", "cross-?sectional", "sectional", "cohort",
             "control", "case-?control", "crossover", "multi-?(?:cent(?:re|er)|national|site)",
             "follow-?up", "extension", "feasibility", "validation", "replication", "safety",
             "efficacy", "registry", "birth", "twin", "field", "population", "community", "hospital",
             "diabetes", "genetics", "united", "states", "netherlands", "wales")
  # After a noun these may be its verb: "the authors published study 12".
  verbal <- c("included", "excluded", "combined", "pooled", "completed", "extended", "published",
              "unpublished", "selected", "matched")
  link <- any_of("of", "in", "on", "at", "by", "to", "for", "from", "with", "within", "without", "than",
                 "as", "and", "or", "but", "nor", "vs", "versus", "via", "per", "like", "unlike", "into",
                 "over", "under", "after", "before", "since", "until", "between", "among", "across",
                 "against", "about", "while", "where", "when", "if", "that", "because", "except", "see",
                 "including", "excluding", "citing", "using", "regarding", "concerning", "resembling",
                 "is", "are", "was", "were", "be", "has", "have", "had", "did", "do", "does", "may",
                 "can", "not", w, plural)
  # "Analysis" and "illness" are none.
  verb <- paste0("(?:[\\p{L}-]*(?:(?<![ius])s|ed)|cite|confirm|support|match|follow|contradict|exceed|agree|",
                 "include|resemble|mirror|echo|extend|repeat|replicate|reflect|call|found|led|made|ran|",
                 "saw|gave|began|met|used|use)", end)
  hyphen <- "[-\u2010\u2011\u2013]"
  word <- "[\\p{L}\\p{N}][\\p{L}\\p{N}'\u2019\u2010\u2011\u2013-]*"
  free <- sprintf("(?!%s)%s", link, word)
  noun <- sprintf("(?!%s)%s", verb, free)
  study <- sprintf("(?:%s|%s)\\b", w, plural)
  # Between describing words, not before "study". "Of the two, only study 12"
  # and "the pilot, notably study 12" describe none.
  aside <- sprintf("(?!%s|%s|(?!only\\b|early\\b)\\p{L}+ly%s+%s)", study,
                   any_of("both", "either", "neither", "even", "perhaps", "just", "also", "then"), sp, study)
  gap <- sprintf("(?:%s*,%s*(?:and%s+)?(?!only\\b)%s|%s+(?:and|or|but)%s+%s|%s+)",
                 sp, sp, sp, aside, sp, sp, aside, sp)
  # A name or an adjective made of one: "Danish", "Framingham".
  name <- sprintf("(?!%s|%s)(?-i:\\p{Lu})%s", link, verb, sub("^\\[[^]]*\\]", "", word))
  phase_no <- "(?:[0-9]+[abc]?|iv|i{1,3}[abc]?|one|two|three|four)"
  phase <- sprintf("phases?%s+%s(?:%s*(?:/|%s)%s*%s)?%s", sp, phase_no, sp, hyphen, sp, phase_no, end)
  # A verb may have a hyphen too: "the authors re-analysed study 12".
  joined <- sprintf("[\\p{L}\\p{N}]+(?:%s[\\p{L}\\p{N}]+)+%s", hyphen, end)
  design <- sprintf("[\\p{L}\\p{N}-]+%s(?:controlled|based|blinded|randomi[sz]ed)%s", hyphen, end)
  based <- sprintf(paste0("(?:population|community|hospital|school|home|web|registry|practice|industry)%s+",
                          "(?:based|funded|sponsored)%s"), sp, end)
  adverb <- sprintf("\\p{L}+ly(?!%s+%s)%s", sp, study, end)
  after <- c(any_of(usual), phase, design, based, adverb, sprintf("(?!%s)%s", verb, joined), name)
  first <- c(after, any_of(verbal), sprintf("(?!re%s)%s", hyphen, joined), paste0("un\\p{L}+ed", end))
  # Each run of words is read one way only, so that a long one takes no longer.
  run <- function(v, n) sprintf("(?:(?:%s)%s)%s+", paste(v, collapse = "|"), gap, n)
  told <- sprintf("(?:%s|%s)%s+\\p{L}+ed%s", any_of(plain), adverb, sp, end)
  others <- run(after, "*")
  pointed <- sprintf("%s(?:%s%s+%s)?", run(first, "*"), noun, sp, others)
  owned <- sprintf("(?:%s(?:%s%s+%s)?|%s%s+%s)?", run(c(told, first), "+"), noun, sp, others,
                   free, sp, others)
  possessor <- "\\p{L}+(?:'s|\u2019s|s'|s\u2019)"
  # The first group is set where only the plural may follow.
  sprintf(paste0("(?<![\\p{L}\\p{N}'\u2019-])(?:%s%s+%s%s|",
                 "(?:(%s|[0-9]+(?=%s+%s\\b))|%s|%s|the(?!%s+%s\\b))%s+%s(?(1)%s\\b|%s))"),
          any_of(points), sp, pointed, study,
          any_of(several), sp, plural, any_of(owner), possessor, sp, plural, sp, owned, plural, study)
}

#' The figures a text states.
#'
#' `strict = TRUE` reads a sentence being checked, and leaves out what is not
#' a finding: a number glued to a letter or to a word by a hyphen ("COVID-19",
#' "IL-6", "HbA1c", "SF-36"), an ordinal ("2nd"), a decade ("1990s"), the
#' conventions in .gr_figure_conventions, and a whole number below ten that is
#' not a percentage or scaled. Those last are counts of studies, arms, doses
#' and phases as often as findings, and a review writes them as it likes;
#' readers would learn to ignore a check that flagged "2 of the trials", and
#' miss the figures that matter. `strict = FALSE` reads what backs a figure, and keeps every number.
#'
#' Returns the figures as `written` (the digits as they stand), `value`
#' (canonical), `digits` (decimal places as written: the precision it was
#' given to), `pct`, `points`, `scale` (a power of ten, 0 for none, below 0
#' for "4 x 10^-4") and
#' `qualifier` (one of the names of .gr_figure_qualifiers, or NA). `ids` and
#' `row` are figure_unmark()'s.
#' @noRd
figure_find <- function(text, word = "study", strict = TRUE, ids = NULL, row = FALSE) {
  txt <- fold_decimal_digits(fold_width(mark_utf8(as_chr1(text, ""))))
  if (!grepl("[0-9]", txt)) return(figure_none())
  txt <- money_scales(figure_unmark(txt, word, ids, row))
  if (strict) {
    for (p in .gr_figure_conventions) txt <- gsub(p, "\\1", txt, perl = TRUE)
  }
  # `shown` is what the text wrote; `txt` has a decimal comma or middle dot as a
  # point, character for character.
  shown <- txt
  txt <- figure_decimals(txt)
  m <- gregexpr(.gr_figure_re, txt, perl = TRUE)[[1]]
  if (m[1] < 0L) return(figure_none())
  st <- as.integer(m)
  en <- st + attr(m, "match.length") - 1L
  written <- substring(txt, st, en)
  before <- substring(txt, pmax(1L, st - 40L), st - 1L)
  # One for one: a no-break or thin space before "million" or "%" is a space.
  after <- gsub("\\h", " ", substring(txt, en + 1L, en + 24L), perl = TRUE)
  value <- figure_canon(written)
  digits <- nchar(sub("^[^.]*\\.?", "", gsub("[^0-9.]", "", written)))
  pct <- grepl(.gr_figure_pct, after, perl = TRUE, ignore.case = TRUE)
  points <- grepl(.gr_figure_points, after, perl = TRUE, ignore.case = TRUE)
  # One sign for both ends of a range: "45-50%", "between 45 and 50%".
  n <- length(st)
  if (n > 1L && any(pct)) {
    between <- substring(txt, en[-n] + 1L, st[-1L] - 1L)
    range <- grepl("^[[:space:]]*(?:[-\u2010-\u2015\u2212]|to\\b)[[:space:]]*$", between, perl = TRUE) |
      (grepl("^[[:space:]]+and[[:space:]]+$", between, perl = TRUE) &
         grepl("\\bbetween[[:space:]]+$", before[-n], perl = TRUE, ignore.case = TRUE))
    pct[-n] <- pct[-n] | (range & pct[-1L])
  }
  hit <- regexpr(.gr_figure_scale_re, after, perl = TRUE, ignore.case = TRUE)
  sw <- rep("", length(after))
  sw[hit > 0L] <- lower_text(gsub("[^A-Za-z]", "", regmatches(after, hit)))
  scale <- ifelse(nzchar(sw), .gr_figure_scale[sw], 0L)
  scale[is.na(scale)] <- 0L
  # A power of ten, which may make it smaller as well. Its base and exponent
  # are no figures of their own: "4 x 10^-4" over a row of 0.0004 flagged the
  # 10.
  pw <- regexpr(.gr_figure_power_re, after, perl = TRUE)
  power <- which(pw > 0L)
  inside <- rep(FALSE, length(st))
  if (length(power)) {
    cs <- attr(pw, "capture.start")[power, 1L]
    ex <- substring(after[power], cs, cs + attr(pw, "capture.length")[power, 1L] - 1L)
    ex <- gsub("\u207a", "+", gsub("[\u207b\u2212]", "-", ex, perl = TRUE), fixed = TRUE)
    ex <- chartr("\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079", "0123456789", ex)
    scale[power] <- as.integer(ex)
    span_end <- en[power] + attr(pw, "match.length")[power]
    inside <- vapply(st, function(s) any(s > en[power] & s <= span_end), logical(1))
  }
  b <- lower_text(sub("[[:space:]$\u00a3\u20ac\u00a5(]*$", "", before, perl = TRUE))
  b <- gsub("[[:space:]\u00a0]+", " ", b, perl = TRUE)
  qualifier <- rep(NA_character_, length(b))
  for (q in rev(names(.gr_figure_qualifiers))) {
    qualifier[grepl(.gr_figure_qualifiers[[q]], b, perl = TRUE)] <- q
  }
  keep <- rep(TRUE, length(value))
  if (strict) {
    # \\z, as $ also matches before a last line break: "enrolled\n48" is not glued.
    glued <- grepl("\\p{L}[-\u2010\u2011\u2013]?\\z", before, perl = TRUE)
    ordinal <- grepl("^(?:st|nd|rd|th)\\b", after, perl = TRUE, ignore.case = TRUE)
    # A decade of years ("1990s"), or of age after a word that says so ("in
    # their 60s", "the mid-40s", "50s and 60s"): "rest intervals of 60s" are
    # seconds, and a figure.
    decade <- grepl("^'?s\\b", after, perl = TRUE) &
      (grepl("^[0-9]{3}0$", written) |
         (grepl("^[1-9]0$", written) &
            grepl(paste0("(?:\\b(?:their|his|her|the|early|mid|late)|[1-9]0'?s[[:space:]]+",
                         "(?:and|or|to))[[:space:]'\u2019-]*$"),
                  before, perl = TRUE, ignore.case = TRUE)))
    small <- digits == 0L & nchar(value) == 1L & !pct & scale == 0L
    keep <- !(glued | ordinal | decade | small | inside)
  }
  list(written = substring(shown, st, en)[keep], value = value[keep], digits = as.integer(digits[keep]),
       pct = pct[keep], points = points[keep], scale = as.integer(scale[keep]),
       qualifier = qualifier[keep])
}

#' `txt` with every decimal comma ("0,61", "13,4") and middle dot (the
#' Lancet's "0<U+00B7>41") as a decimal point, and nothing moved.
#'
#' Read as they stood, "0,61" was no figure at all, "13,4" was 13, and
#' "0<U+00B7>41" was 41. Not a thousands comma ("1,204"), not one that lists
#' ("arms 1,2 and 3", comma_listed()), nor the dot of "3<U+00B7>10^8", which
#' multiplies.
#' @noRd
figure_decimals <- function(txt) {
  txt <- gsub(paste0("(?<=[0-9])\u00b7(?=[0-9])(?!10[[:space:]]*(?:\\^|",
                     "[\u207a\u207b\u2070\u00b9\u00b2\u00b3\u2074-\u2079]))"), ".", txt, perl = TRUE)
  if (!grepl("[0-9],[0-9]", txt, perl = TRUE)) return(txt)
  m <- gregexpr("(?<![0-9.,])(?:0,[0-9]+|[0-9]+,[0-9]{1,2})(?![0-9]|[.,][0-9])", txt, perl = TRUE)
  g <- regmatches(txt, m)[[1L]]
  if (!length(g)) return(txt)
  one <- startsWith(g, "0,") |
    !vapply(seq_along(g), function(i) comma_listed(txt, m[[1L]][i], g[i]), logical(1))
  # A list's comma parts two figures, and a figure straight after one is not
  # read as a figure.
  g <- ifelse(one, sub(",", ".", g, fixed = TRUE), sub(",", ";", g, fixed = TRUE))
  regmatches(txt, m) <- list(g)
  txt
}

#' The number words in a text, as values: "twelve", "forty-five", "a dozen".
#' Up to ninety-nine, and "hundred".
#' @noRd
figure_words <- function(text) {
  low <- lower_text(as_chr1(text, ""))
  if (!grepl("[a-z]", low)) return(numeric(0))
  units <- .gr_figure_units[.gr_figure_units >= 1L & .gr_figure_units <= 9L]
  tens_re <- sprintf("\\b(%s)(?:[- \u2010\u2011]+(%s))?\\b",
                     paste(names(.gr_figure_tens), collapse = "|"),
                     paste(names(units), collapse = "|"))
  m <- gregexpr(tens_re, low, perl = TRUE)
  tens <- regmatches(low, m)[[1]]
  out <- vapply(tens, function(t) {
    w <- strsplit(t, "[- \u2010\u2011]+", perl = TRUE)[[1]]
    as.numeric(.gr_figure_tens[[w[1]]] + if (length(w) > 1L) units[[w[2]]] else 0L)
  }, numeric(1), USE.NAMES = FALSE)
  # Taken out before the units are read, or "forty-five" was 5 as well as 45.
  regmatches(low, m) <- list(rep(" ", length(tens)))
  one <- regmatches(low, gregexpr(sprintf("\\b(?:%s)\\b",
                                          paste(names(.gr_figure_units), collapse = "|")),
                                  low, perl = TRUE))[[1]]
  unique(c(out, as.numeric(.gr_figure_units[one])))
}

#' Every value a text could be backing, in every form a faithful writer may
#' give it. `raw` is what the text wrote: its figures, read with digits
#' grouped by a space and with a decimal comma as well, and its number words.
#' `derived` is what this works out from them: a scaled figure at full value,
#' a percentage as a proportion.
#'
#' Apart because a figure may round what a row wrote and not what this worked
#' out. Rounding both, a pooled "d = 0.38" no study reported matched a row's
#' "38.5%", read as 0.385 and rounded; the writer that turns a row's
#' percentage into a proportion copies it exactly or has done arithmetic.
#'
#' `scaled` holds the scaled figures of `derived` alone, and `bare` the `raw`
#' figures that had no scale: "45.2 million" is no 45.2 for "45.2 billion" to
#' be found in, but a plain 45.2, as a column in millions gives it, is one.
#' @noRd
figure_values <- function(text, word = "study", ids = NULL, row = FALSE) {
  txt <- as_chr1(text, "")
  if (!nzchar(txt)) return(figure_pool(list()))
  f <- figure_find(txt, word, strict = FALSE, ids = ids, row = row)
  sc <- f$scale != 0L
  scaled <- as.numeric(unlist(Map(figure_shift, f$value[sc], f$scale[sc]), use.names = FALSE))
  derived <- c(scaled, as.numeric(figure_shift(f$value[f$pct], -2L)))
  # Digits grouped by an ordinary space ("1 204", as SI style writes it), and
  # a decimal comma ("45,2"): ambiguous in a sentence being checked, but in
  # what backs it, reading them both ways can only find more.
  grp <- regmatches(txt, gregexpr("(?<![0-9.,])[0-9]{1,3}(?: [0-9]{3})+(?![0-9])", txt,
                                  perl = TRUE))[[1]]
  dec <- regmatches(txt, gregexpr("(?<![0-9.,])[0-9]+,[0-9]{1,2}(?![0-9]|,[0-9])", txt,
                                  perl = TRUE))[[1]]
  # E notation is what the row wrote, as render_studies() shows a numeric
  # field, so rounding it is copying it: "0.00004" for "4.12e-05".
  sci <- regmatches(txt, gregexpr(.gr_figure_sci_re, txt, perl = TRUE))[[1]]
  # Not the digits of a figure read with its scale: "45,2 million" is no 45.2.
  dec <- setdiff(as.numeric(figure_canon(sub(",", ".", dec, fixed = TRUE))), as.numeric(f$value[sc]))
  other <- c(as.numeric(c(figure_canon(grp), sci)), dec, figure_words(txt))
  list(raw = unique(c(as.numeric(f$value), other)), derived = unique(derived),
       bare = unique(c(as.numeric(f$value[!sc]), other)), scaled = unique(scaled))
}

#' A sentence with digits grouped by an ordinary space ("12 450") rejoined by a
#' no-break space, which a figure reads as grouped, where `backed(value)` says
#' the joined value is one it may be. Not otherwise: in a sentence the space is
#' as often between two figures ("3 450-bed hospitals"), and figure_values()
#' reads both ways only in what backs a figure, where that can only find more.
#' @noRd
figure_join <- function(text, backed) {
  m <- gregexpr("(?<![0-9.,])[0-9]{1,3}(?: [0-9]{3})+(?![0-9,])", text, perl = TRUE)
  g <- regmatches(text, m)[[1]]
  if (!length(g)) return(text)
  keep <- vapply(g, function(x) isTRUE(backed(as.numeric(gsub(" ", "", x, fixed = TRUE)))),
                 logical(1), USE.NAMES = FALSE)
  if (!any(keep)) return(text)
  g[keep] <- gsub(" ", "\u00a0", g[keep], fixed = TRUE)
  regmatches(text, m) <- list(g)
  text
}

#' Several figure_values() as one.
#' @noRd
figure_pool <- function(vals) {
  all <- function(what) as.numeric(unique(unlist(lapply(vals, `[[`, what), use.names = FALSE)))
  list(raw = all("raw"), derived = all("derived"), bare = all("bare"), scaled = all("scaled"))
}

#' What each figure of a sentence may equal, and how near: as written, to
#' within half a unit in the last place it was written to (0.61 is 0.605 to
#' 0.615, so 0.613 backs it and 0.62 does not); at full value when scaled, to
#' the same places ("45.2 million" is 45,150,000 to 45,250,000); and as a
#' proportion when a percentage ("45%" is 0.445 to 0.455). `scaled` says the
#' figure has a scale, so its first target is only its digits (figure_hit()).
#' `exact` compares values alone, for figure_guard().
#' @noRd
figure_targets <- function(f, exact = FALSE) {
  lapply(seq_along(f$value), function(i) {
    d <- f$digits[i]
    t <- as.numeric(f$value[i])
    tol <- 0.5 * 10^-d
    if (f$scale[i] != 0L) {
      t <- c(t, as.numeric(figure_shift(f$value[i], f$scale[i])))
      tol <- c(tol, 0.5 * 10^(f$scale[i] - d))
    }
    if (f$pct[i]) {
      t <- c(t, as.numeric(figure_shift(f$value[i], -2L)))
      tol <- c(tol, 0.5 * 10^-(d + 2L))
    }
    if (exact) tol[] <- 0
    # For the doubles the strings became: 0.615 - 0.61 is not 0.005 exactly.
    list(t = t, tol = tol + pmin(0.25, 8 * .Machine$double.eps * abs(t)),
         scaled = f$scale[i] != 0L)
  })
}

#' Whether a value in `pool` is one of a figure's targets: a raw value to the
#' figure's precision, a derived one exactly (see figure_values()). A plain
#' vector is raw: a total, or a value worked out in the sentence, may be
#' rounded as the writer gives it.
#'
#' The digits of a scaled figure are found only among figures written without a
#' scale: those of "45.2 billion" in a row's "45.2 million" backed it. At full
#' value it may round a scaled one, as "45 million" does "45.2 million".
#' @noRd
figure_hit <- function(tg, pool) {
  if (!is.list(pool)) pool <- list(raw = pool, derived = numeric(0), bare = pool)
  scaled <- isTRUE(tg$scaled)
  for (j in seq_along(tg$t)) {
    raw <- if (scaled) pool$bare else pool$raw
    if (any(abs(raw - tg$t[j]) <= tg$tol[j])) return(TRUE)
    if (scaled && j == 1L) next
    if (scaled && any(abs(pool$scaled - tg$t[j]) <= tg$tol[j])) return(TRUE)
    if (any(abs(pool$derived - tg$t[j]) <= pmin(0.25, 8 * .Machine$double.eps * abs(tg$t[j])))) return(TRUE)
  }
  FALSE
}

#' Whether a qualified figure ("about 1,200") is near enough a value in `pool`.
#' `bands` is gr_synthesise()'s `figure_bands`: the share either way `about`
#' covers, and the share above and below that `over` and `under` cover.
#' @noRd
figure_near <- function(tg, pool, qualifier, bands = .gr_figure_bands) {
  if (!is.list(pool)) pool <- list(raw = pool, derived = numeric(0), bare = pool)
  if (is.na(qualifier)) return(FALSE)
  every <- c(pool$raw, pool$derived)
  any(vapply(seq_along(tg$t), function(j) {
    c <- tg$t[j]
    # As in figure_hit(): the digits of a scaled figure are not its size.
    pool <- if (!isTRUE(tg$scaled)) every else if (j == 1L) pool$bare else c(pool$bare, pool$derived)
    if (c <= 0) return(FALSE)
    switch(qualifier,
           about = any(abs(pool - c) <= bands[["about"]] * c),
           over = any(pool >= c & pool <= (1 + bands[["over"]]) * c),
           under = any(pool <= c & pool >= (1 - bands[["under"]]) * c),
           FALSE)
  }, logical(1)))
}

#' Values worked out from two other figures of the same sentence, so the
#' working is on the page: "54 of 120 (45%)", "from 29.1% to 38.5%, a rise of
#' 9.4", "fell from 12 to 9, by 25%". A percentage may be one count of another
#' or the change between two figures; anything else, their difference. A
#' percentage may also be a ratio read as a change from no effect: "HR 0.78, a
#' 22% lower hazard", "OR 2.10, 110% higher odds", whose other side is the 1 a
#' ratio is read from.
#'
#' One of the other only for whole numbers, as counts are: over any two
#' figures, the bounds of an interval (0.22 of 0.60) backed a "37% dropped
#' out" nobody worked out. A ratio only when written with a decimal part, so
#' "3 arms" backs no 200%.
#' `ops` is every number in the sentence, the figure's own among them.
#' @noRd
figure_worked <- function(ops, own, pct) {
  ops <- ops[!is.na(ops)]
  at <- match(own, ops)
  if (!is.na(at)) ops <- ops[-at]
  ratio <- if (pct) 100 * abs(ops[ops > 0 & ops < 10 & ops != round(ops)] - 1) else numeric(0)
  if (length(ops) < 2L) return(ratio)
  a <- rep(ops, each = length(ops))
  b <- rep(ops, times = length(ops))
  pair <- rep(seq_along(ops), each = length(ops)) != rep(seq_along(ops), times = length(ops))
  a <- a[pair]
  b <- b[pair]
  if (!pct) return(abs(a - b))
  of <- b > 0 & a == round(a) & b == round(b)
  c(100 * a[of] / b[of], 100 * abs(a[a > 0] - b[a > 0]) / a[a > 0], ratio)
}

#' The differences between every two values of `v`.
#' @noRd
figure_diffs <- function(v) {
  if (length(v) < 2L) return(numeric(0))
  d <- abs(outer(v, v, "-"))
  d[upper.tri(d)]
}

#' Totals of each field over a set of rows, where every row gives that field
#' one figure: "together they enrolled 1,020 people [study 1] [study 2]" over
#' rows of 120 and 900. `vals` is a numeric matrix, NA where a row's field held
#' none or several, one row per study.
#' @noRd
figure_sums <- function(vals) {
  if (is.null(dim(vals)) || nrow(vals) < 2L || !ncol(vals)) return(numeric(0))
  s <- colSums(vals)
  unique(s[!is.na(s)])
}

#' Years a text carries, for a figure that is one: 1500 to 2099, standing alone.
#' @noRd
figure_years <- function(text) {
  unique(regmatches(text, gregexpr("(?<![0-9.,])(?:1[5-9]|20)[0-9]{2}(?![0-9])", text,
                                   perl = TRUE))[[1]])
}

#' A marked text cut at its headings: one piece per heading, with the text
#' before the first heading under NA.
#' @noRd
figure_pieces <- function(text) {
  lines <- strsplit(as_chr1(text, ""), "\n", fixed = TRUE)[[1]]
  if (!length(lines)) return(list(heading = character(0), text = character(0)))
  is_head <- grepl("^#{1,6}[[:space:]]", lines)
  group <- cumsum(is_head)
  heads <- c(NA_character_,
             trimws(sub("[ \t]+#+[ \t]*$", "", sub("^#{1,6}[[:space:]]+", "", lines[is_head]))))
  g <- sort(unique(group))
  list(heading = heads[g + 1L],
       text = vapply(g, function(k) paste(lines[group == k & !is_head], collapse = "\n"),
                     character(1)))
}

#' @noRd
figure_empty_table <- function() {
  data.frame(stage = character(0), section = character(0), sentence = character(0),
             number = character(0), studies = character(0), backed = logical(0),
             basis = character(0), field = character(0), pool = integer(0),
             chance = numeric(0), stringsAsFactors = FALSE)
}

#' The chance that a figure matches one of `pool` values by coincidence:
#' `1 - (1 - m / N)^pool`, where `N` is how many numbers have as many
#' digits as the figure was written with, from its first non-zero digit (90
#' for "63", 900 for "236" and for "300") and `m` how many forms it is compared in (2 for "63%", as 63 and
#' 0.63). It takes the pool's values to be spread evenly over those numbers,
#' which real tables are not, so it is a yardstick, not a probability anyone
#' measured. NA for a figure with no digit.
#' @noRd
figure_chance <- function(value, forms, pool) {
  v <- gsub("[^0-9.]", "", as.character(value))
  # Every digit from the first non-zero one: "300" is taken as written, three
  # digits, since a table's 300 is as often exact as rounded.
  sig <- nchar(sub("^0+", "", gsub(".", "", v, fixed = TRUE)))
  out <- 1 - (1 - pmin(1, forms / (9 * 10^(pmax(sig, 1L) - 1L))))^pool
  out[!nzchar(v)] <- NA_real_
  out
}

#' Whether a sentence names a field for a figure: "n = 236" or "n: 236" for
#' a one-letter field, else every word of the field's name of three letters or
#' more ("sample_size" in "the sample size was 236"). With `written`, the
#' figure as the sentence writes it, the name must belong to that figure: a
#' short field written just before it ("n = 410" names 410, not the 57 later
#' in the sentence), a longer one in the same clause (the text between the
#' commas, semicolons or brackets around it). Without, anywhere in the
#' sentence.
#' @noRd
figure_field_named <- function(sentence, field, written = NULL) {
  low <- lower_text(gsub("\u00a0", " ", sentence, fixed = TRUE))
  words <- strsplit(lower_text(field), "[^\\p{L}\\p{N}]+", perl = TRUE)[[1]]
  words <- words[nzchar(words)]
  if (!length(words)) return(FALSE)
  short <- length(words) == 1L && nchar(words) <= 2L
  if (!short) words <- words[nchar(words) >= 3L]
  if (!length(words)) return(FALSE)
  has_words <- function(x) {
    all(vapply(words, function(w) grepl(paste0("\\b", w), x, perl = TRUE), logical(1)))
  }
  if (is.null(written)) {
    if (short) return(grepl(sprintf("\\b%s[[:space:]]*[=:]", words), low, perl = TRUE))
    return(has_words(low))
  }
  fig <- gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", lower_text(gsub("\u00a0", " ", written,
                                                                     fixed = TRUE)))
  if (short) {
    return(grepl(sprintf("\\b%s[[:space:]]*[=:][[:space:]]*%s(?![0-9])", words, fig), low,
                 perl = TRUE))
  }
  at <- gregexpr(sprintf("(?<![0-9.])%s(?![0-9])", fig), low, perl = TRUE)[[1]]
  if (at[1] < 0L) return(FALSE)
  # A comma inside a number ("1,200") does not end a clause.
  cuts <- c(0L, gregexpr("[;()]|,(?![0-9])", low, perl = TRUE)[[1]], nchar(low) + 1L)
  cuts <- sort(unique(cuts[cuts >= 0L]))
  any(vapply(as.integer(at), function(pos) {
    from <- max(cuts[cuts < pos]); to <- min(cuts[cuts > pos])
    has_words(substr(low, from + 1L, to - 1L))
  }, logical(1)))
}

#' Check every figure in a write-up against what its sentence was written from.
#'
#' Sentence by sentence, as strength_guard() measures them
#' (measured_sentences(): a run of markers after the full stop belongs to the
#' sentence before it). A sentence citing studies is checked against those
#' rows, as render_studies() showed them to the writer; one citing nothing,
#' against every row its section was shown. Either way also against the
#' question, the heading and brief, the register, the gaps a closing section
#' was given, and with claims the claims given to the section that rest on a
#' cited study. A number after a bare "study" is a citation only when the table
#' has that study. A figure found in none of those is also allowed when it is the
#' total of a numeric field over the cited rows; a year a cited row carries in any
#' column (a withheld `year` included: it is the study's, and the rendered
#' citation says the same); the number of a study called by it ("Study 329") when
#' a cited row carries it in any column; the number of studies cited, shown or written
#' from, or how many of those rows share a field's value; worked out from two
#' other figures of the sentence, or from a ratio in it read as a change from
#' 1; a difference in points between two figures of one field of a cited row,
#' or two percentages of one cited row; or, qualified ("about", "more than"),
#' near a value in them.
#'
#' The draft is checked section by section against what each section was
#' shown, mirroring synth_section(): with claims, the studies behind its
#' claims; a closing section written from the gaps, the studies the gaps name.
#' `final` is the kept revision, if there is one, and is one text whose
#' sections a revision may have merged or renamed, so each of its sentences is
#' checked against what any section was shown.
#'
#' Returns `table` (one row per figure: `stage`, `section`, `sentence`,
#' `number` as written, `studies` comma-joined or NA, `backed`, and `basis`,
#' what it was found in, with the stage read as published in its attribute
#' "published"), and `n_unbacked`, per row of `sections`, counting the draft.
#' @noRd
synth_figures <- function(sections, final, used, rendered, question, claims = NULL,
                          assign_map = NULL, gaps = NULL, closing = NA_character_,
                          style = NULL, hide = character(0), trace = NULL, word = "study",
                          bands = .gr_figure_bands) {
  n_sec <- NROW(sections)
  if (!n_sec || !nrow(used)) return(list(table = figure_empty_table(), n_unbacked = integer(n_sec)))
  ids <- used$study
  # Each row as the writer saw it, without its "[study N]" line: N is the id.
  row_vals <- lapply(sub("^[^\n]*\n?", "", rendered), figure_values, word = word, row = TRUE)
  # Every column for a year, the withheld ones included; see above.
  row_years <- lapply(seq_len(nrow(used)), function(i) {
    figure_years(paste(vapply(used[i, , drop = FALSE], function(v) as_chr1(v, ""),
                              character(1)), collapse = "\n"))
  })
  # And every number, for a study called by its own: "Study 329" over a row
  # whose document name alone says 329.
  row_names <- lapply(seq_len(nrow(used)), function(i) {
    all <- paste(vapply(used[i, , drop = FALSE], function(v) as_chr1(v, ""), character(1)), collapse = "\n")
    figure_canon(regmatches(all, gregexpr("(?<![0-9.,])[0-9]+(?![0-9])", all, perl = TRUE))[[1L]])
  })
  fields <- study_fields(used, hide)
  # A field is totalled only where it is a bare number in every row cited, as
  # a sample size is. Totalling any field that held one figure added "8
  # sessions" to "12 weekly sessions" and backed a "20%" with it.
  one <- function(v) {
    v <- trimws(as_chr1(v, ""))
    # A numeric field of 100000 is "1e+05" as a string, and is a bare number.
    if (grepl(paste0("^", .gr_figure_sci_re, "$"), v, perl = TRUE)) return(as.numeric(v))
    if (!grepl("^[0-9][0-9,.'\u2019]*$", v, perl = TRUE)) return(NA_real_)
    f <- figure_find(v, word, strict = FALSE, row = TRUE)
    if (length(f$value) == 1L) as.numeric(f$value) else NA_real_
  }
  field_vals <- matrix(vapply(fields, function(fl) {
    vapply(seq_len(nrow(used)), function(i) one(used[[fl]][i]), numeric(1))
  }, numeric(nrow(used))), nrow = nrow(used), ncol = length(fields))
  cell <- function(fl, i) as_chr1(used[[fl]][i], "")
  # Each cell's figures, read once, for linking a figure to the field it
  # reports.
  cells_seen <- new.env(parent = emptyenv())
  cell_vals <- function(fl, i) {
    key <- paste(fl, i, sep = "\r")
    if (is.null(cells_seen[[key]])) {
      assign(key, figure_values(cell(fl, i), word, row = TRUE), envir = cells_seen)
    }
    cells_seen[[key]]
  }
  # The fields of `rows` whose own value is the figure, as "field (study N)".
  field_of <- function(tg, rows) {
    hits <- character(0)
    for (i in rows) for (fl in fields) {
      if (figure_hit(tg, cell_vals(fl, i))) hits <- c(hits, sprintf("%s (study %s)", fl, ids[i]))
    }
    hits
  }
  # Each field as a value rows may share, for a count of studies the rows
  # give: "10 were randomised trials" over ten rows whose design says so. The
  # number of studies alone left "10 of the 12" unbacked in any review of ten
  # or more.
  field_text <- lapply(fields, function(fl) {
    lower_text(trimws(vapply(seq_len(nrow(used)), function(i) cell(fl, i), character(1))))
  })
  # A difference in points is of two figures of one field of a row ("38.5% vs
  # 29.1%"), or of two percentages of one row, as arms in fields of their own
  # give them. Across fields and rows any two values were differenced, and 12
  # weeks less a CI bound of 0.65 backed "11.3 points". Worked out once a row,
  # when a figure in points first needs it.
  diffs_seen <- list()
  row_diffs <- function(i) {
    key <- as.character(i)
    if (!is.null(diffs_seen[[key]])) return(diffs_seen[[key]])
    pc <- unlist(lapply(fields, function(fl) {
      f <- figure_find(cell(fl, i), word, strict = FALSE, row = TRUE)
      as.numeric(f$value[f$pct])
    }), use.names = FALSE)
    d <- c(unlist(lapply(fields, function(fl) figure_diffs(cell_vals(fl, i)$raw)),
                  use.names = FALSE), figure_diffs(unique(pc)))
    diffs_seen[[key]] <<- d
    d
  }

  claim_vals <- list()
  claim_rows <- list()
  if (!is.null(claims) && NROW(claims$claims)) {
    cw <- claims$claims
    for (k in seq_len(nrow(cw))) {
      key <- as.character(cw$claim_id[k])
      txt <- c(cw$claim[k], if (!is.null(cw$moderator)) cw$moderator[k],
               if (!is.null(cw$scope)) cw$scope[k])
      claim_vals[[key]] <- figure_values(paste(txt[!is.na(txt)], collapse = "\n"), word = word,
                                        ids = ids)
      claim_rows[[key]] <- unique(claims$support$study[claims$support$claim_id == cw$claim_id[k]])
    }
  }
  fixed_text <- function(...) {
    x <- unlist(list(...), use.names = FALSE)
    paste(x[!is.na(x)], collapse = "\n")
  }

  # What each draft section was shown, by the rules synth_section() wrote it
  # under.
  ctx <- lapply(seq_len(n_sec), function(i) {
    heading <- sections$section[i]
    cid <- if (is.null(assign_map)) integer(0) else
      as.integer(assign_map$claim_id[as.character(assign_map$section) == heading])
    by_claims <- !is.null(claims) && length(cid) > 0L
    g <- if (!is.na(closing) && identical(heading, closing)) gaps else NULL
    fixed <- fixed_text(question, heading, sections$brief[i], style, g)
    shown <- if (by_claims) {
      unique(claims$support$study[claims$support$claim_id %in% cid])
    } else if (!is.null(claims) && is_nonblank(g)) {
      intersect(cited_ids(fixed, word), ids)
    } else ids
    list(shown = shown, claims = if (by_claims) as.character(cid) else character(0),
         fixed = figure_values(fixed, word = word, ids = ids))
  })
  everything <- list(
    shown = sort(unique(unlist(lapply(ctx, `[[`, "shown"), use.names = FALSE))),
    claims = unique(unlist(lapply(ctx, `[[`, "claims"), use.names = FALSE)),
    fixed = figure_values(fixed_text(question, sections$section, sections$brief, style, gaps),
                          word = word, ids = ids))

  check <- function(written, cx) {
    sentence <- drop_list_numbers(written)
    f <- figure_find(sentence, word, ids = ids)
    if (!length(f$value)) return(NULL)
    cited <- intersect(cited_ids(sentence, word), ids)
    rows <- match(if (length(cited)) cited else cx$shown, ids)
    pool <- figure_pool(row_vals[rows])
    cl <- cx$claims[vapply(cx$claims, function(k) {
      !length(cited) || any(claim_rows[[k]] %in% cited)
    }, logical(1))]
    cpool <- figure_pool(claim_vals[cl])
    sums <- if (length(cited) >= 2L) figure_sums(field_vals[rows, , drop = FALSE]) else numeric(0)
    # "12 450" for a row's 12,450 is the row's figure, grouped as SI style
    # groups it; read as written, it was 12 and 450, and the 450 was flagged.
    # Joined only when that finds it, so "3 450-bed hospitals" stays 3 and 450.
    joined <- figure_join(sentence, function(v) {
      tg <- list(t = v, tol = pmin(0.25, 8 * .Machine$double.eps * abs(v)))
      figure_hit(tg, pool) || figure_hit(tg, sums) || figure_hit(tg, cpool) ||
        figure_hit(tg, cx$fixed)
    })
    if (!identical(joined, sentence)) {
      f <- figure_find(joined, word, ids = ids)
      f$written <- gsub("\u00a0", " ", f$written, fixed = TRUE)
    }
    years <- unique(unlist(row_years[rows], use.names = FALSE))
    title <- paste0("\\b", toupper(substr(word, 1L, 1L)), substring(word, 2L), "[ \u00a0]+\\K[0-9]+")
    called <- figure_canon(regmatches(joined, gregexpr(title, joined, perl = TRUE))[[1L]])
    called <- intersect(called, unlist(row_names[rows], use.names = FALSE))
    tally <- unlist(lapply(field_text, function(v) {
      v <- v[rows]
      as.integer(table(v[nzchar(v)]))
    }), use.names = FALSE)
    counts <- as.character(unique(c(if (length(cited)) length(cited), length(cx$shown),
                                    length(ids), tally)))
    ops <- as.numeric(figure_find(joined, word, strict = FALSE, ids = ids)$value)
    tgs <- figure_targets(f)
    n_pool <- length(unique(pool$raw))
    chance <- figure_chance(f$value, lengths(lapply(tgs, `[[`, "t")), n_pool)
    field <- rep(NA_character_, length(tgs))
    basis <- vapply(seq_along(tgs), function(k) {
      tg <- tgs[[k]]
      plain <- !f$pct[k] && !f$scale[k] && !f$digits[k]
      if (figure_hit(tg, pool)) {
        hit <- field_of(tg, rows)
        if (length(cited)) {
          if (length(hit)) field[k] <<- paste(hit, collapse = "; ")
          return("cited row")
        }
        # A sentence citing nothing is checked against every row its section
        # was shown, where a figure turns up by chance: "63%" matches one of
        # 40 numbers more often than not. It counts only when that chance is
        # small, or when the sentence names the field the figure matched
        # ("n = 236" and a field `n` of 236).
        # Named for this figure, not anywhere in the sentence: "In the largest
        # trial (n = 410), 57 dropped out" names n for 410, not for 57.
        named <- hit[vapply(sub(" \\(study [^)]*\\)$", "", hit), figure_field_named,
                            logical(1), sentence = joined, written = f$written[k])]
        if (length(named) || isTRUE(chance[k] < 0.05)) {
          field[k] <<- if (length(named)) paste(named, collapse = "; ")
                       else if (length(hit)) paste(hit, collapse = "; ") else NA_character_
          return("rows shown")
        }
      }
      if (figure_hit(tg, sums)) return("total of the cited rows")
      if (figure_hit(tg, cpool)) return("claim")
      if (figure_hit(tg, cx$fixed)) return("question or brief")
      if (plain && f$value[k] %in% years) {
        return(if (length(cited)) "year of a cited row" else "year of a row")
      }
      if (plain && f$value[k] %in% called) return("name of a cited study")
      if (plain && f$value[k] %in% counts) return("number of studies")
      own <- list(t = tg$t[1], tol = tg$tol[1])
      if (figure_hit(own, figure_worked(ops, tg$t[1], f$pct[k]))) {
        return("worked out in the sentence")
      }
      if (f$points[k]) {
        d <- unlist(lapply(rows, row_diffs), use.names = FALSE)
        if (figure_hit(own, d)) return("difference of two cited figures")
      }
      # Near a row's value only for a sentence that cites the row: near any of
      # every row shown is a match by chance.
      near <- figure_pool(list(if (length(cited)) pool, list(raw = sums, bare = sums), cpool, cx$fixed))
      if (figure_near(tg, near, f$qualifier[k], bands)) return("approximate")
      NA_character_
    }, character(1))
    data.frame(sentence = rep(trimws(written), length(basis)), number = f$written,
               studies = if (length(cited)) paste(sort(cited), collapse = ", ") else NA_character_,
               backed = !is.na(basis), basis = basis, field = field,
               pool = rep(n_pool, length(basis)), chance = chance, stringsAsFactors = FALSE)
  }
  run <- function(text, cx, stage, section) {
    sents <- measured_sentences(text, word)
    out <- do.call(rbind, lapply(sents, check, cx = cx))
    if (is.null(out)) return(NULL)
    cbind(data.frame(stage = stage, section = section, stringsAsFactors = FALSE), out)
  }

  draft <- lapply(seq_len(n_sec), function(i) {
    run(as_chr1(sections$text[i], ""), ctx[[i]], "draft", sections$section[i])
  })
  n_unbacked <- vapply(draft, function(d) if (is.null(d)) 0L else sum(!d$backed), integer(1))
  fin <- NULL
  if (!is.null(final)) {
    pc <- figure_pieces(final)
    fin <- lapply(seq_along(pc$text), function(k) run(pc$text[k], everything, "final", pc$heading[k]))
  }
  tab <- do.call(rbind, c(draft, fin))
  if (is.null(tab)) tab <- figure_empty_table()
  rownames(tab) <- NULL

  # Said about the text that is published: the revision if one was kept. The
  # draft's own count stays on `$sections`.
  stage <- if (is.null(final)) "draft" else "final"
  # Kept on the table for print() and the audit report, which read it rather
  # than guess it from `$coherence`: a kept pass that gave the draft back as it
  # was leaves no revision to check, and they looked for "final" rows that were
  # never made, and said nothing of the draft's.
  attr(tab, "published") <- stage
  bad <- tab[tab$stage == stage & !tab$backed, , drop = FALSE]
  trace_note(trace, "synthesise.figures",
             list(checked = sum(tab$stage == stage), unbacked = nrow(bad), stage = stage))
  if (nrow(bad)) {
    eg <- utils::head(bad, 5L)
    eg <- sprintf("%s in '%s'", eg$number, ifelse(is.na(eg$section), "(no heading)", eg$section))
    gr_warn(sprintf(paste0("%d figure(s) in the %s are not in the rows their sentence cites, nor ",
                           "in anything else the writer was shown (%s%s). Each is arithmetic the ",
                           "sentence does not show, or the writer's invention: check it against ",
                           "its study before quoting it (see `$figures`). No section is ",
                           "marked partial for this, which is about citations, and those are ",
                           "checked apart."),
                    nrow(bad), if (is.null(final)) "review" else "revised review",
                    paste(eg, collapse = "; "), if (nrow(bad) > 5L) "; ..." else ""),
            class = "gr_synth_unbacked_figures")
  }
  list(table = tab, n_unbacked = n_unbacked)
}

#' Refuse a revision that wrote a figure its draft did not have.
#'
#' The passes may reorder, cut and polish; none may add, so a figure in the
#' revision that the draft gives in no form (as written, grouped or not,
#' scaled, as a proportion, or in words) did not come from the draft. Not
#' rounded: "0.61" for the draft's "0.613" is a changed figure, however small
#' the change, and the draft is what the rows were checked against. Read as
#' figure_find() reads a sentence, so a count under ten, an interval's level and
#' a citation's ids are not figures here either.
#'
#' A figure whose sign changed is refused first: figure_find() reads no signs,
#' so "0.41" for the draft's "-0.41" passed as the same figure.
#'
#' The studies there are, for a number after a bare "study", are those the draft
#' cites (figure_unmark()).
#' @noRd
figure_guard <- function(before, after, word = "study") {
  now <- signed_values(after)
  turned <- unique(now[sign_flipped(now, signed_values(before)), , drop = FALSE])
  if (nrow(turned)) {
    return(list(ok = FALSE, reason = sprintf(
      "the revision changed the sign of %s",
      paste0(ifelse(turned$negative, "-", ""),
             doc_plain_numbers(format(turned$size, digits = 15, trim = TRUE)), collapse = ", "))))
  }
  before <- comparison_decimals(before)
  after <- comparison_decimals(after)
  ids <- cited_ids(before, word)
  had <- figure_values(before, word = word, ids = ids)
  # "12 450" for the draft's 12,450 is a regrouping, not 12 and 450.
  after <- figure_join(after, function(v) v %in% c(had$raw, had$derived))
  f <- figure_find(drop_list_numbers(paste(split_sentences(after), collapse = "\n")), word, ids = ids)
  if (!length(f$value)) return(list(ok = TRUE, reason = NA_character_))
  new <- !vapply(figure_targets(f, exact = TRUE), figure_hit, logical(1), pool = had)
  if (!any(new)) return(list(ok = TRUE, reason = NA_character_))
  added <- unique(f$written[new])
  list(ok = FALSE, reason = sprintf("the revision introduced %s the draft did not have (%s)",
                                    if (length(added) == 1L) "a figure" else "figures",
                                    paste(added, collapse = ", ")))
}
