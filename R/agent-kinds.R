# agent-kinds.R: the coding-agent layer's kinds of module and its state.
#
# The agent layer is the third layer of harnessr, beside the core and the
# document layer. It uses only the core's exports and never the document
# layer, and neither of them reaches into it (tests/testthat/test-boundary.R),
# so it could become a package of its own without rewriting. The tool
# registry is shared through the core: another layer or package registers a
# tool with hr_register("tool", ...), never by calling into this layer, and a
# run offers it only when tools.extra names it (agent-tools.R). Its exported
# functions start with ag_.
#
# It adds three kinds of module, registered with the core through
# hr_register_kind() when the package loads:
#
#   tool      what a model may ask to run: bash, view, edit, run_tests, ...
#   sandbox   where tools run: a copy of the repository, or a container
#   loop      how a run proceeds from task to result
#
# Each kind's registry is kept here, in ag_state, not in the core.
#
# These files collate before the core's, so nothing here may call a core
# function while the package loads; register_agent_layer() runs from
# .onLoad(), after every file has loaded.

ag_state <- new.env(parent = emptyenv())
ag_state$tools <- list()
ag_state$sandboxes <- list()
ag_state$loops <- list()

#' Every 64-bit integer vector in `v` as ordinary numbers, or as text when one
#' is past the 2^53 a double holds exactly: `v` itself, the columns of a data
#' frame and the entries of a plain list. An object that is neither is left as
#' it is. The class keeps its numbers in the bits of a double, and with 'bit64'
#' not loaded they read as tiny fractions; 'jsonlite' writes their digits.
#' @noRd
ag_plain_values <- function(v, depth = 0L) {
  if (inherits(v, "integer64")) {
    out <- jsonlite::fromJSON(jsonlite::toJSON(structure(as.vector(unclass(v)), class = "integer64"),
                                               digits = NA, na = "null"), bigint_as_char = TRUE)
    if (!length(out)) out <- numeric(0)
    if (is.logical(out) || is.list(out)) out <- rep(NA_real_, length(v))
    return(stats::setNames(out, names(v)))
  }
  if (!is.list(v) || depth > 16L || (is.object(v) && !inherits(v, c("data.frame", "AsIs")))) return(v)
  parts <- unclass(v)
  hit <- FALSE
  for (i in which(vapply(parts, function(e) is.list(e) || inherits(e, "integer64"), NA))) {
    new <- ag_plain_values(parts[[i]], depth + 1L)
    if (identical(new, parts[[i]])) next
    parts[[i]] <- new
    hit <- TRUE
  }
  if (!hit) return(v)
  oldClass(parts) <- oldClass(v)
  parts
}

#' The first line of every export of this layer that takes data: the arguments
#' the caller gave, put through ag_plain_values(), but for those `skip` names,
#' which the function converts itself.
#' @noRd
ag_plain_args <- function(skip = NULL, env = parent.frame()) {
  for (k in setdiff(ls(env, all.names = TRUE, sorted = FALSE), c("...", skip))) {
    if (eval(call("missing", as.name(k)), env)) next
    old <- get(k, envir = env, inherits = FALSE)
    if (!is.list(old) && !inherits(old, "integer64")) next
    new <- ag_plain_values(old)
    if (!identical(new, old)) assign(k, new, envir = env)
  }
  invisible(NULL)
}

#' Raise an error of the agent layer, with classes `class`, then "gr_error".
#' The agent layer cannot use the core's internal gr_abort(); this gives the
#' same condition shape.
#' @noRd
ag_abort <- function(message, class = "ag_error", call = sys.call(-1L)) {
  stop(structure(class = c(class, "gr_error", "error", "condition"),
                 list(message = paste(message, collapse = ""), call = call)))
}

#' Stop unless `x` is TRUE or FALSE, naming the argument `nm`.
#' @noRd
ag_check_flag <- function(x, nm) {
  if (!is.logical(x) || length(x) != 1L || is.na(x)) {
    ag_abort(sprintf("`%s` must be TRUE or FALSE.", nm), "gr_bad_setting")
  }
  invisible(x)
}

#' Whether `x` is one non-empty string.
#' @noRd
ag_is_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
}

#' `x`, or `y` when `x` is NULL.
#' @noRd
`%ag||%` <- function(x, y) if (is.null(x)) y else x

#' A model's reply read as JSON, or NULL when it is not JSON. An escaped NUL
#' is read as U+FFFD: the parser ends a string at one without saying so. The
#' core reads its replies the same way.
#' @noRd
ag_parse_reply <- function(text) {
  text <- gsub("(?<!\\\\)((?:\\\\\\\\)*+)\\\\u0000", "\\1\\\\ufffd", text %ag||% "", perl = TRUE)
  tryCatch(jsonlite::parse_json(text, simplifyVector = FALSE), error = function(e) NULL)
}

