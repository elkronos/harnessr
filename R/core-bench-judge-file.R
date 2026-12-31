# core-bench-judge-file.R: a judge validation record written to a portable
# JSON file and read back.
#
# A record's `hash` is hr_hash() over R values, and its configuration holds
# the user's free-form reply schema, whose R types JSON cannot restore. So
# the file is canonical JSON in the shared envelope (core-util-canonical.R)
# with `record_sha256` over it, and a record read back keeps `hash` and
# `config_hash` as strings without computing them again. Such a record has
# `origin = "file"`: its SHA-256 shows the file was not changed, and says
# nothing about who made it or whether a judge ever gave those verdicts.

#' The format name and the newest version this reader knows.
#' @noRd
.hr_validation_format <- "harnessr-judge-validation"
#' @noRd
.hr_validation_version <- 1L

#' The largest validation file written or read: 5 MB, as for rubric files.
#' @noRd
.hr_validation_max_bytes <- 5 * 1024^2

#' The body fields of a validation file, beside the envelope and
#' `record_sha256`.
#' @noRd
.hr_validation_fields <- c("config_hash", "config", "n", "n_pos", "n_neg", "n_unresolved",
                           "n_dropped", "kappa", "sensitivity", "specificity",
                           "sens_halfwidth", "swap_inconsistency", "agreement", "conf",
                           "validated_at", "hash", "B", "seed", "n_pos_min", "n_neg_min",
                           "positive", "labels_sha256", "task", "sensitivity_weighted",
                           "specificity_weighted", "ceiling_design", "n_ceiling",
                           "ceiling_raters", "human_kappa", "human_alpha",
                           "labels_imported_utc", "registration_sha256", "clustered")

#' Fields a file holds only when the record has them: a record made with
#' hr_judge_validate()'s defaults has none of them, so its file is the one
#' harnessr wrote before they existed.
#' @noRd
.hr_validation_optional <- c("task", "sensitivity_weighted", "specificity_weighted",
                             "ceiling_design", "n_ceiling", "ceiling_raters", "human_kappa",
                             "human_alpha", "labels_imported_utc", "registration_sha256",
                             "clustered")

#' Fields a file may hold as `null`: a record made before they were stored.
#' `task` may also be left out.
#' @noRd
.hr_validation_nullable <- c("B", "seed", "n_pos_min", "n_neg_min", "positive",
                             "labels_sha256", "task")

#' The fields of each interval object in the file, in the record's order.
#' @noRd
.hr_validation_intervals <- list(
  kappa = c("estimate", "lower", "upper"),
  sensitivity = c("estimate", "lower", "upper", "n"),
  specificity = c("estimate", "lower", "upper", "n"),
  swap_inconsistency = c("x", "n", "estimate", "lower", "upper"),
  agreement = c("kappa", "lower", "upper", "n", "paradox_flag"),
  sensitivity_weighted = c("estimate", "lower", "upper", "n"),
  specificity_weighted = c("estimate", "lower", "upper", "n"),
  human_kappa = c("estimate", "lower", "upper"),
  human_alpha = c("estimate", "lower", "upper"))

#' Save a judge validation record as a file, and read one back
#'
#' A validation record from [hr_judge_validate()] holds for one judge
#' configuration. `hr_judge_validation_save()` writes it as a
#' `"harnessr-judge-validation"` file so that someone else with the same
#' configuration can see what you measured. `hr_judge_validation_read()`
#' reads such a file back as a record with `origin = "file"`.
#'
#' The file is one JSON object in canonical form (keys sorted, no spaces
#' outside strings) with a final newline, in the envelope
#' `vignette("sharing")` describes under "Files harnessr writes": `format`,
#' `hr_schema_version` (1) and `harnessr` (the version that wrote it). It is
#' written under a temporary name and then renamed, so a reader never sees
#' half a file. Beside the envelope it holds the record's fields:
#' `config_hash` and `hash` as strings; `config`, the keyed parts of the
#' configuration; the counts `n`, `n_pos`, `n_neg`, `n_unresolved` and
#' `n_dropped`; `kappa`, `sensitivity`, `specificity` and
#' `swap_inconsistency` as objects of their columns; `sens_halfwidth`;
#' `agreement` as summary fields (`kappa`, `lower`, `upper`, `n` and
#' `paradox_flag`) in place of the whole [hr_agreement()] object; `conf`,
#' `validated_at`, `B`, `seed`, `n_pos_min`, `n_neg_min`, `positive` (an
#' array), `labels_sha256` and, when given, `task`. A missing value is
#' `null`. A record made with more than the defaults also holds the fields
#' those arguments add, each as an object or a value, and only then:
#' `sensitivity_weighted` and `specificity_weighted`; `ceiling_design`,
#' `n_ceiling`, `ceiling_raters` (an array) and `human_kappa` or
#' `human_alpha`; `registration_sha256`, with `labels_imported_utc` when the
#' labels carried an import time; `clustered`, an array of one object per
#' statistic (`statistic`, `estimate`, `lower`, `upper` and `clusters`).
#'
#' `record_sha256` is the SHA-256 of the canonical JSON of the whole object
#' without `record_sha256` and `harnessr`. The reader computes it again and
#' refuses a file whose content no longer matches. It does not compute `hash`
#' or `config_hash` again: both are harnessr's hash of R values, which JSON
#' does not keep (a reply schema's integer and double look alike in JSON).
#' [hr_judge_valid()] checks a record read from a file by its
#' `record_sha256`, then compares its `config_hash` with your configuration's
#' hash, as it does for a record made in your session. A record made for
#' another model, rubric or setting holds for that configuration only.
#'
#' A SHA-256 shows that a file was not changed after it was written. It does
#' not show who wrote it, that a judge gave those verdicts or that people
#' made the labels. For that reason [hr_scorer_judge()] refuses a record read from a file
#' unless you pass `trust = TRUE` or run the judge again with
#' [hr_judge_revalidate()]. `vignette("judges")`, section "Sharing a
#' validation record", sets out the routes.
#'
#' The reader parses the JSON as plain data and nothing else: it runs no
#' code, follows no path written in the file and fetches nothing. Fields of
#' your own go under a top-level `extra` object, which is kept as read and
#' written back.
#'
#' @param x For `hr_judge_validation_save()` and `as_json()`, an
#'   `hr_judge_validation`. For `hr_judge_validation_read()`, a path to a
#'   validation file, or its JSON as one string.
#' @param path The file to write.
#' @param pretty For `as_json()`, `TRUE` to indent the text; `FALSE` gives
#'   the canonical text the file holds, without its final newline.
#' @param ... Ignored.
#' @return `hr_judge_validation_save()` returns `path`, invisibly.
#'   `hr_judge_validation_read()` returns an `hr_judge_validation` with the
#'   fields [hr_judge_validate()] lists, `agreement` as the summary fields
#'   above, `origin` `"file"`, `record_sha256` and, when the file has one,
#'   `extra`. `as_json()` returns the file's JSON as a `json`-classed string.
#' @section Errors:
#' `hr_judge_validation_read()` refuses, each with an error class:
#'
#' - a file over 5 MB, an R serialisation, a URL, text that is not UTF-8
#'   JSON, another format's file, an `hr_schema_version` newer than 1, or a
#'   field outside `extra` that the format does not define, with the classes
#'   `vignette("sharing")` lists under "Files harnessr writes";
#' - a missing field, or a field of the wrong type, with `hr_file_invalid`;
#' - a stored `record_sha256` that differs from the one computed again, with
#'   `hr_judge_validation_hash_mismatch` (and `hr_file_corrupt`).
#'
#' `hr_judge_validation_save()` and `as_json()` refuse a record changed after
#' it was made or read, with `hr_judge_validation_hash_mismatch`. For a
#' record made in your session, that check covers the fields `hash` covers:
#' the configuration, the statistics, `conf` and `validated_at`. `B`, `seed`, the minimums,
#' `positive`, `labels_sha256` and `task` are not checked until the record
#' is saved, and `record_sha256` then covers them as they are at save time.
#' @seealso [hr_judge_validate()], [hr_judge_valid()],
#'   `vignette("judges")`, section "Sharing a validation record"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
#'                        mode = "grade")
#' set.seed(3)
#' human <- rep(c(TRUE, FALSE), c(60, 60))
#' judge <- ifelse(runif(120) < 0.9, human, !human)
#' v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200,
#'                        task = "revenue questions")
#' path <- tempfile(fileext = ".json")
#' hr_judge_validation_save(v, path)
#' back <- hr_judge_validation_read(path)
#' back
#' hr_judge_valid(back, cfg)
#'
#' # One changed number is refused.
#' txt <- readLines(path, encoding = "UTF-8")
#' bent <- sub('"n_pos":60', '"n_pos":61', txt, fixed = TRUE)
#' try(hr_judge_validation_read(bent))
#' unlink(path)
hr_judge_validation_save <- function(x, path) {
  validation_check_intact(x, "x")
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    gr_abort("`path` must be one file path.", class = "gr_bad_setting")
  }
  envelope_write(path, .hr_validation_format, .hr_validation_version, validation_body(x),
                 sha256_field = "record_sha256", max_bytes = .hr_validation_max_bytes)
}

