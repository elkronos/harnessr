# core-registry-card.R: module cards, what a module declares about itself,
# and the indicators read from a trace by them.
#
# A card says what a module is for, when it acts, what it may change, which
# typed events it records, which setting switches it and whether it is on
# by default. The conformance check holds a carded module to three rules
# (CONTRACT.md, 0.4), hr_check_card_events() checks that the events it
# declares are the ones it records, and hr_module_indicators() counts them
# in a run. A module with no card still conforms.

.hr_card_triggers <- c("always", "condition", "model", "person")
.hr_card_effects <- c("read_only", "changes_state")
.hr_card_scopes <- c("none", "parameters", "text", "selection")

#' A module card
#'
#' `hr_card()` describes a module in a fixed form: what it is for, when it
#' acts, what it may change, the typed events it records (see
#' [hr_trace_event()]) and the setting that switches it. Give one to
#' [hr_register()] as `card`; [hr_module_card()] reads it back, and
#' [hr_modules()] lists it. With a card, [hr_check_module()] adds three
#' rules: `card_events_known` (each event is a type [hr_trace_event()]
#' takes), `card_default_quiet` (a module on by default neither changes
#' requests nor makes extra calls) and `card_hidden_quiet` (a module that
#' reads hidden tests does not change requests).
#'
#' `changes_requests` and `extra_calls` compare with the package's
#' defaults: switching the module on changes the requests a run sends, or
#' makes model calls the defaults do not make. A module that is itself the
#' default changes neither.
#'
#' @param purpose What the module is for: one or two sentences.
#' @param trigger When it acts: `"always"`, `"condition"` (a condition the
#'   harness checks; say which in `trigger_detail`), `"model"` (the model
#'   asks for it, as a tool) or `"person"`.
#' @param effect `"read_only"`, or `"changes_state"` when it changes files,
#'   the workspace or the state a run keeps, such as its messages.
#' @param changes_requests Whether switching it on changes the requests a
#'   run sends, compared with the defaults.
#' @param extra_calls Whether switching it on makes model calls the
#'   defaults do not.
#' @param events The types of typed event it records, `character(0)` for
#'   none.
#' @param switch The setting that switches it, such as
#'   `"context.strategy"`, or `NA` for a module that is always on.
#' @param default `"on"` or `"off"`: whether it is on at the setting's
#'   default.
#' @param switch_values The values of the switch at which the module is on,
#'   when the plain rule does not say: a module is on when a `TRUE`/`FALSE`
#'   switch is `TRUE`, or when the switch's value names it. Give the values
#'   for a switch that names something else, such as a tool set, or `"*"`
#'   for any value that is not empty (`FALSE`, `NA` and `""` count as
#'   empty). `print()` of an [hr_config()] lists the modules that are on by
#'   this rule.
#' @param requires Other settings that must also be set, to `TRUE` or to a
#'   value that is not empty, for the module to be on: a tool offered only
#'   when one setting allows it and another says what it may do.
#' @param out_of_scope What it does not do, or `NA`.
#' @param trigger_detail The condition, for `trigger = "condition"`, or `NA`.
#' @param indicators Names of the numbers a reader of a run may look at to
#'   see it work, such as the fields of its events.
#' @param egress `"none"`, or the hosts it sends data to besides the model
#'   provider.
#' @param untrusted_input Whether it reads text from outside the harness,
#'   such as tool output or files, and acts on it or passes it to a model.
#' @param uses_hidden_tests Whether it reads a task's hidden tests or their
#'   results. Nothing a model reads may carry them.
#' @param optimizer_scope What an automated search may change in it:
#'   `"none"`, `"parameters"`, `"text"` or `"selection"`.
#' @param revalidate_on_model_change Whether a change of model calls for
#'   measuring it again.
#' @param evidence Why it is built this way and on by default or not: free
#'   text, or `NA`.
#' @return An object of class `hr_card`, a list of the fields above.
#' @seealso [hr_register()], [hr_module_card()], [hr_check_card_events()],
#'   [hr_module_indicators()], [hr_module_graph()] to draw the modules and
#'   which are on, [hr_config()] whose print lists them,
#'   `vignette("extending")`, section "Module cards"
#' @family harness
#' @export
#' @examples
#' card <- hr_card(
#'   purpose = "Replaces old tool results with stubs that keep their call id.",
#'   trigger = "condition", trigger_detail = "the messages pass the trigger share",
#'   effect = "changes_state", changes_requests = TRUE, extra_calls = FALSE,
#'   events = "compaction", switch = "context.strategy", default = "off")
#' card
hr_card <- function(purpose, trigger, effect, changes_requests, extra_calls, events, switch,
                    default, out_of_scope = NA_character_, trigger_detail = NA_character_,
                    indicators = character(0), egress = "none", untrusted_input = FALSE,
                    uses_hidden_tests = FALSE, optimizer_scope = "none",
                    revalidate_on_model_change = TRUE, evidence = NA_character_,
                    switch_values = character(0), requires = character(0)) {
  plain_args()
  bad <- function(msg) gr_abort(msg, class = c("hr_bad_card", "gr_bad_setting"))
  one_of <- function(x, nm, set) {
    if (!is.character(x) || length(x) != 1L || is.na(x) || !x %in% set) {
      bad(sprintf("`%s` must be one of %s.", nm, paste0("\"", set, "\"", collapse = ", ")))
    }
  }
  flag <- function(x, nm) {
    if (!is.logical(x) || length(x) != 1L || is.na(x)) bad(sprintf("`%s` must be TRUE or FALSE.", nm))
  }
  text_or_na <- function(x, nm) {
    if (length(x) != 1L || !(is.na(x) || (is.character(x) && nzchar(trimws(x))))) {
      bad(sprintf("`%s` must be one non-empty string, or NA.", nm))
    }
  }
  if (!is_nonblank(purpose)) bad("`purpose` must be one non-empty string.")
  one_of(trigger, "trigger", .hr_card_triggers)
  one_of(effect, "effect", .hr_card_effects)
  flag(changes_requests, "changes_requests")
  flag(extra_calls, "extra_calls")
  if (!is.character(events) || anyNA(events) || any(!nzchar(events))) {
    bad("`events` must be event type names, or character(0).")
  }
  text_or_na(switch, "switch")
  one_of(default, "default", c("on", "off"))
  text_or_na(out_of_scope, "out_of_scope")
  text_or_na(trigger_detail, "trigger_detail")
  if (identical(trigger, "condition") && is.na(trigger_detail)) {
    bad("A card with `trigger = \"condition\"` needs `trigger_detail`, the condition.")
  }
  if (!is.character(indicators) || anyNA(indicators)) bad("`indicators` must be names.")
  if (!is.character(egress) || !length(egress) || anyNA(egress) || any(!nzchar(egress)) ||
      ("none" %in% egress && length(egress) > 1L)) {
    bad("`egress` must be \"none\" or the hosts it sends data to.")
  }
  flag(untrusted_input, "untrusted_input")
  flag(uses_hidden_tests, "uses_hidden_tests")
  one_of(optimizer_scope, "optimizer_scope", .hr_card_scopes)
  flag(revalidate_on_model_change, "revalidate_on_model_change")
  text_or_na(evidence, "evidence")
  if (!is.character(switch_values) || anyNA(switch_values) || any(!nzchar(switch_values)) ||
      ("*" %in% switch_values && length(switch_values) > 1L)) {
    bad("`switch_values` must be values of the switch, \"*\" alone, or character(0).")
  }
  if (!is.character(requires) || anyNA(requires) || any(!nzchar(requires))) {
    bad("`requires` must be names of settings, or character(0).")
  }
  structure(list(
    purpose = mark_utf8(purpose), out_of_scope = as.character(out_of_scope),
    trigger = trigger, trigger_detail = as.character(trigger_detail), effect = effect,
    changes_requests = changes_requests, extra_calls = extra_calls,
    events = unique(as.character(events)), indicators = as.character(indicators),
    switch = as.character(switch), default = default, egress = as.character(egress),
    untrusted_input = untrusted_input, uses_hidden_tests = uses_hidden_tests,
    optimizer_scope = optimizer_scope, revalidate_on_model_change = revalidate_on_model_change,
    evidence = as.character(evidence), switch_values = unique(switch_values),
    requires = unique(requires)),
    class = "hr_card")
}

