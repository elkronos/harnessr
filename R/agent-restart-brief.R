# agent-restart-brief.R: a brief that a fresh start of a run could begin
# from: the task and constraints as given, the files changed so far, the
# last test result the model was shown, what each round tried, and the
# questions still open. Built from a trace after the run, or from the
# loop's state during one; both share one builder. Hidden test output is
# never read: only what the model itself was shown goes in.

#' The tokens the test section may hold.
#' @noRd
.ag_brief_test_tokens <- 1500L

#' The section text when no visible test output exists.
#' @noRd
.ag_brief_no_tests <- "No test output is available."

#' The opening of the message the gate sends when visible tests fail.
#' @noRd
.ag_brief_gate_opening <- "The tests do not pass yet"

#' The opening of the constraints a compaction restates.
#' @noRd
.ag_brief_constraints_opening <- "Constraints that still hold:"

#' Cut a text to its head and tail when it holds more than `cap` tokens.
#' @noRd
ag_brief_cap <- function(text, cap = .ag_brief_test_tokens) {
  if (!nzchar(text) || sum(hr_count_tokens(text)) <= cap) return(text)
  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  tok <- vapply(lines, function(l) as.numeric(sum(hr_count_tokens(paste0(l, "\n")))),
                numeric(1), USE.NAMES = FALSE)
  half <- cap / 2
  head_n <- max(0L, sum(cumsum(tok) <= half))
  tail_n <- max(0L, sum(cumsum(rev(tok)) <= half))
  if (head_n + tail_n >= length(lines)) return(text)
  paste(c(lines[seq_len(head_n)],
          sprintf("[... %d lines left out ...]", length(lines) - head_n - tail_n),
          if (tail_n) lines[seq.int(length(lines) - tail_n + 1L, length(lines))]),
        collapse = "\n")
}

#' Paths a shell command plainly writes: the targets of `>`, `>>` and `tee`.
#' @noRd
ag_brief_bash_writes <- function(cmd) {
  if (!nzchar(cmd)) return(character(0))
  redir <- regmatches(cmd, gregexpr("(?<![0-9&])>>?\\s*([^\\s;&|<>]+)", cmd, perl = TRUE))[[1]]
  redir <- sub("^>>?\\s*", "", redir)
  tee <- regmatches(cmd, gregexpr("\\btee\\s+(?:-a\\s+)?([^\\s;&|<>]+)", cmd, perl = TRUE))[[1]]
  tee <- sub("^tee\\s+(-a\\s+)?", "", tee)
  out <- gsub("^['\"]|['\"]$", "", c(redir, tee))
  # Paths outside the workspace (absolute, or under the home folder) are
  # scratch files, not part of the change.
  out[nzchar(out) & !startsWith(out, "/") & !startsWith(out, "~")]
}

#' The files a diff changes, from its `diff --git` headers.
#' @noRd
ag_brief_diff_files <- function(diff) {
  if (!length(diff) || !nzchar(paste(diff, collapse = ""))) return(character(0))
  lines <- strsplit(paste(diff, collapse = "\n"), "\n", fixed = TRUE)[[1]]
  heads <- lines[startsWith(lines, "diff --git ")]
  unique(sub("^diff --git a/.* b/", "", heads))
}

#' The files a run's trace shows it changed: the paths of edit and create
#' calls that succeeded, and what shell commands plainly wrote.
#' @noRd
ag_brief_trace_files <- function(steps) {
  calls <- list()
  for (s in steps) {
    for (cl in s$tool_calls %ag||% list()) calls[[as.character(cl$id %ag||% "")]] <- cl
  }
  out <- character(0)
  for (s in steps) {
    if (!identical(as.character(s$label %ag||% ""), "event.tool")) next
    d <- s$detail %ag||% list()
    if (!identical(as.character(d$status %ag||% ""), "ok")) next
    name <- as.character(d$name %ag||% "")
    if (!name %in% c("edit", "create", "bash")) next
    cl <- calls[[as.character(d$call_id %ag||% "")]]
    args <- tryCatch(jsonlite::fromJSON(as.character(cl$arguments %ag||% "{}"),
                                        simplifyVector = FALSE), error = function(e) list())
    if (!is.list(args)) next
    out <- c(out, if (name == "bash") ag_brief_bash_writes(as.character(args$command %ag||% ""))
                  else as.character(args$path %ag||% character(0)))
  }
  unique(out[nzchar(out)])
}

