# agent-report.R: the per-run report of an agent run.
#
# One HTML file in the run folder: what the run did and how it ended, the
# test rounds, the patch, then the trace's own report (hr_trace_html()) with
# its requests, costs and typed events. It is written for every terminal
# state, so a run that stopped early is as easy to read as one that passed.

#' The report of an agent run
#'
#' `ag_report()` writes one HTML page for a run: its terminal state and why
#' it stopped, the steps, calls and dollars, the test rounds, the patch, and
#' then the trace's report ([hr_trace_html()]) with every request and a
#' section for each type of typed event the run recorded, such as run
#' setup, tool calls, policy decisions, compactions, caps, guards, repair
#' rounds and checkpoints (see [hr_trace_event()]). [ag_run()] writes it to
#' `report.html` in the run folder.
#'
#' The page has no timeline. For one, write the trace's own report:
#' `hr_trace_html(file.path(run_dir, "trace.json"), timeline = TRUE)`.
#'
#' @param result An `ag_result` from [ag_run()] or [ag_result()], or a run
#'   folder.
#' @param path Where to write the page; `report.html` in the run folder
#'   when `NULL`.
#' @return `path`, invisibly.
#' @seealso [ag_run()], [ag_result()], [ag_diagnose()] for what went wrong
#'   across runs, [ag_trace_mine()], [hr_trace_html()], and
#'   `vignette("observe")`
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' # Not run: `res` is the result of the scripted run in the examples of
#' # ?ag_run, which needs git.
#' browseURL(ag_report(res))
#'
#' # The same trace with a timeline of its steps.
#' browseURL(hr_trace_html(file.path(res$run_dir, "trace.json"), timeline = TRUE))
#' }
ag_report <- function(result, path = NULL) {
  if (ag_is_string(result)) result <- ag_result(result)
  if (!inherits(result, "ag_result")) {
    ag_abort("`result` must be an ag_result or a run folder.", "gr_bad_setting")
  }
  path <- path %ag||% file.path(result$run_dir, "report.html")
  tr <- result$trace
  if (is.null(tr)) {
    tf <- file.path(result$run_dir, "trace.json")
    if (file.exists(tf)) tr <- hr_trace_read(tf)
  }
  body <- if (!is.null(tr)) {
    f <- hr_trace_html(tr, title = sprintf("Trace of run %s", result$run_id))
    on.exit(unlink(f), add = TRUE)
    paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  } else {
    paste0("<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>Run</title></head>",
           "<body><main><p>The run left no trace.</p></main></body></html>")
  }
  summary <- ag_report_summary(result)
  html <- sub("<main>", paste0("<main>\n", summary), body, fixed = TRUE)
  if (identical(html, body)) html <- sub("<body>", paste0("<body>\n", summary), body, fixed = TRUE)
  writeLines(enc2utf8(html), path, useBytes = TRUE)
  invisible(path)
}

#' Escape text for HTML.
#' @noRd
ag_html <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  x <- gsub(">", "&gt;", x, fixed = TRUE)
  gsub("\"", "&quot;", x, fixed = TRUE)
}

#' A heading and a bulleted list, or nothing when the list is empty.
#' @noRd
ag_report_list <- function(title, items) {
  items <- as.character(unlist(items))
  if (!length(items)) return("")
  paste0("\n<h2>", ag_html(title), "</h2>\n<ul>\n",
         paste0("<li>", ag_html(items), "</li>", collapse = "\n"), "\n</ul>\n")
}

#' A heading and a table of the named columns of a data frame (or of a
#' list of rows read back from JSON), or nothing when it has no rows.
#' @noRd
ag_report_table <- function(title, x, cols) {
  if (is.null(x)) return("")
  if (!is.data.frame(x)) {
    x <- tryCatch(as.data.frame(do.call(rbind, lapply(x, function(r) {
      as.data.frame(lapply(r, function(v) paste(unlist(v), collapse = ", ")),
                    stringsAsFactors = FALSE)
    })), stringsAsFactors = FALSE), error = function(e) NULL)
  }
  if (is.null(x) || !nrow(x)) return("")
  cols <- cols[names(cols) %in% names(x)]
  head <- paste0("<tr>", paste0("<th>", ag_html(cols), "</th>", collapse = ""), "</tr>")
  rows <- vapply(seq_len(nrow(x)), function(i) {
    paste0("<tr>", paste0("<td>", vapply(names(cols), function(k) {
      v <- x[[k]][[i]]
      ag_html(if (is.null(v) || (length(v) == 1L && is.na(v))) "" else paste(v, collapse = ", "))
    }, ""), "</td>", collapse = ""), "</tr>")
  }, "")
  paste0("\n<h2>", ag_html(title), "</h2>\n<table>\n", head, "\n",
         paste(rows, collapse = "\n"), "\n</table>\n")
}

