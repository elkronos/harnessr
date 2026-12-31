# agent-experiment.R: coding-agent runs as experiment runs, and the task
# sets and reference configuration experiments are measured on.
#
# hr_experiment() in the core drives arms x tasks x seeds and knows nothing
# of agents. ag_experiment_runner() is the runner it calls for agent runs:
# one ag_run() in the experiment's run folder, turned into the record the
# core writes. A task set is a frozen, versioned list of task specifications
# whose version is the hash of its content, so a changed set can never pass
# for the old one; the reference configuration is pinned by hash so a change
# to the defaults shows up as a different reference.

#' Agent runs as experiment runs
#'
#' Makes the `runner` [hr_experiment()] calls for coding-agent runs: each
#' arm is an [hr_config()] (or an [ag_edits_arm()] or [ag_swarm_arm()], which
#' make several runs of a task), each task an [ag_task()], and each run an
#' [ag_run()] in the run folder the experiment gives it. A run counts as
#' solved when it ends `"passed"`, as unscored (`NA`) when the task has no
#' tests (`"submitted"`), and as not solved otherwise. A run that Ctrl+C ended
#' is no result: it stops the experiment with an error of class
#' `ag_run_interrupted`, and the same call makes it again and goes on.
#'
#' All runs of a task start from one commit: the one its `ref` named when the
#' experiment first ran it, kept in `start-commits.json` in the experiment's
#' folder. A branch that moves later changes nothing. For the newer code, use a
#' new folder.
#'
#' @param client The client every run uses, or a function `(arm, seed)`
#'   that returns one, for arms that differ in model.
#' @param model The model to ask, or `NULL` for each configuration's
#'   `model.actor`. Given together with an arm whose `model.actor` names
#'   another model, it stops the experiment before its first run (class
#'   `ag_arm_overridden`): every arm would be the same model.
#' @param sandbox The sandbox kind, as in [ag_run()]. Not to be given when
#'   the arms differ on `safety.sandbox`, for the same reason.
#' @param ... Passed to every run's sandbox, such as `memory` and `cpus` for
#'   `"container"` (see [ag_sandbox()] and [ag_sandbox_size()]).
#' @return A function `(arm, task, seed, run_dir)` returning the run's
#'   record: `correct`, `status`, `stop_reason`, `spent_usd` (`NA` when the
#'   run asked a model with no registered price, so its cost is unknown and
#'   [hr_experiment()] counts it as `run_usd`), `steps`,
#'   `calls`, `rounds` (test rounds), `denials`, `patch_lines`, and the
#'   metrics of `result.json` (tokens, seconds, compactions, refusals),
#'   with `cap_hit` naming the cap that stopped a `"budget"` run, `model`
#'   the model that ran, `caps_off` the caps that were off or could not act
#'   (joined with `;`, `NA` for none), `usd_cap_unenforced`,
#'   `ignored_files` and `ignored_included` (how many new files a
#'   `.gitignore` covers the patch leaves out, and how many it holds; with
#'   the first above 0 a pass may not follow from the patch alone), and
#'   `failure_kind`, why a run that did not pass failed (`NA` for one that
#'   passed or had no tests). A run with `knowledge.sources` also has
#'   `knowledge_calls`, how often the agent looked something up there.
#'   [hr_experiment_bench()] uses `failure_kind`. The kinds:
#'   `"no_patch"` (no change to the code); `"tests_failed:visible"` (the
#'   tests the model could run still failed); `"tests_failed:hidden_only"`
#'   (the visible tests passed, the hidden ones failed);
#'   `"tests_failed:never_ran"` (no visible test ran before the end by any
#'   route: no run_tests call, no test command through bash, no visible
#'   gate round); `"tests_failed:bash_only"` (tests ran only as commands
#'   through bash); `"tests_failed"` (none of
#'   those); `"cap:<limit>"`, such as `"cap:max_usd"`; `"guard:<name>"`,
#'   such as `"guard:repeat"`; `"verifier"` (the tests passed, and the
#'   verifier that `verifier.kind` names turned the change down);
#'   `"ignored_files"` (the tests passed with a file the patch leaves out, under
#'   `safety.ignored_files = "fail"`); `"denied"`;
#'   `"stopped"`; `"model_error"`; `"oom"` (the test run ran out of memory);
#'   `"secret"` (the output carried a credential and was withheld);
#'   `"task_invalid"`; and `"other"`.
#' @seealso [hr_experiment()], [ag_run()], [ag_task_set()],
#'   `vignette("experiments")`, section "Coding-agent runs as experiment runs"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' runner <- ag_experiment_runner(scripted_model(2), model = "mock-model", sandbox = "copy")
#' arms <- list(ref = hr_config("automated"),
#'              short = hr_config("automated", budget.max_steps = 10))
#' ex <- hr_experiment(arms, list(task), runner, tempfile("experiment-"), seeds = 1,
#'                     max_usd = 1, run_usd = 0.1)
#' ex[, c("arm", "task", "correct", "status")]
#'
#' # A real study needs more: tasks from a set, five seeds or more, and the
#' # reference again as a rerun arm, named in `reruns`:
#' #   arms$ref_rerun <- arms$ref
#' #   ex <- hr_experiment(arms, ag_task_set_tasks(set), runner, "study", seeds = 1:5,
#' #                       reruns = "ref_rerun", max_usd = 10, run_usd = 0.5)
#' #   hr_experiment_report(ex, "ref", rerun = "ref_rerun")
ag_experiment_runner <- function(client, model = NULL, sandbox = NULL, ...) {
  ag_runner_build(client, model, sandbox, list(...))
}

