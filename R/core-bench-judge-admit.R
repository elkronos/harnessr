# core-bench-judge-admit.R: a judge registration, the thresholds a judge
# must meet, written down before labelling, and its portable file.
#
# A registration is plain data: thresholds, the claim, the route and the time
# it was made. Its `record_sha256` is the SHA-256 of its canonical JSON, as
# for a validation file (core-bench-judge-file.R), so a registration made in
# the session and one read from a file carry the same hash, and a validation
# record can name the registration it was made under by that hash.

#' The registration format and the newest version this reader knows.
#' @noRd
.hr_registration_format <- "harnessr-judge-registration"
#' @noRd
.hr_registration_version <- 1L

#' The largest registration file written or read.
#' @noRd
.hr_registration_max_bytes <- 1024^2

#' The body fields of a registration file, beside the envelope and
#' `record_sha256`. `route` is there only for a replacement claim, `task`
#' only when given.
#' @noRd
.hr_registration_fields <- c("sens_min", "spec_min", "swap_max", "kappa_margin", "claim",
                             "route", "task", "created_utc")

#' Register the thresholds a judge must meet
#'
#' `hr_judge_registration()` writes down, before anyone labels, what a judge
#' must show to be admitted for a claim: lower bounds on sensitivity and
#' specificity, the largest swap-inconsistency rate, and for a claim that
#' the judge stands in for people, how close its agreement must come to
#' theirs. [hr_judge_admit()] reads the thresholds from it. A threshold set
#' after the labels are in can be fitted to them, so admission labels
#' thresholds given any other way, or a registration made after the scores
#' were imported, as post hoc.
#'
#' Two claims:
#'
#' - `"scoring"`: the judge's verdicts are used as a scorer whose accuracy
#'   figure is corrected against people's labels (for example with
#'   [hr_judge_ppi()]). Admission checks sensitivity, specificity and swap
#'   inconsistency only. No double-labelled items are needed.
#' - `"replacement"`: the judge is said to stand in for people. Admission
#'   adds one route, named in `route`. `"ceiling"` needs the judge's kappa
#'   with people to come within `kappa_margin` of the kappa between one fixed
#'   pair of people (see "Human ceiling" in [hr_judge_validate()]).
#'   `"alt_test"` needs a passing [hr_alt_test()], which takes 3 or more
#'   annotators with 30 or more items each.
#'
#' The registration records `created_utc`, the time it was made, and
#' `record_sha256`, the SHA-256 of its file's canonical JSON without
#' `record_sha256` and `harnessr`. [hr_judge_validate()] stores that hash in
#' the validation record when you pass the registration, and
#' [hr_judge_admit()] compares them.
#'
#' `hr_judge_registration_save()` writes a `"harnessr-judge-registration"`
#' file in the envelope `vignette("runs")` describes under "Files harnessr
#' writes", and `hr_judge_registration_read()` reads one back with `origin =
#' "file"`. The reader computes `record_sha256` again and refuses a file whose
#' content no longer matches. A hash shows that the file was not changed. It
#' does not show when the registration was made: anyone can write an earlier
#' `created_utc`.
#'
#' @param sens_min,spec_min The lowest accepted lower bound of the
#'   sensitivity and specificity intervals, each in \[0, 1\].
#' @param swap_max The highest accepted swap-inconsistency rate, in \[0, 1\].
#' @param kappa_margin For the ceiling route: how far the judge's kappa may
#'   fall below the human kappa, in \[0, 1\].
#' @param claim `"scoring"` (the default) or `"replacement"`.
#' @param route For a replacement claim, `"ceiling"` (the default) or
#'   `"alt_test"`. Leave it out for a scoring claim, which has no route.
#' @param task Optional. One string naming the task, kept and printed.
#' @param x For `hr_judge_registration_save()`, `as_json()` and `print()`, an
#'   `hr_judge_registration`. For `hr_judge_registration_read()`, a path to a
#'   registration file, or its JSON as one string.
#' @param path Where to write the file.
#' @param pretty For `as_json()`, `TRUE` to indent the text; `FALSE` gives
#'   the canonical text the file holds, without its final newline.
#' @param ... Ignored.
#' @return `hr_judge_registration()` and `hr_judge_registration_read()`
#'   return an object of class `hr_judge_registration`: a list of
#'   `sens_min`, `spec_min`, `swap_max`, `kappa_margin`, `claim`, `route`
#'   (`NULL` for a scoring claim), `task` (when given), `created_utc` (UTC
#'   text), `origin` (`"session"` or `"file"`) and `record_sha256`.
#'   `hr_judge_registration_save()` returns `path`, invisibly. `as_json()`
#'   returns the file's JSON as a `json`-classed string. `print()` returns
#'   `x` invisibly.
#' @section Errors:
#' A threshold outside \[0, 1\], an unknown claim or route, and a `route`
#' given with a scoring claim stop with class `gr_bad_setting`. The reader
#' refuses a file as `hr_judge_validation_read()` does, and a stored
#' `record_sha256` that differs from the one computed again with
#' `hr_judge_registration_hash_mismatch` (and `hr_file_corrupt`). Saving a
#' registration changed after it was made stops with
#' `hr_judge_registration_hash_mismatch`.
#' @seealso [hr_judge_admit()], [hr_judge_validate()]
#' @family judges
#' @export
#' @examples
#' reg <- hr_judge_registration(sens_min = 0.80, spec_min = 0.80,
#'                              task = "revenue questions")
#' reg
#'
#' # A replacement claim adds a route.
#' hr_judge_registration(0.85, 0.85, claim = "replacement", route = "ceiling")
#'
#' path <- tempfile(fileext = ".json")
#' hr_judge_registration_save(reg, path)
#' back <- hr_judge_registration_read(path)
#' identical(back$record_sha256, reg$record_sha256)
#' unlink(path)
hr_judge_registration <- function(sens_min, spec_min, swap_max = 0.10, kappa_margin = 0.10,
                                  claim = c("scoring", "replacement"),
                                  route = c("ceiling", "alt_test"), task = NULL) {
  claim <- match.arg(claim)
  if (claim == "scoring" && !missing(route)) {
    gr_abort("A scoring claim has no route: leave `route` out, or set `claim = \"replacement\"`.",
             class = "gr_bad_setting")
  }
  route <- if (claim == "replacement") match.arg(route) else NULL
  x <- registration_values(sens_min, spec_min, swap_max, kappa_margin, claim, route)
  if (!is.null(task)) {
    if (!is.character(task) || length(task) != 1L || is.na(task) || !nzchar(trimws(task))) {
      gr_abort("`task` must be one non-blank string, or NULL.", class = "gr_bad_setting")
    }
    x$task <- task
  }
  x$created_utc <- utc_stamp(Sys.time())
  x$origin <- "session"
  x <- structure(x, class = "hr_judge_registration")
  x$record_sha256 <- registration_sha256(x)
  x
}

