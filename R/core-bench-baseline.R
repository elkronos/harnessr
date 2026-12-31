# core-bench-baseline.R: baselines that use no model calls.
#
# A comparison that only pits model configurations against each other can miss
# that a plain classifier trained on a few hundred labels does as well. These
# baselines are the floor every confirmatory report is read against: tf-idf
# features, a ridge-penalised logistic regression cross-fitted on the
# reference, and a simulated active-learning ranker for screening. All of it
# is base R and stats, so the floor is always available.

# ---- tf-idf -----------------------------------------------------------------

#' Lower-cased runs of letters and digits, one character vector per text.
#'
#' A combining mark (an accent, a vowel sign) belongs to the letter before it,
#' and an accent is joined to its letter first (compose_accents()), so a word
#' in Latin, Greek or Cyrillic script is one term however its accents are stored.
#' Bytes that are not valid UTF-8 become spaces rather than stopping the
#' regex; missing texts become empty documents. The encoding and the case
#' are read the same way in every locale, so the terms are too.
#' @noRd
baseline_tokens <- function(texts) {
  x <- readable_utf8(texts)
  x[is.na(x)] <- ""
  bad <- !validUTF8(x)
  if (any(bad)) x[bad] <- iconv(x[bad], "UTF-8", "UTF-8", sub = " ")
  x[is.na(x)] <- ""
  x <- compose_accents(fold_answer_case(x))
  regmatches(x, gregexpr("[\\p{L}\\p{N}][\\p{L}\\p{N}\\p{M}]*", x, perl = TRUE))
}

#' Lower-case letters and the accents after them as the one accented letter.
#'
#' Text from a PDF or from macOS can hold an accented letter as the letter and
#' a combining accent, or as a letter with one accent and a second accent
#' apart, in either order (Vietnamese from Windows-1258). Base R has no Unicode
#' normalisation, so this is that of the Latin, Greek and Cyrillic letters, by
#' the table .hr_accents: every letter is taken apart, its accents are put in
#' the order Unicode gives them, and what has a composed form is joined. Two
#' spellings of one letter so end alike whether they have one or not. Text of
#' other scripts stays as it is. `x` is valid UTF-8 and marked so.
#' @noRd
compose_accents <- function(x) {
  tab <- .hr_accents
  # Text with no accent apart and no second code for a letter is composed.
  odd <- paste0("[\\p{M}", intToUtf8(tab$twin), "]")
  for (i in which(grepl(odd, x, perl = TRUE))) {
    cp <- utf8ToInt(x[[i]])
    k <- match(cp, tab$twin)
    cp[!is.na(k)] <- tab$twin_of[k[!is.na(k)]]
    # A letter with two or three accents comes apart one accent at a time.
    repeat {
      k <- match(cp, tab$to)
      hit <- !is.na(k)
      if (!any(hit)) break
      end <- cumsum(1L + hit)
      cp <- rep(cp, 1L + hit)
      cp[end[hit] - 1L] <- tab$from[k[hit]]
      cp[end[hit]] <- tab$mark[k[hit]]
    }
    # Accents that do not touch (one above, one below) can be stored in any
    # order. Those of one class sit on each other: their order counts, and stays.
    class <- tab$class[match(cp, tab$marks)]
    class[is.na(class)] <- 0L
    cp <- cp[order(cumsum(class == 0L), class)]
    # The lower case of the Turkish dotted capital I is a plain i, which has its dot.
    cp <- cp[!(cp == 0x0307L & c(0L, cp[-length(cp)]) == 0x0069L)]
    # From the letter out: what a letter and its first accent make can take
    # the next accent.
    repeat {
      k <- match(paste(cp[-length(cp)], cp[-1L]), tab$pair)
      at <- which(!is.na(k))
      if (!length(at)) break
      cp[at] <- tab$to[k[at]]
      cp <- cp[-(at + 1L)]
    }
    x[[i]] <- intToUtf8(cp)
  }
  x
}

