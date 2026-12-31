# agent-swarm-tool.R: several coding agents at once on work of your own, under
# one budget, and the check that their patches work together.
#
# ag_swarm() is hr_experiment() with one arm: that gives it the workers, the
# budget, the records and the restarts. What is added here is what a study
# does not need and work does: one starting commit kept across restarts, the
# session's settings sent to the workers, tries again of what failed, and a
# table that puts what needs attention first. ag_swarm_combine() merges the
# patches through the gate a run ends with, as ag_swarm_arm() does.

#' Run several coding agents at once
#'
#' `ag_swarm()` runs a list of coding tasks, several at a time, under one
#' budget. Each task is an ordinary [ag_run()] in its own sandbox, from the
#' same commit. The agents work independently and do not talk to each other.
#' [ag_swarm_combine()] then checks that their patches work together.
#'
#' You divide the work by giving a list of tasks. Or give one task and an
#' [ag_swarm_planner()]: a model then decides whether one agent does it or
#' several, up to the number you allow. The planner's request counts toward
#' `max_usd`.
#'
#' @section Budget:
#' Two limits hold at once. Each run is held to the caps of its own
#' configuration, and `max_usd` is the most the whole swarm may cost. A run
#' starts only when what is spent plus its full dollar cap fits `max_usd`,
#' so a swarm can stop with money left. The tasks that did not start have the
#' status `"not_started"`: raise `max_usd` and make the same call again.
#'
#' @section Going on, and trying again:
#' The same call in the same `dir` runs only what never started or was
#' interrupted. A task that ended is not run again, whatever its status. Name
#' statuses in `retry` to try those again, once per call: `retry = "error"`,
#' say. Every try is kept and counts toward `max_usd`. The starting commit
#' is the one the first call found, wherever the branch points by then.
#'
#' Interrupting R asks each running agent to stop before its next step. With
#' `workers` above 1 they may need a moment, and a new call is refused
#' (`hr_experiment_busy`) until they have ended. An interrupted task starts
#' over, and what it had spent counts.
#'
#' @section Workers:
#' With `workers` above 1 each agent runs in a new R session. This session's
#' [hr_options()], a key set with `options(harnessr.api_key =)`, the models
#' the swarm uses, with their prices, and the tools and prompt sets its
#' configurations name are sent there, and so is what your functions name in
#' your workspace (see [hr_experiment()]). Anything
#' else, such as a verifier or a sandbox of your own, is set up by
#' `worker_setup`. A worker that lacks something a configuration needs, or the
#' key its client needs, stops the swarm before its first run.
#'
#' Agents start in batches of at most `workers`. A batch holds only as many as
#' have their full dollar cap free in `max_usd`, and the next batch waits for
#' all of it to end. For four at once under the default cap of 3 US dollars,
#' `max_usd` must be at least 12.
#'
#' @param tasks A list of [ag_task()]s with different ids, in one repository
#'   and from one commit. With a `planner`, one [ag_task()].
#' @param client The client every run uses, or a function of the task that
#'   returns one. With a `planner`, the function is also called with the task as
#'   you gave it, before it is divided. That client makes the planner's request
#'   when the planner has none of its own.
#' @param config The [hr_config()] of every run, or a list of them by task
#'   id. Each needs a dollar cap, and `safety.apply_patch` off.
#' @param dir The swarm's folder.
#' @param max_usd The most the whole swarm may cost, in US dollars. At least
#'   the largest dollar cap of one run, and more than that with a `planner`.
#' @param workers Agents at a time, 1 to 4.
#' @param model The model to ask, or `NULL` for each configuration's
#'   `model.actor`.
#' @param sandbox,deliver,approve_rules As in [ag_run()].
#' @param planner An [ag_swarm_planner()], or `NULL` when you divide the work.
#' @param retry Statuses to try again, such as `"error"` or
#'   `c("error", "stopped")`.
#' @param worker_setup A function with no arguments, run once in each worker
#'   before its first run, or `NULL`.
#' @param ... Passed to every run's sandbox, such as `image` or `memory`.
#' @param x An `ag_swarm`.
#' @return A data frame of class `ag_swarm` with a row for each task, those
#'   that did not start included: `task`, `status`, `failure_kind`, `error` (why
#'   the run did not finish), `changed` (whether the patch holds a change), `files` (those it touches,
#'   joined with `;`), `overlaps` (the other tasks that touch one of them),
#'   `branch`, `spent_usd` (over every try, `NA` when unknown), `tries` and
#'   `run_dir`, the folder of the latest try, which [ag_result()] reads.
#'   Printing shows first what needs attention.
#' @seealso [ag_swarm_combine()], [ag_swarm_planner()], [ag_run()];
#'   [ag_swarm_arm()] to measure a swarm against one agent;
#'   `vignette("swarms")`, section "A first swarm, offline"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git"))
#' repo <- tempfile("repo-")
#' dir.create(repo)
#' writeLines("f <- function(x) x", file.path(repo, "f.R"))
#' git <- function(...) system2("git", c("-C", shQuote(repo), ...), stdout = TRUE)
#' git("init", "-q")
#' git("add", ".")
#' git("-c user.name=me", "-c user.email=me@localhost", "commit", "-q", "-m", "start")
#' tasks <- list(ag_task(repo, "Say in f.R what f() does.", id = "comment"),
#'               ag_task(repo, "Add a README.", id = "readme"))
#' # A stand-in for a model, which changes nothing.
#' client <- hr_mock_client("Nothing to do.")
#' ag_swarm(tasks, client, dir = tempfile("swarm-"), max_usd = 6)
#' unlink(repo, recursive = TRUE)
ag_swarm <- function(tasks, client, config = hr_config("automated"), dir, max_usd,
                     workers = 2L, model = NULL, sandbox = NULL,
                     deliver = c("patch", "branch"), approve_rules = NULL, planner = NULL,
                     retry = character(0), worker_setup = NULL, ...) {
  ag_plain_args()
  deliver <- match.arg(deliver)
  if (missing(dir) || !ag_is_string(dir)) {
    ag_abort("Give `dir`, one folder path for the swarm. Nothing was sent.", "gr_bad_setting")
  }
  if (missing(max_usd) || !is.numeric(max_usd) || length(max_usd) != 1L || !is.finite(max_usd) ||
      max_usd <= 0) {
    ag_abort("Give `max_usd`, the most the swarm may cost, as one number above 0.",
             "gr_bad_setting")
  }
  if (!is.numeric(workers) || length(workers) != 1L || !workers %in% 1:4) {
    ag_abort("`workers` must be 1, 2, 3 or 4.", "gr_bad_setting")
  }
  if (!is.character(retry) || length(bad <- setdiff(retry, names(ag_terminal_states())))) {
    ag_abort(sprintf("`retry` takes statuses: %s.",
                     paste(names(ag_terminal_states()), collapse = ", ")), "gr_bad_setting")
  }
  if (!is.null(worker_setup) && !is.function(worker_setup)) {
    ag_abort("`worker_setup` must be a function with no arguments, or NULL.", "gr_bad_setting")
  }
  if (!is.null(planner) && !inherits(planner, "ag_swarm_planner")) {
    ag_abort("`planner` must be NULL or come from ag_swarm_planner().", "gr_bad_setting")
  }
  if (inherits(tasks, "ag_task")) tasks <- list(tasks)
  if (!is.null(planner) && (length(tasks) != 1L || !inherits(config, "hr_config"))) {
    ag_abort("A `planner` divides one task, under one configuration.", "gr_bad_setting")
  }
  dir <- path.expand(dir)
  tasks <- ag_swarm_task_list(tasks)
  configs <- ag_swarm_configs(config, names(tasks), max_usd)
  args <- c(if (identical(deliver, "branch")) list(deliver = deliver),
            if (!is.null(approve_rules)) list(approve_rules = approve_rules), list(...))
  runner <- ag_swarm_runner(client, model, sandbox, args)
  ag_swarm_ready(tasks, configs, client, model, sandbox)
  kept <- ag_swarm_folder(dir, tasks, planner)
  tasks <- lapply(tasks, function(t) {
    t$ref <- kept$base
    t
  })
  if (!is.null(planner)) {
    kept <- ag_swarm_divide(kept, dir, tasks[[1L]], configs[[1L]], planner, client, model, max_usd)
    tasks <- kept$tasks
    configs <- stats::setNames(rep(configs[1L], length(tasks)), names(tasks))
  }
  before <- kept
  kept$tasks <- c(tasks, kept$tasks[setdiff(names(kept$tasks), names(tasks))])
  ag_swarm_save(kept, dir)
  # A call that is refused leaves the tasks on file as they were: ag_swarm_combine() reads them.
  taken <- FALSE
  put_back <- function(e) if (!taken) ag_swarm_save(before, dir)
  # A task under another configuration is another piece of work.
  work <- lapply(names(tasks), function(n) {
    list(id = n, cluster = n, task = tasks[[n]], config = configs[[n]],
         hash = hr_hash(list(tasks[[n]][setdiff(names(tasks[[n]]), c("repo", "hash"))],
                             ag_config_key(configs[[n]]))))
  })
  names(work) <- names(tasks)
  setup <- ag_swarm_setup(tasks, configs, client, model, sandbox, worker_setup)
  run_usd <- vapply(configs, function(k) as.numeric(k$values[["budget.max_usd"]]), 0)
  one_cap <- length(unique(run_usd)) == 1L
  go <- function(work, seed) {
    if (!length(work)) return(invisible(NULL))
    hr_experiment(list(swarm = list(kind = "ag_swarm", version = 1L)), work, runner, dir,
                  seeds = seed, max_usd = max_usd - kept$plan_usd,
                  run_usd = if (one_cap) run_usd[[1L]] else run_usd,
                  workers = workers, worker_setup = setup, changed = "warning")
  }
  # Read before anything runs: what fails in this call is not tried again in it.
  tries <- ag_swarm_tries(dir)
  latest <- tries[!duplicated(tries$task, fromLast = TRUE), , drop = FALSE]
  again <- latest[latest$status %in% retry & latest$task %in% names(work), , drop = FALSE]
  withCallingHandlers({
    go(work, 1L)
    taken <- TRUE
    for (s in sort(unique(again$seed))) go(work[again$task[again$seed == s]], s + 1L)
  }, interrupt = function(e) ag_swarm_halt(dir),
  hr_experiment_busy = put_back,
  hr_experiment_changed = function(e) {
    put_back(e)
    ag_abort(paste0("'", dir, "' holds a swarm whose tasks or configurations were others. Give ",
                    "the ones it was started with, or another `dir`. ", conditionMessage(e)),
             c("ag_swarm_changed", "gr_bad_setting"))
  })
  ag_swarm_table(dir, names(tasks))
}

