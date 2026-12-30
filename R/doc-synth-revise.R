# doc-synth-revise.R: editing a finished draft without strengthening what it
# says.
#
# WHY THIS FILE EXISTS
# There was one pass, `coherence = TRUE`, doing three jobs at once: reorder,
# trim, and polish. It kept two guards (the revision must not lose citations,
# and it must not arrive truncated), and both are necessary. Neither is
# sufficient, because the most damaging thing an editing pass can do leaves the
# citations exactly where they were.
#
# Editing for impact means deleting hedges, and the hedges are where the
# uncertainty lives. "Three small trials suggest a modest benefit" becomes
# "trials show a benefit": same markers, same studies, a claim the evidence does
# not carry. The citation check cannot see it. So the passes are separated, each
# forbidden from doing the others' job, and each measured for escalation.

#' The passes, in the order they run.
#' @noRd
.gr_revise_passes <- c("structure", "cut", "register")

#' Words that weaken a claim, and words that strengthen one.
#'
#' Stems, matched at a word boundary and open at the end, so inflection does not
#' matter: `\\bsuggest` catches "suggests" and "suggested". The boundary
#' matters: these were matched as bare substrings, which made "improved" an
#' instance of the booster "prove", so a draft saying "outcomes improved"
#' licensed a revision saying "proves the drug works", and a revision that added
#' the hedge "unproven" was rejected for introducing a booster. One missing
#' `\\b` caused both errors.
#'
#' A stem that also begins words that weaken nothing is closed: "few" and
#' "small" were found in "fewer deaths" and "smaller doses", "tend" in "tendon",
#' "appear" in "appearance" and "may" in "May 2019", so each of those hid a
#' dropped hedge, and dropping one of them was refused.
#' @noRd
.gr_hedges <- c("may(?:be)?\\b(?!,?[[:space:]]+[0-9])", "might", "could", "suggest",
                "appear(?:s|ed|ing)?\\b", "seem", "indicat", "tend(?:s|ed|ing|ency|encies)?\\b",
                "possibl", "potential(?:ly)?\\b", "prelimin", "tentativ", "unclear",
                "uncertain", "limited evidence", "some evidence", "mixed evidence",
                "small\\b", "few\\b", "single study", "one study", "two studies",
                "cannot", "not clear", "no firm", "caution",
                # Weakenings the list did not recognise, so a revision that
                # replaced an over-hedged sentence with a plainly weaker one
                # counted as having dropped all its hedging.
                "unproven", "unproved", "inconclusiv", "insufficient",
                "not significant", "no significant", "remains limited",
                "further research", "further work")

#' "proven" is not listed: `\\bprove` already matches it, and listing both counted
#' the same word twice.
#' @noRd
.gr_boosters <- c("demonstrat", "prove", "establish", "confirm", "conclusiv",
                  "definitiv", "robustly", "unequivocal", "clearly show", "clear evidence",
                  "strong evidence", "shows that", "show that", "well established")

#' Universal quantifiers, which are escalation on their own. "All-cause
#' mortality" is the name of an outcome, with whichever hyphen it is written.
#' @noRd
.gr_universals <- c("\\ball\\b(?![-\u2010\u2011\u2013]cause)", "\\bevery\\b", "\\balways\\b", "\\bnever\\b",
                    "\\bnone\\b", "\\bno studies\\b", "\\bconsistently\\b",
                    "\\binvariably\\b", "\\buniversally\\b", "\\bwithout exception\\b")

#' Abbreviations that end in a period and do not end a sentence.
#'
#' "(e.g. those over 65)" was split after "e.g.", so the half that carried the
#' hedge was thrown away and the guard measured "those over 65) [study 1]."
#' Matched at a word boundary, because masking a bare "p." would also mask the
#' full stop at the end of "group."
#' @noRd
.gr_abbrev <- c("e.g.", "i.e.", "cf.", "vs.", "et al.", "ca.", "approx.",
                "Fig.", "fig.", "Dr.", "Prof.", "Mr.", "Mrs.", "Ms.", "St.",
                "Inc.", "Ltd.")

#' Abbreviations whose stop ends no sentence when a lower-case word goes on:
#' "etc. were", "Candida spp. was", "Smith Jr. and", "5 min. on average".
#' Before a capital their stop may end one. An abbreviated month or "ref." has
#' a digit after it as well. Shared with the quote check (abbreviation_stop()).
#' @noRd
.gr_abbrev_numbered <- "refs?|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec"

#' @noRd
.gr_abbrev_lower <- paste0("etc|spp?|ssp|subsp|var|jr|sr|sc|min|max|hrs?|wks?|mos?|yrs?|avg|est|incl|excl|resp|",
                           "dept|", .gr_abbrev_numbered)

#' "c." for circa, before a figure only: "enrolled c. 1,200 adults" was cut
#' after "c.", and the figures check read 1,200 with no qualifier, in a
#' fragment. Not in .gr_abbrev, which would also keep a sentence that ends in
#' "vitamin c." from ending.
#' @noRd
.gr_circa <- "\\bc\\.(?=[[:space:]]*[0-9])"

#' Words that open a sentence. A dotted acronym or an initial followed by one
#' of these ends its sentence: "in the U.S. The trial" is two sentences,
#' "the U.S. Army cohort" is one.
#' @noRd
.gr_openers <- c("The", "A", "An", "In", "We", "It", "This", "These", "Those", "That",
                 "There", "They", "He", "She", "Our", "Its", "Their", "However", "Although",
                 "But", "And", "As", "At", "On", "For", "No", "All", "Most", "Some", "Many",
                 "Both", "Each", "One", "Two", "Three", "Four", "Five", "Overall", "Among",
                 "After", "Before", "When", "While", "Since", "Thus", "Therefore",
                 "Moreover", "Furthermore", "Here", "If", "To", "By", "From", "With",
                 "Across", "Only", "Other", "Another", "Then", "Also", "Yet", "So", "Of",
                 "Under", "Over", "During", "Between", "Within", "Without", "Because",
                 "Despite", "Given", "Whether", "What", "Where", "Which", "Who", "How",
                 "Why", "Not", "None", "Neither", "Nor", "Such", "Several", "Few", "Results",
                 "Finally", "First", "Second", "Third", "Next", "Further", "Similarly",
                 "Conversely", "Notably", "Importantly", "Taken", "Together", "Evidence")

#' Nouns that take a letter as a label: "vitamin C.", "group A." and
#' "hepatitis B." end a sentence, where "J." before a surname does not.
#' @noRd
.gr_label_nouns <- c("vitamin", "vitamins", "group", "groups", "type", "arm", "grade",
                     "class", "stage", "phase", "hepatitis", "influenza", "plan", "option",
                     "cohort", "site", "part", "panel", "table", "figure", "appendix",
                     "model", "level", "category", "strain", "variant", "protocol",
                     "schedule", "form", "treatment", "regimen", "condition", "sample",
                     "scenario", "study", "trial", "centre", "center", "hospital", "drug",
                     "dose", "section", "annex", "box", "point", "item", "criterion")

#' Marks that may close after a full stop and before the space: the quote
#' marks and brackets of `"completely."` and `(completely.)`, and the marks of
#' bold and italics. "**Size.** One trial" may open with a heading or with a
#' claim, and the marks do not say which: joined to what follows, a claim took
#' its citation. So it is cut, and emphasis_leads() says that it stands apart.
#' @noRd
.gr_closers <- "[\"'*_)\\]\u201d\u2019\u00bb\u300d\u300f\uff09\u3011]"

#' A place just after one of `stops` and one to `most` closing marks. A
#' lookbehind has to know its length, so each length is written out.
#' @noRd
closed_stop <- function(stops, most = 4L) {
  paste0("(?:", paste0("(?<=", stops, strrep(.gr_closers, seq_len(most)), ")", collapse = "|"), ")")
}

#' Characters that are drawn as a bullet and seldom mean anything else at the
#' start of a line. The middle dot and the bullet operator also multiply, so
#' line_opens() asks of them what it asks of a dash.
#' @noRd
.gr_bullets <- "\u2022\u2023\u2043\u25aa\u25ab\u25cf\u25cb\u25e6\u25a0\u25a1\u25c6\uf0b7"

#' What opens a new sentence after a closing mark: a capital, a digit or a
#' letter of a script without case, with or without an opening mark before it.
#' '"Did it work?" asked one trial' goes on.
#' @noRd
.gr_new_sentence <- paste0("(?=(?:[-*+\u2013\u2014", .gr_bullets, "][ \t]+)?",
                           "[\"'\u201c\u2018\u00ab\u00bf\u00a1(\\[*_]*",
                           "[\\p{Lu}\\p{Lt}\\p{Lo}\\p{Nd}])")

#' How many characters of each line are its list number, 0 for a line that is
#' no numbered item: 2 for "1. Smith left", 4 for "1.2. Smith left".
#'
#' A wrapped line may start with a number that ends the sentence above ("The
#' total was\n10. Then it rose"), so an item has to start a text or follow a
#' blank line, a heading, another item, or a line that ends in a stop, a colon,
#' a semicolon or a citation. A number with only a citation after it is an
#' answer, "How many left? 48. [study 1]", and no item.
#' @noRd
list_number_width <- function(lines) {
  # Emphasis or a quote mark may come first, and emphasis may close after it:
  # "**1. Smith** left", "> 1. A fell", "**1.** Smith left".
  item <- paste0("^[ \t>*_]*[0-9]{1,3}(?:\\.[0-9]{1,3})*[.)][*_]*(?=[ \t]+[^ \t\r])",
                 "(?![ \t]*(?:\\[[^\\]]*\\][ \t]*)+\r?$)")
  width <- pmax(0L, attr(regexpr(item, lines, perl = TRUE), "match.length"))
  prev <- c("", lines[-length(lines)])
  starts <- !nzchar(trimws(prev)) | c(FALSE, width[-length(lines)] > 0L) |
    grepl(paste0("^[ \t]*(?:#{1,6}|[-*+", .gr_bullets, "])[ \t]"), prev, perl = TRUE) | ends_line(prev)
  ifelse(starts, width, 0L)
}

