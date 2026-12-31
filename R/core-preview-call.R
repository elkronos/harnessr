#' Inspect one fixed text request offline
#'
#' Check the settings of a plain text call against an exact chat model entry.
#' With messages, count the prompt using the built-in heuristic and compute
#' the parameters a fresh [hr_mock_client()] handler would see. This calls
#' no handler. It has no client, tools, schema, cache, replay or retries.
#' It does not select a provider, check an account or approve spending.
#'
#' A call it cannot preview stops with an error of class
#' `hr_preview_unsupported`: a model id that is not in the registry, or a
#' session tokenizer other than `"heuristic"`, for example.
#'
#' @param model One registered chat model ID. Use a public identifier.
#' @param max_output Positive integer output limit. A limit that would have
#'   to change to fit the model or prompt is refused.
#' @param effort One fixed reasoning effort supported by the model's listed
#'   levels. Leave it at \code{NULL} to omit the field. An explicit
#'   \code{"none"} is a separate choice.
#' @param temperature Optional fixed temperature as in [hr_call()].
#' @param messages Optional list of plain text messages. Each is a list
#'   with \code{role} (system, user or assistant) and \code{content}.
#' @return A list with `format`, `model`, `effort`, `temperature`, `max_output`,
#'   `context_window`, `tokenizer`, `settings` (a hash), `priced`, `as_of`,
#'   `prompt_tokens`, `estimate_usd`, `request_hash`, `sent_max_output` and
#'   `sent_estimate_usd`. `estimate_usd` is `NA` without `messages`, and for a
#'   model with no registered price. The built-in models have none until you set
#'   one with [hr_register_model()].
#'
#'   The list holds the settings, estimated input tokens, cost estimate
#'   in US dollars at the full output limit, and a hash of the messages and
#'   handler parameters. Missing counts, prices and hashes give \code{NA}.
#'   \code{max_output} and \code{estimate_usd} are for the limit you asked
#'   for, which is what a mock handler sees. An HTTP client raises a low
#'   limit for a reasoning model to leave room for its reasoning
#'   (\code{reasoning_floor} in [hr_options()]) and the provider can bill all
#'   of it. \code{sent_max_output} is the limit it sends and
#'   \code{sent_estimate_usd} the cost at that limit. They equal the other
#'   two when nothing is raised. Without messages the prompt's size is
#'   unknown, so \code{sent_max_output} is the most that can be sent.
#'   The estimate assumes uncached text at the registered rates for one
#'   call. It is neither a spending limit nor a reservation. The model ID
#'   is visible. Keep the result private if a hash could reveal a guessable
#'   input. An HTTP client may use different fields or other defaults.
#' @seealso [hr_call()], [hr_estimate_cost()], [hr_preview_config()],
#'   [hr_register_model()]
#' @examples
#' client <- hr_mock_client()
#' hr_preview_call("mock-model", 40L, messages = list(
#'   list(role = "user", content = "How many days are in a week?")
#' ))
#' length(client$calls())
#' @export
hr_preview_call <- function(model, max_output, effort = NULL, temperature = NULL,
                            messages = NULL) {
  plain_args()
  # Resolve lazy arguments before inspecting any shared registry or option.
  force(model)
  force(max_output)
  force(effort)
  force(temperature)
  force(messages)
  scalar <- function(x) is.null(attributes(x)) && length(x) == 1L && !is.na(x)
  text <- function(x) is.character(x) && scalar(x)
  number <- function(x) typeof(x) %in% c("integer", "double") && scalar(x) && is.finite(x)
  refuse <- function(msg) gr_abort(msg, class = "hr_preview_unsupported")
  if (!text(model) || !grepl("^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}\\z", model, perl = TRUE) ||
      is.null(model_exact(model))) {
    refuse("Choose an exact model ID from the registry using letters, digits, dots, underscores or hyphens.")
  }
  info <- hr_model_info(model)
  plain <- function(x) {
    is.null(attributes(x)) && typeof(x) %in% c("integer", "double", "character", "logical") &&
      length(x) == 1L
  }
  if (!all(vapply(info, plain, logical(1))) ||
      !identical(info$kind, "chat") || !isTRUE(info$certain)) {
    refuse("Choose a chat model with known limits.")
  }
  if (!identical(hr_tokenizer(details = TRUE), list(name = "heuristic", custom = FALSE))) {
    refuse("Select the built-in heuristic tokenizer before previewing a call.")
  }
  if (!number(max_output) || max_output != floor(max_output) || max_output < 1 ||
      max_output > info$max_output || max_output > info$context_window - 32) {
    refuse("Choose a whole output limit that fits the model.")
  }
  if (!is.null(effort)) {
    if (!text(effort) || !effort %in% .gr_effort_levels || !isTRUE(info$reasoning) ||
        is.na(info$effort_levels) ||
        !effort %in% strsplit(info$effort_levels, "|", fixed = TRUE)[[1L]]) {
      refuse("Choose one fixed effort listed for this model or leave it unset.")
    }
  }
  if (!is.null(temperature) && (!number(temperature) || temperature < 0 ||
                                !model_takes_temperature(info))) {
    refuse("Choose a supported temperature or leave it unset.")
  }
  temperature <- call_temperature(temperature, info)
  limits <- list(hr_options("safety_margin"), hr_options("min_output_tokens"))
  if (!all(vapply(limits, number, logical(1))) || (!is.null(temperature) && !number(temperature))) {
    refuse("Use plain numeric session settings.")
  }
  out <- list(format = 1L, model = model, effort = effort, temperature = temperature,
              max_output = as.integer(max_output), context_window = info$context_window,
              tokenizer = "heuristic",
              settings = hr_hash(list(info, as.numeric(unlist(limits)))),
              priced = !is.na(info$input_usd) && !is.na(info$output_usd), as_of = info$as_of,
              prompt_tokens = NA_integer_, estimate_usd = NA_real_, request_hash = NA_character_,
              sent_max_output = reasoning_output_cap(max_output, info, 0),
              sent_estimate_usd = NA_real_)
  if (is.null(messages)) return(out)
  valid <- function(m) {
    typeof(m) == "list" && identical(attributes(m), list(names = c("role", "content"))) &&
      text(m$role) && m$role %in% c("system", "user", "assistant") && text(m$content)
  }
  if (typeof(messages) != "list" || !is.null(attributes(messages)) || !length(messages) ||
      !all(vapply(messages, valid, logical(1)))) {
    refuse("Use a list of plain text messages, each with role and content in that order.")
  }
  messages <- normalise_messages(messages)
  tokens <- sum(hr_count_tokens(vapply(messages, message_count_text, character(1)), model = model)) +
    thinking_tokens(messages)
  cap <- call_cap(max_output, info, tokens)
  if (cap != max_output) refuse("The prompt leaves too little room for the selected output limit.")
  params <- list(model = model, max_output = cap, temperature = temperature,
                 schema = NULL, schema_name = "result", prompt_tokens = tokens)
  if (!is.null(effort)) params$effort <- effort_to_send(effort, "call", info)
  out$prompt_tokens <- tokens
  out$request_hash <- hr_hash(list(messages = messages, params = params))
  out$estimate_usd <- token_cost_usd(info, tokens, cap)
  # The cap the HTTP body carries (request_body()), which the governor prices.
  out$sent_max_output <- reasoning_output_cap(cap, info, tokens)
  out$sent_estimate_usd <- token_cost_usd(info, tokens, out$sent_max_output)
  out
}
