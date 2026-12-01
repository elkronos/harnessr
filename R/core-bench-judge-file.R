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
                           "positive", "labels_sha256", "task")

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
  agreement = c("kappa", "lower", "upper", "n", "paradox_flag"))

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
#' `vignette("runs")` describes under "Files harnessr writes": `format`,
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
#' `null`.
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
#' made the labels. So [hr_scorer_judge()] refuses a record read from a file
#' unless you pass `trust = TRUE` or run the judge again with
#' [hr_judge_revalidate()]. `vignette("evaluate")`, section "Sharing a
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
#' @param path Where to write the file.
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
#'   `vignette("runs")` lists under "Files harnessr writes";
#' - a missing field, or a field of the wrong type, with `hr_file_invalid`;
#' - a stored `record_sha256` that differs from the one computed again, with
#'   `hr_judge_validation_hash_mismatch` (and `hr_file_corrupt`).
#'
#' `hr_judge_validation_save()` and `as_json()` refuse a record changed after
#' it was made or read, with `hr_judge_validation_hash_mismatch`.
#' @seealso [hr_judge_validate()], [hr_judge_valid()]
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
  if (!is.null(x$extra)) body$extra <- x$extra
  body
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
  if (!identical(validation_hash(x), x$hash)) {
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
  need <- setdiff(.hr_validation_fields, c("task", .hr_validation_nullable))
  missing_f <- setdiff(c(need, setdiff(.hr_validation_nullable, "task")), names(obj))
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