#' The thresholds, claim and route of a registration, checked: what
#' hr_judge_registration() keeps and hr_judge_admit() takes in `...`.
#' @noRd
registration_values <- function(sens_min, spec_min, swap_max, kappa_margin, claim, route) {
  vals <- list(sens_min = sens_min, spec_min = spec_min, swap_max = swap_max,
               kappa_margin = kappa_margin)
  for (nm in names(vals)) {
    v <- vals[[nm]]
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v < 0 || v > 1) {
      gr_abort(sprintf("`%s` must be one number in [0, 1].", nm), class = "gr_bad_setting")
    }
    vals[[nm]] <- as.numeric(v)
  }
  c(vals, list(claim = claim, route = route))
}

#' The body of a registration file.
#' @noRd
registration_body <- function(x) {
  body <- list(sens_min = x$sens_min, spec_min = x$spec_min, swap_max = x$swap_max,
               kappa_margin = x$kappa_margin, claim = x$claim)
  if (!is.null(x$route)) body$route <- x$route
  if (!is.null(x$task)) body$task <- x$task
  body$created_utc <- x$created_utc
  if (!is.null(x$extra)) body$extra <- x$extra
  body
}

#' The `record_sha256` a registration has, or would have once saved.
#' @noRd
registration_sha256 <- function(x) {
  envelope_make(.hr_registration_format, .hr_registration_version, registration_body(x),
                sha256_field = "record_sha256")[["record_sha256"]]
}

#' Stop unless `x` is a registration unchanged since it was made or read.
#' @noRd
registration_check_intact <- function(x, arg = "registration") {
  if (!inherits(x, "hr_judge_registration")) {
    gr_abort(sprintf("`%s` must be a registration from hr_judge_registration() or %s.", arg,
                     "hr_judge_registration_read()"), class = "gr_bad_setting")
  }
  now <- tryCatch(registration_sha256(x), error = function(e) NA_character_)
  if (!is.character(x$record_sha256) || !identical(now, x$record_sha256)) {
    gr_abort(sprintf(paste("`%s` was changed after it was made or read, so its",
                           "`record_sha256` no longer matches. Make it again, or read its",
                           "file again."), arg),
             class = "hr_judge_registration_hash_mismatch")
  }
  invisible(x)
}

