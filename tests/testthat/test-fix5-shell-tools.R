# test-fix5-shell-tools.R: arguments a model leaves empty, and a search under
# a folder whose files are not searched.

f5_def <- function(name) {
  Filter(function(t) t$name == name, harnessr:::ag_tool_defs("bash_plus_atomic"))[[1]]
}

test_that("a null for an argument that may be left out counts as left out", {
  parse <- function(tool, json) harnessr:::ag_parse_args(json, f5_def(tool))
  expect_identical(parse("view", '{"path":"R/a.R","start":null,"end":null}'), list(path = "R/a.R"))
  expect_identical(parse("search", '{"pattern":"x","path":null,"regex":null}'),
                   list(pattern = "x"))
  for (blank in c("", " ", "{}", "null")) expect_length(parse("run_tests", blank), 0L)
  bad <- list(c("edit", '{"path":"R/a.R","old_text":null,"new_text":"x"}'),
              c("create", '{"path":null,"content":"x"}'), c("view", '{"nope":null}'),
              c("view", '{"path":"R/a.R","start":"1"}'), c("view", "[1]"), c("view", "{"),
              c("search", ""), c("search", '{"pattern":null}'))
  for (b in bad) expect_identical(parse(b[1], b[2])$kind, "bad_args", label = paste(b, collapse = " "))
})

test_that("search says when no file under its path is searched", {
  skip_if_no_agent()
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- 1\n", "build/b.R" = "g <- 2\n")))
  withr::defer(sb$dispose())
  dir.create(file.path(sb$root, "empty"))
  dir.create(file.path(sb$root, ".harnessr", "spill"), recursive = TRUE)
  writeLines("needle", file.path(sb$root, ".harnessr", "spill", "out.txt"))
  ctx <- list(sandbox = sb, tools = harnessr:::ag_tool_defs("bash_plus_atomic"), timeout = 60)
  search <- function(pattern, path = NULL) {
    args <- c(list(pattern = pattern), if (!is.null(path)) list(path = path))
    json <- as.character(jsonlite::toJSON(args, auto_unbox = TRUE))
    harnessr:::ag_tool_run(list(id = "t", name = "search", arguments = json), ctx)
  }
  for (p in c(".harnessr/spill", ".harnessr/spill/out.txt", "empty")) {
    expect_identical(search("needle", p)$text,
                     sprintf(paste0("No match for 'needle'.\n[No file under '%s' is searched. ",
                                    "Use view, or grep in a shell command.]"), p), label = p)
  }
  for (p in c("R", "./R", "R//a.R", file.path(sb$root, "R"), "")) {
    expect_identical(search("f <-", p)$text, "R/a.R:1: f <- 1", label = p)
    expect_identical(search("needle", p)$text, "No match for 'needle'.", label = p)
  }
  expect_false(search("f <-", "nope")$ok)
  # Where the disk does not tell case apart, `BUILD` is build/.
  if (file.exists(file.path(sb$root, "BUILD"))) {
    expect_identical(search("g <-", "BUILD")$text, "build/b.R:1: g <- 2")
  }
  ctx$tools <- Filter(function(t) t$name != "bash", ctx$tools)
  expect_match(search("needle", "empty")$text, "Use view.]", fixed = TRUE)
})

test_that("numbers in a tool's answer do not follow the session's OutDec or scipen", {
  slow <- list(isolates = TRUE, exec = function(...) {
    list(status = "timeout", stdout = "", stderr = "")
  })
  told <- function(timeout) {
    harnessr:::tool_bash(list(command = "x"), list(sandbox = slow, timeout = timeout))$text
  }
  hr_register("tool", "f5_number", function(args, ctx) c(1.5, 1234567.25),
              tool = hr_tool("f5_number", "Two numbers.",
                             list(type = "object", properties = list())))
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg$f5_number <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  })
  number <- function() {
    ctx <- list(tools = harnessr:::ag_tool_defs(extra = "f5_number"),
                sandbox = list(diff = function() ""))
    harnessr:::ag_tool_run(list(id = "t", name = "f5_number", arguments = "{}"), ctx)$text
  }
  answers <- function() c(told(0.5), told(300), number())
  plain <- answers()
  expect_match(plain[1], "after 0.5 seconds", fixed = TRUE)
  expect_match(plain[3], "1.5", fixed = TRUE)
  withr::with_options(list(OutDec = ",", scipen = -9), {
    expect_identical(answers(), plain)
    expect_identical(getOption("OutDec"), ",")
  })
})
