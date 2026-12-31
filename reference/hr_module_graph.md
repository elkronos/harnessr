# Draw the registered modules and which of them are on

An SVG drawing of every registered module, kind by kind. Each module
with a card (see
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md))
shows whether it is on and the typed events it records: on under
`config` when one is given, else on by its card's default. A module
whose card names no switch is marked "no switch", and one with no card
"no card". Modules that are on have a heavier outline and say "on" in
words, so the drawing reads without colour.

## Usage

``` r
hr_module_graph(config = NULL, path = NULL, kind = NULL)
```

## Arguments

- config:

  `NULL` (the default) for each card's own default, or an
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).

- path:

  `NULL` (the default) to return the SVG, or a file to write it to.

- kind:

  `NULL` (the default) for every kind, or the kinds to draw, as
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  names them.

## Value

The SVG as one string; with `path`, the path, invisibly.

## Details

A module is on when its card's switch is a setting of `config` that is
`TRUE`, names the module, or holds one of the card's `switch_values`.
[`print()`](https://rdrr.io/r/base/print.html) of an
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
lists the same modules in its "Modules on:" line.

## See also

[`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md),
[`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md),
[`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
[`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md),
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
section "What did each module change?"

## Examples

``` r
svg <- hr_module_graph()
substr(svg, 1, 4)
#> [1] "<svg"
# The modules a configuration switches on.
f <- hr_module_graph(hr_config("laptop", context.strategy = "none"),
                     path = tempfile(fileext = ".svg"), kind = "context_strategy")
any(grepl("none", readLines(f), fixed = TRUE))
#> [1] TRUE
unlink(f)
```