#' @rdname hr_judge_validation_save
#' @export
hr_judge_validation_read <- function(x) {
  obj <- tryCatch(
    envelope_read(x, .hr_validation_format, .hr_validation_version,
                  known = .hr_validation_fields, sha256_field = "record_sha256",
                  max_bytes = .hr_validation_max_bytes),
    hr_file_corrupt = function(e) {
      file_refuse(paste("The file's content does not match its `record_sha256`: it was",
                        "changed or damaged after it was written."),
                  c("hr_judge_validation_hash_mismatch", "hr_file_corrupt"))
    })
  validation_from_file(obj)
}

#' @rdname hr_judge_validation_save
#' @export
as_json.hr_judge_validation <- function(x, pretty = TRUE, ...) {
  validation_check_intact(x, "x")
  env <- envelope_make(.hr_validation_format, .hr_validation_version, validation_body(x),
                       sha256_field = "record_sha256")
  txt <- canonical_json(env)
  if (isTRUE(pretty)) {
    txt <- as.character(jsonlite::prettify(txt, indent = 2))
    txt <- mark_utf8(gsub("\\{\n\\s*\\}", "{}", gsub("\\[\n\\s*\\]", "[]", txt)))
  }
  structure(txt, class = "json")
}

#' A value as canonical JSON can write it: a factor as its text, a named
#' atomic vector as an object, and lists walked to every depth. A vector of
#' length one stays a scalar.
#' @noRd
validation_plain <- function(x) {
  if (is.null(x)) return(NULL)
  if (is.factor(x)) x <- as.character(x)
  if (is.list(x)) {
    nms <- names(x)
    out <- lapply(unclass(x), validation_plain)
    names(out) <- nms
    attributes(out) <- if (is.null(nms)) NULL else list(names = nms)
    return(out)
  }
  if (is.atomic(x) && !is.null(names(x))) {
    return(validation_plain(as.list(x)))
  }
  if (is.atomic(x)) {
    v <- as.vector(x)
    attributes(v) <- NULL
    return(if (length(v) == 1L) v else I(v))
  }
  x
}

#' The configuration's keyed parts as the file writes them: `pass_levels`
#' always an array.
#' @noRd
validation_config_out <- function(cfg) {
  out <- validation_plain(cfg)
  if (!is.null(cfg[["pass_levels", exact = TRUE]])) {
    out$pass_levels <- I(as.character(unlist(cfg$pass_levels, use.names = FALSE)))
  }
  out
}

#' One interval object, its fields in order, `NA` as `null`.
#' @noRd
validation_interval_out <- function(v, fields) {
  out <- lapply(fields, function(f) {
    el <- v[[f]]
    if (is.null(el) || length(el) != 1L || is.na(el)) return(NULL)
    if (is.logical(el)) return(el)
    if (f %in% c("n", "x")) return(as.integer(el))
    as.numeric(el)
  })
  stats::setNames(out, fields)
}

#' The agreement summary: from the hr_agreement() object of a session
#' record, or as read from a file.
#' @noRd
validation_agreement_out <- function(x) {
  ag <- x$agreement
  if (inherits(ag, "hr_agreement")) {
    k <- ag$stats[ag$stats$statistic == "kappa", ]
    ag <- list(kappa = ag$kappa, lower = k$lower[1] %||% NA_real_,
               upper = k$upper[1] %||% NA_real_, n = ag$n,
               paradox_flag = isTRUE(ag$paradox_flag))
  }
  validation_interval_out(ag %||% list(), .hr_validation_intervals$agreement)
}

