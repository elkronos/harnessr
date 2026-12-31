# Register an embedding backend

Embedding is the sixth registry, alongside extractors, cleaners,
segmenters, readers and models. Register a function and every part of
the package that embeds (the `semantic` segmenter, the `retrieve` and
`iterative` readers) uses it, with no change to any of them.

## Usage

``` r
gr_register_embedder(name, fn, description = "", deterministic = FALSE)
```

## Arguments

- name:

  Short id, used as the value of `hr_options(embedder =)` and as the
  `"embedding_source"` recorded on the result.

- fn:

  Function of `(texts, params)` returning a numeric matrix with one row
  per input. `params` carries `client`, `model`, `batch_size`, `cache`
  and `trace`. Rows should be L2-normalised: everything downstream
  treats the cross-product as cosine similarity. Signal failure by
  raising; the caller applies its own `fallback` policy, so the embedder
  need not.

- description:

  One line, shown by
  [`gr_embedders()`](https://elkronos.github.io/harnessr/reference/gr_embedders.md).

- deterministic:

  `TRUE` if the same text always gives the same vector in any session on
  any machine. Set it only when that holds. A
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  then reproduces a run's chunk ranking instead of falling back to
  lexical vectors; a wrong `TRUE` gives a replay that looks faithful but
  ranks chunks differently from the recorded run.

## Value

The name, invisibly.

## See also

[`gr_embedders()`](https://elkronos.github.io/harnessr/reference/gr_embedders.md),
[`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md),
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
for `embedder`,
[`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
to supply an embedder alongside a transport,
[`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md),
section "Embedders"

## Examples

``` r
# Any function of texts can embed, such as a local model or a company service.
gr_register_embedder("first-letters",
  fn = function(texts, params) {
    m <- t(vapply(texts, function(tx) {
      v <- numeric(26)
      ltr <- utf8ToInt(tolower(substr(tx, 1, 40))) - 96L
      for (i in ltr[ltr >= 1 & ltr <= 26]) v[i] <- v[i] + 1
      n <- sqrt(sum(v^2)); if (n == 0) v else v / n
    }, numeric(26), USE.NAMES = FALSE))
    m
  },
  description = "Toy: letter counts", deterministic = TRUE)

gr_embedders()
#>            name deterministic
#> 1           api         FALSE
#> 2 first-letters          TRUE
#> 3       lexical          TRUE
#>                                                    description version contract
#> 1                 Embeddings endpoint on the client's base URL    <NA>     <NA>
#> 2                                           Toy: letter counts    <NA>     <NA>
#> 3 Hashed bag-of-words; free, offline, word overlap not meaning    <NA>     <NA>

old <- hr_options(embedder = "first-letters")
attr(hr_embed(hr_client(), c("alpha", "beta")), "embedding_source")
#> [1] "first-letters"
hr_options(old)
```