#' What compose_accents() knows of Unicode, lower case only. `from`, `mark`
#' and `to` are the code points of a letter, an accent and the letter they
#' make, for every Latin, Greek and Cyrillic letter that has a canonical
#' decomposition, and `pair` is the first two pasted. `twin` are second codes
#' for a letter, `twin_of`: the Greek letters with an oxia, the Greek numeral
#' sign, the iota written beside a capital, and the ohm, kelvin and angstrom
#' signs and the dotted capital I, which a C locale does not lower. `class` is the canonical
#' combining class of the accents `marks`.
#' @noRd
.hr_accents <- local({
  tab <- list(
    list(mark = 0x0300L,
         from = paste0("aeinouwy\u00e2\u00ea\u00f4\u00fc\u0103\u0113\u014d\u01a1\u01b0\u03b1\u03b5\u03b7\u03b9",
                       "\u03bf\u03c5\u03c9\u03ca\u03cb\u0435\u0438\u1f00\u1f01\u1f10\u1f11\u1f20\u1f21\u1f30",
                       "\u1f31\u1f40\u1f41\u1f50\u1f51\u1f60\u1f61"),
         to = paste0("\u00e0\u00e8\u00ec\u01f9\u00f2\u00f9\u1e81\u1ef3\u1ea7\u1ec1\u1ed3\u01dc\u1eb1\u1e15",
                     "\u1e51\u1edd\u1eeb\u1f70\u1f72\u1f74\u1f76\u1f78\u1f7a\u1f7c\u1fd2\u1fe2\u0450\u045d",
                     "\u1f02\u1f03\u1f12\u1f13\u1f22\u1f23\u1f32\u1f33\u1f42\u1f43\u1f52\u1f53\u1f62\u1f63")),
    list(mark = 0x0301L,
         from = paste0("acegiklmnoprsuwyz\u00e2\u00e5\u00e6\u00e7\u00ea\u00ef\u00f4\u00f5\u00f8\u00fc\u0103",
                       "\u0113\u014d\u0169\u01a1\u01b0\u03b1\u03b5\u03b7\u03b9\u03bf\u03c5\u03c9\u03ca\u03cb",
                       "\u03d2\u0433\u043a\u1f00\u1f01\u1f10\u1f11\u1f20\u1f21\u1f30\u1f31\u1f40\u1f41\u1f50",
                       "\u1f51\u1f60\u1f61"),
         to = paste0("\u00e1\u0107\u00e9\u01f5\u00ed\u1e31\u013a\u1e3f\u0144\u00f3\u1e55\u0155\u015b\u00fa",
                     "\u1e83\u00fd\u017a\u1ea5\u01fb\u01fd\u1e09\u1ebf\u1e2f\u1ed1\u1e4d\u01ff\u01d8\u1eaf",
                     "\u1e17\u1e53\u1e79\u1edb\u1ee9\u03ac\u03ad\u03ae\u03af\u03cc\u03cd\u03ce\u0390\u03b0",
                     "\u03d3\u0453\u045c\u1f04\u1f05\u1f14\u1f15\u1f24\u1f25\u1f34\u1f35\u1f44\u1f45\u1f54",
                     "\u1f55\u1f64\u1f65")),
    list(mark = 0x0302L,
         from = "aceghijosuwyz\u1ea1\u1eb9\u1ecd",
         to = "\u00e2\u0109\u00ea\u011d\u0125\u00ee\u0135\u00f4\u015d\u00fb\u0175\u0177\u1e91\u1ead\u1ec7\u1ed9"),
    list(mark = 0x0303L,
         from = "aeinouvy\u00e2\u00ea\u00f4\u0103\u01a1\u01b0",
         to = "\u00e3\u1ebd\u0129\u00f1\u00f5\u0169\u1e7d\u1ef9\u1eab\u1ec5\u1ed7\u1eb5\u1ee1\u1eef"),
    list(mark = 0x0304L,
         from = paste0("aegiouy\u00e4\u00e6\u00f5\u00f6\u00fc\u01eb\u0227\u022f\u03b1\u03b9\u03c5\u0438\u0443",
                       "\u1e37\u1e5b"),
         to = paste0("\u0101\u0113\u1e21\u012b\u014d\u016b\u0233\u01df\u01e3\u022d\u022b\u01d6\u01ed\u01e1",
                     "\u0231\u1fb1\u1fd1\u1fe1\u04e3\u04ef\u1e39\u1e5d")),
    list(mark = 0x0306L,
         from = "aegiou\u0229\u03b1\u03b9\u03c5\u0430\u0435\u0436\u0438\u0443\u1ea1",
         to = "\u0103\u0115\u011f\u012d\u014f\u016d\u1e1d\u1fb0\u1fd0\u1fe0\u04d1\u04d7\u04c2\u0439\u045e\u1eb7"),
    list(mark = 0x0307L,
         from = "abcdefghmnoprstwxyz\u015b\u0161\u017f\u1e63",
         to = paste0("\u0227\u1e03\u010b\u1e0b\u0117\u1e1f\u0121\u1e23\u1e41\u1e45\u022f\u1e57\u1e59\u1e61",
                     "\u1e6b\u1e87\u1e8b\u1e8f\u017c\u1e65\u1e67\u1e9b\u1e69")),
    list(mark = 0x0308L,
         from = paste0("aehiotuwxy\u00f5\u016b\u03b9\u03c5\u03d2\u0430\u0435\u0436\u0437\u0438\u043e\u0443\u0447",
                       "\u044b\u044d\u0456\u04d9\u04e9"),
         to = paste0("\u00e4\u00eb\u1e27\u00ef\u00f6\u1e97\u00fc\u1e85\u1e8d\u00ff\u1e4f\u1e7b\u03ca\u03cb",
                     "\u03d4\u04d3\u0451\u04dd\u04df\u04e5\u04e7\u04f1\u04f5\u04f9\u04ed\u0457\u04db\u04eb")),
    list(mark = 0x0309L,
         from = "aeiouy\u00e2\u00ea\u00f4\u0103\u01a1\u01b0",
         to = "\u1ea3\u1ebb\u1ec9\u1ecf\u1ee7\u1ef7\u1ea9\u1ec3\u1ed5\u1eb3\u1edf\u1eed"),
    list(mark = 0x030aL,
         from = "auwy",
         to = "\u00e5\u016f\u1e98\u1e99"),
    list(mark = 0x030bL,
         from = "ou\u0443",
         to = "\u0151\u0171\u04f3"),
    list(mark = 0x030cL,
         from = "acdeghijklnorstuz\u00fc\u0292",
         to = paste0("\u01ce\u010d\u010f\u011b\u01e7\u021f\u01d0\u01f0\u01e9\u013e\u0148\u01d2\u0159\u0161",
                     "\u0165\u01d4\u017e\u01da\u01ef")),
    list(mark = 0x030fL,
         from = "aeioru\u0475",
         to = "\u0201\u0205\u0209\u020d\u0211\u0215\u0477"),
    list(mark = 0x0311L,
         from = "aeioru",
         to = "\u0203\u0207\u020b\u020f\u0213\u0217"),
    list(mark = 0x0313L,
         from = "\u03b1\u03b5\u03b7\u03b9\u03bf\u03c1\u03c5\u03c9",
         to = "\u1f00\u1f10\u1f20\u1f30\u1f40\u1fe4\u1f50\u1f60"),
    list(mark = 0x0314L,
         from = "\u03b1\u03b5\u03b7\u03b9\u03bf\u03c1\u03c5\u03c9",
         to = "\u1f01\u1f11\u1f21\u1f31\u1f41\u1fe5\u1f51\u1f61"),
    list(mark = 0x031bL,
         from = "ou",
         to = "\u01a1\u01b0"),
    list(mark = 0x0323L,
         from = "abdehiklmnorstuvwyz\u01a1\u01b0",
         to = paste0("\u1ea1\u1e05\u1e0d\u1eb9\u1e25\u1ecb\u1e33\u1e37\u1e43\u1e47\u1ecd\u1e5b\u1e63\u1e6d",
                     "\u1ee5\u1e7f\u1e89\u1ef5\u1e93\u1ee3\u1ef1")),
    list(mark = 0x0324L,
         from = "u",
         to = "\u1e73"),
    list(mark = 0x0325L,
         from = "a",
         to = "\u1e01"),
    list(mark = 0x0326L,
         from = "st",
         to = "\u0219\u021b"),
    list(mark = 0x0327L,
         from = "cdeghklnrst",
         to = "\u00e7\u1e11\u0229\u0123\u1e29\u0137\u013c\u0146\u0157\u015f\u0163"),
    list(mark = 0x0328L,
         from = "aeiou",
         to = "\u0105\u0119\u012f\u01eb\u0173"),
    list(mark = 0x032dL,
         from = "delntu",
         to = "\u1e13\u1e19\u1e3d\u1e4b\u1e71\u1e77"),
    list(mark = 0x032eL,
         from = "h",
         to = "\u1e2b"),
    list(mark = 0x0330L,
         from = "eiu",
         to = "\u1e1b\u1e2d\u1e75"),
    list(mark = 0x0331L,
         from = "bdhklnrtz",
         to = "\u1e07\u1e0f\u1e96\u1e35\u1e3b\u1e49\u1e5f\u1e6f\u1e95"),
    list(mark = 0x0342L,
         from = paste0("\u03b1\u03b7\u03b9\u03c5\u03c9\u03ca\u03cb\u1f00\u1f01\u1f20\u1f21\u1f30\u1f31\u1f50",
                       "\u1f51\u1f60\u1f61"),
         to = paste0("\u1fb6\u1fc6\u1fd6\u1fe6\u1ff6\u1fd7\u1fe7\u1f06\u1f07\u1f26\u1f27\u1f36\u1f37\u1f56",
                     "\u1f57\u1f66\u1f67")),
    list(mark = 0x0345L,
         from = paste0("\u03ac\u03ae\u03b1\u03b7\u03c9\u03ce\u1f00\u1f01\u1f02\u1f03\u1f04\u1f05\u1f06\u1f07",
                       "\u1f20\u1f21\u1f22\u1f23\u1f24\u1f25\u1f26\u1f27\u1f60\u1f61\u1f62\u1f63\u1f64\u1f65",
                       "\u1f66\u1f67\u1f70\u1f74\u1f7c\u1fb6\u1fc6\u1ff6"),
         to = paste0("\u1fb4\u1fc4\u1fb3\u1fc3\u1ff3\u1ff4\u1f80\u1f81\u1f82\u1f83\u1f84\u1f85\u1f86\u1f87",
                     "\u1f90\u1f91\u1f92\u1f93\u1f94\u1f95\u1f96\u1f97\u1fa0\u1fa1\u1fa2\u1fa3\u1fa4\u1fa5",
                     "\u1fa6\u1fa7\u1fb2\u1fc2\u1ff2\u1fb7\u1fc7\u1ff7"))
  )
  from <- unlist(lapply(tab, function(a) utf8ToInt(a$from)))
  mark <- unlist(lapply(tab, function(a) rep(a$mark, nchar(a$from, "chars"))))
  marks <- 0x0300:0x036f
  class <- rep(230L, length(marks))
  put <- function(at, to) class[match(at, marks)] <<- to
  put(0x034f, 0L)
  put(0x0334:0x0338, 1L)
  put(c(0x0321:0x0322, 0x0327:0x0328), 202L)
  put(0x031b, 216L)
  put(c(0x0316:0x0319, 0x031c:0x0320, 0x0323:0x0326, 0x0329:0x0333, 0x0339:0x033c, 0x0347:0x0349,
        0x034d:0x034e, 0x0353:0x0356, 0x0359:0x035a), 220L)
  put(c(0x0315, 0x031a, 0x0358), 232L)
  put(c(0x035c, 0x035f, 0x0362), 233L)
  put(c(0x035d:0x035e, 0x0360:0x0361), 234L)
  put(0x0345, 240L)
  list(from = from, mark = mark, pair = paste(from, mark),
       to = unlist(lapply(tab, function(a) utf8ToInt(a$to))),
       twin = utf8ToInt("\u0130\u0374\u1f71\u1f73\u1f75\u1f77\u1f79\u1f7b\u1f7d\u1fbe\u1fd3\u1fe3\u2126\u212a\u212b"),
       twin_of = utf8ToInt("i\u02b9\u03ac\u03ad\u03ae\u03af\u03cc\u03cd\u03ce\u03b9\u0390\u03b0\u03c9k\u00e5"),
       marks = marks, class = class)
})

