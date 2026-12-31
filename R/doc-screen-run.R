# doc-screen-run.R: decide which documents count, one call each, before
# reading any of them properly.
#
# WHY THIS FILE EXISTS
# Screening is the step a review cannot skip and cannot afford to do the
# expensive way. Two hundred candidate papers extracted in full is two hundred
# times twenty calls; screened, it is two hundred calls, and most of them end the
# document's involvement.
#
# Three things make this a separate stage rather than a cheap `gr_extract()`:
#
#   * EVERY DOCUMENT GETS A DECISION. There is no retrieval step, no relevance
#     prefilter, nothing that can quietly drop a source before a decision is
#     recorded. A document that could not be read is `status = "failed"` with no
#     decision. That is a job for a person, not a silent omission. A review
#     whose denominator is unknown is not a review.
#
#   * "UNCLEAR" IS AN ANSWER. Forcing a binary decision out of an excerpt that
#     does not settle the question is how automated screening loses studies. The
#     model is told to say so, and those go to a human. Every published
#     evaluation of LLM screening says the same thing: good at the easy calls,
#     not yet trustworthy alone on the hard ones.
#
#   * THE REASON IS RECORDED. An exclusion without a stated criterion cannot be
#     checked, appealed, or reported, and every reporting standard asks for the
#     count excluded at each criterion.

#' @noRd
read_screen <- function(chunks, question, client, spec, trace) {
  include <- as.character(spec[["include"]] %||% character(0))
  exclude <- as.character(spec[["exclude"]] %||% character(0))
  if (!length(include) && !length(exclude)) {
    gr_abort(paste0("The 'screen' reader needs `include` and/or `exclude` criteria. Build them ",
                    "with gr_protocol(), or use gr_screen(), which does this for you."),
             class = "gr_no_criteria")
  }
  d <- chunks$chunks
  # Nothing to show the model is not a judgement on an excerpt, so not
  # "unclear": the document fails and is outstanding, as an unreadable one is.
  if (!NROW(d)) {
    gr_abort("There is nothing to screen: the document has no chunks.",
             class = "gr_empty_chunks")
  }
  per_criterion <- identical(as_chr1(spec[["criteria_schema"]], "decision"), "per_criterion")
  listing <- criteria_prompt(include, exclude)
  if (per_criterion) listing <- paste0(listing, "\n\n", .gr_per_criterion_instruction)
  schema <- if (per_criterion) screen_schema_per_criterion(include, exclude) else .gr_screen_schema
  # "never": the message list below carries the question once.
  overhead <- prompt_overhead(paste(question, listing), .gr_prompts$screen_system, "never")
  bud <- hr_budget(spec$model, reserve_output = spec$max_answer_tokens, overhead = overhead)
  cap <- min(bud$input, as_int1(spec[["screen_tokens"]], bud$input))

  # A CONTIGUOUS opening, not the chunks that happen to fit. What a screener
  # reads is the front of the paper (title, abstract, opening), and a decision
  # made from paragraphs 1, 2 and 47 is not that, however well it fits.
  fit <- fit_chunks(d, cap, prefix = TRUE)
  sub <- d[fit$idx, , drop = FALSE]
  if (!length(fit$idx)) {
    # The first chunk alone is over the cap: a structural chunk of title,
    # abstract and introduction runs to 900 tokens, and screen_tokens of "a few
    # hundred" is what the docs suggest. What was asked for is the opening, so
    # the first chunk is cut down to the cap and that is screened. Returning
    # "unclear" instead made no call at all, and a whole corpus came back as
    # model deferrals on openings nobody had read.
    sub <- screen_opening(d[1, , drop = FALSE], cap)
    if (!is.null(sub) && !identical(sub$text[1], d$text[1])) {
      trace_truncation(trace, "screen.opening", d$text[1], sub$text[1], limit = cap,
                       chunk_id = d$chunk_id[1])
    }
    if (is.null(sub)) {
      given <- as_int1(spec[["screen_tokens"]], NA_integer_)
      gr_abort(if (!is.na(given) && given <= bud$input) {
        sprintf(paste0("`screen_tokens = %d` leaves no room to show the model any of the ",
                       "document once the chunk's heading is counted. Raise it."), given)
      } else {
        paste0("The question and criteria leave no room in the model's context for any of ",
               "the document.")
      }, class = "gr_bad_setting")
    }
  }
  truncated <- nrow(sub) < nrow(d) || !identical(sub$text[1], d$text[1])
  # The chunks' own token counts, not `fit$tokens`. That one measures the
  # RENDERED prompt, which carries a "[chunk N]" header per chunk, so a document
  # that was read whole reported seeing more tokens than it contains. A table
  # saying 26 of 19 is worse than one saying nothing.
  seen_tokens <- as.integer(sum(sub$tokens))

  # Checked by the governor, as every request is. A request a limit stopped was
  # not sent, so it is not a failed call; gr_read() names the limit.
  messages <- list(
    list(role = "system", content = .gr_prompts$screen_system),
    list(role = "user", content = paste0("Review question: ", question)),
    list(role = "user", content = listing),
    list(role = "user", content = paste0(
      "<excerpt>\n", render_chunks(sub), "\n</excerpt>",
      if (truncated) paste0("\n\n(This is the opening ", seen_tokens, " of about ",
                            sum(d$tokens), " tokens. If the excerpt does not settle the ",
                            "decision, answer 'unclear'.)") else ""))
  )
  # One request, or under `samples` above 1, that many draws of it (each its
  # own draw_index, so a cache keeps them apart). At one sample the request
  # is the one screening always sent.
  n_samples <- max(1L, as_int1(spec[["samples"]], 1L))
  # An index given to a call overrides the one hr_benchmark() puts on each
  # run's trace, so draws 1 to n alone sent every run of a benchmark the same
  # requests: a cache answered run 2 with run 1's replies. Run r sends draws
  # (r - 1) * n + 1 to r * n; outside a benchmark (no index), 1 to n.
  run <- if (inherits(trace, "gr_trace")) {
    as_int1(get0("draw_index", envir = trace, inherits = FALSE), 0L)
  } else 0L
  if (is.na(run) || run < 1L) run <- 0L
  first_draw <- if (run > 0L) (run - 1L) * n_samples else 0L
  # A second look at a record sends draws of its own, clear of the first's.
  first_draw <- first_draw + as_int1(spec[["draw_offset"]], 0L)
  ask <- function(k) gr_call_json(client, messages, schema = schema, schema_name = "screening",
                                  model = spec$model, max_output = spec$max_answer_tokens,
                                  temperature = spec$temperature, trace = trace,
                                  label = "screen.decide", effort = spec$effort,
                                  draw_index = k)
  # What one reply decides, held to the protocol.
  judge <- function(out) {
    capped <- is_refused(out$result)

    v <- if (isTRUE(out$ok)) out$value else list()
    failed <- !isTRUE(out$ok) && !capped
    # No reply that could be read, no decision: NA, not "unclear". "Unclear" is a
    # judgement the model made about an excerpt it read, and gr_flow() and
    # gr_calibrate() count it as one. A provider outage recorded that way showed
    # every document as a model deferral and none as unread.
    # json_field(): `$` partial-matches, so a reply carrying `decisions` satisfied
    # a read of `decision` and a real "include" was recorded from a key the schema
    # never defined.
    decision <- if (isTRUE(out$ok)) screen_decision(json_field(v, "decision")) else NA_character_
    # Held to the protocol. The criterion used to be recorded as whatever the
    # model wrote, so an adult trial excluded as "Conducted outside Europe"
    # (a criterion no protocol listed) left the review with nothing to say it
    # happened, and the flow diagram gained a category nobody fixed in advance.
    # An exclusion has to name one of the protocol's criteria; one that names
    # another, or none, goes to a person as "unclear".
    crit <- screen_criterion(decision, as_chr1(json_text(v, "criterion"), NA_character_),
                             include, exclude)
    reason <- as_chr1(json_text(v, "reason"), NA_character_)
    if (crit$downgraded) reason <- downgrade_reason(crit$criterion, reason)
    decision <- crit$decision
    # criteria_schema = "per_criterion": each criterion's status, and an
    # exclusion only where one of them shows it.
    status <- NULL
    if (per_criterion && isTRUE(out$ok)) {
      status <- criteria_statuses(json_field(v, "criteria", scalar = FALSE), include, exclude)
      if (identical(decision, "exclude") && !status_excludes(status, include, exclude)) {
        decision <- "unclear"
        reason <- per_criterion_reason(status, reason)
      }
    }
    # Said in the notes, where partial_reasons() and gr_read_many() look. A reply
    # that arrived but was not the JSON asked for has no transport error of its own.
    error <- if (!failed) NA_character_ else {
      res <- out$result
      if (!is.null(res) && !isTRUE(res$ok)) as_chr1(res$error, "the request failed")
      else paste0("the reply was not the JSON object the screening schema asks for",
                  if (length(out$problem)) sprintf(" (%s)", out$problem) else "")
    }
    quote <- as_chr1(json_text(v, "quote"), "")
    list(ok = isTRUE(out$ok), capped = capped, failed = failed, decision = decision,
         reason = reason, criterion = crit$criterion, valid = crit$valid, error = error,
         quote = quote, status = status)
  }
  j <- if (n_samples == 1L) judge(ask(0L)) else
    combine_draws(lapply(first_draw + seq_len(n_samples), function(k) judge(ask(k))),
                  as_chr1(spec[["sample_rule"]], "include_if_any"),
                  as_int1(spec[["sample_k"]], 1L))
  capped <- j$capped; failed <- j$failed; decision <- j$decision; reason <- j$reason
  # Triggers for effort_mode = "escalate"; recorded only under it.
  if (identical(decision, "unclear")) hr_effort_event(trace, "unclear")
  drawn <- strsplit(as_chr1(j[["draws", exact = TRUE]]$sample_decisions, ""), ", ",
                    fixed = TRUE)[[1]]
  if (length(unique(setdiff(drawn, "none"))) > 1L) hr_effort_event(trace, "disagreement")
  error <- j$error; quote <- j$quote; status <- j$status
  crit <- list(criterion = j$criterion, valid = j$valid)
  # Checked against the document's words, not a model's. A segmenter that puts
  # model-written text into `text` (a contextual header, propositions it
  # rewrote) keeps the original in `source_text`; NA, or no such column, means
  # `text` is itself the source. A quote copied out of a header would otherwise
  # verify as a sentence of the paper.
  said <- sub$text
  if ("source_text" %in% names(sub)) {
    orig <- as.character(sub[["source_text"]])
    said <- ifelse(is.na(orig), said, orig)
  }
  ev <- if (nzchar(trimws(quote))) screen_evidence(quote, sub, said) else NULL

  new_answer(if (is.na(decision)) "" else decision, "screen", question,
             if (is.null(ev)) integer(0) else ev$chunk_id[!is.na(ev$chunk_id)],
             trace, chunks_sent = if (capped) integer(0) else sub$chunk_id, evidence = ev,
             # A failed call is partial. "unclear" is NOT: it is a correct answer
             # meaning a person has to look, and marking it partial would put a
             # right answer and a broken one in the same bucket. Nor is
             # truncation, which is recorded in its own columns because
             # title-and-abstract screening is a method, not a defect.
             partial = !isTRUE(j$ok),
             notes = c(list(decision = decision,
                            reason = reason,
                            criterion = crit$criterion,
                            criterion_valid = crit$valid,
                            seen_tokens = seen_tokens,
                            document_tokens = as.integer(sum(d$tokens)),
                            truncated = truncated,
                            failed_call = failed, error = error),
                       if (!is.null(status)) list(criteria_status = status),
                       j$draws))
}

