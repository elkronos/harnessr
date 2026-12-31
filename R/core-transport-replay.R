# core-transport-replay.R: re-run a recorded run without an API key.
#
# WHY THIS FILE EXISTS
# `gr_trace` already records every prompt, every response and every token count
# for a run. That record was write-only: you could read it, print it and
# serialise it, but you could not *run* it. So a published result was something
# a reader had to take on trust and pay to reproduce, and a bug report was a
# description of a run rather than the run itself.
#
# A trace is a complete transcript of the only non-deterministic part of the
# pipeline. Everything else (extraction, cleaning, segmentation, ranking,
# merging, budgeting) is a pure function of its input. So a trace plus the
# source document is enough to reproduce a run exactly, with no key and no
# spend, provided the model calls are answered from the transcript instead of
# the network. That is all this file does.
#
# WHAT REPLAY IS NOT
# It is not a mock. A mock invents answers; a replay client returns the answer
# the model actually gave, matched to the prompt that actually produced it. And
# it is not a cache: a cache makes a *future* run cheaper, while a replay makes
# a *past* run checkable by someone who was not there.

#' Save a trace to a file
#'
#' Writes the trace as JSON, in the form [as_json()] produces, plus three
#' top-level fields [as_json()] leaves out. `utc_offset` is the recording
#' session's offset from UTC in seconds, which places a local step's `at` time
#' when the file is read back in another time zone (see [hr_trace_read()]).
#' `effort_state`, written only when an [hr_effort_escalate()] policy sent a
#' request on the trace, is the policy's state at the end of the run, from which
#' [hr_effort_log()] lists the raises of a trace read back. `effort_folded`,
#' written only when there are any, holds the raises of the traces folded into
#' this one. The file holds everything [hr_replay_client()] needs, so save a
#' trace to take a run out of the session that recorded it. That includes the
#' prompts and replies, and so the text of your documents.
#' `hr_options(mask_secrets = TRUE)`, off by default, masks key-shaped strings
#' only. Read the file before you share it.
#'
#' `hr_trace_save()` writes the JSON to a temporary file in the same directory
#' and then renames it to `path`, as [hr_cache()] writes its entries. An error or an
#' interrupt during the write leaves any file already at `path` as it was and
#' never leaves half a file there, and the temporary file is removed. A file
#' already at `path` keeps its permissions, so a file you restricted to your
#' own user stays that way. If `path` is a symbolic link, the file it points
#' to gets the new content and the link stays.
#'
#' With `hr_options(mask_secrets = TRUE)` key-shaped strings in the file
#' (an API key echoed in an error, a token in a prompt) are replaced with
#' `<masked>`, those that are the name of a list element, a row name or a
#' factor level included, and a top-level field `masked` says how many. The trace in
#' your session is left as it was, and each step's `replay_key` was taken
#' from the prompt as it was sent, so a replay of the file still finds its
#' replies. [hr_options()] lists the shapes masked.
#'
#' A trace read back with [hr_trace_read()] can be saved again, to mask a copy
#' for example. The copy keeps the run's `run_id`, and its `masked` counts the
#' strings masked in the file it was read from as well.
#'
#' @param trace A `gr_trace`.
#' @param path Destination file.
#' @return `path`, invisibly. A write that fails raises an error of class
#'   `hr_trace_unsaved`, whose message gives the reason the system reported.
#' @seealso [hr_trace_read()], [hr_replay_client()], [as_json()], [hr_trace()],
#'   `vignette("sharing")`, section "Trace files"
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#'
#' f <- tempfile(fileext = ".json")
#' hr_trace_save(ans$trace, f)
#' file.exists(f)
hr_trace_save <- function(trace, path) {
  stopifnot(inherits(trace, "gr_trace"))
  path <- as_chr1(path)
  if (!nzchar(path)) gr_abort("`path` must be a file name.")
  dir <- dirname(path)
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  out <- trace_save_list(trace)
  if (isTRUE(hr_options("mask_secrets"))) {
    # Masked in the copy written, never in the trace: the steps' replay keys
    # were taken from the prompts as they were sent.
    out <- trace_save_mask(out)
  }
  # A trace read back from a masked file still holds what was masked then.
  before <- as_int1(trace$masked_at_save, NA_integer_)
  if (!is.na(before)) out$masked <- before + (out[["masked", exact = TRUE]] %||% 0L)
  write_text_atomic(as.character(as_json.default(out, pretty = TRUE)), path)
  invisible(path)
}

#' The list hr_trace_save() writes: trace_as_list(), which as_json() writes
#' too, plus the recording session's `utc_offset`. Kept out of as_json() on
#' purpose: the golden run fixtures record as_json(trace), and an offset there
#' would make them depend on the time zone of the machine that recorded them.
#' A trace with no known offset (one read back from a file without it) is
#' written without the field rather than with a guessed one. A trace an
#' escalation policy ran on adds its `effort_state` (effort_state_list()), so
#' hr_effort_log() works on the trace read back; a trace without one is
#' written as before.
#' @noRd
trace_save_list <- function(trace) {
  out <- trace_as_list(trace)
  off <- as_num1(trace$utc_offset, NA_real_)
  if (!is.na(off)) out$utc_offset <- off
  effort <- effort_state_list(trace)
  if (!is.null(effort)) out$effort_state <- effort
  folded <- get0("effort_folded", envir = trace, inherits = FALSE)
  if (length(folded)) out$effort_folded <- folded
  out
}

#' The list of trace_save_list() masked, with `masked`, how many strings were.
#' A trace or an answer inside it is first made the plain list as_json()
#' writes for it: the walk does not look into an environment.
#' @noRd
trace_save_mask <- function(out) {
  m <- mask_secrets_walk(json_ready(out, digits = NA))
  out <- m$value
  out$masked <- m$n
  out
}

#' Write `text` to `path` through a temporary file in the same directory and
#' a rename, so `path` holds either its old content or all of the new. The
#' temporary name follows the cache's (`<path>.tmp-<pid>`). A `path` that is a
#' symbolic link is followed: the link stays, and the file it points to gets
#' the new content. A file already there keeps its permissions, and the
#' temporary file is the owner's alone while it is written. A failure, an
#' interrupt included, removes the temporary file; a failure raises
#' `hr_trace_unsaved` with the reason the system gave.
#' @noRd
write_text_atomic <- function(text, path) {
  target <- link_target(path)
  tmp <- paste0(target, ".tmp-", Sys.getpid())
  done <- FALSE
  # By force: Windows removes no read-only file without it.
  clear <- function() {
    if (file.exists(tmp) && !dir.exists(tmp)) unlink(tmp, force = TRUE, expand = FALSE)
  }
  on.exit(if (!done) clear(), add = TRUE)
  mode <- if (file.exists(target) && !dir.exists(target)) file.mode(target) else NA
  cause <- NULL
  ok <- tryCatch({
    if (!is.na(mode)) {
      # Closed to others while still empty: a session killed during the write
      # would leave the text of a private file readable.
      clear()
      file.create(tmp)
      Sys.chmod(tmp, "0600", use_umask = FALSE)
    }
    write_lines_raw(text, tmp)
    if (!is.na(mode)) Sys.chmod(tmp, mode, use_umask = FALSE)
    file.rename(tmp, target)
  }, error = function(e) {
    cause <<- e
    FALSE
  }, warning = function(w) {
    cause <<- w
    FALSE
  })
  if (!isTRUE(ok)) {
    why <- if (is.null(cause)) "" else paste0(" (", conditionMessage(cause), ")")
    gr_abort(sprintf("Could not write the trace to '%s'%s. Any file already there is unchanged.",
                     path, why), class = "hr_trace_unsaved", parent = cause)
  }
  done <- TRUE
  invisible(path)
}

#' writeLines() with bytes kept as they are. A function of its own so a test
#' can interrupt a write part way.
#' @noRd
write_lines_raw <- function(text, path) {
  writeLines(text, path, useBytes = TRUE)
}

#' The file a symbolic link at `path` points to, following a chain of links;
#' `path` itself when it is not a link (and on Windows, where Sys.readlink()
#' reads none).
#' @noRd
link_target <- function(path) {
  for (i in seq_len(40L)) {
    to <- Sys.readlink(path)
    if (is.na(to) || !nzchar(to)) break
    path <- if (grepl("^(/|[A-Za-z]:)", to)) to else file.path(dirname(path), to)
  }
  path
}

