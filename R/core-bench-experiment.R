# core-bench-experiment.R: arms x tasks x seeds, one finished run per line.
#
# hr_benchmark() runs every arm on every item in one process and saves at the
# end. A coding-agent run is minutes long, makes its own folder and can be
# interrupted, so an experiment of a few hundred of them needs three things
# hr_benchmark() does not give: each finished run written down at once, a
# restart that skips what is written, and a budget for the whole experiment
# that keeps the arms level. hr_experiment() is that driver. It knows nothing
# of agents: a `runner` function does one run, and the agent layer supplies
# one (ag_experiment_runner()). hr_experiment_bench() turns the lines into the
# table hr_report() reads.

#' Run an experiment: arms x tasks x seeds, resumable
#'
#' Runs every arm on every task once per seed, through `runner`, and writes
#' each finished run as one line of `results.jsonl` in `dir`. Run it again
#' with the same `dir` and it skips the runs already written, so an
#' interrupted experiment picks up where it stopped and no run is recorded
#' twice.
#'
#' **Order.** Runs go seed by seed, task by task, and within a task arm by
#' arm, so at any moment every arm has had the same tasks, give or take one.
#' A budget that runs out therefore stops all arms at the same place, and
#' [hr_experiment_bench()] keeps only the task and seed pairs every arm
#' finished: the arms are compared on the same work.
#'
#' **Budget.** `max_usd` caps the whole experiment, runs already written
#' included. A run starts only while the spend so far plus `run_usd` (the
#' most one run may cost, such as the per-run cap of its configuration)
#' stays within `max_usd`; without `run_usd` a run starts while anything is
#' left. When the budget stops the experiment, the result says so and
#' lists the runs not started. The runs themselves are held to their own
#' caps by the runner.
#'
#' **A run that does not say what it cost.** A run whose `spent_usd` is `NA`
#' or negative (an unpriced model, say), or more than one value, has an
#' unknown cost. It is written
#' with `spent_usd` `NA`, and the budget counts it as `run_usd`, the most it
#' can have cost. With `max_usd` set and no `run_usd` there is no such bound,
#' so the experiment stops there, as it does when the budget runs out, and
#' starts no run until `run_usd` is given. Without `max_usd` it counts as 0.
#' Each case warns (class `hr_experiment_unknown_spend`), the `spend_unknown`
#' attribute counts such runs, and a restart counts the runs already written
#' by the same rule. Each counts as the `run_usd` of the call that made it,
#' which `experiment.json` keeps, so a lower or higher `run_usd` on a restart
#' holds for the new runs alone. A run made without a `run_usd` counts as the
#' first one given later, or as the largest given before when that is more.
#' In a folder an earlier version of harnessr wrote, the runs already there
#' count as the largest `run_usd` it recorded or is given at the restart. An
#' interrupted run follows the same rule; one that does not say its `run_usd`
#' counts as the largest the folder was ever given. A run that returns no
#' `spent_usd` at all is taken to have cost nothing.
#'
#' **Workers.** With `workers` above 1, runs go to that many worker R
#' sessions at a time, and this process writes each finished batch. A batch
#' holds as many runs, up to `workers`, as fit the budget at `run_usd` each.
#' When not even one fits, the experiment stops. Without `run_usd`, a budgeted
#' experiment runs one at a time. A run that goes alone goes to a worker too. On a laptop use
#' 2; more than 4 is refused.
#'
#' The workers are new R sessions (a socket cluster), not forks of this
#' one: on macOS a forked R process that makes an HTTPS request aborts, so
#' forked runs could not reach a model there. Each worker loads the
#' installed harnessr, and `runner` and everything it refers to are sent to
#' it, and it looks for packages where this session does (`.libPaths()`);
#' what this session set up some other way (a model registered with
#' [hr_register_model()], most [hr_options()]) is not. Give `worker_setup`, a
#' function with no arguments, to set that up: it runs once on each worker
#' before its first run. A worker that dies has its runs recorded as
#' errors and is replaced.
#'
#' The functions and values of your workspace that `runner`, the arms, the
#' tasks and `worker_setup` name are sent too, with those their own code
#' names, and the attached packages they use are attached there. They are
#' found by name, so an object of the workspace that shares its name with a
#' variable of theirs goes along. They are in place before `worker_setup`,
#' which may put something else there. A helper that is only named in text, as
#' in `get("helper")`, is not found: define it in `worker_setup`.
#'
#' Two kinds of [hr_options()] do reach the workers. When `offline_only` is
#' on in this session, it is on in each worker, during `worker_setup` and
#' after it, so the setup cannot turn it off. A spending limit stricter here
#' than its default is set before `worker_setup` runs: a lower
#' `max_cost_usd` or `max_calls`, any `max_tokens_total`,
#' `max_output_tokens` or `allowed_models`, and `allow_unpriced = FALSE`.
#' `worker_setup` may still set another limit on purpose. A limit raised or
#' removed here is not sent, so a worker keeps the default; raise it in
#' `worker_setup`.
#'
#' **What a run records.** `runner(arm, task, seed, run_dir)` does one run
#' in its own empty folder `run_dir` and returns a list. `correct` (`TRUE`,
#' `FALSE`, or `NA` when the task cannot be scored) is required, and a
#' `correct` that is none of these (several values, or a string such as
#' `"pass"`) records the run as an error; numbers and
#' strings among `status`, `stop_reason`, `spent_usd`, `steps`, `calls`,
#' `tokens_in`, `tokens_out`, `tokens_cached`, `tokens_reasoning`,
#' `rounds`, `denials`, `patch_lines`, `compactions`, `refusals` and
#' `cap_hit` are kept, and so is any other single value whose name is not
#' one of the fields each line holds. A time difference is kept in seconds, and
#' a value of a class of your own without its class. A field given twice with
#' different values records the run as an error, at the largest `spent_usd`
#' given. `seconds` is one of those: it is the
#' time the call of `runner` took by the clock, whatever the runner returns
#' under that name. Return a time of your own under another name, such as
#' `model_seconds`. A runner that raises an error records the run as
#' `status = "error"`, `correct = FALSE`, with the message. Each line also
#' holds the arm, its hash, the task, its cluster, the seed, the run folder
#' and the times, and the task's tags when it has any.
#'
#' **A run that ended in an error is finished.** Like a run a cap stopped, it
#' is written to `results.jsonl` and kept, and calling the experiment again
#' in the same folder does not repeat it. Only runs that were interrupted or
#' never started are made then. To make such runs again, run the experiment in
#' a new `dir`, which makes, and pays for, every run again.
#'
#' **Spend of a run that fails.** A run that raises an error, or whose
#' worker dies, has no result to report its cost. A runner that writes its
#' running spend in US dollars, one number, to `spent_usd.txt` in `run_dir`
#' as it goes has that amount counted. A missing file counts as zero for
#' a caught error, and means unknown spend for a worker that died: nobody
#' knows what its run did. An existing file that reports `NA` or has no usable
#' amount means unknown spend. The same budget rules apply as when the
#' runner returns an unknown cost.
#'
#' **An interrupted run.** Each attempt gets an ID in
#' `.experiment-pending` before the runner starts. On restart, the
#' experiment counts unfinished attempts even when you select different
#' arms, tasks or seeds. A saved worker record takes priority over
#' `spent_usd.txt`. A missing or unusable amount means unknown cost.
#' The experiment writes each interruption once to `interrupted.jsonl`
#' before removing its run folder. The `interrupted` attribute lists
#' the counted attempts. `interrupted = "ignore"` excludes their costs
#' on this call. Retrying a run in that mode discards its pending attempt.
#'
#' Older versions left only the run folder. For an older interrupted
#' experiment, resume once with the original arms, tasks and seeds to
#' count those folders before changing the selection.
#'
#' Use one coordinator per experiment directory. A second call stops
#' while the first holds `.experiment-writer`. This does not limit the
#' number of workers in that call. After a process exits unexpectedly,
#' the package can check a previous owner's process ID on the same Unix
#' host. Otherwise verify that the earlier process and its workers have
#' stopped before removing the stale writer claim. Recovery of an
#' unfinished parallel attempt requires a worker exit check on the
#' original Unix host. Reconcile those attempts there before moving
#' the experiment. Where worker exit cannot be verified, recovery
#' stops with `hr_experiment_busy` and keeps the attempt files.
#'
#' **A worker that dies.** The runs of the other workers of its batch go on
#' to their end and are written with their own results; only the run of the
#' worker that died is recorded as an error. Elsewhere than on Unix the
#' runs still going when the worker died are recorded as errors too.
#'
#' **File inputs.** A task may carry an `hr_input_md5` attribute, one
#' named character string. Its name identifies the task field holding a
#' file path and its value is the file's MD5 checksum at task creation.
#' Before writing the manifest or running any tasks, the experiment checks
#' each distinct path once. A missing or changed input raises
#' `hr_experiment_changed`. Rebuild the tasks first. `tasks_changed`
#' controls comparison with the earlier manifest. The automatic task
#' hash includes this checksum. If you supply a hash, include the
#' checksum in it. Custom runners that read a file later must account
#' for edits during the experiment.
#'
#' **What may not change.** The first run writes `experiment.json` with
#' each arm's hash, the tasks and each task's hash. A restart whose arm of
#' the same name has another hash is refused (class
#' `hr_experiment_changed`): its runs would mix two configurations under one
#' name. A restart whose task of the same id has other content is refused
#' the same way: arms run before and after the change would be paired as if
#' they had done the same work. `tasks_changed` turns that refusal into a
#' warning or switches the check off, for tasks that hold something that
#' differs from one session to the next without changing the work, such as
#' a temporary path. A task is hashed by its content, with a function in it
#' as its code; a task that has a `hash`, one non-blank string, is recorded
#' under that instead, so a task can say for itself what makes it the same
#' task. Values a function in a task has captured, the contents of an
#' environment, and other attributes are not part of the hash. Give the task a
#' `hash` when those matter. The hash goes by R's types, so `1L` and `1`
#' are different content. An experiment started before task hashes were kept has them
#' recorded at its next call and checked from then on. Adding arms, tasks or
#' seeds is allowed.
#'
#' An arm that is neither an [hr_config()] nor an [hr_arm()] is hashed with its
#' content. A function in it that another function made is hashed as its code
#' and the values that code reads, so it is the same arm in another session.
#' Of a function or an environment among those values only the code, or
#' nothing, counts: use [hr_arm()], with a `version`, when that matters.
#'
#' **What ran.** `experiment.json` also holds what else a result rests on:
#' the settings of each [hr_config()] arm that differ from its profile, the
#' runner's details, the budget, the reruns, the harnessr and R versions,
#' and the session options that are not at their defaults. No key or header
#' value is written: in the runner's details an entry named as headers is
#' recorded by their names, and `<masked>` stands for text whose name ends in
#' key, token, secret, password, authorization or credential, and for what
#' [hr_options()]'s `mask_secrets` would mask. A change of a masked value is
#' therefore not seen. A restart with other runner details, another harnessr
#' version or another such option is refused, since its runs would mix two
#' setups under one name; `changed` relaxes this. Limits of the session and
#' the experiment's own budget are recorded and may change. A folder with no
#' finished run, or one an earlier version started, takes the setup of the
#' next call.
#'
#' A runner says what it runs in a `details` attribute, a named list; those
#' of [gr_experiment_runner()] and the coding agent carry one. A client in
#' it is recorded by its model, API and host, and by a hash of its
#' `extra_body` when it has one. A runner without details is not checked.
#'
#' **Arms that repeat another.** Two arms with the same hash run the same
#' configuration, so a difference between them is rerun noise. That is
#' refused (class `hr_experiment_duplicate_arm`) unless the later arm is
#' named in `reruns`, and an arm named in `reruns` must repeat an earlier
#' one.
#'
#' @param arms A named list of arm configurations, each passed to `runner`
#'   as it is: an [hr_config()] (hashed with [hr_config_hash()], and with the
#'   code of any tool its `tools.extra` names and the texts of a prompt set of
#'   your own), an [hr_arm()] (by its own `hash`) or any other value (hashed
#'   with its content). Names that differ only in case are refused, for arms
#'   and for tasks, since macOS and Windows would give them one run folder; an
#'   experiment that already has both warns instead (class
#'   `hr_experiment_case`). An arm or a task that is a plain list may name each
#'   of its fields once: `c(base, list(effort = "high"))` holds `effort` twice
#'   when `base` has it, and only the first would be read. Use
#'   [utils::modifyList()]. In a folder that already has an experiment it
#'   warns instead (class `hr_experiment_repeats`).
#' @param tasks A list of tasks, each passed to `runner` as it is. Their ids
#'   are the list's names or each task's `id`; a task's `cluster`, when it
#'   has one, groups related tasks for the report, and defaults to its id. It
#'   is one string, or a number or factor, which is recorded as text;
#'   its `tags`, a character vector, label it for [hr_findings()], which
#'   reports tagged tasks apart. A tag with a `;` in it is refused, since the
#'   results join a task's tags with one; in a folder that already has an
#'   experiment it warns instead (class `hr_experiment_tags`). Its `family`,
#'   `size` and `split`, one value each, are recorded too. An earlier version
#'   left out any of these fields that was not text; when such a folder is
#'   resumed, `experiment.json` keeps the value and the earlier runs of the
#'   task are read with it.
#' @param runner A function `(arm, task, seed, run_dir)` that does one run
#'   and returns a list with at least `correct`. Each single value in it
#'   becomes a column by its name; one without a name is left out, with a
#'   warning (class `hr_experiment_unnamed`).
#' @param dir The experiment's folder, created when missing.
#' @param seeds The seeds: whole numbers, one run of each arm on each task
#'   per seed. A seed is passed to the runner and recorded, and it labels a
#'   repeat; it does not make a model's reply the same twice. Providers
#'   sample, so repeats of a run can differ, and that spread is what
#'   several seeds measure.
#' @param max_usd The budget for the whole experiment in US dollars, or
#'   `NULL` for none.
#' @param run_usd The most one run may cost in US dollars, or `NULL`. Give
#'   several, named by task id with one for every task, when the runs of some
#'   tasks may cost more than those of others: each run is then held at the
#'   figure of its task. It may change on a restart, for the runs made from then on: earlier runs of
#'   unknown cost keep the figure they were made under; see above.
#' @param workers Runs at a time, 1 to 4.
#' @param worker_setup A function with no arguments run once on each worker
#'   before its first run, or `NULL`. Used only when `workers` is above 1.
#'   It cannot turn off `offline_only` when this session has it on.
#' @param reruns Names of arms meant to repeat an earlier arm with the same
#'   hash, to measure rerun noise, or `NULL`.
#' @param tasks_changed What to do when a task has other content than the
#'   task of the same id had when the experiment first ran it: `"error"`
#'   (the default) refuses with class `hr_experiment_changed`, `"warning"`
#'   warns with class `hr_experiment_task_changed` and goes on, `"ignore"`
#'   does not check. The hash first recorded is kept in each case.
#' @param interrupted What to do with the spend of a run an earlier call
#'   left unfinished: `"count"` (the default) counts it toward the budget,
#'   `"ignore"` does not. See above.
#' @param changed What to do when the runner's details, the harnessr
#'   version or a session option differs from what the runs already written
#'   used: `"error"` (the default) refuses with class
#'   `hr_experiment_changed`, `"warning"` warns with class
#'   `hr_experiment_setup_changed` and goes on, `"allow"` goes on. The
#'   change is written to `experiment.json` in each case that goes on, and
#'   [hr_experiment_report()] notes it.
#' @param arm_order `"given"` (the default) runs the arms in the order they
#'   are listed on every task; `"rotate"` starts each task and seed with the
#'   next arm, so that a provider that slows down or changes during the study
#'   does not always meet the same arm first.
#' @param contrasts An [hr_contrast()] or a list of them: the comparisons the
#'   study is run for. They are written to `experiment.json` with the time,
#'   and [hr_experiment_report()] says which comparisons were registered, and
#'   which only after results existed. A registered contrast does not change:
#'   another `margin`, `confirmatory` or `cost_test` for it is refused, with
#'   class `hr_experiment_changed`.
#' @param x An `hr_experiment`.
#' @param ... Ignored.
#' @return An object of class `hr_experiment`: the data frame
#'   [hr_experiment_read()] returns, with the attributes `dir`, `stopped`
#'   (`"done"` or `"budget"`), `not_started` (the runs the budget left out,
#'   as `arm`, `task` and `seed`), `spent_usd` (what the budget counted),
#'   `spend_unknown` (how many runs did not say what they cost) and
#'   `interrupted` (the interrupted attempts the budget counted, as `arm`,
#'   `task`, `seed` and `spent_usd`).
#' @seealso [hr_experiment_read()], [hr_experiment_bench()],
#'   [hr_experiment_metrics()], [hr_experiment_report()],
#'   `vignette("experiments")`, section "Running an experiment"
#' @family harness
#' @export
#' @examples
#' tasks <- list(t1 = list(answer = 2), t2 = list(answer = 3), t3 = list(answer = 4))
#' arms <- list(plain = list(bonus = 0), bonus = list(bonus = 1))
#' runner <- function(arm, task, seed, run_dir) {
#'   guess <- task$answer + arm$bonus * (seed %% 2)
#'   list(correct = guess == task$answer, spent_usd = 0.01, steps = 3L)
#' }
#' dir <- tempfile("exp-")
#' ex <- hr_experiment(arms, tasks, runner, dir, seeds = 1:2)
#' ex[, c("arm", "task", "seed", "correct")]
#' # A second call skips what is written.
#' nrow(hr_experiment(arms, tasks, runner, dir, seeds = 1:2))
hr_experiment <- function(arms, tasks, runner, dir, seeds = 1:5, max_usd = NULL,
                          run_usd = NULL, workers = 1L, worker_setup = NULL,
                          reruns = NULL, tasks_changed = c("error", "warning", "ignore"),
                          interrupted = c("count", "ignore"),
                          changed = c("error", "warning", "allow"),
                          arm_order = c("given", "rotate"), contrasts = NULL) {
  plain_args(skip = c("arms", "tasks"))
  given_arms <- arms
  arms <- plain_values(arms)
  given_tasks <- tasks
  tasks <- plain_values(tasks)
  arm_order <- match.arg(arm_order)
  tasks_changed <- match.arg(tasks_changed)
  changed <- match.arg(changed)
  interrupted <- match.arg(interrupted)
  if (!is.null(worker_setup) && !is.function(worker_setup)) {
    gr_abort("`worker_setup` must be a function with no arguments, or NULL.",
             class = "gr_bad_setting")
  }
  exp_check_arms(arms)
  if (!is.function(runner)) {
    gr_abort("`runner` must be a function (arm, task, seed, run_dir).", class = "gr_bad_setting")
  }
  if (!is.character(dir) || length(dir) != 1L || is.na(dir) || !nzchar(dir)) {
    gr_abort("`dir` must be one folder path.", class = "gr_bad_setting")
  }
  # Expand the home directory once. Cleanup deliberately treats all
  # remaining characters literally, even when a path contains a wildcard.
  dir <- path.expand(dir)
  exp_check_design(seeds, max_usd, run_usd, workers)
  seeds <- as.integer(seeds)
  workers <- as.integer(workers)
  task_list <- exp_tasks(tasks)
  exp_check_run_usd(run_usd, names(task_list))
  started <- file.exists(file.path(dir, "experiment.json"))
  exp_check_repeats(arms, task_list, started)
  exp_check_clusters(task_list, started)
  exp_check_tags(task_list, started)
  exp_check_inputs(task_list)
  exp_check_case(names(arms), names(task_list), file.path(dir, "experiment.json"))
  arm_hash <- vapply(arms, exp_arm_hash, character(1))
  # An earlier version recorded an arm that is a plain list by its hash as given.
  for (i in which(!mapply(identical, given_arms, arms))) {
    hash_given(arm_hash[[i]], exp_arm_hash(given_arms[[i]]))
  }
  exp_check_reruns(arm_hash, reruns)
  # A runner may refuse arms it would not run as they are written, before
  # anything is written or spent.
  check_arms <- attr(runner, "check_arms", exact = TRUE)
  if (is.function(check_arms)) check_arms(arms)
  # Or tasks an arm cannot run. A runner may settle where the tasks start from,
  # once for the folder, and the check is of the tasks as they will start.
  # Nothing is kept yet: the call may still be refused.
  check_tasks <- attr(runner, "check_tasks", exact = TRUE)
  start_tasks <- attr(runner, "start_tasks", exact = TRUE)
  starts <- if (is.function(start_tasks)) start_tasks(task_list, dir, keep = FALSE) else task_list
  if (is.function(check_tasks)) check_tasks(arms, starts)

  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  claim <- exp_claim(dir)
  on.exit(exp_release(claim), add = TRUE)
  coordinator <- Sys.getpid()
  done <- hr_experiment_read(dir)
  manifest <- exp_manifest(dir, arm_hash, task_list, seeds, tasks_changed,
                           setup = exp_setup(arms, runner, max_usd, run_usd, workers, reruns),
                           changed = changed, contrasts = contrasts, done = done,
                           given = if (!identical(given_tasks, tasks)) exp_tasks(given_tasks))
  # An arm keeps the hash the folder has for it, which its runs are recorded
  # under: an earlier version may have made another (hash_same()).
  arm_hash[] <- vapply(names(arm_hash), function(a) manifest$arms[[a]], "")
  done_keys <- if (nrow(done)) paste(done$arm, done$arm_hash, done$task, done$seed) else character(0)
  # The runs already written count toward the budget by the rule new runs
  # are counted by, so a restart stands where the first call stopped.
  spent <- 0
  unknown <- 0L
  # What each run of unknown cost was counted as, for the warning.
  counted_at <- numeric(0)
  # A run of unknown cost counts as the `run_usd` of the call that made it.
  usd_log <- exp_usd_log_read(manifest[["budget"]])
  new_usd <- function(task) exp_usd_at(usd_log, nrow(done) + 1L, task)
  count_spend <- function(x, usd) {
    k <- exp_spend(x, usd)
    spent <<- spent + sum(k$usd)
    unknown <<- unknown + sum(k$unknown)
    counted_at <<- c(counted_at, k$usd[k$unknown])
  }
  if (nrow(done)) count_spend(done$spent_usd, exp_usd_at(usd_log, seq_len(nrow(done)), done$task))

  # The queue, seed by seed, task by task, arm by arm, without what is written.
  grid <- expand.grid(arm = names(arms), task = names(task_list), seed = seeds,
                      stringsAsFactors = FALSE, KEEP.OUT.ATTRS = FALSE)
  at_seed <- match(grid$seed, seeds)
  at_task <- match(grid$task, names(task_list))
  at_arm <- match(grid$arm, names(arms))
  # Each task and seed starts with the next arm, so no arm always goes first.
  if (identical(arm_order, "rotate")) at_arm <- (at_arm - at_seed - at_task) %% length(arms)
  grid <- grid[order(at_seed, at_task, at_arm), , drop = FALSE]
  grid <- grid[!paste(grid$arm, arm_hash[grid$arm], grid$task, grid$seed) %in% done_keys, ,
               drop = FALSE]
  rownames(grid) <- NULL
  # Where the tasks that are to run start from is kept now. The hashes above
  # are of the tasks as they were given.
  todo <- names(task_list) %in% grid$task
  if (is.function(start_tasks) && any(todo)) {
    task_list[todo] <- start_tasks(task_list[todo], dir, keep = TRUE)
    # Another start than the one checked above, since something moved meanwhile.
    if (is.function(check_tasks) && !identical(task_list[todo], starts[todo])) {
      check_tasks(arms, task_list[todo])
    }
  }
  run_dir_of <- function(i) {
    file.path(dir, "runs", grid$arm[i], grid$task[i], paste0("seed-", grid$seed[i]))
  }
  # A queued run that has a folder was interrupted. What it spent is written
  # to interrupted.jsonl before the folder goes, and counted on every call.
  left <- exp_interrupted_none()
  exp_pending_recover(dir, manifest, done_keys, identical(interrupted, "count"))
  if (identical(interrupted, "count")) {
    exp_interrupted_note(dir, grid, arm_hash, vapply(seq_len(nrow(grid)), run_dir_of, ""))
    left <- exp_interrupted_read(dir)
    # An attempt that does not say its `run_usd` was left by an earlier
    # version, or by a call without one: the largest the folder was given.
    most <- max(0, run_usd, as.numeric(manifest[["budget"]][["run_usd_held"]]))
    if (nrow(left)) {
      count_spend(left$spent_usd, ifelse(is.na(left$run_usd), most, left$run_usd))
    }
  }

  results <- file.path(dir, "results.jsonl")
  # What a worker leaves in the run's folder, so a finished run outlives
  # the death of another worker of its batch.
  rec_file <- function(i) file.path(run_dir_of(i), "record.rds")
  prepare <- function(i, worker) {
    g <- grid[i, ]
    run_dir <- run_dir_of(i)
    # A folder left by an interrupted run is started over.
    unlink(run_dir, recursive = TRUE, expand = FALSE)
    if (!dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)) {
      gr_abort("Cannot prepare an empty experiment run folder.", class = "hr_experiment_busy")
    }
    exp_pending_start(dir, g, arm_hash[[g$arm]], coordinator, worker, exp_run_usd(run_usd, g$task))
  }
  one <- function(i) {
    g <- grid[i, ]
    exp_run_one(runner, arms[[g$arm]], task_list[[g$task]], g, arm_hash[[g$arm]], run_dir_of(i))
  }
  # Whether the next `n` runs fit, each at the most it may cost.
  fits <- function(n) {
    if (is.null(max_usd)) return(TRUE)
    # A run of unknown cost and no `run_usd` to bound it: what is left of
    # the budget is not known, so nothing more starts.
    if (is.null(run_usd) && unknown > 0L) return(FALSE)
    if (is.null(run_usd)) return(n == 1L && spent < max_usd)
    most <- if (length(run_usd) == 1L) n * run_usd else
      sum(exp_run_usd(run_usd, grid$task[seq.int(i, length.out = n)]))
    spent + most <= max_usd + 1e-12
  }
  # Every run goes to a worker then, a batch of one too: only the workers
  # have what `worker_setup` set up.
  parallel_ok <- workers > 1L && nrow(grid) > 0L
  cl <- NULL
  if (parallel_ok) {
    # Not kept here: each batch carries this frame to the workers.
    start <- function() {
      exp_cluster(workers, worker_setup, exp_workspace(list(runner, arms, task_list, worker_setup)))
    }
    cl <- start()
    on.exit(exp_cluster_stop(cl), add = TRUE, after = FALSE)
  }
  # A worker does not have the watches of this session: what they would have
  # reported comes back with the record.
  watched <- length(hr_state$watches) > 0L
  i <- 1L
  unnamed <- 0L
  stopped <- "done"
  while (i <= nrow(grid)) {
    n <- min(if (parallel_ok) workers else 1L, nrow(grid) - i + 1L)
    while (n > 1L && !fits(n)) n <- n - 1L
    if (!fits(n)) {
      stopped <- "budget"
      break
    }
    idx <- seq.int(i, length.out = n)
    if (parallel_ok && is.null(cl)) cl <- start()
    # Publish the whole batch before any worker receives it. A coordinator
    # can die after sending a job but before its worker enters the runner.
    owners <- if (parallel_ok) attr(cl, "pids")[seq_len(n)] else coordinator
    for (k in seq_along(idx)) prepare(idx[k], owners[k])
    recs <- if (parallel_ok) {
      out_n <- tryCatch(
        parallel::parLapply(cl[seq_len(n)], idx, function(j) {
          rec <- watch_keep(tryCatch(one(j), error = function(e) e), watched)
          try(exp_record_save(rec, rec_file(j)), silent = TRUE)
          rec
        }),
        error = function(e) e)
      if (inherits(out_n, "error")) {
        # A worker died. The other runs of the batch go on to their end and
        # keep their own results; a run with no record is the failed one.
        # The workers are started again for the next batch, once the records
        # of this one are written: a start that fails must not lose them.
        files <- vapply(idx, rec_file, "")
        pids <- attr(cl, "pids")[seq_len(n)]
        exp_cluster_stop(cl)
        cl <- NULL
        exp_workers_wait(pids, files)
        failed <- out_n
        out_n <- lapply(files, function(f) {
          r <- if (file.exists(f)) tryCatch(readRDS(f), error = function(e) NULL)
          if (is.null(r)) failed else r
        })
      }
      out_n
    } else {
      lapply(idx, one)
    }
    for (k in seq_along(recs)) {
      watch_replay(attr(recs[[k]], "watched", exact = TRUE))
      if (!is.null(recs[[k]])) attr(recs[[k]], "watched") <- NULL
    }
    # Retain completed siblings even when the first input changed. The
    # affected runs have no score and must remain eligible for retry.
    stale <- vapply(recs, inherits, logical(1), what = "hr_experiment_input_changed")
    for (k in which(!stale)) {
      rec <- recs[[k]]
      if (!is.list(rec) || inherits(rec, "condition")) {
        # A worker that failed returns an error, not a record.
        g <- grid[idx[k], ]
        rec <- exp_error_record(g, arm_hash[[g$arm]], task_list[[g$task]], run_dir_of(idx[k]),
                                paste("The worker failed:",
                                      if (inherits(rec, "condition")) conditionMessage(rec)
                                      else paste(format(rec), collapse = " ")),
                                Sys.time(), absent = NA_real_)
      }
      if (isTRUE(attr(rec, "unnamed", exact = TRUE))) unnamed <- unnamed + 1L
      exp_append(results, rec)
      if (parallel_ok) unlink(rec_file(idx[k]), expand = FALSE)
      exp_pending_clear(exp_pending_file(dir, grid[idx[k], ]))
      count_spend(if (is.null(rec[["spent_usd"]])) 0 else rec[["spent_usd"]], new_usd(grid$task[idx[k]]))
    }
    if (any(stale)) {
      # Save the spend now. The next call may request different seeds.
      affected <- idx[stale]
      exp_interrupted_note(dir, grid[affected, , drop = FALSE], arm_hash,
                           vapply(affected, run_dir_of, ""))
      stop(recs[[which(stale)[1L]]])
    }
    i <- i + n
  }
  out <- hr_experiment_read(dir)
  not_started <- if (i <= nrow(grid)) grid[seq.int(i, nrow(grid)), , drop = FALSE] else grid[0, ]
  rownames(not_started) <- NULL
  if (unnamed > 0L) {
    gr_warn(sprintf(paste("The runner returned a value without a name in %d run(s). It was left out:",
                          "give each value of the list a name."), unnamed),
            class = "hr_experiment_unnamed")
  }
  blind <- !is.null(max_usd) && is.null(run_usd) && unknown > 0L &&
    identical(stopped, "budget")
  if (unknown > 0L) {
    left_unknown <- sum(exp_spend(left$spent_usd)$unknown)
    gr_warn(sprintf(paste0(
      "%d run(s) did not say what they cost (`spent_usd` NA or negative). %s%s"), unknown,
      if (left_unknown) {
        sprintf("%d of them were interrupted with no known final cost. ", left_unknown)
      } else "",
      if (length(run_usd) == 1L && isTRUE(all.equal(range(counted_at), c(run_usd, run_usd)))) {
        sprintf("Each is counted as `run_usd`, %s US dollars.", exp_usd_text(run_usd))
      } else if (!blind && any(counted_at > 0)) {
        at <- sort(unique(counted_at), decreasing = TRUE)
        sprintf(paste0("Each is counted as the `run_usd` ",
                       if (length(run_usd) > 1L) "of its task when it was made: %s US dollars." else
                         "in force when it was made, not the one given now: %s US dollars."),
                paste(sprintf("%d at %s", tabulate(match(counted_at, at)),
                              vapply(at, exp_usd_text, "")), collapse = ", "))
      } else if (blind) {
        paste0("With `max_usd` set and no `run_usd`, what is left of the budget is not ",
               "known, so no further run is started; ", nrow(not_started),
               " run(s) were not started. Give `run_usd`, the most one run may cost, and ",
               "run it again.")
      } else {
        "Each is counted as 0, so `spent_usd` is a lower bound."
      }), class = "hr_experiment_unknown_spend")
  }
  if (identical(stopped, "budget") && !blind) {
    gr_warn(sprintf(paste0("The experiment's budget of %s US dollars stopped it after %s spent; ",
                           "%d run(s) were not started. Raise `max_usd` and run it again to ",
                           "finish."), exp_usd_text(max_usd), exp_usd_text(round(spent, 4)),
                    nrow(not_started)),
            class = "hr_experiment_budget")
  }
  attr(out, "stopped") <- stopped
  attr(out, "not_started") <- not_started
  attr(out, "spent_usd") <- spent
  attr(out, "spend_unknown") <- unknown
  attr(out, "interrupted") <- left[c("arm", "task", "seed", "spent_usd")]
  out
}

