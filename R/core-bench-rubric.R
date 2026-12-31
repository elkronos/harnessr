# core-bench-rubric.R: a grading rubric as an object and a file, with a
# SHA-256 over what decides a judge's grades.
#
# The rubric block (criterion, reference, scale, levels, pass levels, anchors
# and examples) is normalised and hashed as canonical JSON
# (core-util-canonical.R). The id, version, author, creation time and notes
# describe the rubric and stay out of the hash, so relabelling a rubric does
# not make it a new one, while any change to what the judge reads does.
# Validation records ride along in `validations` for sharing, each read with
# hr_judge_validation_read() and each for a judge configuration built from
# this rubric. They never make the rubric itself "validated", and they stay
# out of `rubric_sha256`.

#' The rubric file's format name and the newest version this reader knows.
#' @noRd
.hr_rubric_format <- "harnessr-rubric"
#' @noRd
.hr_rubric_schema_version <- 1L

#' The fields of a rubric file beside the envelope, and of its rubric block.
#' @noRd
.hr_rubric_file_fields <- c("id", "version", "author", "created_utc", "notes", "rubric",
                            "rubric_sha256", "validations")
#' @noRd
.hr_rubric_block_fields <- c("criterion", "reference", "scale", "levels", "pass_levels",
                             "anchors", "examples")
#' @noRd
.hr_rubric_example_fields <- c("input", "output", "grade", "why")

#' A grading rubric: what a judge grades, and on which scale
#'
#' `hr_rubric()` builds a rubric for a judge that grades one response against
#' a reference answer: one criterion, the grades it allows, which of them
#' count as a pass, a description of each grade and worked examples.
#' `rubric_sha256` is the SHA-256 of the rubric's canonical JSON, so two
#' people holding rubrics with the same `rubric_sha256` hold the same
#' rubric, whatever language wrote the file. [hr_rubric_save()] writes it as
#' a file and [hr_rubric_read()] reads one back.
#'
#' `rubric_sha256` covers the criterion, `reference` (always `"required"`),
#' the scale, the levels, the pass levels, the anchors and the examples. It
#' does not cover `id`, `version`, `author`, `notes` or the creation time: a
#' new author or version label leaves the hash as it was, and any change to
#' what the judge reads gives a new hash. Before hashing, the text is
#' normalised:
#'
#' - each string is trimmed of spaces, tabs and line ends at either end, and
#'   CRLF becomes LF;
#' - levels, pass levels and examples are always arrays; pass levels are put
#'   in the order of `levels`;
#' - anchors are an object keyed by level, so their order does not matter;
#' - each example has all four fields, with `NA` or a missing `input`,
#'   `output` or `why` written as `""`.
#'
#' A person writes a rubric's prompt text, and someone other than you wrote
#' a shared rubric. Printing a rubric shows its criterion, anchors and examples
#' in full, with control characters, the marks that reorder text and the
#' characters that Unicode lets a program leave out of what it shows (such as a
#' zero-width space, a variation selector or a tag character) written as
#' visible escape codes, so a terminal cannot hide any of it. Some of these are
#' ordinary in Persian, Mongolian and Indic scripts and in emoji (U+FE0F, U+200D),
#' and are shown as codes there too. A space of any kind is printed as it is, so
#' a no-break space looks like a plain one. Print a rubric you were sent and
#' read all three before you use it.
#' [hr_judge_config()] takes a rubric for a grade-mode judge and shows the
#' text the judge reads.
#'
#' @param criterion The criterion the judge applies, one non-blank string.
#' @param levels The grades a judge may give, two or more distinct non-blank
#'   strings. Whole numbers are allowed and stored as strings, so `5:1` gives
#'   `"5"` to `"1"`. For an ordinal scale, list the best grade first.
#' @param anchors `NULL`, or a description for each level: a named character
#'   vector or a named list of strings, one per level. A level without one is
#'   refused. An anchor for a name that is not a level is dropped with a
#'   warning of class `hr_rubric_anchor_dropped`.
#' @param scale `"nominal"` (the grades have no order) or `"ordinal"` (they
#'   are ranked, best first).
#' @param pass_levels The grades that count as a pass, a subset of `levels`
#'   with at least one grade left out; the first level by default. On an
#'   ordinal scale they must be the best grades: with `levels = 5:1`,
#'   `pass_levels = c(5, 4)` makes a 4 a pass.
#' @param examples `NULL`, or a data frame of worked examples with columns
#'   `grade` (a level) and any of `input`, `output` and `why`. A missing
#'   column or `NA` is `""`. Any other column is refused.
#' @param id,version,author,notes `NULL`, or one string each describing the
#'   rubric: a short name, a version label (a whole number is stored as a
#'   string), who wrote it and anything else. None of them is in
#'   `rubric_sha256`.
#' @param ... `hr_rubric()` refuses any other argument with class
#'   `hr_bad_rubric`; `criteria` is reserved for rubrics with more than one
#'   criterion, which this version does not support. `print()` and
#'   `as_json()` ignore other arguments.
#' @param x An `hr_rubric`.
#' @param pretty For `as_json()`, `TRUE` to indent the text; `FALSE` gives
#'   the canonical text the file holds, without its final newline.
#' @return `hr_rubric()` returns an object of class `hr_rubric`: a list of
#'   `criterion`, `reference`, `scale`, `levels`, `pass_levels`, `anchors`
#'   (a named character vector in level order, empty when none), `examples`
#'   (a data frame with columns `input`, `output`, `grade` and `why`, with no
#'   rows when none), `id`, `version`, `author`, `notes`, `created_utc` (when
#'   it was made, UTC), `rubric_sha256`, `validations` (judge validation
#'   records carried for sharing, a list, empty here; see
#'   [hr_rubric_attach()]) and `extra` (fields of your own
#'   from a file, or `NULL`). `as_json()` returns the file's JSON as a
#'   `json`-classed string. `print()` returns `x` invisibly.
#' @section Errors:
#' A rubric that breaks a rule above is refused with class `hr_bad_rubric`.
#' @seealso [hr_rubric_save()], [hr_judge_config()],
#'   `vignette("judges")`, section "Rubrics"
#' @family judges
#' @export
#' @examples
#' r <- hr_rubric("Does the response give the reference's answer?",
#'                anchors = c(pass = "States the same figure as the reference.",
#'                            fail = "States another figure, or none."),
#'                id = "faithful-answer", version = 1)
#' r
#' r$rubric_sha256
#'
#' # Outer whitespace and anchor order do not change the hash.
#' same <- hr_rubric("  Does the response give the reference's answer?\n",
#'                   anchors = c(fail = "States another figure, or none.",
#'                               pass = "States the same figure as the reference."))
#' identical(same$rubric_sha256, r$rubric_sha256)
#'
#' # A five-point scale where a 4 or a 5 passes.
#' hr_rubric("How well does the summary keep the source's findings?",
#'           levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
hr_rubric <- function(criterion, levels = c("pass", "fail"), anchors = NULL,
                      scale = c("nominal", "ordinal"), pass_levels = levels[1],
                      examples = NULL, id = NULL, version = NULL, author = NULL,
                      notes = NULL, ...) {
  plain_args()
  dots <- list(...)
  if (length(dots)) {
    nms <- names(dots) %||% rep("", length(dots))
    if ("criteria" %in% nms) rubric_refuse_criteria()
    nms[!nzchar(nms)] <- "(unnamed)"
    rubric_refuse(sprintf("hr_rubric() has no argument %s.",
                          paste0("`", nms, "`", collapse = ", ")))
  }
  if (missing(criterion)) rubric_refuse("Give `criterion`, what the judge grades.")
  if (identical(scale, c("nominal", "ordinal"))) scale <- "nominal"
  rubric_build(criterion = criterion, levels = levels, anchors = anchors, scale = scale,
               pass_levels = pass_levels, examples = examples, id = id, version = version,
               author = author, notes = notes, created_utc = rubric_now())
}

