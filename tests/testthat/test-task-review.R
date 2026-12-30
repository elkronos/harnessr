# test-task-review.R: ag_task_set_review() finds what a task's hidden tests
# need that its prompt never states. The model review uses a mock client;
# no real model is called.

review_spec <- function(prompt = "Let f() multiply its result.\n\nMake this change in the code under R/. Tests you cannot see check it when you finish.") {
  repo <- harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n"))
  sol <- paste(
    "diff --git a/R/a.R b/R/a.R",
    "--- a/R/a.R",
    "+++ b/R/a.R",
    "@@ -1 +1,2 @@",
    "-f <- function(x) x",
    "+f <- function(x, scale = 1) x * scale",
    "+g <- function(y) y",
    "", sep = "\n")
  test <- paste("test_that('s', {",
                "  expect_equal(f(2, scale = 3), 6)",
                "  h <- pkg:::g",
                "  expect_equal(g(1), 1)",
                "})", sep = "\n")
  list(repo = repo, spec = list(id = "scale", prompt = prompt, test = "testthat",
                                ref = "HEAD", repo = TRUE,
                                hidden = list("tests/testthat/test-s.R" = test),
                                source = list(commit = "x", subject = "s", solution = sol)))
}

test_that("the interface check finds new names the prompt does not state", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  set <- ag_task_set(list(x$spec), "rv")
  r <- ag_task_set_review(set, x$repo)
  expect_s3_class(r, "ag_task_review")
  expect_identical(r$review$unstated, "g(); f(scale = )")
  expect_true(is.na(r$review$model_findings))
  expect_identical(r$review$tags, "unstated_names")
  # Report only: the set is unchanged.
  expect_identical(r$set$version, set$version)
  expect_output(print(r), "1 with unstated names")
  # A prompt that names them has nothing unstated.
  y <- review_spec("Add g(), and an argument scale to f().")
  r2 <- ag_task_set_review(ag_task_set(list(y$spec), "rv"), y$repo)
  expect_identical(r2$review$unstated, "")
  # A name counts as stated only as a whole word.
  z <- review_spec("Change f() to grow.")
  r3 <- ag_task_set_review(ag_task_set(list(z$spec), "rv"), z$repo)
  expect_identical(r3$review$unstated, "g(); f(scale = )")
})

test_that("apply tags the task, or states the names in its prompt", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  set <- ag_task_set(list(x$spec), "rv")
  tagged <- ag_task_set_review(set, x$repo, apply = "tag")$set$specs[[1]]
  expect_identical(tagged$tags, "unstated_names")
  expect_identical(tagged$prompt, x$spec$prompt)
  stated <- ag_task_set_review(set, x$repo, apply = "state")$set$specs[[1]]
  expect_null(stated$tags)
  expect_match(stated$prompt, paste0("use them exactly: the function `g()`; the argument ",
                                     "`scale` of `f()`.\n\nMake this change"), fixed = TRUE)
  # Stated once, the check finds nothing more to state.
  again <- ag_task_set_review(ag_task_set(list(stated), "rv"), x$repo)
  expect_identical(again$review$unstated, "")
})

test_that("the model review lists more, tags it, and never changes a prompt", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  seen <- NULL
  cl <- hr_mock_client(function(messages, params) {
    seen <<- paste(vapply(messages, function(m) m$content, ""), collapse = "\n")
    '{"items": [{"kind": "wording", "detail": "the warning must read exactly \\"scaled\\""}]}'
  })
  r <- ag_task_set_review(ag_task_set(list(x$spec), "rv"), x$repo, apply = "state",
                          client = cl, model = "mock-model")
  expect_match(seen, "Already found, do not list again: g(), f(scale = )", fixed = TRUE)
  expect_match(seen, "expect_equal(g(1), 1)", fixed = TRUE)
  expect_identical(r$review$model_findings,
                   "wording: the warning must read exactly \"scaled\"")
  expect_identical(r$set$specs[[1]]$tags, "exact_wording")
  expect_false(grepl("scaled", r$set$specs[[1]]$prompt, fixed = TRUE))
  # A reply of the wrong shape is no finding.
  bad <- hr_mock_client(function(messages, params) '{"items": [{"kind": "other"}]}')
  r2 <- ag_task_set_review(ag_task_set(list(x$spec), "rv"), x$repo, client = bad,
                           model = "mock-model")
  expect_identical(r2$review$model_findings, "")
  expect_true(is.na(r2$review$review_error))
  # A failed call is no review, said so, and never "nothing found".
  down <- hr_mock_client(function(messages, params) stop("service unavailable"))
  r3 <- ag_task_set_review(ag_task_set(list(x$spec), "rv"), x$repo, client = down,
                           model = "mock-model")
  expect_true(is.na(r3$review$model_findings))
  expect_match(r3$review$review_error, "^the call failed")
  expect_output(print(r3), "1 review call(s) failed", fixed = TRUE)
})

