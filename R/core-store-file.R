# core-store-file.R: the files of a run store, how they are hashed, written
# and read back, the typed form of an R object in them, and the writer guard.
#
# A store is a directory of JSON files (hr_store()). Every file is written
# once, under a temporary name and renamed, and its name is its uid: the
# SHA-256 of its own canonical JSON without `uid`, `stored_utc` and the
# package version (store_unhashed() names the fields each type leaves out).
# Every reader computes the hash again, so a changed byte is found
# (hr_store_corrupt). There is no index file and no lock: two processes
# that write the same uid write the same content, and a reader never sees a
# file before its rename.

#' The format names and the newest version this reader knows.
#' @noRd
.hr_store_format <- "harnessr-store"
#' @noRd
.hr_store_object_format <- "harnessr-store-object"
#' @noRd
.hr_store_version <- 1L

#' The largest file of each kind a store writes and reads. A run header holds
#' counters and settings; its steps, a benchmark and an object can hold every
#' prompt and reply in full.
#' @noRd
.hr_store_max_bytes <- c(store = 5 * 1024^2, run = 5 * 1024^2, steps = 256 * 1024^2,
                         bench = 256 * 1024^2, object = 64 * 1024^2)

#' The fields every store file carries beside the envelope.
#' @noRd
.hr_store_common <- c("uid", "kind", "stored_utc", "content", "mask", "masked", "name", "tags")

#' The body fields of each file type, beside the common ones.
#' @noRd
.hr_store_fields <- list(
  run = c("replayable", "parent_uid", "supersedes", "run_id", "started_utc", "n_steps",
          "steps_sha256", "trace"),
  steps = c("n_steps", "steps", "steps_sha256"),
  bench = c("class", "attribute_order", "rows", "attributes", "container", "children",
            "child_uids"),
  object = c("value", "portable", "portable_sha256", "rubric_sha256", "locked", "locked_at",
             "rows")
)

#' Fields no file's hash covers: the time of the write, the package version
#' and the uid itself. A run header's `steps_sha256` is hashed, so a run's uid
#' covers its steps.
#' @noRd
.hr_store_unhashed <- c("uid", "stored_utc", "harnessr")

#' Fields one file type's hash also leaves out: a steps file's own hash, and a
#' benchmark's child uids, which are made from the benchmark's uid.
#' @noRd
.hr_store_unhashed_type <- list(steps = "steps_sha256", bench = "child_uids")

#' The fields a file of this kind or type leaves out of its hash.
#' @noRd
store_unhashed <- function(type) {
  extra <- if (is.character(type) && length(type) == 1L) .hr_store_unhashed_type[[type]]
  c(.hr_store_unhashed, extra)
}

# ---- canonical JSON, fast -----------------------------------------------------

#' canonical_json(), written by a faster route.
#'
#' canonical_json() writes every value with its own call to jsonlite, which
#' takes about 14 ms for a run header, and a store reads thousands of
#' headers. This writes the same text in plain R: keys sorted by their UTF-8
#' bytes at every level, arrays kept arrays, strings escaped as jsonlite
#' escapes them, and numbers as canonical_json() writes them: `%.15g`, or 16
#' or 17 digits where 15 do not read back as the same double. It refuses what
#' canonical_json() refuses, with the same class. One thing differs: a `/`
#' after a `<` is written as it is here and as `\/` there. The uids and the
#' hashes on file rest on it, so each keeps its form. test-core-store.R checks
#' that both give the same text otherwise.
#' @noRd
store_canonical <- function(x) {
  mark_utf8(store_canonical_value(x, 0L))
}

