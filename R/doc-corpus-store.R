# doc-corpus-store.R: per-document results saved to disk and read back.

#' Identity of one (document, question, pipeline, model) job.
#'
#' A file is identified by path, size and a hash of its bytes, so an edited
#' document is a new job rather than a stale hit. Anything that is not an
#' existing file is identified by its own text.
#' @noRd
corpus_key <- function(src, question, rec, client, draw = 0L) {
  ident <- if (is.character(src) && length(src) == 1L && !is.na(src) &&
               nchar(src, type = "bytes") < .gr_path_bytes && file.exists(src)) {
    info <- file.info(src)
    # The bytes, not the mtime. format(mtime) is local-time text to the second:
    # resumed in another time zone (cron in UTC, a server, a colleague) every
    # entry missed and every document was paid for again, and a file rewritten
    # within the same second at the same size came back "restored" with the
    # answer to its old text. A hash is the same wherever and whenever the
    # file is read, and changes whenever the file does, on a filesystem that
    # keeps mtime to the second as on any other.
    list("file", normalizePath(src, winslash = "/", mustWork = FALSE),
         info$size, unname(tools::md5sum(src)))
  } else {
    list("text", key_text(as.character(src)))
  }
  # The embedder the readers and the semantic segmenter would use. They call
  # hr_embed() without naming one, so it comes from hr_options(embedder =) or the
  # client. An unregistered name is an error for the run to raise, not the key.
  embedder <- tryCatch(as_chr1(resolve_embedder(client)$name, "?"),
                       error = function(e) as_chr1(hr_options("embedder"), "?"))
  # v3: the client's extra_body and the embedding configuration joined the key.
  # v4: a file is identified by its content rather than its mtime.
  parts <- list("readgpt-corpus-v4", ident, key_text(question),
                # The tokenizer, because it is what turns `max_tokens = 300` into
                # an actual chunk boundary: the same document under "chars" and
                # under "words" segments differently and is answered differently.
                # Without it the store handed back an answer built from a
                # segmentation this run would never have produced.
                as_chr1(hr_options("tokenizer"), "?"),
                unclass(rec$ingest), unclass(rec$segment), unclass(rec$read),
                as_chr1(client$model, "?"), as_chr1(client$api, "?"),
                as_chr1(client$base_url, "?"),
                # As in cache_key(): for a closure-backed client the transport
                # fields are identical constants, so without this a store restored
                # one client's answers for a different client's run.
                as_chr1(client$.client_id, "<url-addressed>"),
                # Also as in cache_key(): extra_body goes into every request
                # (reasoning effort, seed, provider routing) and changes the reply.
                # Without it a rerun at a higher effort restored the low-effort
                # answers, made no calls, and compared a run with itself.
                gr_hash(client$extra_body %||% list()),
                # What ranks the chunks for the embedding readers and places the
                # semantic segmenter's cuts: another model or embedder is another
                # set of chunks in front of the model.
                as_chr1(client$embedding_model, "?"), embedder)
  # The options that change a reply or what an answer records without being
  # part of a spec: the reasoning model's least output cap, the reply room
  # hr_budget() leaves, and the near-verbatim thresholds. A part only when one
  # is not its default, so a store written at the defaults keeps its keys.
  late <- nondefault_options(c("reasoning_floor", "output_reserve_share", "near_verbatim_sim",
                               "near_verbatim_sim_short", "near_verbatim_short_chars"))
  if (length(late)) parts <- c(parts, list(late))
  # The rest of what decides how much of a document fits in a request, and the
  # session temperature a spec without one is sent at. hr_budget() reads the
  # margin and the output floor as it reads output_reserve_share above. Left
  # out, a rerun after hr_options(safety_margin = 0.5) restored the answer
  # read at 0.1, made no call, and compared the old run with itself. A part of
  # its own, after `late`, so a key made with only the options above set is
  # the key it was.
  room <- nondefault_options(c("safety_margin", "min_output_tokens", "temperature"))
  if (length(room)) parts <- c(parts, list(list("room", room)))
  # And the model's limits, which hr_budget() starts from.
  limits <- corpus_model_limits(rec, client)
  if (length(limits)) parts <- c(parts, list(list("limits", limits)))
  # And the code of any module the recipe uses that is not the package's own.
  code <- corpus_custom_code(src, rec)
  if (length(code)) parts <- c(parts, list(list("code", code)))
  # And the draw, in a benchmark's run: a second run has to ask again, as it
  # does with a cached client, or it is the first run's answer counted twice.
  # Only above 0, so every other store keeps its keys.
  draw <- as_int1(draw, 0L)
  if (draw > 0L) parts <- c(parts, list(list("draw", draw)))
  # The path as UTF-8 when another part is labelled so: joined to that part in
  # a C locale, its bytes were rewritten as "<c3><a9>" and the entry missed.
  # Not otherwise: gr_hash() sees the label, and every file with an accented
  # name would have a new key, and be read and paid for again.
  utf8 <- function(v) any(Encoding(v) == "UTF-8")
  if (identical(ident[[1L]], "file") &&
      any(unlist(rapply(parts, utf8, classes = "character", how = "unlist")))) {
    parts[[2L]][[2L]] <- key_text(ident[[2L]])
  }
  gr_hash(parts)
}

