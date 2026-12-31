# core-compose-flow.R: flows, steps wired as a graph that run as one arm.
#
# A chain runs steps in a straight line. A flow lets a step follow any others,
# run only when a condition holds, or send its output back to an earlier step
# a limited number of times. A flow is an ordinary hr_arm with the same step
# attribute as a chain, so hr_benchmark(), hr_settings(), hr_set() and
# hr_sweep() take it. The wiring is checked when the flow is built: a cycle
# exists only where `back_to` makes one, and always has a limit.

#' Wire a step into a flow
#'
#' `hr_node()` says where a step stands in an [hr_flow()]: which steps it
#' follows, when it runs, and whether it sends its output back to an earlier
#' step. A step given to [hr_flow()] without `hr_node()` follows the step
#' before it, passing over one that goes back.
#'
#' @param step A step from [hr_step()] or another function that makes one.
#' @param after The names of the steps this one follows. `NULL`: the step before
#'   it in the flow that does not go back. `character(0)`: none, so it takes the item.
#' @param when `NULL`, or a function of the step's input that returns `TRUE` to
#'   run the step and `FALSE` to skip it.
#' @param back_to `NULL`, or the name of an earlier step this step's output is
#'   sent back to, which makes a loop. No step may follow this one.
#' @param max_times The most times the loop goes back, a whole number of 1 or
#'   more. Required with `back_to`.
#' @param at_limit What happens when `when` still says to go back after
#'   `max_times`: `"stop"` ends the run with an error of class
#'   `hr_flow_limit`, `"go_on"` leaves the loop and runs the steps after it.
#' @param wait_for `"person"` stops the flow before this step until a person
#'   answers (see [hr_flow_answer()]). The flow needs `save_dir`.
#' @param input What the step gets: `"after"`, what the steps it follows returned,
#'   or `"item"`, the item the flow was given. `when` gets the first either way.
#' @param save Whether a flow with `save_dir` saves what the step returned. Use
#'   `FALSE` for a step that must run each time, such as one that reads the
#'   latest data.
#' @return An object of class `hr_node`, for [hr_flow()].
#' @seealso [hr_flow()],
#'   `vignette("workflows")`, section "Add a check and a loop"
#' @family harness
#' @export
#' @examples
#' fix <- hr_step("fix", function(input, ctx) input + 1)
#' hr_node(fix, after = "check", back_to = "check", when = function(x) x < 3, max_times = 5)
hr_node <- function(step, after = NULL, when = NULL, back_to = NULL, max_times = NULL,
                    at_limit = c("stop", "go_on"), save = TRUE, wait_for = NULL,
                    input = c("after", "item")) {
  plain_args()
  bad <- function(...) gr_abort(sprintf(...), class = c("hr_bad_flow", "gr_bad_setting"))
  if (!inherits(step, "hr_step")) bad("`step` must be a step from hr_step().")
  if (!is.null(after) && (!is.character(after) || anyNA(after) || anyDuplicated(after))) {
    bad("`after` must be NULL or the names of steps, each once.")
  }
  if (!is.null(when) && !is.function(when)) {
    bad("`when` must be NULL or a function of the step's input.")
  }
  input <- match.arg(input)
  if (!is.null(wait_for) && !identical(wait_for, "person")) {
    bad("`wait_for` must be NULL or \"person\".")
  }
  if (!is.logical(save) || length(save) != 1L || is.na(save)) bad("`save` must be TRUE or FALSE.")
  at_limit <- match.arg(at_limit)
  if (is.null(back_to)) {
    if (!is.null(max_times)) bad("`max_times` is for a step with `back_to`.")
  } else {
    if (!is_bench_string(back_to)) bad("`back_to` must be NULL or the name of one step.")
    whole <- is.numeric(max_times) && length(max_times) == 1L && is.finite(max_times) &&
      max_times >= 1 && max_times == round(max_times) && max_times <= .Machine$integer.max
    if (!whole) bad("A step with `back_to` needs `max_times`, a whole number of 1 or more.")
    if (is.null(when) && at_limit == "stop") {
      bad(paste("A step with `back_to` and no `when` always reaches `max_times`. Give `when`,",
                "or at_limit = \"go_on\" to go round a set number of times."))
    }
    max_times <- as.integer(max_times)
  }
  structure(list(step = step, after = after, when = when, back_to = back_to,
                 max_times = max_times, at_limit = at_limit, save = save,
                 wait_for = wait_for, input = input), class = "hr_node")
}

#' @export
print.hr_node <- function(x, ...) {
  cat(sprintf("<hr_node> %s\n", node_line(attr(x$step, "name", exact = TRUE), x)))
  invisible(x)
}

#' One node of a flow in words.
#' @noRd
node_line <- function(name, node) {
  after <- if (is.null(node$after)) "after the step before it" else
    if (length(node$after)) paste("after", paste(node$after, collapse = ", ")) else "takes the item"
  paste0(name, ": ", after, if (identical(node$input, "item")) ", given the item",
         if (!is.null(node$wait_for)) ", once a person says so", if (!is.null(node$when)) ", when its condition holds",
         if (!is.null(node$back_to)) {
           sprintf(", back to %s at most %d time(s), then %s", node$back_to, node$max_times,
                   if (node$at_limit == "stop") "stop" else "go on")
         })
}

#' A flow in words, for print(): each step in the order the wiring allows, what
#' it follows and what decides whether it runs, then the limits.
#' @noRd
flow_lines <- function(flow, name) {
  nodes <- flow_wire(flow$nodes)
  order <- flow_plan(nodes, sprintf("Flow '%s'", name))$order
  c("  steps:", vapply(order, function(n) paste0("    ", node_line(n, nodes[[n]])), ""),
    if (!is.null(flow$max_usd)) sprintf("  at most %s US dollars a run", limit_text(flow$max_usd)),
    if (!identical(as.integer(flow$workers), 1L)) {
      sprintf("  up to %d steps at the same time", as.integer(flow$workers))
    },
    if (!is.null(flow$save_dir)) sprintf("  saved in %s", flow$save_dir))
}

