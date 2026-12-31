# core-ui-events.R: the events of a trace, one row each.
#
# as.data.frame() lists a trace's requests, and nothing listed the rest: the
# local steps (a mask, a ledger change, a restart, a signal, a segmentation),
# the errors, the refusals and the budget stop sat in four places of the trace
# in four shapes. hr_trace_events() puts them in one table in the order they
# happened, as far as the trace can say. It reads labels and never interprets
# them, so a local step from the document layer is listed like any other and
# the core needs to know none of its names.

#' The events of a trace
#'
#' Lists everything in a trace that is not a request: local steps, errors,
#' refusals and the budget stop, one row each, in the order they happened.
#' `as.data.frame()` on the trace lists the requests; the two tables together
#' cover the run.
#'
#' Every local step is listed whatever its label: the conversation's
#' `conversation.mask`, `conversation.ledger` and `conversation.restart`, a
#' `signal`, `effort.escalate`, `bench.error`, `embed`, or a label the
#' document layer or your own code wrote, such as `segment` or `preflight`.
#' `hr_trace_events()` reports each label as written.
#'
#' An error sits at the step of the request that failed. A refusal has no
#' time and no step of its own. It records how many steps the trace held when
#' the request was refused, and its row follows the last of them. The same
#' holds for a refusal folded in from a benchmark, a batch or another stage:
#' its count moves with the steps it came with. A trace saved by harnessr 0.7.0 records
#' only how many requests had been made: the row then follows that request (or
#' comes first, when it was refused before any request), a local step
#' recorded between that request and the refusal is listed after it, and a
#' refusal whose count passes the trace's requests is listed at the end. The
#' budget stop, when the run had one, is the last row.
#'
#' @section Columns:
#' \describe{
#'   \item{`step`}{Integer. The step's index in `trace$steps`, for a local
#'     step and an error; `NA` for a refusal and the budget stop.}
#'   \item{`at`}{Character. The step's local time as the trace wrote it, with
#'     no offset; `NA` for a refusal and the budget stop.}
#'   \item{`at_utc`}{POSIXct in UTC. The step's own UTC time, its
#'     `ended_utc`: when a local step was recorded, and when the request of an
#'     error ended, which can be a little before `at`. For a step saved
#'     without one, `at` placed with the offset from UTC of the session that
#'     recorded it: the offset the trace's requests show, else the
#'     `utc_offset` the trace holds. `NA` when neither is known, as for a
#'     file saved by harnessr 0.7.0 with no request, and when `at` is `NA`.}
#'   \item{`kind`}{Character. `"local"`, `"error"`, `"refusal"` or
#'     `"budget_stop"`.}
#'   \item{`label`}{Character. The step's label; for a refusal, the label of
#'     the request that was refused; for the budget stop, the limit that
#'     stopped the run (`trace$stop_reason`).}
#'   \item{`detail`}{Character. One line of plain text, at most 200
#'     characters: a local step's detail as `name=value` pairs joined by
#'     `"; "`, an error's message, a refusal's message, or `stop_reason=` and
#'     the limit for the budget stop. Missing values are left out, and
#'     longer text is cut and ends in `...`.
#'     Under `hr_options(mask_secrets = TRUE)` key-shaped strings are masked
#'     before the cut. `NA` when a local step has no detail.}
#'   \item{`note`}{Character. Fixed wording the table adds. A `signal` row
#'     reads `"advisory, uncalibrated"`, since the trace holds no
#'     calibration record; a signal whose name contains `agreement` adds
#'     `"; agreement cannot detect shared errors"`, since samples that make
#'     the same mistake agree on it. An error a fallback recovered from reads
#'     `"recovered by a fallback"`, and a refusal `"not sent"`. A typed
#'     event of [hr_trace_event()] reads what happened, such as
#'     `"run_tests c1: ok"` for a tool call. Otherwise `NA`.}
#' }
#'
#' @param trace A `gr_trace`, from [hr_trace()] or [hr_trace_read()], or
#'   anything [hr_trace_read()] accepts: the path of a file written by
#'   [hr_trace_save()], the JSON text of a trace, a parsed trace, or an answer
#'   holding a trace.
#' @return A data frame with one row per event and the columns `step`, `at`,
#'   `at_utc`, `kind`, `label`, `detail` and `note` described above. A trace
#'   with no events gives zero rows with the same columns and types.
#' @seealso [hr_trace()], [hr_trace_read()], [hr_trace_summary()],
#'   [hr_signals()],
#'   `vignette("observe")`, section "What did it do?"
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' tr <- hr_trace(governor = hr_governor(max_calls = 1))
#' invisible(hr_call(cl, "What was revenue?", trace = tr))
#' hr_signal("demo.sure", TRUE, tr, item_id = "q1")
#' invisible(hr_call(cl, "And costs?", trace = tr))
#' hr_trace_events(tr)[, c("step", "kind", "label", "detail", "note")]
#'
#' # A saved trace gives the same rows.
#' f <- tempfile(fileext = ".json")
#' hr_trace_save(tr, f)
#' hr_trace_events(f)$kind
hr_trace_events <- function(trace) {
  if (!inherits(trace, "gr_trace")) {
    inner <- if (is.list(trace)) trace[["trace", exact = TRUE]]
    trace <- if (inherits(inner, "gr_trace") && is.null(trace[["steps", exact = TRUE]])) inner
             else hr_trace_read(trace)
  }
  steps <- trace$steps %||% list()
  is_step <- vapply(steps, is.list, logical(1))
  offset <- at_offset(steps[is_step])
  if (is.na(offset)) offset <- as_num1(trace$utc_offset, NA_real_)
  # Each step's own time in UTC: one offset is wrong for some of them when the
  # clocks change during the run.
  own_utc <- vapply(steps, function(st) {
    if (is.list(st)) parse_utc_stamp(st[["ended_utc", exact = TRUE]]) else NA_real_
  }, numeric(1))
  rows <- list()
  add <- function(key, step, at, kind, label, detail, note) {
    rows[[length(rows) + 1L]] <<- list(key = key, step = step, at = at, kind = kind,
                                       label = label, detail = detail, note = note)
  }
  step_at <- function(i) {
    if (is.na(i) || i < 1L || i > length(steps) || !is_step[i]) return(NA_character_)
    as_chr1(steps[[i]][["at", exact = TRUE]], NA_character_)
  }
  local <- vapply(seq_along(steps), function(i) {
    is_step[i] && identical(steps[[i]][["kind", exact = TRUE]], "local")
  }, logical(1))
  for (i in which(local)) {
    st <- steps[[i]]
    label <- as_chr1(st[["label", exact = TRUE]], NA_character_)
    detail <- st[["detail", exact = TRUE]]
    add(i, i, step_at(i), "local", label, event_text(detail),
        if (identical(label, "signal")) signal_note(detail) else typed_event_note(label, detail))
  }
  for (e in Filter(is.list, trace$errors %||% list())) {
    s <- as_int1(e[["step", exact = TRUE]], NA_integer_)
    add(if (is.na(s)) Inf else s, s, step_at(s), "error",
        as_chr1(e[["label", exact = TRUE]], NA_character_),
        event_text(e[["error", exact = TRUE]]),
        if (isTRUE(e[["recovered", exact = TRUE]])) "recovered by a fallback" else NA_character_)
  }
  # A refusal follows the step its `after_step` names. One saved by harnessr
  # 0.7.0 has none and follows the request its count of calls ends at.
  requests <- which(is_step & !local)
  for (r in Filter(is.list, trace$refusals %||% list())) {
    a <- as_int1(r[["after_step", exact = TRUE]], NA_integer_)
    n <- as_int1(r[["calls", exact = TRUE]], NA_integer_)
    key <- if (!is.na(a) && a >= 0L && a <= length(steps)) a + 0.5
           else if (is.na(n) || n < 0L || n > length(requests)) Inf
           else if (n == 0L) 0.5 else requests[n] + 0.5
    add(key, NA_integer_, NA_character_, "refusal",
        as_chr1(r[["label", exact = TRUE]], NA_character_),
        event_text(r[["message", exact = TRUE]]), "not sent")
  }
  if (isTRUE(trace$budget_stop)) {
    reason <- as_chr1(trace$stop_reason, NA_character_)
    add(Inf, NA_integer_, NA_character_, "budget_stop", reason,
        paste0("stop_reason=", if (is.na(reason)) "NA" else reason), NA_character_)
  }
  key <- vapply(rows, function(r) as.numeric(r$key), numeric(1))
  # Rows with the same key keep the order they were added in; the budget stop
  # was added last.
  rows <- rows[order(key, seq_along(rows))]
  col <- function(f, type) vapply(rows, function(r) r[[f]], type)
  at <- col("at", character(1))
  at_utc <- event_utc(at, offset)
  # A row with no step, or one the trace does not hold, has no `at` either.
  of <- col("step", integer(1))
  of[is.na(at)] <- NA_integer_
  own <- own_utc[of]
  at_utc[!is.na(own)] <- event_utc_secs(own[!is.na(own)])
  data.frame(
    step = col("step", integer(1)),
    at = at,
    at_utc = at_utc,
    kind = col("kind", character(1)),
    label = col("label", character(1)),
    detail = col("detail", character(1)),
    note = col("note", character(1)),
    stringsAsFactors = FALSE
  )
}