#' The code of the cleaners, extractor, segmenter, readers and embedders a
#' recipe uses, and of the tokenizer in use, that are not the package's own.
#'
#' The specs hold names. A cleaner corrected and registered again under its
#' name is another cleaner, and with the name alone the store gave back the
#' answers read with the broken one. Empty when every module is the package's
#' own, so a store made with those keeps its keys.
#'
#' Only the arguments and the body, with how the module was registered: the
#' key has to be the same in the next session, so the registration number
#' ingest_code() adds and a closure's environment cannot go in. What a function
#' captures or calls is therefore not seen, and the help of `store` says so.
#' Which extractor reads a web address is known only once it is fetched, so
#' without a forced one every extractor of the user's own counts for it.
#' @noRd
corpus_custom_code <- function(src, rec) {
  url <- is_url(src)
  path <- !url && is.character(src) && length(src) == 1L && !is.na(src) &&
    nchar(src, type = "bytes") < .gr_path_bytes && file.exists(src)
  used <- ingest_code(rec$ingest, is_path = path, url = url, source = src)
  module <- function(kind, names) lapply(registry_get(kind)[names], function(e) list(e$fn))
  readers <- c(as_chr1(rec$read$reader, ""), as.character(rec$read$members))
  # Each entry is a function, how it was registered, and last the number.
  # One extractor, or for an address with none forced a list of them, put in
  # an order that does not depend on which was registered first.
  extractors <- if (url && is.null(rec$ingest$extractor)) {
    used$extractor[order(names(used$extractor), method = "radix")]
  } else list(used$extractor)
  used <- lapply(c(used$cleaners, extractors), function(e) e[-length(e)])
  embedders <- c(as_chr1(hr_options("embedder"), ""),
                 as_chr1(rec$read[["embedder", exact = TRUE]], ""))
  # A name with no function registered under it is a built-in tokenizer's.
  tokenizer <- hr_state$tokenizers[[as_chr1(hr_options("tokenizer"), "?")]]
  code <- c(used, module("segmenter", as_chr1(rec$segment$method, "")),
            module("reader", readers), module("embedder", unique(embedders)),
            list(list(tokenizer)))
  own <- topenv(environment(corpus_custom_code))
  # A name that is not registered is an error for the run to raise, not the key.
  code <- Filter(function(e) {
    length(e) && is.function(e[[1L]]) &&
      (is.primitive(e[[1L]]) || !identical(topenv(environment(e[[1L]])), own))
  }, code)
  # deparse() leaves out source references and byte code, and writes numbers
  # as options(OutDec) and options(scipen) say.
  old <- options(OutDec = ".", scipen = 0)
  on.exit(options(old))
  lapply(unname(code), function(e) {
    list(corpus_code_text(e[[1L]]), e[-1L])
  })
}

#' A function's code as deparse() writes it, in one string. That text rounds a
#' number to 15 digits, so code with one that needs more has its hr_hash(),
#' which has every digit, as a second string. It is taken without the
#' function's environment, whose address is another one in each session.
#' @noRd
corpus_code_text <- function(fn) {
  text <- paste(deparse(fn), collapse = "\n")
  if (is.primitive(fn)) return(text)
  environment(fn) <- globalenv()
  full <- hr_hash(fn)
  # The earlier serialisation is the same text unless something was rounded.
  if (identical(full, hr_hash(fn, exact = FALSE))) text else c(text, full)
}

