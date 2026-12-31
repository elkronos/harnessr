# core-ui-report.R: one trace as a single HTML page.
#
# A trace could be printed, summed, priced and listed, each in the R session
# that holds it. A reviewer of someone else's run needs a file instead: one
# that opens without R, a server or a key, and that holds no prompt, reply or
# path unless the person who wrote it asked for them. hr_trace_html() writes
# that file from the core's own views of the trace (hr_trace_summary(),
# hr_trace_cost(), as.data.frame(), hr_trace_events()) with the HTML helpers
# in core-util-html.R, so it calls nothing in the document layer.
#
# The page is built in three steps, so a report of several traces can reuse
# the last two: report_inputs() turns `x` into a list of traces,
# report_prepare() masks one trace and keeps what the page may show of it, and
# report_trace_body() writes that trace's sections. report_page() wraps the
# sections in the page.

#' Write traces as an HTML report
#'
#' Writes one or more traces as one HTML file that opens in any browser, with
#' no JavaScript, no remote fonts, styles or images, and nothing to install.
#' Use it to look over a run or a benchmark, or to hand one to someone who
#' does not use R.
#'
#' The page of one trace lists, in order: a header with the run's id, start
#' time (UTC), models, the version of harnessr that recorded it, the name of
#' the file it was read from and two masking counts; a summary table; the
#' cost by model; the refusals, budget stop and errors, when the run had any;
#' automatic reading choices when the trace records them (see [hr_decisions()]);
#' the requests another model answered than the one asked for, when there are
#' any; each request in a disclosure you open with a click; the events of
#' [hr_trace_events()]; a section for each type of event recorded with
#' [hr_trace_event()], such as tool calls and policy decisions, when there
#' are any; and a conversation section when there is one (see
#' "Conversation" below). The report prices costs with the prices registered
#' in your session when you write it, as [hr_trace_cost()] does. A
#' signal is listed only as an event, with its advisory note: the page holds
#' no accuracy figure and no judge column.
#'
#' Every report masks key-shaped strings, whatever
#' `hr_options("mask_secrets")` says, and masks them before it escapes the
#' text for HTML, so a key next to a character such as `&` is still found. The header
#' of each trace gives two counts: the strings masked when the file was
#' saved, and the strings masked in this report. The conversation section
#' gives its own count.
#'
#' The function returns the path and never opens a browser. Open the file
#' with `utils::browseURL(path)` when you want to look at it.
#'
#' @section Several traces:
#' A report of several traces starts with a table of runs, one row per
#' trace, grouped by the arm each trace recorded in `meta$recipe`, with the
#' status of each run in words, its calls, errors, tokens and cost. One
#' section per trace follows, with the sections above under its own
#' heading. A benchmark from [hr_benchmark()] or [hr_bench_read()] gives
#' the trace of each run, `attr(x, "traces")`, in that table and those
#' sections, and its own trace, `attr(x, "trace")`, which holds the
#' requests of every run, as a header, summary and cost of the whole
#' benchmark. The page holds no score.
#'
#' Each heading names the trace's number and the arm, item and run it
#' recorded (`meta$recipe`, `meta$item`, `meta$run`). The report ignores the
#' names of a list: a trace that recorded no arm goes under "No arm recorded"
#' whatever its name in the list. A run that used a model with no price
#' registered shows a dash for its cost in the table of runs, with a note
#' under the table; that run's own cost section names the model.
#'
#' An input that is not a trace, such as an empty vector, a number, a
#' missing value or a list inside the list, raises an error of class
#' `hr_report_unsupported`. So does a path or an entry that
#' [hr_trace_read()] cannot read; that error also has the class
#' `gr_replay_unreadable`, as from [hr_trace_read()] itself, and
#' `gr_file_not_found` when there is no such file.
#'
#' @section Conversation:
#' With `conversation`, the page gets a conversation section after the
#' events of the trace the conversation was recorded in, or last when that
#' trace is not among `x`. It lists the turns as they stand now, with role,
#' origin, tag, tokens, a column "in the last request" (the `sent` column of
#' `as.data.frame(conversation)`, which describes the last request only)
#' and whether the next request would send each turn whole, masked or inside
#' a summary. Then comes what each request carried: [hr_say()] records in
#' each request's trace step the turns it sent and how, so a request sent
#' before a restart or an unmask shows the turns it masked then. Then the
#' `"conversation.*"` steps of the trace, and, when the conversation keeps
#' a ledger, a count of items by status, the items and the log of changes.
#' The text of each turn and of the ledger is shown only with
#' `text = "collapsed"`. Building the section makes no request: token
#' counts are local and the ledger is read as it is.
#'
#' Without `conversation`, a trace that holds `"conversation.*"` steps gets
#' a conversation section that lists those steps alone.
#'
#' @param x What to report. One trace: a `gr_trace`, from [hr_trace()] or
#'   [hr_trace_read()], or anything [hr_trace_read()] accepts for one trace
#'   (the path of a file written by [hr_trace_save()], the JSON text of a
#'   trace, a parsed trace or an answer holding a trace). A parsed trace is a
#'   named list, so it is one trace. Several traces: a character vector of
#'   paths, an unnamed list whose entries are each one trace, or a list of
#'   `gr_trace` objects or paths, named or not, such as
#'   `attr(bench, "traces")`. A
#'   benchmark: an `hr_bench` from [hr_benchmark()] or [hr_bench_read()].
#' @param path The file to write. The default is a new file in [tempdir()].
#' @param text What the report holds of the run's text. `"none"`, the
#'   default, leaves out prompts, replies, raw local step details, the
#'   actor names (`owner`, `run_by`, `approved_by`), the `cache_dir` and
#'   `api_base` the run was configured with, the `base_url` each request was
#'   sent to, the host of either address and the folder of the source file;
#'   it keeps numbers, labels, models, errors, refusal reasons and notes.
#'   For an automatic reading choice you see the recipe and the recorded
#'   token count and limit when available, or a note that this was a replay.
#'   Errors and refusal reasons are shown as recorded, with only those names,
#'   paths and addresses replaced by `[withheld]`. A value is replaced
#'   whatever its length, and only as a whole word: an owner `"Ann"` is
#'   replaced in "Ann could not" and left alone in "Annual". A value with no
#'   letter or digit in it, such as a folder `"/"`, is not replaced. The
#'   kind and model of each step are kept as recorded even when one equals
#'   a withheld value, so the counts, the cost and the event sections are
#'   the run's own. A label is kept when the whole of it equals a withheld
#'   value, and has the value replaced when it only contains it: with an
#'   owner `"Annabel"`, a label `"draft for Annabel"` shows as
#'   `"draft for [withheld]"`. The type of a typed event is kept, and so is
#'   the status of a tool call that equals a withheld value; an event's
#'   other fields are withheld. A provider's error can
#'   quote the request, so it can hold part of a prompt. `"collapsed"` adds
#'   each prompt and reply inside a closed disclosure, and the detail of each
#'   event as a column, so the file then holds every prompt and reply of the
#'   run. Share a collapsed report as you
#'   would the prompts themselves.
#' @param conversation `NULL` (the default), or an [hr_conversation()] to
#'   report as described in "Conversation" below. The report reads it and
#'   sends nothing.
#' @param title The page's title and heading. The default is
#'   `"harnessr trace <run_id>"`.
#' @param timeline `FALSE` (the default), or `TRUE` to add a timeline to
#'   each trace's section: a static drawing of the run's steps from left to
#'   right, with a bar for each request (taller for more tokens), a row of
#'   marks for each type of typed event recorded (tool calls, compaction,
#'   guards, run setup and repair rounds) and the cost so far as a line. It
#'   is inline SVG with no script; each mark names its step when hovered,
#'   and the tables below it hold the same facts.
#' @return `path`, invisibly. The file is UTF-8 whatever the session's
#'   locale.
#' @seealso [hr_trace_events()] and [hr_trace_event()] for the events the
#'   report lists, [hr_module_indicators()] for the same trace read by
#'   module, [ag_report()] for the page of a coding-agent run, which
#'   contains this report, [ag_diagnose()] for a folder of runs,
#'   [hr_trace_summary()], [hr_trace_cost()], [hr_trace_read()],
#'   [hr_trace_save()], and `vignette("observe")`
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' tr <- hr_trace()
#' invisible(hr_call(cl, "What was revenue?", trace = tr, label = "ask"))
#' hr_signal("demo.sure", TRUE, tr, item_id = "q1")
#'
#' f <- hr_trace_html(tr, path = tempfile(fileext = ".html"))
#' file.exists(f)
#' # No prompt or reply by default.
#' any(grepl("What was revenue", readLines(f, encoding = "UTF-8"), fixed = TRUE))
#'
#' # With text = "collapsed" each prompt and reply sits in a closed disclosure.
#' g <- hr_trace_html(tr, path = tempfile(fileext = ".html"), text = "collapsed")
#' any(grepl("What was revenue", readLines(g, encoding = "UTF-8"), fixed = TRUE))
#'
#' # Several traces: a table of runs, then a section per trace.
#' tr2 <- hr_trace()
#' invisible(hr_call(cl, "And costs?", trace = tr2, label = "ask"))
#' h <- hr_trace_html(list(tr, tr2), path = tempfile(fileext = ".html"))
#'
#' # A conversation: its turns, and what each request carried.
#' conv <- hr_conversation(cl, system = "Answer in one line.")
#' invisible(hr_say(conv, "What was revenue?"))
#' invisible(hr_say(conv, "In euros?"))
#' k <- hr_trace_html(conv$trace, path = tempfile(fileext = ".html"),
#'                    conversation = conv)
#' any(grepl("Turns carried by request 2", readLines(k, encoding = "UTF-8"),
#'           fixed = TRUE))
#'
#' # A timeline of the run's steps.
#' hr_trace_event(tr, "tool", name = "search", call_id = "c1", status = "ok")
#' tl <- hr_trace_html(tr, path = tempfile(fileext = ".html"), timeline = TRUE)
#' sum(grepl("<svg", readLines(tl, encoding = "UTF-8"), fixed = TRUE))
#' unlink(c(f, g, h, k, tl))
hr_trace_html <- function(x, path = NULL, text = c("none", "collapsed"), conversation = NULL,
                          title = NULL, timeline = FALSE) {
  text <- match.arg(text)
  if (!is.logical(timeline) || length(timeline) != 1L || is.na(timeline)) {
    gr_abort("`timeline` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is.null(conversation) && !inherits(conversation, "hr_conversation")) {
    gr_abort("`conversation` must be an hr_conversation(), or NULL.", class = "gr_bad_setting")
  }
  if (!is.null(title) && (!is.character(title) || length(title) != 1L || is.na(title))) {
    gr_abort("`title` must be one string, or NULL.", class = "gr_bad_setting")
  }
  if (is.null(path)) path <- tempfile(fileext = ".html")
  path <- as_chr1(path)
  if (!nzchar(path)) gr_abort("`path` must be a file name.", class = "gr_bad_setting")
  items <- report_inputs(x)
  single <- length(items) == 1L && identical(items[[1]]$role, "trace")
  # Every number on the page has a point, whatever the session's options say.
  page <- with_plain_numbers(if (single) {
    rp <- report_prepare(items[[1]], text, title)
    rp$timeline <- timeline
    apart <- !is.null(conversation) && !report_conversation_here(conversation, rp)
    report_page(rp$title,
                c(report_trace_body(rp, conversation),
                  if (apart) report_conversation_apart(conversation, text)),
                report_footer())
  } else {
    report_multi_page(items, text, title, conversation, timeline)
  })
  dir <- dirname(path)
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  write_utf8_lines(page, path)
  invisible(path)
}

#' What `x` holds, as a list of items, one per trace: each a list with
#' `input`, what hr_trace_read() is given; `path`, the file it names or NA,
#' resolved here so the report can leave its folder out; and `role`,
#' "trace", or for an hr_bench "benchmark" (its own trace) and "run" (the
#' trace of one run).
#'
#' One trace: a gr_trace, one string, an answer holding a trace, or a parsed
#' trace (a named list). Several: a character vector of more than one, an
#' unnamed list, each entry one trace, or a list of gr_trace objects or
#' paths, named or not. An hr_bench gives its own trace,
#' `attr(x, "trace")`, then each run's trace, `attr(x, "traces")`; a
#' benchmark with no run traces gives its own trace alone, as one trace.
#' An empty value, a benchmark inside a list and a list inside the list are
#' refused here with class hr_report_unsupported; report_prepare() gives the
#' same class to an entry hr_trace_read() cannot read.
#' @noRd
report_inputs <- function(x) {
  unsupported <- function(what) {
    gr_abort(sprintf(paste0("hr_trace_html() cannot report %s. Give it a trace, the path of ",
                            "a saved trace, a vector of paths, an unnamed list of traces or ",
                            "paths, or a benchmark."), what),
             class = "hr_report_unsupported")
  }
  one <- function(v, role = "trace") {
    if (inherits(v, "hr_bench") || (is.list(v) && !inherits(v, "gr_trace") && length(v) &&
                                    is.null(names(v)))) {
      unsupported("a benchmark or a list inside a list")
    }
    if (is.null(v) || !length(v)) unsupported("an empty entry")
    p <- NA_character_
    if (is.character(v) && length(v) == 1L && !is.na(v) && !inherits(v, "json") &&
        file.exists(v)) {
      p <- normalizePath(v, winslash = "/", mustWork = FALSE)
    }
    list(input = v, path = p, role = role)
  }
  if (inherits(x, "hr_bench")) {
    tr <- attr(x, "trace", exact = TRUE)
    runs <- Filter(function(t) inherits(t, "gr_trace"), attr(x, "traces", exact = TRUE) %||% list())
    if (!inherits(tr, "gr_trace") && !length(runs)) {
      gr_abort(paste0("This benchmark holds no trace (`attr(x, \"trace\")` or ",
                      "`attr(x, \"traces\")`), so there is nothing to report."),
               class = "gr_bad_setting")
    }
    if (!length(runs)) return(list(one(tr)))
    own <- if (inherits(tr, "gr_trace")) list(one(tr, "benchmark"))
    return(c(own, lapply(unname(runs), one, role = "run")))
  }
  if (inherits(x, "gr_trace")) return(list(one(x)))
  if (is.null(x) || !length(x)) unsupported("an empty value")
  if (is.character(x) && length(x) > 1L) return(lapply(x, one))
  # A named list of traces, such as attr(bench, "traces"), is several too; a
  # parsed trace never holds a gr_trace. So is a named list of paths, such as
  # list(baseline = "a.json", treatment = "b.json"): a parsed trace has
  # `steps` and `run_id`, and holds more than strings.
  all_traces <- is.list(x) && all(vapply(x, inherits, logical(1), "gr_trace"))
  all_paths <- is.list(x) && is.null(x[["steps", exact = TRUE]]) &&
    is.null(x[["run_id", exact = TRUE]]) &&
    all(vapply(x, function(v) {
      inherits(v, "gr_trace") || (is.character(v) && length(v) == 1L)
    }, logical(1)))
  if (is.list(x) && (is.null(names(x)) || !any(nzchar(names(x))) || all_traces || all_paths)) {
    return(lapply(unname(x), one))
  }
  list(one(x))
}

#' One trace, ready to write: read, masked, and with what the page may show.
#'
#' The trace is written to the list hr_trace_save() writes, read back as JSON
#' would be, masked with mask_secrets_walk() and rebuilt with
#' trace_from_json(), so every view below sees the masked copy and the trace
#' itself is left as it was. The source name and the title are masked with
#' it. `withheld` holds the values a report with text = "none" leaves out
#' wherever they turn up in an error, a reason or a parameter: the actor's
#' names (owner, run_by, approved_by), the configured cache_dir and api_base,
#' each request's base_url, the host and host:port of those two addresses,
#' and the folder of the source file. The actor's system and purpose label
#' the run and name no one, so they stay.
#'
#' `k` is the trace's number in a report of several, NULL in a report of
#' one. With a number, the trace's sections take h3 headings under its own
#' h2, and each caption starts "Trace k: ", so the captions of the page stay
#' apart.
#' @noRd
report_prepare <- function(item, text, title = NULL, k = NULL) {
  tr <- item$input
  if (!inherits(tr, "gr_trace")) {
    refuse <- function(e) {
      what <- if (is.null(k)) "`x`" else sprintf("entry %d of `x`", k)
      gone <- inherits(e, "gr_file_not_found")
      gr_abort(sprintf("hr_trace_html() cannot report %s%s. %s", what,
                       if (gone) "" else ", as it is not a trace", conditionMessage(e)),
               class = c("hr_report_unsupported", "gr_replay_unreadable",
                         if (gone) "gr_file_not_found"))
    }
    tr <- tryCatch(hr_trace_read(tr), gr_replay_unreadable = refuse, gr_file_not_found = refuse)
  }
  saved <- inherits(tr, "hr_trace_saved")
  source <- if (saved) as_chr1(tr$source, "<object>") else "<session>"
  obj <- jsonlite::parse_json(as_json.default(trace_save_list(tr), pretty = FALSE),
                              simplifyVector = FALSE)
  m <- mask_secrets_walk(list(trace = obj, source = source, title = title))
  opts <- if (is.list(obj$config)) obj$config$options else NULL
  actor <- if (is.list(obj$actor)) obj$actor[c("owner", "run_by", "approved_by")] else NULL
  api_base <- if (is.list(opts)) unlist(opts["api_base"], use.names = FALSE) else NULL
  base_urls <- unlist(lapply(obj$steps, function(s) {
    if (!is.list(s)) return(NULL)
    c(if (is.list(s$params_sent)) s$params_sent$base_url,
      if (is.list(s$params)) s$params$base_url)
  }), use.names = FALSE)
  urls <- unique(as.character(c(api_base, base_urls)))
  withheld <- c(unlist(actor, use.names = FALSE),
                if (is.list(opts)) unlist(opts["cache_dir"], use.names = FALSE),
                urls, report_url_hosts(urls),
                if (!is.na(item$path)) dirname(item$path))
  withheld <- unique(as.character(withheld))
  # No floor on length: report_withhold() replaces whole tokens only, so a
  # short name such as "Ann" leaves "Annual" alone. A value with no letter or
  # digit in it ("/", ".", "..", "~") names nothing and would match every
  # separator on the page, so it is left out.
  withheld <- withheld[!is.na(withheld) & grepl("[\\p{L}\\p{N}]", withheld, perl = TRUE)]
  withheld <- withheld[order(-nchar(withheld))]
  # Withhold in the whole trace before any view reads it, so a view that cuts
  # long text (the events view stops a detail at 200 characters) never cuts a
  # withheld value in two and leaves part of it on the page. The fields the
  # views count, price and group by are left as recorded; see
  # report_withhold_trace().
  body <- m$value$trace
  if (identical(text, "none")) {
    # Count masked values in the complete trace above. No view in
    # this mode displays prompts, so omit them before matching paths.
    body$steps <- lapply(body$steps, function(s) {
      if (is.list(s)) s$prompt <- NULL
      s
    })
    body <- report_withhold_trace(body, list(text = text, withheld = withheld))
  }
  masked <- trace_from_json(body, m$value$source)
  run_id <- as_chr1(masked$run_id, NA_character_)
  list(trace = masked, text = text, source = m$value$source, role = item$role %||% "trace",
       k = k, h = if (is.null(k)) "h2" else "h3",
       cap = if (is.null(k)) "" else sprintf("Trace %d: ", k),
       run_id_raw = as_chr1(tr$run_id, NA_character_),
       title = m$value$title %||% sprintf("harnessr trace %s", if (is.na(run_id)) "" else run_id),
       masked_at_save = if (saved) as_int1(tr$masked_at_save, NA_integer_) else NA_integer_,
       saved = saved, masked_here = as.integer(m$n),
       version = as_chr1(masked$legacy_version, NA_character_),
       withheld = withheld)
}

#' The fields of a saved trace that report_withhold_trace() leaves as
#' recorded, by where they sit: at the top of the trace, in a step, in a
#' step's `params` or `params_sent`, and in an entry of `errors` or
#' `refusals`. They are the kinds, models and limit names the views branch
#' on. A `label` is not among them: report_withhold_trace() keeps it only
#' when the whole of it is a withheld value, since a label a caller wrote
#' can quote a name or a path.
#' @noRd
.report_structural <- list(
  top = c("run_id", "stop_reason"),
  step = c("kind", "model", "served_model", "tokens"),
  params = "model",
  entry = c("kind", "model", "limit")
)

#' A parsed trace with the withheld values replaced in its free text and
#' nowhere else.
#'
#' Every string is replaced as report_withhold_walk() would, except the
#' fields in .report_structural. The summary, the cost, the events and the
#' typed-event sections are computed from those fields: an owner named
#' "local" would otherwise turn every local step's kind into "[withheld]",
#' so the page would count it as a request, and an owner with a model's
#' name would leave that model without a price. Everything else is still
#' replaced: errors, messages, details, prompts, replies, parameter values,
#' the actor, the configuration and `meta`.
#'
#' Three fields are kept only when the whole value is one the views branch
#' on, and are replaced like any other text otherwise:
#' - a `label` (of a step, an error or a refusal) that equals a withheld
#'   value, such as "local" or "event.tool"; a label that only contains one,
#'   such as "draft for Annabel", has the value replaced;
#' - the `event` in the detail of a step labelled "event.<type>", when it is
#'   that same type and one of the names in .hr_event_fields;
#' - the `status` in the detail of a step labelled "event.tool", when it
#'   equals a withheld value, so a successful call is not drawn as a failed
#'   one.
#' @noRd
report_withhold_trace <- function(obj, rp) {
  if (!is.list(obj)) return(report_withhold_walk(obj, rp))
  walk <- function(x, keep, inner = list()) {
    if (!is.list(x)) return(report_withhold_walk(x, rp))
    nm <- names(x) %||% character(length(x))
    for (i in seq_along(x)) {
      if (nm[i] %in% keep) next
      f <- inner[[nm[i], exact = TRUE]]
      x[i] <- list(if (is.null(f) || is.na(nm[i])) report_withhold_walk(x[[i]], rp)
                   else f(x[[i]]))
    }
    x
  }
  each <- function(f) function(x) if (is.list(x)) lapply(x, f) else report_withhold_walk(x, rp)
  one <- function(v) is.character(v) && length(v) == 1L && !is.na(v)
  whole <- function(v) report_withhold_label(v, rp)
  params <- function(p) walk(p, .report_structural$params)
  step <- function(s) {
    lab <- if (is.list(s)) s[["label", exact = TRUE]] else NULL
    type <- if (one(lab) && startsWith(lab, "event.")) substring(lab, 7L) else ""
    detail <- function(d) {
      if (!is.list(d) || !type %in% names(.hr_event_fields)) return(report_withhold_walk(d, rp))
      walk(d, character(),
           c(list(event = function(v) if (one(v) && identical(v, type)) v
                                      else report_withhold_walk(v, rp)),
             if (identical(type, "tool")) list(status = whole)))
    }
    walk(s, .report_structural$step,
         list(label = whole, detail = detail, params = params, params_sent = params))
  }
  entry <- function(e) walk(e, .report_structural$entry, list(label = whole))
  walk(obj, .report_structural$top,
       list(steps = each(step), errors = each(entry), refusals = each(entry)))
}

#' A label as report_withhold_trace() leaves it: as it is when the whole of it
#' is a withheld value, and with the values in it replaced otherwise.
#' @noRd
report_withhold_label <- function(v, rp) {
  if (is.character(v) && length(v) == 1L && !is.na(v) && v %in% rp$withheld) v
  else report_withhold_walk(v, rp)
}

#' `x`, a list read from JSON, with report_withhold() applied to every string
#' in it.
#' @noRd
report_withhold_walk <- function(x, rp) {
  if (is.character(x)) return(report_withhold(x, rp))
  if (is.list(x)) {
    x[] <- lapply(x, report_withhold_walk, rp = rp)
  }
  x
}

#' The host:port and the host of each address in `urls` that has one
#' (`https://gw.example:8443/v1` gives `gw.example:8443` and `gw.example`).
#' An error from the transport quotes the host alone, as in "Could not
#' resolve host: gw.example", so the full address would not match it.
#' Addresses such as `mock://` have no host and give nothing.
#' @noRd
report_url_hosts <- function(urls) {
  urls <- urls[!is.na(urls) & grepl("^[A-Za-z][A-Za-z0-9+.-]*://", urls)]
  # A kept address without a path has its query after a space (stored_url()).
  hostport <- sub("^[A-Za-z][A-Za-z0-9+.-]*://([^/?#]*@)?([^/?#[:space:]]*).*$", "\\2", urls)
  host <- sub(":[0-9]*$", "", hostport)
  hosts <- unique(c(hostport, host))
  hosts[nzchar(hosts)]
}

#' `x` with each withheld value replaced, under text = "none"; as it is under
#' "collapsed".
#'
#' A value is replaced only as a whole token: an owner "Mark" leaves
#' "Market" and "Mark-2" alone. Letters, digits, `_` and `-` join a token,
#' and so does a `.` between two of them, so a value that ends a sentence
#' still matches. The check applies only at an end of the value that is
#' itself such a character, so a path is still replaced inside a longer path.
#' @noRd
report_withhold <- function(x, rp) {
  if (!identical(rp$text, "none") || !length(rp$withheld)) return(x)
  x <- as.character(x)
  tok <- "[\\p{L}\\p{N}_-]"
  for (v in rp$withheld) {
    pat <- gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", v, perl = TRUE)
    if (grepl(paste0("^", tok), v, perl = TRUE)) {
      pat <- paste0("(?<!", tok, ")(?<![\\p{L}\\p{N}_]\\.)", pat)
    }
    if (grepl(paste0(tok, "$"), v, perl = TRUE)) {
      pat <- paste0(pat, "(?!", tok, ")(?!\\.[\\p{L}\\p{N}_])")
    }
    x <- gsub(pat, "[withheld]", x, perl = TRUE)
  }
  x
}

#' The page around the sections: one h1, a main region, the footer after it,
#' inline styles.
#'
#' Colours, with their contrast ratios (WCAG 2 relative luminance):
#'   text #1a1a1a on #ffffff 17.40:1, on #f2f2f2 (header cells) 15.55:1,
#'     on #fafafa (disclosures) 16.67:1, on #fdf2f2 (problems) 15.88:1;
#'   secondary text #595959 on #ffffff 7.00:1, on #f2f2f2 6.26:1,
#'     on #fafafa 6.71:1, on #fdf2f2 (an empty problems cell) 6.39:1;
#'   "failed" #9b1c1c on #ffffff 8.15:1, on #fdf2f2 7.44:1,
#'     on #fafafa (a request's summary line) 7.81:1;
#'   "ok" #166534 on #ffffff 7.13:1, on #fafafa (a request's summary line)
#'     6.83:1.
#' Status is always written as a word; colour only adds to it. Each table
#' sits in its own scrolling box, so the page itself reflows at 320 px. A
#' caption takes the width of its text, so "Trace k: Summary of the run"
#' stays on one line over a narrow table; a longer caption widens the
#' scrolling box, not the page. Headings wrap anywhere, as an arm name can
#' be one long word.
#' @noRd
report_page <- function(title, sections, footer = NULL) {
  c("<!DOCTYPE html>", "<html lang=\"en\">", "<head>", "<meta charset=\"utf-8\">",
    "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
    sprintf("<title>%s</title>", esc(title)),
    "<style>",
    "body{font:15px/1.5 -apple-system,BlinkMacSystemFont,\"Segoe UI\",Helvetica,Arial,sans-serif;",
    "  max-width:1100px;margin:1.5rem auto;padding:0 1rem;color:#1a1a1a;background:#ffffff}",
    "h1{font-size:1.5rem;margin-bottom:.4rem;overflow-wrap:anywhere}",
    "h2{font-size:1.15rem;margin-top:2rem;border-bottom:1px solid #d0d0d0;padding-bottom:.3rem}",
    "h2,h3,h4{overflow-wrap:anywhere}",
    "dl{display:grid;grid-template-columns:max-content minmax(0,1fr);gap:.2rem .9rem;margin:.6rem 0}",
    "dt{color:#595959} dd{margin:0;overflow-wrap:anywhere}",
    ".scroll{overflow-x:auto;max-width:100%;margin:.6rem 0}",
    "table{border-collapse:collapse;font-size:13px}",
    "caption{text-align:left;font-weight:600;padding:.2rem 0;min-width:max-content}",
    "th,td{border:1px solid #d0d0d0;padding:.3rem .5rem;text-align:left;vertical-align:top}",
    "th{background:#f2f2f2;font-weight:600}",
    "td.num{text-align:right;font-variant-numeric:tabular-nums}",
    ".sub{color:#595959} .flag{color:#9b1c1c;font-weight:600}",
    ".status{font-weight:600} .ok{color:#166534} .failed{color:#9b1c1c}",
    ".problems{background:#fdf2f2;border:1px solid #e8c4c4;padding:.4rem .8rem}",
    "details{border:1px solid #d0d0d0;background:#fafafa;margin:.4rem 0;padding:.3rem .6rem}",
    "summary{cursor:pointer;overflow-wrap:anywhere}",
    "pre{white-space:pre-wrap;overflow-wrap:anywhere;margin:.3rem 0;font-size:13px}",
    "</style>", "</head>", "<body>", "<main>",
    sprintf("<h1>%s</h1>", esc(title)),
    sections,
    "</main>", footer, "</body>", "</html>")
}

#' A table from html_table(), with caption and column scopes, in its own
#' scrolling box. Empty strings become NA, so every cell shows text.
#' @noRd
report_table <- function(df, caption, numeric_cols = character(0), flag = list()) {
  if (!is.data.frame(df) || !nrow(df)) return(NULL)
  for (nm in names(df)) {
    if (is.character(df[[nm]])) df[[nm]][!is.na(df[[nm]]) & !nzchar(trimws(df[[nm]]))] <- NA
  }
  c("<div class=\"scroll\">",
    html_table(df, numeric_cols = numeric_cols, flag = flag, caption = caption, scope = TRUE),
    "</div>")
}

#' The sections of one trace's report, then 7. the conversation section:
#' the whole section when `conversation` was recorded in this trace, else
#' the trace's conversation.* steps alone, when it has any.
#' @noRd
report_trace_body <- function(rp, conversation = NULL) {
  c(report_header(rp), report_summary(rp), if (isTRUE(rp$timeline)) report_timeline(rp),
    report_cost(rp), report_problems(rp), report_reading_choices(rp),
    report_served(rp), report_requests(rp), report_events(rp), report_typed_events(rp),
    if (report_conversation_here(conversation, rp)) report_conversation(conversation, rp)
    else report_conversation_events(rp))
}

# Use only the prepared trace. A withheld choice no longer names a recipe.
report_reading_choices <- function(rp) {
  steps <- rp$trace$steps
  rows <- lapply(seq_along(steps), function(i) {
    d <- trace_auto_recipe(steps[[i]])
    if (is.null(d)) return(NULL)
    # A saved answer may contain only a slice of a longer trace.
    step <- as_int1(steps[[i]][["step"]], i)
    data.frame(step = step, recipe = d$choice, reason = d$reason, stringsAsFactors = FALSE)
  })
  choices <- do.call(rbind, Filter(Negate(is.null), rows))
  if (is.null(choices)) return(NULL)
  title <- "Automatic reading choices"
  c(report_h(rp, title), report_table(choices, paste0(rp$cap, title), numeric_cols = "step"))
}

#' 1. What the run was: id, start, models, version, source, masking counts.
#' @noRd
report_header <- function(rp) {
  tr <- rp$trace
  steps <- Filter(function(s) is.list(s) && !identical(s$kind, "local"), tr$steps)
  pick <- function(f) {
    v <- vapply(steps, function(s) as_chr1(s[[f]], NA_character_), character(1))
    sort(unique(v[!is.na(v)]))
  }
  list_or <- function(v, none) if (length(v)) paste(v, collapse = ", ") else none
  started <- if (inherits(tr$started, "POSIXct") && !is.na(tr$started)) {
    format(tr$started, "%Y-%m-%d %H:%M:%S UTC", tz = "UTC")
  } else {
    "not recorded"
  }
  at_save <- if (!rp$saved) "not saved"
             else if (is.na(rp$masked_at_save)) "not recorded"
             else as.character(rp$masked_at_save)
  rows <- c(
    "Run" = as_chr1(tr$run_id, "not recorded"),
    "Started" = started,
    "Models requested" = list_or(pick("model"), "none"),
    "Models served" = list_or(pick("served_model"), "not reported"),
    "harnessr version" = if (is.na(rp$version)) "not recorded" else rp$version,
    "Source" = rp$source,
    "Masking" = sprintf("masked when saved: %s; masked in this report: %d", at_save,
                        rp$masked_here),
    "Text" = if (identical(rp$text, "none")) {
      paste0("left out: prompts, replies, event detail, actor names and paths; ",
             "errors are shown as recorded")
    } else {
      "collapsed: every prompt and reply is in a closed disclosure"
    })
  c("<dl>", sprintf("<dt>%s</dt><dd>%s</dd>", esc(names(rows)), esc(rows)), "</dl>")
}

#' 2. The summary, one measure per row so it reads on a narrow screen.
#' @noRd
report_summary <- function(rp) {
  s <- hr_trace_summary(rp$trace)
  keep <- c("calls", "cached", "steps", "tokens_in", "tokens_out", "errors", "elapsed_s",
            "embed_calls", "embed_tokens", "tokens_reasoning", "tokens_cached_in",
            "usage_estimated", "request_s", "local_s", "overhead_s")
  vals <- vapply(keep, function(k) {
    v <- s[[k]]
    if (is.null(v) || is.na(v)) NA_character_ else format(v, scientific = FALSE)
  }, character(1))
  df <- data.frame(measure = keep, value = unname(vals), stringsAsFactors = FALSE)
  c(report_h(rp, "Summary"),
    report_table(df, paste0(rp$cap, "Summary of the run"), numeric_cols = "value"))
}

#' 3. The cost by model, with a note for each row whose price is missing or
#' a guess.
#' @noRd
report_cost <- function(rp) {
  cost <- hr_trace_cost(rp$trace)
  head <- c(report_h(rp, "Cost"),
            sprintf("<p>%s. Priced with the prices registered when this report was written.</p>",
                    esc(format_trace_cost(cost))))
  if (!nrow(cost)) return(head)
  note <- ifelse(!(cost$priced %in% TRUE), "no price set: cost unknown",
                 ifelse(!(cost$certain %in% TRUE),
                        "price from a family guess or the default entry", NA_character_))
  df <- data.frame(model = cost$model, calls = cost$calls, paid_calls = cost$paid_calls,
                   paid_in = format_count(cost$paid_in), paid_out = format_count(cost$paid_out),
                   usd = ifelse(is.na(cost$usd), NA_character_,
                                formatC(cost$usd, format = "f", digits = 6)),
                   priced = ifelse(cost$priced %in% TRUE, "yes", "no"),
                   as_of = cost$as_of, note = note, stringsAsFactors = FALSE)
  c(head, report_table(df, paste0(rp$cap, "Cost by model"),
                       numeric_cols = c("calls", "paid_calls", "paid_in", "paid_out", "usd"),
                       flag = list(priced = function(v) v == "no")))
}

#' Token counts for a table: a count too large for an integer is a double,
#' which would be written as 4.5e+09.
#' @noRd
format_count <- function(x) {
  if (is.integer(x)) x else ifelse(is.na(x), NA_character_, sprintf("%.0f", x))
}

#' 4. Refusals, the budget stop and errors, with the reason in words. Left
#' out when the run had none.
#' @noRd
report_problems <- function(rp) {
  ev <- hr_trace_events(rp$trace)
  ev <- ev[ev$kind != "local", , drop = FALSE]
  if (!nrow(ev)) return(NULL)
  status <- c(error = "failed", refusal = "refused, not sent", budget_stop = "stopped by a limit")
  df <- data.frame(status = unname(status[ev$kind]), step = ev$step, label = ev$label,
                   reason = report_url_text(report_withhold(ev$detail, rp)),
                   note = report_url_text(ev$note),
                   stringsAsFactors = FALSE)
  df$note[ev$kind == "error" & is.na(ev$note)] <- "not recovered"
  c(report_h(rp, "Refusals, budget stop and errors"), "<div class=\"problems\">",
    sprintf("<p>%d event(s) where a request failed, was refused or a limit stopped the run.</p>",
            nrow(df)),
    report_table(df, paste0(rp$cap, "Refusals, budget stop and errors"), numeric_cols = "step",
                 flag = list(status = function(v) !is.na(v))),
    "</div>")
}

#' 5. Each request in a closed disclosure: a summary line, then what was sent
#' and, under text = "collapsed", the prompt and reply.
#' @noRd
report_requests <- function(rp) {
  tr <- rp$trace
  idx <- which(vapply(tr$steps, function(s) is.list(s) && !identical(s$kind, "local"),
                      logical(1)))
  if (!length(idx)) {
    return(c(report_h(rp, "Requests"), "<p class=\"sub\">No requests were made.</p>"))
  }
  df <- as.data.frame(tr)
  timed <- !is.na(df$seconds)
  took <- if (!nrow(df) || !any(timed)) "their times were not recorded"
          else sprintf("%s seconds in all%s", format(round(sum(df$seconds[timed]), 2), nsmall = 2),
                       if (all(timed)) "" else sprintf(" for the %d that were timed", sum(timed)))
  c(report_h(rp, "Requests"),
    sprintf("<p>%d request(s), %s. Open one to see what was sent.</p>", length(idx), took),
    unlist(lapply(idx, function(i) report_request(tr$steps[[i]], i, df, rp))))
}

#' One request's disclosure.
#' @noRd
report_request <- function(st, i, df, rp) {
  n <- as_int1(st$step, i)
  row <- df[df$step %in% n, , drop = FALSE]
  ok <- isTRUE(st$ok)
  status <- sprintf("<span class=\"status %s\">%s</span>", if (ok) "ok" else "failed",
                    if (ok) "ok" else "failed")
  usage <- if (!nrow(row)) {
    "no usage recorded"
  } else {
    usd <- row$usd[1]
    sprintf("%s in / %s out tokens, %s, %s", fmt_na(row$tokens_in[1]), fmt_na(row$tokens_out[1]),
            if (is.na(usd)) "cost unknown" else sprintf("$%s", formatC(usd, format = "f", digits = 6)),
            if (is.na(row$seconds[1])) "time not recorded"
            else sprintf("%s s", format(round(row$seconds[1], 2), nsmall = 2)))
  }
  line <- sprintf("Request %d: %s, %s, %s%s, %s", n,
                  esc(as_chr1(st$label, "unlabelled")),
                  esc(as_chr1(st$model, "model not recorded")), status,
                  if (isTRUE(st$cached)) ", cached" else "", esc(usage))
  err <- as_chr1(st$error, NA_character_)
  c("<details>", sprintf("<summary>%s</summary>", line),
    if (!is.na(err)) sprintf("<p>Error: %s</p>",
                             esc(report_url_text(report_withhold(err, rp)))),
    report_table(report_params(st, rp), sprintf("%sWhat request %d sent", rp$cap, n)),
    if (identical(rp$text, "collapsed")) report_request_text(st, n),
    "</details>")
}

#' The parameters of a request as sent (`params_sent`), or as requested for
#' an older file without them, then attempts, effort and the model the
#' provider said answered. Under text = "none" the address it was sent to is
#' left out.
#' @noRd
report_params <- function(st, rp) {
  sent <- is.list(st$params_sent)
  p <- if (sent) st$params_sent else if (is.list(st$params)) st$params else list()
  if (identical(rp$text, "none")) p[c("base_url", "api_base")] <- NULL
  val <- function(v) {
    parts <- event_parts(v)
    if (!length(parts)) NA_character_ else paste(parts, collapse = "; ")
  }
  effort <- if (is.list(st$params)) st$params[["effort", exact = TRUE]] else NULL
  # params_sent holds the effort the request was sent with; an older file
  # without it has the effort only among the parameters asked for.
  extra <- list(attempts = st$attempts, served_model = st$served_model,
                finish_reason = st$finish_reason)
  if (!"effort" %in% names(p)) extra <- c(extra[1], list(effort = effort), extra[-1])
  rows <- c(stats::setNames(vapply(p, val, character(1)), names(p)),
            vapply(extra, val, character(1)))
  # A model's name is kept, as in the header and the cost table.
  is_model <- names(rows) %in% c("model", "served_model")
  value <- unname(rows)
  value[!is_model] <- report_withhold(value[!is_model], rp)
  is_url <- names(rows) %in% c("base_url", "api_base")
  value[is_url] <- report_url(value[is_url])
  data.frame(parameter = names(rows),
             value = value,
             source = c(rep(if (sent) "as sent" else "as requested", length(p)),
                        rep("recorded", length(extra))),
             stringsAsFactors = FALSE)
}

#' A request's prompt and reply, each in its own closed disclosure.
#' @noRd
report_request_text <- function(st, n) {
  msgs <- Filter(is.list, st$prompt %||% list())
  prompt <- unlist(lapply(msgs, function(m) {
    content <- m$content
    txt <- if (is.character(content)) paste(content, collapse = "\n")
           else paste(event_parts(content), collapse = "\n")
    c(sprintf("<p class=\"sub\">%s</p>", esc(as_chr1(m$role, "unknown role"))),
      sprintf("<pre>%s</pre>", esc(txt)))
  }))
  reply <- as_chr1(st[["response", exact = TRUE]], NA_character_)
  c(sprintf("<details><summary>Prompt of request %d: %d message(s)</summary>", n, length(msgs)),
    prompt, "</details>",
    sprintf("<details><summary>Reply of request %d</summary>", n),
    if (is.na(reply)) "<p class=\"sub\">No reply recorded.</p>"
    else sprintf("<pre>%s</pre>", esc(reply)),
    "</details>")
}

#' 6. The events table of hr_trace_events(); its detail column only under
#' text = "collapsed".
#' @noRd
report_events <- function(rp) {
  ev <- hr_trace_events(rp$trace)
  head <- report_h(rp, "Events")
  if (!nrow(ev)) return(c(head, "<p class=\"sub\">No events: every step was a request.</p>"))
  df <- data.frame(step = ev$step, at = ev$at,
                   at_utc = ifelse(is.na(ev$at_utc), NA_character_,
                                   format(ev$at_utc, "%Y-%m-%d %H:%M:%S UTC", tz = "UTC")),
                   kind = ev$kind, label = ev$label, stringsAsFactors = FALSE)
  if (identical(rp$text, "collapsed")) {
    detail <- ev$detail
    set <- ev$label %in% paste0("event.", .hr_report_settings)
    detail[set] <- plain_digits(detail[set])
    df$detail <- report_url_text(detail)
  }
  df$note <- report_url_text(ev$note)
  c(head,
    "<p>Local steps, errors, refusals and the budget stop, in the order they happened.</p>",
    report_table(df, paste0(rp$cap, "Events of the run"), numeric_cols = "step"))
}

#' The requests a reply came from another model for, when there are any;
#' nothing otherwise, so a report of a trace without one is as it was.
#' @noRd
report_served <- function(rp) {
  mm <- served_model_mismatches(rp$trace)
  if (!nrow(mm)) return(NULL)
  c(report_h(rp, "Served model differs"),
    sprintf(paste0("<p>%d request(s) were answered by another model than the one asked for. ",
                   "A result from this run may not say what the model asked for does.</p>"),
            nrow(mm)),
    report_table(mm, paste0(rp$cap, "Requests answered by another model"),
                 numeric_cols = "step"))
}

#' The typed events that hold a setting's value or a limit.
#' @noRd
.hr_report_settings <- c("setup", "parameter", "cap")

#' A section for each type of typed event the trace holds (hr_trace_event()),
#' in a fixed order; nothing for a trace that holds none.
#' @noRd
report_typed_events <- function(rp) {
  steps <- rp$trace$steps %||% list()
  titles <- c(setup = "Run setup", tool = "Tool calls", policy = "Policy decisions", compaction = "Compaction",
              cap = "Caps", guard = "Guards", checkpoint = "Checkpoints",
              parameter = "Settings a model changed", profile = "Profile chosen",
              repair = "Repair rounds")
  out <- character(0)
  for (type in names(titles)) {
    idx <- which(vapply(steps, function(s) {
      is.list(s) && identical(s[["kind", exact = TRUE]], "local") &&
        identical(s[["label", exact = TRUE]], paste0("event.", type))
    }, logical(1)))
    if (!length(idx)) next
    cols <- .hr_event_fields[[type]]
    df <- data.frame(step = idx, stringsAsFactors = FALSE)
    for (cl in cols) {
      df[[cl]] <- vapply(idx, function(i) {
        v <- steps[[i]]$detail[[cl]]
        if (is.null(v)) return(NA_character_)
        # A setting's value is saved as 1e+05 and shown as 100000.
        paste(if (type %in% .hr_report_settings) plain_show(v) else format(v), collapse = ", ")
      }, character(1))
    }
    if (identical(type, "tool")) {
      df$observation <- vapply(idx, function(i) {
        o <- steps[[i]]$detail$observation
        if (is.null(o)) NA_character_ else sprintf("%d characters", nchar(as_chr1(o, "")))
      }, character(1))
    }
    for (cl in setdiff(names(df), "step")) {
      df[[cl]] <- mask_secrets(report_url_text(df[[cl]]))$text
    }
    out <- c(out, report_h(rp, titles[[type]]),
             report_table(df, paste0(rp$cap, titles[[type]]), numeric_cols = "step"))
  }
  out
}

#' 8. What the page is, and what it is not.
#' @noRd
report_footer <- function(n = 1L) {
  what <- if (n == 1L) "one run" else sprintf("%d runs", n)
  sprintf("<footer><p class=\"sub\">A debugging view of %s. Not a benchmark result.</p></footer>",
          what)
}

#' A section heading at the trace's level: h2 in a report of one trace, h3
#' under the trace's own h2 in a report of several.
#' @noRd
report_h <- function(rp, text) sprintf("<%s>%s</%s>", rp$h, esc(text), rp$h)

#' The page of several traces: the benchmark's own trace when `x` was one,
#' the table of runs grouped by arm, then one section per trace, the
#' conversation section inside the section of the trace it was recorded in,
#' or last when that trace is not in the report.
#'
#' A benchmark's own trace holds every run's requests, so its section gives
#' only the header, the summary and the cost; each run's section below gives
#' the rest.
#' @noRd
report_multi_page <- function(items, text, title, conversation = NULL, timeline = FALSE) {
  rps <- lapply(seq_along(items), function(k) {
    rp <- report_prepare(items[[k]], text, NULL, k = k)
    rp$timeline <- timeline
    rp
  })
  bench <- Filter(function(rp) identical(rp$role, "benchmark"), rps)
  runs <- Filter(function(rp) !identical(rp$role, "benchmark"), rps)
  if (is.null(title)) {
    title <- if (length(bench)) {
      sprintf("harnessr benchmark %s", as_chr1(bench[[1]]$trace$run_id, ""))
    } else {
      sprintf("harnessr report of %d traces", length(rps))
    }
  } else {
    title <- mask_secrets_walk(title)$value
  }
  intro <- sprintf("<p>%d trace(s)%s. Each has a section below, after the table of runs.</p>",
                   length(runs),
                   if (length(bench)) " of benchmark runs, and the benchmark's own trace" else "")
  own <- unlist(lapply(bench, function(rp) {
    c("<section>", sprintf("<h2>Trace %d: the whole benchmark</h2>", rp$k),
      paste0("<p>The benchmark's own trace holds the requests of every run. Its requests ",
             "and events are listed under each run below.</p>"),
      report_header(rp), report_summary(rp), report_cost(rp), "</section>")
  }))
  sections <- unlist(lapply(runs, function(rp) {
    c("<section>",
      sprintf("<h2>%s</h2>", esc(report_trace_name(rp))),
      report_trace_body(rp, conversation), "</section>")
  }))
  here <- any(vapply(runs, function(rp) report_conversation_here(conversation, rp), logical(1)))
  apart <- if (!is.null(conversation) && !here) report_conversation_apart(conversation, text)
  report_page(title, c(intro, own, report_runs(runs), sections, apart),
              report_footer(length(runs)))
}

#' A trace's heading in a report of several: "Trace k", with the arm, item
#' and run it recorded when it has them, so two runs of one arm on different
#' items get different headings. The run id is in the header below it. An
#' arm or item name with no space in it still wraps, since the page sets
#' overflow-wrap on h2, h3 and h4.
#' @noRd
report_trace_name <- function(rp) {
  meta <- if (is.list(rp$trace$meta)) rp$trace$meta else list()
  # Exact names: `$` on a list would read `recipes` as `recipe`.
  arm <- as_chr1(meta[["recipe", exact = TRUE]], NA_character_)
  item <- as_chr1(meta[["item", exact = TRUE]], NA_character_)
  run <- as_int1(meta[["run", exact = TRUE]], NA_integer_)
  parts <- c(if (!is.na(arm)) sprintf("arm %s", arm), if (!is.na(item)) sprintf("item %s", item),
             if (!is.na(run)) sprintf("run %d", run))
  if (!length(parts)) return(sprintf("Trace %d", rp$k))
  sprintf("Trace %d: %s", rp$k, paste(parts, collapse = ", "))
}

#' The table of runs, one table per arm (`meta$recipe`), arms in the order
#' they first appear. A trace with no arm recorded goes under "No arm
#' recorded". A run whose cost is unknown, because a model it used has no
#' price, shows a dash under usd, and a note under the tables says so.
#' @noRd
report_runs <- function(rps) {
  rows <- lapply(rps, function(rp) {
    tr <- rp$trace
    meta <- if (is.list(tr$meta)) tr$meta else list()
    s <- hr_trace_summary(tr)
    cost <- hr_trace_cost(tr)
    ev <- hr_trace_events(tr)
    # An error a fallback recovered from did not fail the run.
    open <- Filter(function(e) is.list(e) && !isTRUE(e[["recovered", exact = TRUE]]), tr$errors)
    status <- if (any(ev$kind %in% c("refusal", "budget_stop")) ||
                  any(ev$label %in% "budget.preflight")) {
      "stopped by a limit"
    } else if (length(open) || any(ev$label %in% "bench.error")) {
      "failed"
    } else {
      "ok"
    }
    usd <- if (!nrow(cost)) 0 else if (anyNA(cost$usd)) NA_real_ else sum(cost$usd)
    data.frame(arm = as_chr1(meta[["recipe", exact = TRUE]], NA_character_), trace = rp$k,
               run_id = as_chr1(tr$run_id, NA_character_),
               item = as_chr1(meta[["item", exact = TRUE]], NA_character_),
               run = as_int1(meta[["run", exact = TRUE]], NA_integer_), status = status,
               calls = as_int1(s$calls, NA_integer_), errors = as_int1(s$errors, NA_integer_),
               tokens_in = token_count(s$tokens_in), tokens_out = token_count(s$tokens_out),
               usd = if (is.na(usd)) NA_character_ else formatC(usd, format = "f", digits = 6),
               stringsAsFactors = FALSE)
  })
  df <- do.call(rbind, rows)
  arms <- unique(df$arm)
  c("<h2>Runs</h2>",
    sprintf(paste0("<p>%d run(s) in %d group(s), grouped by the arm each trace recorded ",
                   "(meta$recipe).</p>"), nrow(df), length(arms)),
    unlist(lapply(arms, function(a) {
      sub <- df[df$arm %in% a, setdiff(names(df), "arm"), drop = FALSE]
      name <- if (is.na(a)) "No arm recorded" else sprintf("Arm %s", a)
      c(sprintf("<h3>%s</h3>", esc(name)),
        sprintf("<p>%d run(s).</p>", nrow(sub)),
        report_table(sub,
                     if (is.na(a)) "Runs with no arm recorded" else sprintf("Runs of arm %s", a),
                     numeric_cols = c("trace", "run", "calls", "errors", "tokens_in",
                                      "tokens_out", "usd"),
                     flag = list(status = function(v) v != "ok")))
    })),
    if (anyNA(df$usd)) {
      paste0("<p>A dash under usd means at least one model of that run has no price ",
             "registered, so the run's cost is unknown. The Cost section of that run ",
             "names the models with no price.</p>")
    })
}

#' A count as text, "unknown" when NA.
#' @noRd
fmt_na <- function(v) if (is.na(v)) "unknown" else as.character(v)
