# core-transport-messages.R: Anthropic's Messages API, with prompt caching.
#
# hr_client() spoke two dialects, OpenAI's Responses and Chat Completions.
# Claude was reached through Anthropic's OpenAI-compatible endpoint, which
# does no prompt caching: in a coding agent every step resends the whole
# conversation at full price. OpenAI caches a repeated prefix by itself;
# Anthropic caches only what the request marks with `cache_control`, and only
# on its own API. `api = "messages"` speaks that API: the system prompt and
# tools in their own fields, tool calls as `tool_use` and `tool_result`
# blocks, and two cache marks, one at the end of the stable prefix (system
# prompt and tools) and one on the last block of the conversation, so each
# step reads everything the step before it wrote.
#
# The usage block of a reply needs nothing new: parse_response() already
# counts `cache_read_input_tokens` and `cache_creation_input_tokens` into the
# input and prices them (core-transport-http.R).

#' The API version sent in `anthropic-version`. On this version `temperature`,
#' `top_p` and `top_k` are refused, so a Messages request never carries them.
#' @noRd
.hr_anthropic_version <- "2026-10-21"

#' The API root a Messages client uses when none is given.
#' @noRd
.hr_anthropic_base <- "https://api.anthropic.com/v1"

#' The key a Messages client sends: the client's own, then the
#' `harnessr.api_key` option, then `ANTHROPIC_API_KEY`. Never the OpenAI key.
#' A blank key that was given is no key, as in api_key_value().
#' @noRd
messages_key_value <- function(key = NULL) {
  k <- trimws(as_chr1(key %||% getOption("harnessr.api_key", "")))
  if (is.null(key) && !nzchar(k)) k <- trimws(as_chr1(Sys.getenv("ANTHROPIC_API_KEY")))
  if (grepl("[[:cntrl:]]", k)) {
    gr_abort(paste0("The API key contains a control character. A line break inside a key is ",
                    "usually a stray line ending; check ANTHROPIC_API_KEY, ",
                    "options(harnessr.api_key =) and the `api_key` passed to hr_client()."),
             class = c("gr_bad_key", "gr_auth_error"))
  }
  k
}

#' The headers of a Messages request: `x-api-key` and `anthropic-version`,
#' with the client's own headers winning, matched without regard to case.
#' NULL when there is neither a key nor a header of the client's.
#' @noRd
messages_headers <- function(client) {
  user <- normalise_headers(client$headers)
  key <- messages_key_value(client$api_key)
  if (!nzchar(key) && length(user) == 0L) return(NULL)
  h <- c(`anthropic-version` = .hr_anthropic_version)
  if (nzchar(key)) h <- c(`x-api-key` = key, h)
  if (length(user)) h <- c(h[!(tolower(names(h)) %in% tolower(names(user)))], user)
  h[!is.na(h)]
}

#' Whether a request of this client may write to a prompt cache billed at a
#' rate of its own: a Messages client that marks its requests, or whose extra
#' fields, or the call's (`extra`), do.
#' @noRd
messages_may_write_cache <- function(client, extra = NULL) {
  identical(client$api, "messages") &&
    (!is.null(messages_cache_mark(client)) || !is.null(client$extra_body$cache_control) ||
       !is.null(extra$cache_control))
}

#' A cache mark, or NULL when the client caches nothing.
#' @noRd
messages_cache_mark <- function(client) {
  ttl <- as_chr1(client$prompt_cache, "5m")
  if (identical(ttl, "none")) return(NULL)
  if (identical(ttl, "1h")) list(type = "ephemeral", ttl = "1h") else list(type = "ephemeral")
}

#' How many times the input price Anthropic bills a one-hour cache write at.
#' A five-minute write is 1.25 times.
#' @noRd
.hr_cache_1h_write_factor <- 2

#' And a five-minute one.
#' @noRd
.hr_cache_5m_write_factor <- 1.25

