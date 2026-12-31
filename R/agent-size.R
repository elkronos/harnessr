# agent-size.R: how big a container a task set needs.
#
# A test run killed for running out of memory looks, without a check, like
# code that does not work, and a limit set far too high wastes the machine
# that runs several at once. ag_sandbox_size() runs each task's tests once
# in the sandbox, with its hidden tests, measures the time and the most
# memory each used, and suggests a memory limit and how many runs fit at
# once. It calls no model and costs nothing but machine time.

#' Measure how big a sandbox a set of tasks needs
#'
#' `ag_sandbox_size()` runs each task's tests, hidden ones included, in a
#' fresh sandbox at the task's commit, and records how long they took and
#' the most memory they used. From the largest it suggests a memory limit
#' (half again the peak, rounded up to 512 MB, at least 1 GB) and how many
#' runs fit on the machine at once (by its CPUs and by 85 percent of its
#' memory). No model is called. It measures the tasks' own test runs; the
#' commands an agent runs during a task (a whole test suite, a package
#' check) can need more, so leave headroom above the suggestion.
#'
#' Memory is measured in the `"container"` sandbox, which reads its
#' cgroup's peak when the tests end. A run killed for running out of memory
#' is marked `oom`; then no limit is suggested: raise `memory` and measure
#' again. An error, a timeout or a task without tests also leaves the
#' recommendation empty. In [ag_run()] an out-of-memory run ends `"error"` with stop reason
#' `"out_of_memory"`, never as a failure of the change.
#'
#' @param tasks A list of [ag_task()]s, or an [ag_task_set()] (with `repo`).
#' @param memory The memory limit to measure under, such as `"8g"`. Set it
#'   above what you expect, so the measure is not cut short.
#' @param cpus The CPU limit to measure under, or `NULL` for none.
#' @param repeats How many times to run each task's tests.
#' @param sandbox The sandbox kind. `"container"`, the default, needs Docker
#'   running and the image of [ag_sandbox_image()]; without them the call stops
#'   with an error of class `ag_no_container`. `"copy"` runs the tests on this
#'   machine and gives times only.
#' @param timeout Seconds each test run may take. It is set well above the
#'   limit of a run (`tools.timeout_s`, 300 seconds by default) on purpose,
#'   so a slow test run is measured, not cut short; when the slowest one
#'   took longer than that limit, the note says so, since [ag_run()] would
#'   stop it.
#' @param repo The repository of an [ag_task_set()].
#' @param ... Passed to the sandbox, such as `image`.
#' @return An object of class `ag_sandbox_size`: `runs`, a data frame with
#'   one row per test run (`task`, `repeat_n`, `status`, `seconds`,
#'   `memory_mb`, `oom`); `resources`, the sandbox's limits and its
#'   machine's CPUs and memory; and `suggest`, a list of `memory` (such as
#'   `"2g"`), `workers`, `note` and `slow_tasks` (the tasks whose test run
#'   took longer than the reference `tools.timeout_s`).
#' @seealso [ag_sandbox()], [ag_run()],
#'   `vignette("agent-safety")`, section "The container"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' # The "copy" sandbox times the tests; only "container", the default, also
#' # measures memory and can suggest a size.
#' ag_sandbox_size(task, sandbox = "copy")$runs
ag_sandbox_size <- function(tasks, memory = "8g", cpus = NULL, repeats = 1L,
                            sandbox = "container", timeout = 900, repo = NULL, ...) {
  ag_plain_args()
  if (inherits(tasks, "ag_task")) tasks <- list(tasks)
  if (inherits(tasks, "ag_task_set")) tasks <- ag_task_set_tasks(tasks, repo)
  if (!is.list(tasks) || !length(tasks) || !all(vapply(tasks, inherits, logical(1), "ag_task"))) {
    ag_abort("`tasks` must be an ag_task(), a list of them, or an ag_task_set().",
             "gr_bad_setting")
  }
  if (!is.numeric(repeats) || length(repeats) != 1L || is.na(repeats) || repeats < 1 ||
      repeats != round(repeats)) {
    ag_abort("`repeats` must be a whole number, 1 or more.", "gr_bad_setting")
  }
  if (!is.numeric(timeout) || length(timeout) != 1L || is.na(timeout) || timeout <= 0) {
    ag_abort("`timeout` must be a positive number of seconds.", "gr_bad_setting")
  }
  args <- list(...)
  if (identical(sandbox, "container")) {
    args <- utils::modifyList(args, list(memory = memory, cpus = cpus, measure = TRUE))
  }
  rows <- list()
  resources <- NULL
  # One test run, in a sandbox that goes whatever happens in it.
  measure <- function(task) {
    sb <- do.call(ag_sandbox, c(list(task$repo, ref = task$ref, kind = sandbox), args))
    on.exit(sb$dispose(), add = TRUE)
    resources <<- resources %ag||% sb$resources
    argv <- ag_task_test_argv(task, sb)
    if (is.null(argv)) return(NULL)
    ag_exec_tidy(sb, ag_with_hidden(
      sb, task$hidden, sb$exec(argv, timeout = timeout, parse = "testthat")))
  }
  for (task in tasks) {
    for (k in seq_len(repeats)) {
      res <- measure(task)
      rows[[length(rows) + 1L]] <- data.frame(
        task = task$id, repeat_n = k,
        status = if (is.null(res)) "no_tests" else as.character(res$status),
        seconds = if (is.null(res)) NA_real_ else as.numeric(res$seconds %ag||% NA_real_),
        memory_mb = if (is.null(res$memory_peak)) NA_real_ else round(res$memory_peak / 2^20, 1),
        oom = isTRUE(res$oom), stringsAsFactors = FALSE)
    }
  }
  runs <- do.call(rbind, rows)
  structure(list(runs = runs, resources = resources,
                 suggest = ag_sandbox_size_suggest(runs, resources, memory)),
            class = "ag_sandbox_size")
}

