# core-transport-ellmer.R: talk to a model through someone else's client.
#
# WHY THIS FILE EXISTS
# `hr_client()` speaks one HTTP dialect: an OpenAI-compatible /responses or
# /chat/completions endpoint. That was the right first move and it is the wrong
# only move. The three axes this package exists for (ingest, segment, read)
# have nothing to do with which vendor answers the call, and wiring them to one
# request shape means every new provider is a change to this package rather than
# a change to the caller's code.
#
# It also puts the package in the wrong fight. R already has a good transport
# layer: `ellmer` covers twenty-odd providers, local Ollama and Hugging Face
# among them, and `ragnar` covers retrieval and embedding stores. Neither has
# reading strategies: no map-reduce, no refine, no iterative, no reranking, no
# traversal signatures, no per-run cost accounting. That is what this package
# is. So the useful thing is not to reimplement their transport, it is to accept
# it.
#
# `hr_backend_client()` is the seam. A backend is any function of
# `(messages, params)` that returns text, and everything the package does around
# the call (token caps, cost rails, provenance, traces, caching, replay,
# comparison) keeps working unchanged. `hr_ellmer_client()` is then sixty
# lines on top of it rather than a second HTTP stack.

# ---------------------------------------------------------------------------
# ellmer
# ---------------------------------------------------------------------------

