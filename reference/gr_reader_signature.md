# The traversal signature of a reader

harnessr uses the signature to tell two reading *methodologies* apart
from two names for one methodology. It encodes which chunks reach the
model (`select`), the call pattern (`calls`), and whether information
flows between calls (`state`).

## Usage

``` r
gr_reader_signature(reader)
```

## Arguments

- reader:

  Reader name, or a `gr_read_spec`.

## Value

A single string `"select|calls|state"`, e.g. `"topk|1|none"`. For
`ensemble` the member list, the default one when the spec names none, is
appended in braces (`"ensemble|sum+1|none{map_reduce+retrieve}"`), so
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
treats two ensembles with different members as different experiments.

## See also

[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
for every signature at once,
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "Write your own reader"

Other reading functions:
[`gr_answer`](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)

## Examples

``` r
# Same document, different traversal: one call over everything, versus one
# call per chunk plus merges.
gr_reader_signature("stuff")
#> [1] "all|1|none"
gr_reader_signature("map_reduce")
#> [1] "all|N+logN|tree"

# An ensemble's signature carries its members, so two differently-composed
# ensembles are not mistaken for each other.
gr_reader_signature(gr_read_spec("ensemble", members = c("retrieve", "refine")))
#> [1] "ensemble|sum+1|none{refine+retrieve}"
```