#' The same for every written list mark: as well as "1." and "1)", the forms
#' "(1)", "(a)", "a)", "(iv)", "iv)", "a." and "A.".
#'
#' A wrapped line may start with one of these too: "the aims were (1) pain,\n(2)
#' sleep", "led by\nJ. Smith". So it has to follow a blank line or the end of a
#' line, or be in a run of such lines, each one on from the last, that starts so
#' or starts at one: "as follows\n1. A fell\n2. B rose". A letter with a stop may
#' be an initial, and needs the run.
#' @noRd
list_mark_width <- function(lines) {
  width <- list_number_width(lines)
  form <- paste0("^[ \t>*_]*(\\()?([0-9]{1,2}|[A-Za-z]|[ivx]{2,5}|[IVX]{2,5})([.)])[*_]*",
                 "(?=[ \t]+[^ \t\r])",
                 "(?![ \t]*(?:\\[[^\\]]*\\][ \t]*)+\r?$)")
  m <- regexpr(form, lines, perl = TRUE)
  at <- which(m > 0L)
  if (!length(at)) return(width)
  part <- function(k) {
    from <- attr(m, "capture.start")[at, k]
    substring(lines[at], from, from + attr(m, "capture.length")[at, k] - 1L)
  }
  label <- part(2L)
  style <- paste0(part(1L), part(3L))
  ok <- style %in% c("()", ")", ".")
  at <- at[ok]
  if (!length(at)) return(width)
  label <- label[ok]
  style <- style[ok]
  roman <- as.character(utils::as.roman(1:39))
  # What a label counts to in each way of counting: "i" is 1 or the ninth.
  digits <- grepl("^[0-9]+$", label)
  count <- list(replace(rep(NA_integer_, length(label)), digits, as.integer(label[digits])),
                match(label, letters), match(label, LETTERS),
                match(label, tolower(roman)), match(label, roman))
  prev <- c("", lines[-length(lines)])[at]
  starts <- !nzchar(trimws(prev)) | grepl("^[ \t]*#{1,6}[ \t]", prev, perl = TRUE) |
    (ends_line(prev) & !grepl(";[ \t]*\r?$", prev, perl = TRUE))
  opens <- starts & style != "."
  for (v in count) for (st in unique(style)) {
    k <- which(style == st & !is.na(v))
    if (length(k) < 2L) next
    run <- cumsum(c(TRUE, diff(v[k]) != 1L))
    for (r in split(k, run)) {
      if (length(r) > 1L && (starts[r[1]] || v[r[1]] == 1L)) opens[r] <- TRUE
    }
  }
  width[at[opens]] <- pmax(width[at[opens]], attr(m, "match.length")[at[opens]])
  width
}

#' A bullet, number or letter that opens a list item, for a reader that has the
#' item alone.
#' @noRd
.gr_list_mark <- paste0("(?:[-*+\u2013\u2014\u2219\u00b7", .gr_bullets, "]|[0-9]{1,3}(?:\\.[0-9]{1,3})*[.)]|",
                        "\\((?:[0-9]{1,2}|[A-Za-z]|[ivx]{2,5}|[IVX]{2,5})\\)|",
                        "(?:[A-Za-z]|[ivx]{2,5}|[IVX]{2,5})\\))")

#' Whether a line ends in a stop, a colon, a semicolon or a citation, so that a
#' number or a dash at the start of the next line may open an item.
#' @noRd
ends_line <- function(lines) {
  grepl("[.!?:;\\]\u3002\uff01\uff1f][\"'\u201d\u2019) \t*_]*\r?$", lines, perl = TRUE)
}

#' A line that opens with a label in bold or italics and nothing else in the
#' marks: "**a.** Bell left", "**Fig. 1.** Pain fell". Its stop, the second
#' group, ends no sentence. "\u0001" is a stop masked already.
#' @noRd
.gr_label_run <- paste0("(?m)^([ \t>]*(?:", .gr_list_mark, "[ \t]+)?([*_]{1,3})(?:(?i:figs?|figures?|tab|boxes|",
                        "step|aim|question|outcome|", paste(.gr_label_nouns, collapse = "|"), ")[.\u0001]?[ \t]*)?",
                        "(?:[0-9]{1,3}(?:[.\u0001][0-9]{1,3})*|\\p{L}|[ivx]{2,5}|[IVX]{2,5}))\\.(?=\\2)")

#' A line that only draws a rule ("---", "* * *", "====").
#' @noRd
.gr_rule_line <- "^[ \t]*([-*_=])(?:[ \t]*\\1){2,}[ \t]*\r?$"

#' Which lines start a sentence whether or not the line above has a stop: a
#' heading, a list item, a table row, and the first line after a blank line, a
#' heading, a rule or a table.
#'
#' Bullets with no stops were one sentence that cited every study in the list,
#' so a figure given to the wrong study counted as backed, and an item that
#' cites nothing was never flagged.
#'
#' A line of citations alone belongs to what is above it. A wrapped line may
#' start with a dash ("the effect was large\n- larger than expected"), so a dash
#' has to follow the end of a line, or be one of several in its paragraph; for
#' numbers and letters see list_mark_width(). The
#' header of a table and the line under it go with the first row, as they state
#' nothing alone; a table whose header cites studies stays whole, since each of
#' its rows is about them.
#' @noRd
line_opens <- function(lines, word = "study") {
  n <- length(lines)
  if (!n) return(logical(0))
  after <- function(v) c(FALSE, v[-n])
  marker <- cite_grammar(word)$marker
  blank <- grepl("^[ \t>]*\r?$", lines, perl = TRUE)
  gap <- blank | grepl("^[ \t]*#{1,6}", lines, perl = TRUE) |
    grepl(.gr_rule_line, lines, perl = TRUE)
  alone <- grepl(sprintf("^(?:[ \t>,;.]*%s)+[ \t,;.]*\r?$", marker), lines, perl = TRUE,
                 ignore.case = TRUE)
  para <- cumsum(gap)
  star <- grepl(paste0("^[ \t>]*(?:\\*[ \t]+|[", .gr_bullets, "][ \t\u00a0]*)[^ \t\u00a0\r]"), lines,
                perl = TRUE)
  dash <- grepl("^[ \t>]*[-+\u2013\u2014\u2219\u00b7][ \t\u00a0]+[^ \t\u00a0\r]", lines, perl = TRUE)
  dash <- dash & (after(gap | star) | ends_line(c("", lines[-n])) |
                    stats::ave(as.integer(dash), para, FUN = sum) > 1L)
  bar <- grepl("|", lines, fixed = TRUE)
  under <- bar & grepl("^[ \t>]*[|:-][ \t|:-]*-[ \t|:-]*\r?$", lines, perl = TRUE)
  below <- stats::ave(as.integer(under), para, FUN = cumsum) > 0L
  ruled <- stats::ave(as.integer(under), para, FUN = sum) > 0L
  row <- grepl("^[ \t>]*\\|", lines, perl = TRUE) | (bar & below)
  heads <- ruled & !below & bar & grepl(marker, lines, perl = TRUE, ignore.case = TRUE)
  whole <- stats::ave(as.integer(heads), para, FUN = sum) > 0L
  item <- star | dash | list_mark_width(lines) > 0L
  opens <- !blank & !alone &
    (gap | after(gap) | item |
       (row & !under & !after(under) & !(whole & after(row))) | (!row & after(row)))
  opens
}

#' A text without its list numbers, which are not figures: "10. Abe enrolled
#' 48" states 48 alone.
#' @noRd
drop_list_numbers <- function(txt) {
  lines <- strsplit(paste0(txt, "\n"), "\n", fixed = TRUE)[[1]]
  paste(substring(lines, list_mark_width(lines) + 1L), collapse = "\n")
}

#' Mask the stops of list marks and headings, which end no sentence.
#'
#' The stop of "1." did, so "1. [study 1] Smith left" was cut after the
#' marker, and "1." alone was a sentence that cites no study.
#' @noRd
mask_line_openers <- function(txt) {
  lines <- strsplit(paste0(txt, "\n"), "\n", fixed = TRUE)[[1]]
  width <- list_mark_width(lines)
  lines <- paste0(gsub(".", "\u0001", substr(lines, 1L, width), fixed = TRUE),
                  substring(lines, width + 1L))
  head <- grepl("^[ \t]*#{1,6}[ \t]", lines, perl = TRUE)
  lines[head] <- gsub("[.!?\u3002\uff01\uff1f]", "\u0001", lines[head], perl = TRUE)
  paste(lines, collapse = "\n")
}

