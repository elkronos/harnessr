# core-signal-gate.R: thresholds that let a calibrated signal gate an action,
# and the policy that decides what happens when it may not.
#
# Ranking well and gating well are different claims: a signal can order items
# nicely and still let through too many wrong ones at any usable threshold. So
# a threshold is accepted only when an exact upper confidence bound on its
# error rate, on items the map was not fitted to, is below a tolerance the user
# fixed in advance. Until one is, the signal can only send an item to a check.

#' Choose a gate threshold by Learn-then-Test
#'
#' Finds the loosest threshold on a calibrated signal at which acting on the
#' items whose probability `p` is at or above it keeps a risk below `alpha`,
#' with confidence `1 - delta`, on the calibration half of the record.
#'
#' @section The procedure:
#' Learn-then-Test with fixed-sequence testing:
#' each threshold `t` is a hypothesis "the risk at `t` exceeds `alpha`",
#' rejected when the one-sided Clopper-Pearson upper bound
#' `ucb = qbeta(1 - delta, k + 1, n - k)` is at most `alpha` (1 when
#' `k = n`), taken on the effective sample described under "Clustered
#' items". Thresholds are tested from strict to loose; the sequence stops at
#' the first that fails, and the loosest one that passed is kept. Because the
#' order is fixed before the labels are looked at, no correction for testing
#' many thresholds is needed.
#'
#' The risk sets `n` and `k`:
#' \describe{
#'   \item{`"error_among_accepted"`}{`n` is the number of items acted on at
#'     `t` (those with `p >= t`) and `k` the number of those that were wrong.
#'     For actions such as stopping, skipping or accepting.}
#'   \item{`"miss_rate"`}{`n` is the number of items on which acting is wrong
#'     (for screening, the eligible records) and `k` the number of those acted
#'     on at `t`. The denominator does not depend on `t`. For screening
#'     exclusions.}
#' }
#'
#' @section Clustered items:
#' The Clopper-Pearson bound treats items as independent. Items from one
#' document are not: their errors go together, and [hr_calibrate_signal()]
#' puts part of every document in the calibration half. With `n` and `k`
#' taken at face value the guarantee then fails for new documents (with 30
#' documents of 20 items, a true error rate of 0.12 and an intraclass
#' correlation of 0.3, a gate at `alpha = 0.10` and `delta = 0.05` passed in
#' 8.7 percent of draws, not at most 5 percent). `hr_gate_threshold()`
#' therefore takes the bound on an effective sample: `ucb = qbeta(1 - delta, k / deff + 1, (n - k) / deff)`,
#' where `deff`, the design effect at that threshold, is the cluster
#' (linearisation) variance of `k / n` over the calibration half's
#' `cluster`s divided by the variance the same formula gives with each item
#' its own cluster, and is never below 1. In the draws above the
#' gate then passed in 2.4 percent of them. Items with no cluster, or in
#' clusters of one, give `deff = 1` and the exact Clopper-Pearson bound.
#' With few clusters `deff` is itself noisy and the guarantee is approximate.
#'
#' A threshold with no error among its units (`k = 0`) has no spread to
#' measure, and it is also where a bound passes most easily. Taking the
#' items as independent there breaks the guarantee when errors come a
#' document at a time: with 10 documents of 30 items, each wholly wrong
#' with probability 0.12, such a gate at `alpha = 0.10` and `delta = 0.05`
#' passed in 29 percent of draws. So with `zero_errors = "clusters"`, the
#' default, the bound at `k = 0` counts clusters, not items:
#' `deff = n / G` and `ucb = 1 - delta^(1 / G)`, with `G` the number of
#' clusters holding units. That is the bound for errors that are perfectly
#' clustered, the worst case, and it needs `G >= n_min` clusters to pass;
#' with every item its own cluster it is the Clopper-Pearson bound
#' unchanged. `zero_errors = "items"` keeps the bound on items
#' (`deff = 1`), for a set whose errors are known not to cluster or to
#' measure what the choice costs; the record's `notes` then say when the
#' threshold that passed rests on it.
#'
#' One error must not make a threshold easier to pass than none. A single
#' error, or a few in different clusters, has an estimated `deff` near 1,
#' so its bound on all `n` items can be far below the bound the same
#' clusters get with no error. With 9 documents of 30 items and 10 of one
#' item, each wholly wrong with probability 0.12, a gate at `alpha = 0.10`
#' and `delta = 0.05` then passed in about 24 percent of draws: never with no
#' error, always with one or two. So with `zero_errors = "clusters"` and
#' `cluster_floor = TRUE`, the default, the bound at a threshold whose
#' units are in two or more clusters is never below `1 - delta^(1 / G)`,
#' whatever `k`: evidence with errors cannot beat the same evidence
#' without them. A threshold then needs `G >= n_min` clusters to pass at
#' any `k`. With every item its own cluster the floor is the
#' Clopper-Pearson bound at `k = 0` and changes nothing. `path$floored`
#' marks the thresholds whose `ucb` is the floor; their `deff` is still
#' the estimate. `cluster_floor = FALSE` gives the bound without the
#' floor, where a threshold with one error may pass where one with none
#' does not, to measure what the floor costs.
#'
#' A single cluster gives no spread between clusters to measure: `deff = 1`
#' whatever `k`, and the bound is only as good as the assumption that the
#' items are independent. A record made without a `cluster` column has one
#' cluster per item, so a single cluster means the items were said to share
#' one. When such a threshold passes, the gate's `status` is `"passed"` but
#' the record gets a `gate:` reason and stays `"advisory"`; with
#' `zero_errors = "items"`, where the person chose to take items as
#' independent, it is a line in `notes` instead. A threshold with no right
#' item among its units (`k = n`) has a bound of 1.
#'
#' Even with no errors the bound reaches `alpha` only from
#' `n_min = ceiling(log(delta) / log(1 - alpha))` items: 59 at `alpha = 0.05`
#' and 299 at `alpha = 0.01`, with `delta = 0.05`. For
#' `"error_among_accepted"` the sequence therefore starts at the strictest
#' threshold that acts on at least `n_min` items and, with
#' `zero_errors = "clusters"`, on items from at least `n_min` clusters (or
#' from a single cluster), since with no error a bound that counts clusters
#' cannot pass on fewer (nor, with `cluster_floor = TRUE`, can one with
#' errors) and the sequence would stop at its first test. When
#' no threshold has that many clusters it starts at the strictest with
#' `n_min` items, as `zero_errors = "items"` always does. Both counts use
#' only the scores and the clusters, not the labels, so starting there keeps
#' the guarantee. For
#' `"miss_rate"` the set needs at least `n_min` items on which acting is
#' wrong.
#'
#' The record becomes `"gating"` only when a threshold passes and none of
#' the reasons [hr_calibrate_signal()] gave holds: the graded set had at
#' least as many wrong items as the bar the record was calibrated with
#' (`min_errors` of [hr_calibrate_signal()], default 100; a bar other than the
#' default is in the record's `notes`), the fitted map increases with the
#' signal and the ECE used at least 5 bins. Otherwise it stays `"advisory"`
#' and `reasons` says why.
#'
#' @param cal An `hr_calibration` from [hr_calibrate_signal()].
#' @param action The action the signal would gate, such as `"stop"`,
#'   `"skip"`, `"accept"` or `"exclude"`. Recorded, and matched against the
#'   action of an [hr_signal_policy()].
#' @param risk `"error_among_accepted"` or `"miss_rate"`.
#' @param alpha The tolerated risk, strictly between 0 and 1. There is no
#'   default: it is a decision about the task, made before the data are seen.
#' @param delta The chance the guarantee fails, strictly between 0 and 1.
#' @param grid Thresholds on the probability scale, in any order; they are
#'   tested from the highest down. `NULL` uses 20 quantiles of `p` on the fit
#'   half (`cal$grid`).
#' @param zero_errors What the bound counts at a threshold with no error
#'   among its units: `"clusters"` (the default; see "Clustered items") or
#'   `"items"`, the plain Clopper-Pearson bound on items.
#' @param cluster_floor With `zero_errors = "clusters"`, whether the bound
#'   at a threshold with errors is kept at or above the bound its clusters
#'   get with none (`TRUE`, the default; see "Clustered items"). `FALSE`
#'   takes the bound on the estimated design effect alone. It has no effect
#'   with `zero_errors = "items"`.
#' @return `cal` with `$gate` set: a list of `action`, `risk`, `alpha`,
#'   `delta`, `n_min`, `threshold` (`NA` when none passed), `n`, `k`,
#'   `deff` (the design effect), `n_eff` (`n / deff`), `ucb` and `coverage`
#'   (the share of the calibration half acted on) at that threshold, `status`
#'   (`"passed"`, `"none passed"` or `"too few items"`), `zero_errors`,
#'   `cluster_floor` and `path`, a data
#'   frame of every threshold with its `n`, `k`, `clusters` (those holding
#'   units), `deff`, `ucb`, whether it was `tested`, whether it `passed` and
#'   whether its `ucb` is the cluster floor (`floored`).
#'   `$status`, `$reasons` and `$notes` are updated.
#' @seealso [hr_calibrate_signal()], [hr_apply_signal()],
#'   `vignette("evaluate")`, section "Signals, calibration and gate thresholds"
#' @family signals
#' @export
#' @examples
#' set.seed(2)
#' n <- 2000
#' answerable <- stats::runif(n) < 0.8
#' score <- stats::runif(n)
#' graded <- data.frame(cluster = rep(1:200, each = 10), score = score,
#'                      correct = stats::runif(n) < ifelse(answerable, score, score / 4),
#'                      answerable = answerable)
#' key <- list(served_model = "m-2026", version = "2026", task = "qa", format = "pdf",
#'             prompt_hash = "abc", effort = NA, module = "iterative")
#' cal <- hr_calibrate_signal("gr.iterative.can_answer", graded, key, seed = 3, B = 0)
#' cal <- hr_gate_threshold(cal, "stop", alpha = 0.1)
#' cal$gate[c("threshold", "n", "k", "ucb", "status")]
hr_gate_threshold <- function(cal, action, risk = c("error_among_accepted", "miss_rate"),
                              alpha, delta = 0.05, grid = NULL,
                              zero_errors = c("clusters", "items"),
                              cluster_floor = TRUE) {
  plain_args()
  if (!inherits(cal, "hr_calibration")) {
    gr_abort("`cal` must come from hr_calibrate_signal().", class = "gr_bad_setting")
  }
  if (!is.character(action) || length(action) != 1L || !is_nonblank(action)) {
    gr_abort("`action` must be one non-blank string.", class = "gr_bad_setting")
  }
  risk <- match.arg(risk)
  zero_errors <- match.arg(zero_errors)
  if (!is.logical(cluster_floor) || length(cluster_floor) != 1L || is.na(cluster_floor)) {
    gr_abort("`cluster_floor` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (missing(alpha)) {
    gr_abort("`alpha` has no default: choose the risk you will tolerate before looking at the data.",
             class = "gr_bad_setting")
  }
  for (a in list(list("alpha", alpha), list("delta", delta))) {
    v <- a[[2]]
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v <= 0 || v >= 1) {
      gr_abort(sprintf("`%s` must be one number strictly between 0 and 1.", a[[1]]),
               class = "gr_bad_setting")
    }
  }
  grid <- grid %||% cal$grid
  if (!is.numeric(grid) || !length(grid) || anyNA(grid)) {
    gr_abort("`grid` must be a numeric vector of thresholds with no NA.", class = "gr_bad_setting")
  }
  grid <- sort(unique(grid), decreasing = TRUE)
  half <- cal$data[cal$data$half == "calibration", , drop = FALSE]
  p <- half$p
  wrong <- !half$correct
  n_min <- ceiling(log(delta) / log1p(-alpha))

  cluster <- as.character(half$cluster)
  acted <- vapply(grid, function(t) sum(p >= t), numeric(1))
  # The units of the risk at each threshold: the acted-on items for the
  # error among them, the wrong items for the miss rate.
  unit <- lapply(grid, function(t) if (risk == "error_among_accepted") p >= t else wrong)
  n <- vapply(unit, sum, numeric(1))
  k <- vapply(seq_along(grid), function(i) sum(unit[[i]] & p >= grid[i] & wrong), numeric(1))
  deff <- vapply(seq_along(grid), function(i) {
    u <- unit[[i]]
    gate_deff(tapply(u & p >= grid[i] & wrong, cluster, sum), tapply(u, cluster, sum),
              zero_errors)
  }, numeric(1))
  clusters <- vapply(unit, function(u) length(unique(cluster[u])), numeric(1))
  ucb <- ifelse(n <= 0, NA_real_,
                ifelse(k >= n, 1, stats::qbeta(1 - delta, k / deff + 1, pmax((n - k) / deff, 1e-8))))
  # A threshold with errors never gets a lower bound than its clusters would
  # with none: an estimated design effect near 1 (one error, or a few in
  # different clusters) would otherwise pass where no error fails.
  floored <- logical(length(grid))
  if (zero_errors == "clusters" && cluster_floor) {
    floor_g <- ifelse(clusters >= 2, 1 - delta^(1 / pmax(clusters, 1)), 0)
    floored <- !is.na(ucb) & k > 0 & ucb < floor_g
    ucb[floored] <- floor_g[floored]
  }
  tested <- passed <- logical(length(grid))
  # Where the sequence starts depends on the scores and the clusters only,
  # never on the labels. With a bound that counts clusters at k = 0, a
  # threshold with fewer than n_min clusters and no error fails by
  # construction, so the start also waits for n_min clusters when some
  # threshold has them.
  start <- if (risk == "error_among_accepted") {
    enough <- n >= n_min
    ok <- enough & (zero_errors == "items" | clusters < 2 | clusters >= n_min)
    if (any(ok)) which(ok)[1] else which(enough)[1]
  } else if (n[1] >= n_min) 1L else NA_integer_
  if (!is.na(start)) {
    for (i in seq.int(start, length(grid))) {
      tested[i] <- TRUE
      if (is.na(ucb[i]) || ucb[i] > alpha) break
      passed[i] <- TRUE
    }
  }
  best <- if (any(passed)) max(which(passed)) else NA_integer_
  status <- if (is.na(start)) "too few items" else if (is.na(best)) "none passed" else "passed"
  at <- function(v) if (is.na(best)) NA_real_ else v[best]
  cal$gate <- list(
    action = action, risk = risk, alpha = alpha, delta = delta, n_min = n_min,
    threshold = at(grid), n = at(n), k = at(k), deff = at(deff), n_eff = at(n / deff),
    ucb = at(ucb),
    coverage = if (is.na(best)) NA_real_ else acted[best] / length(p),
    status = status, zero_errors = zero_errors, cluster_floor = cluster_floor,
    path = data.frame(threshold = grid, n = n, k = k, clusters = clusters, deff = deff,
                      ucb = ucb, tested = tested, passed = passed, floored = floored))

  reasons <- setdiff(cal$reasons, c("no gate threshold has been set",
                                    grep("^gate: ", cal$reasons, value = TRUE)))
  if (status == "too few items") {
    reasons <- c(reasons, sprintf(
      "gate: no threshold has the %.0f %s that a bound of %.3g at delta %.3g needs",
      n_min, if (risk == "miss_rate") "items on which acting is wrong" else "acted-on items",
      alpha, delta))
  } else if (status == "none passed") {
    reasons <- c(reasons, sprintf("gate: no threshold kept the upper bound on %s at or below %.3g",
                                  risk, alpha))
    if (zero_errors == "clusters" && k[start] <= 0 && clusters[start] >= 2 &&
        clusters[start] < n[start] && clusters[start] < n_min) {
      reasons <- c(reasons, sprintf(
        paste0("gate: the first threshold tested has no error among %d items in %d clusters, ",
               "and a bound that counts clusters needs %.0f of them"),
        n[start], clusters[start], n_min))
    } else if (floored[start] && clusters[start] < n_min) {
      reasons <- c(reasons, sprintf(
        paste0("gate: the first threshold tested has %d of %d items wrong in %d clusters, ",
               "and a bound that counts clusters needs %.0f of them"),
        k[start], n[start], clusters[start], n_min))
    }
  }
  # Remarks on what the threshold that passed rests on. Items all in one
  # cluster give a bound that takes them as independent with nothing to
  # check it against: that keeps the record advisory, unless the person
  # chose `zero_errors = "items"`, which is a note.
  notes <- cal$notes[!grepl("^gate: ", cal$notes)]
  if (!is.na(best) && clusters[best] < n[best]) {
    if (clusters[best] < 2) {
      one <- sprintf(paste0("gate: the %d items behind the threshold are in one cluster, so its ",
                            "bound takes them as independent"), n[best])
      if (zero_errors == "clusters") reasons <- c(reasons, one) else notes <- c(notes, one)
    } else if (zero_errors == "items" && k[best] <= 0) {
      notes <- c(notes, sprintf(
        paste0("gate: the threshold has no error among %d items in %d clusters, and with ",
               "zero_errors = \"items\" its bound takes them as independent"),
        n[best], clusters[best]))
    }
  }
  cal$notes <- notes
  cal$reasons <- reasons
  cal$status <- if (status == "passed" && !length(reasons)) "gating" else "advisory"
  cal
}

