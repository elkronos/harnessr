# core-store-kinds.R: kinds of object a layer above the core, or another
# package, adds to the run store.
#
# The store's own kinds are fixed in .hr_store_kinds (core-store.R). A layer
# above the core tells the store about its own objects here, at load time,
# the way it tells the core about worker state with
# hr_register_worker_state(). The core keeps the functions it is given in
# hr_state$store_kinds and calls nothing else of that layer, so the document
# layer reaches the store only through this registration.

#' Let a run store hold objects of another class
#'
#' A run store holds the core's own objects: traces, benchmarks and the
#' records listed in [hr_store()]. `hr_register_store_kind()` adds a kind for
#' objects of another class, so [hr_store_put()] writes them, [hr_store_get()]
#' reads them back and [hr_store_objects()] lists them. It is for package
#' authors: call it from your package's `.onLoad()`, and call
#' [hr_unregister_store_kind()] from its `.onUnload()`, so the next load of
#' your package, and each `devtools::load_all()`, can register the kind again.
#' harnessr's document
#' layer registers two kinds this way when the package loads:
#' `"corpus_summary"` (the summary rows of a [gr_read_many()] result, runs
#' side) and `"label_sheet"` (a sheet from [gr_label_sheet()] or
#' [gr_read_labels()], heldout side).
#'
#' @section What the store writes:
#' `to_record(x)` turns the object into rows, a data frame, and the store
#' writes those rows to `objects/<name>/<uid>.json` with the type of every
#' column and attribute, so they read back [identical()]. The rest of the
#' object is not written. [hr_store_get()] reads the rows back and returns
#' `from_record(rows)`, or the rows themselves when `from_record` is `NULL`.
#' The uid, the hash check, the side check, the writer guard and the refusal
#' of key-shaped strings in a masked store work as for the store's own
#' records (see [hr_store_put()]). A function, an environment or another
#' value a file has no type for, anywhere in the rows, is refused with an
#' error of class `hr_store_unsupported`, and a `to_record()` that returns no
#' data frame with `hr_store_bad_record`.
#'
#' @section Which objects are of the kind:
#' An object is of the kind when it inherits from `class` and, if you give
#' `test`, `test(x)` returns `TRUE`. The store's own kinds are matched first,
#' then registered kinds in the order they were registered. Use `test` when
#' only some objects of the class are of the kind: label sheets are data
#' frames with a `label_kind` attribute. One kind holds each class, and the
#' label sheet kind holds `"data.frame"`, so give your objects a class of
#' their own.
#'
#' @section Refusals:
#' Each refusal is an error of class `hr_store_kind_exists`, and nothing is
#' registered: a `name` or a `class` already registered, a `name` of one of
#' the store's own kinds, and a `class` one of them uses. A store's own kind
#' cannot be replaced. A registration lasts until harnessr is unloaded or
#' [hr_unregister_store_kind()] removes it, whether or not the package that
#' made it is still loaded.
#'
#' @section Reading the kind back:
#' A store keeps only the rows. To list or read
#' objects of the kind, the session must have the kind registered: load the
#' package that registers it. Without it, [hr_store_get()] on such an object
#' and [hr_store_objects()] without `kind` stop with an error of class
#' `hr_store_unknown_kind` that says so. `hr_store_objects(kind = )` still
#' lists the kinds you name.
#'
#' @param class One class name. Objects that inherit from it are of the kind.
#' @param to_record A function of one object that returns its rows as a data
#'   frame.
#' @param from_record `NULL`, or a function of the rows that returns the
#'   object [hr_store_get()] gives back.
#' @param side `"runs"` for what a run produces, `"heldout"` for what a run
#'   is scored against. A store of the other side refuses the kind with an
#'   error of class `hr_store_wrong_side`.
#' @param name The kind's name: lowercase letters, digits and underscores,
#'   starting with a letter. It names the directory under `objects/` and the
#'   `kind` column of [hr_store_objects()].
#' @param test `NULL`, or a function of one object that returns `TRUE` when
#'   the object is of the kind.
#' @return `name`, invisibly.
#' @seealso [hr_store()], [hr_store_put()], [hr_store_get()],
#'   `vignette("extending")`, section "A kind of object in the run store"
#' @family store
#' @export
#' @examples
#' # In a package, the pair goes in zzz.R:
#' #   .onLoad <- function(libname, pkgname) {
#' #     harnessr::hr_register_store_kind("wordtally", to_record = function(x) x$rows,
#' #                                      side = "runs", name = "word_tally")
#' #   }
#' #   .onUnload <- function(libpath) harnessr::hr_unregister_store_kind("word_tally")
#' hr_register_store_kind(
#'   "wordtally",
#'   to_record = function(x) x$rows,
#'   from_record = function(rows) structure(list(rows = rows), class = "wordtally"),
#'   side = "runs", name = "word_tally")
#'
#' tally <- structure(list(rows = data.frame(word = c("revenue", "costs"), n = c(3L, 1L))),
#'                    class = "wordtally")
#' s <- hr_store(file.path(tempdir(), "store-kinds"))
#' uid <- hr_store_put(s, tally)
#' identical(hr_store_get(s, uid), tally)
#' hr_store_objects(s)[, c("kind", "uid")]
#'
#' # The store's own kinds cannot be replaced.
#' try(hr_register_store_kind("hr_reference", to_record = as.data.frame, name = "reference"))
#' hr_unregister_store_kind("word_tally")
#' unlink(s$path, recursive = TRUE)
hr_register_store_kind <- function(class, to_record, from_record = NULL,
                                   side = c("runs", "heldout"), name, test = NULL) {
  plain_args()
  if (!is.character(class) || length(class) != 1L || is.na(class) || !nzchar(class)) {
    gr_abort("`class` must be one class name.", class = "gr_bad_setting")
  }
  if (!is.function(to_record)) {
    gr_abort("`to_record` must be a function of one object.", class = "gr_bad_setting")
  }
  if (!is.null(from_record) && !is.function(from_record)) {
    gr_abort("`from_record` must be NULL or a function of the rows.", class = "gr_bad_setting")
  }
  if (!is.null(test) && !is.function(test)) {
    gr_abort("`test` must be NULL or a function of one object.", class = "gr_bad_setting")
  }
  side <- match.arg(side)
  if (missing(name) || !is.character(name) || length(name) != 1L || is.na(name) ||
      !grepl("^[a-z][a-z0-9_]*$", name)) {
    gr_abort(paste0("`name` must be one name of lowercase letters, digits and underscores, ",
                    "starting with a letter."), class = "gr_bad_setting")
  }
  own <- .hr_store_kinds
  if (name %in% names(own)) {
    gr_abort(sprintf("'%s' is one of the store's own kinds, which cannot be replaced.", name),
             class = "hr_store_kind_exists")
  }
  own_class <- vapply(own, function(k) k$class, character(1))
  if (class %in% own_class) {
    gr_abort(sprintf(paste0("Class %s is the store's own kind '%s', which cannot be replaced."),
                     class, names(own)[match(class, own_class)]),
             class = "hr_store_kind_exists")
  }
  reg <- hr_state$store_kinds
  if (name %in% names(reg)) {
    gr_abort(sprintf("A store kind named '%s' is already registered.", name),
             class = "hr_store_kind_exists")
  }
  reg_class <- vapply(reg, function(k) k$class, character(1))
  if (class %in% reg_class) {
    gr_abort(sprintf("Class %s is already registered as the store kind '%s'.", class,
                     names(reg)[match(class, reg_class)]),
             class = "hr_store_kind_exists")
  }
  reg[[name]] <- list(class = class, side = side, test = test, to_record = to_record,
                      from_record = from_record)
  hr_state$store_kinds <- reg
  invisible(name)
}

