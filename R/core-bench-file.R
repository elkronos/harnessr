# core-bench-file.R: a benchmark written to one JSON file and read back as
# the same benchmark.
#
# as_json() writes a benchmark's rows and drops the rest: the column types,
# the attributes hr_report() and hr_drift_check() read, and the traces
# hr_signals(), hr_effort_check() and hr_dialogue_summary() read. saveRDS()
# keeps all of it, but an RDS file is not safe to read from someone else, and
# no other language reads it. hr_bench_save() writes everything in the shared
# envelope (core-util-canonical.R), each column with its type, and
# hr_bench_read() rebuilds the benchmark from plain JSON with envelope_read()
# and trace_from_json(). It never calls readRDS().

#' The format name and the newest version this reader knows.
#' @noRd
.hr_bench_format <- "harnessr-bench"
.hr_bench_version <- 1L

#' The largest benchmark file hr_bench_save() writes and hr_bench_read()
#' reads: 256 MB. A benchmark file holds every run's trace twice (in the
#' run's own trace and folded into the benchmark's), so it is larger than
#' the 5 MB the small formats allow.
#' @noRd
.hr_bench_max_bytes <- 256 * 1024^2

#' The body fields of a benchmark file.
#' @noRd
.hr_bench_fields <- c("class", "attribute_order", "rows", "attributes", "trace", "traces")

#' Attribute names R gives a meaning on a data frame or list. A benchmark
#' never holds them, and setting one changes or breaks the object, so the
#' writer and the reader refuse them.
#' @noRd
.hr_bench_reserved_attrs <- c("dim", "dimnames", "levels", "tsp")

#' The column and value types a benchmark file holds.
#' @noRd
.hr_bench_atomic <- c("logical", "integer", "double", "character")

