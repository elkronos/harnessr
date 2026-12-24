# test-unlink-literal.R: unlink() reads `*`, `?` and `[ ]` in a path as a
# pattern, so clearing "run[1]" deleted from "run1" and left "run[1]" alone.
# A path that is not a temporary file of the package's own is deleted by its
# exact name, with expand = FALSE.

# Every call to unlink() in an expression, nested functions included.
unlink_calls <- function(e) {
  if (!is.call(e) && !is.pairlist(e)) return(list())
  own <- if (is.call(e) && identical(e[[1L]], quote(unlink))) list(e)
  parts <- lapply(as.list(e), function(x) if (missing(x)) list() else unlink_calls(x))
  c(own, unlist(parts, recursive = FALSE))
}
# The names a function gives to tempfile() paths.
tempfile_names <- function(e) {
  if (!is.call(e)) return(character(0))
  own <- if (identical(e[[1L]], quote(`<-`)) && is.name(e[[2L]]) && is.call(e[[3L]]) &&
             identical(e[[3L]][[1L]], quote(tempfile))) as.character(e[[2L]])
  c(own, unlist(lapply(as.list(e), function(x) if (missing(x)) NULL else tempfile_names(x))))
}
# The calls in `f` that could delete another path than the one they name.
unlink_loose <- function(f) {
  temp <- tempfile_names(body(f))
  out <- character(0)
  for (u in unlink_calls(body(f))) {
    if (identical(u$expand, FALSE)) next
    paths <- u[[2L]]
    paths <- if (is.call(paths) && identical(paths[[1L]], quote(c))) as.list(paths)[-1L] else list(paths)
    said <- vapply(paths, function(p) paste(deparse(p), collapse = ""), "")
    out <- c(out, setdiff(said, temp))
  }
  unique(out)
}

test_that("the scan tells a literal delete from one that reads wildcards", {
  expect_identical(unlink_loose(function(d) unlink(file.path(d, "STOP"))), 'file.path(d, "STOP")')
  expect_identical(unlink_loose(function(d) list(go = function() unlink(d, recursive = TRUE))), "d")
  expect_identical(unlink_loose(function(d) unlink(d, expand = FALSE)), character(0))
  expect_identical(unlink_loose(function(d) {
    f <- tempfile()
    unlink(c(f, d))
  }), "d")
})

test_that("no function deletes a path that is not temporary with wildcards on", {
  ns <- asNamespace("harnessr")
  # Temporary all the same: each name holds a process id, a random part or a
  # tempfile() made elsewhere, so no other folder has a file of that name.
  known <- c('ag_deliver_branch: paste0(index, ".lock")', "ag_report: f", "cache_put: tmp",
             'check_verifier: attr(controls, "dir")', "corpus_save: tmp", "envelope_write: tmp",
             "gr_ingest: path", "write_text_atomic: tmp")
  found <- unlist(lapply(ls(ns, all.names = TRUE), function(n) {
    f <- get(n, envir = ns)
    if (!is.function(f) || is.primitive(f)) return(NULL)
    loose <- unlink_loose(f)
    if (length(loose)) paste0(n, ": ", loose)
  }))
  expect_identical(setdiff(found, known), character(0))
})
