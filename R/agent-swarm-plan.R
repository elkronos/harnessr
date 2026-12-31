# agent-swarm-plan.R: a model that divides a task for a swarm arm, when a
# person allows it.
#
# The planner makes one request before any agent runs. It says whether to
# divide the task, into how many parts and what each is. It has no tools and
# starts nothing: ag_swarm_arm() reads its reply, holds it to the person's
# limits and makes the runs. A reply it cannot use leaves one agent on the
# whole task, so a poor planner costs a request and not the task.

#' The characters one planned part may hold.
#' @noRd
.ag_plan_max_chars <- 2000L

#' The file names the planner is shown at most.
#' @noRd
.ag_plan_max_files <- 400L

#' Let a model divide a task among agents
#'
#' `ag_swarm_planner()` goes in the `planner` of [ag_swarm()], or in place of
#' the `parts` of [ag_swarm_arm()]. For each task, a model then decides whether to use one agent or several, how
#' many, and what each does. It is off unless you give it, and you set the
#' most agents it may use.
#'
#' The planner makes one request before any agent starts. It reads the task
#' and the names of the files in the repository, not what is in them. It is
#' never told of the hidden tests, and the files they replace are not in its
#' list. It cannot give a part a test, a tool, a setting or a budget.
#'
#' One agent works on the whole task, as it would without a swarm, when the
#' planner asks for that and when its plan cannot be used: the request
#' failed, a part is empty or too long, or there are more parts than
#' `max_agents`. Such a plan is refused whole, not cut down, and the reason is
#' in the arm's `swarm_note` or in what [ag_swarm()] prints.
#'
#' The request counts toward the caps of the arm's configuration, or toward
#' the `max_usd` of the swarm. No plan can raise them.
#'
#' @param max_agents The most agents a task may be divided among: a whole
#'   number of 2 or more.
#' @param model The planner's model, or `NULL` for the model that runs the
#'   task.
#' @param client The planner's client, or `NULL` for the run's own.
#' @param x An `ag_swarm_planner`.
#' @param ... Ignored.
#' @return An object of class `ag_swarm_planner`, for
#'   [ag_swarm()] or [ag_swarm_arm()].
#' @seealso [ag_swarm()], [ag_swarm_arm()],
#'   `vignette("swarms")`, section "Let a model divide it"
#' @family agent
#' @export
#' @examples
#' ref <- hr_config("automated")
#' ag_swarm_arm(ref, parts = ag_swarm_planner(max_agents = 3))
ag_swarm_planner <- function(max_agents = 4L, model = NULL, client = NULL) {
  ag_plain_args()
  if (!is.numeric(max_agents) || length(max_agents) != 1L || !is.finite(max_agents) ||
      max_agents < 2 || max_agents != round(max_agents)) {
    ag_abort("`max_agents` must be one whole number of 2 or more.", "gr_bad_setting")
  }
  if (!is.null(model) && !ag_is_string(model)) {
    ag_abort("`model` must be NULL or one model name.", "gr_bad_setting")
  }
  if (!is.null(client) && !inherits(client, "gr_client")) {
    ag_abort("`client` must be NULL or come from hr_client().", "gr_bad_setting")
  }
  structure(list(max_agents = as.integer(min(max_agents, .Machine$integer.max)),
                 model = model %ag||% if (!is.null(client)) ag_client_model(client),
                 client = client), class = "ag_swarm_planner")
}

#' @rdname ag_swarm_planner
#' @export
print.ag_swarm_planner <- function(x, ...) {
  cat(sprintf("<ag_swarm_planner> %s decides, up to %d agents a task\n",
              x$model %ag||% "the model that runs the task", x$max_agents))
  invisible(x)
}

#' What of a planner its arm's hash covers: who plans, and within what limits.
#' @noRd
ag_swarm_planner_key <- function(planner) {
  c(list(kind = "ag_swarm_planner", version = 1L, max_agents = planner$max_agents,
         model = planner$model %ag||% "", max_chars = .ag_plan_max_chars, rules = .ag_plan_rules),
    ag_client_extra(planner$client))
}

#' What the planner is told.
#' @noRd
.ag_plan_rules <- paste(
  "You decide how many coding agents work on one task. One agent is the usual choice.",
  "Divide the task only when it holds pieces that can be done at the same time, each complete",
  "without the others. Every agent starts from the same code, sees nothing of what the others",
  "do and cannot talk to them. Their changes are merged afterwards: when two change the same",
  "lines, the later one is lost whole. Give work that touches the same function, or that needs",
  "the result of other work, to one agent. The agents share one budget, so each one more",
  "leaves less for the rest. You see the names of the files, not what is in them.",
  "In parts, give each agent a short name in letters, digits and hyphens, and a prompt that",
  "says what it must do. Together the parts must cover the whole task. For one agent, give an",
  "empty list. In why, give the reason in one sentence.")

