# core-store-none.R: what a store created with content = "none" writes.
#
# A "none" store keeps the structure of a run and drops its text. It works by
# an allowlist: a field is written only when it is named below, and every
# other field is dropped, whatever a later version adds to a trace. The list
# keeps counts, tokens, times, models, `ok`, `finish_reason`, the request
# settings that are not free text, and costs. It drops prompts and replies,
# error text, the run's `meta` (questions, document labels and paths), a
# step's `source` and `recipe`, the actor fields, settings beyond a fixed
# list, conversation notes and local step details beyond the keys below,
# step labels, replay keys, `.client_id` and every content hash: an unkeyed
# SHA-256 of a prompt identifies the prompt as well as the text does.
#
# Each entry is the field's name and the reason it is safe to keep. Fields
# marked "numbers only" are kept only when their value is a number or a
# flag, or an array of them, so a string written there by any code is
# dropped. Every list here is used by store_none_trace(),
# store_none_step() or store_none_bench(), and nowhere else.

#' The allowlist of a content = "none" store, by section.
#' @noRd
.hr_store_none_keep <- list(
  # The top level of a run's trace.
  trace = c(
    run_id = "the run's id: made from the clock, the process and a counter unless the caller set it",
    started = "a time",
    utc_offset = "a number: the recording session's offset from UTC",
    meta = "kept only for the keys in `meta` below",
    actor = "written with every field empty, so readers see the five columns",
    config = "kept only for the keys in `config` and `options` below",
    summary = "kept only for the keys in `summary` below",
    errors = "kept only for the keys in `error` below, so the error count stays",
    budget_stop = "a flag",
    stop_reason = "one of a fixed set of limit names",
    spent_usd = "a number: the run's own cost",
    replayed_usd = "a number: the cost of the calls a replay answered",
    refusals = "kept only for the keys in `refusal` below",
    governor = "kept only for the keys in `governor` below"
  ),
  meta = c(
    readgpt = "the harnessr version that recorded the run, which the trace reader uses"
  ),
  actor = character(0),
  config = c(
    options = "kept only for the keys in `options` below",
    r_version = "the R version string"
  ),
  options = c(
    verbose = "a flag",
    tokenizer = "the name of a token counter",
    model = "a model name",
    embedding_model = "a model name",
    api = "one of a fixed set of API names",
    temperature = "a number",
    max_retries = "a number",
    retry_pause_base = "a number",
    request_timeout = "a number",
    safety_margin = "a number",
    min_output_tokens = "a number",
    cache_documents = "a flag",
    cache_embeddings = "a flag",
    parallel = "a flag",
    workers = "a number",
    max_cost_usd = "a number",
    max_calls = "a number",
    max_tokens_total = "a number",
    max_output_tokens = "a number",
    allowed_models = "model names",
    allow_unpriced = "a flag",
    reserve_calls = "a number",
    reserve_usd = "a number",
    unknown_model_action = "one of a fixed set of actions",
    mask_secrets = "a flag",
    price_max_age_days = "a number",
    auto_max_tokens = "a number",
    auto_room_share = "a number",
    reasoning_floor = "a number",
    output_reserve_share = "a number"
  ),
  summary = c(
    run_id = "the run's id, as at the top level",
    calls = "a count", cached = "a count", steps = "a count", tokens_in = "a count",
    tokens_out = "a count", errors = "a count", elapsed_s = "a time in seconds",
    embed_calls = "a count", embed_tokens = "a count", tokens_reasoning = "a count",
    tokens_cached_in = "a count", usage_estimated = "a share", request_s = "seconds",
    local_s = "seconds", overhead_s = "seconds", request_share = "a share",
    local_share = "a share", overhead_share = "a share"
  ),
  error = c(
    step = "the number of the step that failed",
    recovered = "a flag"
  ),
  refusal = c(
    model = "a model name",
    limit = "one of a fixed set of limit names",
    worst_usd = "a number",
    cache_writes = "a flag",
    calls = "a count",
    after_step = "a step number",
    spent_usd = "a number"
  ),
  governor = c(
    max_calls = "a number", max_cost_usd = "a number", max_tokens_total = "a number",
    max_output_tokens = "a number", allowed_models = "model names",
    allow_unpriced = "a flag", reserve_calls = "a number", reserve_usd = "a number",
    max_steps = "a number", max_wall_clock_s = "a number"
  ),
  # One step, a request or a local step.
  step = c(
    step = "the step's number",
    kind = "\"local\" or \"embedding\", else absent",
    at = "a time",
    started_utc = "a time",
    ended_utc = "a time",
    model = "the model asked for",
    served_model = "the model the provider said answered",
    ok = "a flag",
    cached = "a flag",
    finish_reason = "a provider's stop reason, such as \"stop\" or \"length\"",
    tokens = "kept only for the keys in `tokens` below",
    seconds = "a time in seconds",
    attempts = "a count",
    budget_usd = "a number: what the step counted against the spending limit",
    params = "kept only for the keys in `params` below",
    params_sent = "kept only for the keys in `params_sent` below",
    overflow = "kept only for the keys in `overflow` below",
    overflow_retry = "a flag",
    recovered = "a flag",
    ledger_id = "the run id a benchmark's step came from",
    detail = "kept only for the keys in `detail` below, numbers only"
  ),
  tokens = c(
    input = "a count", output = "a count", reasoning = "a count",
    cached_input = "a count", cache_write = "a count",
    convention = "one of a fixed set: how the provider reported its cache",
    provenance = "one of a fixed set: where the counts came from"
  ),
  params = c(
    model = "a model name", max_output = "a number", temperature = "a number",
    effort = "one of a fixed set of effort levels", prompt_tokens = "a count",
    draw_index = "a count"
  ),
  params_sent = c(
    model = "a model name", api = "one of a fixed set of API names",
    max_output = "a number", temperature = "a number",
    effort = "one of a fixed set of effort levels"
  ),
  overflow = c(
    estimate_tokens = "a count", context_window = "a count", status = "an HTTP status"
  ),
  # A local step's detail: numbers only, so a turn's text, a reason or a path
  # written under one of these keys is dropped.
  detail = c(
    n = "a count", dim = "a count", blocks = "a count", tokens = "a count",
    tokens_before = "a count", tokens_kept = "a count", tokens_dropped = "a count",
    limit = "a count", restart = "a count", epoch = "a count", carried = "a count",
    cut = "a count", left_out = "a count", ledger = "a flag", turns = "turn numbers",
    applied = "a flag", id = "a ledger entry number", new_id = "a ledger entry number",
    summaries = "a count", calls = "a count", usd = "a number", resolved = "a flag",
    cached = "a flag", rounds = "a count", round = "a count", quotes = "a count",
    failed = "a count", level = "a count", asked = "a count", exit = "an exit status",
    seconds = "a time in seconds", masked = "a count",
    changed = "a count: the messages a compaction changed",
    tokens_changed = "a count", request_step = "a step number",
    n_keys = "a count: the settings a run's setup events record",
    outcome_code = "one of a fixed set of codes", hidden = "a flag",
    tests_failed = "a count", tests_passed = "a count"
  ),
  # A benchmark's columns. A character or factor column not listed here is
  # written with every value NA, so the table keeps its shape; `outcome`, what
  # the scorer saw, is one of them. Columns of numbers and flags are kept:
  # they hold no text.
  bench_columns = c(
    cluster = "an item's cluster id, a key of the score table",
    item = "an item id, a key of the score table",
    arm = "an arm's name, a key of the score table",
    split = "the reference split",
    failure_kind = "one of a fixed set of failure kinds",
    usd_provenance = "one of a fixed set: where a cost came from",
    ledger_id = "the run id of the row's run",
    as_of = "the date of the prices a cost used"
  ),
  # A benchmark's attributes. Others are dropped.
  bench_attributes = c(
    arms = "kept only for the columns in `arms` below",
    reference_hash = "written as NA: it is a hash of the reference's content",
    runs = "a count",
    split = "the reference split",
    seed = "a number"
  ),
  # The `arms` table. An arm's version and the scorer's name are free text
  # that no table needs as a key, so they are dropped.
  arms = c(
    arm = "an arm's name, as in the score table",
    derived_from = "kept only when it names another arm of this table, else NA"
  )
)

