# core-registry-governor.R: the spending and call limits checked before each
# request.
#
# The limits used to be the readers' to check. Each reader asked
# trace_can_call() before a call, which compared what the run had spent so far
# with the limit and knew nothing of the call about to go out, so a run passed
# the limit by one request, and a call made by code that did not ask (a judge,
# an adjudicator, a script of the user's own) was not limited at all. A model
# with no registered price added nothing to the spend, so the spending limit
# never fired for it. Now the call path asks the governor before every request
# leaves, with what that request could cost at worst, and a request that would
# pass a limit is not sent.

#' Limits on what a run may send
#'
#' A governor holds the limits that every request a run makes is checked
#' against before it is sent: how many calls the run may make, what it may
#' spend, the largest output cap one request may carry, and which models it
#' may call. [hr_call()], and every reader, judge, adjudication, segmenter and
#' embeddings request in the package, goes through the same check, so a limit
#' holds whether or not the code that makes the call looks at it.
#'
#' The governor prices the entire prompt at the highest registered input
#' rate, including cache reads and writes. It adds the cost of the output
#' cap actually sent, including a higher cap for a reasoning model when
#' applicable (see [hr_call()]). The prompt count includes the JSON schema, the
#' definitions of the tools offered and the extra
#' body fields the request carries, a few tokens for each message's framing,
#' and `safety_margin` (see [hr_options()]) on top. It refuses one that would
#' take the run past `max_cost_usd`, so a run ends at or under the limit. That
#' bound rests on two things the governor
#' cannot see: that a provider stops a reply at its cap (a
#' [hr_mock_client()] or [hr_backend_client()] handler that returns more is
#' charged for what it returned), and that the provider counts the prompt
#' within the margin of the local tokenizer. A provider that reports more
#' prompt tokens than that, or a tokenizer far from the provider's (the
#' `"heuristic"` one, say), can leave a run a little over the limit. With
#' `parallel = TRUE` the excess grows with the batch: its requests are
#' admitted together, before any of them has shown what it costs, so a
#' provider that bills each one above its estimate takes the run over by that
#' much for every item of the batch. Leave room under the limit, or read
#' with `parallel = FALSE`, when the estimate may be low. A run
#' whose requests leave their output cap at the model's limit is stopped while
#' it still has headroom that a smaller cap would have used.
#'
#' A refused request is not sent and is not a call: it adds nothing to the
#' trace's `calls`, steps or spend. It comes back from [hr_call()] as a
#' failed [gr_result] with `refused = TRUE` and an error that names the limit,
#' and `hr_call()` signals a condition of class `hr_budget_refused`, which a
#' caller can catch with `withCallingHandlers()` or `tryCatch()` to stop instead. The
#' trace records the refusal in `refusals`, sets `budget_stop` and names the
#' limit in `stop_reason`: `"calls"`, `"cost"`, `"tokens"` (the token
#' ceiling), `"output"` (the per-call ceiling), `"model"` (not an allowed
#' model), `"unpriced"`, `"steps"` (the loop-step limit) or `"wall_clock"`
#' (the time limit). A request [hr_request_stop()] kept from being sent is
#' recorded the same way, as `"stopped"`.
#'
#' A text-generation model with no registered price cannot be held to a
#' spending limit. harnessr ships no prices, so by default
#' (`allow_unpriced = TRUE`) a request to one is sent while `max_cost_usd` is a
#' finite number, and the trace prices it at `NA`, never 0. The first such
#' request to each model in a session warns, with class `hr_unpriced_model`,
#' that the spending limit does not cover the model until you set its prices
#' with [hr_register_model()] or [hr_load_models()]. `max_calls`,
#' `max_tokens_total` and the other limits still apply: `max_tokens_total` is
#' the limit that bounds such a run, since the spending limit cannot. With
#' `allow_unpriced = FALSE` the request is refused instead (a condition of
#' class `hr_unpriced_model` as well as `hr_budget_refused`), for a run in
#' which every request must be priced. An embedding model with no price is
#' neither refused nor warned about here; its requests count against
#' `max_calls` and add nothing to the spend, as [gr_read_many()] warns.
#' [hr_mock_client()] makes no paid requests, so it is never refused or warned
#' about as unpriced. A request an [hr_cache()] answers spends nothing
#' and is checked only against `max_calls`, `max_output_tokens` and
#' `allowed_models`.
#'
#' `max_tokens_total` holds the tokens of the run: the prompt and reply
#' tokens of every call the trace records, cache hits included, and the text
#' sent to be embedded. A request is refused when what the run has used plus
#' its own worst case (prompt as above, reply at its cap) would pass it.
#'
#' You attach a governor to a run with `hr_trace(governor = )`; it then
#' governs the requests recorded into that trace. A stage that keeps a trace
#' of its own and folds it into the one it is given ([gr_read_many()],
#' [gr_claims()], [gr_outline()] and [gr_synthesise()]) holds its requests to
#' that trace's governor, less the calls the given trace has already made and
#' what it has spent and used in tokens, so the governor's limits hold for
#' the run as a whole. Without a governor, `hr_options(max_calls =)` stays a
#' limit per document for [gr_read_many()] and per stage for the others. A
#' trace made without one, including those the package makes for itself,
#' reads the limits from [hr_options()] each time it checks, so changing an
#' option affects runs that are already going, as it always has. Limits are
#' counted over one trace. An [hr_call()] made with `trace = NULL` is checked
#' by itself, as if it were the whole run, so calls without a shared trace
#' have no total limit.
#'
#' @param max_calls Most requests the run may make, cache hits and embeddings
#'   requests included. `NULL` or `Inf` for no limit.
#' @param max_cost_usd Most the run may spend, in USD. `NULL` or `Inf` for no
#'   limit.
#' @param max_tokens_total Most tokens the run may use, prompts, replies and
#'   embedded text together. `NULL` or `Inf` for no limit.
#' @param max_output_tokens Largest output cap one request may be sent with.
#'   A request with a larger cap is refused, not cut down. `NULL` or `Inf`
#'   for no limit.
#' @param allowed_models Character vector of the model ids the run may call
#'   (chat and embedding models alike), or `NULL` for any.
#' @section A reserve for the closing call:
#' A reader that works in rounds (the `iterative` reader's steps, the
#' `map_reduce` reader's chunks) makes its answer in one last request. When
#' the rounds use up `max_calls` or `max_cost_usd`, that request is refused,
#' and the rounds already paid for end as not found. `reserve_calls` and
#' `reserve_usd` hold part of each limit back for such a request. An ordinary
#' request is refused once it would reach into the reserve: with
#' `max_calls = 10` and `reserve_calls = 1`, ordinary requests stop at 9
#' calls. A request marked as closing may spend the reserve, up to the limit
#' itself.
#'
#' The code that sends a request marks it closing with
#' `hr_call(closing = TRUE)`. The readers mark their final request: the
#' `iterative` reader's final answer (`iterative.final`), the `map_reduce`
#' reader's last merge (`reduce`), the answer request of the
#' `hierarchical`, `skim`, `preview` and `rerank` readers and of the `refine`
#' reader under `refine_state = "ledger"`, and the `ensemble` reader's
#' adjudication. The `stuff` and `retrieve` readers make one model call each,
#' and the `refine` reader's last revision is its answer otherwise; they mark
#' none. In an ensemble each member's closing
#' request may spend the reserve too, so hold back one call per member and
#' one for the adjudication. You set the reserve; nothing a model returns
#' changes it or marks a request.
#'
#' Both reserves default to 0, which holds nothing back: requests, refusals
#' and cache keys are then the same as with no reserve. A
#' reserve larger than its limit is refused with an error of class
#' `hr_bad_reserve`. A reserve with no limit to hold back from (`max_calls`
#' or `max_cost_usd` `NULL`) has no effect. The requests of a parallel batch
#' are ordinary: each worker's share is taken from what is left outside the
#' reserve. Two governors combined (a judge's own and the run's) hold an
#' ordinary request to the lower of the two limits less their reserves, and a
#' closing request to the lower of the two limits.
#'
#' @param allow_unpriced `TRUE` to send requests to models with no registered
#'   price under a spending limit, with a warning once per model per session;
#'   `FALSE` to refuse them.
#' @param reserve_calls Calls held back from `max_calls` for closing requests,
#'   a whole number of 0 or more, at most `max_calls`. 0 holds none back.
#' @param reserve_usd Dollars held back from `max_cost_usd` for closing
#'   requests, 0 or more, at most `max_cost_usd`. 0 holds none back.
#' @param max_steps Loop steps the run may take, a whole number of 1 or more,
#'   counted by [hr_governor_tick()]; `NULL` or `Inf` for no limit. Not read
#'   from the options: a step is a turn of an agent loop, which sets it from
#'   its run configuration.
#' @param max_wall_clock_s Seconds the run may last from the start of its
#'   trace. Use a positive number, or `NULL` or `Inf` for no limit. The governor
#'   checks each request and loop step. On a cache miss it checks the time
#'   again before sending. A stage that keeps its own trace and folds it into
#'   the run's (a reader's documents, a judge) is held to the seconds the
#'   run has left when the stage starts, not to the whole limit again; its
#'   refusal message and printed governor say so and name the run's limit.
#'   Each item of a parallel batch is held to the seconds the run has left
#'   when the item starts. Not read from the options.
#' @return An object of class `hr_governor`: a list of the six limits, plus
#'   `reserve_calls` and `reserve_usd` when either is above 0, and
#'   `max_steps` and `max_wall_clock_s` when set.
#' @seealso [hr_options()] for the session defaults, [hr_trace()],
#'   [hr_register_model()] to give a model its prices,
#'   `vignette("runs")`, section "A governor for one run"
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "ok")
#' tr <- hr_trace(governor = hr_governor(max_calls = 2))
#' vapply(1:3, function(i) hr_call(cl, "hi", trace = tr)$ok, logical(1))
#' tr$calls
#' tr$stop_reason
#'
#' # A request whose worst case would pass the spending limit is not sent.
#' # The limit needs a price; this one is illustrative, so use your
#' # provider's current prices.
#' hr_register_model("my-priced-model", context_window = 128000, max_output = 4096,
#'                   input_usd = 2.5, output_usd = 10)
#' tr <- hr_trace(governor = hr_governor(max_cost_usd = 0.001))
#' res <- hr_call(cl, "hi", model = "my-priced-model", trace = tr)
#' res$refused
#' res$error
#'
#' # A reserve keeps one call for the closing request.
#' tr <- hr_trace(governor = hr_governor(max_calls = 3, reserve_calls = 1))
#' vapply(1:3, function(i) hr_call(cl, "hi", trace = tr)$ok, logical(1))
#' hr_call(cl, "answer", trace = tr, closing = TRUE)$ok
#' tr$calls
hr_governor <- function(max_calls = hr_options("max_calls"),
                        max_cost_usd = hr_options("max_cost_usd"),
                        max_tokens_total = hr_options("max_tokens_total"),
                        max_output_tokens = hr_options("max_output_tokens"),
                        allowed_models = hr_options("allowed_models"),
                        allow_unpriced = hr_options("allow_unpriced"),
                        reserve_calls = hr_options("reserve_calls"),
                        reserve_usd = hr_options("reserve_usd"),
                        max_steps = NULL, max_wall_clock_s = NULL) {
  plain_args()
  # The same checks as the options, so a governor cannot hold a limit the
  # options would refuse.
  gov <- structure(list(max_calls = check_option("max_calls", max_calls),
                        max_cost_usd = check_option("max_cost_usd", max_cost_usd),
                        max_tokens_total = check_option("max_tokens_total", max_tokens_total),
                        max_output_tokens = check_option("max_output_tokens", max_output_tokens),
                        allowed_models = check_option("allowed_models", allowed_models),
                        allow_unpriced = check_option("allow_unpriced", allow_unpriced)),
                   class = "hr_governor")
  rc <- check_option("reserve_calls", reserve_calls)
  ru <- check_option("reserve_usd", reserve_usd)
  check_reserve(rc, gov$max_calls, c("reserve_calls", "max_calls"), "gr_bad_setting")
  check_reserve(ru, gov$max_cost_usd, c("reserve_usd", "max_cost_usd"), "gr_bad_setting")
  # Only when set, so a governor without a reserve, and a trace that saves
  # one, are what they were before the reserve existed.
  if (rc > 0) gov$reserve_calls <- rc
  if (ru > 0) gov$reserve_usd <- ru
  # The same for the loop limits: a governor without them is unchanged.
  gov$max_steps <- check_run_limit(max_steps, "max_steps", whole = TRUE)
  gov$max_wall_clock_s <- check_run_limit(max_wall_clock_s, "max_wall_clock_s")
  gov
}

