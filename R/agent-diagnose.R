# agent-diagnose.R: a read-only look inside finished runs, for faults and
# for where the time, the steps and the money went.
#
# ag_audit() reads runs for leaks; hr_findings() summarises an experiment by
# arm. This reads each run's trace: the tool calls that failed and why, the
# calls the policy denied and the files put back, the test runs that could
# not run the tests, prompt-cache rewrites after compaction, repeat views of
# a file that had not changed, and the time spent waiting on the model, on
# tools and on tests. It changes nothing.

#' Diagnose finished runs
#'
#' `ag_diagnose()` reads every run folder under `path` (each folder holding a
#' `result.json` and the `trace.json` of [ag_run()]) and reports what went
#' wrong inside them, and where the steps, the time and the tokens went. It
#' is for finding faults in a task, a tool or the harness, the kind that
#' stays hidden in a pass rate: a test command that never ran, a path the
#' tools kept refusing, a rule that denied useful work. It writes nothing.
#'
#' Each problem is one row of `issues`, with the run, the step, the tool and
#' the first line of what the run was told:
#' \describe{
#'   \item{`tool_error`}{A tool call that came back with an error; `what` is
#'     its kind, such as `path_escape` or `no_match`.}
#'   \item{`denied`}{A call the policy denied; `what` is the rule.}
#'   \item{`put_back`}{Protected files a call changed, put back after it;
#'     `what` is `counted` when the change counted as a denial, `not_counted`
#'     when it did not (a test run's leftovers), and `unknown` for a trace
#'     too old to say.}
#'   \item{`tests_unrun`}{A test run that could not run the tests, such as
#'     one that found no test files; the model saw no result.}
#'   \item{`cache_rewrite`}{A model request whose prompt cache was mostly
#'     lost, so the prompt was written to the cache again; `what` is
#'     `after_compaction` when a compaction came since the request before
#'     it, and `other` when none did.}
#' }
#'
#' The prompt cache is followed through the run's own requests only: those
#' labelled `"agent.step.<n>"` when the trace has any, and otherwise every
#' request but a summariser's. A request made on the side, such as the one
#' a summary strategy makes (`"context.summary"`), has a different prompt,
#' and a request that failed or recorded no cache figures says nothing
#' about the cache, so none of these is read as a lost cache; all of them
#' still count in `steps` and in the token totals. `tokens_rewritten` is
#' what the requests with a lost cache wrote to it, each up to the amount
#' that request lost. It is 0 for a request whose provider reports no cache
#' writes; the lost cache is still counted in `cache_rewrites`, listed in
#' `issues` and named in `findings`.
#'
#' A merge of several agents' patches ([ag_swarm_combine()], [ag_swarm_arm()])
#' is no run of an agent, so it is left out, unless `path` is its folder.
#'
#' A line of text from a run that holds the value of a credential this
#' session knows (see [hr_secrets_found()]) is withheld.
#'
#' `model_s`, `tool_s` and `gate_s` do not add up to `seconds`: the rest is
#' setup, the harness's own work and any gate run the trace did not time.
#' The time sentence of `findings` gives that rest as its own share. A
#' `result.json` that cannot be read, or that holds no single value for a
#' field, gives `NA` there and does not stop the diagnosis.
#'
#' @param path A run folder, or a folder of run folders at any depth.
#' @return An object of class `ag_diagnosis`, a list with:
#'   \describe{
#'     \item{`runs`}{One row per run: `run_dir`, `task`, `status`,
#'       `stop_reason`, `steps` (model requests), `usd`, `seconds`,
#'       `model_s` and `tool_s` (seconds waiting on the model and on tool
#'       calls), `test_s` (the part of `tool_s` spent in `run_tests` calls
#'       the model made; the test gate's own runs are not in it),
#'       `tokens_in`, `tokens_out`, `tokens_cached`, `tokens_cache_write`,
#'       `tool_calls`, `tool_errors`, `denials`, `put_backs`, `test_runs`,
#'       `tests_unrun`, `compactions`, `cache_rewrites`, `tokens_rewritten`
#'       and `repeat_views` (views of the same lines of a file no call had
#'       changed since; a shell command may change any file, so one resets
#'       the count, as does an edit whose request is not on the trace; a
#'       view whose request is not there is not counted), `gate_runs`
#'       (test runs the harness made itself and recorded: the baseline,
#'       each round of the test gate and the hidden tests; these decide
#'       the result and are in neither `test_runs` nor `tool_calls`), `gate_s` (their seconds; `NA` when the trace did
#'       not time them, and then that time is in none of the columns
#'       above) and `trace_read` (`FALSE` when `trace.json` is missing or
#'       a trace file could not be read; the counts read from the trace
#'       are then missing or short, and `findings` says so).}
#'     \item{`issues`}{One row per problem: `run_dir`, `task`, `step`,
#'       `tool`, `kind`, `what` and `detail`.}
#'     \item{`findings`}{A character vector: what stands out, in words.}
#'     \item{`modules`}{[hr_module_indicators()] for each run, one row per
#'       carded module and trace segment (`segment` 0 is the first, then
#'       each resume), with `run_dir`: how often each module fired.}
#'     \item{`fill`}{One row per run: `requests` (the agent's model
#'       requests), `max_tokens` (its `context.max_tokens`), `fill_max`, the
#'       largest share of it a request's prompt filled, and
#'       `share_over_half`, the share of requests past half. `NA` when the
#'       cap is off or no request recorded its tokens.}
#'     \item{`duplicate_share`}{One row per run: `results` (tool results),
#'       their `tokens`, `duplicate_tokens` (the tokens of results whose
#'       text, white space aside, an earlier result in the run had) and
#'       `duplicate_share`.}
#'   }
#' @seealso [ag_trace_mine()] for one run's compactions, repeats and
#'   surprises, [ag_report()] and [hr_trace_html()] for the page of one run,
#'   [hr_module_indicators()], [ag_audit()], [ag_result()], [hr_findings()],
#'   `vignette("agent")`, section "A folder of runs", and `vignette("observe")`
#' @family agent
#' @export
#' @examplesIf nzchar(Sys.which("git")) && requireNamespace("testthat", quietly = TRUE)
#' # A small repository, a task and an offline scripted model.
#' source(system.file("examples", "scripted-run.R", package = "harnessr"), local = TRUE)
#' res <- ag_run(task, scripted_model(), hr_config("automated"), model = "mock-model",
#'               run_dir = tempfile("run-"))
#'
#' # A folder of run folders works the same way.
#' d <- ag_diagnose(res$run_dir)
#' d
#' d$runs[, c("task", "status", "steps", "tool_calls", "tool_errors")]
#' # The modules that fired.
#' d$modules[d$modules$fires > 0, c("kind", "name", "fires")]
ag_diagnose <- function(path) {
  if (!ag_is_string(path) || !dir.exists(path)) {
    ag_abort("`path` must be a run folder or a folder of runs.", "gr_bad_setting")
  }
  found <- ag_list_files(path, pattern = "^result\\.json$", recursive = TRUE, full.names = TRUE)
  dirs <- audit_sort(unique(dirname(found)))
  # A merge of patches is the harness's own work, not an agent's run. One that
  # `path` itself names is still read.
  if (!file.exists(file.path(path, "result.json"))) {
    dirs <- dirs[!vapply(dirs, ag_diag_is_merge, NA)]
  }
  parts <- lapply(dirs, ag_diag_run)
  runs <- if (length(parts)) do.call(rbind, lapply(parts, `[[`, "run")) else ag_diag_run_row()
  issues <- if (length(parts)) do.call(rbind, lapply(parts, `[[`, "issues")) else ag_diag_issue_rows()
  rownames(runs) <- NULL
  rownames(issues) <- NULL
  extra <- lapply(dirs, ag_diag_monitor)
  bind <- function(part, empty) {
    rows <- lapply(extra, `[[`, part)
    out <- if (length(rows)) do.call(rbind, rows) else empty
    rownames(out) <- NULL
    out
  }
  structure(list(runs = runs, issues = issues, findings = ag_diag_findings(runs, issues),
                 modules = bind("modules", ag_diag_modules_rows()),
                 fill = bind("fill", ag_diag_fill_rows()),
                 duplicate_share = bind("duplicate", ag_diag_dup_rows())),
            class = "ag_diagnosis")
}

