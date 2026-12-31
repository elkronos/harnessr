# core-improve-gate.R: stage 2 of self-improvement. A change is proposed and
# registered before it is tested, tested on tasks it was not found on, and
# adopted only when it is signed off: by a person, or by a rule a person set
# and registered with the proposal.
#
# A gain found while searching for a change is usually larger than the gain
# on tasks the search never saw, so the gate looks only at held-out tasks.
# The proposal fixes its contrast, its margin and its budget before any run
# of the gate's experiment starts, and the gate refuses an experiment that
# began before the proposal was registered, one that reuses a search task,
# and one that spent more than the proposal allowed. Nothing here changes a
# default: a passed gate is a result to sign, and a signature is a record,
# not an action.

#' Propose a change, registered before it is tested
#'
#' `hr_propose()` records a proposed change as a contrast between two arms
#' (see [hr_contrast()]), with the tasks it was found on, so [hr_gate()] can
#' keep them out, and the most its test may spend. The proposal is hashed
#' and time-stamped when it is made; [hr_gate()] refuses one whose content
#' changed since, and an experiment that started before it.
#'
#' @param name A short name for the proposal.
#' @param contrast An [hr_contrast()]: the arm with the change (`new`), the
#'   arm without it (`reference`), the margin, and whether `new` must also
#'   be cheaper.
#' @param change What the change is: a named list of the settings the new
#'   arm changes, each given once, or a string describing it.
#' @param hypothesis One sentence: what the change should do, and why.
#' @param search_tasks The ids of the tasks the change was found or tuned
#'   on. The gate's experiment may not use any of them.
#' @param max_usd The most the gate's experiment may spend, in US dollars, all
#'   its arms counted.
#'   Size it to the one study you plan: spending in the same folder adds up,
#'   so a tight budget also stops a study from being extended until it passes.
#' @param signoff_rule An [hr_signoff_rule()] that may sign the gate instead
#'   of a person, or `NULL` (the default): a person signs. With a rule,
#'   `change` must be a named list of [hr_config()] settings that a profile
#'   may hold (see [hr_register_profile()]), and `search_tasks` may not be
#'   empty.
#' @return An object of class `hr_proposal`: a list of the arguments with
#'   `registered_at` (UTC) and `hash`. The proposal of an
#'   [hr_design_study()] also holds `n_tasks` and `seeds`, the number of
#'   held-out tasks and of seeds a task the design planned.
#' @seealso [hr_gate()], [hr_signoff()], [hr_findings()],
#'   `vignette("experiments")`, section "Proposals"
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("shorter-prompt", hr_contrast("short", "reference", margin = 0.05),
#'                 change = list(prompt = "short"),
#'                 hypothesis = "A shorter system prompt costs less and passes as often.",
#'                 search_tasks = c("t1", "t2"), max_usd = 20)
#' p
hr_propose <- function(name, contrast, change, hypothesis, search_tasks = character(0),
                       max_usd, signoff_rule = NULL) {
  plain_args()
  if (!is_nonblank(name)) gr_abort("`name` must be a non-empty string.", class = "gr_bad_setting")
  if (!inherits(contrast, "hr_contrast")) {
    gr_abort("`contrast` must come from hr_contrast().", class = "gr_bad_setting")
  }
  if (!(is.list(change) && length(change) && !is.null(names(change))) && !is_nonblank(change)) {
    gr_abort("`change` must be a named list of settings or a description.",
             class = "gr_bad_setting")
  }
  if (is.list(change)) refuse_repeats(change, "in `change`", deep = TRUE)
  if (!is_nonblank(hypothesis)) {
    gr_abort("`hypothesis` must say what the change should do.", class = "gr_bad_setting")
  }
  if (!is.character(search_tasks) || anyNA(search_tasks)) {
    gr_abort("`search_tasks` must be a character vector of task ids.", class = "gr_bad_setting")
  }
  if (missing(max_usd) || !is.numeric(max_usd) || length(max_usd) != 1L || is.na(max_usd) ||
      max_usd <= 0 || !is.finite(max_usd)) {
    gr_abort("`max_usd` must be one positive, finite number of US dollars.",
             class = "gr_bad_setting")
  }
  if (!is.null(signoff_rule)) {
    if (!inherits(signoff_rule, "hr_signoff_rule")) {
      gr_abort("`signoff_rule` must come from hr_signoff_rule().", class = "gr_bad_setting")
    }
    if (!is.list(change)) {
      gr_abort(paste("A rule signs only a change of settings, given as a named list. A change",
                     "in words, such as one to code, tests or graders, needs a person."),
               class = "gr_bad_setting")
    }
    profile_check_values(change)
    if (!length(search_tasks)) {
      gr_abort(paste("A rule signs only a held-out result: `search_tasks` must list the tasks",
                     "the change was found on."), class = "gr_bad_setting")
    }
    if (contrast$margin > signoff_rule$max_margin) {
      gr_abort(sprintf("The contrast's margin (%s) is wider than the rule allows (%s).",
                       format(contrast$margin), format(signoff_rule$max_margin)),
               class = "gr_bad_setting")
    }
  }
  p <- list(name = name, contrast = unclass(contrast), change = change,
            hypothesis = hypothesis, search_tasks = sort(unique(search_tasks)),
            max_usd = max_usd,
            registered_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  # Only when given, so a proposal without one keeps its record.
  if (!is.null(signoff_rule)) p$signoff_rule <- unclass(signoff_rule)
  p$hash <- proposal_hash(p)
  structure(p, class = "hr_proposal")
}

#' The hash of a proposal's content, everything but the hash itself.
#' @noRd
proposal_hash <- function(p) {
  p <- unclass(p)
  p$hash <- NULL
  hr_hash(p)
}

#' @export
print.hr_proposal <- function(x, ...) {
  cat(sprintf("<hr_proposal> %s: %s vs %s, margin %s%s\n", x$name, x$contrast$new,
              x$contrast$reference, format(x$contrast$margin),
              if (isTRUE(x$contrast$cost_test)) ", and cheaper" else ""))
  # The tasks the change was found on. Those held out are the ones that test it.
  found <- length(x$search_tasks)
  cat(sprintf("  %s\n  registered %s, at most %s US dollars, %s\n",
              x$hypothesis, x$registered_at, exp_usd_text(x$max_usd),
              if (found) sprintf("found on %d search task(s), which its test may not use", found) else
                "no search tasks named"))
  if (!is.null(x$n_tasks)) {
    cat(sprintf("  planned on %d held-out task(s)%s\n", x$n_tasks,
                if (is.null(x$seeds)) "" else sprintf(", %d seed(s) each", x$seeds)))
  }
  invisible(x)
}

#' Decide a proposal on held-out tasks
#'
#' `hr_gate()` tests a [hr_propose()] proposal on an experiment run after it
#' was registered, on tasks it was not found on. For each task it takes the
#' mean result of each arm over the seeds, and the difference, new minus
#' reference; the mean difference has a cluster-robust standard error over
#' the tasks' clusters (each task its own cluster when the runs record
#' none), with a t interval on C - 1 degrees of freedom. The proposal passes
#' when the lower end of the interval is above minus the margin, and, when
#' its contrast asks for it, when the new arm also cost less per run.
#'
#' @section No variation between clusters:
#' When the standard error is zero, most often because both arms pass every
#' task, a t interval has no width and would pass any margin from two tasks.
#' The gate then uses an exact bound that depends on how many clusters there
#' are (`interval` is `"exact"`, and `notes` says so). A task's difference is
#' never below -1, so the mean difference is at least minus the share of
#' clusters in which the new arm is worse; the lower end is minus the
#' one-sided Clopper-Pearson upper bound on that share, at the level of one
#' end of the interval, and the upper end is the same bound on the share in
#' which it is better. With no cluster worse the lower end is
#' `-(1 - ((1 - conf) / 2)^(1 / C))`: at `conf = 0.95` a margin of 0.10
#' needs 36 clusters and a margin of 0.05 needs 72. Fewer fail, with a
#' reason that says so.
#'
#' The same bound is a floor under the t interval (`min_width = "exact"`,
#' the default). A cluster-robust t interval that rests on one or two
#' clusters that differ is narrower than the data can support, and without
#' the floor a result with one task worse could pass on fewer clusters than
#' a result with none worse (31 clusters with one task worse passed a margin
#' of 0.10 where 35 all tied fail). So the half-width of the t interval is
#' never less than `1 - ((1 - conf) / 2)^(1 / C)`, the half-width the gate
#' gives to a result with no variation on the same `C` clusters. When the
#' floor is the wider of the two, `interval` is `"t, widened"` and `notes`
#' says so; the ends are kept within -1 and 1. The floor uses only `conf`
#' and the number of clusters. With differences of -1, 0 and 1 it binds only
#' when about three clusters or fewer differ; with several seeds a task the
#' differences are smaller and it can bind on ordinary data too. In effect
#' a proposal whose estimate is not above zero needs the same number of
#' clusters for its margin as a result with no variation: 36 for 0.10 and
#' 72 for 0.05 at `conf = 0.95`. `min_width = "none"` keeps the plain t
#' interval, to measure what the floor costs; `notes` then says when the
#' floor would have been wider.
#'
#' @section How often a worse arm passes:
#' At `conf = 0.95` an arm that is worse by exactly the margin should pass
#' 2.5% of the time. When the reference passes nearly every task and the new
#' arm only loses tasks, the t interval is too narrow and the true rate is
#' higher. Counted exactly, for one seed a task and each task its own
#' cluster, it was 5.3% at 60 tasks, 8.8% at 80 and 5.7% at 200 for a margin
#' of 0.10, and 5.5% at 150 and 6.1% at 400 for a margin of 0.05. When the
#' new arm also wins 2% of the tasks it was 3.3% to 4.2%, and at 10% wins
#' about 2.5%. With five seeds a task, simulated, it was 8.6% when whole
#' tasks were lost, and near or below 2.5% when the losses were spread over
#' seeds or both arms were noisy. So when a pass is close to the margin,
#' nearly every difference is a loss and the reference is almost always
#' right, treat it as weaker evidence than its confidence level says, and read
#' the lost tasks before you sign. If you expect such a study, settle on a
#' higher `conf` before it runs.
#'
#' @section Decide once:
#' These rates are for one look at one study of a size fixed beforehand.
#' Adding tasks or seeds to the same experiment and gating it again until it
#' passes gives a worse arm more chances. With tasks added, and a true loss
#' equal to the margin, a pass at some look came in 4% of simulated studies
#' with two looks, 5.3% with three, 7% with five and 10% with fourteen,
#' against 2.5% with one. So plan the number of tasks and seeds first ([hr_design_study()] gives one), set the
#' proposal's `max_usd` to what that study costs, and gate it once. After a
#' fail, register a new proposal and test it on new tasks.
#'
#' The gate cannot see earlier looks. When the proposal records a planned
#' size, as one from [hr_design_study()] does, and the gate decides on
#' another number of tasks, or of seeds when it records them, `notes` says so
#' and a rule may not sign it (see [hr_signoff_rule()]). A proposal with a rule and no planned size gets a
#' note too.
#'
#' @section What the gate refuses:
#' The gate refuses, with an error, a proposal whose content changed since
#' it was made (`hr_proposal_changed`), an experiment with a run that started
#' before the proposal was registered (`hr_registration_after_scoring`), one
#' that uses a task the change was found on (`hr_gate_not_heldout`), and one
#' that spent more than the proposal allowed (`hr_gate_over_budget`).
#'
#' It also refuses a table that would count some work twice or in two ways:
#' one that repeats an arm, task and seed (`hr_gate_duplicate_runs`), such as
#' two overlapping exports bound together, and one where a task carries more
#' than one `cluster` (`hr_gate_cluster_conflict`). A table with no `seed`, or
#' none recorded, may hold several rows a task, which are its runs. A missing
#' or blank `cluster` is filled from the task's other runs. Columns are read by their
#' exact names, so `started_at` is not taken for `started`.
#'
#' A run whose `spent_usd` is missing, not a number or negative does not say
#' what it cost, and a table with no `spent_usd` column, or one whose column
#' is neither numbers nor text, says it for no run. A factor is read by its
#' labels. A `spent_usd` of `Inf` is refused as over the budget.
#' Such a run is never counted as free in silence: the known spend is still
#' held against `max_usd`, the gate still decides, with `budget_checked`
#' `FALSE`, the count in `spend_unknown` and a line in `notes`, and
#' [hr_signoff()] carries `budget_checked` into the signature. When the
#' contrast asks that the new arm cost less (`cost_test = TRUE`) and either
#' arm has such a run, the gate fails: the cost per run is not known for
#' every run, so the arms' costs cannot be compared.
#'
#' Each run's `started` stamp is read as ISO 8601 with its UTC offset, such
#' as `-0600` (one with no offset as UTC), as a date-time, or, when it is a
#' number, as seconds since 1970 in UTC. A stamp with no fraction of a
#' second, as [hr_experiment()] writes them, says only which second the run
#' started in, so it is compared with the second the proposal was registered
#' in: a run in the same second is accepted. A number or date-time with no
#' fractional part is likewise taken as cut to the second, while text with a
#' written fraction, even `.000`, claims that precision and is compared
#' exactly. A stamp that is present but
#' cannot be read is refused (`hr_gate_started_unreadable`), since the check
#' cannot be made on it. Runs with no stamp, or no `started` column, cannot
#' be checked: the gate still decides, with `registration_checked` `FALSE`,
#' the count in `runs_unstamped` and a line in `notes`, and [hr_signoff()]
#' carries `registration_checked` into the signature.
#'
#' @section Runs with no score, and runs that ended in an error:
#' The arms are compared on the same work. A task and seed pair counts only
#' when both arms have a score on it (`correct` is not `NA`); without a
#' `seed` column the pair is the task. Each task's difference is taken over
#' its matched pairs. A score on part of the held-out tasks is not a score
#' on them, since the tasks an arm was not scored on are seldom a random
#' part, so by default (`unscored = "fail"`) the gate fails when any run of
#' the two arms has no score or any pair or task is left out. The estimate
#' and interval are still given, on the matched pairs. `unscored = "drop"`
#' decides on the matched pairs. `unscored = "unmatched"` is the behaviour
#' before these checks: every scored run counts, and an arm's task mean is
#' over the seeds that arm was scored on.
#'
#' A run whose `status` is `"error"` or `"budget"` was not scored on what
#' the arm can do: [hr_experiment()] records a runner that raised an error
#' as `correct = FALSE`. Counted as wrong, a task that errored under both
#' arms adds a difference of exactly 0, which pulls the estimate toward 0
#' and narrows the interval. By default (`errors = "fail"`) the gate fails
#' when the two arms have any such run; the estimate and interval are given
#' without those runs' pairs. `errors = "drop"` leaves those pairs out and
#' decides on the rest, whatever `unscored` is. `errors = "count_wrong"`
#' counts them as wrong, even one whose `correct` is `TRUE`.
#'
#' [hr_experiment()] keeps such runs and does not repeat them, so calling it
#' again in the same folder changes nothing. Once the cause is mended, make
#' the study again in a new folder, under the same proposal, and gate that
#' folder alone. Do this because of the errors, once, and not because of what
#' the first folder showed: making a study again until it passes is a second
#' look, as above. Keep the first folder and report it. Every run is made and
#' paid for again, and `max_usd` is held against the new folder only, so add
#' what the first one spent yourself. A person may instead sign a gate that
#' passes with `errors = "drop"` or `"count_wrong"`; a sign-off rule may not,
#' as it asks that every run was scored and used.
#'
#' A run that was never started has no row, so the rows alone cannot show
#' that it is missing. [hr_experiment()] queues its runs seed by seed and
#' task by task, so a budget that stops it leaves whole tasks out of both
#' arms, and the tasks that did run would be matched and complete. The gate
#' therefore reads what the experiment was meant to run: the `not_started`
#' attribute of an [hr_experiment()] result, and the tasks and seeds in the
#' folder's `experiment.json` (the `manifest` attribute of
#' [hr_experiment_read()]), each expected under both arms, apart from the
#' proposal's `search_tasks`. A run that was expected and has no row is
#' counted in `runs_not_started`, and its pair and task are left out and
#' fall under `unscored` like any other pair with no score: `"fail"` fails
#' the gate, `"drop"` and `"unmatched"` decide on the rest with a note. A
#' folder lists every task and seed any of its calls ran, so a folder that
#' also holds other tasks for other arms fails by default; give the gate the
#' rows as a plain data frame, which has no such record and is judged on its
#' rows alone, or use `unscored = "drop"`.
#'
#' Whatever the choice, the result counts what was left out
#' (`runs_unscored`, `runs_errored`, `runs_not_started`, `pairs_dropped`,
#' `tasks_dropped`,
#' `tasks_uneven`), `notes` says it, and `coverage_checked` is `FALSE`
#' unless every run of both arms was made, scored and used; [hr_signoff()]
#' carries `coverage_checked` into the signature. When fewer than two tasks
#' are left the gate stops with an error.
#'
#' @param proposal An [hr_propose()] proposal.
#' @param experiment The gate's experiment: its result, its runs or its
#'   folder, with both arms of the contrast.
#' @param conf The confidence level of the interval.
#' @param min_width The least half-width of the t interval: `"exact"` (the
#'   default), the half-width of the exact bound for no variation on the
#'   same clusters, or `"none"`. See "No variation between clusters". A
#'   result with no variation uses the exact bound whatever this is.
#' @param unscored What the gate does when a run of either arm has no score,
#'   a run the experiment was meant to make was not started, or a task or
#'   task and seed pair is not scored under both arms: `"fail"`
#'   (the default) fails the gate, `"drop"` decides on the matched pairs,
#'   `"unmatched"` counts every scored run without matching seeds. See "Runs
#'   with no score, and runs that ended in an error".
#' @param errors What the gate does with a run of either arm whose `status`
#'   is `"error"` or `"budget"`: `"fail"` (the default) fails the gate,
#'   `"drop"` leaves its task and seed pair out, `"count_wrong"` counts it
#'   as wrong.
#' @param arms The experiment's arms, a named list of [hr_config()] objects,
#'   or `NULL`. With them the gate checks that the two arms ran with these
#'   configurations and differ by the proposed `change` alone, and stops
#'   with class `hr_gate_change_differs` when they do not. Runs are matched
#'   by their `arm_hash`; when one has none, `change_checked` is `FALSE` and
#'   `notes` says so.
#' @param capped What to do with runs a cap stopped (status `"budget"`), as in
#'   [hr_experiment_report()]: `"as_scored"`, `"drop"` or `"wrong"`. `NULL`,
#'   the default, treats them as `errors` says. The result records a choice
#'   in `$capped`.
#' @return An object of class `hr_gate`: a list with `verdict` (`"pass"` or
#'   `"fail"`), `reasons` (why it failed), `estimate`, `lower`, `upper`, `min_width`,
#'   `interval` (`"t"`, `"t, widened"` or `"exact"`), `tasks`, `clusters`, `margin`, `cost`
#'   (mean cost per run of each arm, over the runs that say what they cost;
#'   `NA` for an arm with none), `spent_usd` (the sum over the same runs),
#'   `spent_usd_all` (only when the experiment has other arms: the sum over
#'   all of them, which is held against the proposal's `max_usd`),
#'   `budget_checked` (whether every run, other arms' included, said what it
#'   cost, so the spend could be held against `max_usd`), `spend_unknown` (how
#'   many of the two arms' runs did not), `registration_checked` (whether every
#'   run carried a start time that could be compared with the proposal's),
#'   `runs_unstamped`, `heldout_checked` (`FALSE` when the proposal lists no
#'   `search_tasks`, so nothing shows the tasks are new to the change),
#'   `change_checked` (whether `arms` showed that the arms differ by the
#'   proposed change alone, and every run that it was made with them),
#'   `caps` (per arm, the runs a cap stopped and the runs with a cap off, as in [hr_experiment_report()]), `coverage_checked` (whether every run of both arms
#'   was made, scored and used), `runs_unscored` (runs with no score, apart from
#'   the next), `runs_errored` (runs that ended in an error or a budget
#'   stop), `runs_not_started` (runs the experiment was meant to make for
#'   the two arms that have no row), `pairs_dropped` (task and seed pairs,
#'   or tasks when the runs
#'   record no seed, left out), `tasks_dropped` (tasks left out),
#'   `tasks_uneven` (tasks whose arms were scored on different runs, when
#'   pairs are not matched), `unscored` and `errors` (the arguments),
#'   `notes`, `proposal_hash` and `hash`. When the proposal records a planned
#'   size, also `planned_tasks`; when it records its seeds, also
#'   `planned_seeds` and `seeds`, the number a task was run on.
#' @references
#' Clopper, C. J. and Pearson, E. S. (1934). The use of confidence or
#' fiducial limits illustrated in the case of the binomial. *Biometrika*,
#' 26(4), 404-413. \doi{10.1093/biomet/26.4.404}
#' @seealso [hr_propose()], [hr_signoff()],
#'   `vignette("experiments")`, section "The gate"
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
#'                 change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
#'                 search_tasks = "s1", max_usd = 5)
#' runs <- data.frame(arm = rep(c("short", "long"), 40), task = rep(paste0("h", 1:40), each = 2),
#'                    correct = TRUE, spent_usd = rep(c(0.01, 0.02), 40))
#' g <- hr_gate(p, runs)
#' g
#' hr_signoff(g, by = "A. Person")
hr_gate <- function(proposal, experiment, conf = 0.95, min_width = c("exact", "none"),
                    unscored = c("fail", "drop", "unmatched"),
                    errors = c("fail", "drop", "count_wrong"), arms = NULL,
                    capped = NULL) {
  plain_args()
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  if (!is.null(capped)) capped <- match.arg(capped, c("as_scored", "drop", "wrong"))
  min_width <- match.arg(min_width)
  unscored <- match.arg(unscored)
  errors <- match.arg(errors)
  if (!inherits(proposal, "hr_proposal")) {
    gr_abort("`proposal` must come from hr_propose().", class = "gr_bad_setting")
  }
  if (!hash_same(proposal_hash(proposal), proposal$hash)) {
    gr_abort("The proposal changed after it was registered; register it again.",
             class = c("hr_proposal_changed", "gr_bad_setting"))
  }
  if (!is.numeric(conf) || length(conf) != 1L || is.na(conf) || conf <= 0.5 || conf >= 1) {
    gr_abort("`conf` must be a number in (0.5, 1).", class = "gr_bad_setting")
  }
  # What the experiment was meant to run is read before the runs are made a
  # plain table: an experiment the budget stopped has no row for the runs it
  # never started, so the rows alone cannot show that they are missing.
  if (is.character(experiment) && length(experiment) == 1L && !is.na(experiment) &&
      dir.exists(experiment)) {
    experiment <- hr_experiment_read(experiment)
  }
  ct <- proposal$contrast
  meant <- improve_meant(experiment, c(ct$new, ct$reference), proposal$search_tasks)
  runs <- improve_runs(experiment)
  missing_arms <- setdiff(c(ct$new, ct$reference), runs$arm)
  if (length(missing_arms)) {
    gr_abort(sprintf("The experiment has no runs of arm(s) %s.", paste(missing_arms, collapse = ", ")),
             class = "gr_bad_setting")
  }
  # The budget is the experiment's, so its other arms' spend counts as well.
  mine <- runs$arm %in% c(ct$new, ct$reference)
  raw <- int64_numbers(runs$spent_usd)
  runs <- runs[mine, , drop = FALSE]
  change_checked <- improve_check_change(proposal, arms, runs)
  unstamped <- improve_check_registered(runs[["started"]], proposal$registered_at, nrow(runs))
  reused <- intersect(unique(runs$task), proposal$search_tasks)
  if (length(reused)) {
    gr_abort(sprintf("The experiment uses %d task(s) the change was found on: %s.",
                     length(reused), improve_list(reused)),
             class = c("hr_gate_not_heldout", "gr_bad_setting"))
  }
  seeded <- !is.null(runs[["seed"]])
  # As text the same way whatever type holds a seed: as.character() writes the
  # double 100000 as "1e+05" and the integer as "100000".
  seed_text <- if (seeded) split_id_text(runs[["seed"]])
  key <- if (seeded) paste(runs$task, seed_text, sep = "\r") else runs$task
  if (seeded) improve_check_repeats(runs, key)
  clusters <- improve_clusters(runs)
  # A cost that is missing, not finite or negative is unknown (the rule
  # hr_experiment() uses for its own budget). It is not counted as 0 in
  # silence: the known spend is held against the budget, and the result says
  # that the budget could not be checked.
  # A factor is read by its labels, not its level codes; a column that is
  # neither numbers nor text (a logical, a list) says nothing about cost.
  if (is.factor(raw)) raw <- as.character(raw)
  usd <- if (is.numeric(raw) || is.character(raw)) suppressWarnings(as.numeric(raw)) else rep(NA_real_, length(mine))
  if (length(usd) != length(mine)) usd <- rep(NA_real_, length(mine))
  # An infinite spend is not unknown: it is more than any budget allows.
  if (any(is.infinite(usd) & usd > 0)) {
    gr_abort("A run's `spent_usd` is infinite, more than the proposal allowed.",
             class = c("hr_gate_over_budget", "gr_bad_setting"))
  }
  unknown <- !is.finite(usd) | usd < 0
  usd[unknown] <- NA_real_
  spent_all <- sum(usd, na.rm = TRUE)
  if (spent_all > proposal$max_usd + 1e-9) {
    gr_abort(sprintf("The experiment spent %s US dollars%s, more than the %s the proposal allowed.%s",
                     exp_usd_text(signif(spent_all, 4)), if (all(mine)) "" else " over all its arms",
                     exp_usd_text(proposal$max_usd),
                     if (all(mine)) "" else paste(" Arms made for another proposal can be left out:",
                                                  "give the rows of this contrast's two arms.")),
             class = c("hr_gate_over_budget", "gr_bad_setting"))
  }
  others_unknown <- sum(unknown[!mine])
  usd <- usd[mine]
  unknown <- unknown[mine]
  spend_unknown <- sum(unknown)
  spent <- sum(usd, na.rm = TRUE)
  # A run that ended in an error, or that a budget stopped, was not scored on
  # what the arm can do. Counted as wrong under both arms it adds a difference
  # of exactly 0 and pulls the interval toward the margin, so unless the caller
  # asks for that (errors = "count_wrong") its task and seed leave the test.
  ok <- as.logical(runs$correct)
  # `capped` takes the runs a cap stopped out of the errors, by the rule the
  # report has.
  at_cap <- as.character(runs$status) %in% "budget"
  stopped <- runs$status %in% c("error", if (is.null(capped)) "budget")
  capped_note <- character(0)
  # Counted as wrong, a capped run with no score is still one not scored.
  capped_unscored <- identical(capped, "wrong") && anyNA(ok[at_cap])
  if (!is.null(capped) && any(at_cap)) {
    if (identical(capped, "wrong")) ok[at_cap] <- FALSE
    capped_note <- sprintf("%d run(s) a cap stopped were %s", sum(at_cap),
                           switch(capped, as_scored = "kept as they were scored",
                                  drop = "left out, with the other arm's run on the same work",
                                  wrong = "counted as not solved"))
  }
  runs_errored <- sum(stopped)
  runs_unscored <- sum(is.na(ok) & !stopped)
  # The arms are compared on the same work: a task and seed pair counts only
  # when both arms have a score on it. Without a `seed` column the pair is
  # the task.
  # The runs the experiment was meant to make and has no row for. They have
  # no score under an arm, so their pairs and tasks are left out like any
  # other pair that is not scored under both arms.
  meant_task <- character(0)
  meant_key <- character(0)
  runs_not_started <- 0L
  if (!is.null(meant)) {
    mk <- if (seeded) paste(meant$task, meant$seed, sep = "\r") else meant$task
    have <- paste(runs$arm, key, sep = "\r")
    gone <- !paste(meant$arm, mk, sep = "\r") %in% have
    runs_not_started <- length(unique(paste(meant$arm, mk, sep = "\r")[gone]))
    meant_task <- unique(meant$task)
    meant_key <- unique(mk)
  }
  left_errors <- if (errors == "count_wrong") character(0) else unique(key[stopped])
  if (errors == "count_wrong") ok[stopped] <- FALSE
  left_capped <- if (identical(capped, "drop")) unique(key[at_cap]) else character(0)
  use <- !is.na(ok) & !key %in% c(left_errors, left_capped)
  if (unscored != "unmatched") {
    both <- intersect(key[use & runs$arm == ct$new], key[use & runs$arm == ct$reference])
    use <- use & key %in% both
  }
  scored <- runs[use, , drop = FALSE]
  scored$correct <- as.numeric(ok[use])
  by_task <- function(arm) tapply(scored$correct[scored$arm == arm], scored$task[scored$arm == arm], mean)
  a <- by_task(ct$new)
  b <- by_task(ct$reference)
  tasks <- intersect(names(a), names(b))
  all_tasks <- union(unique(runs$task), meant_task)
  tasks_dropped <- length(setdiff(all_tasks, tasks))
  # Tasks and pairs left out for an error or a budget stop, and for the rest:
  # no score under one arm or under both.
  error_tasks <- setdiff(unique(runs$task[key %in% left_errors]), tasks)
  pairs_errored <- length(left_errors)
  kept_keys <- unique(key[use & runs$task %in% tasks])
  pairs_dropped <- length(setdiff(union(unique(key), meant_key), kept_keys))
  # What `capped = "drop"` left out on purpose is not a missing score.
  cap_only <- setdiff(left_capped, left_errors)
  cap_tasks <- setdiff(runs$task[key %in% cap_only], c(tasks, error_tasks))
  pairs_unscored <- pairs_dropped - pairs_errored - length(cap_only)
  tasks_unscored <- tasks_dropped - length(error_tasks) - length(cap_tasks)
  # Without matched pairs (unscored = "unmatched", or no `seed` column) each
  # arm's task mean is over the runs that arm was scored on, so count the
  # tasks whose arms differ in what was scored.
  uneven <- 0L
  if ((unscored == "unmatched" || !seeded) && length(tasks)) {
    runs_of <- function(arm) {
      i <- use & runs$arm == arm & runs$task %in% tasks
      k <- if (seeded) seed_text[i] else rep("", sum(i))
      split(k, factor(runs$task[i], levels = tasks))
    }
    ra <- runs_of(ct$new)
    rb <- runs_of(ct$reference)
    uneven <- sum(vapply(tasks, function(t) !identical(sort(ra[[t]]), sort(rb[[t]])), logical(1)))
  }
  if (length(tasks) < 2L) {
    gr_abort(paste0("The gate needs at least two tasks scored under both arms",
                    if (pairs_dropped > 0L || runs_unscored > 0L) {
                      sprintf(paste0(": %d of %d task(s) are left once the runs with no score",
                                     if (runs_not_started > 0L) {
                                       ", and the runs that were not started,"
                                     } else "",
                                     if (pairs_errored > 0L) {
                                       ", and the runs that ended in an error or a budget stop,"
                                     } else "",
                                     " are left out."), length(tasks), length(all_tasks))
                    } else "."),
             class = "gr_bad_setting")
  }
  d <- unname(a[tasks] - b[tasks])
  cl <- unname(clusters[tasks])
  cl[is.na(cl)] <- tasks[is.na(cl)]
  est <- mean(d)
  n <- length(d)
  C <- length(unique(cl))
  if (C < 2L) gr_abort("The gate needs tasks from at least two clusters.", class = "gr_bad_setting")
  s <- rowsum(d - est, cl)
  se <- sqrt(sum(s^2) / n^2 * C / (C - 1))
  tail <- (1 - conf) / 2
  tq <- stats::qt(1 - tail, df = C - 1)
  # The half-width of the t interval is never below the half-width the gate
  # gives to data with no variation on the same clusters (the exact bound at
  # no cluster worse): a t interval resting on one or two discordant clusters
  # would otherwise pass where the same clusters all tied fail.
  floor_w <- 1 - tail^(1 / C)
  narrow <- floor_w > tq * se
  half <- if (min_width == "exact") max(tq * se, floor_w) else tq * se
  lower <- max(-1, est - half)
  upper <- min(1, est + half)
  notes <- capped_note
  # A standard error of zero (up to rounding) is no evidence of certainty: the
  # interval is then an exact bound on the share of clusters with a worse, and
  # with a better, task, which depends on how many clusters there are.
  tol <- sqrt(.Machine$double.eps)
  exact <- !(se > tol)
  if (exact) {
    bound <- function(x) if (x >= C) 1 else stats::qbeta(1 - tail, x + 1, C - x)
    lower <- -bound(length(unique(cl[d < -tol])))
    upper <- bound(length(unique(cl[d > tol])))
    notes <- c(notes, sprintf(paste0("the difference does not vary between clusters, so the ",
                                     "interval is an exact bound on %d cluster(s), not a t interval"), C))
  }
  widened <- !exact && narrow && min_width == "exact"
  if (widened) {
    notes <- c(notes, sprintf(paste0("the t interval is narrower than the exact bound for no variation ",
                                     "on %d cluster(s), so its half-width is that bound, %s"),
                              C, format(round(floor_w, 4))))
  } else if (!exact && narrow) {
    notes <- c(notes, sprintf(paste0("the t interval is narrower than the exact bound for no variation ",
                                     "on %d cluster(s), %s, and with min_width = \"none\" it was ",
                                     "not widened"), C, format(round(floor_w, 4))))
  }
  pair_word <- if (seeded) "task and seed pair(s)" else "task(s)"
  if (runs_errored > 0L && errors == "count_wrong") {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) ended in an error or a budget stop and were ",
                                     "counted as wrong (errors = \"count_wrong\"); a task stopped ",
                                     "under both arms adds a difference of 0 and narrows the interval"),
                              runs_errored, nrow(runs)))
  } else if (runs_errored > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) ended in an error or a budget stop; their %d %s ",
                                     "were left out%s"),
                              runs_errored, nrow(runs), pairs_errored, pair_word,
                              if (seeded) sprintf(", and %d of %d task(s) with them", length(error_tasks),
                                                  length(all_tasks)) else ""))
  }
  if (runs_not_started > 0L) {
    notes <- c(notes, sprintf(paste0("%d run(s) the experiment was meant to make were not started, ",
                                     "so they have no score; the count of %s and tasks left out ",
                                     "below includes theirs"), runs_not_started, pair_word))
  }
  if (runs_unscored > 0L || pairs_unscored > 0L || tasks_unscored > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) have no score; %d %s not scored under both ",
                                     "arms were left out%s"),
                              runs_unscored, nrow(runs), pairs_unscored, pair_word,
                              if (seeded) sprintf(", and %d of %d task(s) with them", tasks_unscored,
                                                  length(all_tasks))
                              else sprintf(", of %d", length(all_tasks))))
  }
  if (uneven > 0L) {
    notes <- c(notes, sprintf(paste0("%d task(s) were not scored on the same runs under both arms; ",
                                     "%s, so each arm's mean is over its own runs"), uneven,
                              if (seeded) "unscored = \"unmatched\" does not match seeds"
                              else "the runs record no seed to match them on"))
  }
  if (unstamped > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) carry no start time, so the gate could not ",
                                     "check that they were made after the proposal was registered"),
                              unstamped, nrow(runs)))
  }
  heldout_checked <- length(proposal$search_tasks) > 0L
  if (!heldout_checked) {
    notes <- c(notes, paste0("no held-out check: the proposal lists no search tasks, so the gate ",
                             "cannot tell whether the change was found on these tasks"))
  }
  if (!is.null(arms) && is.list(proposal$change) && !change_checked) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) carry no hash of their arm, so the gate could ",
                                     "not check that they were made with the configurations in `arms`"),
                              sum(improve_no_hash(runs)), nrow(runs)))
  }
  planned <- proposal$n_tasks
  if (!is.null(planned) && n < planned && length(all_tasks) == planned) {
    # The study has its planned size: what is missing is results, not tasks.
    notes <- c(notes, sprintf(paste0("the proposal planned %d task(s) and %d of them were left out for ",
                                     "want of a score under both arms, so this is not yet the planned ",
                                     "comparison"), planned, tasks_dropped))
  } else if (!is.null(planned) && n != planned) {
    notes <- c(notes, sprintf(paste0("the proposal planned %d task(s) and this is %d: a gate is to be ",
                                     "decided once, at the planned size, since a second look at a ",
                                     "growing study passes a worse arm more often"), planned, n))
  } else if (is.null(planned) && !is.null(proposal$signoff_rule)) {
    notes <- c(notes, paste0("the proposal has a sign-off rule and records no planned number of tasks, ",
                             "so nothing shows whether this study was gated before at another size"))
  }
  # More seeds on the same tasks is a second look as well.
  planned_seeds <- proposal$seeds
  seeds_run <- if (!is.null(planned_seeds)) improve_seeds(runs, meant)
  if (!is.null(planned_seeds) && seeds_run != planned_seeds) {
    notes <- c(notes, sprintf(paste0("the proposal planned %d seed(s) a task and this is %d: a gate is to ",
                                     "be decided once, at the planned size, since a second look at a ",
                                     "growing study passes a worse arm more often"),
                              planned_seeds, seeds_run))
  }
  caps <- exp_caps(runs)
  # Without `capped`, `errors` decided what became of a run a cap stopped.
  notes <- c(notes, exp_caps_notes(caps, capped %||% if (errors == "count_wrong") "wrong" else "drop"))
  if (spend_unknown > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) do not say what they cost, so the gate could ",
                                     "not check the proposal's budget"), spend_unknown, nrow(runs)))
  }
  if (others_unknown > 0L) {
    notes <- c(notes, sprintf(paste0("%d of %d run(s) of the other arms do not say what they cost, so the ",
                                     "gate could not check the proposal's budget"), others_unknown, sum(!mine)))
  }
  arm_cost <- function(arm) {
    x <- usd[runs$arm == arm & !unknown]
    if (length(x)) mean(x) else NA_real_
  }
  cost <- c(new = arm_cost(ct$new), reference = arm_cost(ct$reference))
  cost_unknown <- any(unknown[runs$arm %in% c(ct$new, ct$reference)])
  reasons <- character(0)
  # Not "add tasks": gating the same study again as it grows is a second look.
  again <- "to try again, register a new proposal and test it on new tasks"
  if (!(lower > -ct$margin)) {
    reasons <- c(reasons, sprintf("the lower end of the interval, %s, is not above minus the margin, %s%s",
                                  format(round(lower, 4)), format(-ct$margin),
                                  if (exact) sprintf(paste0(": the difference does not vary between ",
                                                            "clusters, and %d cluster(s) are too few to ",
                                                            "bound it (%s)"), C, again)
                                  else if (widened) sprintf(paste0(": the interval is no narrower than ",
                                                                   "the exact bound for no variation on ",
                                                                   "%d cluster(s) (%s)"), C, again)
                                  else ""))
  }
  # A score on part of the held-out tasks is not a score on them: the tasks
  # an arm errored on, or was not scored on, are not a random part.
  if (runs_errored > 0L && errors == "fail") {
    reasons <- c(reasons, sprintf(paste0("%d run(s) ended in an error or a budget stop, so the arms ",
                                         "were not scored on every task (an experiment keeps such runs and ",
                                         "does not repeat them: make the study again in a new folder, under ",
                                         "the same proposal, or see the `errors` argument)"), runs_errored))
  }
  if (unscored == "fail" && (runs_unscored > 0L || pairs_unscored > 0L || tasks_unscored > 0L)) {
    reasons <- c(reasons, sprintf(paste0("the arms were not scored on the same tasks: %d run(s) have ",
                                         "no score, %sand %d %s, %d task(s), were not scored under both ",
                                         "arms (score them, or see the `unscored` argument)"),
                                  runs_unscored,
                                  if (runs_not_started > 0L) {
                                    sprintf(paste0("%d run(s) the experiment was meant to make were ",
                                                   "not started, "), runs_not_started)
                                  } else "",
                                  pairs_unscored, pair_word, tasks_unscored))
  }
  coverage_checked <- runs_errored == 0L && runs_unscored == 0L && runs_not_started == 0L &&
    !capped_unscored && pairs_dropped == 0L &&
    tasks_dropped == 0L && uneven == 0L
  if (isTRUE(ct$cost_test)) {
    known <- is.finite(cost[["new"]]) && is.finite(cost[["reference"]])
    # An arm with a run of unknown cost has no cost per run to compare: a mean
    # over the runs that happen to say theirs could pass a dearer arm.
    if (cost_unknown) reasons <- c(reasons, "the cost per run is not known for every run")
    if ((known && !(cost[["new"]] < cost[["reference"]])) || (!known && !cost_unknown)) {
      reasons <- c(reasons, "the new arm did not cost less per run")
    }
  }
  out <- list(verdict = if (length(reasons)) "fail" else "pass", reasons = reasons,
              estimate = est, lower = lower, upper = upper, conf = conf, min_width = min_width,
              interval = if (exact) "exact" else if (widened) "t, widened" else "t", tasks = n,
              clusters = C, margin = ct$margin, cost = cost, spent_usd = spent,
              budget_checked = spend_unknown == 0L && others_unknown == 0L, spend_unknown = spend_unknown,
              registration_checked = unstamped == 0L, runs_unstamped = unstamped,
              heldout_checked = heldout_checked, change_checked = change_checked,
              caps = caps,
              coverage_checked = coverage_checked, runs_unscored = runs_unscored,
              runs_errored = runs_errored, runs_not_started = runs_not_started,
              pairs_dropped = pairs_dropped,
              tasks_dropped = tasks_dropped, tasks_uneven = uneven, unscored = unscored,
              errors = errors, notes = notes,
              proposal = proposal$name, proposal_hash = proposal$hash,
              decided_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  # Only with other arms, so a gate on two keeps its record.
  if (!all(mine)) out$spent_usd_all <- spent_all
  # Only when asked for, so a gate that was not keeps its record.
  if (!is.null(capped)) out$capped <- capped
  if (!is.null(planned)) out$planned_tasks <- planned
  if (!is.null(planned_seeds)) {
    out$planned_seeds <- planned_seeds
    out$seeds <- seeds_run
  }
  if (!is.null(proposal$signoff_rule)) {
    # What a rule needs to know and a person would look up in the runs.
    out$signoff_rule <- proposal$signoff_rule
    out$change <- proposal$change
    two <- arms[c(ct$new, ct$reference)]
    out$arms_matched <- change_checked && !any(improve_no_hash(runs))
    out$arms_caps_off <- as.character(unique(unlist(lapply(two, function(a) a$caps_off))))
    out$runs_listed <- !is.null(meant)
  }
  out$hash <- hr_hash(out)
  structure(out, class = "hr_gate")
}