#' Run steps as a graph, with branches and loops, as one arm
#'
#' `hr_flow()` turns steps into an [hr_arm()], as [hr_chain()] does, and lets
#' them branch, join and loop. Wire a step with [hr_node()]; one given as it
#' is follows the step before it, so a flow of plain steps runs as a chain
#' does.
#'
#' Print a flow to see its wiring: each step in order, what it follows, whether a
#' condition or a person decides if it runs, and where it goes back to.
#'
#' @section What a step gets:
#' A step that follows one other gets what that step returned. A step that
#' follows several gets a named list of what those that ran returned. A step
#' that follows none gets the item. `ctx` is as in a chain, with
#' `ctx$results` added, the latest output of the steps it comes after, of the
#' step that goes back over it and of loops that ended before it, by name, and `ctx$item`, the item the flow was given.
#'
#' A step that makes requests outside `ctx`, as [ag_step()] does for a coding
#' agent, can keep to the run's limits with two more. `ctx$left()` returns what
#' the run may still use, a list of `usd`, `calls` and `tokens`, each `Inf` when
#' it has no limit. `ctx$add_trace(trace)` adds the requests of a trace of its
#' own to the run's. `ctx$left()$governor` is a governor with what is left, for a
#' trace of your own. Call `ctx$add_trace(trace, later = TRUE)` before its first
#' request as well: with several `workers`, what the step had sent is then counted
#' even when its process dies before it adds the trace.
#'
#' `ctx$once(key, make)` settles a value for the whole run: the first step to ask
#' for `key` gets what the function `make()` returns, and every later one gets that
#' value. A run that goes on from `save_dir` gets it too, as long as the step that
#' made it is as it was. The value is made again when the settings, the code or the
#' input of that step changed, in another arm or under another `ctx$item_id` of a
#' benchmark, and each time a step with `save = FALSE` that makes it runs. A saved
#' step that had read another value runs again.
#'
#' For a value that depends on none of these, `ctx$once(key, make, shared = TRUE)`
#' keeps one for every run of the item in that folder. [ag_step()] keeps the commit
#' its coding agents start from that way. The same `key` without `shared` is another
#' value, and the `make` of a shared value cannot ask for one that is not shared.
#' A `key` that holds an environment, an S4 object or an external pointer is
#' refused, since its content is no part of a hash (see [hr_hash()]).
#'
#' Two limits hold for a value that is not shared, in a flow with `save_dir`:
#' \itemize{
#'   \item A finished step that only read the value can run again, and be paid for
#'     again within `max_usd`, when a step beside it failed or `workers` changed.
#'     The value can then be a new one, the same for every step of that run. Steps
#'     that ask for such a value are not shared between the arms of a benchmark. To
#'     avoid both, make the value in a step of its own, as its output, and have the
#'     steps that need it follow that one.
#'   \item A value stays when its step fails after `make()` returned. So `make()`
#'     should depend only on the item, the settings and the step's input, and not on
#'     something random or a model's reply from earlier in the step.
#' }
#'
#' @section Branches:
#' A step whose `when` is `FALSE` is skipped, and so is a step all of whose
#' `after` steps were skipped. A step that follows several runs once each of
#' them has run or been skipped, when at least one ran.
#'
#' @section Loops:
#' A step with `back_to` runs after the step it checks, and its output becomes
#' the input of the step it goes back to. Every step between the two runs
#' again. The steps after the loop wait until it is done: when `when` is
#' `FALSE`, or at `max_times` with `at_limit = "go_on"`. A loop may hold
#' another, whose count starts again each time round. Loops that overlap in
#' any other way are refused.
#'
#' A flow with a loop, several `workers` or an agent ([ag_step()]) needs
#' `max_usd`. It holds the
#' requests made through `ctx` and those given `ctx$trace` or added with `ctx$add_trace()`, on top of any
#' limit the run already has. It does not see a request a step sends in some
#' other way.
#'
#' @section Steps at the same time:
#' With `workers` above 1, steps that do not depend on each other run together,
#' each in an R process of its own, at most that many at once. All that can run
#' at one moment start together, and the next start when they are done. The
#' result is the same as with one worker, for steps that depend only on what they
#' are given. It needs the 'future' and 'future.apply' packages; without them, or
#' when the run has too little left to share out, steps run one at a time.
#'
#' Steps that run together each get an equal share of what the run has left, so
#' together they cannot pass a limit. One that its share stops part way is an
#' error, though the run may have more. When a step fails, those beside it finish
#' and are saved. When a process dies, those that had finished are saved. A step
#' cannot change a variable in your session from its own process.
#'
#' @section Going on after a stop:
#' With `save_dir`, what each step returned is saved there as it finishes. Run
#' the flow on the same item again, after an error, an interrupt or a crash, and
#' it goes on from there. A saved step runs again when its code, its settings,
#' what it was given, what it got from `ctx$once()`, or the address, model or
#' `extra_body` of the client changed. In a benchmark, a step that reads
#' `ctx$params`, `ctx$arm` or `ctx$item_id` has a saved result for each value of
#' it. A step of yours that uses `ctx` in another way than `ctx$name`, such as in
#' `arm$run(input, ctx)`, may read any of them, so it has one for each arm and item.
#' Give a function only the parts of `ctx` it needs, and the arms share the step.
#' A change to anything else you put in `ctx` is not noticed. A step that
#' did not finish, a held one and one with `save = FALSE` always run again. For a
#' fresh run, give another folder.
#'
#' `max_usd` then holds all the attempts at one item together, in a benchmark
#' those of each arm by themselves. An agent that was
#' cut off with the whole process counts as having spent its own `max_usd`,
#' since what it did spend is not known, and any other step counts what its
#' finished requests cost. To go on when nothing is left, raise `max_usd`.
#'
#' A run is known by the flow's name, the item and the draw. One process at a
#' time may work on it; another is refused with an error of class
#' `hr_flow_busy`. The files hold what the steps returned, so keep the folder as
#' private as that. A result with the value of a credential in it is not saved,
#' with a warning, and a question or an answer with one is refused. They are R data files: use only a folder you trust. A step
#' that returns something live, such as a connection, needs `save = FALSE`.
#'
#' In a benchmark, a saved step takes no time and spends nothing, so do not
#' compare the cost of arms with a folder that already holds results.
#'
#' @section What it returns:
#' The output of the last step, the one no step follows except to go back. When
#' the flow ends in several steps, it is the
#' output of the one that ran, or a named list when more than one ran. When
#' none ran, the run is an error of class `hr_flow_no_result`.
#'
#' Each pass of a step is noted in `ctx$trace` under the label `flow_step`, with
#' the step's name, which pass it was and whether it ran, was skipped or was
#' already saved. To keep what each step was given and returned as well, put an
#' [hr_flow_log()] in the context as `flow_log`. [hr_graph()] draws the flow and
#' replays such a run.
#'
#' @section Deriving a flow:
#' Given a flow or a chain first, `hr_flow()` derives a new flow from it. `x =
#' NULL` drops step `x`. A plain step replaces step `x` and keeps its wiring;
#' an [hr_node()] replaces both. A step under a new name is added at the end.
#' A step that named no `after` then follows the step now before it. A step that
#' another names cannot be dropped.
#'
#' @param ... Steps and nodes, named or not, or a flow or chain to derive from
#'   followed by steps, nodes and `NULL`s.
#' @param name The flow's name, one string, as an arm's name.
#' @param max_usd The most one run of the flow may spend, in US dollars.
#'   Required when the flow has a loop, an agent or several workers; `NULL`
#'   leaves the run's own limits.
#' @param save_dir A folder to save each finished step in, so that a run that
#'   stopped can go on; `NULL` saves nothing.
#' @param workers The most steps to run at the same time, 1 to 32.
#' @param version The flow's version, one string.
#' @return An [hr_arm()] with the attributes `hr_steps`, the named list of its
#'   steps, and `hr_flow`, its wiring. Wiring that cannot run is an error of
#'   class `hr_bad_flow`.
#' @seealso [hr_node()], [hr_flow_patterns] for ready-made flows,
#'   [hr_flow_waiting()], [hr_chain()], [hr_step()], [hr_set()], [hr_sweep()],
#'   `vignette("workflows")`, section "A first workflow: two steps"
#' @family harness
#' @export
#' @examples
#' draft <- hr_step("draft", function(input, ctx) list(text = input, passed = FALSE))
#' check <- hr_step("check", function(input, ctx) {
#'   input$passed <- nchar(input$text) >= 8
#'   input
#' })
#' longer <- hr_step("longer", function(input, ctx) {
#'   input$text <- paste0(input$text, "!")
#'   input
#' })
#' final <- hr_step("final", function(input, ctx) input$text)
#' flow <- hr_flow(draft, check,
#'                 longer = hr_node(longer, after = "check", back_to = "check",
#'                                  when = function(x) !x$passed, max_times = 5),
#'                 final,
#'                 name = "until-long-enough", max_usd = 1)
#' flow$run("hello", list())
hr_flow <- function(..., name, max_usd = NULL, save_dir = NULL, workers = 1L,
                    version = "0.0.1") {
  plain_args(skip = "max_usd")
  given_usd <- max_usd
  if (missing(name) || !is_bench_string(name)) {
    gr_abort("A flow needs `name`, one non-blank string.", class = c("hr_bad_flow", "hr_bad_arm"))
  }
  what <- sprintf("Flow '%s'", name)
  if (!is_bench_string(version)) {
    gr_abort(sprintf("%s: `version` must be one non-blank string.", what),
             class = c("hr_bad_flow", "hr_bad_arm"))
  }
  got <- flow_nodes(list(...), what)
  max_usd <- if (missing(max_usd)) got$max_usd else plain_values(max_usd, name = "max_usd")
  if (missing(save_dir)) save_dir <- got$save_dir
  if (missing(workers)) workers <- got$workers
  whole <- is.numeric(workers) && length(workers) == 1L && workers %in% 1:32
  if (!whole) {
    gr_abort(sprintf("%s: `workers` must be a whole number from 1 to 32.", what),
             class = c("hr_bad_flow", "gr_bad_setting"))
  }
  if (!is.null(save_dir) && !is_bench_string(save_dir)) {
    gr_abort(sprintf("%s: `save_dir` must be NULL or one folder.", what),
             class = c("hr_bad_flow", "gr_bad_setting"))
  }
  nodes <- flow_wire(got$nodes)
  plan <- flow_plan(nodes, what)
  if (!is.null(max_usd) && !(is.numeric(max_usd) && length(max_usd) == 1L &&
                             is.finite(max_usd) && max_usd > 0)) {
    gr_abort(sprintf("%s: `max_usd` must be one number above 0.", what),
             class = c("hr_bad_flow", "gr_bad_setting"))
  }
  agents <- any(vapply(nodes, function(n) inherits(n$step, "hr_step_agent"), NA))
  waits <- names(nodes)[!vapply(nodes, function(n) is.null(n$wait_for), NA)]
  if (length(waits) && is.null(save_dir)) {
    gr_abort(sprintf("%s: step '%s' waits for a person, so the flow needs `save_dir` to go on from.",
                     what, waits[1]), class = c("hr_bad_flow", "gr_bad_setting"))
  }
  if (is.null(max_usd) && (length(plan$loops) || agents || workers > 1)) {
    gr_abort(sprintf("%s has %s, so it needs `max_usd`, the most a run of it may spend.", what,
                     if (length(plan$loops)) "a loop" else if (agents) "an agent" else "several workers"),
             class = c("hr_bad_flow", "gr_bad_setting"))
  }
  flow_check_kinds(nodes, plan, what)
  arm <- flow_arm(nodes, plan, name, max_usd, save_dir, workers, version)
  # The flow as an earlier version made it, with its 64-bit integers as given.
  was <- lapply(nodes, function(n) {
    n$step <- step_given(n$step)
    n
  })
  if (inherits(given_usd, "integer64") || !identical(was, nodes)) {
    old <- flow_arm(was, plan, name, given_usd %||% max_usd, save_dir, workers, version)
    attr(arm, "hr_hash_was") <- hash_given(arm$hash, old$hash)
    if (!is.null(save_dir)) arm <- flow_saved_before(arm, nodes, was)
  }
  attr(arm, "hr_flow") <- list(nodes = got$nodes, max_usd = max_usd, save_dir = save_dir,
                               workers = workers)
  arm_annotate(arm, rebuild = chain_rebuild(arm))
}