#' The tasks by id, held to one repository and one commit.
#' @noRd
ag_swarm_task_list <- function(tasks) {
  if (!is.list(tasks) || !length(tasks) || !all(vapply(tasks, inherits, NA, what = "ag_task"))) {
    ag_abort("`tasks` must be a list of ag_task()s.", "gr_bad_setting")
  }
  ids <- vapply(tasks, function(t) t$id, "", USE.NAMES = FALSE)
  if (anyDuplicated(tolower(ids))) {
    ag_abort(sprintf("Each task needs an `id` of its own; more than one is '%s'.",
                     ids[duplicated(tolower(ids))][1]), "gr_bad_setting")
  }
  if (length(unique(vapply(tasks, function(t) t$repo, ""))) > 1L) {
    ag_abort("The tasks of a swarm must be in one repository.", "gr_bad_setting")
  }
  stats::setNames(tasks, ids)
}

#' The configuration of each task, each with a dollar cap the budget holds.
#' @noRd
ag_swarm_configs <- function(config, ids, max_usd) {
  if (inherits(config, "hr_config")) {
    config <- stats::setNames(rep(list(config), length(ids)), ids)
  }
  if (!is.list(config) || length(lost <- setdiff(ids, names(config))) ||
      !all(vapply(config[ids], inherits, NA, what = "hr_config"))) {
    ag_abort("`config` must come from hr_config(), or be a list of those with one for each task id.",
             "gr_bad_setting")
  }
  if (length(twice <- intersect(ids, names(config)[duplicated(names(config))]))) {
    ag_abort(sprintf("`config` holds more than one configuration for: %s.", paste(twice, collapse = ", ")),
             "gr_bad_setting")
  }
  for (n in ids) {
    v <- config[[n]]$values
    if (isTRUE(v[["safety.apply_patch"]])) {
      ag_abort(paste("A swarm does not take a configuration with safety.apply_patch on: its runs",
                     "would change one working tree at the same time."), "gr_bad_setting")
    }
    usd <- v[["budget.max_usd"]] %ag||% Inf
    if (!is.finite(usd)) {
      ag_abort(sprintf("Task '%s' has no dollar cap: set budget.max_usd in its configuration.", n),
               "ag_unsafe")
    }
    if (usd > max_usd) {
      ag_abort(sprintf(paste("One run may cost %s US dollars (budget.max_usd) and `max_usd` is %s,",
                             "so no run could start. Raise `max_usd` or lower the cap."),
                       ag_usd_text(usd), ag_usd_text(max_usd)), "gr_bad_setting")
    }
  }
  config[ids]
}

