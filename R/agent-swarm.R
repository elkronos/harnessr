# agent-swarm.R: an experiment arm in which several agents share one task.
#
# A person divides the task into parts. Each part is an ordinary ag_run()
# from the same commit; the patches are merged and the task's own tests judge
# the result. No agent sees another's work, no model merges anything, and no
# run starts another. It exists to be measured against one
# agent on the same task, so the whole arm is held to one configuration's
# caps. A model divides the task only when a person puts an
# ag_swarm_planner() in place of the parts (agent-swarm-plan.R).
#
# The merged patch goes through the gate and the finish of ag_run() itself,
# with no model turn, so hidden tests, protected paths, the search for
# credentials and the report are what one agent's patch gets.

#' An experiment arm in which several agents share a task
#'
#' `ag_swarm_arm()` makes an arm for [hr_experiment()], run by
#' [ag_experiment_runner()], that gives each part of a task to a separate
#' agent and tests their patches together. It is for a study of whether that
#' beats one agent. The agents work independently: they do not talk to each
#' other. You divide the task, or let a model divide it within limits you set
#' ([ag_swarm_planner()]).
#'
#' For each task and seed the arm:
#' \enumerate{
#'   \item finds the commit the task starts from, once for every part;
#'   \item runs each part from that commit with [ag_run()], one after another;
#'   \item merges the patches of the parts that ended `"passed"` or
#'     `"submitted"`, in the order given. A patch that conflicts with those
#'     before it is left out and named, never edited to fit;
#'   \item runs the task's own tests on the result.
#' }
#'
#' @section Parts:
#' `parts` is a list by task id, a function of the task that returns the
#' parts of that task, or an [ag_swarm_planner()]. The rest of this section is
#' about parts you give. The parts of one task are a list or a character
#' vector, named or not. Each is a prompt, or a list with `prompt` and
#' optionally `test` and `test_parse`, as in [ag_task()].
#'
#' A part without a `test` has nothing to check it and ends `"submitted"`.
#' It is not given the task's test: that can fail until the other parts are
#' done, and the agent would spend its repair rounds on their work.
#'
#' A part starts from the task's repository, commit and protected paths. It
#' is never given the hidden tests, and the files they replace are taken out
#' of its workspace as they are for one agent. A function given as `parts`
#' gets the task without its hidden tests too.
#'
#' @section What decides the result:
#' `correct` is the verdict of the task's own tests on the merged patch, the
#' hidden ones when it has any, as for one agent. A part that failed or was
#' left out is recorded (see Value) and does not settle it. The task's
#' visible tests run once there: a merged patch that fails gets no repair
#' round.
#'
#' @section Budget:
#' The caps of `config` hold for the whole arm. Each part gets an equal share
#' of what is left, so what one part does not use passes to the next. An arm
#' with this configuration and one agent with it can so spend the same at
#' most. A share too small to start a part leaves it out: `swarm_started`
#' counts the parts that made a model call, and `swarm_note` names the cap.
#'
#' Parts run one after another, because [hr_experiment()] may already run
#' several arms at once. `swarm_longest_s` is the time the longest part took.
#' With enough workers, the parts could not have finished sooner.
#'
#' @param config The [hr_config()] every part runs with. One with
#'   `safety.apply_patch` on is refused.
#' @param parts The parts of each task: a list by task id, a function of the
#'   task, or an [ag_swarm_planner()]. See Parts.
#' @param x An `ag_swarm_arm`.
#' @param ... Ignored.
#' @return An object of class `ag_swarm_arm`, for the `arms` of
#'   [hr_experiment()]. Its hash covers `config` and `parts`. A planner is
#'   hashed as its model, its limits and the `extra_body` of its client. A
#'   function that another function made is hashed as its code and the values that code reads (see [hr_arm()]), so
#'   two made with different values are two arms, and one made again in
#'   another session is the same arm. Of an environment among those values
#'   nothing is hashed, and of a function inside a list only its code. A
#'   function written at top level, or in a package, is hashed as its code
#'   alone.
#'
#'   The record of its runs has the fields of [ag_experiment_runner()] for
#'   the merged patch, with these totals over everything the arm did:
#'   `spent_usd`, `steps`, `calls`, `seconds`, `denials`, `compactions`,
#'   `refusals`, `governor_refusals` and the token counts. It adds
#'   `swarm_parts` (how many parts), `swarm_started`,
#'   `swarm_finished` (how many ended `"passed"` or `"submitted"`),
#'   `swarm_merged` (how many patches went in), `swarm_left_out` (the parts
#'   that conflicted, joined with `;`), `swarm_longest_s`, `swarm_note`,
#'   `swarm_plan` (what an [ag_swarm_planner()] led to: `"divided"`, `"one"`
#'   agent, or a plan `"refused"`; `NA` without one) and `swarm_plan_usd`. A
#'   task left to one agent has one part, run in `whole`, and nothing to
#'   merge.
#'
#'   The run folder holds each part in `parts/<name>`, the merged run in
#'   `merged`, and `swarm.json` with the outcome of each part.
#' @seealso [ag_swarm()] to run several agents on work of your own;
#'   [ag_experiment_runner()], [hr_experiment()], [ag_edits_arm()];
#'   `vignette("swarms")`, section "Is it better than one agent?"
#' @family agent
#' @export
#' @examples
#' ref <- hr_config("automated")
#' parts <- list(`add-and-document` = list(
#'   add = list(prompt = "Make f() add one.", test = c("Rscript", "check-f.R"),
#'              test_parse = "exit"),
#'   document = "Say in README.md what f() does."))
#' arms <- list(one = ref, swarm = ag_swarm_arm(ref, parts))
#' arms$swarm
#' # Give `arms` to hr_experiment() with a runner from ag_experiment_runner().
ag_swarm_arm <- function(config, parts) {
  if (!inherits(config, "hr_config")) {
    ag_abort("`config` must come from hr_config().", "gr_bad_setting")
  }
  if (isTRUE(config$values[["safety.apply_patch"]])) {
    ag_abort(paste("A swarm arm does not take a configuration with safety.apply_patch on: each",
                   "part would change your working tree before the parts were tested together."),
             "gr_bad_setting")
  }
  if (!is.function(parts) && !inherits(parts, "ag_swarm_planner")) {
    if (!is.list(parts) || !length(parts) || is.null(names(parts)) || anyNA(names(parts)) ||
        any(!nzchar(names(parts))) || anyDuplicated(names(parts))) {
      ag_abort(paste("`parts` must be a list named by task id, each id once, a function of the",
                     "task, or an ag_swarm_planner()."), "gr_bad_setting")
    }
    parts <- stats::setNames(lapply(names(parts), function(id) ag_swarm_parts(parts[[id]], id)),
                             names(parts))
  }
  hash <- hr_hash(list(kind = "ag_swarm_arm", version = 1L, config = ag_config_key(config),
                       parts = ag_swarm_parts_key(parts)))
  structure(list(config = config, parts = parts, hash = hash),
            class = c("ag_swarm_arm", "hr_arm"))
}