#' Stop unless `texts` is a character vector of at least `min` texts.
#' @noRd
check_texts <- function(texts, min = 2L) {
  if (!is.character(texts) || length(texts) < min) {
    gr_abort(sprintf("`texts` must be a character vector of at least %d texts.", min),
             class = "gr_bad_setting")
  }
  invisible(texts)
}

#' Stop unless `x` is one whole number of at least `min`. Returned as an
#' integer, the largest one when `x` is past the integer range.
#' @noRd
check_count <- function(x, what, min = 1L) {
  if (!is.numeric(x) || length(x) != 1L || is.na(x) || !is.finite(x) || x < min ||
      x != round(x)) {
    gr_abort(sprintf("`%s` must be one whole number, at least %d.", what, min),
             class = "gr_bad_setting")
  }
  invisible(as.integer(min(x, .Machine$integer.max)))
}

#' Vocabulary and inverse document frequencies from tokenised training texts.
#'
#' Terms in fewer than `min_df` texts are dropped. When more than
#' `max_features` remain, the most frequent across the set are kept (ties by
#' document frequency, then by the term in C-locale order, so the cut does not
#' depend on the session locale). The idf is the smoothed form
#' log((1 + n) / (1 + df)) + 1.
#' @noRd
tfidf_fit <- function(tokens, min_df, max_features) {
  n <- length(tokens)
  df <- table(unlist(lapply(tokens, unique), use.names = FALSE))
  vocab <- names(df)[df >= min_df]
  if (!length(vocab)) {
    gr_abort(sprintf(paste0("No term appears in at least %d of the %d texts, so there are no ",
                            "features. Lower `min_df` or give longer texts."), min_df, n),
             class = "hr_baseline_no_terms")
  }
  if (length(vocab) > max_features) {
    tot <- table(unlist(tokens, use.names = FALSE))[vocab]
    keep <- order(-as.numeric(tot), -as.numeric(df[vocab]), vocab, method = "radix")
    vocab <- vocab[keep[seq_len(max_features)]]
  }
  vocab <- sort(vocab, method = "radix")
  idf <- log((1 + n) / (1 + as.numeric(df[vocab]))) + 1
  names(idf) <- vocab
  idf
}

