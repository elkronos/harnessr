# test-agent-tools.R: the tools a model may call, run on a toy repository.
# A tool never throws at the loop: bad arguments, a path outside the
# workspace or a failure come back as an observation that says what to fix,
# and the guards stop a run that keeps making bad calls or repeats itself.
# awkward folder: no [, since R loads no package from a folder with one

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
  omit <- c("search", "view", "create", "run_tests")
  defs <- harnessr:::ag_tool_defs(omit = omit, extra = "view")
  expect_identical(vapply(defs, `[[`, "", "name"), c("bash", "edit"))
  expect_error(harnessr:::ag_tool_defs(omit = "unknown"), class = "gr_bad_setting")
  expect_error(harnessr:::ag_tool_defs("bash_only", omit = "bash"), class = "gr_bad_setting")
  values <- hr_config("automated", tools.omit = omit)$values
  expect_false(harnessr:::card_is_on(hr_module_card("tool", "view"), "view", values))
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

test_that("search does not read through a link that leads outside the workspace", {
  skip_if_no_git()
  skip_if_no_links()
  ctx <- tool_ctx()
  root <- ctx$sandbox$root
  out <- withr::local_tempdir()
  writeLines("TOKEN_OUTSIDE = file-secret", file.path(out, "secret.txt"))
  dir.create(file.path(out, "deep"))
  writeLines("TOKEN_OUTSIDE = folder-secret", file.path(out, "deep", "more.txt"))
  writeLines("TOKEN_INSIDE = fine", file.path(root, "R", "c.R"))
  skip_if_not(file.symlink(file.path(out, "secret.txt"), file.path(root, "notes.txt")),
              "cannot make a symbolic link")
  file.symlink(out, file.path(root, "linked"))
  # A link that stays in the workspace is still searched, under its own name.
  file.symlink(file.path(root, "R", "c.R"), file.path(root, "alias.R"))
  # A name with a backslash is a plain file name here, not a path.
  left_out <- c("notes.txt", "linked")
  if (.Platform$OS.type != "windows") {
    left_out <- c(left_out, "R\\z.txt")
    file.symlink(file.path(out, "secret.txt"), file.path(root, "R\\z.txt"))
  }

  # view already refused the link; search must agree with it.
  expect_identical(run_tool(ctx, "view", list(path = "notes.txt"))$kind, "path_escape")
  o <- run_tool(ctx, "search", list(pattern = "TOKEN"))
  expect_true(o$ok)
  expect_false(grepl("TOKEN_OUTSIDE", o$text, fixed = TRUE))
  expect_match(o$text, "R/c.R:1: TOKEN_INSIDE = fine", fixed = TRUE)
  expect_match(o$text, "alias.R:1: TOKEN_INSIDE = fine", fixed = TRUE)
  # It names the links only: nothing beneath the outside folder, no count of it.
  expect_match(o$text, "[Not searched, because they do not stay in the workspace: ", fixed = TRUE)
  note <- sub("^.*\\[Not searched", "", o$text)
  expect_setequal(strsplit(sub("\\.\\]$", "", sub("^.*: ", "", note)), ", ", fixed = TRUE)[[1]],
                  left_out)
  for (leak in c("secret.txt", "deep", "more.txt", "linked/", " more")) {
    expect_false(grepl(leak, o$text, fixed = TRUE), info = leak)
  }

  o <- run_tool(ctx, "search", list(pattern = "TOKEN_OUTSIDE"))
  expect_match(o$text, "No match", fixed = TRUE)
  expect_match(o$text, "Not searched", fixed = TRUE)
  expect_false(grepl("-secret", o$text, fixed = TRUE))

  # Naming the link as the folder to search is refused like any other escape.
  o <- run_tool(ctx, "search", list(pattern = "TOKEN", path = "linked"))
  expect_false(o$ok)
  expect_identical(o$kind, "path_escape")
  o <- run_tool(ctx, "search", list(pattern = "TOKEN", path = "notes.txt"))
  expect_identical(o$kind, "path_escape")

  files <- harnessr:::ag_text_files(ctx$sandbox)
  expect_false(any(c("notes.txt", "linked/secret.txt", "linked/deep/more.txt") %in% files))
  expect_setequal(attr(files, "outside"), left_out)
  rr <- normalizePath(root, winslash = "/")
  expect_true(all(startsWith(attr(files, "real"), paste0(rr, "/"))))
})

