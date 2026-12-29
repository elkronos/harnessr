# core-compose-flow-save.R: a flow's finished steps on disk, so that a run that
# stopped goes on from there.
#
# One run, known by the flow's name, the item and the draw, has a folder. A
# finished step is a file in it, named by a key of everything the step could
# see: its code and settings, the client, and the prints of what was given to
# it. What a step returned is printed (hashed) once, when it is saved, and the
# print is saved with it, so a key does not depend on writing the value the
# same way twice. `spending.txt` holds what each step spent, written as it is
# spent, for the limit that all attempts share.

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

#' The saved run of one item: `run()` runs a step or returns what it saved,
#' `spent` is what earlier attempts spent, and `close()` lets another process
#' in.
#' @noRd
flow_saved <- function(save_dir, name, item, base) {
  trace <- base[["trace"]]
  draw <- base[["draw_index"]] %||% trace[["draw_index"]] %||% 0L
  key <- hr_hash(list("flow-save-1", name, flow_print(flow_bytes(item)), as.integer(draw)))
  dir <- file.path(save_dir, paste0(gsub("[^A-Za-z0-9_-]", "-", substr(name, 1L, 40L)), "-",
                                    substr(key, 1L, 16L)))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE, mode = "0700")
  if (!dir.exists(dir)) {
    gr_abort(sprintf("Flow '%s' could not make its folder in '%s'.", name, save_dir),
             class = "gr_bad_setting")
  }
  claim <- exp_claim(dir, "flow", "hr_flow_busy")
  ledger <- file.path(dir, "spending.txt")
  before <- flow_ledger(ledger)
  told <- trace[["on_spend"]]
  count <- before$last
  who <- base[["client"]]
  who <- if (is.list(who)) list(who[["api"]], who[["base_url"]], who[["model"]])
  # A new line first: a line that was cut off stays apart from this one.
  write <- function(event, usd) {
    cat(sprintf("\n%d %s %s", count, event, format(usd, digits = 15, scientific = FALSE)),
        file = ledger, append = TRUE)
  }
  list(
    spent = before$spent,
    close = function() {
      trace[["on_spend"]] <- told
      exp_release(claim)
    },
    run = function(n, node, x, ctx, given) {
      keep <- node$save && !node$held
      file <- file.path(dir, paste0(gsub("[^A-Za-z0-9_-]", "-", substr(n, 1L, 40L)), "-", hr_hash(
        list(node$id, who, given$pass, given$from, given$back, as.list(given$seen))), ".rds"))
      if (keep && !is.null(got <- flow_read(file))) return(c(got, kept = TRUE))
      count <<- count + 1L
      start <- trace$spent_usd %||% 0
      write("start", min(node$most %||% 0, flow_room(trace)))
      trace[["on_spend"]] <- function(usd) {
        write("spent", usd - start)
        if (is.function(told)) told(usd)
      }
      on.exit({
        trace[["on_spend"]] <- told
        write("end", (trace$spent_usd %||% 0) - start)
      })
      value <- node$fn(x, ctx)
      bytes <- flow_bytes(value)
      got <- list(value = value, print = flow_print(bytes))
      if (keep) flow_write(got, bytes, file, n)
      c(got, kept = FALSE)
    })
}

#' What a trace may still spend, or Inf.
#' @noRd
flow_room <- function(trace) {
  max((finite_limit(trace_governor(trace)$max_cost_usd) %||% Inf) - budget_spent(trace), 0)
}

#' What a run's ledger says was spent: for a step that ended, what it said
#' then. For one that did not, the most it could have spent, when that was
#' known, or what it had said so far.
#' @noRd
flow_ledger <- function(path) {
  lines <- if (file.exists(path)) readLines(path, warn = FALSE) else character(0)
  parts <- strsplit(lines[nzchar(lines)], " ", fixed = TRUE)
  parts <- Filter(function(p) length(p) == 3L && p[[2]] %in% c("start", "spent", "end"), parts)
  id <- suppressWarnings(as.integer(vapply(parts, `[[`, "", 1L)))
  usd <- suppressWarnings(as.numeric(vapply(parts, `[[`, "", 3L)))
  ok <- !is.na(id) & is.finite(usd)
  event <- vapply(parts, `[[`, "", 2L)[ok]
  each <- vapply(split(seq_along(event), id[ok]), function(i) {
    ended <- i[event[i] == "end"]
    if (length(ended)) usd[ok][ended[1]] else max(usd[ok][i])
  }, numeric(1))
  list(spent = sum(each), last = max(0L, id[ok]))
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
