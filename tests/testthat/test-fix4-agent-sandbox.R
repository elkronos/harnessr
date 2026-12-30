# test-fix4-agent-sandbox.R: defects a fourth review found in the sandbox, the
# file tools, prompt sets and run files.

f4_tool <- function(sb, name, ..., raw = NULL) {
  harnessr:::ag_tool_run(
    list(id = "1", name = name, arguments = raw %||% as.character(
      jsonlite::toJSON(list(...), auto_unbox = TRUE))),
    list(sandbox = sb, tools = harnessr:::ag_tool_defs(), timeout = 60,
         test_argv = harnessr:::ag_toy_test_argv(sb)))
}
f4_links <- function() {
  if (.Platform$OS.type == "windows") testthat::skip("no symbolic links by default")
}

test_that("an edited script stays executable", {
  skip_if_no_agent()
  f4_links()
  repo <- ag_toy_fix_repo(list("go.sh" = "echo old\n"))
  Sys.chmod(file.path(repo, "go.sh"), "755")
  git <- function(...) harnessr:::ag_git(c("-C", repo, "-c", "user.name=a", "-c", "user.email=a@b", ...))
  git("add", "-A")
  git("commit", "--quiet", "--no-verify", "-m", "mode")
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose())
  mode <- file.mode(file.path(sb$root, "go.sh"))
  sb$write("go.sh", sb$read("go.sh"))
  expect_identical(sb$diff(), "")
  expect_true(f4_tool(sb, "edit", path = "go.sh", old_text = "old", new_text = "new")$ok)
  expect_identical(file.mode(file.path(sb$root, "go.sh")), mode)
  expect_identical(file.access(file.path(sb$root, "go.sh"), 1L)[[1]], 0L)
  expect_no_match(sb$diff(), "mode 100")
})

test_that("search takes every spelling of a path that view takes", {
  skip_if_no_agent()
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose())
  for (p in c("R", "R/", "./R", "R/./a.R", "R//a.R", ".", "./", "/", "", sb$root,
              file.path(sb$root, "R"), file.path(sb$root, "R/a.R"))) {
    expect_match(f4_tool(sb, "search", pattern = "function", path = p)$text, "^R/a.R:1:", label = p)
  }
  for (p in c("nope", "R/nope.R")) {
    o <- f4_tool(sb, "search", pattern = "function", path = p)
    expect_false(o$ok, label = p)
    expect_identical(o$kind, "no_file", label = p)
  }
})

test_that("an edit through a link changes the file it leads to, and the policy judges that file", {
  skip_if_no_agent()
  f4_links()
  sb <- ag_sandbox(ag_toy_fix_repo(list("doc.md" = "hello\n", "DESCRIPTION" = "Package: x\n")))
  on.exit(sb$dispose())
  file.symlink("doc.md", file.path(sb$root, "link.md"))
  file.symlink("DESCRIPTION", file.path(sb$root, "meta.txt"))
  file.symlink("tests", file.path(sb$root, "checks"))
  sb$pending <- character(0)
  expect_true(f4_tool(sb, "edit", path = "link.md", old_text = "hello", new_text = "bye")$ok)
  expect_identical(Sys.readlink(file.path(sb$root, "link.md")), "doc.md")
  expect_identical(sb$read("doc.md"), "bye\n")
  # The file that changed is the one a container waits for.
  expect_identical(names(sb$pending), "doc.md")
  rule <- function(name, path, pol = ag_policy()) {
    ag_policy_check(pol, list(name = name, arguments = list(path = path)),
                    list(sandbox = sb, root = sb$root))$rule
  }
  expect_identical(rule("edit", "meta.txt"), "protected_path")
  expect_identical(rule("edit", "checks/testthat/test-a.R"), "protected_path")
  expect_identical(rule("create", "checks/testthat/new.R"), "protected_path")
  expect_identical(rule("create", "checks/testthat/helper.R", ag_policy(new_tests = TRUE)),
                   "protected_path")
  expect_identical(rule("edit", "link.md"), "default_allow")
  expect_identical(rule("create", "new/dir/x.R"), "default_allow")
  # The harness's own writes still replace a link.
  sb$write("link.md", "file\n")
  expect_identical(Sys.readlink(file.path(sb$root, "link.md")), "")
  expect_identical(sb$read("doc.md"), "bye\n")
})

