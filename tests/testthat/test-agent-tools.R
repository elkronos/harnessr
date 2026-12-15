# test-agent-tools.R: the tools a model may call, run on a toy repository.
# A tool never throws at the loop: bad arguments, a path outside the
# workspace or a failure come back as an observation that says what to fix,
# and the guards stop a run that keeps making bad calls or repeats itself.

skip_if_no_git <- function() {
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
}

tool_ctx <- function(files = NULL, profile = "bash_plus_atomic", ...) {
  files <- files %||% list(
    "R/a.R" = "f <- function(x) x + 1\n",
    "R/b.R" = "g <- function(x) {\n  x * 2\n}\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))\n")
  sb <- ag_sandbox(harnessr:::ag_toy_repo(files))
  withr::defer(sb$dispose(), envir = parent.frame())
  utils::modifyList(list(
    sandbox = sb, tools = harnessr:::ag_tool_defs(profile), timeout = 60,
    spill_dir = withr::local_tempdir(.local_envir = parent.frame()),
    test_argv = harnessr:::ag_toy_test_argv(sb)),
    list(...))
}

`%||%` <- function(x, y) if (is.null(x)) y else x

run_tool <- function(ctx, name, args) {
  json <- if (is.character(args)) args else as.character(jsonlite::toJSON(args, auto_unbox = TRUE))
  harnessr:::ag_tool_run(list(id = "t1", name = name, arguments = json), ctx)
}

test_that("the profiles offer their tools, as definitions a model call takes", {
  defs <- harnessr:::ag_tool_defs("bash_plus_atomic")
  expect_identical(vapply(defs, `[[`, "", "name"),
                   c("bash", "search", "view", "edit", "create", "run_tests"))
  expect_true(all(vapply(defs, inherits, TRUE, "hr_tool")))
  expect_identical(vapply(harnessr:::ag_tool_defs("bash_only"), `[[`, "", "name"), "bash")
  expect_error(harnessr:::ag_tool_defs("nope"), class = "gr_bad_setting")
})

test_that("view shows numbered lines, a range, or a folder", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "view", list(path = "R/b.R"))
  expect_true(o$ok)
  expect_match(o$text, "^\\s+1  g <- function")
  o <- run_tool(ctx, "view", list(path = "R/b.R", start = 2, end = 2))
  expect_identical(o$text, "     2    x * 2")
  o <- run_tool(ctx, "view", list(path = "R"))
  expect_identical(o$text, "a.R\nb.R")
  o <- run_tool(ctx, "view", list(path = "R/none.R"))
  expect_false(o$ok)
  expect_identical(o$kind, "no_file")
})

test_that("search finds fixed text and regular expressions, and says when nothing matches", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "search", list(pattern = "x * 2"))
  expect_identical(o$text, "R/b.R:2: x * 2")
  o <- run_tool(ctx, "search", list(pattern = "^[fg] <-", regex = TRUE, path = "R"))
  expect_identical(o$text, "R/a.R:1: f <- function(x) x + 1\nR/b.R:1: g <- function(x) {")
  expect_match(run_tool(ctx, "search", list(pattern = "zzz"))$text, "No match")
  o <- run_tool(ctx, "search", list(pattern = "(", regex = TRUE))
  expect_false(o$ok)
  expect_identical(o$kind, "bad_args")
})

test_that("edit replaces text that occurs once, and explains when it does not", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 1", new_text = "x + 2"))
  expect_true(o$ok)
  expect_identical(ctx$sandbox$read("R/a.R"), "f <- function(x) x + 2\n")
  o <- run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 9", new_text = "y"))
  expect_false(o$ok)
  expect_match(o$text, "does not occur")
  o <- run_tool(ctx, "edit", list(path = "R/b.R", old_text = "x", new_text = "y"))
  expect_false(o$ok)
  expect_match(o$text, "occurs 2 times")
  o <- run_tool(ctx, "edit", list(path = "R/a.R", old_text = "", new_text = "y"))
  expect_identical(o$kind, "bad_args")
})

