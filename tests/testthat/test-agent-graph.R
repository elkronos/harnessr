# test-agent-graph.R: teams and swarms drawn with hr_graph().

graph_team <- function(shape = "subagents", ...) {
  reply <- function(first, then, after = "<message") {
    hr_mock_client(function(m, p) if (grepl(after, m[[2]]$content, fixed = TRUE)) then else first)
  }
  ag_team(lead = ag_step("lead", "Plan.", client = reply("TO: a\nFind x.\nTO: b\nFind y.", "Both found.\nDONE")),
          a = ag_step("a", "Look.", client = hr_mock_client("x is 1")),
          b = ag_step("b", "Look too.", client = hr_mock_client("y is 2"), model = "graph-small"),
          shape = shape, max_usd = 1, ...)
}
graph_run_team <- function(team) hr_flow(team = team, name = "t", max_usd = 1)$run("Q", list(trace = hr_trace()))

test_that("a team is drawn with its links, before and after it ran", {
  hr_register_model("graph-small", context_window = 1e5, max_output = 1000, input_usd = 1, output_usd = 1)
  team <- graph_team()
  g <- hr_graph(team)
  expect_identical(g$nodes$id, c("lead", "a", "b"))
  expect_identical(g$nodes$job, c("Plan.", "Look.", "Look too."))
  expect_match(g$nodes$notes[3], "graph-small")
  expect_setequal(paste(g$links$from, g$links$to), c("lead a", "lead b", "a lead", "b lead"))
  got <- graph_run_team(team)
  r <- hr_graph(team, run = got)$run
  # The lead works, gives jobs, the two work, answer, and the lead ends it.
  expect_identical(unique(r$label), c("Round 1: lead", "Round 1: messages", "Round 1: a, b", "Round 2: lead",
                                      "The team stopped: done"))
  expect_identical(unique(r$moment), 1:6)
  expect_identical(r$text[r$moment == 2L], got$messages$text[got$messages$from == "lead"])
  expect_identical(r$text[r$moment == 5L], "Both found.")
  expect_error(hr_graph(team, run = "x"), class = "gr_bad_setting")
  expect_error(hr_graph(team, runs = got), class = "gr_bad_setting")
  other <- ag_team(p = ag_step("p", "P."), q = ag_step("q", "Q."), shape = "peers", max_usd = 1)
  expect_error(hr_graph(other, run = got), "other agents", class = "gr_bad_setting")
})

test_that("the code a changed team is written as makes that team", {
  team <- graph_team("network", links = data.frame(from = c("lead", "a"), to = c("a", "b")), rounds = 4)
  g <- hr_graph(team, edit = TRUE)
  fill <- function(t, with) {
    for (k in names(with)) t <- gsub(paste0("{", k, "}"), with[[k]], t, fixed = TRUE)
    t
  }
  q <- function(x) paste(encodeString(x, quote = "\""), collapse = ", ")
  nodes <- vapply(seq_len(3), function(i) {
    fill(g$edit$node, list(name = g$nodes$id[i], id = q(g$nodes$id[i]), job = q(g$nodes$job[i])))
  }, "")
  code <- fill(g$edit$whole, list(from = q(g$links$from), to = q(g$links$to), nodes = paste(nodes, collapse = "\n")))
  env <- new.env(parent = asNamespace("harnessr"))
  eval(parse(text = code), env)
  p <- attr(env$team, "params")
  expect_identical(p$links, attr(team, "params")$links)
  expect_equal(p$rounds, 4)
  expect_identical(vapply(p$agents, function(a) a$params$job, ""), c(lead = "Plan.", a = "Look.", b = "Look too."))
  # An agent under the name of an argument would be taken for it.
  expect_true(all(c("shape", "links", "rounds", "max_usd", "harness") %in% unlist(g$edit$taken)))
  expect_error(hr_graph(team, edit = TRUE, run = graph_run_team(team)), "not both", class = "gr_bad_setting")
  expect_error(hr_graph(team, edit = 1), class = "gr_bad_setting")
})

