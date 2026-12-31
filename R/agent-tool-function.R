# agent-tool-function.R: your own R function as a tool the agent may call.
#
# hr_register("tool", ...) takes a function of (args, ctx), a definition
# written as a JSON schema, and a version. ag_tool() makes all three from a
# plain R function: the schema from its arguments and their defaults, the
# version from its code, and a wrapper that turns what it returns into text
# for the model. The function runs in this R session, outside the agent's
# workspace, so the agent can call it but never change it; it is registered
# read-only, and a call that changes the workspace stops the run.

#' Offer an R function to the agent as a tool
#'
#' `ag_tool()` registers `fn` as a read-only tool. Name it in the run's
#' `tools.extra` setting (see [hr_config()]) and [ag_run()] offers it to the
#' model beside the built-in tools; the model may call it, and never sees or
#' edits its code.
#'
#' Each argument of `fn` becomes an argument of the tool. Its type comes
#' from its default: `TRUE` or `FALSE` a boolean, a whole number an integer,
#' another number a number, a string a string, and a character vector of
#' several values a choice among them (the first is the default). An
#' argument with no default is required, and is a string unless `args`
#' says otherwise. `...` is left out. An argument named `.ctx` is not
#' offered: it receives the workspace, as a list of `root` (its folder),
#' `path(p)` (the full path of `p` inside it, refusing one that leaves it)
#' and `timeout` (seconds).
#'
#' What `fn` returns goes back to the model as text: a string as it is, any
#' other value as it prints. An error goes back as a failed call with its
#' message, and the run goes on. A `list(text = , ok = FALSE)` reports a
#' failure without an error.
#'
#' The tool's version is a hash of `fn`'s code, unless `version` is given.
#' [ag_run()] keeps it in `run.json`, and [ag_resume()] refuses to go on
#' with a tool whose code changed.
#'
#' @section Where it runs:
#' `fn` runs in your R session, not in the sandbox, also when the run uses
#' `"container"`. It can reach your files, your network and your environment
#' variables, keys included, and the model chooses its arguments. A run ends
#' `"error"` when a tool changes the workspace. Nothing checks what `fn` does
#' outside it. So open files only through `.ctx$path()`, which refuses a path
#' outside the workspace. Do not pass an argument to a shell, to `eval()` or
#' into a URL unchecked, and do not return what the model should not see.
#'
#' @param name The tool's name, as in [hr_tool()]. The name of a built-in
#'   tool (`bash`, `search`, `view`, `edit`, `create`, `run_tests`,
#'   `set_parameter`, `search_knowledge`, `read_knowledge`) is refused, with
#'   an error of class `gr_bad_setting`: a tool of yours is offered beside
#'   the built-in ones, never in place of one.
#' @param fn The function. A whole number above 2^53, which R's numbers may
#'   round, reaches it as text with every digit the model wrote.
#' @param description What the tool does, for the model.
#' @param args Optional, by argument name: a type (`"string"`, `"number"`,
#'   `"integer"`, `"boolean"`, or `"array"` of strings), or a full JSON
#'   schema as a list. A schema may carry a `description` of the argument.
#' @param version The tool's version; a hash of `fn`'s code by default.
#' @param example Arguments the tool's conformance check calls it with, on
#'   a small repository made for the check, as a named list; optional.
#' @return The tool's name, invisibly.
#' @seealso [hr_tool()], [ag_run()],
#'   `vignette("extending")`, section "A read-only tool for the coding agent"
#' @family agent
#' @export
#' @examples
#' count_lines <- function(path, .ctx) {
#'   sprintf("%s has %d lines.", path, length(readLines(.ctx$path(path))))
#' }
#' ag_tool("count_lines", count_lines, "Count the lines of a file in the repository.",
#'         args = list(path = list(type = "string", description = "A file, relative to the root.")))
#' # Then: hr_config("automated", tools.extra = "count_lines")
ag_tool <- function(name, fn, description, args = NULL, version = NULL, example = NULL) {
  ag_plain_args(skip = "args")
  # The schemas as given go to hr_tool(), which sends a long 64-bit integer as a
  # number. A call is checked against the plain ones.
  schemas <- if (is.list(args)) Filter(is.list, args)
  args <- ag_plain_values(args)
  if (!is.function(fn)) ag_abort("`fn` must be a function.", "gr_bad_setting")
  # Registered under a built-in's name it would be offered in that tool's
  # place for the rest of the session, to every run.
  if (ag_is_string(name) && name %in% ag_builtin_tool_names()) {
    ag_abort(sprintf(paste0("'%s' is the name of a built-in tool. Give your tool another name: ",
                            "it is offered beside the built-in tools, not in place of one."),
                     name), "gr_bad_setting")
  }
  if (!is.null(args) && (!is.list(args) || (length(args) && is.null(names(args))))) {
    ag_abort("`args` must be a named list of types or schemas.", "gr_bad_setting")
  }
  if (anyDuplicated(names(args))) {
    ag_abort(sprintf("`args` names %s more than once.",
                     paste0("`", unique(names(args)[duplicated(names(args))]), "`", collapse = ", ")),
             "gr_bad_setting")
  }
  if (!is.null(version) && !ag_is_string(version)) {
    ag_abort("`version` must be one string.", "gr_bad_setting")
  }
  fmls <- formals(fn)
  wants_ctx <- ".ctx" %in% names(fmls)
  offered <- setdiff(names(fmls), c("...", ".ctx"))
  unknown <- setdiff(names(args), offered)
  if (length(unknown)) {
    ag_abort(sprintf("`args` names %s, which `fn` does not take.",
                     paste0("`", unknown, "`", collapse = ", ")), "gr_bad_setting")
  }
  props <- list()
  required <- character(0)
  for (a in offered) {
    missing_default <- identical(fmls[[a]], quote(expr = ))
    if (missing_default) required <- c(required, a)
    props[[a]] <- ag_tool_arg_schema(a, if (missing_default) NULL else fmls[[a]], args[[a]])
  }
  sent <- props
  sent[names(schemas)] <- schemas
  params <- list(type = "object",
                 properties = if (length(sent)) sent else structure(list(), names = character(0)))
  if (length(required)) params$required <- as.list(required)
  tool <- hr_tool(name, description, params)
  wrapped <- function(call_args, ctx) {
    call_args <- call_args[intersect(names(call_args), offered)]
    for (a in names(call_args)) {
      v <- call_args[[a]]
      # A JSON array of scalars arrives as a list; the function gets a vector.
      # An object is a list with names, and stays one.
      if (is.list(v) && length(v) && is.null(names(v)) && all(vapply(v, function(x) is.atomic(x) && length(x) == 1L,
                                                  logical(1)))) {
        call_args[[a]] <- unlist(v, use.names = FALSE)
      }
      # An empty one says nothing of its type, so the schema does.
      if (is.list(v) && !length(v) && is.null(names(v)) && identical(props[[a]]$type, "array")) {
        call_args[[a]] <- ag_tool_empty(props[[a]]$items$type)
      }
    }
    # Only optional choices have a default to supply. Check it by the
    # same rule as an explicit argument, including for a custom schema.
    for (a in setdiff(offered, c(required, names(call_args)))) {
      if (length(props[[a]]$enum) && !is.null(props[[a]]$default)) {
        call_args[[a]] <- props[[a]]$default
      }
    }
    for (a in names(call_args)) {
      choices <- unlist(props[[a]]$enum)
      if (!is.null(choices) && !(length(call_args[[a]]) == 1L && call_args[[a]] %in% choices)) {
        return(list(text = sprintf("`%s` must be one of %s.", a,
                                   ag_plain_numbers(paste0("\"", choices, "\"", collapse = ", "))),
                    ok = FALSE))
      }
    }
    if (wants_ctx) call_args$.ctx <- ctx
    warned <- character(0)
    out <- tryCatch(withCallingHandlers(ag_plain_values(do.call(fn, call_args)), warning = function(w) {
      warned <<- c(warned, conditionMessage(w))
      invokeRestart("muffleWarning")
    }), error = function(e) list(text = paste("Error:", conditionMessage(e)), ok = FALSE))
    # By exact name: `$` would read `text_width` for a missing `text`.
    given <- if (is.list(out) && !is.object(out)) out[["text", exact = TRUE]]
    if (is.character(given)) {
      text <- paste(given, collapse = "\n")
      ok <- !identical(out[["ok", exact = TRUE]], FALSE)
    } else {
      text <- if (is.character(out) && !is.object(out)) paste(out, collapse = "\n")
              else paste(ag_plain_numbers(utils::capture.output(print(out))), collapse = "\n")
      ok <- TRUE
    }
    if (length(warned)) text <- paste0(text, "\n", paste("Warning:", warned, collapse = "\n"))
    list(text = text, ok = ok)
  }
  version <- version %ag||% substr(hr_hash(ag_tool_code(fn)), 1L, 12L)
  hr_register("tool", name, wrapped, tool = tool, mutates = FALSE, description = description,
              version = version, example = example)
  invisible(name)
}

