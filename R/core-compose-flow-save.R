# core-compose-flow-save.R: a flow's finished steps on disk, so that a run that
# stopped goes on from there.
#
# One run, known by the flow's name, the item and the draw, has a folder. A
# finished step is a file in it, named by a key of everything the step could
# see: its code and settings, the client, and the prints of what was given to
# it. What a step returned is printed (hashed) once, when it is saved, and the
# print is saved with it, so a key does not depend on writing the value the
# same way twice. Each time a step runs it has a small file that says what it
# spent, written as it is spent, for the limit that all attempts share. Arms of
# a benchmark may share the folder: each counts and asks for itself. Steps
# that run at the same time write to files of their own.

#' What a flow may still spend. A governor's limit cannot be 0.
#' @noRd
flow_left <- function(max_usd, saved) max(max_usd - (saved$spent %||% 0), 1e-9)

#' A value as bytes, to look for a credential in.
#' @noRd
flow_bytes <- function(x) serialize(x, NULL, version = 3L)

#' The hash of a value. Version 3 of R's format says how R holds a vector and
#' the session's encoding, and the first 14 bytes of any version hold that of R.
#' None of these is part of the value, and with them the same item had another
#' folder in another session.
#' @noRd
flow_print <- function(x) {
  f <- tempfile("print-")
  on.exit(unlink(f, expand = FALSE))
  writeBin(serialize(x, NULL, version = 2L)[-(1:14)], f)
  unname(tools::md5sum(f))
}

#' The saved run of one item. `spent` is what earlier attempts spent. `file()`
#' is where a step's result belongs, `start()` opens a ledger for a step about
#' to run, `keep()` saves what it returned and gives its print, and `close()`
#' lets another process in.
#' @noRd
flow_saved <- function(save_dir, name, item, base) {
  trace <- base[["trace"]]
  draw <- base[["draw_index"]] %||% trace[["draw_index"]] %||% 0L
  key <- hr_hash(list("flow-save-1", name, flow_print(item), as.integer(draw)))
  dir <- file.path(save_dir, paste0(gsub("[^A-Za-z0-9_-]", "-", substr(name, 1L, 20L)), "-",
                                    substr(key, 1L, 16L)))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE, mode = "0700")
  if (!dir.exists(dir)) {
    gr_abort(sprintf("Flow '%s' could not make its folder in '%s'.", name, save_dir),
             class = "gr_bad_setting")
  }
  dir <- normalizePath(dir, "/")
  claim <- exp_claim(dir, "flow", "hr_flow_busy")
  arm <- if (is.null(base[["arm"]])) "" else substr(hr_hash(list(base[["arm"]], base[["params"]])), 1L, 8L)
  ledgers <- flow_ledgers(dir, arm)
  count <- max(0L, as.integer(sub("^.*-([0-9]+)[.]txt$", "\\1", basename(ledgers))))
  who <- base[["client"]]
  who <- if (is.list(who)) list(who[["api"]], who[["base_url"]], who[["model"]])
  stem <- function(n, node, given) {
    # The item, or one earlier output under its name, in place of that output.
    gets <- if (identical(node$input, "item")) "item" else
      if (isTRUE(node$named) && length(node$after) == 1L) "named"
    key <- hr_hash(c(list(n, node$id, who, given$pass, given$from, given$back, as.list(given$seen),
                          given$answer), gets))
    # Short, since Windows allows a whole path 260 characters.
    paste0(gsub("[^A-Za-z0-9_-]", "-", substr(n, 1L, 20L)), "-", substr(key, 1L, 24L))
  }
  list(
    dir = dir,
    spent = sum(vapply(ledgers, flow_spent, numeric(1))),
    close = function() exp_release(claim),
    file = function(n, node, given) {
      if (!node$save || node$held) return(NULL)
      file.path(dir, paste0(stem(n, node, given), ".rds"))
    },
    # The answer to one question, or NULL when there is none yet. The question
    # is known by all the step would be given, so no answer serves another.
    ask = function(n, node, given, x) {
      question <- file.path(dir, paste0("ask-", stem(n, node, given), ".rds"))
      answer <- flow_answer_read(question)
      if (is.null(answer) && is.null(flow_question_read(question))) {
        if (flow_has_secret(flow_bytes(x))) {
          gr_abort(sprintf(paste("Flow '%s': step '%s' waits for a person, and what it would be given holds",
                                 "the value of a credential, so the question was not saved."), name, n),
                   class = c("hr_flow_unsaved", "gr_bad_setting"))
        }
        # What the step was asked about before is not what it would get now.
        for (old in flow_questions(dir)) if (old$step == n && old$arm == arm && is.null(old$answer)) {
          unlink(old$file, expand = FALSE)
        }
        if (!flow_put(list(flow = name, step = n, asked = Sys.time(), input = x, arm = arm), question)) {
          gr_abort(sprintf("Flow '%s': the question of step '%s' could not be saved.", name, n),
                   class = c("hr_flow_unsaved", "gr_bad_setting"))
        }
      }
      answer
    },
    start = function(node) {
      count <<- count + 1L
      ledger <- file.path(dir, sprintf("spending-%s%06d.txt", if (nzchar(arm)) paste0(arm, "-") else "", count))
      flow_note(ledger, "start", min(node$most %||% 0, flow_room(trace)))
      ledger
    },
    keep = function(job, value) {
      print <- flow_print(value)
      if (!is.null(job$file)) flow_write(list(value = value, print = print), flow_bytes(value), job$file, job$name)
      print
    })
}