#' A client that answers from a recorded run
#'
#' Replays the responses in a trace instead of calling a model. Give it the
#' trace from a run and the same document and question, and you get that run
#' back (same answers, same evidence, same merge decisions) with no API key,
#' no network and no spend.
#'
#' Publish the trace with a paper and readers can reproduce the run
#' themselves. A trace file also makes a bug report someone else can re-run:
#' it records each request and reply of the run that went wrong.
#'
#' @param source A `gr_trace`; a path to a file written by [hr_trace_save()];
#'   the JSON text [as_json()] writes for a trace or for an answer (whose trace
#'   is used); or an already-parsed list in that shape. Parse a file yourself
#'   with `jsonlite::fromJSON(path, simplifyVector = FALSE)`: the default
#'   simplification turns the steps into a data frame, which loses what a
#'   replay needs, and is refused with a message that says so.
#' @param on_exhausted What a call does when the recording holds fewer replies
#'   to its request than the replay has asked for. `"error"` (the default)
#'   raises an `hr_replay_exhausted` error: the replay is making more calls
#'   than the run it reproduces did. `"flag"` returns the last recorded reply
#'   again and counts it in `$stats()$repeats`, which is what every replay did
#'   before this argument existed.
#' @param strict If `TRUE` (default), a prompt with no recorded response raises
#'   a `gr_replay_miss` error. A miss means the replay has diverged from the
#'   recording, and continuing would produce a result that looks like the
#'   original and differs from it. With `FALSE` a miss returns
#'   a failed [gr_result] instead, so a partially recorded trace still runs.
#' @return An object of class `gr_replay_client`, usable anywhere a
#'   [hr_client()] is. It also carries `$stats()` and `$missed()`. A run read
#'   from a masked store with `replayable = FALSE` (see [hr_store_put()]) is
#'   refused with an error of class `hr_store_unreplayable`, and so is a run
#'   read from a store created with `content = "none"` (see [hr_store()]),
#'   whose error also has class `hr_trace_no_content`.
#'
#' @section Matching:
#' A response is matched on the exact prompt messages plus the model id the
#' call asked for, the reasoning effort it was sent with when it had one
#' (see `effort` in [gr_read_spec()]), the temperature it was made with once
#' the session default was filled in (none for a model that takes none), the
#' output cap it asked for, its JSON schema, and the body fields it passed in
#' the `...` of [hr_call()] (`seed`, `top_p`, `stop`). These make up the key
#' `harnessr-replay-v2`, which each step of a trace records as `replay_key`.
#' A replay under another effort, temperature, cap or schema therefore misses
#' instead of passing for the recording. A replay under the same effort
#' matches even where this session's registry does not list a model as a
#' reasoning model and the recording session's did (a gateway model
#' registered with [hr_register_model()] there and not here), and a call
#' through an ellmer chat, which sends no effort, is matched on the one it
#' asked for. The model id can differ from the model the trace records as
#' answering. An [hr_ellmer_client()] answers with its chat's model whatever
#' the recipe asked for, and its runs still replay.
#'
#' The key does not cover the `extra_body` of the client the run was recorded
#' with, which a replay client cannot know: a run through two clients that
#' differ only in it holds their replies under one key, in the order they
#' came.
#'
#' A recording made before the key covered the fields in `...` is still
#' answered: a call with some takes the replies whose step records the same
#' fields (as a hash, `extra_body_hash` in its `params_sent`). Where the step
#' cannot say, as with a mock or backend client, which is sent none of them,
#' the reply is used with an `hr_legacy_key` warning. Where the step had other
#' fields, or had the same ones beside the client's own `extra_body`, the call
#' misses.
#'
#' A step recorded before `replay_key` existed (readgpt 0.6.0, and harnessr
#' before this key) is matched on the old key, `readgpt-replay-v1`: the
#' messages, the model and the effort only. A call that finds nothing under the
#' new key is looked up there, and a reply found that way is used, with an
#' `hr_legacy_key` warning once per recording in a session, since the replay
#' cannot then show that the temperature, cap and schema were the recorded
#' ones. `$stats()$legacy_hits` counts these replies.
#'
#' A read that names no model asks for the replay client's own model, which is
#' the model the recorded reads asked for. One trace can hold reads through
#' clients built for different models, and a recording made by readgpt 0.5.0
#' asked for `hr_options("model")` on a read and for the client's model
#' everywhere else; a call that asks for the replay client's model and finds
#' nothing under it is answered from the one other such model that holds the
#' same prompt. A model the recorded settings named (`model`, `skim_model`,
#' `summary_model`) is never used that way, so a replay that leaves one out
#' misses.
#'
#' @section Repeated calls and draws:
#' A run can send the same request more than once, at a temperature above zero
#' or in a reader that revisits a chunk. The replay returns those recorded
#' responses in the order the run received them. A call with a
#' `draw_index` above 0 (see [hr_call()]) is answered with the reply recorded
#' for that draw; in a recording that holds no draw indexes, draw k is the
#' k-th reply recorded for the request. In a recording of [hr_benchmark()]
#' each draw also names the arm that made it, and an arm's call is answered
#' only with that arm's replies, so replaying some of the arms, or the arms
#' in another order, gives each arm what it got. A call past the end of what
#' was recorded, or for a draw that was never recorded, raises
#' `hr_replay_exhausted` unless `on_exhausted = "flag"`.
#'
#' @section Embeddings:
#' A trace records each request to an embeddings endpoint (a step labelled
#' `"embed.request"`, counted in `calls` and priced like any other request),
#' but not the vectors that came back, so a replay has nothing to answer those
#' requests with. A run that embedded (the `semantic` segmenter, the
#' `retrieve` and `iterative` readers, `rerank` when word overlap finds
#' nothing, and so the `"needle"` recipe) therefore replays only when the
#' recording used a **deterministic** embedder and the replay uses the
#' **same** one: the vectors are then computed again, exactly. Both
#' conditions matter: replaying an API-embedded run with a deterministic local
#' embedder would compute vectors the original never saw, and the result would
#' still look exact. Anything else, including a run recorded with the default `"api"`
#' embedder (or an [hr_mock_client()]'s embed handler), warns with class
#' `gr_replay_no_embeddings` and falls back to hashed lexical vectors. Those
#' place semantic cuts and rank chunks differently, so such a replay usually
#' sends prompts the recording does not hold: a strict replay stops with
#' `gr_replay_miss`, whose message names this cause, and a non-strict one gets
#' failed calls for them and does not give the recorded answer. Record a run
#' you intend to publish or replay with `hr_options(embedder = "lexical")`, or
#' with your own embedder registered as `deterministic = TRUE`.
#'
#' @section Limits:
#' A saved trace says whether a limit cut the run short (`budget_stop`,
#' `stop_reason`), and a replay of such a run stops where it stopped when it
#' runs under the limits it was recorded with. Replayed calls count against
#' `max_calls` as they did when recorded. If the spending limit stopped the
#' recorded run, each replayed call also counts what it cost when recorded
#' against `max_cost_usd` (in the trace's `replayed_usd`; nothing is spent);
#' for any other run it counts nothing, so a replay of an expensive run is not
#' stopped by the replaying session's limit. A replay under a higher limit, or
#' none, that asks for a call past the recorded stop gets a `gr_replay_miss`
#' saying so, and one under a lower limit stops sooner, marked partial as the
#' run would have been.
#'
#' @section The recipe "auto" chose:
#' A recording of [answer_document()] with `recipe = "auto"` holds the recipe
#' the choice picked for each document and question, and a replay of the same
#' document and question repeats that choice rather than making it again. The
#' inputs to the choice (the token count, the registered models, the client's
#' model) can differ between the recording session and the replaying one,
#' and a different choice would send prompts the recording does
#' not have.
#'
#' @section Schemas in a recording:
#' Traces do not store the JSON schema a call requested, only a hash of it in
#' the step's key. In a recording made before `replay_key` existed, two calls
#' that differ only by schema, temperature or output cap share a reply.
#'
#' @seealso [hr_trace_save()], [hr_cache()] for making future runs cheap,
#'   [hr_mock_client()] for invented answers rather than recorded ones,
#'   `vignette("runs")`, section "Replaying a run"
#' @export
#' @examples
#' # A run.
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl)
#'
#' # The same run, from the recording, with no client and no key.
#' rp <- hr_replay_client(ans$trace)
#' again <- answer_document(gr_example(), "What was revenue?", "fast", client = rp)
#' identical(again$answer, ans$answer)
#'
#' rp$stats()
#'
#' # Through a file, which is how a run reaches someone else.
#' f <- tempfile(fileext = ".json")
#' hr_trace_save(ans$trace, f)
#' answer_document(gr_example(), "What was revenue?", "fast",
#'                 client = hr_replay_client(f))$answer
hr_replay_client <- function(source, strict = TRUE, on_exhausted = c("error", "flag")) {
  on_exhausted <- match.arg(on_exhausted)
  # A run from a content = "none" store keeps no prompt or reply to replay.
  if (inherits(source, "gr_trace") &&
      identical(get0("content", envir = source, inherits = FALSE), "none")) {
    gr_abort(paste0("This run was read from a store created with content = \"none\", which keeps ",
                    "no prompts or replies, so there is nothing to replay. Replay it from a ",
                    "store with content = \"full\" or from a saved trace."),
             class = c("hr_store_unreplayable", "hr_trace_no_content"))
  }
  # A run a masked store marked unreplayable: a step without a replay key is
  # found by its prompt, and masking changed that prompt (hr_store_put()).
  if (inherits(source, "gr_trace") &&
      identical(get0("replayable", envir = source, inherits = FALSE), FALSE)) {
    gr_abort(paste0("This run was read from a masked store, and masking changed the prompt of a ",
                    "step recorded without a replay key, so a replay could not find that reply. ",
                    "Replay it from an unmasked copy of the trace."),
             class = "hr_store_unreplayable")
  }
  # Read once: a file is parsed, and a trace listed, a single time for all the
  # lookups below.
  source <- replay_read(source)
  steps <- replay_steps(source)
  embed_source <- replay_embed_source(source)
  auto_choices <- replay_auto_choices(source)
  if (!length(steps)) {
    gr_abort(paste0("That trace has no recorded model calls, so there is nothing to replay. ",
                    "A run that made no calls (every reader failed, or the budget stopped it ",
                    "before the first request) produces an empty recording."),
             class = "gr_replay_empty")
  }

  idx <- new.env(parent = emptyenv())
  idx$v2 <- list()        # harnessr-replay-v2 key -> recorded responses, in order
  idx$full <- list()      # readgpt-replay-v1 key  -> the same, for steps without a v2 key
  idx$prompt <- list()    # prompt only     -> models seen, for diagnostics
  idx$cursor <- list()
  idx$hits <- 0L
  idx$repeats <- 0L
  idx$legacy_hits <- 0L
  idx$misses <- list()
  idx$taken <- integer(0) # steps given to a call with fields in `...`, by id
  idx$auto_used <- rep(FALSE, nrow(auto_choices))

  idx$effort <- list()    # prompt + model  -> efforts seen, for diagnostics

  for (st in steps) {
    # The diagnostic tables are keyed with the v1 function because it can
    # leave out the model or the effort; they are never matched to a step.
    kp <- legacy_replay_key_v1(st$prompt, NULL)
    km <- legacy_replay_key_v1(st$prompt, st$model)
    if (!is.na(st$key)) {
      idx$v2[[st$key]] <- c(idx$v2[[st$key]], list(st))
    } else {
      kf <- legacy_replay_key_v1(st$prompt, st$model, st$effort)
      idx$full[[kf]] <- c(idx$full[[kf]], list(st))
    }
    idx$prompt[[kp]] <- unique(c(idx$prompt[[kp]], as_chr1(st$model, "?")))
    idx$effort[[km]] <- unique(c(idx$effort[[km]], as_chr1(st$effort, "<none>")))
  }

  # The model a replayed read asks for when it names none is this client's, so
  # it has to be the one the recorded reads asked for. Their pre-flight notes
  # say which that was. The model most calls asked for is only a guess at it,
  # and a wrong one when a cheaper skim_model or summary_model made most of
  # them: the replay then asked for that model on the answer call, found
  # nothing recorded under it and stopped with gr_replay_miss. A recording
  # without the notes falls back to the guess.
  #
  # One client's model cannot be every model a recording needs when its reads
  # followed clients built for different models, or when it was made by 0.5.0,
  # whose reads asked for hr_options("model") and whose segmenters, extraction
  # and claims asked for the client's model. The others are kept apart, and
  # answer only a call that asked for this client's model and found nothing
  # under it. See replay_default_models().
  models <- vapply(steps, function(s) as_chr1(s$model, NA_character_), character(1))
  models <- models[!is.na(models)]
  defaults <- replay_default_models(source, models)
  default_model <- if (!is.na(defaults$read)) defaults$read
                   else if (length(models)) replay_most_frequent(models) else "replay"

  structure(list(
    model = default_model, api = "replay", base_url = "replay://",
    embedding_model = "replay-embed", max_retries = 0L, retry_pause_base = 0,
    timeout = 1, extra_body = list(),
    # The API the recorded requests went to, NA for a mock's or for several: a
    # caller that adds a body field for one API only has to add it again, or
    # its request is not the recorded one.
    recorded_api = replay_recorded_api(steps),
    # And for each model, when the recording went to several: an agent and the
    # reviewer of its commands can be on different ones.
    recorded_apis = replay_recorded_apis(steps),
    strict = isTRUE(strict), on_exhausted = on_exhausted, .idx = idx,
    .alt_models = defaults$alts,
    # Derived from the recording, not from this object: two replays of the same
    # trace are the same thing and should share a store, while replays of
    # DIFFERENT recordings must not. Without this a corpus store served one
    # recording's answers while replaying another, which is exactly the failure
    # the client identity was introduced to prevent.
    .client_id = paste0("replay-", gr_hash(lapply(steps, function(s)
      c(s$answered_model, s$response, unlist(lapply(s$prompt, function(m) m$content)))))),
    # Which embedder the RECORDING used, so a replay can tell an embedding it
    # can reproduce from one it cannot. See hr_embed().
    embed_source = embed_source,
    # Which limit cut the recorded run short, or NA, so a miss past the stop
    # can say why it missed. A trace saved before this was recorded says
    # nothing, and its misses keep the general message.
    .recorded_stop = if (isTRUE(source$budget_stop)) as_chr1(source$stop_reason, "limit")
                     else NA_character_,
    # Whether a replayed call counts what it cost when recorded against
    # max_cost_usd: only when the spending limit stopped the recorded run, so
    # the replay stops at the same call. A run the limit never stopped replays
    # whatever limit the replaying session has, as it always did; counted
    # there, a $12 recording made under a raised limit stopped at the default
    # $5 when someone else replayed it.
    .replay_costs = isTRUE(source$budget_stop) &&
      identical(as_chr1(source$stop_reason, ""), "cost"),
    # Whether the stopped request was held to a cache-write rate nobody
    # registered. A recording from before that was done says nothing.
    .cache_writes = any(vapply(source$refusals, function(r) {
      is.list(r) && isTRUE(r[["cache_writes", exact = TRUE]])
    }, logical(1))),
    # The recipe answer_document()'s "auto" chose in the recording for a
    # document and question, found by their key. Replayed rather than chosen
    # again: what the choice rests on (the token count, the registered models,
    # the client) can differ between the session that recorded a run and the
    # one replaying it. Several recorded choices for one key are handed out in
    # the order they were made.
    auto_choice = function(key = NULL) {
      hit <- which(auto_choices$key == as_chr1(key, "") & !idx$auto_used)
      if (!length(hit)) return(NULL)
      idx$auto_used[hit[1]] <- TRUE
      auto_choices$chose[hit[1]]
    },
    n_recorded = length(steps),
    stats = function() data.frame(
      recorded = length(steps), distinct = length(idx$v2) + length(idx$full),
      hits = idx$hits, repeats = idx$repeats, misses = length(idx$misses),
      legacy_hits = idx$legacy_hits,
      stringsAsFactors = FALSE
    ),
    missed = function() idx$misses
  ), class = c("gr_replay_client", "gr_client"))
}

