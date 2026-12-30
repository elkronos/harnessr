# test-agent-flow-design.R: a model that designs a workflow from given parts.
# The designs and the agents are scripted.

one <- function(name, part, job = "", after = list(), ...) {
  utils::modifyList(list(name = name, part = part, job = job, after = as.list(after), only_if = "",
                         check_part = "", check_job = "", until = "", max_times = 0), list(...))
}
team_of <- function(name, shape, members, after = list(), links = list(), rounds = 2) {
  c(one(name, "", after = after), list(shape = shape, links = links, rounds = rounds, members = lapply(
    names(members), function(n) list(name = n, part = members[[n]], job = paste("Be", n)))))
}
plan_of <- function(..., result, why = "It is enough.") list(why = why, steps = list(...), result = as.list(result))
as_reply <- function(design) as.character(jsonlite::toJSON(design, auto_unbox = TRUE, digits = NA))
# Answers the designer with `design`, and each agent by its step's or member's name.
design_client <- function(design, replies = list(), seen = NULL) {
  hr_mock_client(function(m, p) {
    if (grepl("You design a workflow", m[[1]]$content, fixed = TRUE)) {
      if (!is.null(seen)) seen$designer <- c(seen$designer, m[[2]]$content)
      return(if (is.character(design)) design else as_reply(design))
    }
    who <- sub("^.*(Job|Be) ([a-z]+).*$", "\\2", m[[1]]$content)
    if (!is.null(seen)) seen[[who]] <- c(seen[[who]], m[[2]]$content)
    r <- replies[[who]]
    if (is.function(r)) r(m[[2]]$content) else if (is.null(r)) paste("From", who) else r
  })
}
parts <- function() {
  list(reader = ag_step("reader", "Look things up."), writer = ag_step("writer", "Write."),
       shout = hr_step("shout", function(input, ctx) toupper(if (is.list(input)) input$text else input)))
}
design_it <- function(plan, ..., replies = list(), seen = NULL, client = design_client(plan, replies, seen)) {
  ag_flow_design("The question.", parts(), about = c(shout = "Writes text in capitals."), ..., max_usd = 1, client = client)
}
go <- function(x, client) x$flow$run(x$task, list(client = client, trace = hr_trace()))

test_that("a design becomes a flow, and nothing runs until a person runs it", {
  seen <- new.env()
  design <- plan_of(one("look", "reader", "Job look"), one("write", "writer", "Job write", "look"),
                    one("loud", "shout", after = "write"), result = "loud")
  cl <- design_client(design, seen = seen)
  x <- design_it(design, client = cl)
  expect_identical(x$used, "design")
  expect_null(x$result)
  expect_length(cl$calls(), 1L)
  expect_match(seen$designer, "The question.", fixed = TRUE)
  expect_match(seen$designer, "- shout: a step of code. Writes text in capitals.", fixed = TRUE)
  expect_match(seen$designer, "- reader: an agent that answers. Look things up.", fixed = TRUE)
  expect_output(print(x), "write \\(writer\\), after look\n      Job write")
  expect_output(print(x), "Nothing has run")
  expect_identical(go(x, cl), "FROM WRITE")
  expect_match(seen$write, "From look", fixed = TRUE)
  got <- design_it(design, approve = FALSE)
  expect_identical(got$result, "FROM WRITE")
})