#' Build and check a rubric from its parts: what hr_rubric() and
#' hr_rubric_read() share.
#' @noRd
rubric_build <- function(criterion, levels, anchors, scale, pass_levels, examples,
                         id = NULL, version = NULL, author = NULL, notes = NULL,
                         created_utc = NULL, validations = list(), extra = NULL,
                         reference = "required") {
  if (!identical(reference, "required")) {
    rubric_refuse(paste("`reference` must be \"required\": this version grades a response",
                        "against a reference answer only."))
  }
  criterion <- rubric_text(criterion, "criterion")
  if (!is.character(scale) || length(scale) != 1L || is.na(scale) ||
      !scale %in% c("nominal", "ordinal")) {
    rubric_refuse("`scale` must be \"nominal\" or \"ordinal\".")
  }
  levels <- rubric_labels(levels, "levels")
  if (length(levels) < 2L) rubric_refuse("`levels` must hold two grades or more.")
  if (anyDuplicated(levels)) {
    rubric_refuse(sprintf("`levels` holds \"%s\" twice.", levels[anyDuplicated(levels)]))
  }
  pass_levels <- rubric_labels(pass_levels, "pass_levels")
  if (!length(pass_levels)) rubric_refuse("`pass_levels` must name at least one level.")
  odd <- setdiff(pass_levels, levels)
  if (length(odd)) {
    rubric_refuse(sprintf("`pass_levels` must be levels; %s is not.",
                          paste0("\"", odd, "\"", collapse = ", ")))
  }
  pass_levels <- levels[levels %in% pass_levels]
  if (length(pass_levels) == length(levels)) {
    rubric_refuse("`pass_levels` must leave out at least one level, or every grade passes.")
  }
  if (scale == "ordinal" && !identical(pass_levels, levels[seq_along(pass_levels)])) {
    rubric_refuse(paste("On an ordinal scale the pass levels must be the best grades, listed",
                        "first in `levels`. List the levels best first."))
  }
  anchors <- rubric_anchors(anchors, levels)
  examples <- rubric_examples(examples, levels)
  validations <- rubric_validations(validations)
  if (!is.null(extra) && (!is.list(extra) || is.null(names(extra)))) {
    rubric_refuse("`extra` must be a named list, a JSON object in the file.")
  }
  x <- list(criterion = criterion, reference = "required", scale = scale, levels = levels,
            pass_levels = pass_levels, anchors = anchors, examples = examples,
            id = rubric_note(id, "id"), version = rubric_note(version, "version", number = TRUE),
            author = rubric_note(author, "author"), notes = rubric_note(notes, "notes"),
            created_utc = rubric_note(created_utc, "created_utc"),
            rubric_sha256 = NA_character_, validations = validations, extra = extra)
  x$rubric_sha256 <- canonical_sha256(rubric_block(x))
  rubric_validations_match(x$validations, x$rubric_sha256)
  structure(x, class = "hr_rubric")
}

