# core-bench-arm.R: one configuration to compare, as hr_benchmark() runs it.
#
# An arm is a function of an item and a context. The context hands the arm the
# client, its own trace and the draw it is on, so the arm cannot reach a
# request that the benchmark does not count, limit or key by draw.

#' A configuration to compare in a benchmark
#'
#' An arm is one way of answering the items of a reference: a prompt, a
#' model, a reading recipe, a baseline that calls no model at all. It is a
#' function `run(item, ctx)` that returns the arm's output for one item,
#' which the benchmark's scorer then compares with the item's label.
#'
#' `ctx` is a list with
#' \describe{
#'   \item{`client`}{The client given to [hr_benchmark()].}
#'   \item{`trace`}{An [hr_trace()] of this run alone. Every request the arm
#'     makes must be recorded into it (`hr_call(..., trace = ctx$trace)`):
#'     it is how the benchmark counts the run's tokens, dollars and refusals,
#'     and how it holds the run to the benchmark's limits. It carries the
#'     run's draw index and the arm's name as its draw scope, so a stage
#'     called with `trace = ctx$trace` ([gr_read()], [gr_segment()],
#'     [answer_document()], [hr_judge()] and the like) sends every request at
#'     the run's draw without being given `draw_index`.}
#'   \item{`governor`}{The [hr_governor()] the run is held to: the
#'     benchmark's limits less what earlier runs used. It is already attached
#'     to `trace`.}
#'   \item{`draw_index`}{The run number, 1 to `runs`. Every request
#'     recorded in `ctx$trace` is sent at it unless the request names another
#'     draw index, so each run is its own draw: under an [hr_cache()] or a
#'     [hr_replay_client()] a request sent at one fixed draw index answers
#'     every run with the same stored reply, and the benchmark refuses such
#'     an arm.}
#'   \item{`call`}{A shortcut, `ctx$call(messages, ...)`, for
#'     `hr_call(ctx$client, messages, ..., trace = ctx$trace, draw_index =
#'     ctx$draw_index)`.}
#'   \item{`call_json`}{A structured call, `ctx$call_json(messages, schema,
#'     ...)`, sent as `call` sends one: with the benchmark's client, recorded
#'     in `ctx$trace`, held to its governor and at the run's draw. `schema` is
#'     a JSON schema (a list) the reply must meet, and `...` takes the other
#'     arguments of [hr_call()], such as `model`, `label` and
#'     `schema_name`. It returns the parsed reply, a list, when the request
#'     succeeded and the reply meets the schema. Otherwise it returns a failed
#'     [gr_result] (`ok = FALSE`): the request's own result when the request
#'     failed, or the reply's result with the reason in `error` when the reply
#'     does not meet the schema. An arm that returns that result is scored as
#'     an error.}
#'   \item{`judge`}{A judgement, `ctx$judge(candidates, ...)`, for
#'     `hr_judge(candidates, ctx$client, ..., trace = ctx$trace)`. `...` takes
#'     the other arguments of [hr_judge()] and must include `rubric`. The
#'     judge's requests go out at the run's draw, are held to the run's
#'     governor and are folded into `ctx$trace`, so their cost is in the
#'     run's `usd` once. It returns the `hr_judge` result.}
#'   \item{`note`}{A signal about this run, `ctx$note(name, value, refs =
#'     NULL)`, for `hr_signal(name, value, trace = ctx$trace, item_id =
#'     ctx$item_id, refs = refs)`. It sends no request. [hr_signals()] given
#'     the benchmark reads the notes back, with the arm, run and item of
#'     each.}
#'   \item{`left`, `add_trace`}{For requests sent outside `ctx`: `ctx$left()`
#'     says what the run may still use, and `ctx$add_trace(trace)` adds a trace
#'     of your own to the run's. See [hr_flow()].}
#'   \item{`item_id`, `arm`, `run`, `params`}{The item's id, the arm's name,
#'     the run number and the arm's `params`.}
#' }
#'
#' @param name The arm's name: one non-blank string, unique within a
#'   benchmark.
#' @param run A function of `(item, ctx)` returning the arm's output for one
#'   item: what the scorer is given (see [hr_scorer()]). `item` is the item's
#'   payload from [hr_reference()].
#' @param params A named list of the settings that make this arm what it is.
#'   They are recorded with the benchmark and reach `run` as `ctx$params`.
#' @param derived_from The name of the arm this one is built from (for an arm
#'   that reuses another's draws offline), or `NULL`.
#' @param version The arm's version, one string. Change it when the arm's
#'   behaviour changes, so results from before and after can be told apart.
#' @return An object of class `hr_arm`: a list of `name`, `run`, `params`,
#'   `derived_from`, `version` and `hash`, a SHA-256 hash of the other five
#'   that changes when the arm's code, settings or version do. The code is
#'   hashed as text, with the values it names where it would find them: in
#'   the environment it was made in (the workspace for an arm written at top
#'   level, or the function of yours that built it) and in the environments
#'   around that one, out to the workspace. A helper function of yours found
#'   that way is hashed the same way, with the values it reads in turn, and so
#'   is a function in `params` or in a plain list the code reads. A function
#'   inside an object with a class, such as a client, is hashed by its code
#'   alone, since what it keeps changes as it is used. An
#'   arm that reads a global prompt therefore has a new hash when that prompt
#'   changes, whether it reads it itself, through a helper, or from inside a
#'   function that built the arm, and the same arm has the same hash in
#'   every session and after [saveRDS()]. A function from a package is hashed
#'   by its code and the package's name, and what it reads inside the
#'   package is not followed. A name the code has already given a value of
#'   its own (an argument, a loop variable, a local variable) is not looked
#'   up; one it may read before that is. In a call such as `score(x)` only a
#'   function is looked up, as R does: one of yours named `score` counts even
#'   when the code also has a number of that name. That is told from the code:
#'   a local `score` that is given a number, text or a vector, or is used as
#'   one (`score + 1`), is passed over, and any other (`ctx$params$score`, or
#'   what a helper returns) is taken for the function the code calls. So when
#'   a helper returns a number and the code does not show that it is one,
#'   your function of that name is not seen: give the variable another name.
#'   A value the code assigns with `<<-` (a call counter, a log, a cache) is
#'   its state, not a setting, and is not hashed, whichever of the functions
#'   the arm reaches assigns it, so using a helper before the arm is built
#'   does not change the hash. Of an
#'   environment `s` that the code finds by name, the parts it reads as
#'   `s$prompt` or `s[["prompt"]]` are hashed, except those the arm's code
#'   also assigns, which are state too. A part that only other code changes,
#'   such as your runner, counts as a setting: give the environment a class to
#'   leave it out. Nothing in an environment is seen when the code uses it any
#'   other way (hands it whole to a function, or makes the name of a part as
#'   it runs), when it has a class, or when it sits in `params`, in a list or
#'   in another environment (`s$sub$prompt`). A value the code reaches some
#'   other way (with [get()], from a file, from an option) is not seen either:
#'   change `version` when such a value changes.
#' @seealso [hr_benchmark()], [hr_reference()], [hr_scorer()]
#' @family harness
#' @export
#' @examples
#' short <- hr_arm("short", function(item, ctx) {
#'   ctx$call(paste("Answer in one word:", item))$text
#' }, params = list(prompt = "one word"))
#' short
hr_arm <- function(name, run, params = list(), derived_from = NULL, version = "0.0.1") {
  if (!is_bench_string(name)) {
    gr_abort("`name` must be one non-blank string.", class = "hr_bad_arm")
  }
  # No default: an arm that answers nothing would be scored as a parse
  # failure on every run instead of being caught here.
  if (missing(run)) {
    gr_abort(sprintf("Arm '%s' needs `run`, a function of (item, ctx).", name),
             class = "hr_bad_arm")
  }
  if (!is.function(run)) {
    gr_abort(sprintf("`run` of arm '%s' must be a function of (item, ctx).", name),
             class = "hr_bad_arm")
  }
  # Two arguments, or dots that can take them: the benchmark calls run(item, ctx).
  args <- names(formals(run))
  if (!("..." %in% args) && length(args) < 2L) {
    gr_abort(sprintf("`run` of arm '%s' must take two arguments, (item, ctx).", name),
             class = "hr_bad_arm")
  }
  if (!is.list(params) || (length(params) && (is.null(names(params)) ||
                                               any(!nzchar(names(params)))))) {
    gr_abort(sprintf("`params` of arm '%s' must be a named list.", name), class = "hr_bad_arm")
  }
  if (inherits(derived_from, "hr_arm")) derived_from <- derived_from$name
  if (!is.null(derived_from) && !is_bench_string(derived_from)) {
    gr_abort(sprintf("`derived_from` of arm '%s' must be the name of another arm, or NULL.",
                     name), class = "hr_bad_arm")
  }
  if (identical(derived_from, name)) {
    gr_abort(sprintf("Arm '%s' cannot be derived from itself.", name), class = "hr_bad_arm")
  }
  if (!is_bench_string(version)) {
    gr_abort(sprintf("`version` of arm '%s' must be one non-blank string.", name),
             class = "hr_bad_arm")
  }
  arm <- list(name = name, run = run, params = params, derived_from = derived_from,
              version = version)
  arm$hash <- hr_hash(arm_parts(arm, values = TRUE))
  structure(arm, class = "hr_arm", shape = arm_shape(arm))
}