#' Local stamps written as "%Y-%m-%dT%H:%M:%OS" placed in UTC with `offset`
#' seconds, as a POSIXct in UTC. NA where the stamp or the offset is missing.
#' @noRd
event_utc <- function(at, offset) {
  secs <- if (is.na(offset)) rep(NA_real_, length(at))
          else as.numeric(as.POSIXct(at, format = "%Y-%m-%dT%H:%M:%OS", tz = "UTC")) - offset
  event_utc_secs(secs)
}

#' Seconds since the epoch as a POSIXct in UTC.
#' @noRd
event_utc_secs <- function(secs) as.POSIXct(secs, origin = "1970-01-01", tz = "UTC")

#' The note of a signal row: every signal is advisory, and one whose name
#' says it measures agreement cannot see the errors its samples share.
#' @noRd
signal_note <- function(detail) {
  name <- if (is.list(detail)) as_chr1(detail[["signal", exact = TRUE]], "") else ""
  paste0("advisory, uncalibrated",
         if (grepl("agreement", name, ignore.case = TRUE))
           "; agreement cannot detect shared errors" else "")
}

#' An event's detail as one line of plain text of at most `max` characters,
#' or NA when there is none. A list becomes name=value pairs joined by "; ",
#' with nested names joined by "." and several values by ",". A vector and
#' the list of its values a saved trace holds give the same text, so a trace
#' and its file read back agree.
#' @noRd
event_text <- function(x, max = 200L) {
  parts <- event_parts(x)
  if (!length(parts)) return(NA_character_)
  txt <- mark_utf8(paste(parts, collapse = "; "))
  if (!all(validUTF8(txt))) txt <- iconv(txt, "UTF-8", "UTF-8", sub = "?")
  txt <- trimws(gsub("[[:space:][:cntrl:]]+", " ", txt))
  if (isTRUE(hr_options("mask_secrets"))) txt <- mask_secrets(txt)$text
  if (!nzchar(txt)) return(NA_character_)
  if (nchar(txt) > max) txt <- paste0(substr(txt, 1L, max - 3L), "...")
  txt
}