#' The body of a validation file from a record, made in the session or read
#' from a file. Built the same way for both, so a record read back gives the
#' text it was read from.
#' @noRd
validation_body <- function(x) {
  num <- function(v) if (is.null(v) || (length(v) == 1L && is.na(v))) NULL else as.numeric(v)
  int <- function(v) if (is.null(v) || (length(v) == 1L && is.na(v))) NULL else as.integer(v)
  body <- list(
    config_hash = x$config_hash,
    config = validation_config_out(x$config),
    n = int(x$n), n_pos = int(x$n_pos), n_neg = int(x$n_neg),
    n_unresolved = int(x$n_unresolved), n_dropped = int(x$n_dropped),
    kappa = validation_interval_out(x$kappa, .hr_validation_intervals$kappa),
    sensitivity = validation_interval_out(x$sensitivity, .hr_validation_intervals$sensitivity),
    specificity = validation_interval_out(x$specificity, .hr_validation_intervals$specificity),
    sens_halfwidth = num(x$sens_halfwidth),
    swap_inconsistency = validation_interval_out(x$swap_inconsistency,
                                                 .hr_validation_intervals$swap_inconsistency),
    agreement = validation_agreement_out(x),
    conf = num(x$conf),
    validated_at = x$validated_at,
    hash = x$hash,
    B = int(x$B), seed = num(x$seed),
    n_pos_min = int(x$n_pos_min), n_neg_min = int(x$n_neg_min),
    positive = if (is.null(x$positive)) NULL else I(unname(as.vector(x$positive))),
    labels_sha256 = x$labels_sha256)
  if (!is.null(x$task)) body$task <- x$task
  for (f in c("sensitivity_weighted", "specificity_weighted", "human_kappa", "human_alpha")) {
    if (!is.null(x[[f]])) body[[f]] <- validation_interval_out(x[[f]], .hr_validation_intervals[[f]])
  }
  if (!is.null(x$ceiling_design)) body$ceiling_design <- x$ceiling_design
  if (!is.null(x$n_ceiling)) body$n_ceiling <- int(x$n_ceiling)
  if (!is.null(x$ceiling_raters)) body$ceiling_raters <- I(as.character(x$ceiling_raters))
  if (!is.null(x$labels_imported_utc)) body$labels_imported_utc <- x$labels_imported_utc
  if (!is.null(x$registration_sha256)) body$registration_sha256 <- x$registration_sha256
  if (!is.null(x$clustered)) body$clustered <- validation_clustered_out(x$clustered)
  if (!is.null(x$extra)) body$extra <- x$extra
  body
}

#' The fields of each object of `clustered` in the file, in the record's
#' column order.
#' @noRd
.hr_validation_clustered_fields <- c("statistic", "estimate", "lower", "upper", "clusters")

#' The cluster bootstrap table as the file writes it: an array of one object
#' per statistic, `NA` as `null`.
#' @noRd
validation_clustered_out <- function(cl) {
  cl <- as.data.frame(cl, stringsAsFactors = FALSE)
  num <- function(v) if (length(v) != 1L || is.na(v)) NULL else as.numeric(v)
  lapply(seq_len(nrow(cl)), function(i) {
    list(statistic = as.character(cl$statistic[i]), estimate = num(cl$estimate[i]),
         lower = num(cl$lower[i]), upper = num(cl$upper[i]),
         clusters = as.integer(cl$clusters[i]))
  })
}

#' The `record_sha256` a record's file has, or would have.
#' @noRd
validation_record_sha256 <- function(x) {
  envelope_make(.hr_validation_format, .hr_validation_version, validation_body(x),
                sha256_field = "record_sha256")[["record_sha256"]]
}

#' Whether a record is unchanged since it was made or read: `TRUE`, or the
#' reason it is not as one string. A session record is checked by its
#' `hash`, a record read from a file by its `record_sha256`.
#' @noRd
validation_intact <- function(x) {
  if (!inherits(x, "hr_judge_validation") || is.null(x$hash)) {
    return("no validation record from hr_judge_validate()")
  }
  if (identical(x$origin, "file")) {
    now <- tryCatch(validation_record_sha256(x), error = function(e) NA_character_)
    if (!is.character(x$record_sha256) || !identical(now, x$record_sha256)) {
      return("the validation record was changed after it was read from its file")
    }
    return(TRUE)
  }
  if (!hash_same(validation_hash(x), x$hash)) {
    return("the validation record was changed after it was made")
  }
  TRUE
}

#' Stop unless a record is unchanged since it was made or read.
#' @noRd
validation_check_intact <- function(x, arg = "validation") {
  ok <- validation_intact(x)
  if (isTRUE(ok)) return(invisible(x))
  if (!inherits(x, "hr_judge_validation")) {
    gr_abort(sprintf("`%s` must be a record from hr_judge_validate() or hr_judge_validation_read().",
                     arg), class = "gr_bad_setting")
  }
  gr_abort(sprintf("`%s` cannot be used: %s. Make it again, or read its file again.", arg, ok),
           class = "hr_judge_validation_hash_mismatch")
}