#' Ask the planner about a task. The parts, or NULL for one agent on the
#' whole task; how it went is in `st$plan`, and in `st$note` when the plan
#' could not be used. `asker` is the planner's client and model.
#' @noRd
ag_swarm_plan <- function(st, task, planner, asker, draw = list()) {
  st$plan <- "one"
  str <- list(type = "string")
  schema <- list(type = "object", additionalProperties = FALSE, required = list("parts", "why"),
                 properties = list(why = str, parts = list(type = "array", items = list(
                   type = "object", additionalProperties = FALSE, required = list("name", "prompt"),
                   properties = list(name = str, prompt = str)))))
  v <- ag_arm_ask(st, asker, .ag_plan_rules, ag_swarm_plan_text(task, planner$max_agents), schema,
                  "swarm_plan", "swarm.plan", "dividing a task", "planner.json", draw)
  got <- ag_swarm_plan_read(v, planner$max_agents)
  st$why <- got$why
  if (!is.null(got$problem)) {
    st$plan <- "refused"
    st$note <- paste("the plan was not used:", got$problem)
  }
  if (is.null(got$parts)) return(NULL)
  st$plan <- "divided"
  names <- names(got$parts)
  stats::setNames(lapply(names, function(n) {
    p <- got$parts[[n]]
    p$prompt <- paste0(
      "Several agents share the task below. You do one part of it, and only that part. The ",
      "others do theirs from the same code, and you will not see their changes.\n\n",
      "# Your part\n", p$prompt, "\n\n# What the others do\n",
      paste0("- ", vapply(got$parts[setdiff(names, n)], function(o) gsub("\\s+", " ", o$prompt), ""),
             collapse = "\n"),
      "\n\n# The whole task\n", task$prompt)
    p
  }), names)
}

#' The task as the planner reads it.
#' @noRd
ag_swarm_plan_text <- function(task, max_agents) {
  files <- ag_git(c("-C", task$repo, "-c", "core.quotePath=false", "ls-tree", "-r", "--name-only",
                    "--full-tree", task$ref))
  Encoding(files) <- "UTF-8"
  # The workspace is the whole repository. When the task names a folder in it,
  # that folder's files come first, before the list is cut.
  own <- ag_git(c("-C", task$repo, "rev-parse", "--show-prefix"))
  Encoding(own) <- "UTF-8"
  if (length(own)) files <- files[order(!startsWith(files, own[1]))]
  files <- files[!files %in% ag_enc2utf8(names(task$hidden) %ag||% "")]
  n <- length(files)
  if (n > .ag_plan_max_files) {
    files <- c(files[seq_len(.ag_plan_max_files)],
               sprintf("(%d more not shown)", n - .ag_plan_max_files))
  }
  paste0("# The task\n", task$prompt, "\n\n# The most agents you may use\n", max_agents,
         "\n\n# The files\n", ag_valid_utf8(paste(files, collapse = "\n")))
}

#' A planner's reply as parts, or as none with the reason in `problem`.
#' @noRd
ag_swarm_plan_read <- function(v, max_agents) {
  if (is.character(v)) return(list(problem = v, why = NA_character_))
  why <- if (ag_is_string(v$why) && !length(hr_secrets_found(v$why))) v$why else NA_character_
  no <- function(...) list(problem = sprintf(...), why = why)
  # The reply may be read as a table when every part has the same fields.
  parts <- v$parts
  if (is.data.frame(parts)) parts <- lapply(seq_len(nrow(parts)), function(i) as.list(parts[i, ]))
  if (!is.null(parts) && !is.list(parts)) return(no("its parts were not a list"))
  # One part is the whole task, and is run as such.
  if (length(parts) < 2L) return(list(why = why))
  if (length(parts) > max_agents) {
    return(no("it asked for %d agents, above the %d allowed", length(parts), max_agents))
  }
  for (p in parts) {
    odd <- if (is.list(p)) setdiff(names(p), c("name", "prompt"))
    if (length(odd)) return(no("a part named %s", paste(odd, collapse = ", ")))
    text <- if (is.list(p)) p[["prompt"]]
    bad <- ag_arm_text_problem(text, .ag_plan_max_chars)
    if (!is.null(bad)) return(no("in one part, %s", bad))
  }
  nms <- vapply(parts, function(p) if (ag_is_string(p[["name"]])) p[["name"]] else "", "")
  nms <- gsub("^[-.]+|[-.]+$", "", gsub("[^A-Za-z0-9_-]+", "-", substr(nms, 1L, 40L)))
  nms[!nzchar(nms) | length(hr_secrets_found(nms)) > 0L] <- "part"
  nms <- make.unique(tolower(nms), sep = "-")
  # Each as a list, not as text alone: a part named "prompt" would otherwise
  # look like one part given in place of a list of them.
  parts <- lapply(parts, function(p) list(prompt = p[["prompt"]]))
  list(parts = ag_swarm_parts(stats::setNames(parts, nms), "planned"), why = why)
}
