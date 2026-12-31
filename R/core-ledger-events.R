# core-ledger-events.R: typed events of an agent run, and the served-model
# check.
#
# A run that calls tools records more than requests: each tool call and what
# it returned, each policy decision, each compaction, a cap that was reached,
# a guard that fired, a checkpoint taken. hr_trace_event() records one as a
# local step labelled "event.<type>", with the type and its fields in the
# step's detail, so hr_trace_events() lists it, a saved trace keeps it, and a
# trace without any reads as it always did.

#' The typed events and the fields each must carry.
#' @noRd
.hr_event_fields <- list(
  tool = c("name", "call_id", "status"),
  policy = c("action", "decision", "rule"),
  compaction = c("strategy", "tokens_before", "tokens_after"),
  cap = c("limit", "value"),
  guard = c("guard", "outcome"),
  checkpoint = "ref",
  parameter = c("key", "old", "new", "bound"),
  profile = c("name", "by"),
  setup = c("key", "value", "source"),
  repair = c("round", "outcome"))

#' Where a setting recorded by a setup event came from, and who chose it.
#' @noRd
.hr_setup_actors <- c(argument = "user", config = "user", profile = "user", overlay = "user",
                      preset = "harness", default = "harness")

#' Record a typed event of a run
#'
#' `hr_trace_event()` records one typed event of a run on a trace: a tool
#' call, a policy decision, a compaction, a cap reached, a guard that
#' fired, a checkpoint, a profile chosen, a setting a model changed, a
#' setting the run started with, or a round of the test gate. It
#' is kept as a step labelled `"event.<type>"`, so [hr_trace_events()]
#' lists it in order with the rest, [hr_trace_save()] keeps it, and
#' [hr_trace_html()] gives each type present a section of its own. A trace
#' with no typed events reads and prints as before.
#'
#' Each type needs some fields; any other named field is kept too.
#'
#' \describe{
#'   \item{`"tool"`}{`name`, `call_id` and `status` (such as `"ok"`,
#'     `"error"`, `"denied"` or `"timeout"`). Give `observation`, the text
#'     the tool returned, so a replay can hand it back, and `seconds`.}
#'   \item{`"policy"`}{`action`, `decision` (`"allow"`, `"deny"` or
#'     `"ask"`) and `rule`, the rule that decided. For a call someone was
#'     asked about, `decided_by` (`"person"`, `"function"` or
#'     `"recording"`) and `reason`.}
#'   \item{`"compaction"`}{`strategy`, `tokens_before` and `tokens_after`.
#'     [hr_context_apply()] adds `changes`, one record for each message it
#'     removed, cut to a stub or folded into a summary (see its value);
#'     `changed` and `tokens_changed`, their count and tokens; and
#'     `request_ref` and `request_step`, the last request recorded before
#'     it, whose prompt held them in full. [hr_context_removed()] reads
#'     their text back.}
#'   \item{`"cap"`}{`limit` and `value`.}
#'   \item{`"guard"`}{`guard` and `outcome`.}
#'   \item{`"profile"`}{`name` and `by` (`"objective"` or `"rules"`): the
#'     registered profile a run chose at its start.}
#'   \item{`"parameter"`}{`key`, `old`, `new` and `bound`: a setting changed
#'     during the run, by a model within the bounds a person gave. Give
#'     `reason` and `actor`.}
#'   \item{`"checkpoint"`}{`ref`, what the checkpoint can be restored from.}
#'   \item{`"setup"`}{`key`, `value` and `source`: a choice the run started
#'     with, one event per setting, recorded before the first request.
#'     `value` is text; `source` is where it came from: `"argument"` (an
#'     argument of the call that started the run), `"config"` (set by name in
#'     [hr_config()]), `"profile"` (a registered profile the run chose),
#'     `"overlay"` (a model's overlay), `"preset"` (the run profile, such as
#'     `"scale"`) or `"default"`. The first event carries `n_keys`, how many
#'     there are.}
#'   \item{`"repair"`}{`round` and `outcome` (`"start"`, `"passed"`,
#'     `"failed"` or `"kept_best"`): a round of the test gate. Give
#'     `outcome_code` (1 to 4 in that order), `tests` (`"visible"` or
#'     `"hidden"`), `hidden`, a flag, and `tests_failed` and `tests_passed`,
#'     counts or `NA`. `verifier` names the verifier that turned down a
#'     change whose tests passed; leave it out otherwise.}
#' }
#'
#' @param trace A trace from [hr_trace()].
#' @param type One of `"tool"`, `"policy"`, `"compaction"`, `"cap"`,
#'   `"guard"`, `"checkpoint"`, `"parameter"`, `"profile"`, `"setup"` or
#'   `"repair"`.
#' @param ... The event's fields, by name, each given once.
#' @return The trace, invisibly.
#' @seealso [hr_trace_events()], [hr_trace_html()], [hr_decisions()],
#'   [hr_module_indicators()] to count the events by module,
#'   `vignette("core")`, section "Events of a run", and `vignette("observe")`
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' hr_trace_event(tr, "tool", name = "run_tests", call_id = "c1", status = "ok",
#'                observation = "[ FAIL 0 | PASS 12 ]", seconds = 4.2)
#' hr_trace_event(tr, "policy", action = "edit tests/a.R", decision = "deny",
#'                rule = "never edit tests/")
#' hr_trace_events(tr)[, c("label", "note")]
hr_trace_event <- function(trace, type, ...) {
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace().", class = "gr_bad_setting")
  }
  trace_writable(trace)
  if (!is.character(type) || length(type) != 1L || !type %in% names(.hr_event_fields)) {
    gr_abort(sprintf("`type` must be one of %s.",
                     paste0("\"", names(.hr_event_fields), "\"", collapse = ", ")),
             class = "gr_bad_setting")
  }
  fields <- plain_values(list(...))
  if (length(fields) && (is.null(names(fields)) || !all(nzchar(names(fields))))) {
    gr_abort("Give every field of an event by name.", class = "gr_bad_setting")
  }
  refuse_repeats(fields, "in the event")
  if ("event" %in% names(fields)) {
    gr_abort("`event` is the type's own field; do not give it.", class = "gr_bad_setting")
  }
  need <- .hr_event_fields[[type]]
  missing <- need[!need %in% names(fields) | vapply(need, function(n) is.null(fields[[n]]),
                                                    logical(1))]
  if (length(missing)) {
    gr_abort(sprintf("A %s event needs %s.", type, paste0("`", missing, "`", collapse = ", ")),
             class = "gr_bad_setting")
  }
  for (n in names(fields)) {
    if (is.character(fields[[n]])) fields[[n]] <- mark_utf8(fields[[n]])
  }
  trace_note(trace, paste0("event.", type), c(list(event = type), fields))
  invisible(trace)
}