#' Remove a kind added with hr_register_store_kind()
#'
#' `hr_unregister_store_kind()` removes a kind [hr_register_store_kind()]
#' added, so the same name and class can be registered again. Call it from your package's `.onUnload()`,
#' with the name your `.onLoad()` registered: without it, the next load of
#' your package is refused with `hr_store_kind_exists`, since harnessr keeps
#' the registration after your package unloads. It leaves the files a store
#' holds as they are. Until the kind is registered again, [hr_store_get()] refuses
#' them and [hr_store_objects()] lists them only by naming other kinds in
#' `kind`.
#'
#' @param name The kind's name, as given to [hr_register_store_kind()]. A
#'   name of one of the store's own kinds is refused with an error of class
#'   `hr_store_kind_exists`, since those kinds cannot be removed.
#' @return `TRUE` when the kind was registered and is now removed, `FALSE`
#'   when no kind of that name was registered, invisibly. A second call
#'   returns `FALSE`, so `.onUnload()` needs no check first.
#' @seealso [hr_register_store_kind()], [hr_store_objects()],
#'   `vignette("extending")`, section "A kind of object in the run store"
#' @family store
#' @export
#' @examples
#' hr_register_store_kind("wordtally", to_record = function(x) x$rows,
#'                        side = "runs", name = "word_tally")
#' hr_unregister_store_kind("word_tally")
#' # The name is free again.
#' hr_register_store_kind("wordtally", to_record = function(x) x$rows,
#'                        side = "runs", name = "word_tally")
#' hr_unregister_store_kind("word_tally")
#' hr_unregister_store_kind("word_tally")
hr_unregister_store_kind <- function(name) {
  if (!is.character(name) || length(name) != 1L || is.na(name) || !nzchar(name)) {
    gr_abort("`name` must be one kind name.", class = "gr_bad_setting")
  }
  if (name %in% names(.hr_store_kinds)) {
    gr_abort(sprintf("'%s' is one of the store's own kinds, which cannot be removed.", name),
             class = "hr_store_kind_exists")
  }
  reg <- hr_state$store_kinds
  if (!name %in% names(reg)) return(invisible(FALSE))
  reg[[name]] <- NULL
  hr_state$store_kinds <- reg
  invisible(TRUE)
}