#' What an arm's hash is computed from: its fields, with `run` replaced by
#' its code and where that code runs.
#'
#' A closure made inside a function (an arm factory) has an unnamed
#' environment, and hashing it by address gave the same arm a new hash in
#' every session and refused an arm read back with readRDS(). So the code is
#' hashed as text, a named environment by its name, and an unnamed one or the
#' global environment by the values its code names there, which are what make
#' one closure from a factory, or one top-level arm reading a global prompt,
#' differ from another. The values are looked up as R would look them up
#' (see fp_lookup()), and a function among them is followed into what it
#' reads in turn, so a prompt read through a helper or from outside a
#' factory is part of the hash too. With `values = FALSE` those values are
#' left out: that is the arm's shape, which check_arms() compares.
#' @noRd
arm_parts <- function(arm, values = TRUE, locale_order = FALSE) {
  arm <- unclass(arm)[c("name", "run", "params", "derived_from", "version")]
  # What the code changes is looked for in both, for both.
  top <- list(arm$run, arm$params)
  arm$run <- fn_fingerprint(arm$run, values, follow = values, visited = fp_visit(top),
                            locale_order = locale_order)
  arm$params <- fingerprint_value(arm$params, locale_order, follow = values && !isTRUE(locale_order),
                                  visited = fp_visit(top))
  arm
}

#' The hash hr_arm() gave an arm before the names its function reads were
#' put in byte order and before its code was written without the locale:
#' the same parts, with those names in the order of the session's locale and
#' the code as deparse() writes it in this session. It differs from the
#' arm's hash when the names collate differently in the locale than by
#' bytes ("K" and "alpha" under en_US.UTF-8), when the code or a value
#' it reads holds a character that is not ASCII, or when a name that is only
#' local to the code (fp_reads()) had a value outside it. It is for a caller that
#' compares a stored hash and wants to accept one recorded by an earlier
#' version in the same locale.
#' @noRd
arm_hash_locale <- function(arm) {
  hr_hash(arm_parts(arm, values = TRUE, locale_order = TRUE))
}

