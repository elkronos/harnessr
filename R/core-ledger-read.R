# core-ledger-read.R: a saved trace, read back as a trace.
#
# hr_trace_save() wrote a run to a file, and hr_replay_client() could replay
# it, but nothing turned the file back into a trace: print(), as.data.frame(),
# hr_trace_summary() and hr_trace_cost() all need a gr_trace, so a run saved
# yesterday could be replayed but not read. hr_trace_read() builds one from
# the file, field by field, and marks it as a record (class hr_trace_saved),
# which every function that writes to a trace refuses (trace_writable()).

#' Read a saved trace
#'
#' `hr_trace_read()` reads a trace written by [hr_trace_save()] (or the JSON
#' [as_json()] writes for a trace or an answer) back into a trace. [print()], [as.data.frame()],
#' [hr_trace_summary()], [hr_trace_cost()] and [hr_replay_client()] work on it
#' as on the trace of a run in your session.
#'
#' The trace read back is a record of a run that has ended, so you cannot
#' add to it: [hr_call()], [hr_conversation()], [hr_embed()], [hr_judge()],
#' [hr_signal()] and [hr_effort_event()] refuse it with an error of class
#' `gr_trace_readonly` before they send or record anything, and
#' so does every function that records into a trace. Record new requests on a
#' trace from [hr_trace()]. [hr_trace_save()] can save it again, to mask a
#' copy for example; the copy keeps the run's `run_id`.
#'
#' `hr_trace_read()` reads JSON only, not a `gr_trace` saved with
#' [saveRDS()]: reading an `.rds` file safely needs a reader that rebuilds the trace from plain fields,
#' which a later version will add. Until 1.0.0, [print()] and
#' [as.data.frame()] keep working on such a trace once you have loaded it with
#' [readRDS()] yourself, from a file you trust.
#'
#' @section What is read:
#' Each top-level field of the file is checked against the type it must have
#' (a string, a number, a list of fields, a list of entries), and a field of
#' the wrong type raises `gr_replay_unreadable` naming it. Each entry of
#' `steps`, `errors` and `refusals` must be a set of named fields, and so must
#' a step's `tokens`; an entry that is not raises `gr_replay_unreadable`
#' naming it, `steps[[2]]` for example. A field that is missing is `NULL` or
#' `NA` in the trace, never an error. `started` is read back as a date-time
#' from its UTC stamp. `calls`, `cached`, `tokens_in`, `tokens_out` and
#' `embed_tokens` are taken from the file's `summary`, which holds the values
#' the run counted; a file without one, or whose entry is not a whole number
#' from 0 to 2147483647, has that counter counted from its steps, where a
#' request whose step was lost is not counted. A count summed from the steps
#' stops at 2147483647. Past those checks, the steps, errors and refusals are
#' kept as the file has them.
#'
#' The run's governor, when the file has one, is read back as an
#' [hr_governor()] with the limits the file holds, so the trace prints it and
#' [hr_trace_save()] writes it again. It limits nothing, since the trace takes
#' no new requests. A limit the file holds as `null` (no limit, or `Inf`) is
#' `NULL`.
#'
#' The state of an [hr_effort_escalate()] policy, which [hr_trace_save()]
#' writes as `effort_state` when a policy sent a request on the trace, is
#' read back too, and so are the raises of traces folded into it
#' (`effort_folded`), so [hr_effort_log()] lists the raises of the run. A file
#' without them, from a run with no policy or from an older harnessr, gives an
#' empty log.
#'
#' A whole number no double holds, such as a long 64-bit id in the run's
#' `meta`, is read as text with every digit.
#'
#' @section Fields only a trace read back has:
#' \describe{
#'   \item{`source`}{The file's name (its [basename()]), `"<text>"` for JSON
#'     text, or `"<object>"` for a parsed list or a trace.}
#'   \item{`masked_at_save`}{The file's top-level `masked` count, from a save
#'     under `hr_options(mask_secrets = TRUE)`, else `NA`.}
#'   \item{`legacy_version`}{The trace files [hr_trace_save()] writes carry no
#'     format version yet, so the version of the package that wrote the file
#'     stands in for one: `meta$harnessr`, else `meta$readgpt` (where every
#'     version so far writes it), else `NA`.}
#'   \item{`usage_provenance`}{`"recorded"` when every request's step says
#'     where its token counts came from, and `"unknown_legacy"` when some step
#'     does not (a reply cached or recorded before that was kept).}
#'   \item{`params_kind`}{`"sent"` when every model call's step holds the
#'     request as it was sent (`params_sent`), and `"requested"` when some
#'     step holds only what the call asked for.}
#'   \item{`tz`}{How local step times are placed: `"saved"` when the file
#'     holds `utc_offset`, `"inferred"` when the offset is read from the
#'     steps that hold their time in UTC, and `"unknown"` when neither is
#'     there. Then local steps cannot be placed in time, and `elapsed_s` in [hr_trace_summary()] is the
#'     measured parts, which can differ from what the live trace showed.}
#' }
#'
#' @param source A path to a file written by [hr_trace_save()], the JSON text
#'   of a trace, a trace parsed with
#'   `jsonlite::fromJSON(path, simplifyVector = FALSE)`, an answer holding a
#'   trace, or a `gr_trace`.
#' @return A `gr_trace` with class `c("hr_trace_saved", "gr_trace")`. A path
#'   that does not exist raises `gr_file_not_found`. A file or text that is not
#'   a trace, steps read as a data frame (what `jsonlite::fromJSON()` makes of
#'   them by default), a list holding something other than plain data, and a
#'   field of the wrong type raise `gr_replay_unreadable`. A file with a
#'   format version raises `hr_file_newer`, since no version of the trace
#'   format exists yet.
#' @seealso [hr_trace_save()], [hr_replay_client()], [hr_trace_summary()],
#'   [hr_trace()],
#'   `vignette("sharing")`, section "Reading a saved trace"
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' tr <- hr_trace()
#' invisible(hr_call(cl, "What was revenue?", trace = tr))
#' f <- tempfile(fileext = ".json")
#' hr_trace_save(tr, f)
#'
#' back <- hr_trace_read(f)
#' hr_trace_summary(back)[, c("calls", "tokens_in", "tokens_out")]
#' back$source
#'
#' # A record: nothing more can be recorded on it.
#' tryCatch(hr_call(cl, "And costs?", trace = back),
#'          gr_trace_readonly = function(e) "refused")
hr_trace_read <- function(source) {
  label <- "<object>"
  from_text <- FALSE
  if (is.character(source) && length(source) == 1L && !is.na(source)) {
    from_text <- TRUE
    text <- inherits(source, "json") ||
      (!file.exists(source) && grepl("^\\s*\\{", source, useBytes = TRUE))
    label <- if (text) "<text>" else basename(source)
  } else if (is.list(source) && !inherits(source, "gr_trace")) {
    # An answer keeps its trace, an environment, in `$trace`: that trace is
    # the record. Any other list must be plain data all the way down.
    inner <- source[["trace", exact = TRUE]]
    if (is.null(source[["steps", exact = TRUE]]) && inherits(inner, "gr_trace")) {
      source <- inner
    } else if (!is_plain_data(source)) {
      gr_abort(paste0("`source` holds something other than plain data (an environment, a ",
                      "function or the like), so it is not a parsed trace. Pass the path of ",
                      "a file written by hr_trace_save(), or the JSON text of a trace."),
               class = "gr_replay_unreadable")
    }
  }
  obj <- if (inherits(source, "gr_trace")) trace_save_list(source) else replay_read(source)
  # Read from JSON, every field has the type a JSON reader gives it. A list
  # built in R, or a trace in this session, is passed through the same writer
  # and reader, so the checks below see one shape whatever the input.
  if (!from_text) obj <- trace_as_read(obj)
  trace_from_json(obj, label)
}

