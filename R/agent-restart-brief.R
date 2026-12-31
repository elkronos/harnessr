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

#' What is said of a round whose tests passed and whose verifier did not.
#' @noRd
.ag_brief_turned_down <- "the tests passed, the verifier did not"

#' The opening of the constraints a compaction restates.
#' @noRd
.ag_brief_constraints_opening <- "Constraints that still hold:"

#' Cut a text to its head and tail when it holds more than `cap` tokens. Whole
#' lines are kept; a first or last line too long for its half is cut itself.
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
  n <- length(lines)
  mark <- "[... line cut ...]"
  room <- half - sum(hr_count_tokens(paste0(" ", mark, "\n")))
  head <- if (head_n) lines[seq_len(head_n)] else paste(ag_brief_fit(lines[1L], room), mark)
  tail <- if (tail_n) lines[seq.int(n - tail_n + 1L, n)] else ag_brief_fit(lines[n], room, end = TRUE)
  # One line: both ends are of it, with one mark between them.
  if (n == 1L) return(paste(head, tail))
  if (!tail_n) tail <- paste(mark, tail)
  left <- n - max(head_n, 1L) - max(tail_n, 1L)
  paste(c(head, if (left > 0L) sprintf("[... %d lines left out ...]", left), tail), collapse = "\n")
}

#' The longest start of a line that counts at most `room` tokens, or with
#' `end` its longest end, cut between characters.
#' @noRd
ag_brief_fit <- function(line, room, end = FALSE) {
  total <- nchar(line)
  part <- function(k) if (end) substr(line, total - k + 1L, total) else substr(line, 1L, k)
  lo <- 0L
  hi <- total
  while (hi - lo > 1L) {
    mid <- (lo + hi) %/% 2L
    if (sum(hr_count_tokens(part(mid))) <= room) lo <- mid else hi <- mid
  }
  part(lo)
}

#' Paths a shell command plainly writes: the targets of `>`, `>>`, `>|` and
#' `tee`. The command is read by the shell reader, so a `>` inside a quoted
#' string or a here-document is text, and a quoted target keeps its spaces.
#' A script given to `sh -c` is read too. A target the shell builds (`$F`)
#' names no file and is left out, and so is one for the error stream.
#' @noRd
ag_brief_bash_writes <- function(cmd) {
  if (!nzchar(cmd)) return(character(0))
  built <- function(x) grepl("[$`]", x)
  redirs <- function(text) {
    unlist(lapply(ag_shell_parse(text)$cmds, function(cm) {
      fd <- cm$redir_fd %ag||% character(0)
      dyn <- cm$redir_dyn %ag||% logical(0)
      unlist(lapply(seq_along(cm$redirs), function(k) {
        r <- cm$redirs[[k]]
        if (!r[1] %in% c(">", ">>", ">|") || !(fd[k] %ag||% "") %in% c("", "1")) return(NULL)
        if (isTRUE(dyn[k]) || built(r[2])) return(NULL)
        r[2]
      }))
    }))
  }
  out <- tryCatch({
    cmds <- ag_shell_commands(cmd)
    shells <- c("sh", "bash", "zsh", "dash", "ksh", "ash", "mksh", "rbash")
    scripts <- unlist(lapply(cmds, function(c) {
      args <- as.character(c$args %ag||% character(0))
      at <- match("-c", args)
      if (!as.character(c$verb %ag||% "") %in% shells || is.na(at) || at >= length(args)) return(NULL)
      args[at + 1L]
    }))
    redir <- unlist(lapply(unique(c(cmd, scripts)), redirs))
    tee <- unlist(lapply(cmds, function(c) {
      if (!identical(as.character(c$verb %ag||% ""), "tee")) return(NULL)
      args <- as.character(c$args %ag||% character(0))
      end <- match("--", args)
      opt <- startsWith(args, "-") & nchar(args) > 1L
      if (!is.na(end)) opt <- (opt & seq_along(args) < end) | seq_along(args) == end
      args[!opt & !built(args)]
    }))
    as.character(c(redir, tee))
  }, error = function(e) character(0))
  # Paths outside the workspace (absolute, or under the home folder) are
  # scratch files, not part of the change.
  unique(out[nzchar(out) & !startsWith(out, "/") & !startsWith(out, "~")])
}

