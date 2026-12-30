# agent-failure.R: why a coding-agent run did not pass, as one short kind.
#
# A run's status says how it ended (failed, budget, guard and so on); the
# failure kind says why, finely enough to group failures in an experiment:
# whether the tests that failed were the visible ones or only the hidden
# ones, whether they ever ran, which cap or guard stopped the run. It is
# worked out from the run's result and the typed events on its trace
# (repair, guard and tool), so it needs nothing the run did not record.

#' The failure kinds, with what each means.
#' @noRd
ag_failure_kinds <- function() {
  c(no_patch = "The run ended with no change to the code.",
    `tests_failed:visible` = "The tests the model could run still failed at the end.",
    `tests_failed:hidden_only` = "The visible tests passed; the hidden tests failed.",
    `tests_failed:never_ran` = paste("The hidden tests failed, and no visible test ran",
                                     "before the end by any route: no run_tests call, no test",
                                     "command through bash, no visible gate round."),
    `tests_failed:bash_only` = paste("The hidden tests failed; the model ran tests only as",
                                     "commands through bash, never with run_tests, and no",
                                     "visible gate round ran."),
    tests_failed = "The tests failed, and none of the kinds above applies.",
    `cap:<limit>` = "A cap stopped the run, such as cap:max_usd or cap:max_steps.",
    `guard:<name>` = "A guard stopped the run, such as guard:repeat.",
    verifier = paste("The tests passed, and the verifier that verifier.kind names turned the",
                     "change down."),
    ignored_files = paste("The tests passed with a new file that a .gitignore keeps out of the",
                          "patch, and safety.ignored_files is \"fail\"."),
    denied = "Too many tool calls were denied by the policy.",
    stopped = "The STOP file, or an interrupt, stopped the run.",
    model_error = "A model call failed.",
    oom = "The test run ran out of memory.",
    secret = "The output carried a credential's value and was withheld.",
    task_invalid = "The task's hidden tests already passed before the run.",
    other = "Anything else: a harness error, or a status not listed here.")
}

#' The governor's names for its limits, as the caps of a configuration
#' name them.
#' @noRd
.ag_cap_names <- c(steps = "max_steps", calls = "max_calls", cost = "max_usd",
                   tokens = "max_tokens", wall_clock = "max_wall_clock_s")

#' The cap a "budget" run's stop reason names, as the governor names it. The
#' reason is that name, or, for a cap used up before a resume, a sentence that
#' starts with the setting ("budget.max_calls was used up before the resume").
#' Any other text comes back as it is; NA for none.
#' @noRd
ag_cap_hit <- function(reason) {
  reason <- as.character(reason %ag||% NA)[1]
  used_up <- " was used up before the resume$"
  if (!grepl(used_up, reason)) return(reason)
  cap <- sub("^budget\\.", "", sub(used_up, "", reason))
  at <- match(cap, .ag_cap_names)
  if (is.na(at)) cap else names(.ag_cap_names)[at]
}