#' @export
print.hr_card <- function(x, ...) {
  yn <- function(v) if (isTRUE(v)) "yes" else "no"
  none <- function(v) if (!length(v) || all(is.na(v))) "none" else paste(v, collapse = ", ")
  cat("<hr_card>\n")
  cat(sprintf("  purpose:   %s\n", x$purpose))
  if (!is.na(x$out_of_scope)) cat(sprintf("  not for:   %s\n", x$out_of_scope))
  cat(sprintf("  acts:      %s%s\n", x$trigger,
              if (!is.na(x$trigger_detail)) paste0(" (", x$trigger_detail, ")") else ""))
  cat(sprintf("  switch:    %s, %s by default\n", if (is.na(x$switch)) "always on" else x$switch,
              x$default))
  cat(sprintf("  effect:    %s; against the defaults, changes requests: %s; extra calls: %s\n", x$effect,
              yn(x$changes_requests), yn(x$extra_calls)))
  cat(sprintf("  events:    %s\n", none(x$events)))
  if (length(x$indicators)) cat(sprintf("  watch:     %s\n", none(x$indicators)))
  cat(sprintf("  egress:    %s; untrusted input: %s; hidden tests: %s\n", none(x$egress),
              yn(x$untrusted_input), yn(x$uses_hidden_tests)))
  cat(sprintf("  optimiser: %s; measure again on a new model: %s\n", x$optimizer_scope,
              yn(x$revalidate_on_model_change)))
  if (!is.na(x$evidence)) cat(sprintf("  evidence:  %s\n", x$evidence))
  invisible(x)
}

