# agent-review.R: whether a task's prompt states what its hidden tests need.
#
# A mined task's prompt is a commit message, written for people who already
# knew the change. When the hidden tests call a function or pass an argument
# the commit added and the prompt never names, no model can know the name,
# and the task measures guessing. The interface check finds those names by
# parsing the code at the start and after the commit's own change; a model
# review, when asked for, reads the prompt and the tests for anything else
# the tests demand that the prompt does not say.

#' Check that task prompts state what their hidden tests need
#'
#' `ag_task_set_review()` reads each task of a set and finds what its hidden
#' tests need that its prompt never states, in two ways:
#' \describe{
#'   \item{interface check}{Always, and free: the functions and arguments
#'     the task's solution adds (found by parsing the code under `R/` at the
#'     task's start and after the solution) that the hidden tests use and
#'     the prompt does not name. Code is parsed, never run.}
#'   \item{model review}{Only when `client` is given: a model reads the
#'     prompt and the hidden tests and lists what the tests require that a
#'     careful developer could not tell from the prompt, as names, exact
#'     wording or behaviour. One call per task, under a cap of `max_usd`.}
#' }
#'
#' With `apply = "tag"`, a task with an unstated name is tagged
#' `"unstated_names"`, and model findings tag `"unstated_names"`,
#' `"exact_wording"` or `"unstated_behaviour"`. With `apply = "state"`, the
#' names the interface check found are written into the prompt instead (a
#' sentence before the closing one), and the tag stays only for names the
#' model found and the check did not. A model's findings never change a
#' prompt: they are not checked against the code, so a person reads them.
#' [hr_findings()] reports tagged tasks apart.
#'
#' A task without `source$solution` (a toy task) is not checked.
#'
#' @param set An [ag_task_set()], usually from [ag_mine_tasks()].
#' @param repo The repository its tasks run on.
#' @param apply `"none"` (the default) to report only, `"tag"` or `"state"`.
#' @param client A client for the model review, or `NULL` (the default) for
#'   none. Nothing is sent to a model without one.
#' @param model The model for the review.
#' @param max_usd The most the review may spend, in US dollars.
#' @param name The name of the returned set.
#' @return A list of class `ag_task_review` with `review`, a data frame with
#'   one row per task (`id`, `unstated`, the names the interface check found
#'   unstated, joined with `"; "`, `model_findings`, the model's items as
#'   `kind: detail` joined with `"; "`, `""` when the review found nothing,
#'   and `NA` when there was no review; `review_error`, `NA` or why a review
#'   is missing, such as a failed call; and `tags`, the tags given), `set`, the set with `apply` applied, `spent_usd` and
#'   `stopped`, `TRUE` when the cap stopped the review early.
#' @seealso [ag_mine_tasks()], [hr_findings()]
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' set <- ag_task_set_read("dev/agent-tasks/mine-0123456789ab.json")
#' r <- ag_task_set_review(set, ".")
#' r$review[nzchar(r$review$unstated), ]
#' fixed <- ag_task_set_review(set, ".", apply = "state")$set
#' }
ag_task_set_review <- function(set, repo, apply = c("none", "tag", "state"), client = NULL,
                               model = NULL, max_usd = 1, name = set$name) {
  if (!inherits(set, "ag_task_set")) ag_abort("`set` must come from ag_task_set().",
                                               "gr_bad_setting")
  apply <- match.arg(apply)
  if (!ag_is_string(repo) || !dir.exists(repo)) {
    ag_abort("`repo` must be a folder inside a git repository.", "gr_bad_setting")
  }
  if (!is.numeric(max_usd) || length(max_usd) != 1L || is.na(max_usd) || max_usd <= 0) {
    ag_abort("`max_usd` must be a positive number of US dollars.", "gr_bad_setting")
  }
  if (!is.null(client) && !ag_is_string(model)) {
    ag_abort("Give `model` for the model review.", "gr_bad_setting")
  }
  trace <- if (!is.null(client)) hr_trace(governor = hr_governor(max_cost_usd = max_usd),
                                          purpose = "task prompt review")
  rows <- list()
  specs <- set$specs
  stopped <- FALSE
  for (i in seq_along(specs)) {
    s <- specs[[i]]
    found <- if (!is.null(s$source$solution)) ag_task_interface(s, repo) else NULL
    unstated <- ag_interface_unstated(found, s$prompt)
    items <- NULL
    error <- NA_character_
    if (!is.null(client) && !stopped) {
      got <- ag_review_call(client, model, s, found, trace)
      items <- got$items
      error <- got$error
      if (isTRUE(trace$budget_stop)) {
        stopped <- TRUE
        items <- NULL
        error <- "not sent: the cap was reached"
      }
    }
    tags <- character(0)
    if (length(items)) {
      kinds <- vapply(items, function(x) x$kind, "")
      tags <- c(tags, unname(c(name = "unstated_names", wording = "exact_wording",
                                behaviour = "unstated_behaviour")[kinds]))
    }
    if (length(unstated$all)) {
      if (identical(apply, "state")) {
        s$prompt <- ag_interface_state(s$prompt, unstated)
        model_names <- length(items) && any(vapply(items, function(x) x$kind, "") == "name")
        if (!model_names) tags <- setdiff(tags, "unstated_names")
      } else {
        tags <- c(tags, "unstated_names")
      }
    }
    tags <- sort(unique(tags[!is.na(tags)]), method = "radix")
    if (!identical(apply, "none") && length(tags)) s$tags <- sort(unique(c(s$tags, tags)),
                                                                   method = "radix")
    specs[[i]] <- s
    rows[[i]] <- data.frame(
      id = s$id, unstated = paste(unstated$all, collapse = "; "),
      # NA when no review was read: none asked for, the call failed, or the
      # cap stopped it. "" is a review that found nothing.
      model_findings = if (is.null(client) || !is.na(error)) NA_character_ else
        paste(vapply(items, function(x) paste0(x$kind, ": ", x$detail), ""), collapse = "; "),
      review_error = error, tags = paste(tags, collapse = ";"), stringsAsFactors = FALSE)
  }
  spent <- if (!is.null(trace)) sum(hr_trace_cost(trace)$usd, na.rm = TRUE) else 0
  structure(list(review = do.call(rbind, rows), set = ag_task_set(specs, name),
                 spent_usd = spent, stopped = stopped), class = "ag_task_review")
}