#' The top-level fields of a saved trace and the JSON type each must have.
#'
#' "string", "number" (also an integer), "count" (a whole number), "flag"
#' (true or false), "object" (a list of named fields) and "array" (a list of
#' entries). `null` passes for every type and reads as missing. A field not
#' named here is ignored.
#' @noRd
.hr_trace_types <- c(
  run_id = "string", started = "string", meta = "object", actor = "object",
  config = "object", summary = "object", steps = "array", errors = "array",
  budget_stop = "flag", stop_reason = "string", spent_usd = "number",
  replayed_usd = "number", refusals = "array", governor = "object", masked = "count",
  utc_offset = "number", hr_schema_version = "count", effort_state = "object",
  effort_folded = "array"
)

#' The fields of a saved governor and the JSON type each must have, as
#' .hr_trace_types. `allowed_models` is an array of strings.
#' @noRd
.hr_governor_types <- c(
  max_calls = "number", max_cost_usd = "number", max_tokens_total = "number",
  max_output_tokens = "number", allowed_models = "array", allow_unpriced = "flag",
  reserve_calls = "number", reserve_usd = "number", max_steps = "number",
  max_wall_clock_s = "number"
)

#' Does `v`, read from JSON, have the type `type` names? NULL always does.
#' @noRd
json_type_ok <- function(v, type) {
  if (is.null(v)) return(TRUE)
  one <- length(v) == 1L && !is.list(v)
  switch(type,
         string = one && is.character(v),
         number = one && is.numeric(v) && !is.na(v),
         count = one && is.numeric(v) && !is.na(v) && is.finite(v) && v == round(v) && v >= 0 &&
           v <= .Machine$integer.max,
         flag = one && is.logical(v) && !is.na(v),
         object = is.list(v) && (!length(v) || !is.null(names(v))),
         array = is.list(v) && is.null(names(v)),
         FALSE)
}

