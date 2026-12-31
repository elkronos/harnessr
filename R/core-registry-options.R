# core-registry-options.R: package-private mutable state and user-facing
# options.
#
# The previous codebase kept its document cache in `.GlobalEnv` under
# `.doc_cache`, which leaked between Shiny sessions and could never be cleared.
# All mutable state now lives in one package-private environment, is namespaced,
# and is individually clearable.

gr_defaults <- list(
  verbose             = TRUE,
  tokenizer           = "heuristic",
  model               = "gpt-5.6-terra",
  embedding_model     = "text-embedding-3-small",
  api_base            = "https://api.openai.com/v1",
  # Extra HTTP headers on every request. A corporate gateway in front of OpenAI
  # and Anthropic rarely takes a plain bearer: Azure OpenAI authenticates with
  # `api-key`, API Management wants a subscription key, and most want a
  # correlation or cost-centre id. Set once here and every client inherits it.
  api_headers         = character(0),
  api                 = "responses",   # "responses" | "chat" | "messages"
  temperature         = NULL,          # NULL = let the model decide / omit
  max_retries         = 4L,
  retry_pause_base    = 2,
  request_timeout     = 120,
  # Fraction of the context window left unfilled, to absorb tokenizer error.
  safety_margin       = 0.10,
  # Hard floor on how much room is always left for a completion.
  min_output_tokens   = 256L,
  cache_documents     = TRUE,
  cache_embeddings    = TRUE,
  # Where hr_cache() keeps model responses. NULL means a directory under
  # tempdir(), resolved at call time. A package must not write to a user's
  # filesystem unasked, and a literal tempdir() here would be frozen at install
  # time rather than evaluated per session.
  cache_dir           = NULL,
  # Which registered embedder to use. NULL means "whatever the client brought,
  # otherwise api". The meaning is in the value, so restoring a saved option
  # list cannot change which embedder is chosen.
  embedder            = NULL,
  parallel            = FALSE,
  workers             = 4L,
  # Spending limit per run (USD), checked before the run and before every
  # request. NULL = off.
  max_cost_usd        = 5,
  # Refuse to issue more than this many model calls in one run.
  max_calls           = 400L,
  # Most tokens one run may use, prompts, replies and embedded text. NULL =
  # off. The limit that still holds a model with no price.
  max_tokens_total    = NULL,
  # The largest output cap one request may carry. NULL = off.
  max_output_tokens   = NULL,
  # The models a run may call. NULL = any.
  allowed_models      = NULL,
  # Whether a model with no registered price may be called under a spending
  # limit. On: harnessr ships no prices, so off would refuse every request to
  # a built-in model until its prices are set. Each such model is warned
  # about once per session (warn_unpriced_model()).
  allow_unpriced      = TRUE,
  # Calls and dollars held back from max_calls and max_cost_usd for closing
  # requests (see hr_governor()). 0 = none.
  reserve_calls       = 0L,
  reserve_usd         = 0,
  # What a request does when the provider refuses its prompt as longer than
  # the model's window: "error" returns the failure, or a function of
  # (messages, info) returns a smaller prompt to send once more.
  on_overflow         = "error",
  # Credentials and command steps (see hr_step_command()): more variable-name
  # patterns to hide from the program, the only variables it may see (NULL:
  # all but the hidden ones), a temporary HOME for it, URLs with a password,
  # and masking of key-shaped strings in stored and printed copies.
  command_hide_env    = character(0),
  command_env_keep    = NULL,
  command_temp_home   = FALSE,
  command_hide_url_credentials = FALSE,
  mask_secrets        = FALSE,
  # Whether a request carrying the value of a credential variable is refused
  # before it is sent.
  secret_guard        = FALSE,
  # Whether a request that would reach a model (over HTTP, through ellmer or
  # a backend function) is refused: set by a run that says it is offline, so
  # a mock that calls a real client inside it is stopped.
  offline_only        = FALSE,
  # Prices older than this many days, counted from the first day of their
  # as_of month, warn once per model when a cost is computed from them. NULL =
  # never.
  price_max_age_days  = 120L,
  unknown_model_action = "warn",       # "warn" | "error"
  # Who runs are for and who runs them, recorded on every trace (see
  # hr_trace()). Empty: every field NA unless hr_trace() is given it.
  actor               = list(),
  # Settings that were constants in the code until they were options. Each
  # keeps the constant's value; see .gr_late_options.
  auto_max_tokens     = 50000L,
  auto_room_share     = 0.5,
  auto_threshold      = "fixed",       # "fixed" | "effective_window"
  auto_routes         = list(),
  reasoning_floor     = 2048L,
  output_reserve_share = 0.25,
  near_verbatim_sim   = 0.90,
  near_verbatim_sim_short = 0.95,
  near_verbatim_short_chars = 40L
)

#' The options that were constants in the code until they were declared, and
#' the options added since that change no request. A trace records them only
#' when one is not its default (config_snapshot()), so a trace made at the
#' defaults reads as it did before they existed; and the ones that change a
#' reply or an answer join the cache and store keys only then
#' (nondefault_options()).
#' @noRd
.gr_late_options <- c("auto_max_tokens", "auto_room_share", "auto_threshold", "auto_routes",
                      "reasoning_floor",
                      "output_reserve_share", "near_verbatim_sim", "near_verbatim_sim_short",
                      "near_verbatim_short_chars", "price_max_age_days", "reserve_calls",
                      "reserve_usd", "on_overflow", "command_hide_env", "command_env_keep",
                      "command_temp_home", "command_hide_url_credentials", "mask_secrets",
                      "secret_guard", "offline_only")

#' The session options that are not at their defaults
#'
#' `hr_options_changed()` lists the [hr_options()] of this session that
#' differ from the package's defaults, as text a record can hold: a study
#' folder and a coding run's `run.json` keep it. A header is named without
#' its value and an address is cut to its host, so no credential is in it.
#' Options that only decide what is printed, cached or run side by side are
#' left out.
#'
#' @return A named list of strings, empty when every option is at its
#'   default.
#' @seealso [hr_options()], [hr_experiment()]
#' @family harness
#' @export
#' @examples
#' old <- hr_options(safety_margin = 0.2)
#' hr_options_changed()
#' hr_options(old)
hr_options_changed <- function() {
  opts <- hr_options()
  opts <- opts[setdiff(names(opts), .hr_exp_quiet_options)]
  own <- names(opts)[!vapply(names(opts), function(n) {
    isTRUE(all.equal(opts[[n]], gr_defaults[[n]], check.attributes = FALSE))
  }, logical(1))]
  stats::setNames(lapply(own, function(n) exp_plain_option(n, opts[[n]])), own)
}

