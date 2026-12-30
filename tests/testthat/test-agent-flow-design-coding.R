# test-agent-flow-design-coding.R: designs whose parts are coding agents. The
# models are scripted. It needs git, so it is not in tests/cran-tests.txt.

test_that("a designed loop of coding agents goes on from its own patch", {
  local_registries()
  hr_register_model("design-model", context_window = 50000, max_output = 100, input_usd = 0, output_usd = 1)
  repo <- harnessr:::ag_toy_repo(list(
    "R/a.R" = "f <- function(x) x + 0\n", "R/b.R" = "g <- function(x) x + 0\n", "R/c.R" = "h <- function(x) x + 0\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = "test_that('all', { expect_equal(f(1), 2); expect_equal(g(1), 3); expect_equal(h(1), 4) })\n"))
  edit <- function(path, new) {
    list(reply = "", tool_calls = list(list(id = "c1", name = "edit", arguments = as.character(jsonlite::toJSON(
      list(path = path, old_text = "x + 0", new_text = new), auto_unbox = TRUE)))))
  }
  coder <- function(name, script, ...) {
    ag_step(name, paste(name, "the code."), config = hr_config("automated", repair.rounds = 0), model = "design-model",
            client = hr_script_client(script), ...)
  }
  looks <- character(0)
  look <- hr_mock_client(function(m, p) {
    looks <<- c(looks, m[[2]]$content)
    if (length(looks) == 3L) "Good.\nAPPROVED" else "One file is still wrong."
  })
  parts <- list(write = coder("write", list(edit("R/a.R", "x + 1"), "Did f().")),
                mend = coder("mend", list(edit("R/b.R", "x + 2"), "Did g().", edit("R/c.R", "x + 3"), "Did h()."),
                             start = "patch"),
                review = ag_step("review", "Review the change.", client = look))
  step <- function(name, part, after, ...) {
    utils::modifyList(list(name = name, part = part, job = "Do it well.", after = as.list(after), only_if = "",
                           back_to = "", max_times = 0), list(...))
  }
  design <- list(why = "A review helps.", result = list("mend", "write"), steps = list(
    step("write", "write", character(0)), step("review", "review", "write"),
    step("mend", "mend", c("write", "review"), only_if = "not_approved", back_to = "review", max_times = 3)))
  asked <- character(0)
  cl <- hr_mock_client(function(m, p) {
    asked <<- c(asked, m[[2]]$content)
    as.character(jsonlite::toJSON(design, auto_unbox = TRUE))
  })
  task <- ag_task(repo, "Make f, g and h add one, two and three.", test = "testthat", id = "add",
                  hidden = list("tests/testthat/test-z.R" = "test_that('SECRETCHECK', expect_true(TRUE))\n"))
  got <- ag_flow_design(task, parts, max_usd = 5, client = cl, approve = FALSE)
  expect_identical(got$used, "design")
  expect_match(asked, "- mend: a coding agent that goes on from the patch of the one before it.", fixed = TRUE)
  expect_no_match(asked, "SECRETCHECK", fixed = TRUE)
  expect_length(looks, 3L)
  expect_identical(got$result$status, "passed")
  for (new in c("x + 1", "x + 2", "x + 3")) expect_match(got$result$patch, new, fixed = TRUE)
  expect_gt(got$trace$spent_usd, 0)
  expect_lte(got$trace$spent_usd, 5)
})