#' The arm of a flow whose nodes are checked and wired.
#' @noRd
flow_arm <- function(nodes, plan, name, max_usd, save_dir, workers, version) {
  steps <- lapply(nodes, `[[`, "step")
  flow_fp <- hr_hash(list(
    flow = lapply(names(nodes), function(n) {
      c(step_identity(n, steps[[n]]),
        list(after = nodes[[n]]$after, back_to = nodes[[n]]$back_to,
             max_times = nodes[[n]]$max_times, at_limit = nodes[[n]]$at_limit,
             wait_for = nodes[[n]]$wait_for, input = nodes[[n]]$input,
             when = if (!is.null(nodes[[n]]$when)) {
               fn_fingerprint(nodes[[n]]$when, values = TRUE, follow = TRUE,
                              visited = fp_visit(nodes[[n]]$when, parts = FALSE))
             }), if (isTRUE(nodes[[n]]$named)) list(named = TRUE))
    }),
    max_usd = max_usd, version = version))
  run <- flow_run(flow_fp, lapply(nodes, function(n) {
    list(fn = step_runner(n$step), params = attr(n$step, "resolved", exact = TRUE),
         after = n$after, when = n$when, back_to = n$back_to, max_times = n$max_times,
         at_limit = n$at_limit, held = step_held(n$step), save = n$save,
         wait_for = n$wait_for, input = n$input, named = n$named,
         id = flow_step_id(n$step),
         most = if (inherits(n$step, "hr_step_agent")) attr(n$step, "resolved", exact = TRUE)$max_usd)
  }), plan, max_usd, save_dir, name, as.integer(workers))
  steps_arm(name, run, steps, flow_fp, version)
}

#' What a flow knows a step by in its saved files.
#' @noRd
flow_step_id <- function(step) hr_hash(step_identity(attr(step, "name", exact = TRUE), step))

#' What an arm is known by in the saved files of a flow.
#' @noRd
flow_arm_key <- function(name, params) hr_hash(list(name, params))

