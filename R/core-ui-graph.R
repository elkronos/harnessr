# core-ui-graph.R: a drawing of a workflow that a reader can play and explore.
#
# hr_graph() turns an object into boxes, links and the moments of a run. The
# drawing is made in the browser by inst/graph/graph.js, which loads nothing from
# elsewhere. Another layer draws its own objects with a method that calls the
# one for data frames.

#' Draw a workflow, a team or a swarm, and replay a run
#'
#' `hr_graph()` draws the steps or agents as boxes and what passes between them as
#' links, on a page you can explore: select a box to read about it, and drag it to
#' move it. Given a run, the page replays it moment by moment: for a flow, what each
#' step was given and returned; for a team, the messages and the last replies; for a
#' swarm, the part of each agent and how it ended.
#'
#' @section What it draws:
#' \describe{
#'   \item{A flow or a chain}{From [hr_flow()] or [hr_chain()]. A dashed link is
#'     followed only when a condition holds, and a dotted one goes back. `run` is
#'     the [hr_flow_log()] that was in the context of a run of this flow. The log's
#'     latest run of the flow is replayed.}
#'   \item{A team}{From [ag_team()]. Each link is who may write to whom. `run` is
#'     what the team returned.}
#'   \item{A swarm}{From [ag_swarm()], after its run. `combined` adds what
#'     [ag_swarm_combine()] made of it.}
#'   \item{Anything else}{A data frame with a row for each link: `from`, `to`, and
#'     if you like `label` and `type`, which is `"then"`, `"if"` or `"back"`.}
#' }
#'
#' Drawing runs nothing and asks no model.
#'
#' @section Where it shows:
#' Printed in an interactive session, the graph opens in the viewer or the browser.
#' In an R Markdown or Quarto page made to HTML, a chunk that ends in the graph shows
#' it in place. Elsewhere, such as in a
#' Markdown, Word or PDF document, it prints as text. `path` writes one HTML file that holds
#' everything it needs, so you can send it to someone. It also holds what the run's
#' steps were given and said, so read it before you share it. Text with the value of a
#' credential in it (see [hr_secrets_found()]) is withheld, and a box may not have one
#' in its name.
#'
#' @section Drawing your own:
#' `nodes` is a data frame with a row for each box: `id`, and if you like `kind`
#' (`"step"` or `"agent"`), `job`, a line about it, and `notes`, more lines.
#'
#' `run` is a data frame with a row for each thing that happened: `moment`, a number
#' that rows of the same moment share; `label`, the moment's heading; `from`, `to`
#' and `text`. A row with both `from` and `to` moves along that link. One with only
#' `from` is what that box said, and one with only `to` what it was given.
#'
#' `edit` lets the reader change the boxes and links, and shows the code for the
#' result. It cannot be given with `run`. The page calls the boxes agents and speaks of
#' a team, since that is what it is made for. It is a list of `node`, a template for a box with the marks `{name}`,
#' `{id}` and `{job}`; `whole`, a template with `{nodes}`, `{from}` and `{to}`; and
#' `taken`, the names no box may have. All but `{name}` and `{nodes}` are filled in with
#' quotes around each value, and `{from}` and `{to}` with commas between them.
#'
#' @param x What to draw: see the section on it.
#' @param run A run to replay, or `NULL`.
#' @param nodes For a data frame of links, the boxes: see "Drawing your own". `NULL`
#'   makes one for each name in the links.
#' @param edit For a data frame, `NULL` or what lets the reader change the graph. For
#'   a team, `TRUE` does: the page then writes the call of [ag_team()] for the
#'   team as it was changed. The code has the names, the jobs and the links, and its
#'   shape is always `"network"`: of peers or of a lead with subagents it makes
#'   agents that write along the same links, and only those the links say start. Add
#'   what else your agents need, such as a model or tools.
#' @param combined For a swarm, `NULL` or what [ag_swarm_combine()] returned.
#' @param title The heading. `NULL` takes the name of what is drawn.
#' @param path `NULL`, or an HTML file to write.
#' @param ... Not used.
#' @return An object of class `hr_graph`; with `path`, the path, invisibly.
#' @seealso [hr_flow_log()], [hr_module_graph()] for the modules a configuration
#'   switches on, `vignette("workflows")`, section "See it and replay it"
#' @family harness
#' @export
#' @examples
#' draft <- hr_step("draft", function(input, ctx) list(text = input, passed = FALSE))
#' check <- hr_step("check", function(input, ctx) {
#'   input$passed <- nchar(input$text) >= 6
#'   input
#' })
#' longer <- hr_step("longer", function(input, ctx) {
#'   input$text <- paste0(input$text, "!")
#'   input
#' })
#' flow <- hr_flow(draft, check,
#'                 longer = hr_node(longer, back_to = "check",
#'                                  when = function(x) !x$passed, max_times = 5),
#'                 name = "until-long-enough", max_usd = 1)
#' log <- hr_flow_log()
#' out <- flow$run("hello", list(flow_log = log))
#' file <- hr_graph(flow, run = log, path = tempfile(fileext = ".html"))
#' unlink(file)
#' # Any links you have:
#' hr_graph(data.frame(from = c("ask", "read"), to = c("read", "answer")), title = "Reading")
hr_graph <- function(x, ...) UseMethod("hr_graph")