#' @rdname ag_swarm_arm
#' @export
print.ag_swarm_arm <- function(x, ...) {
  cat(sprintf("<ag_swarm_arm> %s profile, %s\n", x$config$profile,
              if (is.function(x$parts)) "parts from a function of the task" else
                if (inherits(x$parts, "ag_swarm_planner")) {
                  sprintf("divided by %s among up to %d agents",
                          x$parts$model %ag||% "the model that runs the task", x$parts$max_agents)
                } else {
                  sprintf("%d task(s) in %d parts", length(x$parts), sum(lengths(x$parts)))
                }))
  cat(sprintf("  the whole arm is held to %s US dollars and %s calls a task\n",
              ag_usd_text(x$config$values[["budget.max_usd"]]),
              format(x$config$values[["budget.max_calls"]], scientific = FALSE)))
  invisible(x)
}

#' The parts of task `id` in one form: a named list of lists with `prompt`,
#' `test` and `test_parse`.
#' @noRd
ag_swarm_parts <- function(x, id) {
  bad <- function(...) {
    ag_abort(paste0(sprintf("The parts of task '%s': ", id), sprintf(...)), "gr_bad_setting")
  }
  if (is.list(x) && is.character(x[["prompt"]])) {
    bad(paste("give a list of parts, not one part. A part that is named 'prompt' is written as",
              "prompt = list(prompt = \"...\")."))
  }
  if (!(is.list(x) || is.character(x)) || !length(x)) bad("give at least one.")
  nms <- names(x) %ag||% rep("", length(x))
  blank <- is.na(nms) | !nzchar(nms)
  nms[blank] <- paste0("part-", seq_along(x))[blank]
  if (any(!grepl("^[A-Za-z0-9_-][A-Za-z0-9_.-]*$", nms)) || anyDuplicated(tolower(nms))) {
    bad("each name must be given once, in letters, digits, '.', '_' and '-'.")
  }
  out <- lapply(seq_along(x), function(i) {
    p <- x[[i]]
    if (is.character(p)) p <- list(prompt = p)
    if (!is.list(p) || !ag_is_string(p[["prompt"]])) {
      bad("'%s' must be a prompt, or a list with a `prompt`.", nms[i])
    }
    odd <- setdiff(names(p), c("prompt", "test", "test_parse"))
    if (length(odd)) bad("'%s' has %s, which a part does not take.", nms[i],
                         paste0("`", odd, "`", collapse = ", "))
    if (anyDuplicated(names(p))) bad("'%s' has a field twice.", nms[i])
    test <- p[["test"]]
    if (!is.null(test) && (!is.character(test) || anyNA(test) || !length(test))) {
      bad("the `test` of '%s' must be \"testthat\" or a command as a character vector.", nms[i])
    }
    list(prompt = p[["prompt"]], test = test,
         test_parse = ag_task_test_parse(p[["test_parse"]] %ag||% "testthat"))
  })
  stats::setNames(out, nms)
}

