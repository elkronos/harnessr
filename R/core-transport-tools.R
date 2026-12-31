# core-transport-tools.R: tool definitions and the tool-call message schema.
#
# A request may offer the model tools (hr_call(tools =)), and a reply may ask
# for some of them to be run (`tool_calls` on the result). The calls go back to
# the caller, never run here: whoever called decides what runs, under its own
# policy and sandbox. A conversation that carries tool calls has two more kinds
# of message: an assistant message with `tool_calls`, and a message with role
# "tool" that answers one call by its `tool_call_id`.
#
# Everything here is added only when used. A request without tools, and a
# message without tool fields, are built, keyed, sent and recorded exactly as
# before; the fields and their key parts appear only when present.

#' Define a tool a model may ask to call
#'
#' A tool is a name, a description the model reads, and a JSON schema for its
#' arguments, given as an R list. Offer tools to a model with
#' [hr_call()]`(tools = )`. A model that wants one run returns it in the
#' result's `tool_calls`. [hr_call()] does not run it. To have it run, pair the
#' tool with an R function in [hr_tool_fn()] and give it to [hr_tool_loop()].
#'
#' @param name The tool's name: letters, digits, `_` and `-`, at most 64
#'   characters, as the providers allow.
#' @param description What the tool does, for the model.
#' @param parameters A JSON schema for the arguments, as a list. `NULL` (the
#'   default) is an object with no properties.
#' @return An object of class `hr_tool`: a list with `name`, `description`
#'   and `parameters`.
#' @seealso [hr_tool_fn()], [hr_tool_loop()], [hr_call()],
#'   `vignette("core")`, section "Tool calls"
#' @family harness
#' @export
#' @examples
#' hr_tool("read_file", "Read a file of the repository.",
#'         list(type = "object",
#'              properties = list(path = list(type = "string")),
#'              required = list("path")))
hr_tool <- function(name, description, parameters = NULL) {
  plain_args(skip = "parameters")
  parameters <- body_values(parameters, digits = FALSE)
  if (!is.character(name) || length(name) != 1L || is.na(name) ||
      !grepl("^[A-Za-z0-9_-]{1,64}$", name)) {
    gr_abort(paste0("A tool's `name` must be one string of letters, digits, `_` or `-`, ",
                    "at most 64 characters."), class = "gr_bad_setting")
  }
  if (!is_nonblank(description)) {
    gr_abort("A tool needs a non-empty `description`.", class = "gr_bad_setting")
  }
  if (is.null(parameters)) {
    parameters <- list(type = "object", properties = structure(list(), names = character(0)))
  }
  if (!is.list(parameters) || is.null(names(parameters))) {
    gr_abort("A tool's `parameters` must be a JSON schema given as a named list.",
             class = "gr_bad_setting")
  }
  refuse_repeats(parameters, "in the tool's `parameters`", deep = TRUE)
  structure(list(name = name, description = mark_utf8(as_chr1(description)),
                 parameters = parameters), class = "hr_tool")
}

#' @export
print.hr_tool <- function(x, ...) {
  props <- names(x$parameters$properties %||% list())
  cat(sprintf("<hr_tool> %s(%s)\n  %s\n", x$name, paste(props, collapse = ", "),
              x$description))
  invisible(x)
}

#' The tools of a request as a plain unnamed list, or NULL for none. One tool
#' may be given on its own. Names must be unique.
#' @noRd
check_tools <- function(tools) {
  if (is.null(tools) || (is.list(tools) && !length(tools) && !inherits(tools, "hr_tool"))) {
    return(NULL)
  }
  if (inherits(tools, "hr_tool")) tools <- list(tools)
  if (!is.list(tools) || !all(vapply(tools, inherits, logical(1), "hr_tool"))) {
    gr_abort("`tools` must be a list of tools made with hr_tool().", class = "gr_bad_setting")
  }
  nms <- vapply(tools, function(t) t$name, character(1))
  if (anyDuplicated(nms)) {
    gr_abort(sprintf("Two tools are named '%s'; tool names must be unique.",
                     nms[anyDuplicated(nms)]), class = "gr_bad_setting")
  }
  unname(tools)
}

#' A value as the JSON text that goes on the wire or into a stored tool call,
#' with every number exact. jsonlite's `digits = NA` keeps 15 significant
#' digits, which changed a 16-digit id or a microsecond timestamp in a tool
#' call's arguments (1734307200123456 came out as 1.73430720012346e+15), so
#' the tool ran with a value the model did not send. Here a number that needs
#' 16 or 17 digits gets them and every other number is written as before. A
#' whole number no double holds, from parse_json_exact(), is written as its
#' digits, as is a 64-bit integer.
#' @noRd
wire_json <- function(x) {
  x <- label_utf8_deep(x)
  if (has_json_integer(x)) return(with_json_integers(x, wire_json))
  out <- jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
  if (needs_more_digits(x)) {
    out <- shortest_numbers(jsonlite::toJSON(x, auto_unbox = TRUE, null = "null", na = "null",
                                             digits = I(17)), int64_digits(x))
  }
  mark_utf8(as.character(out))
}

