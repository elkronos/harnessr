# Area: the agent sandbox (R/agent-sandbox.R). A file written or removed
# through an absolute or alias spelling of its path ("/work/R/a.R", the
# workspace folder's own full name, "./R/a.R") is marked for the container's
# file-sync wait under its one name relative to the root, with its real md5.

alias_sandbox <- function() {
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- 1\n", "R/b.R" = "g <- 1\n")),
                   kind = "copy")
  # As sandbox_container() does: the folder commands run in inside a container.
  sb$aliases <- c(sb$aliases, "/work")
  sb
}

test_that("a write through an alias path is marked by its relative name and md5", {
  skip_if_no_agent()
  sb <- alias_sandbox()
  on.exit(sb$dispose(), add = TRUE)
  md5 <- function(rel) unname(tools::md5sum(file.path(sb$root, rel)))

  sb$write("/work/R/a.R", "f <- 2\n")
  expect_identical(sb$pending, c("R/a.R" = md5("R/a.R")))
  expect_true(nzchar(sb$pending[["R/a.R"]]))

  # The same file by its full name here and by a dotted name: one mark.
  sb$write(file.path(sb$root, "R/a.R"), "f <- 3\n")
  sb$write("./R//a.R", "f <- 4\n")
  expect_identical(sb$pending, c("R/a.R" = md5("R/a.R")))

  # A new file in a new folder, by alias.
  sb$write("/work/inst/new.txt", "x\n")
  expect_identical(sb$pending[["inst/new.txt"]], md5("inst/new.txt"))

  # The container's wait checks the file where the container has it.
  w <- harnessr:::sandbox_container_sync(c("true"), sb$pending)
  expect_match(w[3], paste0("(md5sum < 'R/a.R') 2>/dev/null | cut -c1-32)\" = ", md5("R/a.R"), " ]"), fixed = TRUE)
  expect_false(grepl("! -e", w[3], fixed = TRUE))
  expect_false(grepl("/work", w[3], fixed = TRUE))
})

test_that("a removal through an alias path is marked by its relative name", {
  skip_if_no_agent()
  sb <- alias_sandbox()
  on.exit(sb$dispose(), add = TRUE)
  sb$remove(c("/work/R/a.R", file.path(sb$root, "R/b.R")))
  expect_false(file.exists(file.path(sb$root, "R/a.R")))
  expect_false(file.exists(file.path(sb$root, "R/b.R")))
  expect_identical(sb$pending, c("R/a.R" = "", "R/b.R" = ""))
  # Naming the workspace itself removes nothing and marks nothing.
  sb$pending <- character(0)
  sb$remove("/work")
  expect_true(dir.exists(sb$root))
  expect_identical(sb$pending, character(0))
})

test_that("a relative path is marked as before, and an escaping path still refused", {
  skip_if_no_agent()
  sb <- alias_sandbox()
  on.exit(sb$dispose(), add = TRUE)
  expect_identical(sb$write("R/a.R", "f <- 5\n"), "R/a.R")
  expect_identical(sb$pending, c("R/a.R" = unname(tools::md5sum(file.path(sb$root, "R/a.R")))))
  expect_error(sb$write("/work/../x.R", "x"), class = "ag_path_escape")
  expect_error(sb$remove("/etc/hosts"), class = "ag_path_escape")
})

test_that("removing a folder inside the workspace removes nothing and marks nothing", {
  skip_if_no_agent()
  sb <- alias_sandbox()
  on.exit(sb$dispose(), add = TRUE)
  # unlink() without recursive leaves a folder alone, so a removed mark would
  # be false: the container's wait for "[ ! -e 'R' ]" could never pass.
  sb$remove("/work/R")
  expect_true(dir.exists(file.path(sb$root, "R")))
  expect_identical(sb$pending, character(0))
  sb$remove(c("R", "./R/", file.path(sb$root, "R")))
  expect_true(file.exists(file.path(sb$root, "R/a.R")))
  expect_identical(sb$pending, character(0))
  # A file next to a folder in one call: only the file is removed and marked.
  sb$remove(c("/work/R", "/work/R/a.R"))
  expect_true(dir.exists(file.path(sb$root, "R")))
  expect_false(file.exists(file.path(sb$root, "R/a.R")))
  expect_identical(sb$pending, c("R/a.R" = ""))
  # A name that was never there is still marked as absent, as before.
  sb$remove("/work/nope/none.R")
  expect_identical(sb$pending[["nope/none.R"]], "")
})
