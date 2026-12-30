# calibrate.R: calibrate the model-sensitive agent settings on your model
# with ag_calibrate(). Nothing is changed; proposals go to proposals.json.
#
# Arms: the reference and its rerun, plus one arm per grid row:
#   tools.catalog = "bash_only"   the bash tool alone, no file tools
#   repair.rounds = 1             one repair round (the reference has 3)
# Tasks: the newest mined task set (dev/agent-tasks/), in the container
# sandbox with no network.
#
#   Rscript dev/experiments/calibrate.R --dry-run
#       offline, a stand-in model and the copy sandbox, toy tasks; spends
#       nothing. Checks the whole pipeline.
#   Rscript dev/experiments/calibrate.R --yes <model> <max_usd> [seeds] [mined]
#       spends real money, at most <max_usd> US dollars (40 at most here).
#       [seeds] defaults to 3, the fewest ag_calibrate() proposes from;
#       [mined], how many mined tasks to use, defaults to 10.
#
# The grid runs go to two worker sessions, which load the installed harnessr,
# not this tree: install the tree first (R CMD INSTALL .).
#
# Results: dev/experiments/runs/calibrate-<model>/ (git-ignored). Run it
# again with the same arguments to resume after an interruption.

args <- commandArgs(trailingOnly = TRUE)
dry <- identical(args[1], "--dry-run")
if (!dry && (length(args) < 3L || !identical(args[1], "--yes"))) {
  stop("Run with --dry-run or --yes <model> <max_usd> [seeds] [mined].", call. = FALSE)
}
pkgload::load_all(".", quiet = TRUE)

model <- if (dry) "mock-model" else args[2]
max_usd <- if (dry) 100 else as.numeric(args[3])  # the stand-in model costs nothing
seeds <- if (!dry && length(args) >= 4L) seq_len(as.integer(args[4])) else if (dry) 1L else 1:3
n_mined <- if (!dry && length(args) >= 5L) as.integer(args[5]) else 10L
if (!dry && (!is.finite(max_usd) || max_usd <= 0 || max_usd > 40)) {
  stop("max_usd must be above 0 and at most 40 (the calibration budget).", call. = FALSE)
}

# A function that registers the price of the model, for this session and for
# each worker, which knows no model registered here. It holds `entry` and
# nothing else, and never the key.
register_price <- function(entry) {
  force(entry)
  function() {
    do.call(harnessr::hr_register_model, entry)
    harnessr::hr_options(list(allow_unpriced = FALSE))
    invisible(NULL)
  }
}
worker_setup <- NULL

grid <- data.frame(tools.catalog = c("bash_only", "bash_plus_atomic"),
                   repair.rounds = c(3L, 1L), stringsAsFactors = FALSE)

if (dry) {
  tasks <- ag_task_set_tasks(ag_task_set_read(system.file("agent-tasks", "toy.json",
                                                          package = "harnessr")))
  client <- function(arm, seed) {
    hr_mock_client(function(messages, params) {
      if (length(messages) <= 2L) {
        bash <- identical(arm$values[["tools.catalog"]], "bash_only")
        return(gr_result(TRUE, "", finish_reason = "tool_calls",
                         usage = list(input = 100L, output = 10L),
                         tool_calls = list(list(id = "v1", name = if (bash) "bash" else "search",
                                                arguments = if (bash) '{"command": "ls"}' else
                                                  '{"pattern": "function"}'))))
      }
      gr_result(TRUE, "Done.", finish_reason = "stop", usage = list(input = 100L, output = 5L))
    })
  }
  sandbox <- "copy"
} else {
  files <- list.files("dev/agent-tasks", pattern = "^harnessr-[0-9a-f]{12}[.]json$",
                      full.names = TRUE)
  if (!length(files)) stop("No mined task set in dev/agent-tasks; run dev/mine-tasks.R.",
                           call. = FALSE)
  mined <- ag_task_set_read(files[which.max(file.mtime(files))])
  mined$specs <- utils::head(mined$specs, n_mined)
  tasks <- ag_task_set_tasks(mined, normalizePath("."))
  prices <- list("claude-sonnet-5-5" = list(context_window = 1e6, input_usd = 2, output_usd = 10,
                                            cached_input_usd = 0.10, cache_write_usd = 2.50))
  p <- prices[[model]]
  if (is.null(p)) stop("No price is recorded here for ", model, "; add it to `prices`.",
                       call. = FALSE)
  worker_setup <- register_price(c(list(id = model, max_output = 8192L), p))
  worker_setup()
  ws <- Sys.getenv("ANTHROPIC_WORKSPACE_ID")
  client <- hr_client(model = model, api = "messages", api_key = Sys.getenv("ANTHROPIC_API_KEY"),
                      headers = if (nzchar(ws)) c("anthropic-workspace-id" = ws))
  sandbox <- "container"
}

base <- ag_reference_config()
if (!isTRUE(attr(base, "pinned"))) stop("The reference configuration is not the pinned one.",
                                         call. = FALSE)
n_runs <- (nrow(grid) + 2L) * length(tasks) * length(seeds) + min(2L, length(tasks))
cat(sprintf(paste0("%d arm(s) x %d task(s) x %d seed(s), plus 2 pairing runs: %d run(s). ",
                   "Budget %s US dollars; a run may cost up to %s.\n"),
            nrow(grid) + 2L, length(tasks), length(seeds), n_runs, format(max_usd),
            format(base$values[["budget.max_usd"]])))

dir <- file.path("dev", "experiments", "runs",
                 paste0("calibrate-", if (dry) "dry-run" else model))
cal <- ag_calibrate(client, model, tasks, grid = grid, dir = dir, max_usd = max_usd,
                    base = base, seeds = seeds, sandbox = sandbox,
                    workers = if (dry) 1L else 2L, worker_setup = worker_setup)
print(cal)
if (!is.null(cal$report)) {
  print(cal$report)
  utils::capture.output(print(cal$report), file = file.path(dir, "report.txt"))
}
m <- hr_experiment_metrics(cal$experiment)
utils::write.csv(m, file.path(dir, "metrics.csv"), row.names = FALSE)
cat(sprintf("\nSpent %.4f US dollars. Folder: %s\n", cal$spent_usd, dir))