#' What an empty JSON array is to the function: an empty vector of the type its
#' items have, or a list where they are no single values or no type is given.
#' @noRd
ag_tool_empty <- function(type) {
  switch(if (ag_is_string(type)) type else "", string = character(0), number = numeric(0),
         integer = integer(0), boolean = logical(0), list())
}

#' The JSON schema of one argument: from `given` (a type or a schema) when
#' there is one, else from its default value `d` (NULL for none).
#' @noRd
ag_tool_arg_schema <- function(name, d, given) {
  types <- c("string", "number", "integer", "boolean", "array")
  if (is.list(given)) {
    if (!ag_is_string(given$type %ag||% NA_character_)) {
      ag_abort(sprintf("The schema for `%s` needs a `type`.", name), "gr_bad_setting")
    }
    return(given)
  }
  if (!is.null(given)) {
    if (!ag_is_string(given) || !given %in% types) {
      ag_abort(sprintf("The type of `%s` must be one of %s.", name,
                       paste0("\"", types, "\"", collapse = ", ")), "gr_bad_setting")
    }
    return(if (given == "array") list(type = "array", items = list(type = "string"))
           else list(type = given))
  }
  # Only inspect literal choices and signed constants. Running a default
  # here can consume random draws or do work before the tool is called.
  while (is.call(d) && identical(d[[1L]], quote(`(`)) && length(d) == 2L) d <- d[[2L]]
  # T and F are names in code, not constants.
  if (identical(d, as.name("T"))) d <- TRUE
  if (identical(d, as.name("F"))) d <- FALSE
  if (is.call(d)) {
    parts <- as.list(d)[-1L]
    combine <- identical(d[[1L]], quote(c)) || identical(d[[1L]], quote(base::c))
    if (combine && length(parts) && all(vapply(parts, is.atomic, logical(1)))) {
      d <- unlist(parts, use.names = FALSE)
    } else if (length(parts) == 1L && is.numeric(parts[[1L]]) &&
               (identical(d[[1L]], quote(`-`)) || identical(d[[1L]], quote(`+`)))) {
      d <- if (identical(d[[1L]], quote(`-`))) -parts[[1L]] else parts[[1L]]
    } else d <- NULL
  }
  if (is.null(d)) return(list(type = "string"))
  if (is.logical(d) && length(d) == 1L) return(list(type = "boolean", default = d))
  if (is.numeric(d) && length(d) == 1L && !is.na(d)) {
    whole <- is.integer(d) || (d == round(d) && abs(d) < .Machine$integer.max)
    return(list(type = if (whole) "integer" else "number", default = d))
  }
  if (is.character(d) && length(d) == 1L) return(list(type = "string", default = d))
  if (is.character(d) && length(d) > 1L) {
    return(list(type = "string", enum = as.list(d), default = d[[1]]))
  }
  list(type = "string")
}

