# Read the outputs of benchmark runs from their traces

Returns the reply text of each run, read from the run's own trace (the
traces an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
keeps), for a review sheet or a reading of the sampled outputs. The text
is the reply to the run's last model request; a judge's requests on the
run's trace and embeddings requests are left out. A run that made no
model request has `output = NA`, and so does a run whose last model
request failed: a failed request got no reply, which is not the same as
an empty one.

## Usage

``` r
hr_bench_outputs(x, rows = NULL)
```

## Arguments

- x:

  An
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result, with its traces.

- rows:

  The rows of `x` to read: `NULL` for every row, row numbers, a logical
  vector with one value per row, or an
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  of `x`.

## Value

A data frame with one row per chosen row of `x` and the columns `row`,
`item`, `arm`, `run`, `ledger_id` and `output`.

## Details

A trace that keeps no content (one marked `content = "none"`, such as a
run read from a store created with that setting by
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
or one whose requests have no reply recorded), a run whose trace is
missing and a benchmark with no traces all stop with an error of class
`hr_trace_no_content` that names the run. The function never falls back
to the benchmark's `outcome` column: that is what the scorer saw, which
can differ from what the model said.

## See also

[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Review sheets"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md),
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md),
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md),
[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
ref <- hr_reference(items = list(q1 = "France", q2 = "Peru"),
                    labels = c("Paris", "Lima"), cluster = c("a", "b"),
                    split = "test")
capitals <- c(France = "Paris", Peru = "Lima")
cl <- hr_mock_client(function(messages, params) {
  capitals[[sub("Capital of ", "", messages[[1]]$content)]]
})
ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
s <- hr_review_sample(bench, 4, unit = "run", seed = 1)
hr_bench_outputs(bench, s)
#>   row item arm run                       ledger_id output
#> 1   1   q1 ask   1 run_20261231210325.045_f4fa2e:1  Paris
#> 2   4   q1 ask   4 run_20261231210325.045_f4fa2e:4  Paris
#> 3   7   q2 ask   2 run_20261231210325.045_f4fa2e:7   Lima
#> 4   9   q2 ask   4 run_20261231210325.045_f4fa2e:9   Lima
```