#' Whether this session has what every run needs, before anything is sent.
#' Run in each worker too, after its setup.
#' @noRd
ag_swarm_ready <- function(tasks, configs, client, model, sandbox) {
  for (n in names(configs)) {
    v <- configs[[n]]$values
    cl <- if (is.function(client)) client(tasks[[n]] %ag||% tasks[[1L]]) else client
    ag_preflight(cl, configs[[n]], sandbox, FALSE,
                 model %ag||% v[["model.actor"]] %ag||% ag_client_model(cl))
    if (ag_client_keyless(cl)) {
      ag_abort(paste("No API key was found for the client, so no agent could send a request. Set",
                     "options(harnessr.api_key =) or the variable its API reads, or pass `api_key`",
                     "to hr_client(). An empty `api_key` is not replaced by either.",
                     "Nothing was sent."), c("gr_auth_error", "gr_bad_setting"))
    }
    ag_extra_tools(v[["tools.extra"]], ag_tool_profiles()[[ag_setting(v, "tools.catalog")]],
                   v[["tools.omit"]])
    ag_run_allowlist(v)
    ag_run_prompts(v, isTRUE(configs[[n]]$automated))
  }
  invisible(NULL)
}

#' Whether `client` sends its own requests and has nothing to say who it is: no
#' key of its own and no header. When it was given no key, one in the option or
#' in the variable its API reads will do. One with a cache may need no request,
#' so it is let through.
#' @noRd
ag_client_keyless <- function(client) {
  if (!inherits(client, "gr_client") || ag_offline_client(client) ||
      inherits(client, "gr_backend_client") || length(client[["headers", exact = TRUE]]) ||
      inherits(client[[".cache", exact = TRUE]], "gr_cache")) return(FALSE)
  messages <- identical(client[["api", exact = TRUE]], "messages")
  # A blank key that was given is no key: a request never sends another one.
  keys <- client[["api_key", exact = TRUE]] %ag||%
    c(getOption("harnessr.api_key"), Sys.getenv(if (messages) "ANTHROPIC_API_KEY" else "OPENAI_API_KEY"))
  !any(nzchar(trimws(keys[!is.na(keys)])))
}