#' The canonical text of one value, `depth` levels down.
#' @noRd
store_canonical_value <- function(v, depth) {
  if (depth > 100L) canonical_refuse("it is nested more than 100 levels deep")
  if (is.null(v)) return("null")
  cls <- attr(v, "class", exact = TRUE)
  asis <- identical(cls, "AsIs")
  if (!is.null(cls) && !asis) canonical_refuse(sprintf("it holds a value of class %s", cls[1]))
  if (is.list(v)) {
    other <- setdiff(names(attributes(v)), c("class", "names"))
    if (length(other)) {
      canonical_refuse(sprintf("it holds a list with the attribute `%s`", other[1]))
    }
    nms <- attr(v, "names", exact = TRUE)
    vals <- vapply(unclass(v), store_canonical_value, character(1), depth = depth + 1L,
                   USE.NAMES = FALSE)
    if (is.null(nms)) return(paste0("[", paste(vals, collapse = ","), "]"))
    if (!length(vals)) return("{}")
    if (anyNA(nms) || !all(nzchar(nms))) canonical_refuse("it holds a list with some names blank")
    keys <- canonical_strings(nms)
    if (anyDuplicated(keys)) {
      canonical_refuse(sprintf("it holds the key \"%s\" twice", keys[anyDuplicated(keys)]))
    }
    ascii <- all(nchar(keys, type = "bytes") == nchar(keys, type = "chars"))
    ord <- if (ascii) order(keys, method = "radix")
           else order(utf8_byte_keys(keys), method = "radix")
    return(paste0("{", paste0(store_json_strings(keys[ord]), ":", vals[ord], collapse = ","), "}"))
  }
  if (!is.atomic(v) || is.complex(v) || is.raw(v)) {
    canonical_refuse(sprintf("it holds a value of type %s", typeof(v)))
  }
  if (!is.null(attr(v, "names", exact = TRUE))) {
    canonical_refuse("it holds an atomic vector with names; use a list for an object")
  }
  other <- setdiff(names(attributes(v)), "class")
  if (length(other)) canonical_refuse(sprintf("it holds a value with the attribute `%s`", other[1]))
  attributes(v) <- NULL
  arr <- asis || length(v) != 1L
  if (!length(v)) return("[]")
  txt <- if (is.character(v)) {
    out <- store_json_strings(canonical_strings(v))
    out[is.na(v)] <- "null"
    out
  } else if (is.logical(v)) {
    ifelse(is.na(v), "null", ifelse(v, "true", "false"))
  } else if (is.integer(v)) {
    ifelse(is.na(v), "null", sprintf("%d", v))
  } else {
    store_json_numbers(v)
  }
  if (arr) paste0("[", paste(txt, collapse = ","), "]") else txt
}

#' Strings as JSON strings, escaped as jsonlite escapes them, but for a `/`
#' after a `<`, which is left as it is: `"` and `\`,
#' the short escapes for backspace, form feed, LF, CR and tab, and `\u00XX`
#' with lowercase hex for the other control characters below U+0020.
#' @noRd
store_json_strings <- function(x) {
  x <- gsub("\\", "\\\\", x, fixed = TRUE)
  x <- gsub("\"", "\\\"", x, fixed = TRUE)
  ctrl <- !is.na(x) & grepl("[\001-\037]", x, perl = TRUE)
  if (any(ctrl)) {
    x[ctrl] <- vapply(x[ctrl], function(s) {
      cp <- utf8ToInt(s)
      out <- intToUtf8(cp, multiple = TRUE)
      low <- cp < 32L
      out[low] <- vapply(cp[low], function(k) {
        switch(as.character(k), "8" = "\\b", "9" = "\\t", "10" = "\\n", "12" = "\\f",
               "13" = "\\r", sprintf("\\u%04x", k))
      }, character(1))
      paste(out, collapse = "")
    }, character(1), USE.NAMES = FALSE)
  }
  paste0("\"", x, "\"")
}

#' Doubles as canonical_json() writes them.
#' @noRd
store_json_numbers <- function(v) {
  if (any(is.nan(v) | is.infinite(v))) canonical_refuse("it holds NaN or an infinite number")
  v[!is.na(v) & v == 0] <- 0
  out <- sprintf("%.15g", v)
  out[is.na(v)] <- "null"
  # A whole number below 1e15 has at most 15 digits, so %.15g is exact.
  check <- which(!is.na(v) & (v != round(v) | abs(v) >= 1e15))
  if (length(check)) {
    got <- json_reads(out[check])
    bad <- check[got != v[check]]
    for (p in c(16L, 17L)) {
      if (!length(bad)) break
      s <- sprintf("%.*g", p, v[bad])
      ok <- json_reads(s) == v[bad]
      out[bad[ok]] <- s[ok]
      bad <- bad[!ok]
    }
  }
  out
}

