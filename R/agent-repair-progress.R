# Compare consecutive visible test runs. The gate still owns the verdict,
# the best patch and the upper limit on repair rounds.

#' @noRd
ag_repair_settings <- function(task, values) {
  mode <- values[["repair.policy"]] %ag||% "fixed"
  if (identical(mode, "fixed") || is.null(task[["test"]])) return(NULL)
  size <- task[["size"]]
  size <- if (is.null(size)) "unknown" else if (identical(size, "small")) {
    "small"
  } else if (identical(size, "large")) "large" else "other"
  list(policy = mode, size = size, rounds = values[["repair.rounds"]] %ag||% 3L,
       patience = values[["repair.patience"]] %ag||% 0L,
       proposals = isTRUE(values[["repair.proposals"]]),
       counts = length(task[["hidden"]]) > 0L || !identical(task[["test_parse"]], "exit"))
}

#' The actor may nominate a visible metric before the first gate. Accept
#' one line from that reply. Keep neither arbitrary text nor a numeric claim.
#' @noRd
ag_repair_plan <- function(text) {
  if (!is.character(text) || length(text) != 1L || is.na(text) ||
      nchar(text, type = "bytes") > 16384L) return(NULL)
  lines <- trimws(strsplit(text, "\n", fixed = TRUE)[[1L]])
  plan <- grep("^Repair plan:", lines, value = TRUE)
  if (length(plan) != 1L ||
      !grepl("^Repair plan: (routine|complex) (failures|passes)$", plan)) return(NULL)
  parts <- strsplit(plan, " ", fixed = TRUE)[[1L]]
  list(difficulty = parts[3L], indicator = parts[4L])
}

#' A count from a shortened test run or an exit-code wrapper cannot show
#' progress. Keep only digests of visible failure locations and messages.
#' @noRd
ag_repair_evidence <- function(run, patch) {
  if (is.null(patch) || !identical(run$verdict$status, "failed") ||
      isTRUE(run$tampered)) return(NULL)
  n <- run$res$counts
  valid <- function(k) {
    v <- n[[k]]
    is.numeric(v) && length(v) == 1L && is.finite(v) && v >= 0 &&
      v <= .Machine$integer.max && v == floor(v)
  }
  if (!is.list(n) || !all(vapply(c("pass", "fail", "skip", "warn"), valid, logical(1))) ||
      n$fail < 1L || n$skip > 0L || n$warn > 0L) return(NULL)
  f <- run$res$failures
  if (!is.data.frame(f) || nrow(f) != n$fail ||
      !all(c("test", "location", "message") %in% names(f))) return(NULL)
  if (anyNA(f$location) || any(!nzchar(trimws(f$location))) ||
      anyNA(f$message) || any(!nzchar(trimws(f$message)))) return(NULL)
  ids <- vapply(seq_len(nrow(f)), function(i) {
    hr_hash(list(f$test[i], f$location[i], f$message[i]))
  }, character(1))
  list(patch = patch, failures = hr_hash(sort(ids, method = "radix")),
       passed = as.integer(n$pass), failed = as.integer(n$fail))
}

#' Only repeated identical observations may shorten the configured limit.
#' A model proposal changes the description of progress, never authority.
#' @noRd
ag_repair_progress <- function(previous, settings, observation, plan = NULL) {
  first <- is.null(previous)
  if (!first) plan <- previous$plan
  difficulty <- if (!first) {
    previous$difficulty
  } else if (settings$size == "large" || (!is.null(observation) && observation$failed > 1L)) {
    "complex"
  } else if (is.null(observation)) {
    "unknown"
  } else if (settings$size == "small") {
    "routine"
  } else if (settings$size == "unknown") plan$difficulty %ag||% "unknown" else "unknown"
  before <- previous$observation
  same <- !is.null(observation) && identical(before, observation)
  repeated <- if (same) previous$repeated + 1L else 0L
  # The user can pin a repeat limit. A forecast can only shorten the
  # two-repeat trial after a single measured failure on an unsized task.
  patience <- settings$patience
  if (!patience) patience <- if (difficulty == "routine") 1L else 2L
  indicator <- plan$indicator %ag||% "failures"
  comparable <- !is.null(before) && !is.null(observation) &&
    (as.double(before$passed) + before$failed == as.double(observation$passed) + observation$failed)
  outcome <- if (is.null(observation)) "inconclusive" else if (is.null(before)) {
    "baseline"
  } else if (same) {
    "unchanged"
  } else if (!comparable || identical(observation$patch, before$patch)) {
    "inconclusive"
  } else if (observation$failed < before$failed && observation$passed > before$passed) {
    "improved_counts"
  } else if (observation$failed > before$failed) {
    "worse_counts"
  } else "changed"
  action <- if (repeated >= patience) "stop" else if (
    outcome %in% c("unchanged", "worse_counts")) "change_approach" else "retry"
  list(version = 1L, difficulty = difficulty, plan = plan, indicator = indicator,
       repeated = repeated, patience = patience, outcome = outcome,
       action = action, observation = observation)
}

#' @noRd
ag_repair_decision <- function(state, ctx, run) {
  settings <- ctx[["repair"]]
  if (is.null(settings) || !settings$counts || state$round >= ctx$repair_rounds) return(NULL)
  previous <- if (state$round > 0L) state$rounds[[state$round]][["progress"]]
  plan <- if (settings$proposals && state$round == 0L) ag_repair_plan(state$final_text)
  observed <- ag_repair_evidence(run, run[["visible_patch"]])
  d <- ag_repair_progress(previous, settings, observed, plan)
  active <- identical(settings$policy, "adaptive")
  reason <- sprintf("%s, %s, tracking %s, %d of %d repeats",
                    d$difficulty, d$outcome, d$indicator, d$repeated, d$patience)
  d$applied <- if (active) d$action else "retry"
  hr_trace_event(ctx$trace, "guard", guard = "repair_progress",
                 outcome = if (active) d$action else paste("observe", d$action),
                 detail = reason, reason = reason, evidence_code = d$outcome,
                 config_key = "repair.policy", round = state$round + 1L,
                 difficulty = d$difficulty, proposed = d$plan$difficulty %ag||% "unknown",
                 indicator = d$indicator, repeated = d$repeated, patience = d$patience,
                 version = d$version, decision = hr_hash(d))
  d
}

#' @noRd
ag_repair_feedback <- function(d) {
  if (is.null(d)) return("")
  if (identical(d$applied, "change_approach")) {
    return("\n\nTry a different explanation. Check it against the failing test before editing.")
  }
  if (is.null(d$plan) || is.null(d$observation)) return("")
  if (d$indicator == "passes") {
    sprintf("\n\nTrack passing checks. The last run passed %d. Preserve the full test suite.",
            d$observation$passed)
  } else {
    sprintf("\n\nTrack failing checks. The last run failed %d. Preserve the full test suite.",
            d$observation$failed)
  }
}