#' Refuse a table that gives a run twice: its copies would weigh a task's mean
#' toward them. `key` is the task and seed of each run. A run with no seed
#' recorded cannot be told from another run of its task, so it is left.
#' @noRd
improve_check_repeats <- function(runs, key) {
  twice <- duplicated(paste(runs$arm, key, sep = "\r")) & !is.na(runs[["seed"]])
  if (any(twice)) {
    gr_abort(sprintf(paste0("%d run(s) repeat an arm, task and seed that another row has (task(s) %s); ",
                            "give each run once."), sum(twice),
                     improve_list(unique(runs$task[twice]))),
             class = c("hr_gate_duplicate_runs", "gr_bad_setting"))
  }
  invisible(TRUE)
}

#' How many seeds a study ran a task on: the distinct seeds of its runs and of
#' the runs it was meant to make, or the most rows an arm has on one task when
#' that is more, as in a table that records no seed.
#' @noRd
improve_seeds <- function(runs, meant) {
  seeds <- c(if (!is.null(runs[["seed"]])) split_id_text(runs[["seed"]]), meant$seed)
  rows <- max(table(paste(runs$arm, runs$task, sep = "\r")))
  max(length(unique(seeds[!is.na(seeds)])), as.integer(rows))
}

#' The cluster of each task, by task name: the one its runs name, or the task
#' itself when none does. Two labels for one task are an error, since the
#' number of clusters would then depend on the order of the rows.
#' @noRd
improve_clusters <- function(runs) {
  tasks <- unique(runs$task)
  out <- stats::setNames(tasks, tasks)
  label <- runs[["cluster"]]
  if (is.null(label)) return(out)
  label <- as.character(label)
  # A blank label, as an empty cell of a CSV file reads, names no cluster.
  named <- !is.na(label) & nzchar(trimws(label))
  lab <- unique(data.frame(task = runs$task, cluster = label,
                           stringsAsFactors = FALSE)[named, , drop = FALSE])
  two <- unique(lab$task[duplicated(lab$task)])
  if (length(two)) {
    gr_abort(sprintf("Each task must belong to one cluster; %d task(s) carry more than one: %s.",
                     length(two), improve_list(two)),
             class = c("hr_gate_cluster_conflict", "gr_bad_setting"))
  }
  at <- match(tasks, lab$task)
  out[!is.na(at)] <- lab$cluster[at[!is.na(at)]]
  out
}

