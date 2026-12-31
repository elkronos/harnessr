# A command step must leave the session's environment as it found it, also
# for the variables it both hides and sets for the child.

cmd_env_names <- c("R_LIBS", "R_PROFILE_USER", "R_ENVIRON_USER",
                   "CLAUDECODE", "HOME", "HR_FIX3_VAR")

cmd_env_local <- function(env = parent.frame()) {
  before <- Sys.getenv(cmd_env_names, unset = NA, names = TRUE)
  old <- hr_options()
  withr::defer({
    hr_options(old)
    command_env_restore(before)
  }, envir = env)
  Sys.setenv(R_LIBS = "/some/lib", R_PROFILE_USER = "/some/profile.R",
             R_ENVIRON_USER = "/some/renv", CLAUDECODE = "1",
             HR_FIX3_VAR = "x")
  Sys.getenv(cmd_env_names, unset = NA, names = TRUE)
}

test_that("a keep list that hides the start-up variables leaves them set", {
  skip_on_os("windows")
  set <- cmd_env_local()
  hr_options(command_env_keep = "PATH")
  r <- hr_step_command("echo", c("echo", "hi"))(list(), list())$check
  expect_identical(r$status, "passed")
  expect_identical(Sys.getenv(cmd_env_names, unset = NA, names = TRUE), set)
})

test_that("a hide pattern that matches the start-up variables leaves them set", {
  skip_on_os("windows")
  set <- cmd_env_local()
  hr_options(command_hide_env = "^R_")
  r <- hr_step_command("echo", c("echo", "hi"))(list(), list())$check
  expect_identical(r$status, "passed")
  expect_identical(Sys.getenv(cmd_env_names, unset = NA, names = TRUE), set)
})

test_that("a testthat step puts back a hidden agent marker", {
  skip_on_os("windows")
  set <- cmd_env_local()
  hr_options(command_env_keep = "PATH")
  r <- hr_step_command("echo",
    c("echo", "[ FAIL 0 | WARN 0 | SKIP 0 | PASS 1 ]"),
    parse = "testthat")(list(), list())$check
  expect_identical(r$status, "passed")
  expect_identical(Sys.getenv(cmd_env_names, unset = NA, names = TRUE), set)
})

test_that("a temporary HOME with all of them hidden leaves the session as it was", {
  skip_on_os("windows")
  set <- cmd_env_local()
  hr_options(command_env_keep = "PATH", command_temp_home = TRUE)
  r <- hr_step_command("echo",
    c("echo", "[ FAIL 0 | WARN 0 | SKIP 0 | PASS 1 ]"),
    parse = "testthat")(list(), list())$check
  expect_identical(r$status, "passed")
  expect_identical(Sys.getenv(cmd_env_names, unset = NA, names = TRUE), set)
})

test_that("the child still sees the empty start-up files, not the hidden ones", {
  skip_on_os("windows")
  cmd_env_local()
  hr_options(command_hide_env = "^R_")
  r <- hr_step_command("env", "env")(list(), list())$check
  expect_identical(r$status, "passed")
  expect_no_match(r$stdout, "/some/profile.R", fixed = TRUE)
  expect_match(r$stdout, "R_PROFILE_USER=.*hr-cmd-renviron-")
})

test_that("hr_command_digest() never ends in a 'failures:' line with nothing under it", {
  res <- function(counts, names) {
    structure(list(status = "failed", exit = 1L,
                   counts = stats::setNames(as.list(counts), c("fail", "warn", "skip", "pass")),
                   failures = data.frame(test = names, location = "", message = "",
                                         stringsAsFactors = FALSE),
                   stdout = "", stderr = ""), class = "hr_command_result")
  }
  long <- c(strrep("a", 80), strrep("b", 80))
  lines <- function(x) strsplit(hr_command_digest(x, max_chars = 100), "\n", fixed = TRUE)[[1]]
  # Room for the count but not for the header above it.
  got <- lines(res(c(1234, 1000, 100, 100), long))
  expect_identical(got[length(got)], "(2 more failures)")
  expect_false("failures:" %in% got)
  # Room for neither, at every length of the counts.
  for (k in 0:9) {
    x <- res(c(1234, 1000, 100, 100) * 10^k, long)
    got <- lines(x)
    expect_false(identical(got[length(got)], "failures:"))
    expect_lte(nchar(hr_command_digest(x, max_chars = 100)), 100L)
  }
})

test_that("captured text is said to be UTF-8 before a summary line is cut out of it", {
  # As a program's output is read: UTF-8 bytes with no mark.
  line <- "[ FAIL 1 | WARN 0 | SKIP 0 | PASS 7 ]"
  text <- rawToChar(charToRaw(enc2utf8(paste0(line, "\n\n\u2550\u2550 Failed tests \u2550\u2550\n\n", line, "\n"))))
  expect_identical(Encoding(text), "unknown")
  expect_identical(Encoding(harnessr:::strip_ansi(text)), "UTF-8")
  expect_identical(harnessr:::command_testthat_counts(text), list(fail = 1L, warn = 0L, skip = 0L, pass = 7L))
})