#' Check the fields of `obj` named in `types`; raise gr_replay_unreadable
#' naming the first one of the wrong type. `where` prefixes the field name.
#' @noRd
check_json_types <- function(obj, types, where = "") {
  for (f in intersect(names(types), names(obj))) {
    if (!json_type_ok(obj[[f]], types[[f]])) {
      want <- switch(types[[f]], string = "a string", number = "a number",
                     count = "a whole number from 0 to 2147483647", flag = "true or false",
                     object = "a set of named fields", array = "a list")
      gr_abort(sprintf("The trace's `%s%s` must be %s or null.", where, f, want),
               class = "gr_replay_unreadable")
    }
  }
  invisible(obj)
}

#' Check the entries of a saved trace's steps, errors and refusals: each must
#' be a set of named fields, and a step's `tokens`, when present, as well.
#' The functions that read a trace take these apart with `$`, which fails on
#' a number or a string with a base R error rather than a classed one.
#' @noRd
check_json_entries <- function(obj) {
  for (f in c("steps", "errors", "refusals")) {
    xs <- obj[[f]]
    for (i in seq_along(xs)) {
      x <- xs[[i]]
      if (is.null(x) || !json_type_ok(x, "object")) {
        gr_abort(sprintf("The trace's `%s[[%d]]` must be a set of named fields.", f, i),
                 class = "gr_replay_unreadable")
      }
      if (f == "steps") check_json_types(x, c(tokens = "object"), sprintf("steps[[%d]]$", i))
    }
  }
  invisible(obj)
}

