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
# evidence an answer cites is found verbatim in the document.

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
#' default). The set records each document's MD5, read from `root` when it
#' is built.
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
#'   returns a named list of tasks.
#' @seealso [gr_experiment_runner()], [hr_experiment()], [gr_qa_reference()]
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
  specs <- lapply(specs, reading_spec_check)
  ids <- vapply(specs, function(s) s$id, character(1))
  if (anyDuplicated(ids)) {
    gr_abort(sprintf("Question ids in a set must be unique: %s.",
                     paste(unique(ids[duplicated(ids)]), collapse = ", ")),
             class = "gr_bad_setting")
  }
  docs <- sort(unique(vapply(specs, function(s) s$document, character(1))), method = "radix")
  paths <- file.path(root, docs)
  missing <- docs[!file.exists(paths)]
  if (length(missing)) {
    gr_abort(sprintf("Document(s) not found under `root`: %s.", paste(missing, collapse = ", ")),
             class = "gr_file_not_found")
  }
  md5 <- stats::setNames(as.list(unname(tools::md5sum(paths))), docs)
  names(specs) <- NULL
  reading_set_new(name, md5, specs)
}

#' The set object with its version, from its parts.
#' @noRd
reading_set_new <- function(name, documents, specs) {
  structure(list(name = name, version = reading_set_version(documents, specs),
                 documents = documents, specs = specs),
            class = "gr_reading_set")
}

#' The first 12 characters of the hash of a set's documents and questions.
#' @noRd
reading_set_version <- function(documents, specs) {
  substr(hr_hash(list(documents = documents[sort(names(documents), method = "radix")],
                      specs = specs)), 1L, 12L)
}

