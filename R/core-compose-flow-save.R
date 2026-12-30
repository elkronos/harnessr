# core-compose-flow-save.R: a flow's finished steps on disk, so that a run that
# stopped goes on from there.
#
# One run, known by the flow's name, the item and the draw, has a folder. A
# finished step is a file in it, named by a key of everything the step could
# see: its code and settings, the client, and the prints of what was given to
# it. What a step returned is printed (hashed) once, when it is saved, and the
# print is saved with it, so a key does not depend on writing the value the
# same way twice. Each time a step runs it has a small file that says what it
# spent, written as it is spent, for the limit that all attempts share. Steps
# that run at the same time write to files of their own.

#' What a flow may still spend. A governor's limit cannot be 0.
#' @noRd
flow_left <- function(max_usd, saved) max(max_usd - (saved$spent %||% 0), 1e-9)

#' A value as bytes, and their hash.
#' @noRd
flow_bytes <- function(x) serialize(x, NULL, version = 3L)

#' @noRd
flow_print <- function(bytes) {
  f <- tempfile("print-")
  on.exit(unlink(f, expand = FALSE))
  writeBin(bytes, f)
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
  key <- hr_hash(list("flow-save-1", name, flow_print(flow_bytes(item)), as.integer(draw)))
  dir <- file.path(save_dir, paste0(gsub("[^A-Za-z0-9_-]", "-", substr(name, 1L, 20L)), "-",
                                    substr(key, 1L, 16L)))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE, mode = "0700")
  if (!dir.exists(dir)) {
    gr_abort(sprintf("Flow '%s' could not make its folder in '%s'.", name, save_dir),
             class = "gr_bad_setting")
  }
  dir <- normalizePath(dir, "/")
  claim <- exp_claim(dir, "flow", "hr_flow_busy")
  ledgers <- flow_ledgers(dir)
  count <- max(0L, as.integer(gsub("[^0-9]", "", basename(ledgers))))
  who <- base[["client"]]
  who <- if (is.list(who)) list(who[["api"]], who[["base_url"]], who[["model"]])
  stem <- function(n, node, given) {
    key <- hr_hash(list(n, node$id, who, given$pass, given$from, given$back, as.list(given$seen),
                        given$answer))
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
      if (is.null(answer) && !file.exists(question)) {
        # What the step was asked about before is not what it would get now.
        for (old in flow_questions(dir)) if (old$step == n && is.null(old$answer)) {
          unlink(old$file, expand = FALSE)
        }
        saveRDS(list(flow = name, step = n, asked = Sys.time(), input = x), question)
      }
      answer
    },
    start = function(node) {
      count <<- count + 1L
      ledger <- file.path(dir, sprintf("spending-%06d.txt", count))
      flow_note(ledger, "start", min(node$most %||% 0, flow_room(trace)))
      ledger
    },
    keep = function(job, value) {
      bytes <- flow_bytes(value)
      print <- flow_print(bytes)
      if (!is.null(job$file)) flow_write(list(value = value, print = print), bytes, job$file, job$name)
      print
    })
}

#' The ledgers of a run's steps, one file for each time a step ran.
#' @noRd
flow_ledgers <- function(dir) list.files(dir, "^spending-[0-9]+[.]txt$", full.names = TRUE)

#' Add a line to a step's ledger. The line is ended before it is written, so
#' one that a crash cut short stays apart from the next.
#' @noRd
flow_note <- function(ledger, event, usd) {
  cat(sprintf("\n%s %s", event, format(usd, digits = 15, scientific = FALSE)), file = ledger,
      append = TRUE)
}

#' What a trace may still spend, or Inf.
#' @noRd
flow_room <- function(trace) {
  max((finite_limit(trace_governor(trace)$max_cost_usd) %||% Inf) - budget_spent(trace), 0)
}

#' What a step's ledger says it spent: what it said when it ended. For one that
#' did not end, the most it could have spent, when that was known, or what it
#' had said so far.
#' @noRd
flow_spent <- function(ledger) {
  parts <- strsplit(readLines(ledger, warn = FALSE), " ", fixed = TRUE)
  parts <- Filter(function(p) length(p) == 2L && p[[1]] %in% c("start", "spent", "end"), parts)
  usd <- suppressWarnings(as.numeric(vapply(parts, `[[`, "", 2L)))
  ended <- vapply(parts, `[[`, "", 1L) == "end" & is.finite(usd)
  if (any(ended)) usd[ended][1] else max(0, usd[is.finite(usd)])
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
  secret <- vapply(outbound_secret_values(), function(v) {
    length(grepRaw(charToRaw(v), bytes, fixed = TRUE)) > 0L
  }, NA)
  if (any(secret)) {
    gr_warn(sprintf("Step '%s' returned the value of a credential, so its result was not saved.", n),
            class = "hr_flow_unsaved")
    return(invisible(NULL))
  }
  tmp <- paste0(file, ".tmp-", Sys.getpid())
  on.exit(if (file.exists(tmp)) unlink(tmp, expand = FALSE))
  ok <- tryCatch(suppressWarnings({
    saveRDS(got, tmp)
    file.rename(tmp, file)
  }), error = function(e) FALSE)
  if (!isTRUE(ok)) {
    gr_warn(sprintf("The result of step '%s' could not be saved, so a restart runs it again.", n),
            class = "hr_flow_unsaved")
  }
  invisible(NULL)
}