#' The arm of a flow that finds what an earlier version saved: `was` has the
#' nodes with the 64-bit integers of their settings as given, whose hashes that
#' version named the files by. They go with the folder, so that a session or a
#' process that gets the arm from a file has them (see flow_saved()).
#' @noRd
flow_saved_before <- function(arm, nodes, was) {
  known <- lapply(names(nodes), function(n) {
    id <- flow_step_id(nodes[[n]]$step)
    stats::setNames(list(hash_given(id, flow_step_id(was[[n]]$step))), id)
  })
  key <- flow_arm_key(arm$name, arm$params)
  given <- steps_settings(lapply(was, `[[`, "step"))
  known <- c(known, list(stats::setNames(list(hash_given(key, flow_arm_key(arm$name, given))), key)))
  run <- environment(arm$run)
  attr(run$save_dir, "hr_hash_was") <- unlist(known, recursive = FALSE)
  arm
}

#' The nodes with every `after` filled in: a step that names none follows the
#' nearest one before it that does not go back.
#' @noRd
flow_wire <- function(nodes) {
  last <- character(0)
  for (n in names(nodes)) {
    if (is.null(nodes[[n]]$after)) nodes[[n]]$after <- last
    if (is.null(nodes[[n]]$back_to)) last <- n
  }
  nodes
}

#' The nodes hr_flow() was given, by name, as they were given.
#' @noRd
flow_nodes <- function(args, what) {
  bad <- function(...) gr_abort(paste0(what, sprintf(...)), class = c("hr_bad_flow", "hr_bad_arm"))
  given <- names(args) %||% rep("", length(args))
  given[is.na(given)] <- ""
  nodes <- list()
  max_usd <- save_dir <- NULL
  workers <- 1L
  if (length(args) && inherits(args[[1]], "hr_arm")) {
    wired <- attr(args[[1]], "hr_flow", exact = TRUE)
    steps <- attr(args[[1]], "hr_steps", exact = TRUE)
    if (!length(steps)) bad(": arm '%s' has no steps to derive from.", args[[1]]$name)
    nodes <- wired$nodes %||% flow_nodes(steps, what)$nodes
    max_usd <- wired$max_usd
    save_dir <- wired$save_dir
    workers <- wired$workers %||% 1L
    args <- args[-1]
    given <- given[-1]
  }
  from <- names(nodes)
  seen <- character(0)
  for (i in seq_along(args)) {
    x <- args[i][[1]]
    nm <- given[[i]]
    if (is.null(x)) {
      if (!nm %in% from) bad(": there is no step '%s' to drop.", nm)
      nodes[[nm]] <- NULL
      seen <- c(seen, nm)
      next
    }
    node <- if (inherits(x, "hr_node")) x else if (inherits(x, "hr_step")) hr_node(x)
    if (is.null(node)) {
      bad(paste(": argument %d is not a step or a node. Only the first may be a flow or a",
                "chain to derive from."), i)
    }
    if (!nzchar(nm)) nm <- attr(node$step, "name", exact = TRUE)
    chain_check_name(nm, what)
    if (nm %in% c("max_usd", "save_dir", "workers")) {
      bad(": '%s' is an argument of hr_flow() and cannot name a step.", nm)
    }
    if (nm %in% seen || (nm %in% names(nodes) && !nm %in% from)) {
      bad(" names step '%s' more than once.", nm)
    }
    seen <- c(seen, nm)
    attr(node$step, "name") <- nm
    if (inherits(x, "hr_step") && nm %in% names(nodes)) {
      nodes[[nm]]$step <- node$step
      next
    }
    nodes[[nm]] <- node
  }
  if (!length(nodes)) bad(" has no steps.")
  list(nodes = nodes, max_usd = max_usd, save_dir = save_dir, workers = workers)
}

#' The wiring of a flow, checked: the steps in an order that respects `after`,
#' the steps each one comes after at any distance, the steps in each loop and
#' the steps the flow ends in.
#' @noRd
flow_plan <- function(nodes, what) {
  bad <- function(...) gr_abort(paste0(what, ": ", sprintf(...)), class = c("hr_bad_flow", "hr_bad_arm"))
  nms <- names(nodes)
  loops <- nms[!vapply(nodes, function(n) is.null(n$back_to), NA)]
  for (n in nms) {
    gone <- setdiff(c(nodes[[n]]$after, nodes[[n]]$back_to), nms)
    if (length(gone)) bad("step '%s' names '%s', which is not one of its steps.", n, gone[1])
    wrong <- intersect(nodes[[n]]$after, loops)
    if (length(wrong)) {
      bad("step '%s' follows '%s', which goes back to '%s'. Have it follow the step '%s' follows.",
          n, wrong[1], nodes[[wrong[1]]]$back_to, wrong[1])
    }
  }
  order <- character(0)
  above <- list()
  while (length(order) < length(nms)) {
    ready <- Filter(function(n) all(nodes[[n]]$after %in% order), setdiff(nms, order))
    if (!length(ready)) {
      bad("steps %s wait for each other. A loop is made with `back_to` and `max_times`.",
          paste0("'", setdiff(nms, order), "'", collapse = ", "))
    }
    n <- ready[[1]]
    above[[n]] <- unique(c(unlist(above[nodes[[n]]$after]), nodes[[n]]$after))
    order <- c(order, n)
  }
  bodies <- lapply(stats::setNames(nm = loops), function(l) {
    to <- nodes[[l]]$back_to
    if (!to %in% above[[l]]) bad("step '%s' goes back to '%s', which does not come before it.", l, to)
    if (length(nodes[[to]]$after) > 1L) {
      bad("step '%s' goes back to '%s', which follows several steps. Go back to one that takes one input.",
          l, to)
    }
    Filter(function(n) to %in% c(n, above[[n]]), above[[l]])
  })
  for (a in loops) for (b in loops[seq_along(loops) > match(a, loops)]) {
    both <- length(intersect(bodies[[a]], bodies[[b]]))
    # One holds the other when the smaller is all in the larger. Two loops
    # round the same steps would each wait for the other.
    sizes <- lengths(bodies[c(a, b)])
    if (both && (both < min(sizes) || sizes[[1]] == sizes[[2]])) {
      bad("the loops of '%s' and '%s' overlap. One may hold the other, or they stay apart.", a, b)
    }
  }
  # A loop holds its own last step, and the last steps of the loops within it.
  bodies <- lapply(stats::setNames(nm = loops), function(l) {
    within <- Filter(function(m) all(bodies[[m]] %in% bodies[[l]]), loops)
    c(bodies[[l]], within)
  })
  # A step only a loop follows is a last step too: it is done when the loop is.
  forward <- nodes[setdiff(nms, loops)]
  ends <- setdiff(names(forward), unlist(lapply(forward, `[[`, "after")))
  held <- nms[vapply(nodes, function(n) step_held(n$step), NA)]
  for (n in held) {
    later <- setdiff(nms[vapply(nms, function(m) n %in% above[[m]], NA)], held)
    if (length(later) || n %in% unlist(bodies) || length(ends) > 1L) {
      gr_abort(sprintf(paste0("%s: step '%s' is held, so its result must not reach another step. ",
                              "It must be the flow's only last step, outside any loop; only ",
                              "other held steps may follow it."), what, n),
               class = c("hr_held_not_last", "hr_bad_flow", "hr_bad_arm"))
    }
  }
  # What each step sees in ctx$results: what it comes after, the whole of a
  # loop that was over before it, and the steps that go back over it. Another
  # step it has no tie to would be there or not by the order they ran in.
  sees <- lapply(stats::setNames(nm = nms), function(n) {
    done <- Filter(function(l) !n %in% bodies[[l]] && any(above[[n]] %in% bodies[[l]]), loops)
    round <- Filter(function(l) n %in% bodies[[l]], loops)
    intersect(nms, c(n, above[[n]], round, unlist(bodies[done])))
  })
  plan <- list(order = order, above = above, loops = bodies, ends = ends, sees = sees)
  # Go through once as a run does, so that no run can wait for itself.
  waiting <- nms
  while (length(waiting)) {
    ready <- flow_ready(waiting, nodes, plan)
    if (!length(ready)) {
      bad("step '%s' must run inside a loop that another step outside it waits for. Move it into or out of the loop.",
          Filter(function(n) all(!nodes[[n]]$after %in% waiting), plan$order[plan$order %in% waiting])[1])
    }
    waiting <- setdiff(waiting, ready[1])
  }
  plan
}