#' The rubric block as canonical JSON writes it: the part `rubric_sha256`
#' covers.
#' @noRd
rubric_block <- function(x) {
  anchors <- as.list(x$anchors)
  if (!length(anchors)) anchors <- stats::setNames(list(), character(0))
  ex <- x$examples
  examples <- lapply(seq_len(nrow(ex)), function(i) {
    list(input = ex$input[i], output = ex$output[i], grade = ex$grade[i], why = ex$why[i])
  })
  list(criterion = x$criterion, reference = x$reference, scale = x$scale,
       levels = I(x$levels), pass_levels = I(x$pass_levels), anchors = anchors,
       examples = examples)
}

#' The file body of a rubric: every field but the envelope's own and
#' `rubric_sha256`, which envelope_make() adds.
#' @noRd
rubric_body <- function(x) {
  body <- list(id = x$id, version = x$version, author = x$author,
               created_utc = x$created_utc, notes = x$notes, rubric = rubric_block(x),
               validations = unname(lapply(x$validations, validation_envelope)))
  body <- body[!vapply(body, is.null, logical(1))]
  if (!is.null(x$extra)) body$extra <- x$extra
  body
}

#' A rubric, checked: built by hr_rubric() or hr_rubric_read() and unchanged
#' since.
#' @noRd
check_rubric <- function(x, arg = "rubric") {
  if (!inherits(x, "hr_rubric") || !is.character(x$rubric_sha256)) {
    rubric_refuse(sprintf("`%s` must come from hr_rubric() or hr_rubric_read().", arg))
  }
  again <- rubric_build(criterion = x$criterion, levels = x$levels, anchors = x$anchors,
                        scale = x$scale, pass_levels = x$pass_levels, examples = x$examples,
                        id = x$id, version = x$version, author = x$author, notes = x$notes,
                        created_utc = x$created_utc, validations = x$validations,
                        extra = x$extra, reference = x$reference)
  if (!identical(again$rubric_sha256, x$rubric_sha256)) {
    gr_abort(sprintf(paste("`%s` was changed after it was built, so its `rubric_sha256` no",
                           "longer describes it. Build it again with hr_rubric()."), arg),
             class = "hr_rubric_hash_mismatch")
  }
  again
}

#' @noRd
rubric_refuse <- function(msg, class = character(0), ...) {
  stop(structure(class = c(class, "hr_bad_rubric", "gr_error", "error", "condition"),
                 list(message = msg, call = NULL, ...)))
}

#' @noRd
rubric_refuse_criteria <- function() {
  rubric_refuse(paste("`criteria` is reserved for rubrics with more than one criterion,",
                      "which this version does not support. Give one `criterion`."))
}

#' The time now, as the file writes it.
#' @noRd
rubric_now <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

#' Trim spaces, tabs and line ends at both ends, after CRLF becomes LF. Text
#' with no encoding label is labelled first: in a C locale enc2utf8() would
#' write its bytes as codes, and the rubric would have another hash there.
#' @noRd
rubric_trim <- function(x) {
  x <- gsub("\r\n", "\n", enc2utf8(label_utf8(as.character(x))), fixed = TRUE)
  mark_utf8(gsub("^[ \t\r\n]+|[ \t\r\n]+$", "", x, perl = TRUE))
}

#' One non-blank string, trimmed.
#' @noRd
rubric_text <- function(x, what) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(rubric_trim(x))) {
    rubric_refuse(sprintf("`%s` must be one non-blank string.", what))
  }
  rubric_trim(x)
}

#' Grade labels: a character vector, or whole numbers stored as strings.
#' @noRd
rubric_labels <- function(x, what) {
  if (is.list(x) && !is.data.frame(x)) {
    ok <- vapply(x, function(el) (is.character(el) || is.numeric(el)) && length(el) == 1L,
                 logical(1))
    if (!all(ok)) rubric_refuse(sprintf("`%s` must hold strings only.", what))
    x <- unlist(lapply(x, plain_int64), use.names = FALSE)
  }
  x <- plain_int64(x)
  if (is.numeric(x)) {
    if (anyNA(x) || any(!is.finite(x)) || any(x != round(x))) {
      rubric_refuse(sprintf("`%s` must be strings or whole numbers.", what))
    }
    x <- format(x, scientific = FALSE, trim = TRUE)
  }
  if (!is.character(x) || anyNA(x)) {
    rubric_refuse(sprintf("`%s` must be strings or whole numbers, with none missing.", what))
  }
  x <- rubric_trim(unname(x))
  if (!all(nzchar(x))) rubric_refuse(sprintf("`%s` must not hold a blank grade.", what))
  x
}