test_that("a search with nothing left out carries no note", {
  skip_if_no_git()
  ctx <- tool_ctx()
  o <- run_tool(ctx, "search", list(pattern = "x * 2"))
  expect_false(grepl("Not searched", o$text, fixed = TRUE))
  expect_identical(run_tool(ctx, "search", list(pattern = "zzz"))$text, "No match for 'zzz'.")
})

test_that("the search note counts links, not what lies beneath an outside link", {
  skip_if_no_git()
  skip_if_no_links()
  ctx <- tool_ctx()
  root <- ctx$sandbox$root
  out <- withr::local_tempdir()
  for (i in 1:9) writeLines("x", file.path(out, sprintf("host%d.cfg", i)))
  skip_if_not(file.symlink(out, file.path(root, "etc")), "cannot make a symbolic link")
  o <- run_tool(ctx, "search", list(pattern = "zzz"))
  expect_identical(o$text, paste0("No match for 'zzz'.\n",
                                  "[Not searched, because it does not stay in the workspace: etc.]"))

  # A link that stays inside is walked; an outside link beneath it is named
  # by its own workspace name, once per way of reaching it.
  file.symlink(file.path(root, "R"), file.path(root, "Rlink"))
  file.symlink(out, file.path(root, "R", "far"))
  files <- harnessr:::ag_text_files(ctx$sandbox)
  expect_setequal(attr(files, "outside"), c("etc", "R/far", "Rlink/far"))
  expect_true("Rlink/a.R" %in% files)

  # More than five links: the rest are counted, and the count is of links.
  for (i in 1:5) file.symlink(out, file.path(root, sprintf("l%d", i)))
  o <- run_tool(ctx, "search", list(pattern = "zzz"))
  expect_match(o$text, " and 3 more.]", fixed = TRUE)
  expect_false(grepl("host", o$text, fixed = TRUE))
})

test_that("a link that leads nowhere is left out of search without being called outside", {
  skip_if_no_git()
  skip_if_no_links()
  ctx <- tool_ctx()
  root <- ctx$sandbox$root
  skip_if_not(file.symlink(file.path(root, "no-such-file"), file.path(root, "gone.txt")),
              "cannot make a symbolic link")
  files <- harnessr:::ag_text_files(ctx$sandbox)
  skip_if_not("gone.txt" %in% ctx$sandbox$files(), "the listing omits dangling links")
  expect_identical(attr(files, "outside"), "gone.txt")
  o <- run_tool(ctx, "search", list(pattern = "zzz"))
  expect_match(o$text, "[Not searched, because it does not stay in the workspace: gone.txt.]",
               fixed = TRUE)
  expect_false(grepl("outside", o$text, fixed = TRUE))
})

