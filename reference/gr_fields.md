# Build an extraction schema

Describe a goal as the fields you want filled. Each argument is either a
description (a string field) or a
[`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md).

## Usage

``` r
gr_fields(...)
```

## Arguments

- ...:

  Named fields. A bare string is shorthand for
  `gr_field(string, type = "string")`.

## Value

A `gr_fields` object.

## Naming the fields

The names become column names, so keep them short. The *descriptions*
carry the instruction: an ambiguous description produces disagreements
that look like model errors.

Give every field its own name. It must start with a letter, hold only
letters, digits, `.` and `_`, and not end in `__quote`. The extraction
table uses these names itself, so you cannot: `document`, `document_id`,
`status`, `duplicate_of`, `error`, `n_filled`, `n_unverified`,
`conflicts`, `model_picks`, `unknown_fields`, `field`, `chunk_id`,
`page`, `section`, `quote`, `verified` and `match`. A name that breaks a
rule is an error of class `gr_bad_field`.

## See also

[`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md),
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Extraction: `resolve`, `agreement_columns`, `require_quote` and
`require_sign`"

## Examples

``` r
fields <- gr_fields(
  design  = "The study design, e.g. randomised controlled trial, cohort, case series",
  n       = gr_field("Number of participants randomised, not the number analysed",
                     type = "integer"),
  outcome = gr_field("Direction of the primary result",
                     type = "enum", values = c("positive", "null", "mixed")),
  funded  = gr_field("Whether industry funding is declared", type = "boolean")
)
fields
#> <gr_fields> 4 field(s)
#>   design         string    The study design, e.g. randomised controlled trial, cohort, 
#>   n              integer   Number of participants randomised, not the number analysed
#>   outcome        enum      Direction of the primary result
#>   funded         boolean   Whether industry funding is declared
names(fields)
#> [1] "design"  "n"       "outcome" "funded" 
```
