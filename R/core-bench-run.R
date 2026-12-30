# core-bench-run.R: run every arm on every item of a reference, several times,
# and keep one scored row per run.
#
# Two rules shape this file. Repeated runs must be repeated draws: a run
# answered from the cache entry or recorded reply that an earlier run of the
# same arm and item was answered from is a copy, and agreement or spread
# computed from copies measures nothing, so such an arm is refused. And the
# benchmark as a whole is one run under one governor: each arm run gets its
# own trace, held to the benchmark's limits less what the runs before it
# used, and folded into the benchmark's trace when it ends.

#' Run arms against a reference
#'
#' Runs every arm on every item of the chosen split(s) of `reference`, `runs`
#' times, scores each output with `scorer`, and returns one row per cluster x
#' item x arm x run. Rows are ordered that way, and the runs are made in the
#' same order.
#'
#' Run `r` of each arm on each item is given `ctx$draw_index = r` (see
#' [hr_arm()]), and its `ctx$trace` carries `r` as well, so every request the
#' run makes through `ctx$call()`, `ctx$call_json()` or a stage called with
#' `trace = ctx$trace` ([gr_read()], [gr_segment()], [answer_document()],
#' [hr_judge()] and the like) is sent at the run's draw, and each run is its own
#' entry in an [hr_cache()] and its own recorded draw in a
#' [hr_replay_client()]. Each request a run makes with a draw index is
#' recorded under the arm's name as well, so a replay of a benchmark answers
#' each arm with the replies that arm got, even when two arms sent the same
#' request, and whether all the arms are replayed or some, in any order.
#'
#' `hr_benchmark()` refuses an arm whose runs are not distinct draws, with an
#' error of class `hr_duplicate_draw`. A run of an arm on an item is a
#' duplicate in three cases: a cache or a recording answered one of its
#' requests with the same request and draw index as a request of an earlier
#' run; one of its replies has the provider response id of a reply in an
#' earlier run; or a recording served a reply without its own draw key (a
#' repeat after the recording ran out of draws, or a recording made without
#' per-draw keys). Send every request a run makes at the run's draw index. An [hr_mock_client()] keeps no cache, so under it an arm that
#' leaves the index out is not refused; under a cache it would be.
#'
#' Every request is checked against `governor` before it is sent, for the
#' benchmark as a whole: each run's trace is held to the governor's call,
#' spending and token limits less what the runs before it used. A run ends
#' at its first refused request (the `hr_budget_refused` condition is caught
#' there), is recorded as `failure_kind = "budget_stop"` and counted wrong
#' (or `NA` on an item with no label, as below).
#' The runs after it are still started, so every row exists and the refusals
#' are visible; their requests are refused before anything is sent. With `governor = NULL` the limits are
#' read from [hr_options()] when the benchmark starts and apply to the whole
#' benchmark, as they apply to one run of a reader. Those defaults suit one
#' run (400 calls), and a benchmark of two arms on 300 items for 5
#' runs needs several thousand, so pass a governor sized for the benchmark.
#' If any run is stopped, `hr_benchmark()` warns (class
#' `hr_budget_stopped`) with the number of runs stopped, the limits that
#' stopped them, how many of them count against an arm (runs on the dev
#' split or on items with no label do not) and the first run stopped. With
#' `governor = NULL` it also gives the [hr_options()] values behind those
#' limits.
#'
#' A reader's pre-flight check that finds the run's limits leave too little
#' for it raises an error of class `gr_call_cap` or `gr_cost_cap` before any
#' request. An arm that lets that error through, such as one that calls
#' [answer_document()] with `trace = ctx$trace`, has the run recorded as a
#' `"budget_stop"` as well, with a `budget.preflight` note naming the limit
#' in its trace, as [gr_arm()] records it.
#'
#' An arm that raises an error has that run recorded as `"error"`, counted
#' wrong, with the message in the run's trace. Every run on an item with no
#' label has `correct = NA`, whatever its `failure_kind`: a failure on it
#' cannot count against an arm when a success could not count for it. Rows
#' on the `"dev"` split are
#' marked `reportable = FALSE`: dev is for tuning, and its scores are not
#' evidence. The reference is locked when scoring starts (see
#' [hr_reference()]).
#'
#' Two arms that resolve to the same configuration warn (class
#' `hr_same_config`) before anything runs: their differences could only be
#' run-to-run spread. Arms from [gr_arm()] resolve alike when their recipes
#' do; any other two arms when everything but their names is the same.
#'
#' Fewer than 5 runs warns (class `hr_few_runs`): with fewer, run-to-run
#' spread cannot be told from the differences between arms, and
#' [hr_report()] gives such a benchmark point estimates only, without
#' intervals.
#'
#' The arms run under a private random stream started from `seed`, so an arm
#' that samples gives the same draws on every call with the same seed, and the
#' caller's random state is left as it was.
#'
#' @param arms An [hr_arm()] or a list of them, with unique names.
#' @param reference An [hr_reference()].
#' @param runs The number of times each arm runs on each item: a whole
#'   number, at least 1. Use 5 or more; fewer warns.
#' @param client The client passed to the arms in `ctx$client`, or `NULL`
#'   for arms that call no model.
#' @param scorer An [hr_scorer()]; [hr_scorer_exact()] by default.
#' @param split The split or splits of the reference to run on.
#' @param governor An [hr_governor()] the whole benchmark is held to, or
#'   `NULL` to take the limits from [hr_options()].
#' @param seed The seed of the arms' private random stream, one number in the
#'   range [set.seed()] takes: at most `.Machine$integer.max` either side of 0.
#' @param x An `hr_bench`.
#' @param ... Ignored.
#' @return An object of class `hr_bench`, a data frame with one row per
#'   cluster x item x arm x run and the columns
#' \describe{
#'   \item{`cluster`, `item`, `arm`, `run`, `split`}{The run, arm and
#'     item the row records.}
#'   \item{`correct`}{`TRUE` or `FALSE`, or `NA` on every run of an item
#'     with no label (its `failure_kind` is still recorded).}
#'   \item{`outcome`}{The output as the scorer saw it (see [hr_scorer()]).}
#'   \item{`failure_kind`}{The reason a wrong run was wrong: `"parse_failure"`,
#'     `"refusal"`, `"not_in_document"`, `"wrong"`, `"budget_stop"` or
#'     `"error"`; `NA` when it was correct.}
#'   \item{`tokens_in`, `tokens_out`, `tokens_reasoning`, `tokens_cached`}{The
#'     run's prompt and reply tokens over its model calls, and the reasoning
#'     and cached input tokens among them that the provider reported.}
#'   \item{`usd`}{The run's cost in dollars, every request priced at its own model,
#'     embeddings included, as [hr_trace_cost()] prices it: 0 for requests a
#'     cache or a recording answered, `NA` when a model has no price.}
#'   \item{`usd_provenance`}{The source of the token counts behind the cost,
#'     over the requests that were paid for: `"reported"` when the
#'     provider reported them all, else `"counted"` when they were counted with
#'     the model's own tokenizer, else `"estimated"`; `"none"` when the run
#'     paid for no request, and `NA` when a request does not say.}
#'   \item{`seconds`}{The run's wall-clock time.}
#'   \item{`draw_index`}{The draw index the run was given: its run number.}
#'   \item{`ledger_id`}{The `run_id` of the run's own trace, which is kept in
#'     `attr(x, "traces")` under that name, and which every step the run
#'     added to the benchmark's trace, `attr(x, "trace")`, carries as
#'     `ledger_id`.}
#'   \item{`self_judged`}{Marks a run graded by a judge on the same model as
#'     the arm: `TRUE` when the scorer's `judge_model` (see
#'     [hr_scorer_judge()]) equals the model or the served model of one of
#'     the run's model requests, `FALSE` when the run made model requests
#'     with a known model and none equals it, and `NA` when the scorer names
#'     no judge model or the run recorded no model. The requests of a judge
#'     the arm called with `trace = ctx$trace` ([hr_judge()]) are left out:
#'     they graded the run's answers. The match is exact, so
#'     `"model-x"` and `"model-x-2026-01"` differ. A self-judged run is kept,
#'     and [hr_report()] adds a note about it. A judge from the family of
#'     another judged model (see `family` in [hr_register_model()]) is
#'     warned about once, with class `hr_judge_same_family`.}
#'   \item{`reportable`}{`FALSE` for rows on the dev split, and for every
#'     row when the scorer is a judge whose admission did not pass (see
#'     [hr_scorer_judge()]).}
#'   \item{`priced`, `as_of`, `certain`}{The provenance of the run's `usd`,
#'     over the models its requests used: `TRUE` when every one has a price,
#'     the oldest month among their prices, and `TRUE` when every registry
#'     entry is a fact rather than a guess (see [hr_trace_cost()]). `NA` for
#'     a run that made no request.}
#'   \item{`param.<name>`}{One column per setting the arms record: the
#'     settings of an arm built by [gr_arm()] (`param.recipe`,
#'     `param.top_k` and so on) or by [hr_sweep()], a date or a time as
#'     text, `NA` for an arm that
#'     does not record that setting. A setting whose values are not all
#'     single values is written as text. A benchmark of arms made by
#'     [hr_arm()] alone has none.}
#' }
#' Attributes record the arms (`arms`: name, version, hash, derived_from),
#' the reference hash, `runs`, `split`, `seed`, the scorer's name, the
#' scorer's provenance and the traces. `print()` shows each arm's accuracy
#' over the reportable rows, the
#' mean over runs within each item and then over items, leaving out items
#' with no label; the dev split's accuracy, when there is one, is shown apart
#' in its own column, and so is the accuracy of rows scored by a judge that
#' failed admission, in a `triage` column. It adds failures and cost, with
#' the month of the prices
#' or the models that have none, and is descriptive only: no interval.
#'
#' The `scorer_provenance` attribute is a list that says which scorer made
#' the scores:
#' \describe{
#'   \item{`kind`}{`"exact"` for [hr_scorer_exact()], `"judge"` for
#'     [hr_scorer_judge()], `"custom"` for any other [hr_scorer()].}
#'   \item{`name`}{The scorer's name, as in the `scorer` attribute.}
#'   \item{`fn_sha256`}{The SHA-256 of the scorer function's code.}
#'   \item{`fn_hash_method`}{The method behind `fn_sha256`: `"deparse"`, the
#'     function's arguments and body as [deparse()] writes them once
#'     [utils::removeSource()] has taken out the source references, lines
#'     joined with a newline. Hashing the code instead of the source text or
#'     the serialised function keeps the hash the same across sessions, with
#'     `options(keep.source)` on or off, and with or without byte compiling.
#'     Comments and spacing do not change it. The function's environment is
#'     left out, so two scorers with the same code and different captured
#'     values share a hash. Two things can change it: another R version can
#'     write some code differently, and [deparse()] writes a non-ASCII
#'     character in the code by the session's locale, so a scorer whose code
#'     holds one hashes differently under `LC_ALL=C` and a UTF-8 locale.
#'     A `\u` escape does not help, since R reads it as the character;
#'     build the string with [intToUtf8()] to keep the code ASCII.}
#'   \item{`config_hash`, `validation_sha256`}{For a judge: its
#'     configuration's hash and its validation record's `record_sha256`.
#'     `NA` for other scorers.}
#'   \item{`admission_sha256`, `admitted`}{For a judge with an admission,
#'     the admission's `record_sha256` and whether it passed. `NA`
#'     otherwise.}
#' }
#' [hr_bench_save()] writes the attribute with the others.
#'
#' To keep a benchmark, traces included, for a later report or as the frozen
#' sample of a drift check, save it with [hr_bench_save()] and read it back
#' with [hr_bench_read()].
#' @seealso [hr_arm()], [hr_reference()], [hr_scorer()], [hr_governor()],
#'   [hr_bench_save()]
#' @family harness
#' @export
#' @examples
#' ref <- hr_reference(
#'   items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
#'   labels = c("Paris", "Lima", "N'Djamena", "Suva"),
#'   cluster = c("a", "a", "b", "b"), split = "test")
#' capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
#' cl <- hr_mock_client(function(messages, params) {
#'   country <- sub("Capital of ", "", messages[[1]]$content)
#'   capitals[[country]]
#' })
#' ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
#' bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
#' bench
#' head(bench[, c("item", "run", "correct", "failure_kind", "draw_index")])
hr_benchmark <- function(arms, reference, runs = 5, client, scorer = hr_scorer_exact(),
                         split = "test", governor = NULL, seed = 1) {
  plain_args()
  arms <- check_arms(arms)
  warn_same_config(arms)
  check_reference(reference)
  if (!is.numeric(runs) || length(runs) != 1L || is.na(runs) || !is.finite(runs) ||
      runs < 1 || runs != round(runs) || runs > .Machine$integer.max) {
    gr_abort(sprintf("`runs` must be one whole number, from 1 to %d.", .Machine$integer.max),
             class = "gr_bad_setting")
  }
  runs <- as.integer(runs)
  if (missing(client)) client <- NULL
  if (!is.null(client) && !inherits(client, "gr_client")) {
    gr_abort("`client` must come from hr_client(), hr_mock_client() or the like, or be NULL.",
             class = "gr_bad_setting")
  }
  if (!inherits(scorer, "hr_scorer")) {
    gr_abort("`scorer` must come from hr_scorer() or hr_scorer_exact().",
             class = "hr_bad_scorer")
  }
  if (!is.character(split) || !length(split) || anyNA(split) || !all(split %in% .hr_splits)) {
    gr_abort(sprintf("`split` must name one or more of %s.", paste(.hr_splits, collapse = ", ")),
             class = "gr_bad_setting")
  }
  split <- unique(split)
  provenance <- scorer_provenance(scorer)
  from_options <- is.null(governor)
  if (from_options) governor <- hr_governor()
  if (!inherits(governor, "hr_governor")) {
    gr_abort("`governor` must come from hr_governor(), or be NULL.", class = "gr_bad_setting")
  }
  # What set.seed() would refuse is refused here, before the reference is locked.
  if (!is.numeric(seed) || length(seed) != 1L || !is.finite(seed) ||
      abs(seed) > .Machine$integer.max) {
    gr_abort(sprintf("`seed` must be one number from -%d to %d.", .Machine$integer.max,
                     .Machine$integer.max), class = "gr_bad_setting")
  }
  sel <- which(reference$split %in% split)
  if (!length(sel)) {
    gr_abort(sprintf("The reference has no items in split %s.", paste(split, collapse = ", ")),
             class = "hr_bad_reference")
  }
  if (runs < 5L) {
    gr_warn(sprintf(paste0(
      "runs = %d is below 5: run-to-run spread cannot be separated from differences between ",
      "arms, and interval reports will refuse this benchmark unless it is labelled ",
      "descriptive."), runs), class = "hr_few_runs")
  }
  # Clusters in the order they first appear, items in reference order within.
  clusters <- unique(reference$cluster[sel])
  sel <- sel[order(match(reference$cluster[sel], clusters), sel)]

  parent <- hr_trace(governor = governor, meta = list(
    benchmark = list(reference = reference$hash, arms = names(arms), runs = runs,
                     split = split, scorer = scorer$name, seed = seed)))
  reference_lock(reference, parent$run_id)

  n <- length(sel) * length(arms) * runs
  col <- list(cluster = character(n), item = character(n), arm = character(n),
              run = integer(n), split = character(n), correct = logical(n),
              outcome = character(n), failure_kind = character(n),
              tokens_in = integer(n), tokens_out = integer(n), tokens_reasoning = integer(n),
              tokens_cached = integer(n), usd = numeric(n), usd_provenance = character(n),
              seconds = numeric(n), draw_index = integer(n), ledger_id = character(n),
              self_judged = logical(n))
  # Where each run's prices came from; columns after `reportable`, so the
  # others keep their places.
  pr <- list(priced = logical(n), as_of = character(n), certain = logical(n))
  traces <- vector("list", n)
  stop_limit <- rep(NA_character_, n)
  k <- 0L
  # The writer guard's marker: hr_store_put() refuses to run while an arm, a
  # step it runs or the scorer runs (store_guard(), core-store-file.R).
  .hr_fn_frame <- TRUE
  with_private_rng(seed, {
    for (i in sel) {
      id <- reference$ids[[i]]
      labelled <- has_label(reference$labels[[i]])
      for (arm in arms) {
        seen <- list()
        for (r in seq_len(runs)) {
          k <- k + 1L
          child <- hr_trace(run_id = sprintf("%s:%d", parent$run_id, k),
                            # The split is recorded so that a report with a
                            # registration can tell an item that is not
                            # evidence from one removed after scoring
                            # (report_registered_items()).
                            meta = list(recipe = arm$name, item = id,
                                        cluster = reference$cluster[[i]],
                                        split = reference$split[[i]], run = r),
                            governor = bench_governor(parent))
          # Every sampled request of the run is the arm's own draw, so a
          # replay answers it with the reply this arm got, not another arm's
          # reply to the same request (see trace_draw_scope()).
          child$draw_scope <- arm$name
          ctx <- bench_ctx(client, child, r, id, arm)
          started <- proc.time()[["elapsed"]]
          # A refusal ends the run: it is a budget stop whatever the arm
          # would do next, and catching the signal spares the arm's later
          # requests, which would only be refused in turn.
          out <- tryCatch(list(value = plain_values(arm$run(reference$items[[i]], ctx))),
                          hr_budget_refused = function(e) list(error = e),
                          error = function(e) list(error = e))
          secs <- proc.time()[["elapsed"]] - started
          where <- sprintf("item '%s', arm '%s', run %d", id, arm$name, r)
          # A reader's pre-flight check stops it before any request with an
          # error that names the limit (gr_call_cap, gr_cost_cap), not with a
          # refusal. In a hand-written arm nothing catches it, as gr_arm()
          # does, so it is a budget stop here too, not an error.
          capped <- inherits(out$error, c("gr_call_cap", "gr_cost_cap"))
          stopped <- length(child$refusals) || capped ||
            inherits(out$error, "hr_budget_refused")
          if (capped && !length(child$refusals)) {
            trace_note(child, "budget.preflight", list(
              limit = as_chr1(out$error$limit,
                              if (inherits(out$error, "gr_cost_cap")) "cost" else "calls"),
              message = conditionMessage(out$error)))
          }
          scored <- if (stopped) {
            list(correct = FALSE, outcome = NA_character_, failure_kind = "budget_stop")
          } else if (!is.null(out$error)) {
            trace_note(child, "bench.error", list(message = conditionMessage(out$error)))
            list(correct = FALSE, outcome = NA_character_, failure_kind = "error")
          } else {
            score_output(scorer, reference$items[[i]], out$value, reference$labels[[i]], where,
                         labelled = labelled)
          }
          # With no label a run can be neither right nor wrong. Scoring its
          # failures FALSE would let an unlabelled item count only against
          # an arm, so they are NA too; the failure_kind stays for the audit.
          if (!labelled) scored$correct <- NA
          # A reader that meets a limit can stop on its own and return a
          # partial result, which the scorer calls a budget stop; the run's
          # trace says which limit it met either way.
          if (identical(scored$failure_kind, "budget_stop")) {
            stop_limit[k] <- as_chr1(child$stop_reason,
                                     as_chr1(out$error$limit, preflight_limit(child)))
          }
          bench_fold(parent, child)
          sig <- draw_signature(child)
          dup <- draw_duplicate(sig, seen, runs)
          if (!is.na(dup)) {
            gr_abort(sprintf(paste0(
              "Arm '%s' did not make distinct draws: on %s, %s. Repeated runs answered from one ",
              "stored reply are copies, not draws. Send every request of the arm at the run's draw ",
              "(ctx$call() and stages given trace = ctx$trace do, unless a request names a fixed ",
              "draw_index), and record enough draws for a replay."),
              arm$name, where, dup), class = "hr_duplicate_draw")
          }
          seen[[length(seen) + 1L]] <- sig
          cost <- hr_trace_cost(child)
          col$cluster[k] <- reference$cluster[[i]]
          col$item[k] <- id
          col$arm[k] <- arm$name
          col$run[k] <- r
          col$split[k] <- reference$split[[i]]
          col$correct[k] <- scored$correct
          col$outcome[k] <- scored$outcome
          col$failure_kind[k] <- scored$failure_kind
          col$tokens_in[k] <- token_count(child$tokens_in)
          col$tokens_out[k] <- token_count(child$tokens_out)
          col$tokens_reasoning[k] <- sum_step_tokens(child$steps, "reasoning")
          col$tokens_cached[k] <- sum_step_tokens(child$steps, "cached_input")
          col$usd[k] <- if (nrow(cost)) sum(cost$usd) else 0
          col$usd_provenance[k] <- usd_provenance(child$steps)
          col$seconds[k] <- round(secs, 3)
          col$draw_index[k] <- r
          col$ledger_id[k] <- child$run_id
          col$self_judged[k] <- self_judged(child, scorer$judge_model)
          # A request that failed before it sent a token costs nothing whatever
          # its model (hr_trace_cost()), so a missing price on its model leaves
          # the cost known and is not counted as unpriced.
          billed <- !(cost$priced %in% FALSE & cost$usd %in% 0)
          prices <- price_summary(cost$model[billed])
          pr$priced[k] <- prices$priced
          pr$as_of[k] <- prices$as_of
          pr$certain[k] <- prices$certain
          traces[[k]] <- child
        }
      }
    }
  })
  out <- as.data.frame(col, stringsAsFactors = FALSE)
  # A judge that failed admission is a triage tool: none of its scores is
  # reportable accuracy (hr_scorer_judge(admission =)).
  out$reportable <- out$split != "dev" & !isFALSE(provenance$admitted)
  out$priced <- pr$priced
  out$as_of <- pr$as_of
  out$certain <- pr$certain
  out <- bench_param_columns(out, arms)
  warn_budget_stops(out, stop_limit, governor, from_options)
  warn_judge_family(traces, scorer$judge_model)
  names(traces) <- out$ledger_id
  # What an earlier version made of the same reference and arms, for a check in
  # another session against what that version saved. NULL when it is the same.
  arms_was <- Filter(length, lapply(arms, function(a) hash_earlier(a$hash)))
  now <- reference_hash(reference)
  before <- c(list(reference = setdiff(c(now, hash_earlier(now)), reference$hash)),
              if (length(arms_was)) list(arms = arms_was))
  out <- structure(out, class = c("hr_bench", "data.frame"),
            arms = data.frame(
              arm = names(arms),
              version = vapply(arms, function(a) a$version, character(1)),
              hash = vapply(arms, function(a) a$hash, character(1)),
              derived_from = vapply(arms, function(a) as_chr1(a$derived_from, NA_character_),
                                    character(1)),
              stringsAsFactors = FALSE, row.names = NULL),
            reference_hash = reference$hash, hashes_before = if (length(unlist(before))) before,
            runs = runs, split = split, seed = seed,
            scorer = scorer$name, scorer_provenance = provenance, trace = parent,
            traces = traces)
  attr(out, "reference_int64_hash") <- reference_int64_hash(reference)
  out
}