#' Keep the named fields of a list, by a section of the allowlist.
#' @noRd
none_pick <- function(x, section) {
  if (!is.list(x) || is.null(names(x))) return(NULL)
  x[intersect(names(x), names(.hr_store_none_keep[[section]]))]
}

#' Is `v`, read from JSON, a number, a flag, or an array of them?
#' @noRd
none_number <- function(v) {
  if (is.list(v)) {
    return(is.null(names(v)) && all(vapply(v, function(e) {
      !is.list(e) && length(e) == 1L && (is.numeric(e) || is.logical(e))
    }, logical(1))))
  }
  is.numeric(v) || is.logical(v)
}

#' A run's trace fields, as parsed from its JSON, without the steps: the
#' allowlisted fields only.
#' @noRd
store_none_trace <- function(obj) {
  out <- none_pick(obj, "trace")
  if (is.list(out$meta)) out$meta <- none_pick(out$meta, "meta")
  if (!is.null(out$actor)) {
    out$actor <- stats::setNames(rep(list(NULL), length(.gr_actor_fields)), .gr_actor_fields)
  }
  if (is.list(out$config)) {
    cfg <- none_pick(out$config, "config")
    if (is.list(cfg$options)) cfg$options <- none_pick(cfg$options, "options")
    out$config <- cfg
  }
  if (is.list(out$summary)) out$summary <- none_pick(out$summary, "summary")
  if (is.list(out$errors)) out$errors <- lapply(out$errors, function(e) none_pick(e, "error") %||% list())
  if (is.list(out$refusals)) out$refusals <- lapply(out$refusals, function(r) none_pick(r, "refusal") %||% list())
  if (is.list(out$governor)) out$governor <- none_pick(out$governor, "governor")
  out
}

