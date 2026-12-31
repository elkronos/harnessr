# core-compose-flow-log.R: what each step of a run of a flow was given and what
# it returned, as text.
#
# A trace says which steps ran. This keeps what passed between them, for a
# person to read and for hr_graph() to replay. It is kept in memory alone.

#' Keep what each step of a workflow was given and returned
#'
#' Put a log in the context of a run as `flow_log`, and [hr_flow()] notes in it,
#' step by step, what each step was given and what it returned. Read it as a data
#' frame, or give it to [hr_graph()] to replay the run on a drawing.
#'
#' The log holds text, up to `max_chars` characters of each value, and is kept in
#' memory only. A data frame, a list inside a list and an object without a `text` are
#' noted by their kind and size. A value with a credential in it (see [hr_secrets_found()]) is
#' withheld, and so is what a held step returned. A flow run inside a step is
#' noted in the same log under its own name, unless the step ran in another
#' process because the flow has several `workers`.
#'
#' @param max_chars The most characters to keep of one value.
#' @param x An `hr_flow_log`.
#' @param row.names,optional,... Not used.
#' @return A log, an environment of class `hr_flow_log`. `as.data.frame()` gives a
#'   row for each pass of a step, in order: `run`, the number of the run in this log;
#'   `flow`; `step`; `pass`; `outcome`; `from`, the steps its input came from,
#'   joined by `";"`, or `""` when it was given the item; `given`; and `returned`.
#'   `outcome` is `"ran"`, `"saved"` (its result was saved before), `"skipped"`, `"limit"` (a loop at its `max_times`),
#'   `"asked"` (it waits for a person), `"refused"` (a person said no) or `"unfinished"`.
#' @seealso [hr_graph()], [hr_flow()], [hr_trace_events()],
#'   `vignette("workflows")`, section "See it and replay it"
#' @family harness
#' @export
#' @examples
#' loud <- hr_step("loud", function(input, ctx) toupper(input))
#' mark <- hr_step("mark", function(input, ctx) paste0(input, "!"))
#' flow <- hr_flow(loud, mark, name = "shout")
#' log <- hr_flow_log()
#' flow$run("hello", list(flow_log = log))
#' as.data.frame(log)[, c("step", "given", "returned")]
hr_flow_log <- function(max_chars = 2000L) {
  plain_args()
  if (!is.numeric(max_chars) || length(max_chars) != 1L || is.na(max_chars) || max_chars < 1) {
    gr_abort("`max_chars` must be one number, 1 or more.", class = "gr_bad_setting")
  }
  log <- new.env(parent = emptyenv())
  log$max_chars <- max_chars
  log$runs <- character(0)
  log$rows <- list()
  structure(log, class = "hr_flow_log")
}

#' @rdname hr_flow_log
#' @export
as.data.frame.hr_flow_log <- function(x, row.names = NULL, optional = FALSE, ...) {
  col <- function(k, as) vapply(x$rows, function(r) r[[k]], as)
  data.frame(run = col("run", 1L), flow = col("flow", ""), step = col("step", ""),
             pass = col("pass", 1L), outcome = col("outcome", ""),
             from = vapply(x$rows, function(r) paste(r$from, collapse = ";"), ""),
             given = col("given", ""), returned = col("returned", ""), stringsAsFactors = FALSE)
}

#' @rdname hr_flow_log
#' @export
print.hr_flow_log <- function(x, ...) {
  cat(sprintf("<hr_flow_log> %d run(s), %d step(s) noted\n", length(x$runs), length(x$rows)))
  for (r in x$rows) cat(sprintf("  %s: %s, %s\n", r$flow, r$step, r$outcome))
  invisible(x)
}

#' The functions a run of a flow notes its steps with, or NULL without a log.
#' @noRd
flow_logger <- function(log, flow) {
  if (is.null(log)) return(NULL)
  if (!inherits(log, "hr_flow_log")) {
    gr_abort("`flow_log` in the context of a flow must come from hr_flow_log().", class = "gr_bad_setting")
  }
  log$runs <- c(log$runs, flow)
  run <- length(log$runs)
  open <- list()
  add <- function(step, pass, outcome, from, given = NULL) {
    log$rows[[length(log$rows) + 1L]] <- list(
      run = run, flow = flow, step = step, pass = as.integer(pass), outcome = outcome,
      from = as.character(from),
      given = if (is.null(given)) NA_character_ else flow_log_text(given[[1L]], log$max_chars),
      returned = NA_character_)
    length(log$rows)
  }
  list(
    pass_by = function(step, pass, outcome, from) add(step, pass, outcome, from),
    begin = function(job) {
      # A step may be given the item, whatever it follows.
      from <- if (!identical(job$given$gets, "item")) job$given$back %||% job$given$from
      open[[job$name]] <<- add(job$name, job$given$pass, "unfinished", from, list(job$x))
    },
    end = function(step, value, outcome, held) {
      i <- open[[step]]
      log$rows[[i]]$outcome <- outcome
      log$rows[[i]]$returned <- if (held) "[held: what this step returned is not shown]" else
        flow_log_text(value, log$max_chars)
    })
}

#' A value as text a person can read, at most `max` characters of it.
#' @noRd
flow_log_text <- function(x, max) {
  text <- tryCatch(shown_utf8(flow_value_text(x, max)), error = function(e) sprintf("<%s>", class(x)[1L]))
  if (length(hr_secrets_found(text))) return(withheld_text())
  if (nchar(text) <= max) return(text)
  paste0(substr(text, 1L, max), sprintf("\n[cut: %d characters in all]", nchar(text)))
}

#' What stands in a log or a drawing for text with a credential in it.
#' @noRd
withheld_text <- function() "[withheld: it held a credential]"

#' Text as UTF-8, with any byte that is no character written as its code.
#' @noRd
shown_utf8 <- function(x) {
  x <- readable_utf8(x)
  bad <- !is.na(x) & !validUTF8(x)
  x[bad] <- iconv(x[bad], "UTF-8", "UTF-8", sub = "byte")
  x
}

#' A value as one string: text as it is, a list as a line for each part, and an
#' object by its own `text` when it has one, as a reply has. Of numbers no more
#' than `max` are written out, since the text is cut there.
#' @noRd
flow_value_text <- function(x, max, deep = TRUE) {
  if (is.null(x)) return("NULL")
  if (is.data.frame(x)) {
    return(sprintf("<data frame: %d row(s), columns %s>", nrow(x), paste(names(x), collapse = ", ")))
  }
  if (is.list(x)) {
    said <- if (is.object(x) && "text" %in% names(x)) .subset2(x, "text")
    if (is.character(said) && length(said) == 1L && !is.na(said)) return(said)
    if (is.object(x)) return(sprintf("<%s>", class(x)[1L]))
    if (!length(x)) return("an empty list")
    if (!deep) return(sprintf("a list of %d", length(x)))
    lines <- vapply(x, flow_value_text, "", max = max, deep = FALSE)
    n <- names(x) %||% rep("", length(x))
    return(paste0(ifelse(nzchar(n), paste0(n, ": "), ""), lines, collapse = "\n"))
  }
  if (is.atomic(x)) {
    if (!is.character(x) && length(x) > max) {
      return(sprintf("%s\n[cut: %d values in all]", flow_value_text(x[seq_len(max)], max), length(x)))
    }
    v <- if (is.character(x)) unname(x) else format(x, trim = TRUE)
    return(paste(ifelse(is.na(x), "NA", v), collapse = if (is.character(x)) "\n" else ", "))
  }
  sprintf("<%s>", class(x)[1L])
}
