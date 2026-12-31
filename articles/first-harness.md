# Your first harness: build it, change it, test it

A harness is the code around a language model: what you ask, what you do
with the reply, when you ask again and when you stop. This guide builds
a small one, changes a part of it and compares the versions.

The job is to sort customer messages. Each one goes to `delivery`,
`billing` or `technical`. You need R and harnessr ([how to install
it](https://elkronos.github.io/harnessr/articles/harnessr.html#installing)).
A stand-in plays the model, so the page runs offline and costs nothing.
If words such as *token* or *provider* are new to you, read “A few ideas
first” in
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
before this.

## One call

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
```

First the stand-in. It is an R function that gets the request and
returns a reply. This one finds the right team by a word in the message.
When the message starts with “Hello”, it replies with a whole sentence,
unless the prompt asks for one word. A real model can do that too: the
answer is right and your code cannot use it.

``` r

cl <- hr_mock_client(function(messages, params) {
  prompt  <- messages[[length(messages)]]$content
  message <- sub(".*Message: ", "", prompt)
  team <- if (grepl("parcel|courier|arrive", message)) "delivery"
          else if (grepl("invoice|charged|refund", message)) "billing"
          else "technical"
  if (grepl("^Hello", message) && !grepl("one word", prompt)) {
    paste0("This is a question for the ", team, " team.")
  } else team
})
```

Now one request. The trace is the record of what was sent, what came
back and what it cost:

``` r

wording <- "Which team should answer this customer: delivery, billing or technical?"
message <- "Hello, my parcel has not come."

trace <- hr_trace()
res <- hr_call(cl, paste(wording, "Message:", message), trace = trace)
res$ok
#> [1] TRUE
res$text
#> [1] "This is a question for the delivery team."
```

`res$ok` says that a reply came back. It does not say that the reply is
one of your three words, and here it is not.

## The call as a step

A step is an R function of `(input, ctx)`. `input` is what the step
before it returned, or your own input for the first step. `ctx` is a
list with what the whole run shares, such as the client and the trace.
[`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md)
gives the function a name:

``` r

send <- function(prompt, ctx) {
  res <- hr_call(ctx$client, prompt, trace = ctx$trace)
  if (!res$ok) stop(res$error)
  res$text
}

ask <- hr_step("ask", function(input, ctx) {
  list(message = input, text = send(paste(wording, "Message:", input), ctx))
})
```

`send()` does two things you want in each step that asks a model. It
passes `ctx$trace`, so harnessr records the request and counts it
against the limits. It stops when the request failed, so the next step
never works on an empty reply.

The step returns the message with the reply, because the next step needs
both.

## A chain with a check

The check is a second step. It looks at the reply in R, which costs
nothing, and asks once more only when the reply is not one of the three
words:

``` r

teams <- c("delivery", "billing", "technical")

check <- hr_step("check", function(input, ctx) {
  if (!input$text %in% teams) {
    input$text <- send(paste("Name the team in one word: delivery, billing or technical.",
                             "Message:", input$message), ctx)
  }
  input
})
```

[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
joins steps. Make two versions, one without the check and one with it:

``` r

plain   <- hr_chain(ask, name = "plain")
checked <- hr_chain(ask, check, name = "checked")
```

## Run it on your own input

A chain has a function `run()`. Give it one input and the list that
becomes `ctx`:

``` r

trace <- hr_trace()
out <- checked$run(message, list(client = cl, trace = trace))
out$text
#> [1] "delivery"
as.data.frame(trace)[, c("tokens_in", "tokens_out")]
#>   tokens_in tokens_out
#> 1        29         14
#> 2        27          5
```

The trace has two rows, so the check asked again. This is a harness you
can use: put `checked$run()` in a loop or a script of your own. For a
real model, replace `cl` with a client from
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md);
“Connecting to a model” in
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
covers the key, the prices and a first paid question.

## Compare the two versions

One message shows that the check works. It does not show how often you
need it. For that you need messages whose right answer you know. Here
are twelve:

``` r

examples <- read.csv(strip.white = TRUE, text = "
label,     message
delivery,  Hello my parcel has not come.
delivery,  The courier left a card and no parcel.
delivery,  When will my order arrive?
delivery,  My parcel went to the wrong house.
billing,   Hello I was charged twice.
billing,   Please send me the invoice for May.
billing,   I am still waiting for my refund.
billing,   The invoice has the wrong address.
technical, Hello the app closes when I open it.
technical, I cannot log in.
technical, The search page stays empty.
technical, The app shows an error after the update.
")
ids <- sprintf("m%02d", seq_len(nrow(examples)))
ref <- hr_reference(setNames(as.list(examples$message), ids), labels = examples$label,
                    cluster = ids, split = "test")
```

[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
holds the items and their right answers. `cluster` names the items that
belong together, such as several questions about one document. These
messages have nothing to do with each other, so each is a cluster of its
own. `split = "test"` marks them as items a report may use.

A scorer says when an output is right. It gets the item, what the chain
returned and the label:

``` r

right_team <- hr_scorer(function(item, output, label) {
  list(correct = identical(output$text, label), outcome = output$text, failure_kind = NA)
}, name = "right_team")
```

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
runs each version on each message five times, because a real model does
not give the same reply each time. All runs together stay within one
limit:

``` r

bench <- hr_benchmark(list(plain, checked), ref, runs = 5, client = cl, scorer = right_team,
                      governor = hr_governor(max_calls = 200, max_cost_usd = 1))
bench
#> <hr_bench> 2 arm(s) x 12 item(s) in 12 cluster(s) x 5 run(s); split test; scorer right_team
#>  arm     accuracy runs wrong failed budget_stop usd   
#>  plain   0.750    60   15    0      0           0.0000
#>  checked 1.000    60    0    0      0           0.0000
#>   cost: $0.0000 across mock-model, prices as of 2026-12
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
```

Two versions, twelve messages and five runs make 120 runs. A run of
`checked` can send two requests, so 200 calls leave room for the ones
that do.

[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
adds the intervals:

``` r

report <- hr_report(bench)
report$contrasts[, c("arm1", "arm2", "estimate", "lower", "upper")]
#>    arm1    arm2 estimate      lower      upper
#> 1 plain checked    -0.25 -0.5373568 0.03735675
```

`plain` is right on 9 of 12 messages and `checked` on all of them.
`estimate` is the difference, `plain` minus `checked`, and `lower` and
`upper` give its 95% interval. The interval runs from below 0 to above
it, so these twelve messages do not settle which version is better.
Print `report` to see the rest: the interval of each version, how often
a version changed its answer from run to run, and the cost.

## Change one thing

Before you add more steps, try a smaller change. Perhaps the prompt
should ask for one word in the first place. Write the new step and put
it where the old one stood:

``` r

ask_short <- hr_step("ask", function(input, ctx) {
  prompt <- paste(wording, "Answer in one word. Message:", input)
  list(message = input, text = send(prompt, ctx))
})
one_word <- hr_chain(plain, ask = ask_short, name = "one-word")
```

Given a chain first,
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
makes a new one from it: `ask = ask_short` replaces the step `ask`, and
`ask = NULL` would drop it. Now compare all three:

``` r

bench <- hr_benchmark(list(plain, checked, one_word), ref, runs = 5, client = cl,
                      scorer = right_team,
                      governor = hr_governor(max_calls = 300, max_cost_usd = 1))
report <- hr_report(bench)
report$accuracy[, c("arm", "estimate", "lower", "upper")]
#>        arm estimate     lower     upper
#> 1    plain     0.75 0.3931818 0.9328416
#> 2  checked     1.00 0.7790778 1.0000000
#> 3 one-word     1.00 0.7790778 1.0000000
report$contrasts[, c("arm1", "arm2", "estimate", "lower", "upper")]
#>      arm1     arm2 estimate      lower      upper
#> 1   plain  checked    -0.25 -0.5373568 0.03735675
#> 2   plain one-word    -0.25 -0.5373568 0.03735675
#> 3 checked one-word     0.00 -0.2875943 0.28759434
aggregate(cbind(tokens_in, tokens_out) ~ arm, bench, mean)
#>        arm tokens_in tokens_out
#> 1  checked  35.66667   8.750000
#> 2 one-word  33.75000   5.333333
#> 3    plain  29.00000   7.416667
```

The last table gives the tokens of an average run, which is what you pay
for with a real model. `bench$usd` has the cost itself once the model
has a price; the stand-in costs 0.

## What you may conclude

- **Twelve messages do not show a difference.** Both intervals against
  `plain` include 0. You need more messages.
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  gives the smallest difference that a number of messages can show;
  “Planning the size” in
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  explains how to use it.
- **The smaller change did as well as the check in this example**, with
  one request per message. Try a change to the prompt beside each step
  you think of adding.
- **The numbers say nothing about a real model.** The stand-in was
  written to fail on “Hello” and to obey “one word”. Run the same code
  with a client of your own and your own messages to learn something
  about your work.
- **Keep some messages back.** If you change the prompt until it does
  well on these twelve, test the final version on messages you have not
  looked at.
- **The scorer and the check look at different things.** The check asks
  whether the reply is one of the three words, and the scorer whether it
  is the right one. If both asked the same, the version with the check
  could hardly lose.

To try several wordings at once, make the wording a setting of the step,
with
`schema = hr_schema(hr_param("wording", "string", default = wording))`,
and read it as `ctx$step_params$wording`.
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
then builds one version per value:

``` r

ask_set <- hr_step("ask", function(input, ctx) {
  list(message = input, text = send(paste(ctx$step_params$wording, "Message:", input), ctx))
}, schema = hr_schema(hr_param("wording", "string", default = wording)))

versions <- hr_sweep(hr_chain(ask_set, name = "sort"),
                     data.frame(ask.wording = c(wording, paste(wording, "Answer in one word."))),
                     name = c("long-reply", "short-reply"))
names(versions)
#> [1] "long-reply"  "short-reply"
```

Give `versions` to
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
in place of the list above.

## Exchange or add a part

The rest of harnessr plugs into the same places. Each row is one part
and where to read about it:

| Part | What it does in your chain | Read |
|----|----|----|
| a document step | reads a file, cuts it up and answers from it: [`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md) | [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md) |
| a tool | lets the model call an R function of yours before it answers: [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md) | “Tool calls” in [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md) |
| a verifier | gives a check a name, so that a coding agent can use it too: [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md) with the kind `"verifier"` | “A verifier” in [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md) |
| a coding agent | changes a repository and runs its tests: [`ag_step()`](https://elkronos.github.io/harnessr/reference/ag_step.md) | “Use agents as steps” in [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md) |
| a person’s approval | stops before a step until someone answers: `wait_for = "person"` in [`hr_node()`](https://elkronos.github.io/harnessr/reference/hr_node.md) | “Ask a person first” in [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md) |

A person’s approval needs
[`hr_flow()`](https://elkronos.github.io/harnessr/reference/hr_flow.md)
in place of
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md).
It takes the same steps, and it can also repeat a step or skip one.

## Next

- [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md):
  branches, loops, limits, approval and agents, starting from two steps
  like these.
- [`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md):
  readers, tools and other parts of your own, used like the built-in
  ones.
- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md):
  how many items you need, how to read a report and what you may claim
  from it.
