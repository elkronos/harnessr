# Extracted from test-core-schema.R:150

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "harnessr", path = "..")
attach(test_env, warn.conflicts = FALSE)

# prequel ----------------------------------------------------------------------
covered_by <- function(label, stems) {
  any(label == stems | startsWith(label, paste0(stems, ".")))
}
request_labels <- function(trace) {
  st <- Filter(function(s) !identical(s$kind, "local") && !identical(s$kind, "embedding") &&
                 !is.null(s$tokens), trace$steps)
  unique(vapply(st, function(s) as.character(s$label), character(1)))
}

# test -------------------------------------------------------------------------
r <- gr_readers()
expect_identical(r$calls[r$name == "map_reduce"], "map.answer, reduce")