#' Whether a run folder is of a merge (ag_merged_run()), which names in run.json
#' what it merged, if only an empty list.
#' @noRd
ag_diag_is_merge <- function(dir) {
  run <- tryCatch(suppressWarnings(jsonlite::read_json(file.path(dir, "run.json"))),
                  error = function(e) NULL)
  is.list(run) && "merged_from" %in% names(run)
}

#' The empty `modules` table of a diagnosis, with its columns.
#' @noRd
ag_diag_modules_rows <- function() {
  data.frame(run_dir = character(0), segment = integer(0), kind = character(0),
             name = character(0), fires = integer(0), first_step = integer(0),
             last_step = integer(0), tokens = numeric(0), usd = numeric(0),
             stringsAsFactors = FALSE)
}

#' The empty `fill` table of a diagnosis, with its columns.
#' @noRd
ag_diag_fill_rows <- function() {
  data.frame(run_dir = character(0), requests = integer(0), max_tokens = numeric(0),
             fill_max = numeric(0), share_over_half = numeric(0), stringsAsFactors = FALSE)
}

#' The empty `duplicate_share` table of a diagnosis, with its columns.
#' @noRd
ag_diag_dup_rows <- function() {
  data.frame(run_dir = character(0), results = integer(0), tokens = numeric(0),
             duplicate_tokens = numeric(0), duplicate_share = numeric(0),
             stringsAsFactors = FALSE)
}