#' Refuse arms that a runner's own `model` or `sandbox` would run as
#' something else than they say. One model for every arm is the same as no
#' test of the model, so any arm naming another is refused; a sandbox may
#' stand in for the one every arm names (a dry run on a copy), but not where
#' the arms differ on it.
#' @noRd
ag_check_arms <- function(arms, model = NULL, sandbox = NULL) {
  # An arm that makes several runs of a task makes them on its configuration.
  arms <- lapply(arms, function(a) {
    if (inherits(a, c("ag_edits_arm", "ag_swarm_arm"))) a$config else a
  })
  arms <- Filter(function(a) inherits(a, "hr_config"), arms)
  own <- lapply(arms, function(a) a$values[["model.actor"]])
  off <- names(arms)[vapply(own, function(m) {
    !is.null(model) && !is.null(m) && !identical(m, model)
  }, logical(1))]
  if (length(off)) {
    ag_abort(sprintf(paste0("Arm(s) %s set model.actor, and the runner's `model` (\"%s\") would ",
                            "run in its place. Leave `model` out of ag_experiment_runner(), or ",
                            "take model.actor out of the arms."), paste(off, collapse = ", "),
                     model), c("ag_arm_overridden", "hr_experiment_input_changed", "gr_bad_setting"))
  }
  boxes <- unique(lapply(arms, function(a) a$values[["safety.sandbox"]]))
  if (!is.null(sandbox) && length(boxes) > 1L) {
    ag_abort(paste0("The arms differ on safety.sandbox, and the runner's `sandbox` would run in ",
                    "place of each. Leave `sandbox` out of ag_experiment_runner(), or take ",
                    "safety.sandbox out of the arms."),
             c("ag_arm_overridden", "hr_experiment_input_changed", "gr_bad_setting"))
  }
  invisible(NULL)
}