#' The waiting steps that may run now, in order: every step each follows has
#' run or been skipped, and so has every loop before it that it is not in.
#' @noRd
flow_ready <- function(waiting, nodes, plan) {
  open <- plan$loops[names(plan$loops) %in% waiting]
  Filter(function(n) {
    !any(nodes[[n]]$after %in% waiting) && !any(vapply(open, function(body) {
      !n %in% body && any(plan$above[[n]] %in% body)
    }, NA))
  }, plan$order[plan$order %in% waiting])
}

#' Check what each step of a flow takes against what comes before it, as
#' chain_check_order() does for a chain.
#' @noRd
flow_check_kinds <- function(nodes, plan, what) {
  kind <- function(n, io) attr(nodes[[n]]$step, io, exact = TRUE)
  for (n in plan$order) {
    takes <- kind(n, "input")
    if (is.null(takes) || takes == "state" || nodes[[n]]$input == "item") next
    if (length(nodes[[n]]$after) > 1L) {
      gr_abort(sprintf(paste0("%s: step '%s' takes \"%s\", but it follows several steps, so it ",
                              "gets a named list. Put a step before it that makes one of them."),
                       what, n, takes), class = c("hr_bad_flow", "hr_bad_arm"))
    }
    before <- lapply(stats::setNames(nm = plan$above[[n]]), kind, io = "output")
    answered <- names(before)[vapply(before, identical, NA, "answer")]
    if (length(answered) && takes != "answer") {
      gr_abort(sprintf(paste0("%s: step '%s' takes \"%s\", but it comes after step '%s', which ",
                              "returns the answer."), what, n, takes, answered[1]),
               class = c("hr_bad_flow", "hr_bad_arm"))
    }
    if (takes == "chunks" && !"chunks" %in% unlist(before)) {
      gr_warn(sprintf(paste0("%s: step '%s' takes chunks, but no step before it returns them, so ",
                             "it will cut the document into chunks at the default settings. Add ",
                             "a segment step before it to choose them."), what, n),
              class = "hr_chain_gap")
    }
  }
  invisible(NULL)
}

#' The run function of a flow. `flow_fp` is named in the body for the reason
#' given at chain_run(). The body is part of the hash of every flow, so what
#' need not be in it is in flow_walk().
#' @noRd
flow_run <- function(flow_fp, nodes, plan, max_usd, save_dir, name, workers) {
  force(flow_fp)
  force(nodes)
  force(plan)
  force(max_usd)
  force(save_dir)
  force(name)
  force(workers)
  function(item, ctx) {
    flow_fp
    base <- if (is.list(ctx)) ctx else list()
    if (!inherits(base[["trace"]], "gr_trace") && !(is.null(max_usd) && is.null(save_dir) && workers == 1L)) {
      base[["trace"]] <- hr_trace()
    }
    saved <- if (!is.null(save_dir)) flow_saved(save_dir, name, item, base)
    if (!is.null(saved)) on.exit(saved$close(), add = TRUE)
    if (!is.null(max_usd)) {
      trace <- base[["trace"]]
      trace_writable(trace)
      own <- trace[["governor"]]
      on.exit(trace[["governor"]] <- own, add = TRUE)
      # The trace's limits count what it had spent before the flow began. The
      # run's reserve is held out of the run's own limit, not out of the flow's.
      cap <- hr_governor(max_calls = NULL, max_cost_usd = budget_spent(trace) + flow_left(max_usd, saved),
                         max_tokens_total = NULL, max_output_tokens = NULL,
                         allowed_models = NULL, allow_unpriced = TRUE, reserve_calls = 0, reserve_usd = 0)
      trace[["governor"]] <- governor_tighter(trace_governor(trace), cap)
      base[["governor"]] <- trace[["governor"]]
    }
    base["item"] <- list(item)
    # A worker process has a temporary folder of its own, gone when it ends.
    base[["temp_dir"]] <- tempdir()
    if (inherits(base[["trace"]], "gr_trace")) {
      base[c("left", "add_trace")] <- trace_shares(base[["trace"]])
    }
    flow_walk(item, base, nodes, plan, name, saved, workers)
  }
}

#' What a step that sends requests outside its context needs to keep to the
#' run's limits: what is left of them, and a way to add what it used.
#' @noRd
trace_shares <- function(trace) {
  force(trace)
  list(
    left = function() {
      gov <- trace_governor(trace)
      of <- function(limit, used) max((finite_limit(limit) %||% Inf) - used, 0)
      list(governor = fork_governor(trace, gov), usd = of(gov$max_cost_usd, budget_spent(trace)),
           calls = of(gov$max_calls, trace$calls), tokens = of(gov$max_tokens_total, tokens_used(trace)))
    },
    add_trace = function(own, later = FALSE) {
      if (!inherits(own, "gr_trace") || identical(own, trace)) {
        gr_abort("`trace` must be another trace, from hr_trace().", class = "gr_bad_setting")
      }
      if (isTRUE(later)) trace_follow(trace, own) else trace_absorb(trace, own)
    })
}