test_that("a design can loop, branch and hold a team", {
  tries <- 0
  design <- plan_of(
    one("facts", "reader", "Job facts"),
    one("draft", "writer", "Job draft", "facts", check_part = "reader", check_job = "Job check", until = "approved",
        max_times = 3),
    one("loud", "shout", after = "draft"), result = "loud")
  seen <- new.env()
  # The agent and its later tries have one job, so its replies are told apart by turn.
  draft <- function(text) {
    tries <<- tries + 1
    c("rough", "worse", "better", "best")[tries]
  }
  replies <- list(draft = draft, check = function(text) if (grepl("better", text)) "Fine.\n**APPROVED**" else "Not yet.")
  got <- design_it(design, replies = replies, seen = seen, approve = FALSE)
  # What comes after gets the last version.
  expect_identical(got$result, "BETTER")
  expect_identical(tries, 3)
  # Each time it gets what it had at first, its own last version and the check.
  expect_match(seen$draft[2], "From facts", fixed = TRUE)
  expect_match(seen$draft[2], "rough", fixed = TRUE)
  expect_match(seen$draft[2], "Not yet.", fixed = TRUE)
  expect_match(seen$draft[3], "worse", fixed = TRUE)
  expect_no_match(seen$draft[3], "rough", fixed = TRUE)
  expect_output(print(got), "done again until approved, at most 3 time")
  expect_output(print(got), "checked by reader: Job check")
  # Approved at once: it is not done again.
  got <- design_it(design, replies = list(check = "APPROVED"), approve = FALSE)
  expect_identical(got$result, "FROM DRAFT")
  # At its limit it goes on as it is. A changed setting keeps the loop.
  tries <- 0
  x <- design_it(design, replies = list(draft = draft, check = "No."))
  cl <- design_client(design, list(draft = draft, check = "No."))
  expect_identical(go(x, cl), "BEST")
  tries <- 0
  seen <- new.env()
  cl <- design_client(design, list(draft = draft, check = "No."), seen)
  x$flow <- hr_set(x$flow, "draft-again.max_usd" = 0.5)
  expect_identical(go(x, cl), "BEST")
  expect_match(seen$draft[3], "worse", fixed = TRUE)
  # Without an agent that checks, the condition looks at the work itself.
  tries <- 0
  alone <- plan_of(one("draft", "writer", "Job draft", until = "good", max_times = 3), result = "draft")
  seen <- new.env()
  got <- design_it(alone, replies = list(draft = draft), conditions = list(good = function(x) x$text == "worse"),
                   seen = seen, approve = FALSE)
  expect_identical(got$result$text, "worse")
  expect_match(seen$draft[2], "The question.", fixed = TRUE)
  # A task is given again, and a long input does not push out what is new.
  seen <- new.env()
  cl <- design_client(alone, list(draft = "worse not"), seen)
  given <- ag_task(tempdir(), "Say UNIQUE things.")
  ag_flow_design(given, parts()["writer"], conditions = list(good = function(x) FALSE), max_usd = 1, client = cl,
                 approve = FALSE)
  expect_length(seen$draft, 4L)
  for (text in seen$draft) expect_match(text, "Say UNIQUE things.", fixed = TRUE)
  seen <- new.env()
  cl <- design_client(design, list(facts = strrep("long ", 200), draft = strrep("mine ", 100), check = "FIX THE TITLE"), seen)
  short <- list(reader = ag_step("reader", "Look."), writer = ag_step("writer", "Write.", max_input_chars = 700),
                shout = parts()$shout)
  ag_flow_design("Q", short, about = c(shout = "Capitals."), max_usd = 1, client = cl, approve = FALSE)
  for (text in seen$draft[-1]) {
    expect_match(text, "FIX THE TITLE", fixed = TRUE)
    expect_match(text, "mine mine", fixed = TRUE)
  }
  # A last step that is skipped leaves the answer to the one before it.
  skip <- plan_of(one("draft", "writer", "Job draft"),
                  one("polish", "writer", "Job polish", "draft", only_if = "not_approved"), result = c("polish", "draft"))
  got <- design_it(skip, replies = list(draft = "Good.\nAPPROVED"), approve = FALSE)
  expect_identical(got$result$text, "Good.\nAPPROVED")
  # A step after both branches of a choice always runs.
  both <- plan_of(one("draft", "writer", "Job draft"),
                  one("fix", "writer", "Job fix", "draft", only_if = "not_approved"),
                  one("polish", "writer", "Job polish", "draft", only_if = "approved"),
                  one("merge", "writer", "Job merge", c("fix", "polish")), result = "merge")
  for (said in c("Good.\nAPPROVED", "Bad.")) {
    got <- design_it(both, replies = list(draft = said), approve = FALSE)
    expect_identical(got$used, "design")
    expect_identical(got$result$text, "From merge")
  }
  # So does a step that was skipped with its loop.
  loop <- plan_of(one("draft", "writer", "Job draft"),
                  one("polish", "writer", "Job polish", "draft", only_if = "not_approved", check_part = "reader",
                      check_job = "Job check", until = "approved", max_times = 2), result = c("polish", "draft"))
  got <- design_it(loop, replies = list(draft = "APPROVED"), approve = FALSE)
  expect_identical(got$result$text, "APPROVED")
  # A condition of one's own chooses a branch.
  by <- plan_of(one("look", "reader", "Job look"), one("a", "writer", "Job a", "look", only_if = "is_long"),
                one("b", "writer", "Job b", "look", only_if = "not_approved"), result = c("a", "b"))
  got <- design_it(by, conditions = list(is_long = function(x) nchar(x$text) > 100), approve = FALSE)
  expect_identical(got$result$text, "From b")
  lead <- function(text) if (grepl("From helper", text)) "It is so.\nDONE" else "TO: helper\nLook."
  team <- plan_of(team_of("both", "subagents", c(boss = "writer", helper = "reader")), result = "both")
  got <- design_it(team, shapes = "subagents", replies = list(boss = lead), approve = FALSE)
  expect_s3_class(got$result, "ag_team_result")
  expect_identical(got$result$text, "It is so.")
  net <- plan_of(team_of("both", "network", c(a = "writer", b = "reader"), links = list(list(from = "a", to = "b"))),
                 result = "both")
  got <- design_it(net, shapes = "network", approve = FALSE)
  expect_output(print(got), "a to b")
  expect_true(all(c("a", "b") %in% names(got$result$replies)))
})