#' @rdname hr_graph
#' @export
hr_graph.default <- function(x, ...) {
  gr_abort(paste("hr_graph() draws a flow from hr_flow(), a chain from hr_chain(), a team from",
                 "ag_team(), a swarm from ag_swarm() or a data frame of links."), class = "gr_bad_setting")
}

#' @rdname hr_graph
#' @export
hr_graph.hr_arm <- function(x, run = NULL, title = NULL, path = NULL, ...) {
  graph_no_more(...)
  steps <- attr(x, "hr_steps", exact = TRUE)
  flow <- attr(x, "hr_flow", exact = TRUE)
  if (is.null(steps)) {
    gr_abort("This arm has no steps to draw. Give one from hr_flow() or hr_chain().", class = "gr_bad_setting")
  }
  if (is.null(flow) && !is.null(run)) {
    gr_abort(paste("A run can be replayed for a flow. Make one of the chain first: hr_flow(chain, name = \"...\"),",
                   "and run that with the log."), class = "gr_bad_setting")
  }
  nodes <- flow_wire(flow$nodes %||% lapply(steps, hr_node))
  boxes <- do.call(rbind, lapply(names(nodes), function(n) graph_flow_box(n, nodes[[n]])))
  links <- do.call(rbind, lapply(names(nodes), function(n) graph_flow_links(n, nodes[[n]])))
  hr_graph(links %||% data.frame(from = character(0), to = character(0)), nodes = boxes,
           run = if (!is.null(run)) graph_flow_run(run, x$name, nodes),
           title = title %||% x$name, path = path)
}

#' @rdname hr_graph
#' @export
hr_graph.data.frame <- function(x, run = NULL, nodes = NULL, edit = NULL, title = NULL, path = NULL, ...) {
  plain_args()
  graph_no_more(...)
  bad <- function(...) gr_abort(sprintf(...), class = "gr_bad_setting")
  if (!all(c("from", "to") %in% names(x)) || anyNA(x$from) || anyNA(x$to)) {
    bad("`x` must be a data frame of links with columns `from` and `to`, and no NA in them.")
  }
  links <- data.frame(from = as.character(x$from), to = as.character(x$to),
                      label = as.character(x$label %||% rep(NA, nrow(x))),
                      type = as.character(x$type %||% rep("then", nrow(x))), stringsAsFactors = FALSE)
  if (!all(links$type %in% c("then", "if", "back"))) bad("The `type` of a link must be \"then\", \"if\" or \"back\".")
  if (is.null(nodes)) nodes <- data.frame(id = unique(c(rbind(links$from, links$to))), stringsAsFactors = FALSE)
  if (!is.data.frame(nodes) || is.null(nodes$id) || anyNA(nodes$id) || anyDuplicated(nodes$id)) {
    bad("`nodes` must be a data frame with a column `id` that names each box once.")
  }
  if (!nrow(nodes)) bad("There is nothing to draw: `x` has no links and `nodes` no boxes.")
  boxes <- data.frame(id = as.character(nodes$id), kind = as.character(nodes$kind %||% rep("step", nrow(nodes))),
                      job = as.character(nodes$job %||% rep(NA, nrow(nodes))),
                      notes = as.character(nodes$notes %||% rep(NA, nrow(nodes))), stringsAsFactors = FALSE)
  if (!all(boxes$kind %in% c("step", "agent"))) bad("The `kind` of a box must be \"step\" or \"agent\".")
  links[] <- lapply(links, shown_utf8)
  boxes[] <- lapply(boxes, shown_utf8)
  links$label <- graph_safe(links$label)
  boxes$job <- graph_safe(boxes$job)
  boxes$notes <- graph_safe(boxes$notes)
  if (length(hr_secrets_found(c(boxes$id, unlist(edit))))) {
    bad("A name of a box or a template of `edit` holds the value of a credential. Take it out.")
  }
  gone <- setdiff(c(links$from, links$to), boxes$id)
  if (length(gone)) bad("A link names '%s', which is not one of the boxes.", gone[1L])
  if (!is.null(title) && !is_bench_string(title)) bad("`title` must be NULL or one string.")
  if (!is.null(edit) && !(is.list(edit) && is_bench_string(edit$node) && is_bench_string(edit$whole))) {
    bad("`edit` must be NULL or a list with the templates `node` and `whole`.")
  }
  if (!is.null(edit) && !is.null(run)) bad("Give `run` or `edit`, not both.")
  g <- structure(list(title = graph_safe(title %||% "Graph"), nodes = boxes, links = links,
                      run = if (!is.null(run)) graph_run(run, boxes$id, bad),
                      edit = if (!is.null(edit)) {
                        list(node = edit$node, whole = edit$whole, taken = as.list(tolower(as.character(edit$taken))))
                      }), class = "hr_graph")
  if (is.null(path)) return(g)
  if (!is_bench_string(path)) bad("`path` must be a file name, or NULL.")
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  write_utf8_lines(graph_page(g), path)
  invisible(path)
}

