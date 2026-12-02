# core-store-kinds.R: the kinds of object a run store holds, and the side
# of the store each belongs on.
#
# A run store keeps two sides apart: "runs" (traces and benchmarks) and
# "heldout" (what grades them: human scores, references, judge records). A
# run that can read the held-out side can fit itself to its own grader, so
# a store that holds runs refuses held-out kinds, and the other way round.
# Each kind names its class, its side and how its portable text is written
# and read back; a store object wraps that text unchanged, so the object's
# own `record_sha256` survives a round trip through the store.
#
# The store itself comes later. Its writer calls store_object_write() and
# its reader store_object_read(), and a batch that adds a kind adds it here.

#' The sides of a store.
#' @noRd
.hr_store_sides <- c("runs", "heldout")

#' The kinds a store knows, by name: `class`, `side`, `format` (the portable
#' format name), `write(x)` (the canonical JSON text) and `read(text)`.
#' @noRd
store_kinds <- function() {
  canonical_text <- function(x) unclass(as_json(x, pretty = FALSE))
  list(
    judge_registration = list(class = "hr_judge_registration", side = "heldout",
                              format = .hr_registration_format, write = canonical_text,
                              read = hr_judge_registration_read),
    judge_admission = list(class = "hr_judge_admission", side = "heldout",
                           format = .hr_admission_format, write = canonical_text,
                           read = admission_read))
}

#' The kind of an object, by its class.
#' @noRd
store_kind_of <- function(x) {
  kinds <- store_kinds()
  hit <- names(kinds)[vapply(kinds, function(k) inherits(x, k$class), logical(1))]
  if (!length(hit)) {
    gr_abort(sprintf("A store holds no object of class %s.",
                     paste0("`", class(x)[1], "`")), class = "hr_store_unknown_kind")
  }
  hit[[1]]
}

#' Stop unless a store that holds `holds` may keep objects of `kind`.
#' @noRd
store_check_side <- function(kind, holds) {
  if (!is.character(holds) || length(holds) != 1L || !holds %in% .hr_store_sides) {
    gr_abort("A store holds \"runs\" or \"heldout\".", class = "gr_bad_setting")
  }
  k <- store_kinds()[[kind]]
  if (is.null(k)) {
    gr_abort(sprintf("A store holds no objects of kind `%s`.", kind),
             class = "hr_store_unknown_kind")
  }
  if (!identical(k$side, holds)) {
    gr_abort(sprintf(paste("A %s belongs on the %s side, and this store holds %s. Keep",
                           "what grades the runs in a store of its own, so a run cannot",
                           "read it."), kind, k$side, holds),
             class = "hr_store_wrong_side", kind = kind, side = k$side, holds = holds)
  }
  invisible(k)
}

#' An object as a store keeps it: its kind and its portable text, after the
#' side check.
#' @noRd
store_object_write <- function(x, holds) {
  kind <- store_kind_of(x)
  k <- store_check_side(kind, holds)
  list(kind = kind, text = k$write(x))
}

#' An object back from the text a store kept, after the side check. The
#' kind's reader checks the text's own SHA-256.
#' @noRd
store_object_read <- function(text, kind, holds) {
  k <- store_check_side(kind, holds)
  k$read(text)
}