#' A function that answers a question once for a whole run: the first call with a
#' key makes the value, and every later one gets that value, from another step or
#' another process too. The answers are files in `dir`, which is this run's own.
#' A key asked with `shared` is another question than the same key without it.
#' @noRd
run_once <- function(dir = tempfile("once-")) {
  force(dir)
  once_apart(function(key, make, shared) {
    blind <- hash_blind(key)
    if (!is.null(blind)) {
      gr_abort(sprintf(paste("`key` of ctx$once() holds an object of class \"%s\", whose content is not part of a",
                             "key, so another one would get its answer. Put what matters of it in a list."), blind),
               class = "gr_bad_setting")
    }
    file <- once_file(dir, list(key, shared))
    if (!is.null(got <- once_read(file))) return(got$value)
    value <- make()
    if (flow_has_secret(flow_bytes(value))) return(value)
    dir.create(dir, recursive = TRUE, showWarnings = FALSE, mode = "0700")
    # A link fails when the file is there, so of two steps that ask at the same
    # moment the first one's value stands.
    tmp <- temp_path("once-new-", dir = dir)
    on.exit(unlink(tmp, expand = FALSE))
    if (!flow_put(list(value = value), tmp)) return(value)
    suppressWarnings(file.link(tmp, file))
    if (is.null(once_read(file))) flow_put(list(value = value), file)
    (once_read(file) %||% list(value = value))$value
  })
}

#' `once` with an error for a value of one step or arm asked for while a shared
#' one is made: every arm would then get what was made from it.
#' @noRd
once_apart <- function(once) {
  force(once)
  sharing <- FALSE
  function(key, make, shared = FALSE) {
    if (!isTRUE(shared)) {
      if (sharing) {
        gr_abort(paste("The `make` of a shared value called ctx$once() without `shared = TRUE`. A shared value is",
                       "for every arm and setting, so it cannot be made from one that is not."),
                 class = "gr_bad_setting")
      }
      return(once(key, make, FALSE))
    }
    once(key, function() {
      was <- sharing
      on.exit(sharing <<- was, add = TRUE)
      sharing <<- TRUE
      make()
    }, TRUE)
  }
}

#' run_once() for a step of a flow with a folder, so that an answer outlives this
#' process. `outer` is the one of the run, which settles what its steps agree on.
#'
#' Arms and changed settings share the folder, and a value may depend on them. So
#' a value is kept under the step that made it, by that step's key (the first of
#' `step`; the others are those it had in an earlier version, see flow_saved()) and
#' by `arm`, what a benchmark told it, with what the step had read by then. A
#' `shared` value is kept under the question alone. With `kept`
#' FALSE the step runs each time, and so does the `make` of its own values.
#'
#' Each value the step gets is noted in the folder `log`, for its saved result: a
#' file, since a flow within the step may ask from another process. `first` says
#' that the step made the value itself, so a run where none is settled yet may
#' take the result and settle the value from it.
#' @noRd
run_once_saved <- function(dir, step, arm, kept, log, outer) {
  force(dir)
  force(step)
  force(arm)
  force(kept)
  force(log)
  force(outer)
  note <- function(read) {
    file <- once_file(log, read[c("key", "shared")])
    if (file.exists(file)) return(invisible(NULL))
    dir.create(log, recursive = TRUE, showWarnings = FALSE, mode = "0700")
    flow_put(read, file)
  }
  function(key, make, shared = FALSE) {
    shared <- isTRUE(shared)
    files <- if (shared) once_file(dir, list("shared", key)) else {
      vapply(step, function(one) once_file(dir, list("by step", one, arm, key)), "", USE.NAMES = FALSE)
    }
    file <- files[1]
    made <- NULL
    value <- outer(key, function() {
      got <- NULL
      if (shared || kept) for (f in files) if (is.null(got)) got <- flow_find(f, outer, arm)
      once_settle(got$reads, outer)
      for (read in got$reads) note(read)
      made <<- list(if (is.null(got)) make() else got$value)
      made[[1]]
    }, shared)
    print <- flow_print(value)
    # Of two steps that ask at the same moment, one gets what the other made.
    first <- shared || (!is.null(made) && identical(flow_print(made[[1]]), print))
    keep <- first && !flow_has_secret(flow_bytes(value))
    reads <- if (shared) list() else once_reads(log)
    # The keys of what it read before are in the file as well.
    if (keep && (if (shared) is.null(flow_read(file)) else kept && !flow_has_secret(flow_bytes(reads)))) {
      flow_put_read(list(value = value, print = print), reads, file)
    }
    note(list(key = key, shared = shared, arm = if (shared) "" else arm, first = first, print = print,
              value = if (keep) list(value)))
    value
  }
}

#' What a step has read with ctx$once(), from its log.
#' @noRd
once_reads <- function(log) {
  if (!is.null(log)) lapply(list_files(log, "^once-[0-9a-f]+[.]rds$", full.names = TRUE), readRDS)
}

#' Whether a run may take a result that was made from these values: each is of
#' this arm or shared, and is settled as it was, or not settled yet and the step
#' was the one to make it. A step that only read a value nobody settled yet runs
#' again: what its maker sees in this run is not known before it is reached.
#' @noRd
once_fits <- function(reads, once, arm) {
  for (read in reads) {
    if (!identical(read$arm, if (read$shared) "" else arm)) return(FALSE)
    # Asked with a `make` that leaves at once, so that asking settles nothing.
    got <- callCC(function(leave) list(once(read$key, function() leave(NULL), read$shared)))
    if (if (is.null(got)) !read$first else !identical(flow_print(got[[1]]), read$print)) return(FALSE)
  }
  TRUE
}

#' Settle for the run what a result taken from disk was made from.
#' @noRd
once_settle <- function(reads, once) {
  for (read in reads) if (length(read$value)) once(read$key, function() read$value[[1]], read$shared)
  invisible(NULL)
}

#' @noRd
once_file <- function(dir, key) file.path(dir, paste0("once-", substr(hr_hash(key), 1L, 24L), ".rds"))

#' @noRd
once_read <- function(file) {
  got <- if (file.exists(file)) tryCatch(suppressWarnings(readRDS(file)), error = function(e) NULL)
  if (is.list(got) && identical(names(got), "value")) got
}

