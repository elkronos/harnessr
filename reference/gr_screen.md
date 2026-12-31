# Decide which documents a review should read

The stage before
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
It makes one model call per document and records a decision and a reason
for each, without dropping any document.

## Usage

``` r
gr_screen(
  sources,
  protocol = NULL,
  question = NULL,
  include = NULL,
  exclude = NULL,
  recipe = "research",
  client = NULL,
  store = NULL,
  screen_tokens = NULL,
  on_error = c("continue", "stop"),
  max_total_usd = NULL,
  max_total_calls = NULL,
  keep_answers = FALSE,
  recursive = FALSE,
  trace = NULL,
  criteria_schema = c("decision", "per_criterion"),
  samples = 1L,
  sample_rule = c("include_if_any", "majority", "k_of_n"),
  sample_k = NULL,
  unclear = c("forward", "redraw", "second_model"),
  second_model = NULL,
  stop_rule = c("advise", "act"),
  stop_target = 0.95,
  stop_alpha = 0.05,
  screen_on = c("documents", "abstracts"),
  concurrent = 1L,
  ...
)
```

## Arguments

- sources:

  As
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md):
  file paths, a directory, or raw text; or a
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md).

- protocol:

  A
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
  carrying the criteria and the review question. Give this, or
  `include`/`exclude` directly.

- question, include, exclude:

  The review question and the criteria, if you are not passing a
  protocol. Each criterion is one statement a document either meets or
  does not.

- recipe, client, store, on_error, max_total_usd, recursive,
  keep_answers:

  As
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
  The default recipe removes captions, and the reference list with all
  that follows it, before the model sees the text; `clean = "standard"`
  keeps them.

- screen_tokens:

  Cap what the model is shown, in tokens, counted from the start of the
  document. Leaving it unset shows as much as the model's context
  allows. Setting it to a few hundred gives title-and-abstract
  screening: cheaper, and closer to what a human screener sees at this
  stage. The opening is whole chunks while they fit; when the first
  chunk is longer than the cap on its own (a structural chunk of title,
  abstract and introduction can be), it is cut to the cap and that is
  what is screened. A cap too small to show any of the document at all
  fails the document, with an `error` naming `screen_tokens`. Either way
  the `truncated` and `seen_tokens` columns say what the model read.

- max_total_calls, trace:

  As
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
  Pass the same `trace` to
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  and it accumulates the whole review, while each stage keeps its own
  for its own cost and its own ceiling.

- criteria_schema:

  What each screening reply holds. `"decision"` (the default) asks for a
  decision, a reason, the deciding criterion and a quote.
  `"per_criterion"` also asks, for every criterion, whether the excerpt
  shows it `"met"`, `"not_met"` or `"not_reported"`, and adds a
  `criteria_status` column to the table (`"criterion: status"` pairs,
  separated by `"; "`). An exclusion then needs an inclusion criterion
  `"not_met"` or an exclusion criterion `"met"`: a reply that excludes
  with none of either, as when a criterion is not reported and none is
  not met, is recorded as `"unclear"`, for a person to decide, with a
  reason that says so. It changes the request (the schema and the
  criteria message). Untested.

- samples:

  How many times each document's screening request is sent, from 1
  to 20. At 1 (the default) it is sent once. Above 1 it is sent that
  many times, each a separate draw (a cache keeps each), and the draws
  are combined by `sample_rule`; the table gains `sample_decisions`
  (each draw's decision, `"none"` for one not read) and `include_share`
  (the share of draws read that included). It multiplies the screening
  requests by `samples`. In run r of
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  the draws are numbered (r - 1) \* samples + 1 to r \* samples, so each
  run sends its own draws. Untested.

- sample_rule:

  How draws are combined when `samples` is above 1. `"include_if_any"`
  (the default) includes a document any draw included, excludes one only
  when every draw was read and excluded it, and sends the rest to a
  person as `"unclear"`, so a study one draw would keep is not lost to
  the others. `"majority"` takes the decision more than half of all the
  draws sent gave, where a draw that was not read counts toward the
  total and toward no decision, and sends the rest to a person as
  `"unclear"`: a tie, a three-way split, or too few draws read to make a
  majority. `"k_of_n"` includes a document when at least `sample_k`
  draws included it, excludes one only when every draw was read and
  excluded it, and sends the rest to a person as `"unclear"`. The
  reason, criterion and quote are the first draw's that gave the
  decision kept. Untested.

- sample_k:

  Under `sample_rule = "k_of_n"`, how many draws must include a document
  for it to be included: a whole number from 1 to `samples`. `k_of_n`
  needs it, and the other rules take none. At 1 it decides as
  `"include_if_any"` does; at `samples` a document is included only when
  every draw included it. Untested.

- unclear:

  What happens to a record left `"unclear"`. `"forward"` (the default)
  leaves it for a person. `"redraw"` asks twice more and takes the
  decision both draws gave. `"second_model"` asks `second_model` once
  and takes its decision. See "Settling unclear records without a
  person".

- second_model:

  Under `unclear = "second_model"`, a list with `model`, the model's id,
  and optionally `client`, an
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  for it (the screening's own client otherwise).

- stop_rule:

  `"advise"` (the default) screens every source; run
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  yourself to see whether it could have stopped. `"act"` stops once that
  test holds. See "Stopping early".

- stop_target, stop_alpha:

  Under `stop_rule = "act"`, the `target` recall and the `alpha` of
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md).

- screen_on:

  `"documents"` (the default) screens the opening of each document.
  `"abstracts"` screens the titles and abstracts in a
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
  before any full text is downloaded. See "Screening titles and
  abstracts".

- concurrent:

  How many documents may have a request in flight at once, from 1 (the
  default) to 32. See "Several requests at once".

- ...:

  Recipe overrides, as in
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).