#' The runner itself. `check = FALSE` is for a caller that has settled which
#' arms run on `model` already (ag_calibrate()).
#' @noRd
ag_runner_build <- function(client, model = NULL, sandbox = NULL, sandbox_args = list(),
                            check = TRUE) {
  force(client); force(model); force(sandbox); force(sandbox_args)
  seen <- character(0)
  warned <- FALSE
  runner <- function(arm, task, seed, run_dir) {
    edits <- inherits(arm, "ag_edits_arm")
    swarm <- inherits(arm, "ag_swarm_arm")
    if (!edits && !swarm && !inherits(arm, "hr_config")) {
      ag_abort(paste("Each arm of an agent experiment must be an hr_config(), an ag_edits_arm()",
                     "or an ag_swarm_arm()."), "gr_bad_setting")
    }
    if (!inherits(task, "ag_task")) {
      ag_abort("Each task of an agent experiment must be an ag_task().", "gr_bad_setting")
    }
    if (check) ag_check_arms(list(arm = arm), model)
    cl <- if (is.function(client)) client(arm, seed) else client
    # The seed is the run's draw, so a response cache keys each seed apart.
    # Without a draw a second run of a task whose requests are the same is
    # the first run's replies again: one sample counted twice.
    draw <- if ("draw_index" %in% names(formals(ag_run))) {
      list(draw_index = ag_seed_draw(seed))
    }
    if (is.null(draw) && !warned && task$id %in% seen && ag_client_cached(cl)) {
      warned <<- TRUE
      warning(structure(class = c("ag_cache_one_sample", "warning", "condition"), list(
        message = paste0("The client has a response cache (hr_cache_client()) and an agent ",
                         "run has no draw index: runs of a task whose requests are the same ",
                         "(other seeds, a rerun arm) replay the first run from the cache. ",
                         "They are one sample, not several. Detach the cache with ",
                         "hr_cache_client(client, NULL) to sample each run."), call = NULL)))
    }
    seen <<- union(seen, task$id)
    # An arm of several runs counts the look-ups of them all, and only when a
    # person gave it something to look in.
    looked <- 0
    counted <- function(rec, config) {
      if (length(config$values[["knowledge.sources"]])) rec$knowledge_calls <- looked
      rec
    }
    once <- function(config, dir, work = task, args = sandbox_args) {
      res <- do.call(ag_run, c(list(work, cl, config, model = model, run_dir = dir,
                                    sandbox = sandbox), draw, args))
      ag_run_not_cut(res)
      rec <- ag_runner_record(res, cl)
      if (length(config$values[["knowledge.sources"]])) looked <<- looked + ag_knowledge_calls(res)
      list(res = res, rec = rec)
    }
    if (edits) return(counted(ag_edits_run(arm, task, run_dir, once, cl, model), arm$config))
    if (swarm) {
      # Only the merged change is handed over, not each part's.
      each <- sandbox_args[setdiff(names(sandbox_args), "deliver")]
      rec <- ag_swarm_run(arm, task, run_dir, function(config, dir, work, whole = FALSE) {
        once(config, dir, work, if (whole) sandbox_args else each)
      }, cl, model, sandbox, sandbox_args, draw)
      return(counted(rec, arm$config))
    }
    rec <- once(arm, run_dir)$rec
    counted(rec, arm)
  }
  # hr_experiment() calls this with every arm before the first run.
  attr(runner, "details") <- c(list(kind = "coding agent", client = client, model = model,
                                    sandbox = sandbox), sandbox_args)
  if (check) attr(runner, "check_arms") <- function(arms) ag_check_arms(arms, model, sandbox)
  attr(runner, "check_tasks") <- function(arms, tasks) {
    ag_swarm_check_tasks(arms, tasks)
    ag_notes_check_tasks(arms, tasks)
  }
  attr(runner, "start_tasks") <- ag_pin_tasks
  runner
}

#' Refuse a run that Ctrl+C ended as a result: ag_run() returns it as any
#' other, and it says nothing about the arm. hr_experiment() then notes what it
#' spent, starts no other run, and makes this one again in the next call.
#' @noRd
ag_run_not_cut <- function(res) {
  if (identical(res$stop_reason, "interrupt")) {
    ag_abort("The run was interrupted. Make the same call again to go on.",
             c("ag_run_interrupted", "hr_experiment_input_changed"))
  }
  invisible(res)
}