#' A run folder's module indicators (hr_module_indicators() on each segment's
#' trace), how full its requests were against context.max_tokens, and the
#' share of its tool-result tokens that repeated an earlier result.
#' @noRd
ag_diag_monitor <- function(dir) {
  files <- ag_diag_trace_files(dir)
  traces <- lapply(files, function(f) tryCatch(hr_trace_read(f), error = function(e) NULL))
  segment <- as.integer(names(files))
  mods <- lapply(seq_along(traces), function(i) {
    if (is.null(traces[[i]])) return(NULL)
    m <- tryCatch(hr_module_indicators(traces[[i]]), error = function(e) NULL)
    if (is.null(m) || !nrow(m)) return(NULL)
    cbind(data.frame(run_dir = rep(dir, nrow(m)), segment = rep(segment[i], nrow(m)),
                     stringsAsFactors = FALSE), m)
  })
  mods <- Filter(Negate(is.null), mods)
  steps <- ag_diag_steps(dir)
  cfg_file <- file.path(dir, "config.rds")
  cfg <- if (file.exists(cfg_file)) tryCatch(readRDS(cfg_file), error = function(e) NULL)
  cap <- suppressWarnings(as.numeric(cfg$values[["context.max_tokens"]] %ag||% NA))
  if (!length(cap)) cap <- NA_real_
  prompt <- unlist(lapply(steps, function(s) {
    if (is.null(s$prompt) || identical(s$kind %ag||% "model", "local")) return(NULL)
    if (!startsWith(as.character(s$label %ag||% ""), "agent.step.")) return(NULL)
    suppressWarnings(as.numeric(s$tokens$input %ag||% NA))
  }))
  fill <- if (length(prompt) && is.finite(cap) && cap > 0) prompt / cap else numeric(0)
  fill <- fill[!is.na(fill)]
  # Tool results by their text with runs of white space made one space: a
  # result whose text an earlier one had is a repeat.
  obs <- unlist(lapply(steps, function(s) {
    d <- s$detail
    if (!identical(s$label %ag||% "", "event.tool") || is.null(d$observation)) return(NULL)
    as.character(d$observation)[1]
  }))
  norm <- gsub("[[:space:]]+", " ", trimws(obs %ag||% character(0)))
  tok <- if (length(norm)) vapply(norm, function(t) as.numeric(hr_count_tokens(t)), numeric(1),
                                  USE.NAMES = FALSE) else numeric(0)
  dup <- duplicated(vapply(norm, function(t) hr_hash(t), character(1), USE.NAMES = FALSE))
  list(modules = if (length(mods)) do.call(rbind, mods) else ag_diag_modules_rows(),
       fill = data.frame(run_dir = dir, requests = length(prompt), max_tokens = cap,
                         fill_max = if (length(fill)) max(fill) else NA_real_,
                         share_over_half = if (length(fill)) mean(fill > 0.5) else NA_real_,
                         stringsAsFactors = FALSE),
       duplicate = data.frame(run_dir = dir, results = length(norm), tokens = sum(tok),
                              duplicate_tokens = sum(tok[dup]),
                              duplicate_share = if (sum(tok) > 0) sum(tok[dup]) / sum(tok)
                                                else NA_real_,
                              stringsAsFactors = FALSE))
}

