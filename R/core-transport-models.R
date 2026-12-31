# core-transport-models.R: model registry and context-budget arithmetic.
#
# WHY THIS FILE EXISTS
# The old `get_model_limits()` was an if/else ladder with three failure modes:
#
#   1. `grepl("gpt-4", model)` swallowed every 128k-context 4-series model into
#      an 8192-token window, over-chunking documents by ~26x.
#   2. Any unrecognised id fell through to `context_window = 4096,
#      output_tokens = 4096`. Since budgets were computed as
#      `context - output - overhead`, unknown models produced a NEGATIVE budget.
#      Downstream, `split(tokens, ceiling(seq_along(tokens) / -54))` reversed the
#      document and `chunk_text_minimal(text, -2000)` emitted one chunk, and
#      therefore one API call, PER WORD.
#   3. The list was hard-coded, so it went stale the day it was written and
#      there was no way for a user to correct it.
#
# The replacement is a data-driven registry with explicit match precedence
# (exact id > alias > family regex > default), user extension via
# `hr_register_model()`, and a budget function that is mathematically incapable
# of returning a non-positive value. It errors with an actionable message
# instead.

# Built-in models: limits only, read from inst/extdata/models.csv at load
# time. harnessr ships no prices because providers change them more often
# than the package is released, and a stale price is worse than none: a
# spending limit would hold the wrong figure. Users set prices with
# hr_register_model() or hr_load_models(). `as_of` is the month the limits
# were last checked. The entries keep the shape they had when they were
# written in R, with `input_usd` and `output_usd` NA. The reading and
# checking is in core-transport-models-file.R.
.gr_seed_models <- function(file = system.file("extdata", "models.csv", package = "harnessr")) {
  models_file_seed(file)
}

# Family patterns, tried in order, only after exact and alias lookup fail.
# Each carries `certain = FALSE` so callers can tell a guess from a fact.
.gr_seed_patterns <- function() {
  list(
    # Claude: limits and effort levels as Anthropic documents them for the
    # current families. Thinking off is not guessed: it differs by model.
    list(pattern = "^claude-(fable|mythos)-[5-9]", context_window = 1000000L, max_output = 128000L,
         reasoning = TRUE, supports_temperature = FALSE, family = "anthropic",
         effort_levels = "low|medium|high|xhigh|max", thinking_off = "none"),
    list(pattern = "^claude-(opus|sonnet|haiku)-[5-9]", context_window = 1000000L,
         max_output = 128000L, reasoning = TRUE, supports_temperature = FALSE,
         family = "anthropic", effort_levels = "low|medium|high|xhigh|max"),
    list(pattern = "^claude-(opus|sonnet)-4-[6-9]", context_window = 1000000L,
         max_output = 128000L, reasoning = TRUE, supports_temperature = FALSE,
         family = "anthropic"),
    # Older families, newest first, so a dated id such as
    # "claude-opus-4-1-20250805" takes its own family's limits. Anthropic's
    # published figures; the catch-all after them is the smallest output of
    # any Claude model, so a guess never asks for more than a model gives.
    list(pattern = "^claude-opus-4-5", context_window =  200000L, max_output =  64000L,
         reasoning = TRUE, supports_temperature = FALSE, family = "anthropic",
         effort_levels = "low|medium|high"),
    list(pattern = "^claude-(sonnet|haiku)-4-5", context_window = 200000L, max_output = 64000L,
         reasoning = FALSE, supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-opus-4-1", context_window =  200000L, max_output =  32000L,
         supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-opus-4",   context_window =  200000L, max_output =  32000L,
         supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-sonnet-4", context_window =  200000L, max_output =  64000L,
         supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-3-7-sonnet", context_window = 200000L, max_output = 64000L,
         supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-3-5-",     context_window =  200000L, max_output =   8192L,
         supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-3-",       context_window =  200000L, max_output =   4096L,
         supports_temperature = FALSE, family = "anthropic"),
    list(pattern = "^claude-",         context_window =  200000L, max_output =   4096L,
         supports_temperature = FALSE, family = "anthropic"),
    # The chat snapshots of GPT-5 ("gpt-5-chat-latest", "gpt-5.1-chat-latest")
    # are not reasoning models: they take a temperature and no reasoning
    # effort. Before ^gpt-5, which would make them reasoning models.
    list(pattern = "^gpt-5(\\.[0-9]+)?-chat", context_window = 128000L, max_output = 16384L,
         reasoning = FALSE, supports_temperature = TRUE, family = "openai"),
    list(pattern = "^gpt-5\\.6",       context_window = 1050000L, max_output = 128000L,
         reasoning = TRUE,  supports_temperature = FALSE),
    list(pattern = "^gpt-5",           context_window =  400000L, max_output = 128000L,
         reasoning = TRUE,  supports_temperature = FALSE),
    list(pattern = "^o[1-9]",          context_window =  200000L, max_output = 100000L,
         reasoning = TRUE,  supports_temperature = FALSE),
    list(pattern = "^gpt-4\\.1",       context_window = 1047576L, max_output =  32768L),
    list(pattern = "^gpt-4o",          context_window =  128000L, max_output =  16384L),
    list(pattern = "^gpt-4-turbo",     context_window =  128000L, max_output =   4096L),
    list(pattern = "^gpt-4",           context_window =    8192L, max_output =   4096L),
    list(pattern = "^gpt-3\\.5",       context_window =   16385L, max_output =   4096L),
    list(pattern = "^text-embedding",  context_window =    8191L, max_output =      0L,
         kind = "embedding", dimensions = 1536L)
  )
}

