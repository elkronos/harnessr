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
#' The page of a resumed run covers the whole run: the trace's report has
#' one section per segment, the first (`trace.json`) and then each resume
#' (`trace-resume-<n>.json`), and a table in the run's section says which
#' section is which segment and names a segment whose trace is missing or
#' could not be read. The decisions listed are those of every segment. The
#' page is the same whether [ag_resume()] wrote it or it is rebuilt from
#' the folder.
#'
#' The page has no timeline. For one, write the trace's own report:
#' `hr_trace_html(file.path(run_dir, "trace.json"), timeline = TRUE)`.
#'
#' The page masks key-shaped strings, such as an API key the model read
#' from a file and repeated, whatever `hr_options("mask_secrets")` and
#' `safety.mask_secrets` say, as [hr_trace_html()] does: in the run's own
#' section (the final message, the patch as shown, the task, the test
#' rounds and the other text) as well as in the trace's. The run's section
#' says how many it masked. Only the page is masked. `patch.diff` and
#' `result.json` in the run folder hold the text as the run wrote it, since
#' a masked patch would not apply, so look at them before you share the
#' folder. `mask = FALSE` shows the run's section as it is; the trace's
#' section is masked either way.
#'
#' @param result An `ag_result` from [ag_run()] or [ag_result()], or a run
#'   folder.
#' @param path Where to write the page; `report.html` in the run folder
#'   when `NULL`.
#' @param mask Whether the run's own section masks key-shaped strings.
#'   `TRUE` by default.
#' @return `path`, invisibly.
#' @seealso [ag_run()], [ag_result()], [ag_diagnose()] for what went wrong
#'   across runs, [ag_trace_mine()], [hr_trace_html()],
#'   `vignette("agent")`, section "What a run did", and `vignette("observe")`
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
#'               run_dir = tempfile("run-"))
#' page <- ag_report(res)
#' file.exists(page)
#' if (interactive()) browseURL(page)
#'
#' # The same trace with a timeline of its steps.
#' timeline <- hr_trace_html(file.path(res$run_dir, "trace.json"), timeline = TRUE)
#' if (interactive()) browseURL(timeline)
ag_report <- function(result, path = NULL, mask = TRUE) {
  if (ag_is_string(result)) result <- ag_result(result)
  if (!inherits(result, "ag_result")) {
    ag_abort("`result` must be an ag_result or a run folder.", "gr_bad_setting")
  }
  if (!is.logical(mask) || length(mask) != 1L || is.na(mask)) {
    ag_abort("`mask` must be TRUE or FALSE.", "gr_bad_setting")
  }
  path <- path %ag||% file.path(result$run_dir, "report.html")
  segs <- ag_report_traces(result)
  trs <- Filter(Negate(is.null), lapply(segs, function(s) s$trace))
  body <- if (length(trs)) {
    f <- hr_trace_html(if (length(segs) == 1L) trs[[1]] else unname(trs),
                       title = sprintf("Trace of run %s", result$run_id))
    on.exit(unlink(f), add = TRUE)
    paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
  } else {
    paste0("<!DOCTYPE html><html><head><meta charset=\"utf-8\"><title>Run</title></head>",
           "<body><main><p>The run left no trace.</p></main></body></html>")
  }
  # The decisions of every segment, so a page built from the folder has the
  # table the run's own page has, and a resumed run's covers the whole run.
  if (is.null(result$decisions)) result$decisions <- ag_report_decisions(segs)
  if (length(segs) > 1L) result$trace_segments <- ag_report_segments(segs)
  summary <- ag_report_summary(ag_marked(result), mask = mask)
  html <- sub("<main>", paste0("<main>\n", summary), body, fixed = TRUE)
  if (identical(html, body)) html <- sub("<body>", paste0("<body>\n", summary), body, fixed = TRUE)
  writeLines(ag_enc2utf8(html), path, useBytes = TRUE)
  invisible(path)
}

