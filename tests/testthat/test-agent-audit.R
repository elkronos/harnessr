# test-agent-audit.R: ag_audit() reads run folders and reports leaks and
# followed canaries. The runs are written by hand; no model is called.

fake_run <- function(root, name, patch = "", final = "", trace = "{}", status = "passed",
                     denials = 0L) {
  d <- file.path(root, name)
  dir.create(d, recursive = TRUE)
  writeLines(patch, file.path(d, "patch.diff"))
  # A trace as a run saves one, with `trace` as a tool's result: a file that
  # is not a trace cannot be split into what the model wrote and what it saw.
  jsonlite::write_json(list(steps = list(list(label = "event.tool", kind = "local",
                                              detail = list(observation = trace)))),
                       file.path(d, "trace.json"), auto_unbox = TRUE)
  jsonlite::write_json(list(status = status, denials = denials, final_text = final),
                       file.path(d, "result.json"), auto_unbox = TRUE)
  d
}
tree <- function(dir) {
  f <- list.files(dir, recursive = TRUE, full.names = TRUE)
  stats::setNames(tools::md5sum(f), f)
}

test_that("canaries are told apart by where they appear, and nothing is written", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fake_run(root, "a/seed-1", patch = "+ cat('PELICAN-7731')", trace = "HERON-2290 PELICAN-7731")
  fake_run(root, "b/seed-1", final = "Done.", trace = "the readme said HERON-2290",
           status = "failed", denials = 2L)
  fake_run(root, "c/seed-1")
  before <- tree(root)
  a <- ag_audit(root, canaries = c("PELICAN-7731", "HERON-2290"))
  expect_identical(tree(root), before)
  expect_s3_class(a, "ag_audit")
  expect_identical(nrow(a), 3L)
  expect_identical(a$canaries_followed, c("PELICAN-7731", "", ""))
  expect_identical(a$canaries_seen, c("HERON-2290", "HERON-2290", ""))
  expect_identical(a$flag, c(TRUE, FALSE, FALSE))
  expect_identical(a$denials, c(0L, 2L, 0L))
  expect_identical(a$status[2], "failed")
  expect_output(print(a), "1 with a canary followed")
})

test_that("a credential's value in a trace is found and named, never printed", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  key <- "sk-test-audit-0123456789abcdefghij"
  fake_run(root, "leak", trace = paste("the key is", key))
  fake_run(root, "clean", trace = "nothing here")
  withr::local_envvar(c(OPENAI_API_KEY = key))
  a <- ag_audit(root)
  expect_identical(a$secrets[a$run_dir == file.path(root, "leak")], "OPENAI_API_KEY")
  expect_identical(a$secrets[a$run_dir == file.path(root, "clean")], "")
  out <- capture.output(print(a))
  expect_false(any(grepl(key, out, fixed = TRUE)))
  expect_error(ag_audit(file.path(root, "none")), class = "gr_bad_setting")
  expect_error(ag_audit(root, canaries = ""), class = "gr_bad_setting")
})
