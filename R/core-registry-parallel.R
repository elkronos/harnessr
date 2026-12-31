# core-registry-parallel.R: parallelism that actually parallelises.
#
# WHY THIS FILE EXISTS
# The old code threaded a `use_parallel` flag through every function and called
# `future.apply::future_lapply()` when it was TRUE. But `future::plan()` was
# never called anywhere in the repository, so the default `sequential` strategy
# applied and `future_lapply` ran the work one item at a time in the calling
# process: identical to `lapply`, plus globals-detection overhead. The README
# advertised "Incorporates parallel processing"; the flag was decorative.
#
# There was also a latent trap: had someone added `plan(multisession)`, the
# Shiny app's `Sys.setenv(OPENAI_API_KEY = ...)` would not have propagated to
# worker processes, so `get_api_key()` would have called `stop()` inside every
# worker.
#
# `gr_lapply()` sets up a plan when asked, restores the caller's plan on exit,
# and explicitly exports the API key to workers.

#' The parts of the core's state a worker process needs to behave like its
#' parent, and what each layer above the core says its workers need.
#'
#' `price_warned` is the record of the price warnings already given in this
#' session, so a worker does not give one again, and
#' `temperature_dropped_warned` that of the dropped-temperature warnings.
#'
#' Not the embedding cache: it holds whole vectors, and shipping it to every
#' worker would cost more than the work. A layer above the core keeps its own
#' caches out of what it hands over for the same reason.
#' @noRd
.hr_worker_state <- c("models", "model_patterns", "tokenizers", "steps", "verifiers", "context_strategies",
                      "profiles", "cards", "store_kinds", "price_warned", "temperature_dropped_warned")

#' Everything a worker is handed so its registries match this process's: the
#' core's own registries, and for each provider registered with
#' hr_register_worker_state() what its snapshot returned, with the function
#' that puts it back. A layer that uses only the core's exports gives its
#' provider to hr_register_kind(), as `workers`.
#' @noRd
worker_state <- function() {
  core <- mget(.hr_worker_state, envir = hr_state, ifnotfound = list(NULL))
  own <- Filter(function(p) is.function(p$snapshot) && is.function(p$restore),
                lapply(hr_state$kinds, function(k) if (is.list(k[["workers"]])) k[["workers"]]))
  layers <- lapply(c(hr_state$worker_providers, own), function(p) {
    list(values = p$snapshot(), restore = p$restore)
  })
  list(core = core, layers = layers)
}

#' Apply a function over a list, optionally in parallel.
#'
#' Falls back to sequential, with a warning, when the future packages are
#' unavailable.
#'
#' `fn(item, trace)` must make at most one model request per item, which every
#' caller does: each item is held to an equal share of what the run has left,
#' and an item whose second request its share refuses comes back incomplete
#' (see batch_collect()). `client` is the client those requests go to; when
#' it is not given it is looked for in the frames `fn` was written in, where
#' every caller's `client` is. `item_usd` is the most one item can cost, its
#' prompt with the reply at its cap. With it, a batch that could pass the
#' spending limit runs in this process instead. Either way each worker's items
#' are checked by a governor holding that worker's share of what the run has
#' left (see batch_share()), so a batch cannot pass a limit, and an item its
#' share refused before it sent anything is run again here, against the run.
#' `uses` is a list of the user's functions that `fn` calls, whose helpers in
#' the workspace then go to the workers too.
#'
#' An item that raises an error in a worker stops that worker's share of the
#' batch, and the error is raised once every item's trace is in the run's, so
#' the calls already made stay counted. A batch that ends before it returns,
#' because it was interrupted or a worker process died, hands back no trace.
#' Its requests are then counted from the notes its items kept (see
#' worker_item() and batch_recover()), without their messages and replies. A
#' worker that died is an error like any other; an interrupt goes on as an
#' interrupt, so that no caller takes it for the failure of one document or
#' one run and starts the next.
#' @noRd

