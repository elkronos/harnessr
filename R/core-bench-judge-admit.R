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

#' The largest false discovery rate `q` an alternative annotator test may
#' have used when the registration names none: hr_alt_test()'s default.
#' @noRd
.hr_registration_alt_q <- 0.05

#' The body fields of a registration file, beside the envelope and
#' `record_sha256`. `route` is there only for a replacement claim, `task`,
#' `alt_epsilon` and `alt_q` only when given.
#' @noRd
.hr_registration_fields <- c("sens_min", "spec_min", "swap_max", "kappa_margin", "claim",
                             "route", "task", "created_utc", "alt_epsilon", "alt_q")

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
#'   annotators with 30 or more items each. That test's verdict depends on
#'   its `epsilon` and `q`, which are chosen when it is run, so register
#'   them here as `alt_epsilon` and `alt_q`: admission then takes no test run
#'   at a larger one. Left out, the limits are the test's rule of thumb for
#'   the annotators' expertise and its default `q`, 0.05.
#'
#' The registration records `created_utc`, the time it was made, and
#' `record_sha256`, the SHA-256 of its file's canonical JSON without
#' `record_sha256` and `harnessr`. [hr_judge_validate()] stores that hash in
#' the validation record when you pass the registration, and
#' [hr_judge_admit()] compares them.
#'
#' `hr_judge_registration_save()` writes a `"harnessr-judge-registration"`
#' file in the envelope `vignette("sharing")` describes under "Files harnessr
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
#' @param alt_epsilon,alt_q For the `"alt_test"` route only: the largest
#'   `epsilon` (in \[0, 1)) and `q` (strictly between 0 and 1) the
#'   [hr_alt_test()] given to [hr_judge_admit()] may have been run with.
#'   `NULL`, the default, leaves the limit to admission: the rule of thumb
#'   for the test's `expertise`, and a `q` of 0.05.
#' @param x For `hr_judge_registration_save()`, `as_json()` and `print()`, an
#'   `hr_judge_registration`. For `hr_judge_registration_read()`, a path to a
#'   registration file, or its JSON as one string.
#' @param path The file to write.
#' @param pretty For `as_json()`, `TRUE` to indent the text; `FALSE` gives
#'   the canonical text the file holds, without its final newline.
#' @param ... Ignored.
#' @return `hr_judge_registration()` and `hr_judge_registration_read()`
#'   return an object of class `hr_judge_registration`: a list of
#'   `sens_min`, `spec_min`, `swap_max`, `kappa_margin`, `claim`, `route`
#'   (`NULL` for a scoring claim), `task`, `alt_epsilon` and `alt_q` (each
#'   when given), `created_utc` (UTC
#'   text), `origin` (`"session"` or `"file"`) and `record_sha256`.
#'   `hr_judge_registration_save()` returns `path`, invisibly. `as_json()`
#'   returns the file's JSON as a `json`-classed string. `print()` returns
#'   `x` invisibly.
#' @section Errors:
#' A threshold outside \[0, 1\], an unknown claim or route, a `route`
#' given with a scoring claim, and `alt_epsilon` or `alt_q` out of range or
#' given without the `"alt_test"` route stop with class `gr_bad_setting`.
#' The reader
#' refuses a file as `hr_judge_validation_read()` does, and a stored
#' `record_sha256` that differs from the one computed again with
#' `hr_judge_registration_hash_mismatch` (and `hr_file_corrupt`). Saving a
#' registration changed after it was made stops with
#' `hr_judge_registration_hash_mismatch`.
#' @seealso [hr_judge_admit()], [hr_judge_validate()],
#'   `vignette("judges")`, section "Registering the claim"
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
                                  route = c("ceiling", "alt_test"), task = NULL,
                                  alt_epsilon = NULL, alt_q = NULL) {
  plain_args()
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
  x <- c(x, registration_alt_terms(alt_epsilon, alt_q, route))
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

#' The registered terms of the alternative annotator test, checked: a list
#' holding `alt_epsilon` and `alt_q`, each only when given. They belong to
#' the `"alt_test"` route alone. `stop_with` reports a bad value: the file
#' reader passes its own.
#' @noRd
registration_alt_terms <- function(alt_epsilon, alt_q, route,
                                   stop_with = function(msg) {
                                     gr_abort(msg, class = "gr_bad_setting")
                                   }) {
  if (is.null(alt_epsilon) && is.null(alt_q)) return(list())
  if (!identical(route, "alt_test")) {
    stop_with("`alt_epsilon` and `alt_q` belong to the route \"alt_test\" only.")
  }
  one <- function(v) is.numeric(v) && length(v) == 1L && !is.na(v)
  out <- list()
  if (!is.null(alt_epsilon)) {
    if (!one(alt_epsilon) || alt_epsilon < 0 || alt_epsilon >= 1) {
      stop_with("`alt_epsilon` must be one number in [0, 1).")
    }
    out$alt_epsilon <- as.numeric(alt_epsilon)
  }
  if (!is.null(alt_q)) {
    if (!one(alt_q) || alt_q <= 0 || alt_q >= 1) {
      stop_with("`alt_q` must be one number strictly between 0 and 1.")
    }
    out$alt_q <- as.numeric(alt_q)
  }
  out
}

#' The body of a registration file.
#' @noRd
registration_body <- function(x) {
  body <- list(sens_min = x$sens_min, spec_min = x$spec_min, swap_max = x$swap_max,
               kappa_margin = x$kappa_margin, claim = x$claim)
  if (!is.null(x$route)) body$route <- x$route
  if (!is.null(x$task)) body$task <- x$task
  if (!is.null(x$alt_epsilon)) body$alt_epsilon <- x$alt_epsilon
  if (!is.null(x$alt_q)) body$alt_q <- x$alt_q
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
  x <- c(x, registration_alt_terms(obj$alt_epsilon, obj$alt_q, route, stop_with = bad))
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
    cat(sprintf("  the test's epsilon at most %s, its q at most %s\n",
                if (is.null(x$alt_epsilon)) "the rule of thumb for its annotators" else
                  format(x$alt_epsilon),
                format(x$alt_q %||% .hr_registration_alt_q)))
  }
  invisible(x)
}