#' Tasks with `ref` as the commit it named when the experiment in `dir` first ran
#' them, so that runs that are compared start from the same code. The commits are
#' kept in the folder, for a later call. Where a repository was made again its
#' commits are others: the task then starts from what `ref` names there, with a
#' warning when the files are not the same. A task keeps its hash. With
#' `keep = FALSE` it only says where the tasks would start: it writes nothing and
#' does not warn.
#' @noRd
ag_pin_tasks <- function(tasks, dir, keep = TRUE) {
  f <- file.path(dir, "start-commits.json")
  kept <- if (file.exists(f)) jsonlite::fromJSON(f, simplifyVector = FALSE) else list()
  # The commit and its tree, or NULL for a `ref` the repository does not have:
  # the run says so itself.
  ask <- function(repo, ref) {
    got <- tryCatch(ag_git(c("-C", repo, "rev-parse", paste0(ref, c("^{commit}", "^{tree}")))),
                    error = function(e) NULL)
    if (length(got) == 2L) list(ref = ref, commit = got[1], tree = got[2])
  }
  now <- list()
  new <- FALSE
  for (n in names(tasks)) {
    t <- tasks[[n]]
    if (!inherits(t, "ag_task") || !ag_is_string(t$repo) || !ag_is_string(t$ref)) next
    if (grepl("^[0-9a-f]{40}$", t$ref)) next
    had <- kept[[n]]
    if (identical(had$ref, t$ref) && !is.null(ask(t$repo, had$commit))) {
      tasks[[n]]$ref <- had$commit
      next
    }
    # Tasks on one branch start together.
    key <- paste(t$repo, t$ref)
    if (is.null(now[[key]])) now[[key]] <- ask(t$repo, t$ref)
    if (is.null(now[[key]])) next
    tasks[[n]]$ref <- now[[key]]$commit
    if (!identical(had$ref, t$ref)) {
      kept[[n]] <- now[[key]]
      new <- TRUE
    } else if (keep && !identical(had$tree, now[[key]]$tree)) {
      warning(structure(class = c("ag_start_changed", "warning", "condition"), list(
        message = sprintf(paste("Task '%s' starts from other code than its earlier runs in '%s': commit %s is",
                                "not in its repository, where '%s' is now %s."), n, dir,
                          substr(had$commit, 1L, 12L), t$ref, substr(now[[key]]$commit, 1L, 12L)),
        call = NULL)))
    }
  }
  if (new && keep) ag_write_json(kept, f)
  tasks
}

#' The record of one agent run, as [hr_experiment()] writes it.
#' @noRd
ag_runner_record <- function(res, cl) {
  m <- res$metrics %ag||% list()
  cap <- if (identical(res$status, "budget")) ag_cap_hit(res$stop_reason) else NA
  rec <- c(list(correct = switch(res$status, passed = TRUE, submitted = NA, FALSE),
         status = res$status, stop_reason = res$stop_reason %ag||% NA,
         # NA, a cost that is not known, is passed on as it is.
         spent_usd = res$spent_usd %ag||% 0, steps = res$steps %ag||% NA,
         calls = res$calls %ag||% NA, rounds = length(res$rounds),
         denials = res$denials %ag||% 0L, patch_lines = res$patch_lines %ag||% 0L,
         cap_hit = cap,
         # The model that ran, and the caps that could not stop the run.
         model = res$model %ag||% ag_client_model(cl) %ag||% NA_character_,
         caps_off = if (length(res$caps_off)) paste(res$caps_off, collapse = ";") else
           NA_character_,
         usd_cap_unenforced = isTRUE(res$usd_cap_unenforced),
         run_id = res$run_id %ag||% NA,
         # New files a .gitignore covers: those the patch leaves out, so a
         # pass may not follow from the patch alone, and those it holds.
         ignored_files = length(res$ignored_files),
         ignored_included = length(res$ignored_included)),
    m[vapply(m, function(v) is.atomic(v) && length(v) == 1L, logical(1))])
  # A run that failed before its loop started has no metrics: its failure
  # kind is on the result itself.
  if (is.null(rec$failure_kind)) rec$failure_kind <- res$failure_kind %ag||% NA
  rec
}

#' A seed as a draw index: a whole number above 0, a different one for each
#' whole seed from 0 up. Any other seed gives 1.
#' @noRd
ag_seed_draw <- function(seed) {
  ok <- is.numeric(seed) && length(seed) == 1L && !is.na(seed) && seed >= 0 &&
    seed == round(seed) && seed < .Machine$integer.max
  if (ok) as.integer(seed) + 1L else 1L
}

#' Whether a client has a response cache attached: detaching it changes the
#' client only when it has one.
#' @noRd
ag_client_cached <- function(client) {
  tryCatch(!identical(hr_cache_client(client, NULL), client), error = function(e) FALSE)
}

