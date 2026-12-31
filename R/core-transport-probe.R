# core-transport-probe.R: how much of its window a model actually uses.
#
# A model's nominal context window is how much it accepts, not how much it
# reads well; recall of a fact placed deep in a long prompt falls off before
# the window is full, and where it falls off differs by model. Compaction
# triggers are set as a fraction of the window, so they should be a fraction
# of the window that works. hr_probe_window() measures it with a needle in a
# haystack: one fact placed at several depths of filler text of growing
# length, asked for at the end. It calls the model, so it is opt-in, priced
# before it starts, and held to a dollar cap.

#' Measure a model's effective context window
#'
#' Asks the model, at each length in `lengths` (tokens) and each depth in
#' `depths`, to recall an access code placed at that depth of filler text,
#' and finds the longest length up to which every shorter length also
#' recalled at least `threshold` of the codes. That is the effective window.
#' Lengths run shortest first, and the probe stops after the first length
#' that falls short, so a model that degrades early costs little.
#'
#' Each prompt is built to its length as [hr_count_tokens()] counts the text
#' that is sent: never shorter than the length, and at most one filler
#' sentence longer. That count is the `prompt_tokens` column. A provider
#' counts with its own tokenizer, and where it reports the input of a request
#' the figure is kept in `input_tokens`; when it counted fewer tokens than
#' the length, the effective window is that lower figure, so the window
#' reported is never above what the model was shown; the printed result then
#' carries a line naming the provider's count and the length it was counted
#' at, since the figure in its first line is none of the lengths listed.
#' With a tokenizer that
#' counts less than one token per filler sentence no prompt of a set length
#' can be built, and the probe stops with an error of class
#' `hr_probe_unsized`.
#'
#' Before any request, the probe estimates its cost: every length and depth,
#' each prompt priced as the governor prices its request, and a short reply.
#' That is the count of the text that will be sent, with message framing and
#' `hr_options("safety_margin")` on top. Each prompt uses the highest
#' registered rate for ordinary input, cache reads or cache writes.
#' The estimate is the sum, so it is an upper
#' bound and never below what the governor holds any request to; the money
#' spent is usually less. The reply is priced at the output cap a request can
#' be billed up to: 32 tokens, or for a model registered with
#' `reasoning = TRUE` the larger cap such a request is sent with
#' (`hr_options("reasoning_floor")`, 2048 unless set, within the model's
#' output limit), which is also what the governor counts. A model with no
#' price is refused (class
#' `hr_probe_unpriced`), and so is an estimate above `max_usd`, less any
#' session `reserve_usd` (class
#' `hr_probe_over_budget`, with the estimate in the message). Every request
#' is also held to `max_usd` by a governor. A request that fails (a refused
#' key, a bad request) stops the probe with an error of class
#' `hr_probe_failed`, since a failure says nothing about recall.
#'
#' The estimate is not a promise: a provider that counts more tokens than
#' the local tokenizer can still bring a request up against `max_usd`. The
#' governor then refuses that request (the `hr_budget_refused` condition is
#' signalled, as [hr_call()] signals it) and the probe ends there and
#' returns what it measured. A refusal says nothing about recall, so the
#' length it interrupted is not scored: `stop_reason` is `"budget"`,
#' `refused_at` is that length, `stopped_at` stays `NA`, and the effective
#' window is the longest length that ran in full, a lower bound.
#'
#' The governor is made with [hr_governor()], so besides `max_usd` it holds
#' the limits set for the session with [hr_options()]: `allowed_models`,
#' `max_tokens_total`, `max_output_tokens`, `reserve_calls` and
#' `reserve_usd`. When one of those refuses a request the probe ends in the
#' same way, with `stop_reason` `"limit"` in place of `"budget"`:
#' `refused_by` names the limit as the governor names it (`"model"`,
#' `"tokens"`, `"output"`, `"calls"`), `refusal` holds the governor's
#' message, and the printed result gives both and does not advise raising
#' `max_usd`, which was not the cause. A session `reserve_usd` is held back
#' from `max_usd`; a refusal it causes is a spending refusal, `"budget"`.
#'
#' With `register = TRUE` the effective window is stored in the model's
#' registry entry ([hr_register_model()] with `effective_window`), where
#' [hr_model_info()] and [hr_models()] report it for this session. Save
#' it in a models file ([hr_load_models()]) to keep it. The entry is the one
#' the model's limits and prices were read from: for a gateway's spelling of
#' a registered model (`"openrouter/my-model"` with `"my-model"` registered)
#' that is the entry of the bare id, and for an alias the entry of the model
#' it names. `registered_as` in the result is the id of that entry, and the
#' printed result names it when it is not `model`. A model with no entry
#' that can take the figure is refused before any request (class
#' `gr_bad_setting`). Should storing fail after the requests, the probe warns
#' (class `hr_probe_not_registered`) and still returns what it measured.
#'
#' @param client The client to ask.
#' @param model The model, which must be in the registry with prices.
#' @param max_usd The most the probe may spend, in US dollars. Required.
#' @param lengths Prompt lengths in tokens; by default 8k, 16k, 32k, 64k and
#'   128k, those that fit the model's window with room for the reply. Lengths
#'   you give that do not fit are left out with a warning of class
#'   `hr_probe_lengths_skipped` that names them.
#' @param depths Where the fact goes, as shares of the prompt.
#' @param threshold The share of depths a length must recall to count.
#' @param register Whether to store the result in the model's entry.
#' @param x An `hr_window_probe`.
#' @param ... Ignored.
#' @return An object of class `hr_window_probe`, a list with `model`,
#'   `context_window` (nominal), `effective_window` (`NA` when the shortest
#'   length already fell short, or when a limit refused a request
#'   before any length ran in full; when no length fell short, the longest
#'   one that ran in full, a lower bound; lowered to the provider's own count
#'   of those prompts when that is smaller), `results` (one row per request:
#'   `length`, `depth`, `correct` (`NA` for a request a limit
#'   refused), `prompt_tokens`, the count of the text sent,
#'   `input_tokens`, the provider's count or `NA` when it reported none, and
#'   `ok`), `estimate_usd`,
#'   `spent_usd`, `stopped_at` (the first length that fell short, or
#'   `NA`), `stop_reason` (`"recall"` when a length fell short, `"budget"`
#'   when the spending limit refused a request, `"limit"` when another
#'   limit of the governor did, `"complete"` when every length that fits the model's window ran),
#'   `refused_at` (the length at which a limit refused a request, or `NA`),
#'   `refused_by` (the limit that refused it, as the governor names it:
#'   `"cost"` for the spending limit, or `"model"`, `"tokens"`, `"output"`,
#'   `"calls"`; `NA` when no request was refused), `refusal` (the
#'   governor's message for that request, or `NA`) and `registered_as` (the
#'   id of the registry entry the effective window was stored in, or `NA`
#'   when it was not stored).
#' @seealso [hr_model_info()], [hr_register_model()],
#'   `vignette("models")`, section "The window a model uses: `hr_probe_window()`"
#' @family cost and token functions
#' @export
#' @examples
#' hr_register_model("probe-demo", context_window = 64000, max_output = 1000,
#'                   input_usd = 1, output_usd = 2)
#' # A stand-in model that reads only the first 20,000 characters.
#' cl <- hr_mock_client(function(messages, params) {
#'   seen <- substr(messages[[1]]$content, 1, 20000)
#'   q <- regmatches(seen, regexpr("vault [0-9]+ is [A-Z]{4}-[0-9]{4}", seen))
#'   if (length(q)) sub(".* is ", "", q) else "I do not know."
#' })
#' p <- hr_probe_window(cl, "probe-demo", max_usd = 1, lengths = c(2000, 4000, 8000, 16000))
#' p
hr_probe_window <- function(client, model, max_usd, lengths = NULL, depths = c(0.1, 0.5, 0.9),
                            threshold = 1, register = FALSE) {
  plain_args()
  if (!is.character(model) || length(model) != 1L || is.na(model) || !nzchar(model)) {
    gr_abort("`model` must be one model id.", class = "gr_bad_setting")
  }
  if (missing(max_usd) || !is.numeric(max_usd) || length(max_usd) != 1L || is.na(max_usd) ||
      max_usd <= 0) {
    gr_abort("`max_usd` must be one positive number: the probe calls the model.",
             class = "gr_bad_setting")
  }
  if (!is.numeric(depths) || !length(depths) || anyNA(depths) || any(depths < 0 | depths > 1)) {
    gr_abort("`depths` must be shares between 0 and 1.", class = "gr_bad_setting")
  }
  if (!is.numeric(threshold) || length(threshold) != 1L || is.na(threshold) || threshold <= 0 ||
      threshold > 1) {
    gr_abort("`threshold` must be one share in (0, 1].", class = "gr_bad_setting")
  }
  info <- hr_model_info(model)
  window <- as_int1(info$context_window)
  reply <- 32L
  room <- window - reply - 200L
  asked <- !is.null(lengths)
  if (!asked) lengths <- c(8000, 16000, 32000, 64000, 128000)
  if (!is.numeric(lengths) || !length(lengths) || anyNA(lengths) || any(lengths < 200)) {
    gr_abort("`lengths` must be token counts of 200 or more.", class = "gr_bad_setting")
  }
  # Made integers once the long ones are out, and held at the largest integer
  # in a window longer still: one past the integer range would become NA and
  # go missing.
  lengths <- sort(unique(trunc(lengths)))
  long <- lengths[lengths > room]
  lengths <- unique(as.integer(pmin(lengths[lengths <= room], .Machine$integer.max)))
  if (!length(lengths)) {
    gr_abort("No length fits the model's window with room for the reply.",
             class = "gr_bad_setting")
  }
  if (asked && length(long)) {
    plain <- function(x) paste(format(x, scientific = FALSE, trim = TRUE), collapse = ", ")
    gr_warn(sprintf(paste0("Not probed, because they do not fit the %s-token window of '%s' with room ",
                           "for the reply: %s tokens."), plain(window), model, plain(long)),
            class = "hr_probe_lengths_skipped")
  }
  # The estimate is made twice. First from the lengths alone, which costs
  # nothing and is never above the second: it refuses an unpriced model and a
  # plainly unaffordable probe before any prompt is built. Then from the
  # prompts themselves, each at the count of the text that will be sent: a
  # prompt may run up to one filler sentence past its length, which at short
  # lengths is more than the margin, and an estimate below what is sent let
  # the governor refuse a request that the estimate had allowed.
  # The reply is priced at the cap a request can be billed up to. A
  # reasoning model is sent, and the governor counts, a raised cap
  # (reasoning_output_cap()); priced at `reply` the estimate let through a
  # probe the governor then refused part-way. The cap is taken with no
  # prompt, its largest, so the estimate is never below what any one request
  # is held to, and is the same in both estimates.
  out_cap <- max(reply, as_num1(reasoning_output_cap(reply, info, 0), reply))
  # Each prompt is priced as the governor prices its request, with the same
  # two functions: the prompt count with message framing and `safety_margin`
  # on top (governor_input_tokens()), at the dearest rate a prompt token is
  # charged at, including any higher cache read or write rate
  # (worst_case_usd()). The sum is then never below what the governor holds
  # the last request to. Priced at the input rate with a margin of its own,
  # the estimate let through a probe that the governor refused part-way,
  # after the money for the shorter lengths was spent.
  priced <- function(tokens) {
    sum(vapply(tokens, function(n) {
      req <- list(model = model, params = list(prompt_tokens = n),
                  messages = list(list(role = "user", content = "")))
      worst_case_usd(model, governor_input_tokens(client, req), out_cap,
                     messages_may_write_cache(client))
    }, numeric(1)))
  }
  gov <- NULL
  hold <- 0
  over_budget <- function(est) {
    kept <- if (hold > 0) {
      sprintf(" less the %s that `reserve_usd` keeps back", exp_usd_text(hold))
    } else ""
    gr_abort(sprintf(paste0("The probe could cost up to %s US dollars at these lengths, above ",
                            "`max_usd` (%s)%s. Raise `max_usd` or give fewer or shorter ",
                            "`lengths`."), exp_usd_text(signif(est, 3)), exp_usd_text(max_usd), kept),
             class = "hr_probe_over_budget")
  }
  est <- priced(rep(lengths, each = length(depths)))
  if (is.na(est)) {
    gr_abort(sprintf("Model '%s' has no price, so the probe cannot be held to `max_usd`. Register its prices with hr_register_model().",
                     model), class = "hr_probe_unpriced")
  }
  # The governor the requests will be checked by, made before the estimate is
  # compared: a session `reserve_usd` is held back from `max_usd`, so the
  # probe has that much less to spend. The billionth of a dollar is the slack
  # the governor's own comparison has.
  gov <- hr_governor(max_cost_usd = max_usd, max_calls = length(lengths) * length(depths) + 1L)
  gov <- governor_set_by(gov, c(max_cost_usd = "`max_usd` of hr_probe_window()"))
  hold <- governor_hold(gov, "reserve_usd", max_usd)
  if (est > max_usd - hold + 1e-9) over_budget(est)
  # Where the result will be stored is settled before anything is spent: a
  # probe that paid for every request and then could not store its figure
  # stopped at the last line and returned nothing.
  entry_id <- if (isTRUE(register)) probe_entry_id(model, info) else NA_character_
  if (isTRUE(register) && is.na(entry_id)) {
    gr_abort(sprintf(paste0("Model '%s' has no registry entry to store the effective window in. ",
                            "Register it with hr_register_model(), or probe with ",
                            "`register = FALSE`."), model), class = "gr_bad_setting")
  }
  filler <- probe_filler(model)
  prompts <- list()
  k <- 0L
  for (len in lengths) {
    for (d in depths) {
      k <- k + 1L
      code <- sprintf("%s-%04d", paste(LETTERS[(k * c(7, 11, 13, 17)) %% 26 + 1L], collapse = ""),
                      (k * 7919L) %% 10000L)
      prompts[[k]] <- c(probe_prompt(filler, len, d, 100L + k, code, model), list(code = code))
    }
  }
  est <- priced(vapply(prompts, function(p) as.numeric(p$tokens), numeric(1)))
  if (est > max_usd - hold + 1e-9) over_budget(est)
  tr <- hr_trace(run_id = paste0("window-probe-", model), purpose = "effective window probe",
                 governor = gov)
  rows <- list()
  passed <- integer(0)
  stopped_at <- NA_integer_
  refused_at <- NA_integer_
  refused_by <- NA_character_
  refusal <- NA_character_
  for (i in seq_along(lengths)) {
    len <- lengths[[i]]
    hits <- logical(0)
    for (j in seq_along(depths)) {
      d <- depths[[j]]
      k <- (i - 1L) * length(depths) + j
      prompt <- prompts[[k]]
      code <- prompt$code
      # A refusal by the governor is signalled as a plain condition, not a
      # warning, and comes back in the result (`refused`), which is read
      # below; it is left to pass to a caller's own handler.
      res <- suppressWarnings(
        hr_call(client, list(list(role = "user", content = prompt$text)), model = model,
                max_output = reply, trace = tr, label = "window probe"))
      ok <- isTRUE(res$ok)
      if (!ok && !isTRUE(res$refused)) {
        gr_abort(sprintf(paste0("A probe request failed, so recall cannot be measured: %s. ",
                                "Spent %s US dollars so far."),
                         substr(res$error %||% "no reply", 1L, 300L),
                         exp_usd_text(round(tr$spent_usd %||% 0, 4))), class = "hr_probe_failed")
      }
      # A refused request was never answered, so it is neither a hit nor a
      # miss: its row says `NA`, and the length it interrupted is not scored.
      refused <- !ok && isTRUE(res$refused)
      hit <- if (refused) NA else ok && grepl(code, res$text %||% "", fixed = TRUE)
      rows[[length(rows) + 1L]] <- data.frame(length = len, depth = d, correct = hit,
                                              prompt_tokens = prompt$tokens,
                                              input_tokens = probe_reported_input(res), ok = ok)
      if (refused) {
        refused_at <- len
        # Which limit refused, as the governor names it. The governor holds
        # the session's limits as well as `max_usd`, so a refusal is not
        # always the spending limit. One that names no limit is not put down
        # to the spending limit: "unknown" is reported as a run limit.
        refused_by <- as_chr1(res$refusal$limit, as_chr1(tr$stop_reason, "unknown"))
        refusal <- as_chr1(res$error, NA_character_)
        break
      }
      hits <- c(hits, hit)
    }
    if (!is.na(refused_at)) break
    if (length(hits) == length(depths) && mean(hits) >= threshold) {
      passed <- c(passed, len)
    } else {
      stopped_at <- len
      break
    }
  }
  results <- do.call(rbind, rows)
  eff <- if (length(passed)) max(passed) else NA_integer_
  if (!is.na(eff)) {
    # The provider's own count of the prompts at that length, when it gave
    # one and it is lower: the window is what was read, not what was meant.
    told <- results$input_tokens[results$length == eff]
    told <- told[!is.na(told) & told > 0L]
    if (length(told)) eff <- min(eff, min(told))
  }
  registered_as <- NA_character_
  if (isTRUE(register) && !is.na(eff)) {
    # The requests are paid for by now, so a registry that will not take the
    # figure is a warning: the measurement is still returned.
    stored <- tryCatch({
      hr_register_model(entry_id, effective_window = eff)
      TRUE
    }, error = function(e) {
      gr_warn(sprintf(paste0("The effective window of '%s' (%s tokens) was measured but not ",
                             "stored in the registry: %s"), model, format(eff),
                      conditionMessage(e)), class = "hr_probe_not_registered")
      FALSE
    })
    if (stored) registered_as <- entry_id
  }
  structure(list(model = model, context_window = window, effective_window = eff,
                 results = results, estimate_usd = est,
                 spent_usd = tr$spent_usd %||% 0, stopped_at = stopped_at,
                 stop_reason = if (!is.na(refused_at)) {
                   if (identical(refused_by, "cost")) "budget" else "limit"
                 } else if (!is.na(stopped_at)) "recall" else "complete",
                 refused_at = refused_at, refused_by = refused_by, refusal = refusal,
                 registered_as = registered_as),
            class = "hr_window_probe")
}

