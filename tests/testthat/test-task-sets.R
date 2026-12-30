# test-task-sets.R: task sets are frozen by version, a changed set gets a new
# version, a file changed after writing is refused, the shipped toy set reads
# back, and the reference configuration matches its pin.

tiny_spec <- function(prompt = "Make f() add one.") {
  list(id = "add-one", prompt = prompt, test = "testthat",
       files = list("R/a.R" = "f <- function(x) x\n",
                    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
                    "tests/testthat/test-a.R" = "test_that('f', expect_equal(f(1), 2))\n"))
}

test_that("a changed task set gets a new version", {
  a <- ag_task_set(list(tiny_spec()), "tiny")
  b <- ag_task_set(list(tiny_spec()), "tiny")
  expect_identical(a$version, b$version)
  expect_match(a$version, "^[0-9a-f]{12}$")
  c2 <- ag_task_set(list(tiny_spec("Make f() add one, please.")), "tiny")
  expect_false(identical(a$version, c2$version))
  s <- tiny_spec(); s$files[["R/a.R"]] <- "f <- function(x) x + 0\n"
  expect_false(identical(a$version, ag_task_set(list(s), "tiny")$version))
  # File order does not matter.
  s2 <- tiny_spec(); s2$files <- rev(s2$files)
  expect_identical(a$version, ag_task_set(list(s2), "tiny")$version)
  expect_output(print(a), "version")
})

test_that("a written set reads back, and a file changed after writing is refused", {
  set <- ag_task_set(list(tiny_spec()), "tiny")
  f <- ag_task_set_write(set, withr::local_tempdir())
  expect_match(basename(f), paste0("tiny-", set$version, ".json"), fixed = TRUE)
  back <- ag_task_set_read(f)
  expect_identical(back$version, set$version)
  txt <- readLines(f)
  writeLines(sub("Make f() add one.", "Make f() add two.", txt, fixed = TRUE), f)
  expect_error(ag_task_set_read(f), class = "ag_task_set_changed")
})

test_that("specifications are checked", {
  expect_error(ag_task_set(list(list(id = "a b", prompt = "x", files = list())), "s"),
               class = "gr_bad_setting")
  expect_error(ag_task_set(list(list(id = "a", prompt = "x")), "s"), class = "gr_bad_setting")
  expect_error(ag_task_set(list(tiny_spec(), tiny_spec()), "s"), class = "gr_bad_setting")
  expect_error(ag_task_set(list(tiny_spec()), "bad name"), class = "gr_bad_setting")
  # Text that is not UTF-8 (a Latin-1 fixture) cannot be written as JSON.
  latin <- tiny_spec()
  latin$files[["tests/testthat/fixtures/DESCRIPTION"]] <- "Author: S\xf8ren\n"
  expect_error(ag_task_set(list(latin), "s"), class = "ag_not_utf8")
  # UTF-8 text with characters beyond ASCII is fine and reads back the same.
  utf <- tiny_spec()
  utf$files[["NOTES.md"]] <- "S\u00f8ren\n"
  set <- ag_task_set(list(utf), "s")
  back <- ag_task_set_read(ag_task_set_write(set, withr::local_tempdir()))
  expect_identical(back$specs[[1]]$files[["NOTES.md"]], "S\u00f8ren\n")
})

test_that("a hidden file may be empty, as fixture markers are", {
  skip_if_no_agent()
  t <- ag_task(ag_toy_fix_repo(), "Fix f.", test = "testthat",
               hidden = list("tests/testthat/marker/a" = "", "tests/testthat/test-h.R" = "x\n"))
  expect_identical(t$hidden[["tests/testthat/marker/a"]], "")
  expect_error(ag_task(ag_toy_fix_repo(), "Fix f.", hidden = list("a" = NA_character_)),
               class = "gr_bad_setting")
})

test_that("a specification may keep the files its hidden tests replace", {
  skip_if_no_agent()
  plain <- ag_task_set(list(tiny_spec()), "tiny")
  s <- tiny_spec()
  s$replaced <- "remove"
  # Saying the default changes the set; leaving it out does not.
  expect_false(identical(plain$version, ag_task_set(list(s), "tiny")$version))
  s$replaced <- "keep"
  set <- ag_task_set(list(s), "tiny")
  back <- ag_task_set_read(ag_task_set_write(set, withr::local_tempdir()))
  expect_identical(ag_task_set_tasks(back)[[1]]$replaced, "keep")
  expect_identical(ag_task_set_tasks(plain)[[1]]$replaced, "remove")
  s$replaced <- "drop"
  expect_error(ag_task_set(list(s), "tiny"), class = "gr_bad_setting")
})

test_that("the shipped toy set reads back and makes runnable tasks", {
  skip_if_no_agent()
  set <- ag_task_set_read(system.file("agent-tasks", "toy.json", package = "harnessr"))
  expect_identical(set$name, "toy")
  expect_gte(length(set$specs), 6L)
  tasks <- ag_task_set_tasks(set)
  expect_true(all(vapply(tasks, inherits, logical(1), "ag_task")))
  expect_identical(names(tasks), vapply(set$specs, function(s) s$id, ""))
  # Every toy task fails as shipped: there is something to fix.
  t1 <- tasks[["fix-mean"]]
  sb <- ag_sandbox(t1$repo, kind = "copy")
  on.exit(sb$dispose(), add = TRUE)
  res <- sb$exec(harnessr:::ag_toy_test_argv(sb), parse = "testthat")
  expect_false(identical(res$status, "passed"))
})