#' No interrupted attempts: the columns of interrupted.jsonl, no rows.
#' @noRd
exp_interrupted_none <- function() {
  data.frame(arm = character(0), arm_hash = character(0), task = character(0),
             seed = integer(0), spent_usd = numeric(0), run_usd = numeric(0),
             stringsAsFactors = FALSE)
}

#' The interrupted attempts on record in `dir`: one row per line of
#' interrupted.jsonl, with `spent_usd` NA where the attempt left no figure
#' and `run_usd` NA where it does not say the one it was made under.
#' A line that cannot be read is left out, as hr_experiment_read() does.
#' @noRd
exp_interrupted_read <- function(dir, ids = FALSE) {
  f <- file.path(dir, "interrupted.jsonl")
  if (!file.exists(f)) return(if (ids) character() else exp_interrupted_none())
  lines <- readLines(f, warn = FALSE, encoding = "UTF-8")
  lines <- lines[grepl("[^[:space:]]", lines, useBytes = TRUE)]
  rows <- lapply(lines, function(ln) {
    r <- tryCatch(jsonlite::parse_json(ln, simplifyVector = FALSE), error = function(e) NULL)
    if (!is.list(r) || is.null(r[["arm"]])) return(NULL)
    chr <- function(nm) if (is.null(r[[nm]])) NA_character_ else as.character(r[[nm]])[1]
    num <- function(nm) {
      if (is.null(r[[nm]])) return(NA_real_)
      # An earlier version could write `run_usd` as "0,5".
      suppressWarnings(as.numeric(if (is.character(r[[nm]])) exp_point(r[[nm]]) else r[[nm]])[1])
    }
    if (ids) return(chr("attempt_id"))
    data.frame(arm = chr("arm"), arm_hash = chr("arm_hash"), task = chr("task"),
               seed = as.integer(num("seed")), spent_usd = num("spent_usd"), run_usd = num("run_usd"),
               stringsAsFactors = FALSE)
  })
  rows <- rows[!vapply(rows, is.null, logical(1))]
  if (ids) return(unlist(rows, use.names = FALSE))
  if (!length(rows)) return(exp_interrupted_none())
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

#' Record changed inputs immediately. Earlier versions left no marker,
#' so retain the original same-grid recovery for legacy experiments.
#' @noRd
exp_interrupted_note <- function(dir, grid, arm_hash, run_dirs) {
  for (i in which(dir.exists(run_dirs))) {
    g <- grid[i, ]
    path <- exp_pending_file(dir, g)
    x <- if (file.exists(path)) jsonlite::fromJSON(path, simplifyVector = FALSE)
         else exp_pending_start(dir, g, arm_hash[[g$arm]], Sys.getpid())
    exp_pending_record(dir, x, run_dirs[i], character())
  }
  invisible(NULL)
}

#' What an interrupted run is known to have spent: the cost in the record
#' its worker left, else the number in its `spent_usd.txt`, else NA. Unlike
#' exp_spent_so_far(), no figure is unknown, not 0: nobody caught this run.
#' @noRd
exp_left_spend <- function(run_dir) {
  ok <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x) && x >= 0
  f <- file.path(run_dir, "record.rds")
  if (file.exists(f)) {
    r <- tryCatch(readRDS(f), error = function(e) NULL)
    if (is.list(r) && !inherits(r, "condition") && "spent_usd" %in% names(r)) {
      # A final unknown total supersedes any earlier, partial amount.
      x <- r[["spent_usd"]]
      return(if (ok(x)) x else NA_real_)
    }
  }
  exp_spent_so_far(run_dir, absent = NA_real_)
}