#' One decision from several screening draws, under `samples` above 1.
#'
#' `rule = "include_if_any"`: include when any draw that was read included;
#' exclude only when every draw was read and excluded; otherwise unclear, for
#' a person. A document one draw would include is never lost to the others.
#' `rule = "k_of_n"`: include when at least `k` draws included; exclude only
#' when every draw was read and excluded; otherwise unclear. At `k = 1` it
#' decides as include_if_any does.
#' `rule = "majority"`: the decision more than half of all the draws sent
#' gave, a draw not read counting toward the total and toward no decision;
#' otherwise unclear, for a person. So one readable exclusion among draws
#' that failed is never an exclusion. The reason, criterion and quote are
#' those of the first draw that gave the decision kept; an unclear made from
#' a split says so. With no draw read, the first draw is returned as it is
#' (failed, or stopped at a limit). `draws` holds what the notes and the
#' table record: the draws' decisions, the rule, `k` under k_of_n, and the
#' share of draws read that included.
#' @noRd
combine_draws <- function(js, rule = "include_if_any", k = 1L) {
  read <- Filter(function(j) isTRUE(j$ok), js)
  dec <- vapply(read, function(j) as_chr1(j$decision, NA_character_), character(1))
  draws <- list(samples = length(js), sample_rule = rule,
                sample_decisions = paste(vapply(js, function(j)
                  if (isTRUE(j$ok)) as_chr1(j$decision, "none") else "none", character(1)),
                  collapse = ", "),
                include_share = if (length(dec)) mean(dec %in% "include") else NA_real_)
  if (identical(rule, "k_of_n")) draws$sample_k <- as.integer(k)
  if (!length(read)) return(c(js[[1]], list(draws = draws)))
  # The includes it takes to include: k under k_of_n, one under include_if_any.
  need <- if (identical(rule, "k_of_n")) k else 1L
  pick <- if (identical(rule, "majority")) {
    # A strict majority of every draw sent, not of the draws that happened to
    # be read: a draw not read is a vote for nothing, and it still counts in
    # the total, so one readable exclusion in three cannot exclude.
    tab <- table(factor(dec, levels = c("include", "exclude", "unclear")))
    top <- names(tab)[tab > length(js) / 2]
    if (length(top) == 1L) top else "unclear"
  } else if (sum(dec %in% "include") >= need) "include"
    else if (length(read) == length(js) && all(dec %in% "exclude")) "exclude"
    else "unclear"
  first <- read[dec %in% pick]
  out <- if (length(first)) first[[1]] else read[[1]]
  if (!length(first)) {
    out$decision <- "unclear"
    out$reason <- sprintf(paste0("The %d screening draws did not settle it (%s), so a person ",
                                 "should decide."), length(js), draws$sample_decisions)
    out$criterion <- NA_character_
    out$valid <- NA
  }
  out$capped <- FALSE
  out$failed <- FALSE
  out$error <- NA_character_
  c(out, list(draws = draws))
}