#' @export
print.ag_diagnosis <- function(x, ...) {
  r <- x$runs
  cat(sprintf("<ag_diagnosis> %d run(s), %d issue(s)\n", nrow(r), nrow(x$issues)))
  if (nrow(r)) {
    # A run with no readable result has no status; it is counted all the same.
    st <- table(ifelse(is.na(r$status), "no result", r$status))
    cat(sprintf("  status: %s\n", paste(sprintf("%s %d", names(st), as.integer(st)),
                                        collapse = ", ")))
  }
  for (f in x$findings) cat(sprintf("- %s\n", f))
  invisible(x)
}

#' One empty row-set of the `runs` table, with its columns.
#' @noRd
ag_diag_run_row <- function() {
  data.frame(run_dir = character(0), task = character(0), status = character(0),
             stop_reason = character(0), steps = integer(0), usd = numeric(0),
             seconds = numeric(0), model_s = numeric(0), tool_s = numeric(0),
             test_s = numeric(0), tokens_in = numeric(0), tokens_out = numeric(0),
             tokens_cached = numeric(0), tokens_cache_write = numeric(0),
             tool_calls = integer(0), tool_errors = integer(0), denials = integer(0),
             put_backs = integer(0), test_runs = integer(0), tests_unrun = integer(0),
             compactions = integer(0), cache_rewrites = integer(0),
             tokens_rewritten = numeric(0), repeat_views = integer(0),
             gate_runs = integer(0), gate_s = numeric(0), trace_read = logical(0),
             stringsAsFactors = FALSE)
}

#' Issue rows from vectors, or the empty table.
#' @noRd
ag_diag_issue_rows <- function(run_dir = character(0), task = character(0),
                               step = integer(0), tool = character(0), kind = character(0),
                               what = character(0), detail = character(0)) {
  data.frame(run_dir = run_dir, task = task, step = as.integer(step), tool = tool,
             kind = kind, what = what, detail = detail, stringsAsFactors = FALSE)
}

#' The first line of a text a run kept, at most 200 characters, withheld
#' when it holds a credential's value.
#' @noRd
ag_diag_line <- function(text) {
  text <- as.character(text %ag||% "")
  if (!length(text) || is.na(text[1])) return("")
  lines <- strsplit(text[1], "\n", fixed = TRUE)[[1]]
  lines <- trimws(lines[nzchar(trimws(lines))])
  line <- if (length(lines)) substr(lines[1], 1L, 200L) else ""
  if (length(hr_secrets_found(text[1]))) "[withheld: it holds a credential's value]" else line
}

#' The trace files a run folder holds: `trace.json`, then each resume by its
#' number (resume 10 after resume 9, which sorting the names would not
#' give). Named by segment: "0" is the first, "<k>" is resume k.
#' @noRd
ag_diag_trace_files <- function(dir) {
  more <- ag_list_files(dir, pattern = "^trace-resume-[0-9]+\\.json$")
  k <- suppressWarnings(as.numeric(sub("^trace-resume-([0-9]+)\\.json$", "\\1", more)))
  keep <- order(k, more)
  files <- c(file.path(dir, "trace.json"), file.path(dir, more[keep]))
  names(files) <- c("0", format(k[keep], scientific = FALSE, trim = TRUE))
  files[file.exists(files)]
}

