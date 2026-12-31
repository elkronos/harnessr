# core-transport-http.R: the request sent over HTTP and the reply read back.

#' Normalise a user-supplied header set.
#'
#' Accepts a named character vector, or a named list of length-1 values, and
#' returns a named character vector. `NA` survives and means "do not send this
#' header at all". That is how the automatic `Authorization` is suppressed for
#' a gateway that would reject it.
#'
#' This rejects rather than repairs, in three places. A name that is not a legal
#' HTTP field name is a typo, not a header. A value carrying a control character
#' is refused because CR/LF inside a header value is request splitting: the value
#' ends the header and starts another one the caller never wrote, and these
#' values come from environment variables and config files, which is exactly
#' where a stray line ending comes from. And duplicate names are collapsed
#' case-insensitively, because HTTP field names are case-insensitive but curl is
#' not: given both `Authorization` and `authorization` it sends two headers,
#' and which one the gateway honours is its business rather than ours.
#' @noRd
normalise_headers <- function(headers, arg = "headers") {
  if (is.null(headers) || length(headers) == 0L) {
    return(stats::setNames(character(0), character(0)))
  }
  if (is.list(headers)) {
    bad <- which(vapply(headers, function(v) length(v) != 1L || !is.atomic(v), logical(1)))
    if (length(bad)) {
      gr_abort(sprintf("`%s[[%d]]` must be a single value.", arg, bad[1]),
               class = "gr_header_error")
    }
    nms <- names(headers)
    headers <- vapply(headers, function(v) if (is.na(v)) NA_character_ else as.character(v),
                      character(1), USE.NAMES = FALSE)
    names(headers) <- nms
  }
  if (!is.atomic(headers)) {
    gr_abort(sprintf("`%s` must be a named character vector, e.g. c(\"api-key\" = key).", arg),
             class = "gr_header_error")
  }
  nms <- names(headers)
  if (is.null(nms) || any(is.na(nms)) || !all(nzchar(nms))) {
    gr_abort(sprintf("Every element of `%s` must be named, e.g. c(\"api-key\" = key).", arg),
             class = "gr_header_error")
  }
  # Coerced rather than required, because `c(Authorization = NA)` is a LOGICAL
  # vector, and that is the exact spelling of "suppress the bearer and send
  # nothing else", so demanding character here rejected the documented use.
  headers <- stats::setNames(as.character(headers), nms)
  ok <- grepl("^[0-9A-Za-z!#$%&'*+.^_|~`-]+$", nms)
  if (!all(ok)) {
    gr_abort(sprintf("Not a legal HTTP header name in `%s`: %s.",
                     arg, paste(sQuote(nms[!ok]), collapse = ", ")),
             class = "gr_header_error")
  }
  headers <- trimws(headers)
  # An empty value is not a header: curl drops it, so the request goes out
  # missing the credential and comes back 401. It is what
  # `c("api-key" = Sys.getenv("GATEWAY_KEY"))` produces when that variable is
  # not set, which is the single likeliest way to get here by accident.
  empty <- !is.na(headers) & !nzchar(headers)
  if (any(empty)) {
    gr_abort(sprintf(paste0("Header(s) in `%s` have an empty value: %s. ",
                            "If the value came from Sys.getenv(), that variable ",
                            "is not set. Use NA to suppress a header on purpose."),
                     arg, paste(sQuote(nms[empty]), collapse = ", ")),
             class = "gr_header_error")
  }
  bad <- !is.na(headers) & grepl("[[:cntrl:]]", headers)
  if (any(bad)) {
    # The NAME, never the value: these carry credentials, and an error message
    # is the one place a credential is guaranteed to be printed.
    gr_abort(sprintf(paste0("Header value(s) in `%s` contain a control character: %s. ",
                            "A newline in a token is usually a stray line ending from the ",
                            "file or environment variable it was read from."),
                     arg, paste(sQuote(nms[bad]), collapse = ", ")),
             class = "gr_header_error")
  }
  keep <- !duplicated(tolower(nms), fromLast = TRUE)
  stats::setNames(headers[keep], nms[keep])
}

#' The headers one request is sent with.
#'
#' Returns `NULL` when the client has neither a resolvable key nor any headers of
#' its own; the caller then stops the run with a `gr_auth_error` without spending
#' a request.
#'
#' Supplying `headers` therefore makes the key optional, and it has to: a gateway
#' that authenticates with `api-key` or a subscription key needs no bearer, and
#' nothing here can tell which of a stranger's headers is the credential. The
#' price is that a client given only non-auth headers and no key learns it is
#' unauthenticated from the server's 401 rather than from us. The 401 body is
#' carried back in the error, so that is a slower answer, not a silent one.
#' @noRd
request_headers <- function(client) {
  if (identical(client$api, "messages")) return(messages_headers(client))
  user <- normalise_headers(client$headers)
  # A key that cannot be sent is raised, not treated as no key: that would
  # report "No API key found" to someone whose key is set.
  key <- api_key_value(client$api_key)
  if (!nzchar(key)) key <- NULL
  if (is.null(key) && length(user) == 0L) return(NULL)
  h <- if (is.null(key)) stats::setNames(character(0), character(0))
       else c(Authorization = paste("Bearer", key))
  if (length(user)) h <- c(h[!(tolower(names(h)) %in% tolower(names(user)))], user)
  h[!is.na(h)]
}

#' With keep_source = TRUE a message's `source` tag (where its text came
#' from, such as "task" or "tool:bash") is kept; a request never sends it.
#' @noRd
normalise_messages <- function(messages, keep_source = FALSE) {
  if (is.character(messages)) {
    # Each piece is converted before the join. Converting the joined text
    # read valid UTF-8 pieces again as CP1252 when one piece was not valid.
    txt <- paste(sendable_utf8(messages), collapse = "\n")
    # has_visible(), not nzchar(trimws()): trimws() stops on bytes that are
    # not valid UTF-8, so a prompt read from a CP1252 file ended the call with
    # a base error while the same text given as a message list was sent.
    if (!has_visible(txt)) gr_abort("`messages` is empty; there is nothing to send.")
    messages <- list(list(role = "user", content = txt))
  }
  # A single unwrapped message. Without this, each *element* became its own
  # message and the first one carried the literal content "user".
  if (is.list(messages) && !is.null(names(messages)) && "content" %in% names(messages)) {
    messages <- list(messages)
  }
  if (!is.list(messages) || !length(messages)) gr_abort("`messages` must be a non-empty list.")
  lapply(messages, function(m) {
    if (is.character(m)) m <- list(role = "user", content = m)
    refuse_repeats(m, "in a message")
    role <- as_chr1(m$role, "user")
    if (!role %in% c("system", "user", "assistant", "developer", "tool")) {
      gr_abort(sprintf("Unsupported message role '%s'.", role))
    }
    # Labelled here, before anything counts, keys, records or sends it. Under a
    # non-UTF-8 locale (LC_ALL=C in cron, Docker, env -i) a question typed in a
    # script or read with readLines() is UTF-8 bytes marked "unknown", and
    # jsonlite, serialising the request body, read those bytes as the native
    # encoding and sent "Quelle <c3><a9>tait" to the model. The trace, which
    # labels what it records, showed the question intact. This cannot
    # help text that paste() joined to labelled document text before it got
    # here: paste() escapes the unlabelled part itself, so that has to be
    # labelled where the user's text comes in.
    out <- list(role = role, content = sendable_utf8(message_content_text(m$content)))
    # The tool fields, only on a message that has them (core-transport-tools.R).
    out <- c(out, message_tool_fields(m, role))
    if (keep_source && is.character(m$source) && length(m$source) == 1L && !is.na(m$source)) {
      out$source <- m$source
    }
    out
  })
}

