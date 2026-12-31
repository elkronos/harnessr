# test-flow-patterns.R: flows that are wired already.

echo <- function(f) hr_step("echo", function(input, ctx) f(input, ctx))

test_that("a draft is revised until it is done", {
  log <- NULL
  flow <- function(...) {
    hr_flow_revise(draft = echo(function(i, c) i), check = echo(function(i, c) list(n = nchar(i), text = i)),
                   revise = echo(function(i, c) {
                     log <<- c(log, i$text)
                     paste0(i$text, "!")
                   }), done = function(x) x$n >= 4, name = "r", max_usd = 1, ...)
  }
  expect_identical(flow()$run("ab", list()), "ab!!")
  expect_identical(log, c("ab", "ab!"))
  expect_identical(flow()$run("abcd", list()), "abcd")
  expect_error(flow(max_times = 1)$run("a", list()), class = "hr_flow_limit")
  expect_identical(flow(max_times = 1, at_limit = "go_on")$run("a", list()), "a!")
  expect_error(hr_flow_revise(echo(I), echo(I), echo(I), done = TRUE, name = "r"), "done", class = "hr_bad_flow")
})

test_that("a route gets the item, and only the one chosen runs", {
  ran <- NULL
  route <- function(tag) echo(function(i, c) {
    ran <<- c(ran, c$step)
    paste(tag, i)
  })
  flow <- hr_flow_route(echo(function(i, c) if (nchar(i) > 3) " Long " else list(text = "short")),
                        routes = list(short = route("S"), long = route("L")), name = "r")
  expect_identical(flow$run("abcdef", list()), "L abcdef")
  expect_identical(flow$run("ab", list()), "S ab")
  expect_identical(ran, c("long", "short"))
  lost <- hr_flow_route(echo(function(i, c) "elsewhere"), routes = list(a = route("A")), name = "r")
  expect_error(lost$run("x", list()), "not a route", class = "hr_flow_no_route")
  expect_error(hr_flow_route(echo(I), list(choose = echo(I)), name = "r"), "named 'choose'", class = "hr_bad_flow")
  expect_error(hr_flow_route(echo(I), list(echo(I)), name = "r"), "routes", class = "hr_bad_flow")
})

test_that("parts are merged by name, with a split before them or none", {
  parts <- list(a = echo(function(i, c) paste("a", i)), b = echo(function(i, c) paste("b", i)))
  merge <- echo(function(i, c) i)
  expect_identical(hr_flow_split(parts, merge, name = "s")$run("x", list()), list(a = "a x", b = "b x"))
  first <- echo(function(i, c) toupper(i))
  expect_identical(hr_flow_split(parts, merge, name = "s", split = first)$run("x", list()),
                   list(a = "a X", b = "b X"))
})

test_that("votes are counted, and a tie has no answer", {
  vote <- function(...) {
    said <- list(...)
    names(said) <- paste0("v", seq_along(said))
    hr_flow_vote(lapply(said, function(s) echo(function(i, c) s)), name = "v")$run("q", list())
  }
  expect_identical(vote("Yes", " yes", "no"), list(answer = "Yes", votes = c(Yes = 2L, no = 1L), share = 2 / 3))
  expect_identical(vote("a", "b")$answer, NA_character_)
  expect_identical(vote(4, list(text = "4"), 5)$answer, "4")
  expect_error(vote("a", c("a", "b")), "one value", class = "hr_bad_flow")
  expect_error(hr_flow_vote(list(a = echo(I)), name = "v"), "two voters", class = "hr_bad_flow")
})

test_that("patterns take agents", {
  cl <- hr_mock_client(function(m, p) if (grepl("Say no.", m[[1]]$content, fixed = TRUE)) "no" else "yes")
  flow <- hr_flow_vote(list(a = ag_step("a", "Say yes."), b = ag_step("b", "Say yes, please."),
                            c = ag_step("c", "Say no.")), name = "v", max_usd = 1)
  tr <- hr_trace()
  expect_identical(flow$run("q", list(client = cl, trace = tr))$votes, c(yes = 2L, no = 1L))
  expect_identical(tr$calls, 3L)
})