test_that("a workspace git archive altered is announced", {
  skip_if_no_agent()
  repo <- ag_toy_fix_repo(list(".gitattributes" = "tests export-ignore\nv.txt export-subst\n",
                               "v.txt" = "$Format:%H$\nold\n"))
  expect_warning(sb <- ag_sandbox(repo), "Left out \\(export-ignore\\): tests/.*Changed .*v\\.txt",
                 class = "ag_altered_workspace")
  sb$dispose()
  expect_no_warning(sb <- ag_sandbox(ag_toy_fix_repo(list("v.txt" = "$Format:%H$\n"))))
  sb$dispose()
})

test_that("a link a test leaves behind is cleaned up and does not end the run", {
  skip_if_no_agent()
  f4_links()
  out <- tempfile("f4-out-")
  dir.create(out)
  writeLines("mine", file.path(out, "keep.txt"))
  sb <- ag_sandbox(ag_toy_fix_repo())
  on.exit(sb$dispose())
  harnessr:::ag_exec_tidy(sb, {
    file.symlink("/no/such", file.path(sb$root, "dangling"))
    file.symlink(out, file.path(sb$root, "outside"))
    writeLines("x", file.path(sb$root, "plain.txt"))
  })
  expect_identical(list.files(sb$root), c("R", "tests"))
  expect_true(file.exists(file.path(out, "keep.txt")))
})

test_that("a folder of tests replaced by a link is put back", {
  skip_if_no_agent()
  f4_links()
  sb <- ag_sandbox(ag_toy_fix_repo(list(".gitignore" = "*.dat\n", "tests/testthat/k.dat" = "k\n",
                                        "tests/one" = "1\n")))
  on.exit(sb$dispose())
  file.rename(file.path(sb$root, "tests"), file.path(sb$root, "t"))
  file.symlink("t", file.path(sb$root, "tests"))
  sb$restore(sb$changed("tests/"))
  expect_identical(Sys.readlink(file.path(sb$root, "tests")), "")
  expect_identical(NROW(sb$changed("tests/")), 0L)
  # And a file that became a folder.
  unlink(file.path(sb$root, "tests/one"))
  dir.create(file.path(sb$root, "tests/one"))
  writeLines("x", file.path(sb$root, "tests/one/new.R"))
  sb$restore(sb$changed("tests/"))
  expect_identical(sb$read("tests/one"), "1\n")
  expect_identical(NROW(sb$changed("tests/")), 0L)
})

test_that("a folder whose name is a pattern deletes only itself", {
  skip_if_no_agent()
  home <- withr::local_tempdir()
  dir.create(file.path(home, "box2"))
  writeLines("mine", file.path(home, "box2", "base.tar"))
  sb <- ag_sandbox(ag_toy_fix_repo(), dir = file.path(home, "box[2]"))
  expect_false(file.exists(file.path(home, "box[2]", "base.tar")))
  expect_true(file.exists(file.path(home, "box2", "base.tar")))
  dir.create(file.path(sb$root, "out1"))
  sb$write("out1/keep.txt", "x")
  harnessr:::ag_exec_tidy(sb, {
    dir.create(file.path(sb$root, "out[1]"))
    writeLines("x", file.path(sb$root, "out[1]", "left.txt"))
  })
  expect_true(sb$exists("out1/keep.txt"))
  expect_false(dir.exists(file.path(sb$root, "out[1]")))
  sb$dispose()
  expect_identical(list.files(home), "box2")
  expect_true(file.exists(file.path(home, "box2", "base.tar")))
  # Every unlink() in the sandbox and the tools takes names, not patterns.
  ns <- asNamespace("harnessr")
  loose <- function(e) {
    if (is.function(e)) return(loose(body(e)))
    if (!is.call(e)) return(FALSE)
    if (identical(e[[1]], quote(unlink)) && !identical(e$expand, FALSE)) return(TRUE)
    any(vapply(as.list(e), function(x) !missing(x) && (is.call(x) || is.function(x)) && loose(x), NA))
  }
  fns <- c(grep("^sandbox_", ls(ns), value = TRUE), "ag_git", "ag_git_z", "ag_exec_tidy", "ag_unlink")
  bad <- fns[vapply(fns, function(n) is.function(ns[[n]]) && loose(ns[[n]]), NA)]
  expect_identical(bad, character(0))
})