#' Save a benchmark to a file, and read it back
#'
#' `hr_bench_save()` writes an [hr_benchmark()] result to one JSON file with
#' everything it holds: the rows with the type of every column, the
#' attributes, the benchmark's trace and every run's trace.
#' `hr_bench_read()` reads the file back as an `hr_bench` that [hr_report()],
#' [hr_signals()], [hr_effort_check()], [hr_dialogue_summary()] and, as the
#' frozen benchmark, [hr_drift_check()] use as they use the original.
#' [as_json()] on a benchmark writes its rows only.
#'
#' The file is the shared envelope of harnessr's file formats, written as
#' canonical JSON: `format` (`"harnessr-bench"`), `hr_schema_version` (1),
#' `harnessr` (the package version that wrote it) and these fields:
#' \describe{
#'   \item{`class`}{The benchmark's class, `["hr_bench", "data.frame"]`.}
#'   \item{`attribute_order`}{The names of the benchmark's attributes in
#'     their order, `names`, `row.names` and `class` included.}
#'   \item{`rows`}{`n`, the number of rows; `row_names`, `null` for the
#'     usual 1 to `n`, else the row names as a typed value; and `columns`,
#'     one entry per column in order, each with `name`, `type` and
#'     `values`. `type` is `"logical"`, `"integer"`, `"double"`,
#'     `"character"` or `"factor"`, so a column of the `param.` settings
#'     comes back with the type it had. `NA` is `null` in every type. A
#'     double that is not a finite number is the string `"NaN"`, `"Inf"` or
#'     `"-Inf"`. A factor holds its codes as integers and its `levels`.}
#'   \item{`attributes`}{Every attribute but `names`, `row.names`, `class`,
#'     `trace` and `traces`, as entries of `name` and `value`. A value is
#'     typed as a column is, with `type`, `values` and, for a named vector
#'     or list, `names`; a list has `type` `"list"` and holds typed values; a
#'     data frame (the `arms` table) has `type` `"data.frame"` and the
#'     fields of `rows`; `NULL` has `type` `"null"`. R gives `dim`,
#'     `dimnames`, `levels` and `tsp` a meaning of their own, so neither
#'     function takes an attribute by those names.}
#'   \item{`trace`}{The benchmark's trace as one string: the JSON text
#'     [hr_trace_save()] writes for it, without indents. `null` when the
#'     benchmark has no trace.}
#'   \item{`traces`}{`names`, the run ids, and `values`, each run's trace as
#'     JSON text in the same way, in order.}
#' }
#' A trace is kept as text so that it reads back exactly as [hr_trace_read()]
#' reads the file [hr_trace_save()] writes, with its fields in their order.
#' Another program parses the string as a second JSON document. The traces
#' are read back with the reader behind [hr_trace_read()], so they are
#' records of class `c("hr_trace_saved", "gr_trace")`: nothing more
#' can be recorded on them, their `source` is the file's name (or
#' `"<text>"`), and they hold what [hr_trace_read()] would give for each
#' trace saved on its own. With `hr_options(mask_secrets = TRUE)` each trace
#' in the file is masked, as [hr_trace_save()] masks one, and records its
#' `masked` count; the rows and attributes are written as they are.
#'
#' Every other value in the benchmark comes back [identical()] to what was
#' saved: the columns with their types and `NA`s, the attributes in their
#' order, the row names. One exception: the file is canonical JSON, which
#' writes a CRLF line end inside a string as LF, so a string holding one
#' reads back with LF. A value the file has no type for, such as a date
#' column, a list column, a factor with a missing level or an attribute
#' that holds a function, is refused by `hr_bench_save()` with an error of
#' class `hr_bench_unsupported` that names it, and a string that is not
#' valid UTF-8 with class `hr_canonical_unsupported`, before anything is
#' written.
#'
#' `hr_bench_save()` writes to a temporary file beside `path` and renames it,
#' so the path holds the old file or all of the new one. It refuses, with
#' class `hr_file_too_large`, a file over 256 MB, the most `hr_bench_read()`
#' reads.
#'
#' `hr_bench_read()` reads JSON only, never an R serialisation, with the
#' checks every harnessr file reader makes. Each refusal has class
#' `hr_file_error` and one of these:
#' \describe{
#'   \item{`hr_file_unreadable`}{No such file, not UTF-8, or not JSON.}
#'   \item{`hr_file_rds`}{An RDS or RData file.}
#'   \item{`hr_file_url`}{A URL; only local files are read.}
#'   \item{`hr_file_too_large`}{Over 256 MB.}
#'   \item{`hr_file_wrong_format`}{Not a `"harnessr-bench"` file.}
#'   \item{`hr_file_newer`}{An `hr_schema_version` above 1, written by a
#'     newer harnessr.}
#'   \item{`hr_file_unknown_field`}{A field this format does not define, at
#'     the top level or inside `rows`, a column, a typed value or `traces`.
#'     Keep fields of your own under a top-level `extra` object, which the
#'     reader ignores.}
#'   \item{`hr_file_invalid`}{A field of the wrong type or length, or values
#'     that do not fit their column type.}
#' }
#' A trace in the file that is not a trace raises `gr_replay_unreadable`, as
#' in [hr_trace_read()].
#'
#' @param bench An `hr_bench` from [hr_benchmark()].
#' @param path The file to write. A missing directory is created.
#' @param x The path of a file `hr_bench_save()` wrote, or its JSON text.
#' @return `hr_bench_save()` returns `path`, invisibly. `hr_bench_read()`
#'   returns an `hr_bench`.
#' @seealso [hr_benchmark()], [hr_trace_read()], [hr_drift_check()],
#'   `vignette("sharing")`, section "Keeping a benchmark"
#' @family harness
#' @export
#' @examples
#' ref <- hr_reference(
#'   items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
#'   labels = c("Paris", "Lima", "N'Djamena", "Suva"),
#'   cluster = c("a", "a", "b", "b"), split = "test")
#' capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
#' cl <- hr_mock_client(function(messages, params) {
#'   capitals[[sub("Capital of ", "", messages[[1]]$content)]]
#' })
#' ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
#' bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
#'
#' f <- tempfile(fileext = ".json")
#' hr_bench_save(bench, f)
#' back <- hr_bench_read(f)
#' identical(back$correct, bench$correct)
#' identical(attr(back, "arms"), attr(bench, "arms"))
#' hr_trace_summary(attr(back, "trace"))[, c("calls", "tokens_in")]
hr_bench_save <- function(bench, path) {
  if (!inherits(bench, "hr_bench") || !is.data.frame(bench)) {
    gr_abort("`bench` must be an hr_benchmark() result.", class = "hr_bad_bench")
  }
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    gr_abort("`path` must be one file name.", class = "gr_bad_setting")
  }
  body <- bench_file_body(bench)
  dir <- dirname(path)
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  envelope_write(path, .hr_bench_format, .hr_bench_version, body,
                 max_bytes = .hr_bench_max_bytes)
}