#' The admission format and the newest version this reader knows.
#' @noRd
.hr_admission_format <- "harnessr-judge-admission"
#' @noRd
.hr_admission_version <- 1L

#' The body fields of an admission's portable form.
#' @noRd
.hr_admission_fields <- c("admitted", "claim", "route", "thresholds", "thresholds_from",
                          "timing", "timing_reason", "conditions", "routes", "config_hash",
                          "validation_hash", "validation_record_sha256",
                          "registration_sha256", "task", "admitted_utc")

#' Admit a validated judge for a claim
#'
#' `hr_judge_admit()` reads a validation record from [hr_judge_validate()]
#' against registered thresholds and says whether the judge is admitted for
#' the claim, with a reason for each condition. It reads the record and never
#' changes it.
#'
#' Conditions, by claim:
#'
#' - `sensitivity` and `specificity`: the lower end of the interval must
#'   reach `sens_min` and `spec_min`. If the record holds design-weighted
#'   rates (`inclusion_prob` in [hr_judge_validate()]), their bootstrap
#'   intervals are read in place of the Wilson intervals, since they estimate
#'   the population the sample was drawn from. If the record holds cluster
#'   bootstrap intervals (`cluster` in [hr_judge_validate()]), the smaller of
#'   the two lower ends is tested, and the reason names the interval read:
#'   items from one cluster are not independent, so an interval that counts
#'   them one by one is too narrow. `clustered = FALSE` leaves the cluster
#'   bootstrap intervals unread, and the reason says so.
#' - `swap`: the swap-inconsistency rate must be at most `swap_max`. A
#'   one-order judge has no swap check, and the condition fails as not
#'   tested.
#' - For `claim = "replacement"` only, the route:
#'   - `ceiling`: the judge's kappa with people must be at least the human
#'     kappa minus `kappa_margin`. A record without a ceiling, with raters
#'     that rotate (alpha, not kappa), or with a kappa that is `NA` leaves the
#'     condition not tested. The two kappas differ in labels and items. The
#'     judge's is against the `human` column over every labelled item, and
#'     that column is often a consensus or adjudicated label. The human kappa
#'     is one rater against the other on the double-labelled items only. A
#'     cleaned consensus label holds less noise than one person's, so the
#'     comparison can favour the judge.
#'   - `alt_test`: `alt_test` must be a passing [hr_alt_test()]. Without one
#'     the condition is not tested, and the reason says how many raters the
#'     record's ceiling holds when that is fewer than the 3 the test needs.
#'     A larger `epsilon` or `q` makes that test easier to pass, and both are
#'     chosen when it is run. So a test run at an `epsilon` above the
#'     registered `alt_epsilon`, or at a `q` above the registered `alt_q`,
#'     leaves the condition not tested. Without a registered value the limits
#'     are the rule of thumb for the test's `expertise` (0.2 for experts,
#'     0.15 for skilled annotators, 0.1 for crowd workers) and a `q` of 0.05.
#'     An [hr_alt_test()] result names neither the judge nor the labels it
#'     was run on, so admission cannot check that it tested this judge, and
#'     the reason says so. Its figures are checked against each other
#'     (`passed` against `omega`, `omega` against the annotators' adjusted
#'     p-values and `q`); a result that no longer agrees with itself is
#'     refused.
#'
#' A `"scoring"` claim checks the first three only and needs no ceiling. The
#' judge is admitted when every condition passes; a condition not tested
#' does not pass.
#'
#' Thresholds come from `registration`, or from `...` when there is none.
#' Thresholds given in `...` are labelled post hoc, since they were chosen
#' with the record at hand. The same label goes on a registration made after
#' the scores were imported (the record's `labels_imported_utc`) or after the record was made
#' (`validated_at`), and one other than the registration the record was made
#' under (`registration_sha256`). The record keeps the import time only when
#' [hr_judge_validate()] was given the registration; a registration given
#' only here is compared with `validated_at` alone. The label records which
#' came first; it cannot stop a user who registers after looking at the
#' labels.
#'
#' @param validation An `hr_judge_validation`, made in the session or read
#'   from a file.
#' @param registration An [hr_judge_registration()], or `NULL` to give the
#'   thresholds in `...`.
#' @param alt_test For the `alt_test` route, an [hr_alt_test()] result.
#' @param ... Without `registration`, the thresholds, named as in
#'   [hr_judge_registration()]: `sens_min` and `spec_min` (required),
#'   `swap_max` and `kappa_margin` (0.10 each by default), `claim`, `route`,
#'   `alt_epsilon` and `alt_q`. With `registration`, nothing.
#' @param clustered `TRUE` (the default) reads the record's cluster bootstrap
#'   intervals for sensitivity and specificity where it holds them. `FALSE`
#'   reads the Wilson or design-weighted intervals alone, as before the
#'   cluster bootstrap intervals were read. Name it in full.
#' @param x An `hr_judge_admission`.
#' @param pretty For `as_json()`, `TRUE` to indent the text.
#' @return An object of class `hr_judge_admission`: a list of `admitted`
#'   (`TRUE` or `FALSE`), `claim`, `route` (`NULL` for a scoring claim),
#'   `thresholds` (a list of the four), `thresholds_from` (`"registration"`
#'   or `"arguments"`), `timing` (`"registered"` or `"post hoc"`),
#'   `timing_reason`, `conditions` (a data frame with one row per condition:
#'   `condition`, `result` (`"pass"`, `"fail"` or `"not tested"`), `value`,
#'   `threshold` and `reason`), `routes` (what the record's design supports
#'   for a replacement claim, one line per route), `config_hash`,
#'   `validation_hash`,
#'   `validation_record_sha256`, `registration_sha256` (`NULL` without a
#'   registration), `task` (when the record or registration names one),
#'   `admitted_utc`, `origin` (`"session"`) and `record_sha256`, the SHA-256
#'   of its canonical JSON as `as_json()` writes it. `print()` returns `x`
#'   invisibly.
#' @section Errors:
#' A record changed after it was made or read stops with
#' `hr_judge_validation_hash_mismatch`, and a changed registration with
#' `hr_judge_registration_hash_mismatch`. Thresholds in both `registration`
#' and `...`, in neither, or an unknown name in `...` stop with class
#' `gr_bad_setting`. An `alt_test` whose figures no longer agree with each
#' other stops with class `hr_alt_test_inconsistent`.
#' @seealso [hr_judge_registration()], [hr_judge_validate()], [hr_alt_test()],
#'   `vignette("judges")`, section "Admission"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
#'                        mode = "grade")
#' reg <- hr_judge_registration(sens_min = 0.75, spec_min = 0.70)
#' set.seed(3)
#' human <- rep(c(TRUE, FALSE), c(60, 60))
#' judge <- ifelse(runif(120) < 0.9, human, !human)
#' v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200,
#'                        registration = reg)
#' hr_judge_admit(v, reg)
#'
#' # The same thresholds given here are post hoc.
#' hr_judge_admit(v, sens_min = 0.75, spec_min = 0.70)
#'
#' # A replacement claim needs the human ceiling, which this record lacks.
#' hr_judge_admit(v, sens_min = 0.75, spec_min = 0.70, claim = "replacement")
hr_judge_admit <- function(validation, registration = NULL, alt_test = NULL, ...,
                           clustered = TRUE) {
  plain_args()
  validation_check_intact(validation)
  if (!is.logical(clustered) || length(clustered) != 1L || is.na(clustered)) {
    gr_abort("`clustered` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  dots <- plain_values(list(...))
  if (!is.null(registration)) {
    if (length(dots)) {
      gr_abort(paste("Give the thresholds in `registration` or in `...`, not both:",
                     "thresholds beside a registration would replace what it says."),
               class = "gr_bad_setting")
    }
    registration_check_intact(registration)
    th <- list(sens_min = registration$sens_min, spec_min = registration$spec_min,
               swap_max = registration$swap_max, kappa_margin = registration$kappa_margin,
               claim = registration$claim, route = registration$route,
               alt_epsilon = registration$alt_epsilon, alt_q = registration$alt_q)
    from <- "registration"
  } else {
    th <- admit_dots(dots)
    from <- "arguments"
  }
  if (!is.null(alt_test) && !inherits(alt_test, "hr_alt_test")) {
    gr_abort("`alt_test` must be an hr_alt_test() result, or NULL.", class = "gr_bad_setting")
  }
  if (!is.null(alt_test)) alt_check_consistent(alt_test)
  timing <- admit_timing(validation, registration)
  conds <- admit_conditions(validation, th, alt_test, clustered)
  x <- list(admitted = all(conds$result == "pass"), claim = th$claim, route = th$route,
            thresholds = th[c("sens_min", "spec_min", "swap_max", "kappa_margin")],
            thresholds_from = from, timing = timing$timing, timing_reason = timing$reason,
            conditions = conds, routes = admit_routes(validation),
            config_hash = validation$config_hash,
            validation_hash = validation$hash,
            validation_record_sha256 = validation$record_sha256 %||%
              validation_record_sha256(validation),
            registration_sha256 = registration$record_sha256)
  task <- validation$task %||% registration$task
  if (!is.null(task)) x$task <- task
  x$admitted_utc <- utc_stamp(Sys.time())
  x$origin <- "session"
  x <- structure(x, class = "hr_judge_admission")
  x$record_sha256 <- admission_sha256(x)
  x
}

#' The thresholds given in hr_judge_admit()'s `...`, checked.
#' @noRd
admit_dots <- function(dots) {
  known <- c("sens_min", "spec_min", "swap_max", "kappa_margin", "claim", "route",
             "alt_epsilon", "alt_q")
  if (!length(dots)) {
    gr_abort(paste("Give a `registration`, or the thresholds in `...` (at least `sens_min`",
                   "and `spec_min`), which are then labelled post hoc."),
             class = "gr_bad_setting")
  }
  nms <- names(dots)
  if (is.null(nms) || any(!nzchar(nms)) || any(!nms %in% known) || anyDuplicated(nms)) {
    gr_abort(sprintf("The thresholds in `...` must be named once each, from %s.",
                     paste0("`", known, "`", collapse = ", ")), class = "gr_bad_setting")
  }
  if (is.null(dots$sens_min) || is.null(dots$spec_min)) {
    gr_abort("The thresholds in `...` need `sens_min` and `spec_min`.", class = "gr_bad_setting")
  }
  one_of <- function(v, choices, what) {
    if (!is.character(v) || length(v) != 1L || !v %in% choices) {
      gr_abort(sprintf("`%s` must be one of %s.", what,
                       paste0("\"", choices, "\"", collapse = " or ")), class = "gr_bad_setting")
    }
    v
  }
  claim <- one_of(dots$claim %||% "scoring", c("scoring", "replacement"), "claim")
  if (claim == "scoring" && !is.null(dots$route)) {
    gr_abort("A scoring claim has no route: leave `route` out.", class = "gr_bad_setting")
  }
  route <- if (claim == "replacement") {
    one_of(dots$route %||% "ceiling", c("ceiling", "alt_test"), "route")
  }
  c(registration_values(dots$sens_min, dots$spec_min, dots$swap_max %||% 0.10,
                        dots$kappa_margin %||% 0.10, claim, route),
    registration_alt_terms(dots$alt_epsilon, dots$alt_q, route))
}

#' Whether the thresholds were registered before the labels: the label and
#' its reason.
#' @noRd
admit_timing <- function(validation, registration) {
  post <- function(why) list(timing = "post hoc", reason = why)
  if (is.null(registration)) {
    return(post("the thresholds were given to hr_judge_admit(), with the record at hand"))
  }
  made <- registration$created_utc
  at <- parse_utc_stamp(made)
  stored <- validation$registration_sha256
  if (!is.null(stored) && !identical(stored, registration$record_sha256)) {
    return(post(sprintf(paste("the record was made under another registration",
                              "(record_sha256 %s), not this one (%s)"),
                        substr(stored, 1, 12), substr(registration$record_sha256, 1, 12))))
  }
  # An import time is kept to the second, so a registration counts as later
  # only from the next whole second on.
  imported <- validation$labels_imported_utc
  if (!is.null(imported) && !is.na(parse_utc_stamp(imported)) &&
      floor(at) > floor(parse_utc_stamp(imported))) {
    return(post(sprintf("the registration was made at %s, after the scores were imported at %s",
                        made, imported)))
  }
  validated <- validation$validated_at
  if (!is.na(parse_utc_stamp(validated)) && at > parse_utc_stamp(validated)) {
    return(post(sprintf("the registration was made at %s, after the record (%s)", made,
                        validated)))
  }
  reason <- if (is.null(imported) && is.null(stored)) {
    sprintf(paste("the registration was made at %s, before the record (%s); the record was",
                  "made without a registration and keeps no import time for its scores, so",
                  "its order against labelling is not shown"), made, validated)
  } else if (is.null(imported)) {
    sprintf(paste("the registration was made at %s, before the record (%s); the record has",
                  "no import time for its scores, so its order against labelling is not",
                  "shown"), made, validated)
  } else if (floor(at) == floor(parse_utc_stamp(imported))) {
    sprintf(paste("the registration was made at %s, in the second the scores were imported",
                  "(%s, kept to the second); their order within that second is not shown"),
            made, imported)
  } else {
    sprintf("the registration was made at %s, before the scores were imported at %s",
            made, imported)
  }
  list(timing = "registered", reason = reason)
}

#' One row per condition the claim checks.
#' @noRd
admit_conditions <- function(v, th, alt_test, clustered = TRUE) {
  row <- function(condition, result, value, threshold, reason) {
    data.frame(condition = condition, result = result, value = as.numeric(value),
               threshold = as.numeric(threshold), reason = reason, stringsAsFactors = FALSE)
  }
  rate <- function(name, plain, weighted, min) {
    use_w <- !is.null(weighted)
    r <- if (use_w) weighted else plain
    what <- if (use_w) "design-weighted interval" else "Wilson interval"
    if (is.na(r$lower)) {
      return(row(name, "not tested", NA, min,
                 sprintf("the %s has no lower bound %s", what, no_interval_why(v$B))))
    }
    lower <- r$lower
    note <- ""
    # Items of one cluster are not independent, so the record's cluster
    # bootstrap bound is read where it is the smaller one. It is never read
    # where it is larger: a rate that is the same in every cluster has no
    # bootstrap interval, or, in a record made before that was so, one with no
    # width, which is no evidence of the rate.
    cl <- if (is.data.frame(v$clustered)) v$clustered[v$clustered$statistic == name, ]
    if (!is.null(cl) && nrow(cl) == 1L && is.na(cl$lower)) {
      note <- sprintf("; the record's cluster bootstrap gave no interval%s",
                      if (isTRUE(v$B == 0)) " (B = 0)" else "")
    } else if (!is.null(cl) && nrow(cl) == 1L) {
      if (!clustered) {
        note <- sprintf("; the record's cluster bootstrap bound %.3f was not read (`clustered = FALSE`)",
                        cl$lower)
      } else if (cl$lower < lower) {
        note <- sprintf(", which is below the %s's %.3f", what, lower)
        what <- sprintf("cluster bootstrap interval (%d clusters)", cl$clusters)
        lower <- cl$lower
      } else {
        note <- sprintf("; the record's cluster bootstrap bound %.3f is not lower%s", cl$lower,
                        if (cl$upper - cl$lower < 1e-12) " (that interval has no width)" else "")
      }
    }
    ok <- lower >= min
    row(name, if (ok) "pass" else "fail", lower, min,
        sprintf("lower bound of the %s %.3f is %s %.2f%s", what, lower,
                if (ok) "at or above" else "below", min, note))
  }
  out <- rbind(
    rate("sensitivity", v$sensitivity, v$sensitivity_weighted, th$sens_min),
    rate("specificity", v$specificity, v$specificity_weighted, th$spec_min))
  sw <- v$swap_inconsistency
  out <- rbind(out, if (is.na(sw$estimate)) {
    row("swap", "not tested", NA, th$swap_max,
        paste0(if (isTRUE(v$config$orders >= 2)) {
          "no labelled row says whether the orders agreed"
        } else "the judge was asked in one order only", ", so swap inconsistency was not measured"))
  } else {
    ok <- sw$estimate <= th$swap_max
    row("swap", if (ok) "pass" else "fail", sw$estimate, th$swap_max,
        sprintf("swap inconsistency %.3f is %s %.2f", sw$estimate,
                if (ok) "at or below" else "above", th$swap_max))
  })
  if (th$claim == "replacement") {
    out <- rbind(out, if (identical(th$route, "alt_test")) admit_alt(v, alt_test, th) else
      admit_ceiling(v, th$kappa_margin))
  }
  rownames(out) <- NULL
  out
}

#' The ceiling route's row.
#' @noRd
admit_ceiling <- function(v, margin) {
  row <- function(result, value, reason) {
    data.frame(condition = "ceiling", result = result, value = as.numeric(value),
               threshold = -margin, reason = reason, stringsAsFactors = FALSE)
  }
  if (is.null(v$n_ceiling)) {
    return(row("not tested", NA, paste("the record has no human ceiling: validate with",
                                       "`ceiling`, people's scores on double-labelled items")))
  }
  if (!identical(v$ceiling_design, "fixed pair")) {
    return(row("not tested", NA, sprintf(paste("raters rotate over the %d double-labelled",
                                               "items, so there is no kappa between one pair",
                                               "(Krippendorff's alpha %.3f is not compared)"),
                                         v$n_ceiling, v$human_alpha$estimate)))
  }
  judge_k <- v$kappa$estimate
  human_k <- v$human_kappa$estimate
  if (is.na(judge_k) || is.na(human_k)) {
    return(row("not tested", NA, sprintf(paste("the %s kappa is NA (one class only, say),",
                                               "so the two cannot be compared"),
                                         if (is.na(human_k)) "human" else "judge")))
  }
  diff <- judge_k - human_k
  # A difference of the margin itself passes, whatever rounding did to its last bit.
  ok <- diff >= -margin - 1e-12
  small <- if (v$n_ceiling < .hr_ceiling_design_items) {
    sprintf("; the ceiling rests on %d items, under the %d the design asks for", v$n_ceiling,
            .hr_ceiling_design_items)
  } else ""
  row(if (ok) "pass" else "fail", diff,
      sprintf("judge kappa %.3f is %s the human kappa %.3f by %.3f, %s the margin %.2f%s",
              judge_k, if (diff >= 0) "above" else "below", human_k, abs(diff),
              if (ok) "within" else "outside", margin, small))
}

#' The alternative annotator test route's row.
#' @noRd
admit_alt <- function(v, alt_test, th = list()) {
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  row <- function(result, value, reason) {
    data.frame(condition = "alt_test", result = result, value = as.numeric(value),
               threshold = 0.5, reason = reason, stringsAsFactors = FALSE)
  }
  if (is.null(alt_test)) {
    k <- length(v$ceiling_raters)
    why <- if (is.null(v$ceiling_raters)) {
      paste("no hr_alt_test() result was given; the test needs 3 or more annotators with",
            "30 or more items each")
    } else if (k < 3L) {
      sprintf(paste("no hr_alt_test() result was given, and the record's ceiling has %d",
                    "rater(s), fewer than the 3 the alternative annotator test needs"), k)
    } else {
      sprintf(paste("no hr_alt_test() result was given; the record's ceiling has %d raters,",
                    "and the test needs 30 or more items from each"), k)
    }
    return(row("not tested", NA, why))
  }
  # A larger epsilon or q makes the test easier to pass, and both are chosen
  # when it is run, so a test run above the limit does not test the claim.
  eps_max <- th$alt_epsilon %||% .hr_alt_epsilon[[alt_test$expertise]]
  eps_what <- if (is.null(th$alt_epsilon)) {
    sprintf("the rule of thumb %s for %s annotators", format(eps_max), alt_test$expertise)
  } else {
    sprintf("the limit %s (`alt_epsilon`)", format(eps_max))
  }
  if (alt_test$epsilon > eps_max + 1e-12) {
    return(row("not tested", NA,
               sprintf(paste("the test was run at epsilon %s, above %s, and a larger epsilon",
                             "is easier to pass; run hr_alt_test() at that epsilon or lower"),
                       format(alt_test$epsilon), eps_what)))
  }
  q_max <- th$alt_q %||% .hr_registration_alt_q
  if (alt_test$q > q_max + 1e-12) {
    return(row("not tested", NA,
               sprintf(paste("the test was run at q = %s, above %s, and a larger q is easier",
                             "to pass; run hr_alt_test() at that q or lower"),
                       format(alt_test$q),
                       if (is.null(th$alt_q)) sprintf("its default %s", format(q_max)) else
                         sprintf("the limit %s (`alt_q`)", format(q_max)))))
  }
  n_ann <- nrow(alt_test$per_annotator)
  row(if (isTRUE(alt_test$passed)) "pass" else "fail", alt_test$omega,
      sprintf(paste("winning rate %.3f over %d annotator(s) at epsilon %.2f: %s; the test",
                    "names neither the judge nor its labels, so that it tested this judge",
                    "is not checked"), alt_test$omega,
              n_ann, alt_test$epsilon, if (isTRUE(alt_test$passed)) "passed" else "failed"))
}

#' Stop unless an hr_alt_test() result still agrees with itself: `passed`
#' with `omega`, `omega` with the annotators' rejections, and those with the
#' adjusted p-values and `q`. The result carries no hash, so this is what can
#' be checked of it: it catches a verdict or a rate edited by hand, not
#' edited p-values.
#' @noRd
alt_check_consistent <- function(alt_test) {
  per <- alt_test$per_annotator
  num1 <- function(v) is.numeric(v) && length(v) == 1L && !is.na(v)
  ok <- num1(alt_test$omega) && num1(alt_test$epsilon) && num1(alt_test$q) &&
    is.logical(alt_test$passed) && length(alt_test$passed) == 1L && !is.na(alt_test$passed) &&
    is.character(alt_test$expertise) && length(alt_test$expertise) == 1L &&
    isTRUE(alt_test$expertise %in% names(.hr_alt_epsilon)) &&
    is.data.frame(per) && nrow(per) >= 3L &&
    is.numeric(per$p_value) && is.numeric(per$p_adjusted) && is.logical(per$rejected) &&
    !anyNA(per$p_value) && !anyNA(per$p_adjusted) && !anyNA(per$rejected)
  ok <- ok &&
    isTRUE(all.equal(stats::p.adjust(per$p_value, method = "BY"), per$p_adjusted)) &&
    identical(per$rejected, per$p_adjusted <= alt_test$q) &&
    isTRUE(all.equal(alt_test$omega, mean(per$rejected))) &&
    identical(alt_test$passed, alt_test$omega >= 0.5)
  if (!ok) {
    gr_abort(paste("`alt_test` was changed after hr_alt_test() made it: its `passed`, `omega`,",
                   "`q` and per-annotator p-values no longer agree. Run hr_alt_test() again."),
             class = "hr_alt_test_inconsistent")
  }
  invisible(alt_test)
}

#' What a validation record's design supports for a replacement claim, one
#' line per route.
#' @noRd
admit_routes <- function(v) {
  n <- v$n_ceiling
  ceiling <- if (is.null(n)) {
    "ceiling: not measured (the record has no `ceiling`)"
  } else if (!identical(v$ceiling_design, "fixed pair")) {
    sprintf("ceiling: not supported (raters rotate over %d items; it needs one fixed pair)", n)
  } else if (is.null(v$human_kappa) || is.na(v$human_kappa$estimate)) {
    sprintf("ceiling: not supported (the kappa between the pair on %d items is NA)", n)
  } else if (n < .hr_ceiling_design_items) {
    sprintf("ceiling: supported, one fixed pair on %d items, under the %d the design asks for",
            n, .hr_ceiling_design_items)
  } else {
    sprintf("ceiling: supported, one fixed pair on %d items", n)
  }
  k <- length(v$ceiling_raters)
  alt <- if (is.null(v$ceiling_raters)) {
    "alternative annotator test: needs 3 or more annotators with 30 or more items each"
  } else if (k < 3L) {
    sprintf("alternative annotator test: not supported (%d rater(s); it needs 3 or more)", k)
  } else {
    sprintf("alternative annotator test: possible if each of the %d raters scored 30 or more items",
            k)
  }
  c(ceiling, alt)
}

#' The body of an admission's portable form.
#' @noRd
admission_body <- function(x) {
  cond <- x$conditions
  rows <- lapply(seq_len(nrow(cond)), function(i) {
    num <- function(v) if (is.na(v)) NULL else v
    list(condition = cond$condition[i], result = cond$result[i], value = num(cond$value[i]),
         threshold = num(cond$threshold[i]), reason = cond$reason[i])
  })
  body <- list(admitted = x$admitted, claim = x$claim)
  if (!is.null(x$route)) body$route <- x$route
  body <- c(body, list(thresholds = x$thresholds, thresholds_from = x$thresholds_from,
                       timing = x$timing, timing_reason = x$timing_reason,
                       conditions = rows, routes = I(as.character(x$routes)),
                       config_hash = x$config_hash,
                       validation_hash = x$validation_hash,
                       validation_record_sha256 = x$validation_record_sha256))
  if (!is.null(x$registration_sha256)) body$registration_sha256 <- x$registration_sha256
  if (!is.null(x$task)) body$task <- x$task
  body$admitted_utc <- x$admitted_utc
  body
}

#' The `record_sha256` of an admission.
#' @noRd
admission_sha256 <- function(x) {
  envelope_make(.hr_admission_format, .hr_admission_version, admission_body(x),
                sha256_field = "record_sha256")[["record_sha256"]]
}

#' Stop unless `x` is an admission unchanged since it was made or read.
#' @noRd
admission_check_intact <- function(x, arg = "admission") {
  if (!inherits(x, "hr_judge_admission")) {
    gr_abort(sprintf("`%s` must be an admission from hr_judge_admit().", arg),
             class = "gr_bad_setting")
  }
  now <- tryCatch(admission_sha256(x), error = function(e) NA_character_)
  if (!is.character(x$record_sha256) || !identical(now, x$record_sha256)) {
    gr_abort(sprintf("`%s` was changed after it was made or read.", arg),
             class = "hr_judge_admission_hash_mismatch")
  }
  invisible(x)
}

#' An admission from its JSON text, checked by its `record_sha256`: the
#' reader the store uses (store_get_object() in core-store.R).
#' @noRd
admission_read <- function(x) {
  obj <- tryCatch(
    envelope_read(x, .hr_admission_format, .hr_admission_version,
                  known = .hr_admission_fields, sha256_field = "record_sha256",
                  max_bytes = .hr_registration_max_bytes),
    hr_file_corrupt = function(e) {
      file_refuse("The admission's content does not match its `record_sha256`.",
                  c("hr_judge_admission_hash_mismatch", "hr_file_corrupt"))
    })
  bad <- function(msg) file_refuse(msg, "hr_file_invalid")
  need <- setdiff(.hr_admission_fields, c("route", "registration_sha256", "task"))
  if (length(setdiff(need, names(obj)))) {
    bad(sprintf("The admission lacks %s.",
                paste0("`", setdiff(need, names(obj)), "`", collapse = ", ")))
  }
  if (!is.list(obj$conditions) || !length(obj$conditions)) bad("`conditions` must be an array.")
  conds <- tryCatch(do.call(rbind, lapply(obj$conditions, function(r) {
    data.frame(condition = r$condition, result = r$result,
               value = if (is.null(r$value)) NA_real_ else as.numeric(r$value),
               threshold = if (is.null(r$threshold)) NA_real_ else as.numeric(r$threshold),
               reason = r$reason, stringsAsFactors = FALSE)
  })), error = function(e) bad("`conditions` holds a row of the wrong form."))
  th <- lapply(obj$thresholds, as.numeric)
  # `[[` and not `$`: a scoring claim has no `route`, and `$` would match
  # `routes` in its place.
  x <- list(admitted = isTRUE(obj$admitted), claim = obj$claim, route = obj[["route"]],
            thresholds = th[c("sens_min", "spec_min", "swap_max", "kappa_margin")],
            thresholds_from = obj$thresholds_from, timing = obj$timing,
            timing_reason = obj$timing_reason, conditions = conds,
            routes = vapply(obj$routes, as.character, character(1)), config_hash = obj$config_hash, validation_hash = obj$validation_hash,
            validation_record_sha256 = obj$validation_record_sha256,
            registration_sha256 = obj$registration_sha256)
  if (!is.null(obj$task)) x$task <- obj$task
  x$admitted_utc <- obj$admitted_utc
  x$origin <- "file"
  x <- structure(x, class = "hr_judge_admission")
  x$record_sha256 <- obj$record_sha256
  if (!identical(admission_sha256(x), x$record_sha256)) {
    bad(paste("The admission holds a value in a form harnessr does not write, so its",
              "`record_sha256` cannot be checked again once read."))
  }
  x
}

#' @rdname hr_judge_admit
#' @export
as_json.hr_judge_admission <- function(x, pretty = TRUE, ...) {
  admission_check_intact(x, "x")
  txt <- canonical_json(envelope_make(.hr_admission_format, .hr_admission_version,
                                      admission_body(x), sha256_field = "record_sha256"))
  if (isTRUE(pretty)) txt <- as.character(jsonlite::prettify(txt, indent = 2))
  structure(txt, class = "json")
}

#' @rdname hr_judge_admit
#' @export
print.hr_judge_admission <- function(x, ...) {
  cat(sprintf("<hr_judge_admission> %s for a %s claim%s\n",
              if (isTRUE(x$admitted)) "admitted" else "not admitted", x$claim,
              if (is.null(x$route)) "" else sprintf(" by the %s route", x$route)))
  cat(sprintf("  thresholds: %s (from the %s); %s\n", x$timing,
              if (x$thresholds_from == "registration") "registration" else "arguments",
              x$timing_reason))
  cat(sprintf("  record: config %s, record_sha256 %s%s\n", substr(x$config_hash, 1, 12),
              substr(x$validation_record_sha256, 1, 12),
              if (is.null(x$task)) "" else paste0(", task ", rubric_show(x$task, "    "))))
  for (i in seq_len(nrow(x$conditions))) {
    r <- x$conditions[i, ]
    cat(sprintf("  %-11s %-10s %s\n", r$condition, r$result, r$reason))
  }
  cat("  Routes the record supports for a replacement claim:\n")
  cat(paste0("    ", x$routes), sep = "\n")
  invisible(x)
}