gr_lapply <- function(x, fn, parallel = NULL, workers = NULL, key = NULL, label = "task",
                      trace = NULL, client = NULL, item_usd = NULL, uses = NULL) {
  trace_writable(trace)
  # In this process, one item after another, with a progress line when someone
  # is watching (see core-progress.R).
  sequential <- function() {
    p <- progress_start(length(x), label, trace)
    done <- 0L
    with_progress(p, lapply(x, function(item) {
      out <- fn(item, trace)
      done <<- done + 1L
      progress_tick(p, done)
      out
    }))
  }
  parallel <- isTRUE(parallel %||% hr_options("parallel"))
  if (!parallel || length(x) <= 1L) return(sequential())
  # Room for one more call is not room for the batch. That used to be the only
  # check, so a batch went out whole whenever the run had any headroom at all:
  # a parallel proposition segmentation under max_calls = 20 and a $0.02 limit
  # made 40 calls and spent $0.41, and a hierarchical read's later levels went
  # 13% past max_calls. Workers cannot see what the run spends, so the whole
  # batch has to fit before it is sent; when it does not, it runs here, where
  # every request is checked against the run and the run stops where the
  # sequential one would.
  if (inherits(trace, "gr_trace")) {
    short <- batch_shortfall(trace, length(x), item_usd)
    if (!is.null(short)) {
      gr_msg(sprintf(paste0("Running %d %s(s) one at a time: sent to workers together they could ",
                            "pass the run's %s, and a batch cannot be stopped part way."),
                     length(x), label, short))
      return(sequential())
    }
  }
  client <- client %||% closure_client(fn)
  # What each item may spend and how many calls it may make, out of what the
  # run has left. The workers' governors hold these, so the batch as a whole
  # stays within the run's limits whatever the items turn out to cost.
  share <- batch_share(trace, length(x))
  # An item its share refused before it sent anything is run again here,
  # where the run's own trace decides.
  rerun <- function(i) fn(x[[i]], trace)
  # A replay hands out the responses recorded for a prompt in the order they
  # were recorded, and counts its hits and misses as it goes. Each worker got a
  # copy of the cursor and threw its moves away, so a prompt recorded twice
  # replayed its first response twice, and $stats() reported an exact replay
  # with no misses. A replay makes no requests, so running it here costs
  # nothing but the illusion of speed.
  #
  # Here, but as the workers ran it: each item with a trace of its own, held to
  # its share of the run's limits and folded in afterwards, with the items a
  # share refused run again against the run. Checked against the run's trace
  # alone, a replay of a recorded batch stopped at a different item from the
  # recording, and said nothing of it.
  if (inherits(client, "gr_replay_client")) {
    if (as.integer(clamp(workers %||% hr_options("workers"), 1, 32)) <= 1L) return(sequential())
    gr_msg(sprintf("Running %d %s(s) one at a time: a replay hands out its recording in order.",
                   length(x), label))
    parent_meta <- batch_meta(trace)
    ctx <- new_hr_ctx(parent_meta = parent_meta, governor = share, draw = trace_draw(trace))
    wrapped <- worker_item(fn, ctx, NULL)
    return(batch_collect(lapply(x, wrapped), trace, NULL, rerun))
  }

  if (!requireNamespace("future", quietly = TRUE) ||
      !requireNamespace("future.apply", quietly = TRUE)) {
    gr_warn(paste0("parallel = TRUE needs the 'future' and 'future.apply' packages; ",
                   "running sequentially instead."), class = "gr_parallel_unavailable")
    # Each item is handed the trace, as in every other branch. Leaving it out
    # once made this fallback fail with "argument \"trace\" is missing" after
    # ingestion, segmentation and any calls already paid for.
    return(sequential())
  }

  workers <- as.integer(clamp(workers %||% hr_options("workers"), 1, 32))
  # One worker is this process by another route: future evaluates the futures
  # of a one-worker multisession plan here, so each item updated the client's
  # own log and cache counters in place, and the merge below then added what
  # the item reported a second time. $calls() and hr_cache_stats() counted
  # every call twice. One worker gains nothing, so the batch runs here.
  if (workers <= 1L) return(sequential())
  # Workers are separate processes: the API key lives in this process's
  # environment and must be carried across explicitly. A worker sets it for
  # each item, because a backend handler or hr_ellmer_client() reads it from
  # the environment itself. A mock client never sends it, so it gets none.
  key <- if (inherits(client, "gr_mock_client")) "" else
    as_chr1(key %||% tryCatch(hr_api_key(), error = function(e) ""), "")
  # The option goes as an option too: a Messages client reads it, and never
  # the variable above.
  key_option <- if (inherits(client, "gr_mock_client")) "" else
    as_chr1(getOption("harnessr.api_key"), "")
  # Without the option a Messages client reads this variable. A worker of a
  # plan that was already running has only what was set when it started.
  key_anthropic <- if (inherits(client, "gr_mock_client")) "" else Sys.getenv("ANTHROPIC_API_KEY")
  opts <- hr_options()
  # The registries travel too. `future.packages` names this package, so the
  # worker loads it and re-runs .onLoad(), which registers the BUILT-INS and
  # nothing else. So a model registered with hr_register_model() was unknown
  # there, and the worker read with the fallback context window instead of the
  # one the caller set (4000 output tokens against a real ceiling of 512).
  # Options crossed and the registry they refer to did not, which is worse
  # than neither crossing:
  # hr_options(tokenizer = "mytok") arrived naming a function that was not
  # there, and the parallel run aborted where the sequential one succeeded.
  regs <- worker_state()
  # The user's own functions travel inside those, and inside the client: a mock
  # or backend handler, a tokenizer. One written at the top level of a script
  # is serialised by reference to the global environment, which is empty in a
  # fresh worker, so a handler that called a helper from the same script failed
  # on every chunk ("could not find function") and the read came back
  # NOT_IN_DOCUMENT, and a tokenizer that did aborted the run. What they refer
  # to in the global environment is found here and sent with the batch, which
  # future assigns into the worker's global environment. Only for the functions
  # a worker runs (see worker_functions()): a registered embedder over a 320 MB
  # matrix, which no batch calls, went to every worker too, and past a
  # future.globals.maxSize of 500 MiB aborted a run that used to work.
  user <- tryCatch(user_globals(c(worker_functions(client, opts, uses), uses)), error = function(e) e)
  if (inherits(user, "error")) {
    gr_warn(sprintf(paste0("parallel = TRUE could not work out what your own functions (a client ",
                           "handler, a tokenizer) need from your workspace (%s); running ",
                           "sequentially instead."), conditionMessage(user)),
            class = "gr_parallel_unavailable")
    return(sequential())
  }

  old_plan <- future::plan()
  # Ctrl+C is often pressed more than once. One that comes during the clean-up
  # waits for it, or the caller would be left with this plan, or without the
  # count of the batch's requests. It stops the run then, unless it is stopping.
  stopping <- FALSE
  stop_run <- function() {
    stopping <<- TRUE
    signalCondition(structure(class = c("interrupt", "condition"),
                              list(message = "", call = NULL)))
    invokeRestart("abort")
  }
  on.exit(if (hold_interrupts(future::plan(old_plan)) && !stopping) stop_run(), add = TRUE)
  future::plan(future::multisession, workers = workers)
  # Some versions of future replace a dead worker but stop only the
  # original pool on reset. Older backends may expose no worker list.
  sockets <- function(plan) {
    backend <- attr(plan, "backend", exact = TRUE)
    if (!inherits(backend, "MultisessionFutureBackend")) return(NULL)
    pool <- backend[["workers"]]
    if (inherits(pool, "SOCKcluster")) pool
  }
  initial <- sockets(future::plan())
  gr_msg(sprintf("Running %d %s(s) across %d workers.", length(x), label, workers))

  # A worker is a separate PROCESS, so the trace it is handed is a copy and
  # every call it records is thrown away with it. That is not a cosmetic loss:
  # the trace is where the token totals, hr_trace_cost() and the run's own
  # account of what it did all come from, so `parallel = TRUE` used to buy speed
  # by silently under-reporting the run in proportion to how parallel it was.
  #
  # Each worker therefore gets its OWN trace, returns it alongside the result,
  # and the parent absorbs them. Absorbing in the order `future_lapply()`
  # returns (the order of `x`, not of completion) means the
  # assembled trace reads the same whether or not the work was parallel.
  parent_meta <- batch_meta(trace)
  # The same holds for what the client keeps: a mock's or backend's log of the
  # calls it answered, and an attached cache's hit, miss and write counts. A
  # worker's copy recorded them and was thrown away, so $calls() came back
  # empty after a parallel run and hr_cache_stats() counted one call in seven.
  # Each item reports what it added, and the parent adds it back in the order
  # of `x`, as it does the traces. Written out here and in worker_item()'s
  # closure rather than as package helpers, because a worker resolves package
  # functions in the harnessr it loads, which is not always the one that sent
  # the batch.
  client_state <- function(cl) {
    if (!is.list(cl)) return(NULL)
    log <- cl[[".log", exact = TRUE]]
    cache <- cl[[".cache", exact = TRUE]]
    list(log = if (is.environment(log)) log,
         stats = if (inherits(cache, "gr_cache") && is.environment(cache$.stats)) cache$.stats)
  }
  state <- client_state(client)
  # Where the items note what they send, for a batch that never returns.
  notes <- NULL
  returned <- FALSE
  # TRUE when an interrupt came meanwhile.
  recover <- function() hold_interrupts(if (!returned) {
    returned <<- TRUE
    # The workers are stopped first, so that no note changes while it is read.
    last <- sockets(future::plan())
    future::plan(old_plan)
    # Stop only open replacements from this batch. A caller can have
    # its own pool, or future may have reused one when restoring the plan.
    if (length(initial) && length(last)) {
      keep <- c(unclass(initial), unclass(sockets(future::plan())))
      for (i in seq_along(last)) {
        con <- last[[i]]$con
        if (!any(vapply(keep, function(node) identical(node$con, con), logical(1))) &&
            tryCatch(isOpen(con), error = function(e) FALSE)) {
          try(parallel::stopCluster(last[i]), silent = TRUE)
        }
      }
    }
    batch_recover(notes, trace)
  })
  # On exit too: an interrupt that future did not turn into an error leaves
  # by a jump.
  on.exit({
    held <- recover()
    held <- hold_interrupts(batch_notes_drop(notes)) || held
    if (held && !stopping) stop_run()
  }, add = TRUE)
  # Again by itself: an interrupt between the steps above leaves that expression
  # by a jump, and the folder would stay.
  on.exit(hold_interrupts(batch_notes_drop(notes)), add = TRUE)
  if (inherits(trace, "gr_trace")) {
    # check = TRUE: a system that clears old files can remove the session's
    # folder from under a long run.
    notes <- tempfile("hr-batch-", tmpdir = tempdir(check = TRUE))
    if (!dir.create(notes, showWarnings = FALSE, mode = "0700")) {
      notes <- NULL
      gr_warn(paste0("No folder could be made under tempdir(), so the requests of this parallel ",
                     "batch will not be counted if it is interrupted or loses a worker."),
              class = "gr_parallel_uncounted")
    }
  }
  ctx <- new_hr_ctx(key = key, opts = opts, regs = regs, parent_meta = parent_meta,
                    governor = share, draw = trace_draw(trace), globals = user$globals,
                    packages = unique(c(utils::packageName(), user$packages)), notes = notes,
                    key_option = key_option, key_anthropic = key_anthropic)
  wrapped <- worker_item(fn, ctx, state)
  # A limit on what a future may carry (future.globals.maxSize) is checked as
  # each future is made and launched: a FutureError from the plan, or a plain
  # error from measuring the globals, as future versions differ. Every future
  # carries the same globals, and besides them only its share of `x` (indices,
  # or a few findings), so the first is refused before any item has run, and
  # the batch can run here instead of the whole run aborting. future.apply
  # warns that it is cancelling first; that warning is held back, and passed
  # on only when the error is.
  too_big <- function(e) {
    grepl("size of the globals|exceeds the maximum allowed size", conditionMessage(e))
  }
  cancelled <- NULL
  # The caller's random number stream is put back afterwards: future.seed =
  # TRUE draws the workers' seeds from it and moves it on, so a script that
  # drew random numbers after a read drew different ones with parallel = TRUE.
  out <- keep_caller_rng(tryCatch(withCallingHandlers(
    future.apply::future_lapply(x, wrapped, future.seed = TRUE,
                                future.globals = ctx$globals, future.packages = ctx$packages),
    warning = function(w) {
      if (grepl("Canceling all iterations", conditionMessage(w), fixed = TRUE)) {
        cancelled <<- w
        invokeRestart("muffleWarning")
      }
      # A price warning is given once per model per session, and each worker
      # keeps its own record of that, so every worker of every batch gave it
      # again, and an unpriced one named the worker's share of the spending
      # limit as the limit. Given here instead, at most once, with the run's
      # own limit.
      # So is the warning about a temperature that was not sent.
      if (inherits(w, "hr_temperature_dropped")) {
        if (temperature_dropped_first(as_chr1(w$model, ""))) warning(w)
        invokeRestart("muffleWarning")
      }
      if (inherits(w, "hr_reply_incomplete")) {
        if (unfinished_reply_first(as_chr1(w$model, ""), as_chr1(w$finish_reason, ""))) warning(w)
        invokeRestart("muffleWarning")
      }
      # And the one about the price of cache writes.
      if (inherits(w, "hr_cache_write_price")) {
        if (price_warning_first(paste0("cache_", w$ttl), as_chr1(w$model, ""))) warning(w)
        invokeRestart("muffleWarning")
      }
      if (inherits(w, "hr_unpriced_model") || inherits(w, "hr_stale_price")) {
        model <- as_chr1(w$model, NA_character_)
        limit <- finite_limit(trace_governor(trace)$max_cost_usd)
        if (inherits(w, "hr_unpriced_model") && !is.na(model) && !is.null(limit)) {
          warn_unpriced_model(model, limit)
        } else if (is.na(model) ||
                   price_warning_first(if (inherits(w, "hr_stale_price")) "stale" else "unpriced",
                                       model)) {
          warning(w)
        }
        invokeRestart("muffleWarning")
      }
    }),
    error = function(e) {
      if (!too_big(e)) {
        if (recover() || batch_interrupted(e)) stop_run()
        if (!is.null(cancelled)) warning(cancelled)
        stop(e)
      }
      e
    }))
  if (inherits(out, "error")) {
    # future's message names the total and the limit first, then every global.
    sizes <- regmatches(conditionMessage(out),
                        gregexpr("[0-9.]+ (bytes|[KMGTP]iB)", conditionMessage(out)))[[1]]
    over <- if (length(sizes) >= 2L) sprintf(" (%s, against %s)", sizes[1], sizes[2]) else ""
    gr_warn(sprintf(paste0("parallel = TRUE could not send the batch to workers: what it carries%s ",
                           "is more than options(future.globals.maxSize =) allows. Raise the limit ",
                           "to run it in parallel; running sequentially instead."), over),
            class = "gr_parallel_unavailable")
    return(sequential())
  }
  returned <- TRUE
  batch_collect(out, trace, state, rerun)
}

