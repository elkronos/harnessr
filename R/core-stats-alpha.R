# core-stats-alpha.R: Krippendorff's alpha for any number of coders.

# Alpha below this many pairable items is not reported: it is unstable with
# few units.
.hr_alpha_min_items <- 30L

#' The coders branch of hr_agreement().
#' @noRd
agreement_coders <- function(coders, level, B, conf, seed) {
  m <- coder_matrix(coders, level)
  ka <- kripp_alpha(m$values, level = level, categories = m$categories)
  notes <- character(0)
  alpha <- ka$alpha
  ci <- c(NA_real_, NA_real_)
  if (ka$n_items < .hr_alpha_min_items) {
    notes <- c(notes, sprintf(
      "Only %d pairable item(s); alpha needs at least %d, so percent agreement is reported instead.",
      ka$n_items, .hr_alpha_min_items))
    alpha <- NA_real_
  } else if (is.na(alpha)) {
    notes <- c(notes, "Every value is the same, so alpha is undefined; percent agreement is reported instead.")
  } else if (B > 0 && ka$po == 1) {
    notes <- c(notes, paste("The coders agreed on every pair. Resampling these items cannot",
                            "estimate uncertainty, so the interval is missing."))
  } else if (B > 0) {
    ci <- kripp_boot(ka, B = B, conf = conf, seed = seed)
  }
  if (m$dropped) {
    notes <- c(notes, sprintf("%d item(s) with fewer than two labels are not pairable and were left out.",
                              m$dropped))
  }
  stats <- data.frame(statistic = c("percent agreement", "Krippendorff's alpha"),
                      estimate = c(ka$po, alpha), se = NA_real_,
                      lower = c(NA_real_, ci[1]), upper = c(NA_real_, ci[2]),
                      stringsAsFactors = FALSE)
  structure(list(type = "coders", level = level, n = ka$n_items, dropped = m$dropped,
                 coders = ncol(m$values), categories = m$categories,
                 table = ka$coincidence, stats = stats, po = ka$po, kappa = NA_real_,
                 alpha = alpha, paradox_flag = NA, positive = NULL, notes = notes,
                 conf = conf, bootstrap = list(B = as.integer(B), seed = seed)),
            class = "hr_agreement")
}

#' Labels as text, with numbers in plain digits: as.character() writes the
#' integer 100000 as "100000" and the double as "1e+05", which would make one
#' label two categories.
#' @noRd
agreement_text <- function(v) {
  if (!is.numeric(v)) return(as.character(v))
  u <- unique(v)
  label_text(u)[match(v, u)]
}

#' Label vectors ready to compare. When one of them holds numbers, a number
#' another holds as text or as a factor level in the form R writes it, "1e+05"
#' for 100000, is put in plain digits too, as agreement_text() puts the
#' numbers. Levels that become equal are merged. With no numbers among them
#' the labels are text, and stay as given.
#' @noRd
agreement_plain <- function(labels) {
  if (!any(vapply(labels, is.numeric, logical(1)))) return(labels)
  plain <- function(u) {
    i <- grep("^-?[0-9]([.][0-9]+)?e[+-][0-9]{2,3}$", u)
    u[i] <- label_text(as.numeric(u[i]))
    u
  }
  lapply(labels, function(v) {
    if (is.factor(v)) levels(v) <- plain(levels(v))
    else if (is.character(v)) v <- plain(v)
    v
  })
}

