# core-improve-findings.R: stage 1 of self-improvement, a read-only review
# of an experiment's runs.
#
# Self-improvement goes in stages, and this is the first: the harness reads
# its own run records and says what it sees, with the numbers, and proposes
# nothing. It reads; it writes no file and changes no setting.

#' What an experiment's runs show, read-only
#'
#' `hr_findings()` reads the runs of an [hr_experiment()] and summarises
#' them per arm: how many runs scored, how many passed, how many stopped at
#' their budget or failed with an error, what they cost, which tasks gave
#' different results under different seeds, and which tasks every arm
#' failed. It returns the tables and a list of plain findings, each with its
#' numbers. It writes nothing and changes nothing.
#'
#' A finding is a description of the runs, not evidence for a change: runs
#' that were not randomised between arms can suggest an experiment, which
#' [hr_propose()] registers and [hr_gate()] decides on held-out tasks.
#'
#' @param x An [hr_experiment()] result, the data frame
#'   [hr_experiment_read()] returns, or the experiment's folder.
#' @return An object of class `hr_findings`, a list with:
#'   \describe{
#'     \item{`arms`}{One row per arm: `arm`, `runs`, `scored`, `passed`,
#'       `pass_rate`, `budget_stops`, `errors`, `mean_usd` and `total_usd`.
#'       The costs are over the runs that say what they cost, `NA` when none
#'       does, and a finding counts the runs that do not.}
#'     \item{`caps`}{Per arm, the runs a cap stopped and the runs with a cap
#'       off, as in [hr_experiment_report()].}
#'     \item{`unstable`}{One row per arm and task whose scored runs both
#'       passed and failed: `arm`, `task`, `runs` and `passed`.}
#'     \item{`failures`}{Counts of `failure_kind` per arm, when the runs
#'       record one.}
#'     \item{`all_failed`}{The tasks no arm passed in any run.}
#'     \item{`by_tag`}{When some tasks carry tags (a `tags` column, as
#'       [hr_experiment()] records a task's `tags`): one row per arm and tag,
#'       with `untagged` for the rest, and `tasks`, `scored`, `passed` and
#'       `pass_rate`. A task with two tags counts under each. Empty
#'       otherwise.}
#'     \item{`findings`}{A character vector of findings in words.}
#'   }
#' @seealso [hr_experiment_metrics()], [hr_propose()], [hr_gate()],
#'   `vignette("experiments")`, section "Findings"
#' @family harness
#' @export
#' @examples
#' tasks <- list(t1 = list(answer = 2), t2 = list(answer = 3), t3 = list(answer = 4))
#' arms <- list(plain = list(bonus = 0), bonus = list(bonus = 1))
#' runner <- function(arm, task, seed, run_dir) {
#'   guess <- task$answer + arm$bonus * (seed %% 2)
#'   list(correct = guess == task$answer, spent_usd = 0.01)
#' }
#' exp <- hr_experiment(arms, tasks, runner, dir = tempfile(), seeds = 1:2)
#' hr_findings(exp)
hr_findings <- function(x) {
  plain_args()
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  runs <- improve_runs(x)
  arms <- sort(unique(as.character(runs$arm)))
  per_arm <- lapply(arms, function(a) {
    r <- runs[runs$arm == a, , drop = FALSE]
    scored <- r[!is.na(r$correct), , drop = FALSE]
    k <- exp_known_usd(r)
    usd <- k$usd[k$known]
    data.frame(arm = a, runs = nrow(r), scored = nrow(scored),
               passed = sum(as.logical(scored$correct)),
               pass_rate = if (nrow(scored)) mean(as.logical(scored$correct)) else NA_real_,
               budget_stops = sum(r$status %in% "budget"),
               errors = sum(r$status %in% "error"),
               mean_usd = if (length(usd)) mean(usd) else NA_real_,
               total_usd = if (length(usd)) sum(usd) else NA_real_, stringsAsFactors = FALSE)
  })
  arm_tab <- do.call(rbind, per_arm)
  scored <- runs[!is.na(runs$correct), , drop = FALSE]
  scored$correct <- as.logical(scored$correct)
  unstable <- list()
  for (a in arms) {
    here <- scored[scored$arm == a, , drop = FALSE]
    # Counted once for all tasks: a search per task is slow over thousands.
    task <- factor(here$task, levels = unique(here$task))
    n <- tabulate(task, nlevels(task))
    pass <- tabulate(task[here$correct], nlevels(task))
    mixed <- pass > 0L & pass < n
    if (any(mixed)) {
      unstable[[length(unstable) + 1L]] <- data.frame(arm = a, task = levels(task)[mixed],
                                                      runs = n[mixed], passed = pass[mixed],
                                                      stringsAsFactors = FALSE)
    }
  }
  unstable <- if (length(unstable)) do.call(rbind, unstable) else
    data.frame(arm = character(0), task = character(0), runs = integer(0), passed = integer(0))
  failures <- if ("failure_kind" %in% names(runs) && any(!is.na(runs$failure_kind))) {
    f <- runs[!is.na(runs$failure_kind), , drop = FALSE]
    as.data.frame(table(arm = f$arm, failure_kind = f$failure_kind), stringsAsFactors = FALSE)
  } else data.frame(arm = character(0), failure_kind = character(0), Freq = integer(0))
  failures <- failures[failures$Freq > 0, , drop = FALSE]
  tasks <- unique(as.character(scored$task))
  all_failed <- setdiff(tasks, scored$task[scored$correct])

  by_tag <- improve_by_tag(runs, scored, arms)

  caps <- exp_caps(runs)
  words <- character(0)
  for (i in seq_len(nrow(arm_tab))) {
    a <- arm_tab[i, ]
    words <- c(words, sprintf("Arm %s passed %d of %d scored runs (%s)%s.", a$arm, a$passed,
                              a$scored, improve_pct(a$pass_rate),
                              if (!is.na(a$mean_usd)) sprintf(", at %s US dollars a run on average",
                                                               exp_usd_text(signif(a$mean_usd, 3))) else ""))
    unknown <- sum(!exp_known_usd(runs[runs$arm == a$arm, , drop = FALSE])$known)
    if (unknown) words <- c(words, sprintf("%d of %d run(s) of arm %s do not say what they cost.",
                                           unknown, a$runs, a$arm))
    if (a$budget_stops) words <- c(words, sprintf("Arm %s stopped at its budget in %d run(s).",
                                                  a$arm, a$budget_stops))
    off <- caps[caps$arm == a$arm, ]
    off$capped <- 0L
    words <- c(words, exp_caps_notes(off))
    if (a$errors) words <- c(words, sprintf("Arm %s ended in an error in %d run(s).", a$arm,
                                            a$errors))
    u <- unstable$task[unstable$arm == a$arm]
    if (length(u)) words <- c(words, sprintf("Under arm %s, %d task(s) passed under one seed and failed under another: %s.",
                                             a$arm, length(u), improve_list(u)))
  }
  if (length(all_failed)) {
    words <- c(words, sprintf("No arm passed %d task(s) in any run: %s.", length(all_failed),
                              improve_list(all_failed)))
  }
  if (nrow(by_tag)) {
    tagged <- unique(scored$task[nzchar(scored$tags)])
    named <- setdiff(unique(by_tag$tag), "untagged")
    counts <- vapply(named, function(t) {
      has <- vapply(strsplit(scored$tags, ";", fixed = TRUE), function(v) t %in% v, logical(1))
      length(unique(scored$task[has]))
    }, integer(1))
    words <- c(words, sprintf("%d task(s) carry tags (%s) and are reported apart in `by_tag`.",
                              length(tagged), paste(sprintf("%s: %d", named, counts),
                                                    collapse = ", ")))
    un <- by_tag[by_tag$tag == "untagged", , drop = FALSE]
    for (i in seq_len(nrow(un))) {
      words <- c(words, sprintf("Without the tagged tasks, arm %s passed %d of %d scored runs (%s).",
                                un$arm[i], un$passed[i], un$scored[i], improve_pct(un$pass_rate[i])))
    }
  }
  structure(list(arms = arm_tab, caps = caps, unstable = unstable, failures = failures,
                 all_failed = all_failed, by_tag = by_tag, findings = words),
            class = "hr_findings")
}

