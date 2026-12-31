# The code of "What you can build" in map.Rmd. Each goal of build.csv has two
# pieces: goal-<goal> is a function of a client, and run-<goal> calls it with a
# stand-in for the model. The page prints this text and runs it when it is
# built, and tests/testthat/test-map.R runs it too.

## ---- goal-document
ask_document <- function(client) {
  chain <- hr_chain(
    ingest  = gr_step("ingest"),
    segment = gr_step("segment", method = "paragraph"),
    read    = gr_step("read", reader = "stuff"),
    name    = "mine")
  # gr_example() is the path of a short report. Put your own file there.
  chain$run(list(document = gr_example(),
                 question = "What was revenue in 2024?"),
            list(client = client, trace = hr_trace()))
}

## ---- run-document
client <- hr_mock_client("Revenue was 45.2 million dollars.")
answer <- ask_document(client)
answer$answer

## ---- goal-check
sort_message <- function(client) {
  teams <- c("delivery", "billing", "technical")
  send <- function(prompt, ctx) {
    res <- hr_call(ctx$client, prompt, trace = ctx$trace)
    if (!res$ok) stop(res$error)
    res$text
  }
  ask <- hr_step("ask", function(input, ctx) {
    prompt <- paste("Which team should answer this customer:",
                    "delivery, billing or technical? Message:", input)
    list(message = input, text = send(prompt, ctx))
  })
  # Ask once more when the reply is not one of the three words.
  check <- hr_step("check", function(input, ctx) {
    if (!input$text %in% teams) {
      prompt <- paste("Name the team in one word: delivery, billing or",
                      "technical. Message:", input$message)
      input$text <- send(prompt, ctx)
    }
    input$ok <- input$text %in% teams
    input
  })
  chain <- hr_chain(ask, check, name = "checked")
  chain$run("Hello, my parcel has not come.",
            list(client = client, trace = hr_trace()))
}

## ---- run-check
client <- hr_mock_client(function(messages, params) {
  prompt <- messages[[length(messages)]]$content
  if (grepl("one word", prompt)) "delivery"
  else "This is a question for the delivery team."
})
sorted <- sort_message(client)
sorted[c("text", "ok")]

## ---- goal-folder
tabulate_folder <- function(client) {
  # Two short reports. Put the path of your own folder there.
  folder <- tempfile("reports-")
  dir.create(folder)
  writeLines("Revenue was 45.2 million dollars.", file.path(folder, "north.txt"))
  writeLines("Revenue was 51.8 million dollars.", file.path(folder, "south.txt"))

  fields <- gr_fields(
    revenue = gr_field("Revenue in millions of dollars", type = "number"))
  plan <- gr_protocol("revenue",
                      question = "What was the revenue of each region?",
                      include  = "Reports a revenue figure",
                      fields   = fields)
  trace <- hr_trace()
  kept  <- gr_screen(folder, plan, client = client, trace = trace)
  found <- gr_extract(kept, plan, client = client, trace = trace)
  found$table
}

## ---- run-folder
client <- hr_mock_client(function(messages, params) {
  text <- paste(vapply(messages, function(m) m$content, ""), collapse = " ")
  line <- regmatches(text, regexpr("Revenue was [0-9.]+ million dollars[.]", text))
  if (params$schema_name == "screening") {
    sprintf(paste0('{"decision": "include", "reason": "It states revenue.", ',
                   '"criterion": "Reports a revenue figure", "quote": "%s"}'), line)
  } else {
    sprintf('{"revenue": %s, "revenue__quote": "%s"}',
            gsub("[^0-9]*([0-9.]+) .*", "\\1", line), line)
  }
})
table <- tabulate_folder(client)
table[, c("document", "revenue", "n_unverified", "status")]

## ---- goal-agent
run_agent <- function(client) {
  # This script makes `repo`, a small git repository with a test that fails.
  # Put the path of your own repository there. For a package, load it first:
  # test = c("Rscript", "-e", "testthat::test_local('.')").
  source(system.file("examples", "scripted-run.R", package = "harnessr"),
         local = TRUE)
  task <- ag_task(repo, "Make f() add one to its argument.",
                  test = "testthat", id = "add-one")
  settings <- hr_config("automated", context.strategy = "clear_tool_outputs")
  ag_run(task, client, settings, model = "mock-model",
         run_dir = tempfile("run-"))
}

## ---- run-agent
# The same script defines scripted_model(), which views the file and edits it.
source(system.file("examples", "scripted-run.R", package = "harnessr"),
       local = TRUE)
result <- run_agent(scripted_model())
result$status

## ---- goal-compare
compare_versions <- function(client) {
  version <- function(name, wording) {
    ask <- hr_step("ask", function(input, ctx) {
      res <- hr_call(ctx$client, paste(wording, "Message:", input),
                     trace = ctx$trace)
      if (!res$ok) stop(res$error)
      res$text
    })
    hr_chain(ask, name = name)
  }
  question <- "Which team answers this: delivery, billing or technical?"
  arms <- list(version("plain", question),
               version("one-word", paste(question, "Answer in one word.")))

  messages <- c(m1 = "Hello, my parcel has not come.",
                m2 = "The courier left a card and no parcel.",
                m3 = "Hello, I was charged twice.",
                m4 = "Please send me the invoice for May.",
                m5 = "Hello, the app closes when I open it.",
                m6 = "I cannot log in.")
  examples <- hr_reference(as.list(messages),
                           labels = rep(c("delivery", "billing", "technical"),
                                        each = 2),
                           cluster = names(messages), split = "test")
  right_team <- hr_scorer(function(item, output, label) {
    list(correct = identical(output, label), outcome = output, failure_kind = NA)
  }, name = "right_team")
  hr_benchmark(arms, examples, runs = 5, client = client, scorer = right_team,
               governor = hr_governor(max_calls = 100, max_cost_usd = 1))
}

## ---- run-compare
client <- hr_mock_client(function(messages, params) {
  prompt <- messages[[length(messages)]]$content
  team <- if (grepl("parcel", prompt)) "delivery"
          else if (grepl("charged|invoice", prompt)) "billing"
          else "technical"
  if (grepl("Hello", prompt) && !grepl("one word", prompt)) {
    paste("This is a question for the", team, "team.")
  } else team
})
bench <- compare_versions(client)
report <- hr_report(bench)
report$contrasts[, c("arm1", "arm2", "estimate", "lower", "upper")]