#' Whether a benchmark scored the reference with the hash `h`, or ran the arm
#' `arm` with it: by the hash on record, or by the others its content has, which
#' the benchmark carries. One that carries none may be from an earlier version,
#' so the hash that version gave the content of `h` counts too. Two earlier
#' hashes are never compared: two values that now differ can share one. `given`
#' has the hashes of what was given with 64-bit integers, before they were made
#' ordinary numbers: only an earlier version recorded one of those.
#' @noRd
bench_has_hash <- function(bench, h, arm = NULL, given = NULL) {
  before <- attr(bench, "hashes_before", exact = TRUE)
  if (is.null(arm)) {
    own <- attr(bench, "reference_hash", exact = TRUE)
    before <- before[["reference"]]
  } else {
    tab <- attr(bench, "arms", exact = TRUE)
    own <- tab$hash[match(arm, tab$arm)]
    before <- before[["arms"]][[arm]]
  }
  any(h %in% c(own, before)) || any(own %in% given) || (!length(before) && any(own %in% hash_earlier(h)))
}

#' The limit a reader's pre-flight check named when it stopped a run before
#' any request: the last "budget.preflight" note on the run's trace, or
#' "unknown".
#' @noRd
preflight_limit <- function(trace) {
  for (st in rev(trace$steps)) {
    if (identical(as_chr1(st$label, ""), "budget.preflight")) {
      return(as_chr1(st$detail$limit, "unknown"))
    }
  }
  "unknown"
}

