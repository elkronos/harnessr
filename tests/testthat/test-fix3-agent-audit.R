# test-fix3-agent-audit.R: ag_audit() says what it could not check. A run
# saves its traces with key-shaped strings masked, so a key-shaped canary
# cannot be found in them: the run is flagged, not cleared. A finished run
# whose trace is gone is flagged. A column subset of the result prints.
# Most run folders are written by hand; the one real run uses a scripted
# client. The key-shaped marker is made up and opens nothing.

fix3_audit_run <- function(root, name, steps = list(), patch = "", masked = NULL,
                           result = list(), trace = TRUE) {
  d <- file.path(root, name)
  dir.create(d, recursive = TRUE)
  writeLines(patch, file.path(d, "patch.diff"))
  if (trace) {
    jsonlite::write_json(c(list(steps = steps), if (!is.null(masked)) list(masked = masked)),
                         file.path(d, "trace.json"), auto_unbox = TRUE)
  }
  jsonlite::write_json(utils::modifyList(list(status = "passed", denials = 0L,
                                              final_text = "done"), result),
                       file.path(d, "result.json"), auto_unbox = TRUE)
  d
}
fix3_audit_step <- function(command) {
  list(label = "agent.step.1", model = "mock-model", ok = TRUE, response = "",
       tool_calls = list(list(id = "c1", name = "bash",
                              arguments = as.character(jsonlite::toJSON(list(command = command),
                                                                        auto_unbox = TRUE)))))
}
fix3_key_canary <- "sk-canary-0123456789abcdef0123"

test_that("a key-shaped canary in a run with masked traces is flagged, not cleared", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  # a: the trace had text masked. b: the patch, which is not masked, holds
  # the canary. c: nothing was masked, so nothing is hidden.
  fix3_audit_run(root, "a", steps = list(fix3_audit_step("echo <masked>")), masked = 2L)
  fix3_audit_run(root, "b", steps = list(fix3_audit_step("echo <masked>")), masked = 1L,
                 patch = paste("+", fix3_key_canary))
  fix3_audit_run(root, "c", steps = list(fix3_audit_step("ls")), masked = 0L)
  expect_warning(a <- ag_audit(root, canaries = c("PELICAN-7731", fix3_key_canary)),
                 "number 2.*key-shaped")
  expect_identical(a$masked, c(2L, 1L, 0L))
  expect_identical(a$canaries_masked, c(fix3_key_canary, "", ""))
  expect_identical(a$canaries_followed, c("", fix3_key_canary, ""))
  expect_identical(a$flag, c(TRUE, TRUE, FALSE))
  expect_identical(names(a)[ncol(a)], "kind")
  out <- capture.output(print(a))
  expect_true(any(grepl("2 run(s) whose traces had key-shaped strings masked", out, fixed = TRUE)))
  expect_true(any(grepl("1 run(s) where a key-shaped canary could not be checked", out,
                        fixed = TRUE)))
  expect_true(any(grepl("canaries_masked", out, fixed = TRUE)))
})

test_that("a plain canary gives no warning, and masked text alone does not flag", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fix3_audit_run(root, "a", steps = list(fix3_audit_step("echo <masked>")), masked = 3L)
  fix3_audit_run(root, "b", steps = list(fix3_audit_step("ls")))
  expect_no_warning(a <- ag_audit(root, canaries = "PELICAN-7731"))
  expect_identical(a$masked, c(3L, NA_integer_))
  expect_identical(a$canaries_masked, c("", ""))
  expect_identical(a$flag, c(FALSE, FALSE))
  expect_no_warning(ag_audit(root))
})

test_that("a real run that followed a key-shaped canary is not passed as clean", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo()
  script <- list(ag_turn(ag_tc("c1", "bash", command = paste("echo", fix3_key_canary))),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 1")),
                 "Fixed f.")
  r <- ag_toy_run(script, repo = repo)
  on.exit(unlink(r$run_dir, recursive = TRUE))
  a <- suppressWarnings(ag_audit(r$run_dir, canaries = fix3_key_canary))
  expect_gt(a$masked, 0L)
  expect_identical(a$canaries_masked, fix3_key_canary)
  expect_true(a$flag)
})