# Families read from a model id's prefix, for a model whose entry names
# none. Only developers whose ids say who made them are listed.
.hr_family_prefixes <- c(
  "^claude" = "anthropic", "^anthropic[./:]" = "anthropic", "^gpt-" = "openai",
  "^o[1-9]" = "openai", "^text-embedding" = "openai", "^chatgpt" = "openai",
  "^gemini" = "google", "^gemma" = "google", "^llama" = "meta", "^mistral" = "mistral",
  "^qwen" = "alibaba", "^deepseek" = "deepseek", "^grok" = "xai"
)

#' Whether a request to a model carries a temperature: its profile's
#' `supports_temperature`, and nothing else.
#'
#' The rule was "a reasoning model, or one that takes none", which made the
#' flag dead for every reasoning model: one registered with `reasoning = TRUE,
#' supports_temperature = TRUE` was still sent no temperature, so whether such
#' a model takes one could not be tested, and a comparison meant to run at
#' temperature 0 ran at the provider's default. Refusing a temperature is a
#' property of the OpenAI reasoning models, which the built-in rows and
#' patterns record as `supports_temperature = FALSE`; it is not a property of
#' reasoning models as such. A profile with no flag takes none.
#' @noRd
model_takes_temperature <- function(info) {
  isTRUE(info[["supports_temperature", exact = TRUE]])
}

#' The family of a model: its registry entry's `family`, else one read from
#' the id's prefix, else NA. Quiet: an id the registry does not know is not
#' warned about here.
#' @noRd
model_family <- function(model) {
  model <- as_chr1(model, NA_character_)
  if (is.na(model) || !nzchar(model)) return(NA_character_)
  # The id as given, then without a gateway's prefix ("openai/gpt-5",
  # "us.anthropic.claude-opus-4-1-20250805-v1:0").
  bare <- model_bare_id(model)
  ids <- c(model, if (!is.na(bare)) bare)
  for (id in ids) {
    found <- model_exact(id)
    fam <- as_chr1(found$entry$family, NA_character_)
    if (!is.na(fam)) return(fam)
  }
  for (id in tolower(c(ids, sub("^.*/", "", model)))) {
    for (p in names(.hr_family_prefixes)) {
      if (grepl(p, id, perl = TRUE)) return(.hr_family_prefixes[[p]])
    }
  }
  NA_character_
}

.gr_aliases <- list(
  "gpt-5.6"     = "gpt-5.6-sol",
  "gpt-4o-2024-08-06"      = "gpt-4o",
  "chatgpt-4o-latest"      = "gpt-4o",
  "gpt-4o-mini-2024-07-18" = "gpt-4o-mini",
  "gpt-3.5-turbo-1106"     = "gpt-3.5-turbo",
  "gpt-3.5-turbo-0125"     = "gpt-3.5-turbo",
  "gpt-3.5-turbo-16k"      = "gpt-3.5-turbo"
)

# Conservative last resort. Deliberately small context but a *proportionate*
# output reserve, so `hr_budget()` can never go negative on this path.
.gr_unknown_model <- list(
  context_window = 128000L, max_output = 4096L, input_usd = NA_real_,
  output_usd = NA_real_, reasoning = FALSE, supports_temperature = TRUE,
  kind = "chat", dimensions = NA_integer_, certain = FALSE, as_of = NA_character_,
  cached_input_usd = NA_real_, cache_write_usd = NA_real_, effective_window = NA_integer_,
  family = NA_character_, effort_levels = NA_character_, thinking_off = NA_character_
)