#' A loop limit: NULL or Inf for none, else one number above 0, whole when
#' `whole` is TRUE. Returns NULL for no limit, so the field is left out.
#' @noRd
check_run_limit <- function(x, name, whole = FALSE) {
  if (is.null(x) || (is.numeric(x) && length(x) == 1L && identical(x, Inf))) return(NULL)
  ok <- is.numeric(x) && length(x) == 1L && !is.na(x) && is.finite(x) && x > 0 &&
    (!whole || x == round(x))
  if (!ok) {
    gr_abort(sprintf("`%s` must be NULL, Inf or a single %s above 0.", name,
                     if (whole) "whole number" else "number"),
             class = "gr_bad_setting")
  }
  as.numeric(x)
}

#' Refuse a reserve larger than the limit it is held back from, with class
#' `hr_bad_reserve` and `cls`. A limit that is not set holds no reserve, so
#' any reserve passes. `what` names the reserve and the limit.
#' @noRd
check_reserve <- function(reserve, limit, what, cls) {
  lim <- finite_limit(limit)
  if (!is.null(lim) && reserve > lim) {
    gr_abort(sprintf(paste0("%s (%s) is larger than %s (%s); a reserve is held back from ",
                            "its limit, so it can be at most the limit."),
                     what[1], limit_text(reserve), what[2],
                     limit_text(lim)),
             class = c("hr_bad_reserve", cls))
  }
  invisible(reserve)
}

