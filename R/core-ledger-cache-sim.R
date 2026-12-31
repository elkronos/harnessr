# core-ledger-cache-sim.R: what prompt caching would have cost a recorded run.
#
# A trace keeps every request's prompt, its time and the tokens the provider
# reported, cached ones among them. hr_trace_requests() lays those out in
# order; hr_cache_sim() replays them against a prefix cache with a time to
# live and a minimum length, as a provider that caches marked prefixes does,
# and prices each request; hr_cache_sim_check() puts the simulation beside
# what the provider reported, so the simulator can be judged before its
# figures are used. Nothing here calls a model.

#' The requests a trace recorded, in order
#'
#' One row per model request whose prompt the trace kept: the prompt itself,
#' when it was sent and how long it took, and the tokens the provider
#' reported. Embedding requests, local steps and steps without a stored
#' prompt (as in a store with `content = "none"`) are left out.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()].
#' @return A data frame with one row per request, in the order recorded:
#'   `step`, `label`, `model`, `at_s` (seconds from the start of the first
#'   request, `NA` when the trace kept no start time), `seconds` (how long
#'   it took), `tokens_in` (the input the provider reported, its cached
#'   part included), `tokens_out`, `cached_in` and `cache_write` (`NA` when
#'   not reported), `ok` (`FALSE` for a request that failed), `cached` (`TRUE`
#'   for one answered by [hr_cache()] or a replay, which cost nothing), and
#'   the list columns `prompt` (the messages, as [hr_call()] takes them) and
#'   `tools` (the names of the tools offered).
#' @seealso [hr_cache_sim()], [hr_cache_sim_check()],
#'   `vignette("observe")`, section "What did it cost?"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' cl <- hr_mock_client("ok")
#' invisible(hr_call(cl, "First question.", trace = tr, label = "q1"))
#' invisible(hr_call(cl, "Second question.", trace = tr, label = "q2"))
#' hr_trace_requests(tr)[, c("step", "label", "tokens_in", "tokens_out")]
hr_trace_requests <- function(trace) {
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace().", class = "gr_bad_setting")
  }
  steps <- Filter(function(s) {
    is.list(s) && is.list(s[["prompt", exact = TRUE]]) && length(s$prompt) &&
      is.null(s[["kind", exact = TRUE]])
  }, trace$steps %||% list())
  int_na <- function(v) {
    v <- suppressWarnings(as.numeric(v %||% NA))
    if (length(v) != 1L || is.na(v)) NA_real_ else v
  }
  started <- vapply(steps, function(s) {
    t <- as_chr1(s[["started_utc", exact = TRUE]], NA_character_)
    if (is.na(t)) return(NA_real_)
    as.numeric(as.POSIXct(t, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC"))
  }, numeric(1))
  t0 <- if (any(!is.na(started))) min(started, na.rm = TRUE) else NA_real_
  out <- data.frame(
    step = vapply(steps, function(s) as_int1(s$step, NA_integer_), integer(1)),
    label = vapply(steps, function(s) as_chr1(s$label, NA_character_), character(1)),
    model = vapply(steps, function(s) as_chr1(s$model, NA_character_), character(1)),
    at_s = round(started - t0, 3),
    seconds = vapply(steps, function(s) int_na(s$seconds), numeric(1)),
    tokens_in = vapply(steps, function(s) int_na(s$tokens$input), numeric(1)),
    tokens_out = vapply(steps, function(s) int_na(s$tokens$output), numeric(1)),
    cached_in = vapply(steps, function(s) int_na(s$tokens$cached_input), numeric(1)),
    cache_write = vapply(steps, function(s) int_na(s$tokens$cache_write), numeric(1)),
    ok = vapply(steps, function(s) isTRUE(s[["ok", exact = TRUE]]), logical(1)),
    cached = vapply(steps, function(s) isTRUE(s[["cached", exact = TRUE]]), logical(1)),
    stringsAsFactors = FALSE)
  out$prompt <- lapply(steps, function(s) s$prompt)
  out$tools <- lapply(steps, function(s) as.character(unlist(s[["tools", exact = TRUE]])))
  rownames(out) <- NULL
  out
}

#' The requests of hr_trace_requests() a provider may have billed: all but a
#' failed one with no tokens, such as one refused with an HTTP 400. Rows made
#' without the columns this reads are all kept.
#' @noRd
cache_sim_billed <- function(requests) {
  if (!all(c("ok", "tokens_in", "tokens_out") %in% names(requests))) return(requests)
  none <- function(v) !is.na(v) & v == 0
  free <- !is.na(requests$ok) & !requests$ok & none(requests$tokens_in) & none(requests$tokens_out)
  requests[!free, , drop = FALSE]
}

#' The breakpoints a cache simulation may place.
#' @noRd
.hr_cache_breakpoints <- c("last_tool", "system", "last_message")

#' The prices of a cache simulation: per million tokens, from a list or a
#' registered model.
#' @noRd
cache_sim_prices <- function(prices) {
  if (is.character(prices) && length(prices) == 1L && !is.na(prices)) {
    info <- hr_model_info(prices)
    prices <- info[c("input_usd", "output_usd", "cached_input_usd", "cache_write_usd")]
  }
  need <- c("input_usd", "output_usd", "cached_input_usd", "cache_write_usd")
  if (!is.list(prices) && !is.numeric(prices)) {
    gr_abort("`prices` must be a model id or a list of per-million prices.",
             class = "gr_bad_setting")
  }
  p <- as.list(prices)
  refuse_repeats(p, "in `prices`")
  miss <- setdiff(need, names(p))
  if (length(miss)) {
    gr_abort(sprintf("`prices` needs %s (US dollars per million tokens).",
                     paste0("`", miss, "`", collapse = ", ")), class = "gr_bad_setting")
  }
  vals <- vapply(need, function(n) suppressWarnings(as.numeric(p[[n]])[1]), numeric(1))
  if (any(!is.na(vals) & vals < 0)) {
    gr_abort("A price in `prices` is negative.", class = "gr_bad_setting")
  }
  vals
}

#' A message as the text a simulation counts: its role, its text, the id it
#' answers and the calls it makes.
#' @noRd
cache_sim_message_text <- function(m) {
  calls <- m[["tool_calls", exact = TRUE]]
  paste0(as_chr1(m$role, "user"), "\n", as_chr1(m$content, ""),
         if (!is.null(m[["tool_call_id", exact = TRUE]])) paste0("\n", m$tool_call_id) else "",
         if (length(calls)) paste0("\n", paste(vapply(calls, function(cl) {
           paste(as_chr1(cl$id, ""), as_chr1(cl$name, ""), as_chr1(cl$arguments, ""))
         }, character(1)), collapse = "\n")) else "")
}

#' The segments of one request in the order a provider renders them: the
#' tools, the system prompt, then each message. Each has its tokens, the
#' running token count to its end and the hash of everything up to its end.
#'
#' The requests of one run share their prefix, so two things are carried
#' from request to request. `prev` is the segments of the request before,
#' for the same model: the leading segments with the same kind and text
#' keep their tokens and hashes. `memo` is an environment of token counts by
#' model and text, so a text is counted once in a simulation, and the texts
#' it does not hold are counted in one call. Neither changes a figure.
#' @noRd
cache_sim_segments <- function(prompt, tools, model, tool_tokens, memo = NULL, prev = NULL) {
  sys <- vapply(prompt, function(m) identical(m$role, "system"), logical(1))
  seg <- list()
  if (length(tools)) {
    seg[[length(seg) + 1L]] <- list(kind = "tools", text = paste(sort(tools), collapse = "\n"),
                                    tokens = as.numeric(tool_tokens))
  }
  if (any(sys)) {
    txt <- paste(vapply(prompt[sys], function(m) as_chr1(m$content, ""), character(1)),
                 collapse = "\n\n")
    seg[[length(seg) + 1L]] <- list(kind = "system", text = txt, tokens = NA_real_)
  }
  for (m in prompt[!sys]) {
    seg[[length(seg) + 1L]] <- list(kind = "message", text = cache_sim_message_text(m),
                                    tokens = NA_real_)
  }
  # The leading segments this request shares with the one before.
  keep <- 0L
  for (i in seq_len(min(length(seg), length(prev)))) {
    if (!identical(prev[[i]]$kind, seg[[i]]$kind) ||
        !identical(prev[[i]]$text, seg[[i]]$text) ||
        !identical(Encoding(prev[[i]]$text), Encoding(seg[[i]]$text))) break
    seg[[i]] <- prev[[i]]
    keep <- i
  }
  # Count the rest: each text once, the ones not yet counted in one call.
  todo <- which(vapply(seg, function(s) is.na(s$tokens), logical(1)))
  if (length(todo)) {
    texts <- vapply(seg[todo], function(s) s$text, character(1))
    if (is.null(memo)) memo <- new.env(parent = emptyenv())
    keys <- vapply(texts, function(t) {
      digest::digest(paste0(as_chr1(model, ""), "\r", t), algo = "sha256", serialize = FALSE)
    }, character(1), USE.NAMES = FALSE)
    miss <- !duplicated(keys) &
      !vapply(keys, exists, logical(1), envir = memo, inherits = FALSE, USE.NAMES = FALSE)
    if (any(miss)) {
      n <- as.numeric(hr_count_tokens(texts[miss], model))
      for (j in seq_along(n)) assign(keys[miss][j], n[j], envir = memo)
    }
    for (j in seq_along(todo)) seg[[todo[j]]]$tokens <- get(keys[j], envir = memo)
  }
  if (keep > 0L) {
    h <- seg[[keep]]$hash
    run <- seg[[keep]]$cum
  } else {
    h <- digest::digest(paste0("model:", as_chr1(model, "")), algo = "sha256", serialize = FALSE)
    run <- 0
  }
  for (i in seq_along(seg)) {
    if (i <= keep) next
    h <- digest::digest(paste0(h, "\r", seg[[i]]$kind, "\r", seg[[i]]$text), algo = "sha256",
                        serialize = FALSE)
    run <- run + seg[[i]]$tokens
    seg[[i]]$hash <- h
    seg[[i]]$cum <- run
  }
  seg
}

#' Start times with the missing ones filled in, so that the requests keep
#' their order: a second after the row before, but not past the next known
#' time, and before the first known time a second apart up to it. With no time
#' known, a second apart from zero.
#' @noRd
cache_sim_times <- function(at) {
  known <- which(!is.na(at))
  if (!length(known)) return(seq_along(at) - 1)
  lead <- seq_len(known[1L] - 1L)
  at[lead] <- at[known[1L]] - (known[1L] - lead)
  for (i in which(is.na(at))) {
    after <- at[known[known > i][1L]]
    at[i] <- at[i - 1L] + 1
    # A next time before the last one is out of order, and holds nothing back.
    if (!is.na(after) && after >= at[i - 1L]) at[i] <- min(at[i], after)
  }
  at
}

#' What prompt caching would have cost a run
#'
#' `hr_cache_sim()` replays recorded requests against a prefix cache, as a
#' provider that caches marked prefixes does, and prices each one. Each
#' request is cut into segments in the order a request is rendered: the
#' tools, the system prompt, then each message. A request writes the cache
#' at its breakpoints: the end of the tools, the end of the system prompt
#' and the end of its last message, as many as `breakpoints` names, when
#' the prefix up to it holds at least `min_prefix` tokens. A later request
#' reads the longest of its own prefixes that an earlier request wrote and
#' that was written or read within `ttl_s` seconds; a read keeps the entry
#' alive. Caches are kept apart by model. Requests are taken in the order of
#' their start times, whatever the order of the rows.
#'
#' A failed request that used no tokens, such as one the provider refused
#' with an HTTP 400, is left out: it was not billed and wrote no cache. A
#' request answered by [hr_cache()] or a replay is simulated as if it had
#' been sent, so a mock or replayed run can be priced. To price only what
#' was sent, drop those rows first: `requests[!requests$cached, ]`. A request
#' with no start time is placed one second after the row before it, or at the
#' next known time when that is sooner.
#'
#' The tokens are counted with [hr_count_tokens()], so they differ from the
#' provider's own counts, and a trace does not keep the tools' definitions,
#' only their names: give `tool_tokens` for their size, or the tools count
#' for nothing. Output tokens are the ones the trace recorded. Check the
#' simulation against what a provider reported with [hr_cache_sim_check()]
#' before using its figures.
#'
#' @param requests A data frame from [hr_trace_requests()].
#' @param prices A model id, whose registered prices are used (see
#'   [hr_model_info()]), or a list with `input_usd`, `output_usd`,
#'   `cached_input_usd` and `cache_write_usd`, in US dollars per million
#'   tokens. A price that is `NA` leaves the cost `NA`.
#' @param ttl_s How long, in seconds, a cache entry lives after it was last
#'   written or read: 300 for a five-minute cache, 3600 for an hour.
#' @param min_prefix The fewest tokens a prefix must hold to be cached.
#' @param breakpoints Where a request writes the cache: any of
#'   `"last_tool"`, `"system"` and `"last_message"`.
#' @param tool_tokens Tokens the tools' definitions take in each request that
#'   offered tools. A trace keeps only their names.
#' @param model The model whose tokenizer counts, or `NULL` for each
#'   request's own.
#' @return A data frame with one row per request simulated: `step`, `at_s`,
#'   `prompt_tokens` (the simulated prompt), `hit_tokens` (read from the
#'   cache), `write_tokens` (written to it), `plain_tokens` (the rest),
#'   `output_tokens` and `usd`. The attribute `summary` is a list with
#'   `requests`, `total_usd`, `hit_share` (hit tokens over prompt tokens) and
#'   the settings used.
#' @seealso [hr_trace_requests()], [hr_cache_sim_check()],
#'   `vignette("observe")`, section "What did it cost?"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' cl <- hr_mock_client("ok")
#' msgs <- list(list(role = "system", content = strrep("You fix bugs. ", 400)),
#'              list(role = "user", content = "Fix the failing test."))
#' invisible(hr_call(cl, msgs, trace = tr, label = "step.1"))
#' msgs <- c(msgs, list(list(role = "assistant", content = "Done."),
#'                      list(role = "user", content = "Check again.")))
#' invisible(hr_call(cl, msgs, trace = tr, label = "step.2"))
#' prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
#'                cache_write_usd = 3.75)
#' sim <- hr_cache_sim(hr_trace_requests(tr), prices)
#' sim[, c("step", "prompt_tokens", "hit_tokens", "write_tokens")]
#' attr(sim, "summary")$hit_share
hr_cache_sim <- function(requests, prices, ttl_s = 300, min_prefix = 1024,
                         breakpoints = c("system", "last_tool", "last_message"),
                         tool_tokens = 0, model = NULL) {
  plain_args()
  need <- c("step", "at_s", "tokens_out", "prompt", "tools", "model")
  if (!is.data.frame(requests) || !all(need %in% names(requests))) {
    gr_abort("`requests` must come from hr_trace_requests().", class = "gr_bad_setting")
  }
  num1 <- function(x, nm) {
    if (!is.numeric(x) || length(x) != 1L || is.na(x) || x < 0) {
      gr_abort(sprintf("`%s` must be one number, 0 or more.", nm), class = "gr_bad_setting")
    }
  }
  num1(ttl_s, "ttl_s")
  num1(min_prefix, "min_prefix")
  num1(tool_tokens, "tool_tokens")
  if (!is.character(breakpoints) || !length(breakpoints) ||
      !all(breakpoints %in% .hr_cache_breakpoints)) {
    gr_abort(sprintf("`breakpoints` must name some of %s.",
                     paste0("\"", .hr_cache_breakpoints, "\"", collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (!is.null(model) && !is_nonblank(model)) {
    gr_abort("`model` must be a model id, or NULL.", class = "gr_bad_setting")
  }
  p <- cache_sim_prices(prices)
  requests <- cache_sim_billed(requests)
  at <- cache_sim_times(as.numeric(requests$at_s))
  # hash -> list(tokens, last): the time the entry was last written or read.
  cache <- new.env(parent = emptyenv())
  rows <- vector("list", nrow(requests))
  # Carried across requests, so a shared prefix is counted and hashed once:
  # the token count of each text, and each model's last segments.
  memo <- new.env(parent = emptyenv())
  last <- list()
  # In time order, as a trace of parallel or folded work is not: a request
  # reads nothing a later one wrote. Rows of one time keep their order.
  for (r in order(at)) {
    mdl <- model %||% as_chr1(requests$model[r], NA_character_)
    mkey <- paste0("m:", as_chr1(mdl, ""))
    seg <- cache_sim_segments(requests$prompt[[r]], requests$tools[[r]], mdl, tool_tokens,
                              memo = memo, prev = last[[mkey]])
    last[mkey] <- list(seg)
    now <- at[r]
    total <- if (length(seg)) seg[[length(seg)]]$cum else 0
    alive <- function(h) {
      e <- get0(h, envir = cache, inherits = FALSE)
      !is.null(e) && now - e$last <= ttl_s
    }
    hit <- 0
    for (i in rev(seq_along(seg))) {
      if (alive(seg[[i]]$hash)) {
        hit <- seg[[i]]$cum
        e <- get(seg[[i]]$hash, envir = cache)
        e$last <- now
        assign(seg[[i]]$hash, e, envir = cache)
        break
      }
    }
    # The breakpoints of this request, as segment positions.
    kinds <- vapply(seg, function(s) s$kind, character(1))
    at_bp <- c(
      if ("last_tool" %in% breakpoints && any(kinds == "tools")) max(which(kinds == "tools")),
      if ("system" %in% breakpoints && any(kinds == "system")) max(which(kinds == "system")),
      if ("last_message" %in% breakpoints && any(kinds == "message")) length(seg))
    written_to <- 0
    for (i in sort(unique(at_bp))) {
      if (seg[[i]]$cum < min_prefix) next
      if (!alive(seg[[i]]$hash)) {
        assign(seg[[i]]$hash, list(tokens = seg[[i]]$cum, last = now), envir = cache)
        written_to <- max(written_to, seg[[i]]$cum)
      }
    }
    write <- max(0, written_to - hit)
    plain <- total - hit - write
    out_tok <- suppressWarnings(as.numeric(requests$tokens_out[r]))
    usd <- (plain * p[["input_usd"]] + hit * p[["cached_input_usd"]] +
              write * p[["cache_write_usd"]] + out_tok * p[["output_usd"]]) / 1e6
    rows[[r]] <- data.frame(step = as_int1(requests$step[r], NA_integer_), at_s = now,
                            prompt_tokens = total, hit_tokens = hit, write_tokens = write,
                            plain_tokens = plain, output_tokens = out_tok, usd = usd)
  }
  out <- if (length(rows)) do.call(rbind, rows) else {
    data.frame(step = integer(0), at_s = numeric(0), prompt_tokens = numeric(0),
               hit_tokens = numeric(0), write_tokens = numeric(0), plain_tokens = numeric(0),
               output_tokens = numeric(0), usd = numeric(0))
  }
  rownames(out) <- NULL
  attr(out, "summary") <- list(
    requests = nrow(out), total_usd = sum(out$usd),
    hit_share = if (sum(out$prompt_tokens) > 0) sum(out$hit_tokens) / sum(out$prompt_tokens)
                else NA_real_,
    ttl_s = ttl_s, min_prefix = min_prefix, breakpoints = breakpoints,
    tool_tokens = tool_tokens, prices = as.list(p))
  out
}

#' A cache simulation beside what the provider reported
#'
#' `hr_cache_sim_check()` runs [hr_cache_sim()] on a trace's requests and
#' sets each request's simulated figures beside the ones the provider
#' reported: prompt tokens, tokens read from the cache and tokens written
#' to it. It sets no tolerance: read the differences, and the totals in the
#' `summary` attribute, to judge whether the simulation can stand in for
#' the provider on these runs.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()].
#' @param prices As in [hr_cache_sim()].
#' @param ... Passed to [hr_cache_sim()], such as `ttl_s` or `tool_tokens`.
#' @return A data frame with one row per request simulated: `step`,
#'   `recorded_prompt` and `simulated_prompt`, `recorded_hit` and
#'   `simulated_hit`, `recorded_write` and `simulated_write` (`NA` where the
#'   provider reported nothing). The attribute `summary` holds the totals of
#'   each column, over the requests where the provider reported them.
#' @seealso [hr_cache_sim()], [hr_trace_requests()],
#'   `vignette("observe")`, section "What did it cost?"
#' @family harness
#' @export
#' @examples
#' tr <- hr_trace()
#' cl <- hr_mock_client(function(messages, params) {
#'   structure(list(ok = TRUE, text = "ok",
#'                  usage = list(input = 1500L, output = 5L, cached_input = 1200L)),
#'             class = "gr_result")
#' })
#' msgs <- list(list(role = "system", content = strrep("You fix bugs. ", 400)),
#'              list(role = "user", content = "Fix it."))
#' invisible(hr_call(cl, msgs, trace = tr, label = "step.1"))
#' invisible(hr_call(cl, c(msgs, list(list(role = "user", content = "Again."))),
#'                   trace = tr, label = "step.2"))
#' prices <- list(input_usd = 3, output_usd = 15, cached_input_usd = 0.3,
#'                cache_write_usd = 3.75)
#' hr_cache_sim_check(tr, prices)
hr_cache_sim_check <- function(trace, prices, ...) {
  plain_args()
  # The same requests hr_cache_sim() keeps, so the two sides line up.
  req <- cache_sim_billed(hr_trace_requests(trace))
  sim <- hr_cache_sim(req, prices, ...)
  out <- data.frame(step = req$step, recorded_prompt = req$tokens_in,
                    simulated_prompt = sim$prompt_tokens, recorded_hit = req$cached_in,
                    simulated_hit = sim$hit_tokens, recorded_write = req$cache_write,
                    simulated_write = sim$write_tokens, stringsAsFactors = FALSE)
  pair <- function(a, b) {
    ok <- !is.na(out[[a]])
    c(recorded = sum(out[[a]][ok]), simulated = sum(out[[b]][ok]), requests = sum(ok))
  }
  attr(out, "summary") <- list(prompt = pair("recorded_prompt", "simulated_prompt"),
                               hit = pair("recorded_hit", "simulated_hit"),
                               write = pair("recorded_write", "simulated_write"))
  out
}
