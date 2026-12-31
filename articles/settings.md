# Settings reference

This page lists every setting in harnessr: the core’s first, then the
document layer’s, stage by stage, then the coding agent’s run settings,
and last the building blocks the document settings choose between.
harnessr builds the tables from
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md),
[`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
and the registries at knit time, so they match the installed code. The
short table in “Settings to try first” is written by hand.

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
#>   evaluate           25    10
#>   conversation       24     1
#>   ingest             19     3
#>   segment            17     3
#>   read               47     8
#>   screen             31    11
#>   extract             8     3
#>   synthesise         28     5
```

## Reading the tables

Each row is one setting, and these columns describe it:

- `where`: the function that takes the setting.
- `default`: the value used when you give none. A default of `NULL`
  means the function picks the value, and that is not always “off”: for
  `max_total_usd` it is a limit of 25 US dollars for the whole run, and
  `Inf` switches the limit off. A string appears without quotes, a set
  of choices shows its first choice, and anything else appears as R
  code.
- `tier`: `basic` for the few settings most runs change, `advanced` for
  the rest.
- `status`: where the default came from. `measured` means someone
  measured how the default does on labelled data, `cited` means a
  published source gives it, and `untested` means no measurement or
  published source backs it. A blank means nothing is declared, as for
  switches, limits and most function arguments.

A table wider than the page scrolls sideways to its last columns, `tier`
and `status`.

[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
also returns the `source` behind each status. For the full help, see
[`?gr_read_spec`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`?gr_segment_spec`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md),
[`?gr_ingest_spec`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md)
and
[`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md).

## Settings to try first

Most runs change a few settings, and
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
marks those `basic`. The table below lists the basic settings to try
first, with their defaults and when to change each:

| stage | setting (default) | change it when |
|----|----|----|
| ingest | `clean` (`"standard"`) | the text carries captions, a reference list or running heads you do not want read (`"academic"`, `"scan"`), or a cleaner removed something you need |
| ingest | `ocr` (`"auto"`) | scanned pages that carry a printed header or stamp of 40 or more characters come back holding only that text (`"always"`), or pages of figures in a born-digital file are read by OCR for nothing (`"never"`) |
| ingest | `min_chars` (20) | short documents are refused that should be read, or near-empty extractions get through |
| segment | `method` (`"paragraph"`) | the document has headings to cut at (`"structural"`), pages that stand alone (`"page"`), or no paragraph breaks (`"sentence"`) |
| segment | `max_tokens` (1200) | a reader that sends every chunk makes too many requests (raise it), or one that picks a few sends too much text around the answer (lower it) |
| segment | `overlap_tokens` (0) | answers fall across the cut between two chunks |
| read | `reader` (`"map_reduce"`) | the question is one fact in a long document (`"retrieve"`), or needs exact quotations (`"skim"`); see “Choosing a recipe” in [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md) |
| read | `model` (the client’s) | a cheaper model answers as well on your documents, or a stronger one is needed |
| read | `top_k` (6) | the chunk with the answer is not among those sent (raise it), or the prompt carries many unrelated chunks (lower it) |
| read | `cite` (`FALSE`) | you need to trace each statement to a chunk and a page |
| read | `verify` (`FALSE`) | you will act on quotations without reading the source |
| read | `recipe` (`"thorough"`), `store` (none) and `max_total_usd` (25 US dollars for the whole run) of [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | a folder needs another recipe, a run is long enough to be interrupted, or the run should be allowed to spend more or less in all |
| screen | `screen_tokens` of [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) (all that fits) | the deciding sentence lies past the cap |
| screen | `recall_target` and `conf` (0.95 each), `n` and `of` of [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | your protocol promises a different recall, or the sample is too small to show it |
| extract | `resolve` (`"first"`) | chunks of one document disagree and the later value is the right one |
| extract | `require_quote` (`FALSE`) | the protocol says no quote, no datum |
| synthesise | `coherence` (`FALSE`) | the sections read as separate pieces, with terms that drift and studies introduced twice |
| synthesise | `cite_style` (`"auto"`) | the review needs numbered citations or plain markers |
| evaluate | `runs` (5) of [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | the report’s notes ask for 10 |
| evaluate | `governor` of [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) (the options’ limits) | always, for a benchmark: size it for arms x items x runs x requests per run |
| options | `max_cost_usd` (5) and `max_calls` (400) | a run is stopped that should finish, or you want a mistake to stop sooner |
| options | `cache_dir` (a temporary directory) | a long run should be paid for once and survive the session |

Most of these defaults are provisional; see “Where defaults come from”
below. The spending limits are the exception: they are safety rules and
stay on.

## Where defaults come from

Every default on this page is the value the installed code uses. Two
sets of labels say how firm a default is.

The `status` column of the core and document tables has three values:
`measured` (the default was measured on labelled data; the `source`
column of
[`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
says what was measured and whether the value was tuned), `cited` (a
published source or a design rule gives it) and `untested` (a starting
value nobody has compared with the alternatives yet). Where the column
is blank, nothing is declared about the default.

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
Ingest, segment and read settings go in a spec (`top_k = 4` in
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)),
in a recipe, or by name to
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
  # Two bare dollar signs would turn all between them into a formula.
  dollar <- function(x) gsub("`[^`]*`(*SKIP)(*FAIL)|[$]", "\\\\$", x, perl = TRUE)
  name <- ifelse(is.na(s$guide), paste0("`", s$name, "`"),
                 sprintf("[`%s`](%s.html#%s)", s$name, sub("#.*", "", s$guide),
                         sub(".*#", "", s$guide)))
  table <- knitr::kable(data.frame(setting = name, where = paste0("`", s$where, "`"),
                                   default = paste0("`", esc(s$default), "`"),
                                   description = dollar(lt(esc(s$description))),
                                   tier = s$tier, status = esc(s$status)),
                        format = "pipe", row.names = FALSE)
  # The website's style sheet sizes the columns by this class.
  knitr::asis_output(paste(c("::: {.settings-table}", table, ":::", ""), collapse = "\n"))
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

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `verbose` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | Print a line for each ingest, segment and read stage. | basic |  |
| [`tokenizer`](https://elkronos.github.io/harnessr/articles/models.html#set-tokenizer) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `heuristic` | Token counter: “heuristic” (conservative, no dependencies), “words”, “chars”, “tiktoken” (needs reticulate), or a name registered via hr_set_tokenizer(). | advanced |  |
| [`model`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `gpt-5.6-terra` | Default chat model. | basic |  |
| [`embedding_model`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `text-embedding-3-small` | Default embedding model. | advanced |  |
| [`api_base`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `https://api.openai.com/v1` | API root; point this at a proxy or a compatible endpoint. | advanced |  |
| [`api_headers`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `character(0)` | Named character vector of extra HTTP headers sent with every request, for gateways that do not authenticate with a bearer token. | advanced |  |
| [`api`](https://elkronos.github.io/harnessr/articles/core.html#set-endpoint) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `responses` | “responses” or “chat” request shape, or “messages” for Anthropic’s Messages API (see hr_client()). | advanced |  |
| [`temperature`](https://elkronos.github.io/harnessr/articles/core.html#set-temperature) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | Default sampling temperature. | advanced | untested |
| [`max_retries`](https://elkronos.github.io/harnessr/articles/core.html#set-retries) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `4` | Retries for transient failures. | advanced | untested |
| [`retry_pause_base`](https://elkronos.github.io/harnessr/articles/core.html#set-retries) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `2` | Seconds; exponential backoff base. | advanced | untested |
| [`request_timeout`](https://elkronos.github.io/harnessr/articles/core.html#set-retries) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `120` | Per-request timeout, seconds. | advanced | untested |
| [`safety_margin`](https://elkronos.github.io/harnessr/articles/context.html#set-safety-margin) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.1` | Fraction of the context window left unused to absorb tokenizer error. | advanced | untested |
| [`min_output_tokens`](https://elkronos.github.io/harnessr/articles/context.html#set-reply-reserve) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `256` | Floor on the completion room hr_budget() reserves when no reserve_output is given. | advanced | untested |
| `cache_documents` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | Cache ingestion per file + settings. | advanced |  |
| `cache_embeddings` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | Cache embeddings per text + model. | advanced |  |
| `cache_dir` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | Directory hr_cache() stores model responses in. | basic |  |
| `embedder` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | Which registered embedder to use. | advanced |  |
| `parallel` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | Run per-chunk calls concurrently. | advanced |  |
| `workers` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `4` | Worker processes when parallel is TRUE. | advanced | untested |
| [`max_cost_usd`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `5` | Spending limit per run, in USD. | basic |  |
| [`max_calls`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `400` | Hard cap on model calls per run, checked before every request. | basic |  |
| [`max_tokens_total`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | Most tokens one run may use: the prompt and reply tokens of every call, cache hits included, and the text sent to be embedded. | advanced |  |
| [`max_output_tokens`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | The largest output cap one request may be sent with. | advanced |  |
| [`allowed_models`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | Character vector of the model ids a run may call, chat and embedding models alike. | advanced |  |
| [`allow_unpriced`](https://elkronos.github.io/harnessr/articles/models.html#set-unpriced) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `TRUE` | Whether a chat model with no registered price may be called while max_cost_usd is set. | advanced | untested |
| [`reserve_calls`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0` | Calls held back from max_calls for a run’s closing requests, such as a reader’s final answer. | advanced | untested |
| [`reserve_usd`](https://elkronos.github.io/harnessr/articles/runs.html#set-limits) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0` | Dollars held back from max_cost_usd for a run’s closing requests, in the same way. | advanced | untested |
| [`on_overflow`](https://elkronos.github.io/harnessr/articles/context.html#set-overflow) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `error` | What a request does when the provider refuses its prompt as longer than the model’s context window (an error of class hr_context_overflow; see hr_call()). | advanced | untested |
| [`command_hide_env`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `character(0)` | More variables to hide from the programs hr_step_command() runs: a character vector of regular expressions matched against variable names, without regard to case, such as “^MY_GATEWAY\$”. | advanced | untested |
| [`command_env_keep`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `NULL` | The only variables the programs hr_step_command() runs may see. | advanced | untested |
| [`command_temp_home`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | Whether hr_step_command() runs its program with HOME (and USERPROFILE on Windows) set to an empty folder made for the call, so it does not read your configuration files and stored logins. | advanced | untested |
| [`command_hide_url_credentials`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | Whether hr_step_command() also hides a variable whose value is a URL with a user and a password, one that matches ://\[^/:@\]+:\[^@\]+@, such as DATABASE_URL=postgres://user:<pass@host>/db. | advanced | untested |
| [`mask_secrets`](https://elkronos.github.io/harnessr/articles/core.html#set-credentials) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | Whether key-shaped strings are replaced with \<masked\> in the copies harnessr stores or shows: the output a command step keeps, the file hr_trace_save() writes, and a printed trace. | advanced | untested |
| `secret_guard` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | Whether hr_call() refuses, with an error of class hr_secret_outbound, a request whose messages, tools, JSON schema or extra body fields (the call’s and the client’s extra_body) carry the value of a credential variable: a variable hr_step_command() hides as a credential, such as OPENAI_API_KEY, with a value of 8 characters or more, also when command_env_keep shows it to programs. | advanced | untested |
| `offline_only` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `FALSE` | Whether a request that would reach a model is refused, with an error of class hr_offline_only: one sent over HTTP, through an ellmer chat, or to a backend function, and an embeddings request (hr_embed()’s fallback then decides). | advanced | untested |
| [`price_max_age_days`](https://elkronos.github.io/harnessr/articles/models.html#set-price-age) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `120` | How old a price may be, in days, before a cost computed from it warns with class hr_stale_price. | advanced | untested |
| [`unknown_model_action`](https://elkronos.github.io/harnessr/articles/models.html#set-unknown-model) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `warn` | “warn” or “error” when a model id is not in the registry. | advanced |  |
| [`actor`](https://elkronos.github.io/harnessr/articles/core.html#set-actor) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | [`list()`](https://rdrr.io/r/base/list.html) | A named list (or character vector) of the actor fields every hr_trace() records: system, owner, run_by, purpose and approved_by, each one string. | advanced |  |
| `auto_max_tokens` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `50000` | The largest document, in tokens, that answer_document() with recipe = “auto” reads with “fast” (one request); a larger one is read with “thorough”. | advanced | untested |
| `auto_room_share` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.5` | The second condition of that choice: the document must fill at most this share of the input room hr_budget() leaves on every model of the run. | advanced | untested |
| `auto_threshold` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `fixed` | How that choice sets its cut-off. | advanced | untested |
| [`auto_routes`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | [`list()`](https://rdrr.io/r/base/list.html) | That choice for one model: a list named by model id, each entry a list of max_tokens, the cut-off, and above, what reads a longer document (“thorough”, “retrieve” or “agentic”). | advanced | untested |
| [`reasoning_floor`](https://elkronos.github.io/harnessr/articles/effort.html#set-reasoning-floor) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `2048` | The smallest output cap a request to a reasoning model is sent with. | advanced | untested |
| [`output_reserve_share`](https://elkronos.github.io/harnessr/articles/context.html#set-reply-reserve) | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.25` | The share of the usable window hr_budget() reserves for the reply when no reserve_output is given, between min_output_tokens and the model’s output limit. | advanced | untested |
| `near_verbatim_sim` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.9` | The least similarity a quotation of near_verbatim_short_chars characters or more needs for the edit-distance matcher to score it near_verbatim (see gr_verify_evidence()). | advanced | measured |
| `near_verbatim_sim_short` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `0.95` | The least similarity a quotation shorter than near_verbatim_short_chars needs to be scored near_verbatim. | advanced | measured |
| `near_verbatim_short_chars` | [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md) | `40` | The length in characters, after normalising, below which a quotation is held to near_verbatim_sim_short instead of near_verbatim_sim. | advanced | measured |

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

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `runs` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `5` | The number of times each arm runs on each item: a whole number, at least 1. | basic |  |
| `scorer` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md) | An hr_scorer(); hr_scorer_exact() by default. | basic |  |
| `split` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `test` | The split or splits of the reference to run on. | advanced |  |
| [`governor`](https://elkronos.github.io/harnessr/articles/runs.html#set-governor) | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `NULL` | An hr_governor() the whole benchmark is held to, or NULL to take the limits from hr_options(). | basic |  |
| `seed` | [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md) | `1` | The seed of the arms’ private random stream, one number in the range set.seed() takes: at most .Machine\$integer.max either side of 0. | advanced |  |
| `contrasts` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `NULL` | Pairs of arms to compare: a two-column character matrix of arm names, each row giving first minus second. | advanced |  |
| `B` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `2000` | Number of cluster bootstrap resamples, at least 100. | advanced |  |
| `conf` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `0.95` | Confidence level of every interval. | basic |  |
| `k` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `c(1, 3, 5)` | The values of k for pass^k. | advanced |  |
| `seed` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `1` | Seed of the private random stream the resamples are drawn from; the caller’s random state is left as it was. | advanced |  |
| `method` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `auto` | “auto”, “bootstrap”, “cluster_t”, “bayes” or “exact”, as above. | basic |  |
| `confirmatory` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `FALSE` | TRUE for a confirmatory report, which raises the default B to 5000 and refuses dev-split rows. | advanced |  |
| `auto_bootstrap_at` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `c(items = 300, clusters = 30)` | Under method = “auto”, the size at which the report switches from the cluster-robust t interval to the studentised cluster bootstrap: c(items = , clusters = ), both reached. | advanced |  |
| `min_runs` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `5` | The fewest runs for which the report gives intervals; below it the report is descriptive only. | advanced |  |
| `budget_stops` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `withhold` | What the registered non-inferiority test does when a reportable run of an arm the registration names ended in a budget stop: “withhold” (the default, the test is not run), “drop_items” (it runs on the items none of those arms was stopped on, and only when the stops look like the budget running out) or “count_wrong” (the stops count as wrong, as elsewhere in the report). | advanced | untested |
| `registered_items` | [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md) | `require` | What a report with a registration does when the table does not hold the items the registration was made for: “require” (the default) refuses it with hr_registration_mismatch, “note” reports it and says so in a note. | advanced | untested |
| `mode` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `select` | “select”, “grade” or “pairwise”. | basic |  |
| `model` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | The judge’s model; the client’s model when NULL. | basic |  |
| `orders` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `2` | Presentation orders. | basic |  |
| [`governor`](https://elkronos.github.io/harnessr/articles/runs.html#set-governor) | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | Optional hr_governor() for the judge’s requests. | advanced |  |
| `draw_index` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `0` | Draw index passed to every request (see hr_call()). | advanced |  |
| `effort` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | Reasoning effort for the judge’s requests, as in hr_call(); NULL (the default) sends none. | advanced | untested |
| `positive` | [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md) | `NULL` | For “grade”, the grade that counts as positive, as in hr_judge_config(): the first allowed grade by default. | advanced | untested |
| `recipes` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | `c("fast", "needle", "thorough")` | A character vector of recipe names, or a list of gr_recipes. | basic |  |
| `allow_duplicates` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | `FALSE` | Run duplicates anyway (useful at temperature \> 0 to measure variance). | advanced |  |
| `on_error` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) | `continue` | “continue” keeps going and records the failure, also that of a recipe whose own ingestion settings fail; “stop” aborts the whole comparison. | advanced |  |
| [`strata`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `NULL` | NULL to stratify by difficulty, or each item’s stratum: a vector named by item, or one value per item in the order of unique(bench\$item). | advanced | untested |
| [`n_strata`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `3` | The number of difficulty strata, when strata is NULL: a whole number from 1 to 10, default 3. | advanced | untested |
| [`n_check`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `10` | The number of items every arm got wrong to sample for a hand check: a whole number, 0 or more, default 10. | advanced | untested |
| [`held_out`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `TRUE` | TRUE (the default) reads only the rows that count as evidence (reportable, so not the dev split); FALSE reads every row. | advanced | untested |
| [`seed`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-errcorr) | [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md) | `1` | The seed of the private random stream the sample is drawn with; the caller’s random state is left as it was. | advanced | untested |
| [`parse`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-parse) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `exit` | How the step reads the result: “exit” or “testthat”. | basic | untested |
| [`timeout`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-timeout) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `60` | Seconds the program may run before it is stopped, from 1 to 86400. | advanced | untested |
| [`held`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-held) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `FALSE` | Whether the result is kept from the steps after this one and left for the scorer. | advanced | untested |
| [`expect_pass`](https://elkronos.github.io/harnessr/articles/evaluate.html#set-command-expect-pass) | [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) | `NULL` | The exact PASS count a testthat run must report to pass, or NULL for none. | advanced | untested |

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

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `model` | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default) for the client’s model, or a model id every request of the conversation uses. | advanced | untested |
| [`governor`](https://elkronos.github.io/harnessr/articles/runs.html#set-governor) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default), or an hr_governor() whose limits hold for the whole conversation. | advanced | untested |
| `label` | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `conversation` | The label of each request in the trace; “conversation” by default. | advanced | untested |
| [`condense`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `none` | How a request is built from the history: “none” (the default) sends the whole history, “mask” replaces old turns with ID stubs once the history passes mask_trigger, “summary” replaces segments of old turns with summaries once it passes summary_trigger, and “mask_then_summary” masks first and summarises what is still over. | advanced | untested |
| [`mask_trigger`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.85` | The share of the budget, above 0 and at most 1, that the history must pass before turns are masked; 0.85 by default. | advanced | untested |
| [`mask_keep`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.5` | The share of the budget, above 0 and at most mask_trigger, that masking brings the history down to; 0.5 by default. | advanced | untested |
| [`mask_recent`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `4` | How many of the newest turns are never masked, a whole number of 0 or more; 4 by default. | advanced | untested |
| [`mask_tags`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `refetchable` | The tags of the turns masking may replace: “refetchable” (the default), or c(“refetchable”, “verbatim”) to also leave out verbatim turns, each as a whole. | advanced | untested |
| [`budget`](https://elkronos.github.io/harnessr/articles/context.html#set-masking) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default) for the input room hr_budget() gives the conversation’s model, or a positive number of tokens. | advanced | untested |
| [`ledger`](https://elkronos.github.io/harnessr/articles/context.html#set-ledger) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `FALSE` | FALSE (the default), or TRUE to keep a decisions ledger and send it with each request. | advanced | untested |
| [`ledger_propose`](https://elkronos.github.io/harnessr/articles/context.html#set-ledger) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `FALSE` | FALSE (the default), or TRUE for hr_say() to ask the model for changes to the ledger after each reply, with hr_ledger_propose(). | advanced | untested |
| [`restart_trigger`](https://elkronos.github.io/harnessr/articles/context.html#set-restart) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default) for no restart unless you call hr_restart(), or the share of the budget, above 0 and at most 1, a request must pass for hr_say() to restart first. | advanced | untested |
| [`restart_chars`](https://elkronos.github.io/harnessr/articles/context.html#set-restart) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `8000` | How many characters of your pinned turns a restart message may carry, a whole number of 0 or more; 8000 by default. | advanced | untested |
| [`summary_model`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default), or the model id that writes the summaries, on summary_client or else on client. | advanced | untested |
| [`summary_client`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default) for the conversation’s client, or another client that writes the summaries. | advanced | untested |
| [`summary_effort`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default), or the reasoning effort of the summary requests, as hr_call() takes it. | advanced | untested |
| [`summary_max_output`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default) for the client’s output cap, or the output cap of a summary request, a whole number of 1 or more. | advanced | untested |
| [`summary_tags`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `refetchable` | The tags of the turns summaries may fold: “refetchable” (the default), or c(“refetchable”, “verbatim”) to fold the model’s replies too. | advanced | untested |
| [`summary_trigger`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.85` | The share of the budget, above 0 and at most 1, that the history must pass before turns are summarised; 0.85 by default. | advanced | untested |
| [`summary_keep`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `0.5` | The share of the budget, above 0 and at most summary_trigger, that summaries bring the history down to; 0.5 by default. | advanced | untested |
| [`summary_recent`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `4` | How many of the newest turns are never summarised, a whole number of 0 or more; 4 by default. | advanced | untested |
| [`summary_segment`](https://elkronos.github.io/harnessr/articles/context.html#set-summary) | [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md) | `NULL` | NULL (the default) to summarise each run of turns between two kept turns as one segment, or the most turns one summary may stand for, a whole number of 1 or more. | advanced | untested |
| [`tag`](https://elkronos.github.io/harnessr/articles/context.html#set-turn-tags) | [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) | `pinned` | The user turn’s tag: “pinned” (the default), “verbatim” or “refetchable”. | basic | untested |
| [`reply_tag`](https://elkronos.github.io/harnessr/articles/context.html#set-turn-tags) | [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md) | `verbatim` | The reply’s tag: “verbatim” (the default), “pinned” or “refetchable”. | advanced | untested |
| [`tag`](https://elkronos.github.io/harnessr/articles/context.html#set-turn-tags) | [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md) | `refetchable` | The turn’s tag: “refetchable” (the default), “verbatim” or “pinned”. | advanced | untested |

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

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| [`ocr`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `auto` | When to OCR a page: with no text layer, always, or never. | basic | untested |
| `hidden_text` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `off` | Look for text a reader would not see: off, flag it, or drop it. | advanced | untested |
| `layout` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `auto` | How a PDF page’s text is put in reading order. | advanced | untested |
| [`clean`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `standard` | A cleaning preset, or cleaner names. | basic | untested |
| [`ocr_lang`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `eng` | Tesseract language code. | advanced | untested |
| [`ocr_dpi`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `300` | Render density for PDF OCR. | advanced | cited |
| [`ocr_min_chars`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `40` | A page with fewer characters is OCRed under ocr = ‘auto’. | advanced | untested |
| `min_chars` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `20` | Refuse the document if less text than this survives. | basic | untested |
| `extractor` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `NULL` | Force an extractor instead of choosing by file type. | advanced | untested |
| `parallel` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `NULL` | Parallelise page-level OCR. | advanced | untested |
| [`cleaner_opts`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | [`list()`](https://rdrr.io/r/base/list.html) | Extra options passed to individual cleaners. | advanced | untested |
| `layout_opts` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | [`list()`](https://rdrr.io/r/base/list.html) | Settings of the PDF running-head pass under layout = ‘auto’. | advanced | untested |
| [`ocr_trigger`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `raw_text` | Which text of a PDF page ocr_min_chars is counted on under ocr = ‘auto’. | advanced | untested |
| [`ocr_confidence`](https://elkronos.github.io/harnessr/articles/ingest.html#set-ocr) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `FALSE` | Record Tesseract’s confidence on a PDF page’s OCR blocks (a second pass). | advanced | untested |
| [`cleaner_opts.references_after`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `0.4` | For the references cleaner: the share of the text after which a References heading ends the text. | advanced | untested |
| [`cleaner_opts.header_max_chars`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `80` | For the headers_footers cleaner: the longest line that can be taken for a running head or foot. | advanced | untested |
| [`cleaner_opts.header_min_repeats`](https://elkronos.github.io/harnessr/articles/ingest.html#set-clean) | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `3` | For headers_footers: how many times a line must recur to be taken for a running head; values below 3 are read as 3. | advanced | untested |
| `layout_opts.depth` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `2` | Lines at each edge of a PDF page that are candidates for a running head or foot. | advanced | untested |
| `layout_opts.share` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `0.4` | The share of pages a line must recur on to be dropped as a running head or foot. | advanced | untested |
| `layout_opts.min_pages` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `3` | The fewest pages a document needs before any line is dropped, and the fewest a line must recur on. | advanced | untested |
| `layout_opts.max_chars` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `200` | The longest line, in characters, that can be a running head or foot. | advanced | untested |
| `layout_opts.max_words` | [`gr_ingest_spec()`](https://elkronos.github.io/harnessr/reference/gr_ingest_spec.md) | `5` | Above this many words, a numbered line must carry its number where a page number is set. | advanced | untested |

### Segment

harnessr cuts the text into chunks with these settings.
[`vignette("segment")`](https://elkronos.github.io/harnessr/articles/segment.md)
covers them.

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| [`context_source`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `metadata` | For contextual: where the context line comes from. | advanced | untested |
| [`max_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-max-tokens) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `1200` | Hard cap on chunk size, in tokens. | basic | untested |
| [`overlap_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-overlap) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `0` | Tokens of trailing context copied into the start of the next chunk. | basic | untested |
| [`min_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-packing) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `0` | A smaller chunk is merged into the one before it. | advanced | untested |
| [`method`](https://elkronos.github.io/harnessr/articles/segment.html#set-method) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `paragraph` | The segmentation strategy. | basic | untested |
| `separators` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `NULL` | For recursive: the separator cascade, strongest first. | advanced | untested |
| `prefix_section` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `TRUE` | For structural: prepend the heading. | advanced | untested |
| `semantic_window` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `2` | For semantic: sentences embedded together. | advanced | untested |
| `semantic_percentile` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `90` | For semantic: how extreme a distance counts as a boundary. | advanced | untested |
| [`proposition_batch_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `900` | For proposition: the size of each batch sent to the model. | advanced | untested |
| `parallel` | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `NULL` | Parallelise per-chunk model work. | advanced | untested |
| [`context_reply_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `90` | For contextual under llm: the output cap of each context-line request. | advanced | untested |
| [`context_document_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `1500` | For contextual under llm: how much of the document each request carries. | advanced | untested |
| [`proposition_reply_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `2000` | For proposition: the output cap of each batch’s request. | advanced | untested |
| [`semantic_threshold`](https://elkronos.github.io/harnessr/articles/segment.html#set-semantic) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `percentile` | For semantic: how the distances between windows are cut into boundaries. | advanced | untested |
| [`table_packing`](https://elkronos.github.io/harnessr/articles/segment.html#set-tables) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `rows` | For paragraph: how the rows of a table are packed into chunks. | advanced | untested |
| [`proposition_check`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `count` | For proposition: whether a proposition with no support in its batch is dropped. | advanced | untested |
| [`proposition_context_tokens`](https://elkronos.github.io/harnessr/articles/segment.html#set-contextual) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `0` | For proposition: tokens of the batch before that each batch’s request carries. | advanced | untested |
| [`packing`](https://elkronos.github.io/harnessr/articles/segment.html#set-packing) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `greedy` | How units are packed into chunks under the cap. | advanced | untested |
| [`runt_merge`](https://elkronos.github.io/harnessr/articles/segment.html#set-packing) | [`gr_segment_spec()`](https://elkronos.github.io/harnessr/reference/gr_segment_spec.md) | `backward` | Which way a chunk under min_tokens is merged. | advanced | untested |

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

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `on_overflow` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `warn` | For stuff: truncate with a warning, or stop, when the document does not fit. | advanced | untested |
| [`context_order`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-order) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `relevance` | Where the selected chunks sit in the prompt. | advanced | untested |
| [`restate`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-order) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `auto` | Whether to repeat the question before the excerpts as well as after. | advanced | untested |
| [`premise`](https://elkronos.github.io/harnessr/articles/readers.html#set-premise) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | Check the question’s assumptions against the document. | advanced | untested |
| [`verify`](https://elkronos.github.io/harnessr/articles/readers.html#set-verify) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | Check the answer’s quotations against the chunks they cite. | basic | untested |
| [`effort`](https://elkronos.github.io/harnessr/articles/readers.html#set-effort) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | Reasoning effort, one level or a map named by call stem. | advanced | untested |
| [`reader`](https://elkronos.github.io/harnessr/articles/readers.html#set-reader) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `map_reduce` | The reading strategy. | basic | untested |
| `model` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | Chat model id; NULL means the client’s. | basic | untested |
| `temperature` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | Sampling temperature. | advanced | untested |
| `max_answer_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1500` | Output cap for final answers and merges. | advanced | untested |
| `max_chunk_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `700` | Output cap for per-chunk calls. | advanced | untested |
| `max_summary_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `500` | Output cap for summarisation calls. | advanced | untested |
| [`top_k`](https://elkronos.github.io/harnessr/articles/readers.html#set-top-k) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `6` | Chunks to use, for retrieve, rerank and iterative. | basic | untested |
| [`min_score`](https://elkronos.github.io/harnessr/articles/readers.html#set-top-k) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `-Inf` | For retrieve: chunks scoring below this are dropped. | advanced | untested |
| [`mmr`](https://elkronos.github.io/harnessr/articles/readers.html#set-mmr) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1` | Relevance against diversity when selecting chunks; 1 is plain top-k. | advanced | untested |
| [`rerank_candidates`](https://elkronos.github.io/harnessr/articles/readers.html#set-low-score) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `20` | For rerank: how many chunks to score. | advanced | untested |
| [`rerank_min_score`](https://elkronos.github.io/harnessr/articles/readers.html#set-low-score) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `4` | For rerank: the score below which a chunk is discarded. | advanced | untested |
| [`fan_in`](https://elkronos.github.io/harnessr/articles/readers.html#set-merge-levels) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `5` | For hierarchical: summaries combined per call. | advanced | untested |
| [`max_levels`](https://elkronos.github.io/harnessr/articles/readers.html#set-merge-levels) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `5` | For hierarchical: the recursion depth cap. | advanced | untested |
| `max_rounds` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `4` | For iterative: retrieve-assess cycles. | advanced | untested |
| `max_tool_steps` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `8` | For agentic: the most model requests of its tool loop. | advanced | untested |
| `preview_tokens` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1200` | For preview: the cap on the outline the planner sees. | advanced | untested |
| `members` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | For ensemble: the reader names to combine. | advanced | untested |
| [`cite`](https://elkronos.github.io/harnessr/articles/readers.html#set-verify) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | Ask for chunk-level citations in the answer. | basic | untested |
| [`skim_model`](https://elkronos.github.io/harnessr/articles/readers.html#set-reader) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | An optional model for extraction, reranking and preview skims. | advanced | untested |
| [`summary_model`](https://elkronos.github.io/harnessr/articles/readers.html#set-reader) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | A cheaper model for hierarchical’s summaries. | advanced | untested |
| `parallel` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | Run per-chunk calls in parallel. | advanced | untested |
| `delay_between_calls` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0` | Seconds to sleep between sequential calls. | advanced | untested |
| [`accept_near_verbatim`](https://elkronos.github.io/harnessr/articles/readers.html#set-verify) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `FALSE` | Under verify, let a near-verbatim quotation stop the iterative reader. | advanced | untested |
| [`max_merge_levels`](https://elkronos.github.io/harnessr/articles/readers.html#set-merge-levels) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `6` | Merge levels after which a reader runs at most one more, then returns its findings unmerged. | advanced | untested |
| [`restate_tokens`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-order) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1200` | Under restate = ‘auto’, the body length above which the question is repeated. | advanced | untested |
| [`bm25_k1`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `1.5` | BM25 term-frequency saturation, for rerank’s prefilter and lexical retrieve. | advanced | cited |
| [`bm25_b`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0.75` | BM25 length normalisation, for rerank’s prefilter and lexical retrieve. | advanced | cited |
| [`lexical_blend`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0.5` | For retrieve on lexical embeddings: the weight of cosine against BM25. | advanced | untested |
| [`unskip_k`](https://elkronos.github.io/harnessr/articles/readers.html#set-preview) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `0` | For preview: the sections that best match the question’s words, read even when the plan skips them. | advanced | untested |
| [`reread_on`](https://elkronos.github.io/harnessr/articles/readers.html#set-preview) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `never` | For preview: under “not_found”, an answer that found nothing reads the sections not read in full in one more request. | advanced | untested |
| [`low_score`](https://elkronos.github.io/harnessr/articles/readers.html#set-low-score) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `not_found` | For rerank: when every candidate scores below rerank_min_score, answer not found, or send the 5 best to the answer request. | advanced | untested |
| [`fusion`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `default` | For retrieve and iterative: how embedding similarity and BM25 are combined into one ranking. | advanced | untested |
| [`rrf_k`](https://elkronos.github.io/harnessr/articles/readers.html#set-lexical) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `60` | Under fusion = ‘rrf’: the constant k in 1 / (k + rank). | advanced | cited |
| [`answer_format`](https://elkronos.github.io/harnessr/articles/readers.html#set-answer-format) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `parsed` | How answering requests report their outcome: parsed from free text, or in a JSON schema the request forces. | advanced | untested |
| [`premise_verdict`](https://elkronos.github.io/harnessr/articles/readers.html#set-premise) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `sentence` | Under premise = TRUE: the verdict as a sentence in the reply, or as schema fields with a quote that is checked against the excerpts. | advanced | untested |
| `findings` | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `text` | What map_reduce’s map step returns: a free-text answer per chunk, or findings with a quote checked against the chunk and its chunk id. | advanced | untested |
| [`auto_max_tokens`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | For recipe = “auto”: the longest document read whole. | advanced | untested |
| [`auto_above`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `thorough` | For recipe = “auto”: what reads a document above the cut-off. | advanced | untested |
| [`embedder`](https://elkronos.github.io/harnessr/articles/readers.html#set-auto) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | The registered embedder; NULL means the session’s or the client’s. | advanced | untested |
| [`context_policy`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-policy) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `NULL` | Which pieces of a request are never cut, which are cut first, and which part of a cut piece is kept. | advanced | untested |
| [`refine_state`](https://elkronos.github.io/harnessr/articles/readers.html#set-context-policy) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `draft` | For refine: carry a rewritten draft down the document, or a numbered list of findings that each request adds to, replaces or drops from. | advanced | untested |
| [`effort_mode`](https://elkronos.github.io/harnessr/articles/effort.html#set-effort-mode) | [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md) | `static` | Under “escalate”, every stage starts at `effort` (“low” when unset), and the next stage is sent at “high” when a trigger fires. | advanced | untested |
| `recipe` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `thorough` | One recipe, applied to every document. | basic |  |
| `store` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `NULL` | Optional directory. | basic |  |
| `on_error` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `continue` | “continue” (default) records the failure and moves on; “stop” aborts. | advanced |  |
| `max_total_usd` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `NULL` | Stop once the run has spent this much, in US dollars: 25 when NULL, the default, and no limit when Inf. | basic |  |
| `max_total_calls` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `NULL` | Stop before a document once the run has made this many requests, marking the rest “skipped”, except any restored from store, which makes no request. | advanced |  |
| `keep_answers` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `TRUE` | Keep every gr_answer in the result. | advanced |  |
| `recursive` | [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md) | `FALSE` | Descend into subdirectories when sources is a directory. | advanced |  |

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

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `recipe` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `research` | The ingest and segmentation to use. | basic |  |
| `store` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | Optional directory. | advanced |  |
| `screen_tokens` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | Cap what the model is shown, in tokens, counted from the start of the document. | basic | untested |
| `on_error` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `continue` | “continue” (default) records the failure and moves on; “stop” aborts. | advanced |  |
| `max_total_usd` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | Stop once the run has spent this much, in US dollars: 25 when NULL, the default, and no limit when Inf. | basic |  |
| `max_total_calls` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | Stop before a document once the run has made this many requests, marking the rest “skipped”, except any restored from store, which makes no request. | advanced |  |
| `keep_answers` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `FALSE` | Keep the underlying gr_answer objects in \$answers. | advanced |  |
| `recursive` | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `FALSE` | Descend into subdirectories when sources is a directory. | advanced |  |
| [`criteria_schema`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `decision` | What each screening reply holds. | advanced | untested |
| [`samples`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `1` | How many times each document’s screening request is sent, from 1 to 20. | advanced | untested |
| [`sample_rule`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `include_if_any` | How draws are combined when samples is above 1. | advanced | untested |
| [`sample_k`](https://elkronos.github.io/harnessr/articles/review.html#set-screen-reply) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | Under sample_rule = “k_of_n”, how many draws must include a document for it to be included: a whole number from 1 to samples. | advanced | untested |
| [`unclear`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `forward` | What happens to a record left “unclear”. | advanced | untested |
| [`second_model`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `NULL` | Under unclear = “second_model”, a list with model, the model’s id, and optionally client, an hr_client() for it (the screening’s own client otherwise). | advanced | untested |
| [`stop_rule`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `advise` | “advise” (the default) screens every source; run gr_stop_test() yourself to see whether it could have stopped. | advanced | untested |
| [`stop_target`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `0.95` | Under stop_rule = “act”, the target recall and the alpha of gr_stop_test(). | advanced | untested |
| [`stop_alpha`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `0.05` | Under stop_rule = “act”, the target recall and the alpha of gr_stop_test(). | advanced | untested |
| [`screen_on`](https://elkronos.github.io/harnessr/articles/review.html#screening-abstracts) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `documents` | “documents” (the default) screens the opening of each document. | advanced | untested |
| [`concurrent`](https://elkronos.github.io/harnessr/articles/review.html#screening-concurrent) | [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md) | `1` | How many documents may have a request in flight at once, from 1 (the default) to 32. | advanced | untested |
| `n` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `50` | How many to draw: a whole number of at least 1. | basic |  |
| `of` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `excluded` | Which rows to sample from: “excluded”, “kept” (include and unclear), “all”, or “stacked” (every kept record and a sample of the excluded ones). | basic |  |
| `seed` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `NULL` | A seed for the draw, so it is reproducible: the sample is drawn after set.seed(seed) with R’s default generators, whatever RNGkind() your session has, and its random number stream is put back afterwards. | advanced |  |
| `blind` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `TRUE` | Leave the model’s decision and reason out of the file. | advanced |  |
| `frame` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `NULL` | The same as of, under the name gr_screen_sample_size() uses. | advanced |  |
| `reviewers` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `1` | How many people will judge each record. | advanced |  |
| `overwrite` | [`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md) | `FALSE` | TRUE to replace a sheet at path that a person has filled in. | advanced | untested |
| `positive` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `include` | Which human decision counts as eligible: “include” or “exclude”. | advanced |  |
| `min_positives` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `10` | For an “all” sample: below this many eligible studies the sensitivity estimate is reported but marked inadequate. | advanced |  |
| `of` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `NULL` | Which part of the screening run the reference was drawn from: “excluded”, “kept”, “all” or “stacked”; anything else is an error. | advanced |  |
| [`recall_target`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `0.95` | The recall the screener should reach, strictly between 0 and 1. | basic | untested |
| [`conf`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `0.95` | Confidence level of the recall and loss bounds. | basic | untested |
| `max_lost` | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `NULL` | Optional: the most eligible records the screener may have excluded. | advanced |  |
| [`max_width`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md) | `0.1` | For a sample of one stratum: the widest interval, as a proportion, its headline rate may have for the sample to be adequate. | advanced | untested |
| [`recall_target`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `0.95` | The recall to show, strictly between 0 and 1. | basic | untested |
| [`conf`](https://elkronos.github.io/harnessr/articles/review.html#set-calibration) | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `0.95` | Confidence level of the one-sided bound. | basic | untested |
| `prevalence` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `NULL` | Expected share of eligible records among those drawn, for frame = “all”: turns the eligible records needed into records to draw. | basic |  |
| `frame` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `all` | “all”, “excluded” or “stacked”, as in gr_reference(). | advanced |  |
| `max_lost` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `NULL` | For “excluded” and “stacked”: the most eligible records the screener may have excluded while still meeting the target. | advanced |  |
| `frame_n` | [`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md) | `NULL` | Number of records in the frame sampled: the excluded records for “excluded” and “stacked”, everything screened for “all”, where with prevalence it caps the draw at the whole frame. | advanced |  |
| `target` | [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) | `0.95` | Recall level, strictly between 0 and 1. | basic |  |
| `alpha` | [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) | `0.05` | Significance level, strictly between 0 and 1. | advanced |  |
| `n_total` | [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md) | `NULL` | Total number of records, screened or not. | advanced |  |

### Extraction

The arguments of
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
The recipe settings you pass to it in `...` are the ingest and segment
settings above.

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `recipe` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `research` | The ingest and segmentation to use. | basic |  |
| `store` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `NULL` | Optional directory. | advanced |  |
| [`resolve`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `first` | What to do when two parts of one document give different values for the same field. | basic | untested |
| [`require_quote`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | Discard any value that is not verified: one with no quote, a quote that is not verbatim in the chunk it cited, or a quote that does not state the value (see “Verifying it” below). | basic | untested |
| `on_error` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `continue` | “continue” (default) records the failure and moves on; “stop” aborts. | advanced |  |
| `max_total_usd` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `NULL` | Stop once the run has spent this much, in US dollars: 25 when NULL, the default, and no limit when Inf. | advanced |  |
| `max_total_calls` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `NULL` | Stop before a document once the run has made this many requests, marking the rest “skipped”, except any restored from store, which makes no request. | advanced |  |
| `keep_answers` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | Keep the underlying gr_answer objects in \$answers. | advanced |  |
| `recursive` | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | Descend into subdirectories when sources is a directory. | advanced |  |
| [`agreement_columns`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | Add two columns per field to table, after the field columns: \<field\>\_agreement, how many of the chunks that reported the field give its most common value, of all that reported it (“2/3”), and \<field\>\_conflict, TRUE when they gave more than one value. | advanced | untested |
| [`require_sign`](https://elkronos.github.io/harnessr/articles/review.html#set-extract) | [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md) | `FALSE` | Treat a number as not verified when its quote gives it with the other sign only, such as 0.41 for a quoted “-0.41”. | advanced | untested |

### Synthesis

The arguments of
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
[`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).

| setting | where | default | description | tier | status |
|:---|:---|:---|:---|:---|:---|
| `model` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `NULL` | Passed to the model call. | basic |  |
| `temperature` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `NULL` | Passed to the model call. | advanced |  |
| `max_claim_tokens` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `1600` | Passed to the model call. | advanced |  |
| `include_unclear` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `FALSE` | Keep rows with nothing extracted, and rows whose extraction was incomplete (status “incomplete”). | advanced |  |
| `effort` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `NULL` | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). | advanced |  |
| [`unverified`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `exclude` | What the claims prompt does with an extracted value whose quote did not verify, or that came with no quote (see gr_extract(), “Verifying it”). | advanced | untested |
| `state_direction` | [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md) | `FALSE` | TRUE to have the model state each claim’s direction of effect when claims from several batches are reconciled, and to keep findings that differ in it apart. | advanced | untested |
| `model` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | Passed to the model call. | advanced |  |
| `temperature` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | Passed to the model call. | advanced |  |
| `max_sections` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `6` | Upper bound on sections, before the closing one: one number, at least 1. | basic |  |
| `closing` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `What is missing` | The heading of the closing section, which receives gap claims and anything unplaced, with outer spaces and leading \# marks taken off as for the other headings. | advanced |  |
| `max_outline_tokens` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | The reply limit for the outline call. | advanced |  |
| `effort` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `NULL` | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). | advanced |  |
| `alternatives` | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `1` | How many outlines to ask for, from 1 to 10. | advanced |  |
| [`choice`](https://elkronos.github.io/harnessr/articles/review.html#set-automatic) | [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md) | `first` | Which outline comes back when there are alternatives. | advanced | untested |
| `max_cells` | [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md) | `40` | Cap on reported empty combinations, which grow as the product of two fields’ sizes. | advanced |  |
| `min_reported` | [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md) | `0.5` | A field missing for more than this fraction of studies is reported as not reported. | advanced |  |
| `model` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | Overrides for the writing calls. | basic |  |
| `max_section_tokens` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `1200` | Overrides for the writing calls. | advanced |  |
| `temperature` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | Overrides for the writing calls. | advanced |  |
| `include_unclear` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `FALSE` | Write also from rows with nothing extracted, and from rows whose extraction was incomplete (status “incomplete”: some of the requests failed, and the values are from the rest of the document). | advanced |  |
| `cite_style` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `auto` | How citations appear in the finished prose. | basic |  |
| `style` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | A register instruction appended to the writing prompts, such as “formal academic; hedge claims; past tense for findings”. | advanced |  |
| [`coherence`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `FALSE` | Revision passes over the finished draft: TRUE for all three, FALSE for none, or any of “structure” (reorder and merge), “cut” (remove repetition) and “register” (polish sentences) by name. | basic | untested |
| `references` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `TRUE` | Append a \## References section built from the studies the finished text cites. | advanced |  |
| `effort` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | Reasoning effort, or NULL (the default) to send none: one string, or a character vector named by stage, as effort in gr_read_spec(). | advanced |  |
| [`coherence_rounds`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `1` | How many rounds each coherence pass may run: each round revises the text the round before it kept, and the pass stops at the first round that is discarded or changes nothing. | advanced | untested |
| [`figure_bands`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `c(about = 0.1, over = 0.25, under = 0.25)` | How near a value a qualified figure must be to count as found in the check of figures (see “Figures”): a named numeric vector of about (the share either way that “about 1,200” covers), over (the share above that “more than 1,000” covers) and under (the share below that “fewer than 1,000” covers). | advanced | untested |
| [`prominence`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `c(top = 1/3, middle = 1/3)` | How much of the writing prompt’s sentence budget each claim of a section gets, by rank: c(top = , middle = ). | advanced | untested |
| `study_weights` | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | How much each study counts when claims are ranked, among claims whose sign tests tie (and so which tier each claim gets, see prominence): NULL (the default) for the package’s weight, 0.5 + 0.5 \* size + 0.5 \* filled, where size is log1p(n) over its largest value (the mean of the known ones when n is missing) and filled the share of a row’s filled cells whose quotations verified (0.5 when unknown). | advanced |  |
| [`revision_check`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `lexicon` | What checks a kept revision pass beyond the citation, figure and length checks. | advanced | untested |
| [`context_policy`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis-context) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `NULL` | NULL (the default), or an hr_context_policy() (or a named list of its arguments) for what the write-up cuts when its text does not fit: the gaps, and batch drafts too long for a merge. | advanced | untested |
| [`context_order`](https://elkronos.github.io/harnessr/articles/review.html#set-synthesis-context) | [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md) | `relevance` | Where a section’s claims sit in its prompt, with claims: “relevance” (the default) in their rank; “document” by claim number; “edges” with the highest ranked at the start and the next at the end, the lowest in the middle. | advanced | untested |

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
#>   budget.max_tokens              2000000                guess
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
| `model.*` | The model that runs the loop, the model that writes summaries, reasoning effort and thinking. | “Running with a real model” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md); [`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md); [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `loop.*` | The control loop, how many malformed tool calls in a row stop a run, how often the trace is saved, and whether a run resumes by itself after an error. | “Guards and caps”, “The run folder” and “Stopping, resuming and replaying” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md); [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md); [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md) |
| `tools.*` | The tools the model may call, extra registered tools, how much of a tool’s output and of the test feedback stays inline, and the time one call may take. | “Tools and the policy” and “The run folder” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md); [“Sandboxes”](https://elkronos.github.io/harnessr/articles/agent-safety.html#sandboxes) in [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md); [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md); [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md) |
| `context.*` | How old context is cut when the window fills, when, how much is kept, how long a summary may be, and whether constraints are restated afterwards. | [“Context strategies”](https://elkronos.github.io/harnessr/articles/context.html#strategies) in [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md); “Another context strategy, offline” in [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md) |
| `verifier.*`, `repair.*` | What accepts a result, a verifier of your own beside the tests, whether the deciding tests run once before the model starts, the repair rounds after a failed test run, and whether a repair continues or starts over. | “The test gate and repair rounds”, “Starting a repair over” and “A verifier of your own” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `guards.*` | Warnings and stops for repeated calls, a nearly spent cap, a reply cut at the output cap and a finish with no change. | “Guards and caps” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `prompts.set` | The wording a run sends: the system prompt’s opening, its nudges and the summary instructions. | [`?ag_prompt_set`](https://elkronos.github.io/harnessr/reference/ag_prompt_set.md) |
| `transport.*` | Retries, the time one request may take, and the prompt cache. Each leaves the client as it is unless set. | [`?hr_client`](https://elkronos.github.io/harnessr/reference/hr_client.md); [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `budget.*` | The caps on one run: steps, US dollars, seconds, model calls and tokens. | [“Caps”](https://elkronos.github.io/harnessr/articles/configuration.html#caps) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `safety.*` | The sandbox with its image and size, the command policy and its allowlist, the network, secrets, denials, tests the model may add, and whether a passed patch is applied to your tree. | [“The policy”](https://elkronos.github.io/harnessr/articles/agent-safety.html#policy), [“Sandboxes”](https://elkronos.github.io/harnessr/articles/agent-safety.html#sandboxes) and [“Secrets”](https://elkronos.github.io/harnessr/articles/agent-safety.html#secrets) in [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md); [“Who may change a setting”](https://elkronos.github.io/harnessr/articles/configuration.html#who-sets-what) and [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `objective.*`, `controller.*` | What a run optimises, and rules that pick a registered profile by task family. | [“Objectives and measured profiles”](https://elkronos.github.io/harnessr/articles/configuration.html#objectives) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md) |
| `oversight.*` | What the model is told to do with a task that leaves things open, and whether it states its confidence. | “Assumptions, questions and stated confidence” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) |
| `instructions.*`, `knowledge.*`, `scratch.file` | The instruction files read from the repository, curated reference material offered read-only, and a notes file. | [`?hr_instructions`](https://elkronos.github.io/harnessr/reference/hr_instructions.md) for the instruction files; [“Settings for requests, search and instructions”](https://elkronos.github.io/harnessr/articles/configuration.html#other-settings) in [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md); “Give a coding task one reference” in [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md) for `knowledge.sources`; [“Stopping and resuming”](https://elkronos.github.io/harnessr/articles/agent-internals.html#resume) in [`vignette("agent-internals")`](https://elkronos.github.io/harnessr/articles/agent-internals.md) for `scratch.file` |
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
`clean`, `method`, `reader`, `embedder` in
[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
and the recipe you give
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
| proposition | llm | TRUE | Rewrite into standalone factual statements. Expensive; made for dense factual text. |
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
| retrieve | topk\|1\|none | 1 + embeddings | Embed, rank by cosine similarity, answer from the top k. One answer request, whose size does not grow with the document; every chunk is embedded. |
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
  a first question from start to finish, and where each stage’s settings
  are passed.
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
