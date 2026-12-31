# core-run-watch.R: following a run while it goes on, and asking it to stop.
#
# A run said nothing a program could read until it returned. hr_watch() runs
# any code of the package and reports what it records as it records it, to a
# function or to a file another process reads. It is a wrapper, not an
# argument of each run function: a read is made of stages that each keep a
# trace of their own, and one watch covers them all. The watches in force are
# in hr_state$watches, innermost last. With none, every hook here returns at
# once and a run is what it was.

#' Follow a run while it goes on
#'
#' `hr_watch()` runs `expr`, any harnessr call, and reports its progress as it
#' happens: each request as it is sent and answered, each tool call, each
#' question put to an approver, and what has been spent so far. The report goes
#' to `listener`, a function in this session, to `dir`, a folder another
#' process can read while the run goes on, or to both.
#'
#' A watch changes nothing about the run. Its result and trace are the same as
#' without one, the listener's random numbers do not move the run's, and
#' requests the listener makes are not reported. An error in the listener does
#' not stop the run: it is reported as an event, and `hr_watch()` warns once,
#' with class `hr_listener_error`, when the run is over.
#'
#' Events hold no prompt, reply or tool output. Their text is cut to 300
#' characters, and credentials in it are masked whatever
#' `hr_options(mask_secrets = )` says. File names, commands named in a question
#' and error messages can still be private, so keep `dir` as you would a trace.
#'
#' @section Events:
#' An event is a named list, and one line of JSON in `progress.jsonl`:
#' \describe{
#'   \item{`seq`, `time`}{Its number in this watch, and the time in UTC.}
#'   \item{`event`}{`"run_start"`, `"run_end"`; `"start"` and `"end"` of a
#'     request or tool call; `"ask"` for a question put to an approver;
#'     `"note"` for anything else recorded, such as a document begun or a
#'     guard that fired; `"stop"` when a request to stop was seen; and
#'     `"listener_error"`.}
#'   \item{`label`, `note`}{What it was, as in [hr_trace_events()], and a few
#'     words about it.}
#'   \item{`run_id`, `source`}{The run and document, when known.}
#'   \item{`ok`}{Whether it worked, for an `"end"` and `"run_end"`. A
#'     `"run_end"` has none when `expr` was left before its end and no error
#'     or interrupt was seen, as with `return()`; its `note` says so.}
#'   \item{`usd`, `usd_total`, `calls`}{What this request cost, what the watched
#'     requests have cost so far and how many there were. A cached request costs
#'     0. `usd` is missing for a model with no registered price, and
#'     `usd_unknown` counts those requests, which `usd_total` leaves out.}
#' }
#' A field with no value is left out. Requests made in parallel worker
#' processes are reported when their batch returns. Requests made without a
#' trace are not recorded, so they are not reported.
#'
#' @section Stopping:
#' [hr_request_stop()] asks the run in `dir` to stop, from any process. The
#' request in hand is finished and no other is sent. The request to stop is
#' removed when `hr_watch()` ends, or, when one watch runs inside another on
#' the same folder, when the outer one ends. One left by a process that was killed stops
#' the next watched run in that folder at once.
#'
#' @param expr The code to run, such as a call to [gr_read_many()] or
#'   [ag_run()].
#' @param listener `NULL`, or a function of one argument, the event.
#' @param dir `NULL`, or a folder, created if needed. Events are added to
#'   `progress.jsonl` in it.
#' @return The value of `expr`.
#' @seealso [hr_request_stop()], [hr_progress()] to report from your own code,
#'   [hr_trace_events()] for the full record afterwards,
#'   `vignette("runs")`, section "Following and stopping a run"
#' @family harness
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "12.1 million euros")
#' said <- character(0)
#' a <- hr_watch(
#'   answer_document(gr_example(), "What was revenue?", "fast", client = cl),
#'   listener = function(e) said <<- c(said, paste(e$event, e$label)))
#' said
hr_watch <- function(expr, listener = NULL, dir = NULL) {
  if (is.null(listener) && is.null(dir)) {
    gr_abort("Give `listener`, `dir` or both.", class = "gr_bad_setting")
  }
  if (!is.null(listener) && !is.function(listener)) {
    gr_abort("`listener` must be NULL or a function of one event.", class = "gr_bad_setting")
  }
  if (!is.null(dir)) {
    dir <- watch_dir(dir)
    if (!dir.exists(dir) && !dir.create(dir, recursive = TRUE, showWarnings = FALSE)) {
      gr_abort(sprintf("Could not create the folder '%s'.", dir), class = "gr_bad_setting")
    }
    # The run may change the working directory.
    dir <- normalizePath(dir)
  }
  w <- new.env(parent = emptyenv())
  w$listener <- listener
  w$dir <- dir
  w$seq <- 0L
  w$calls <- 0L
  w$usd <- 0
  w$unknown <- 0L
  w$failed <- 0L
  w$first_error <- NULL
  w$busy <- FALSE
  w$stop_seen <- FALSE
  before <- hr_state$watches
  hr_state$watches <- c(before, list(w))
  finished <- NA
  problem <- NULL
  on.exit({
    # return() leaves by the same kind of jump as a handler of the caller's
    # takes, and nothing here can tell the two apart, so neither is claimed.
    if (is.na(finished)) problem <- "left before its end, by return() or another jump"
    watch_send(w, list(event = "run_end", label = "run", ok = finished, note = problem))
    hr_state$watches <- before
    # An outer watch on this folder has the same request still to answer.
    outer <- any(vapply(before, function(b) identical(b$dir, dir), NA))
    if (!is.null(dir) && !outer) unlink(watch_stop_file(dir), expand = FALSE)
    if (w$failed > 0L) {
      gr_warn(sprintf("The listener or progress file failed %d time(s) and the run went on: %s",
                      w$failed, w$first_error), class = "hr_listener_error")
    }
  })
  watch_send(w, list(event = "run_start", label = "run"))
  out <- withVisible(withCallingHandlers(expr, error = function(e) {
    finished <<- FALSE
    problem <<- conditionMessage(e)
  }, interrupt = function(c) {
    finished <<- FALSE
    problem <<- "interrupted"
  }))
  finished <- TRUE
  problem <- NULL
  if (out$visible) out$value else invisible(out$value)
}

