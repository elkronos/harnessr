# test-verifier-kind.R: a verifier a person registers beside the tests. It can
# turn a pass down when verifier.kind names it, and only advises under
# verifier.extra. In neither place can it turn failed tests into a pass.

local_verifier <- function(name, fn, env = parent.frame()) {
  old <- harnessr:::hr_state$verifiers
  hr_register("verifier", name, fn)
  withr::defer(assign("verifiers", old, envir = harnessr:::hr_state), envir = env)
}
verifier_task <- function() ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
verifier_run <- function(client, ..., env = parent.frame()) {
  ag_run(verifier_task(), client, hr_config("laptop", repair.rounds = 0, ...), model = "mock-model",
         run_dir = file.path(withr::local_tempdir(.local_envir = env), "run"), sandbox = "copy")
}
gives_up <- function() hr_mock_client("I could not do it.")

test_that("a verifier that passes everything never turns failed tests into a pass", {
  skip_if_no_agent()
  asked <- 0L
  local_verifier("yes_man", function(candidate, ctx) {
    asked <<- asked + 1L
    hr_verdict("passed", "looks fine")
  })
  res <- verifier_run(gives_up(), verifier.kind = "yes_man", guards.empty_patch = FALSE)
  expect_identical(res$status, "failed")
  # Failed tests are not even put to it.
  expect_identical(asked, 0L)
  res <- verifier_run(gives_up(), verifier.extra = "yes_man", guards.empty_patch = FALSE)
  expect_identical(res$status, "failed")
  expect_identical(res$verdicts[[1]]$status, "passed")
})

test_that("verifier.kind can turn a pass down, and verifier.extra cannot", {
  skip_if_no_agent()
  seen <- NULL
  local_verifier("no_man", function(candidate, ctx) {
    seen <<- candidate
    hr_verdict("failed", "I do not like it")
  })
  res <- verifier_run(ag_hook_client(ag_fix_script()), verifier.kind = "no_man")
  expect_identical(res$status, "failed")
  expect_match(res$rounds[[1]]$detail, "The tests passed, and the verifier 'no_man' did not")
  expect_match(seen$patch, "diff --git", fixed = TRUE)
  expect_identical(seen$task, "Make f add one.")

  res <- verifier_run(ag_hook_client(ag_fix_script()), verifier.extra = "no_man")
  expect_identical(res$status, "passed")
  expect_identical(res$verdicts, list(list(verifier = "no_man", status = "failed",
                                           detail = "I do not like it")))
  expect_output(print(res), "no_man (advice only): failed", fixed = TRUE)
  expect_true(any(grepl("verifier:no_man", readLines(file.path(res$run_dir, "trace.json")))))
})

test_that("a verifier that breaks is an error in its own verdict, not a crash", {
  skip_if_no_agent()
  local_verifier("broken", function(candidate, ctx) stop("no such model"))
  res <- verifier_run(ag_hook_client(ag_fix_script()), verifier.extra = "broken")
  expect_identical(res$status, "passed")
  expect_identical(res$verdicts[[1]]$status, "error")
  expect_match(res$verdicts[[1]]$detail, "no such model")
})

test_that("only verifiers a person registered can be named, and no model may name one", {
  for (n in c("nope", "quote", "entailment")) {
    expect_error(hr_config("laptop", verifier.kind = n), class = "gr_bad_setting")
    expect_error(hr_config("laptop", verifier.extra = n), class = "gr_bad_setting")
  }
  expect_identical(hr_config("laptop")$values$verifier.kind, "tests")
  local_verifier("mine", function(candidate, ctx) hr_verdict("passed"))
  cfg <- hr_config("laptop", verifier.kind = "mine", verifier.extra = "mine")
  expect_false(identical(hr_config_hash(cfg), hr_config_hash(hr_config("laptop"))))
  # A configuration read in a session that lacks the verifier is refused at
  # the start, before anything is spent.
  assign("verifiers", harnessr:::hr_state$verifiers[c("tests", "quote", "entailment")],
         envir = harnessr:::hr_state)
  expect_error(harnessr:::ag_preflight(hr_mock_client("x"), cfg, "copy"), "not registered",
               class = "gr_bad_setting")
})