#' Save a worker's record for the coordinator, which reads the file as soon as
#' it has its name: it is written beside `path` and renamed. Where the rename
#' fails, a scanner holding the file on Windows say, it is written directly.
#' @noRd
exp_record_save <- function(rec, path) {
  tmp <- file.path(dirname(path), paste0(".", basename(path)))
  on.exit(unlink(tmp, expand = FALSE), add = TRUE)
  saveRDS(rec, tmp)
  if (!isTRUE(suppressWarnings(file.rename(tmp, path)))) saveRDS(rec, path)
  invisible(path)
}

#' Wait for the runs of a batch whose cluster has been stopped: until each
#' has its record file or its worker is gone. A worker that is told to stop
#' in the middle of a run finishes the run first. Only Unix can ask whether
#' a process is there; elsewhere this returns at once.
#' @noRd
exp_workers_wait <- function(pids, files) {
  if (!identical(.Platform$OS.type, "unix") || length(pids) != length(files)) {
    return(invisible(NULL))
  }
  alive <- function(pid) isTRUE(tools::pskill(pid, 0L))
  while (any(!file.exists(files) & vapply(pids, alive, logical(1)))) Sys.sleep(0.2)
  invisible(NULL)
}

#' What runs count toward the experiment's budget. `x` is their `spent_usd`.
#' A cost that is missing, not finite or negative is unknown: it counts as
#' `run_usd`, the most the run can have cost (one figure, or one for each
#' run), when that is given, and as 0
#' otherwise (hr_experiment() then starts no further run under a budget).
#' Returns `usd`, what each run counts, and `unknown`, which were unknown.
#' @noRd
exp_spend <- function(x, run_usd = NULL) {
  x <- exp_num(x)
  unknown <- !is.finite(x) | x < 0
  x[unknown] <- if (is.null(run_usd)) 0 else rep_len(run_usd, length(x))[unknown]
  list(usd = x, unknown = unknown)
}

#' An amount for a sentence, never as 1e+05.
#' @noRd
exp_usd_text <- function(x, ...) format(x, scientific = FALSE, trim = TRUE, ...)

#' The spending limits of this session that are stricter than the defaults a
#' new R session starts with, as a list for hr_options(). A limit that was
#' raised or removed is left out: only a person's own `worker_setup` loosens
#' a worker's limits.
#' @noRd
exp_strict_limits <- function() {
  opts <- hr_options()
  ceilings <- c("max_cost_usd", "max_calls", "max_tokens_total", "max_output_tokens")
  out <- Filter(Negate(is.null), lapply(opts[ceilings], finite_limit))
  out <- out[vapply(names(out), function(n) {
    out[[n]] < (finite_limit(gr_defaults[[n]]) %||% Inf)
  }, logical(1))]
  if (!is.null(opts$allowed_models)) out$allowed_models <- opts$allowed_models
  if (isFALSE(opts$allow_unpriced)) out$allow_unpriced <- FALSE
  out
}

#' What the functions in `x` need from this session's workspace, which does not
#' travel with a function: `globals`, the objects there that their code names,
#' and `packages`, the attached packages it names something of, as search()
#' has them, the last attached last. A function they name, or hold in a list,
#' is followed in turn. What a function finds in an environment of its own goes
#' to a worker with it. user_globals() does this for a parallel batch with the
#' future package, which an experiment does without.
#' @noRd
exp_workspace <- function(x) {
  globals <- list()
  packages <- character(0)
  seen <- list()
  attached <- setdiff(grep("^package:", search(), value = TRUE), "package:base")
  follow <- function(v) {
    if (is.list(v) && !is.data.frame(v)) {
      for (el in unclass(v)) follow(el)
    }
    if (!is.function(v) || is.primitive(v) ||
        any(vapply(seen, identical, logical(1), v))) return(NULL)
    seen <<- c(seen, list(v))
    used <- unique(c(fp_names(body(v)), unlist(lapply(formals(v), fp_names), use.names = FALSE)))
    for (nm in setdiff(used[nzchar(used)], names(formals(v)))) {
      env <- environment(v)
      # As R looks a name up, out to the workspace. A package is installed
      # there too, so the search ends at one.
      while (!identical(env, globalenv()) && !nzchar(environmentName(env)) &&
             !exists(nm, envir = env, inherits = FALSE)) env <- parent.env(env)
      global <- identical(env, globalenv())
      if (!global && nzchar(environmentName(env))) next
      if (!exists(nm, envir = env, inherits = FALSE)) {
        at <- Filter(function(p) exists(nm, envir = as.environment(p), inherits = FALSE), attached)
        packages <<- c(packages, utils::head(at, 1L))
        next
      }
      # NULL for an argument that was not given.
      value <- tryCatch(get(nm, envir = env, inherits = FALSE), error = function(e) NULL)
      if (global) globals[nm] <<- list(value)
      follow(value)
    }
    NULL
  }
  follow(x)
  list(globals = globals, packages = rev(intersect(attached, packages)))
}

#' The worker sessions of an experiment: a socket cluster of `n` R sessions
#' with harnessr loaded, from this session's library paths, and `setup` run
#' on each. A worker gets this session's
#' stricter spending limits before `setup`, which may change them, and
#' `offline_only`, when it is on here, before `setup` and again after it.
#' `needs` is what exp_workspace() found, put in place before `setup`. An
#' error of class hr_experiment_workers when they cannot start or the setup
#' fails.
#' @noRd
exp_cluster <- function(n, setup = NULL, needs = NULL) {
  offline <- if (isTRUE(hr_options("offline_only"))) list(offline_only = TRUE)
  before <- c(exp_strict_limits(), offline)
  cl <- tryCatch(parallel::makePSOCKcluster(n), error = function(e) {
    gr_abort(paste("Could not start the experiment's worker sessions:", conditionMessage(e)),
             class = "hr_experiment_workers")
  })
  # Out of this package's namespace: a function that has it would make the
  # worker load harnessr before it knows where to look.
  look_in <- function(paths) .libPaths(paths)
  environment(look_in) <- baseenv()
  place <- function(needs) {
    for (p in setdiff(needs$packages, search())) {
      suppressWarnings(suppressPackageStartupMessages(
        require(sub("^package:", "", p), character.only = TRUE, quietly = TRUE)))
    }
    for (nm in names(needs$globals)) assign(nm, needs$globals[[nm]], envir = globalenv())
    NULL
  }
  ok <- tryCatch({
    parallel::clusterCall(cl, look_in, .libPaths())
    parallel::clusterCall(cl, function() {
      suppressPackageStartupMessages(loadNamespace("harnessr"))
      TRUE
    })
    set <- function(opts) harnessr::hr_options(opts)
    if (length(before)) parallel::clusterCall(cl, set, before)
    if (any(lengths(needs) > 0L)) parallel::clusterCall(cl, place, needs)
    if (is.function(setup)) parallel::clusterCall(cl, setup)
    if (length(offline)) parallel::clusterCall(cl, set, offline)
    # Each worker's process id, to wait for its run when another worker dies.
    as.integer(unlist(parallel::clusterCall(cl, function() Sys.getpid())))
  }, error = function(e) e)
  if (inherits(ok, "error")) {
    exp_cluster_stop(cl)
    gr_abort(paste("The experiment's worker setup failed:", conditionMessage(ok)),
             class = "hr_experiment_workers")
  }
  attr(cl, "pids") <- ok
  cl
}

#' Stop an experiment's worker sessions, quietly.
#' @noRd
exp_cluster_stop <- function(cl) {
  if (!is.null(cl)) try(parallel::stopCluster(cl), silent = TRUE)
  invisible(NULL)
}