#' Which runs carry no hash of their arm.
#' @noRd
improve_no_hash <- function(runs) {
  h <- runs[["arm_hash"]]
  if (is.null(h)) rep(TRUE, nrow(runs)) else is.na(h)
}

#' Check that the arms that ran differ by the proposed change and nothing
#' else. TRUE when they do, FALSE when it cannot be told: no `arms`, a
#' change given in words, or a run with no hash of its arm. A difference is
#' an error.
#' @noRd
improve_check_change <- function(proposal, arms, runs) {
  if (is.null(arms)) return(FALSE)
  ct <- proposal$contrast
  two <- c(ct$new, ct$reference)
  if (!is.list(arms) || !all(two %in% names(arms)) ||
      !all(vapply(arms[two], inherits, logical(1), what = "hr_config"))) {
    gr_abort(sprintf("`arms` must hold an hr_config() for '%s' and for '%s'.", ct$new, ct$reference),
             class = "gr_bad_setting")
  }
  refuse_repeats(arms, "in `arms`")
  differs <- function(msg) {
    gr_abort(msg, class = c("hr_gate_change_differs", "gr_bad_setting"))
  }
  if ("arm_hash" %in% names(runs)) for (a in two) {
    h <- unique(stats::na.omit(as.character(runs$arm_hash[runs$arm == a])))
    if (length(h) && !hash_same(exp_arm_hash(arms[[a]]), h)) {
      differs(sprintf("The runs of arm '%s' were not made with the configuration in `arms`.", a))
    }
  }
  if (!is.list(proposal$change)) return(FALSE)
  d <- hr_config_diff(arms[[ct$reference]], arms[[ct$new]])
  # As hr_config() stores them: a named vector given for a map is a list.
  change <- config_plain_values(proposal$change)
  want <- names(change)
  extra <- setdiff(d$setting, want)
  if (length(extra)) {
    differs(sprintf("The arms also differ on %s, which the proposal does not name.",
                    paste(extra, collapse = ", ")))
  }
  got <- vapply(want, function(n) {
    n %in% d$setting && improve_same_value(change[[n]], n, arms[[ct$new]])
  }, logical(1))
  if (!all(got)) {
    differs(sprintf("Arm '%s' does not have the proposed value of %s, or '%s' has it too.", ct$new,
                    paste(want[!got], collapse = ", "), ct$reference))
  }
  !any(improve_no_hash(runs))
}