#' Keep a module's card, or drop it when `card` is NULL.
#' @noRd
card_set <- function(kind, name, card) {
  cards <- hr_state$cards %||% list()
  per <- cards[[kind]] %||% list()
  per[name] <- list(card)
  if (is.null(card)) per[[name]] <- NULL
  cards[[kind]] <- per
  hr_state$cards <- cards
  invisible(NULL)
}

#' A module's card, or NULL.
#' @noRd
card_get <- function(kind, name) {
  if (!is.character(kind) || length(kind) != 1L || !is.character(name) || length(name) != 1L ||
      is.na(kind) || is.na(name)) return(NULL)
  (hr_state$cards %||% list())[[kind]][[name]]
}

#' The card of a registered module
#'
#' Reads back the card a module was registered with: what it is for, when it
#' acts, the setting that switches it and the typed events it records.
#' [hr_modules()] holds the same cards in its `card` column.
#'
#' @param kind The kind of module, such as `"context_strategy"`.
#' @param name The module's name.
#' @return Its [hr_card()], or `NULL` when it has none. A kind the package
#'   does not know is an error of class `hr_unknown_kind`, and a name not
#'   registered under it an error of class `gr_bad_setting`.
#' @seealso [hr_card()], [hr_modules()], [hr_module_graph()],
#'   [hr_module_indicators()],
#'   `vignette("observe")`, section "What did each module change?"
#' @family harness
#' @export
#' @examples
#' hr_module_card("context_strategy", "clear_tool_outputs")
#'
#' # The setting that switches it, its default and the events it records.
#' hr_module_card("context_strategy", "clear_tool_outputs")[c("switch", "default", "events")]
hr_module_card <- function(kind, name) {
  entries <- kind_access(kind, "get")()
  if (!is_nonblank(name) || !name %in% names(entries)) {
    gr_abort(sprintf("No %s named '%s' is registered.", kind, as_chr1(name, "?")),
             class = "gr_bad_setting")
  }
  card_get(kind, name)
}