#' A run's traces read for a diagnosis: `steps`, the steps of the first
#' segment and any resumes, in order, and `read`, FALSE when `trace.json` is
#' missing or a trace file did not parse or holds no list of steps. A step
#' that is not a list is dropped.
#' @noRd
ag_diag_trace <- function(dir) {
  files <- ag_diag_trace_files(dir)
  read <- file.exists(file.path(dir, "trace.json"))
  steps <- list()
  for (f in files) {
    tr <- tryCatch(jsonlite::read_json(f), error = function(e) NULL)
    st <- if (is.list(tr)) tr$steps else NULL
    if (!is.list(tr) || !(is.null(st) || is.list(st))) read <- FALSE
    if (is.list(st)) {
      if (!all(vapply(st, is.list, logical(1)))) read <- FALSE
      steps <- c(steps, Filter(is.list, st))
    }
  }
  list(steps = unname(steps), read = read)
}

#' The steps of a run's traces, the first segment and any resumes, in order.
#' @noRd
ag_diag_steps <- function(dir) ag_diag_trace(dir)$steps

#' Whether a tool's observation says the tests could not run.
#' @noRd
ag_diag_unrun <- function(obs) {
  grepl("^Tests: error", obs) || grepl("No test files found", obs, fixed = TRUE)
}

#' Which steps are the run's own model requests, the ones its prompt cache
#' is followed through: those labelled `"agent.step.<n>"` when the trace has
#' any, and otherwise every request but a summariser's (`"context.summary"`
#' or `"<label>.summarise"`) or the ones that ask for ledger entries
#' (`"<label>.ledger_propose"`), the rule hr_context_replay() uses.
#' @noRd
ag_diag_own_requests <- function(steps) {
  model <- vapply(steps, function(s) !identical(s$kind %ag||% "model", "local"), logical(1))
  label <- vapply(steps, function(s) {
    l <- as.character(s$label %ag||% "")
    if (length(l) && !is.na(l[1])) l[1] else ""
  }, character(1))
  agent <- model & startsWith(label, "agent.step.")
  if (any(agent)) return(agent)
  model & label != "context.summary" & !endsWith(label, ".summarise") & !endsWith(label, ".ledger_propose")
}