#' Register a model, or set the prices of a known one
#'
#' Use this to add a model the registry does not know, to correct a built-in
#' entry, or to give a model its prices. harnessr ships each built-in model's
#' limits but no prices, because providers change prices more often than the
#' package is released: cost estimates and the `max_cost_usd` limit use the
#' prices you set here or with [hr_load_models()]. Registered entries take
#' precedence over everything built in. The prices last for the current R
#' session: call `hr_register_model()` again in each new one, for example from a
#' script or your .Rprofile. A spending limit does not cover a model without
#' prices (see [hr_governor()]).
#'
#' Give both `context_window` and `max_output` to register a model in full:
#' every other argument you leave out takes its default. Leave either limit
#' out to change the model's current entry, built in or registered: the new
#' entry keeps every value you leave out. That is how you price a built-in
#' model without restating its limits.
#'
#' The entry's `as_of`, shown by [hr_models()], is the current month. An entry
#' you change without giving new prices keeps the month of its old ones. If
#' you give only some of its prices, such as
#' `cached_input_usd` alone, the prices you leave out are as old as before, so
#' the entry keeps their month too. An alias such as `"chatgpt-4o-latest"`
#' takes its entry from its target: set the prices on the target. Once prices are older than
#' `hr_options("price_max_age_days")` (120 days by default), the first cost
#' computed from them in a session warns with class `hr_stale_price`.
#'
#' @param id Model id string, exactly as the API expects it.
#' @param context_window Total context window in tokens. Leave it out to keep
#'   the current entry's.
#' @param max_output Maximum tokens the model will emit in one response. Leave
#'   it out to keep the current entry's.
#' @param input_usd,output_usd Price in US dollars per million tokens for
#'   cost estimates and the `max_cost_usd` limit. Give one finite number of
#'   zero or more for each price, including cache rates. Use `NA` for an
#'   unknown price. A chat model needs both input and output prices for
#'   the cost estimate. Give both or neither. An embedding model needs only
#'   `input_usd`. A price you leave out keeps its current value if you change
#'   an existing entry.
#' @param reasoning Whether this is a reasoning model. Only a reasoning
#'   model is sent a reasoning effort (`effort` in [hr_call()] and
#'   [gr_read_spec()], `model.effort` in [hr_config()]); for any other model
#'   the effort is left out of the request, since such a model refuses it.
#' @param supports_temperature Whether the API accepts `temperature` for this
#'   model. This flag alone decides whether a request carries one: a model
#'   registered with `supports_temperature = FALSE` is sent none, whatever
#'   the call asked for. `TRUE` by default, except for a reasoning model: a
#'   call giving `reasoning = TRUE` and no `supports_temperature` registers
#'   `FALSE`, since the OpenAI reasoning models refuse a temperature, unless
#'   the model already is a reasoning model, which keeps the flag it has
#'   whether or not the limits are given again. Give
#'   `supports_temperature = TRUE` beside `reasoning = TRUE` for a reasoning
#'   model that takes one (several served through OpenAI-compatible gateways
#'   do).
#' @param kind `"chat"` or `"embedding"`.
#' @param dimensions Embedding dimensionality, for `kind = "embedding"`.
#' @param cached_input_usd Price per 1M input tokens the provider served from
#'   its prompt cache, where that is billed at its own rate. `NA` (the
#'   default) prices them as other input tokens, which never undercounts.
#' @param cache_write_usd Price per 1M input tokens the provider wrote to its
#'   prompt cache, where writing is billed at its own rate (Anthropic bills a
#'   five-minute write at 1.25 times the input price). `NA` (the default)
#'   prices them at 1.25 times `input_usd`, in the recorded cost and in what a
#'   Messages client's request is held to a spending limit at. That client
#'   warns of the assumed rate once per model (class `hr_cache_write_price`).
#' @param effective_window The length in tokens up to which the model was
#'   measured to use its context well, as [hr_probe_window()] measures it;
#'   `NA` (the default) when not measured. At most `context_window`.
#' @param family The model's family, a lower-case name such as `"openai"`
#'   or `"anthropic"`: models from one developer share one. A judge from the
#'   family of the model it grades is warned about (class
#'   `hr_judge_same_family`), since such judges agree with each other more
#'   than with people. `NA` (the default) when not known; a family is then
#'   read from the id's prefix where one is known (`claude` is `"anthropic"`,
#'   `gpt-`, `o1` and `text-embedding` are `"openai"`, `gemini` is
#'   `"google"`).
#' @param effort_levels The reasoning efforts the model accepts, such as
#'   `c("low", "medium", "high")`. A call asking this model for another
#'   effort stops before it is sent, with class `gr_bad_setting`, rather than
#'   being refused by the provider. `NA` (the default) when not known: any
#'   effort is then sent as given.
#' @param thinking_off How the model turns thinking off, for
#'   `model.thinking = "off"` in [hr_config()] on the Messages API:
#'   `"disabled"` sends `thinking = {type: "disabled"}`, `"between_tools"`
#'   sends that type, and `"none"` means the model cannot turn thinking off,
#'   so a run asking it to stops before its first request. `NA` (the default)
#'   when not known, which sends `"disabled"`.
#' @return Invisibly, `id`.
#' @seealso [hr_load_models()] to register many models from a file,
#'   [hr_models()] to see the registry, [hr_model_info()] for lookup and its
#'   `certain` flag, [hr_budget()], [hr_estimate_cost()],
#'   `vignette("models")`, section "Adding a model or changing one"
#' @family cost and token functions
#' @export
#' @examples
#' hr_register_model("my-local-llama", context_window = 32768, max_output = 4096)
#' hr_model_info("my-local-llama")[c("context_window", "source", "certain")]
#'
#' # Without prices, the cost cap cannot be checked; harnessr says so rather
#' # than assuming the run is free.
#' is.na(hr_estimate_cost("my-local-llama", 1000, 500))
#'
#' # Price a built-in model and keep its limits. The figures are illustrative:
#' # use your provider's current prices.
#' hr_register_model("gpt-4o-mini", input_usd = 0.15, output_usd = 0.60)
#' hr_model_info("gpt-4o-mini")[c("context_window", "input_usd", "output_usd")]
hr_register_model <- function(id, context_window, max_output,
                              input_usd = NA_real_, output_usd = NA_real_,
                              reasoning = FALSE, supports_temperature = TRUE,
                              kind = c("chat", "embedding"), dimensions = NA_integer_,
                              cached_input_usd = NA_real_, cache_write_usd = NA_real_,
                              effective_window = NA_integer_, family = NA_character_,
                              effort_levels = NA_character_, thinking_off = NA_character_) {
  plain_args()
  if (!missing(kind)) kind <- match.arg(kind)
  if (!is_nonblank(id)) gr_abort("`id` must be a non-empty string.")
  # Only the arguments the caller gave: what is left out is either a default
  # (a full registration) or kept from the current entry (a change to one).
  args <- c("context_window", "max_output", "input_usd", "output_usd", "reasoning",
            "supports_temperature", "kind", "dimensions", "cached_input_usd", "cache_write_usd",
            "effective_window", "family", "effort_levels", "thinking_off")
  supplied <- intersect(args, names(as.list(match.call())[-1]))
  env <- environment()
  given <- stats::setNames(lapply(supplied, function(nm) get(nm, envir = env, inherits = FALSE)),
                           supplied)
  # A model first made a reasoning model with no `supports_temperature`
  # given is registered as taking none: model_entry() applies that, for
  # this function and for a models file alike.
  # The error names this call, not the helper that found the problem.
  here <- sys.call()
  entry <- tryCatch(model_entry(id, given), gr_error = function(e) {
    e$call <- here
    stop(e)
  })
  registry_set("models", id, entry, state = hr_state)
  invisible(id)
}