#' Give a registered module a card
#'
#' `hr_set_module_card()` attaches a card to a module that is already
#' registered, or with `card = NULL` takes its card away. It is for modules
#' a layer registers through its own function rather than [hr_register()],
#' such as the coding agent's built-in tools; for a module you register
#' yourself, give `card` to [hr_register()]. Registering the module again
#' drops the card.
#'
#' @param kind The kind of module, such as `"tool"`.
#' @param name The module's name, registered under `kind`.
#' @param card An [hr_card()], or `NULL`.
#' @return `name`, invisibly. A kind the package does not know is an error
#'   of class `hr_unknown_kind`, and a name not registered under it an error
#'   of class `gr_bad_setting`.
#' @seealso [hr_card()], [hr_module_card()], [hr_register()],
#'   `vignette("extending")`, section "Module cards"
#' @family harness
#' @export
#' @examples
#' hr_register("step", "shout", fn = function(input, ctx) toupper(input),
#'             input = "answer", output = "state")
#' hr_set_module_card("step", "shout", hr_card(
#'   purpose = "Upper-cases the answer.", trigger = "always", effect = "read_only",
#'   changes_requests = FALSE, extra_calls = FALSE, events = character(0),
#'   switch = NA, default = "off"))
#' hr_module_card("step", "shout")$purpose
hr_set_module_card <- function(kind, name, card) {
  entries <- kind_access(kind, "get")()
  if (!is_nonblank(name) || !name %in% names(entries)) {
    gr_abort(sprintf("No %s named '%s' is registered.", kind, as_chr1(name, "?")),
             class = "gr_bad_setting")
  }
  if (!is.null(card) && !inherits(card, "hr_card")) {
    gr_abort("`card` must come from hr_card(), or be NULL.", class = "gr_bad_setting")
  }
  card_set(kind, name, card)
  invisible(name)
}

#' The rules a card adds to a conformance check: rows of rule, ok, detail.
#' @noRd
card_rules <- function(card) {
  unknown <- setdiff(card$events, names(.hr_event_fields))
  loud <- c(if (card$changes_requests) "changes requests", if (card$extra_calls) "makes extra calls")
  list(
    list(rule = "card_events_known", ok = !length(unknown),
         detail = if (length(unknown)) paste("not a type hr_trace_event() takes:",
                                             paste(unknown, collapse = ", ")) else ""),
    list(rule = "card_default_quiet", ok = !(identical(card$default, "on") && length(loud)),
         detail = if (identical(card$default, "on") && length(loud)) {
           paste("on by default, yet it", paste(loud, collapse = " and "))
         } else ""),
    list(rule = "card_hidden_quiet", ok = !(card$uses_hidden_tests && card$changes_requests),
         detail = if (card$uses_hidden_tests && card$changes_requests) {
           "it reads hidden tests and changes requests"
         } else ""))
}

