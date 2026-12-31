# Score benchmark runs with a validated judge

An
[`hr_scorer()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
that grades each run's output against the item's label with a grade-mode
judge. It is built only for a configuration that has a validation record
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
accepts; without one it refuses with an error of class
`hr_judge_unvalidated`, since an unvalidated judge's decisions are not
evidence of accuracy.

## Usage

``` r
hr_scorer_judge(
  judge_config,
  validation,
  client,
  governor = NULL,
  draw_index = 0L,
  judge_model = judge_config$model,
  trust = FALSE,
  admission = NULL
)
```

## Arguments

- judge_config:

  A grade-mode
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md).

- validation:

  Its
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  record.

- client:

  The `gr_client` the judge calls.

- governor:

  Optional
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  for the judge's requests.

- draw_index:

  Draw index passed to every judge request (see
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)).
  With a caching client and a fixed index, identical outputs graded
  against the same label reuse one cached verdict; give another index
  for a fresh judge draw.

- judge_model:

  The model the judge runs on, as the arms' traces would name it: by
  default the configuration's `model`.
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  compares it with the model and served model of each run's requests and
  records the result as `self_judged`. Give the served model id when the
  provider names it differently from the configuration, so the
  comparison can match it. `NA` records no comparison.

- trust:

  `FALSE` (the default) refuses a validation record read from a file;
  `TRUE` accepts one and writes it to the scorer's trace. See "Records
  from files". Ignored for a record made in this session.

- admission:

  `NULL` (the default), or an
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  result for this judge's `validation` record. See "Admission".

## Value

An `hr_scorer` with more elements: `trace`, the judge's `gr_trace`,
`config_hash`, `judge_model`, `kind` (`"judge"`), `validation_sha256`
(the validation record's `record_sha256`), `admission_sha256` (the
admission's `record_sha256`, `NA` without one) and `admitted` (`TRUE` or
`FALSE`, `NA` without an admission).
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
records these in its `scorer_provenance` attribute.

## Details

Each output is graded in the configuration's orders with the label as
the reference (several accepted answers are listed). A run is right when
the judgement is answered with the configuration's positive grade, or
with one of its rubric's `pass_levels` when it was built from an
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md).
A run the judge left unresolved is wrong with outcome
`"judge_unresolved"`, and one it failed on is an `"error"` with outcome
`"judge_failed"`: counting them wrong keeps the arm's accuracy from
rising on the items the judge could not settle. Outputs that report
their own failure, or have no text, are sorted as
[`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
sorts them, with no judge call. With `hr_options(secret_guard = TRUE)`,
a judge request that carries a credential is not sent: its run is
`"judge_failed"` as well, and the scorer warns once (class
`hr_judge_secret_outbound`), naming the variable and never its value.

The judge's requests are recorded in the scorer's own trace (`$trace`),
held to `governor`, and never in the runs' traces, so a benchmark's cost
columns leave judging out. That one trace lasts the whole benchmark, and
the `governor` given to
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
does not reach it. With `governor = NULL` the judge is held to the
session's
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
limits, which are set for one run of a reader: give a governor with
limits for every judge request of the benchmark (runs times orders). A
run whose judge request the governor refused is a `"budget_stop"` with
outcome `"judge_budget_stop"`, and the scorer warns once (class
`hr_judge_budget_stopped`) naming the limit. Report judge-estimated
accuracy corrected against human labels with
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).

## Admission

