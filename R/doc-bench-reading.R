# doc-bench-reading.R: a frozen, versioned set of reading questions over
# local documents, its verbatim check, and the runner that lets
# hr_experiment() compare reading arms on it.
#
# A reading set holds questions, not documents: each question names its
# document by a path relative to a root folder and records the document's
# MD5, so the documents stay where they are (on this machine) and a changed
# document is caught. Every answerable question carries a reference quote
# that must appear verbatim in the document's text, and every accepted
# answer must appear in its quote: gr_reading_set_verify() checks both
# before a set is used. The primary score is deterministic (the answer
# match of gr_scorer_answer()); the runner also records whether the
# quotations an answer cites are found in the document.

#' Versioned reading sets
#'
#' A reading set is a frozen list of questions over documents that reading
#' experiments are measured on. `gr_reading_set()` builds one from question
#' specifications and gives it a version, the first 12 characters of the
#' hash of its content: change a question, an answer, a quote or a document
#' and the set gets a new version. `gr_reading_set_write()` saves it as
#' `<name>-<version>.json`, and `gr_reading_set_read()` reads it back and
#' refuses a file whose content no longer matches its version (class
#' `gr_reading_set_changed`). `gr_reading_set_verify()` checks every
#' question against its document, and `gr_reading_tasks()` turns the set
#' into tasks for [hr_experiment()] with [gr_experiment_runner()].
#'
#' A specification is a list with `id`, `document` (the document's path
#' relative to `root`), `question`, `answers` (the accepted answers, or
#' `"NOT_IN_DOCUMENT"` for a question the document does not answer) and,
#' for an answerable question, `quote`: one to three sentences of the
#' document that hold the answer, copied verbatim. Optional: `kind` (such as
#' `"number"`, `"name"`, `"phrase"`, `"unanswerable"`), `where` (a note on
#' where in the document the answer is) and `cluster` (the document by
#' default); each is one string, or a number, which is kept as text. The set
#' records each document's MD5, read from `root` when it is built.
#'
#' The documents are not copied into the set: a set over private documents
#' can be kept and shared without them, and is useful only where they are.
#'
#' @param specs A list of question specifications.
#' @param name The set's name: letters, digits, `.`, `_` and `-`.
#' @param root The folder the documents' paths are relative to.
#' @param set A `gr_reading_set`.
#' @param dir The folder to write the set's file into.
#' @param path The path of a set's file.
#' @param x A `gr_reading_set`.
#' @param ... Ignored.
#' @return `gr_reading_set()` and `gr_reading_set_read()` return an object
#'   of class `gr_reading_set`, a list of `name`, `version`, `documents` (a
#'   named list of MD5s) and `specs`. `gr_reading_set_write()` returns the
#'   file's path. `gr_reading_set_verify()` returns a data frame, one row per
#'   question: `id`, `document`, `document_ok` (found, with the recorded
#'   MD5), `quote_verified` (found verbatim in the document's text; `NA` for
#'   an unanswerable question), `answer_in_quote` and `ok`; it warns (class
#'   `gr_reading_set_unverified`) when a row is not `ok`. `gr_reading_tasks()`
#'   returns a named list of tasks. Each has a `hash` made of its question,
#'   answers and quote, the set's name and version, and the content of its
#'   document as it is under `root`, and not of where `root` is:
#'   [hr_experiment()] records a task under it, so an experiment, or a
#'   [gr_route_calibrate()], resumes after the document folder moved and
#'   refuses a question or a document that changed.
#' @seealso [gr_experiment_runner()], [hr_experiment()], [gr_qa_reference()],
#'   `vignette("compare")`, section "The same comparison as an experiment"
#' @family harness
#' @export
#' @examples
#' root <- tempfile("docs-")
#' dir.create(root)
#' writeLines(c("Sheffield produced 12,400 units in 2024.",
#'              "Revenue was 45.2 million dollars."), file.path(root, "report.txt"))
#' set <- gr_reading_set(list(
#'   list(id = "units", document = "report.txt", question = "How many units did Sheffield make?",
#'        answers = "12,400", quote = "Sheffield produced 12,400 units in 2024."),
#'   list(id = "ceo", document = "report.txt", question = "Who is the chief executive?",
#'        answers = "NOT_IN_DOCUMENT")), name = "example", root = root)
#' set
#' gr_reading_set_verify(set, root)
#' unlink(root, recursive = TRUE)
gr_reading_set <- function(specs, name, root) {
  whole_args()
  if (!is_nonblank(name) || !grepl("^[A-Za-z0-9_.-]+$", name)) {
    gr_abort("`name` must use only letters, digits, '.', '_' and '-'.", class = "gr_bad_setting")
  }
  if (!is_nonblank(root) || !dir.exists(root)) {
    gr_abort("`root` must be an existing folder.", class = "gr_bad_setting")
  }
  if (!is.list(specs) || !length(specs)) {
    gr_abort("`specs` must be a non-empty list of question specifications.",
             class = "gr_bad_setting")
  }
  raw <- specs
  specs <- lapply(raw, reading_spec_check)
  ids <- vapply(specs, function(s) s$id, character(1))
  if (anyDuplicated(ids)) {
    gr_abort(sprintf("Question ids in a set must be unique: %s.",
                     paste(unique(ids[duplicated(ids)]), collapse = ", ")),
             class = "gr_bad_setting")
  }
  docs <- unique(vapply(specs, function(s) s$document, character(1)))
  docs <- docs[order(to_utf8(docs), method = "radix")]
  paths <- file.path(root, docs)
  missing <- docs[!file.exists(paths)]
  if (length(missing)) {
    gr_abort(sprintf("Document(s) not found under `root`: %s.", paste(missing, collapse = ", ")),
             class = "gr_file_not_found")
  }
  md5 <- stats::setNames(as.list(unname(tools::md5sum(paths))), docs)
  names(specs) <- NULL
  set <- reading_set_new(name, md5, specs)
  # An earlier version left out a `cluster`, `kind` or `where` that was not
  # text. The set as it was goes along, so an experiment run with it goes on.
  was <- unname(lapply(raw, reading_spec_check, text_only = TRUE))
  if (!identical(was, specs)) attr(set, "was") <- reading_set_new(name, md5, was)
  set
}