#' Anchors as a named character vector in level order.
#' @noRd
rubric_anchors <- function(anchors, levels) {
  if (is.null(anchors) || !length(anchors)) return(stats::setNames(character(0), character(0)))
  if (is.list(anchors)) {
    ok <- vapply(anchors, function(el) is.null(el) || (is.character(el) && length(el) == 1L),
                 logical(1))
    if (!all(ok)) rubric_refuse("Each anchor must be one string.")
    anchors <- vapply(anchors, function(el) if (is.null(el)) NA_character_ else el,
                      character(1))
  }
  nms <- names(anchors)
  if (!is.character(anchors) || is.null(nms) || anyNA(nms) || !all(nzchar(nms))) {
    rubric_refuse("`anchors` must be named by level: a description for each grade.")
  }
  nms <- rubric_trim(nms)
  if (anyDuplicated(nms)) {
    rubric_refuse(sprintf("`anchors` names the level \"%s\" twice.", nms[anyDuplicated(nms)]))
  }
  dropped <- setdiff(nms, levels)
  if (length(dropped)) {
    msg <- sprintf("Dropped the anchors for %s, which %s not among the levels.",
                   paste0("\"", dropped, "\"", collapse = ", "),
                   if (length(dropped) == 1L) "is" else "are")
    warning(structure(class = c("hr_rubric_anchor_dropped", "gr_warning", "warning", "condition"),
                      list(message = msg, call = NULL, dropped = dropped)))
  }
  txt <- ifelse(is.na(anchors), "", rubric_trim(ifelse(is.na(anchors), "", anchors)))
  names(txt) <- nms
  missing <- levels[!levels %in% nms[nzchar(txt)]]
  if (length(missing)) {
    rubric_refuse(sprintf(paste("Give an anchor for every level, or none. %s %s no",
                                "description."),
                          paste0("\"", missing, "\"", collapse = ", "),
                          if (length(missing) == 1L) "has" else "have"))
  }
  stats::setNames(unname(txt[levels]), levels)
}

#' Examples as a data frame of four character columns.
#' @noRd
rubric_examples <- function(examples, levels) {
  empty <- data.frame(input = character(0), output = character(0), grade = character(0),
                      why = character(0), stringsAsFactors = FALSE)
  if (is.null(examples)) return(empty)
  if (!is.data.frame(examples)) {
    rubric_refuse("`examples` must be a data frame with a `grade` column, or NULL.")
  }
  odd <- setdiff(names(examples), .hr_rubric_example_fields)
  if ("criteria" %in% odd) rubric_refuse_criteria()
  if (length(odd)) {
    rubric_refuse(sprintf("`examples` has columns a rubric does not define: %s.",
                          paste0("`", odd, "`", collapse = ", ")))
  }
  if (!"grade" %in% names(examples)) rubric_refuse("`examples` needs a `grade` column.")
  if (!nrow(examples)) return(empty)
  col <- function(nm) {
    v <- examples[[nm]]
    if (is.null(v)) return(rep("", nrow(examples)))
    if (is.factor(v)) v <- as.character(v)
    if (!is.atomic(v) || !(is.character(v) || is.numeric(v) || all(is.na(v)))) {
      rubric_refuse(sprintf("The `%s` column of `examples` must hold text.", nm))
    }
    # Each number on its own, in full: format() of the column rounds to 7
    # digits and pads every value to the same decimals.
    v <- if (is.numeric(v)) label_text(v) else as.character(v)
    ifelse(is.na(v), "", rubric_trim(ifelse(is.na(v), "", v)))
  }
  out <- data.frame(input = col("input"), output = col("output"), grade = col("grade"),
                    why = col("why"), stringsAsFactors = FALSE)
  bad <- which(!out$grade %in% levels)
  if (length(bad)) {
    rubric_refuse(sprintf("Example %d has the grade \"%s\", which is not a level.", bad[1],
                          out$grade[bad[1]]))
  }
  rownames(out) <- NULL
  out
}

#' Validation records carried for sharing, as `hr_judge_validation` objects.
#' A JSON object from a file is read with hr_judge_validation_read(), so its
#' `record_sha256` is checked and it gets `origin = "file"`; a record already
#' in R must be unchanged since it was made or read. They are not part of
#' `rubric_sha256`.
#' @noRd
rubric_validations <- function(v) {
  if (is.null(v)) return(list())
  if (!is.list(v) || !is.null(names(v))) {
    rubric_refuse("`validations` must be an array of validation records.")
  }
  ok <- vapply(v, function(el) is.list(el) && !is.null(names(el)), logical(1))
  if (!all(ok)) rubric_refuse("Each entry of `validations` must be a JSON object.")
  lapply(seq_along(v), function(i) {
    el <- v[[i]]
    if (inherits(el, "hr_judge_validation")) {
      validation_check_intact(el, sprintf("validations[[%d]]", i))
      return(el)
    }
    tryCatch(hr_judge_validation_read(el), hr_file_error = function(e) {
      e$message <- sprintf("Validation record %d of the rubric: %s", i, conditionMessage(e))
      e$call <- NULL
      stop(e)
    })
  })
}

#' Refuse a carried record made for a judge configuration built from another
#' rubric, or from a string rubric.
#' @noRd
rubric_validations_match <- function(v, rubric_sha256) {
  for (i in seq_along(v)) {
    rs <- v[[i]]$config[["rubric_sha256", exact = TRUE]]
    if (!is.character(rs) || !identical(rs, rubric_sha256)) {
      rubric_refuse(sprintf(paste("Validation record %d is for a judge configuration built",
                                  "from %s, not from this rubric (rubric_sha256 %s). A rubric",
                                  "carries only records made with it."), i,
                            if (is.character(rs)) paste("rubric_sha256", substr(rs, 1, 12))
                            else "a string rubric",
                            substr(rubric_sha256, 1, 12)),
                    class = "hr_rubric_mismatch")
    }
  }
  invisible(v)
}