#' A saved trace, parsed with simplifyVector = FALSE, as a read-only
#' gr_trace. `source` is what hr_trace_read() was given, for the `source`
#' field. The run store reads its traces through this as well.
#' @noRd
trace_from_json <- function(obj, source = "<object>") {
  check_json_types(obj, .hr_trace_types)
  check_json_entries(obj)
  if (!is.null(obj[["hr_schema_version"]])) {
    gr_abort(sprintf(paste0("This trace file has format version %s, and this version of ",
                            "harnessr reads only trace files without one. Update harnessr to ",
                            "read it."), format(obj[["hr_schema_version"]])),
             class = "hr_file_newer")
  }
  steps <- obj[["steps"]] %||% list()
  e <- new.env(parent = emptyenv())
  e$run_id <- as_chr1(obj[["run_id"]], NA_character_)
  e$started <- parse_started(obj[["started"]])
  # A fractional second can round down when converted to a double. Keep the
  # original UTC text for a later save. The time parser accepts trailing text.
  stamp <- as_chr1(obj[["started"]], NA_character_)
  if (!is.na(e$started) &&
      grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?Z$", stamp)) {
    e$started_stamp <- stamp
  }
  e$utc_offset <- as_num1(obj[["utc_offset"]], NA_real_)
  e$actor <- trace_actor(obj[["actor"]])
  e$config <- obj[["config"]]
  e$meta <- obj[["meta"]] %||% list()
  e$steps <- steps
  counts <- trace_counts(obj[["summary"]], steps)
  for (f in names(counts)) e[[f]] <- counts[[f]]
  e$errors <- obj[["errors"]] %||% list()
  e$budget_stop <- isTRUE(obj[["budget_stop"]])
  e$stop_reason <- as_chr1(obj[["stop_reason"]], NA_character_)
  e$spent_usd <- as_num1(obj[["spent_usd"]], 0)
  e$replayed_usd <- as_num1(obj[["replayed_usd"]], 0)
  e$refusals <- obj[["refusals"]] %||% list()
  e$governor <- governor_from_json(obj[["governor"]])
  effort <- effort_state_from_json(obj[["effort_state"]])
  if (!is.null(effort)) e$effort_state <- effort
  folded <- effort_rows_from_json(obj[["effort_folded"]], "effort_folded")
  if (length(folded)) e$effort_folded <- folded
  e$source <- as_chr1(source, "<object>")
  e$masked_at_save <- as_int1(obj[["masked"]], NA_integer_)
  meta <- if (is.list(obj[["meta"]])) obj[["meta"]] else list()
  e$legacy_version <- as_chr1(meta[["harnessr", exact = TRUE]] %||%
                                meta[["readgpt", exact = TRUE]], NA_character_)
  reqs <- Filter(function(s) is.list(s) && !identical(s$kind, "local"), steps)
  e$usage_provenance <- if (all(vapply(reqs, function(s) {
    is.list(s$tokens) && !is.na(as_chr1(s$tokens$provenance, NA_character_))
  }, logical(1)))) "recorded" else "unknown_legacy"
  # An embeddings request records no params_sent at any version.
  calls <- Filter(function(s) !identical(s$kind, "embedding"), reqs)
  e$params_kind <- if (all(vapply(calls, function(s) is.list(s$params_sent), logical(1)))) {
    "sent"
  } else {
    "requested"
  }
  e$tz <- if (!is.na(e$utc_offset)) "saved"
          else if (!is.na(at_offset(Filter(is.list, steps)))) "inferred"
          else "unknown"
  class(e) <- c("hr_trace_saved", "gr_trace")
  e
}

#' A trace's `started` stamp (ISO 8601 in UTC with a trailing Z, as
#' utc_stamp() writes it) as a POSIXct, NA when it is missing or unreadable.
#' @noRd
parse_started <- function(x) {
  s <- parse_utc_stamp(x)
  as.POSIXct(s, origin = "1970-01-01", tz = "UTC")
}

