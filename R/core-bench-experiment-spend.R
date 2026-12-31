# core-bench-experiment-spend.R: parts of an experiment's report that are not
# "one run against one run": arms at equal spend, any logged number as the
# outcome, results by group, and one rule for runs a cap stopped.

#' What a report or a gate does with the runs a cap stopped.
#' "as_scored" leaves them as the runner scored them, "drop" leaves out their
#' task and seed under every arm, "wrong" counts them as not solved.
#' @noRd
exp_capped_apply <- function(df, capped) {
  hit <- as.character(df[["status"]]) %in% "budget"
  if (!any(hit) || identical(capped, "as_scored")) return(list(df = df, note = character(0)))
  if (identical(capped, "wrong")) {
    df$correct[hit] <- FALSE
    return(list(df = df, note = sprintf("%d run(s) a cap stopped were counted as not solved.",
                                        sum(hit))))
  }
  cell <- paste(df$task, df$seed, sep = "\r")
  gone <- cell %in% cell[hit]
  list(df = df[!gone, , drop = FALSE],
       note = sprintf(paste0("%d run(s) a cap stopped were left out, with the other arms' runs on ",
                             "the same task and seed (%d run(s) in all)."), sum(hit), sum(gone)),
       tasks = unique(df$task[hit]), seeds = unique(df$seed[hit]))
}

#' The mean of paired task differences with a t interval over the clusters.
#' When the outcome is a share, the interval is never narrower than the one
#' no variation at all would get, and stays within the -1 to 1 a difference
#' of shares can take.
#' @noRd
exp_paired_interval <- function(d, cluster, conf, share = FALSE) {
  ok <- !is.na(d)
  d <- d[ok]
  cluster <- cluster[ok]
  n <- length(d)
  k <- length(unique(cluster))
  if (n < 2L || k < 2L) return(c(estimate = if (n) mean(d) else NA_real_, lower = NA, upper = NA))
  s <- rowsum(d - mean(d), cluster)
  se <- sqrt(sum(s^2) / n^2 * k / (k - 1))
  tail <- (1 - conf) / 2
  half <- stats::qt(1 - tail, k - 1) * se
  if (share) half <- max(half, 1 - tail^(1 / k))
  ends <- mean(d) + c(-half, half)
  if (share) ends <- pmin(1, pmax(-1, ends))
  c(estimate = mean(d), lower = ends[1L], upper = ends[2L])
}

#' Whether each run looked solved to the run itself: it passed, or only
#' tests it could not see failed. The last two kinds had no visible result
#' at all, so there too it is the hidden tests alone that failed the run.
#' @noRd
exp_accepted <- function(df, accept) {
  if (!is.null(accept)) return(exp_outcome(df, accept) %in% 1)
  df$correct %in% TRUE | as.character(df[["failure_kind"]] %||% NA) %in%
    paste0("tests_failed:", c("hidden_only", "never_ran", "bash_only"))
}

#' Whether the results tell what a run could see from the score it got. The
#' coding agent's do: its failure kinds part the visible tests from the
#' hidden ones. For any other runner `correct` may be the comparison with the
#' right answer, which no run sees. `runner` is the manifest's record of it;
#' the kinds stand in for it where a table has lost its manifest.
#' @noRd
exp_sees_itself <- function(df, runner) {
  identical(as_chr1(runner[["kind"]], ""), "coding agent") ||
    any(startsWith(as.character(df[["failure_kind"]] %||% NA), "tests_failed:"), na.rm = TRUE)
}

#' A column of an experiment as numbers.
#' @noRd
exp_outcome <- function(df, outcome) {
  if (!is.character(outcome) || length(outcome) != 1L || !outcome %in% names(df)) {
    gr_abort(sprintf("The results have no column %s.", paste(format(outcome), collapse = " ")),
             class = "gr_bad_setting")
  }
  v <- int64_numbers(df[[outcome]])
  if (is.logical(v)) return(as.numeric(v))
  if (!is.numeric(v)) {
    gr_abort(sprintf("Column `%s` holds text, so it cannot be an outcome.", outcome),
             class = "gr_bad_setting")
  }
  as.numeric(v)
}

