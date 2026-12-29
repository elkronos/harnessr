# A runner gets an empty directory. The coordinator keeps the identity of
# each unfinished attempt beside the runs, outside any worker's files.

#' @noRd
exp_host <- function() hr_hash(unname(Sys.info()[["nodename"]]))

#' Only a local Unix process can be checked here without sending a signal.
#' An unverifiable owner must not be treated as dead.
#' @noRd
exp_owner_gone <- function(host, pid) {
  identical(.Platform$OS.type, "unix") && identical(host, exp_host()) &&
    is.integer(pid) && length(pid) == 1L && !is.na(pid) && pid > 0L &&
    identical(tools::pskill(pid, 0L), FALSE)
}

#' Release this particular claim only. Another process may have already
#' removed a stale token. Never recursively remove the shared lock path.
#' @noRd
exp_release <- function(token) {
  if (identical(.Platform$OS.type, "windows")) {
    # Windows cannot remove a directory with file.remove(). Only the
    # owner can release its claim here. Move it aside before cleanup.
    retired <- tempfile(".retired-", tmpdir = dirname(dirname(token)))
    if (file.exists(token) && isTRUE(suppressWarnings(file.rename(dirname(token), retired)))) {
      unlink(retired, recursive = TRUE, expand = FALSE)
    }
  } else if (isTRUE(suppressWarnings(file.remove(token)))) {
    suppressWarnings(file.remove(dirname(token)))
  }
  invisible(NULL)
}

#' Publish a nonempty directory in one rename. One coordinator supervises
#' all of its own workers, from manifest checks to the last result append.
#' @noRd
exp_claim <- function(dir, what = "experiment", class = "hr_experiment_busy") {
  path <- file.path(dir, paste0(".", what, "-writer"))
  tmp <- tempfile(".claim-", tmpdir = dir)
  if (!dir.create(tmp, showWarnings = FALSE, mode = "0700")) {
    gr_abort(sprintf("Cannot create the %s writer claim.", what), class = class)
  }
  on.exit(unlink(tmp, recursive = TRUE, expand = FALSE), add = TRUE)
  name <- paste(exp_host(), Sys.getpid(), basename(tmp), sep = "_")
  if (!file.create(file.path(tmp, name), showWarnings = FALSE)) {
    gr_abort(sprintf("Cannot write the %s owner.", what), class = class)
  }
  if (dir.exists(path)) {
    prior <- list.files(path, all.files = TRUE, no.. = TRUE)
    if (length(prior) == 1L) {
      parts <- strsplit(prior, "_", fixed = TRUE)[[1L]]
      if (length(parts) == 3L && startsWith(parts[3L], ".claim-") &&
          exp_owner_gone(parts[1L], suppressWarnings(as.integer(parts[2L])))) {
        exp_release(file.path(path, prior))
      }
    }
  }
  if (!isTRUE(suppressWarnings(file.rename(tmp, path)))) {
    gr_abort(sprintf(paste("Another %s may be writing this folder.",
                           "Check the owner of .%s-writer before retrying."), what, what),
             class = class)
  }
  file.path(path, name)
}

#' One pending record per cell, with a fresh identity for every retry.
#' @noRd
exp_pending_file <- function(dir, g) {
  key <- hr_hash(list(g$arm, g$task, as.integer(g$seed)))
  file.path(dir, ".experiment-pending", paste0(key, ".json"))
}

#' @noRd
exp_pending_start <- function(dir, g, hash, coordinator, worker = coordinator, run_usd = NULL) {
  path <- exp_pending_file(dir, g)
  dir.create(dirname(path), showWarnings = FALSE, mode = "0700")
  attempt <- list(id = basename(tempfile("attempt-")), arm = g$arm, task = g$task,
                  arm_hash = hash, seed = as.integer(g$seed), host = exp_host(),
                  coordinator = coordinator, worker = worker)
  # The most it can cost, should it be cut off. As text, to keep every digit.
  if (!is.null(run_usd)) {
    attempt$run_usd <- with_plain_numbers(format(run_usd, digits = 15))
  }
  write_text_atomic(as.character(jsonlite::toJSON(attempt, auto_unbox = TRUE)), path)
  attempt
}