test_that("search leaves out a name that leaves the workspace through a link and comes back", {
  skip_if_no_agent()
  skip_if_no_links()
  # One looping link per workspace: the listing repeats a loop to its depth
  # limit, and two loops in one folder multiply.
  workspace <- function() {
    base <- withr::local_tempdir(.local_envir = parent.frame())
    root <- file.path(base, "workspace")
    dir.create(file.path(root, "R"), recursive = TRUE)
    writeLines("f <- function(x) x", file.path(root, "R", "a.R"))
    list(base = base, root = root,
         sb = list(root = root,
                   files = function() list.files(root, recursive = TRUE, all.files = TRUE),
                   path = function(p) ag_sandbox_path(root, p)))
  }
  # A link to the folder above the workspace: p/workspace/R/a.R is a.R again.
  w <- workspace()
  skip_if_not(isTRUE(file.symlink(w$base, file.path(w$root, "p"))), "cannot make a link here")
  files <- ag_text_files(w$sb)
  expect_identical(as.character(files), "R/a.R")
  expect_identical(attr(files, "outside"), "p")
  # A link to the workspace root itself, from inside it.
  w <- workspace()
  file.symlink("..", file.path(w$root, "R", "up"))
  files <- ag_text_files(w$sb)
  expect_identical(as.character(files), "R/a.R")
  expect_identical(attr(files, "outside"), "R/up")
  # An outside folder that holds a link back in.
  w <- workspace()
  dir.create(file.path(w$base, "far"))
  file.symlink(file.path(w$root, "R"), file.path(w$base, "far", "backdoor"))
  file.symlink(file.path(w$base, "far"), file.path(w$root, "a"))
  files <- ag_text_files(w$sb)
  expect_identical(as.character(files), "R/a.R")
  expect_identical(attr(files, "outside"), "a")
})

test_that("an argument may be of any of the types its schema lists", {
  parse <- function(json, type, required = FALSE) {
    tool <- list(name = "t", parameters = list(type = "object", properties = list(a = list(type = type))))
    if (required) tool$parameters$required <- list("a")
    harnessr:::ag_parse_args(json, tool)
  }
  text <- list("string", "null")
  expect_identical(parse('{"a": "x"}', text)$a, "x")
  expect_identical(parse('{"a": 2}', c("string", "integer"))$a, 2L)
  expect_identical(parse('{"a": null}', text), stats::setNames(list(), character(0)))
  expect_identical(parse('{"a": null}', text, required = TRUE), list(a = NULL))
  no <- parse('{"a": 1.5}', list("string", "integer"))
  expect_identical(no$kind, "bad_args")
  expect_match(no$text, "`a` must be a JSON string or integer", fixed = TRUE)
  # One type is checked as before, null for a required argument among it.
  expect_identical(parse('{"a": null}', "string", required = TRUE)$kind, "bad_args")
  expect_identical(parse('{"a": 1}', "string")$kind, "bad_args")
  expect_identical(parse('{"a": [1]}', "array")$a, list(1L))
})

test_that("a tool with a nullable argument answers and does not end the run", {
  tool <- hr_tool("nullable_look", "Looks.", list(type = "object",
                                                  properties = list(a = list(type = list("string", "null")))))
  hr_register("tool", "nullable_look", function(args, ctx) list(text = paste("got", args$a)), tool = tool)
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg[["nullable_look"]] <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  })
  ctx <- tool_ctx()
  ctx$tools <- c(ctx$tools, list(tool))
  o <- harnessr:::ag_tool_run(list(id = "x", name = "nullable_look", arguments = '{"a": "x"}'), ctx)
  expect_identical(o$text, "got x")
})

test_that("a tool call that gives an argument twice is answered as bad", {
  tool <- list(name = "t", parameters = list(type = "object",
                                             properties = list(path = list(type = "string"))))
  got <- harnessr:::ag_parse_args('{"path": "a", "path": "b"}', tool)
  expect_identical(got$kind, "bad_args")
  expect_match(got$text, "more than once")
})

test_that("edit refuses a text that occurs at two overlapping places", {
  ctx <- tool_ctx(list("o.txt" = "aaa\n", "crlf.txt" = "x\r\n}\r\n}\r\n}\r\n", "one.txt" = "abab\n"))
  o <- run_tool(ctx, "edit", list(path = "o.txt", old_text = "aa", new_text = "b"))
  expect_identical(o$kind, "no_match")
  expect_match(o$text, "more than once", fixed = TRUE)
  expect_identical(ctx$sandbox$read("o.txt"), "aaa\n")
  o <- run_tool(ctx, "edit", list(path = "crlf.txt", old_text = "}\n}\n", new_text = "}\n"))
  expect_match(o$text, "more than once", fixed = TRUE)
  # A text that starts and ends alike and stands once is changed.
  o <- run_tool(ctx, "edit", list(path = "one.txt", old_text = "abab", new_text = "b"))
  expect_identical(ctx$sandbox$read("one.txt"), "b\n")
})