#' Warn, once per model in a session, that a one-hour cache is asked for and
#' the model's cache-write price is below the one-hour rate. A model has one
#' cache-write price, `cache_write_usd`, and the life of the cache is no
#' input to any cost: with the five-minute rate registered or assumed, every
#' one-hour write is recorded below what is billed, and the spending limit
#' admits requests on the lower figure. A client with a one-hour cache writes
#' nothing at the five-minute rate, so registering the one-hour rate as
#' `cache_write_usd` prices its writes rightly. Quiet for a model with no
#' input price (its cost is NA anyway) and for a write price at or above the
#' one-hour rate. Never stops a request.
#' @noRd
messages_warn_1h_price <- function(model) {
  model <- as_chr1(model, "")
  if (!nzchar(model)) return(invisible(NULL))
  info <- tryCatch(suppressWarnings(hr_model_info(model)), error = function(e) NULL)
  input_usd <- as_num1(info$input_usd)
  if (is.na(input_usd) || input_usd <= 0) return(invisible(NULL))
  need <- .hr_cache_1h_write_factor * input_usd
  write_usd <- as_num1(info$cache_write_usd)
  if (!is.na(write_usd) && write_usd >= need - 1e-9) return(invisible(NULL))
  if (!price_warning_first("cache_1h", model)) return(invisible(NULL))
  price_warn(sprintf(paste0(
    "hr_client(prompt_cache = \"1h\") asks for a one-hour prompt cache, which Anthropic bills ",
    "at %s times the input price for the tokens written, but model '%s' has %s. Its cache ",
    "writes are recorded below what is billed, and the spending limit (max_cost_usd) is ",
    "checked against the lower figure. Register the one-hour rate with ",
    "hr_register_model(cache_write_usd = %s), or use prompt_cache = \"5m\". ",
    "Shown once per model per session."),
    format(.hr_cache_1h_write_factor), model,
    if (is.na(write_usd)) "no cache_write_usd, so writes are priced at 1.25 times it"
    else sprintf("cache_write_usd = %s", format(write_usd, scientific = FALSE)),
    format(need, scientific = FALSE)),
    class = "hr_cache_write_price", model = model, cache_write_usd = write_usd,
    needed_usd = need, ttl = "1h")
}

#' Warn, once per model in a session, that a request wrote to the five-minute
#' cache at a price nobody registered.
#'
#' Without `cache_write_usd` the tokens written are priced at an assumed rate
#' (token_cost_usd()). Given after a reply that reports tokens written, not
#' when the request is built: a prompt too short to be cached writes none.
#' Only for a request on a trace, which is where a cost and a limit are kept.
#' @noRd
messages_warn_5m_price <- function(client, model, usage, trace) {
  if (!inherits(trace, "gr_trace") || !identical(client$api, "messages")) return(invisible(NULL))
  mark <- messages_cache_mark(client)
  if (is.null(mark) || identical(mark$ttl, "1h")) return(invisible(NULL))
  written <- as_num1(usage$cache_write, 0)
  if (is.na(written) || written <= 0) return(invisible(NULL))
  model <- as_chr1(model, "")
  info <- tryCatch(suppressWarnings(hr_model_info(model)), error = function(e) NULL)
  input_usd <- as_num1(info$input_usd)
  if (is.na(input_usd) || input_usd <= 0 || !is.na(as_num1(info$cache_write_usd))) {
    return(invisible(NULL))
  }
  if (!price_warning_first("cache_5m", model)) return(invisible(NULL))
  need <- .hr_cache_5m_write_factor * input_usd
  price_warn(sprintf(paste0(
    "Model '%s' wrote to the five-minute prompt cache and has no cache_write_usd, so the ",
    "tokens written are priced at %s times the input price, the rate Anthropic documents. ",
    "Register the rate you are billed with hr_register_model(cache_write_usd = %s), or use ",
    "hr_client(prompt_cache = \"none\"). Shown once per model per session."),
    model, format(.hr_cache_5m_write_factor), format(need, scientific = FALSE)),
    class = "hr_cache_write_price", model = model, cache_write_usd = NA_real_,
    needed_usd = need, ttl = "5m")
}

#' A tool call's arguments as the object `tool_use` takes. Arguments a model
#' wrote that are not a JSON object go back as an empty object: the API
#' accepts only an object there, and the failed call's text is already in
#' the conversation through its tool result.
#' @noRd
messages_tool_input <- function(args) {
  v <- tryCatch(jsonlite::parse_json(as_chr1(args, "{}"), simplifyVector = FALSE),
                error = function(e) NULL)
  if (is.list(v) && (length(v) == 0L || !is.null(names(v)))) {
    if (!length(v)) v <- stats::setNames(list(), character(0))
    return(v)
  }
  stats::setNames(list(), character(0))
}