#' The design effect of a ratio k / n over clusters: the cluster
#' (linearisation) variance of the ratio over the variance the same formula
#' gives with each item its own cluster, so that items in clusters of one
#' give exactly 1. `k_j` and `n_j` are the per-cluster counts; clusters
#' with no units drop out. Never below 1; 1 with fewer than two clusters
#' holding units, or with k = n, where there is no spread to measure. With
#' k = 0 there is none either, and the data cannot say how far errors
#' cluster: `zero = "clusters"` then returns n / g, so that the effective
#' sample is the g clusters (errors perfectly clustered, the worst case),
#' and `zero = "items"` returns 1. With a few errors the estimate can be
#' near 1 however far errors cluster; hr_gate_threshold() floors the bound
#' for that, not this function.
#' @noRd
gate_deff <- function(k_j, n_j, zero = "clusters") {
  keep <- !is.na(n_j) & n_j > 0
  k_j <- as.numeric(k_j[keep]); n_j <- as.numeric(n_j[keep])
  n <- sum(n_j); k <- sum(k_j); g <- length(n_j)
  if (g >= 2L && k <= 0 && n > 0 && identical(zero, "clusters")) return(n / g)
  if (g < 2L || k <= 0 || k >= n) return(1)
  r <- k / n
  v_cluster <- g / (g - 1) * sum((k_j - r * n_j)^2)
  v_item <- n / (n - 1) * (k * (1 - r)^2 + (n - k) * r^2)
  max(1, v_cluster / v_item)
}

