# agent-calibrate.R: re-measure the settings that depend on the model, on
# your model and your tasks, and propose defaults without changing any.
#
# The defaults of the agent profiles come from published results on other
# models; settings such as the tool catalog or the repair rounds moved
# results differently by model. ag_calibrate() first checks that the
# harness and the model work together at all (the pairing check), then runs
# a small grid of settings against the reference configuration and its
# rerun, under one budget, and writes what it found as proposals. Nothing is
# applied: a proposal is a basis for a decision, which stays yours.

#' Calibrate agent settings on your model
#'
#' Runs in three steps, all inside `dir`, all under `max_usd`:
#' \enumerate{
#'   \item **Pairing check.** The base configuration runs the first
#'     `pairing_tasks` tasks once. A run that ends `"error"`, or that a
#'     guard stops for malformed tool calls, means the model and the
#'     harness do not work together (tool-call format, output cap); the
#'     calibration stops there with an error of class `ag_pairing_failed`
#'     and spends nothing more. The failed check is a gate, not a
#'     measurement: its runs are moved to `pairing-failed-<n>` in `dir`, so
#'     the next call with the same `dir` runs the check again, and what
#'     they spent still counts toward `max_usd`, with a run of unknown cost
#'     counted at its cap. When the budget admits
#'     fewer pairing runs than there are pairing tasks, nothing was
#'     checked, and the calibration stops with an error of class
#'     `ag_pairing_not_run`.
#'   \item **Grid.** One arm per row of `grid` (each row's settings applied
#'     to `base`), with `base` itself as the reference and again as its
#'     rerun, on every task and seed, through [hr_experiment()], so an
#'     interrupted calibration resumes. A run is taken to cost at most the
#'     largest `budget.max_usd` of any arm, so an arm that raises that cap
#'     cannot take the calibration past `max_usd`; it also means fewer
#'     runs of the other arms are started. When the budget admits no grid
#'     run at all, the calibration warns (class `ag_calibration_empty`).
#'   \item **Proposals.** [hr_experiment_report()] compares each arm with
#'     the reference. There is one proposal per setting, and an arm is
#'     evidence about a setting only when the arm changes it away from the
#'     base value. A setting is proposed as `"detected: better"` when an
#'     arm that differs from the base in that setting alone was
#'     `"detected: better"` there and its estimate is above the size of the
#'     rerun's difference from the reference. The label allows for every
#'     arm of the grid (see `adjust`), so the chance that a grid of arms no
#'     better than the base yields any proposal stays at the report's
#'     level however many arms it has. An arm detected better whose
#'     estimate is no larger than the rerun's is noise by the report's own
#'     reading: the value is kept, with the label
#'     `"detected: better, but no larger than the rerun's difference: keep"`.
#'     When only an arm that changes several settings
#'     at once was better, each of them is proposed with the label
#'     `"detected: better together with ... (not separable)"` and
#'     `separable = FALSE`: the experiment supports the arm as a whole, not
#'     one setting of it. A setting is not credited when the same arm
#'     without its change was tested and was better too. Otherwise the base
#'     value is kept, and the proposal says whether the arms were shown
#'     equivalent, an arm was detected worse (`"detected: worse: keep"`),
#'     the experiment was too small to tell, the setting was
#'     never varied from the base (`"not varied from the base: keep"`), or
#'     the grid varied it but none of those arms could be compared, as when
#'     the budget ran out before they had a run
#'     (`"not compared (no runs): keep"`). Each proposal has
#'     `basis = "tested"` and the numbers behind it; a kept row names in
#'     `arm` the arm it rests on, and has `NA` there and in the numbers
#'     only when no arm that changes the setting was compared.
#' }
#' The numbers of a proposal are those of one arm, the one with the highest
#' estimate among the arms the row's label speaks of, chosen on the same
#' tasks and seeds that measured it. `selected_from` counts the compared
#' arms that change the setting, whether or not they were detected: above
#' 1, the estimate of a proposed change is therefore optimistic, so confirm
#' it on other tasks or seeds before relying on its size. `lower` and `upper` are the family interval of
#' [hr_experiment_report()] (`lower_family`, `upper_family`), which allows
#' for every arm of the grid and so still holds for the arm picked.
#'
#' A calibration makes at most `pairing_tasks` runs and then (grid arms + 2) x
#' tasks x seeds.
#'
#' A calibration with fewer seeds than `min_runs` can detect nothing: every
#' comparison is `"descriptive only"` and every value is kept. It warns
#' (class `ag_too_few_seeds`) before any run is made.
#' The proposals are written to `proposals.json` in `dir` and returned.
#' No default and no configuration is changed.
#'
#' @param client The client, or a function `(arm, seed)` returning one.
#' @param model The model to ask. An arm whose grid row sets `model.actor`
#'   to another value than `base` has is asked on that model instead; the
#'   pairing check runs on `model` only, so check such a model with a
#'   calibration of its own first, and give `client` as a function when
#'   one client cannot reach both.
#' @param tasks A list of [ag_task()]s, or an [ag_task_set()] (with `repo`
#'   for mined tasks).
#' @param grid A named list of setting values to try, crossed, such as
#'   `list(tools.catalog = "bash_only", repair.rounds = c(1, 5))`, or a data
#'   frame with one row per arm. Names are [hr_config()] settings.
#'   `safety.sandbox` may be in the grid only when `sandbox` is not given:
#'   the argument would hold for every arm, and the arm would test nothing.
#' @param dir The calibration's folder. A folder is for one model, client,
#'   sandbox and set of sandbox arguments: called again with another of
#'   these once it holds runs, `ag_calibrate()` stops with an error of class
#'   `hr_experiment_changed`, since the runs there would pass for the new
#'   setup's. Give each its own folder. A folder whose last runs were made
#'   under another version of harnessr or other session options is refused in
#'   the same way. A folder begun by harnessr 0.8.0 or earlier does not say
#'   what it ran with, and is not checked.
#' @param max_usd The budget for the whole calibration, in US dollars.
#' @param base The configuration calibrated against; [ag_reference_config()]
#'   by default.
#' @param seeds The seeds of the grid runs. Fewer than `min_runs` of them
#'   give estimates only, and no proposal to change anything.
#' @param margin The equivalence margin for [hr_experiment_report()].
#' @param pairing_tasks How many tasks the pairing check runs.
#' @param sandbox The sandbox kind, as in [ag_run()].
#' @param workers Runs at a time, as in [hr_experiment()].
#' @param worker_setup Run once on each worker session, as in
#'   [hr_experiment()]: register the model there with [hr_register_model()]
#'   when `workers` is above 1.
#' @param repo The repository of an [ag_task_set()] mined with
#'   [ag_mine_tasks()].
#' @param min_runs The fewest seeds for intervals, passed to
#'   [hr_experiment_report()]: a whole number, 2 or more. The default is 3,
#'   so that the default `seeds` can detect a difference;
#'   [hr_experiment_report()]'s own default is 5, and no simulation backs
#'   either number. For the stricter reading give `seeds = 1:5` and
#'   `min_runs = 5`.
#' @param adjust How the labels allow for the several arms of the grid,
#'   passed to [hr_experiment_report()]: `"bonferroni"` (the default) or
#'   `"none"`, which reads each arm on its own and proposes more often by
#'   chance as the grid grows.
#' @param tasks_changed What to do when the calibration is run again with
#'   the same `dir` and a task has other content than the one first run
#'   under its id, passed to both [hr_experiment()] calls (the pairing check
#'   and the grid): `"error"` (the default) refuses, `"warning"` goes on
#'   with a warning of class `hr_experiment_task_changed`, which is shown
#'   although the calibration hides the experiments' other warnings, and
#'   `"ignore"` goes on silently. An [ag_task()] is told apart by its
#'   content, not by where its repository sits, so a moved or newly cloned
#'   repository needs none of this.
#' @param sandbox_args A named list of arguments for every run's sandbox,
#'   such as `list(image = "my-image:1", memory = "6g")` for `"container"`
#'   (see [ag_sandbox()] and [ag_sandbox_size()]). The pairing check uses
#'   them too.
#' @return A list of class `ag_calibration` with `pairing` (the pairing
#'   runs), `experiment` (the [hr_experiment()]), `report` (the
#'   [hr_experiment_report()], or `NULL` when the budget left too little to
#'   compare), `proposals` (a data frame: `setting`, `current`, `proposed`,
#'   `change`, `basis`, `label`, `estimate`, `lower`, `upper`, `arm`,
#'   `n_tasks`, `seeds` (the seeds the report compared, which are fewer
#'   than those asked for when the budget ended inside a seed),
#'   `separable`: `TRUE` when a proposed change
#'   rests on an arm that changes that setting alone, `FALSE` when it rests
#'   on an arm that changes other settings too, `NA` when the value is
#'   kept, and `selected_from`: how many compared arms change this setting,
#'   `NA` when none was compared) and
#'   `spent_usd`, what `max_usd` was charged: every run, those of failed
#'   pairing checks and of interrupted calls among them, with a run of
#'   unknown cost at its cap.
#' @seealso [hr_experiment()], [hr_experiment_report()],
#'   [ag_reference_config()],
#'   `vignette("experiments")`, section "Calibration"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' \donttest{
#' # Slow: about ten seconds, since it makes four runs, each with its tests:
#' # one pairing run, then the base, its rerun and one grid arm.
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' cal <- ag_calibrate(scripted_model(5), "mock-model", list(task),
#'                     grid = list(budget.max_steps = 10), dir = tempfile("calibration-"),
#'                     max_usd = 5, seeds = 1, pairing_tasks = 1, sandbox = "copy")
#' # One seed can propose nothing, and the label says so.
#' cal$proposals[, c("setting", "current", "proposed", "label")]
#' }
ag_calibrate <- function(client, model, tasks, grid, dir, max_usd, base = NULL, seeds = 1:3,
                         margin = 0.10, pairing_tasks = 2L, sandbox = NULL, workers = 1L,
                         repo = NULL, worker_setup = NULL, min_runs = 3L,
                         adjust = c("bonferroni", "none"),
                         tasks_changed = c("error", "warning", "ignore"),
                         sandbox_args = list()) {
  ag_plain_args()
  if (missing(max_usd) || !is.numeric(max_usd) || length(max_usd) != 1L || is.na(max_usd) ||
      max_usd <= 0) {
    ag_abort("`max_usd` must be one positive number: calibration calls the model.",
             "gr_bad_setting")
  }
  if (!is.numeric(min_runs) || length(min_runs) != 1L || !is.finite(min_runs) ||
      min_runs < 2 || min_runs != round(min_runs) || min_runs > .Machine$integer.max) {
    ag_abort("`min_runs` must be one whole number, 2 or more.", "gr_bad_setting")
  }
  min_runs <- as.integer(min_runs)
  if (!is.character(adjust) || !length(adjust) || anyNA(adjust) ||
      !adjust[1L] %in% c("bonferroni", "none")) {
    ag_abort("`adjust` must be \"bonferroni\" or \"none\".", "gr_bad_setting")
  }
  adjust <- adjust[1L]
  if (!is.character(tasks_changed) || !length(tasks_changed) || anyNA(tasks_changed) ||
      !tasks_changed[1L] %in% c("error", "warning", "ignore")) {
    ag_abort("`tasks_changed` must be \"error\", \"warning\" or \"ignore\".",
             "gr_bad_setting")
  }
  tasks_changed <- tasks_changed[1L]
  # Only the sandbox's own arguments: a name of ag_run() here would set a
  # run's argument, such as `allow_uncapped`, by a side door.
  if (!is.list(sandbox_args) || is.data.frame(sandbox_args) ||
      (length(sandbox_args) && (is.null(names(sandbox_args)) ||
                                !all(nzchar(names(sandbox_args))) ||
                                anyDuplicated(names(sandbox_args)))) ||
      any(names(sandbox_args) %in% setdiff(names(formals(ag_run)), "..."))) {
    ag_abort(paste0("`sandbox_args` must be a named list of sandbox arguments, such as ",
                    "`image`, `memory` or `cpus`, and no argument of ag_run()."),
             "gr_bad_setting")
  }
  base <- base %ag||% ag_reference_config()
  if (!inherits(base, "hr_config")) ag_abort("`base` must come from hr_config().", "gr_bad_setting")
  if (inherits(tasks, "ag_task_set")) tasks <- ag_task_set_tasks(tasks, repo)
  if (!is.list(tasks) || !length(tasks) || !all(vapply(tasks, inherits, logical(1), "ag_task"))) {
    ag_abort("`tasks` must be a list of ag_task()s or an ag_task_set().", "gr_bad_setting")
  }
  if (is.null(names(tasks))) names(tasks) <- vapply(tasks, function(t) t$id, character(1))
  rows <- ag_calibrate_grid(grid)
  if (!is.null(sandbox) && "safety.sandbox" %in% names(rows)) {
    ag_abort(paste0("`grid` sets safety.sandbox and `sandbox` is given: the argument holds ",
                    "for every arm, so those arms would test nothing. Leave `sandbox` out, ",
                    "or take safety.sandbox out of the grid."), "gr_bad_setting")
  }
  arms <- list(reference = base, reference_rerun = base)
  settings <- list()
  for (i in seq_len(nrow(rows))) {
    vals <- lapply(rows[i, , drop = FALSE], function(v) if (is.list(v)) v[[1]] else v)
    nm <- ag_calibrate_arm_name(vals)
    cfg <- tryCatch(ag_calibrate_config(base, vals),
                    error = function(e) ag_abort(sprintf("Grid row %d is not a valid configuration: %s",
                                                         i, conditionMessage(e)), "gr_bad_setting"))
    # A registered profile's settings are among the overrides; its name is
    # part of the hash, so an arm equal to the base is told as one.
    cfg$applied_profile <- base$applied_profile
    # Two values can clean up to one name ("a/b" and "a:b"): the later arm
    # is told apart by its configuration's hash.
    if (!is.null(arms[[nm]]) && !identical(hr_config_hash(arms[[nm]]), hr_config_hash(cfg))) {
      nm <- ag_calibrate_short(paste0(nm, "-", substr(hr_config_hash(cfg), 1L, 8L)))
    }
    arms[[nm]] <- cfg
    settings[[nm]] <- vals
  }
  # A grid row equal to the base (or to an earlier row) would only rerun it:
  # it is dropped, with a warning, so no setting is reported that was not
  # tested.
  h <- vapply(arms, hr_config_hash, character(1))
  same <- setdiff(names(arms)[duplicated(h)], "reference_rerun")
  if (length(same)) {
    warning(sprintf("Grid row(s) %s equal the base or an earlier row and are dropped.",
                    paste(same, collapse = ", ")), call. = FALSE)
    arms <- arms[setdiff(names(arms), same)]
    settings <- settings[setdiff(names(settings), same)]
  }
  # Said before anything is spent: below `min_runs` seeds the report gives
  # no interval, so no arm can be detected and no change proposed.
  n_seeds <- length(unique(seeds))
  if (n_seeds < min_runs) {
    warning(structure(
      class = c("ag_too_few_seeds", "gr_warning", "warning", "condition"),
      list(message = sprintf(paste0(
        "%d seed(s) are fewer than `min_runs` = %d: every comparison will be descriptive ",
        "only, so this calibration can estimate but cannot propose a change. Give %d ",
        "seeds or more, or lower `min_runs`."), n_seeds, min_runs, min_runs),
        call = sys.call())))
  }
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  # What one run may cost at most: its configuration's own cap. The grid
  # takes the largest cap of its arms, since hr_experiment() has one figure
  # for all of them; NULL when an arm has the cap off.
  run_cap <- function(cfg) {
    v <- cfg$values[["budget.max_usd"]]
    if (is.numeric(v) && length(v) == 1L && is.finite(v)) v else NA_real_
  }
  run_usd <- if (is.na(run_cap(base))) NULL else run_cap(base)
  caps <- vapply(arms, run_cap, numeric(1))
  grid_usd <- if (anyNA(caps)) NULL else max(caps)
  # The `model` argument of a run comes before its configuration's
  # model.actor, so an arm that sets model.actor away from the base is run
  # without the argument: on its own model.
  base_model <- base$values[["model.actor"]]
  on_model <- ag_runner_build(client, model, sandbox, sandbox_args, check = FALSE)
  on_arm <- ag_runner_build(client, NULL, sandbox, sandbox_args, check = FALSE)
  # Before the pairing check spends anything: the grid's arms, on the commits
  # its runs start from. Each hr_experiment() below checks its own.
  ag_notes_check_tasks(arms, ag_pin_tasks(tasks, file.path(dir, "grid"), keep = FALSE))
  runner <- function(arm, task, seed, run_dir) {
    own <- if (inherits(arm, "hr_config")) arm$values[["model.actor"]] else NULL
    if (!is.null(own) && !identical(own, base_model)) {
      on_arm(arm, task, seed, run_dir)
    } else {
      on_model(arm, task, seed, run_dir)
    }
  }
  # What hr_experiment() compares when the folder is used again: without it
  # another model would be given the first one's results.
  attr(runner, "details") <- attr(on_model, "details", exact = TRUE)
  attr(runner, "check_tasks") <- ag_notes_check_tasks
  attr(runner, "start_tasks") <- ag_pin_tasks

  # 1. Pairing: the base configuration on a few tasks, once. Checks that
  # failed in earlier calls were set aside; what they spent still counts.
  spent_failed <- ag_pairing_failed_spend(dir, run_usd)
  if (spent_failed >= max_usd) {
    ag_abort(sprintf(paste0("Earlier pairing checks that failed in %s spent %s US dollars, ",
                            "which leaves nothing of `max_usd` = %s. Raise `max_usd`."),
                     dir, ag_usd_text(round(spent_failed, 4)), ag_usd_text(max_usd)),
             "ag_pairing_not_run")
  }
  pt <- tasks[seq_len(as.integer(min(pairing_tasks, length(tasks))))]
  pairing <- ag_calibrate_quiet(hr_experiment(list(pairing = base), pt, runner,
                                              file.path(dir, "pairing"), seeds = 1L,
                                              max_usd = max_usd - spent_failed,
                                              run_usd = run_usd,
                                              tasks_changed = tasks_changed))
  bad <- pairing$status %in% "error" |
    (pairing$status %in% "guard" & grepl("malformed|bad", pairing$stop_reason %ag||% ""))
  if (any(bad)) {
    said <- ag_pairing_tests(pairing$run_dir[bad][1])
    # A gate, not a measurement: kept as it stands, hr_experiment() would
    # read the failed runs back on the next call and never ask again.
    kept <- ag_pairing_set_aside(dir)
    ag_abort(sprintf(paste0("The pairing check failed: %d of %d run(s) ended in an error or ",
                            "malformed tool calls (first: %s, %s).%s Fix the client, model or ",
                            "output cap before calibrating; see the runs in %s. %s"),
                     sum(bad), nrow(pairing), pairing$task[bad][1],
                     pairing$stop_reason[bad][1] %ag||% pairing$status[bad][1],
                     said, kept$path,
                     if (kept$moved) "The next call with this `dir` runs the check again."
                     else "Delete that folder to run the check again."),
             "ag_pairing_failed")
  }
  # A check that ran on fewer tasks than asked checked nothing it can vouch
  # for: zero rows have no failure among them.
  not_run <- setdiff(names(pt), pairing$task)
  if (length(not_run)) {
    ag_abort(sprintf(paste0("The pairing check could not run: the budget admitted %d of %d ",
                            "run(s). `max_usd` = %s%s leaves too little for a run%s. Raise ",
                            "`max_usd`, or lower budget.max_usd in `base`."),
                     length(pt) - length(not_run), length(pt), ag_usd_text(max_usd),
                     if (spent_failed > 0) sprintf(" (less %s spent by failed checks)",
                                                   ag_usd_text(round(spent_failed, 4))) else "",
                     if (is.null(run_usd)) "" else
                       sprintf(", which may cost up to %s (budget.max_usd)", ag_usd_text(run_usd))),
             "ag_pairing_not_run")
  }
  # What the experiment's budget counted: interrupted runs too, and a run of
  # unknown cost at its cap.
  spent_pairing <- spent_failed + attr(pairing, "spent_usd", exact = TRUE)

  # 2. The grid, under what the budget has left.
  left <- max_usd - spent_pairing
  ex <- ag_calibrate_quiet(hr_experiment(arms, tasks, runner, file.path(dir, "grid"),
                                         seeds = seeds, max_usd = max(left, 1e-9),
                                         run_usd = grid_usd, workers = workers,
                                         worker_setup = worker_setup,
                                         reruns = "reference_rerun",
                                         tasks_changed = tasks_changed))
  spent <- spent_pairing + attr(ex, "spent_usd", exact = TRUE)
  if (!nrow(ex)) {
    warning(structure(
      class = c("ag_calibration_empty", "gr_warning", "warning", "condition"),
      list(message = sprintf(paste0(
        "The budget admitted no grid run: %s US dollars were left of `max_usd` = %s%s. ",
        "There are no proposals. Raise `max_usd`, or lower budget.max_usd."),
        ag_usd_text(round(max(left, 0), 4)), ag_usd_text(max_usd),
        if (is.null(grid_usd)) "" else
          sprintf(" and a run may cost up to %s (the largest budget.max_usd of the arms)",
                  ag_usd_text(grid_usd))),
        call = sys.call())))
  }

  # 3. Proposals.
  report <- tryCatch(suppressWarnings(hr_experiment_report(ex, "reference",
                                                           rerun = "reference_rerun",
                                                           margin = margin,
                                                           min_runs = min_runs,
                                                           adjust = adjust)),
                     error = function(e) NULL)
  props <- ag_calibrate_proposals(report, settings, base, ex, seeds, arms = arms,
                                  current = list(model.actor = model))
  out <- structure(list(pairing = pairing, experiment = ex, report = report, proposals = props,
                        spent_usd = spent, dir = dir), class = "ag_calibration")
  jsonlite::write_json(ag_marked(list(made = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"), model = model,
                                      base_hash = hr_config_hash(base), spent_usd = spent,
                                      applied = FALSE, proposals = props)),
                       file.path(dir, "proposals.json"), auto_unbox = TRUE, pretty = TRUE,
                       digits = NA, na = "null")
  out
}