#' What of `parts` the arm's hash covers. hr_hash() writes the address of an
#' environment with no name, another one in every session, so a function that
#' another function made goes in as hr_arm() hashes a function: its code and
#' the values that code reads. Its `run` takes two arguments, so it is a
#' function that calls `parts`, which hr_arm() follows. A function of a
#' package or of the workspace goes in as it is.
#' @noRd
ag_swarm_parts_key <- function(parts) {
  if (inherits(parts, "ag_swarm_planner")) return(ag_swarm_planner_key(parts))
  if (!is.function(parts) || is.null(environment(parts)) ||
      nzchar(environmentName(environment(parts)))) return(parts)
  hr_arm("parts", function(...) parts(...))$hash
}

#' The parts an arm has for a task. A task the arm has none for is an input
#' at fault, not a result: the class keeps hr_experiment() from recording it.
#' @noRd
ag_swarm_parts_of <- function(arm, task) {
  fault <- c("ag_swarm_no_parts", "hr_experiment_input_changed", "gr_bad_setting")
  if (is.function(arm$parts)) {
    # Whatever divides the task never sees what decides it.
    shown <- task
    shown["hidden"] <- list(NULL)
    got <- tryCatch(arm$parts(shown), error = function(e) {
      ag_abort(sprintf("`parts` failed on task '%s': %s", task$id, conditionMessage(e)), fault)
    })
    return(tryCatch(ag_swarm_parts(got, task$id), gr_bad_setting = function(e) {
      ag_abort(conditionMessage(e), fault)
    }))
  }
  got <- arm$parts[[task$id]]
  if (is.null(got)) {
    ag_abort(sprintf("The swarm arm has no parts for task '%s'. It has them for: %s.", task$id,
                     paste(names(arm$parts), collapse = ", ")), fault)
  }
  got
}

#' Before an experiment's first run: every task has its parts in every swarm
#' arm given as a list. A function is called when its task runs.
#' @noRd
ag_swarm_check_tasks <- function(arms, tasks) {
  given <- function(a) {
    inherits(a, "ag_swarm_arm") && is.list(a$parts) && !inherits(a$parts, "ag_swarm_planner")
  }
  for (arm in Filter(given, arms)) {
    for (task in Filter(function(t) inherits(t, "ag_task"), tasks)) ag_swarm_parts_of(arm, task)
  }
  invisible(NULL)
}