test_that("a task on a repository needs the repository", {
  set <- ag_task_set(list(list(id = "mined", prompt = "Fix it.", test = c("true"),
                               repo = TRUE, ref = "HEAD")), "mined")
  expect_error(ag_task_set_tasks(set), class = "gr_bad_setting")
})

test_that("the reference configuration matches its pin", {
  expect_no_warning(ref <- ag_reference_config())
  expect_true(attr(ref, "pinned"))
  pin <- jsonlite::fromJSON(system.file("agent-tasks", "reference-config.json",
                                        package = "harnessr"))
  expect_identical(hr_config_hash(ref), pin$hash)
  arm <- ag_reference_config(repair.rounds = 1)
  expect_false(attr(arm, "pinned"))
})

test_that("a task set file is plain ASCII and reads back to the same text", {
  skip_if_no_agent()
  odd <- "x — y – z -- w --- v é \U0001F600"
  set <- ag_task_set(list(list(id = "t1", prompt = odd, test = "testthat",
                               files = list(`R/a.R` = odd))), "ascii")
  p <- ag_task_set_write(set, withr::local_tempdir())
  bytes <- readBin(p, "raw", file.size(p))
  expect_true(all(as.integer(bytes) < 128L))
  expect_false(any(grepl(" -- ", readLines(p), fixed = TRUE)))
  back <- ag_task_set_read(p)
  expect_identical(back$version, set$version)
  expect_identical(back$specs[[1]]$prompt, odd)
})

test_that("tags travel from a specification to its task, and are checked", {
  s <- tiny_spec(); s$tags <- c("unstated_names", "exact_wording", "unstated_names")
  set <- ag_task_set(list(s), "tiny")
  expect_identical(set$specs[[1]]$tags, c("exact_wording", "unstated_names"))
  # Tags are part of the content, so they change the version.
  expect_false(identical(set$version, ag_task_set(list(tiny_spec()), "tiny")$version))
  back <- ag_task_set_read(ag_task_set_write(set, withr::local_tempdir()))
  expect_identical(back$version, set$version)
  task <- ag_task_set_tasks(back)[[1]]
  expect_identical(task$tags, c("exact_wording", "unstated_names"))
  expect_null(ag_task_set_tasks(ag_task_set(list(tiny_spec()), "tiny"))[[1]]$tags)
  bad <- tiny_spec(); bad$tags <- "has space"
  expect_error(ag_task_set(list(bad), "tiny"), class = "gr_bad_setting")
  expect_error(ag_task(tempdir(), "x", tags = NA_character_), class = "gr_bad_setting")
})

test_that("a task set with no encoding mark on its text keeps the text and version in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  make <- function() {
    s <- tiny_spec()
    s$prompt <- bare
    s$source <- list(note = bare)
    ag_task_set(list(s), "tiny")
  }
  here <- make()
  dir <- withr::local_tempdir()
  back <- withr::with_locale(c(LC_CTYPE = "C"), ag_task_set_read(ag_task_set_write(make(), dir)))
  expect_identical(charToRaw(back$specs[[1]]$prompt), charToRaw(bare))
  expect_identical(charToRaw(back$specs[[1]]$source$note), charToRaw(bare))
  expect_identical(back$version, here$version)
})

test_that("a task specification's field given twice is refused", {
  spec <- list(id = "t", prompt = "a", prompt = "b", files = list("a.R" = "1"))
  expect_error(ag_task_set(list(spec), "s"), "prompt more than once", class = "gr_bad_setting")
})

test_that("text marked as Latin-1 is kept as UTF-8", {
  latin <- function(x) iconv(x, "UTF-8", "latin1")
  word <- "caf\u00e9"
  expect_identical(Encoding(latin(word)), "latin1")
  make <- function(f) {
    s <- tiny_spec(f(word))
    s$files[["NOTES.md"]] <- f("S\u00f8ren\n")
    names(s$files)[[length(s$files)]] <- f("caf\u00e9.md")
    s$source <- list(note = f(word))
    ag_task_set(list(s), "tiny")
  }
  utf <- make(enc2utf8)
  set <- make(latin)
  expect_identical(set$version, utf$version)
  expect_identical(charToRaw(set$specs[[1]]$prompt), charToRaw(word))
  expect_identical(Encoding(set$specs[[1]]$prompt), "UTF-8")
  back <- ag_task_set_read(ag_task_set_write(set, withr::local_tempdir()))
  expect_identical(back$version, set$version)
  expect_identical(back$specs[[1]]$source$note, word)
  # The same byte with no mark is still refused: nothing says what it is.
  bare <- tiny_spec()
  bare$source <- list(note = "caf\xe9")
  expect_error(ag_task_set(list(bare), "tiny"), class = "ag_not_utf8")
})