#' Warn when the benchmark's limits stopped runs. The warning names how many
#' runs stopped, which limits stopped them, how many of them count against
#' an arm (not those on the dev split, on items with no label or under a judge
#' that failed admission), and the first run that stopped. When the limits came from hr_options(), it gives
#' the values of the options behind the limits that stopped runs, and, when
#' one of them is a limit on the whole run, how to set it for the benchmark.
#' @noRd
warn_budget_stops <- function(rows, stop_limit, governor, from_options) {
  hit <- which(rows$failure_kind == "budget_stop")
  if (!length(hit)) return(invisible(NULL))
  why <- ifelse(is.na(stop_limit[hit]), "unknown", stop_limit[hit])
  limits <- table(factor(why, levels = unique(why)))
  counted <- sum(rows$reportable[hit] & !is.na(rows$correct[hit]))
  # A row that is not reportable is on the dev split, or its judge failed
  # admission; one with no label is not counted whatever its judge.
  unlabelled <- is.na(rows$correct[hit])
  dev <- rows$split[hit] %in% "dev"
  triage <- !rows$reportable[hit] & !dev & !unlabelled
  others <- c(if (any(dev | unlabelled)) "on the dev split or on items with no label",
              if (any(triage)) "not reportable because the judge failed admission")
  first <- hit[1L]
  msg <- sprintf("%d of %d runs were stopped by the benchmark's limits (%s). ",
                 length(hit), nrow(rows),
                 paste(sprintf("%s: %d", names(limits), as.integer(limits)), collapse = ", "))
  msg <- paste0(msg, if (counted == length(hit)) {
    "All of them are counted wrong in the accuracy, intervals and comparisons."
  } else {
    sprintf(paste0("%d of them are counted wrong in the accuracy, intervals and comparisons; ",
                   "the others are %s."), counted, paste(others, collapse = ", or "))
  })
  msg <- paste0(msg, sprintf(" The first was item '%s', arm '%s', run %d.",
                             rows$item[first], rows$arm[first], rows$run[first]))
  if (from_options) {
    option <- c(calls = "max_calls", cost = "max_cost_usd", tokens = "max_tokens_total",
                output = "max_output_tokens", model = "allowed_models",
                unpriced = "allow_unpriced")
    named <- unique(unname(option[intersect(names(limits), names(option))]))
    if (!length(named)) named <- c("max_calls", "max_cost_usd", "max_tokens_total")
    shown <- vapply(named, function(o) {
      v <- governor[[o]]
      v <- if (is.null(v)) "none" else if (is.numeric(v)) {
        if (is.finite(v)) format(v, scientific = FALSE) else "none"
      } else paste(as.character(v), collapse = ", ")
      sprintf("%s %s", o, v)
    }, character(1))
    msg <- paste0(msg, sprintf(" The limits came from hr_options() (%s).",
                               paste(shown, collapse = "; ")))
    if (any(named %in% c("max_calls", "max_cost_usd", "max_tokens_total"))) {
      msg <- paste0(msg, paste0(" Its call, spending and token limits are set for one run of ",
                                "a reader; pass `governor = hr_governor(...)` with limits for ",
                                "the whole benchmark."))
    }
  }
  gr_warn(msg, class = "hr_budget_stopped")
}