#' Read documents through an ellmer chat
#'
#' Uses an `ellmer` `Chat` object as the transport, so every provider ellmer
#' supports (Anthropic, Google, Bedrock, Azure, Ollama, Hugging Face, and the
#' rest) becomes available to every reading strategy here, with this package's
#' context budgeting, spending limits, traces, caching and replay unchanged.
#'
#' ellmer is a suggested dependency: this function is the only thing in the
#' package that needs it. It needs ellmer 0.4.0 or later.
#'
#' harnessr maintains the adapter on a best-effort basis. ellmer's API still
#' changes between releases, and the adapter reads parts of it that are not
#' promised to stay (the slots of its model and turn objects, `Chat$new()`).
#' A weekly check runs the adapter's tests against ellmer's development
#' version, but a new ellmer release can still break it before a harnessr
#' release catches up. The built-in [hr_client()] does not depend on ellmer.
#'
#' @param chat An ellmer `Chat`, e.g. from `ellmer::chat_anthropic()` or
#'   `ellmer::chat_ollama()`.
#' @param embed Optional function of `(texts, params)` returning one row per
#'   input, for example a thin wrapper around `ragnar::embed_ollama()`. Without
#'   it, `retrieve` and the `semantic` segmenter fall back to lexical vectors and
#'   warn.
#' @param model Model id reported to this package. Defaults to the chat's own
#'   model. Register it with [hr_register_model()] if it is not already known.
#'   The registered context window sizes your chunks, so a wrong value changes
#'   how the document is cut.
#' @return An [hr_backend_client()].
#'
#' @section Requirements on the chat:
#' The adapter calls `$chat()`, `$chat_structured()`, `$clone()`, `$set_turns()`
#' and `$set_system_prompt()`, and refuses a chat missing any of them
#' (`gr_bad_backend`). Every schema-bearing call (each `rerank` score and each
#' `iterative` round) uses `$chat_structured()`, so the adapter checks for it
#' at construction; a chat without it would otherwise fail mid-run.
#' The adapter needs the last two because this package puts its instructions
#' in the system prompt and clears turns so that one chunk's call cannot leak
#' into the next. A chat that dropped either would answer without those
#' instructions, and nothing in the result would show it.
#'
#' @section Settings and the ellmer chat:
#' `temperature` belongs to the chat object: ellmer fixes
#' sampling parameters when the chat is constructed, so a `temperature` in a
#' [gr_read_spec()] or an [hr_call()], or set with `hr_options(temperature =)`,
#' cannot be honoured per-call; the adapter ignores it and warns once
#' (`gr_ellmer_temperature`). A model that takes no temperature (see
#' [hr_model_info()]) is given none, so it is not warned about. Build a second chat if you need a second
#' temperature.
#'
#' Reasoning effort is the same. An `effort` in a [gr_read_spec()], or given to
#' [gr_claims()], [gr_outline()] or [gr_synthesise()], is not sent through an
#' ellmer chat; it is warned about once (`gr_effort_unsupported`) and the
#' chat's own setting applies. Each trace step keeps the effort its call asked
#' for as `params$unsent_effort`, not `params$effort`, so the `effort` column
#' of `as.data.frame(trace)` and [gr_audit_report()] do not count it as sent.
#' Like every client, the adapter receives an effort only for a model the
#' registry lists as a reasoning model, so for any other model it has nothing
#' to warn about.
#'
#' The output cap does carry over, with ellmer 0.5.0 or later: each call runs on
#' a chat rebuilt from yours (same provider, settings, system prompt and tools)
#' with `max_tokens` set to that call's cap, as the built-in client sends it.
#' Callbacks registered with `$on_request_start()` and the like are not carried
#' onto that copy. With an older ellmer, or a chat that is not ellmer's, the
#' chat's own limit applies and this is warned about once
#' (`gr_ellmer_max_output`). Either way the provider's stop reason is reported,
#' so a reply cut off at the limit comes back with `finish_reason = "length"`.
#' For a schema-bearing call it also comes back failed (`ok = FALSE`), because
#' ellmer raises an error for a truncated structured reply and keeps none of it.
#'
#' A JSON schema ellmer cannot express is sent as an instruction in the prompt
#' instead of as structured output, and warned about once (`gr_ellmer_schema`).
#' Every schema this package sends converts. A limit an ellmer type has no place
#' for (`minimum`, `maxItems`, `pattern`, an `enum` of numbers) goes into the
#' field's description, where the model reads it and the provider does not
#' enforce it.
#'
#' Each call is independent. An ellmer chat accumulates turns, and this package
#' issues many unrelated calls per run, so every call runs against a fresh deep
#' clone with its turns cleared. The adapter never mutates your chat object,
#' and no conversation history leaks from one chunk's call into the next.
#'
#' The history a call does carry, from [hr_conversation()] or an [hr_call()]
#' whose messages include an assistant reply, is set on that clone as earlier
#' turns, each with its role, and the last user message is what is asked. A
#' conversation that ends with an assistant message has nothing to ask, so it
#' is sent as one user message and warned about once (`gr_ellmer_roles`).
#' harnessr 0.8.0 and earlier sent every conversation that way, and a reply
#' cached or recorded then is still found: clear the cache to ask again.
#'
#' For [hr_cache()] and [gr_read_many()]'s `store`, the client's identity covers
#' the provider, endpoint, model, the chat's `params()` and `api_args`, and its
#' system prompt, so two chats that differ in any of them never share answers.
#' A chat whose settings cannot be read gets an identity that lasts only for the
#' session.
#'
#' @section Tools:
#' An ellmer chat runs the tools registered on it by itself, inside its own
#' loop, where no limit, policy or sandbox of this package can see them. So a
#' request with `tools`, or with tool messages, is refused before anything is
#' sent, with an error of class `hr_tools_unsupported`; use [hr_client()] for
#' tool calls, which returns them unrun. Tools you register on the chat
#' yourself are carried onto each call's copy as before, and ellmer runs them.
#'
#' @seealso [hr_backend_client()], [hr_client()], [hr_register_model()],
#'   `vignette("core")`, section "Any provider ellmer supports: `hr_ellmer_client()`"
#' @export
#' @examples
#' \dontrun{
#' # Not run: it calls a paid API, and a local model server.
#' library(ellmer)
#'
#' # Any provider ellmer speaks to, with any reading strategy here. The chat
#' # is billed as its own model, which needs a registered price for a
#' # spending limit to hold; use your provider's current prices.
#' hr_register_model("claude-sonnet-4-5", context_window = 200000, max_output = 64000,
#'                   input_usd = 3, output_usd = 15)
#' cl <- hr_ellmer_client(chat_anthropic(model = "claude-sonnet-4-5"))
#' ans <- answer_document("report.pdf", "What was revenue?", "thorough", client = cl)
#'
#' # A local model through Ollama has no price; register it at zero so
#' # the spending limit counts it without a warning.
#' hr_register_model("llama3.1", context_window = 128000, max_output = 4096,
#'                   input_usd = 0, output_usd = 0)
#' local <- hr_ellmer_client(chat_ollama(model = "llama3.1"))
#' gr_compare("report.pdf", "What was revenue?",
#'            c("fast", "thorough"), client = local)$summary
#' }
hr_ellmer_client <- function(chat, embed = NULL, model = NULL) {
  if (!requireNamespace("ellmer", quietly = TRUE)) {
    gr_abort(paste0("hr_ellmer_client() needs the 'ellmer' package. ",
                    "Install it with install.packages('ellmer')."),
             class = "gr_missing_dep")
  }
  # Duck-typed, not class-checked. ellmer's Chat is an R6 object whose class
  # names are its business; what this adapter requires is the methods it calls.
  check_chat_methods(chat)

  model <- as_chr1(model %||% tryCatch(as_chr1(chat$get_model()), error = function(e) NULL) %||%
                     "ellmer-model")
  warned <- new.env(parent = emptyenv())

  handler <- function(messages, params) {
    if (!identical(as_chr1(params$model, model), model) && is.null(warned$model)) {
      warned$model <- TRUE
      # Only a model the caller named can differ: the built-in recipes name
      # none, so a read with no `model` goes out as the client's, which is this
      # chat's. The old advice ("recipes carry a model, so pass model = ...")
      # told the caller to name one, which is what causes the mismatch.
      gr_warn(sprintf(paste0("This run named model '%s', but an ellmer chat answers, and is ",
                             "billed, as the model it was built with ('%s'). Leave `model` ",
                             "unset to read with the chat's model."),
                      as_chr1(params$model, "?"), model),
              class = "gr_ellmer_model")
    }
    if (!is.null(params$temperature) && is.null(warned$temp)) {
      warned$temp <- TRUE
      gr_warn(paste0("temperature is set on the ellmer chat object, not per call, so the ",
                     "requested temperature of ", format(params$temperature),
                     " is being ignored. Construct the chat with the temperature you want."),
              class = "gr_ellmer_temperature")
    }
    # Reasoning effort is a chat setting too. The one route to a per-call
    # setting, rebuilding the chat as ellmer_capped() does for the cap, would
    # have to know where each ellmer version and provider keeps an effort and
    # what it calls it, and a guess that is wrong is either refused by the
    # provider or silently ignored. So it is not sent, and said once; the
    # chat's own effort, which is part of this client's identity, applies.
    if (!is.null(params$effort) && is.null(warned$effort)) {
      warned$effort <- TRUE
      gr_warn(sprintf(paste0("Reasoning effort is set on the ellmer chat object, not per call, so ",
                             "the requested effort of '%s' is not sent. Construct the chat with ",
                             "the effort you want."), as_chr1(params$effort, "?")),
              class = c("gr_effort_unsupported", "gr_ellmer_effort"))
    }
    parts <- ellmer_split_messages(messages)
    sys <- parts$system
    user <- parts$user
    history <- ellmer_history(parts$turns)
    if (parts$flat || is.null(history)) {
      # Said once: the model reads its own earlier replies as the user's.
      if (is.null(warned$roles)) {
        warned$roles <- TRUE
        gr_warn(paste0("This conversation could not be given to the ellmer chat as separate ",
                       "turns, so all of it is sent as one user message. ",
                       if (parts$flat) "It must end with a user message."
                       else "The installed ellmer has no turns of the kind needed."),
                class = "gr_ellmer_roles")
      }
      if (!parts$flat) user <- ellmer_flat_text(messages)
      history <- list()
    }

    one <- chat$clone(deep = TRUE)
    # The per-call output cap. Every cap this package sets (a map step's 700
    # tokens, a revision's room for the whole draft, the context-headroom clamp
    # in hr_call()) was dropped here, and the chat's own max_tokens went out
    # instead: a default chat_anthropic() cut a 7000-token revision at 4096, and
    # a chat built with a large limit wrote replies far longer than the caps the
    # cost preflight priced.
    capped <- ellmer_capped(one, params$max_output)
    if (!is.null(capped)) {
      one <- capped
    } else if (is.null(warned$max_output)) {
      warned$max_output <- TRUE
      own <- as_int1(ellmer_model_config(one)$params$max_tokens)
      gr_warn(sprintf(paste0("This run caps each reply (this call at %d tokens), but this chat sends ",
                             "the output limit it was built with (%s) and gives no way to change ",
                             "it per call, so the run's caps are not applied. Replies can run ",
                             "longer than cost estimates assume; one cut off at the chat's own ",
                             "limit is reported with finish_reason \"length\". ellmer 0.5.0 or ",
                             "later lets harnessr set the cap on each call."),
                      as_int1(params$max_output, 0L),
                      if (is.na(own)) "the provider's default" else sprintf("max_tokens = %d", own)),
              class = "gr_ellmer_max_output")
    }
    # Turns first, then the system prompt: a fresh call must not inherit the
    # history of the previous chunk's call, and must not append to the caller's.
    #
    # These were `try(..., silent = TRUE)`. Both failures are silent and both are
    # severe: unclearable turns leak one chunk's conversation into the next (and
    # inflate the token counts read back from get_tokens()), and a dropped system
    # prompt removes every instruction the answer depends on. A chat that cannot
    # do either cannot honour this adapter's contract, so it fails loudly.
    hard <- function(expr, what) tryCatch(expr, error = function(e)
      gr_abort(sprintf(paste0("The ellmer chat could not %s: %s. This adapter cannot keep calls ",
                              "independent or instructed without it."), what, conditionMessage(e)),
               class = "gr_bad_backend"))
    hard(one$set_turns(history), if (length(history)) "be given the conversation so far"
                                 else "have its turns cleared")
    if (nzchar(sys)) hard(one$set_system_prompt(sys), "accept a system prompt")

    ask <- function() if (is.null(params$schema)) {
      one$chat(user, echo = "none")
    } else {
      type <- ellmer_type(params$schema, null_in_enum = ellmer_strict_nullable(one))
      if (is.null(type)) {
        # Not convertible: take the documented degraded path rather than sending
        # a schema ellmer cannot express. Readers that need JSON already handle
        # unparseable output. It used to be taken in silence, with nothing in the
        # prompt asking for JSON, so the free-text reply failed to parse and
        # every document was screened "unclear" with status "ok". Now it says
        # so, and the schema goes in the prompt instead.
        if (is.null(warned$schema)) {
          warned$schema <- TRUE
          gr_warn(sprintf(paste0("The '%s' schema could not be expressed as an ellmer type, so ",
                                 "those calls ask for JSON in the prompt instead of through ",
                                 "structured output. Replies that do not parse take the reader's ",
                                 "degraded path."), as_chr1(params$schema_name, "result")),
                  class = "gr_ellmer_schema")
        }
        one$chat(paste0(user, "\n\nReply with only a JSON object matching this JSON Schema, ",
                        "and nothing else:\n",
                        ellmer_json(body_values(params$schema))),
                 echo = "none")
      } else {
        ellmer_structured_text(one, user, type)
      }
    }
    txt <- tryCatch(ask(), error = function(e) e)
    # What is read below (the tokens, the stop reason, whether there was a
    # reply) is of this call alone.
    ellmer_forget(one, length(history))
    if (inherits(txt, "condition")) {
      # ellmer raises, rather than returns, a structured reply that stopped at
      # the output cap, so ellmer_finish_reason() below was never reached and
      # the cut-off read as an ordinary failure (finish_reason NA): claims,
      # the reconcile, the outline and the iterative step told the caller the
      # call "failed" instead of to raise the reply limit. Nothing of the reply
      # survives, so it stays a failure, but one that says why. Any other error
      # is a failure too, charged below as ellmer recorded it.
      fr <- ellmer_error_finish_reason(one, txt)
      if (!identical(normalise_finish_reason(fr), "length")) {
        # A reply ellmer could not read (chat_structured() found no JSON in
        # it, or JSON of the wrong shape) came back from a paid round trip,
        # and ellmer kept the turn and its token counts. Raised, it was
        # charged as the local count of the prompt and no reply at all. So a
        # call the chat holds a turn for fails with what ellmer says it cost;
        # one it holds none for (the request itself failed) is re-raised,
        # and charged its prompt as before.
        if (is.null(tryCatch(one$last_turn(), error = function(e) NULL))) stop(txt)
        return(gr_result(FALSE, error = conditionMessage(txt), model = model,
                         usage = ellmer_usage(one, params, ""), finish_reason = fr))
      }
      usage <- ellmer_usage(one, params, "")
      # A reply cut at the cap was billed for the whole cap: the limit this
      # chat sent, which is this call's cap unless the chat could not take
      # one. ellmer keeps no turn for it, so the local count would say free.
      if (identical(fr, "max_tokens") && !isTRUE(usage$output > 0L)) {
        sent <- as_int1(ellmer_model_config(one)$params$max_tokens)
        usage$output <- if (is.na(sent)) as_int1(params$max_output, 0L) else sent
      }
      return(gr_result(FALSE, error = conditionMessage(txt), model = model, usage = usage,
                       finish_reason = fr))
    }
    ellmer_result(txt, model, ellmer_usage(one, params, txt), ellmer_finish_reason(one))
  }

  # Unlike a bare backend, an ellmer chat wraps something addressable and
  # stable: a provider, a model, an endpoint. So this one CAN say what it is,
  # and a durable cache or a resumable store works across sessions. For the
  # real transport, that is the whole point of having them.
  cl <- hr_backend_client(handler, embed = embed, model = model,
                          embedding_model = paste0(model, "-embed"),
                          id = ellmer_identity(chat, model))
  # The chat bills as its own model whatever a recipe names, so pricing has to
  # be able to tell an ellmer client from a bare backend (client_billed_model()).
  class(cl) <- c("gr_ellmer_client", class(cl))
  cl
}