#' Row-normalised tf-idf matrix of tokenised texts over a fixed vocabulary.
#'
#' Counts are placed with one tabulate() over linear indices; a text with no
#' term from the vocabulary stays a row of zeros.
#' @noRd
tfidf_apply <- function(tokens, idf) {
  n <- length(tokens)
  vocab <- names(idf)
  v <- length(vocab)
  if (as.double(n) * v > .Machine$integer.max) {
    gr_abort(sprintf(paste0("A dense %d by %d matrix is too large. Lower `max_features` or ",
                            "split the texts."), n, v), class = "gr_bad_setting")
  }
  col <- match(unlist(tokens, use.names = FALSE), vocab)
  row <- rep.int(seq_len(n), lengths(tokens))
  ok <- !is.na(col)
  m <- matrix(tabulate((col[ok] - 1L) * n + row[ok], nbins = n * v), n, v,
              dimnames = list(NULL, vocab))
  m <- m * rep(idf, each = n)
  norm <- sqrt(rowSums(m^2))
  pos <- norm > 0
  m[pos, ] <- m[pos, , drop = FALSE] / norm[pos]
  m
}

#' Tf-idf features from texts
#'
#' Turns texts into an l2-normalised tf-idf matrix, the feature set the
#' baselines [hr_baseline_classifier()] and [hr_baseline_ranker()] use.
#'
#' * Tokens are runs of letters and digits after lower-casing (`"COVID-19"`
#'   gives `"covid"` and `"19"`), with the accents and vowel signs of a letter
#'   kept in its word. A Latin, Greek or Cyrillic letter with accents gives the
#'   same term whether the text stores it as one character or as several, in
#'   any order that Unicode counts as the same. Other scripts are read as they
#'   are stored. There is no stemming and no stop word list.
#' * A term is kept when it appears in at least `min_df` texts. If more than
#'   `max_features` terms pass, the most frequent across all texts are kept.
#' * The weight of term j in text i is tf(i, j) * idf(j), where tf is the raw
#'   count and idf(j) = log((1 + n) / (1 + df(j))) + 1, with n texts and df(j)
#'   the number of texts containing j. This is the smoothed idf of
#'   scikit-learn's `TfidfVectorizer`, which ASReview uses.
#' * Each row is then divided by its Euclidean norm. A text with no kept term
#'   is a row of zeros.
#'
#' The result is an ordinary dense base R matrix, which suits the sizes a
#' benchmark reference or a screening set has (a few thousand texts by at most
#' `max_features` terms is tens of megabytes). For a corpus of millions, use a
#' sparse tool.
#'
#' @param texts Character vector of texts. `NA` is read as an empty text.
#' @param min_df Smallest number of texts a term must appear in.
#' @param max_features Largest number of terms kept.
#' @return A numeric matrix with one row per text (named by `names(texts)`
#'   when present) and one column per term, in C-locale order. The idf
#'   weights are attached as the named vector `attr(, "idf")`.
#' @seealso `vignette("evaluate")`, section "Baselines without a model"
#' @family baselines
#' @export
#' @examples
#' m <- hr_tfidf(c("Masks cut infection.", "Masks and handwashing.",
#'                 "Handwashing cut infection."))
#' round(m, 3)
#' attr(m, "idf")
hr_tfidf <- function(texts, min_df = 2, max_features = 5000) {
  plain_args()
  check_texts(texts, min = 1L)
  min_df <- check_count(min_df, "min_df")
  max_features <- check_count(max_features, "max_features")
  tokens <- baseline_tokens(texts)
  idf <- tfidf_fit(tokens, min_df, max_features)
  m <- tfidf_apply(tokens, idf)
  rownames(m) <- names(texts)
  attr(m, "idf") <- idf
  m
}

# ---- ridge logistic regression ----------------------------------------------

#' Weighted ridge least squares with an unpenalised intercept.
#'
#' Minimises sum(w * (z - b0 - X b)^2) + lambda * sum(b^2). Centring X and z
#' by their weighted means profiles the intercept out exactly. With more
#' columns than rows the p by p system is replaced by an n by n one through
#' (lambda I + A'WA)^-1 A' = A' (lambda I + W A A')^-1, so a few hundred
#' labelled texts against thousands of terms costs a few hundred squared.
#' @noRd
weighted_ridge <- function(X, z, w, lambda) {
  sw <- sum(w)
  xm <- colSums(X * w) / sw
  zm <- sum(w * z) / sw
  Xc <- X - rep(xm, each = nrow(X))
  zc <- z - zm
  if (ncol(X) <= nrow(X)) {
    A <- crossprod(Xc, Xc * w)
    diag(A) <- diag(A) + lambda
    beta <- drop(solve(A, crossprod(Xc, w * zc)))
  } else {
    M <- tcrossprod(Xc) * w
    diag(M) <- diag(M) + lambda
    beta <- drop(crossprod(Xc, solve(M, w * zc)))
  }
  list(b0 = zm - sum(xm * beta), beta = beta)
}