#' Mask the full stops that do not end a sentence, character for character.
#'
#' The stops become "\u0001", so a position in the result is the same position
#' in `txt`; sentence_spans() relies on that. Masked: the abbreviations in
#' `.gr_abbrev`; "c." before a figure; "No. 3", "p. 12", "pp. 4", "Figs. 2",
#' "Eq. 1", "Vol. 2", "Sec. 3" and "Ch. 4" before a digit; a dotted acronym
#' ("U.S.", "U.K.", and "a.m." or "b.i.d." before a lower-case word); an
#' initial before a capitalised word ("J. Smith") or a lower-case one ("E.
#' coli"); an abbreviation of `.gr_abbrev_lower` before a lower-case word, and
#' "Jan. 5" and "ref. 3" before a digit; and the stops of list numbers and headings (see mask_line_openers()).
#'
#' "Mortality fell in the U.S. Army cohort [study 2]." was cut after "U.S.",
#' and "In the trial of J. Smith it rose [study 1]." after "J.": the first half
#' was reported as citing no study, and the checks that read one sentence at a
#' time saw the claim in one piece and its citation in the other.
#'
#' An acronym or initial still ends its sentence when a sentence opener
#' follows ("in the U.S. The trial"), and a single capital after a label noun
#' is a label, not an initial ("vitamin C. Smith reported"), unless a
#' lower-case word that opens no sentence goes on ("the strain E. coli").
#'
#' A quote mark or a bracket may close between a stop and what follows it, here
#' and in the cuts (closed_stop()).
#'
#' A run of citation markers after a stop belongs to the sentence before it
#' when a new sentence follows: in "A fell. [study 1] B rose. [study 2]" the
#' break is after "[study 1]", not before it. Such a run has its first bracket
#' masked as "\u0004", which no cut may come before, and its last as "\u0003",
#' which a cut comes after. A new sentence is a capital, a digit or a letter of
#' a script without case, with or without a quote mark or a spaced dash before
#' it, a line break or the end of the text. Before a lower-case word, on this
#' line or the next, the marker is the subject ("Dropout varied. [Study 2] lost
#' 41 people.") and nothing is masked, nor when the run opens a later line that
#' goes on after it. Text in brackets after the run is looked past, and what
#' follows it decides: "[study 1] (Jones did not say.)" ends the sentence
#' before, "[Study 2] (Jones, 2020) lost 41 people" is a subject. A run
#' followed by a stop of its own ("A fell. [study 1]. B rose.") ends there.
#' @noRd
mask_sentence_stops <- function(txt, word = "study") {
  whole <- txt
  grammar <- cite_grammar(word)
  txt <- mask_line_openers(txt)
  for (a in .gr_abbrev) {
    txt <- gsub(paste0("\\b", gsub(".", "\\.", a, fixed = TRUE)),
                gsub(".", "\u0001", a, fixed = TRUE), txt, perl = TRUE)
  }
  txt <- gsub(.gr_circa, "c\u0001", txt, perl = TRUE)
  edge <- "(?<![\\p{L}\\p{N}])"
  txt <- gsub(paste0(edge, "(Nos?|pp?|[Ff]igs|Eqs?|[Vv]ols?|[Ss]ecs?|[Cc]hs?)\\.",
                     "(?=[ \t]*[0-9])"), "\\1\u0001", txt, perl = TRUE)
  opener <- paste0("(?!", .gr_closers, "*[ \t]+(?:\\[(?i:", grammar$word, ")[^\\]\n]*\\][ \t]*)*(?:",
                   paste(.gr_openers, collapse = "|"),
                   ")(?![\\p{L}\\p{N}.]))")
  # A dotted acronym: the stops inside it always, the last one unless a
  # sentence opener or the end of the text follows.
  acr <- gregexpr(paste0(edge, "(?:\\p{Lu}\\.){2,}"), txt, perl = TRUE)
  regmatches(txt, acr) <- lapply(regmatches(txt, acr), function(v) {
    sub("\u0001$", "\u0002", gsub(".", "\u0001", v, fixed = TRUE))
  })
  txt <- gsub(paste0("\u0002(?=", .gr_closers, "*[ \t]+[^[:space:]])", opener), "\u0001", txt, perl = TRUE)
  txt <- gsub("\u0002", ".", txt, fixed = TRUE)
  # In lower case ("8 a.m.", "b.i.d.") the last stop ends the sentence unless a
  # lower-case word goes on with it, a bracket or a citation between or not. The
  # letter of a list item ("b) Bell left") is no such word.
  low <- gregexpr("(?<!\\p{L})(?:\\p{Ll}\\.){2,}", txt, perl = TRUE)
  regmatches(txt, low) <- lapply(regmatches(txt, low), function(v) {
    sub("\u0001$", "\u0002", gsub(".", "\u0001", v, fixed = TRUE))
  })
  txt <- gsub(paste0("\u0002(?=(?:[ \t]+|[ \t]*\r?\n[ \t]*)(?:\\[\\p{Ll}[^\\]\n]*\\][ \t]*)*",
                     "[(\"'\u201c\u2018]*\\p{Ll}(?![ivx]{0,3}[.)][ \t]))"), "\u0001", txt,
              perl = TRUE)
  txt <- gsub("\u0002", ".", txt, fixed = TRUE)
  txt <- gsub(.gr_label_run, "\\1\u0001", txt, perl = TRUE)
  # "*Staphylococcus spp.* Smith", where the marks end the name.
  txt <- gsub("(?<![\\p{L}.])((?i:spp?|ssp|subsp))\\.(?=[*_])", "\\1\u0001", txt, perl = TRUE)
  # What a lower-case word goes on from, on this line or the next. The letter
  # of a list item ("b) Bell left") is none.
  goes_on <- paste0("(?=", .gr_closers, "*(?:[ \t]+|[ \t]*\r?\n[ \t]*)(?:\\[\\p{Ll}[^\\]\n]*\\][ \t]*)*",
                    "[(\"'\u201c\u2018*_]*\\p{Ll}(?![ivx]{0,3}[.)][ \t]))")
  txt <- gsub(paste0("(?<![\\p{L}.])((?i:", .gr_abbrev_lower, "))\\.", goes_on), "\\1\u0001", txt, perl = TRUE)
  txt <- gsub(paste0("(?<![\\p{L}.])((?i:", .gr_abbrev_numbered, "))\\.(?=[ \t]*[0-9])"), "\\1\u0001", txt,
              perl = TRUE)
  # A label ("vitamin C.") keeps its stop: hold it aside while initials are
  # masked.
  txt <- gsub(paste0(edge, "((?i:", paste(.gr_label_nouns, collapse = "|"),
                     ")[ \t\u00a0\u2007\u2009\u202f]+\\p{Lu})\\.",
                     "(?![ \t]+(?!(?i:", paste(.gr_openers, collapse = "|"), ")\\b)\\p{Ll}{3})"),
              "\\1\u0002", txt, perl = TRUE)
  txt <- gsub(paste0(edge, "(\\p{Lu})\\.", goes_on), "\\1\u0001", txt, perl = TRUE)
  txt <- gsub(paste0(edge, "(\\p{Lu})\\.(?=", .gr_closers, "*[ \t]+\\p{Lu})", opener), "\\1\u0001", txt,
              perl = TRUE)
  txt <- gsub("\u0002", ".", txt, fixed = TRUE)

  # Found in the text as it was: "p. 4" inside a marker is masked by now.
  run <- gregexpr(sprintf("(?:(?<=[.!?\u3002\uff01\uff1f])|%s)\\s*%s(?:[ \t,;]*%s)*",
                          closed_stop("[.!?\u3002\uff01\uff1f]"), grammar$marker, grammar$marker), whole, perl = TRUE,
                  ignore.case = TRUE)[[1]]
  if (run[1] < 0L) return(txt)
  from <- as.integer(run)
  to <- from + attr(run, "match.length") - 1L
  after <- substring(whole, to + 1L, to + 400L)
  past <- sub("^(?:[ \t]*(?:\\([^()\n]*\\)|\\[[^\\[\\]\n]*\\]))+", "", after, perl = TRUE)
  gap <- regmatches(whole, list(run))[[1]]
  gap <- sub("^(\\s*).*$", "\\1", gsub("\n", "\r", gap, fixed = TRUE), perl = TRUE)
  own_stop <- grepl("^[ \t]*[.!?\u3002\uff01\uff1f]", after, perl = TRUE)
  # The letter of a list item ("b) Bell left") is no lower-case word.
  opens <- grepl(paste0("^[ \t]*(?:$|\r?\n(?![ \t]*\\p{Ll}(?![ivx]{0,3}[.)][ \t]))|",
                        "(?:[-*+\u2013\u2014", .gr_bullets, "][ \t]+)?",
                        "[\"'\u201c\u2018\u00ab\u00bf\u00a1*_]*[\\p{Lu}\\p{Lt}\\p{Lo}\\p{Nd}])"),
                 past, perl = TRUE) |
    (past != after & grepl("^[ \t]*[.!?\u3002\uff01\uff1f]", past, perl = TRUE))
  ch <- strsplit(txt, "", fixed = TRUE)[[1]]
  # A stop masked above ends no sentence, whatever follows it.
  real <- !grepl(paste0("\u0001", .gr_closers, "*$"),
                 substring(txt, pmax(1L, from - 6L), from - 1L), perl = TRUE)
  # On a later line it belongs to the sentence above only when it has the line
  # to itself: "[Study 2] Smith found" may open a paragraph.
  below <- grepl("\r", gap, fixed = TRUE)
  own_stop <- own_stop & !below
  opens <- opens & (!below | grepl("^[ \t]*(?:$|\r?\n)", after, perl = TRUE))
  first <- from + nchar(gap)
  ch[first[real & (own_stop | opens)]] <- "\u0004"
  ch[to[real & opens]] <- "\u0003"
  paste(ch, collapse = "")
}

#' Split prose into sentences, minus the markdown headings.
#'
#' Headings go first because they are not claims and an editing pass is meant to
#' be free to rewrite them, and because a heading with no terminator glued
#' itself to the first sentence of its section, which then measured as one unit.
#'
#' The ideographic full stop, question and exclamation marks end a sentence as
#' well, with or without a space after them: Chinese and Japanese put none, so a
#' whole review came back as one sentence.
#'
#' Citation markers written after the full stop stay with the sentence before
#' it; see mask_sentence_stops().
#'
#' A list item, a table row and a paragraph each start a sentence whether or
#' not the line above has a stop; see line_opens(). With `blocks = FALSE` only a
#' numbered item does, for a reader of signs that goes by the words around a
#' figure ("Scores fell by:", and then a list).
#' @noRd
split_sentences <- function(txt, word = "study", blocks = TRUE) {
  as.character(unlist(sentence_blocks(txt, word, blocks), use.names = FALSE))
}

#' The sentences of split_sentences(), as a list with one vector for each
#' paragraph, list item or table row.
#' @noRd
sentence_blocks <- function(txt, word = "study", blocks = TRUE) {
  txt <- as_chr1(txt)
  if (!nzchar(trimws(txt))) return(list())
  txt <- gsub("(^|\n)[ \t]*#{1,6}[^\n]*", "\\1", txt, perl = TRUE)
  if (blocks) txt <- gsub(paste0("(?m)", .gr_rule_line), "", txt, perl = TRUE)
  item <- strsplit(paste0(txt, "\n"), "\n", fixed = TRUE)[[1]]
  item <- if (blocks) line_opens(item, word) else list_number_width(item) > 0L
  lines <- strsplit(paste0(mask_sentence_stops(txt, word), "\n"), "\n", fixed = TRUE)[[1]]
  txt <- vapply(split(lines, cumsum(item)), paste, character(1), collapse = "\n")
  txt <- gsub("([\u3002\uff01\uff1f][\u300d\u300f\uff09\u3011\u201d\u2019]*+)(?![[:space:]\u0004])", "\\1 ",
              txt, perl = TRUE)
  txt <- gsub("\u0003(?![[:space:]])", "\u0003 ", txt, perl = TRUE)
  txt <- gsub("[[:space:]]*\n[[:space:]]*\u0004", " \u0004", txt, perl = TRUE)
  parts <- strsplit(txt, paste0("(?<=[.!?\u3002\uff01\uff1f])\\s++(?!\u0004)|",
                                closed_stop("[.!?\u3002\uff01\uff1f]"), "\\s++", .gr_new_sentence, "|",
                                "(?<=\u0003)\\s+"), perl = TRUE)
  lapply(parts, function(p) {
    p <- gsub("\u0003", "]", gsub("\u0004", "[", p, fixed = TRUE), fixed = TRUE)
    p <- trimws(gsub("\u0001", ".", p, fixed = TRUE))
    # The ">" of a blank line in a quoted block is no sentence.
    p[grepl("[^>]", p)]
  })
}