#' The governor one arm run is held to: the benchmark's, less the calls,
#' dollars and tokens the runs before it used.
#' @noRd
bench_governor <- function(parent) fork_governor(parent)

#' The context an arm run is given. Built in its own function, so the `call`,
#' `call_json`, `judge` and `note` shortcuts keep this run's trace and draw
#' however long the arm holds them.
#'
#' The run's trace carries the run's draw index (hr_benchmark() has already
#' set the arm's name as its draw scope), so a stage or a judge the arm calls
#' with `trace = ctx$trace` sends every request as the run's draw (see
#' trace_draw_index()). Given only to `call`, a gr_read() inside the arm sent
#' draw 0, and under a cache the arm was refused for repeating a draw.
#' @noRd
bench_ctx <- function(client, trace, run, item_id, arm) {
  trace_writable(trace)
  trace$draw_index <- run
  list(client = client, trace = trace, governor = trace$governor, draw_index = run,
       item_id = item_id, arm = arm$name, run = run, params = arm$params,
       call = function(messages, ...) {
         hr_call(client, messages, ..., trace = trace, draw_index = run)
       },
       call_json = function(messages, schema, ...) {
         bench_call_json(client, messages, schema, ..., trace = trace, draw_index = run)
       },
       # hr_judge() given the run's trace is a step of the run: its requests go
       # out at the run's draw, count against the run's governor and are
       # folded into the run's trace, so they are in the run's usd once.
       judge = function(candidates, ...) {
         hr_judge(candidates, client, ..., trace = trace)
       },
       # A signal on the run's trace, about this item, which hr_signals()
       # reads back from the benchmark with the arm, run and item joined.
       note = function(name, value, refs = NULL) {
         hr_signal(name, value, trace = trace, item_id = item_id, refs = refs)
       },
       # For a step that keeps a trace of its own: what the run has left, and
       # a way to add what the step used.
       left = trace_shares(trace)$left, add_trace = trace_shares(trace)$add_trace,
       # What the steps of one run must agree on (see hr_flow()).
       once = run_once())
}