#' @rdname hr_bench_save
#' @export
hr_bench_read <- function(x) {
  if (!is.character(x) || length(x) != 1L || is.na(x)) {
    file_refuse("`x` must be the path of a benchmark file or its JSON text.",
                "hr_file_unreadable")
  }
  label <- if (looks_like_json_text(utf8_raw(x))) "<text>" else basename(x)
  obj <- envelope_read(x, .hr_bench_format, .hr_bench_version, known = .hr_bench_fields,
                       max_bytes = .hr_bench_max_bytes)
  bench_from_file(obj, label)
}

# ---- writing ----------------------------------------------------------------

#' The body of a benchmark file: every field but the envelope's.
#' @noRd
bench_file_body <- function(bench) {
  at <- attributes(bench)
  c(bench_file_head(bench),
    list(trace = bench_trace_out(at[["trace"]], "attribute `trace`"),
         traces = bench_traces_out(at[["traces"]])))
}

#' A benchmark file's fields without the traces: the class, the attribute
#' order, the rows and the other attributes. The run store writes these and
#' keeps the traces as runs of their own.
#' @noRd
bench_file_head <- function(bench) {
  at <- attributes(bench)
  structural <- c("names", "row.names", "class", "trace", "traces")
  others <- setdiff(names(at), structural)
  reserved <- intersect(others, .hr_bench_reserved_attrs)
  if (length(reserved)) {
    bench_unsupported(sprintf("attribute `%s` is one R treats specially", reserved[[1]]))
  }
  list(
    class = I(as.character(class(bench))),
    attribute_order = I(names(at)),
    rows = bench_frame_out(bench, "the benchmark"),
    attributes = lapply(others, function(a) {
      list(name = a, value = bench_value_out(at[[a]], sprintf("attribute `%s`", a)))
    })
  )
}

#' A data frame's rows: the count, the row names when they are not 1 to n,
#' and each column with its type.
#' @noRd
bench_frame_out <- function(df, where) {
  n <- nrow(df)
  info <- .row_names_info(df, 0L)
  automatic <- is.integer(info) && length(info) == 2L && is.na(info[1L]) && info[2L] < 0L
  cols <- unclass(df)
  nms <- names(df)
  if (anyNA(nms) || anyDuplicated(nms)) {
    bench_unsupported(sprintf("%s has a column name that is missing or repeated", where))
  }
  list(
    n = n,
    row_names = if (automatic) NULL else bench_value_out(attr(df, "row.names"),
                                                         sprintf("the row names of %s", where)),
    columns = lapply(seq_along(cols), function(j) {
      c(list(name = nms[[j]]),
        bench_column_out(cols[[j]], sprintf("column `%s` of %s", nms[[j]], where)))
    })
  )
}

#' One column: its type and values, and a factor's levels.
#' @noRd
bench_column_out <- function(x, where) {
  if (is.factor(x)) {
    extra <- setdiff(names(attributes(x)), c("levels", "class"))
    if (!identical(class(x), "factor") || length(extra)) {
      bench_unsupported(sprintf("%s is a factor with other attributes", where))
    }
    lev <- levels(x)
    if (anyNA(lev) || anyDuplicated(lev)) {
      bench_unsupported(sprintf("%s is a factor with a missing or repeated level", where))
    }
    return(list(type = "factor", levels = I(as.character(lev)),
                values = I(as.integer(unclass(x)))))
  }
  type <- bench_atomic_type(x)
  if (is.na(type) || length(attributes(x))) {
    bench_unsupported(sprintf("%s is of class %s", where, paste(class(x), collapse = "/")))
  }
  list(type = type, values = bench_values_out(x, type))
}