#' The sentences of a text that are wholly in bold or italics, cite nothing and
#' have more of their paragraph after them: "**Main results.** One trial fell
#' [study 1]", "**Statins save lives.** One trial fell [study 1]".
#'
#' Whether such a run is a heading or a claim cannot be told from its words, so
#' it is neither joined to the next sentence, whose citation it would take, nor
#' reported as a claim that cites nothing. A run that ends its paragraph is a
#' sentence like any other.
#' @noRd
emphasis_leads <- function(text, word = "study") {
  marker <- cite_grammar(word)$marker
  run <- paste0("(?s)^[ \t>]*(?:", .gr_list_mark, "[ \t]+)?([*_]{1,3})(?![*_\\s])(?:(?!\\1).)+\\1$")
  as.character(unlist(lapply(sentence_blocks(text, word), function(p) {
    cites <- grepl(marker, p, perl = TRUE, ignore.case = TRUE)
    words <- grepl("[\\p{L}\\p{N}]", gsub(marker, "", p, perl = TRUE, ignore.case = TRUE), perl = TRUE)
    p[grepl(run, p, perl = TRUE) & !cites & c(words[-1L], FALSE)[seq_along(p)]]
  }), use.names = FALSE))
}

#' The `flag` of such a sentence in `$sentences`.
#' @noRd
.gr_emphasis_flag <- "bold or italic text, cites no study"

#' Sentences as the guard measures them: a run of citation markers standing on
#' its own belongs to the sentence before it.
#'
#' "... a benefit in every adult. [study 1] [study 2]" splits after the full
#' stop, and the markers became a "sentence" of their own: the only claim
#' sentence, with no words in it, and the universal in the sentence they cite
#' was never counted. Moving a marker past the full stop was enough to pass.
#' split_sentences() keeps such a run with its sentence; joined here is one it
#' leaves alone, such as a marker with a full stop of its own.
#' @noRd
measured_sentences <- function(text, word = "study") {
  parts <- split_sentences(text, word)
  if (length(parts) < 2L) return(parts)
  marker <- cite_grammar(word)$marker
  bare <- gsub(marker, "", parts, perl = TRUE, ignore.case = TRUE)
  # \p{L}\p{N} rather than [[:alnum:]], whose reach depends on the locale.
  alone <- !grepl("[\\p{L}\\p{N}]", bare, perl = TRUE) &
    grepl(marker, parts, perl = TRUE, ignore.case = TRUE)
  alone[1] <- FALSE
  if (!any(alone)) return(parts)
  unname(vapply(split(parts, cumsum(!alone)), paste, character(1), collapse = " "))
}

#' Common English words the guard's word lists presuppose.
#'
#' Function words, which every English paragraph is full of and no other
#' language shares often. The short words English has in common with its
#' neighbours ("a", "in", "no", "on", "to", "is", "was") are kept apart in
#' `.gr_guard_english_shared`: they count as English against another
#' language's words, but cannot vouch for accented text on their own, since
#' "a" is also Czech for "and".
#' @noRd
.gr_guard_english <- c("the", "and", "of", "that", "with", "for", "this", "are", "were", "been",
                       "be", "by", "from", "which", "have", "has", "had", "not", "than", "these",
                       "those", "their", "its", "it", "they", "there", "also", "more", "into",
                       "between", "both", "only", "such", "other", "most", "may", "might",
                       "would", "could", "should", "when", "while", "who", "whether", "however",
                       "although", "because")

#' @noRd
.gr_guard_english_shared <- c("a", "an", "in", "on", "to", "is", "was", "as", "at", "or", "no",
                              "so", "we", "can", "but", "all", "one", "two", "three")

#' Common function words of other languages written in the Latin alphabet.
#'
#' French, Spanish, Portuguese, Italian, German, Dutch, the Scandinavian
#' languages, Czech, Polish, Romanian, Hungarian, Turkish, Indonesian. Words
#' that are also English, or that lower-case to a common abbreviation in a
#' clinical review ("il" in IL-6, "los" for length of stay, "von" in von
#' Willebrand, "de" in de novo), are left out: one of those in an English
#' draft would count against it.
#' @noRd
.gr_guard_foreign <- c(
  "le", "les", "des", "du", "une", "est", "sont", "dans", "pour", "qui", "que", "avec", "sur",
  "ont", "aux", "ces", "cette", "\u00e9t\u00e9", "mais", "leur", "leurs", "elle", "ils",
  "el", "las", "en", "por", "una", "fue", "este", "esta", "pero", "como", "m\u00e1s",
  "uma", "n\u00e3o", "foi", "pelo", "pela", "dos",
  "che", "gli", "della", "delle", "sono", "nel", "alla", "anche",
  "der", "das", "den", "dem", "und", "ist", "sind", "zu", "auf", "f\u00fcr", "nicht", "ein",
  "eine", "einer", "wurde", "wurden", "bei", "aus", "auch", "sich", "wir", "oder",
  "het", "een", "zijn", "werd", "niet", "voor", "ook", "bij", "naar",
  "och", "att", "det", "som", "\u00e4r", "og", "ikke",
  "je", "\u017ee", "jsou", "byl", "jako", "si\u0119", "nie", "jest", "przez",
  "\u0219i", "\u00een", "\u00e9s", "egy", "hogy", "nem",
  "ve", "bir", "i\u00e7in", "olarak",
  "yang", "dan", "dengan", "untuk", "ini", "dari", "pada", "tidak", "adalah")

#' Whether the escalation guard can read a text at all.
#'
#' Its hedges, boosters and universals are English stems. On a French draft
#' there were no hedges to keep, "demontrent clairement" (demonstrate clearly)
#' was no booster and "tous les essais" (all the trials) no universal, so every
#' escalation passed and the revision replaced the draft. A guard that cannot
#' read the text must not approve a revision of it.
#'
#' The test is a count, not language identification: a text is unreadable when
#' letters outside the Latin alphabet are a large share of it (Chinese,
#' Russian, Greek, Arabic ...), when common function words of another
#' language outnumber English ones, when accented letters appear with no
#' English function word to vouch for the text, or when twenty or more words
#' include no English function word at all. It can be wrong both ways on a
#' text of a few words: a short English draft with an accented name is not
#' revised, which costs the revision and never the draft; and a sentence or
#' two in a language with no accents and none of the listed words (short
#' Indonesian, say) is read as English, and measured by English words.
#' @noRd
guard_reads <- function(text, word = "study") {
  txt <- gsub(cite_grammar(word)$marker, " ", as_chr1(text), perl = TRUE, ignore.case = TRUE)
  txt <- gsub("(^|\n)[ \t]*#{1,6}[^\n]*", "\\1", txt, perl = TRUE)
  # \p{L}, not [[:alpha:]]: under perl = TRUE the POSIX class is ASCII only,
  # so it could not see the letters this exists to count.
  n_letters <- nchar(gsub("[^\\p{L}]", "", txt, perl = TRUE))
  if (!n_letters) return(TRUE)
  other <- nchar(gsub("[^\\p{L}]|[A-Za-z]", "", txt, perl = TRUE)) / n_letters
  if (other > 0.3) return(FALSE)
  low <- lower_text(txt)
  words <- regmatches(low, gregexpr("\\p{L}+", low, perl = TRUE))[[1]]
  en <- sum(words %in% .gr_guard_english)
  en_any <- en + sum(words %in% .gr_guard_english_shared)
  fo <- sum(words %in% .gr_guard_foreign)
  if (fo > 0L && fo >= en_any) return(FALSE)
  if (en == 0L && other > 0.02) return(FALSE)
  if (en_any == 0L && length(words) >= 20L) return(FALSE)
  TRUE
}

#' Words too common to say which sentence a reworded one came from.
#'
#' For render_revised(), which compares the words of a reworded sentence with
#' the sentences it may have come from. Words under three letters are ignored
#' there already.
#' @noRd
.gr_revise_stopwords <- c("the", "and", "with", "was", "were", "for", "that", "this",
                          "from", "but", "not", "are", "its", "than", "also", "which",
                          "has", "had", "have", "been", "their", "these", "those", "there",
                          "into", "who", "whom", "all", "one", "more", "less", "our")