#' Penalised negative log-likelihood of a logistic model.
#' @noRd
ridge_objective <- function(eta, y, beta, lambda) {
  softplus <- pmax(eta, 0) + log1p(exp(-abs(eta)))
  sum(softplus - y * eta) + lambda / 2 * sum(beta^2)
}

#' Ridge-penalised logistic regression by iteratively reweighted least squares.
#'
#' Maximises sum(log-likelihood) - lambda / 2 * sum(beta^2), intercept not
#' penalised. Each step is the weighted ridge fit to the working response
#' z = eta + (y - mu) / w with w = mu (1 - mu), which is the Newton step for
#' this objective; a step that raises the objective is halved until it does
#' not, so the fit cannot diverge on separable data. `start` warm-starts from
#' an earlier fit, which the ranker uses after each batch.
#' @noRd
ridge_logistic <- function(X, y, lambda, start = NULL, maxit = 100L, tol = 1e-8) {
  if (is.null(start)) {
    b0 <- stats::qlogis(min(max(mean(y), 1e-4), 1 - 1e-4))
    beta <- numeric(ncol(X))
  } else {
    b0 <- start$b0
    beta <- start$beta
  }
  eta <- drop(b0 + X %*% beta)
  obj <- ridge_objective(eta, y, beta, lambda)
  iter <- 0L
  for (iter in seq_len(maxit)) {
    mu <- stats::plogis(eta)
    w <- pmax(mu * (1 - mu), 1e-10)
    fit <- weighted_ridge(X, eta + (y - mu) / w, w, lambda)
    step <- 1
    repeat {
      nb0 <- b0 + step * (fit$b0 - b0)
      nbeta <- beta + step * (fit$beta - beta)
      neta <- drop(nb0 + X %*% nbeta)
      nobj <- ridge_objective(neta, y, nbeta, lambda)
      if (nobj <= obj + 1e-12 * abs(obj) || step < 1e-6) break
      step <- step / 2
    }
    done <- abs(obj - nobj) <= tol * (abs(nobj) + tol)
    b0 <- nb0; beta <- nbeta; eta <- neta; obj <- nobj
    if (done) break
  }
  list(b0 = b0, beta = beta, iterations = iter, objective = obj)
}

#' Predicted probabilities from a ridge_logistic() fit.
#' @noRd
ridge_predict <- function(fit, X) stats::plogis(drop(fit$b0 + X %*% fit$beta))

#' Multinomial naive Bayes on non-negative features, as P(relevant).
#'
#' Term weights per class are the summed feature values plus Laplace
#' smoothing `alpha`, normalised; the class prior is the training share.
#' @noRd
nb_fit <- function(X, y, alpha = 1) {
  pos <- colSums(X[y == 1, , drop = FALSE]) + alpha
  neg <- colSums(X[y == 0, , drop = FALSE]) + alpha
  list(w = log(pos / sum(pos)) - log(neg / sum(neg)),
       b0 = log(mean(y)) - log(1 - mean(y)))
}

#' @noRd
nb_predict <- function(fit, X) stats::plogis(drop(fit$b0 + X %*% fit$w))

# ---- labels and folds -------------------------------------------------------

#' Labels as a factor with at least two levels and no missing values.
#' @noRd
baseline_labels <- function(labels, n) {
  labels <- int64_text(labels)
  if (length(labels) != n) {
    gr_abort(sprintf("`labels` has %d values for %d texts.", length(labels), n),
             class = "gr_bad_setting")
  }
  if (anyNA(labels)) gr_abort("`labels` must not contain NA.", class = "gr_bad_setting")
  f <- if (is.factor(labels)) droplevels(labels) else {
    # Levels in an order every locale shares: the folds are dealt label by label in it.
    text <- split_id_text(labels)
    factor(text, levels = sort_radix(unique(text)))
  }
  if (nlevels(f) < 2L) {
    gr_abort("`labels` must have at least two distinct values.", class = "gr_bad_setting")
  }
  f
}

#' Assign each item to a fold, under the private seed.
#'
#' Without clusters, items are shuffled within each label and dealt to the
#' folds in turn, so every fold has close to the overall label mix. With
#' clusters, whole clusters are shuffled and dealt, so no cluster is split
#' between training and test.
#' @noRd
baseline_folds <- function(labels, cluster, folds, seed) {
  n <- length(labels)
  with_private_rng(seed, {
    if (is.null(cluster)) {
      idx <- unlist(lapply(split(seq_len(n), labels), function(i) i[sample.int(length(i))]),
                    use.names = FALSE)
      out <- integer(n)
      out[idx] <- rep_len(seq_len(folds), n)
      out
    } else {
      ids <- unique(cluster)
      ids <- ids[sample.int(length(ids))]
      rep_len(seq_len(folds), length(ids))[match(cluster, ids)]
    }
  })
}

# ---- classifier -------------------------------------------------------------