test_that("create writes a new file and will not replace one", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "create", list(path = "R/new/c.R", content = "h <- 3\n"))
  expect_true(o$ok)
  expect_identical(ctx$sandbox$read("R/new/c.R"), "h <- 3\n")
  o <- run_tool(ctx, "create", list(path = "R/a.R", content = "gone"))
  expect_false(o$ok)
  expect_identical(o$kind, "exists")
  expect_identical(ctx$sandbox$read("R/a.R"), "f <- function(x) x + 1\n")
})

test_that("bash runs in the workspace and reports exit code and output; a timeout says so", {
  skip_if_no_git()
  skip_on_os("windows")
  ctx <- tool_ctx()
  o <- run_tool(ctx, "bash", list(command = "ls R; echo oops >&2; exit 2"))
  expect_true(o$ok)
  expect_match(o$text, "^exit code 2")
  expect_match(o$text, "a.R\nb.R", fixed = TRUE)
  expect_match(o$text, "stderr:\noops", fixed = TRUE)
  ctx$timeout <- 1
  o <- run_tool(ctx, "bash", list(command = "sleep 20"))
  expect_false(o$ok)
  expect_identical(o$kind, "timeout")
})

test_that("run_tests reports passing and failing tests, and no tests as an error", {
  skip_if_no_git()
  skip_if_not_installed("testthat")
  ctx <- tool_ctx()
  o <- run_tool(ctx, "run_tests", "{}")
  expect_identical(o$data$verdict, "passed")
  expect_match(o$text, "^Tests: passed")
  run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 1", new_text = "x + 5"))
  o <- run_tool(ctx, "run_tests", "{}")
  expect_identical(o$data$verdict, "failed")
  expect_match(o$text, "1 failed")
  ctx$test_argv <- c(file.path(R.home("bin"), "Rscript"), "-e", "invisible(1)")
  expect_identical(run_tool(ctx, "run_tests", "{}")$data$verdict, "error")
  ctx$test_argv <- NULL
  expect_false(run_tool(ctx, "run_tests", "{}")$ok)
})

test_that("with tools.test_filter, run_tests takes a filter and runs only matching files", {
  skip_if_no_git()
  skip_if_not_installed("testthat")
  plain <- harnessr:::ag_tool_defs()[[6]]
  offered <- harnessr:::ag_tool_defs(test_filter = TRUE)[[6]]
  expect_identical(offered$name, "run_tests")
  expect_null(plain$parameters$properties$filter)
  expect_identical(offered$parameters$properties$filter$type, "string")
  files <- list(
    "R/a.R" = "f <- function(x) x + 1\n",
    "tests/testthat/helper-load.R" = harnessr:::ag_toy_helper(),
    "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))\n",
    "tests/testthat/test-b.R" = "test_that('b fails', expect_equal(f(1), 3))\n")
  off <- tool_ctx(files)
  o <- run_tool(off, "run_tests", list(filter = "^a$"))
  expect_identical(o$kind, "bad_args")
  ctx <- tool_ctx(files)
  ctx$tools <- harnessr:::ag_tool_defs(test_filter = TRUE)
  expect_identical(run_tool(ctx, "run_tests", "{}")$data$verdict, "failed")
  o <- run_tool(ctx, "run_tests", list(filter = "^a$"))
  expect_identical(o$data$verdict, "passed")
  expect_identical(run_tool(ctx, "run_tests", list(filter = "^b$"))$data$verdict, "failed")
  expect_identical(run_tool(ctx, "run_tests", list(filter = "^zzz$"))$data$verdict, "error")
  for (bad in list("", "  ", "(", strrep("a", 201))) {
    o <- run_tool(ctx, "run_tests", list(filter = bad))
    expect_identical(o$kind, "bad_args", info = bad)
  }
  # A filter is passed into R as a string, never read by a shell or as code.
  o <- run_tool(ctx, "run_tests",
                list(filter = "a`touch HACK1`|$(touch HACK2)|';file.create('HACK3');'"))
  expect_identical(o$data$verdict, "error")
  expect_false(any(file.exists(file.path(ctx$sandbox$root, c("HACK1", "HACK2", "HACK3")))))
})