#' Whether an arm holds the value a proposal gives setting `n`. The value is
#' as a person wrote it, so it is resolved as hr_config() does, over the
#' arm's other settings, and the two values are compared, not their print: a
#' map has its names there and a number all its digits. Something
#' hr_config() does not take is compared as it is.
#' @noRd
improve_same_value <- function(value, n, arm) {
  if (!n %in% names(arm$values)) return(identical(config_show(value), config_show(arm[[n]])))
  mine <- arm$values[arm$given %||% character(0)]
  mine[n] <- list(value)
  value <- tryCatch(suppressWarnings(
    do.call(hr_config, c(list(arm$profile), mine, list(overlay = arm$overlay)))$values[[n]]),
    error = function(e) value)
  # The order of a map's entries says nothing, and its hash leaves it out.
  sorted <- function(v) {
    if (is.list(v) && !is.null(names(v))) v[order(names(v), method = "radix")] else v
  }
  identical(sorted(value), sorted(arm$values[[n]]))
}

#' The runs an experiment was meant to make for the two arms of a contrast:
#' a data frame of `arm`, `task` and `seed` (as text), or NULL when the
#' experiment does not say. It is read from the `not_started` attribute of
#' an hr_experiment() result (the runs the budget left out) and from the
#' `manifest` attribute hr_experiment_read() gives (the tasks and seeds in
#' experiment.json, every one under each arm). The tasks the change was
#' found on are not expected from the manifest: the gate's arms must not run
#' them, though the folder may hold them for other arms. A plain table has
#' neither attribute, and nothing is expected of it beyond its rows.
#' @noRd
improve_meant <- function(x, arms, search_tasks = character(0)) {
  if (!is.data.frame(x)) return(NULL)
  out <- NULL
  ns <- attr(x, "not_started")
  if (is.data.frame(ns) && nrow(ns) && all(c("arm", "task", "seed") %in% names(ns))) {
    out <- data.frame(arm = as.character(ns$arm), task = plain_id_text(ns$task),
                      seed = split_id_text(ns$seed), stringsAsFactors = FALSE)
  }
  mf <- attr(x, "manifest")
  if (is.list(mf)) {
    tasks <- setdiff(plain_id_text(unlist(mf[["tasks"]])), search_tasks)
    seeds <- split_id_text(unlist(mf[["seeds"]]))
    if (length(tasks) && length(seeds)) {
      out <- rbind(out, expand.grid(arm = arms, task = tasks, seed = seeds, stringsAsFactors = FALSE,
                                    KEEP.OUT.ATTRS = FALSE))
    }
  }
  if (is.null(out)) return(NULL)
  out <- unique(out[out$arm %in% arms & !is.na(out$task) & !is.na(out$seed), , drop = FALSE])
  if (nrow(out)) out else NULL
}