#' Decide which documents a review should read
#'
#' The stage before [gr_extract()]. It makes one model call per document and
#' records a decision and a reason for each, without dropping any document.
#'
#' @param sources As [gr_read_many()]: file paths, a directory, or raw text; or
#'   a [gr_records()].
#' @param max_total_calls,trace As [gr_read_many()]. Pass the same `trace` to
#'   [gr_extract()] and [gr_synthesise()] and it accumulates the whole review,
#'   while each stage keeps its own for its own cost and its own ceiling.
#' @param protocol A [gr_protocol()] carrying the criteria and the review
#'   question. Give this, or `include`/`exclude` directly.
#' @param question,include,exclude The review question and the criteria, if you
#'   are not passing a protocol. Each criterion is one statement a document
#'   either meets or does not.
#' @param recipe,client,store,on_error,max_total_usd,recursive,keep_answers As
#'   [gr_extract()]. The default recipe removes captions, and the reference
#'   list with all that follows it, before the model sees the text;
#'   `clean = "standard"` keeps them.
#' @param screen_tokens Cap what the model is shown, in tokens, counted from the
#'   start of the document. Leaving it unset shows as much as the model's context
#'   allows. Setting it to a few hundred gives title-and-abstract screening:
#'   cheaper, and closer to what a human screener sees at this stage. The opening is whole chunks while they fit; when the first chunk is
#'   longer than the cap on its own (a structural chunk of title, abstract and
#'   introduction can be), it is cut to the cap and that is what is screened. A
#'   cap too small to show any of the document at all fails the document, with
#'   an `error` naming `screen_tokens`. Either way the `truncated` and
#'   `seen_tokens` columns say what the model read.
#' @param criteria_schema What each screening reply holds. `"decision"` (the
#'   default) asks for a decision, a reason, the deciding criterion and a
#'   quote. `"per_criterion"` also asks, for every criterion,
#'   whether the excerpt shows it `"met"`, `"not_met"` or `"not_reported"`,
#'   and adds a `criteria_status` column to the table (`"criterion: status"`
#'   pairs, separated by `"; "`). An exclusion then needs an inclusion
#'   criterion `"not_met"` or an exclusion criterion `"met"`: a reply that
#'   excludes with none of either, as when a criterion is not reported and
#'   none is not met, is recorded as `"unclear"`, for a person to decide,
#'   with a reason that says so. It changes the request (the schema and the
#'   criteria message). Untested.
#' @param samples How many times each document's screening request is sent,
#'   from 1 to 20. At 1 (the default) it is sent once. Above 1 it
#'   is sent that many times, each a separate draw (a cache keeps each), and
#'   the draws are combined by `sample_rule`; the table gains
#'   `sample_decisions` (each draw's decision, `"none"` for one not read) and
#'   `include_share` (the share of draws read that included). It multiplies
#'   the screening requests by `samples`. In run r of [hr_benchmark()] the
#'   draws are numbered (r - 1) * samples + 1 to r * samples, so each run
#'   sends its own draws. Untested.
#' @param sample_rule How draws are combined when `samples` is above 1.
#'   `"include_if_any"` (the default) includes a document any draw included,
#'   excludes one only when every draw was read and excluded it, and sends
#'   the rest to a person as `"unclear"`, so a study one draw would keep is
#'   not lost to the others. `"majority"` takes the decision more than half of
#'   all the draws sent gave, where a draw that was not read counts toward the
#'   total and toward no decision, and sends the rest to a person as
#'   `"unclear"`: a tie, a three-way split, or too few draws read to make a
#'   majority. `"k_of_n"` includes a document when at least
#'   `sample_k` draws included it, excludes one only when every draw was read
#'   and excluded it, and sends the rest to a person as `"unclear"`. The
#'   reason, criterion and quote are the first draw's that gave the decision
#'   kept. Untested.
#' @param sample_k Under `sample_rule = "k_of_n"`, how many draws must include
#'   a document for it to be included: a whole number from 1 to `samples`.
#'   `k_of_n` needs it, and the other rules take none. At 1 it decides as
#'   `"include_if_any"` does; at `samples` a document is included only when
#'   every draw included it. Untested.
#' @param unclear What happens to a record left `"unclear"`. `"forward"` (the
#'   default) leaves it for a person. `"redraw"` asks twice more and takes the
#'   decision both draws gave. `"second_model"` asks `second_model` once and
#'   takes its decision. See "Settling unclear records without a person".
#' @param second_model Under `unclear = "second_model"`, a list with `model`,
#'   the model's id, and optionally `client`, an [hr_client()] for it (the
#'   screening's own client otherwise).
#' @param stop_rule `"advise"` (the default) screens every source; run
#'   [gr_stop_test()] yourself to see whether it could have stopped. `"act"`
#'   stops once that test holds. See "Stopping early".
#' @param stop_target,stop_alpha Under `stop_rule = "act"`, the `target`
#'   recall and the `alpha` of [gr_stop_test()].
#' @param screen_on `"documents"` (the default) screens the opening of each
#'   document. `"abstracts"` screens the titles and abstracts in a
#'   [gr_records()], before any full text is downloaded. See "Screening titles
#'   and abstracts".
#' @param concurrent How many documents may have a request in flight at once,
#'   from 1 (the default) to 32. See "Several requests at once".
#' @param ... Recipe overrides, as in [gr_extract()].
#'
#' @return An object of class `gr_screening`:
#'   \describe{
#'     \item{`table`}{One row per document: `document`, `document_id`,
#'       `decision`, `reason`, `criterion`, `criterion_valid`, `quote`,
#'       `verified`, `seen_tokens`, `document_tokens`, `truncated`, `status`,
#'       `duplicate_of`, `error`.}
#'     \item{`included`}{The distinct sources whose decision was `"include"`
#'       (the paths, not the display labels). Duplicates are left out; they are
#'       the same study, and `table` still has their rows. `gr_extract()` takes
#'       this, but prefer handing it the whole screening object: a character
#'       vector of paths cannot carry the search, so `gr_extract(screened)`
#'       keeps it and `gr_extract(screened$included)` does not.}
#'     \item{`forward`}{The distinct sources kept for full text: `"include"`
#'       and `"unclear"`. An unclear record is a deferral, not an exclusion,
#'       so this is the set a review should read next, and the one
#'       `gr_extract(screened)` reads. Before 0.9.0 that read `included`.}
#'     \item{`deferred`}{The distinct sources whose decision was
#'       `"unclear"`: the ones a person still has to decide, with
#'       [gr_resolve()].}
#'     \item{`sources`}{Every source, one per row of `table`, so that
#'       [gr_resolve()] can rebuild the sets above.}
#'     \item{`records`}{The [gr_records()] the run was made over, or `NULL`.}
#'     \item{`screen_on`}{Only under `screen_on = "abstracts"`, that value.
#'       `table` then also has `record_id`, `title` and `has_abstract`, and
#'       `included`, `forward` and `deferred` are record sets.}
#'     \item{`sampling`}{Only when `samples` is above 1: a list of `samples`,
#'       `sample_rule` and, under `"k_of_n"`, `sample_k`, the rule that turned
#'       the draws in `sample_decisions` into `decision`.}
#'     \item{`second_look`}{Only when `unclear` is not `"forward"`: a list of
#'       `how`, `model`, `tried`, `settled` and `table`, the second look's own
#'       table.}
#'     \item{`max_total_usd`}{Only when the total spending limit did not act:
#'       `Inf` when it was switched off, `NA` when the model has no price.}
#'     \item{`stopping`}{Only under `stop_rule = "act"`: a list of `target`,
#'       `alpha`, `stopped` and `not_screened`, how many sources were left.}
#'     \item{`summary`,`answers`,`trace`,`store`}{As [gr_extract()].}
#'   }
#'
#' @section Three decisions:
#' `decision` is `"include"`, `"exclude"` or `"unclear"`. `"unclear"` is the
#' answer when the excerpt does not settle the question, and it keeps an
#' uncertain call from being recorded as a confident one. Those documents are
#' for a person to look at.
#'
#' A document that could not be read at all gets `status = "failed"` and no
#' decision. It stays in the table as outstanding work, so the review's
#' denominator stays known. The
#' same goes for a document whose screening request failed, or whose reply was
#' not the JSON asked for: no model judged it, so it is not "unclear" either.
#' `error` says what happened, and with a `store` the next run screens it again.
#'
#' @section Screening titles and abstracts:
#' With `screen_on = "abstracts"`, `sources` is a [gr_records()] and each
#' distinct record is screened on the title and abstract in its export. No
#' file is read. Each row is named `"record <record_id>"`. A record with no
#' abstract is screened on its title, the model is told that the abstract is
#' missing, and `has_abstract` is `FALSE`. Duplicates are the ones
#' [gr_records()] found, so two works with the same title stay two.
#'
#' `included`, `forward` and `deferred` are then record sets, not texts, so
#' that [gr_extract()] can never take an abstract for a paper. Download the
#' full texts of `forward` and match them with
#' `gr_records(screened$forward, files = )`. The result goes to `gr_screen()`
#' for a full-text screening or to [gr_extract()], and its counts carry on
#' from this screening. How well a model screens on abstracts depends on the
#' review: check it with [gr_calibrate()].
#'
#' @section Several requests at once:
#' Screening waits for each reply before it sends the next request. With
#' `concurrent` above 1 it sends the requests of up to 10 times that many
#' documents as one group, that many at a time, and then records the replies
#' in the order of `sources`. The requests, the table, the store and the cost
#' are the same. It needs the packages 'future' and 'future.apply'; without
#' them it warns and screens one at a time.
#'
#' A group is only as large as the limits allow with every reply at its
#' longest: the limits of the trace's [hr_governor()], `max_total_calls` and,
#' when the model has a price, `max_total_usd`. Near a limit it goes back to
#' one document at a time and stops where it would have stopped. Under
#' `on_error = "stop"`, the answers of the group that failed are recorded and
#' saved before the error is raised, and nothing more is sent. Two things
#' differ. A request to stop ([hr_request_stop()]) takes effect after the
#' group in flight, and an interrupted group's requests are counted but its
#' replies are lost. So are those of a group whose worker process was killed:
#' under `on_error = "continue"` it warns (class `gr_group_lost`) and screens
#' that group and the rest one document at a time. Providers limit requests per minute, so raise
#' `concurrent` in steps. `stop_rule = "act"` needs each decision before the
#' next request and takes `concurrent = 1` only.
#'
#' @section Settling unclear records without a person:
#' With `unclear = "redraw"` or `"second_model"`, the records left `"unclear"`
#' are screened again, and nothing else is. A decision that comes back is
#' recorded as [gr_resolve()] records one, with `resolved_kind` `"rule"` or
#' `"model"`, so [gr_flow()] and the audit never call it a person's. The
#' screener's first answer stays in `screener_decision`. A record that is
#' still unclear, or whose second look failed, stays with a person.
#' [gr_calibrate()] scores the decision the run reached this way, since no
#' person had a part in it.
#'
#' The second look is held to what `max_total_usd` and `max_total_calls` have
#' left. When nothing is left it does not run, with a warning. At temperature
#' 0 two redraws mostly repeat the first answer. Whether either way settles a
#' record as a person would is not measured: check it with [gr_calibrate()] on
#' records people have judged.
#'
#' @section Stopping early:
#' `stop_rule = "act"` is for sources given most likely relevant first. Before
#' each source it runs the test of [gr_stop_test()] on the records screened so
#' far. A record left `"unclear"`, or whose screening failed, may be relevant or
#' not, so the test has to hold however many of those records are relevant.
#' Once it does, the sources left are not screened: each keeps a row with
#' status `"skipped"` and an `error` that says so, except one restored from
#' `store`.
#'
#' Unclear and failed records therefore make screening stop later, and many of
#' them can save most of the work the rule would have saved. Settling them
#' first lets it stop sooner: screen in batches, decide each batch's unclear
#' records, and run [gr_stop_test()] on the decisions so far. The `unclear`
#' argument does not help here, because its second look comes after the last
#' source is screened.
#'
#' A review that stops early can miss studies, and the test has limits that
#' [gr_stop_test()] lists, so report the rule and its settings.
#'
#' @section The criterion is checked:
#' `criterion` is the criterion the model said decided it, in the protocol's
#' own words when it matches one of `include` or `exclude` (case, spacing, a
#' leading list marker, surrounding quotes and closing punctuation aside);
#' `criterion_valid` says whether it did, and is `NA` when the model named
#' none. An exclusion has to name one of the protocol's criteria: an exclusion
#' criterion it meets, or an inclusion criterion it fails. One that names
#' another criterion, or none, is recorded as `"unclear"` so that a person
#' decides, with `criterion_valid = FALSE` (or `NA`) and a `reason` saying
#' so. The match is on the wording, so a paraphrased criterion is held back
#' too; that costs a person a look, where accepting an invented one would cost
#' a study.
#'
#' The quote is checked against the excerpt the model was shown and attributed
#' to the chunk that contains it; a quote spanning two chunks, or one that does
#' not verify, has no chunk.
#'
#' @section Reporting it:
#' `table(x$table$decision)` is the screening result and
#' `table(x$table$criterion[x$table$decision %in% "exclude"])` is the
#' breakdown of exclusions by criterion, which is what a flow diagram asks for;
#' every one names a criterion of the protocol. Duplicates were removed before
#' screening, so `sum(!is.na(x$table$duplicate_of))` is the "duplicates
#' removed" count and every one of them still has a row; see [gr_read_many()].
#'
#' @seealso [gr_resolve()] to decide the unclear records, [gr_reference()] and
#'   [gr_calibrate()] to check the screener against a person, [gr_flow()] for
#'   the counts, [gr_stop_test()] for the stopping rule, [gr_extract()] for the
#'   next stage, [gr_records()], [gr_protocol()], [gr_read_many()],
#'   `vignette("review")`, section "Screening"
#' @export
#' @examples
#' cl <- hr_mock_client(function(messages, params) {
#'   '{"decision":"include","reason":"Reports a randomised comparison.",
#'     "criterion":"Reports a randomised comparison",
#'     "quote":"We randomly assigned participants to two groups."}'
#' })
#'
#' f <- tempfile(fileext = ".txt")
#' writeLines("We randomly assigned participants to two groups.", f)
#'
#' s <- gr_screen(f, question = "Does the treatment work?",
#'                include = "Reports a randomised comparison", client = cl)
#' s$table[, c("document", "decision", "reason")]
gr_screen <- function(sources, protocol = NULL, question = NULL, include = NULL,
                      exclude = NULL, recipe = "research", client = NULL, store = NULL,
                      screen_tokens = NULL, on_error = c("continue", "stop"),
                      max_total_usd = NULL, max_total_calls = NULL,
                      keep_answers = FALSE, recursive = FALSE, trace = NULL,
                      criteria_schema = c("decision", "per_criterion"), samples = 1L,
                      sample_rule = c("include_if_any", "majority", "k_of_n"),
                      sample_k = NULL, unclear = c("forward", "redraw", "second_model"),
                      second_model = NULL, stop_rule = c("advise", "act"),
                      stop_target = 0.95, stop_alpha = 0.05,
                      screen_on = c("documents", "abstracts"), concurrent = 1L, ...) {
  whole_args()
  unclear <- match.arg(unclear)
  stop_rule <- match.arg(stop_rule)
  screen_on <- match.arg(screen_on)
  abstracts <- identical(screen_on, "abstracts")
  concurrent <- check_concurrent(concurrent, stop_rule)
  if (abstracts) {
    if (!inherits(sources, "gr_records")) {
      gr_abort(paste0("`screen_on = \"abstracts\"` needs `sources` to be a gr_records(), which ",
                      "holds each record's title and abstract."), class = "gr_bad_setting")
    }
    sources <- abstract_sources(sources)
  }
  second_model <- check_second_model(second_model, unclear)
  for (nm in c("stop_target", "stop_alpha")) {
    v <- get(nm)
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v <= 0 || v >= 1) {
      gr_abort(sprintf("`%s` must be one number strictly between 0 and 1.", nm),
               class = "gr_bad_setting")
    }
  }
  criteria_schema <- match.arg(criteria_schema)
  sample_rule <- match.arg(sample_rule)
  if (!is.numeric(samples) || length(samples) != 1L || is.na(samples) || samples < 1 ||
      samples > 20 || samples != round(samples)) {
    gr_abort("`samples` must be a whole number from 1 to 20.", class = "gr_bad_setting")
  }
  samples <- as.integer(samples)
  sample_k <- check_sample_k(sample_k, sample_rule, samples)
  if (!is.null(protocol)) {
    if (!inherits(protocol, "gr_protocol")) {
      gr_abort("`protocol` must come from gr_protocol().", class = "gr_bad_protocol")
    }
    check_protocol_edited(protocol, "screen against it")
    if (is.null(question)) question <- protocol$question
    if (is.null(include)) include <- protocol$include
    if (is.null(exclude)) exclude <- protocol$exclude
    if (missing(recipe)) recipe <- protocol$recipe %||% recipe
  }
  include <- criteria_vector(include, "include")
  exclude <- criteria_vector(exclude, "exclude")
  if (!length(include) && !length(exclude)) {
    gr_abort(paste0("Screening needs criteria. Pass a gr_protocol(), or `include` and/or ",
                    "`exclude` as character vectors: one statement per element, each one a ",
                    "document either meets or does not."),
             class = "gr_no_criteria")
  }
  if (!is_nonblank(question)) {
    gr_abort("Screening needs a `question`: the criteria are read in light of it.")
  }

  base <- as_recipe(recipe)
  rd <- unclass(base$read)
  rd$reader <- "screen"
  rd$include <- include
  rd$exclude <- exclude
  rd$screen_tokens <- screen_tokens
  # Only when not the default, so a default screening keeps its store keys.
  if (!identical(criteria_schema, "decision")) rd$criteria_schema <- criteria_schema
  if (samples > 1L) {
    rd$samples <- samples
    rd$sample_rule <- sample_rule
    rd$sample_k <- sample_k
  }
  rec <- gr_recipe(paste0(base$name, "+screen"), ingest = base$ingest,
                   segment = base$segment, read = rd)

  max_total_calls <- as_call_ceiling(max_total_calls)
  on_error <- match.arg(on_error)
  # One client for both looks.
  if (!identical(unclear, "forward")) client <- client %||% hr_client(model = rec$read$model)
  out <- read_corpus(sources, question, rec, client, store, on_error, max_total_usd,
                     max_total_calls, keep_answers = TRUE, recursive, trace,
                     overrides = list(...),
                     stop_when = if (identical(stop_rule, "act")) {
                       screen_stop_when(stop_target, stop_alpha)
                     }, concurrent = concurrent,
                     # Found missing at the second look, its key stopped the call
                     # after the whole first look was paid for, and lost it.
                     also_client = second_model$client)

  docs <- out$summary$document
  answers <- out$answers[docs]
  names(answers) <- docs
  tab <- screening_table(docs, answers, out$summary, include, exclude,
                         criteria_status = identical(criteria_schema, "per_criterion"),
                         draws = samples > 1L)
  if (abstracts) {
    r <- out$records$records
    r <- r[match(attr(sources, "record_id"), r$record_id), , drop = FALSE]
    tab$record_id <- r$record_id
    tab$title <- r$title
    tab$has_abstract <- !is.na(r$abstract) & nzchar(trimws(r$abstract))
  }
  sets <- screening_sets(tab, out$sources, if (abstracts) out$records)

  res <- new_stage(list(
    table    = tab,
    included = sets$included,
    forward  = sets$forward,
    deferred = sets$deferred,
    sources  = out$sources,
    include  = include,
    exclude  = exclude,
    summary  = out$summary,
    answers  = if (isTRUE(keep_answers)) out$answers else list(),
    # Carried so the audit can show the search without being handed the record
    # set a second time at the end of a run.
    records  = out$records,
    trace    = out$trace,
    store    = out$store
  ), "gr_screening")
  # Absent when the limit acted, so such a result has the fields it had.
  if (abstracts) res$screen_on <- screen_on
  if (!is.finite(out$max_total_usd)) res$max_total_usd <- out$max_total_usd
  # The rule that made each decision from its draws. Absent at one sample, so
  # a default screening has the fields it had.
  if (samples > 1L) {
    res$sampling <- c(list(samples = samples, sample_rule = sample_rule),
                      if (!is.null(sample_k)) list(sample_k = sample_k))
  }
  if (identical(stop_rule, "act")) {
    left <- sum(grepl("^not screened: ", tab$error))
    res$stopping <- list(target = stop_target, alpha = stop_alpha, stopped = left > 0L,
                         not_screened = left)
  }
  if (!identical(unclear, "forward")) {
    res <- screen_second_look(res, unclear, second_model, rec, question, client, store,
                              on_error, max_total_usd, max_total_calls, trace, list(...),
                              per_criterion = identical(criteria_schema, "per_criterion"),
                              concurrent = concurrent)
  }
  attr(res, "settings") <- read_stage_settings(rec, list(...), client,
                                      list(criteria_schema = criteria_schema, samples = samples,
                                           sample_rule = if (samples > 1L) sample_rule,
                                           sample_k = sample_k,
                                           unclear = if (!identical(unclear, "forward")) unclear,
                                           second_model = second_model$model,
                                           stop_rule = if (identical(stop_rule, "act")) stop_rule,
                                           stop_target = if (identical(stop_rule, "act")) stop_target,
                                           stop_alpha = if (identical(stop_rule, "act")) stop_alpha,
                                           screen_on = if (abstracts) screen_on,
                                           concurrent = if (concurrent > 1L) concurrent),
                                      "screen_system")
  res
}

