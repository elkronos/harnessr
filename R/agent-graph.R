# agent-graph.R: teams and swarms drawn with the core's hr_graph().

#' @rdname hr_graph
#' @export
hr_graph.ag_team <- function(x, run = NULL, edit = FALSE, title = NULL, path = NULL, ...) {
  if (...length()) ag_abort("hr_graph() of a team takes `run`, `edit`, `title` and `path`.", "gr_bad_setting")
  if (!isTRUE(edit) && !isFALSE(edit)) ag_abort("`edit` must be TRUE or FALSE.", "gr_bad_setting")
  if (edit && !is.null(run)) ag_abort("Give `run` or `edit = TRUE`, not both.", "gr_bad_setting")
  p <- attr(x, "params", exact = TRUE)
  agents <- p$agents
  about <- function(a) {
    c(if (identical(a$params$kind, "coding")) "A coding agent, with a sandbox of its own.",
      if (identical(a$params$kind, "tools")) "Has read-only tools.",
      if (!is.null(a$params$model)) paste0("Model: ", a$params$model, "."))
  }
  nodes <- data.frame(id = names(agents), kind = "agent",
                      job = vapply(agents, function(a) as.character(a$params$job), ""),
                      notes = vapply(agents, function(a) {
                        n <- about(a)
                        if (length(n)) paste(n, collapse = "\n") else NA_character_
                      }, ""), stringsAsFactors = FALSE)
  name <- attr(x, "name", exact = TRUE)
  whole <- paste0("links <- data.frame(\n  from = c({from}),\n  to = c({to}))\nteam <- ag_team(\n{nodes}\n",
                  "  shape = \"network\", links = links, rounds = ", as.integer(p$rounds), ", max_usd = ",
                  format(p$max_usd, scientific = FALSE), ")")
  hr_graph(p$links, nodes = nodes, run = if (!is.null(run)) ag_graph_team_run(run, p$shape, nodes$id),
           edit = if (edit) list(node = "  {name} = ag_step({id}, {job}),", whole = whole,
                                 taken = c("harness", setdiff(names(formals(ag_team)), "..."))),
           title = title %ag||% name, path = path)
}

#' What a team did, as moments: who worked in a round, then what they sent. A
#' lead works before those it gives jobs to.
#' @noRd
ag_graph_team_run <- function(got, shape, ids) {
  if (!inherits(got, "ag_team_result")) {
    ag_abort("`run` must be what the team returned.", "gr_bad_setting")
  }
  log <- got$log
  if (length(setdiff(c(log$agent, setdiff(got$messages$from, "harness")), ids))) {
    ag_abort("`run` is from a team with other agents. Give the team that was run.", "gr_bad_setting")
  }
  sent <- got$messages
  # The lead of a team of subagents is the only one that works first and alone.
  turn <- log$round * 2L
  if (shape == "subagents" && nrow(log)) turn <- turn + (log$agent != log$agent[1L])
  out <- list()
  add <- function(label, from, to, text) {
    if (length(text)) {
      out[[length(out) + 1L]] <<- data.frame(moment = length(out) + 1L, label = label, from = from, to = to,
                                            text = text, stringsAsFactors = FALSE)
    }
  }
  for (t in unique(turn)) {
    now <- log[turn == t, , drop = FALSE]
    r <- now$round[1L]
    mail <- sent[sent$round == r & sent$from %in% now$agent, , drop = FALSE]
    # A last reply that went to nobody is said here. The others are messages.
    last <- vapply(seq_len(nrow(now)), function(i) {
      n <- now$agent[i]
      if (!now$status[i] %in% "answered") return(paste("ended as", now$status[i]))
      said <- got$replies[[n]]$text
      final <- r == max(log$round[log$agent == n]) && !n %in% mail$from
      if (final && is.character(said) && length(said) == 1L) said else NA_character_
    }, "")
    add(sprintf("Round %d: %s", r, paste(now$agent, collapse = ", ")), now$agent, NA_character_, last)
    add(sprintf("Round %d: messages", r), mail$from, mail$to, mail$text)
    if (t == max(turn[log$round == r])) {
      own <- sent[sent$round == r & sent$from == "harness", , drop = FALSE]
      add(sprintf("Round %d: from the harness", r), NA_character_, own$to, own$text)
    }
  }
  add(paste("The team stopped:", got$status), NA_character_, NA_character_, ag_valid_text(got$text))
  do.call(rbind, out)
}