#' Read an experiment's results
#'
#' Reads the `results.jsonl` an [hr_experiment()] wrote, one row per
#' finished run. A last line cut off by a crash is left out with a warning
#' (class `hr_experiment_partial_line`); the run it held is done again on
#' the next [hr_experiment()] call.
#'
#' @param dir The experiment's folder.
#' @return An object of class `hr_experiment`, a data frame with one row per
#'   run and at least the columns `arm`, `arm_hash`, `task`, `cluster`,
#'   `seed`, `correct`, `status`, `spent_usd`, `run_dir`, `started`,
#'   `finished` and `seconds`, plus `tags` when a task has them (joined
#'   with `;`) and the other values the runner returned.
#'   The `manifest` attribute holds `experiment.json` (the arms' hashes, the
#'   tasks and the seeds), and `dir` the folder.
#'
#'   A folder with no results, or one that does not exist, gives a result with
#'   no rows and no error, so check `nrow()` when you expected runs.
#' @seealso [hr_experiment()],
#'   `vignette("experiments")`, section "The rules the driver keeps"
#' @family harness
#' @export
#' @examples
#' runner <- function(arm, task, seed, run_dir) list(correct = seed > 1, spent_usd = 0.01)
#' dir <- tempfile("exp-")
#' invisible(hr_experiment(list(a = list()), list(t1 = list(), t2 = list()), runner, dir, seeds = 1:2))
#' runs <- hr_experiment_read(dir)
#' runs
#' as.data.frame(runs)[, c("arm", "task", "seed", "correct", "spent_usd")]
hr_experiment_read <- function(dir) {
  f <- file.path(dir, "results.jsonl")
  base <- c("arm", "arm_hash", "task", "cluster", "seed", "correct", "status", "spent_usd",
            "run_dir", "started", "finished", "seconds")
  empty <- data.frame(arm = character(0), arm_hash = character(0), task = character(0),
                      cluster = character(0), seed = integer(0), correct = logical(0),
                      status = character(0), spent_usd = numeric(0), run_dir = character(0),
                      started = character(0), finished = character(0), seconds = numeric(0),
                      stringsAsFactors = FALSE)
  rows <- list()
  if (file.exists(f)) {
    lines <- readLines(f, warn = FALSE, encoding = "UTF-8")
    # By bytes: a crash can cut the last line inside a multi-byte character,
    # and trimws() stops on such a string before the line can be skipped.
    lines <- lines[grepl("[^[:space:]]", lines, useBytes = TRUE)]
    bad <- 0L
    for (ln in lines) {
      r <- tryCatch(jsonlite::parse_json(ln, simplifyVector = FALSE), error = function(e) NULL)
      # By exact name: `$` would take a line with `arm_hash` alone for one
      # with an `arm`.
      if (is.null(r) || !is.list(r) || is.null(r[["arm"]])) {
        bad <- bad + 1L
        next
      }
      rows[[length(rows) + 1L]] <- r
    }
    if (bad) {
      gr_warn(sprintf("%d line(s) of %s could not be read and were left out.", bad, f),
              class = "hr_experiment_partial_line")
    }
  }
  mf <- file.path(dir, "experiment.json")
  manifest <- if (file.exists(mf)) exp_manifest_read(mf)
  rows <- exp_fill_fields(rows, manifest[["task_fields"]])
  out <- if (!length(rows)) empty else {
    cols <- unique(c(base, unlist(lapply(rows, names))))
    df <- lapply(stats::setNames(cols, cols), function(cn) {
      v <- lapply(rows, function(r) {
        x <- r[[cn]]
        if (is.null(x) || length(x) != 1L) NA else x
      })
      types <- unique(vapply(v, function(x) if (is.na(x)[1]) "na" else class(x)[1],
                             character(1)))
      types <- setdiff(types, "na")
      if (!length(types)) return(rep(NA, length(v)))
      if (all(types %in% "logical")) return(as.logical(unlist(v)))
      if (all(types %in% c("integer", "numeric"))) return(as.numeric(unlist(v)))
      vapply(v, function(x) if (is.na(x)[1]) NA_character_ else as.character(x), character(1))
    })
    # Not as.data.frame(): in a C locale it writes a column's name in codes.
    df <- structure(df, class = "data.frame", row.names = .set_row_names(length(rows)))
    df$seed <- as.integer(df$seed)
    df$correct <- as.logical(df$correct)
    df
  }
  attr(out, "manifest") <- manifest
  attr(out, "dir") <- dir
  class(out) <- c("hr_experiment", "data.frame")
  out
}

#' @rdname hr_experiment
#' @export
print.hr_experiment <- function(x, ...) {
  df <- as.data.frame(unclass(x), stringsAsFactors = FALSE)
  # A few columns taken from an experiment cannot be summed up: they print as
  # the table they are.
  if (!all(c("arm", "correct", "spent_usd") %in% names(df))) {
    print(df)
    return(invisible(x))
  }
  cat(sprintf("<hr_experiment> %d run(s) in %s\n", nrow(df), attr(x, "dir") %||% "?"))
  if (nrow(df)) {
    arms <- unique(df[["arm"]])
    for (a in arms) {
      d <- df[df[["arm"]] == a, , drop = FALSE]
      ok <- as.logical(d[["correct"]])
      sc <- ok[!is.na(ok)]
      # A run of unknown cost is not in the total, and the line says so.
      cost <- exp_known_usd(d)
      n_unknown <- sum(!cost$known)
      # The share is of the scored runs, so the line gives that count too.
      cat(sprintf("  %-20s %3d run(s), %s, %s US dollars%s\n", a, nrow(d),
                  if (length(sc)) {
                    sprintf("%d of %d scored solved (%.0f%%)", sum(sc), length(sc),
                            100 * mean(sc))
                  } else "none scored",
                  exp_usd_text(round(sum(cost$usd[cost$known]), 4)),
                  if (n_unknown) sprintf(", %d run(s) of unknown cost not counted", n_unknown)
                  else ""))
      # Such a run counts as not solved, so the share alone hides a fault of the set-up.
      failed <- which(d[["status"]] %in% "error")
      if (length(failed)) {
        why <- trimws(gsub("[[:space:]]+", " ", as.character(d[["error"]][failed])))
        why <- why[!is.na(why) & nzchar(why)][1]
        if (!is.na(why) && nchar(why) > 200L) why <- paste0(substr(why, 1L, 200L), "...")
        cat(sprintf("    %d of them ended in an error%s\n", length(failed),
                    if (is.na(why)) "" else sprintf(", the first: %s", why)))
      }
    }
  }
  left <- attr(x, "interrupted")
  if (is.data.frame(left) && nrow(left)) {
    known <- exp_known_usd(left)
    cat(sprintf("  %d interrupted attempt(s) counted toward the budget: %s US dollars%s\n",
                nrow(left), exp_usd_text(round(sum(known$usd[known$known]), 4)),
                if (any(!known$known)) sprintf(", %d of unknown cost", sum(!known$known)) else ""))
  }
  if (identical(attr(x, "stopped"), "budget")) {
    cat(sprintf("  Stopped by the budget; %d run(s) not started.\n",
                nrow(attr(x, "not_started"))))
  }
  invisible(x)
}

#' An experiment as a benchmark table
#'
#' Turns an [hr_experiment()] result into the table [hr_report()] reads:
#' one row per cluster x task x arm x seed, with `item` the task, `run` the
#' seed, and `correct`, `failure_kind`, `usd`, `tokens_in`, `tokens_out`,
#' `tokens_cached`, `tokens_reasoning` and `seconds` from the runs.
#'
#' Arms are compared on the same work: a task and seed that not every arm
#' finished (an experiment the budget stopped, or a run still to do) is left
#' out, and so is a task scored on some seeds but not others (`correct` is
#' `NA` on some). Both are counted in the `notes` attribute.
#'
#' What is left must have every seed on every task, as [hr_report()]
#' requires. A budget that stops inside a seed leaves the tasks before the
#' stop with one seed more than the rest, and `balance` says what gives way:
#' `"seeds"` (the default) keeps the seeds every remaining task has, so the
#' unfinished seed is left out and every task stays; `"tasks"` keeps the
#' tasks that have every remaining seed, so every seed stays and the tasks
#' after the stop are left out. Experiments run seed by seed, so `"seeds"`
#' usually leaves out the least. What was left out is counted in `notes`.
#'
#' With `"seeds"` a task counts as scored on some seeds but not others only
#' on the seeds that are kept, so a score missing on a seed that is left out
#' anyway does not cost the task its other runs. With `"tasks"` every seed
#' stays, so a task is judged on all of its seeds before the tasks that lack
#' a seed are left out.
#'
#' When nothing would be left, the function stops with an error of class
#' `hr_bad_bench`. The message names the other `balance` value when that one
#' would leave a table, and says so when it would not. A run with a missing
#' `task` or `seed` is refused (class `gr_bad_setting`).
#'
#' A wrong run's `failure_kind` is the runner's own `failure_kind` when it
#' gives one (the coding agent's runner, `ag_experiment_runner()`, does),
#' else its `status` (`"failed"`, `"budget"`, `"error"` and so on), or
#' `"wrong"` when it has neither.
#'
#' @param x An [hr_experiment()] or [hr_experiment_read()] result.
#' @param arms The arms to keep, or `NULL` for all. A name the results do not
#'   have is refused (class `gr_bad_setting`).
#' @param balance What to leave out when the tasks do not all have the same
#'   seeds: `"seeds"` (the default) leaves out the seeds some task lacks,
#'   `"tasks"` the tasks that lack some seed. See above.
#' @return A data frame with the columns above, `split = "test"` and
#'   `reportable = TRUE`, and the attribute `notes`.
#' @seealso [hr_experiment()], [hr_report()], [hr_experiment_report()],
#'   `vignette("experiments")`, section "The rules the driver keeps"
#' @family harness
#' @export
#' @examples
#' tasks <- list(t1 = list(answer = 2), t2 = list(answer = 3))
#' runner <- function(arm, task, seed, run_dir) list(correct = arm$ok, spent_usd = 0.01)
#' ex <- hr_experiment(list(a = list(ok = TRUE), b = list(ok = FALSE)), tasks, runner,
#'                     tempfile("exp-"), seeds = 1:2)
#' hr_experiment_bench(ex)[, c("item", "arm", "run", "correct", "failure_kind")]
hr_experiment_bench <- function(x, arms = NULL, balance = c("seeds", "tasks")) {
  plain_args()
  if (!is.data.frame(x) || !all(c("arm", "task", "seed", "correct") %in% names(x))) {
    gr_abort("`x` must be an hr_experiment() result.", class = "gr_bad_setting")
  }
  if (!is.character(balance) || !length(balance) || anyNA(balance) ||
      !all(balance %in% c("seeds", "tasks"))) {
    gr_abort("`balance` must be \"seeds\" or \"tasks\".", class = "gr_bad_setting")
  }
  balance <- balance[[1]]
  # A run without a task or a seed belongs to no cell of the table.
  if (anyNA(x$task) || anyNA(x$seed)) {
    gr_abort("`x` has runs with a missing `task` or `seed`.", class = "gr_bad_setting")
  }
  df <- as.data.frame(unclass(x), stringsAsFactors = FALSE)
  if (!is.null(arms)) {
    if (is.factor(arms)) arms <- as.character(arms)
    if (!is.character(arms)) {
      gr_abort("`arms` must be arm names, or NULL.", class = "gr_bad_setting")
    }
    odd <- setdiff(arms, df$arm)
    if (nrow(df) && length(odd)) {
      gr_abort(sprintf("The results have no arm %s. Their arms: %s.",
                       paste0("'", odd, "'", collapse = ", "),
                       paste(unique(df$arm), collapse = ", ")), class = "gr_bad_setting")
    }
    df <- df[df$arm %in% arms, , drop = FALSE]
  }
  notes <- character(0)
  all_arms <- unique(df$arm)
  if (!nrow(df)) gr_abort("The experiment has no finished runs.", class = "hr_bad_bench")
  # Only task and seed pairs that every arm finished.
  cell <- paste(df$task, df$seed, sep = "\r")
  full <- names(which(tapply(df$arm, cell, function(a) all(all_arms %in% a))))
  drop <- !cell %in% full
  if (any(drop)) {
    notes <- c(notes, sprintf(paste0("%d run(s) on %d task and seed pair(s) that not every arm ",
                                     "finished were left out."), sum(drop),
                              length(unique(cell[drop]))))
    df <- df[!drop, , drop = FALSE]
  }
  if (!nrow(df)) {
    gr_abort("No task and seed pair was finished by every arm.", class = "hr_bad_bench")
  }
  # hr_report() needs every seed on every task, and a task scored on every
  # seed or on none. A budget that stops inside a seed leaves the tasks
  # before the stop with one seed more than the rest: keep the seeds every
  # task has, or the tasks that have every seed. Each direction returns the
  # rows it keeps, its notes and, when nothing is left, why.
  part_scored <- function(d, notes) {
    na_some <- tapply(d$correct, d$task, function(v) any(is.na(v)) && !all(is.na(v)))
    part <- names(which(na_some))
    if (length(part)) {
      notes <- c(notes, sprintf("%d task(s) scored on some seeds but not others were left out.",
                                length(part)))
      d <- d[!d$task %in% part, , drop = FALSE]
    }
    list(df = d, notes = notes, why = if (!nrow(d)) "scored")
  }
  by_seeds <- function(d) {
    notes <- character(0)
    tasks_left <- unique(d$task)
    seeds_left <- unique(d$seed)
    pair <- unique(data.frame(task = d$task, seed = d$seed, stringsAsFactors = FALSE))
    if (nrow(pair) != length(tasks_left) * length(seeds_left)) {
      n_tasks <- tapply(pair$task, as.character(pair$seed), length)
      keep <- seeds_left[n_tasks[as.character(seeds_left)] == length(tasks_left)]
      before <- nrow(d)
      d <- d[d$seed %in% keep, , drop = FALSE]
      if (!nrow(d)) return(list(df = d, notes = notes, why = "seeds"))
      notes <- c(notes, sprintf(paste0("%d run(s) on %d seed(s) that not every task has were ",
                                       "left out (seed %s): every task is compared on the ",
                                       "same seeds."), before - nrow(d),
                                length(seeds_left) - length(keep),
                                paste(setdiff(seeds_left, keep), collapse = ", ")))
    }
    # Only now is a task judged partly scored: a score missing on a seed
    # that was left out anyway does not cost the task its other runs.
    part_scored(d, notes)
  }
  by_tasks <- function(d) {
    # Every seed stays here, so a task is judged on all of its seeds first.
    res <- part_scored(d, character(0))
    d <- res$df
    notes <- res$notes
    if (!nrow(d)) return(res)
    tasks_left <- unique(d$task)
    seeds_left <- unique(d$seed)
    pair <- unique(data.frame(task = d$task, seed = d$seed, stringsAsFactors = FALSE))
    if (nrow(pair) != length(tasks_left) * length(seeds_left)) {
      n_seeds <- tapply(pair$seed, pair$task, length)
      keep <- tasks_left[n_seeds[tasks_left] == length(seeds_left)]
      before <- nrow(d)
      d <- d[d$task %in% keep, , drop = FALSE]
      if (!nrow(d)) return(list(df = d, notes = notes, why = "tasks"))
      notes <- c(notes, sprintf(paste0("%d run(s) on %d task(s) that lack some seed were left ",
                                       "out: every task is compared on the same seeds."),
                                before - nrow(d), length(tasks_left) - length(keep)))
    }
    list(df = d, notes = notes, why = NULL)
  }
  ways <- list(seeds = by_seeds, tasks = by_tasks)
  res <- ways[[balance]](df)
  if (!nrow(res$df)) {
    # Name the other choice only when it would leave a table.
    other <- setdiff(names(ways), balance)
    alt <- ways[[other]](df)$df
    hint <- if (nrow(alt)) {
      sprintf("`balance = \"%s\"` would keep %d task(s) on %d seed(s).", other,
              length(unique(alt$task)), length(unique(alt$seed)))
    } else {
      sprintf("`balance = \"%s\"` leaves nothing either.", other)
    }
    why <- switch(res$why,
      scored = "No task was scored on every seed, or on none, by every arm.",
      seeds = paste0("No seed was finished by every arm on every task, so no table has ",
                     "every seed on every task."),
      tasks = paste0("No task was finished by every arm on every seed, so no table has ",
                     "every seed on every task."))
    gr_abort(paste(why, hint), class = "hr_bad_bench")
  }
  df <- res$df
  notes <- c(notes, res$notes)
  num <- function(name) if (name %in% names(df)) exp_num(df[[name]]) else rep(NA_real_, nrow(df))
  chr <- function(name) if (name %in% names(df)) as.character(df[[name]]) else rep(NA_character_, nrow(df))
  status <- chr("status")
  cost <- exp_known_usd(df)
  # A runner may say why a run failed, in a `failure_kind` column; where it
  # does not, the run's status stands in for it.
  given <- chr("failure_kind")
  fk <- ifelse(df$correct %in% TRUE | is.na(df$correct), NA_character_,
               ifelse(!is.na(given), given,
                      ifelse(is.na(status) | status %in% c("passed", "submitted"), "wrong",
                             status)))
  out <- data.frame(cluster = exp_cluster_or_task(chr("cluster"), df$task),
                    item = df$task, arm = df$arm, run = df$seed, split = "test",
                    correct = df$correct, failure_kind = fk,
                    usd = ifelse(cost$known, cost$usd, NA_real_),
                    tokens_in = num("tokens_in"), tokens_out = num("tokens_out"),
                    tokens_cached = num("tokens_cached"),
                    tokens_reasoning = num("tokens_reasoning"), seconds = num("seconds"),
                    reportable = TRUE, stringsAsFactors = FALSE)
  # By text in an order every locale shares: hr_report() draws the clusters in row order.
  at <- function(v) if (is.character(v)) match(v, sort_radix(unique(v))) else v
  out <- out[order(at(out$cluster), at(out$item), match(out$arm, all_arms), out$run), , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "notes") <- notes
  out
}

