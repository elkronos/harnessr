# mine-tasks.R: mine coding tasks from harnessr's own history, check each
# against its own commit in the container sandbox, and freeze the tasks kept
# as a versioned task set. Reads the repository only (git log, git show,
# git diff); calls no model and spends nothing.
#
#   Rscript dev/mine-tasks.R [max_r_files] [max_r_lines]
#   Rscript dev/mine-tasks.R --repo <path> <name> [max_candidates]
#       mines another R package's repository (read only) into the set
#       <name>, with task ids starting "<name>-".
#
# Writes dev/agent-tasks/<name>-<version>.json and, beside it,
# <name>-<version>-verification.csv with each candidate's verdicts and the
# commit's date, so results can be split by how recent the change is.
# Needs the container image (ag_sandbox_image()) and a running daemon.

args <- commandArgs(trailingOnly = TRUE)
other <- identical(args[1], "--repo")
repo <- if (other) normalizePath(args[[2]]) else "."
name <- if (other) args[[3]] else "harnessr"
max_cand <- if (other && length(args) >= 4L) as.integer(args[[4]]) else 200L
max_r_files <- if (!other && length(args) >= 1L) as.integer(args[[1]]) else 6L
max_r_lines <- if (!other && length(args) >= 2L) as.integer(args[[2]]) else 500L
if (other && !grepl("^[A-Za-z0-9._]+$", name)) stop("<name> may hold letters, digits, . and _.",
                                                    call. = FALSE)
pkgload::load_all(".", quiet = TRUE)
cand <- ag_mine_tasks(repo, paste0(name, "-candidates"), max_tasks = max_cand,
                      max_r_files = max_r_files, max_r_lines = max_r_lines, max_test_files = 3L,
                      prefix = if (other) paste0(name, "-") else "h")
cat(sprintf("%d candidate commit(s); verifying each in the container.\n", length(cand$specs)))
# Candidates checked at a time (1 to 4), from HARNESSR_MINE_WORKERS.
workers <- as.integer(Sys.getenv("HARNESSR_MINE_WORKERS", "1"))
kept <- ag_task_set_verify(cand, repo, sandbox = "container", timeout = 900, name = name,
                           progress = TRUE, workers = workers)
dir.create("dev/agent-tasks", showWarnings = FALSE)
f <- ag_task_set_write(kept, "dev/agent-tasks")
ver <- attr(kept, "verification")
ver$subject <- vapply(ver$id, function(id) {
  cand$specs[[match(id, vapply(cand$specs, function(s) s$id, ""))]]$source$subject
}, "")
ver$commit <- vapply(ver$id, function(id) {
  cand$specs[[match(id, vapply(cand$specs, function(s) s$id, ""))]]$source$commit %||% NA_character_
}, "")
ver$date <- vapply(ver$commit, function(h) {
  if (is.na(h)) return(NA_character_)
  system2("git", c("-C", shQuote(repo), "log", "-1", "--format=%cs", h), stdout = TRUE)[1]
}, "")
utils::write.csv(ver, sub("[.]json$", "-verification.csv", f), row.names = FALSE)
cat(sprintf("\nKept %d of %d. Task set: %s (version %s)\n", sum(ver$kept), nrow(ver), f,
            kept$version))