#' Look up a model's capabilities
#'
#' Resolution order: user-registered exact id, built-in exact id, alias, the
#' same three for the id without a gateway's prefix, family regex (on the id,
#' then on the id without the prefix), then a conservative default. The
#' returned list always carries `certain`, which is `FALSE` when the answer
#' came from a regex or the default. Verify such an entry before you rely on
#' it for cost control.
#'
#' A gateway's prefix is what LiteLLM, OpenRouter or a cloud adds to a
#' provider's id: everything up to the last `/` (`"openai/gpt-5"`,
#' `"azure/gpt-5"`, `"anthropic/claude-opus-5-5"`), Amazon Bedrock's
#' `"anthropic."` with or without a region in front (`"us."`, `"eu."`,
#' `"global."`) and its version suffix (`"-v1:0"`), and Vertex AI's `@` date.
#' The entry found under the bare id is returned with `id` the id as given,
#' and `lookup_id` the bare id; the request still sends the id as given. A
#' built-in entry found this way is `certain`. A registered one is not, and
#' warns with class `gr_unknown_model`, because a gateway can charge another
#' price than the one registered for the bare id: register the gateway's id
#' to be sure.
#'
#' An alias (`"chatgpt-4o-latest"`, say) takes the entry of the model it names,
#' a registered override of that model included, and reports the alias as its
#' `id`. A family-regex match and the default both warn with class
#' `gr_unknown_model`; under `hr_options(unknown_model_action = "error")` both
#' stop instead, because neither id is in the registry.
#'
#' @param model Model id, or `NULL` (the default) for the session's,
#'   `hr_options("model")`.
#' @return A named list: `id`, `context_window`, `max_output`, `input_usd`,
#'   `output_usd` and `cached_input_usd` (per 1M tokens, used by
#'   [hr_estimate_cost()]), `reasoning`, `supports_temperature`, `kind`,
#'   `dimensions`, `as_of`, `effective_window` (`NA` unless measured), `certain`,
#'   `source` (`"registered"`, `"builtin"`, `"alias"`, `"pattern:..."` or
#'   `"default"`), and `lookup_id`, the id the entry was found under: `id`
#'   itself, or `id` without a gateway's prefix. The list also has
#'   `cache_write_usd`, `family`, `effort_levels` and `thinking_off`.
#'
#'   The prices are `NA` for a built-in model until you set them with
#'   [hr_register_model()] or [hr_load_models()], also when `certain` is `TRUE`.
#'   A spending limit does not hold for a model without them.
#' @seealso [hr_register_model()], [hr_models()], [hr_budget()],
#'   `vignette("models")`, section "One model: `hr_model_info()`"
#' @family cost and token functions
#' @export
#' @examples
#' hr_model_info("gpt-4o")[c("context_window", "max_output", "certain")]
#'
#' # A gateway's spelling of a known model finds the model's entry.
#' hr_model_info("openai/gpt-5")[c("id", "lookup_id", "context_window", "certain")]
#'
#' # An unrecognised id warns and falls back to conservative limits.
#' suppressWarnings(hr_model_info("some-model-from-next-year")$certain)
hr_model_info <- function(model = NULL) {
  model <- as_chr1(model %||% hr_options("model"))
  if (!nzchar(model)) gr_abort("`model` must be a non-empty string.")

  found <- model_exact(model)
  if (!is.null(found)) {
    found$entry$lookup_id <- model
    return(found$entry)
  }
  # A gateway's spelling of a known model: "openai/gpt-5",
  # "us.anthropic.claude-opus-4-1-20250805-v1:0". The id the request sends is
  # left as it was; only the lookup uses the bare id.
  bare <- model_bare_id(model)
  if (!is.na(bare)) {
    found <- model_exact(bare)
    if (!is.null(found)) {
      out <- found$entry
      out$id <- model
      out$lookup_id <- bare
      # A built-in entry holds limits only, and a gateway serves a model with
      # its limits. A registered entry can hold prices, and a gateway can
      # charge another price than the provider (a regional endpoint, a
      # reseller's margin): that is not known, so it is not certain.
      out$certain <- !found$registered
      if (found$registered) {
        model_unknown(sprintf(paste0(
          "Model '%s' is not in the registry; using the registered entry of '%s', its id ",
          "without the gateway's prefix. A gateway can price a model differently: register ",
          "'%s' with hr_register_model() to confirm its prices and limits."),
          model, bare, model))
      }
      return(out)
    }
  }
  for (id in c(model, if (!is.na(bare)) bare)) {
    for (p in hr_state$model_patterns) {
      if (!grepl(p$pattern, id, perl = TRUE)) next
      out <- utils::modifyList(.gr_unknown_model, p[setdiff(names(p), "pattern")])
      out$id <- model; out$certain <- FALSE; out$source <- paste0("pattern:", p$pattern)
      out$lookup_id <- id
      # A family match is a GUESS. Say so: the gpt-4 catch-all assigns an
      # 8192-token window, and silently applying that to a 128k model
      # over-chunks the document by ~20x and multiplies the API calls to match.
      # The option is "what to do when an id is not in the registry", and a
      # family match is not in the registry either. It used to be read only
      # after the patterns, so a typo such as "gpt-5.6-tera" matched ^gpt-5 and
      # ran under the setting chosen to stop exactly that, with a guessed
      # window and no price, so no enforceable spending limit.
      model_unknown(sprintf(paste0("Model '%s' is not in the registry; matched family pattern '%s' ",
                                   "-> %d-token context, %d-token output. Verify with ",
                                   "hr_model_info('%s'), and correct it with hr_register_model() ",
                                   "if that is wrong."),
                            model, p$pattern, out$context_window, out$max_output, model))
      return(out)
    }
  }
  model_unknown(sprintf(paste0("Model '%s' is not in the registry. Falling back to a conservative ",
                               "%d-token context with a %d-token output reserve. Register the real ",
                               "limits with hr_register_model('%s', context_window = ..., max_output = ...) ",
                               "so budgets and cost estimates are correct."),
                        model, .gr_unknown_model$context_window, .gr_unknown_model$max_output,
                        model))
  out <- .gr_unknown_model
  out$id <- model; out$source <- "default"; out$lookup_id <- model
  out
}

