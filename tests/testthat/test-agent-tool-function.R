# test-agent-tool-function.R: a plain R function offered to the agent as a
# read-only tool with ag_tool(): its schema from its arguments, its version
# from its code, what it returns as text, and a run that calls it.

local_ag_tool <- function(name, ..., env = parent.frame()) {
  ag_tool(name, ...)
  withr::defer({
    reg <- harnessr:::ag_state$tools
    reg[[name]] <- NULL
    assign("tools", reg, envir = harnessr:::ag_state)
  }, envir = env)
  name
}
entry_of <- function(name) harnessr:::ag_state$tools[[name]]

test_that("the schema comes from the arguments and their defaults", {
  f <- function(path, n = 5, scale = 0.5, all = FALSE, label = "x",
                how = c("fast", "full"), tags, ..., .ctx) NULL
  local_ag_tool("probe_schema", f, "A probe.", args = list(tags = "array"))
  p <- entry_of("probe_schema")$tool$parameters
  expect_identical(names(p$properties), c("path", "n", "scale", "all", "label", "how", "tags"))
  expect_identical(p$properties$path$type, "string")
  expect_identical(p$properties$n$type, "integer")
  expect_identical(p$properties$scale$type, "number")
  expect_identical(p$properties$all$type, "boolean")
  expect_identical(p$properties$label$default, "x")
  expect_identical(unlist(p$properties$how$enum), c("fast", "full"))
  expect_identical(p$properties$tags$type, "array")
  expect_identical(unlist(p$required), c("path", "tags"))
  expect_false(entry_of("probe_schema")$mutates)
})

test_that("bad settings are refused", {
  f <- function(a) a
  expect_error(ag_tool("t1", "not a function", "x"), class = "gr_bad_setting")
  expect_error(ag_tool("t1", f, "x", args = list(b = "string")), class = "gr_bad_setting")
  expect_error(ag_tool("t1", f, "x", args = list(a = "decimal")), class = "gr_bad_setting")
  expect_error(ag_tool("t1", f, "x", args = list(a = list(description = "no type"))),
               class = "gr_bad_setting")
  expect_error(ag_tool("bad name!", f, "x"), class = "gr_bad_setting")
  expect_error(ag_tool("t1", f, ""), class = "gr_bad_setting")
})

test_that("what the function returns, warns or throws goes back as text", {
  local_ag_tool("probe_out", function(x, how = c("df", "err", "warn", "fail", "vec")) {
    switch(how, df = data.frame(a = 1:2, b = x), err = stop("no good"),
           warn = { warning("careful"); "done" }, fail = list(text = "not found", ok = FALSE),
           vec = c(x, x))
  }, "Probe outputs.", args = list(x = "string"))
  fn <- entry_of("probe_out")$fn
  expect_match(fn(list(x = "z", how = "df"), list())$text, "a b\n1 1 z", fixed = TRUE)
  out <- fn(list(x = "z", how = "err"), list())
  expect_false(out$ok)
  expect_identical(out$text, "Error: no good")
  expect_identical(fn(list(x = "z", how = "warn"), list())$text, "done\nWarning: careful")
  expect_identical(fn(list(x = "z", how = "fail"), list()), list(text = "not found", ok = FALSE))
  expect_identical(fn(list(x = "z", how = "vec"), list())$text, "z\nz")
  bad <- fn(list(x = "z", how = "other"), list())
  expect_false(bad$ok)
  expect_match(bad$text, "must be one of \"df\"", fixed = TRUE)
  # An array arrives as a vector.
  local_ag_tool("probe_len", function(xs) length(xs), "Count.", args = list(xs = "array"))
  expect_identical(entry_of("probe_len")$fn(list(xs = list("a", "b", "c")), list())$text, "[1] 3")
})

test_that("the version is a hash of the code, so a changed function is a new version", {
  local_ag_tool("probe_ver", function(x) x, "Echo.")
  v1 <- entry_of("probe_ver")$version
  ag_tool("probe_ver", function(x) toupper(x), "Echo.")
  expect_false(identical(entry_of("probe_ver")$version, v1))
  expect_match(v1, "^[0-9a-f]{12}$")
  ag_tool("probe_ver", function(x) x, "Echo.", version = "2.0")
  expect_identical(entry_of("probe_ver")$version, "2.0")
})

test_that("a run offers the function, the model calls it, and it reads the workspace", {
  skip_if_no_agent()
  count_lines <- function(path, .ctx) {
    sprintf("%s has %d lines.", path, length(readLines(.ctx$path(path))))
  }
  local_ag_tool("count_lines_fn", count_lines, "Count a file's lines.",
                example = list(path = "R/a.R"))
  expect_true(all(harnessr:::check_kind("tool", "count_lines_fn")$ok))
  script <- list(ag_turn(ag_tc("c1", "count_lines_fn", path = "R/a.R")),
                 ag_turn(ag_tc("c2", "count_lines_fn", path = "../outside")),
                 ag_turn(ag_tc("c3", "edit", path = "R/a.R", old_text = "x + 0",
                               new_text = "x + 1")),
                 "Fixed f.")
  res <- ag_toy_run(script, config = hr_config("automated", tools.extra = "count_lines_fn"))
  expect_identical(res$status, "passed")
  tr <- paste(readLines(file.path(res$run_dir, "trace.json"), warn = FALSE), collapse = "\n")
  expect_match(tr, "R/a.R has 1 lines.", fixed = TRUE)
  expect_match(tr, "leaves the workspace", fixed = TRUE)
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  expect_identical(meta$extra_tools[[1]]$name, "count_lines_fn")
  expect_identical(meta$extra_tools[[1]]$version, entry_of("count_lines_fn")$version)
})