#' Evaluate `expr` to its end whatever interrupts come, and say whether one did.
#'
#' suspendInterrupts() alone is not enough: writing to or reading from a
#' connection, as stopping a worker does, lets an interrupt through. Such a one
#' is told to resume.
#' @noRd
hold_interrupts <- function(expr) {
  held <- FALSE
  withCallingHandlers({
    suspendInterrupts(expr)
    # One that is still waiting is taken here, not by the caller's clean-up.
    Sys.sleep(0.001)
  }, interrupt = function(c) {
    held <<- TRUE
    tryInvokeRestart("resume")
  })
  held
}

#' Whether the error a batch ended with is an interrupt of this process.
#'
#' future.apply turns one into an error of class FutureInterruptError. future
#' gives a worker process that died the same class, but that error names the
#' future it was running, and must stay an error.
#' @noRd
batch_interrupted <- function(e) {
  inherits(e, "FutureInterruptError") && is.null(attr(e, "future", exact = TRUE))
}

#' Delete the folder of a batch's notes. A worker told to stop can still write its
#' last note, and a folder that gains a file while it is deleted stays, so it is
#' tried again for up to two seconds.
#' @noRd
batch_notes_drop <- function(notes) {
  if (is.null(notes)) return(invisible(NULL))
  for (i in 1:100) {
    unlink(notes, recursive = TRUE, expand = FALSE)
    if (!dir.exists(notes)) break
    Sys.sleep(0.02)
  }
  invisible(NULL)
}