#' What the version of a tool is a hash of: the function's code. deparse()
#' writes a character that is not ASCII by the session's locale, so code that
#' holds one goes in as a step's settings do, which is the same in every
#' locale and has every digit of a number. Other code goes in as deparse()
#' writes it, in one string. That text rounds a number to 15 digits, so code
#' with one that needs more has its hr_hash(), which has every digit, as a
#' second string. The function's environment is put aside: what it reads is
#' not its code, and its address is another one in each session.
#' @noRd
ag_tool_code <- function(fn) {
  text <- paste(deparse(fn), collapse = "\n")
  if (is.primitive(fn)) return(text)
  environment(fn) <- baseenv()
  if (!ag_code_ascii(fn)) {
    return(attr(hr_step("code", function(input, ctx) NULL, params = list(code = fn)), "fingerprint",
                exact = TRUE))
  }
  full <- hr_hash(fn)
  # The earlier serialisation is the same text unless something was rounded.
  if (identical(full, hr_hash(fn, exact = FALSE))) text else c(text, full)
}

#' Whether the names and strings in code are all ASCII.
#' @noRd
ag_code_ascii <- function(x) {
  if (is.primitive(x)) return(TRUE)
  if (is.function(x)) return(ag_code_ascii(formals(x)) && ag_code_ascii(body(x)))
  if (is.name(x)) x <- as.character(x)
  if (any(grepl("[^\001-\177]", c(names(x), if (is.character(x)) x), useBytes = TRUE))) return(FALSE)
  if (is.call(x) || is.pairlist(x) || is.expression(x) || is.list(x)) {
    for (i in seq_along(x)) {
      # An argument with no default, or an index left out.
      if (identical(x[[i]], quote(expr = ))) next
      if (!ag_code_ascii(x[[i]])) return(FALSE)
    }
  }
  TRUE
}