#' Refuse runs that started before the proposal was registered, and count
#' the runs that cannot be checked. `started` is the runs' column (NULL when
#' there is none), `registered_at` the proposal's stamp and `n` the number
#' of runs. A stamp with no fraction of a second was cut to its second, so
#' it is before the registration only when its second is before the
#' registration's second; one with a fraction is compared exactly. A stamp
#' that is present and cannot be read is an error, not a pass. Returns the
#' number of runs with no stamp.
#' @noRd
improve_check_registered <- function(started, registered_at, n) {
  reg <- as.numeric(improve_parse_time(registered_at))
  if (length(reg) != 1L || is.na(reg)) {
    gr_abort("The proposal's `registered_at` cannot be read as a time; register it again.",
             class = "gr_bad_setting")
  }
  if (is.null(started)) return(as.integer(n))
  if (is.factor(started)) started <- as.character(started)
  blank <- is.na(started)
  if (is.character(started)) blank <- blank | !nzchar(trimws(started))
  secs <- if (is.character(started) || is.numeric(started) || inherits(started, "POSIXt")) {
    as.numeric(improve_parse_time(started))
  } else rep(NA_real_, length(started))
  bad <- !blank & !is.finite(secs)
  if (any(bad)) {
    gr_abort(sprintf(paste0("The `started` time of %d run(s) cannot be read (%s), so the gate cannot ",
                            "check that they were made after the proposal was registered. Give ISO ",
                            "8601 stamps such as 2026-12-14T10:00:00Z, date-times, or seconds ",
                            "since 1970."),
                     sum(bad), improve_list(unique(as.character(started[bad])))),
             class = c("hr_gate_started_unreadable", "gr_bad_setting"))
  }
  whole <- !blank & secs == floor(secs)
  if (is.character(started)) whole <- whole & !grepl(":[0-9]{2}[.][0-9]", started)
  before <- !blank & ifelse(whole, secs < floor(reg), secs < reg)
  if (any(before)) {
    gr_abort(paste("A run of the experiment started before the proposal was registered;",
                   "a gate decides only on runs made after it."),
             class = c("hr_registration_after_scoring", "gr_bad_setting"))
  }
  sum(blank)
}