#' A structured call for an arm: the parsed reply when the request succeeded
#' and the reply meets `schema`, else a failed gr_result, which a scorer reads
#' as an error (see output_failure()). A reply that came back but does not
#' meet the schema is that reply's result, marked failed, with the reason.
#' @noRd
bench_call_json <- function(client, messages, schema, ...) {
  res <- gr_call_json(client, messages, schema = schema, ...)
  if (isTRUE(res$ok)) return(res$value)
  out <- res$result
  if (isTRUE(out$ok)) {
    out$ok <- FALSE
    out$error <- sprintf("The reply does not meet the schema: %s",
                         as_chr1(res$problem, "it is not a JSON object"))
  }
  out
}

#' Fold one arm run's trace into the benchmark's, with each folded step
#' naming the run it came from.
#' @noRd
bench_fold <- function(parent, child) {
  from <- length(parent$steps)
  trace_absorb(parent, child)
  n <- length(parent$steps)
  if (n > from) {
    idx <- seq.int(from + 1L, n)
    parent$steps[idx] <- lapply(parent$steps[idx], function(st) {
      st$ledger_id <- child$run_id
      st
    })
  }
  invisible(NULL)
}

#' Where the token counts behind a run's cost came from: the least direct
#' source among the requests it paid for.
#' @noRd
usd_provenance <- function(steps) {
  paid <- Filter(function(s) !isTRUE(s$cached), request_steps(steps))
  if (!length(paid)) return("none")
  prov <- vapply(paid, function(s) as_chr1(s$tokens$provenance, NA_character_), character(1))
  if (anyNA(prov)) return(NA_character_)
  if (any(prov == "estimated")) return("estimated")
  if (any(prov == "counted")) return("counted")
  "reported"
}