test_that("a design that breaks a rule is refused whole, and the fallback does the task", {
  w <- function(...) one("w", "writer", "Job w", ...)
  bad <- list(
    "not the JSON" = "Here is my plan.",
    "no list of steps" = plan_of(result = "w"),
    "not one of them" = plan_of(one("w", "hacker", "Job w"), result = "w"),
    "names only 'x', which can be skipped" = plan_of(w(), one("x", "writer", "Job x", "w", only_if = "approved"), result = "x"),
    "names only 'y', which can be skipped" = plan_of(one("x", "shout", only_if = "passed"), one("y", "shout", after = "x"),
                                                     result = "y"),
    "above the 2 allowed" = plan_of(w(), one("x", "writer", "Job x", "w"), one("y", "writer", "Job y", "x"), result = "y"),
    "uses 3 agents" = plan_of(w(), one("x", "writer", "Job x", "w", check_part = "reader", check_job = "Job c",
                                       until = "approved", max_times = 1), result = "x"),
    "whole number from 1 to 3" = plan_of(w(until = "approved", max_times = 99), result = "w"),
    "is checked and has no `until`" = plan_of(w(check_part = "reader"), result = "w"),
    "no `check_part`" = plan_of(w(check_job = "Look.", until = "passed", max_times = 1), result = "w"),
    "done again, and is not an agent" = plan_of(one("s", "shout", until = "passed", max_times = 1), result = "s"),
    "the check of step 'w' is not an agent" = plan_of(w(check_part = "shout", until = "passed", max_times = 1), result = "w"),
    "named 'max_usd', which the flow uses" = plan_of(one("max_usd", "writer", "Job"), result = "max_usd"),
    "named 'name', which the flow uses" = plan_of(one("name", "writer", "Job"), result = "name"),
    "named 'w-again', which the flow uses" = plan_of(one("w-again", "writer", "Job"), result = "w-again"),
    "wait for each other" = plan_of(w("x"), one("x", "shout", after = "w"), result = "w"),
    "which is not a step" = plan_of(w(), result = "z"),
    "names 'z'" = plan_of(w("z"), result = "w"),
    "condition 'is_long'" = plan_of(w(only_if = "is_long"), result = "w"),
    "shape 'peers', which is not allowed" = plan_of(team_of("t", "peers", c(a = "writer", b = "reader")), result = "t"),
    "has a job, and part 'shout'" = plan_of(one("s", "shout", "Job s"), result = "s"),
    "has a field 'max_usd'" = plan_of(w(max_usd = 99), result = "w"),
    "has a field 'back_to'" = plan_of(w(back_to = "w"), result = "w"),
    "two steps are named" = plan_of(w(), one("W", "shout", after = "w"), result = "w"),
    "is longer than" = plan_of(one("w", "writer", strrep("x", 5000)), result = "w"),
    "cannot be used" = plan_of(one("../w", "writer", "Job"), result = "w"))
  for (why in names(bad)) {
    x <- design_it(bad[[why]], max_agents = 2)
    expect_identical(x$used, "fallback", label = why)
    expect_match(x$note, why, label = why)
    expect_null(x$design)
  }
  expect_output(print(x), "no design was used")
  cl <- hr_mock_client(function(m, p) if (grepl("You design", m[[1]]$content)) "no" else m[[1]]$content)
  x <- design_it(NULL, client = cl)
  expect_match(go(x, cl)$text, "Look things up.", fixed = TRUE)
  own <- hr_flow(s = hr_step("s", function(input, ctx) paste("mine:", input)), name = "mine")
  x <- design_it(NULL, client = cl, fallback = own, approve = FALSE)
  expect_identical(x$result, "mine: The question.")
  # Members of a team count as agents, and only an agent can be one.
  t3 <- plan_of(team_of("t", "peers", c(a = "writer", b = "reader", c = "reader")), result = "t")
  expect_match(design_it(t3, shapes = "peers", max_agents = 2)$note, "uses 3 agents, above the 2")
  ts <- plan_of(team_of("t", "peers", c(a = "writer", b = "shout")), result = "t")
  expect_match(design_it(ts, shapes = "peers")$note, "is not an agent")
  for (n in c("name", "shape", "task", "rounds")) {
    odd <- plan_of(team_of("t", "peers", stats::setNames(c("writer", "reader", "reader"), c("a", "b", n))), result = "t")
    expect_match(design_it(odd, shapes = "peers")$note, "which a team uses itself", label = n)
  }
  # And so do those of a team given as a part.
  duo <- ag_team(a = ag_step("a", "A."), b = ag_step("b", "B."), shape = "peers", max_usd = 1)
  use <- plan_of(one("x", "duo"), one("y", "duo", after = "x"), result = "y")
  x <- ag_flow_design("Q", c(parts()["reader"], duo = duo), about = c(duo = "Two who talk."), max_agents = 3, max_usd = 1,
                      client = design_client(use))
  expect_match(x$note, "uses 4 agents, above the 3")
  tr <- plan_of(team_of("t", "peers", c(a = "writer", b = "reader"), rounds = 50), result = "t")
  expect_match(design_it(tr, shapes = "peers")$note, "`rounds`")
})

