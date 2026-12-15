# doc-read-route-calibrate.R: measure where whole-document reading stops
# paying, per model, on a reading set.
#
# Auto routing reads a document whole ("fast") below a fixed cut-off and in
# pieces above it. Where whole reading stops paying depends on the model, so
# the cut-off is measured per model rather than fixed. This runs
# the routes over the reading set, groups the documents by length, and
# proposes the largest length at which whole-document reading is still as
# accurate as the best route that reads in pieces. It proposes and changes
# nothing: a person applies the cut-off, or does not.

#' Measure where whole-document reading stops paying, per model
#'
#' `gr_route_calibrate()` runs the reading routes over a reading set with
#' [hr_experiment()], groups the documents by length into buckets, and
#' proposes a per-model cut-off for automatic routing: the longest document
#' at which `"stuff"` (the whole document in one request) is, in every
#' bucket up to it, within `tolerance` of the most accurate route that reads
#' in pieces. It proposes and applies nothing; the result says how to apply
#' the cut-off with [hr_options()].
#'
#' The runs are paid model requests, so the run is capped: `max_usd` for
#' the whole calibration and `run_usd` for each run. Each cell of the table
#' is one route on one length bucket, and a bucket with few questions says
#' little: a warning of class `gr_route_small_sample` names any cell with
#' fewer than 10 scored runs. The answers are scored with
#' [gr_scorer_answer()] by [gr_experiment_runner()].
#'
#' @param set A [gr_reading_set()].
#' @param root The folder the set's documents are under.
#' @param client The client to read with. Its model is the one calibrated
#'   unless `model` is given.
#' @param dir The folder for the experiment's runs. A calibration stopped
#'   part way picks up where it stopped when run again with the same `dir`.
#' @param routes The readers to compare. `"stuff"` must be one of them.
#' @param buckets Increasing document lengths, in tokens, that bound the
#'   buckets, from 0 to `Inf`.
#' @param seeds The seeds each route runs each question with.
#' @param max_usd The most the whole calibration may spend, in US dollars.
#' @param run_usd The most one run may spend, in US dollars.
#' @param tolerance How far below the best piecewise route `"stuff"` may
#'   score, as a share of questions, and still count as good enough.
#' @param model The model to read with, or `NULL` for the client's.
#' @return An object of class `gr_route_calibration`, a list with:
#'   \describe{
#'     \item{`table`}{One row per bucket and route: `bucket`, `route`,
#'       `documents`, `runs` (scored runs), `accuracy`, `mean_usd` and
#'       `max_tokens` (the longest document in the bucket).}
#'     \item{`proposal`}{A list with `model`, `cutoff` (tokens; 0 when
#'       whole-document reading was not good enough in the shortest bucket),
#'       `above` (the most accurate route above the cut-off, or `NA` when no
#'       bucket lies above it), `tolerance` and `apply`, the [hr_options()]
#'       call that would set it.}
#'     \item{`experiment`}{The [hr_experiment()] result.}
#'     \item{`set`}{The set's name and version.}
#'   }
#' @seealso [gr_reading_set()], [hr_options()] (`auto_max_tokens`,
#'   `auto_threshold`), [hr_probe_window()]
#' @family reading functions
#' @export
#' @examplesIf FALSE
#' set <- gr_reading_set_read("reading-v1-e7f5a0eb5247.json")
#' cal <- gr_route_calibrate(set, "docs", hr_client("anthropic"), dir = "route-cal",
#'                           max_usd = 5)
#' cal
gr_route_calibrate <- function(set, root, client, dir,
                               routes = c("stuff", "retrieve", "map_reduce"),
                               buckets = c(0, 4000, 16000, 64000, Inf), seeds = 1L,
                               max_usd = 5, run_usd = 0.5, tolerance = 0.05, model = NULL) {
  if (!inherits(set, "gr_reading_set")) {
    gr_abort("`set` must be a gr_reading_set.", class = "gr_bad_setting")
  }
  if (!is.character(routes) || anyNA(routes) || !"stuff" %in% routes || length(routes) < 2L ||
      anyDuplicated(routes)) {
    gr_abort("`routes` must name distinct readers, `\"stuff\"` and at least one other.",
             class = "gr_bad_setting")
  }
  unknown <- setdiff(routes, gr_readers()$name)
  if (length(unknown)) {
    gr_abort(sprintf("Unknown reader(s) in `routes`: %s.", paste(unknown, collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (!is.numeric(buckets) || length(buckets) < 2L || anyNA(buckets) || buckets[1] != 0 ||
      is.unsorted(buckets, strictly = TRUE) || !is.infinite(buckets[length(buckets)])) {
    gr_abort("`buckets` must be increasing token lengths from 0 to Inf.", class = "gr_bad_setting")
  }
  if (!is.numeric(max_usd) || length(max_usd) != 1L || is.na(max_usd) || max_usd <= 0 ||
      !is.finite(max_usd)) {
    gr_abort("`max_usd` must be one positive, finite number of US dollars.",
             class = "gr_bad_setting")
  }
  if (!is.numeric(tolerance) || length(tolerance) != 1L || is.na(tolerance) ||
      tolerance < 0 || tolerance >= 1) {
    gr_abort("`tolerance` must be a number in [0, 1).", class = "gr_bad_setting")
  }
  model <- model %||% as_chr1(client[["model", exact = TRUE]], hr_options("model"))
  tasks <- gr_reading_tasks(set, root)
  docs <- unique(vapply(tasks, function(t) t$document, character(1)))
  lengths <- vapply(docs, function(p) {
    as.numeric(quiet_ingest(p)$stats$tokens)
  }, numeric(1))
  task_tokens <- unname(lengths[vapply(tasks, function(t) t$document, character(1))])
  names(task_tokens) <- names(tasks)

  settings <- list(model = model)
  arms <- stats::setNames(lapply(routes, function(r) gr_arm(r, settings = settings, name = r)),
                          routes)
  res <- hr_experiment(arms, tasks, gr_experiment_runner(client, max_usd = run_usd), dir,
                       seeds = seeds, max_usd = max_usd)
  table <- route_calibration_table(as.data.frame(res), task_tokens, buckets)
  small <- table[table$runs < 10L, , drop = FALSE]
  if (nrow(small)) {
    gr_warn(sprintf(paste0("%d cell(s) of the calibration have fewer than 10 scored runs ",
                           "(for example %s on %s): the proposal there rests on little."),
                    nrow(small), small$route[1], small$bucket[1]),
            class = "gr_route_small_sample")
  }
  structure(list(table = table,
                 proposal = route_proposal(table, model, tolerance),
                 experiment = res,
                 set = list(name = set$name, version = set$version)),
            class = "gr_route_calibration")
}

#' Ingest a document for its length only, without its messages.
#' @noRd
quiet_ingest <- function(path) {
  suppressMessages(suppressWarnings(gr_ingest(path)))
}

#' The calibration table: per bucket and route, the scored runs and their
#' accuracy and mean cost.
#' @noRd
route_calibration_table <- function(runs, task_tokens, buckets) {
  runs$tokens <- unname(task_tokens[as.character(runs$task)])
  runs$bucket <- as.character(cut(runs$tokens, buckets, right = TRUE, include.lowest = TRUE,
                                  dig.lab = 10))
  levels <- levels(cut(numeric(0), buckets, right = TRUE, include.lowest = TRUE, dig.lab = 10))
  rows <- list()
  for (b in levels) for (r in unique(as.character(runs$arm))) {
    cell <- runs[runs$bucket %in% b & runs$arm == r, , drop = FALSE]
    if (!nrow(cell)) next
    scored <- cell[!is.na(cell$correct), , drop = FALSE]
    rows[[length(rows) + 1L]] <- data.frame(
      bucket = b, route = r, documents = length(unique(cell$tokens)), runs = nrow(scored),
      accuracy = if (nrow(scored)) mean(as.logical(scored$correct)) else NA_real_,
      mean_usd = mean(as.numeric(cell$spent_usd), na.rm = TRUE),
      max_tokens = max(cell$tokens), stringsAsFactors = FALSE)
  }
  out <- if (length(rows)) do.call(rbind, rows) else
    data.frame(bucket = character(0), route = character(0), documents = integer(0),
               runs = integer(0), accuracy = numeric(0), mean_usd = numeric(0),
               max_tokens = numeric(0), stringsAsFactors = FALSE)
  out$bucket_order <- match(out$bucket, levels)
  out <- out[order(out$bucket_order, out$route), , drop = FALSE]
  out$bucket_order <- NULL
  rownames(out) <- NULL
  out
}

#' The proposed cut-off: the longest document of the last bucket, counted
#' from the shortest, in which stuff stays within `tolerance` of the best
#' other route, with no bucket before it failing.
#' @noRd
route_proposal <- function(table, model, tolerance) {
  buckets <- unique(table$bucket)
  cutoff <- 0
  last_ok <- 0L
  for (i in seq_along(buckets)) {
    cell <- table[table$bucket == buckets[i], , drop = FALSE]
    stuff <- cell$accuracy[cell$route == "stuff"]
    other <- cell$accuracy[cell$route != "stuff"]
    if (!length(stuff) || is.na(stuff) || !length(other) || all(is.na(other))) break
    if (stuff < max(other, na.rm = TRUE) - tolerance) break
    cutoff <- max(cell$max_tokens)
    last_ok <- i
  }
  rest <- table[table$bucket %in% buckets[-seq_len(last_ok)] & table$route != "stuff", ,
                drop = FALSE]
  above <- if (nrow(rest) && any(!is.na(rest$accuracy))) {
    acc <- tapply(rest$accuracy * rest$runs, rest$route, sum, na.rm = TRUE) /
      tapply(rest$runs, rest$route, sum)
    names(acc)[which.max(acc)]
  } else NA_character_
  list(model = model, cutoff = cutoff, above = above, tolerance = tolerance,
       apply = sprintf("hr_options(auto_threshold = \"fixed\", auto_max_tokens = %dL)",
                       as.integer(cutoff)))
}

#' @export
print.gr_route_calibration <- function(x, ...) {
  p <- x$proposal
  cat(sprintf("<gr_route_calibration> %s on %s (%s)\n", p$model, x$set$name, x$set$version))
  tab <- x$table
  tab$accuracy <- round(tab$accuracy, 3)
  tab$mean_usd <- signif(tab$mean_usd, 3)
  print(tab, row.names = FALSE)
  cat(sprintf("Proposed cut-off: %s tokens%s. Nothing is applied; to apply it:\n  %s\n",
              format(p$cutoff, big.mark = ","),
              if (!is.na(p$above)) sprintf(", %s above it", p$above) else "", p$apply))
  invisible(x)
}
