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
#' Before any request, the probe estimates its cost (every length and depth,
#' the prompt at its full length and a short reply) with
#' [hr_estimate_cost()]. A model with no price is refused (class
#' `hr_probe_unpriced`), and so is an estimate above `max_usd` (class
#' `hr_probe_over_budget`, with the estimate in the message). Every request
#' is also held to `max_usd` by a governor. A request that fails (a refused
#' key, a bad request) stops the probe with an error of class
#' `hr_probe_failed`, since a failure says nothing about recall.
#'
#' With `register = TRUE` the effective window is stored in the model's
#' registry entry ([hr_register_model()] with `effective_window`), where
#' [hr_model_info()] and [hr_models()] report it for this session. Save
#' it in a models file ([hr_load_models()]) to keep it.
#'
#' @param client The client to ask.
#' @param model The model, which must be in the registry with prices.
#' @param max_usd The most the probe may spend, in US dollars. Required.
#' @param lengths Prompt lengths in tokens; by default 8k, 16k, 32k, 64k and
#'   128k, those that fit the model's window with room for the reply.
#' @param depths Where the fact goes, as shares of the prompt.
#' @param threshold The share of depths a length must recall to count.
#' @param register Whether to store the result in the model's entry.
#' @param x An `hr_window_probe`.
#' @param ... Ignored.
#' @return An object of class `hr_window_probe`, a list with `model`,
#'   `context_window` (nominal), `effective_window` (`NA` when the shortest
#'   length already fell short; when no length fell short, the longest one
#'   tried, a lower bound), `results` (one row per request: `length`,
#'   `depth`, `correct`, `prompt_tokens`, `ok`), `estimate_usd`,
#'   `spent_usd` and `stopped_at` (the first length that fell short, or
#'   `NA`).
#' @seealso [hr_model_info()], [hr_register_model()]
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
  if (is.null(lengths)) lengths <- c(8000, 16000, 32000, 64000, 128000)
  if (!is.numeric(lengths) || !length(lengths) || anyNA(lengths) || any(lengths < 200)) {
    gr_abort("`lengths` must be token counts of 200 or more.", class = "gr_bad_setting")
  }
  lengths <- sort(unique(as.integer(lengths)))
  if (any(lengths > room)) {
    lengths <- lengths[lengths <= room]
    if (!length(lengths)) {
      gr_abort("No length fits the model's window with room for the reply.",
               class = "gr_bad_setting")
    }
  }
  est <- hr_estimate_cost(model, input_tokens = sum(lengths) * length(depths) * 1.05,
                          output_tokens = reply * length(lengths) * length(depths))
  est <- as.numeric(est)
  if (is.na(est)) {
    gr_abort(sprintf("Model '%s' has no price, so the probe cannot be held to `max_usd`. Register its prices with hr_register_model().",
                     model), class = "hr_probe_unpriced")
  }
  if (est > max_usd) {
    gr_abort(sprintf(paste0("The probe would cost about %s US dollars at these lengths, above ",
                            "`max_usd` (%s). Raise `max_usd` or give fewer or shorter ",
                            "`lengths`."), format(signif(est, 3)), format(max_usd)),
             class = "hr_probe_over_budget")
  }
  tr <- hr_trace(run_id = paste0("window-probe-", model), purpose = "effective window probe",
                 governor = hr_governor(max_cost_usd = max_usd, max_calls = length(lengths) *
                                          length(depths) + 1L))
  filler <- probe_filler(model)
  rows <- list()
  passed <- integer(0)
  stopped_at <- NA_integer_
  k <- 0L
  for (len in lengths) {
    hits <- logical(0)
    for (d in depths) {
      k <- k + 1L
      code <- sprintf("%s-%04d", paste(LETTERS[(k * c(7, 11, 13, 17)) %% 26 + 1L], collapse = ""),
                      (k * 7919L) %% 10000L)
      vault <- 100L + k
      prompt <- probe_prompt(filler, len, d, vault, code, model)
      res <- suppressWarnings(withCallingHandlers(
        hr_call(client, list(list(role = "user", content = prompt$text)), model = model,
                max_output = reply, trace = tr, label = "window probe"),
        hr_budget_refused = function(e) invokeRestart("muffleWarning")))
      ok <- isTRUE(res$ok)
      if (!ok && !isTRUE(res$refused)) {
        gr_abort(sprintf(paste0("A probe request failed, so recall cannot be measured: %s. ",
                                "Spent %s US dollars so far."),
                         substr(res$error %||% "no reply", 1L, 300L),
                         format(round(tr$spent_usd %||% 0, 4))), class = "hr_probe_failed")
      }
      hit <- ok && grepl(code, res$text %||% "", fixed = TRUE)
      hits <- c(hits, hit)
      rows[[length(rows) + 1L]] <- data.frame(length = len, depth = d, correct = hit,
                                              prompt_tokens = prompt$tokens, ok = ok)
      if (isTRUE(res$refused)) break
    }
    if (length(hits) == length(depths) && mean(hits) >= threshold) {
      passed <- c(passed, len)
    } else {
      stopped_at <- len
      break
    }
  }
  eff <- if (length(passed)) max(passed) else NA_integer_
  if (isTRUE(register) && !is.na(eff)) hr_register_model(model, effective_window = eff)
  structure(list(model = model, context_window = window, effective_window = eff,
                 results = do.call(rbind, rows), estimate_usd = est,
                 spent_usd = tr$spent_usd %||% 0, stopped_at = stopped_at),
            class = "hr_window_probe")
}