test_that("a design is saved, changed and used again without a model", {
  dir <- withr::local_tempdir()
  file <- file.path(dir, "design.json")
  design <- plan_of(one("look", "reader", "Job look"), one("loud", "shout", after = "look"), result = "loud")
  x <- design_it(design, save_to = file)
  silent <- hr_mock_client(function(m, p) if (grepl("You design", m[[1]]$content)) stop("asked") else "abc")
  again <- design_it(NULL, client = silent, design = file)
  expect_identical(again$design, x$design)
  expect_identical(again$spent_usd, 0)
  expect_identical(go(again, silent), "ABC")
  mine <- x$design
  mine$steps[[1]]$job <- "Job other"
  expect_identical(design_it(NULL, client = silent, design = mine)$design$steps[[1]]$job, "Job other")
  mine$steps[[1]]$part <- "gone"
  expect_error(design_it(NULL, client = silent, design = mine), "uses a part 'gone'", class = "ag_bad_design")
})

test_that("the request and the flow share one budget", {
  local_registries()
  hr_register_model("dear", context_window = 50000, max_output = 8000, input_usd = 0, output_usd = 100)
  design <- plan_of(one("look", "reader", "Job look"), result = "look")
  cl <- hr_mock_client(function(m, p) if (grepl("You design", m[[1]]$content)) as_reply(design) else "x")
  some <- function(max_usd) {
    ag_flow_design("Q", parts(), about = c(shout = "Capitals."), max_usd = max_usd, client = cl, model = "dear")
  }
  x <- some(1)
  expect_gt(x$spent_usd, 0)
  expect_equal(attr(x$flow, "hr_flow")$max_usd, 1 - x$spent_usd)
  # The most the request could cost is above this, so it is not sent.
  x <- some(0.1)
  expect_identical(x$used, "fallback")
  expect_match(x$note, "the request failed")
  priceless <- hr_backend_client(function(m, p) "x", model = "no-such-price")
  expect_error(ag_flow_design("Q", parts()["reader"], max_usd = 1, client = priceless),
               "no registered price", class = "ag_unsafe")
  # A part of its own model is checked before the request is paid for.
  asked <- 0
  cl <- hr_mock_client(function(m, p) {
    asked <<- asked + 1
    as_reply(design)
  })
  own <- list(reader = ag_step("reader", "Look.", client = priceless))
  expect_error(ag_flow_design("Q", own, max_usd = 1, client = cl), "part reader.*no registered price", class = "ag_unsafe")
  # So are the agents of a team, and the fallback.
  duo <- ag_team(a = own$reader, b = own$reader, shape = "peers", max_usd = 1)
  expect_error(ag_flow_design("Q", list(reader = ag_step("reader", "Look."), duo = duo), about = c(duo = "Two."), max_usd = 1,
                              client = cl), "part duo.*no registered price", class = "ag_unsafe")
  expect_error(ag_flow_design("Q", parts()["reader"], max_usd = 1, client = cl, fallback = own$reader),
               "part fallback.*no registered price", class = "ag_unsafe")
  expect_identical(asked, 0)
})

