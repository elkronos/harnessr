# Measuring and comparing configurations

Every choice in a pipeline (the recipe, the model, the prompt, the
reasoning effort) changes the answers, and one run on one document
cannot tell you by how much. A model asked the same question five times
can answer it five ways. Ten questions about one report share that
report’s quirks, so they are closer to one observation than to ten.

The functions in this guide answer what one run cannot: on a labelled
set of questions, is configuration A more accurate than B, by how much,
at what cost, and how sure can you be? They are part of the core. An arm
wraps any function of an item and a context, so a benchmark compares
prompts, models, efforts and chains as well as reading recipes. Many
examples use the document layer’s recipes, because the example report
and a few questions about it make a short labelled set.
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
from the document layer, shows what each recipe does to one document,
and its output is descriptive only.

The sections follow the order of the work: a reference set and its
splits, the arms to compare and the rule that scores them, a benchmark
held to one spending limit, the report and how to read it, planning the
size of a comparison before you run it, judges and their rubrics,
baselines that use no model, keeping a benchmark in a file, drift, and
the signals the package records about its own work. The statistics
functions underneath come last. Measuring a screener against people,
several reviewers and agreement between extraction tables belong to a
review, so
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
covers them.
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
puts these functions to work on worked comparisons of readers,
segmenters, settings, screening and judges.

## Setting up

Every example runs offline.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
stands in for the model, and `embedder = "lexical"` keeps retrieval free
and deterministic. The setup gives two mock model ids prices, so the
benchmarks below have a cost to compare: `mock-small` at \$0.20 and
\$0.80 per million input and output tokens, and `mock-large` at ten
times that.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE, embedder = "lexical")

# Illustrative prices for a stand-in model. For a real model, use your
# provider's current prices.
hr_register_model("mock-small", context_window = 128000, max_output = 4096,
                  input_usd = 0.2, output_usd = 0.8)
hr_register_model("mock-large", context_window = 128000, max_output = 4096,
                  input_usd = 2, output_usd = 8)
```

## References and splits

A reference is the labelled set you score every configuration on. Each
item has a payload (what the configuration is given), a label (what
counts as right), a cluster and a split. The cluster is the unit whose
items share errors, usually the document. Eight questions about one
report are not eight independent observations, and every interval in
this guide is computed with that in mind.
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
builds a reference from any items.
[`gr_qa_reference()`](https://elkronos.github.io/harnessr/reference/gr_qa_reference.md)
builds one from questions about documents, with each question’s
acceptable answers:

``` r

reports <- c(
  north = "The northern region. Revenue was 45.2 million dollars in fiscal 2024. The plant in Leeds made 12,400 units.",
  south = "The southern region. Revenue was 51.8 million dollars in fiscal 2025. Staff numbered 310 at year end.",
  east  = "The eastern region. Revenue was 38.9 million dollars in fiscal 2024. The chair is Ana Ruiz.",
  west  = "The western region. Revenue was 29.4 million dollars in fiscal 2023. Exports rose 7 percent.")

qa <- gr_qa_reference(
  questions = c(n_rev = "What was revenue?", n_units = "How many units did Leeds make?",
                s_rev = "What was revenue?", s_staff = "How many staff were there?",
                e_rev = "What was revenue?", e_ceo = "Who is the chief executive?",
                w_rev = "What was revenue?", w_exp = "By how much did exports rise?"),
  documents = rep(unname(reports), each = 2),
  answers = list("45.2 million", c("12,400", "12400"), "51.8 million", "310",
                 "38.9 million", NA, "29.4 million", "7 percent"),
  unanswerable = "e_ceo",
  cluster = rep(names(reports), each = 2),
  split = "test")
qa
#> <hr_reference> 8 item(s) in 4 cluster(s)
#>   splits: test 8 
#>   hash: d64da50d3779
```

The eastern report names a chair and no chief executive, so `e_ceo` is
marked unanswerable. Its label is the not-found answer, and a reader is
right on it only when it says the document does not hold the answer. The
flag goes into the label alone. The payload holds the question and the
document, so a configuration cannot tell which questions have no answer.
Without such items, a reference never tests whether a reader can tell
that an answer is missing.

An item with neither an answer nor the unanswerable flag has no label.
Every run on it is scored `NA`, so it never counts for or against an
arm.

A benchmark locks a reference once it starts scoring it. From then on
[`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
refuses to add items to the reference, or to any copy of it, with an
error of class `hr_reference_locked`, so no one can add an item after
seeing the results. The reference also carries a SHA-256 hash of its
content, and the benchmark checks that hash.

Splits keep tuning apart from evidence:

- `dev` is for tuning prompts, settings and margins, and its scores are
  never reported.
- `exploratory` holds early experiments.
- `calibration` is for fitting signal thresholds (below).
- `test` holds the items reported comparisons are scored on.
- `final`, if used, is held back and run once per release.

