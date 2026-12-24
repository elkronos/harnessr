# test-fix5-agent-tasks.R: mining a repository whose own git settings change
# how a diff looks, or whose commit holds a binary file; a prompt review the
# cap stopped; and a container size the machine cannot hold. Offline.

fix5_git <- function(repo, ...) harnessr:::ag_git(c("-C", repo, "-c", "user.name=a", "-c",
                                                    "user.email=a@example.org", "-c",
                                                    "commit.gpgsign=false", ...))

# A repository whose last commit fixes f, with R/sysdata.rda changed in the
# same commit when `binary`.
fix5_history <- function(binary = FALSE) {
  repo <- ag_toy_fix_repo(list(DESCRIPTION = "Package: toy\nTitle: Toy\nVersion: 0.0.1\n",
                               NAMESPACE = "export(f)\n"))
  store <- function(table) save(table, file = data, version = 2)
  data <- file.path(repo, "R", "sysdata.rda")
  if (binary) {
    cat("for (f in list.files('../../R', '[.]R$', full.names = TRUE)) source(f)\n",
        file = file.path(repo, "tests", "testthat", "helper-load.R"))
    store(1:50)
    fix5_git(repo, "add", "-A")
    fix5_git(repo, "commit", "--quiet", "--no-verify", "-m", "Store the data")
    store(50:1)
  }
  # As bytes: cat() to a path writes Windows line endings on Windows, and the
  # change would rightly show them.
  writeBin(charToRaw("f <- function(x) x + 1\n"), file.path(repo, "R", "a.R"))
  cat("test_that('f adds one', expect_equal(f(5), 6))\n",
      file = file.path(repo, "tests", "testthat", "test-a.R"))
  fix5_git(repo, "add", "-A")
  fix5_git(repo, "commit", "--quiet", "--no-verify", "-m", "Make f add one")
  repo
}

test_that("a mined change is the same under every git setting of the repository", {
  skip_if_no_agent()
  repo <- fix5_history()
  plain <- ag_mine_tasks(repo, "m")
  # The text of an ordinary change, and so the version of its set, stays.
  expect_identical(plain$specs[[1]]$source$solution, paste0(
    "diff --git a/R/a.R b/R/a.R\n",
    "index ", substr(fix5_git(repo, "rev-parse", "HEAD~1:R/a.R"), 1, 7), "..",
    substr(fix5_git(repo, "rev-parse", "HEAD:R/a.R"), 1, 7), " 100644\n",
    "--- a/R/a.R\n+++ b/R/a.R\n@@ -1 +1 @@\n-f <- function(x) x + 0\n+f <- function(x) x + 1\n"))
  settings <- list(c("diff.noprefix", "true"), c("diff.mnemonicPrefix", "true"),
                   c("color.ui", "always"), c("color.diff", "always"),
                   c("diff.external", "false"), c("diff.srcPrefix", "x/"))
  for (s in settings) {
    fix5_git(repo, "config", s[1], s[2])
    expect_identical(ag_mine_tasks(repo, "m")$version, plain$version, label = s[1])
    fix5_git(repo, "config", "--unset", s[1])
  }
})

test_that("a commit that also changes a binary file under R/ is kept", {
  skip_if_no_agent()
  repo <- fix5_history(binary = TRUE)
  set <- ag_mine_tasks(repo, "m")
  expect_match(set$specs[[length(set$specs)]]$source$solution, "GIT binary patch", fixed = TRUE)
  kept <- ag_task_set_verify(set, repo, sandbox = "copy", progress = FALSE)
  expect_true(all(attr(kept, "verification")$kept))
  # The check of a prompt against the code reads the change too.
  expect_true(all(ag_task_set_review(set, repo)$review$interface_checked))
})

test_that("tasks a capped review never sent are not clean reviews", {
  local_registries()
  hr_register_model("fix5-priced", context_window = 200000, max_output = 8000, input_usd = 10,
                    output_usd = 20)
  set <- ag_task_set(lapply(1:3, function(i) list(
    id = paste0("t", i), prompt = "Make f() add one.", test = "testthat",
    files = list("R/a.R" = "f <- function(x) x\n"),
    hidden = list("tests/testthat/test-h.R" = "test_that('f', expect_equal(f(1), 2))\n"))), "tiny")
  repo <- withr::local_tempdir()
  sent <- 0L
  client <- hr_mock_client(function(messages, params) {
    sent <<- sent + 1L
    gr_result(TRUE, '{"items": []}', finish_reason = "stop", usage = list(input = 20000L, output = 100L))
  })
  go <- function(max_usd) {
    sent <<- 0L
    ag_task_set_review(set, repo, client = client, model = "fix5-priced", max_usd = max_usd)
  }
  not_sent <- "not sent: the cap was reached"
  first <- go(1e-6)
  expect_identical(sent, 0L)
  expect_identical(first$review$review_error, rep(not_sent, 3))
  expect_true(all(is.na(first$review$model_findings)))
  second <- go(0.25)
  expect_identical(sent, 1L)
  expect_true(second$stopped)
  expect_identical(second$review$review_error, c(NA, not_sent, not_sent))
  expect_identical(second$review$model_findings, c("", NA, NA))
  expect_identical(second$review$tests_cut, c(FALSE, NA, NA))
  # With room for all three, all are read; with no client, none was asked for.
  expect_identical(go(5)$review$model_findings, rep("", 3))
  none <- ag_task_set_review(set, repo)$review
  expect_true(all(is.na(none$model_findings)) && all(is.na(none$review_error)))
})

test_that("a machine too small for one run is not said to fit one", {
  suggest <- function(peak, memory_gb, cpus = NA_real_) {
    runs <- data.frame(task = "a", repeat_n = 1L, status = "passed", seconds = 3, memory_mb = peak,
                       oom = FALSE)
    harnessr:::ag_sandbox_size_suggest(runs, list(memory = "8g", cpus = cpus, host_cpus = 8,
                                                  host_memory = memory_gb * 2^30), "8g")
  }
  s <- suggest(6000, 8)
  expect_identical(s$memory, "9g")
  expect_identical(s$workers, 1L)
  expect_match(s$note, "(8 CPUs, 8.0 GB) does not have the memory for one such run.", fixed = TRUE)
  expect_match(suggest(500, 64, cpus = 16)$note, "does not have the CPUs for one such run.", fixed = TRUE)
  # A machine with room for one says so, as before.
  expect_match(suggest(6000, 12)$note, "The machine (8 CPUs, 12.0 GB) fits 1 at once.", fixed = TRUE)
})