#' Set the action a signal may gate, and its fallback
#'
#' A policy names a signal, the action it would gate and where an item goes
#' when the signal cannot gate it. [hr_apply_signal()] applies it.
#'
#' `hr_apply_signal()` lets the signal gate only when every one of these
#' holds: a calibration record is given, it is for this signal, its key
#' matches the run's `key` ([hr_calibration_valid()]), its status is
#' `"gating"`, and its gate was set for the policy's action. Otherwise the
#' signal is advisory: `gated` is `FALSE`, the action is not taken, the item
#' is routed by `on_fail`, and `reason` says which condition failed. If the
#' signal does gate, the action is taken for a value whose mapped probability
#' is at or above the gate's threshold, and a value below it is routed by
#' `on_fail`. So is a value outside 0 to 1 when the record was made with
#' `method = "none"`, which takes the value itself as the probability. No
#' reader calls this yet, so nothing in the package gates on a signal.
#'
#' @param signal The signal's name.
#' @param action The action the signal would gate, as given to
#'   [hr_gate_threshold()].
#' @param on_fail The route for an item the signal does not gate:
#'   `"route_check"` (an outside check, the default), `"route_person"` or
#'   `"ignore"`.
#' @return `hr_signal_policy()` returns an `hr_signal_policy`: a list with
#'   `signal`, `action` and `on_fail`.
#' @seealso `vignette("evaluate")`, section "Signals, calibration and gate thresholds"
#' @family signals
#' @export
#' @examples
#' pol <- hr_signal_policy("gr.iterative.can_answer", "stop")
#' sig <- hr_signal("gr.iterative.can_answer", TRUE)
#'
#' # With no calibration record the signal stays advisory.
#' hr_apply_signal(sig, pol)
hr_signal_policy <- function(signal, action, on_fail = c("route_check", "route_person", "ignore")) {
  plain_args()
  for (a in list(list("signal", signal), list("action", action))) {
    v <- a[[2]]
    if (!is.character(v) || length(v) != 1L || !is_nonblank(v)) {
      gr_abort(sprintf("`%s` must be one non-blank string.", a[[1]]), class = "gr_bad_setting")
    }
  }
  on_fail <- match.arg(on_fail)
  structure(list(signal = signal, action = action, on_fail = on_fail),
            class = "hr_signal_policy")
}

