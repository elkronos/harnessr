# Describe one field of an extraction schema

Describe one field of an extraction schema

## Usage

``` r
gr_field(description, type = "string", values = NULL, scale = NULL)
```

## Arguments

- description:

  What to look for, in the words you would use to a research assistant.
  This is the whole instruction the model gets for this field, so
  "Number of participants randomised, not the number analysed" earns its
  length.

- type:

  One of `"string"`, `"integer"`, `"number"`, `"boolean"` or `"enum"`.
  An `"integer"` value above `.Machine$integer.max` is kept as a whole
  double, so that column is a double whenever one such value is present.
  A value that carries more than one number, such as "120 (60 per arm)",
  is recorded as missing rather than run together, and so is one that
  reads more than one way: a scale word or suffix ("3 million", "12k",
  "\$1.2 B"), a comma that is neither between groups of three digits nor
  after a lone zero ("1,5"; "1,204" and "0,85" are read), a superscript
  or a fraction character after the number, a dash between a word and
  the number with a space on each side ("change - 45"), a fraction in an
  integer field, a bound ("\<5", "at least \$30"), and a boolean that is
  not a plain yes or no ("unclear").
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  counts such a value in `n_unverified` rather than reporting the field
  as not reported. Digits of other scripts (Arabic-Indic, Persian,
  full-width) and a typeset minus sign are read as they are meant, and
  so is a sign before a currency mark ("-\$3,400").

  A `K`, `M`, `B` or `T` after a number is a scale as often as a unit,
  with or without a space, so an answer such as "1.2 B" or "3T" is
  missing unless `description` or the quotation shows that the letter is
  a unit or part of a name: 3 for "3 T" in a field for a field strength,
  5 for "5 M" beside "5 M NaCl", 40 for "40 B cells". A currency at the
  number, or a field that asks for money or a count, overrules a unit.
  So name the quantity in `description`, with its unit or currency
  ("Tower height, in metres", "Annual budget, in US dollars"): a field
  that names none has more such answers missing. The letter is never
  converted, the words are looked for in English only.

- values:

  For `type = "enum"`, the permitted values. A declared value is kept as
  written, including one such as `"null"` or `"none"` that would
  otherwise read as missing.

- scale:

  For a number or integer field, the scale you want the number in:
  `"one"` (in full), `"thousand"`, `"million"`, `"billion"` or
  `"trillion"`. It is added to the instruction the model gets ("Give the
  number in millions."), and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  verifies a value beside "\$1.2B" only at that scale: 1200 for
  `"million"`, 1.2 for `"billion"`. `NULL` (default) goes by what
  `description` or the field's name says ("Revenue in billions", "(USD
  bn)", "thousands of members"), and where that names no scale, or more
  than one, wants the number in full: 1200000000. No value is converted:
  one at another scale is kept and is not verified. Without `scale` the
  instruction is unchanged, so set `"one"` to have the model asked for
  every zero.

## Value

A `gr_field`.

## See also

[`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md),
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "The protocol"

## Examples

``` r
gr_field("Number of participants randomised", type = "integer")
#> <gr_field integer> Number of participants randomised
gr_field("Overall direction of the result", type = "enum",
         values = c("positive", "null", "mixed", "negative"))
#> <gr_field enum(positive/null/mixed/negative)> Overall direction of the result
gr_field("Annual revenue, in US dollars", type = "number", scale = "million")
#> <gr_field number (scale million)> Annual revenue, in US dollars
```
