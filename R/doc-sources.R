# doc-sources.R: prepare a named set of local inputs once. The manifest
# contains locations. The private lookup holds paths and the corresponding text.

#' Prepare local sources and locate exact quotations
#'
#' Read local text and Markdown files into passages you can give to
#' [gr_read()], and later find the exact place of a quotation in them. Give
#' each file a distinct name.
#'
#' Preparation copies each input to a temporary folder, extracts text with the built-in
#' reader and packs paragraphs without calling a model. It records a
#' reason for each excluded input. It removes the temporary copies before
#' returning. The result still contains private paths and text in memory.
#' Use `summary(sources)` to see the names you supplied, a reason for each
#' exclusion and the number of passages. Share only the manifest if the
#' recipient may see its metadata.
#'
#' [gr_source_chunks()] returns the prepared chunks for [gr_read()].
#' [gr_source_projection()] writes one selected source as a UTF-8 file
#' with passage IDs for `knowledge.sources`. Only pass that file to a run
#' if the provider may receive its contents. Delete it when finished.
#' A projection larger than the knowledge tool's limit is refused.
#'
#' [gr_locate_quote()] finds literal matches. `first` and `last` are
#' one-based inclusive UTF-8 byte positions in the extracted text,
#' including the two newlines between blocks. Original file bytes,
#' character positions and pages use different coordinates. Each row is
#' a passage view. Two views with the same source, revision and byte
#' range refer to one occurrence. Select a location only when the
#' evidence distinguishes it. Pass a saved row as `reference` to check it.
#' A normalized match from [gr_verify_evidence()] may have no exact span.
#'
#' @param files A named character vector of local `.txt` and `.md` paths.
#'   Keep the names stable across revisions. Names must be unique.
#' @param work_dir Existing local folder for private temporary copies.
#' @param max_tokens,overlap_tokens Paragraph settings as in [gr_segment_spec()].
#'   The count uses the built-in heuristic. Preparation refuses a custom
#'   replacement registered under that name.
#' @param sources A result from `gr_prepare_sources()`.
#' @param source A single name from `files`.
#' @param mode `"current"` checks the file against the saved revision.
#'   `"snapshot"` uses the text saved at preparation time even if the
#'   original has changed or disappeared.
#' @param quote Exact text to find. Spaces and accents must match.
#' @param chunk_id,first Optional passage number and extracted byte start.
#' @param reference Optional single result row to check against this source,
#'   revision, preparation, passage, representation and quote.
#' @param answer Optional agentic [gr_read()] result for these prepared
#'   chunks. Limit matches to text from read tools included in a subsequent
#'   request with a successful response. A search
#'   snippet alone cannot establish the exact text of a passage.
#' @param dir Existing private folder for the selected projection.
#' @return `gr_prepare_sources()` returns a `gr_sources` object. Its
#'   `manifest` records the representation, settings, file digests,
#'   transformations, exclusions and passage intervals. An interval maps
#'   `view_first` through `view_last` in a chunk to `first` through `last`
#'   in extracted text. An inserted separator has no source location.
#'   `gr_source_chunks()` returns a `gr_chunks` object.
#'   `gr_source_projection()` returns the path of the new file.
#'   `gr_locate_quote()` returns a data frame with a `status` attribute. It has
#'   one row for each occurrence in each passage that holds it, so an
#'   occurrence in text that two passages share gives two rows. `source_id`,
#'   `revision`, `prepared` and `representation` identify the prepared text,
#'   `passage_id` and `chunk_id` the passage. `first` and `last` are byte
#'   positions in the extracted text. `overlap` is `TRUE` when the match lies
#'   in text the passage repeats from the one before it. The values of
#'   `status`:
#'   `"located"` identifies one occurrence, `"ambiguous"` several,
#'   `"incomplete"` insufficient views and `"not_found"` no exact match.
#'   The `incomplete` attribute separately records incomplete coverage.
#'   `mode` identifies the revision check used. A stale reference raises
#'   `gr_stale_source`.
#' @seealso [gr_read()] to read the chunks, [gr_read_preview()] to check a
#'   question before you send it, [gr_verify_evidence()],
#'   `vignette("readers")`, section "Find the passage behind an answer"
#' @examples
#' f <- tempfile(fileext = ".txt")
#' writeLines("Keep invoice numbers like 0017 unchanged.", f)
#' sources <- gr_prepare_sources(c(invoices = f))
#' chunks <- gr_source_chunks(sources, "invoices")
#' cl <- hr_mock_client(function(m, p) "0017")
#' gr_read(chunks, "Which invoice number is given?", cl, "stuff")$answer
#' found <- gr_locate_quote(sources, "invoices", "0017")
#' attr(found, "status")
#' found[c("chunk_id", "first", "last")]
#' unlink(f)
#' @export
gr_prepare_sources <- function(files, work_dir = tempdir(), max_tokens = 256L,
                               overlap_tokens = 0L) {
  whole_args()
  keys <- names(files)
  if (!is.character(files) || !is.null(dim(files)) || !length(files) ||
      is.null(keys) || anyNA(keys) || !all(has_visible(keys)) || anyDuplicated(keys)) {
    gr_abort("Give each file a distinct, nonblank name.", class = "gr_bad_setting")
  }
  source_directory(work_dir)
  scratch <- file.path(work_dir, basename(tempfile("sources-")))
  if (!dir.create(scratch, mode = "0700", showWarnings = FALSE)) {
    gr_abort("Could not create a private folder in `work_dir`.", class = "gr_bad_setting")
  }
  # `force`: a copy of a read-only file is read-only, and Windows keeps it.
  on.exit(unlink(scratch, recursive = TRUE, force = TRUE, expand = FALSE), add = TRUE)
  previous <- hr_tokenizer()
  on.exit(hr_options(tokenizer = previous), add = TRUE)
  hr_set_tokenizer("heuristic")
  if (hr_tokenizer(details = TRUE)$custom) {
    gr_abort("The built-in heuristic tokenizer has been replaced.", class = "gr_bad_setting")
  }
  ingest <- gr_ingest_spec(clean = "none", ocr = "never", min_chars = 1L)
  segment <- gr_segment_spec("paragraph", max_tokens = max_tokens,
                             overlap_tokens = overlap_tokens, min_tokens = 0L)
  settings <- list(format = 1L, representation = "extracted-utf8-v1",
                   offsets = "one-based inclusive UTF-8 bytes", tokenizer = "heuristic",
                   ingest = unclass(ingest), segment = unclass(segment),
                   version = as.character(utils::packageVersion("harnessr")))
  files <- files[order(enc2utf8(mark_utf8(keys)), method = "radix")]
  ids <- vapply(names(files), source_key, character(1), USE.NAMES = FALSE)
  private <- new.env(parent = emptyenv())
  items <- lapply(seq_along(files), function(i) {
    source_prepare_one(files[[i]], ids[i], scratch, settings, ingest, segment, private)
  })
  names(items) <- ids
  manifest <- list(settings = settings, sources = items)
  private$keys <- names(files)
  private$manifest <- manifest
  lockEnvironment(private, bindings = TRUE)
  structure(list(manifest = manifest, private = private), class = "gr_sources")
}