#' Metrics of an experiment's runs, per arm
#'
#' Sums up an [hr_experiment()] per arm: how often runs succeeded and how
#' they ended, and what they used. Token savings do not turn into cost
#' savings one for one (cached and reasoning tokens are priced apart), so
#' tokens and dollars are both given.
#'
#' **Runs of unknown cost.** A run can have no known cost: `spent_usd` is
#' `NA` for a model without a price, or for a run whose runner did not know
#' it. Such a run is not a free run. `usd_unknown` counts them per group,
#' and with `unknown_usd = "leave_out"` (the default) the three cost columns
#' are taken over the runs of known cost only: `usd` is their total,
#' `usd_per_run` divides it by their count, and `usd_per_solved` divides it
#' by the solved runs among them. A group with no run of known cost has
#' `NA` in all three. `unknown_usd = "zero"` counts a run of unknown cost
#' as a run that cost nothing, as earlier versions did: `usd_per_run`
#' divides by every run and `usd_per_solved` by every solved run, so both
#' read lower than the truth; `usd_unknown` is still given.
#'
#' @param x An [hr_experiment()] or [hr_experiment_read()] result.
#' @param by The columns to group by; `"arm"` by default. A column whose values
#'   one of the computed columns below would replace, such as `usd` or `runs`,
#'   is refused.
#' @param unknown_usd How a run of unknown cost enters the cost columns:
#'   `"leave_out"` (the default) or `"zero"`. See above.
#' @return A data frame with one row per group and the columns `runs`,
#'   `solved` (the share of scored runs that are correct), `scored`, the
#'   count of each terminal state as `status_<state>`, the means of
#'   `steps`, `calls`, `seconds`, `tokens_in`, `tokens_out`,
#'   `tokens_cached`, `tokens_reasoning`, `patch_lines`, `rounds`,
#'   `compactions` and `denials` (`NA` when no run recorded one),
#'   `refusal_rate` (the share of runs with at least one refusal),
#'   `cap_hit_rate` (the share of runs a cap stopped, as `status =
#'   "budget"`), `usd` (total), `usd_per_run`, `usd_per_solved` (total
#'   over the runs solved; `NA` when none was) and `usd_unknown` (the count
#'   of runs of unknown cost). See above for how those runs are counted.
#' @seealso [hr_experiment()], [hr_experiment_report()],
#'   `vignette("experiments")`, section "Reading an experiment"
#' @family harness
#' @export
#' @examples
#' tasks <- list(t1 = list(), t2 = list())
#' runner <- function(arm, task, seed, run_dir) {
#'   list(correct = seed > 1, status = if (seed > 1) "passed" else "failed",
#'        spent_usd = 0.02, steps = 4L + seed, tokens_in = 900, tokens_out = 120)
#' }
#' ex <- hr_experiment(list(a = list()), tasks, runner, tempfile("exp-"), seeds = 1:3)
#' hr_experiment_metrics(ex)
hr_experiment_metrics <- function(x, by = "arm", unknown_usd = c("leave_out", "zero")) {
  plain_args()
  if (!is.data.frame(x) || !all(c("arm", "correct") %in% names(x))) {
    gr_abort("`x` must be an hr_experiment() result.", class = "gr_bad_setting")
  }
  if (!is.character(unknown_usd) || !length(unknown_usd) || anyNA(unknown_usd) ||
      !all(unknown_usd %in% c("leave_out", "zero"))) {
    gr_abort("`unknown_usd` must be \"leave_out\" or \"zero\".", class = "gr_bad_setting")
  }
  unknown_usd <- unknown_usd[[1]]
  df <- as.data.frame(unclass(x), stringsAsFactors = FALSE)
  if (!is.character(by) || anyNA(by)) {
    gr_abort("`by` must be column names.", class = "gr_bad_setting")
  }
  if (!all(by %in% names(df))) {
    gr_abort(sprintf("`by` names column(s) the results lack: %s.",
                     paste(setdiff(by, names(df)), collapse = ", ")), class = "gr_bad_setting")
  }
  # No `by` column is one group of every run.
  key <- if (length(by)) {
    # By position among the values, so a missing one is not the text "NA".
    do.call(paste, lapply(by, function(b) match(df[[b]], unique(df[[b]]))))
  } else rep("", nrow(df))
  groups <- unique(key)
  # Columns are read by their exact name: `$` would take `status_code` for a
  # missing `status`.
  states <- sort(unique(stats::na.omit(as.character(df[["status"]] %||% character(0)))))
  means <- c("steps", "calls", "seconds", "tokens_in", "tokens_out", "tokens_cached",
             "tokens_reasoning", "patch_lines", "rounds", "compactions", "denials")
  # A computed column would take the place of a group's own value of that name.
  # The mean of a group is that value, unless it is text that is no number.
  computed <- c("runs", "scored", "solved", "refusal_rate", "cap_hit_rate", "usd", "usd_per_run",
                "usd_per_solved", "usd_unknown", if (length(states)) paste0("status_", states))
  worded <- vapply(by, function(b) b %in% means && any(is.na(exp_num(df[[b]])) & !is.na(df[[b]])), NA)
  taken <- by[by %in% computed | worded]
  if (length(taken)) {
    gr_abort(sprintf(paste("`by` names column(s) this table computes itself: %s. Rename them in",
                           "`x` first."), paste(taken, collapse = ", ")), class = "gr_bad_setting")
  }
  num_mean <- function(d, col) {
    if (!col %in% names(d)) return(NA_real_)
    v <- exp_num(d[[col]])
    if (all(is.na(v))) NA_real_ else mean(v, na.rm = TRUE)
  }
  one_group <- function(d) {
    ok <- d[["correct"]]
    sc <- ok[!is.na(ok)]
    cost <- exp_known_usd(d)
    st <- as.character(d[["status"]])
    row <- d[1L, by, drop = FALSE]
    row$runs <- nrow(d)
    row$scored <- length(sc)
    row$solved <- if (length(sc)) mean(sc) else NA_real_
    for (s in states) row[[paste0("status_", s)]] <- sum(st %in% s)
    for (col in means) row[[col]] <- num_mean(d, col)
    row$refusal_rate <- if ("refusals" %in% names(d) && any(!is.na(d[["refusals"]]))) {
      mean(exp_num(d[["refusals"]]) > 0, na.rm = TRUE)
    } else NA_real_
    row$cap_hit_rate <- mean(st %in% "budget")
    # A run of unknown cost is not a free run. It is left out of the total
    # and of both denominators, and counted in `usd_unknown`; "zero" keeps
    # it in the denominators, as earlier versions did.
    known <- cost$known
    counted <- if (unknown_usd == "zero") rep(TRUE, nrow(d)) else known
    has_usd <- "spent_usd" %in% names(d) && any(counted)
    usd <- if (has_usd) sum(cost$usd[known]) else NA_real_
    solved_n <- sum(ok[counted] %in% TRUE)
    row$usd <- usd
    row$usd_per_run <- if (has_usd) usd / sum(counted) else NA_real_
    row$usd_per_solved <- if (has_usd && solved_n > 0) usd / solved_n else NA_real_
    row$usd_unknown <- sum(!known)
    row
  }
  # No run at all: the same columns, no rows.
  if (!length(groups)) return(one_group(df)[0L, , drop = FALSE])
  out <- do.call(rbind, lapply(groups, function(g) one_group(df[key == g, , drop = FALSE])))
  rownames(out) <- NULL
  out
}

#' What the caps did in each arm's runs: how many runs a cap stopped, how
#' many ran with a cap off or unable to act, and which caps. Runs that
#' record no `caps_off` (another runner's) count as none.
#' @noRd
exp_caps <- function(d) {
  col <- function(nm) if (nm %in% names(d)) d[[nm]] else rep(NA, nrow(d))
  off <- as.character(col("caps_off"))
  off[is.na(off)] <- ""
  stopped <- as.character(col("status")) %in% "budget"
  hit <- as.character(col("cap_hit"))
  blind <- as.character(col("usd_cap_unenforced")) %in% "TRUE"
  arm <- as.character(d[["arm"]])
  words <- function(v, sep = NULL) {
    v <- v[!is.na(v) & nzchar(v)]
    if (!is.null(sep)) v <- as.character(unlist(strsplit(v, sep, fixed = TRUE)))
    paste(sort(unique(v), method = "radix"), collapse = ", ")
  }
  out <- do.call(rbind, lapply(unique(arm), function(a) {
    i <- arm == a
    data.frame(arm = a, runs = sum(i), capped = sum(stopped & i), capped_by = words(hit[stopped & i]),
               caps_off_runs = sum(nzchar(off) & i), caps_off = words(off[i], ";"),
               usd_cap_unenforced = sum(blind & i), stringsAsFactors = FALSE)
  }))
  rownames(out) <- NULL
  out
}

#' exp_caps() in words, one line for each arm with something to say.
#' `capped` is what was done with the runs a cap stopped: only "as_scored"
#' leaves them their own score.
#' @noRd
exp_caps_notes <- function(caps, capped = "as_scored") {
  unlist(lapply(seq_len(NROW(caps)), function(i) {
    r <- caps[i, ]
    c(if (r$capped > 0L) {
      sprintf("Arm %s: a cap%s stopped %d of %d run(s)%s.", r$arm,
              if (nzchar(r$capped_by)) paste0(" (", r$capped_by, ")") else "", r$capped, r$runs,
              switch(capped,
                as_scored = paste0(". They are scored on what they had done by then, so part of ",
                                   "a difference may be the cap"),
                wrong = ", so part of a difference may be the cap",
                ""))
    }, if (r$caps_off_runs > 0L) {
      sprintf("Arm %s: %d of %d run(s) had no limit on %s%s.", r$arm, r$caps_off_runs, r$runs,
              r$caps_off, if (r$usd_cap_unenforced > 0L) {
                sprintf(" (in %d, the model has no price, so the dollar cap could not act)",
                        r$usd_cap_unenforced)
              } else "")
    })
  }), use.names = FALSE)
}

#' The cost of each run of `d`, and which runs have a known one. A cost is
#' known when `spent_usd` is a finite number that is not negative; the
#' column is read by its exact name, and a frame without it has no known
#' cost.
#' @noRd
exp_known_usd <- function(d) {
  v <- if ("spent_usd" %in% names(d)) d[["spent_usd"]] else rep(NA_real_, nrow(d))
  usd <- exp_num(v)
  list(usd = usd, known = is.finite(usd) & usd >= 0)
}

#' The cost a runner gave, as one number, or as text that is one. Anything
#' else, two figures too, is a cost nobody knows: NA.
#' @noRd
exp_given_usd <- function(usd) {
  usd <- if (is.atomic(usd) && length(usd) == 1L) exp_num(usd) else NA_real_
  if (is.finite(usd) && usd >= 0) usd else NA_real_
}

#' A column as numbers. A factor is read by its labels, not its level codes,
#' and text that is no number is NA.
#' @noRd
exp_num <- function(v) {
  if (is.factor(v)) v <- as.character(v)
  suppressWarnings(as.numeric(int64_numbers(v)))
}

#' The hash an arm is recorded under: its configuration hash for an
#' hr_config, with the code the configuration only names when it names any (the
#' tool kind says what that is), its own hash for an hr_arm, its content hash
#' otherwise. An hr_arm holds a closure, whose content hash differs between
#' sessions, so a restarted experiment was refused as changed; its own hash is
#' stable. So is that of any other arm, whose closures are hashed as
#' exp_arm_value() has them.
#' @noRd
exp_arm_hash <- function(arm) {
  if (inherits(arm, "hr_config")) {
    code_of <- hr_kinds()[["tool"]][["config_code"]]
    code <- if (is.function(code_of)) code_of(arm$values)
    hash <- hr_config_hash(arm)
    return(if (is.null(code)) hash else hr_hash(list(config = hash, code = code)))
  }
  if (inherits(arm, "hr_arm") && is_nonblank(arm[["hash"]])) return(arm_hash_carried(arm))
  hr_hash(exp_arm_value(arm))
}

#' An arm with each function in it that has an unnamed environment replaced by
#' its code and the values it reads: hr_hash() writes the address of such an
#' environment, which is another one in every session. A function of a package
#' or of the workspace is left as it is, and so is the hash of an arm that
#' holds no other. What the code of the arm writes (`top`, the whole arm) is no
#' value of it. A value whose attributes hr_hash() does not look at is given with
#' them (fp_attributes()).
#' @noRd
exp_arm_value <- function(x, top = x) {
  force(top)
  if (is.function(x)) {
    env <- environment(x)
    if (is.null(env) || nzchar(environmentName(env))) return(x)
    return(fn_fingerprint(x, values = TRUE, follow = TRUE, visited = fp_visit(top)))
  }
  more <- fp_attributes(x)
  if (!is.list(x)) return(fp_with_attributes(x, more))
  cls <- oldClass(x)
  x <- unclass(x)
  for (i in which(vapply(x, function(v) is.function(v) || is.list(v) || !is.null(attributes(v)),
                         logical(1)))) {
    x[[i]] <- exp_arm_value(x[[i]], top)
  }
  class(x) <- cls
  fp_with_attributes(x, more)
}

