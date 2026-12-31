# A grading rubric: what a judge grades, and on which scale

`hr_rubric()` builds a rubric for a judge that grades one response
against a reference answer: one criterion, the grades it allows, which
of them count as a pass, a description of each grade and worked
examples. `rubric_sha256` is the SHA-256 of the rubric's canonical JSON,
so two people holding rubrics with the same `rubric_sha256` hold the
same rubric, whatever language wrote the file.
[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
writes it as a file and
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
reads one back.

## Usage

``` r
hr_rubric(
  criterion,
  levels = c("pass", "fail"),
  anchors = NULL,
  scale = c("nominal", "ordinal"),
  pass_levels = levels[1],
  examples = NULL,
  id = NULL,
  version = NULL,
  author = NULL,
  notes = NULL,
  ...
)

# S3 method for class 'hr_rubric'
print(x, ...)

# S3 method for class 'hr_rubric'
as_json(x, pretty = TRUE, ...)
```

## Arguments

- criterion:

  The criterion the judge applies, one non-blank string.

- levels:

  The grades a judge may give, two or more distinct non-blank strings.
  Whole numbers are allowed and stored as strings, so `5:1` gives `"5"`
  to `"1"`. For an ordinal scale, list the best grade first.

- anchors:

  `NULL`, or a description for each level: a named character vector or a
  named list of strings, one per level. A level without one is refused.
  An anchor for a name that is not a level is dropped with a warning of
  class `hr_rubric_anchor_dropped`.

- scale:

  `"nominal"` (the grades have no order) or `"ordinal"` (they are
  ranked, best first).

- pass_levels:

  The grades that count as a pass, a subset of `levels` with at least
  one grade left out; the first level by default. On an ordinal scale
  they must be the best grades: with `levels = 5:1`,
  `pass_levels = c(5, 4)` makes a 4 a pass.

- examples:

  `NULL`, or a data frame of worked examples with columns `grade` (a
  level) and any of `input`, `output` and `why`. A missing column or
  `NA` is `""`. Any other column is refused.

- id, version, author, notes:

  `NULL`, or one string each describing the rubric: a short name, a
  version label (a whole number is stored as a string), who wrote it and
  anything else. None of them is in `rubric_sha256`.

- ...:

  `hr_rubric()` refuses any other argument with class `hr_bad_rubric`;
  `criteria` is reserved for rubrics with more than one criterion, which
  this version does not support.
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  ignore other arguments.

- x:

  An `hr_rubric`.

- pretty:

  For
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  `TRUE` to indent the text; `FALSE` gives the canonical text the file
  holds, without its final newline.

## Value

`hr_rubric()` returns an object of class `hr_rubric`: a list of
`criterion`, `reference`, `scale`, `levels`, `pass_levels`, `anchors` (a
named character vector in level order, empty when none), `examples` (a
data frame with columns `input`, `output`, `grade` and `why`, with no
rows when none), `id`, `version`, `author`, `notes`, `created_utc` (when
it was made, UTC), `rubric_sha256`, `validations` (judge validation
records carried for sharing, a list, empty here; see
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md))
and `extra` (fields of your own from a file, or `NULL`).
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
returns the file's JSON as a `json`-classed string.
[`print()`](https://rdrr.io/r/base/print.html) returns `x` invisibly.

## Details

`rubric_sha256` covers the criterion, `reference` (always `"required"`),
the scale, the levels, the pass levels, the anchors and the examples. It
does not cover `id`, `version`, `author`, `notes` or the creation time:
a new author or version label leaves the hash as it was, and any change
to what the judge reads gives a new hash. Before hashing, the text is
normalised:

- each string is trimmed of spaces, tabs and line ends at either end,
  and CRLF becomes LF;

- levels, pass levels and examples are always arrays; pass levels are
  put in the order of `levels`;

- anchors are an object keyed by level, so their order does not matter;

- each example has all four fields, with `NA` or a missing `input`,
  `output` or `why` written as `""`.

A person writes a rubric's prompt text, and someone other than you wrote
a shared rubric. Printing a rubric shows its criterion, anchors and
examples in full, with control characters, the marks that reorder text
and the characters that Unicode lets a program leave out of what it
shows (such as a zero-width space, a variation selector or a tag
character) written as visible escape codes, so a terminal cannot hide
any of it. Some of these are ordinary in Persian, Mongolian and Indic
scripts and in emoji (U+FE0F, U+200D), and are shown as codes there too.
A space of any kind is printed as it is, so a no-break space looks like
a plain one. Print a rubric you were sent and read all three before you
use it.
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
takes a rubric for a grade-mode judge and shows the text the judge
reads.

## Errors

A rubric that breaks a rule above is refused with class `hr_bad_rubric`.

## See also

[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md),
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Rubrics"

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
r <- hr_rubric("Does the response give the reference's answer?",
               anchors = c(pass = "States the same figure as the reference.",
                           fail = "States another figure, or none."),
               id = "faithful-answer", version = 1)
r
#> <hr_rubric f9109c7d9d6f> faithful-answer version 1, nominal scale, reference required
#>   criterion: Does the response give the reference's answer?
#>   levels: pass, fail (pass: pass)
#>   anchors:
#>     pass: States the same figure as the reference.
#>     fail: States another figure, or none.
#>   examples: 0
#>   validations: 0 carried, each for one judge configuration
r$rubric_sha256
#> [1] "f9109c7d9d6f06bd9e23d58b6c9154139d6e613187b17a22ffbf72f397afb7d4"

# Outer whitespace and anchor order do not change the hash.
same <- hr_rubric("  Does the response give the reference's answer?\n",
                  anchors = c(fail = "States another figure, or none.",
                              pass = "States the same figure as the reference."))
identical(same$rubric_sha256, r$rubric_sha256)
#> [1] TRUE

# A five-point scale where a 4 or a 5 passes.
hr_rubric("How well does the summary keep the source's findings?",
          levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
#> <hr_rubric 429209ff61ed> ordinal scale, reference required
#>   criterion: How well does the summary keep the source's findings?
#>   levels: 5, 4, 3, 2, 1 (pass: 5, 4)
#>   examples: 0
#>   validations: 0 carried, each for one judge configuration
```
