# core-bench-review.R: choose benchmark outputs for people to review, and
# read the outputs back from the run traces.
#
# Two purposes, kept apart by the inclusion probability. An "estimate" sample
# is a stratified simple random sample with a known probability per unit, so
# design-weighted estimators can use it. A "triage" sample is ordered by a
# priority, its probabilities are NA, and every estimator that checks `pi`
# refuses NA, so a triage sample cannot slip into an accuracy figure.

#' Choose benchmark outputs for people to review
#'
#' Draws the outputs of an [hr_benchmark()] that people will label, for one
#' of two purposes.
#'
#' With `purpose = "estimate"` the draw is a stratified simple random sample
#' without replacement. Within stratum h, `n_h` of its `N_h` units are drawn,
#' and each row gets `inclusion_prob = n_h / N_h`, its `stratum` and the
#' `draw_seed`. Only these samples may feed [hr_judge_ppi()],
#' [hr_ht_estimate()] or any benchmark figure. Rows on the dev split
#' (`reportable = FALSE` in the benchmark) are left out of the population:
#' dev is for tuning, and its scores are not evidence.
#'
#' With `purpose = "triage"` the units with the highest `priority` come
#' first, such as the runs where a judge and an exact match disagree, or the
#' items a signal routed to a person (`on_fail = "route_person"` in
#' [hr_signal_policy()]). Every row has `inclusion_prob = NA`, and the sample
#' carries `reportable = FALSE`. [hr_ht_estimate()] and [hr_judge_ppi()]
#' refuse an `NA` probability, so a triage sample cannot become an estimate
#' through them. You can still pass `NULL` or a constant of your own as the
#' probabilities of those functions; the package then cannot check the
#' figure.
#'
#' A unit is one run (`unit = "run"`, one row of the benchmark) or one item
#' (`unit = "item"`): a drawn item brings every arm and run on it, and each
#' of those rows carries the item's probability.
#'
#' Allocation splits `n` over the strata, in the order the strata first
#' appear in the benchmark:
#'
#' * `"proportional"`: stratum h gets `n * N_h / N` rounded down, and the
#'   units still missing from `n` go one each to the strata with the largest
#'   remainders (ties to the larger stratum, then to the earlier one), so
#'   the total is `n`. A stratum can get 0 and is then not sampled; that
#'   warns (class `hr_review_empty_stratum`), since no estimate covers it.
#' * `"equal"`: each stratum gets the same share. A stratum with fewer units
#'   than its share is taken whole (probability 1) and the rest is shared
#'   among the others again; when the share does not divide evenly, the
#'   extra units go one each to the largest strata (ties to the earlier one).
#'   With `n` below the number of strata the share is 0, so the strata past
#'   the `n` largest get 0, are not sampled and warn the same way.
#'
#' Under `"triage"` the same allocation applies, and within each stratum the
#' `n_h` units of highest priority are taken, ties broken at random under
#' `seed`.
#'
#' `overlap` is the share of the sample that a second person labels as well,
#' needed only when you claim a judge can stand in for people. The
#' `round(overlap * n)` double-labelled units (halves rounded up) are drawn
#' at random from the whole sample, and each row records whether it is one.
#'
#' The draw runs under its own random stream started from `seed`, with the
#' generator kinds fixed (Mersenne-Twister, Inversion, Rejection), so the
#' same seed gives the same sample whatever your random state or
#' [RNGkind()], and your random state is left as it was.
#'
#' To pass the sample's probabilities to [hr_judge_ppi()], fill one value
#' per row of the benchmark, `NA` off the sample:
#' `pi <- rep(NA_real_, nrow(x)); pi[s$row] <- s$inclusion_prob`, with the
#' human labels set on the same rows. Then keep the reportable rows only, in
#' every vector you pass (the judge's scores, the human labels, the
#' probabilities and any clusters): `keep <- x$reportable; pi <- pi[keep]`.
#' Rows of the `dev` split are not in the population, so left in they would
#' count as unlabelled items the sample could never draw, and bias the
#' estimate. Fill before you subset, since `s$row` counts the rows of all of
#' `x`.
#'
#' [hr_judge_validate()]'s plain sensitivity and specificity hold for an
#' equal-probability sample: one stratum, or proportional allocation.
#' Proportional allocation rounds each stratum's size to a whole number, so
#' its probabilities are equal only up to that rounding, and a small `n`
#' over many strata can leave them unequal. If you oversample a rare verdict
#' with `allocation = "equal"` to reach 50 of each class, the plain rates
#' are biased toward the oversampled stratum. Pass the labelled rows'
#' `inclusion_prob` to [hr_judge_validate()] for design-weighted rates
#' beside them.
#'
#' `print()` shows the purpose, the sample size per stratum and the number
#' of double-labelled units. For an estimate sample it also shows how many
#' passing and failing outputs to expect in the sample, against the 50 of
#' each that [hr_judge_validate()] needs, estimated from the scorer's
#' verdicts (`correct`) on every row of the population, and says so when
#' the strata's probabilities differ enough to bias the plain rates of
#' [hr_judge_validate()],
#' naming rounding as the cause under proportional allocation.
#' It ends with the admission route the design supports for a claim that a
#' judge stands in for people. [hr_judge_admit()] checks that claim against
#' a validation record; the print says which route the sample's design
#' supports. The ceiling route compares the judge's agreement with
#' people (Cohen's kappa) with the kappa between one fixed pair of people on
#' the double-labelled units, and needs at least 30 of them; under 50 the
#' kappa interval is about plus or minus 0.2. The alternative annotator
#' test ([hr_alt_test()]) needs 3 or more annotators with 30 or more items
#' each. A triage sample prints that it is not for estimates.
#'
#' @param x An [hr_benchmark()] result.
#' @param n The number of units to draw: a whole number from 1 to the number of
#'   units in the population.
#' @param strata `NULL` for one stratum, the names of one or more columns of
#'   `x` (their values joined with `" / "`; an error when two different
#'   combinations join to one label), or a vector with one value per
#'   row of `x`. No `NA`. With `unit = "item"` the stratum must be the same
#'   on every row of an item.
#' @param allocation `"proportional"` or `"equal"`.
#' @param purpose `"estimate"` or `"triage"`.
#' @param priority Triage only: a numeric vector with one value per row of
#'   `x`, or the name of a numeric column of `x`; higher comes first. With
#'   `unit = "item"` an item takes the highest priority of its rows. `NA`
#'   counts as lowest. `NULL` under triage orders the units at random.
#'   Refused under `"estimate"`.
#' @param overlap The share of the sample a second person labels as well,
#'   from 0 to 1.
#' @param unit `"item"` or `"run"`.
#' @param seed The seed of the draw, required: one whole number whose size is
#'   at most `.Machine$integer.max`, the range [set.seed()] takes. Anything
#'   else is refused, so two different seeds never record the same draw.
#' @return An object of class `hr_review_sample`, a data frame with one row
#'   per benchmark row in the sample and the columns `row` (the row of `x`),
#'   `cluster`, `item`, `arm`, `run`, `ledger_id`, `stratum`,
#'   `inclusion_prob` (`NA` under triage), `draw_seed`, `double_labelled`
#'   and `priority` (`NA` under estimate). Estimate samples are in the row
#'   order of `x`; triage samples by priority, highest first.
#'   Attributes record `purpose`, `unit`, `allocation`, `n`, `seed`,
#'   `overlap`, `n_double`, `reportable` (`TRUE` for estimate, `FALSE` for
#'   triage), `strata` (a table of `N` and `n` per stratum), `expected`
#'   (expected passing and failing rows, or `NULL`) and `reference_hash`.
#' @seealso [hr_bench_outputs()] to read the outputs of the sampled rows,
#'   [hr_ht_estimate()] and [hr_judge_ppi()] for the estimates.
#'   See `vignette("judges")`, section "Choosing items for people to review".
#' @family judges
#' @export
#' @examples
#' ref <- hr_reference(items = setNames(as.list(sprintf("item %d", 1:12)),
#'                                      sprintf("q%02d", 1:12)),
#'                     labels = rep(c("yes", "no"), 6),
#'                     cluster = rep(c("a", "b", "c"), each = 4), split = "test")
#' says_yes <- hr_arm("yes", function(item, ctx) "yes")
#' says_no <- hr_arm("no", function(item, ctx) "no")
#' bench <- hr_benchmark(list(says_yes, says_no), ref, runs = 5, client = NULL)
#'
#' # 20 runs for an accuracy estimate, 10 from each arm, a quarter of them
#' # labelled twice.
#' s <- hr_review_sample(bench, 20, strata = "arm", allocation = "equal",
#'                       overlap = 0.25, unit = "run", seed = 42)
#' s
#' head(s[, c("item", "arm", "run", "stratum", "inclusion_prob", "double_labelled")])
#'
#' # Triage: the runs the scorer marked wrong come first.
#' t <- hr_review_sample(bench, 8, purpose = "triage", priority = !bench$correct,
#'                       unit = "run", seed = 42)
#' t
hr_review_sample <- function(x, n, strata = NULL, allocation = c("proportional", "equal"),
                             purpose = c("estimate", "triage"), priority = NULL,
                             overlap = 0, unit = c("item", "run"), seed) {
  plain_args(amounts = "priority")
  check_review_bench(x)
  allocation <- match.arg(allocation)
  purpose <- match.arg(purpose)
  unit <- match.arg(unit)
  if (missing(seed) || !is.numeric(seed) || length(seed) != 1L || is.na(seed) ||
      !is.finite(seed) || seed != round(seed) || abs(seed) > .Machine$integer.max) {
    gr_abort(sprintf(paste0("`seed` is required: one whole number from -%d to %d, so the ",
                            "draw can be repeated."),
                     .Machine$integer.max, .Machine$integer.max),
             class = "gr_bad_setting")
  }
  if (!is.numeric(overlap) || length(overlap) != 1L || is.na(overlap) ||
      overlap < 0 || overlap > 1) {
    gr_abort("`overlap` must be one number from 0 to 1: the share labelled twice.",
             class = "gr_bad_setting")
  }
  if (purpose == "estimate" && !is.null(priority)) {
    gr_abort(paste0("`priority` is for triage only. An estimate sample is a random draw; ",
                    "use purpose = \"triage\" to order units by priority."),
             class = "gr_bad_setting")
  }
  rows_all <- seq_len(nrow(x))
  stratum_all <- review_strata(x, strata)
  prio_all <- if (purpose == "triage") review_priority(x, priority) else NULL
  # The population: dev rows tune the arms and are left out of estimates.
  pop <- if (purpose == "estimate") rows_all[x$reportable %in% TRUE] else rows_all
  if (!length(pop)) {
    gr_abort("The benchmark has no reportable rows to sample for an estimate.",
             class = "gr_bad_setting")
  }
  key <- if (unit == "item") as.character(x$item) else as.character(x$ledger_id)
  ukey <- unique(key[pop])
  urows <- split(pop, factor(key[pop], levels = ukey))
  ustratum <- vapply(urows, function(r) {
    s <- unique(stratum_all[r])
    if (length(s) != 1L) {
      gr_abort(sprintf(paste0("Item '%s' has rows in more than one stratum (%s). With ",
                              "unit = \"item\" a stratum must be the same on every row of an ",
                              "item; use unit = \"run\" to stratify by arm or run."),
                       x$item[[r[1]]], paste(s, collapse = ", ")),
               class = "gr_bad_setting")
    }
    s
  }, character(1))
  N_units <- length(ukey)
  if (!is.numeric(n) || length(n) != 1L || is.na(n) || !is.finite(n) || n != round(n) ||
      n < 1 || n > N_units) {
    gr_abort(sprintf("`n` must be one whole number from 1 to %d, the number of %ss to draw from.",
                     N_units, unit), class = "gr_bad_setting")
  }
  n <- as.integer(n)
  levels_h <- unique(ustratum)
  N_h <- vapply(levels_h, function(h) sum(ustratum == h), integer(1))
  n_h <- if (allocation == "proportional") review_alloc_proportional(N_h, n)
         else review_alloc_equal(N_h, n)
  names(n_h) <- levels_h
  if (any(n_h == 0L)) {
    fix <- if (allocation == "proportional") "Raise `n` or use allocation = \"equal\"."
           else sprintf("Raise `n` to %d, the number of strata, or merge strata.",
                        length(levels_h))
    gr_warn(sprintf(paste0("%d stratum(s) got no units under %s allocation (%s), so ",
                           "nothing drawn here covers them. %s"),
                    sum(n_h == 0L), allocation,
                    paste(levels_h[n_h == 0L], collapse = ", "), fix),
            class = "hr_review_empty_stratum")
  }
  uprio <- if (!is.null(prio_all)) {
    vapply(urows, function(r) {
      v <- prio_all[r]
      if (all(is.na(v))) -Inf else max(v, na.rm = TRUE)
    }, numeric(1))
  }
  m <- floor(overlap * n + 0.5)
  drawn <- with_private_rng(seed, {
    picked <- integer(0)
    for (h in levels_h) {
      idx <- which(ustratum == h)
      k <- n_h[[h]]
      if (!k) next
      if (purpose == "estimate") {
        picked <- c(picked, idx[sample.int(length(idx), k)])
      } else {
        # A random order first, so ties in priority fall at random.
        perm <- idx[sample.int(length(idx))]
        perm <- perm[order(-uprio[perm], method = "radix")]
        picked <- c(picked, perm[seq_len(k)])
      }
    }
    double <- if (m > 0L) picked[sample.int(length(picked), m)] else integer(0)
    list(picked = picked, double = double)
  })
  picked <- drawn$picked
  if (purpose == "triage") picked <- picked[order(-uprio[picked], method = "radix")]
  pi_h <- n_h / N_h
  rows <- unlist(urows[picked], use.names = FALSE)
  unit_of_row <- rep(picked, lengths(urows[picked]))
  if (purpose == "estimate") {
    # Row order, so `inclusion_prob` pairs with the labelled items of
    # hr_judge_ppi(), which it reads in row order.
    o <- order(rows)
    rows <- rows[o]
    unit_of_row <- unit_of_row[o]
  }
  st <- ustratum[unit_of_row]
  out <- data.frame(
    row = rows,
    cluster = as.character(x$cluster[rows]),
    item = as.character(x$item[rows]),
    arm = as.character(x$arm[rows]),
    run = as.integer(x$run[rows]),
    ledger_id = as.character(x$ledger_id[rows]),
    stratum = unname(st),
    inclusion_prob = if (purpose == "estimate") unname(pi_h[st]) else rep(NA_real_, length(rows)),
    draw_seed = rep(as.numeric(seed), length(rows)),
    double_labelled = unit_of_row %in% drawn$double,
    priority = if (purpose == "triage") unname(prio_all[rows]) else rep(NA_real_, length(rows)),
    stringsAsFactors = FALSE, row.names = NULL)
  # What to expect in the sample, from the scorer's verdicts on every row of
  # the population: each row counts with its unit's probability.
  expected <- NULL
  if (purpose == "estimate") {
    verdict <- x$correct[pop]
    if (any(!is.na(verdict))) {
      p_row <- unname(pi_h[stratum_all[pop]])
      expected <- data.frame(
        class = c("pass", "fail"),
        expected = c(sum(p_row[verdict %in% TRUE]), sum(p_row[verdict %in% FALSE])),
        population = c(sum(verdict %in% TRUE), sum(verdict %in% FALSE)),
        stringsAsFactors = FALSE)
      attr(expected, "no_verdict") <- sum(is.na(verdict))
    }
  }
  structure(out, class = c("hr_review_sample", "data.frame"),
            purpose = purpose, unit = unit, allocation = allocation, n = n,
            seed = as.numeric(seed), overlap = overlap, n_double = length(drawn$double),
            reportable = purpose == "estimate",
            strata = data.frame(stratum = levels_h, N = unname(N_h), n = unname(n_h),
                                inclusion_prob = if (purpose == "estimate") unname(pi_h)
                                                 else NA_real_,
                                stringsAsFactors = FALSE),
            expected = expected, left_out = length(rows_all) - length(pop),
            reference_hash = attr(x, "reference_hash"))
}