#' The file's type name for an atomic vector, NA for anything else.
#' @noRd
bench_atomic_type <- function(x) {
  if (is.object(x) || !is.atomic(x) || is.null(x)) return(NA_character_)
  switch(typeof(x), logical = "logical", integer = "integer", double = "double",
         character = "character", NA_character_)
}

#' The values of an atomic vector as a JSON array. NA is null; a double that
#' is not finite is the string "NaN", "Inf" or "-Inf".
#' @noRd
bench_values_out <- function(x, type) {
  x <- as.vector(x)
  if (type == "double" && any(is.nan(x) | is.infinite(x))) {
    out <- as.list(x)
    odd <- which(is.nan(x) | is.infinite(x))
    out[odd] <- lapply(x[odd], function(v) if (is.nan(v)) "NaN" else if (v > 0) "Inf" else "-Inf")
    return(out)
  }
  I(x)
}

#' A value as the file types it: an atomic vector, a list of values, a data
#' frame or NULL. Anything else is refused.
#' @noRd
bench_value_out <- function(x, where) {
  if (is.null(x)) return(list(type = "null"))
  if (is.data.frame(x)) {
    if (!identical(class(x), "data.frame") ||
        length(setdiff(names(attributes(x)), c("names", "row.names", "class")))) {
      bench_unsupported(sprintf("%s is a data frame with another class or attributes", where))
    }
    return(c(list(type = "data.frame"), bench_frame_out(x, where)))
  }
  nms <- names(x)
  if (length(setdiff(names(attributes(x)), "names"))) {
    bench_unsupported(sprintf("%s is of class %s", where, paste(class(x), collapse = "/")))
  }
  if (!is.null(nms) && anyNA(nms)) bench_unsupported(sprintf("%s has a missing name", where))
  out <- if (is.list(x)) {
    list(type = "list",
         values = lapply(seq_along(x), function(i) bench_value_out(x[[i]], sprintf("%s[[%d]]", where, i))))
  } else {
    type <- bench_atomic_type(x)
    if (is.na(type)) bench_unsupported(sprintf("%s is of type %s", where, typeof(x)))
    list(type = type, values = bench_values_out(unname(x), type))
  }
  if (!is.null(nms)) out$names <- I(as.character(nms))
  out
}

#' A trace as the JSON text hr_trace_save() writes, without indents, held
#' in the file as one string. Kept as text, the trace reads back exactly as
#' hr_trace_read() reads the file hr_trace_save() writes, its fields in their
#' order, and the file is written many times faster than with each trace
#' spelled out as canonical JSON.
#' @noRd
bench_trace_out <- function(tr, where) {
  if (is.null(tr)) return(NULL)
  if (!inherits(tr, "gr_trace")) bench_unsupported(sprintf("%s is not a trace", where))
  out <- trace_save_list(tr)
  if (isTRUE(hr_options("mask_secrets"))) {
    out <- trace_save_mask(out)
  }
  as.character(as_json.default(out, pretty = FALSE))
}

#' The runs' traces, with their names.
#' @noRd
bench_traces_out <- function(traces) {
  if (is.null(traces)) return(NULL)
  if (!is.list(traces) || is.object(traces) ||
      length(setdiff(names(attributes(traces)), "names"))) {
    bench_unsupported("attribute `traces` is not a list of traces")
  }
  nms <- names(traces)
  if (!is.null(nms) && anyNA(nms)) bench_unsupported("attribute `traces` has a missing name")
  list(names = if (is.null(nms)) NULL else I(as.character(nms)),
       values = lapply(seq_along(traces), function(i) {
         bench_trace_out(traces[[i]], sprintf("attribute `traces`[[%d]]", i))
       }))
}