#' What a governor holds back for closing requests from one limit: its
#' reserve, at most the limit itself; 0 without one.
#' @noRd
governor_hold <- function(gov, field, limit) {
  r <- as_num1(gov[[field]], 0)
  if (!is.finite(r) || r <= 0 || is.null(limit)) return(0)
  min(r, limit)
}

#' @export
print.hr_governor <- function(x, ...) {
  lim <- function(v, unit = "") if (is.null(v) || !is.finite(v)) "none" else
    paste0(unit, limit_text(v))
  cat("<hr_governor>\n")
  cat(sprintf("  max_calls:         %s\n", lim(x$max_calls)))
  cat(sprintf("  max_cost_usd:      %s\n", lim(x$max_cost_usd, "$")))
  cat(sprintf("  max_tokens_total:  %s\n", lim(x$max_tokens_total)))
  cat(sprintf("  max_output_tokens: %s\n", lim(x$max_output_tokens)))
  cat(sprintf("  allowed_models:    %s\n",
              if (is.null(x$allowed_models)) "any" else paste(x$allowed_models, collapse = ", ")))
  cat(sprintf("  allow_unpriced:    %s\n", isTRUE(x$allow_unpriced)))
  if (!is.null(x$reserve_calls)) cat(sprintf("  reserve_calls:     %s\n", lim(x$reserve_calls)))
  if (!is.null(x$reserve_usd)) cat(sprintf("  reserve_usd:       %s\n", lim(x$reserve_usd, "$")))
  if (!is.null(x$max_steps)) cat(sprintf("  max_steps:         %s\n", lim(x$max_steps)))
  if (!is.null(x$max_wall_clock_s)) {
    # A stage's governor holds what the run had left (fork_governor()); say
    # so, and name the run's own limit, so the remainder is not read as it.
    run <- finite_limit(attr(x, "run_wall_clock_s", exact = TRUE))
    cat(sprintf("  max_wall_clock_s:  %s%s\n",
                if (wall_clock_spent(x)) "0" else lim(x$max_wall_clock_s),
                if (is.null(run)) "" else
                  sprintf(" (what was left of the run's %s)", limit_text(run))))
  }
  invisible(x)
}

#' The governor a trace's requests are checked against: the one attached to
#' it, or one read from the options now.
#' @noRd
trace_governor <- function(trace) {
  gov <- if (inherits(trace, "gr_trace")) trace[["governor"]]
  if (inherits(gov, "hr_governor")) return(gov)
  governor_of_options()
}

#' A governor whose limits are all those of the options, and that says so.
#' @noRd
governor_of_options <- function() {
  capped <- c("max_calls", "max_cost_usd", "max_tokens_total", "max_output_tokens")
  governor_set_by(hr_governor(), stats::setNames(sprintf("hr_options(%s =)", capped), capped))
}

#' Note on a governor what set its limits, `by`, named by limit, for the
#' message of a refusal. An attribute, as `run_wall_clock_s` is, so that the
#' fields of a saved governor are unchanged. The other layers set the attribute
#' on the governors they make from an argument of their own, or on the
#' `max_usd` and `max_tokens` they give hr_tool_loop(). A limit no setting
#' raises is noted as "fixed by" what fixed it.
#' @noRd
governor_set_by <- function(gov, by) {
  was <- attr(gov, "set_by", exact = TRUE)
  attr(gov, "set_by") <- c(by, was[setdiff(names(was), names(by))])
  gov
}

#' What a person raises to let a request pass a limit of a governor.
#' @noRd
limit_setting <- function(gov, limit) {
  by <- attr(gov, "set_by", exact = TRUE)
  if (limit %in% names(by)) return(by[[limit]])
  sprintf("%s in the run's hr_governor(), whose default is hr_options(%s =)", limit, limit)
}

#' How a refusal ends: what to raise, and `then` for what else would help. The
#' longest form needs a comma before `then`.
#' @noRd
limit_advice <- function(gov, limit, then = "") {
  by <- limit_setting(gov, limit)
  if (startsWith(by, "fixed by ")) return(sprintf("this limit is %s, and no setting raises it", by))
  known <- limit %in% names(attr(gov, "set_by", exact = TRUE))
  paste0("raise ", by, if (nzchar(then) && !known) ",", then)
}