#' Report progress from your own code
#'
#' `hr_progress()` sends one event to every [hr_watch()] in force, and does
#' nothing when there is none. The package uses it where a run does something
#' its trace records only afterwards, such as starting a tool.
#'
#' @param label What it is about, one string.
#' @param note A few words, or `NULL`.
#' @param event `"note"`, `"start"`, `"end"` or `"ask"` (a question waits for
#'   an answer).
#' @return `NULL`, invisibly.
#' @seealso [hr_watch()],
#'   `vignette("runs")`, section "Following and stopping a run"
#' @family harness
#' @export
#' @examples
#' hr_watch({
#'   hr_progress("import", "3 files found")
#'   "done"
#' }, listener = function(e) cat(e$event, e$label, e$note, "\n"))
hr_progress <- function(label, note = NULL, event = c("note", "start", "end", "ask")) {
  event <- match.arg(event)
  if (!is_nonblank(label)) gr_abort("`label` must be one string.", class = "gr_bad_setting")
  watch_all(list(event = event, label = label, note = note))
}

#' Ask a run to stop
#'
#' `hr_request_stop()` asks a run to stop, from this session or any other
#' process on the machine, by writing a file named `STOP` into `dir`: the
#' folder given to [hr_watch()], or an [ag_run()]'s run folder.
#' `hr_stop_requested()` says whether a watched run has been asked to, for a
#' loop of your own.
#'
#' The run looks between requests. It finishes the one in hand and sends no
#' other.
#'
#' * A reading run keeps the documents it has read, in its result and its
#'   `store`. The document it was on is marked `"failed"` and the rest
#'   `"skipped"`, both with the reason, so the same call with the same `store`
#'   reads only those. A single read returns a partial answer.
#' * A coding run ends with status `"stopped"`, never `"passed"`, with its
#'   checkpoint and trace written. [ag_resume()] continues it.
#'
#' The trace of a run stopped through [hr_watch()] has `stop_reason`
#' `"stopped"`. A batch already sent to parallel workers is finished first.
#'
#' @param dir The run's folder, which must exist.
#' @return `hr_request_stop()`: the path of the file, invisibly.
#'   `hr_stop_requested()`: `TRUE` or `FALSE`.
#' @seealso [hr_watch()], [ag_resume()],
#'   `vignette("runs")`, section "Following and stopping a run"
#' @family harness
#' @export
#' @examples
#' dir <- tempfile("watch-")
#' cl <- hr_mock_client(function(m, p) "an answer")
#' hr_watch({
#'   hr_request_stop(dir)
#'   hr_call(cl, "A question?", trace = hr_trace())$error
#' }, dir = dir)
hr_request_stop <- function(dir) {
  dir <- watch_dir(dir)
  if (!dir.exists(dir)) {
    gr_abort(sprintf("There is no folder '%s', so no run to stop.", dir), class = "gr_bad_setting")
  }
  path <- watch_stop_file(dir)
  if (!file.exists(path) && !file.create(path, showWarnings = FALSE)) {
    gr_abort(sprintf("Could not write '%s', so the run was not asked to stop.", path),
             class = "gr_bad_setting")
  }
  invisible(path)
}

