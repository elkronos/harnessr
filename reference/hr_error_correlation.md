# Correlated errors between the arms of a benchmark

Says how far the arms of an
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
fail on the same items, and with the same wrong answer, and draws a
sample of the items every arm got wrong for a person to check by hand.
It reads only the benchmark's rows and sends nothing.

## Usage

``` r
hr_error_correlation(
  bench,
  strata = NULL,
  n_strata = 3L,
  n_check = 10L,
  held_out = TRUE,
  seed = 1L
)
```

## Arguments

- bench:

  An `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  with at least two arms.

- strata:

  `NULL` to stratify by difficulty, or each item's stratum: a vector
  named by item, or one value per item in the order of
  `unique(bench$item)`.

- n_strata:

  The number of difficulty strata, when `strata` is `NULL`: a whole
  number from 1 to 10, default 3. Fewer are made when the items take
  fewer distinct difficulties or many items tie at one difficulty (but
  two or more whenever the difficulties differ), and one is made when
  the benchmark has only two arms (see Details).

- n_check:

  The number of items every arm got wrong to sample for a hand check: a
  whole number, 0 or more, default 10.

- held_out:

  `TRUE` (the default) reads only the rows that count as evidence
  (`reportable`, so not the dev split); `FALSE` reads every row.

- seed:

  The seed of the private random stream the sample is drawn with; the
  caller's random state is left as it was.

## Value

A list of class `hr_error_correlation`:

- `phi`:

  One row per pair of arms and stratum: `arm_a`, `arm_b`, `stratum`,
  `items`, `both_wrong`, `phi` (`NA` where undefined).

- `pairs`:

  One row per pair of arms: `arm_a`, `arm_b`, `items`, `phi_pooled`,
  `items_pooled` (the items `phi_pooled` rests on: those in strata where
  phi is defined, without the `"unrated"` stratum), `both_wrong`,
  `both_answered` (of those, the items where both gave an outcome),
  `same_wrong` and `same_wrong_rate`.

- `check`:

  The hand-check sample: `item` and one column per arm holding its wrong
  outcome. The column of an arm named `"item"` is named `"item.1"`, so
  the items stay in `item`.

- `all_wrong`:

  The number of items every arm got wrong.

- `strata`:

  Each item's stratum, named by item, when every pair uses the same
  strata (`strata` given, one stratum, or two arms); `NULL` when each
  pair has its own, which are in `pair_strata`.

- `pair_strata`:

  A character matrix, one row per item and one column per pair (named
  `"arm_a|arm_b"`): the stratum the item is in for that pair.

- `stratified_by`:

  `"strata"` (the caller's), `"other_arms"` (difficulty read from the
  arms outside each pair) or `"none"` (one stratum).

- `note`:

  What the strata are and what `phi_pooled` can bear: it says when
  `phi_pooled` is not adjusted for difficulty, that the adjustment from
  other arms is partial and which way the rest goes, and, only when some
  items are unrated, how many.

- `q3`:

  The reason Yen's Q3 is not given.

## Details

The function reduces each arm to one result per item: an error when it
was wrong on more than half of its scored runs of the item. Items with
no label (every `correct` `NA`) are left out.

- Phi within difficulty strata:

  For each pair of arms, the phi coefficient (the correlation of two 0/1
  error indicators over the items) within each stratum of item
  difficulty. Two arms both wrong on the hard items are correlated for
  that reason alone; within a stratum of items of like difficulty, the
  correlation that remains measures errors the two arms share beyond
  difficulty. Unless `strata` gives each item's stratum (as
  [`hr_reference()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)'s
  `strata` do), a pair's difficulty is the share of the *other* arms'
  scored runs on an item that were wrong, cut into `n_strata` groups at
  its quantiles. The pair's own runs are left out on purpose: a
  difficulty that counts them puts the items both arms got wrong in a
  stratum of their own, where phi is undefined, and leaves no shared
  error anywhere else, so the pooled phi could never be positive however
  much the two arms share. Each pair therefore has its own strata
  (`$pair_strata`). An item none of the other arms has a scored run of
  has no difficulty: it sits in a stratum named `"unrated"`, shown in
  `$phi` and left out of `phi_pooled`. With only two arms there are no
  other arms to read difficulty from. Then, unless `strata` is given,
  `n_strata` is not used: every item is in one stratum, `phi_pooled` is
  the plain phi over the items, not adjusted for difficulty, and `$note`
  says so. `phi_pooled` is the mean of the strata's phi weighted by
  their items, over strata where phi is defined (both arms right on some
  items and wrong on others); `items_pooled` counts the items in those
  strata, which can be far fewer than the items the pair shares. The
  adjustment is partial, and the bias that remains goes one way. A
  difficulty read from few other arms or few runs is a noisy measure of
  how hard an item is, so items of unlike difficulty still share a
  stratum, and two arms whose errors have nothing in common but item
  difficulty keep a `phi_pooled` above zero, between zero and the
  unstratified phi. With one or two other arms and one run most of the
  unstratified phi stays in; the bias shrinks as arms and runs are
  added. A positive default `phi_pooled` is therefore not by itself
  evidence of errors shared beyond difficulty: prefer `strata` from
  outside the runs when they exist. `$note` repeats this.

- Same wrong answer:

  For each pair, of the items both got wrong where both gave an answer
  (`outcome` not `NA`), the share where they gave the same wrong answer
  (each arm's most frequent wrong outcome on the item, compared after
  case and surrounding space are set aside).

- Hand-check sample:

  Up to `n_check` items every arm got wrong, drawn at random with
  `seed`, with each arm's wrong outcome, for a person to read. An item
  every arm got wrong may have a wrong label.

Yen's Q3, the residual correlation of a one-parameter item response
model fitted as a mixed model, is not computed: it would need a
mixed-model package (lme4) that harnessr does not depend on. `$q3` says
so.

## References

Kim, E., Garg, A., Peng, K. and Garg, N. (2025). Correlated errors in
large language models. <https://arxiv.org/abs/2506.07962>

## See also

[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
section "Errors the arms share"

## Examples

``` r
ref <- hr_reference(sprintf("q%02d", 1:12), labels = rep("yes", 12),
                    cluster = sprintf("c%02d", 1:12), split = "test")
says <- function(name, wrong_on) hr_arm(name, function(item, ctx) {
  if (item %in% wrong_on) "no" else "yes"
})
arms <- list(says("arm_a", c("q01", "q02", "q03")),
             says("arm_b", c("q01", "q02", "q04")))
bench <- suppressWarnings(hr_benchmark(arms, ref, runs = 1, client = NULL))
ec <- hr_error_correlation(bench, n_strata = 1)
ec$pairs
#>   arm_a arm_b items phi_pooled items_pooled both_wrong both_answered same_wrong
#> 1 arm_a arm_b    12  0.5555556           12          2             2          2
#>   same_wrong_rate
#> 1               1
ec$check
#>   item arm_a arm_b
#> 1  q01    no    no
#> 2  q02    no    no
```