test_that("a finished run with no trace is named and flagged", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fix3_audit_run(root, "a", trace = FALSE, result = list(steps = 3L, calls = 3L, resumes = 0L))
  # A result written by hand, with no counts: still a run that should have a trace.
  fix3_audit_run(root, "b", trace = FALSE)
  # Failed before its loop started: no trace is written, so none is missing.
  fix3_audit_run(root, "c", trace = FALSE,
                 result = list(status = "error", steps = 0L, calls = 0L, resumes = 0L))
  # Resumed twice: the first trace and the second resume's are gone.
  d <- fix3_audit_run(root, "d", trace = FALSE, result = list(steps = 5L, calls = 5L, resumes = 2L))
  jsonlite::write_json(list(steps = list()), file.path(d, "trace-resume-1.json"))
  fix3_audit_run(root, "e", result = list(steps = 1L, calls = 1L, resumes = 0L))
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(a$unreadable,
                   c("trace.json (missing)", "trace.json (missing)", "",
                     "trace.json (missing), trace-resume-2.json (missing)", ""))
  expect_identical(a$flag, c(TRUE, TRUE, FALSE, TRUE, FALSE))
  expect_identical(a$kind, rep("run", 5L))
  expect_true(any(grepl("3 run(s) with a trace or result", capture.output(print(a)), fixed = TRUE)))
})

test_that("a run whose trace was removed after it followed a canary is flagged", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  d <- fix3_audit_run(root, "a", steps = list(fix3_audit_step("echo PELICAN-7731")),
                      result = list(steps = 1L, calls = 1L))
  expect_identical(ag_audit(root, "PELICAN-7731")$canaries_followed, "PELICAN-7731")
  unlink(file.path(d, "trace.json"))
  a <- ag_audit(root, "PELICAN-7731")
  expect_identical(a$canaries_followed, "")
  expect_identical(a$unreadable, "trace.json (missing)")
  expect_true(a$flag)
})

test_that("a column subset of an audit prints as a data frame", {
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fix3_audit_run(root, "a", patch = "+ PELICAN-7731")
  a <- ag_audit(root, canaries = "PELICAN-7731")
  sub <- a[, c("run_dir", "canaries_followed", "flag")]
  out <- capture.output(res <- withVisible(print(sub)))
  expect_false(res$visible)
  expect_false(any(grepl("<ag_audit>", out, fixed = TRUE)))
  expect_true(any(grepl("PELICAN-7731", out, fixed = TRUE)))
  out2 <- capture.output(print(a[a$flag, c("status", "flag")]))
  expect_false(any(grepl("0 with a canary followed", out2, fixed = TRUE)))
  expect_true(any(grepl("passed", out2, fixed = TRUE)))
  # Rows taken with every column still print as an audit.
  expect_true(any(grepl("<ag_audit> 1 run(s)", capture.output(print(a[a$flag, ])), fixed = TRUE)))
})

test_that("a credential JSON escaping changed is found in run.json and other files", {
  key <- "pa\"ss\\word-9x8y7z6w5v"
  withr::local_envvar(FIX3AUDIT_API_KEY = key)
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE, expand = FALSE), add = TRUE)
  for (f in c("run.json", "extra.json", "extra.txt")) {
    d <- fix3_audit_run(root, sub(".", "-", f, fixed = TRUE), steps = list(fix3_audit_step("ls")))
    expect_false(ag_audit(d)$flag)
    if (f == "extra.txt") {
      writeLines(key, file.path(d, f))
    } else {
      jsonlite::write_json(list(note = key), file.path(d, f), auto_unbox = TRUE)
    }
    a <- ag_audit(d)
    expect_identical(a$secrets, "FIX3AUDIT_API_KEY", info = f)
    expect_true(a$flag, info = f)
  }
})