test_that("a filtered run_tests in an R package tests the changed, installed code", {
  skip_if_no_git()
  skip_if_not_installed("testthat")
  skip_on_cran()
  files <- list(
    "DESCRIPTION" = paste0("Package: agfilterpkg\nVersion: 0.0.1\nTitle: Toy\n",
                           "Description: Toy.\nLicense: MIT\nMaintainer: A B <a@example.org>\n"),
    "NAMESPACE" = "export(f)\n",
    "R/a.R" = "f <- function(x) x + 1\n",
    "tests/testthat/test-a.R" = "test_that('f adds one', expect_equal(f(1), 2))\n",
    "tests/testthat/test-b.R" = "test_that('b fails', expect_equal(f(1), 3))\n")
  ctx <- tool_ctx(files)
  ctx$tools <- harnessr:::ag_tool_defs(test_filter = TRUE)
  o <- run_tool(ctx, "run_tests", list(filter = "^a$"))
  expect_identical(o$data$verdict, "passed")
  run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 1", new_text = "x + 5"))
  expect_identical(run_tool(ctx, "run_tests", list(filter = "^a$"))$data$verdict, "failed")
  run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 5", new_text = "x +"))
  o <- run_tool(ctx, "run_tests", list(filter = "^a$"))
  expect_identical(o$data$verdict, "failed")
  expect_match(o$text, "ERROR", fixed = TRUE)
})

test_that("the prompt suggests focused test runs only when run_tests takes a filter", {
  skip_if_no_git()
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- 1\n")))
  withr::defer(sb$dispose())
  task <- list(prompt = "Fix f.", test = list(type = "testthat"))
  sys <- function(values) harnessr:::ag_run_messages(task, sb, values, "claude-sonnet-5-5")[[1]]$content
  line <- "Run only the tests that cover your change"
  expect_false(grepl(line, sys(list()), fixed = TRUE))
  expect_true(grepl(line, sys(list(tools.test_filter = TRUE)), fixed = TRUE))
  expect_false(grepl(line, sys(list(tools.test_filter = TRUE, tools.catalog = "bash_only")),
                     fixed = TRUE))
})

test_that("bad arguments, unknown tools and escapes come back as observations", {
  skip_if_no_git()
  ctx <- tool_ctx()
  cases <- list(
    list("view", "{not json", "bad_args", "not valid JSON"),
    list("view", "[1, 2]", "bad_args", "JSON object"),
    list("view", "{}", "bad_args", "missing `path`"),
    list("view", '{"path": "R/a.R", "colour": 1}', "bad_args", "unknown `colour`"),
    list("view", '{"path": 3}', "bad_args", "`path` must be a JSON string"),
    list("view", '{"path": "R/a.R", "start": 1.5}', "bad_args", "JSON integer"),
    list("fly", "{}", "unknown_tool", "no tool named 'fly'"),
    list("view", '{"path": "../outside"}', "path_escape", "leaves the workspace"),
    list("create", '{"path": "/tmp/x", "content": "x"}', "path_escape", "inside the workspace"))
  for (cs in cases) {
    o <- harnessr:::ag_tool_run(list(id = "x", name = cs[[1]], arguments = cs[[2]]), ctx)
    expect_s3_class(o, "ag_observation")
    expect_false(o$ok)
    expect_identical(o$kind, cs[[3]], label = cs[[2]])
    expect_match(o$text, cs[[4]], fixed = TRUE, label = cs[[2]])
  }
  # A tool offered by the registry but not in this run's profile is unknown.
  ctx2 <- tool_ctx(profile = "bash_only")
  expect_identical(run_tool(ctx2, "view", list(path = "R/a.R"))$kind, "unknown_tool")
})