#' @noRd
bench_unsupported <- function(what) {
  gr_abort(sprintf(paste0("This benchmark cannot be saved: %s, which a benchmark file has no ",
                          "type for. Nothing was written."), what),
           class = "hr_bench_unsupported")
}

# ---- reading ----------------------------------------------------------------

#' A benchmark from a checked envelope. `label` is the `source` of the traces.
#' The run store passes the traces it rebuilt as `given`, a list of `trace`
#' and `traces`, in place of the file's JSON text.
#' @noRd
bench_from_file <- function(obj, label, given = NULL) {
  cls <- bench_strings(obj[["class"]], "class")
  if (!"hr_bench" %in% cls || !identical(cls[length(cls)], "data.frame")) {
    file_refuse("`class` must name hr_bench and end with data.frame.", "hr_file_invalid")
  }
  order <- bench_strings(obj[["attribute_order"]], "attribute_order")
  if (anyDuplicated(order) || !all(c("names", "row.names", "class") %in% order)) {
    file_refuse("`attribute_order` must name names, row.names and class, each once.",
                "hr_file_invalid")
  }
  frame <- bench_frame_in(obj[["rows"]], "rows")
  entries <- obj[["attributes"]] %||% list()
  if (!is.list(entries) || !is.null(names(entries))) {
    file_refuse("`attributes` must be an array.", "hr_file_invalid")
  }
  vals <- list()
  for (i in seq_along(entries)) {
    e <- bench_object(entries[[i]], c("name", "value"), sprintf("attributes[[%d]]", i))
    nm <- bench_strings(e[["name"]], sprintf("attributes[[%d]]$name", i), one = TRUE)
    if (nm %in% c("names", "row.names", "class", "trace", "traces",
                  .hr_bench_reserved_attrs, names(vals))) {
      file_refuse(sprintf("`attributes[[%d]]` names `%s`, which it may not hold.", i, nm),
                  "hr_file_invalid")
    }
    vals[nm] <- list(bench_value_in(e[["value"]], sprintf("attributes[[%d]]$value", i)))
  }
  if ("trace" %in% order) {
    vals["trace"] <- list(if (is.null(given)) bench_trace_in(obj[["trace"]], label) else given$trace)
  }
  if ("traces" %in% order) {
    vals["traces"] <- list(if (is.null(given)) bench_traces_in(obj[["traces"]], label)
                           else given$traces)
  }
  vals$names <- attr(frame, "names")
  # The stored form: c(NA, -n) for the usual 1 to n, which attr() would
  # expand.
  vals$row.names <- .row_names_info(frame, 0L)
  vals$class <- cls
  if (!setequal(order, names(vals))) {
    file_refuse("`attribute_order` does not match the attributes the file holds.",
                "hr_file_invalid")
  }
  out <- unclass(frame)
  attributes(out) <- vals[order]
  out
}

#' Check that `x` is a JSON object with no field outside `known`.
#' @noRd
bench_object <- function(x, known, where) {
  if (!is.list(x) || (length(x) && is.null(names(x)))) {
    file_refuse(sprintf("`%s` must be a JSON object.", where), "hr_file_invalid")
  }
  unknown <- setdiff(names(x), known)
  if (length(unknown)) {
    file_refuse(sprintf("`%s` has fields this format does not define: %s.", where,
                        paste0("`", unknown, "`", collapse = ", ")),
                "hr_file_unknown_field", fields = unknown)
  }
  x
}

#' An array of strings (or one string, with `one = TRUE`) as a character
#' vector.
#' @noRd
bench_strings <- function(x, where, one = FALSE) {
  ok <- is.list(x) && is.null(names(x)) &&
    all(vapply(x, function(v) is.character(v) && length(v) == 1L, logical(1)))
  if (one) ok <- is.character(x) && length(x) == 1L
  if (!ok) {
    file_refuse(sprintf("`%s` must be %s.", where, if (one) "one string" else "an array of strings"),
                "hr_file_invalid")
  }
  if (one) x else as.character(unlist(x, use.names = FALSE))
}

