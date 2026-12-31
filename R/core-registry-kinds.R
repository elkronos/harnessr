# core-registry-kinds.R: the core's own state, its registries, and the kinds
# of module it knows about.
#
# Core code keeps everything it needs here and reads nothing else. The
# document layer keeps its modules in an environment of its own
# (doc-modules.R) and tells the core about them through the hooks below: the
# kinds it brings, and what a parallel worker has to be handed to see the
# same modules as its parent.

hr_state <- new.env(parent = emptyenv())

# Bumped once per id made, so two ids made at the same moment differ (gr_new_id()).
hr_state$counter        <- 0L

# Registered models override the built-in ones, which .onLoad() puts in
# seed_models. Patterns guess limits for a model id in neither.
hr_state$models         <- list()

hr_state$model_patterns <- list()

hr_state$tokenizers     <- list()

hr_state$embed_cache    <- new.env(parent = emptyenv())

# What hr_options() has set; gr_defaults fills in the rest.
hr_state$options        <- list()

# The kinds of module a layer above the core has said it registers, by name.
hr_state$kinds          <- list()

# How to read, write and check each kind's registry, by kind: list(get, set,
# check). Kept apart from `kinds` because registry_table() turns every column
# into character, and a function column would break it.
hr_state$kind_access    <- list()

# The registered steps, by name: the registry of the core's own kind "step"
# (see register_core_kinds()).
hr_state$steps          <- list()
# The registered verifiers, by name: the registry of the core's own kind
# "verifier" (core-verify-verifier.R).
hr_state$verifiers      <- list()
# The registered context strategies, by name (core-context-strategy.R).
hr_state$context_strategies <- list()

# The built-in "lexical" embedder's function, kept by .onLoad(). hr_embed()
# runs it when the embedder registered as "lexical" fails on the fallback path.
hr_state$embed_fallback <- NULL

# Functions that say what a parallel worker needs from a layer above the core
# (see hr_register_worker_state()).
hr_state$worker_providers <- list()

# Kinds of object a layer above the core lets a run store hold, by name (see
# hr_register_store_kind()). The store's own kinds are .hr_store_kinds.
hr_state$store_kinds <- list()

#' Tell the core about a kind of module
#'
#' `hr_register_kind()` is how a layer above the core adds a kind of module,
#' such as the coding-agent layer's tools, sandboxes and loops. The modules
#' stay in the registries of the layer that registers the kind; the core
#' keeps the kind's name and the functions that reach its registry, so
#' [hr_register()] and [hr_modules()] work for it as for the core's own
#' kinds. Registering a kind again replaces what was kept for it.
#'
#' `get()` returns the kind's entries as a named list. `set(name, fn, ...,
#' description, calls, version, contract)` registers one module with the
#' layer's own checks and keeps `version` and `contract` on its entry. A `set`
#' with an argument named `code` is also given a hash of the module's code and
#' of the values it reads, to keep on the entry.
#' `check(name, client, path, input)` runs the kind's conformance check on
#' one module and returns an [hr_check_module()] report. Any of the three may
#' be `NULL`, and a kind without one cannot be used that way.
#'
#' @param name The kind, such as `"tool"`.
#' @param ... Anything else to keep with the kind, such as `registry`, the
#'   name of the registry its modules are kept in. `workers`, a list of two
#'   functions, says what a parallel worker needs to have the same modules:
#'   `snapshot()` returns it in the process that sends the work, and
#'   `restore(values)` puts it in place in the worker.
#' @param get,set,check Functions as described above, or `NULL`.
#' @return `name`, invisibly.
#' @seealso [hr_register()], [hr_modules()], [hr_check_module()],
#'   `vignette("extending")`, section "A kind of module of your own"
#' @family harness
#' @export
#' @examples
#' # Registers a kind for the rest of the session.
#' store <- new.env()
#' store$entries <- list()
#' hr_register_kind("demo", registry = "demos",
#'   get = function() store$entries,
#'   set = function(name, fn, ..., description = "", calls = NULL, version = NULL,
#'                  contract = NA_character_) {
#'     store$entries[[name]] <- list(name = name, fn = fn, description = description,
#'                                   calls = calls, version = version, contract = contract)
#'   })
#' hr_register("demo", "one", fn = identity, description = "the first")
#' hr_modules("demo")
hr_register_kind <- function(name, ..., get = NULL, set = NULL, check = NULL) {
  plain_args()
  if (!is_nonblank(name)) gr_abort("A kind's name must be a non-empty string.")
  if ((!is.null(get) && !is.function(get)) || (!is.null(set) && !is.function(set)) ||
      (!is.null(check) && !is.function(check))) {
    gr_abort("`get`, `set` and `check` must each be a function or NULL.")
  }
  refuse_repeats(list(...), "in `...`")
  kinds <- hr_state$kinds
  kinds[[name]] <- c(list(name = name), plain_values(list(...)))
  hr_state$kinds <- kinds
  access <- hr_state$kind_access
  access[[name]] <- list(get = get, set = set, check = check)
  hr_state$kind_access <- access
  invisible(name)
}