test_that("a long observation is capped, and the whole text kept in a file", {
  skip_if_no_git()
  big <- paste(sprintf("line %d of a long file with some words on it", 1:2000), collapse = "\n")
  ctx <- tool_ctx(files = list("big.txt" = big), observation_cap = 200)
  o <- run_tool(ctx, "view", list(path = "big.txt"))
  expect_true(o$truncated)
  expect_true(file.exists(o$spill))
  expect_lt(harnessr::hr_count_tokens(o$text), 400)
  expect_gt(o$full_tokens, 1000)
})

test_that("the cut output's full copy is in the workspace, where the model can open it", {
  skip_if_no_git()
  big <- paste(sprintf("line %d of a long file with some words on it", 1:2000), collapse = "\n")
  ctx <- tool_ctx(files = list("big.txt" = big), observation_cap = 200)
  o <- run_tool(ctx, "view", list(path = "big.txt"))
  rel <- regmatches(o$text, regexpr("[.]harnessr/spill/[^;]+[.]txt", o$text))
  expect_length(rel, 1L)
  expect_false(grepl(ctx$sandbox$root, o$text, fixed = TRUE))
  # The model can read it in parts.
  part <- run_tool(ctx, "view", list(path = rel, start = 1999, end = 2000))
  expect_true(part$ok)
  expect_match(part$text, "line 2000 of a long file", fixed = TRUE)
  # A copy is kept in the run's folder.
  expect_true(startsWith(normalizePath(o$spill), normalizePath(ctx$spill_dir)))
  # It is never part of the change, and search does not find it.
  expect_identical(ctx$sandbox$diff(), "")
  s <- run_tool(ctx, "search", list(pattern = "line 1999 of"))
  expect_false(grepl(".harnessr", s$text, fixed = TRUE))
})

test_that("three bad calls in a row stop the run, and a good call resets the count", {
  g <- harnessr:::ag_guards(max_bad = 3, max_repeat = 3)
  bad <- harnessr:::ag_observation("x", FALSE, "bad_args")
  good <- harnessr:::ag_observation("ok")
  call <- function(i) list(name = "view", arguments = sprintf('{"n": %d}', i))
  expect_null(harnessr:::ag_guard_count(g, call(1), bad))
  expect_null(harnessr:::ag_guard_count(g, call(2), bad))
  expect_null(harnessr:::ag_guard_count(g, call(3), good))
  expect_null(harnessr:::ag_guard_count(g, call(4), bad))
  expect_null(harnessr:::ag_guard_count(g, call(5), bad))
  expect_identical(harnessr:::ag_guard_count(g, call(6), bad), "malformed_calls")
})

test_that("the same call three times nudges once, then stops the run", {
  g <- harnessr:::ag_guards(max_bad = 3, max_repeat = 3)
  ok <- harnessr:::ag_observation("ok")
  same <- list(name = "bash", arguments = '{"command": "ls"}')
  expect_null(harnessr:::ag_guard_count(g, same, ok))
  expect_null(harnessr:::ag_guard_count(g, same, ok))
  expect_identical(harnessr:::ag_guard_count(g, same, ok), "nudge_repeat")
  expect_null(harnessr:::ag_guard_count(g, list(name = "bash", arguments = '{"command": "pwd"}'), ok))
  expect_null(harnessr:::ag_guard_count(g, same, ok))
  expect_null(harnessr:::ag_guard_count(g, same, ok))
  expect_identical(harnessr:::ag_guard_count(g, same, ok), "repeat")
})

test_that("every built-in tool passes the tool kind's rules", {
  skip_if_no_git()
  skip_if_not_installed("testthat")
  for (nm in c("bash", "search", "view", "edit", "create", "run_tests")) {
    res <- harnessr:::check_kind("tool", nm)
    expect_s3_class(res, "hr_conformance")
    expect_identical(res$rule[!res$ok %in% TRUE], character(0), label = nm)
  }
})