#' Count the requests of a batch that ended before it returned, from the notes
#' its items kept in the folder `notes` (see worker_item()).
#'
#' Each becomes a step at what it cost, or for one still on its way at the most
#' it can have cost, as record_interrupted() counts it. The notes hold no
#' messages and no replies, so the steps have none and are marked as failed:
#' what the requests brought back is lost.
#' @noRd
batch_recover <- function(notes, trace) {
  if (is.null(notes)) return(invisible(NULL))
  sent <- unlist(lapply(list_files(notes, pattern = "[.]rds$", full.names = TRUE), function(f) {
    tryCatch(readRDS(f), error = function(e) NULL)
  }), recursive = FALSE)
  if (!length(sent)) return(invisible(NULL))
  at <- vapply(sent, function(s) as_chr1(s$started_utc, ""), character(1))
  # Half a millisecond on: a stamp is cut to the millisecond, not rounded.
  time <- function(stamp) {
    t <- parse_utc_stamp(stamp)
    if (!is.na(t)) as.POSIXct(t + 5e-4, origin = "1970-01-01", tz = "UTC")
  }
  sub <- hr_trace(meta = trace$meta)
  for (s in sent[order(at, method = "radix")]) {
    res <- gr_result(FALSE, model = s$model, usage = s$tokens, attempts = s$attempts, error = paste0(
      "The parallel batch ended before this request's reply was handed back. ",
      if (isTRUE(s$open)) "It may have been billed, so it is counted at its prompt and its full output cap."
      else "Its tokens and cost are counted; its messages and reply were not kept."))
    res$cached <- isTRUE(s$cached)
    trace_record(sub, s$label, list(), res, seconds = s$seconds,
                 embedding = identical(s$kind, "embedding"),
                 started = time(s$started_utc), ended = time(s$ended_utc))
  }
  trace_absorb(trace, sub)
}

