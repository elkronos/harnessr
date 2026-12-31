# core-compose-flow-patterns.R: flows that are wired already, to start from.

#' Ready-made flows
#'
#' Four common shapes of [hr_flow()]. Give the steps, and each function wires
#' them. The result is a flow like any other: print it, derive from it or
#' compare it in a benchmark.
#'
#' \describe{
#'   \item{`hr_flow_revise()`}{`draft`, then `check`. While `done` says `FALSE` of
#'     what `check` returned, `revise` gets that and `check` runs again on what
#'     `revise` returned, at most `max_times`. The result is the draft, or its
#'     last revision.}
#'   \item{`hr_flow_route()`}{`choose` returns the name of one of `routes`, and
#'     that step alone gets the item. A name that is not there is an error.}
#'   \item{`hr_flow_split()`}{Each of `parts` gets the item, or what `split`
#'     returned. `merge` gets a named list of what they returned.}
#'   \item{`hr_flow_vote()`}{Each of `voters` gets the item and gives an answer.
#'     The one given most often wins.}
#' }
#'
#' A vote compares the answers as text, without regard to case or outer spaces.
#' It returns a list of `answer` (`NA` for a tie), `votes` (the count of each) and
#' `share` (the winner's part of the votes). Give the voters different models or
#' jobs: one model asked the same thing may repeat its own mistake, and through a
#' cache it gives the same reply.
#'
#' `hr_flow_split()` and `hr_flow_vote()` run their steps at the same time when
#' you give `workers`.
#'
#' @param draft,check,revise,choose,split,merge Steps, from [hr_step()] or
#'   [ag_step()]. `split` may be `NULL`.
#' @param done A function of what `check` returned that says whether the draft is
#'   good enough.
#' @param max_times The most revisions.
#' @param at_limit What happens when the last revision is still not good enough:
#'   see [hr_node()].
#' @param routes,parts,voters Named lists of steps.
#' @param name,... The flow's name, and more arguments of [hr_flow()], such as
#'   `max_usd`, `save_dir` and `workers`. `hr_flow_revise()` has a loop, so it
#'   needs `max_usd`, the most one run may spend in US dollars. The others need
#'   it when a step is an agent or `workers` is above 1.
#' @return An [hr_arm()], as [hr_flow()] returns.
#' @seealso [hr_flow()], [ag_step()],
#'   `vignette("workflows")`, section "Start from a ready-made shape"
#' @family harness
#' @name hr_flow_patterns
#' @examples
#' say <- function(text) hr_step("say", build = function(p) function(input, ctx) p$text,
#'                               params = list(text = text),
#'                               schema = hr_schema(hr_param("text", "string")))
#' hr_flow_vote(list(a = say("yes"), b = say("Yes"), c = say("no")), name = "vote")$run("Is it?", list())
#'
#' hr_flow_route(hr_step("choose", function(input, ctx) if (nchar(input) > 9) "long" else "short"),
#'               routes = list(short = say("a short one"), long = say("a long one")),
#'               name = "by-length")$run("hello", list())
#'
#' hr_flow_revise(draft = hr_step("draft", function(input, ctx) input),
#'                check = hr_step("check", function(input, ctx) input),
#'                revise = hr_step("revise", function(input, ctx) paste0(input, "!")),
#'                done = function(x) nchar(x) >= 8, name = "longer", max_usd = 1)$run("hello", list())
NULL

#' @rdname hr_flow_patterns
#' @export
hr_flow_revise <- function(draft, check, revise, done, name, ..., max_times = 3L,
                           at_limit = c("stop", "go_on")) {
  plain_args()
  if (!is.function(done)) gr_abort("`done` must be a function of what `check` returned.",
                                   class = c("hr_bad_flow", "gr_bad_setting"))
  at_limit <- match.arg(at_limit)
  hr_flow(draft = draft, check = check,
          revise = hr_node(revise, after = "check", back_to = "check", max_times = max_times,
                           at_limit = at_limit, when = function(x) !flow_done(done, x)),
          result = hr_node(hr_step("result", function(input, ctx) {
            # By `[[`, which does not match part of a name.
            if ("revise" %in% names(ctx$results)) ctx$results[["revise"]] else ctx$results[["draft"]]
          }), after = "check"),
          name = name, ...)
}