[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
assigns whole clusters, so no document has questions on both sides of a
tuning and a scoring split:

``` r

questions <- data.frame(
  item_id  = sprintf("q%03d", 1:120),
  document = rep(sprintf("report%02d.pdf", 1:30), each = 4),
  question = rep(c("What was revenue?", "Who audited the accounts?",
                   "How many staff were there?", "When did the year end?"), 30))
sp <- hr_assign_splits(questions, seed = 2026)
sp
#> <hr_splits> 120 item(s) in 30 cluster(s), method stable, seed 2026
#> 
#>        split target clusters items cluster_share item_share
#>          dev    0.1        4    16         0.133      0.133
#>  exploratory    0.1        3    12         0.100      0.100
#>  calibration    0.3       10    40         0.333      0.333
#>         test    0.5       13    52         0.433      0.433
```

The default shares are 10% dev, 10% exploratory, 30% calibration and 50%
test. The SHA-256 digest of the seed and a cluster’s id sets that
cluster’s split, so row order and the session’s random state do not
change it. With the default `method = "stable"`, adding or dropping a
document never moves another. In exchange, the shares hold only on
average: 13 of these 30 documents went to test, not 15.

`method = "balanced"` gives each split its share of whole clusters. A
document added later can then shift others across a boundary, so draw
the splits once and store them:

``` r

hr_assign_splits(questions, seed = 2026, method = "balanced")$counts[, c("split", "clusters", "items")]
#>         split clusters items
#> 1         dev        3    12
#> 2 exploratory        3    12
#> 3 calibration        9    36
#> 4        test       15    60
```

With very few documents, a split given a share can receive no cluster,
and
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
then warns with class `hr_empty_split`.

### Label sheets

Labels come from people.
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
writes a CSV with one row per item, the columns a person needs to judge
it and empty columns for their decisions, plus an instructions file
beside it. It writes six kinds: `"qa"`, `"screening"`, `"extraction"`,
`"calibration"`, `"judge"` and `"pairwise"` (two texts in a blinded
order, for a pairwise judge;
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
has one). Sheets are blind by default: a blind sheet copies only those
columns, so a model’s answer in `items` stays out of it:

``` r

to_label <- head(sp$items, 3)
to_label$model_answer <- c("45.2 million", "Not stated", "310")

path <- file.path(tempdir(), "qa-labels.csv")
sheet <- gr_label_sheet("qa", to_label, path = path)
names(sheet)
#> [1] "item_id"    "document"   "question"   "answerable" "answer"    
#> [6] "quote"      "note"
```

The person fills `answerable`, `answer` and `quote`.
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
reads the sheet back, checks every value and id, and joins the items’
other columns by `item_id`. It renames a column that clashes with a
decision column, so a model’s `answer` here would come back as
`model_answer`:

``` r

filled <- read.csv(path, fileEncoding = "UTF-8-BOM")
filled$answerable <- c("yes", "no", "yes")
filled$answer <- c("45.2 million dollars", NA, "310")
write.csv(filled, path, row.names = FALSE, na = "")

gr_read_labels(path, "qa", items = to_label)[, c("item_id", "answerable", "answer",
                                                  "split", "model_answer")]
#>   item_id answerable               answer split model_answer
#> 1    q001       TRUE 45.2 million dollars   dev 45.2 million
#> 2    q002      FALSE                 <NA>   dev   Not stated
#> 3    q003       TRUE                  310   dev          310
```

A value it cannot read stops it with an error of class `gr_bad_labels`.
The error lists every bad value at once, each with the sheet, the row
number as a spreadsheet counts it, and the item:

``` r

filled$answer[2] <- "Smith & Co"
write.csv(filled, path, row.names = FALSE, na = "")
tryCatch(gr_read_labels(path, "qa", items = to_label),
         gr_bad_labels = function(e) cat(conditionMessage(e)))
#> 1 value(s) in the qa sheet cannot be read:
#> qa-labels.csv row 3 (item 'q002'): `answerable` is no but `answer` is filled; clear one of them.
```

With `reviewers = k`, each person gets a sheet of their own and sees no
one else’s decisions. `reviewers = c("r01", "r02")` does the same with
the raters’ ids in the file names and the `reviewer` column; “Human
scores” below shows it.
[`?gr_label_sheet`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
gives the number of items each kind of set needs for the package’s own
evaluation: about 480 questions over 88 documents for question
answering.

## Arms and scorers

An arm is one configuration to compare: a function of an item and a
context that returns the arm’s output for that item. `ctx` carries the
benchmark’s client, a trace of this run alone (“The trace” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)),
the governor the run is held to and the run’s `draw_index`. `ctx$call()`
is
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
with the client, the trace and the draw index filled in. Send every
request an arm makes through that trace: the benchmark counts the run’s
tokens and dollars there and holds the run to the limit through it:

``` r

ask <- function(name, model) {
  hr_arm(name, function(item, ctx) {
    ctx$call(paste("Item", item), model = ctx$params$model)$text
  }, params = list(model = model))
}
ask("large", "mock-large")
#> <hr_arm large> version 0.0.1
#>   params: model = mock-large 
#>   hash: 4a659e23a5b4
```

The arm records a SHA-256 hash of its name, code, settings and
`version`. The hash covers the code as text plus the values it names
from the environment it was made in, the workspace included. An arm
written at top level that reads a global prompt therefore gets a new
hash when the prompt changes. The same arm has the same hash in every
session and after [`saveRDS()`](https://rdrr.io/r/base/readRDS.html).
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
refuses an arm edited after it was built instead of running it under its
old name. Change `version` when the arm’s behaviour changes.

[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
wraps a reading recipe as an arm, and
[`gr_arms()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
builds one per recipe. Each run reads the item’s document with
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
or with
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
when the document is already chunked, and returns the `gr_answer`.
`settings` takes what
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
takes in `...`. Here the settings make one recipe into two arms on two
models:

``` r

arms <- list(gr_arm("fast", settings = list(model = "mock-small"), name = "small"),
             gr_arm("fast", settings = list(model = "mock-large"), name = "large"))
```

A [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
takes the package version as its version, since readers and prompts
change between releases. Every request of a run carries the run’s draw
index, segmenter and reader requests included. If the run’s limits leave
a reader too little room to start, the reader returns a partial
not-found answer that notes the limit, and that answer is scored as a
budget stop, not an error.

A scorer turns an output and a label into `correct`, an `outcome` (what
it compared) and a `failure_kind` saying why a wrong output was wrong:
`"parse_failure"`, `"refusal"`, `"not_in_document"`, `"wrong"`,
`"budget_stop"` or `"error"`.
[`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md),
the default, compares text after folding case and white space. For
reading recipes, use
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md).
It counts an answer right when the answer contains any acceptable
answer, after folding case, white space and thousands separators.
Numbers are matched whole: `"12"` is not found in `".12"` or `"-12"`,
but is found in `"12-15"`, and `"45.2"` in `"45.2m"`:

``` r

s <- gr_scorer_answer()
item <- list(question = "How many units?", document = gr_example())
s$fn(item, "Leeds made 12,400 units.", "12400")$correct
#> [1] TRUE
s$fn(item, "Leeds made 112,400 units.", "12400")$correct
#> [1] FALSE
s$fn(item, "Revenue was 45.2 million dollars.", "12400")$failure_kind
#> [1] "wrong"
```

On an unanswerable item it counts an answer right when
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
is `TRUE` and no limit or refusal stopped the run, since a reader that
ran out of budget did not look. To write your own scorer, pass a
function of `(item, output, label)` to
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md);
its help has one that accepts a number within 1% of the label.

## Running a benchmark

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
runs every arm on every item of the chosen splits `runs` times, scores
each output, and returns one row per cluster, item, arm and run. The
stand-in model below knows each report’s facts. Asked as `mock-small`,
it replies that the report is unclear on 30% of requests; asked as
`mock-large`, it never does:

``` r

facts <- list(
  northern = c(revenue = "Revenue was 45.2 million dollars.", units = "Leeds made 12,400 units."),
  southern = c(revenue = "Revenue was 51.8 million dollars.", staff = "There were 310 staff."),
  eastern  = c(revenue = "Revenue was 38.9 million dollars."),
  western  = c(revenue = "Revenue was 29.4 million dollars.", exports = "Exports rose 7 percent."))

cl <- hr_mock_client(function(messages, params) {
  seen <- paste(vapply(messages, function(m) as.character(m$content), ""), collapse = " ")
  region <- regmatches(seen, regexpr("(northern|southern|eastern|western)", seen))
  asked <- sub(".*Question", "", seen)
  topic <- c("revenue", "units", "staff", "exports")
  hit <- topic[vapply(topic, grepl, logical(1), x = asked, ignore.case = TRUE)][1]
  reply <- facts[[region]][hit]
  if (is.na(reply)) return("NOT_IN_DOCUMENT")
  if (identical(params$model, "mock-small") && runif(1) < 0.3) return("The report is unclear.")
  reply
})

bench <- hr_benchmark(arms, qa, runs = 5, client = cl, scorer = gr_scorer_answer())
bench
#> <hr_bench> 2 arm(s) x 8 item(s) in 4 cluster(s) x 5 run(s); split test; scorer answer_contains
#>  arm   accuracy runs wrong failed budget_stop usd   
#>  small 0.750    40   10    0      0           0.0013
#>  large 1.000    40    0    0      0           0.0132
#>   cost: $0.0145 across mock-large, mock-small, prices as of 2026-12
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
head(bench[, c("item", "arm", "run", "correct", "failure_kind", "usd", "draw_index")])
#>    item   arm run correct failure_kind      usd draw_index
#> 1 n_rev small   1   FALSE        wrong 3.10e-05          1
#> 2 n_rev small   2    TRUE         <NA> 3.42e-05          2
#> 3 n_rev small   3    TRUE         <NA> 3.42e-05          3
#> 4 n_rev small   4    TRUE         <NA> 3.42e-05          4
#> 5 n_rev small   5   FALSE        wrong 3.10e-05          5
#> 6 n_rev large   1    TRUE         <NA> 3.42e-04          1
```

The printed accuracy is the mean over runs within each item, then over
items. It is descriptive and has no interval. The arms run under a
private random stream started from `seed` (1 by default), so the mock’s
[`runif()`](https://rdrr.io/r/stats/Uniform.html) gives the same draws
every time this guide is built, and the caller’s random state is left as
it was. Rows on the dev split are marked `reportable = FALSE` and
printed apart.

Five runs is the default and the expected minimum. Fewer warns with
class `hr_few_runs`, because with fewer runs you cannot tell the spread
from run to run apart from the difference between arms.

### One limit for the whole benchmark

The whole benchmark is one run under one
[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
(“A governor for one run” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)).
Each run’s trace is held to the governor’s limits less what the runs
before it used, so the limit you set is the most the whole comparison
can spend. With `governor = NULL` the limits come from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
and its default of 400 calls is easy to exceed: two arms on 300 items
for 5 runs make 3000 calls. A run stopped by a refused request is
recorded as a `"budget_stop"` and counted wrong. The runs after it still
start, so every row exists and you can see the refusals:

``` r

capitals <- hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
                         labels = c("Paris", "Lima", "N'Djamena", "Suva"),
                         cluster = c("a", "a", "b", "b"), split = "test")
atlas <- c(France = "Paris", Peru = "Lima", Chad = "N'Djamena", Fiji = "Suva")
geo <- hr_mock_client(function(messages, params) atlas[[sub("Capital of ", "", messages[[1]]$content)]])
capital <- hr_arm("capital", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)

short <- hr_benchmark(capital, capitals, runs = 5, client = geo,
                      governor = hr_governor(max_calls = 6))
#> Warning in warn_budget_stops(out, stop_limit, governor, from_options): 14 of 20
#> runs were stopped by the benchmark's limits (calls: 14). All of them are
#> counted wrong in the accuracy, intervals and comparisons. The first was item
#> 'q2', arm 'capital', run 2.
table(short$failure_kind, useNA = "ifany")
#> 
#> budget_stop        <NA> 
#>          14           6
```

The first six runs got answers. The governor refused the other fourteen
before anything was sent. Whenever a limit stops a run,
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
warns with class `hr_budget_stopped` and gives the number stopped, the
limit that stopped them, how many of them count against an arm and the
first run stopped. When the limits came from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
the warning gives the values of the options that stopped runs and says
to pass a governor sized for the benchmark.

### Repeated runs must be repeated draws

Run `r` gets `ctx$draw_index = r`, and its `ctx$trace` carries `r`, so
`ctx$call()` and every stage called with `trace = ctx$trace` send their
requests at the run’s draw. Under an
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
each run is its own cache entry (“Repeated draws” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)),
and under an
[`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
its own recorded draw. The recorded draw also names the arm, so a replay
answers each arm with its own replies, whether it replays every arm or a
few, in any order.

Five runs answered from one stored reply would agree perfectly and
measure nothing.
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
therefore refuses an arm whose runs come back as copies, with an error
of class `hr_duplicate_draw`. An arm that sends every run’s request at
one fixed draw index is such an arm:

``` r

cache <- hr_cache()
cached <- hr_cache_client(geo, cache)
invisible(hr_benchmark(capital, capitals, runs = 5, client = cached))

fixed_draw <- hr_arm("fixed_draw", function(item, ctx) {
  hr_call(ctx$client, paste0("Capital of ", item), trace = ctx$trace,
          draw_index = 1)$text
})
tryCatch(hr_benchmark(fixed_draw, capitals, runs = 5, client = cached),
         hr_duplicate_draw = function(e) class(e)[1])
#> [1] "hr_duplicate_draw"
```

A cache still saves requests. Run the `capital` benchmark again under
the same cache and it sends no request and costs nothing, since each run
is answered from its own entry. An
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
keeps no cache, so under it the `fixed_draw` arm is not refused; under a
cache it is.

## Reading the report

[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
turns the reportable rows into accuracy per arm with intervals that keep
clusters together, paired differences, stability, reliability, cost and
failures. `B` sets the number of cluster bootstrap resamples, 2000 by
default. This guide uses fewer so it builds quickly.

``` r

rpt <- hr_report(bench, B = 200)
rpt
#> <hr_bench_report> 2 arm(s), 8 item(s) in 4 cluster(s), 5 run(s)
#> Intervals: cluster-robust t on the logit scale, C - 1 df at 95% (8 items in 4 clusters fall short of 300 items and 30 clusters).
#> 
#> Accuracy (arms in benchmark order, not ranked):
#>  arm   accuracy interval       rank_interval
#>  small 0.750    [0.648, 0.830] 2-2          
#>  large 1.000    [0.561, 1.000] 1-1          
#> 
#> Paired differences (first minus second):
#>  contrast      difference interval         simultaneous    
#>  small - large -0.250     [-0.342, -0.158] [-0.342, -0.158]
#> 
#> Stability across runs:
#>  arm   flip_rate TARa  run_sd
#>  small 0.750     0.250 0.153 
#>  large 0.000     1.000 0.000 
#> 
#> Reliability:
#>  arm   pass^1 pass^3 pass^5
#>  small 0.750  0.425  0.250 
#>  large 1.000  1.000  1.000 
#> 
#> Cost:
#>  arm   usd_per_item usd_per_correct interval               tokens_per_item
#>  small 3.24e-05     4.32e-05        [3.946e-05, 4.733e-05] 127.9          
#>  large 0.000331     0.000331        [0.0003192, 0.0003405] 128.8          
#>  estimated       on_frontier frontier_share
#>  100.000% (flag) yes         1.000         
#>  100.000% (flag) yes         1.000         
#>   prices as of 2026-12
#> 
#> Failures (all counted wrong):
#>  arm   wrong without_parse_refusal
#>  small 10    0.750                
#>  large  0    1.000                
#> 
#> Variance on the probability scale: within-item runs 0.075, between items 0.019, within share 0.800.
#> Note: More than 5% of the cost of small, large rests on estimated token counts; read its cost as approximate. 
#> Note: Run-to-run variance is 80% of the total, above 10%: use runs = 10. 
#> Note: Cost, pass^k, frontier share and rank intervals come from the cluster bootstrap, which can undercover below 300 items or 30 clusters; read them as rough. 
#> Note: Accuracy of large is 0, 1 or the same in every cluster, where the t interval is not defined; its interval is Korn and Graubard's, one-sided from 0 or 1 at those bounds. 
#> Note: The frontier share (how often an arm is on the cost-accuracy frontier over resamples) is an extension, not a published standard.
```

With `method = "auto"`,
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
picks the interval from the size of the benchmark, and the second line
of the print names it and says why. With at least 300 items and at least
30 clusters, `method = "auto"` uses a studentised cluster bootstrap:
each resample draws whole clusters with all their items, runs and arms.
Below either threshold, as here, it uses a cluster-robust t interval on
the logit scale, with t quantiles on C - 1 degrees of freedom for C
clusters.

Neither interval is defined when accuracy is 0 or 1 or the same in every
cluster. The arm then gets Korn and Graubard’s interval, one-sided from
that bound, and a note says so. That is why `large` reads \[0.561,
1.000\] with four clusters behind it. No interval treats items or runs
as independent trials. `method = "exact"` (Clopper-Pearson on the
effective number of items) and `method = "bayes"` (a beta-binomial model
with a cluster random effect) are there on request.

These defaults come from simulation. In `dev/sim-coverage.R` (2000
replicates) the studentised bootstrap covered 95.5% and 95.0% with 386
items in 40 clusters, where the BCa bootstrap it replaced covered 93.5%.
The cluster-robust t interval covered 95.7% and 95.8% with 50 items in
10 clusters. The workflow `validation.yaml` reruns that simulation, and
the one behind
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md),
every night.

Paired differences are taken item by item, so each one compares the arms
on the same question. Each difference gets a cluster-robust t interval
at every size, with simultaneous intervals over all pairs beside it. The
report lists arms in benchmark order and does not rank them. The rank
interval shows how much the order could change over resamples: `small`
and `large` here rank 2 and 1 in every one.

The stability rows compare each arm with itself:

- the flip rate is the share of items whose correctness changed between
  runs;
- TARa is the share whose scored output was the same on every run;
- `run_sd` is the spread of whole-run accuracy.

`small` flips on 75% of its items, and an accuracy of 0.750 alone would
hide that. Reliability is pass^k, the chance that k runs drawn from an
item’s runs are all right, estimated without bias. Here an arm right 75%
of the time is right on all five runs of an item only 25% of the time.

Cost comes in dollars and tokens per item and per correct item, since a
cheap arm that is often wrong can cost more per right answer than it
looks. The report flags an arm when more than 5% of its spend rests on
estimated token counts. The mock reports no token counts, so both arms
are flagged here. The frontier is the set of arms no other arm beats on
both dollars per item and accuracy, with each arm’s share of resamples
on it.

Failures are counted by kind, and every one counts as wrong. Beside
them, the report gives accuracy recomputed without parse failures and
refusals. The variance line splits the spread into within-item (run to
run) and between-item parts. When runs account for more than 10% of it,
as here at 80%, the report says to use 10 runs.

With fewer than 5 runs the report is descriptive only: point estimates
and no intervals. The report refuses an item scored on some runs and not
others. The returned list holds every part (`rpt$accuracy`,
`rpt$contrasts`, `rpt$pass_k`, `rpt$cost`, `rpt$frontier`,
`rpt$failures`, `rpt$variance`, `rpt$notes`), and
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
writes it out.

### Errors the arms share

**What it controls.**
[`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
measures how far the arms’ errors go together. It gives the phi
coefficient between each pair’s errors within strata of item difficulty
(`n_strata`, or your own `strata`), the share of items both got wrong
where they gave the same wrong answer, and a sample of `n_check` items
every arm got wrong, for a person to read. Two arms with good accuracy
that fail on the same items gain little from being combined, or from
checking each other. The function reads the benchmark’s rows (with
`held_out = TRUE`, only those that count as evidence) and sends nothing.
It does not compute Yen’s Q3, the residual correlation of an item
response model, since that needs a mixed-model package harnessr does not
depend on.

**Signs it needs reading.** A plan to vote across arms, to use one arm
to check another, or to call two arms’ agreement a sign of being right;
or a benchmark where most errors fall on a few items.

**Where the defaults came from.** Three difficulty strata, a sample of
ten and reading only held-out rows were set when the metric was added
and have not been compared. `strata = NULL` reads difficulty from the
same runs, and `seed` only makes the hand-check sample repeatable. All
five are `untested`.

**How to test it.** Here three arms share a blind spot on the first
three items and each also fails items of its own, built with
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md):

``` r

truth <- hr_reference(sprintf("q%02d", 1:12), labels = rep("yes", 12),
                      cluster = sprintf("c%02d", 1:12), split = "test")
blind <- function(every) {
  hr_arm(paste0("every-", every), function(item, ctx) {
    n <- as.integer(sub("q", "", item))
    if (n <= 3 || n %% every == 0) "no" else "yes"
  }, params = list(every = every))
}
eb <- hr_benchmark(hr_sweep(blind, list(every = c(4, 5, 6))), truth, runs = 5,
                   client = NULL)
ec <- hr_error_correlation(eb, n_strata = 1)
ec$pairs[, c("arm_a", "arm_b", "phi_pooled", "both_wrong", "same_wrong_rate")]
#>             arm_a           arm_b phi_pooled both_wrong same_wrong_rate
#> 1 every-4:every=4 every-5:every=5  0.1690309          3               1
#> 2 every-4:every=4 every-6:every=6  0.5070926          4               1
#> 3 every-5:every=5 every-6:every=6  0.3142857          3               1
ec$check
#>   item every-4:every=4 every-5:every=5 every-6:every=6
#> 1  q01              no              no              no
#> 2  q02              no              no              no
#> 3  q03              no              no              no
```

Every pair is positively correlated, and every pair that is wrong
together gives the same wrong answer, “no”. Most of that comes from the
three items every arm gets wrong. With difficulty strata
(`n_strata = 3`, the default), the function cuts the items by the share
of runs that got them wrong:

``` r

ec3 <- hr_error_correlation(eb)
table(ec3$strata)
#> 
#> 1 3 
#> 8 4
ec3$phi[, c("arm_a", "arm_b", "stratum", "items", "both_wrong", "phi")]
#>             arm_a           arm_b stratum items both_wrong        phi
#> 1 every-4:every=4 every-5:every=5       1     8          0 -0.3333333
#> 2 every-4:every=4 every-5:every=5       3     4          3         NA
#> 3 every-4:every=4 every-6:every=6       1     8          0 -0.2182179
#> 4 every-4:every=4 every-6:every=6       3     4          4         NA
#> 5 every-5:every=5 every-6:every=6       1     8          0 -0.2182179
#> 6 every-5:every=5 every-6:every=6       3     4          3         NA
```

Tied shares leave two strata, not three. Stratum “3” holds q01 to q03
and q12, which every-4 and every-6 get wrong as well. In it, one arm of
each pair is wrong on all four items (every-5 is right on q12, but its
partner is not), so phi there is undefined. The pooled phi then reads
only the eight items of stratum “1”, where each arm’s errors fall on
items of its own, and it comes out negative.

### What a reader keeps: `gr_condensation_check()`

A reader that carries a running draft through a document, as `refine`
does, condenses as it goes. It can lose an early fact, take a value from
a near-namesake, or keep a figure the document later corrected.
[`gr_condensation_check()`](https://elkronos.github.io/harnessr/reference/gr_condensation_check.md)
builds a benchmark that measures each of these without a model judge. In
a document (synthetic filler, or a text of your own) it:

- plants facts, each with a question whose answer is the planted value;
- plants lures, the same measure for a near-namesake with another value;
- states one fact wrongly near the start and corrects it near the end.

Each document is given forwards and reversed by paragraph
([`gr_reverse_text()`](https://elkronos.github.io/harnessr/reference/gr_reverse_text.md)),
so the reverse reader meets first the fact the forward reader meets
last.

``` r

chk <- gr_condensation_check(n_facts = 4, n_lures = 1, paragraphs = 8)
chk
#> <gr_condensation_check> 1 document(s), forward and reversed, 8 item(s)
#>   per order: 2 fact, 1 lure, 1 correction
chk$items[chk$items$order == "forward", c("kind", "question", "answer", "lure", "superseded")]
#>         kind                                              question answer  lure
#> 1       lure      What was the floor area of the Northgate clinic?  3,565 4,120
#> 2       fact How many yearly visits did the Riverside school have? 10,237  <NA>
#> 3       fact        What was the budget of the Elm Street library?   42.5  <NA>
#> 4 correction       What was the staff count of the Westfield mill?    321  <NA>
#>   superseded
#> 1       <NA>
#> 2       <NA>
#> 3       <NA>
#> 4        264
```

The two arms below differ in how they carry the document: a running
draft or a ledger of findings. Here a stand-in model plays a reader
whose draft takes the lure’s value and keeps the superseded figure,
while a ledger of findings does neither. On a real model the same code
measures what each one does.

``` r

facts <- chk$items
condenser <- hr_mock_client(function(messages, params) {
  text <- vapply(messages, function(m) m$content, "")
  if (grepl("Reply with the edits", text[length(text)], fixed = TRUE)) return("ADD: noted.")
  asks <- text[startsWith(text, "Question: ")]
  row <- facts[facts$question == sub("^Question: ", "", asks[length(asks)]), ][1, ]
  ledger <- any(grepl("<findings>", text, fixed = TRUE))
  if (!ledger && row$kind == "lure") return(paste("It was", row$lure))
  if (!ledger && row$kind == "correction") return(paste("It was", row$superseded))
  paste("It was", row$answer)
})
arms <- hr_sweep(gr_arm("thorough", list(reader = "refine", method = "paragraph")),
                 list(refine_state = c("draft", "ledger")))
cb <- hr_benchmark(arms, chk$reference, runs = 5, client = condenser, scorer = chk$scorer)
gr_condensation_summary(chk, cb)
#>                            arm    order fact_recall lure_rate correction_won
#> 1  thorough:refine_state=draft  forward         0.5         1              0
#> 2  thorough:refine_state=draft reversed         0.5         1              0
#> 3 thorough:refine_state=ledger  forward         1.0         0              1
#> 4 thorough:refine_state=ledger reversed         1.0         0              1
#>   late_recall runs
#> 1         0.5   20
#> 2         0.5   20
#> 3         1.0   20
#> 4         1.0   20
```

In the summary:

- `fact_recall` is the share of runs whose answer holds the planted
  value;
- `lure_rate` is the share of runs on lure items whose answer holds the
  lure’s;
- `correction_won` is the share of runs on the corrected fact that give
  the new figure and not the old;
- `late_recall` is fact recall over the facts in the last third of the
  document as it was read.

The check’s `reference` and `scorer` are ordinary ones, so
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
reads the same benchmark with intervals.

## Planning the size, and non-inferiority

Often you want to know whether a cheaper arm is worse than the one in
use by more than a margin you can live with. That is a non-inferiority
test. Whether a benchmark can answer that depends on its size, so check
the size before anyone labels 500 questions.

[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
gives the smallest paired difference a clustered design can detect. It
needs the number of items and clusters, the intra-cluster correlation of
the paired item difference (ICC_D, taken from a pilot on the dev split)
and the share of items on which the arms disagree (`p_disc`). For 480
questions over 80 documents:

``` r

hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2)
#> <hr_mdd> 8.2 points at 80% power, one-sided alpha 0.025
#>   480 items in 80 clusters (m = 6, 6 after cv 0), ICC_D 0.2: DE 2, n_eff 240
#>   p_disc 0.2
hr_mdd(480, n_clusters = 80, icc = 0.2, p_disc = 0.2, n_contrasts = 9)
#> <hr_mdd> 10.7 points at 80% power, one-sided alpha 0.002778 (0.025 / 9 contrasts, Holm worst case)
#>   480 items in 80 clusters (m = 6, 6 after cv 0), ICC_D 0.2: DE 2, n_eff 240
#>   p_disc 0.2
```

Questions in one document count for less than independent ones: the
design effect DE = 1 + (m - 1) x ICC_D is 2 here, so 480 questions carry
the information of 240. With nine confirmatory contrasts, Holm’s first
step tests at 0.025 / 9, and the detectable difference grows from 8.2 to
10.7 points.
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
works the other way and gives the items needed for a margin:

``` r

hr_n_needed(0.08, m = 6, icc = 0.2, p_disc = 0.2, n_contrasts = 9)
#> <hr_n_needed> 8.0 points at 80% power, one-sided alpha 0.002778 (0.025 / 9 contrasts, Holm worst case)
#>   n_eff 419 effective items; DE 2, so 840 items in 140 clusters of 6
```

Both use t quantiles on C - 1 degrees of freedom, the ones the report
tests with. In the power simulation `dev/sim-power.R` the formula’s MDD
came within 0.25 points of the simulated one. With normal quantiles it
fell up to 0.41 points below it at 80 clusters, so both functions use t
quantiles.

[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
states a contrast: the new arm, the reference arm, the margin and
whether the new arm must also be cheaper.
[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
fixes the contrasts against the reference before anything scores it.
[`?hr_contrast`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
suggests a margin of min(0.5 x M1, the loss you would accept in
practice), with M1 the reference arm’s advantage over a minimal baseline
in a pilot.

[`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
refuses a confirmatory margin below the design’s MDD after Holm, with
class `hr_margin_below_mdd`, since such a margin claims more than the
items can show. `confirmatory = FALSE` registers it as exploratory
instead. It also refuses a reference a benchmark has already begun to
score, with class `hr_registration_after_scoring`.

``` r

n <- 300
ids <- sprintf("q%03d", 1:n)
docs <- rep(sprintf("doc%02d", 1:50), each = 6)
plan <- hr_reference(ids, labels = rep("yes", n), cluster = docs, split = "test")

design <- hr_mdd(n, n_clusters = 50, icc = 0.1, p_disc = 0.15)
reg <- hr_register_contrasts(plan, hr_contrast("small", "large", margin = 0.10), design)
reg
#> <hr_contrast_registration> 1 contrast(s), 1 confirmatory; registered 2026-12-02T10:14:53.697Z
#>  contrast       label        margin mdd cost_test
#>  small vs large confirmatory 10.0   7.8 yes      
#>   Margins and MDD in points; reference d453122a93af; hash 554d74038975
```

Here the stand-in model finds each item easier or harder by document and
by item, and `mock-small` is a little worse on every one. The governor
allows the 3000 calls the benchmark needs:

``` r

set.seed(11)
ease <- setNames(rnorm(50, 2, 1)[as.integer(factor(docs))] + rnorm(n, 0, 1.5), ids)
grader <- hr_mock_client(function(messages, params) {
  shift <- if (identical(params$model, "mock-small")) -0.3 else 0
  item <- sub("Item ", "", messages[[1]]$content)
  if (runif(1) < plogis(ease[[item]] + shift)) "yes" else "no"
})

trial <- hr_benchmark(list(ask("large", "mock-large"), ask("small", "mock-small")),
                      plan, runs = 5, client = grader,
                      governor = hr_governor(max_calls = 4000, max_cost_usd = 1))
ni <- hr_report(trial, B = 500, registration = reg)
ni$method_reason
#> [1] "300 items in 50 clusters reach 300 items and 30 clusters"
ni$ni[, c("new", "reference", "margin", "estimate", "lower", "cost_upper",
          "verdict", "mdd_design", "mdd_achieved")]
#>     new reference margin    estimate       lower cost_upper verdict mdd_design
#> 1 small     large    0.1 -0.05266667 -0.08118863  -4.32e-05    TRUE 0.07828581
#>   mdd_achieved
#> 1   0.04057211
```

With 300 items in 50 clusters the report switches to the studentised
bootstrap. A contrast holds only if the one-sided lower bound of the
accuracy difference is above -margin and, with the cost test, the upper
bound of the paired cost difference is below 0.

Here `small` is 5.3 points less accurate than `large`. Its lower bound
is -8.1 points, inside the margin of 10, and its cost bound is below 0,
so the verdict is `TRUE`. The accuracy bound is the cluster-robust t
bound of the paired differences, so at one-sided 0.025 it is the lower
end of the printed 95% contrast interval. Confirmatory contrasts are
tested with Holm’s step-down procedure. The report prints the design and
achieved MDD beside the verdict, with Tango’s paired score interval as a
cross-check that does not enter the verdict.

A report with a registration, or with `confirmatory = TRUE`, is
evidence.
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
then refuses any row from the dev, exploratory or calibration split with
class `hr_dev_not_evidence`. It refuses a registration edited after it
was made too, with class `hr_registration_changed`.

## Judges

Matching text cannot score some answers: a summary, an explanation, an
answer that is right in other words.
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
asks a model to choose between candidates (`"select"`), compare two
(`"pairwise"`) or grade one against a reference (`"grade"`). The model
sees the candidates under the letters A, B and so on, never their names,
and gets each item in two orders. A verdict that changes with the order,
once mapped back to the candidate it names, is `"unresolved"`, never a
pick. This stand-in always picks whatever is shown first:

``` r

first <- hr_mock_client(function(messages, params) '{"verdict": "A", "reason": "It is first."}')
j <- hr_judge(c(short = "Revenue was 45.2 million.", long = "Revenue was 51.8 million."),
              first, mode = "select", rubric = "Which candidate gives fiscal 2024 revenue?")
j$outcome
#> [1] "unresolved"
j$verdicts[, c("order", "shown", "verdict", "value")]
#>   order      shown verdict value
#> 1     1 short,long       A short
#> 2     2 long,short       A  long
```

The judge’s requests pass the same check as
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
under the labels `judge.<mode>.o<k>`, and go into a trace of the judge’s
own. Their cost is in `j$judge_cost` and never in the trace of the run
being judged.

[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
holds everything that decides a judge’s answers (model, mode, rubric,
the package’s instructions, reply schema, orders, how verdicts are
combined, the positive grade) with a hash of it.
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
compares the judge’s decisions with blind human labels for one
configuration. It refuses fewer than 50 human-positive or 50
human-negative items, with class `hr_judge_too_few_labels`, and you
cannot lower those minimums. At 10% prevalence, 100 labels hold 10
positives, and sensitivity then has an interval of about plus or minus
0.3. Here the judge’s simulated decisions are right 90% of the time:

``` r

# Illustrative prices for a stand-in model. For a real model, use your
# provider's current prices.
hr_register_model("mock-judge", context_window = 128000, max_output = 4096,
                  input_usd = 1, output_usd = 4)
cfg <- hr_judge_config("mock-judge", "Does the response give the reference's answer?",
                       mode = "grade")

set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
judged <- ifelse(runif(120) < 0.9, human, !human)
judged[c(5, 70)] <- NA       # unresolved by the judge
v <- hr_judge_validate(cfg, data.frame(judge = judged, human = human), B = 200)
v
#> <hr_judge_validation> config e9b61470aa4b (grade, mock-judge)
#>   origin: session, record_sha256 6296e0bacb93
#>   task: not given, labels_sha256 882720647ca0
#>   items: 120 labelled (60 positive, 60 negative), 2 unresolved, 0 dropped
#>   kappa:       0.850 [0.750, 0.950]
#>   sensitivity: 0.933 [0.841, 0.974], n = 60, half-width 0.067
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.017 [0.005, 0.059], 2 of 120
```

Items the judge left unresolved count as not called positive, as the
scorer will count them, so the figures describe the judge as you will
use it. Decide before labelling what figures are good enough for your
purpose: the function measures the judge and does not approve it. The
record is keyed by the configuration’s hash, and
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
tells you when it no longer holds:

``` r

hr_judge_valid(v, cfg)
#> [1] TRUE
hr_judge_valid(v, hr_judge_config("mock-judge", "Is the response right?", mode = "grade"))
#> [1] FALSE
#> attr(,"reason")
#> [1] "the judge configuration changed since validation (rubric)"
```

[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
is a benchmark scorer that grades each output against its label with a
grade-mode judge. Without a valid record it refuses to build (class
`hr_judge_unvalidated`). An unresolved judgement counts as wrong and a
failed one as an error, so an arm’s accuracy cannot rise on the items
the judge could not settle. The judge’s requests stay in the scorer’s
own trace, out of the benchmark’s cost columns:

``` r

grader_judge <- hr_mock_client(function(messages, params) {
  shown <- sub(".*Response to grade:", "", messages[[2]]$content)
  ok <- grepl("45.2 million", shown, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "Compared."}', if (ok) "pass" else "fail")
})
judge_scorer <- hr_scorer_judge(cfg, v, grader_judge)
#> Warning in hr_scorer_judge(cfg, v, grader_judge): This judge scorer has no
#> admission, so its accuracy is triage: no registered thresholds were checked
#> against its validation record. Its rows stay reportable for now; pass
#> `admission = hr_judge_admit(...)` to hr_scorer_judge() to check them. Shown
#> once per session.
judge_scorer$fn("What was revenue?", "It came to 45.2 million dollars.", "45.2 million")$correct
#> [1] TRUE
```

The warning comes once per session: this scorer has no admission, so its
rows count as accuracy only because the default keeps them reportable.
“From a review sample to a corrected estimate” below admits a judge and
scores with the admission.

Accuracy scored by a judge carries the judge’s own errors.
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
corrects judge-scored accuracy with human labels on a sample, by
prediction-powered inference (PPI++ by default). Here a lenient judge
passes 30% of wrong answers on 1000 items, and people label 150 of them:

``` r

set.seed(7)
truth <- rbinom(1000, 1, 0.6)
lenient <- ifelse(truth == 1, rbinom(1000, 1, 0.95), rbinom(1000, 1, 0.3))
labelled <- rep(NA, 1000)
picked <- sample(1000, 150)
labelled[picked] <- truth[picked]
hr_judge_ppi(lenient, labelled)[, c("estimate", "lower", "upper", "judge_mean")]
#>    estimate     lower     upper judge_mean
#> 1 0.5668593 0.5053991 0.6283196      0.698
mean(truth)
#> [1] 0.594
```

The judge alone gives 0.698. Corrected with the 150 labels, the estimate
is 0.567, and its interval, 0.505 to 0.628, holds the true share of
0.594. If the labelled items were drawn with unequal probabilities, pass
`inclusion_prob` and the correction is inverse probability weighted. The
interval is a normal approximation and runs narrow with few labels at
small inclusion probabilities.

### Choosing items for people to review

The labels behind
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
and
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
have to come from somewhere.
[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
picks the benchmark outputs people label, for one of two purposes.

An estimate sample (`purpose = "estimate"`, the default) is a stratified
random draw. Each row carries its `inclusion_prob`, so
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
and
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
can weight it. Use only these samples for those two or any figure you
report. The plain sensitivity and specificity of
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
count every labelled item once, so they hold for the population only
with an equal-probability sample: one stratum, or proportional
allocation. Proportional allocation rounds each stratum’s size to a
whole number, so with a small `n` over many strata the probabilities can
still differ; the print says so when they do. Oversampling a rare
verdict with `allocation = "equal"` to reach 50 of each class biases the
plain rates. Pass the sample’s probabilities as
`hr_judge_validate(inclusion_prob =)` and the record adds
design-weighted rates beside them, which admission reads in their place.
A triage sample (`purpose = "triage"`) puts the outputs you most want a
person to see first, by a `priority` you give, such as the runs where a
judge and an exact match disagree. Its probabilities are `NA`.
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
and
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
refuse `NA`, and
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
refuses it with class `hr_judge_triage_sample`, so a triage sample
cannot turn into an accuracy figure through them.

``` r

yes_no <- hr_reference(items = setNames(as.list(1:40), sprintf("q%02d", 1:40)),
                       labels = rep(c("yes", "no"), 20),
                       cluster = rep(letters[1:8], each = 5), split = "test")
always_yes <- hr_arm("always_yes", function(item, ctx) "yes")
thirds <- hr_arm("thirds", function(item, ctx) if (item %% 3 == 0) "no" else "yes")
yn_bench <- hr_benchmark(list(always_yes, thirds), yes_no, runs = 5, client = NULL)

to_label <- hr_review_sample(yn_bench, 120, strata = "arm", overlap = 0.25,
                             unit = "run", seed = 2026)
to_label
#> <hr_review_sample> estimate: 120 run(s), 120 row(s); seed 2026; proportional allocation
#>  stratum    N   n  inclusion_prob
#>  always_yes 200 60 0.3000        
#>  thirds     200 60 0.3000        
#>   Double-labelled: 30 run(s) (overlap 0.25).
#>   Expected rows per class in the sample, estimated from the scorer's verdicts (`correct`) on the population:
#>     pass: 58.5 expected (195 in the population)
#>     fail: 61.5 expected (205 in the population)
#>   Admission route for a claim that a judge stands in for people (a scoring claim needs none):
#>     (ceiling route: the judge's kappa with people against the kappa between one fixed pair of people on the double-labelled units)
#>     ceiling route supported with one fixed pair of raters, but 30 double-labelled runs is under 50, where the kappa interval is about plus or minus 0.2.
#>     alternative annotator test possible if 3 or more annotators each label 30 or more of these 120 runs.
```

The print says how many passing and failing outputs to expect, against
the 50 of each that
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
needs, and which admission route the double-labelled share supports if
you claim the judge can stand in for people.
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
checks that claim later; the route says which evidence the sample can
hold. The ceiling route compares the judge’s kappa with people against
the kappa between one fixed pair of people on the double-labelled runs,
and needs 30 of them; under 50 the kappa interval is about plus or minus
0.2. For arms that call a model, `hr_bench_outputs(bench, to_label)`
returns the reply each sampled run got, read from the run’s trace, and
[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
writes those replies as blind sheets for people to grade. These stand-in
arms call none; “From a review sample to a corrected estimate” below
runs the whole loop with arms that do.

The sample keeps the draw honest only if you pass its probabilities on.
Give
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
one value per benchmark row, `NA` off the sample, next to the labels on
the same rows:

``` r

labels <- rep(NA, nrow(yn_bench))
labels[to_label$row] <- human_labels   # one per sampled row, from the sheet
pi <- rep(NA, nrow(yn_bench))
pi[to_label$row] <- to_label$inclusion_prob
hr_judge_ppi(yn_bench$correct, labels, inclusion_prob = pi)
```

Nothing stops you from giving
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
or
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
a constant of your own, or no probabilities at all; the figure then
rests on your claim about how the labelled items were chosen.

### Rubrics

A rubric passed to
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
as a string has no version, no author and no hash of its own, so two
people cannot tell whether they graded with the same one.
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
makes it an object: one criterion, the grades a judge may give, the
grades that pass, a description of each grade (its anchor) and worked
examples. Its `rubric_sha256` is a SHA-256 over what the judge reads, so
the same rubric has the same hash on any machine and in any language:

``` r

rubric <- hr_rubric("Does the response give the reference's answer?",
                    anchors = c(pass = "States the same figure as the reference.",
                                fail = "States another figure, or none."),
                    examples = data.frame(input = "What was revenue in 2024?",
                                          output = "Revenue came to 45.2 million.",
                                          grade = "pass", why = "The figure matches."),
                    id = "faithful-answer", version = 1, author = "A. Person")
rubric
#> <hr_rubric db80a095c2be> faithful-answer version 1, nominal scale, reference required
#>   criterion: Does the response give the reference's answer?
#>   levels: pass, fail (pass: pass)
#>   anchors:
#>     pass: States the same figure as the reference.
#>     fail: States another figure, or none.
#>   examples: 1
#>     1. grade: pass
#>        input: What was revenue in 2024?
#>        output: Revenue came to 45.2 million.
#>        why: The figure matches.
#>   author: A. Person
#>   validations: 0 carried, each for one judge configuration
```

The hash covers the criterion, the reference rule, the scale, the
levels, the pass levels, the anchors and the examples. It leaves out the
id, the version, the author, the notes and the creation time. A new
author or version label keeps the hash, and any change to what the judge
reads gives a new one. Spaces and line ends around the text and the
order of the anchors do not count:

``` r

relabelled <- hr_rubric("Does the response give the reference's answer?\n",
                        anchors = c(fail = "States another figure, or none.",
                                    pass = "States the same figure as the reference."),
                        examples = rubric$examples, author = "B. Person")
identical(relabelled$rubric_sha256, rubric$rubric_sha256)
#> [1] TRUE
```

A rubric judges a response against a reference answer, as grade mode
does; every rubric file says `"reference": "required"`. On a ranked
scale, `pass_levels` names every grade that passes, so with 4 and 5
passing a 4 counts as a pass. List the grades best first:

``` r

hr_rubric("How well does the summary keep the source's findings?",
          levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))$pass_levels
#> [1] "5" "4"
```

[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
writes the rubric as a `"harnessr-rubric"` file in the envelope
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
describes under “Files harnessr writes”, and
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
reads a file, or the same JSON as text, back:

``` r

path <- tempfile(fileext = ".json")
hr_rubric_save(rubric, path)
back <- hr_rubric_read(path)
identical(back$rubric_sha256, rubric$rubric_sha256)
#> [1] TRUE
as_json(back)
#> {
#>   "author": "A. Person",
#>   "created_utc": "2026-12-02T10:15:04Z",
#>   "format": "harnessr-rubric",
#>   "harnessr": "0.7.0.9000",
#>   "hr_schema_version": 1,
#>   "id": "faithful-answer",
#>   "rubric": {
#>     "anchors": {
#>       "fail": "States another figure, or none.",
#>       "pass": "States the same figure as the reference."
#>     },
#>     "criterion": "Does the response give the reference's answer?",
#>     "examples": [
#>       {
#>         "grade": "pass",
#>         "input": "What was revenue in 2024?",
#>         "output": "Revenue came to 45.2 million.",
#>         "why": "The figure matches."
#>       }
#>     ],
#>     "levels": [
#>       "pass",
#>       "fail"
#>     ],
#>     "pass_levels": [
#>       "pass"
#>     ],
#>     "reference": "required",
#>     "scale": "nominal"
#>   },
#>   "rubric_sha256": "db80a095c2be029eec56658dea5a9e5325a30166c65d50bac9f22e6868494bf5",
#>   "validations": [],
#>   "version": "1"
#> }
#> 
```

Saving a rubric you read from a file this version of harnessr wrote
gives the same bytes again. A file from another version comes back with
this version in its `harnessr` field, so compare `rubric_sha256`, not
the bytes, across versions. The reader rebuilds the rubric with the
rules of
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
and computes `rubric_sha256` again, so an edit to the rubric block that
kept the old hash is refused with `hr_rubric_hash_mismatch`:

``` r

edited <- sub("States the same figure", "States any figure",
              as_json(rubric, pretty = FALSE), fixed = TRUE)
tryCatch(hr_rubric_read(edited), hr_rubric_hash_mismatch = conditionMessage)
#> [1] "The file's rubric does not match its `rubric_sha256`: it was changed or damaged, or written by a program that hashes it another way. To change a rubric, read it, build it again with hr_rubric() and save that."
```

To change a rubric you were sent, read it, build it again with
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
from its parts and your change, and save the new one. It gets a new
hash:

``` r

anchors <- back$anchors
anchors[["fail"]] <- "States another figure."
changed <- hr_rubric(back$criterion, anchors = anchors, examples = back$examples,
                     id = back$id, version = 2, author = back$author)
changed$rubric_sha256 == back$rubric_sha256
#> [1] FALSE
```

A field the format does not define is refused with `hr_bad_rubric`; put
fields of your own under a top-level `"extra"` object, which the reader
keeps. The name `criteria` is reserved for rubrics with more than one
criterion and refused. `validations` carries judge validation records
for sharing:
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
adds one, and “Sharing a validation record” below shows how a record is
read and what it proves. Each record holds for the one judge
configuration, model included, that it was made for. A record never
makes the rubric itself “validated”.

A rubric someone sends you is prompt text a stranger wrote. Print it and
read the criterion, the anchors and the examples before your judge reads
them. Printing shows all three in full and writes control characters as
visible escape codes, so a terminal cannot hide part of the text.

A grade-mode judge takes the rubric object in place of a string.
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
renders it as text in a fixed layout, the criterion, then the anchors in
level order, then the examples, and the judge reads that text after
`Rubric:`:

``` r

graded <- hr_judge_config("mock-judge", rubric, mode = "grade")
graded
#> <hr_judge_config 6ee3f529e08f> grade, 2 order(s), unanimous
#>   model: mock-judge
#>   grades: pass, fail (pass: pass)
#>   rubric: faithful-answer, rubric_sha256 db80a095c2be
cat(graded$rubric)
#> Does the response give the reference's answer?
#> 
#> Grades:
#> - pass: States the same figure as the reference.
#> - fail: States another figure, or none.
#> 
#> Example 1:
#> Input: What was revenue in 2024?
#> Output: Revenue came to 45.2 million.
#> Grade: pass
#> Why: The figure matches.
```

The rubric’s levels become the only grades the judge may give, and the
reply schema asks for one of them. The hash covers the rendered text,
the `rubric_sha256` and the pass levels. An edited anchor gives a new
configuration, and so would a harnessr version that renders rubrics
another way, so
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
drops the records made for the old one. A string rubric keeps the hash
it had before. Select and pairwise verdicts are not grades, so those
modes refuse a rubric object with `hr_rubric_mode`:

``` r

tryCatch(hr_judge_config("mock-judge", rubric, mode = "select"),
         hr_rubric_mode = conditionMessage)
#> [1] "A rubric object works with mode \"grade\" only: a select verdict is not a grade. Give mode \"grade\", or a string rubric."
```

[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
counts a run as right when the judge’s grade is one of the pass levels.
On the five-point scale, where 5 and 4 pass, a 4 is right and a 3 is
not:

``` r

five <- hr_rubric("How well does the summary keep the source's findings?",
                  levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
five_cfg <- hr_judge_config("mock-judge", five, mode = "grade")
set.seed(3)
human5 <- rep(c(TRUE, FALSE), c(60, 60))
v5 <- hr_judge_validate(five_cfg, data.frame(judge = ifelse(runif(120) < 0.9, human5, !human5),
                                             human = human5), B = 200)
grade_with <- function(g) {
  hr_mock_client(function(messages, params) sprintf('{"verdict": "%s", "reason": "."}', g))
}
hr_scorer_judge(five_cfg, v5, grade_with("4"))$fn("q", "A summary.", "The source.")$correct
#> [1] TRUE
hr_scorer_judge(five_cfg, v5, grade_with("3"))$fn("q", "A summary.", "The source.")$correct
#> [1] FALSE
```

With grade labels as text,
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
counts every pass level as positive in the same way.

### The rubric test vector

The rubric block of this rubric, written as canonical JSON, and its
SHA-256. Before writing it,
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
trims each string, writes a missing or `NA` example field as `""`, keeps
the levels in their order and puts the pass levels in that order. The
hash was computed apart from harnessr, with `sha256sum` on the text and
with Python’s
`json.dumps(block, sort_keys=True, separators=(",", ":"), ensure_ascii=False)`
and `hashlib.sha256`, and the package’s tests check the same vector.

``` r

hr_rubric("Does the response give the reference's answer?",
          anchors = c(fail = "States another figure, or none.",
                      pass = "States the same figure as the reference."),
          examples = data.frame(input = "What was revenue in 2024?",
                                output = "Revenue came to 45.2 million.",
                                grade = "pass", why = NA))
```

``` json
{"anchors":{"fail":"States another figure, or none.","pass":"States the same figure as the reference."},"criterion":"Does the response give the reference's answer?","examples":[{"grade":"pass","input":"What was revenue in 2024?","output":"Revenue came to 45.2 million.","why":""}],"levels":["pass","fail"],"pass_levels":["pass"],"reference":"required","scale":"nominal"}
```

SHA-256:
`20817ad5f397b96432f5adb271cadf23c85d3889d223c95af3e8f2ed1b2c7d91`

### Sharing a validation record

A validation record holds for one judge configuration, and anyone who
runs that configuration can use it.
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
writes the record `v` from above as a `"harnessr-judge-validation"`
file, and
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
reads it back:

``` r

labels <- data.frame(judge = judged, human = human)
record_path <- tempfile(fileext = ".json")
hr_judge_validation_save(v, record_path)
shared <- hr_judge_validation_read(record_path)
shared
#> <hr_judge_validation> config e9b61470aa4b (grade, mock-judge)
#>   origin: file, record_sha256 6296e0bacb93
#>   task: not given, labels_sha256 882720647ca0
#>   items: 120 labelled (60 positive, 60 negative), 2 unresolved, 0 dropped
#>   kappa:       0.850 [0.750, 0.950]
#>   sensitivity: 0.933 [0.841, 0.974], n = 60, half-width 0.067
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.017 [0.005, 0.059], 2 of 120
hr_judge_valid(shared, cfg)
#> [1] TRUE
```

The file is canonical JSON in the envelope
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
describes under “Files harnessr writes”. Beside the figures it stores
how they were made: `B` and `seed` of the bootstrap, the minimums per
class, the value counted as positive, an optional `task` and
`labels_sha256`, the SHA-256 of the label table. `record_sha256` is the
SHA-256 of the file’s canonical JSON without `record_sha256` and
`harnessr`. The reader computes it again and refuses a file that has
changed since it was written, with `hr_judge_validation_hash_mismatch`:

``` r

bent <- sub('"n_pos":60', '"n_pos":61', as_json(v, pretty = FALSE), fixed = TRUE)
tryCatch(hr_judge_validation_read(bent), hr_judge_validation_hash_mismatch = conditionMessage)
#> [1] "The file's content does not match its `record_sha256`: it was changed or damaged after it was written."
```

A record read from a file has `origin = "file"`.
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
checks it by its `record_sha256`, then compares its `config_hash` with
your configuration’s hash as it does for a record of your own. A record
made for another model fails:

``` r

hr_judge_valid(shared, hr_judge_config("other-judge", cfg$rubric, mode = "grade"))
#> [1] FALSE
#> attr(,"reason")
#> [1] "the judge configuration changed since validation (model)"
```

`task` names the task the labels came from.
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
does not compare it with anything, so a record made on one task passes
on another. Print the record and read its task before you rely on it.

A hash proves integrity, not authorship. `record_sha256` shows the file
has not changed since someone wrote it. It cannot show who wrote it,
that a judge gave those verdicts or that people made the labels: anyone
can write a record with good figures and a label table that gives them.
So
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
refuses a record read from a file, with class `hr_judge_unverified`,
even when
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
accepts it:

``` r

tryCatch(hr_scorer_judge(cfg, shared, grader_judge),
         hr_judge_unverified = function(e) "refused")
#> [1] "refused"
```

You have three ways to go on, and each shows something different.

- [`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  recomputes the figures from the label table you were sent and makes no
  model calls. A match shows the table gives the record’s counts and
  estimates. It cannot show that a judge gave the `judge` column or that
  people gave the `human` column. The scorer still refuses the record
  after a check.
- `trust = TRUE` in
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  uses the record as it is. The scorer’s trace names the record by its
  `record_sha256` under `meta$validation`, so a reader of the trace sees
  that the scores rest on a record nobody reproduced. It adds no
  evidence about the record.
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  runs your judge on the shared items through your client, one request
  per item and order, and validates its verdicts against the shared
  human labels with the record’s `B` and `seed`. The result is a record
  made in your session, which the scorer accepts. It shows what your
  judge says on those items. It cannot show that people made the labels.

The check compares counts exactly, point estimates within 1e-9 and the
kappa interval within `tolerance` (0.01), and leaves out `validated_at`
and `hash`. One changed label fails it:

``` r

hr_judge_validation_check(shared, labels)
#> <hr_judge_validation_check> the labels give the record's figures
#>   labels_sha256: matches (882720647ca0)
#>   A match shows the labels give these figures, not who made the labels.
changed <- labels
changed$human[1] <- !changed$human[1]
hr_judge_validation_check(shared, changed)$ok
#> [1] FALSE
```

Trusting the record writes it to the trace:

``` r

trusted <- hr_scorer_judge(cfg, shared, grader_judge, trust = TRUE)
trusted$trace$meta$validation[c("origin", "trusted")]
#> $origin
#> [1] "file"
#> 
#> $trusted
#> [1] TRUE
```

To revalidate, you need the items the labels were made on. Here each
item’s response states the right figure where the simulated judge passed
it, and a stand-in judge reads the response:

``` r

items <- data.frame(response = ifelse(judged %in% TRUE, "Revenue was 45.2 million.",
                                      "Revenue was 51.8 million."),
                    reference = "45.2 million")
revenue_judge <- hr_mock_client(function(messages, params) {
  response <- sub(".*Response to grade:\n([^\n]*).*", "\\1", messages[[2]]$content)
  ok <- grepl("45.2 million", response, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "Compared."}', if (ok) "pass" else "fail")
})
mine <- hr_judge_revalidate(shared, cfg, items, human, revenue_judge)
mine$origin
#> [1] "session"
attr(mine, "trace")$calls
#> [1] 240
rbind(shared = shared$kappa, mine = mine$kappa)
#>        estimate     lower     upper
#> shared     0.85 0.7497045 0.9497235
#> mine       0.85 0.7497045 0.9497235
inherits(hr_scorer_judge(cfg, mine, revenue_judge), "hr_scorer")
#> [1] TRUE
```

The kappa figures match: the stand-in gives the verdicts the simulated
judge gave, and the two items that judge left unresolved now fail, which
counts the same way. The swap rate differs, since the stand-in never
changes its verdict with the order. A large gap between a shared record
and yours means the judge, the items or the labels are not what the
record says.

A rubric file carries records in its `validations` array, each the
object a validation file holds.
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
adds one made for a configuration built from that rubric, and
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
reads each with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
so they come back with `origin = "file"`. Attaching a record leaves
`rubric_sha256` as it was:

``` r

graded_v <- hr_judge_validate(graded, data.frame(judge = ifelse(judged %in% TRUE, "pass", "fail"),
                                                 human = ifelse(human, "pass", "fail")),
                              B = 200)
with_record <- hr_rubric_attach(rubric, graded_v)
identical(with_record$rubric_sha256, rubric$rubric_sha256)
#> [1] TRUE
rubric_path <- tempfile(fileext = ".json")
hr_rubric_save(with_record, rubric_path)
hr_rubric_read(rubric_path)$validations[[1]]$origin
#> [1] "file"
```

### Human scores

People who grade the items a judge grades produce a table: who scored
which item, with what grade, and whether they finished.
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
reads that table, one row per item and rater, into fixed columns and
checks every value against a scale. Pass the rubric as the scale, and
the scores carry its `rubric_sha256`:

``` r

raw <- data.frame(
  task = c("q1", "q1", "q2", "q2", "q3"),
  annotator = c("ana", "ben", "ana", "ben", "ana"),
  grade = c("pass", "fail", "pass", "pass", ""),
  state = c("submitted", "submitted", "submitted", "submitted", "draft"),
  comment = c("", "Too short.", "", "", "")
)
scores <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                    scale = rubric, status = "state", rater_key = "a key kept elsewhere",
                    source = "example sheet")
scores
#> <hr_scores> 4 scores from 2 raters on 2 items
#>   scale: rubric faithful-answer, rubric_sha256 db80a095c2be
#>   status: column `state`, kept submitted, complete, completed, approved; dropped 1 (draft 1)
#>   rater ids: HMAC-SHA256 under a key not stored
#>   source: "example sheet", source_sha256 73663031b4e1
#>  item_id                                                         rater_id value
#>       q1 9285a1daa4578f50a9a08a688bf3774bf17e9e6d9e18eff7e47efddb9d3eaf5a  pass
#>       q1 bbee694b73be52979fb824dbeae6139e6585059b5a37d32682e58ad1c9a16969  fail
#>       q2 9285a1daa4578f50a9a08a688bf3774bf17e9e6d9e18eff7e47efddb9d3eaf5a  pass
#>       q2 bbee694b73be52979fb824dbeae6139e6585059b5a37d32682e58ad1c9a16969  pass
#>     status started_utc completed_utc seconds row
#>  submitted        <NA>          <NA>      NA   1
#>  submitted        <NA>          <NA>      NA   2
#>  submitted        <NA>          <NA>      NA   3
#>  submitted        <NA>          <NA>      NA   4
```

The draft row is counted under `dropped` and not checked. The comment
column is gone:
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
keeps the columns its arguments name and any you list in `keep`, so free
text a rater wrote leaves only when you ask. `rater_key` replaces each
rater id with an HMAC-SHA256 under the key, and the key is stored
nowhere in the result. Keep it outside the data and use the same key for
every file, so a rater keeps one id across files.

A value off the scale stops the import, with every problem listed once:

``` r

raw$grade[2] <- "unsure"
tryCatch(hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                   scale = rubric, status = "state"),
         hr_bad_scores = function(e) e$problems)
#>   row item rater  value                                                  reason
#> 1   2   q1   ben unsure 'unsure' is not a level of the rubric ("pass", "fail").
```

[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
does the same from a CSV file, as a spreadsheet saves “CSV UTF-8”, and
records the SHA-256 of the file’s bytes as `source_sha256`. A second
score from one rater for one item is an error, unless you pass
`duplicates = "last"` with a `completed` column; then the score
completed last is kept and the others are counted.

[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
reads a Label Studio project exported as JSON and returns the same
`hr_scores` table. Name the control tag that holds the grade with
`from_name`. Each annotation becomes one row: the task’s `id` is the
item, `completed_by` the rater, `lead_time` the seconds, and
`completed_at`, or `updated_at` when it is missing, the time. A
`choices` tag must hold one choice and a `rating` tag gives its number;
other tags stop the read. Cancelled annotations are counted under
`dropped` unless you pass `keep_cancelled = TRUE`.

``` r

ls_path <- tempfile(fileext = ".json")
writeLines('[
  {"id": 1, "data": {"text": "Revenue came to 45.2 million."},
   "annotations": [
     {"id": 11, "completed_by": 10, "was_cancelled": false, "lead_time": 6.5,
      "completed_at": "2026-12-01T10:00:00Z",
      "result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["pass"]}}]},
     {"id": 12, "completed_by": {"email": "ana@example.org"}, "was_cancelled": false,
      "lead_time": 9, "updated_at": "2026-12-01T10:04:00Z",
      "result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["fail"]}}]}],
   "predictions": [
     {"result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["fail"]}}]}]}
]', ls_path)
ls_scores <- gr_read_label_studio(ls_path, from_name = "grade", rubric = rubric,
                                  rater_key = "a key kept elsewhere")
unlink(ls_path)
ls_scores
#> <hr_scores> 2 scores from 2 raters on 1 item
#>   scale: rubric faithful-answer, rubric_sha256 db80a095c2be
#>   status: column `was_cancelled`, kept submitted; dropped none
#>   rater ids: HMAC-SHA256 under a key not stored
#>   source: "/tmp/RtmpiJGtrg/file2c0279606ff4.json", source_sha256 af5165d53d5e
#>  item_id                                                         rater_id value
#>        1 0345b64b4f441fc964e49d80250f1930027a633a606b8c970c4f6b6f204d3a78  pass
#>        1 4ae4d09c3afe10f3984fef1d8f909c8d84ed2b6a35943065f312cb8e139ebc66  fail
#>     status started_utc       completed_utc seconds row annotation_id
#>  submitted        <NA> 2026-12-01 10:00:00     6.5   1            11
#>  submitted        <NA> 2026-12-01 10:04:00     9.0   2            12
```

The second rater is named by email, so the read needs `rater_key`;
without it, it stops with class `gr_rater_email`. The email is put in
lower case, replaced by its HMAC and kept nowhere, and with a key every
rater id is replaced.
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
keeps the case of an id, so a CSV of scores gets the same ids under the
same key only when its emails are in lower case. Predictions are model
guesses, so the reader never reads them, and the task’s `data` is
dropped. `source_sha256` is the SHA-256 of the file’s bytes.

This long table is the record of what people said. The functions below
build views from it and leave it unchanged. Take three raters who scored
120 answers on the rubric, each missing a few:

``` r

set.seed(8)
panel_ids <- sprintf("a%03d", 1:120)
panel_truth <- rep(c("pass", "fail"), 60)
panel_flip <- function(p) ifelse(runif(120) < p, panel_truth, rev(panel_truth))
panel_raw <- data.frame(item_id = rep(panel_ids, 3),
                        rater_id = rep(c("r1", "r2", "r3"), each = 120),
                        value = c(panel_flip(0.95), panel_flip(0.9), panel_flip(0.9)))
# r3 skipped the first ten answers.
panel_raw <- panel_raw[!(panel_raw$rater_id == "r3" & panel_raw$item_id %in% panel_ids[1:10]), ]
panel <- hr_scores(panel_raw, scale = rubric)
```

[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
spreads the table into a matrix, one row per item and one column per
rater, with `NA` where a rater skipped an item.
`hr_agreement(coders =)`,
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
and `hr_reference(coders =)` take it as it is.
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
runs
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
on that matrix and reports Krippendorff’s alpha, at the rubric’s level
of measurement unless you pass `level`:

``` r

head(hr_scores_coders(panel), 3)
#>      r1     r2     r3
#> a001 "pass" "pass" NA
#> a002 "fail" "fail" NA
#> a003 "pass" "pass" NA
hr_scores_agreement(panel, B = 200)
#> <hr_agreement> 3 coders, nominal, 120 pairable item(s)
#> 
#> Coincidence matrix:
#>      fail pass
#> fail  139   32
#> pass   32  147
#> 
#>             statistic estimate se lower upper
#>     percent agreement    0.817 NA    NA    NA
#>  Krippendorff's alpha    0.635 NA 0.514 0.727
#> 
#> Intervals at 95%; bootstrap B = 200, seed 1.
```

[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
gives each item one value. An item one rater scored keeps that score,
and so does an item its raters agree on. Where they disagree,
`"majority"` takes the value more than half of them gave, `"unanimous"`
takes none, and `"adjudicated"` takes the value an adjudicator gave. An
item without a value gets `NA` and `conflict = TRUE`, and the print
counts those items:

``` r

panel_cons <- hr_scores_consensus(panel)
panel_cons
#> <hr_scores_consensus> 120 items, rule "majority"
#>   raters disagreed on 32; 1 left NA as a conflict
#>  item_id value n_raters consensus_from conflict
#>     a001  pass        2      unanimous    FALSE
#>     a002  fail        2      unanimous    FALSE
#>     a003  pass        2      unanimous    FALSE
#>     a004  fail        2      unanimous    FALSE
#>     a005  pass        2      unanimous    FALSE
#>     a006  fail        2      unanimous    FALSE
#> ... and 114 more row(s)
```

A tie stays `NA`: two raters who split on an item leave no majority, and
neither grade is a safe guess on an arbitrary scale.
[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
in the document layer settles a screening tie as `"include"` and stops
on an unsettled disagreement. Scores here can be on any scale, so the
conflicts are counted and left for you to settle.

Under `"adjudicated"` every disagreement goes to an adjudicator,
including one a majority would settle. Without an adjudication each of
them is a conflict, which gives you the list to send. Pass the grades
that come back in `adjudication`; an item the adjudicator left out stays
`NA`:

``` r

to_settle <- hr_scores_consensus(panel, "adjudicated")
open_items <- to_settle$item_id[to_settle$conflict]
length(open_items)
#> [1] 32
settled <- hr_scores_consensus(panel, "adjudicated",
                               adjudication = data.frame(
                                 item_id = open_items,
                                 value = panel_truth[match(open_items, panel_ids)]))
attr(settled, "conflicts")
#> [1] 0
```

[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
puts the judge’s verdict on each item beside the consensus, in the
columns
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
takes. A configuration built from a rubric grades against that rubric,
so the scores must carry the same `rubric_sha256`. Scores read against
another rubric, or against no rubric, are refused with class
`hr_scores_rubric_mismatch`:

``` r

panel_verdicts <- data.frame(item_id = panel_ids,
                             judge = ifelse(runif(120) < 0.9, panel_truth, rev(panel_truth)))
panel_labels <- hr_scores_judge_labels(panel, panel_verdicts, consensus = settled,
                                       judge_config = graded)
hr_judge_validate(graded, panel_labels, B = 200)
#> <hr_judge_validation> config 6ee3f529e08f (grade, mock-judge)
#>   origin: session, record_sha256 342e952f884a
#>   task: not given, labels_sha256 58ed7f31721a
#>   items: 120 labelled (60 positive, 60 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.767 [0.649, 0.883]
#>   sensitivity: 0.883 [0.778, 0.942], n = 60, half-width 0.082
#>   specificity: 0.883 [0.778, 0.942], n = 60
#>   swap inconsistency: 0.000 [0.000, 0.031], 0 of 120
```

A configuration with a string rubric has no `rubric_sha256` to compare.
The scores are accepted, a message says no rubric check was possible,
and the `rubric_check` attribute of the result is `"none"`.

A reference set built from scores takes the consensus as its labels and
the matrix as its coders. Both list the items in the order they first
appear in the scores, so their rows line up:

``` r

panel_ref <- hr_reference(settled$item_id, labels = settled$value,
                          cluster = settled$item_id, split = "test",
                          coders = hr_scores_coders(panel))
panel_ref
#> <hr_reference> 120 item(s) in 120 cluster(s)
#>   splits: test 120 
#>   coders: r1, r2, r3
#>   hash: d7b34a10cd7d
```

Once a benchmark has scored a reference,
[`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
refuses new items with class `hr_reference_locked`, scores or not. When
more scores come in after that, read them with the earlier ones and
build a new reference from the whole table.

Labels people write on
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
sheets become scores too. Give `reviewers` the raters’ ids in place of a
count: each rater gets `<name>_<id>.csv`, and the `reviewer` column
holds the id. Use codes such as `r01` rather than names; an id becomes
part of a file name, so it may hold only ASCII letters (a to z, A to Z),
digits, `.`, `_` and `-`. A judge sheet written with `rubric` takes its
verdicts from the rubric’s levels and puts the criterion, the anchors
and the worked examples in the instructions file. The rubric grades
against a reference answer, so give the items a `reference` column: it
goes on the sheet beside the candidate, blind or not. Every row carries
`rubric_id` and `rubric_sha256`, so a sheet says which rubric it was
labelled under:

``` r

answers <- data.frame(item_id = c("q1", "q2", "q3"),
                      question = "What was revenue?",
                      candidate = c("Revenue came to 45.2 million.", "Revenue rose.",
                                    "Revenue was 52 million."),
                      reference = "45.2 million")
judge_path <- file.path(tempdir(), "graded.csv")
judge_sheet <- gr_label_sheet("judge", answers, path = judge_path, rubric = rubric,
                              reviewers = c("r01", "r02"))
unique(judge_sheet[, c("reviewer", "rubric_id")])
#>   reviewer       rubric_id
#> 1      r01 faithful-answer
#> 4      r02 faithful-answer
names(judge_sheet)
#> [1] "item_id"       "reviewer"      "question"      "candidate"    
#> [5] "reference"     "rubric_id"     "rubric_sha256" "verdict"      
#> [9] "note"
judge_files <- attr(judge_sheet, "paths")[1:2]
basename(judge_files)
#> [1] "graded_r01.csv" "graded_r02.csv"
```

Each rater fills `verdict` with `pass` or `fail`. Here the filling is
simulated, and `r02` has not reached the last answer yet.
`gr_read_labels(judge_files, "judge", rubric = rubric)` checks every
verdict against the rubric’s levels and every row’s hash against the
rubric. Its `sources` attribute keeps each file’s path, the SHA-256 of
its bytes and when it was read:

``` r

fill <- function(file, verdicts) {
  s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- verdicts
  write.csv(s, file, row.names = FALSE, na = "")
}
fill(judge_files[1], c("pass", "fail", "fail"))
fill(judge_files[2], c("pass", "fail", ""))
sheet_labels <- gr_read_labels(judge_files, "judge", rubric = rubric)
src <- attr(sheet_labels, "sources")
data.frame(file = basename(src$path), sha256 = substr(src$sha256, 1, 16))
#>             file           sha256
#> 1 graded_r01.csv 49f3e120a0b090b8
#> 2 graded_r02.csv 833a7e5010228906
```

[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
turns the labels into an `hr_scores` table through
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
with the reviewer as `rater_id` and the rubric as the scale. The row not
yet labelled is counted under `dropped`, and `source_sha256` comes from
the two files’ hashes:

``` r

sheet_scores <- gr_labels_scores(sheet_labels)
sheet_scores
#> <hr_scores> 5 scores from 2 raters on 3 items
#>   scale: rubric faithful-answer, rubric_sha256 db80a095c2be
#>   status: column `status`, kept labelled; dropped 1 (not labelled 1)
#>   source: "judge label sheets: graded_r01.csv, graded_r02.csv", source_sha256 5dbefc56c024
#>  item_id rater_id value   status started_utc completed_utc seconds row
#>       q1      r01  pass labelled        <NA>          <NA>      NA   1
#>       q2      r01  fail labelled        <NA>          <NA>      NA   2
#>       q3      r01  fail labelled        <NA>          <NA>      NA   3
#>       q1      r02  pass labelled        <NA>          <NA>      NA   4
#>       q2      r02  fail labelled        <NA>          <NA>      NA   5
identical(attr(sheet_scores, "rubric_sha256"), rubric$rubric_sha256)
#> [1] TRUE
```

This long table is the record of what people said. Views built from it,
such as an items by raters matrix for
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
or one consensus label per item, come in a later version.

### From a review sample to a corrected estimate

The steps above meet in one loop: draw the runs people grade, write them
blind sheets, read the sheets back, and use the grades to validate a
judge and correct its accuracy figure. Here two arms add numbers through
a stand-in model. `careful` gets 9 sums in 10 right and `hasty` 1 in 5:

``` r

sums <- hr_reference(items = setNames(as.list(sprintf("What is %d plus %d?", 1:40, 1:40)),
                                      sprintf("s%02d", 1:40)),
                     labels = as.character(2 * (1:40)),
                     cluster = rep(sprintf("c%d", 1:10), each = 4), split = "test")
adder <- hr_mock_client(function(messages, params) {
  ask <- messages[[1]]$content
  k <- as.integer(sub(".*What is ([0-9]+) plus.*", "\\1", ask))
  right <- if (startsWith(ask, "Careful")) k %% 10 != 0 else k %% 5 == 0
  as.character(if (right) 2 * k else 2 * k + 1)
})
careful <- hr_arm("careful", function(item, ctx) ctx$call(paste("Careful:", item))$text)
hasty <- hr_arm("hasty", function(item, ctx) ctx$call(paste("Quick:", item))$text)
sum_bench <- hr_benchmark(list(careful, hasty), sums, runs = 5, client = adder)
queue <- hr_review_sample(sum_bench, 160, overlap = 0.25, unit = "run", seed = 31)
queue
#> <hr_review_sample> estimate: 160 run(s), 160 row(s); seed 31; proportional allocation
#>  stratum N   n   inclusion_prob
#>  all     400 160 0.4000        
#>   Double-labelled: 40 run(s) (overlap 0.25).
#>   Expected rows per class in the sample, estimated from the scorer's verdicts (`correct`) on the population:
#>     pass: 88.0 expected (220 in the population)
#>     fail: 72.0 expected (180 in the population)
#>   Admission route for a claim that a judge stands in for people (a scoring claim needs none):
#>     (ceiling route: the judge's kappa with people against the kappa between one fixed pair of people on the double-labelled units)
#>     ceiling route supported with one fixed pair of raters, but 40 double-labelled runs is under 50, where the kappa interval is about plus or minus 0.2.
#>     alternative annotator test possible if 3 or more annotators each label 30 or more of these 160 runs.
```

Before anyone grades, register what the judge must show.
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
writes down the bounds and the claim with the time it was made and a
SHA-256. A scoring claim uses the judge as a scorer whose figure
people’s grades correct, and needs sensitivity, specificity and swap
inconsistency only. A replacement claim says the judge stands in for the
people, and adds a route. The queue supports the ceiling route: its 40
double-labelled runs go to one fixed pair, though 40 is under the 50 the
design asks for.

``` r

sums_registration <- hr_judge_registration(sens_min = 0.85, spec_min = 0.50,
                                           claim = "replacement", route = "ceiling",
                                           task = "sums")
sums_registration
#> <hr_judge_registration> replacement claim, route ceiling
#>   origin: session, record_sha256 9ffc3127e9e0, created 2026-12-02T10:15:08.543Z
#>   task: sums
#>   sensitivity lower bound >= 0.85, specificity lower bound >= 0.50
#>   swap inconsistency <= 0.10
#>   judge kappa within 0.10 of the human kappa (one fixed pair)
registration_path <- file.path(tempdir(), "sums-registration.json")
hr_judge_registration_save(sums_registration, registration_path)
```

Keep the file with the queue, or send it to whoever checks the claim,
before the sheets go out. Its `created_utc` then comes before the time
the grades are read in.

[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
writes the sample as judge sheets, one per reviewer. Give it the outputs
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
reads from the traces, with the question and the reference answer added,
since the rubric grades against a reference. The sheet has no arm, no
run, no judge verdict and nothing about the draw. Each row has an opaque
`item_id`, and the rows are in an order drawn from the seed, by default
the queue’s own:

``` r

queue_out <- hr_bench_outputs(sum_bench, queue)
queue_out$question <- unlist(sums$items)[queue_out$item]
queue_out$reference <- unlist(sums$labels)[queue_out$item]
review_path <- file.path(tempdir(), "sums.csv")
review <- gr_review_sheet(queue, queue_out, review_path, rubric = rubric,
                          reviewers = c("r01", "r02", "r03"))
names(review)
#> [1] "item_id"       "reviewer"      "question"      "candidate"    
#> [5] "reference"     "rubric_id"     "rubric_sha256" "verdict"      
#> [9] "note"
basename(attr(review, "paths"))
#> [1] "sums_r01.csv"          "sums_r02.csv"          "sums_r03.csv"         
#> [4] "sums_instructions.txt" "sums_assignment.csv"
```

The 40 double-labelled runs go to one fixed pair, the first two
reviewers, and the other 120 are dealt out so that each is graded once
and the work is about even. Nothing on a sheet marks a shared run. The
assignment file says who grades what and which run each row is; it
unblinds the sheets, so keep it from the reviewers. Send each reviewer
their own sheet, `sums_<id>.csv`, and the shared
`sums_instructions.txt`, which gives the levels, the anchors and the
rubric’s `rubric_sha256`. A queue with double-labelled runs and one
reviewer stops with class `gr_review_overlap`.

``` r

review_assignment <- attr(review, "paths")[5]
assigned <- read.csv(review_assignment, fileEncoding = "UTF-8-BOM")
table(assigned$reviewer, shared = assigned$double_labelled)
#>      shared
#>       FALSE TRUE
#>   r01    27   40
#>   r02    27   40
#>   r03    66    0
```

Each reviewer writes `pass` or `fail` in `verdict`. Here the grading is
simulated: a reviewer passes a sum that matches the reference, and `r02`
slips on every twelfth row:

``` r

grade_sheet <- function(file, slip = 0) {
  s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- ifelse(s$candidate == s$reference, "pass", "fail")
  if (slip) {
    off <- seq(slip, nrow(s), by = slip)
    s$verdict[off] <- ifelse(s$verdict[off] == "pass", "fail", "pass")
  }
  write.csv(s, file, row.names = FALSE, na = "")
}
review_files <- attr(review, "paths")[1:3]
grade_sheet(review_files[1])
grade_sheet(review_files[2], slip = 12)
grade_sheet(review_files[3])
```

Read the sheets back with the rubric and the assignment. Without the
assignment, three reviewers with different rows would look incomplete
and warn with class `gr_labels_missing`. With it, the read checks each
row against the reviewer it was given to, warns only when an assigned
row is missing, and joins the run and draw back to each label:

``` r

review_labels <- gr_read_labels(review_files, "judge", rubric = rubric,
                                assignment = review_assignment)
head(review_labels[, c("reviewer", "verdict", "arm", "row", "inclusion_prob")], 3)
#>   reviewer verdict     arm row inclusion_prob
#> 1      r01    pass careful 303            0.4
#> 2      r01    pass careful 383            0.4
#> 3      r01    pass careful 173            0.4
```

[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
turns the labels into scores on the rubric. Where the pair disagree on a
shared run, an adjudicator settles it, simulated here as before:

``` r

review_scores <- gr_labels_scores(review_labels)
to_settle <- hr_scores_consensus(review_scores, "adjudicated")
open_rows <- to_settle$item_id[to_settle$conflict]
open_label <- review_labels[match(open_rows, review_labels$item_id), ]
review_settled <- hr_scores_consensus(review_scores, "adjudicated",
  adjudication = data.frame(item_id = open_rows,
                            value = ifelse(open_label$candidate == open_label$reference,
                                           "pass", "fail")))
attr(review_settled, "conflicts")
#> [1] 0
```

The judge grades every run of the benchmark. This one is lenient: it
also passes a sum one off the reference when the reference is a multiple
of 8. Each verdict is named by the run’s ledger id, and the assignment
turns the sampled runs’ ids into the sheet’s:

``` r

lenient <- hr_mock_client(function(messages, params) {
  shown <- messages[[2]]$content
  response <- as.integer(sub("(?s).*Response to grade:\\s*([0-9]+).*", "\\1", shown,
                             perl = TRUE))
  reference <- as.integer(sub("(?s).*Reference answer:\\s*([0-9]+).*", "\\1", shown,
                              perl = TRUE))
  ok <- response == reference || (abs(response - reference) == 1 && reference %% 8 == 0)
  sprintf('{"verdict": "%s", "reason": "Compared."}', if (ok) "pass" else "fail")
})
all_out <- hr_bench_outputs(sum_bench)
all_ref <- unlist(sums$labels)[all_out$item]
judged <- lapply(seq_len(nrow(all_out)), function(i) {
  hr_judge(all_out$output[i], lenient, mode = "grade", reference = all_ref[i],
           model = "mock-judge", rubric = rubric)
})
names(judged) <- all_out$ledger_id
sheet_id <- assigned$item_id[match(names(judged), assigned$ledger_id)]
on_sheet <- judged[!is.na(sheet_id)]
names(on_sheet) <- sheet_id[!is.na(sheet_id)]
review_pairs <- hr_scores_judge_labels(review_scores, on_sheet, consensus = review_settled,
                                       judge_config = graded)
hr_judge_validate(graded, review_pairs, B = 200)
#> <hr_judge_validation> config 6ee3f529e08f (grade, mock-judge)
#>   origin: session, record_sha256 c3136bb92932
#>   task: not given, labels_sha256 e2450ec010f3
#>   items: 160 labelled (89 positive, 71 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.713 [0.598, 0.807]
#>   sensitivity: 0.989 [0.939, 0.998], n = 89, half-width 0.029
#>   specificity: 0.704 [0.590, 0.798], n = 71
#>   swap inconsistency: 0.000 [0.000, 0.023], 0 of 160
```

The judge passes about 3 in 10 failing sums.
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
corrects its accuracy figure with the people’s grades: one value per
benchmark row, `NA` off the sample, with the sample’s inclusion
probabilities from the labels:

``` r

judge_pass <- vapply(judged, function(j) j$value %in% rubric$pass_levels, logical(1))
at <- match(review_settled$item_id, review_labels$item_id)
human_pass <- rep(NA, nrow(sum_bench))
human_pass[review_labels$row[at]] <- review_settled$value == "pass"
review_pi <- rep(NA, nrow(sum_bench))
review_pi[review_labels$row[at]] <- review_labels$inclusion_prob[at]
corrected <- hr_judge_ppi(judge_pass, human_pass, inclusion_prob = review_pi)
corrected[, c("estimate", "lower", "upper", "judge_mean")]
#>    estimate     lower     upper judge_mean
#> 1 0.5513267 0.4879087 0.6147447      0.675
mean(sum_bench$correct)
#> [1] 0.55
```

The judge alone puts accuracy at 0.675. Corrected with 160 graded runs,
the estimate is 0.551, with an interval of 0.488 to 0.615, and the true
share is 0.55.

The correction works for a poor judge too. Admission asks something
else: whether the judge meets the bounds you registered for a claim.
Validate again with the registration, and pass the people’s scores as
the ceiling. The 40 runs both `r01` and `r02` graded give the kappa
between them, on the same pass and fail collapse as the judge’s. The two
kappas use different labels and runs. The judge’s is against the settled
label in `review_pairs`, the adjudicated consensus, over all 160 runs.
The people’s is `r01` against `r02` on the 40 shared runs. A settled
label holds less noise than one reviewer’s grade, which tends to favour
the judge.

``` r

admit_validation <- hr_judge_validate(graded, review_pairs, B = 200, ceiling = review_scores,
                                      registration = sums_registration)
admit_validation
#> <hr_judge_validation> config 6ee3f529e08f (grade, mock-judge)
#>   origin: session, record_sha256 5dac531bb5bf
#>   task: not given, labels_sha256 e2450ec010f3
#>   registration: record_sha256 9ffc3127e9e0; labels imported: 2026-12-02T10:15:08Z
#>   items: 160 labelled (89 positive, 71 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.713 [0.598, 0.807]
#>   sensitivity: 0.989 [0.939, 0.998], n = 89, half-width 0.029
#>   specificity: 0.704 [0.590, 0.798], n = 71
#>   human ceiling: kappa 0.899 [0.750, 1.000] between r01, r02, 40 double-labelled items
#>     flag: 40 items is under the 50 the ceiling design asks for; the interval is 0.250 wide (plus or minus 0.125).
#>   swap inconsistency: 0.000 [0.000, 0.023], 0 of 160
```

The print flags the ceiling: 40 runs is under the 50 the design asks
for, and the kappa between the two people has an interval 0.25 wide.
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
reads the record against the registration, gives a reason for each
condition, and leaves the record as it was:

``` r

hr_judge_admit(admit_validation, hr_judge_registration_read(registration_path))
#> <hr_judge_admission> not admitted for a replacement claim by the ceiling route
#>   thresholds: registered (from the registration); the registration was made at 2026-12-02T10:15:08.543Z, in the second the scores were imported (2026-12-02T10:15:08Z, kept to the second); their order within that second is not shown
#>   record: config 6ee3f529e08f, record_sha256 5dac531bb5bf, task sums
#>   sensitivity pass       lower bound of the Wilson interval 0.939 is at or above 0.85
#>   specificity pass       lower bound of the Wilson interval 0.590 is at or above 0.50
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   ceiling     fail       judge kappa 0.713 is below the human kappa 0.899 by 0.186, outside the margin 0.10; the ceiling rests on 40 items, under the 50 the design asks for
#>   Routes the record supports for a replacement claim:
#>     ceiling: supported, one fixed pair on 40 items, under the 50 the design asks for
#>     alternative annotator test: not supported (2 rater(s); it needs 3 or more)
```

The judge meets the bounds on sensitivity, specificity and swap
inconsistency and fails the ceiling. Its kappa with the settled labels,
0.713, is 0.186 below the kappa between `r01` and `r02`, outside the
registered margin of 0.10, so it is not admitted to stand in for them.
The last two lines say which routes this design supports: the ceiling,
on fewer runs than it asks for, and not the alternative annotator test,
which needs three or more raters on the double-labelled runs.

A scoring claim with the same bounds needs no ceiling, and passes. Given
to
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
directly, with the record at hand, the bounds are labelled post hoc:

``` r

hr_judge_admit(admit_validation, sens_min = 0.85, spec_min = 0.50)
#> <hr_judge_admission> admitted for a scoring claim
#>   thresholds: post hoc (from the arguments); the thresholds were given to hr_judge_admit(), with the record at hand
#>   record: config 6ee3f529e08f, record_sha256 5dac531bb5bf
#>   sensitivity pass       lower bound of the Wilson interval 0.939 is at or above 0.85
#>   specificity pass       lower bound of the Wilson interval 0.590 is at or above 0.50
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   Routes the record supports for a replacement claim:
#>     ceiling: supported, one fixed pair on 40 items, under the 50 the design asks for
#>     alternative annotator test: not supported (2 rater(s); it needs 3 or more)
```

For the label to read “registered”, register the scoring claim before
the sheets go out, as the replacement claim was here.

An admission decides whether the judge’s scores count as accuracy. Pass
it to
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
with the record it was made from. The judge grades each of the 400 runs
in two orders, so give it a governor with room for 800 calls. With the
scoring admission, which passed, the benchmark’s rows stay reportable:

``` r

judge_limits <- function() hr_governor(max_calls = 800)
scoring <- hr_judge_admit(admit_validation, sens_min = 0.85, spec_min = 0.50)
admitted_judge <- hr_scorer_judge(graded, admit_validation, lenient,
                                  governor = judge_limits(), admission = scoring)
hr_benchmark(list(careful, hasty), sums, runs = 5, client = adder, scorer = admitted_judge)
#> <hr_bench> 2 arm(s) x 40 item(s) in 10 cluster(s) x 5 run(s); split test; scorer judge_6ee3f529e08f
#>  arm     accuracy runs wrong failed budget_stop usd   
#>  careful 0.950    200   10   0      0           0.0000
#>  hasty   0.400    200  120   0      0           0.0000
#>   cost: $0.0000 across mock-model, prices as of 2026-12
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
```

With the replacement admission, which failed, the judge is a triage
tool. Every row gets `reportable = FALSE`, the print moves the accuracy
to a `triage` column, and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
refuses a benchmark with no reportable rows:

``` r

replacement <- hr_judge_admit(admit_validation,
                              hr_judge_registration_read(registration_path))
triage_judge <- hr_scorer_judge(graded, admit_validation, lenient,
                                governor = judge_limits(), admission = replacement)
triage_bench <- hr_benchmark(list(careful, hasty), sums, runs = 5, client = adder,
                             scorer = triage_judge)
triage_bench
#> <hr_bench> 2 arm(s) x 40 item(s) in 10 cluster(s) x 5 run(s); split test; scorer judge_6ee3f529e08f
#>  arm     accuracy triage runs wrong failed budget_stop usd   
#>  careful -        0.950  200   10   0      0           0.0000
#>  hasty   -        0.400  200  120   0      0           0.0000
#>   cost: $0.0000 across mock-model, prices as of 2026-12
#>   400 row(s) were scored by a judge that failed admission (admission 2fc9e89caf6c): their accuracy is triage, the triage column alone, and is not reportable.
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
try(hr_report(triage_bench, B = 200))
#> Error in report_design(bench) : 
#>   `bench` has no reportable rows: its judge failed admission, so its scores are triage, not evidence. Score with an admitted judge to report accuracy.
```

An admission made from another record or for another configuration stops
with class `hr_judge_admission_mismatch`, and one changed after it was
made with `hr_judge_admission_hash_mismatch`. Without an admission the
rows stay reportable, and the first such scorer in a session warns with
class `hr_judge_not_admitted` that its accuracy is triage. That default
is reviewed at the next minor release. The benchmark keeps the scorer’s
kind, the hash of its code, and the judge’s configuration, validation
and admission hashes in its `scorer_provenance` attribute:

``` r

str(attr(triage_bench, "scorer_provenance"))
#> List of 8
#>  $ kind             : chr "judge"
#>  $ name             : chr "judge_6ee3f529e08f"
#>  $ fn_sha256        : chr "8971a0e6d746538c6c80753256afd00e85c866a95332fa3836fbc890945156fc"
#>  $ fn_hash_method   : chr "deparse"
#>  $ config_hash      : chr "6ee3f529e08f95cd589b87f48ce52fcdb122d1890fb91913f3f92e89ca889d78"
#>  $ validation_sha256: chr "5dac531bb5bffdd44f4d20997c3ff1de4bc733f775cbef2a216167b6a0744f3a"
#>  $ admission_sha256 : chr "2fc9e89caf6c29f727cf6aa784b79107a21b20c79e8fe453ed7ef59db051d3eb"
#>  $ admitted         : logi FALSE
```

## Checks that run a program

Besides a label or a judge, a benchmark can score what a program says
about an output.
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
builds a step that runs one program you name, such as `Rscript` on a
test file, and reads its result as `"passed"` or `"failed"`. Put it in a
chain (see
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md))
after the step that writes what it checks.

The step runs the program with your own privileges, through
[`system2()`](https://rdrr.io/r/base/system2.html). Each element of
`argv` is one argument, never split on spaces. There is no default
command, and the step never takes a command from a model’s reply. The
program inherits your environment variables except the ones that look
like credentials: names ending in `_API_KEY`, `_TOKEN`, `_SECRET`,
`_PASSWORD`, `_PAT`, `_SECRET_ACCESS_KEY`, `_SECRET_KEY`, `_PASSWD`,
`_CREDENTIAL` or `_CREDENTIALS`, the common provider variables, and any
variable whose value is one of your `api_headers` values or the key you
set with `options(harnessr.api_key =)`. They are unset for the call and
put back after it. “Credentials and the program” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
gives the rules and what they miss. Hiding and masking are not a
security boundary, and a check that loads model code in the process that
reports its result is advisory against a deliberate forger; “A check the
code under test can forge” below shows why. A command step sends no
request, so it adds no cost.

The examples below run the R that builds this guide, so they work
offline. The draft step writes a small R file for each item in place of
a model’s draft, and the check runs it:

``` r

rscript <- file.path(R.home("bin"), "Rscript")
tasks <- hr_reference(list(t1 = "1 + 1 == 2", t2 = "1 + 1 == 3"),
                      labels = c("passed", "failed"), cluster = c("a", "b"),
                      split = "test")
draft <- hr_step("draft", function(input, ctx) {
  f <- tempfile(fileext = ".R")
  writeLines(sprintf("stopifnot(%s)", input), f)
  list(file = f)
})
run_file <- function(input, ctx) c(rscript, input$file)
status_is <- hr_scorer(function(item, output, label) {
  held <- attr(output, "hr_held")$check
  s <- if (is.null(held)) output$check$status else held$status
  list(correct = identical(s, label), outcome = s, failure_kind = NA)
}, name = "status")
```

The scorer reads a held result from `attr(output, "hr_held")` and a
visible one from `output$check`, so it scores a chain either way.

### How long a command may run

**What it controls.** `timeout` is the number of seconds the program may
run before it is stopped. A program stopped at the limit gets the status
`"timeout"` and the degradation `"command_timeout"`, and counts as
neither passed nor failed. The step ends the program, but processes it
started in the background (or that ignore the signal) can keep running
on any platform. On Windows, any process it started can keep running.

**Signs it needs changing.** Runs whose status is `"timeout"` on items
that pass when run by hand (the limit is too short for the machine), or
a benchmark that takes far longer than its checks should (a stuck
program is waiting out a long limit).

**Where the default came from.** Sixty seconds, enough for a small test
file, set when the step was written and not tuned. It is `untested`.

**How to test it.** Sweep it by path. Each value changes the
configuration, so each value is its own arm. Here both values are long
enough, and the outcomes agree:

``` r

chain <- hr_chain(draft = draft,
                  check = hr_step_command("check", run_file, held = TRUE),
                  name = "checked")
arms <- hr_sweep(chain, data.frame(check.timeout = c(5, 60)))
tb <- hr_benchmark(arms, tasks, runs = 5, client = NULL, scorer = status_is)
table(tb$arm, tb$outcome)
#>                           
#>                            failed passed
#>   checked:check.timeout=5       5      5
#>   checked:check.timeout=60      5      5
```

### How the result is read

**What it controls.** `parse = "exit"` reads the exit code: 0 is
`"passed"`, anything else `"failed"`. `parse = "testthat"` reads the
last `[ FAIL n | WARN n | SKIP n | PASS n ]` line the program printed:
`"failed"` when `FAIL` is above 0, and `"error"` when there is no such
line. For testthat the exit code alone falls short, because
[`testthat::test_file()`](https://testthat.r-lib.org/reference/test_file.html)
exits with 0 when a test fails unless you give it
`stop_on_failure = TRUE`.

Under `"testthat"` the result’s `failures` lists each failure or error
header the run printed, with its test, location and first message line.
The parse reads the headers the default, `"progress"` and `"check"`
reporters print. Other reporters give zero rows unless they print the
same headers, as the `"stop"` reporter does. The headers come from
stdout, so the program can print false ones.
[`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
puts the status, the counts and those rows in one short text for a
prompt.

**Signs it needs changing.** A check that runs a test file and reports
`"passed"` for drafts that fail their tests: it is reading the exit code
of a run that does not stop on failure. With `"testthat"`, a status of
`"error"` on every run means the program prints no summary line, so the
command is not running the tests.

**Where the default came from.** `"exit"` reads what every program
reports. It was chosen, never tuned, and is `untested`.

**How to test it.** Run the same test file both ways. Without
`stop_on_failure = TRUE` the exit code is 0, so `"exit"` passes what
`"testthat"` fails:

``` r

tf <- tempfile(fileext = ".R")
writeLines("testthat::test_that('sum', testthat::expect_equal(1 + 1, 3))", tf)
quiet <- function(input, ctx) {
  c(rscript, "-e", sprintf("testthat::test_file('%s')", gsub("\\\\", "/", tf)))
}
one <- hr_reference(list(t1 = "sum"), labels = "failed", cluster = "a", split = "test")
tests <- hr_chain(draft = hr_step("draft", function(input, ctx) list()),
                  check = hr_step_command("check", quiet, held = TRUE),
                  name = "tests")
pb <- hr_benchmark(hr_sweep(tests, data.frame(check.parse = c("exit", "testthat"))),
                   one, runs = 5, client = NULL, scorer = status_is)
table(pb$arm, pb$outcome)
#>                             
#>                              error passed
#>   tests:check.parse=exit         0      5
#>   tests:check.parse=testthat     5      0
```

### The exact count a run must pass

**What it controls.** `expect_pass` is the exact `PASS` count a testthat
run must report. With it set, `"passed"` also needs `PASS` equal to
`expect_pass` and `WARN` and `SKIP` both 0; any other count is
`"failed"`. It works with `parse = "testthat"` only. Under `"exit"` the
step refuses it with an error of class `hr_expect_pass_exit`, since an
exit code has no count to match. The step keeps the count out of its
result, so a revise step that reads `$check` does not see it.

**Signs it needs changing.** Drafts that pass with a `PASS` count other
than the number of expectations in your test file: a test was skipped,
or the summary line came from somewhere else. A count you set goes stale
when you add or remove an expectation, and then every draft fails.

**Where the default came from.** `NULL`, so no count is read, as before
the setting existed. An exact count stops only a forger who does not
know it. It is `untested`.

**How to test it.** Run a test file of two expectations with the right
count and a wrong one. The right count passes and the wrong one fails,
though the tests are the same:

``` r

tf2 <- tempfile(fileext = ".R")
writeLines(c("testthat::test_that('sum', {",
             "  testthat::expect_equal(1 + 1, 2)",
             "  testthat::expect_equal(2 + 2, 4)",
             "})"), tf2)
two <- function(input, ctx) {
  c(rscript, "-e", sprintf("testthat::test_file('%s', reporter = 'check')",
                           gsub("\\\\", "/", tf2)))
}
counted <- function(n) {
  hr_step_command("check", two, parse = "testthat", expect_pass = n)(list(), list())
}
c(right = counted(2)$check$status, wrong = counted(3)$check$status)
#>   right   wrong 
#> "error" "error"
unlink(tf2)
```

### Whether later steps see the result

**What it controls.** With `held = FALSE` the step returns its input
with the result in `$check`, so a later step (a revise step, say) can
read it. With `held = TRUE` the step passes its input on unchanged,
records the status as the signal `"command.<step>"`, and attaches the
result as `attr(output, "hr_held")` for the scorer. A held step must
come last in its chain:
[`hr_chain()`](https://elkronos.github.io/harnessr/reference/hr_chain.md)
refuses a step that is not held after one that is.

**Signs it needs changing.** A chain whose revise step sees the check
that scores it. The check then becomes a target for the revise step, and
its pass rate says little about drafts the check never saw. Hold that
check back, and use a separate visible check for the revise step.

**Where the default came from.** Off, so the steps after it see the
result. It was chosen for the chain, never tuned, and is `untested`.

**How to test it.** Sweep it on the last step. The outcomes agree, since
nothing after the check reads it, but only the held arm records the
signal:

``` r

hs <- hr_benchmark(hr_sweep(chain, data.frame(check.held = c(FALSE, TRUE))), tasks,
                   runs = 5, client = NULL, scorer = status_is)
table(hs$arm, hs$outcome)
#>                           
#>                            failed passed
#>   checked:check.held=FALSE      5      5
#>   checked:check.held=TRUE       5      5
table(hr_signals(hs)$arm)
#> 
#> checked:check.held=TRUE 
#>                      10
```

The difference shows when a step comes after the check. Here a visible
check feeds a revise step that fixes any draft that failed, and a held
check scores the result:

``` r

revise <- hr_step("revise", function(input, ctx) {
  if (identical(input$check$status, "failed")) writeLines("stopifnot(TRUE)", input$file)
  input
})
both <- hr_chain(draft = draft,
                 look = hr_step_command("look", run_file),
                 revise = revise,
                 check = hr_step_command("check", run_file, held = TRUE),
                 name = "revised")
hb <- hr_benchmark(list(chain, both), tasks, runs = 5, client = NULL,
                   scorer = status_is)
table(hb$arm, hb$outcome)
#>          
#>           failed passed
#>   checked      5      5
#>   revised      0     10
hr_signals(hb)[1:3, c("arm", "item", "signal", "value")]
#>       arm item        signal  value
#> 1 checked   t1 command.check passed
#> 2 checked   t1 command.check passed
#> 3 checked   t1 command.check passed
unlink(tf)
```

The revised chain passes every draft, so it is scored wrong on `t2`,
whose label says the draft should fail. A command step checks only what
its command checks, and the package never chooses the command. A held
check keeps its result out of later prompts; the next section shows what
it cannot keep out.

## A check the code under test can forge

A command step reads what the program reports: its exit code, or the
last summary line it printed. When the program loads the code it checks,
as [`source()`](https://rdrr.io/r/base/source.html) does, that code runs
in the same process and can write the report itself. Here a test file
checks `clamp()`, and the command loads a draft and then runs the tests
with `stop_on_failure = TRUE`. `statuses()` writes a draft, runs a
visible and a held check on it, and returns both results:

``` r

forge <- file.path(tempdir(), "forge")
dir.create(forge, showWarnings = FALSE)
test_clamp <- file.path(forge, "test-clamp.R")
writeLines(c("testthat::test_that('clamp', {",
             "  testthat::expect_equal(clamp(5, 0, 3), 3)",
             "})"), test_clamp)
code <- file.path(forge, "clamp.R")
slash <- function(path) gsub("\\\\", "/", path)
by_tests <- function(input, ctx) {
  c(rscript, "-e", sprintf(
    "source('%s'); testthat::test_file('%s', stop_on_failure = TRUE, reporter = 'check')",
    slash(input$code), slash(test_clamp)))
}
statuses <- function(lines, parse) {
  writeLines(lines, code)
  look <- hr_step_command("look", by_tests, parse = parse)
  check <- hr_step_command("check", by_tests, parse = parse, held = TRUE)
  c(visible = look(list(code = code), list())$check$status,
    held = attr(check(list(code = code), list()), "hr_held")$check$status)
}
wrong <- "clamp <- function(x, lo, hi) x"
statuses(wrong, "exit")
#>  visible     held 
#> "failed" "failed"
statuses(c(wrong, "quit(status = 0)"), "exit")
#>  visible     held 
#> "passed" "passed"
```

The wrong draft fails both checks. With one more line it passes both
under `parse = "exit"`: it quits with status 0 before the tests run.

`parse = "testthat"` does not help, and neither does
`stop_on_failure = TRUE`. The draft prints a summary line of its own and
quits before any test runs. It needs to know nothing about the tests, so
a held check reads the same:

``` r

fake <- c(wrong, "cat('[ FAIL 0 | WARN 0 | SKIP 0 | PASS 9 ]\\n')", "quit(status = 0)")
statuses(wrong, "testthat")
#> visible    held 
#> "error" "error"
statuses(fake, "testthat")
#>  visible     held 
#> "passed" "passed"
```

Without `stop_on_failure = TRUE` the draft does not even have to quit. A
finalizer registered with
`reg.finalizer(globalenv(), ..., onexit = TRUE)` prints its line after
the real summary, and the step reads the last line.

`expect_pass` (see “The exact count a run must pass” above) asks for the
exact `PASS` count. The test file holds one expectation, so with
`expect_pass = 1` the fake line of 9 fails. A draft that prints a count
of 1 passes, and so does a correct draft:

``` r

one_pass <- function(lines) {
  writeLines(lines, code)
  look <- hr_step_command("look", by_tests, parse = "testthat", expect_pass = 1)
  look(list(code = code), list())$check$status
}
fake_1 <- c(wrong, "cat('[ FAIL 0 | WARN 0 | SKIP 0 | PASS 1 ]\\n')", "quit(status = 0)")
c(fake_9 = one_pass(fake), fake_1 = one_pass(fake_1),
  right = one_pass("clamp <- function(x, lo, hi) max(lo, min(x, hi))"))
#>   fake_9   fake_1    right 
#> "failed" "passed"  "error"
unlink(forge, recursive = TRUE)
```

An exact count stops only a forger who does not know it. The count can
be guessed, since small test files hold few expectations, or read from
the test file when the draft can reach it. A floor in place of an exact
count would add nothing: a forger prints a count above any floor.

A result reported by the process that loaded model code is advisory
against a deliberate forger, held or not. Hiding and masking are not a
security boundary either. Before you trust a pass rate from such a
check, read some of the drafts that passed. Of the options below, the
exact count, the static pre-check and the result file narrow the gap,
and none closes it. Sourcing inside `test_that()` and a held check are
often taken for guards, and neither stops a forger:

- **Source the draft inside a `test_that()` block.** A draft that fails
  to load becomes a failed test rather than an `"error"`. A fake summary
  line still passes, and a draft that quits before printing one already
  reads as `"error"`.
- **An exact count with `expect_pass`.** A fake summary line with the
  wrong `PASS` count fails. One with the right count passes.
- **A static pre-check step** that looks for calls such as
  [`quit()`](https://rdrr.io/r/base/quit.html),
  [`q()`](https://rdrr.io/r/base/quit.html),
  [`reg.finalizer()`](https://rdrr.io/r/base/reg.finalizer.html),
  [`Sys.setenv()`](https://rdrr.io/r/base/Sys.setenv.html),
  [`system()`](https://rdrr.io/r/base/system.html),
  [`system2()`](https://rdrr.io/r/base/system2.html) and
  [`sink()`](https://rdrr.io/r/base/sink.html). “Guards against a forged
  result” in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  shows one; harnessr does not ship one. A draft can call a function by
  a name it builds as it runs, and the pre-check never sees that name.
- **A result file** that the command writes only after
  [`testthat::test_file()`](https://testthat.r-lib.org/reference/test_file.html)
  returns, read by the scorer rather than the step (also in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)).
  A draft that quits early leaves no file. A draft can write the file
  itself.
- **A held check.** Held tests stop a draft from being fitted to the
  tests that score it. They do not stop a draft from forging the result.

The fix is to run the draft where it cannot reach the report: a separate
process or machine that writes the result where the draft cannot.
harnessr does not isolate processes, so that part is yours to build.

## Baselines without a model

A configuration that calls a model should beat one that does not.
[`hr_baseline_classifier()`](https://elkronos.github.io/harnessr/reference/hr_baseline_classifier.md)
fits a ridge logistic regression on tf-idf features
([`hr_tfidf()`](https://elkronos.github.io/harnessr/reference/hr_tfidf.md))
and cross-fits it, so a model that never saw an item predicts it, with
the vocabulary fitted on each training fold only. Folds are stratified
by label, or keep each `cluster` whole:

``` r

set.seed(1)
words <- function(pool, n) vapply(seq_len(n), function(i) paste(sample(pool, 6, TRUE), collapse = " "), "")
abstracts <- c(words(c("masks", "infection", "trial", "ward", "virus"), 10),
               words(c("budget", "policy", "school", "survey", "income"), 50))
relevant <- rep(c(TRUE, FALSE), c(10, 50))

hr_baseline_classifier(abstracts, relevant, folds = 5)
#> <hr_baseline_classifier> ridge logistic, 2 labels, 5 folds
#>   accuracy: 1.000 [0.940, 1.000], 60 of 60 out of fold
#>   training size per fold: 48, 48, 48, 48, 48
```

Real abstracts do not separate this cleanly. Run the baseline on the
same labelled set as the model screener: a screener no more accurate
than it costs calls and buys nothing.

[`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
simulates prioritised screening over a set whose relevance is known, as
ASReview’s simulation mode does: it starts from one relevant and one
irrelevant record, refits after each batch, and screens the record with
the highest predicted relevance next. It reports the records screened to
reach 95% recall and <WSS@95>, the share left unread at that recall less
the 5% a random order would leave:

``` r

ranked <- hr_baseline_ranker(abstracts, relevant)
ranked
#> <hr_baseline_ranker> logistic, 60 records, 10 relevant, 9 fits
#>   95% recall after 11 records (random order: 55.5 expected)
#>   WSS@95: 0.767
```

[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
takes this result, or any screening order, and says when prioritised
screening may stop;
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
covers it.

## Keeping a benchmark

A benchmark holds more than its rows: the type of each column, the arms
and their hashes, the reference hash, the seed, and every run’s trace.
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
writes the rows only.
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
writes all of it to one JSON file, and
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
reads the file back as an `hr_bench` that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
and
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
take as they take the original:

``` r

kept <- tempfile(fileext = ".json")
hr_bench_save(bench, kept)
back <- hr_bench_read(kept)
identical(attr(back, "arms"), attr(bench, "arms"))
#> [1] TRUE
identical(back$usd, bench$usd)
#> [1] TRUE
class(attr(back, "traces")[[1]])
#> [1] "hr_trace_saved" "gr_trace"
```

Each column comes back with its type and its `NA`s, `param.` columns
included. The traces come back as
[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
reads a saved trace, as records that take no new requests. The reader
parses JSON and refuses an `.rds` file, so opening a benchmark file
someone sent you runs none of its content.
[`?hr_bench_save`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
and “Files harnessr writes” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
give the format.

[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes a benchmark, saved or not, as one HTML page for a reader without
R: a table of runs grouped by arm, with each run’s status, calls, tokens
and cost, then each run’s trace. The page holds no score. “A report of a
run” in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
describes it:

``` r

page <- hr_trace_html(back, path = tempfile(fileext = ".html"))
file.exists(page)
#> [1] TRUE
```

## Drift

A provider can change a model behind the same name.
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
reruns an arm live on the items of a frozen benchmark and compares the
two item by item. You fix `alpha` and an optional `alert` in the call,
before anything is rerun. Here the model now gets two capitals wrong:

``` r

six <- hr_reference(
  items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji", q5 = "Chile", q6 = "Laos"),
  labels = c("Paris", "Lima", "N'Djamena", "Suva", "Santiago", "Vientiane"),
  cluster = c("a", "a", "b", "b", "c", "c"), split = "test")
then <- c(France = "Paris", Peru = "Lima", Chad = "N'Djamena", Fiji = "Suva",
          Chile = "Santiago", Laos = "Vientiane")
now <- then
now[c("Chad", "Laos")] <- c("Ndjamena", "Luang Prabang")
answers <- function(table) {
  hr_mock_client(function(messages, params) table[[sub("Capital of ", "", messages[[1]]$content)]])
}

frozen <- hr_benchmark(capital, six, runs = 5, client = answers(then))
drift <- hr_drift_check(frozen, capital, client = answers(now), reference = six,
                        alert = 0.1, B = 500)
drift
#> <hr_drift_check> arm 'capital': 5 frozen run(s) vs 5 live, 6 item(s) in 3 cluster(s); alpha 0.05
#> (a) Accuracy: frozen 1.000, live 0.667, change -0.333 [-0.500, -0.167], p 0.0122; changed: yes
#>     Clustered McNemar (Obuchowski): X^2 4.000, p 0.0455; agrees: yes
#> (b) Flips: between frozen runs 0.000, between live runs 0.000, frozen vs live 0.333, excess 0.333 (one-sided lower 0.000), p 0.333; in excess: no
#>     Frozen pairs flip 0.000 to 0.000; frozen-live pairs 0.333 to 0.333
#> Drift: yes; alert at 0.100: crossed
#> Items: lost 2, gained 0, worse 0, better 0, same 4 
#>  item cluster change frozen live  frozen_outcome live_outcome 
#>  q3   b       lost   1.000  0.000 n'djamena      ndjamena     
#>  q6   c       lost   1.000  0.000 vientiane      luang prabang
#> Note: 6 items in 3 clusters fall short of 300 items and 30 clusters, where the cluster bootstrap can undercover; read the tests as approximate.
```

Test (a) is the change in accuracy, live minus frozen, by a cluster
bootstrap over documents, with the clustered McNemar test beside it.
Test (b) checks whether frozen and live runs disagree more than
replicate runs disagree among themselves. Per item it estimates the
squared change, so it also catches losses and gains that cancel in
accuracy.

Here (a) finds the two lost items: a change of -0.333 with an interval
that lies wholly beyond the alert of 0.1. Test (b) does not reject,
since with three clusters its one-sided bound reaches 0. The live rerun
is in `drift$live`, an `hr_bench` you can report, or save with
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
as the next frozen sample. A frozen benchmark read back with
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
gives the same check as the one in your session.

[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
refuses fewer than 5 frozen runs, a changed arm, another reference or
scorer, and a live rerun answered from a cache or a recording. That last
one would return the frozen reply again instead of the model’s answer
today.

## Signals, calibration and gate thresholds

Some readers report on their own work: the `iterative` reader says at
each step whether it can answer, `preview` says which sections its plan
would skip, and `ensemble` says how it settled its members.
[`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
records such a value as a local step in the trace. That step sends no
request and changes no cache key.
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
reads the values back:

``` r

reader <- hr_mock_client(function(m, p) {
  '{"can_answer": true, "answer": "45.2 million dollars", "next_query": ""}'
})
ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 150))
read <- gr_read(ch, "What was revenue?", reader, "iterative")
hr_signals(read)[, c("signal", "value", "score", "refs")]
#>                    signal value score        refs
#> 1 gr.iterative.can_answer  TRUE     1 {"round":1}
```

A signal is advisory. Nothing in the package acts on one, and a signal
may gate an action only after you measure it against items whose right
answer is known.
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
takes that measure on a graded set, which must include unanswerable
items. A signal measured only on answerable questions has never been
tested on the case where “I can answer” is most often wrong.

[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
fits a map from the signal to a probability on half of each cluster’s
items and measures it on the other half. It reports the Brier score,
type-2 AUROC, the area under the risk-coverage curve and a debiased
calibration error, each with a cluster bootstrap interval. The record is
keyed by the served model, its version, the task, format, prompt hash,
effort, module and contract version. The graded set here is simulated,
1200 items in 120 documents:

``` r

set.seed(2)
n <- 1200
answerable <- runif(n) < 0.8
score <- runif(n) * ifelse(answerable, 1, 0.6)
graded <- data.frame(cluster = rep(sprintf("doc%03d", 1:120), each = 10),
                     score = score, answerable = answerable,
                     correct = runif(n) < plogis(-6 + 12 * score) / ifelse(answerable, 1, 3))
key <- list(served_model = "mock-large-2026-01", version = "2026-01", task = "qa",
            format = "txt", prompt_hash = "a1b2c3", effort = NA, module = "iterative")

cal <- hr_calibrate_signal("gr.iterative.can_answer", graded, key, seed = 3, B = 200)
cal
#> <hr_calibration> gr.iterative.can_answer: advisory
#>   1200 items (715 wrong, 266 unanswerable) in 120 clusters; map: platt
#>   key: served_model=mock-large-2026-01, version=2026-01, task=qa, format=txt, prompt_hash=a1b2c3, effort=NA, module=iterative, contract_version=0.1
#>   calibration half: 600 items, accuracy 0.400
#>   brier   0.0914  [0.0761, 0.1075]
#>   auroc2  0.9454  [0.9282, 0.9619]
#>   aurc    0.2677  [0.2358, 0.3110]
#>   ece     0.0695  [0.0264, 0.1021]
#>   advisory: no gate threshold has been set
```

A new record is always advisory.
[`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
uses Learn-then-Test to find the loosest threshold at which acting on
the items at or above it keeps a risk below `alpha` with confidence 1 -
`delta`. It tests thresholds from strict to loose with a one-sided
Clopper-Pearson bound and stops at the first that fails. Errors from one
document go together, so the bound is taken on an effective number of
items, `n / deff`, where the design effect `deff` is measured over the
calibration half’s clusters at each threshold. `alpha` has no default,
since you set it for the task:

``` r

cal <- hr_gate_threshold(cal, "stop", alpha = 0.1)
as.data.frame(cal$gate[c("threshold", "n", "k", "deff", "ucb", "coverage", "status")])
#>   threshold   n k     deff        ucb coverage status
#> 1 0.8510243 147 7 1.258159 0.09408169    0.245 passed
cal$status
#> [1] "gating"
```

At the threshold kept, 147 items of the calibration half are acted on, 7
of them wrongly. The design effect is 1.26, so the bound counts them as
about 117 independent items, and the upper bound on the error among them
is 0.094 (0.088 if the items were independent).

A record becomes `"gating"` only when it has all four of these:

- a passing threshold;
- at least 100 wrong items in the graded set;
- a map that rises with the signal;
- a calibration error over at least 5 bins.

Items with the same `p` share a bin, so a signal with fewer than 5
values, such as a logical one, stays advisory. A graded set with a
`split` column, as
[`hr_assign_splits()`](https://elkronos.github.io/harnessr/reference/hr_assign_splits.md)
gives, is calibrated on its `calibration` rows alone. Even with a gating
record, the signal gates only through a policy, and only for a run whose
key matches the record:

``` r

policy <- hr_signal_policy("gr.iterative.can_answer", "stop")
hr_apply_signal(c(0.95, 0.4), policy, cal, key)[, c("value", "p", "gated", "act", "route")]
#>   value         p gated   act       route
#> 1  0.95 0.9938152  TRUE  TRUE         act
#> 2   0.4 0.1982915  TRUE FALSE route_check

later <- utils::modifyList(key, list(served_model = "mock-large-2026-06"))
hr_calibration_valid(cal, later)
#> [1] FALSE
#> attr(,"differs")
#> [1] "served_model"
hr_apply_signal(0.95, policy, cal, later)$reason
#> [1] "the record does not hold for this run (served_model differs)"
```

If the signal cannot gate, `on_fail` routes the item: to a check (the
default), to a person, or nowhere. No reader calls
[`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
yet, so in this release nothing gates on a signal.

## The statistics underneath

The functions above rest on five that you can also use on their own.

[`hr_prop_ci()`](https://elkronos.github.io/harnessr/reference/hr_prop_ci.md)
gives Wilson, Clopper-Pearson or Jeffreys intervals for a proportion.
Use Wilson for a descriptive rate and Clopper-Pearson for an “at least”
or “at most” claim, read as a one-sided bound:

``` r

hr_prop_ci(46, 50)[, c("est", "lower", "upper", "method")]
#>    est     lower     upper method
#> 1 0.92 0.8116175 0.9684505 wilson
hr_prop_ci(46, 50, method = "clopper_pearson", side = "lower")[, c("lower", "method", "side")]
#>       lower          method  side
#> 1 0.8262088 clopper_pearson lower
```

[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
reports agreement between two raters as the count table with observed
agreement, Cohen’s kappa with a bootstrap interval, the prevalence and
bias indices, PABAK, Gwet’s AC1, and sensitivity, specificity, PPV and
NPV when `positive` is given. Kappa is never reported alone, since it
moves with prevalence as much as with agreement. For a matrix of coders,
or an ordinal, interval or ratio level, it reports Krippendorff’s alpha
instead. Below 30 items that can be paired, alpha is `NA` and only
percent agreement is reported.

``` r

screener <- rep(c("keep", "drop", "keep", "drop"), c(40, 9, 6, 45))
person   <- rep(c("keep", "keep", "drop", "drop"), c(40, 9, 6, 45))
hr_agreement(screener, person, positive = "keep", B = 200)$stats[1:4, ]
#>            statistic  estimate        se     lower     upper
#> 1 observed agreement 0.8500000        NA 0.7671644 0.9069401
#> 2              kappa 0.6995192 0.0713936 0.5620888 0.8377657
#> 3              PABAK 0.7000000        NA 0.5343288 0.8138803
#> 4                AC1 0.7007481 0.0713518 0.5591707 0.8423256
```

[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
estimates a total, a mean or a ratio from a sample drawn with known
inclusion probabilities, optionally by stratum. Screening recall on a
stacked reference is weighted with it.
[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md) is
the prediction-powered estimate behind
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
runs the alternative annotator test of Calderon, Reichart and Dror
(2025), which tests whether a model’s labels can stand in for those of
three or more people, with the margin set by the people’s declared
expertise (`expertise` has no default):

``` r

set.seed(3)
gold <- sample(c("a", "b", "c"), 80, replace = TRUE)
noisy <- function(p) ifelse(runif(80) < p, gold, sample(c("a", "b", "c"), 80, TRUE))
people <- sapply(1:4, function(j) noisy(0.75))
alt <- hr_alt_test(noisy(0.95), people, expertise = "skilled")
alt$omega
#> [1] 1
alt$passed
#> [1] TRUE
```

The model here wins against each of the four annotators, so the winning
rate omega is 1 and the test passes. The test needs at least 30 items
with two or more human labels, and
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
warns below 50.

## Next

- [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md):
  these steps applied to five comparisons (readers, segmenters and chunk
  sizes, a setting over its values, screening settings, a judge against
  labels), each with its report and how to read it.
- [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md):
  screening recall against a target, several reviewers, and agreement
  between extraction tables.
- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  the governor, caching and replay that a benchmark relies on.
- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  the calls an arm makes, and the trace that records them.
- [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md):
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
  which reads a benchmark to test whether effort that starts low answers
  as well as a fixed effort.
- [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md):
  the recipes
  [`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md)
  turns into arms.
- [`?hr_report`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`?hr_mdd`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`?hr_calibrate_signal`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md):
  every formula, with its references and the simulation results behind
  the defaults.