#' @export
print.ag_task_review <- function(x, ...) {
  r <- x$review
  cat(sprintf("<ag_task_review> %d task(s): %d with unstated names", nrow(r),
              sum(nzchar(r$unstated))))
  if (any(!is.na(r$model_findings))) {
    cat(sprintf(", %d with model findings, %s US dollars spent",
                sum(nzchar(r$model_findings) & !is.na(r$model_findings)),
                format(signif(x$spent_usd, 3))))
  }
  cat("\n")
  if (isTRUE(x$stopped)) cat("The cap stopped the model review before every task was read.\n")
  failed <- !is.na(r$review_error) & !startsWith(r$review_error, "not sent")
  if (any(failed)) {
    cat(sprintf("%d review call(s) failed, so those tasks were not reviewed. The first: %s\n",
                sum(failed), substr(r$review_error[failed][1], 1L, 200L)))
  }
  show <- r[nzchar(r$unstated) | (nzchar(r$model_findings) & !is.na(r$model_findings)), ,
            drop = FALSE]
  for (i in seq_len(min(nrow(show), 10L))) {
    cat(sprintf("  %-22s %s\n", show$id[i], substr(paste(c(
      if (nzchar(show$unstated[i])) paste("unstated:", show$unstated[i]),
      if (!is.na(show$model_findings[i]) && nzchar(show$model_findings[i]))
        paste("model:", show$model_findings[i])), collapse = " | "), 1L, 110L)))
  }
  if (nrow(show) > 10L) cat(sprintf("  ... and %d more\n", nrow(show) - 10L))
  invisible(x)
}