#' Message text as valid UTF-8, labelled.
#'
#' Text that is valid UTF-8 is labelled and otherwise left byte for byte as
#' it came, so a cache or replay key made from it does not move. Text with
#' bytes that are not valid UTF-8 (read from a Latin-1 or CP1252 file with no
#' encoding given) is converted with to_utf8(), as document text is. It used
#' to go on as it was: the counter, the keys and the request body each read
#' the bytes their own way.
#' @noRd
sendable_utf8 <- function(x) {
  x <- mark_utf8(x)
  bad <- which(!is.na(x) & !validUTF8(x))
  if (length(bad)) x[bad] <- vapply(x[bad], convert_bad_lines, character(1), USE.NAMES = FALSE)
  x
}

#' Every string of a value that goes out as JSON, and every name in it, with
#' text that has no declared encoding labelled UTF-8 when its bytes are, and
#' converted as a message's text is (sendable_utf8()) when they are not.
#'
#' jsonlite writes text with no label as the session's own encoding. In a C
#' locale a schema or a tool parameter described in a script or read from a
#' file then went out with an accented letter spelled "<c3><a9>". In a UTF-8
#' session valid text is unchanged.
#' @noRd
label_utf8_deep <- function(x) {
  if (is.character(x)) {
    x <- fp_mark_utf8(x)
    bad <- which(!is.na(x) & Encoding(x) == "unknown" & !validUTF8(x))
    if (length(bad)) x[bad] <- sendable_utf8(x[bad])
  }
  if (is.list(x)) for (i in seq_along(x)) {
    v <- .subset2(x, i)
    if (is.character(v) || is.list(v) || !is.null(names(v))) x[[i]] <- label_utf8_deep(v)
  }
  if (is.character(names(x))) names(x) <- fp_mark_utf8(names(x))
  x
}

#' Convert only the lines of one string that are not valid UTF-8.
#'
#' A string can hold valid UTF-8 lines next to a line read from a Latin-1
#' file. Converting it whole read the valid lines as CP1252 too and encoded
#' them twice. The split is on the newline byte, which is never part of a
#' longer UTF-8 sequence. A carriage return that ends a converted line is
#' kept as it came.
#' @noRd
convert_bad_lines <- function(x) {
  bytes <- charToRaw(x)
  if (!length(bytes)) return("")
  line <- cumsum(c(0L, as.integer(bytes[-length(bytes)] == as.raw(10L))))
  lines <- vapply(split(bytes, line), function(b) {
    b <- b[b != as.raw(0L)]
    lf <- length(b) && b[length(b)] == as.raw(10L)
    if (lf) b <- b[-length(b)]
    cr <- length(b) && b[length(b)] == as.raw(13L)
    if (cr) b <- b[-length(b)]
    s <- mark_utf8(rawToChar(b))
    if (!validUTF8(s)) s <- to_utf8(s)
    paste0(s, if (cr) "\r", if (lf) "\n")
  }, character(1), USE.NAMES = FALSE)
  mark_utf8(paste(lines, collapse = ""))
}

#' The text a message's content sends: a string as it is, a list of content
#' parts as the text of each part joined by newlines.
#'
#' as_chr1() on a list of parts gave its R source, 'list(type = "text", text =
#' "hello")', and that string went to the provider and to the script checks.
#' A request carries text only, so a part with no text, such as an image, is
#' an error here rather than a part dropped without a word.
#' @noRd
message_content_text <- function(content) {
  if (!is.list(content)) return(as_chr1(content))
  # One part given on its own, not wrapped in a list.
  if (!is.null(names(content)) && any(c("type", "text") %in% names(content))) {
    content <- list(content)
  }
  parts <- vapply(content, function(p) {
    if (!is.list(p)) return(sendable_utf8(as_chr1(p)))
    text <- p[["text", exact = TRUE]]
    if (is.null(text)) {
      gr_abort(sprintf(paste0("A message has a content part of type '%s' with no text. ",
                              "Requests carry text only, so it cannot be sent."),
                       as_chr1(p[["type", exact = TRUE]], "unknown")),
               class = "hr_bad_content")
    }
    # Converted part by part, before the join (see sendable_utf8()).
    sendable_utf8(as_chr1(text))
  }, character(1))
  paste(parts[nzchar(parts)], collapse = "\n")
}

#' Merge extra fields into a request body.
#'
#' As utils::modifyList(): an object is merged field by field, a NULL removes
#' the field and any other value replaces the one there. But modifyList()
#' finds no names to walk in an array and kept the old one, so a caller's
#' `tools` vanished with no word when the request had tools of its own. The
#' entries of an array are added after those there, whether the array is
#' written as list() or as c().
#' @noRd
merge_body <- function(body, extra) {
  for (nm in names(extra)[nzchar(names(extra))]) {
    old <- body[[nm, exact = TRUE]]
    new <- extra[[nm, exact = TRUE]]
    if (json_array(old) && (json_array(new) || is.list(new))) old <- json_entries(old)
    if (json_array(new) && is.list(old)) new <- json_entries(new)
    if (is.list(old) && is.list(new) && length(old)) {
      # An empty list adds nothing to either.
      if (!length(new)) next
      if (is.null(names(old)) && is.null(names(new))) new <- c(old, new)
      else if (!is.null(names(old)) && !is.null(names(new))) new <- merge_body(old, new)
    }
    body[[nm]] <- new
  }
  body
}

#' Whether `v` is sent as a JSON array without being a plain list: a vector of
#' any length but one, which goes as a bare value unless it is in I(), and a
#' matrix or a data frame, each an array of its rows.
#' @noRd
json_array <- function(v) {
  if (json_table(v)) return(TRUE)
  is.atomic(v) && !is.null(v) && (length(v) != 1L || inherits(v, "AsIs"))
}

#' Whether `v` is sent as an array of its rows. A factor or a vector of dates
#' with dimensions is not: jsonlite writes it by its class, as one flat array.
#' @noRd
json_table <- function(v) {
  is.data.frame(v) || (length(dim(v)) > 1L && !inherits(v, c("factor", "Date", "POSIXt")))
}

#' The values of a vector as a list without names. as.list() drops the class of
#' digits sent as a number, so each value gets it back.
#' @noRd
json_values <- function(v) {
  out <- as.list(unname(v))
  if (inherits(v, "hr_json_integer")) lapply(out, structure, class = "hr_json_integer") else out
}

#' The entries of such an array as a list: the values of a vector, or the rows
#' of a matrix or a data frame. A row is not taken apart: it stays a table of
#' one row, marked as jsonlite::unbox() marks one, so that jsonlite writes it as
#' it writes that row of the whole, whatever the columns hold.
#' @noRd
json_entries <- function(v) {
  if (!json_table(v)) {
    dim(v) <- NULL
    return(json_values(v))
  }
  # Without the class of a contingency table, or I().
  if (!is.data.frame(v)) oldClass(v) <- if (inherits(v, "hr_json_integer")) "hr_json_integer"
  lapply(seq_len(nrow(v)), function(i) {
    row <- json_row(v, i)
    oldClass(row) <- c("scalar", oldClass(row))
    row
  })
}

#' Row `i` of a data frame, a matrix or an array, or of a column, in the shape
#' it had. Not `[` on the data frame, which takes one cell of a column that is
#' an array of more than two dimensions. `[` drops the class of digits sent as a
#' number, so it is put back.
#' @noRd
json_row <- function(v, i) {
  if (!is.data.frame(v)) {
    row <- if (length(dim(v)) < 2L) v[i] else {
      do.call(`[`, c(list(v, i), rep(list(quote(expr = )), length(dim(v)) - 1L), list(drop = FALSE)))
    }
    if (inherits(v, "hr_json_integer")) oldClass(row) <- oldClass(v)
    return(row)
  }
  # jsonlite sends row names that are not just numbers, as a field of each row.
  rows <- attr(v, "row.names")
  v <- as.list(v)
  if (is.character(rows) && !all(grepl("^[0-9]+$", rows))) v[["_row"]] <- rows
  structure(lapply(v, json_row, i), class = "data.frame", row.names = 1L)
}

