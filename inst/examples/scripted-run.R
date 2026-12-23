# A small repository and an offline model for the coding agent's examples.
#
#   source(system.file("examples", "scripted-run.R", package = "harnessr"))
#
# It needs git and testthat, sends nothing and writes only under tempdir().
# It defines:
#   repo                  a git repository with one function and a test that fails
#   git()                 runs git in that repository
#   task                  the task: make the test pass
#   scripted_model(runs)  an offline client that does the task in each run

repo <- tempfile("repo-")
dir.create(file.path(repo, "R"), recursive = TRUE)
dir.create(file.path(repo, "tests", "testthat"), recursive = TRUE)
writeLines(c("Package: tiny", "Title: Tiny", "Version: 0.0.1"), file.path(repo, "DESCRIPTION"))
writeLines("export(f)", file.path(repo, "NAMESPACE"))
writeLines("f <- function(x) x + 0", file.path(repo, "R", "a.R"))
writeLines("for (f in list.files('../../R', full.names = TRUE)) source(f)",
           file.path(repo, "tests", "testthat", "helper-load.R"))
writeLines("test_that('f adds one', expect_equal(f(1), 2))",
           file.path(repo, "tests", "testthat", "test-a.R"))

git <- function(...) {
  args <- c("-C", repo, "-c", "user.name=you", "-c", "user.email=you@example.org",
            "-c", "commit.gpgsign=false", ...)
  invisible(system2("git", shQuote(args), stdout = FALSE, stderr = FALSE))
}
git("init", "--quiet")
git("add", "-A")
git("commit", "--quiet", "--no-verify", "-m", "start")

task <- harnessr::ag_task(repo, "Make f() add one to its argument.",
                          test = "testthat", id = "add-one")

# A model that plays the same three turns in each run: view the file, edit it,
# then reply with no tool call. `runs` is how many runs it can serve.
scripted_model <- function(runs = 1) {
  call <- function(id, name, ...) {
    list(id = id, name = name,
         arguments = jsonlite::toJSON(list(...), auto_unbox = TRUE))
  }
  harnessr::hr_script_client(rep(list(
    list(reply = "", tool_calls = list(call("c1", "view", path = "R/a.R"))),
    list(reply = "", tool_calls = list(call("c2", "edit", path = "R/a.R",
                                            old_text = "x + 0", new_text = "x + 1"))),
    "I changed f() to add one."), runs))
}