#' What a folder keeps across calls: the repository and the commit every task
#' starts from. The first call finds the commit; a later one goes on from it.
#' @noRd
ag_swarm_folder <- function(dir, tasks, planner) {
  f <- file.path(dir, "swarm.rds")
  repo <- tasks[[1L]]$repo
  refs <- unique(vapply(tasks, function(t) t$ref, ""))
  key <- if (!is.null(planner)) hr_hash(list(ag_swarm_planner_key(planner), tasks[[1L]]$hash))
  if (file.exists(f)) {
    kept <- ag_swarm_kept(dir)
    if (!identical(kept$repo, repo) || !all(refs %in% kept$refs) || !identical(kept$key, key)) {
      ag_abort(sprintf(paste("'%s' holds another swarm: its repository, starting point or planner",
                             "differ. Give another `dir`."), dir),
               c("ag_swarm_changed", "gr_bad_setting"))
    }
    return(kept)
  }
  # What a crash in ag_swarm_save() left is no file of another's.
  held <- ag_list_files(dir, all.files = TRUE, no.. = TRUE)
  if (length(held[!grepl("^[.]swarm-[0-9a-z]+[.]rds$", held)])) {
    ag_abort(sprintf("'%s' holds files that are not a swarm's. Give an empty or a new folder.", dir),
             "gr_bad_setting")
  }
  base <- unique(vapply(refs, function(r) ag_commit_of(repo, r), ""))
  if (length(base) > 1L) {
    ag_abort("The tasks of a swarm must start from one commit (`ref`).", "gr_bad_setting")
  }
  if (!dir.exists(dir) && !dir.create(dir, recursive = TRUE, showWarnings = FALSE)) {
    ag_abort(sprintf("Could not make the folder '%s'.", dir), "gr_bad_setting")
  }
  kept <- list(repo = repo, base = base, refs = refs, key = key, plan_usd = 0, tasks = list())
  ag_swarm_save(kept, dir)
  kept
}

#' Save what a swarm keeps, `swarm.rds`. It is the one copy of a paid plan, so
#' it is written beside the old one and renamed over it: a crash leaves the old
#' file or the new one whole.
#' @noRd
ag_swarm_save <- function(kept, dir) {
  f <- file.path(dir, "swarm.rds")
  tmp <- ag_temp_path(".swarm-", dir = dir, fileext = ".rds")
  on.exit(unlink(tmp, expand = FALSE), add = TRUE)
  saveRDS(kept, tmp)
  if (!isTRUE(suppressWarnings(file.rename(tmp, f))) && !file.copy(tmp, f, overwrite = TRUE)) {
    ag_abort(sprintf("Could not write '%s'.", f))
  }
  invisible(kept)
}

#' Read `swarm.rds`, naming it when it cannot be read.
#' @noRd
ag_swarm_kept <- function(dir) {
  f <- file.path(dir, "swarm.rds")
  tryCatch(suppressWarnings(readRDS(f)), error = function(e) {
    ag_abort(sprintf(paste("'%s' cannot be read (%s), so this swarm cannot go on. The finished runs are",
                           "still under 'runs' in its folder."), f, conditionMessage(e)))
  })
}