#' One run of the arm. `once(config, dir, task, whole)` runs a part, or the
#' `whole` task, and gives the result and its record; `client`, `model` and
#' `draw` are the run's own, and `args` what the runner passes to every run.
#' @noRd
ag_swarm_run <- function(arm, task, run_dir, once, client, model = NULL, sandbox = NULL,
                         args = list(), draw = list()) {
  planner <- if (inherits(arm$parts, "ag_swarm_planner")) arm$parts
  parts <- if (is.null(planner)) ag_swarm_parts_of(arm, task) else {
    asker <- list(client = planner$client %ag||% client,
                  model = planner$model %ag||% model %ag||% arm$config$values[["model.actor"]] %ag||%
                    ag_client_model(client))
    ag_arm_priced(asker, arm$config, "planner")
    NULL
  }
  st <- new.env(parent = emptyenv())
  st$dir <- run_dir
  st$config <- arm$config
  st$started <- Sys.time()
  st$runs <- list()
  st$used <- list(usd = 0, steps = 0, calls = 0, tokens = 0)
  st$editor <- ag_arm_own_spend()
  st$parts <- list()
  st$note <- NA_character_
  st$plan <- NA_character_
  # Every part starts from this commit, whatever `ref` points at later.
  whole <- task
  whole$ref <- ag_commit_of(task$repo, task$ref)
  hr_watch({
    if (!is.null(planner)) parts <- ag_swarm_plan(st, whole, planner, asker, draw)
    if (is.null(parts)) {
      # The task's own run, with its tests, is the answer.
      why <- ag_edits_short(st)
      if (is.null(why)) return(ag_swarm_whole(st, whole, once))
      st$note <- why
    } else {
      st$parts <- ag_swarm_each(st, whole, parts, once)
    }
    ag_swarm_finish(st, whole, client, model, sandbox, args)
  }, dir = run_dir)
}

#' One agent on the whole task, on what the planner left. Its run is the
#' arm's answer.
#' @noRd
ag_swarm_whole <- function(st, task, once) {
  got <- ag_arm_run(st, "whole", ag_edits_left(st), file.path(st$dir, "whole"),
                    function(config, dir) once(config, dir, task, whole = TRUE), "swarm")
  st$parts <- list(whole = ag_swarm_row(got))
  ag_swarm_record(st, got$rec)
}

#' `config`, for a test of what several agents changed, with the limits their
#' own `configs` agree on: the longest time any of them gave its tests, since
#' the merged test holds theirs all, and the network only when every one had it.
#' @noRd
ag_merged_limits <- function(config, configs) {
  limit <- vapply(configs, function(k) as.numeric(ag_setting(k$values, "tools.timeout_s")), 0)
  config$values[["tools.timeout_s"]] <- max(limit)
  open <- vapply(configs, function(k) isTRUE(k$values[["safety.network"]]), NA)
  if (!all(open)) config$values[["safety.network"]] <- FALSE
  config
}

#' The outcome of one part.
#' @noRd
ag_swarm_row <- function(got) {
  r <- got$rec
  status <- got$res$status
  row <- list(status = status, calls = r$calls, spent_usd = r$spent_usd,
              seconds = r$seconds %ag||% 0, patch = got$res$patch %ag||% "",
              files_ignored = r$ignored_files)
  if (!status %in% c("passed", "submitted")) {
    row$why <- as.character(got$res$stop_reason %ag||% NA)
  }
  row
}

#' Part `n` of a task as a task of its own, from the same commit.
#' @noRd
ag_swarm_part_task <- function(task, n, p) {
  part <- ag_task(task$repo, p$prompt, test = p$test, ref = task$ref, id = n,
                  protected = task$protected, test_parse = p$test_parse)
  # What one agent would find gone from its workspace is gone here too. The
  # part gets the names alone, never what the hidden tests say.
  if (length(task$hidden) && identical(task$replaced, "remove")) part$removed <- names(task$hidden)
  part
}