#' Parse time stamps to UTC. ISO 8601: "2026-12-14T10:00:00Z", with an
#' offset such as "-0600" or "+05:30" (as hr_experiment() writes the start
#' of each run, in local time), or with none, read as UTC. A number is
#' seconds since 1970 in UTC. NA where a stamp does not parse.
#' @noRd
improve_parse_time <- function(x) {
  if (inherits(x, "POSIXt")) {
    return(as.POSIXct(as.numeric(as.POSIXct(x)), origin = "1970-01-01", tz = "UTC"))
  }
  if (is.numeric(x)) return(as.POSIXct(as.numeric(x), origin = "1970-01-01", tz = "UTC"))
  x <- trimws(as.character(x))
  rx <- paste0("^([0-9]{4}-[0-9]{2}-[0-9]{2})[T ]([0-9]{2}:[0-9]{2}:[0-9]{2}(?:[.][0-9]+)?)",
               "\\s*(Z|[+-][0-9]{2}:?[0-9]{2})?$")
  m <- regmatches(x, regexec(rx, x, perl = TRUE))
  secs <- vapply(m, function(p) {
    if (length(p) != 4L) return(NA_real_)
    t <- as.numeric(as.POSIXct(paste(p[2], p[3]), format = "%Y-%m-%d %H:%M:%OS", tz = "UTC"))
    off <- p[4]
    if (is.na(off) || !nzchar(off) || identical(off, "Z")) return(t)
    d <- gsub(":", "", substring(off, 2), fixed = TRUE)
    mins <- as.numeric(substr(d, 1, 2)) * 60 + as.numeric(substr(d, 3, 4))
    t - (if (startsWith(off, "-")) -1 else 1) * mins * 60
  }, numeric(1))
  as.POSIXct(secs, origin = "1970-01-01", tz = "UTC")
}