#' Rows from the file as a data frame with automatic or stored row names.
#' @noRd
bench_frame_in <- function(x, where, known = c("n", "row_names", "columns")) {
  x <- bench_object(x, known, where)
  n <- x[["n"]]
  if (!is.numeric(n) || length(n) != 1L || is.na(n) || n < 0 || n != round(n) ||
      n > .Machine$integer.max) {
    file_refuse(sprintf("`%s$n` must be a whole number.", where), "hr_file_invalid")
  }
  n <- as.integer(n)
  cols <- x[["columns"]] %||% list()
  if (!is.list(cols) || !is.null(names(cols))) {
    file_refuse(sprintf("`%s$columns` must be an array.", where), "hr_file_invalid")
  }
  out <- vector("list", length(cols))
  nms <- character(length(cols))
  for (j in seq_along(cols)) {
    w <- sprintf("%s$columns[[%d]]", where, j)
    col <- bench_object(cols[[j]], c("name", "type", "values", "levels"), w)
    nms[j] <- bench_strings(col[["name"]], paste0(w, "$name"), one = TRUE)
    out[[j]] <- bench_typed_in(col, w, column = TRUE)
    if (length(out[[j]]) != n) {
      file_refuse(sprintf("`%s` has %d values for %d rows.", w, length(out[[j]]), n),
                  "hr_file_invalid")
    }
  }
  if (anyDuplicated(nms)) {
    file_refuse(sprintf("`%s$columns` repeats a column name.", where), "hr_file_invalid")
  }
  rn <- if (is.null(x[["row_names"]])) {
    .set_row_names(n)
  } else {
    v <- bench_value_in(x[["row_names"]], paste0(where, "$row_names"))
    if (!(is.integer(v) || is.character(v)) || length(v) != n || !is.null(names(v)) ||
        anyNA(v) || anyDuplicated(v)) {
      file_refuse(sprintf("`%s$row_names` must be %d distinct integers or strings.", where, n),
                  "hr_file_invalid")
    }
    v
  }
  names(out) <- nms
  attr(out, "row.names") <- rn
  class(out) <- "data.frame"
  out
}

#' The values of a typed entry: an atomic type, or a factor when `column`.
#' @noRd
bench_typed_in <- function(x, where, column = FALSE) {
  type <- bench_strings(x[["type"]], paste0(where, "$type"), one = TRUE)
  vals <- x[["values"]] %||% list()
  if (!is.list(vals) || !is.null(names(vals))) {
    file_refuse(sprintf("`%s$values` must be an array.", where), "hr_file_invalid")
  }
  if (!is.null(x[["levels"]]) && !identical(type, "factor")) {
    file_refuse(sprintf("`%s` has `levels` but is not a factor.", where), "hr_file_invalid")
  }
  if (column && identical(type, "factor")) {
    lev <- bench_strings(x[["levels"]] %||% list(), paste0(where, "$levels"))
    if (anyDuplicated(lev) || anyNA(lev)) {
      file_refuse(sprintf("`%s$levels` must be distinct strings.", where), "hr_file_invalid")
    }
    codes <- bench_atomic_in(vals, "integer", where)
    if (any(!is.na(codes) & (codes < 1L | codes > length(lev)))) {
      file_refuse(sprintf("`%s` has a code outside its levels.", where), "hr_file_invalid")
    }
    return(structure(codes, levels = lev, class = "factor"))
  }
  if (!type %in% .hr_bench_atomic) {
    file_refuse(sprintf("`%s$type` must be one of %s.", where,
                        paste(c(.hr_bench_atomic, if (column) "factor"), collapse = ", ")),
                "hr_file_invalid")
  }
  bench_atomic_in(vals, type, where)
}