test_that("arguments are checked, and toy tasks are skipped", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  set <- ag_task_set(list(x$spec), "rv")
  expect_error(ag_task_set_review(set, x$repo, client = hr_mock_client(function(m, p) "{}")),
               class = "gr_bad_setting")
  expect_error(ag_task_set_review(set, x$repo, max_usd = 0), class = "gr_bad_setting")
  expect_error(ag_task_set_review(list(), x$repo), class = "gr_bad_setting")
  toy <- ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
  r <- ag_task_set_review(toy, x$repo)
  expect_true(all(r$review$unstated == ""))
})

test_that("an unavailable commit leaves the task interface unchecked", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  x$spec$ref <- "unavailable-commit"
  r <- ag_task_set_review(ag_task_set(list(x$spec), "rv"), x$repo)
  expect_false(r$review$interface_checked)
  expect_output(print(r), "1 without an interface check")
})

test_that("a task whose request the secret guard holds back is an error in its row", {
  key <- "sk-toy-0123456789abcdefghij"
  withr::local_envvar(TOY_API_KEY = key)
  old <- hr_options(secret_guard = TRUE)
  on.exit(hr_options(old), add = TRUE)
  specs <- lapply(1:3, function(i) {
    list(id = paste0("t", i), test = "testthat", ref = "HEAD", repo = TRUE,
         prompt = if (i == 2L) paste("Use", key) else "Make f() add one.",
         hidden = list("tests/testthat/test-s.R" = "test_that('s', expect_equal(f(1), 2))"))
  })
  repo <- tempfile("repo")
  dir.create(repo)
  on.exit(unlink(repo, recursive = TRUE, expand = FALSE), add = TRUE)
  sent <- character(0)
  cl <- hr_mock_client(function(messages, params) {
    sent <<- c(sent, paste(vapply(messages, function(m) m$content, ""), collapse = "\n"))
    '{"items": [{"kind": "wording", "detail": "an exact warning"}]}'
  })
  r <- ag_task_set_review(ag_task_set(specs, "rv"), repo, client = cl, model = "mock-model")
  expect_identical(r$review$model_findings,
                   c("wording: an exact warning", NA, "wording: an exact warning"))
  expect_identical(is.na(r$review$review_error), c(TRUE, FALSE, TRUE))
  expect_match(r$review$review_error[2], "TOY_API_KEY", fixed = TRUE)
  expect_false(grepl(key, r$review$review_error[2], fixed = TRUE))
  expect_true(is.na(r$review$tests_chars_sent[2]))
  expect_length(sent, 2L)
  expect_false(any(grepl(key, sent, fixed = TRUE)))
  expect_output(print(r), "1 review call(s) failed", fixed = TRUE)
})

test_that("a review with a limit below the session's reserve is asked for", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 2)
  x <- review_spec()
  cl <- hr_mock_client(function(m, p) "{\"items\": []}")
  r <- ag_task_set_review(ag_task_set(list(x$spec), "rv"), x$repo, client = cl, model = "mock-model", max_usd = 1)
  expect_s3_class(r, "ag_task_review")
  expect_length(cl$calls(), 1L)
})

test_that("a task set is reviewed the same from a folder inside its repository", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  r <- ag_task_set_review(ag_task_set(list(x$spec), "rv"), file.path(x$repo, "R"))
  expect_true(r$review$interface_checked)
  expect_identical(r$review$unstated, "g(); f(scale = )")
})