#' A record from a checked file envelope.
#' @noRd
validation_from_file <- function(obj) {
  bad <- function(msg) file_refuse(msg, "hr_file_invalid")
  need <- setdiff(.hr_validation_fields, c(.hr_validation_optional, .hr_validation_nullable))
  missing_f <- setdiff(c(need, setdiff(.hr_validation_nullable, .hr_validation_optional)),
                       names(obj))
  if (length(missing_f)) {
    bad(sprintf("The file lacks %s.", paste0("`", missing_f, "`", collapse = ", ")))
  }
  str1 <- function(f, nullable = FALSE) {
    v <- obj[[f]]
    if (is.null(v) && nullable) return(NULL)
    if (!is.character(v) || length(v) != 1L) bad(sprintf("`%s` must be one string.", f))
    v
  }
  num1 <- function(f, nullable = FALSE, whole = FALSE) {
    v <- obj[[f]]
    if (is.null(v) && nullable) return(NULL)
    if (!is.numeric(v) || length(v) != 1L || (whole && v != round(v))) {
      bad(sprintf("`%s` must be one %s.", f, if (whole) "whole number" else "number"))
    }
    if (whole) as.integer(v) else as.numeric(v)
  }
  sha <- function(f, nullable = FALSE) {
    v <- str1(f, nullable)
    if (!is.null(v) && !grepl("^[0-9a-f]{64}$", v)) {
      bad(sprintf("`%s` must be 64 lowercase hex digits.", f))
    }
    v
  }
  interval <- function(f) {
    v <- obj[[f]]
    fields <- .hr_validation_intervals[[f]]
    if (!is.list(v) || (length(v) && is.null(names(v)))) bad(sprintf("`%s` must be an object.", f))
    odd <- setdiff(names(v), fields)
    if (length(odd)) {
      file_refuse(sprintf("`%s` has fields the format does not define: %s.", f,
                          paste0("`", odd, "`", collapse = ", ")),
                  "hr_file_unknown_field", fields = odd)
    }
    vals <- lapply(fields, function(g) {
      el <- v[[g]]
      if (g == "paradox_flag") {
        if (is.null(el)) return(NA)
        if (!is.logical(el) || length(el) != 1L) bad(sprintf("`%s.%s` must be true or false.", f, g))
        return(el)
      }
      if (is.null(el)) return(if (g %in% c("n", "x")) NA_integer_ else NA_real_)
      if (!is.numeric(el) || length(el) != 1L) bad(sprintf("`%s.%s` must be a number.", f, g))
      if (g %in% c("n", "x")) {
        if (el != round(el)) bad(sprintf("`%s.%s` must be a whole number.", f, g))
        return(as.integer(el))
      }
      as.numeric(el)
    })
    stats::setNames(vals, fields)
  }
  cfg <- obj$config
  if (!is.list(cfg) || is.null(names(cfg))) bad("`config` must be an object.")
  for (f in c("model", "mode")) {
    if (!is.character(cfg[[f]]) || length(cfg[[f]]) != 1L) {
      bad(sprintf("`config.%s` must be one string.", f))
    }
  }
  if (!is.numeric(cfg$orders) || length(cfg$orders) != 1L) bad("`config.orders` must be a number.")
  if (!is.null(cfg$pass_levels)) {
    pl <- cfg$pass_levels
    if (!is.list(pl) || !is.null(names(pl)) ||
        !all(vapply(pl, function(el) is.character(el) && length(el) == 1L, logical(1)))) {
      bad("`config.pass_levels` must be an array of strings.")
    }
    cfg$pass_levels <- vapply(pl, identity, character(1))
  }
  pos <- obj$positive
  if (!is.null(pos)) {
    if (!is.list(pos) || !is.null(names(pos)) || !length(pos) ||
        !all(vapply(pos, function(el) is.atomic(el) && length(el) == 1L, logical(1)))) {
      bad("`positive` must be an array of one or more values.")
    }
    pos <- unlist(pos, use.names = FALSE)
  }
  frame <- function(f) as.data.frame(interval(f), stringsAsFactors = FALSE)
  rec <- list(
    config_hash = str1("config_hash"), config = cfg,
    n = num1("n", whole = TRUE), n_pos = num1("n_pos", whole = TRUE),
    n_neg = num1("n_neg", whole = TRUE), n_unresolved = num1("n_unresolved", whole = TRUE),
    n_dropped = num1("n_dropped", whole = TRUE),
    kappa = frame("kappa"), sensitivity = frame("sensitivity"),
    specificity = frame("specificity"), sens_halfwidth = num1("sens_halfwidth", TRUE),
    swap_inconsistency = frame("swap_inconsistency"), agreement = interval("agreement"),
    conf = num1("conf"), validated_at = str1("validated_at"),
    B = num1("B", TRUE, whole = TRUE), seed = num1("seed", TRUE),
    n_pos_min = num1("n_pos_min", TRUE, whole = TRUE),
    n_neg_min = num1("n_neg_min", TRUE, whole = TRUE),
    positive = pos, labels_sha256 = sha("labels_sha256", TRUE))
  if (is.null(rec$sens_halfwidth)) rec$sens_halfwidth <- NA_real_
  task <- str1("task", nullable = TRUE)
  if (!is.null(task)) rec$task <- task
  for (f in c("sensitivity_weighted", "specificity_weighted")) {
    if (!is.null(obj[[f]])) rec[[f]] <- frame(f)
  }
  if (!is.null(obj$ceiling_design)) {
    rec$ceiling_design <- str1("ceiling_design")
    if (!rec$ceiling_design %in% c("fixed pair", "rotating")) {
      bad("`ceiling_design` must be \"fixed pair\" or \"rotating\".")
    }
    rec$n_ceiling <- num1("n_ceiling", whole = TRUE)
    cr <- obj$ceiling_raters
    if (!is.list(cr) || !is.null(names(cr)) || !length(cr) ||
        !all(vapply(cr, function(el) is.character(el) && length(el) == 1L, logical(1)))) {
      bad("`ceiling_raters` must be an array of strings.")
    }
    rec$ceiling_raters <- vapply(cr, identity, character(1))
    f <- if (rec$ceiling_design == "fixed pair") "human_kappa" else "human_alpha"
    if (is.null(obj[[f]])) bad(sprintf("A %s ceiling needs `%s`.", rec$ceiling_design, f))
    rec[[f]] <- frame(f)
  }
  if (!is.null(obj$labels_imported_utc)) rec$labels_imported_utc <- str1("labels_imported_utc")
  if (!is.null(obj$registration_sha256)) rec$registration_sha256 <- sha("registration_sha256")
  if (!is.null(obj$clustered)) {
    cl <- obj$clustered
    fields <- .hr_validation_clustered_fields
    ok_row <- function(r) {
      is.list(r) && !is.null(names(r)) && all(names(r) %in% fields) &&
        is.character(r$statistic) && length(r$statistic) == 1L &&
        is.numeric(r$clusters) && length(r$clusters) == 1L && r$clusters == round(r$clusters) &&
        all(vapply(c("estimate", "lower", "upper"), function(g) {
          is.null(r[[g]]) || (is.numeric(r[[g]]) && length(r[[g]]) == 1L)
        }, logical(1)))
    }
    if (!is.list(cl) || !is.null(names(cl)) || !length(cl) || !all(vapply(cl, ok_row, logical(1)))) {
      bad(paste("`clustered` must be an array of objects with `statistic`, `estimate`,",
                "`lower`, `upper` and `clusters`."))
    }
    val <- function(r, g) if (is.null(r[[g]])) NA_real_ else as.numeric(r[[g]])
    rec$clustered <- data.frame(
      statistic = vapply(cl, function(r) r$statistic, character(1)),
      estimate = vapply(cl, val, numeric(1), "estimate"),
      lower = vapply(cl, val, numeric(1), "lower"),
      upper = vapply(cl, val, numeric(1), "upper"),
      clusters = vapply(cl, function(r) as.integer(r$clusters), integer(1)),
      stringsAsFactors = FALSE)
  }
  odd <- intersect(c("n_ceiling", "ceiling_raters", "human_kappa", "human_alpha"), names(obj))
  if (is.null(obj$ceiling_design) && length(odd)) {
    bad(sprintf("%s need `ceiling_design`.", paste0("`", odd, "`", collapse = ", ")))
  }
  rec$origin <- "file"
  rec$hash <- str1("hash")
  rec$record_sha256 <- obj$record_sha256
  if (!is.null(obj$extra)) rec$extra <- obj$extra
  rec <- structure(rec, class = "hr_judge_validation")
  # The record must give back the text it came from, or hr_judge_valid()
  # would call it changed: a value written in a form the writer does not use
  # (a number where the format has null, say) is refused here.
  if (!identical(validation_record_sha256(rec), rec$record_sha256)) {
    bad(paste("The file holds a value in a form harnessr does not write, so its",
              "`record_sha256` cannot be checked again once read."))
  }
  rec
}

