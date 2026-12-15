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