#' The memory limit and the number of runs at once that `runs` suggest.
#' @noRd
ag_sandbox_size_suggest <- function(runs, resources, measured_under) {
  none <- function(note) {
    over <- ag_sandbox_size_slow(runs)
    list(memory = NA_character_, workers = NA_integer_, note = paste0(note, over$note),
         slow_tasks = over$tasks)
  }
  if (any(runs$oom)) {
    return(none(sprintf(paste(
      "%d test run(s) ran out of memory under %s; measure again with a larger `memory`."),
      sum(runs$oom), measured_under)))
  }
  peak <- suppressWarnings(max(runs$memory_mb, na.rm = TRUE))
  if (!is.finite(peak)) {
    return(none("No memory was measured; only the \"container\" sandbox measures it."))
  }
  if (any(runs$status %in% c("error", "timeout", "no_tests"))) {
    return(none("At least one task did not finish its tests. Run it again before sizing the container."))
  }
  mb <- max(1024, ceiling(peak * 1.5 / 512) * 512)
  limit <- if (mb %% 1024 == 0) sprintf("%dg", as.integer(mb / 1024)) else sprintf("%dm", as.integer(mb))
  host_cpus <- resources$host_cpus %ag||% NA_real_
  host_mem <- resources$host_memory %ag||% NA_real_
  per_cpu <- if (is.numeric(resources$cpus) && !is.na(resources$cpus)) resources$cpus else 1
  by_cpu <- if (is.na(host_cpus)) NA_real_ else floor(host_cpus / per_cpu)
  by_mem <- if (is.na(host_mem)) NA_real_ else floor(host_mem * 0.85 / (mb * 2^20))
  workers <- suppressWarnings(min(c(by_cpu, by_mem), na.rm = TRUE))
  # What the machine has too little of for even one run at these limits.
  short <- c(if (by_mem %in% 0) "memory", if (by_cpu %in% 0) "CPUs")
  workers <- if (is.finite(workers)) as.integer(max(1, workers)) else NA_integer_
  slow <- suppressWarnings(max(runs$seconds, na.rm = TRUE))
  note <- sprintf(paste0(
    "Peak %.0f MB, so a limit of %s. %s The slowest test run took %.0f seconds."),
    peak, limit,
    if (is.na(workers)) "The machine's size is not known, so no number of runs at once."
    else if (length(short)) {
      sprintf("The machine (%s CPUs, %.1f GB) does not have the %s for one such run.",
              format(host_cpus), host_mem / 2^30, paste(short, collapse = " and the "))
    } else sprintf("The machine (%s CPUs, %.1f GB) fits %d at once.",
                 format(host_cpus), host_mem / 2^30, workers),
    if (is.finite(slow)) slow else NA_real_)
  over <- ag_sandbox_size_slow(runs)
  list(memory = limit, workers = workers, note = paste0(note, over$note), slow_tasks = over$tasks)
}

#' The tasks whose test run took longer than a run allows its tests under
#' the reference configuration (tools.timeout_s), and a sentence saying so
#' ("" when there is none): in ag_run() such a test run times out, whatever
#' the change.
#' @noRd
ag_sandbox_size_slow <- function(runs) {
  limit <- ag_run_test_timeout()
  s <- suppressWarnings(as.numeric(runs$seconds))
  tasks <- unique(as.character(runs$task[!is.na(s) & s > limit]))
  note <- if (length(tasks)) {
    sprintf(paste0(" %d task(s) took longer than the %s seconds a run allows its tests ",
                   "(tools.timeout_s): %s. Raise tools.timeout_s for the runs, or their ",
                   "test gate times out."),
            length(tasks), format(limit), paste(utils::head(tasks, 5L), collapse = ", "))
  } else ""
  list(tasks = tasks, note = note)
}

#' @export
print.ag_sandbox_size <- function(x, ...) {
  r <- x$runs
  cat(sprintf("<ag_sandbox_size> %d test run(s) of %d task(s)\n", nrow(r), length(unique(r$task))))
  if (!is.null(x$resources$memory)) {
    cat(sprintf("  measured under: memory %s, cpus %s\n", x$resources$memory,
                if (is.na(x$resources$cpus %ag||% NA)) "no limit" else format(x$resources$cpus)))
  }
  cat(sprintf("  peak memory: %s MB; slowest: %s s; out of memory: %d\n",
              if (all(is.na(r$memory_mb))) "?" else format(max(r$memory_mb, na.rm = TRUE)),
              if (all(is.na(r$seconds))) "?" else format(round(max(r$seconds, na.rm = TRUE), 1)),
              sum(r$oom)))
  cat(sprintf("  suggest: memory %s, workers %s\n", x$suggest$memory %ag||% NA,
              x$suggest$workers %ag||% NA))
  cat(sprintf("  %s\n", x$suggest$note))
  invisible(x)
}