#' A limit that is set, as a finite number, or NULL.
#' @noRd
finite_limit <- function(x) if (!is.null(x) && length(x) == 1L && is.finite(x)) x else NULL

#' What a run has counted against `max_cost_usd`: what it spent, plus what the
#' calls a replay answered from a recording cost when they were recorded.
#' @noRd
budget_spent <- function(trace) {
  if (!inherits(trace, "gr_trace")) return(0)
  as_num1(trace$spent_usd, 0) + as_num1(trace$replayed_usd, 0)
}

#' What a run has counted against `max_tokens_total`: the prompt and reply
#' tokens of its calls and the text it sent to be embedded.
#' @noRd
tokens_used <- function(trace) {
  if (!inherits(trace, "gr_trace")) return(0)
  as_num1(trace$tokens_in, 0) + as_num1(trace$tokens_out, 0) + as_num1(trace$embed_tokens, 0)
}

#' The governor a stage's own trace is held to when it folds into `parent`:
#' the parent's, with the calls the parent has made, what it has spent and
#' what it has used in tokens taken off the run's limits. NULL when the parent
#' has no governor, so the stage reads the options as it always has.
#'
#' `own` is a governor given for the stage itself. The stage is then held to
#' both, because its requests count against the parent's limits whichever of the
#' two it was started under.
#'
#' The calls taken off are the parent's `calls`, the count the governor checks
#' `max_calls` against (see governor_check()): every request recorded, cache
#' hits, replayed calls and embeddings requests included. `max_calls` used to
#' be left whole, so a stage under `hr_governor(max_calls = 2)` given a trace
#' that had already made 2 calls made a third.
#'
#' `gov` is the governor to take that off, by default the attached one. Give
#' trace_governor(parent) for a stage that is held to what is left of the
#' session's limits when none is attached.
#' @noRd
fork_governor <- function(parent, gov = if (inherits(parent, "gr_trace")) parent[["governor"]],
                          own = NULL) {
  if (!is.null(own)) return(governor_tighter(own, fork_governor(parent, gov)))
  if (!inherits(gov, "hr_governor")) return(NULL)
  cap <- finite_limit(gov$max_calls)
  if (!is.null(cap)) gov$max_calls <- max(cap - as_num1(parent$calls, 0), 0)
  limit <- finite_limit(gov$max_cost_usd)
  if (!is.null(limit)) gov$max_cost_usd <- max(limit - budget_spent(parent), 0)
  tokens <- finite_limit(gov$max_tokens_total)
  if (!is.null(tokens)) gov$max_tokens_total <- max(tokens - tokens_used(parent), 0)
  # The time limit runs from the start of the run's trace, and the stage's
  # trace starts now, so the stage is given what the run has left. With none
  # left it gets the smallest limit there is, which refuses its first request:
  # a limit must be above 0, and dropping it would switch the limit off.
  # The run's own limit is kept beside it as an attribute, for the refusal
  # message and print() to quote: not a field, so a saved governor is unchanged.
  left <- governor_time_left(parent)
  if (!is.null(left)) {
    attr(gov, "run_wall_clock_s") <- finite_limit(attr(gov, "run_wall_clock_s", exact = TRUE)) %||%
      gov$max_wall_clock_s
    gov$max_wall_clock_s <- max(left, .Machine$double.eps)
  }
  gov
}

#' Whether a governor's time limit is the smallest there is: the mark of a
#' stage that started when its run had no time left (fork_governor()).
#' @noRd
wall_clock_spent <- function(gov) {
  lim <- finite_limit(gov$max_wall_clock_s)
  !is.null(lim) && lim <= .Machine$double.eps
}

#' The message of a time-limit refusal. `late` is the seconds the trace has
#' lasted (governor_late()), `what` the thing not started ("request" or
#' "step"). A stage's governor holds what its run had left, so its message
#' says that, and names the run's limit when the governor carries it, and does
#' not quote the remainder as the limit that was set.
#' @noRd
wall_clock_message <- function(late, gov, label, what) {
  num <- limit_text
  run <- finite_limit(attr(gov, "run_wall_clock_s", exact = TRUE))
  verb <- if (identical(what, "step")) "started" else "sent"
  tail <- sprintf("so the '%s' %s was not %s; raise max_wall_clock_s", label, what, verb)
  of_run <- if (is.null(run)) "its max_wall_clock_s" else
    sprintf("the %s seconds it may last", num(run))
  if (wall_clock_spent(gov)) {
    return(sprintf("time limit reached: the run had no time left of %s when this stage started, %s",
                   of_run, tail))
  }
  if (!is.null(run)) {
    return(sprintf(paste0("time limit reached: the run had %s seconds left of %s when this ",
                          "stage started and the stage has lasted %s, %s"),
                   num(signif(gov$max_wall_clock_s, 3)), of_run, num(round(late)), tail))
  }
  sprintf("time limit reached: the run has lasted %s of the %s seconds it may, %s",
          num(round(late)), num(gov$max_wall_clock_s), tail)
}

#' The seconds a run has left of its `max_wall_clock_s`, measured from the
#' start of its trace: 0 when the limit is reached, NULL when there is no
#' limit, no governor attached or no start to measure from. For handing the
#' limit on to a trace that starts later (fork_governor()).
#' @noRd
governor_time_left <- function(trace) {
  gov <- if (inherits(trace, "gr_trace")) trace[["governor"]]
  if (!inherits(gov, "hr_governor")) return(NULL)
  lim <- finite_limit(gov$max_wall_clock_s)
  if (is.null(lim) || !inherits(trace$started, "POSIXct")) return(NULL)
  # A start ahead of the clock (the clock was set back, or the start set
  # forward) counts as no time used: the stage never gets more than the limit.
  took <- max(as.numeric(difftime(Sys.time(), trace$started, units = "secs")), 0)
  max(lim - took, 0)
}

