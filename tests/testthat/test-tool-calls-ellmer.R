# An ellmer chat runs registered tools inside its own loop, out of reach of
# the governor and of any policy or sandbox. So a request that offers tools, or
# carries tool messages, never reaches the chat: it is refused before sending.

test_that("an ellmer client refuses tools before the chat is asked anything", {
  skip_if_not_installed("ellmer")
  asked <- 0L
  make_stub <- function(turns = list(), system = NULL) {
    self <- new.env(parent = emptyenv())
    self$turns <- turns
    self$system <- system
    self$chat <- function(user, echo = "none") { asked <<- asked + 1L; "an answer" }
    self$chat_structured <- function(user, type = NULL, echo = "none") {
      asked <<- asked + 1L
      list(answer = "an answer")
    }
    self$clone <- function(deep = FALSE) make_stub(self$turns, self$system)
    self$set_turns <- function(value) self$turns <- value
    self$set_system_prompt <- function(value) self$system <- value
    self$get_model <- function() "stub-model"
    self$get_tokens <- function() data.frame(input = 5, output = 3)
    self
  }
  cl <- hr_ellmer_client(make_stub())
  tool <- hr_tool("read_file", "Read a file.")
  expect_error(hr_call(cl, "What does R/a.R do?", tools = list(tool)),
               class = "hr_tools_unsupported")
  expect_error(hr_call(cl, list(
    list(role = "user", content = "What does R/a.R do?"),
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
    list(role = "tool", tool_call_id = "c1", content = "x <- 1"))),
    class = "hr_tools_unsupported")
  expect_identical(asked, 0L)
})

# ellmer_type() with stand-ins for ellmer's constructors: each returns its name
# and its arguments, so what is converted can be read without the package.
ellmer_type_standin <- function(schema, ...) {
  f <- harnessr:::ellmer_type
  env <- new.env(parent = environment(f))
  assign("::", function(pkg, name) {
    kind <- as.character(substitute(name))
    function(...) list(kind = kind, args = list(...))
  }, envir = env)
  environment(f) <- env
  f(schema, ...)
}

test_that("limits an ellmer type cannot carry go into the field's description", {
  type <- ellmer_type_standin(list(
    type = "object", required = list("score", "level", "tags", "plain", "kind"),
    properties = list(
      score = list(type = "integer", description = "The score.", minimum = 1, maximum = 5),
      level = list(type = "integer", enum = list(1L, 2L, 3L)),
      tags = list(type = "array", minItems = 2, maxItems = 3,
                  items = list(type = "string", pattern = "^[a-z]\\d+$")),
      plain = list(type = "string", description = "As it was."),
      kind = list(type = "string", enum = list("a", "b")))))
  got <- type$args
  expect_identical(got$score$kind, "type_integer")
  expect_match(got$score$args$description, "^The score\\. ")
  expect_match(got$score$args$description, '{"minimum":1,"maximum":5}', fixed = TRUE)
  expect_match(got$level$args$description, '{"enum":[1,2,3]}', fixed = TRUE)
  expect_match(got$tags$args$description, '{"minItems":2,"maxItems":3}', fixed = TRUE)
  expect_match(got$tags$args$items$args$description, '{"pattern":"^[a-z]\\\\d+$"}', fixed = TRUE)
  # A field without such limits keeps its description, or its lack of one.
  expect_identical(got$plain$args$description, "As it was.")
  expect_null(got$kind$args$description)
  expect_identical(got$kind$args$values, c("a", "b"))
  # One value is still a list of values.
  one <- ellmer_type_standin(list(type = "object", properties = list(n = list(type = "number", enum = 2))))
  expect_match(one$args$n$args$description, '{"enum":[2]}', fixed = TRUE)
})

test_that("a long 64-bit integer among those limits is written as a number", {
  long <- as_int64("9007199254740993")
  type <- ellmer_type_standin(list(type = "object", properties = list(
    n = list(type = "integer", maximum = long, enum = as_int64(c("9007199254740993", "5"))))))
  expect_match(type$args$n$args$description, '{"enum":[9007199254740993,5],"maximum":9007199254740993}', fixed = TRUE)
})

test_that("a schema that names no required field gives an ellmer type of optional fields", {
  props <- list(a = list(type = "string"), b = list(type = "integer"))
  need <- function(schema) vapply(ellmer_type_standin(schema)$args[c("a", "b")],
                                  function(f) f$args$required, logical(1))
  expect_identical(need(list(type = "object", properties = props)), c(a = FALSE, b = FALSE))
  expect_identical(need(list(type = "object", properties = props, required = list("b"))),
                   c(a = FALSE, b = TRUE))
})