#' Versioned task sets
#'
#' A task set is a frozen list of coding tasks that experiments are
#' measured on. `ag_task_set()` builds one from task specifications and
#' gives it a version, the first 12 characters of the hash of its content:
#' change a prompt, a test or a file and the set gets a new version.
#' `ag_task_set_write()` saves it as `<name>-<version>.json`, and
#' `ag_task_set_read()` reads it back and refuses a file whose content no
#' longer matches its version (class `ag_task_set_changed`).
#' `ag_task_set_tasks()` turns the specifications into [ag_task()]s.
#'
#' A specification is a list with `id`, `prompt` and `test` (as in
#' [ag_task()]), optionally `ref`, `protected`, `hidden`, `cluster`,
#' `replaced`, `family`, `size`, `tags` and `test_parse`, and
#' where its repository comes from: either `files`, a named list of file
#' contents from which a small git repository is made (a toy task), or
#' `repo = TRUE` for a task on the repository given to
#' `ag_task_set_tasks()` (a task mined from that repository's history,
#' whose `ref` is the commit it starts from). The toy set shipped with the
#' package is `system.file("agent-tasks", "toy.json", package =
#' "harnessr")`.
#'
#' The names in `files` and `hidden` are paths inside the repository:
#' relative, with no `..` or `.git` step, each given once. Any other name is
#' refused with an error of class `gr_bad_setting`. The version is the same
#' in every locale. A set written by an earlier version of harnessr, whose
#' `protected` paths were ordered by the locale it was written in, still
#' reads: it keeps the version in its file.
#'
#' `ag_task_set_write()` writes plain ASCII JSON: other characters, and the
#' second hyphen of a double hyphen, are `\u` escapes, so the file reads
#' the same in every locale and code quoted in a task passes text checks.
#'
#' @param specs A list of task specifications (not [ag_task()]s).
#' @param name The set's name: letters, digits, `.`, `_` and `-`.
#' @param set An `ag_task_set`.
#' @param dir The folder to write to.
#' @param path A file written by `ag_task_set_write()`.
#' @param repo The repository for specifications with `repo = TRUE`.
#' @param x An `ag_task_set`.
#' @param ... Ignored.
#' @return `ag_task_set()` and `ag_task_set_read()` return an object of
#'   class `ag_task_set`, a list with `name`, `version` and `specs`.
#'   `ag_task_set_write()` returns the file's path. `ag_task_set_tasks()`
#'   returns a named list of [ag_task()]s.
#' @seealso [hr_experiment()], [ag_reference_config()],
#'   `vignette("experiments")`, section "Task sets"
#' @family agent
#' @export
#' @examples
#' set <- ag_task_set(list(list(
#'   id = "add-one", prompt = "Make f() add one.", test = "testthat",
#'   files = list("R/a.R" = "f <- function(x) x\n",
#'                "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 2))\n"))),
#'   name = "tiny")
#' set
#' f <- ag_task_set_write(set, tempdir())
#' identical(ag_task_set_read(f)$version, set$version)
ag_task_set <- function(specs, name) {
  ag_plain_args()
  ag_task_set_build(specs, name)
}

#' ag_task_set(), with `protected_as_given` for a set read from a file: the
#' `protected` paths of each task are then kept in the file's order.
#' @noRd
ag_task_set_build <- function(specs, name, protected_as_given = FALSE) {
  if (!ag_is_string(name) || !grepl("^[A-Za-z0-9_.-]+$", name)) {
    ag_abort("`name` must use only letters, digits, '.', '_' and '-'.", "gr_bad_setting")
  }
  if (!is.list(specs) || !length(specs)) {
    ag_abort("`specs` must be a non-empty list of task specifications.", "gr_bad_setting")
  }
  specs <- lapply(specs, ag_task_spec_check, protected_as_given = protected_as_given)
  ids <- vapply(specs, function(s) s$id, character(1))
  if (anyDuplicated(ids)) ag_abort("Task ids in a set must be unique.", "gr_bad_setting")
  names(specs) <- NULL
  structure(list(name = name, version = ag_task_set_version(specs), specs = specs),
            class = "ag_task_set")
}

#' @rdname ag_task_set
#' @export
print.ag_task_set <- function(x, ...) {
  cat(sprintf("<ag_task_set> %s, version %s, %d task(s)\n", x$name, x$version,
              length(x$specs)))
  for (s in utils::head(x$specs, 10L)) {
    cat(sprintf("  %-24s %s\n", s$id, substr(gsub("\\s+", " ", s$prompt), 1L, 60L)))
  }
  if (length(x$specs) > 10L) cat(sprintf("  ... and %d more\n", length(x$specs) - 10L))
  invisible(x)
}

#' @rdname ag_task_set
#' @export
ag_task_set_write <- function(set, dir) {
  if (!inherits(set, "ag_task_set")) ag_abort("`set` must come from ag_task_set().",
                                               "gr_bad_setting")
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  path <- file.path(dir, sprintf("%s-%s.json", set$name, set$version))
  txt <- jsonlite::toJSON(ag_marked(unclass(set)), auto_unbox = TRUE, pretty = TRUE, null = "null",
                          digits = NA)
  writeLines(ag_json_ascii(txt), path, useBytes = TRUE)
  path
}