#' The limits of the models a recipe reads with, where the session set them.
#'
#' A window corrected with hr_register_model() or hr_load_models(), or one
#' measured by hr_probe_window(), changes how much of a document a request
#' carries, so an answer read under the old limits is not this run's answer.
#' Only the limits: a price does not change a reply. A model whose limits are
#' the ones the package ships (a built-in entry, a family pattern, the
#' conservative fallback, or a built-in model registered only to give it a
#' price) adds nothing, so a store written with such a model keeps its keys.
#' An alias is included because its target may be registered, and nothing in
#' the entry says whether it is.
#' @noRd
corpus_model_limits <- function(rec, client) {
  read <- unclass(rec$read)
  ids <- c(read[["model", exact = TRUE]] %||% client[["model", exact = TRUE]],
           read[["skim_model", exact = TRUE]], read[["summary_model", exact = TRUE]])
  ids <- ids[vapply(ids, function(x) is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x),
                    logical(1))]
  out <- list()
  shipped <- NULL
  # The order goes into the key, so it is one that every locale shares.
  ids <- unique(as.character(ids))
  for (id in ids[order(to_utf8(ids), method = "radix")]) {
    # An id the registry refuses is an error for the run to raise, not the key.
    info <- tryCatch(suppressWarnings(hr_model_info(id)), error = function(e) NULL)
    if (is.null(info) || !as_chr1(info$source, "") %in% c("registered", "alias")) next
    lim <- c(as_num1(info$context_window), as_num1(info$max_output),
             as_num1(info[["effective_window", exact = TRUE]]))
    if (identical(info$source, "registered")) {
      shipped <- shipped %||% corpus_shipped_limits()
      was <- shipped[[as_chr1(info$lookup_id, id), exact = TRUE]]
      if (!is.null(was) && is.na(lim[[3L]]) && isTRUE(all.equal(lim[1:2], was))) next
    }
    out[[id]] <- lim
  }
  out
}

#' The context window and output limit of each built-in model, by id, read
#' from the file the package ships them in. Empty when it cannot be read: every
#' registered model's limits then join the key, which costs one read again
#' and never restores a stale answer.
#' @noRd
corpus_shipped_limits <- function() {
  tryCatch({
    file <- system.file("extdata", "models.csv", package = "harnessr")
    df <- utils::read.csv(file, stringsAsFactors = FALSE, strip.white = TRUE)
    out <- lapply(seq_len(nrow(df)), function(i) {
      c(as.numeric(df$context_window[[i]]), as.numeric(df$max_output[[i]]))
    })
    names(out) <- as.character(df$id)
    out[!vapply(out, anyNA, logical(1))]
  }, error = function(e) list(), warning = function(w) list())
}

#' The `duplicate_of` a store entry without a hash was saved with, when it
#' names a row earlier in this run; NA otherwise.
#'
#' Without a hash nothing says whether its first copy is still the same text,
#' so a label that is not in this run is dropped rather than left naming a row
#' that does not exist.
#' @noRd
corpus_stored_duplicate <- function(stored, earlier) {
  d <- as_chr1(stored, NA_character_)
  if (!is.na(d) && d %in% earlier) d else NA_character_
}

#' @noRd
corpus_store_path <- function(store, key) file.path(store, paste0(key, ".rds"))

#' A store predating a text decoding check can have the right file digest but
#' an answer based on a truncated line. Check local text only. Leave
#' ordinary answers in place so an upgrade need not repeat paid calls.
#' @noRd
corpus_legacy_text_ok <- function(src, ingest, nul_checked = FALSE) {
  if (!is.character(src) || length(src) != 1L || is.na(src) ||
      nchar(src, type = "bytes") >= .gr_path_bytes || !file.exists(src)) return(TRUE)
  ex <- if (!is.null(ingest$extractor)) registry_get("extractor")[[as_chr1(ingest$extractor)]]
        else extractor_for(tolower(tools::file_ext(src)))
  if (!identical(ex$fn, extract_txt) && !identical(ex$fn, extract_md)) return(TRUE)
  tryCatch({
    input <- read_text_snapshot(src)
    if (nul_checked) return(TRUE)
    if (any(input$bytes == as.raw(0))) return(FALSE)
    # Earlier versions sampled the on-disk bytes before decompression
    # and could miss a wide encoding on compressed text.
    if (!is.null(input$from) && grepl("^UTF-(16|32)", input$from)) {
      return(identical(input$head, readBin(src, "raw", length(input$head))))
    }
    TRUE
  }, error = function(e) FALSE, warning = function(w) FALSE)
}