#' What the pairing checks that failed in earlier calls spent: the runs in
#' the `pairing-failed-<n>` folders of `dir`, and the attempts that were
#' interrupted there (`interrupted.jsonl`). They are counted at
#' no less than hr_experiment() counted them: a run of unknown cost at the
#' largest of `run_usd` and those the folder records.
#' @noRd
ag_pairing_failed_spend <- function(dir, run_usd = NULL) {
  old <- ag_list_files(dir, pattern = "^pairing-failed-[0-9]+$", full.names = TRUE)
  number <- function(x) {
    x <- suppressWarnings(as.numeric(unlist(x)))
    if (length(x) == 1L && is.finite(x) && x >= 0) x else NA_real_
  }
  sum(vapply(old, function(d) {
    r <- tryCatch(suppressWarnings(hr_experiment_read(d)), error = function(e) NULL)
    f <- file.path(d, "interrupted.jsonl")
    lines <- if (file.exists(f)) readLines(f, warn = FALSE, encoding = "UTF-8")
    cut <- lapply(lines[nzchar(lines)], function(ln) {
      x <- tryCatch(jsonlite::parse_json(ln, simplifyVector = FALSE), error = function(e) NULL)
      if (is.list(x) && !is.null(x[["arm"]])) number(x[["spent_usd"]])
    })
    usd <- c(vapply(r[["spent_usd"]], number, numeric(1)), unlist(cut))
    budget <- attr(r, "manifest", exact = TRUE)[["budget"]]
    most <- c(number(run_usd), number(budget[["run_usd"]]), number(budget[["run_usd_held"]]))
    usd[is.na(usd)] <- if (all(is.na(most))) 0 else max(most, na.rm = TRUE)
    sum(usd)
  }, numeric(1)))
}