#' @noRd
exp_pending_read <- function(dir, path, manifest) {
  bad <- function() {
    gr_abort("An unfinished experiment attempt cannot be verified.", class = "hr_experiment_changed")
  }
  x <- tryCatch(jsonlite::fromJSON(path, simplifyVector = FALSE), error = function(e) bad())
  if (!is.list(x) || anyDuplicated(names(x)) ||
      !all(vapply(x[c("id", "arm", "task", "arm_hash", "host")], is_nonblank, logical(1))) ||
      !all(vapply(x[c("coordinator", "worker", "seed")], function(n) {
        is.integer(n) && length(n) == 1L && !is.na(n)
      }, logical(1))) || x$coordinator < 1L || x$worker < 1L ||
      !identical(x$arm_hash, manifest$arms[[x$arm]]) ||
      !x$task %in% unlist(manifest$tasks) || !x$seed %in% unlist(manifest$seeds) ||
      !identical(basename(exp_pending_file(dir, x)), basename(path))) bad()
  exp_check_name(c(x$arm, x$task), "unfinished run names")
  x
}

#' @noRd
exp_pending_clear <- function(path) {
  if (unlink(path, expand = FALSE) != 0L || file.exists(path)) {
    gr_abort("Could not retire an experiment attempt.", class = "hr_experiment_busy")
  }
}

#' Append before cleanup. A restart between these steps finds the same
#' attempt ID and can finish without charging the attempt a second time.
#' @noRd
exp_pending_record <- function(dir, x, run_dir, recorded) {
  if (!x$id %in% recorded) {
    exp_append(file.path(dir, "interrupted.jsonl"),
               c(list(arm = x$arm, arm_hash = x$arm_hash, task = x$task, seed = x$seed,
                      spent_usd = exp_left_spend(run_dir), attempt_id = x$id,
                      found = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z")),
                 if (!is.null(x[["run_usd"]])) list(run_usd = x[["run_usd"]])))
  }
  if (unlink(run_dir, recursive = TRUE, expand = FALSE) != 0L || dir.exists(run_dir)) {
    gr_abort("Could not retire an interrupted run folder.", class = "hr_experiment_busy")
  }
  exp_pending_clear(exp_pending_file(dir, x))
}

#' Read the outstanding attempts independently of today's selection. The
#' union of historical arm, task and seed names cannot prove that any given
#' combination was dispatched.
#' @noRd
exp_pending_recover <- function(dir, manifest, done, count) {
  root <- file.path(dir, ".experiment-pending")
  if (!dir.exists(root)) return(invisible(NULL))
  if (file.access(root, 4L) != 0L) {
    gr_abort("Cannot read the unfinished attempts.", class = "hr_experiment_busy")
  }
  paths <- list.files(root, pattern = "^[[:xdigit:]]{64}[.]json$", full.names = TRUE)
  if (!length(paths)) return(invisible(NULL))
  recorded <- exp_interrupted_read(dir, ids = TRUE)
  for (path in paths) {
    x <- exp_pending_read(dir, path, manifest)
    run_dir <- file.path(dir, "runs", x$arm, x$task, paste0("seed-", x$seed))
    if (paste(x$arm, x$arm_hash, x$task, x$seed) %in% done) {
      # The result was committed just before a process stopped.
      exp_pending_clear(path)
      next
    }
    if (x$worker != x$coordinator && !exp_owner_gone(x$host, x$worker)) {
      gr_abort("An earlier worker may still be writing a run.", class = "hr_experiment_busy")
    }
    if (count || x$id %in% recorded) exp_pending_record(dir, x, run_dir, recorded)
  }
  invisible(NULL)
}