#' Extra body fields, or a JSON schema, with every 64-bit integer as a number
#' that is sent digit for digit: ordinary numbers, or, where one has more than
#' 15 digits, which a double may round and jsonlite may write with an exponent,
#' digits of parse_json_exact()'s own class. The vector keeps its shape, so
#' jsonlite still sees a column, a missing cell or a matrix. Not the text
#' plain_values() gives, which the provider would get as a string. Done before
#' any field is taken apart: with 'bit64' not loaded, as.list() and `[` leave
#' the raw bits.
#'
#' `digits = FALSE` leaves a vector with a long one in its own class. It is for
#' a schema that code outside the package gets, a client's handler say: jsonlite
#' writes that class as numbers and stops at the package's own.
#' @noRd
body_values <- function(v, digits = TRUE, depth = 0L) {
  if (inherits(v, "integer64")) {
    out <- plain_int64(v)
    if (is.character(out) && !digits) return(v)
    oldClass(out) <- c(if (inherits(v, "AsIs")) "AsIs", if (is.character(out)) "hr_json_integer")
    return(out)
  }
  if (!is.list(v) || depth > 16L || (is.object(v) && !inherits(v, c("data.frame", "AsIs")))) return(v)
  for (i in which(vapply(unclass(v), function(e) is.list(e) || inherits(e, "integer64"), NA))) {
    v[[i]] <- body_values(v[[i]], digits, depth + 1L)
  }
  v
}

#' @noRd
build_request_body <- function(client, messages, model, max_output, temperature,
                               schema, schema_name, info, extra, effort = NULL, tools = NULL) {
  temperature <- temperature %||% hr_options("temperature")
  # A model whose profile says it takes no temperature is sent none: for the
  # OpenAI reasoning models sending one is a hard 400. The profile's
  # `supports_temperature` decides alone (model_takes_temperature()); being a
  # reasoning model does not, so a reasoning model registered as taking one
  # can be run at a set temperature.
  if (!model_takes_temperature(info)) temperature <- NULL
  # Array keywords of a caller's JSON Schema as arrays, whatever their length.
  schema <- schema_arrays(schema)
  if (!is.null(tools)) tools <- lapply(tools, function(t) {
    t["parameters"] <- list(schema_arrays(t[["parameters", exact = TRUE]]))
    t
  })

  if (identical(client$api, "messages")) {
    body <- messages_request_body(client, messages, model, max_output, schema, tools)
  } else if (identical(client$api, "responses")) {
    sys <- vapply(Filter(function(m) m$role %in% c("system", "developer"), messages),
                  function(m) m$content, character(1))
    rest <- Filter(function(m) !m$role %in% c("system", "developer"), messages)
    body <- list(
      model = model,
      input = responses_input(rest),
      max_output_tokens = max_output
    )
    if (!is.null(tools)) body$tools <- lapply(tools, function(t) {
      list(type = "function", name = t$name, description = t$description,
           parameters = t$parameters)
    })
    if (length(sys)) body$instructions <- paste(sys, collapse = "\n\n")
    if (!is.null(temperature)) body$temperature <- temperature
    if (!is.null(schema)) {
      body$text <- list(format = list(type = "json_schema", name = schema_name,
                                      strict = TRUE, schema = schema))
    }
  } else {
    body <- list(model = model, messages = lapply(messages, chat_message))
    if (!is.null(tools)) body$tools <- lapply(tools, function(t) {
      list(type = "function", `function` = list(name = t$name, description = t$description,
                                              parameters = t$parameters))
    })
    # Reasoning models reject `max_tokens` on Chat Completions with a 400 and
    # take `max_completion_tokens` instead. It is the same kind of rule as the
    # temperature one above. Other models keep `max_tokens`, which every
    # OpenAI-compatible server understands. A limit field the caller names in
    # `extra_body` replaces this one rather than joining it, so a gateway that
    # wants the other spelling is not sent both.
    limit_field <- if (isTRUE(info$reasoning)) "max_completion_tokens" else "max_tokens"
    named <- c(names(client$extra_body %||% list()), names(extra %||% list()))
    if (!any(c("max_tokens", "max_completion_tokens") %in% named)) {
      body[[limit_field]] <- max_output
    }
    if (!is.null(temperature)) body$temperature <- temperature
    if (!is.null(schema)) {
      body$response_format <- list(type = "json_schema",
                                   json_schema = list(name = schema_name, strict = TRUE,
                                                      schema = schema))
    }
  }
  # The effort between the two: over the client's default, under a field the
  # call names itself (see effort_body()). NULL leaves the body as it was.
  body <- effort_body(merge_body(body, client$extra_body), effort, client$api)
  body <- merge_body(body, extra)
  # Token limits, cache identity and admission all use the selected model.
  # Check the final value after both sets of extra fields have been merged.
  if (!identical(body[["model", exact = TRUE]], model)) {
    gr_abort(paste("Extra request fields cannot replace or remove the model.",
                   "Set the model on the client or pass it to the call."),
             class = "gr_bad_setting")
  }
  # Admission reads the final cap. With two spellings it could use a different
  # one from the server. With none it would fall back to the original request.
  allowed <- switch(client$api, responses = "max_output_tokens", messages = "max_tokens",
                    chat = c("max_tokens", "max_completion_tokens"))
  cap_names <- c("max_tokens", "max_completion_tokens", "max_output_tokens")
  fields <- names(body)[names(body) %in% cap_names]
  if (length(fields) != 1L || !fields %in% allowed) {
    gr_abort("The request needs exactly one output token limit supported by its API.",
             class = "gr_bad_setting")
  }
  limit <- body[[fields]]
  # Arrays and classed values can encode as something other than a JSON number.
  # jsonlite::unbox() explicitly marks a scalar.
  if (inherits(limit, "scalar")) limit <- unclass(limit)
  if (!is.vector(limit, mode = "numeric") || length(limit) != 1L || !is.finite(limit) ||
      limit < 1 || limit > .Machine$integer.max || limit != floor(limit)) {
    gr_abort("The request's output token limit must be a positive whole number in integer range.",
             class = "gr_bad_setting")
  }
  body[[fields]] <- limit
  label_utf8_deep(body)
}

#' A JSON Schema with its array keywords as JSON arrays.
#'
#' Request bodies are written with `auto_unbox = TRUE`, which turns a vector
#' of length one into a bare value. `required = "path"` and `enum = "yes"`,
#' the natural R spellings, then went out as `"required":"path"` and
#' `"enum":"yes"`, which JSON Schema does not allow, and the provider refused
#' every such request with a 400, while the same schema with two names
#' worked. Here an atomic `required` or `enum` of any length becomes a list,
#' as does each value of `dependentRequired`, and so does a `type` naming
#' more than one type; a single `type` stays a string. A schema already
#' written with lists is returned as it was.
#'
#' Only schemas are walked. The children of `properties`, `patternProperties`,
#' `$defs`, `definitions` and `dependentSchemas` are schemas under names of
#' the caller's choosing, so a property called "required" or "enum" is not
#' taken for the keyword. `enum`, `const`, `default` and `examples` hold data
#' and are not walked.
#'
#' An empty R list is written as `[]`. Where the keyword wants an object, a
#' map of names to schemas or a schema, an empty one is named, so that
#' `properties = list()` goes out as `{}`.
#' @noRd
schema_arrays <- function(schema) {
  if (!is.list(schema) || !length(schema)) return(schema)
  nms <- names(schema)
  # An unnamed list is a list of schemas (anyOf, oneOf, allOf, prefixItems).
  if (is.null(nms)) return(lapply(schema, schema_arrays))
  maps <- c("properties", "patternProperties", "$defs", "definitions", "dependentSchemas")
  one <- c("items", "additionalItems", "additionalProperties", "unevaluatedItems", "unevaluatedProperties",
           "contains", "propertyNames", "contentSchema", "not", "if", "then", "else")
  several <- c("anyOf", "oneOf", "allOf", "prefixItems")
  data <- c("enum", "const", "default", "examples")
  object <- function(x) if (is.list(x) && !length(x)) structure(list(), names = character(0)) else x
  for (i in seq_along(schema)) {
    key <- nms[i]
    v <- schema[[i]]
    if (is.null(v)) next
    if (key %in% c("required", "enum")) {
      if (is.atomic(v)) schema[[i]] <- json_values(v)
    } else if (identical(key, "type")) {
      if (is.atomic(v) && length(v) > 1L) schema[[i]] <- as.list(unname(v))
    } else if (identical(key, "dependentRequired")) {
      # A map from a property name to the names it requires: each an array.
      if (is.list(v)) {
        schema[[i]] <- object(lapply(v, function(x) if (is.atomic(x)) as.list(unname(x)) else x))
      }
    } else if (key %in% maps) {
      if (is.list(v)) schema[[i]] <- object(lapply(v, function(x) object(schema_arrays(x))))
    } else if (key %in% several) {
      if (is.list(v)) schema[[i]] <- lapply(v, function(x) object(schema_arrays(x)))
    } else if (key %in% one) {
      if (is.list(v)) schema[[i]] <- object(schema_arrays(v))
    } else if (!key %in% data && is.list(v)) {
      schema[[i]] <- schema_arrays(v)
    }
  }
  schema
}

