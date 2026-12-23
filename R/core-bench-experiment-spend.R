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
                             "the same task and seed (%d run(s) in all)."), sum(hit), sum(gone)))
}

#' The mean of paired task differences with a t interval over the clusters,
#' never narrower than the interval no variation at all would get when the
#' outcome is a share.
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
  c(estimate = mean(d), lower = mean(d) - half, upper = mean(d) + half)
}

#' Whether each run looked solved to the run itself: it passed, or only the
#' tests it could not see failed.
#' @noRd
exp_accepted <- function(df, accept) {
  if (!is.null(accept)) return(exp_outcome(df, accept) %in% 1)
  df$correct %in% TRUE | as.character(df[["failure_kind"]] %||% NA) %in% "tests_failed:hidden_only"
}

#' A column of an experiment as numbers.
#' @noRd
exp_outcome <- function(df, outcome) {
  if (!is.character(outcome) || length(outcome) != 1L || !outcome %in% names(df)) {
    gr_abort(sprintf("The results have no column %s.", paste(format(outcome), collapse = " ")),
             class = "gr_bad_setting")
  }
  v <- df[[outcome]]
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
#' cost fits into the budget (always one), stops at the first it accepts,
#' and is scored on that run, or on the last. With seeds left over the arm
#' does it again, and its score on the task is the mean.
#' @noRd
exp_matched <- function(df, others, reference, unit, accept, budget, conf) {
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
      c(as.numeric(df$correct[j[last]]), sum(spend[j[seq_len(last)]]))
    }, c(0, 0))
    c(score = mean(out[1L, ]), spent = mean(out[2L, ]), short = length(i) < runs)
  }
  rows <- lapply(others, function(a) {
    ids <- intersect(df$task[df$arm == a], df$task[df$arm == reference])
    per <- lapply(ids, function(t) {
      i <- which(df$arm == a & df$task == t)
      r <- which(df$arm == reference & df$task == t)
      if (anyNA(spend[c(i, r)]) || anyNA(df$correct[c(i, r)])) return(NULL)
      m <- c(mean(spend[i]), mean(spend[r]))
      b <- budget %||% max(m)
      fit <- pmax(1, ifelse(m > 0, floor(b / m + 1e-9), 1))
      x <- play(i, fit[1L])
      y <- play(r, fit[2L])
      data.frame(cluster = as.character(df$cluster[i[1L]] %||% t), budget = b, runs = fit[1L],
                 reference_runs = fit[2L], score = x[["score"]], reference_score = y[["score"]],
                 spent = x[["spent"]], reference_spent = y[["spent"]],
                 short = x[["short"]] + y[["short"]], over = sum(m > b * (1 + 1e-9)))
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
    ci <- exp_paired_interval(per$score - per$reference_score, per$cluster, conf, share = TRUE)
    data.frame(arm = a, reference = reference, unit = unit, tasks = nrow(per),
               budget = mean(per$budget), runs = mean(per$runs),
               reference_runs = mean(per$reference_runs), solved = mean(per$score),
               reference_solved = mean(per$reference_score), estimate = ci[["estimate"]],
               lower = ci[["lower"]], upper = ci[["upper"]], spent = mean(per$spent),
               reference_spent = mean(per$reference_spent), stringsAsFactors = FALSE)
  })
  list(table = do.call(rbind, rows), notes = notes)
}

#' Each arm's difference from the reference on a logged number.
#' @noRd
exp_outcome_table <- function(df, others, reference, outcome, conf) {
  df$.y <- exp_outcome(df, outcome)
  share <- all(is.na(df$.y) | (df$.y >= 0 & df$.y <= 1))
  of <- function(a) {
    d <- df[df$arm == a, , drop = FALSE]
    tapply(d$.y, d$task, mean)
  }
  r <- of(reference)
  out <- do.call(rbind, lapply(others, function(a) {
    v <- of(a)
    ids <- intersect(names(v), names(r))
    ids <- ids[!is.na(v[ids]) & !is.na(r[ids])]
    cl <- as.character(df$cluster[match(ids, df$task)] %||% ids)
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
  do.call(rbind, lapply(sort(unique(g), method = "radix"), function(v) {
    out <- exp_outcome_table(df[g == v, , drop = FALSE], others, reference, "correct", 0.95)
    data.frame(by = by, group = v, arm = out$arm, tasks = out$tasks, solved = out$mean,
               reference_solved = out$reference_mean, estimate = out$estimate,
               stringsAsFactors = FALSE)
  }))
}

#' Contrasts registered on an experiment, as the manifest keeps them. One
#' already there keeps its margin and time; `after_runs` says that results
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
                       ct$reference, format(old[[at]][["margin"]])),
               class = "hr_experiment_changed")
    }
  }
  old
}