#' The thinking a reply carries, as stored on a result and on the assistant
#' message that goes back: `json`, the reply's whole content as JSON text, and
#' `tokens`, what its thinking counts as input on a later request. NULL for a
#' reply with no thinking block. The content is kept whole because the API
#' wants the message back as it sent it, blocks in order. It is text so that
#' a cache file, a trace and a checkpoint give it back unchanged.
#' @noRd
thinking_record <- function(x) {
  if (is.null(x)) return(NULL)
  json <- if (is.list(x)) as_chr1(x[["json", exact = TRUE]], NA_character_) else NA_character_
  if (is.na(json) || is.null(thinking_blocks(json))) {
    gr_abort("`thinking` must be the `thinking` of an earlier reply, unchanged.",
             class = "gr_bad_setting")
  }
  tokens <- as_int1(x[["tokens", exact = TRUE]], NA_integer_)
  list(json = mark_utf8(json), tokens = if (is.na(tokens) || tokens < 0L) 0L else tokens)
}

#' The content blocks of stored thinking, or NULL when they cannot be read.
#' @noRd
thinking_blocks <- function(json) {
  v <- tryCatch(jsonlite::parse_json(json, simplifyVector = FALSE), error = function(e) NULL)
  if (!is.list(v) || !length(v) || !is.null(names(v)) || !all(vapply(v, is.list, logical(1)))) {
    return(NULL)
  }
  v
}

#' Whether a content block holds thinking.
#' @noRd
is_thinking_block <- function(b) {
  is.list(b) && as_chr1(b[["type", exact = TRUE]], "") %in% c("thinking", "redacted_thinking")
}

#' The thinking of a Messages reply (see thinking_record()). Its tokens are
#' the reply's output less its text and calls: that includes progress
#' updates, which `thinking_tokens` leaves out.
#' @noRd
messages_reply_thinking <- function(parsed, output, text, calls) {
  cont <- if (is.list(parsed)) parsed[["content", exact = TRUE]] else NULL
  if (!is.list(cont) || !any(vapply(cont, is_thinking_block, logical(1)))) return(NULL)
  json <- wire_json(unname(cont))
  output <- as_int1(output, NA_integer_)
  tokens <- if (is.na(output)) ceiling(nchar(json, type = "bytes") / 4)
            else max(0, output - sum(hr_count_tokens(reply_counted_text(text, calls))))
  list(json = json, tokens = as.integer(tokens))
}

#' The input tokens the thinking on messages counts for.
#' @noRd
thinking_tokens <- function(messages) {
  sum(vapply(messages, function(m) {
    th <- m[["thinking", exact = TRUE]]
    if (is.null(th)) 0L else as_int1(th[["tokens", exact = TRUE]], 0L)
  }, integer(1)))
}

#' An assistant message's own blocks as the API sent them, or NULL when it
#' has no thinking or its text or calls were changed since: thinking is only
#' valid beside what the model wrote with it.
#' @noRd
messages_own_blocks <- function(m) {
  th <- m[["thinking", exact = TRUE]]
  if (is.null(th)) return(NULL)
  blocks <- thinking_blocks(th$json)
  if (is.null(blocks)) return(NULL)
  own <- list(content = blocks)
  same <- identical(messages_reply_text(own), trimws(as_chr1(m$content, ""))) &&
    messages_same_calls(messages_reply_calls(own), m[["tool_calls", exact = TRUE]])
  if (same) blocks else NULL
}

#' Whether two lists of tool calls ask for the same: the ids, the names and
#' the arguments. Arguments are compared as values where both are JSON, since
#' white space, the order of the fields and 1 for 1.0 change nothing.
#' @noRd
messages_same_calls <- function(a, b) {
  field <- function(calls, nm) vapply(calls %||% list(), function(cl) as_chr1(cl[[nm, exact = TRUE]], ""),
                                      character(1), USE.NAMES = FALSE)
  if (!identical(field(a, "id"), field(b, "id")) || !identical(field(a, "name"), field(b, "name"))) {
    return(FALSE)
  }
  same_args <- function(x, y) {
    # No arguments at all are an empty object.
    if (!nzchar(trimws(x))) x <- "{}"
    if (!nzchar(trimws(y))) y <- "{}"
    if (identical(x, y)) return(TRUE)
    parsed <- tryCatch(lapply(list(x, y), jsonlite::parse_json, simplifyVector = FALSE),
                       error = function(e) NULL)
    !is.null(parsed) && same_json(parsed[[1L]], parsed[[2L]])
  }
  all(as.logical(mapply(same_args, field(a, "arguments"), field(b, "arguments"))))
}