# Status codes worth retrying. 400 is NOT here: a malformed request will be
# malformed on every attempt, and retrying it four times was pure waste.
# 529 is what Anthropic's API sends when it is overloaded.
.retryable_status <- c(408L, 409L, 425L, 429L, 500L, 502L, 503L, 504L, 529L)

#' Whether to retry a failed reply: what the server's `x-should-retry` header
#' says, which the providers' own clients follow, else by its status.
#' @noRd
retryable_response <- function(resp, status) {
  said <- tolower(trimws(as_chr1(httr::headers(resp)[["x-should-retry"]], "")))
  if (identical(said, "true")) return(TRUE)
  if (identical(said, "false")) return(FALSE)
  status %in% .retryable_status
}

#' The timeout of one request: the client's, or longer when the request asks
#' for many output tokens. A reply that is not streamed arrives all at once,
#' so a long one sends nothing until it is done: at 32,768 tokens that can
#' take several minutes, and a 120-second timeout cut it off with nothing
#' received and retried it to the same end. The floor allows 60 seconds plus
#' one second per 30 tokens asked for, slower than models write, up to an
#' hour.
#' @noRd
request_timeout <- function(timeout, body) {
  asked <- suppressWarnings(as.numeric(body$max_tokens %||% body$max_completion_tokens %||%
                                         body$max_output_tokens %||% NA)[1])
  if (is.na(asked) || asked <= 0) return(timeout)
  max(timeout, min(3600, 60 + asked / 30))
}

#' A request's timeout held to the time the run has left, which the client's
#' `.time_left` field gives (model_call() and hr_embed() set it): one request
#' could wait an hour past the run's own time limit. Never under a second, so
#' a request let through at the very end is still sent as one.
#' @noRd
timeout_within_run <- function(timeout, client) {
  left <- client[[".time_left", exact = TRUE]]
  left <- if (is.function(left)) left()
  if (is.null(left)) timeout else max(1, min(timeout, left))
}

#'
#' `admit`, which client_send.gr_client() hands over as the client's
#' `.admit_retry` field, is asked before every attempt after the first, and
#' before the pause that leads to it: `admit(owed, wait)`, with `owed` the
#' attempts so far that may have been billed and `wait` the pause about to be
#' taken in seconds. It returns NULL when the retry may go, or the governor's
#' refusal. A refused retry is not made: the call ends with the failure of
#' the last attempt, the usage of the attempts made, and the refusal in
#' `retry_refusal` for the caller to record. The request was admitted once,
#' for one prompt and its reply; without this each timed-out attempt was
#' charged one more prompt that no limit had been asked about, and the pauses
#' ran past the run's time limit.
#' @noRd
http_call <- function(client, url, body, admit = client[[".admit_retry", exact = TRUE]]) {
  headers <- request_headers(client)
  if (is.null(headers)) no_credentials_error(client)
  # `.headers =`, not `...`: add_headers() has its own `.headers` argument, so a
  # header literally named `.headers` (a legal HTTP field name) would be
  # swallowed as that argument by do.call() instead of being sent. Placed after
  # content_type_json() so a caller who names Content-Type wins.
  hdr <- httr::add_headers(.headers = headers)
  timeout <- request_timeout(client$timeout, body)
  attempt <- 0L
  # How many attempts ended in a transport error after the request may have
  # reached the provider (see transport_error_unsent()). A count, not a flag:
  # each such attempt is a request the provider may bill.
  maybe_billed <- 0L
  # Each attempt that did not end the request: what came back, how long the
  # pause after it was, and whether it may have been billed.
  failures <- list()
  note <- function(status, wait, billed) {
    failures[[length(failures) + 1L]] <<- list(status = as.integer(status), wait_s = round(wait, 3),
                                               maybe_billed = billed)
  }
  # Where this request is, for a caller that must say what an interrupt cut
  # off (record_interrupted()): `open` while a reply may be on its way, and
  # `owed` the earlier attempts that may have been billed.
  flight <- client[[".flight", exact = TRUE]]
  track <- function(open) {
    if (is.environment(flight)) {
      flight$open <- open
      flight$owed <- maybe_billed
    }
  }
  # Every attempt is a request the provider may bill, so the result says how
  # many there were.
  # A failed request left with gr_result()'s default usage read nothing from
  # the provider, so its zero is decided here and is "counted", not
  # "reported". Usage marked unknown (NA) is left for hr_call() to settle.
  # A failure after an attempt that may have been billed is not a zero: a
  # timeout on a long reply is cut off on this side while the provider
  # finishes and bills it. Its usage is marked unknown, so hr_call() charges
  # the prompt (settle_usage()), as the handler path does when a backend
  # raises. That keeps a spending limit from being passed with the trace
  # showing no spend.
  # The unknown usage stands for one prompt. Every result also says how many
  # attempts may have been billed (`maybe_billed_attempts`) and how many of
  # them its usage does not already stand for (`prompts_owed`): three
  # timeouts are three possibly billed requests, of which the unknown usage
  # covers one and two are owed; a timeout and then a good reply owes one,
  # since the reply's reported usage is of the last request alone. The caller
  # that knows the prompt's size (client_send.gr_client()) adds one prompt
  # for each one owed. `outputs_owed` counts the replies that may have been
  # written and billed and were never read, each charged at the output cap:
  # every such attempt, and a 200 whose body could not be read.
  done <- function(r, unread = 0L) {
    r$attempts <- attempt
    if (length(failures)) r$attempt_log <- failures
    r$maybe_billed_attempts <- maybe_billed
    r$prompts_owed <- maybe_billed
    r$outputs_owed <- maybe_billed + unread
    u <- r$usage
    if (!isTRUE(r$ok) && maybe_billed > 0L && is.null(u$provenance) &&
        identical(as_int1(u$input, NA_integer_), 0L) &&
        identical(as_int1(u$output, NA_integer_), 0L)) {
      r$usage <- list(input = NA_integer_, output = NA_integer_)
      r$prompts_owed <- maybe_billed - 1L
      return(r)
    }
    if (!isTRUE(r$ok) && is.null(u$provenance) &&
        identical(as_int1(u$input, NA_integer_), 0L) &&
        identical(as_int1(u$output, NA_integer_), 0L)) {
      r$usage <- usage_record(0L, 0L, "counted")
    }
    r
  }
  # Whether the next attempt may go: NULL, or the refusal. Asked with the
  # pause before it is taken, and again after a pause, since the time limit
  # can pass while it lasts.
  may_retry <- function(wait) {
    if (!is.function(admit)) return(NULL)
    admit(maybe_billed, wait)
  }
  # The failed result of a call whose retry a limit refused.
  not_retried <- function(r, refusal) {
    r$error <- paste0(r$error, " (not retried: ", as_chr1(refusal$message, "a run limit"), ")")
    r$retry_refusal <- refusal
    done(r)
  }
  repeat {
    attempt <- attempt + 1L
    wait_for <- timeout_within_run(timeout, client)
    track(TRUE)
    resp <- tryCatch(
      if (identical(client$api, "messages")) {
        client_post(url, httr::content_type_json(), hdr, httr::timeout(wait_for),
                    body = messages_json(body), encode = "raw")
      } else {
        client_post(url,
                    httr::content_type_json(),
                    hdr,
                    httr::timeout(wait_for),
                    body = json_body(body), encode = "json")
      },
      error = function(e) e
    )
    if (inherits(resp, "condition")) {
      billed <- !transport_error_unsent(conditionMessage(resp))
      if (billed) maybe_billed <- maybe_billed + 1L
      track(FALSE)
      failed <- gr_result(FALSE, error = paste0("Transport error: ", conditionMessage(resp)),
                          status = 0L, retryable = TRUE)
      if (attempt > client$max_retries) return(done(failed))
      wait <- backoff_delay(client$retry_pause_base, attempt)
      refusal <- may_retry(wait)
      if (!is.null(refusal)) return(not_retried(failed, refusal))
      note(0L, wait, billed)
      Sys.sleep(wait)
      refusal <- if (wait > 0) may_retry(0)
      if (!is.null(refusal)) return(not_retried(failed, refusal))
      next
    }
    status <- httr::status_code(resp)
    if (status >= 200 && status < 300) {
      # A 200 is a request that was sent and billed, so it is traced whatever
      # its body turns out to hold. An error here used to leave hr_call()
      # before trace_record(), and in a parallel map took the document with it.
      # Usage unknown, not zero, so hr_call() settles it against the prompt.
      parsed <- tryCatch(parse_response(resp, client$api), error = function(e) {
        gr_result(FALSE, status = status,
                  usage = list(input = NA_integer_, output = NA_integer_),
                  error = paste0("Could not read the API response: ",
                                 repair_utf8(conditionMessage(e))))
      })
      lost <- !isTRUE(parsed$ok) && !nzchar(as_chr1(parsed$text, "")) &&
        is.na(as_int1(parsed$usage$output, NA_integer_))
      return(done(parsed, if (lost) 1L else 0L))
    }
    track(FALSE)
    body_text <- repair_utf8(as_chr1(tryCatch(httr::content(resp, as = "text", encoding = "UTF-8"),
                                              error = function(e) "<unreadable body>")))
    detail <- redirect_problem(resp) %||% substr(body_text, 1, 800)
    if (out_of_quota(status, body_text)) {
      # Terminal, whatever the status says: see out_of_quota().
      return(done(gr_result(FALSE, status = status, retryable = FALSE,
                            error = sprintf("HTTP %d (the account is out of quota; not retried): %s",
                                            status, detail))))
    }
    again <- retryable_response(resp, status)
    if (again && attempt <= client$max_retries) {
      wait <- retry_after(resp) %||% backoff_delay(client$retry_pause_base, attempt)
      failed <- gr_result(FALSE, error = sprintf("HTTP %d: %s", status, detail),
                          status = status, retryable = TRUE)
      refusal <- may_retry(wait)
      if (!is.null(refusal)) return(not_retried(failed, refusal))
      note(status, wait, FALSE)
      gr_msg(sprintf("HTTP %d; retrying in %.1fs (attempt %d/%d).",
                     status, wait, attempt, client$max_retries + 1L))
      Sys.sleep(wait)
      refusal <- if (wait > 0) may_retry(0)
      if (!is.null(refusal)) return(not_retried(failed, refusal))
      next
    }
    return(done(gr_result(FALSE, error = sprintf("HTTP %d: %s", status, detail),
                          status = status, retryable = again)))
  }
}