#' A name as git quotes it (`"R/a \303\251.R"`), as it is on disk. A name
#' with no quotes comes back as it is.
#' @noRd
ag_brief_unquote <- function(x) {
  if (!grepl("^\".*\"$", x)) return(x)
  b <- as.integer(charToRaw(substr(x, 2L, nchar(x) - 1L)))
  esc <- c(a = 7L, b = 8L, t = 9L, n = 10L, v = 11L, f = 12L, r = 13L)
  out <- integer(0)
  i <- 1L
  while (i <= length(b)) {
    if (b[i] != 92L || i == length(b)) {
      out <- c(out, b[i])
      i <- i + 1L
      next
    }
    nx <- b[i + 1L]
    oct <- b[seq.int(i + 1L, min(i + 3L, length(b)))]
    if (length(oct) == 3L && all(oct >= 48L & oct <= 55L)) {
      out <- c(out, sum((oct - 48L) * c(64L, 8L, 1L)) %% 256L)
      i <- i + 4L
    } else {
      key <- rawToChar(as.raw(nx))
      out <- c(out, if (key %in% names(esc)) esc[[key]] else nx)
      i <- i + 2L
    }
  }
  res <- rawToChar(as.raw(out[out != 0L]))
  Encoding(res) <- "UTF-8"
  res
}

#' The files a diff changes, from its `diff --git` headers. A name git put
#' in quotes (one with a character outside ASCII, a quote or a tab) is read
#' back as it is on disk.
#' @noRd
ag_brief_diff_files <- function(diff) {
  if (!length(diff) || !nzchar(paste(diff, collapse = ""))) return(character(0))
  # Split as bytes: a changed file need not be UTF-8. Only the headers are
  # read as text, so only they are labelled, with any other byte replaced.
  lines <- strsplit(paste(diff, collapse = "\n"), "\n", fixed = TRUE, useBytes = TRUE)[[1]]
  heads <- grep("^diff --git ", lines, value = TRUE, useBytes = TRUE)
  Encoding(heads) <- "UTF-8"
  heads <- substring(vapply(heads, ag_valid_utf8, character(1), USE.NAMES = FALSE), 12L)
  quoted <- "\"(?:[^\"\\\\]|\\\\.)*\""
  one <- function(h) {
    # The new name is the second of the two; either may be in quotes.
    m <- regmatches(h, regexpr(paste0(quoted, "$"), h, perl = TRUE))
    if (length(m)) return(sub("^b/", "", ag_valid_utf8(ag_brief_unquote(m))))
    if (startsWith(h, "\"")) return(sub("^b/", "", sub(paste0("^", quoted, " "), "", h, perl = TRUE)))
    # `a/x b/x`: when both names are the same, the name is half the text,
    # whatever it holds; else it follows the last ` b/`.
    n <- nchar(h)
    half <- (n - 1L) %/% 2L
    if (n %% 2L == 1L && startsWith(h, "a/") &&
        identical(substring(h, 3L, half), substring(h, half + 4L, n)) &&
        identical(substring(h, half + 1L, half + 3L), " b/")) {
      return(substring(h, half + 4L, n))
    }
    sub("^a/.* b/", "", h)
  }
  unique(vapply(heads, one, character(1), USE.NAMES = FALSE))
}

#' The files a run's trace shows it changed: the paths of edit and create
#' calls that succeeded, and what shell commands plainly wrote.
#' @noRd
ag_brief_trace_files <- function(steps) {
  calls <- ag_step_calls(steps)
  out <- character(0)
  for (i in seq_along(steps)) {
    s <- steps[[i]]
    if (!identical(as.character(s$label %ag||% ""), "event.tool")) next
    d <- s$detail %ag||% list()
    if (!identical(as.character(d$status %ag||% ""), "ok")) next
    name <- as.character(d$name %ag||% "")
    if (!name %in% c("edit", "create", "bash")) next
    cl <- calls[[i]]
    args <- tryCatch(jsonlite::parse_json(as.character(cl$arguments %ag||% "{}"),
                                          simplifyVector = FALSE), error = function(e) list())
    if (!is.list(args)) next
    out <- c(out, if (name == "bash") ag_brief_bash_writes(as.character(args$command %ag||% ""))
                  else as.character(args$path %ag||% character(0)))
  }
  unique(out[nzchar(out)])
}