#' Per arm and tag: tasks, scored runs, passes and the pass rate. Empty when
#' no run carries a tag.
#' @noRd
improve_by_tag <- function(runs, scored, arms) {
  empty <- data.frame(arm = character(0), tag = character(0), tasks = integer(0),
                      scored = integer(0), passed = integer(0), pass_rate = numeric(0),
                      stringsAsFactors = FALSE)
  if (!any(nzchar(scored$tags))) return(empty)
  split_tags <- function(v) if (nzchar(v)) strsplit(v, ";", fixed = TRUE)[[1]] else "untagged"
  each <- lapply(seq_len(nrow(scored)), function(i) {
    data.frame(arm = scored$arm[i], tag = split_tags(scored$tags[i]), task = scored$task[i],
               correct = scored$correct[i], stringsAsFactors = FALSE)
  })
  e <- do.call(rbind, each)
  tags <- c(sort_radix(setdiff(unique(e$tag), "untagged")), "untagged")
  rows <- list()
  for (a in arms) for (t in tags) {
    r <- e[e$arm == a & e$tag == t, , drop = FALSE]
    if (!nrow(r)) next
    rows[[length(rows) + 1L]] <- data.frame(arm = a, tag = t, tasks = length(unique(r$task)),
                                            scored = nrow(r), passed = sum(r$correct),
                                            pass_rate = mean(r$correct), stringsAsFactors = FALSE)
  }
  do.call(rbind, rows)
}

