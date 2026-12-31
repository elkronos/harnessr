# agent-flow-design.R: a model that designs a workflow, when a person asks.
#
# The model makes one request. It returns the design as data: which of the
# person's parts to use, in what order, with which branches, loops and teams.
# ag_design_flow() holds it to the person's limits and builds an ordinary flow,
# so a design passes the same checks as a flow made by hand. One that cannot be
# used is refused whole, and the person's own flow or one agent does the task.

#' The characters a design may use for one job, and its file names at most.
#' @noRd
.ag_design_max_chars <- 4000L

#' The conditions every design may use, with what the model is told of each.
#' @noRd
.ag_design_conditions <- list(
  passed = list(fn = function(x) ag_design_passed(x),
                about = "the result passed its tests"),
  not_passed = list(fn = function(x) !ag_design_passed(x),
                    about = "the result did not pass its tests, or has none"),
  approved = list(fn = function(x) ag_design_approved(x),
                  about = "the text ends with a line that says only APPROVED"),
  not_approved = list(fn = function(x) !ag_design_approved(x),
                      about = "the text does not end with that line"))

#' Let a model design a workflow
#'
#' `ag_flow_design()` asks a model to put a workflow together for a task, from
#' parts you give. It may choose the parts, their order, the branches, the loops,
#' the teams and what each agent is asked to do. You see the design first. Nothing
#' runs until you run its flow, unless you set `approve = FALSE`.
#'
#' `ag_flow_design_step()` makes a step that designs a workflow for each item and
#' runs it at once, for a benchmark or a larger flow. No one sees those designs
#' first.
#'
#' @section What a model may decide:
#' The model reads the task and the names and descriptions of the parts, and
#' answers with data, never with code. It can add a job to an agent's own. It
#' cannot change an agent's tools, model, settings or limits, name a part you did
#' not give, or go above the limits below.
#'
#' The design becomes a flow through [hr_flow()], [hr_node()] and [ag_team()], so
#' it passes their checks too. A design that breaks one is refused whole, not cut
#' down. `fallback` then does the task, and `note` says why.
#'
#' The request counts toward `max_usd`, and the flow gets what it left. Each agent
#' keeps its own limits as well.
#'
#' @section Conditions:
#' A step can depend on a condition with a name, and so can the end of a loop.
#' Every design may use `passed` and `not_passed`, which look at an agent's tests,
#' and `approved` and `not_approved`, which look for a last line `APPROVED`. Give
#' others in `conditions`. A condition is given what the step before returned. When a
#' step follows several, that is the last one in its `after` that ran.
#'
#' @section Loops:
#' A design can have an agent's work checked and done again `until` a condition
#' holds. Another agent may check it, or the condition looks at the work itself.
#' Each time, the agent gets what it had at first, its own last version and what the
#' check said, and a coding agent goes on from its own patch. The steps after it get
#' the last version. At `max_times` the work goes on as it is. For a loop of any other
#' form, build the flow yourself with [hr_node()].
#'
#' @section Using a design again:
#' `design` in the result is a plain list, and `save_to` writes it as JSON. Change
#' it, then give the list or the file as `design =`. No model is asked then, and
#' the design is checked again. An agent that can write to that file can change
#' the workflow, so keep the file from agents.
#'
#' @param task What to do: one string, or an [ag_task()] when a part is a coding
#'   agent.
#' @param parts A named list of steps, from [ag_step()] or [hr_step()]. A design
#'   may use a part more than once.
#' @param about What the parts do, a character vector named by part. An agent is
#'   described by its job when you say nothing. Every other step needs a line here.
#' @param shapes The team shapes a design may use: any of `"subagents"`, `"peers"`
#'   and `"network"` (see [ag_team()]). None unless you give it.
#' @param conditions A named list of functions of a step's input that return
#'   `TRUE` or `FALSE`, named so that a model understands them.
#' @param max_agents The most agents in a design. Members of teams and agents that
#'   check count too.
#' @param max_steps The most steps in a design.
#' @param max_times The most times a step may be done again.
#' @param max_rounds The most rounds of a team.
#' @param max_usd The most the request and the flow may spend together, in US
#'   dollars.
#' @param fallback What does the task when there is no design to use: a flow or
#'   another [hr_arm()], or a step. `NULL` uses the first agent in `parts`.
#' @param approve `TRUE` returns the flow without running it. `FALSE` runs it at
#'   once.
#' @param model The model that designs, or `NULL` for the client's own.
#' @param client The client that is asked, and that runs the agents without one of
#'   their own.
#' @param design A design to use in place of asking a model: a list, or a JSON
#'   file.
#' @param save_to A file to write the design to, or `NULL`.
#' @param name The name of the flow or the step.
#' @param x An `ag_flow_design`.
#' @param ... Passed to `ag_flow_design_step()` by name: `about`, `shapes`,
#'   `conditions`, the limits, `fallback` and `model`, as above. Ignored by the
#'   print method.
#' @return `ag_flow_design()` returns an object of class `ag_flow_design`: `flow`,
#'   an [hr_arm()] to run on `task`; `design`, or `NULL` when it was not used;
#'   `used`, `"design"` or `"fallback"`; `why`, the model's reason; `note`, why no
#'   design was used; `spent_usd`, what the request cost; `trace`; and `result`,
#'   what the flow returned with `approve = FALSE`.
#'
#'   `ag_flow_design_step()` returns a step that returns what the designed flow
#'   does.
#' @seealso [ag_team()], [ag_step()], [hr_flow()], `vignette("compose")`
#' @family agent
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) {
#'   if (!grepl("You design a workflow", m[[1]]$content)) return("45.2 million")
#'   '{"why": "One look, then an answer.", "result": ["answer"], "steps": [
#'     {"name": "look", "part": "reader", "job": "Find the revenue.", "after": [],
#'      "only_if": "", "check_part": "", "check_job": "", "until": "", "max_times": 0},
#'     {"name": "answer", "part": "writer", "job": "Answer in one line.", "after": ["look"],
#'      "only_if": "", "check_part": "", "check_job": "", "until": "", "max_times": 0}]}'
#' })
#' x <- ag_flow_design("What was the revenue in 2024?",
#'                     parts = list(reader = ag_step("reader", "Look things up."),
#'                                  writer = ag_step("writer", "Write clearly.")),
#'                     max_usd = 1, client = cl)
#' x
#' x$flow$run(x$task, list(client = cl, trace = hr_trace()))
ag_flow_design <- function(task, parts, about = NULL, shapes = character(0), conditions = list(),
                           max_agents = 4L, max_steps = 10L, max_times = 3L, max_rounds = 3L,
                           max_usd, fallback = NULL, approve = TRUE, model = NULL, client = NULL,
                           design = NULL, save_to = NULL, name = "designed") {
  ag_plain_args()
  if (!ag_is_string(task) && !inherits(task, "ag_task")) {
    ag_abort("`task` must be one non-empty string or come from ag_task().", "gr_bad_setting")
  }
  if (!isTRUE(approve) && !isFALSE(approve)) ag_abort("`approve` must be TRUE or FALSE.", "gr_bad_setting")
  if (!is.null(save_to) && !ag_is_string(save_to)) {
    ag_abort("`save_to` must be NULL or one file.", "gr_bad_setting")
  }
  if (!is.null(client) && !inherits(client, "gr_client")) {
    ag_abort("`client` must be NULL or come from hr_client().", "gr_bad_setting")
  }
  if (is.null(client) && (is.null(design) || !approve)) {
    ag_abort("Give `client`: the model that designs is asked through it.", "gr_bad_setting")
  }
  set <- ag_design_settings(parts, about, shapes, conditions, max_agents, max_steps, max_times,
                            max_rounds, if (missing(max_usd)) NULL else max_usd, fallback, model, name)
  # The session's reserve is held out of the session's limit, not out of this one.
  gov <- hr_governor(max_cost_usd = set$max_usd, reserve_usd = 0)
  attr(gov, "set_by") <- c(max_cost_usd = "`max_usd` of ag_flow_design()")
  trace <- hr_trace(governor = gov, purpose = "workflow design")
  got <- if (is.null(design)) ag_design_ask(set, task, client, trace) else ag_design_given(design, set)
  spent <- trace$spent_usd %ag||% 0
  # One a person gave is theirs to correct. It is not replaced by something else.
  if (!is.null(design) && !is.null(got$problem)) {
    ag_abort(paste0("The design cannot be used: ", got$problem, "."), "ag_bad_design")
  }
  flow <- ag_design_limit(got$flow(max(set$max_usd - spent, 0)), "`max_usd` of ag_flow_design()")
  if (!is.null(save_to) && !is.null(got$design)) {
    con <- file(save_to, "wb")
    writeBin(charToRaw(enc2utf8(paste0(ag_design_json(got$design), "\n"))), con)
    close(con)
  }
  out <- structure(list(task = task, flow = flow, design = got$design,
                        used = if (is.null(got$problem)) "design" else "fallback",
                        why = got$why, note = got$problem, spent_usd = spent, trace = trace,
                        result = NULL), class = "ag_flow_design")
  if (!approve) out["result"] <- list(flow$run(task, list(client = client, trace = trace)))
  out
}

#' @rdname ag_flow_design
#' @export
ag_flow_design_step <- function(parts, max_usd, ..., client = NULL, name = "designed") {
  ag_plain_args()
  args <- ag_plain_values(list(...))
  known <- c("about", "shapes", "conditions", "max_agents", "max_steps", "max_times", "max_rounds",
             "fallback", "model")
  if (length(args) && (is.null(names(args)) || length(setdiff(names(args), known)) ||
                       anyDuplicated(names(args)))) {
    ag_abort(sprintf("ag_flow_design_step() takes these by name, each once: %s.", paste(known, collapse = ", ")),
             "gr_bad_setting")
  }
  if (!is.null(client) && !inherits(client, "gr_client")) {
    ag_abort("`client` must be NULL or come from hr_client().", "gr_bad_setting")
  }
  whole <- list(about = NULL, shapes = character(0), conditions = list(), max_agents = 4L, max_steps = 10L,
                max_times = 3L, max_rounds = 3L, fallback = NULL, model = NULL)
  whole[names(args)] <- args
  set <- do.call(ag_design_settings, c(list(parts = parts, name = name), whole,
                                       list(max_usd = if (missing(max_usd)) NULL else max_usd)))
  own <- ag_own(list(set = set, client = client))
  step <- hr_step(name, build = function(p) {
    function(input, ctx) ag_design_run(own$set, p, own$client, input, ctx)
  }, params = c(list(max_usd = set$max_usd), list(fixed = ag_design_key(set, client))),
  schema = hr_schema(hr_param("max_usd", "number", required = TRUE, min = 0,
                              help = "The most the request and the flow may spend.")))
  class(step) <- c("ag_flow_design_step", "hr_step_agent", class(step))
  step
}

#' @rdname ag_flow_design
#' @export
print.ag_flow_design <- function(x, ...) {
  usd <- ag_usd_text(round(x$spent_usd, 4))
  if (x$used == "fallback") {
    cat(sprintf("<ag_flow_design> no design was used, for %s US dollars: %s\n", usd, x$note))
    cat("  $flow is the fallback.\n")
    return(invisible(x))
  }
  cat(sprintf("<ag_flow_design> %d step(s), for %s US dollars\n", length(x$design$steps), usd))
  if (nzchar(x$why %ag||% "")) cat("  why: ", x$why, "\n", sep = "")
  for (s in x$design$steps) cat(ag_design_line(s), sep = "\n")
  cat("  The result is that of ", paste(x$design$result, collapse = ", or else of "), ".\n", sep = "")
  if (is.null(x$result)) cat("  Nothing has run. To run it: x$flow$run(x$task, list(client = , trace = hr_trace()))\n")
  invisible(x)
}

#' One step of a design in words, with the job it adds.
#' @noRd
ag_design_line <- function(s) {
  who <- function(m) sprintf("      %s (%s): %s", m$name, m$part, m$job)
  c(sprintf("  %s (%s)%s%s%s", s$name, if (nzchar(s$shape)) paste("a team,", s$shape) else s$part,
            if (length(s$after)) paste0(", after ", paste(s$after, collapse = ", ")) else ", takes the task",
            if (nzchar(s$only_if)) paste0(", if ", s$only_if) else "",
            if (nzchar(s$until)) sprintf(", done again until %s, at most %d time(s)", s$until, s$max_times) else ""),
    if (nzchar(s$job)) paste0("      ", s$job),
    if (nzchar(s$check_part)) sprintf("      checked by %s: %s", s$check_part, s$check_job),
    if (nzchar(s$shape)) c(vapply(s$members, who, ""),
                           sprintf("      at most %d round(s)%s", s$rounds, if (length(s$links)) {
                             paste0("; ", paste(vapply(s$links, function(l) paste(l$from, "to", l$to), ""),
                                                collapse = ", "))
                           } else "")))
}

#' What a person gave, checked before anything is spent.
#' @noRd
ag_design_settings <- function(parts, about, shapes, conditions, max_agents, max_steps, max_times,
                               max_rounds, max_usd, fallback, model, name) {
  bad <- function(...) ag_abort(sprintf(...), "gr_bad_setting")
  named <- function(x) length(x) && !is.null(names(x)) && !anyDuplicated(names(x)) &&
    all(grepl("^[A-Za-z][A-Za-z0-9_-]*$", names(x)))
  if (!ag_is_string(name)) bad("`name` must be one non-empty string.")
  if (!is.list(parts) || inherits(parts, "hr_step") || !named(parts) ||
      !all(vapply(parts, inherits, NA, "hr_step"))) {
    bad(paste("`parts` must be a list of steps from ag_step() or hr_step(), each with a name of its own:",
              "letters, digits, \"-\" and \"_\", starting with a letter."))
  }
  if (!is.null(about) && (!is.character(about) || anyNA(about) || !named(about) ||
                          length(setdiff(names(about), names(parts))))) {
    bad("`about` must be a character vector, with the names of parts.")
  }
  if (any(vapply(parts, inherits, NA, "ag_flow_design_step"))) {
    bad("A step from ag_flow_design_step() cannot be a part: a design does not design another.")
  }
  agent <- vapply(parts, inherits, NA, "ag_step")
  # How many agents a use of each part is.
  size <- vapply(parts, function(s) {
    if (inherits(s, "ag_team")) length(attr(s, "params", exact = TRUE)$agents) else as.integer(inherits(s, "ag_step"))
  }, 0L)
  says <- lapply(stats::setNames(nm = names(parts)), function(n) {
    line <- if (n %in% names(about)) about[[n]] else
      if (agent[[n]]) attr(parts[[n]], "resolved", exact = TRUE)$job
    if (!ag_is_string(line)) bad("Say what part '%s' does, in `about`: a model reads it to choose.", n)
    line
  })
  if (length(shapes) && (!is.character(shapes) || !all(shapes %in% c("subagents", "peers", "network")))) {
    bad("`shapes` may hold \"subagents\", \"peers\" and \"network\".")
  }
  if (length(conditions) && (!is.list(conditions) || !named(conditions) ||
                             !all(vapply(conditions, is.function, NA)))) {
    bad("`conditions` must be a list of functions, each with a name of its own.")
  }
  if (length(hit <- intersect(names(conditions), names(.ag_design_conditions)))) {
    bad("Every design has a condition '%s' already. Give yours another name.", hit[1L])
  }
  limit <- function(x, what, most) {
    if (!is.numeric(x) || length(x) != 1L || !x %in% seq_len(most)) {
      bad("`%s` must be a whole number from 1 to %d.", what, most)
    }
    as.integer(x)
  }
  if (!is.numeric(max_usd) || length(max_usd) != 1L || !is.finite(max_usd) || max_usd <= 0) {
    bad("Give `max_usd`, one number above 0: the most the request and the flow may spend.")
  }
  if (is.null(fallback)) {
    if (!any(agent)) bad("Give `fallback`: there is no agent in `parts` to do the task without a design.")
    fallback <- parts[[which(agent)[1L]]]
  } else if (!inherits(fallback, "hr_step") && !inherits(fallback, "hr_arm")) {
    bad("`fallback` must be NULL, a flow or another arm, or a step.")
  }
  if (!is.null(model) && !ag_is_string(model)) bad("`model` must be NULL or one model name.")
  list(parts = parts, about = says, agent = agent, size = size, shapes = unique(as.character(shapes)),
       conditions = conditions, max_agents = limit(max_agents, "max_agents", 32L),
       max_steps = limit(max_steps, "max_steps", 50L), max_times = limit(max_times, "max_times", 50L),
       max_rounds = limit(max_rounds, "max_rounds", 50L), max_usd = max_usd, fallback = fallback,
       model = model, name = name)
}

#' What a design step's identity covers.
#' @noRd
ag_design_key <- function(set, client) {
  same <- function(s) {
    if (inherits(s, "hr_arm")) return(list(s$name, s$hash, attr(s, "hr_config", exact = TRUE), s$version))
    list(attr(s, "version", exact = TRUE), attr(s, "params", exact = TRUE), attr(s, "fingerprint", exact = TRUE))
  }
  # As a step's own function, so what a condition closes over counts too.
  as_step <- function(fn) attr(hr_step("condition", function(input, ctx) fn(input)), "fingerprint", exact = TRUE)
  c(set[c("about", "shapes", "max_agents", "max_steps", "max_times", "max_rounds", "model")],
    list(parts = lapply(set$parts, same), fallback = same(set$fallback), conditions = lapply(set$conditions, as_step),
         rules = .ag_design_rules, max_chars = .ag_design_max_chars,
         client = ag_client_key(client)))
}

#' What the model that designs is told.
#' @noRd
.ag_design_rules <- paste(
  "You design a workflow for one task, from the parts you are given. You do not do the task.",
  "Use the smallest workflow that will do. One step is often best: each step more costs money",
  "and can lose something.",
  "Each step has a short name of its own (letters, digits, \"-\" and \"_\", starting with a letter),",
  "the name of a part, and `after`, the names of the steps before it. A step with an empty `after`",
  "gets the task. Any other step gets only what the steps in `after` returned, not the task and not",
  "what came earlier, though a coding agent always has the task. So write in `job` what the agent",
  "must do and all it needs to know. Leave `job` empty for a part that is not an agent.",
  "`only_if` is empty or the name of a condition on what the step gets. The step is skipped when the",
  "condition does not hold, and so is what only follows it. When a step follows several, the condition",
  "looks at the last one in `after`, so put the step that judges last.",
  "An agent's work can be done again until it is good. Name a condition in `until`, and in `max_times`",
  "how often it may be done again. Name an agent that checks it in `check_part`, with its job in",
  "`check_job`: the condition then looks at what that agent says. It sees the work and not the task, so",
  "say what to check, and to end with a line that says only APPROVED when nothing is left to fix. With",
  "an empty `check_part` the condition looks at the work itself. The agent gets its last version and what",
  "was said of it, and the steps after it get the last version. For work done once, leave `until`,",
  "`check_part` and `check_job` empty and `max_times` 0.",
  "`result` names the steps whose output is the answer, best first. The first of them that ran is used.",
  "At least one must run whatever the conditions say, so name an earlier step last when others can be skipped.",
  "In `why`, give the reason for the design in one sentence.")

#' @noRd
.ag_design_team_rules <- paste(
  "A step can be a team in place of a part. Leave `part` empty, give `shape`, and list in `members` two",
  "agents or more, each with a name, a part and a job. In \"subagents\" the first member leads: it gives",
  "the others jobs and answers, and is not a coding agent. In \"peers\" everyone writes to everyone. In",
  "\"network\" members write only along `links`. `rounds` is the most times each works. For a step that",
  "is not a team, leave `shape` empty, `members` and `links` empty, and `rounds` 0.")

#' The form a design has to have.
#' @noRd
ag_design_schema <- function(set) {
  str <- list(type = "string")
  texts <- list(type = "array", items = str)
  obj <- function(...) {
    p <- list(...)
    list(type = "object", additionalProperties = FALSE, required = as.list(names(p)), properties = p)
  }
  one_of <- function(x) list(type = "string", enum = as.list(x))
  step <- list(name = str, part = one_of(c(names(set$parts), if (length(set$shapes)) "")), job = str,
               after = texts, only_if = one_of(c("", names(.ag_design_conditions), names(set$conditions))),
               check_part = one_of(c("", names(set$parts)[set$agent])), check_job = str,
               until = one_of(c("", names(.ag_design_conditions), names(set$conditions))),
               max_times = list(type = "integer"))
  if (length(set$shapes)) {
    member <- obj(name = str, part = one_of(names(set$parts)[set$agent]), job = str)
    step <- c(step, list(shape = one_of(c("", set$shapes)), members = list(type = "array", items = member),
                         links = list(type = "array", items = obj(from = str, to = str)),
                         rounds = list(type = "integer")))
  }
  obj(why = str, steps = list(type = "array", items = do.call(obj, step)), result = texts)
}

#' The task, the parts and the limits, as the model reads them.
#' @noRd
ag_design_text <- function(set, task, before = NULL) {
  line <- function(n) {
    set_ <- attr(set$parts[[n]], "ag_agent", exact = TRUE)
    kind <- if (set$size[[n]] > 1L) sprintf("a team of %d agents", set$size[[n]]) else
      if (!set$agent[[n]]) "a step of code" else
      switch(as.character(set_$kind), coding = "a coding agent", tools = "an agent with tools to look things up",
             "an agent that answers")
    if (identical(set_$start, "patch")) kind <- paste0(kind, " that goes on from the patch of the one before it")
    sprintf("- %s: %s. %s", n, kind, gsub("\\s+", " ", substr(set$about[[n]], 1L, 1000L)))
  }
  conds <- vapply(.ag_design_conditions, `[[`, "", "about")
  limits <- sprintf(paste("At most %d agents, with members of teams and agents that check, %d steps, and",
                          "%d for `max_times`. All of it may spend %s US dollars."), set$max_agents, set$max_steps,
                    set$max_times, ag_usd_text(set$max_usd))
  if (length(set$shapes)) limits <- paste(limits, sprintf("Teams: %s, with at most %d rounds.",
                                                          paste(set$shapes, collapse = ", "), set$max_rounds))
  paste0("# The task\n", ag_design_task_text(task),
         if (!is.null(before)) paste0("\n\n# What the step before the workflow gave\n", ag_design_task_text(before),
                                        "\n\nHere a step with an empty `after` gets this text and not the task, though ",
                                        "a coding agent always has the task. Write in its `job` what it needs of the task."),
         "\n\n# The parts\n",
         paste(vapply(names(set$parts), line, ""), collapse = "\n"), "\n\n# The conditions\n",
         paste0("- ", c(names(conds), names(set$conditions)), c(paste0(": ", conds), rep("", length(set$conditions))),
                collapse = "\n"),
         "\n\n# The limits\n", limits)
}

#' @noRd
ag_design_task_text <- function(task) {
  text <- if (inherits(task, "ag_task")) task$prompt else ag_step_input(task, 50000L)
  ag_valid_text(paste(text, collapse = "\n"))
}

#' Ask for a design. A list of `flow`, a function of the money left that returns
#' the flow to run, `design` and `why`; and `problem` when there is none to use.
#' @noRd
ag_design_ask <- function(set, task, client, trace, before = NULL) {
  model <- set$model %ag||% ag_client_model(client)
  ag_arm_priced(list(client = client, model = model), list(values = list(budget.max_usd = set$max_usd)),
                "workflow designer")
  # And of every agent, before the request is paid for.
  asked <- c(set$parts, if (!inherits(set$fallback, "hr_arm")) list(fallback = set$fallback))
  for (n in names(asked)) ag_design_priced(asked[[n]], client, set$max_usd, n)
  rules <- if (length(set$shapes)) paste(.ag_design_rules, .ag_design_team_rules) else .ag_design_rules
  res <- hr_call(client, list(list(role = "system", content = rules),
                              list(role = "user", content = ag_design_text(set, task, before))),
                 model = set$model, schema = ag_design_schema(set), schema_name = "workflow_design",
                 max_output = 8000L, trace = trace, label = "design")
  if (isTRUE(res$refused) && identical(res$refusal$limit, "stopped")) {
    ag_step_fail(set$name, "it was asked to stop", "ag_step_stopped")
  }
  got <- if (!isTRUE(res$ok)) list(problem = paste("the request failed:", res$error %ag||% "no reason given")) else {
    v <- ag_parse_reply(res$text)
    if (is.list(v)) ag_design_read(v, set) else list(problem = "the reply was not the JSON asked for")
  }
  ag_design_or_fallback(got, set)
}

#' Refuse an agent whose model has no price: a design decides how often it is asked.
#' @noRd
ag_design_priced <- function(step, client, max_usd, name) {
  if (inherits(step, "ag_team")) {
    for (a in attr(step, "ag_team", exact = TRUE)$agents()) ag_design_priced(a, client, max_usd, name)
  }
  if (!inherits(step, "ag_step")) return(invisible())
  about <- attr(step, "ag_agent", exact = TRUE)
  client <- about$client() %ag||% client
  model <- ag_step_model(attr(step, "resolved", exact = TRUE)$model, about$config, client)
  if (!is.null(client)) {
    ag_arm_priced(list(client = client, model = model), list(values = list(budget.max_usd = max_usd)),
                  paste("part", name))
  }
}

#' A design a person gave: a list, or a file that holds one.
#' @noRd
ag_design_given <- function(design, set) {
  if (ag_is_string(design)) {
    if (!file.exists(design)) ag_abort(sprintf("There is no file '%s'.", design), "gr_bad_setting")
    design <- ag_parse_reply(paste(readLines(design, warn = FALSE, encoding = "UTF-8"), collapse = "\n"))
  }
  if (!is.list(design)) ag_abort("`design` must be a list or a JSON file with a design.", "gr_bad_setting")
  ag_design_or_fallback(ag_design_read(design, set), set)
}

#' @noRd
ag_design_or_fallback <- function(got, set) {
  if (is.null(got$problem)) return(got)
  got["design"] <- list(NULL)
  got$flow <- function(usd) {
    step <- set$fallback
    if (inherits(step, "hr_arm")) {
      arm <- step
      step <- hr_step("fallback", build = function(p) function(input, ctx) arm$run(input, ctx),
                      params = list(arm = list(arm$name, arm$hash, attr(arm, "hr_config", exact = TRUE))))
    }
    hr_flow(fallback = step, name = set$name, max_usd = max(usd, 1e-9))
  }
  got
}

#' A design from a model or a person, checked and in one form: `design`, `why`
#' and `flow`, or `problem`.
#' @noRd
ag_design_read <- function(v, set) {
  why <- if (ag_is_string(v$why) && !length(hr_secrets_found(v$why))) v$why else ""
  tryCatch({
    design <- ag_design_check(v, set)
    design$why <- why
    # Built once here, so a design that hr_flow() or ag_team() refuses is refused now.
    ag_design_flow(design, set, set$max_usd)
    list(design = design, why = why, flow = function(usd) ag_design_flow(design, set, max(usd, 1e-9)))
  }, ag_bad_design = function(e) list(problem = conditionMessage(e), why = why),
  gr_error = function(e) list(problem = sub("[.]$", "", conditionMessage(e)), why = why))
}

#' Every field of a design held to its type, to the names a person gave and to
#' the limits.
#' @noRd
ag_design_check <- function(v, set) {
  no <- function(...) ag_abort(sprintf(...), "ag_bad_design")
  text <- function(x, what) {
    if (is.null(x)) return("")
    if (!is.character(x) || length(x) != 1L || is.na(x)) no("%s is not a text", what)
    trimws(x)
  }
  texts <- function(x, what) {
    x <- as.list(x)
    if (!all(vapply(x, ag_is_string, NA))) no("%s is not a list of names", what)
    unlist(x) %ag||% character(0)
  }
  count <- function(x, what, most) {
    if (!is.numeric(x) || length(x) != 1L || !x %in% seq_len(most)) {
      no("%s is not a whole number from 1 to %d", what, most)
    }
    as.integer(x)
  }
  fields <- function(x, allowed, what) {
    if (!is.list(x) || (length(x) && is.null(names(x)))) no("%s is not an object", what)
    if (length(odd <- setdiff(names(x), allowed))) no("%s has a field '%s'", what, substr(odd[1L], 1L, 40L))
    if (anyDuplicated(names(x))) no("%s has a field twice", what)
  }
  a_name <- function(x, what) {
    x <- text(x, paste("the name of", what))
    if (!grepl("^[A-Za-z][A-Za-z0-9_-]{0,39}$", x) || length(hr_secrets_found(x))) no("%s has a name that cannot be used", what)
    x
  }
  agents <- 0L
  a_part <- function(x, job, what, member = FALSE) {
    x <- text(x, paste("the part of", what))
    if (!x %in% names(set$parts)) no("%s uses a part '%s', which is not one of them", what, substr(x, 1L, 40L))
    job <- text(job, paste("the job of", what))
    agents <<- agents + set$size[[x]]
    if (!set$agent[[x]]) {
      if (member) no("%s is not an agent", what)
      if (nzchar(job)) no("%s has a job, and part '%s' is not an agent", what, x)
    }
    if (nzchar(job)) {
      why <- ag_arm_text_problem(job, .ag_design_max_chars)
      # A person approves what the print shows. Line breaks and tabs are plain to see.
      if (is.null(why) && ag_note_unseen(gsub("[\r\n\t]", " ", ag_valid_text(job)))) {
        why <- "it holds characters that do not show"
      }
      if (!is.null(why)) no("the job of %s cannot be used: %s", what, why)
    }
    list(part = x, job = job)
  }
  fields(v, c("version", "why", "steps", "result"), "the design")
  if (!is.list(v$steps) || !length(v$steps) || !is.null(names(v$steps))) no("it has no list of steps")
  if (length(v$steps) > set$max_steps) no("it has %d steps, above the %d allowed", length(v$steps), set$max_steps)
  steps <- lapply(seq_along(v$steps), function(i) {
    s <- v$steps[[i]]
    fields(s, c("name", "part", "job", "after", "only_if", "check_part", "check_job", "until", "max_times",
                "shape", "members", "links", "rounds"), sprintf("step %d", i))
    name <- a_name(s$name, sprintf("step %d", i))
    if (name %in% names(formals(hr_flow)) || grepl("-(check|again|done)$", name)) {
      no("a step is named '%s', which the flow uses itself", name)
    }
    what <- sprintf("step '%s'", name)
    out <- list(name = name, part = "", job = "", after = texts(s$after, paste("`after` of", what)),
                only_if = text(s$only_if, paste("`only_if` of", what)),
                check_part = text(s$check_part, paste("`check_part` of", what)), check_job = "",
                until = text(s$until, paste("`until` of", what)), max_times = 0L, shape = text(s$shape, "`shape`"),
                members = list(), links = list(), rounds = 0L)
    for (cond in c(out$only_if, out$until)) {
      if (nzchar(cond) && !cond %in% c(names(.ag_design_conditions), names(set$conditions))) {
        no("%s has a condition '%s', which is not one of them", what, substr(cond, 1L, 40L))
      }
    }
    if (nzchar(out$until)) {
      out$max_times <- count(s$max_times, paste("`max_times` of", what), set$max_times)
    } else if (nzchar(out$check_part)) no("%s is checked and has no `until`", what)
    if (!nzchar(out$shape)) {
      if (length(s$members)) no("%s has members and no shape", what)
      out[c("part", "job")] <- a_part(s$part, s$job, what)
      if (nzchar(out$until) && !set$agent[[out$part]]) no("%s is done again, and is not an agent", what)
      if (nzchar(out$check_part)) {
        who <- paste("the check of", what)
        out[c("check_part", "check_job")] <- a_part(s$check_part, s$check_job, who, member = TRUE)
      } else if (nzchar(text(s$check_job, what))) no("%s has a `check_job` and no `check_part`", what)
      return(out)
    }
    if (nzchar(out$until)) no("%s is a team, which is not done again", what)
    if (!out$shape %in% set$shapes) no("%s has a shape '%s', which is not allowed", what, substr(out$shape, 1L, 40L))
    if (nzchar(text(s$part, what)) || nzchar(text(s$job, what))) no("%s is a team, and has a part or a job", what)
    out$rounds <- count(s$rounds, paste("`rounds` of", what), set$max_rounds)
    if (!is.list(s$members) || length(s$members) < 2L) no("%s is a team of fewer than two", what)
    out$members <- lapply(s$members, function(m) {
      fields(m, c("name", "part", "job"), paste("a member of", what))
      n <- a_name(m$name, paste("a member of", what))
      if (n %in% names(formals(ag_team))) no("a member of %s is named '%s', which a team uses itself", what, n)
      c(list(name = n), a_part(m$part, m$job, sprintf("member '%s'", n), member = TRUE))
    })
    # ag_team() takes the one named so as the lead, wherever it stands.
    if (out$shape == "subagents" && "lead" %in% vapply(out$members[-1L], `[[`, "", "name")) {
      no("the lead of %s is not its first member", what)
    }
    if (length(s$links) && out$shape != "network") no("%s has links, which are for a network", what)
    out$links <- lapply(as.list(s$links), function(l) {
      fields(l, c("from", "to"), paste("a link of", what))
      list(from = text(l$from, "a link"), to = text(l$to, "a link"))
    })
    out
  })
  if (agents > set$max_agents) no("it uses %d agents, above the %d allowed", agents, set$max_agents)
  nms <- vapply(steps, `[[`, "", "name")
  if (length(twice <- nms[duplicated(tolower(nms))])) no("two steps are named '%s'", twice[1L])
  if ("result" %in% tolower(nms)) no("a step is named 'result', which the flow uses itself")
  result <- unique(texts(v$result, "`result`"))
  if (!length(result)) no("`result` names no step")
  if (length(gone <- setdiff(result, nms))) no("`result` names '%s', which is not a step", substr(gone[1L], 1L, 40L))
  # What all of them need to hold can also fail to: then none of them runs.
  # Branches of one choice share nothing, so they are let through.
  if (length(Reduce(intersect, ag_design_gates(steps, nms)[result]))) {
    if (length(result) == 1L) no("`result` names only '%s', which can be skipped: name a step to use then", result)
    no("`result` names only steps that are skipped together (%s): name a step to use then",
       paste0("'", result, "'", collapse = ", "))
  }
  list(version = 1L, why = "", steps = steps, result = result)
}

#' By step, the conditions that must hold for it to run, each with the step it is
#' asked of: its own, and those that everything it follows needs.
#' @noRd
ag_design_gates <- function(steps, nms) {
  names(steps) <- nms
  gates <- stats::setNames(rep(list(character(0)), length(nms)), nms)
  # Whether it may be skipped at all, by any condition before it.
  loose <- vapply(steps, function(s) nzchar(s$only_if), NA)
  repeat {
    was <- list(gates, loose)
    for (n in nms) {
      after <- unique(steps[[n]]$after)
      loose[[n]] <- loose[[n]] || any(loose[intersect(after, nms)])
      need <- if (length(after)) Reduce(intersect, lapply(after, function(a) gates[[a]]))
      # The last of several is asked, or the last that ran when that one may not have.
      asked <- if (length(after) && !isTRUE(loose[after[length(after)]])) after[length(after)] else after
      own <- if (nzchar(steps[[n]]$only_if)) paste(c(steps[[n]]$only_if, asked), collapse = " ")
      gates[[n]] <- union(own, need) %ag||% character(0)
    }
    if (identical(was, list(gates, loose))) return(gates)
  }
}

#' The flow of a checked design, held to `usd`.
#' @noRd
ag_design_flow <- function(design, set, usd) {
  conditions <- c(lapply(.ag_design_conditions, `[[`, "fn"), set$conditions)
  build <- function(p, name) {
    step <- set$parts[[p$part]]
    if (nzchar(p$job)) {
      own <- attr(step, "resolved", exact = TRUE)$job
      step <- hr_set(step, job = paste0(own, "\n\n# What you do in this workflow\n\n", p$job))
    }
    step
  }
  # What a step's work ends up in: the step, or the last version of a loop.
  nms <- vapply(design$steps, `[[`, "", "name")
  loops <- vapply(design$steps, function(s) nzchar(s$until), NA)
  ends <- stats::setNames(ifelse(loops, paste0(nms, "-done"), nms), nms)
  nodes <- list()
  for (s in design$steps) {
    step <- if (!nzchar(s$shape)) build(s) else {
      members <- lapply(s$members, build)
      names(members) <- vapply(s$members, `[[`, "", "name")
      links <- if (s$shape == "network") {
        data.frame(from = vapply(s$links, `[[`, "", "from"), to = vapply(s$links, `[[`, "", "to"))
      }
      do.call(ag_team, c(members, list(shape = s$shape, links = links, rounds = s$rounds, max_usd = usd,
                                       name = s$name)))
    }
    if (length(gone <- setdiff(s$after, nms))) {
      ag_abort(sprintf("step '%s' names '%s', which is not one of its steps", s$name, substr(gone[1L], 1L, 40L)),
               "ag_bad_design")
    }
    after <- unname(ends[s$after])
    nodes[[s$name]] <- hr_node(step, after = after, when = if (nzchar(s$only_if)) {
      ag_design_when(conditions[[s$only_if]], length(after) > 1L)
    })
    if (nzchar(s$until)) nodes <- c(nodes, ag_design_loop(s, step, after, conditions[[s$until]], build))
  }
  answer <- hr_step("result", build = function(p) function(input, ctx) {
    ran <- intersect(p$from, names(ctx$results))
    if (!length(ran)) ag_abort("None of the steps the design names as its result ran.", "ag_step_failed")
    ctx$results[[ran[1L]]]
  }, params = list(from = unname(ends[design$result])))
  # After every step, so that it runs when any of them did.
  do.call(hr_flow, c(nodes, list(result = hr_node(answer, after = unname(ends)), name = set$name, max_usd = usd)))
}

#' A condition on what a step follows: the last of several.
#' @noRd
ag_design_when <- function(test, several) {
  force(test)
  if (several) function(x) test(x[[length(x)]]) else test
}

#' The steps of a loop round one agent: a check of its work, the agent again
#' while `until` does not hold, and its last version for what comes after.
#' @noRd
ag_design_loop <- function(s, step, after, until, build) {
  # Used when the flow runs, and the caller goes on to other steps.
  for (v in list(s, step, after, until, build)) force(v)
  check <- paste0(s$name, "-check")
  again <- paste0(s$name, "-again")
  checker <- if (nzchar(s$check_part)) build(list(part = s$check_part, job = s$check_job)) else {
    hr_step("check", function(input, ctx) input)
  }
  done <- hr_step("done", build = function(p) function(input, ctx) {
    # By `[[`, which does not match part of a name.
    if (p$again %in% names(ctx$results)) ctx$results[[p$again]] else ctx$results[[p$first]]
  }, params = list(first = s$name, again = again))
  out <- list(hr_node(checker, after = s$name),
              hr_node(ag_design_again(step, s$name, check, after, nzchar(s$check_part)), after = c(s$name, check),
                      back_to = check, max_times = s$max_times, at_limit = "go_on",
                      when = function(x) !isTRUE(until(x[[length(x)]]))),
              hr_node(done, after = check))
  stats::setNames(out, c(check, again, paste0(s$name, "-done")))
}

#' An agent that does its work again: it gets what it had at first, its own last
#' version and what the check said. A coding agent goes on from its own patch.
#' @noRd
ag_design_again <- function(step, first, check, after, checked) {
  turn <- attr(step, "ag_agent", exact = TRUE)$turn
  coding <- attr(step, "ag_agent", exact = TRUE)$kind == "coding"
  own_task <- attr(step, "ag_agent", exact = TRUE)$task
  for (v in list(first, check, after, checked)) force(v)
  make <- function(p) {
    force(p)
    function(input, ctx) {
      had <- ctx$results
      mine <- if (ctx$step %in% names(had)) had[[ctx$step]] else had[[first]]
      # What the flow gave it the first time.
      at_first <- if (!length(after)) ctx$item else if (length(after) == 1L) had[[after]] else
        had[intersect(after, names(had))]
      given <- if (length(after)) had[intersect(after, names(had))] else list(task = at_first)
      also <- list()
      if (coding) {
        also <- list(job = p$job, start = mine$patch, start_offline = mine$offline)
        also$task <- if (is.function(own_task)) own_task(at_first, ctx) else
          if (inherits(at_first, "ag_task")) at_first
        # Its prompt has the task, and its workspace the patch.
        if (inherits(at_first, "ag_task")) given <- list()
        mine["patch"] <- list(NULL)
      }
      # A long input is cut at its end, so what is new comes first.
      turn(p, c(if (checked) list("What the check of it said" = had[[check]]), list("Your last version" = mine), given),
           ctx, also)
    }
  }
  out <- make(attr(step, "resolved", exact = TRUE))
  attributes(out) <- attributes(step)
  # Kept when a setting of the flow is changed with hr_set().
  attr(out, "build") <- make
  attr(out, "fingerprint") <- paste0(attr(step, "fingerprint", exact = TRUE), "-again-", first)
  out
}

#' Design and run, for the step.
#' @noRd
ag_design_run <- function(set, p, client, input, ctx) {
  if (inherits(ctx$trace, "gr_trace") && !is.function(ctx$add_trace)) {
    ag_abort(sprintf(paste("Step '%s' cannot add its requests to this trace. Run it in",
                           "hr_flow() or hr_benchmark()."), set$name), "gr_bad_setting")
  }
  client <- client %ag||% ctx$client
  if (is.null(client)) {
    ag_abort(sprintf("Step '%s' has no client: give `client`, or run it with one.", set$name), "gr_bad_setting")
  }
  set$max_usd <- p$max_usd
  gov <- ag_run_left(ctx)$governor
  if (p$max_usd < (gov$max_cost_usd %ag||% Inf)) {
    attr(gov, "set_by")["max_cost_usd"] <- "`max_usd` of ag_flow_design_step()"
  }
  gov$max_cost_usd <- min(gov$max_cost_usd %ag||% Inf, p$max_usd)
  own <- hr_trace(governor = gov, purpose = "workflow design")
  own$draw_index <- ctx$trace$draw_index
  ag_trace_begun(ctx, own)
  # Within a larger flow the designed one gets the input as its item, and its coding
  # agents still need the task.
  task <- if (inherits(input, "ag_task")) input else if (inherits(ctx$item, "ag_task")) ctx$item else ctx$task_item
  ctx$task_item <- task
  told <- if (inherits(input, "ag_task") || is.null(task)) list(input) else list(task, input)
  got <- tryCatch(do.call(ag_design_ask, c(list(set, told[[1L]], client, own), before = told[-1L])),
                  finally = if (is.function(ctx$add_trace)) ctx$add_trace(own))
  if (is.function(ctx$note)) ctx$note("design_used", as.numeric(is.null(got$problem)))
  left <- p$max_usd - (own$spent_usd %ag||% 0)
  if (left <= 0) ag_step_fail(set$name, "the design's request left nothing to spend", "ag_step_budget")
  ag_design_limit(got$flow(left), "`max_usd` of ag_flow_design_step()")$run(input, ctx)
}

#' A flow made here, with what set its limit for the message of a refusal: the
#' person wrote no hr_flow(). Its hash is as before.
#' @noRd
ag_design_limit <- function(flow, by) {
  run <- environment(flow$run)
  attr(run$max_usd, "set_by") <- by
  flow
}

#' @noRd
ag_design_json <- function(design) {
  design$steps <- lapply(design$steps, function(s) {
    s$after <- as.list(s$after)
    s
  })
  design$result <- as.list(design$result)
  as.character(jsonlite::toJSON(ag_marked(design), auto_unbox = TRUE, pretty = 2, null = "null"))
}

#' Whether a result passed its tests.
#' @noRd
ag_design_passed <- function(x) is.list(x) && isTRUE(x$passed)

#' Whether a text, or that of a result, ends with a line that says APPROVED.
#' @noRd
ag_design_approved <- function(x) {
  if (is.list(x)) x <- x$text
  if (!is.character(x) || !length(x)) return(FALSE)
  lines <- trimws(unlist(strsplit(ag_valid_text(x), "\\r?\\n")))
  lines <- lines[nzchar(lines)]
  length(lines) > 0L && grepl("^[*_`# ]*APPROVED[*_`. ]*$", lines[length(lines)])
}