#' @rdname hr_review_sample
#' @param ... Ignored.
#' @export
print.hr_review_sample <- function(x, ...) {
  a <- attributes(x)
  if (is.null(a$purpose) || is.null(a$strata)) {
    print(structure(x, class = "data.frame"), ...)
    return(invisible(x))
  }
  unit <- a$unit
  cat(sprintf("<hr_review_sample> %s: %d %s(s), %d row(s); seed %s; %s allocation\n",
              a$purpose, a$n, unit, nrow(x), format(a$seed), a$allocation))
  st <- a$strata
  tab <- data.frame(stratum = st$stratum, N = st$N, n = st$n, stringsAsFactors = FALSE)
  if (identical(a$purpose, "estimate")) tab$inclusion_prob <- sprintf("%.4f", st$inclusion_prob)
  print(tab, row.names = FALSE, right = FALSE)
  if (isTRUE(a$left_out > 0)) {
    cat(sprintf("  %d dev-split row(s) left out of the population.\n", a$left_out))
  }
  cat(sprintf("  Double-labelled: %d %s(s) (overlap %s).\n", a$n_double, unit,
              format(a$overlap)))
  if (!identical(a$purpose, "estimate")) {
    cat(paste0("  Triage sample: ordered by priority, inclusion_prob is NA and it is not ",
               "for estimates (reportable = FALSE).\n"))
    return(invisible(x))
  }
  e <- a$expected
  if (is.null(e)) {
    cat(paste0("  Expected positives per class: unknown, the benchmark has no verdicts to ",
               "estimate from.\n"))
  } else {
    cat(paste0("  Expected rows per class in the sample, estimated from the scorer's verdicts ",
               "(`correct`) on the population:\n"))
    for (k in seq_len(nrow(e))) {
      cat(sprintf("    %s: %.1f expected (%d in the population)%s\n", e$class[k],
                  e$expected[k], e$population[k],
                  if (e$expected[k] < 50) " (below the 50 that hr_judge_validate() needs)"
                  else ""))
    }
    nv <- attr(e, "no_verdict")
    if (isTRUE(nv > 0)) cat(sprintf("    %d row(s) have no verdict and are not counted.\n", nv))
  }
  p <- st$inclusion_prob[st$n > 0]
  if (length(p) > 1L && max(p) > 1.1 * min(p)) {
    cat(if (identical(a$allocation, "proportional")) {
      paste0("  Rounding the stratum sizes left the strata's probabilities unequal, so the ",
             "plain sensitivity and specificity of hr_judge_validate() on this sample are ",
             "biased. Pass the probabilities to hr_judge_validate(inclusion_prob =) for ",
             "design-weighted rates. A larger `n` brings the probabilities closer; one ",
             "stratum makes them equal.\n")
    } else {
      paste0("  The strata's probabilities differ, so the plain sensitivity and specificity ",
             "of hr_judge_validate() on this sample are biased. Pass the probabilities to ",
             "hr_judge_validate(inclusion_prob =) for design-weighted rates. The plain rates ",
             "hold for one stratum or proportional allocation.\n")
    })
  }
  cat(review_route_text(a$n_double, a$n, unit), sep = "\n")
  invisible(x)
}

