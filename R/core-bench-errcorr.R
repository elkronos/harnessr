# core-bench-errcorr.R: how far the errors of a benchmark's arms go
# together. Two arms that fail on the same items add less than their
# accuracies suggest when they are combined or used to check each other, and
# a high accuracy for each can hide that they share one blind spot.

#' Correlated errors between the arms of a benchmark
#'
#' Says how far the arms of an [hr_benchmark()] fail on the same items, and
#' with the same wrong answer, and draws a sample of the items every arm got
#' wrong for a person to check by hand. It reads only the benchmark's rows
#' and sends nothing.
#'
#' The function reduces each arm to one result per item: an error when it was wrong on
#' more than half of its scored runs of the item. Items with no label (every
#' `correct` `NA`) are left out.
#'
#' \describe{
#'   \item{Phi within difficulty strata}{For each pair of arms, the phi
#'     coefficient (the correlation of two 0/1 error indicators over the
#'     items) within each stratum of item difficulty. Two arms both wrong on
#'     the hard items are correlated for that reason alone; within a stratum
#'     of items of like difficulty, the correlation that remains measures
#'     errors the two arms share beyond difficulty.
#'     Unless `strata` gives each item's stratum (as [hr_reference()]'s
#'     `strata` do), a pair's difficulty is the share of the *other* arms'
#'     scored runs on an item that were wrong, cut into `n_strata` groups at
#'     its quantiles. The pair's own runs are left out on purpose: a
#'     difficulty that counts them puts the items both arms got wrong in a
#'     stratum of their own, where phi is undefined, and leaves no shared
#'     error anywhere else, so the pooled phi could never be positive however
#'     much the two arms share. Each pair therefore has its own strata
#'     (`$pair_strata`). An item none of the other arms has a scored run of
#'     has no difficulty: it sits in a stratum named `"unrated"`, shown in
#'     `$phi` and left out of `phi_pooled`.
#'     With only two arms there are no other arms to read difficulty from.
#'     Then, unless `strata` is given, `n_strata` is not used: every item is
#'     in one stratum, `phi_pooled` is the plain phi over the items, not
#'     adjusted for difficulty, and `$note` says so.
#'     `phi_pooled` is the mean of the strata's phi weighted by their
#'     items, over strata where phi is defined (both arms right on some items
#'     and wrong on others); `items_pooled` counts the items in those
#'     strata, which can be far fewer than the items the pair shares.
#'     The adjustment is partial, and the bias that remains goes one way. A
#'     difficulty read from few other arms or few runs is a noisy measure of
#'     how hard an item is, so items of unlike difficulty still share a
#'     stratum, and two arms whose errors have nothing in common but item
#'     difficulty keep a `phi_pooled` above zero, between zero and the
#'     unstratified phi. With one or two other arms and one run most of the
#'     unstratified phi stays in; the bias shrinks as arms and runs are
#'     added. A positive default `phi_pooled` is therefore not by itself
#'     evidence of errors shared beyond difficulty: prefer `strata` from
#'     outside the runs when they exist. `$note` repeats this.}
#'   \item{Same wrong answer}{For each pair, of the items both got wrong
#'     where both gave an answer (`outcome` not `NA`), the share where they
#'     gave the same wrong answer (each arm's most frequent wrong outcome on
#'     the item, compared after case and surrounding space are set aside).}
#'   \item{Hand-check sample}{Up to `n_check` items every arm got wrong,
#'     drawn at random with `seed`, with each arm's wrong outcome, for a
#'     person to read. An item every arm got wrong may have a wrong label.}
#' }
#'
#' Yen's Q3, the residual correlation of a one-parameter item response model
#' fitted as a mixed model, is not computed: it would need a mixed-model
#' package (lme4) that harnessr does not depend on. `$q3` says so.
#'
#' @param bench An `hr_bench` from [hr_benchmark()] with at least two arms.
#' @param strata `NULL` to stratify by difficulty, or each item's stratum: a
#'   vector named by item, or one value per item in the order of
#'   `unique(bench$item)`.
#' @param n_strata The number of difficulty strata, when `strata` is `NULL`: a
#'   whole number from 1 to 10, default 3. Fewer are made when the items take
#'   fewer distinct difficulties or many items tie at one difficulty (but two
#'   or more whenever the difficulties differ), and one is made when the
#'   benchmark has only two arms (see Details).
#' @param n_check The number of items every arm got wrong to sample for a hand
#'   check: a whole number, 0 or more, default 10.
#' @param held_out `TRUE` (the default) reads only the rows that count as
#'   evidence (`reportable`, so not the dev split); `FALSE` reads every row.
#' @param seed The seed of the private random stream the sample is drawn
#'   with; the caller's random state is left as it was.
#' @return A list of class `hr_error_correlation`:
#'   \describe{
#'     \item{`phi`}{One row per pair of arms and stratum: `arm_a`, `arm_b`,
#'       `stratum`, `items`, `both_wrong`, `phi` (`NA` where undefined).}
#'     \item{`pairs`}{One row per pair of arms: `arm_a`, `arm_b`, `items`,
#'       `phi_pooled`, `items_pooled` (the items `phi_pooled` rests on:
#'       those in strata where phi is defined, without the `"unrated"`
#'       stratum), `both_wrong`, `both_answered` (of those, the items where
#'       both gave an outcome), `same_wrong` and `same_wrong_rate`.}
#'     \item{`check`}{The hand-check sample: `item` and one column per arm
#'       holding its wrong outcome. The column of an arm named `"item"` is
#'       named `"item.1"`, so the items stay in `item`.}
#'     \item{`all_wrong`}{The number of items every arm got wrong.}
#'     \item{`strata`}{Each item's stratum, named by item, when every pair
#'       uses the same strata (`strata` given, one stratum, or two arms);
#'       `NULL` when each pair has its own, which are in `pair_strata`.}
#'     \item{`pair_strata`}{A character matrix, one row per item and one
#'       column per pair (named `"arm_a|arm_b"`): the stratum the item is in
#'       for that pair.}
#'     \item{`stratified_by`}{`"strata"` (the caller's), `"other_arms"`
#'       (difficulty read from the arms outside each pair) or `"none"` (one
#'       stratum).}
#'     \item{`note`}{What the strata are and what `phi_pooled` can bear: it
#'       says when `phi_pooled` is not adjusted for difficulty, that the
#'       adjustment from other arms is partial and which way the rest goes,
#'       and, only when some items are unrated, how many.}
#'     \item{`q3`}{The reason Yen's Q3 is not given.}
#'   }
#' @references
#' Kim, E., Garg, A., Peng, K. and Garg, N. (2025). Correlated errors in
#' large language models. <https://arxiv.org/abs/2506.07962>
#' @seealso [hr_benchmark()], [hr_report()],
#'   `vignette("evaluate")`, section "Errors the arms share"
#' @export
#' @examples
#' ref <- hr_reference(sprintf("q%02d", 1:12), labels = rep("yes", 12),
#'                     cluster = sprintf("c%02d", 1:12), split = "test")
#' says <- function(name, wrong_on) hr_arm(name, function(item, ctx) {
#'   if (item %in% wrong_on) "no" else "yes"
#' })
#' arms <- list(says("arm_a", c("q01", "q02", "q03")),
#'              says("arm_b", c("q01", "q02", "q04")))
#' bench <- suppressWarnings(hr_benchmark(arms, ref, runs = 1, client = NULL))
#' ec <- hr_error_correlation(bench, n_strata = 1)
#' ec$pairs
#' ec$check
hr_error_correlation <- function(bench, strata = NULL, n_strata = 3L, n_check = 10L,
                                 held_out = TRUE, seed = 1L) {
  plain_args()
  if (!inherits(bench, "hr_bench")) {
    gr_abort("`bench` must be an hr_bench from hr_benchmark().", class = "gr_bad_setting")
  }
  whole <- function(x, lo, hi) is.numeric(x) && length(x) == 1L && !is.na(x) &&
    x == round(x) && x >= lo && x <= hi
  if (!whole(n_strata, 1, 10)) {
    gr_abort("`n_strata` must be a whole number from 1 to 10.", class = "gr_bad_setting")
  }
  if (!whole(n_check, 0, Inf)) {
    gr_abort("`n_check` must be a whole number, 0 or more.", class = "gr_bad_setting")
  }
  if (!is.logical(held_out) || length(held_out) != 1L || is.na(held_out)) {
    gr_abort("`held_out` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  d <- as.data.frame(bench)
  if (isTRUE(held_out) && "reportable" %in% names(d)) d <- d[d$reportable %in% TRUE, , drop = FALSE]
  d <- d[!is.na(d$correct), , drop = FALSE]
  arms <- unique(as.character(d$arm))
  if (length(arms) < 2L) {
    gr_abort(paste0("Error correlation needs scored runs of at least two arms",
                    if (isTRUE(held_out)) "; with held_out = TRUE the dev split is left out" else "",
                    "."), class = "gr_bad_setting")
  }
  items <- unique(as.character(d$item))
  # One result per arm and item: wrong on more than half of its runs. And
  # its most frequent wrong outcome, for comparing wrong answers.
  # The runs are counted once into item by arm tables. Subsetting the rows
  # for every arm and item made the work grow with the square of the items.
  dims <- list(items, arms)
  cell <- (match(as.character(d$arm), arms) - 1L) * length(items) +
    match(as.character(d$item), items)
  is_wrong <- !d$correct
  n_runs <- matrix(tabulate(cell, length(items) * length(arms)), length(items),
                   dimnames = dims)
  n_wrong <- matrix(tabulate(cell[is_wrong], length(items) * length(arms)), length(items),
                    dimnames = dims)
  wrong <- n_wrong / n_runs > 0.5
  wrong[n_runs == 0L] <- NA
  said <- matrix(NA_character_, length(items), length(arms), dimnames = dims)
  o <- as.character(d$outcome[is_wrong])
  o_cell <- cell[is_wrong][!is.na(o)]
  o <- enc2utf8(label_utf8(o[!is.na(o)]))
  if (length(o)) {
    # Count each wrong outcome in each cell, then keep the most frequent; a
    # tie goes to the outcome that sorts first, in the same order in every locale.
    answers <- sort(unique(o), method = "radix")
    counts <- rle(sort((o_cell - 1) * length(answers) + match(o, answers)))
    in_cell <- (counts$values - 1) %/% length(answers) + 1
    answer <- (counts$values - 1) %% length(answers) + 1
    first <- order(in_cell, -counts$lengths, answer)
    first <- first[!duplicated(in_cell[first])]
    said[in_cell[first]] <- answers[answer[first]]
  }
  # Strata: the caller's, or for each pair the difficulty the other arms'
  # runs show. The pair's own runs are left out: counting them conditions phi
  # on the sum of the two indicators it correlates, which forces it to zero
  # or below.
  if (is.null(strata)) {
    one <- stats::setNames(rep("1", length(items)), items)
    if (n_strata == 1) {
      by <- "none"
      note <- "One stratum: phi_pooled is the phi over all items, not adjusted for difficulty."
      strata_of <- function(p) one
    } else if (length(arms) == 2L) {
      by <- "none"
      note <- paste0("Two arms leave no other arm to read item difficulty from, so n_strata ",
                     "is not used: phi_pooled is the phi over all items, not adjusted for ",
                     "difficulty. Give `strata` to adjust.")
      strata_of <- function(p) one
    } else {
      by <- "other_arms"
      note <- paste0("Each pair is stratified by the share of the other arms' scored runs ",
                     "on an item that were wrong. That difficulty is noisy when the other ",
                     "arms or runs are few, which leaves phi_pooled biased upward, toward the ",
                     "unstratified phi; give `strata` to adjust by a difficulty from outside ",
                     "the runs.")
      strata_of <- function(p) {
        rest <- !(arms %in% p)
        difficulty <- rowSums(n_wrong[, rest, drop = FALSE]) /
          rowSums(n_runs[, rest, drop = FALSE])
        rated <- !is.na(difficulty)
        out <- stats::setNames(rep("unrated", length(items)), items)
        if (!any(rated)) return(out)
        out[rated] <- difficulty_strata(difficulty[rated], n_strata)
        out
      }
    }
  } else {
    by <- "strata"
    note <- "Stratified by the strata given."
    # One value per item of the benchmark, before the dev split and the
    # unscored items were left out.
    all_items <- unique(as.character(bench$item))
    if (is.null(names(strata)) && length(strata) == length(all_items)) names(strata) <- all_items
    # An item named twice is no harm while both give it the same stratum.
    if (!is.null(names(strata))) {
      given <- unique(data.frame(item = names(strata), stratum = as.character(strata),
                                 stringsAsFactors = FALSE))
      twice <- intersect(given$item[duplicated(given$item)], items)
      if (length(twice)) {
        gr_abort(sprintf("`strata` gives more than one stratum for: %s.",
                         paste(twice, collapse = ", ")), class = "gr_bad_setting")
      }
    }
    if (!is.null(names(strata))) st <- as.character(strata[items])
    else if (length(strata) == length(items)) st <- as.character(strata)
    else gr_abort("`strata` must be named by item, or give one value per item.",
                  class = "gr_bad_setting")
    names(st) <- items
    if (anyNA(st)) gr_abort("`strata` gives no stratum for some items.", class = "gr_bad_setting")
    strata_of <- function(p) st
  }
  norm <- function(x) fold_answer_case(trimws(x))
  pairs <- utils::combn(arms, 2L, simplify = FALSE)
  phi_rows <- list(); pair_rows <- list(); unrated <- integer(length(pairs))
  pair_strata <- matrix(NA_character_, length(items), length(pairs),
                        dimnames = list(items, vapply(pairs, paste, "", collapse = "|")))
  for (i in seq_along(pairs)) {
    p <- pairs[[i]]
    st <- strata_of(p)
    pair_strata[, i] <- st
    both <- !is.na(wrong[, p[1]]) & !is.na(wrong[, p[2]])
    x <- wrong[both, p[1]]; y <- wrong[both, p[2]]; s <- st[both]
    per <- lapply(sort(unique(s)), function(k) {
      in_k <- s == k
      data.frame(arm_a = p[1], arm_b = p[2], stratum = k, items = sum(in_k),
                 both_wrong = sum(x[in_k] & y[in_k]), phi = phi_coef(x[in_k], y[in_k]),
                 stringsAsFactors = FALSE)
    })
    per <- do.call(rbind, per)
    phi_rows[[length(phi_rows) + 1L]] <- per
    ok <- !is.na(per$phi) & !(by == "other_arms" & per$stratum == "unrated")
    if (by == "other_arms") unrated[i] <- sum(s == "unrated")
    bw <- both & wrong[, p[1]] %in% TRUE & wrong[, p[2]] %in% TRUE
    answered <- bw & !is.na(said[, p[1]]) & !is.na(said[, p[2]])
    same <- sum(norm(said[answered, p[1]]) == norm(said[answered, p[2]]))
    pair_rows[[length(pair_rows) + 1L]] <- data.frame(
      arm_a = p[1], arm_b = p[2], items = sum(both),
      phi_pooled = if (any(ok)) sum(per$phi[ok] * per$items[ok]) / sum(per$items[ok])
                   else NA_real_,
      items_pooled = sum(per$items[ok]),
      both_wrong = sum(bw), both_answered = sum(answered), same_wrong = same,
      same_wrong_rate = if (sum(answered)) same / sum(answered) else NA_real_,
      stringsAsFactors = FALSE)
  }
  if (any(unrated > 0L)) {
    note <- paste0(note, sprintf(paste0(
      " %d pair(s) have items in the \"unrated\" stratum (no other arm has a scored run of ",
      "them; up to %d items in a pair), which are left out of phi_pooled."),
      sum(unrated > 0L), max(unrated)))
  }
  all_wrong <- items[rowSums(!is.na(wrong)) == length(arms) &
                       rowSums(wrong %in% TRUE & !is.na(wrong)) == length(arms)]
  pick <- if (!length(all_wrong) || n_check == 0) character(0) else
    with_private_rng(seed, sample(all_wrong, min(length(all_wrong), n_check)))
  # An arm named "item" must not replace the item column: make.unique() gives
  # its column the name "item.1" (and keeps every arm's column apart).
  check <- data.frame(item = pick, stringsAsFactors = FALSE)
  arm_cols <- make.unique(c("item", arms))[-1L]
  for (j in seq_along(arms)) check[[arm_cols[j]]] <- unname(said[pick, arms[j]])
  rownames(check) <- NULL
  structure(list(
    phi = { out <- do.call(rbind, phi_rows); rownames(out) <- NULL; out },
    pairs = { out <- do.call(rbind, pair_rows); rownames(out) <- NULL; out },
    check = check, all_wrong = length(all_wrong),
    strata = if (by == "other_arms") NULL else st,
    pair_strata = pair_strata, stratified_by = by, note = note,
    q3 = paste0("Not computed: Yen's Q3 needs a one-parameter item response model fitted ",
                "as a mixed model, which needs lme4, a package harnessr does not depend on.")),
    class = "hr_error_correlation")
}

#' Difficulty strata: one per distinct difficulty when there are no more of
#' them than `n_strata` (quantile cuts would merge two values into one
#' stratum), else groups cut at the quantiles of the items' difficulties.
#' When ties collapse those cuts to a single group although the difficulties
#' differ (over half the items at one value, say), the cuts are taken at the
#' quantiles of the distinct values instead, which gives `n_strata` groups.
#' Labels count up from "1", the easiest.
#' @noRd
difficulty_strata <- function(difficulty, n_strata) {
  values <- sort(unique(difficulty))
  if (length(values) <= n_strata) return(as.character(match(difficulty, values)))
  probs <- seq(0, 1, length.out = n_strata + 1L)
  cuts <- unique(stats::quantile(difficulty, probs, names = FALSE))
  if (length(cuts) < 3L && n_strata >= 2) {
    cuts <- unique(stats::quantile(values, probs, names = FALSE))
  }
  if (length(cuts) < 2L) return(rep("1", length(difficulty)))
  as.character(cut(difficulty, cuts, include.lowest = TRUE, labels = FALSE))
}

#' The phi coefficient of two logical vectors: NA when either is constant.
#' @noRd
phi_coef <- function(x, y) {
  n11 <- sum(x & y); n00 <- sum(!x & !y); n10 <- sum(x & !y); n01 <- sum(!x & y)
  den <- sqrt(as.numeric(n11 + n10) * (n01 + n00) * (n11 + n01) * (n10 + n00))
  if (!is.finite(den) || den == 0) return(NA_real_)
  (as.numeric(n11) * n00 - as.numeric(n10) * n01) / den
}

#' @export
print.hr_error_correlation <- function(x, ...) {
  # "unrated" is where items without a difficulty wait, not a stratum of
  # difficulty; it counts only when it is a stratum the caller gave.
  own <- identical(x$stratified_by, "other_arms")
  n_st <- if (is.null(x$pair_strata)) length(unique(x$strata)) else
    max(apply(x$pair_strata, 2L, function(s) length(unique(s[!(own & s == "unrated")]))))
  cat("<hr_error_correlation>", nrow(x$pairs), "pair(s) of arms,",
      if (identical(x$stratified_by, "other_arms")) "up to" else NULL,
      n_st, "stratum(s)\n")
  print(x$pairs, row.names = FALSE)
  if (!is.null(x$note)) cat(strwrap(x$note), sep = "\n")
  cat(sprintf("%d item(s) every arm got wrong; %d in the hand-check sample.\n",
              x$all_wrong, nrow(x$check)))
  invisible(x)
}