#' Cross-fitted text classifier baseline
#'
#' A ridge-penalised logistic regression on tf-idf features, fitted fold by
#' fold so that every prediction comes from a model that never saw the item.
#' Its accuracy is the floor a model configuration has to beat: a classifier
#' trained on the same labels costs no model calls.
#'
#' **Folds.** Items are dealt to `folds` folds under `seed`. Without
#' `cluster`, the deal is stratified by label. With `cluster` (a document id,
#' a source), whole clusters are dealt, so items that share a cluster are never
#' split between training and test; with fewer clusters than `folds`, there is
#' one fold per cluster. For each fold, the vocabulary and idf weights are
#' fitted on the training texts only ([hr_tfidf()] with `min_df` and
#' `max_features`) and applied to the held-out texts, so no word statistics
#' from a test text reach its model.
#'
#' **Model.** For two labels, one logistic regression of the second level
#' against the first. Its coefficients maximise
#' sum_i log L_i - (lambda / 2) * sum_j beta_j^2, with the intercept not
#' penalised, fitted by iteratively reweighted least squares (each step a
#' weighted ridge solve on the working response) with step halving. `lambda = 1` is the same
#' penalty as scikit-learn's `LogisticRegression` default (`C = 1`). For more
#' than two labels, one model per label against the rest, with the
#' probabilities divided by their sum; a label missing from a training fold
#' gets probability 0 there. The predicted label is the most probable one,
#' the first in level order on a tie.
#'
#' **Accuracy.** The share of items whose predicted label equals the given
#' one, with a Wilson interval from [hr_prop_ci()]. The interval treats items
#' as independent; with `cluster`, read it as too narrow when clusters are
#' large, and use the out-of-fold predictions in a benchmark report for a
#' clustered interval.
#'
#' @param texts Character vector, one text per item.
#' @param labels The label of each item: a factor, character, logical or
#'   numeric vector with at least two distinct values and no `NA`. The classes
#'   keep a factor's level order; other labels are ordered as text in C-locale
#'   order, so the folds are the same in every locale.
#' @param folds Number of folds, at least 2.
#' @param cluster Optional cluster of each item; folds then keep clusters
#'   whole.
#' @param seed Seed for the fold deal, run on a private random stream so the
#'   session's stream does not move.
#' @param lambda Ridge penalty, a positive number.
#' @param min_df,max_features Passed to the tf-idf fit of each fold.
#' @return An `hr_baseline_classifier`, a list with:
#'   * `predictions`: one row per item with `item` (position), `id`
#'     (`names(texts)`, or the position), `fold`, `label`, `predicted` and
#'     `correct`.
#'   * `prob`: the out-of-fold probability matrix, one column per label.
#'   * `folds`: one row per fold with `fold`, `n_train`, `n_test` and
#'     `n_terms`.
#'   * `train_items`: the training item positions of each fold.
#'   * `accuracy`: the [hr_prop_ci()] row for the out-of-fold accuracy.
#'   * `classes`, `settings` and `note`.
#' @seealso `vignette("evaluate")`, section "Baselines without a model"
#' @family baselines
#' @export
#' @examples
#' texts <- c(paste("trial randomised placebo", c("adults", "children", "elderly")),
#'            paste("survey interview opinion", c("adults", "children", "elderly")),
#'            paste("randomised placebo trial", c("women", "men")),
#'            paste("opinion survey interview", c("women", "men")))
#' labels <- rep(c("trial", "survey", "trial", "survey"), c(3, 3, 2, 2))
#' fit <- hr_baseline_classifier(texts, labels, folds = 2)
#' fit
#' fit$predictions
hr_baseline_classifier <- function(texts, labels, folds = 5, cluster = NULL, seed = 1,
                                   lambda = 1, min_df = 2, max_features = 5000) {
  plain_args()
  check_texts(texts)
  n <- length(texts)
  labels <- baseline_labels(labels, n)
  folds <- check_count(folds, "folds", min = 2L)
  check_positive(lambda, "lambda")
  min_df <- check_count(min_df, "min_df")
  max_features <- check_count(max_features, "max_features")
  if (!is.numeric(seed) || length(seed) != 1L || is.na(seed)) {
    gr_abort("`seed` must be one number.", class = "gr_bad_setting")
  }
  note <- character()
  if (!is.null(cluster)) {
    cluster <- plain_int64(cluster)
    if (length(cluster) != n || unnamed_cluster(cluster)) {
      gr_abort("`cluster` must have one non-missing value per text.", class = "gr_bad_setting")
    }
    n_clusters <- length(unique(cluster))
    if (n_clusters < 2L) {
      gr_abort("`cluster` must have at least two distinct values to make folds.",
               class = "gr_bad_setting")
    }
    if (n_clusters < folds) {
      note <- c(note, sprintf("%d clusters, so %d folds rather than %d", n_clusters,
                              n_clusters, folds))
      folds <- n_clusters
    }
  } else if (folds > n) {
    gr_abort(sprintf("`folds` (%d) is more than the number of texts (%d).", folds, n),
             class = "gr_bad_setting")
  }
  fold <- baseline_folds(labels, cluster, folds, seed)
  classes <- levels(labels)
  k <- length(classes)
  tokens <- baseline_tokens(texts)
  prob <- matrix(NA_real_, n, k, dimnames = list(NULL, classes))
  fold_rows <- vector("list", folds)
  train_items <- vector("list", folds)
  for (f in seq_len(folds)) {
    test <- which(fold == f)
    train <- which(fold != f)
    train_items[[f]] <- train
    idf <- tfidf_fit(tokens[train], min_df, max_features)
    Xtr <- tfidf_apply(tokens[train], idf)
    Xte <- tfidf_apply(tokens[test], idf)
    ytr <- labels[train]
    # A fold whose training part lacks a label predicts it with probability 0,
    # which can drive accuracy to 0 with no other sign of why.
    missing <- setdiff(classes, as.character(ytr))
    if (length(missing) > 0L) {
      note <- c(note, sprintf("fold %d trains without label(s) %s, so it cannot predict them",
                              f, paste(missing, collapse = ", ")))
    }
    one <- function(cls) {
      y <- as.numeric(ytr == cls)
      if (all(y == y[1])) return(rep(y[1], length(test)))
      ridge_predict(ridge_logistic(Xtr, y, lambda), Xte)
    }
    if (k == 2L) {
      p2 <- one(classes[2])
      p <- cbind(1 - p2, p2)
    } else {
      p <- vapply(classes, one, numeric(length(test)))
      p <- matrix(p, nrow = length(test))
      s <- rowSums(p)
      p[s > 0, ] <- p[s > 0, , drop = FALSE] / s[s > 0]
      p[s == 0, ] <- 1 / k
    }
    prob[test, ] <- p
    fold_rows[[f]] <- data.frame(fold = f, n_train = length(train), n_test = length(test),
                                 n_terms = length(idf))
  }
  predicted <- classes[max.col(prob, ties.method = "first")]
  correct <- predicted == as.character(labels)
  ids <- if (is.null(names(texts))) as.character(seq_len(n)) else names(texts)
  structure(list(
    predictions = data.frame(item = seq_len(n), id = ids, fold = fold,
                             label = as.character(labels), predicted = predicted,
                             correct = correct, stringsAsFactors = FALSE),
    prob = prob,
    folds = do.call(rbind, fold_rows),
    train_items = train_items,
    accuracy = hr_prop_ci(sum(correct), n),
    classes = classes,
    settings = list(folds = folds, clustered = !is.null(cluster), seed = seed,
                    lambda = lambda, min_df = min_df, max_features = max_features,
                    model = if (k == 2L) "ridge logistic" else "ridge logistic, one-vs-rest"),
    note = note
  ), class = "hr_baseline_classifier")
}