#' Read the outputs of benchmark runs from their traces
#'
#' Returns the reply text of each run, read from the run's own trace (the
#' traces an [hr_benchmark()] keeps), for a review sheet or a reading of the
#' sampled outputs. The text is the reply to the run's last model request; a
#' judge's requests on the run's trace and embeddings requests are left out.
#' A run that made no model request has `output = NA`, and so does a run
#' whose last model request failed: a failed request got no reply, which is
#' not the same as an empty one.
#'
#' A trace that keeps no content (one marked `content = "none"`, such as a
#' run read from a store created with that setting by [hr_store()], or one
#' whose requests have no reply recorded), a run whose trace is missing and a
#' benchmark with no traces all stop with an error of class
#' `hr_trace_no_content` that names the run. The function never falls back
#' to the benchmark's `outcome` column: that is what the scorer saw, which
#' can differ from what the model said.
#'
#' @param x An [hr_benchmark()] result, with its traces.
#' @param rows The rows of `x` to read: `NULL` for every row, row numbers, a
#'   logical vector with one value per row, or an [hr_review_sample()] of
#'   `x`.
#' @return A data frame with one row per chosen row of `x` and the columns
#'   `row`, `item`, `arm`, `run`, `ledger_id` and `output`.
#' @seealso [hr_review_sample()],
#'   `vignette("judges")`, section "Review sheets"
#' @family judges
#' @export
#' @examples
#' ref <- hr_reference(items = list(q1 = "France", q2 = "Peru"),
#'                     labels = c("Paris", "Lima"), cluster = c("a", "b"),
#'                     split = "test")
#' capitals <- c(France = "Paris", Peru = "Lima")
#' cl <- hr_mock_client(function(messages, params) {
#'   capitals[[sub("Capital of ", "", messages[[1]]$content)]]
#' })
#' ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
#' bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
#' s <- hr_review_sample(bench, 4, unit = "run", seed = 1)
#' hr_bench_outputs(bench, s)
hr_bench_outputs <- function(x, rows = NULL) {
  plain_args()
  check_review_bench(x)
  n <- nrow(x)
  if (is.null(rows)) {
    rows <- seq_len(n)
  } else if (inherits(rows, "hr_review_sample")) {
    rows <- rows$row
  } else if (is.logical(rows)) {
    if (length(rows) != n || anyNA(rows)) {
      gr_abort(sprintf("A logical `rows` must have one TRUE or FALSE per row of `x` (%d).", n),
               class = "gr_bad_setting")
    }
    rows <- which(rows)
  }
  if (!is.numeric(rows) || anyNA(rows) || any(rows != round(rows)) || any(rows < 1) ||
      any(rows > n)) {
    gr_abort(sprintf(paste0("`rows` must be NULL, row numbers from 1 to %d, a logical vector ",
                            "or an hr_review_sample() of `x`."), n),
             class = "gr_bad_setting")
  }
  rows <- as.integer(rows)
  traces <- attr(x, "traces")
  if (!is.list(traces) && length(rows)) {
    gr_abort(paste0("`x` keeps no traces, so its outputs cannot be read. Use the benchmark as ",
                    "hr_benchmark() or hr_bench_read() returned it; a subset of its rows ",
                    "drops the traces."),
             class = "hr_trace_no_content")
  }
  output <- vapply(rows, function(r) {
    id <- as.character(x$ledger_id[[r]])
    tr <- if (!is.na(id)) traces[[id]]
    if (!inherits(tr, "gr_trace")) {
      gr_abort(sprintf("The benchmark keeps no trace for run '%s' (row %d).", id, r),
               class = "hr_trace_no_content", ledger_id = id)
    }
    trace_reply_text(tr, id, r)
  }, character(1))
  data.frame(row = rows, item = as.character(x$item[rows]), arm = as.character(x$arm[rows]),
             run = as.integer(x$run[rows]), ledger_id = as.character(x$ledger_id[rows]),
             output = unname(output), stringsAsFactors = FALSE, row.names = NULL)
}