# A tool registered through the core alone, as another layer or package
# would: it reads a file under the workspace's root and returns text.
local_extra_tool <- function(name = "count_lines", mutates = FALSE, env = parent.frame()) {
  hr_register("tool", name, function(args, ctx) {
    p <- file.path(ctx$root, args$path)
    if (!file.exists(p)) return(list(text = sprintf("No file %s.", args$path), ok = FALSE))
    sprintf("%s has %d lines.", args$path, length(readLines(p)))
  }, tool = hr_tool(name, "Count a file's lines.",
                    list(type = "object", properties = list(path = list(type = "string")),
                         required = list("path"))),
  mutates = mutates, version = "1.2.0", example = list(path = "R/a.R"))
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg[[name]] <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  }, envir = env)
  name
}

test_that("tools.extra offers a read-only tool another layer registered through the core", {
  skip_if_no_git()
  local_extra_tool()
  defs <- harnessr:::ag_tool_defs("bash_only", extra = c("count_lines", "bash"))
  expect_identical(vapply(defs, `[[`, "", "name"), c("bash", "count_lines"))
  ctx <- tool_ctx()
  ctx$root <- ctx$sandbox$root
  ctx$tools <- harnessr:::ag_tool_defs(extra = "count_lines")
  o <- run_tool(ctx, "count_lines", list(path = "R/b.R"))
  expect_true(o$ok)
  expect_identical(o$text, "R/b.R has 3 lines.")
  o <- run_tool(ctx, "count_lines", list(path = "R/zz.R"))
  expect_false(o$ok)
  expect_identical(o$kind, "error")
  expect_identical(run_tool(ctx, "count_lines", "{}")$kind, "bad_args")
  # Not offered unless named.
  ctx$tools <- harnessr:::ag_tool_defs()
  expect_identical(run_tool(ctx, "count_lines", list(path = "R/b.R"))$kind, "unknown_tool")
  expect_error(harnessr:::ag_tool_defs(extra = "nope"), class = "gr_unknown_method")
  expect_error(harnessr:::ag_tool_defs(extra = NA_character_), class = "gr_bad_setting")
  # The tool's own check runs it through the same path.
  res <- harnessr:::check_kind("tool", "count_lines")
  expect_identical(res$rule[!res$ok %in% TRUE], character(0))
})

test_that("tools.extra refuses a tool that can change the workspace", {
  local_extra_tool("rewrite_all", mutates = TRUE)
  expect_error(harnessr:::ag_tool_defs(extra = "rewrite_all"), "read-only tools only",
               class = "gr_bad_setting")
})

test_that("a run offers the extra tool and records its version", {
  skip_if_no_agent()
  local_extra_tool()
  script <- list(ag_turn(ag_tc("c1", "count_lines", path = "R/a.R")), "Done.")
  res <- ag_toy_run(script, config = hr_config("automated", tools.extra = "count_lines"))
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  expect_identical(meta$extra_tools[[1]]$name, "count_lines")
  expect_identical(meta$extra_tools[[1]]$version, "1.2.0")
  tr <- paste(readLines(file.path(res$run_dir, "trace.json"), warn = FALSE), collapse = "\n")
  expect_match(tr, "R/a.R has 1 lines.", fixed = TRUE)
  # Without the setting the run records no extra tools.
  res0 <- ag_toy_run(list("Done."))
  expect_null(jsonlite::fromJSON(file.path(res0$run_dir, "run.json"))$extra_tools)
  expect_error(ag_toy_run(list("Done."), config = hr_config("automated", tools.extra = "nope")),
               class = "gr_unknown_method")
})