#' Evaluate `expr` with numbers written as R writes them by default, not as
#' `options(OutDec)` and `options(scipen)` ask. Both are put back.
#' @noRd
ag_plain_numbers <- function(expr) {
  old <- options(OutDec = ".", scipen = 0)
  on.exit(options(old))
  force(expr)
}

#' An amount of US dollars as text to show: 0.00004, never 4e-05.
#' @noRd
ag_usd_text <- function(x, ...) format(x, scientific = FALSE, trim = TRUE, ...)

#' Text to show with each number in it in plain digits: "0.00005" for "5e-05".
#' The text must have a point for the decimal mark, not the session's `OutDec`.
#' For text that is saved or hashed in the short form format() gives. A number
#' of 1e15 or more, or as small, stays as it is, since its digits would be
#' harder to read, and so does one that is part of a longer word.
#' @noRd
ag_plain_digits <- function(x) {
  number <- "(?<![[:alnum:]_.+-])-?[0-9](?:[.][0-9]+)?e[+-](?:0[0-9]|1[0-4])(?![[:alnum:]_]|[.][[:alnum:]])"
  has <- !is.na(x) & validUTF8(x)
  has[has] <- grepl(number, x[has], perl = TRUE)
  if (!any(has)) return(x)
  at <- gregexpr(number, x[has], perl = TRUE)
  regmatches(x[has], at) <- lapply(regmatches(x[has], at), function(found) vapply(found, function(s) {
    n <- as.numeric(s)
    out <- ag_plain_numbers(format(n, digits = 15, scientific = FALSE))
    if (as.numeric(out) == n) out else ag_plain_numbers(format(n, digits = 17, scientific = FALSE))
  }, "", USE.NAMES = FALSE))
  x
}

#' The shared checks of an entry registered with hr_register(): its name,
#' description and calls. Returns the calls, unique.
#' @noRd
ag_check_entry <- function(kind, name, fn, description, calls) {
  if (!ag_is_string(name)) {
    ag_abort(sprintf("A %s's name must be a non-empty string.", kind), "gr_bad_setting")
  }
  if (!is.function(fn)) ag_abort(sprintf("A %s must be a function.", kind), "gr_bad_setting")
  if (!is.character(description) || length(description) != 1L || is.na(description)) {
    ag_abort("`description` must be one string.", "gr_bad_setting")
  }
  if (!is.null(calls) && (!is.character(calls) || anyNA(calls) || !all(nzchar(calls)))) {
    ag_abort("`calls` must be a character vector of call label stems.", "gr_bad_setting")
  }
  unique(calls %ag||% character(0))
}

#' The entry of one registered module of an agent kind, or an error of class
#' gr_unknown_method naming the registered ones.
#' @noRd
ag_entry <- function(slot, name, what) {
  reg <- ag_state[[slot]]
  if (!ag_is_string(name) || is.null(reg[[name]])) {
    ag_abort(sprintf("Unknown %s '%s'. Registered: %s.", what,
                     if (is.character(name) && length(name) == 1L) name else "<not a name>",
                     paste(sort(names(reg)), collapse = ", ")), "gr_unknown_method")
  }
  reg[[name]]
}

#' Tell the core about the agent layer's kinds, then register its built-in
#' modules. Run by .onLoad() after the core's own kinds.
#' @noRd
register_agent_layer <- function() {
  hr_register_kind("tool", registry = "tools",
                   get = function() ag_state$tools, set = register_agent_tool,
                   check = check_agent_tool,
                   # Read by exp_arm_hash(), which cannot see what this layer registers.
                   config_code = ag_config_code,
                   # Read by worker_state(), for all of this layer's registries.
                   workers = list(snapshot = ag_worker_snapshot, restore = ag_worker_restore))
  hr_register_kind("sandbox", registry = "sandboxes",
                   get = function() ag_state$sandboxes, set = register_agent_sandbox,
                   check = check_agent_sandbox)
  hr_register_kind("loop", registry = "loops",
                   get = function() ag_state$loops, set = register_agent_loop,
                   check = check_agent_loop)
  register_builtin_agent_modules()
  invisible(NULL)
}

#' This layer's registries, as a parallel worker needs them, and what puts them
#' in place there.
#' @noRd
ag_worker_snapshot <- function() {
  mget(c("tools", "sandboxes", "loops", "prompt_sets"), envir = ag_state, ifnotfound = list(NULL))
}