#' @rdname hr_graph
#' @export
print.hr_graph <- function(x, ...) {
  if (interactive()) {
    file <- tempfile("graph-", fileext = ".html")
    write_utf8_lines(graph_page(x), file)
    view <- getOption("viewer")
    if (is.function(view)) view(file) else utils::browseURL(graph_address(file)) # checked: all ASCII
    return(invisible(x))
  }
  cat(graph_text(x), sep = "\n")
  invisible(x)
}

#' A file as an address for the browser. In a C locale R starts no program with a
#' letter that is not ASCII in its command, so off Windows every such letter is
#' written as its bytes.
#' @noRd
graph_address <- function(file) {
  if (.Platform$OS.type == "windows") return(file)
  paste0("file://", gsub("%2F", "/", utils::URLencode(file, reserved = TRUE), fixed = TRUE))
}

#' @exportS3Method knitr::knit_print
#' @noRd
knit_print.hr_graph <- function(x, ...) {
  if (!knitr::is_html_output(excludes = c("markdown", "gfm", "epub", "epub2", "epub3"))) {
    return(knitr::asis_output(paste(c("", "```text", graph_text(x), "```", ""), collapse = "\n")))
  }
  # What a page needs once, however many graphs it has. This is how an HTML
  # dependency is written down; rmarkdown adds it to the page.
  needs <- structure(list(name = "hr-graph", version = as.character(utils::packageVersion("harnessr")),
                          src = list(file = system.file("graph", package = "harnessr")),
                          meta = NULL, script = "graph.js", stylesheet = "graph.css", head = NULL,
                          attachment = NULL, package = NULL, all_files = FALSE), class = "html_dependency")
  knitr::asis_output(paste0("\n\n```{=html}\n", graph_markup(x), "\n```\n\n"), meta = list(needs))
}

#' Refuse an argument a method does not have, since a misspelled one would be
#' passed over in silence.
#' @noRd
graph_no_more <- function(...) {
  if (...length()) {
    n <- names(list(...))[1L]
    gr_abort(sprintf("hr_graph() has no argument %s for this kind of object.",
                     if (is.null(n) || !nzchar(n)) "without a name" else paste0("`", n, "`")), class = "gr_bad_setting")
  }
}

#' The condition of a node in short, as its code says it.
#' @noRd
graph_when <- function(f, max = 60L) {
  # A primitive has no body to show, only a name.
  code <- if (is.primitive(f)) paste0(gsub("^[.]Primitive\\(\"|\"\\)$", "", deparse(f)), "(x)") else
    paste(trimws(deparse(body(f), width.cutoff = 500L)), collapse = " ")
  if (nchar(code) > max) paste0(substr(code, 1L, max - 3L), "...") else code
}

