# test-graph.R: hr_graph(), which draws a flow and replays a run, and
# hr_flow_log(), which keeps what each step was given and returned.

graph_flow <- function(...) {
  draft <- hr_step("draft", function(input, ctx) list(text = input, passed = FALSE))
  check <- hr_step("check", function(input, ctx) {
    input$passed <- nchar(input$text) >= 6
    input
  })
  longer <- hr_step("longer", function(input, ctx) {
    input$text <- paste0(input$text, "!")
    input
  })
  final <- hr_step("final", function(input, ctx) input$text)
  hr_flow(draft, check,
          longer = hr_node(longer, back_to = "check", when = function(x) !x$passed, max_times = 5),
          final, name = "long-enough", max_usd = 1, ...)
}
graph_id <- function(n) hr_step(n, function(input, ctx) n)

# The data a page holds, read back from its markup.
graph_data <- function(g) {
  page <- xml2::read_html(graph_markup(g))
  jsonlite::fromJSON(xml2::xml_text(xml2::xml_find_first(page, "//script[@type='application/json']")))
}

test_that("a log keeps what each step was given and returned", {
  log <- hr_flow_log()
  expect_identical(nrow(as.data.frame(log)), 0L)
  flow <- graph_flow()
  expect_identical(flow$run("hello", list(flow_log = log)), flow$run("hello", list()))
  d <- as.data.frame(log)
  expect_identical(d$step, c("draft", "check", "longer", "check", "longer", "final"))
  expect_identical(d$outcome, c("ran", "ran", "ran", "ran", "skipped", "ran"))
  expect_identical(d$pass, c(1L, 1L, 1L, 2L, 2L, 1L))
  # The second check is given what the loop sent back, not the draft.
  expect_identical(d$from, c("", "draft", "check", "longer", "check", "check"))
  expect_identical(d$given[1], "hello")
  expect_identical(d$given[4], "text: hello!\npassed: FALSE")
  expect_identical(d$returned[c(5, 6)], c(NA, "hello!"))
  expect_output(print(log), "1 run\\(s\\), 6 step\\(s\\) noted")
})

test_that("a log notes a step that failed, one that waits and one saved before", {
  log <- hr_flow_log()
  bad <- hr_flow(graph_id("a"), hr_step("b", function(input, ctx) stop("no")), name = "bad")
  expect_error(bad$run("x", list(flow_log = log)), "no")
  expect_identical(as.data.frame(log)$outcome, c("ran", "unfinished"))
  expect_match(hr_graph(bad, run = log)$run$text[4], "stopped before")

  dir <- withr::local_tempdir()
  log <- hr_flow_log()
  waits <- hr_flow(graph_id("a"), b = hr_node(graph_id("b"), wait_for = "person"), name = "waits", save_dir = dir)
  expect_error(waits$run("x", list(flow_log = log)), class = "hr_flow_waits")
  expect_identical(as.data.frame(log)$outcome, c("ran", "asked"))
  hr_flow_answer(dir, "b")
  waits$run("x", list(flow_log = log))
  d <- as.data.frame(log)
  expect_identical(d$outcome[d$run == 2L], c("saved", "ran"))
  # The latest run is the one replayed.
  expect_match(hr_graph(waits, run = log)$run$label[2], "saved before")
})

test_that("a flow in a step is noted under its own name, and steps in processes are noted too", {
  log <- hr_flow_log()
  inner <- hr_flow(graph_id("in"), name = "inner")
  outer <- hr_flow(hr_step("out", function(input, ctx) inner$run(input, ctx)), name = "outer")
  outer$run("x", list(flow_log = log))
  d <- as.data.frame(log)
  expect_identical(d$flow, c("outer", "inner"))
  expect_identical(d$run, 1:2)
  expect_identical(hr_graph(outer, run = log)$nodes$id, "out")

  skip_if_not_installed("future.apply")
  skip_on_cran()
  log <- hr_flow_log()
  both <- hr_flow(a = hr_node(graph_id("a"), after = character(0)), b = hr_node(graph_id("b"), after = character(0)),
                  c = hr_node(graph_id("c"), after = c("a", "b")), name = "both", max_usd = 1, workers = 2)
  both$run("x", list(flow_log = log))
  d <- as.data.frame(log)
  expect_identical(d$returned, c("a", "b", "c"))
  expect_identical(d$from[3], "a;b")
})

