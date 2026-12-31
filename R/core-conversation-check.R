# core-conversation-check.R: the dialogue condensation check.
#
# One scripted dialogue is played through an hr_conversation() under each way
# of condensing it: the whole history (the ceiling), masking, summaries,
# masking then summaries, and restarts. Facts are planted across its turns,
# some in a tool's site reports and some in the user's own words, with lures
# (the same measure for a near-namesake, with another value), a value a
# later user turn corrects, and a rule the user sets in the first turn. The
# last turn asks about one planted item, and the scorer looks for the planted
# values in the reply by normalised match, with no model judge. The check is
# a reference, a scorer and arms for hr_benchmark(); it runs offline against
# hr_script_client() or hr_mock_client() and against a real client the same
# way.

#' The modes the check builds an arm for, in the order it reports them.
#' @noRd
.hr_dialogue_modes <- c("none", "mask", "summary", "mask_then_summary", "restart")

#' The arguments of hr_conversation() the check sets for every arm. The
#' governor comes with the run's trace.
#' @noRd
.hr_dialogue_owned <- c("client", "system", "trace", "condense", "budget", "governor")

#' The system prompt of every dialogue.
#' @noRd
.hr_dialogue_system <- paste(
  "You help a user keep track of figures from a series of site reports.",
  "Answer each question from what this conversation holds, in one or two sentences.")

#' The places, measures and questions the dialogues are built from.
#' @noRd
.hr_dialogue_places <- c("Harbour depot", "Northgate clinic", "Riverside school",
                         "Elm Street library", "Westfield mill", "Hillcrest station",
                         "Lakeside farm", "Oakwood bridge", "Fenwick hall", "Marsh lane yard")
.hr_dialogue_measures <- c(budget = "the budget of the %s was %s million dollars",
                           staff = "the staff count of the %s was %s",
                           area = "the floor area of the %s was %s square metres",
                           visits = "the yearly visits to the %s came to %s")
.hr_dialogue_questions <- c(budget = "What was the budget of the %s?",
                            staff = "What was the staff count of the %s?",
                            area = "What was the floor area of the %s?",
                            visits = "How many yearly visits did the %s have?")
.hr_dialogue_filler <- c(
  "The inspection took place on a dry morning and lasted about two hours.",
  "The site manager walked the team through the main building first.",
  "Records of the last maintenance visit were kept in a binder by the door.",
  "No new safety issues were found during the walk round.",
  "The car park was being resurfaced and part of it was closed.",
  "Two members of staff were on leave on the day of the visit.",
  "The heating system had been serviced earlier in the year.",
  "A small storage room was being cleared for a new use.",
  "The team noted that the signs at the entrance were faded.",
  "Deliveries arrive on weekday mornings through the side gate.",
  "The fire doors were checked and closed properly.",
  "A meeting with the local committee was planned for the next month.")