#' Refuses an arm that repeats an earlier one unless `reruns` names it, and
#' an arm in `reruns` that repeats nothing.
#' @noRd
exp_check_reruns <- function(arm_hash, reruns) {
  if (!is.null(reruns) && (!is.character(reruns) || anyNA(reruns) ||
                           !all(reruns %in% names(arm_hash)))) {
    gr_abort("`reruns` must be NULL or names of arms in `arms`.", class = "gr_bad_setting")
  }
  for (i in seq_along(arm_hash)) {
    nm <- names(arm_hash)[i]
    earlier <- names(arm_hash)[seq_len(i - 1L)][arm_hash[seq_len(i - 1L)] == arm_hash[[i]]]
    if (length(earlier) && !nm %in% reruns) {
      gr_abort(sprintf(paste("Arm '%s' has the same configuration as arm '%s', so it would",
                             "measure rerun noise, not a setting. Change it, or name it in",
                             "`reruns` if a rerun is meant."), nm, earlier[1]),
               class = c("hr_experiment_duplicate_arm", "gr_bad_setting"))
    }
    if (!length(earlier) && nm %in% reruns) {
      gr_abort(sprintf("Arm '%s' is named in `reruns` but repeats no earlier arm.", nm),
               class = c("hr_experiment_duplicate_arm", "gr_bad_setting"))
    }
  }
  invisible(TRUE)
}

#' The checks hr_experiment() and its preview share, so that a preview does
#' not price a design the experiment refuses.
#' @noRd
exp_check_arms <- function(arms) {
  if (!is.list(arms) || !length(arms) || is.null(names(arms)) || any(!nzchar(names(arms))) ||
      anyDuplicated(names(arms))) {
    gr_abort("`arms` must be a named list of arm configurations with unique names.",
             class = "gr_bad_setting")
  }
  exp_check_name(names(arms), "arm names")
}

#' @noRd
exp_check_design <- function(seeds, max_usd, run_usd, workers) {
  # A seed beyond the integer range would become NA.
  if (!is.numeric(seeds) || !length(seeds) || anyNA(seeds) || any(!is.finite(seeds)) ||
      any(seeds != round(seeds)) || any(abs(seeds) > .Machine$integer.max) ||
      anyDuplicated(seeds)) {
    gr_abort("`seeds` must be distinct whole numbers.", class = "gr_bad_setting")
  }
  # Several figures are one for each task: see exp_check_run_usd().
  usd <- list(max_usd = max_usd, run_usd = if (length(run_usd) != 1L && is.numeric(run_usd)) NULL else run_usd)
  for (nm in names(usd)) {
    v <- usd[[nm]]
    if (!is.null(v) && (!is.numeric(v) || length(v) != 1L || is.na(v) || v <= 0)) {
      gr_abort(sprintf("`%s` must be NULL or one positive number.", nm), class = "gr_bad_setting")
    }
  }
  if (!is.numeric(workers) || length(workers) != 1L || is.na(workers) || workers < 1 ||
      workers != round(workers)) {
    gr_abort("`workers` must be one whole number, at least 1.", class = "gr_bad_setting")
  }
  if (workers > 4) {
    gr_abort("`workers` above 4 is refused: each run may start its own container.",
             class = "gr_bad_setting")
  }
  invisible(NULL)
}

#' Check a `run_usd` of several figures: one for every task, by its id. One for
#' a task that is not there is let be, since a call may take some of the tasks.
#' @noRd
exp_check_run_usd <- function(run_usd, tasks) {
  if (is.null(run_usd) || length(run_usd) == 1L) return(invisible(NULL))
  ids <- names(run_usd)
  if (!is.numeric(run_usd) || !length(run_usd) || anyNA(run_usd) || any(run_usd <= 0) || is.null(ids) ||
      anyDuplicated(ids) || !all(tasks %in% ids)) {
    gr_abort(paste("`run_usd` must be NULL, one positive number, or one positive number for each task,",
                   "named by task id."), class = "gr_bad_setting")
  }
  invisible(NULL)
}

#' The most a run of each of these tasks may cost, or NULL when that is not known.
#' @noRd
exp_run_usd <- function(run_usd, task) {
  if (length(run_usd) > 1L) unname(run_usd[match(task, names(run_usd))]) else run_usd
}

#' Names usable as folder names. A file system takes 255 bytes at most.
#' @noRd
exp_check_name <- function(x, what) {
  if (any(x %in% c(".", "..")) || any(!grepl("^[A-Za-z0-9_.-]+$", x))) {
    arg <- switch(what, "arm names" = "arms", "task ids" = "tasks")
    gr_abort(paste0(sprintf("The %s must use only letters, digits, '.', '_' and '-'.", what), if (!is.null(arg)) {
      sprintf(" Give these instead: names(%s) <- c(%s)", arg, paste0("\"", exp_plain_names(x), "\"", collapse = ", "))
    }), class = "gr_bad_setting")
  }
  if (any(nchar(x, "bytes") > 255L)) {
    long <- x[nchar(x, "bytes") > 255L][1L]
    gr_abort(sprintf(paste("The %s name folders, so each may have 255 characters at most; '%s...' has %d."),
                     what, substr(long, 1L, 40L), nchar(long, "bytes")), class = "gr_bad_setting")
  }
  invisible(x)
}

#' `x` as names exp_check_name() and exp_check_case() take, each as near to the
#' one given as can be: those of hr_sweep() have ':', '=' and ','.
#' @noRd
exp_plain_names <- function(x) {
  # useBytes: a name in another encoding stops the pattern in a C locale.
  out <- gsub("^-|-$", "", gsub("[^A-Za-z0-9_.-]+", "-", x, useBytes = TRUE), useBytes = TRUE)
  out <- substr(out, 1L, 240L)
  out[!nzchar(out) | out %in% c(".", "..")] <- "x"
  low <- function(v) chartr(paste(LETTERS, collapse = ""), paste(letters, collapse = ""), v)
  # A name that was right stays; of the others that are alike, each gets a number.
  for (i in which(out != x)) {
    base <- out[i]
    k <- 1L
    while (low(out[i]) %in% low(out[-i])) {
      k <- k + 1L
      out[i] <- paste0(base, "-", k)
    }
  }
  out
}

#' Refuse arm names or task ids that differ only in case, from one another or
#' from one the experiment has on record: they name the runs' folders, and a
#' disk that does not tell upper from lower case would give two runs one. Two
#' that are both on record, in the file `manifest`, only warn.
#' @noRd
exp_check_case <- function(arms, tasks, manifest = NULL) {
  old <- if (!is.null(manifest) && file.exists(manifest)) exp_manifest_read(manifest)
  one <- function(now, had, what) {
    all <- unique(c(had, now))
    # The names are ASCII, and tolower() is another in a Turkish locale.
    low <- chartr(paste(LETTERS, collapse = ""), paste(letters, collapse = ""), all)
    clash <- function(x) low %in% low[duplicated(low)] & all %in% x
    for (l in unique(low[clash(now)])) {
      both <- all[low == l]
      msg <- sprintf(paste("The %s %s differ only in case, so on macOS and Windows their runs would",
                           "share one folder."), what,
                     paste0("'", both, "'", collapse = " and "))
      if (!all(both %in% had)) {
        gr_abort(paste(msg, "Give each another name."), class = "gr_bad_setting")
      }
      gr_warn(msg, class = "hr_experiment_case")
    }
  }
  one(arms, names(old[["arms"]]), "arm names")
  one(tasks, as.character(unlist(old[["tasks"]])), "task ids")
  invisible(NULL)
}

#' The tasks as a named list, by name or by each task's `id`.
#' @noRd
exp_tasks <- function(tasks) {
  if (!is.list(tasks) || !length(tasks)) {
    gr_abort("`tasks` must be a non-empty list of tasks.", class = "gr_bad_setting")
  }
  ids <- names(tasks)
  if (is.null(ids) || any(!nzchar(ids))) {
    ids <- vapply(tasks, function(t) {
      # By exact name: `$` would take `idx` for a missing `id`.
      id <- if (is.list(t)) t[["id"]] else NULL
      if (is.character(id) && length(id) == 1L && !is.na(id)) id else NA_character_
    }, character(1))
    if (anyNA(ids)) {
      gr_abort("Each task needs an id: name the list, or give each task an `id`.",
               class = "gr_bad_setting")
    }
    names(tasks) <- ids
  }
  if (anyDuplicated(names(tasks))) gr_abort("Task ids must be unique.", class = "gr_bad_setting")
  exp_check_name(names(tasks), "task ids")
  tasks
}

#' One of a task's own fields as text: a number, a factor or a date is written
#' out. NULL when the task has no such field, or not one value in it. By exact
#' name: `$` would take `cluster_id` for a missing `cluster`.
#' @noRd
exp_task_field <- function(task, name) {
  v <- if (is.list(task)) task[[name]]
  if (is.null(v) || !is.atomic(v) || length(v) != 1L || is.na(v)) NULL else plain_id_text(v)
}

#' A task's tags as text, or NULL.
#' @noRd
exp_task_tags <- function(task) {
  tags <- if (is.list(task)) task[["tags"]]
  if (is.atomic(tags) && length(tags)) plain_id_text(tags)
}

#' Refuses an arm or a task that holds a field twice, as c(base, list(effort =
#' "high")) does: `$` reads the first, so the later one changes nothing. Only
#' the fields themselves are looked at: a list inside, such as example turns,
#' may repeat a name. hr_config() and hr_arm() check their own. A folder that
#' has `started` with one only warns: without the repeat its hash is another.
#' @noRd
exp_check_repeats <- function(arms, tasks, started = FALSE) {
  one <- function(x, what) {
    for (id in names(x)) {
      v <- x[[id]]
      if (!is.list(v) || inherits(v, c("hr_config", "hr_arm"))) next
      tryCatch(refuse_repeats(v, sprintf("in %s '%s'", what, id)), gr_bad_setting = function(e) {
        if (!started) stop(e)
        gr_warn(paste(sub("; give each once.", ".", conditionMessage(e), fixed = TRUE),
                      "The first value is the one that is used."), class = "hr_experiment_repeats")
      })
    }
  }
  one(arms, "arm")
  one(tasks, "task")
  invisible(NULL)
}

#' Refuses a `cluster` that is not one value: the tasks would count as
#' unrelated. A folder that has `started` with one only warns, as below.
#' @noRd
exp_check_clusters <- function(tasks, started = FALSE) {
  bad <- names(tasks)[vapply(tasks, function(t) {
    v <- if (is.list(t)) t[["cluster"]]
    length(v) > 0L && (!is.atomic(v) || length(v) != 1L)
  }, NA)]
  if (!length(bad)) return(invisible(NULL))
  msg <- sprintf("Task '%s' has a `cluster` that is not one value.", bad[1L])
  if (!started) gr_abort(paste(msg, "Give one string or number."), class = "gr_bad_setting")
  gr_warn(paste(msg, "It is left out, and the task counts as a cluster of its own."),
          class = "hr_experiment_clusters")
}

#' What a run's record says of its task beside the cluster.
#' @noRd
.EXP_TASK_FIELDS <- c("tags", "family", "size", "split")

#' A field of a task as a record holds it, or NULL: its tags are one string,
#' "a;b".
#' @noRd
exp_recorded_field <- function(task, name) {
  if (!identical(name, "tags")) return(exp_task_field(task, name))
  tags <- exp_task_tags(task)
  if (length(tags) && !anyNA(tags)) paste(sort_radix(unique(tags)), collapse = ";")
}

#' The fields of tasks that rows in `done` lack or name otherwise, for
#' experiment.json: a list by field, then by task. An earlier version left out
#' a field that was not text, and recorded the task's own id for its cluster, or
#' for a task that carries `hr_hash_was` what that version put in its place.
#' exp_fill_fields() puts such rows right. `same` says which tasks are the
#' work first recorded: in another one only a field that is not text is taken
#' for left out. `old` is the list recorded so far. A task in it has the
#' cluster it has now, since a task has one; its other fields stay, so a run
#' keeps the split it was first given.
#' @noRd
exp_fields_given <- function(tasks, done, same, old = NULL) {
  out <- lapply(stats::setNames(nm = c("cluster", .EXP_TASK_FIELDS)), function(field) {
    is_cluster <- identical(field, "cluster")
    was <- as.list(old[[field]])
    held <- if (field %in% names(done)) as.character(done[[field]]) else rep(NA_character_, nrow(done))
    held <- split(held, done$task)
    for (id in names(tasks)) {
      listed <- id %in% names(was)
      if (listed && !is_cluster) next
      now <- exp_recorded_field(tasks[[id]], field)
      left_out <- !is.null(now) && !is.character(tasks[[id]][[field]])
      if (is_cluster) now <- now %||% id
      if (is.null(now)) next
      off <- if (is_cluster) !held[[id]] %in% now else is.na(held[[id]])
      if (listed || (any(off) && (left_out || same[[id]]))) was[[id]] <- now
    }
    was
  })
  Filter(length, out)
}

#' Rows of results.jsonl with the fields exp_fields_given() listed: the
#' cluster in every row of its task, another field in the rows that lack it.
#' @noRd
exp_fill_fields <- function(rows, fields) {
  if (!length(fields)) return(rows)
  lapply(rows, function(r) {
    for (field in names(fields)) {
      v <- if (is_nonblank(r[["task"]])) fields[[field]][[r[["task"]]]]
      if (!is.null(v) && (identical(field, "cluster") || is.null(r[[field]]))) r[[field]] <- v
    }
    r
  })
}

#' Refuses a tag that would be read back as two, since a record joins a
#' task's tags with ";". A folder that has `started` with such a tag only
#' warns: the tag is part of the task's hash, so it cannot be mended there.
#' @noRd
exp_check_tags <- function(tasks, started = FALSE) {
  bad <- names(tasks)[vapply(tasks, function(t) {
    any(grepl(";", exp_task_tags(t), fixed = TRUE))
  }, NA)]
  if (!length(bad)) return(invisible(NULL))
  msg <- sprintf(paste0("Task '%s' has a tag with a \";\" in it, which hr_findings() reads as ",
                        "several tags. Give each tag its own element of `tags`."), bad[1L])
  if (!started) gr_abort(msg, class = "gr_bad_setting")
  gr_warn(msg, class = "hr_experiment_tags")
}

#' A task class may require a file checksum even for a custom runner.
#' @noRd
exp_input_md5 <- function(task) UseMethod("exp_input_md5")

#' @export
exp_input_md5.default <- function(task) attr(task, "hr_input_md5", exact = TRUE)

#' Check file inputs once per distinct path, including tasks that have
#' supplied their own hash. An edit invalidates the task itself before
#' there is a current hash to compare with an earlier manifest.
#' @noRd
exp_check_inputs <- function(tasks) {
  files <- lapply(tasks, exp_input_md5)
  keep <- !vapply(files, is.null, logical(1))
  if (!any(keep)) return(invisible(NULL))
  paths <- vapply(which(keep), function(i) {
    x <- files[[i]]
    task <- tasks[[i]]
    if (!is.character(x) || length(x) != 1L || !is_nonblank(names(x)) ||
        !is.list(task) || !is_nonblank(task[[names(x)]])) {
      gr_abort(sprintf("Task '%s' needs one file field named by `hr_input_md5`.", names(tasks)[i]),
               class = "gr_bad_setting")
    }
    as.character(task[[names(x)]])
  }, character(1))
  files <- files[keep]
  unique_paths <- unique(unname(paths))
  current <- unname(tools::md5sum(unique_paths))[match(paths, unique_paths)]
  expected <- vapply(files, function(x) x[[1L]], character(1))
  changed <- is.na(current) | is.na(expected) | current != expected
  if (any(changed)) {
    gr_abort(sprintf(paste("The input file for task '%s' changed or is unavailable.",
                            "Rebuild the tasks from the current files."), names(files)[which(changed)[1L]]),
             class = "hr_experiment_changed")
  }
  invisible(NULL)
}