#' Read one run folder: its row of `runs` and its rows of `issues`.
#' @noRd
ag_diag_run <- function(dir) {
  res <- tryCatch(jsonlite::read_json(file.path(dir, "result.json")), error = function(e) list())
  # A result from before a resume that did not finish says nothing of the run.
  if (!is.list(res) || ag_result_old(dir, res)) res <- list()
  trace <- ag_diag_trace(dir)
  steps <- trace$steps
  # A field of result.json as one string: NA when it is missing, empty or
  # not a single value, so a malformed file gives one row and no error.
  one <- function(x) {
    x <- tryCatch(as.character(unlist(x)), error = function(e) character(0))
    if (length(x) == 1L) x else NA_character_
  }
  task <- one(res$task)
  num <- function(x) {
    x <- suppressWarnings(as.numeric(unlist(x %ag||% 0)))
    if (length(x)) x[1] else 0
  }
  # A figure of the whole run, NA when it is not known: a cost with no price
  # is written as null, and is not a run that cost nothing.
  # A number is not read by way of its text, whose decimal mark follows
  # options(OutDec = ).
  known <- function(x) {
    x <- unlist(x)
    if (length(x) != 1L || is.logical(x)) return(NA_real_)
    suppressWarnings(as.numeric(x))
  }
  iss <- list()
  add <- function(step, tool, kind, what, detail) {
    iss[[length(iss) + 1L]] <<- list(step = as.integer(step %ag||% NA), tool = tool %ag||% "",
                                     kind = kind, what = what %ag||% "",
                                     detail = ag_diag_line(detail))
  }
  calls <- list()
  tin <- tout <- tcache <- twrite <- 0
  model_s <- tool_s <- test_s <- gate_s <- 0
  n_gate <- n_gate_timed <- 0L
  # A test run the harness made itself, with its seconds when the trace
  # recorded them.
  gate <- function(d) {
    n_gate <<- n_gate + 1L
    secs <- suppressWarnings(as.numeric(unlist(d$seconds)))
    if (length(secs) == 1L && is.finite(secs)) {
      n_gate_timed <<- n_gate_timed + 1L
      gate_s <<- gate_s + secs
    }
  }
  n_model <- n_tools <- n_err <- n_denied <- n_put <- n_tests <- n_unrun <- 0L
  n_compact <- n_drop <- n_views <- 0L
  rewritten <- 0
  prev <- NULL
  compacted <- FALSE
  views <- list()
  own <- ag_diag_own_requests(steps)
  for (i in seq_along(steps)) {
    s <- steps[[i]]
    d <- s$detail %ag||% list()
    if (!identical(s$kind %ag||% "model", "local")) {
      n_model <- n_model + 1L
      tk <- s$tokens %ag||% list()
      cin <- num(tk$cached_input)
      w <- num(tk$cache_write)
      tin <- tin + num(tk$input)
      tout <- tout + num(tk$output)
      tcache <- tcache + cin
      twrite <- twrite + w
      model_s <- model_s + num(s$seconds)
      # The cache is followed through the agent's own requests that came
      # back with a cache record. A request on the side (a summary) has
      # another prompt and a failed one has no record: neither says the
      # cache was lost, so neither moves `prev` nor clears `compacted`.
      if (own[i] && !isFALSE(s$ok) &&
          !(is.null(tk$cached_input) && is.null(tk$cache_write))) {
        if (!is.null(prev) && prev > 4000 && cin < 0.9 * prev) {
          n_drop <- n_drop + 1L
          # Written again: what this request wrote, up to what was lost.
          rewritten <- rewritten + min(w, prev - cin)
          add(s$step, "", "cache_rewrite", if (compacted) "after_compaction" else "other",
              sprintf("%d cached tokens of %d were lost; %d were written.",
                      as.integer(prev - cin), as.integer(prev), as.integer(w)))
        }
        prev <- cin + w
        compacted <- FALSE
      }
      for (cl in s$tool_calls %ag||% list()) calls[[as.character(cl$id %ag||% "")]] <- cl
      next
    }
    ev <- as.character(d$event %ag||% "")
    if (identical(ev, "compaction")) {
      n_compact <- n_compact + 1L
      compacted <- TRUE
    } else if (identical(ev, "policy") && !identical(d$decision, "allow")) {
      n_denied <- n_denied + 1L
    } else if (identical(ev, "repair") && isTRUE(d$outcome %in% c("passed", "failed"))) {
      # One event for each run of the gate's tests, visible or hidden.
      gate(d)
    } else if (identical(ev, "guard") && identical(d$guard, "baseline")) {
      gate(d)
    } else if (identical(ev, "guard") && identical(d$guard, "protected_diff")) {
      n_put <- n_put + 1L
      add(s$step, d$tool, "put_back",
          if (is.null(d$counted)) "unknown" else if (isTRUE(d$counted)) "counted" else "not_counted",
          paste(unlist(d$paths), collapse = ", "))
    } else if (identical(ev, "tool")) {
      n_tools <- n_tools + 1L
      name <- as.character(d$name %ag||% "")
      secs <- num(d$seconds)
      tool_s <- tool_s + secs
      obs <- as.character(d$observation %ag||% "")
      status <- as.character(d$status %ag||% "ok")
      cl <- calls[[as.character(d$call_id %ag||% "")]]
      args <- tryCatch(jsonlite::parse_json(as.character(cl$arguments %ag||% "{}"),
                                            simplifyVector = FALSE), error = function(e) list())
      if (!is.list(args)) args <- list()
      if (identical(name, "run_tests")) {
        n_tests <- n_tests + 1L
        test_s <- test_s + secs
        if (ag_diag_unrun(obs)) {
          n_unrun <- n_unrun + 1L
          add(s$step, name, "tests_unrun", "", obs)
        }
      }
      if (identical(status, "denied")) {
        m <- regmatches(obs, regexec("rule ([A-Za-z_]+)\\)", obs))[[1]]
        add(s$step, name, "denied", if (length(m)) m[2] else "protected_after_call", obs)
      } else if (!identical(status, "ok")) {
        n_err <- n_err + 1L
        add(s$step, name, "tool_error", status, obs)
      }
      # Repeat views: the same lines of a file no call has changed since.
      # A shell command may change anything, so it forgets every view, unless a
      # rule kept it from running, and so does an edit whose request is not on
      # the trace: its file is not known. An edit that failed changed nothing.
      # A view whose request is not on the trace names no file, so it repeats
      # none. A path is compared with its "./" steps dropped.
      p <- ag_policy_rel_path(args$path, list())
      if (!ag_is_string(p)) p <- ""
      if (identical(name, "view") && identical(status, "ok")) {
        if (is.null(cl)) next
        key <- paste(p, args$start %ag||% "", args$end %ag||% "", sep = "|")
        if (isTRUE(views[[key]])) n_views <- n_views + 1L
        views[[key]] <- TRUE
      } else if (identical(name, "bash")) {
        if (!(identical(status, "denied") && startsWith(obs, "Denied by the policy"))) views <- list()
      } else if (name %in% c("edit", "create") && identical(status, "ok")) {
        if (is.null(cl)) views <- list()
        else if (length(views)) views <- views[!startsWith(names(views), paste0(p, "|"))]
      }
    }
  }
  m <- if (is.list(res$metrics)) res$metrics else list()
  run <- data.frame(run_dir = dir, task = task,
                    status = one(res$status), stop_reason = one(res$stop_reason),
                    steps = n_model, usd = known(res[["spent_usd"]]),
                    seconds = known(m[["seconds"]]),
                    model_s = round(model_s, 1), tool_s = round(tool_s, 1),
                    test_s = round(test_s, 1), tokens_in = tin, tokens_out = tout,
                    tokens_cached = tcache, tokens_cache_write = twrite,
                    tool_calls = n_tools, tool_errors = n_err,
                    denials = as.integer(num(res$denials %ag||% n_denied)), put_backs = n_put,
                    test_runs = n_tests, tests_unrun = n_unrun, compactions = n_compact,
                    cache_rewrites = n_drop, tokens_rewritten = rewritten,
                    repeat_views = n_views, gate_runs = n_gate,
                    gate_s = if (n_gate && !n_gate_timed) NA_real_ else round(gate_s, 1),
                    trace_read = trace$read, stringsAsFactors = FALSE)
  issues <- if (length(iss)) {
    ag_diag_issue_rows(run_dir = dir, task = task,
                       step = vapply(iss, function(i) i$step, integer(1)),
                       tool = vapply(iss, function(i) i$tool, ""),
                       kind = vapply(iss, function(i) i$kind, ""),
                       what = vapply(iss, function(i) i$what, ""),
                       detail = vapply(iss, function(i) i$detail, ""))
  } else ag_diag_issue_rows()
  list(run = run, issues = issues)
}