#' The base git folder of the sandbox a folder is in, or NULL: a sandbox
#' keeps its workspace in `workspace/` beside `base.git/`.
#' @noRd
ag_brief_sandbox_of <- function(path) {
  at <- normalizePath(path, winslash = "/", mustWork = FALSE)
  repeat {
    base <- file.path(dirname(at), "base.git")
    if (identical(basename(at), "workspace") && file.exists(file.path(base, "HEAD"))) {
      return(list(root = at, base_dir = base))
    }
    up <- dirname(at)
    if (identical(up, at)) return(NULL)
    at <- up
  }
}

#' The files a workspace's git status shows changed or added, or NULL when
#' git cannot say. `workspace` is a folder or a sandbox.
#'
#' git runs through ag_git(), so the user's settings are not read, and
#' with the file monitor and the hooks off: a `core.fsmonitor` in the
#' workspace's own settings is a command git would run here, outside the
#' policy. A sandbox's workspace is read against the sandbox's base folder,
#' which a command in the workspace does not write; a `.git` a command
#' made there is not read at all. Names come NUL-separated (`-z`), as they
#' are on disk.
#' @noRd
ag_brief_workspace_files <- function(workspace) {
  sb <- if (inherits(workspace, "ag_sandbox")) {
    list(root = workspace$root, base_dir = workspace$base_dir)
  } else ag_brief_sandbox_of(workspace)
  null_device <- if (identical(.Platform$OS.type, "windows")) "NUL" else "/dev/null"
  pre <- c("-c", "core.fsmonitor=false", "-c", paste0("core.hooksPath=", null_device),
           "--no-optional-locks", if (is.null(sb)) c("-C", workspace))
  # Asked first whether this is a repository at all: the call that reads
  # into a file does not report a failure of git.
  st <- tryCatch({
    ag_git(c(pre, "rev-parse", "--git-dir"), git_dir = sb$base_dir, work_tree = sb$root)
    ag_git_z(c(pre, "status", "--porcelain", "-z", "--untracked-files=all"),
             git_dir = sb$base_dir, work_tree = sb$root)
  }, error = function(e) NULL)
  if (is.null(st)) return(NULL)
  # A renamed or copied file has two entries: the new name with its status,
  # then the old name alone.
  out <- character(0)
  i <- 1L
  while (i <= length(st)) {
    out <- c(out, ag_status_names(st[i]))
    i <- i + if (grepl("^.?[RC]", st[i], useBytes = TRUE)) 2L else 1L
  }
  # The brief is sent to a model, so a name that is not UTF-8 has its odd bytes as codes.
  unique(ag_valid_text(out[nzchar(out)]))
}

#' The last test result the model was shown: a run_tests result or the
#' message the gate sent, whichever came last. Takes messages in order.
#' `run_tests_ids` are the ids run_tests was called with. Another tool's call
#' may have used one of them too, so the tool a result is from is read from
#' its message, else from the reply that made the call, when either says.
#' @noRd
ag_brief_last_tests <- function(messages, run_tests_ids) {
  calls <- ag_pair_calls(messages, function(m) m$tool_calls, function(m) {
    if (identical(m$role, "tool")) m$tool_call_id
  })
  for (i in rev(seq_along(messages))) {
    m <- messages[[i]]
    txt <- as.character(m$content %ag||% "")
    if (identical(m$role, "tool") && as.character(m$tool_call_id %ag||% "") %in% run_tests_ids &&
        identical(as.character(m$name %ag||% calls[[i]]$name %ag||% "run_tests"), "run_tests")) {
      return(txt)
    }
    if (identical(m$role, "user") && startsWith(txt, .ag_brief_gate_opening)) return(txt)
  }
  ""
}