#' The SHA-256 of a store file's content: its canonical JSON without the
#' fields store_unhashed() lists for its kind.
#' @noRd
store_content_sha256 <- function(env) {
  sha256_hex(store_canonical(env[setdiff(names(env), store_unhashed(env[["kind"]]))]))
}

# ---- writing ------------------------------------------------------------------

#' A store file: the envelope, the common fields and the body. `uid` is set
#' later for a run, a benchmark and an object, from the content.
#' @noRd
store_envelope <- function(kind, store, body, name = NULL, tags = NULL, masked = 0L) {
  env <- list(format = .hr_store_object_format, hr_schema_version = .hr_store_version,
              harnessr = as.character(utils::packageVersion("harnessr")))
  env["uid"] <- list(NULL)
  env$kind <- kind
  env$stored_utc <- utc_stamp(Sys.time())
  env$content <- store$content
  env$mask <- isTRUE(store$mask)
  env$masked <- as.integer(masked)
  env["name"] <- list(name)
  env$tags <- I(as.character(tags))
  c(env, body)
}

#' Write a store file under its final name, through a temporary file
#' `<file>.tmp-<pid>-<uid>` beside it and a rename. A file already there with
#' this name holds the same content, so it is left as it is: a second put of
#' the same object keeps the first write's `stored_utc`.
#' @return `path`, invisibly.
#' @noRd
store_write_file <- function(path, env, max_bytes) {
  store_write_files(list(store_file_bytes(path, env, max_bytes)))
  invisible(path)
}

#' A store file ready to write: its path and its bytes, held to the limit.
#' `bytes` is NULL for a file that is there already. An object of several
#' files is made ready whole before any is written, so a refusal leaves none.
#' @noRd
store_file_bytes <- function(path, env, max_bytes) {
  if (file.exists(path)) return(list(path = path, bytes = NULL))
  bytes <- charToRaw(enc2utf8(paste0(store_canonical(env), "\n")))
  if (length(bytes) > max_bytes) {
    file_refuse(sprintf("The file would be %.0f bytes, over the store's limit of %.0f for it. Nothing was written.",
                        length(bytes), max_bytes),
                "hr_file_too_large", size = length(bytes), max_bytes = max_bytes)
  }
  list(path = path, bytes = bytes)
}

#' Write files store_file_bytes() made ready, in order.
#' @noRd
store_write_files <- function(files) {
  for (f in files) if (!is.null(f$bytes)) store_write_bytes(f$path, f$bytes)
  invisible(NULL)
}

#' Write one file under a temporary name and rename it.
#' @noRd
store_write_bytes <- function(path, bytes) {
  if (file.exists(path)) return(invisible(path))
  dir <- dirname(path)
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  uid <- sub("\\.json$", "", basename(path))
  tmp <- file.path(dir, sprintf("%s.json.tmp-%d-%s", uid, Sys.getpid(), uid))
  on.exit(if (file.exists(tmp)) unlink(tmp, expand = FALSE), add = TRUE)
  writeBin(bytes, tmp)
  if (!file.rename(tmp, path) && !file.exists(path)) {
    gr_abort(sprintf("Could not write %s.", path), class = "hr_file_write_failed")
  }
  invisible(path)
}

# ---- reading ------------------------------------------------------------------

#' Read one store file and check it: the envelope (read_plain_json() and
#' envelope_read(), so JSON only, never an R serialisation), the uid in its
#' name, its kind, and its hash. Every failure but a newer version is
#' `hr_store_corrupt`, with the reader's own class beside it; a newer
#' version is `hr_store_newer`.
#'
#' The hash is computed over the file's own bytes, with the members it does
#' not cover cut out (store_hashed_bytes()), not over the parsed value written
#' again: a store file is canonical JSON, so the two are the same bytes, and
#' writing the value again would take most of the time a reader spends. A
#' file that is not in canonical form, or whose bytes were changed in any
#' member the hash covers, does not match.
#' @param type One of "run", "steps", "bench" and "object".
#' @noRd
store_read_file <- function(path, type, kind = NULL) {
  where <- store_rel(path)
  max_bytes <- .hr_store_max_bytes[[type]]
  size <- file.size(path)
  if (is.na(size)) store_corrupt(where, "it is missing", path)
  bytes <- readBin(path, "raw", n = min(size, max_bytes + 1))
  store_read_bytes(bytes, sub("\\.json$", "", basename(path)), type, kind, where, path)
}