test_that("the interface check sees a new function passed by name, and a new operator", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  x$spec$source$solution <- paste(
    "diff --git a/R/a.R b/R/a.R", "--- a/R/a.R", "+++ b/R/a.R", "@@ -1 +1,8 @@", " f <- function(x) x",
    "+newfn <- function(y) y", "+`%plus%` <- function(a, b) a + b", "+local_one <- function() 1",
    "+arg_one <- function() 1", "+field_one <- function() 1", "+loop_one <- function() 1",
    "+other <- function() 1", "", sep = "\n")
  x$spec$hidden <- list("tests/testthat/test-s.R" = paste(
    "test_that('s', {", "  sapply(1:3, newfn)", "  1 %plus% 2", "  other()",
    # Names the test makes itself, and the fields of a list, are not the package's.
    "  local_one <- 1", "  print(local_one)", "  (function(arg_one) arg_one)(1)",
    "  for (loop_one in 1:2) print(loop_one)", "  print(list(1)$field_one)", "})", sep = "\n"))
  set <- ag_task_set(list(x$spec), "rv")
  expect_identical(ag_task_set_review(set, x$repo)$review$unstated, "%plus%; newfn(); other()")
  stated <- ag_task_set_review(set, x$repo, apply = "state")$set
  expect_match(stated$specs[[1]]$prompt, "the functions `%plus%`, `newfn()`, `other()`", fixed = TRUE)
  expect_identical(ag_task_set_review(stated, x$repo)$review$unstated, "")
})

test_that("a review that was not sent says which limit held it back", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  specs <- lapply(c("a", "b"), function(id) utils::modifyList(x$spec, list(id = id)))
  set <- ag_task_set(specs, "rv")
  cl <- hr_mock_client(function(messages, params) '{"items": []}')
  local({
    old <- hr_options(allowed_models = "other")
    on.exit(hr_options(old))
    r <- ag_task_set_review(set, x$repo, client = cl, model = "mock-model")
    expect_true(r$stopped)
    expect_match(r$review$review_error, "^not sent: .*mock-model")
    expect_no_match(r$review$review_error, "cap was reached")
    out <- paste(capture.output(print(r)), collapse = "\n")
    expect_match(out, "allowed", fixed = TRUE)
    expect_no_match(out, "The cap stopped", fixed = TRUE)
  })
  # The cap itself is named as before.
  local_registries()
  hr_register_model("review-priced", context_window = 100000, max_output = 5000, input_usd = 1, output_usd = 10)
  r <- ag_task_set_review(set, x$repo, client = cl, model = "review-priced", max_usd = 1e-6)
  expect_identical(r$review$review_error, rep("not sent: the cap was reached", 2))
  expect_output(print(r), "The cap stopped the model review before every task was read.", fixed = TRUE)
})

test_that("a name stated in the prompt takes the tag that said it was missing off", {
  skip_if_not(nzchar(Sys.which("git")))
  x <- review_spec()
  review <- function(tags, prompt = x$spec$prompt, reply = NULL, apply = "state") {
    spec <- x$spec
    spec$prompt <- prompt
    spec$tags <- tags
    client <- if (!is.null(reply)) hr_mock_client(function(messages, params) reply)
    ag_task_set_review(ag_task_set(list(spec), "rv"), x$repo, apply = apply, client = client,
                       model = "mock-model")$set$specs[[1]]$tags
  }
  none <- '{"items": []}'
  name <- '{"items": [{"kind": "name", "detail": "h()"}]}'
  expect_null(review("unstated_names"))
  expect_identical(as.character(review(c("mine", "unstated_names"))), "mine")
  expect_null(review("unstated_names", reply = none))
  expect_identical(as.character(review("unstated_names", reply = name)), "unstated_names")
  # With nothing to state, the tag goes when a model finds no name either.
  said <- "Add g(), and an argument scale to f()."
  expect_identical(as.character(review("unstated_names", said)), "unstated_names")
  expect_null(review("unstated_names", said, none))
  expect_identical(as.character(review("unstated_names", apply = "none")), "unstated_names")
})