#' Warn that a model id is not in the registry, or stop under
#' hr_options(unknown_model_action = "error").
#' @noRd
model_unknown <- function(msg) {
  if (identical(hr_options("unknown_model_action"), "error")) {
    gr_abort(msg, class = "gr_unknown_model")
  }
  gr_warn(msg, class = "gr_unknown_model")
}

#' The registry entry of an id by exact lookup: registered, built in, then
#' alias. A list with `entry` (as hr_model_info() returns it) and
#' `registered` (whether the entry came from hr_register_model() or a models
#' file), or NULL when the id is in none of them.
#' @noRd
model_exact <- function(model) {
  if (!is.null(hr_state$models[[model]])) {
    return(list(entry = utils::modifyList(.gr_unknown_model,
                                          c(hr_state$models[[model]],
                                            list(certain = TRUE, source = "registered"))),
                registered = TRUE))
  }
  seeded <- hr_state$seed_models %||% list()
  if (!is.null(seeded[[model]])) {
    return(list(entry = utils::modifyList(.gr_unknown_model,
                                          c(seeded[[model]],
                                            list(certain = TRUE, source = "builtin"))),
                registered = FALSE))
  }
  # An alias resolves to its target as the target itself would: a registered
  # override first. Looking in the built-ins alone kept charging the stale
  # built-in price for "chatgpt-4o-latest" after hr_register_model("gpt-4o")
  # corrected it, so a spending limit allowed twice the intended spend. The id
  # is set after the merge: c(target, list(id = alias)) held two `id`
  # elements, and the target's won.
  alias <- .gr_aliases[[model]]
  if (is.null(alias)) return(NULL)
  registered <- !is.null(hr_state$models[[alias]])
  target <- hr_state$models[[alias]] %||% seeded[[alias]]
  if (is.null(target)) return(NULL)
  out <- utils::modifyList(.gr_unknown_model, target)
  out$id <- model; out$certain <- TRUE; out$source <- "alias"
  list(entry = out, registered = registered)
}

