# Save a judge validation record as a file, and read one back

A validation record from
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
holds for one judge configuration. `hr_judge_validation_save()` writes
it as a `"harnessr-judge-validation"` file so that someone else with the
same configuration can see what you measured.
`hr_judge_validation_read()` reads such a file back as a record with
`origin = "file"`.

## Usage

``` r
hr_judge_validation_save(x, path)

hr_judge_validation_read(x)

# S3 method for class 'hr_judge_validation'
as_json(x, pretty = TRUE, ...)
```

## Arguments

- x:

  For `hr_judge_validation_save()` and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  an `hr_judge_validation`. For `hr_judge_validation_read()`, a path to
  a validation file, or its JSON as one string.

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

`hr_judge_validation_save()` returns `path`, invisibly.
`hr_judge_validation_read()` returns an `hr_judge_validation` with the
fields
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
lists, `agreement` as the summary fields above, `origin` `"file"`,
`record_sha256` and, when the file has one, `extra`.
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
returns the file's JSON as a `json`-classed string.

## Details

The file is one JSON object in canonical form (keys sorted, no spaces
outside strings) with a final newline, in the envelope
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
describes under "Files harnessr writes": `format`, `hr_schema_version`
(1) and `harnessr` (the version that wrote it). It is written under a
temporary name and then renamed, so a reader never sees half a file.
Beside the envelope it holds the record's fields: `config_hash` and
`hash` as strings; `config`, the keyed parts of the configuration; the
counts `n`, `n_pos`, `n_neg`, `n_unresolved` and `n_dropped`; `kappa`,
`sensitivity`, `specificity` and `swap_inconsistency` as objects of
their columns; `sens_halfwidth`; `agreement` as summary fields (`kappa`,
`lower`, `upper`, `n` and `paradox_flag`) in place of the whole
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
object; `conf`, `validated_at`, `B`, `seed`, `n_pos_min`, `n_neg_min`,
`positive` (an array), `labels_sha256` and, when given, `task`. A
missing value is `null`. A record made with more than the defaults also
holds the fields those arguments add, each as an object or a value, and
only then: `sensitivity_weighted` and `specificity_weighted`;
`ceiling_design`, `n_ceiling`, `ceiling_raters` (an array) and
`human_kappa` or `human_alpha`; `registration_sha256`, with
`labels_imported_utc` when the labels carried an import time;
`clustered`, an array of one object per statistic (`statistic`,
`estimate`, `lower`, `upper` and `clusters`).

`record_sha256` is the SHA-256 of the canonical JSON of the whole object
without `record_sha256` and `harnessr`. The reader computes it again and
refuses a file whose content no longer matches. It does not compute
`hash` or `config_hash` again: both are harnessr's hash of R values,
which JSON does not keep (a reply schema's integer and double look alike
in JSON).
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
checks a record read from a file by its `record_sha256`, then compares
its `config_hash` with your configuration's hash, as it does for a
record made in your session. A record made for another model, rubric or
setting holds for that configuration only.

A SHA-256 shows that a file was not changed after it was written. It
does not show who wrote it, that a judge gave those verdicts or that
people made the labels. For that reason
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
refuses a record read from a file unless you pass `trust = TRUE` or run
the judge again with
[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md).
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Sharing a validation record", sets out the routes.

The reader parses the JSON as plain data and nothing else: it runs no
code, follows no path written in the file and fetches nothing. Fields of
your own go under a top-level `extra` object, which is kept as read and
written back.

## Errors

`hr_judge_validation_read()` refuses, each with an error class:

- a file over 5 MB, an R serialisation, a URL, text that is not UTF-8
  JSON, another format's file, an `hr_schema_version` newer than 1, or a
  field outside `extra` that the format does not define, with the
  classes
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  lists under "Files harnessr writes";

- a missing field, or a field of the wrong type, with `hr_file_invalid`;

- a stored `record_sha256` that differs from the one computed again,
  with `hr_judge_validation_hash_mismatch` (and `hr_file_corrupt`).

`hr_judge_validation_save()` and
[`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
refuse a record changed after it was made or read, with
`hr_judge_validation_hash_mismatch`. For a record made in your session,
that check covers the fields `hash` covers: the configuration, the
statistics, `conf` and `validated_at`. `B`, `seed`, the minimums,
`positive`, `labels_sha256` and `task` are not checked until the record
is saved, and `record_sha256` then covers them as they are at save time.

## See also

[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md),
section "Sharing a validation record"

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
cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
                       mode = "grade")
set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
judge <- ifelse(runif(120) < 0.9, human, !human)
v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200,
                       task = "revenue questions")
path <- tempfile(fileext = ".json")
hr_judge_validation_save(v, path)
back <- hr_judge_validation_read(path)
back
#> <hr_judge_validation> config 76e45eaf9cc6 (grade, mock-model)
#>   origin: file, record_sha256 3a9b430fa25b
#>   task: revenue questions, labels_sha256 bab2912e0127
#>   items: 120 labelled (60 positive, 60 negative), 0 unresolved, 0 dropped
#>   kappa:       0.867 [0.766, 0.950]
#>   sensitivity: 0.950 [0.863, 0.983], n = 60, half-width 0.060
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.000 [0.000, 0.031], 0 of 120
hr_judge_valid(back, cfg)
#> [1] TRUE

# One changed number is refused.
txt <- readLines(path, encoding = "UTF-8")
bent <- sub('"n_pos":60', '"n_pos":61', txt, fixed = TRUE)
try(hr_judge_validation_read(bent))
#> Error in hr_judge_validation_read(bent) : 
#>   The file's content does not match its `record_sha256`: it was changed or damaged after it was written.
unlink(path)
```
