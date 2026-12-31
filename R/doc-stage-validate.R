# doc-stage-validate.R: deterministic checks on the objects one stage hands
# to the next.
#
# Each stage of a review reads the object the stage before it made: chunks to
# a reader, an answer back, a screening to extraction, an extraction to
# claims and synthesis, claims to synthesis, gaps and the outline. An object
# built by hand, edited, or saved by another version reached the next stage
# unchecked, and a missing or mistyped field failed deep inside it with an
# error that named nothing the user had written. These checks run where one
# stage takes the object of another and stop at the first malformed field,
# naming it. They check shape and the links between tables (every study a
# claim cites is one of its studies), not content, and they make no model
# call. An object saved by an earlier version is brought up to date with
# gr_upgrade_stage() first, so a saved object keeps loading.

#' Check a stage object before the next stage reads it
#'
#' Each stage of a review hands an object to the next: [gr_segment()] gives
#' chunks to a reader, a reader gives back an answer, [gr_screen()] gives a
#' screening to [gr_extract()], which gives an extraction to [gr_claims()]
#' and [gr_synthesise()]. These functions check that object's shape where it
#' is handed on, and stop at the first malformed field with an error of
#' class `gr_invalid_stage` that names it (the condition carries `stage` and
#' `field`). The stages call them on what they are given; call one yourself
#' on an object you built, edited or loaded from a file before you hand it
#' on. A screening, extraction, claims or synthesis object saved by an
#' earlier version of harnessr is first given the fields added since, as the
#' stages do, so a saved object passes; an answer or chunks object has no
#' such fields and is checked as it is.
#'
#' What each checks:
#' \describe{
#'   \item{answer}{`answer` is one string, `partial` one `TRUE` or `FALSE`,
#'     `chunks_used` `NULL` or whole numbers with no `NA`, and `evidence`
#'     `NULL` or a data frame with a `chunk_id` column.}
#'   \item{chunks}{`chunks` is a data frame with `chunk_id` (whole, unique,
#'     no `NA`) and `text` (character) columns.}
#'   \item{screening}{`table` is a data frame with `document` and `decision`,
#'     each decision `"include"`, `"exclude"`, `"unclear"` or `NA`.}
#'   \item{extraction}{`table` is a data frame with a `document` column;
#'     `evidence`, when present, a data frame with `document`, `field`,
#'     `chunk_id` and `quote`; `fields`, when present, a named list.}
#'   \item{claims}{`claims` is a data frame with `claim_id` (whole, unique,
#'     no `NA`), `claim` and `kind`; `studies` a data frame with a unique
#'     `study` number; `support` a data frame of `claim_id`, `study` and `role`
#'     (`"supports"` or `"contradicts"`) whose claims and studies are in
#'     `claims` and `studies`. The columns `n_support` and `n_contradict` are
#'     counted from `support` when `claims` lacks them, and `moderator` and
#'     `scope` are then `NA`.}
#'   \item{synthesis}{`text` is one string; `studies`, when present, a data
#'     frame with a unique `study` number; every study in `citations` one of
#'     them; `claims`, when present, a valid claims object.}
#' }
#'
#' @param x The object to check.
#' @return `x`, invisibly: for a screening, extraction, claims or
#'   synthesis object, after the fields it lacks are filled.
#' @seealso `vignette("review")`, section "What each stage checks, and one trace for all"
#' @family corpus functions
#' @export
#' @examples
#' claims <- structure(list(
#'   claims = data.frame(claim_id = 1L, claim = "Revenue grew.", kind = "finding"),
#'   support = data.frame(claim_id = 1L, study = 3L, role = "supports"),
#'   studies = data.frame(study = 1:2, document = c("a.txt", "b.txt"))),
#'   class = "gr_claims")
#' # Study 3 is cited but is not one of the studies:
#' tryCatch(gr_validate_claims(claims), gr_invalid_stage = function(e) e$field)
gr_validate_stage <- function(x) {
  if (inherits(x, "gr_answer")) return(gr_validate_answer(x))
  if (inherits(x, "gr_chunks")) return(gr_validate_chunks(x))
  if (inherits(x, "gr_screening")) return(gr_validate_screening(x))
  if (inherits(x, "gr_extraction")) return(gr_validate_extraction(x))
  if (inherits(x, "gr_claims")) return(gr_validate_claims(x))
  if (inherits(x, "gr_synthesis")) return(gr_validate_synthesis(x))
  gr_abort(sprintf(paste0("`x` is not a stage object (a gr_answer, gr_chunks, gr_screening, ",
                          "gr_extraction, gr_claims or gr_synthesis) but %s."),
                   paste(class(x), collapse = "/")), class = "gr_bad_setting")
}