#' Sentences with nothing dropped between them: pasting them back gives `txt`.
#'
#' For render_revised(), which decides sentence by sentence and has to hand
#' back every character it was given. Cut as split_sentences() cuts, after a
#' full stop, question or exclamation mark that is not part of an abbreviation
#' or inside a bracket ("[study 3 p. 4]" is one citation), and also at every
#' line break, so a heading is a piece of its own. The space after a sentence
#' stays with it, and so do citation markers written after its full stop (see
#' mask_sentence_stops()).
#'
#' With `wrapped = TRUE` a line break inside a paragraph cuts nothing: only one
#' beside a line that starts a sentence of its own does (line_opens()). Those are
#' the sentences of `$sentences`, which gr_repair() looks its pieces up in; cut
#' at every break, a flagged sentence on two lines was never found.
#' @noRd
sentence_spans <- function(txt, wrapped = FALSE) {
  txt <- as_chr1(txt)
  n <- nchar(txt)
  if (!n) return(character(0))
  # Masked character for character, so a position in `masked` is the same
  # position in `txt`.
  masked <- mask_sentence_stops(txt)
  if (wrapped) {
    lines <- strsplit(paste0(txt, "\n"), "\n", fixed = TRUE)[[1]]
    kept <- which(!line_opens(lines) & nzchar(trimws(lines)))
    # The break before such a line, as a space.
    at <- cumsum(nchar(lines) + 1L)[kept[kept > 1L] - 1L]
    ch <- strsplit(masked, "", fixed = TRUE)[[1]]
    ch[at] <- " "
    masked <- paste(ch, collapse = "")
  }
  br <- gregexpr("[\\[\u0004][^\\]\\[\u0003\u0004\n]*[\\]\u0003]", masked, perl = TRUE)
  regmatches(masked, br) <- lapply(regmatches(masked, br),
                                   function(v) gsub("[.!?](?!\\]$)", "\u0001", v, perl = TRUE))
  m <- gregexpr(paste0("(?<=[.!?])[[:space:]]++(?!\u0004)|(?<=\u0003)[[:space:]]*|",
                       closed_stop("[.!?]"), "[[:space:]]++", .gr_new_sentence, "|",
                       "[ \t]*\n[[:space:]]*+(?!\u0004)"), masked, perl = TRUE)[[1]]
  if (m[1] < 0L) return(txt)
  ends <- as.integer(m) + attr(m, "match.length") - 1L
  ends <- unique(ends[ends < n])
  substring(txt, c(1L, ends + 1L), c(ends, n))
}

#' The sentences in a draft that make a claim.
#'
#' A claim-bearing sentence is one carrying a citation marker. The hedge rate is
#' measured over these only: prose between them is what an editing pass is
#' supposed to be free to rewrite, so holding it to a hedging rate would make the
#' guard fire on the work it is meant to permit.
#'
#' Any marker the citation check reads, ranges and locators included. With the
#' listed form alone, a draft citing "[studies 1-3]" had no claim sentences at
#' all, and "Three small trials may suggest" could come back "All trials
#' suggest" with neither the hedge nor the universal rule looking at it.
#' @noRd
claim_sentences <- function(text, word = "study") {
  parts <- measured_sentences(text, word)
  if (!length(parts)) return(character(0))
  parts[grepl(cite_grammar(word)$marker, parts, perl = TRUE, ignore.case = TRUE)]
}

#' Occurrences of each pattern, named, so a revision can be compared to a draft
#' by count, not by which patterns are present.
#'
#' `setdiff()` on the pattern sets let a revision say "demonstrates" five times
#' where the draft said it once: the set of boosters was unchanged, so nothing
#' fired.
#' @noRd
count_marks <- function(low, pats, prefix = TRUE) {
  vapply(pats, function(p) {
    if (!nzchar(low)) return(0L)
    m <- gregexpr(if (prefix) paste0("\\b", p) else p, low, perl = TRUE)[[1]]
    if (m[1] == -1L) 0L else length(m)
  }, integer(1))
}

#' Count hedges, boosters and universals.
#'
#' Hedges and universals over the claim-bearing sentences; boosters over all
#' prose except headings. The asymmetry is deliberate. A universal has ordinary
#' non-claim uses in framing ("the evidence, all of which is relevant"), so
#' measuring it outside a claim would refuse the transitions an editing pass
#' exists to rewrite. A booster does not: an editing pass should never
#' introduce "demonstrates", "confirms" or "conclusive" anywhere in a review,
#' and restricting the booster check to cited sentences left the one place such a
#' sentence gets written (uncited framing prose between the claims)
#' entirely unguarded.
#'
#' `universals_all` is the universal count over all prose too, for the
#' revision that moved words out of the claim sentences; see strength_guard().
#' @noRd
claim_strength <- function(text, word = "study") {
  sents <- measured_sentences(text, word)
  cited <- sents[grepl(cite_grammar(word)$marker, sents, perl = TRUE, ignore.case = TRUE)]
  low_cited <- lower_text(paste(cited, collapse = " "))
  low_all <- lower_text(paste(sents, collapse = " "))
  list(sentences = length(cited),
       uncited = length(sents) - length(cited),
       hedges = sum(count_marks(low_cited, .gr_hedges)),
       boosters = count_marks(low_all, .gr_boosters),
       universals = count_marks(low_cited, .gr_universals, prefix = FALSE),
       universals_all = count_marks(low_all, .gr_universals, prefix = FALSE))
}

#' Refuse a revision that made the review claim more than the draft did.
#'
#' Three rules, no tolerances, each answering a way an editing pass escalates:
#'
#'   * A universal quantifier that was not there before. "All trials" out of
#'     "the trials" is the largest possible strengthening and the least likely to
#'     be a legitimate edit.
#'   * A booster stem that was not there before. An editing pass should never
#'     introduce "demonstrates" where the draft said "suggests".
#'   * Fewer hedges than the draft's rate implies, scaled by how much
#'     claim-bearing prose survived. Shorter is allowed to carry fewer hedges
#'     (that is the `cut` pass doing its job), but never none if the draft had
#'     any: `floor()` made the implied minimum 0 whenever the revision had fewer
#'     claim sentences than the draft, so merging two hedged sentences into one
#'     unhedged sentence passed, which is the exact edit this guard exists to
#'     catch. It does not promise that every legitimate cut passes: a
#'     pass that removes the most heavily hedged sentence lowers the rate, and is
#'     refused. The cost of that is a discarded pass and a warning; the draft
#'     stands.
#'
#' Universals are counted over the claim sentences, so that framing prose can
#' say "all of which", unless the revision has fewer claim sentences or more
#' uncited ones than the draft. Then a claim may be sitting in uncited prose,
#' its marker dropped or moved, and universals are counted over everything:
#' "Participants over 65 had more adverse events [study 1]" came back as "All
#' patients over 65 always suffer more adverse events", uncited, and no rule
#' looked at it.
#'
#' A text the guard cannot read (guard_reads()) is refused outright, the
#' draft or the revision: counting English stems in French finds nothing to
#' refuse.
#' @noRd
strength_guard <- function(before, after, word = "study") {
  for (t in list(list(before, "draft"), list(after, "revision"))) {
    if (!guard_reads(t[[1]], word)) {
      return(list(ok = FALSE, reason = sprintf(
        "the %s is not in English, and the check against strengthening a claim reads English only",
        t[[2]])))
    }
  }
  b <- claim_strength(before, word)
  a <- claim_strength(after, word)
  if (a$sentences < b$sentences || a$uncited > b$uncited) {
    b$universals <- b$universals_all
    a$universals <- a$universals_all
  }
  new_u <- names(a$universals)[a$universals > b$universals]
  if (length(new_u)) {
    return(list(ok = FALSE, reason = sprintf(
      "the revision introduced %s into a claim", paste(gsub("\\\\b|\\(\\?!.*", "", new_u), collapse = ", "))))
  }
  new_b <- names(a$boosters)[a$boosters > b$boosters]
  if (length(new_b)) {
    # "into the review", not "into a claim": boosters are counted over the
    # framing prose too, so the sentence that introduced one may carry no marker.
    return(list(ok = FALSE, reason = sprintf(
      "the revision introduced '%s' into the review", paste(new_b, collapse = "', '"))))
  }
  if (b$sentences > 0L && a$sentences > 0L) {
    need <- if (b$hedges == 0L) 0L else
      max(1L, as.integer(ceiling(b$hedges * min(1, a$sentences / b$sentences))))
    if (a$hedges < need) {
      return(list(ok = FALSE, reason = sprintf(
        "the revision dropped hedging: %d hedge(s) across %d claim sentence(s), where the draft's rate implies at least %d",
        a$hedges, a$sentences, need)))
    }
  }
  list(ok = TRUE, reason = NA_character_)
}

#' How many times the text cites each study, named by id.
#'
#' A range counts once for every id in it, so "[studies 1-3]" and "[study 1]
#' [study 2] [study 3]" cite the same.
#' @noRd
cite_counts <- function(text, word = "study") {
  txt <- as_chr1(text)
  hits <- regmatches(txt, gregexpr(cite_grammar(word)$marker, txt, perl = TRUE,
                                   ignore.case = TRUE))[[1]]
  # Each distinct marker read once: a review cites the same few studies many times.
  u <- unique(hits)
  ids <- unlist(lapply(u, cite_marker_ids, word = word)[match(hits, u)], use.names = FALSE)
  if (!length(ids)) return(stats::setNames(integer(0), character(0)))
  tab <- table(factor(id_text(ids), levels = id_text(sort(unique(ids)))))
  stats::setNames(as.integer(tab), names(tab))
}

#' Why a revision moved citations in a way the set comparison cannot see, or NA.
#'
#' revise_once() compares the SET of studies cited, which a revision could keep
#' while doing two things the documentation says discard a pass:
#'
#'   * citing a study more often than the draft did. Each extra marker
#'     attributes one more statement to that study; with the set unchanged,
#'     "The drug cures the disease [study 1]" could be added to a draft that
#'     cited study 1 once, for something else.
#'   * taking the marker off a claim sentence that stays, which is what fewer
#'     claim sentences alongside more uncited ones means. The claim is then
#'     the review's own assertion, with the study still cited somewhere else.
#'     A cut that removes a claim sentence whole is not this: it leaves fewer
#'     claim sentences and no more uncited ones.
#'
#' A citation dropped as a sentence is cut, or merged into its neighbour's, is
#' allowed: that is what the `cut` pass is for.
#' @noRd
citation_shift <- function(before, after, word = "study") {
  b <- cite_counts(before, word)
  a <- cite_counts(after, word)
  was <- b[names(a)]
  was[is.na(was)] <- 0L
  more <- names(a)[a > was]
  if (length(more)) {
    return(sprintf("the revision cited %s more often than the draft did",
                   paste(sprintf("study %s (%d times, not %d)", more, a[more], was[more]),
                         collapse = ", ")))
  }
  count <- function(txt) {
    sents <- measured_sentences(txt, word)
    cited <- sum(grepl(cite_grammar(word)$marker, sents, perl = TRUE, ignore.case = TRUE))
    list(sentences = cited, uncited = length(sents) - cited)
  }
  sb <- count(before)
  sa <- count(after)
  lost <- min(sb$sentences - sa$sentences, sa$uncited - sb$uncited)
  if (lost > 0L) {
    return(sprintf(paste0("the revision took the citation off %d claim sentence(s): %d fewer ",
                          "carry a marker, and %d more carry none"),
                   lost, sb$sentences - sa$sentences, sa$uncited - sb$uncited))
  }
  NA_character_
}