#' Why a run did not pass, or NA when it passed or had nothing to check it
#' with.
#'
#' The order, first match wins:
#' 1. "passed" and "submitted" are not failures: NA.
#' 2. The statuses that say why on their own: "stopped", "budget" (as
#'    cap:<limit>), "guard" (as guard:<name>) and "denied".
#' 3. "error", by its kind: out of memory, a model call, a credential in
#'    the output, an invalid task, else "other".
#' 4. "failed" by safety.ignored_files, whose tests passed: "ignored_files".
#' 5. "failed": no change at all is "no_patch". Otherwise the repair events
#'    decide: "verifier" when the deciding tests passed and the verifier
#'    turned the change down, which such an event says. Else the last
#'    result of a visible run, when there is one, gives
#'    "tests_failed:hidden_only" (it passed, so only the hidden tests
#'    failed) or "tests_failed:visible". With no visible result, a run in
#'    which the model ran no test by any route is "tests_failed:never_ran",
#'    and one that ran tests only as bash commands (as ag_runs_tests() tells
#'    them) is "tests_failed:bash_only".
#' 6. Anything else: "tests_failed" for "failed", "other" for any status.
#'
#' `res` is the run's result (status, stop_reason, error_kind,
#' patch_lines); `traces` its traces, every segment of a resumed run.
#' @noRd
ag_failure_kind <- function(res, traces) {
  status <- as.character(res$status %ag||% NA)
  reason <- as.character(res$stop_reason %ag||% "")
  if (is.na(status) || status %in% c("passed", "submitted")) return(NA_character_)
  switch(status,
    stopped = return("stopped"),
    budget = {
      lim <- ag_cap_hit(reason)
      if (lim %in% names(.ag_cap_names)) lim <- .ag_cap_names[[lim]]
      return(paste0("cap:", if (nzchar(lim)) lim else "unknown"))
    },
    guard = return(paste0("guard:", if (nzchar(reason)) reason else "unknown")),
    denied = return("denied"),
    error = {
      kind <- as.character(res$error_kind %ag||% "")
      if (identical(reason, "out_of_memory")) return("oom")
      if (identical(kind, "api")) return("model_error")
      if (identical(kind, "secret")) return("secret")
      if (identical(reason, "task_invalid")) return("task_invalid")
      return("other")
    },
    failed = NULL,
    return("other"))
  if (identical(reason, "ignored_files")) return("ignored_files")
  if (identical(as.integer(res$patch_lines %ag||% 0L), 0L)) return("no_patch")
  steps <- unlist(lapply(traces, function(t) if (inherits(t, "gr_trace")) t$steps), recursive = FALSE)
  detail <- lapply(Filter(function(s) is.list(s) && is.list(s$detail), steps), function(s) s$detail)
  is_ev <- function(d, type) identical(as.character(d$event %ag||% ""), type)
  visible <- Filter(function(d) {
    is_ev(d, "repair") && !isTRUE(d$hidden) &&
      as.character(d$outcome %ag||% "") %in% c("passed", "failed")
  }, detail)
  turned_down <- function(d) !is.null(d[["verifier"]])
  hidden <- Filter(function(d) {
    is_ev(d, "repair") && isTRUE(d$hidden) && identical(d$outcome, "failed")
  }, detail)
  hidden_failed <- length(hidden) > 0L
  if (hidden_failed && turned_down(hidden[[length(hidden)]])) return("verifier")
  if (length(visible)) {
    last <- visible[[length(visible)]]
    # The attempt put back at the end, when it was the verifier that turned
    # it down: a later one may have failed its tests.
    kept <- Filter(function(d) is_ev(d, "repair") && identical(d$outcome, "kept_best"), detail)
    if (length(kept)) {
      round <- as.integer(kept[[length(kept)]]$round)
      back <- Filter(function(d) turned_down(d) && identical(as.integer(d$round), round), visible)
      if (length(back)) last <- back[[length(back)]]
    }
    if (hidden_failed && (identical(last$outcome, "passed") || turned_down(last))) {
      return("tests_failed:hidden_only")
    }
    if (turned_down(last)) return("verifier")
    if (identical(last$outcome, "failed")) return("tests_failed:visible")
  } else {
    ran <- any(vapply(detail, function(d) {
      is_ev(d, "tool") && identical(as.character(d$name %ag||% ""), "run_tests")
    }, logical(1)))
    if (!ran) {
      return(if (ag_failure_bash_tests(steps)) "tests_failed:bash_only" else
        "tests_failed:never_ran")
    }
  }
  "tests_failed"
}

#' Whether a run ran the tests as a command through bash: a bash call the
#' policy let run (its tool event is not "denied") whose command
#' ag_runs_tests() recognises. The call's arguments are on the request step
#' that made it, which ag_step_calls() finds for each tool event.
#' @noRd
ag_failure_bash_tests <- function(steps) {
  calls <- ag_step_calls(steps)
  # Only the events of tools have a call.
  for (i in which(!vapply(calls, is.null, logical(1)))) {
    d <- steps[[i]]$detail
    if (identical(as.character(d$name %ag||% ""), "bash") &&
        !identical(as.character(d$status %ag||% ""), "denied") &&
        ag_runs_tests(calls[[i]])) return(TRUE)
  }
  FALSE
}