#' Fold what each item of a batch returned (see worker_item()) into the run,
#' in the order of the batch, and hand back the values.
#'
#' `state` is the client's log and cache counters, to which only what a worker
#' process did is added: an item run in this process has updated them already.
#'
#' An item whose share of the run's limits refused its request before it made
#' any is not folded in: its trace holds nothing but the refusal, which the
#' run's own limits may not have made. `rerun(i)` runs it again in this
#' process, against the run's trace, once the rest of the batch is in.
#'
#' An item that made a request and then had a later one refused by its share
#' cannot be run again without paying for the first twice. Its calls are
#' folded in, but its share's refusals are not: they say nothing of the run's
#' own limits, and copied in they marked a run with headroom left as stopped.
#' A warning says the item's result is short of what the run would have
#' given it. Only an `on_overflow` retry makes a second request for an item
#' (see gr_lapply()).
#'
#' When an item failed, nothing is run again: the batch ends with that
#' failure, so what the reruns paid for would be thrown away.
#' @noRd
batch_collect <- function(out, trace, state, rerun = NULL) {
  me <- Sys.getpid()
  again <- integer(0)
  cut <- 0L
  # Before any item is in, so that the steps folded in are the new stage's.
  effort_batch_stage(trace, Filter(function(tr) !share_refused(tr), lapply(out, `[[`, "trace")))
  # The notes are not read once the batch is back, so an interrupt waits until
  # every item is in.
  suspendInterrupts(for (i in seq_along(out)) {
    r <- out[[i]]
    if (is.function(rerun) && share_refused(r$trace)) {
      again <- c(again, i)
      next
    }
    if (drop_share_refusals(r$trace)) cut <- cut + 1L
    trace_absorb(trace, r$trace)
    # (A one-worker batch no longer goes to workers, but future decides where a
    # future runs, not gr_lapply().)
    if (identical(r$pid, me)) next
    # A worker has no watch of its own, so its steps are reported here.
    watch_steps(r$trace, r$trace$steps)
    if (!is.null(state$log)) {
      state$log$calls <- c(state$log$calls, r$calls)
      state$log$embeds <- c(state$log$embeds, r$embeds)
    }
    if (!is.null(state$stats)) {
      state$stats$hits <- state$stats$hits + as.integer(r$cache[1])
      state$stats$misses <- state$stats$misses + as.integer(r$cache[2])
      state$stats$writes <- state$stats$writes + as.integer(r$cache[3])
    }
  })
  failed <- Filter(function(r) !is.null(r$error), out)
  if (!length(failed)) for (i in again) out[[i]]$value <- rerun(i)
  if (cut > 0L) {
    gr_warn(sprintf(paste0("%d item(s) of a parallel batch made more than one request and had a ",
                           "later one refused by their share of the run's limits; their results ",
                           "are incomplete. Run the batch with parallel = FALSE."), cut),
            class = "gr_parallel_share")
  }
  # Every request an item makes is held to its share, so a batch cannot pass
  # a limit through the call path. An item that spends some other way can,
  # and a run that passed a limit says so.
  if (inherits(trace, "gr_trace") && !isTRUE(trace$budget_stop)) {
    gov <- trace_governor(trace)
    cap <- finite_limit(gov$max_calls)
    limit <- finite_limit(gov$max_cost_usd)
    if (!is.null(cap) && trace$calls > cap) {
      trace_writable(trace)
      trace$budget_stop <- TRUE
      trace$stop_reason <- "calls"
    } else if (!is.null(limit) && budget_spent(trace) > limit) {
      trace_writable(trace)
      trace$budget_stop <- TRUE
      trace$stop_reason <- "cost"
    }
  }
  # An item that failed is raised only now, after every item's trace and calls
  # are in. Raised inside the batch, it took every worker's trace with it, and
  # the calls already made and paid for were gone from the run's account.
  if (length(failed)) stop(failed[[1]]$error)
  lapply(out, `[[`, "value")
}

#' Evaluate `expr`, then put the caller's random number stream back as it was.
#'
#' Nothing in this package may move the caller's stream (see
#' with_private_rng()). The workers' seeds still come from it, so a run is as
#' reproducible as before; it is only no longer moved on by one.
#' @noRd
keep_caller_rng <- function(expr) {
  had <- exists(".Random.seed", envir = globalenv(), inherits = FALSE)
  old <- if (had) get(".Random.seed", envir = globalenv(), inherits = FALSE) else NULL
  on.exit({
    if (had) assign(".Random.seed", old, envir = globalenv())
    else if (exists(".Random.seed", envir = globalenv(), inherits = FALSE)) {
      rm(".Random.seed", envir = globalenv())
    }
  }, add = TRUE)
  expr
}