#' A count of times, in words.
#' @noRd
graph_times <- function(n) if (n == 1) "once" else sprintf("%d times", as.integer(n))

#' A step of a flow as a box.
#' @noRd
graph_flow_box <- function(n, node) {
  set <- attr(node$step, "resolved", exact = TRUE)
  job <- set$job
  model <- if (inherits(node$step, "hr_step_agent")) set$model
  notes <- c(if (is_bench_string(model)) paste0("Model: ", model, "."),
             if (!is.null(node$when)) sprintf("Runs only when `%s`.", graph_when(node$when)),
             if (!is.null(node$back_to)) {
               sprintf("Goes back to %s at most %s. Then the flow %s.", node$back_to, graph_times(node$max_times),
                       if (node$at_limit == "stop") "stops with an error" else "goes on")
             },
             if (!is.null(node$wait_for)) "Waits until a person says yes.",
             if (identical(node$input, "item")) "Is given the item, whatever came before.")
  data.frame(id = n, kind = if (inherits(node$step, "hr_step_agent")) "agent" else "step",
             job = if (is_bench_string(job)) job else NA_character_,
             notes = if (length(notes)) paste(notes, collapse = "\n") else NA_character_, stringsAsFactors = FALSE)
}

#' The links that lead to a step of a flow, and the one that goes back from it.
#' @noRd
graph_flow_links <- function(n, node) {
  k <- length(node$after)
  some <- !is.null(node$when)
  label <- if (some) paste("if", graph_when(node$when, 28L)) else NA_character_
  rbind(
    if (k) data.frame(from = node$after, to = n, label = c(label, rep(NA_character_, k - 1L)),
                      type = if (some) "if" else "then", stringsAsFactors = FALSE),
    if (!is.null(node$back_to)) {
      data.frame(from = n, to = node$back_to, label = paste("at most", graph_times(node$max_times)),
                 type = "back", stringsAsFactors = FALSE)
    })
}

#' The latest run of a flow in a log, as moments.
#' @noRd
graph_flow_run <- function(log, name, nodes) {
  if (!inherits(log, "hr_flow_log")) {
    gr_abort("`run` must be the hr_flow_log() that was in the context of the run.", class = "gr_bad_setting")
  }
  at <- which(log$runs == name)
  if (!length(at)) {
    gr_abort(sprintf("The log has no run of the flow '%s'. Run it with list(flow_log = log) in its context.", name),
             class = "gr_bad_setting")
  }
  of <- lapply(at, function(i) Filter(function(r) r$run == i, log$rows))
  gone <- lapply(of, function(rows) setdiff(vapply(rows, `[[`, "", "step"), names(nodes)))
  # A flow run inside this one may have its name.
  own <- which(!lengths(gone))
  rows <- if (length(own)) of[[max(own)]]
  gone <- gone[[length(gone)]]
  if (!length(own)) {
    gr_abort(sprintf("The log has a step '%s', which this flow does not have. Give the flow that was run.", gone[1L]),
             class = "gr_bad_setting")
  }
  out <- list()
  k <- 0L
  add <- function(label, from, to, text) {
    k <<- k + 1L
    out[[k]] <<- data.frame(moment = k, label = label, from = from, to = to, text = text, stringsAsFactors = FALSE)
  }
  for (r in rows) {
    from <- if (length(r$from)) r$from else NA_character_
    node <- nodes[[r$step]]
    was <- r$outcome
    if (was == "limit" && node$at_limit == "stop") was <- "stopped"
    if (was %in% c("skipped", "limit", "stopped", "asked", "refused")) {
      add(paste(r$step, switch(was, asked = "waits for a person", refused = "was refused",
                               stopped = "stopped the run", "was skipped")), r$step, NA_character_,
          switch(was, limit = "It had gone back as often as it may.",
                 stopped = "It had gone back as often as it may, and that is an error in this flow.",
                 asked = "It and what follows it wait until someone answers.",
                 refused = "A person said no, and that ends the run.",
                 if (is.null(node$when)) "No step it follows ran." else
                   "Its condition did not hold, or no step it follows ran."))
      next
    }
    add(if (anyNA(from)) paste(r$step, "is given the item") else paste("To", r$step), from, r$step, r$given)
    add(paste(r$step, switch(r$outcome, saved = "had its result saved before", ran = "returned", "did not finish")),
        r$step, NA_character_, if (is.na(r$returned)) "It stopped before it returned anything." else r$returned)
  }
  do.call(rbind, out)
}