test_that("a prompt text with a stray percent sign is refused", {
  set <- function(text) ag_prompt_set(paste0("f4-", sample(1e9, 1)), list(repeated = text))
  for (bad in c("Stop: 100%.", "100% of %d calls", "Called %s times.", "%d and %d", "None.", "100%% sure")) {
    expect_error(set(bad), class = "gr_bad_setting", label = bad)
  }
  expect_match(sprintf(set("Same call %d times, 100%% alike.")$repeated, 3L), "3 times, 100% alike")
})

test_that("numbers for docker and the model keep a decimal point", {
  withr::local_options(OutDec = ",")
  argv <- harnessr:::sandbox_container_argv("docker", "img", "/w", "4g", "ls", cpus = 1.5)
  expect_identical(argv[which(argv == "--cpus") + 1L], "1.5")
  tool <- harnessr:::ag_set_parameter_tool(list(context.trigger_fraction = c(0.5, 0.8)))
  expect_match(paste(unlist(tool), collapse = " "), "0.5 to 0.8", fixed = TRUE)
})

test_that("a run file with test_parse and no test has no test", {
  skip_if_no_agent()
  dir <- withr::local_tempdir()
  f <- file.path(dir, "run.json")
  writeLines(as.character(jsonlite::toJSON(list(
    repo = ag_toy_fix_repo(), prompt = "Look.", test_parse = "exit", offline = TRUE, run_dir = "out"),
    auto_unbox = TRUE)), f)
  res <- ag_run_file(f)
  expect_identical(res$status, "submitted")
})

test_that("the user's own git attributes do not change a sandbox's diff", {
  home <- withr::local_tempdir()
  dir.create(file.path(home, "git"))
  writeLines("*.txt text", file.path(home, "git", "attributes"))
  withr::local_envvar(XDG_CONFIG_HOME = home)
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("a.txt" = "one\ntwo\n")))
  on.exit(sb$dispose(), add = TRUE)
  writeBin(charToRaw("one\r\ntwo\r\n"), file.path(sb$root, "a.txt"))
  expect_match(sb$diff(), "+one\r", fixed = TRUE)
})

test_that("a patch is applied to a checkout whose line ends the user's git attributes made", {
  home <- withr::local_tempdir()
  dir.create(file.path(home, "git"))
  own <- file.path(home, "git", "attributes")
  patch <- "diff --git a/a.txt b/a.txt\n--- a/a.txt\n+++ b/a.txt\n@@ -1 +1 @@\n-one\n+two\n"
  checkout <- function() {
    repo <- harnessr:::ag_toy_repo(list("a.txt" = "one\n"))
    writeBin(charToRaw("one\r\n"), file.path(repo, "a.txt"))
    repo
  }
  now <- function(repo) rawToChar(readBin(file.path(repo, "a.txt"), "raw", 100L))
  writeLines("*.txt text eol=crlf", own)
  # The file git reads with no setting at all, then one a setting names.
  withr::with_envvar(c(XDG_CONFIG_HOME = home, GIT_CONFIG_GLOBAL = withr::local_tempfile(lines = "[core]")), {
    repo <- checkout()
    expect_no_warning(expect_true(harnessr:::ag_apply_patch(repo, patch)))
    expect_identical(now(repo), "two\r\n")
  })
  set <- withr::local_tempfile(lines = c(
    "[core]", paste0("\tattributesFile = ", normalizePath(own, winslash = "/"))))
  withr::with_envvar(c(GIT_CONFIG_GLOBAL = set), {
    repo <- checkout()
    expect_no_warning(expect_true(harnessr:::ag_apply_patch(repo, patch)))
    expect_identical(now(repo), "two\r\n")
  })
})

