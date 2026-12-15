# Measure where whole-document reading stops paying, per model

`gr_route_calibrate()` runs the reading routes over a reading set with
[`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
groups the documents by length into buckets, and proposes a per-model
cut-off for automatic routing: the longest document at which `"stuff"`
(the whole document in one request) is, in every bucket up to it, within
`tolerance` of the most accurate route that reads in pieces. It proposes
and applies nothing; the result says how to apply the cut-off with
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
  model = NULL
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

  The most one run may spend, in US dollars.

- tolerance:

  How far below the best piecewise route `"stuff"` may score, as a share
  of questions, and still count as good enough.

- model:

  The model to read with, or `NULL` for the client's.

## Value

An object of class `gr_route_calibration`, a list with:

- `table`:

  One row per bucket and route: `bucket`, `route`, `documents`, `runs`
  (scored runs), `accuracy`, `mean_usd` and `max_tokens` (the longest
  document in the bucket).

- `proposal`:

  A list with `model`, `cutoff` (tokens; 0 when whole-document reading
  was not good enough in the shortest bucket), `above` (the most
  accurate route above the cut-off, or `NA` when no bucket lies above
  it), `tolerance` and `apply`, the
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  call that would set it.

- `experiment`:

  The
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  result.

- `set`:

  The set's name and version.

## Details

The runs are paid model requests, so the run is capped: `max_usd` for
the whole calibration and `run_usd` for each run. Each cell of the table
is one route on one length bucket, and a bucket with few questions says
little: a warning of class `gr_route_small_sample` names any cell with
fewer than 10 scored runs. The answers are scored with
[`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
by
[`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md).

## See also

[`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md),
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
(`auto_max_tokens`, `auto_threshold`),
[`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)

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
if (FALSE) {
set <- gr_reading_set_read("reading-v1-e7f5a0eb5247.json")
cal <- gr_route_calibrate(set, "docs", hr_client("anthropic"), dir = "route-cal",
                          max_usd = 5)
cal
}
```