test_that("routes that differ only in case stay apart, and one part is still a list", {
  say <- function(text) echo(function(i, c) text)
  pick <- function(said) hr_flow_route(say(said), list(US = say("country"), us = say("pronoun")), name = "r")$run("x", list())
  expect_identical(pick("us"), "pronoun")
  expect_identical(pick("US"), "country")
  expect_error(pick("Us"), "more than one route", class = "hr_flow_no_route")
  one <- hr_flow_split(list(a = say("r")), echo(function(i, c) i), name = "s")
  expect_identical(one$run("x", list()), list(a = "r"))
  # Kept by a flow derived from it.
  expect_identical(hr_flow(one, name = "again")$run("x", list()), list(a = "r"))
})

test_that("votes and routes that differ in the case of an accented letter agree in a C locale", {
  count <- function() {
    votes <- unname(harnessr:::flow_count(list("Z\u00dcRICH", "z\u00fcrich", "Bern"))$votes)
    list(votes = votes, route = harnessr:::flow_route_name("\u00c9T\u00c9", c("\u00e9t\u00e9", "hiver")))
  }
  want <- list(votes = c(2L, 1L), route = "\u00e9t\u00e9")
  expect_identical(count(), want)
  expect_identical(withr::with_locale(c(LC_CTYPE = "C"), count()), want)
})

test_that("a round number is one answer and one route, however it is held", {
  say <- function(value) echo(function(i, c) value)
  got <- hr_flow_vote(list(a = say(1e5), b = say("100000"), c = say(250000)), name = "v")$run("x", list())
  expect_identical(got$answer, "100000")
  expect_identical(got$votes, c("100000" = 2L, "250000" = 1L))
  expect_identical(names(harnessr:::flow_count(list(100000L, 1e5, list(text = "100000")))$votes), "100000")
  route <- hr_flow_route(say(1e5), list("100000" = say("round"), "5" = say("five")), name = "r")
  expect_identical(route$run("x", list()), "round")
  expect_identical(harnessr:::flow_text(0.1 + 0.2), "0.3")
})

test_that("a missing vote or route in 64-bit integers is refused as any missing one", {
  voter <- function(n, v) hr_step(n, function(input, ctx) v)
  vote <- function(v) hr_flow_vote(list(a = voter("a", v), b = voter("b", as_int64(3)), c = voter("c", as_int64(3))),
                                   name = "v")
  for (none in list(NA, as_int64(NA))) {
    expect_error(vote(none)$run("x", list()), "must be one value", class = "hr_bad_flow")
  }
  expect_identical(vote(as_int64("9007199254740993"))$run("x", list())$answer, "3")
})

test_that("a ready-made flow with 64-bit integers has the hash an earlier version gave it, whatever its steps' names", {
  step <- function(n, k) hr_step(n, function(input, ctx) "yes", params = list(k = as_int64(k)))
  makes <- list(
    revise = function(k) hr_flow_revise(step("d", k), step("c", 2), step("r", 3), done = function(x) TRUE,
                                        name = "f", max_usd = 4),
    split = function(k) hr_flow_split(list(p = step("a", k), q = step("b", 2)), merge = step("m", 3), name = "f"),
    route = function(k) hr_flow_route(step("c", k), list(p = step("a", 5), q = step("b", 2)), name = "f"),
    vote = function(k) hr_flow_vote(list(p = step("a", k), q = step("b", 2)), name = "f"))
  for (what in names(makes)) for (value in c("5", "9007199254740993")) {
    was <- hashed_earlier(makes[[what]](value))$hash
    now <- makes[[what]](value)
    expect_false(was == now$hash, info = what)
    expect_true(was %in% attr(now, "hr_hash_was"), info = what)
    expect_false(was %in% attr(makes[[what]]("6"), "hr_hash_was"), info = what)
  }
})