#' The pieces of event_text(): "name=value" for each named entry, the values
#' alone for an unnamed vector.
#' @noRd
event_parts <- function(x, prefix = "") {
  if (is.null(x) || !length(x)) return(character(0))
  # A named vector is saved as a set of named fields; read it as one here too.
  if (is.atomic(x) && !is.null(names(x)) && any(nzchar(names(x)))) x <- as.list(x)
  if (is.list(x) && !event_flat(x)) {
    nm <- names(x) %||% character(length(x))
    nm[is.na(nm) | !nzchar(nm)] <- as.character(which(is.na(nm) | !nzchar(nm)))
    return(unlist(lapply(seq_along(x), function(i) {
      event_parts(x[[i]], paste0(prefix, nm[i], "."))
    }), use.names = FALSE))
  }
  vals <- if (is.list(x)) unlist(lapply(x, event_values), use.names = FALSE) else event_values(x)
  if (!length(vals)) return(character(0))
  v <- paste(vals, collapse = ",")
  if (nzchar(prefix)) paste0(sub("\\.$", "", prefix), "=", v) else v
}

#' Is a list a vector in disguise: unnamed, each entry one plain value? A
#' saved trace holds a vector of several values that way.
#' @noRd
event_flat <- function(x) {
  is.null(names(x)) && all(vapply(x, function(e) {
    is.null(e) || (is.atomic(e) && length(e) == 1L)
  }, logical(1)))
}

#' Atomic values as text, numbers to 7 significant digits and whole numbers
#' in full, whatever the session's number options are. Missing values are left
#' out: a saved trace holds them as null, which reads back as nothing, and a
#' whole double as an integer, so the text of a trace and of its file agree.
#' @noRd
event_values <- function(v) {
  if (is.factor(v)) v <- as.character(v)
  v <- v[!is.na(v)]
  if (!length(v)) return(character(0))
  if (!is.numeric(v)) return(with_plain_numbers(as.character(v)))
  one <- function(e) {
    # + 0 turns -0 into 0.
    if (!is.object(e) && abs(e) < 1e15 && e == round(e)) return(sprintf("%.0f", e + 0))
    format(e, digits = 7)
  }
  with_plain_numbers(vapply(v, one, character(1)))
}
