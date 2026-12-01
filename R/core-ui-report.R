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

#' Write one trace as an HTML report
#'
#' Writes a trace as one HTML file that opens in any browser, with no
#' JavaScript, no remote fonts, styles or images, and nothing to install. Use
#' it to look over a run, or to hand a run to someone who does not use R.
#'
#' The page lists, in order: a header with the run's id, start time (UTC),
#' models, the version of harnessr that recorded it, the name of the file it
#' was read from and two masking counts; a summary table; the cost by model;
#' the refusals, budget stop and errors, when the run had any; each request in
#' a disclosure you open with a click; and the events of
#' [hr_trace_events()]. Costs are priced with the prices registered in your
#' session when you write the report, as [hr_trace_cost()] prices them. A
#' signal is listed only as an event, with its advisory note: the page holds
#' no accuracy figure and no judge column.
#'
#' Key-shaped strings are masked in every report, whatever
#' `hr_options("mask_secrets")` says, and before the text is escaped for
#' HTML, so a key next to a character such as `&` is still found. The header
#' gives two counts: the strings masked when the file was saved, and the
#' strings masked in this report.
#'
#' The function returns the path and never opens a browser. Open the file
#' with `utils::browseURL(path)` when you want to look at it.
#'
#' This version reports one trace. A character vector of several paths, a
#' list of several traces and `conversation` raise an error of class
#' `hr_report_unsupported`; a later version of harnessr will add them.
#'
#' @param x One trace: a `gr_trace`, from [hr_trace()] or [hr_trace_read()];
#'   anything [hr_trace_read()] accepts for one trace (the path of a file
#'   written by [hr_trace_save()], the JSON text of a trace, a parsed trace
#'   or an answer holding a trace); or an `hr_bench` from [hr_benchmark()],
#'   whose own trace, `attr(x, "trace")`, is reported.
#' @param path The file to write. The default is a new file in [tempdir()].
#' @param text What the report holds of the run's text. `"none"`, the
#'   default, leaves out every prompt, reply and local step's detail, the
#'   actor names (`owner`, `run_by`, `approved_by`), the `cache_dir` and
#'   `api_base` the run was configured with, the `base_url` each request was
#'   sent to, the host of either address and the folder of the source file;
#'   it keeps numbers, labels, models, errors, refusal reasons and notes.
#'   Errors and refusal reasons are shown as recorded, with only those names,
#'   paths and addresses replaced by `[withheld]`. A provider's error can
#'   quote the request, so it can hold part of a prompt. `"collapsed"` adds
#'   each prompt and reply inside a closed disclosure, and the detail of each
#'   event as a column, so the file then holds every prompt and reply of the
#'   run. Share a collapsed report as you
#'   would the prompts themselves.
#' @param conversation Must be `NULL` in this version.
#' @param title The page's title and heading. The default is
#'   `"harnessr trace <run_id>"`.
#' @return `path`, invisibly. The file is UTF-8 whatever the session's
#'   locale.
#' @seealso [hr_trace_events()], [hr_trace_summary()], [hr_trace_cost()],
#'   [hr_trace_read()], [hr_trace_save()]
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
#' unlink(c(f, g))
hr_trace_html <- function(x, path = NULL, text = c("none", "collapsed"), conversation = NULL,
                          title = NULL) {
  text <- match.arg(text)
  if (!is.null(conversation)) {
    gr_abort(paste0("hr_trace_html() takes `conversation = NULL` in this version. The ",
                    "conversation section comes in a later version of harnessr."),
             class = "hr_report_unsupported")
  }
  if (!is.null(title) && (!is.character(title) || length(title) != 1L || is.na(title))) {
    gr_abort("`title` must be one string, or NULL.", class = "gr_bad_setting")
  }
  if (is.null(path)) path <- tempfile(fileext = ".html")
  path <- as_chr1(path)
  if (!nzchar(path)) gr_abort("`path` must be a file name.", class = "gr_bad_setting")
  items <- report_inputs(x)
  if (length(items) != 1L) {
    gr_abort(sprintf(paste0("hr_trace_html() reports one trace in this version, and `x` holds ",
                            "%d. A report of several traces comes in a later version of ",
                            "harnessr; write one report per trace for now."), length(items)),
             class = "hr_report_unsupported")
  }
  rp <- report_prepare(items[[1]], text, title)
  page <- report_page(rp$title, report_trace_body(rp), report_footer())
  dir <- dirname(path)
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  write_utf8_lines(page, path)
  invisible(path)
}

