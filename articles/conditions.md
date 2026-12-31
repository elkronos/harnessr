# Errors and warnings by class

harnessr gives most of its errors and warnings a class. In your own
harness you can catch the one you expect, handle it, and let the others
stop the run. Look a class up here when you see it in a message or want
to name it in [`tryCatch()`](https://rdrr.io/r/base/conditions.html).
The page lists common classes, not all of them. For any other, the
message says what is wrong, and `class(e)` in a handler gives the name.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)
cl <- hr_mock_client("Revenue was 45.2 million dollars.")

ask <- function(...) {
  tryCatch(hr_call(cl, "What was revenue?", ...)$text,
           gr_bad_setting = function(e) paste("Check the settings:", conditionMessage(e)),
           gr_error = function(e) paste("harnessr stopped:", class(e)[1]))
}
ask()
#> [1] "Revenue was 45.2 million dollars."
ask(draw_index = -1)
#> [1] "Check the settings: `draw_index` must be one whole number, 0 for an ordinary call or 1, 2, ... for the draws of a sampled request."
```

Most errors of harnessr inherit from `gr_error` and most warnings from
`gr_warning`. Some are plain R errors or warnings, such as the error for
a misspelled choice of an argument. To catch those too, end with
handlers for `error` and `warning`. R uses the first handler that fits,
so put the narrow class first.

A failed request raises no error. It comes back as a result with
`ok = FALSE` ([“Failed
calls”](https://elkronos.github.io/harnessr/articles/core.html#when-a-call-fails)
in
[`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)).

## Error classes

Each table holds the classes from one part of harnessr.

### Settings and arguments

The usual one is `gr_bad_setting`: an argument has a value that is not
allowed.