#' A validation record as the envelope its own file holds, for the rubric
#' file's `validations` array.
#' @noRd
validation_envelope <- function(rec) {
  envelope_make(.hr_validation_format, .hr_validation_version, validation_body(rec),
                sha256_field = "record_sha256")
}

#' Attach a judge validation record to a rubric
#'
#' Returns the rubric with a validation record added to `validations`, so
#' that [hr_rubric_save()] writes the record into the rubric file beside the
#' rubric it was made with. A rubric can carry several records, one per
#' judge configuration (a model, say). A record never makes the rubric
#' itself "validated": [hr_judge_valid()] decides, for one configuration, at
#' the time you use it.
#'
#' The record must be for a configuration built from this rubric with
#' [hr_judge_config()]: one whose `rubric_sha256` is the rubric's. Another is
#' refused with an error of class `hr_rubric_mismatch`. A record already
#' attached, with the same `record_sha256`, is not added twice.
#' `rubric_sha256` covers the rubric block only, so attaching a record leaves
#' it, and the hash of a judge configuration built from the rubric,
#' unchanged.
#'
#' In the file, `validations` is an array of records, each the object a
#' `"harnessr-judge-validation"` file holds (see
#' [hr_judge_validation_save()]). [hr_rubric_read()] reads each one with
#' [hr_judge_validation_read()], so each comes back with `origin = "file"`
#' and its `record_sha256` checked, and [hr_scorer_judge()] treats it as a
#' record read from a file.
#'
#' @param rubric An [hr_rubric()].
#' @param validation An `hr_judge_validation`, from [hr_judge_validate()],
#'   [hr_judge_revalidate()] or [hr_judge_validation_read()].
#' @return The `hr_rubric`, with `validation` appended to `validations`.
#' @section Errors:
#' A rubric changed after it was built is refused with
#' `hr_rubric_hash_mismatch`, a record changed after it was made or read
#' with `hr_judge_validation_hash_mismatch`, and a record for another rubric
#' with `hr_rubric_mismatch` (and `hr_bad_rubric`).
#' @seealso [hr_rubric_save()], [hr_judge_validation_save()],
#'   `vignette("judges")`, section "Sharing a validation record"
#' @family judges
#' @export
#' @examples
#' r <- hr_rubric("Does the response give the reference's answer?",
#'                anchors = c(pass = "States the same figure as the reference.",
#'                            fail = "States another figure, or none."))
#' cfg <- hr_judge_config("mock-model", r, mode = "grade")
#' set.seed(3)
#' human <- rep(c("pass", "fail"), c(60, 60))
#' judge <- ifelse(runif(120) < 0.9, human, ifelse(human == "pass", "fail", "pass"))
#' v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200)
#' shared <- hr_rubric_attach(r, v)
#' identical(shared$rubric_sha256, r$rubric_sha256)
#' path <- tempfile(fileext = ".json")
#' hr_rubric_save(shared, path)
#' back <- hr_rubric_read(path)
#' back$validations[[1]]
#' hr_judge_valid(back$validations[[1]], cfg)
#' unlink(path)
hr_rubric_attach <- function(rubric, validation) {
  rubric <- check_rubric(rubric)
  if (!inherits(validation, "hr_judge_validation")) {
    gr_abort("`validation` must be a record from hr_judge_validate() or hr_judge_validation_read().",
             class = "gr_bad_setting")
  }
  validation_check_intact(validation)
  rubric_validations_match(list(validation), rubric$rubric_sha256)
  sha <- validation_record_sha256(validation)
  have <- vapply(rubric$validations, validation_record_sha256, character(1))
  if (!sha %in% have) rubric$validations <- c(rubric$validations, list(validation))
  rubric
}

#' One optional descriptive string, trimmed; `NULL` when absent.
#' @noRd
rubric_note <- function(x, what, number = FALSE) {
  if (is.null(x)) return(NULL)
  if (number && is.numeric(x) && length(x) == 1L && !is.na(x) && is.finite(x) && x == round(x)) {
    x <- format(x, scientific = FALSE, trim = TRUE)
  }
  if (!is.character(x) || length(x) != 1L || is.na(x)) {
    rubric_refuse(sprintf("`%s` must be one string, or NULL.", what))
  }
  rubric_trim(x)
}

#' @rdname hr_rubric
#' @export
print.hr_rubric <- function(x, ...) {
  show <- function(s, indent = "") rubric_show(s, indent)
  label <- paste(c(x$id, if (!is.null(x$version)) paste("version", x$version)), collapse = " ")
  cat(sprintf("<hr_rubric %s>%s %s scale, reference required\n", substr(x$rubric_sha256, 1, 12),
              if (nzchar(label)) paste0(" ", show(label), ",") else "", show(x$scale)))
  cat(sprintf("  criterion: %s\n", show(x$criterion, "    ")))
  cat(sprintf("  levels: %s (pass: %s)\n", paste(show(x$levels), collapse = ", "),
              paste(show(x$pass_levels), collapse = ", ")))
  if (length(x$anchors)) {
    cat("  anchors:\n")
    for (lv in names(x$anchors)) {
      cat(sprintf("    %s: %s\n", show(lv), show(x$anchors[[lv]], "      ")))
    }
  }
  n_ex <- nrow(x$examples)
  cat(sprintf("  examples: %d\n", n_ex))
  for (i in seq_len(n_ex)) {
    cat(sprintf("    %d. grade: %s\n", i, show(x$examples$grade[i])))
    for (f in c("input", "output", "why")) {
      v <- x$examples[[f]][i]
      if (nzchar(v)) cat(sprintf("       %s: %s\n", f, show(v, "         ")))
    }
  }
  if (!is.null(x$author)) cat(sprintf("  author: %s\n", show(x$author, "    ")))
  if (!is.null(x$notes)) cat(sprintf("  notes: %s\n", show(x$notes, "    ")))
  n_val <- length(x$validations)
  cat(sprintf("  validations: %d carried, each for one judge configuration\n", n_val))
  invisible(x)
}