#' `x` with the UTF-8 text and names in it marked as such, at any depth. Text
#' with no mark is written to JSON by the session's encoding: in a C locale
#' each byte that is not ASCII would become a code such as <c3>.
#' @noRd
ag_marked <- function(x) {
  mark <- function(s) {
    bare <- !is.na(s) & Encoding(s) == "unknown" & validUTF8(s)
    if (any(bare)) Encoding(s[bare]) <- "UTF-8"
    s
  }
  # An environment, such as a trace, or a function stays as it is.
  if (is.environment(x) || is.function(x)) return(x)
  if (is.character(x)) x <- mark(x)
  if (is.list(x)) {
    at <- attributes(x)
    x <- lapply(unclass(x), ag_marked)
    attributes(x) <- at
  }
  if (!is.null(names(x))) names(x) <- mark(names(x))
  x
}

#' JSON text as plain ASCII: every other character, and the second hyphen of
#' a double hyphen, written as a \u escape. The file reads back to the same
#' strings, reads the same in every locale, and code quoted in a task (a mined
#' test file, say) does not trip a check on dashes in added lines.
#' @noRd
ag_json_ascii <- function(txt) {
  txt <- enc2utf8(paste(txt, collapse = "\n"))
  cp <- utf8ToInt(txt)
  if (!length(cp) || anyNA(cp)) return(txt)
  esc <- function(u) sprintf("\\u%04x", u)
  out <- character(length(cp))
  plain <- cp < 128L
  out[plain] <- strsplit(intToUtf8(cp[plain]), "", fixed = TRUE)[[1]]
  hy <- which(cp == 45L)
  hy <- hy[hy > 1L & cp[pmax(hy - 1L, 1L)] == 45L]
  out[hy] <- esc(45L)
  bmp <- !plain & cp < 65536L
  out[bmp] <- esc(cp[bmp])
  astral <- which(cp >= 65536L)
  v <- cp[astral] - 65536L
  out[astral] <- paste0(esc(55296L + v %/% 1024L), esc(56320L + v %% 1024L))
  paste(out, collapse = "")
}

#' @rdname ag_task_set
#' @export
ag_task_set_read <- function(path) {
  if (!ag_is_string(path) || !file.exists(path)) {
    ag_abort(sprintf("No task set file '%s'.", path %ag||% ""), "gr_bad_setting")
  }
  x <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  specs <- lapply(x$specs, ag_task_spec_restore)
  set <- ag_task_set(specs, x$name)
  if (!identical(set$version, x$version)) {
    # Before the order of `protected` was fixed, it was the order of the
    # locale the set was written in. Such a file holds its paths in that
    # order: hashed as it holds them, an unchanged file gives its version,
    # and the set keeps it, so results recorded under it still match.
    as_written <- ag_task_set_build(specs, x$name, protected_as_given = TRUE)
    if (identical(as_written$version, x$version)) return(as_written)
  }
  if (!identical(set$version, x$version)) {
    ag_abort(sprintf(paste0("The task set in '%s' says version %s, but its content hashes to %s: ",
                            "it was changed after it was written. Give the changed set a new ",
                            "name or write it again."), path, x$version, set$version),
             "ag_task_set_changed")
  }
  set
}

#' @rdname ag_task_set
#' @export
ag_task_set_tasks <- function(set, repo = NULL) {
  if (!inherits(set, "ag_task_set")) ag_abort("`set` must come from ag_task_set().",
                                               "gr_bad_setting")
  out <- lapply(set$specs, function(s) {
    root <- if (!is.null(s$files)) {
      ag_toy_repo(s$files)
    } else {
      if (!ag_is_string(repo) || !dir.exists(repo)) {
        ag_abort(sprintf("Task '%s' runs on a repository: give `repo`.", s$id), "gr_bad_setting")
      }
      repo
    }
    ag_task(root, s$prompt, test = s[["test"]], ref = s$ref %ag||% "HEAD", id = s$id,
            protected = s$protected, hidden = s$hidden, cluster = s$cluster,
            replaced = s$replaced %ag||% "remove", family = s$family, size = s$size,
            tags = s$tags, test_parse = s[["test_parse"]] %ag||% "testthat")
  })
  names(out) <- vapply(set$specs, function(s) s$id, character(1))
  out
}