#' @export
print.gr_replay_client <- function(x, ...) {
  s <- x$stats()
  cat(sprintf("<gr_replay_client> %d recorded call(s), %d distinct prompt(s), model=%s%s\n",
              s$recorded, s$distinct, x$model, if (x$strict) "" else " [non-strict]"))
  cat(sprintf("  %d hit(s), %d repeat(s), %d miss(es)%s\n", s$hits, s$repeats, s$misses,
              if (s$legacy_hits > 0L) sprintf(", %d under the old key", s$legacy_hits) else ""))
  invisible(x)
}

# --- internals -------------------------------------------------------------

#' A recording as a plain list, in the shape trace_as_list() gives, from any
#' source hr_replay_client() takes. Raises when it cannot be one, saying why.
#'
#' Each misread used to end in a message about something else. A trace parsed
#' with jsonlite's default simplification has its steps as a data frame, and
#' walking that walked its columns: the replay found no calls and said the run
#' had made none. The JSON text of a trace or an answer was taken for a file
#' name, and reported as "No such trace file" followed by the whole JSON.
#' @noRd
replay_read <- function(source) {
  obj <- source
  if (inherits(source, "gr_trace")) {
    obj <- trace_as_list(source)
  } else if (is.character(source) && length(source) == 1L && !is.na(source)) {
    text <- inherits(source, "json") ||
      (!file.exists(source) && grepl("^\\s*\\{", source, useBytes = TRUE))
    if (!text && !file.exists(source)) {
      gr_abort(sprintf("No such trace file: %s", source), class = "gr_file_not_found")
    }
    obj <- tryCatch({
      json <- if (text) source else suppressWarnings(readLines(source, warn = FALSE, encoding = "UTF-8"))
      # The mark some editors put at the start of a file is not JSON. Written as
      # a character: R converts bare bytes when it loads the package, with a
      # warning in a C locale.
      if (!text) json <- sub("^\ufeff", "", paste(json, collapse = "\n"), useBytes = TRUE)
      parse_trace_json(mark_utf8(json))
    }, error = function(e) NULL)
    if (is.null(obj)) {
      gr_abort(if (text) "Could not parse that JSON text as a trace. Write it with as_json() or hr_trace_save()."
               else sprintf("Could not parse '%s' as a trace. Write it with hr_trace_save().", source),
               class = "gr_replay_unreadable")
    }
  }
  if (!is.list(obj)) {
    gr_abort(paste0("`source` must be a gr_trace, a path written by hr_trace_save(), the JSON ",
                    "text of a trace, or a parsed trace."),
             class = "gr_replay_unreadable")
  }
  # An answer, or its JSON: its trace is the recording.
  if (is.null(obj[["steps", exact = TRUE]]) && !is.null(obj[["trace", exact = TRUE]])) {
    inner <- obj[["trace", exact = TRUE]]
    if (inherits(inner, "gr_trace")) inner <- trace_as_list(inner)
    if (is.list(inner) && !is.null(inner[["steps", exact = TRUE]])) obj <- inner
  }
  steps <- obj[["steps", exact = TRUE]]
  if (is.data.frame(steps)) {
    gr_abort(paste0("This trace's steps were read as a data frame, which is what ",
                    "jsonlite::fromJSON() makes of them with its default simplifyVector = TRUE, ",
                    "and that loses the shape a replay needs. Pass the file's path to ",
                    "hr_replay_client(), or read it with ",
                    "jsonlite::fromJSON(path, simplifyVector = FALSE)."),
             class = "gr_replay_unreadable")
  }
  if (is.null(steps) || !is.list(steps)) {
    gr_abort(paste0("`source` holds no list of `steps`, so it is not a trace. Pass a gr_trace, ",
                    "a file written by hr_trace_save(), or the JSON text as_json() writes."),
             class = "gr_replay_unreadable")
  }
  obj
}