#' One line per earlier round, from the repair events: its round, outcome
#' and the visible tests that failed, or that the verifier turned down a
#' change whose tests passed.
#' @noRd
ag_brief_tried <- function(steps) {
  lines <- character(0)
  for (s in steps) {
    if (!identical(as.character(s$label %ag||% ""), "event.repair")) next
    d <- s$detail %ag||% list()
    outcome <- as.character(d$outcome %ag||% "")
    if (!outcome %in% c("passed", "failed")) next
    failed <- if (isTRUE(d$hidden)) "hidden tests, not shown" else if (!is.null(d$verifier)) {
      .ag_brief_turned_down
    } else {
      f <- suppressWarnings(as.integer(d$tests_failed %ag||% NA))
      if (length(f) && !is.na(f)) sprintf("%d visible tests failed", f) else "visible tests"
    }
    lines <- c(lines, sprintf("Round %s: %s (%s).", as.character(d$round %ag||% "?"), outcome,
                              failed))
  }
  lines
}

#' The lines of ag_brief_tried() during a run: those of the trace, after one
#' for each round an earlier segment of a resumed run made, which only the
#' state holds. `fails` is the largest integer for a round the tests could
#' not judge. `detail` is never shown: it can hold a hidden run's counts.
#' @noRd
ag_brief_tried_state <- function(rounds, steps) {
  here <- unlist(lapply(steps, function(s) {
    if (identical(as.character(s$label %ag||% ""), "event.repair") &&
        isTRUE(s$detail$outcome %in% c("passed", "failed"))) as.integer(s$detail$round %ag||% NA)
  }))
  before <- Filter(function(r) !as.integer(r$round) %in% here, rounds %ag||% list())
  c(vapply(before, function(r) {
    f <- suppressWarnings(as.integer(r$fails %ag||% NA))
    sprintf("Round %d: %s (%s).", as.integer(r$round),
            if (identical(r$verdict, "passed")) "passed" else "failed",
            if (startsWith(as.character(r$detail %ag||% ""), "hidden tests")) {
              "hidden tests, not shown"
            } else if (!is.null(r$verifier)) {
              .ag_brief_turned_down
            } else if (length(f) != 1L || is.na(f) || f == .Machine$integer.max) {
              "visible tests"
            } else sprintf("%d visible tests failed", f))
  }, ""), ag_brief_tried(steps))
}

#' Open questions: those the run stopped with, from its guard event. An older
#' trace's event does not hold them: they are in the reply before it.
#' @noRd
ag_brief_questions <- function(steps) {
  out <- character(0)
  reply <- ""
  for (s in steps) {
    if (is.null(s$kind) && ag_is_string(s$response)) reply <- s$response
    if (!identical(as.character(s$label %ag||% ""), "event.guard") ||
        !identical(as.character(s$detail$guard %ag||% ""), "questions")) next
    q <- as.character(unlist(s$detail$questions))
    out <- c(out, if (length(q)) q else ag_reply_section(reply, "Questions"))
  }
  out
}

#' The brief, from its parts, in its fixed order.
#' @noRd
ag_brief_text <- function(task, constraints, files, tests, tried, questions,
                          files_title = "Files changed so far") {
  sec <- function(title, body) paste0("## ", title, "\n\n", body)
  list_or <- function(x, none) if (length(x)) paste0("- ", x, collapse = "\n") else none
  structure(paste(c(
    if (!is.null(task)) sec("Task", task),
    sec("Constraints", list_or(constraints, "None stated.")),
    sec(files_title, list_or(files, "None.")),
    sec("Last visible test result", if (nzchar(tests)) ag_brief_cap(tests) else .ag_brief_no_tests),
    sec("What was tried", list_or(tried, "No test rounds yet.")),
    sec("Open questions", list_or(questions, "None."))),
    collapse = "\n\n"), class = "ag_brief")
}

#' @export
print.ag_brief <- function(x, ...) {
  cat(unclass(x), "\n", sep = "")
  invisible(x)
}