#' Check one question specification and return it in a fixed form, so the
#' same content always hashes the same.
#' @noRd
reading_spec_check <- function(s) {
  if (!is.list(s)) gr_abort("Each question specification must be a list.", class = "gr_bad_setting")
  str1 <- function(v, nm, id = "?") {
    if (!is_nonblank(v)) {
      gr_abort(sprintf("Question '%s' needs `%s`, one non-blank string.", id, nm),
               class = "gr_bad_setting")
    }
    as.character(v)
  }
  id <- str1(s$id, "id")
  if (!grepl("^[A-Za-z0-9_.-]+$", id)) {
    gr_abort(sprintf("Question id '%s' must use only letters, digits, '.', '_' and '-'.", id),
             class = "gr_bad_setting")
  }
  doc <- gsub("\\\\", "/", str1(s$document, "document", id))
  if (grepl("^(/|~|[A-Za-z]:)", doc) || any(strsplit(doc, "/", fixed = TRUE)[[1]] == "..")) {
    gr_abort(sprintf("Question '%s': `document` must be a path inside `root`.", id),
             class = "gr_bad_setting")
  }
  answers <- as.character(unlist(s$answers))
  if (!length(answers) || anyNA(answers) || any(!nzchar(trimws(answers)))) {
    gr_abort(sprintf("Question '%s' needs `answers`: the accepted answers, or NOT_IN_DOCUMENT.",
                     id), class = "gr_bad_setting")
  }
  absent <- vapply(answers, is_not_found, logical(1))
  if (any(absent) && !all(absent)) {
    gr_abort(sprintf("Question '%s' gives both NOT_IN_DOCUMENT and an answer.", id),
             class = "gr_bad_setting")
  }
  quote <- as.character(s$quote %||% "")
  if (length(quote) != 1L || is.na(quote)) quote <- ""
  if (!all(absent) && !nzchar(trimws(quote))) {
    gr_abort(sprintf("Answerable question '%s' needs `quote`, the passage that holds its answer.",
                     id), class = "gr_bad_setting")
  }
  if (all(absent)) answers <- .NOT_FOUND
  opt <- function(v) if (is_nonblank(v)) as.character(v) else NULL
  out <- list(id = id, document = doc, question = str1(s$question, "question", id),
              answers = answers, quote = if (nzchar(quote)) quote,
              kind = opt(s$kind), where = opt(s$where), cluster = opt(s$cluster) %||% doc)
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
  txt <- jsonlite::toJSON(unclass(set), auto_unbox = TRUE, pretty = TRUE, null = "null",
                          digits = NA)
  writeLines(enc2utf8(as.character(txt)), path, useBytes = TRUE)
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
  specs <- lapply(raw$specs, function(s) {
    s$answers <- as.character(unlist(s$answers))
    reading_spec_check(s)
  })
  documents <- lapply(raw$documents, as.character)
  set <- reading_set_new(as.character(raw$name), documents, specs)
  if (!identical(set$version, as.character(raw$version))) {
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
  out <- lapply(set$specs, function(s) {
    structure(list(id = s$id, cluster = s$cluster, question = s$question,
                   document = file.path(root, s$document), answers = s$answers,
                   quote = s$quote, kind = s$kind, set = set$name,
                   set_version = set$version),
              class = "gr_reading_task")
  })
  names(out) <- vapply(set$specs, function(s) s$id, character(1))
  out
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
#' Besides the score, a run records whether the evidence its answer cites
#' is in the document verbatim (`evidence_verified`, the share of its
#' evidence spans found; `NA` when it cites none), the tokens and calls it
#' used, and its answer and trace in `run_dir` (`answer.json`,
#' `trace.json`). It writes its running spend to `spent_usd.txt`, so a run
#' that fails is still counted against the experiment's budget.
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
#'   `tokens_cached`, `seconds`, `evidence_spans` and `evidence_verified`.
#' @seealso [gr_reading_set()], [hr_experiment()], [gr_arm()]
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
  force(client)
  for (nm in c("max_usd", "max_calls")) {
    v <- get(nm)
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v <= 0) {
      gr_abort(sprintf("`%s` must be one positive number, or Inf to switch the cap off.", nm),
               class = "gr_bad_setting")
    }
  }
  function(arm, task, seed, run_dir) {
    if (!inherits(arm, "hr_arm")) {
      gr_abort("Each arm of a reading experiment must be an hr_arm(), such as gr_arm() makes.",
               class = "gr_bad_setting")
    }
    if (!inherits(task, "gr_reading_task")) {
      gr_abort("Each task of a reading experiment must come from gr_reading_tasks().",
               class = "gr_bad_setting")
    }
    cl <- if (is.function(client) && !inherits(client, "gr_client")) client(arm, seed) else client
    gov <- hr_governor(max_cost_usd = max_usd, max_calls = max_calls)
    tr <- hr_trace(purpose = "reading run", governor = gov,
                   meta = list(task = task$id, arm = arm$name, seed = seed))
    started <- Sys.time()
    spent_file <- file.path(run_dir, "spent_usd.txt")
    on.exit(writeLines(format(tr$spent_usd %||% 0, digits = 10), spent_file), add = TRUE)
    item <- list(question = task$question, document = task$document)
    ctx <- list(client = cl, trace = tr, params = arm$params, draw_index = as.integer(seed),
                governor = gov)
    out <- tryCatch(arm$run(item, ctx), hr_budget_refused = function(e) {
      structure(list(answer = .NOT_FOUND, partial = TRUE,
                     notes = list(limit_refused = conditionMessage(e))), class = "gr_answer")
    })
    score <- gr_scorer_answer()$fn(item, out, task$answers)
    ev <- reading_evidence_check(out, task$document)
    cost <- tryCatch(hr_trace_cost(tr), error = function(e) NULL)
    tok <- function(col) {
      if (is.null(cost) || !nrow(cost) || !col %in% names(cost)) 0L
      else as.integer(sum(as.numeric(cost[[col]]), na.rm = TRUE))
    }
    status <- if (identical(score$failure_kind, "budget_stop")) "budget"
              else if (isTRUE(score$correct)) "passed" else "failed"
    answer_text <- tryCatch(as.character(output_text(out)), error = function(e) NA_character_)
    jsonlite::write_json(list(task = task$id, arm = arm$name, seed = seed, answer = answer_text,
                              correct = score$correct, failure_kind = score$failure_kind,
                              evidence_verified = ev$share),
                         file.path(run_dir, "answer.json"), auto_unbox = TRUE, null = "null",
                         na = "null", pretty = TRUE)
    tryCatch(hr_trace_save(tr, file.path(run_dir, "trace.json")), error = function(e) NULL)
    list(correct = score$correct, status = status,
         failure_kind = score$failure_kind %||% NA_character_,
         spent_usd = as.numeric(tr$spent_usd %||% 0),
         calls = length(Filter(function(s) !is.null(s$model), tr$steps)),
         tokens_in = tok("paid_in"), tokens_out = tok("paid_out"),
         tokens_cached = tok("paid_cached_in"),
         seconds = round(as.numeric(difftime(Sys.time(), started, units = "secs")), 2),
         evidence_spans = ev$n, evidence_verified = ev$share)
  }
}

#' How many evidence spans an answer cites, and the share of them found
#' verbatim in the document's text. NA share when it cites none.
#' @noRd
reading_evidence_check <- function(out, document) {
  ev <- if (is.list(out)) out$evidence else NULL
  spans <- if (is.data.frame(ev) && "text" %in% names(ev)) as.character(ev$text) else character(0)
  spans <- spans[!is.na(spans) & nzchar(trimws(spans))]
  if (!length(spans)) return(list(n = 0L, share = NA_real_))
  txt <- tryCatch(suppressMessages(gr_ingest(document))$text, error = function(e) NA_character_)
  if (is.na(txt)) return(list(n = length(spans), share = NA_real_))
  found <- vapply(spans, function(s) isTRUE(span_match(s, txt)$verified), logical(1))
  list(n = length(spans), share = mean(found))
}