#' Text from a rubric made safe to print: control characters other than tab
#' and line end, and the characters of rubric_hidden() are written as visible
#' `\uXXXX`, or `\UXXXXXXXX` above U+FFFF, so a terminal cannot hide or
#' overwrite part of the text. Each line after the first starts with `indent`.
#' @noRd
rubric_show <- function(s, indent = "") {
  vapply(s, function(one) {
    cp <- utf8ToInt(enc2utf8(one))
    if (anyNA(cp)) return(encodeString(one))
    hide <- (cp < 32L & !cp %in% c(9L, 10L)) | (cp >= 127L & cp <= 159L) | rubric_hidden(cp)
    ch <- intToUtf8(cp, multiple = TRUE)
    ch[hide] <- ifelse(cp[hide] > 0xFFFFL, sprintf("\\U%08x", cp[hide]),
                       sprintf("\\u%04x", cp[hide]))
    gsub("\n", paste0("\n", indent), paste(ch, collapse = ""), fixed = TRUE)
  }, character(1), USE.NAMES = FALSE)
}

#' Which code points a terminal may show nothing for, or that reorder text or
#' end a line. The first three lines are Unicode's Default_Ignorable_Code_Point,
#' whole and with its unassigned code points, so the list is not one of the
#' cases met so far; it holds the bidi controls. The last adds the line and
#' paragraph separators and the format controls outside that property that have
#' no shape of their own.
#' @noRd
rubric_hidden <- function(cp) {
  cp %in% c(0xADL, 0x34FL, 0x61CL, 0x115FL, 0x1160L, 0x17B4L, 0x17B5L, 0x180BL:0x180FL, 0x200BL:0x200FL,
            0x202AL:0x202EL, 0x2060L:0x206FL, 0x3164L, 0xFE00L:0xFE0FL, 0xFEFFL, 0xFFA0L, 0xFFF0L:0xFFF8L,
            0x1BCA0L:0x1BCA3L, 0x1D173L:0x1D17AL, 0xE0000L:0xE0FFFL,
            0x2028L, 0x2029L, 0xFFF9L:0xFFFBL, 0x13430L:0x1343FL)
}

#' The text a judge reads for a rubric: the criterion, then the anchors in
#' level order, then the examples. hr_judge_config() keys the judge by this
#' text, so any change to it here voids every validation record made with a
#' rubric. ?hr_judge_config shows the layout; keep the two in step.
#' @noRd
rubric_render <- function(x) {
  parts <- x$criterion
  if (length(x$anchors)) {
    head <- if (identical(x$scale, "ordinal")) "Grades, best first:" else "Grades:"
    parts <- c(parts, paste(c(head, sprintf("- %s: %s", names(x$anchors), unname(x$anchors))),
                            collapse = "\n"))
  }
  ex <- x$examples
  for (i in seq_len(nrow(ex))) {
    lines <- sprintf("Example %d:", i)
    if (nzchar(ex$input[i])) lines <- c(lines, sprintf("Input: %s", ex$input[i]))
    if (nzchar(ex$output[i])) lines <- c(lines, sprintf("Output: %s", ex$output[i]))
    lines <- c(lines, sprintf("Grade: %s", ex$grade[i]))
    if (nzchar(ex$why[i])) lines <- c(lines, sprintf("Why: %s", ex$why[i]))
    parts <- c(parts, paste(lines, collapse = "\n"))
  }
  mark_utf8(paste(parts, collapse = "\n\n"))
}

#' @rdname hr_rubric
#' @export
as_json.hr_rubric <- function(x, pretty = TRUE, ...) {
  x <- check_rubric(x, "x")
  env <- envelope_make(.hr_rubric_format, .hr_rubric_schema_version, rubric_body(x),
                       sha256_field = "rubric_sha256", sha256_of = function(obj) obj[["rubric"]])
  txt <- canonical_json(env)
  if (isTRUE(pretty)) {
    # prettify() spreads an empty array or object over lines; a raw line end
    # cannot occur inside a JSON string, so this touches no text.
    txt <- as.character(jsonlite::prettify(txt, indent = 2))
    txt <- mark_utf8(gsub("\\{\n\\s*\\}", "{}", gsub("\\[\n\\s*\\]", "[]", txt)))
  }
  structure(txt, class = "json")
}