#' The reply to a run's last model request, NA when it made none or the
#' request failed, or an
#' hr_trace_no_content error when the trace keeps no content.
#' @noRd
trace_reply_text <- function(trace, id, row) {
  mode <- if (exists("content", envir = trace, inherits = FALSE)) {
    as_chr1(get("content", envir = trace, inherits = FALSE), NA_character_)
  } else NA_character_
  req <- Filter(function(s) !identical(s$kind, "embedding") && is.null(s$judge),
                request_steps(trace$steps))
  # `[[` with exact = TRUE: `$response` would match `response_id` once the
  # reply is gone.
  kept <- vapply(req, function(s) !is.null(s[["response", exact = TRUE]]), logical(1))
  if (identical(mode, "none") || !all(kept)) {
    gr_abort(sprintf(paste0("The trace of run '%s' (row %d) keeps no content, so its output ",
                            "cannot be read. The benchmark's `outcome` column is what the ",
                            "scorer saw and is not used in its place."), id, row),
             class = "hr_trace_no_content", ledger_id = id)
  }
  if (!length(req)) return(NA_character_)
  last <- req[[length(req)]]
  # A failed request records "" as its response; it got no reply.
  if (isFALSE(last[["ok", exact = TRUE]])) return(NA_character_)
  as_chr1(last[["response", exact = TRUE]], NA_character_)
}

