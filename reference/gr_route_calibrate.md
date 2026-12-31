# Measure where whole-document reading stops paying, per model

`gr_route_calibrate()` runs the reading routes over a reading set with
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
groups the documents by length into buckets, and proposes a per-model
cut-off for automatic routing: the longest document at which `"stuff"`
(the whole document in one request) is, in every bucket up to it, within
`tolerance` of the most accurate route that reads in pieces. The
function leaves your settings unchanged. The result shows how to apply a
recommendation with
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).

## Usage

``` r
gr_route_calibrate(
  set,
  root,
  client,
  dir,
  routes = c("stuff", "retrieve", "map_reduce"),
  buckets = c(0, 4000, 16000, 64000, Inf),
  seeds = 1L,
  max_usd = 5,
  run_usd = 0.5,
  tolerance = 0.05,
  model = NULL,
  max_calls = NULL,
  tasks_changed = c("error", "warning", "ignore"),
  reserve_run = TRUE,
  apply = FALSE,
  changed = c("error", "warning", "allow")
)
```

## Arguments

- set:

  A
  [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md).

- root:

  The folder the set's documents are under.

- client:

  The client to read with. Its model is the one calibrated unless
  `model` is given.

- dir:

  The folder for the experiment's runs. A calibration stopped part way
  picks up where it stopped when run again with the same `dir`.

- routes:

  The readers to compare. `"stuff"` must be one of them.

- buckets:

  Increasing document lengths, in tokens, that bound the buckets, from 0
  to `Inf`.

- seeds:

  The seeds each route runs each question with.

- max_usd:

  The most the whole calibration may spend, in US dollars.

- run_usd:

  The most one run may spend, in US dollars. With `reserve_run`, a
  `run_usd` above `max_usd` is held to `max_usd`, and the result's
  `caps` give the cap used.

- tolerance:

  How far below the best piecewise route `"stuff"` may score, as a share
  of questions, and still count as good enough.

- model:

  The model to read with, or `NULL` for the client's.