#' Coder labels as a matrix of category indices, with the categories.
#'
#' Nominal and ordinal labels become indices into the sorted (or factor
#' level) categories, with the coders' factor levels merged by
#' merge_levels(). At the ordinal level a label outside those levels is an
#' error, since nothing says where it ranks. Interval and ratio labels must be numeric and their
#' distinct values are the categories.
#' @noRd
coder_matrix <- function(coders, level) {
  if (!is.matrix(coders) && !is.data.frame(coders)) {
    gr_abort("`coders` must be a matrix or data frame, items in rows and coders in columns.",
             class = "gr_bad_setting")
  }
  cols <- if (is.data.frame(coders)) as.list(coders) else
    lapply(seq_len(ncol(coders)), function(j) coders[, j])
  if (length(cols) < 2L) gr_abort("`coders` needs at least two coders (columns).",
                                  class = "gr_bad_setting")
  if (!nrow(coders)) gr_abort("`coders` has no items (rows).", class = "gr_bad_setting")
  numeric_level <- level %in% c("interval", "ratio")
  if (numeric_level) {
    if (!all(vapply(cols, function(v) is.numeric(v) || all(is.na(v)), logical(1)))) {
      gr_abort(sprintf("The %s level needs numeric labels.", level), class = "gr_bad_setting")
    }
    # An empty text column must not coerce the numeric categories to text.
    cols <- lapply(cols, function(v) if (is.numeric(v)) v else rep(NA_real_, length(v)))
    vals <- sort(unique(unlist(lapply(cols, function(v) v[!is.na(v)]))))
    if (any(!is.finite(vals))) {
      gr_abort("Numeric labels must be finite or missing.", class = "gr_bad_setting")
    }
    if (level == "ratio" && any(vals < 0)) {
      gr_abort("The ratio level needs labels of zero or more.", class = "gr_bad_setting")
    }
    idx <- vapply(cols, function(v) match(v, vals), integer(nrow(coders)))
  } else {
    cols <- agreement_plain(cols)
    facs <- vapply(cols, is.factor, logical(1))
    vals <- if (any(facs)) merge_levels(lapply(cols[facs], levels), level) else character(0)
    cols <- lapply(cols, agreement_text)
    rest <- unique(unlist(lapply(cols, function(v) v[!is.na(v)])))
    extra <- setdiff(rest, vals)
    if (length(extra) && any(facs) && level == "ordinal") {
      gr_abort(sprintf(paste0("Some coders' labels are not among the levels of the coders that ",
                              "are factors (%s), so their place in the order is unknown. For the ",
                              "ordinal level give every coder a factor with the same levels in ",
                              "the same order."), paste(extra, collapse = ", ")),
               class = "gr_bad_setting")
    }
    # Numbers sort as numbers, so an ordinal 1-10 scale is not read as "1", "10", "2".
    if (length(extra)) {
      num <- suppressWarnings(as.numeric(extra))
      extra <- if (!anyNA(num)) extra[order(num)] else sort(extra, method = "radix")
    }
    vals <- c(vals, extra)
    idx <- vapply(cols, function(v) match(v, vals), integer(nrow(coders)))
  }
  idx <- matrix(idx, nrow = nrow(coders))
  pairable <- rowSums(!is.na(idx)) >= 2L
  list(values = idx[pairable, , drop = FALSE], categories = vals,
       dropped = sum(!pairable))
}

#' Merge the coders' factor levels into one order.
#'
#' Each coder's levels must keep their relative order in the merged order, so
#' levels low, high and low, mid, high merge to low, mid, high. The merge is a
#' topological sort of the "comes before" pairs within each coder's levels,
#' taking ties in order of first appearance. For the ordinal level the order
#' must be fixed by the coders' levels: conflicting orders (low, high and
#' high, low) or levels with no order between them (low, mid and low, high)
#' are an error. For other levels the order only names the categories, so
#' ties and conflicts fall back to order of first appearance.
#' @noRd
merge_levels <- function(lev_list, level) {
  all_lev <- unique(unlist(lev_list))
  if (length(lev_list) < 2L || length(unique(lev_list)) == 1L) return(all_lev)
  k <- length(all_lev)
  before <- matrix(FALSE, k, k)
  for (lv in lev_list) {
    i <- match(lv, all_lev)
    if (length(i) > 1L) before[cbind(i[-length(i)], i[-1L])] <- TRUE
  }
  out <- integer(0)
  left <- seq_len(k)
  while (length(left)) {
    free <- left[colSums(before[left, left, drop = FALSE]) == 0]
    if (level == "ordinal" && length(free) != 1L) {
      gr_abort(paste0(
        "The coders' factors carry levels that do not fix one order for the ordinal level (",
        paste(vapply(lev_list, paste, character(1), collapse = " < "), collapse = "; "),
        "). Give every coder a factor with the same levels in the same order."),
        class = "gr_bad_setting")
    }
    if (!length(free)) return(all_lev)
    out <- c(out, free[1L])
    left <- setdiff(left, free[1L])
  }
  all_lev[out]
}

