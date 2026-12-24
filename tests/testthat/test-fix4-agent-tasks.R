# test-fix4-agent-tasks.R: task sets, mined commits and the prompt review:
# names at the end of a sentence, file names git quotes, tests judged by
# their exit code, and what a review on a model with no price cost.

fix4_repo <- function() {
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n",
                                      "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 1))\n"))
  put <- function(path, text) {
    con <- file(file.path(repo, path), "wb")
    on.exit(close(con))
    writeBin(charToRaw(enc2utf8(paste0(text, "\n", collapse = ""))), con)
  }
  commit <- function(msg) {
    harnessr:::ag_git(c("-C", repo, "add", "-A"))
    harnessr:::ag_git(c("-C", repo, "commit", "--quiet", "--no-verify", "-m", msg))
  }
  list(repo = repo, put = put, commit = commit)
}

test_that("a name that ends a sentence is stated", {
  unstated <- function(fn, prompt) {
    length(harnessr:::ag_interface_unstated(list(fns = fn, args = list()), prompt)$all) > 0L
  }
  for (p in c("Add g.", "Add g...", "Add g.\nThen test it.", "Add (g).", "Add g, please", "Ends g")) {
    expect_false(unstated("g", p), label = p)
  }
  for (p in c("Call g.default now.", "Use g...x", "Use g_x", "Change it", "See g.R")) {
    expect_true(unstated("g", p), label = p)
  }
  expect_false(unstated("g.", "Use g."))
})

test_that("a mined commit whose files git quotes is held to the limits", {
  skip_if_no_agent()
  skip_on_os("windows")
  skip_if_not(l10n_info()[["UTF-8"]])
  odd <- "R/donn\u00e9es.R"
  x <- fix4_repo()
  x$put("R/t.R", "tri <- function(x) 3 * x")
  x$put(odd, sprintf("v%d <- %d", 1:80, 1:80))
  x$put("tests/testthat/test-t.R", "test_that('tri', expect_equal(tri(1), 3))")
  x$commit("Add tri()")
  expect_error(ag_mine_tasks(x$repo, "m", max_r_files = 1), class = "ag_no_tasks")
  expect_error(ag_mine_tasks(x$repo, "m", max_r_lines = 20), class = "ag_no_tasks")
  expect_length(ag_mine_tasks(x$repo, "m")$specs, 1L)
  # A fixture the hidden test reads is hidden too.
  fixture <- "tests/testthat/\u00e9t\u00e9 \"x\".txt"
  x <- fix4_repo()
  x$put("R/t.R", "tri <- function(x) 3 * x")
  x$put(fixture, "9")
  x$put("tests/testthat/test-t.R", c("# reads \u00e9t\u00e9 \"x\".txt",
                                     "test_that('tri', expect_equal(tri(1), 3))"))
  x$commit("Add tri()")
  set <- ag_mine_tasks(x$repo, "m")
  expect_setequal(names(set$specs[[1]]$hidden), c("tests/testthat/test-t.R", fixture))
})

test_that("a task set keeps test_parse, and its version does not move without it", {
  skip_if_no_agent()
  spec <- list(id = "e", prompt = "Make f add one.", test = c("Rscript", "check.R"),
               files = list("R/a.R" = "f <- function(x) x + 0\n",
                            "check.R" = "source('R/a.R'); stopifnot(f(1) == 2)\n"))
  by_exit <- c(spec, list(test_parse = "exit"))
  set <- ag_task_set(list(by_exit), "s")
  expect_identical(set$specs[[1]]$test_parse, "exit")
  task <- ag_task_set_tasks(set)[[1]]
  expect_identical(task$test_parse, "exit")
  res <- ag_run(task, hr_script_client(ag_fix_script()), hr_config("automated"),
                model = "mock-model", run_dir = tempfile("run-"))
  expect_identical(res$status, "passed")
  # Written and read back, it is the same set.
  back <- ag_task_set_read(ag_task_set_write(set, withr::local_tempdir()))
  expect_identical(back$specs[[1]]$test_parse, "exit")
  expect_identical(back$version, set$version)
  # The default is left out, so the version is what it was.
  plain <- ag_task_set(list(spec), "s")
  expect_identical(plain$version, "b6aee0ddc070")
  expect_identical(ag_task_set(list(c(spec, list(test_parse = "testthat"))), "s")$version,
                   plain$version)
  expect_false(identical(set$version, plain$version))
  expect_error(ag_task_set(list(c(spec, list(test_parse = "junit"))), "s"),
               class = "gr_bad_setting")
  # A specification with no test has none, whatever its test_parse says.
  expect_null(ag_task_set(list(by_exit[names(by_exit) != "test"]), "s")$specs[[1]][["test"]])
})

test_that("a set task judged by its exit code can be verified", {
  skip_if_no_agent()
  x <- fix4_repo()
  x$put("check.R", "source('R/a.R'); source('tests/h.R')")
  x$commit("Start")
  spec <- list(id = "v", prompt = "Double it.", test = c("Rscript", "check.R"),
               test_parse = "exit", repo = TRUE, hidden = list("tests/h.R" = "stopifnot(f(2) == 4)\n"),
               source = list(solution = paste("diff --git a/R/a.R b/R/a.R", "--- a/R/a.R",
                                              "+++ b/R/a.R", "@@ -1 +1 @@", "-f <- function(x) x",
                                              "+f <- function(x) 2 * x", "", sep = "\n")))
  kept <- ag_task_set_verify(ag_task_set(list(spec), "v"), x$repo, sandbox = "copy")
  expect_identical(attr(kept, "verification")$after, "passed")
})

test_that("a review on a model with no price says its cost is not known", {
  skip_if_no_agent()
  local_registries()
  x <- fix4_repo()
  x$put("R/o.R", "oct <- function(x) 8 * x")
  x$put("tests/testthat/test-o.R", "test_that('o', expect_equal(oct(1), 8))")
  x$commit("Add oct()")
  set <- ag_mine_tasks(x$repo, "m")
  reply <- function(messages, params) {
    gr_result(TRUE, "{\"items\":[]}", finish_reason = "stop", usage = list(input = 4000L, output = 500L))
  }
  go <- function(client, model) {
    suppressWarnings(ag_task_set_review(set, x$repo, client = client, model = model))
  }
  hr_register_model("fix4-free", context_window = 128000, max_output = 8000)
  r <- go(hr_backend_client(reply, model = "fix4-free"), "fix4-free")
  expect_identical(r$spent_usd, NA_real_)
  expect_output(print(r), "cost unknown", fixed = TRUE)
  hr_register_model("fix4-priced", context_window = 128000, max_output = 8000, input_usd = 2,
                    output_usd = 8)
  r <- go(hr_backend_client(reply, model = "fix4-priced"), "fix4-priced")
  expect_equal(r$spent_usd, 0.012)
  expect_output(print(r), "0.012 US dollars spent", fixed = TRUE)
  # A mock costs nothing, priced or not.
  expect_identical(go(hr_mock_client(reply), "fix4-free")$spent_usd, 0)
})
