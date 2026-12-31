# Ready-made recipes

Named starting points that pair a segmentation strategy with a reader
that suits it. Each is a plain `gr_recipe`, so you can modify any field.

## Usage

``` r
gr_recipes(name = NULL)
```

## Arguments

- name:

  Optional recipe name, or a character vector of names; omit to list
  them all. A single name returns a `gr_recipe`; several return a named
  list of them.

## Value

A `gr_recipe` when `name` is a single string, otherwise a named list of
`gr_recipe`s.

## The recipes

- `"fast"`:

  Sends the whole document in one request (`stuff`). Chunks that do not
  fit are left out, with a warning.

- `"thorough"`:

  Asks about each chunk, then merges the replies (`map_reduce`).

- `"needle"`:

  Sends only the chunks closest to the question, 8 at most (`retrieve`),
  and asks for citations. For one fact in a long document.

- `"precise"`:

  Copies passages out of each chunk, then answers from them (`skim`),
  with citations.

- `"survey"`:

  Summarises the chunks, then combines the summaries (`hierarchical`).
  For an overview of a long document. Keeps no evidence.

- `"narrative"`:

  Reads the chunks in order and revises one draft (`refine`). Keeps no
  evidence.

- `"scanned"`:

  Cuts by page and cleans for scans. The model scores up to 25 chunks,
  and the best 6 are read (`rerank`). OCR of a PDF needs the 'tesseract'
  and 'magick' packages.

- `"research"`:

  Searches and reads in up to 4 rounds (`iterative`), with citations.
  Its cleaning removes captions, and the reference list with all that
  follows it.
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  and
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  use this recipe's cleaning and chunks by default, with a reader of
  their own.

- `"consensus"`:

  Three readers answer (`retrieve`, `map_reduce`, `refine`) and one more
  request settles the answer (`ensemble`). It costs more than any one of
  them.

- `"legacy"`:

  The cleaning and chunks of an earlier release, for comparison only. It
  removes every digit, so do not ask it for figures or dates.

## `"auto"`

[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
defaults to `recipe = "auto"`, which chooses between two of these once
the document is ingested: `"fast"` for a document of at most 50,000
tokens (less on a model with a small context window), `"thorough"` for
anything longer. "Choosing the recipe" in
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
gives the whole rule. Functions that read several documents or compare
recipes take one fixed recipe, and refuse `"auto"`.

## See also

[`gr_recipe()`](https://elkronos.github.io/harnessr/reference/gr_recipe.md)
to build your own,
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
[`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md)
and
[`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md)
for the pieces they are made of,
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
section "Recipes"

## Examples

``` r
# Each built-in recipe, in one table.
do.call(rbind, lapply(names(gr_recipes()), function(n) {
  r <- gr_recipes(n)
  data.frame(recipe = n, clean = paste(as.character(r$ingest$clean), collapse = "+"),
             segment = r$segment$method, max_tokens = r$segment$max_tokens,
             reader = r$read$reader)
}))
#>       recipe    clean    segment max_tokens       reader
#> 1       fast standard  paragraph       4000        stuff
#> 2    precise standard   sentence        600         skim
#> 3     needle standard   semantic        500     retrieve
#> 4   thorough standard  paragraph       1200   map_reduce
#> 5     survey standard structural       1500 hierarchical
#> 6  narrative standard  paragraph       1500       refine
#> 7    scanned     scan       page       2000       rerank
#> 8   research academic structural        900    iterative
#> 9  consensus standard  recursive       1000     ensemble
#> 10    legacy   legacy  paragraph       3000   map_reduce

gr_recipes("precise")
#> <gr_recipe 'precise'>
#>   ingest  : clean=standard ocr=auto
#>   segment : sentence (max 600 tok, overlap 60, min 0)
#>   read    : skim [all|N+1|none] model=(the client's)
```
