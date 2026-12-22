# test-agent-seatbelt.R: the macOS seatbelt sandbox. macOS only; the escape
# tests are the ones the copy and container sandboxes answer.

skip_if_no_seatbelt <- function() {
  skip_if(!harnessr:::seatbelt_available(), "needs macOS and sandbox-exec")
  skip_if(!nzchar(Sys.which("git")), "needs git")
}

test_that("the profile denies the network and writes outside its folders", {
  p <- ag_seatbelt_profile(c("/tmp/a b", "/tmp/c\"d"), deny_read = "/tmp/secret")
  expect_match(p, "(deny network*)", fixed = TRUE)
  expect_match(p, "(deny file-write*)", fixed = TRUE)
  expect_match(p, "(subpath \"/tmp/a b\")", fixed = TRUE)
  expect_match(p, "(subpath \"/tmp/c\\\"d\")", fixed = TRUE)
  expect_match(p, "(deny file-read*\n  (subpath \"/tmp/secret\"))", fixed = TRUE)
  expect_error(ag_seatbelt_profile(character(0)), class = "gr_bad_setting")
  expect_false(grepl("deny file-read", ag_seatbelt_profile("/tmp", deny_read = character(0))))
})

test_that("commands run in the workspace and cannot write outside it", {
  skip_if_no_seatbelt()
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function() 1\n"))
  secret <- tempfile("secret-")
  writeLines("do not read", secret)
  sb <- ag_sandbox(repo, kind = "seatbelt", deny_read = secret)
  on.exit({
    sb$dispose()
    unlink(c(repo, secret), recursive = TRUE)
  })
  expect_identical(sb$kind, "seatbelt")
  expect_false(sb$isolates)
  sh <- Sys.which("sh")
  res <- sb$exec(c(sh, "-c", "echo hi > made.txt && cat made.txt"))
  expect_identical(res$exit, 0L)
  expect_true(file.exists(file.path(sb$root, "made.txt")))
  expect_match(sb$diff(), "made.txt")
  outside <- file.path(dirname(sb$root), "outside.txt")
  res <- sb$exec(c(sh, "-c", sprintf("echo x > '%s'", outside)))
  expect_false(identical(res$exit, 0L))
  expect_false(file.exists(outside))
  res <- sb$exec(c(sh, "-c", sprintf("echo x > '%s'", file.path(sb$base_dir, "planted"))))
  expect_false(file.exists(file.path(sb$base_dir, "planted")))
  res <- sb$exec(c(sh, "-c", sprintf("cat '%s'", secret)))
  expect_false(grepl("do not read", res$stdout))
  res <- sb$exec(c(file.path(R.home("bin"), "Rscript"), "-e",
                   "s <- try(serverSocket(47123L), silent = TRUE); cat(class(s)[1])"))
  expect_match(res$stdout, "try-error")
  res <- sb$exec(c(file.path(R.home("bin"), "Rscript"), "-e",
                   "f <- tempfile(); writeLines('a', f); cat(file.exists(f))"))
  expect_match(res$stdout, "TRUE")
})

test_that("the seatbelt sandbox passes the sandbox kind's rules, and is not for real models", {
  skip_if_no_seatbelt()
  res <- harnessr:::check_kind("sandbox", "seatbelt")
  expect_true(all(res$ok[!is.na(res$ok)]))
  mods <- hr_modules("sandbox")
  expect_true("seatbelt" %in% mods$name)
  repo <- harnessr:::ag_toy_repo(list("a.txt" = "a\n"))
  on.exit(unlink(repo, recursive = TRUE))
  real <- hr_client(model = "claude-sonnet-5-5", api = "messages", api_key = "sk-test-not-real")
  expect_error(ag_run(ag_task(repo, "Do it."), real, hr_config("automated"), sandbox = "seatbelt"),
               class = "ag_unsafe")
})