#' Model steps from a trace, a parsed trace, or a file.
#' @noRd
replay_steps <- function(source) {
  obj <- replay_read(source)
  steps <- obj$steps
  out <- list()
  for (i in seq_along(steps)) {
    st <- steps[[i]]
    if (!is.list(st)) next
    if (identical(as_chr1(st$kind, ""), "local")) next   # segmentation, ranking, merges
    prompt <- replay_prompt(st$prompt)
    if (!length(prompt)) next
    tok <- st$tokens %||% list()
    params <- if (is.list(st$params)) st$params else list()
    requested <- as_chr1(params[["model", exact = TRUE]], NA_character_)
    answered <- as_chr1(st$model, NA_character_)
    out[[length(out) + 1L]] <- list(
      id = i,
      prompt = prompt,
      # The model the call ASKED for, which is what a replayed hr_call() looks
      # up. The step's own `model` is the one that answered, and a client that
      # reports the provider's model (hr_ellmer_client() always does; so can a
      # backend handler) records a different name there: keyed on that, no
      # prompt of such a run was ever found, and every replay stopped with
      # gr_replay_miss on its first call. A trace without `params` (an older
      # or hand-built one) falls back to the answering model.
      model = if (!is.na(requested)) requested else answered,
      # Kept for what the replayed result reports, so pricing and display name
      # the model the recording says answered.
      answered_model = if (!is.na(answered)) answered else requested,
      ok = isTRUE(st$ok),
      response = as_chr1(st[["response", exact = TRUE]], ""),
      error = if (isTRUE(st$ok)) NULL else as_chr1(st$error, "recorded failure"),
      tokens = list(input = as_int1(tok$input, 0L), output = as_int1(tok$output, 0L)),
      # The rest of the usage record and what the provider said about the
      # reply, so a replayed step reports what the recorded one did. None of
      # it is part of the key a call is looked up by.
      usage = usage_record(as_int1(tok$input, 0L), as_int1(tok$output, 0L),
                           if (as_chr1(tok$provenance, "") %in% .gr_usage_provenance)
                             tok$provenance else NA_character_,
                           reasoning = as_int1(tok$reasoning, NA_integer_),
                           cached_input = as_int1(tok$cached_input, NA_integer_),
                           cache_write = as_int1(tok$cache_write, NA_integer_),
                           convention = as_chr1(tok$convention, NA_character_)),
      # The tools the reply asked for, given back as recorded.
      tool_calls = tryCatch(tool_call_records(st[["tool_calls", exact = TRUE]]),
                            error = function(e) NULL),
      thinking = tryCatch(thinking_record(st[["thinking", exact = TRUE]]),
                          error = function(e) NULL),
      served_model = as_chr1(st$served_model, NA_character_),
      response_id = as_chr1(st$response_id, NA_character_),
      fingerprint = as_chr1(st$fingerprint, NA_character_),
      params_sent = replay_sent_params(st$params_sent),
      # Carried through, because a caller acts on it: gr_synthesise(coherence =
      # TRUE) rejects a revision that stopped for "length". Dropping it here
      # made every replayed call look like a clean stop, so the replay kept a
      # truncated revision the live run had thrown away, published a different
      # document, and reported 0 misses. It certified itself as an exact
      # reproduction of a run it had not reproduced.
      finish_reason = as_chr1(st$finish_reason, NA_character_),
      # The status of a provider's refusal of a prompt longer than the window,
      # the one status a step keeps (see model_call()); NA for any other step.
      overflow_status = if (is.list(st$overflow)) as_int1(st$overflow$status, NA_integer_)
                        else NA_integer_,
      # Whether the recorded run sent an on_overflow retry for that refusal:
      # the step after it is the retry, with the same label.
      overflow_retried = is.list(st$overflow) && i < length(steps) &&
        is.list(steps[[i + 1L]]) && isTRUE(steps[[i + 1L]]$overflow_retry) &&
        identical(as_chr1(steps[[i + 1L]]$label, ""), as_chr1(st$label, "")),
      label = as_chr1(st$label, "call"),
      # The harnessr-replay-v2 key the call recorded, or NA for a step made
      # before it existed, which is looked up by readgpt-replay-v1 instead.
      key = replay_step_key(st$replay_key),
      # The names of the tools it offered, for the message of a miss.
      tools = as.character(unlist(st[["tools", exact = TRUE]])),
      # Which draw of a sampled request the call was; 0 for an ordinary call.
      draw = max(as_int1(params[["draw_index", exact = TRUE]], 0L), 0L),
      # Whose draw it was (an hr_benchmark() arm), or NA. See replay_lookup().
      scope = as_chr1(st$draw_scope, NA_character_),
      # The reasoning effort the request was sent with, or NULL for none, which
      # is every step recorded without the setting. Part of the old key a
      # replayed call is looked up by: see legacy_replay_key_v1(). And whether
      # it was only asked for, by a call through an ellmer chat, which its
      # replay records again.
      effort = replay_step_effort(params),
      unsent_effort = replay_step_effort(params, unsent = TRUE),
      # The temperature a Messages request was asked for and did not carry.
      unsent_temperature = params[["unsent_temperature", exact = TRUE]],
      # What the call counted against max_cost_usd when it was recorded, which
      # the replayed call counts again (see trace_record()).
      budget_usd = replay_step_budget(st, if (!is.na(answered)) answered else requested)
    )
  }
  out
}

#' A recorded step's params_sent as client_sent_params() made it, or NULL.
#'
#' A trace read back from JSON has lost its NA fields, which were written as
#' null; they are put back so a replayed step records the same fields.
#' @noRd
replay_sent_params <- function(x) {
  if (!is.list(x)) return(NULL)
  out <- sent_params(model = x$model, api = x$api, base_url = x$base_url,
                     max_output = x$max_output, temperature = x$temperature,
                     effort = x$effort, schema_name = x$schema_name, schema = NULL,
                     extra = NULL)
  out$schema_hash <- as_chr1(x$schema_hash, NA_character_)
  out$extra_body_hash <- as_chr1(x$extra_body_hash, NA_character_)
  if (identical(x$extra_body_from, "client")) out$extra_body_from <- "client"
  out
}

#' What a recorded call counted against the spending limit.
#'
#' The step says, in a trace written since it began to. An older one is priced
#' from its tokens at the model that answered, as the recording session priced
#' it, and a call it answered from a cache or a replay counted nothing.
#' @noRd
replay_step_budget <- function(st, model) {
  if (!is.null(st$budget_usd)) return(max(as_num1(st$budget_usd, 0), 0))
  if (isTRUE(st$cached)) return(0)
  tok <- if (is.list(st$tokens)) st$tokens else list()
  usd <- tryCatch(suppressWarnings(as.numeric(hr_estimate_cost(
    as_chr1(model, "unknown"), as_int1(tok$input, 0L), as_int1(tok$output, 0L))),
    classes = "gr_unknown_model"),
    error = function(e) NA_real_)
  if (length(usd) == 1L && is.finite(usd) && usd > 0) usd else 0
}

#' A recording as a plain list, or NULL when it cannot be read. For the
#' lookups beside replay_steps() that find a note in the recording: those make
#' do without it, and replay_read() is what reports a source it cannot use.
#' @noRd
replay_source_list <- function(source) {
  tryCatch(replay_read(source), error = function(e) NULL)
}