#' A model id without the spelling a gateway or cloud adds, or NA when it
#' has none.
#'
#' Removed, in turn: everything up to the last "/" (LiteLLM's "openai/gpt-5"
#' and "azure/gpt-5", OpenRouter's "anthropic/claude-opus-5-5"); Amazon
#' Bedrock's "anthropic." with a region in front ("us.", "eu.", "apac.",
#' "global." and the like) and its version at the end ("-v1:0"); and
#' Vertex AI's "@" date ("claude-opus-4-1@20250805").
#' @noRd
model_bare_id <- function(model) {
  model <- as_chr1(model, NA_character_)
  if (is.na(model)) return(NA_character_)
  id <- sub("^.*/", "", model)
  bedrock <- "^([a-z]{2,6}(-[a-z]+)?\\.)?(anthropic|openai)\\."
  if (grepl(bedrock, id, perl = TRUE)) {
    id <- sub(bedrock, "", id, perl = TRUE)
    id <- sub("-v[0-9]+(:[0-9]+)?$", "", id, perl = TRUE)
    id <- sub(":[0-9]+$", "", id, perl = TRUE)
  }
  id <- sub("@[^@]*$", "", id)
  if (!nzchar(id) || identical(id, model)) NA_character_ else id
}

#' Context and output limits for a model
#'
#' A two-field convenience wrapper over [hr_model_info()].
#'
#' @param model Model id.
#' @return A list with two elements: `context_window` and `output_tokens`.
#'   The second name differs from [hr_model_info()]'s `max_output`. A
#'   measured effective window is in [hr_model_info()] and [hr_models()].
#' @seealso [hr_model_info()], [hr_budget()],
#'   `vignette("models")`, section "Two limits: `hr_model_limits()`"
#' @family cost and token functions
#' @export
#' @examples
#' hr_model_limits("gpt-4o")
hr_model_limits <- function(model = NULL) {
  info <- hr_model_info(model)
  list(context_window = info$context_window, output_tokens = info$max_output)
}