#' A governor that holds a request to both `a` and `b`: the lower of each
#' limit (the loop limits `max_steps` and `max_wall_clock_s` included, so a
#' limit only `b` sets is kept), only the models both allow, and unpriced
#' models only when both allow them. Either may be NULL, and then the other is returned as it is.
#'
#' A reserve is combined so that an ordinary request is held to the lower of
#' the two limits less their reserves, and a closing request to the lower of
#' the two limits: the combined reserve is the difference.
#' @noRd
governor_tighter <- function(a, b) {
  if (!inherits(a, "hr_governor")) return(if (inherits(b, "hr_governor")) b)
  if (!inherits(b, "hr_governor")) return(a)
  out <- a
  by <- list()
  for (f in c("max_calls", "max_cost_usd", "max_tokens_total", "max_output_tokens",
              "max_steps", "max_wall_clock_s")) {
    lim <- c(finite_limit(a[[f]]), finite_limit(b[[f]]))
    if (length(lim)) out[f] <- list(min(lim))
    # What set the limit that is kept goes with it.
    from <- if (is.null(finite_limit(a[[f]])) || !identical(min(lim), finite_limit(a[[f]]))) b else a
    by[[f]] <- attr(from, "set_by", exact = TRUE)[f]
  }
  attr(out, "set_by") <- if (length(unlist(by))) unlist(unname(by))
  # The run's limit a remainder was taken from goes with the remainder kept.
  from <- if (identical(out$max_wall_clock_s, finite_limit(a$max_wall_clock_s))) a else b
  attr(out, "run_wall_clock_s") <- if (!is.null(out$max_wall_clock_s)) {
    attr(from, "run_wall_clock_s", exact = TRUE)
  }
  for (f in c("calls", "usd")) {
    lf <- if (f == "calls") "max_calls" else "max_cost_usd"
    rf <- paste0("reserve_", f)
    out[rf] <- list(NULL)
    full <- c(finite_limit(a[[lf]]), finite_limit(b[[lf]]))
    if (!length(full)) next
    ordinary <- c(if (!is.null(finite_limit(a[[lf]])))
                    finite_limit(a[[lf]]) - governor_hold(a, rf, finite_limit(a[[lf]])),
                  if (!is.null(finite_limit(b[[lf]])))
                    finite_limit(b[[lf]]) - governor_hold(b, rf, finite_limit(b[[lf]])))
    hold <- min(full) - min(ordinary)
    if (hold > 0) out[rf] <- list(hold)
  }
  models <- list(a$allowed_models, b$allowed_models)
  models <- models[!vapply(models, is.null, logical(1))]
  if (length(models)) out["allowed_models"] <- list(Reduce(intersect, models))
  out$allow_unpriced <- isTRUE(a$allow_unpriced) && isTRUE(b$allow_unpriced)
  out
}

#' What one request could cost at worst: its prompt at the dearest rate a
#' prompt token is charged at, and its output cap at the output price. NA when
#' the model has no price.
#'
#' Ordinary input, cached input and cache writes divide the prompt between
#' them. Pricing all input in each category bounds any mix of the three. A
#' model with no registered write rate has an assumed one, which counts only
#' for a request that may write to a cache (`cache_writes`).
#' @noRd
worst_case_usd <- function(model, input_tokens, output_tokens, cache_writes = FALSE) {
  model <- as_chr1(model, "unknown")
  tin <- max(as_num1(input_tokens, 0), 0)
  tout <- max(as_num1(output_tokens, 0), 0)
  # Only the unknown-model warning is muffled: a stale price is worth hearing
  # the first time a request is priced from it.
  price <- function(cached = 0, written = 0) {
    tryCatch(suppressWarnings(as.numeric(hr_estimate_cost(
      model, tin, tout, cached_input_tokens = cached, cache_write_tokens = written
    )), classes = "gr_unknown_model"), error = function(e) NA_real_)
  }
  plain <- price()
  if (is.na(plain)) return(NA_real_)
  writes <- isTRUE(cache_writes) ||
    !is.na(as_num1(suppressWarnings(hr_model_info(model))$cache_write_usd))
  max(plain, price(cached = tin), if (writes) price(written = tin), na.rm = TRUE)
}