#' `concurrent` checked: a whole number from 1 to 32, and 1 under a stopping
#' rule that needs each decision before the next request.
#' @noRd
check_concurrent <- function(concurrent, stop_rule = "advise") {
  if (!is.numeric(concurrent) || length(concurrent) != 1L || is.na(concurrent) ||
      concurrent < 1 || concurrent > 32 || concurrent != round(concurrent)) {
    gr_abort("`concurrent` must be a whole number from 1 to 32.", class = "gr_bad_setting")
  }
  if (concurrent > 1 && identical(stop_rule, "act")) {
    gr_abort(paste0("`stop_rule = \"act\"` decides after each document whether to screen the ",
                    "next, so it takes `concurrent = 1` only."), class = "gr_bad_setting")
  }
  as.integer(concurrent)
}

#' `second_model` checked: NULL unless unclear = "second_model", which needs a
#' model id, and may have a client.
#' @noRd
check_second_model <- function(second_model, unclear) {
  if (!identical(unclear, "second_model")) {
    if (!is.null(second_model)) {
      gr_abort("`second_model` applies to `unclear = \"second_model\"` only.",
               class = "gr_bad_setting")
    }
    return(NULL)
  }
  if (!is.list(second_model) || inherits(second_model, "hr_client") ||
      !is_nonblank(second_model[["model"]]) ||
      length(setdiff(names(second_model), c("model", "client")))) {
    gr_abort(paste("`unclear = \"second_model\"` needs `second_model`, a list with `model` (the",
                   "model's id) and, when it needs its own, `client`."), class = "gr_bad_setting")
  }
  opts_once(second_model, "second_model")
}