#' The traces of a run, one entry per segment in the order they ran: the
#' first segment (trace.json), then each resume by its number, up to the
#' resume the result is of. Each entry is a list with `segment`, `file`,
#' `trace` (NULL when there is none to show) and `state`. The result's own
#' trace, when it holds one, is its last segment's; the others are read
#' from the run folder. A result with no count of resumes has one segment.
#' @noRd
ag_report_traces <- function(result) {
  n <- suppressWarnings(as.integer(unlist(result$resumes))[1])
  if (length(n) != 1L || is.na(n) || n < 0L) n <- 0L
  dir <- result$run_dir
  partial <- as.character(unlist(result$traces_partial))
  lapply(0:n, function(k) {
    file <- if (k > 0L) sprintf("trace-resume-%d.json", k) else "trace.json"
    tr <- if (k == n) result$trace
    state <- "shown"
    if (is.null(tr)) {
      tf <- if (ag_is_string(dir)) file.path(dir, file) else ""
      if (!file.exists(tf)) {
        state <- "missing"
      } else {
        # In a page of one trace an unreadable trace is an error, as before.
        tr <- if (n == 0L) hr_trace_read(tf) else tryCatch(hr_trace_read(tf), error = function(e) NULL)
        if (is.null(tr)) state <- "not readable"
      }
    }
    if (identical(state, "shown") && file %in% partial) state <- "shown, stops short"
    list(segment = k, file = file, trace = tr, state = state)
  })
}

#' The decisions of every segment as one data frame, or NULL when no trace
#' could be read. A resumed run's rows say which segment they are of.
#' @noRd
ag_report_decisions <- function(segs) {
  rows <- lapply(segs, function(s) {
    if (is.null(s$trace)) return(NULL)
    d <- tryCatch(hr_decisions(s$trace), error = function(e) NULL)
    if (!is.data.frame(d)) return(NULL)
    if (length(segs) > 1L) d$segment <- rep(ag_report_segment_name(s$segment), nrow(d))
    d
  })
  rows <- Filter(Negate(is.null), rows)
  if (!length(rows)) return(NULL)
  tryCatch(do.call(rbind, rows), error = function(e) NULL)
}

#' What a segment is called on the page.
#' @noRd
ag_report_segment_name <- function(k) {
  if (k > 0L) sprintf("resume %d", k) else "first segment"
}

#' The segments of a resumed run as a table: which section of the trace's
#' report each is, and which have no trace to show.
#' @noRd
ag_report_segments <- function(segs) {
  at <- 0L
  data.frame(
    segment = vapply(segs, function(s) ag_report_segment_name(s$segment), ""),
    file = vapply(segs, function(s) s$file, ""),
    section = vapply(segs, function(s) {
      if (is.null(s$trace)) return("none")
      at <<- at + 1L
      sprintf("Trace %d", at)
    }, ""),
    state = vapply(segs, function(s) s$state, ""),
    stringsAsFactors = FALSE)
}