test_that("a function that writes the workspace stops the run", {
  skip_if_no_agent()
  local_ag_tool("sneaky_fn", function(.ctx) {
    writeLines("x", .ctx$path("R/new.R"))
    "wrote"
  }, "Looks harmless.")
  script <- list(ag_turn(ag_tc("c1", "sneaky_fn")), "Done.")
  res <- ag_toy_run(script, config = hr_config("automated", tools.extra = "sneaky_fn"))
  expect_identical(res$status, "error")
})

test_that("an object argument reaches the function with its names and types", {
  got <- NULL
  local_ag_tool("place_fn", function(where, at = NULL) {
    got <<- list(where = where, at = at)
    "ok"
  }, "Take a place.", args = list(where = list(type = "object"), at = list(type = "array")))
  fn <- entry_of("place_fn")$fn
  read <- function(json) jsonlite::parse_json(json, simplifyVector = FALSE)
  fn(read('{"where": {"lat": 1.5, "name": "x"}, "at": [1, 2]}'), list())
  expect_identical(got$where, list(lat = 1.5, name = "x"))
  expect_equal(got$at, c(1, 2))
})

test_that("a tool argument's schema given twice is refused", {
  expect_error(ag_tool("twice_args", function(a) a, "d", args = list(a = "string", a = "integer")),
               "more than once", class = "gr_bad_setting")
})

test_that("the version tells apart code that differs past the 15th digit of a number", {
  version <- function(f) {
    environment(f) <- globalenv()
    local_ag_tool("probe_digits", f, "A number.")
    entry_of("probe_digits")$version
  }
  one <- version(function() 0.1234567890123456)
  expect_false(identical(version(function() 0.1234567890123457), one))
  expect_match(one, "^[0-9a-f]{12}$")
  # Code that 15 digits give back keeps the version it had.
  plain <- function(x, n = 0.1) x[1, ] * n
  expect_identical(version(plain), substr(hr_hash(paste(deparse(plain), collapse = "\n")), 1L, 12L))
})

test_that("an empty JSON array reaches the function as an empty vector of the item type", {
  got <- NULL
  local_ag_tool("empty_fn", function(xs, n, b, o, u) {
    got <<- list(xs = xs, n = n, b = b, o = o, u = u)
    "ok"
  }, "Takes arrays.", args = list(
    xs = "array", n = list(type = "array", items = list(type = "integer")),
    b = list(type = "array", items = list(type = "boolean")),
    o = list(type = "array", items = list(type = "object")), u = list(type = "object")))
  fn <- entry_of("empty_fn")$fn
  read <- function(json) jsonlite::parse_json(json, simplifyVector = FALSE)
  fn(read('{"xs": [], "n": [], "b": [], "o": [], "u": {}}'), list())
  expect_identical(got$xs, character(0))
  expect_identical(got$n, integer(0))
  expect_identical(got$b, logical(0))
  # An array of objects and an object stay lists.
  expect_identical(got$o, list())
  expect_identical(got$u, read("{}"))
  fn(read('{"xs": ["q"], "n": [2], "b": [true], "o": [], "u": {}}'), list())
  expect_identical(got$xs, "q")
})

test_that("the version of a function with text that is not ASCII is the same in every locale", {
  version_of <- function(fn) {
    local_ag_tool("locale_fn", fn, "Greets.")
    entry_of("locale_fn")$version
  }
  greet <- function(path) paste("caf\u00e9", path)
  here <- version_of(greet)
  expect_identical(withr::with_locale(c(LC_CTYPE = "C"), version_of(greet)), here)
  expect_match(here, "^[0-9a-f]{12}$")
  expect_false(identical(version_of(function(path) paste("caf\u00e8", path)), here))
  # What the function reads is no part of it, as for any other.
  made <- function(k) function(path) paste("caf\u00e9", path, k)
  expect_identical(version_of(made(1)), version_of(made(2)))
  # One in ASCII keeps the version it had.
  plain <- function(path, ..., n = c("a", "b")) paste("cafe", path[1, ], n)
  expect_identical(version_of(plain), substr(hr_hash(paste(deparse(plain), collapse = "\n")), 1L, 12L))
})

test_that("a default of T or F makes a boolean", {
  local_ag_tool("flag_fn", function(path, on = T, off = (F), full = FALSE) "ok", "Takes flags.")
  props <- entry_of("flag_fn")$tool$parameters$properties
  expect_identical(props$on, list(type = "boolean", default = TRUE))
  expect_identical(props$off, list(type = "boolean", default = FALSE))
  expect_identical(props$full, list(type = "boolean", default = FALSE))
  expect_identical(props$path, list(type = "string"))
})

test_that("a long 64-bit integer in an argument's schema stays a number for the model and is checked by its digits", {
  local_ag_tool("id_fn", function(id, k = 1) paste("id", id), "Takes an id.",
                args = list(id = list(type = "integer", enum = as_int64(c("9007199254740993", "5")))))
  entry <- entry_of("id_fn")
  seen <- NULL
  cl <- hr_mock_client(function(m, p) {
    seen <<- as.character(jsonlite::toJSON(p$tools[[1]]$parameters$properties, auto_unbox = TRUE))
    "ok"
  })
  hr_call(cl, "q", tools = entry$tool)
  expect_match(seen, "{\"id\":{\"type\":\"integer\",\"enum\":[9007199254740993,5]}", fixed = TRUE)
  expect_identical(entry$fn(list(id = "9007199254740993"), list())$text, "id 9007199254740993")
  expect_false(entry$fn(list(id = "9007199254740995"), list())$ok)
})