# ---------------------------------------------------------------------------
# The guard on what a claim says. Markers, hedges and figures can all stay
# where they were while "did not reduce" becomes "did reduce", "lower" becomes
# "higher", or two studies change places. Each claim of the revision is
# compared with the draft claim it most resembles, and refused only where the
# words the change is about are in both. A pass refused for nothing costs its
# call; one kept wrongly is published.
# ---------------------------------------------------------------------------

#' Words that say a thing did not happen, before what they deny ("did not
#' reduce") and after it ("pain was unchanged"). Either way of saying it is
#' as good as the other, so "failed to reduce" is no change.
#' @noRd
.gr_denial_words <- paste0(
  "\\b(?:not|no|never|none|neither|nor|without|cannot|fail(?:s|ed|ing|ure)?|lack(?:s|ed|ing)?|",
  "absen(?:t|ce)|hardly|barely|scarcely|little|similar(?:ly)?|comparable|equivalent|equal(?:ly)?|",
  "same|identical|stable|constant|steady|ineffective|insufficient|inconclusive|insignificant(?:ly)?|",
  "un(?:changed|affected|altered|clear|likely|able|related|certain|supported)|",
  "non-?(?:significant(?:ly)?|inferior(?:ity)?|existent)|fell short|unsuccessful(?:ly)?)\\b|n't\\b")

#' Phrases with a negation in them that deny nothing.
#' @noRd
.gr_denial_exempt <- paste0(
  "\\b(?:not (?:only|just|merely|all|every|always)|no (?:more|fewer|less|later|earlier) than|",
  "no doubt|whether or not)\\b")

#' Words that say which way, on two axes: up or down, and better or worse.
#' @noRd
.gr_claim_ways <- c(
  up = paste0("\\b(?:increas(?:e|es|ed|ing)|rais(?:e|es|ed|ing)|rises?|risen|rising|rose|higher|greater|",
              "more|gain(?:s|ed)?|gr[eo]w(?:s|n|th)?|longer|superior)\\b"),
  down = paste0("\\b(?:decreas(?:e|es|ed|ing)|reduc(?:e|es|ed|ing|tions?)|lower(?:s|ed|ing)?|fall(?:s|en|ing)?|",
                "fell|declin(?:e|es|ed|ing)|drop(?:s|ped)?|less|fewer|shorter|smaller|inferior)\\b"),
  better = "\\b(?:improv(?:e|es|ed|ing|ements?)|better|benefi(?:t|ts|ted|cial))\\b",
  worse = "\\b(?:wors(?:e|en|ens|ened|ening)|harm(?:s|ed|ful)?|deteriorat(?:e|es|ed|ion))\\b")

#' @noRd
.gr_claim_versus <- "\\b(?:than|versus|vs|compared (?:with|to)|relative to|(?:superior|inferior) to)\\b"

#' @noRd
.gr_claim_plain <- c(
  "the", "and", "but", "was", "were", "are", "is", "be", "been", "had", "has", "have", "did", "does",
  "do", "for", "with", "that", "this", "these", "those", "from", "who", "which", "while", "whereas",
  "when", "than", "into", "its", "it", "their", "they", "there", "in", "on", "of", "to", "at",
  "by", "an", "a", "or", "as", "also", "any", "some", "both", "one", "between", "among", "during",
  "versus", "vs", "compared", "however", "although", "may", "might", "could", "can", "would",
  "will", "study", "studies", "trial", "trials", "found", "showed", "reported", "observed", "seen")

#' The words of a claim that carry its content, cut to a stem so "reduce" and
#' "reduction" are one. Negations and the plainest words are left out.
#' @noRd
claim_words <- function(low) {
  low <- gsub(.gr_denial_words, " ", low, perl = TRUE)
  w <- regmatches(low, gregexpr("[0-9]+(?:[.,][0-9]+)*|\\p{L}+", low, perl = TRUE))[[1L]]
  unique(substr(w[!w %in% .gr_claim_plain & !(nchar(w) < 3L & grepl("^\\p{L}+$", w, perl = TRUE))], 1L, 5L))
}

#' What each negation of a claim denies: the content words from it to the end
#' of its clause, at most four, and with `wide`, or where none follow, those
#' before it in the clause.
#' @noRd
claim_denials <- function(low, wide = FALSE) {
  clauses <- strsplit(low, "[,;:()]|\\b(?:and|but|while|whereas|although|though)\\b", perl = TRUE)[[1L]]
  out <- lapply(clauses, function(x) {
    m <- gregexpr(.gr_denial_words, x, perl = TRUE)[[1L]]
    if (m[1L] < 0L) return(NULL)
    lapply(seq_along(m), function(i) {
      after <- utils::head(claim_words(substring(x, m[i] + attr(m, "match.length")[i])), 4L)
      before <- utils::tail(claim_words(substr(x, 1L, m[i] - 1L)), 4L)
      word <- substr(x, m[i], m[i] + attr(m, "match.length")[i] - 1L)
      # "pain was similar in both arms" denies a change of pain.
      last <- grepl("^(?:similar|compar|equi|equal|same|ident|stab|const|stead|un|abs|insig|non)", word,
                    perl = TRUE)
      if (wide) unique(c(before, after)) else if (last && length(before)) before else
        if (length(after)) after else before
    })
  })
  Filter(length, unlist(out, recursive = FALSE))
}

#' The cited claims of a text: each citing sentence, cut after each run of
#' markers where every piece has words enough to be a claim ("pain fell
#' [study 1] and sleep improved [study 2]" is two, "Smith [study 1] and Lee
#' [study 2] found it" is one).
#' @noRd
claim_pieces <- function(text, word = "study") {
  marker <- cite_grammar(word)$marker
  sents <- measured_sentences(text, word)
  sents <- sents[grepl(marker, sents, perl = TRUE, ignore.case = TRUE)]
  piece <- function(x) {
    low <- lower_text(gsub("\u2019", "'", gsub(marker, " ", x, perl = TRUE, ignore.case = TRUE), fixed = TRUE))
    low <- gsub(.gr_denial_exempt, " ", low, perl = TRUE)
    # "more than 100 adults" says no direction.
    low <- gsub("\\b(?:more|less|fewer|greater|higher|lower) than (?=\\W?[0-9])", " ", low, perl = TRUE)
    list(text = x, low = low, words = claim_words(low), ids = cited_ids(x, word))
  }
  unlist(lapply(sents, function(s) {
    run <- gregexpr(paste0("(?:", marker, "[\\s,;.]*)+"), s, perl = TRUE, ignore.case = TRUE)[[1L]]
    end <- run + attr(run, "match.length") - 1L
    if (length(end) > 1L) {
      parts <- substring(s, c(1L, end[-length(end)] + 1L), c(end[-length(end)], nchar(s)))
      parts <- lapply(parts, piece)
      if (all(lengths(lapply(parts, `[[`, "words")) >= 3L)) return(parts)
    }
    list(piece(s))
  }), recursive = FALSE)
}

#' Does claim `a` compare the same two things as claim `d` the other way round?
#' "lower with the drug than with placebo", "lower with placebo than with the
#' drug".
#' @noRd
claim_exchanged <- function(d, a) {
  sides <- function(x) {
    m <- regexpr(.gr_claim_versus, x$low, perl = TRUE)
    if (m < 0L) return(NULL)
    rest <- substring(x$low, m + attr(m, "match.length"))
    than <- sub("[,;:()].*$|\\b(?:and|but|while|whereas|although|in|at|after|over|during)\\s.*$", "",
                sub("^\\s*(?:in|with|for|among|after|at)\\s", "", rest, perl = TRUE), perl = TRUE)
    than <- utils::head(claim_words(than), 3L)
    list(than = than, other = setdiff(x$words, than))
  }
  sd <- sides(d)
  sa <- sides(a)
  if (is.null(sd) || is.null(sa)) return(FALSE)
  any(sa$than %in% sd$other) && any(sd$than %in% sa$other)
}

#' Why a revision says something else than its draft did, or NA: a negation
#' lost or gained, a direction or a comparison turned round, or a claim that
#' moved to another study. `kind` is "citation" for the last.
#'
#' Reads English, as strength_guard() does, and sees only a change made to a
#' claim that is otherwise recognisably the draft's.
#' @noRd
claim_shift <- function(before, after, word = "study") {
  none <- list(ok = TRUE, reason = NA_character_, kind = NA_character_)
  was <- claim_pieces(before, word)
  now <- claim_pieces(after, word)
  if (!length(was) || !length(now)) return(none)
  no <- function(kind, what, d, a) {
    short <- function(x) {
      x <- trimws(gsub("\\s+", " ", x, perl = TRUE))
      if (nchar(x) > 120L) paste0(substr(x, 1L, 117L), "...") else x
    }
    list(ok = FALSE, kind = kind, reason = sprintf("the revision %s: \"%s\" became \"%s\"", what,
                                                   short(d$text), short(a$text)))
  }
  same_text <- vapply(was, `[[`, "", "low")
  for (a in now) {
    if (!length(a$words)) next
    like <- vapply(was, function(d) {
      if (!length(d$words)) 0 else
        2 * length(intersect(a$words, d$words)) / (length(a$words) + length(d$words))
    }, numeric(1))
    ours <- vapply(was, function(d) any(d$ids %in% a$ids), logical(1))
    # Its words are another study's claim, and no claim of its own study is
    # nearly as close.
    k <- which.max(like)
    if (like[k] >= 0.6 && !ours[k] && max(0, like[ours]) <= like[k] - 0.3) {
      return(no("citation", "cites another study for a claim", was[[k]], a))
    }
    if (!any(ours)) next
    like[!ours] <- 0
    k <- which.max(like)
    if (like[k] < 0.5 || a$low %in% same_text[ours]) next
    d <- was[[k]]
    # The words denied are still there and nothing denies them.
    lost <- function(from, to) {
      wide <- claim_denials(to$low, wide = TRUE)
      any(vapply(claim_denials(from$low), function(w) {
        mean(w %in% to$words) >= 2 / 3 && !any(vapply(wide, function(x) any(w %in% x), logical(1)))
      }, logical(1)))
    }
    if (lost(d, a)) return(no("claim", "took a negation out of a claim", d, a))
    # Another draft claim of the study may have been merged in, and brought it.
    others <- was[ours & like >= 0.3]
    if (all(vapply(others, function(o) lost(a, o), logical(1)))) {
      return(no("claim", "put a negation into a claim", d, a))
    }
    ways <- function(x) vapply(.gr_claim_ways, grepl, logical(1), x = x$low, perl = TRUE)
    wd <- ways(d)
    wa <- ways(a)
    turned <- function(p, q) {
      (wd[[p]] && !wd[[q]] && !wa[[p]] && wa[[q]]) || (wd[[q]] && !wd[[p]] && !wa[[q]] && wa[[p]])
    }
    axis <- turned("up", "down") || turned("better", "worse")
    exchanged <- claim_exchanged(d, a)
    # Both turned say the same thing again.
    if (axis && !exchanged) return(no("claim", "turned a claim round", d, a))
    if (exchanged && !axis && any(wd) && any(wa)) {
      return(no("claim", "exchanged the two sides of a comparison", d, a))
    }
  }
  none
}