#' The model a replay client stands for, and the others a recording needs.
#'
#' gr_read() notes on every pre-flight the model the read asked for
#' (`detail$model`). A read whose settings name a model asks for that model
#' again when it is replayed, so only the reads that followed their client say
#' what the replay client's own model has to be: `read` is that model, and NA
#' when no note says (a recording with no read), so the caller falls back to
#' the model most calls asked for.
#'
#' `alts` are the other models calls that followed a client asked for, which
#' replay_lookup() tries, one prompt at a time, for a call that asked for the
#' replay client's model and found nothing under it:
#'
#' - Reads through clients built for different models (one trace passed to
#'   both): `read` is the noted model most calls asked for, and the other
#'   noted models are `alts`.
#' - A recording made by 0.5.0, whose notes do not name the model. Its reads
#'   asked for hr_options("model") whatever the client, and its segmenters,
#'   extraction and claims asked for the client's own model; its replay asked
#'   for hr_options("model") on every read and for the model most calls asked
#'   for everywhere else, so its recordings of a read with a cheaper
#'   skim_model or summary_model replayed. `read` is hr_options("model") when
#'   the recording holds calls under it, as that version assumed, or else the
#'   only model left, or the one most of them asked for; `alts` is the model
#'   most of the rest asked for.
#'
#' A model any note names as a setting (`model`, `skim_model`,
#' `summary_model`) is never in `alts`, nor a 0.5.0 recording's `read`: the
#' calls that followed a client did not ask for it, and a replay that leaves
#' out a recorded skim_model has to miss, as it did in 0.5.0, rather than be
#' answered from the calls that setting made.
#' @noRd
replay_default_models <- function(source, models) {
  none <- list(read = NA_character_, alts = character(0))
  obj <- replay_source_list(source)
  if (is.null(obj) || !length(models)) return(none)
  notes <- Filter(function(st) is.list(st) && identical(as_chr1(st$label, ""), "preflight"),
                  obj$steps %||% list())
  if (!length(notes)) return(none)
  details <- lapply(notes, function(st) if (is.list(st$detail)) st$detail else list())
  settings <- lapply(details, function(d) if (is.list(d$settings)) d$settings else list())
  followed <- vapply(settings, function(s) is.null(s[["model", exact = TRUE]]), logical(1))
  if (!any(followed)) return(none)
  named <- unlist(lapply(settings, function(s) vapply(
    c("model", "skim_model", "summary_model"),
    function(k) as_chr1(s[[k, exact = TRUE]], NA_character_), character(1))), use.names = FALSE)
  named <- unique(named[!is.na(named) & nzchar(named)])
  noted <- vapply(details[followed], function(d) as_chr1(d[["model", exact = TRUE]], NA_character_),
                  character(1))
  noted <- unique(noted[!is.na(noted) & nzchar(noted)])

  if (length(noted)) {
    if (length(noted) == 1L) return(list(read = noted, alts = character(0)))
    under <- models[models %in% noted]
    read <- if (length(under)) replay_most_frequent(under) else noted[1]
    return(list(read = read, alts = setdiff(noted, c(read, named))))
  }
  # Every note that followed a client is silent about its model: 0.5.0.
  if (any(vapply(details, function(d) !is.null(d[["model", exact = TRUE]]), logical(1)))) {
    return(none)
  }
  pool <- models[!models %in% named]
  if (!length(pool)) return(none)
  opt <- as_chr1(hr_options("model"), "")
  cand <- unique(pool)
  read <- if (opt %in% cand) opt else if (length(cand) == 1L) cand else replay_most_frequent(pool)
  rest <- pool[pool != read]
  list(read = read, alts = if (length(rest)) replay_most_frequent(rest) else character(0))
}

#' The model most of `models` name. Ties go to the first in sorted order.
#' @noRd
replay_most_frequent <- function(models) {
  # Sorted by bytes, so a tie goes the same way in every locale.
  ids <- sort(unique(models), method = "radix")
  ids[which.max(tabulate(match(models, ids), length(ids)))]
}

#' Which embedder produced the vectors in the recorded run, if any.
#'
#' The transcript holds each embeddings request but not the vectors it
#' returned. `hr_embed()` does write a local note saying which embedder it
#' used, and that is enough. A replay can reproduce a run's ranking only when
#' it uses the same embedder and that embedder is deterministic. Without this the check was
#' "is the current embedder deterministic", which is not the same question: a
#' run recorded through an API and replayed with a deterministic local embedder
#' would have claimed to be exact while ranking chunks by different vectors.
#'
#' `NA` when the run embedded nothing (no ranking to reproduce) or when the
#' recording used more than one embedder.
#' @noRd
replay_embed_source <- function(source) {
  obj <- replay_source_list(source)
  if (is.null(obj)) return(NA_character_)
  srcs <- unlist(lapply(obj$steps %||% list(), function(st) {
    if (!is.list(st) || !identical(as_chr1(st$label, ""), "embed")) return(NULL)
    as_chr1((st$detail %||% list())$source, NA_character_)
  }), use.names = FALSE)
  srcs <- unique(srcs[!is.na(srcs)])
  if (length(srcs) == 1L) srcs else NA_character_
}

#' The choices "auto" made in a recording: the key of the document and question
#' each was made for, and the recipe it picked, in the order they were made.
#' @noRd
replay_auto_choices <- function(source) {
  none <- data.frame(key = character(0), chose = character(0), stringsAsFactors = FALSE)
  obj <- replay_source_list(source)
  if (is.null(obj)) return(none)
  rows <- lapply(obj$steps %||% list(), function(st) {
    d <- trace_recipe_note(st)
    key <- d[["key"]]
    if (!is.character(key) || length(key) != 1L || is.na(key) || !nzchar(key)) return(NULL)
    data.frame(key = key, chose = d[["chose"]], stringsAsFactors = FALSE)
  })
  do.call(rbind, c(list(none), rows))
}

#' Normalise a recorded prompt to a plain list of role/content pairs.
#' @noRd
replay_prompt <- function(p) {
  if (is.null(p) || !is.list(p) || !length(p)) return(list())
  # A single unwrapped message, as `$` on a one-element list can produce.
  if (!is.null(names(p)) && "content" %in% names(p)) p <- list(p)
  out <- lapply(p, function(m) {
    if (is.character(m)) return(list(role = "user", content = as_chr1(m)))
    if (!is.list(m)) return(NULL)
    out <- list(role = as_chr1(m$role, "user"), content = as_chr1(m$content, ""))
    # A tool message's fields, only on one that recorded them, read back
    # through the same check as a live message's. Damaged ones are dropped,
    # and the step's key, which covered them, then finds nothing.
    calls <- tryCatch(tool_call_records(m[["tool_calls", exact = TRUE]]),
                      error = function(e) NULL)
    if (!is.null(calls)) out$tool_calls <- calls
    th <- tryCatch(thinking_record(m[["thinking", exact = TRUE]]), error = function(e) NULL)
    if (!is.null(th)) out$thinking <- th
    id <- as_chr1(m[["tool_call_id", exact = TRUE]], NA_character_)
    if (!is.na(id)) out$tool_call_id <- id
    out
  })
  Filter(Negate(is.null), out)
}

#' The harnessr-replay-v2 key of a call.
#'
#' Everything about the call that changes the reply and that a recording can
#' be checked against: the messages, the model asked for, the reasoning effort
#' sent, the temperature once the default is filled in (call_temperature()),
#' the output cap asked for (NULL for the model's own; see
#' request_replay_key() for why not the clamped one), and the JSON schema with
#' its name, and the body fields given in `...` (see replay_extra_hash()). The
#' client's own `extra_body` is not in it: a replay client has none to compare,
#' so every run recorded with one would miss. The readgpt-replay-v1 key (legacy_replay_key_v1()) had the first three only, so
#' a replay at another temperature, cap or schema was answered with the
#' recorded replies and reported 0 misses. The draw index is not in it: the
#' draws of one request share a key and are told apart by the index each step
#' records (see replay_lookup()).
#'
#' key_text() is what makes a trace replayable from a FILE: jsonlite does not
#' necessarily hand back a string labelled the way the original was. See the
#' note on key_text() in core-transport-cache.R.
#' @noRd
replay_key <- function(messages, model, effort = NULL, temperature = NULL, max_output = NULL,
                       schema = NULL, schema_name = "result", tools = NULL, extra = NULL) {
  extra_hash <- replay_extra_hash(extra)
  parts <- with_plain_numbers(c(
            "harnessr-replay-v2",
            as_chr1(model, "?"),
            if (!is.null(effort)) paste0("effort:", as_chr1(effort)),
            paste0("temperature:",
                   if (is.null(temperature)) "<null>" else format(temperature, digits = 15L)),
            paste0("max_output:",
                   if (is.null(max_output)) "<model>"
                   else format(as.numeric(max_output), digits = 15L)),
            if (is.null(schema)) "schema:<none>"
            else paste0("schema:", as_chr1(schema_name, "result"), ":", hr_hash(schema)),
            tools_key_part(tools),
            # The body fields the call passed in `...` (seed, top_p, stop),
            # only when there are some, so every other key is what it was.
            if (!is.na(extra_hash)) paste0("extra:", extra_hash),
            key_text(message_key_parts(messages))))
  hr_hash(parts)
}