#' The files a workspace's git status shows changed or added.
#' @noRd
ag_brief_workspace_files <- function(workspace) {
  st <- tryCatch(suppressWarnings(system2("git", c("-C", shQuote(workspace), "status",
                                                   "--porcelain", "--untracked-files=all"),
                                          stdout = TRUE, stderr = FALSE)),
                 error = function(e) character(0))
  if (!is.null(attr(st, "status"))) return(NULL)
  st <- st[nzchar(st)]
  path <- substring(st, 4L)
  path <- sub("^.* -> ", "", path)
  unique(gsub("^\"|\"$", "", path))
}

#' The last test result the model was shown: a run_tests result or the
#' message the gate sent, whichever came last. Takes messages in order.
#' @noRd
ag_brief_last_tests <- function(messages, run_tests_ids) {
  for (m in rev(messages)) {
    txt <- as.character(m$content %ag||% "")
    if (identical(m$role, "tool") && as.character(m$tool_call_id %ag||% "") %in% run_tests_ids) {
      return(txt)
    }
    if (identical(m$role, "user") && startsWith(txt, .ag_brief_gate_opening)) return(txt)
  }
  ""
}

#' One line per earlier round, from the repair events: its round, outcome
#' and the visible tests that failed.
#' @noRd
ag_brief_tried <- function(steps) {
  lines <- character(0)
  for (s in steps) {
    if (!identical(as.character(s$label %ag||% ""), "event.repair")) next
    d <- s$detail %ag||% list()
    outcome <- as.character(d$outcome %ag||% "")
    if (!outcome %in% c("passed", "failed")) next
    failed <- if (isTRUE(d$hidden)) "hidden tests, not shown" else {
      f <- suppressWarnings(as.integer(d$tests_failed %ag||% NA))
      if (length(f) && !is.na(f)) sprintf("%d visible tests failed", f) else "visible tests"
    }
    lines <- c(lines, sprintf("Round %s: %s (%s).", as.character(d$round %ag||% "?"), outcome,
                              failed))
  }
  lines
}

#' Open questions: question events with no answer.
#' @noRd
ag_brief_questions <- function(steps) {
  q <- Filter(function(s) identical(as.character(s$label %ag||% ""), "event.question") &&
                is.null(s$detail$answer), steps)
  vapply(q, function(s) as.character(s$detail$text %ag||% ""), character(1))
}

#' The brief, from its parts, in its fixed order.
#' @noRd
ag_brief_text <- function(task, constraints, files, tests, tried, questions) {
  sec <- function(title, body) paste0("## ", title, "\n\n", body)
  list_or <- function(x, none) if (length(x)) paste0("- ", x, collapse = "\n") else none
  structure(paste(
    sec("Task", task),
    sec("Constraints", list_or(constraints, "None stated.")),
    sec("Files changed so far", list_or(files, "None.")),
    sec("Last visible test result", if (nzchar(tests)) ag_brief_cap(tests) else .ag_brief_no_tests),
    sec("What was tried", list_or(tried, "No test rounds yet.")),
    sec("Open questions", list_or(questions, "None.")),
    sep = "\n\n"), class = "ag_brief")
}

#' @export
print.ag_brief <- function(x, ...) {
  cat(unclass(x), "\n", sep = "")
  invisible(x)
}

#' A restart brief during a run, from the loop's state and context. Shares
#' its parts with ag_restart_brief_from_trace().
#' @noRd
ag_restart_brief <- function(state, ctx) {
  msgs <- state$messages %ag||% list()
  task <- Filter(function(m) identical(m$source, "task"), msgs)
  task <- if (length(task)) as.character(task[[1]]$content) else ""
  steps <- Filter(is.list, ctx$trace$steps %ag||% list())
  ids <- unlist(lapply(msgs, function(m) {
    vapply(Filter(function(cl) identical(cl$name, "run_tests"), m$tool_calls %ag||% list()),
           function(cl) as.character(cl$id), character(1))
  }))
  # The workspace's own diff when there is one: a shell command can write
  # files the trace does not name.
  diff <- if (is.function(ctx$sandbox$diff)) tryCatch(ctx$sandbox$diff(), error = function(e) NULL)
  files <- if (!is.null(diff)) ag_brief_diff_files(diff) else ag_brief_trace_files(steps)
  ag_brief_text(task, as.character(unclass(ctx$constraints %ag||% character(0))),
                files, ag_brief_last_tests(msgs, ids %ag||% character(0)),
                ag_brief_tried(steps), ag_brief_questions(steps))
}

