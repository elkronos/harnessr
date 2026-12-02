# bench-store.R: time the run store's readers and measure what a store takes
# on disk.
#
# Run from the repository root, after installing the package from this tree:
#
#   Rscript dev/bench-store.R [n]
#
# It measures two things, in a store under tempdir():
#   - hr_store_runs() over n synthetic runs (10,000 by default). The runs are
#     one stored run with its run_id changed, written with their uids, so
#     writing them is quick and reading them is the reader's whole cost.
#   - The size of a store that holds the example corpus: every shipped recipe
#     answering "What was revenue?" on the bundled example document, with the
#     offline replies of the golden fixtures (tests/testthat/helper-golden.R).
#     The same traces written by hr_trace_save() are measured beside it.
# It writes nothing outside tempdir(); it prints the results.

if (!file.exists("DESCRIPTION") || !dir.exists("R")) {
  stop("Run this from the repository root: Rscript dev/bench-store.R", call. = FALSE)
}
args <- commandArgs(trailingOnly = TRUE)
n <- if (length(args)) as.integer(args[[1]]) else 10000L
stopifnot(!is.na(n), n >= 1L)

suppressPackageStartupMessages(library(harnessr))
ns <- asNamespace("harnessr")
hr_options(verbose = FALSE, embedder = "lexical")

dir_size <- function(path) {
  files <- list.files(path, recursive = TRUE, full.names = TRUE)
  sum(file.size(files))
}

# ---- hr_store_runs() over n runs ---------------------------------------------

s <- hr_store(tempfile("bench-store-"))
cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
tr <- hr_trace()
invisible(hr_call(cl, "What was revenue?", trace = tr))
head <- ns$store_run_parts(s, tr)$head
head$run_id <- "@@RUN@@"
head$trace$run_id <- "@@RUN@@"
head$uid <- "@@UID@@"
hashed <- ns$store_canonical(head[setdiff(names(head), ns$.hr_store_unhashed)])
full <- paste0(ns$store_canonical(head), "\n")
wrote <- system.time(for (i in seq_len(n)) {
  id <- sprintf("synthetic-%06d", i)
  uid <- digest::digest(gsub("@@RUN@@", id, hashed, fixed = TRUE), algo = "sha256",
                        serialize = FALSE)
  txt <- gsub("@@UID@@", uid, gsub("@@RUN@@", id, full, fixed = TRUE), fixed = TRUE)
  writeBin(charToRaw(txt), file.path(s$path, "runs", paste0(uid, ".json")))
})[["elapsed"]]
took <- system.time(runs <- hr_store_runs(s))[["elapsed"]]
stopifnot(nrow(runs) == n)
cat(sprintf("hr_store_runs() over %d runs: %.1f s (%.2f ms a run); writing them took %.1f s.\n",
            n, took, 1000 * took / n, wrote))
cat(sprintf("One run header is %d bytes.\n", nchar(full, type = "bytes")))
unlink(s$path, recursive = TRUE)

# ---- the example corpus ------------------------------------------------------

source(file.path("tests", "testthat", "helper-golden.R"), local = TRUE)
store <- hr_store(tempfile("corpus-store-"))
saved <- tempfile("corpus-traces-")
dir.create(saved)
recipes <- sort(names(gr_recipes()))
for (r in recipes) {
  client <- hr_mock_client(golden_reply)
  ans <- suppressWarnings(answer_document(gr_example(), "What was revenue?", r, client = client))
  hr_store_put(store, ans$trace, name = r)
  hr_trace_save(ans$trace, file.path(saved, paste0(r, ".json")))
}
rows <- hr_store_runs(store)
bytes <- dir_size(store$path)
files <- dir_size(saved)
cat(sprintf(paste0("Example corpus: %d recipes on the bundled example, %d requests, %d steps.\n",
                   "  Store: %.1f KB (%.1f KB a run, store.json included).\n",
                   "  hr_trace_save() files of the same runs: %.1f KB.\n"),
            nrow(rows), sum(rows$calls), sum(rows$n_steps), bytes / 1024,
            bytes / 1024 / nrow(rows), files / 1024))
unlink(c(store$path, saved), recursive = TRUE)