#' Tokens of a run, with the prompt-cache split, as one line.
#' @noRd
ag_report_tokens <- function(m) {
  if (is.null(m)) return("")
  n <- function(x) format(as.numeric(x %ag||% 0), big.mark = ",", scientific = FALSE)
  sprintf("%s in (%s read from the cache, %s written to it), %s out",
          n(m$tokens_in), n(m$tokens_cached), n(m$tokens_cache_write), n(m$tokens_out))
}

#' The run's own section of the report, above the trace's.
#' @noRd
ag_report_summary <- function(r) {
  row <- function(k, v) sprintf("<tr><th>%s</th><td>%s</td></tr>", ag_html(k), ag_html(v))
  rounds <- if (length(r$rounds)) {
    paste0("<h2>Test rounds</h2>\n<table>\n<tr><th>Round</th><th>Verdict</th><th>Failures</th>",
           "<th>Detail</th></tr>\n",
           paste(vapply(r$rounds, function(x) {
             sprintf("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>",
                     x$round, ag_html(x$verdict),
                     if (is.null(x$fails) || x$fails > 1e8) "" else x$fails,
                     ag_html(x$detail %ag||% ""))
           }, ""), collapse = "\n"), "\n</table>")
  } else ""
  patch <- r$patch %ag||% ""
  if (is.null(r$decisions) && !is.null(r$trace)) {
    r$decisions <- tryCatch(hr_decisions(r$trace), error = function(e) NULL)
  }
  paste0(
    "<section id=\"agent-run\">\n",
    sprintf("<h1>Agent run %s: %s</h1>\n", ag_html(r$run_id %ag||% ""), ag_html(r$status)),
    sprintf("<p>%s</p>\n", ag_html(r$meaning %ag||% "")),
    if (length(r$caps_off)) {
      sprintf(paste0("<p class=\"caps-off\"><strong>Caps switched off:</strong> %s. ",
                     "This run had no limit on them.</p>\n"),
              ag_html(paste(r$caps_off, collapse = ", ")))
    },
    if (isTRUE(r$new_tests)) {
      sprintf(paste0("<p class=\"new-tests\"><strong>The model could add test files</strong> ",
                     "(safety.new_tests). %s They ran in the visible rounds only, not with ",
                     "the hidden tests, and are not in the patch.</p>\n"),
              if (length(r$own_tests)) {
                ag_html(sprintf("It added %s, kept in own-tests/.",
                                paste(unlist(r$own_tests), collapse = ", ")))
              } else "It added none.")
    },
    "<table>\n",
    paste(c(row("Task", r$task %ag||% ""),
            row("Stopped because", r$stop_reason %ag||% ""),
            row("Steps", r$steps), row("Model calls", r$calls),
            row("Spent", sprintf("%s US dollars", format(r$spent_usd %ag||% 0, nsmall = 2))),
            row("Policy denials", r$denials %ag||% 0),
            row("Sandbox", r$sandbox %ag||% ""), row("Model", r$model %ag||% ""),
            row("Resumes", r$resumes %ag||% 0),
            row("Patch applied", if (isTRUE(r$applied)) "yes" else "no"),
            row("Profile", r$profile %ag||% "none (the configuration as given)"),
            row("Tokens", ag_report_tokens(r$metrics)),
            row("Configuration hash", r$config_hash %ag||% ""),
            row("Environment hash", r$environment_hash %ag||% "")), collapse = "\n"),
    "\n</table>\n", rounds,
    ag_report_table("Settings that differ from the reference", r$settings_changed,
                    c(setting = "Setting", value = "This run", reference = "Reference")),
    ag_report_table("Decisions", r$decisions,
                    c(point = "Point", choice = "Choice", reason = "Reason",
                      config_key = "Setting")),
    ag_report_table("Context at the end", r$segments,
                    c(index = "#", role = "Role", source = "Source", tokens = "Tokens")),
    ag_report_list("Assumptions the model made", r$assumptions),
    ag_report_list("Questions the model asked", r$questions),
    "\n<h2>Final message</h2>\n<pre>", ag_html(r$final_text %ag||% ""), "</pre>\n",
    "<h2>Patch</h2>\n",
    if (nzchar(patch)) paste0("<pre class=\"patch\">", ag_html(patch), "</pre>")
    else "<p>No change.</p>",
    "\n</section>\n")
}