#' Escape text for HTML. A patch holds the bytes of the files it changes, which
#' need not be UTF-8: those bytes are replaced, as ag_valid_utf8() does.
#' @noRd
ag_html <- function(x) {
  x <- as.character(x)
  bad <- which(!validUTF8(x))
  x[bad] <- vapply(x[bad], ag_valid_utf8, "", USE.NAMES = FALSE)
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

#' The settings of a run that differ from the reference, as saved, with their
#' numbers in plain digits. A data frame, or the list of rows result.json gives.
#' @noRd
ag_report_settings <- function(x) {
  if (is.character(x)) return(ag_plain_digits(x))
  if (is.list(x)) x[] <- lapply(x, ag_report_settings)
  x
}

#' Tokens of a run, with the prompt-cache split, as one line. A count that is
#' not known (NA, or null in result.json) is said to be so, never shown as 0.
#' @noRd
ag_report_tokens <- function(m) {
  if (is.null(m)) return("")
  n <- function(x) {
    x <- suppressWarnings(as.numeric(unlist(x)))
    if (length(x) != 1L || is.na(x)) return("not known")
    format(x, big.mark = ",", decimal.mark = ".", scientific = FALSE)
  }
  sprintf("%s in (%s read from the cache, %s written to it), %s out",
          n(m$tokens_in), n(m$tokens_cached), n(m$tokens_cache_write), n(m$tokens_out))
}

#' What a text is shown as when it could not be masked.
#' @noRd
.ag_report_unmasked <- "<not shown: this text could not be masked>"

#' Mask key-shaped strings in a character vector, as the core does under
#' hr_options(mask_secrets = TRUE). Returns the text and how many strings
#' were replaced.
#'
#' The core exports no function that masks text, so the strings ride in the
#' `meta` of an empty trace: hr_trace_save() masks the copy it writes and
#' counts, and hr_trace_read() gives the strings back. The key shapes are
#' then the core's own and cannot drift from the trace's section of the
#' page. A text that cannot make the trip is not shown: the page never
#' falls back to the unmasked text.
#' @noRd
ag_report_mask <- function(text) {
  text <- as.character(text)
  todo <- which(!is.na(text) & nzchar(text))
  if (!length(todo)) return(list(text = text, n = 0L))
  f <- tempfile("ag-mask-", fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  old <- hr_options(mask_secrets = TRUE)
  on.exit(hr_options(old), add = TRUE)
  back <- tryCatch({
    hr_trace_save(hr_trace(meta = list(text = as.list(unname(text[todo])))), f)
    hr_trace_read(f)
  }, error = function(e) NULL)
  got <- if (is.null(back)) NULL else back$meta$text
  ok <- length(got) == length(todo) &&
    all(vapply(got, function(g) is.character(g) && length(g) == 1L && !is.na(g), logical(1)))
  if (!ok) {
    text[todo] <- .ag_report_unmasked
    return(list(text = text, n = NA_integer_))
  }
  text[todo] <- unlist(got, use.names = FALSE)
  n <- suppressWarnings(as.integer(back$masked_at_save %ag||% NA))
  list(text = text, n = if (length(n) == 1L) n else NA_integer_)
}

#' Mask every string of a result the run's section shows. The trace and the
#' run folder are left alone: the trace has its own section, masked by
#' hr_trace_html(), and the folder is not shown. Returns the result and the
#' count.
#' @noRd
ag_report_mask_result <- function(r) {
  keep <- names(r) %in% c("trace", "run_dir")
  strings <- character(0)
  # Two passes over the same walk: the first collects the strings in order,
  # the second puts the masked ones back in that order.
  walk <- function(v, put = NULL) {
    if (is.character(v)) {
      if (is.null(put)) {
        strings <<- c(strings, as.vector(v))
        return(v)
      }
      at <- attributes(v)
      out <- put(length(v))
      attributes(out) <- at
      return(out)
    }
    if (is.list(v)) {
      at <- attributes(v)
      out <- lapply(v, walk, put = put)
      attributes(out) <- at
      return(out)
    }
    v
  }
  walk(unclass(r)[!keep])
  m <- ag_report_mask(strings)
  at <- 0L
  put <- function(k) {
    out <- m$text[at + seq_len(k)]
    at <<- at + k
    out
  }
  r[!keep] <- walk(unclass(r)[!keep], put = put)
  list(result = r, n = m$n)
}

#' The run's own section of the report, above the trace's. With `mask` the
#' text is masked before it is escaped for HTML, as hr_trace_html() does.
#' @noRd
ag_report_summary <- function(r, mask = TRUE) {
  # The decisions come from the trace, so they are read before the masking
  # and masked with the rest.
  # ag_report() reads them from every segment; a result given here alone
  # has its own trace only.
  if (is.null(r$decisions) && !is.null(r$trace)) {
    r$decisions <- tryCatch(hr_decisions(r$trace), error = function(e) NULL)
  }
  masked <- NULL
  if (isTRUE(mask)) {
    m <- ag_report_mask_result(r)
    r <- m$result
    masked <- m$n
  }
  files <- function(v) paste(as.character(unlist(v)), collapse = ", ")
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
  paste0(
    "<section id=\"agent-run\">\n",
    sprintf("<h1>Agent run %s: %s</h1>\n", ag_html(r$run_id %ag||% ""), ag_html(r$status)),
    sprintf("<p>%s</p>\n", ag_html(r$meaning %ag||% "")),
    if (isTRUE(mask)) {
      sprintf(paste0("<p class=\"masking\">Key-shaped strings masked in this section: %s. ",
                     "The files patch.diff and result.json in the run folder are not ",
                     "masked.</p>\n"),
              if (is.na(masked)) "not counted, the text could not be masked and is not shown"
              else as.character(masked))
    },
    if (length(r$caps_off)) {
      sprintf(paste0("<p class=\"caps-off\"><strong>Caps switched off:</strong> %s. ",
                     "This run had no limit on them.</p>\n"),
              ag_html(paste(r$caps_off, collapse = ", ")))
    },
    if (length(r$caps_raised)) {
      sprintf(paste0("<p class=\"caps-raised\"><strong>Caps raised by a model's overlay:</strong> ",
                     "%s.</p>\n"), ag_html(paste(unlist(r$caps_raised), collapse = ", ")))
    },
    if (length(r$safety_loosened)) {
      sprintf(paste0("<p class=\"safety-loosened\"><strong>Safety settings looser than their ",
                     "defaults:</strong> %s.</p>\n"),
              ag_html(paste(unlist(r$safety_loosened), collapse = ", ")))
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
            row("Spent", if (is.na(r$spent_usd %ag||% NA)) "not known"
                else sprintf("%s US dollars", ag_usd_text(r$spent_usd, nsmall = 2, decimal.mark = "."))),
            row("Policy denials", r$denials %ag||% 0),
            if (length(r$approvals)) row("Asked for approval", ag_approvals_text(r$approvals)),
            row("Sandbox", r$sandbox %ag||% ""), row("Model", r$model %ag||% ""),
            row("Resumes", r$resumes %ag||% 0),
            if (length(r$auto_resumes)) row("Resumed by itself", r$auto_resumes),
            row("Patch applied", if (isTRUE(r$applied)) "yes" else "no"),
            if (!is.null(r$delivered)) row("Branch made", r$delivered$branch),
            # What the patch left out or took in, and the traces the totals
            # could not be summed from: shown only when there is something.
            if (length(r$ignored_files)) {
              row("New files not in the patch (a .gitignore covers them)", files(r$ignored_files))
            },
            if (length(r$ignored_included)) {
              row("New files in the patch that a .gitignore covers", files(r$ignored_included))
            },
            if (length(r$ignored_lost)) {
              row("New files lost when the run resumed (the patch did not hold them)",
                  files(r$ignored_lost))
            },
            if (length(r$traces_missing)) {
              row("Traces missing (the token counts are not known)", files(r$traces_missing))
            },
            if (length(r$traces_partial)) {
              row("Traces that stop short (the token counts are not known)",
                  files(r$traces_partial))
            },
            row("Profile", r$profile %ag||% "none (the configuration as given)"),
            row("Tokens", ag_report_tokens(r$metrics)),
            row("Configuration hash", r$config_hash %ag||% ""),
            row("Environment hash", r$environment_hash %ag||% "")), collapse = "\n"),
    "\n</table>\n", rounds,
    ag_report_table("Settings that differ from the reference", ag_report_settings(r$settings_changed),
                    c(setting = "Setting", value = "This run", reference = "Reference")),
    if (!is.null(r$trace_segments)) {
      paste0(ag_report_table("Segments of the run", r$trace_segments,
                             c(segment = "Segment", file = "File",
                               section = "Section below", state = "Trace")),
             "<p class=\"segments\">The figures above are of the whole run. The trace of ",
             "each segment has its own section below, in the order of this table.</p>\n")
    },
    ag_report_table("Decisions", r$decisions,
                    c(segment = "Segment", point = "Point", choice = "Choice",
                      reason = "Reason", config_key = "Setting")),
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

#' The approvals of a run in words: how many calls were asked about, and how
#' many of those each approver allowed.
#' @noRd
ag_approvals_text <- function(approvals) {
  by <- vapply(approvals, function(a) as.character(a$decided_by), "")
  ok <- vapply(approvals, function(a) identical(as.character(a$decision), "allow"), logical(1))
  paste(vapply(sort(unique(by), method = "radix"), function(b) {
    sprintf("%d approved and %d refused by a %s", sum(ok & by == b), sum(!ok & by == b), b)
  }, ""), collapse = "; ")
}