#' @export
print.hr_gate <- function(x, ...) {
  cat(sprintf("<hr_gate> %s: %s\n", x$proposal, toupper(x$verdict)))
  cat(sprintf("  new minus reference %+.3f, %g%% interval [%+.3f, %+.3f], margin %s; %d task(s), %d cluster(s)\n",
              x$estimate, 100 * x$conf, x$lower, x$upper, format(x$margin), x$tasks, x$clusters))
  if (length(x$reasons)) cat(paste0("  failed: ", x$reasons), sep = "\n")
  if (length(x$notes)) cat(paste0("  note: ", x$notes), sep = "\n")
  invisible(x)
}

#' A rule that may sign a passed gate
#'
#' `hr_signoff_rule()` states, before a study runs, when its gate may be
#' signed without a person reading it. A person sets the rule and gives it to
#' [hr_propose()], which records it with the proposal; after the gate passes,
#' [hr_signoff()] signs with it only when the rule holds. Nothing uses a rule
#' unless you give one.
#'
#' @section When a rule signs:
#' A person may sign a gate with a note about what it could not check. A rule
#' may not. It signs only when all of these hold:
#' * the gate passed, on a margin no wider than `max_margin`, at a confidence
#'   of at least `min_conf`, on at least `min_clusters` clusters, with the
#'   exact floor under its interval;
#' * when the proposal records a planned number of tasks and of seeds, as one
#'   from [hr_design_study()] does, the gate decided on those numbers: not
#'   fewer, and not a study extended after it was looked at;
#' * the proposal lists the tasks the change was found on, and no run used one;
#' * every run says when it started and what it cost;
#' * every run the experiment was meant to make was made, scored and used, so
#'   the gate was given the experiment itself or its folder;
#' * the gate was given `arms`, every run carries the hash of its arm, and the
#'   arms differ by the proposed change alone;
#' * no cap was off, and no cap stopped a run.
#'
#' A rule never signs a change to a cap, to safety, to acceptance or to
#' anything else a profile may not hold, nor one given in words, such as a
#' change to code, tests or graders. It changes no default of the package.
#'
#' A proposal you write with [hr_propose()] records no planned size, and a
#' rule cannot tell whether such a study was gated before (see "Decide once"
#' in [hr_gate()]). Set `min_clusters` to the number of clusters you plan, so
#' the rule cannot sign earlier, and `max_usd` in the proposal to what that
#' study costs, so it cannot grow much past it.
#'
#' @param id A short name for the rule.
#' @param by The person who sets it: a name, or an [hr_decider()] of kind
#'   `"person"`.
#' @param max_margin The widest margin it signs, in (0, 1).
#' @param min_clusters The fewest clusters it signs on, 2 or more.
#' @param min_conf The lowest confidence level it signs at, 0.95 or more and
#'   below 1.
#' @return An object of class `hr_signoff_rule`: a list of the arguments.
#' @seealso [hr_propose()], [hr_signoff()], [hr_register_profile()],
#'   `vignette("experiments")`, section "Sign-off"
#' @family harness
#' @export
#' @examples
#' hr_signoff_rule("no-worse-by-5", by = "A. Person", max_margin = 0.05)
hr_signoff_rule <- function(id, by, max_margin = 0.05, min_clusters = 30L, min_conf = 0.95) {
  plain_args()
  if (!is_nonblank(id)) gr_abort("`id` must be a non-empty string.", class = "gr_bad_setting")
  if (missing(by) || (!inherits(by, "hr_decider") && !is_nonblank(by))) {
    gr_abort("`by` must name the person who sets the rule.", class = "gr_bad_setting")
  }
  who <- hr_decider(by)
  if (!identical(who$decided_by, "person")) {
    gr_abort("Only a person sets a sign-off rule: `by` is not one.", class = "gr_bad_setting")
  }
  one <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x)
  if (!one(max_margin) || max_margin <= 0 || max_margin >= 1) {
    gr_abort("`max_margin` must be a number in (0, 1).", class = "gr_bad_setting")
  }
  if (!one(min_clusters) || min_clusters < 2 || min_clusters != floor(min_clusters)) {
    gr_abort("`min_clusters` must be a whole number, 2 or more.", class = "gr_bad_setting")
  }
  if (!one(min_conf) || min_conf < 0.95 || min_conf >= 1) {
    gr_abort("`min_conf` must be at least 0.95 and below 1.", class = "gr_bad_setting")
  }
  structure(list(id = id, by = who$id, max_margin = max_margin, min_clusters = min_clusters,
                 min_conf = min_conf), class = "hr_signoff_rule")
}

#' @export
print.hr_signoff_rule <- function(x, ...) {
  cat(sprintf("<hr_signoff_rule> %s, set by %s\n  margin up to %s, %s or more clusters, confidence %s or more\n",
              x$id, x$by, format(x$max_margin), format(x$min_clusters), format(x$min_conf)))
  invisible(x)
}