An admission from
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
decides whether the judge's scores count as accuracy. With one that
passed,
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
keeps the rows reportable. With one that did not pass, the judge is a
triage tool: every row of the benchmark gets `reportable = FALSE`, and
[`print()`](https://rdrr.io/r/base/print.html) shows their accuracy in a
`triage` column.
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
leaves triage rows out of accuracy with a note when reportable rows sit
beside them; since every row of such a benchmark is triage, it stops
there with an error of class `hr_bench_triage`. An admission for either
claim, `"scoring"` or `"replacement"`, counts.

The admission must be for this judge. One made for another configuration
(its `config_hash`) or from another validation record (its
`validation_record_sha256`, compared with the record's `record_sha256`)
stops with an error of class `hr_judge_admission_mismatch`. One changed
after it was made, so that its own `record_sha256` no longer matches,
stops with `hr_judge_admission_hash_mismatch`. The scorer's trace names
the admission in `meta$admission` (`record_sha256` and `admitted`).

With `admission = NULL` the rows stay reportable, as before admission
existed, and the first judge scorer built that way in a session warns
with class `hr_judge_not_admitted`: the judge has no admission, so its
accuracy is triage. Later scorers in the session do not warn again. This
default is provisional: a measurement study now under way will inform
it, and any change will be announced in NEWS. See "Where defaults come
from" in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).

## Records from files

A record read with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
(`origin = "file"`) is refused by default with an error of class
`hr_judge_unverified`, even when
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
accepts it. Its `record_sha256` shows the file was not changed. It does
not show who made the record, that a judge gave those verdicts or that
people made the labels. Two routes take such a record:

- `trust = TRUE` uses the record as it is. The scorer's trace then holds
  `meta$validation`, with `origin` `"file"`, `trusted` `TRUE` and the
  record's `record_sha256` and `labels_sha256`.

- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  runs your judge again on the shared items against the shared human
  labels and returns a record made in your session, which this function
  accepts with no flag.

[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
recomputes the figures from a shared label table and makes no model
calls; it does not stand in for either route.

## Self-judging

A model grading its own output can favour it. `hr_scorer_judge()` never
refuses such a pairing, since a provider may offer only one capable
model, but
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
marks each run graded by a judge on the arm's own model in
`self_judged`, and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
says so in its notes. The match is exact: a model id that differs by a
date or a version suffix is a different model to it.

## See also

[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Scoring with a judge"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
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
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md),
[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md),
[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md),
[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md),
[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)

## Examples

``` r
cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                       mode = "grade")
try(hr_scorer_judge(cfg, NULL, hr_mock_client()))
#> Error in hr_scorer_judge(cfg, NULL, hr_mock_client()) : 
#>   This judge has no valid validation record: no validation record from hr_judge_validate(). Validate the configuration against blind human labels with hr_judge_validate() first.

set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
v <- hr_judge_validate(cfg, data.frame(judge = ifelse(runif(120) < 0.9, human, !human),
                                       human = human), B = 200)
grader <- hr_mock_client(function(messages, params) {
  txt <- messages[[2]]$content
  ok <- grepl("Response to grade:\nParis", txt, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
})
sc <- hr_scorer_judge(cfg, v, grader)
#> Warning: This judge scorer has no admission, so its accuracy is triage: no registered thresholds were checked against its validation record. Its rows stay reportable for now; pass `admission = hr_judge_admit(...)` to hr_scorer_judge() to check them. Shown once per session.
sc$fn("Capital of France?", "Paris", "Paris")$correct
#> [1] TRUE
sc$fn("Capital of France?", "Lyon", "Paris")$correct
#> [1] FALSE

# A record read from a file is refused unless you trust it.
path <- tempfile(fileext = ".json")
hr_judge_validation_save(v, path)
shared <- hr_judge_validation_read(path)
try(hr_scorer_judge(cfg, shared, grader))
#> Error in hr_scorer_judge(cfg, shared, grader) : 
#>   This validation record was read from a file (record_sha256 34f483bcced3). Its SHA-256 shows the file was not changed, not who made it or that a judge gave those verdicts. Run the judge again on the shared items with hr_judge_revalidate(), which gives a record of your own, or pass `trust = TRUE` to use the record as it is; the trace then says so.
trusted <- hr_scorer_judge(cfg, shared, grader, trust = TRUE)
trusted$trace$meta$validation$trusted
#> [1] TRUE
unlink(path)

# Admit the judge for scoring and score with it.
adm <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.70)
admitted <- hr_scorer_judge(cfg, v, grader, admission = adm)
admitted$admitted
#> [1] TRUE
```