#' A store entry, or NULL when there is none that can be trusted.
#'
#' A store is a directory, and a directory gets shared, synced, and unpacked
#' from somebody else's archive. `readRDS()` rebuilds any R object: an
#' environment whose active bindings run code the moment a field is read, or
#' anything at all carrying a class attribute, which is all `inherits()` and
#' `is.data.frame()` look at. Checking the shape and then using the object
#' therefore ran whatever the file's author chose, in this session. Nothing
#' in an entry is read until all of it is known to be plain data, and the row
#' and the answer are rebuilt from it, not used as they came. Anything else is
#' a miss and the document is read again, which is always safe.
#' @noRd
corpus_restore <- function(store, key) {
  path <- corpus_store_path(store, key)
  if (!file.exists(path)) return(NULL)
  entry <- corpus_read_entry(path)
  tryCatch({
    out <- corpus_entry(entry)
    if (corpus_cut_short(out)) NULL else out
  }, error = function(e) NULL, warning = function(w) NULL)
}

#' What an entry's file holds, or NULL when the file is damaged.
#'
#' In two steps, because readRDS() warns of two different things. A warning
#' while the bytes are read is damage: a file cut short, or a checksum that is
#' wrong though the data still decompresses. A warning while the object is
#' built from sound bytes is about text with no encoding mark, such as a file
#' name with an accent, in a session whose locale is not the writer's. R keeps
#' that text, as UTF-8 or as the bytes it was. Taking that for damage too, a
#' run under cron in a C locale read and paid for every such document again.
#' @noRd
corpus_read_entry <- function(path) {
  tryCatch({
    con <- gzfile(path, "rb")
    on.exit(close(con))
    parts <- list()
    while (length(b <- readBin(con, "raw", 1048576L))) parts[[length(parts) + 1L]] <- b
    suppressWarnings(unserialize(do.call(c, parts)))
  }, error = function(e) NULL, warning = function(w) NULL)
}

#' Whether an entry holds what a limit left of a document.
#'
#' Earlier versions stored a read that a token, model, output or time limit had
#' stopped as a finished one, so its empty answer came back on every later run.
#' A duplicate could be saved without its answer, and then nothing says why its
#' row is partial: it is looked at again, which costs no request while its first
#' copy is in the run.
#' @noRd
corpus_cut_short <- function(entry) {
  if (is.null(entry)) return(FALSE)
  if (is.null(entry$answer)) return(isTRUE(entry$row[["partial", exact = TRUE]]))
  !is.null(limit_note(entry$answer))
}

#' @noRd
corpus_entry <- function(entry) {
  if (!identical(typeof(entry), "list") || isS4(entry)) return(NULL)
  # .subset2() and unclass() throughout: `$` and `[[` dispatch on the class
  # attribute, which the file chose.
  entry <- unclass(entry)
  fmt <- .subset2(entry, "format")
  if (!identical(fmt, 1L) && !identical(fmt, 2L)) return(NULL)
  ans <- .subset2(entry, "answer")
  if (!is.null(ans)) {
    if (!identical(typeof(ans), "list") || isS4(ans) || !inherits(ans, "gr_answer")) return(NULL)
    ans <- unclass(ans)
    # Format 1 saved the answer's trace as the environment it is in memory.
    # Such an entry is read binding by binding in a way that cannot run
    # anything, and refused otherwise. 0.5.0 wrote format 1 under the older
    # store key, which corpus_key() no longer produces, so its entries are read
    # again once rather than reaching this; the path serves entries at the
    # current key, a planted one included.
    if (identical(fmt, 1L) && is.environment(.subset2(ans, "trace"))) {
      tr <- corpus_trace_bindings(.subset2(ans, "trace"))
      if (is.null(tr)) return(NULL)
      ans[["trace"]] <- tr
    }
    entry[["answer"]] <- ans
  }
  if (!corpus_is_plain(entry)) return(NULL)

  row <- .subset2(entry, "row")
  if (!is.data.frame(row)) return(NULL)
  cols <- unclass(row)
  nm <- names(cols)
  if (!length(cols) || is.null(nm) || !all(nzchar(nm)) || anyDuplicated(nm) ||
      !all(vapply(cols, function(v) is.atomic(v) && length(v) == 1L, logical(1)))) {
    return(NULL)
  }
  row <- structure(lapply(seq_along(cols), function(i) .subset2(cols, i)), names = nm,
                   row.names = c(NA_integer_, -1L), class = "data.frame")
  if (!is.null(ans)) {
    ans <- .subset2(entry, "answer")
    ans["trace"] <- list(corpus_trace_rebuild(.subset2(ans, "trace")))
    class(ans) <- "gr_answer"
  }
  h <- .subset2(entry, "doc_hash")
  if (!is.character(h) || length(h) != 1L || is.na(h)) h <- NULL
  idf <- .subset2(entry, "identity_of")
  if (!is.character(idf) || length(idf) != 1L || is.na(idf)) idf <- NULL
  list(format = fmt, key = .subset2(entry, "key"), created = .subset2(entry, "created"),
       row = row, answer = ans, doc_hash = h, identity_of = idf,
       text_checked = identical(attr(entry, "text_policy", exact = TRUE), 1L),
       wide_text_checked = identical(attr(entry, "wide_text_checked", exact = TRUE), TRUE))
}