#' A function as code plus where it runs, without any address.
#'
#' The values are those the code names, each taken from where R would find
#' it: the function's own environment or one around it, out to the global
#' environment (fp_lookup()). With `follow = TRUE` (what hr_arm() and
#' arm_config() use), a function found among the values is hashed with the
#' values its own code reads, and so on down, so a run function that calls a
#' helper closure holding a prompt differs from one whose helper holds
#' another prompt. A name that this function, or another the walk reaches,
#' assigns with `<<-` is left out: it is state the code keeps as it runs (a
#' counter, a log, a cache), and with it the hash would depend on whether the
#' function had been used yet.
#' `visited` is one environment for the whole walk (fp_visit()), holding every
#' function already followed: a function met again, through itself or through
#' another helper, is given by its code alone, so helpers that call each
#' other cost one visit each and not one per path. Names are visited in
#' sorted order, so which meeting is the first is the same every time.
#' The order is by bytes (fp_sort()), not the locale's, so the order is the
#' same under C and under en_US.UTF-8. `locale_order = TRUE` gives the
#' earlier, locale-ordered result (see arm_hash_locale()).
#' The code is deparsed from a copy with every character that is not ASCII
#' spelled out (fp_ascii_fn()), so the text is the same in every locale;
#' `locale_order = TRUE` deparses the function as it is, as before.
#' `depth` stops a chain longer than eight.
#' @noRd
fn_fingerprint <- function(f, values = FALSE, follow = FALSE, visited = NULL, depth = 0L,
                           locale_order = FALSE) {
  code <- deparse(if (isTRUE(locale_order)) f else fp_ascii_fn(f))
  env <- environment(f)
  if (is.null(env)) return(list(code = code, env = "<primitive>"))
  nm <- environmentName(env)
  # The global environment is named, but what an arm written at top level
  # reads from it (a prompt, a model name) is as much the arm as its code, so
  # its values are hashed as a factory's are. A package namespace or another
  # named environment is hashed by its name.
  global <- identical(env, globalenv())
  if (nzchar(nm) && !global) return(list(code = code, env = nm))
  if (!values) return(list(code = code, env = if (global) nm else "<closure>"))
  if (is.null(visited)) visited <- fp_visit(f)
  fields <- list()
  if (isTRUE(locale_order)) {
    used <- unique(c(fp_names(body(f)), unlist(lapply(formals(f), fp_names), use.names = FALSE)))
    used <- setdiff(used, c(names(formals(f)), fp_written(f), ""))
    used <- fp_sort(used, locale_order)
    found <- lapply(stats::setNames(used, used), fp_lookup, env = env)
    found <- found[!vapply(found, is.null, logical(1))]
  } else {
    reads <- fp_reads(f)
    fields <- reads$fields
    found <- fp_settings(f, reads, visited)
  }
  used <- names(found)
  visited$fns <- c(visited$fns, list(f))
  vals <- lapply(stats::setNames(used, used), function(v) {
    x <- found[[v]]$value
    if (follow && visited$parts && fp_plain_env(x)) {
      return(fp_env_value(x, fields[[v]], visited, depth + 1L))
    }
    # The earlier hash took a function inside a list by its code alone.
    fingerprint_value(x, locale_order, follow && (is.function(x) || !isTRUE(locale_order)),
                      visited, depth + 1L)
  })
  list(code = code,
       env = stats::setNames(vals, if (isTRUE(locale_order)) used else fp_mark_utf8(used)))
}

#' What one walk of fn_fingerprint() and fingerprint_value() keeps: `fns`, the
#' functions already followed, and `top`, all the code whose changes to a
#' value make it state. With `parts = FALSE` nothing in an environment is
#' hashed. That is for a step or a condition of a flow, which is hashed alone:
#' what it reads there may be written by another step, and with it a finished
#' step would run again.
#' @noRd
fp_visit <- function(top, parts = TRUE) {
  list2env(list(top = top, parts = parts, fns = list(), state = NULL), parent = emptyenv())
}

#' What the code of the walk changes (fp_state()), worked out once.
#' @noRd
fp_visit_state <- function(visited) {
  if (is.null(visited$state)) visited$state <- fp_state(visited$top)
  visited$state
}

#' The values a function reads from outside itself that are settings, by name
#' in byte order, each as fp_lookup() gives it. A name in a call is looked up
#' as a function, as R does; where the code reads the same name as a value too
#' and finds something else, the function is under the name with `()`.
#' @noRd
fp_settings <- function(f, reads, visited) {
  env <- environment(f)
  own <- fp_written(f)
  part <- fp_assigned(f)$part
  state <- fp_visit_state(visited)$vars
  is_state <- function(v, hit) {
    any(vapply(state, function(s) s$name == v && identical(s$env, hit$env), logical(1)))
  }
  found <- list()
  for (v in fp_sort(union(reads$names, reads$called))) {
    val <- if (v %in% reads$names) fp_lookup(v, env)
    fun <- if (v %in% reads$called) fp_lookup(v, env, "function")
    if (!is.null(val) && !is.null(fun) && identical(val$value, fun$value)) fun <- NULL
    # `s$n <<- 1` changes an environment `s`, not which one `s` is.
    by_part <- visited$parts && !is.null(val) && v %in% part && fp_plain_env(val$value)
    if (!is.null(val) && !is_state(v, val) && (by_part || !v %in% own)) found[[v]] <- val
    if (!is.null(fun) && !is_state(v, fun)) found[[if (is.null(val)) v else paste0(v, "()")]] <- fun
  }
  found
}

#' Strings that are valid UTF-8 but carry no encoding mark (read from a
#' script under LC_ALL=C), marked UTF-8. Without the mark hr_hash() reads
#' the bytes by the session's locale, and the same prompt or name hashed
#' differently under C. The bytes are not changed.
#' @noRd
fp_mark_utf8 <- function(x) {
  if (!is.character(x)) return(x)
  bare <- which(!is.na(x) & Encoding(x) == "unknown" & validUTF8(x) &
                  grepl("[^\001-\177]", x, useBytes = TRUE))
  if (length(bare)) Encoding(x)[bare] <- "UTF-8"
  x
}

#' Strings with every character that is not ASCII spelled out as its code
#' point, "<U+00E9>" for an e with an acute accent, so the result is plain
#' ASCII. deparse() writes such a character by the session's locale: as
#' itself under UTF-8, as "<U+00E9>" or "\303\251" under C, and it breaks
#' its lines by the width it sees. So the same code had one hash in an
#' interactive session and another under LC_ALL=C (cron, CI, a container).
#' A string that is valid UTF-8 and not marked latin1 is read as UTF-8
#' whatever its mark, as fp_sort() does; a latin1 one is converted; any
#' other is spelled byte by byte, "<e9>". A "<U+" already in a string has
#' its "<" spelled out, so no two strings come out the same. A string that
#' is all ASCII and holds no "<U+" is returned as it is.
#' @noRd
fp_ascii <- function(x) {
  hit <- which(!is.na(x) & (grepl("[^\001-\177]", x, useBytes = TRUE) |
                              grepl("<U+", x, fixed = TRUE, useBytes = TRUE)))
  for (i in hit) {
    s <- x[[i]]
    enc <- Encoding(s)
    if (enc == "latin1") s <- iconv(s, "latin1", "UTF-8")
    if (is.na(s)) s <- x[[i]]
    s <- gsub("<U+", "<U+003C>U+", s, fixed = TRUE, useBytes = TRUE)
    if (enc == "bytes" || !validUTF8(s)) {
      b <- as.integer(charToRaw(s))
      out <- sprintf("<%02x>", b)
      out[b < 128L] <- rawToChar(as.raw(b[b < 128L]), multiple = TRUE)
    } else {
      Encoding(s) <- "UTF-8"
      cp <- utf8ToInt(s)
      out <- character(length(cp))
      low <- cp < 128L
      out[low] <- rawToChar(as.raw(cp[low]), multiple = TRUE)
      out[!low] <- sprintf("<U+%04X>", cp[!low])
    }
    x[[i]] <- paste(out, collapse = "")
  }
  x
}