#' @rdname hr_judge_registration
#' @export
hr_judge_registration_save <- function(x, path) {
  registration_check_intact(x, "x")
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    gr_abort("`path` must be one file path.", class = "gr_bad_setting")
  }
  envelope_write(path, .hr_registration_format, .hr_registration_version,
                 registration_body(x), sha256_field = "record_sha256",
                 max_bytes = .hr_registration_max_bytes)
}

#' @rdname hr_judge_registration
#' @export
hr_judge_registration_read <- function(x) {
  obj <- tryCatch(
    envelope_read(x, .hr_registration_format, .hr_registration_version,
                  known = .hr_registration_fields, sha256_field = "record_sha256",
                  max_bytes = .hr_registration_max_bytes),
    hr_file_corrupt = function(e) {
      file_refuse(paste("The file's content does not match its `record_sha256`: it was",
                        "changed or damaged after it was written."),
                  c("hr_judge_registration_hash_mismatch", "hr_file_corrupt"))
    })
  registration_from_file(obj)
}

#' A registration from a checked file envelope.
#' @noRd
registration_from_file <- function(obj) {
  bad <- function(msg) file_refuse(msg, "hr_file_invalid")
  missing_f <- setdiff(c("sens_min", "spec_min", "swap_max", "kappa_margin", "claim",
                         "created_utc"), names(obj))
  if (length(missing_f)) {
    bad(sprintf("The file lacks %s.", paste0("`", missing_f, "`", collapse = ", ")))
  }
  str1 <- function(f) {
    v <- obj[[f]]
    if (!is.character(v) || length(v) != 1L) bad(sprintf("`%s` must be one string.", f))
    v
  }
  for (f in c("sens_min", "spec_min", "swap_max", "kappa_margin")) {
    v <- obj[[f]]
    if (!is.numeric(v) || length(v) != 1L || v < 0 || v > 1) {
      bad(sprintf("`%s` must be one number in [0, 1].", f))
    }
  }
  claim <- str1("claim")
  if (!claim %in% c("scoring", "replacement")) {
    bad("`claim` must be \"scoring\" or \"replacement\".")
  }
  route <- if (is.null(obj$route)) NULL else str1("route")
  if (claim == "replacement" && !isTRUE(route %in% c("ceiling", "alt_test"))) {
    bad("A replacement claim needs `route`, \"ceiling\" or \"alt_test\".")
  }
  if (claim == "scoring" && !is.null(route)) bad("A scoring claim has no `route`.")
  created <- str1("created_utc")
  if (is.na(parse_utc_stamp(created))) bad("`created_utc` must be a UTC time stamp.")
  x <- registration_values(obj$sens_min, obj$spec_min, obj$swap_max, obj$kappa_margin,
                           claim, route)
  if (!is.null(obj$task)) x$task <- str1("task")
  x$created_utc <- created
  x$origin <- "file"
  if (!is.null(obj$extra)) x$extra <- obj$extra
  x <- structure(x, class = "hr_judge_registration")
  x$record_sha256 <- obj$record_sha256
  if (!identical(registration_sha256(x), x$record_sha256)) {
    bad(paste("The file holds a value in a form harnessr does not write, so its",
              "`record_sha256` cannot be checked again once read."))
  }
  x
}

#' @rdname hr_judge_registration
#' @export
as_json.hr_judge_registration <- function(x, pretty = TRUE, ...) {
  registration_check_intact(x, "x")
  env <- envelope_make(.hr_registration_format, .hr_registration_version,
                       registration_body(x), sha256_field = "record_sha256")
  txt <- canonical_json(env)
  if (isTRUE(pretty)) txt <- as.character(jsonlite::prettify(txt, indent = 2))
  structure(txt, class = "json")
}

#' @rdname hr_judge_registration
#' @export
print.hr_judge_registration <- function(x, ...) {
  cat(sprintf("<hr_judge_registration> %s claim%s\n", x$claim,
              if (is.null(x$route)) "" else sprintf(", route %s", x$route)))
  cat(sprintf("  origin: %s, record_sha256 %s, created %s\n", x$origin %||% "session",
              substr(x$record_sha256 %||% "none", 1, 12), x$created_utc))
  if (!is.null(x$task)) cat(sprintf("  task: %s\n", rubric_show(x$task, "    ")))
  cat(sprintf("  sensitivity lower bound >= %.2f, specificity lower bound >= %.2f\n",
              x$sens_min, x$spec_min))
  cat(sprintf("  swap inconsistency <= %.2f\n", x$swap_max))
  if (identical(x$route, "ceiling")) {
    cat(sprintf("  judge kappa within %.2f of the human kappa (one fixed pair)\n",
                x$kappa_margin))
  } else if (identical(x$route, "alt_test")) {
    cat("  a passing alternative annotator test (3 or more annotators, 30 or more items each)\n")
  }
  invisible(x)
}
