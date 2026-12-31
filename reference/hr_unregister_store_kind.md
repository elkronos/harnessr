# Remove a kind added with hr_register_store_kind()

`hr_unregister_store_kind()` removes a kind
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
added, so the same name and class can be registered again. Call it from
your package's `.onUnload()`, with the name your `.onLoad()` registered:
without it, the next load of your package is refused with
`hr_store_kind_exists`, since harnessr keeps the registration after your
package unloads. It leaves the files a store holds as they are. Until
the kind is registered again,
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
refuses them and
[`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
lists them only by naming other kinds in `kind`.

## Usage

``` r
hr_unregister_store_kind(name)
```

## Arguments

- name:

  The kind's name, as given to
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md).
  A name of one of the store's own kinds is refused with an error of
  class `hr_store_kind_exists`, since those kinds cannot be removed.

## Value

`TRUE` when the kind was registered and is now removed, `FALSE` when no
kind of that name was registered, invisibly. A second call returns
`FALSE`, so `.onUnload()` needs no check first.

## See also

[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "A kind of object in the run store"

Other store:
[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)

## Examples

``` r
hr_register_store_kind("wordtally", to_record = function(x) x$rows,
                       side = "runs", name = "word_tally")
hr_unregister_store_kind("word_tally")
# The name is free again.
hr_register_store_kind("wordtally", to_record = function(x) x$rows,
                       side = "runs", name = "word_tally")
hr_unregister_store_kind("word_tally")
hr_unregister_store_kind("word_tally")
```