#' A brief to restart a run from
#'
#' `ag_restart_brief_from_trace()` builds, from a run's trace, the brief a
#' fresh start of the run could begin from. Its sections, in order:
#' \describe{
#'   \item{Task}{The task as the run was given it, word for word.}
#'   \item{Constraints}{As given, word for word: `constraints` when given,
#'     else the latest constraints a compaction restated, else none.}
#'   \item{Files changed so far}{From the workspace's git status when
#'     `workspace` is given; else the paths of successful `edit` and
#'     `create` calls and the workspace files shell commands plainly wrote
#'     (`>`, `>>` and `tee` to a relative path). Other writes by a shell
#'     command, such as a script that writes a file, are not seen without
#'     a workspace.}
#'   \item{Last visible test result}{The last test output the model was
#'     shown, from a `run_tests` call or the gate, cut to its head and tail
#'     past 1,500 tokens. Hidden test output is never read; with none
#'     visible the section says "No test output is available."}
#'   \item{What was tried}{One line per test round: its round, outcome and
#'     the visible tests that failed.}
#'   \item{Open questions}{Questions the run asked that have no answer.}
#' }
#' No model is called.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()], as
#'   [ag_run()] writes it.
#' @param workspace `NULL`, or the run's workspace folder, a git checkout,
#'   whose changed files are listed.
#' @param constraints `NULL`, or the constraints to list, word for word.
#' @return The brief, a string of class `"ag_brief"`, in Markdown.
#' @seealso [ag_trace_mine()], [ag_resume()]
#' @family agent
#' @export
#' @examples
#' tr <- hr_trace()
#' cl <- hr_mock_client("ok")
#' invisible(hr_call(cl, list(list(role = "system", content = "You fix bugs."),
#'                            list(role = "user", content = "Make f() return 1.")),
#'                   trace = tr, label = "agent.step.1"))
#' ag_restart_brief_from_trace(tr, constraints = "Change the code, never the tests.")
ag_restart_brief_from_trace <- function(trace, workspace = NULL, constraints = NULL) {
  if (!inherits(trace, "gr_trace")) {
    ag_abort("`trace` must be a trace from hr_trace() or hr_trace_read().", "gr_bad_setting")
  }
  if (!is.null(workspace) && (!ag_is_string(workspace) || !dir.exists(workspace))) {
    ag_abort("`workspace` must be a folder, or NULL.", "gr_bad_setting")
  }
  if (!is.null(constraints) && (!is.character(constraints) || anyNA(constraints))) {
    ag_abort("`constraints` must be a character vector, or NULL.", "gr_bad_setting")
  }
  steps <- Filter(is.list, trace$steps %ag||% list())
  reqs <- Filter(function(s) is.list(s$prompt) && length(s$prompt) && is.null(s$kind), steps)
  first <- if (length(reqs)) reqs[[1]]$prompt else list()
  users <- Filter(function(m) identical(m$role, "user"), first)
  task <- if (length(users)) as.character(users[[1]]$content) else ""
  last <- if (length(reqs)) reqs[[length(reqs)]]$prompt else list()
  if (is.null(constraints)) {
    restated <- Filter(function(m) identical(m$role, "user") &&
                         startsWith(as.character(m$content %ag||% ""),
                                    .ag_brief_constraints_opening), last)
    constraints <- if (length(restated)) {
      l <- strsplit(as.character(restated[[length(restated)]]$content), "\n", fixed = TRUE)[[1]]
      sub("^- ", "", l[startsWith(l, "- ")])
    } else character(0)
  }
  files <- if (!is.null(workspace)) ag_brief_workspace_files(workspace) else NULL
  if (is.null(files)) files <- ag_brief_trace_files(steps)
  # The messages the model was shown, in order: the last prompt and the
  # tool results recorded after it.
  ids <- unlist(lapply(steps, function(s) {
    vapply(Filter(function(cl) identical(cl$name, "run_tests"), s$tool_calls %ag||% list()),
           function(cl) as.character(cl$id %ag||% ""), character(1))
  }))
  last_step <- if (length(reqs)) as.integer(reqs[[length(reqs)]]$step %ag||% 0L) else 0L
  after <- lapply(Filter(function(s) {
    identical(as.character(s$label %ag||% ""), "event.tool") &&
      isTRUE(as.integer(s$step %ag||% 0L) > last_step)
  }, steps), function(s) list(role = "tool", tool_call_id = as.character(s$detail$call_id %ag||% ""),
                              content = as.character(s$detail$observation %ag||% "")))
  tests <- ag_brief_last_tests(c(last, after), ids %ag||% character(0))
  ag_brief_text(task, constraints, files, tests, ag_brief_tried(steps), ag_brief_questions(steps))
}