test_that("a step designs for each item of a benchmark", {
  design <- plan_of(one("look", "reader", "Job look"), result = "look")
  seen <- new.env()
  cl <- design_client(design, list(look = function(text) if (text == "one") "yes" else "no"), seen)
  step <- ag_flow_design_step(parts()["reader"], max_usd = 1)
  ref <- hr_reference(items = list(a = "one", b = "two"), labels = c(a = "yes", b = "no"),
                      cluster = c("a", "b"), split = "test")
  scorer <- hr_scorer(function(item, output, label) list(correct = identical(output$text, label)), "same")
  b <- hr_benchmark(hr_chain(step, name = "designs"), ref, runs = 5, client = cl, scorer = scorer)
  expect_true(all(b$correct))
  expect_length(seen$designer, 10L)
  expect_true("design_used" %in% hr_signals(b)$signal)
  expect_identical(attr(b, "trace")$calls, 20L)
  # Its limits and its parts are part of what it is.
  print_of <- function(s) attr(s, "fingerprint", exact = TRUE)
  expect_identical(print_of(step), print_of(ag_flow_design_step(parts()["reader"], max_usd = 1)))
  expect_false(print_of(step) == print_of(ag_flow_design_step(parts()["reader"], max_usd = 1, max_agents = 2)))
  expect_false(print_of(step) == print_of(ag_flow_design_step(list(reader = ag_step("reader", "Else.")), max_usd = 1)))
  # So is what a condition closes over, and the code of a fallback arm.
  longer <- function(n) list(is_long = function(x) nchar(x$text) > n)
  with <- function(...) print_of(ag_flow_design_step(parts()["reader"], max_usd = 1, ...))
  expect_identical(with(conditions = longer(1)), with(conditions = longer(1)))
  expect_false(with(conditions = longer(1)) == with(conditions = longer(1000)))
  expect_false(with(fallback = hr_arm("f", function(item, ctx) "A")) == with(fallback = hr_arm("f", function(item, ctx) "B")))
  expect_error(ag_flow_design_step(list(again = step), max_usd = 1, about = c(again = "x")), "cannot be a part")
  expect_error(hr_flow(step, name = "f"), "needs `max_usd`", class = "hr_bad_flow")
  expect_error(ag_flow_design_step(parts()["reader"], max_usd = 1, approve = FALSE), "by name", class = "gr_bad_setting")
})

test_that("what a person gives is checked", {
  cl <- hr_mock_client(function(m, p) "x")
  ask <- function(...) {
    a <- list(task = "Q", parts = parts()["reader"], max_usd = 1, client = cl)
    a[names(list(...))] <- list(...)
    do.call(ag_flow_design, a)
  }
  bad <- function(...) expect_error(ask(...), class = "gr_bad_setting")
  bad(task = 1)
  bad(parts = list(ag_step("a", "A.")))
  expect_error(ag_flow_design("Q", parts(), max_usd = 1, client = cl), "Say what part 'shout' does")
  bad(about = c(other = "x"))
  bad(shapes = "ring")
  bad(conditions = list(passed = function(x) TRUE))
  bad(max_agents = 0)
  bad(max_times = 1.5)
  bad(max_usd = Inf)
  bad(approve = NA)
  bad(fallback = "one")
  expect_error(ag_flow_design("Q", parts()["reader"], max_usd = 1), "Give `client`")
  expect_error(ag_flow_design("Q", parts()["reader"], client = cl), "Give `max_usd`")
})

test_that("a changed setting keeps an agent an agent", {
  a <- hr_set(ag_step("a", "A."), job = "B.")
  team <- ag_team(a = a, b = ag_step("b", "B."), shape = "peers", max_usd = 1)
  got <- hr_flow(team = team, name = "f", max_usd = 1)$run("x", list(
    client = hr_mock_client(function(m, p) "Yes.\nDONE"), trace = hr_trace()))
  expect_identical(got$status, "done")
})