#' @noRd
source_key <- function(name) hr_hash(list("source-v1", enc2utf8(mark_utf8(unname(name)))))

#' @noRd
source_remote <- function(path) grepl("^[A-Za-z][A-Za-z0-9+.-]*://|^[/\\\\]{2}", path)

#' @noRd
source_directory <- function(path) {
  if (!is_nonblank(path) || source_remote(path) || !dir.exists(path)) {
    gr_abort("Choose an existing local folder.", class = "gr_bad_setting")
  }
}

#' @noRd
source_digest <- function(path) {
  tryCatch({
    if (utils::file_test("-f", path)) digest::digest(file = path, algo = "sha256", serialize = FALSE)
    else NA_character_
  }, error = function(e) NA_character_, warning = function(w) NA_character_)
}

#' @noRd
source_prepare_one <- function(path, id, scratch, settings, ingest, segment, private) {
  revision <- NA_character_
  omit <- function(reason) list(source_id = id, revision = revision, state = "excluded",
                                 reason = reason)
  if (!is_nonblank(path)) return(omit("missing"))
  if (source_remote(path)) return(omit("remote"))
  ext <- tolower(tools::file_ext(path))
  if (!ext %in% c("txt", "md")) return(omit("unsupported"))
  path <- path.expand(path)
  if (!grepl("^/|^[A-Za-z]:[/\\\\]|^\\\\\\\\", path)) path <- file.path(getwd(), path)
  if (!file.exists(path)) return(omit("missing"))
  if (!utils::file_test("-f", path)) return(omit("not_file"))
  # Preserve the supplied path for later checks, including retargeted links.
  input <- file.path(scratch, paste0(id, ".", ext))
  if (!isTRUE(suppressWarnings(file.copy(path, input)))) return(omit("unreadable"))
  revision <- source_digest(input)
  if (is.na(revision)) return(omit("unreadable"))
  if (!identical(revision, source_digest(path))) return(omit("changed"))
  expected <- if (ext == "txt") extract_txt else extract_md
  if (!identical(extractor_for(ext)$fn, expected)) return(omit("custom_extractor"))
  doc <- tryCatch(suppressMessages(gr_ingest(input, ingest, cache = FALSE)),
                  gr_embedded_nul = function(e) "embedded_nul",
                  gr_incomplete_encoding = function(e) "incomplete_encoding",
                  gr_empty_document = function(e) "empty",
                  warning = function(w) "extraction_warning",
                  error = function(e) "extraction_failed")
  if (is.character(doc)) return(omit(doc))
  if (length(doc$warnings)) return(omit("extraction_warning"))
  mapped <- tryCatch(source_chunks(doc, segment),
                     warning = function(w) NULL, error = function(e) NULL)
  if (is.null(mapped)) return(omit("unmapped_transformation"))
  chunks <- mapped$chunks
  data <- chunks$chunks
  if (!nrow(data) || length(chunks$warnings) || length(mapped$intervals) != nrow(data)) {
    return(omit("segmentation_incomplete"))
  }
  prepared <- hr_hash(list(id, revision, ext, settings, doc$text, data$text, mapped$intervals))
  passages <- lapply(seq_len(nrow(data)), function(i) {
    intervals <- mapped$intervals[[i]]
    list(passage_id = hr_hash(list(prepared, i)), chunk_id = data$chunk_id[i],
         block_id = data$block_id[i], page = data$page[i], intervals = intervals,
         unmapped_bytes = nchar(enc2utf8(data$text[i]), type = "bytes") -
           sum(intervals$view_last - intervals$view_first + 1L))
  })
  map <- structure(list(
    source_id = id, revision = revision, prepared = prepared,
    representation = settings$representation,
    passages = vapply(passages, "[[", "", "passage_id"),
    intervals = mapped$intervals), class = "gr_source_map")
  map$hash <- hr_hash(list(map, data$chunk_id, data$text))
  chunks$extra$source_map <- map
  private[[id]] <- list(path = path, text = doc$text, chunks = chunks)
  list(source_id = id, revision = revision, prepared = prepared, state = "prepared",
       coverage = "extracted_text", raw_file_coverage = "unknown", extension = ext,
       operations = c(paste0("extract_", ext), "join_blocks", "greedy_paragraph"),
       passages = passages)
}