#' A Chat Completions or Responses body as httr is to send it: the list, which
#' httr writes as JSON itself, unless it holds a number of parse_json_exact()'s
#' own class. httr's encoder stops at that class, so such a body is given as
#' JSON text, which httr sends as it stands. It is written with httr's own
#' settings and, as httr does, without the empty fields at the top.
#' @noRd
json_body <- function(body) {
  if (!has_json_integer(body)) return(body)
  as.character(with_json_integers(body[lengths(body) > 0L], jsonlite::toJSON, auto_unbox = TRUE, digits = 22))
}

#' POST a request that carries the client's key.
#'
#' libcurl follows a redirect by itself and drops only `Authorization` when
#' the host changes. An `x-api-key`, a gateway's own key header and, on a 307
#' or 308, the whole body went to whatever host the reply named, and that
#' host's answer was taken for the model's. So libcurl follows none here, and
#' a 307 or 308 is followed by hand only where redirect_followed() allows it.
#' Any other redirect comes back as the response it is, which the callers
#' report as a failure (redirect_problem()).
#' @noRd
client_post <- function(url, ...) {
  for (hop in 0:5) {
    resp <- httr::POST(url, ..., httr::config(followlocation = 0L))
    to <- if (inherits(resp, "response") && httr::status_code(resp) %in% c(307L, 308L)) {
      redirect_target(resp, url)
    }
    if (is.null(to) || !redirect_followed(url, to)) return(resp)
    url <- to
  }
  resp
}

#' The address a redirect names, made absolute against `url`, or NULL when it
#' names none.
#' @noRd
redirect_target <- function(resp, url) {
  to <- trimws(as_chr1(httr::headers(resp)[["location"]], ""))
  if (!nzchar(to)) return(NULL)
  if (grepl("^[a-z][a-z0-9+.-]*:", to, ignore.case = TRUE)) return(to)
  base <- regmatches(url, regexpr("^[^:]+://[^/?#]*", url))
  if (!length(base)) return(NULL)
  if (startsWith(to, "//")) return(paste0(sub("//.*$", "", base), to))
  path <- sub("[?#].*$", "", substr(url, nchar(base) + 1L, nchar(url)))
  if (startsWith(to, "?")) return(paste0(base, path, to))
  if (!startsWith(to, "/")) to <- paste0(sub("[^/]*$", "", path), to)
  paste0(base, if (!startsWith(to, "/")) "/", to)
}

#' The scheme, host and port of an address, or NULL for one that is not plain
#' http or https. An address with a user name, a backslash or a space in its
#' host part is read differently by different parsers, so it has none.
#' @noRd
url_origin <- function(url) {
  m <- regmatches(url, regexec("^(https?)://([^/?#]+)", url, ignore.case = TRUE))[[1]]
  if (length(m) != 3L || grepl("[@\\\\[:space:][:cntrl:]]", m[3])) return(NULL)
  scheme <- tolower(m[2])
  host <- tolower(m[3])
  port <- if (grepl(":[0-9]+$", host)) sub("^.*:", "", host) else if (scheme == "https") "443" else "80"
  list(scheme = scheme, host = sub(":[0-9]*$", "", host), port = port)
}

#' Whether a request with a key may go on from one address to another: the
#' same scheme, host and port, or the same host moved from http to https on
#' their own ports.
#' @noRd
redirect_followed <- function(from, to) {
  # The client's own address may hold a user name; the one it is sent to not.
  a <- url_origin(sub("^([^:]+://)[^/?#@]*@", "\\1", from))
  b <- url_origin(to)
  if (is.null(a) || is.null(b) || !identical(a$host, b$host)) return(FALSE)
  identical(a, b) || (identical(c(a$scheme, a$port), c("http", "80")) &&
                        identical(c(b$scheme, b$port), c("https", "443")))
}

#' What to say of a redirect that was not followed, or NULL when the response
#' is not one. The address is shown without a user name or a query, which can
#' hold a secret.
#' @noRd
redirect_problem <- function(resp) {
  if (!httr::status_code(resp) %in% c(301L, 302L, 303L, 307L, 308L)) return(NULL)
  to <- redirect_target(resp, as_chr1(resp$url, ""))
  if (is.null(to)) return(NULL)
  shown <- sub("^([^:]+://)[^/]*@", "\\1", sub("[?#].*$", "", to))
  paste0("the server redirects the request to ", substr(repair_utf8(shown), 1, 200),
         ", which was not followed: the request carries your key and its text. If the ",
         "address has moved, set `base_url` to the new one.")
}