#' Atomic vectors and lists, all the way down, attributes included.
#'
#' What a store entry is made of when this package wrote it. Environments,
#' functions, calls, symbols, promises, external pointers and S4 objects are
#' the things that can run code or reach outside the file, and none of them is
#' ever part of a result.
#' @noRd
corpus_is_plain <- function(x) {
  if (isS4(x)) return(FALSE)
  if (!typeof(x) %in% c("NULL", "logical", "integer", "double", "complex", "character",
                        "raw", "list")) return(FALSE)
  if (is.list(x)) {
    u <- unclass(x)
    for (i in seq_along(u)) if (!corpus_is_plain(.subset2(u, i))) return(FALSE)
  }
  a <- attributes(x)
  for (i in seq_along(a)) if (!corpus_is_plain(a[[i]])) return(FALSE)
  TRUE
}

#' The bindings of a trace saved as an environment (store format 1), or NULL.
#'
#' Read without running anything: an active binding is refused before it is
#' touched, and `substitute()` returns a promise's code instead of forcing it,
#' which then fails the plain-data test. An hr_trace() has an empty parent and
#' only plain values, so a real one always passes.
#' @noRd
corpus_trace_bindings <- function(e) {
  if (isS4(e) || !inherits(e, "gr_trace") || !identical(parent.env(e), emptyenv())) return(NULL)
  out <- list()
  for (nm in ls(e, all.names = TRUE, sorted = TRUE)) {
    if (bindingIsActive(nm, e)) return(NULL)
    v <- eval(call("substitute", as.name(nm), e))
    if (!corpus_is_plain(v)) return(NULL)
    out[nm] <- list(v)
  }
  out
}

#' A gr_trace again, from the plain list a store entry holds.
#' @noRd
corpus_trace_rebuild <- function(x) {
  if (!is.list(x) || !length(x)) return(NULL)
  e <- list2env(x, envir = new.env(parent = emptyenv()))
  class(e) <- "gr_trace"
  e
}

#' Written to a temporary name and renamed, so an interrupt cannot leave a half
#' entry that a later run would have to tell from a real one. TRUE, or FALSE
#' with the reason in its "reason" attribute.
#' @noRd
corpus_save <- function(store, key, row, answer, doc_hash = NULL, identity_of = NULL) {
  path <- corpus_store_path(store, key)
  tmp <- paste0(path, ".tmp-", Sys.getpid())
  # Format 2: the answer's trace is saved as a plain list rather than as the
  # environment it is in memory, so the whole entry is plain data and
  # corpus_restore() can refuse anything that is not. `doc_hash` is additive
  # and did not move the format: an entry written before it existed is still a
  # perfectly good answer, it just cannot seed duplicate detection.
  # `identity_of` is additive in the same way: what the row's `identity` check
  # was made against (identity_fingerprint()), so a run with another record
  # set does not take it over.
  if (!is.null(answer) && is.environment(answer$trace)) {
    answer$trace <- as.list.environment(answer$trace, all.names = TRUE)
  }
  ok <- tryCatch({
    # Keep the ordered format-2 fields and cache key unchanged. Older
    # readers ignore additional attributes. Each marker records which
    # decoding checks were in place when this result was written.
    entry <- list(format = 2L, key = key, created = Sys.time(), row = row,
                  answer = answer, doc_hash = doc_hash, identity_of = identity_of)
    attr(entry, "text_policy") <- 1L
    attr(entry, "wide_text_checked") <- TRUE
    saveRDS(entry, tmp, compress = TRUE)
    file.rename(tmp, path)
  }, error = function(e) structure(FALSE, reason = conditionMessage(e)),
  warning = function(w) structure(FALSE, reason = conditionMessage(w)))
  if (!isTRUE(ok) && file.exists(tmp)) unlink(tmp, expand = FALSE)
  invisible(ok)
}