#' A stable identity for an ellmer chat: what will answer, not which object asked.
#'
#' What answers is more than a provider, a model and an endpoint. The sampling
#' parameters (temperature, max_tokens, reasoning effort), the provider-specific
#' `api_args`, and the chat's own system prompt (which the adapter keeps
#' whenever this package sends none) all live on the chat, and none of them
#' were in the id. Two chats that differed only there shared a cache: the one
#' at temperature 1.5 replayed the temperature-0 chat's answers, including the
#' replies its 200-token cap had cut off. The per-call cap does not need to be
#' here; cache_key() already carries it.
#'
#' A chat whose settings cannot be read (not ellmer's, or an ellmer that keeps
#' them somewhere else) gets a session-scoped id, the same safe default as a
#' bare [hr_backend_client()]: a cache that cannot be reused next session rather
#' than one that returns another chat's answers.
#' @noRd
ellmer_identity <- function(chat, model) {
  cfg <- ellmer_model_config(chat)
  if (is.null(cfg)) return(gr_new_id("ellmer"))
  provider <- tryCatch(chat$get_provider(), error = function(e) NULL)
  paste0("ellmer-", gr_hash(list(
    "readgpt-ellmer-v2", as_chr1(model, "?"),
    as_chr1(class(provider)[1], "?"),
    as_chr1(tryCatch(as_chr1(provider@base_url), error = function(e) NULL), "?"),
    params = cfg$params, extra_args = cfg$extra_args,
    system_prompt = as_chr1(tryCatch(chat$get_system_prompt(), error = function(e) NULL), ""))))
}