#' The ledgers of a run's steps, one file for each time a step ran for `arm`.
#' @noRd
flow_ledgers <- function(dir, arm = "") {
  list.files(dir, paste0("^spending-", if (nzchar(arm)) paste0(arm, "-"), "[0-9]{6,}[.]txt$"), full.names = TRUE)
}

#' Add a line to a step's ledger. The line is ended before it is written, so
#' one that a crash cut short stays apart from the next.
#' @noRd
flow_note <- function(ledger, event, usd) {
  cat(sprintf("\n%s %s", event, with_plain_numbers(format(usd, digits = 15, scientific = FALSE))), file = ledger,
      append = TRUE)
}

#' What a trace may still spend, or Inf.
#' @noRd
flow_room <- function(trace) {
  max((finite_limit(trace_governor(trace)$max_cost_usd) %||% Inf) - budget_spent(trace), 0)
}

#' What a step's ledger says it spent: what it said when it ended. For one that
#' did not end, the most it could have spent, when that was known, or what it
#' had said so far. A step that its share of the limit refused in a worker runs
#' again with the same ledger, so all its runs are added up.
#' @noRd
flow_spent <- function(ledger) {
  parts <- strsplit(readLines(ledger, warn = FALSE), " ", fixed = TRUE)
  parts <- Filter(function(p) length(p) == 2L && p[[1]] %in% c("start", "spent", "end"), parts)
  usd <- suppressWarnings(as.numeric(vapply(parts, `[[`, "", 2L)))
  event <- vapply(parts, `[[`, "", 1L)
  run <- cumsum(event == "start" | c("", event)[seq_along(event)] == "end")
  sum(vapply(split(seq_along(usd), run), function(i) {
    i <- i[is.finite(usd[i])]
    ended <- i[event[i] == "end"]
    if (length(ended)) usd[ended[1]] else max(0, usd[i])
  }, numeric(1)))
}

#' Whether a step was run before with this ledger.
#' @noRd
flow_ran <- function(ledger) {
  file.exists(ledger) && any(grepl("^(spent|end) ", readLines(ledger, warn = FALSE)))
}

#' A saved step, or NULL when there is none that can be read.
#' @noRd
flow_read <- function(file) {
  if (!file.exists(file)) return(NULL)
  got <- tryCatch(suppressWarnings(readRDS(file)), error = function(e) NULL)
  if (is.list(got) && identical(names(got), c("value", "print")) && is_nonblank(got$print)) got
}

#' Save a step in one move. One that cannot be saved is a warning: its result
#' is paid for and the run goes on with it.
#' @noRd
flow_write <- function(got, bytes, file, n) {
  if (flow_has_secret(bytes)) {
    gr_warn(sprintf("Step '%s' returned the value of a credential, so its result was not saved.", n),
            class = "hr_flow_unsaved")
    return(invisible(NULL))
  }
  if (!flow_put(got, file)) {
    gr_warn(sprintf("The result of step '%s' could not be saved, so a restart runs it again.", n),
            class = "hr_flow_unsaved")
  }
  invisible(NULL)
}

#' Whether bytes hold the value of a credential.
#' @noRd
flow_has_secret <- function(bytes) {
  any(vapply(outbound_secret_values(), function(v) length(grepRaw(charToRaw(v), bytes, fixed = TRUE)) > 0L, NA))
}

#' Put a value in a file in one move, so that no reader finds half of it.
#' `TRUE` when it is there.
#' @noRd
flow_put <- function(got, file) {
  tmp <- paste0(file, ".tmp-", Sys.getpid())
  on.exit(if (file.exists(tmp)) unlink(tmp, expand = FALSE))
  isTRUE(tryCatch(suppressWarnings({
    saveRDS(got, tmp)
    file.rename(tmp, file)
  }), error = function(e) FALSE))
}