#' Whether two values parse_json() gave are the same JSON value.
#' @noRd
same_json <- function(a, b) {
  if (is.list(a) && is.list(b)) {
    if (length(a) != length(b) || is.null(names(a)) != is.null(names(b))) return(FALSE)
    if (!is.null(names(a)) && !identical(names(a), names(b))) {
      if (anyDuplicated(names(a)) || !setequal(names(a), names(b))) return(FALSE)
      b <- b[match(names(a), names(b))]
    }
    return(all(as.logical(mapply(same_json, a, b, SIMPLIFY = TRUE, USE.NAMES = FALSE))))
  }
  if (is.numeric(a) && is.numeric(b)) return(isTRUE(a == b))
  identical(a, b)
}

#' Drop the thinking on messages that no longer follow what they followed
#' when the model wrote them. Some models refuse a thinking block when
#' anything before it changed, so from the first message that differs from
#' `before`, none is kept; the thinking ahead of it stays valid. Returns
#' `messages` and `n`, how many messages lost theirs.
#' @noRd
thinking_drop_changed <- function(messages, before) {
  has <- vapply(messages, function(m) !is.null(m[["thinking", exact = TRUE]]), logical(1))
  if (!any(has)) return(list(messages = messages, n = 0L))
  sent <- function(m) m[intersect(c("role", "content", "tool_calls", "tool_call_id"), names(m))]
  at <- 1L
  while (at <= min(length(messages), length(before)) &&
         identical(sent(messages[[at]]), sent(before[[at]]))) at <- at + 1L
  gone <- which(has & seq_along(messages) >= at)
  for (i in gone) messages[[i]]$thinking <- NULL
  list(messages = messages, n = length(gone))
}

#' Messages as the Messages API takes them: the leading system and developer
#' messages joined into the system prompt; every other message as a list of
#' content blocks, a tool message as a `tool_result` block in a user turn,
#' an assistant's tool calls as `tool_use` blocks after its text, a system
#' message later in the conversation as a user text block; then turns of the
#' same role merged, since the API wants user and assistant to alternate.
#' Empty text blocks are left out, since the API refuses them. An assistant
#' message that carries its thinking goes back as the API sent it.
#' @noRd
messages_convert <- function(messages) {
  lead <- 0L
  while (lead < length(messages) && messages[[lead + 1L]]$role %in% c("system", "developer")) {
    lead <- lead + 1L
  }
  sys <- vapply(messages[seq_len(lead)], function(m) as_chr1(m$content, ""), character(1))
  sys <- sys[nzchar(sys)]
  rest <- messages[seq.int(lead + 1L, length.out = length(messages) - lead)]
  text_block <- function(t) if (nzchar(t)) list(list(type = "text", text = t)) else list()
  turns <- list()
  for (m in rest) {
    content <- as_chr1(m$content, "")
    if (identical(m$role, "tool")) {
      block <- list(type = "tool_result", tool_use_id = m$tool_call_id)
      if (nzchar(content)) block$content <- content
      role <- "user"
      blocks <- list(block)
    } else if (identical(m$role, "assistant")) {
      role <- "assistant"
      calls <- m[["tool_calls", exact = TRUE]]
      blocks <- messages_own_blocks(m) %||% c(text_block(content), lapply(calls %||% list(), function(cl) {
        list(type = "tool_use", id = cl$id, name = cl$name, input = messages_tool_input(cl$arguments))
      }))
    } else {
      role <- "user"
      blocks <- text_block(if (m$role %in% c("system", "developer")) {
        paste0("[System note] ", content)
      } else content)
    }
    if (!length(blocks)) next
    n <- length(turns)
    if (n && identical(turns[[n]]$role, role)) {
      turns[[n]]$content <- c(turns[[n]]$content, blocks)
    } else {
      turns[[n + 1L]] <- list(role = role, content = blocks)
    }
  }
  list(system = sys, messages = turns)
}