#' A function with the strings and names in its code passed through
#' fp_ascii(), for deparse() only: it is never called. The walk covers the
#' body, the defaults and names of the arguments, and a function or a
#' character vector placed in the code as a value. A function that needs no
#' change is returned as it is, so its text is what deparse() always gave.
#' @noRd
fp_ascii_fn <- function(f) {
  if (is.primitive(f)) return(f)
  walk <- function(e) {
    if (is.character(e)) {
      e[] <- fp_ascii(e)
      if (!is.null(names(e))) names(e) <- fp_ascii(names(e))
      return(e)
    }
    if (is.name(e)) {
      nm <- as.character(e)
      new <- fp_ascii(nm)
      return(if (identical(new, nm) || !nzchar(new)) e else as.name(new))
    }
    if (is.function(e)) return(fp_ascii_fn(e))
    if (is.call(e) || is.pairlist(e) || is.expression(e)) {
      for (i in seq_along(e)) {
        if (identical(e[[i]], quote(expr = )) || is.null(e[[i]])) next
        new <- walk(e[[i]])
        if (!identical(new, e[[i]])) e[[i]] <- new
      }
      nms <- names(e)
      if (!is.null(nms)) {
        new <- fp_ascii(nms)
        if (!identical(new, nms)) names(e) <- new
      }
    }
    e
  }
  fm <- walk(formals(f))
  bd <- body(f)
  if (!is.null(bd)) bd <- walk(bd)
  if (identical(fm, formals(f)) && identical(bd, body(f))) return(f)
  # An address for the environment would be in the text of a function placed
  # in code; the copy is deparsed, never run, so the global one will do.
  out <- tryCatch(as.function(c(as.list(fm), list(bd)), envir = globalenv()),
                  error = function(err) NULL)
  if (is.null(out)) f else out
}

#' Names in an order that does not depend on the session's locale: by the
#' bytes of their UTF-8 form. For names the C locale can sort, this is the
#' order sort() gives there. Plain sort() follows LC_COLLATE, which puts
#' "alpha" before "K" under en_US.UTF-8 and after it under C.
#' The key is the bytes themselves, written as hex. enc2utf8() alone is not
#' enough: under C it turns the bytes of a name that is not ASCII and has no
#' encoding mark into the text "<c3><a9>", which sorts before every letter.
#' So a name that is already valid UTF-8 and not marked latin1 is taken as
#' it is, and only the others are converted. `locale_order = TRUE` is the
#' plain sort, kept so the earlier hash can still be computed.
#' @noRd
fp_sort <- function(x, locale_order = FALSE) {
  x <- as.character(x)
  if (isTRUE(locale_order)) return(sort(x))
  if (!length(x)) return(x)
  u <- enc2utf8(x)
  keep <- validUTF8(x) & Encoding(x) != "latin1"
  u[keep] <- x[keep]
  key <- vapply(u, function(s) paste(sprintf("%02x", as.integer(charToRaw(s))), collapse = ""),
                character(1), USE.NAMES = FALSE)
  x[order(key, method = "radix")]
}

#' Where a function's code finds a name: the first of its own environment
#' and the ones around it that holds the name, as R's own lookup goes, out
#' to and including the global environment. The search stops at a package's
#' namespace or any other named environment: what a package or base R
#' defines is the installed code, not the arm's settings. With `mode =
#' "function"` what is not a function is passed over, as R does for the name
#' in a call. Returns `list(value = , env = )`, or NULL when the name is not
#' found on the way.
#' @noRd
fp_lookup <- function(v, env, mode = "any") {
  held <- function(e) {
    if (!exists(v, envir = e, inherits = FALSE)) return(FALSE)
    mode == "any" ||
      tryCatch(is.function(get(v, envir = e, inherits = FALSE)), error = function(err) FALSE)
  }
  e <- env
  repeat {
    global <- identical(e, globalenv())
    if (identical(e, emptyenv()) || (!global && nzchar(environmentName(e)))) return(NULL)
    if (held(e)) {
      return(list(value = tryCatch(get(v, envir = e, inherits = FALSE),
                                   error = function(err) "<unavailable>"), env = e))
    }
    if (global) return(NULL)
    e <- parent.env(e)
  }
}

#' The names a function assigns with `<<-`, in its body or in a default of
#' an argument: for `n <<- n + 1L` that is `n`, and for `log[[k]] <<- x`,
#' `memo$key <<- v` or `names(seen)[1] <<- "a"` the variable at the root of
#' the left side (`log`, `memo`, `seen`). `->>` is the same call once
#' parsed. A string on the left (`"n" <<- 1`) names a variable too. It takes no
#' account of where the variable is (fp_assigned() does).
#' @noRd
fp_written <- function(f) {
  root <- function(lhs) {
    while (is.call(lhs) && length(lhs) >= 2L) lhs <- lhs[[2L]]
    if (is.name(lhs)) return(as.character(lhs))
    if (is.character(lhs) && length(lhs) == 1L) return(lhs)
    character()
  }
  walk <- function(e) {
    if (is.call(e)) {
      own <- if (identical(e[[1L]], as.name("<<-")) && length(e) == 3L) root(e[[2L]])
      return(c(own, unlist(lapply(as.list(e), walk), use.names = FALSE)))
    }
    if (is.pairlist(e) || is.expression(e)) {
      return(unlist(lapply(as.list(e), walk), use.names = FALSE))
    }
    character()
  }
  unique(c(walk(body(f)), unlist(lapply(formals(f), walk), use.names = FALSE)))
}