test_that("the machine's git attributes are read for the user's checkout, and not for a sandbox", {
  # Where git keeps that file is fixed when git is built, so what is looked at is
  # the variable that turns it off, as each git command finds it.
  withr::local_envvar(GIT_ATTR_NOSYSTEM = NA)
  seen <- list()
  with_env <- harnessr:::ag_with_env
  real <- harnessr:::ag_git
  testthat::local_mocked_bindings(
    ag_with_env = function(vars, expr) with_env(vars, {
      seen[[length(seen) + 1L]] <<- Sys.getenv("GIT_ATTR_NOSYSTEM", unset = NA)
      expr
    }),
    ag_git = function(args, ...) {
      out <- real(args, ...)
      names(seen)[length(seen)] <<- if ("apply" %in% args) "apply" else "other"
      out
    }, .package = "harnessr")
  repo <- harnessr:::ag_toy_repo(list("a.txt" = "one\n"))
  sb <- ag_sandbox(repo)
  on.exit(sb$dispose(), add = TRUE)
  writeBin(charToRaw("two\n"), file.path(sb$root, "a.txt"))
  patch <- sb$diff()
  expect_true(all(unlist(seen) %in% "1"))
  seen <- list()
  expect_true(harnessr:::ag_apply_patch(repo, patch))
  expect_true(harnessr:::ag_patch_was_applied(repo, patch, "started"))
  apply <- unlist(seen[names(seen) == "apply"])
  expect_length(apply, 3L)
  expect_true(all(is.na(apply)))
})

test_that("a write to a private file never holds the text in a readable one", {
  sb <- ag_sandbox(ag_toy_fix_repo(list("private.txt" = "old\n")))
  on.exit(sb$dispose())
  f <- file.path(sb$root, "private.txt")
  Sys.chmod(f, "600", use_umask = FALSE)
  open <- NULL
  # The text is worked out when it is written, so this sees the file it goes to.
  sb$write("private.txt", {
    open <- file.mode(list.files(sb$root, pattern = "^[.]ag-write-", all.files = TRUE, full.names = TRUE))
    "new\n"
  })
  expect_identical(sb$read("private.txt"), "new\n")
  expect_length(open, 1L)
  if (.Platform$OS.type != "windows") expect_identical(format(as.octmode(open)), "600")
})

test_that("a private file put back after a test run is never held in a readable one", {
  sb <- ag_sandbox(ag_toy_fix_repo(list("private.txt" = "old\n")))
  on.exit(sb$dispose())
  f <- file.path(sb$root, "private.txt")
  sb$write("private.txt", "secret\n")
  Sys.chmod(f, "600", use_umask = FALSE)
  open <- character(0)
  write <- sb$write
  # The text is worked out when it is written, so this sees the file it goes to.
  sb$write <- function(path, text) {
    write(path, {
      tmp <- list.files(sb$root, pattern = "^[.]ag-write-", all.files = TRUE, full.names = TRUE)
      if (length(text)) open <<- c(open, format(as.octmode(file.mode(tmp))))
      text
    })
  }
  ag_exec_tidy(sb, unlink(f))
  expect_identical(sb$read("private.txt"), "secret\n")
  expect_length(open, 1L)
  # Windows has no modes for a group and others.
  if (.Platform$OS.type != "windows") {
    expect_identical(open, "600")
    expect_identical(format(file.mode(f)), "600")
    # A file that cannot be written to comes back too, with its mode.
    Sys.chmod(f, "400", use_umask = FALSE)
    ag_exec_tidy(sb, unlink(f))
    expect_identical(sb$read("private.txt"), "secret\n")
    expect_identical(open, c("600", "600"))
    expect_identical(format(file.mode(f)), "400")
  }
})