test_that("a log cuts long text and withholds a credential and a held result", {
  log <- hr_flow_log(max_chars = 10)
  flow <- hr_flow(hr_step("a", function(input, ctx) strrep("z", 50)), name = "f")
  flow$run("x", list(flow_log = log))
  expect_identical(as.data.frame(log)$returned, paste0(strrep("z", 10), "\n[cut: 50 characters in all]"))
  withr::with_envvar(c(OPENAI_API_KEY = "sk-not-a-real-key-123"), {
    log <- hr_flow_log()
    hr_flow(hr_step("a", function(input, ctx) paste("key", Sys.getenv("OPENAI_API_KEY"))), name = "f")$run(
      "x", list(flow_log = log))
    expect_match(as.data.frame(log)$returned, "withheld")
  })
  held <- hr_step_command("h", c(file.path(R.home("bin"), "Rscript"), "-e", "cat('score')"), held = TRUE)
  log <- hr_flow_log()
  hr_flow(graph_id("a"), held, name = "f")$run("x", list(flow_log = log))
  expect_match(as.data.frame(log)$returned[2], "^\\[held")
  expect_error(hr_flow_log(0), class = "gr_bad_setting")
  expect_error(flow$run("x", list(flow_log = "log")), class = "gr_bad_setting")
})

test_that("any value a step returns becomes text", {
  values <- list(NULL, NA, 1:3, c(a = 1.5), "x", list(), list(1, b = "y", c = list(1, 2)), mtcars, sum, globalenv(),
                 structure(list(text = "said"), class = "reply"), structure(list(1), class = "other"), as.Date("2026-01-02"),
                 factor("lev"), quote(a + b), "\xff\xfe")
  got <- vapply(values, flow_log_text, "", max = 100)
  expect_identical(got[c(1:6)], c("NULL", "NA", "1, 2, 3", "1.5", "x", "an empty list"))
  expect_identical(got[7], "1\nb: y\nc: a list of 2")
  expect_identical(got[c(11, 12, 13, 14)], c("said", "<other>", "2026-01-02", "lev"))
  expect_true(all(validUTF8(got)))
})

test_that("a graph has a box for each step and a link for each way between them", {
  g <- hr_graph(graph_flow())
  expect_s3_class(g, "hr_graph")
  expect_identical(g$title, "long-enough")
  expect_identical(g$nodes$id, c("draft", "check", "longer", "final"))
  expect_identical(paste(g$links$from, g$links$to, g$links$type),
                   c("draft check then", "check longer if", "longer check back", "check final then"))
  expect_identical(g$links$label[2:3], c("if !x$passed", "at most 5 times"))
  expect_match(g$nodes$notes[3], "Goes back to check at most 5 times. Then the flow stops with an error.", fixed = TRUE)
  expect_null(g$run)
  expect_output(print(g), "check -> longer \\(if !x\\$passed\\)")
  # A chain is drawn too, and one step alone.
  expect_identical(hr_graph(hr_chain(graph_id("a"), graph_id("b"), name = "c"))$links$to, "b")
  expect_identical(nrow(hr_graph(hr_flow(graph_id("a"), name = "one"))$links), 0L)
})

test_that("a run is replayed as moments along the links that carried it", {
  log <- hr_flow_log()
  flow <- graph_flow()
  flow$run("hello", list(flow_log = log))
  g <- hr_graph(flow, run = log)
  r <- g$run
  expect_identical(r$moment, 1:11)
  expect_identical(r$label[c(1, 2, 3, 7, 9)],
                   c("draft is given the item", "draft returned", "To check", "To check", "longer was skipped"))
  moved <- !is.na(r$from) & !is.na(r$to)
  expect_true(all(paste(r$from, r$to)[moved] %in% paste(g$links$from, g$links$to)))
  expect_identical(r$from[7], "longer")
  expect_identical(utils::tail(r$text, 1), "hello!")
  expect_error(hr_graph(flow, run = hr_flow_log()), "no run of the flow", class = "gr_bad_setting")
  expect_error(hr_graph(flow, run = list()), class = "gr_bad_setting")
  other <- hr_flow(graph_id("z"), name = "long-enough")
  expect_error(hr_graph(other, run = log), "which this flow does not have", class = "gr_bad_setting")
  expect_error(hr_graph(hr_chain(graph_id("a"), name = "c"), run = log), "for a flow", class = "gr_bad_setting")
})