#' The settings an ellmer chat was built with: `params()` and `api_args`.
#'
#' ellmer 0.5.0 moved them from the provider to a Model object
#' (`$get_model_object()`) and deprecated the provider's copies, so the Model is
#' asked first and the provider only when there is no Model. `NULL` when neither
#' holds a readable `params` list.
#' @noRd
ellmer_model_config <- function(chat) {
  obj <- tryCatch(chat$get_model_object(), error = function(e) NULL)
  if (is.null(obj)) obj <- tryCatch(chat$get_provider(), error = function(e) NULL)
  params <- tryCatch(suppressWarnings(obj@params), error = function(e) NULL)
  if (!is.list(params)) return(NULL)
  extra <- tryCatch(suppressWarnings(obj@extra_args), error = function(e) NULL)
  list(params = params, extra_args = if (is.list(extra)) extra else list())
}

#' A copy of one call's chat that sends this call's output cap.
#'
#' ellmer fixes `max_tokens` when the chat is built and has no setter for it.
#' From 0.5.0 its public interface can still build the same chat with a
#' different limit: a new `Chat` from the clone's provider, its model object
#' with `max_tokens` replaced, its system prompt and its tools. Callbacks
#' registered with `$on_request_start()` and the like have no getter and are not
#' carried over. Returns `one` itself when it already sends that limit, and
#' `NULL` when this chat or this ellmer cannot be given one, so the caller can
#' say so.
#' @noRd
ellmer_capped <- function(one, max_output) {
  cap <- as_int1(max_output)
  model_obj <- tryCatch(one$get_model_object(), error = function(e) NULL)
  params <- tryCatch(model_obj@params, error = function(e) NULL)
  if (is.na(cap) || !is.list(params)) return(NULL)
  if (identical(as_int1(params$max_tokens), cap)) return(one)
  tryCatch({
    params$max_tokens <- cap
    model_obj@params <- params
    fresh <- ellmer::Chat$new(provider = one$get_provider(), model = model_obj,
                              system_prompt = one$get_system_prompt())
    tools <- one$get_tools()
    if (length(tools)) fresh$set_tools(tools)
    fresh
  }, error = function(e) NULL)
}