#' Krippendorff's alpha from a matrix of category indices.
#'
#' Follows the coincidence-matrix computation: each pairable unit u with m_u
#' values adds 1 / (m_u - 1) to the coincidence cell of every ordered pair of
#' its values, n_c are the margins and n their total, and
#'   alpha = 1 - (n - 1) sum o_ck d_ck / sum n_c n_k d_ck
#' with d the squared difference of the level. A unit is kept as its few
#' (value, count) and (value pair, weight) rows in `units`, never as a K by K
#' block, so memory grows with the number of labels and not with items times
#' the square of the number of distinct values. Continuous scores, the normal
#' input of the interval and ratio levels, have about as many distinct values
#' as labels. The K by K coincidence matrix of the result is built once.
#' @noRd
kripp_alpha <- function(values, level = "nominal", categories = NULL) {
  values <- as.matrix(values)
  if (is.null(categories)) {
    categories <- sort(unique(as.vector(values[!is.na(values)])))
    values <- matrix(match(values, categories), nrow = nrow(values))
  }
  K <- length(categories)
  units <- kripp_units(values, K)
  o <- matrix(0, K, K, dimnames = list(categories, categories))
  if (length(units$pw)) {
    cell <- (units$pk - 1) * K + units$pc
    o[sort(unique(cell))] <- rowsum(units$pw, cell)[, 1L]
  }
  n <- sum(units$mu)
  alpha <- kripp_weighted(units, matrix(1, length(units$mu), 1L), K, level, categories)
  list(alpha = alpha, po = if (n > 0) sum(diag(o)) / n else NA_real_, coincidence = o,
       units = units, n_items = length(units$mu), K = K, level = level,
       categories = categories)
}

#' The pairable units of a matrix of category indices, in long form.
#'
#' `mu` is the number of values of each pairable unit. `eu`, `ec`, `en` are
#' one row per unit and distinct value: the unit, the value index and how
#' often the unit holds it. `pu`, `pc`, `pk`, `pw` are one row per unit and
#' ordered pair of its values with a weight above zero: the unit, the two
#' value indices and the unit's share of that coincidence cell.
#' @noRd
kripp_units <- function(values, K) {
  mu_all <- rowSums(!is.na(values))
  keep <- which(mu_all >= 2L)
  values <- values[keep, , drop = FALSE]
  mu <- as.numeric(mu_all[keep])
  empty <- list(mu = mu, eu = integer(0), ec = integer(0), en = numeric(0),
                pu = integer(0), pc = integer(0), pk = integer(0), pw = numeric(0))
  if (!length(keep)) return(empty)
  u <- as.vector(row(values)); v <- as.vector(values)
  ok <- !is.na(v); u <- u[ok]; v <- v[ok]
  ord <- order(u, v); u <- u[ord]; v <- v[ord]
  first <- c(TRUE, u[-1L] != u[-length(u)] | v[-1L] != v[-length(v)])
  start <- which(first)
  eu <- u[start]; ec <- v[start]
  en <- as.numeric(diff(c(start, length(u) + 1L)))
  # Entries of one unit are adjacent, so the pairs of a unit with d distinct
  # values are built for every such unit at once.
  d_unit <- tabulate(eu, length(mu))
  first_entry <- cumsum(c(1L, d_unit[-length(d_unit)]))
  pu <- pc <- pk <- pw <- vector("list", max(d_unit))
  for (d in sort(unique(d_unit))) {
    us <- which(d_unit == d)
    a <- rep(seq_len(d), times = d); b <- rep(seq_len(d), each = d)
    ia <- as.vector(outer(a - 1L, first_entry[us], "+"))
    ib <- as.vector(outer(b - 1L, first_entry[us], "+"))
    w <- en[ia] * (en[ib] - (ia == ib)) / (mu[eu[ia]] - 1)
    pos <- w > 0
    pu[[d]] <- eu[ia][pos]; pc[[d]] <- ec[ia][pos]; pk[[d]] <- ec[ib][pos]; pw[[d]] <- w[pos]
  }
  list(mu = mu, eu = eu, ec = ec, en = en, pu = unlist(pu), pc = unlist(pc),
       pk = unlist(pk), pw = unlist(pw))
}

# kripp_weighted() works on this many numbers at a time, so many replicates
# of many labels do not need one large matrix.
.hr_alpha_block <- 2e6