#' Check that a module records the events its card declares
#'
#' Runs a module's work twice, through functions you give: once with the
#' module on and once with it off. Each returns a trace. Every event type the
#' card declares must be recorded in the first and in none of the second, so
#' a card cannot claim events the module does not record, and the module
#' cannot record them when it is off.
#'
#' @param kind,name The module, registered with a card (see [hr_card()]).
#' @param run_on,run_off Functions of no arguments that run the work with
#'   the module on and off, and return the trace it was recorded in.
#' @return A data frame with one row: `kind`, `name`, `events` (the card's
#'   types, comma-separated), `fired_on` and `fired_off` (how many of those
#'   events each run recorded), `missing_on` (types the run with the module
#'   on did not record), `present_off` (types the run with it off did
#'   record), and `ok`.
#' @seealso [hr_card()], [hr_check_module()],
#'   `vignette("extending")`, section "Module cards"
#' @family harness
#' @export
#' @examples
#' msgs <- list(
#'   list(role = "user", content = "Fix the bug."),
#'   list(role = "assistant", content = "",
#'        tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
#'   list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
#'   list(role = "assistant", content = "Found it."))
#' run <- function(strategy) function() {
#'   tr <- hr_trace()
#'   hr_context_apply(strategy, msgs, budget = 400, recent = 1, trace = tr)
#'   tr
#' }
#' hr_check_card_events("context_strategy", "clear_tool_outputs",
#'                      run("clear_tool_outputs"), run("none"))
hr_check_card_events <- function(kind, name, run_on, run_off) {
  card <- hr_module_card(kind, name)
  if (is.null(card)) {
    gr_abort(sprintf("The %s '%s' has no card to check.", kind, name), class = "gr_bad_setting")
  }
  if (!is.function(run_on) || !is.function(run_off)) {
    gr_abort("`run_on` and `run_off` must be functions of no arguments.",
             class = "gr_bad_setting")
  }
  count <- function(tr, what) {
    if (!inherits(tr, "gr_trace")) {
      gr_abort(sprintf("`%s` must return a trace from hr_trace().", what), class = "gr_bad_setting")
    }
    labels <- vapply(tr$steps %||% list(), function(s) as_chr1(s$label, ""), character(1))
    vapply(card$events, function(e) sum(labels == paste0("event.", e)), integer(1))
  }
  on <- count(run_on(), "run_on")
  off <- count(run_off(), "run_off")
  missing_on <- card$events[on == 0L]
  present_off <- card$events[off > 0L]
  data.frame(kind = kind, name = name, events = paste(card$events, collapse = ", "),
             fired_on = sum(on), fired_off = sum(off),
             missing_on = paste(missing_on, collapse = ", "),
             present_off = paste(present_off, collapse = ", "),
             ok = !length(missing_on) && !length(present_off), stringsAsFactors = FALSE)
}

#' Register the cards of the built-in context strategies, run by .onLoad().
#' @noRd
register_builtin_context_cards <- function() {
  sw <- "context.strategy"
  trig <- "the messages pass context.trigger_fraction of the context budget"
  ind <- c("tokens_before", "tokens_after", "changed", "tokens_changed")
  card_set("context_strategy", "none", hr_card(
    purpose = "Sends every message as it is, however long the history grows.",
    trigger = "always", effect = "read_only", changes_requests = TRUE, extra_calls = FALSE,
    events = character(0), switch = sw, default = "off",
    out_of_scope = "Keeping a long run within the context window.",
    revalidate_on_model_change = FALSE))
  card_set("context_strategy", "clear_tool_outputs", hr_card(
    purpose = paste("Replaces old tool results with stubs that keep their call id, so a",
                    "long run stays within its context budget."),
    trigger = "condition", trigger_detail = trig, effect = "changes_state",
    changes_requests = FALSE, extra_calls = FALSE, events = "compaction", indicators = ind,
    switch = sw, default = "on",
    out_of_scope = "Summarising what the cleared results said.",
    revalidate_on_model_change = FALSE,
    evidence = "The default context strategy of the coding agent."))
  card_set("context_strategy", "clear_then_summary", hr_card(
    purpose = paste("Clears old tool results, then folds the oldest messages into a summary",
                    "a model writes."),
    trigger = "condition", trigger_detail = trig, effect = "changes_state",
    changes_requests = TRUE, extra_calls = TRUE, events = "compaction", indicators = ind,
    switch = sw, default = "off", untrusted_input = TRUE))
  card_set("context_strategy", "state_snapshot", hr_card(
    purpose = paste("Clears tool results a later call made stale, then states the current",
                    "state of the work in one message."),
    trigger = "condition", trigger_detail = trig, effect = "changes_state",
    changes_requests = TRUE, extra_calls = FALSE, events = "compaction", indicators = ind,
    switch = sw, default = "off", revalidate_on_model_change = FALSE))
  card_set("context_strategy", "summary", hr_card(
    purpose = paste("A conversation's summary mode (condense = \"summary\" in hr_conversation()):",
                    "runs of old turns folded into summaries."),
    trigger = "condition", trigger_detail = "the conversation's history passes its budget",
    effect = "changes_state", changes_requests = TRUE, extra_calls = TRUE,
    events = character(0), switch = NA_character_, default = "off", untrusted_input = TRUE,
    out_of_scope = "Message lists of the coding agent; it serves conversations only."))
  invisible(NULL)
}