#' Whether a transport error says the request never reached the provider.
#'
#' TRUE only for the errors that happen before a request is sent: the host
#' name did not resolve, no connection was made, or the TLS handshake failed.
#' Anything else (a timeout while waiting for the reply, a connection dropped
#' part way, an error this does not recognise) may have been received and
#' billed, so it is FALSE and the request is charged its prompt. The test is
#' on the wording libcurl gives, which is all httr passes on; a wording it
#' does not know errs towards charging.
#'
#' Wordings of the send and receive phases are ruled out first, because the
#' system's own error text repeats across phases: "Recv failure: Connection
#' timed out" and "OpenSSL SSL_read: Connection timed out, errno 110" are what
#' Linux gives when a firewall drops an idle connection during a long reply,
#' after the request was sent. For the same reason the timeout wording is tied
#' to the connect phase ("Connection timed out after N milliseconds", which
#' libcurl gives only while connecting), a refused connection is read from
#' "Failed to connect", and a certificate failure from the wordings of the
#' handshake, not from the bare words.
#' @noRd
transport_error_unsent <- function(msg) {
  msg <- as_chr1(msg, "")
  sent <- paste0("recv failure|send failure|ssl_read|ssl_write|bytes received|",
                 "receiving data|sending data|empty reply")
  if (grepl(sent, msg, ignore.case = TRUE)) return(FALSE)
  grepl(paste0("resolve host|resolve proxy|resolving timed out|failed to connect|",
               "couldn'?t connect|could not connect|connection timed out after|",
               "ssl connect error|ssl certificate problem|certificate verify failed|",
               "peer certificate cannot be authenticated"),
        msg, ignore.case = TRUE)
}

#' Whether this is a refusal because the account has no quota left.
#'
#' OpenAI sends it as a 429 with code `insufficient_quota`, the status it uses
#' for a rate limit, and every 429 was retried: with the default policy each
#' call slept through about 22 seconds of backoff before failing, and a
#' 40-chunk read spent some 15 minutes waiting on an account that no retry
#' could fix. Only the provider's own code is trusted here; a 429 without it is
#' a rate limit and is retried as before.
#' @noRd
out_of_quota <- function(status, body_text) {
  if (!identical(as.integer(status), 429L) || !grepl("insufficient_quota", body_text, fixed = TRUE)) {
    return(FALSE)
  }
  parsed <- tryCatch(jsonlite::parse_json(body_text), error = function(e) NULL)
  err <- if (is.list(parsed)) parsed[["error", exact = TRUE]] else NULL
  if (!is.list(err)) return(FALSE)
  any(vapply(c("code", "type"), function(f) identical(as_chr1(err[[f, exact = TRUE]]),
                                                     "insufficient_quota"), logical(1)))
}

#' Exponential backoff with real jitter.
#'
#' The seed used to be a pure function of `attempt`, so every client and every
#' parallel worker retrying attempt N slept for the identical duration. The
#' delay was labelled "jitter" but had none, and a rate-limited fleet re-collided
#' on every round. Mixing in the process id and the clock decorrelates them. The
#' draw still goes through a private RNG, so the caller's `set.seed()` stream is
#' untouched and any simulation running alongside is unaffected.
#' @noRd
backoff_delay <- function(base, attempt) {
  cap <- min(base * 2^(attempt - 1L), 60)
  if (cap <= 0) return(0)
  seed <- as.integer((as.numeric(Sys.getpid()) * 7919 +
                      as.numeric(Sys.time()) * 1000 + attempt * 104729) %% 2147483647)
  with_private_rng(seed, stats::runif(1, cap * 0.5, cap))
}

#' The wait a server asks for in `retry-after`: seconds, or the HTTP date to
#' wait until (RFC 9110). At most a minute; NULL when there is none to read.
#' @noRd
retry_after <- function(resp, now = Sys.time()) {
  said <- as_chr1(httr::headers(resp)[["retry-after"]], NA_character_)
  v <- suppressWarnings(as.numeric(said))
  if (is.na(v) && !is.na(said)) {
    until <- suppressWarnings(httr::parse_http_date(said, failure = NA))
    if (inherits(until, "POSIXct") && !is.na(until)) {
      v <- max(0, as.numeric(difftime(until, now, units = "secs")))
    }
  }
  if (is.finite(v) && v >= 0) min(v, 60) else NULL
}

#' The token counts of a reply's `usage` block, in either API's spelling. A
#' count the block does not give is NA.
#' @noRd
usage_from_reply <- function(ug) {
  fld <- function(x, nm) if (is.list(x)) x[[nm, exact = TRUE]] else NULL
  int1 <- function(v) {
    v <- suppressWarnings(as.integer(v)[1])
    if (is.na(v) || v < 0L) NA_integer_ else v
  }
  usage <- list(
    input  = int1(fld(ug, "input_tokens")  %||% fld(ug, "prompt_tokens")     %||% NA_integer_),
    output = int1(fld(ug, "output_tokens") %||% fld(ug, "completion_tokens") %||% NA_integer_)
  )
  # The breakdowns, where the provider gives them: reasoning tokens are part
  # of the output count and cached tokens part of the input count, on both
  # API shapes. Added only when present, so a reply without them reads as it
  # always did.
  reasoning <- int1(fld(fld(ug, "output_tokens_details"), "reasoning_tokens") %||%
                    fld(fld(ug, "output_tokens_details"), "thinking_tokens") %||%
                    fld(fld(ug, "completion_tokens_details"), "reasoning_tokens") %||%
                    NA_integer_)
  cached_in <- int1(fld(fld(ug, "input_tokens_details"), "cached_tokens") %||%
                    fld(fld(ug, "prompt_tokens_details"), "cached_tokens") %||% NA_integer_)
  if (!is.na(reasoning)) usage$reasoning <- reasoning
  if (!is.na(cached_in)) usage$cached_input <- cached_in
  # Anthropic's Messages API reports the cache apart: `input_tokens` is the
  # uncached remainder, with `cache_read_input_tokens` and
  # `cache_creation_input_tokens` beside it. Counted into the input here, so
  # every provider's input count holds its cached part, as OpenAI's does, and
  # a cost is never computed from the remainder alone. `convention` records
  # that the reply was reported the other way.
  read_in <- int1(fld(ug, "cache_read_input_tokens") %||% NA_integer_)
  wrote_in <- int1(fld(ug, "cache_creation_input_tokens") %||% NA_integer_)
  if (!is.na(read_in) || !is.na(wrote_in)) {
    extra <- sum(c(read_in, wrote_in), na.rm = TRUE)
    if (!is.na(read_in)) usage$cached_input <- max(read_in, cached_in, na.rm = TRUE)
    if (!is.na(wrote_in)) usage$cache_write <- wrote_in
    # A gateway can send the two counts beside `prompt_tokens`, which already
    # holds them: added again, the cached part was counted and priced twice.
    # A total smaller than its parts is not one, and is the remainder after all.
    total <- int1(fld(ug, "prompt_tokens") %||% NA_integer_)
    # `total_tokens`, where it is sent, says which of the two it is.
    all <- int1(fld(ug, "total_tokens") %||% NA_integer_)
    apart <- !is.na(total) && !is.na(all) && !is.na(usage$output) && extra > 0L &&
      all == total + extra + usage$output
    if (!is.na(total) && total >= extra && !apart) {
      usage$input <- total
    } else {
      if (!is.na(usage$input)) usage$input <- usage$input + extra
      usage$convention <- "cache_apart"
    }
  }
  usage
}