#' Which passes a `coherence` argument asks for.
#'
#' `TRUE` means all three, for the callers written before there were three.
#' @noRd
revise_passes <- function(coherence) {
  if (is.null(coherence) || isFALSE(coherence)) return(character(0))
  if (isTRUE(coherence)) return(.gr_revise_passes)
  want <- as.character(coherence)
  bad <- setdiff(want, .gr_revise_passes)
  if (length(bad)) {
    gr_abort(sprintf("Unknown revision pass(es): %s. Available: %s.",
                     paste(sQuote(bad), collapse = ", "),
                     paste(.gr_revise_passes, collapse = ", ")),
             class = "gr_unknown_method")
  }
  .gr_revise_passes[.gr_revise_passes %in% want]
}

#' @noRd
.gr_revise_prompts <- c(
  structure = paste0(
    "You reorder a finished review so it reads as one argument. ",
    "Move and merge paragraphs; add or rewrite only the transitions between them. ",
    "DO NOT reword any sentence that makes a claim, and do not change, add or remove a single ",
    "citation marker. Return the whole review."),
  cut = paste0(
    "You cut a finished review to length. Remove repetition, filler and anything the review says ",
    "twice. ",
    "DO NOT change what any surviving claim says: keep its hedging, its qualifiers and its ",
    "citation markers exactly. If a claim is only stated once, it stays. Return the whole review."),
  register = paste0(
    "You polish the prose of a finished review sentence by sentence. ",
    "DO NOT reorder anything, do not cut anything, and do not strengthen any claim: a sentence ",
    "that said 'three small trials suggest' must not come back as 'trials show'. Keep every ",
    "citation marker where it is. Return the whole review."))

#' Run the revision passes over a marked draft.
#'
#' Each pass is independent: a pass that fails its guards is discarded and the
#' next runs on the text that survived, so one bad revision costs that pass
#' rather than the document. `steps` is each kept pass's text in order, which
#' render_revised() follows one pass at a time.
#'
#' `rounds` (gr_synthesise()'s `coherence_rounds`): how many times each pass
#' may run, each round on the text the round before kept. A pass stops at its
#' first round that is not kept or gives the text back unchanged, since the
#' next round would be sent the same text. Each round is a row of the report,
#' numbered in `round`.
#' @noRd
synth_revise <- function(drafted, question, client, spec, trace, style = NULL,
                         passes = .gr_revise_passes, rounds = 1L) {
  text <- as_chr1(drafted)
  report <- list()
  steps <- character(0)
  judging <- identical(spec[["revision_check", exact = TRUE]], "judge")
  flags <- list()
  # Every pass is measured by strength_guard(), whose words are English. On a
  # draft in another language it could refuse nothing, so a pass that turned
  # "three small trials suggest" into "trials prove" was kept and published.
  # Not sent at all, rather than sent and then refused: the call costs money
  # and its result could not be kept.
  unread <- length(passes) > 0L && !guard_reads(text)
  if (unread) {
    gr_warn(paste0("The revision pass(es) were not run: the check that refuses a revision which ",
                   "strengthens a claim reads English, and this draft is not in English. The draft ",
                   "is kept as written."),
            class = "gr_revision_unguarded")
  }
  for (pass in passes) for (round in seq_len(max(1L, as_int1(rounds, 1L)))) {
    step <- if (unread) {
      list(ran = FALSE, kept = FALSE,
           reason = "the draft is not in English, which the escalation guard reads")
    } else revise_once(text, question, client, spec, trace, style, pass)
    report[[length(report) + 1L]] <- data.frame(
      pass = pass, round = round, ran = isTRUE(step$ran), kept = isTRUE(step$kept),
      # Comma-joined rather than a list column: this frame is printed, written to
      # an audit report and read back out of a CSV, and a list column survives
      # none of that.
      lost = as_chr1(step$lost, NA_character_), added = as_chr1(step$added, NA_character_),
      reason = as_chr1(step$reason, NA_character_),
      # NA for a pass refused before its length was measured, or never sent.
      words_before = as_int1(step$words_before, NA_integer_),
      words_after = as_int1(step$words_after, NA_integer_), stringsAsFactors = FALSE)
    # Under revision_check = "judge", the sentences the judge flagged, as a
    # column of this frame only then, so the default report keeps its shape.
    if (judging) {
      jd <- step[["judged", exact = TRUE]]
      report[[length(report)]]$flagged <- if (is.null(jd)) NA_integer_ else
        sum(jd$verdict %in% c("stronger", "not_entailed"))
      if (!is.null(jd) && nrow(jd)) {
        flags[[length(flags) + 1L]] <- cbind(data.frame(pass = pass, round = round,
                                                        stringsAsFactors = FALSE), jd)
      }
    }
    changed <- isTRUE(step$kept) && !identical(step$text, text)
    if (isTRUE(step$kept)) {
      text <- step$text
      steps <- c(steps, text)
    }
    if (!changed) break
  }
  rep_df <- if (length(report)) do.call(rbind, report) else
    data.frame(pass = character(0), round = integer(0), ran = logical(0), kept = logical(0),
               lost = character(0), added = character(0), reason = character(0),
               words_before = integer(0), words_after = integer(0), stringsAsFactors = FALSE)
  rownames(rep_df) <- NULL
  if (judging && !"flagged" %in% names(rep_df)) rep_df$flagged <- integer(0)
  list(text = if (identical(text, as_chr1(drafted))) NULL else text, report = rep_df,
       steps = steps,
       flags = if (judging) {
         if (length(flags)) do.call(rbind, flags) else
           data.frame(pass = character(0), round = integer(0), sentence = character(0),
                      verdict = character(0), reason = character(0), stringsAsFactors = FALSE)
       })
}

#' Every provider's spelling of "stopped at the output limit".
#'
#' Chat Completions says "length", Anthropic "max_tokens", Gemini "MAX_TOKENS",
#' and the Responses API (this package's default) reports the reply's
#' status, "incomplete", with "max_output_tokens" as the reason. Only "length"
#' was recognised, so on the default path a revision cut off after its last
#' unique citation passed every other check and replaced the draft, and the
#' published review ended mid-sentence. Compared case-insensitively, and
#' whether or not the client has already normalised the value.
#' @noRd
.gr_cut_off_reasons <- c("length", "max_tokens", "max_output_tokens", "incomplete")

#' Whether a model reply stopped at its output limit rather than finishing.
#' @noRd
reply_cut_off <- function(res) {
  lower_text(as_chr1(res$finish_reason, "")) %in% .gr_cut_off_reasons
}

#' Whether a reply is not whole: cut off at its output limit, or ended early
#' by the provider for another reason (`incomplete` on a gr_result). What every
#' reader asks before it takes a reply for a complete answer. reply_cut_off()
#' stays for the messages that name the limit and how to raise it.
#' @noRd
reply_partial <- function(res) {
  reply_cut_off(res) || isTRUE(res$incomplete)
}