#' The cards of the built-in verifiers, run by .onLoad() after them.
#' @noRd
register_builtin_verifier_cards <- function() {
  card_set("verifier", "tests", hr_card(
    purpose = paste("Passes a candidate when a testthat run passes with at least one",
                    "expectation; the coding agent's gate."),
    trigger = "condition", trigger_detail = "the model finishes, or a repair round ends",
    effect = "read_only", changes_requests = FALSE, extra_calls = FALSE,
    events = character(0), switch = "verifier.kind", default = "on",
    indicators = c("status", "counts"), untrusted_input = TRUE, uses_hidden_tests = TRUE,
    revalidate_on_model_change = FALSE,
    evidence = "The default verifier; its verdict decides a coding run."))
  card_set("verifier", "quote", hr_card(
    purpose = "Passes a quote that appears, word for word, in its source text.",
    trigger = "always", effect = "read_only", changes_requests = FALSE, extra_calls = FALSE,
    events = character(0), switch = NA_character_, default = "off",
    untrusted_input = TRUE, revalidate_on_model_change = FALSE))
  card_set("verifier", "entailment", hr_card(
    purpose = paste("A model reads whether a passage supports a claim, backed by a verbatim",
                    "quote. Advisory."),
    trigger = "always", effect = "read_only", changes_requests = FALSE, extra_calls = TRUE,
    events = character(0), switch = NA_character_, default = "off",
    untrusted_input = TRUE))
  invisible(NULL)
}

#' The field of a typed event that names the module that recorded it.
#' @noRd
.hr_event_module_field <- c(compaction = "strategy", tool = "name", guard = "guard",
                            profile = "name")