#' @rdname hr_baseline_classifier
#' @param x An `hr_baseline_classifier`.
#' @param ... Not used.
#' @export
print.hr_baseline_classifier <- function(x, ...) {
  a <- x$accuracy
  cat(sprintf("<hr_baseline_classifier> %s, %d labels, %d folds%s\n", x$settings$model,
              length(x$classes), x$settings$folds,
              if (x$settings$clustered) " by cluster" else ""))
  cat(sprintf("  accuracy: %.3f [%.3f, %.3f], %d of %d out of fold\n", a$est, a$lower,
              a$upper, as.integer(a$x), as.integer(a$n)))
  cat(sprintf("  training size per fold: %s\n",
              paste(x$folds$n_train, collapse = ", ")))
  for (nt in x$note) cat("  note:", nt, "\n")
  invisible(x)
}

# ---- ranker -----------------------------------------------------------------

#' Relevance labels as 0/1, for the ranker and the stopping test. With `open`,
#' a record not yet judged may stay `NA`.
#' @noRd
relevance_labels <- function(labels, n = length(labels), what = "labels", open = FALSE) {
  labels <- int64_numbers(labels)
  if (length(labels) != n) {
    gr_abort(sprintf("`%s` has %d values for %d texts.", what, length(labels), n),
             class = "gr_bad_setting")
  }
  if (!open && anyNA(labels)) gr_abort(sprintf("`%s` must not contain NA.", what), class = "gr_bad_setting")
  if (is.logical(labels)) return(as.numeric(labels))
  if (is.numeric(labels) && all(labels %in% c(0, 1) | is.na(labels))) return(as.numeric(labels))
  gr_abort(sprintf("`%s` must be logical, or numeric 0 and 1 (1 = relevant).", what),
           class = "gr_bad_setting")
}

#' Records screened to reach a recall level, and work saved over reading all.
#'
#' n_r is the position of the ceiling(r * R)-th relevant record in the order;
#' WSS@r = (N - n_r) / N - (1 - r), work saved over sampling.
#' @noRd
wss_at <- function(relevant_in_order, r = 0.95) {
  n <- length(relevant_in_order)
  total <- sum(relevant_in_order)
  need <- ceiling(r * total - 1e-9)
  at <- which(cumsum(relevant_in_order) >= need)[1]
  list(n_screened = at, wss = (n - at) / n - (1 - r),
       random_n = need * (n + 1) / (total + 1))
}