#' Alpha for weighted units: one value per column of `counts`.
#'
#' `counts` has a row per pairable unit and a column per replicate, the number
#' of times the replicate drew the unit; a column of ones is the data itself.
#' Observed and expected disagreement are sums over the rows of `units`, so a
#' replicate costs about as much as the data have labels. The ordinal metric
#' is the squared difference of the cumulative midpoints g_c of the
#' replicate's own margins, which equals Krippendorff's
#' (sum of n_g from c to k, less (n_c + n_k) / 2)^2. The ratio metric does
#' not split by value, so its expected disagreement costs K^2 per replicate,
#' taken in blocks of rows.
#' @noRd
kripp_weighted <- function(units, counts, K, level, categories) {
  B <- ncol(counts)
  out <- rep(NA_real_, B)
  if (!length(units$mu) || !B) return(out)
  x <- if (level %in% c("interval", "ratio")) as.numeric(categories) else NULL
  # Interval alpha does not change with a shift. Taking one of the values off
  # first keeps the digits of close scores that sit on a large offset.
  xi <- if (level == "interval" && length(x)) x - x[(length(x) + 1L) %/% 2L] else x
  # The observed disagreement of a unit does not depend on the replicate,
  # except for the ordinal level.
  d_unit <- if (level != "ordinal") {
    d <- switch(level,
      nominal = as.numeric(units$pc != units$pk),
      interval = (x[units$pc] - x[units$pk])^2,
      ratio = {
        s <- x[units$pc] + x[units$pk]
        ifelse(s == 0, 0, ((x[units$pc] - x[units$pk]) / s)^2)
      })
    as.vector(rowsum(c(units$pw * d, rep(0, length(units$mu))),
                     c(units$pu, seq_along(units$mu))))
  }
  rows <- max(length(units$eu), length(units$pu), K, 1L)
  step <- max(1L, as.integer(.hr_alpha_block %/% rows))
  for (from in seq(1L, B, by = step)) {
    cols <- from:min(B, from + step - 1L)
    cn <- counts[, cols, drop = FALSE]
    n <- as.vector(crossprod(cn, units$mu))
    ew <- cn[units$eu, , drop = FALSE] * units$en
    if (level == "ordinal") {
      nc <- matrix(0, K, length(cols))
      part <- rowsum(ew, units$ec)
      nc[as.integer(rownames(part)), ] <- part
      g <- apply(nc, 2L, cumsum) - nc / 2
      dim(g) <- dim(nc)
      do <- colSums(cn[units$pu, , drop = FALSE] * units$pw *
                      (g[units$pc, , drop = FALSE] - g[units$pk, , drop = FALSE])^2)
      ge <- g[units$ec, , drop = FALSE]
      centre <- colSums(ew * ge) / n
      de <- 2 * n * colSums(ew * (ge - rep(centre, each = nrow(ge)))^2)
    } else {
      do <- as.vector(crossprod(cn, d_unit))
      de <- switch(level,
        nominal = n^2 - colSums(rowsum(ew, units$ec)^2),
        interval = {
          part <- rowsum(ew, units$ec)
          values <- xi[as.integer(rownames(part))]
          centre <- colSums(part * values) / n
          # A single observed category has exactly zero disagreement,
          # even when the weighted mean rounds away from its value.
          varied <- colSums(part > 0) > 1L
          ifelse(varied, 2 * n * colSums(part * outer(values, centre, "-")^2), 0)
        },
        ratio = {
          part <- rowsum(ew, units$ec)
          used <- as.integer(rownames(part))
          xs <- x[used]
          blk <- max(1L, as.integer(.hr_alpha_block %/% length(xs)))
          tot <- numeric(length(cols))
          for (r0 in seq(1L, length(xs), by = blk)) {
            r <- r0:min(length(xs), r0 + blk - 1L)
            s <- outer(xs[r], xs, "+")
            dl <- ifelse(s == 0, 0, (outer(xs[r], xs, "-") / s)^2)
            tot <- tot + colSums(part[r, , drop = FALSE] * (dl %*% part))
          }
          tot
        })
    }
    ok <- n > 1 & de > 0
    out[cols[ok]] <- 1 - (n[ok] - 1) * do[ok] / de[ok]
  }
  out
}

#' Percentile bootstrap interval for alpha, resampling items.
#' @noRd
kripp_boot <- function(ka, B, conf, seed) {
  nu <- length(ka$units$mu)
  counts <- with_private_rng(seed, stats::rmultinom(B, nu, rep(1 / nu, nu)))
  al <- kripp_weighted(ka$units, counts, ka$K, ka$level, ka$categories)
  if (all(is.na(al))) return(c(NA_real_, NA_real_))
  a <- 1 - conf
  stats::quantile(al, c(a / 2, 1 - a / 2), names = FALSE, na.rm = TRUE, type = 7)
}