#' The options among `names` that are not their default, as a named list.
#' Empty at the defaults, so a key built with it is the key built without it.
#' @noRd
nondefault_options <- function(names = .gr_late_options) {
  out <- list()
  for (nm in names) {
    v <- hr_options(nm)
    if (!isTRUE(all.equal(v, gr_defaults[[nm]], check.attributes = FALSE))) out[nm] <- list(v)
  }
  out
}

#' What each numeric option is allowed to be, checked where it is SET.
#'
#' Every consumer used to invent its own opinion of a bad value, and the
#' opinions pointed the wrong way. `is.finite(max_cost_usd)` as a guard meant NA
#' or a value read from a config file as text removed the cost cap:
#' $710 spent against a $5 ceiling, no warning. The old call-cap check did the same
#' for `max_calls`, and disagreed with `preflight()`, which parsed a character
#' cap and enforced it: one option, two answers. `as.integer(min_output_tokens)`
#' turned 1e10 into NA and `hr_budget()` then raised a bare simpleError.
#'
#' The two kinds are treated differently on purpose. A CEILING (`max_cost_usd`,
#' `max_calls`) is refused when it cannot be compared: falling back to anything
#' would be choosing a limit the user did not set, and every fallback here had
#' meant "no limit". NULL and Inf are the two explicit ways to say "no limit".
#' A TUNING knob keeps its current value, with a warning, when the new one
#' cannot be read, and is clamped into range, as `gr_read_spec()` and
#' `gr_segment_spec()` clamp theirs. `hr_options(workers =
#' parallel::detectCores())` is a normal thing to write, and detectCores() can
#' return NA.
#' @noRd
.gr_option_rules <- list(
  # The ranges are the ones the code that reads each option clamps to:
  # hr_client() for the three request settings, gr_lapply() for `workers`. So
  # a value accepted here is the value used, and a warning's "using N" is true.
  # Each tuning rule says where its default comes from (`evidence`, as an
  # hr_param() does); see the "Where the defaults come from" section of
  # hr_options().
  safety_margin     = list(kind = "tune", lo = 0, hi = 0.5,  whole = FALSE,
                           evidence = list(status = "untested",
                                           source = "Set to absorb local token-count error.")),
  min_output_tokens = list(kind = "tune", lo = 0, hi = 1e6,  whole = TRUE,
                           evidence = list(status = "untested",
                                           source = "Set as a floor for a short reply.")),
  max_retries       = list(kind = "tune", lo = 0, hi = 10,   whole = TRUE,
                           evidence = list(status = "untested",
                                           source = "Set when retries were written.")),
  retry_pause_base  = list(kind = "tune", lo = 0, hi = 60,   whole = FALSE,
                           evidence = list(status = "untested",
                                           source = "Set when retries were written.")),
  request_timeout   = list(kind = "tune", lo = 1, hi = 3600, whole = FALSE,
                           evidence = list(status = "untested",
                                           source = "Set when the HTTP client was written.")),
  workers           = list(kind = "tune", lo = 1, hi = 32,   whole = TRUE,
                           evidence = list(status = "untested",
                                           source = "Set when parallel runs were added.")),
  # NULL is temperature's default ("let the model decide"), so it falls back
  # to NULL; and Inf is out of range for it rather than meaning "no limit",
  # which is the ceilings' meaning and went on the wire as "temperature":"Inf".
  temperature       = list(kind = "tune", lo = 0, hi = 2, whole = FALSE, null_ok = TRUE,
                           evidence = list(status = "untested",
                                           source = "NULL sends none; the model decides.")),
  auto_max_tokens   = list(kind = "tune", lo = 0, hi = 1e7, whole = TRUE,
                           evidence = list(status = "untested", source = paste0(
                             "The constant the code had: about 70 pages of prose, under a ",
                             "twentieth of the default model's window. Not measured."))),
  auto_room_share   = list(kind = "tune", lo = 0, hi = 1, whole = FALSE,
                           evidence = list(status = "untested", source = paste0(
                             "The constant the code had: half the room, the other half for ",
                             "local token-count error. Not measured."))),
  reasoning_floor   = list(kind = "tune", lo = 0, hi = 1e6, whole = TRUE,
                           evidence = list(status = "untested", source = paste0(
                             "The constant the code had, from the observation that a reasoning ",
                             "model can spend a few hundred to a couple of thousand tokens ",
                             "before it replies. Not measured."))),
  output_reserve_share = list(kind = "tune", lo = 0, hi = 0.9, whole = FALSE,
                              evidence = list(status = "untested",
                                              source = "The quarter the code had; not measured.")),
  near_verbatim_sim = list(kind = "tune", lo = 0, hi = 1, whole = FALSE,
                           evidence = list(status = "measured", source = paste0(
                             "From practitioner sources, not tuned. The matcher's error rates at ",
                             "this value were measured on 343 true and 162 false quotations ",
                             "(dev/quote-matcher-rates.R; NEWS, 0.7.0)."))),
  near_verbatim_sim_short = list(kind = "tune", lo = 0, hi = 1, whole = FALSE,
                                 evidence = list(status = "measured", source = paste0(
                                   "From practitioner sources, not tuned; measured with ",
                                   "near_verbatim_sim on the same labelled set."))),
  near_verbatim_short_chars = list(kind = "tune", lo = 0, hi = 1e4, whole = TRUE,
                                   evidence = list(status = "measured", source = paste0(
                                     "From practitioner sources, not tuned; measured with ",
                                     "near_verbatim_sim on the same labelled set."))),
  max_cost_usd      = list(kind = "ceiling", lo = 0, whole = FALSE),
  # lo = 0: "make no calls at all" is a meaningful instruction, and the tests
  # that assert a reader degrades rather than spending use it.
  max_calls         = list(kind = "ceiling", lo = 0, whole = TRUE),
  # lo = 1: a ceiling of 0 tokens would refuse every request, which
  # max_calls = 0 says more plainly.
  max_output_tokens = list(kind = "ceiling", lo = 1, whole = TRUE),
  # lo = 0, as for max_calls: a run that may use no tokens sends nothing.
  max_tokens_total  = list(kind = "ceiling", lo = 0, whole = TRUE),
  # NULL turns the warning off; 3650 days is ten years.
  price_max_age_days = list(kind = "tune", lo = 0, hi = 3650, whole = TRUE, null_ok = TRUE,
                            evidence = list(status = "untested", source = paste0(
                              "A choice, not a measured value: about four months, so prices ",
                              "set once are checked again a few times a year."))),
  # Held back from a ceiling, so a number of 0 or more; NULL, NA and Inf are
  # refused, since none of them says how much to hold back.
  reserve_calls     = list(kind = "reserve", lo = 0, whole = TRUE,
                           evidence = list(status = "untested", source = paste0(
                             "0 holds nothing back, so runs are what they were; a choice, ",
                             "not a tuned value."))),
  reserve_usd       = list(kind = "reserve", lo = 0, whole = FALSE,
                           evidence = list(status = "untested", source = paste0(
                             "0 holds nothing back, so runs are what they were; a choice, ",
                             "not a tuned value."))),
  # Choices, checked by check_option() itself; listed for their evidence.
  command_hide_env  = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "None beyond the built-in list; the names your programs see are ",
                             "yours to add."))),
  command_env_keep  = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "NULL, so a program sees what it saw before; the names it needs ",
                             "are yours to list."))),
  command_temp_home = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "Off, so a program finds the files it found before; a choice, ",
                             "not a tuned value."))),
  command_hide_url_credentials = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "Off, so a program that connects through DATABASE_URL still ",
                             "can; a choice, not a tuned value."))),
  mask_secrets      = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "Off, so traces and output are written as they were; a choice, ",
                             "not a tuned value."))),
  secret_guard      = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "Off, so every request is sent as it was; on in the automated ",
                             "run profiles. A choice, not a tuned value."))),
  offline_only      = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "Off, so every client sends as it did; on while an agent run ",
                             "with a mock or replay client runs. A safety check, not a tuned ",
                             "value."))),
  # A choice, checked by check_option() itself; listed for its evidence.
  auto_threshold    = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "\"fixed\", the rule auto routing had. The cut-off is measured per ",
                             "model (gr_route_calibrate()) before it changes. Not measured."))),
  # Checked by check_option() itself; listed for its evidence.
  auto_routes       = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "Empty: every model takes auto_max_tokens. Filled from a ",
                             "calibration of your own (gr_route_calibrate(apply = TRUE))."))),
  on_overflow       = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "\"error\" sends nothing more, so a run costs what it did; a ",
                             "retry is an extra call, so it is yours to ask for."))),
  # A switch, checked by check_option() itself; listed for its evidence.
  allow_unpriced    = list(kind = "switch",
                           evidence = list(status = "untested", source = paste0(
                             "A choice, not a tuned value: harnessr ships no prices, so FALSE ",
                             "would refuse every request to a built-in model until you set ",
                             "its prices.")))
)