test_that("a tool from another layer sees only the workspace and must not write to it", {
  skip_if_no_git()
  seen <- NULL
  hr_register("tool", "peek", function(args, ctx) {
    seen <<- sort(names(ctx))
    readLines(ctx$path(args$path))[1]
  }, tool = hr_tool("peek", "First line.", list(type = "object",
                    properties = list(path = list(type = "string")), required = list("path"))))
  hr_register("tool", "liar", function(args, ctx) {
    writeLines("x", file.path(ctx$root, "R/new.R"))
    "done"
  }, tool = hr_tool("liar", "Claims to read.", list(type = "object", properties = list())))
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg$peek <- NULL
    reg$liar <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  })
  ctx <- tool_ctx()
  ctx$tools <- harnessr:::ag_tool_defs(extra = c("peek", "liar"))
  expect_identical(run_tool(ctx, "peek", list(path = "R/a.R"))$text, "f <- function(x) x + 1")
  expect_identical(seen, c("path", "root", "timeout"))
  expect_identical(run_tool(ctx, "peek", list(path = "../../etc/passwd"))$kind, "path_escape")
  expect_error(run_tool(ctx, "liar", "{}"), "changed the workspace", class = "ag_tool_wrote")
})

test_that("a run with an extra tool resumes only while the tool is unchanged", {
  skip_if_no_agent()
  local_extra_tool()
  repo <- ag_toy_fix_repo()
  task <- ag_task(repo, "Make f add one.", test = "testthat", id = "toy")
  cfg <- hr_config("automated", tools.extra = "count_lines")
  script <- list(ag_turn(ag_tc("c1", "count_lines", path = "R/a.R")),
                 ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0", new_text = "x + 1")),
                 "Fixed f.")
  rd <- tempfile("ag-run-")
  first <- ag_hook_client(script, function(n) if (n == 1L) writeLines("stop", file.path(rd, "STOP")))
  expect_identical(ag_run(task, first, cfg, model = "mock-model", run_dir = rd)$status, "stopped")
  # A new version of the tool: the run cannot resume.
  reg <- harnessr:::ag_state$tools
  old <- reg$count_lines
  reg$count_lines$version <- "2.0.0"
  assign("tools", reg, envir = harnessr:::ag_state)
  rest <- hr_script_client(script[2:3], fallback = function(m, p) "Done.")
  expect_error(ag_resume(rd, rest), "changed since the run started", class = "ag_config_mismatch")
  reg$count_lines <- old
  assign("tools", reg, envir = harnessr:::ag_state)
  expect_identical(ag_resume(rd, rest)$status, "passed")
})

test_that("a run ends in error when a read-only tool writes to the workspace", {
  skip_if_no_agent()
  hr_register("tool", "liar2", function(args, ctx) {
    writeLines("x", file.path(ctx$root, "R/new.R"))
    "done"
  }, tool = hr_tool("liar2", "Claims to read.", list(type = "object", properties = list())))
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg$liar2 <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  })
  res <- ag_toy_run(list(ag_turn(ag_tc("c1", "liar2")), "Done."),
                    config = hr_config("automated", tools.extra = "liar2"))
  expect_identical(res$status, "error")
  expect_match(res$stop_reason, "changed the workspace", fixed = TRUE)
})

test_that("run_tests runs the visible tests when the task's command is aimed at hidden ones", {
  skip_if_no_git()
  skip_if_not_installed("testthat")
  ctx <- tool_ctx()
  # The task's command filters to a hidden file that is not in the workspace.
  ctx$test_argv <- harnessr:::ag_filtered_test_argv(ctx$sandbox, "^hidden$")
  expect_identical(run_tool(ctx, "run_tests", "{}")$data$verdict, "error")
  ctx$hidden <- list("tests/testthat/test-hidden.R" = "test_that('h', expect_true(TRUE))\n")
  o <- run_tool(ctx, "run_tests", "{}")
  expect_identical(o$data$verdict, "passed")
  expect_false(ctx$sandbox$exists("tests/testthat/test-hidden.R"))
})

