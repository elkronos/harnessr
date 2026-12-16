# test-fix-diagnose-cache.R: the prompt-cache bookkeeping of ag_diagnose().
# A lost cache is read from the agent's own requests only: a summary request
# made on the side and a failed request are not lost caches, a compaction
# is remembered until the agent's next request, and the tokens written again
# are what the request wrote. Run folders are written by hand; no model.

fdc_run <- function(root, steps) {
  d <- file.path(root, "task-a", "seed-1")
  dir.create(d, recursive = TRUE)
  jsonlite::write_json(list(steps = steps), file.path(d, "trace.json"), auto_unbox = TRUE,
                       null = "null")
  jsonlite::write_json(list(task = "task-a", status = "failed", stop_reason = "hidden_tests",
                            spent_usd = 0.1, metrics = list(seconds = 5)),
                       file.path(d, "result.json"), auto_unbox = TRUE)
  d
}
fdc_step <- function(step, cached, write, label = sprintf("agent.step.%d", step)) {
  s <- list(step = step, model = "m", ok = TRUE,
            tokens = list(input = cached + write + 10, output = 5, cached_input = cached,
                          cache_write = write), seconds = 1)
  if (!is.null(label)) s$label <- label
  s
}
fdc_failed <- function(step) {
  list(step = step, model = "m", ok = FALSE, label = sprintf("agent.step.%d", step),
       tokens = list(input = 0, output = 0), seconds = 1)
}
fdc_local <- function(step, ...) list(step = step, kind = "local", detail = list(...))

test_that("a summary request and a failed request are not lost caches", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fdc_run(root, list(
    fdc_step(1, 0, 20000),
    fdc_step(2, 20000, 0),
    fdc_step(3, 0, 0, label = "context.summary"),
    fdc_local(4, event = "compaction", strategy = "summary"),
    fdc_step(5, 0, 6000),
    fdc_step(6, 6000, 0),
    fdc_failed(7),
    fdc_step(8, 7000, 0)))
  d <- ag_diagnose(root)
  r <- d$runs
  expect_identical(r$cache_rewrites, 1L)
  expect_identical(r$tokens_rewritten, 6000)
  i <- d$issues[d$issues$kind == "cache_rewrite", ]
  expect_identical(i$step, 5L)
  expect_identical(i$what, "after_compaction")
  # Every request still counts in the totals.
  expect_identical(r$steps, 7L)
  expect_identical(r$tokens_cache_write, 26000)
  expect_true(any(grepl("6,000 tokens were written to the prompt cache again after 1 lost",
                        d$findings, fixed = TRUE)))
  expect_true(any(grepl("1 of them just after a compaction; normal cache writes were 20,000",
                        d$findings, fixed = TRUE)))
})

test_that("a real lost cache with no compaction is still reported as other", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fdc_run(root, list(fdc_step(1, 0, 10000), fdc_failed(2), fdc_step(3, 2000, 9000)))
  d <- ag_diagnose(root)
  expect_identical(d$runs$cache_rewrites, 1L)
  # 8000 were lost and 9000 written: 8000 written again, 1000 new.
  expect_identical(d$runs$tokens_rewritten, 8000)
  i <- d$issues[d$issues$kind == "cache_rewrite", ]
  expect_identical(i$step, 3L)
  expect_identical(i$what, "other")
})

test_that("a trace with no agent labels reads every request but the summary ones", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fdc_run(root, list(
    fdc_step(1, 0, 10000, label = NULL),
    fdc_step(2, 0, 0, label = "chat.summarise"),
    fdc_step(3, 10000, 500, label = NULL),
    fdc_local(4, event = "compaction", strategy = "clear_tool_outputs"),
    fdc_step(5, 1000, 3000, label = NULL)))
  d <- ag_diagnose(root)
  expect_identical(d$runs$cache_rewrites, 1L)
  expect_identical(d$runs$tokens_rewritten, 3000)
  i <- d$issues[d$issues$kind == "cache_rewrite", ]
  expect_identical(i$step, 5L)
  expect_identical(i$what, "after_compaction")
})

test_that("a lost cache with no write figure still reaches the findings", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  # A provider that reports cache reads and leaves cache writes out.
  st <- function(step, cached) {
    list(step = step, model = "m", ok = TRUE, label = sprintf("agent.step.%d", step),
         tokens = list(input = 9000, output = 5, cached_input = cached), seconds = 1)
  }
  fdc_run(root, list(st(1, 0), st(2, 8000), st(3, 0)))
  d <- ag_diagnose(root)
  expect_identical(d$runs$cache_rewrites, 1L)
  expect_identical(d$runs$tokens_rewritten, 0)
  i <- d$issues[d$issues$kind == "cache_rewrite", ]
  expect_identical(i$step, 3L)
  expect_true(any(grepl("1 request(s) lost most of the prompt cache, 0 of them just after",
                        d$findings, fixed = TRUE)))
  expect_true(any(grepl("record no cache writes", d$findings, fixed = TRUE)))
  expect_false(any(grepl("written to the prompt cache again", d$findings, fixed = TRUE)))
  expect_false(any(grepl("Nothing stands out", d$findings, fixed = TRUE)))
})