#' @noRd
parse_response <- function(resp, api) {
  # Parsed here, not by httr::content(as = "parsed"), so that an escaped NUL
  # does not cut a string short without a word (json_nul_marked()).
  parsed <- tryCatch({
    json <- json_nul_marked(httr::content(resp, as = "text", type = "application/json", encoding = "UTF-8"))
    jsonlite::parse_json(json)
  }, error = function(e) NULL)
  if (is.null(parsed)) {
    # A 200 was sent and may have been billed, and its body says nothing of
    # tokens: usage unknown, not zero, so hr_call() settles it against the
    # prompt. It was left at gr_result()'s 0 and 0, which http_call() then
    # stamped "counted".
    return(gr_result(FALSE, error = "Could not parse API response as JSON.",
                     status = httr::status_code(resp),
                     usage = list(input = NA_integer_, output = NA_integer_)))
  }
  fld <- function(x, nm) if (is.list(x)) x[[nm, exact = TRUE]] else NULL
  err <- fld(parsed, "error")
  if (!is.null(err)) {
    # `error` may be an object or a bare string, depending on the endpoint.
    msg <- repair_utf8(if (is.list(err)) as_chr1(fld(err, "message"), "API returned an error object.")
                       else as_chr1(err, "API returned an error object."))
    # The tokens such a reply reports were billed, so they are kept. One that
    # reports none did no work that is known of and stays at 0: left unknown,
    # it would be charged a full reply (see http_call()). A prompt count
    # missing beside a reply's is left unknown, so settle_usage() counts it.
    usage <- tryCatch(usage_from_reply(fld(parsed, "usage")), error = function(e) NULL)
    if (is.null(usage) || (is.na(usage$input) && is.na(usage$output))) {
      return(gr_result(FALSE, error = msg, status = httr::status_code(resp), raw = parsed))
    }
    if (is.na(usage$output)) usage$output <- 0L
    return(gr_result(FALSE, error = msg, status = httr::status_code(resp), raw = parsed,
                     usage = usage))
  }
  text <- extract_text(parsed, api)
  # NA, not 0, when the block is missing or holds nothing numeric. A provider
  # that omits `usage` (several OpenAI-compatible local servers do, and so
  # does a gateway that strips it) had every call recorded as 0 tokens in and
  # 0 out: a real call costed at nothing. That is the fault `ellmer_usage()` and
  # `hr_estimate_cost()` were fixed for, still alive on the path every HTTP user
  # takes. The caller settles NA against a local count; see settle_usage().
  usage <- usage_from_reply(fld(parsed, "usage"))
  # Who answered, as the provider tells it. Kept out of every key.
  str1 <- function(v) if (is.character(v) && length(v) == 1L && !is.na(v)) v else NA_character_
  about <- list(served_model = str1(fld(parsed, "model")), response_id = str1(fld(parsed, "id")),
                fingerprint = str1(fld(parsed, "system_fingerprint")))
  ch <- fld(parsed, "choices")
  status <- fld(parsed, "status")
  # A Responses API reply cut off at `max_output_tokens` has status
  # "incomplete" and says why in `incomplete_details`. The reason is what
  # tells a truncated reply from a filtered one, so it is what is kept;
  # gr_result() then maps the truncation spellings to "length".
  if (identical(as_chr1(status), "incomplete")) {
    status <- fld(fld(parsed, "incomplete_details"), "reason") %||% status
  }
  finish <- as_chr1(status %||%
                    (if (is.list(ch) && length(ch) && is.list(ch[[1]])) fld(ch[[1]], "finish_reason")) %||%
                    NA_character_, NA_character_)
  if (identical(api, "messages")) finish <- messages_finish(parsed)

  # A refusal is not an answer. Returning ok = TRUE here let the refusal text be
  # spliced into the next prompt as if it were document evidence.
  if (is_refusal(parsed) || identical(finish, "refusal")) {
    return(gr_result(FALSE, text = "", status = httr::status_code(resp), usage = usage,
                     finish_reason = "refusal", raw = parsed,
                     served_model = about$served_model, response_id = about$response_id,
                     fingerprint = about$fingerprint,
                     error = paste0("Model refused the request: ", substr(text, 1, 200))))
  }
  # Tool calls the model asks for. A reply that asks for some is a usable
  # reply even with no text: the calls are its answer. One whose calls cannot
  # be read (no id or name) is a failure, not calls dropped without a word.
  # A Messages reply holds a call's arguments as JSON, not as text, so they
  # are read again with every digit of a long id kept.
  if (identical(api, "messages")) exact <- parse_json_exact(json)
  calls <- tryCatch(if (identical(api, "messages")) messages_reply_calls(exact)
                    else reply_tool_calls(parsed), error = function(e) e)
  if (inherits(calls, "error")) {
    return(gr_result(FALSE, text = "", status = httr::status_code(resp), usage = usage,
                     finish_reason = finish, raw = parsed,
                     served_model = about$served_model, response_id = about$response_id,
                     fingerprint = about$fingerprint,
                     error = paste0("The model asked for a tool call that cannot be read: ",
                                    conditionMessage(calls))))
  }
  thinking <- if (identical(api, "messages")) {
    messages_reply_thinking(exact, usage$output, text, calls)
  }
  if (!is.null(calls)) {
    # The Responses API says "completed"; the call is what the reply is.
    if (is.na(finish) || identical(finish, "completed")) finish <- "tool_calls"
    return(gr_result(TRUE, text = text, status = httr::status_code(resp), usage = usage,
                     finish_reason = finish, raw = parsed, served_model = about$served_model,
                     response_id = about$response_id, fingerprint = about$fingerprint,
                     tool_calls = calls, thinking = thinking))
  }
  # An empty completion is a *successful* call with no content. Report it as
  # a failure so callers do not splice "" into a downstream prompt as evidence.
  if (!nzchar(trimws(text))) {
    return(gr_result(FALSE, text = "", status = httr::status_code(resp), usage = usage,
                     finish_reason = finish, raw = parsed,
                     served_model = about$served_model, response_id = about$response_id,
                     fingerprint = about$fingerprint,
                     error = sprintf("Model returned no text content (finish reason: %s).",
                                     as_chr1(finish, "unknown"))))
  }
  gr_result(TRUE, text = text, status = httr::status_code(resp), usage = usage,
            finish_reason = finish, raw = parsed, served_model = about$served_model,
            response_id = about$response_id, fingerprint = about$fingerprint,
            thinking = thinking)
}

#' One field of a parsed model reply, read EXACTLY and shaped.
#'
#' Two traps in one place, both with a history here.
#'
#' `$` partial-matches, so a reply using `decisions` satisfied a read of
#' `decision` and the screener recorded a real "include" from a key that does
#' not exist; `can_answer_now` ended the iterative loop and its answer was
#' returned as final. `extract_text()` below has used `[[exact = TRUE]]` since
#' the same bug bit the HTTP layer. The readers were never given the same
#' treatment.
#'
#' And `simplifyVector = TRUE` is not type-stable: one element unboxes to a
#' scalar, several become a vector, an array of arrays becomes a matrix, and an
#' array of objects becomes a data frame. Asking for a scalar and getting a
#' length-2 vector crashed `vapply()`; getting a list crashed `as.integer()`;
#' getting a matrix silently transposed a list of propositions. A wrong shape is
#' a field the reply did not supply, which is what `default` is for.
#' @noRd
json_field <- function(value, name, default = NULL, scalar = TRUE) {
  if (!is.list(value)) return(default)
  v <- value[[name, exact = TRUE]]
  if (is.null(v)) return(default)
  # A one-element list around a scalar is jsonlite being jsonlite, not a shape
  # the caller has to know about.
  if (is.list(v) && length(v) == 1L && is.null(names(v))) v <- v[[1]]
  if (!scalar) return(v)
  if (is.list(v) || length(v) != 1L || is.na(v)) return(default)
  v
}

#' A numeric field, or `default` when the reply's value is not one number.
#' @noRd
json_num <- function(value, name, default = NA_real_) {
  v <- json_field(value, name)
  if (is.null(v)) return(default)
  n <- suppressWarnings(as.numeric(v))
  if (length(n) != 1L || is.na(n) || !is.finite(n)) default else n
}