#' Run a flow's steps, each once its `after` steps have run or been skipped
#' and any loop they are in is done, until none is left. With `workers` above
#' 1, all that may run at one moment run together, and the next are looked for
#' when they are done.
#' @noRd
flow_walk <- function(item, base, nodes, plan, name, saved = NULL, workers = 1L) {
  # For the message of a refusal: whether the limit in force is the flow's own,
  # the `cap` that the run function made.
  # What makes a flow for a person can note on the `max_usd` of its run function
  # what set it (governor_set_by()).
  cap <- parent.frame()[["cap"]]
  by <- attr(get0("max_usd", parent.frame()), "set_by", exact = TRUE) %||%
    sprintf("`max_usd` of the flow '%s'", name)
  gov <- if (inherits(base[["trace"]], "gr_trace")) base[["trace"]][["governor"]]
  if (inherits(cap, "hr_governor") && identical(gov[["max_cost_usd"]], cap[["max_cost_usd"]])) {
    gov <- governor_set_by(gov, c(max_cost_usd = by))
    trace <- base[["trace"]]
    trace[["governor"]] <- base[["governor"]] <- gov
  }
  # A flow in a flow, or in a benchmark, shares the answers of what it runs in.
  once <- base[["once"]]
  if (is.null(once)) base[["once"]] <- run_once() else
    if (is.function(once) && !any(c("shared", "...") %in% names(formals(once)))) {
      base[["once"]] <- once_apart(function(key, make, shared) once(key, make))
    }
  # Where each step that runs notes what it asked.
  logs <- character(0)
  on.exit(unlink(logs, recursive = TRUE, expand = FALSE), add = TRUE)
  state <- stats::setNames(rep("waiting", length(nodes)), names(nodes))
  passes <- stats::setNames(integer(length(nodes)), names(nodes))
  rounds <- passes
  out <- list()
  # For the step a loop went back to: what it was sent, and by which step.
  sent_back <- list()
  prints <- character(0)
  # What the steps were given and returned, for a run whose context has a log.
  notes <- flow_logger(base[["flow_log"]], name)
  record <- function(n, what) {
    trace_note(base[["trace"]], "flow_step", list(flow = name, step = n, pass = passes[[n]],
                                                  outcome = what))
  }
  # A step that is to run, with its input, or NULL once it was skipped.
  prepare <- function(n) {
    node <- nodes[[n]]
    skip <- function(what) {
      state[[n]] <<- "skipped"
      record(n, what)
      if (!is.null(notes)) notes$pass_by(n, passes[[n]] + 1L, what, node$after)
      NULL
    }
    from <- node$after[state[node$after] == "ran"]
    if (length(node$after) && !length(from)) return(skip("skipped"))
    listed <- length(node$after) > 1L || isTRUE(node$named)
    x <- if (!is.null(sent_back[[n]])) sent_back[[n]]$value[[1]] else
      if (!length(node$after)) item else if (listed) lapply(out[from], `[[`, 1L) else out[[from]][[1]]
    if (!is.null(node$when) && !flow_when(node$when, x, n, name)) return(skip("skipped"))
    if (!is.null(node$back_to) && rounds[[n]] >= node$max_times) {
      if (node$at_limit == "stop") {
        if (!is.null(notes)) notes$pass_by(n, passes[[n]] + 1L, "limit", from)
        gr_abort(sprintf("Flow '%s' went back from '%s' to '%s' %d time(s), its limit, and was not done.",
                         name, n, node$back_to, node$max_times), class = "hr_flow_limit")
      }
      return(skip("limit"))
    }
    # `when` saw what the step follows. The step itself may take the item.
    if (node$input == "item") x <- item
    shown <- Filter(function(m) m %in% names(out) && !nodes[[m]]$held, plan$sees[[n]])
    given <- list(pass = passes[[n]] + 1L, from = from, back = sent_back[[n]]$by, seen = prints[shown])
    # What `from` does not say: the item in place of its output, or a list of one output.
    given$gets <- if (node$input == "item") "item" else if (listed && length(from) == 1L) "named"
    if (!is.null(node$wait_for)) {
      answer <- saved$ask(n, node, given, x)
      if (is.null(answer)) {
        state[[n]] <<- "asked"
        record(n, "asked")
        if (!is.null(notes)) notes$pass_by(n, passes[[n]] + 1L, "asked", given$back %||% from)
        return(NULL)
      }
      if (!answer$approve) {
        if (!is.null(notes)) notes$pass_by(n, passes[[n]] + 1L, "refused", given$back %||% from)
        gr_abort(sprintf("Flow '%s': a person said no to step '%s'%s.", name, n,
                         if (nzchar(answer$note)) paste0(" (", answer$note, ")") else ""),
                 class = "hr_flow_refused")
      }
      if (length(answer$value)) x <- answer$value[[1]]
      given$answer <- answer$print
    }
    passes[[n]] <<- passes[[n]] + 1L
    list(name = n, flow = name, fn = node$fn, x = x, params = node$params, results = lapply(out[shown], `[[`, 1L),
         given = given)
  }
  finish <- function(job, value, was = "ran") {
    n <- job$name
    # Each output is kept in a list, so a step may return NULL.
    out[[n]] <<- list(value)
    state[[n]] <<- "ran"
    record(n, was)
    if (!is.null(notes)) {
      if (was == "saved") notes$begin(job)
      notes$end(n, value, was, nodes[[n]]$held)
    }
    back <- nodes[[n]]$back_to
    if (is.null(back)) return(invisible(NULL))
    again <- plan$loops[[n]]
    rounds[[n]] <<- rounds[[n]] + 1L
    rounds[setdiff(intersect(again, names(plan$loops)), n)] <<- 0L
    state[again] <<- "waiting"
    sent_back[again] <<- NULL
    sent_back[[back]] <<- list(value = out[[n]], by = n)
  }
  # Whether a step was done before, in a run that had settled the same values.
  reuse <- function(job) {
    got <- if (!is.null(job$file)) flow_find(job$file, base[["once"]], saved$arm)
    if (is.null(got)) got <- saved$earlier(job, base[["once"]])
    if (is.null(got)) return(FALSE)
    once_settle(got$reads, base[["once"]])
    prints[[job$name]] <<- got$print
    finish(job, got$value, "saved")
    TRUE
  }
  repeat {
    # Steps that wait for a person hold back only what depends on them.
    ready <- flow_ready(names(state)[state %in% c("waiting", "asked")], nodes, plan)
    ready <- ready[state[ready] == "waiting"]
    if (!length(ready)) break
    jobs <- list()
    for (n in if (workers > 1L) ready else ready[[1]]) {
      job <- prepare(n)
      if (is.null(job)) next
      if (!is.null(saved)) {
        job$key <- saved$key(n, nodes[[n]], job$given)
        job$file <- saved$file(nodes[[n]], job$key)
        if (reuse(job)) next
      }
      jobs[[n]] <- job
    }
    # One of them may have settled what another, looked at before it, had read.
    if (!is.null(saved)) while (any(was <- vapply(jobs, reuse, NA))) jobs <- jobs[!was]
    # Once all are ready: an error in one leaves the others not begun.
    if (!is.null(saved)) for (n in names(jobs)) {
      jobs[[n]]$most <- nodes[[n]]$most
      jobs[[n]]$ledger <- saved$start(nodes[[n]])
      jobs[[n]]$once <- list(dir = saved$dir, step = jobs[[n]]$key$all, arm = saved$arm,
                             kept = !is.null(jobs[[n]]$file), log = tempfile("asked-"))
      logs <- c(logs, jobs[[n]]$once$log)
    }
    if (!is.null(saved) && length(jobs) > 1L) {
      marks <- flow_secret_marks()
      for (n in names(jobs)) jobs[[n]]$marks <- marks
    }
    if (!is.null(notes)) for (job in jobs) notes$begin(job)
    done <- if (length(jobs) > 1L) flow_together(jobs, base, workers) else
      lapply(jobs, function(job) list(value = flow_do(job, base)))
    for (n in names(done)) {
      if (!is.null(done[[n]]$error) || isTRUE(done[[n]]$interrupted)) next
      # A worker has saved and printed its own (see flow_worker()).
      if (!is.null(saved)) prints[[n]] <- done[[n]]$print %||% saved$keep(jobs[[n]], done[[n]]$value)
      finish(jobs[[n]], done[[n]]$value)
    }
    # Raised once the steps beside it are recorded and saved. An interrupt goes
    # on as one, so that no caller takes it for the failure of this item.
    if (any(vapply(done, function(d) isTRUE(d$interrupted), NA))) {
      signalCondition(structure(class = c("interrupt", "condition"), list(message = "", call = NULL)))
      invokeRestart("abort")
    }
    for (n in names(done)) if (!is.null(done[[n]]$error)) stop(done[[n]]$error)
  }
  asked <- names(state)[state == "asked"]
  if (length(asked)) {
    gr_abort(sprintf(paste("Flow '%s' waits for a person at step %s. See hr_flow_waiting(), answer with",
                           "hr_flow_answer(), then run the flow on the same item again."), name,
                     paste0("'", asked, "'", collapse = ", ")),
             class = "hr_flow_waits", steps = asked, folder = saved$dir)
  }
  ended <- plan$ends[state[plan$ends] == "ran"]
  if (!length(ended)) {
    gr_abort(sprintf("Flow '%s' ended with none of its last steps run (%s): each was skipped.",
                     name, paste(plan$ends, collapse = ", ")), class = "hr_flow_no_result")
  }
  if (length(ended) == 1L) out[[ended]][[1]] else lapply(out[ended], `[[`, 1L)
}

