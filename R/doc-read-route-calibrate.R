# doc-read-route-calibrate.R: measure where whole-document reading stops
# paying, per model, on a reading set.
#
# Auto routing reads a document whole ("fast") below a fixed cut-off and in
# pieces above it. Where whole reading stops paying depends on the model, so
# the cut-off is measured per model rather than fixed. This runs
# the routes over the reading set, groups the documents by length, and
# proposes the largest length at which whole-document reading is still as
# accurate as the best route that reads in pieces. The caller decides
# whether to apply the cut-off.

#' Measure where whole-document reading stops paying, per model
#'
#' `gr_route_calibrate()` runs the reading routes over a reading set with
#' [hr_experiment()], groups the documents by length into buckets, and
#' proposes a per-model cut-off for automatic routing: the longest document
#' at which `"stuff"` (the whole document in one request) is, in every
#' bucket up to it, within `tolerance` of the most accurate route that reads
#' in pieces. The function leaves your settings unchanged. The result
#' shows how to apply a recommendation with [hr_options()].
#'
#' The runs are paid model requests, so the run is capped: `max_usd` for
#' the whole calibration, and `run_usd` and `max_calls` for each run. A run
#' starts only while what is spent so far plus `run_usd` fits `max_usd`, so
#' the calibration ends within its budget (see `reserve_run`). Each
#' cell of the table is one route on one length bucket, and a bucket with
#' few questions says little: a warning of class `gr_route_small_sample`
#' names any cell with fewer than 10 scored runs. The answers are scored
#' with [gr_scorer_answer()] by [gr_experiment_runner()].
#'
#' The comparison covers the requested routes, questions and seeds. On
#' resuming, earlier runs outside that selection still count toward
#' `max_usd` and stay in `experiment`. A run the overall budget left
#' unstarted, an error, a missing score or duplicate records for one
#' run count as `unscored`. The warning class is `gr_route_incomplete`. The
#' proposal stops if it reaches such a bucket and records its name in
#' `proposal$incomplete_at`. Raise `max_usd` and reuse `dir` to finish
#' runs that never started. Use a new folder to retry recorded errors.
#'
#' A run that a cap stopped (`status = "budget"`: refused for its request
#' count under `max_calls`, or stopped by `run_usd`) gave no answer, so it
#' is not an answer the route got wrong. Such runs are left out of `runs`
#' and `accuracy` and counted in the table's `stopped` column. A bucket in
#' which a cap stopped any run of any route does not compare the routes on
#' the same questions, so the proposal stops before it: the cut-off is the
#' last bucket below it that was measured in full, `proposal$stopped_at`
#' names the bucket, and a warning of class `gr_route_cap_stopped` says
#' which cap to raise. Runs already written are kept when a calibration is
#' run again with the same `dir`, stopped runs included, so calibrate again
#' with a new `dir` after raising a cap.
#'
#' When the set skips a length range but includes longer documents, the
#' proposal stops below the gap. `proposal$gap_at` names the empty bucket
#' and a `gr_route_bucket_gap` warning reports it. If the shortest bucket
#' is empty, the cut-off field is 0. Add documents of that length or choose
#' `buckets` the set fills. If no run in any bucket has a usable score,
#' the result gives no recommendation and `proposal$apply` is `NA`.
#' Empty buckets past the longest document do not count as gaps.
#'
#' What is compared are the readers named in `routes`, each at the default
#' segmentation ([gr_segment()]). Automatic routing switches between
#' recipes, which also set the segmentation, and above the cut-off it uses
#' its own piecewise recipe, not necessarily the route `"stuff"` was
#' compared against here (`proposal$above`). Read the proposal with that in
#' mind, and pass in `routes` the reader your recipe above the cut-off uses.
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
#' @param run_usd The most one run may spend, in US dollars. With
#'   `reserve_run`, a `run_usd` above `max_usd` is held to `max_usd`, and
#'   the result's `caps` give the cap used.
#' @param tolerance How far below the best piecewise route `"stuff"` may
#'   score, as a share of questions, and still count as good enough.
#' @param model The model to read with, or `NULL` for the client's.
#' @param max_calls The most model requests one run may make, or `NULL`
#'   (the default) to size it from the set: twice the chunk count of the
#'   document with the most chunks at the default segmentation
#'   ([gr_segment()]), and never under the default of
#'   [gr_experiment_runner()]. A reader that asks every chunk and merges
#'   the replies makes fewer than twice as many requests as there are
#'   chunks. A route that segments more finely can still need more; its
#'   runs are then reported as stopped, not as wrong. `Inf` switches the
#'   cap off, and the printed calibration then says so. The cap used is in
#'   the result's `caps`.
#' @param tasks_changed What to do when the calibration is run again with
#'   the same `dir` and a question of the set has other content than the
#'   one first run under its id, passed to [hr_experiment()]: `"error"`
#'   (the default) refuses, `"warning"` goes on with a warning of class
#'   `hr_experiment_task_changed`, `"ignore"` goes on silently. The tasks
#'   of [gr_reading_tasks()] are told apart by their question, their set and
#'   the content of their document, not by where `root` is, so a moved
#'   document folder needs none of this.
#' @param reserve_run `TRUE` (the default) starts a run only while what is
#'   spent so far plus `run_usd` fits `max_usd`, so the calibration cannot
#'   end above `max_usd`. A run of unknown cost (an unpriced model) then
#'   counts as `run_usd`. `FALSE` starts a run while anything is left of
#'   `max_usd`, as earlier versions did: the calibration can then end above
#'   `max_usd` by up to one run's cap. With `run_usd = Inf` there is nothing
#'   to reserve and the rule of `FALSE` applies.
#' @param apply Set the proposal for `model` in this session's
#'   `hr_options("auto_routes")`. `FALSE` (the default) changes nothing. The
#'   route above the cut-off is set only when it is `"retrieve"` or
#'   `"agentic"`; any other reads with `"thorough"`. Each run's trace
#'   records the option it ran with.
#' @param changed What to do when the calibration is run again with the same
#'   `dir` and the client, the version of harnessr or a session option
#'   differs from the last runs there, passed to [hr_experiment()]:
#'   `"error"` (the default) refuses with class `hr_experiment_changed`,
#'   `"warning"` goes on with a warning of class
#'   `hr_experiment_setup_changed`, `"allow"` goes on. New runs then stand
#'   beside old ones under the same routes. The options a calibration sets or
#'   proposes (`auto_routes`, `auto_threshold`, `auto_max_tokens`) may differ:
#'   its runs do not use them.
#' @return An object of class `gr_route_calibration`, a list with:
#'   \describe{
#'     \item{`table`}{One row per bucket and route: `bucket`, `route`,
#'       `documents` (the distinct documents in the bucket, however many
#'       questions each has), `runs` (scored runs, without those a cap stopped),
#'       `stopped` (runs a per-run cap stopped), `unscored` (other requested
#'       runs without a usable score), `accuracy` (of the scored runs, `NA`
#'       with none), `mean_usd` (the mean cost in US dollars of the scored
#'       runs, the same runs as `accuracy`, and `NA` with none or when the
#'       cost of any of them is unknown, as with a model that has no price:
#'       a run a cap stopped is not in it, so a run refused before its first
#'       request does not lower it) and `max_tokens` (the longest document in the
#'       bucket).}
#'     \item{`proposal`}{A list with `model`, `cutoff` (tokens; 0 when
#'       whole-document reading was not good enough in the shortest bucket,
#'       or could not be compared there), `above` (the most accurate route
#'       above the cut-off among routes scored in full there, or `NA` if
#'       none qualify. With a cut-off of 0 every bucket lies above it),
#'       `tolerance`, `stopped_at` (the bucket at which stopped runs ended
#'       the proposal, or `NA`), `incomplete_at` (the bucket at which
#'       unscored runs ended it, or `NA`), `gap_at` (the bucket with no documents at
#'       which the proposal ended despite longer documents in the set, or
#'       `NA`) and `apply`, the [hr_options()] call that
#'       would set it, or `NA` if no runs were scored or if unscored runs
#'       prevented a comparison in the shortest bucket.}
#'     \item{`caps`}{The caps the runs were held to: `max_usd`, `run_usd`
#'       and `max_calls`.}
#'     \item{`experiment`}{The [hr_experiment()] result.}
#'     \item{`set`}{The set's name and version.}
#'   }
#' @seealso [gr_reading_set()], [hr_options()] (`auto_max_tokens`,
#'   `auto_threshold`), [hr_probe_window()],
#'   `vignette("readers")`, section "Calibrating the automatic choice"
#' @family reading functions
#' @export
#' @examples
#' root <- tempfile("docs-")
#' dir.create(root)
#' writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
#' set <- gr_reading_set(list(list(
#'   id = "units", document = "report.txt", question = "How many units?",
#'   answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.")),
#'   name = "example", root = root)
#' client <- hr_mock_client(function(m, p) "Sheffield produced 12,400 units.")
#' # One document says little, and the calibration warns so.
#' cal <- suppressWarnings(
#'   gr_route_calibrate(set, root, client, dir = tempfile("route-"),
#'                      routes = c("stuff", "retrieve"), max_usd = 1))
#' cal
#' unlink(root, recursive = TRUE)
gr_route_calibrate <- function(set, root, client, dir,
                               routes = c("stuff", "retrieve", "map_reduce"),
                               buckets = c(0, 4000, 16000, 64000, Inf), seeds = 1L,
                               max_usd = 5, run_usd = 0.5, tolerance = 0.05, model = NULL,
                               max_calls = NULL,
                               tasks_changed = c("error", "warning", "ignore"),
                               reserve_run = TRUE, apply = FALSE,
                               changed = c("error", "warning", "allow")) {
  whole_args()
  if (!isTRUE(apply) && !isFALSE(apply)) {
    gr_abort("`apply` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is.logical(reserve_run) || length(reserve_run) != 1L || is.na(reserve_run)) {
    gr_abort("`reserve_run` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!inherits(set, "gr_reading_set")) {
    gr_abort("`set` must be a gr_reading_set.", class = "gr_bad_setting")
  }
  if (!is.character(tasks_changed) || !length(tasks_changed) || anyNA(tasks_changed) ||
      !tasks_changed[1L] %in% c("error", "warning", "ignore")) {
    gr_abort("`tasks_changed` must be \"error\", \"warning\" or \"ignore\".",
             class = "gr_bad_setting")
  }
  tasks_changed <- tasks_changed[1L]
  if (!is.character(changed) || !length(changed) || anyNA(changed) ||
      !changed[1L] %in% c("error", "warning", "allow")) {
    gr_abort("`changed` must be \"error\", \"warning\" or \"allow\".", class = "gr_bad_setting")
  }
  changed <- changed[1L]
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
  if (!is.null(max_calls) && (!is.numeric(max_calls) || length(max_calls) != 1L ||
                              is.na(max_calls) || max_calls <= 0)) {
    gr_abort(paste0("`max_calls` must be one positive number, Inf to switch the cap off, or ",
                    "NULL to size it from the longest document."), class = "gr_bad_setting")
  }
  if (!is.numeric(run_usd) || length(run_usd) != 1L || is.na(run_usd) || run_usd <= 0) {
    gr_abort("`run_usd` must be one positive number, or Inf to switch the cap off.",
             class = "gr_bad_setting")
  }
  # The experiment starts a run only while the spend plus one run's cap fits
  # the budget. A run that may cost more than the whole budget is held to
  # the budget, or none could start.
  reserve <- reserve_run && is.finite(run_usd)
  # Named when a request is refused: the argument that made a run's cap.
  cap_by <- if (reserve && max_usd < run_usd) "`max_usd`" else "`run_usd`"
  if (reserve) run_usd <- min(run_usd, max_usd)
  model <- model %||% as_chr1(client[["model", exact = TRUE]], hr_options("model"))
  tasks <- gr_reading_tasks(set, root)
  docs <- unique(vapply(tasks, function(t) t$document, character(1)))
  lengths <- vapply(docs, function(p) {
    as.numeric(quiet_ingest(p)$stats$tokens)
  }, numeric(1))
  task_docs <- vapply(tasks, function(t) t$document, character(1))
  names(task_docs) <- names(tasks)
  task_tokens <- unname(lengths[task_docs])
  names(task_tokens) <- names(tasks)

  settings <- list(model = model)
  arms <- stats::setNames(lapply(routes, function(r) gr_arm(r, settings = settings, name = r)),
                          routes)
  max_calls <- max_calls %||% route_calls_default(docs)
  runner <- gr_experiment_runner(client, max_usd = run_usd, max_calls = max_calls)
  assign("asked", c(max_cost_usd = paste(cap_by, "of gr_route_calibrate()"),
                    max_calls = "`max_calls` of gr_route_calibrate()"), envir = environment(runner))
  # Both caps follow from this call's budget and documents.
  attr(runner, "details_free") <- c("max_usd", "max_calls")
  # What a calibration sets with `apply`, or prints for the caller to set. Each
  # arm names its reader, so none of these runs is routed by them.
  attr(runner, "options_free") <- c("auto_routes", "auto_threshold", "auto_max_tokens")
  res <- hr_experiment(arms, tasks, runner, dir, seeds = seeds, max_usd = max_usd,
                       run_usd = if (reserve) run_usd, tasks_changed = tasks_changed,
                       changed = changed)
  # The experiment holds the directory's full history. Start from this
  # call's grid so even a route with no started runs has a row.
  grid <- expand.grid(arm = routes, task = names(tasks), seed = as.integer(seeds),
                      stringsAsFactors = FALSE, KEEP.OUT.ATTRS = FALSE)
  grid$arm_hash <- vapply(arms, function(arm) arm$hash, character(1))[grid$arm]
  keys <- names(grid)
  runs <- as.data.frame(res)
  if (is.null(runs[["failure_kind"]])) runs$failure_kind <- rep(NA_character_, nrow(runs))
  runs <- runs[c(keys, "status", "correct", "spent_usd", "failure_kind")]
  # Two records for one draw cannot establish a unique score. Leave both
  # in the experiment for cost accounting and neither in the comparison.
  repeated <- duplicated(runs[keys]) | duplicated(runs[keys], fromLast = TRUE)
  runs <- runs[!repeated, , drop = FALSE]
  runs <- merge(grid, runs, by = keys, all.x = TRUE, sort = FALSE)
  table <- route_calibration_table(runs, task_tokens, buckets, task_docs)
  proposal <- route_proposal(table, model, tolerance, route_bucket_levels(buckets))
  if (any(table$unscored > 0L)) {
    gr_warn(sprintf(paste0(
      "%d requested run(s) had no unique, usable score. ",
      "Only fully scored buckets can extend the cut-off. Check `experiment` and ",
      "its `not_started` attribute for the affected runs."), sum(table$unscored)),
      class = "gr_route_incomplete")
  }
  if (!is.na(proposal$gap_at)) {
    gr_warn(sprintf(paste0(
      "The set includes longer documents but none in %s. %s. ",
      "Add documents of that length or choose `buckets` the set fills."), proposal$gap_at,
      # Only the shortest bucket's label opens with a square bracket.
      if (is.na(proposal$apply)) {
        "No runs could be scored, so there is no recommendation"
      } else if (startsWith(proposal$gap_at, "[")) {
        "It is the shortest bucket, so nothing below it was measured: the cut-off is 0"
      } else {
        sprintf("The proposal stops below it (cut-off %s tokens)",
                format(proposal$cutoff, big.mark = ",", decimal.mark = "."))
      }),
      class = "gr_route_bucket_gap")
  }
  halted <- table[table$stopped > 0L, , drop = FALSE]
  if (nrow(halted)) {
    gr_warn(sprintf(paste0(
      "A cap stopped %d run(s) before they answered (for example %s on %s; the caps were ",
      "max_calls = %s and run_usd = %s). They are left out of the accuracy and counted in ",
      "`stopped`, and %s. Raise `max_calls` or `run_usd` and calibrate again with a new `dir`."),
      sum(halted$stopped), halted$route[1], halted$bucket[1], format(max_calls),
      format(run_usd, scientific = FALSE),
      if (is.na(proposal$stopped_at)) "the proposal was decided below the buckets they are in"
      else sprintf("the proposal stops before %s, where the routes were not compared in full",
                   proposal$stopped_at)),
      class = "gr_route_cap_stopped")
  }
  small <- table[table$runs < 10L, , drop = FALSE]
  if (nrow(small)) {
    gr_warn(sprintf(paste0("%d cell(s) of the calibration have fewer than 10 scored runs ",
                           "(for example %s on %s): the proposal there rests on little."),
                    nrow(small), small$route[1], small$bucket[1]),
            class = "gr_route_small_sample")
  }
  if (apply) proposal$applied <- route_apply(proposal)
  structure(list(table = table,
                 proposal = proposal,
                 experiment = res,
                 set = list(name = set$name, version = set$version),
                 caps = list(max_usd = max_usd, run_usd = run_usd, max_calls = max_calls)),
            class = "gr_route_calibration")
}

#' Ingest a document for its length only, without its messages.
#' @noRd
quiet_ingest <- function(path) {
  suppressMessages(suppressWarnings(gr_ingest(path)))
}

#' The default call cap of one calibration run: twice the chunk count of the
#' document with the most chunks at the default segmentation, and never
#' under gr_experiment_runner()'s own default. A map over N chunks and a
#' tree merge of the replies is fewer than 2N requests. A document that
#' cannot be segmented here leaves the runner's default.
#' @noRd
route_calls_default <- function(docs) {
  least <- as.numeric(formals(gr_experiment_runner)$max_calls)
  chunks <- vapply(docs, function(p) {
    tryCatch(as.numeric(nrow(suppressMessages(suppressWarnings(
      gr_segment(quiet_ingest(p))))$chunks)), error = function(e) NA_real_)
  }, numeric(1))
  chunks <- chunks[!is.na(chunks)]
  if (!length(chunks)) return(least)
  max(least, 2 * max(chunks))
}

#' The labels of the length buckets, shortest first, as the table names them.
#' @noRd
route_bucket_levels <- function(buckets) {
  levels(cut(numeric(0), buckets, right = TRUE, include.lowest = TRUE, dig.lab = 10))
}

#' The calibration table: per bucket and route, the scored runs and their
#' accuracy and mean cost. A run a cap stopped (status "budget") gave no
#' answer: it is counted in `stopped` and is not a scored run. The mean cost
#' covers the scored runs only, the same runs as the accuracy: a run refused
#' before its first request spent nothing and would understate the route. It
#' is NA when the cost of any of them is unknown: a mean of the others would
#' be the cost of other runs than the accuracy is of.
#' `task_docs` names each task's document, so `documents` counts documents
#' and not questions; without it each task counts as its own document.
#' @noRd
route_calibration_table <- function(runs, task_tokens, buckets, task_docs = NULL) {
  runs$document <- if (is.null(task_docs)) as.character(runs$task) else
    unname(task_docs[as.character(runs$task)])
  runs$tokens <- unname(task_tokens[as.character(runs$task)])
  runs$bucket <- as.character(cut(runs$tokens, buckets, right = TRUE, include.lowest = TRUE,
                                  dig.lab = 10))
  levels <- route_bucket_levels(buckets)
  rows <- list()
  for (b in levels) for (r in unique(as.character(runs$arm))) {
    cell <- runs[runs$bucket %in% b & runs$arm == r, , drop = FALSE]
    if (!nrow(cell)) next
    capped <- as.character(cell$status) %in% "budget"
    usable <- cell$status %in% c("passed", "failed") & !is.na(cell$correct)
    if (!is.null(cell$failure_kind)) usable <- usable & !cell$failure_kind %in% "error"
    scored <- cell[usable, , drop = FALSE]
    # Negative is unknown too, as it is to hr_experiment().
    usd <- as.numeric(scored$spent_usd)
    rows[[length(rows) + 1L]] <- data.frame(
      bucket = b, route = r, documents = length(unique(cell$document)), runs = nrow(scored),
      stopped = sum(capped), unscored = nrow(cell) - sum(capped) - nrow(scored),
      accuracy = if (nrow(scored)) mean(as.logical(scored$correct)) else NA_real_,
      mean_usd = if (nrow(scored) && all(is.finite(usd) & usd >= 0)) mean(usd) else NA_real_,
      max_tokens = max(cell$tokens), stringsAsFactors = FALSE)
  }
  out <- if (length(rows)) do.call(rbind, rows) else
    data.frame(bucket = character(0), route = character(0), documents = integer(0),
               runs = integer(0), stopped = integer(0), unscored = integer(0),
               accuracy = numeric(0), mean_usd = numeric(0),
               max_tokens = numeric(0), stringsAsFactors = FALSE)
  out$bucket_order <- match(out$bucket, levels)
  out <- out[order(out$bucket_order, out$route), , drop = FALSE]
  out$bucket_order <- NULL
  rownames(out) <- NULL
  out
}

#' The proposed cut-off: the longest document of the last bucket, counted
#' from the shortest, in which stuff stays within `tolerance` of the best
#' other route, with no bucket before it failing. A bucket in which a cap
#' stopped any run was not compared on the same questions, so the proposal
#' stops before it and says where (`stopped_at`); a route a cap stopped
#' above the cut-off is not offered as the route to use there. `levels` is
#' every bucket in order, those with no documents included: a bucket with no
#' rows was not measured, so the walk ends at it, and when the set has
#' longer documents the gap is named (`gap_at`) so the cut-off is not read as
#' covering it. Without `levels` only the table's own buckets are walked.
#' @noRd
route_proposal <- function(table, model, tolerance, levels = unique(table$bucket)) {
  buckets <- levels
  cutoff <- 0
  last_ok <- 0L
  stopped_at <- NA_character_
  incomplete_at <- NA_character_
  gap_at <- NA_character_
  for (i in seq_along(buckets)) {
    cell <- table[table$bucket == buckets[i], , drop = FALSE]
    if (!nrow(cell)) {
      if (any(table$bucket %in% buckets[seq_along(buckets) > i])) gap_at <- buckets[i]
      break
    }
    if (any(cell$stopped > 0L)) stopped_at <- buckets[i]
    if (any(cell$unscored > 0L)) incomplete_at <- buckets[i]
    if (!is.na(stopped_at) || !is.na(incomplete_at)) break
    stuff <- cell$accuracy[cell$route == "stuff"]
    other <- cell$accuracy[cell$route != "stuff"]
    if (!length(stuff) || is.na(stuff) || !length(other) || all(is.na(other))) break
    # The accuracies are ratios of counts, so a gap of exactly `tolerance`
    # can come out a hair above it in floating point. Such a gap is within.
    if (max(other, na.rm = TRUE) - stuff > tolerance + 1e-9) break
    cutoff <- max(cell$max_tokens)
    last_ok <- i
  }
  # Every bucket after the last one that passed. With none passed that is
  # every bucket (a negative index of length 0 would select nothing).
  rest <- table[table$bucket %in% buckets[seq_along(buckets) > last_ok] &
                  table$route != "stuff", , drop = FALSE]
  incomplete <- rest$stopped > 0L | rest$runs == 0L | is.na(rest$accuracy)
  if (!is.null(rest$unscored)) incomplete <- incomplete | rest$unscored > 0L
  rest <- rest[!rest$route %in% rest$route[incomplete], , drop = FALSE]
  above <- if (nrow(rest) && any(!is.na(rest$accuracy))) {
    acc <- tapply(rest$accuracy * rest$runs, rest$route, sum, na.rm = TRUE) /
      tapply(rest$runs, rest$route, sum)
    names(acc)[which.max(acc)]
  } else NA_character_
  recommend <- any(table$runs > 0L) && (last_ok > 0L || is.na(incomplete_at))
  list(model = model, cutoff = cutoff, above = above, tolerance = tolerance,
       stopped_at = stopped_at, incomplete_at = incomplete_at, gap_at = gap_at,
       apply = if (!recommend) NA_character_ else
         sprintf("hr_options(auto_threshold = \"fixed\", auto_max_tokens = %dL)",
                 as.integer(cutoff)))
}

#' Set a proposal for its model in hr_options("auto_routes"), for this
#' session, and say so. Nothing is set when there is no recommendation. The
#' route above the cut-off is set only when auto routing can use it: a
#' winning "map_reduce" is "thorough", which reads that way.
#' @noRd
route_apply <- function(proposal) {
  if (is.na(proposal$apply)) {
    gr_warn("The calibration made no recommendation, so nothing was applied.",
            class = "gr_route_not_applied")
    return(FALSE)
  }
  above <- if (proposal$above %in% .gr_auto_above) proposal$above else "thorough"
  routes <- hr_options("auto_routes")
  routes[[proposal$model]] <- list(max_tokens = proposal$cutoff, above = above)
  hr_options(auto_routes = routes)
  gr_msg(sprintf("Auto routing for %s in this session: whole up to %s tokens, then %s.",
                 proposal$model, format(proposal$cutoff, big.mark = ",", decimal.mark = "."), above))
  TRUE
}

#' @export
print.gr_route_calibration <- function(x, ...) {
  p <- x$proposal
  cat(sprintf("<gr_route_calibration> %s on %s (%s)\n", p$model, x$set$name, x$set$version))
  tab <- x$table
  tab$accuracy <- round(tab$accuracy, 3)
  tab$mean_usd <- signif(tab$mean_usd, 3)
  print(tab, row.names = FALSE)
  if (is.na(p$apply)) {
    reason <- if (any(tab$runs > 0L)) "The shortest bucket was incomplete." else
      "No runs could be scored."
    cat(sprintf("No recommendation for the cut-off. %s\n", reason))
  } else {
    cat(sprintf("Proposed cut-off: %s tokens%s. %s\n  %s\n",
                format(p$cutoff, big.mark = ",", decimal.mark = "."),
                if (!is.na(p$above)) sprintf(", %s above it", p$above) else "",
                if (isTRUE(p$applied)) "Applied to this session for this model. For every model:"
                else "Nothing is applied; to apply it:", p$apply))
  }
  if (!is.null(p$stopped_at) && !is.na(p$stopped_at)) {
    cat(sprintf(paste0("The proposal stops before %s: a cap stopped %d run(s) there, so the ",
                       "routes were not compared in full.\n"), p$stopped_at,
                sum(x$table$stopped[x$table$bucket == p$stopped_at])))
  }
  if (!is.null(p$incomplete_at) && !is.na(p$incomplete_at)) {
    cat(sprintf("The proposal stops before %s because %d requested run(s) were unscored.\n",
                p$incomplete_at, sum(tab$unscored[tab$bucket == p$incomplete_at])))
  }
  if (!is.null(p$gap_at) && !is.na(p$gap_at)) {
    cat(sprintf(paste0("The proposal stops below %s: no document of the set falls in that ",
                       "range, so it and the buckets above it are not covered.%s\n"), p$gap_at,
                if (!is.na(p$apply) && startsWith(p$gap_at, "[")) {
                  " It is the shortest bucket, so nothing was measured below it: the cut-off is 0."
                } else ""))
  }
  calls <- x$caps$max_calls
  if (is.numeric(calls) && length(calls) == 1L && is.infinite(calls)) {
    cat("The per-run call cap was off (max_calls = Inf).\n")
  }
  invisible(x)
}
