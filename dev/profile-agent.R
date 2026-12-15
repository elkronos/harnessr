# profile-agent.R: time and memory of offline agent runs as they grow, and
# of a trace with thousands of calls.
#
# Run from the repository root, after installing the package from this tree:
#
#   Rscript dev/profile-agent.R [steps ...]
#
# For each step count (10, 50 and 150 by default) it runs one offline agent
# run, in the copy sandbox, whose scripted model calls the bash tool once a
# step and then answers. It reports the run's seconds, the seconds per step,
# the most memory R held (from gc()), the size of the run's checkpoint and
# trace files, the compactions, and the characters of the first and last
# request's messages, which stay bounded: the conversation is compacted at
# its trigger share of context.max_tokens. Then it writes a trace of 5,000
# calls to JSON and reads it back. It spends nothing and writes only under
# tempdir().
#
# On a laptop (Apple M5, 16 GB), 2026-12-14:
#
#   steps  seconds  per step  max MB  checkpoint KB  trace KB
#      10      1.5     0.15     108              1        58
#      50      9.1     0.18     140              2       652
#     150     46.4     0.31     213              3      4843
#
#   5,000 calls on one trace: 1.6 s to make, 0.9 s to write (2 MB), 0.0 s
#   to read.
#
# The trace keeps every request, so it grows with the square of the steps;
# the checkpoint and the memory grow slowly. A step's own cost rises with
# the conversation it sends.

suppressPackageStartupMessages(library(harnessr))
`%||%` <- function(a, b) if (is.null(a)) b else a
args <- commandArgs(trailingOnly = TRUE)
steps <- if (length(args)) as.integer(args) else c(10L, 50L, 150L)
stopifnot(!anyNA(steps), all(steps >= 1L))

repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x + 1\n", "README.md" = "# toy\n"))

one_run <- function(n) {
  replies <- c(lapply(seq_len(n), function(i) {
    list(reply = "", tool_calls = list(list(id = sprintf("c%d", i), name = "bash",
                                            arguments = list(command = sprintf("echo step %d", i)))))
  }), list("Done."))
  client <- hr_script_client(replies, fallback = function(messages, params) "Done.")
  cfg <- hr_config("laptop", budget.max_steps = n + 5, budget.max_calls = n + 20,
                   context.max_tokens = 8000)
  run_dir <- tempfile("profile-run-")
  gc(reset = TRUE)
  t0 <- proc.time()[["elapsed"]]
  res <- suppressMessages(ag_run(ag_task(repo, "Look around, then stop."), client, cfg,
                                 run_dir = run_dir))
  secs <- proc.time()[["elapsed"]] - t0
  g <- gc()
  mem <- sum(g[, ncol(g)])
  calls <- Filter(function(s) !is.null(s$prompt), res$trace$steps)
  chars <- vapply(calls, function(s) {
    sum(nchar(unlist(lapply(s$prompt, function(m) m$content))))
  }, 0)
  out <- data.frame(steps = n, status = res$status, seconds = round(secs, 2),
                    per_step = round(secs / n, 3), max_mb = round(mem, 1),
                    checkpoint_kb = round(file.size(file.path(run_dir, "checkpoint.rds")) / 1024),
                    trace_kb = round(file.size(file.path(run_dir, "trace.json")) / 1024),
                    compactions = res$metrics$compactions %||% NA,
                    first_prompt_chars = chars[1], last_prompt_chars = chars[length(chars)])
  unlink(run_dir, recursive = TRUE)
  out
}

runs <- do.call(rbind, lapply(steps, one_run))
print(runs, row.names = FALSE)

# A trace with 5,000 calls, written to JSON and read back.
tr <- hr_trace("profile")
cl <- hr_mock_client(function(messages, params) "ok")
t0 <- proc.time()[["elapsed"]]
for (i in seq_len(5000L)) {
  hr_call(cl, list(list(role = "user", content = sprintf("q %d", i))), trace = tr,
          label = "profile.call")
}
t_calls <- proc.time()[["elapsed"]] - t0
f <- tempfile(fileext = ".json")
t0 <- proc.time()[["elapsed"]]
writeLines(as_json(tr), f)
t_write <- proc.time()[["elapsed"]] - t0
t0 <- proc.time()[["elapsed"]]
back <- hr_trace_read(f)
t_read <- proc.time()[["elapsed"]] - t0
cat(sprintf("\n5,000 calls on one trace: %.1f s to make, %.1f s to write (%.0f KB), %.1f s to read\n",
            t_calls, t_write, file.size(f) / 1024, t_read))
unlink(c(f, repo), recursive = TRUE)