test_that("a design with a limit below the session's reserve is asked for and runs", {
  withr::defer(hr_options(old))
  old <- hr_options(verbose = FALSE, max_cost_usd = 20, reserve_usd = 2)
  design <- plan_of(one("look", "reader", "Job look"), result = "look")
  cl <- design_client(design)
  x <- design_it(design, client = cl)
  expect_identical(x$used, "design")
  expect_identical(go(x, cl)$text, "From look")
  step <- ag_flow_design_step(parts(), max_usd = 1, about = c(shout = "Writes text in capitals."))
  got <- hr_flow(step, name = "f", max_usd = 10)$run("q", list(client = cl, trace = hr_trace()))
  expect_identical(got$text, "From look")
})

test_that("a job with characters that do not show is refused, and line breaks are not", {
  tags <- intToUtf8(0xE0000 + utf8ToInt("ignore"))
  for (hidden in c(tags, intToUtf8(0x202E), intToUtf8(0x200B))) {
    job <- paste0("Find the revenue.", hidden)
    for (plan in list(plan_of(one("w", "writer", job), result = "w"),
                      plan_of(one("w", "writer", "Job w", check_part = "reader", check_job = job,
                                  until = "approved", max_times = 1), result = "w"))) {
      x <- design_it(plan)
      expect_identical(x$used, "fallback")
      expect_match(x$note, "characters that do not show", fixed = TRUE)
    }
  }
  team <- team_of("t", "peers", c(a = "writer", b = "reader"))
  team$members[[1]]$job <- paste0("Be a", tags)
  expect_match(design_it(plan_of(team, result = "t"), shapes = "peers")$note, "do not show")
  plain <- paste0("Find the revenue:\r\n\t- in ", intToUtf8(0x20AC), "\n\t- caf", intToUtf8(0xE9))
  expect_identical(design_it(plan_of(one("w", "writer", plain), result = "w"))$used, "design")
})

test_that("a design whose result steps are all skipped together is refused", {
  draft <- one("draft", "writer", "Job draft")
  step <- function(name, only_if = "", after = "draft") one(name, "writer", paste("Job", name), after, only_if = only_if)
  bad <- list(
    plan_of(draft, step("fix", "not_approved"), step("polish", "not_approved"), result = c("fix", "polish")),
    # One of them by way of a step it follows, listed first.
    plan_of(step("polish", after = "fix"), draft, step("fix", "not_approved"), step("other", "not_approved"),
            result = c("polish", "other")),
    # The deciding step is the last of several.
    plan_of(one("look", "reader", "Job look"), draft, step("fix", "not_approved", c("look", "draft")),
            step("polish", "not_approved"), result = c("fix", "polish")))
  for (plan in bad) {
    x <- design_it(plan)
    expect_identical(x$used, "fallback")
    expect_match(x$note, "skipped together", fixed = TRUE)
  }
  # One that follows only such steps is skipped with them.
  x <- design_it(plan_of(draft, step("fix", "not_approved"), step("polish", "not_approved"),
                         step("join", after = c("fix", "polish")), result = "join"))
  expect_match(x$note, "names only 'join', which can be skipped", fixed = TRUE)
  good <- list(
    plan_of(draft, step("fix", "not_approved"), step("keep", "approved"), result = c("fix", "keep")),
    plan_of(draft, step("fix", "not_approved"), step("keep", "approved"), step("join", after = c("fix", "keep")),
            result = "join"),
    plan_of(draft, step("fix", "not_approved"), step("polish", "not_approved"), result = c("fix", "polish", "draft")),
    # The same words asked of two steps are two conditions.
    plan_of(draft, one("two", "writer", "Job two"), step("fix", "not_approved"), step("polish", "not_approved", "two"),
            result = c("fix", "polish")),
    plan_of(draft, step("fix", "not_approved"), step("polish", "mine"), result = c("fix", "polish")))
  for (plan in good) {
    x <- design_it(plan, conditions = list(mine = function(x) TRUE), max_agents = 6)
    expect_identical(x$used, "design")
  }
})

test_that("a setting given twice to a designed step is refused", {
  expect_error(ag_flow_design_step(list(), max_usd = 1, max_agents = 2, max_agents = 6), "each once",
               class = "gr_bad_setting")
})