#' Check a request against the governor before it goes out.
#'
#' model_call() calls it twice: with `stage = "call"` before the request is
#' handed to the client, for the limits that hold whoever answers (the call
#' count, the output ceiling, the allowed models), and with `stage = "send"`
#' once a cache has missed and the request is about to leave, for the
#' spending limit and the unpriced rule, which only a paid request can pass.
#' Both stages check the time limit, since the cache lookup can take the
#' rest of the run's time. An embeddings request uses `stage = "both"`.
#'
#' `request` names `model`, `label`, `input_tokens` and `output_tokens` (the
#' cap as sent), and `unpriced_ok` when the client makes no paid requests (a
#' mock) or `worst_usd` when the client prices the request itself (a replay).
#' Returns NULL when the request may go, or the refusal condition, which the
#' caller records with governor_refuse() and returns with refused_result().
#' @noRd
governor_check <- function(trace, request, stage = c("both", "call", "send")) {
  stage <- match.arg(stage)
  gov <- trace_governor(trace)
  model <- as_chr1(request$model, "unknown")
  label <- as_chr1(request$label, "call")
  out_tokens <- as_num1(request$output_tokens, 0)
  # A closing request may spend the reserve; any other stops short of it.
  closing <- isTRUE(request$closing)
  refuse <- function(limit, msg, worst = NA_real_) {
    cls <- c(if (identical(limit, "unpriced")) "hr_unpriced_model",
             if (identical(limit, "model")) "hr_model_not_allowed",
             "hr_budget_refused", "condition")
    structure(class = cls, list(message = msg, call = NULL, limit = limit, label = label,
                                model = model, worst_usd = worst,
                                cache_writes = isTRUE(request$cache_writes)))
  }
  # Before a request or a retry starts; the attempt in hand is finished.
  if (stage %in% c("both", "call") && hr_stop_requested()) {
    return(refuse("stopped", sprintf(
      "the run was asked to stop (hr_request_stop()), so the '%s' request was not sent", label)))
  }
  late <- governor_late(trace, gov)
  if (!is.null(late)) {
    return(refuse("wall_clock", wall_clock_message(late, gov, label, "request")))
  }
  if (stage %in% c("both", "call")) {
    allowed <- gov$allowed_models
    if (!is.null(allowed) && !model %in% allowed) {
      return(refuse("model", sprintf(paste0(
        "model not allowed: '%s' is not among the run's allowed models (%s), so the '%s' ",
        "request was not sent; see `allowed_models` of hr_governor() and hr_options()"),
        model, paste(allowed, collapse = ", "), label)))
    }
    ceiling <- finite_limit(gov$max_output_tokens)
    if (!is.null(ceiling) && out_tokens > ceiling) {
      return(refuse("output", sprintf(paste0(
        "output ceiling reached: the '%s' request would be sent with an output cap of %s ",
        "tokens, above the run's %s-token ceiling, so it was not sent; ask for a smaller ",
        "max_output, or %s"),
        label, limit_text(out_tokens), limit_text(ceiling), limit_advice(gov, "max_output_tokens"))))
    }
    cap <- finite_limit(gov$max_calls)
    calls <- if (inherits(trace, "gr_trace")) as_num1(trace$calls, 0) else 0
    hold <- if (closing) 0 else governor_hold(gov, "reserve_calls", cap)
    if (!is.null(cap) && hold > 0 && calls + 1 > cap - hold) {
      return(refuse("calls", sprintf(paste0(
        "call cap reached: the run has made %s of the %s calls it may make, with %s kept ",
        "for closing requests, so the '%s' request was not sent; %s"),
        limit_text(calls), limit_text(cap),
        limit_text(hold), label, limit_advice(gov, "max_calls", " or lower reserve_calls"))))
    }
    if (!is.null(cap) && calls + 1 > cap) {
      # %s, not %d: max_calls is a whole DOUBLE, and %d refuses one beyond the
      # integer range.
      return(refuse("calls", sprintf(paste0(
        "call cap reached: the run has made %s of the %s calls it may make, so the '%s' ",
        "request was not sent; %s"),
        limit_text(calls), limit_text(cap), label, limit_advice(gov, "max_calls"))))
    }
  }
  if (stage %in% c("both", "send")) {
    # With the replies earlier attempts of this request may have been billed
    # for (retry_check()).
    out_tokens <- out_tokens + as_num1(request$owed_output, 0)
    tokens <- finite_limit(gov$max_tokens_total)
    in_tokens <- as_num1(request$input_tokens, 0)
    if (!is.null(tokens) && tokens_used(trace) + in_tokens + out_tokens > tokens) {
      return(refuse("tokens", sprintf(paste0(
        "token ceiling reached: the '%s' request could use up to %s tokens (prompt, and reply ",
        "at its cap), and the run has used %s of its %s, so it was not sent; %s"),
        label, limit_text(in_tokens + out_tokens),
        limit_text(tokens_used(trace)), limit_text(tokens),
        limit_advice(gov, "max_tokens_total", " or ask for a smaller max_output"))))
    }
    limit <- finite_limit(gov$max_cost_usd)
    if (is.null(limit)) return(NULL)
    worst <- request$worst_usd %||% worst_case_usd(model, request$input_tokens, out_tokens,
                                                 isTRUE(request$cache_writes))
    if (is.na(worst)) {
      if (isTRUE(request$unpriced_ok)) return(NULL)
      if (isTRUE(gov$allow_unpriced)) {
        warn_unpriced_model(model, limit)
        return(NULL)
      }
      return(refuse("unpriced", sprintf(paste0(
        "unpriced model: '%s' has no registered price, so what the '%s' request costs cannot ",
        "be held to the $%s spending limit, and it was not sent. Register its prices with ",
        "hr_register_model(input_usd =, output_usd =) or hr_load_models(), or send it ",
        "unpriced with hr_options(allow_unpriced = TRUE) or hr_governor(allow_unpriced = TRUE)"),
        model, label, limit_text(limit))))
    }
    spent <- budget_spent(trace)
    hold <- if (closing) 0 else governor_hold(gov, "reserve_usd", limit)
    if (hold > 0 && spent + worst > limit - hold + 1e-9) {
      return(refuse("cost", sprintf(paste0(
        "spending limit reached: the '%s' request could cost up to $%s, and the run has spent ",
        "$%s of its $%s limit, with $%s kept for closing requests, so it was not ",
        "sent; %s"),
        label, fmt_usd(worst), fmt_usd(spent), limit_text(limit),
        limit_text(hold), limit_advice(gov, "max_cost_usd", " or lower reserve_usd")), worst = worst))
    }
    # A billionth of a dollar of slack: what a run has spent is a sum of
    # figures rounded to 12 significant digits (usd12()), so a request that
    # fits the limit exactly could otherwise be refused for the rounding.
    if (spent + worst > limit + 1e-9) {
      return(refuse("cost", sprintf(paste0(
        "spending limit reached: the '%s' request could cost up to $%s (up to %s prompt tokens, ",
        "and %s reply tokens at its cap), and the run has spent $%s of its $%s limit, so it ",
        "was not sent; %s"),
        label, fmt_usd(worst), limit_text(as_num1(request$input_tokens, 0)),
        limit_text(out_tokens), fmt_usd(spent),
        limit_text(limit), limit_advice(gov, "max_cost_usd", " or ask for a smaller max_output")), worst = worst))
    }
  }
  NULL
}

#' Record a refusal on the trace and signal it.
#'
#' The trace keeps every refusal in `refusals` and marks the run stopped by
#' the limit, so a reader's answer is marked partial as it was when the reader
#' checked the limit itself. The condition is signalled, not raised: with no
#' handler for it, the caller carries on with the refused result.
#' @noRd
governor_refuse <- function(trace, cnd) {
  if (inherits(trace, "gr_trace")) {
    trace_writable(trace)
    trace$budget_stop <- TRUE
    trace$stop_reason <- cnd$limit
    trace$refusals <- c(trace$refusals, list(c(list(
      label = cnd$label, model = cnd$model, limit = cnd$limit,
      worst_usd = as_num1(cnd$worst_usd, NA_real_),
      calls = as_int1(trace$calls, 0L), after_step = length(trace$steps),
      spent_usd = usd12(budget_spent(trace)), message = cnd$message),
      # For a replay, which prices the refused request the same way.
      if (isTRUE(cnd$cache_writes)) list(cache_writes = TRUE))))
  }
  signalCondition(cnd)
  invisible(cnd)
}