#' The error for a store directory of a kind no one registered.
#' @noRd
store_unknown_kind <- function(kind) {
  gr_abort(sprintf(paste0(
    "The store holds objects of kind '%s', which is not registered in this session. ",
    "If a package added the kind with hr_register_store_kind(), load that package. ",
    "If a newer harnessr wrote the store, update harnessr."), kind),
    class = "hr_store_unknown_kind")
}

#' The kinds a store holds: its own, then the registered ones in the order
#' they were registered. Each has `class` and `side`; a registered one also
#' `test`, `to_record` and `from_record`.
#' @noRd
store_kinds <- function() c(.hr_store_kinds, hr_state$store_kinds)

#' The registered kind `kind`, or NULL for one of the store's own kinds or
#' an unknown one.
#' @noRd
store_registered <- function(kind) {
  if (!is.character(kind) || length(kind) != 1L) return(NULL)
  hr_state$store_kinds[[kind]]
}

#' The body of a registered kind's file: its rows, typed.
#' @noRd
store_rows_body <- function(kind, x) {
  rows <- store_registered(kind)$to_record(x)
  if (!is.data.frame(rows)) {
    gr_abort(sprintf(paste0("The store kind '%s' turns an object into rows, and its `to_record()` ",
                            "returned no data frame. Nothing was written."), kind),
             class = "hr_store_bad_record")
  }
  list(rows = store_value_out(rows, sprintf("the %s rows", gsub("_", " ", kind))))
}

#' A registered kind's object from its file.
#' @noRd
store_rows_object <- function(obj, kind, where, path) {
  rows <- store_value_in(obj$rows, "rows")
  if (!is.data.frame(rows)) store_corrupt(where, "its rows are not a table", path)
  from <- store_registered(kind)$from_record
  if (is.null(from)) rows else from(rows)
}
