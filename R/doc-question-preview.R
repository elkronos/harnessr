#' Preview one document question without sending it
#'
#' \code{gr_read_preview()} uses the saved source metadata and your settings.
#' It does not open the original file, read passages or call a model.
#' Print the result for a short explanation or inspect its fields.
#'
#' \code{gr_check_preview()} needs fresh permission to read locally on
#' every call. It compares the preview with the current inputs, checks
#' the original file against the saved revision and assembles the prompt
#' in memory. It stops if any passage would be left out or the requested
#' output limit would have to shrink. The token count is an estimate.
#'
#' Neither step takes a client, sends text, issues requests or grants
#' permission to [gr_read()]. A separate read has its own client, budget
#' and settings. An offline check cannot predict provider behaviour,
#' retries or whether a governor will admit a request.
#'
#' @param sources An unchanged object from [gr_prepare_sources()] in a
#'   trusted R session. Use the same object for both steps.
#' @param source Name of one prepared source.
#' @param question One nonblank question.
#' @param spec A [gr_read_spec()] for the built-in \code{"stuff"} reader.
#'   Set \code{model} and \code{on_overflow = "error"}. Use a plain text
#'   answer, the built-in heuristic tokenizer and at most one fixed effort.
#' @param preview The result of \code{gr_read_preview()} for these inputs.
#' @param ... Reserved. Name \code{allow_local} in full.
#' @param allow_local Set to \code{TRUE} to check the file and assemble
#'   the request locally this time. By default the check stops before
#'   reading the file.
#' @return A \code{gr_read_preview} list. The source, its location and
#'   question use hashes. The model ID is visible. Keep the record private
#'   if these values could identify your inputs. The \code{call} field is
#'   from [hr_preview_call()]. Only a local check fills in the request hash
#'   and input count. Missing prices leave the estimate unknown. When an
#'   HTTP client would send a reasoning model a higher output limit than the
#'   one you set, the printed text gives that limit and, once checked, the
#'   cost at it.
#' @seealso [gr_prepare_sources()] for the sources, [gr_read()] with the chunks
#'   of [gr_source_chunks()] to send the question, [gr_read_spec()],
#'   [hr_preview_call()],
#'   `vignette("readers")`, section "Check a question before sending any text"
#' @examples
#' f <- tempfile(fileext = ".txt")
#' writeLines("Keep the leading zeros in 0017.", f)
#' sources <- gr_prepare_sources(c(invoices = f))
#' client <- hr_mock_client()
#' spec <- gr_read_spec("stuff", model = "mock-model", on_overflow = "error")
#' question <- "Which digits should I keep?"
#' plan <- gr_read_preview(sources, "invoices", question, spec)
#' print(plan)
#' check <- gr_check_preview(plan, sources, "invoices", question, spec, allow_local = TRUE)
#' print(check)
#' length(client$calls())
#' unlink(f)
#' @export
gr_read_preview <- function(sources, source, question, spec) {
  whole_args()
  force(sources)
  force(source)
  force(question)
  force(spec)
  item <- preview_source(sources, source)
  settings <- preview_read_spec(spec)
  if (!is.character(question) || !is.null(attributes(question)) || !is_nonblank(to_utf8(question))) {
    gr_abort("Give one plain, nonblank question.", class = "gr_bad_setting")
  }
  call <- hr_preview_call(settings$model, settings$max_answer_tokens,
                          settings$effort, settings$temperature)
  structure(list(format = 1L, reader = "stuff", role = "reader", source = item,
                 question = hr_hash(to_utf8(question)), settings = hr_hash(settings),
                 scope = "question_and_all_prepared_passages", on_overflow = "error",
                 destination = "local_only", switch = FALSE, call = call,
                 checked = FALSE), class = "gr_read_preview")
}

#' @rdname gr_read_preview
#' @export
gr_check_preview <- function(preview, sources, source, question, spec, ..., allow_local = FALSE) {
  whole_args()
  if (...length() || !identical(allow_local, TRUE)) {
    gr_abort("Set allow_local = TRUE to check this file locally.", class = "gr_preview_denied")
  }
  # Force the supplied record before deriving the current one. Never take
  # any settings or permission from it.
  force(preview)
  current <- gr_read_preview(sources, source, question, spec)
  if (!identical(current, preview)) {
    gr_abort("The preview no longer matches. Preview the question again.", class = "gr_stale_preview")
  }
  chunks <- gr_source_chunks(sources, source, mode = "current")
  map <- validate_read_chunks(chunks)
  if (!identical(map$prepared, current$source$prepared) ||
      !identical(map$source_id, current$source$source_id) ||
      !identical(map$revision, current$source$revision)) {
    gr_abort("The prepared passages do not match the preview.", class = "gr_stale_source")
  }
  d <- chunks$chunks
  question <- to_utf8(question)
  fit <- stuff_fit(d, question, spec)$fit
  if (length(fit$dropped) || !length(fit$idx)) {
    gr_abort("The whole document does not fit in one request.", class = "gr_overflow")
  }
  messages <- stuff_messages(d[fit$idx, , drop = FALSE], question, spec)
  current$call <- hr_preview_call(spec$model, spec$max_answer_tokens, spec$effort,
                                  spec$temperature, messages)
  current$checked <- TRUE
  current
}