#' Where the `<<-` assignments of a function go: `outer`, the variables that
#' are none of its own or of a function inside it, so that the assignment
#' reaches outside, and `part`, the names of which every such assignment
#' changes a part only (`s$n <<- 1`).
#' @noRd
fp_assigned <- function(f) {
  outer <- whole <- part <- character()
  # `around` are the variables of the functions around this point whose frames
  # `<<-` looks in, `here` those of the innermost, which it passes over.
  walk <- function(e, around, here) {
    if (is.pairlist(e) || is.expression(e)) lapply(as.list(e), walk, around, here)
    if (!is.call(e)) return(NULL)
    if (identical(e[[1L]], as.name("function"))) {
      around <- c(around, here)
      here <- c(names(e[[2L]]), fp_locals(e[[3L]]))
    } else if (identical(e[[1L]], as.name("<<-")) && length(e) == 3L) {
      to <- e[[2L]]
      while (is.call(to) && length(to) >= 2L) to <- to[[2L]]
      if (is.name(to) || is.character(to)) {
        to <- as.character(to)
        if (!to %in% around) outer <<- c(outer, to)
        if (is.call(e[[2L]])) part <<- c(part, to) else whole <<- c(whole, to)
      }
    }
    lapply(as.list(e), walk, around, here)
    NULL
  }
  here <- c(names(formals(f)), fp_locals(body(f)))
  walk(formals(f), character(), here)
  walk(body(f), character(), here)
  list(outer = unique(outer), part = setdiff(part, whole))
}

#' The variables the code of one function makes with `<-`, `=` or `for`,
#' leaving out those of the functions inside it.
#' @noRd
fp_locals <- function(e) {
  if (!is.call(e) || identical(e[[1L]], as.name("function"))) return(character())
  op <- if (is.name(e[[1L]])) as.character(e[[1L]]) else ""
  own <- if (op %in% c("<-", "=", "for") && length(e) > 2L && !is.call(e[[2L]])) as.character(e[[2L]])
  unique(c(own, unlist(lapply(as.list(e), fp_locals), use.names = FALSE)))
}

#' The names an expression reads, as all.names() gives them, but without the
#' name on the right of `$` or `@`: in `ctx$step_params$marks`, `marks` is a
#' field, not a variable, so a variable of that name in the function's
#' environment is not part of what the function reads. It takes no account of
#' what the code assigns, and is kept for the earlier hash (arm_hash_locale());
#' fp_reads() is what the hash uses now.
#' @noRd
fp_names <- function(e) {
  if (is.name(e)) return(as.character(e))
  if (is.call(e)) {
    head <- e[[1L]]
    if ((identical(head, as.name("$")) || identical(head, as.name("@"))) && length(e) == 3L) {
      return(c(as.character(head), fp_names(e[[2L]])))
    }
    return(unlist(lapply(as.list(e), fp_names), use.names = FALSE))
  }
  if (is.pairlist(e) || is.expression(e)) {
    return(unlist(lapply(as.list(e), fp_names), use.names = FALSE))
  }
  character()
}

#' The names a function reads from outside itself.
#'
#' A name is left out where the code has given it a value first: an argument
#' of the function or of one inside it, the variable of a `for` loop, or a
#' name assigned with `<-` or `=` on every way to that point. So a value left
#' in the workspace with the name of a local variable is not taken for one the
#' code reads. In doubt a name counts as read: `prompt <- paste(prompt, x)`
#' reads the outer `prompt`, and a name set in only one branch, in a loop
#' (which may not run) or in an argument of a call (which may never be looked
#' at) may still be read from outside later. The name on the right of `$` or
#' `@` is a field, and those of `pkg::name` are not looked up at all.
#'
#' The name in a call is another matter: R passes over a variable that is not
#' a function, so `score(w)` finds the outer score() while `score` holds a
#' number. It counts as read when the variable may hold something other than a
#' function (fp_callable()).
#'
#' Returns the `names` read as values and those `called`, and for each of the
#' first in `fields` the parts of it the code reads (`s$prompt`, `s[["prompt"]]`), in `written` those it assigns
#' (`s$n <- 1`). A part of NA means the code uses the whole value, or a part
#' whose name is made as it runs. This is for a value that is an environment
#' (fp_env_value()), which the code can change wherever it reaches it.
#'
#' `walk()` goes through the code in the order it runs. It takes the names
#' that have a value so far and returns those that have one afterwards.
#' @noRd
fp_reads <- function(f) {
  seen <- character()
  called <- character()
  fields <- list()
  written <- list()
  callable <- fp_callable(f)
  read <- function(v, known, part = NA_character_, write = FALSE) {
    if (!nzchar(v) || v %in% known) return(NULL)
    if (!v %in% seen) seen <<- c(seen, v)
    if (write) written[[v]] <<- union(written[[v]], part) else fields[[v]] <<- union(fields[[v]], part)
    NULL
  }
  # What a call calls.
  head_of <- function(e, known) {
    if (!is.name(e[[1L]])) return(walk(e[[1L]], known))
    v <- as.character(e[[1L]])
    if (!(v %in% known && v %in% callable)) called <<- union(called, v)
    NULL
  }
  # The part of a variable that `s$n` or `s[["n"]]` names, else NULL.
  part_of <- function(e) {
    if (!is.call(e) || length(e) != 3L || !is.name(e[[1L]]) || !is.name(e[[2L]])) return(NULL)
    op <- as.character(e[[1L]])
    k <- e[[3L]]
    if (op %in% c("$", "@") && (is.name(k) || is.character(k))) return(as.character(k))
    if (op == "[[" && is.character(k) && length(k) == 1L) k
  }
  # The left side of an assignment that changes a part of a variable.
  target <- function(e, known) {
    part <- part_of(e)
    if (!is.null(part)) {
      head_of(e, known)
      read(as.character(e[[2L]]), known, part, write = TRUE)
    } else if (is.call(e) && length(e) > 1L) {
      head_of(e, known)
      each(e, 3L, known)
      target(e[[2L]], known)
    } else {
      walk(e, known)
    }
  }
  # Calls that always look at their arguments, from left to right.
  strict <- c("(", "!", "[[", "==", "!=", "<", ">", "<=", ">=", "is.null", "length",
              "invisible", "suppressWarnings", "suppressMessages")
  is_def <- function(e) {
    is.call(e) && length(e) == 3L &&
      (identical(e[[1L]], as.name("<-")) || identical(e[[1L]], as.name("="))) &&
      (is.name(e[[2L]]) || is.character(e[[2L]])) &&
      is.call(e[[3L]]) && identical(e[[3L]][[1L]], as.name("function"))
  }
  leaves <- function(e) {
    if (!is.call(e) || !is.name(e[[1L]])) return(FALSE)
    op <- as.character(e[[1L]])
    op %in% c("stop", "return", "break", "next") ||
      (op == "{" && any(vapply(as.list(e)[-1L], leaves, logical(1))))
  }
  each <- function(e, from, known) {
    for (i in seq_along(e)) {
      # An empty argument, as in x[, 1], is nothing to look at.
      if (i >= from && !identical(e[[i]], quote(expr = ))) walk(e[[i]], known)
    }
    known
  }
  walk <- function(e, known) {
    if (is.name(e)) {
      read(as.character(e), known)
      return(known)
    }
    if (is.pairlist(e) || is.expression(e)) return(each(e, 1L, known))
    if (!is.call(e)) return(known)
    op <- if (is.name(e[[1L]])) as.character(e[[1L]]) else ""
    if (op %in% c("::", ":::")) return(known)
    head_of(e, known)
    n <- length(e)
    if (op == "function") {
      inner <- c(known, names(e[[2L]]))
      walk(e[[2L]], inner)
      walk(e[[3L]], inner)
      return(known)
    }
    if (op == "{") {
      for (i in seq_len(n)[-1L]) {
        # Functions defined one after another may call each other: none of
        # them can be called before the last one has its value.
        j <- i
        while (j <= n && is_def(e[[j]])) {
          known <- c(known, as.character(e[[j]][[2L]]))
          j <- j + 1L
        }
        known <- walk(e[[i]], known)
      }
      return(known)
    }
    if (op %in% c("<-", "=") && n == 3L) {
      to <- e[[2L]]
      plain <- is.name(to) || is.character(to)
      # A function may call itself by the name it is given.
      if (is_def(e)) known <- c(known, as.character(to))
      known <- walk(e[[3L]], known)
      # `x[i] <- v` reads the x there is before it makes its own.
      if (!plain) target(to, known)
      return(if (plain) union(known, as.character(to)) else known)
    }
    if (op == "<<-" && n == 3L) {
      known <- walk(e[[3L]], known)
      target(e[[2L]], known)
      return(known)
    }
    if (op == "for" && n == 4L) {
      known <- union(walk(e[[3L]], known), as.character(e[[2L]]))
      walk(e[[4L]], known)
      return(known)
    }
    if (op == "if" && n >= 3L) {
      known <- walk(e[[2L]], known)
      yes <- walk(e[[3L]], known)
      if (n == 3L) return(known)
      no <- walk(e[[4L]], known)
      # After a branch that stops or returns, only the other one goes on.
      if (leaves(e[[3L]])) return(no)
      return(if (leaves(e[[4L]])) yes else intersect(yes, no))
    }
    if (op %in% c("while", "&&", "||") && n == 3L) {
      known <- walk(e[[2L]], known)
      walk(e[[3L]], known)
      return(known)
    }
    part <- part_of(e)
    if (!is.null(part)) {
      read(as.character(e[[2L]]), known, part)
      return(known)
    }
    if (op %in% c("$", "@") && n == 3L) return(walk(e[[2L]], known))
    if (op %in% strict) {
      for (i in seq_len(n)[-1L]) {
        if (!identical(e[[i]], quote(expr = ))) known <- walk(e[[i]], known)
      }
      return(known)
    }
    each(e, 2L, known)
  }
  args <- names(formals(f))
  walk(formals(f), args)
  walk(body(f), args)
  list(names = seen, called = called[nzchar(called)], fields = fields, written = written)
}