#' Why an ellmer reply stopped, in the provider's words or ellmer's.
#'
#' From ellmer 0.5.0 the assistant turn carries a normalised `finish_reason`
#' (`"max_tokens"` when the reply hit the output limit). Before that only the
#' provider's own reply is there, so that is read instead. Either way
#' gr_result() maps the truncation spellings to `"length"`. It used to be left
#' NA, so nothing downstream could tell a cut-off reply from a complete one.
#' @noRd
ellmer_finish_reason <- function(chat) {
  turn <- tryCatch(chat$last_turn(), error = function(e) NULL)
  if (is.null(turn)) return(NA_character_)
  fr <- tryCatch(as_chr1(turn@finish_reason, NA_character_), error = function(e) NA_character_)
  if (!is.na(fr) && nzchar(fr)) return(fr)
  js <- tryCatch(turn@json, error = function(e) NULL)
  fld <- function(x, nm) if (is.list(x)) x[[nm, exact = TRUE]] else NULL
  first <- function(x) if (is.list(x) && length(x)) x[[1]] else NULL
  status <- fld(js, "status")
  if (identical(as_chr1(status), "incomplete")) {
    status <- fld(fld(js, "incomplete_details"), "reason") %||% status
  }
  as_chr1(fld(js, "stop_reason") %||%                          # Anthropic
            fld(first(fld(js, "choices")), "finish_reason") %||% # Chat Completions
            fld(first(fld(js, "candidates")), "finishReason") %||% # Gemini
            status,                                             # Responses API
          NA_character_)
}

#' The stop reason behind an error ellmer raised for a reply, or NA.
#'
#' ellmer 0.5.0 checks the provider's stop reason before it keeps the turn, and
#' for a structured call a truncated reply is an error, so the chat holds no
#' turn to read it from. The chat is still asked first, in case a later ellmer
#' keeps the turn; otherwise the reason is read from ellmer's own message for
#' the two truncations it names. A message that says neither gives NA, which
#' the caller treats as the plain failure it always was.
#'
#' ellmer raises it through cli, which wraps the message to the console width
#' when it is formatted, so in a console narrower than the sentence (a narrow
#' RStudio pane, a split terminal) a line break stood where the patterns had a
#' space, and a truncated reply was reported as a plain failure with no stop
#' reason. The message is formatted unwrapped (cli.condition_width = Inf, the
#' setting testthat runs under, which is why no test saw a wrapped one), and
#' any run of white space, a line break and its indent included, is read as
#' one space.
#' @noRd
ellmer_error_finish_reason <- function(chat, e) {
  fr <- ellmer_finish_reason(chat)
  if (!is.na(fr)) return(fr)
  old <- options(width = 10000L, cli.width = 10000L, cli.condition_width = Inf)
  on.exit(options(old), add = TRUE)
  msg <- gsub("\033\\[[0-9;]*m", "", as_chr1(tryCatch(conditionMessage(e), error = function(x) "")))
  msg <- tryCatch(gsub("[[:space:]]+", " ", gsub("\u00a0", " ", msg, fixed = TRUE, useBytes = TRUE),
                       useBytes = TRUE),
                  error = function(x) msg)
  if (grepl("truncated because it hit the \\W*max_tokens\\W* limit", msg, perl = TRUE)) {
    return("max_tokens")
  }
  if (grepl("truncated because it exceeded the model's context window", msg, fixed = TRUE)) {
    return("context_window")
  }
  NA_character_
}

#' One structured ellmer reply as JSON text, with nothing lost on the way.
#'
#' Asked for UNCONVERTED where the chat allows it. ellmer's conversion turns an
#' array of one-element arrays into a list of scalars, which `auto_unbox` then
#' wrote as one flat array: a claims reconcile answering that every claim is
#' distinct, `[[1],[2],[3]]`, came back as `[1,2,3]`, was read as a single
#' group, and merged every claim into one. Unconverted, the value is the
#' provider's JSON parsed as lists, where an array stays a list and so stays an
#' array. Written back through as_json(), which writes each number with as
#' many significant digits as it takes to read back as the same number.
#' jsonlite's default of four decimals wrote a p-value of 0.00003 into the
#' extraction table as 0, and its `digits = NA` is 15 significant digits, which
#' wrote a 16-digit identifier, 1234567890123456, as 1.23456789012346e+15 and
#' so put 1234567890123460 in the table, with the quote check none the wiser.
#' The built-in client reads the provider's text itself and keeps both. A chat
#' whose `$chat_structured()` takes no `convert` (not ellmer's) is called as
#' before.
#' @noRd
ellmer_structured_text <- function(one, user, type) {
  f <- one$chat_structured
  takes_convert <- "convert" %in% names(tryCatch(formals(f), error = function(e) NULL))
  value <- if (takes_convert) {
    f(user, type = type, echo = "none", convert = FALSE)
  } else {
    f(user, type = type, echo = "none")
  }
  as.character(as_json.default(value, pretty = FALSE))
}