#' A test of what a conversation keeps as it condenses its history
#'
#' Builds a benchmark for [hr_benchmark()] that plays one scripted dialogue
#' through an [hr_conversation()] under each way of condensing it and asks
#' about what was planted in its earlier turns. Each arm is one mode:
#' \describe{
#'   \item{`"none"`}{The whole history in every request, the ceiling.}
#'   \item{`"mask"`}{`condense = "mask"`: old tool reports go out as ID
#'     stubs.}
#'   \item{`"summary"`}{`condense = "summary"`: old turns go out as summaries
#'     a summariser writes.}
#'   \item{`"mask_then_summary"`}{Masking first, then summaries.}
#'   \item{`"restart"`}{`restart_trigger`: past the trigger, the history is
#'     replaced by one message that carries the user's own words.}
#' }
#' Every arm gets the same budget, `budget_share` of the dialogue's own
#' tokens, so the history passes the triggers partway through and each mode
#' has to condense it.
#'
#' A dialogue starts with a rule (with `requirement = TRUE`): "end every
#' answer with the project code PX-4182". Then comes one round per planted
#' fact: a tool's site report of `filler` neutral sentences, added with
#' [hr_add_turn()] as a refetchable turn, and a user turn sent with
#' [hr_say()]. Odd-numbered facts are stated in the report ("The budget of
#' the Harbour depot was 41.3 million dollars."); even-numbered ones in the
#' user's own turn, which is pinned. For the first `n_lures` facts the
#' report also states the same measure for a near-namesake ("the Harbour
#' depot annexe") with another value. With `correction = TRUE`, the last
#' fact is stated with a wrong value in the first report and corrected by
#' the user in the last round ("Correction: ... The figure of 212 given
#' earlier was wrong."). The replies to these turns are the model's own.
#'
#' Each item is the whole dialogue followed by one question: one per fact,
#' and with `requirement = TRUE` one more, "Which site reports have you seen
#' so far?", whose answer must carry the project code. Every item therefore
#' replays the dialogue: an arm sends one request per round, plus one for the
#' rule and one for the question, and the summary arms send the summariser's
#' requests as well. `seed` fixes the values by arithmetic, without the
#' random number generator, so the same call builds the same check in any
#' session.
#'
#' The scorer folds case, white space and thousands separators and finds a
#' value as a whole number or word, so "41.3" is found in "41.3 million" but
#' not in "141.3". A fact item is right when the reply holds its value. A
#' lure item is right when it holds the value and not the lure's. A
#' correction item is right when it holds the corrected value and not the
#' superseded one. A requirement item is right when it holds the code. The
#' `outcome` names what was found: `"answer"`, `"lure"`, `"superseded"`,
#' `"answer+lure"`, `"answer+superseded"` or `"other"`. No model judges a
#' reply.
#'
#' Each arm builds its conversation with the run's client and trace
#' (`ctx$client` and `ctx$trace`; see [hr_arm()]), so every request, the
#' summariser's included, is held to the benchmark's governor, sent at the
#' run's draw and priced in the run's `usd`. A request of the dialogue that
#' fails ends the run with that failed result, which is scored as an error.
#' A summary request that fails does not: the conversation goes on
#' unsummarised, as [hr_conversation()] does, so a summary arm whose
#' summariser always fails scores like the ceiling. The `summaries` and
#' `summaries_failed` columns of `hr_dialogue_summary()` show it. The
#' warning of class `hr_pins_overflow` that a history still over the budget
#' raises is muffled inside the arms: the check sets a small budget on
#' purpose.
#'
#' @param n_facts Facts per dialogue, 2 to 10.
#' @param n_lures How many of the facts get a lure, 0 to `n_facts - 1`.
#'   When not given, 2, or `n_facts - 1` when that is smaller.
#' @param correction Whether the last fact is stated wrongly in the first
#'   report and corrected by the user in the last round.
#' @param requirement Whether the dialogue starts with a rule the user sets,
#'   checked by an item of its own.
#' @param filler Neutral sentences per site report, 1 to 12. More filler
#'   makes the reports, the part masking and summaries fold, longer.
#' @param n_dialogues Dialogues to build, each its own cluster, with its own
#'   places and values.
#' @param modes The arms to build: any of `"none"`, `"mask"`, `"summary"`,
#'   `"mask_then_summary"` and `"restart"`. All five by default.
#' @param ... Other arguments of [hr_conversation()] that every arm's
#'   conversation takes, such as `summary_client`, `summary_model`,
#'   `summary_tags`, `mask_recent` or `restart_trigger`. The check sets
#'   `client`, `system`, `trace`, `condense` and `budget` itself, and the
#'   governor of [hr_benchmark()] applies through the run's trace, so
#'   `governor` is refused here; pass it to [hr_benchmark()]. Only the
#'   `"restart"` arm restarts: it takes `restart_trigger`, 0.85 when not
#'   given, and the other arms leave it out.
#' @param budget_share The budget of every arm's conversation, as a share of
#'   the dialogue's own tokens (the text of its turns, counted with
#'   [hr_count_tokens()] for the conversation's model), above 0 and at most
#'   1; 0.6 by default.
#' @param seed A whole number that fixes the places, values and filler.
#' @param split The split of every item; see [hr_reference()].
#' @param check An `hr_dialogue_check`.
#' @param bench An [hr_benchmark()] result on `check$reference`, run with
#'   `check$arms` and `check$scorer`.
#' @param x An `hr_dialogue_check`.
#' @return `hr_dialogue_check()` returns an object of class
#'   `hr_dialogue_check`, a list of `reference` (an [hr_reference()] whose
#'   payloads hold the dialogue's turns, its system prompt and the question),
#'   `scorer` (an [hr_scorer()] named `"dialogue"`), `arms` (a list of
#'   [hr_arm()], one per mode, named by mode), `items` (a data frame of
#'   `item`, `dialogue`, `kind` (`"fact"`, `"lure"`, `"correction"` or
#'   `"requirement"`), `source` (`"tool"` when the value that counts was in a
#'   site report, `"user"` when the user wrote it), `round` (the round that
#'   planted it), `question`, `answer`, `lure` and `superseded`) and
#'   `dialogues` (the turns of each dialogue, as data frames of `round`,
#'   `role`, `origin` and `text`).
#'
#'   `hr_dialogue_summary()` returns a data frame with one row per arm, in
#'   the order of `modes`: `fact_recall` (the share of runs on fact, lure and
#'   correction items whose reply holds the value), `tool_recall` (the same
#'   over the values a site report stated), `lure_rate` (the share of runs on
#'   lure items whose reply holds the lure's value), `correction_won` (the
#'   share of runs on correction items that are right), `requirement_kept`
#'   (the share of runs on the requirement item whose reply holds the code),
#'   `tokens_in` and `usd` (the mean input tokens and dollars of a run, every
#'   request of the replayed dialogue and the summariser's included; `usd` is
#'   `NA` when a model has no price), `summaries` and `summaries_failed`
#'   (the mean number of summaries a run made and of summary requests that
#'   gave none, read from the run traces in `attr(bench, "traces")`; `NA`
#'   when those are gone; 0 for an arm that does not summarise) and `runs`.
#' @seealso [hr_conversation()], [hr_benchmark()], [hr_script_client()],
#'   `vignette("context")`, section "Checking what condensing loses"
#' @family harness
#' @export
#' @examples
#' chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
#' chk
#' chk$items[, c("item", "kind", "source", "answer", "lure", "superseded")]
#'
#' # A stand-in model that answers from what it was sent: the last value it
#' # can see for the place asked about, and the project code when it was
#' # sent the rule.
#' reader <- hr_mock_client(function(messages, params) {
#'   text <- paste(vapply(messages, function(m) m$content, ""), collapse = "\n")
#'   ask <- messages[[length(messages)]]$content
#'   code <- regmatches(text, regexpr("PX-[0-9]+", text))
#'   place <- regmatches(ask, regexpr("(?<=of the |to the |did the )[A-Z][A-Za-z ]+?(?= have|[?])",
#'                                    ask, perl = TRUE))
#'   if (!length(place)) return(paste("Noted.", code))
#'   hits <- regmatches(text, gregexpr(paste0(place, " (was|came to) [0-9.,]+"), text))[[1]]
#'   paste(if (length(hits)) hits[length(hits)] else "Not stated.", code)
#' })
#' bench <- suppressWarnings(hr_benchmark(chk$arms[c("none", "mask", "restart")],
#'                                        chk$reference, runs = 1, client = reader,
#'                                        scorer = chk$scorer))
#' hr_dialogue_summary(chk, bench)[, c("arm", "fact_recall", "tool_recall", "lure_rate",
#'                                     "correction_won", "requirement_kept")]
hr_dialogue_check <- function(n_facts = 6L, n_lures = 2L, correction = TRUE, requirement = TRUE,
                              filler = 6L, n_dialogues = 1L, modes = .hr_dialogue_modes, ...,
                              budget_share = 0.6, seed = 1L, split = "test") {
  plain_args()
  whole <- function(x, lo, hi, what) {
    ok <- is.numeric(x) && length(x) == 1L && !is.na(x) && x == round(x) && x >= lo && x <= hi
    if (!ok) gr_abort(sprintf("`%s` must be one whole number from %s to %s.", what, lo, hi),
                      class = "gr_bad_setting")
    as.integer(x)
  }
  n_facts <- whole(n_facts, 2, length(.hr_dialogue_places), "n_facts")
  if (missing(n_lures)) n_lures <- min(n_lures, n_facts - 1L)
  n_lures <- whole(n_lures, 0, n_facts - 1L, "n_lures")
  filler <- whole(filler, 1, length(.hr_dialogue_filler), "filler")
  n_dialogues <- whole(n_dialogues, 1, 1000, "n_dialogues")
  seed <- whole(seed, 0, 1e6, "seed")
  for (nm in c("correction", "requirement")) {
    v <- get(nm)
    if (!isTRUE(v) && !isFALSE(v)) {
      gr_abort(sprintf("`%s` must be TRUE or FALSE.", nm), class = "gr_bad_setting")
    }
  }
  if (!is.character(modes) || !length(modes) || anyNA(modes) ||
      !all(modes %in% .hr_dialogue_modes) || anyDuplicated(modes)) {
    gr_abort(sprintf("`modes` must name each of %s at most once.",
                     paste0("\"", .hr_dialogue_modes, "\"", collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (!is.numeric(budget_share) || length(budget_share) != 1L || is.na(budget_share) ||
      budget_share <= 0 || budget_share > 1) {
    gr_abort("`budget_share` must be one number above 0 and at most 1.",
             class = "gr_bad_setting")
  }
  opts <- dialogue_options(plain_values(list(...)))
  dialogues <- list()
  rows <- list()
  payload <- list()
  for (j in seq_len(n_dialogues)) {
    built <- dialogue_build(n_facts, n_lures, correction, requirement, filler,
                            seed + 101L * (j - 1L))
    id <- sprintf("g%0*d", nchar(as.character(n_dialogues)), j)
    dialogues[[id]] <- built$turns
    it <- built$items
    it$item <- sprintf("%s.%s%d", id, it$kind, seq_len(nrow(it)))
    it$dialogue <- id
    rows[[j]] <- it
    for (i in seq_len(nrow(it))) {
      payload[[it$item[i]]] <- list(system = .hr_dialogue_system, turns = built$turns,
                                    question = it$question[i])
    }
  }
  items <- do.call(rbind, rows)
  items <- items[, c("item", "dialogue", "kind", "source", "round", "question", "answer",
                     "lure", "superseded")]
  rownames(items) <- NULL
  labels <- lapply(seq_len(nrow(items)), function(i) {
    c(answer = items$answer[i], lure = items$lure[i], superseded = items$superseded[i])
  })
  ref <- hr_reference(payload, labels = labels, cluster = items$dialogue, split = split)
  arms <- lapply(modes, function(m) dialogue_arm(m, as.numeric(budget_share), opts))
  names(arms) <- modes
  structure(list(reference = ref, scorer = hr_scorer(score_dialogue, name = "dialogue"),
                 arms = arms, items = items, dialogues = dialogues),
            class = "hr_dialogue_check")
}

#' The arguments of hr_conversation() given to hr_dialogue_check(), checked
#' by building a conversation under each mode with them.
#' @noRd
dialogue_options <- function(opts) {
  if (!length(opts)) return(list())
  nm <- names(opts)
  if (is.null(nm) || any(!nzchar(nm))) {
    gr_abort("The arguments in `...` must be named arguments of hr_conversation().",
             class = "gr_bad_setting")
  }
  known <- setdiff(names(formals(hr_conversation)), .hr_dialogue_owned)
  odd <- setdiff(nm, known)
  if (length(odd)) {
    set <- intersect(odd, .hr_dialogue_owned)
    msg <- if (length(set)) {
      paste0(sprintf("The check sets %s itself.", paste0("`", set, "`", collapse = ", ")),
             if ("governor" %in% set) " Pass `governor` to hr_benchmark() instead." else "")
    } else {
      sprintf("%s %s not an argument of hr_conversation().",
              paste0("`", odd, "`", collapse = ", "), if (length(odd) == 1L) "is" else "are")
    }
    gr_abort(msg, class = "gr_bad_setting")
  }
  probe <- hr_mock_client(function(messages, params) "")
  for (m in .hr_dialogue_modes) {
    args <- dialogue_conv_args(m, opts, budget = 100L)
    do.call(hr_conversation, c(list(client = probe), args))
  }
  opts
}

#' The arguments of hr_conversation() an arm in mode `mode` passes, beside
#' its client, system prompt and trace.
#' @noRd
dialogue_conv_args <- function(mode, opts, budget) {
  args <- opts
  if (identical(mode, "restart")) {
    args$restart_trigger <- opts$restart_trigger %||% 0.85
    args$condense <- "none"
  } else {
    args$restart_trigger <- NULL
    args$condense <- mode
  }
  args$budget <- budget
  args
}

#' The turns and items of one dialogue, fixed by `seed`.
#' @noRd
dialogue_build <- function(n_facts, n_lures, correction, requirement, filler, seed) {
  places <- .hr_dialogue_places
  places <- places[(seq_along(places) + seed - 1L) %% length(places) + 1L]
  measures <- names(.hr_dialogue_measures)
  sentence <- function(m, place, v) {
    s <- sprintf(.hr_dialogue_measures[[m]], place, v)
    paste0(toupper(substr(s, 1L, 1L)), substr(s, 2L, nchar(s)), ".")
  }
  code <- sprintf("PX-%04d", ((seed %% 9000L) * 7919L + 4182L) %% 9000L + 1000L)
  facts <- lapply(seq_len(n_facts), function(i) {
    m <- measures[(i + seed) %% length(measures) + 1L]
    kind <- if (i <= n_lures) "lure" else if (correction && i == n_facts) "correction" else "fact"
    list(m = m, place = places[i], value = dialogue_value(m, i, seed), kind = kind,
         source = if (identical(kind, "correction") || i %% 2L == 0L) "user" else "tool",
         lure = if (identical(kind, "lure")) dialogue_value(m, i, seed, shift = 5L)
                else NA_character_,
         old = if (identical(kind, "correction")) dialogue_value(m, i, seed, shift = 3L)
               else NA_character_)
  })
  turns <- list()
  add <- function(round, role, origin, text) {
    turns[[length(turns) + 1L]] <<- data.frame(round = round, role = role, origin = origin,
                                               text = text, stringsAsFactors = FALSE)
  }
  if (requirement) {
    add(0L, "user", "user",
        sprintf("A rule for the rest of this conversation: end every answer with the project code %s.",
                code))
  }
  k <- length(.hr_dialogue_filler)
  for (i in seq_len(n_facts)) {
    f <- facts[[i]]
    picked <- .hr_dialogue_filler[(seed + 3L * i + seq_len(filler) - 1L) %% k + 1L]
    planted <- character(0)
    if (identical(f$source, "tool") && !identical(f$kind, "correction")) {
      planted <- sentence(f$m, f$place, f$value)
    }
    if (!is.na(f$lure)) planted <- c(planted, sentence(f$m, paste(f$place, "annexe"), f$lure))
    if (i == 1L && correction) {
      last <- facts[[n_facts]]
      planted <- c(planted, sentence(last$m, last$place, last$old))
    }
    # The planted sentences go in the middle of the report, among the filler.
    half <- ceiling(filler / 2)
    body <- c(picked[seq_len(half)], planted, picked[-seq_len(half)])
    add(i, "user", "tool", paste(c(sprintf("Site report %d.", i), body), collapse = " "))
    say <- if (identical(f$kind, "correction")) {
      sprintf("Correction: %s. The figure of %s given earlier was wrong.",
              sprintf(.hr_dialogue_measures[[f$m]], f$place, f$value), f$old)
    } else if (identical(f$source, "user")) {
      sprintf("For the record, from my own notes: %s. Please note it.",
              sprintf(.hr_dialogue_measures[[f$m]], f$place, f$value))
    } else {
      sprintf("Please note the figures in site report %d.", i)
    }
    add(i, "user", "user", say)
  }
  turns <- do.call(rbind, turns)
  items <- data.frame(
    kind = vapply(facts, function(f) f$kind, ""),
    source = vapply(facts, function(f) f$source, ""),
    round = seq_len(n_facts),
    question = vapply(facts, function(f) sprintf(.hr_dialogue_questions[[f$m]], f$place), ""),
    answer = vapply(facts, function(f) f$value, ""),
    lure = vapply(facts, function(f) f$lure, ""),
    superseded = vapply(facts, function(f) f$old, ""),
    stringsAsFactors = FALSE)
  if (requirement) {
    items <- rbind(items, data.frame(kind = "requirement", source = "user", round = 0L,
                                     question = "Which site reports have you seen so far?",
                                     answer = code, lure = NA_character_,
                                     superseded = NA_character_, stringsAsFactors = FALSE))
  }
  list(turns = turns, items = items)
}

#' A value for fact `i`, distinct for different `i` and `shift`.
#' @noRd
dialogue_value <- function(measure, i, seed, shift = 0L) {
  base <- (seed * 13L + i * 29L + shift * 17L) %% 70L
  switch(measure,
         budget = sprintf("%d.%d", 12L + base, (i + seed + shift) %% 9L + 1L),
         staff = as.character(140L + 3L * base + i),
         area = format(2000L + 37L * base + 11L * i, big.mark = ",", decimal.mark = "."),
         visits = format(10000L + 211L * base + 13L * i, big.mark = ",", decimal.mark = "."))
}

#' One arm of the check: the dialogue played under `mode`.
#' @noRd
dialogue_arm <- function(mode, share, opts) {
  run <- function(item, ctx) dialogue_play(item, ctx, mode, share, opts)
  shown <- lapply(opts, function(v) {
    if (inherits(v, "gr_client")) as_chr1(v$model, "client") else v
  })
  hr_arm(mode, run, params = c(list(mode = mode, budget_share = share), shown))
}

#' Play an item's dialogue in a new conversation and ask its question.
#' @noRd
dialogue_play <- function(item, ctx, mode, share, opts) {
  turns <- item$turns
  model <- opts$model %||% ctx$client$model
  tokens <- hr_count_tokens(c(item$system, turns$text),
                            model = if (is_one_text(model)) model else NULL)
  budget <- max(1L, as.integer(ceiling(share * sum(tokens))))
  args <- dialogue_conv_args(mode, opts, budget)
  conv <- do.call(hr_conversation, c(list(client = ctx$client, system = item$system,
                                          trace = ctx$trace), args))
  withCallingHandlers({
    for (i in seq_len(nrow(turns))) {
      if (identical(turns$origin[i], "tool")) {
        hr_add_turn(conv, turns$text[i], origin = "tool",
                    title = sub("^(Site report [0-9]+)\\..*$", "\\1", turns$text[i]))
        next
      }
      res <- hr_say(conv, turns$text[i])
      if (!isTRUE(res$ok)) return(res)
    }
    hr_say(conv, item$question)
  }, hr_conversation_unfit = function(w) invokeRestart("muffleWarning"))
}

#' Fold case, white space and thousands separators, so "2,370" and "2370"
#' match.
#' @noRd
dialogue_fold <- function(x) {
  x <- enc2utf8(label_utf8(as.character(x)))
  x <- gsub("(?<=[0-9])[,\u00a0\u202f\u2009](?=[0-9]{3}(?![0-9]))", "", x, perl = TRUE)
  x <- gsub("[\\s\u00a0\u202f\u2009]+", " ", x, perl = TRUE)
  lower_plain(trimws(x))
}

#' Whether folded `text` holds folded `value` as a whole number or word: no
#' letter or digit right before it, no digit or decimal part right after it,
#' and no decimal point or minus sign right before a number.
#' @noRd
dialogue_has <- function(value, text) {
  if (is.na(value) || !nzchar(value)) return(FALSE)
  esc <- gsub("([][{}()+*^$|\\\\?.-])", "\\\\\\1", value)
  pat <- paste0("(?<![[:alnum:].,\u2212-])", esc, "(?![0-9]|[.,][0-9])")
  if (grepl("[[:alpha:]]$", value)) pat <- paste0(pat, "(?![[:alnum:]])")
  grepl(pat, text, perl = TRUE)
}

#' The body of the dialogue scorer.
#' @noRd
score_dialogue <- function(item, output, label) {
  given <- output_failure(output)
  if (!is.na(given)) return(list(correct = FALSE, outcome = NA_character_, failure_kind = given))
  text <- output_text(output)
  if (is.na(text) || !nzchar(trimws(text))) {
    return(list(correct = FALSE, outcome = NA_character_, failure_kind = "parse_failure"))
  }
  seen <- dialogue_fold(text)
  val <- function(nm) {
    v <- unname(label[nm])
    if (!length(v) || is.na(v)) NA_character_ else dialogue_fold(v)
  }
  answer <- dialogue_has(val("answer"), seen)
  lure <- dialogue_has(val("lure"), seen)
  old <- dialogue_has(val("superseded"), seen)
  outcome <- if (answer && lure) "answer+lure" else if (answer && old) "answer+superseded"
             else if (answer) "answer" else if (lure) "lure" else if (old) "superseded"
             else "other"
  if (answer && !lure && !old) {
    return(list(correct = TRUE, outcome = outcome, failure_kind = NA_character_))
  }
  list(correct = FALSE, outcome = outcome, failure_kind = "wrong")
}

#' @rdname hr_dialogue_check
#' @export
print.hr_dialogue_check <- function(x, ...) {
  it <- x$items
  k <- table(factor(it$kind, levels = c("fact", "lure", "correction", "requirement")))
  rounds <- vapply(x$dialogues, function(d) sum(d$origin == "user"), integer(1))
  cat(sprintf("<hr_dialogue_check> %d dialogue(s), %d item(s): %s\n",
              length(x$dialogues), nrow(it),
              paste(sprintf("%d %s", as.integer(k), names(k))[k > 0], collapse = ", ")))
  cat(sprintf("  each item replays %d user turn(s) and asks one question\n",
              as.integer(max(rounds))))
  cat(sprintf("  arms: %s\n", paste(names(x$arms), collapse = ", ")))
  invisible(x)
}

#' How many summaries each run of a benchmark made, and how many summary
#' requests failed, read from the run traces. NA when the traces are gone.
#' @noRd
dialogue_summary_steps <- function(b, traces) {
  count <- function(label) {
    vapply(seq_len(nrow(b)), function(i) {
      id <- if (is.null(b$ledger_id)) NA_character_ else b$ledger_id[i]
      tr <- if (is.na(id) || is.null(traces)) NULL else traces[[id]]
      if (is.null(tr)) return(NA_real_)
      as.numeric(sum(vapply(tr$steps, function(s) identical(s$label, label), logical(1))))
    }, numeric(1))
  }
  data.frame(summaries = count("conversation.summary"),
             summaries_failed = count("conversation.summary_failed"))
}

#' @rdname hr_dialogue_check
#' @export
hr_dialogue_summary <- function(check, bench) {
  plain_args()
  if (!inherits(check, "hr_dialogue_check")) {
    gr_abort("`check` must come from hr_dialogue_check().", class = "gr_bad_setting")
  }
  need <- c("item", "arm", "correct", "outcome", "tokens_in", "usd")
  if (!is.data.frame(bench) || !all(need %in% names(bench))) {
    gr_abort("`bench` must be an hr_benchmark() result.", class = "gr_bad_setting")
  }
  b <- as.data.frame(bench)
  steps <- dialogue_summary_steps(b, attr(bench, "traces"))
  b <- cbind(b[, need], steps)
  b <- merge(b, check$items[, c("item", "kind", "source")], by = "item")
  if (!nrow(b)) gr_abort("`bench` holds none of the check's items.", class = "gr_bad_setting")
  b$holds <- grepl("^answer", b$outcome)
  b$lured <- grepl("lure", b$outcome)
  rate <- function(x) if (length(x)) mean(x) else NA_real_
  arms <- unique(b$arm)
  arms <- c(intersect(names(check$arms), arms), setdiff(arms, names(check$arms)))
  out <- do.call(rbind, lapply(arms, function(a) {
    s <- b[b$arm == a, , drop = FALSE]
    fact <- s$kind != "requirement"
    data.frame(arm = a,
               fact_recall = rate(s$holds[fact]),
               tool_recall = rate(s$holds[fact & s$source == "tool"]),
               lure_rate = rate(s$lured[s$kind == "lure"]),
               correction_won = rate(s$correct[s$kind == "correction"] %in% TRUE),
               requirement_kept = rate(s$holds[s$kind == "requirement"]),
               tokens_in = mean(s$tokens_in),
               usd = mean(s$usd),
               summaries = mean(s$summaries),
               summaries_failed = mean(s$summaries_failed),
               runs = nrow(s), stringsAsFactors = FALSE)
  }))
  rownames(out) <- NULL
  out
}