#' store_read_file() on the bytes of a file already read: from a directory,
#' or from the text a database import copied (core-store-db.R). `uid` is the
#' uid the file is stored under, `where` the name used in messages and
#' `path` the `file` of a condition.
#' @noRd
store_read_bytes <- function(bytes, uid, type, kind = NULL, where, path = where) {
  known <- c(.hr_store_common, .hr_store_fields[[type]])
  max_bytes <- .hr_store_max_bytes[[type]]
  obj <- tryCatch(
    envelope_read(bytes, .hr_store_object_format, .hr_store_version, known = known,
                  max_bytes = max_bytes),
    hr_file_newer = function(e) {
      gr_abort(sprintf("%s was written by a newer harnessr (hr_schema_version %d; this one reads %d). Update harnessr to read it.",
                       where, e$found, e$known),
               class = c("hr_store_newer", "hr_file_newer", "hr_file_error"),
               found = e$found, known = e$known, file = path)
    },
    hr_file_error = function(e) store_corrupt(where, conditionMessage(e), path,
                                              setdiff(class(e), c("gr_error", "error", "condition"))))
  if (!identical(obj[["uid"]], uid)) {
    store_corrupt(where, "the uid it holds is not the one in its name", path)
  }
  want <- kind %||% switch(type, run = "run", steps = "steps", bench = "bench", NULL)
  if (!is.character(obj[["kind"]]) || length(obj[["kind"]]) != 1L) {
    store_corrupt(where, "`kind` is not one string", path)
  }
  if (!is.null(want) && !identical(obj[["kind"]], want)) {
    store_corrupt(where, sprintf("it holds a %s, not a %s", obj[["kind"]], want), path)
  }
  hashed <- store_hashed_bytes(bytes, store_unhashed(type))
  computed <- if (is.null(hashed)) NA_character_ else digest::digest(hashed, algo = "sha256",
                                                                    serialize = FALSE)
  stored <- if (type == "steps") obj[["steps_sha256"]] else uid
  if (!identical(computed, stored)) {
    store_corrupt(where, "its content does not match its hash: it was changed or damaged after it was written",
                  path)
  }
  obj
}

#' The bytes a store file's hash covers: the file's JSON object without the
#' top-level members named in `drop`, and without its final newline. NULL
#' when the bytes are not one JSON object and a newline. Strings are found
#' first, so a brace or comma inside one is not taken for structure.
#' @noRd
store_hashed_bytes <- function(bytes, drop) {
  n <- length(bytes)
  if (n < 3L || bytes[n] != as.raw(0x0a)) return(NULL)
  b <- bytes[-n]
  n <- length(b)
  if (b[1L] != as.raw(0x7b) || b[n] != as.raw(0x7d)) return(NULL)
  in_str <- json_in_string(b)
  open <- (b == as.raw(0x7b) | b == as.raw(0x5b)) & !in_str
  close <- (b == as.raw(0x7d) | b == as.raw(0x5d)) & !in_str
  depth <- cumsum(open) - cumsum(close)
  commas <- which(b == as.raw(0x2c) & !in_str & depth == 1L)
  starts <- c(2L, commas + 1L)
  ends <- c(commas - 1L, n - 1L)
  prefixes <- lapply(drop, function(k) charToRaw(paste0('"', k, '":')))
  keep <- vapply(seq_along(starts), function(i) {
    !any(vapply(prefixes, function(p) {
      e <- starts[i] + length(p) - 1L
      e <= ends[i] && identical(b[starts[i]:e], p)
    }, logical(1)))
  }, logical(1))
  idx <- unlist(lapply(which(keep), function(i) c(0L, seq.int(starts[i], ends[i]))),
                use.names = FALSE)[-1L]
  out <- b[pmax(idx, 1L)]
  out[idx == 0L] <- as.raw(0x2c)
  c(as.raw(0x7b), out, as.raw(0x7d))
}