#' Move the pairing folder of a failed check to the next free
#' `pairing-failed-<n>`, so its runs stay to be read and the next call asks
#' again. Returns where the runs are now and whether they were moved.
#' @noRd
ag_pairing_set_aside <- function(dir) {
  from <- file.path(dir, "pairing")
  n <- 1L
  while (file.exists(file.path(dir, sprintf("pairing-failed-%d", n)))) n <- n + 1L
  to <- file.path(dir, sprintf("pairing-failed-%d", n))
  moved <- isTRUE(suppressWarnings(file.rename(from, to)))
  list(path = if (moved) to else from, moved = moved)
}

#' Run an experiment of the calibration without its warnings, except the one
#' that says a task changed: with `tasks_changed = "warning"` the person
#' asked to be told, and hidden it would be the same as "ignore". A refusal
#' of a changed setup does not advise `changed`, which ag_calibrate() lacks.
#' @noRd
ag_calibrate_quiet <- function(expr) {
  tryCatch(withCallingHandlers(expr, warning = function(w) {
    if (!inherits(w, "hr_experiment_task_changed")) invokeRestart("muffleWarning")
  }), hr_experiment_changed = function(e) {
    e$message <- sub(", or go on with `changed = \"allow\"`", "", conditionMessage(e), fixed = TRUE)
    stop(e)
  })
}