#' @rdname hr_signal_policy
#' @param sig An `hr_signal` from [hr_signal()], or the bare value (one or
#'   more), taken to be the policy's signal.
#' @param policy An `hr_signal_policy`.
#' @param cal An `hr_calibration`, or `NULL`.
#' @param key The run's calibration key (see [hr_calibrate_signal()]). Without
#'   it the record cannot be checked, and the signal stays advisory.
#' @return `hr_apply_signal()` returns a data frame with one row per value:
#'   `signal`, `value`, `p` (the mapped probability, or `NA`), `threshold`,
#'   `gated` (whether the gate decided), `act` (whether the action is taken),
#'   `would_act` (what the value alone suggests: the value of a logical
#'   signal, or `p >= threshold` when both are known), `route` (`"act"`, or
#'   the policy's `on_fail`) and `reason`.
#' @export
hr_apply_signal <- function(sig, policy, cal = NULL, key = NULL) {
  plain_args()
  if (!inherits(policy, "hr_signal_policy")) {
    gr_abort("`policy` must come from hr_signal_policy().", class = "gr_bad_setting")
  }
  if (!inherits(sig, "hr_signal")) sig <- hr_signal(policy$signal, sig)
  if (!identical(sig$name, policy$signal)) {
    gr_abort(sprintf("The signal is '%s' but the policy is for '%s'.", sig$name, policy$signal),
             class = "gr_bad_setting")
  }
  value <- sig$value
  n <- length(value)
  score <- if (sig$type == "logical") as.numeric(value)
           else if (sig$type == "numeric") as.numeric(value) else rep(NA_real_, n)
  have_cal <- inherits(cal, "hr_calibration")
  p <- if (have_cal && sig$type != "character") apply_signal_map(cal$map, score) else rep(NA_real_, n)
  threshold <- if (have_cal && !is.null(cal$gate)) cal$gate$threshold else NA_real_

  reason <- if (!have_cal) "no calibration record"
    else if (!identical(cal$signal, policy$signal)) sprintf("the record is for signal '%s'", cal$signal)
    else if (is.null(key)) "no run key to check the record against"
    else if (!isTRUE(v <- hr_calibration_valid(cal, key))) {
      sprintf("the record does not hold for this run (%s differs)",
              paste(attr(v, "differs"), collapse = ", "))
    }
    else if (is.null(cal$gate)) "the record has no gate threshold"
    else if (!identical(cal$gate$action, policy$action)) {
      sprintf("the record's gate is for action '%s'", cal$gate$action)
    }
    else if (!identical(cal$status, "gating")) {
      paste0("the record is advisory: ", paste(cal$reasons, collapse = "; "))
    }
    else if (sig$type == "character") "a text signal cannot be compared with a threshold"
    else NA_character_
  gated <- is.na(reason)
  act <- gated & !is.na(p) & p >= threshold
  would <- if (sig$type == "logical") as.logical(value)
           else if (!is.na(threshold)) !is.na(p) & p >= threshold else rep(NA, n)
  # Only a map that takes the score as it is leaves a known score without one.
  no_p <- is.na(p) & !is.na(score)
  data.frame(signal = sig$name, value = as.character(value), p = p,
             threshold = threshold, gated = rep(gated, n), act = act, would_act = would,
             route = ifelse(act, "act", policy$on_fail),
             reason = if (gated) ifelse(act, "at or above the gate threshold",
                                        ifelse(no_p, "the value is not a probability from 0 to 1",
                                               "below the gate threshold"))
                      else rep(reason, n),
             stringsAsFactors = FALSE)
}

#' @export
print.hr_signal_policy <- function(x, ...) {
  cat(sprintf("<hr_signal_policy> %s may gate '%s'; otherwise %s\n", x$signal, x$action, x$on_fail))
  invisible(x)
}