#' Check a shared validation record against its label table
#'
#' Recomputes a validation record's figures from the label table it says it
#' was made from, and compares them with the record. It makes no model
#' calls. Use it on a record someone sent you with their labels: it shows
#' whether those labels give those figures.
#'
#' The check compares:
#'
#' - `labels_sha256` with the SHA-256 of `labels` (see "Label table" in
#'   [hr_judge_validate()]), exactly;
#' - the counts `n`, `n_pos`, `n_neg`, `n_unresolved` and `n_dropped`, and
#'   the swap-inconsistency count and its denominator, exactly;
#' - the point estimates of kappa, sensitivity, specificity and swap
#'   inconsistency, and the Wilson intervals of the three rates, within
#'   1e-9, since they involve no random draw;
#' - the kappa interval within `tolerance`, when the record stores `B` and
#'   `seed`: the bootstrap is run again with them. Without them the interval
#'   is not checked and its rows say `NA`.
#'
#' `validated_at` and `hash` are not compared: they say when and in which
#' session the record was made, which a label table cannot show.
#'
#' A match shows that the labels give the figures. It does not show that a
#' judge gave the `judge` column or that people gave the `human` column:
#' anyone can write a table and a record that agree. It does not stand in
#' for [hr_judge_revalidate()], and [hr_scorer_judge()] still refuses a
#' record read from a file after a passing check.
#'
#' @param record An `hr_judge_validation`, made in this session or read with
#'   [hr_judge_validation_read()].
#' @param labels The label table, a data frame with the columns
#'   [hr_judge_validate()] reads (`judge`, `human` and optionally
#'   `consistent`, `outcome` and `config_hash`), in the record's row order.
#' @param tolerance The distance each end of the kappa interval may move, since a
#'   bootstrap can differ between R versions. 0.01 by default.
#' @param x An `hr_judge_validation_check`.
#' @param ... Ignored.
#' @return An object of class `hr_judge_validation_check`: a list of `ok`
#'   (`TRUE` when every compared value matches, `labels_sha256` included, so
#'   a table that gives every figure but hashes differently has `ok =
#'   FALSE`), `labels_sha256` (a list of
#'   `record`, `labels` and `ok`), `checks` (a data frame with one row per
#'   figure: `field`, `record`, `labels`, `tolerance` and `ok`, `NA` when not
#'   compared) and `note`, a reason when the table could not be scored, else
#'   `NA`. `print()` returns `x` invisibly.
#' @section Errors:
#' A record changed after it was made or read is refused with
#' `hr_judge_validation_hash_mismatch`. A label table with too few labels per
#' class is not an error: the result has `ok = FALSE` and says why in
#' `note`.
#' @seealso [hr_judge_validation_read()], [hr_judge_revalidate()],
#'   `vignette("judges")`, section "Sharing a validation record"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
#'                        mode = "grade")
#' set.seed(3)
#' human <- rep(c(TRUE, FALSE), c(60, 60))
#' labels <- data.frame(judge = ifelse(runif(120) < 0.9, human, !human), human = human)
#' v <- hr_judge_validate(cfg, labels, B = 200)
#' path <- tempfile(fileext = ".json")
#' hr_judge_validation_save(v, path)
#' shared <- hr_judge_validation_read(path)
#' hr_judge_validation_check(shared, labels)
#'
#' # One label changed.
#' labels$human[1] <- !labels$human[1]
#' hr_judge_validation_check(shared, labels)$ok
#' unlink(path)
hr_judge_validation_check <- function(record, labels, tolerance = 0.01) {
  plain_args()
  validation_check_intact(record, "record")
  if (!is.numeric(tolerance) || length(tolerance) != 1L || is.na(tolerance) ||
      !is.finite(tolerance) || tolerance < 0) {
    gr_abort("`tolerance` must be one number, 0 or more.", class = "gr_bad_setting")
  }
  if (!is.data.frame(labels)) {
    gr_abort("`labels` must be a data frame with columns `judge` and `human`.",
             class = "gr_bad_setting")
  }
  cfg <- record$config
  # Made from the configuration again where that gives the hash on record: the
  # labels may carry the one an earlier version gave it.
  config_hash <- judge_config_hash(cfg)
  if (!hash_same(config_hash, record$config_hash)) config_hash <- record$config_hash
  parts <- list(mode = cfg$mode, orders = as.integer(cfg$orders), positive = cfg$positive,
                pass_levels = cfg[["pass_levels", exact = TRUE]], levels = NULL,
                hash = config_hash)
  boot <- !is.null(record$B) && !is.null(record$seed)
  computed <- tryCatch(
    validation_stats(parts, labels, positive = NULL, B = if (boot) record$B else 0L,
                     conf = record$conf, seed = record$seed %||% 1,
                     resolved = record$positive),
    hr_judge_too_few_labels = function(e) e)
  label_sha <- canonical_sha256(validation_label_table(labels))
  sha <- list(record = record$labels_sha256 %||% NA_character_, labels = label_sha,
              ok = if (is.null(record$labels_sha256)) NA else
                identical(record$labels_sha256, label_sha))
  exact <- 1e-9
  rows <- list(
    list("n", record$n, 0), list("n_pos", record$n_pos, 0), list("n_neg", record$n_neg, 0),
    list("n_unresolved", record$n_unresolved, 0), list("n_dropped", record$n_dropped, 0),
    list("kappa", record$kappa$estimate, exact),
    list("kappa_lower", record$kappa$lower, if (boot) tolerance else NA),
    list("kappa_upper", record$kappa$upper, if (boot) tolerance else NA),
    list("sensitivity", record$sensitivity$estimate, exact),
    list("sensitivity_lower", record$sensitivity$lower, exact),
    list("sensitivity_upper", record$sensitivity$upper, exact),
    list("specificity", record$specificity$estimate, exact),
    list("specificity_lower", record$specificity$lower, exact),
    list("specificity_upper", record$specificity$upper, exact),
    list("swap_x", record$swap_inconsistency$x, 0),
    list("swap_n", record$swap_inconsistency$n, 0),
    list("swap_inconsistency", record$swap_inconsistency$estimate, exact))
  note <- NA_character_
  if (inherits(computed, "condition")) {
    note <- conditionMessage(computed)
    got <- rep(NA_real_, length(rows))
  } else {
    f <- computed$fields
    got <- c(f$n, f$n_pos, f$n_neg, f$n_unresolved, f$n_dropped,
             f$kappa$estimate, f$kappa$lower, f$kappa$upper,
             f$sensitivity$estimate, f$sensitivity$lower, f$sensitivity$upper,
             f$specificity$estimate, f$specificity$lower, f$specificity$upper,
             f$swap_inconsistency$x, f$swap_inconsistency$n, f$swap_inconsistency$estimate)
  }
  want <- vapply(rows, function(r) as.numeric(r[[2]] %||% NA_real_)[1], numeric(1))
  tol <- vapply(rows, function(r) as.numeric(r[[3]]), numeric(1))
  same <- ifelse(is.na(tol), NA,
                 ifelse(is.na(want) & is.na(got), TRUE,
                        !is.na(want) & !is.na(got) & abs(want - got) <= tol))
  # A record made before kappa's interval was left out for a rater with one
  # category holds the point it gave then, 0 to 0. The figures agree.
  k <- match(c("kappa_lower", "kappa_upper"), vapply(rows, `[[`, character(1), 1L))
  if (boot && all(want[k] %in% 0) && all(is.na(got[k]))) same[k] <- TRUE
  if (!is.na(note)) same[!is.na(tol)] <- FALSE
  checks <- data.frame(field = vapply(rows, `[[`, character(1), 1L), record = want,
                       labels = as.numeric(got), tolerance = tol, ok = same,
                       stringsAsFactors = FALSE)
  ok <- all(checks$ok, na.rm = TRUE) && !isFALSE(sha$ok) && is.na(note)
  structure(list(ok = ok, labels_sha256 = sha, checks = checks, note = note),
            class = "hr_judge_validation_check")
}