#' The body of a Messages request. No `temperature`: API version 2026-10-21
#' refuses it on every model. A schema goes in `output_config.format` and an
#' effort in `output_config.effort` (effort_body()).
#' @noRd
messages_request_body <- function(client, messages, model, max_output, schema, tools) {
  conv <- messages_convert(messages)
  mark <- messages_cache_mark(client)
  if (identical(mark$ttl, "1h")) messages_warn_1h_price(model)
  body <- list(model = model, max_tokens = max_output)
  if (!is.null(tools)) {
    body$tools <- lapply(tools, function(t) {
      schema_in <- t$parameters %||% list(type = "object",
                                          properties = stats::setNames(list(), character(0)))
      out <- list(name = t$name, input_schema = schema_in)
      if (!is.null(t$description) && nzchar(as_chr1(t$description, ""))) {
        out$description <- t$description
      }
      out
    })
  }
  if (length(conv$system)) {
    body$system <- list(list(type = "text", text = paste(conv$system, collapse = "\n\n")))
  }
  body$messages <- conv$messages
  if (!is.null(mark)) {
    # The end of the stable prefix: tools render before the system prompt,
    # so a mark on the system prompt covers both.
    if (length(body$system)) {
      body$system[[1]]$cache_control <- mark
    } else if (length(body$tools)) {
      body$tools[[length(body$tools)]]$cache_control <- mark
    }
    # The end of the conversation, so the next request reads all of it.
    n <- length(body$messages)
    if (n && !identical(client[["cache_marks", exact = TRUE]], "prefix")) {
      # A thinking block takes no mark.
      k <- which(!vapply(body$messages[[n]]$content, is_thinking_block, logical(1)))
      if (length(k)) body$messages[[n]]$content[[max(k)]]$cache_control <- mark
    }
  }
  if (!is.null(schema)) {
    body$output_config <- list(format = list(type = "json_schema", schema = schema))
  }
  body
}

#' A Messages request body as JSON text. httr's own encoder turns a JSON
#' null inside a tool's input into an empty object, so the body is written
#' here with nulls kept, and with every number exact (wire_json()), so a tool
#' call's arguments go back as the model sent them.
#' @noRd
messages_json <- function(body) {
  wire_json(body)
}

#' The text of a Messages reply: its text blocks, joined.
#' @noRd
messages_reply_text <- function(parsed) {
  cont <- if (is.list(parsed)) parsed[["content", exact = TRUE]] else NULL
  if (!is.list(cont)) return("")
  parts <- vapply(cont, function(b) {
    if (!is.list(b) || !identical(as_chr1(b[["type", exact = TRUE]], ""), "text")) return("")
    as_chr1(b[["text", exact = TRUE]], "")
  }, character(1))
  trimws(repair_utf8(paste(parts[nzchar(parts)], collapse = "")))
}

#' The tool calls of a Messages reply, as stored; NULL for none.
#' @noRd
messages_reply_calls <- function(parsed) {
  cont <- if (is.list(parsed)) parsed[["content", exact = TRUE]] else NULL
  if (!is.list(cont)) return(NULL)
  calls <- list()
  for (b in cont) {
    if (!is.list(b) || !identical(as_chr1(b[["type", exact = TRUE]], ""), "tool_use")) next
    input <- b[["input", exact = TRUE]]
    args <- if (is.list(input)) tool_args_json(input) else "{}"
    calls[[length(calls) + 1L]] <- list(id = b[["id", exact = TRUE]],
                                        name = b[["name", exact = TRUE]], arguments = args)
  }
  tool_call_records(calls)
}

#' A Messages reply's stop reason in the words the rest of harnessr uses.
#' @noRd
messages_finish <- function(parsed) {
  sr <- as_chr1(if (is.list(parsed)) parsed[["stop_reason", exact = TRUE]], NA_character_)
  if (is.na(sr)) return(NA_character_)
  switch(sr, end_turn = "stop", stop_sequence = "stop", tool_use = "tool_calls", sr)
}