#' @rdname hr_probe_window
#' @export
print.hr_window_probe <- function(x, ...) {
  window <- format(x$context_window, big.mark = ",", decimal.mark = ".")
  # An object made before `stop_reason` and `refused_at` existed has neither.
  refused_at <- as_int1(x[["refused_at", exact = TRUE]], NA_integer_)
  by_budget <- identical(x[["stop_reason", exact = TRUE]], "budget")
  # A limit of the governor other than the spending limit: also not recall.
  by_other <- identical(x[["stop_reason", exact = TRUE]], "limit")
  by_limit <- by_budget || by_other
  which_limit <- if (by_other) "a run limit" else "the spending limit"
  if (is.na(x$effective_window) && by_limit) {
    # No length ran in full, and none fell short: nothing was measured.
    cat(sprintf(paste0("<hr_window_probe> %s: effective window not measured, %s ",
                       "stopped the probe before a length ran in full (context window ",
                       "%s tokens)\n"), x$model, which_limit, window))
  } else if (is.na(x$effective_window)) {
    # The shortest length probed, not the context window: "below the
    # shortest length of 32,000 tokens" read as if 32,000 had been probed.
    shortest <- suppressWarnings(min(as.numeric(x$results$length), na.rm = TRUE))
    shortest <- if (is.finite(shortest)) shortest else as_num1(x$stopped_at, NA_real_)
    cat(sprintf(paste0("<hr_window_probe> %s: effective window below the shortest length ",
                       "probed, %s tokens (context window %s tokens)\n"), x$model,
                format(shortest, big.mark = ",", decimal.mark = "."), window))
  } else {
    cat(sprintf("<hr_window_probe> %s: effective window %s of %s tokens\n", x$model,
                paste0(if (is.na(x$stopped_at)) "at least " else "",
                       format(x$effective_window, big.mark = ",", decimal.mark = ".")),
                window))
  }
  for (len in sort(unique(x$results$length))) {
    correct <- x$results$correct[x$results$length == len]
    label <- format(len, big.mark = ",", decimal.mark = ".")
    if (anyNA(correct)) {
      # A length a limit interrupted has no recall figure: a share of the
      # requests that were answered would read as a measurement.
      cat(sprintf("  %8s tokens  not scored (%d answered before the %s)\n", label,
                  sum(!is.na(correct)), if (by_other) "limit" else "spending limit"))
    } else {
      cat(sprintf("  %8s tokens  %3.0f%% recalled\n", label, 100 * mean(correct)))
    }
  }
  # A header figure that is none of the lengths listed needs its reason: the
  # provider counted the prompts of the longest length recalled as fewer
  # tokens than that length, and the window is what was read.
  if (!is.na(x$effective_window) && !x$effective_window %in% x$results$length) {
    held <- unique(x$results$length)
    if (!is.na(x$stopped_at)) held <- held[held < x$stopped_at]
    if (!is.na(refused_at)) held <- held[held < refused_at]
    if (length(held)) {
      cat(sprintf(paste0("  The provider counted %s tokens at the %s length, so the effective ",
                         "window is the lower figure.\n"),
                  format(x$effective_window, big.mark = ",", decimal.mark = "."),
                  format(max(held), big.mark = ",", decimal.mark = ".")))
    }
  }
  if (by_budget) {
    cat(sprintf(paste0("  The spending limit (`max_usd`) refused a request%s, so the probe ",
                       "stopped there; that is not a recall failure. Raise `max_usd` to probe ",
                       "further.\n"),
                if (is.na(refused_at)) "" else sprintf(" at the %s length",
                                                       format(refused_at, big.mark = ",", decimal.mark = "."))))
  }
  if (by_other) {
    # The governor's own message says which limit and how to change it;
    # raising `max_usd` would not help, so it is not advised.
    by <- as_chr1(x[["refused_by", exact = TRUE]], "unknown")
    why <- as_chr1(x[["refusal", exact = TRUE]], "")
    cat(sprintf(paste0("  A run limit (%s) refused a request%s, so the probe stopped there; ",
                       "that is not a recall failure%s\n"), by,
                if (is.na(refused_at)) "" else sprintf(" at the %s length",
                                                       format(refused_at, big.mark = ",", decimal.mark = ".")),
                if (nzchar(why)) paste0(": ", substr(why, 1L, 300L)) else "."))
  }
  # Stored under another id than the one probed: a gateway's spelling or an
  # alias, whose entry is that of the model behind it.
  stored_as <- as_chr1(x[["registered_as", exact = TRUE]], NA_character_)
  if (!is.na(stored_as) && !identical(stored_as, x$model)) {
    cat(sprintf("  Stored as the effective window of '%s', the entry this model uses.\n",
                stored_as))
  }
  cat(sprintf("  Spent %s US dollars (estimate %s).\n", exp_usd_text(round(x$spent_usd, 4), decimal.mark = "."),
              exp_usd_text(signif(x$estimate_usd, 3), decimal.mark = ".")))
  invisible(x)
}