#' The draw index and draw scope a batch's items record their requests at:
#' the run's (see trace_draw_index() and trace_draw_scope()). Each item has a
#' trace of its own, which without them sent every request at draw index 0
#' whatever run of a benchmark the batch belonged to. NULL entries for a run
#' with neither, so the items' requests are what they were.
#' @noRd
trace_draw <- function(trace) {
  d <- trace_draw_index(trace)
  list(index = if (d > 0L) d, scope = trace_draw_scope(trace))
}

#' The function a worker runs for each item of a batch.
#'
#' Made by this function rather than inside gr_lapply(), because a closure
#' goes to a worker with every variable of the frame it was made in. Made
#' there, it carried the whole input list and the workspace globals gathered
#' for the batch, which future_lapply() sends as globals as well, so each of
#' them reached every worker twice. This frame holds only what an item needs:
#' the run snapshot from new_hr_ctx() without its globals, and `state`, the
#' client's log and cache counters (or NULL).
#'
#' The API key in the snapshot is set for each item and put back as it was
#' when the item ends, so it does not stay in the worker's environment after
#' the item. A worker started from a session with OPENAI_API_KEY set has that
#' key from the start, and the restore puts it back. A snapshot with no key
#' leaves the environment alone. ANTHROPIC_API_KEY and the option
#' harnessr.api_key are handled the same way.
#'
#' The snapshot's `notes` is a folder of the process that sent the batch, or
#' NULL. In it each item keeps one small file of the requests it has made: their
#' labels, models, token counts and times, never their messages, replies or the key. It is
#' written before each request is sent, with that request at the most it can
#' cost (model_call() calls the item trace's `in_flight`), and again when the
#' item ends. A trace a step keeps of its own is in it too, from trace_follow()
#' until it is folded into the item's. Only a batch that never returns is counted
#' from these files. A
#' worker that cannot see the folder or write to it keeps none.
#' @noRd
worker_item <- function(fn, ctx, state) {
  force(fn); force(state)
  ctx <- hr_ctx_for_worker(ctx)
  # Set once an item fails. A worker runs its share of the batch in order, in
  # its own copy of this frame, and the items after a failure are not run, as
  # a sequential run would not run them.
  failed <- FALSE
  function(item) {
    if (nzchar(ctx$key)) {
      prior <- Sys.getenv("OPENAI_API_KEY", unset = NA)
      on.exit(if (is.na(prior)) Sys.unsetenv("OPENAI_API_KEY") else
        Sys.setenv(OPENAI_API_KEY = prior), add = TRUE)
      Sys.setenv(OPENAI_API_KEY = ctx$key)
    }
    if (nzchar(ctx$key_anthropic)) {
      prior_anthropic <- Sys.getenv("ANTHROPIC_API_KEY", unset = NA)
      on.exit(if (is.na(prior_anthropic)) Sys.unsetenv("ANTHROPIC_API_KEY") else
        Sys.setenv(ANTHROPIC_API_KEY = prior_anthropic), add = TRUE)
      Sys.setenv(ANTHROPIC_API_KEY = ctx$key_anthropic)
    }
    if (nzchar(ctx$key_option)) {
      was <- options(harnessr.api_key = ctx$key_option)
      on.exit(options(was), add = TRUE)
    }
    # Empty for a batch run in this process, whose options are already these.
    if (length(ctx$opts)) hr_state$options <- ctx$opts
    for (nm in names(ctx$regs$core)) {
      if (!is.null(ctx$regs$core[[nm]])) assign(nm, ctx$regs$core[[nm]], envir = hr_state)
    }
    for (layer in ctx$regs$layers) layer$restore(layer$values)
    # Held to the item's share of the run's limits (batch_share()). The time
    # limit is the run's, not a share: the item's trace starts now, which for
    # an item that waited behind others on its worker is later than when the
    # share was made, so it is given what is left until the run's time is up,
    # and never more than the share held. With none left it gets the smallest
    # limit there is, which refuses its first request. Written out here, not
    # as a package helper, for the reason given in gr_lapply().
    gov <- ctx$governor
    due <- attr(gov, "wall_clock_due", exact = TRUE)
    if (inherits(due, "POSIXct") && !is.null(gov$max_wall_clock_s)) {
      left <- as.numeric(difftime(due, Sys.time(), units = "secs"))
      if (is.na(left)) left <- 0
      gov$max_wall_clock_s <- max(min(gov$max_wall_clock_s, left), .Machine$double.eps)
    }
    sub <- hr_trace(meta = ctx$parent_meta, governor = gov)
    # The run's draw, so each item's request is the draw the run's would be.
    if (!is.null(ctx$draw$index)) sub$draw_index <- ctx$draw$index
    if (!is.null(ctx$draw$scope)) sub$draw_scope <- ctx$draw$scope
    n_calls <- length(state$log$calls)
    n_embeds <- length(state$log$embeds)
    counts <- function() c(state$stats$hits %||% 0L, state$stats$misses %||% 0L,
                           state$stats$writes %||% 0L)
    before <- counts()
    keep <- NULL
    if (!is.null(ctx$notes) && dir.exists(ctx$notes)) {
      open_traces <- new.env(parent = emptyenv())
      file <- temp_path("item-", dir = ctx$notes, fileext = ".rds")
      keep <- function(open = NULL) tryCatch(suppressWarnings({
        steps <- c(list(sub$steps), lapply(open_traces$traces, function(t) t$steps))
        steps <- unlist(lapply(steps, unname), recursive = FALSE)
        sent <- lapply(Filter(function(s) !identical(s$kind, "local"), steps),
                       function(s) s[intersect(c("label", "kind", "model", "cached", "tokens",
                                                 "attempts", "started_utc", "ended_utc", "seconds"),
                                               names(s))])
        if (!is.null(open)) sent <- c(sent, list(open))
        # Under another name first, so a file cut short is never read.
        if (length(sent)) {
          part <- paste0(file, ".part")
          saveRDS(sent, part, compress = FALSE)
          file.rename(part, file)
        } else unlink(file, expand = FALSE)
      }), error = function(e) NULL)
      sub$in_flight <- keep
      sub$open_traces <- open_traces
    }
    # Caught and handed back with the item's trace, for gr_lapply() to raise
    # once every trace is in, rather than raised here, which discarded them.
    err <- NULL
    value <- if (failed) NULL else tryCatch(fn(item, sub), error = function(e) {
      err <<- e
      NULL
    })
    if (!is.null(err)) failed <<- TRUE
    if (is.function(keep)) {
      # One a step never handed over is no part of the run.
      for (t in c(list(sub), open_traces$traces)) rm(list = c("in_flight", "open_traces"), envir = t)
      open_traces$traces <- NULL
      keep()
    }
    # The process it ran in: gr_lapply() adds back only what a worker did.
    list(value = value, error = err, trace = sub, pid = Sys.getpid(),
         calls = state$log$calls[seq_along(state$log$calls) > n_calls],
         embeds = state$log$embeds[seq_along(state$log$embeds) > n_embeds],
         cache = counts() - before)
  }
}