#' The variables of a function, or of one inside it, that a call by their name
#' is taken to find: every one but those that hold something else at some
#' point. R passes over such a variable, so that call may find a function
#' outside.
#'
#' A variable holds something else when it is given a value that is surely no
#' function (fp_gives_data()), or is used as only data can be: in arithmetic,
#' with `[` or `$`, as a condition, in the arguments of its own call. NULL on
#' its own says nothing: it is what a variable holds until it is given its
#' function, and what an argument is when there is none. A value the code does
#' not tell the kind of (`ctx$params$ask`, what a helper returns) is taken for
#' a function, and so is one the code asks about with is.function(). Names are
#' not told apart by the function they are in.
#' @noRd
fp_callable <- function(f) {
  vars <- data <- tested <- character()
  # Each value given to a variable: its name, and the code of the value.
  given <- list()
  give <- function(to, value) {
    vars <<- c(vars, to)
    given <<- c(given, list(list(to = to, value = value)))
  }
  empty <- function(e) identical(e, quote(expr = ))
  is_data <- function(e) {
    # A name standing on its own is used as data here.
    if (is.name(e)) data <<- c(data, as.character(e))
  }
  arguments <- function(a) {
    for (v in names(a)) if (empty(a[[v]])) vars <<- c(vars, v) else give(v, a[[v]])
    scan(a)
  }
  scan <- function(e) {
    if (is.pairlist(e) || is.expression(e)) for (i in seq_along(e)) scan_at(e, i)
    if (!is.call(e)) return(NULL)
    op <- if (is.name(e[[1L]])) as.character(e[[1L]]) else ""
    n <- length(e)
    if (op %in% c("::", ":::")) return(NULL)
    if (op == "") scan(e[[1L]])
    if (op == "function") {
      arguments(e[[2L]])
      return(scan(e[[3L]]))
    }
    if (op %in% c("<-", "=", "<<-") && n == 3L) {
      to <- e[[2L]]
      if (!is.call(to)) {
        give(as.character(to), e[[3L]])
        return(scan(e[[3L]]))
      }
    }
    if (op == "for" && n == 4L) {
      over <- e[[3L]]
      # What is in a list, or in a part of one, may be functions.
      held <- fp_op(over) %in% c(.hr_fp_holders, "[", "rev", "unique", "rep")
      if (!held && fp_gives_data(over)) data <<- c(data, as.character(e[[2L]]))
      vars <<- c(vars, as.character(e[[2L]]))
      is_data(over)
      scan(over)
      return(scan(e[[4L]]))
    }
    if (n > 1L && op %in% c("if", "while", "$", "[[") && !empty(e[[2L]])) is_data(e[[2L]])
    if (op == "[[" || op %in% .hr_fp_takes_data) {
      for (i in seq_len(n)[-1L]) if (!empty(e[[i]])) is_data(e[[i]])
    }
    if (op == "is.function" && n == 2L && is.name(e[[2L]])) tested <<- c(tested, as.character(e[[2L]]))
    for (i in seq_len(n)[-1L]) if (identical(e[[i]], e[[1L]])) is_data(e[[i]])
    for (i in seq_len(n)[-1L]) if (!(op == "$" && i == 3L)) scan_at(e, i)
    NULL
  }
  # An empty argument is nothing to look at.
  scan_at <- function(e, i) if (!empty(e[[i]])) scan(e[[i]])
  arguments(formals(f))
  scan(body(f))
  # One variable given another has what that one has.
  repeat {
    more <- vapply(given, function(g) !g$to %in% data && fp_gives_data(g$value, data), logical(1))
    if (!any(more)) break
    data <- c(data, vapply(given[more], `[[`, "", "to"))
  }
  # One that is only ever NULL, or what its own call returned, had its
  # function from outside.
  to <- vapply(given, `[[`, "", "to")
  blank <- vapply(given, function(g) is.null(g$value) || identical(fp_op(g$value), g$to), logical(1))
  assigned <- setdiff(to[blank], c(to[!blank], names(formals(f)), fp_arguments(body(f))))
  setdiff(vars, setdiff(c(data, assigned), tested))
}