#' @rdname ag_calibrate
#' @param x An `ag_calibration`.
#' @param ... Ignored.
#' @export
print.ag_calibration <- function(x, ...) {
  cat(sprintf("<ag_calibration> %d arm(s), %s US dollars spent, in %s\n",
              length(unique(x$experiment$arm)), ag_usd_text(round(x$spent_usd, 4)), x$dir))
  p <- x$proposals
  if (!nrow(p)) {
    cat("  No proposals: the budget left too little to compare.\n")
  } else {
    for (i in seq_len(nrow(p))) {
      cat(sprintf("  %-28s %s -> %s  (%s)\n", p$setting[i], ag_plain_digits(p$current[i]),
                  if (p$change[i]) ag_plain_digits(p$proposed[i]) else "keep", p$label[i]))
    }
  }
  if (any(p$change & !is.na(p$selected_from) & p$selected_from > 1L)) {
    cat("  A proposed arm picked from several compared arms has an optimistic estimate:\n",
        "  confirm it on other tasks or seeds.\n", sep = "")
  }
  cat("  Nothing was changed; see proposals.json.\n")
  invisible(x)
}

#' The grid as a data frame, one row per arm.
#' @noRd
ag_calibrate_grid <- function(grid) {
  if (is.data.frame(grid)) {
    rows <- grid
  } else if (is.list(grid) && length(grid) && !is.null(names(grid)) && all(nzchar(names(grid)))) {
    rows <- expand.grid(grid, stringsAsFactors = FALSE, KEEP.OUT.ATTRS = FALSE)
  } else {
    ag_abort("`grid` must be a named list of setting values or a data frame.", "gr_bad_setting")
  }
  if (!nrow(rows)) ag_abort("`grid` has no rows.", "gr_bad_setting")
  # Given twice, only one of the two would be tried.
  if (anyDuplicated(names(rows))) {
    ag_abort(sprintf("`grid` names %s more than once.",
                     paste(unique(names(rows)[duplicated(names(rows))]), collapse = ", ")),
             "gr_bad_setting")
  }
  # expand.grid() and older data frames hold text as factors.
  rows[] <- lapply(rows, function(v) if (is.factor(v)) as.character(v) else v)
  rows
}