#' Save a rubric as a file, and read one back
#'
#' `hr_rubric_save()` writes an [hr_rubric()] as a `"harnessr-rubric"` file:
#' one JSON object in canonical form (keys sorted, no spaces outside strings)
#' with a final newline, UTF-8 without a byte order mark. The file is written
#' under a temporary name and then renamed, so a reader never sees half a
#' file. Saving a rubric read from a file this version of harnessr wrote
#' gives the same bytes again. A file from another version comes back with
#' this version in `harnessr`, and a numeric `version` comes back as a
#' string, so compare `rubric_sha256` across versions.
#'
#' `hr_rubric_read()` reads such a file, or the same JSON as text. It parses
#' the JSON as plain data and nothing else: it runs no code, follows no path
#' written in the file and fetches nothing. It rebuilds the rubric with the
#' rules of [hr_rubric()], computes `rubric_sha256` again and compares it
#' with the stored one.
#'
#' The file holds `format`, `hr_schema_version` (1), `harnessr` (the version
#' that wrote it), the optional `id`, `version`, `author`, `created_utc` and
#' `notes`, the `rubric` block, `rubric_sha256` and `validations`, an array of
#' judge validation records carried for sharing (see [hr_rubric_attach()]).
#' Each record is the object a `"harnessr-judge-validation"` file holds, and
#' the reader reads it with [hr_judge_validation_read()]: its
#' `record_sha256` is checked and it comes back with `origin = "file"`.
#' `rubric_sha256` does not cover them. Fields of your own go under a top-level `extra`
#' object, which is kept as read. `vignette("judges")`, section "Rubrics",
#' shows a file and a test vector.
#'
#' @param rubric An `hr_rubric`.
#' @param path The file to write.
#' @param x A path to a rubric file, or its JSON as one string.
#' @return `hr_rubric_save()` returns `path`, invisibly. `hr_rubric_read()`
#'   returns an `hr_rubric`.
#' @section Errors:
#' `hr_rubric_read()` refuses, each with an error class:
#'
#' - a file over 5 MB, an R serialisation, a URL, text that is not UTF-8
#'   JSON, another format's file, or an `hr_schema_version` newer than 1,
#'   with the classes `vignette("sharing")` lists under "Files harnessr writes";
#' - a field outside `extra` that the format does not define, at the top
#'   level, in the rubric block or in an example, with `hr_bad_rubric` (and
#'   `hr_file_unknown_field`); a field named `criteria` is reserved and
#'   refused;
#' - a rubric that breaks a rule of [hr_rubric()], with `hr_bad_rubric`;
#' - a stored `rubric_sha256` that is missing or not 64 lowercase hex
#'   digits, with `hr_file_invalid`;
#' - `extra` or `validations` holding a value canonical JSON cannot write,
#'   such as an infinite number or a blank key, with `hr_file_invalid`;
#' - a stored `rubric_sha256` that differs from the one computed again, with
#'   `hr_rubric_hash_mismatch` (and `hr_file_corrupt`). To change a rubric,
#'   read it, build it again with [hr_rubric()] and save that;
#' - a validation record that [hr_judge_validation_read()] refuses, with its
#'   class, such as `hr_judge_validation_hash_mismatch`, and a record made
#'   for a judge configuration built from another rubric, with
#'   `hr_rubric_mismatch` (and `hr_bad_rubric`).
#'
#' `hr_rubric_save()` refuses a rubric changed after it was built, with
#' `hr_rubric_hash_mismatch`.
#' @seealso [hr_rubric()], [hr_rubric_attach()],
#'   `vignette("judges")`, section "Rubrics"
#' @family judges
#' @export
#' @examples
#' r <- hr_rubric("Does the response give the reference's answer?",
#'                anchors = c(pass = "States the same figure as the reference.",
#'                            fail = "States another figure, or none."),
#'                id = "faithful-answer", author = "A. Person")
#' path <- tempfile(fileext = ".json")
#' hr_rubric_save(r, path)
#' back <- hr_rubric_read(path)
#' identical(back$rubric_sha256, r$rubric_sha256)
#'
#' # The same JSON as text reads alike.
#' txt <- paste(readLines(path, encoding = "UTF-8"), collapse = "\n")
#' identical(hr_rubric_read(txt)$rubric_sha256, r$rubric_sha256)
#' unlink(path)
hr_rubric_save <- function(rubric, path) {
  rubric <- check_rubric(rubric)
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    gr_abort("`path` must be one file path.", class = "gr_bad_setting")
  }
  envelope_write(path, .hr_rubric_format, .hr_rubric_schema_version, rubric_body(rubric),
                 sha256_field = "rubric_sha256", sha256_of = function(obj) obj[["rubric"]])
}