#' @noRd
revise_once <- function(drafted, question, client, spec, trace, style, pass) {
  sys <- .gr_revise_prompts[[pass]]
  if (is_nonblank(style)) sys <- paste0(sys, "\n\nRegister: ", as_chr1(style))
  # "never": the messages built below carry the question once.
  overhead <- prompt_overhead(question, sys, "never")

  # Budgeted for the WHOLE document, because that is what comes back. Sizing a
  # whole-draft rewrite by a section's allowance asked a model revising 4800
  # tokens for 300, and the citation check then blamed the model for the
  # truncation that budgeting caused.
  need <- as.integer(ceiling(hr_count_tokens(drafted) * 1.15) + 64L)
  info <- hr_model_info(spec$model)
  room <- as.integer(info$max_output)
  if (need > room) {
    gr_warn(sprintf(paste0("The draft is about %d tokens and '%s' can emit at most %d, so the ",
                           "'%s' pass was skipped rather than returning a review cut off ",
                           "part-way."),
                    hr_count_tokens(drafted), spec$model, room, pass),
            class = "gr_coherence_skipped")
    return(list(ran = FALSE, kept = FALSE, reason = "draft exceeds the output limit"))
  }
  bud <- hr_budget(spec$model, reserve_output = need, overhead = overhead)
  # `bud$output < need` as well as the input test. hr_budget() shrinks the output
  # reserve to the floor rather than failing when the window is tight, and a
  # smaller reserve makes bud$input LARGER, so a draft with no room for its own
  # rewrite passed this check, and the call then went out with max_output = need
  # anyway. Bigger drafts were being sent where smaller ones were skipped.
  if (bud$output < need || hr_count_tokens(drafted) > bud$input) {
    gr_warn(sprintf(paste0("The draft does not fit one prompt alongside room to rewrite it, so ",
                           "the '%s' pass was skipped."), pass),
            class = "gr_coherence_skipped")
    return(list(ran = FALSE, kept = FALSE, reason = "draft exceeds the context window"))
  }
  res <- hr_call(client, list(
    list(role = "system", content = sys),
    list(role = "user", content = paste0("Review question: ", question)),
    list(role = "user", content = paste0("<draft>\n", drafted, "\n</draft>"))
  ), model = spec$model, max_output = need, temperature = spec$temperature,
     trace = trace, label = paste0("synthesise.revise.", pass),
     effort = spec$effort)
  if (is_refused(res)) {
    return(list(ran = FALSE, kept = FALSE, reason = paste(cap_name(trace), "reached")))
  }

  # Before usable_text(): a reply cut off at the limit is truncated whether or
  # not the client counts it as a success, and saying "the call failed" about it
  # would send the reader looking at the network instead of at the limit.
  if (reply_partial(res)) {
    gr_warn(sprintf(paste0("The '%s' pass was discarded: the revision arrived cut off before it ",
                           "finished (finish reason '%s')."),
                    pass, as_chr1(res$finish_reason)),
            class = "gr_coherence_truncated")
    return(list(ran = TRUE, kept = FALSE, reason = "revision truncated"))
  }
  if (!usable_text(res)) {
    return(list(ran = TRUE, kept = FALSE, reason = "the revision call failed"))
  }
  before <- cited_ids(drafted, "study")
  after <- cited_ids(res$text, "study")
  if (!setequal(before, after)) {
    lost <- sort(setdiff(before, after)); gained <- sort(setdiff(after, before))
    reason <- sprintf("the revision changed the citations (%s)",
                      paste(c(if (length(lost)) sprintf("dropped %s",
                                                        paste(lost, collapse = ", ")),
                              if (length(gained)) sprintf("added %s",
                                                          paste(gained, collapse = ", "))),
                            collapse = "; "))
    gr_warn(sprintf("The '%s' pass was discarded: %s.", pass, reason),
            class = "gr_coherence_rejected")
    return(list(ran = TRUE, kept = FALSE, reason = reason,
                lost = if (length(lost)) paste(lost, collapse = ", ") else NA_character_,
                added = if (length(gained)) paste(gained, collapse = ", ") else NA_character_))
  }
  # The comparison above sees only what cited_ids() can read. A revision that
  # wrote "[studies 2 to 9]" matched the draft's citations exactly and replaced
  # it, and the published review carried a citation no check had looked at,
  # while every section's own count of unreadable citations described the
  # draft, not this.
  unread <- setdiff(unparsed_citations(res$text, "study"), unparsed_citations(drafted, "study"))
  if (length(unread)) {
    reason <- sprintf("the revision wrote citation(s) the check cannot read (%s)",
                      paste(unread, collapse = ", "))
    gr_warn(sprintf("The '%s' pass was discarded: %s.", pass, reason),
            class = "gr_coherence_rejected")
    return(list(ran = TRUE, kept = FALSE, reason = reason))
  }
  # Same studies, cited differently: a marker reused for a new sentence, or
  # taken off a claim that stays.
  moved <- citation_shift(drafted, res$text, "study")
  if (!is.na(moved)) {
    gr_warn(sprintf("The '%s' pass was discarded: %s.", pass, moved),
            class = "gr_coherence_rejected")
    return(list(ran = TRUE, kept = FALSE, reason = moved))
  }
  # The guard the citation check cannot make. Same markers, stronger claim.
  st <- strength_guard(drafted, res$text)
  if (!isTRUE(st$ok)) {
    gr_warn(sprintf("The '%s' pass was discarded: %s.", pass, st$reason),
            class = "gr_revision_escalated")
    return(list(ran = TRUE, kept = FALSE, reason = st$reason))
  }
  # And same words, other numbers. Every check above passed a pass that turned
  # the draft's "d = 0.41 [study 3]" into "d = 0.61 [study 3]": the markers,
  # the hedges and the claims were all where they had been. No pass may add
  # anything, so a figure the draft does not have is never an edit.
  fg <- figure_guard(drafted, res$text)
  if (!isTRUE(fg$ok)) {
    gr_warn(sprintf("The '%s' pass was discarded: %s.", pass, fg$reason),
            class = "gr_revision_new_figure")
    return(list(ran = TRUE, kept = FALSE, reason = fg$reason))
  }
  # Same markers, hedges and figures, and the opposite said.
  cs <- claim_shift(drafted, res$text)
  if (!isTRUE(cs$ok)) {
    gr_warn(sprintf("The '%s' pass was discarded: %s.", pass, cs$reason),
            class = if (identical(cs$kind, "citation")) "gr_coherence_rejected" else
              "gr_revision_reversed")
    return(list(ran = TRUE, kept = FALSE, reason = cs$reason))
  }
  # Safe is not the same as done. A 'cut' handed back as long as it went out
  # passed every check above and was kept as a cut. Last, so a revision that
  # is unsafe as well is reported for that.
  len <- revision_length(drafted, res$text, pass, trace)
  words <- len[c("words_before", "words_after")]
  if (!is.na(len$reason)) {
    gr_warn(sprintf(paste0("The '%s' pass was discarded because it did not shorten the review: ",
                           "%d words of prose before, %d after."),
                    pass, len$words_before, len$words_after),
            class = "gr_revision_uncut")
    return(c(list(ran = TRUE, kept = FALSE, reason = len$reason), words))
  }
  # revision_check = "judge": every sentence the kept revision changed is
  # graded against the draft sentences it came from. Advisory: a flag is
  # reported and warned about, and the revision stands.
  judged <- if (identical(spec[["revision_check", exact = TRUE]], "judge")) {
    judge_revision(drafted, res$text, client, spec, trace)
  }
  if (!is.null(judged)) {
    bad <- judged[judged$verdict %in% c("stronger", "not_entailed"), , drop = FALSE]
    if (nrow(bad)) {
      gr_warn(sprintf(paste0("The judge flagged %d sentence(s) of the '%s' pass as claiming more ",
                             "than the draft (advisory; the revision was kept): %s"),
                      nrow(bad), pass, paste(sprintf("\"%s\" (%s)", bad$sentence, bad$verdict),
                                             collapse = "; ")),
              class = "gr_revision_flagged")
    }
  }
  c(list(ran = TRUE, kept = TRUE, text = res$text, reason = NA_character_), words,
    if (!is.null(judged)) list(judged = judged))
}

# ---------------------------------------------------------------------------
# revision_check = "judge": an advisory check behind the lexicon guard.
# The guard counts words, so a revision that turns "is associated with" into
# "reduces" passes it: neither phrase is a hedge or a booster. Each sentence
# the revision changed is graded by a model judge (hr_judge(), so its
# requests are held to the run's governor) against the draft sentences it
# came from: does it follow from them, and does it claim no more? A sentence
# the judge finds stronger, or not entailed, is flagged. The check is
# advisory: it flags and warns, and never changes or discards the revision.
# ---------------------------------------------------------------------------

#' What the revision judge decides, in words.
#' @noRd
.gr_revision_rubric <- paste(
  "The reference is one or more sentences of a draft review; the response is a revised",
  "sentence. Grade 'holds' when everything the response claims follows from the reference",
  "and no claim is stronger: no hedge dropped from a claim, no association made a cause, no",
  "'some' made 'all'. Moving a hedge into another sentence while the claim keeps it is fine.",
  "Grade 'stronger' when the response claims more than the reference supports, and",
  "'not_entailed' when it says something the reference does not say at all.")

#' The judge's reply schema: one of three grades and a reason.
#' @noRd
.gr_revision_schema <- list(
  type = "object", additionalProperties = FALSE, required = list("verdict", "reason"),
  properties = list(verdict = list(type = "string",
                                   enum = list("holds", "stronger", "not_entailed")),
                    reason = list(type = "string")))

#' The draft sentences a revised sentence came from: those citing a study
#' it cites, else the two that share most of its words.
#' @noRd
revision_sources <- function(sentence, draft_sents, word = "study") {
  ids <- cited_ids(sentence, word)
  if (length(ids)) {
    hit <- vapply(draft_sents, function(s) any(cited_ids(s, word) %in% ids), logical(1))
    if (any(hit)) return(draft_sents[hit])
  }
  words <- function(x) unique(strsplit(lower_text(gsub("[^[:alnum:] ]", " ", x)), " +")[[1]])
  w <- words(sentence)
  share <- vapply(draft_sents, function(s) {
    d <- words(s)
    length(intersect(w, d)) / max(length(union(w, d)), 1L)
  }, numeric(1))
  draft_sents[utils::head(order(-share), 2L)]
}

#' Grade each sentence a revision changed against the draft sentences it came
#' from. Returns a data frame of `sentence`, `verdict` (`"holds"`,
#' `"stronger"`, `"not_entailed"`, or `NA` when the judge gave none) and
#' `reason`, one row per changed sentence.
#' @noRd
judge_revision <- function(before, after, client, spec, trace, word = "study") {
  draft <- trimws(measured_sentences(before, word))
  revised <- trimws(measured_sentences(after, word))
  changed <- revised[nzchar(revised) & !revised %in% draft]
  out <- data.frame(sentence = character(0), verdict = character(0), reason = character(0),
                    stringsAsFactors = FALSE)
  for (s in changed) {
    ref <- paste(revision_sources(s, draft, word), collapse = " ")
    if (!nzchar(trimws(ref))) next
    # A judge of its own when one was given: a model grades its own writing
    # kindly, so another family is the better choice.
    own <- spec[["revision_judge", exact = TRUE]]
    j <- tryCatch(hr_judge(c(revision = s), own$client %||% client, mode = "grade",
                           reference = ref, effort = own$effort,
                           model = own$model %||% (if (is.null(own$client)) spec$model), orders = 1, rubric = .gr_revision_rubric,
                           schema = .gr_revision_schema, trace = trace),
                  error = function(e) NULL)
    ok <- !is.null(j) && identical(j$outcome, "answered")
    out[nrow(out) + 1L, ] <- list(s, if (ok) as_chr1(j$value) else NA_character_,
                                  if (ok) as_chr1(j$verdicts$reason[1], NA_character_)
                                  else "the judge gave no verdict")
  }
  out
}