#' The set object with its version, from its parts.
#' @noRd
reading_set_new <- function(name, documents, specs) {
  structure(list(name = name, version = reading_set_version(documents, specs),
                 documents = documents, specs = specs),
            class = "gr_reading_set")
}

#' The first 12 characters of the hash of a set's documents and questions.
#' `exact = FALSE` is the hash earlier versions made (see hr_hash()).
#' @noRd
reading_set_version <- function(documents, specs, exact = TRUE) {
  substr(hr_hash(list(documents = documents[order(to_utf8(names(documents)), method = "radix")],
                      specs = specs), exact = exact), 1L, 12L)
}

#' Check one question specification and return it in a fixed form, so the
#' same content always hashes the same. A number or a factor is written as text;
#' `text_only = TRUE` leaves it out, as earlier versions did.
#' @noRd
reading_spec_check <- function(s, text_only = FALSE) {
  if (!is.list(s)) gr_abort("Each question specification must be a list.", class = "gr_bad_setting")
  opts_once(s, "specs")
  str1 <- function(v, nm, id = "?") {
    if (!is_nonblank(v)) {
      gr_abort(sprintf("Question '%s' needs `%s`, one non-blank string.", id, nm),
               class = "gr_bad_setting")
    }
    as.character(v)
  }
  # By exact name: `$` would read `quote_page` for a missing `quote`.
  field <- function(nm) s[[nm, exact = TRUE]]
  id <- str1(field("id"), "id")
  if (!grepl("^[A-Za-z0-9_.-]+$", id)) {
    gr_abort(sprintf("Question id '%s' must use only letters, digits, '.', '_' and '-'.", id),
             class = "gr_bad_setting")
  }
  doc <- gsub("\\\\", "/", str1(field("document"), "document", id))
  if (grepl("^(/|~|[A-Za-z]:)", doc) || any(strsplit(doc, "/", fixed = TRUE)[[1]] == "..")) {
    gr_abort(sprintf("Question '%s': `document` must be a path inside `root`.", id),
             class = "gr_bad_setting")
  }
  answers <- qa_answer_text(field("answers"))
  if (!length(answers) || anyNA(answers) || any(!nzchar(trimws(answers)))) {
    gr_abort(sprintf("Question '%s' needs `answers`: the accepted answers, or NOT_IN_DOCUMENT.",
                     id), class = "gr_bad_setting")
  }
  absent <- vapply(answers, is_not_found, logical(1))
  if (any(absent) && !all(absent)) {
    gr_abort(sprintf("Question '%s' gives both NOT_IN_DOCUMENT and an answer.", id),
             class = "gr_bad_setting")
  }
  quote <- as.character(field("quote") %||% "")
  if (length(quote) != 1L || is.na(quote)) quote <- ""
  if (!all(absent) && !nzchar(trimws(quote))) {
    gr_abort(sprintf("Answerable question '%s' needs `quote`, the passage that holds its answer.",
                     id), class = "gr_bad_setting")
  }
  if (all(absent)) answers <- .NOT_FOUND
  if (length(field("cluster")) > 1L) {
    gr_abort(sprintf("Question '%s': `cluster` must be one value.", id), class = "gr_bad_setting")
  }
  opt <- function(v) {
    if (!text_only && is.atomic(v) && length(v) == 1L && !is.na(v)) v <- qa_answer_text(v)
    if (is_nonblank(v)) as.character(v) else NULL
  }
  out <- list(id = id, document = doc, question = str1(field("question"), "question", id),
              answers = answers, quote = if (nzchar(quote)) quote,
              kind = opt(field("kind")), where = opt(field("where")),
              cluster = opt(field("cluster")) %||% doc)
  out[!vapply(out, is.null, logical(1))]
}