#' A restart brief during a run, from the loop's state and context. Shares
#' its parts with ag_restart_brief_from_trace(). With `undone`, for a new
#' conversation that already holds the task and a workspace put back to its
#' start, the task is left out and the files are named as the last attempt's.
#' @noRd
ag_restart_brief <- function(state, ctx, undone = FALSE) {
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
  # Work the run was given to start from is not what an attempt changed.
  if (undone && ag_is_patch(diff) && ag_is_patch(ctx$sandbox$start)) {
    parts <- function(d) {
      p <- strsplit(d, "\n(?=diff --git )", perl = TRUE, useBytes = TRUE)[[1L]]
      sub("[ \t\r\n]+$", "", p, useBytes = TRUE)
    }
    diff <- paste(setdiff(parts(diff), parts(ctx$sandbox$start)), collapse = "\n")
  }
  files <- if (!is.null(diff)) ag_brief_diff_files(diff) else ag_brief_trace_files(steps)
  constraints <- as.character(unclass(ctx$constraints %ag||% character(0)))
  # The run restates the task among its constraints; once is enough here.
  if (undone) constraints <- constraints[!vapply(constraints, grepl, NA, pattern = trimws(task),
                                                 fixed = TRUE)]
  ag_brief_text(if (!undone) task, constraints, files,
                ag_brief_last_tests(msgs, ids %ag||% character(0)),
                ag_brief_tried_state(state$rounds, steps), ag_brief_questions(steps),
                if (undone) "Files the last attempt changed" else "Files changed so far")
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
#'     (`>`, `>>`, `>|` and `tee` to a relative path). Other writes by a shell
#'     command, such as a script that writes a file, are not seen without
#'     a workspace.}
#'   \item{Last visible test result}{The last test output the model was
#'     shown, from a `run_tests` call or the gate, cut to its head and tail
#'     past 1,500 tokens, where a line too long for its part is cut too.
#'     Hidden test output is never read; with none
#'     visible the section says "No test output is available."}
#'   \item{What was tried}{One line per test round: its round, outcome and
#'     the visible tests that failed, or that the tests passed and the
#'     verifier `verifier.kind` names did not.}
#'   \item{Open questions}{Questions the run asked that have no answer.}
#' }
#' No model is called.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()], as
#'   [ag_run()] writes it.
#' @param workspace `NULL`, or the run's workspace, whose changed files are
#'   listed: a folder that is a git checkout, or a sandbox from
#'   [ag_sandbox()] or its workspace folder. git is run without the user's
#'   settings; for a sandbox it reads the sandbox's own base, never a
#'   repository a command made in the workspace.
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
  if (!is.null(workspace) && !inherits(workspace, "ag_sandbox") &&
      (!ag_is_string(workspace) || !dir.exists(workspace))) {
    ag_abort("`workspace` must be a folder, a sandbox, or NULL.", "gr_bad_setting")
  }
  if (!is.null(constraints) && (!is.character(constraints) || anyNA(constraints))) {
    ag_abort("`constraints` must be a character vector, or NULL.", "gr_bad_setting")
  }
  steps <- Filter(is.list, trace$steps %ag||% list())
  # The agent's own: a reviewer's or a summariser's request is on the trace too.
  reqs <- steps[ag_diag_own_requests(steps) & vapply(steps, ag_mine_is_request, NA)]
  first <- if (length(reqs)) reqs[[1]]$prompt else list()
  users <- Filter(function(m) identical(m$role, "user"), first)
  task <- if (length(users)) as.character(users[[1]]$content) else ""
  last <- if (length(reqs)) reqs[[length(reqs)]]$prompt else list()
  if (is.null(constraints)) {
    opening <- paste0(.ag_brief_constraints_opening, "\n- ")
    restated <- Filter(function(m) identical(m$role, "user") &&
                         startsWith(as.character(m$content %ag||% ""), opening), last)
    # The list as the model was shown it, whole: a constraint may have several
    # lines, some of them items, so where each ends is not known.
    constraints <- if (length(restated)) {
      substring(as.character(restated[[length(restated)]]$content), nchar(opening) + 1L)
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
  }, steps), function(s) list(role = "tool", name = s$detail$name,
                              tool_call_id = as.character(s$detail$call_id %ag||% ""),
                              content = as.character(s$detail$observation %ag||% "")))
  tests <- ag_brief_last_tests(c(last, after), ids %ag||% character(0))
  ag_brief_text(task, constraints, files, tests, ag_brief_tried(steps), ag_brief_questions(steps))
}