#' Texts for a page that may be sent to someone: one with a credential is withheld.
#' @noRd
graph_safe <- function(x) {
  if (length(hr_secrets_found(x))) {
    x[vapply(x, function(s) !is.na(s) && length(hr_secrets_found(s)) > 0L, NA)] <- withheld_text()
  }
  x
}

#' The moments of a run, checked.
#' @noRd
graph_run <- function(run, ids, bad) {
  if (!is.data.frame(run) || !all(c("moment", "from", "to", "text") %in% names(run)) || anyNA(run$moment)) {
    bad("`run` must be a data frame with columns `moment`, `from`, `to` and `text`.")
  }
  gone <- setdiff(stats::na.omit(c(as.character(run$from), as.character(run$to))), ids)
  if (length(gone)) bad("`run` names '%s', which is not one of the boxes.", gone[1L])
  run <- run[order(run$moment), , drop = FALSE]
  run$text <- graph_safe(shown_utf8(run$text))
  data.frame(moment = match(run$moment, unique(run$moment)),
             label = graph_safe(shown_utf8(as.character(run$label %||% rep(NA, nrow(run))))),
             from = as.character(run$from),
             to = as.character(run$to), text = as.character(run$text), stringsAsFactors = FALSE)
}

#' A graph in words: each box, then each link.
#' @noRd
graph_text <- function(g) {
  l <- g$links
  c(sprintf("<hr_graph> %s: %d box(es), %d link(s)%s", g$title, nrow(g$nodes), nrow(l),
            if (is.null(g$run)) "" else sprintf(", a run of %d moment(s)", max(0L, g$run$moment))),
    sprintf("  %s%s", g$nodes$id, ifelse(is.na(g$nodes$job), "", paste0(": ", gsub("\\s+", " ", g$nodes$job)))),
    graph_link_text(l, "  %s -> %s%s"))
}

#' Each link as a line, by a format with places for its ends and its label.
#' @noRd
graph_link_text <- function(l, how) {
  sprintf(how, l$from, l$to, ifelse(is.na(l$label), "", paste0(" (", l$label, ")")))
}

#' A graph as a part of a page: its data, and the links as a list for a reader
#' without scripts, which the script replaces.
#' @noRd
graph_markup <- function(g) {
  esc <- function(s) {
    s <- gsub("<", "&lt;", gsub("&", "&amp;", s, fixed = TRUE), fixed = TRUE)
    gsub(">", "&gt;", s, fixed = TRUE)
  }
  json <- jsonlite::toJSON(unclass(g), auto_unbox = TRUE, dataframe = "rows", na = "null", null = "null")
  # Text from a model cannot end the script element, and no line is blank.
  json <- gsub("<", "\\u003c", as.character(json), fixed = TRUE)
  items <- c(sprintf("<li>%s</li>", esc(graph_link_text(g$links, "%s to %s%s"))))
  paste(c("<div class=\"hr-graph\">", sprintf("<p>%s</p>", esc(g$title)), "<ul>", items, "</ul>",
          paste0("<script type=\"application/json\">", json, "</script>"), "</div>"), collapse = "\n")
}

#' A graph as one HTML file with nothing outside it.
#' @noRd
graph_page <- function(g) {
  part <- function(f) {
    paste(readLines(system.file("graph", f, package = "harnessr", mustWork = TRUE), encoding = "UTF-8"),
          collapse = "\n")
  }
  esc <- gsub("<", "&lt;", gsub("&", "&amp;", g$title, fixed = TRUE), fixed = TRUE)
  c("<!DOCTYPE html>", "<html lang=\"en\">", "<head>", "<meta charset=\"utf-8\">",
    "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
    sprintf("<title>%s</title>", esc), "<style>",
    "body { margin: 1.5rem auto; padding: 0 1rem; max-width: 1100px; background: #fff;",
    "font: 16px/1.5 system-ui, sans-serif; }",
    part("graph.css"), "</style>", "</head>", "<body>", graph_markup(g), "<script>", part("graph.js"), "</script>",
    "</body>", "</html>")
}