#' Whether this chat's provider sends an optional field as a required, nullable one.
#'
#' ellmer renders an object for the OpenAI family (OpenAI's strict mode) with
#' every field required and an optional one's type widened with "null". For an
#' enum that leaves null out of the values, so the model has to pick one and
#' cannot say the excerpt does not state it: fields_schema() makes every field
#' nullable precisely so that no chunk is pushed into inventing a value. Those
#' fields are then built with null among the values (see ellmer_type()).
#'
#' Decided as S7 dispatch would decide it: by the most specific of the provider
#' classes that render objects their own way. Ollama, Cloudflare and Snowflake
#' descend from the OpenAI-compatible provider but list only required fields,
#' so an optional enum there is left out, which already allows "none".
#' @noRd
.gr_ellmer_object_renderers <- c("ellmer::ProviderCloudflare", "ellmer::ProviderGoogleGemini",
                                 "ellmer::ProviderOllama", "ellmer::ProviderSnowflakeCortex",
                                 "ellmer::ProviderOpenAICompatible")

#' @noRd
ellmer_strict_nullable <- function(chat) {
  provider <- tryCatch(chat$get_provider(), error = function(e) NULL)
  cls <- class(provider)
  identical(cls[cls %in% .gr_ellmer_object_renderers][1], "ellmer::ProviderOpenAICompatible") &&
    is.function(tryCatch(ellmer::TypeJsonSchema, error = function(e) NULL))
}

#' The methods this adapter calls, and the check that they are there.
#'
#' Separated out so the requirement can be tested without ellmer installed.
#' That matters, because it is a requirement about ellmer.
#'
#' `set_system_prompt` is required, not optional. In this package the system
#' prompt IS the contract: "answer only from the excerpt", "reply exactly
#' NOT_IN_DOCUMENT", "copy passages verbatim", "rate 0 to 10". A chat that
#' cannot take one would send the user turn alone and report `ok = TRUE`: an
#' unconstrained answer with nothing anywhere to say it was unconstrained.
#' @noRd
.gr_ellmer_methods <- c("chat", "chat_structured", "clone", "set_turns",
                        "set_system_prompt")

#' @noRd
check_chat_methods <- function(chat) {
  # A closure is not subsettable, and passing the wrong thing here is the most
  # likely mistake. Say so in this function's own language rather than letting
  # `[[` raise "object of type 'closure' is not subsettable".
  if (!is.list(chat) && !is.environment(chat)) {
    gr_abort(paste0("`chat` must be an ellmer Chat object, not a ", class(chat)[1],
                    ". Pass the result of ellmer::chat_openai(), chat_anthropic(), ",
                    "chat_ollama() or similar."),
             class = "gr_bad_backend")
  }
  missing <- .gr_ellmer_methods[
    !vapply(.gr_ellmer_methods, function(m) is.function(chat[[m]]), logical(1))]
  if (length(missing)) {
    gr_abort(sprintf(paste0("`chat` does not look like an ellmer Chat: it has no %s method(s). ",
                            "Pass the result of ellmer::chat_openai(), chat_anthropic(), ",
                            "chat_ollama() or similar."),
                     paste(sprintf("`%s()`", missing), collapse = ", ")),
             class = "gr_bad_backend")
  }
  invisible(TRUE)
}

#' Turn an ellmer reply into a `gr_result`, honouring the empty-completion rule.
#'
#' The same invariant `handler_result()` enforces for every other handler: an
#' empty reply is a refusal, a content filter or a tool call, not an answer.
#' Building the `gr_result` inside the handler bypassed that check, so a run in
#' which every call was refused reported zero errors and billed them as paid.
#' `finish_reason` is the stop reason read from the chat's last turn.
#' @noRd
ellmer_result <- function(txt, model, usage, finish_reason = NA_character_) {
  txt <- as_chr1(txt)
  if (!nzchar(trimws(txt))) {
    return(gr_result(FALSE, text = "", error = "empty completion", model = model,
                     finish_reason = "empty", usage = usage))
  }
  gr_result(TRUE, text = txt, model = model, usage = usage, finish_reason = finish_reason)
}

#' Take the `before` turns a chat was given as history off it again. ellmer's
#' get_tokens() pairs each reply with a user turn and stops when their numbers
#' differ, as they do after a history that opens with an assistant turn, and
#' the tokens the provider reported were then lost.
#' @noRd
ellmer_forget <- function(chat, before) {
  if (before > 0L) tryCatch({
    turns <- chat$get_turns()
    chat$set_turns(turns[-seq_len(min(before, length(turns)))])
  }, error = function(e) NULL)
  invisible(NULL)
}

#' The earlier turns of a conversation as ellmer's turn objects: an empty
#' list for none, NULL when this ellmer cannot make them.
#' @noRd
ellmer_history <- function(turns) {
  tryCatch(lapply(turns, function(t) {
    text <- list(ellmer::ContentText(t$content))
    if (identical(t$role, "assistant")) ellmer::AssistantTurn(text) else ellmer::UserTurn(text)
  }), error = function(e) NULL)
}

#' Every message that is not a system message, as one text.
#' @noRd
ellmer_flat_text <- function(messages) {
  keep <- !vapply(messages, function(m) as_chr1(m$role, "user") %in% c("system", "developer"),
                  logical(1))
  paste(vapply(messages[keep], function(m) as_chr1(m$content), character(1)), collapse = "\n\n")
}