#' @rdname hr_judge_validation_check
#' @export
print.hr_judge_validation_check <- function(x, ...) {
  figures <- all(x$checks$ok, na.rm = TRUE) && is.na(x$note)
  cat(sprintf("<hr_judge_validation_check> %s\n",
              if (x$ok) "the labels give the record's figures"
              else if (figures) paste("the labels give the record's figures, but the table",
                                      "differs from the one the record hashed")
              else "the labels do not give the record's figures"))
  sha <- x$labels_sha256
  cat(sprintf("  labels_sha256: %s\n",
              if (is.na(sha$ok)) "not in the record"
              else if (sha$ok) sprintf("matches (%s)", substr(sha$labels, 1, 12))
              else sprintf("differs: record %s, labels %s", substr(sha$record, 1, 12),
                           substr(sha$labels, 1, 12))))
  if (!is.na(x$note)) cat(sprintf("  not scored: %s\n", x$note))
  bad <- x$checks[!is.na(x$checks$ok) & !x$checks$ok, ]
  for (i in seq_len(nrow(bad))) {
    cat(sprintf("  %s: record %s, labels %s\n", bad$field[i], format(bad$record[i], digits = 7),
                format(bad$labels[i], digits = 7)))
  }
  n_skip <- sum(is.na(x$checks$ok))
  if (n_skip) cat(sprintf("  not compared: %d (no B and seed in the record)\n", n_skip))
  cat("  A match shows the labels give these figures, not who made the labels.\n")
  invisible(x)
}

