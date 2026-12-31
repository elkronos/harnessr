# Save a rubric as a file, and read one back

`hr_rubric_save()` writes an
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
as a `"harnessr-rubric"` file: one JSON object in canonical form (keys
sorted, no spaces outside strings) with a final newline, UTF-8 without a
byte order mark. The file is written under a temporary name and then
renamed, so a reader never sees half a file. Saving a rubric read from a
file this version of harnessr wrote gives the same bytes again. A file
from another version comes back with this version in `harnessr`, and a
numeric `version` comes back as a string, so compare `rubric_sha256`
across versions.

## Usage

``` r
hr_rubric_save(rubric, path)

hr_rubric_read(x)
```

## Arguments

- rubric:

  An `hr_rubric`.

- path:

  The file to write.

- x:

  A path to a rubric file, or its JSON as one string.

## Value

`hr_rubric_save()` returns `path`, invisibly. `hr_rubric_read()` returns
an `hr_rubric`.

## Details

`hr_rubric_read()` reads such a file, or the same JSON as text. It
parses the JSON as plain data and nothing else: it runs no code, follows
no path written in the file and fetches nothing. It rebuilds the rubric
with the rules of
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
computes `rubric_sha256` again and compares it with the stored one.

The file holds `format`, `hr_schema_version` (1), `harnessr` (the
version that wrote it), the optional `id`, `version`, `author`,
`created_utc` and `notes`, the `rubric` block, `rubric_sha256` and
`validations`, an array of judge validation records carried for sharing
(see
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)).
Each record is the object a `"harnessr-judge-validation"` file holds,
and the reader reads it with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md):
its `record_sha256` is checked and it comes back with `origin = "file"`.
`rubric_sha256` does not cover them. Fields of your own go under a
top-level `extra` object, which is kept as read.
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Rubrics", shows a file and a test vector.

## Errors

`hr_rubric_read()` refuses, each with an error class:

- a file over 5 MB, an R serialisation, a URL, text that is not UTF-8
  JSON, another format's file, or an `hr_schema_version` newer than 1,
  with the classes
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  lists under "Files harnessr writes";

- a field outside `extra` that the format does not define, at the top
  level, in the rubric block or in an example, with `hr_bad_rubric` (and
  `hr_file_unknown_field`); a field named `criteria` is reserved and
  refused;

- a rubric that breaks a rule of
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
  with `hr_bad_rubric`;

- a stored `rubric_sha256` that is missing or not 64 lowercase hex
  digits, with `hr_file_invalid`;

- `extra` or `validations` holding a value canonical JSON cannot write,
  such as an infinite number or a blank key, with `hr_file_invalid`;

- a stored `rubric_sha256` that differs from the one computed again,
  with `hr_rubric_hash_mismatch` (and `hr_file_corrupt`). To change a
  rubric, read it, build it again with
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  and save that;

- a validation record that
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  refuses, with its class, such as `hr_judge_validation_hash_mismatch`,
  and a record made for a judge configuration built from another rubric,
  with `hr_rubric_mismatch` (and `hr_bad_rubric`).

`hr_rubric_save()` refuses a rubric changed after it was built, with
`hr_rubric_hash_mismatch`.

## See also

[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md),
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
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md),
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md),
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
               id = "faithful-answer", author = "A. Person")
path <- tempfile(fileext = ".json")
hr_rubric_save(r, path)
back <- hr_rubric_read(path)
identical(back$rubric_sha256, r$rubric_sha256)
#> [1] TRUE

# The same JSON as text reads alike.
txt <- paste(readLines(path, encoding = "UTF-8"), collapse = "\n")
identical(hr_rubric_read(txt)$rubric_sha256, r$rubric_sha256)
#> [1] TRUE
unlink(path)
```