#' Split harnessr messages into ellmer's two slots.
#'
#' ellmer has a system prompt and a turn; this package has a list of roles. The
#' mapping is separated out because it is the part most likely to be wrong and
#' the only part that can be tested without ellmer installed. Note the last
#' clause: a prompt made only of system messages must still send *something* as
#' the user turn, or the provider receives an empty request.
#'
#' A conversation with an assistant message keeps its roles: `turns` holds the
#' messages before the last user one, messages of the same role in a row
#' joined and blank ones left out, and `user` is the last. One that ends with
#' the assistant leaves nothing for the user to say, so it is joined into one
#' user text as before, with `flat` TRUE. Without an assistant message
#' `turns` is empty and `user` is every message, joined.
#' @noRd
ellmer_split_messages <- function(messages) {
  is_sys <- vapply(messages, function(m) as_chr1(m$role, "user") %in% c("system", "developer"),
                   logical(1))
  txt <- function(ms) paste(vapply(ms, function(m) as_chr1(m$content), character(1)),
                            collapse = "\n\n")
  sys <- txt(messages[is_sys])
  user <- ellmer_flat_text(messages)
  if (!nzchar(trimws(user))) {
    # Everything was a system message. Send it as the user turn and leave the
    # system prompt empty rather than asking a model to answer nothing.
    return(list(system = "", user = sys, turns = list(), flat = FALSE))
  }
  role <- vapply(messages, function(m) {
    if (identical(as_chr1(m$role, "user"), "assistant")) "assistant" else "user"
  }, character(1))
  said <- !is_sys & nzchar(trimws(vapply(messages, function(m) as_chr1(m$content), character(1))))
  said <- which(said)
  if (!any(role[said] == "assistant")) {
    return(list(system = sys, user = user, turns = list(), flat = FALSE))
  }
  runs <- unname(split(said, cumsum(c(TRUE, diff(role[said] == "assistant") != 0))))
  turns <- lapply(runs, function(i) list(role = role[i[1]], content = txt(messages[i])))
  last <- turns[[length(turns)]]
  if (!identical(last$role, "user")) {
    return(list(system = sys, user = user, turns = list(), flat = TRUE))
  }
  list(system = sys, user = last$content, turns = turns[-length(turns)], flat = FALSE)
}

#' Token usage from an ellmer chat, with a local fallback.
#'
#' `$get_tokens()` returns a data frame whose exact columns are ellmer's to
#' change. Rather than depend on a shape, read whatever looks like input,
#' cached input and output counts and otherwise count locally. The input
#' returned holds its cached part, as every usage record in this package
#' does. A wrong usage figure would silently corrupt every cost estimate and
#' budget decision downstream, and this package's own tokenizer is
#' deliberately biased to over-count.
#' @noRd
ellmer_usage <- function(chat, params, txt) {
  local <- usage_record(as_int1(params$prompt_tokens, 0L), sum(hr_count_tokens(as_chr1(txt))),
                        local_provenance())
  tk <- tryCatch(chat$get_tokens(), error = function(e) NULL)
  if (!is.data.frame(tk) || !nrow(tk)) return(local)
  pick <- function(pattern) {
    col <- grep(pattern, names(tk), ignore.case = TRUE, value = TRUE)[1]
    if (is.na(col)) return(NA_integer_)
    v <- suppressWarnings(as.numeric(int64_numbers(tk[[col]])))
    # A column that is there but holds nothing usable (all NA, or text, which
    # is what an unfamiliar provider's get_tokens() may well give) is UNKNOWN,
    # not zero. `sum(na.rm = TRUE)` returned 0, which is finite, so the NA below
    # never fired and the local estimate was never used: a real call recorded as
    # having spent no tokens at all, and costed at nothing.
    if (!length(v) || all(is.na(v))) return(NA_integer_)
    v <- sum(v, na.rm = TRUE)
    if (is.finite(v)) as.integer(v) else NA_integer_
  }
  inp <- pick("^input|prompt")
  out <- pick("^output|completion")
  # ellmer reports the input tokens a provider served from its prompt cache
  # in a column of their own, `cached_input`, and leaves them out of `input`
  # (for OpenAI `input` is the prompt less its cached tokens; for Anthropic it
  # is the uncached remainder plus the cache writes). Reading `input` alone
  # recorded a 10,000-token prompt with 9,800 cached as 200 tokens, priced the
  # rest at nothing and kept it from the spending limit. They are counted into
  # the input here and kept as `cached_input`, the shape the built-in client
  # records (parse_response()), so a cached price applies when one is set and
  # the input price when none is. A column that is absent or unusable adds
  # nothing, as before.
  cached <- pick("^cached")
  # A negative sum is no count: it adds nothing and is not recorded, so an
  # unfamiliar shape cannot lower the input.
  if (!is.na(cached) && cached < 0L) cached <- NA_integer_
  if (!is.na(inp) && !is.na(cached)) inp <- inp + cached
  # Both from ellmer: plain counts, which settle_usage() records as reported.
  # Either one counted here says so, as the whole local record does above.
  if (!is.na(inp) && !is.na(out)) {
    u <- list(input = inp, output = out)
    if (!is.na(cached)) u$cached_input <- cached
    return(u)
  }
  # An input counted locally is of the whole prompt, so it already holds the
  # cached part; the count is kept beside it, held to the input it is part of.
  usage_record(input = if (is.na(inp)) local$input else inp,
               output = if (is.na(out)) local$output else out,
               provenance = local$provenance,
               cached_input = if (is.na(cached)) NA_integer_
                              else if (is.na(inp)) min(cached, local$input) else cached)
}

