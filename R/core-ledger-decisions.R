# core-ledger-decisions.R: the decision log of a run.
#
# Every choice the harness makes by itself (compaction fired, a tool denied,
# a cap hit, a repair round started, an effort raised, a setting a model
# changed) is written to the trace as a local step with a reason, so a run
# can be explained after the fact. hr_decisions() reads them back, together
# with the effort raises hr_effort_log() already records, as one table.

#' What a cap event says of a limit that did not hold as set, other than
#' "off".
#' @noRd
.hr_cap_changed <- c("not enforced", "raised", "loosened")

#' Who can make a decision: the harness's own code, the model within the
#' bounds its configuration allows, or a person.
#' @noRd
.hr_decision_actors <- c("harness", "model", "user")

#' Record a decision on a trace: `point` is where it was made (such as
#' "compaction" or "policy"), `choice` what was chosen, `options` what could
#' have been, `reason` why, `actor` who chose, and `config_key` the setting
#' that governed it. Does nothing without a trace.
#' @noRd
trace_decision <- function(trace, point, choice, reason, options = NULL,
                           actor = "harness", config_key = NA_character_) {
  if (is.null(trace) || !inherits(trace, "gr_trace")) return(invisible(NULL))
  if (!is_nonblank(point) || !is_nonblank(reason)) {
    gr_abort("A decision needs a non-empty `point` and `reason`.", class = "gr_bad_setting")
  }
  if (!actor %in% .hr_decision_actors) {
    gr_abort(sprintf("`actor` must be one of %s.", paste(.hr_decision_actors, collapse = ", ")),
             class = "gr_bad_setting")
  }
  trace_note(trace, paste0("decision: ", point), list(
    decision = TRUE, point = as_chr1(point), choice = config_show(choice),
    options = if (is.null(options)) NA_character_ else config_show(options),
    reason = as_chr1(reason), actor = actor, config_key = as_chr1(config_key, NA_character_)))
}

#' Record the run configuration a trace was made under: its hash, version,
#' profile and the caps switched off. Written only when a configuration is
#' used, so a trace made without one reads as before.
#' @noRd
trace_config <- function(trace, config) {
  if (is.null(trace) || !inherits(trace, "gr_trace")) return(invisible(NULL))
  config_check(config)
  trace_note(trace, "config", list(
    config = TRUE, hash = hr_config_hash(config), version = config$version,
    profile = config$profile, caps_off = as.list(config$caps_off)))
}

#' Whether a typed event is a choice for the decision log. A cap reached is
#' listed through the governor's refusals, so what is taken here is a stop
#' file and a limit that did not hold as set: switched off, raised, loosened
#' or not enforced.
#' @noRd
decision_event <- function(d) {
  switch(as_chr1(d[["event"]], ""),
         compaction = TRUE,
         guard = TRUE,
         parameter = TRUE,
         profile = TRUE,
         setup = TRUE,
         repair = identical(as_chr1(d[["outcome"]], ""), "kept_best"),
         # An allow is a choice when a list written before the run gave it.
         policy = !identical(as_chr1(d[["decision"]], ""), "allow") ||
           !is.null(d[["rule_id"]]),
         cap = identical(as_chr1(d[["limit"]], ""), "stop_file") ||
           as_chr1(d[["value"]], "") %in% c("off", .hr_cap_changed),
         FALSE)
}

#' The setting each guard of the agent loop answers to.
#' @noRd
.hr_guard_keys <- c(repeat_ = "guards.repeat_threshold", test_gate = "repair.rounds",
                    repair_progress = "repair.policy",
                    protected_diff = "safety.max_denials", denials = "safety.max_denials",
                    near_budget = "guards.near_budget_fraction", empty_patch = "guards.empty_patch",
                    truncated = "guards.max_continuations", baseline = "verifier.baseline",
                    questions = "oversight.on_underspecified",
                    secret_in_output = "safety.secret_guard")

#' Who made the choice a typed event records, when the event does not say.
#' @noRd
decision_actor <- function(d) {
  if (identical(as_chr1(d[["event"]], ""), "setup")) {
    a <- .hr_setup_actors[as_chr1(d[["source"]], "")]
    if (!is.na(a)) return(unname(a))
  }
  "harness"
}