- max_calls:

  The most model requests one run may make, or `NULL` (the default) to
  size it from the set: twice the chunk count of the document with the
  most chunks at the default segmentation
  ([`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)),
  and never under the default of
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md).
  A reader that asks every chunk and merges the replies makes fewer than
  twice as many requests as there are chunks. A route that segments more
  finely can still need more; its runs are then reported as stopped, not
  as wrong. `Inf` switches the cap off, and the printed calibration then
  says so. The cap used is in the result's `caps`.

- tasks_changed:

  What to do when the calibration is run again with the same `dir` and a
  question of the set has other content than the one first run under its
  id, passed to
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md):
  `"error"` (the default) refuses, `"warning"` goes on with a warning of
  class `hr_experiment_task_changed`, `"ignore"` goes on silently. The
  tasks of
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  are told apart by their question, their set and the content of their
  document, not by where `root` is, so a moved document folder needs
  none of this.

- reserve_run:

  `TRUE` (the default) starts a run only while what is spent so far plus
  `run_usd` fits `max_usd`, so the calibration cannot end above
  `max_usd`. A run of unknown cost (an unpriced model) then counts as
  `run_usd`. `FALSE` starts a run while anything is left of `max_usd`,
  as earlier versions did: the calibration can then end above `max_usd`
  by up to one run's cap. With `run_usd = Inf` there is nothing to
  reserve and the rule of `FALSE` applies.

- apply:

  Set the proposal for `model` in this session's
  `hr_options("auto_routes")`. `FALSE` (the default) changes nothing.
  The route above the cut-off is set only when it is `"retrieve"` or
  `"agentic"`; any other reads with `"thorough"`. Each run's trace
  records the option it ran with.

- changed:

  What to do when the calibration is run again with the same `dir` and
  the client, the version of harnessr or a session option differs from
  the last runs there, passed to
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md):
  `"error"` (the default) refuses with class `hr_experiment_changed`,
  `"warning"` goes on with a warning of class
  `hr_experiment_setup_changed`, `"allow"` goes on. New runs then stand
  beside old ones under the same routes. The options a calibration sets
  or proposes (`auto_routes`, `auto_threshold`, `auto_max_tokens`) may
  differ: its runs do not use them.

## Value

An object of class `gr_route_calibration`, a list with:

- `table`:

  One row per bucket and route: `bucket`, `route`, `documents` (the
  distinct documents in the bucket, however many questions each has),
  `runs` (scored runs, without those a cap stopped), `stopped` (runs a
  per-run cap stopped), `unscored` (other requested runs without a
  usable score), `accuracy` (of the scored runs, `NA` with none),
  `mean_usd` (the mean cost in US dollars of the scored runs, the same
  runs as `accuracy`, and `NA` with none or when the cost of any of them
  is unknown, as with a model that has no price: a run a cap stopped is
  not in it, so a run refused before its first request does not lower
  it) and `max_tokens` (the longest document in the bucket).

- `proposal`:

  A list with `model`, `cutoff` (tokens; 0 when whole-document reading
  was not good enough in the shortest bucket, or could not be compared
  there), `above` (the most accurate route above the cut-off among
  routes scored in full there, or `NA` if none qualify. With a cut-off
  of 0 every bucket lies above it), `tolerance`, `stopped_at` (the
  bucket at which stopped runs ended the proposal, or `NA`),
  `incomplete_at` (the bucket at which unscored runs ended it, or `NA`),
  `gap_at` (the bucket with no documents at which the proposal ended
  despite longer documents in the set, or `NA`) and `apply`, the
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  call that would set it, or `NA` if no runs were scored or if unscored
  runs prevented a comparison in the shortest bucket.

- `caps`:

  The caps the runs were held to: `max_usd`, `run_usd` and `max_calls`.

- `experiment`:

  The
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  result.

- `set`:

  The set's name and version.

## Details

The runs are paid model requests, so the run is capped: `max_usd` for
the whole calibration, and `run_usd` and `max_calls` for each run. A run
starts only while what is spent so far plus `run_usd` fits `max_usd`, so
the calibration ends within its budget (see `reserve_run`). Each cell of
the table is one route on one length bucket, and a bucket with few
questions says little: a warning of class `gr_route_small_sample` names
any cell with fewer than 10 scored runs. The answers are scored with
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
by
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md).

The comparison covers the requested routes, questions and seeds. On
resuming, earlier runs outside that selection still count toward
`max_usd` and stay in `experiment`. A run the overall budget left
unstarted, an error, a missing score or duplicate records for one run
count as `unscored`. The warning class is `gr_route_incomplete`. The
proposal stops if it reaches such a bucket and records its name in
`proposal$incomplete_at`. Raise `max_usd` and reuse `dir` to finish runs
that never started. Use a new folder to retry recorded errors.

A run that a cap stopped (`status = "budget"`: refused for its request
count under `max_calls`, or stopped by `run_usd`) gave no answer, so it
is not an answer the route got wrong. Such runs are left out of `runs`
and `accuracy` and counted in the table's `stopped` column. A bucket in
which a cap stopped any run of any route does not compare the routes on
the same questions, so the proposal stops before it: the cut-off is the
last bucket below it that was measured in full, `proposal$stopped_at`
names the bucket, and a warning of class `gr_route_cap_stopped` says
which cap to raise. Runs already written are kept when a calibration is
run again with the same `dir`, stopped runs included, so calibrate again
with a new `dir` after raising a cap.

When the set skips a length range but includes longer documents, the
proposal stops below the gap. `proposal$gap_at` names the empty bucket
and a `gr_route_bucket_gap` warning reports it. If the shortest bucket
is empty, the cut-off field is 0. Add documents of that length or choose
`buckets` the set fills. If no run in any bucket has a usable score, the
result gives no recommendation and `proposal$apply` is `NA`. Empty
buckets past the longest document do not count as gaps.

What is compared are the readers named in `routes`, each at the default
segmentation
([`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)).
Automatic routing switches between recipes, which also set the
segmentation, and above the cut-off it uses its own piecewise recipe,
not necessarily the route `"stuff"` was compared against here
(`proposal$above`). Read the proposal with that in mind, and pass in
`routes` the reader your recipe above the cut-off uses.

## See also

[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
(`auto_max_tokens`, `auto_threshold`),
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
section "Calibrating the automatic choice"

Other reading functions:
[`gr_answer`](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)

## Examples

``` r
root <- tempfile("docs-")
dir.create(root)
writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
set <- gr_reading_set(list(list(
  id = "units", document = "report.txt", question = "How many units?",
  answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.")),
  name = "example", root = root)
client <- hr_mock_client(function(m, p) "Sheffield produced 12,400 units.")
# One document says little, and the calibration warns so.
cal <- suppressWarnings(
  gr_route_calibrate(set, root, client, dir = tempfile("route-"),
                     routes = c("stuff", "retrieve"), max_usd = 1))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 1200 tokens, overlap 0).
#> Reading with 'stuff' (all|1|none) over 1 chunk(s).
#> Using cached ingestion for this document + settings.
#> Segmenting with 'paragraph' (cap 1200 tokens, overlap 0).
#> Reading with 'retrieve' (topk|1|none) over 1 chunk(s).
cal
#> <gr_route_calibration> mock-model on example (5a1f0e0de95e)
#>    bucket    route documents runs stopped unscored accuracy mean_usd max_tokens
#>  [0,4000] retrieve         1    1       0        0        1        0         18
#>  [0,4000]    stuff         1    1       0        0        1        0         18
#> Proposed cut-off: 18 tokens. Nothing is applied; to apply it:
#>   hr_options(auto_threshold = "fixed", auto_max_tokens = 18L)
unlink(root, recursive = TRUE)
```