#' Run a judge again to make a shared validation record your own
#'
#' Takes a validation record someone shared, usually read with
#' [hr_judge_validation_read()], and runs your judge on the shared items
#' through your client. Then it validates the verdicts against the shared
#' human labels with [hr_judge_validate()], using the record's `B`, `seed`,
#' `n_pos_min`, `n_neg_min`, `conf` and `task`. What the record says of
#' clusters, weights and a human ceiling was worked out from data it does not
#' hold, so give `cluster`, `inclusion_prob` or `ceiling` for a record made
#' with one. Leaving one out is refused (`gr_bad_setting`) before any request
#' is sent: without the clusters or the weights the new record would have only
#' the narrower plain intervals, and [hr_judge_admit()] could accept on those
#' a judge it refused. The result is a new record
#' made in your session (`origin = "session"`), which [hr_scorer_judge()]
#' accepts like any record of your own.
#'
#' The judge must be the same: `judge_config` must have the hash the record
#' names in `config_hash`, so the same model, rubric, schema, orders and
#' positive grade. Another configuration is refused with an error of class
#' `hr_judge_config_mismatch` before any request is sent. The function also
#' refuses settings [hr_judge_validate()] would refuse (`B`, `seed`, `conf`, the minimums),
#' with `gr_bad_setting`, and a `human` with fewer labels of a class than the
#' record's minimum, with `hr_judge_too_few_labels`.
#'
#' Each item is graded in every presentation order of the configuration, so
#' this sends `nrow(items)` times `judge_config$orders` requests, through
#' [hr_call()]'s path, with the governor, cache and trace that come with it.
#' A verdict that changes with the order counts as unresolved, as in
#' [hr_scorer_judge()].
#'
#' Every item must be judged. When the governor refuses a request, or a
#' request fails without a reply, the function stops at that item with an
#' error of class `hr_judge_revalidate_incomplete` and makes no record: an
#' item with no verdict counts as one the judge did not pass, so a record
#' from a run cut short would report a specificity earned on items the judge
#' never saw. The condition holds `reason` (`"refused"` or
#' `"request_failed"`), `limit` (the governor's limit, or `NA`), `item` (the
#' row it stopped at), `judged` (the rows judged before it), `n_items` and
#' `trace`, the judge's `gr_trace` so far, with what the requests cost. Give
#' the governor room for `nrow(items)` times `judge_config$orders` requests.
#' An empty reply counts as a failed request, and so does a response too
#' long for the model, for which no request is sent. If the same item fails
#' every time, take it out of `items` and `human` and run again.
#' A reply that arrives and is not a valid verdict is the judge's own
#' failure: it does not stop the run, and the item counts as one the judge
#' did not pass.
#'
#' A new record shows what your judge says on those items. It cannot show
#' that people made the human labels. Compare its figures with the shared
#' record's: a large gap means the judge, the items or the labels are not
#' what the record says.
#'
#' A record made before `B`, `seed` and the minimums were stored gets the
#' defaults of [hr_judge_validate()]: `B = 2000`, `seed = 1` and 50 per
#' class.
#'
#' @param record The shared `hr_judge_validation`.
#' @param judge_config Your [hr_judge_config()], in mode `"grade"`, with the
#'   hash the record names.
#' @param items A data frame with one row per item and the character columns
#'   `response` (what the judge grades) and `reference` (the reference
#'   answer). A row where either is missing or blank is refused
#'   (`gr_bad_setting`) before any request is sent: the judge never sees such
#'   an item, so it says nothing about the judge.
#' @param human The human label for each row of `items`: logical (`TRUE`
#'   where the person judged the response right), or the grades as text or
#'   numbers on the configuration's scale. `NA` where no person labelled the
#'   item.
#' @param client The `gr_client` the judge calls.
#' @param governor Optional [hr_governor()] for the judge's requests.
#' @param draw_index Draw index passed to every judge request (see
#'   [hr_call()]).
#' @param cluster,inclusion_prob The cluster and the inclusion probability of
#'   each row of `items`, as in [hr_judge_validate()], or `NULL`.
#' @param ceiling An [hr_scores()] table of the double-labelled items, as in
#'   [hr_judge_validate()], or `NULL`.
#' @return A new `hr_judge_validation` with `origin = "session"`, as
#'   [hr_judge_validate()] returns, with the judge's `gr_trace` in
#'   `attr(, "trace")`. Its label table holds the new verdicts in `judge`,
#'   the outcomes in `outcome` and `human`.
#' @seealso [hr_judge_validation_read()], [hr_judge_validation_check()],
#'   [hr_scorer_judge()],
#'   `vignette("judges")`, section "Sharing a validation record"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
#'                        mode = "grade")
#' items <- data.frame(response = rep(c("Paris", "Lyon"), each = 60),
#'                     reference = "Paris")
#' human <- items$response == "Paris"
#' human[c(1, 61)] <- !human[c(1, 61)]   # two items where people disagree
#' # A stand-in judge that passes a response naming Paris.
#' grader <- hr_mock_client(function(messages, params) {
#'   ok <- grepl("Response to grade:\nParis", messages[[2]]$content, fixed = TRUE)
#'   sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
#' })
#' judged <- items$response == "Paris"
#' shared <- hr_judge_validate(cfg, data.frame(judge = judged, human = human), B = 200)
#' path <- tempfile(fileext = ".json")
#' hr_judge_validation_save(shared, path)
#' mine <- hr_judge_revalidate(hr_judge_validation_read(path), cfg, items, human, grader)
#' mine
#' attr(mine, "trace")$calls
#' unlink(path)
hr_judge_revalidate <- function(record, judge_config, items, human, client, governor = NULL,
                                draw_index = 0L, cluster = NULL, inclusion_prob = NULL,
                                ceiling = NULL) {
  plain_args()
  validation_check_intact(record, "record")
  check_judge_config(judge_config)
  if (!hash_same(judge_config$hash, record$config_hash)) {
    why <- attr(hr_judge_valid(record, judge_config), "reason")
    gr_abort(sprintf(paste0("`judge_config` is not the configuration the record was made for: ",
                            "%s. A record holds for one configuration, so rerun it with the ",
                            "same model, rubric and settings."), why),
             class = "hr_judge_config_mismatch")
  }
  if (!identical(judge_config$mode, "grade")) {
    gr_abort("hr_judge_revalidate() needs a judge in mode \"grade\".", class = "gr_bad_setting")
  }
  if (!is.data.frame(items) || !all(c("response", "reference") %in% names(items)) ||
      !nrow(items)) {
    gr_abort("`items` must be a data frame with columns `response` and `reference`.",
             class = "gr_bad_setting")
  }
  if (!is.atomic(human) || length(human) != nrow(items)) {
    gr_abort("`human` must hold one label per row of `items`.", class = "gr_bad_setting")
  }
  if (!inherits(client, "gr_client")) {
    gr_abort("`client` must come from hr_client() or hr_mock_client().", class = "gr_bad_setting")
  }
  if (!is.null(governor) && !inherits(governor, "hr_governor")) {
    gr_abort("`governor` must come from hr_governor(), or be NULL.", class = "gr_bad_setting")
  }
  draw_index <- check_draw_index(draw_index)
  response <- as.character(items[["response"]])
  reference <- as.character(items[["reference"]])
  if (anyNA(response) || anyNA(reference)) {
    gr_abort("`items` must have a `response` and a `reference` on every row.",
             class = "gr_bad_setting")
  }
  # judge_run() refuses blank text too, but only once it comes to that item.
  for (nm in c("response", "reference")) {
    blank <- which(!nzchar(trimws(if (nm == "response") response else reference)))
    if (length(blank)) {
      gr_abort(sprintf(paste0("The `%s` is blank in %d row(s) of `items` (row %s%s), which the judge cannot ",
                              "grade. Take them out of `items` and `human`. Nothing was sent."), nm,
                       length(blank), paste(utils::head(blank, 10L), collapse = ", "),
                       if (length(blank) > 10L) ", ..." else ""), class = "gr_bad_setting")
    }
  }
  cfg <- judge_config
  # Settle what the validation after the judge run would refuse, before any
  # request is sent: the record's settings, and enough human labels per class.
  # Rows the judge leaves unresolved still count in their class, so `human`
  # alone decides the class sizes.
  n_pos_min <- record$n_pos_min %||% 50
  n_neg_min <- record$n_neg_min %||% 50
  B <- record$B %||% 2000
  seed <- record$seed %||% 1
  validation_check_settings(n_pos_min, n_neg_min, B, record$conf, seed)
  human <- blank_label_na(human)
  positive <- if (is.logical(human)) TRUE else cfg[["pass_levels", exact = TRUE]] %||% cfg$positive
  labelled <- as.character(human[!is.na(human)])
  n_pos <- sum(labelled %in% as.character(positive))
  n_neg <- length(labelled) - n_pos
  if (n_pos == 0L && length(labelled)) {
    gr_abort(sprintf(paste0("No `human` label equals the positive value (%s). Give `human` as ",
                            "logical, or as the configuration's grades."),
                     paste(encodeString(as.character(positive), quote = "\""), collapse = ", ")),
             class = c("hr_judge_too_few_labels", "gr_bad_setting"))
  }
  if (n_pos < n_pos_min || n_neg < n_neg_min) {
    gr_abort(sprintf(paste0("A judge is validated on at least %d human-positive and %d ",
                            "human-negative items; `human` has %d and %d. Label more items ",
                            "of the smaller class."), n_pos_min, n_neg_min, n_pos, n_neg),
             class = "hr_judge_too_few_labels")
  }
  revalidate_check_design(record, cluster, inclusion_prob, ceiling, items, !is.na(human))
  validation_ceiling(ceiling, positive, cfg, B = 0, conf = record$conf, seed = seed)
  jt <- hr_trace(governor = governor,
                 meta = list(judge = cfg$hash, revalidates = record$record_sha256 %||% record$hash))
  logical_human <- is.logical(human)
  judge <- if (logical_human) rep(NA, nrow(items)) else rep(NA_character_, nrow(items))
  outcome <- character(nrow(items))
  for (i in seq_len(nrow(items))) {
    n_refused <- length(jt$refusals)
    n_errors <- length(jt$errors)
    j <- judge_run(cfg, response[i], reference[i], client, jt, draw_index = draw_index)
    if (identical(j$outcome, "failed")) {
      revalidate_check_sent(j, jt, n_refused, n_errors, i, nrow(items))
    }
    outcome[i] <- j$outcome
    if (identical(j$outcome, "answered")) {
      judge[i] <- if (logical_human) judge_passes(cfg, j$value) else j$value
    }
  }
  labels <- data.frame(judge = judge, human = human, outcome = outcome,
                       stringsAsFactors = FALSE)
  rec <- hr_judge_validate(cfg, labels, n_pos_min = n_pos_min, n_neg_min = n_neg_min, B = B,
                           conf = record$conf, seed = seed, task = record$task,
                           inclusion_prob = inclusion_prob, ceiling = ceiling, cluster = cluster)
  attr(rec, "trace") <- jt
  rec
}