#' A decision row's point, choice, reason and setting from a typed event.
#' @noRd
decision_from_event <- function(d) {
  f <- function(name) as_chr1(d[[name]], NA_character_)
  type <- f("event")
  why <- function(default) as_chr1(d[["reason"]], default)
  switch(type,
    compaction = list(point = "compaction", choice = f("strategy"),
                      reason = why(sprintf("context reached the trigger: %s to %s tokens",
                                           f("tokens_before"), f("tokens_after"))),
                      config_key = "context.strategy"),
    guard = {
      g <- f("guard")
      key <- unname(.hr_guard_keys[if (identical(g, "repeat")) "repeat_" else g])
      list(point = paste0("guard: ", g), choice = f("outcome"),
           reason = why(as_chr1(d[["detail"]], sprintf("the %s guard fired", g))),
           config_key = as_chr1(key, NA_character_))
    },
    setup = list(point = "setup", choice = sprintf("%s = %s", f("key"), plain_digits(f("value"))),
                 reason = why(sprintf("from the %s", f("source"))), config_key = f("key")),
    repair = list(point = "repair", choice = f("outcome"),
                  reason = why(sprintf("round %s: the best attempt was kept", f("round"))),
                  config_key = "repair.rounds"),
    profile = list(point = "profile", choice = f("name"),
                   reason = why(sprintf("chosen by the %s", f("by"))),
                   config_key = if (identical(f("by"), "rules")) "controller.rules"
                                else "objective.goal"),
    parameter = list(point = "parameter",
                     choice = sprintf("%s from %s to %s", f("key"), plain_digits(f("old")),
                                      plain_digits(f("new"))),
                     reason = why(sprintf("set within %s", f("bound"))),
                     config_key = f("key")),
    policy = list(point = "policy", choice = paste0(f("decision"), ": ", f("action")),
                  reason = why(sprintf("rule %s", f("rule"))), config_key = "safety"),
    cap = if (f("value") %in% .hr_cap_changed) {
      list(point = "cap", choice = f("value"), reason = why("a limit did not hold as set"),
           config_key = f("limit"))
    } else if (identical(f("value"), "off")) {
      list(point = "cap off", choice = "off", reason = why("a person switched the cap off"),
           config_key = f("limit"))
    } else {
      list(point = "cap", choice = "stop", reason = why("a person asked the run to stop"),
           config_key = NA_character_)
    },
    list(point = type, choice = NA_character_, reason = NA_character_, config_key = NA_character_))
}

# Replay and both reports must agree on which recorded choices are valid.
# Replay also reads older notes without a step kind.
trace_recipe_note <- function(s) {
  if (!is.list(s) || !identical(s[["label"]], "auto_recipe")) return(NULL)
  kind <- s[["kind"]]
  if (!is.null(kind) && !identical(kind, "local")) return(NULL)
  d <- s[["detail"]]
  if (!is.list(d) || isTRUE(d[["decision"]]) || !is.null(d[["event"]])) return(NULL)
  choice <- d[["chose"]]
  if (!identical(choice, "fast") && !identical(choice, "thorough")) return(NULL)
  d
}

# Replay can omit both measurements. Only fixed text and numeric counts
# from this decoder go into the HTML report.
trace_auto_recipe <- function(s) {
  d <- trace_recipe_note(s)
  if (is.null(d) || !identical(s[["kind"]], "local")) return(NULL)
  count <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x) &&
    x >= 0 && x == floor(x)
  tokens <- d[["tokens"]]
  limit <- d[["limit"]]
  reason <- if (isTRUE(d[["replayed"]])) {
    "Replay used the saved choice."
  } else {
    size <- if (count(tokens)) sprintf("%.0f tokens", tokens) else "unknown length"
    room <- if (count(limit)) sprintf("limit %.0f", limit) else "unknown limit"
    paste(size, room, sep = ", ")
  }
  list(point = "auto_recipe", choice = d[["chose"]], options = "fast, thorough",
       reason = reason, actor = "harness", config_key = NA_character_)
}