#' What stands out across the runs, in words, most telling first.
#' @noRd
ag_diag_findings <- function(runs, issues) {
  if (!nrow(runs)) return("No runs found.")
  out <- character(0)
  if (any(!runs$trace_read)) {
    out <- c(out, sprintf(paste0("%d run(s) had a trace that was missing or could not be read: ",
                                 "the counts and times read from it are missing or short."),
                          sum(!runs$trace_read)))
  }
  tr <- sum(runs$test_runs)
  if (sum(runs$tests_unrun)) {
    out <- c(out, sprintf(paste0("%d of %d test runs could not run the tests, in %d run(s): ",
                                 "the model saw no test result there."),
                          sum(runs$tests_unrun), tr, sum(runs$tests_unrun > 0)))
  }
  top <- function(kind, label) {
    k <- issues[issues$kind == kind, , drop = FALSE]
    if (!nrow(k)) return(character(0))
    n <- sort(table(paste(k$tool, k$what, sep = " ")), decreasing = TRUE)
    n <- utils::head(n, 3L)
    sprintf("%s: %d in %d run(s); most often %s.", label, nrow(k), length(unique(k$run_dir)),
            paste(sprintf("%s (%d)", trimws(names(n)), as.integer(n)), collapse = ", "))
  }
  out <- c(out, top("tool_error", "Tool errors"), top("denied", "Denied calls"))
  put <- issues[issues$kind == "put_back", , drop = FALSE]
  if (nrow(put)) {
    known <- put$what != "unknown"
    out <- c(out, if (any(known)) {
      sprintf("Protected files put back after %d call(s), %d of the %d recorded counted as denials.",
              nrow(put), sum(put$what == "counted"), sum(known))
    } else {
      sprintf("Protected files put back after %d call(s); these traces do not say which counted.",
              nrow(put))
    })
  }
  if (sum(runs$cache_rewrites)) {
    after <- issues$kind == "cache_rewrite" & issues$what == "after_compaction"
    # A provider may report cache reads and no cache writes: the lost cache
    # is still a finding, and the sentence then claims no write.
    out <- c(out, if (!sum(runs$tokens_rewritten)) {
      sprintf(paste0("%d request(s) lost most of the prompt cache, %d of them just after a ",
                     "compaction; these traces record no cache writes for them."),
              sum(runs$cache_rewrites), sum(after))
    } else sprintf(paste0("%s tokens were written to the prompt cache again after %d ",
                                 "lost cache(s), %d of them just after a compaction; normal ",
                                 "cache writes were %s."),
                          format(sum(runs$tokens_rewritten), big.mark = ",", decimal.mark = "."),
                          sum(runs$cache_rewrites), sum(after),
                          format(max(0, sum(runs$tokens_cache_write) - sum(runs$tokens_rewritten)),
                                 big.mark = ",", decimal.mark = ".")))
  }
  if (sum(runs$repeat_views)) {
    out <- c(out, sprintf("%d view(s) repeated the same lines of a file no call had changed.",
                          sum(runs$repeat_views)))
  }
  odd <- runs$stop_reason[!runs$status %in% c("passed", "failed")]
  if (length(odd)) {
    odd[is.na(odd)] <- "no reason recorded"
    n <- sort(table(substr(odd, 1L, 60L)), decreasing = TRUE)
    out <- c(out, sprintf("%d run(s) ended other than passed or failed: %s.", length(odd),
                          paste(sprintf("%s (%d)", names(n), as.integer(n)), collapse = ", ")))
  }
  # Where the time went, over the runs whose trace was read. The shares add
  # up: what is not the model, a tool or a timed gate run is given as the
  # rest, and the sentence says when gate runs are in it.
  timed <- runs[runs$trace_read & !is.na(runs$seconds), , drop = FALSE]
  total <- sum(timed$seconds)
  if (total > 0) {
    share <- function(x) 100 * sum(x, na.rm = TRUE) / total
    untimed <- sum(timed$gate_runs[is.na(timed$gate_s)])
    rest <- max(0, 100 - share(timed$model_s) - share(timed$tool_s) - share(timed$gate_s))
    out <- c(out, paste0(
      sprintf(paste0("Of %s second(s) in all, %.0f%% went waiting on the model, %.0f%% on ",
                     "tools (%.0f%% on test runs the model asked for)"),
              format(round(total), big.mark = ",", decimal.mark = "."), share(timed$model_s), share(timed$tool_s),
              share(timed$test_s)),
      if (sum(timed$gate_runs) > untimed) {
        sprintf(", %.0f%% on the harness's own test runs", share(timed$gate_s))
      },
      sprintf(" and %.0f%% elsewhere (", rest),
      if (untimed) {
        sprintf("%d of the harness's own test runs, which these traces do not time, ", untimed)
      },
      "setup and the harness)."))
  }
  if (!length(out)) out <- "Nothing stands out."
  out
}