## Value

An object of class `gr_screening`:

- `table`:

  One row per document: `document`, `document_id`, `decision`, `reason`,
  `criterion`, `criterion_valid`, `quote`, `verified`, `seen_tokens`,
  `document_tokens`, `truncated`, `status`, `duplicate_of`, `error`.

- `included`:

  The distinct sources whose decision was `"include"` (the paths, not
  the display labels). Duplicates are left out; they are the same study,
  and `table` still has their rows.
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  takes this, but prefer handing it the whole screening object: a
  character vector of paths cannot carry the search, so
  `gr_extract(screened)` keeps it and `gr_extract(screened$included)`
  does not.

- `forward`:

  The distinct sources kept for full text: `"include"` and `"unclear"`.
  An unclear record is a deferral, not an exclusion, so this is the set
  a review should read next, and the one `gr_extract(screened)` reads.
  Before 0.9.0 that read `included`.

- `deferred`:

  The distinct sources whose decision was `"unclear"`: the ones a person
  still has to decide, with
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md).

- `sources`:

  Every source, one per row of `table`, so that
  [`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
  can rebuild the sets above.

- `records`:

  The
  [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  the run was made over, or `NULL`.

- `screen_on`:

  Only under `screen_on = "abstracts"`, that value. `table` then also
  has `record_id`, `title` and `has_abstract`, and `included`, `forward`
  and `deferred` are record sets.

- `sampling`:

  Only when `samples` is above 1: a list of `samples`, `sample_rule`
  and, under `"k_of_n"`, `sample_k`, the rule that turned the draws in
  `sample_decisions` into `decision`.

- `second_look`:

  Only when `unclear` is not `"forward"`: a list of `how`, `model`,
  `tried`, `settled` and `table`, the second look's own table.

- `max_total_usd`:

  Only when the total spending limit did not act: `Inf` when it was
  switched off, `NA` when the model has no price.

- `stopping`:

  Only under `stop_rule = "act"`: a list of `target`, `alpha`, `stopped`
  and `not_screened`, how many sources were left.

- `summary`,`answers`,`trace`,`store`:

  As
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).

## Three decisions

`decision` is `"include"`, `"exclude"` or `"unclear"`. `"unclear"` is
the answer when the excerpt does not settle the question, and it keeps
an uncertain call from being recorded as a confident one. Those
documents are for a person to look at.

A document that could not be read at all gets `status = "failed"` and no
decision. It stays in the table as outstanding work, so the review's
denominator stays known. The same goes for a document whose screening
request failed, or whose reply was not the JSON asked for: no model
judged it, so it is not "unclear" either. `error` says what happened,
and with a `store` the next run screens it again.

## Screening titles and abstracts

With `screen_on = "abstracts"`, `sources` is a
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
and each distinct record is screened on the title and abstract in its
export. No file is read. Each row is named `"record <record_id>"`. A
record with no abstract is screened on its title, the model is told that
the abstract is missing, and `has_abstract` is `FALSE`. Duplicates are
the ones
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
found, so two works with the same title stay two.

`included`, `forward` and `deferred` are then record sets, not texts, so
that
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
can never take an abstract for a paper. Download the full texts of
`forward` and match them with `gr_records(screened$forward, files = )`.
The result goes to `gr_screen()` for a full-text screening or to
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
and its counts carry on from this screening. How well a model screens on
abstracts depends on the review: check it with
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md).

## Several requests at once

Screening waits for each reply before it sends the next request. With
`concurrent` above 1 it sends the requests of up to 10 times that many
documents as one group, that many at a time, and then records the
replies in the order of `sources`. The requests, the table, the store
and the cost are the same. It needs the packages 'future' and
'future.apply'; without them it warns and screens one at a time.

A group is only as large as the limits allow with every reply at its
longest: the limits of the trace's
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
`max_total_calls` and, when the model has a price, `max_total_usd`. Near
a limit it goes back to one document at a time and stops where it would
have stopped. Under `on_error = "stop"`, the answers of the group that
failed are recorded and saved before the error is raised, and nothing
more is sent. Two things differ. A request to stop
([`hr_request_stop()`](https://elkronos.github.io/harnessr/reference/hr_request_stop.md))
takes effect after the group in flight, and an interrupted group's
requests are counted but its replies are lost. So are those of a group
whose worker process was killed: under `on_error = "continue"` it warns
(class `gr_group_lost`) and screens that group and the rest one document
at a time. Providers limit requests per minute, so raise `concurrent` in
steps. `stop_rule = "act"` needs each decision before the next request
and takes `concurrent = 1` only.

## Settling unclear records without a person

With `unclear = "redraw"` or `"second_model"`, the records left
`"unclear"` are screened again, and nothing else is. A decision that
comes back is recorded as
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
records one, with `resolved_kind` `"rule"` or `"model"`, so
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
and the audit never call it a person's. The screener's first answer
stays in `screener_decision`. A record that is still unclear, or whose
second look failed, stays with a person.
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
scores the decision the run reached this way, since no person had a part
in it.

The second look is held to what `max_total_usd` and `max_total_calls`
have left. When nothing is left it does not run, with a warning. At
temperature 0 two redraws mostly repeat the first answer. Whether either
way settles a record as a person would is not measured: check it with
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
on records people have judged.

## Stopping early

`stop_rule = "act"` is for sources given most likely relevant first.
Before each source it runs the test of
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
on the records screened so far. A record left `"unclear"`, or whose
screening failed, may be relevant or not, so the test has to hold
however many of those records are relevant. Once it does, the sources
left are not screened: each keeps a row with status `"skipped"` and an
`error` that says so, except one restored from `store`.

Unclear and failed records therefore make screening stop later, and many
of them can save most of the work the rule would have saved. Settling
them first lets it stop sooner: screen in batches, decide each batch's
unclear records, and run
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
on the decisions so far. The `unclear` argument does not help here,
because its second look comes after the last source is screened.

A review that stops early can miss studies, and the test has limits that
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
lists, so report the rule and its settings.

## The criterion is checked

`criterion` is the criterion the model said decided it, in the
protocol's own words when it matches one of `include` or `exclude`
(case, spacing, a leading list marker, surrounding quotes and closing
punctuation aside); `criterion_valid` says whether it did, and is `NA`
when the model named none. An exclusion has to name one of the
protocol's criteria: an exclusion criterion it meets, or an inclusion
criterion it fails. One that names another criterion, or none, is
recorded as `"unclear"` so that a person decides, with
`criterion_valid = FALSE` (or `NA`) and a `reason` saying so. The match
is on the wording, so a paraphrased criterion is held back too; that
costs a person a look, where accepting an invented one would cost a
study.

The quote is checked against the excerpt the model was shown and
attributed to the chunk that contains it; a quote spanning two chunks,
or one that does not verify, has no chunk.

## Reporting it

`table(x$table$decision)` is the screening result and
`table(x$table$criterion[x$table$decision %in% "exclude"])` is the
breakdown of exclusions by criterion, which is what a flow diagram asks
for; every one names a criterion of the protocol. Duplicates were
removed before screening, so `sum(!is.na(x$table$duplicate_of))` is the
"duplicates removed" count and every one of them still has a row; see
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).

## See also

[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md)
to decide the unclear records,
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
and
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
to check the screener against a person,
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
for the counts,
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
for the stopping rule,
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
for the next stage,
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md),
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Screening"

## Examples

``` r
cl <- hr_mock_client(function(messages, params) {
  '{"decision":"include","reason":"Reports a randomised comparison.",
    "criterion":"Reports a randomised comparison",
    "quote":"We randomly assigned participants to two groups."}'
})

f <- tempfile(fileext = ".txt")
writeLines("We randomly assigned participants to two groups.", f)

s <- gr_screen(f, question = "Does the treatment work?",
               include = "Reports a randomised comparison", client = cl)
#> [1/1] file1b035e7e02ef.txt
#> Extracting 'file1b035e7e02ef.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~15 tokens (0 chars removed by cleaning).
#> Segmenting with 'structural' (cap 900 tokens, overlap 90).
#> Reading with 'screen' (head|1|none) over 1 chunk(s).
s$table[, c("document", "decision", "reason")]
#>               document decision                           reason
#> 1 file1b035e7e02ef.txt  include Reports a randomised comparison.
```