#' Active-learning screening baseline
#'
#' Simulates prioritised screening over a set where every record's relevance
#' is already known, the way ASReview's simulation mode does: the result shows
#' how much reading a cheap ranker would have saved, which a model screener
#' has to beat.
#'
#' **Procedure.** Under `seed`, `seed_n[1]` relevant and `seed_n[2]`
#' irrelevant records are drawn as the prior knowledge and screened first, in
#' a random order. Then, until every record is screened: fit the model on the
#' records screened so far, score the rest, and screen the `batch` with the
#' highest predicted probability of relevance (ties broken by a seeded random
#' order). Features are [hr_tfidf()] over all texts, which uses no labels.
#' Once the last relevant record has been screened, the remaining records are
#' ordered by the last model without refitting, since their order changes no
#' figure reported here.
#'
#' **Models.** `"logistic"` is the ridge logistic regression of
#' [hr_baseline_classifier()] with penalty `lambda`, warm-started from the
#' previous fit. `"naive_bayes"` is multinomial naive Bayes on the tf-idf
#' weights with add-one smoothing (ASReview's default classifier is also
#' multinomial naive Bayes, with alpha = 3.822).
#'
#' **Measures.** `recall` is the share of relevant records found after each
#' screened record. `n_95` is the number screened when recall first reaches
#' 0.95 (the position of the ceiling(0.95 R)-th relevant record, R relevant in
#' all), and WSS@95 = (N - n_95) / N - 0.05: the share of
#' records left unread at 95% recall, less the 5% a random order would leave
#' at that recall. `random_n_95` is the expected n_95 of a random order,
#' k (N + 1) / (R + 1) with k = ceiling(0.95 R). The seed records count as
#' screened. WSS depends on prevalence, so compare it only between methods on
#' the same set.
#'
#' The simulation fits one model per batch, so its cost grows with
#' N / `batch` fits; raise `batch` for sets of several thousand.
#'
#' @param texts Character vector, one text per record.
#' @param labels Relevance of each record: logical, or numeric 0 and 1.
#' @param seed_n Number of relevant and irrelevant records known at the
#'   start, each at least 1.
#' @param batch Records screened between refits.
#' @param model `"logistic"` or `"naive_bayes"`.
#' @param seed Seed for the prior records and tie order, on a private random
#'   stream.
#' @param lambda Ridge penalty for `"logistic"`.
#' @param min_df,max_features Passed to [hr_tfidf()].
#' @return An `hr_baseline_ranker`, a list with `order` (record positions in
#'   screening order), `relevant` (their labels in that order), `curve` (a
#'   data frame of `n_screened`, `item`, `relevant`, `found` and `recall`),
#'   `n_95`, `wss_95`, `random_n_95`, `prior` (the seed records), `n_fits`,
#'   `n_total`, `n_relevant` and `settings`. [gr_stop_test()] accepts it
#'   directly.
#' @references
#' Cohen, A. M., Hersh, W. R., Peterson, K. and Yen, P.-Y. (2006). Reducing
#' workload in systematic review preparation using automated citation
#' classification. *Journal of the American Medical Informatics Association*,
#' 13(2), 206-219. \doi{10.1197/jamia.M1929}
#' @seealso `vignette("evaluate")`, section "Baselines without a model"
#' @family baselines
#' @export
#' @examples
#' set.seed(1)
#' topic <- function(words, n) {
#'   vapply(seq_len(n), function(i) paste(sample(words, 6, TRUE), collapse = " "), "")
#' }
#' texts <- c(topic(c("masks", "infection", "trial", "ward", "virus"), 10),
#'            topic(c("budget", "policy", "school", "survey", "income"), 50))
#' labels <- rep(c(TRUE, FALSE), c(10, 50))
#' r <- hr_baseline_ranker(texts, labels)
#' r
#' head(r$curve, 12)
hr_baseline_ranker <- function(texts, labels, seed_n = c(1, 1), batch = 1,
                               model = c("logistic", "naive_bayes"), seed = 1,
                               lambda = 1, min_df = 2, max_features = 5000) {
  plain_args(amounts = "labels")
  check_texts(texts)
  n <- length(texts)
  y <- relevance_labels(labels, n)
  model <- match.arg(model)
  if (!is.numeric(seed_n) || length(seed_n) != 2L || anyNA(seed_n) || any(seed_n < 1) ||
      any(seed_n != round(seed_n))) {
    gr_abort("`seed_n` must be two whole numbers, each at least 1.", class = "gr_bad_setting")
  }
  if (seed_n[1] > sum(y == 1) || seed_n[2] > sum(y == 0)) {
    gr_abort(sprintf(paste0("`seed_n` asks for %.0f relevant and %.0f irrelevant records, but ",
                            "there are %d and %d."), seed_n[1], seed_n[2], sum(y == 1),
                     sum(y == 0)), class = "gr_bad_setting")
  }
  batch <- check_count(batch, "batch")
  check_positive(lambda, "lambda")
  if (!is.numeric(seed) || length(seed) != 1L || is.na(seed)) {
    gr_abort("`seed` must be one number.", class = "gr_bad_setting")
  }
  X <- hr_tfidf(texts, min_df = min_df, max_features = max_features)
  pick <- function(pool, k) pool[sample.int(length(pool), k)]
  drawn <- with_private_rng(seed, {
    prior <- c(pick(which(y == 1), seed_n[1]), pick(which(y == 0), seed_n[2]))
    list(prior = prior[sample.int(length(prior))], tie = sample.int(n))
  })
  order_out <- drawn$prior
  screened <- logical(n)
  screened[order_out] <- TRUE
  total <- sum(y)
  fit <- NULL
  n_fits <- 0L
  while (length(order_out) < n) {
    rest <- which(!screened)
    tr <- order_out
    if (is.null(fit) || sum(y[tr]) < total) {
      fit <- if (model == "logistic") {
        ridge_logistic(X[tr, , drop = FALSE], y[tr], lambda, start = fit)
      } else {
        nb_fit(X[tr, , drop = FALSE], y[tr])
      }
      n_fits <- n_fits + 1L
      take <- min(batch, length(rest))
    } else {
      take <- length(rest)
    }
    score <- if (model == "logistic") ridge_predict(fit, X[rest, , drop = FALSE])
             else nb_predict(fit, X[rest, , drop = FALSE])
    nxt <- rest[order(-score, drawn$tie[rest])][seq_len(take)]
    order_out <- c(order_out, nxt)
    screened[nxt] <- TRUE
  }
  rel <- y[order_out]
  found <- cumsum(rel)
  w <- wss_at(rel, 0.95)
  structure(list(
    order = order_out,
    relevant = rel,
    curve = data.frame(n_screened = seq_len(n), item = order_out, relevant = rel,
                       found = found, recall = found / total),
    n_95 = w$n_screened,
    wss_95 = w$wss,
    random_n_95 = w$random_n,
    prior = drawn$prior,
    n_fits = n_fits,
    n_total = n,
    n_relevant = total,
    settings = list(seed_n = as.integer(seed_n), batch = batch, model = model, seed = seed,
                    lambda = lambda, min_df = min_df, max_features = max_features)
  ), class = "hr_baseline_ranker")
}

#' @rdname hr_baseline_ranker
#' @param x An `hr_baseline_ranker`.
#' @param ... Not used.
#' @export
print.hr_baseline_ranker <- function(x, ...) {
  cat(sprintf("<hr_baseline_ranker> %s, %d records, %d relevant, %d fits\n",
              x$settings$model, x$n_total, x$n_relevant, x$n_fits))
  cat(sprintf("  95%% recall after %d records (random order: %.1f expected)\n", x$n_95,
              x$random_n_95))
  cat(sprintf("  WSS@95: %.3f\n", x$wss_95))
  invisible(x)
}