#' Where a second look's draws start: past any the first look can send, so a
#' cache never answers one with the other.
#' @noRd
.gr_second_look_draw <- 100000L

#' Screen the unclear records of `res` again and settle, through
#' gr_resolve(), those that come back decided. Held to what the first look
#' left of the run's ceilings; its calls join the run's trace and `trace`.
#' @noRd
screen_second_look <- function(res, how, second_model, rec, question, client, store, on_error,
                               max_total_usd, max_total_calls, trace, dots, per_criterion,
                               concurrent = 1L) {
  redraw <- identical(how, "redraw")
  at <- which(res$table$decision %in% "unclear" & is.na(res$table$duplicate_of))
  look <- list(how = how, model = second_model$model, tried = 0L, settled = 0L, table = NULL)
  done <- function() {
    res$second_look <- look
    res
  }
  if (!length(at)) return(done())
  usd <- as_usd_ceiling(max_total_usd %||% .hr_batch_usd)
  # What a replay's calls cost when recorded counts too, as in read_corpus().
  used <- as_num1(res$trace$spent_usd, 0) + as_num1(res$trace$replayed_usd, 0)
  if (!is.null(usd)) usd <- usd - used
  calls <- if (!is.null(max_total_calls)) max_total_calls - res$trace$calls
  if (isTRUE(usd <= 0) || isTRUE(calls <= 0)) {
    gr_warn(sprintf(paste0("The %d unclear record(s) were not looked at again: the run had ",
                           "reached its `%s`. They are left for a person."), length(at),
                    if (isTRUE(usd <= 0)) "max_total_usd" else "max_total_calls"),
            class = "gr_second_look_skipped")
    return(done())
  }
  rd <- unclass(rec$read)
  rd[c("samples", "sample_rule", "sample_k")] <- NULL
  if (redraw) {
    rd$samples <- 2L
    # More than half of two draws: both have to agree.
    rd$sample_rule <- "majority"
    rd$draw_offset <- .gr_second_look_draw
  } else {
    # Given on the call or in the recipe, the first look's model is not asked.
    dots$model <- NULL
    rd$model <- second_model$model
  }
  again <- gr_recipe(paste0(rec$name, if (redraw) "+redraw" else "+second"), ingest = rec$ingest,
                     segment = rec$segment, read = rd)
  on <- screened_records(res)
  src <- if (is.null(on)) res$sources[at] else
    abstract_sources(on, match(res$table$record_id[at], on$records$record_id))
  # The caller's trace took the first look when that ended. This look is kept
  # on a trace of its own and folded into both, however it ends: an interrupt
  # used to leave the calls it had made out of the caller's.
  parent <- as_parent_trace(trace)
  own <- hr_trace(governor = fork_governor(res$trace))
  trace_inherit_draw(own, res$trace, follow = parent)
  out <- tryCatch(
    read_corpus(src, question, again, second_model$client %||% client, store, on_error,
                usd %||% Inf, calls, keep_answers = TRUE, recursive = FALSE,
                trace = own, overrides = dots, concurrent = concurrent),
    finally = {
      trace_absorb(res$trace, own)
      trace_absorb(parent, own)
    })
  docs <- out$summary$document
  answers <- out$answers[docs]
  names(answers) <- docs
  tab <- screening_table(docs, answers, out$summary, res$include, res$exclude,
                         criteria_status = per_criterion, draws = redraw)
  # Row for row with the records asked about, which are not duplicates of one
  # another, whatever each is called in a run of these alone.
  tab$document <- res$table$document[at]
  look$tried <- length(at)
  look$table <- tab
  ok <- which(tab$decision %in% c("include", "exclude"))
  look$settled <- length(ok)
  if (length(ok)) {
    by <- if (redraw) hr_decider("two-redraws-agree", "rule") else
      hr_decider(second_model$model, "model")
    res <- gr_resolve(res, tab$document[ok], tab$decision[ok], by = by, reason = tab$reason[ok])
  }
  done()
}

