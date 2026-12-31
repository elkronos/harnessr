# A judge configuration

Everything that decides what a judge answers, held in one object with a
hash: the model, the mode, the rubric, the package's instructions for
that mode, the reply schema, the number of presentation orders, how
their verdicts are combined (`"unanimous"`: every order must agree) and,
for grading, which grade counts as positive.
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
keys its record by this hash, and
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
says a record no longer holds once any part of it differs.

## Usage

``` r
hr_judge_config(
  model,
  rubric,
  mode = c("select", "grade", "pairwise"),
  orders = 2,
  schema = NULL,
  positive = NULL
)

# S3 method for class 'hr_judge_config'
print(x, ...)
```

## Arguments

- model:

  The judge's model, one string.

- rubric:

  The question the judge decides: one string in words, or, for mode
  `"grade"`, an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md).

- mode:

  `"select"` (choose one of several candidates), `"grade"` (grade one
  response against a reference) or `"pairwise"` (A, B or a tie).

- orders:

  The number of presentation orders the judge sees each item in.

- schema:

  `NULL` for the default reply schema, or a JSON schema (a list) with a
  string `verdict` property.

- positive:

  For `"grade"`, the grade that counts as positive (the response is
  right); the first allowed grade by default. Ignored for the other
  modes.

- x:

  An `hr_judge_config`.

- ...:

  Ignored.

## Value

An object of class `hr_judge_config`: a list of `model`, `mode`,
`rubric` (the text the judge reads), `prompt` (the package's
instructions for the mode), `schema`, `orders`, `aggregation`,
`positive`, `grades` and `hash` (SHA-256 of the others). With a rubric
object, `positive` is `NULL` and the list also holds `rubric_sha256` and
`pass_levels`, both in the hash, and `rubric_object`, the
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
itself.

## Details

Orders: with `orders = 2` the candidates are shown in their given order
and then reversed; for `"grade"` the reference comes first and then the
response first. With more than two candidates in `"select"`, `orders`
above 2 shows that many cyclic rotations, since a forward and a reversed
order leave the middle positions where they were. `orders = 1` is
allowed only for `"grade"`, and such a judge has no swap check.

The reply is JSON with a string `verdict` and a `reason`. For `"select"`
the verdict is a candidate's letter, for `"pairwise"` `"A"`, `"B"` or
`"tie"`, and for `"grade"` one of the grades, `"pass"` or `"fail"`
unless `schema` gives others as the `enum` of its `verdict` property. A
`schema` of your own must be an object schema with a string `verdict`
property.

## Rubric objects

`rubric` may be an
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
instead of a string, in mode `"grade"` only; `"select"` and `"pairwise"`
give no grade and refuse one with an error of class `hr_rubric_mode`.
The judge reads the rubric as text the package renders from it in a
fixed layout: the criterion, then the anchors in level order (under
`Grades:`, or `Grades, best first:` on an ordinal scale), then each
example with its input, output, grade and why. Empty example fields are
left out, and so are the anchor and example blocks when the rubric has
none. The rubric from
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Rubrics", reads:

    Does the response give the reference's answer?

    Grades:
    - pass: States the same figure as the reference.
    - fail: States another figure, or none.

    Example 1:
    Input: What was revenue in 2024?
    Output: Revenue came to 45.2 million.
    Grade: pass
    Why: The figure matches.

The rubric's levels are the allowed grades, and the reply schema's
`verdict` enum is those levels. A `schema` of your own is sent instead,
but a verdict outside the levels still makes the judgement `"failed"`,
as any verdict outside the allowed grades does. A grade counts as
positive when it is one of the rubric's `pass_levels`, so leave
`positive` `NULL`.

The hash covers the rendered text, the rubric's `rubric_sha256` and its
pass levels. An edited anchor, or a new version of harnessr that renders
rubrics differently, gives a new hash, and
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
then voids the records made with the old one. A new author or version
label on the rubric leaves the hash as it was. A configuration with a
string rubric has the same hash as before rubric objects existed.

A rubric read from a file with
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
becomes prompt text your judge reads, written by whoever wrote the file.
Print the rubric and read its criterion, anchors and examples before you
use it.

## See also

[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Validating a judge"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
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
cfg <- hr_judge_config("mock-model", "Is the response's answer the reference's?",
                       mode = "grade")
cfg
#> <hr_judge_config be8928d73564> grade, 2 order(s), unanimous
#>   model: mock-model
#>   grades: pass, fail (positive: pass)
#>   rubric: Is the response's answer the reference's?
# Another rubric is another configuration.
other <- hr_judge_config("mock-model", "Is the response fully correct?", mode = "grade")
identical(cfg$hash, other$hash)
#> [1] FALSE

# A rubric object: a five-point scale where a 5 or a 4 passes.
r <- hr_rubric("How well does the summary keep the source's findings?",
               levels = 5:1, scale = "ordinal", pass_levels = c(5, 4),
               anchors = c("5" = "Every finding, nothing added.",
                           "4" = "Every main finding.", "3" = "Most findings.",
                           "2" = "Few findings.", "1" = "None."))
graded <- hr_judge_config("mock-model", r, mode = "grade")
graded
#> <hr_judge_config e717ff85ddf8> grade, 2 order(s), unanimous
#>   model: mock-model
#>   grades: 5, 4, 3, 2, 1 (pass: 5, 4)
#>   rubric: How well does the summary keep the source's ..., rubric_sha256 8f4b9610814b
cat(graded$rubric)
#> How well does the summary keep the source's findings?
#> 
#> Grades, best first:
#> - 5: Every finding, nothing added.
#> - 4: Every main finding.
#> - 3: Most findings.
#> - 2: Few findings.
#> - 1: None.
try(hr_judge_config("mock-model", r, mode = "select"))
#> Error in hr_judge_config("mock-model", r, mode = "select") : 
#>   A rubric object works with mode "grade" only: a select verdict is not a grade. Give mode "grade", or a string rubric.
```