#' @noRd
preview_source <- function(sources, source) {
  bad <- function() {
    gr_abort("Use an unchanged preparation and one source name.", class = "gr_bad_setting")
  }
  if (!identical(attributes(sources), list(names = c("manifest", "private"), class = "gr_sources")) ||
      typeof(sources) != "list" || !is.character(source) || !is.null(attributes(source)) ||
      !is_nonblank(source)) bad()
  id <- source_key(source)
  handle <- unclass(sources)
  store <- handle$private
  if (!is.environment(store) || is.object(store) || !environmentIsLocked(store) ||
      !exists("manifest", store, inherits = FALSE) || bindingIsActive("manifest", store) ||
      !identical(handle$manifest, store$manifest)) bad()
  record <- function(x) {
    typeof(x) == "list" && identical(names(attributes(x)), "names") &&
      !anyNA(names(x)) && !anyDuplicated(names(x))
  }
  manifest <- handle$manifest
  if (!record(manifest) || !record(manifest[["sources"]])) bad()
  item <- manifest[["sources"]][[id]]
  if (!is.null(item) && !record(item)) bad()
  if (!identical(item[["state"]], "prepared")) {
    gr_abort("This source is unavailable. Check the manifest.", class = "gr_source_unavailable")
  }
  if (!exists(id, store, inherits = FALSE) || bindingIsActive(id, store)) bad()
  saved <- store[[id]]
  if (!record(saved)) bad()
  path <- saved[["path"]]
  hash <- function(x) {
    is.character(x) && is.null(attributes(x)) && length(x) == 1L && !is.na(x) &&
      grepl("^[0-9a-f]{64}\\z", x, perl = TRUE)
  }
  if (!identical(item[["source_id"]], id) || !hash(item[["revision"]]) ||
      !hash(item[["prepared"]]) || !is.list(item[["passages"]]) ||
      is.object(item[["passages"]]) || !length(item[["passages"]]) ||
      !is.null(attributes(path)) || !is_nonblank(path)) bad()
  list(source_id = id, revision = item$revision, prepared = item$prepared,
       location = hr_hash(path), passages = length(item$passages))
}

#' @noRd
preview_read_spec <- function(spec) {
  bad <- function() {
    gr_abort(paste("Use the built-in stuff reader, an explicit model, on_overflow = 'error'",
                   "and plain text settings without extensions."), class = "gr_bad_setting")
  }
  if (typeof(spec) != "list" || !identical(attr(spec, "class"), "gr_read_spec")) bad()
  x <- unclass(spec)
  # Only scalar data from the plain text spec. In particular an extension
  # cannot run its own hashing, validation or prompt code during a preview.
  base <- c("reader", "model", "temperature", "max_answer_tokens", "max_chunk_tokens",
            "max_summary_tokens", "top_k", "min_score", "mmr", "context_order", "restate",
            "rerank_candidates", "rerank_min_score", "fan_in", "max_levels", "max_rounds",
            "preview_tokens", "members", "cite", "skim_model", "summary_model", "parallel",
            "delay_between_calls", "on_overflow")
  plain <- function(z) {
    is.null(z) || (is.null(attributes(z)) && typeof(z) %in% c("character", "logical", "integer", "double") &&
                     length(z) == 1L && !is.na(z))
  }
  if (!identical(names(attributes(x)), "names") || anyDuplicated(names(x)) ||
      !all(base %in% names(x)) || !all(names(x) %in% c(base, "effort", "premise", "restate_tokens")) ||
      !all(vapply(x, plain, logical(1))) || !identical(x$reader, "stuff") ||
      !identical(x$on_overflow, "error") || !is_nonblank(x$model) ||
      !is.logical(x$cite) || !is.null(x$members) || !isFALSE(x$parallel) ||
      (!is.null(x$premise) && !is.logical(x$premise)) ||
      !isTRUE(x$restate %in% c("never", "always", "auto", "window")) ||
      !is.integer(x$max_answer_tokens) || x$max_answer_tokens < 16L || x$max_answer_tokens > 1e6 ||
      (!is.null(x$restate_tokens) && (!is.integer(x$restate_tokens) || x$restate_tokens < 0L ||
                                      x$restate_tokens > 1e6)) ||
      !identical(registry_get("reader", "stuff", expected_get = reader_registry)[["fn"]], read_stuff)) bad()
  x
}

#' @export
print.gr_read_preview <- function(x, ...) {
  call <- x$call
  effort <- if (is.null(call$effort)) "omitted" else call$effort
  n <- x$source$passages
  scope <- if (n == 1L) "one prepared passage" else sprintf("all %d prepared passages", n)
  cat(sprintf("One question and %s. Stop if they do not fit.\n", scope))
  cat(sprintf("Fixed model %s, effort %s, at most %d output tokens.\n",
              call$model, effort, call$max_output))
  # A reasoning model is sent room for its reasoning on top of a low limit,
  # and that can all be billed. A preview saved by an earlier version does not say.
  raised <- isTRUE(call$sent_max_output > call$max_output)
  if (raised) {
    cat(sprintf("An HTTP client raises that limit to %s%d tokens, to leave room for reasoning.\n",
                if (x$checked) "" else "as many as ", call$sent_max_output))
  }
  if (x$checked) {
    cat(sprintf("Checked locally. About %d input tokens.\n", call$prompt_tokens))
  } else {
    cat("File and fit unchecked. Use gr_check_preview() to check locally.\n")
  }
  if (!call$priced) cat("Cost unknown. A price is missing.\n")
  else if (!x$checked) cat("Cost unknown until a local check.\n")
  else {
    cat(sprintf("Estimated cost at the output limit is %s US dollars for one request.\n",
                format(call$estimate_usd, digits = 4L, scientific = FALSE)))
    if (raised) {
      cat(sprintf("At the raised limit it is %s US dollars. Plan for this one over HTTP.\n",
                  format(call$sent_estimate_usd, digits = 4L, scientific = FALSE)))
    }
    if (!is.na(call$as_of)) cat(sprintf("Prices as of %s.\n", call$as_of))
  }
  cat("Local only. Nothing sent. No spending approved.\n")
  invisible(x)
}
