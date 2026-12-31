# core-store.R: a run store, a directory of JSON files that holds runs,
# benchmarks and the records they are scored against, and the two functions
# that write to it and read one object back.
#
# The store takes no part in a run. No hr_call(), hr_benchmark() or
# hr_conversation() argument writes to it, so it cannot change a request:
# you put a run's trace or a benchmark after it returns. File formats and
# hashing are in core-store-file.R, the readers that return tables in
# core-store-read.R.

#' Open or create a run store
#'
#' A store is a directory of JSON files that keeps runs, benchmarks and the
#' records they are scored against, so you can list them, read them back and
#' replay them in a later session or on another machine. `hr_store()` opens
#' the store at `path`, creating it when it does not exist. Nothing is written
#' to a store unless you call [hr_store_put()]; no run function takes a store.
#'
#' @section Two sides:
#' A store holds one side, chosen when it is created:
#' \describe{
#'   \item{`"runs"`}{What a run produces: traces, benchmarks from
#'     [hr_benchmark()], rubrics, contrast registrations, reports from
#'     [hr_report()] and [hr_agreement()] results.}
#'   \item{`"heldout"`}{What a run is scored against and must not see:
#'     judge validation records, judge registrations from
#'     [hr_judge_registration()] and admissions from [hr_judge_admit()],
#'     human scores from [hr_scores()], review samples, references from
#'     [hr_reference()] and signal calibrations.}
#' }
#' Kinds registered with [hr_register_store_kind()] join one side or the
#' other. The document layer registers two: the summary rows of a
#' [gr_read_many()] result on the runs side, and label sheets from
#' [gr_label_sheet()] and [gr_read_labels()] on the heldout side.
#' Putting an object into a store of the other side, or reading one back
#' from it, is refused with an error of class `hr_store_wrong_side`. That
#' holds for runs and benchmarks as for records, and for the readers that
#' list them. Keep the two directories apart, and give the scoring step,
#' which reads both, the paths of both. A rubric that carries validation
#' records is split: see [hr_store_put()].
#'
#' @section Content and masking:
#' `content = "full"` keeps every prompt and reply, so a stored run replays
#' through [hr_replay_client()]. A full store over personal data is personal
#' data itself. Erasing a run means deleting the two files of every snapshot
#' and every copy of it, and erasing a benchmark's run means erasing the whole
#' benchmark: see "Erasing a run" in [hr_store_put()]. `content = "hashed"`
#' is reserved for keyed hashes with a key you can erase, and is refused with
#' an error of class `hr_store_not_yet`.
#'
#' @section A store with content = "none":
#' `content = "none"` keeps the structure of each run and benchmark and
#' drops its text, so you can share run statistics over personal data. It
#' writes a field only when the field is on a fixed list, so a field a later
#' version adds is dropped until it is listed.
#'
#' It keeps the run's id, start time and offset from UTC; the counters
#' (calls, cached calls, tokens in, out, reasoning, cached and embedding,
#' errors and steps); the run's cost and the cost a replay counted; whether a
#' limit stopped the run and which; the governor's limits; and a fixed list
#' of settings: the models, the API name, the token counter, the limits,
#' retries and timeouts, temperature and the flags. For each step it keeps
#' the number, kind, times, seconds, attempts, model asked for and model
#' that answered, `ok`, `cached`, `finish_reason`, the token counts and their
#' provenance, the cost it counted, the run it came from in a benchmark, and
#' the request settings that are numbers or names of a model, an API or an
#' effort level. A local step keeps only the numbers and flags of its detail,
#' under a fixed list of keys. An error keeps the number of the step that
#' failed.
#'
#' It drops prompts and replies, error messages, the run's `meta` (where a
#' question, a document's name or a path is kept) apart from the harnessr
#' version, a step's `source` and `recipe`, the five actor fields, step
#' labels, the text of conversation and ledger notes, every other setting
#' (`api_base`, `cache_dir` and the header names among them), replay keys,
#' provider response ids and every hash of content: a request's schema hash,
#' the reference hash and the arms' hashes of a benchmark.
#'
#' A benchmark keeps its numeric and logical columns and the columns
#' `cluster`, `item`, `arm`, `split`, `failure_kind`, `usd_provenance`,
#' `ledger_id` and `as_of`. Every other text column, `outcome` (what the
#' scorer saw) among them, is written as NA, and row names you set are
#' dropped. Its attributes keep `runs`, `split`, `seed` and each arm's name,
#' and an arm's parent arm when it is another arm of the table;
#' `reference_hash` is NA. An arm's version and the scorer's name are
#' dropped. Item, cluster and arm names and run ids are kept as the keys of
#' the tables, so do not put personal data in them. The `name` and `tags`
#' you pass to [hr_store_put()] are written as you give them.
#'
#' A run from such a store is marked `replayable = FALSE`.
#' [hr_replay_client()] refuses it with an error of class
#' `hr_store_unreplayable` (and `hr_trace_no_content`), and
#' [hr_bench_outputs()] refuses a benchmark rebuilt from it with
#' `hr_trace_no_content`. [hr_store_runs()], [hr_store_steps()],
#' [hr_store_scores()] and [hr_store_bench()] give the counts, tokens, costs
#' and times a full store gives. A run or benchmark read from such a store
#' and put into a store with `content = "full"` is written there as
#' `content = "none"` too.
#'
#' Records are refused with an error of class `hr_store_content_none`: a
#' rubric, a contrast registration, a report from [hr_report()] and an
#' [hr_agreement()] result each hold text, ids or a hash of their content,
#' and a store writes a record whole or not at all. A heldout store holds
#' only records (human scores hold rater ids, validation records hold labels,
#' hashes and the judge's prompt), so `holds = "heldout"` with
#' `content = "none"` is refused with the same class.
#'
#' `content = "none"` does not anonymise the numbers. Token counts, times and costs
#' are kept exactly, and a count can tell someone who knows the prompts
#' which run is which.
#'
#' With `mask = TRUE`, every string of a run and a benchmark written to the
#' store has its key-shaped parts replaced with `<masked>`, as
#' [hr_trace_save()] masks a trace under `hr_options(mask_secrets = TRUE)`,
#' and each file records how many it replaced. The trace in your session is
#' left as it was, and the replay keys a run recorded are never computed again
#' from masked text.
#'
#' @section The files:
#' `store.json` holds `format` (`"harnessr-store"`), `hr_schema_version`
#' (1), `harnessr` (the version that created it), `holds`, `content`, `mask`
#' and `created_utc`. The objects live in `runs/`, `steps/`, `benches/` and
#' `objects/<kind>/`, one file each, named by its uid; [hr_store_put()]
#' describes them. A store is safe to copy to another machine, and safe for
#' several processes to write at once: every file is written under a
#' temporary name and renamed, and two writes of one uid write the same
#' content. When two processes create one store at once, the first to finish
#' sets its settings, and the other opens it as an existing store.
#'
#' @param path The store's directory. Required: there is no default place.
#' @param content `"full"` to keep prompts and replies, or `"none"` to keep
#'   counts, tokens, times, models and costs without text (see the section
#'   on it below).
#' @param mask `TRUE` to mask key-shaped strings in what the store writes.
#'   Defaults to `hr_options("mask_secrets")`.
#' @param holds `"runs"` or `"heldout"`: which side the store holds.
#' @param create `TRUE` to create the store when `path` holds none.
#' @return An `hr_store`: a list of `path`, `holds`, `content`, `mask`,
#'   `created_utc` and `harnessr`. When the store exists, these come from its
#'   `store.json`; giving `content`, `mask` or `holds` that differ from them
#'   is an error of class `hr_store_settings_differ`. A path with no store
#'   and `create = FALSE` is an error of class `hr_store_not_found`, a
#'   directory that holds other files and no `store.json` one of class
#'   `hr_store_not_store`, and a `store.json` written by a newer harnessr one
#'   of class `hr_store_newer`.
#' @seealso [hr_store_put()], [hr_store_get()], [hr_store_runs()],
#'   `vignette("sharing")`, section "A run store"
#' @family store
#' @export
#' @examples
#' s <- hr_store(file.path(tempdir(), "store-example"))
#' s
#'
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' tr <- hr_trace()
#' invisible(hr_call(cl, "What was revenue?", trace = tr))
#' uid <- hr_store_put(s, tr)
#' hr_store_runs(s)[, c("run_id", "calls", "tokens_in", "spent_usd")]
#'
#' # A heldout store holds what the runs are scored against.
#' held <- hr_store(file.path(tempdir(), "heldout-example"), holds = "heldout")
#' held$holds
#' unlink(c(s$path, held$path), recursive = TRUE)
hr_store <- function(path, content = c("full", "none"), mask = hr_options("mask_secrets"),
                     holds = c("runs", "heldout"), create = TRUE) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    gr_abort("`path` must be one directory name.", class = "gr_bad_setting")
  }
  given <- list(content = !missing(content), mask = !missing(mask), holds = !missing(holds))
  if (identical(content, "hashed")) {
    gr_abort(paste0("content = \"hashed\" is reserved: it needs keyed hashes with a key you can ",
                    "erase, which harnessr does not build yet. Use content = \"full\" or \"none\"."),
             class = "hr_store_not_yet")
  }
  content <- tryCatch(match.arg(content), error = function(e) {
    gr_abort("`content` must be \"full\" or \"none\".", class = "gr_bad_setting")
  })
  holds <- tryCatch(match.arg(holds), error = function(e) {
    gr_abort("`holds` must be \"runs\" or \"heldout\".", class = "gr_bad_setting")
  })
  if (!is.logical(mask) || length(mask) != 1L || is.na(mask)) {
    gr_abort("`mask` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is.logical(create) || length(create) != 1L || is.na(create)) {
    gr_abort("`create` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (identical(content, "none") && identical(holds, "heldout")) {
    gr_abort(paste0("A heldout store cannot keep content = \"none\": every record it holds ",
                    "(validation records, registrations, admissions, human scores, review ",
                    "samples, references and calibrations) holds text, ids or a hash of its ",
                    "content. Use content = \"full\"."),
             class = "hr_store_content_none")
  }
  meta <- file.path(path, "store.json")
  existing <- function() {
    s <- store_meta_read(path)
    for (f in names(given)) {
      want <- switch(f, content = content, mask = mask, holds = holds)
      if (given[[f]] && !identical(want, s[[f]])) {
        gr_abort(sprintf("The store at %s was created with %s = %s, not %s.", path, f,
                         format(s[[f]]), format(want)),
                 class = "hr_store_settings_differ")
      }
    }
    s
  }
  if (file.exists(meta)) return(existing())
  if (!create) {
    gr_abort(sprintf("No store at %s. Pass create = TRUE to make one.", path),
             class = "hr_store_not_found")
  }
  if (store_other_files(path)) {
    # Another process may have finished the store since the check above.
    if (file.exists(meta)) return(existing())
    gr_abort(sprintf(paste("%s holds files but no store.json, so it is not a store. Give an",
                           "empty or new directory."), path),
             class = "hr_store_not_store")
  }
  for (d in c("", "runs", "steps", "benches", "objects")) {
    dir.create(file.path(path, d), recursive = TRUE, showWarnings = FALSE)
  }
  store_meta_create(meta, list(holds = holds, content = content, mask = mask,
                               created_utc = utc_stamp(Sys.time())))
  # Read back, and held to the settings asked for: another process may have
  # created the store first, with others.
  existing()
}

#' Whether a directory with no store.json holds anything but what an
#' unfinished hr_store() leaves: the store's own directories, with no file in
#' them, and the temporary file store.json is written under.
#' @noRd
store_other_files <- function(path) {
  if (!dir.exists(path)) return(FALSE)
  top <- list_files(path, all.files = TRUE, no.. = TRUE)
  top <- top[!grepl("^([.]tmp-)+store[.]json-[0-9a-z-]+$", top)]
  own <- c("runs", "steps", "benches", "objects")
  own <- own[dir.exists(file.path(path, own))]
  length(setdiff(top, own)) > 0L ||
    length(list_files(file.path(path, intersect(top, own)), all.files = TRUE, no.. = TRUE)) > 0L
}

#' Write store.json unless it is there. A link to a finished file fails when
#' the name is taken, so of two processes creating one store the first to
#' finish decides its settings, and neither replaces the other's file.
#' @noRd
store_meta_create <- function(meta, body) {
  tmp <- file.path(dirname(meta), sprintf(".tmp-store.json-%d-%s", Sys.getpid(),
                                          basename(tempfile(""))))
  on.exit(unlink(tmp, expand = FALSE), add = TRUE)
  envelope_write(tmp, .hr_store_format, .hr_store_version, body,
                 max_bytes = .hr_store_max_bytes[["store"]])
  linked <- isTRUE(suppressWarnings(file.link(tmp, meta)))
  # Some file systems have no links.
  if (!linked && !file.exists(meta) && !file.rename(tmp, meta) && !file.exists(meta)) {
    gr_abort(sprintf("Could not write %s.", meta), class = "hr_file_write_failed")
  }
  invisible(meta)
}

#' A store's store.json, read and checked, as an hr_store.
#' @noRd
store_meta_read <- function(path) {
  obj <- tryCatch(
    envelope_read(file.path(path, "store.json"), .hr_store_format, .hr_store_version,
                  known = c("holds", "content", "mask", "created_utc"),
                  max_bytes = .hr_store_max_bytes[["store"]]),
    hr_file_newer = function(e) {
      gr_abort(sprintf("The store at %s was made by a newer harnessr (hr_schema_version %d). Update harnessr to use it.",
                       path, e$found),
               class = c("hr_store_newer", "hr_file_newer", "hr_file_error"),
               found = e$found, known = e$known)
    },
    hr_file_error = function(e) {
      store_corrupt("store.json", conditionMessage(e), file.path(path, "store.json"),
                    setdiff(class(e), c("gr_error", "error", "condition")))
    })
  ok <- identical(obj$holds, "runs") || identical(obj$holds, "heldout")
  ok <- ok && (identical(obj$content, "full") || identical(obj$content, "none")) &&
    is.logical(obj$mask) && length(obj$mask) == 1L
  if (!ok) {
    store_corrupt("store.json", "`holds`, `content` or `mask` is not a value this version knows",
                  file.path(path, "store.json"))
  }
  structure(list(path = normalizePath(path, winslash = "/"), holds = obj$holds,
                 content = obj$content, mask = isTRUE(obj$mask),
                 created_utc = as_chr1(obj$created_utc, NA_character_),
                 harnessr = obj$harnessr),
            class = "hr_store")
}

#' An hr_store, or the store at a path, opened without creating one.
#' @noRd
store_open <- function(store) {
  if (inherits(store, "hr_store_db")) return(store_db_open(store$con))
  if (inherits(store, "hr_store")) return(store_meta_read(store$path))
  if (is.character(store) && length(store) == 1L && !is.na(store)) {
    return(hr_store(store, create = FALSE))
  }
  gr_abort("`store` must be an hr_store() or the path of one.", class = "gr_bad_setting")
}

#' @rdname hr_store
#' @param x An `hr_store`.
#' @param ... Ignored.
#' @export
print.hr_store <- function(x, ...) {
  cat(sprintf("<hr_store> %s side, content %s, %s\n", x$holds, x$content,
              if (isTRUE(x$mask)) "masked" else "not masked"))
  cat(sprintf("  %s\n", x$path))
  n <- vapply(c("runs", "benches"), function(d) length(store_uid_files(file.path(x$path, d))),
              integer(1))
  objs <- length(list_files(file.path(x$path, "objects"), pattern = "^[0-9a-f]{64}\\.json$",
                            recursive = TRUE))
  cat(sprintf("  %d run(s), %d benchmark(s), %d other object(s)\n", n[["runs"]], n[["benches"]],
              objs))
  invisible(x)
}

# ---- kinds --------------------------------------------------------------------

#' The store's own kinds of object: the class that marks each, the side it
#' belongs to, and the directory under objects/ (runs and benchmarks have
#' their own). A kind a later version adds is listed here by that version. A
#' layer above the core adds its kinds with hr_register_store_kind(), and
#' store_kinds() returns both; a file of a kind in neither is refused.
#' @noRd
.hr_store_kinds <- list(
  run = list(class = "gr_trace", side = "runs"),
  bench = list(class = "hr_bench", side = "runs"),
  rubric = list(class = "hr_rubric", side = "runs"),
  contrast_registration = list(class = "hr_contrast_registration", side = "runs"),
  bench_report = list(class = "hr_bench_report", side = "runs"),
  agreement = list(class = "hr_agreement", side = "runs"),
  judge_validation = list(class = "hr_judge_validation", side = "heldout"),
  judge_registration = list(class = "hr_judge_registration", side = "heldout"),
  judge_admission = list(class = "hr_judge_admission", side = "heldout"),
  scores = list(class = "hr_scores", side = "heldout"),
  review_sample = list(class = "hr_review_sample", side = "heldout"),
  reference = list(class = "hr_reference", side = "heldout"),
  calibration = list(class = "hr_calibration", side = "heldout")
)

#' The store kind of an R object, or an error of class hr_store_unknown_kind.
#' @noRd
store_kind_of <- function(x) {
  kinds <- store_kinds()
  for (k in names(kinds)) {
    test <- kinds[[k]]$test
    if (inherits(x, kinds[[k]]$class) &&
        (is.null(test) || isTRUE(tryCatch(test(x), error = function(e) FALSE)))) {
      return(k)
    }
  }
  what <- if (is.function(x)) "a function" else paste(class(x), collapse = "/")
  more <- names(hr_state$store_kinds)
  gr_abort(sprintf(paste0("A store holds no object of class %s. It holds traces, benchmarks, ",
                          "rubrics, judge validation records, judge registrations and ",
                          "admissions, contrast registrations, human scores, review samples, ",
                          "references, calibrations, benchmark reports and agreement results%s."),
                   what,
                   if (length(more)) sprintf(", and the registered kinds %s",
                                             paste(more, collapse = ", ")) else ""),
           class = "hr_store_unknown_kind")
}

#' Refuse an object of the other side.
#' @noRd
store_side_check <- function(store, kind) {
  side <- store_kinds()[[kind]]$side
  if (!identical(side, store$holds)) {
    gr_abort(sprintf(paste0("A %s belongs in a %s store, and this store holds the %s side. ",
                            "Keep what a run is scored against apart from the runs: open a store ",
                            "with holds = \"%s\" for it."),
                     gsub("_", " ", kind), side, store$holds, side),
             class = "hr_store_wrong_side")
  }
  invisible(TRUE)
}

# ---- put ----------------------------------------------------------------------

#' Put a run, a benchmark or a record into a store
#'
#' `hr_store_put()` writes `x` to the store and returns its uid. Putting the same object again
#' writes nothing and returns the same uid. Call it after a run returns: a
#' store takes no part in a run, and `hr_store_put()` refuses to run inside a
#' module's or step's function (see "The writer guard").
#'
#' @section What can be put:
#' \describe{
#'   \item{A trace}{From [hr_trace()], a run, or [hr_trace_read()]. Written as
#'     `runs/<uid>.json`, a header with the run's fields, actor, settings,
#'     counters and run-time cost, and `steps/<uid>.json`, its steps with
#'     every prompt and reply.}
#'   \item{A benchmark}{From [hr_benchmark()] or [hr_bench_read()]. Each run's
#'     trace is stored as a run whose `parent_uid` is the benchmark's uid. The
#'     benchmark's file, `benches/<uid>.json`, holds its rows with the type of
#'     every column, its attributes, the uids of its runs in order and the
#'     benchmark's own trace as a container: its fields and counters, without
#'     the steps it took from its runs. [hr_store_bench()] rebuilds it.}
#'   \item{Records}{An [hr_rubric()], a judge validation record, an
#'     [hr_judge_registration()], an [hr_judge_admit()] admission, an
#'     [hr_register_contrasts()] registration, [hr_scores()],
#'     [hr_review_sample()], an [hr_reference()], an [hr_calibrate_signal()]
#'     calibration, an [hr_report()] and an [hr_agreement()] result, each as
#'     `objects/<kind>/<uid>.json`. A rubric, a validation record, a judge
#'     registration, an admission and a contrast registration are written in
#'     their portable form, so their `rubric_sha256` and `record_sha256`
#'     survive the store. The others are written with the type of every value
#'     and come back [identical()].}
#'   \item{Registered kinds}{An object of a kind added with
#'     [hr_register_store_kind()], written as the rows its `to_record()`
#'     returns, in `objects/<kind>/<uid>.json`. For a [gr_read_many()] result
#'     that is its summary rows: each document's name, answer text (and
#'     premise, when the recipe checks premises), status, counts and cost.
#'     The answer objects, their sources, the traces and the document text
#'     stay out. A label sheet is written whole, with its attributes.}
#' }
#' In a store created with `content = "none"`, a trace and a benchmark are
#' written without their text, and records are refused with an error of
#' class `hr_store_content_none`: see [hr_store()] for what such a store
#' keeps.
#'
#' Anything else is refused with an error of class `hr_store_unknown_kind`,
#' and an object that holds a function, an environment or another value a
#' file has no type for with `hr_store_unsupported`.
#'
#' A rubric belongs on the runs side and its validation records on the
#' heldout side. Put a rubric that carries records into a runs store and the
#' rubric is written without them, with a warning of class
#' `hr_store_split`; put it into a heldout store and each record is written
#' as its own object, linked to the rubric by `rubric_sha256`, and the uids
#' of the records are returned. A rubric with no records put into a heldout
#' store is refused with `hr_store_wrong_side`, as is any other object of the
#' other side.
#'
#' @section uids and snapshots:
#' A uid is the SHA-256 of the file's canonical JSON without `uid`,
#' `stored_utc` and `harnessr` (the package version), so it covers
#' everything else the file holds, `name`, `tags` and the mask setting
#' included. A run header holds `steps_sha256`, the hash of its steps file,
#' so the run's uid covers its steps. Two files leave out one more field. A
#' steps file is named by its run's uid and checked by its own
#' `steps_sha256`, the hash of the file without that field. A benchmark's
#' uid leaves out `child_uids`, the uids of its runs, which are made from
#' the benchmark's uid; each run's entry in `children` holds a hash of the
#' run that the benchmark's uid does cover. Every reader computes the hash again
#' and refuses a file that no longer matches with an error of class
#' `hr_store_corrupt`. A uid uses no random numbers, so a put leaves
#' `.Random.seed` as it was.
#'
#' A trace put again after more requests were recorded on it is a new
#' snapshot with a new uid. When an earlier snapshot has the same `run_id`
#' and start time, the same mask setting, and steps that begin the new
#' steps, the new header names it in `supersedes`; [hr_store_runs()] then
#' lists the latest snapshot only, unless `all = TRUE`. A trace put under
#' another mask setting, or one that is not a continuation, is a run of its
#' own, and so is a trace put again with no new requests under another `name`
#' or `tags`: both entries stay in the default listing. The same trace put by
#' another harnessr version has the same uid, since the version is not
#' hashed, and is not written again. A run read back
#' with [hr_store_get()] and put into the same store with the same `name` and
#' `tags` returns its own uid, and so does a benchmark read back with
#' [hr_store_bench()] and put back unchanged: its runs are not written again.
#'
#' @section Every file:
#' Each file is one JSON object in canonical form with a final newline:
#' `format` (`"harnessr-store-object"`), `hr_schema_version` (1), `harnessr`,
#' `uid`, `kind`, `stored_utc`, `content`, `mask`, `masked` (how many
#' strings masking replaced; in a run header, for the whole run), `name`,
#' `tags`, and the fields of its kind. A file is written to
#' `<file>.tmp-<pid>-<uid>` and renamed, steps before their header and runs
#' before their benchmark; readers skip temporary files. There is no shared
#' index and no lock.
#'
#' @section Erasing a run:
#' A run is two files, `runs/<uid>.json` and `steps/<uid>.json`, and each
#' snapshot of it is a full copy: deleting the latest snapshot leaves every
#' prompt and reply in the earlier ones. The same trace put under another
#' `name` or `tags` is a run of its own with no `supersedes`, and holds the
#' same prompts too. Every snapshot and every such copy has the run's
#' `run_id`, so `hr_store_runs(store, all = TRUE, run_id = id)` lists them
#' all. To erase a run, delete both files of each run it lists.
#'
#' A benchmark's runs are read with it, so [hr_store_bench()] refuses a
#' benchmark with one of its runs deleted with an error of class
#' `hr_store_corrupt`. To erase a benchmark's run, erase the whole
#' benchmark: delete `benches/<uid>.json` and both files of every run whose
#' `parent_uid` is its uid.
#'
#' @section Masking and replay:
#' In a store created with `mask = TRUE`, each string of a run and a
#' benchmark, its `name` and `tags` included, is masked as [hr_trace_save()]
#' masks a trace, and `masked` records how many parts were replaced. A step keeps the `replay_key` it
#' recorded from the prompt as it was sent, so a masked run replays. A step
#' recorded before replay keys existed (readgpt 0.6.0) is looked up by its
#' prompt at replay; when masking changed such a prompt, the run is stored
#' with `replayable = FALSE` and [hr_replay_client()] refuses it with an
#' error of class `hr_store_unreplayable`. A record (a rubric, a judge
#' validation, a registration and the other objects) is written unchanged:
#' masking would change what its hash covers. In a masked store, a record
#' that holds a key-shaped string, in its `name` or `tags` too, is refused
#' with `hr_store_unmaskable`.
#'
#' @section The writer guard:
#' `hr_store_put()` refuses, with an error of class `hr_store_inside_run`, a
#' call made while a module's or step's function runs: an arm or a chain in
#' [hr_benchmark()], a step, a reader, segmenter, extractor, cleaner or
#' embedder, or a module [hr_check_module()] runs. It looks for a marker
#' those places leave on the call stack, and for a registered module's
#' function on the stack. The guard catches code that couples a run, by
#' accident, to the records it is scored against. It is not a security
#' boundary: work sent to a parallel worker and a callback run later have no
#' marker above them, and nothing in R stops a process from opening both
#' directories. To keep the heldout side from a run, give the two stores to
#' different users with file permissions, and run the scoring step as a user
#' who can read both.
#'
#' @param store An [hr_store()], or the path of one.
#' @param x What to put: a trace, a benchmark, or one of the records above.
#' @param name `NULL`, or one string naming the object, written in its file.
#' @param tags `NULL`, or a character vector of labels, written in its file.
#' @return The uid, invisibly: 64 lowercase hex digits. For a rubric put into
#'   a heldout store, the uids of its validation records.
#' @seealso [hr_store()], [hr_store_get()], [hr_store_runs()],
#'   [hr_store_bench()],
#'   `vignette("sharing")`, section "A run store"
#' @family store
#' @export
#' @examples
#' s <- hr_store(file.path(tempdir(), "store-put"))
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' tr <- hr_trace()
#' invisible(hr_call(cl, "What was revenue?", trace = tr))
#' uid <- hr_store_put(s, tr, name = "revenue", tags = "example")
#' identical(hr_store_put(s, tr, name = "revenue", tags = "example"), uid)
#'
#' # The run replays from the store, with no client.
#' back <- hr_store_get(s, uid)
#' hr_call(hr_replay_client(back), "What was revenue?")$text
#'
#' # A heldout record is refused by a runs store.
#' ref <- hr_reference(items = list(q1 = "France"), labels = "Paris", cluster = "a")
#' try(hr_store_put(s, ref))
#' unlink(s$path, recursive = TRUE)
hr_store_put <- function(store, x, name = NULL, tags = NULL) {
  store_guard()
  store <- store_open(store)
  if (inherits(store, "hr_store_db")) {
    gr_abort(paste0("A store read from a database with hr_store_db() is read only: the directory ",
                    "is the record. Put the object into the directory store, then import it ",
                    "with hr_store_import()."),
             class = "hr_store_read_only")
  }
  if (!is.null(name) && (!is.character(name) || length(name) != 1L || is.na(name))) {
    gr_abort("`name` must be NULL or one string.", class = "gr_bad_setting")
  }
  if (!is.null(tags) && (!is.character(tags) || anyNA(tags))) {
    gr_abort("`tags` must be NULL or a character vector with no NA.", class = "gr_bad_setting")
  }
  tags <- unname(as.character(tags))
  kind <- store_kind_of(x)
  # A run's or a benchmark's name and tags are masked as its body is, here,
  # so a put again is compared by the name that was written.
  masked <- 0L
  if (isTRUE(store$mask) && kind %in% c("run", "bench")) {
    m <- mask_secrets_walk(list(name = name, tags = tags))
    name <- m$value$name
    tags <- m$value$tags
    masked <- m$n
  }
  if (kind == "rubric") return(invisible(store_put_rubric(store, x, name, tags)))
  store_side_check(store, kind)
  uid <- switch(kind,
                run = store_put_run(store, x, name, tags, masked),
                bench = store_put_bench(store, x, name, tags, masked),
                store_put_object(store, kind, x, name, tags))
  invisible(uid)
}

# ---- runs ---------------------------------------------------------------------

#' A run as the store writes it: the steps file and the header, both masked
#' when the store masks, the header without its uid. `parent_uid` is set by
#' the caller for a benchmark's run.
#' @noRd
store_run_parts <- function(store, trace, name = NULL, tags = NULL) {
  obj <- trace_as_read(trace_save_list(trace))
  steps <- obj[["steps"]] %||% list()
  obj[["steps"]] <- NULL
  obj[["masked"]] <- NULL
  masked_head <- 0L
  masked_steps <- 0L
  replayable <- TRUE
  # A run read from a content = "none" store is written as "none" in any
  # store: the stricter of the run and the store applies.
  if (store_none_marked(trace)) store$content <- "none"
  if (identical(store$content, "none")) {
    # The allowlist of core-store-none.R: structure kept, text dropped. A run
    # without its prompts cannot be replayed.
    obj <- store_none_trace(obj)
    steps <- lapply(steps, store_none_step)
    replayable <- FALSE
  }
  if (isTRUE(store$mask)) {
    # A step without a replay key is found at replay by its prompt, so a
    # prompt masking changed cannot be found again.
    for (st in steps) {
      legacy <- is.list(st) && !identical(st[["kind"]], "local") &&
        !(is.character(st[["replay_key"]]) && length(st[["replay_key"]]) == 1L)
      if (legacy && mask_secrets_walk(st[["prompt"]])$n > 0L) replayable <- FALSE
    }
    mh <- mask_secrets_walk(obj)
    ms <- mask_secrets_walk(steps)
    obj <- mh$value
    steps <- ms$value
    masked_head <- mh$n
    masked_steps <- ms$n
  }
  steps_env <- store_envelope("steps", store, list(n_steps = length(steps), steps = steps),
                              masked = masked_steps)
  steps_env["steps_sha256"] <- list(NULL)
  steps_sha <- store_content_sha256(steps_env)
  head <- store_envelope("run", store, list(
    replayable = replayable, parent_uid = NULL, supersedes = NULL,
    run_id = obj[["run_id"]], started_utc = obj[["started"]], n_steps = length(steps),
    steps_sha256 = steps_sha, trace = obj), name = name, tags = tags,
    masked = masked_head + masked_steps)
  list(head = head, steps = steps_env, steps_sha256 = steps_sha)
}

#' Write a run's files, steps first, and return its uid.
#' @noRd
store_write_run <- function(store, parts) {
  files <- store_run_files(store, parts)
  store_write_files(files$files)
  files$uid
}

#' A run's uid and its two files, steps first, as store_file_bytes() gives
#' them: both are held to their limits before either is written.
#' @noRd
store_run_files <- function(store, parts) {
  uid <- store_content_sha256(parts$head)
  parts$head$uid <- uid
  parts$steps$uid <- uid
  parts$steps$steps_sha256 <- parts$steps_sha256
  name <- paste0(uid, ".json")
  list(uid = uid, files = list(
    store_file_bytes(file.path(store$path, "steps", name), parts$steps,
                     .hr_store_max_bytes[["steps"]]),
    store_file_bytes(file.path(store$path, "runs", name), parts$head,
                     .hr_store_max_bytes[["run"]])))
}

#' Put one trace: a new run, the same run again, or a later snapshot of one.
#' `masked` is how many parts of its name and tags masking replaced.
#' @noRd
store_put_run <- function(store, trace, name, tags, masked = 0L) {
  # A run read back from this store is that run: its summary is counted again
  # on reading, so writing it would make a near copy with a new uid.
  own <- get0("store_uid", envir = trace, inherits = FALSE)
  own_file <- file.path(store$path, "runs", paste0(as_chr1(own, "none"), ".json"))
  if (inherits(trace, "hr_trace_saved") && is.character(own) && length(own) == 1L &&
      grepl("^[0-9a-f]{64}$", own) && file.exists(own_file)) {
    h <- store_read_file(own_file, "run")
    same_tags <- identical(as.character(unlist(h$tags, use.names = FALSE)), tags)
    if (identical(h$name, name) && same_tags) return(own)
  }
  parts <- store_run_parts(store, trace, name, tags)
  parts$head$masked <- as.integer(parts$head$masked + masked)
  uid <- store_content_sha256(parts$head)
  if (file.exists(file.path(store$path, "runs", paste0(uid, ".json")))) return(uid)
  earlier <- store_snapshot_of(store, parts)
  if (!is.null(earlier)) {
    if (identical(earlier$same, TRUE)) return(earlier$uid)
    parts$head$supersedes <- earlier$uid
  }
  store_write_run(store, parts)
}

#' The latest stored snapshot a new trace continues, or NULL: same run_id and
#' start, same mask, no parent, and steps that begin the new steps, fewer of
#' them unless it is the same trace. `same` is TRUE when the trace is that
#' snapshot, put again.
#' @noRd
store_snapshot_of <- function(store, parts) {
  head <- parts$head
  run_id <- head$run_id
  if (!is.character(run_id) || length(run_id) != 1L) return(NULL)
  cand <- list()
  for (f in store_files_of_run(file.path(store$path, "runs"), run_id)) {
    h <- store_read_file(f, "run")
    if (!identical(h$run_id, run_id) || !identical(h$started_utc, head$started_utc) ||
        !identical(h$mask, head$mask) || !is.null(h$parent_uid) ||
        h$n_steps > head$n_steps) {
      next
    }
    cand[[h$uid]] <- h
  }
  if (!length(cand)) return(NULL)
  # The tip of the chain: a snapshot no other candidate supersedes.
  superseded <- unlist(lapply(cand, function(h) h$supersedes), use.names = FALSE)
  tips <- cand[!names(cand) %in% superseded]
  if (!length(tips)) tips <- cand
  # The copy with the same name and tags comes first: a copy put under
  # another name is a run of its own while this one has a snapshot to continue.
  tags_of <- function(h) as.character(unlist(h$tags, use.names = FALSE))
  own <- vapply(tips, function(h) {
    identical(h$name, head$name) && identical(tags_of(h), tags_of(head))
  }, logical(1))
  tips <- tips[order(own, vapply(tips, function(h) as.numeric(h$n_steps), numeric(1)),
                     vapply(tips, function(h) as_chr1(h$stored_utc, ""), character(1)),
                     decreasing = TRUE, method = "radix")]
  new_steps <- parts$steps$steps
  mine <- store_content_sha256(store_snapshot_key(head))
  for (h in tips) {
    st <- store_read_file(file.path(store$path, "steps", paste0(h$uid, ".json")), "steps")
    n <- length(st$steps)
    if (n > length(new_steps)) next
    if (!identical(store_canonical(st$steps), store_canonical(new_steps[seq_len(n)]))) next
    same <- identical(store_content_sha256(store_snapshot_key(h)), mine)
    # The same steps under another name or tags are a run of their own, not
    # a later snapshot: no request was added.
    if (!same && n == length(new_steps)) next
    return(list(uid = h$uid, same = same))
  }
  NULL
}

#' The headers in a store's runs directory that name `run_id`.
#'
#' Reading every header for every put made filling a store quadratic, so what
#' each header names is kept for the session, by its path, size and time. It
#' only picks the files to read: the caller reads and checks each one, and a
#' file that is new or has changed is looked at again.
#' @noRd
store_files_of_run <- function(dir, run_id) {
  files <- store_uid_files(dir)
  if (!length(files)) return(files)
  info <- file.info(files, extra_cols = FALSE)
  key <- sprintf("%s %.0f %.6f", files, info$size, as.numeric(info$mtime))
  dir <- normalizePath(dir, winslash = "/")
  held <- hr_state$store_run_ids[[dir]]
  at <- match(key, held$key)
  ids <- held$ids[at]
  new <- which(is.na(at))
  ids[new] <- lapply(files[new], store_header_run_ids)
  hr_state$store_run_ids[[dir]] <- list(key = key, ids = ids)
  want <- substring(store_canonical(list(run_id = run_id)), 2L)
  want <- substr(want, 1L, nchar(want) - 1L)
  files[vapply(ids, function(x) want %in% x, logical(1))]
}

#' Every `"run_id":"..."` member in a header, as it is written there.
#' @noRd
store_header_run_ids <- function(file) {
  b <- readBin(file, "raw", n = file.size(file))
  txt <- rawToChar(b[b != as.raw(0L)])
  m <- gregexpr('"run_id":"[^"\\\\]*+(?:\\\\.[^"\\\\]*+)*+"', txt, perl = TRUE, useBytes = TRUE)
  mark_utf8(unique(regmatches(txt, m)[[1]]))
}

#' A header without `supersedes`, for telling the same trace put again from a
#' later snapshot.
#' @noRd
store_snapshot_key <- function(head) {
  head["supersedes"] <- list(NULL)
  head
}

# ---- benchmarks ---------------------------------------------------------------

#' Put a benchmark: its runs, then the benchmark file. `masked` is how many
#' parts of its name and tags masking replaced.
#' @noRd
store_put_bench <- function(store, bench, name, tags, masked = 0L) {
  if (!is.data.frame(bench)) {
    gr_abort("`x` must be an hr_benchmark() result.", class = "hr_bad_bench")
  }
  # A benchmark read from a content = "none" store is written as "none" in
  # any store, as its runs are.
  if (store_none_marked(attr(bench, "trace")) ||
      any(vapply(attr(bench, "traces") %||% list(), store_none_marked, logical(1)))) {
    store$content <- "none"
  }
  if (identical(store$content, "none")) bench <- store_none_bench(bench)
  head <- bench_file_head(bench)
  traces <- attr(bench, "traces")
  parent <- attr(bench, "trace")
  if (!is.null(traces) && (!is.list(traces) || is.object(traces) ||
                           !all(vapply(traces, inherits, logical(1), "gr_trace")))) {
    store_unsupported("attribute `traces`", "it is not a list of traces")
  }
  if (!is.null(parent) && !inherits(parent, "gr_trace")) {
    store_unsupported("attribute `trace`", "it is not a trace")
  }
  if (isTRUE(store$mask)) {
    m <- mask_secrets_walk(head)
    head <- m$value
    masked <- masked + m$n
  }
  own <- store_bench_own(store, head, traces, parent, name, tags)
  if (!is.null(own)) return(own)
  children <- lapply(traces %||% list(), store_run_parts, store = store)
  container <- NULL
  if (!is.null(parent)) {
    cp <- store_run_parts(store, parent)
    container <- cp$head$trace
    own <- cp$steps$steps
    rebuilt <- store_container_steps(lapply(children, function(p) p$steps$steps),
                                     lapply(children, function(p) p$head$trace))
    container["steps"] <- list(
      if (identical(store_canonical(rebuilt), store_canonical(own))) NULL else own)
    masked <- masked + cp$head$masked
  }
  nms <- names(traces)
  kids <- lapply(seq_along(children), function(i) {
    p <- children[[i]]$head
    list(run_id = if (is.null(nms)) NULL else nms[[i]],
         content_uid = store_content_sha256(p))
  })
  env <- store_envelope("bench", store, c(head, list(container = container, children = kids)),
                        name = name, tags = tags, masked = masked)
  uid <- store_content_sha256(env)
  path <- file.path(store$path, "benches", paste0(uid, ".json"))
  if (file.exists(path)) return(uid)
  # Every file is held to its limit before the first is written.
  runs <- lapply(children, function(p) {
    p$head$parent_uid <- uid
    store_run_files(store, p)
  })
  env$uid <- uid
  env$child_uids <- I(vapply(unname(runs), function(r) r$uid, character(1)))
  bench_file <- store_file_bytes(path, env, .hr_store_max_bytes[["bench"]])
  for (r in runs) store_write_files(r$files)
  store_write_files(list(bench_file))
  uid
}

#' The uid of a benchmark read back from this store with hr_store_bench()
#' and put again unchanged, or NULL. Its traces' summaries are counted again
#' on reading, so writing it would make a near copy with a new uid and a
#' second copy of every run. Unchanged means the same name and tags, the
#' same rows and attributes (`head`, masked as the store masks), and the
#' same runs, read from this store, under the same names.
#' @noRd
store_bench_own <- function(store, head, traces, parent, name, tags) {
  saved_uid <- function(tr) {
    u <- if (inherits(tr, "hr_trace_saved")) get0("store_uid", envir = tr, inherits = FALSE)
    if (is.character(u) && length(u) == 1L && grepl("^[0-9a-f]{64}$", u)) u else NA_character_
  }
  own <- if (is.null(parent)) NA_character_ else saved_uid(parent)
  if (is.na(own)) return(NULL)
  path <- file.path(store$path, "benches", paste0(own, ".json"))
  if (!file.exists(path)) return(NULL)
  obj <- store_read_file(path, "bench")
  same_tags <- identical(as.character(unlist(obj$tags, use.names = FALSE)), tags)
  if (!identical(obj$name, name) || !same_tags) return(NULL)
  kids <- obj$children %||% list()
  kid_uids <- as.character(unlist(obj$child_uids, use.names = FALSE))
  if (length(kids) != length(traces) ||
      !identical(vapply(traces %||% list(), saved_uid, character(1), USE.NAMES = FALSE), kid_uids)) {
    return(NULL)
  }
  kid_names <- lapply(kids, function(k) k$run_id)
  if (!identical(names(traces), if (length(kids) && all(vapply(kid_names, is.character, logical(1)))) {
    vapply(kid_names, identity, character(1))
  })) {
    return(NULL)
  }
  if (!identical(store_canonical(obj[names(head)]), store_canonical(head))) return(NULL)
  own
}

#' A benchmark's trace steps, built from its runs' steps in order as
#' bench_fold() folds them: numbered on, stamped with the run's document and
#' recipe where a step names none, and with the run's id as `ledger_id`.
#' @noRd
store_container_steps <- function(child_steps, child_heads) {
  out <- list()
  for (k in seq_along(child_steps)) {
    meta <- child_heads[[k]][["meta"]]
    meta <- if (is.list(meta)) meta else list()
    src <- meta[["source", exact = TRUE]]
    rec <- as_chr1(meta[["recipe", exact = TRUE]], NA_character_)
    run_id <- child_heads[[k]][["run_id"]]
    off <- length(out)
    for (st in child_steps[[k]]) {
      st$step <- st$step + off
      if (is.null(st[["source", exact = TRUE]]) && !is.null(src)) st$source <- as_chr1(src, NA_character_)
      if (!is_nonblank(as_chr1(st[["recipe", exact = TRUE]], NA_character_)) && is_nonblank(rec)) {
        st$recipe <- rec
      }
      st$ledger_id <- run_id
      out[[length(out) + 1L]] <- st
    }
  }
  out
}

# ---- records ------------------------------------------------------------------

#' Put a rubric: on the runs side without its validation records, on the
#' heldout side its records only.
#' @noRd
store_put_rubric <- function(store, rubric, name, tags) {
  rubric <- check_rubric(rubric, "x")
  if (identical(store$content, "none")) store_none_refuse("rubric")
  recs <- rubric$validations
  if (identical(store$holds, "heldout")) {
    if (!length(recs)) store_side_check(store, "rubric")
    return(vapply(recs, function(v) store_put_object(store, "judge_validation", v, name, tags),
                  character(1)))
  }
  if (length(recs)) {
    gr_warn(sprintf(paste0("The rubric carries %d judge validation record(s), which belong on the ",
                           "heldout side. The rubric was written without them; put the rubric ",
                           "into a heldout store to keep them there."), length(recs)),
            class = "hr_store_split")
  }
  rubric$validations <- list()
  store_put_object(store, "rubric", rubric, name, tags)
}

#' The body of a record's file: its value, or its portable form and hash. A
#' registered kind's body is its rows.
#' @noRd
store_object_body <- function(kind, x) {
  if (!is.null(store_registered(kind))) return(store_rows_body(kind, x))
  switch(kind,
    rubric = {
      env <- envelope_make(.hr_rubric_format, .hr_rubric_schema_version, rubric_body(x),
                           sha256_field = "rubric_sha256",
                           sha256_of = function(obj) obj[["rubric"]])
      list(portable = env, portable_sha256 = env$rubric_sha256, rubric_sha256 = env$rubric_sha256)
    },
    judge_validation = {
      validation_check_intact(x, "x")
      env <- validation_envelope(x)
      rs <- x$config[["rubric_sha256", exact = TRUE]]
      list(portable = env, portable_sha256 = env$record_sha256,
           rubric_sha256 = if (is.character(rs) && length(rs) == 1L) rs)
    },
    judge_registration = {
      registration_check_intact(x, "x")
      env <- envelope_make(.hr_registration_format, .hr_registration_version,
                           registration_body(x), sha256_field = "record_sha256")
      list(portable = env, portable_sha256 = env$record_sha256)
    },
    judge_admission = {
      admission_check_intact(x, "x")
      env <- envelope_make(.hr_admission_format, .hr_admission_version, admission_body(x),
                           sha256_field = "record_sha256")
      list(portable = env, portable_sha256 = env$record_sha256)
    },
    contrast_registration = {
      check_registration(x)
      env <- registration_envelope(x)
      list(portable = env, portable_sha256 = env$record_sha256)
    },
    reference = {
      check_reference(x)
      lock <- x$.lock
      v <- unclass(x)
      v$.lock <- NULL
      list(value = store_value_out(v, "the reference"), locked = isTRUE(lock$locked),
           locked_at = if (isTRUE(lock$locked)) as_chr1(lock$locked_at, NA_character_))
    },
    list(value = store_value_out(x, sprintf("the %s", gsub("_", " ", kind)))))
}

#' Put one record into objects/<kind>/.
#' @noRd
store_put_object <- function(store, kind, x, name, tags) {
  store_side_check(store, kind)
  if (identical(store$content, "none")) store_none_refuse(kind)
  body <- store_object_body(kind, x)
  if (isTRUE(store$mask) && mask_secrets_walk(list(body, name, tags))$n > 0L) {
    gr_abort(sprintf(paste0("This %s, or its name or tags, holds a key-shaped string, and the ",
                            "store masks. A record is ",
                            "written unchanged, since masking would change what its hash covers, ",
                            "so it was not written. Remove the key from it and put it again."),
                     gsub("_", " ", kind)),
             class = "hr_store_unmaskable")
  }
  env <- store_envelope(kind, store, body, name = name, tags = tags)
  uid <- store_content_sha256(env)
  env$uid <- uid
  store_write_file(file.path(store$path, "objects", kind, paste0(uid, ".json")), env,
                   .hr_store_max_bytes[["object"]])
  uid
}

#' A contrast registration's portable form, with `record_sha256` over it.
#' The names differ from the judge registration's format
#' (core-bench-judge-admit.R).
#' @noRd
.hr_contrast_registration_format <- "harnessr-contrast-registration"
#' @noRd
.hr_contrast_registration_version <- 1L

#' @noRd
registration_envelope <- function(reg) {
  v <- unclass(reg)
  v$origin <- NULL
  v$record_sha256 <- NULL
  envelope_make(.hr_contrast_registration_format, .hr_contrast_registration_version,
                list(registration = store_value_out(v, "the registration")),
                sha256_field = "record_sha256")
}

#' The `record_sha256` a registration's portable form has, or would have.
#' @noRd
registration_record_sha256 <- function(reg) registration_envelope(reg)[["record_sha256"]]

# ---- get ----------------------------------------------------------------------

#' Read one object back from a store
#'
#' `hr_store_get()` finds the uid among the store's runs, benchmarks and
#' records and rebuilds the object.
#'
#' - A run comes back as a trace, read as [hr_trace_read()] reads a saved
#'   trace: a record with class `c("hr_trace_saved", "gr_trace")` that takes
#'   no new requests. It replays through [hr_replay_client()] unless it was
#'   stored with `replayable = FALSE` (see [hr_store_put()]). It has three
#'   fields more: `store_uid`, `replayable` and `parent_uid`. `masked_at_save`
#'   is the run's `masked` count. Keys inside its settings, steps and meta
#'   come back in sorted order, as the store wrote them. A run from a store
#'   created with `content = "none"` comes back without its text, with a
#'   field `content` set to `"none"`, and is not replayable.
#' - A benchmark comes back as [hr_store_bench()] gives it.
#' - A judge validation record comes back with `origin = "file"` and its
#'   `record_sha256` checked, as from [hr_judge_validation_read()], so
#'   [hr_judge_valid()] checks it by that hash and [hr_scorer_judge()] refuses
#'   it unless you pass `trust = TRUE` or revalidate it.
#' - A judge registration comes back as from [hr_judge_registration_read()],
#'   and an admission as [hr_judge_admit()] made it, each with
#'   `origin = "file"` and its `record_sha256` checked. A registration read
#'   back is one [hr_judge_validate()] and [hr_judge_admit()] take as
#'   `registration`.
#' - A contrast registration comes back with `origin = "file"` and its
#'   `record_sha256`, which [hr_report()] checks in place of its `hash`.
#' - A rubric comes back as from [hr_rubric_read()], with no validation
#'   records.
#' - A reference comes back with its lock as it was when it was put: a
#'   reference a benchmark had begun to score stays locked.
#' - An object of a kind registered with [hr_register_store_kind()] comes
#'   back as its `from_record()` makes it from the stored rows, or as the
#'   rows when it has none: the summary rows of a [gr_read_many()] result,
#'   and a label sheet [identical()] to what was put.
#' - Every other record comes back [identical()] to what was put.
#'
#' `hr_store_get()` computes the hash of every file it reads again. A file changed after it was
#' written is refused with an error of class `hr_store_corrupt`, a run,
#' benchmark or record of the other side, copied into the directory by hand,
#' with `hr_store_wrong_side`, a file from a newer harnessr with
#' `hr_store_newer`, and a file of a kind not registered in this session with
#' `hr_store_unknown_kind`: load the package that registered the kind with
#' [hr_register_store_kind()], or, for a store a newer harnessr wrote, update
#' harnessr. It reads JSON only: an R
#' serialisation in a store file is refused with `hr_store_corrupt` and
#' `hr_file_rds`. A uid the store does not hold is an error of class
#' `hr_store_missing`.
#'
#' A whole number no double holds, such as a long 64-bit id in a run's `meta`,
#' is stored and read back as text with every digit.
#'
#' @param store An [hr_store()], or the path of one.
#' @param uid One uid, as [hr_store_put()] returned it or a reader lists it.
#' @return The object.
#' @seealso [hr_store_put()], [hr_store_bench()], [hr_store_runs()],
#'   `vignette("sharing")`, section "Reading a run back"
#' @family store
#' @export
#' @examples
#' s <- hr_store(file.path(tempdir(), "store-get"))
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' tr <- hr_trace()
#' invisible(hr_call(cl, "What was revenue?", trace = tr))
#' uid <- hr_store_put(s, tr)
#' back <- hr_store_get(s, uid)
#' hr_trace_summary(back)[, c("calls", "tokens_in", "tokens_out")]
#' unlink(s$path, recursive = TRUE)
hr_store_get <- function(store, uid) {
  store <- store_open(store)
  uid <- store_check_uid(uid)
  if (store_has(store, "run", uid)) return(store_get_run(store, uid))
  if (store_has(store, "bench", uid)) return(hr_store_bench(store, uid))
  for (k in store_object_kinds(store)) {
    if (store_has(store, "object", uid, k)) {
      # A file of the other side, copied in by hand, is refused as a put is.
      if (k %in% names(store_kinds())) store_side_check(store, k)
      return(store_get_object(store, uid, k))
    }
  }
  gr_abort(sprintf("The store at %s holds no object with uid %s.", store_label(store), uid),
           class = "hr_store_missing")
}

#' One uid, checked.
#' @noRd
store_check_uid <- function(uid) {
  if (!is.character(uid) || length(uid) != 1L || is.na(uid) || !grepl("^[0-9a-f]{64}$", uid)) {
    gr_abort("`uid` must be one uid: 64 lowercase hex digits.", class = "gr_bad_setting")
  }
  uid
}

#' A run's header and steps, read and checked against each other.
#' @noRd
store_read_run <- function(store, uid) {
  # A run copied by hand into a heldout store is refused as a put is.
  store_side_check(store, "run")
  head <- store_fetch(store, "run", uid)
  steps <- store_fetch(store, "steps", uid)
  if (!identical(head$steps_sha256, steps$steps_sha256)) {
    where <- store_where("steps", uid)
    store_corrupt(where, "its steps are not the ones its run header names",
                  if (inherits(store, "hr_store_db")) where
                  else file.path(store$path, "steps", paste0(uid, ".json")))
  }
  list(head = head, steps = steps)
}

#' A run as a read-only trace.
#' @noRd
store_get_run <- function(store, uid) {
  r <- store_read_run(store, uid)
  store_trace(r$head, r$steps$steps, uid)
}

#' A trace from a run header's trace fields and its steps.
#' @noRd
store_trace <- function(head, steps, uid) {
  obj <- head$trace
  if (!is.list(obj) || (length(obj) && is.null(names(obj)))) {
    store_corrupt(sprintf("runs/%s.json", uid), "`trace` is not a JSON object", uid)
  }
  obj$steps <- steps %||% list()
  if (isTRUE(head$mask)) obj$masked <- head$masked
  tr <- trace_from_json(obj, sprintf("runs/%s.json", uid))
  tr$store_uid <- uid
  tr$replayable <- !identical(head$replayable, FALSE)
  tr$parent_uid <- as_chr1(head$parent_uid, NA_character_)
  # A run from a content = "none" store: hr_bench_outputs() and
  # hr_replay_client() read this mark and refuse it.
  if (identical(head$content, "none")) tr$content <- "none"
  tr
}

#' A record from its file.
#' @noRd
store_get_object <- function(store, uid, kind) {
  if (!kind %in% setdiff(names(store_kinds()), c("run", "bench"))) {
    store_unknown_kind(kind)
  }
  obj <- store_fetch(store, "object", uid, kind)
  where <- store_where("object", uid, kind)
  path <- if (inherits(store, "hr_store_db")) where
          else file.path(store$path, "objects", kind, paste0(uid, ".json"))
  fail <- function(e) {
    store_corrupt(where, conditionMessage(e), path,
                  setdiff(class(e), c("hr_store_corrupt", "gr_error", "error", "condition")))
  }
  if (!is.null(store_registered(kind))) {
    return(tryCatch(store_rows_object(obj, kind, where, path), hr_file_error = fail))
  }
  tryCatch(switch(kind,
    rubric = hr_rubric_read(obj$portable),
    judge_validation = hr_judge_validation_read(obj$portable),
    judge_registration = hr_judge_registration_read(obj$portable),
    judge_admission = admission_read(obj$portable),
    contrast_registration = {
      env <- envelope_read(obj$portable, .hr_contrast_registration_format,
                           .hr_contrast_registration_version,
                           known = "registration", sha256_field = "record_sha256")
      reg <- store_value_in(env$registration, "registration")
      reg$origin <- "file"
      reg$record_sha256 <- env$record_sha256
      structure(reg, class = "hr_contrast_registration")
    },
    reference = {
      ref <- store_value_in(obj$value, "value")
      if (!is.list(ref) || !hash_same(reference_hash(ref), ref$hash)) {
        store_corrupt(where, "the reference does not match its hash", path)
      }
      lock <- new.env(parent = emptyenv())
      lock$locked <- isTRUE(obj$locked)
      if (lock$locked) {
        lock$locked_at <- as_chr1(obj$locked_at, NA_character_)
        lock$hash <- ref$hash
      }
      ref$.lock <- lock
      structure(ref, class = "hr_reference")
    },
    {
      out <- store_value_in(obj$value, "value")
      if (!inherits(out, .hr_store_kinds[[kind]]$class)) {
        store_corrupt(where, sprintf("it does not hold an object of class %s",
                                     .hr_store_kinds[[kind]]$class), path)
      }
      out
    }),
    hr_file_error = fail, hr_bad_rubric = fail)
}