#' An arm's name from its settings, usable as a folder name:
#' "repair.rounds-1__tools.catalog-bash_only". The same in every session, so
#' a folder's arms are found again whatever its number options are. The hash
#' in a name that was cut is of the settings as they were written.
#' @noRd
ag_calibrate_arm_name <- function(vals) {
  one <- ag_plain_numbers(vapply(vals, function(v) paste(v, collapse = "."), character(1)))
  nm <- paste(sprintf("%s-%s", names(vals), one), collapse = "__")
  ag_calibrate_short(gsub("[^A-Za-z0-9_.-]", "_", nm), nm)
}

#' A name longer than a file system takes (255 bytes), cut and told apart by a
#' hash of `text`. A shorter one is left as it is, so its folder still matches.
#' @noRd
ag_calibrate_short <- function(nm, text = nm) {
  if (nchar(nm, "bytes") <= 255L) return(nm)
  paste0(substr(nm, 1L, 100L), "--", substr(hr_hash(text), 1L, 16L))
}

#' The settings a configuration sets away from its profile, so a grid row
#' can be added on top of them.
#' @noRd
ag_config_overrides <- function(cfg) {
  prof <- hr_config(cfg$profile)
  d <- hr_config_diff(prof, cfg)
  # The difference also lists what is no setting, such as the profile applied.
  set <- intersect(d$setting, names(cfg$values))
  stats::setNames(lapply(set, function(s) cfg$values[[s]]), set)
}