#' The registered kinds of module, by name, each with what it was registered with.
#' @noRd
hr_kinds <- function() hr_state$kinds

#' Say what a parallel worker needs from a layer above the core.
#'
#' A worker is a fresh process: it loads the package, whose .onLoad() puts
#' back the built-in modules and nothing a user registered since. `snapshot()`
#' runs in the process that sends a batch and returns what the worker needs,
#' and `restore(values)` runs in the worker with what it returned. Both should
#' be functions of the package itself, so a worker finds them in its own copy
#' of the namespace and they touch that copy's state.
#' @noRd
hr_register_worker_state <- function(name, snapshot, restore) {
  if (!is_nonblank(name)) gr_abort("A worker state provider needs a name.")
  if (!is.function(snapshot) || !is.function(restore)) {
    gr_abort("`snapshot` and `restore` must both be functions.")
  }
  providers <- hr_state$worker_providers
  providers[[name]] <- list(snapshot = snapshot, restore = restore)
  hr_state$worker_providers <- providers
  invisible(name)
}

#' Generic registry machinery.
#'
#' Every registry of modules (extractors, cleaners, segmenters, readers) uses
#' this, so a module someone else adds is handled as a built-in one is. `state` is the
#' environment the registry lives in: the core's own for models, the document
#' layer's own for its modules. It has no default, so a call that leaves it
#' out fails instead of filing a module where no one would look for it.
#'
#' A card describes the module that was there, so it goes with it: hr_register()
#' and hr_set_module_card() set the new one afterwards.
#' @noRd
registry_set <- function(slot, name, entry, state) {
  if (!is_nonblank(name)) gr_abort("Registry name must be a non-empty string.")
  reg <- state[[slot]]
  reg[[name]] <- entry
  state[[slot]] <- reg
  for (k in hr_state$kinds) {
    if (identical(k[["registry"]], slot) && !is.null(card_get(k$name, name))) card_set(k$name, name, NULL)
  }
  invisible(name)
}

#' One entry of a registry, or an error of class `gr_unknown_method` naming
#' the registered ones.
#'
#' With `state`, `slot` is the registry's slot in that environment. With
#' `state` left NULL, `slot` is a kind of module, such as "reader", and the
#' registry is read through the `get` its layer gave hr_register_kind(); a
#' kind no layer registered is an error of class `hr_unknown_kind`. With
#' `name` left out, the whole registry comes back, in the order its entries
#' were registered.
#' @noRd
registry_get <- function(slot, name, what = slot, state = NULL, expected_get = NULL) {
  reg <- if (is.null(state)) {
    getter <- kind_access(slot, "get")
    # A preview must check the getter before a replacement can run.
    if (!is.null(expected_get) && !identical(getter, expected_get)) {
      gr_abort("This preview needs the built-in registry.", class = "hr_preview_unsupported")
    }
    getter()
  } else state[[slot]]
  if (missing(name)) return(reg)
  if (!is_nonblank(name) || is.null(reg[[name]])) {
    gr_abort(sprintf("Unknown %s '%s'. Registered: %s.",
                     sub("s$", "", what), as_chr1(name, "<missing>"),
                     paste(sort(names(reg)), collapse = ", ")),
             class = "gr_unknown_method")
  }
  reg[[name]]
}

#' @noRd
registry_table <- function(slot, cols, state) {
  reg <- state[[slot]]
  if (!length(reg)) {
    empty <- as.data.frame(stats::setNames(
      rep(list(character(0)), length(cols) + 1L), c("name", cols)),
      stringsAsFactors = FALSE)
    return(empty)
  }
  rows <- lapply(names(reg), function(nm) {
    e <- reg[[nm]]
    vals <- lapply(cols, function(cl) as_chr1(e[[cl]], ""))
    stats::setNames(c(list(nm), vals), c("name", cols))
  })
  df <- do.call(rbind, lapply(rows, as.data.frame, stringsAsFactors = FALSE))
  df <- df[order(df$name), , drop = FALSE]
  # Drop row names. rbind() over one-row frames keeps the registry key as a row
  # name, so every printed table showed the name twice: once as a row label and
  # again in the `name` column.
  rownames(df) <- NULL
  df
}