#' How long the run has lasted, in seconds, when that is past its time
#' limit; NULL when it is not, or there is no limit or no live trace.
#'
#' A stage that started with no time left is given the smallest limit there is
#' (fork_governor()). That limit is always past, whatever the clock reads: on
#' a coarse clock no time may have passed since the stage's trace started,
#' and the stage must still be refused.
#' @noRd
governor_late <- function(trace, gov) {
  lim <- finite_limit(gov$max_wall_clock_s)
  if (is.null(lim) || !inherits(trace, "gr_trace") || !inherits(trace$started, "POSIXct")) {
    return(NULL)
  }
  took <- as.numeric(difftime(Sys.time(), trace$started, units = "secs"))
  if (took >= lim || wall_clock_spent(gov)) max(took, 0) else NULL
}

#' Count a loop step against the run's limits
#'
#' An agent loop calls this before each step. It counts the step on the trace
#' when the run's governor allows one more, and otherwise records the refusal
#' as [hr_call()] does for a request: in `refusals`, with `budget_stop` set
#' and `stop_reason` naming the limit (`"steps"` for `max_steps`,
#' `"wall_clock"` for `max_wall_clock_s`). The condition, of class
#' `hr_budget_refused`, is signalled, not raised, and returned, so the loop
#' stops when the result is not `NULL`.
#'
#' @param trace A `gr_trace`, or `NULL`, which counts nothing.
#' @param label What the step is, for the refusal message.
#' @return `NULL`, invisibly, when the step may run; otherwise the refusal
#'   condition, invisibly.
#' @seealso [hr_governor()] for `max_steps` and `max_wall_clock_s`,
#'   [hr_config_governor()] to set them from a run configuration,
#'   `vignette("core")`, section "Limits and refusals"
#' @export
#' @examples
#' tr <- hr_trace(governor = hr_governor(max_steps = 2))
#' for (i in 1:3) if (!is.null(hr_governor_tick(tr))) break
#' tr$loop_steps
#' tr$stop_reason
hr_governor_tick <- function(trace, label = "step") {
  if (is.null(trace)) return(invisible(NULL))
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a gr_trace or NULL.", class = "gr_bad_setting")
  }
  label <- as_chr1(label, "step")
  gov <- trace_governor(trace)
  taken <- as_num1(trace$loop_steps, 0)
  refusal <- function(limit, msg) {
    structure(class = c("hr_budget_refused", "condition"),
              list(message = msg, call = NULL, limit = limit, label = label,
                   model = NA_character_, worst_usd = NA_real_))
  }
  late <- governor_late(trace, gov)
  cap <- finite_limit(gov$max_steps)
  cnd <- if (!is.null(late)) {
    refusal("wall_clock", wall_clock_message(late, gov, label, "step"))
  } else if (!is.null(cap) && taken + 1 > cap) {
    refusal("steps", sprintf(paste0(
      "step limit reached: the run has taken %s of the %s steps it may, so the '%s' step ",
      "was not started; raise max_steps"),
      limit_text(taken), limit_text(cap), label))
  }
  if (!is.null(cnd)) {
    governor_refuse(trace, cnd)
    return(invisible(cnd))
  }
  trace_writable(trace)
  trace$loop_steps <- taken + 1
  invisible(NULL)
}

#' The failed result a refused request comes back as.
#' @noRd
refused_result <- function(cnd, model) {
  res <- gr_result(FALSE, error = cnd$message, status = 0L, model = model,
                   usage = usage_record(0L, 0L, "counted"), attempts = 0L)
  res$refused <- TRUE
  res$refusal <- cnd
  res
}

#' Whether a result is a request the governor refused.
#' @noRd
is_refused <- function(res) is.list(res) && isTRUE(res[["refused", exact = TRUE]])

#' How much of the run's limits is left: calls, dollars and tokens, Inf where
#' there is no limit. What is left for ordinary requests, outside the reserve,
#' unless `closing` is TRUE.
#' @noRd
governor_headroom <- function(trace, closing = FALSE) {
  gov <- trace_governor(trace)
  cap <- finite_limit(gov$max_calls)
  limit <- finite_limit(gov$max_cost_usd)
  tokens <- finite_limit(gov$max_tokens_total)
  calls <- if (inherits(trace, "gr_trace")) as_num1(trace$calls, 0) else 0
  hold_calls <- if (closing) 0 else governor_hold(gov, "reserve_calls", cap)
  hold_usd <- if (closing) 0 else governor_hold(gov, "reserve_usd", limit)
  list(calls = if (is.null(cap)) Inf else max(cap - hold_calls - calls, 0),
       usd = if (is.null(limit)) Inf else max(limit - hold_usd - budget_spent(trace), 0),
       tokens = if (is.null(tokens)) Inf else max(tokens - tokens_used(trace), 0))
}

#' May the run make another call?
#'
#' Kept for readers registered with gr_register_reader() that check it before
#' each call, as the 0.6.0 help page told them to. The package's own code no
#' longer calls it: hr_call() refuses a request that would pass a limit, so a
#' reader that never asks cannot overspend. It says no when `n` more calls
#' would pass `max_calls` or the run has already spent its limit, and records
#' the stop as it always did.
#' @noRd
trace_can_call <- function(trace, n = 1L) {
  if (is.null(trace) || !inherits(trace, "gr_trace")) return(TRUE)
  if (n > governor_headroom(trace)$calls) {
    trace_writable(trace)
    trace$budget_stop <- TRUE
    trace$stop_reason <- "calls"
    return(FALSE)
  }
  limit <- finite_limit(trace_governor(trace)$max_cost_usd)
  spent <- budget_spent(trace)
  if (!is.null(limit) && (spent > limit || (spent == limit && spent > 0))) {
    trace_writable(trace)
    trace$budget_stop <- TRUE
    trace$stop_reason <- "cost"
    return(FALSE)
  }
  TRUE
}