#' Let the planner divide `task`, once for a folder. A plan is kept, with its
#' cost, so a restart asks for none.
#' @noRd
ag_swarm_divide <- function(kept, dir, task, config, planner, client, model, max_usd) {
  if (!is.null(kept$division)) return(kept)
  if (is.function(client)) client <- client(task)
  asker <- list(client = planner$client %ag||% client,
                model = planner$model %ag||% model %ag||% config$values[["model.actor"]] %ag||%
                  ag_client_model(client))
  ag_arm_priced(asker, config, "planner")
  # The planner may spend what one agent does not need.
  cap <- config$values[["budget.max_usd"]]
  own <- min(cap, max_usd - cap)
  if (own <= 0) {
    ag_abort(sprintf(paste("`max_usd` leaves nothing for the planner: it must be above %s, the",
                           "dollar cap of one run."), ag_usd_text(cap)), "gr_bad_setting")
  }
  config$values[["budget.max_usd"]] <- own
  # What a refusal names.
  if (own < cap) config$set_by <- c(max_cost_usd = "`max_usd` of ag_swarm()")
  # Dividing takes no closing request, so nothing is held back for one.
  config$reserve <- list(usd = 0, calls = 0)
  st <- new.env(parent = emptyenv())
  st$dir <- file.path(dir, "plan")
  # A request that was cut off counts at the most it may have cost.
  spent <- file.path(st$dir, "spent_usd.txt")
  if (file.exists(spent)) {
    was <- suppressWarnings(as.numeric(readLines(spent, n = 1L, warn = FALSE)))
    kept$plan_usd <- kept$plan_usd + if (length(was) && is.finite(was)) was else own
    # Saved before the next request writes over the file, and then counted no more.
    ag_swarm_save(kept, dir)
    unlink(spent, expand = FALSE)
  }
  if (kept$plan_usd > 0 && kept$plan_usd + own + cap > max_usd) {
    ag_abort("What the planner has spent leaves too little of `max_usd`: raise it.",
             "gr_bad_setting")
  }
  dir.create(st$dir, showWarnings = FALSE)
  st$config <- config
  st$started <- Sys.time()
  st$runs <- list()
  st$used <- list(usd = 0, steps = 0, calls = 0, tokens = 0)
  st$editor <- ag_arm_own_spend()
  st$note <- NA_character_
  parts <- ag_swarm_plan(st, task, planner, asker)
  kept$plan_usd <- kept$plan_usd + if (is.na(st$used$usd)) own else st$used$usd
  kept$division <- list(outcome = st$plan, note = st$note, why = st$why)
  kept$whole <- task
  kept$tasks <- if (is.null(parts)) stats::setNames(list(task), task$id) else {
    stats::setNames(lapply(names(parts), function(n) ag_swarm_part_task(task, n, parts[[n]])),
                    names(parts))
  }
  ag_swarm_save(kept, dir)
  unlink(spent, expand = FALSE)
  kept
}

#' The runner of a swarm: one ag_run() on a piece of work.
#' @noRd
ag_swarm_runner <- function(client, model, sandbox, args) {
  force(client); force(model); force(sandbox); force(args)
  runner <- function(arm, task, seed, run_dir) {
    cl <- if (is.function(client)) client(task$task) else client
    run <- ag_runner_build(cl, model, sandbox, args, check = FALSE)
    tryCatch(run(task$config, task$task, seed, run_dir), ag_run_interrupted = function(e) {
      # Not a result: the task starts over, and no other starts now.
      ag_abort("The swarm was interrupted. Make the same call again to go on.",
               c("ag_swarm_interrupted", "hr_experiment_input_changed"))
    })
  }
  attr(runner, "details") <- list(kind = "coding agent", client = client, model = model,
                                  sandbox = sandbox)
  runner
}

#' The function each worker runs first: this session's settings, then the
#' person's own setup, then the check that nothing is missing. It holds the
#' key, so it goes to the workers and nowhere else.
#' @noRd
ag_swarm_setup <- function(tasks, configs, client, model, sandbox, own) {
  asked <- function(k) unique(as.character(unlist(lapply(configs, function(x) x$values[[k]]))))
  options <- hr_options()[names(hr_options_changed())]
  offline <- isTRUE(hr_options("offline_only"))
  key <- getOption("harnessr.api_key")
  ids <- c(model, asked("model.actor"), asked("model.summarizer"),
           unlist(lapply(tasks, function(t) {
             ag_client_model(if (is.function(client)) client(t) else client)
           })))
  models <- lapply(unique(ids[!is.na(ids)]), function(id) {
    entry <- tryCatch(suppressWarnings(hr_model_info(id)), error = function(e) NULL)
    # A guess stays one in the worker: only what is registered is sent.
    if (!isTRUE(entry$certain)) return(NULL)
    entry$id <- entry$lookup_id %ag||% id
    keep <- intersect(names(formals(hr_register_model)), names(entry))
    entry[keep][!vapply(entry[keep], function(v) is.null(v) || all(is.na(v)), NA)]
  })
  models <- Filter(Negate(is.null), models)
  tools <- ag_state$tools[intersect(asked("tools.extra"), names(ag_state$tools))]
  prompts <- ag_state$prompt_sets[intersect(asked("prompts.set"), names(ag_state$prompt_sets))]
  function() {
    do.call(hr_options, options)
    if (!is.null(key)) options(harnessr.api_key = key)
    for (m in models) do.call(hr_register_model, m)
    for (n in names(tools)) ag_state$tools[[n]] <- tools[[n]]
    for (n in names(prompts)) ag_state$prompt_sets[[n]] <- prompts[[n]]
    if (is.function(own)) own()
    # Last, so nothing before it turns off a person's own switch.
    if (offline) hr_options(offline_only = TRUE)
    ag_swarm_ready(tasks, configs, client, model, sandbox)
    invisible(NULL)
  }
}