#' Stop with hr_store_corrupt, naming the file.
#' @noRd
store_corrupt <- function(where, why, path, also = character(0)) {
  gr_abort(sprintf("The store file %s cannot be read: %s.", where, sub("\\.$", "", why)),
           class = unique(c("hr_store_corrupt", also)), file = path)
}

#' A path relative to its store, for messages: runs/<uid>.json.
#' @noRd
store_rel <- function(path) {
  parts <- strsplit(normalizePath(path, mustWork = FALSE), "[/\\\\]")[[1]]
  n <- length(parts)
  paste(parts[max(1L, n - if (n >= 3L && parts[n - 2L] == "objects") 2L else 1L):n], collapse = "/")
}

#' The uid files in a store directory, skipping temporary files and anything
#' else whose name is not a uid.
#' @noRd
store_uid_files <- function(dir) {
  if (!dir.exists(dir)) return(character(0))
  files <- list_files(dir, pattern = "^[0-9a-f]{64}\\.json$", full.names = TRUE)
  sort(files)
}

# ---- the typed form of an R value -------------------------------------------

#' An R value as JSON that reads back identical(): its type, its values and
#' every attribute, in order, each a typed value itself. A data frame keeps
#' its row names in R's compact form, so they read back as they were.
#' Functions, environments and the like are refused with
#' `hr_store_unsupported`.
#' @noRd
store_value_out <- function(x, where = "the object", depth = 0L) {
  if (depth > 100L) store_unsupported(where, "it is nested more than 100 levels deep")
  if (is.null(x)) return(list(type = "null"))
  type <- typeof(x)
  if (!type %in% c("logical", "integer", "double", "character", "list")) {
    what <- if (is.function(x)) "a function" else if (is.environment(x)) "an environment"
            else sprintf("a value of type %s", type)
    store_unsupported(where, sprintf("it holds %s", what))
  }
  if (isS4(x)) store_unsupported(where, "it holds an S4 object")
  at <- attributes(x)
  if ("row.names" %in% names(at)) at[["row.names"]] <- .row_names_info(x, 0L)
  out <- if (type == "list") {
    list(type = "list", values = lapply(seq_along(x), function(i) {
      store_value_out(.subset2(x, i), sprintf("%s[[%d]]", where, i), depth + 1L)
    }))
  } else {
    v <- x
    attributes(v) <- NULL
    list(type = type, values = bench_values_out(v, type))
  }
  if (length(at)) {
    out$attributes <- lapply(names(at), function(a) {
      list(name = a, value = store_value_out(at[[a]], sprintf("attribute `%s` of %s", a, where),
                                             depth + 1L))
    })
  }
  out
}

#' A typed value back as the R value it was written from.
#' @noRd
store_value_in <- function(x, where = "value", depth = 0L) {
  if (depth > 100L) file_refuse("A value is nested more than 100 levels deep.", "hr_file_invalid")
  x <- bench_object(x, c("type", "values", "attributes"), where)
  type <- bench_strings(x[["type"]], paste0(where, "$type"), one = TRUE)
  if (type == "null") return(NULL)
  vals <- x[["values"]] %||% list()
  if (!is.list(vals) || !is.null(names(vals))) {
    file_refuse(sprintf("`%s$values` must be an array.", where), "hr_file_invalid")
  }
  out <- if (type == "list") {
    lapply(seq_along(vals), function(i) {
      store_value_in(vals[[i]], sprintf("%s$values[[%d]]", where, i), depth + 1L)
    })
  } else if (type %in% .hr_bench_atomic) {
    bench_atomic_in(vals, type, where)
  } else {
    file_refuse(sprintf("`%s$type` must be null, list, logical, integer, double or character.",
                        where), "hr_file_invalid")
  }
  ats <- x[["attributes"]]
  if (!is.null(ats)) {
    if (!is.list(ats) || !is.null(names(ats))) {
      file_refuse(sprintf("`%s$attributes` must be an array.", where), "hr_file_invalid")
    }
    at <- list()
    for (i in seq_along(ats)) {
      w <- sprintf("%s$attributes[[%d]]", where, i)
      e <- bench_object(ats[[i]], c("name", "value"), w)
      nm <- bench_strings(e[["name"]], paste0(w, "$name"), one = TRUE)
      if (nm %in% names(at)) file_refuse(sprintf("`%s` repeats an attribute.", w), "hr_file_invalid")
      at[nm] <- list(store_value_in(e[["value"]], paste0(w, "$value"), depth + 1L))
    }
    out <- tryCatch({
      attributes(out) <- at
      out
    }, error = function(e) {
      file_refuse(sprintf("`%s` has attributes R does not accept: %s", where, conditionMessage(e)),
                  "hr_file_invalid")
    })
  }
  out
}