test_that("a swarm is drawn with its plan and what was merged", {
  swarm <- function(plan = NULL) {
    structure(data.frame(task = c("one", "planner"), status = c("passed", "failed"), files = c("R/a.R;R/b.R", ""),
                         spent_usd = c(0.5, 0), stringsAsFactors = FALSE),
              class = c("ag_swarm", "data.frame"), dir = tempdir(), plan = plan)
  }
  g <- hr_graph(swarm())
  expect_identical(g$nodes$id, c("one", "planner"))
  expect_identical(nrow(g$links), 0L)
  done <- structure(list(status = "passed", merged = "one", left_out = list(planner = "it ended as failed")),
                    class = c("ag_swarm_combined", "ag_result"))
  g <- hr_graph(swarm(list(outcome = "divided", note = NA)), combined = done)
  # A task may be called what another box is called.
  expect_identical(g$nodes$id, c("planner 1", "one", "planner", "merge and test"))
  expect_identical(g$links$label[g$links$to == "merge and test"], c(NA, "left out"))
  expect_identical(unique(g$run$moment), 1:4)
  expect_match(utils::tail(g$run$text, 1), "Left out planner: it ended as failed", fixed = TRUE)
  expect_error(hr_graph(swarm(), combined = list()), class = "gr_bad_setting")
  done$merged <- "elsewhere"
  expect_error(hr_graph(swarm(), combined = done), "another swarm", class = "gr_bad_setting")
})

test_that("a lead's last answer comes after the work, and a bare DONE is not its older reply", {
  reply <- function(first, then, after = "<message") {
    hr_mock_client(function(m, p) if (grepl(after, m[[2]]$content, fixed = TRUE)) then else first)
  }
  short <- ag_team(boss = ag_step("boss", "Plan.", client = reply("TO: a\nFind x.", "It is 1.")),
                   a = ag_step("a", "Look.", client = hr_mock_client("x is 1")), rounds = 1, max_usd = 1)
  r <- hr_graph(short, run = graph_run_team(short))$run
  expect_identical(r$label[1:5],
                   c("Round 1: boss", "Round 1: messages", "Round 1: a", "Round 1: messages", "Round 1: boss"))
  expect_identical(r$text[5], "It is 1.")

  net <- ag_team(make = ag_step("make", "Make.", client = reply("sum(x)", "sum(x, na.rm = TRUE)", "from=\"test\"")),
                 test = ag_step("test", "Test.", client = reply("It fails.", "DONE", "na.rm")),
                 shape = "network", links = data.frame(from = c("make", "test"), to = c("test", "make")),
                 rounds = 5, max_usd = 1)
  r <- hr_graph(net, run = graph_run_team(net))$run
  expect_identical(utils::tail(r$text[r$from %in% "test"], 1), "Had nothing new to say.")
})

test_that("a team's reply with a credential in it is withheld from the page", {
  withr::with_envvar(c(OPENAI_API_KEY = "sk-not-a-real-key-123"), {
    team <- ag_team(lead = ag_step("lead", "Plan.", client = hr_mock_client("The key is sk-not-a-real-key-123\nDONE")),
                    a = ag_step("a", "Look.", client = hr_mock_client("x")), max_usd = 1)
    g <- hr_graph(team, run = graph_run_team(team))
    expect_false(any(grepl("sk-not", g$run$text, fixed = TRUE)))
    expect_true(any(grepl("withheld", g$run$text, fixed = TRUE)))
  })
})

test_that("a task of a swarm that never started is not shown as given to an agent", {
  s <- structure(data.frame(task = c("one", "two"), status = c("passed", "not_started"), files = "", spent_usd = 0),
                 class = c("ag_swarm", "data.frame"), dir = tempdir())
  g <- hr_graph(s)
  expect_identical(g$run$to[g$run$moment == 1L], "one")
  expect_match(g$nodes$notes[2], "^Not started")
})