#' List every known model
#' @return A data frame with `id`, `kind`, `context_window`, `max_output`,
#'   `reasoning`, `input_usd_per_1m`, `output_usd_per_1m`, `as_of`,
#'   `cached_input_usd_per_1m`, `cache_write_usd_per_1m`, `effective_window` (`NA`
#'   unless measured with [hr_probe_window()]), `family`, `effort_levels`
#'   and `thinking_off` (see [hr_register_model()]). Built-in models have no prices, so their
#'   price columns are `NA` until you set them. `as_of` is the month a
#'   built-in model's limits were last checked, or the month a registered
#'   entry was recorded; check an entry with an old date against the
#'   provider's figures.
#' @seealso [hr_model_info()], [hr_register_model()], [hr_load_models()],
#'   `vignette("models")`, section "The registry's entry for a model"
#' @family cost and token functions
#' @export
#' @examples
#' subset(hr_models(), kind == "chat")[, c("id", "context_window", "as_of")]
hr_models <- function() {
  all <- utils::modifyList(hr_state$seed_models %||% list(), hr_state$models %||% list())
  if (!length(all)) return(data.frame())
  df <- do.call(rbind, lapply(names(all), function(nm) {
    e <- utils::modifyList(.gr_unknown_model, all[[nm]])
    data.frame(id = nm, kind = as_chr1(e$kind, NA_character_),
               context_window = as_int1(e$context_window),
               max_output = as_int1(e$max_output), reasoning = isTRUE(e$reasoning),
               input_usd_per_1m = as_num1(e$input_usd),
               output_usd_per_1m = as_num1(e$output_usd),
               as_of = as_chr1(e$as_of, NA_character_),
               cached_input_usd_per_1m = as_num1(e$cached_input_usd),
               cache_write_usd_per_1m = as_num1(e$cache_write_usd),
               effective_window = as_int1(e$effective_window),
               family = as_chr1(e$family, NA_character_),
               effort_levels = as_chr1(e$effort_levels, NA_character_),
               thinking_off = as_chr1(e$thinking_off, NA_character_),
               stringsAsFactors = FALSE)
  }))
  df <- df[order(df$kind, df$id), , drop = FALSE]
  rownames(df) <- NULL
  df
}

