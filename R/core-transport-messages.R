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
#' @noRd
messages_key_value <- function(key = NULL) {
  k <- key %||% getOption("harnessr.api_key", "") %||% ""
  k <- trimws(as_chr1(k))
  if (!nzchar(k)) k <- trimws(as_chr1(Sys.getenv("ANTHROPIC_API_KEY")))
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

#' A cache mark, or NULL when the client caches nothing.
#' @noRd
messages_cache_mark <- function(client) {
  ttl <- as_chr1(client$prompt_cache, "5m")
  if (identical(ttl, "none")) return(NULL)
  if (identical(ttl, "1h")) list(type = "ephemeral", ttl = "1h") else list(type = "ephemeral")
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

#' Messages as the Messages API takes them: the leading system and developer
#' messages joined into the system prompt; every other message as a list of
#' content blocks, a tool message as a `tool_result` block in a user turn,
#' an assistant's tool calls as `tool_use` blocks after its text, a system
#' message later in the conversation as a user text block; then turns of the
#' same role merged, since the API wants user and assistant to alternate.
#' Empty text blocks are left out, since the API refuses them.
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
      blocks <- c(text_block(content), lapply(calls %||% list(), function(cl) {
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
    if (n) {
      k <- length(body$messages[[n]]$content)
      body$messages[[n]]$content[[k]]$cache_control <- mark
    }
  }
  if (!is.null(schema)) {
    body$output_config <- list(format = list(type = "json_schema", schema = schema))
  }
  body
}

#' A Messages request body as JSON text. httr's own encoder turns a JSON
#' null inside a tool's input into an empty object, so the body is written
#' here with nulls kept.
#' @noRd
messages_json <- function(body) {
  as.character(jsonlite::toJSON(body, auto_unbox = TRUE, null = "null", na = "null",
                                digits = NA))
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
    args <- if (is.list(input) && length(input)) {
      as.character(jsonlite::toJSON(input, auto_unbox = TRUE, null = "null", digits = NA))
    } else "{}"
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
