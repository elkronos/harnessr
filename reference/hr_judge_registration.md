# Register the thresholds a judge must meet

`hr_judge_registration()` writes down, before anyone labels, what a
judge must show to be admitted for a claim: lower bounds on sensitivity
and specificity, the largest swap-inconsistency rate, and for a claim
that the judge stands in for people, how close its agreement must come
to theirs.
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
reads the thresholds from it. A threshold set after the labels are in
can be fitted to them, so admission labels thresholds given any other
way, or a registration made after the scores were imported, as post hoc.

## Usage

``` r
hr_judge_registration(
  sens_min,
  spec_min,
  swap_max = 0.1,
  kappa_margin = 0.1,
  claim = c("scoring", "replacement"),
  route = c("ceiling", "alt_test"),
  task = NULL,
  alt_epsilon = NULL,
  alt_q = NULL
)

hr_judge_registration_save(x, path)

hr_judge_registration_read(x)

# S3 method for class 'hr_judge_registration'
as_json(x, pretty = TRUE, ...)

# S3 method for class 'hr_judge_registration'
print(x, ...)
```

## Arguments

- sens_min, spec_min:

  The lowest accepted lower bound of the sensitivity and specificity
  intervals, each in \[0, 1\].

- swap_max:

  The highest accepted swap-inconsistency rate, in \[0, 1\].

- kappa_margin:

  For the ceiling route: how far the judge's kappa may fall below the
  human kappa, in \[0, 1\].

- claim:

  `"scoring"` (the default) or `"replacement"`.

- route:

  For a replacement claim, `"ceiling"` (the default) or `"alt_test"`.
  Leave it out for a scoring claim, which has no route.

- task:

  Optional. One string naming the task, kept and printed.

- alt_epsilon, alt_q:

  For the `"alt_test"` route only: the largest `epsilon` (in \[0, 1))
  and `q` (strictly between 0 and 1) the
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  given to
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  may have been run with. `NULL`, the default, leaves the limit to
  admission: the rule of thumb for the test's `expertise`, and a `q` of
  0.05.

- x:

  For `hr_judge_registration_save()`,
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  and [`print()`](https://rdrr.io/r/base/print.html), an
  `hr_judge_registration`. For `hr_judge_registration_read()`, a path to
  a registration file, or its JSON as one string.

- path:

  The file to write.

- pretty:

  For
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  `TRUE` to indent the text; `FALSE` gives the canonical text the file
  holds, without its final newline.

- ...:

  Ignored.

## Value

`hr_judge_registration()` and `hr_judge_registration_read()` return an
object of class `hr_judge_registration`: a list of `sens_min`,
`spec_min`, `swap_max`, `kappa_margin`, `claim`, `route` (`NULL` for a
scoring claim), `task`, `alt_epsilon` and `alt_q` (each when given),
`created_utc` (UTC text), `origin` (`"session"` or `"file"`) and
`record_sha256`. `hr_judge_registration_save()` returns `path`,
invisibly.
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
returns the file's JSON as a `json`-classed string.
[`print()`](https://rdrr.io/r/base/print.html) returns `x` invisibly.

## Details

Two claims:

- `"scoring"`: the judge's verdicts are used as a scorer whose accuracy
  figure is corrected against people's labels (for example with
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)).
  Admission checks sensitivity, specificity and swap inconsistency only.
  No double-labelled items are needed.

- `"replacement"`: the judge is said to stand in for people. Admission
  adds one route, named in `route`. `"ceiling"` needs the judge's kappa
  with people to come within `kappa_margin` of the kappa between one
  fixed pair of people (see "Human ceiling" in
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)).
  `"alt_test"` needs a passing
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
  which takes 3 or more annotators with 30 or more items each. That
  test's verdict depends on its `epsilon` and `q`, which are chosen when
  it is run, so register them here as `alt_epsilon` and `alt_q`:
  admission then takes no test run at a larger one. Left out, the limits
  are the test's rule of thumb for the annotators' expertise and its
  default `q`, 0.05.

The registration records `created_utc`, the time it was made, and
`record_sha256`, the SHA-256 of its file's canonical JSON without
`record_sha256` and `harnessr`.
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
stores that hash in the validation record when you pass the
registration, and
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
compares them.

`hr_judge_registration_save()` writes a `"harnessr-judge-registration"`
file in the envelope
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
describes under "Files harnessr writes", and
`hr_judge_registration_read()` reads one back with `origin = "file"`.
The reader computes `record_sha256` again and refuses a file whose
content no longer matches. A hash shows that the file was not changed.
It does not show when the registration was made: anyone can write an
earlier `created_utc`.

## Errors

A threshold outside \[0, 1\], an unknown claim or route, a `route` given
with a scoring claim, and `alt_epsilon` or `alt_q` out of range or given
without the `"alt_test"` route stop with class `gr_bad_setting`. The
reader refuses a file as
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
does, and a stored `record_sha256` that differs from the one computed
again with `hr_judge_registration_hash_mismatch` (and
`hr_file_corrupt`). Saving a registration changed after it was made
stops with `hr_judge_registration_hash_mismatch`.

## See also

[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Registering the claim"

Other judges:
[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md),
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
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
reg <- hr_judge_registration(sens_min = 0.80, spec_min = 0.80,
                             task = "revenue questions")
reg
#> <hr_judge_registration> scoring claim
#>   origin: session, record_sha256 ea562a6154b7, created 2026-12-31T21:04:12.824Z
#>   task: revenue questions
#>   sensitivity lower bound >= 0.80, specificity lower bound >= 0.80
#>   swap inconsistency <= 0.10

# A replacement claim adds a route.
hr_judge_registration(0.85, 0.85, claim = "replacement", route = "ceiling")
#> <hr_judge_registration> replacement claim, route ceiling
#>   origin: session, record_sha256 be7670384a9e, created 2026-12-31T21:04:12.828Z
#>   sensitivity lower bound >= 0.85, specificity lower bound >= 0.85
#>   swap inconsistency <= 0.10
#>   judge kappa within 0.10 of the human kappa (one fixed pair)

path <- tempfile(fileext = ".json")
hr_judge_registration_save(reg, path)
back <- hr_judge_registration_read(path)
identical(back$record_sha256, reg$record_sha256)
#> [1] TRUE
unlink(path)
```