#' The runs of an experiment, from its result, its table or its folder.
#' @noRd
improve_runs <- function(x) {
  runs <- if (is.character(x) && length(x) == 1L && !is.na(x)) {
    if (!dir.exists(x)) gr_abort(sprintf("There is no experiment folder %s.", x),
                                 class = "gr_bad_setting")
    hr_experiment_read(x)
  } else x
  if (!is.data.frame(runs) || !all(c("arm", "task", "correct") %in% names(runs))) {
    gr_abort("`x` must be an experiment: its result, its runs or its folder.",
             class = "gr_bad_setting")
  }
  runs <- as.data.frame(runs, stringsAsFactors = FALSE)
  if (!nrow(runs)) {
    gr_abort("`x` has no runs: an experiment with no readable run has nothing to review.",
             class = "gr_bad_setting")
  }
  # Columns are read by their exact names: `$` on a data frame also matches
  # the start of a longer name, so `status_code` would be read as `status`.
  has <- function(col) col %in% names(runs)
  runs[["correct"]] <- improve_correct(runs[["correct"]])
  if (!has("status")) runs[["status"]] <- NA_character_
  if (!has("spent_usd")) runs[["spent_usd"]] <- NA_real_
  runs[["tags"]] <- if (!has("tags")) "" else {
    ifelse(is.na(runs[["tags"]]), "", as.character(runs[["tags"]]))
  }
  runs[["arm"]] <- as.character(runs[["arm"]])
  # An id held as a number is written in full, as it is in `search_tasks`.
  runs[["task"]] <- plain_id_text(runs[["task"]])
  runs
}

#' A `correct` column as TRUE, FALSE or NA. It may be logical, 0 and 1, or
#' the text R reads as a logical ("TRUE", "false", "T"); empty text is NA.
#' Anything else stops: read with as.logical() it would become NA and the
#' run would count as not scored without a word.
#' @noRd
improve_correct <- function(v) {
  v <- plain_int64(v)
  if (is.factor(v)) v <- as.character(v)
  if (is.logical(v)) return(v)
  bad <- NULL
  if (is.numeric(v)) {
    wrong <- !is.na(v) & !v %in% c(0, 1)
    if (!any(wrong)) return(v == 1)
    bad <- v[wrong]
  } else if (is.character(v)) {
    txt <- trimws(v)
    out <- as.logical(txt)
    wrong <- is.na(out) & !is.na(txt) & nzchar(txt) & txt != "NA"
    if (!any(wrong)) return(out)
    bad <- v[wrong]
  }
  shown <- if (is.null(bad)) sprintf("a %s column", class(v)[1L]) else {
    u <- unique(as.character(bad))
    paste0(paste(sprintf("\"%s\"", utils::head(u, 3L)), collapse = ", "),
           if (length(u) > 3L) sprintf(" and %d more", length(u) - 3L) else "")
  }
  gr_abort(sprintf("The `correct` column must be TRUE, FALSE or NA (or 0 and 1); it holds %s.", shown),
           class = "gr_bad_setting")
}

#' A share as a percentage, or "no runs".
#' @noRd
improve_pct <- function(p) if (is.na(p)) "no runs scored" else sprintf("%.0f%%", 100 * p)

#' Up to eight names, and how many more.
#' @noRd
improve_list <- function(x) {
  if (length(x) <= 8L) paste(x, collapse = ", ")
  else paste0(paste(x[1:8], collapse = ", "), sprintf(" and %d more", length(x) - 8L))
}

#' @export
print.hr_findings <- function(x, ...) {
  cat("<hr_findings>\n")
  print(x$arms, row.names = FALSE)
  if (length(x$findings)) cat(paste0("- ", x$findings), sep = "\n")
  invisible(x)
}