#' The hash of the body fields a call passes in `...`, or NA for none. They
#' are hashed as JSON with NULL fields dropped, as `extra_body_hash` in a
#' step's params_sent is, so for a client with no `extra_body` of its own the
#' two are equal. `sorted = TRUE`, for the key, makes the order they were
#' given in no part of it.
#' @noRd
replay_extra_hash <- function(extra, sorted = TRUE) {
  extra <- utils::modifyList(list(), extra %||% list())
  if (!length(extra)) return(NA_character_)
  if (sorted && !is.null(names(extra))) extra <- extra[order(names(extra), method = "radix")]
  # A client that ignores the fields can be given one that is not JSON.
  tryCatch(json_sha256(extra), error = function(e) gr_hash(extra))
}

#' The one HTTP API the recorded steps used, or NA.
#' @noRd
replay_recorded_api <- function(steps) {
  api <- unique(unlist(lapply(steps, replay_step_sent, nm = "api")))
  api <- api[api %in% c("chat", "responses", "messages")]
  if (length(api) == 1L) api else NA_character_
}

#' The HTTP API each recorded model was first asked through, named by model.
#' @noRd
replay_recorded_apis <- function(steps) {
  api <- vapply(steps, replay_step_sent, character(1), nm = "api")
  model <- vapply(steps, replay_step_sent, character(1), nm = "model")
  use <- !is.na(model) & api %in% c("chat", "responses", "messages") & !duplicated(model)
  stats::setNames(api[use], model[use])
}

#' One entry of what a recorded step says it sent, or NA.
#' @noRd
replay_step_sent <- function(s, nm) {
  p <- s[["params_sent", exact = TRUE]]
  if (is.list(p)) as_chr1(p[[nm, exact = TRUE]], NA_character_) else NA_character_
}

#' The ids of the steps under the key of a call with no extra body fields
#' that may be another request's.
#'
#' A recording made before the key covered the fields of `...` holds calls
#' with different fields under one key, and does not say whether the fields
#' were the call's or its client's own. Where the steps' hashes differ, any of
#' them may be the wrong one, so each is given in the order it was recorded
#' and warned about. One hash on every step is taken for the client's own
#' `extra_body`. A step that says its fields were the client's
#' (`extra_body_from`) is a call with none.
#' @noRd
replay_mixed_steps <- function(steps) {
  hash <- vapply(steps, replay_step_sent, character(1), nm = "extra_body_hash")
  hash[!is.na(vapply(steps, replay_step_sent, character(1), nm = "extra_body_from"))] <- NA
  if (length(unique(hash)) < 2L) return(integer(0))
  vapply(steps, function(s) as.integer(s$id), integer(1))
}

#' The steps recorded under a key without extra body fields that may answer a
#' call with some, and how surely.
#'
#' A recording made before the key covered the fields of `...` keeps a call
#' that had some under the key of the same call without them. Its params_sent
#' still says which: `extra_body_hash` is a hash of what was added to an HTTP
#' request's body. So a call with extra fields is given the steps whose hash
#' is its own (`sure`); then those of a mock or backend client, which is sent
#' no such field and whose steps cannot say (`sure = FALSE`: used, with a
#' warning); and else none, so it misses. A step whose hash is another's can be
#' the same fields beside a client's own `extra_body`, which cannot be told
#' from other fields, and a miss that says so is the safer of the two.
#' @noRd
replay_match_extra <- function(steps, extra) {
  hash <- vapply(steps, replay_step_sent, character(1), nm = "extra_body_hash")
  want <- replay_extra_hash(extra, sorted = FALSE)
  same <- !is.na(hash) & hash == want
  if (any(same)) return(list(steps = steps[same], sure = TRUE))
  api <- vapply(steps, replay_step_sent, character(1), nm = "api")
  own <- !is.na(api) & !api %in% c("chat", "responses", "messages")
  list(steps = steps[own], sure = FALSE)
}

#' A step's recorded replay_key, when it is one; NA otherwise.
#'
#' Anything else in the field (a hand-edited trace, a damaged file) is treated
#' as a step with no key, which the old key still finds.
#' @noRd
replay_step_key <- function(x) {
  k <- as_chr1(x, NA_character_)
  if (!is.na(k) && grepl("^[0-9a-f]{64}$", k)) k else NA_character_
}

#' The effort a recorded step's request carried, or NULL.
#'
#' NULL for a step with none, and for anything a hand-edited or damaged trace
#' holds there that is not one string: a recording that cannot say what effort
#' it used is a recording made without one. A step through an ellmer chat
#' keeps the effort its call asked for as `unsent_effort` (see model_call()),
#' and is looked up by it all the same, since a replay of the run asks for it
#' again; `unsent = TRUE` says whether that is where it came from.
#' @noRd
replay_step_effort <- function(params, unsent = FALSE) {
  one <- function(nm) {
    e <- as_chr1(if (is.list(params)) params[[nm, exact = TRUE]], NA_character_)
    if (is.na(e) || !has_visible(e)) NULL else e
  }
  sent <- one("effort")
  if (unsent) return(is.null(sent) && !is.null(one("unsent_effort")))
  sent %||% one("unsent_effort")
}