#' @rdname gr_validate_stage
#' @export
gr_validate_answer <- function(x) {
  v <- stage_checker(x, "gr_answer", "answer")
  v$string("answer")
  v$flag("partial")
  v$whole("chunks_used", allow_null = TRUE)
  v$frame("evidence", cols = "chunk_id", allow_null = TRUE)
  invisible(x)
}

#' @rdname gr_validate_stage
#' @export
gr_validate_chunks <- function(x) {
  v <- stage_checker(x, "gr_chunks", "chunks")
  v$frame("chunks", cols = c("chunk_id", "text"))
  v$whole_col("chunks", "chunk_id", unique = TRUE, allow_na = FALSE)
  v$char_col("chunks", "text")
  invisible(x)
}

#' @rdname gr_validate_stage
#' @export
gr_validate_screening <- function(x) {
  x <- gr_upgrade_stage(x)
  v <- stage_checker(x, "gr_screening", "screening")
  v$frame("table", cols = c("document", "decision"))
  v$values_col("table", "decision", c("include", "exclude", "unclear"))
  invisible(x)
}

#' @rdname gr_validate_stage
#' @export
gr_validate_extraction <- function(x) {
  x <- gr_upgrade_stage(x)
  v <- stage_checker(x, "gr_extraction", "extraction")
  v$frame("table", cols = "document")
  v$frame("evidence", cols = c("document", "field", "chunk_id", "quote"), allow_null = TRUE)
  if (!is.null(x[["evidence", exact = TRUE]])) v$whole_col("evidence", "chunk_id")
  f <- x[["fields", exact = TRUE]]
  if (!is.null(f) && (!is.list(f) || (length(f) && (is.null(names(f)) ||
                                                     any(!nzchar(names(f))))))) {
    stage_fail("extraction", "fields", "must be a named list of the schema's fields")
  }
  invisible(x)
}

#' @rdname gr_validate_stage
#' @export
gr_validate_claims <- function(x) {
  x <- gr_upgrade_stage(x)
  v <- stage_checker(x, "gr_claims", "claims")
  v$frame("claims", cols = c("claim_id", "claim", "kind"))
  v$whole_col("claims", "claim_id", unique = TRUE, allow_na = FALSE)
  v$frame("studies", cols = "study")
  v$whole_col("studies", "study", unique = TRUE, allow_na = FALSE)
  v$frame("support", cols = c("claim_id", "study", "role"))
  v$values_col("support", "role", c("supports", "contradicts"), allow_na = FALSE)
  v$links("support", "claim_id", "claims", "claim_id", allow_na = FALSE)
  v$links("support", "study", "studies", "study", allow_na = FALSE)
  invisible(x)
}

#' @rdname gr_validate_stage
#' @export
gr_validate_synthesis <- function(x) {
  x <- gr_upgrade_stage(x)
  v <- stage_checker(x, "gr_synthesis", "synthesis")
  v$string("text")
  if (!is.null(x[["studies", exact = TRUE]])) {
    v$frame("studies", cols = "study")
    v$whole_col("studies", "study", unique = TRUE, allow_na = FALSE)
    if (is.data.frame(x[["citations", exact = TRUE]])) {
      v$frame("citations", cols = "study")
      v$links("citations", "study", "studies", "study")
    }
  }
  if (!is.null(x[["claims", exact = TRUE]])) {
    tryCatch(gr_validate_claims(x$claims), gr_invalid_stage = function(e) {
      stage_fail("synthesis", paste0("claims$", e$field), e$problem)
    })
  }
  invisible(x)
}