#' Ask every run that is going on to stop before its next step.
#' @noRd
ag_swarm_halt <- function(dir) {
  # Listed, not globbed: no pattern can escape a special character in `dir` on
  # Windows, where a backslash separates folders.
  tasks <- ag_list_files(file.path(dir, "runs", "swarm"), full.names = TRUE)
  runs <- ag_list_files(tasks, pattern = "^seed-", full.names = TRUE)
  # A run that resumed by itself has the result of the try before.
  going <- vapply(runs, function(r) {
    !file.exists(file.path(r, "result.json")) ||
      tryCatch(ag_result_old(r, ag_read_result(r)), error = function(e) FALSE)
  }, NA)
  for (r in runs[going]) {
    tryCatch(hr_request_stop(r), error = function(e) NULL)
  }
  message("The swarm was interrupted. Agents still running stop before their next step. ",
          "Once they have, make the same call again to go on.")
}

#' Every finished try on record, in the order they were made.
#' @noRd
ag_swarm_tries <- function(dir) {
  d <- as.data.frame(hr_experiment_read(dir))
  d[order(d$seed), , drop = FALSE]
}

#' The table of a swarm.
#' @noRd
ag_swarm_table <- function(dir, ids) {
  kept <- ag_swarm_kept(dir)
  tries <- ag_swarm_tries(dir)
  live <- function(d) d$status %in% c("passed", "submitted")
  rows <- lapply(ids, function(n) {
    mine <- tries[tries$task == n, , drop = FALSE]
    last <- if (nrow(mine)) mine[nrow(mine), , drop = FALSE]
    at <- if (!is.null(last)) file.path(dir, "runs", "swarm", n, paste0("seed-", last$seed))
    res <- if (!is.null(at)) tryCatch(ag_result(at), error = function(e) NULL)
    field <- function(k) {
      v <- if (!is.null(last)) last[[k]]
      if (is.null(v)) NA_character_ else as.character(v)
    }
    files <- ag_swarm_files(res$patch %ag||% "")
    list(row = data.frame(
      task = n, status = if (is.null(last)) "not_started" else last$status,
      failure_kind = field("failure_kind"),
      error = if (is.na(field("error")) && !is.null(last) && !live(last)) {
        as.character(res$stop_reason %ag||% NA)
      } else field("error"), changed = length(files) > 0L,
      files = paste(files, collapse = ";"), overlaps = "",
      branch = as.character(res$delivered$branch %ag||% NA), spent_usd = sum(mine$spent_usd),
      tries = nrow(mine), run_dir = as.character(at %ag||% NA), stringsAsFactors = FALSE),
      files = files)
  })
  out <- do.call(rbind, lapply(rows, `[[`, "row"))
  # A failed run's files do not matter to the others.
  touched <- lapply(rows, `[[`, "files")
  ok <- live(out)
  out$overlaps <- vapply(seq_along(ids), function(i) {
    hit <- vapply(seq_along(ids), function(j) {
      i != j && ok[i] && ok[j] && any(touched[[i]] %in% touched[[j]])
    }, NA)
    paste(ids[hit], collapse = ";")
  }, "")
  left <- tryCatch(ag_swarm_interrupted_usd(dir), error = function(e) NA_real_)
  structure(out, class = c("ag_swarm", "data.frame"), dir = normalizePath(dir, winslash = "/"),
            plan = kept$division, spent_usd = sum(tries$spent_usd) + kept$plan_usd + left,
            tasks = length(ids))
}

#' What the attempts that were cut off cost, NA when one does not say. A line
#' that a crash cut short is left out, as the core leaves it out of the budget.
#' @noRd
ag_swarm_interrupted_usd <- function(dir) {
  f <- file.path(dir, "interrupted.jsonl")
  if (!file.exists(f)) return(0)
  rows <- lapply(readLines(f, warn = FALSE, encoding = "UTF-8"), function(l) {
    tryCatch(jsonlite::parse_json(l), error = function(e) NULL)
  })
  sum(vapply(Filter(is.list, rows), function(r) as.numeric(r$spent_usd %ag||% NA)[1], 0))
}

#' The files a patch touches, the old names of moved ones included.
#' @noRd
ag_swarm_files <- function(patch) {
  if (!ag_is_patch(patch)) return(character(0))
  f <- tempfile("ag-swarm-", fileext = ".diff")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  writeBin(ag_text_bytes(patch), f)
  # Not as in a folder of a repository: git would pass over files outside it.
  # Reversed, a patch names its files as they were. git gives both lists
  # unquoted here, which it does not in the patch.
  named <- function(...) {
    sub("^[^\t]*\t[^\t]*\t", "",
        ag_git_z(c("-C", tempdir(), "apply", ..., "--numstat", "-z", f), git_dir = ag_no_git_dir(tempdir())))
  }
  new <- named()
  # Checks on protected files read this list, so an empty one must not pass.
  if (!length(new)) ag_abort("The files a patch changes could not be read.", "ag_sandbox_error")
  old <- named("-R")
  Encoding(new) <- Encoding(old) <- "UTF-8"
  sort(unique(c(new, old)), method = "radix")
}