test_that("links in a data frame are drawn, and what cannot be is refused", {
  g <- hr_graph(data.frame(from = c("a", "b"), to = c("b", "c")))
  expect_identical(g$nodes$id, c("a", "b", "c"))
  expect_error(hr_graph(data.frame(a = 1)), class = "gr_bad_setting")
  expect_error(hr_graph(data.frame(from = "a", to = NA)), class = "gr_bad_setting")
  expect_error(hr_graph(data.frame(from = "a", to = "b"), nodes = data.frame(id = "a")), "'b'", class = "gr_bad_setting")
  expect_error(hr_graph(data.frame(from = "a", to = "b", type = "x")), class = "gr_bad_setting")
  expect_error(hr_graph(data.frame(from = character(0), to = character(0))), "nothing to draw", class = "gr_bad_setting")
  expect_error(hr_graph(data.frame(from = "a", to = "b"), run = data.frame(moment = 1, from = "q", to = NA, text = "")),
               "'q'", class = "gr_bad_setting")
  expect_error(hr_graph(data.frame(from = "a", to = "b"), runs = 1), "`runs`", class = "gr_bad_setting")
  expect_error(hr_graph("a"), class = "gr_bad_setting")
  expect_error(hr_graph(hr_arm("plain", function(x, ctx) x)), "no steps to draw", class = "gr_bad_setting")
})

test_that("text from a model stays text in the page", {
  skip_if_not_installed("xml2")
  evil <- "</script><script>alert(1)</script> <!-- & \"q\" \n\n x"
  links <- data.frame(from = "a<b>", to = "c", label = "<i>")
  g <- hr_graph(links, run = data.frame(moment = 1, from = "a<b>", to = NA, text = evil), title = "<b>T</b>")
  page <- xml2::read_html(graph_markup(g))
  expect_length(xml2::xml_find_all(page, "//script"), 1L)
  expect_length(xml2::xml_find_all(page, "//b | //i"), 0L)
  expect_identical(graph_data(g)$run$text, evil)
  # A blank line would end the raw block of an R Markdown page.
  expect_no_match(graph_markup(g), "\n\\s*\n")
})

test_that("a graph is written as one file that asks for nothing outside it", {
  skip_if_not_installed("xml2")
  file <- file.path(withr::local_tempdir(), "new", "g.html")
  expect_identical(expect_invisible(hr_graph(graph_flow(), path = file)), file)
  page <- xml2::read_html(file)
  expect_length(xml2::xml_find_all(page, "//link | //img | //*[@src]"), 0L)
  script <- readLines(system.file("graph", "graph.js", package = "harnessr"))
  expect_false(any(grepl("innerHTML|insertAdjacentHTML|eval\\(|fetch\\(|XMLHttpRequest", script)))
  expect_false(any(grepl("url(", readLines(system.file("graph", "graph.css", package = "harnessr")), fixed = TRUE)))
})

test_that("a page of R Markdown shows the graph, once with what it needs", {
  skip_if_not_installed("rmarkdown")
  skip_if_not(rmarkdown::pandoc_available())
  dir <- withr::local_tempdir()
  rmd <- file.path(dir, "p.Rmd")
  one <- c("```{r, echo = FALSE}", "harnessr::hr_graph(data.frame(from = 'a', to = 'b'))", "```", "")
  writeLines(c("---", "title: T", "---", "", one, one), rmd)
  out <- rmarkdown::render(rmd, "html_document", quiet = TRUE, output_options = list(self_contained = FALSE))
  page <- xml2::read_html(out)
  expect_length(xml2::xml_find_all(page, "//div[@class='hr-graph']"), 2L)
  expect_length(xml2::xml_find_all(page, "//script[contains(@src, 'graph.js')]"), 1L)
  md <- rmarkdown::render(rmd, "md_document", quiet = TRUE)
  expect_match(paste(readLines(md), collapse = "\n"), "a -> b", fixed = TRUE)
})