#' Run one step. What it spends is written to its ledger, when it has one.
#' @noRd
flow_do <- function(job, ctx) {
  ctx[["step"]] <- job$name
  ctx["step_params"] <- list(job$params)
  ctx[["results"]] <- job$results
  if (!is.null(job$once)) {
    ctx[["once"]] <- do.call(run_once_saved, c(job$once, list(outer = ctx[["once"]])))
  }
  trace <- ctx[["trace"]]
  if (!is.null(job$ledger)) {
    start <- trace$spent_usd %||% 0
    if (flow_ran(job$ledger)) flow_note(job$ledger, "start", min(job$most %||% 0, flow_room(trace)))
    told <- trace[["on_spend"]]
    trace[["on_spend"]] <- function(usd) {
      flow_note(job$ledger, "spent", usd - start)
      if (is.function(told)) told(usd)
    }
    on.exit({
      trace[["on_spend"]] <- told
      flow_note(job$ledger, "end", (trace$spent_usd %||% 0) - start)
    })
  }
  # Said of the error a step's own code raised, whose call would else be the
  # one below. What stops a run (a limit, a wait for a person) names itself.
  withCallingHandlers(job$fn(job$x, ctx), error = function(e) {
    where <- sprintf("Flow '%s', step '%s'", job$flow %||% "?", job$name)
    if (!inherits(e, "gr_error")) stop(flow_step_error(e, where))
  })
}

#' The error `e` of a person's code in a flow, with `where` in its message, and
#' the classes and fields it had. The call that ran the code says nothing to a
#' person, so an error that names it is given none.
#' @noRd
flow_step_error <- function(e, where) {
  said <- as_chr1(e[["message"]], "")
  e[["message"]] <- if (nzchar(said)) paste0(where, ": ", said) else paste(where, "failed with an empty message.")
  ours <- list(quote(job$fn(job$x, ctx)), quote(fn(input, skill_ctx(if (is.list(ctx)) ctx else list(), skill))),
               quote(when(x)))
  if (any(vapply(ours, identical, NA, e[["call"]]))) e["call"] <- list(NULL)
  e
}

#' Run steps at the same time, each in a process of its own and with an equal
#' share of what the run has left (see gr_lapply()). An error comes back as a
#' value, so that what the steps beside it returned is not lost.
#' @noRd
flow_together <- function(jobs, base, workers) {
  one <- flow_worker(base)
  done <- gr_lapply(unname(jobs), one, parallel = TRUE, workers = min(workers, length(jobs)),
                    label = "step", trace = base[["trace"]], client = base[["client"]],
                    uses = lapply(jobs, `[[`, "fn"))
  stats::setNames(done, names(jobs))
}

#' The function a worker runs for one step. Made here, so that it carries the
#' context alone. What in a context is tied to the run's trace is made again
#' for the trace the step is given.
#'
#' What the step returned is saved here, as soon as it ends: a worker process
#' that dies beside it takes the whole batch with it, and what this one was paid
#' for would be lost. Its print goes back with it, made once (see flow_saved()).
#' @noRd
flow_worker <- function(base) {
  bench <- is.function(base[["note"]]) && is.function(base[["judge"]])
  tied <- c("trace", "governor", "left", "add_trace", if (bench) {
    c("call", "call_json", "judge", "note")
  })
  base <- base[setdiff(names(base), tied)]
  me <- Sys.getpid()
  function(job, trace) {
    ctx <- base
    if (bench) {
      arm <- list(name = base[["arm"]], params = base[["params"]])
      ctx <- c(ctx, bench_ctx(base[["client"]], trace, base[["run"]], base[["item_id"]], arm)[
        c("call", "call_json", "judge", "note")])
    }
    ctx[["trace"]] <- trace
    ctx[["governor"]] <- trace[["governor"]]
    ctx[c("left", "add_trace")] <- trace_shares(trace)
    run <- function() tryCatch({
      value <- flow_do(job, ctx)
      list(value = value, print = tryCatch(flow_keep_early(job, value, trace), error = function(e) NULL))
    }, error = function(e) list(error = e))
    if (identical(Sys.getpid(), me)) return(run())
    # Left to end the worker, an interrupt would come back as the error of a
    # worker that died, without what the step had spent.
    tryCatch(run(), interrupt = function(e) list(interrupted = TRUE))
  }
}

#' What a step's `when` says about its input, held to TRUE or FALSE.
#' @noRd
flow_when <- function(when, x, n, name) {
  yes <- withCallingHandlers(when(x), error = function(e) {
    if (!inherits(e, "gr_error")) stop(flow_step_error(e, sprintf("Flow '%s', `when` of step '%s'", name, n)))
  })
  if (!is.logical(yes) || length(yes) != 1L || is.na(yes)) {
    gr_abort(sprintf("Flow '%s': `when` of step '%s' must return TRUE or FALSE.", name, n),
             class = "hr_bad_flow")
  }
  yes
}