#' @noRd
flow_done <- function(done, x) {
  yes <- done(x)
  if (!isTRUE(yes) && !isFALSE(yes)) gr_abort("`done` must return TRUE or FALSE.", class = "hr_bad_flow")
  yes
}

#' @rdname hr_flow_patterns
#' @export
hr_flow_route <- function(choose, routes, name, ...) {
  flow_named(routes, "routes", "choose")
  known <- names(routes)
  nodes <- lapply(stats::setNames(nm = known), function(r) {
    hr_node(routes[[r]], after = "choose", input = "item",
            when = function(x) flow_route_name(x, known) == r)
  })
  do.call(hr_flow, c(list(choose = choose), nodes, list(name = name, ...)))
}

#' The route a choice names: a string, or the text of an agent's reply.
#' @noRd
flow_route_name <- function(x, known) {
  got <- trimws(flow_text(x))
  # As it is written first, so routes that differ only in case stay apart.
  hit <- which(known == got)
  if (!length(hit)) hit <- which(fold_answer_case(known) == fold_answer_case(got))
  if (length(hit) != 1L) {
    gr_abort(sprintf("`choose` returned '%s', which is %s. The routes are: %s.",
                     substr(got, 1L, 80L), if (length(hit)) "more than one route" else "not a route", paste(known, collapse = ", ")), class = "hr_flow_no_route")
  }
  known[hit]
}

#' @rdname hr_flow_patterns
#' @export
hr_flow_split <- function(parts, merge, name, ..., split = NULL) {
  flow_named(parts, "parts", c("split", "merge"))
  first <- if (is.null(split)) character(0) else "split"
  nodes <- lapply(parts, function(s) hr_node(s, after = first))
  joined <- hr_node(merge, after = names(parts))
  # A list by name for one part too.
  joined$named <- TRUE
  do.call(hr_flow, c(if (!is.null(split)) list(split = split), nodes,
                     list(merge = joined, name = name, ...)))
}

#' @rdname hr_flow_patterns
#' @export
hr_flow_vote <- function(voters, name, ...) {
  flow_named(voters, "voters", "count")
  if (length(voters) < 2L) gr_abort("A vote needs two voters or more.", class = c("hr_bad_flow", "gr_bad_setting"))
  nodes <- lapply(voters, function(s) hr_node(s, after = character(0)))
  count <- hr_step("count", function(input, ctx) flow_count(input))
  do.call(hr_flow, c(nodes, list(count = hr_node(count, after = names(voters)), name = name, ...)))
}

#' Count votes. The answer is shown as the first voter who gave it wrote it.
#' @noRd
flow_count <- function(input) {
  said <- trimws(vapply(input, flow_text, ""))
  # Not tolower(), which in a C locale lowers A to Z alone.
  key <- fold_answer_case(said)
  votes <- vapply(split(key, factor(key, unique(key))), length, 0L)
  names(votes) <- said[!duplicated(key)]
  top <- votes == max(votes)
  list(answer = if (sum(top) == 1L) names(votes)[top] else NA_character_, votes = votes,
       share = max(votes) / length(said))
}

#' The text of what a step returned: its `text`, or the value itself. A whole
#' number is written digit for digit, so 100000 and "100000" are one answer.
#' @noRd
flow_text <- function(x) {
  if (is.list(x)) x <- x[["text"]]
  x <- plain_int64(x)
  if (!is.atomic(x) || length(x) != 1L || is.na(x)) {
    gr_abort("A choice or a vote must be one value, or a list with one `text`.", class = "hr_bad_flow")
  }
  split_id_text(x)
}

#' Check a named list of steps against the names a pattern uses itself.
#' @noRd
flow_named <- function(steps, arg, taken) {
  nms <- names(steps)
  ok <- is.list(steps) && length(steps) && !is.null(nms) && all(nzchar(nms)) && !anyDuplicated(nms) &&
    all(vapply(steps, inherits, NA, "hr_step"))
  if (!ok) gr_abort(sprintf("`%s` must be a list of steps, each with a name of its own.", arg),
                    class = c("hr_bad_flow", "gr_bad_setting"))
  if (any(nms %in% taken)) {
    gr_abort(sprintf("`%s` cannot have a step named '%s': the flow has one.", arg, intersect(nms, taken)[1]),
             class = c("hr_bad_flow", "gr_bad_setting"))
  }
  invisible(steps)
}