#' `sample_k` checked against the rule and the number of draws: a whole number
#' from 1 to `samples` under "k_of_n", which needs one, and NULL under the
#' other rules, which take none.
#' @noRd
check_sample_k <- function(sample_k, sample_rule, samples) {
  if (!identical(sample_rule, "k_of_n")) {
    if (!is.null(sample_k)) {
      gr_abort(sprintf("`sample_k` applies to `sample_rule = \"k_of_n\"` only, not \"%s\".",
                       sample_rule), class = "gr_bad_setting")
    }
    return(NULL)
  }
  if (!is.numeric(sample_k) || length(sample_k) != 1L || is.na(sample_k) || sample_k < 1 ||
      sample_k > samples || sample_k != round(sample_k)) {
    gr_abort(sprintf(paste0("`sample_rule = \"k_of_n\"` needs `sample_k`, a whole number ",
                            "from 1 to `samples` (%d): how many draws must include a ",
                            "document."), samples), class = "gr_bad_setting")
  }
  as.integer(sample_k)
}

# --- internals -------------------------------------------------------------

#' The sources each screening set holds, from the table's decisions.
#'
#' The sources, not summary$document, which is a display label with no way
#' back to a file: gr_extract(screened$included) then failed with "file not
#' found" on every row. The sources are distinct, because a duplicate is the same study, so
#' extracting it again buys nothing but the chance of counting it twice.
#' `forward` holds the unclear records as well as the included ones, because
#' "unclear" sends a record to a person; leaving it out of the next stage
#' turned a deferral into an exclusion nobody recorded.
#'
#' With `records`, the screening was of their titles and abstracts, and each
#' set is a record set: handed the texts instead, gr_extract() would have
#' extracted from abstracts and said nothing of it.
#' @noRd
screened_records <- function(screening) {
  if (identical(screening[["screen_on", exact = TRUE]], "abstracts")) screening$records
}