#' @rdname gr_reading_set
#' @export
print.gr_reading_set <- function(x, ...) {
  n_abs <- sum(vapply(x$specs, function(s) identical(s$answers, .NOT_FOUND), logical(1)))
  cat(sprintf("<gr_reading_set> %s, version %s, %d question(s) over %d document(s), %d unanswerable\n",
              x$name, x$version, length(x$specs), length(x$documents), n_abs))
  for (s in utils::head(x$specs, 8L)) {
    cat(sprintf("  %-28s %s\n", s$id, substr(gsub("\\s+", " ", s$question), 1L, 56L)))
  }
  if (length(x$specs) > 8L) cat(sprintf("  ... and %d more\n", length(x$specs) - 8L))
  invisible(x)
}

#' @rdname gr_reading_set
#' @export
gr_reading_set_write <- function(set, dir) {
  if (!inherits(set, "gr_reading_set")) {
    gr_abort("`set` must come from gr_reading_set().", class = "gr_bad_setting")
  }
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  path <- file.path(dir, sprintf("%s-%s.json", set$name, set$version))
  # as_json() reads text with no encoding mark as UTF-8, in every locale.
  writeLines(enc2utf8(as.character(as_json(unclass(set)))), path, useBytes = TRUE)
  path
}

#' @rdname gr_reading_set
#' @export
gr_reading_set_read <- function(path) {
  if (!is_nonblank(path) || !file.exists(path)) {
    gr_abort("`path` must be an existing reading set file.", class = "gr_file_not_found")
  }
  raw <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  if (!is.list(raw) || is.null(raw$specs) || is.null(raw$documents)) {
    gr_abort(sprintf("'%s' is not a reading set file.", path), class = "gr_bad_setting")
  }
  specs <- lapply(raw$specs, reading_spec_check)
  documents <- lapply(raw$documents, as.character)
  set <- reading_set_new(as.character(raw$name), documents, specs)
  # A set written before names holding "=" got a form of their own in
  # hr_hash() carries the earlier hash of the same content. It is not an
  # edited set, and it keeps the version its results are recorded under.
  written <- as.character(raw$version)
  if (identical(written, reading_set_version(documents, specs, exact = FALSE))) {
    set$version <- written
  }
  if (!identical(set$version, written)) {
    stop(structure(class = c("gr_reading_set_changed", "gr_error", "error", "condition"), list(
      message = sprintf(paste0("The reading set in '%s' no longer matches its version %s (its ",
                               "content hashes to %s): it was edited by hand. Rebuild it with ",
                               "gr_reading_set() so it gets a new version."),
                        path, raw$version, set$version), call = NULL)))
  }
  set
}

