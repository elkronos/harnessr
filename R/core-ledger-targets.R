#' Compare each reply with an output token target
#'
#' Start with `hr_trace_targets(trace)` to see the request labels. Supply
#' targets to see where replies ran long or ended early. This reads the
#' trace without sending a request, editing a prompt or changing any limit.
#' A target applies to each reply separately, even when several requests
#' share a label. One coding turn can make more than one request.
#'
#' @param trace A trace from [hr_trace()] or [hr_trace_read()].
#' @param targets A named numeric vector of positive whole token counts.
#'   Match a label exactly or up to a dot. For example, `agent.step` covers
#'   `agent.step.1` and `agent.step.10`. The longest match wins. A target
#'   for `agent.step.1` alone leaves `agent.step.10` unmatched. With `NULL`
#'   (the default), show the recorded counts without comparisons.
#' @return A data frame in trace order. Local and embedding steps are
#'   omitted. Governor refusals follow the steps because older traces can
#'   lack their positions. A refusal can apply to a loop step,
#'   an embedding request or a model call.
#'   * `step` and `label` identify the request. Choose labels safe to share.
#'     With `mask_secrets` on, the report masks recognized patterns in
#'     labels and matched names after matching. It omits prompts, replies,
#'     tool contents and error messages.
#'   * `status` is `"ok"`, `"failed"`, `"unknown"` (no clear success flag)
#'     or `"refused"`. For refusals, `step`
#'     is missing and `after_step` gives the preceding step number when
#'     known (zero before the first step). `limit` names a recognized blocking rule.
#'   * `tokens_out` includes reasoning already in the recorded count.
#'     `provenance` says whether usage was reported, counted or estimated
#'     when known. `cached` flags reused replies. Counts describe replies,
#'     including reused ones. Use [hr_trace_cost()] for paid usage.
#'   * `cut_off` flags a finish reason that suggests truncation. An absent
#'     reason gives `NA`. A reply may be cut off even below its target.
#'   * `matched` names the rule that supplied `target`. For successful
#'     replies with a count and a target, `excess` is the number of tokens
#'     over target, zero at or below it. Otherwise `excess` is `NA`.
#' @seealso [hr_governor()] for enforceable limits.
#'   See `vignette("observe")`, section "Which replies ran over target?".
#' @export
#' @examples
#' tr <- hr_trace()
#' reply <- hr_call(hr_mock_client("Two pages."), "How long is it?",
#'                  trace = tr, label = "read.one")
#' hr_trace_targets(tr, c(read = 30))
hr_trace_targets <- function(trace, targets = NULL) {
  plain_args()
  if (!inherits(trace, "gr_trace")) {
    gr_abort("`trace` must be a trace from hr_trace().", class = "gr_bad_setting")
  }
  keys <- names(targets)
  if (!is.null(targets) &&
      (!is.numeric(targets) || is.object(targets) || !is.null(dim(targets)) ||
       !length(keys) || anyNA(keys) || anyDuplicated(keys) ||
       any(Encoding(keys) == "bytes") || any(!validEnc(keys)) ||
       any(!has_visible(keys)) || any(keys != trimws(keys)) ||
       any(!is.finite(targets) | targets <= 0 | targets > .Machine$integer.max |
             targets != floor(targets)))) {
    gr_abort("Give `targets` unique labels and positive whole token counts up to 2147483647.",
             class = "gr_bad_setting")
  }

  steps <- Filter(function(s) {
    is.list(s) && !identical(s[["kind"]], "local") && !identical(s[["kind"]], "embedding")
  }, trace$steps)
  refusals <- trace$refusals
  # A saved trace can carry extra fields. Only read the fields that
  # belong to each record, even if a refusal happens to contain tokens.
  field <- function(rows, key, type, default) {
    vapply(rows, function(s) {
      x <- s[[key]]
      if (length(x) == 1L && type(x)) x else default
    }, default, USE.NAMES = FALSE)
  }
  count <- function(x) {
    if (is.numeric(x) && length(x) == 1L && is.finite(x) && x >= 0 &&
        x <= .Machine$integer.max && x == floor(x)) as.integer(x) else NA_integer_
  }
  label <- field(c(steps, refusals), "label", is.character, NA_character_)
  ok <- field(steps, "ok", is.logical, NA)
  status <- rep("unknown", length(steps))
  status[ok %in% TRUE] <- "ok"
  status[ok %in% FALSE] <- "failed"
  finish <- field(steps, "finish_reason", is.character, NA_character_)
  cut <- tolower(finish) %in% .gr_truncation_reasons
  cut[is.na(finish) | !has_visible(finish)] <- NA
  tokens <- lapply(steps, function(s) if (is.list(s[["tokens"]])) s[["tokens"]])
  out <- vapply(tokens, function(u) count(u[["output"]]), integer(1), USE.NAMES = FALSE)
  source <- vapply(tokens, function(u) {
    p <- u[["provenance"]]
    if (is.character(p) && length(p) == 1L && p %in% .gr_usage_provenance) p else NA_character_
  }, character(1), USE.NAMES = FALSE)
  limit <- field(refusals, "limit", is.character, NA_character_)
  known <- c("calls", "steps", "wall_clock", "cost", "tokens", "output", "model", "unpriced",
             "stopped")
  limit[!limit %in% known] <- NA_character_

  # Apply broader targets first so that a more specific one replaces them.
  matched <- rep(NA_character_, length(label))
  for (key in keys[order(nchar(keys))]) {
    hit <- !is.na(label) & (label == key | startsWith(label, paste0(key, ".")))
    matched[hit] <- key
  }
  target <- rep(NA_integer_, length(label))
  if (length(keys)) target <- as.integer(targets[matched])
  if (isTRUE(hr_options("mask_secrets"))) {
    label <- mask_secrets(label)$text
    matched <- mask_secrets(matched)$text
  }
  step <- vapply(steps, function(s) count(s[["step"]]), integer(1), USE.NAMES = FALSE)
  after <- vapply(refusals, function(s) count(s[["after_step"]]), integer(1), USE.NAMES = FALSE)
  missing <- rep(NA, length(refusals))
  status <- c(status, rep("refused", length(refusals)))
  out <- c(out, missing)
  excess <- pmax(out - target, 0L)
  excess[status != "ok"] <- NA_integer_
  data.frame(step = c(step, missing), label = label, status = status,
             cached = c(field(steps, "cached", is.logical, NA), missing),
             tokens_out = out, provenance = c(source, missing), cut_off = c(cut, missing),
             matched = matched, target = target, excess = excess,
             after_step = c(rep(NA_integer_, length(steps)), after),
             limit = c(rep(NA_character_, length(steps)), limit), stringsAsFactors = FALSE)
}
