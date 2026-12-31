# List registered reading strategies

Lists the readers of axis 3. Use it to choose one before you spend
anything: `signature` shows how a reader traverses the chunks, and
`cost_calls` what that costs.

## Usage

``` r
gr_readers()
```

## Value

A data frame with one row per registered reader: `name`, `signature`
(see
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)),
`cost_calls` (a formula in N, the number of chunks, not a number),
`description`, and `calls`, the stems of the labels its calls carry,
joined by commas: the names an `effort` map can use. The last two
columns are `version` and `contract`, `NA` for a reader registered with
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
and filled for one registered with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md).

## See also

[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
to run several and compare,
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
section "Listing the readers"

Other reading functions:
[`gr_answer`](https://elkronos.github.io/harnessr/reference/gr_answer.md),
[`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md),
[`gr_methods_text()`](https://elkronos.github.io/harnessr/reference/gr_methods_text.md),
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md),
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md),
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
[`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
[`gr_step()`](https://elkronos.github.io/harnessr/reference/gr_step.md),
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)

## Examples

``` r
# Grouped by how they select chunks:
# `all|...` readers see every chunk, `topk|...` readers see a selection.
r <- gr_readers()
r[order(r$signature), c("name", "signature", "cost_calls")]
#>            name             signature
#> 14        stuff            all|1|none
#> 13         skim          all|N+1|none
#> 3       extract  all|N+conflicts|none
#> 7    map_reduce       all|N+logN|tree
#> 4  hierarchical     all|N+tree+1|tree
#> 9        refine         all|N|forward
#> 2      ensemble   ensemble|sum+1|none
#> 12       screen           head|1|none
#> 6         loose            one|1|none
#> 8       preview    planned|1+s+1|none
#> 1       agentic   tools|steps|forward
#> 11     retrieve           topk|1|none
#> 10       rerank         topk|m+1|none
#> 5     iterative topk|rounds*2|forward
#>                                    cost_calls
#> 14                                          1
#> 13                                      N + 1
#> 3  N (+1 per conflict with resolve = 'model')
#> 7                                  N + merges
#> 4                       N + fan-in levels + 1
#> 9                                           N
#> 2                          sum of members + 1
#> 12                                          1
#> 6                                            
#> 8                    1 + skimmed sections + 1
#> 1                        up to max_tool_steps
#> 11                             1 + embeddings
#> 10                                      m + 1
#> 5                        up to 2 x max_rounds
```