#' The names of the arguments of the functions written inside some code.
#' @noRd
fp_arguments <- function(e) {
  if (!is.call(e) && !is.pairlist(e)) return(character())
  own <- if (identical(fp_op(e), "function")) names(e[[2L]])
  c(own, unlist(lapply(as.list(e), fp_arguments), use.names = FALSE))
}

#' The name of what a call calls, or "" when it is not a call by a name.
#' @noRd
fp_op <- function(e) if (is.call(e) && is.name(e[[1L]])) as.character(e[[1L]]) else ""

#' Is what this code gives something other than a function, at least in one of
#' its branches? NULL, and code that does not show it, count as no. `data`
#' are the variables known to hold something else.
#' @noRd
fp_gives_data <- function(e, data = character()) {
  if (is.null(e)) return(FALSE)
  if (is.name(e)) return(as.character(e) %in% data)
  if (!is.call(e)) return(!is.function(e))
  op <- fp_op(e)
  if (op %in% c(.hr_fp_takes_data, .hr_fp_gives_data, .hr_fp_holders)) return(TRUE)
  n <- length(e)
  if (n < 2L) return(FALSE)
  at <- switch(op,
    "{" = n,
    "<-" = , "=" = , "<<-" = 3L,
    "if" = , "switch" = seq_len(n)[-(1:2)],
    "%||%" = 2:3,
    "(" = , invisible = , identity = , force = , suppressWarnings = , suppressMessages = , try = ,
    tryCatch = 2L)
  for (i in at) {
    # An empty branch of a switch() goes on to the next one.
    if (i <= n && !identical(e[[i]], quote(expr = )) && fp_gives_data(e[[i]], data)) return(TRUE)
  }
  FALSE
}

# Functions of base R that are of no use on a function, and give none.
.hr_fp_takes_data <- c(
  "+", "-", "*", "/", "^", "%%", "%/%", "%in%", ":", "!", "&", "|", "&&", "||",
  "==", "!=", "<", ">", "<=", ">=", "[",
  "sum", "prod", "mean", "max", "min", "range", "abs", "sqrt", "exp", "log", "round", "floor", "ceiling",
  "cumsum", "any", "all", "seq_len", "rep", "rev", "sort", "order", "unique",
  "paste", "paste0", "nchar", "toupper", "tolower", "trimws", "substr", "substring", "strsplit", "startsWith",
  "endsWith", "cat", "as.numeric", "as.double", "as.integer", "as.logical", "nzchar")

# Those that take anything and give no function.
.hr_fp_gives_data <- c(
  "numeric", "double", "integer", "character", "logical", "vector", "matrix", "data.frame", "seq", "seq_along",
  "length", "nrow", "ncol", "names", "class", "is.na", "isTRUE", "isFALSE", "is.null", "is.function", "is.character",
  "is.numeric", "identical", "inherits", "sprintf", "format", "sub", "gsub", "grepl", "vapply", "nlevels", "Sys.time",
  "new.env", "~")

# Those that give no function but may hold some.
.hr_fp_holders <- c("list", "c", "lapply", "sapply", "Map", "Filter", "unlist", "as.list")

#' Is `x` an environment that may hold settings: one with no class (a client,
#' a trace and a governor have one) and no name?
#' @noRd
fp_plain_env <- function(x) {
  is.environment(x) && !is.object(x) && !nzchar(environmentName(x))
}

#' An environment as the values of the `parts` of it that a function reads.
#' A part that code of the same walk assigns is state (a counter, a log), and
#' is left out as a name written with `<<-` is. Where that code uses the
#' environment as a whole (hands it to another function, or makes the name of
#' a part as it runs), what it changes cannot be told, so nothing in it is
#' hashed: the hash would depend on whether the arm had been used yet.
#' @noRd
fp_env_value <- function(x, parts, visited, depth) {
  for (use in fp_visit_state(visited)$envs) {
    if (identical(use$env, x)) parts <- if (!use$whole) setdiff(parts, use$written)
  }
  parts <- fp_sort(parts[!is.na(parts)])
  parts <- parts[vapply(parts, exists, logical(1), envir = x, inherits = FALSE)]
  if (!length(parts)) return("<environment>")
  vals <- lapply(parts, function(k) {
    v <- tryCatch(get(k, envir = x, inherits = FALSE), error = function(err) "<unavailable>")
    fingerprint_value(v, follow = TRUE, visited = visited, depth = depth)
  })
  list(env = "<environment>", parts = stats::setNames(vals, fp_mark_utf8(parts)))
}

