# Every setting of every stage

One table of every setting harnessr has, across the stages of a run:
ingesting a file, cutting it into chunks, reading it, screening,
extracting and writing a review, evaluating, a conversation with a
model, and the session's options.
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
prints it, grouped by stage.

## Usage

``` r
gr_settings_table(stage = NULL)
```

## Arguments

- stage:

  `NULL` for every stage, or one or more of `"ingest"`, `"segment"`,
  `"read"`, `"screen"`, `"extract"`, `"synthesise"`, `"evaluate"`,
  `"conversation"` and `"options"`.

## Value

A data frame with one row per setting and the columns `stage`, `name`,
`where` (the function that takes it, as `"gr_read_spec()"`, or
`"hr_options()"`), `default` (as text: a string without quotes, the
first choice of a set of choices, other values as R code), `tier`
(`"basic"` for the few settings most runs change, else `"advanced"`),
`status` and `source` (where the default came from: `"measured"`,
`"cited"` or `"untested"` and why, `NA` when nothing is declared),
`description`, and `guide`, the guide section that explains how to
choose it, as `"readers#set-top-k"` (the article, then the section's
id), or `NA`.

## Details

`gr_settings_table()` builds the table when you call it, from the code
that declares each setting, so it matches the installed version:

- `ingest`, `segment`, `read`:

  The schemas of
  [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md),
  [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md)
  and
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  (see
  [`gr_settings()`](https://elkronos.github.io/harnessr/reference/gr_settings.md)),
  with their defaults, tiers and evidence. The ingest stage adds the
  entries of `cleaner_opts` and `layout_opts` the built-in code reads,
  as `cleaner_opts.references_after` and so on, and the read stage adds
  the arguments of
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).

- `screen`, `extract`, `synthesise`, `evaluate`:

  The arguments of the functions of each stage
  ([`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
  [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
  and
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md);
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md);
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md);
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
  [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  and
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)),
  leaving out the inputs a call works on (the documents, the client, the
  trace). Defaults are the functions' own, and descriptions the first
  sentence of each argument's help.

- `conversation`:

  The arguments of
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  and
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md),
  leaving out the client, the trace and what makes up a turn: the system
  prompt, the text, the role, the origin and the title.

- `options`:

  Every
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  option, with its default, the evidence its rule declares, and the
  first sentence of its entry in the help page.

Descriptions come from the installed help pages; where they cannot be
read, `description` is `NA`.

## See also

[`gr_settings()`](https://elkronos.github.io/harnessr/reference/gr_settings.md)
for one spec's schema,
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
to test a setting,
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md),
section "Reading the tables"

## Examples

``` r
s <- gr_settings_table()
table(s$stage)
#> 
#> conversation     evaluate      extract       ingest      options         read 
#>           25           35           11           22           47           55 
#>       screen      segment   synthesise 
#>           42           20           33 
s[s$tier == "basic", c("stage", "name", "default")]
#>            stage           name                         default
#> 1         ingest            ocr                            auto
#> 4         ingest          clean                        standard
#> 8         ingest      min_chars                              20
#> 24       segment     max_tokens                            1200
#> 25       segment overlap_tokens                               0
#> 27       segment         method                       paragraph
#> 47          read         verify                           FALSE
#> 49          read         reader                      map_reduce
#> 50          read          model                            NULL
#> 55          read          top_k                               6
#> 66          read           cite                           FALSE
#> 91          read         recipe                        thorough
#> 92          read          store                            NULL
#> 94          read  max_total_usd                            NULL
#> 98        screen         recipe                        research
#> 100       screen  screen_tokens                            NULL
#> 102       screen  max_total_usd                            NULL
#> 117       screen              n                              50
#> 118       screen             of                        excluded
#> 127       screen  recall_target                            0.95
#> 128       screen           conf                            0.95
#> 131       screen  recall_target                            0.95
#> 132       screen           conf                            0.95
#> 133       screen     prevalence                            NULL
#> 137       screen         target                            0.95
#> 140      extract         recipe                        research
#> 142      extract        resolve                           first
#> 143      extract  require_quote                           FALSE
#> 151   synthesise          model                            NULL
#> 160   synthesise   max_sections                               6
#> 168   synthesise          model                            NULL
#> 172   synthesise     cite_style                            auto
#> 174   synthesise      coherence                           FALSE
#> 184     evaluate           runs                               5
#> 185     evaluate         scorer               hr_scorer_exact()
#> 187     evaluate       governor                            NULL
#> 191     evaluate           conf                            0.95
#> 194     evaluate         method                            auto
#> 200     evaluate           mode                          select
#> 201     evaluate          model                            NULL
#> 202     evaluate         orders                               2
#> 207     evaluate        recipes c("fast", "needle", "thorough")
#> 215     evaluate          parse                            exit
#> 241 conversation            tag                          pinned
#> 244      options        verbose                            TRUE
#> 246      options          model                   gpt-5.6-terra
#> 259      options      cache_dir                            NULL
#> 263      options   max_cost_usd                               5
#> 264      options      max_calls                             400
gr_settings_table("synthesise")[, c("name", "default", "status")]
#>                  name                                   default   status
#> 1               model                                      NULL     <NA>
#> 2         temperature                                      NULL     <NA>
#> 3    max_claim_tokens                                      1600     <NA>
#> 4     include_unclear                                     FALSE     <NA>
#> 5              effort                                      NULL     <NA>
#> 6          unverified                                   exclude untested
#> 7     state_direction                                     FALSE untested
#> 8               model                                      NULL     <NA>
#> 9         temperature                                      NULL     <NA>
#> 10       max_sections                                         6     <NA>
#> 11            closing                           What is missing     <NA>
#> 12 max_outline_tokens                                      NULL     <NA>
#> 13             effort                                      NULL     <NA>
#> 14       alternatives                                         1     <NA>
#> 15             choice                                     first untested
#> 16          max_cells                                        40     <NA>
#> 17       min_reported                                       0.5     <NA>
#> 18              model                                      NULL     <NA>
#> 19 max_section_tokens                                      1200     <NA>
#> 20        temperature                                      NULL     <NA>
#> 21    include_unclear                                     FALSE     <NA>
#> 22         cite_style                                      auto     <NA>
#> 23              style                                      NULL     <NA>
#> 24          coherence                                     FALSE untested
#> 25         references                                      TRUE     <NA>
#> 26             effort                                      NULL     <NA>
#> 27   coherence_rounds                                         1 untested
#> 28       figure_bands c(about = 0.1, over = 0.25, under = 0.25) untested
#> 29         prominence                c(top = 1/3, middle = 1/3) untested
#> 30      study_weights                                      NULL     <NA>
#> 31     revision_check                                   lexicon untested
#> 32     context_policy                                      NULL untested
#> 33      context_order                                 relevance untested
```
