# helper-agent.R: toy repositories and scripted model turns for the agent
# layer's tests. Every run here is offline: script or mock clients, the copy
# sandbox, and R-only toy repositories, so a check machine needs only git.

skip_if_no_agent <- function() {
  if (!nzchar(Sys.which("git"))) testthat::skip("git is not installed")
  testthat::skip_on_cran()
  testthat::skip_if_not_installed("testthat")
}

# A tool call as a model returns it.
ag_tc <- function(id, name, ...) {
  list(id = id, name = name,
       arguments = as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE)))
}

# A scripted turn that asks for tool calls.
ag_turn <- function(...) list(reply = "", tool_calls = list(...))

# A toy R repository with one function and its test, failing until f adds one.
ag_toy_fix_repo <- function(extra = list()) {
  harnessr:::ag_toy_repo(c(list(
    "R/a.R" = "f <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))\n"), extra))
}

# The turns of a run that looks, fixes f and finishes.
ag_fix_script <- function() {
  list(ag_turn(ag_tc("c1", "view", path = "R/a.R")),
       ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
       "Fixed f.")
}

# A client that plays `script` turn by turn, as hr_script_client() does, and
# runs `hook(n)` before answering the n-th request.
ag_hook_client <- function(script, hook = function(n) NULL) {
  n <- 0L
  hr_mock_client(function(messages, params) {
    n <<- n + 1L
    hook(n)
    t <- if (n <= length(script)) script[[n]] else "Done."
    if (is.character(t)) return(gr_result(TRUE, t, finish_reason = "stop",
                                          usage = list(input = 50L, output = 10L)))
    gr_result(TRUE, t$reply %||% "", finish_reason = "tool_calls", tool_calls = t$tool_calls,
              usage = list(input = 50L, output = 10L))
  })
}

`%||%` <- function(x, y) if (is.null(x)) y else x

# A run with a scripted client on the toy repository, in a temporary folder.
ag_toy_run <- function(script, ..., repo = ag_toy_fix_repo(), test = "testthat",
                       config = hr_config("automated"), client = NULL,
                       prompt = "Make f add one.") {
  task <- ag_task(repo, prompt, test = test, id = "toy")
  client <- client %||% hr_script_client(script, fallback = function(messages, params) "Done.")
  rd <- tempfile("ag-run-")
  ag_run(task, client, config, model = "mock-model", run_dir = rd, ...)
}

# Runs `fn(ctx)` as an item of a parallel batch does, with the ctx of a step in a
# worker. `seen()` is what the run would count if the process ended at that
# moment: requests and US dollars.
ag_in_worker <- function(fn, base = list()) {
  notes <- tempfile("notes-")
  dir.create(notes)
  on.exit(unlink(notes, recursive = TRUE, expand = FALSE))
  seen <- function() {
    tr <- hr_trace()
    harnessr:::batch_recover(notes, tr)
    c(calls = tr$calls, usd = tr$spent_usd)
  }
  item <- harnessr:::worker_item(function(x, trace) {
    step <- harnessr:::flow_worker(base)
    step(list(name = "s", fn = function(input, ctx) fn(ctx, seen), x = x, params = NULL, results = list()), trace)
  }, harnessr:::new_hr_ctx(notes = notes), NULL)
  out <- item("x")
  list(value = out$value$value, error = out$value$error, trace = out$trace, after = seen())
}

# Commit whatever is new in a toy repository, so that HEAD moves.
ag_toy_commit <- function(repo, file = "R/later.R", text = "later <- 1") {
  writeLines(text, file.path(repo, file))
  harnessr:::ag_git(c("-C", repo, "add", "-A"))
  harnessr:::ag_git(c("-C", repo, "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "later"))
  harnessr:::ag_git(c("-C", repo, "rev-parse", "HEAD"))
}

# The commits the runs under a folder started from.
ag_base_commits <- function(dir) {
  f <- list.files(dir, "^run[.]json$", recursive = TRUE, full.names = TRUE)
  vapply(f, function(x) jsonlite::fromJSON(x)$base_commit, "", USE.NAMES = FALSE)
}