#' Run each part on its share of what is left. Returns the outcome of each.
#' @noRd
ag_swarm_each <- function(st, task, parts, once) {
  out <- list()
  for (n in names(parts)) {
    p <- parts[[n]]
    share <- ag_swarm_share(st, length(parts) - length(out))
    # An interrupt stops a part without a request to stop.
    halted <- any(vapply(out, function(o) identical(o$status, "stopped"), NA))
    why <- if (halted) "asked to stop" else ag_edits_short(st) %ag||% attr(share, "short")
    if (!is.null(why)) {
      if (is.na(st$note)) st$note <- why
      out[[n]] <- list(status = "not_started", calls = 0, spent_usd = 0, seconds = 0, patch = "",
                       why = why)
      next
    }
    part <- ag_swarm_part_task(task, n, p)
    got <- ag_arm_run(st, n, share, file.path(st$dir, "parts", n),
                      function(config, dir) once(config, dir, part), "swarm")
    row <- ag_swarm_row(got)
    if (is.na(st$note) && identical(row$status, "budget") && row$calls %in% 0) {
      st$note <- sprintf("a share of %s was too small for part '%s'",
                         sub("^cap:", "budget.", got$rec$failure_kind %ag||% "the budget"), n)
    }
    out[[n]] <- row
  }
  out
}

#' The configuration with each cap lowered to an equal share, among `k`
#' parts, of what the arm has left. A cap that is off stays off. The
#' attribute "short" names a cap whose share cannot start a part.
#' @noRd
ag_swarm_share <- function(st, k) {
  config <- ag_edits_left(st)
  # The reserve is divided with the caps, so that a share is never all reserve.
  hold <- function(cap, what) min(ag_config_hold(config, what), config$values[[cap]] %ag||% Inf)
  config$reserve <- list(usd = hold("budget.max_usd", "usd") / k,
                         calls = floor(hold("budget.max_calls", "calls") / k))
  short <- character(0)
  for (cap in c("budget.max_usd", "budget.max_steps", "budget.max_calls", "budget.max_tokens",
                "budget.max_wall_clock_s")) {
    left <- config$values[[cap]]
    if (is.null(left) || !is.finite(left)) next
    # Dollars and seconds divide; the others are counts.
    if (cap %in% c("budget.max_usd", "budget.max_wall_clock_s")) share <- left / k
    else share <- floor(left / k)
    if (!identical(cap, "budget.max_usd") && share < 1) short <- c(short, cap)
    config$values[[cap]] <- share
  }
  if (length(short)) {
    attr(config, "short") <- sprintf("a share of %s is below 1", paste(short, collapse = ", "))
  }
  config
}

#' Merge the parts and let the task's own tests judge the result, through
#' the gate and the finish of ag_run(), then write the arm's record.
#' @noRd
ag_swarm_finish <- function(st, task, client, model, sandbox, args) {
  if (hr_stop_requested() ||
      any(vapply(st$parts, function(p) identical(p$status, "stopped"), NA))) {
    st$note <- "asked to stop"
    return(ag_swarm_record(st, list(correct = FALSE, status = "stopped",
                                    stop_reason = "stop_requested", failure_kind = "stopped",
                                    patch_lines = 0L, rounds = 0L)))
  }
  usable <- Filter(function(p) p$status %in% c("passed", "submitted"), st$parts)
  patches <- lapply(usable, `[[`, "patch")
  dir <- file.path(st$dir, "merged")
  # Judging takes no step and no call, so the tests run even with every cap
  # used up. A governor takes no step or time cap of 0; the calls, dollars and
  # tokens left stay as they are, and hold a verifier that asks a model.
  # When what the parts spent is not known, nothing more may be spent.
  left <- ag_edits_left(st)
  if (is.na(left$values[["budget.max_usd"]])) left$values[["budget.max_usd"]] <- 0
  left$values[["budget.max_steps"]] <- max(1, left$values[["budget.max_steps"]])
  left$values[["budget.max_wall_clock_s"]] <- max(0.001, left$values[["budget.max_wall_clock_s"]])
  got <- ag_arm_run(st, "merged", left, dir, function(config, dir) {
    res <- ag_merged_run(task, patches, client, config, model, dir, sandbox, args)
    ag_run_not_cut(res)
    st$left_out <- res$left_out
    list(res = res, rec = ag_runner_record(res, client))
  }, "swarm", key = ".merged")  # No part's name starts with a dot.
  for (n in names(st$left_out)) st$parts[[n]]$conflict <- st$left_out[[n]]
  ag_swarm_record(st, got$rec)
}