#' Answer one call from the recording.
#'
#' `req` is the request model_call() prepared (see client_dispatch()). Its
#' `label` and `effort_map` are the call's own label and `effort` setting.
#' `params$effort` is that setting resolved for this call and sent only to a
#' model this session's registry says reasons, and the recording was made
#' under the registry of the session that made it. A gateway model registered
#' there as a reasoning model, and not here, was recorded at the effort and is
#' asked for without it, so every call missed, with a message saying the call
#' had asked for no effort. So when the effort this session would send finds
#' nothing, the effort the call asked for is tried, and each of the
#' recording's other models is looked up at the effort it would be sent, not
#' the one resolved for this client's model.
#'
#' Every one of those lookups is made under the harnessr-replay-v2 key first,
#' and only when none finds anything, under the readgpt-replay-v1 key of steps
#' recorded before the new key existed. In between, a call with body fields in
#' `...` is looked up under the key it had before those were in it (see
#' replay_match_extra()).
#' @noRd
replay_lookup <- function(client, req) {
  idx <- client$.idx
  messages <- req$messages
  model <- req$model
  params <- req$params
  label <- req$label %||% "call"
  draw <- as_int1(req$draw_index, 0L)
  effort <- params[["effort", exact = TRUE]]
  effort_map <- req$effort_map %||% effort
  asked <- effort_for(effort_map, label)
  # The key a lookup of model `m` at effort `e` uses under one scheme, and the
  # table it is looked up in.
  find <- function(v2, req) {
    tab <- if (v2) idx$v2 else idx$full
    if (!length(tab)) return(NULL)
    held <- function(m, e, sent_effort = FALSE) {
      k <- if (v2) request_replay_key(req, m, e, sent_effort)
           else legacy_replay_key_v1(messages, m, e)
      if (!is.na(k) && !is.null(tab[[k]])) k
    }
    kf <- held(model, effort)
    if (is.null(kf) && is.null(effort) && !is.null(asked)) kf <- held(model, asked, TRUE)
    # The recording's other models that calls following a client asked for
    # (see replay_default_models()), for a call that asked for this client's
    # model. Only when exactly one holds the prompt: two would be a guess
    # between two recorded answers, and that is reported as the miss it is.
    alts <- as.character(client[[".alt_models", exact = TRUE]] %||% character(0))
    if (is.null(kf) && length(alts) &&
        identical(as_chr1(model, ""), as_chr1(client$model, ""))) {
      ka <- unlist(lapply(alts, function(a) {
        # Only looked up, never called, so a model this session does not know
        # is not warned about, nor refused under unknown_model_action = "error".
        info <- tryCatch(suppressWarnings(hr_model_info(a)), error = function(e) NULL)
        ea <- effort_to_send(effort_map, label, info)
        held(a, ea) %||% (if (is.null(ea) && !is.null(asked)) held(a, asked, TRUE))
      }))
      if (length(ka) == 1L) kf <- ka[[1]]
    }
    kf
  }
  kf <- find(TRUE, req)
  has_extra <- !is.na(replay_extra_hash(req$extra))
  # `unsure`: a reply recorded before the key covered the fields of `...`, by
  # a client whose steps cannot say which it had. `only`: the part of the
  # steps under a key this call may take, which then has its own cursor.
  unsure <- FALSE
  odd <- integer(0)
  only <- NULL
  other_extra <- FALSE
  if (is.null(kf) && has_extra) {
    plain <- req
    plain["extra"] <- list(NULL)
    kp <- find(TRUE, plain)
    if (!is.null(kp)) {
      m <- replay_match_extra(idx$v2[[kp]], req$extra)
      if (length(m$steps)) {
        kf <- kp
        recorded <- m$steps
        unsure <- !m$sure
        if (m$sure) only <- paste0("extra:", replay_extra_hash(req$extra))
      } else {
        other_extra <- TRUE
      }
    }
  } else if (!is.null(kf)) {
    recorded <- idx$v2[[kf]]
    if (!has_extra) {
      odd <- replay_mixed_steps(recorded)
    }
  }
  legacy <- is.null(kf)
  if (legacy) {
    kf <- find(FALSE, req)
    recorded <- if (!is.null(kf)) idx$full[[kf]]
  }

  if (is.null(recorded)) {
    other <- idx$prompt[[legacy_replay_key_v1(messages, NULL)]]
    # The same prompt for the same model at another effort: said first, since
    # "replay the run with that model" would name the model it already asked.
    efforts <- if (is.list(idx$effort)) idx$effort[[legacy_replay_key_v1(messages, model)]] else NULL
    ask <- as_chr1(effort %||% asked, "<none>")
    detail <- if (other_extra) {
      paste0(" The same request IS recorded, but not with the fields this call passes in `...` (",
             paste(names(req$extra), collapse = ", "), "): with others, with none, or, in a ",
             "recording made before the replay key covered them, beside the client's own ",
             "`extra_body`, which cannot be told apart. Replay the run with the fields it was ",
             "recorded with, or record it again.")
    } else if (!is.null(efforts) && ask %in% efforts) {
      # Recorded for this model at this effort, so the v2 key missed on the
      # temperature, the output cap or the schema.
      replay_settings_miss(idx, req, ask)
    } else if (!is.null(efforts)) {
      say <- function(e) if (identical(e, "<none>")) "no effort" else sprintf("effort '%s'", e)
      # What the call asked for, which this session's registry may not send.
      sprintf(paste0(" The same prompt IS recorded for this model at reasoning %s, and this call ",
                     "asked for %s; replay the run with the `effort` it was recorded with."),
              paste(vapply(efforts, say, character(1)), collapse = " or "),
              say(ask))
    } else if (!is.null(other)) {
      sprintf(" The same prompt IS recorded under model %s; replay the run with that model.",
              paste(sprintf("'%s'", other), collapse = " or "))
    } else {
      paste0(sprintf(paste0(" The recording holds %d distinct prompt(s); this is not one of them, ",
                            "so the replay has diverged from the run that produced it"),
                     length(idx$v2) + length(idx$full)),
             replay_miss_causes(client))
    }
    idx$misses <- c(idx$misses, list(list(model = as_chr1(model, "?"), messages = messages)))
    msg <- paste0("No recorded response for this prompt.", detail)
    if (isTRUE(client$strict)) gr_abort(msg, class = "gr_replay_miss")
    return(gr_result(FALSE, error = msg, status = 0L, model = model, cached = TRUE))
  }

  # The replies recorded for this draw. A step recorded with the new key
  # carries its own draw index. One recorded before had none, and its draws
  # are numbered in the order they were recorded, which is what a replay of
  # repeated calls has always handed back.
  cand <- if (!legacy) Filter(function(s) identical(s$draw, draw), recorded)
          else if (draw == 0L) recorded
          else if (draw <= length(recorded)) recorded[draw]
          else list()
  # A stage that keeps its own trace (claims, outline, synthesis, a corpus
  # read) sent draw 0 before its trace carried the run's draw index, so a
  # recording made then holds this request only at draw 0. Its replies are
  # numbered in recorded order, as a recording made without per-draw keys
  # is, and served as such (see `unkeyed` below).
  undrawn <- !legacy && draw > 0L && !length(cand) && length(recorded) &&
    all(vapply(recorded, function(s) identical(as_int1(s$draw, 0L), 0L), logical(1)))
  if (undrawn) cand <- if (draw <= length(recorded)) recorded[draw] else list()
  # Two benchmark arms that send the same request at the same draw each have
  # a reply recorded under it. Handed out in call order, a replay of one arm
  # alone, or of the arms in another order, gave an arm the other's replies.
  # So a request that names its scope (the arm) takes only the replies
  # recorded for that scope, and keeps its own cursor. A recording made
  # without scopes is read as before.
  scope <- as_chr1(req[["draw_scope", exact = TRUE]], NA_character_)
  scoped <- !legacy && draw > 0L && !is.na(scope) &&
    any(vapply(cand, function(s) !is.na(as_chr1(s$scope, NA_character_)), logical(1)))
  if (scoped) {
    cand <- Filter(function(s) identical(as_chr1(s$scope, NA_character_), scope), cand)
  }
  ck <- paste(c(if (legacy) "v1" else "v2", kf, draw, if (scoped) scope, only), collapse = " ")
  # A reply given to a call with extra fields is not the next one for the
  # calls without them that share its old key.
  if (is.null(only) && length(idx$taken)) {
    cand <- Filter(function(s) !s$id %in% idx$taken, cand)
  }
  pos <- (idx$cursor[[ck]] %||% 0L) + 1L
  if (pos > length(cand)) {
    if (!identical(client$on_exhausted, "flag")) {
      have <- if (legacy) length(recorded) else length(unique(vapply(recorded, function(s) s$draw, 1L)))
      gr_abort(paste0(
        if (!length(cand)) {
          sprintf(paste0("The recording holds no reply for draw %d of this request%s; it holds %d ",
                         "draw(s) of it."), draw,
                  if (scoped) sprintf(" made by '%s'", scope) else "", have)
        } else {
          sprintf("The recording holds %d repl%s to %s, and this is call %d for it.",
                  length(cand), if (length(cand) == 1L) "y" else "ies",
                  if (draw > 0L) sprintf("draw %d of this request", draw) else "this request", pos)
        },
        " The replay is making more calls than the recorded run did, so it is not reproducing ",
        "that run. Pass on_exhausted = \"flag\" to hr_replay_client() to repeat the last ",
        "recorded reply instead, counted in $stats()$repeats."),
        class = "hr_replay_exhausted")
    }
    # Flagged: the last reply repeats, and `$stats()` says the replay was not
    # exact.
    st <- if (length(cand)) cand[[length(cand)]] else recorded[[length(recorded)]]
    idx$repeats <- idx$repeats + 1L
    repeated <- TRUE
  } else {
    idx$cursor[[ck]] <- pos
    st <- cand[[pos]]
    if (!is.null(only)) idx$taken <- c(idx$taken, st$id)
    repeated <- FALSE
  }
  idx$hits <- idx$hits + 1L
  unsure <- unsure || st$id %in% odd
  if (legacy) {
    idx$legacy_hits <- idx$legacy_hits + 1L
    legacy_key_warn("replay", as_chr1(client$.client_id, "replay"))
  } else if (unsure) {
    idx$legacy_hits <- idx$legacy_hits + 1L
    legacy_key_warn("replay_extra", as_chr1(client$.client_id, "replay"))
  }

  # A step keeps no status, except a provider's refusal of a prompt longer
  # than the window, which keeps it so that the replay names the refusal.
  # Whether the recorded run retried it goes with it: model_call() retries
  # only then, whatever on_overflow says in this session.
  res <- gr_result(
    ok = st$ok, text = st$response, error = st$error,
    status = as_int1(st[["overflow_status", exact = TRUE]], NA_integer_),
    usage = st$usage %||% list(input = st$tokens$input, output = st$tokens$output),
    model = as_chr1(st$answered_model, model),
    # From the recording. Hard-coded NA here made every replayed call look like
    # a clean stop, including the ones the live run rejected for being cut off.
    finish_reason = as_chr1(st$finish_reason, NA_character_),
    cached = TRUE,
    served_model = st$served_model %||% NA_character_,
    response_id = st$response_id %||% NA_character_,
    fingerprint = st$fingerprint %||% NA_character_,
    attempts = 0L,
    tool_calls = st[["tool_calls", exact = TRUE]],
    thinking = st[["thinking", exact = TRUE]]
  )
  # What the recorded call sent; model_call() records it in place of a record
  # of its own, since a replay sends nothing.
  if (is.list(st$params_sent)) res$params_sent <- st$params_sent
  if (!is.na(as_int1(st[["overflow_status", exact = TRUE]], NA_integer_))) {
    res$overflow_retried <- isTRUE(st[["overflow_retried", exact = TRUE]])
  }
  # What the call cost when it was recorded, for a recording the spending
  # limit stopped. Nothing is spent, but the trace counts it against
  # max_cost_usd, so a replay stops where the recorded run did. Counted as
  # nothing, it never reached the limit that stopped the run, asked for the
  # call after the stop, and missed.
  if (isTRUE(client[[".replay_costs", exact = TRUE]])) res$replay_usd <- as_num1(st$budget_usd, 0)
  # A recorded call that asked for an effort it did not send (an ellmer chat's)
  # is traced the same way when replayed (see model_call()).
  if (isTRUE(st$unsent_effort)) res$unsent_effort <- TRUE
  # A reply found by the old key was matched on the messages, model and effort
  # only, and a repeated one is not the reply recorded for this call. Neither
  # is given a harnessr-replay-v2 key in the replay's own trace (see
  # model_call()), so a replay of that trace still goes through the old key,
  # or still runs out of replies, instead of counting as exact.
  if (legacy || repeated || undrawn || unsure) res$unkeyed <- TRUE
  res
}