#' @rdname gr_reading_set
#' @param spec The ingest specification the documents are read with, as
#'   [gr_ingest()] takes it; `NULL` for the defaults. Quotes are checked
#'   against the text it gives, so check with the ingestion the arms use.
#' @export
gr_reading_set_verify <- function(set, root, spec = NULL) {
  if (!inherits(set, "gr_reading_set")) {
    gr_abort("`set` must come from gr_reading_set().", class = "gr_bad_setting")
  }
  if (!is_nonblank(root) || !dir.exists(root)) {
    gr_abort("`root` must be an existing folder.", class = "gr_bad_setting")
  }
  texts <- list()
  doc_ok <- list()
  for (d in names(set$documents)) {
    p <- file.path(root, d)
    ok <- file.exists(p) && identical(unname(tools::md5sum(p)), set$documents[[d]])
    doc_ok[[d]] <- ok
    texts[[d]] <- if (ok) {
      tryCatch(suppressMessages(gr_ingest(p, spec))$text, error = function(e) NA_character_)
    } else NA_character_
  }
  rows <- lapply(set$specs, function(s) {
    txt <- texts[[s$document]]
    absent <- identical(s$answers, .NOT_FOUND)
    qv <- if (absent) NA else if (is.na(txt)) FALSE else
      isTRUE(span_match(s$quote, txt)$verified)
    aq <- if (absent) NA else {
      fq <- fold_answer(s$quote)
      all(vapply(fold_answer(s$answers), contains_answer, logical(1), text = fq))
    }
    data.frame(id = s$id, document = s$document, document_ok = doc_ok[[s$document]],
               quote_verified = qv, answer_in_quote = aq,
               ok = doc_ok[[s$document]] && !isFALSE(qv) && !isFALSE(aq),
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  if (!all(out$ok)) {
    warning(structure(class = c("gr_reading_set_unverified", "warning", "condition"), list(
      message = sprintf("%d of %d question(s) failed the check: %s.", sum(!out$ok), nrow(out),
                        paste(utils::head(out$id[!out$ok], 10L), collapse = ", ")),
      call = NULL)))
  }
  out
}

#' @rdname gr_reading_set
#' @export
gr_reading_tasks <- function(set, root) {
  if (!inherits(set, "gr_reading_set")) {
    gr_abort("`set` must come from gr_reading_set().", class = "gr_bad_setting")
  }
  if (!is_nonblank(root) || !dir.exists(root)) {
    gr_abort("`root` must be an existing folder.", class = "gr_bad_setting")
  }
  root <- normalizePath(root, winslash = "/")
  # A task's identity for hr_experiment(): the question, the set and the
  # document's content, without the folder the document sits in, so the
  # same set under a moved `root` is the same work and an edited document
  # is not. A document that is missing has no content hash (NA).
  doc_names <- unique(vapply(set$specs, function(s) as.character(s$document), character(1)))
  doc_md5 <- stats::setNames(unname(tools::md5sum(file.path(root, doc_names))), doc_names)
  tasks_of <- function(set) lapply(set$specs, function(s) {
    task <- list(id = s$id, cluster = s$cluster, question = s$question,
                 document = file.path(root, s$document), answers = s$answers,
                 quote = s$quote, kind = s$kind, set = set$name,
                 set_version = set$version)
    task$hash <- hr_hash(c(task[setdiff(names(task), "document")],
                           list(document_name = s$document,
                                document_md5 = doc_md5[[s$document]])))
    # The checksum already contributes to the task hash. Keep it separately
    # so a caller can reuse the tasks without relying on a stale file.
    structure(task, class = "gr_reading_task",
              hr_input_md5 = c(document = doc_md5[[s$document]]))
  })
  out <- tasks_of(set)
  was <- attr(set, "was", exact = TRUE)
  if (!is.null(was)) {
    out <- Map(function(t, w) structure(t, hr_hash_was = w$hash), out, tasks_of(was))
  }
  names(out) <- vapply(set$specs, function(s) s$id, character(1))
  out
}

#' Older tasks carry a hash but no separately verifiable checksum.
#' Reject them before a resume can reuse their earlier results.
#' @noRd
#' @export
exp_input_md5.gr_reading_task <- function(task) {
  input <- attr(task, "hr_input_md5", exact = TRUE)
  if (!is.character(input) || !identical(names(input), "document")) {
    gr_abort("Rebuild saved reading tasks with gr_reading_tasks() to check the document.",
             class = "hr_experiment_changed")
  }
  input
}

#' A reading task can be used directly, without experiment preflight.
#' Check at entry and after reading, before saving an answer.
#' @noRd
reading_check_input <- function(task) {
  expected <- exp_input_md5.gr_reading_task(task)
  path <- task[["document"]]
  if (!is_nonblank(expected) || !is_nonblank(path) ||
      !identical(unname(expected), unname(tools::md5sum(path)))) {
    gr_abort(paste("The reading task has no verified current document.",
                   "Check the file and rebuild the tasks with gr_reading_tasks()."),
             class = c("hr_experiment_input_changed", "hr_experiment_changed"))
  }
  invisible(NULL)
}

#' An experiment runner for reading arms
#'
#' `gr_experiment_runner()` returns the `runner` [hr_experiment()] calls to
#' run one reading arm on one question of a reading set: an arm is an
#' [hr_arm()], such as [gr_arm()] makes, and a task is one of
#' [gr_reading_tasks()]. Each run answers the question from the document
#' with the arm, under its own caps, and is scored by
#' [gr_scorer_answer()] against the set's answers.
#'
#' The runner checks the document before creating the client and again
#' before saving the answer. A changed or missing file raises
#' `hr_experiment_changed`. Rebuild older saved task objects with
#' [gr_reading_tasks()] to attach the checksum. Unchanged inputs keep
#' their earlier task hashes. Keep the files stable during a run. These
#' checks cannot detect an edit undone between them. If the file changes
#' during a run, [hr_experiment()] saves the other results in that batch,
#' counts the affected attempt as interrupted and stops. Restore the
#' original input before resuming or start a new experiment with new tasks.
#'
#' Besides the score, a run records whether the evidence its answer cites
#' is in the document: `evidence_spans` is how many spans it cites,
#' `evidence_checked` how many of them are quotations that could be checked,
#' and `evidence_verified` the share of the checked ones found. The kinds
#' of span are those of [gr_verify_evidence()]: a span that is a chunk's own
#' answer and not a quotation (what the `map_reduce`, `refine` and
#' `hierarchical` readers cite) is not checked, so `evidence_verified` is
#' `NA` for an answer that cites no quotation, as it is for one that cites
#' nothing: compare the share between arms only where both have spans
#' checked. A reader's own passage is compared whole, and a quotation its
#' reader refused for an extracted value (found, but not stating the value)
#' stays not found. Unlike [gr_verify_evidence()], which checks a span
#' against the chunk it cites, a span here is checked against the text its
#' reader recorded for it and otherwise against the whole document as
#' [gr_ingest()] reads it by default: it counts as found when it is anywhere
#' in that text, which for an arm with another cleaner may not be the text
#' the arm read. A run also records the tokens and calls it used, and its
#' answer and trace in `run_dir` (`answer.json`, `trace.json`). It writes
#' its running spend to `spent_usd.txt`, so a run that fails is still
#' counted against the experiment's budget. If a paid request has no
#' known price, the run reports `NA` for spending. See [hr_experiment()]
#' for how the budget counts a run of unknown cost.
#'
#' For an agentic read of [gr_source_chunks()], `answer.json` also
#' records the revision, passage IDs and confirmed UTF-8 byte ranges
#' under `source_views`. Search snippets have no exact interval.
#' The prepared file must match the experiment input.
#'
#' `delivered_coverage`, `delivered_whole`, `delivered_cut` and
#' `delivered_snippet_only` count only results included in a subsequent
#' request with a successful reply. A read at the step limit can count
#' as a tool return without reaching such a request. Here `"unseen"`
#' means no confirmed delivery. A failed request may still have sent
#' text, and a successful cached reply need not involve a network.
#'
#' The run records the answer's logical `partial` flag (`NA` if absent).
#' `chunks_prepared` counts the chunks supplied to [gr_read()]. The agentic
#' reader counts each chunk once. `chunks_whole` counts full reads and
#' `chunks_cut` counts reads limited to a prefix. `chunks_snippet_only`
#' counts chunks seen only through search, even if a short chunk fits
#' in a snippet. A full read takes precedence over both other views.
#' Overlapping chunks keep their separate IDs.
#' `read_coverage` is `"empty"` for zero prepared chunks, `"unseen"` when
#' tools returned none of the prepared text, `"all_prepared_chunks"` when
#' every chunk was returned whole, and `"incomplete"` for other measured
#' views. It is `"unknown"` when exposure was not measured. Unavailable
#' counts are `NA`. Coverage describes the prepared chunks and is recorded
#' separately from answer accuracy, including on a partial answer.
#'
#' The seed is the draw index of every request of the run, so a client with
#' a response cache asks again for each seed and answers a repeat of the
#' same seed from the cache. Seed 0 is an ordinary request.
#'
#' Caps are on by default. A person may raise one, or switch it off with
#' `Inf`, on purpose.
#'
#' @param client The client every run uses, or a function `(arm, seed)`
#'   that returns one.
#' @param max_usd The most one run may spend, in US dollars.
#' @param max_calls The most model calls one run may make.
#' @return A function `(arm, task, seed, run_dir)` returning the run's
#'   record: `correct`, `status` (`"passed"`, `"failed"` or `"budget"`),
#'   `failure_kind`, `spent_usd`, `calls`, `tokens_in`, `tokens_out`,
#'   `tokens_cached`, `seconds`, `evidence_spans`, `evidence_checked` and
#'   `evidence_verified`, plus the partial flag and coverage fields above.
#' @seealso [gr_reading_set()], [hr_experiment()], [gr_arm()],
#'   `vignette("compare")`, section "The same comparison as an experiment"
#' @family harness
#' @export
#' @examples
#' root <- tempfile("docs-")
#' dir.create(root)
#' writeLines("Sheffield produced 12,400 units in 2024.", file.path(root, "report.txt"))
#' set <- gr_reading_set(list(list(
#'   id = "units", document = "report.txt", question = "How many units?",
#'   answers = "12,400", quote = "Sheffield produced 12,400 units in 2024.")),
#'   name = "example", root = root)
#' runner <- gr_experiment_runner(
#'   hr_mock_client(function(m, p) "Sheffield produced 12,400 units."))
#' ex <- hr_experiment(list(fast = gr_arm("fast")), gr_reading_tasks(set, root), runner,
#'                     dir = tempfile("reading-"))
#' ex[, c("arm", "task", "correct", "status")]
#' unlink(root, recursive = TRUE)
gr_experiment_runner <- function(client, max_usd = 0.5, max_calls = 50) {
  whole_args()
  force(client)
  for (nm in c("max_usd", "max_calls")) {
    v <- get(nm)
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v <= 0) {
      gr_abort(sprintf("`%s` must be one positive number, or Inf to switch the cap off.", nm),
               class = "gr_bad_setting")
    }
  }
  # For the message of a refusal (governor_set_by()). gr_route_calibrate() puts
  # its own arguments here.
  asked <- c(max_cost_usd = "`max_usd` of gr_experiment_runner()",
             max_calls = "`max_calls` of gr_experiment_runner()")
  runner <- function(arm, task, seed, run_dir) {
    if (!inherits(arm, "hr_arm")) {
      gr_abort("Each arm of a reading experiment must be an hr_arm(), such as gr_arm() makes.",
               class = "gr_bad_setting")
    }
    if (!inherits(task, "gr_reading_task")) {
      gr_abort("Each task of a reading experiment must come from gr_reading_tasks().",
               class = "gr_bad_setting")
    }
    # The session's reserve is meant for the session's limits. A run's own caps
    # hold it back only where they are larger.
    hold <- function(name, cap) if (hr_options(name) < cap) hr_options(name) else 0
    gov <- hr_governor(max_cost_usd = max_usd, max_calls = max_calls,
                       reserve_usd = hold("reserve_usd", max_usd), reserve_calls = hold("reserve_calls", max_calls))
    attr(gov, "set_by") <- c(asked, max_tokens_total = "hr_options(max_tokens_total =)",
                             max_output_tokens = "hr_options(max_output_tokens =)")
    tr <- hr_trace(purpose = "reading run", governor = gov,
                   meta = list(task = task$id, arm = arm$name, seed = seed))
    # Each seed is a draw of its own on every request, so a response cache
    # does not answer a second seed with the first one's reply.
    tr$draw_index <- as.integer(seed)
    started <- Sys.time()
    spent_file <- file.path(run_dir, "spent_usd.txt")
    spend <- function() {
      cost <- tryCatch(hr_trace_cost(tr), error = function(e) NULL)
      if (is.null(cost) || anyNA(cost$usd)) return(NA_real_)
      as.numeric(tr$spent_usd %||% 0)
    }
    on.exit(writeLines(format(spend(), digits = 10, decimal.mark = "."), spent_file), add = TRUE)
    reading_check_input(task)
    tryCatch({
      cl <- if (is.function(client) && !inherits(client, "gr_client")) client(arm, seed) else client
      item <- list(question = task$question, document = task$document)
      ctx <- list(client = cl, trace = tr, params = arm$params, draw_index = as.integer(seed),
                  governor = gov)
      out <- tryCatch(whole_values(arm$run(item, ctx)), hr_budget_refused = function(e) {
        structure(list(answer = .NOT_FOUND, partial = TRUE,
                       notes = list(limit_refused = conditionMessage(e))), class = "gr_answer")
      })
      views <- source_experiment_views(out, task$document)
      score <- gr_scorer_answer()$fn(item, out, task$answers)
      # The arm's own ingest specification, where the arm carries one.
      ev <- reading_evidence_check(out, task$document, attr(arm, "gr_ingest", exact = TRUE))
    }, error = function(e) {
      # A changed input can itself cause the reader to fail. Keep this
      # attempt retryable even when the reader never returned an answer.
      reading_check_input(task)
      stop(e)
    })
    reading_check_input(task)
    cost <- tryCatch(hr_trace_cost(tr), error = function(e) NULL)
    tok <- function(col) {
      if (is.null(cost) || !nrow(cost) || !col %in% names(cost)) return(0L)
      n <- sum(as.numeric(cost[[col]]), na.rm = TRUE)
      # A double when the total is too large for an integer.
      if (n <= .Machine$integer.max) as.integer(n) else n
    }
    status <- if (identical(score$failure_kind, "budget_stop")) "budget"
              else if (isTRUE(score$correct)) "passed" else "failed"
    answer_text <- tryCatch(as.character(output_text(out)), error = function(e) NA_character_)
    coverage <- reading_coverage(out)
    saved <- list(task = task$id, arm = arm$name, seed = seed, answer = answer_text,
                  correct = score$correct, failure_kind = score$failure_kind,
                  evidence_spans = ev$n, evidence_checked = ev$checked, evidence_verified = ev$share)
    if (!is.null(views)) saved$source_views <- views
    jsonlite::write_json(c(saved, coverage), file.path(run_dir, "answer.json"),
                         auto_unbox = TRUE, null = "null", na = "null", pretty = TRUE)
    tryCatch(hr_trace_save(tr, file.path(run_dir, "trace.json")), error = function(e) NULL)
    result <- list(
      correct = score$correct, status = status,
      failure_kind = score$failure_kind %||% NA_character_,
      spent_usd = spend(),
      calls = length(Filter(function(s) !is.null(s$model), tr$steps)),
      tokens_in = tok("paid_in"), tokens_out = tok("paid_out"),
      tokens_cached = tok("paid_cached_in"),
      seconds = round(as.numeric(difftime(Sys.time(), started, units = "secs")), 2),
      evidence_spans = ev$n, evidence_checked = ev$checked, evidence_verified = ev$share)
    c(result, coverage)
  }
  attr(runner, "details") <- list(kind = "reading", client = client, max_usd = max_usd,
                                  max_calls = max_calls)
  runner
}

#' Scalar reading measurements for both the saved answer and the experiment.
#' @noRd
reading_coverage <- function(out) {
  partial <- if (is.list(out)) out[["partial", exact = TRUE]]
  n <- if (inherits(out, "gr_answer") && is.list(out)) out[["chunks_prepared"]]
  if (!is.integer(n) || is.object(n) || length(n) != 1L || is.na(n) || n < 0L) n <- NA_integer_
  measure <- function(field) {
    views <- if (!is.na(n)) out[[field]]
    if (identical(n, 0L)) views <- c(whole = 0L, cut = 0L, snippet = 0L)
    if (!is.integer(views) || is.object(views) ||
        !identical(names(views), c("whole", "cut", "snippet")) ||
        anyNA(views) || any(views < 0L) || sum(views) > n) {
      return(list("unknown", NA_integer_, NA_integer_, NA_integer_))
    }
    coverage <- if (n == 0L) "empty"
                else if (sum(views) == 0L) "unseen"
                else if (views[["whole"]] == n) "all_prepared_chunks"
                else "incomplete"
    list(coverage, views[["whole"]], views[["cut"]], views[["snippet"]])
  }
  returned <- measure("tool_chunk_counts")
  delivered <- measure("delivered_chunk_counts")
  list(partial = if (identical(partial, TRUE) || identical(partial, FALSE)) partial else NA,
       read_coverage = returned[[1L]], chunks_prepared = as.integer(n),
       chunks_whole = returned[[2L]], chunks_cut = returned[[3L]],
       chunks_snippet_only = returned[[4L]], delivered_coverage = delivered[[1L]],
       delivered_whole = delivered[[2L]], delivered_cut = delivered[[3L]],
       delivered_snippet_only = delivered[[4L]])
}

#' How many evidence spans an answer cites, how many of them are quotations
#' that could be checked, and the share of those found in the text they were
#' taken from.
#'
#' The kinds are gr_verify_evidence()'s. A row's kind is its own `kind`, or the
#' reader's (.gr_evidence_kind) for a table without one, or "verbatim" for a
#' reader nothing is known of. An "answer" row (a chunk's or a round's own
#' answer, as map_reduce, refine and hierarchical cite) is not a quotation
#' and is not checked: counted as a quotation that failed, it put those
#' readers near 0 whatever they answered, and the share could not be
#' compared between arms. A "verbatim" row is compared whole, as the chunk's
#' own text is. An "extracted" row with a `field` that its reader stored as
#' not verified stays not found, as it does in gr_verify_evidence(): the
#' reader checked that the quotation states the value
#' (quote_backs_value()), which a span check cannot, so found again from the
#' span alone it would count as verified here and not on the answer.
#'
#' What is not gr_verify_evidence()'s: that checks a row against the chunk it
#' cites, and a row with no `source_text` is checked here against the whole
#' document, so a quotation counts as found when it is anywhere in it.
#'
#' A row is checked against its own `source_text` where the reader recorded
#' one, the text the arm read, and otherwise against the document as
#' `ingest` reads it (an ingest specification; NULL is gr_ingest()'s
#' default).
#' @return `list(n, checked, share)`: the spans cited, those checked, and the
#'   share of the checked ones found. `share` is NA when none could be
#'   checked: none cited, none a quotation, or no text to check against.
#' @noRd
reading_evidence_check <- function(out, document, ingest = NULL) {
  ev <- if (is.list(out)) out$evidence else NULL
  none <- list(n = 0L, checked = 0L, share = NA_real_)
  if (!is.data.frame(ev) || !"text" %in% names(ev) || !nrow(ev)) return(none)
  spans <- as.character(ev$text)
  cited <- !is.na(spans) & nzchar(trimws(spans))
  if (!any(cited)) return(none)
  kind <- if (!is.null(ev$kind)) as.character(ev$kind) else {
    k <- unname(.gr_evidence_kind[as_chr1(out$reader, "")])
    rep(if (is.na(k)) "verbatim" else k, nrow(ev))
  }
  sources <- if (!is.null(ev$source_text)) as.character(ev$source_text)
             else rep(NA_character_, nrow(ev))
  check <- cited & !is.na(kind) & kind != "answer"
  if (any(check & is.na(sources))) {
    txt <- tryCatch(as_chr1(suppressMessages(gr_ingest(document, ingest))$text, NA_character_),
                    error = function(e) NA_character_)
    sources[is.na(sources)] <- txt
  }
  found <- vapply(which(check), function(i) {
    span_match(spans[i], sources[i], whole = identical(kind[i], "verbatim"))$verified
  }, logical(1))
  # The reader's refusal of a quotation for an extracted value stands.
  stored <- ev[["verified"]]
  field <- ev[["field"]]
  if (!is.null(stored) && !is.null(field)) {
    refused <- kind %in% "extracted" & !is.na(field) & as.logical(stored) %in% FALSE
    found[refused[check]] <- FALSE
  }
  # A span with no text to check against is not a quotation that failed.
  found <- found[!is.na(found)]
  list(n = sum(cited), checked = length(found),
       share = if (length(found)) mean(found) else NA_real_)
}