#' Stop a revalidation, before it sends a request, that would lose the
#' clusters, the weights or the human ceiling of the shared record, or whose
#' own could not be used. `labelled` says which rows of `items` have a human
#' label: weights that are equal over those rows weight nothing.
#' @noRd
revalidate_check_design <- function(record, cluster, inclusion_prob, ceiling, items, labelled) {
  if (!is.null(cluster) && (length(cluster) != nrow(items) || unnamed_cluster(cluster))) {
    gr_abort("`cluster` must give the cluster of every row of `items`, with no NA or blank.",
             class = "gr_bad_setting")
  }
  if (!is.null(cluster) && length(unique(as.character(cluster)[labelled])) < 2L) {
    gr_abort("`cluster` must hold at least two clusters among the labelled rows.",
             class = "gr_bad_setting")
  }
  validation_check_pi(inclusion_prob, items)
  has <- function(field) !is.null(record[[field, exact = TRUE]])
  lost <- c(cluster = has("clustered") && is.null(cluster),
            inclusion_prob = (has("sensitivity_weighted") || has("specificity_weighted")) &&
              length(unique(inclusion_prob[labelled])) < 2L,
            ceiling = has("ceiling_design") && is.null(ceiling))
  if (!any(lost)) return(invisible(NULL))
  nm <- sprintf("`%s`", names(lost)[lost])
  if (length(nm) > 1L) {
    nm <- paste(paste(nm[-length(nm)], collapse = ", "), "and", nm[length(nm)])
  }
  gr_abort(sprintf(paste0("The record was made with %s, which it does not hold, and without the ",
                          "same here the new record would say less than the shared one. Give ",
                          "%s for the rows of `items`. Nothing was sent."), nm, nm),
           class = "gr_bad_setting")
}

#' Stop a revalidation when a judgement failed because a request never got a
#' reply: the governor refused it, or it failed on the way. Such an item was
#' not judged, and a validation counts an item without a verdict as one the
#' judge did not pass, so a record made from it would credit the judge with
#' rejecting items it never saw. A reply that came back and did not parse is
#' the judge's own answer and is left to count as it does elsewhere.
#' `n_refused` and `n_errors` are the lengths of the judge trace's refusals
#' and errors before the judgement.
#' @noRd
revalidate_check_sent <- function(j, jt, n_refused, n_errors, i, n) {
  # Repaired as the trace repairs its own copy, so the two compare equal and
  # the condition message is valid text whatever bytes the error held.
  bad <- repair_utf8(as.character(j$verdicts$error[!j$verdicts$ok]))
  refusals <- jt$refusals[seq_along(jt$refusals) > n_refused]
  errors <- jt$errors[seq_along(jt$errors) > n_errors]
  # A request that failed and was then retried with success leaves an error
  # on the trace and a verdict in the judgement: only an error text a failed
  # verdict carries counts.
  sent <- repair_utf8(vapply(errors, function(e) as_chr1(e$error, "request failed"),
                             character(1)))
  if (length(refusals)) {
    last <- refusals[[length(refusals)]]
    reason <- "refused"
    limit <- as_chr1(last$limit, NA_character_)
    why <- sprintf("the governor refused a request (%s)",
                   repair_utf8(as_chr1(last$message, "limit reached")))
    advice <- ""
  } else if (length(errors) && any(bad %in% c(sent, "request failed"))) {
    reason <- "request_failed"
    limit <- NA_character_
    why <- sprintf("a request failed (%s)", bad[bad %in% c(sent, "request failed")][[1L]])
    advice <- paste0(" If the same item fails every time (a response too long for the ",
                     "model, or an empty reply), take it out of `items` and `human` and ",
                     "run again.")
  } else {
    return(invisible(NULL))
  }
  gr_abort(sprintf(paste0(
    "The judge was not run on every item: at item %d of %d %s, after %d item(s) were ",
    "judged. No record is made, because an item with no verdict counts as one the judge did ",
    "not pass, which would credit the judge with rejecting items it never saw. Run it ",
    "again with a governor sized for %d item(s) in %d order(s) each, or once requests go ",
    "through; the judge's trace so far is in the condition's `trace`.%s"),
    i, n, why, i - 1L, n, j$verdicts$order[[nrow(j$verdicts)]], advice),
    class = "hr_judge_revalidate_incomplete", reason = reason, limit = limit, item = i,
    judged = i - 1L, n_items = n, trace = jt)
}