#' What tells one run's model requests apart from another run's: for each
#' request, a hash of its model, prompt and draw index, whether a cache or a
#' recording answered it, whether it kept a replay key (a replay drops it for a
#' repeat after its replies ran out and for a reply found by the old key),
#' and the provider's response id.
#' @noRd
draw_signature <- function(trace) {
  req <- Filter(function(s) !identical(s$kind, "embedding"), request_steps(trace$steps))
  list(
    sig = vapply(req, function(s) {
      hr_hash(list(model = as_chr1(s$model, NA_character_), prompt = s$prompt,
                   draw = as_int1(s$params[["draw_index", exact = TRUE]], 0L)))
    }, character(1)),
    cached = vapply(req, function(s) isTRUE(s$cached), logical(1)),
    keyed = vapply(req, function(s) is.character(s$replay_key), logical(1)),
    response_id = vapply(req, function(s) as_chr1(s$response_id, NA_character_), character(1)))
}

#' Whether a run was graded by a judge on its own model: TRUE when
#' `judge_model` is the model or served model of one of the run's model
#' requests, FALSE when the run has requests with a known model and none is,
#' NA when there is no judge model or no known model to compare. The requests
#' of a judge the run called with its trace (hr_judge(trace =)) are left out:
#' they judged the run's answers, they did not make them.
#' @noRd
self_judged <- function(trace, judge_model) {
  jm <- as_chr1(judge_model, NA_character_)
  if (is.na(jm) || !nzchar(jm)) return(NA)
  seen <- run_models(trace)
  if (!length(seen)) return(NA)
  jm %in% seen
}