#' What each carded module did in a run
#'
#' `hr_module_indicators()` reads a run's trace by the module cards (see
#' [hr_card()]): for every module with a card, how many of the events it
#' declares the run recorded, and where. An event counts for a module when
#' its type is one the card declares and, for a type that names the module
#' that recorded it, the name is the module's: a compaction by its
#' `strategy`, a tool call by its `name`, a guard by its `guard`, a profile
#' by its `name`. An event of another type counts for every module that
#' declares it. A carded module that never fired gets a row with `fires`
#' 0, so a module switched on that did nothing shows.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()].
#' @return A data frame with one row per carded module: `kind`, `name`,
#'   `fires` (the count of its events), `first_step` and `last_step` (the
#'   trace steps of the first and last, `NA` when none), and `tokens` and
#'   `usd`, the sums of those fields of its events, `NA` when no event
#'   carries them. They are read, never estimated.
#' @seealso [hr_card()], [hr_trace_events()], [hr_decisions()],
#'   [hr_module_graph()], [ag_diagnose()] which reports this for every run in
#'   a folder, [hr_trace_html()], and
#'   `vignette("observe")`, section "What did each module change?"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' msgs <- list(
#'   list(role = "user", content = "Fix the bug."),
#'   list(role = "assistant", content = "",
#'        tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
#'   list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
#'   list(role = "assistant", content = "Found it."))
#' invisible(hr_context_apply("clear_tool_outputs", msgs, budget = 400, recent = 1, trace = tr))
#' hr_module_indicators(tr)
hr_module_indicators <- function(trace) {
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace().", class = "gr_bad_setting")
  }
  cards <- hr_state$cards %||% list()
  rows <- list()
  steps <- trace$steps %||% list()
  ev <- lapply(seq_along(steps), function(i) {
    s <- steps[[i]]
    d <- if (is.list(s)) s$detail else NULL
    if (!is.list(d) || is.null(d[["event"]])) return(NULL)
    list(step = as_int1(s$step, i), type = as_chr1(d[["event"]], ""), detail = d)
  })
  ev <- Filter(Negate(is.null), ev)
  for (kind in names(cards)) {
    for (name in sort(names(cards[[kind]]), method = "radix")) {
      card <- cards[[kind]][[name]]
      mine <- Filter(function(e) {
        if (!e$type %in% card$events) return(FALSE)
        field <- .hr_event_module_field[e$type]
        is.na(field) || identical(as_chr1(e$detail[[field]], ""), name)
      }, ev)
      sum_field <- function(f) {
        v <- unlist(lapply(mine, function(e) {
          x <- e$detail[[f]]
          if (is.numeric(x) && length(x) == 1L) x else NULL
        }))
        if (length(v)) sum(v) else NA_real_
      }
      st <- vapply(mine, function(e) e$step, integer(1))
      rows[[length(rows) + 1L]] <- data.frame(
        kind = kind, name = name, fires = length(mine),
        first_step = if (length(st)) min(st) else NA_integer_,
        last_step = if (length(st)) max(st) else NA_integer_,
        tokens = sum_field("tokens"), usd = sum_field("usd"), stringsAsFactors = FALSE)
    }
  }
  if (!length(rows)) {
    return(data.frame(kind = character(0), name = character(0), fires = integer(0),
                      first_step = integer(0), last_step = integer(0), tokens = numeric(0),
                      usd = numeric(0), stringsAsFactors = FALSE))
  }
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

#' Whether a carded module is on under a configuration's values: NA for a
#' card with no switch, the card's default when the configuration has no
#' such setting. Otherwise the card's `switch_values` decide when given
#' ("*" for any value that is not empty or FALSE); without them a logical
#' switch is on when TRUE, and any other when its value names the module.
#' Every setting the card `requires` must be set as well.
#' @noRd
card_is_on <- function(card, name, values) {
  sw <- card$switch
  if (is.na(sw)) return(NA)
  if (identical(sw, "tools.catalog") && name %in% values[["tools.omit"]]) return(FALSE)
  if (!sw %in% names(values)) return(identical(card$default, "on"))
  for (r in card$requires %||% character(0)) {
    if (!card_value_set(values[[r]])) return(FALSE)
  }
  v <- values[[sw]]
  sv <- card$switch_values %||% character(0)
  if (identical(sv, "*")) return(card_value_set(v))
  if (length(sv)) return(any(as.character(unlist(v)) %in% sv))
  if (is.logical(v)) return(isTRUE(v))
  name %in% as.character(unlist(v))
}

#' Whether a setting's value is set: not NULL, empty, FALSE, NA or "".
#' @noRd
card_value_set <- function(v) {
  if (!length(v) || isFALSE(v)) return(FALSE)
  flat <- unlist(v)
  if (!length(flat)) return(FALSE)
  any(!is.na(flat) & nzchar(as.character(flat)) & !(is.logical(flat) & !flat %in% TRUE))
}

#' The carded modules a configuration switches on, as a data frame of
#' `kind` and `name`, in the registry's order. Modules with no switch are
#' left out: no setting turns them on or off.
#' @noRd
config_modules_on <- function(values) {
  m <- hr_modules()
  on <- vapply(seq_len(nrow(m)), function(i) {
    card <- m$card[[i]]
    !is.null(card) && isTRUE(card_is_on(card, m$name[i], values))
  }, logical(1))
  data.frame(kind = m$kind[on], name = m$name[on], stringsAsFactors = FALSE)
}