#' @noRd
screening_sets <- function(tab, sources, records = NULL) {
  own <- is.na(tab$duplicate_of)
  dec <- tab$decision
  pick <- function(d) {
    at <- !is.na(dec) & dec %in% d & own
    if (is.null(records)) return(sources[at])
    records_kept(records, tab$record_id[at], left = dec[!at])
  }
  list(included = pick("include"), forward = pick(c("include", "unclear")),
       deferred = pick("unclear"))
}

.gr_screen_schema <- list(
  type = "object", additionalProperties = FALSE,
  required = list("decision", "reason", "criterion", "quote"),
  properties = list(
    decision = list(type = "string", enum = list("include", "exclude", "unclear"),
                    description = paste0("'include' if the excerpt meets every inclusion ",
                                         "criterion and no exclusion criterion; 'exclude' if it ",
                                         "clearly fails one; 'unclear' if the excerpt does not ",
                                         "settle it.")),
    reason = list(type = "string",
                  description = "One sentence saying why, referring to what the excerpt says."),
    criterion = list(type = c("string", "null"),
                     description = paste0("The criterion that decided it, copied from the list ",
                                          "above, or null if no single one did.")),
    quote = list(type = c("string", "null"),
                 description = paste0("The sentence in the excerpt that decided it, copied ",
                                      "verbatim, or null if none does."))))

#' What criteria_schema = "per_criterion" adds to the criteria message.
#' @noRd
.gr_per_criterion_instruction <- paste0(
  "For every criterion above, report in `criteria` whether the excerpt shows the document ",
  "meets it ('met'), shows it does not ('not_met'), or does not say ('not_reported'). ",
  "Answer 'exclude' only if an inclusion criterion is 'not_met' or an exclusion criterion ",
  "is 'met'. A criterion the excerpt does not report is not a reason to exclude.")

#' The screening schema under criteria_schema = "per_criterion": the default
#' one, plus `criteria`, one entry per criterion with its status.
#' @noRd
screen_schema_per_criterion <- function(include, exclude) {
  sch <- .gr_screen_schema
  sch$required <- c(sch$required, list("criteria"))
  sch$properties$criteria <- list(
    type = "array",
    description = "Every criterion listed, each with what the excerpt shows about it.",
    items = list(
      type = "object", additionalProperties = FALSE,
      required = list("criterion", "status"),
      properties = list(
        criterion = list(type = "string",
                         description = "The criterion, copied from the list above."),
        status = list(type = "string", enum = list("met", "not_met", "not_reported")))))
  sch
}

#' Each criterion's status from a per-criterion reply, in the protocol's
#' order and words: "met", "not_met" or "not_reported". A criterion the reply
#' left out, named in other words or gave no status it could read is
#' "not_reported": nothing was shown about it.
#' @noRd
criteria_statuses <- function(x, include, exclude) {
  listed <- c(as.character(include), as.character(exclude))
  out <- stats::setNames(rep("not_reported", length(listed)), listed)
  rows <- if (is.data.frame(x)) lapply(seq_len(nrow(x)), function(i) as.list(x[i, , drop = FALSE]))
          else if (is.list(x)) x else list()
  keys <- criterion_key(listed)
  for (r in rows) {
    if (!is.list(r)) next
    at <- match(criterion_key(as_chr1(r[["criterion"]], "")), keys)
    st <- lower_text(trimws(as_chr1(r[["status"]], "")))
    if (!is.na(at) && st %in% c("met", "not_met", "not_reported")) out[[at]] <- st
  }
  out
}

#' Whether per-criterion statuses show an exclusion: an inclusion criterion
#' not met, or an exclusion criterion met. A reply whose criteria are met or
#' not reported, with none not met, cannot be an exclusion.
#' @noRd
status_excludes <- function(status, include, exclude) {
  any(status[as.character(include)] %in% "not_met") ||
    any(status[as.character(exclude)] %in% "met")
}