#' One step, as parsed from its JSON: the allowlisted fields only.
#' @noRd
store_none_step <- function(st) {
  out <- none_pick(st, "step")
  if (is.null(out)) return(list())
  for (sec in c("tokens", "params", "params_sent", "overflow")) {
    if (!is.null(out[[sec]])) {
      v <- none_pick(out[[sec]], sec)
      out[sec] <- list(if (length(v)) v)
    }
  }
  if (!is.null(out$detail)) {
    d <- none_pick(out$detail, "detail")
    d <- d[vapply(d, none_number, logical(1))]
    out$detail <- if (length(d)) d else stats::setNames(list(), character(0))
  }
  out[!vapply(out, is.null, logical(1))]
}

#' A benchmark with its text taken out: character and factor columns not on
#' the allowlist set to NA, row names set to 1 to n, attributes not on it
#' dropped, the reference hash set to NA and the arms' columns not on it
#' dropped. The traces are left for store_run_parts()
#' to strip, as runs of their own.
#' @noRd
store_none_bench <- function(bench) {
  keep_cols <- names(.hr_store_none_keep$bench_columns)
  n <- nrow(bench)
  for (col in setdiff(names(bench), keep_cols)) {
    v <- bench[[col]]
    if (is.factor(v)) {
      bench[[col]] <- factor(rep(NA_character_, n))
    } else if (is.character(v)) {
      bench[[col]] <- rep(NA_character_, n)
    }
  }
  # Row names a caller set hold text, such as a participant id.
  attr(bench, "row.names") <- .set_row_names(n)
  at <- attributes(bench)
  structural <- c("names", "row.names", "class", "trace", "traces")
  for (a in setdiff(names(at), c(structural, names(.hr_store_none_keep$bench_attributes)))) {
    attr(bench, a) <- NULL
  }
  if (!is.null(at[["reference_hash"]])) attr(bench, "reference_hash") <- NA_character_
  arms <- at[["arms"]]
  if (is.data.frame(arms)) {
    arms <- arms[intersect(names(arms), names(.hr_store_none_keep$arms))]
    if (is.character(arms$derived_from)) {
      arms$derived_from[!arms$derived_from %in% arms$arm] <- NA_character_
    }
    attr(arms, "row.names") <- .set_row_names(nrow(arms))
    attr(bench, "arms") <- arms
  } else if (!is.null(arms)) {
    attr(bench, "arms") <- NULL
  }
  bench
}

#' Was `x`, a trace, read from a content = "none" store? Such a run keeps
#' no text wherever it is put next, so a full store writes it as "none" too.
#' @noRd
store_none_marked <- function(x) {
  inherits(x, "gr_trace") && identical(get0("content", envir = x, inherits = FALSE), "none")
}

#' Refuse a record in a content = "none" store. Each kind of record holds
#' text, rater or item ids, or a hash of its content that its meaning
#' depends on, and comes back whole or not at all.
#' @noRd
store_none_refuse <- function(kind) {
  gr_abort(sprintf(paste0("This store keeps no content (content = \"none\"), and a %s cannot be ",
                          "stored without text: it holds text, ids or a hash of its content, and ",
                          "it comes back whole or not at all. Put it into a store with ",
                          "content = \"full\"."),
                   gsub("_", " ", kind)),
           class = "hr_store_content_none")
}
