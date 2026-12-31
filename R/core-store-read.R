# core-store-read.R: tables over a run store, and a benchmark rebuilt from
# it. Each reader reads the files it needs and no others: hr_store_runs()
# the run headers, hr_store_scores() the benchmark files, hr_store_objects()
# the record files. None prices anything again: a run's cost is what the run
# counted when it ran.

#' Tables of what a store holds
#'
#' `hr_store_runs()` lists the runs, one row each. `hr_store_steps()` lists
#' their steps, `hr_store_scores()` the score rows of the stored benchmarks,
#' and `hr_store_objects()` the stored records. Each reads the files it needs,
#' computes their hashes again and refuses a changed file with an error of
#' class `hr_store_corrupt`. None prices a run again: `spent_usd` is what the
#' run counted when it ran, whatever prices are registered now.
#'
#' @section hr_store_runs() columns:
#' \describe{
#'   \item{`uid`, `run_id`}{character. `run_id` is the trace's own id, which
#'     need not be unique across stores or machines; `uid` is.}
#'   \item{`parent_uid`}{character: the benchmark a run belongs to, else NA.}
#'   \item{`supersedes`}{character: the earlier snapshot this one continues,
#'     else NA.}
#'   \item{`name`, `tags`}{character: as given to [hr_store_put()], tags
#'     joined with `", "`; NA when none.}
#'   \item{`started_utc`, `stored_utc`}{POSIXct in UTC.}
#'   \item{`utc_offset`}{double: the recording session's offset from UTC in
#'     seconds.}
#'   \item{`system`, `owner`, `run_by`, `purpose`, `approved_by`}{character:
#'     the run's actor.}
#'   \item{`calls`, `cached`, `tokens_in`, `tokens_out`, `embed_tokens`,
#'     `errors`, `n_steps`, `masked`}{integer. A column of tokens with a total
#'     past 2,147,483,647 is double.}
#'   \item{`budget_stop`, `mask`, `replayable`}{logical.}
#'   \item{`stop_reason`, `content`}{character.}
#'   \item{`spent_usd`, `replayed_usd`}{double: the run's own figures.}
#' }
#' A benchmark's runs are rows with `parent_uid` set. The benchmark's own
#' trace is not a row: its counters are its runs' counters added up, so the
#' rows add up to the benchmark once.
#'
#' @section hr_store_steps() columns:
#' `uid` and `step` (integer), `label`, `kind` (`"request"`, `"embedding"` or
#' `"local"`), `ok` and `cached` (logical), `model`, `served_model`,
#' `response_id`, `finish_reason`, `started_utc` and `ended_utc` (POSIXct),
#' `seconds` (double), `attempts`, `tokens_in` and `tokens_out` (integer),
#' `budget_usd` (double), `draw_scope`, `ledger_id`, `replay_key`, `prompt`
#' (the messages as JSON text), `response`, `error` and `detail` (a local
#' step's detail as JSON text). Missing values are NA.
#'
#' @section hr_store_scores() columns:
#' `bench_uid` and `scorer` (character), then the score columns of
#' [hr_benchmark()]: `cluster`, `item`, `arm` (character), `run` and
#' `draw_index` (integer), `split`, `correct` (logical), `outcome`,
#' `failure_kind`, `tokens_in`, `tokens_out`, `tokens_reasoning`,
#' `tokens_cached` (integer), `usd` (double), `usd_provenance`, `seconds`
#' (double), `ledger_id`, `self_judged`, `reportable`, `priced` and `certain`
#' (logical) and `as_of` (character). The settings columns (`param.*`) stay
#' with each benchmark; read it with [hr_store_bench()]. To estimate
#' accuracy from these rows, rebuild one benchmark and pass it to
#' [hr_report()].
#'
#' @section hr_store_objects() columns:
#' `uid`, `kind`, `name`, `tags` (character), `stored_utc` (POSIXct),
#' `portable_sha256` (a rubric's `rubric_sha256`; the `record_sha256` of a
#' validation record, a judge registration, an admission or a contrast
#' registration; else NA) and `rubric_sha256` (the rubric a rubric or
#' validation record belongs to, else NA). Kinds are `"rubric"`,
#' `"contrast_registration"`, `"bench_report"`, `"agreement"`,
#' `"judge_validation"`, `"judge_registration"`, `"judge_admission"`,
#' `"scores"`, `"review_sample"`, `"reference"` and `"calibration"`, and
#' the kinds added with [hr_register_store_kind()]: the document layer adds
#' `"corpus_summary"` and `"label_sheet"`.
#'
#' @param store An [hr_store()], or the path of one.
#' @param ... For `hr_store_runs()`, filters as `column = value`: a row is
#'   kept when its value is one of `value`. Every name must be a column. A
#'   `tags` filter matches each tag a run was put with, not the joined
#'   column: `tags = "nightly"` keeps a run tagged `c("nightly", "gpt")`, and
#'   `tags = NA` keeps runs with no tags.
#' @param since `NULL`, or a time: keep runs that started then or later. A
#'   POSIXct, a Date, or a string read in UTC: a date such as `"2026-11-30"`,
#'   or a date and time such as `"2026-11-30 10:00"` or, in the form the
#'   store writes, `"2026-11-30T10:00:00Z"`. A numeric offset such as
#'   `+02:00` after the time is applied. A string that is not a time in full
#'   is refused with `gr_bad_setting`.
#' @param all `TRUE` to list every snapshot of a run, not only the latest.
#' @param uid `NULL` for the steps of every run `hr_store_runs()` lists, or
#'   the uids of runs.
#' @param kind For `hr_store_steps()`, `"request"` (model and embedding
#'   requests), `"local"` (steps that sent nothing) or `"all"`. For
#'   `hr_store_objects()`, `NULL` for every kind, or kind names, those
#'   added with [hr_register_store_kind()] included. With `NULL`, a store
#'   that holds a kind not registered in this session is refused with
#'   `hr_store_unknown_kind`; naming kinds lists those and skips the others.
#' @param bench `NULL` for every stored benchmark, or benchmark uids.
#' @param reportable_only `TRUE` to keep only rows with `reportable = TRUE`.
#' @return A data frame with the columns above, one row per run, step, score
#'   row or record; zero rows with the same columns when there are none.
#' @seealso [hr_store()], [hr_store_put()], [hr_store_get()],
#'   [hr_store_bench()],
#'   `vignette("sharing")`, section "A run store"
#' @family store
#' @export
#' @examples
#' s <- hr_store(file.path(tempdir(), "store-tables"))
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' for (q in c("What was revenue?", "What were costs?")) {
#'   tr <- hr_trace()
#'   invisible(hr_call(cl, q, trace = tr))
#'   hr_store_put(s, tr, tags = "example")
#' }
#' runs <- hr_store_runs(s)
#' runs[, c("calls", "tokens_in", "spent_usd", "tags")]
#' hr_store_steps(s, runs$uid[1])[, c("step", "label", "model", "tokens_in")]
#' hr_store_runs(s, since = "2000-01-01", tags = "example")$calls
#' unlink(s$path, recursive = TRUE)
hr_store_runs <- function(store, ..., since = NULL, all = FALSE) {
  plain_args()
  store <- store_open(store)
  filters <- plain_values(list(...))
  if (length(filters) && (is.null(names(filters)) || !all(nzchar(names(filters))))) {
    gr_abort("Filters in `...` must be named: column = value.", class = "gr_bad_setting")
  }
  if (anyDuplicated(names(filters))) {
    gr_abort(sprintf(paste0("Column `%s` is filtered on more than once. For several values, give ",
                            "them together: column = c(\"a\", \"b\")."),
                     names(filters)[anyDuplicated(names(filters))]), class = "gr_bad_setting")
  }
  if (!is.logical(all) || length(all) != 1L || is.na(all)) {
    gr_abort("`all` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  since <- store_since(since)
  if (length(store_uids(store, "run"))) store_side_check(store, "run")
  heads <- store_fetch_all(store, "run")
  rows <- lapply(heads, store_run_row)
  out <- store_bind(rows, store_runs_template())
  if (!all && nrow(out)) out <- out[!out$uid %in% out$supersedes, , drop = FALSE]
  if (!is.null(since)) out <- out[!is.na(out$started_utc) & out$started_utc >= since, , drop = FALSE]
  if ("tags" %in% names(filters)) {
    # A run is kept when any one of its tags is asked for, or NA when it has none.
    tag_sets <- lapply(heads, function(h) as.character(unlist(h$tags, use.names = FALSE)))
    names(tag_sets) <- vapply(heads, function(h) h$uid, character(1))
    want <- as.character(filters[["tags"]])
    keep <- vapply(tag_sets[out$uid], function(t) {
      if (length(t)) any(t %in% want) else anyNA(want)
    }, logical(1))
    out <- out[keep, , drop = FALSE]
    filters[["tags"]] <- NULL
  }
  out <- store_filter(out, filters)
  out <- out[order(out$started_utc, out$run_id, out$uid, method = "radix"), , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' @rdname hr_store_runs
#' @export
hr_store_steps <- function(store, uid = NULL, kind = c("request", "local", "all")) {
  store <- store_open(store)
  kind <- match.arg(kind)
  if (is.null(uid)) {
    uid <- hr_store_runs(store)$uid
  } else if (!is.character(uid) || anyNA(uid) || !all(grepl("^[0-9a-f]{64}$", uid))) {
    gr_abort("`uid` must be NULL or run uids: 64 lowercase hex digits each.",
             class = "gr_bad_setting")
  }
  rows <- list()
  for (u in uid) {
    if (!store_has(store, "run", u)) {
      gr_abort(sprintf("The store holds no run with uid %s.", u), class = "hr_store_missing")
    }
    r <- store_read_run(store, u)
    for (st in r$steps$steps) rows[[length(rows) + 1L]] <- store_step_row(u, st)
  }
  out <- store_bind(rows, store_steps_template())
  keep <- switch(kind, request = out$kind != "local", local = out$kind == "local",
                 all = rep(TRUE, nrow(out)))
  out <- out[keep, , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' @rdname hr_store_runs
#' @export
hr_store_scores <- function(store, bench = NULL, reportable_only = TRUE) {
  store <- store_open(store)
  if (!is.logical(reportable_only) || length(reportable_only) != 1L || is.na(reportable_only)) {
    gr_abort("`reportable_only` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  uids <- store_uids(store, "bench")
  if (length(uids)) store_side_check(store, "bench")
  if (!is.null(bench)) {
    if (!is.character(bench) || anyNA(bench)) {
      gr_abort("`bench` must be NULL or benchmark uids.", class = "gr_bad_setting")
    }
    missing_b <- setdiff(bench, uids)
    if (length(missing_b)) {
      gr_abort(sprintf("The store holds no benchmark with uid %s.", missing_b[1]),
               class = "hr_store_missing")
    }
    uids <- uids[uids %in% bench]
  }
  out <- store_score_rows(lapply(uids, store_fetch, store = store, type = "bench"))
  if (reportable_only) out <- out[out$reportable %in% TRUE, , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' The score rows of benchmark files, bound, as hr_store_scores() lists them.
#' @noRd
store_score_rows <- function(objs) {
  tmpl <- store_scores_template()
  parts <- lapply(objs, function(obj) {
    df <- bench_frame_in(obj$rows, "rows")
    scorer <- NA_character_
    for (a in obj$attributes %||% list()) {
      if (identical(a$name, "scorer")) {
        v <- bench_value_in(a$value, "attributes$scorer")
        scorer <- as_chr1(v, NA_character_)
      }
    }
    n <- nrow(df)
    out <- data.frame(bench_uid = rep(obj$uid, n), scorer = rep(scorer, n),
                      stringsAsFactors = FALSE)
    for (col in setdiff(names(tmpl), names(out))) {
      v <- if (col %in% names(df)) df[[col]] else rep(NA, n)
      # A factor holds codes: its labels are the values.
      v <- if (is.factor(v)) as.character(v) else unclass(v)
      storage.mode(v) <- typeof(tmpl[[col]])
      out[[col]] <- v
    }
    out
  })
  if (length(parts)) do.call(rbind, parts) else tmpl
}

#' @rdname hr_store_runs
#' @export
hr_store_objects <- function(store, kind = NULL) {
  store <- store_open(store)
  known <- setdiff(names(store_kinds()), c("run", "bench"))
  if (!is.null(kind) && (!is.character(kind) || anyNA(kind) || !all(kind %in% known))) {
    gr_abort(sprintf("`kind` must be NULL or kinds among %s.", paste(known, collapse = ", ")),
             class = "gr_bad_setting")
  }
  kinds <- store_object_kinds(store)
  # A kind asked for by name is listed even when the store holds another
  # kind no one registered in this session.
  odd <- if (is.null(kind)) setdiff(kinds, known)
  if (length(odd)) store_unknown_kind(odd[1])
  kinds <- kinds[kinds %in% (kind %||% known)]
  rows <- list()
  for (k in kinds) {
    if (length(store_uids(store, "object", k))) store_side_check(store, k)
    for (obj in store_fetch_all(store, "object", k)) {
      rows[[length(rows) + 1L]] <- list(
        uid = obj$uid, kind = obj$kind, name = as_chr1(obj$name, NA_character_),
        tags = store_tags(obj$tags), stored_utc = as_chr1(obj$stored_utc, NA_character_),
        portable_sha256 = as_chr1(obj$portable_sha256, NA_character_),
        rubric_sha256 = as_chr1(obj$rubric_sha256, NA_character_))
    }
  }
  out <- store_bind(rows, store_objects_template())
  out <- out[order(out$kind, out$stored_utc, out$uid, method = "radix"), , drop = FALSE]
  rownames(out) <- NULL
  out
}

#' Rebuild a stored benchmark
#'
#' `hr_store_bench()` reads a benchmark [hr_store_put()] wrote and rebuilds
#' it as an `hr_bench` that [hr_report()], [hr_signals()], [hr_effort_check()] and, with its
#' reference, [hr_drift_check()] use as they use the original. The rows, with
#' the type of every column, and the attributes come back [identical()] to
#' what was put, as from [hr_bench_read()]. Each run's trace is read from the
#' store as [hr_store_get()] reads a run, and the benchmark's own trace is
#' rebuilt by folding its runs' steps in order, as [hr_benchmark()] folded
#' them; its counters are the ones it had. The traces are records of class
#' `c("hr_trace_saved", "gr_trace")`.
#'
#' @param store An [hr_store()], or the path of one.
#' @param uid A benchmark's uid.
#' @return An `hr_bench`. A file changed after it was written raises
#'   `hr_store_corrupt`, and a uid the store does not hold as a benchmark
#'   `hr_store_missing`.
#' @seealso [hr_store_put()], [hr_bench_save()], [hr_report()],
#'   `vignette("sharing")`, section "Benchmarks"
#' @family store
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
#' s <- hr_store(file.path(tempdir(), "store-bench"))
#' uid <- hr_store_put(s, bench)
#' back <- hr_store_bench(s, uid)
#' identical(back$correct, bench$correct)
#' nrow(hr_store_runs(s, parent_uid = uid))
#' unlink(s$path, recursive = TRUE)
hr_store_bench <- function(store, uid) {
  store <- store_open(store)
  uid <- store_check_uid(uid)
  if (!store_has(store, "bench", uid)) {
    gr_abort(sprintf("The store at %s holds no benchmark with uid %s.", store_label(store), uid),
             class = "hr_store_missing")
  }
  store_side_check(store, "bench")
  obj <- store_fetch(store, "bench", uid)
  where <- store_where("bench", uid)
  path <- if (inherits(store, "hr_store_db")) where
          else file.path(store$path, "benches", paste0(uid, ".json"))
  kids <- obj$children %||% list()
  child_uids <- obj$child_uids %||% list()
  if (!is.list(kids) || !is.list(child_uids) || length(kids) != length(child_uids)) {
    store_corrupt(where, "its runs are not listed one uid each", path)
  }
  heads <- vector("list", length(kids))
  steps <- vector("list", length(kids))
  traces <- vector("list", length(kids))
  for (i in seq_along(kids)) {
    cu <- as_chr1(child_uids[[i]], "")
    if (!grepl("^[0-9a-f]{64}$", cu)) store_corrupt(where, "a run uid is not a uid", path)
    if (!store_has(store, "run", cu)) {
      store_corrupt(where, sprintf("its run %s is missing from the store", cu), path)
    }
    r <- store_read_run(store, cu)
    h <- r$head
    h0 <- h
    h0["parent_uid"] <- list(NULL)
    if (!identical(h$parent_uid, uid) ||
        !identical(store_content_sha256(h0), as_chr1(kids[[i]]$content_uid, ""))) {
      store_corrupt(where, sprintf("its run %s is not the run it was stored with", cu), path)
    }
    heads[[i]] <- h$trace
    steps[[i]] <- r$steps$steps
    traces[[i]] <- store_trace(h, r$steps$steps, cu)
  }
  names(traces) <- if (all(vapply(kids, function(k) is.character(k$run_id), logical(1)))) {
    vapply(kids, function(k) k$run_id, character(1))
  }
  parent <- NULL
  if (!is.null(obj$container)) {
    cont <- obj$container
    if (!is.list(cont) || (length(cont) && is.null(names(cont)))) {
      store_corrupt(where, "its container is not a JSON object", path)
    }
    if (is.null(cont$steps)) cont$steps <- store_container_steps(steps, heads)
    if (isTRUE(obj$mask)) cont$masked <- obj$masked
    parent <- trace_from_json(cont, where)
    parent$store_uid <- uid
    if (identical(obj$content, "none")) parent$content <- "none"
  }
  tryCatch(bench_from_file(obj, where,
                           given = list(trace = parent, traces = if (length(kids)) traces)),
           hr_file_error = function(e) {
             store_corrupt(where, conditionMessage(e), path,
                           setdiff(class(e), c("gr_error", "error", "condition")))
           })
}

# ---- rows ---------------------------------------------------------------------

#' One row of hr_store_runs() from a checked header.
#' @noRd
store_run_row <- function(h) {
  tr <- if (is.list(h$trace)) h$trace else list()
  counts <- trace_counts(tr$summary, list())
  actor <- if (is.list(tr$actor)) tr$actor else list()
  chr <- function(v) as_chr1(v, NA_character_)
  list(
    uid = h$uid, run_id = chr(h$run_id), parent_uid = chr(h$parent_uid),
    supersedes = chr(h$supersedes), name = chr(h$name), tags = store_tags(h$tags),
    started_utc = as_chr1(h$started_utc, NA_character_), utc_offset = as_num1(tr$utc_offset, NA_real_),
    system = chr(actor$system), owner = chr(actor$owner), run_by = chr(actor$run_by),
    purpose = chr(actor$purpose), approved_by = chr(actor$approved_by),
    calls = counts$calls, cached = counts$cached, tokens_in = counts$tokens_in,
    tokens_out = counts$tokens_out, embed_tokens = counts$embed_tokens,
    errors = length(tr$errors %||% list()), budget_stop = isTRUE(tr$budget_stop),
    stop_reason = chr(tr$stop_reason), spent_usd = as_num1(tr$spent_usd, 0),
    replayed_usd = as_num1(tr$replayed_usd, 0), n_steps = as_int1(h$n_steps, NA_integer_),
    content = chr(h$content), mask = isTRUE(h$mask), masked = as_int1(h$masked, 0L),
    replayable = !identical(h$replayable, FALSE),
    stored_utc = as_chr1(h$stored_utc, NA_character_))
}

#' One row of hr_store_steps().
#' @noRd
store_step_row <- function(uid, st) {
  chr <- function(v) as_chr1(v, NA_character_)
  tok <- if (is.list(st$tokens)) st$tokens else list()
  kind <- chr(st$kind)
  kind <- if (identical(kind, "local") || identical(kind, "embedding")) kind else "request"
  json <- function(v) if (is.null(v)) NA_character_ else store_canonical(v)
  list(
    uid = uid, step = as_int1(st$step, NA_integer_), label = chr(st$label), kind = kind,
    ok = if (is.logical(st$ok) && length(st$ok) == 1L) st$ok else NA,
    cached = if (is.logical(st$cached) && length(st$cached) == 1L) st$cached else NA,
    model = chr(st$model), served_model = chr(st$served_model),
    response_id = chr(st$response_id), finish_reason = chr(st$finish_reason),
    started_utc = chr(st$started_utc), ended_utc = chr(st$ended_utc),
    seconds = as_num1(st$seconds, NA_real_), attempts = as_int1(st$attempts, NA_integer_),
    tokens_in = as_int1(tok$input, NA_integer_), tokens_out = as_int1(tok$output, NA_integer_),
    budget_usd = as_num1(st$budget_usd, NA_real_), draw_scope = chr(st$draw_scope),
    ledger_id = chr(st$ledger_id), replay_key = chr(st$replay_key), prompt = json(st$prompt),
    response = chr(st[["response", exact = TRUE]]), error = chr(st$error), detail = json(st$detail))
}

#' Rows (lists of one value per column) bound into a data frame with the
#' template's columns and types.
#' @noRd
store_bind <- function(rows, template) {
  if (!length(rows)) return(template)
  cols <- lapply(names(template), function(n) {
    v <- lapply(rows, function(r) r[[n]])
    proto <- template[[n]]
    if (inherits(proto, "POSIXct")) return(store_time(vapply(v, as_chr1, character(1), NA_character_)))
    out <- unlist(v, use.names = FALSE)
    # A token total past the integer range stays a double: as an integer it is NA.
    if (is.integer(proto) && is.double(out) && any(abs(out) > .Machine$integer.max, na.rm = TRUE)) return(out)
    storage.mode(out) <- typeof(proto)
    out
  })
  names(cols) <- names(template)
  as.data.frame(cols, stringsAsFactors = FALSE, optional = TRUE)
}

#' @noRd
store_time <- function(x) {
  as.POSIXct(as.character(x), format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
}

#' @noRd
store_tags <- function(x) {
  t <- if (is.list(x)) unlist(x, use.names = FALSE) else x
  if (!length(t)) NA_character_ else paste(as.character(t), collapse = ", ")
}

#' A `since` time, or NULL. Text is read in UTC and must be read in full: a
#' date, optionally followed by a time of day after a space or a `T`, then
#' optionally `Z` or a numeric offset such as `+02:00`, which is applied.
#' Text with anything else in it is refused, not read as the date alone.
#' @noRd
store_since <- function(since) {
  if (is.null(since)) return(NULL)
  if (inherits(since, "POSIXct") && length(since) == 1L && !is.na(since)) return(since)
  if (inherits(since, "Date") && length(since) == 1L && !is.na(since)) {
    return(as.POSIXct(format(since), tz = "UTC"))
  }
  if (is.character(since) && length(since) == 1L && !is.na(since)) {
    t <- store_since_text(since)
    if (!is.na(t)) return(t)
  }
  gr_abort(paste0("`since` must be NULL, one POSIXct or Date, or one time as text, such as ",
                  "\"2026-11-30\", \"2026-11-30 10:00\" or \"2026-11-30T10:00:00Z\"."),
           class = "gr_bad_setting")
}

#' One time as text, read in UTC, or NA when the text is not a time in full.
#' @noRd
store_since_text <- function(x) {
  na <- as.POSIXct(NA_real_, origin = "1970-01-01", tz = "UTC")
  rx <- paste0("^([0-9]{4})[-/]([0-9]{2})[-/]([0-9]{2})",
               "(?:[T ]([0-9]{2}):([0-9]{2})(?::([0-9]{2}(?:\\.[0-9]+)?))?",
               "(Z|[+-][0-9]{2}:?[0-9]{2})?)?$")
  x <- trimws(x)
  m <- regmatches(x, regexec(rx, x, perl = TRUE))[[1]]
  if (!length(m)) return(na)
  hms <- if (nzchar(m[5])) sprintf("%s:%s:%s", m[5], m[6], if (nzchar(m[7])) m[7] else "00")
         else "00:00:00"
  t <- as.POSIXct(sprintf("%s-%s-%s %s", m[2], m[3], m[4], hms), tz = "UTC",
                  format = "%Y-%m-%d %H:%M:%OS")
  if (is.na(t)) return(na)
  # strptime() reads the 31st of a 30-day month as the next month's 1st on
  # some platforms: the date must come back as it was given.
  if (!identical(format(t, "%Y-%m-%d", tz = "UTC"), sprintf("%s-%s-%s", m[2], m[3], m[4]))) {
    return(na)
  }
  zone <- m[8]
  if (nzchar(zone) && zone != "Z") {
    digits <- gsub("[^0-9]", "", zone)
    hh <- as.integer(substr(digits, 1L, 2L)); mm <- as.integer(substr(digits, 3L, 4L))
    if (hh > 23L || mm > 59L) return(na)
    # A local time ahead of UTC (+) is that much earlier in UTC.
    t <- t - (if (startsWith(zone, "-")) -1 else 1) * (hh * 3600 + mm * 60)
  }
  t
}

#' Keep rows whose `column` is among `value`, for each filter.
#' @noRd
store_filter <- function(df, filters) {
  bad <- setdiff(names(filters), names(df))
  if (length(bad)) {
    gr_abort(sprintf("No column %s to filter on. The columns are: %s.",
                     paste0("`", bad, "`", collapse = ", "), paste(names(df), collapse = ", ")),
             class = "gr_bad_setting")
  }
  for (n in names(filters)) df <- df[df[[n]] %in% filters[[n]], , drop = FALSE]
  df
}

#' @noRd
store_empty_time <- function() as.POSIXct(numeric(0), origin = "1970-01-01", tz = "UTC")

#' @noRd
store_runs_template <- function() {
  chr <- character(0); int <- integer(0); lgl <- logical(0); dbl <- numeric(0)
  data.frame(uid = chr, run_id = chr, parent_uid = chr, supersedes = chr, name = chr,
             tags = chr, started_utc = store_empty_time(), utc_offset = dbl, system = chr,
             owner = chr, run_by = chr, purpose = chr, approved_by = chr, calls = int,
             cached = int, tokens_in = int, tokens_out = int, embed_tokens = int, errors = int,
             budget_stop = lgl, stop_reason = chr, spent_usd = dbl, replayed_usd = dbl,
             n_steps = int, content = chr, mask = lgl, masked = int, replayable = lgl,
             stored_utc = store_empty_time(), stringsAsFactors = FALSE)
}

#' @noRd
store_steps_template <- function() {
  chr <- character(0); int <- integer(0); lgl <- logical(0); dbl <- numeric(0)
  data.frame(uid = chr, step = int, label = chr, kind = chr, ok = lgl, cached = lgl,
             model = chr, served_model = chr, response_id = chr, finish_reason = chr,
             started_utc = store_empty_time(), ended_utc = store_empty_time(), seconds = dbl,
             attempts = int, tokens_in = int, tokens_out = int, budget_usd = dbl,
             draw_scope = chr, ledger_id = chr, replay_key = chr, prompt = chr, response = chr,
             error = chr, detail = chr, stringsAsFactors = FALSE)
}

#' @noRd
store_scores_template <- function() {
  chr <- character(0); int <- integer(0); lgl <- logical(0); dbl <- numeric(0)
  data.frame(bench_uid = chr, scorer = chr, cluster = chr, item = chr, arm = chr, run = int,
             draw_index = int, split = chr, correct = lgl, outcome = chr, failure_kind = chr,
             tokens_in = int, tokens_out = int, tokens_reasoning = int, tokens_cached = int,
             usd = dbl, usd_provenance = chr, seconds = dbl, ledger_id = chr, self_judged = lgl,
             reportable = lgl, priced = lgl, as_of = chr, certain = lgl,
             stringsAsFactors = FALSE)
}

#' @noRd
store_objects_template <- function() {
  chr <- character(0)
  data.frame(uid = chr, kind = chr, name = chr, tags = chr, stored_utc = store_empty_time(),
             portable_sha256 = chr, rubric_sha256 = chr, stringsAsFactors = FALSE)
}

# ---- where a store's files come from ----------------------------------------
#
# The readers above read a store through these functions, so the same code
# reads a directory and a database that hr_store_import() filled
# (hr_store_db(), core-store-db.R). A database holds each file's text as it
# was written, so both give the same bytes, checked by the same hash.

#' The directory of a file type, relative to the store.
#' @noRd
store_dir_of <- function(type, kind = NULL) {
  switch(type, run = "runs", steps = "steps", bench = "benches",
         object = file.path("objects", kind))
}

#' A file's name relative to its store, for messages: runs/<uid>.json.
#' @noRd
store_where <- function(type, uid, kind = NULL) {
  sprintf("%s/%s.json", store_dir_of(type, kind), uid)
}

#' The store's path, or a name for a database, for messages.
#' @noRd
store_label <- function(store) {
  if (inherits(store, "hr_store_db")) "the database" else store$path
}

#' The uids of one file type a store holds, sorted.
#' @noRd
store_uids <- function(store, type, kind = NULL) {
  if (inherits(store, "hr_store_db")) return(store_db_uids(store, type, kind))
  files <- store_uid_files(file.path(store$path, store_dir_of(type, kind)))
  sub("\\.json$", "", basename(files))
}

#' Does the store hold this uid as this file type?
#' @noRd
store_has <- function(store, type, uid, kind = NULL) {
  if (inherits(store, "hr_store_db")) return(uid %in% store_db_uids(store, type, kind, uid))
  file.exists(file.path(store$path, store_dir_of(type, kind), paste0(uid, ".json")))
}

#' One file, read and checked as store_read_file() checks it.
#' @noRd
store_fetch <- function(store, type, uid, kind = NULL) {
  if (inherits(store, "hr_store_db")) return(store_db_fetch(store, type, uid, kind)[[1L]])
  store_read_file(file.path(store$path, store_dir_of(type, kind), paste0(uid, ".json")),
                  type, kind)
}

#' Every file of one type, read and checked, in uid order.
#' @noRd
store_fetch_all <- function(store, type, kind = NULL) {
  if (inherits(store, "hr_store_db")) return(store_db_fetch(store, type, NULL, kind))
  lapply(store_uid_files(file.path(store$path, store_dir_of(type, kind))), store_read_file,
         type = type, kind = kind)
}

#' The kinds of record the store holds: the directories under objects/, or
#' the kinds in a database's `objects` table.
#' @noRd
store_object_kinds <- function(store) {
  if (inherits(store, "hr_store_db")) return(store_db_kinds(store))
  sort(basename(list_files(list = list.dirs, file.path(store$path, "objects"), recursive = FALSE)))
}