test_that("tidying after a test run removes the folders it made, and no other", {
  ctx <- tool_ctx()
  root <- ctx$sandbox$root
  dir.create(file.path(root, "out"))
  dir.create(file.path(root, "keep", "deep"), recursive = TRUE)
  harnessr:::ag_exec_tidy(ctx$sandbox, {
    dir.create(file.path(root, "snaps", "a", "b"), recursive = TRUE)
    dir.create(file.path(root, "keep", "deep", "new"))
    for (f in c("out/r.txt", "snaps/a/b/f", "keep/deep/new/f")) writeLines("x", file.path(root, f))
  })
  expect_true(dir.exists(file.path(root, "out")))
  expect_true(dir.exists(file.path(root, "keep", "deep")))
  expect_false(dir.exists(file.path(root, "keep", "deep", "new")))
  expect_false(dir.exists(file.path(root, "snaps")))
  expect_false(file.exists(file.path(root, "out", "r.txt")))
})

test_that("search numbers lines as view does when a line holds a carriage return", {
  ctx <- tool_ctx()
  put <- function(name, bytes) writeBin(bytes, file.path(ctx$sandbox$root, name))
  put("p.txt", charToRaw("one\rtwo\rTARGET\nlast TARGET\n"))
  o <- run_tool(ctx, "search", list(pattern = "TARGET", path = "p.txt"))
  lines <- strsplit(o$text, "\n", fixed = TRUE)[[1]]
  expect_identical(sub("^(p[.]txt:[0-9]+):.*$", "\\1", lines), c("p.txt:1", "p.txt:2"))
  expect_true(run_tool(ctx, "view", list(path = "p.txt", start = 2))$ok)
  read <- harnessr:::ag_read_lines
  f <- withr::local_tempfile()
  same <- function(bytes, want) {
    writeBin(bytes, f)
    expect_identical(read(f), want)
    expect_identical(read(bytes), want)
  }
  same(charToRaw("a\r\nb\r\n"), c("a", "b"))
  same(charToRaw("a\n\nb"), c("a", "", "b"))
  same(charToRaw("\n"), "")
  same(raw(0), character(0))
  # A byte order mark is no part of the line, and a NUL byte ends one early.
  same(c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw("a\n")), "a")
  same(c(charToRaw("ab"), as.raw(0), charToRaw("c\nd"), as.raw(0), charToRaw("e"), as.raw(0)), c("ab", "d"))
  same(c(charToRaw("caf"), as.raw(0xe9), charToRaw("\n")), "caf\u00e9")
  same(charToRaw("caf\u00e9\nb"), c("caf\u00e9", "b"))
})

test_that("bash gives output just under 64 KB whole", {
  bash <- function(n) {
    code <- sprintf("cat('FIRST\\n', strrep('a', %d), sep = '')", n - 6L)
    res <- hr_step_command("c", c(file.path(R.home("bin"), "Rscript"), "-e", code))(list(), list())$check
    sandbox <- list(isolates = TRUE, exec = function(...) res)
    list(res = res, obs = harnessr:::tool_bash(list(command = "x"), list(sandbox = sandbox)))
  }
  whole <- bash(65533L)
  expect_match(whole$obs$text, "FIRST\naaa", fixed = TRUE)
  expect_no_match(whole$obs$text, "was dropped", fixed = TRUE)
  expect_match(hr_command_digest(whole$res, max_chars = 100000), "FIRST\naaa", fixed = TRUE)
  cut <- bash(65537L)
  expect_match(cut$obs$text, "The start of stdout was dropped", fixed = TRUE)
  expect_true(cut$obs$data$head_dropped)
  # A result saved by an earlier version does not say, and goes by its size.
  old <- whole$res
  old$stdout_cut <- old$stderr_cut <- NULL
  expect_no_match(hr_command_digest(old, max_chars = 100000), "FIRST", fixed = TRUE)
})