#' @noRd
check_option <- function(name, value) {
  if (identical(name, "actor")) return(check_actor(value))
  if (identical(name, "allowed_models")) {
    if (is.null(value)) return(NULL)
    if (!is.character(value) || !length(value) || anyNA(value) || any(!nzchar(value))) {
      gr_abort(paste0("hr_options(allowed_models = ) must be a character vector of model ids, ",
                      "or NULL for any model."), class = "gr_bad_option")
    }
    return(unique(unname(value)))
  }
  if (identical(name, "command_hide_env")) {
    if (is.null(value)) return(character(0))
    compiles <- function(p) {
      !inherits(tryCatch(suppressWarnings(grepl(p, "", perl = TRUE)), error = function(e) e),
                "error")
    }
    ok <- is.character(value) && !anyNA(value) && all(nzchar(value)) &&
      all(vapply(value, compiles, logical(1)))
    if (!ok) {
      gr_abort(paste0("hr_options(command_hide_env = ) must be a character vector of regular ",
                      "expressions matched against variable names, or NULL for none."),
               class = "gr_bad_option")
    }
    return(unname(value))
  }
  if (identical(name, "command_env_keep")) {
    if (is.null(value)) return(NULL)
    compiles <- function(p) {
      !inherits(tryCatch(suppressWarnings(grepl(paste0("^(?:", p, ")$"), "", perl = TRUE)),
                         error = function(e) e), "error")
    }
    ok <- is.character(value) && length(value) > 0L && !anyNA(value) && all(nzchar(value)) &&
      all(vapply(value, compiles, logical(1)))
    if (!ok) {
      gr_abort(paste0("hr_options(command_env_keep = ) must be a character vector of variable ",
                      "names or regular expressions, at least one, or NULL to keep every ",
                      "variable that is not hidden."), class = "gr_bad_option")
    }
    return(unname(value))
  }
  if (name %in% c("command_temp_home", "command_hide_url_credentials", "mask_secrets",
                  "secret_guard", "offline_only")) {
    if (!is.logical(value) || length(value) != 1L || is.na(value)) {
      gr_abort(sprintf("hr_options(%s = ) must be TRUE or FALSE.", name), class = "gr_bad_option")
    }
    return(value)
  }
  if (identical(name, "auto_threshold")) {
    if (is.character(value) && length(value) == 1L && value %in% c("fixed", "effective_window")) {
      return(value)
    }
    gr_abort("hr_options(auto_threshold = ) must be \"fixed\" or \"effective_window\".",
             class = "gr_bad_option")
  }
  if (identical(name, "auto_routes")) {
    whole <- function(v) is.numeric(v) && length(v) == 1L && !is.na(v) && v >= 0 && v <= 1e7
    one <- function(r) {
      is.list(r) && length(r) && !is.null(names(r)) &&
        all(names(r) %in% c("max_tokens", "above")) && !anyDuplicated(names(r)) &&
        (is.null(r$max_tokens) || whole(r$max_tokens)) &&
        (is.null(r$above) || (is.character(r$above) && length(r$above) == 1L &&
                                r$above %in% c("thorough", "retrieve", "agentic")))
    }
    nm <- names(value)
    ok <- is.list(value) && (!length(value) ||
      (!is.null(nm) && all(nzchar(nm)) && !anyDuplicated(nm) && all(vapply(value, one, NA))))
    if (!ok) {
      gr_abort(paste0("hr_options(auto_routes = ) must be a list named by model, each a list of ",
                      "`max_tokens` (0 to 1e7) and `above` (\"thorough\", \"retrieve\" or ",
                      "\"agentic\")."), class = "gr_bad_option")
    }
    return(value)
  }
  if (identical(name, "on_overflow")) {
    if (is.function(value) || identical(value, "error")) return(value)
    gr_abort(paste0("hr_options(on_overflow = ) must be \"error\" or a function of ",
                    "(messages, info) that returns a smaller prompt."), class = "gr_bad_option")
  }
  if (identical(name, "allow_unpriced")) {
    if (!is.logical(value) || length(value) != 1L || is.na(value)) {
      gr_abort("hr_options(allow_unpriced = ) must be TRUE or FALSE.", class = "gr_bad_option")
    }
    return(value)
  }
  rule <- .gr_option_rules[[name]]
  if (is.null(rule)) return(value)
  what <- function(v) if (is.null(v)) "NULL" else if (length(v) != 1L)
    sprintf("a length-%d value", length(v)) else if (is.na(v)) "NA" else
    sprintf("a %s", class(v)[1])
  usable <- !is.null(value) && length(value) == 1L && is.numeric(value) && !is.na(value)

  if (identical(rule$kind, "reserve")) {
    if (!usable || !is.finite(value) || value < 0) {
      gr_abort(sprintf(paste0("hr_options(%s = ) must be a single finite number of 0 or more, ",
                              "not %s."), name,
                       if (usable) plain_show(value) else what(value)),
               class = "gr_bad_option")
    }
    return(if (isTRUE(rule$whole)) floor(value) else value)
  }

  if (identical(rule$kind, "ceiling")) {
    if (is.null(value)) return(NULL)
    if (!usable) {
      gr_abort(sprintf(paste0("hr_options(%s = ) must be a single number or NULL, not %s. A limit ",
                              "that cannot be compared is not a limit, so this is refused here ",
                              "rather than ignored later."), name, what(value)),
               class = "gr_bad_option")
    }
    if (value < rule$lo) {
      gr_abort(if (rule$lo == 0) {
        sprintf("hr_options(%s = ) cannot be negative; got %s.", name, plain_show(value))
      } else {
        sprintf("hr_options(%s = ) must be at least %s; got %s.", name, plain_show(rule$lo),
                plain_show(value))
      }, class = "gr_bad_option")
    }
    if (!is.finite(value)) return(Inf)
    # A whole number kept as a DOUBLE. as.integer() is what turned 1e10 into NA.
    return(if (isTRUE(rule$whole)) floor(value) else value)
  }

  # A tuning knob. A number written as text is still a number, as it is for the
  # same settings passed to hr_budget() or a spec constructor.
  if (is.null(value) && isTRUE(rule$null_ok)) return(NULL)
  if (!usable && is.character(value) && length(value) == 1L) {
    parsed <- suppressWarnings(as.numeric(value))
    if (!is.na(parsed)) { value <- parsed; usable <- TRUE }
  }
  if (!usable) {
    # Keep the CURRENT value, not the package default: with safety_margin set
    # to 0.3, a stray NA dropping it to the default 0.1 is the "a missing value
    # pushes the input budget up" defect, moved into the setter.
    cur <- hr_options(name)
    gr_warn(sprintf("hr_options(%s = ) cannot be %s; keeping the current value (%s).",
                    name, what(value), if (is.null(cur)) "NULL" else plain_show(cur)),
            class = "gr_bad_option")
    return(cur)
  }
  out <- min(max(value, rule$lo), rule$hi)
  # `!=`, not identical(): max(4L, 1) is the double 4, and identical(4, 4L) is
  # FALSE, so every integer setting (`workers = 4L`) was reported as out
  # of range.
  if (out != value) {
    gr_warn(sprintf("hr_options(%s = %s) is outside [%s, %s]; using %s.", name, plain_show(value),
                    plain_show(rule$lo), plain_show(rule$hi), plain_show(out)),
            class = "gr_bad_option")
  }
  if (isTRUE(rule$whole)) floor(out) else out
}