#' @export
print.gr_sources <- function(x, ...) {
  items <- x$manifest$sources
  n <- sum(vapply(items, function(s) identical(s$state, "prepared"), logical(1)))
  cat(sprintf("<gr_sources> %d prepared, %d excluded\n", n, length(items) - n))
  invisible(x)
}

#' @export
summary.gr_sources <- function(object, ...) {
  items <- object$manifest$sources
  data.frame(source = object$private$keys,
             state = vapply(items, "[[", "", "state"),
             reason = vapply(items, function(x) x$reason %||% NA_character_, ""),
             passages = vapply(items, function(x) length(x$passages), integer(1)),
             source_id = names(items), row.names = NULL, stringsAsFactors = FALSE)
}

#' @noRd
source_lookup <- function(sources, source, mode) {
  if (!inherits(sources, "gr_sources") || !is_nonblank(source) ||
      !is.environment(sources$private) ||
      !identical(sources$manifest, sources$private$manifest)) {
    gr_abort("Use an unchanged preparation and one source name.", class = "gr_bad_setting")
  }
  id <- source_key(source)
  item <- sources$manifest$sources[[id]]
  if (!identical(item$state, "prepared")) {
    gr_abort("This source is unavailable. Check the manifest.", class = "gr_source_unavailable")
  }
  saved <- sources$private[[id]]
  if (is.null(saved) || (mode == "current" && !identical(item$revision, source_digest(saved$path)))) {
    gr_abort("The file changed or disappeared. Prepare it again.", class = "gr_stale_source")
  }
  list(item = item, saved = saved)
}

#' @rdname gr_prepare_sources
#' @export
gr_source_chunks <- function(sources, source, mode = c("current", "snapshot")) {
  whole_args()
  source_lookup(sources, source, match.arg(mode))$saved$chunks
}


#' @rdname gr_prepare_sources
#' @export
gr_source_projection <- function(sources, source, dir) {
  whole_args()
  source_directory(dir)
  x <- source_lookup(sources, source, "current")
  chunks <- x$saved$chunks
  map <- chunks$extra$source_map
  lines <- c(paste("Source", map$source_id), paste("Revision", map$revision),
             paste("Representation", map$representation),
             paste0("\nPassage ", map$passages, "\n", chunks$chunks$text))
  bytes <- charToRaw(enc2utf8(paste0(paste(lines, collapse = "\n"), "\n")))
  if (length(bytes) > 1e6) {
    gr_abort("The projection exceeds the knowledge tool's 1,000,000 byte limit.",
             class = "gr_bad_setting")
  }
  path <- file.path(dir, paste0("source-", map$prepared, ".txt"))
  con <- tryCatch(suppressWarnings(file(path, open = "wxb")), error = function(e) NULL)
  if (is.null(con)) {
    gr_abort("Choose a writable directory without an existing projection of this source.",
             class = "gr_bad_setting")
  }
  done <- FALSE
  on.exit(if (!done) unlink(path, expand = FALSE), add = TRUE)
  tryCatch({
    if (!Sys.chmod(path, mode = "0600")) {
      gr_abort("Could not set private permissions on the projection.", class = "gr_bad_setting")
    }
    writeBin(bytes, con)
  }, finally = close(con))
  if (!identical(source_digest(path), digest::digest(bytes, algo = "sha256", serialize = FALSE))) {
    gr_abort("The projection is incomplete.", class = "gr_source_unavailable")
  }
  done <- TRUE
  unname(path)
}