#' The user's own functions a batch runs in its workers.
#'
#' Every item of every batch makes its request through hr_call(), which
#' calls the client's handler (a mock's or a backend's) and counts tokens with
#' the tokenizer in use. Nothing else of the user's runs there: readers,
#' segmenters, embedders, cleaners and extractors, and the client's embedding
#' handler, run in the process that builds the batch. What those refer to in
#' the workspace stays there, as it always did. An `on_overflow` function set
#' in hr_options() runs there too, when a provider refuses an item's prompt
#' as too long.
#'
#' A batch with functions of the user's own (`uses`), such as the steps of a
#' flow, may ask for any registered module by name, so then what the modules
#' refer to goes too.
#' @noRd
worker_functions <- function(client, opts, uses = NULL) {
  tok <- opts$tokenizer
  ov <- opts[["on_overflow", exact = TRUE]]
  list(handler = if (is.list(client)) client[["handler", exact = TRUE]],
       tokenizer = if (is_nonblank(tok)) (hr_state$tokenizers %||% list())[[tok]],
       on_overflow = if (is.function(ov)) ov,
       modules = if (length(uses)) lapply(hr_state$kind_access, function(a) if (is.function(a$get)) a$get()))
}

#' Which limit a batch of `n` items could pass, or NULL when it fits.
#'
#' Measured without recording a stop: the batch then runs in this process,
#' where each request is checked against the run, and only a refusal stops a
#' run. Each item makes one request, so `n` more calls is what a batch needs.
#' An `on_overflow` retry is a second one. The item's share, an equal split
#' of the run's headroom (batch_share()), refuses it once the first request
#' has spent it, even when the run has calls left, and batch_collect() then
#' warns. `item_usd`, when known, prices each at its worst. A run with
#' nothing left to spend sends no batch either: every worker's share would be
#' nothing. Nor does a run whose time is up: its items run in this process,
#' where the run's own trace refuses the first.
#' @noRd
batch_shortfall <- function(trace, n, item_usd = NULL) {
  left <- governor_time_left(trace)
  if (!is.null(left) && (is.na(left) || left <= 0)) return("time limit")
  room <- governor_headroom(trace)
  if (n > room$calls) return("call cap")
  if (room$tokens <= 0) return("token ceiling")
  if (!is.finite(room$usd)) return(NULL)
  if (room$usd <= 0) return("spending limit")
  if (is.null(item_usd)) return(NULL)
  # A model with no price is refused or allowed by the governor request by
  # request; here it counts as nothing.
  per <- as_num1(item_usd, 0)
  if (n * max(per, 0) > room$usd) return("spending limit")
  NULL
}