#' The arm's record from the merged run's, and swarm.json beside it.
#' @noRd
ag_swarm_record <- function(st, rec) {
  add <- function(k) {
    sum(vapply(st$runs, function(r) as.numeric(r$rec[[k]] %ag||% NA), numeric(1)))
  }
  for (k in c("steps", "denials", "tokens_in", "tokens_out", "tokens_cached",
              "tokens_cache_write", "tokens_reasoning", "compactions", "refusals",
              "governor_refusals")) {
    if (length(st$runs)) rec[[k]] <- add(k)
  }
  for (k in c("tokens_in", "tokens_out", "tokens_cached", "tokens_cache_write", "tokens_reasoning",
              "refusals", "governor_refusals")) {
    rec[[k]] <- (rec[[k]] %ag||% 0) + st$editor[[k]]
  }
  rec$calls <- st$used$calls
  rec$spent_usd <- st$used$usd
  rec$seconds <- round(as.numeric(difftime(Sys.time(), st$started, units = "secs")), 1)
  status <- vapply(st$parts, `[[`, "", "status")
  finished <- status %in% c("passed", "submitted")
  extra <- list(
    swarm_parts = length(st$parts),
    swarm_started = sum(vapply(st$parts, function(p) isTRUE(p$calls > 0), NA)),
    swarm_finished = sum(finished),
    swarm_merged = if (is.null(st$runs[[".merged"]])) 0L else {
      sum(finished & vapply(st$parts, function(p) ag_is_patch(p$patch), NA)) - length(st$left_out)
    },
    swarm_left_out = if (length(st$left_out)) paste(names(st$left_out), collapse = ";") else
      NA_character_,
    swarm_longest_s = max(0, vapply(st$parts, function(p) as.numeric(p$seconds), 0)),
    swarm_note = st$note, swarm_plan = st$plan,
    swarm_plan_usd = if (is.na(st$plan)) NA_real_ else st$editor$usd)
  ag_write_json(c(extra, list(plan_why = st$why, parts = lapply(st$parts, function(p) {
    p$changed <- ag_is_patch(p$patch)
    p$patch <- NULL
    p
  }))), file.path(st$dir, "swarm.json"))
  c(rec, extra)
}

#' A run whose change is `patches` merged, not a model's work: the workspace,
#' the gate and the finish of ag_run() with no turn asked of a model. Returns
#' the `ag_result`, with `left_out`, the patches that did not merge, and `output`, the end of the
#' visible test's output. `pre` is
#' an ag_preflight() the caller made. With `whole` given, a branch is made
#' only when it is TRUE and every patch merged.
#' @noRd
ag_merged_run <- function(task, patches, client, config, model = NULL, run_dir, sandbox = NULL,
                          args = list(), pre = NULL, whole = NULL) {
  model <- model %ag||% config$values[["model.actor"]]
  pre <- pre %ag||% ag_preflight(client, config, sandbox, isTRUE(args$allow_uncapped),
                                 model %ag||% ag_client_model(client))
  old_opts <- hr_options(c(hr_config_options(config), list(offline_only = ag_offline_only(pre))))
  on.exit(hr_options(old_opts), add = TRUE)
  run_dir <- ag_run_dir(run_dir)
  claim <- ag_run_claim(run_dir)
  on.exit(ag_run_release(claim), add = TRUE)
  meta <- list(run_id = sprintf("%s-%s-%s", task$id, format(Sys.time(), "%Y%m%d-%H%M%S"),
                                basename(tempfile(pattern = ""))),
               task = unclass(task), config_hash = hr_config_hash(config),
               profile = config$profile, sandbox = pre$sandbox, model = model %ag||% NA,
               offline = pre$offline, started = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"),
               harnessr = as.character(utils::packageVersion("harnessr")),
               caps_off = as.list(config$caps_off), merged_from = as.list(names(patches)),
               deliver = if (identical(args$deliver, "branch")) "branch",
               usd_cap_unenforced = isTRUE(pre$unpriced))
  ag_write_json(meta, file.path(run_dir, "run.json"))
  saveRDS(config, file.path(run_dir, "config.rds"))
  own <- args[setdiff(names(args), names(formals(ag_run)))]
  sb <- do.call(ag_sandbox, c(list(task$repo, ref = task$ref, kind = pre$sandbox),
                              ag_run_sandbox_args(pre$sandbox, config$values, own)))
  on.exit(sb$dispose(), add = TRUE)
  meta$base_commit <- sb$base
  meta$removed <- ag_run_prepare(sb, task)
  ag_write_json(meta, file.path(run_dir, "run.json"))
  # Only a verifier that asks a model can spend here, on what is left.
  tr <- hr_trace(run_id = meta$run_id, governor = hr_config_governor(config),
                 purpose = "agent run", meta = list(task = task$id, config_hash = meta$config_hash))
  ctx <- ag_run_ctx(task, client, config, model, sb, tr, run_dir)
  # Nobody is there to repair the result, and there is one attempt to keep.
  ctx$repair_rounds <- 0L
  ctx$keep_best <- FALSE
  ctx$keep_output <- TRUE
  state <- ag_loop_state(list(list(role = "user", content = task$prompt)))
  left_out <- list()
  ag_run_loop(state, ctx, config$values, fn = function(state, ctx) {
    if (isTRUE(config$values[["verifier.baseline"]])) {
      state$baseline <- ag_run_baseline(ctx)
      if (isTRUE(state$baseline$invalid)) {
        state$status <- "error"
        state$stop_reason <- "task_invalid"
        return(invisible(state))
      }
    }
    merged <- ag_merge_patches(sb, patches)
    left_out <<- merged$left_out
    sb$reset(merged$patch)
    ag_loop_gate(state, ctx)
  })
  if (!is.null(whole) && (!whole || length(left_out))) meta$deliver <- NULL
  res <- ag_finish(state, ctx, task, config, run_dir, list(tr), meta)
  res$left_out <- left_out
  res$output <- state$output
  res
}