#' The models and served models of a run's own chat requests, leaving out
#' the requests of a judge the run called with its trace.
#' @noRd
run_models <- function(trace) {
  req <- Filter(function(s) !identical(s$kind, "embedding") && is.null(s$judge),
                request_steps(trace$steps))
  seen <- unlist(lapply(req, function(s) {
    c(as_chr1(s$model, NA_character_), as_chr1(s$served_model, NA_character_))
  }), use.names = FALSE)
  unique(seen[!is.na(seen) & nzchar(seen)])
}

#' Warn once when a judge grades runs made by another model of its own
#' family. A judge may favour models of its own family, so a same-family
#' judge is a weaker check than one from another
#' family. Runs judged by their own model are left to `self_judged`.
#' @noRd
warn_judge_family <- function(traces, judge_model) {
  jm <- as_chr1(judge_model, NA_character_)
  if (is.na(jm) || !nzchar(jm)) return(invisible(NULL))
  fam <- model_family(jm)
  if (is.na(fam)) return(invisible(NULL))
  seen <- setdiff(unique(unlist(lapply(traces, run_models), use.names = FALSE)), jm)
  same <- seen[vapply(seen, function(m) identical(model_family(m), fam), logical(1))]
  if (!length(same)) return(invisible(NULL))
  gr_warn(sprintf(paste0("The judge '%s' is from the %s family, as are the judged models %s. ",
                         "A judge from another family is a stronger check: judges agree with ",
                         "their own family more than people do. Report the judge's family, or ",
                         "validate it on human labels with hr_judge_validate()."),
                  jm, fam, paste(sprintf("'%s'", utils::head(same, 5)), collapse = ", ")),
          class = "hr_judge_same_family")
  invisible(same)
}

#' Whether a label holds any value that is not NA or blank text.
#' @noRd
has_label <- function(label) {
  v <- unlist(label, use.names = FALSE)
  length(v) > 0L && !all(is.na(blank_label_na(v)))
}

#' Why a run is a copy of an earlier run of the same arm on the same item, or
#' NA when it is not.
#' @noRd
draw_duplicate <- function(sig, seen, runs) {
  if (runs < 2L || !length(sig$sig)) return(NA_character_)
  if (any(sig$cached & !sig$keyed)) {
    return(paste0("a recorded reply was served without its own draw key (a repeat after ",
                  "the recording ran out of draws, or a recording without per-draw keys)"))
  }
  if (!length(seen)) return(NA_character_)
  prev_sig <- unlist(lapply(seen, `[[`, "sig"), use.names = FALSE)
  if (any(sig$cached & sig$sig %in% prev_sig)) {
    return(paste0("a request was answered from the cache entry or recording of the same ",
                  "request and draw index in an earlier run"))
  }
  ids <- sig$response_id[!is.na(sig$response_id)]
  prev_ids <- unlist(lapply(seen, `[[`, "response_id"), use.names = FALSE)
  if (length(ids) && any(ids %in% prev_ids[!is.na(prev_ids)])) {
    return("a reply had the same response id as a reply in an earlier run")
  }
  NA_character_
}