#' The governor each item of a batch of `n` is held to: an equal share of the
#' calls and dollars the run has left outside its reserve (a batch's requests
#' are never closing ones), with the run's other limits and no reserve. NULL when
#' there is no run trace, so the items read the options as the run does.
#'
#' The time limit is not shared out: the items run side by side, so each is
#' held to the seconds the run has left, as a stage is (fork_governor()). With
#' none left the share holds the smallest limit there is, which refuses an
#' item's first request; leaving the limit out would switch it off. An item's
#' own trace starts when the item does, which may be well after the share is
#' made, so the moment the run's time is up goes with the share as the
#' attribute `wall_clock_due`, and worker_item() measures what is left from
#' it. The run's own limit goes with it as `run_wall_clock_s`, for the refusal
#' message to quote. Neither is a field, so the share's fields are a
#' governor's.
#'
#' `max_steps` is passed on whole, as fork_governor() passes it.
#' @noRd
batch_share <- function(trace, n) {
  if (!inherits(trace, "gr_trace")) return(NULL)
  gov <- trace_governor(trace)
  room <- governor_headroom(trace)
  n <- max(as.integer(n), 1L)
  left <- governor_time_left(trace)
  # A start that cannot be read leaves nothing to measure: no time left.
  if (!is.null(left) && is.na(left)) left <- 0
  share <- hr_governor(max_calls = if (is.finite(room$calls)) floor(room$calls / n) else Inf,
                       max_cost_usd = if (is.finite(room$usd)) room$usd / n else Inf,
                       max_tokens_total = if (is.finite(room$tokens)) floor(room$tokens / n) else Inf,
                       max_output_tokens = gov$max_output_tokens,
                       allowed_models = gov$allowed_models,
                       allow_unpriced = gov$allow_unpriced, reserve_calls = 0, reserve_usd = 0,
                       max_steps = gov$max_steps,
                       max_wall_clock_s = if (is.null(left)) NULL else
                         max(left, .Machine$double.eps))
  attr(share, "set_by") <- attr(gov, "set_by", exact = TRUE)
  if (!is.null(left)) {
    attr(share, "wall_clock_due") <- Sys.time() + left
    attr(share, "run_wall_clock_s") <- finite_limit(attr(gov, "run_wall_clock_s", exact = TRUE)) %||%
      finite_limit(gov$max_wall_clock_s)
  }
  share
}

# The limits batch_share() narrows. A refusal for any other is the run's own.
.gr_share_limits <- c("calls", "cost", "tokens")

#' Whether an item's trace shows only that its share refused it: no call made,
#' and a refusal for one of the limits a share narrows.
#' @noRd
share_refused <- function(sub) {
  inherits(sub, "gr_trace") && as_int1(sub$calls, 0L) == 0L && length(sub$refusals) > 0L &&
    all(vapply(sub$refusals, function(r) as_chr1(r$limit, "") %in% .gr_share_limits,
               logical(1)))
}

#' Take the share's refusals off the trace of an item that made calls before
#' its share refused it, and the stop they set. TRUE when there were any.
#' @noRd
drop_share_refusals <- function(sub) {
  if (!inherits(sub, "gr_trace") || !length(sub$refusals)) return(FALSE)
  mine <- vapply(sub$refusals, function(r) as_chr1(r$limit, "") %in% .gr_share_limits,
                 logical(1))
  if (!any(mine)) return(FALSE)
  sub$refusals <- sub$refusals[!mine]
  if (length(sub$refusals)) {
    sub$stop_reason <- as_chr1(sub$refusals[[length(sub$refusals)]]$limit, NA_character_)
  } else {
    sub$budget_stop <- FALSE
    sub$stop_reason <- NA_character_
  }
  TRUE
}

#' The client a batch's function calls, found in the frames it was written in.
#'
#' Only below the package namespace: past it lie the search path and the
#' user's workspace, where a `client` is not the one the batch uses.
#' @noRd
closure_client <- function(fn) {
  env <- if (is.function(fn)) environment(fn)
  if (!is.environment(env)) return(NULL)
  top <- topenv(env)
  while (!identical(env, top) && !identical(env, emptyenv())) {
    cl <- get0("client", envir = env, inherits = FALSE)
    if (inherits(cl, "gr_client")) return(cl)
    env <- parent.env(env)
  }
  NULL
}

#' What the user's own functions need from the global environment.
#'
#' Every closure reachable through `x` (lists, a few levels deep) whose home is
#' the user's workspace rather than a package is scanned, recursively, by
#' future's own globals finder. A name the function finds in an environment of
#' its own travels with it already and is left out, so a factory's `k` is not
#' written over a workspace `k`.
#' @noRd
user_globals <- function(x) {
  fns <- list()
  walk <- function(v, depth) {
    if (is.function(v)) {
      if (!is.primitive(v) && identical(topenv(environment(v)), globalenv())) {
        fns[[length(fns) + 1L]] <<- v
      }
    } else if (is.list(v) && depth < 4L) {
      for (el in v) walk(el, depth + 1L)
    }
  }
  walk(x, 0L)
  globals <- list()
  packages <- character(0)
  home <- function(name, env) {
    while (!identical(env, emptyenv())) {
      if (exists(name, envir = env, inherits = FALSE)) return(env)
      env <- parent.env(env)
    }
    NULL
  }
  for (f in fns) {
    probe <- new.env(parent = environment(f))
    assign(".gr_fn", f, envir = probe)
    # No size limit here: this only gathers. Whether the batch is too big to
    # send is for the plan to say when it is sent, where gr_lapply() runs it
    # here instead and says why.
    gp <- future::getGlobalsAndPackages(quote(.gr_fn()), envir = probe, globals = TRUE,
                                        maxSize = +Inf)
    packages <- c(packages, gp$packages)
    for (nm in setdiff(names(gp$globals), c(".gr_fn", names(globals)))) {
      # `[<-` with a list, so a global that is NULL is sent rather than dropped.
      if (identical(home(nm, environment(f)), globalenv())) globals[nm] <- list(gp$globals[[nm]])
    }
  }
  list(globals = globals, packages = unique(packages))
}