#' @noRd
ag_worker_restore <- function(values) {
  for (nm in names(values)) if (!is.null(values[[nm]])) assign(nm, values[[nm]], envir = ag_state)
  invisible(NULL)
}

#' The built-in modules of the agent layer.
#' @noRd
register_builtin_agent_modules <- function() {
  register_builtin_sandboxes()
  register_builtin_tools()
  register_builtin_loops()
  register_builtin_agent_cards()
  invisible(NULL)
}

#' The `set` of the tool kind. `fn` is a function of (args, ctx) that returns
#' an observation (ag_observation()); `tool` is its definition for the model,
#' from hr_tool(); `mutates` says whether it can change the workspace. Here and
#' in the two below `code` is the core's hash of `fn` and the values it reads,
#' NA for a built-in module.
#' @noRd
register_agent_tool <- function(name, fn, ..., description = "", calls = NULL, version = NULL,
                                contract = NA_character_, tool = NULL, mutates = FALSE,
                                example = NULL, check_ctx = NULL, code = NA_character_) {
  calls <- ag_check_entry("tool", name, fn, description, calls)
  if (...length()) {
    ag_abort(sprintf("A tool takes no setting named %s.", paste(names(list(...)), collapse = ", ")),
             "gr_bad_setting")
  }
  if (!inherits(tool, "hr_tool")) {
    ag_abort("A tool needs `tool`, its definition from hr_tool().", "gr_bad_setting")
  }
  if (!identical(tool$name, name)) {
    ag_abort(sprintf("The tool's definition is named '%s', not '%s'.", tool$name, name),
             "gr_bad_setting")
  }
  if (!is.logical(mutates) || length(mutates) != 1L || is.na(mutates)) {
    ag_abort("`mutates` must be TRUE or FALSE.", "gr_bad_setting")
  }
  if (!is.null(example) && !is.list(example)) {
    ag_abort("`example` must be a list of arguments, or NULL.", "gr_bad_setting")
  }
  # What a tool needs in its context for the example to run, beyond the
  # sandbox: a function of the check's sandbox returning a list.
  if (!is.null(check_ctx) && !is.function(check_ctx)) {
    ag_abort("`check_ctx` must be a function of the sandbox, or NULL.", "gr_bad_setting")
  }
  entry <- list(name = name, fn = fn, description = description, calls = calls,
                tool = tool, mutates = mutates, example = example, check_ctx = check_ctx,
                version = version, contract = if (is.null(contract)) NA_character_ else contract,
                code = code)
  reg <- ag_state$tools
  reg[[name]] <- entry
  ag_state$tools <- reg
  invisible(name)
}

#' The `set` of the sandbox kind. `fn` is a function of (repo, ...) that
#' prepares a sandbox and returns it (an object of class ag_sandbox).
#' `isolates` says whether it stops network use, and both writes and reads
#' outside the workspace, which a real-model run requires.
#' @noRd
register_agent_sandbox <- function(name, fn, ..., description = "", calls = NULL,
                                   version = NULL, contract = NA_character_,
                                   isolates = FALSE, code = NA_character_) {
  calls <- ag_check_entry("sandbox", name, fn, description, calls)
  if (...length()) {
    ag_abort(sprintf("A sandbox takes no setting named %s.",
                     paste(names(list(...)), collapse = ", ")), "gr_bad_setting")
  }
  if (!is.logical(isolates) || length(isolates) != 1L || is.na(isolates)) {
    ag_abort("`isolates` must be TRUE or FALSE.", "gr_bad_setting")
  }
  reg <- ag_state$sandboxes
  reg[[name]] <- list(name = name, fn = fn, description = description, calls = calls,
                      isolates = isolates, version = version,
                      contract = if (is.null(contract)) NA_character_ else contract,
                      code = code)
  ag_state$sandboxes <- reg
  invisible(name)
}

#' The `set` of the loop kind. `fn` is a function of (state, ctx) that runs
#' the loop on a prepared run and returns its result.
#' @noRd
register_agent_loop <- function(name, fn, ..., description = "", calls = NULL, version = NULL,
                                contract = NA_character_, code = NA_character_) {
  calls <- ag_check_entry("loop", name, fn, description, calls)
  if (...length()) {
    ag_abort(sprintf("A loop takes no setting named %s.", paste(names(list(...)), collapse = ", ")),
             "gr_bad_setting")
  }
  reg <- ag_state$loops
  reg[[name]] <- list(name = name, fn = fn, description = description, calls = calls,
                      version = version, contract = if (is.null(contract)) NA_character_
                                                    else contract, code = code)
  ag_state$loops <- reg
  invisible(name)
}