#' The id of the registry entry a probe of `model` can store its figure in,
#' or `NA` when there is none.
#'
#' hr_register_model() changes one field only of an id that has an entry of
#' its own, registered or built in. hr_model_info() also finds a model
#' through its id without a gateway's prefix and through an alias, and such
#' an id has no entry of its own: its figure belongs in the entry the lookup
#' used, which is where hr_model_info() reads it back for that id. A new
#' entry is not made under the id as given, since that would copy the bare
#' id's prices to a gateway's id and mark them as confirmed.
#' @noRd
probe_entry_id <- function(model, info) {
  own <- function(id) !is.null(hr_state$models[[id]]) || !is.null(hr_state$seed_models[[id]])
  id <- as_chr1(info$lookup_id, model)
  if (own(id)) return(id)
  alias <- as_chr1(.gr_aliases[[id]], NA_character_)
  if (!is.na(alias) && own(alias)) return(alias)
  NA_character_
}

#' The provider's own count of a probe request's input, or `NA` when the
#' figure was counted or estimated here (a mock, or a provider that reports
#' no usage), which says nothing the prompt's own count does not.
#' @noRd
probe_reported_input <- function(res) {
  u <- res$usage
  if (!isTRUE(res$ok) || !is.list(u) || !identical(u$provenance, "reported")) return(NA_integer_)
  as_int1(u$input, NA_integer_)
}