#' The reference configuration
#'
#' The configuration experiments are compared against: the `"automated"`
#' profile of [hr_config()], pinned by its hash. The pin is in
#' `system.file("agent-tasks", "reference-config.json", package =
#' "harnessr")`. When the profile's defaults change, the hash no longer
#' matches the pin and `ag_reference_config()` warns (class
#' `ag_reference_changed`): results measured against the old reference are
#' not comparable with new ones until the pin is moved on purpose.
#'
#' @param ... Settings that override the reference, as in [hr_config()];
#'   an overridden reference is an arm, not the reference, and is not
#'   checked against the pin.
#' @return An [hr_config()], with the attribute `pinned` (`TRUE` when its
#'   hash is the pinned one).
#' @seealso [hr_config()], [ag_task_set()], [hr_experiment()],
#'   `vignette("experiments")`, section "Coding-agent runs as experiment runs"
#' @family agent
#' @export
#' @examples
#' ref <- ag_reference_config()
#' attr(ref, "pinned")
#' hr_config_hash(ref)
ag_reference_config <- function(...) {
  cfg <- hr_config("automated", ...)
  if (...length()) {
    attr(cfg, "pinned") <- FALSE
    return(cfg)
  }
  pin_file <- system.file("agent-tasks", "reference-config.json", package = "harnessr")
  pin <- if (nzchar(pin_file)) jsonlite::fromJSON(pin_file)$hash else NA_character_
  ok <- identical(hr_config_hash(cfg), pin)
  if (!ok) {
    warning(structure(class = c("ag_reference_changed", "warning", "condition"), list(
      message = paste0("The reference configuration's hash differs from the pinned one: the ",
                       "\"automated\" profile's defaults changed. Results against the old ",
                       "reference are not comparable; move the pin on purpose ",
                       "(inst/agent-tasks/reference-config.json)."), call = NULL)))
  }
  attr(cfg, "pinned") <- ok
  cfg
}

#' `x` with the strings and names in it that are marked Latin-1 as UTF-8, at
#' any depth. All others stay as they are, bytes with no mark included.
#' @noRd
ag_latin1_to_utf8 <- function(x) {
  convert <- function(s) {
    at <- which(Encoding(s) == "latin1")
    if (length(at)) s[at] <- enc2utf8(s[at])
    s
  }
  if (is.character(x)) x <- convert(x)
  if (is.list(x)) x[] <- lapply(x, ag_latin1_to_utf8)
  if (!is.null(names(x)) && (is.list(x) || is.character(x))) names(x) <- convert(names(x))
  x
}

