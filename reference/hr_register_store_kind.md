# Let a run store hold objects of another class

A run store holds the core's own objects: traces, benchmarks and the
records listed in
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md).
`hr_register_store_kind()` adds a kind for objects of another class, so
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
writes them,
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
reads them back and
[`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
lists them. It is for package authors: call it from your package's
`.onLoad()`, and call
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)
from its `.onUnload()`, so the next load of your package, and each
`devtools::load_all()`, can register the kind again. harnessr's document
layer registers two kinds this way when the package loads:
`"corpus_summary"` (the summary rows of a
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
result, runs side) and `"label_sheet"` (a sheet from
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
or
[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md),
heldout side).

## Usage

``` r
hr_register_store_kind(
  class,
  to_record,
  from_record = NULL,
  side = c("runs", "heldout"),
  name,
  test = NULL
)
```

## Arguments

- class:

  One class name. Objects that inherit from it are of the kind.

- to_record:

  A function of one object that returns its rows as a data frame.

- from_record:

  `NULL`, or a function of the rows that returns the object
  [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  gives back.

- side:

  `"runs"` for what a run produces, `"heldout"` for what a run is scored
  against. A store of the other side refuses the kind with an error of
  class `hr_store_wrong_side`.

- name:

  The kind's name: lowercase letters, digits and underscores, starting
  with a letter. It names the directory under `objects/` and the `kind`
  column of
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md).

- test:

  `NULL`, or a function of one object that returns `TRUE` when the
  object is of the kind.

## Value

`name`, invisibly.

## What the store writes

`to_record(x)` turns the object into rows, a data frame, and the store
writes those rows to `objects/<name>/<uid>.json` with the type of every
column and attribute, so they read back
[`identical()`](https://rdrr.io/r/base/identical.html). The rest of the
object is not written.
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
reads the rows back and returns `from_record(rows)`, or the rows
themselves when `from_record` is `NULL`. The uid, the hash check, the
side check, the writer guard and the refusal of key-shaped strings in a
masked store work as for the store's own records (see
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)).
A function, an environment or another value a file has no type for,
anywhere in the rows, is refused with an error of class
`hr_store_unsupported`, and a `to_record()` that returns no data frame
with `hr_store_bad_record`.

## Which objects are of the kind

An object is of the kind when it inherits from `class` and, if you give
`test`, `test(x)` returns `TRUE`. The store's own kinds are matched
first, then registered kinds in the order they were registered. Use
`test` when only some objects of the class are of the kind: label sheets
are data frames with a `label_kind` attribute. One kind holds each
class, and the label sheet kind holds `"data.frame"`, so give your
objects a class of their own.

## Refusals

Each refusal is an error of class `hr_store_kind_exists`, and nothing is
registered: a `name` or a `class` already registered, a `name` of one of
the store's own kinds, and a `class` one of them uses. A store's own
kind cannot be replaced. A registration lasts until harnessr is unloaded
or
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)
removes it, whether or not the package that made it is still loaded.

## Reading the kind back

A store keeps only the rows. To list or read objects of the kind, the
session must have the kind registered: load the package that registers
it. Without it,
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
on such an object and
[`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
without `kind` stop with an error of class `hr_store_unknown_kind` that
says so. `hr_store_objects(kind = )` still lists the kinds you name.

## See also

[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "A kind of object in the run store"

Other store:
[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md),
[`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md),
[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md),
[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md),
[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md),
[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)

## Examples

``` r
# In a package, the pair goes in zzz.R:
#   .onLoad <- function(libname, pkgname) {
#     harnessr::hr_register_store_kind("wordtally", to_record = function(x) x$rows,
#                                      side = "runs", name = "word_tally")
#   }
#   .onUnload <- function(libpath) harnessr::hr_unregister_store_kind("word_tally")
hr_register_store_kind(
  "wordtally",
  to_record = function(x) x$rows,
  from_record = function(rows) structure(list(rows = rows), class = "wordtally"),
  side = "runs", name = "word_tally")

tally <- structure(list(rows = data.frame(word = c("revenue", "costs"), n = c(3L, 1L))),
                   class = "wordtally")
s <- hr_store(file.path(tempdir(), "store-kinds"))
uid <- hr_store_put(s, tally)
identical(hr_store_get(s, uid), tally)
#> [1] TRUE
hr_store_objects(s)[, c("kind", "uid")]
#>         kind                                                              uid
#> 1 word_tally 0502c6337598aa82a846ee58b05ad07cf5174bb852541c8533fbcfbb90811ac2

# The store's own kinds cannot be replaced.
try(hr_register_store_kind("hr_reference", to_record = as.data.frame, name = "reference"))
#> Error in hr_register_store_kind("hr_reference", to_record = as.data.frame,  : 
#>   'reference' is one of the store's own kinds, which cannot be replaced.
hr_unregister_store_kind("word_tally")
unlink(s$path, recursive = TRUE)
```