#' @noRd
store_unsupported <- function(where, why) {
  gr_abort(sprintf("This cannot be put in a store: %s, %s, which a store file has no type for. Nothing was written.",
                   where, why),
           class = "hr_store_unsupported")
}

# ---- the writer guard ---------------------------------------------------------
#
# A store holds what a run must not change: on the heldout side the human
# labels, scores, references and calibrations a run is scored against. So
# hr_store_put() refuses to run inside a module's or step's function. Two
# checks find one:
#
# 1. A frame marker. Each place where harnessr calls a registered module's or
#    a step's function binds `.hr_fn_frame` in its own frame first, so the
#    marker is on the call stack for as long as the function runs. The marked
#    places are:
#      R/core-bench-run.R      hr_benchmark()  arm$run(), so every arm, every
#                                              chain and step an arm runs, and
#                                              the scorer
#      R/core-transport-embed.R hr_embed()     an embedder's fn
#      R/core-registry-contract.R contract_run() the module run by
#                                              hr_check_module() and each
#                                              kind's check (a step's included)
#      R/doc-read-run.R        gr_read()       a reader's fn, ensemble members
#                                              included
#      R/doc-segment-run.R     gr_segment()    a segmenter's fn
#      R/doc-ingest-run.R      gr_ingest()     an extractor's fn
#      R/doc-ingest-clean.R    gr_clean()      a cleaner's fn
# 2. A call-stack check. A frame whose function is one registered as a module
#    (every kind hr_kinds() lists) is a module running, marked or not.
#
# Neither is a security boundary. Work sent to a parallel worker, and a
# callback run after the module returned, have no frame of the run above
# them, and R cannot stop a process from opening the store's directory.

#' Stop when called from inside a module's or step's function. `fn` names
#' the writer in the message.
#' @noRd
store_guard <- function(fn = "hr_store_put()") {
  if (store_inside_fn()) {
    gr_abort(paste0(fn, " was called from inside a module's or step's function. ",
                    "A store takes no part in a run: put the run's trace or results after the run ",
                    "returns. This check guards against code that couples a run to the store by ",
                    "accident; it is not a security boundary."),
             class = "hr_store_inside_run")
  }
  invisible(TRUE)
}

#' Is a module's or step's function on the call stack? See the comment above.
#' @noRd
store_inside_fn <- function() {
  frames <- sys.frames()
  for (f in frames) {
    if (exists(".hr_fn_frame", envir = f, inherits = FALSE)) return(TRUE)
  }
  n <- sys.nframe() - 1L
  if (n < 1L) return(FALSE)
  fns <- store_registered_fns()
  if (!length(fns)) return(FALSE)
  for (i in seq_len(n)) {
    f <- sys.function(i)
    if (any(vapply(fns, identical, logical(1), f))) return(TRUE)
  }
  FALSE
}

#' The functions registered as modules, of every kind.
#' @noRd
store_registered_fns <- function() {
  out <- list()
  for (k in names(hr_kinds())) {
    entries <- tryCatch(registry_get(k), error = function(e) list())
    for (e in entries) if (is.list(e) && is.function(e[["fn"]])) out[[length(out) + 1L]] <- e[["fn"]]
  }
  out
}