#' The detail of a gr_replay_miss for a prompt recorded for this model at the
#' effort the call asked for: the temperature, output cap, schema or tools
#' differ.
#'
#' Names what the first such recorded step asked for next to what this call
#' asks for, and which of them differ. The step's params_sent holds the
#' cap after it was held to the model's limit, while the key holds the cap
#' the call asked for, so that one is found by trying the likely values
#' against the step's key. A schema is compared by the hash of its body as
#' well as its name. A step keeps the names of its tools and not their
#' definitions, so tools of the same names are taken to differ in their
#' definitions only when nothing else can explain the miss. A step with neither a key nor a params_sent is only said
#' to differ.
#' @noRd
replay_settings_miss <- function(idx, req, ask) {
  km <- legacy_replay_key_v1(req$messages, req$model)
  steps <- Filter(function(st) {
    identical(legacy_replay_key_v1(st$prompt, st$model), km) &&
      identical(as_chr1(st$effort, "<none>"), ask)
  }, c(unlist(unname(idx$v2), recursive = FALSE), unlist(unname(idx$full), recursive = FALSE)))
  has_tools <- length(req$tools) > 0L || any(vapply(steps, function(s) length(s$tools) > 0L,
                                                    logical(1)))
  intro <- paste0(" The same prompt IS recorded for this model at the effort this call asked ",
                 "for, but with another temperature, output cap",
                 if (has_tools) ", JSON schema or set of tools." else " or JSON schema.")
  advice <- " Replay the run with the settings it was recorded with."
  if (!length(steps)) return(paste0(intro, advice))
  st <- steps[[1]]
  sent <- st[["params_sent", exact = TRUE]]
  num <- function(x) if (is.null(x) || !length(x) || is.na(x)) NULL else as.numeric(x)

  # This call, as its key was made.
  temp_now <- num(call_temperature(req$temperature, req$info))
  cap_now <- num(req$asked_cap)
  name_now <- if (!is.null(req$schema)) as_chr1(req$schema_name, "result") else NA_character_
  # As given, and as the body of an HTTP request held it (schema_arrays()).
  hash_now <- c(json_sha256(req$schema), json_sha256(schema_arrays(req$schema)))

  # The recorded call, from params_sent and, where it says more, its key.
  temp_rec <- num(st$unsent_temperature) %||% if (is.list(sent)) num(sent$temperature)
  cap_sent <- if (is.list(sent)) num(sent$max_output)
  name_rec <- if (is.list(sent)) as_chr1(sent$schema_name, NA_character_) else NA_character_
  hash_rec <- if (is.list(sent)) as_chr1(sent$schema_hash, NA_character_) else NA_character_
  schema_same <- if (is.list(sent)) identical(name_rec, name_now) && hash_rec %in% hash_now
  tools_now <- vapply(req$tools %||% list(), function(t) as_chr1(t$name, "?"), character(1))
  tools_rec <- as.character(st$tools)
  tools_diff <- !identical(unname(tools_now), unname(tools_rec))
  # A step that offered tools this call does not is not found by any key
  # tried below, and one that offered none is tried without.
  with_tools <- if (length(tools_rec)) req$tools
  cap_rec <- NULL
  cap_known <- FALSE
  if (!is.na(st$key) && (isTRUE(schema_same) || (is.list(sent) && is.na(hash_rec)))) {
    sc <- if (isTRUE(schema_same)) req$schema
    for (e in unique(list(st$effort, NULL))) for (t in unique(list(temp_now, temp_rec, NULL)))
      for (cap in unique(list(cap_now, cap_sent, NULL))) {
        if (cap_known) next
        k <- replay_key(st$prompt, st$model, e, temperature = t, max_output = cap,
                        schema = sc, schema_name = if (!is.null(sc)) name_now else "result",
                        tools = with_tools, extra = req$extra)
        if (identical(k, st$key)) {
          temp_rec <- t
          cap_rec <- cap
          cap_known <- TRUE
        }
      }
  }
  if (!is.list(sent) && !cap_known) return(paste0(intro, advice))

  fmt_temp <- function(t) sprintf("temperature %s", if (is.null(t)) "none" else format(t))
  fmt_cap <- function(cap) if (is.null(cap)) "no output cap" else sprintf("output cap %s", format(cap))
  fmt_schema <- function(name, other_body = FALSE) {
    if (is.na(name)) "no schema"
    else sprintf("schema '%s'%s", name, if (other_body) " with another body" else "")
  }
  rec_cap <- if (cap_known) fmt_cap(cap_rec)
             else if (is.null(cap_sent)) "an output cap it did not record"
             else sprintf("an output cap it sent as %s once held to the model's limit", format(cap_sent))
  fmt_tools <- function(nms) {
    if (!has_tools) ""
    else if (!length(nms)) ", with no tools"
    else sprintf(", with the tools %s", paste(sprintf("'%s'", nms), collapse = ", "))
  }
  rec <- sprintf("%s, %s and %s%s", fmt_temp(temp_rec), rec_cap,
                 if (is.list(sent)) fmt_schema(name_rec) else "the schema this call has",
                 fmt_tools(tools_rec))
  now <- sprintf("%s, %s and %s%s", fmt_temp(temp_now), fmt_cap(cap_now),
                 fmt_schema(name_now, identical(name_rec, name_now) && !hash_rec %in% hash_now),
                 fmt_tools(tools_now))

  temp_diff <- !identical(temp_rec, temp_now)
  schema_diff <- is.list(sent) && !isTRUE(schema_same)
  # Without the recorded cap, the one it was sent with is compared to the one
  # this call would be sent with.
  cap_sent_now <- num(reasoning_output_cap(req$max_output, req$info, request_window_tokens(req)))
  cap_same <- !is.null(cap_sent) && cap_sent %in% c(num(req$max_output), cap_sent_now)
  defs_diff <- !cap_known && !tools_diff && length(tools_now) > 0L && cap_same &&
    !temp_diff && !schema_diff
  # The step keeps a hash of its extra body fields, for an HTTP client.
  extra_rec <- if (is.list(sent)) as_chr1(sent$extra_body_hash, NA_character_) else NA_character_
  extra_diff <- !cap_known && cap_same && !temp_diff && !schema_diff && !tools_diff &&
    !defs_diff && !identical(extra_rec, replay_extra_hash(req$extra, sorted = FALSE))
  cap_diff <- if (cap_known) !identical(cap_rec, cap_now)
              else if (tools_diff) !is.null(cap_sent) && !cap_same
              else !temp_diff && !schema_diff && !defs_diff && !extra_diff
  # Two asked caps can be sent as one: held to the most this prompt leaves room
  # for, or raised for a reasoning model. The cap can then differ unseen.
  cap_hidden <- defs_diff &&
    (cap_sent >= call_cap(NULL, req$info, request_window_tokens(req)) ||
       cap_sent_now > num(req$max_output))
  causes <- c(if (temp_diff) "the temperature", if (cap_diff) "the output cap asked for",
              if (schema_diff) "the JSON schema", if (tools_diff) "the tools offered",
              if (extra_diff) "the fields passed in `...`",
              if (defs_diff) paste0(
                if (cap_hidden) sprintf("the output cap asked for (both are sent as %s) or in ",
                                        format(cap_sent, scientific = FALSE)),
                "the descriptions or parameters of the tools offered"))
  paste0(intro, sprintf(" The recorded call asked for %s; this call asks for %s.", rec, now),
         if (length(causes)) sprintf(" They differ in %s.", paste(causes, collapse = " and ")),
         advice)
}

#' Why a prompt the replay asked for may be missing from the recording, for the
#' gr_replay_miss message: the two causes a replay can see for itself, or the
#' usual suspects when neither applies.
#' @noRd
replay_miss_causes <- function(client) {
  idx <- client$.idx
  why <- character(0)
  if (is.environment(idx) && isTRUE(idx$embed_degraded)) {
    why <- c(why, paste0(
      "this replay could not reproduce the recording's embeddings (see the ",
      "gr_replay_no_embeddings warning), so its semantic cuts or chunk ranking can differ from ",
      "the recording's and send prompts the recording does not hold. A run that embeds replays ",
      "exactly only when it was recorded, and is replayed, with the same deterministic embedder, ",
      "such as hr_options(embedder = 'lexical')"))
  }
  stop <- as_chr1(client[[".recorded_stop", exact = TRUE]], NA_character_)
  if (!is.na(stop)) {
    what <- switch(stop, calls = "call cap (max_calls)", cost = "spending limit (max_cost_usd)",
                   "limits")
    why <- c(why, sprintf(paste0(
      "the recorded run was cut short by its %s after %d recorded call(s), so a replay under a ",
      "higher limit, or none, asks for calls the recording never made. Replay it under the ",
      "limits it was recorded with"), what, as_int1(client$n_recorded, 0L)))
  }
  if (!length(why)) return(" (a different document, question, recipe or segmenter).")
  paste0(": ", paste(why, collapse = "; and "), ".")
}