#' Each arm against the reference at equal spend. On each task both get the
#' same budget: by default what one run of the dearer of the two costs. An
#' arm makes as many of its recorded runs, in seed order, as its mean run
#' cost fits into the budget (always one, and all when they are free), stops at the first it accepts,
#' and is scored on that run, or on the last. With enough seeds left for the
#' same number of runs the arm does it again, and its score on the task is
#' the mean; seeds too few for that are not used, and a note counts them.
#' The runs are admitted by their mean cost, so a try can cost more than the
#' budget; a note says where.
#'
#' `gold` says that the default `accept` has only the right answer to go by.
#' An arm whose runs differ then picks the right one from the answer key, so
#' its row keeps the estimate, marked `gold_picked`, and gets no interval.
#' @noRd
exp_matched <- function(df, others, reference, unit, accept, budget, conf, gold = FALSE) {
  spend <- if (identical(unit, "usd")) {
    k <- exp_known_usd(df)
    ifelse(k$known, k$usd, NA_real_)
  } else {
    for (cn in c("tokens_in", "tokens_out")) {
      if (!is.numeric(df[[cn]])) {
        gr_abort("compare_at = \"tokens\" needs the columns tokens_in and tokens_out.",
                 class = "gr_bad_setting")
      }
    }
    df$tokens_in + df$tokens_out
  }
  took <- exp_accepted(df, accept)
  notes <- character(0)
  play <- function(i, runs) {
    i <- i[order(df$seed[i])]
    blocks <- max(1L, length(i) %/% runs)
    out <- vapply(seq_len(blocks), function(b) {
      j <- i[seq.int((b - 1L) * runs + 1L, min(b * runs, length(i)))]
      stop_at <- which(took[j])
      last <- if (length(stop_at)) stop_at[1L] else length(j)
      c(as.numeric(df$correct[j[last]]), sum(spend[j[seq_len(last)]]),
        length(unique(as.logical(df$correct[j]))) > 1L)
    }, c(0, 0, 0))
    c(score = mean(out[1L, ]), spent = mean(out[2L, ]), short = length(i) < runs,
      most = max(out[2L, ]), unused = max(0L, length(i) - blocks * runs),
      mixed = max(out[3L, ]))
  }
  rows <- lapply(others, function(a) {
    ids <- intersect(df$task[df$arm == a], df$task[df$arm == reference])
    per <- lapply(ids, function(t) {
      i <- which(df$arm == a & df$task == t)
      r <- which(df$arm == reference & df$task == t)
      if (anyNA(spend[c(i, r)]) || anyNA(df$correct[c(i, r)])) return(NULL)
      m <- c(mean(spend[i]), mean(spend[r]))
      b <- budget %||% max(m)
      # Runs that cost nothing all fit in a budget above 0.
      free <- if (b > 0) c(length(i), length(r)) else 1
      fit <- pmax(1, ifelse(m > 0, floor(b / m + 1e-9), free))
      x <- play(i, fit[1L])
      y <- play(r, fit[2L])
      data.frame(cluster = exp_cluster_or_task(df[["cluster"]][i[1L]], t), budget = b, runs = fit[1L],
                 reference_runs = fit[2L], score = x[["score"]], reference_score = y[["score"]],
                 spent = x[["spent"]], reference_spent = y[["spent"]],
                 short = x[["short"]] + y[["short"]], over = sum(m > b * (1 + 1e-9)),
                 unused = x[["unused"]] + y[["unused"]],
                 mixed = x[["mixed"]] + y[["mixed"]] > 0,
                 # Several runs, each cheap on average, that came to more.
                 beyond = (fit[1L] > 1 && x[["most"]] > b * (1 + 1e-9)) ||
                   (fit[2L] > 1 && y[["most"]] > b * (1 + 1e-9)))
    })
    left <- sum(vapply(per, is.null, TRUE))
    if (left) {
      notes <<- c(notes, sprintf(paste0("%s: %d task(s) with a run of unknown cost or score were ",
                                        "left out of the comparison at equal spend."), a, left))
    }
    per <- do.call(rbind, per)
    if (is.null(per)) return(NULL)
    if (sum(per$short)) {
      notes <<- c(notes, sprintf(paste0("%s: on %d task(s) an arm had fewer seeds than the budget ",
                                        "pays for, so it is scored below what it could reach."), a,
                                 sum(per$short > 0)))
    }
    if (sum(per$over)) {
      notes <<- c(notes, sprintf(paste0("%s: on %d task(s) one run cost more than the budget; an ",
                                        "arm always gets one."), a, sum(per$over > 0)))
    }
    if (any(per$beyond)) {
      amount <- function(v) format(signif(mean(v), 3), scientific = FALSE, trim = TRUE)
      notes <<- c(notes, sprintf(paste0(
        "%s: runs are admitted by an arm's mean cost on the task, not by what each cost, so on ",
        "%d of %d task(s) an arm went over the budget. On average %s spent %s and %s %s, of a ",
        "budget of %s."), a, sum(per$beyond), nrow(per), a, amount(per$spent), reference,
        amount(per$reference_spent), amount(per$budget)))
    }
    if (sum(per$unused)) {
      notes <<- c(notes, sprintf(paste0(
        "%s: %d run(s) on %d task(s) were not used: the last seeds were too few for another ",
        "full try at the budget."), a, as.integer(sum(per$unused)), sum(per$unused > 0)))
    }
    ci <- exp_paired_interval(per$score - per$reference_score, per$cluster, conf, share = TRUE)
    # Where the runs of a try were all right or all wrong, as they are with
    # one run, any of them gives the same score and nothing was picked.
    picked <- gold && any(per$mixed)
    if (picked) ci[c("lower", "upper")] <- NA_real_
    data.frame(arm = a, reference = reference, unit = unit, tasks = nrow(per),
               budget = mean(per$budget), runs = mean(per$runs),
               reference_runs = mean(per$reference_runs), solved = mean(per$score),
               reference_solved = mean(per$reference_score), estimate = ci[["estimate"]],
               lower = ci[["lower"]], upper = ci[["upper"]], spent = mean(per$spent),
               reference_spent = mean(per$reference_spent), gold_picked = picked,
               stringsAsFactors = FALSE)
  })
  list(table = do.call(rbind, rows), notes = notes)
}