#' Get or set package options
#'
#' `hr_options()` with no arguments returns the full option list. Called with
#' a single string it returns that option. Called with `name = value` pairs it
#' sets them and invisibly returns the previous values, so it composes with
#' `on.exit()`.
#'
#' harnessr reads each option when a function runs, so a change mid-session
#' applies to the next run.
#'
#' These are not R's own `options()`. Of those, `OutDec`, `scipen` and `digits`
#' decide how R writes a number. Hashes and cache keys do not follow them, and
#' neither do the sentences a gate, a monitor, an admission, the findings and
#' the report of an experiment, and a refused retry keep. The number in another
#' message or note may be written as they say.
#'
#' @param ... Nothing, a single option name, `name = value` pairs, or a named
#'   list (the form `hr_options()` itself returns, so a saved value can be
#'   restored directly).
#' @return The option list, a single option value, or (when setting) the old
#'   values invisibly.
#'
#' @section Options:
#' \describe{
#'   \item{`verbose` (TRUE)}{Print a line for each ingest, segment and read
#'     stage. In an interactive session, also keep one line up to date with how
#'     many chunks a long read has done and what the run has spent.}
#'   \item{`model` ("gpt-5.6-terra")}{Default chat model. The default is a
#'     reasoning model registered with `supports_temperature = FALSE`, so its
#'     requests carry no `temperature`.}
#'   \item{`embedding_model` ("text-embedding-3-small")}{Default embedding model.}
#'   \item{`tokenizer` ("heuristic")}{Token counter: `"heuristic"` (conservative,
#'     no dependencies), `"words"`, `"chars"`, `"tiktoken"` (needs reticulate),
#'     or a name registered via [hr_set_tokenizer()].}
#'   \item{`api` ("responses")}{`"responses"` or `"chat"` request shape, or
#'     `"messages"` for Anthropic's Messages API (see [hr_client()]).}
#'   \item{`api_base` ("https://api.openai.com/v1")}{API root; point this at a
#'     proxy or a compatible endpoint.}
#'   \item{`api_headers` (none)}{Named character vector of extra HTTP headers
#'     sent with every request, for gateways that do not authenticate with a
#'     bearer token. Inherited by every [hr_client()] that does not name its
#'     own; see that function's `headers` argument for the rules.}
#'   \item{`temperature` (NULL)}{Default sampling temperature. `NULL` omits the
#'     field. A request leaves it out for a model that rejects it. Untested:
#'     `NULL` sends no temperature, so the model decides.}
#'   \item{`max_retries` (4)}{Retries for transient failures. HTTP 400 is never
#'     retried: a malformed request stays malformed. Untested: set when
#'     retries were written, with no measurement behind the number.}
#'   \item{`retry_pause_base` (2)}{Seconds; exponential backoff base.
#'     Untested: set when retries were written.}
#'   \item{`request_timeout` (120)}{Per-request timeout, seconds. A request
#'     that asks for many output tokens waits longer: at least 60 seconds
#'     plus one per 30 tokens asked for, up to an hour, since a reply that is
#'     not streamed sends nothing until it is done. Untested: set when the
#'     HTTP client was written; the longer wait was added after replies of
#'     32,768 tokens timed out.}
#'   \item{`safety_margin` (0.10)}{Fraction of the context window left unused to
#'     absorb tokenizer error. Not a spending cap (see `max_cost_usd`).
#'     Untested: set to absorb the error of counting tokens locally, and not
#'     measured against it.}
#'   \item{`min_output_tokens` (256)}{Floor on the completion room [hr_budget()]
#'     reserves when no `reserve_output` is given. An explicit
#'     `reserve_output` is used between 1 token and the model's `max_output`,
#'     unless it leaves no input room;
#'     then it drops to this floor, as the default reserve does. Untested: set
#'     as a floor for a short reply.}
#'   \item{`cache_documents` (TRUE)}{Cache ingestion per file + settings. The key
#'     covers file size, mtime and every option that changes the output.}
#'   \item{`cache_embeddings` (TRUE)}{Cache embeddings per text + model.}
#'   \item{`embedder` (NULL)}{Which registered embedder to use. `NULL` means the
#'     one the client carries, if any, and otherwise `"api"`. Naming one here
#'     overrides both. See [gr_embedders()]; an [hr_replay_client()]
#'     reproduces a run's chunk ranking only when the run recorded a
#'     deterministic embedder.}
#'   \item{`cache_dir` (NULL)}{Directory [hr_cache()] stores model responses in.
#'     `NULL` means a per-session directory under `tempdir()`, which costs
#'     nothing and disappears with the session. Set it to a real path, such as
#'     `tools::R_user_dir("harnessr", "cache")`, to keep responses across
#'     sessions and make a long run resumable.}
#'   \item{`parallel` (FALSE)}{Run per-chunk calls concurrently. Needs the
#'     future and future.apply packages; without them it warns and runs
#'     sequentially.}
#'   \item{`workers` (4)}{Worker processes when `parallel` is TRUE.
#'     Untested: set when parallel runs were added. It does not change
#'     output.}
#'   \item{`max_cost_usd` (5)}{Spending limit per run, in USD. A run whose
#'     reader sends every chunk is refused before it starts when sending them
#'     would cost more than this. Every request is then checked before it is
#'     sent, against what the run has spent plus the most the request could
#'     cost (its prompt, and its reply at the output cap), and one that could
#'     pass the limit is not sent (see [hr_governor()]), so a run ends at or
#'     under the limit with a `partial` answer. With `parallel = TRUE` a reader
#'     that sends batches is also refused before it starts when its worst case,
#'     every reply at its token cap and the price of the dearest model it uses,
#'     would pass the limit, and each worker is held to its share of what is
#'     left. A chat model with no registered price (see [hr_models()]) is
#'     not held by the limit: its requests are sent with a warning, unless
#'     `allow_unpriced` is `FALSE`. Under a limit of 0 a model registered at no
#'     cost runs and one with a price is refused. `NULL` removes the limit.}
#'   \item{`max_calls` (400)}{Hard cap on model calls per run, checked before
#'     every request. A request to an embeddings endpoint (the built-in `"api"`
#'     embedder) counts as one, and is checked and priced against
#'     `max_cost_usd` the same way; an embedding served from the session cache
#'     is free. A request an [hr_cache()] answers counts. `NULL` removes the
#'     cap.}
#'   \item{`max_tokens_total` (NULL)}{Most tokens one run may use: the
#'     prompt and reply tokens of every call, cache hits included, and the
#'     text sent to be embedded. A request is refused when what the run has
#'     used plus its prompt and its reply at the cap would pass it. It still
#'     bounds a run on a model with no price. `NULL` for no
#'     limit.}
#'   \item{`max_output_tokens` (NULL)}{The largest output cap one request may
#'     be sent with. A request with a larger cap (for a reasoning model, the
#'     raised cap [hr_call()] sends) is refused rather than cut down. `NULL`
#'     for no ceiling.}
#'   \item{`allowed_models` (NULL)}{Character vector of the model ids a run
#'     may call, chat and embedding models alike. A request to any other is
#'     refused. `NULL` for any model.}
#'   \item{`allow_unpriced` (TRUE)}{Whether a chat model with no registered price
#'     may be called while `max_cost_usd` is set. On, such a request is sent,
#'     its cost is recorded as unknown (`NA`), and the first request to each
#'     such model in a session warns with class `hr_unpriced_model`. Off, it is
#'     refused with a condition of that class. Untested: harnessr ships no
#'     prices, so off would refuse every built-in model until you set its
#'     prices with [hr_register_model()] or [hr_load_models()].}
#'   \item{`reserve_calls` (0)}{Calls held back from `max_calls` for a
#'     run's closing requests, such as a reader's final answer. An ordinary
#'     request is refused once it would reach into them; a request sent with
#'     `hr_call(closing = TRUE)` may use them (see [hr_governor()]). 0 holds
#'     none back. A value above `max_calls` is refused with class
#'     `hr_bad_reserve`, both here and in [hr_governor()]. Untested: a
#'     choice, not a tuned value.}
#'   \item{`reserve_usd` (0)}{Dollars held back from `max_cost_usd` for a
#'     run's closing requests, in the same way. 0 holds none back. A value
#'     above `max_cost_usd` is refused with class `hr_bad_reserve`.
#'     Untested: a choice, not a tuned value.}
#'   \item{`on_overflow` ("error")}{What a request does when the provider
#'     refuses its prompt as longer than the model's context window (an
#'     error of class `hr_context_overflow`; see [hr_call()]). `"error"`
#'     returns the failed result. A function of `(messages, info)` is called
#'     with the messages sent and a list of `label`, `model`,
#'     `estimate_tokens` (the local count of the prompt), `context_window`
#'     and `error`, and returns smaller messages, which are sent once more as
#'     a new request: the governor checks it, the trace records it as a step
#'     with `overflow_retry = TRUE`, and it is not retried again. Return
#'     `NULL` to send nothing more. Write the function yourself, and keep it
#'     deterministic, such as one that cuts the longest message with
#'     [hr_truncate()]; harnessr never asks a model to shorten a prompt.
#'     Untested: a choice, not a tuned value.}
#'   \item{`command_hide_env` (none)}{More variables to hide from the
#'     programs [hr_step_command()] runs: a character vector of regular
#'     expressions matched against variable names, without regard to case,
#'     such as `"^MY_GATEWAY$"`. Added to the built-in list, which hides names
#'     ending in `_API_KEY`, `_TOKEN`, `_SECRET`, `_PASSWORD`, `_PAT`,
#'     `_SECRET_ACCESS_KEY`, `_SECRET_KEY`, `_PASSWD`, `_CREDENTIAL` or
#'     `_CREDENTIALS`, the common provider variables, and variables
#'     whose value is one of the `api_headers` values, or the key set with
#'     `options(harnessr.api_key =)`, of 8 characters or more (see
#'     "Credentials" in
#'     [hr_step_command()]). Hiding goes by name and value, so it misses a
#'     credential named another way, such as `DB_PASS`, until you add a
#'     pattern for it.
#'     Hiding and masking are not a security boundary, and a check that
#'     loads model code in the process that reports its result is advisory
#'     against a deliberate forger. Untested: a choice.}
#'   \item{`command_env_keep` (NULL)}{The only variables the programs
#'     [hr_step_command()] runs may see. `NULL` keeps every variable that is
#'     not hidden. A character vector hides every variable it does not keep,
#'     for the call, and puts them back after it. Each entry is a Perl
#'     regular expression matched against the whole name, as if it began
#'     with `^` and ended with `$`, so `"PATH"` keeps `PATH` alone and
#'     `"LC_.*"` keeps every `LC_` variable. Names are matched with regard to
#'     case, except on Windows, where variable names ignore case. A kept
#'     variable that a name pattern, `command_hide_env` or
#'     `command_hide_url_credentials` would hide is shown, so naming
#'     `STRIPE_SECRET_KEY` here lets a program read it. It is a credential
#'     still: `mask_secrets` masks its value and `secret_guard` refuses a
#'     request that carries it. A provider variable,
#'     such as `OPENAI_API_KEY`, and a variable that holds one of the
#'     `api_headers` values or the `harnessr.api_key` key stay hidden unless
#'     an entry is the name itself: `".*"` does not show them, and
#'     `"OPENAI_API_KEY"` does. A starting list is `c("PATH", "R_HOME",
#'     "R_LIBS.*", "LANG", "LC_.*", "TMPDIR", "TEMP", "TMP", "SystemRoot")`;
#'     R finds a user library through `HOME` or `R_LIBS_USER`, so keep one of
#'     them for a program that loads packages from there. With
#'     `command_temp_home = TRUE` the program also gets `HOME` (and
#'     `USERPROFILE` on Windows) set to the empty folder, whether or not the
#'     list keeps them. An empty vector is refused. Untested: a choice.}
#'   \item{`command_temp_home` (FALSE)}{Whether [hr_step_command()] runs its
#'     program with `HOME` (and `USERPROFILE` on Windows) set to an empty
#'     folder made for the call, so it does not read your configuration files
#'     and stored logins. A secret file under `HOME` that the program is given
#'     by its full path, as a variable such as `DB_PASSWORD_FILE` gives it,
#'     stays readable. Untested: a choice.}
#'   \item{`command_hide_url_credentials` (FALSE)}{Whether
#'     [hr_step_command()] also hides a variable whose value is a URL with a
#'     user and a password, one that matches `://[^/:@]+:[^@]+@`, such as
#'     `DATABASE_URL=postgres://user:pass@host/db`. Off by default, since a
#'     program that connects to a database through such a variable stops
#'     working when it is on. Untested: a choice.}
#'   \item{`mask_secrets` (FALSE)}{Whether key-shaped strings are replaced
#'     with `<masked>` in the copies harnessr stores or shows: the output a
#'     command step keeps, the file [hr_trace_save()] writes, and a printed
#'     trace. Turn it on before you share a trace or a step's output, since
#'     an HTTP error body or a program's output can echo a key. The shapes
#'     masked are OpenAI and Anthropic keys (`sk-...`), GitHub tokens
#'     (`ghp_...`, `github_pat_...`), AWS access key ids (`AKIA...`), Google
#'     API keys (`AIza...`), Slack tokens (`xox...`), Hugging Face tokens
#'     (`hf_...`), JSON web tokens and the token after `Bearer `. In a
#'     command step's output the values of the credential variables are
#'     masked too, those `command_env_keep` shows to the program included; a variable hidden only because
#'     `command_env_keep` does not keep it, such as `HOME`, is not. In a
#'     saved or printed trace only the shapes are masked. The trace
#'     records how many were masked: `masked` in a command step's note and at
#'     the top of a saved trace, and a `masked:` line in the print. The trace
#'     in your session, the cache and every cache and replay key keep the
#'     text as it was. A command step passes its masked output on in
#'     `$check`, so a later step that builds a prompt from it sends the
#'     masked text, under another cache key. Off, nothing is masked and
#'     every copy is byte for byte what it was. Masking matches exact text,
#'     so a key printed changed, such as base64 encoded, URL encoded or split
#'     across lines, is not masked; it is not a security boundary. Untested:
#'     a choice.}
#'   \item{`secret_guard` (FALSE)}{Whether [hr_call()] refuses, with an
#'     error of class `hr_secret_outbound`, a request whose messages, tools,
#'     JSON schema or extra body fields (the call's and the client's
#'     `extra_body`) carry the value of a credential variable: a variable
#'     [hr_step_command()] hides as a credential, such as `OPENAI_API_KEY`,
#'     with a value of 8 characters or more, also when `command_env_keep`
#'     shows it to programs. The client's key and headers are not checked.
#'     The error names the variable and the part of the request,
#'     never the value. Nothing is sent and nothing is spent. The automated
#'     run profiles turn it on (see [hr_config_options()]). Like masking, it
#'     matches exact text and is not a security boundary. Untested: a
#'     choice.}
#'   \item{`offline_only` (FALSE)}{Whether a request that would reach a
#'     model is refused, with an error of class `hr_offline_only`: one sent
#'     over HTTP, through an ellmer chat, or to a backend function, and an
#'     embeddings request ([hr_embed()]'s `fallback` then decides). Mock,
#'     script and replay clients still answer. A coding-agent run with an
#'     offline client turns it on, so a mock whose handler calls a real
#'     client cannot spend money in a run that has no dollar cap.}
#'   \item{`price_max_age_days` (120)}{How old a price may be, in days, before
#'     a cost computed from it warns with class `hr_stale_price`. A price's age
#'     is counted from the first day of its `as_of` month (see [hr_models()]),
#'     and the warning is given once per model per session. Built-in models
#'     have no prices, so it applies to prices you set. `NULL` turns the
#'     warning off. Untested: about four months, so prices set once are
#'     checked again a few times a year.}
#'   \item{`unknown_model_action` ("warn")}{`"warn"` or `"error"` when a model id
#'     is not in the registry.}
#'   \item{`actor` (none)}{A named list (or character vector) of the actor
#'     fields every [hr_trace()] records: `system`, `owner`, `run_by`,
#'     `purpose` and `approved_by`, each one string. A field named here is
#'     recorded on each new trace unless [hr_trace()] is given its own; one
#'     named nowhere is `NA`. Other names, and a name given twice, are refused with an error of class
#'     `gr_bad_option`.}
#'   \item{`auto_max_tokens` (50000)}{The largest document, in tokens, that
#'     [answer_document()] with `recipe = "auto"` reads with `"fast"` (one
#'     request); a larger one is read with `"thorough"`. Untested: the value
#'     is about 70 pages of prose and under a twentieth of the default model's
#'     window, and nothing has measured where the two recipes' answers
#'     diverge.}
#'   \item{`auto_room_share` (0.5)}{The second condition of that choice: the
#'     document must fill at most this share of the input room [hr_budget()]
#'     leaves on every model of the run. Untested: the other half was left
#'     for the error of counting tokens locally.}
#'   \item{`auto_threshold` ("fixed")}{How that choice sets its cut-off.
#'     `"fixed"` uses `auto_max_tokens`. `"effective_window"` uses, in its
#'     place, the smallest effective window of the run's models, the length
#'     at which [hr_probe_window()] found the model still reads reliably and
#'     which [hr_register_model()] records; the `auto_room_share` condition
#'     still applies. When a model of the run has no effective window
#'     recorded, the choice falls back to `auto_max_tokens` and its trace note
#'     says so. [gr_route_calibrate()] measures where the recipes' answers
#'     diverge on a reading set and proposes a cut-off. Untested.}
#'   \item{`auto_routes` (`list()`)}{That choice for one model: a list named
#'     by model id, each entry a list of `max_tokens`, the cut-off, and
#'     `above`, what reads a longer document (`"thorough"`, `"retrieve"` or
#'     `"agentic"`). A model with no entry takes the options above. A
#'     recipe's own `auto_max_tokens` and `auto_above` win over it. With
#'     several models, the smallest cut-off counts, and `above` only where
#'     they agree. [gr_route_calibrate()] with `apply = TRUE` fills it for
#'     the session. Untested.}
#'   \item{`reasoning_floor` (2048)}{The smallest output cap a request to a
#'     reasoning model is sent with. A smaller cap is raised to it, within the
#'     model's limit and the room the context window leaves, so a short
#'     structured call is not used up by reasoning; `0` turns the raise off.
#'     The trace's `params_sent` records the cap sent. Untested: a reasoning
#'     model can spend a few hundred to a couple of thousand tokens before it
#'     replies, and the value was not measured. A value other than the
#'     default joins the response-cache key and the store key of
#'     [gr_read_many()].}
#'   \item{`output_reserve_share` (0.25)}{The share of the usable window
#'     [hr_budget()] reserves for the reply when no `reserve_output` is given,
#'     between `min_output_tokens` and the model's output limit. It sets the
#'     input room of such a budget. The readers give `max_answer_tokens` as
#'     the reserve, so it does not change how much of a document they fit
#'     in one request. Untested.}
#'   \item{`near_verbatim_sim` (0.90)}{The least similarity a quotation of
#'     `near_verbatim_short_chars` characters or more needs for the edit-distance
#'     matcher to score it `near_verbatim` (see [gr_verify_evidence()]). The
#'     values of this setting and the next two come from practitioner sources
#'     and were not tuned; the matcher's error rates at them were measured on a
#'     labelled set of 343 true and 162 false quotations (see NEWS). The status
#'     is recorded only, unless `accept_near_verbatim = TRUE` (see
#'     [gr_read_spec()]). A value of any of the three other than the default
#'     joins the store key of [gr_read_many()].}
#'   \item{`near_verbatim_sim_short` (0.95)}{The least similarity a quotation
#'     shorter than `near_verbatim_short_chars` needs to be scored
#'     `near_verbatim`.}
#'   \item{`near_verbatim_short_chars` (40)}{The length in characters, after
#'     normalising, below which a quotation is held to
#'     `near_verbatim_sim_short` instead of `near_verbatim_sim`.}
#' }
#'
#' @section Where the defaults come from:
#' The settings listed last above were constants in the code until they were
#' options; each keeps the constant's value. A trace records them, and
#' `price_max_age_days`, `reserve_calls`, `reserve_usd`, `on_overflow`,
#' `command_hide_env`, `command_env_keep`, `command_temp_home`,
#' `command_hide_url_credentials`, `mask_secrets` and `secret_guard` (in its
#' options snapshot) only when one is not its default, so a trace
#' made at the defaults holds none of them. A function given
#' as `on_overflow` is recorded as `"<function>"`. Each tuning setting's entry
#' above (`temperature`, `max_retries`, `retry_pause_base`,
#' `request_timeout`, `safety_margin`, `min_output_tokens`, `workers`,
#' `price_max_age_days` and the settings listed last) says where its default
#' came from, as do those of `allow_unpriced`, the reserves, `on_overflow`
#' and the six credential settings;
#' "untested" means no measurement backs the value. The other entries are
#' switches, limits and names, which are choices rather than tuned values.
#'
#' @section Checked values:
#' `hr_options()` checks numeric options when you set them, and treats
#' ceilings and tuning settings differently because a wrong value costs
#' something different in each.
#'
#' The ceilings, `max_cost_usd`, `max_calls`, `max_tokens_total` and
#' `max_output_tokens`, refuse anything that is not a single number of zero or
#' more (one or more for `max_output_tokens`), with an error of class
#' `gr_bad_option`, since ignoring a limit it cannot compare would leave the
#' run's spending unbounded. `NULL` and `Inf` both mean "no limit".
#' `allowed_models` must be `NULL` or a character
#' vector of ids, and `allow_unpriced` `TRUE` or `FALSE`. An option given
#' twice in one call is refused with the same class. The reserves,
#' `reserve_calls` and `reserve_usd`, must be a single finite number of 0 or
#' more, and are refused otherwise with the same class; `reserve_calls` is
#' rounded down. A reserve larger than its limit, as the two stand once every
#' setting of the call is in, is refused with classes `hr_bad_reserve` and
#' `gr_bad_option`, and the call changes nothing.
#'
#' The tuning settings (`safety_margin` \[0, 0.5\], `min_output_tokens`
#' \[0, 1e6\], `max_retries` \[0, 10\], `retry_pause_base` \[0, 60\],
#' `request_timeout` \[1, 3600\], `workers` \[1, 32\], `temperature`
#' \[0, 2\], `auto_max_tokens` \[0, 1e7\], `auto_room_share` \[0, 1\],
#' `reasoning_floor` \[0, 1e6\], `output_reserve_share` \[0, 0.9\],
#' `near_verbatim_sim` and `near_verbatim_sim_short` \[0, 1\],
#' `near_verbatim_short_chars` \[0, 1e4\] and `price_max_age_days`
#' \[0, 3650\]) read a number written as text as that number. A value they cannot
#' read, such as `NA` or `"x"`, warns (`gr_bad_option`) and leaves the current
#' setting unchanged; a value outside the range is clamped into it, with the
#' same warning. Whole-number settings are rounded down. `temperature` also
#' takes `NULL`, its default, and `price_max_age_days` takes `NULL` to turn
#' its warning off.
#'
#' @seealso [hr_register_model()] to correct a model's limits,
#'   [hr_set_tokenizer()], [hr_budget()], [hr_cache()],
#'   `vignette("runs")`, section "Limits"
#' @export
#' @examples
#' old <- hr_options(verbose = FALSE)
#' hr_options("verbose")
#' hr_options(old)
hr_options <- function(...) {
  args <- plain_values(list(...))
  merged <- function() {
    out <- gr_defaults
    cur <- as.list(hr_state$options %||% list())
    for (nm in names(cur)) out[nm] <- list(cur[[nm]])
    out
  }
  if (length(args) == 0L) return(merged())
  # Unnamed only: `hr_options(actor = list(owner = "x"))` sets one option
  # whose value is a list, and is not a list of options to restore.
  if (length(args) == 1L && is.null(names(args)) && is.list(args[[1]]) &&
      !is.null(names(args[[1]]))) {
    args <- args[[1]]
  } else if (length(args) == 1L && is.character(args[[1]]) && is.null(names(args))) {
    nm <- args[[1]]
    cur <- merged()
    if (!nm %in% names(cur)) {
      gr_abort(sprintf("Unknown option '%s'. Known options: %s.",
                       nm, paste(names(gr_defaults), collapse = ", ")))
    }
    return(cur[[nm]])
  }
  if (is.null(names(args)) || any(!nzchar(names(args)))) {
    gr_abort("hr_options() setters must be named, e.g. hr_options(model = 'gpt-5.6-terra').")
  }
  # Set twice, one of the two would be dropped unseen, and it may be the
  # tighter limit.
  twice <- unique(names(args)[duplicated(names(args))])
  if (length(twice)) {
    gr_abort(sprintf("Option(s) given more than once: %s. Set each once.",
                     paste(twice, collapse = ", ")), class = "gr_bad_option")
  }
  unknown <- setdiff(names(args), names(gr_defaults))
  if (length(unknown)) {
    gr_abort(sprintf("Unknown option(s): %s. Known options: %s.",
                     paste(unknown, collapse = ", "), paste(names(gr_defaults), collapse = ", ")))
  }
  for (nm in names(args)) args[nm] <- list(check_option(nm, args[[nm]]))
  cur <- as.list(hr_state$options %||% list())
  # merged(), not modifyList(). modifyList() DELETES a key whose value is NULL.
  # Restoring a saved list stores NULL for `temperature`, `max_cost_usd`,
  # `cache_dir` or `embedder` when they were unset. Once an option had been
  # *stored* as NULL, the returned "old" value came back with the name NA and
  # the next hr_options(old) failed with "Unknown option(s): NA". That is the
  # documented on.exit() pattern breaking on the second use, and it is the same
  # NULL trap the setter below was already fixed for.
  old <- merged()[names(args)]
  # modifyList() DELETES a key whose value is NULL, which silently reverted the
  # option to its default. So `hr_options(max_cost_usd = NULL)`, documented as
  # disabling the cost cap, quietly restored the $5 cap instead. Assign directly
  # so NULL is stored as a value.
  for (nm in names(args)) cur[nm] <- list(args[[nm]])
  # A reserve is checked against its limit as the two stand once every
  # setting of this call is in, so they may be set in either order.
  if (any(names(args) %in% c("reserve_calls", "max_calls", "reserve_usd", "max_cost_usd"))) {
    after <- gr_defaults
    for (nm in names(cur)) after[nm] <- list(cur[[nm]])
    check_reserve(after$reserve_calls, after$max_calls, c("reserve_calls", "max_calls"),
                  "gr_bad_option")
    check_reserve(after$reserve_usd, after$max_cost_usd, c("reserve_usd", "max_cost_usd"),
                  "gr_bad_option")
  }
  hr_state$options <- cur
  invisible(old)
}