#' @rdname hr_benchmark
#' @export
print.hr_bench <- function(x, ...) {
  # A subset without the scored columns is an ordinary table.
  need <- c("cluster", "item", "arm", "correct", "failure_kind", "usd", "reportable")
  if (!all(need %in% names(x))) {
    print(structure(x, class = "data.frame"), ...)
    return(invisible(x))
  }
  df <- as.data.frame(unclass(x)[c("item", "arm", "correct", "failure_kind", "usd",
                                   "reportable")], stringsAsFactors = FALSE)
  # Counted from the rows, as the arms and items are: some rows of a benchmark
  # keep the attributes of all of it.
  runs <- if (is.null(x$run)) attr(x, "runs") %||% 0L else length(unique(x$run))
  cat(sprintf("<hr_bench> %d arm(s) x %d item(s) in %d cluster(s) x %s run(s)",
              length(unique(df$arm)), length(unique(x$item)), length(unique(x$cluster)),
              format(runs)))
  if (!is.null(attr(x, "split"))) cat(sprintf("; split %s", paste(attr(x, "split"),
                                                                  collapse = ", ")))
  if (!is.null(attr(x, "scorer"))) cat(sprintf("; scorer %s", attr(x, "scorer")))
  cat("\n")
  if (!nrow(df)) return(invisible(x))
  arms <- unique(df$arm)
  # Mean over runs within each item, then over items; an item whose runs
  # are all NA (it has no label) is left out rather than counted.
  accuracy <- function(d) {
    if (!nrow(d)) return("-")
    per_item <- tapply(d$correct, d$item, function(v) if (all(is.na(v))) NA_real_
                                                    else mean(v, na.rm = TRUE))
    if (all(is.na(per_item))) "-" else sprintf("%.3f", mean(per_item, na.rm = TRUE))
  }
  # Rows not reportable are dev rows, or rows a judge that failed admission
  # scored (triage). A table without `split` counts them all as dev.
  df$is_dev <- !df$reportable & (if ("split" %in% names(x)) x$split %in% "dev" else TRUE)
  df$is_triage <- !df$reportable & !df$is_dev
  any_dev <- any(df$is_dev)
  any_triage <- any(df$is_triage)
  tab <- do.call(rbind, lapply(arms, function(a) {
    d <- df[df$arm == a, , drop = FALSE]
    usd <- sum(d$usd)
    # Dev rows tune the arms; their accuracy is kept out of the main column,
    # and so is the accuracy of rows scored by a judge that failed admission.
    row <- data.frame(arm = a, accuracy = accuracy(d[d$reportable, , drop = FALSE]),
                      stringsAsFactors = FALSE)
    if (any_dev) row$dev <- accuracy(d[d$is_dev, , drop = FALSE])
    if (any_triage) row$triage <- accuracy(d[d$is_triage, , drop = FALSE])
    cbind(row, data.frame(
               runs = nrow(d),
               wrong = sum(d$failure_kind %in% "wrong"),
               failed = sum(!is.na(d$failure_kind) &
                              !d$failure_kind %in% c("wrong", "budget_stop")),
               budget_stop = sum(d$failure_kind %in% "budget_stop"),
               usd = if (is.na(usd)) "unknown" else sprintf("%.4f", usd),
               stringsAsFactors = FALSE))
  }))
  print(tab, row.names = FALSE, right = FALSE)
  # The month of the prices, or which models have none, under the table.
  tr <- attr(x, "trace")
  if (inherits(tr, "gr_trace")) {
    # The trace is of every run, whichever rows are left.
    all_runs <- length(attr(x, "traces"))
    whole <- if (all_runs && all_runs != nrow(x)) {
      sprintf(" of all %d runs of the benchmark, not of these rows alone", all_runs)
    } else ""
    cat(sprintf("  cost%s: %s\n", whole, format_trace_cost(tr)))
  }
  dev <- sum(df$is_dev)
  if (dev) {
    cat(sprintf(paste0("  %d row(s) on the dev split are not reportable; their accuracy is ",
                       "the dev column alone.\n"), dev))
  }
  if (any_triage) {
    prov <- attr(x, "scorer_provenance")
    why <- if (isFALSE(prov$admitted)) {
      sprintf("were scored by a judge that failed admission (admission %s)",
              substr(as_chr1(prov$admission_sha256, "unknown"), 1, 12))
    } else "outside the dev split are marked not reportable"
    cat(sprintf(paste0("  %d row(s) %s: their accuracy is triage, the triage column alone, ",
                       "and is not reportable.\n"), sum(df$is_triage), why))
  }
  cat(paste0("  Descriptive only: accuracy is the mean over runs within each item, then over ",
             "labelled items, with no interval.\n"))
  invisible(x)
}
