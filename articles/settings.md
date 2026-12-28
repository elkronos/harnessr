# Settings reference

This page lists every setting in harnessr: the core’s first, then the
document layer’s, stage by stage, then the coding agent’s run settings,
and last the building blocks the document settings choose between.
harnessr builds the tables from
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
and the registries at knit time, so they match the installed code.

A core or document setting has a row with a description. A run setting
of the coding agent is listed with its name, default and evidence label,
and the guides linked beside its group describe it.

A core or document setting with a walkthrough links to it. The
walkthrough is a section of a guide that covers what the setting trades
off, the signs that you should change it, where its default came from
and how to test a change.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE, embedder = "lexical")
settings <- gr_settings_table()
core <- c("options", "evaluate", "conversation")
stages <- unique(settings$stage)
stages <- c(intersect(core, stages), setdiff(stages, core))
table(settings$stage, settings$tier)[stages, ]
#>               
#>                advanced basic
#>   options            42     5
#>   evaluate           24    10
#>   conversation       24     1
#>   ingest             19     3
#>   segment            17     3
#>   read               47     8
#>   screen             30    11
#>   extract             8     3
#>   synthesise         27     5
```

## Reading the tables

Each row is one setting, and these columns describe it:

- `where`: the function that takes the setting.
- `default`: the value used when you give none. A string appears without
  quotes, a set of choices shows its first choice, and anything else
  appears as R code.
- `tier`: `basic` for the few settings most runs change, `advanced` for
  the rest.
- `status`: where the default came from. `measured` means a measurement
  backs it, `cited` means a published source gives it, and `untested`
  means no measurement or published source backs it. A blank means
  nothing is declared, as for switches, limits and most function
  arguments.

[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
also returns the `source` behind each status. For the full help, see
[`?gr_read_spec`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`?gr_segment_spec`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md),
[`?gr_ingest_spec`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
and
[`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md).

## Where defaults come from

Every default on this page is the value the installed code uses. Two
sets of labels say how firm each one is.

The `status` column of the core and document tables has three values:
`measured` (a comparison of the options backs the default), `cited` (a
published source or a design rule gives it) and `untested` (a starting
value nobody has compared with the alternatives yet).

The run settings of the coding agent print with one of four evidence
labels:

- `tested`: a comparison of the options backs the default.
- `practice`: the default follows common practice in coding agents.
- `inferred`: the default is reasoned from published work or a design
  rule, and is not measured here. The main safety switches belong here:
  the sandbox, the network off, secrets masked and guarded, the command
  allowlist and unattended runs. These are choices, and harnessr keeps
  them whatever a measurement shows.
- `guess`: a starting value to calibrate. Caps, thresholds and token
  limits mostly sit here, and so do `safety.max_denials`,
  `safety.new_tests`, `safety.data_framing`, `safety.ignored_files`,
  `safety.allowlist_only` and the sandbox’s image, memory and CPU limit.