#' @rdname hr_rubric_save
#' @export
hr_rubric_read <- function(x) {
  obj <- tryCatch(
    envelope_read(x, .hr_rubric_format, .hr_rubric_schema_version,
                  known = .hr_rubric_file_fields),
    hr_file_unknown_field = function(e) {
      if ("criteria" %in% e$fields) rubric_refuse_criteria()
      rubric_refuse(conditionMessage(e), class = c("hr_file_unknown_field", "hr_file_error"),
                    fields = e$fields)
    })
  stored <- obj[["rubric_sha256"]]
  if (!is.character(stored) || length(stored) != 1L || !grepl("^[0-9a-f]{64}$", stored)) {
    file_refuse("`rubric_sha256` must be 64 lowercase hex digits.", "hr_file_invalid")
  }
  block <- obj[["rubric"]]
  if (!is.list(block) || is.null(names(block))) {
    rubric_refuse("The file's `rubric` must be a JSON object.")
  }
  rubric_known(names(block), .hr_rubric_block_fields, "The rubric block")
  need <- setdiff(c("criterion", "reference", "scale", "levels", "pass_levels"), names(block))
  if (length(need)) {
    rubric_refuse(sprintf("The rubric block lacks %s.", paste0("`", need, "`", collapse = ", ")))
  }
  # `validations` is checked for a canonical form before its records are
  # read, so a value such as 1e400 is refused as the rest of the file is.
  tryCatch(canonical_json(obj$validations), hr_canonical_unsupported = function(e) {
    file_refuse(sprintf("The file's `validations` cannot be written again. %s",
                        conditionMessage(e)),
                "hr_file_invalid")
  })
  r <- rubric_build(criterion = rubric_scalar(block$criterion, "criterion"),
                    levels = rubric_array(block$levels, "levels"),
                    anchors = rubric_anchor_object(block$anchors),
                    scale = rubric_scalar(block$scale, "scale"),
                    pass_levels = rubric_array(block$pass_levels, "pass_levels"),
                    examples = rubric_example_array(block$examples),
                    id = rubric_scalar(obj$id, "id", optional = TRUE),
                    version = rubric_scalar(obj$version, "version", optional = TRUE),
                    author = rubric_scalar(obj$author, "author", optional = TRUE),
                    notes = rubric_scalar(obj$notes, "notes", optional = TRUE),
                    created_utc = rubric_scalar(obj$created_utc, "created_utc", optional = TRUE),
                    validations = obj$validations %||% list(),
                    extra = obj$extra,
                    reference = rubric_scalar(block$reference, "reference"))
  # `extra` is written back as read, so it must have a canonical form: no
  # infinite number and no blank key.
  for (f in "extra") {
    tryCatch(canonical_json(r[[f]]), hr_canonical_unsupported = function(e) {
      file_refuse(sprintf("The file's `%s` cannot be written again. %s", f, conditionMessage(e)),
                  "hr_file_invalid")
    })
  }
  if (!identical(r$rubric_sha256, stored)) {
    file_refuse(paste("The file's rubric does not match its `rubric_sha256`: it was changed",
                      "or damaged, or written by a program that hashes it another way.",
                      "To change a rubric, read it, build it again with hr_rubric() and save",
                      "that."),
                c("hr_rubric_hash_mismatch", "hr_file_corrupt"),
                stored = stored, computed = r$rubric_sha256)
  }
  r
}

#' Refuse field names a part of the file does not define.
#' @noRd
rubric_known <- function(nms, known, where) {
  if ("criteria" %in% nms) rubric_refuse_criteria()
  odd <- setdiff(nms, known)
  if (length(odd)) {
    rubric_refuse(sprintf("%s has fields the format does not define: %s. Put your own fields under the top-level `extra`.",
                          where, paste0("`", odd, "`", collapse = ", ")),
                  class = c("hr_file_unknown_field", "hr_file_error"), fields = odd)
  }
}

#' One JSON string from the file; `NULL` for an absent or null optional field.
#' @noRd
rubric_scalar <- function(v, what, optional = FALSE) {
  if (is.null(v) && optional) return(NULL)
  if (what == "version" && is.numeric(v) && length(v) == 1L) return(v)
  if (!is.character(v) || length(v) != 1L) {
    rubric_refuse(sprintf("`%s` must be one string.", what))
  }
  v
}

#' A JSON array of strings from the file.
#' @noRd
rubric_array <- function(v, what) {
  if (!is.list(v) || !is.null(names(v)) ||
      !all(vapply(v, function(el) is.character(el) && length(el) == 1L, logical(1)))) {
    rubric_refuse(sprintf("`%s` must be an array of strings.", what))
  }
  vapply(v, identity, character(1))
}

#' The anchors object from the file.
#' @noRd
rubric_anchor_object <- function(v) {
  if (is.null(v)) return(NULL)
  if (!is.list(v) || (length(v) && is.null(names(v)))) {
    rubric_refuse("`anchors` must be a JSON object of strings, keyed by level.")
  }
  if (!length(v)) return(NULL)
  ok <- vapply(v, function(el) is.character(el) && length(el) == 1L, logical(1))
  if (!all(ok)) rubric_refuse("Each anchor must be one string.")
  vapply(v, identity, character(1))
}

#' The examples array from the file, as a data frame.
#' @noRd
rubric_example_array <- function(v) {
  if (is.null(v)) return(NULL)
  if (!is.list(v) || !is.null(names(v))) rubric_refuse("`examples` must be an array of objects.")
  if (!length(v)) return(NULL)
  rows <- lapply(seq_along(v), function(i) {
    el <- v[[i]]
    if (!is.list(el) || (length(el) && is.null(names(el)))) {
      rubric_refuse(sprintf("Example %d must be a JSON object.", i))
    }
    rubric_known(names(el), .hr_rubric_example_fields, sprintf("Example %d", i))
    vals <- vapply(.hr_rubric_example_fields, function(f) {
      x <- el[[f]]
      if (is.null(x)) return(NA_character_)
      if (!is.character(x) || length(x) != 1L) {
        rubric_refuse(sprintf("The `%s` of example %d must be one string.", f, i))
      }
      x
    }, character(1))
    vals
  })
  m <- do.call(rbind, rows)
  as.data.frame(m, stringsAsFactors = FALSE)
}