| Class | Raised when |
|----|----|
| `gr_bad_setting`, `gr_bad_option` | an argument or an option has a value that is not allowed |
| `hr_unknown_param` | a value names a parameter its [schema](https://elkronos.github.io/harnessr/articles/extending.html#parameter-schemas) does not have |
| `hr_unknown_setting` | [`hr_set()`](https://elkronos.github.io/harnessr/reference/hr_set.md) or [`hr_sweep()`](https://elkronos.github.io/harnessr/reference/hr_sweep.md) names a setting no step has ([settings and sweeps](https://elkronos.github.io/harnessr/articles/compose.html#settings-and-sweeps)) |
| `gr_unknown_override` | a setting given in `...` to a document function belongs to no stage |
| `hr_unknown_effort_key` | an effort map names a call that no reader or segmenter makes ([`vignette("effort")`](https://elkronos.github.io/harnessr/articles/effort.md)) |
| `hr_loosened` | a tighten-only value is on the loose side of its default ([who may change a setting](https://elkronos.github.io/harnessr/articles/configuration.html#who-sets-what)) |
| `hr_locked_setting` | a model’s overlay sets a setting that only a person may set (the same section) |
| `gr_missing_dep` | an optional package that a feature needs is not installed |

### Clients, keys and requests

The usual one is `gr_auth_error`: harnessr found no API key.

| Class | Raised when |
|----|----|
| `gr_auth_error` | no API key was found, or the key holds a control character (then also `gr_bad_key`) |
| `gr_header_error` | [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md) was given malformed `headers` |
| `hr_provider_mismatch` | the model is one provider’s and the `api` another’s, so the key would go to the wrong one |
| `gr_bad_backend` | an ellmer chat lacks a method the adapter needs |
| `hr_tools_unsupported` | a request with tools went to a client that cannot send them ([tool calls](https://elkronos.github.io/harnessr/articles/core.html#tools)) |
| `hr_bad_content` | a message has a part with no text, such as an image |
| `hr_secret_outbound` | under `secret_guard`, a request carries the value of a credential variable; the message names the variable and nothing is sent ([guards](https://elkronos.github.io/harnessr/articles/core.html#set-guards)) |
| `hr_offline_only` | under `offline_only`, a request would reach a model ([refusing every request](https://elkronos.github.io/harnessr/articles/runs.html#refusing-every-request-to-a-model)) |
| `hr_preview_unsupported` | [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md), [`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md) or [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md) cannot preview what you gave it, such as a prompt that is one string where [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md) needs a list of messages |
| `gr_embed_error` | an embedding request failed where no fallback was allowed |
| `hr_dim_mismatch` | two vectors of different lengths are compared, such as a word-overlap vector and one from an API |

### Limits, prices and models

A run too large for its limits stops with `gr_call_cap` or
`gr_cost_cap`.

| Class | Raised when |
|----|----|
| `gr_call_cap`, `gr_cost_cap` | a run could not finish under `max_calls` or `max_cost_usd`, found before its first request ([limits](https://elkronos.github.io/harnessr/articles/runs.html#limits)) |
| `gr_budget_error` | [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md) found no room for a prompt in the model’s window. [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) does not raise it: it returns a failed result with `status` 0 |
| `hr_bad_reserve` | a reserve is larger than its limit ([a reserve](https://elkronos.github.io/harnessr/articles/runs.html#a-reserve-for-the-closing-request)) |
| `hr_unpriced_model` | under `allow_unpriced = FALSE`, the run’s model has no price ([models with no price](https://elkronos.github.io/harnessr/articles/models.html#a-model-with-no-price)) |
| `gr_unknown_model` | under `unknown_model_action = "error"`, the registry does not hold the model ([unknown models](https://elkronos.github.io/harnessr/articles/models.html#set-unknown-model)) |
| `hr_bad_models_file` | [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md) cannot use the file |

### Traces and replays

The usual ones are `gr_file_not_found` for a wrong path and
`gr_replay_miss` for a request that was never recorded.

| Class | Raised when |
|----|----|
| `gr_bad_trace` | something that is not a trace was given where one is needed |
| `gr_trace_readonly` | a request was recorded on a trace read back from a file ([reading a saved trace](https://elkronos.github.io/harnessr/articles/sharing.html#reading-a-saved-trace)) |
| `gr_file_not_found` | the trace file or the document does not exist |
| `gr_replay_miss` | a replay was asked for a request its recording does not hold ([replaying a run](https://elkronos.github.io/harnessr/articles/runs.html#replaying-a-run)) |
| `hr_replay_exhausted` | a replay was asked for more replies than were recorded |
| `gr_replay_unreadable`, `gr_replay_empty` | the recording cannot be read, or holds no reply |

### Documents

The usual ones are `gr_unsupported_format` and `gr_empty_document`:
harnessr cannot read the file, or found almost no text in it.

| Class | Raised when |
|----|----|
| `gr_unsupported_format` | no extractor claims the file’s extension, or the file is too large for its extractor ([extractors](https://elkronos.github.io/harnessr/articles/extending.html#getting-text-in-extractors-and-cleaners)) |
| `gr_empty_document` | too little text was left after reading and cleaning |
| `gr_url_error` | a web address could not be downloaded, is too large or may not be read ([what harnessr can read](https://elkronos.github.io/harnessr/articles/ingest.html#what-harnessr-can-read)) |
| `gr_overflow` | the `stuff` reader under `on_overflow = "error"` met a document that does not fit in one prompt. The `hierarchical` reader gives it as a warning |
| `gr_no_recipes` | [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) was given an empty list of recipes |
| `gr_bad_ensemble` | an ensemble has fewer than two members, holds another ensemble, or has two members that read in the same way |

### Steps, workflows and the coding agent

A coding run that is not safe to start stops with `ag_unsafe`, and a
workflow that is put together wrongly with `hr_bad_flow`.

| Class | Raised when |
|----|----|
| `hr_bad_step` | [`hr_step()`](https://elkronos.github.io/harnessr/reference/hr_step.md) or [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md) got a bad argument, or a command step an input it cannot take |
| `hr_bad_arm` | [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md) got a bad argument ([`?hr_arm`](https://elkronos.github.io/harnessr/reference/hr_arm.md)) |
| `hr_experiment_changed` | you resumed an experiment and an arm, a task or the way it runs is no longer the same ([resuming](https://elkronos.github.io/harnessr/articles/experiments.html#resuming)) |
| `hr_held_not_last` | a step that is not held follows one that is ([a draft, check and revise chain](https://elkronos.github.io/harnessr/articles/compose.html#a-draft-check-and-revise-chain)) |
| `hr_bad_skill` | a skill folder cannot be used ([skills](https://elkronos.github.io/harnessr/articles/compose.html#skills)) |
| `hr_bad_flow`, `hr_flow_limit`, `hr_flow_waits` and others | a workflow cannot be built or go on. [“What goes wrong”](https://elkronos.github.io/harnessr/articles/workflows.html#problems) in [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md) lists them with what to do |
| `ag_unsafe` | a coding run may not start: no dollar cap, no price, or a sandbox that does not isolate ([running with a real model](https://elkronos.github.io/harnessr/articles/agent.html#running-with-a-real-model)) |
| `ag_not_resumable`, `ag_config_mismatch` | [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md) cannot go on with this run, or was given another configuration ([stopping and resuming](https://elkronos.github.io/harnessr/articles/agent.html#stopping-resuming-and-replaying)) |
| `ag_tool_wrote` | a tool of yours that is registered as read-only changed the workspace ([a read-only tool](https://elkronos.github.io/harnessr/articles/extending.html#tool)) |

## Warnings

The run goes on after each of these.

### Settings and requests

| Class | Given when |
|----|----|
| `gr_clamped`, `hr_param_clamped` | a setting moved to its nearest bound ([schemas](https://elkronos.github.io/harnessr/articles/extending.html#parameter-schemas)) |
| `gr_bad_setting` | [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) got a `max_output` that is not one number, and used the model’s limit |
| `hr_temperature_dropped`, `hr_effort_unsent` | you asked for a temperature or an effort that the model was not sent |
| `gr_effort_unknown` | harnessr does not know the effort level, and sent it as given |
| `hr_reply_incomplete` | the provider ended a reply early, for a reason other than the output cap |
| `gr_ellmer_model` | a call named a model other than the one the ellmer chat was built with |
| `gr_ellmer_temperature`, `gr_effort_unsupported`, `gr_ellmer_max_output`, `gr_ellmer_schema` | an ellmer chat cannot take this setting per call |
| `gr_ellmer_roles` | a conversation could not be given to an ellmer chat turn by turn, so it went as one user message: it ends with an assistant message, or the installed ellmer lacks the turns needed |
| `gr_embed_fallback`, `gr_backend_no_embeddings` | word-overlap vectors replaced embeddings: the request failed, or the client has no way to embed |
| `gr_parallel_unavailable` | requests or documents were to run in parallel and run one at a time: the future and future.apply packages are missing, or the batch could not be sent to the workers. The message says which |
| `hr_listener_error` | the listener or progress file of [`hr_watch()`](https://elkronos.github.io/harnessr/reference/hr_watch.md) failed ([following a run](https://elkronos.github.io/harnessr/articles/runs.html#watch)) |

### Limits, prices and stored replies

| Class | Given when |
|----|----|
| `gr_unknown_model` | the registry does not hold the model id, under the default `unknown_model_action = "warn"` |
| `hr_unpriced_model` | a request went to a model with no price under a spending limit, once per model per session ([models with no price](https://elkronos.github.io/harnessr/articles/runs.html#models-with-no-price)) |
| `hr_stale_price` | a cost was computed from old prices, once per model per session ([stale prices](https://elkronos.github.io/harnessr/articles/models.html#when-prices-go-stale)) |
| `hr_cache_write_price` | a request writes to the Messages API’s prompt cache, and the model has no `cache_write_usd`, or one below the one-hour rate under `prompt_cache = "1h"` |
| `gr_call_cap`, `gr_cost_cap` | a batch of requests cannot all fit under the limits |
| `gr_parallel_share` | one item of a parallel batch had a later request refused by its share ([parallel batches](https://elkronos.github.io/harnessr/articles/runs.html#parallel-batches)) |
| `hr_budget_stopped` | a benchmark’s limits stopped some of its runs ([its governor](https://elkronos.github.io/harnessr/articles/runs.html#set-governor)) |
| `hr_legacy_key` | a cache or a replay matched a reply by an older key ([older caches](https://elkronos.github.io/harnessr/articles/runs.html#older-caches)) |
| `gr_replay_no_embeddings` | a replay uses word-overlap vectors, since a trace keeps none ([embeddings in a replay](https://elkronos.github.io/harnessr/articles/runs.html#embeddings-in-a-replay)) |
| `hr_overflow_refit_failed` | your `on_overflow` function failed, or gave nothing [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) can send ([the setting](https://elkronos.github.io/harnessr/articles/context.html#set-overflow)) |

### Documents and chains

| Class | Given when |
|----|----|
| `gr_path_as_text` | a string that looks like a path to a file was read as the text of the document ([your first question](https://elkronos.github.io/harnessr/articles/harnessr.html#your-first-question)), or some lines of a vector are files |
| `gr_segment_fallback` | a segmenter could not work as asked, so some or all of its chunks were made in a simpler way: it needs a client and had none, the file has no pages, or replies of the model could not be used |
| `gr_rerank_degraded` | no rerank score was usable, so the ranking before it was kept |
| `gr_iterative_degraded` | the `iterative` reader’s first step failed, so it answered from the first retrieval |
| `gr_ensemble_degenerate` | the members of an ensemble read the same text, so their agreement is no evidence |
| `gr_duplicate_recipe` | two recipes of [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) are the same, and one was run |
| `gr_bad_correct` | the `correct` function of [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md) failed ([comparing what recipes cost](https://elkronos.github.io/harnessr/articles/runs.html#comparing-what-recipes-cost)) |
| `gr_ocr_unavailable` | a page or an image needs OCR and the packages for it are not installed |
| `gr_unclear_dropped` | a screening saved before version 0.7.0 does not say which records go on, so its unclear ones are not read ([`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)) |
| `hr_chain_gap` | a step takes chunks and no step before it returns them ([checks when a chain is built](https://elkronos.github.io/harnessr/articles/compose.html#what-a-chain-checks-when-it-is-built)) |
| `hr_same_config` | two arms of a benchmark have the same configuration |

## Signals that are neither

harnessr signals these conditions while it goes on. You can catch them
with [`tryCatch()`](https://rdrr.io/r/base/conditions.html), or watch
them with
[`withCallingHandlers()`](https://rdrr.io/r/base/conditions.html);
without a handler nothing shows.

| Class | Signalled when |
|----|----|
| `hr_budget_refused` | a limit stopped a request, for each such request. [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md) then returns a result with `refused = TRUE` ([the governor](https://elkronos.github.io/harnessr/articles/runs.html#every-request-is-checked-before-it-is-sent)) |
| `hr_model_not_allowed` | added to the one above when the model is not in `allowed_models` |
| `hr_context_overflow` | a provider refused a prompt as longer than the model’s window. The failed result has the same name in `$error_class`, and `$overflow` holds the local count and the window ([a refused long prompt](https://elkronos.github.io/harnessr/articles/context.html#overflow)) |

## Next

- [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md):
  a call, its result and how a failed one looks.
- [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md):
  the limits behind most refusals.
- [`vignette("workflows")`](https://elkronos.github.io/harnessr/articles/workflows.md):
  what to do when a workflow stops.
- [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md):
  why a run failed, read from its trace.