#' The reason recorded for an exclusion its own per-criterion statuses do not
#' show.
#' @noRd
per_criterion_reason <- function(status, reason) {
  unrep <- names(status)[status == "not_reported"]
  sprintf(paste0("Not excluded: the model excluded it, but reported no inclusion criterion ",
                 "not met and no exclusion criterion met%s, so a person should decide. ",
                 "Its reason: %s"),
          if (length(unrep)) sprintf(" (not reported: %s)", paste(unrep, collapse = "; ")) else "",
          ifelse(is.na(reason), "none given", reason))
}

#' @noRd
criteria_prompt <- function(include, exclude) {
  part <- function(label, v) {
    if (!length(v)) return(NULL)
    paste0(label, "\n", paste(sprintf("- %s", v), collapse = "\n"))
  }
  paste(c(part("Include a document only if it meets ALL of:", include),
          part("Exclude a document if ANY of these is true:", exclude)),
        collapse = "\n\n")
}

#' The opening of a document whose first chunk is over the cap: that chunk cut
#' down to fit, heading and all, or NULL when not even a word of it does.
#'
#' Measured on the rendered chunk, as fit_chunks() measures, and cut again by
#' the overshoot if the heading and the text count to more together than apart.
#' @noRd
screen_opening <- function(row, cap) {
  bare <- row
  bare$text <- ""
  room <- cap - hr_count_tokens(render_chunks(bare))
  for (attempt in 1:3) {
    if (room <= 0) return(NULL)
    # A generous character prefix first: hr_truncate_tokens() searches the whole
    # text for the boundary, and a chunk of 100,000 words cut to 300 tokens took
    # a second. Sixteen characters a token is more than any text needs to hold
    # `room` tokens; where it does not, the whole text is searched as before.
    cut <- ""
    if (nchar(row$text) > room * 16) {
      pre <- substr(row$text, 1L, room * 16)
      if (hr_count_tokens(pre) > room) cut <- hr_truncate_tokens(pre, room, marker = "")
    }
    if (!nzchar(cut)) cut <- hr_truncate_tokens(row$text, room, marker = "")
    if (!nzchar(trimws(cut))) return(NULL)
    try_row <- row
    try_row$text <- cut
    over <- hr_count_tokens(render_chunks(try_row)) - cap
    if (over <= 0) {
      try_row$tokens <- as.integer(hr_count_tokens(cut))
      if (!is.null(try_row$chars)) try_row$chars <- nchar(cut)
      return(try_row)
    }
    room <- room - over
  }
  NULL
}

#' The screening quote as evidence, attributed to the chunk it is in.
#'
#' Verified against the whole excerpt, since that is what the model read, but
#' placed in the chunk that holds it. Pinned to the first chunk sent instead,
#' a deciding sentence on page 3 was reported on page 1, verified, and a person
#' checking it looked in the wrong place. A quote found in no single chunk
#' (one spanning two, or one that did not verify) has no chunk, page or
#' section rather than the first chunk's.
#' @noRd
screen_evidence <- function(quote, sub, said) {
  ev <- evidence_table(NA_integer_, quote, NA_integer_, NA_character_,
                       source_text = paste(said, collapse = "\n\n"), kind = "extracted")
  if (!nrow(ev) || !isTRUE(ev$verified[1])) return(ev)
  at <- if (length(said) == 1L) 1L else {
    found <- NA_integer_
    for (i in seq_along(said)) {
      if (isTRUE(span_match(quote, said[i])$verified)) { found <- i; break }
    }
    found
  }
  if (!is.na(at)) {
    ev$chunk_id[1] <- sub$chunk_id[at]
    ev$page[1] <- sub$page[at]
    ev$section[1] <- sub$section[at]
    ev$source_text[1] <- said[at]
  }
  ev
}

#' Hold screening decisions to the protocol's criteria.
#'
#' Vectorised over `decision` and `criterion`. A criterion that matches one of
#' `include` or `exclude` once case, spacing, a list marker, surrounding quotes
#' and closing punctuation are set aside is recorded in the protocol's own
#' words, so the per-criterion count groups as the protocol does; `valid` says
#' whether it matched (NA when none was named). An "exclude" whose criterion is
#' not the protocol's, or that names none, becomes "unclear", which is
#' what sends a document to a person, and `downgraded` marks it.
#' @noRd
screen_criterion <- function(decision, criterion, include, exclude) {
  listed <- c(as.character(include), as.character(exclude))
  key <- criterion_key(criterion)
  named <- !is.na(criterion) & nzchar(key)
  at <- ifelse(named, match(key, criterion_key(listed)), NA_integer_)
  valid <- ifelse(named, !is.na(at), NA)
  down <- !is.na(decision) & decision == "exclude" & !(valid %in% TRUE)
  list(decision = ifelse(down, "unclear", decision),
       criterion = ifelse(is.na(at), criterion, listed[at]),
       valid = valid, downgraded = down)
}

#' A criterion folded for comparison. Lower case by lower_text(), per the
#' package's rule, so the comparison does not depend on the locale.
#' @noRd
criterion_key <- function(x) {
  if (!length(x)) return(character(0))
  x <- gsub("[[:space:]]+", " ", to_utf8(x), perl = TRUE)
  x <- sub("^ *[-*\u2022]+ *", "", x, perl = TRUE)
  q <- "[\"'\u2018\u2019\u201c\u201d]"
  x <- sub(sprintf("^ *%s+", q), "", x, perl = TRUE)
  # Quotes and closing punctuation in either order: "Not adults." and
  # "Not adults". name one criterion.
  x <- sub(sprintf("(?:%s|[.;:, ])+$", q), "", x, perl = TRUE)
  lower_text(trimws(x))
}

#' The reason recorded for an exclusion held back as "unclear".
#' @noRd
downgrade_reason <- function(criterion, reason) {
  why <- ifelse(is.na(criterion) | !nzchar(trimws(to_utf8(criterion))),
                "without naming a criterion",
                sprintf("under \"%s\", which is not one of the protocol's criteria", criterion))
  sprintf("Not excluded: the model excluded it %s, so a person should decide. Its reason: %s",
          why, ifelse(is.na(reason), "none given", reason))
}

#' Read a decision back, defaulting to the one that is never wrong.
#'
#' For a reply that was read: anything unrecognised in it (a missing field, a
#' new label) becomes "unclear", which routes the document to a person. The
#' two alternatives are both worse: defaulting to "exclude" loses studies
#' silently, and defaulting to "include" quietly buys a full extraction for
#' every document the screener could not read. A call that failed, or a reply
#' that was not JSON at all, never reaches this: `read_screen()` records no
#' decision for it, and the corpus marks the document "failed".
#' @noRd
screen_decision <- function(x) {
  v <- lower_text(trimws(as_chr1(x, "")))
  if (v %in% c("include", "exclude", "unclear")) v else "unclear"
}