#' Merge patches made from the workspace's starting point, in order.
#'
#' Each becomes a commit on that point in the sandbox's own git folder, and
#' the commits are merged as git merges branches: the result is what a person
#' merging them gets. One that conflicts is left out whole. The workspace is
#' put back as it was. Returns `patch`, everything that merged as one patch,
#' and `left_out`, why each of the others did not, by name.
#' @noRd
ag_merge_patches <- function(sb, patches) {
  null_device <- if (identical(.Platform$OS.type, "windows")) "NUL" else "/dev/null"
  # -C for the commands that write relative to where they run. No hook runs.
  git <- function(..., out = NULL) {
    ag_git(c("-C", sb$root, "-c", paste0("core.hooksPath=", null_device),
             "-c", "commit.gpgSign=false", ...),
           git_dir = sb$base_dir, work_tree = sb$root, stdout_file = out)
  }
  at <- function(commit) {
    git("reset", "--quiet", "--hard", commit)
    git("clean", "-q", "-f", "-f", "-d")
  }
  base <- git("rev-parse", "HEAD")
  on.exit(at(base), add = TRUE)
  f <- tempfile("ag-merge-", fileext = ".diff")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  tip <- base
  left_out <- list()
  for (n in names(patches)) {
    if (!ag_is_patch(patches[[n]])) next
    writeBin(ag_text_bytes(patches[[n]]), f)
    at(base)
    why <- tryCatch({
      git("apply", "--index", "--binary", "--whitespace=nowarn", f)
      NULL
    }, ag_sandbox_error = function(e) "it does not apply to the starting commit")
    if (is.null(why)) {
      git("commit", "--quiet", "--no-verify", "-m", paste("part", n))
      side <- git("rev-parse", "HEAD")
      at(tip)
      why <- tryCatch({
        git("merge", "--quiet", "--no-verify", "--no-edit", side)
        NULL
      }, ag_sandbox_error = function(e) {
        files <- git("diff", "--name-only", "--diff-filter=U")
        # Without a file in conflict, the merge failed for another reason.
        if (!length(files)) stop(e)
        paste("it conflicts in", paste(files, collapse = ", "))
      })
      if (is.null(why)) tip <- git("rev-parse", "HEAD")
    }
    if (!is.null(why)) left_out[[n]] <- why
  }
  git("diff", "--no-color", "--binary", "--no-ext-diff", base, tip, out = f)
  list(patch = ag_bytes_text(readBin(f, "raw", file.size(f))), left_out = left_out)
}