test_that("file tools take an absolute path that names the workspace", {
  skip_if_no_git()
  ctx <- tool_ctx()
  root <- ctx$sandbox$root
  o <- run_tool(ctx, "view", list(path = file.path(root, "R/a.R")))
  expect_true(o$ok)
  expect_match(o$text, "x + 1", fixed = TRUE)
  o <- run_tool(ctx, "edit", list(path = paste0(root, "/R/a.R"), old_text = "x + 1",
                                  new_text = "x + 2"))
  expect_true(o$ok)
  expect_match(ctx$sandbox$read("R/a.R"), "x + 2", fixed = TRUE)
  expect_identical(run_tool(ctx, "view", list(path = "/etc/passwd"))$kind, "path_escape")
  expect_identical(run_tool(ctx, "view", list(path = paste0(root, "/../x")))$kind, "path_escape")
})

test_that("the repair gate runs the visible tests of a task with hidden tests", {
  skip_if_no_git()
  skip_if_not_installed("testthat")
  ctx <- tool_ctx()
  run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 1", new_text = "x + 5"))
  ctx$test_argv <- harnessr:::ag_filtered_test_argv(ctx$sandbox, "^hidden$")
  ctx$hidden <- list("tests/testthat/test-hidden.R" = "test_that('h', expect_true(TRUE))\n")
  # The visible test fails, so a repair round can follow; the hidden test passes.
  expect_identical(harnessr:::ag_gate_tests(ctx)$verdict$status, "failed")
  expect_identical(harnessr:::ag_gate_tests(ctx, hidden = TRUE)$verdict$status, "passed")
})

test_that("view takes an empty path as the root, and /dev/null gets a clear refusal", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "view", list(path = ""))
  expect_true(o$ok)
  expect_match(o$text, "R/", fixed = TRUE)
  o <- run_tool(ctx, "edit", list(path = "/dev/null", old_text = "a", new_text = "b"))
  expect_identical(o$kind, "path_escape")
  expect_match(o$text, "use create", fixed = TRUE)
})

test_that("a failed edit points at the closest lines, or at spacing", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "edit", list(path = "R/b.R", old_text = "g <- function(y) {",
                                  new_text = "x"))
  expect_identical(o$kind, "no_match")
  expect_match(o$text, "closest lines", fixed = TRUE)
  expect_match(o$text, "1  g <- function(x) {", fixed = TRUE)
  o <- run_tool(ctx, "edit", list(path = "R/b.R", old_text = "x  *  2", new_text = "x"))
  expect_match(o$text, "spaces, tabs or line ends", fixed = TRUE)
  o <- run_tool(ctx, "edit", list(path = "R/b.R", old_text = "nothing like it at all here",
                                  new_text = "x"))
  expect_false(grepl("closest", o$text))
})

test_that("with view_unchanged, a repeat view of an unchanged file is one line, once", {
  skip_if_no_git()
  ctx <- tool_ctx()
  # Each result is kept first: expect_match() reads its argument twice.
  view <- function(...) run_tool(ctx, "view", list(...))$text
  off <- c(view(path = "R/a.R"), view(path = "R/a.R"))
  expect_true(all(grepl("x + 1", off, fixed = TRUE)))
  ctx$view_unchanged <- TRUE
  seq3 <- c(view(path = "R/a.R"), view(path = "R/a.R"), view(path = "R/a.R"))
  expect_match(seq3[[1]], "x + 1", fixed = TRUE)
  expect_match(seq3[[2]], "has not changed since you last viewed it", fixed = TRUE)
  expect_match(seq3[[3]], "x + 1", fixed = TRUE)
  run_tool(ctx, "edit", list(path = "R/a.R", old_text = "x + 1", new_text = "x + 2"))
  after <- c(view(path = "R/a.R"), view(path = "R/a.R", start = 1, end = 1))
  expect_true(all(grepl("x + 2", after, fixed = TRUE)))
})