#' Estimate the USD cost of a set of calls
#'
#' @param model Model id.
#' @param input_tokens,output_tokens Token counts (scalars or vectors; vectors
#'   are summed).
#' @param cached_input_tokens How many of `input_tokens` the provider served
#'   from its prompt cache. They are priced at the model's `cached_input_usd`
#'   when it has one, and as other input tokens when it does not.
#' @param cache_write_tokens How many of `input_tokens` the provider wrote to
#'   its prompt cache. They are priced at the model's `cache_write_usd` when it
#'   has one, and at 1.25 times its `input_usd` when it does not. Cached and
#'   written tokens together are at most `input_tokens`.
#' @return A single numeric USD figure, or `NA_real_` when the model has no
#'   pricing in the registry, or no output price and `output_tokens` above zero
#'   (an embedding model's missing output price counts as zero, since it
#'   produces no output tokens). harnessr ships no prices: set them with
#'   [hr_register_model()] or [hr_load_models()]. If the model's prices are older than
#'   `hr_options("price_max_age_days")` (120 days by default, counted from the
#'   first day of their `as_of` month), the first figure computed from them in
#'   a session warns with class `hr_stale_price`.
#'
#'   With `detail = TRUE`, a one-row data frame instead: `model`, `usd` (the
#'   same figure), `priced` (whether the model has a price), `as_of` (the
#'   month of its prices, `NA` without one) and `certain` (`FALSE` when the
#'   model's registry entry is a family guess or the default; see
#'   [hr_model_info()]).
#' @param detail `FALSE` (the default) for the figure alone; `TRUE` for a
#'   data frame that also says where the prices came from.
#' @seealso [hr_model_info()], [hr_register_model()], [hr_trace_summary()],
#'   `vignette("models")`, section "Reading a cost estimate: `hr_estimate_cost()`"
#' @family cost and token functions
#' @export
#' @examples
#' # harnessr ships no prices, so a built-in model's cost is NA until you set
#' # them; harnessr does not report an unpriced run as free.
#' hr_estimate_cost("gpt-4o", input_tokens = 120000, output_tokens = 4000)
#'
#' # Set the prices you pay. These figures are illustrative: use your
#' # provider's current prices, in USD per million tokens.
#' hr_register_model("gpt-4o", input_usd = 2.50, output_usd = 10)
#' hr_estimate_cost("gpt-4o", input_tokens = 120000, output_tokens = 4000)
#'
#' # The source and month of the figure's prices.
#' hr_estimate_cost("gpt-4o", 120000, 4000, detail = TRUE)
hr_estimate_cost <- function(model, input_tokens, output_tokens = 0, cached_input_tokens = 0,
                             detail = FALSE, cache_write_tokens = 0) {
  plain_args()
  if (!is.logical(detail) || length(detail) != 1L || is.na(detail)) {
    gr_abort("`detail` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (detail) {
    usd <- hr_estimate_cost(model, input_tokens, output_tokens, cached_input_tokens,
                            cache_write_tokens = cache_write_tokens)
    return(data.frame(model = as_chr1(model), usd = usd,
                      price_status(as_chr1(model))[c("priced", "as_of", "certain")],
                      stringsAsFactors = FALSE))
  }
  info <- hr_model_info(model)
  usd <- token_cost_usd(info, input_tokens, output_tokens, cached_input_tokens, cache_write_tokens)
  if (!is.na(usd)) warn_stale_price(model, info)
  usd
}

#' Pure calculation. A preview must leave the session's price warning
#' available for the next actual estimate.
#' @noRd
token_cost_usd <- function(info, input_tokens, output_tokens, cached_input_tokens = 0,
                           cache_write_tokens = 0) {
  if (is.na(info$input_usd)) return(NA_real_)
  # An UNKNOWN token count is not a zero one. `sum(na.rm = TRUE)` made
  # hr_estimate_cost(m, NA, NA) return 0: a run reported as free because
  # nobody knew what it was. That is the same defect gr_read_many() had, and the
  # rule it settled on: a cost that cannot be computed comes back NA so a total
  # cannot quietly omit it. NULL still means none, because a length-zero sum
  # really is zero; it is NA that means "we do not know".
  usable <- function(x) {
    if (!length(x)) return(0)
    v <- suppressWarnings(as.numeric(x))
    if (anyNA(v) || !all(is.finite(v))) NA_real_ else sum(v)
  }
  tin <- usable(input_tokens); tout <- usable(output_tokens)
  if (is.na(tin) || is.na(tout)) return(NA_real_)
  # A missing output price is unknown, not free. `%|z|% 0` priced every reply
  # at $0, so the preflight saw a number and did not warn that the limit was
  # uncheckable, and the trace counted the input alone. Only an embedding
  # model, which has no output tokens to price, gets zero.
  out_usd <- as_num1(info$output_usd)
  if (is.na(out_usd)) {
    if (tout > 0 && !identical(info$kind, "embedding")) return(NA_real_)
    out_usd <- 0
  }
  # Cached input at its own rate only where the model has one; otherwise it
  # stays in the input count, at the full rate. A count above the input is
  # read as all of the input, and an unknown one as none of it.
  cached <- suppressWarnings(usable(cached_input_tokens))
  cached_usd <- as_num1(info$cached_input_usd)
  usd <- if (is.na(cached_usd) || is.na(cached) || cached <= 0) {
    tin / 1e6 * info$input_usd + tout / 1e6 * out_usd
  } else {
    cached <- min(cached, tin)
    (tin - cached) / 1e6 * info$input_usd + cached / 1e6 * cached_usd + tout / 1e6 * out_usd
  }
  # Cache writes likewise, from what is left of the input once the cached
  # part is taken out, at the extra the write rate adds over the input rate.
  written <- suppressWarnings(usable(cache_write_tokens))
  # With no rate registered, at the one Anthropic documents for a five-minute
  # write: at the input rate the cost was below the bill and a limit was passed.
  write_usd <- as_num1(info$cache_write_usd)
  if (is.na(write_usd)) write_usd <- .hr_cache_5m_write_factor * info$input_usd
  if (!is.na(write_usd) && !is.na(written) && written > 0) {
    taken <- if (is.na(cached_usd) || is.na(cached) || cached <= 0) 0 else min(cached, tin)
    written <- min(written, tin - taken)
    usd <- usd + written / 1e6 * (write_usd - info$input_usd)
  }
  usd
}