#' Filler sentences for the haystack: plain, varied and free of codes, so
#' the needle is the only thing to find. The same every time.
#' @noRd
probe_filler <- function(model) {
  subjects <- c("The river", "A small town", "The old library", "Each spring the valley",
                "The harbour", "A long road", "The market square", "The northern forest")
  verbs <- c("changes slowly", "is quiet in the morning", "fills with visitors",
             "looks different after rain", "has stood for many years", "is known for its bread",
             "turns gold in autumn", "keeps its own small customs")
  tails <- c("and people walk there often.", "though few remember why.",
             "as the guide books say.", "which surprises newcomers.",
             "and the light there is soft.", "when the wind comes from the west.")
  out <- character(0)
  for (i in seq_len(384L)) {
    out <- c(out, paste(subjects[(i %% 8L) + 1L], verbs[((i * 3L) %% 8L) + 1L],
                        tails[((i * 5L) %% 6L) + 1L]))
  }
  out
}

#' A prompt of `len` tokens with the fact at share `depth`.
#'
#' The length is the count of the text that is sent, by [hr_count_tokens()]:
#' the shortest run of filler sentences whose prompt (filler, fact and
#' question joined) counts `len` tokens or more, so the prompt is never
#' shorter than its label and at most one sentence longer. Sentences are not
#' counted one by one and added up: a count of one sentence carries a
#' per-message allowance that does not recur when the sentences are joined,
#' and a prompt sized that way came out about a fifth short. `tokens` is the
#' count of the text returned.
#' @noRd
probe_prompt <- function(filler, len, depth, vault, code, model) {
  needle <- sprintf("The access code for vault %d is %s.", vault, code)
  question <- sprintf(paste0("\n\nWhat is the access code for vault %d? Reply with the code ",
                             "only."), vault)
  build <- function(n) {
    body <- rep_len(filler, n)
    at <- max(1L, min(n, as.integer(round(depth * n))))
    paste0(paste(append(body, needle, after = at), collapse = " "), question)
  }
  count <- function(text) {
    as.numeric(suppressWarnings(hr_count_tokens(text, model = model)))
  }
  unsized <- function() {
    gr_abort(paste0("The tokenizer in use counts less than one token per filler sentence, so a ",
                    "probe prompt of a set length cannot be built. Set a tokenizer that counts ",
                    "text with hr_set_tokenizer()."), class = "hr_probe_unsized")
  }
  per <- count(paste(filler, collapse = " ")) / length(filler)
  if (length(per) != 1L || !is.finite(per) || per < 1) unsized()
  enough <- function(n) n > 0L && count(build(n)) >= len
  # Bracket the answer around a first guess, then halve the bracket: `lo`
  # sentences fall short of `len` and `hi` sentences reach it.
  guess <- max(1L, as.integer(round((len - count(build(0L))) / per)))
  most <- 2L * as.integer(len) + 16L
  lo <- hi <- guess
  step <- 1L
  if (enough(guess)) {
    while (lo > 0L) {
      lo <- max(0L, lo - step)
      if (!enough(lo)) break
      hi <- lo
      step <- step * 2L
    }
  } else {
    repeat {
      hi <- hi + step
      if (hi > most) unsized()
      if (enough(hi)) break
      lo <- hi
      step <- step * 2L
    }
  }
  while (hi - lo > 1L) {
    mid <- (lo + hi) %/% 2L
    if (enough(mid)) hi <- mid else lo <- mid
  }
  text <- build(hi)
  list(text = text, tokens = as.integer(round(count(text))))
}
