# core-decider.R: who made a decision.
#
# A signature, a resolved record or an approval used to hold a name, which
# may be a person's, a script's or a model's. hr_decider() says which, so a
# report never credits a person with what a rule or a model decided.

#' The kinds of decider.
#' @noRd
.hr_decider_kinds <- c("person", "rule", "model")

#' Say who made a decision
#'
#' Several functions record who decided something: [hr_signoff()],
#' [hr_register_profile()], [gr_resolve()] and [gr_outline_pick()]. Each takes
#' a name in `by`, which is read as a person's. When a rule or a model
#' decided, give `by = hr_decider(id, "rule")` or `hr_decider(id, "model")`
#' instead: the record, its hash and the reports then say so.
#'
#' It records what you say. It cannot check that a person was there.
#'
#' @param id The person's name, the rule's id or the model's id. An
#'   `hr_decider` is returned as it is.
#' @param kind `"person"` (the default), `"rule"` or `"model"`.
#' @param reason Why, in a sentence, or `NA`.
#' @return An object of class `hr_decider`: a list with `decided_by` (the
#'   kind), `id` and `reason`.
#' @seealso [hr_signoff()], [gr_resolve()],
#'   `vignette("automate")`, section "Who can decide"
#' @family harness
#' @export
#' @examples
#' hr_decider("A. Reviewer")
#' hr_decider("two-draws-agree", "rule", reason = "Both draws said include.")
hr_decider <- function(id, kind = c("person", "rule", "model"), reason = NA_character_) {
  if (inherits(id, "hr_decider")) return(id)
  if (!is_nonblank(id)) {
    gr_abort("`id` must name who decided: one non-blank string.", class = "gr_bad_setting")
  }
  kind <- tryCatch(match.arg(kind), error = function(e) {
    gr_abort("`kind` must be \"person\", \"rule\" or \"model\".", class = "gr_bad_setting")
  })
  structure(list(decided_by = kind, id = as_chr1(id), reason = as_chr1(reason, NA_character_)),
            class = "hr_decider")
}

#' @export
format.hr_decider <- function(x, ...) {
  if (identical(x$decided_by, "person")) x$id else sprintf("the %s %s", x$decided_by, x$id)
}

#' @export
print.hr_decider <- function(x, ...) {
  cat(sprintf("<hr_decider> %s: %s\n", x$decided_by, x$id))
  if (!is.na(x$reason)) cat(sprintf("  %s\n", x$reason))
  invisible(x)
}