#' The counters of a saved trace: from its `summary`, which holds the values
#' the run counted, else counted from its steps. Steps do not restate every
#' rule the live counters follow, so they are the fallback only. A token total
#' past the integer range is a whole double, as the live counter is.
#' @noRd
trace_counts <- function(summary, steps) {
  s <- if (is.list(summary)) summary else list()
  steps <- Filter(is.list, steps)
  req <- Filter(function(st) !identical(st$kind, "local"), steps)
  emb <- Filter(function(st) identical(st$kind, "embedding"), req)
  chat <- Filter(function(st) !identical(st$kind, "embedding"), req)
  # A token count that is not a finite number counts as 0.
  tok <- function(sts, f) {
    n <- sum(vapply(sts, function(st) {
      v <- if (is.list(st$tokens)) st$tokens[[f]] else NULL
      if (json_type_ok(v, "number") && is.finite(as_num1(v, 0))) as_num1(v, 0) else 0
    }, numeric(1)))
    token_count(trunc(n))
  }
  # Each counter is taken from the steps only when the summary has no usable
  # entry for it.
  from_steps <- list(
    calls = function() length(req),
    cached = function() sum(vapply(req, function(st) isTRUE(st$cached), logical(1))),
    tokens_in = function() tok(chat, "input"),
    tokens_out = function() tok(chat, "output"),
    embed_tokens = function() tok(emb, "input")
  )
  out <- lapply(names(from_steps), function(f) {
    v <- s[[f]]
    # A token total may be past the integer range; a number of requests may not.
    ok <- !is.null(v) && if (f %in% c("calls", "cached")) json_type_ok(v, "count") else {
      json_type_ok(v, "number") && is.finite(v) && v >= 0 && v == round(v)
    }
    token_count(if (ok) v else from_steps[[f]]())
  })
  stats::setNames(out, names(from_steps))
}

#' A saved governor as an hr_governor, or NULL.
#'
#' Reclassed rather than dropped, so the trace read back prints its limits
#' and hr_trace_save() writes them again. Not rebuilt through hr_governor():
#' that fills a field the file holds as null from this session's options, and
#' the file cannot tell no limit from an infinite one. The trace read back
#' takes no requests, so the governor limits nothing.
#' @noRd
governor_from_json <- function(g) {
  if (is.null(g) || !length(g)) return(NULL)
  check_json_types(g, .hr_governor_types, "governor$")
  models <- g[["allowed_models"]]
  if (!is.null(models)) {
    if (!all(vapply(models, function(m) is.character(m) && length(m) == 1L, logical(1)))) {
      gr_abort("The trace's `governor$allowed_models` must be a list of model names.",
               class = "gr_replay_unreadable")
    }
    models <- unlist(models, use.names = FALSE)
  }
  gov <- list(max_calls = g[["max_calls"]], max_cost_usd = g[["max_cost_usd"]],
              max_tokens_total = g[["max_tokens_total"]], max_output_tokens = g[["max_output_tokens"]],
              allowed_models = models, allow_unpriced = g[["allow_unpriced"]])
  if (!is.null(g[["reserve_calls"]])) gov$reserve_calls <- g[["reserve_calls"]]
  if (!is.null(g[["reserve_usd"]])) gov$reserve_usd <- g[["reserve_usd"]]
  if (!is.null(g[["max_steps"]])) gov$max_steps <- as.numeric(g[["max_steps"]])
  if (!is.null(g[["max_wall_clock_s"]])) gov$max_wall_clock_s <- as.numeric(g[["max_wall_clock_s"]])
  structure(gov, class = "hr_governor")
}

#' Refuse to write to a trace read back with hr_trace_read().
#'
#' Called by every public function that takes a trace to record on, before it
#' sends or records anything, and by every internal function that writes to
#' a trace, as a backstop. A live trace passes untouched.
#' @noRd
trace_writable <- function(trace) {
  if (inherits(trace, "hr_trace_saved")) {
    gr_abort(sprintf(paste0("This trace was read from %s with hr_trace_read(); it is the record ",
                            "of a run that has ended, and nothing can be recorded on it. Record ",
                            "new requests on a trace from hr_trace()."),
                     as_chr1(get0("source", envir = trace, inherits = FALSE), "a file")),
             class = "gr_trace_readonly")
  }
  invisible(trace)
}