#' Why a rule may not sign a gate, one reason each; empty when it may.
#' @noRd
signoff_rule_problems <- function(gate, rule) {
  off <- unique(c(setdiff(gate$caps$caps_off, ""), gate$arms_caps_off))
  yes <- function(x, why) if (!isTRUE(x)) why
  c(yes(gate$margin <= rule$max_margin, "the margin is wider than the rule allows"),
    yes(gate$conf >= rule$min_conf, "the confidence level is lower than the rule asks for"),
    yes(gate$clusters >= rule$min_clusters,
        sprintf("it has %d cluster(s) and the rule asks for %s", gate$clusters,
                format(rule$min_clusters))),
    if (!is.null(gate$planned_tasks)) {
      yes(gate$tasks == gate$planned_tasks,
          sprintf("it has %d task(s) and the proposal planned %d", gate$tasks, gate$planned_tasks))
    },
    if (!is.null(gate$planned_seeds)) {
      yes(gate$seeds == gate$planned_seeds,
          sprintf("it has %d seed(s) a task and the proposal planned %d", gate$seeds,
                  gate$planned_seeds))
    },
    yes(identical(gate$min_width, "exact"), "the gate's interval had no floor under its width"),
    yes(gate$heldout_checked, "nothing shows the tasks are new to the change"),
    yes(gate$registration_checked, "some run does not say when it started"),
    yes(gate$budget_checked, "some run does not say what it cost"),
    yes(gate$coverage_checked, "some run was not made, not scored or not used"),
    yes(gate$runs_listed, "the runs came without the experiment's own list of them"),
    yes(gate$change_checked, "the arms were not checked against the proposed change"),
    yes(gate$arms_matched, "some run does not carry the hash of its arm"),
    yes(!length(off), sprintf("a cap was off: %s", paste(off, collapse = ", "))),
    yes(!is.null(gate$caps) && sum(gate$caps$capped) == 0, "a cap stopped some run"))
}

#' Sign off a passed gate
#'
#' `hr_signoff()` records that a person read a passed [hr_gate()] and accepts
#' its change, or that a rule registered with the proposal holds. It is a record, not an action: it changes no setting and no
#' default. A failed gate cannot be signed (an error of class
#' `hr_gate_failed`), nor can a gate whose content changed since it was
#' decided.
#'
#' @param gate A passed [hr_gate()].
#' @param by Who signs: a person's name, or an [hr_decider()] when a rule or
#'   a model accepted the gate. Leave it out with `rule`.
#' @param note Anything the person wants kept with the signature.
#' @param rule The [hr_signoff_rule()] registered with the proposal, to sign
#'   without a person, or `NULL` (the default). A rule that is not the one
#'   registered, or that does not hold, is an error of class
#'   `hr_signoff_rule_failed` that lists every reason.
#' @return An object of class `hr_signoff`: a list with `proposal`,
#'   `proposal_hash`, `gate_hash`, `registration_checked` (from the gate:
#'   `FALSE` when some run carried no start time, so the gate could not check
#'   it was made after the proposal was registered), `budget_checked` (from
#'   the gate: `FALSE` when some run did not say what it cost, so the gate
#'   could not check the proposal's budget), `coverage_checked` (from the
#'   gate: `FALSE` when some run of the two arms was left out of the test or
#'   counted as wrong without a score), `heldout_checked` and
#'   `change_checked` (from the gate), `capped_runs` (how many runs a cap
#'   stopped), `caps_off` (the caps that were off in some run), `by`,
#'   `decided_by` (`"person"`, `"rule"` or `"model"`), `reason`, `note`,
#'   `signed_at` and `hash`. Signed by a rule, it also holds the `rule`, the
#'   `change`, its measured `quality_loss` and `quality_loss_upper`, the
#'   upper bound of that loss from the gate's interval.
#'   [hr_register_profile()] takes it as `values`.
#' @seealso [hr_gate()], [hr_propose()], [hr_signoff_rule()],
#'   `vignette("experiments")`, section "Sign-off"
#' @family harness
#' @export
#' @examples
#' p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
#'                 change = list(prompt = "short"), hypothesis = "As good, and cheaper.",
#'                 max_usd = 5)
#' runs <- data.frame(arm = rep(c("short", "long"), 40), task = rep(paste0("h", 1:40), each = 2),
#'                    correct = TRUE, spent_usd = rep(c(0.01, 0.02), 40))
#' hr_signoff(hr_gate(p, runs), by = "A. Person", note = "Read the runs.")
hr_signoff <- function(gate, by, note = "", rule = NULL) {
  if (!inherits(gate, "hr_gate")) gr_abort("`gate` must come from hr_gate().", class = "gr_bad_setting")
  g <- unclass(gate)
  h <- g$hash
  g$hash <- NULL
  if (!hash_same(hr_hash(g), h)) {
    gr_abort("The gate changed after it was decided.", class = c("hr_gate_changed", "gr_bad_setting"))
  }
  if (!identical(gate$verdict, "pass")) {
    gr_abort(sprintf("A failed gate cannot be signed off: %s.", paste(gate$reasons, collapse = "; ")),
             class = c("hr_gate_failed", "gr_bad_setting"))
  }
  if (!is.null(rule)) {
    if (!inherits(rule, "hr_signoff_rule")) {
      gr_abort("`rule` must come from hr_signoff_rule().", class = "gr_bad_setting")
    }
    if (!missing(by)) {
      gr_abort("Give `by` or `rule`, not both: a rule signs in its own name.",
               class = "gr_bad_setting")
    }
    why <- if (!identical(unclass(rule), gate$signoff_rule)) {
      "it is not the rule registered with the proposal"
    } else signoff_rule_problems(gate, rule)
    if (length(why)) {
      gr_abort(sprintf("The rule '%s' may not sign this gate: %s. A person may still read and sign it.",
                       rule$id, paste(why, collapse = "; ")),
               class = c("hr_signoff_rule_failed", "gr_bad_setting"))
    }
    profile_check_values(gate[["change"]])
    by <- hr_decider(rule$id, "rule",
                     reason = sprintf("Every condition of the rule %s set held.", rule$by))
  }
  if (!inherits(by, "hr_decider") && !is_nonblank(by)) {
    gr_abort("`by` must name the person who signs.", class = "gr_bad_setting")
  }
  who <- hr_decider(by)
  out <- list(proposal = gate$proposal, proposal_hash = gate$proposal_hash, gate_hash = h,
              registration_checked = isTRUE(gate$registration_checked),
              budget_checked = isTRUE(gate$budget_checked),
              coverage_checked = isTRUE(gate$coverage_checked),
              heldout_checked = isTRUE(gate$heldout_checked),
              change_checked = isTRUE(gate$change_checked),
              capped_runs = sum(gate$caps$capped),
              caps_off = setdiff(unique(gate$caps$caps_off), ""),
              by = who$id, decided_by = who$decided_by, reason = who$reason,
              note = as_chr1(note, ""),
              signed_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"))
  if (!is.null(rule)) {
    out$rule <- unclass(rule)
    out$change <- gate[["change"]]
    out$quality_loss <- max(0, -gate$estimate)
    out$quality_loss_upper <- max(0, -gate$lower)
  }
  out$hash <- hr_hash(out)
  structure(out, class = "hr_signoff")
}

#' @export
print.hr_signoff <- function(x, ...) {
  # A signature kept from before the kind was recorded holds a name alone.
  by <- format(hr_decider(x$by, x$decided_by %||% "person"))
  cat(sprintf("<hr_signoff> %s, signed by %s at %s\n  gate %s\n", x$proposal, by,
              x$signed_at, substr(x$gate_hash, 1, 12)))
  if (!isTRUE(x$registration_checked)) {
    cat("  note: the gate could not check that every run was made after the proposal was registered\n")
  }
  if (!isTRUE(x$budget_checked)) {
    cat("  note: the gate could not check the proposal's budget, since not every run says what it cost\n")
  }
  if (!isTRUE(x$coverage_checked)) {
    cat("  note: the gate left out, or counted as wrong, runs that were not scored under both arms\n")
  }
  if (isFALSE(x$heldout_checked)) {
    cat("  note: no held-out check was made: the proposal lists no search tasks\n")
  }
  if (isTRUE(x$capped_runs > 0)) cat(sprintf("  note: a cap stopped %d run(s)\n", x$capped_runs))
  if (length(x$caps_off)) {
    cat(sprintf("  note: some runs had no limit on %s\n", paste(x$caps_off, collapse = ", ")))
  }
  invisible(x)
}