#' Whether an outcome is a share of runs: TRUE or FALSE, or the same as 1 and
#' 0. Values that only happen to lie in 0 to 1 are not: dollars and seconds
#' do so by their unit.
#' @noRd
exp_is_share <- function(df, outcome) {
  v <- int64_numbers(df[[outcome]])
  is.logical(v) || (!outcome %in% c("spent_usd", "seconds") && all(v %in% c(0, 1, NA)))
}

#' Each arm's difference from the reference on a logged number.
#' @noRd
exp_outcome_table <- function(df, others, reference, outcome, conf) {
  df$.y <- exp_outcome(df, outcome)
  share <- exp_is_share(df, outcome)
  of <- function(a) {
    d <- df[df$arm == a, , drop = FALSE]
    tapply(d$.y, d$task, mean)
  }
  r <- of(reference)
  out <- do.call(rbind, lapply(others, function(a) {
    v <- of(a)
    ids <- intersect(names(v), names(r))
    ids <- ids[!is.na(v[ids]) & !is.na(r[ids])]
    cl <- exp_cluster_or_task(df[["cluster"]][match(ids, df$task)], ids)
    ci <- exp_paired_interval(unname(v[ids] - r[ids]), cl, conf, share)
    data.frame(arm = a, reference = reference, outcome = outcome, tasks = length(ids),
               mean = mean(v[ids]), reference_mean = mean(r[ids]), estimate = ci[["estimate"]],
               lower = ci[["lower"]], upper = ci[["upper"]], stringsAsFactors = FALSE)
  }))
  out
}

#' The solved share of each arm in each group of tasks.
#' @noRd
exp_group_table <- function(df, others, reference, by) {
  if (!is.character(by) || length(by) != 1L || !by %in% names(df)) {
    gr_abort("`by` must name one column of the results, such as \"family\".",
             class = "gr_bad_setting")
  }
  g <- as.character(df[[by]])
  g[is.na(g)] <- "(none)"
  do.call(rbind, lapply(sort_radix(unique(g)), function(v) {
    out <- exp_outcome_table(df[g == v, , drop = FALSE], others, reference, "correct", 0.95)
    data.frame(by = by, group = v, arm = out$arm, tasks = out$tasks, solved = out$mean,
               reference_solved = out$reference_mean, estimate = out$estimate,
               stringsAsFactors = FALSE)
  }))
}

#' Contrasts registered on an experiment, as the manifest keeps them. One
#' already there keeps its margin, its kind and its time; `after_runs` says that results
#' existed when it was registered.
#' @noRd
exp_contrasts_merge <- function(old, contrasts, arms, ran) {
  if (is.null(contrasts)) return(old)
  if (inherits(contrasts, "hr_contrast")) contrasts <- list(contrasts)
  if (!is.list(contrasts) || !all(vapply(contrasts, inherits, TRUE, "hr_contrast"))) {
    gr_abort("`contrasts` must be a list of hr_contrast().", class = "gr_bad_setting")
  }
  key <- function(x) paste(x[["new"]], x[["reference"]], sep = "\r")
  for (ct in contrasts) {
    if (length(miss <- setdiff(c(ct$new, ct$reference), arms))) {
      gr_abort(sprintf("A contrast names an arm the experiment lacks: %s.",
                       paste(miss, collapse = ", ")), class = "gr_bad_setting")
    }
    at <- match(key(ct), vapply(old, key, ""))
    if (is.na(at)) {
      old <- c(old, list(c(unclass(ct), list(
        registered = format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"), after_runs = ran))))
    } else if (!isTRUE(all.equal(old[[at]][["margin"]], ct$margin))) {
      gr_abort(sprintf(paste0("The contrast of '%s' and '%s' is registered with margin %s; a ",
                              "margin is not changed after it is registered."), ct$new,
                       ct$reference,
                       with_plain_numbers(format(old[[at]][["margin"]], digits = 15))),
               class = "hr_experiment_changed")
    } else {
      # An entry that lacks a field has nothing to differ from.
      for (nm in c("confirmatory", "cost_test")) {
        was <- old[[at]][[nm]]
        if (!is.null(was) && !identical(isTRUE(was), ct[[nm]])) {
          gr_abort(sprintf(paste0("The contrast of '%s' and '%s' is registered with %s = %s; that ",
                                  "is not changed after it is registered."), ct$new, ct$reference,
                           nm, isTRUE(was)), class = "hr_experiment_changed")
        }
      }
    }
  }
  old
}