#' Convert a JSON Schema object to an ellmer type.
#'
#' Returns NULL for anything it cannot express, so the caller can degrade rather
#' than send something wrong. Handles objects, arrays, scalars and enums, nested
#' to any depth, and the nullable form `type = c("string", "null")`. Every
#' schema this package sends is made of these.
#'
#' The type is read as a VECTOR. It was read with as_chr1(), which joins
#' `c("string", "null")` into "string\nnull"; no branch matched that, so the
#' screening, extraction and claims schemas (all of which have nullable fields)
#' converted to NULL and went out as a bare chat with no schema. Every
#' document was then screened "unclear" with status "ok". Arrays of objects
#' (claims, outline, preview plans) and arrays of arrays (claim reconciliation)
#' were refused the same way.
#'
#' Limits a type has no place for are written into its description
#' (ellmer_limits()): dropped, the model was free to rate 9 out of 5.
#'
#' A field that is nullable, or that the object does not list as required,
#' becomes `required = FALSE` in ellmer, which sends it as nullable to
#' providers that demand every field and as optional to the rest. Descriptions
#' are carried, because in this package they are instructions ("copied
#' verbatim, or null if none does"). A null among an enum's values is the
#' nullable marker, not a value.
#'
#' `null_in_enum = TRUE` is for providers that send an optional field as a
#' required, nullable one (ellmer_strict_nullable()). ellmer widens such an
#' enum's type with "null" but not its values, which under strict decoding
#' forces a choice; so an optional enum is sent as the JSON Schema the built-in
#' client sends, `{"type": ["string", "null"], "enum": [..., null]}`.
#' @noRd
ellmer_type <- function(schema, null_in_enum = FALSE) {
  convert <- function(p, required = TRUE) {
    if (!is.list(p)) return(NULL)
    types <- as.character(unlist(p$type, use.names = FALSE))
    kind <- setdiff(types, "null")
    if (length(kind) != 1L) return(NULL)
    req <- required && !("null" %in% types)
    desc <- if (is.character(p$description) && length(p$description) == 1L) p$description
    desc <- ellmer_limits(p, kind, desc)
    switch(kind,
      string = {
        if (length(p$enum)) {
          vals <- as.character(unlist(p$enum, use.names = FALSE))
          vals <- vals[!is.na(vals)]
          if (!length(vals)) return(NULL)
          if (!req && isTRUE(null_in_enum)) {
            json <- list(type = list("string", "null"), enum = c(as.list(vals), list(NULL)))
            if (!is.null(desc)) json$description <- desc
            # required = TRUE: already nullable, so ellmer must not widen it again.
            return(ellmer::TypeJsonSchema(description = desc, required = TRUE, json = json))
          }
          ellmer::type_enum(values = vals, description = desc, required = req)
        } else {
          ellmer::type_string(description = desc, required = req)
        }
      },
      integer = ellmer::type_integer(description = desc, required = req),
      number  = ellmer::type_number(description = desc, required = req),
      boolean = ellmer::type_boolean(description = desc, required = req),
      array = {
        items <- convert(p$items %||% list())
        if (is.null(items)) return(NULL)
        ellmer::type_array(items = items, description = desc, required = req)
      },
      object = {
        props <- p$properties
        if (!is.list(props) || !length(props) || is.null(names(props))) return(NULL)
        need <- as.character(unlist(p$required, use.names = FALSE))
        fields <- list()
        for (nm in names(props)) {
          ty <- convert(props[[nm]], nm %in% need)
          if (is.null(ty)) return(NULL)
          fields[[nm]] <- ty
        }
        do.call(ellmer::type_object, c(list(.description = desc), fields, list(.required = req)))
      },
      NULL)
  }
  if (!is.list(schema) ||
      !identical(setdiff(as.character(unlist(schema$type, use.names = FALSE)), "null"), "object")) {
    return(NULL)
  }
  tryCatch(convert(body_values(schema)), error = function(e) NULL)
}

#' A schema, or a part of one, as the JSON text a prompt or a description holds.
#' @noRd
ellmer_json <- function(x) {
  if (has_json_integer(x)) return(with_json_integers(x, ellmer_json))
  jsonlite::toJSON(label_utf8_deep(x), auto_unbox = TRUE, null = "null", digits = NA)
}

#' The JSON Schema keywords that limit a value and that ellmer's types lack.
#' @noRd
.gr_ellmer_limits <- c("enum", "const", "minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum",
                       "multipleOf", "minLength", "maxLength", "pattern", "format", "minItems",
                       "maxItems", "uniqueItems", "minProperties", "maxProperties")

#' A field's description with the limits its ellmer type cannot carry added,
#' as the schema writes them. A string's `enum` is carried by the type.
#' @noRd
ellmer_limits <- function(p, kind, desc) {
  has <- setdiff(intersect(.gr_ellmer_limits, names(p)), if (kind == "string") "enum")
  limits <- p[has]
  limits <- limits[lengths(limits) > 0L]
  if (!length(limits)) return(desc)
  if (!is.null(limits$enum)) limits$enum <- json_values(limits$enum)
  paste(c(desc, paste0("The value must meet this JSON Schema: ", as.character(ellmer_json(limits)))),
        collapse = " ")
}