#' Check one task specification and return it in a fixed form, so the same
#' content always hashes the same.
#' @noRd
ag_task_spec_check <- function(s, protected_as_given = FALSE) {
  if (inherits(s, "ag_task")) {
    ag_abort("Give task specifications to ag_task_set(), not ag_task()s.", "gr_bad_setting")
  }
  if (!is.list(s)) ag_abort("Each task specification must be a list.", "gr_bad_setting")
  twice <- unique(names(s)[duplicated(names(s))])
  if (length(twice)) {
    ag_abort(sprintf("A task specification gives %s more than once.", paste(twice, collapse = ", ")),
             "gr_bad_setting")
  }
  s <- ag_latin1_to_utf8(s)
  if (!ag_is_string(s$id) || !grepl("^[A-Za-z0-9_.-]+$", s$id)) {
    ag_abort("Each task needs an `id` of letters, digits, '.', '_' and '-'.", "gr_bad_setting")
  }
  if (!ag_is_string(s$prompt)) ag_abort(sprintf("Task '%s' needs a `prompt`.", s$id),
                                        "gr_bad_setting")
  if (is.null(s$files) == !isTRUE(s$repo)) {
    ag_abort(sprintf("Task '%s' needs either `files` or `repo = TRUE`.", s$id), "gr_bad_setting")
  }
  # A task set is JSON, which holds only UTF-8 text: a file in another
  # encoding (a Latin-1 test fixture, say), read with no mark that says so,
  # would be written as bytes no reader accepts.
  strs <- unlist(s, use.names = FALSE)
  strs <- strs[is.character(strs)]
  if (length(strs) && !all(validUTF8(strs[!is.na(strs)]))) {
    ag_abort(sprintf(paste("Task '%s' holds text that is not UTF-8 (a file in another",
                           "encoding); a task set cannot keep it."), s$id), "ag_not_utf8")
  }
  named_text <- function(v, what) {
    if (is.null(v)) return(NULL)
    if (!is.list(v) || is.null(names(v)) || !all(vapply(v, is.character, logical(1)))) {
      ag_abort(sprintf("Task '%s': `%s` must be a named list of file contents.", s$id, what),
               "gr_bad_setting")
    }
    # Each name is a path inside the repository: one that leaves it (a ".."
    # step, an absolute path) would be written outside the folder the
    # repository is made in, and a name given twice has no one content.
    bad <- ag_bad_file_names(names(v))
    if (length(bad)) {
      ag_abort(sprintf(paste0("Task '%s': each name in `%s` must be a relative path inside the ",
                              "repository, given once; not %s."), s$id, what,
                       paste0("'", bad, "'", collapse = ", ")), "gr_bad_setting")
    }
    v <- lapply(v, function(x) paste(x, collapse = "\n"))
    v[order(audit_sort_key(ag_enc2utf8(names(v))), method = "radix")]
  }
  # Ordered by bytes, as every other part of a specification is, so the
  # set's version does not depend on the locale.
  # ag_task() takes each of these as one string, and JSON keeps nothing
  # else as it was given: a number or NA would be written as a file that
  # reads back as a different set.
  for (nm in c("ref", "cluster", "family", "size")) {
    if (!is.null(s[[nm]]) && !ag_is_string(s[[nm]])) {
      ag_abort(sprintf("Task '%s': `%s` must be one string.", s$id, nm), "gr_bad_setting")
    }
  }
  for (nm in c("test", "protected")) {
    if (anyNA(unlist(s[[nm]]))) {
      ag_abort(sprintf("Task '%s': `%s` must not hold NA.", s$id, nm), "gr_bad_setting")
    }
  }
  # By exact name: `$` would read `test_parse` for a `test` that is not there.
  test <- s[["test"]]
  # Kept only when it is not the default, as ag_task() does, so a set that
  # reads a testthat summary line has the version it always had.
  parse <- if (!is.null(test) && !is.null(s[["test_parse"]])) {
    ag_task_test_parse(as.character(unlist(s[["test_parse"]])))
  }
  protected <- if (length(s$protected)) {
    p <- as.character(unlist(s$protected))
    if (isTRUE(protected_as_given)) p else {
      p[order(audit_sort_key(ag_enc2utf8(p)), method = "radix")]
    }
  }
  out <- list(id = s$id, prompt = s$prompt,
              test = if (is.null(test)) NULL else as.character(unlist(test)),
              test_parse = if (identical(parse, "exit")) parse,
              ref = s$ref %ag||% "HEAD",
              protected = protected,
              hidden = named_text(s$hidden, "hidden"), cluster = s$cluster %ag||% s$id,
              files = named_text(s$files, "files"), repo = isTRUE(s$repo),
              source = ag_json_form(s$source), family = s$family, size = s$size, tags = ag_task_tags(s$tags),
              replaced = if (!is.null(s$replaced)) ag_task_replaced(as.character(unlist(s$replaced))))
  out[!vapply(out, is.null, logical(1))]
}

#' A value in the form JSON keeps it: what reading it back from a written
#' set gives. A vector becomes a list, a whole number an integer, NA and an
#' empty value NULL. Hashed in this form, a set has the version its file has.
#' @noRd
ag_json_form <- function(x) {
  if (is.null(x)) return(NULL)
  txt <- jsonlite::toJSON(ag_marked(x), auto_unbox = TRUE, null = "null", digits = NA)
  jsonlite::fromJSON(txt, simplifyVector = FALSE)
}

#' A specification as read from JSON: lists of one string back to strings.
#' @noRd
ag_task_spec_restore <- function(s) {
  if (!is.null(s[["test"]])) s$test <- as.character(unlist(s[["test"]]))
  if (!is.null(s$protected)) s$protected <- as.character(unlist(s$protected))
  if (!is.null(s$tags)) s$tags <- as.character(unlist(s$tags))
  s
}

#' The version of a set: the first 12 characters of its content's hash.
#' @noRd
ag_task_set_version <- function(specs) {
  substr(hr_hash(specs), 1L, 12L)
}