#' @rdname ag_swarm
#' @export
print.ag_swarm <- function(x, ...) {
  if (is.null(attr(x, "dir")) || !all(c("task", "status", "changed", "overlaps") %in% names(x))) {
    return(NextMethod())
  }
  done <- x$status %in% c("passed", "submitted")
  usd <- attr(x, "spent_usd")
  # Some rows of a swarm keep the cost of all of it, the planner's included.
  whole <- if (nrow(x) != attr(x, "tasks") %ag||% nrow(x)) " on the whole swarm" else ""
  cat(sprintf("<ag_swarm> %d of %d task(s) finished, %s\n", sum(done), nrow(x),
              if (is.na(usd)) "cost unknown" else
                paste0(ag_usd_text(round(usd, 4)), " US dollars spent", whole)))
  plan <- attr(x, "plan")
  if (!is.null(plan)) {
    cat(sprintf("  planner: %s%s\n",
                c(divided = "divided the task", one = "one agent for the whole task",
                  refused = "one agent for the whole task")[[plan$outcome]],
                if (is.na(plan$note)) "" else paste0(" (", plan$note, ")")))
  }
  line <- function(i, text) cat(sprintf("  %-12s %s: %s\n", x$status[i], x$task[i], text))
  for (i in which(!done & x$status != "not_started")) {
    why <- c(x$error[i], x$failure_kind[i])
    line(i, c(why[!is.na(why)], "no reason given")[1])
  }
  for (i in which(x$status == "not_started")) line(i, "raise `max_usd` or call again to run it")
  for (i in which(done)) {
    line(i, paste0(if (x$changed[i]) gsub(";", ", ", x$files[i]) else "no change was made",
                   if (nzchar(x$overlaps[i])) {
                     paste0(" (also changed by ", gsub(";", ", ", x$overlaps[i]), ")")
                   }))
  }
  cat(sprintf("  folder: %s\n", attr(x, "dir")))
  invisible(x)
}