#' A tool call's arguments, given as a list, as JSON text. Arguments are a
#' JSON object, so an empty list is "{}", not the "[]" jsonlite writes for it.
#' @noRd
tool_args_json <- function(args) {
  if (!length(args)) return("{}")
  wire_json(args)
}

#' One tool call as stored: `id`, `name` and `arguments`, the arguments as the
#' JSON text the model wrote. Arguments given as a list are written as JSON,
#' numbers exact and an empty list as an empty object (tool_args_json()).
#' The text is kept as it is, not parsed: a model can write arguments that are
#' not valid JSON, and the caller has to see that, not a repaired version. An
#' escaped NUL is the exception (json_nul_marked()): every reader of the
#' arguments would take the string for one that ends there.
#' @noRd
tool_call_record <- function(call) {
  if (!is.list(call)) gr_abort("A tool call must be a list.", class = "gr_bad_setting")
  id <- as_chr1(call[["id", exact = TRUE]], NA_character_)
  name <- as_chr1(call[["name", exact = TRUE]], NA_character_)
  if (is.na(id) || !nzchar(id) || is.na(name) || !nzchar(name)) {
    gr_abort("A tool call needs a non-empty `id` and `name`.", class = "gr_bad_setting")
  }
  args <- call[["arguments", exact = TRUE]]
  args <- if (is.null(args)) "{}"
          else if (is.character(args) && length(args) == 1L && !is.na(args)) args
          else if (is.list(args)) tool_args_json(args)
          else gr_abort("A tool call's `arguments` must be JSON text or a list.",
                        class = "gr_bad_setting")
  list(id = mark_utf8(id), name = mark_utf8(name), arguments = mark_utf8(json_nul_marked(args)))
}

#' A list of tool calls as stored, or NULL for none.
#' @noRd
tool_call_records <- function(calls) {
  if (is.null(calls) || !length(calls)) return(NULL)
  if (is.list(calls) && !is.null(names(calls)) && "name" %in% names(calls)) calls <- list(calls)
  lapply(calls, tool_call_record)
}

#' The tool fields of one message, checked, to add to its role and content:
#' `tool_calls` and `thinking` on an assistant message, `tool_call_id` on a
#' tool message.
#' Empty for a message without them, so such a message is built as before.
#' @noRd
message_tool_fields <- function(m, role) {
  out <- list()
  calls <- tool_call_records(if (is.list(m)) m[["tool_calls", exact = TRUE]])
  if (!is.null(calls)) {
    if (!identical(role, "assistant")) {
      gr_abort(sprintf("Only an assistant message can carry `tool_calls`, not a '%s' one.", role),
               class = "gr_bad_setting")
    }
    out$tool_calls <- calls
  }
  th <- thinking_record(if (is.list(m)) m[["thinking", exact = TRUE]])
  if (!is.null(th)) {
    if (!identical(role, "assistant")) {
      gr_abort(sprintf("Only an assistant message can carry `thinking`, not a '%s' one.", role),
               class = "gr_bad_setting")
    }
    out$thinking <- th
  }
  if (identical(role, "tool")) {
    id <- as_chr1(if (is.list(m)) m[["tool_call_id", exact = TRUE]], NA_character_)
    if (is.na(id) || !nzchar(id)) {
      gr_abort("A message with role 'tool' needs the `tool_call_id` of the call it answers.",
               class = "gr_bad_setting")
    }
    out$tool_call_id <- mark_utf8(id)
  }
  out
}

#' Whether a request carries tools, or any message carries tool fields. Such a
#' request can only go to a client that sends them.
#' @noRd
request_has_tools <- function(messages, tools = NULL) {
  !is.null(tools) || any(vapply(messages, function(m) {
    !is.null(m[["tool_calls", exact = TRUE]]) || !is.null(m[["tool_call_id", exact = TRUE]])
  }, logical(1)))
}

#' The text of messages as it goes into a cache or replay key: each message's
#' role and content, then, only for a message that has them, its tool call id
#' and a hash of its tool calls and of its thinking. A message without them gives the same
#' parts it always did, so text-only keys do not move.
#' @noRd
message_key_parts <- function(messages) {
  unlist(lapply(messages, function(m) {
    c(as_chr1(m$role), as_chr1(m$content),
      if (!is.null(m[["tool_call_id", exact = TRUE]])) {
        paste0("tool_call_id:", as_chr1(m$tool_call_id))
      },
      if (!is.null(m[["tool_calls", exact = TRUE]])) {
        paste0("tool_calls:", hr_hash(lapply(m$tool_calls, function(cl) {
          c(key_text(cl$id), key_text(cl$name), key_text(cl$arguments))
        })))
      },
      if (!is.null(m[["thinking", exact = TRUE]])) {
        paste0("thinking:", hr_hash(key_text(m$thinking$json)))
      })
  }), use.names = FALSE)
}

