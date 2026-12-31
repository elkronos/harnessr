# Measuring and comparing configurations

Every choice in a harness (the model, the prompt, the reasoning effort,
a recipe or a tool set) changes the answers, and one run on one item
cannot tell you by how much. A model asked the same question five times
can answer it five ways. Ten questions about one report share that
report’s quirks, so they are closer to one observation than to ten.

With the functions in this guide you compare two or more versions on
items whose right answer you know. You learn which one is right more
often, by how much, at what cost and how sure you can be. A version is
called an *arm*, and an arm wraps any function of an item and a context,
so you can compare prompts, models, efforts and chains of your own as
well as ways to read a document.

If you have not compared two versions yet, start with
[`vignette("first-harness")`](https://elkronos.github.io/harnessr/articles/first-harness.md).
For a first job of your own, read to the end of [What you may
claim](#claims) and leave the rest for when you need it.

Many examples after the first use the document layer’s recipes, because
the example report and a few questions about it make a short labelled
set.

## Setting up

Every example runs offline.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
stands in for the model, and `embedder = "lexical"` keeps retrieval free
and deterministic. The setup gives two mock model ids prices, so the
benchmarks below have a cost to compare: `mock-small` at 0.20 and 0.80
US dollars per million input and output tokens, and `mock-large` at ten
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

## Compare two prompts with two models

You have two wordings of a prompt and two models, and you want to know
which pair to use. You need about a dozen short texts whose right answer
you know. These are notes from bird walks, and the question is whether
the writer saw the bird or only heard it:

``` r

notes <- c(
  "Wren on the garden wall, tail up.", "Owl calling twice after dark.",
  "Two swifts over the church tower.", "Cuckoo far off across the valley.",
  "Kingfisher went past, a flash of blue.", "Drumming from the old oak.",
  "Heron standing in the ditch.", "Song from inside the hedge, no sight of it.",
  "Robin took a crumb from the bench.", "Geese in the fog, calls only.",
  "Buzzard circling above the road.", "Chiffchaff repeating its name in the wood.")
walks <- hr_reference(setNames(as.list(notes), sprintf("n%02d", 1:12)),
                      labels = rep(c("seen", "heard"), 6),
                      cluster = sprintf("walk%02d", 1:12), split = "test")
```

`cluster` says which items belong together. Each note comes from another
walk, so each is a cluster of its own. `split = "test"` marks the items
as ones a report may use.

[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
calls your function once for each row of a grid and collects the arms it
returns. `name` gives each arm a short name, one per row:

``` r

prompts <- c(short = "Seen or heard?",
             rule = "Answer seen if the writer saw the bird, heard if they only heard it.")
grid <- expand.grid(prompt = names(prompts), model = c("mock-small", "mock-large"),
                    stringsAsFactors = FALSE)
four <- hr_sweep(function(prompt, model) {
  hr_arm("sort", function(item, ctx) {
    ctx$call(paste(ctx$params$text, "One word.\n\nNote:", item),
             model = ctx$params$model)$text
  }, params = list(text = prompts[[prompt]], model = model))
}, grid, name = paste(grid$prompt, sub("mock-", "", grid$model), sep = "_"))
names(four)
#> [1] "short_small" "rule_small"  "short_large" "rule_large"
```

An arm has a name, a function `run` and the settings in `params`, which
the function reads from `ctx$params`. `ctx$call()` sends the request
with the client of the benchmark.

The stand-in below plays both models. It was written to slip more often
under the short prompt and as `mock-small`:

``` r

sorter <- hr_mock_client(function(messages, params) {
  ask <- messages[[1]]$content
  heard <- grepl("call|Cuckoo|Drumming|Song|song|repeating", ask)
  slip <- if (startsWith(ask, "Seen")) 0.35 else 0.1
  if (params$model == "mock-small") slip <- slip + 0.1
  if (runif(1) < slip) heard <- !heard
  if (heard) "heard" else "seen"
})
b4 <- hr_benchmark(four, walks, runs = 5, client = sorter,
                   governor = hr_governor(max_calls = 240, max_cost_usd = 1))
b4
#> <hr_bench> 4 arm(s) x 12 item(s) in 12 cluster(s) x 5 run(s); split test; scorer exact_normalised
#>  arm         accuracy runs wrong failed budget_stop usd   
#>  short_small 0.550    60   27    0      0           0.0005
#>  rule_small  0.783    60   13    0      0           0.0006
#>  short_large 0.683    60   19    0      0           0.0046
#>  rule_large  0.950    60    3    0      0           0.0060
#>   cost: $0.0116 across mock-large, mock-small, prices as of 2026-12
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
```

Four arms, twelve notes and five runs make 240 calls, and the governor
allows exactly those. A right answer is one that equals the label, apart
from case and spaces. The report adds the intervals:

``` r

r4 <- hr_report(b4, B = 200)
r4$accuracy[, c("arm", "estimate", "lower", "upper")]
#>           arm  estimate     lower     upper
#> 1 short_small 0.5500000 0.4155309 0.6775397
#> 2  rule_small 0.7833333 0.7108801 0.8416737
#> 3 short_large 0.6833333 0.5752901 0.7746573
#> 4  rule_large 0.9500000 0.8499891 0.9845468
r4$simultaneous[, c("arm1", "arm2", "estimate", "lower", "upper")]
#>          arm1        arm2   estimate      lower       upper
#> 1 short_small  rule_small -0.2333333 -0.4078200 -0.05884667
#> 2 short_small short_large -0.1333333 -0.3765440  0.10987736
#> 3 short_small  rule_large -0.4000000 -0.6284567 -0.17154333
#> 4  rule_small short_large  0.1000000 -0.0694280  0.26942800
#> 5  rule_small  rule_large -0.1666667 -0.2644860 -0.06884737
#> 6 short_large  rule_large -0.2666667 -0.4335078 -0.09982551
```

`simultaneous` compares each pair of arms, with intervals that allow for
all six pairs at once. An interval that includes 0 has not shown a
difference.

In these runs the longer prompt was right more often than the short one
with each model, and twelve notes do not show whether the short prompt
gains from the larger model.

The stand-in’s scores say nothing about a real model. To learn about
yours, put your own texts and labels in `notes`, your prompts in
`prompts` and your model ids in `grid`, and give
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
a client from
[`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md).
The sections below explain each part and what you may conclude from it.

## Planning the size

The number of items decides what a comparison can show, so work it out
before anyone labels 500 questions. You need one figure from a pilot:
the share of items on which the two arms disagree, `p_disc`. Run both
arms on a few labelled items you keep for tuning, and count:

``` r

more <- c("Magpie on the roof ridge.", "Woodpigeon calling at dawn.",
          "Blackbird pulling a worm.", "Tawny owl, three calls behind the barn.",
          "Jay crossed the path.", "Skylark song above the cloud.",
          "Swan on the pond with four young.", "Corncrake calling in the hay.")
tuning <- hr_reference(setNames(as.list(more), sprintf("d%02d", 1:8)),
                       labels = rep(c("seen", "heard"), 4),
                       cluster = sprintf("walk%02d", 21:28), split = "dev")
pilot <- hr_benchmark(four[c("short_large", "rule_large")], tuning, runs = 5,
                      client = sorter, split = "dev")
one <- pilot[pilot$arm == "short_large", ]
two <- pilot[pilot$arm == "rule_large", ]
same_run <- match(paste(one$item, one$run), paste(two$item, two$run))
p_disc <- mean(one$correct != two$correct[same_run])
p_disc
#> [1] 0.35
```

[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
gives the smallest difference a number of items can detect, and
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
the number of items a difference needs:

``` r

hr_mdd(12, p_disc = p_disc)
#> <hr_mdd> 52.5 points at 80% power, one-sided alpha 0.025
#>   12 items in 12 clusters (m = 1, 1 after cv 0), ICC_D 0: DE 1, n_eff 12
#>   p_disc 0.35
#>   Note: about 4.2 discordant items are expected, fewer than 5, so the normal closed form is not reliable here; check the power by simulation.
hr_n_needed(0.1, p_disc = p_disc)
#> <hr_n_needed> 10.0 points at 80% power, one-sided alpha 0.025
#>   n_eff 277 effective items; DE 1, so 277 items
```

Twelve notes detect only a very large difference, and a difference of 10
points needs hundreds. The figure from a pilot this small is rough, so
plan with a larger `p_disc` too and see how much the answer moves. If no
pair of runs disagrees, `p_disc` is 0 and neither function takes it. For
an experiment over tasks and seeds,
[`hr_experiment_pilot()`](https://elkronos.github.io/harnessr/reference/hr_experiment_pilot.md)
runs a few tasks and gives `p_disc_design`, which is an upper bound in
that case. A pilot is for the size: do not read from it which arm is
better.

### Items that come in clusters

The notes above are one item per cluster, so
[`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
needs no `icc`. With several questions about each document you also give
the number of clusters and `icc`, the correlation of the paired item
difference within a cluster, taken from a pilot too. For 480 questions
over 80 documents:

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
tests with. Normal quantiles would understate the MDD when clusters are
few; the power simulation `dev/sim-power.R` checks the formula, and
[`?hr_mdd`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
gives its figures. When the arms mostly agree, a run may well have no
item on which they differ, and the report then gives a bound that no
formula narrows. Both functions hold their result to that bound
(`zero_floor = TRUE`, the default) and say so in `set_by` and `note`;
`zero_floor = FALSE` gives the closed form alone. The designs here
expect many discordant items and are not affected.

## References and splits

A reference is the labelled set you score every configuration on. Each
item has a payload (what the configuration is given), a label (what
counts as right), a cluster and a split. The cluster is the unit whose
items share errors, usually the document. Eight questions about one
report share that report’s errors, so every interval in this guide
treats the cluster as its unit.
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
the raters’ ids in the file names and the `reviewer` column; “Scores
from label sheets” in
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
shows it.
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
not-found answer that notes the limit, and the scorer records that
answer as a `"budget_stop"`.

A scorer turns an output and a label into `correct`, an `outcome` (what
it compared) and a `failure_kind` saying why a wrong output was wrong:
`"parse_failure"`, `"refusal"`, `"not_in_document"`, `"wrong"`,
`"budget_stop"` or `"error"`. These are a scorer’s kinds. A coding-agent
run has its own list, which says why a run did not pass;
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
gives it.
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
for 5 runs make 3000 calls.
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
records a run stopped by a refused request as a `"budget_stop"` and
counts it wrong. The runs after it still start, so every row exists and
you can see the refusals:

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
before anything was sent. If a limit stops a run,
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
warns with class `hr_budget_stopped` and gives the number stopped, the
limit that stopped them, how many of them count against an arm and the
first run stopped. If the limits came from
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

Five runs answered from one stored reply agree by construction, so their
spread is zero whatever the model does.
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
needs three things: rows on a split it may report, such as `test`; more
than one cluster; and at least 5 runs of each item, or it gives no
intervals. It refuses a benchmark that has only `dev` rows, so print the
benchmark itself to read those.

[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
turns the reportable rows into accuracy per arm with intervals that keep
clusters together, paired differences, stability, reliability, cost and
failures. `B` sets the number of cluster bootstrap resamples, 2000 by
default. The chunk below uses fewer, so the guide builds quickly.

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
#> Variance on the probability scale: within-item runs 0.094, between items 0.003, within share 0.972.
#> Note: pass^k of large (k = 1, 3, 5) is 0, 1 or the same in every cluster, where the bootstrap interval has no width; its interval is Korn and Graubard's, one-sided from 0 or 1 at those bounds. 
#> Note: More than 5% of the cost of small, large rests on estimated token counts; read its cost as approximate. 
#> Note: Run-to-run variance is 97% of the total, above 10%: use runs = 10. 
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
that bound, and a note says so. Here `large` gets such an interval,
\[0.561, 1.000\], with four clusters behind it. No interval treats items
or runs as independent trials. `method = "exact"` (Clopper-Pearson on
the effective number of items) and `method = "bayes"` (a beta-binomial
model with a cluster random effect) are there on request.

The package’s coverage simulation, `dev/sim-coverage.R`, chose these
intervals and the thresholds between them;
[`?hr_report`](https://elkronos.github.io/harnessr/reference/hr_report.md)
gives its figures. The workflow `validation.yaml` reruns that
simulation, and the one behind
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

Cost comes in US dollars and tokens per item and per correct item, since
a cheap arm that is often wrong can cost more per right answer than a
dearer arm that is seldom wrong. The report flags an arm when more than
5% of its spend rests on estimated token counts. The mock reports no
token counts, so both arms are flagged here. The frontier is the set of
arms no other arm beats on both dollars per item and accuracy, with each
arm’s share of resamples on it.

The report counts failures by kind, and each one counts as wrong. Beside
them, the report gives accuracy recomputed without parse failures and
refusals. The variance line splits the spread into within-item (run to
run) and between-item parts. If runs account for more than 10% of it, as
here at 97%, the report says to use 10 runs.

With fewer than 5 runs the report is descriptive only: point estimates
and no intervals. The report refuses an item scored on some runs and not
others. The returned list holds every part (`rpt$accuracy`,
`rpt$contrasts`, `rpt$pass_k`, `rpt$cost`, `rpt$frontier`,
`rpt$failures`, `rpt$variance`, `rpt$notes`), and
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
writes it out.

## What you may claim

There are two claims to aim for. Decide which one you want before the
run.

**“The new version is better.”** Name the pair before you run. Then read
the interval of that pair in `rpt$contrasts`: `estimate` is `arm1` minus
`arm2`, so the claim holds for `arm1` when `lower` is above 0, and for
`arm2` when `upper` is below 0. If you did not name one pair, read
`rpt$simultaneous`, which allows for all of them. This is a reading of
an interval and not a registered test: nothing in the report shows that
you chose the pair beforehand.

``` r

rpt$contrasts[, c("arm1", "arm2", "estimate", "lower", "upper")]
#>    arm1  arm2 estimate      lower      upper
#> 1 small large    -0.25 -0.3418693 -0.1581307
```

**“The new version is no worse, and cheaper.”** This is a
non-inferiority test. It asks whether the new arm is worse than the one
in use by more than a margin you accept, and you register it with
[`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
before the run. By default the new arm must also cost less. When it may
cost more, say so:

``` r

hr_contrast("large", "small", margin = 0.05, cost_test = FALSE)
#> <hr_contrast> large vs small, margin 5.0 points, confirmatory
```

### Keep the tuning items in a reference of their own

Registering works only on a reference that no benchmark has begun to
score, and a benchmark on its `dev` split counts as scoring it. So build
the dev items and the test items as two references:

``` r

labelled <- data.frame(id = sprintf("n%02d", 1:20), note = c(notes, more),
                       label = rep(c("seen", "heard"), 10),
                       split = rep(c("test", "dev"), c(12, 8)))
part <- function(rows) {
  hr_reference(setNames(as.list(rows$note), rows$id), labels = rows$label,
               cluster = rows$id, split = rows$split)
}
may_register <- function(reference) {
  tryCatch({
    hr_register_contrasts(reference, hr_contrast("rule_large", "short_large", margin = 0.1,
                                                 confirmatory = FALSE),
                          hr_mdd(12, p_disc = p_disc))
    "registered"
  }, hr_registration_after_scoring = function(e) "refused: already scored")
}

# One reference for both, tuned on its dev items.
mixed <- part(labelled)
invisible(hr_benchmark(four["rule_large"], mixed, runs = 5, client = sorter, split = "dev"))
may_register(mixed)
#> [1] "refused: already scored"

# Two references: tune on the first, register on the second.
for_tuning <- part(labelled[labelled$split == "dev", ])
for_test <- part(labelled[labelled$split == "test", ])
invisible(hr_benchmark(four["rule_large"], for_tuning, runs = 5, client = sorter,
                       split = "dev"))
may_register(for_test)
#> [1] "registered"
```

The twelve test notes here were scored at the top of this guide, under
another reference. They are used again only to show the code, and the
check cannot see it. For a claim of your own, register before anything
has scored the items.

### A registered test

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
items can show. It takes the MDD with `zero_floor = TRUE`, whatever the
design was computed with. `confirmatory = FALSE` registers it as
exploratory instead. It also refuses a reference a benchmark has already
begun to score, with class `hr_registration_after_scoring`.

``` r

n <- 300
ids <- sprintf("q%03d", 1:n)
docs <- rep(sprintf("doc%02d", 1:50), each = 6)
plan <- hr_reference(ids, labels = rep("yes", n), cluster = docs, split = "test")

design <- hr_mdd(n, n_clusters = 50, icc = 0.1, p_disc = 0.15)
reg <- hr_register_contrasts(plan, hr_contrast("small", "large", margin = 0.10), design)
reg
#> <hr_contrast_registration> 1 contrast(s), 1 confirmatory; registered 2026-12-31T21:09:56.049Z
#>  contrast       label        margin mdd cost_test
#>  small vs large confirmatory 10.0   7.8 yes      
#>   Margins and MDD in points; reference d453122a93af; hash c1b1d9280445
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
cross-check that does not enter the verdict. When the reference is right
on nearly every item and the new arm only loses items, the t bound
passes a truly worse arm about 4% to 6% of the time instead of 2.5%, so
treat a pass that Tango’s interval does not support as weak (see
[`?hr_contrast`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)).

A report with a registration, or with `confirmatory = TRUE`, is
evidence.
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
then refuses any row from the dev, exploratory or calibration split with
class `hr_dev_not_evidence`. It refuses a registration edited after it
was made too, with class `hr_registration_changed`.

If a spending limit stopped a run of a registered arm, the registered
test is not run and its verdict is `NA`. Stopped runs count as wrong
elsewhere in the report, but here they could turn a failed test into a
pass. Give the governor room for every run, or see `budget_stops` in
[`?hr_report`](https://elkronos.github.io/harnessr/reference/hr_report.md).

## Errors the arms share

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
and have not been compared. `strata = NULL` reads each pair’s difficulty
from the other arms’ runs (with only two arms there are none, so one
stratum is used and the result’s `note` says so), and `seed` only makes
the hand-check sample repeatable. All five are `untested`. These
defaults are provisional; see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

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
(`n_strata = 3`, the default), the function cuts the items, for each
pair, by the share of the *other* arms’ runs that got them wrong. The
pair’s own runs are left out: counting them would put the items both
arms miss in a stratum of their own, where phi is undefined, and the
pooled phi could then never be positive.

``` r

ec3 <- hr_error_correlation(eb)
ec3$stratified_by
#> [1] "other_arms"
is.null(ec3$strata)
#> [1] TRUE
table(ec3$pair_strata[, 1])
#> 
#> 1 2 
#> 7 5
ec3$phi[, c("arm_a", "arm_b", "stratum", "items", "both_wrong", "phi")]
#>             arm_a           arm_b stratum items both_wrong         phi
#> 1 every-4:every=4 every-5:every=5       1     7          0 -0.40000000
#> 2 every-4:every=4 every-5:every=5       2     5          3  0.61237244
#> 3 every-4:every=4 every-6:every=6       1     7          1  0.09128709
#> 4 every-4:every=4 every-6:every=6       2     5          3  1.00000000
#> 5 every-5:every=5 every-6:every=6       1     6          0 -0.31622777
#> 6 every-5:every=5 every-6:every=6       2     6          3  0.70710678
ec3$pairs[, c("arm_a", "arm_b", "phi_pooled", "items_pooled")]
#>             arm_a           arm_b phi_pooled items_pooled
#> 1 every-4:every=4 every-5:every=5 0.02182185           12
#> 2 every-4:every=4 every-6:every=6 0.46991747           12
#> 3 every-5:every=5 every-6:every=6 0.19543951           12
cat(strwrap(ec3$note), sep = "\n")
#> Each pair is stratified by the share of the other arms' scored runs on
#> an item that were wrong. That difficulty is noisy when the other arms
#> or runs are few, which leaves phi_pooled biased upward, toward the
#> unstratified phi; give `strata` to adjust by a difficulty from outside
#> the runs.
```

Each pair has its own strata, in `ec3$pair_strata` (one column per
pair), so `ec3$strata` is `NULL`. With three arms a pair’s difficulty
comes from the one remaining arm, which is either right or wrong on an
item in all of its runs: two difficulties, so two strata, not three. For
the first pair, every-4 and every-5, the other arm is every-6: stratum
“2” holds the five items it gets wrong (q01 to q03, q06 and q12) and
stratum “1” the other seven. The three items every arm misses now share
a stratum with items only one arm misses, so phi is defined there. Every
pair’s pooled phi stays above zero and below the unstratified value:
about 0.02, 0.47 and 0.20 against 0.17, 0.51 and 0.31. `items_pooled` is
12 for each pair: no stratum was dropped.

Read the adjusted figure with care. A difficulty taken from one other
arm is a rough measure, so part of what the arms share through
difficulty alone stays in the pooled phi, which is biased upward, toward
the unstratified value. The bias shrinks as arms and runs are added.
Strata from outside the runs (`strata`, as
[`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
holds them) adjust without it.

## Keeping a benchmark

[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
writes a benchmark to one JSON file with its arms, its reference hash,
its seed and every run’s trace, and
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
reads it back as an `hr_bench` that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
[`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
and
[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
take as they take the original. “Keeping a benchmark” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
shows both, with the HTML page
[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
writes for a benchmark, and “A run store” there keeps many benchmarks in
one directory.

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
than the baseline spends calls for no gain in accuracy.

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
[`vignette("review-check")`](https://elkronos.github.io/harnessr/articles/review-check.md)
covers it.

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
                        alert = 0.1)
drift
#> <hr_drift_check> arm 'capital': 5 frozen run(s) vs 5 live, 6 item(s) in 3 cluster(s); alpha 0.05
#> (a) Accuracy: frozen 1.000, live 0.667, change -0.333 [-1.000, 0.384], p 0.184; changed: no
#>     Clustered McNemar: X^2 4.000, p 0.184; agrees: yes
#> (b) Flips: between frozen runs 0.000, between live runs 0.000, frozen vs live 0.333, excess 0.333 (one-sided lower -0.153), p 0.0918; in excess: no
#>     Frozen pairs flip 0.000 to 0.000; frozen-live pairs 0.333 to 0.333
#> Drift: no; alert at 0.100: not crossed, but cannot be ruled out
#> Items: lost 2, gained 0, worse 0, better 0, same 4 
#>  item cluster change frozen live  frozen_outcome live_outcome 
#>  q3   b       lost   1.000  0.000 n'djamena      ndjamena     
#>  q6   c       lost   1.000  0.000 vientiane      luang prabang
```

Test (a) is the change in accuracy, live minus frozen, with the
cluster-robust t interval on C - 1 degrees of freedom that
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
gives a paired difference, and the clustered McNemar test beside it.
Test (b) checks whether frozen and live runs disagree more than
replicate runs disagree among themselves. Per item it estimates the
squared change, so it also catches losses and gains that cancel in
accuracy.

Here the change is -0.333 and the item table names the two lost items,
but six items in three documents cannot show drift: on 2 degrees of
freedom the interval of (a) runs from -1 to 0.384, so it includes 0. It
also reaches beyond the alert of 0.1, so the check prints “not crossed,
but cannot be ruled out”: the frozen sample is too small to vouch for
the arm either way. Test (b) does not reject either, since with three
clusters its one-sided bound reaches 0. A real frozen sample needs many
more documents; size it with
[`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md).
`method = "bca"` gives the cluster bootstrap of earlier versions, which
rejects too often with few clusters. The live rerun is in `drift$live`,
an `hr_bench` you can report, or save with
[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
as the next frozen sample. A frozen benchmark read back with
[`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
gives the same check as the one in your session.

[`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
refuses fewer than 5 frozen runs, a changed arm, another reference or
scorer, and a live rerun answered from a cache or a recording. That last
one would return the frozen reply again instead of the model’s answer
today.

## Experiments over tasks and seeds

A benchmark runs arms on items inside one R session.
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
runs arms on tasks, once per seed, through a runner function you give,
such as a coding-agent run. It writes each finished run to a folder, so
an interrupted experiment resumes where it stopped. It refuses to resume
with a changed arm, task, model or harnessr version, so runs made under
two setups are not mixed.

[`hr_experiment_preview()`](https://elkronos.github.io/harnessr/reference/hr_experiment_preview.md)
says before you spend anything how many runs a study is and the most it
can cost.
[`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
compares each arm with a reference through
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md).
It can also compare the arms at equal spend, and it says whether the
setting an arm changed ever acted.

An experiment’s runs also feed the path a proposed change takes:
[`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md),
[`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md),
[`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
and
[`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md).
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
covers all of these, and
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
the coding-agent runs.

## Checks that run a program

This section and the next are only for arms whose output a program can
check, such as code with tests. Skip both if yours write text.

Besides a label or a judge, a benchmark can score what a program says
about an output.
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
builds a step that runs one program you name, such as `Rscript` on a
test file, and reads its result as `"passed"` or `"failed"`. Put it in a
chain (see
[`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md))
after the step that writes what it checks. The built-in `"tests"`
verifier runs the same step under `parse = "testthat"` and returns a
verdict through
[`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md),
where a run that reports no expectations is an `"error"`, never a pass.
[`?hr_verify`](https://elkronos.github.io/harnessr/reference/hr_verify.md)
covers the verifiers, and “Registering any kind with hr_register()” in
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md)
registers your own.

The settings of a command step in the sections below are `untested`.
These defaults are provisional; see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

The step runs the program with your own privileges, through
[`system2()`](https://rdrr.io/r/base/system2.html). It sends no request,
so it adds no cost.

- **The command.** Each element of `argv` is one argument, never split
  on spaces. There is no default command, and the step never takes a
  command from a model’s reply.
- **The environment.** The program inherits your environment variables
  except the ones that look like credentials. Those are unset for the
  call and put back after it:
  - names ending in `_API_KEY`, `_TOKEN`, `_SECRET`, `_PASSWORD`,
    `_PAT`, `_SECRET_ACCESS_KEY`, `_SECRET_KEY`, `_PASSWD`,
    `_CREDENTIAL` or `_CREDENTIALS`;
  - the common provider variables;
  - any variable whose value is one of your `api_headers` values or the
    key you set with `options(harnessr.api_key =)`.

  “Credentials and the program” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  gives the rules and what they miss.
- **What it does not protect.** Hiding and masking are not a security
  boundary. A check that loads model code in the process that reports
  its result is advisory against a deliberate forger; “A check the code
  under test can forge” below shows why.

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

### The time a command may run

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

### Reading the program’s result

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
#>                              failed passed
#>   tests:check.parse=exit          0      5
#>   tests:check.parse=testthat      5      0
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
#>    right    wrong 
#> "passed" "failed"
unlink(tf2)
```

### Holding the result back from later steps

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
last summary line it printed. If the program loads the code it checks,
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
#>  visible     held 
#> "failed" "failed"
statuses(fake, "testthat")
#>  visible     held 
#> "passed" "passed"
```

Without `stop_on_failure = TRUE` the draft need not quit. A finalizer
registered with `reg.finalizer(globalenv(), ..., onexit = TRUE)` prints
its line after the real summary, and the step reads the last line.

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
#> "failed" "passed" "passed"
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
and none closes it. Sourcing inside `test_that()` and a held check look
like guards, but neither stops a forger:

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
process or machine that writes the result where the draft cannot. A
command step does not isolate the program it runs, so that part is yours
to build. The sandboxes in
[`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
are for coding-agent runs. The container sandbox keeps a run away from
your machine, and none of them separates a test from the code it loads.

## Signals, calibration and gate thresholds

No reader calls
[`hr_apply_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal_policy.md)
yet, so in this release nothing gates on a signal. This section is for
you if you want to act on one in a harness of your own.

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

Before a signal decides anything, measure it against items whose right
answer is known.
[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
takes that measure on a graded set, which must include unanswerable
items. A signal measured only on answerable questions has never been
tested on the case where “I can answer” is most often wrong.

[`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
fits a map from the signal to a probability on half of each cluster’s
items and measures it on the other half. It reports four figures, each
with a cluster bootstrap interval:

- **Brier score**: the squared error of the probabilities. Lower is
  better.
- **Type-2 AUROC**: how well the signal separates right answers from
  wrong ones. 0.5 is chance and 1 is perfect.
- **Area under the risk-coverage curve**: the error left as you answer
  more items. Lower is better.
- **Debiased calibration error**: how far the probabilities are from the
  observed shares. Lower is better.

The record is keyed by the served model, its version, the task, format,
prompt hash, effort, module and contract version. The graded set here is
simulated, 1200 items in 120 documents:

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

A new record is always advisory. To let the signal decide something,
look for a threshold with
[`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md).
You say in `alpha` what share of the items it acts on may be wrong:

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

Four arguments decide how strict the search is:

- **`alpha`** is the risk you accept. It has no default, since you set
  it for the task, before you look at the data.
- **`delta`** (0.05) is the chance you accept that the threshold is
  wrong: the risk stays below `alpha` with confidence 1 - `delta`.
- **`zero_errors`** says what counts as evidence at a threshold with no
  error at all. By default it is `"clusters"`: here the documents count,
  not the items, and it takes at least 29 of them. `"items"` counts the
  items, and the record’s `notes` say when a passing threshold rests on
  that.
- **`cluster_floor`** (`TRUE`) asks for as many clusters at a threshold
  that does have errors. `FALSE` turns that off, so that you can measure
  what it costs.

[“The bound behind a gate threshold”](#gate-bound) in the appendix says
how the bound is computed.

A record becomes `"gating"` only when it has all four of these:

- a passing threshold, whose items are not all in one cluster (the bound
  would then take them as independent with nothing to check it against);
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
default), to a person, or nowhere.

## Next

- [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md):
  a model judge, its rubric and its validation against people, human
  scores, review samples and sheets, and admitting a judge.
- [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md):
  the benchmark file, the HTML page of a benchmark, and a run store that
  keeps many benchmarks.
- [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md):
  experiments over tasks and seeds, findings, proposals and the gate
  that decides them.
- [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md):
  these steps applied to five comparisons (readers, segmenters and chunk
  sizes, a setting over its values, screening settings, a judge against
  labels), each with its report and how to read it.
- [`vignette("review-check")`](https://elkronos.github.io/harnessr/articles/review-check.md):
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
  turns into arms, and a check of the facts a reader keeps.
- [`?hr_report`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`?hr_mdd`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`?hr_calibrate_signal`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md):
  every formula, with its references and the simulation results behind
  the defaults.

## Appendix: the statistics underneath

The functions above rest on five that you can also use on their own. The
bound of
[`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
comes last.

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
stacked reference is weighted with it. When the sampled units show no
variation at all, such as exclusions with no miss among them, it gives
no interval and says so in `note`.
[`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md) is
the prediction-powered estimate behind
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
runs the alternative annotator test
([`?hr_alt_test`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
gives its source), which tests whether a model’s labels can stand in for
those of three or more people, with the margin set by the people’s
declared expertise (`expertise` has no default):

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

### The bound behind a gate threshold

[`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
uses Learn-then-Test. It tests the thresholds from strict to loose, each
with a one-sided Clopper-Pearson bound on its risk, stops at the first
that fails, and keeps the loosest that passed.

Errors from one document go together. The bound is therefore taken on an
effective number of items, `n / deff`. The design effect `deff` is
measured over the calibration half’s clusters at each threshold.

A threshold with no error among its items has no spread to measure.
Under `zero_errors = "clusters"` the bound then counts clusters, and it
can pass only with at least
`n_min = ceiling(log(delta) / log(1 - alpha))` of them. That is 29 at
`alpha = 0.1` and `delta = 0.05`. The sequence starts at the strictest
threshold that acts on that many items from that many clusters, when one
exists. With `cluster_floor = TRUE`, a threshold with errors is also
held to the bound its clusters get with none.
[`?hr_gate_threshold`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
gives the formulas and the simulations behind these defaults.

To grade answers that no rule can check, go on to
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md).
To decide on a change to a setting, go on to
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md).