#' The hash a task is recorded under: its content, with a function in it
#' as its code and an environment as a placeholder, so the hash is the same
#' in another session. A task that carries its own `hash`, one non-blank
#' string, is recorded under that, as an hr_arm is under its own: it is how
#' a task that holds something that differs between sessions (a path) says
#' what it is.
#' @noRd
exp_task_hash <- function(task) {
  if (is.list(task) && is_nonblank(task[["hash"]])) return(as.character(task[["hash"]]))
  input <- exp_input_md5(task)
  value <- fingerprint_value(task)
  if (!is.null(input)) value <- list(task = value, input = input)
  hr_hash(value)
}

#' Write experiment.json the first time; check the arms' and the tasks'
#' hashes after. `tasks_changed` is what a changed task does: "error",
#' "warning" or "ignore". The hash first recorded for a task is kept. A
#' manifest written before task hashes were kept gets them now, so its
#' tasks are checked from this call on. A hash an earlier version made for the
#' same arm or task is accepted, and stays. A new arm that repeats one with such
#' a hash is recorded under it too, so that the two still read as one
#' configuration. When the arm it repeats is not in this call, nothing says that
#' it does: the hashes an earlier version gave it go in `arm_hashes_before`, for
#' a report that is told which arm is the rerun, and for an arm object that
#' version made. `given` is the tasks before their 64-bit integers were made
#' ordinary numbers, when there were any: an earlier version recorded the hash of
#' those.
#' @noRd
exp_manifest <- function(dir, arm_hash, tasks, seeds, tasks_changed = "error",
                         setup = NULL, changed = "error", contrasts = NULL, done,
                         given = NULL) {
  f <- file.path(dir, "experiment.json")
  old <- if (file.exists(f)) exp_manifest_read(f) else NULL
  if (!is.null(old)) {
    for (a in intersect(names(old[["arms"]]), names(arm_hash))) {
      if (!hash_same(arm_hash[[a]], old[["arms"]][[a]]) &&
          !arm_hash[[a]] %in% unlist(old[["arm_hashes_before"]][[a]])) {
        gr_abort(sprintf(paste0("Arm '%s' has changed since the experiment in '%s' started ",
                                "(hash %s, now %s). Give the changed arm a new name, or use a ",
                                "new folder."), a, dir, substr(old[["arms"]][[a]], 1, 12),
                         substr(arm_hash[[a]], 1, 12)), class = "hr_experiment_changed")
      }
    }
  }
  for (a in setdiff(names(arm_hash), names(old[["arms"]]))) {
    twin <- intersect(names(arm_hash)[arm_hash == arm_hash[[a]]], names(old[["arms"]]))
    if (length(twin)) arm_hash[[a]] <- old[["arms"]][[twin[1L]]]
  }
  task_hash <- vapply(tasks, exp_task_hash, character(1))
  old_th <- if (is.list(old[["task_hashes"]])) old[["task_hashes"]] else list()
  # A task may carry the hash an earlier version gave the same work.
  same_task <- function(t, h) {
    any(h %in% c(attr(tasks[[t]], "hr_hash_was", exact = TRUE), attr(given[[t]], "hr_hash_was", exact = TRUE))) ||
      hash_same(task_hash[[t]], h) || (!is.null(given) && hash_same(exp_task_hash(given[[t]]), h))
  }
  if (!identical(tasks_changed, "ignore")) {
    for (t in intersect(names(old_th), names(task_hash))) {
      if (same_task(t, old_th[[t]])) next
      msg <- sprintf(paste0("Task '%s' has changed since the experiment in '%s' first ran it ",
                            "(hash %s, now %s), so runs before and after would be paired as ",
                            "the same work. Give the changed task a new id, or use a new ",
                            "folder; `tasks_changed` relaxes this check."), t, dir,
                     substr(as.character(old_th[[t]]), 1, 12), substr(task_hash[[t]], 1, 12))
      if (identical(tasks_changed, "warning")) {
        gr_warn(msg, class = "hr_experiment_task_changed")
      } else {
        gr_abort(msg, class = "hr_experiment_changed")
      }
    }
  }
  task_hashes <- c(old_th, as.list(task_hash[setdiff(names(task_hash), names(old_th))]))
  arms <- c(old[["arms"]], as.list(arm_hash[setdiff(names(arm_hash), names(old[["arms"]]))]))
  task_ids <- unique(c(unlist(old[["tasks"]]), names(tasks)))
  seeds <- sort(unique(c(unlist(old[["seeds"]]), seeds)))
  mf <- list(created = old[["created"]] %||% format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
             arms = arms, tasks = as.list(task_ids), task_hashes = task_hashes,
             seeds = as.list(as.integer(seeds)))
  before <- lapply(arm_hash[setdiff(names(arm_hash), names(old[["arms"]]))], function(h) as.list(hash_earlier(h)))
  before <- c(old[["arm_hashes_before"]], Filter(length, before))
  if (length(before)) mf$arm_hashes_before <- before
  same <- vapply(names(tasks), function(t) same_task(t, task_hashes[[t]]), NA)
  fields <- exp_fields_given(tasks, done, same, old[["task_fields"]])
  if (length(fields)) mf$task_fields <- fields
  mf <- c(mf, exp_setup_merge(old, setup, changed, dir, nrow(done)))
  results <- file.path(dir, "results.jsonl")
  mf$contrasts <- exp_contrasts_merge(old[["contrasts"]], contrasts, names(arms),
                                      file.exists(results) && file.size(results) > 0)
  write_text_atomic(as.character(jsonlite::toJSON(label_utf8_deep(mf), auto_unbox = TRUE, pretty = TRUE,
                                                  digits = NA)), f)
  invisible(mf)
}

#' experiment.json as a list. Its amounts are text, which an earlier version
#' wrote as "0,5" in a session with `options(OutDec = ",")`; they come back
#' with a decimal point.
#' @noRd
exp_manifest_read <- function(path) {
  mf <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  if (is.list(mf[["budget"]]) && length(mf[["budget"]])) {
    mf$budget <- rapply(mf[["budget"]], exp_point, classes = "character", how = "replace")
  }
  mf
}

#' Text that holds numbers, one or several joined by ", ", with each decimal
#' comma made a point: "0,5, 1" gives "0.5, 1".
#' @noRd
exp_point <- function(x) {
  gsub("(^|, )(-?[0-9]+),([0-9]+(e[+-][0-9]+)?)(?=, |$)", "\\1\\2.\\3", x, perl = TRUE)
}

#' Whether a recorded setting is the one given now. An earlier version wrote
#' numbers as the session's `OutDec` and `scipen` had them, so "0,5" is 0.5
#' and "100000" is "1e+05". Two texts that both lack an exponent are compared
#' as text: a version "1.10" is not "1.1".
#' @noRd
exp_same_setting <- function(old, now) {
  if (identical(old, now)) return(TRUE)
  if (!is.character(old) || !is.character(now) || anyNA(c(old, now))) return(FALSE)
  old <- exp_point(old)
  if (identical(old, now)) return(TRUE)
  a <- strsplit(old, ", ", fixed = TRUE)[[1L]]
  b <- strsplit(now, ", ", fixed = TRUE)[[1L]]
  number <- "^-?[0-9]+([.][0-9]+)?(e[+-][0-9]+)?$"
  length(a) == length(b) && all(grepl(number, c(a, b))) &&
    any(grepl("e", a)) != any(grepl("e", b)) && all(as.numeric(a) == as.numeric(b))
}

#' The cluster of each run, and its task where the cluster is missing or
#' blank, as in a file that was written with NA as "". NULL, for a table
#' with no such column, gives the tasks.
#' @noRd
exp_cluster_or_task <- function(cluster, task) {
  if (is.null(cluster)) return(as.character(task))
  cluster <- as.character(cluster)
  ifelse(is.na(cluster) | !nzchar(trimws(cluster)), as.character(task), cluster)
}

# Session options that do not decide what a run does. The others are
# recorded when set, and `.hr_exp_free_options` are recorded but may change:
# they are limits, which a person raises to finish a study.
.hr_exp_quiet_options <- c("verbose", "parallel", "workers", "cache_dir", "actor",
                           "price_max_age_days")
.hr_exp_free_options <- c("max_cost_usd", "max_calls", "max_tokens_total", "reserve_calls",
                          "reserve_usd")

#' What an experiment's results rest on besides its arms and tasks, as plain
#' text, so it compares the same after a trip through the file.
#' @noRd
exp_setup <- function(arms, runner, max_usd, run_usd, workers, reruns) {
  details <- attr(runner, "details", exact = TRUE)
  if (!is.list(details)) details <- list()
  settings <- lapply(Filter(function(a) inherits(a, "hr_config"), arms), function(a) {
    d <- config_diff(hr_config(a$profile), a)
    c(list(profile = a$profile), as.list(stats::setNames(d$b, d$setting)))
  })
  shown <- exp_plain(details)
  # What an earlier version wrote for an entry that is masked now. It is
  # compared with the folder's and never written.
  plain <- exp_plain(details, mask = FALSE)
  plain <- plain[!vapply(names(plain), function(n) identical(plain[[n]], shown[[n]]), logical(1))]
  # Marked as UTF-8, to compare with what experiment.json gives back.
  label_utf8_deep(list(
    free = as.character(attr(runner, "details_free", exact = TRUE)),
    free_options = as.character(attr(runner, "options_free", exact = TRUE)),
    plain = plain,
    arm_settings = settings,
    runner = shown,
    # With a figure for each task, `run_usd` is the largest.
    budget = c(exp_plain(list(max_usd = max_usd, run_usd = if (length(run_usd)) max(run_usd),
                              workers = workers)),
               if (length(run_usd) > 1L) {
                 list(run_usd_by_task = lapply(as.list(run_usd), function(v) {
                   with_plain_numbers(format(v, digits = 15))
                 }))
               }),
    reruns = as.list(as.character(reruns)),
    harnessr = as.character(utils::packageVersion("harnessr")),
    r = as.character(getRversion()),
    options = hr_options_changed()))
}

#' A named list as single strings. A client becomes three entries, its
#' model, API and host, and a fourth, the hash of its `extra_body`, when it has
#' one; anything else that is not a plain value is recorded
#' by its class. A credential in it is masked (see exp_mask()).
#' @noRd
exp_plain <- function(x, mask = TRUE) {
  out <- list()
  for (n in names(x)) {
    v <- x[[n]]
    if (is.null(v)) next
    if (inherits(v, "gr_client")) {
      out[[paste0(n, "_model")]] <- as_chr1(v[["model", exact = TRUE]], "")
      out[[paste0(n, "_api")]] <- as_chr1(v[["api", exact = TRUE]], class(v)[1])
      out[[paste0(n, "_host")]] <- exp_url_host(v[["base_url", exact = TRUE]])
      out[[paste0(n, "_extra_body")]] <- client_extra_hash(v)$extra_body
    } else {
      if (mask) v <- exp_mask(n, v)
      out[[n]] <- if (is.atomic(v)) paste(with_plain_numbers(format(v, digits = 15, trim = TRUE)),
                                              collapse = ", ")
                  else if (is.function(v)) "a function" else class(v)[1]
    }
  }
  out
}

#' Which names say that the text under them is a credential: those whose last
#' word is one, so `api_key` and `authToken` do, and `max_tokens` and
#' `key_metric` do not.
#' @noRd
exp_secret_name <- function(x) {
  x <- tolower(gsub("([a-z0-9])([A-Z])", "\\1_\\2", x))
  grepl(paste0("(^|[^a-z])((api|access|auth)?(key|token)|api[^a-z]?keys|secrets?|passwords?|",
               "passwd|authorization|credentials?)[^a-z]*$"), x)
}

#' The value `v` of the entry `name`, with no credential in it: headers by
#' their names, the marker for text whose name, or whose element's name, says
#' it is one, and any other text as mask_secrets() leaves it.
#' @noRd
exp_mask <- function(name, v) {
  if (is.factor(v)) v <- stats::setNames(as.character(v), names(v))
  if (grepl("(^|[^a-z])headers?$", tolower(gsub("([a-z0-9])([A-Z])", "\\1_\\2", name)))) {
    if (is.atomic(v) || is.list(v)) {
      return(if (is.null(names(v))) .hr_secret_marker else paste(names(v), collapse = ", "))
    }
  }
  if (!is.character(v)) return(v)
  if (exp_secret_name(name)) return(.hr_secret_marker)
  if (!is.null(names(v))) v[exp_secret_name(names(v))] <- .hr_secret_marker
  exp_mask_text(v)
}

#' Text without the credentials of this session or anything shaped like one.
#' @noRd
exp_mask_text <- function(v) {
  mask_secrets(v, c(outbound_secret_values(), as_chr1(getOption("harnessr.api_key"), "")))$text
}

#' The runner details of a folder as this version would have written them. An
#' earlier version wrote a credential as it was. `now` is what is recorded
#' now, and `plain` what that version would write for the entries masked now.
#' @noRd
exp_mask_old <- function(old, now, plain) {
  for (n in names(old)) {
    v <- old[[n]]
    if (!is.character(v) || identical(v, now[[n]])) next
    old[[n]] <- if (identical(v, plain[[n]])) now[[n]]
                else if (n %in% names(plain) || exp_secret_name(n)) .hr_secret_marker
                else exp_mask_text(v)
  }
  old
}

#' The host of a URL, without a user, password, path or query.
#' @noRd
exp_url_host <- function(url) {
  url <- as_chr1(url, "")
  sub("^.*@", "", sub("[/?#].*$", "", sub("^[A-Za-z][A-Za-z0-9+.-]*://", "", url)))
}

#' One session option as it is recorded: headers by name, an address by its
#' host.
#' @noRd
exp_plain_option <- function(name, value) {
  if (identical(name, "api_headers")) value <- names(value)
  if (identical(name, "api_base")) value <- exp_url_host(value)
  if (is.null(value)) "NULL" else exp_plain(list(v = value))$v
}