#' Abort unless `x` is a benchmark with the columns a review needs.
#' @noRd
check_review_bench <- function(x) {
  need <- c("cluster", "item", "arm", "run", "ledger_id", "correct", "reportable")
  if (!inherits(x, "hr_bench") || !all(need %in% names(x))) {
    gr_abort("`x` must be an hr_benchmark() result.", class = "gr_bad_setting")
  }
  invisible(x)
}

#' The stratum of every row of `x`, as text.
#' @noRd
review_strata <- function(x, strata) {
  n <- nrow(x)
  if (is.null(strata)) return(rep("all", n))
  if (is.character(strata) && length(strata) >= 1L && !anyNA(strata) &&
      all(strata %in% names(x))) {
    cols <- lapply(strata, function(s) as.character(int64_text(x[[s]])))
    v <- do.call(paste, c(cols, sep = " / "))
    # Two groups under one label would be drawn, and weighted, as one stratum.
    # The lengths in front of the values make a key no two groups share.
    key <- do.call(paste, c(lapply(cols, function(s) paste0(nchar(s, type = "bytes"), ":", s)),
                            sep = "|"))
    first <- !duplicated(key)
    if (anyDuplicated(v[first])) {
      gr_abort(sprintf(paste0("Different values of the `strata` columns join to one label (%s), ",
                              "because a value holds \" / \". Change those values, or give ",
                              "`strata` as a vector with one label per row of `x`."),
                       paste(sprintf("'%s'", unique(v[first][duplicated(v[first])])),
                             collapse = ", ")), class = "gr_bad_setting")
    }
    bad <- Reduce(`|`, lapply(strata, function(s) is.na(int64_text(x[[s]]))))
  } else if (is.atomic(strata) && length(strata) == n) {
    strata <- int64_text(strata)
    v <- as.character(strata)
    bad <- is.na(strata)
  } else {
    gr_abort(sprintf(paste0("`strata` must be NULL, the names of columns of `x`, or one value ",
                            "per row of `x` (%d)."), n),
             class = "gr_bad_setting")
  }
  if (any(!nzchar(trimws(v)))) gr_abort("A stratum is blank.", class = "gr_bad_setting")
  if (any(bad)) gr_abort("`strata` has NA values.", class = "gr_bad_setting")
  v
}