#' A dollar amount for a message: cents when it is at least a cent, and two
#' significant figures below that, so a limit of $0.003 is not reported as
#' being passed by "$0.00".
#' @noRd
fmt_usd <- function(x) {
  x <- as_num1(x, NA_real_)
  if (is.na(x) || !is.finite(x)) return(format(x))
  if (abs(x) >= 0.01) sprintf("%.2f", x) else limit_text(signif(x, 2))
}

#' A limit or a count for a message, in full and with a point: a refusal is
#' recorded as an error, so its text does not follow `options(OutDec)`.
#' @noRd
limit_text <- function(v) with_plain_numbers(format(v, scientific = FALSE))

#' The limit that stopped a run, by name, for the messages readers leave.
#' @noRd
cap_name <- function(trace) {
  why <- if (inherits(trace, "gr_trace")) as_chr1(trace$stop_reason, "") else ""
  switch(why, cost = "spending limit", unpriced = "spending limit", tokens = "token ceiling",
         output = "output ceiling", model = "model allow-list", steps = "step limit",
         wall_clock = "time limit", stopped = "request to stop", "call cap")
}

#' Warn that a batch of `n` requests cannot all be made under the call cap, or
#' that the run has spent its limit, naming the setting that raises it. Only a
#' warning: each request is still checked as it goes out.
#' @noRd
warn_capped_batch <- function(trace, who, n, advice) {
  gov <- trace_governor(trace)
  room <- governor_headroom(trace)
  if (n > room$calls) {
    gr_warn(sprintf("%s needs %d calls but the run cap is %s; %s, or %s.",
                    who, n, limit_text(gov$max_calls), advice, limit_advice(gov, "max_calls")),
            class = "gr_call_cap")
  } else if (is.finite(room$usd) && room$usd <= 0 && budget_spent(trace) > 0) {
    gr_warn(sprintf(paste0("%s needs %d calls but the run has spent $%s, which reaches the $%s ",
                           "spending limit; %s."),
                    who, n, fmt_usd(budget_spent(trace)),
                    limit_text(gov$max_cost_usd), limit_advice(gov, "max_cost_usd")),
            class = "gr_cost_cap")
  }
  invisible(NULL)
}

#' Whether no request could pass the run's limits now: the call cap is
#' reached, or the spending limit is spent. Records nothing; for a message that
#' says why a step was not taken, not for deciding whether to send one.
#' @noRd
governor_exhausted <- function(trace) {
  room <- governor_headroom(trace)
  room$calls < 1 || (is.finite(room$usd) && room$usd <= 0 && budget_spent(trace) > 0) ||
    room$tokens <= 0
}

#' Check the estimate for a whole run against the governor before it starts.
#'
#' The request check above holds each request to the limits as it goes out.
#' This one runs once, before the first, on the summed cost of the modules a
#' run uses (cost_sum() of their hr_cost()), and says which limit the run as
#' a whole cannot fit, so it is refused before anything is spent rather than
#' stopped part way:
#'
#' - "calls": the expected requests pass `max_calls`.
#' - "calls_worst": a run sent in parallel batches, which cannot be stopped
#'   part way, could pass `max_calls` at worst.
#' - "unpriced": a model has no price and unpriced models are not allowed.
#'   `exempt` is TRUE for a client that sends nothing paid for (a mock) or
#'   prices what it answers itself (a replay).
#' - "spent": the run has already spent its limit.
#' - "zero": the limit is $0 and a model has a price.
#' - "floor": what the run must send at least (`floor_usd`; NULL or NA for
#'   none) passes the limit.
#' - "worst": a parallel run's worst case (`worst_usd`) passes the limit.
#'
#' With `calls_only = TRUE` only the first two are checked, so a caller can
#' refuse a run on its call count before pricing it. `unit_usd` is the price
#' of one input and one output token for each model the run may use, named by
#' model, NA for a model with no price. The caller
#' words the refusal, since it knows what the run is; `raise` says what raises
#' each limit. `unpriced` lists the
#' unpriced models whatever the outcome. When they are allowed, each one not
#' `exempt` is warned about here (warn_unpriced_model()), once per session.
#' @noRd
governor_run_check <- function(trace, calls, calls_max, parallel = FALSE, calls_only = FALSE,
                               unit_usd = NULL, exempt = FALSE, floor_usd = NULL,
                               worst_usd = NA_real_) {
  gov <- trace_governor(trace)
  cap <- as_num1(gov$max_calls, Inf)
  already <- if (inherits(trace, "gr_trace")) trace$calls else 0L
  out <- list(limit = NA_character_, cap = cap, already = already, budget = gov$max_cost_usd,
              spent = 0, unpriced = character(0), zero_model = NA_character_,
              raise = c(calls = limit_setting(gov, "max_calls"), usd = limit_setting(gov, "max_cost_usd")))
  done <- function(limit) {
    out$limit <- limit
    out
  }
  if (is.finite(cap) && (already + calls) > cap) return(done("calls"))
  if (is.finite(cap) && isTRUE(parallel) && (already + calls_max) > cap) {
    return(done("calls_worst"))
  }
  budget <- gov$max_cost_usd
  if (isTRUE(calls_only) || is.null(budget) || !is.finite(budget)) return(out)
  out$unpriced <- names(unit_usd)[is.na(unit_usd)]
  if (length(out$unpriced) && !isTRUE(gov$allow_unpriced) && !isTRUE(exempt)) {
    return(done("unpriced"))
  }
  # Allowed: said here, before the first request, with the run's own limit,
  # and once per model per session, as each request's check says it. A mock
  # or a replay is not warned about, since what it answers is not billed.
  if (!isTRUE(exempt)) for (m in out$unpriced) warn_unpriced_model(m, budget)
  spent <- budget_spent(trace)
  out$spent <- spent
  if (spent > 0 && spent >= budget) return(done("spent"))
  priced <- !is.na(unit_usd) & unit_usd > 0
  if (budget <= 0 && any(priced)) {
    out$zero_model <- names(unit_usd)[priced][1]
    return(done("zero"))
  }
  if (!is.null(floor_usd) && !is.na(floor_usd) && spent + floor_usd > budget) {
    return(done("floor"))
  }
  if (isTRUE(parallel) && !is.na(worst_usd) && spent + worst_usd > budget) return(done("worst"))
  out
}