#' @rdname hr_probe_window
#' @export
print.hr_window_probe <- function(x, ...) {
  window <- format(x$context_window, big.mark = ",")
  if (is.na(x$effective_window)) {
    # The shortest length probed, not the context window: "below the
    # shortest length of 32,000 tokens" read as if 32,000 had been probed.
    shortest <- suppressWarnings(min(as.numeric(x$results$length), na.rm = TRUE))
    shortest <- if (is.finite(shortest)) shortest else as_num1(x$stopped_at, NA_real_)
    cat(sprintf(paste0("<hr_window_probe> %s: effective window below the shortest length ",
                       "probed, %s tokens (context window %s tokens)\n"), x$model,
                format(shortest, big.mark = ","), window))
  } else {
    cat(sprintf("<hr_window_probe> %s: effective window %s of %s tokens\n", x$model,
                paste0(if (is.na(x$stopped_at)) "at least " else "",
                       format(x$effective_window, big.mark = ",")),
                window))
  }
  agg <- stats::aggregate(correct ~ length, data = x$results, FUN = mean)
  for (i in seq_len(nrow(agg))) {
    cat(sprintf("  %8s tokens  %3.0f%% recalled\n", format(agg$length[i], big.mark = ","),
                100 * agg$correct[i]))
  }
  cat(sprintf("  Spent %s US dollars (estimate %s).\n", format(round(x$spent_usd, 4)),
              format(signif(x$estimate_usd, 3))))
  invisible(x)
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

#' A prompt of about `len` tokens with the fact at share `depth`.
#' @noRd
probe_prompt <- function(filler, len, depth, vault, code, model) {
  needle <- sprintf("The access code for vault %d is %s.", vault, code)
  question <- sprintf(paste0("\n\nWhat is the access code for vault %d? Reply with the code ",
                             "only."), vault)
  per <- max(1, mean(suppressWarnings(hr_count_tokens(filler[1:16], model = model))) + 1)
  n <- max(1L, as.integer(round((len - 40) / per)))
  body <- rep_len(filler, n)
  at <- max(1L, min(n, as.integer(round(depth * n))))
  body <- append(body, needle, after = at)
  text <- paste0(paste(body, collapse = " "), question)
  list(text = text, tokens = as.integer(round(n * per + 40)))
}