#' The setup fields of the manifest: those of this call, checked against the
#' last recorded ones when runs have been written under them. A difference
#' that is let through is added to `changes`. `rows` is how many runs
#' `results.jsonl` holds.
#' @noRd
exp_setup_merge <- function(old, setup, changed, dir, rows = 0L) {
  if (is.null(setup)) return(old[intersect(names(old), c("arm_settings", "runner", "budget",
                                                         "reruns", "harnessr", "r", "options",
                                                         "changes"))])
  # Runner details that may change, such as a cap worked out from the budget.
  # And session options its runs do not use.
  free <- c(sprintf("runner %s", setup$free), sprintf("option %s", setup$free_options))
  setup$free <- setup$free_options <- NULL
  old$runner <- exp_mask_old(old[["runner"]], setup$runner, setup$plain)
  setup$plain <- NULL
  results <- file.path(dir, "results.jsonl")
  ran <- file.exists(results) && file.size(results) > 0
  now <- setup
  now$arm_settings <- c(old[["arm_settings"]],
                        setup$arm_settings[setdiff(names(setup$arm_settings),
                                                   names(old[["arm_settings"]]))])
  now$reruns <- as.list(unique(c(as.character(unlist(old[["reruns"]])),
                                 as.character(unlist(setup$reruns)))))
  # The largest `run_usd` the folder was given once any run had started, for
  # what does not say the one it was made under.
  if (ran || dir.exists(file.path(dir, "runs"))) {
    was <- suppressWarnings(as.numeric(c(old[["budget"]][["run_usd_held"]],
                                         old[["budget"]][["run_usd"]])))
    was <- was[is.finite(was)]
    given <- as.numeric(setup$budget[["run_usd"]])
    if (length(was) && (!length(given) || max(was) > given)) {
      now$budget$run_usd_held <- with_plain_numbers(format(max(was), digits = 15))
    }
  }
  now$budget$run_usd_log <- exp_usd_log(old[["budget"]], now$budget, rows)
  if (!ran || is.null(old[["harnessr"]])) return(now)
  flat <- function(x) {
    opts <- x[["options"]]
    opts <- opts[setdiff(names(opts), .hr_exp_free_options)]
    unlist(c(list(harnessr = x[["harnessr"]]),
             stats::setNames(x[["runner"]], sprintf("runner %s", names(x[["runner"]]))),
             stats::setNames(opts, sprintf("option %s", names(opts)))))
  }
  # `old` holds the setup of the last call that went on.
  a <- flat(old)
  b <- flat(setup)
  # A runner with no details says nothing, so there is nothing to compare.
  if (!length(old[["runner"]]) || !length(setup$runner)) {
    a <- a[!startsWith(names(a), "runner ")]
    b <- b[!startsWith(names(b), "runner ")]
  }
  keys <- setdiff(union(names(a), names(b)), free)
  shown <- function(x, k) if (k %in% names(x)) x[[k]] else "not set"
  diff <- keys[vapply(keys, function(k) !exp_same_setting(shown(a, k), shown(b, k)),
                      logical(1))]
  now$changes <- old[["changes"]]
  if (!length(diff)) return(now)
  said <- vapply(diff, function(k) sprintf("%s: %s, now %s", k, shown(a, k), shown(b, k)), "")
  msg <- sprintf(paste0("The setup of the experiment in '%s' has changed since its last runs (%s), ",
                        "so new runs would be mixed with old ones under the same arms. Use a new ",
                        "folder, or go on with `changed = \"allow\"`."), dir,
                 paste(said, collapse = "; "))
  if (identical(changed, "error")) gr_abort(msg, class = "hr_experiment_changed")
  if (identical(changed, "warning")) gr_warn(msg, class = "hr_experiment_setup_changed")
  now$changes <- c(old[["changes"]],
                   list(list(at = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
                             what = as.list(unname(said)))))
  now
}

#' Which `run_usd` was in force for which rows of results.jsonl: a list of
#' entries, each with `after`, the rows there were when it took effect, and
#' `run_usd`, left out for a call without one. When each task had its own,
#' `run_usd` is the largest and `run_usd_by_task` holds them. `old` and `now` are the
#' budgets of the last call and of this one. NULL when none was ever given.
#' @noRd
exp_usd_log <- function(old, now, rows) {
  num <- function(x) if (is.null(x)) NA_real_ else as_num1(x)
  given <- num(now[["run_usd"]])
  highest <- function(x) if (all(is.na(x))) NA_real_ else max(x, na.rm = TRUE)
  log <- exp_usd_log_read(old)
  if (rows && (!nrow(log) || any(log$after > rows))) {
    # An earlier version kept no log, or rows were taken out by hand: which
    # call made which run is not known, so each counts as the most it can.
    log <- data.frame(after = 0, usd = highest(c(log$usd, num(now[["run_usd_held"]]), given)), by = "")
  }
  # A figure no run was made under is forgotten.
  log <- log[log$after < rows, , drop = FALSE]
  # Runs made without a figure take the first one given, for good.
  if (!is.na(given)) for (i in which(is.na(log$usd))) {
    log$usd[i] <- highest(c(log$usd[seq_len(i)], given))
  }
  by <- exp_usd_by(now)
  if (!nrow(log) || !identical(log$usd[nrow(log)], given) || !identical(log$by[nrow(log)], by)) {
    log <- rbind(log, data.frame(after = rows, usd = given, by = by))
  }
  if (all(is.na(log$usd))) return(NULL)
  lapply(seq_len(nrow(log)), function(i) {
    c(list(after = as.integer(log$after[i])),
      if (!is.na(log$usd[i])) {
        list(run_usd = with_plain_numbers(format(log$usd[i], digits = 15)))
      },
      if (nzchar(log$by[i])) list(run_usd_by_task = jsonlite::parse_json(log$by[i])))
  })
}

#' The figures by task of a budget or of an entry of its log, as JSON text to
#' compare and to keep in a column. "" when there are none.
#' @noRd
exp_usd_by <- function(x) {
  by <- x[["run_usd_by_task"]]
  if (length(by)) as.character(jsonlite::toJSON(by, auto_unbox = TRUE)) else ""
}

#' The log of exp_usd_log() as a data frame, `usd` NA where none was given.
#' @noRd
exp_usd_log_read <- function(budget) {
  log <- budget[["run_usd_log"]]
  data.frame(after = vapply(log, function(e) as_num1(e[["after"]], 0), 0),
             usd = vapply(log, function(e) as_num1(e[["run_usd"]]), 0),
             by = vapply(log, exp_usd_by, ""), stringsAsFactors = FALSE)
}

#' What a run of unknown cost in each of these rows counts as. One made with
#' no figure, while none has been given since, counts as the largest before
#' it, or as 0. `task` is the task of each, for a call with a figure for each.
#' @noRd
exp_usd_at <- function(log, row, task) {
  if (!nrow(log)) return(rep(0, length(row)))
  usd <- ifelse(is.na(log$usd), cummax(ifelse(is.na(log$usd), 0, log$usd)), log$usd)
  at <- findInterval(row - 1, log$after)
  out <- usd[at]
  for (i in which(nzchar(log$by))) {
    by <- jsonlite::parse_json(log$by[i])
    own <- which(at == i & task %in% names(by))
    out[own] <- vapply(by[match(task[own], names(by))], as_num1, 0)
  }
  out
}

#' Do one run and turn what the runner returned into a record.
#' @noRd
exp_run_one <- function(runner, arm, task, g, hash, run_dir) {
  started <- Sys.time()
  # A cost in a 64-bit integer read as its bits would count as nearly nothing.
  res <- tryCatch(plain_values(runner(arm, task, g$seed, run_dir)), error = function(e) e)
  if (inherits(res, "hr_experiment_input_changed")) return(res)
  if (inherits(res, "error")) {
    return(exp_error_record(g, hash, task, run_dir, conditionMessage(res), started))
  }
  # A result that cannot be recorded is an error, with the cost it gives
  # when it gives one.
  refuse <- function(msg) {
    rec <- exp_error_record(g, hash, task, run_dir, msg, started)
    usd <- if (is.list(res)) exp_result_usd(res)
    if (!is.null(usd)) rec$spent_usd <- usd
    rec
  }
  if (!is.list(res) || !"correct" %in% names(res)) {
    return(refuse("The runner did not return a list with `correct`."))
  }
  correct <- exp_correct(res[["correct"]])
  if (is.null(correct)) {
    return(refuse(paste0("The runner's `correct` must be one TRUE, FALSE or NA; it returned ",
                         exp_describe(res[["correct"]]), ".")))
  }
  keep <- Filter(function(v) is.atomic(v) && length(v) == 1L, res)
  rec <- exp_base_record(g, hash, task, run_dir, started)
  # A field given twice is read by its first value, so another one is refused.
  for (nm in setdiff(names(keep)[duplicated(names(keep))], c(names(rec), "", NA))) {
    v <- unname(res[names(res) %in% nm])
    if (!all(vapply(v, exp_same_value, NA, v[[1L]]))) {
      return(refuse(sprintf("The runner returned `%s` more than once, with different values.", nm)))
    }
  }
  # The runner's fields are read by their exact name: `$` matches the start
  # of a name, so `status_code` would be taken for a missing `status` and
  # `spent_usd_cap` for a missing `spent_usd`.
  rec$correct <- correct
  rec$status <- if (!is.null(res[["status"]])) as.character(res[["status"]])[1] else {
    if (isTRUE(rec$correct)) "passed" else if (isFALSE(rec$correct)) "failed" else "submitted"
  }
  # A cost the runner does not know (NA, or a negative number) is written as
  # NA, not as 0: exp_spend() decides what it counts toward the budget.
  rec$spent_usd <- exp_result_usd(res) %||% 0
  # A value without a name has no column to go to; hr_experiment() says so.
  named <- !is.na(names(keep)) & nzchar(names(keep))
  extra <- keep[setdiff(names(keep)[named], names(rec))]
  rec <- c(rec, lapply(extra, exp_plain_value))
  if (!all(named)) attr(rec, "unnamed") <- TRUE
  rec
}

#' The cost in a runner's result, or NULL when it gives none. Given more than
#' once it is the largest, and unknown when one of them is.
#' @noRd
exp_result_usd <- function(res) {
  usd <- Filter(Negate(is.null), unname(res[names(res) %in% "spent_usd"]))
  if (length(usd)) max(vapply(usd, exp_given_usd, 0))
}

#' Whether two values are the same one, whatever kind of number each is.
#' @noRd
exp_same_value <- function(a, b) {
  identical(a, b) || (is.numeric(a) && is.numeric(b) && identical(as.numeric(a), as.numeric(b)))
}

#' One value of a runner's as toJSON() can write it: a time difference in
#' seconds, and a value of any other class it may not know without the class.
#' @noRd
exp_plain_value <- function(v) {
  if (inherits(v, "difftime")) return(as.numeric(v, units = "secs"))
  if (is.factor(v)) return(as.character(v))
  known <- c("Date", "POSIXct", "integer64")
  if (inherits(v, known)) {
    class(v) <- intersect(class(v), c(known, "POSIXt"))
    return(v)
  }
  as.vector(unclass(v))
}

#' A runner's `correct` as TRUE, FALSE or NA, or NULL when it is none of
#' them. One value is wanted: a logical, 0 or 1, or the text TRUE or FALSE.
#' @noRd
exp_correct <- function(v) {
  if (!is.atomic(v) || is.factor(v) || length(v) != 1L) return(NULL)
  if (is.na(v)) return(NA)
  if (is.logical(v)) return(v)
  if (is.numeric(v) && v %in% c(0, 1)) return(v == 1)
  if (is.character(v) && toupper(trimws(v)) %in% c("TRUE", "FALSE")) {
    return(toupper(trimws(v)) == "TRUE")
  }
  NULL
}

#' A short description of a value for an error message.
#' @noRd
exp_describe <- function(v) {
  shown <- if (is.atomic(v) && length(v)) {
    paste0(": ", paste(utils::head(format(v), 3L), collapse = ", "))
  } else ""
  sprintf("%s of length %d%s", class(v)[1], length(v), shown)
}

#' The fields every record has.
#' @noRd
exp_base_record <- function(g, hash, task, run_dir, started) {
  now <- Sys.time()
  rec <- list(arm = g$arm, arm_hash = hash, task = g$task,
              cluster = exp_task_field(task, "cluster") %||% g$task,
              seed = as.integer(g$seed), run_dir = run_dir,
              started = format(started, "%Y-%m-%dT%H:%M:%S%z"),
              finished = format(now, "%Y-%m-%dT%H:%M:%S%z"),
              seconds = round(as.numeric(difftime(now, started, units = "secs")), 3))
  # Its tags and what the report groups by, when a task says them.
  for (nm in .EXP_TASK_FIELDS) rec[[nm]] <- exp_recorded_field(task, nm)
  rec
}

#' The record of a run whose runner failed. `absent` is what it spent when it
#' left no figure: 0 for an error that was caught, NA when a worker died.
#' @noRd
exp_error_record <- function(g, hash, task, run_dir, msg, started, absent = 0) {
  rec <- exp_base_record(g, hash, task, run_dir, started)
  c(rec, list(correct = FALSE, status = "error", spent_usd = exp_spent_so_far(run_dir, absent),
              error = msg))
}

#' What a run that ended in an error had spent: the number its runner kept in
#' `spent_usd.txt` in the run's folder as it went. Only an absent file
#' takes the caller's fallback. An unreadable amount is unknown.
#' A worker that dies takes its result with it, but not that file, so the
#' experiment's budget still counts what the run spent.
#' @noRd
exp_spent_so_far <- function(run_dir, absent = 0) {
  f <- file.path(run_dir, "spent_usd.txt")
  if (!file.exists(f)) return(absent)
  # A truncated line can turn a decimal into a smaller, valid amount.
  # Accept one complete number, with or without a trailing newline.
  x <- tryCatch({
    bytes <- readBin(f, "raw", n = file.size(f))
    if (any(bytes == as.raw(0))) return(NA_real_)
    as.numeric(rawToChar(bytes))
  }, warning = function(w) NA_real_, error = function(e) NA_real_)
  if (length(x) == 1L && is.finite(x) && x >= 0) x else NA_real_
}

#' Whether the file at `path` ends in the middle of a line, as a write that a
#' crash cut off leaves it. FALSE for one that is empty or not there.
#' @noRd
ends_mid_line <- function(path) {
  size <- file.size(path)
  if (is.na(size) || size == 0) return(FALSE)
  con <- file(path, open = "rb")
  on.exit(close(con))
  seek(con, where = size - 1, origin = "start")
  !identical(readBin(con, what = "raw", n = 1L), as.raw(10L))
}

#' Append one record as one JSON line. A file whose last line was cut off
#' by a crash does not end in a newline, and a record appended to it would
#' be glued to the fragment and lost with it; the fragment is closed with a
#' newline first, so it stays the one unreadable line.
#' @noRd
exp_append <- function(path, rec) {
  # A string with a byte that is not UTF-8 (tool output in an error message,
  # say) would cut the line at that byte and lose the record, and with it
  # what the run spent; the byte is replaced first. Text with no encoding
  # mark is marked: in a C locale toJSON() would write codes such as <c3>.
  write <- function(x) {
    jsonlite::toJSON(label_utf8_deep(repair_utf8_deep(x)), auto_unbox = TRUE, null = "null", na = "null",
                     digits = NA)
  }
  # A value that cannot be written costs the run its result, not its line: the
  # line says what was spent, and the study goes on.
  line <- tryCatch(write(rec), error = function(e) {
    left <- rec[intersect(names(rec), c("arm", "arm_hash", "task", "cluster", "seed", "run_dir", "started",
                                        "finished", "seconds", .EXP_TASK_FIELDS))]
    usd <- if (is.null(rec[["spent_usd"]])) 0 else exp_given_usd(rec[["spent_usd"]])
    write(c(left, list(correct = FALSE, status = "error", spent_usd = usd,
                       error = paste("The result could not be written:", conditionMessage(e)))))
  })
  line <- repair_utf8(keep_utf8(line))
  if (ends_mid_line(path)) line <- paste0("\n", line)
  con <- file(path, open = "ab")
  on.exit(close(con), add = TRUE)
  writeBin(charToRaw(paste0(line, "\n")), con)
}