#' Check that the patches of a swarm work together
#'
#' Merges the patches of a swarm's tasks in a sandbox, runs a test on the
#' result and returns the verdict with the merged patch. It makes no model
#' call and never edits a patch.
#'
#' The patches are merged in order, as git merges branches, on the commit the
#' swarm started from. One that conflicts with those before it is left out
#' and named. Then the test runs once, with protected files put back first,
#' as at the end of an [ag_run()]. It may take as long as the longest
#' `tools.timeout_s` of the runs allows, and has the network only when every
#' run had it.
#'
#' With `deliver = "branch"` you get a branch `harnessr/<run id>` only when
#' the tests passed and nothing is missing: every task finished and every
#' patch merged. To accept a part of the work, name those `tasks`.
#'
#' @param swarm An [ag_swarm()] result, or the folder of one.
#' @param tasks The ids of the tasks to merge, in order. `NULL` takes every
#'   task that ended `"passed"` or `"submitted"`.
#' @param test The test of the merged result: `"testthat"` or a command, as in
#'   [ag_task()]. `NULL` is for a swarm made with a planner: the test and the
#'   hidden tests of the task that was divided.
#' @param test_parse As in [ag_task()].
#' @param deliver `"branch"` also makes a branch in your repository when the
#'   test passed and nothing is missing; see Details.
#' @param sandbox The sandbox kind, or `NULL` for the one the runs used. What
#'   a real model wrote runs only in a sandbox that isolates it, such as
#'   `"container"`.
#' @param ... Passed to the sandbox, such as `image` or `memory`.
#' @param x An `ag_swarm_combined`.
#' @return An object of class `ag_swarm_combined`, which is an
#'   [ag_result()] with two more fields: `merged`, the tasks whose patches
#'   went in, and `left_out`, why each of the others did not, by task. Its
#'   `status` is `"passed"` or `"failed"`, the verdict of the test on what was
#'   merged. It can be `"passed"` with a task missing, so read `left_out` too.
#'   Its `patch` holds everything that merged, and its run folder is under
#'   `combined` in the swarm's folder.
#' @seealso [ag_swarm()],
#'   `vignette("swarms")`, section "Putting the patches together"
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' # Not run: `tasks` and `client` stand for yours, and a real model costs money.
#' s <- ag_swarm(tasks, client, dir = "runs/a", max_usd = 10)
#' ag_swarm_combine(s, test = "testthat", deliver = "branch")
#' }
ag_swarm_combine <- function(swarm, tasks = NULL, test = NULL, test_parse = c("testthat", "exit"),
                             deliver = c("patch", "branch"), sandbox = NULL, ...) {
  ag_plain_args()
  deliver <- match.arg(deliver)
  test_parse <- ag_task_test_parse(test_parse)
  dir <- if (inherits(swarm, "ag_swarm")) attr(swarm, "dir") else swarm
  if (!ag_is_string(dir) || !file.exists(file.path(dir, "swarm.rds"))) {
    ag_abort("`swarm` must come from ag_swarm(), or be the folder of one.", "gr_bad_setting")
  }
  kept <- ag_swarm_kept(dir)
  # Read again, so an object made before a retry does not stand for it.
  now <- ag_swarm_table(dir, names(kept$tasks))
  done <- now$task[now$status %in% c("passed", "submitted")]
  if (!is.null(tasks)) {
    if (!is.character(tasks) || !length(tasks) || anyDuplicated(tasks) || anyNA(tasks) ||
        length(bad <- setdiff(tasks, done))) {
      ag_abort(sprintf("`tasks` must name tasks that finished, each once: %s.",
                       paste(done, collapse = ", ")), "gr_bad_setting")
    }
  }
  if (!length(done)) ag_abort("No task of the swarm finished, so nothing can be merged.",
                              "gr_bad_setting")
  chosen <- tasks %ag||% done
  left_out <- if (is.null(tasks)) {
    lapply(stats::setNames(nm = setdiff(now$task, done)), function(n) {
      paste("it ended as", now$status[now$task == n])
    })
  } else list()
  whole <- kept$whole
  if (is.null(test) && is.null(whole$test)) {
    ag_abort("Give `test`, the test of the merged result: \"testthat\" or a command.",
             "gr_bad_setting")
  }
  runs <- lapply(now$run_dir[match(chosen, now$task)], ag_result)
  about <- lapply(runs, function(r) {
    jsonlite::fromJSON(file.path(r$run_dir, "run.json"), simplifyVector = FALSE)
  })
  offline <- all(vapply(about, function(m) isTRUE(m$offline), NA))
  kind <- sandbox %ag||% about[[1L]]$sandbox
  if (!offline && !isTRUE(ag_entry("sandboxes", kind, "sandbox")$isolates)) {
    ag_abort(sprintf(paste("The patches hold a real model's code, and the '%s' sandbox does not",
                           "isolate it. Use sandbox = \"container\"."), kind), "ag_unsafe")
  }
  ag_check_sandbox_args(kind, list(...))
  protected <- unique(unlist(lapply(kept$tasks[chosen], function(t) t$protected)))
  task <- if (is.null(test)) whole else {
    ag_task(kept$repo, whole$prompt %ag||% "The patches of a swarm, merged.", test = test,
            ref = kept$base, protected = protected, hidden = NULL, test_parse = test_parse)
  }
  task$id <- "combined"
  # Its tests and no more: nothing here may ask a model.
  configs <- lapply(runs, function(r) readRDS(file.path(r$run_dir, "config.rds")))
  config <- ag_merged_limits(ag_tests_only(configs[[1L]]), configs)
  at <- file.path(dir, "combined")
  n <- length(ag_list_files(at)) + 1L
  patches <- stats::setNames(lapply(runs, `[[`, "patch"), chosen)
  res <- ag_merged_run(task, patches, hr_mock_client(function(m, p) stop("no model is asked here")),
                       config, NULL, file.path(at, paste0("try-", n)), kind,
                       c(list(...), if (identical(deliver, "branch")) list(deliver = deliver)),
                       pre = list(sandbox = kind, offline = offline, unpriced = FALSE),
                       whole = !length(left_out))
  left_out <- c(left_out, lapply(res$left_out, function(w) w))
  res$left_out <- left_out
  res$merged <- setdiff(chosen[vapply(patches, ag_is_patch, NA)], names(left_out))
  class(res) <- c("ag_swarm_combined", class(res))
  res
}

#' @rdname ag_swarm_combine
#' @export
print.ag_swarm_combined <- function(x, ...) {
  cat(sprintf("<ag_swarm_combined> %s: %d patch(es) merged%s\n", x$status, length(x$merged),
              if (length(x$merged)) paste0(" (", paste(x$merged, collapse = ", "), ")") else ""))
  for (n in names(x$left_out)) cat(sprintf("  left out %s: %s\n", n, x$left_out[[n]]))
  if (!identical(x$status, "passed")) {
    # A merge has no repair rounds: the reason names the limit an agent's run reaches.
    why <- x$stop_reason %ag||% "NA"
    cat(sprintf("  the tests: %s\n", if (identical(why, "repair_rounds")) "failed" else why))
  }
  if (!is.null(x$delivered)) cat(sprintf("  branch: %s\n", x$delivered$branch))
  cat(sprintf("  folder: %s\n", x$run_dir))
  invisible(x)
}

#' A configuration whose only verifier is the task's test, so no model is asked.
#' @noRd
ag_tests_only <- function(config) {
  config$values[["verifier.kind"]] <- "tests"
  config$values["verifier.extra"] <- list(NULL)
  config$values[["verifier.baseline"]] <- FALSE
  config
}