#' What `x` holds, as a list of items, one per trace: each a list with
#' `input`, what hr_trace_read() is given, and `path`, the file it names or
#' NA. A path is resolved here so the report can leave its folder out.
#'
#' One trace: a gr_trace, an hr_bench (its own trace), one string, an answer
#' holding a trace, or a parsed trace (a named list). Several: a character
#' vector of more than one, or an unnamed list, each entry one of the above.
#' hr_trace_html() refuses more than one for now.
#' @noRd
report_inputs <- function(x) {
  one <- function(v) {
    if (inherits(v, "hr_bench")) {
      tr <- attr(v, "trace", exact = TRUE)
      if (!inherits(tr, "gr_trace")) {
        gr_abort("This benchmark holds no trace (`attr(x, \"trace\")`), so there is nothing to report.",
                 class = "gr_bad_setting")
      }
      return(list(input = tr, path = NA_character_))
    }
    p <- NA_character_
    if (is.character(v) && length(v) == 1L && !is.na(v) && !inherits(v, "json") &&
        file.exists(v)) {
      p <- normalizePath(v, winslash = "/", mustWork = FALSE)
    }
    list(input = v, path = p)
  }
  if (inherits(x, c("gr_trace", "hr_bench"))) return(list(one(x)))
  if (is.character(x) && length(x) > 1L) return(lapply(x, one))
  if (is.list(x) && is.null(names(x)) && length(x)) return(lapply(x, one))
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
#' @noRd
report_prepare <- function(item, text, title = NULL) {
  tr <- item$input
  if (!inherits(tr, "gr_trace")) tr <- hr_trace_read(tr)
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
  withheld <- withheld[!is.na(withheld) & nchar(withheld) >= 4L & withheld != "."]
  withheld <- withheld[order(-nchar(withheld))]
  # Withhold in the whole trace before any view reads it, so a view that cuts
  # long text (the events view stops a detail at 200 characters) never cuts a
  # withheld value in two and leaves part of it on the page.
  body <- m$value$trace
  if (identical(text, "none")) {
    body <- report_withhold_walk(body, list(text = text, withheld = withheld))
  }
  masked <- trace_from_json(body, m$value$source)
  run_id <- as_chr1(masked$run_id, NA_character_)
  list(trace = masked, text = text, source = m$value$source,
       title = m$value$title %||% sprintf("harnessr trace %s", if (is.na(run_id)) "" else run_id),
       masked_at_save = if (saved) as_int1(tr$masked_at_save, NA_integer_) else NA_integer_,
       saved = saved, masked_here = as.integer(m$n),
       version = as_chr1(masked$legacy_version, NA_character_),
       withheld = withheld)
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
  hostport <- sub("^[A-Za-z][A-Za-z0-9+.-]*://([^/?#@]*@)?([^/?#]*).*$", "\\2", urls)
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
#' sits in its own scrolling box, so the page itself reflows at 320 px.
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
    "dl{display:grid;grid-template-columns:max-content minmax(0,1fr);gap:.2rem .9rem;margin:.6rem 0}",
    "dt{color:#595959} dd{margin:0;overflow-wrap:anywhere}",
    ".scroll{overflow-x:auto;max-width:100%;margin:.6rem 0}",
    "table{border-collapse:collapse;font-size:13px}",
    "caption{text-align:left;font-weight:600;padding:.2rem 0}",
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

#' The sections of one trace's report.
#' @noRd
report_trace_body <- function(rp) {
  c(report_header(rp), report_summary(rp), report_cost(rp), report_problems(rp),
    report_requests(rp), report_events(rp))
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
  c("<h2>Summary</h2>", report_table(df, "Summary of the run", numeric_cols = "value"))
}

#' 3. The cost by model, with a note for each row whose price is missing or
#' a guess.
#' @noRd
report_cost <- function(rp) {
  cost <- hr_trace_cost(rp$trace)
  head <- c("<h2>Cost</h2>",
            sprintf("<p>%s. Priced with the prices registered when this report was written.</p>",
                    esc(format_trace_cost(cost))))
  if (!nrow(cost)) return(head)
  note <- ifelse(!(cost$priced %in% TRUE), "no price set: cost unknown",
                 ifelse(!(cost$certain %in% TRUE),
                        "price from a family guess or the default entry", NA_character_))
  df <- data.frame(model = cost$model, calls = cost$calls, paid_calls = cost$paid_calls,
                   paid_in = cost$paid_in, paid_out = cost$paid_out,
                   usd = ifelse(is.na(cost$usd), NA_character_,
                                formatC(cost$usd, format = "f", digits = 6)),
                   priced = ifelse(cost$priced %in% TRUE, "yes", "no"),
                   as_of = cost$as_of, note = note, stringsAsFactors = FALSE)
  c(head, report_table(df, "Cost by model",
                       numeric_cols = c("calls", "paid_calls", "paid_in", "paid_out", "usd"),
                       flag = list(priced = function(v) v == "no")))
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
                   reason = report_url_text(report_withhold(ev$detail, rp)), note = ev$note,
                   stringsAsFactors = FALSE)
  df$note[ev$kind == "error" & is.na(ev$note)] <- "not recovered"
  c("<h2>Refusals, budget stop and errors</h2>", "<div class=\"problems\">",
    sprintf("<p>%d event(s) where a request failed, was refused or a limit stopped the run.</p>",
            nrow(df)),
    report_table(df, "Refusals, budget stop and errors", numeric_cols = "step",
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
  if (!length(idx)) return(c("<h2>Requests</h2>", "<p class=\"sub\">No requests were made.</p>"))
  df <- as.data.frame(tr)
  timed <- !is.na(df$seconds)
  took <- if (!nrow(df) || !any(timed)) "their times were not recorded"
          else sprintf("%s seconds in all%s", format(round(sum(df$seconds[timed]), 2), nsmall = 2),
                       if (all(timed)) "" else sprintf(" for the %d that were timed", sum(timed)))
  c("<h2>Requests</h2>",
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
    report_table(report_params(st, rp), sprintf("What request %d sent", n)),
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
  data.frame(parameter = names(rows),
             value = report_withhold(unname(rows), rp),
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
  reply <- as_chr1(st$response, NA_character_)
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
  head <- "<h2>Events</h2>"
  if (!nrow(ev)) return(c(head, "<p class=\"sub\">No events: every step was a request.</p>"))
  df <- data.frame(step = ev$step, at = ev$at,
                   at_utc = ifelse(is.na(ev$at_utc), NA_character_,
                                   format(ev$at_utc, "%Y-%m-%d %H:%M:%S UTC", tz = "UTC")),
                   kind = ev$kind, label = ev$label, stringsAsFactors = FALSE)
  if (identical(rp$text, "collapsed")) df$detail <- ev$detail
  df$note <- ev$note
  c(head,
    "<p>Local steps, errors, refusals and the budget stop, in the order they happened.</p>",
    report_table(df, "Events of the run", numeric_cols = "step"))
}

#' 8. What the page is, and what it is not.
#' @noRd
report_footer <- function() {
  "<footer><p class=\"sub\">A debugging view of one run. Not a benchmark result.</p></footer>"
}

#' A count as text, "unknown" when NA.
#' @noRd
fmt_na <- function(v) if (is.na(v)) "unknown" else as.character(v)