#' An arm's configuration: the base with each setting of `vals` in place of
#' the base's. A map, such as controller.rules, is replaced whole:
#' utils::modifyList() joined it to the base's, an arm nobody asked for.
#' @noRd
ag_calibrate_config <- function(base, vals) {
  own <- ag_config_overrides(base)
  own[names(vals)] <- vals
  do.call(hr_config, c(list(base$profile), own))
}

#' One proposal per setting of the grid, each resting only on arms in which
#' that setting differs from the base.
#'
#' An arm is evidence about a setting only when the arm changes it. A
#' setting is "detected: better" when an arm that differs from the base in
#' that setting alone was detected better and its estimate is above the
#' size of the rerun's difference from the reference (the report reads a
#' difference no larger than the rerun's as noise). The numbers of a row
#' are the family interval of the report when it has one, which holds for
#' an arm picked by its estimate; `selected_from` counts every compared arm
#' that changes the setting, detected or not, since the pick was made among
#' all of them. A kept row names an arm its label speaks of. An arm that changes several
#' settings at once and was detected better supports each of them only
#' jointly (`separable = FALSE`), and not at all when the same arm without
#' this setting's change was tested and detected better too: the gain is
#' then explained without it.
#'
#' A setting the grid never moves from the base is "not varied from the
#' base"; one the grid moves only in arms the report has no comparison for
#' is "not compared (no runs)". Neither is a tested result, and the two are
#' not the same statement.
#'
#' `arms` holds the configurations by arm name; without it the values are
#' those of `settings`, compared as given. `current` holds values to show as
#' current in place of the base's, by setting: the reference ran on the
#' `model` argument, whatever model.actor the base has. `seeds` is no longer
#' read: the row states the seeds the report compared.
#' @noRd
ag_calibrate_proposals <- function(report, settings, base, ex, seeds, arms = NULL,
                                   current = list()) {
  empty <- data.frame(setting = character(0), current = character(0), proposed = character(0),
                      change = logical(0), basis = character(0), label = character(0),
                      estimate = numeric(0), lower = numeric(0), upper = numeric(0),
                      arm = character(0), n_tasks = integer(0), seeds = integer(0),
                      separable = logical(0), selected_from = integer(0),
                      stringsAsFactors = FALSE)
  if (is.null(report)) return(empty)
  cmp <- report$comparisons
  cmp <- cmp[cmp$arm %in% names(settings), , drop = FALSE]
  # The interval the labels were read from, which allows for every arm.
  if (!is.null(cmp$lower_family) && !is.null(cmp$upper_family)) {
    cmp$lower <- cmp$lower_family
    cmp$upper <- cmp$upper_family
  }
  # The size of the rerun's difference from the reference: what the same
  # configuration run twice shows on these tasks. 0 when there is none.
  noise <- suppressWarnings(abs(as.numeric(report$rerun$estimate %ag||% 0)[1L]))
  if (is.na(noise)) noise <- 0
  # Seven digits, R's default: under options(digits = 3) 0.55125 read "0.551".
  # A map is shown with its names: two can hold the same values under others.
  show <- function(v) {
    if (!length(v)) return("(none)")
    text <- ag_plain_numbers(format(v, digits = 7L))
    if (is.list(v) && !is.null(names(v))) return(paste0(names(v), "=", text, collapse = ", "))
    paste(text, collapse = "+")
  }
  names_all <- unique(unlist(lapply(settings, names)))
  # No arm left to speak of (every grid row equalled the base): no proposals.
  if (!length(names_all)) return(empty)
  # The value an arm has for a setting: the configuration's own (normalised)
  # value, so 5 and 5L are one value; a setting an arm does not name is at
  # the base value.
  val <- function(a, s) {
    if (!is.null(arms[[a]])) return(arms[[a]]$values[[s]])
    if (s %in% names(settings[[a]])) settings[[a]][[s]] else base$values[[s]]
  }
  # 5 and 5L are the same. A map is the same when each name has the same value,
  # in any order: all.equal() without attributes does not look at the names.
  same <- function(x, y) {
    if (is.list(x) || is.list(y)) {
      x <- as.list(x)
      y <- as.list(y)
      if (length(x) != length(y) || !setequal(names(x), names(y))) return(FALSE)
      at <- names(x) %ag||% seq_along(x)
      return(all(vapply(at, function(k) same(x[[k]], y[[k]]), logical(1))))
    }
    identical(x, y) || isTRUE(all.equal(x, y, check.attributes = FALSE))
  }
  differs <- lapply(stats::setNames(names(settings), names(settings)), function(a) {
    names_all[!vapply(names_all, function(s) same(val(a, s), base$values[[s]]), logical(1))]
  })
  said_better <- function(a) any(cmp$label[cmp$arm == a] %in% "detected: better")
  is_better <- function(a) {
    k <- which(cmp$arm == a)
    any(cmp$label[k] %in% "detected: better" & !is.na(cmp$estimate[k]) &
          cmp$estimate[k] > noise)
  }
  # The arm equal to `a` except that setting `s` is back at the base value,
  # or NULL when the grid has none.
  without <- function(a, s) {
    for (b in setdiff(names(settings), a)) {
      if (s %in% differs[[b]]) next
      if (all(vapply(setdiff(names_all, s), function(t) same(val(a, t), val(b, t)),
                     logical(1)))) return(b)
    }
    NULL
  }
  # The arm a row rests on: the highest estimate, or, when no arm has an
  # estimate (descriptive only), the first of them, so the row still names
  # the arm that was the evidence.
  best <- function(a) {
    c2 <- cmp[cmp$arm %in% a, , drop = FALSE]
    if (!nrow(c2)) return(c2)
    if (all(is.na(c2$estimate))) return(c2[1L, , drop = FALSE])
    c2[which.max(c2$estimate), , drop = FALSE]
  }
  # The seeds the estimates rest on: those the report compared, which are
  # fewer than the seeds asked for when the budget ended inside a seed.
  compared <- suppressWarnings(as.integer(report$report$runs %ag||% NA)[1L])
  # The value shown as current: what the reference ran with.
  cur <- function(s) show(current[[s]] %ag||% base$values[[s]])
  row <- function(s, proposed, change, label, pick, separable, selected_from) {
    one <- function(x) if (length(x)) x[[1]] else NA_real_
    data.frame(setting = s, current = cur(s), proposed = proposed,
               change = change, basis = "tested", label = label,
               estimate = one(pick$estimate), lower = one(pick$lower), upper = one(pick$upper),
               arm = if (nrow(pick)) pick$arm[[1]] else NA_character_,
               n_tasks = as.integer(report$report$n_items), seeds = compared,
               separable = separable,
               selected_from = as.integer(selected_from),
               stringsAsFactors = FALSE)
  }
  rows <- lapply(names_all, function(s) {
    in_grid <- names(settings)[vapply(differs, function(d) s %in% d, logical(1))]
    varied <- in_grid[in_grid %in% cmp$arm]
    if (!length(varied)) {
      # Two different facts: the grid never moved the setting, or it did and
      # none of those arms has a comparison (no runs before the budget ended).
      return(row(s, cur(s), FALSE,
                 if (length(in_grid)) "not compared (no runs): keep" else
                   "not varied from the base: keep",
                 cmp[0, , drop = FALSE], NA, NA_integer_))
    }
    alone <- varied[vapply(differs[varied], length, integer(1)) == 1L]
    joint <- setdiff(varied, alone)
    good <- alone[vapply(alone, is_better, logical(1))]
    if (length(good)) {
      pick <- best(good)
      return(row(s, show(val(pick$arm, s)), TRUE, "detected: better", pick, TRUE,
                 length(varied)))
    }
    jgood <- joint[vapply(joint, is_better, logical(1))]
    explained <- vapply(jgood, function(a) {
      b <- without(a, s)
      !is.null(b) && is_better(b)
    }, logical(1))
    if (any(!explained)) {
      pick <- best(jgood[!explained])
      others <- setdiff(differs[[pick$arm]], s)
      return(row(s, show(val(pick$arm, s)), TRUE,
                 sprintf("detected: better together with %s (not separable)",
                         paste(others, collapse = ", ")), pick, FALSE, length(varied)))
    }
    # Kept. The evidence is the arms that change this setting alone when the
    # grid has any, else every arm that changes it.
    ev <- if (length(alone)) alone else varied
    c2 <- cmp[cmp$arm %in% ev, , drop = FALSE]
    explained_only <- !length(alone) && length(jgood)
    # The arms the report called better (none of them beat the rerun's
    # difference, or the row would not be here).
    sb <- ev[vapply(ev, said_better, logical(1))]
    # The row names an arm its label speaks of: a label about arms that were
    # detected rests on one of those, not on an undetected arm that happens
    # to have a higher estimate.
    # The arms the report called worse. A row about them rests on the one
    # nearest the base, so its interval speaks for the others too.
    sw <- ev[vapply(ev, function(a) any(cmp$label[cmp$arm == a] %in% "detected: worse"),
                    logical(1))]
    pick <- best(if (explained_only) jgood else if (length(sb)) sb else
      if (length(sw) == length(ev)) sw else ev)
    label <- if (explained_only) {
      "better only in arms that are also better without this change: keep"
    } else if (length(sb)) {
      "detected: better, but no larger than the rerun's difference: keep"
    } else if (length(sw) == length(ev)) {
      "detected: worse: keep"
    } else if (length(sw)) {
      sprintf("detected: worse in %d of %d arm(s): keep", length(sw), length(ev))
    } else if (all(c2$label %in% "equivalent within margin")) {
      "equivalent: keep"
    } else if (all(c2$label %in% "descriptive only")) {
      "too few seeds to tell: keep"
    } else {
      "no difference detected: keep"
    }
    row(s, if (nrow(pick)) show(val(pick$arm, s)) else cur(s), FALSE, label,
        pick, NA, length(varied))
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

#' What the tests of a failed pairing run said, for its error: the verdict
#' and detail of each test round, or "" when the run has none. A run that
#' fails because its tests never pass on this machine reads as a client
#' fault otherwise.
#' @noRd
ag_pairing_tests <- function(run_dir) {
  f <- file.path(run_dir %ag||% "", "result.json")
  if (!length(f) || !nzchar(run_dir %ag||% "") || !file.exists(f)) return("")
  r <- tryCatch(jsonlite::fromJSON(f, simplifyVector = FALSE), error = function(e) NULL)
  rounds <- r$rounds
  if (!length(rounds)) return("")
  said <- vapply(rounds, function(x) {
    sprintf("round %s %s: %s", x$round %ag||% "?", x$verdict %ag||% "?",
            substr(gsub("\\s+", " ", x$detail %ag||% ""), 1, 300))
  }, character(1))
  paste0(" Its tests: ", paste(said, collapse = "; "), ".")
}