#' What the code that can be reached from `top` changes as it runs. `top` is a
#' function, or a value with functions in it, and every function reached from
#' there is read once. Unlike the hash, this looks into an object with a class
#' too, since a function in it may write what a setting's code reads.
#'
#' `vars` are the variables assigned with `<<-`, each as its `name` and the
#' `env` it is in: closures from one factory share them, so a value that one
#' of them writes is no setting of another. `envs` are the plain environments
#' reached by a name, with what is done to each: `whole` (is it used other
#' than by its named parts?) and `written` (the parts assigned).
#' @noRd
fp_state <- function(top) {
  fns <- list()
  envs <- list()
  vars <- list()
  note <- function(env, read, written) {
    i <- which(vapply(envs, function(u) identical(u$env, env), logical(1)))
    if (!length(i)) {
      i <- length(envs) + 1L
      envs[[i]] <<- list(env = env, whole = FALSE, written = character())
    }
    envs[[i]]$whole <<- envs[[i]]$whole || anyNA(c(read, written))
    envs[[i]]$written <<- union(envs[[i]]$written, written)
  }
  visit <- function(x) {
    if (is.list(x)) {
      for (el in unclass(x)) if (is.list(el) || is.function(el)) visit(el)
      return(NULL)
    }
    if (!is.function(x) || any(vapply(fns, identical, logical(1), x))) return(NULL)
    fns <<- c(fns, list(x))
    env <- environment(x)
    if (is.null(env) || (nzchar(environmentName(env)) && !identical(env, globalenv()))) return(NULL)
    assigned <- fp_assigned(x)
    for (v in assigned$outer) {
      hit <- fp_lookup(v, env)
      # `s$n <<- 1` changes an environment `s`, not which one `s` is.
      if (v %in% assigned$part && fp_plain_env(hit$value)) next
      # Where there is none yet, `<<-` makes it in the workspace.
      vars <<- c(vars, list(list(name = v, env = if (is.null(hit)) globalenv() else hit$env)))
    }
    reads <- fp_reads(x)
    for (v in reads$called) visit(fp_lookup(v, env, "function")$value)
    for (v in reads$names) {
      hit <- fp_lookup(v, env)$value
      if (fp_plain_env(hit)) {
        note(hit, reads$fields[[v]], reads$written[[v]])
        for (k in reads$fields[[v]]) {
          if (!is.na(k)) visit(tryCatch(get0(k, envir = hit, inherits = FALSE), error = function(e) NULL))
        }
      } else {
        visit(hit)
      }
    }
    NULL
  }
  visit(top)
  list(vars = vars, envs = envs)
}

#' A value with every function in it as fn_fingerprint() gives it, so the
#' hash of the value holds no address. With `follow = TRUE` a function, also
#' one in a plain list at any depth, is given with the values its code reads,
#' as fn_fingerprint() follows a helper: two closures from one factory differ.
#' `visited` and `depth` are those of that walk. A function inside a list
#' with a class is given by its code alone: such a list is an object with a
#' state of its own (a client's counters), which changes as it runs.
#' Strings and the names of a list's elements go through fp_mark_utf8(), so
#' they hash alike in every locale. `locale_order = TRUE` leaves strings and
#' code as they were hashed before (see arm_hash_locale()).
#' @noRd
fingerprint_value <- function(x, locale_order = FALSE, follow = FALSE, visited = NULL, depth = 0L) {
  if (follow && is.null(visited)) visited <- fp_visit(x)
  if (is.function(x)) {
    follow <- follow && depth <= 8L && !any(vapply(visited$fns, identical, logical(1), x))
    return(fn_fingerprint(x, values = follow, follow = follow, visited = visited, depth = depth,
                          locale_order = locale_order))
  }
  if (is.environment(x)) return("<environment>")
  if (is.list(x) && length(x)) {
    cls <- class(x)
    follow <- follow && !is.object(x)
    x <- lapply(unclass(x), fingerprint_value, locale_order = locale_order, follow = follow,
                visited = visited, depth = depth)
    if (!isTRUE(locale_order) && !is.null(names(x))) names(x) <- fp_mark_utf8(names(x))
    class(x) <- cls
  } else if (is.character(x) && !isTRUE(locale_order)) {
    x <- fp_mark_utf8(x)
  }
  x
}

#' The hash check_arms() compares: the arm's fields and its recorded hash,
#' with `run` as code and environment name only, so it is the same after
#' saveRDS() and in another session, and changes when a field is replaced.
#' @noRd
arm_shape <- function(arm) {
  hr_hash(list(parts = arm_parts(arm, values = FALSE), hash = arm[["hash"]]))
}

#' @export
print.hr_arm <- function(x, ...) {
  cat(sprintf("<hr_arm %s> version %s\n", x$name, x$version))
  if (!is.null(x$derived_from)) cat(sprintf("  derived from: %s\n", x$derived_from))
  if (length(x$params)) {
    vals <- vapply(x$params, function(v) {
      if (is.atomic(v) && length(v) == 1L) as.character(v) else sprintf("<%s>", class(v)[1])
    }, character(1))
    cat("  params:", paste(sprintf("%s = %s", names(x$params), vals), collapse = ", "), "\n")
  }
  cat(sprintf("  hash: %s\n", substr(x$hash, 1, 12)))
  invisible(x)
}

#' One non-blank string.
#' @noRd
is_bench_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
}

#' The arms given to hr_benchmark(), as a list of hr_arm with unique names.
#' @noRd
check_arms <- function(arms) {
  if (inherits(arms, "hr_arm")) arms <- list(arms)
  if (!is.list(arms) || !length(arms) ||
      !all(vapply(arms, inherits, logical(1), what = "hr_arm"))) {
    gr_abort("`arms` must be an hr_arm() or a list of them.", class = "hr_bad_arm")
  }
  nms <- vapply(arms, function(a) a$name, character(1))
  dup <- unique(nms[duplicated(nms)])
  if (length(dup)) {
    gr_abort(sprintf("Arm names must be unique; repeated: %s.", paste(dup, collapse = ", ")),
             class = "hr_bad_arm")
  }
  # An arm whose hash no longer matches was changed with `$<-` after it was
  # built, and its recorded hash would describe code that did not run.
  for (a in arms) {
    if (!identical(attr(a, "shape", exact = TRUE), arm_shape(a))) {
      gr_abort(sprintf("Arm '%s' was changed after hr_arm() built it; build it again.", a$name),
               class = "hr_bad_arm")
    }
  }
  # An arm derived from one that is not in this benchmark cannot have its
  # draws checked against that arm here.
  for (a in arms) {
    if (!is.null(a$derived_from) && !a$derived_from %in% nms) {
      gr_warn(sprintf("Arm '%s' is derived from '%s', which is not in this benchmark.",
                      a$name, a$derived_from), class = "hr_unknown_parent_arm")
    }
  }
  stats::setNames(arms, nms)
}