#' The triage priority of every row of `x`.
#' @noRd
review_priority <- function(x, priority) {
  n <- nrow(x)
  if (is.null(priority)) return(rep(0, n))
  if (is.character(priority) && length(priority) == 1L && priority %in% names(x)) {
    priority <- x[[priority]]
  }
  priority <- int64_numbers(priority)
  if (is.logical(priority)) priority <- as.numeric(priority)
  if (!is.numeric(priority) || length(priority) != n) {
    gr_abort(sprintf(paste0("`priority` must be numeric with one value per row of `x` (%d), ",
                            "or name a numeric column of `x`."), n),
             class = "gr_bad_setting")
  }
  as.numeric(priority)
}

#' Proportional allocation: floors, then the largest remainders (ties to the
#' larger stratum, then the earlier one), so the total is n.
#' @noRd
review_alloc_proportional <- function(N_h, n) {
  N_h <- as.numeric(N_h)   # n * N_h passes the integer range on a large benchmark
  q <- n * N_h / sum(N_h)
  base <- floor(q + 1e-9)
  left <- n - sum(base)
  if (left > 0L) {
    rem <- q - base
    ord <- order(-round(rem, 9), -N_h, seq_along(N_h))
    give <- ord[seq_len(left)]
    base[give] <- base[give] + 1
  }
  as.integer(base)
}