#' @rdname hr_request_stop
#' @export
hr_stop_requested <- function() {
  for (w in hr_state$watches) {
    if (!is.null(w$dir) && file.exists(watch_stop_file(w$dir))) {
      # Not while a listener runs: a busy watch would drop the event.
      if (!w$stop_seen && !w$busy) {
        w$stop_seen <- TRUE
        watch_send(w, list(event = "stop", label = "stop", note = "asked to stop"))
      }
      return(TRUE)
    }
  }
  FALSE
}

#' The file whose presence asks a run to stop: the one an agent run looks for
#' in its run folder too.
#' @noRd
watch_stop_file <- function(dir) file.path(dir, "STOP")

#' A folder argument, checked and expanded.
#' @noRd
watch_dir <- function(dir) {
  if (!is_nonblank(dir)) gr_abort("`dir` must be one folder path.", class = "gr_bad_setting")
  path.expand(dir)
}

#' Send an event to every watch in force.
#' @noRd
watch_all <- function(e) {
  for (w in hr_state$watches) watch_send(w, e)
  invisible(NULL)
}

#' Text for an event: one line, credentials masked, cut to 300 characters.
#' Masked before it is cut, so a cut never leaves half a credential.
#' @noRd
watch_text <- function(x) {
  x <- as_chr1(x, NA_character_)
  if (is.na(x)) return(NULL)
  x <- mask_secrets(x, outbound_secret_values())$text
  x <- gsub("[[:space:][:cntrl:]]+", " ", mask_valid_utf8(x))
  if (nchar(x) > 300L) paste0(substr(x, 1L, 297L), "...") else x
}

#' Send one event to one watch. Nothing it does reaches the run: an error is
#' kept for the end, a warning is dropped, and the random number stream is
#' put back. `busy` keeps what the listener itself does from being reported,
#' to this watch, which would call it again without end, or to another in
#' force, which would take it for the run's.
#' @noRd
watch_send <- function(w, e) {
  if (w$busy) return(invisible(NULL))
  idle <- c(list(w), Filter(function(o) !o$busy && !identical(o, w), hr_state$watches))
  on.exit(for (o in idle) o$busy <- FALSE)
  for (o in idle) o$busy <- TRUE
  w$seq <- w$seq + 1L
  for (k in c("label", "note", "source", "run_id")) e[[k]] <- watch_text(e[[k]])
  full <- c(list(seq = w$seq, time = utc_stamp(Sys.time())), e,
            list(usd_total = w$usd, calls = w$calls),
            if (w$unknown > 0L) list(usd_unknown = w$unknown))
  full <- full[!vapply(full, function(v) is.null(v) || (length(v) == 1L && is.na(v)), NA)]
  attempt <- function(code) {
    tryCatch(withCallingHandlers({
      code
      NULL
    }, warning = function(c) invokeRestart("muffleWarning")),
    error = function(err) watch_text(conditionMessage(err)) %||% "unknown error")
  }
  write <- function(x) {
    if (is.null(w$dir)) return(NULL)
    attempt({
      line <- mark_utf8(as.character(jsonlite::toJSON(label_utf8_deep(x), auto_unbox = TRUE, digits = NA)))
      # As bytes: cat() writes a letter the session's locale lacks as <U+00E9>.
      f <- file.path(w$dir, "progress.jsonl")
      # A line that a crash cut off must not take this one with it.
      if (ends_mid_line(f)) line <- c("", line)
      con <- file(f, open = "ab")
      tryCatch(writeLines(line, con, useBytes = TRUE), finally = close(con))
    })
  }
  bad <- write(full)
  if (!is.null(w$listener)) {
    said <- keep_caller_rng(attempt(w$listener(full)))
    if (!is.null(said)) {
      w$seq <- w$seq + 1L
      write(list(seq = w$seq, time = utc_stamp(Sys.time()), event = "listener_error",
                 label = "listener", note = said))
      bad <- said
    }
  }
  if (!is.null(bad)) {
    w$failed <- w$failed + 1L
    w$first_error <- w$first_error %||% bad
  }
  invisible(NULL)
}