#' JSON values as an atomic vector of `type`.
#' @noRd
bench_atomic_in <- function(vals, type, where) {
  bad <- function() {
    file_refuse(sprintf("`%s$values` holds a value that is not %s.", where, type),
                "hr_file_invalid")
  }
  one <- function(v) length(v) == 1L && !is.list(v)
  switch(type,
    logical = vapply(vals, function(v) {
      if (is.null(v)) return(NA)
      if (!one(v) || !is.logical(v)) bad()
      v
    }, logical(1), USE.NAMES = FALSE),
    integer = vapply(vals, function(v) {
      if (is.null(v)) return(NA_integer_)
      if (!one(v) || !is.numeric(v) || v != round(v) || abs(v) > .Machine$integer.max) bad()
      as.integer(v)
    }, integer(1), USE.NAMES = FALSE),
    double = vapply(vals, function(v) {
      if (is.null(v)) return(NA_real_)
      if (one(v) && is.character(v)) {
        if (!v %in% c("NaN", "Inf", "-Inf")) bad()
        return(switch(v, "NaN" = NaN, "Inf" = Inf, "-Inf" = -Inf))
      }
      if (!one(v) || !is.numeric(v)) bad()
      as.double(v)
    }, numeric(1), USE.NAMES = FALSE),
    character = vapply(vals, function(v) {
      if (is.null(v)) return(NA_character_)
      if (!one(v) || !is.character(v)) bad()
      v
    }, character(1), USE.NAMES = FALSE))
}

#' A typed value back as the R value it was written from.
#' @noRd
bench_value_in <- function(x, where) {
  head <- bench_object(x, c("type", "values", "names", "n", "row_names", "columns"), where)
  type <- bench_strings(head[["type"]], paste0(where, "$type"), one = TRUE)
  allowed <- switch(type, null = "type", data.frame = c("type", "n", "row_names", "columns"),
                    c("type", "values", "names"))
  bench_object(x, allowed, where)
  if (type == "null") return(NULL)
  if (type == "data.frame") return(bench_frame_in(x[setdiff(names(x), "type")], where))
  out <- if (type == "list") {
    vals <- x[["values"]] %||% list()
    if (!is.list(vals) || !is.null(names(vals))) {
      file_refuse(sprintf("`%s$values` must be an array.", where), "hr_file_invalid")
    }
    lapply(seq_along(vals), function(i) bench_value_in(vals[[i]], sprintf("%s$values[[%d]]", where, i)))
  } else {
    bench_typed_in(x, where)
  }
  if (!is.null(x[["names"]])) {
    nms <- bench_strings(x[["names"]], paste0(where, "$names"))
    if (length(nms) != length(out)) {
      file_refuse(sprintf("`%s$names` has %d names for %d values.", where, length(nms),
                          length(out)), "hr_file_invalid")
    }
    names(out) <- nms
  }
  out
}

#' A trace from the file, read as hr_trace_read() reads its JSON text, or
#' NULL.
#' @noRd
bench_trace_in <- function(x, label) {
  if (is.null(x)) return(NULL)
  if (!is.character(x) || length(x) != 1L) {
    file_refuse("A trace in the file must be the JSON text of a trace, or null.",
                "hr_file_invalid")
  }
  trace_from_json(replay_read(structure(x, class = "json")), label)
}

#' The runs' traces, named as they were.
#' @noRd
bench_traces_in <- function(x, label) {
  if (is.null(x)) return(NULL)
  x <- bench_object(x, c("names", "values"), "traces")
  vals <- x[["values"]] %||% list()
  if (!is.list(vals) || !is.null(names(vals))) {
    file_refuse("`traces$values` must be an array.", "hr_file_invalid")
  }
  out <- lapply(vals, bench_trace_in, label = label)
  if (!is.null(x[["names"]])) {
    nms <- bench_strings(x[["names"]], "traces$names")
    if (length(nms) != length(out)) {
      file_refuse(sprintf("`traces$names` has %d names for %d traces.", length(nms), length(out)),
                  "hr_file_invalid")
    }
    names(out) <- nms
  }
  out
}