#' The decisions of a run
#'
#' One row per choice the harness, a model or a person made during a run and
#' recorded on its trace, in the order they were made: decisions written as
#' such, and the typed events of [hr_trace_event()] that are choices (a
#' compaction, a guard that fired, a policy decision other than allow, a
#' stop file, a cap switched off, raised by a model's overlay or not enforced
#' because the model has no price, a safety setting loosened, a setting a
#' model changed, each setting a run started with, and a repair round that
#' kept the best attempt). An event may carry `reason`, `actor` and `config_key`; without them the row
#' says what the event shows and names the setting that governs it. A
#' setting a run started with is the person's choice (`actor` `"user"`)
#' when it came from an argument, the configuration, a profile or an
#' overlay, and the harness's when it is a default or the run profile's
#' preset. Then come the requests and
#' loop steps the governor refused (point `"cap"`, `step` the number of trace
#' steps at the time), then the effort raises of [hr_effort_log()]. Columns:
#' `step` (the trace step, NA for an effort raise), `at`, `point` (where the
#' choice was made), `choice`,
#' `options`, `reason`, `actor` (`"harness"`, `"model"` or `"user"`) and
#' `config_key` (the setting that governed it).
#'
#' When you let the package choose a reading recipe, look for
#' `"auto_recipe"` in `point`. The reason gives the document's estimated
#' token count and the limit for `"fast"` when the trace records them.
#' A replay reuses the saved choice without measuring the document again.
#' If you name a recipe yourself, there is no automatic choice to report.
#'
#' @param trace A `gr_trace`.
#' @return A data frame, with no rows when nothing was decided.
#' @seealso [hr_effort_log()], [hr_config()],
#'   `vignette("observe")`, section "Which recipe did the reader use?"
#' @family harness
#' @export
#' @examples
#' # A call limit refuses the second request, and the trace records that decision.
#' cl <- hr_mock_client(function(messages, params) "ok")
#' tr <- hr_trace(governor = hr_governor(max_calls = 1))
#' invisible(hr_call(cl, "one", trace = tr))
#' invisible(hr_call(cl, "two", trace = tr))
#' hr_decisions(tr)[, c("point", "choice", "reason", "actor")]
hr_decisions <- function(trace) {
  empty <- data.frame(step = integer(0), at = character(0), point = character(0),
                      choice = character(0), options = character(0), reason = character(0),
                      actor = character(0), config_key = character(0),
                      stringsAsFactors = FALSE)
  if (!inherits(trace, "gr_trace")) return(empty)
  rows <- lapply(trace$steps, function(s) {
    d <- s[["detail"]]
    if (!is.list(d)) return(NULL)
    if (!isTRUE(d[["decision"]])) d <- trace_auto_recipe(s)
    if (is.null(d)) return(NULL)
    # A trace read back from disk may drop an NA field, so each reads with a default.
    f <- function(name) as_chr1(d[[name]], NA_character_)
    data.frame(step = as_int1(s[["step"]], NA_integer_), at = as_chr1(s[["at"]], NA_character_),
               point = f("point"), choice = f("choice"), options = f("options"),
               reason = f("reason"), actor = f("actor"), config_key = f("config_key"),
               stringsAsFactors = FALSE)
  })
  rows <- Filter(Negate(is.null), rows)
  # The typed events of an agent run that are choices: compactions, guards
  # that fired, policy decisions other than allow, and a stop the person
  # asked for. Each is one row in step order with the decisions above.
  ev <- Filter(function(s) is.list(s[["detail"]]) && !is.null(s[["detail"]][["event"]]) &&
                 decision_event(s[["detail"]]), trace$steps)
  rows <- c(rows, lapply(ev, function(s) {
    d <- s[["detail"]]
    f <- function(name) as_chr1(d[[name]], NA_character_)
    r <- decision_from_event(d)
    data.frame(step = as_int1(s[["step"]], NA_integer_), at = as_chr1(s[["at"]], NA_character_),
               point = r$point, choice = r$choice, options = NA_character_,
               reason = r$reason, actor = as_chr1(d[["actor"]], decision_actor(d)),
               config_key = as_chr1(d[["config_key"]], r$config_key), stringsAsFactors = FALSE)
  }))
  if (length(rows)) {
    ord <- order(vapply(rows, function(r) r$step, integer(1)), seq_along(rows))
    rows <- rows[ord]
  }
  cap_keys <- c(steps = "budget.max_steps", wall_clock = "budget.max_wall_clock_s",
                calls = "budget.max_calls", cost = "budget.max_usd",
                tokens = "budget.max_tokens")
  for (r in trace$refusals) {
    lim <- as_chr1(r[["limit"]], NA_character_)
    rows <- c(rows, list(data.frame(
      step = as_int1(r[["after_step"]], NA_integer_), at = NA_character_, point = "cap",
      choice = paste0("stop: ", lim), options = NA_character_,
      reason = as_chr1(r[["message"]], NA_character_), actor = "harness",
      config_key = if (!is.na(lim) && lim %in% names(cap_keys)) cap_keys[[lim]] else NA_character_,
      stringsAsFactors = FALSE)))
  }
  eff <- hr_effort_log(trace)
  if (nrow(eff)) {
    rows <- c(rows, list(data.frame(
      step = NA_integer_, at = NA_character_, point = "effort_escalate",
      choice = eff$to, options = NA_character_,
      reason = sprintf("triggers %s after %s; raised %s", eff$triggers, eff$after, eff$stage),
      actor = "harness", config_key = "effort", stringsAsFactors = FALSE)))
  }
  if (!length(rows)) return(empty)
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}