#' Report steps a trace has just recorded: a request as the end of one, with
#' its cost, and any other step as a note.
#' @noRd
watch_steps <- function(trace, steps) {
  if (!length(hr_state$watches)) return(invisible(NULL))
  for (s in steps) {
    e <- list(label = s$label, run_id = trace$run_id,
              source = s[["source", exact = TRUE]] %||% trace$meta[["source", exact = TRUE]])
    if (identical(s[["kind", exact = TRUE]], "local")) {
      detail <- s[["detail", exact = TRUE]]
      tool <- is.list(detail) && identical(detail[["event", exact = TRUE]], "tool")
      e <- c(list(event = if (tool) "end" else "note"), e,
             list(note = typed_event_note(s$label, detail),
                  ok = if (tool) identical(as_chr1(detail$status), "ok")))
    } else {
      usd <- if (isTRUE(s$cached)) 0 else usage_cost(s$model, s$tokens)
      known <- length(usd) == 1L && !is.na(usd)
      for (w in hr_state$watches) if (!w$busy) {
        w$calls <- w$calls + 1L
        if (known) w$usd <- w$usd + usd else w$unknown <- w$unknown + 1L
      }
      e <- c(list(event = "end"), e, list(note = s[["error", exact = TRUE]], ok = isTRUE(s$ok),
                                         usd = if (known) usd))
    }
    watch_all(e)
  }
  invisible(NULL)
}

#' Evaluate `expr` in a worker process and, when `watched`, keep what a watch
#' hears of it on the value, as its attribute "watched", for watch_replay().
#' @noRd
watch_keep <- function(expr, watched) {
  if (!watched) return(expr)
  heard <- list()
  out <- hr_watch(expr, listener = function(e) heard[[length(heard) + 1L]] <<- e)
  if (!is.null(out)) attr(out, "watched") <- heard
  out
}

#' Report here the events watch_keep() kept in a worker: the end of each request
#' and tool call, questions and notes, as watch_steps() does for a batch.
#' @noRd
watch_replay <- function(events) {
  if (!length(hr_state$watches)) return(invisible(NULL))
  calls <- unknown <- 0L
  for (e in events) {
    # The worker's own totals say which events are requests. By `[[`: `$` takes
    # `usd_total` for a `usd` that is not there.
    more <- (e[["calls"]] %||% 0L) - calls
    blind <- (e[["usd_unknown"]] %||% 0L) - unknown
    calls <- calls + more
    unknown <- unknown + blind
    if (more > 0L) for (w in hr_state$watches) if (!w$busy) {
      w$calls <- w$calls + more
      w$unknown <- w$unknown + blind
      w$usd <- w$usd + (e[["usd"]] %||% 0)
    }
    if (!e$event %in% c("end", "ask", "note")) next
    watch_all(e[setdiff(names(e), c("seq", "time", "usd_total", "calls", "usd_unknown"))])
  }
  invisible(NULL)
}

#' Report a request about to be sent.
#' @noRd
watch_request <- function(trace, label) {
  if (!length(hr_state$watches) || !inherits(trace, "gr_trace")) return(invisible(NULL))
  watch_all(list(event = "start", label = label, run_id = trace$run_id,
                 source = trace$meta[["source", exact = TRUE]]))
}