#' The functions and arguments a task's solution adds that its hidden tests
#' use: list(fns = names, args = list(fn = new argument names)). The code
#' under R/ is read at the task's start (git archive) and again with the
#' solution applied, and only parsed.
#' @noRd
ag_task_interface <- function(s, repo) {
  dir <- tempfile("ag-iface-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  tar <- file.path(dir, "r.tar")
  ok <- tryCatch({
    ag_git(c("-C", normalizePath(repo), "archive", "--format=tar", "-o", tar, s$ref %ag||% "HEAD",
             "--", "R"))
    utils::untar(tar, exdir = file.path(dir, "w"))
    TRUE
  }, error = function(e) FALSE)
  if (!ok) return(NULL)
  w <- file.path(dir, "w")
  before <- ag_interface_defs(w)
  patch <- file.path(dir, "s.diff")
  writeBin(charToRaw(enc2utf8(s$source$solution)), patch)
  # The copy is not a git repository, so git apply works on it as a plain
  # patch, relative to the folder it runs in.
  applied <- tryCatch({
    ag_git(c("-C", w, "apply", patch))
    TRUE
  }, error = function(e) FALSE)
  if (!applied) return(NULL)
  after <- ag_interface_defs(w)
  tests <- s$hidden[grepl("^tests/testthat/.*[.][Rr]$", names(s$hidden))]
  u <- ag_interface_uses(tests)
  fns <- setdiff(intersect(u$calls, names(after)), names(before))
  args <- list()
  for (fn in intersect(names(u$args), intersect(names(before), names(after)))) {
    a <- setdiff(intersect(u$args[[fn]], after[[fn]]), before[[fn]])
    if (length(a)) args[[fn]] <- sort(a, method = "radix")
  }
  if (length(args)) args <- args[sort(names(args), method = "radix")]
  list(fns = sort(as.character(fns), method = "radix"), args = args)
}

#' Every top-level function definition under dir/R: a named list of each
#' function's argument names.
#' @noRd
ag_interface_defs <- function(dir) {
  out <- list()
  for (f in list.files(file.path(dir, "R"), "[.][Rr]$", full.names = TRUE)) {
    ex <- tryCatch(parse(f, keep.source = FALSE, encoding = "UTF-8"), error = function(e) NULL)
    for (e in ex) {
      if (is.call(e) && as.character(e[[1]])[1] %in% c("<-", "=") && is.name(e[[2]]) &&
          is.call(e[[3]]) && identical(e[[3]][[1]], as.name("function"))) {
        out[[as.character(e[[2]])]] <- names(e[[3]][[2]]) %ag||% character(0)
      }
    }
  }
  out
}

#' The functions test code calls, by name or through `::`/`:::`, and the
#' argument names it passes to each.
#' @noRd
ag_interface_uses <- function(texts) {
  calls <- character(0)
  args <- list()
  for (t in texts) {
    pd <- tryCatch(utils::getParseData(parse(text = t, keep.source = TRUE)),
                   error = function(e) NULL)
    if (is.null(pd) || !nrow(pd)) next
    pd <- pd[order(pd$line1, pd$col1), , drop = FALSE]
    calls <- c(calls, pd$text[pd$token == "SYMBOL_FUNCTION_CALL"])
    # pkg:::f, used without a call (f <- pkg:::f) or as a value.
    ns <- which(pd$token %in% c("NS_GET", "NS_GET_INT"))
    nxt <- ns + 1L
    nxt <- nxt[nxt <= nrow(pd)]
    calls <- c(calls, pd$text[nxt][pd$token[nxt] %in% c("SYMBOL", "SYMBOL_FUNCTION_CALL")])
    for (i in which(pd$token == "SYMBOL_SUB")) {
      call_expr <- pd$parent[i]
      fn_expr <- pd$id[pd$parent == call_expr & pd$token == "expr"][1]
      fn <- pd$text[pd$parent %in% fn_expr & pd$token == "SYMBOL_FUNCTION_CALL"]
      if (!length(fn)) {
        # pkg::f(arg = ): the name sits one level further down.
        inner <- pd$id[pd$parent %in% fn_expr]
        fn <- pd$text[pd$id %in% inner & pd$token == "SYMBOL_FUNCTION_CALL"]
      }
      if (length(fn)) args[[fn[1]]] <- unique(c(args[[fn[1]]], pd$text[i]))
    }
  }
  list(calls = unique(calls), args = args)
}

#' The names an interface check found that the prompt does not mention.
#' @noRd
ag_interface_unstated <- function(found, prompt) {
  # Named as a whole word: "g" inside "change" does not name g().
  said <- function(x) {
    esc <- gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", x)
    grepl(paste0("(^|[^A-Za-z0-9._])", esc, "($|[^A-Za-z0-9._])"), prompt, perl = TRUE)
  }
  fns <- Filter(Negate(said), found$fns %ag||% character(0))
  args <- list()
  for (fn in names(found$args)) {
    a <- Filter(Negate(said), found$args[[fn]])
    if (length(a)) args[[fn]] <- a
  }
  all <- c(if (length(fns)) paste0(fns, "()"),
           unlist(lapply(names(args), function(fn) paste0(fn, "(", args[[fn]], " = )"))))
  list(fns = fns, args = args, all = all)
}

#' A prompt with a sentence naming the functions and arguments its tests use,
#' put before the closing sentence of a mined prompt or at the end.
#' @noRd
ag_interface_state <- function(prompt, unstated) {
  q <- function(x) paste0("`", x, "`")
  parts <- c(if (length(unstated$fns)) paste0(
    if (length(unstated$fns) == 1L) "the function " else "the functions ",
    paste(q(paste0(unstated$fns, "()")), collapse = ", ")),
    vapply(names(unstated$args), function(fn) paste0(
      if (length(unstated$args[[fn]]) == 1L) "the argument " else "the arguments ",
      paste(q(unstated$args[[fn]]), collapse = ", "), " of ", q(paste0(fn, "()"))), ""))
  sentence <- paste0("The tests use names that do not exist yet; use them exactly: ",
                     paste(parts, collapse = "; "), ".")
  close <- "\n\nMake this change in the code under R/."
  at <- regexpr(close, prompt, fixed = TRUE)
  if (at > 0L) {
    paste0(substr(prompt, 1L, at - 1L), "\n\n", sentence, substr(prompt, at, nchar(prompt)))
  } else paste0(prompt, "\n\n", sentence)
}

#' One model review of a task: list(items, error). `items` are what the
#' model lists, each a list with `kind` ("name", "wording" or "behaviour")
#' and `detail`; `error` is NA, or says why there is no review (the call
#' failed, or its reply was not the shape asked for).
#' @noRd
ag_review_call <- function(client, model, s, found, trace) {
  tests <- s$hidden[grepl("^tests/testthat/.*[.][Rr]$", names(s$hidden))]
  text <- paste(sprintf("--- %s\n%s", names(tests), unlist(tests)), collapse = "\n\n")
  if (nchar(text) > 40000L) text <- paste0(substr(text, 1L, 40000L), "\n[cut]")
  known <- ag_interface_unstated(found, "")$all
  schema <- list(type = "object", additionalProperties = FALSE, required = list("items"),
                 properties = list(items = list(type = "array", items = list(
                   type = "object", additionalProperties = FALSE,
                   required = list("kind", "detail"),
                   properties = list(kind = list(type = "string",
                                                 enum = list("name", "wording", "behaviour")),
                                     detail = list(type = "string"))))))
  res <- hr_call(client, list(
    list(role = "system", content = paste(
      "You check coding tasks before they are used to measure a coding agent. The agent",
      "sees only the task's prompt and the repository; hidden tests then decide whether it",
      "passed. List each thing the tests require that a careful developer could not tell",
      "from the prompt and the repository: a name to define or pass (kind \"name\"), exact",
      "wording a message or output must have (kind \"wording\"), or behaviour the prompt",
      "does not ask for (kind \"behaviour\"). Leave out what the prompt states or clearly",
      "implies, and what is ordinary good practice. An empty list is a good answer.")),
    list(role = "user", content = paste0(
      "Prompt:\n", s$prompt, "\n\n",
      if (length(known)) paste0("Already found, do not list again: ",
                                paste(known, collapse = ", "), "\n\n"),
      "Hidden tests:\n", text))),
    model = model, schema = schema, schema_name = "review", max_output = 4000L,
    trace = trace, label = paste0("task.review.", s$id))
  if (!isTRUE(res$ok)) {
    return(list(items = NULL, error = paste("the call failed:", res$error %ag||% "no reason given")))
  }
  v <- tryCatch(jsonlite::fromJSON(res$text %ag||% "", simplifyVector = FALSE),
                error = function(e) NULL)
  items <- v$items
  if (!is.list(items)) return(list(items = NULL, error = "the reply was not the list asked for"))
  # An item of another shape is dropped; the rest of the reply still counts.
  list(items = Filter(function(x) is.list(x) && ag_is_string(x$kind) &&
                        x$kind %in% c("name", "wording", "behaviour") && ag_is_string(x$detail),
                      items), error = NA_character_)
}