#' A short note for a typed event, for hr_trace_events(): the fields that
#' say what happened, NA for any other step.
#' @noRd
typed_event_note <- function(label, detail) {
  if (is.na(label) || !startsWith(label, "event.") || !is.list(detail)) return(NA_character_)
  f <- function(n) as_chr1(detail[[n]], "?")
  txt <- switch(as_chr1(detail$event, ""),
    tool = sprintf("%s %s: %s", f("name"), f("call_id"), f("status")),
    policy = sprintf("%s: %s (%s)", f("decision"), f("action"), f("rule")),
    compaction = sprintf("%s: %s to %s tokens", f("strategy"), f("tokens_before"),
                         f("tokens_after")),
    # A cap that was changed, not reached, says so in words.
    cap = if (f("value") %in% c("off", .hr_cap_changed, "used up before the resume")) {
      paste(f("limit"), f("value"))
    } else {
      sprintf("%s reached at %s", f("limit"), plain_digits(f("value")))
    },
    guard = sprintf("%s: %s", f("guard"), f("outcome")),
    checkpoint = sprintf("checkpoint %s", f("ref")),
    setup = sprintf("%s = %s (%s)", f("key"), plain_digits(f("value")), f("source")),
    repair = sprintf("round %s: %s%s", f("round"), f("outcome"),
                     if (isTRUE(detail$hidden)) ", hidden tests" else ""),
    NA_character_)
  if (is.na(txt)) return(txt)
  txt <- gsub("[[:space:][:cntrl:]]+", " ", txt)
  if (isTRUE(hr_options("mask_secrets"))) txt <- mask_secrets(txt)$text
  if (nchar(txt) > 200L) txt <- paste0(substr(txt, 1L, 197L), "...")
  txt
}

#' The requests whose reply came from another model than the one asked for.
#' A dated snapshot of the model asked for, such as "gpt-4o-2024-08-06" for
#' "gpt-4o" or "m-2026-01" for "m", is the same model. A data frame with `step`, `requested` and
#' `served`; no rows when every reply came from the model asked for, or the
#' provider did not say.
#' @noRd
served_model_mismatches <- function(trace) {
  steps <- trace$steps %||% list()
  rows <- list()
  for (i in seq_along(steps)) {
    s <- steps[[i]]
    if (!is.list(s) || identical(s[["kind", exact = TRUE]], "local")) next
    req <- as_chr1(s[["model", exact = TRUE]], NA_character_)
    srv <- as_chr1(s[["served_model", exact = TRUE]], NA_character_)
    if (is.na(req) || is.na(srv) || !served_model_differs(req, srv)) next
    rows[[length(rows) + 1L]] <- data.frame(step = i, requested = req, served = srv,
                                            stringsAsFactors = FALSE)
  }
  if (!length(rows)) {
    return(data.frame(step = integer(0), requested = character(0), served = character(0),
                      stringsAsFactors = FALSE))
  }
  do.call(rbind, rows)
}

#' Whether a served model id names another model than the one requested.
#'
#' A dated version of the model asked for is the same model. An id ending in
#' "-latest" names whichever version is current, and an alias of the
#' package's table names its target. An alias that holds a date itself asks
#' for that version, so another version is another model.
#' @noRd
served_model_differs <- function(requested, served) {
  # A date, such as 2024-08-06, 2026-01 or 20250805, or a stamp such as 0613
  # or 001.
  dated <- "([0-9]{4}(-[0-9]{2}){0,2}|[0-9]{8}|[0-9]{3,4})$"
  same <- c(requested, sub("(.)-latest$", "\\1", requested),
            if (!grepl(paste0("-", dated), requested)) .gr_aliases[[requested]])
  for (id in same) {
    if (identical(id, served)) return(FALSE)
    if (startsWith(served, paste0(id, "-")) &&
        grepl(paste0("^", dated), substr(served, nchar(id) + 2L, nchar(served)))) return(FALSE)
  }
  TRUE
}