#' Equal allocation: a stratum smaller than its share is taken whole and the
#' rest shared again; extra units go one each to the largest strata (ties to
#' the earlier one).
#' @noRd
review_alloc_equal <- function(N_h, n) {
  N_h <- as.numeric(N_h)
  out <- integer(length(N_h))
  open <- seq_along(N_h)
  left <- n
  repeat {
    small <- open[N_h[open] * length(open) < left]
    if (!length(small)) break
    out[small] <- N_h[small]
    left <- left - sum(N_h[small])
    open <- setdiff(open, small)
  }
  if (length(open)) {
    share <- left %/% length(open)
    out[open] <- share
    extra <- left - share * length(open)
    if (extra > 0L) {
      ord <- open[order(-N_h[open], open)]
      give <- ord[seq_len(extra)]
      out[give] <- out[give] + 1L
    }
  }
  as.integer(out)
}

#' What a sample's double labels support for a replacement claim.
#' @noRd
review_route_text <- function(n_double, n, unit) {
  ceiling <- if (n_double >= 50L) {
    sprintf(paste0("ceiling route supported: one fixed pair of raters labels the %d ",
                   "double-labelled %ss."), n_double, unit)
  } else if (n_double >= 30L) {
    sprintf(paste0("ceiling route supported with one fixed pair of raters, but %d ",
                   "double-labelled %ss is under 50, where the kappa interval is about plus or ",
                   "minus 0.2."),
            n_double, unit)
  } else if (n_double > 0L) {
    sprintf(paste0("ceiling route not supported: %d double-labelled %ss, and it needs 30 or ",
                   "more with one fixed pair of raters."), n_double, unit)
  } else {
    "ceiling route not supported: nothing is double-labelled (set `overlap`)."
  }
  alt <- if (n >= 30L) {
    sprintf(paste0("alternative annotator test possible if 3 or more annotators each label 30 ",
                   "or more of these %d %ss."), n, unit)
  } else {
    sprintf(paste0("alternative annotator test not supported: it needs 3 or more annotators ",
                   "with 30 or more items each, and the sample has %d %ss."), n, unit)
  }
  c("  Admission route for a claim that a judge stands in for people (a scoring claim needs none):",
    paste0("    (ceiling route: the judge's kappa with people against the kappa between one ",
           "fixed pair of people on the double-labelled units)"),
    paste0("    ", ceiling), paste0("    ", alt))
}