#' @rdname hr_graph
#' @export
hr_graph.ag_swarm <- function(x, combined = NULL, title = NULL, path = NULL, ...) {
  if (...length()) ag_abort("hr_graph() of a swarm takes `combined`, `title` and `path`.", "gr_bad_setting")
  if (is.null(attr(x, "dir")) || !all(c("task", "status", "files", "spent_usd") %in% names(x))) {
    ag_abort("This swarm has lost some of its columns. Give what ag_swarm() returned.", "gr_bad_setting")
  }
  if (!is.null(combined) && !inherits(combined, "ag_swarm_combined")) {
    ag_abort("`combined` must be NULL or what ag_swarm_combine() returned.", "gr_bad_setting")
  }
  if (length(setdiff(c(combined$merged, names(combined$left_out)), x$task))) {
    ag_abort("`combined` is of another swarm.", "gr_bad_setting")
  }
  plan <- attr(x, "plan")
  # A task may have the name of one of the two other boxes.
  own <- utils::tail(make.unique(c(x$task, "planner", "merge and test"), sep = " "), 2L)
  tasks <- tryCatch(ag_swarm_kept(attr(x, "dir"))$tasks, error = function(e) NULL)
  job <- vapply(x$task, function(n) as.character(tasks[[n]]$prompt %ag||% NA), "", USE.NAMES = FALSE)
  ended <- paste0("Ended as ", x$status, ".", ifelse(nzchar(x$files), paste0(" Changed ", gsub(";", ", ", x$files), "."), ""))
  cost <- paste("Spent", ag_usd_text(round(x$spent_usd, 4)), "US dollars.")
  nodes <- data.frame(id = x$task, kind = "agent", job = job, notes = paste(ended, cost, sep = "\n"),
                      stringsAsFactors = FALSE)
  links <- data.frame(from = character(0), to = character(0), label = character(0), type = character(0))
  if (!is.null(plan)) {
    nodes <- rbind(data.frame(id = own[1L], kind = "agent", job = "Divides the task.",
                              notes = as.character(plan$note %ag||% NA)), nodes)
    links <- rbind(links, data.frame(from = own[1L], to = x$task, label = NA_character_, type = "then"))
  }
  if (!is.null(combined)) {
    out <- names(combined$left_out)
    nodes <- rbind(nodes, data.frame(id = own[2L], kind = "step", job = "Merges the patches and runs one test. Asks no model.",
                                     notes = paste0("Ended as ", combined$status, ".")))
    used <- x$task %in% c(combined$merged, out)
    links <- rbind(links, data.frame(from = x$task[used], to = own[2L],
                                     label = ifelse(x$task[used] %in% out, "left out", NA_character_),
                                     type = ifelse(x$task[used] %in% out, "if", "then")))
  }
  row <- function(moment, label, from, to, text) {
    data.frame(moment = moment, label = label, from = from, to = to, text = text, stringsAsFactors = FALSE)
  }
  run <- rbind(
    row(1L, "Each agent is given its part", if (is.null(plan)) NA_character_ else own[1L], x$task, job),
    row(2L, "Each agent ends", x$task, NA_character_, ended))
  if (!is.null(combined)) {
    went <- x$task %in% combined$merged
    if (any(went)) {
      run <- rbind(run, row(3L, "The patches go in", x$task[went], own[2L],
                            ifelse(nzchar(x$files[went]), gsub(";", ", ", x$files[went]), "its patch")))
    }
    run <- rbind(run, row(4L, "One test of them all", own[2L], NA_character_, paste(c(
      paste0("Ended as ", combined$status, "."),
      sprintf("Left out %s: %s", names(combined$left_out), unlist(combined$left_out))), collapse = "\n")))
  }
  hr_graph(links, nodes = nodes, run = run, title = title %ag||% "Swarm", path = path)
}
