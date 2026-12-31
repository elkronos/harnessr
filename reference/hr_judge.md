# Judge candidates with a model, in more than one order

Asks a model to choose between candidates (`"select"`), to compare two
(`"pairwise"`) or to grade one against a reference (`"grade"`), once per
presentation order, and combines the verdicts. The candidates are shown
under the letters A, B, ... only; their names, and so their source, are
not sent. With `orders = 2` the order is swapped on the second request
(see
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md));
when the verdicts, mapped back to the candidates they name, differ
between orders, the result is `"unresolved"` with
`degradation = "judge_inconsistent"`, never a pick.

## Usage

``` r
hr_judge(
  candidates,
  client,
  mode = c("select", "grade", "pairwise"),
  reference = NULL,
  model = NULL,
  orders = 2,
  rubric,
  schema = NULL,
  trace = NULL,
  governor = NULL,
  draw_index = 0L,
  effort = NULL,
  positive = NULL
)

# S3 method for class 'hr_judgement'
print(x, ...)
```

## Arguments

- candidates:

  The candidates, a character vector (or a list of single strings). A
  line of one that starts like a section of the judge's prompt, such as
  `Reference answer:`, is sent with `> ` before it, so an answer cannot
  pass for the reference or another candidate. Names, when every
  candidate has a distinct one, identify them in `value`; otherwise
  their positions do. `"select"` takes 2 to 26, `"pairwise"` exactly 2,
  neither named `"tie"`, and `"grade"` exactly 1.

- client:

  A `gr_client`.

- mode:

  `"select"`, `"grade"` or `"pairwise"`.

- reference:

  Text the judge sees beside the candidates: evidence or a reference
  answer. Required for `"grade"`.

- model:

  The judge's model; the client's model when `NULL`.

- orders:

  Presentation orders. See
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md).

- rubric:

  The judge's question in words, or an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  for mode `"grade"` (see
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)).

- schema:

  `NULL`, or a reply schema with a string `verdict` property. For
  `"grade"` a `verdict` with no `enum` needs `positive`.

- trace:

  Optional `gr_trace` of the run the judge is part of. Its draw index,
  draw scope and governor apply to the judge's requests, which are
  folded into it.

- governor:

  Optional
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  for the judge's requests. With `trace`, the judge is held to this and
  to the trace's governor.

- draw_index:

  Draw index passed to every request (see
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)).
  0, the default, takes the draw index of `trace`, if any.

- effort:

  Reasoning effort for the judge's requests, as in
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md);
  `NULL` (the default) sends none. One given is part of `config_hash`.

- positive:

  For `"grade"`, the grade that counts as positive, as in
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md):
  the first allowed grade by default. It is part of `config_hash` and
  changes no request or verdict. Needed when the `verdict` of `schema`
  has no `enum`.

- x:

  An `hr_judgement`.

- ...:

  Ignored.

## Value

An object of class `hr_judgement`, a list with

- `value`:

  The verdict: the chosen candidate's name (or position) for `"select"`,
  that or `"tie"` for `"pairwise"`, the grade for `"grade"`; `NA` unless
  `outcome` is `"answered"`.

- `outcome`:

  `"answered"`, `"unresolved"` or `"failed"`.

- `verdicts`:

  A data frame with one row per order: `order`, `shown` (the candidates
  in the order shown, or `"reference,response"`), `label`, `ok`,
  `verdict` (as the judge gave it), `value` (mapped back to a
  candidate), `reason` and `error`.

- `degradation`:

  `"judge_inconsistent"` when unresolved, else `NA`.

- `swap_checked`:

  `FALSE` when only one order was asked.

- `judge_cost`:

  A list of `usd` (`NA` when the model has no price), `tokens_in`,
  `tokens_out` and `calls`, over the judge's own requests, then where
  the prices came from: `priced`, `as_of` and `certain` (as in
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
  over the judge's models) and `models`, the models priced.

- `mode`, `model`, `candidates` (the ids), `config_hash`:

  The judged candidates and the configuration used.

- `trace`:

  The judge's own `gr_trace`.

## Details

Every request goes through
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)'s
path, so the governor checks it before it is sent, an
[`hr_cache()`](https://elkronos.github.io/harnessr/reference/hr_cache.md)
keys it with its draw index, and the trace records it, under the label
`judge.<mode>.o<k>` for order k. The requests are recorded in a trace of
the judge's own (`$trace`), and their cost is reported in `$judge_cost`.

With `trace`, the judge is a step of the run that trace records, as a
judge called inside an
[`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
with `trace = ctx$trace` is. It is held to what that run's governor has
left (calls, dollars and tokens), and to `governor` as well when one is
given: each limit is the lower of the two, a model must be allowed by
both, and an unpriced model only when both allow it. Its requests are
sent at the trace's draw index and under its draw scope, as a stage's
are, so each run of a benchmark is judged in its own draw and a cache
does not hand every run the first run's verdict. A `draw_index` above 0
is used instead of the trace's. At the end of the judgement,
`hr_judge()` folds the judge's trace into `trace`: its requests count
against the run's governor and are part of every cost read from that
trace, such as the run's `usd` in
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md).
Each folded request names the judge's configuration hash in its `judge`
field, so
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
leaves it out when it compares the run's models with a scorer's judge
model (`self_judged`). A local note naming the judge's trace, outcome
and cost is added after them; it records no tokens, so cost summaries,
which count requests only, do not count the judge twice.

A failed request, or a reply with no allowed verdict, makes the result
`"failed"`.

## See also

[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Asking a judge"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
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
# A judge that always picks the candidate naming Paris.
fair <- hr_mock_client(function(messages, params) {
  txt <- messages[[2]]$content
  pick <- if (grepl("Candidate A:\nParis", txt, fixed = TRUE)) "A" else "B"
  sprintf('{"verdict": "%s", "reason": "It names the capital."}', pick)
})
j <- hr_judge(c(first = "Paris", second = "Lyon"), fair, mode = "select",
              rubric = "Which candidate names the capital of France?")
j$value
#> [1] "first"
j$verdicts[, c("order", "shown", "verdict", "value")]
#>   order        shown verdict value
#> 1     1 first,second       A first
#> 2     2 second,first       B first

# A judge that always says "A" follows the position, so it is unresolved.
first <- hr_mock_client(function(messages, params) '{"verdict": "A", "reason": "."}')
hr_judge(c("Paris", "Lyon"), first, mode = "select",
         rubric = "Which candidate names the capital of France?")$outcome
#> [1] "unresolved"
```
