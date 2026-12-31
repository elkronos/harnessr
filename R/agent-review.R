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
#' model found and the check did not. A tag the task already had, such as one
#' from [ag_mine_tasks()], is taken off when its names are written in, or when
#' neither the check nor the model finds an unstated name. A model's findings never change a
#' prompt: they are not checked against the code, so a person reads them.
#' [hr_findings()] reports tagged tasks apart.
#'
#' A task without `source$solution` (a toy task) is not checked.
#'
#' The model review sends a task's hidden tests whole when they fit the
#' model's context window, after the prompt and `max_output` tokens for the
#' reply. Tests that do not fit are cut, and the row says so: `tests_cut` is
#' `TRUE`, and `tests_chars_sent` of `tests_chars` characters were read. A
#' review of cut tests that found nothing is not a clean review: the part
#' the model never saw was not checked. `print()` counts those reviews.
#'
#' @param set An [ag_task_set()], usually from [ag_mine_tasks()].
#' @param repo The repository its tasks run on.
#' @param apply `"none"` (the default) to report only, `"tag"` or `"state"`.
#' @param client A client for the model review, or `NULL` (the default) for
#'   none. Nothing is sent to a model without one.
#' @param model The model for the review.
#' @param max_usd The most the review may spend, in US dollars.
#' @param name The name of the returned set.
#' @param max_test_tokens The most tokens of a task's hidden tests the model
#'   review sends, counted with [hr_count_tokens()]. `NULL` (the default)
#'   sends what the model's window leaves, from [hr_budget()]. A number
#'   sends at most that many, and never more than the window leaves.
#'   Earlier versions cut at 40,000 characters, about 10,000 tokens.
#' @param max_output The most tokens a review's reply may have. The default
#'   is 4000.
#' @return A list of class `ag_task_review` with `review`, a data frame with
#'   one row per task (`id`, `interface_checked`, whether the repository
#'   and solution were available to compare, `unstated`, the names the interface check found
#'   unstated, joined with `"; "`, `model_findings`, the model's items as
#'   `kind: detail` joined with `"; "`, `""` when the review found nothing,
#'   and `NA` when there was no review; `review_error`, `NA` or why a review
#'   is missing, such as a failed call or a request the secret guard
#'   (`hr_options(secret_guard = TRUE)`) held back; `tags`, the tags given; `tests_cut`,
#'   `TRUE` when the model read only part of the hidden tests, `FALSE` when
#'   it read them all and `NA` when no review was read; and `tests_chars`
#'   and `tests_chars_sent`, the characters of hidden tests the task has and
#'   the model was sent, `NA` when nothing was sent), `set`, the set with
#'   `apply` applied, `spent_usd` (`NA` when the model has no registered
#'   price, so the cost is not known) and `stopped`, `TRUE` when the cap
#'   or another limit stopped the review early (`review_error` says which).
#'   `decided_by` names what judged the prompts: the rule
#'   `ag_task_interface`, and the model when one was asked.
#' @seealso [ag_mine_tasks()], [hr_findings()],
#'   `vignette("experiments")`, section "Task sets"
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' writeLines("g <- function(x) 2 * x", file.path(repo, "R", "b.R"))
#' writeLines("test_that('g doubles', expect_equal(g(2), 4))",
#'            file.path(repo, "tests", "testthat", "test-b.R"))
#' git("add", "-A")
#' git("commit", "--quiet", "--no-verify", "-m", "Add a function that doubles")
#' set <- ag_mine_tasks(repo, "mine")
#'
#' # The tests call g(), a name the task never states.
#' ag_task_set_review(set, repo)$review[, c("id", "unstated")]
#' fixed <- ag_task_set_review(set, repo, apply = "state")$set
ag_task_set_review <- function(set, repo, apply = c("none", "tag", "state"), client = NULL,
                               model = NULL, max_usd = 1, name = set$name,
                               max_test_tokens = NULL, max_output = 4000L) {
  ag_plain_args()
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
  whole <- function(x) is.numeric(x) && length(x) == 1L && !is.na(x) && is.finite(x) &&
    x >= 1 && x == floor(x)
  if (!is.null(max_test_tokens) && !whole(max_test_tokens)) {
    ag_abort("`max_test_tokens` must be NULL or a whole number of tokens, 1 or more.",
             "gr_bad_setting")
  }
  if (!whole(max_output)) {
    ag_abort("`max_output` must be a whole number of tokens, 1 or more.", "gr_bad_setting")
  }
  # No request here is a closing one, so none of the limit is held back for one.
  gov <- hr_governor(max_cost_usd = max_usd, reserve_usd = 0)
  attr(gov, "set_by") <- c(max_cost_usd = "`max_usd` of ag_task_set_review()")
  trace <- if (!is.null(client)) hr_trace(governor = gov, purpose = "task prompt review")
  rows <- list()
  specs <- set$specs
  stopped <- FALSE
  not_sent <- "not sent: the cap was reached"
  for (i in seq_along(specs)) {
    s <- specs[[i]]
    found <- if (!is.null(s$source$solution)) ag_task_interface(s, repo) else NULL
    unstated <- ag_interface_unstated(found, s$prompt)
    items <- NULL
    error <- NA_character_
    chars <- c(NA_integer_, NA_integer_)
    if (!is.null(client) && !stopped) {
      got <- ag_review_call(client, model, s, found, trace, max_test_tokens, max_output)
      items <- got$items
      error <- got$error
      chars <- got$chars
      if (isTRUE(trace$budget_stop)) {
        stopped <- TRUE
        items <- NULL
        # Not every refusal is for the cap: the model may not be an allowed one.
        why <- if (length(trace$refusals)) trace$refusals[[length(trace$refusals)]]$message
        if (!identical(trace$stop_reason, "cost") && ag_is_string(why)) {
          not_sent <- paste("not sent:", why)
        }
        error <- not_sent
        chars <- c(NA_integer_, NA_integer_)
      }
    } else if (!is.null(client)) {
      error <- not_sent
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
    # The tag the task came with goes once its names are stated, or when neither
    # the check nor a model finds one missing. Without a model it stays: a model
    # may have found the name it is for.
    settled <- length(unstated$all) || (!is.null(found) && !is.null(client) && is.na(error))
    if (identical(apply, "state") && settled && "unstated_names" %in% unlist(s$tags) &&
        !"unstated_names" %in% tags) {
      kept <- setdiff(as.character(unlist(s$tags)), "unstated_names")
      s$tags <- if (length(kept)) kept
    }
    tags <- sort(unique(tags[!is.na(tags)]), method = "radix")
    if (!identical(apply, "none") && length(tags)) s$tags <- sort(unique(c(s$tags, tags)),
                                                                   method = "radix")
    specs[[i]] <- s
    rows[[i]] <- data.frame(
      id = s$id, interface_checked = !is.null(found),
      unstated = paste(unstated$all, collapse = "; "),
      # NA when no review was read: none asked for, the call failed, or the
      # cap stopped it. "" is a review that found nothing.
      model_findings = if (is.null(client) || !is.na(error)) NA_character_ else
        paste(vapply(items, function(x) paste0(x$kind, ": ", x$detail), ""), collapse = "; "),
      review_error = error, tags = paste(tags, collapse = ";"),
      # A review of part of the tests is not a review of the tests: the row
      # says how much the model read. NA when no review was read.
      tests_cut = if (is.null(client) || !is.na(error)) NA else chars[2] < chars[1],
      tests_chars = chars[1], tests_chars_sent = chars[2], stringsAsFactors = FALSE)
  }
  # NA as soon as one request's cost is not known: a sum of the rest would
  # pass for the whole. A mock or a replay costs nothing, priced or not.
  spent <- if (!is.null(trace)) sum(as.numeric(hr_trace_cost(trace)$usd)) else 0
  if (is.na(spent) && ag_offline_client(client)) spent <- 0
  structure(list(review = do.call(rbind, rows), set = ag_task_set(specs, name),
                 spent_usd = spent, stopped = stopped,
                 decided_by = c(list(hr_decider("ag_task_interface", "rule")),
                                if (!is.null(client)) list(hr_decider(model, "model")))),
            class = "ag_task_review")
}

#' @export
print.ag_task_review <- function(x, ...) {
  r <- x$review
  cat(sprintf("<ag_task_review> %d task(s): %d with unstated names", nrow(r),
              sum(nzchar(r$unstated))))
  if (!is.null(r$interface_checked) && any(!r$interface_checked)) {
    cat(sprintf(", %d without an interface check", sum(!r$interface_checked)))
  }
  if (any(!is.na(r$model_findings))) {
    cat(sprintf(", %d with model findings, %s",
                sum(nzchar(r$model_findings) & !is.na(r$model_findings)),
                if (is.na(x$spent_usd)) "cost unknown (a model with no registered price)" else
                  sprintf("%s US dollars spent", ag_usd_text(signif(x$spent_usd, 3)))))
  }
  cat("\n")
  if (isTRUE(x$stopped)) {
    why <- sub("^not sent: ", "", grep("^not sent: ", r$review_error, value = TRUE)[1])
    if (is.na(why) || identical(why, "the cap was reached")) {
      cat("The cap stopped the model review before every task was read.\n")
    } else {
      cat(sprintf("The model review stopped before every task was read: %s\n", why))
    }
  }
  failed <- !is.na(r$review_error) & !startsWith(r$review_error, "not sent")
  if (any(failed)) {
    cat(sprintf("%d review call(s) failed, so those tasks were not reviewed. The first: %s\n",
                sum(failed), substr(r$review_error[failed][1], 1L, 200L)))
  }
  cut <- r$tests_cut %in% TRUE
  if (any(cut)) {
    clean <- cut & !nzchar(r$model_findings)
    cat(sprintf(paste0("%d review(s) read only part of the hidden tests (`tests_cut`), %d of ",
                       "them with no findings: the rest was not checked. Raise ",
                       "`max_test_tokens` or use a model with a larger window. The first: ",
                       "%s, %d of %d characters.\n"),
                sum(cut), sum(clean), r$id[cut][1], r$tests_chars_sent[cut][1],
                r$tests_chars[cut][1]))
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
    # From the top, where the solution's paths start.
    top <- ag_git(c("-C", normalizePath(repo), "rev-parse", "--show-toplevel"))[1]
    ag_git(c("-C", top, "archive", "--format=tar", "-o", tar, s$ref %ag||% "HEAD",
             "--", "R"))
    # R's own reader: a tar program on Windows takes "C:/" for a remote host.
    # It skips the archive's comment header with a warning.
    suppressWarnings(ag_utf8_names(utils::untar(tar, exdir = file.path(dir, "w"), tar = "internal")))
    TRUE
  }, error = function(e) FALSE)
  if (!ok) return(NULL)
  w <- file.path(dir, "w")
  before <- ag_interface_defs(w)
  patch <- file.path(dir, "s.diff")
  writeBin(charToRaw(ag_enc2utf8(s$source$solution)), patch)
  # The copy is not a git repository, and git is not to find one above it, so git
  # apply works on it as a plain patch, relative to the folder it runs in.
  applied <- tryCatch({
    ag_git(c("-C", w, "apply", patch), git_dir = ag_no_git_dir(w))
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
  for (f in ag_list_files(file.path(dir, "R"), "[.][Rr]$", full.names = TRUE)) {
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

#' The functions test code uses: called by name or through `::`/`:::`, used as
#' an operator, or named as a value (`sapply(x, f)`), and the argument names it
#' passes to each. A name the test gives a value or an argument of its own is
#' its own, unless it is called.
#' @noRd
ag_interface_uses <- function(texts) {
  calls <- character(0)
  args <- list()
  for (t in texts) {
    # The parser takes no carriage return in text, only in a file.
    t <- gsub("\r\n", "\n", t, fixed = TRUE)
    pd <- tryCatch(utils::getParseData(parse(text = t, keep.source = TRUE)),
                   error = function(e) NULL)
    if (is.null(pd) || !nrow(pd)) next
    pd <- pd[order(pd$line1, pd$col1), , drop = FALSE]
    calls <- c(calls, pd$text[pd$token %in% c("SYMBOL_FUNCTION_CALL", "SPECIAL")],
               ag_interface_values(pd))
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
  # A name in backticks is the name without them.
  list(calls = unique(gsub("^`|`$", "", calls)), args = args)
}

#' The names test code reads as values, from its parse data in the order of the
#' text: not the fields of a list, nor what the test assigns, loops over or
#' takes as an argument.
#' @noRd
ag_interface_values <- function(pd) {
  pd <- pd[pd$terminal & pd$token != "COMMENT", , drop = FALSE]
  n <- nrow(pd)
  before <- c("", pd$token[-n])
  after <- c(pd$token[-1L], "")
  sym <- pd$token == "SYMBOL" & !before %in% c("'$'", "'@'")
  own <- pd$token == "SYMBOL_FORMALS" |
    (sym & (after %in% c("LEFT_ASSIGN", "EQ_ASSIGN", "IN") | before == "RIGHT_ASSIGN"))
  setdiff(pd$text[sym], pd$text[own])
}

#' Whether a function's name is an operator's (`%in%`).
#' @noRd
ag_interface_operator <- function(x) grepl("^%.*%$", x)

#' Functions as text names them: `f()`, and an operator as it is written.
#' @noRd
ag_interface_label <- function(x) {
  if (length(x)) ifelse(ag_interface_operator(x), x, paste0(x, "()"))
}

#' The names an interface check found that the prompt does not mention.
#' @noRd
ag_interface_unstated <- function(found, prompt) {
  # Named as a whole word: "g" inside "change" does not name g(), and neither
  # does "g.default". Dots with no name after them end a sentence.
  said <- function(x) {
    # An operator's own signs end its name, with or without a space around it.
    if (ag_interface_operator(x)) return(grepl(x, prompt, fixed = TRUE))
    esc <- gsub("([][{}()+*^$|\\\\?.])", "\\\\\\1", x)
    grepl(paste0("(^|[^A-Za-z0-9._])", esc, "(?![A-Za-z0-9_]|[.]+[A-Za-z0-9_])"), prompt,
          perl = TRUE)
  }
  fns <- Filter(Negate(said), found$fns %ag||% character(0))
  args <- list()
  for (fn in names(found$args)) {
    a <- Filter(Negate(said), found$args[[fn]])
    if (length(a)) args[[fn]] <- a
  }
  all <- c(ag_interface_label(fns),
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
    paste(q(ag_interface_label(unstated$fns)), collapse = ", ")),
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

#' The longest start of `text` that counts at most `limit` tokens, cut at a
#' character: list(text, total, sent), the last two in characters. The count
#' is hr_count_tokens(), so it follows the session's tokenizer.
#' @noRd
ag_review_fit <- function(text, limit, model) {
  total <- nchar(text)
  if (hr_count_tokens(text, model) <= limit) return(list(text = text, total = total, sent = total))
  lo <- 0L
  hi <- total
  while (hi - lo > 1L) {
    mid <- (lo + hi) %/% 2L
    if (hr_count_tokens(substr(text, 1L, mid), model) <= limit) lo <- mid else hi <- mid
  }
  list(text = substr(text, 1L, lo), total = total, sent = lo)
}

#' One model review of a task: list(items, error, chars). `items` are what
#' the model lists, each a list with `kind` ("name", "wording" or
#' "behaviour") and `detail`; `error` is NA, or says why there is no review
#' (the call failed, its reply was not the shape asked for, or the prompt
#' left the tests no room); `chars` is the characters of hidden tests the
#' task has and the characters sent. The tests are sent whole when they fit
#' `max_test_tokens`, or what the model's window leaves when that is NULL.
#' @noRd
ag_review_call <- function(client, model, s, found, trace, max_test_tokens = NULL,
                           max_output = 4000L) {
  tests <- s$hidden[grepl("^tests/testthat/.*[.][Rr]$", names(s$hidden))]
  text <- paste(sprintf("--- %s\n%s", names(tests), unlist(tests)), collapse = "\n\n")
  known <- ag_interface_unstated(found, "")$all
  schema <- list(type = "object", additionalProperties = FALSE, required = list("items"),
                 properties = list(items = list(type = "array", items = list(
                   type = "object", additionalProperties = FALSE,
                   required = list("kind", "detail"),
                   properties = list(kind = list(type = "string",
                                                 enum = list("name", "wording", "behaviour")),
                                     detail = list(type = "string"))))))
  sys <- paste(
    "You check coding tasks before they are used to measure a coding agent. The agent",
    "sees only the task's prompt and the repository; hidden tests then decide whether it",
    "passed. List each thing the tests require that a careful developer could not tell",
    "from the prompt and the repository: a name to define or pass (kind \"name\"), exact",
    "wording a message or output must have (kind \"wording\"), or behaviour the prompt",
    "does not ask for (kind \"behaviour\"). Leave out what the prompt states or clearly",
    "implies, and what is ordinary good practice. An empty list is a good answer.")
  head <- paste0(
    "Prompt:\n", s$prompt, "\n\n",
    if (length(known)) paste0("Already found, do not list again: ",
                              paste(known, collapse = ", "), "\n\n"),
    "Hidden tests:\n")
  # What the window leaves the tests: the window less the reply, the two
  # messages around the tests, the schema and the cut note.
  note <- "\n[cut: the tests go on, but only the first %d of %d characters are shown]"
  around <- sum(hr_count_tokens(c(sys, head, sprintf(note, nchar(text), nchar(text)),
                                  as.character(jsonlite::toJSON(schema, auto_unbox = TRUE))),
                                model)) + 64L
  room <- tryCatch(hr_budget(model, reserve_output = max_output, overhead = around)$input,
                   error = function(e) conditionMessage(e))
  if (is.character(room)) {
    return(list(items = NULL, chars = c(nchar(text), NA_integer_),
                error = paste("the prompt leaves the tests no room:", room)))
  }
  fit <- ag_review_fit(text, min(room, max_test_tokens %ag||% room), model)
  chars <- c(fit$total, fit$sent)
  text <- fit$text
  if (fit$sent < fit$total) text <- paste0(text, sprintf(note, fit$sent, fit$total))
  # A task whose request carries a credential is not sent, and does not end the
  # others' reviews. The guard's message names the variable, never its value.
  res <- tryCatch(hr_call(client, list(
    list(role = "system", content = sys),
    list(role = "user", content = paste0(head, text))),
    model = model, schema = schema, schema_name = "review", max_output = max_output,
    trace = trace, label = paste0("task.review.", s$id)),
    hr_secret_outbound = function(e) e)
  if (inherits(res, "hr_secret_outbound")) {
    return(list(items = NULL, chars = c(fit$total, NA_integer_),
                error = paste("the call failed:", conditionMessage(res))))
  }
  if (!isTRUE(res$ok)) {
    return(list(items = NULL, chars = chars,
                error = paste("the call failed:", res$error %ag||% "no reason given")))
  }
  v <- ag_parse_reply(res$text)
  items <- v$items
  if (!is.list(items)) {
    # A reply that ran out of `max_output` is cut JSON; say which limit to raise.
    return(list(items = NULL, chars = chars, error = if (identical(res$finish_reason, "length")) {
      sprintf("the reply was cut at `max_output` (%d tokens) and could not be read",
              as.integer(min(max_output, .Machine$integer.max)))
    } else "the reply was not the list asked for"))
  }
  # An item of another shape is dropped; the rest of the reply still counts.
  list(items = Filter(function(x) is.list(x) && ag_is_string(x$kind) &&
                        x$kind %in% c("name", "wording", "behaviour") && ag_is_string(x$detail),
                      items), error = NA_character_, chars = chars)
}