test_that("with view_unchanged, a view that failed is not taken for one that was shown", {
  ctx <- tool_ctx()
  ctx$view_unchanged <- TRUE
  writeBin(as.raw(c(0x61, 0x00, 0x62)), file.path(ctx$sandbox$root, "nul.txt"))
  for (i in 1:2) {
    o <- run_tool(ctx, "view", list(path = "R/a.R", start = 50))
    expect_false(o$ok)
    expect_match(o$text, "The file has 1 lines.", fixed = TRUE)
    expect_identical(run_tool(ctx, "view", list(path = "nul.txt"))$kind, "not_text")
  }
  first <- run_tool(ctx, "view", list(path = "R/a.R"))$text
  second <- run_tool(ctx, "view", list(path = "R/a.R"))$text
  expect_match(first, "x + 1", fixed = TRUE)
  expect_match(second, "has not changed", fixed = TRUE)
})

test_that("tidying after a test run removes the empty folders it made, with or without a file", {
  ctx <- tool_ctx()
  root <- ctx$sandbox$root
  dir.create(file.path(root, "keep", "deep"), recursive = TRUE)
  make <- function(...) dir.create(file.path(root, ...), recursive = TRUE)
  # No file is left anywhere, as by a test that deletes its own.
  harnessr:::ag_exec_tidy(ctx$sandbox, {
    make("empty", "a", "b")
    make("keep", "deep", "new")
    make("wrote")
    writeLines("x", file.path(root, "wrote", "f"))
    unlink(file.path(root, "wrote", "f"), expand = FALSE)
  })
  expect_false(any(dir.exists(file.path(root, c("empty", "wrote", "keep/deep/new")))))
  # A file is left beside empty folders.
  harnessr:::ag_exec_tidy(ctx$sandbox, {
    make("mix", "e", "f")
    make("mix", "g", "f")
    writeLines("x", file.path(root, "mix", "g", "f", "r.txt"))
  })
  expect_false(dir.exists(file.path(root, "mix")))
  expect_true(dir.exists(file.path(root, "keep", "deep")))
})

test_that("a bash call too long to start is told so, and not as an exit code", {
  ctx <- tool_ctx()
  obs <- run_tool(ctx, "bash", list(command = paste0("echo '", strrep("a", 1500000L), "' > long.txt")))
  expect_false(obs$ok)
  expect_match(obs$text, "The command did not run.", fixed = TRUE)
  expect_match(obs$text, "could not be started", fixed = TRUE)
  expect_match(obs$text, "Split it", fixed = TRUE)
  expect_false(grepl("exit code", obs$text, fixed = TRUE))
  expect_false(file.exists(file.path(ctx$sandbox$root, "long.txt")))
})

test_that("a tool of another layer gets a whole number above 2^53 as its digits", {
  tool <- list(name = "t", parameters = list(type = "object", properties = list(
    id = list(type = "integer"), ids = list(type = "array"), n = list(type = "integer"))))
  json <- '{"id": 1849273645182930947, "ids": [9007199254740993, 2], "n": 3}'
  got <- harnessr:::ag_parse_args(json, tool, digits = TRUE)
  expect_identical(got, list(id = "1849273645182930947", ids = list("9007199254740993", 2L), n = 3L))
  expect_type(harnessr:::ag_parse_args(json, tool)$id, "double")
  # Text where a whole number is asked for is still refused.
  expect_identical(harnessr:::ag_parse_args('{"id": "1849273645182930947"}', tool, digits = TRUE)$kind, "bad_args")
})

test_that("a 64-bit integer that a registered tool returns is shown as its value", {
  local_extra_tool()
  reg <- harnessr:::ag_state$tools
  reg$count_lines$fn <- function(args, ctx) as_int64(41)
  assign("tools", reg, envir = harnessr:::ag_state)
  ctx <- tool_ctx()
  ctx$tools <- harnessr:::ag_tool_defs(extra = "count_lines")
  expect_identical(run_tool(ctx, "count_lines", list(path = "R/a.R"))$text, "41")
})