#' A stage object from its fields, checked before it is handed on: the
#' constructor gr_screen(), gr_extract() and gr_synthesise() build their
#' results with, so what they return passes the check the next stage runs.
#' @noRd
new_stage <- function(fields, class) {
  x <- structure(fields, class = class)
  gr_validate_stage(x)
  x
}

#' Stop with the stage and field named. The error carries no call: the
#' function it would name is this internal one, not the one the user called.
#' @noRd
stage_fail <- function(stage, field, problem) {
  stop(structure(
    class = c("gr_invalid_stage", "gr_error", "error", "condition"),
    list(message = sprintf("This %s object is malformed: `%s` %s.", stage, field, problem),
         call = NULL, stage = stage, field = field, problem = problem)))
}

#' The checks the validators share, bound to one object and stage name.
#' @noRd
stage_checker <- function(x, class, stage) {
  if (!inherits(x, class) || !is.list(x)) {
    stop(structure(
      class = c("gr_invalid_stage", "gr_bad_setting", "gr_error", "error", "condition"),
      list(message = sprintf("Expected a %s object, not %s.", class,
                             paste(class(x), collapse = "/")),
           call = NULL, stage = stage, field = NA_character_, problem = "has the wrong class")))
  }
  get <- function(field) x[[field, exact = TRUE]]
  fail <- function(field, problem) stage_fail(stage, field, problem)
  whole <- function(v) is.numeric(v) && all(is.na(v) | v == round(v))
  list(
    string = function(field) {
      v <- get(field)
      if (!is.character(v) || length(v) != 1L || is.na(v)) fail(field, "must be one string")
    },
    flag = function(field) {
      v <- get(field)
      if (!is.logical(v) || length(v) != 1L || is.na(v)) fail(field, "must be TRUE or FALSE")
    },
    whole = function(field, allow_null = FALSE) {
      v <- get(field)
      if (is.null(v) && allow_null) return(invisible(NULL))
      if (!whole(v) || anyNA(v)) fail(field, "must be whole numbers with no NA")
    },
    frame = function(field, cols, allow_null = FALSE) {
      v <- get(field)
      if (is.null(v) && allow_null) return(invisible(NULL))
      if (!is.data.frame(v)) fail(field, "must be a data frame")
      miss <- setdiff(cols, names(v))
      if (length(miss)) {
        fail(paste0(field, "$", miss[1]), "is missing: the table needs it")
      }
    },
    whole_col = function(field, col, unique = FALSE, allow_na = TRUE) {
      v <- get(field)[[col]]
      if (!whole(v)) fail(paste0(field, "$", col), "must hold whole numbers")
      if (!allow_na && anyNA(v)) fail(paste0(field, "$", col), "must not be NA")
      if (unique && anyDuplicated(v[!is.na(v)])) {
        fail(paste0(field, "$", col), sprintf("must not repeat a number (%s repeats)",
                                              format(v[!is.na(v)][anyDuplicated(v[!is.na(v)])])))
      }
    },
    char_col = function(field, col) {
      v <- get(field)[[col]]
      if (!is.character(v)) fail(paste0(field, "$", col), "must be text")
    },
    values_col = function(field, col, allowed, allow_na = TRUE) {
      v <- as.character(get(field)[[col]])
      bad <- v[!(v %in% allowed) & !(allow_na & is.na(v))]
      if (length(bad)) {
        fail(paste0(field, "$", col), sprintf("holds %s; allowed: %s",
                                              encodeString(bad[1], quote = "\""),
                                              paste(allowed, collapse = ", ")))
      }
    },
    links = function(field, col, to, to_col, allow_na = TRUE) {
      v <- get(field)[[col]]
      if (!allow_na && anyNA(v)) fail(paste0(field, "$", col), "must not be NA")
      known <- get(to)[[to_col]]
      bad <- unique(v[!is.na(v) & !(v %in% known)])
      if (length(bad)) {
        fail(paste0(field, "$", col), sprintf("names %s, which is not in `%s$%s`",
                                              format(bad[1]), to, to_col))
      }
    }
  )
}