#' A TEXT field: everything the reply put there, joined, or `default`.
#'
#' Prose is the one kind of field where an array is not a wrong shape. A model
#' that answers in two sentences may send `["First.", "Second."]`, and reading
#' only a scalar turned that into "no answer": the iterative reader returned
#' NOT_IN_DOCUMENT for a question it had answered. Every value is kept, numbers
#' included, in the order it was written: an answer sent as
#' `{"participants": 482}` is 482, and losing it is worse than keeping a stray
#' chunk number beside it.
#' @noRd
json_text <- function(value, name, default = NULL) {
  v <- text_leaves(json_field(value, name, scalar = FALSE))
  if (!length(v)) default else paste(v, collapse = "\n")
}

#' The values in a parsed JSON value, as text, in the order they were written.
#'
#' `simplifyVector = TRUE` gives one JSON value several R shapes, and each needs
#' reading in document order: an array of arrays becomes a matrix or array,
#' which `as.character()` reads column by column, transposing it; an array of
#' objects becomes a data frame, read here row by row with its list and nested
#' data-frame columns followed into; a list is read element by element.
#'
#' `prefer` names the keys that hold an object's text. An object carrying any of
#' them is read through those keys only; one carrying none is read through all
#' of them, so text under an unexpected key is kept rather than lost. With
#' `object_numbers = FALSE`, a number inside an object is a label (an `id`, a
#' page) and not text. A bare value or array is text whatever its type.
#' @noRd
text_leaves <- function(x, prefer = character(0), object_numbers = TRUE,
                        in_object = FALSE) {
  if (is.null(x)) return(character(0))
  again <- function(v, obj) text_leaves(v, prefer, object_numbers, obj)
  # Decided per OBJECT: a row of a data frame whose text key is empty (the
  # reply used a different key for that one) is read through all its keys.
  choose <- function(got, nms) {
    pref <- !is.na(nms) & tolower(nms) %in% prefer
    if (any(pref & lengths(got) > 0L)) got[pref] else got
  }
  if (is.data.frame(x)) {
    if (!nrow(x) || !ncol(x)) return(character(0))
    out <- lapply(seq_len(nrow(x)), function(i) {
      got <- lapply(x, function(col) {
        # `col[i]` on a nested data-frame column selects its i-th COLUMN.
        cell <- if (is.data.frame(col)) col[i, , drop = FALSE] else
          if (is.list(col)) col[[i]] else col[i]
        again(cell, TRUE)
      })
      unlist(choose(got, names(x)), use.names = FALSE)
    })
    return(unlist(out, use.names = FALSE) %||% character(0))
  }
  # Last index fastest, which is the order the JSON was written in.
  if (length(dim(x)) > 1L) x <- as.vector(aperm(x))
  if (is.list(x)) {
    named <- !is.null(names(x)) && any(nzchar(names(x)))
    got <- lapply(x, again, obj = in_object || named)
    if (named) got <- choose(got, names(x))
    return(unlist(got, use.names = FALSE) %||% character(0))
  }
  if (!is.atomic(x)) return(character(0))
  if (in_object && !object_numbers && !is.character(x)) return(character(0))
  x <- as.character(x)
  x[!is.na(x)]
}

#' Pull assistant text out of either API shape.
#'
#' This does not collapse newlines. The old code ran
#' `gsub("\n+", " ", result)` on every response, flattening lists, tables and
#' code blocks into one line.
#' @noRd
extract_text <- function(parsed, api) {
  # `[[` with exact = TRUE throughout. `$` on a list partial-matches, so
  # `parsed$output` silently returned `output_text` and then failed on it.
  # Every branch is also defensive about shape: a 200 response whose fields are
  # a different type than expected must produce "", not an uncaught error.
  if (!is.list(parsed)) return("")
  if (identical(api, "messages")) return(messages_reply_text(parsed))
  fld <- function(x, nm) if (is.list(x)) x[[nm, exact = TRUE]] else NULL
  # Repaired before trimws(), whose regex stops on bytes that are not UTF-8;
  # see repair_utf8().
  clean <- function(x) trimws(repair_utf8(x))

  ot <- fld(parsed, "output_text")
  if (is.list(ot)) ot <- unlist(ot, use.names = FALSE)
  # An empty one says nothing about `output`, which is then read.
  ot <- if (is.character(ot)) clean(paste(ot[!is.na(ot)], collapse = "")) else ""
  if (nzchar(ot)) return(ot)

  out <- fld(parsed, "output")
  if (is.list(out) && length(out)) {
    parts <- unlist(lapply(out, function(item) {
      if (!is.list(item)) return(NULL)
      if (!identical(as_chr1(fld(item, "type"), "message"), "message")) return(NULL)
      cont <- fld(item, "content")
      if (is.character(cont)) return(cont)
      if (!is.list(cont)) return(NULL)
      vapply(cont, function(cc) {
        if (is.character(cc)) return(as_chr1(cc))
        if (!is.list(cc)) return("")
        if (identical(as_chr1(fld(cc, "type")), "refusal")) return(as_chr1(fld(cc, "refusal")))
        as_chr1(fld(cc, "text"))
      }, character(1))
    }), use.names = FALSE)
    parts <- parts[!is.na(parts) & nzchar(parts)]
    if (length(parts)) return(clean(paste(parts, collapse = "")))
  }

  ch <- fld(parsed, "choices")
  if (is.list(ch) && length(ch) && is.list(ch[[1]])) {
    msg <- fld(ch[[1]], "message")
    if (is.character(msg)) return(clean(as_chr1(msg)))
    if (is.list(msg)) {
      ref <- fld(msg, "refusal")
      if (refusal_said(ref)) return(repair_utf8(as_chr1(ref)))
      cont <- fld(msg, "content")
      # Content as an array of typed parts, which several OpenAI-compatible
      # servers send (reasoning models: a "thinking" part, then "text").
      # as_chr1() deparsed each part, so the answer read
      # 'list(type = "text", text = "...")', the model's reasoning included,
      # with ok = TRUE. Only the text parts are the reply, as in the
      # Responses branch above; a refusal part is reported as one.
      if (is.list(cont)) {
        parts <- vapply(cont, function(cc) {
          if (is.character(cc)) return(as_chr1(cc))
          if (!is.list(cc)) return("")
          type <- as_chr1(fld(cc, "type"), "text")
          if (identical(type, "refusal")) return(as_chr1(fld(cc, "refusal")))
          if (type %in% c("text", "output_text")) as_chr1(fld(cc, "text")) else ""
        }, character(1))
        return(clean(paste(parts[nzchar(parts)], collapse = "")))
      }
      return(clean(as_chr1(cont)))
    }
  }
  ""
}

#' Whether a message's `refusal` field holds a refusal. Some servers send it
#' with every message, empty when there is none.
#' @noRd
refusal_said <- function(ref) nzchar(trimws(repair_utf8(as_chr1(ref, ""))))

#' Whether the response was a model refusal rather than an answer.
#' @noRd
is_refusal <- function(parsed) {
  if (!is.list(parsed)) return(FALSE)
  fld <- function(x, nm) if (is.list(x)) x[[nm, exact = TRUE]] else NULL
  out <- fld(parsed, "output")
  if (is.list(out)) {
    for (item in out) {
      cont <- if (is.list(item)) fld(item, "content") else NULL
      if (is.list(cont)) for (cc in cont) {
        if (is.list(cc) && identical(as_chr1(fld(cc, "type")), "refusal")) return(TRUE)
      }
    }
  }
  ch <- fld(parsed, "choices")
  if (is.list(ch) && length(ch) && is.list(ch[[1]])) {
    msg <- fld(ch[[1]], "message")
    if (is.list(msg) && refusal_said(fld(msg, "refusal"))) return(TRUE)
    cont <- if (is.list(msg)) fld(msg, "content") else NULL
    if (is.list(cont)) for (cc in cont) {
      if (is.list(cc) && identical(as_chr1(fld(cc, "type")), "refusal")) return(TRUE)
    }
  }
  FALSE
}