The untested defaults, and the defaults that depend on the model, are
provisional. A measurement study now under way will inform them, on more
than one model and with the coding agent’s own task sets. When it
changes a default, NEWS will say which one, its old and new value, and
why, and a setting you pass yourself keeps your value. To check a
default on your own work before then, compare it with the alternatives
as
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
and
[`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
describe.

Each stage takes its settings in one place. You set options for the
session with
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).
Ingest, segment and read settings go in a spec
(`gr_read_spec(top_k = 4)`), in a recipe, or by name to
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
and
[`gr_arm()`](https://elkronos.github.io/harnessr/reference/gr_arm.md),
which put each on the step it belongs to. Evaluation and review settings
are arguments of their functions.

To find out whether a value works better on your documents, build one
arm per value with
[`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md)
and compare the arms with
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
as
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
does.
[`hr_sweep_check()`](https://elkronos.github.io/harnessr/reference/hr_sweep_check.md)
reports which values sent the same requests.

``` r

show_settings <- function(stage) {
  s <- settings[settings$stage == stage, ]
  esc <- function(x) gsub("|", "\\|", ifelse(is.na(x), "", x), fixed = TRUE)
  # Descriptions are Markdown: a bare "<field>" would reach the page as an
  # HTML tag and vanish. A < inside backticks would show as "&lt;", so keep
  # it out of code spans.
  lt <- function(x) gsub("<", "&lt;", x, fixed = TRUE)
  name <- ifelse(is.na(s$guide), paste0("`", s$name, "`"),
                 sprintf("[`%s`](%s.html#%s)", s$name, sub("#.*", "", s$guide),
                         sub(".*#", "", s$guide)))
  knitr::kable(data.frame(setting = name, where = paste0("`", s$where, "`"),
                          default = paste0("`", esc(s$default), "`"),
                          tier = s$tier, status = esc(s$status),
                          description = lt(esc(s$description))),
               row.names = FALSE)
}
```

## Core settings

These settings belong to the core: the session options every call reads,
the arguments of the functions that measure configurations, and those of
a conversation.

### Options

Session settings. You set them with
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
and a run reads them when it starts. Most apply to every call, with or
without a document; a few, such as `cache_documents` and `embedder`,
serve the document layer. Each core guide covers its own: the model,
endpoint, retries and actor in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
prices and the token counter in
[`vignette("models")`](https://elkronos.github.io/harnessr/articles/models.md),
the safety margin and the reply’s reserve in
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md),
the reasoning floor in
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md),
and the limits in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `verbose` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | basic |  | Print a line for each ingest, segment and read stage. |
| [`tokenizer`](https://elkronos.github.io/harnessr/articles/models.html#set-tokenizer) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `heuristic` | advanced |  | Token counter: “heuristic” (conservative, no dependencies), “words”, “chars”, “tiktoken” (needs reticulate), or a name registered via hr_set_tokenizer(). |
| [`model`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `gpt-5.6-terra` | basic |  | Default chat model. |
| [`embedding_model`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `text-embedding-3-small` | advanced |  | Default embedding model. |
| [`api_base`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `https://api.openai.com/v1` | advanced |  | API root; point this at a proxy or a compatible endpoint. |
| [`api_headers`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `character(0)` | advanced |  | Named character vector of extra HTTP headers sent with every request, for gateways that do not authenticate with a bearer token. |
| [`api`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `responses` | advanced |  | “responses” or “chat” request shape, or “messages” for Anthropic’s Messages API (see hr_client()). |
| [`temperature`](https://elkronos.github.io/harnessr/articles/core.html#set-temperature) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | advanced | untested | Default sampling temperature. |
| [`max_retries`](https://elkronos.github.io/harnessr/articles/core.html#set-retries) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `4` | advanced | untested | Retries for transient failures. |
| [`retry_pause_base`](https://elkronos.github.io/harnessr/articles/core.html#set-retries) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `2` | advanced | untested | Seconds; exponential backoff base. |
| [`request_timeout`](https://elkronos.github.io/harnessr/articles/core.html#set-retries) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `120` | advanced | untested | Per-request timeout, seconds. |
| [`safety_margin`](https://elkronos.github.io/harnessr/articles/context.html#set-safety-margin) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.1` | advanced | untested | Fraction of the context window left unused to absorb tokenizer error. |
| [`min_output_tokens`](https://elkronos.github.io/harnessr/articles/context.html#set-reply-reserve) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `256` | advanced | untested | Floor on the completion room hr_budget() reserves when no reserve_output is given. |
| `cache_documents` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | advanced |  | Cache ingestion per file + settings. |
| `cache_embeddings` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | advanced |  | Cache embeddings per text + model. |
| `cache_dir` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | basic |  | Directory hr_cache() stores model responses in. |
| `embedder` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | advanced |  | Which registered embedder to use. |
| `parallel` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | advanced |  | Run per-chunk calls concurrently. |
| `workers` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `4` | advanced | untested | Worker processes when parallel is TRUE. |
| [`max_cost_usd`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `5` | basic |  | Spending limit per run, in USD. |
| [`max_calls`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `400` | basic |  | Hard cap on model calls per run, checked before every request. |
| [`max_tokens_total`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | advanced |  | Most tokens one run may use: the prompt and reply tokens of every call, cache hits included, and the text sent to be embedded. |
| [`max_output_tokens`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | advanced |  | The largest output cap one request may be sent with. |
| [`allowed_models`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | advanced |  | Character vector of the model ids a run may call, chat and embedding models alike. |
| [`allow_unpriced`](https://elkronos.github.io/harnessr/articles/models.html#set-unpriced) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | advanced | untested | Whether a chat model with no registered price may be called while max_cost_usd is set. |
| [`reserve_calls`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0` | advanced | untested | Calls held back from max_calls for a run’s closing requests, such as a reader’s final answer. |
| [`reserve_usd`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0` | advanced | untested | Dollars held back from max_cost_usd for a run’s closing requests, in the same way. |
| [`on_overflow`](https://elkronos.github.io/harnessr/articles/context.html#set-overflow) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `error` | advanced | untested | What a request does when the provider refuses its prompt as longer than the model’s context window (an error of class hr_context_overflow; see hr_call()). |
| [`command_hide_env`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `character(0)` | advanced | untested | More variables to hide from the programs hr_step_command() runs: a character vector of regular expressions matched against variable names, without regard to case, such as “^MY_GATEWAY\$”. |
| [`command_env_keep`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | advanced | untested | The only variables the programs hr_step_command() runs may see. |
| [`command_temp_home`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | advanced | untested | Whether hr_step_command() runs its program with HOME (and USERPROFILE on Windows) set to an empty folder made for the call, so it does not read your configuration files and stored logins. |
| [`command_hide_url_credentials`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | advanced | untested | Whether hr_step_command() also hides a variable whose value is a URL with a user and a password, one that matches ://\[^/:@\]+:\[^@\]+@, such as DATABASE_URL=postgres://user:<pass@host>/db. |
| [`mask_secrets`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | advanced | untested | Whether key-shaped strings are replaced with \<masked\> in the copies harnessr stores or shows: the output a command step keeps, the file hr_trace_save() writes, and a printed trace. |
| `secret_guard` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | advanced | untested | Whether hr_call() refuses, with an error of class hr_secret_outbound, a request whose messages or tools carry the value of a credential variable: a variable hr_step_command() hides as a credential, such as OPENAI_API_KEY, with a value of 8 characters or more. |
| `offline_only` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | advanced | untested | Whether a request that would reach a model is refused, with an error of class hr_offline_only: one sent over HTTP, through an ellmer chat, or to a backend function, and an embeddings request (hr_embed()’s fallback then decides). |
| [`price_max_age_days`](https://elkronos.github.io/harnessr/articles/models.html#set-price-age) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `120` | advanced | untested | How old a price may be, in days, before a cost computed from it warns with class hr_stale_price. |
| [`unknown_model_action`](https://elkronos.github.io/harnessr/articles/models.html#set-unknown-model) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `warn` | advanced |  | “warn” or “error” when a model id is not in the registry. |
| [`actor`](https://elkronos.github.io/harnessr/articles/core.html#set-actor) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | [`list()`](https://rdrr.io/r/base/list.html) | advanced |  | A named list (or character vector) of the actor fields every hr_trace() records: system, owner, run_by, purpose and approved_by, each one string. |
| `auto_max_tokens` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `50000` | advanced | untested | The largest document, in tokens, that answer_document() with recipe = “auto” reads with “fast” (one request); a larger one is read with “thorough”. |
| `auto_room_share` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.5` | advanced | untested | The second condition of that choice: the document must fill at most this share of the input room hr_budget() leaves on every model of the run. |
| `auto_threshold` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `fixed` | advanced | untested | How that choice sets its cut-off. |
| [`auto_routes`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | [`list()`](https://rdrr.io/r/base/list.html) | advanced | untested | That choice for one model: a list named by model id, each entry a list of max_tokens, the cut-off, and above, what reads a longer document (“thorough”, “retrieve” or “agentic”). |
| [`reasoning_floor`](https://elkronos.github.io/harnessr/articles/effort.html#set-reasoning-floor) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `2048` | advanced | untested | The smallest output cap a request to a reasoning model is sent with. |
| [`output_reserve_share`](https://elkronos.github.io/harnessr/articles/context.html#set-reply-reserve) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.25` | advanced | untested | The share of the usable window hr_budget() reserves for the reply when no reserve_output is given, between min_output_tokens and the model’s output limit. |
| `near_verbatim_sim` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.9` | advanced | measured | The least similarity a quotation of at least near_verbatim_short_chars characters (after normalising), and one shorter than that, needs for the edit-distance matcher to score it near_verbatim (see gr_verify_evidence()). |
| `near_verbatim_sim_short` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.95` | advanced | measured | The least similarity a quotation of at least near_verbatim_short_chars characters (after normalising), and one shorter than that, needs for the edit-distance matcher to score it near_verbatim (see gr_verify_evidence()). |
| `near_verbatim_short_chars` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `40` | advanced | measured | The least similarity a quotation of at least near_verbatim_short_chars characters (after normalising), and one shorter than that, needs for the edit-distance matcher to score it near_verbatim (see gr_verify_evidence()). |

### Evaluation

The arguments of
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md),
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
[`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
and
[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md).
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
[`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
and
[`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md)
cover them, and “The governor of a benchmark or a batch” in
[`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md)
covers the `governor` a benchmark is held to.
[`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
belongs to the document layer, and this table lists it with the other
comparisons.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `runs` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `5` | basic |  | The number of times each arm runs on each item: a whole number, at least 1. |
| `scorer` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md) | basic |  | An hr_scorer(); hr_scorer_exact() by default. |
| `split` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `test` | advanced |  | The split or splits of the reference to run on. |
| [`governor`](https://elkronos.github.io/harnessr/articles/runs.html#set-governor) | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `NULL` | basic |  | An hr_governor() the whole benchmark is held to, or NULL to take the limits from hr_options(). |
| `seed` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `1` | advanced |  | The seed of the arms’ private random stream. |
| `contrasts` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `NULL` | advanced |  | Pairs of arms to compare: a two-column character matrix of arm names, each row giving first minus second. |
| `B` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `2000` | advanced |  | Number of cluster bootstrap resamples, at least 100. |
| `conf` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `0.95` | basic |  | Confidence level of every interval. |
| `k` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `c(1, 3, 5)` | advanced |  | The values of k for pass^k. |
| `seed` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `1` | advanced |  | Seed of the private random stream the resamples are drawn from; the caller’s random state is left as it was. |
| `method` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `auto` | basic |  | “auto”, “bootstrap”, “cluster_t”, “bayes” or “exact”, as above. |
| `confirmatory` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `FALSE` | advanced |  | TRUE for a confirmatory report, which raises the default B to 5000 and refuses dev-split rows. |
| `auto_bootstrap_at` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `c(items = 300, clusters = 30)` | advanced |  | Under method = “auto”, the size at which the report switches from the cluster-robust t interval to the studentised cluster bootstrap: c(items = , clusters = ), both reached. |
| `min_runs` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `5` | advanced |  | The fewest runs for which the report gives intervals; below it the report is descriptive only. |
| `budget_stops` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `withhold` | advanced | untested | What the registered non-inferiority test does when a reportable run of an arm the registration names ended in a budget stop: “withhold” (the default, the test is not run), “drop_items” (it runs on the items none of those arms was stopped on, and only when the stops look like the budget running out) or “count_wrong” (the stops count as wrong, as elsewhere in the report). |
| `registered_items` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `require` | advanced | untested | What a report with a registration does when the table does not hold the items the registration was made for: “require” (the default) refuses it with hr_registration_mismatch, “note” reports it and says so in a note. |
| `mode` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `select` | basic |  | “select”, “grade” or “pairwise”. |
| `model` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | basic |  | The judge’s model; the client’s model when NULL. |
| `orders` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `2` | basic |  | Presentation orders. |
| [`governor`](https://elkronos.github.io/harnessr/articles/runs.html#set-governor) | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | advanced |  | Optional hr_governor() for the judge’s requests. |
| `draw_index` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `0` | advanced |  | Draw index passed to every request (see hr_call()). |
| `effort` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | advanced | untested | Reasoning effort for the judge’s requests, as in hr_call(); NULL (the default) sends none. |
| `recipes` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | `c("fast", "needle", "thorough")` | basic |  | A character vector of recipe names, or a list of gr_recipes. |
| `allow_duplicates` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | `FALSE` | advanced |  | Run duplicates anyway (useful at temperature \> 0 to measure variance). |
| `on_error` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | `continue` | advanced |  | “continue” keeps going and records the failure; “stop” aborts the whole comparison. |
| [`strata`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `NULL` | advanced | untested | NULL to stratify by difficulty, or each item’s stratum: a vector named by item, or one value per item in the order of unique(bench\$item). |
| [`n_strata`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `3` | advanced | untested | The number of difficulty strata, when strata is NULL: a whole number from 1 to 10, default 3. |
| [`n_check`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `10` | advanced | untested | The number of items every arm got wrong to sample for a hand check: a whole number, 0 or more, default 10. |
| [`held_out`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `TRUE` | advanced | untested | TRUE (the default) reads only the rows that count as evidence (reportable, so not the dev split); FALSE reads every row. |
| [`seed`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `1` | advanced | untested | The seed of the private random stream the sample is drawn with; the caller’s random state is left as it was. |
| [`parse`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-parse) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `exit` | basic | untested | How the step reads the result: “exit” or “testthat”. |
| [`timeout`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-timeout) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `60` | advanced | untested | Seconds the program may run before it is stopped, from 1 to 86400. |
| [`held`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-held) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `FALSE` | advanced | untested | Whether the result is kept from the steps after this one and left for the scorer. |
| [`expect_pass`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-expect-pass) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `NULL` | advanced | untested | The exact PASS count a testthat run must report to pass, or NULL for none. |

### Conversations

The arguments of
[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
[`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
and
[`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md):
the model and governor a conversation runs under, the label of its
requests, the tag each kind of turn gets, how old turns are masked or
summarised, the decisions ledger, and restarts. “Conversations” in
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
covers them.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `model` | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default) for the client’s model, or a model id every request of the conversation uses. |
| [`governor`](https://elkronos.github.io/harnessr/articles/runs.html#set-governor) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default), or an hr_governor() whose limits hold for the whole conversation. |
| `label` | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `conversation` | advanced | untested | The label of each request in the trace; “conversation” by default. |
| [`condense`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `none` | advanced | untested | How a request is built from the history: “none” (the default) sends the whole history, “mask” replaces old turns with ID stubs once the history passes mask_trigger, “summary” replaces segments of old turns with summaries once it passes summary_trigger, and “mask_then_summary” masks first and summarises what is still over. |
| [`mask_trigger`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.85` | advanced | untested | The share of the budget, above 0 and at most 1, that the history must pass before turns are masked; 0.85 by default. |
| [`mask_keep`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.5` | advanced | untested | The share of the budget, above 0 and at most mask_trigger, that masking brings the history down to; 0.5 by default. |
| [`mask_recent`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `4` | advanced | untested | How many of the newest turns are never masked, a whole number of 0 or more; 4 by default. |
| [`mask_tags`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `refetchable` | advanced | untested | The tags of the turns masking may replace: “refetchable” (the default), or c(“refetchable”, “verbatim”) to also leave out verbatim turns, each as a whole. |
| [`budget`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default) for the input room hr_budget() gives the conversation’s model, or a positive number of tokens. |
| [`ledger`](https://elkronos.github.io/harnessr/articles/context.html#set-ledger) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `FALSE` | advanced | untested | FALSE (the default), or TRUE to keep a decisions ledger and send it with each request. |
| [`ledger_propose`](https://elkronos.github.io/harnessr/articles/context.html#set-ledger) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `FALSE` | advanced | untested | FALSE (the default), or TRUE for hr_say() to ask the model for changes to the ledger after each reply, with hr_ledger_propose(). |
| [`restart_trigger`](https://elkronos.github.io/harnessr/articles/context.html#set-restart) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default) for no restart unless you call hr_restart(), or the share of the budget, above 0 and at most 1, a request must pass for hr_say() to restart first. |
| [`restart_chars`](https://elkronos.github.io/harnessr/articles/context.html#set-restart) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `8000` | advanced | untested | How many characters of your pinned turns a restart message may carry, a whole number of 0 or more; 8000 by default. |
| [`summary_model`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default), or the model id that writes the summaries, on summary_client or else on client. |
| [`summary_client`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default) for the conversation’s client, or another client that writes the summaries. |
| [`summary_effort`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default), or the reasoning effort of the summary requests, as hr_call() takes it. |
| [`summary_max_output`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default) for the client’s output cap, or the output cap of a summary request, a whole number of 1 or more. |
| [`summary_tags`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `refetchable` | advanced | untested | The tags of the turns summaries may fold: “refetchable” (the default), or c(“refetchable”, “verbatim”) to fold the model’s replies too. |
| [`summary_trigger`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.85` | advanced | untested | The share of the budget, above 0 and at most 1, that the history must pass before turns are summarised; 0.85 by default. |
| [`summary_keep`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.5` | advanced | untested | The share of the budget, above 0 and at most summary_trigger, that summaries bring the history down to; 0.5 by default. |
| [`summary_recent`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `4` | advanced | untested | How many of the newest turns are never summarised, a whole number of 0 or more; 4 by default. |
| [`summary_segment`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | advanced | untested | NULL (the default) to summarise each run of turns between two kept turns as one segment, or the most turns one summary may stand for, a whole number of 1 or more. |
| [`tag`](https://elkronos.github.io/harnessr/articles/context.html#set-turn-tags) | [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) | `pinned` | basic | untested | The user turn’s tag: “pinned” (the default), “verbatim” or “refetchable”. |
| [`reply_tag`](https://elkronos.github.io/harnessr/articles/context.html#set-turn-tags) | [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) | `verbatim` | advanced | untested | The reply’s tag: “verbatim” (the default), “pinned” or “refetchable”. |
| [`tag`](https://elkronos.github.io/harnessr/articles/context.html#set-turn-tags) | [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md) | `refetchable` | advanced | untested | The turn’s tag: “refetchable” (the default), “verbatim” or “pinned”. |

## Document settings

The document layer’s settings, in the order a run meets its stages. A
document run also reads the core options above: its requests are calls
like any other, under the same model, limits and token counter.

### Ingest

These settings control what comes out of a file: cleaning, OCR, the PDF
layout pass, and the floor on how much text must survive. The entries of
`cleaner_opts` and `layout_opts` appear under their parent’s name, as
`cleaner_opts.references_after`.
[`vignette("ingest")`](https://elkronos.github.io/harnessr/articles/ingest.md)
covers them.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| [`ocr`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `auto` | basic | untested | When to OCR a page: with no text layer, always, or never. |
| `hidden_text` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `off` | advanced | untested | Look for text a reader would not see: off, flag it, or drop it. |
| `layout` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `auto` | advanced | untested | How a PDF page’s text is put in reading order. |
| [`clean`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `standard` | basic | untested | A cleaning preset, or cleaner names. |
| [`ocr_lang`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `eng` | advanced | untested | Tesseract language code. |
| [`ocr_dpi`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `300` | advanced | cited | Render density for PDF OCR. |
| [`ocr_min_chars`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `40` | advanced | untested | A page with fewer characters is OCRed under ocr = ‘auto’. |
| `min_chars` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `20` | basic | untested | Refuse the document if less text than this survives. |
| `extractor` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `NULL` | advanced | untested | Force an extractor instead of choosing by file type. |
| `parallel` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `NULL` | advanced | untested | Parallelise page-level OCR. |
| [`cleaner_opts`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | [`list()`](https://rdrr.io/r/base/list.html) | advanced | untested | Extra options passed to individual cleaners. |
| `layout_opts` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | [`list()`](https://rdrr.io/r/base/list.html) | advanced | untested | Settings of the PDF running-head pass under layout = ‘auto’. |
| [`ocr_trigger`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `raw_text` | advanced | untested | Which text of a PDF page ocr_min_chars is counted on under ocr = ‘auto’. |
| [`ocr_confidence`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `FALSE` | advanced | untested | Record Tesseract’s confidence on a PDF page’s OCR blocks (a second pass). |
| [`cleaner_opts.references_after`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `0.4` | advanced | untested | For the references cleaner: the share of the text after which a References heading ends the text. |
| [`cleaner_opts.header_max_chars`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `80` | advanced | untested | For the headers_footers cleaner: the longest line that can be taken for a running head or foot. |
| [`cleaner_opts.header_min_repeats`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `3` | advanced | untested | For headers_footers: how many times a line must recur to be taken for a running head; values below 3 are read as 3. |
| `layout_opts.depth` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `2` | advanced | untested | Lines at each edge of a PDF page that are candidates for a running head or foot. |
| `layout_opts.share` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `0.4` | advanced | untested | The share of pages a line must recur on to be dropped as a running head or foot. |
| `layout_opts.min_pages` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `3` | advanced | untested | The fewest pages a document needs before any line is dropped, and the fewest a line must recur on. |
| `layout_opts.max_chars` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `200` | advanced | untested | The longest line, in characters, that can be a running head or foot. |
| `layout_opts.max_words` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `5` | advanced | untested | Above this many words, a numbered line must carry its number where a page number is set. |

### Segment

harnessr cuts the text into chunks with these settings.
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
covers them.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| [`context_source`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `metadata` | advanced | untested | For contextual: where the context line comes from. |
| [`max_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-max-tokens) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `1200` | basic | untested | Hard cap on chunk size, in tokens. |
| [`overlap_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-overlap) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `0` | basic | untested | Tokens of trailing context copied into the start of the next chunk. |
| [`min_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-packing) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `0` | advanced | untested | A smaller chunk is merged into the one before it. |
| [`method`](https://elkronos.github.io/harnessr/articles/segment.html#set-method) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `paragraph` | basic | untested | The segmentation strategy. |
| `separators` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `NULL` | advanced | untested | For recursive: the separator cascade, strongest first. |
| `prefix_section` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `TRUE` | advanced | untested | For structural: prepend the heading. |
| `semantic_window` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `2` | advanced | untested | For semantic: sentences embedded together. |
| `semantic_percentile` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `90` | advanced | untested | For semantic: how extreme a distance counts as a boundary. |
| [`proposition_batch_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `900` | advanced | untested | For proposition: the size of each batch sent to the model. |
| `parallel` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `NULL` | advanced | untested | Parallelise per-chunk model work. |
| [`context_reply_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `90` | advanced | untested | For contextual under llm: the output cap of each context-line request. |
| [`context_document_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `1500` | advanced | untested | For contextual under llm: how much of the document each request carries. |
| [`proposition_reply_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `2000` | advanced | untested | For proposition: the output cap of each batch’s request. |
| [`semantic_threshold`](https://elkronos.github.io/harnessr/articles/segment.html#set-semantic) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `percentile` | advanced | untested | For semantic: how the distances between windows are cut into boundaries. |
| [`table_packing`](https://elkronos.github.io/harnessr/articles/segment.html#set-tables) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `rows` | advanced | untested | For paragraph: how the rows of a table are packed into chunks. |
| [`proposition_check`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `count` | advanced | untested | For proposition: whether a proposition with no support in its batch is dropped. |
| [`proposition_context_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `0` | advanced | untested | For proposition: tokens of the batch before that each batch’s request carries. |
| [`packing`](https://elkronos.github.io/harnessr/articles/segment.html#set-packing) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `greedy` | advanced | untested | How units are packed into chunks under the cap. |
| [`runt_merge`](https://elkronos.github.io/harnessr/articles/segment.html#set-packing) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `backward` | advanced | untested | Which way a chunk under min_tokens is merged. |

### Read

With these settings you choose how the model reads the chunks. The stage
also holds the ones
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
adds for a folder.
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md)
covers them. `effort`, `effort_mode` and `context_policy` hand a read
the core’s effort and context rules, which
[`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)
and
[`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
explain.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `on_overflow` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `warn` | advanced | untested | For stuff: truncate with a warning, or stop, when the document does not fit. |
| [`context_order`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-order) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `relevance` | advanced | untested | Where the selected chunks sit in the prompt. |
| [`restate`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-order) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `auto` | advanced | untested | Whether to repeat the question before the excerpts as well as after. |
| [`premise`](https://elkronos.github.io/harnessr/articles/readers.html#set-premise) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | advanced | untested | Check the question’s assumptions against the document. |
| [`verify`](https://elkronos.github.io/harnessr/articles/readers.html#set-verify) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | basic | untested | Check the answer’s quotations against the chunks they cite. |
| [`effort`](https://elkronos.github.io/harnessr/articles/readers.html#set-effort) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | Reasoning effort, one level or a map named by call stem. |
| [`reader`](https://elkronos.github.io/harnessr/articles/readers.html#set-reader) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `map_reduce` | basic | untested | The reading strategy. |
| `model` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | basic | untested | Chat model id; NULL means the client’s. |
| `temperature` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | Sampling temperature. |
| `max_answer_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1500` | advanced | untested | Output cap for final answers and merges. |
| `max_chunk_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `700` | advanced | untested | Output cap for per-chunk calls. |
| `max_summary_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `500` | advanced | untested | Output cap for summarisation calls. |
| [`top_k`](https://elkronos.github.io/harnessr/articles/readers.html#set-top-k) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `6` | basic | untested | Chunks to use, for retrieve, rerank and iterative. |
| [`min_score`](https://elkronos.github.io/harnessr/articles/readers.html#set-top-k) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `-Inf` | advanced | untested | For retrieve: chunks scoring below this are dropped. |
| [`mmr`](https://elkronos.github.io/harnessr/articles/readers.html#set-mmr) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1` | advanced | untested | Relevance against diversity when selecting chunks; 1 is plain top-k. |
| [`rerank_candidates`](https://elkronos.github.io/harnessr/articles/readers.html#set-low-score) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `20` | advanced | untested | For rerank: how many chunks to score. |
| [`rerank_min_score`](https://elkronos.github.io/harnessr/articles/readers.html#set-low-score) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `4` | advanced | untested | For rerank: the score below which a chunk is discarded. |
| [`fan_in`](https://elkronos.github.io/harnessr/articles/readers.html#set-merge-levels) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `5` | advanced | untested | For hierarchical: summaries combined per call. |
| [`max_levels`](https://elkronos.github.io/harnessr/articles/readers.html#set-merge-levels) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `5` | advanced | untested | For hierarchical: the recursion depth cap. |
| `max_rounds` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `4` | advanced | untested | For iterative: retrieve-assess cycles. |
| `max_tool_steps` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `8` | advanced | untested | For agentic: the most model requests of its tool loop. |
| `preview_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1200` | advanced | untested | For preview: the cap on the outline the planner sees. |
| `members` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | For ensemble: the reader names to combine. |
| [`cite`](https://elkronos.github.io/harnessr/articles/readers.html#set-verify) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | basic | untested | Ask for chunk-level citations in the answer. |
| [`skim_model`](https://elkronos.github.io/harnessr/articles/readers.html#set-reader) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | An optional model for extraction, reranking and preview skims. |
| [`summary_model`](https://elkronos.github.io/harnessr/articles/readers.html#set-reader) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | A cheaper model for hierarchical’s summaries. |
| `parallel` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | Run per-chunk calls in parallel. |
| `delay_between_calls` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0` | advanced | untested | Seconds to sleep between sequential calls. |
| [`accept_near_verbatim`](https://elkronos.github.io/harnessr/articles/readers.html#set-verify) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | advanced | untested | Under verify, let a near-verbatim quotation stop the iterative reader. |
| [`max_merge_levels`](https://elkronos.github.io/harnessr/articles/readers.html#set-merge-levels) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `6` | advanced | untested | Most merge levels a reader runs before it returns its findings unmerged. |
| [`restate_tokens`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-order) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1200` | advanced | untested | Under restate = ‘auto’, the body length above which the question is repeated. |
| [`bm25_k1`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1.5` | advanced | cited | BM25 term-frequency saturation, for rerank’s prefilter and lexical retrieve. |
| [`bm25_b`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0.75` | advanced | cited | BM25 length normalisation, for rerank’s prefilter and lexical retrieve. |
| [`lexical_blend`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0.5` | advanced | untested | For retrieve on lexical embeddings: the weight of cosine against BM25. |
| [`unskip_k`](https://elkronos.github.io/harnessr/articles/readers.html#set-preview) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0` | advanced | untested | For preview: the sections that best match the question’s words, read even when the plan skips them. |
| [`reread_on`](https://elkronos.github.io/harnessr/articles/readers.html#set-preview) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `never` | advanced | untested | For preview: under “not_found”, an answer that found nothing reads the sections not read in full in one more request. |
| [`low_score`](https://elkronos.github.io/harnessr/articles/readers.html#set-low-score) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `not_found` | advanced | untested | For rerank: when every candidate scores below rerank_min_score, answer not found, or send the 5 best to the answer request. |
| [`fusion`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `default` | advanced | untested | For retrieve and iterative: how embedding similarity and BM25 are combined into one ranking. |
| [`rrf_k`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `60` | advanced | cited | Under fusion = ‘rrf’: the constant k in 1 / (k + rank). |
| [`answer_format`](https://elkronos.github.io/harnessr/articles/readers.html#set-answer-format) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `parsed` | advanced | untested | How answering requests report their outcome: parsed from free text, or in a JSON schema the request forces. |
| [`premise_verdict`](https://elkronos.github.io/harnessr/articles/readers.html#set-premise) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `sentence` | advanced | untested | Under premise = TRUE: the verdict as a sentence in the reply, or as schema fields with a quote that is checked against the excerpts. |
| `findings` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `text` | advanced | untested | What map_reduce’s map step returns: a free-text answer per chunk, or findings with a quote checked against the chunk and its chunk id. |
| [`auto_max_tokens`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | For recipe = “auto”: the longest document read whole. |
| [`auto_above`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `thorough` | advanced | untested | For recipe = “auto”: what reads a document above the cut-off. |
| [`embedder`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | The registered embedder; NULL means the session’s or the client’s. |
| [`context_policy`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-policy) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | advanced | untested | Which pieces of a request are never cut, which are cut first, and which part of a cut piece is kept. |
| [`refine_state`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-policy) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `draft` | advanced | untested | For refine: carry a rewritten draft down the document, or a numbered list of findings that each request adds to, replaces or drops from. |
| [`effort_mode`](https://elkronos.github.io/harnessr/articles/effort.html#set-effort-mode) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `static` | advanced | untested | Under “escalate”, every stage starts at `effort` (“low” when unset), and the next stage is sent at “high” when a trigger fires. |
| `recipe` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `thorough` | basic |  | One recipe, applied to every document. |
| `store` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `NULL` | basic |  | Optional directory. |
| `on_error` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `continue` | advanced |  | “continue” (default) records the failure and moves on; “stop” aborts. |
| `max_total_usd` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `NULL` | basic |  | Stop once the run has spent this much, in US dollars. |
| `max_total_calls` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `NULL` | advanced |  | Stop before a document once the run has made this many requests, marking the rest “skipped”, except any restored from store, which makes no request. |
| `keep_answers` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `TRUE` | advanced |  | Keep every gr_answer in the result. |
| `recursive` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `FALSE` | advanced |  | Descend into subdirectories when sources is a directory. |

### Screening

The arguments of these functions, which
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
covers:

- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md),
  which decides which documents a review reads.
- [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  and
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
  which measure the screening against a person.
- [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
  and
  [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md),
  the sample size and stopping tests.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `recipe` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `research` | basic |  | The ingest and segmentation to use. |
| `store` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | advanced |  | Optional directory. |
| `screen_tokens` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | basic | untested | Cap what the model is shown, in tokens, counted from the start of the document. |
| `on_error` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `continue` | advanced |  | “continue” (default) records the failure and moves on; “stop” aborts. |
| `max_total_usd` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | basic |  | Stop once the run has spent this much, in US dollars. |
| `max_total_calls` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | advanced |  | Stop before a document once the run has made this many requests, marking the rest “skipped”, except any restored from store, which makes no request. |
| `keep_answers` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `FALSE` | advanced |  | Keep the underlying gr_answer objects in \$answers. |
| `recursive` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `FALSE` | advanced |  | Descend into subdirectories when sources is a directory. |
| [`criteria_schema`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `decision` | advanced | untested | What each screening reply holds. |
| [`samples`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `1` | advanced | untested | How many times each document’s screening request is sent, from 1 to 20. |
| [`sample_rule`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `include_if_any` | advanced | untested | How draws are combined when samples is above 1. |
| [`sample_k`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | advanced | untested | Under sample_rule = “k_of_n”, how many draws must include a document for it to be included: a whole number from 1 to samples. |
| [`unclear`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `forward` | advanced | untested | What happens to a record left “unclear”. |
| [`second_model`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | advanced | untested | Under unclear = “second_model”, a list with model, the model’s id, and optionally client, an hr_client() for it (the screening’s own client otherwise). |
| [`stop_rule`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `advise` | advanced | untested | “advise” (the default) screens every source; run gr_stop_test() yourself to see whether it could have stopped. |
| [`stop_target`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `0.95` | advanced | untested | Under stop_rule = “act”, the target recall and the alpha of gr_stop_test(). |
| [`stop_alpha`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `0.05` | advanced | untested | Under stop_rule = “act”, the target recall and the alpha of gr_stop_test(). |
| [`screen_on`](https://elkronos.github.io/harnessr/articles/review.html#screening-abstracts) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `documents` | advanced | untested | “documents” (the default) screens the opening of each document. |
| [`concurrent`](https://elkronos.github.io/harnessr/articles/review.html#screening-concurrent) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `1` | advanced | untested | How many documents may have a request in flight at once, from 1 (the default) to 32. |
| `n` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `50` | basic |  | How many to draw: a whole number of at least 1. |
| `of` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `excluded` | basic |  | Which rows to sample from: “excluded”, “kept” (include and unclear), “all”, or “stacked” (every kept record and a sample of the excluded ones). |
| `seed` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `NULL` | advanced |  | A seed for the draw, so it is reproducible: the sample is drawn after set.seed(seed) with R’s default generators, whatever RNGkind() your session has, and its random number stream is put back afterwards. |
| `blind` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `TRUE` | advanced |  | Leave the model’s decision and reason out of the file. |
| `frame` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `NULL` | advanced |  | The same as of, under the name gr_screen_sample_size() uses. |
| `reviewers` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `1` | advanced |  | How many people will judge each record. |
| `positive` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `include` | advanced |  | Which human decision counts as eligible: “include” or “exclude”. |
| `min_positives` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `10` | advanced |  | For an “all” sample: below this many eligible studies the sensitivity estimate is reported but marked inadequate. |
| `of` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `NULL` | advanced |  | Which part of the screening run the reference was drawn from: “excluded”, “kept”, “all” or “stacked”; anything else is an error. |
| [`recall_target`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `0.95` | basic | untested | The recall the screener should reach, strictly between 0 and 1. |
| [`conf`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `0.95` | basic | untested | Confidence level of the recall and loss bounds. |
| `max_lost` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `NULL` | advanced |  | Optional: the most eligible records the screener may have excluded. |
| [`max_width`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `0.1` | advanced | untested | For a sample of one stratum: the widest interval, as a proportion, its headline rate may have for the sample to be adequate. |
| [`recall_target`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `0.95` | basic | untested | The recall to show, strictly between 0 and 1. |
| [`conf`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `0.95` | basic | untested | Confidence level of the one-sided bound. |
| `prevalence` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `NULL` | basic |  | Expected share of eligible records among those drawn, for frame = “all”: turns the eligible records needed into records to draw. |
| `frame` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `all` | advanced |  | “all”, “excluded” or “stacked”, as in gr_reference(). |
| `max_lost` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `NULL` | advanced |  | For “excluded” and “stacked”: the most eligible records the screener may have excluded while still meeting the target. |
| `frame_n` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `NULL` | advanced |  | Number of records in the frame sampled: the excluded records for “excluded” and “stacked”, everything screened for “all”, where with prevalence it caps the draw at the whole frame. |
| `target` | [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) | `0.95` | basic |  | Recall level, strictly between 0 and 1. |
| `alpha` | [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) | `0.05` | advanced |  | Significance level, strictly between 0 and 1. |
| `n_total` | [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) | `NULL` | advanced |  | Total number of records, screened or not. |

### Extraction

The arguments of
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
The recipe settings you pass to it in `...` are the ingest and segment
settings above.

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `recipe` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `research` | basic |  | The ingest and segmentation to use. |
| `store` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `NULL` | advanced |  | Optional directory. |
| [`resolve`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `first` | basic | untested | What to do when two parts of one document give different values for the same field. |
| [`require_quote`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | basic | untested | Discard any value that is not verified: one with no quote, a quote that is not verbatim in the chunk it cited, or a quote that does not state the value (see “Verifying it” below). |
| `on_error` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `continue` | advanced |  | “continue” (default) records the failure and moves on; “stop” aborts. |
| `max_total_usd` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `NULL` | advanced |  | Stop once the run has spent this much, in US dollars. |
| `max_total_calls` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `NULL` | advanced |  | Stop before a document once the run has made this many requests, marking the rest “skipped”, except any restored from store, which makes no request. |
| `keep_answers` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | advanced |  | Keep the underlying gr_answer objects in \$answers. |
| `recursive` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | advanced |  | Descend into subdirectories when sources is a directory. |
| [`agreement_columns`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | advanced | untested | Add two columns per field to table, after the field columns: \<field\>\_agreement, how many of the chunks that reported the field give its most common value, of all that reported it (“2/3”), and \<field\>\_conflict, TRUE when they gave more than one value. |
| [`require_sign`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | advanced | untested | Treat a number as not verified when its quote gives it with the other sign only, such as 0.41 for a quoted “-0.41”. |

### Synthesis

The arguments of
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
[`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).

| setting | where | default | tier | status | description |
|:---|:---|:---|:---|:---|:---|
| `model` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `NULL` | basic |  | Passed to the model call. |
| `temperature` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `NULL` | advanced |  | Passed to the model call. |
| `max_claim_tokens` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `1600` | advanced |  | Passed to the model call. |
| `include_unclear` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `FALSE` | advanced |  | Keep rows with nothing extracted. |
| `effort` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `NULL` | advanced |  | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). |
| [`unverified`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `exclude` | advanced | untested | What the claims prompt does with an extracted value whose quote did not verify, or that came with no quote (see gr_extract(), “Verifying it”). |
| `model` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | advanced |  | Passed to the model call. |
| `temperature` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | advanced |  | Passed to the model call. |
| `max_sections` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `6` | basic |  | Upper bound on sections, before the closing one: one number, at least 1. |
| `closing` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `What is missing` | advanced |  | The heading of the closing section, which receives gap claims and anything unplaced. |
| `max_outline_tokens` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | advanced |  | The reply limit for the outline call. |
| `effort` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | advanced |  | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). |
| `alternatives` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `1` | advanced |  | How many outlines to ask for, from 1 to 10. |
| [`choice`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `first` | advanced | untested | Which outline comes back when there are alternatives. |
| `max_cells` | [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md) | `40` | advanced |  | Cap on reported empty combinations, which grow as the product of two fields’ sizes. |
| `min_reported` | [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md) | `0.5` | advanced |  | A field missing for more than this fraction of studies is reported as not reported. |
| `model` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | basic |  | Overrides for the writing calls. |
| `max_section_tokens` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `1200` | advanced |  | Overrides for the writing calls. |
| `temperature` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | advanced |  | Overrides for the writing calls. |
| `include_unclear` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `FALSE` | advanced |  | Write from rows whose extraction was incomplete. |
| `cite_style` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `auto` | basic |  | How citations appear in the finished prose. |
| `style` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | advanced |  | A register instruction appended to the writing prompts, such as “formal academic; hedge claims; past tense for findings”. |
| [`coherence`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `FALSE` | basic | untested | Revision passes over the finished draft: TRUE for all three, FALSE for none, or any of “structure” (reorder and merge), “cut” (remove repetition) and “register” (polish sentences) by name. |
| `references` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `TRUE` | advanced |  | Append a \## References section built from the studies the finished text cites. |
| `effort` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | advanced |  | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). |
| [`coherence_rounds`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `1` | advanced | untested | How many rounds each coherence pass may run: each round revises the text the round before it kept, and the pass stops at the first round that is discarded or changes nothing. |
| [`figure_bands`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `c(about = 0.1, over = 0.25, under = 0.25)` | advanced | untested | How near a value a qualified figure must be to count as found in the check of figures (see “Figures”): a named numeric vector of about (the share either way that “about 1,200” covers), over (the share above that “more than 1,000” covers) and under (the share below that “fewer than 1,000” covers). |
| [`prominence`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `c(top = 1/3, middle = 1/3)` | advanced | untested | How much of the writing prompt’s sentence budget each claim of a section gets, by rank: c(top = , middle = ). |
| `study_weights` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | advanced |  | How much each study counts when claims are ranked, among claims whose sign tests tie (and so which tier each claim gets, see prominence): NULL (the default) for the package’s weight, 0.5 + 0.5 \* size + 0.5 \* filled, where size is log1p(n) over its largest value (the mean of the known ones when n is missing) and filled the share of a row’s filled cells whose quotations verified (0.5 when unknown). |
| [`revision_check`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `lexicon` | advanced | untested | What checks a kept revision pass beyond the citation, figure and length checks. |
| [`context_policy`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis-context) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | advanced | untested | NULL (the default), or an hr_context_policy() (or a named list of its arguments) for what the write-up cuts when its text does not fit: the gaps, and batch drafts too long for a merge. |
| [`context_order`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis-context) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `relevance` | advanced | untested | Where a section’s claims sit in its prompt, with claims: “relevance” (the default) in their rank; “document” by claim number; “edges” with the highest ranked at the start and the next at the end, the lowest in the middle. |

## Coding-agent run settings

A coding-agent run reads its settings from a run configuration,
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md),
not from
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).
Printing one lists every setting with its current value and evidence
label. Settings the evidence backs come first; the provisional ones
follow under “guesses, to calibrate”.

``` r

hr_config()
#> <hr_config 0.3> profile laptop, hash b48b755a34b8
#> Modules on: tests (verifier); clear_tool_outputs (context_strategy); bash, create, edit, run_tests, search, view (tool); react_min (loop)
#> Settings with evidence:
#>   model.actor                    NULL                   inferred
#>   model.summarizer               NULL                   inferred
#>   model.effort                   provider_default       inferred
#>   model.thinking                 auto                   inferred
#>   model.thinking_history         keep                   inferred
#>   model.initial_output_tokens    NULL                   practice
#>   loop.kind                      react_min              inferred
#>   loop.max_tool_retries          3                      inferred
#>   tools.catalog                  bash_plus_atomic       inferred
#>   tools.output_tokens            2000                   tested
#>   context.strategy               clear_tool_outputs     inferred
#>   context.restate_constraints    TRUE                   inferred
#>   verifier.kind                  tests                  inferred
#>   verifier.extra                                        inferred
#>   verifier.baseline              FALSE                  inferred
#>   repair.rounds                  3                      inferred
#>   repair.keep_best               TRUE                   inferred
#>   guards.near_budget_fraction    0.9                    practice
#>   guards.continue_truncated      TRUE                   inferred
#>   guards.max_continuations       2                      practice
#>   guards.empty_patch             TRUE                   practice
#>   safety.sandbox                 auto                   inferred
#>   safety.command_allowlist       FALSE                  inferred
#>   safety.network                 FALSE                  inferred
#>   safety.unattended              FALSE                  inferred
#>   safety.mask_secrets            TRUE                   inferred
#>   safety.secret_guard            TRUE                   inferred
#>   safety.apply_patch             FALSE                  practice
#>   objective.goal                 quality                inferred
#>   controller.mode                off                    inferred
#>   oversight.on_underspecified    none                   inferred
#>   oversight.self_confidence      FALSE                  inferred
#>   instructions.files             AGENTS.md, CLAUDE.md   inferred
#>   knowledge.sources                                     inferred
#>   scratch.file                   NULL                   inferred
#>   instructions.precedence        none                   inferred
#>   params.model_may_set           FALSE                  inferred
#> Settings that are guesses, to calibrate:
#>   loop.trace_save                throttled              guess
#>   loop.auto_resume               0                      guess
#>   tools.omit                                            guess
#>   tools.extra                                           guess
#>   tools.test_filter              FALSE                  guess
#>   tools.view_unchanged           FALSE                  guess
#>   tools.feedback_tokens          500                    guess
#>   tools.search_max_hits          100                    guess
#>   tools.timeout_s                300                    guess
#>   context.trigger_fraction       0.7                    guess
#>   context.max_tokens             240000                 guess
#>   context.keep_fraction          0.5                    guess
#>   context.keep_recent            4                      guess
#>   context.keep_steps             0                      guess
#>   context.summary_max_tokens     NULL                   guess
#>   context.summary_effort         provider_default       guess
#>   context.restate_task           TRUE                   guess
#>   prompts.set                    2026-12.2              guess
#>   repair.policy                  fixed                  guess
#>   repair.patience                0                      guess
#>   repair.proposals               FALSE                  guess
#>   repair.strategy                continue               guess
#>   repair.best_by                 passed                 guess
#>   guards.repeat_threshold        3                      guess
#>   budget.max_steps               100                    guess
#>   budget.max_usd                 3                      guess
#>   budget.max_wall_clock_s        1800                   guess
#>   budget.max_calls               120                    guess
#>   budget.max_tokens              2e+06                  guess
#>   transport.max_retries          NULL                   guess
#>   transport.timeout_s            NULL                   guess
#>   transport.cache_ttl            client                 guess
#>   transport.cache_marks          client                 guess
#>   safety.sandbox_image           NULL                   guess
#>   safety.sandbox_memory          4                      guess
#>   safety.sandbox_cpus            Inf                    guess
#>   safety.allowlist_only                                 guess
#>   safety.new_tests               FALSE                  guess
#>   safety.ignored_files           include                guess
#>   safety.data_framing            FALSE                  guess
#>   safety.max_denials             5                      guess
#>   objective.max_quality_loss     0.02                   guess
#>   controller.rules                                      guess
#>   knowledge.max_tokens           4000                   guess
#>   improve.mode                   off                    guess
#>   improve.propose_tools          FALSE                  guess
#>   instructions.max_tokens        4000                   guess
#>   params.model_bounds                                   guess
```

The print gives no description. The part of a name before the dot is its
group, and each group has a guide section that explains it:

| Group | What it sets | Explained in |
|----|----|----|
| `model.*` | The model that runs the loop, the model that writes summaries, reasoning effort and thinking. | “Running with a real model” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md); [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md) |
| `loop.*` | The control loop, how many malformed tool calls in a row stop a run, how often the trace is saved, and whether a run resumes by itself after an error. | “Guards and caps”, “The run folder” and “Stopping, resuming and replaying” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `tools.*` | The tools the model may call, extra registered tools, how much of a tool’s output and of the test feedback stays inline, and the time one call may take. | “Tools and the policy” and “The run folder” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md); [“Sandboxes”](https://elkronos.github.io/harnessr/articles/agent-safety.html#sandboxes) in [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md) |
| `context.*` | How old context is cut when the window fills, when, how much is kept, how long a summary may be, and whether constraints are restated afterwards. | [“Context strategies”](https://elkronos.github.io/harnessr/articles/context.html#strategies) in [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md); “Another context strategy, offline” in [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) |
| `verifier.*`, `repair.*` | What accepts a result, a verifier of your own beside the tests, whether the deciding tests run once before the model starts, the repair rounds after a failed test run, and whether a repair continues or starts over. | “The test gate and repair rounds”, “Starting a repair over” and “A verifier of your own” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `guards.*` | Warnings and stops for repeated calls, a nearly spent cap, a reply cut at the output cap and a finish with no change. | “Guards and caps” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `prompts.set` | The wording a run sends: the system prompt’s opening, its nudges and the summary instructions. | [`?ag_prompt_set`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md) |
| `transport.*` | Retries, the time one request may take, and the prompt cache. Each leaves the client as it is unless set. | [`?hr_client`](https://elkronos.github.io/harnessr/reference/hr_client.md); [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `budget.*` | The caps on one run: steps, US dollars, seconds, model calls and tokens. | [“Caps”](https://elkronos.github.io/harnessr/articles/configuration.html#caps) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `safety.*` | The sandbox with its image and size, the command policy and its allowlist, the network, secrets, denials, tests the model may add, and whether a passed patch is applied to your tree. | [“The policy”](https://elkronos.github.io/harnessr/articles/agent-safety.html#policy), [“Sandboxes”](https://elkronos.github.io/harnessr/articles/agent-safety.html#sandboxes) and [“Secrets”](https://elkronos.github.io/harnessr/articles/agent-safety.html#secrets) in [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md); [“Who may change a setting”](https://elkronos.github.io/harnessr/articles/configuration.html#who-sets-what) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `objective.*`, `controller.*` | What a run optimises, and rules that pick a registered profile by task family. | [“Objectives and measured profiles”](https://elkronos.github.io/harnessr/articles/configuration.html#objectives) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `oversight.*` | What the model is told to do with a task that leaves things open, and whether it states its confidence. | “Assumptions, questions and stated confidence” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `instructions.*`, `knowledge.*`, `scratch.file` | The instruction files read from the repository, curated reference material offered read-only, and a notes file. | [`?hr_instructions`](https://elkronos.github.io/harnessr/reference/hr_instructions.md) for the instruction files; [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `improve.*` | What the drift monitor does with a run log, and whether a tool may be drafted for review. | [“Self-improvement settings”](https://elkronos.github.io/harnessr/articles/configuration.html#improve) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `params.*` | Whether a model may change a setting during a run, and within which bounds. | [“Settings a model may change”](https://elkronos.github.io/harnessr/articles/configuration.html#model-set) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |

To see which modules a configuration switches on, read the “Modules on”
line of the print; “What did each module change?” in
[`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md)
shows whether they fired in a run.

The caps above apply under every profile. `"laptop"` and `"automated"`
use the values as listed; `"automated"` marks the run as one nobody
watches, so no person is asked and a tighten-only setting may only be
made stricter. `"scale"` is automated too, and changes one value:

``` r

hr_config_profile("scale")
#> $safety.sandbox
#> [1] "container"
```

[`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
covers who may change each setting, the caps and how to switch one off
on purpose, and
[`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
shows a run.

## Building blocks

Some document settings choose a module from a registry: `extractor`,
`clean`, `method`, `reader`, `hr_options(embedder = )`, and the recipe
you give
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md).
The tables below show the registries as installed, so a module you
register with
[`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md)
or another `gr_register_*()` function
([`vignette("extending")`](https://elkronos.github.io/harnessr/articles/extending.md))
appears in them too.

### Extractors

An extractor turns one kind of file into text. harnessr picks it by the
file’s extension unless you name one with `extractor`.

``` r

knitr::kable(gr_extractors()[, c("name", "extensions", "needs", "description")])
```

|  | name | extensions | needs | description |
|:---|:---|:---|:---|:---|
| txt | txt | txt, text, log, csv, tsv |  | Plain text, including delimited files |
| md | md | md, markdown, rmd, qmd |  | Markdown, keeping heading structure |
| html | html | html, htm, xhtml | xml2 | HTML via xml2, keeping heading structure |
| pdf | pdf | pdf | pdftools | PDF with per-page OCR fallback and page provenance |
| docx | docx | docx, dotx | xml2 | Word: headings, tables by row, footnotes and endnotes; OCRs embedded images |
| image | image | png, jpg, jpeg, tif, tiff, bmp, gif | tesseract | Image OCR |

### Cleaners and presets

A cleaner removes one kind of noise from the text. Cleaners marked
`default_on` run unless the preset or list you give leaves them out.
`early` cleaners run before `late` ones, whatever order you name them
in.

``` r

knitr::kable(gr_cleaners()[, c("name", "stage", "default_on", "description")])
```

| name | stage | default_on | description |
|:---|:---|:---|:---|
| captions | early | FALSE | Drop figure/table caption lines: ‘Table 2.’, ‘Figure 3:’, ‘Fig. 3 \|’, ‘Table 2 Baseline …’ or the label alone, not ‘Table 2 shows …’ (OFF by default: a caption can be the only statement of a result) |
| emails | early | FALSE | Remove email addresses |
| headers_footers | early | FALSE | Drop running heads and feet: short lines repeated at the top or bottom of many pages, or at the edge of blocks of two or more lines where pages are not known (cleaner_opts\$header_no_pages) |
| hyphenation | early | TRUE | Rejoin words split across line breaks by PDF layout (‘mito-’, ‘LIA-’ in capitals); a compound the document writes with its hyphen elsewhere (‘follow-up’) keeps it; number ranges (‘18-’) and compounds (‘Anglo-’) are left alone |
| page_numbers | early | TRUE | Drop decorated page-number lines (‘Page 4’, ‘- 12 -’, ‘\[12\]’, and ‘12.’ at the top or bottom of a known page unless the line before runs on into it); bare numbers are kept |
| references | early | FALSE | Drop a trailing bibliography, from a References/Bibliography heading to the end; in a Markdown file a line indented 4 or more spaces is code, not a heading |
| urls | early | FALSE | Remove URLs (OFF by default: URLs are often the answer) |
| ascii_only | late | FALSE | Transliterate to ASCII (drops accents and non-Latin scripts) |
| collapse_whitespace | late | TRUE | Collapse runs of spaces/tabs and 2+ consecutive blank lines, and trim block edges; preserves paragraph breaks |
| control_chars | late | TRUE | Strip control and zero-width characters that survive PDF extraction |
| ligatures | late | TRUE | Expand typographic ligatures and straighten smart quotes; en and em dashes are kept |
| lowercase | late | FALSE | Lowercase everything (loses proper-noun and acronym signal) |
| remove_numbers | late | FALSE | Replace every digit with a space. OFF by default: this makes figures, dates and percentages unanswerable |
| remove_punctuation | late | FALSE | Replace punctuation with spaces. OFF by default: destroys sentence boundaries |

A preset is a named list of cleaners. This table shows the steps each
preset runs, read from what it did to the example report:

``` r

presets <- c("none", "minimal", "standard", "academic", "scan", "legacy")
knitr::kable(data.frame(preset = presets, cleaners = vapply(presets, function(p) {
  steps <- names(gr_ingest(gr_example(), gr_ingest_spec(clean = p))$stats$clean_log)
  if (length(steps)) paste(steps, collapse = ", ") else "(none)"
}, character(1)), row.names = NULL))
```

| preset | cleaners |
|:---|:---|
| none | (none) |
| minimal | control_chars, collapse_whitespace |
| standard | page_numbers, hyphenation, control_chars, ligatures, collapse_whitespace |
| academic | page_numbers, captions, references, hyphenation, control_chars, ligatures, collapse_whitespace |
| scan | page_numbers, headers_footers, hyphenation, control_chars, ligatures, collapse_whitespace |
| legacy | page_numbers, captions, urls, emails, references, remove_numbers, collapse_whitespace |

### Segmenters

A segmenter decides where chunks are cut. `cost` says what it spends:
`free`, `embedding` for one embedding pass, or `llm` for model requests.

``` r

knitr::kable(gr_segmenters()[, c("name", "cost", "needs_client", "description")])
```

| name | cost | needs_client | description |
|:---|:---|:---|:---|
| contextual | free | FALSE | Paragraph chunks prefixed with where they sit; context_source=‘llm’ writes it per chunk, one request each (calls_max = chunks). |
| fixed | free | FALSE | Uniform token windows, ignoring structure. The control condition. |
| page | free | FALSE | One chunk per page. For forms, invoices and scanned records. |
| paragraph | free | FALSE | Greedy packing of the author’s paragraphs up to the cap. |
| proposition | llm | TRUE | Rewrite into standalone factual statements. Expensive; best for dense factual recall. |
| recursive | free | FALSE | Cascade through separators, using the strongest one that fits. |
| semantic | embedding | TRUE | Cut where consecutive embeddings diverge most. One embedding pass. |
| sentence | free | FALSE | Sentence-boundary packing; tighter, more chunks, cleaner edges. |
| structural | free | FALSE | Never merge across headings; each chunk keeps its section title. |

### Readers

A reader decides how the chunks reach the model. `signature` records
which chunks it sends, how many requests it makes, and how information
passes between them. `cost_calls` is the number of requests.

``` r

knitr::kable(gr_readers()[, c("name", "signature", "cost_calls", "description")])
```

| name | signature | cost_calls | description |
|:---|:---|:---|:---|
| agentic | tools\|steps\|forward | up to max_tool_steps | The model reads the document with tools: it searches the chunks, reads the ones it chooses, and answers. Untested; off unless chosen. |
| ensemble | ensemble\|sum+1\|none | sum of members + 1 | Run several distinct readers and adjudicate. Members must have different signatures. |
| extract | all\|N+conflicts\|none | N (+1 per conflict with resolve = ‘model’) | Fill a typed schema from every chunk, then reconcile. Needs `fields`. |
| hierarchical | all\|N+tree+1\|tree | N + fan-in levels + 1 | Recursively summarise until the summaries fit, then answer. Truly recursive. |
| iterative | topk\|rounds\*2\|forward | up to 2 x max_rounds | Agentic loop: the model names what it still needs and that drives the next retrieval. |
| map_reduce | all\|N+logN\|tree | N + merges | Answer each chunk independently, then tree-reduce. Parallel, order-independent. |
| preview | planned\|1+s+1\|none | 1 + skimmed sections + 1 | Plan from an outline first, then read only what the plan says to. Sections it skips are named. |
| refine | all\|N\|forward | N | Sequential draft-and-revise down the document. Order matters; not parallelisable. |
| rerank | topk\|m+1\|none | m + 1 | BM25 prefilter, then the model scores candidates, then answer from the winners. |
| retrieve | topk\|1\|none | 1 + embeddings | Embed, rank by cosine similarity, answer from the top k. Cost independent of length. |
| screen | head\|1\|none | 1 | Decide whether one document meets a review’s criteria, from its opening. Needs `include`/`exclude`. |
| skim | all\|N+1\|none | N + 1 | Extract verbatim evidence per chunk, then answer once from the evidence. |
| stuff | all\|1\|none | 1 | Whole document in one prompt. The baseline; errors or truncates if it does not fit. |

### Embedders

An embedder turns text into vectors for the `retrieve` and `iterative`
readers and the `semantic` segmenter. A deterministic embedder gives the
same vectors every run, which a replay needs.

``` r

knitr::kable(gr_embedders()[, c("name", "deterministic", "description")])
```

| name | deterministic | description |
|:---|:---|:---|
| api | FALSE | Embeddings endpoint on the client’s base URL |
| lexical | TRUE | Hashed bag-of-words; free, offline, word overlap not meaning |

### Recipes

A recipe names an ingestion, a segmentation and a reader, with their
settings. The table shows the values each built-in recipe sets, and you
can override any of them by name.

``` r

knitr::kable(do.call(rbind, lapply(names(gr_recipes()), function(n) {
  r <- gr_recipes(n)
  data.frame(recipe = n, clean = paste(r$ingest$clean, collapse = ", "),
             method = r$segment$method, max_tokens = r$segment$max_tokens,
             overlap_tokens = r$segment$overlap_tokens, reader = r$read$reader,
             top_k = r$read$top_k)
})))
```

| recipe    | clean    | method     | max_tokens | overlap_tokens | reader       | top_k |
|:----------|:---------|:-----------|-----------:|---------------:|:-------------|------:|
| fast      | standard | paragraph  |       4000 |              0 | stuff        |     6 |
| precise   | standard | sentence   |        600 |             60 | skim         |     6 |
| needle    | standard | semantic   |        500 |             50 | retrieve     |     8 |
| thorough  | standard | paragraph  |       1200 |            120 | map_reduce   |     6 |
| survey    | standard | structural |       1500 |              0 | hierarchical |     6 |
| narrative | standard | paragraph  |       1500 |              0 | refine       |     6 |
| scanned   | scan     | page       |       2000 |              0 | rerank       |     6 |
| research  | academic | structural |        900 |             90 | iterative    |     5 |
| consensus | standard | recursive  |       1000 |            100 | ensemble     |     6 |
| legacy    | legacy   | paragraph  |       3000 |              0 | map_reduce   |     6 |

## Next

- [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md):
  the basic settings of each stage, and when to change each.
- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  what a call does with the options above.
- [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md):
  how to test a setting on a reference with dev and test splits, and
  read the result with intervals.
- [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md):
  the coding agent’s run settings, profiles and caps.
- [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
  what a run did with its settings, what it cost and why it failed.
- [`?gr_settings_table`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md):
  how the table is built, and its columns.