#' The key part for a request's tools, NULL without them: a hash of each tool's
#' name, description and schema, in the order given.
#' @noRd
tools_key_part <- function(tools) {
  if (is.null(tools)) return(NULL)
  paste0("tools:", hr_hash(lapply(tools, function(t) {
    list(name = t$name, description = key_text(t$description), parameters = t$parameters)
  })))
}

#' The text of one message that its token count covers: the content, and the
#' arguments of any tool calls it carries.
#' @noRd
message_count_text <- function(m) {
  txt <- as_chr1(m$content)
  calls <- m[["tool_calls", exact = TRUE]]
  if (is.null(calls)) return(txt)
  paste(c(txt, vapply(calls, function(cl) paste(cl$name, cl$arguments), character(1))),
        collapse = "\n")
}

#' Whether a client can send tools and tool messages. Off for every client
#' until its transport maps them; a request with tools to one that cannot is
#' refused before anything is sent, rather than sent without them.
#' @noRd
client_sends_tools <- function(client) {
  flag <- client[[".sends_tools", exact = TRUE]]
  if (!is.null(flag)) return(isTRUE(flag))
  # An HTTP client maps tools for both of its APIs (chat_message(),
  # responses_input()). The offline clients pass them to their handler, script
  # or recording, which is all a test or a replay needs.
  identical(class(client), "gr_client") ||
    inherits(client, c("gr_mock_client", "gr_replay_client"))
}

#' One message as Chat Completions takes it: role and content, and the tool
#' fields in that API's shape when the message has them.
#' @noRd
chat_message <- function(m) {
  out <- list(role = m$role, content = m$content)
  if (!is.null(m[["tool_calls", exact = TRUE]])) {
    out$tool_calls <- lapply(m$tool_calls, function(cl) {
      list(id = cl$id, type = "function",
           `function` = list(name = cl$name, arguments = cl$arguments))
    })
  }
  if (!is.null(m[["tool_call_id", exact = TRUE]])) out$tool_call_id <- m$tool_call_id
  out
}

#' Messages as the Responses API's input items. A message without tool fields
#' is the role and content it always was. An assistant message's tool calls
#' become `function_call` items after its text, and a tool message becomes a
#' `function_call_output` item, both tied by `call_id`.
#' @noRd
responses_input <- function(messages) {
  items <- lapply(messages, function(m) {
    if (identical(m$role, "tool")) {
      return(list(list(type = "function_call_output", call_id = m$tool_call_id,
                       output = m$content)))
    }
    calls <- m[["tool_calls", exact = TRUE]]
    if (is.null(calls)) return(list(list(role = m$role, content = m$content)))
    c(if (nzchar(m$content)) list(list(role = m$role, content = m$content)),
      lapply(calls, function(cl) {
        list(type = "function_call", call_id = cl$id, name = cl$name, arguments = cl$arguments)
      }))
  })
  unlist(items, recursive = FALSE)
}

#' The tool calls a reply asks for, in either API's shape, as stored; NULL
#' for none. A call without an id or a name is an error, for the caller to
#' report as a failed reply.
#' @noRd
reply_tool_calls <- function(parsed) {
  fld <- function(x, nm) if (is.list(x)) x[[nm, exact = TRUE]] else NULL
  args_text <- function(a) {
    if (is.list(a)) tool_args_json(a) else a
  }
  out <- fld(parsed, "output")
  calls <- list()
  if (is.list(out)) {
    for (item in out) {
      if (!identical(as_chr1(fld(item, "type"), ""), "function_call")) next
      calls[[length(calls) + 1L]] <- list(id = fld(item, "call_id") %||% fld(item, "id"),
                                          name = fld(item, "name"),
                                          arguments = args_text(fld(item, "arguments")))
    }
  }
  ch <- fld(parsed, "choices")
  if (is.list(ch) && length(ch)) {
    tc <- fld(fld(ch[[1]], "message"), "tool_calls")
    if (is.list(tc)) {
      for (cl in tc) {
        fn <- fld(cl, "function")
        calls[[length(calls) + 1L]] <- list(id = fld(cl, "id"), name = fld(fn, "name"),
                                            arguments = args_text(fld(fn, "arguments")))
      }
    }
  }
  tool_call_records(calls)
}
