# core-bench-judge.R: a model call that picks between candidates or grades
# one against a reference, and the record that says whether its decisions can
# be used as scores.
#
# A judge is a model-made decision, so it is kept on a short lead. It sees
# the candidates under letters only, never their source. It is asked again
# with the presentation order swapped, and a verdict that moves with the
# order is reported as unresolved rather than picked. A judge that scores a
# benchmark keeps its calls in a ledger of its own, so what judging cost is
# never folded into the cost of the runs it scored; a judge called inside a
# run, with that run's trace, is a step of the run and is counted with it.
# And it scores a benchmark only once a validation record
# against blind human labels exists for its exact configuration: the model,
# the prompt and rubric, the order handling and how verdicts are combined.
# Change any of these and the record no longer applies.

#' The judge's modes.
#' @noRd
.hr_judge_modes <- c("select", "grade", "pairwise")

#' The call stem every judge request is labelled under: "judge.<mode>.o<k>",
#' k the presentation order.
#' @noRd
.hr_judge_calls <- "judge"

#' How the verdicts of the presentation orders are combined: all must agree,
#' or the result is unresolved.
#' @noRd
.hr_judge_aggregation <- "unanimous"

#' The instructions each mode's requests start with. Part of a judge's
#' configuration hash, so a change to them voids every validation record.
#' @noRd
.hr_judge_prompts <- list(
  select = paste(
    "You compare candidate answers and choose the one that best meets the rubric.",
    "The candidates are labelled with letters in the order they are shown; the letters",
    "and the order carry no meaning. Judge what each candidate says, not its length,",
    "style or position. Reply with JSON: {\"verdict\": the letter of the chosen",
    "candidate, \"reason\": one sentence}."),
  grade = paste(
    "You grade one response against a reference answer, following the rubric.",
    "Judge what the response says, not its length or style, and not the order in which",
    "the reference and the response are shown. Reply with JSON: {\"verdict\": one of",
    "the allowed grades, \"reason\": one sentence}."),
  pairwise = paste(
    "You compare two candidate answers, A and B, following the rubric. The letters",
    "and the order carry no meaning. Judge what each candidate says, not its length,",
    "style or position. Reply with JSON: {\"verdict\": \"A\", \"B\" or \"tie\",",
    "\"reason\": one sentence}."))

#' The grades a grade-mode judge gives when no schema says otherwise.
#' @noRd
.hr_judge_grades <- c("pass", "fail")

#' A judge configuration
#'
#' Everything that decides what a judge answers, held in one object with a
#' hash: the model, the mode, the rubric, the package's instructions for
#' that mode, the reply schema, the number of presentation orders, how their
#' verdicts are combined (`"unanimous"`: every order must agree) and, for
#' grading, which grade counts as positive. [hr_judge_validate()] keys its
#' record by this hash, and [hr_judge_valid()] says a record no longer holds
#' once any part of it differs.
#'
#' Orders: with `orders = 2` the candidates are shown in their given order
#' and then reversed; for `"grade"` the reference comes first and then the
#' response first. With more than two candidates in `"select"`, `orders`
#' above 2 shows that many cyclic rotations, since a forward and a reversed
#' order leave the middle positions where they were. `orders = 1` is allowed
#' only for `"grade"`, and such a judge has no swap check.
#'
#' The reply is JSON with a string `verdict` and a `reason`. For `"select"`
#' the verdict is a candidate's letter, for `"pairwise"` `"A"`, `"B"` or
#' `"tie"`, and for `"grade"` one of the grades, `"pass"` or `"fail"` unless
#' `schema` gives others as the `enum` of its `verdict` property. A `schema`
#' of your own must be an object schema with a string `verdict` property.
#'
#' @section Rubric objects:
#' `rubric` may be an [hr_rubric()] instead of a string, in mode `"grade"`
#' only; `"select"` and `"pairwise"` give no grade and refuse one with an
#' error of class `hr_rubric_mode`. The judge reads the rubric as text the
#' package renders from it in a fixed layout: the criterion, then the
#' anchors in level order (under `Grades:`, or `Grades, best first:` on an
#' ordinal scale), then each example with its input, output, grade and why.
#' Empty example fields are left out, and so are the anchor and example
#' blocks when the rubric has none. The rubric from `vignette("judges")`,
#' section "Rubrics", reads:
#'
#' ```
#' Does the response give the reference's answer?
#'
#' Grades:
#' - pass: States the same figure as the reference.
#' - fail: States another figure, or none.
#'
#' Example 1:
#' Input: What was revenue in 2024?
#' Output: Revenue came to 45.2 million.
#' Grade: pass
#' Why: The figure matches.
#' ```
#'
#' The rubric's levels are the allowed grades, and the reply schema's
#' `verdict` enum is those levels. A `schema` of your own is sent instead,
#' but a verdict outside the levels still makes the judgement `"failed"`, as
#' any verdict outside the allowed grades does. A grade counts as positive
#' when it is one of the rubric's `pass_levels`, so leave `positive` `NULL`.
#'
#' The hash covers the rendered text, the rubric's `rubric_sha256` and its
#' pass levels. An edited anchor, or a new version of harnessr that renders
#' rubrics differently, gives a new hash, and [hr_judge_valid()] then voids
#' the records made with the old one. A new author or version label on the
#' rubric leaves the hash as it was. A configuration with a string rubric
#' has the same hash as before rubric objects existed.
#'
#' A rubric read from a file with [hr_rubric_read()] becomes prompt text
#' your judge reads, written by whoever wrote the file. Print the rubric and
#' read its criterion, anchors and examples before you use it.
#'
#' @param model The judge's model, one string.
#' @param rubric The question the judge decides: one string in words, or, for
#'   mode `"grade"`, an [hr_rubric()].
#' @param mode `"select"` (choose one of several candidates), `"grade"`
#'   (grade one response against a reference) or `"pairwise"` (A, B or a tie).
#' @param orders The number of presentation orders the judge sees each item in.
#' @param schema `NULL` for the default reply schema, or a JSON schema (a
#'   list) with a string `verdict` property.
#' @param positive For `"grade"`, the grade that counts as positive (the
#'   response is right); the first allowed grade by default. Ignored for the
#'   other modes.
#' @param x An `hr_judge_config`.
#' @param ... Ignored.
#' @return An object of class `hr_judge_config`: a list of `model`, `mode`,
#'   `rubric` (the text the judge reads), `prompt` (the package's
#'   instructions for the mode), `schema`, `orders`, `aggregation`,
#'   `positive`, `grades` and `hash` (SHA-256 of the others). With a rubric
#'   object, `positive` is `NULL` and the list also holds `rubric_sha256`
#'   and `pass_levels`, both in the hash, and `rubric_object`, the
#'   [hr_rubric()] itself.
#' @seealso [hr_judge()], [hr_judge_validate()], [hr_scorer_judge()],
#'   `vignette("judges")`, section "Validating a judge"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Is the response's answer the reference's?",
#'                        mode = "grade")
#' cfg
#' # Another rubric is another configuration.
#' other <- hr_judge_config("mock-model", "Is the response fully correct?", mode = "grade")
#' identical(cfg$hash, other$hash)
#'
#' # A rubric object: a five-point scale where a 5 or a 4 passes.
#' r <- hr_rubric("How well does the summary keep the source's findings?",
#'                levels = 5:1, scale = "ordinal", pass_levels = c(5, 4),
#'                anchors = c("5" = "Every finding, nothing added.",
#'                            "4" = "Every main finding.", "3" = "Most findings.",
#'                            "2" = "Few findings.", "1" = "None."))
#' graded <- hr_judge_config("mock-model", r, mode = "grade")
#' graded
#' cat(graded$rubric)
#' try(hr_judge_config("mock-model", r, mode = "select"))
hr_judge_config <- function(model, rubric, mode = c("select", "grade", "pairwise"), orders = 2,
                            schema = NULL, positive = NULL) {
  plain_args(skip = "schema")
  given <- schema
  schema <- plain_schema(schema)
  mode <- match.arg(mode)
  if (!is_bench_string(model)) {
    gr_abort("`model` must be one non-blank string.", class = "gr_bad_setting")
  }
  spec <- NULL
  if (!missing(rubric) && inherits(rubric, "hr_rubric")) {
    if (mode != "grade") {
      gr_abort(sprintf(paste0("A rubric object works with mode \"grade\" only: a %s ",
                              "verdict is not a grade. Give mode \"grade\", or a string ",
                              "rubric."), mode), class = c("hr_rubric_mode", "gr_bad_setting"))
    }
    spec <- check_rubric(rubric)
    if (!is.null(positive)) {
      gr_abort(paste0("With a rubric object, its `pass_levels` say which grades pass. Leave ",
                      "`positive` NULL."), class = "gr_bad_setting")
    }
    rubric <- rubric_render(spec)
  } else if (missing(rubric) || !is_bench_string(rubric)) {
    gr_abort(paste0("`rubric` must be one non-blank string saying what the judge decides, ",
                    "or an hr_rubric() for mode \"grade\"."), class = "gr_bad_setting")
  }
  if (!is.numeric(orders) || length(orders) != 1L || is.na(orders) || !is.finite(orders) ||
      orders < 1 || orders != round(orders)) {
    gr_abort("`orders` must be one whole number, at least 1.", class = "gr_bad_setting")
  }
  # Past the integer range a count is held at the largest integer.
  orders <- as.integer(min(orders, .Machine$integer.max))
  if (orders == 1L && mode != "grade") {
    gr_abort(sprintf(paste0("`orders = 1` is allowed only for mode \"grade\". A %s judge is ",
                            "asked in at least two orders, so a verdict that follows the ",
                            "position of a candidate is caught."), mode),
             class = "gr_bad_setting")
  }
  if (orders > 2L && mode != "select") {
    gr_abort(sprintf("Mode \"%s\" has two presentation orders at most.", mode),
             class = "gr_bad_setting")
  }
  grades <- NULL
  if (!is.null(schema)) {
    v <- if (is.list(schema)) schema[["properties", exact = TRUE]][["verdict", exact = TRUE]]
    if (!is.list(schema) || !identical(schema[["type", exact = TRUE]], "object") ||
        !is.list(v) || !identical(v[["type", exact = TRUE]], "string")) {
      gr_abort("`schema` must be an object schema with a string `verdict` property.",
               class = "gr_bad_setting")
    }
    e <- v[["enum", exact = TRUE]]
    if (length(e)) grades <- as.character(unlist(plain_values(e), use.names = FALSE))
  }
  if (!is.null(spec)) {
    # The rubric's levels are the only grades, whatever the schema's enum.
    grades <- spec$levels
  } else if (mode == "grade") {
    if (is.null(schema)) grades <- .hr_judge_grades
    if (is.null(positive)) {
      if (is.null(grades)) {
        gr_abort(paste0("Give `positive`, the grade that counts as right: the schema's ",
                        "`verdict` has no enum to take it from."), class = "gr_bad_setting")
      }
      positive <- grades[[1L]]
    }
    if (!is_bench_string(positive) || (!is.null(grades) && !positive %in% grades)) {
      gr_abort(sprintf("`positive` must be one of the grades: %s.",
                       paste(grades %||% "(any string)", collapse = ", ")),
               class = "gr_bad_setting")
    }
  } else {
    positive <- NULL
  }
  cfg <- list(model = model, mode = mode, rubric = rubric, prompt = .hr_judge_prompts[[mode]],
              schema = schema, orders = orders, aggregation = .hr_judge_aggregation,
              positive = positive, grades = grades)
  if (!is.null(spec)) {
    cfg$rubric_sha256 <- spec$rubric_sha256
    cfg$pass_levels <- spec$pass_levels
    cfg$rubric_object <- spec
  }
  # Kept for judge_config_hash(), only when there was something to convert.
  if (!identical(given, schema)) attr(cfg, "int64_schema") <- given
  cfg$hash <- judge_config_hash(cfg)
  structure(cfg, class = "hr_judge_config")
}

#' The parts of a configuration its hash covers, by name.
#' @noRd
.hr_judge_key_parts <- c("model", "mode", "rubric", "prompt", "schema", "orders",
                         "aggregation", "positive")

#' The parts a rubric object adds, beside its rendered text.
#' @noRd
.hr_judge_rubric_parts <- c("rubric_sha256", "pass_levels")

#' The key parts of one configuration: a string rubric keeps the original
#' eight, so its hash is the one it always had; a rubric object adds its
#' SHA-256 and pass levels after `rubric`.
#' @noRd
judge_key_parts <- function(cfg) {
  if (is.null(cfg[["rubric_sha256", exact = TRUE]])) return(.hr_judge_key_parts)
  append(.hr_judge_key_parts, .hr_judge_rubric_parts, after = match("rubric", .hr_judge_key_parts))
}

#' The hash of a configuration. An earlier version kept the 64-bit integers of a
#' schema as they came, which is seen to as in reference_hash().
#' @noRd
judge_config_hash <- function(cfg) {
  given <- attr(cfg, "int64_schema", exact = TRUE) %||% cfg$schema
  parts <- unclass(cfg)[judge_key_parts(cfg)]
  parts["schema"] <- list(plain_schema(cfg$schema))
  h <- hr_hash(parts)
  if (identical(given, parts$schema)) return(h)
  parts$schema <- given
  hash_given(h, hr_hash(parts))
  h
}

#' The first eight words of a text, for naming it on one line.
#' @noRd
judge_first_words <- function(text, n = 8L) {
  words <- strsplit(trimws(text), "[[:space:]]+")[[1L]]
  if (length(words) <= n) return(paste(words, collapse = " "))
  paste0(paste(words[seq_len(n)], collapse = " "), " ...")
}

#' Whether a grade passes under a configuration: one of its rubric's pass
#' levels, or its positive grade.
#' @noRd
judge_passes <- function(cfg, value) {
  !is.na(value) && value %in% (cfg[["pass_levels", exact = TRUE]] %||% cfg$positive)
}

#' A configuration, checked: built by hr_judge_config() and unchanged since.
#' @noRd
check_judge_config <- function(cfg, arg = "judge_config") {
  if (!inherits(cfg, "hr_judge_config") || !is.character(cfg$hash)) {
    gr_abort(sprintf("`%s` must come from hr_judge_config().", arg), class = "gr_bad_setting")
  }
  if (!hash_same(judge_config_hash(cfg), cfg$hash)) {
    gr_abort(sprintf(paste0("`%s` was changed after hr_judge_config() built it, so its hash ",
                            "no longer describes it. Build a new one."), arg),
             class = "gr_bad_setting")
  }
  invisible(cfg)
}

#' @rdname hr_judge_config
#' @export
print.hr_judge_config <- function(x, ...) {
  cat(sprintf("<hr_judge_config %s> %s, %d order(s), %s\n", substr(x$hash, 1, 12), x$mode,
              x$orders, x$aggregation))
  cat(sprintf("  model: %s\n", x$model))
  if (!is.null(x$rubric_sha256)) {
    r <- x$rubric_object
    name <- if (!is.null(r$id)) r$id else judge_first_words(r$criterion)
    cat(sprintf("  grades: %s (pass: %s)\n", paste(rubric_show(x$grades), collapse = ", "),
                paste(rubric_show(x$pass_levels), collapse = ", ")))
    cat(sprintf("  rubric: %s, rubric_sha256 %s\n", rubric_show(name),
                substr(x$rubric_sha256, 1, 12)))
    return(invisible(x))
  }
  if (identical(x$mode, "grade")) {
    cat(sprintf("  grades: %s (positive: %s)\n",
                paste(x$grades %||% "(any)", collapse = ", "), x$positive))
  }
  cat(sprintf("  rubric: %s\n", substr(x$rubric, 1, 200)))
  invisible(x)
}

#' Judge candidates with a model, in more than one order
#'
#' Asks a model to choose between candidates (`"select"`), to compare two
#' (`"pairwise"`) or to grade one against a reference (`"grade"`), once per
#' presentation order, and combines the verdicts. The candidates are shown
#' under the letters A, B, ... only; their names, and so their source, are not
#' sent. With `orders = 2` the order is swapped on the second request (see
#' [hr_judge_config()]); when the verdicts, mapped back to the candidates they
#' name, differ between orders, the result is `"unresolved"` with
#' `degradation = "judge_inconsistent"`, never a pick.
#'
#' Every request goes through [hr_call()]'s path, so the governor checks it
#' before it is sent, an [hr_cache()] keys it with its draw index, and the
#' trace records it, under the label `judge.<mode>.o<k>` for order k. The
#' requests are recorded in a trace of the judge's own (`$trace`), and their
#' cost is reported in `$judge_cost`.
#'
#' With `trace`, the judge is a step of the run that trace records,
#' as a judge called inside an [hr_arm()] with `trace = ctx$trace` is. It is
#' held to what that run's governor has left (calls, dollars and tokens),
#' and to `governor` as well when one is given: each limit is the lower of
#' the two, a model must be allowed by both, and an unpriced model only when
#' both allow it. Its requests are sent at the trace's
#' draw index and under its draw scope, as a stage's are, so each run of a
#' benchmark is judged in its own draw and a cache does not hand every run
#' the first run's verdict. A `draw_index` above 0 is used instead of the
#' trace's. At the end of the judgement, `hr_judge()` folds the judge's
#' trace into `trace`: its requests count against the run's governor and are part of
#' every cost read from that trace, such as the run's `usd` in
#' [hr_benchmark()]. Each folded request names the judge's configuration
#' hash in its `judge` field, so [hr_benchmark()] leaves it out when it
#' compares the run's models with a scorer's judge model (`self_judged`).
#' A local note naming the judge's trace, outcome and cost is added
#' after them; it records no tokens, so cost summaries, which count requests
#' only, do not count the judge twice.
#'
#' A failed request, or a reply with no allowed verdict, makes the result
#' `"failed"`.
#'
#' @param candidates The candidates, a character vector (or a list of single
#'   strings). A line of one that starts like a section of the judge's prompt,
#'   such as `Reference answer:`, is sent with `> ` before it, so an answer
#'   cannot pass for the reference or another candidate. Names, when every
#'   candidate has a distinct one, identify them in `value`; otherwise their
#'   positions do. `"select"` takes 2 to 26,
#'   `"pairwise"` exactly 2, neither named `"tie"`, and `"grade"` exactly 1.
#' @param client A `gr_client`.
#' @param mode `"select"`, `"grade"` or `"pairwise"`.
#' @param reference Text the judge sees beside the candidates: evidence or a
#'   reference answer. Required for `"grade"`.
#' @param model The judge's model; the client's model when `NULL`.
#' @param orders Presentation orders. See [hr_judge_config()].
#' @param rubric The judge's question in words, or an [hr_rubric()] for
#'   mode `"grade"` (see [hr_judge_config()]).
#' @param schema `NULL`, or a reply schema with a string `verdict` property.
#'   For `"grade"` a `verdict` with no `enum` needs `positive`.
#' @param trace Optional `gr_trace` of the run the judge is part of. Its
#'   draw index, draw scope and governor apply to the judge's requests, which
#'   are folded into it.
#' @param governor Optional [hr_governor()] for the judge's requests. With
#'   `trace`, the judge is held to this and to the trace's governor.
#' @param draw_index Draw index passed to every request (see [hr_call()]).
#'   0, the default, takes the draw index of `trace`, if any.
#' @param effort Reasoning effort for the judge's requests, as in [hr_call()];
#'   `NULL` (the default) sends none. One given is part of `config_hash`.
#' @param positive For `"grade"`, the grade that counts as positive, as in
#'   [hr_judge_config()]: the first allowed grade by default. It is part of
#'   `config_hash` and changes no request or verdict. Needed when the
#'   `verdict` of `schema` has no `enum`.
#' @param x An `hr_judgement`.
#' @param ... Ignored.
#' @return An object of class `hr_judgement`, a list with
#' \describe{
#'   \item{`value`}{The verdict: the chosen candidate's name (or position) for
#'     `"select"`, that or `"tie"` for `"pairwise"`, the grade for `"grade"`;
#'     `NA` unless `outcome` is `"answered"`.}
#'   \item{`outcome`}{`"answered"`, `"unresolved"` or `"failed"`.}
#'   \item{`verdicts`}{A data frame with one row per order: `order`, `shown`
#'     (the candidates in the order shown, or `"reference,response"`), `label`,
#'     `ok`, `verdict` (as the judge gave it), `value` (mapped back to a
#'     candidate), `reason` and `error`.}
#'   \item{`degradation`}{`"judge_inconsistent"` when unresolved, else `NA`.}
#'   \item{`swap_checked`}{`FALSE` when only one order was asked.}
#'   \item{`judge_cost`}{A list of `usd` (`NA` when the model has no price),
#'     `tokens_in`, `tokens_out` and `calls`, over the judge's own requests,
#'     then where the prices came from: `priced`, `as_of` and `certain` (as
#'     in [hr_trace_cost()], over the judge's models) and `models`, the
#'     models priced.}
#'   \item{`mode`, `model`, `candidates` (the ids), `config_hash`}{The judged
#'     candidates and the configuration used.}
#'   \item{`trace`}{The judge's own `gr_trace`.}
#' }
#' @seealso [hr_judge_config()], [hr_judge_validate()], [hr_scorer_judge()],
#'   `vignette("judges")`, section "Asking a judge"
#' @family judges
#' @export
#' @examples
#' # A judge that always picks the candidate naming Paris.
#' fair <- hr_mock_client(function(messages, params) {
#'   txt <- messages[[2]]$content
#'   pick <- if (grepl("Candidate A:\nParis", txt, fixed = TRUE)) "A" else "B"
#'   sprintf('{"verdict": "%s", "reason": "It names the capital."}', pick)
#' })
#' j <- hr_judge(c(first = "Paris", second = "Lyon"), fair, mode = "select",
#'               rubric = "Which candidate names the capital of France?")
#' j$value
#' j$verdicts[, c("order", "shown", "verdict", "value")]
#'
#' # A judge that always says "A" follows the position, so it is unresolved.
#' first <- hr_mock_client(function(messages, params) '{"verdict": "A", "reason": "."}')
#' hr_judge(c("Paris", "Lyon"), first, mode = "select",
#'          rubric = "Which candidate names the capital of France?")$outcome
hr_judge <- function(candidates, client, mode = c("select", "grade", "pairwise"),
                     reference = NULL, model = NULL, orders = 2, rubric, schema = NULL,
                     trace = NULL, governor = NULL, draw_index = 0L, effort = NULL,
                     positive = NULL) {
  plain_args(skip = "schema")
  mode <- match.arg(mode)
  if (!inherits(client, "gr_client")) {
    gr_abort("`client` must come from hr_client() or hr_mock_client().", class = "gr_bad_setting")
  }
  if (!is.null(trace) && !inherits(trace, "gr_trace")) {
    gr_abort("`trace` must come from hr_trace(), or be NULL.", class = "gr_bad_trace")
  }
  trace_writable(trace)
  if (!is.null(governor) && !inherits(governor, "hr_governor")) {
    gr_abort("`governor` must come from hr_governor(), or be NULL.", class = "gr_bad_setting")
  }
  if (missing(rubric)) rubric <- NULL
  cfg <- hr_judge_config(model %||% as_chr1(client$model, ""), rubric, mode = mode,
                         orders = orders, schema = schema, positive = positive)
  # An effort is part of what the judge was, so it is part of its hash.
  if (!is.null(effort)) cfg$hash <- hr_hash(list(cfg$hash, effort))
  draw_index <- check_draw_index(draw_index)
  # A judge that is a step of a run is held to what the run has left, and to
  # `governor` as well when one is given: its calls are folded into the run,
  # so a governor of its own alone would let the run pass its limits.
  if (!is.null(trace)) governor <- governor_tighter(bench_governor(trace), governor)
  jt <- hr_trace(governor = governor, meta = list(judge = cfg$hash))
  if (is.null(trace)) return(judge_run(cfg, candidates, reference, client, jt,
                                       draw_index = draw_index, effort = effort))
  # The judge's requests are draws of the run `trace` records, so a cache or a
  # recording keys each run's verdict apart (trace_inherit_draw()). They are
  # folded into `trace` when the judgement ends, or when a refusal or an error
  # ends it early, so the run's cost and the governor's count include them.
  trace_inherit_draw(jt, trace)
  trace_follow(trace, jt)
  # Each request folded into `trace` names the judge it came from, so the
  # run's own requests can be told from its judge's (see self_judged()).
  folded <- FALSE
  fold <- function() {
    if (folded) return(invisible(NULL))
    folded <<- TRUE
    jt$steps <- lapply(jt$steps, function(st) {
      if (is.list(st) && is.null(st$judge)) st$judge <- cfg$hash
      st
    })
    trace_absorb(trace, jt)
  }
  on.exit(fold(), add = TRUE)
  j <- judge_run(cfg, candidates, reference, client, jt, draw_index = draw_index, effort = effort)
  fold()
  # A local step: it has no tokens, so no cost summary counts the judge again.
  trace_note(trace, sprintf("%s.%s", .hr_judge_calls, cfg$mode),
             list(judge_trace = jt$run_id, outcome = j$outcome, calls = j$judge_cost$calls,
                  usd = j$judge_cost$usd))
  j
}

#' One judgement under `cfg`, recorded into the judge trace `jt`.
#' @noRd
judge_run <- function(cfg, candidates, reference, client, jt, draw_index = 0L, effort = NULL) {
  cand <- judge_candidates(candidates, cfg$mode)
  k <- length(cand$text)
  if (cfg$mode == "select" && cfg$orders > k) {
    gr_abort(sprintf("`orders` (%d) cannot exceed the number of candidates (%d).",
                     cfg$orders, k), class = "gr_bad_setting")
  }
  if (!is.null(reference)) {
    if (!is.character(reference) || !length(reference) || anyNA(reference)) {
      gr_abort("`reference` must be text, or NULL.", class = "gr_bad_setting")
    }
    reference <- paste(reference, collapse = "\n")
  }
  if (cfg$mode == "grade" && (is.null(reference) || !nzchar(trimws(reference)))) {
    gr_abort("Mode \"grade\" needs a `reference` to grade the response against.",
             class = "gr_bad_setting")
  }
  letters_k <- LETTERS[seq_len(k)]
  allowed <- switch(cfg$mode, select = letters_k, pairwise = c("A", "B", "tie"),
                    grade = cfg$grades)
  schema <- cfg$schema %||% judge_schema(allowed)
  perms <- judge_orders(cfg$mode, k, cfg$orders)
  from <- length(jt$steps)
  rows <- lapply(seq_along(perms), function(o) {
    p <- perms[[o]]
    label <- sprintf("%s.%s.o%d", .hr_judge_calls, cfg$mode, o)
    msgs <- judge_messages(cfg, cand$text, p, reference, allowed)
    res <- gr_call_json(client, msgs, schema = schema, schema_name = "judge_verdict",
                        model = cfg$model, trace = jt, label = label, draw_index = draw_index,
                        effort = effort)
    shown <- if (cfg$mode == "grade") {
      if (p[[1L]] == 1L) "reference,response" else "response,reference"
    } else paste(cand$ids[p], collapse = ",")
    verdict <- if (isTRUE(res$ok)) as_chr1(res$value[["verdict", exact = TRUE]], NA_character_)
               else NA_character_
    ok <- isTRUE(res$ok) && !is.na(verdict) && (is.null(allowed) || verdict %in% allowed)
    value <- NA_character_
    if (ok) {
      value <- if (cfg$mode == "grade" || verdict == "tie") verdict
               else cand$ids[p[match(verdict, letters_k)]]
    }
    error <- if (ok) NA_character_
             else if (!isTRUE(res$result$ok)) as_chr1(res$result$error, "request failed")
             else if (!isTRUE(res$ok)) as_chr1(res$problem, "reply did not parse")
             else sprintf("verdict %s is not one of %s", as_chr1(verdict, "NA"),
                          paste(allowed, collapse = ", "))
    data.frame(order = o, shown = shown, label = label, ok = ok, verdict = verdict,
               value = value,
               reason = if (isTRUE(res$ok)) as_chr1(res$value[["reason", exact = TRUE]],
                                                    NA_character_) else NA_character_,
               error = error, stringsAsFactors = FALSE)
  })
  verdicts <- do.call(rbind, rows)
  outcome <- if (!all(verdicts$ok)) "failed"
             else if (length(unique(verdicts$value)) == 1L) "answered"
             else "unresolved"
  cost <- judge_steps_cost(jt, from)
  structure(list(
    value = if (outcome == "answered") verdicts$value[[1L]] else NA_character_,
    outcome = outcome, mode = cfg$mode, verdicts = verdicts,
    degradation = if (outcome == "unresolved") .hr_degradation_codes[["judge_inconsistent"]]
                  else NA_character_,
    swap_checked = cfg$orders >= 2L, judge_cost = cost, model = cfg$model,
    candidates = cand$ids, config_hash = cfg$hash, trace = jt), class = "hr_judgement")
}

#' Candidates as text with ids, checked for the mode.
#' @noRd
judge_candidates <- function(candidates, mode) {
  if (is.list(candidates)) {
    one <- vapply(candidates, function(x) is.character(x) && length(x) == 1L, logical(1))
    if (!all(one)) {
      gr_abort("Each candidate must be one string.", class = "gr_bad_setting")
    }
    nm <- names(candidates)
    candidates <- vapply(candidates, identity, character(1))
    names(candidates) <- nm
  }
  if (!is.character(candidates) || anyNA(candidates) || !all(nzchar(trimws(candidates)))) {
    gr_abort("`candidates` must be non-blank strings with no NA.", class = "gr_bad_setting")
  }
  k <- length(candidates)
  need <- switch(mode, select = k >= 2L && k <= 26L, pairwise = k == 2L, grade = k == 1L)
  if (!need) {
    gr_abort(sprintf("Mode \"%s\" takes %s, not %d.", mode,
                     switch(mode, select = "2 to 26 candidates", pairwise = "exactly 2 candidates",
                            grade = "exactly 1 candidate"), k), class = "gr_bad_setting")
  }
  nm <- names(candidates)
  ids <- if (!is.null(nm) && !anyNA(nm) && all(nzchar(nm)) && !anyDuplicated(nm)) nm
         else as.character(seq_len(k))
  if (mode == "pairwise" && "tie" %in% ids) {
    gr_abort("A candidate cannot be named 'tie' in mode \"pairwise\": that is the verdict for a tie.",
             class = "gr_bad_setting")
  }
  list(text = unname(candidates), ids = ids)
}

#' The presentation orders: candidate positions in the order shown, or for
#' grade, c(1, 2) for reference first and c(2, 1) for response first.
#' @noRd
judge_orders <- function(mode, k, orders) {
  if (mode == "grade") return(list(c(1L, 2L), c(2L, 1L))[seq_len(orders)])
  if (orders == 2L) return(list(seq_len(k), rev(seq_len(k))))
  lapply(seq_len(orders) - 1L, function(s) c(seq_len(k)[seq_len(k) > s], seq_len(s)))
}

#' The default reply schema: a verdict from `allowed` and a reason.
#' @noRd
judge_schema <- function(allowed) {
  list(type = "object",
       properties = list(verdict = list(type = "string", enum = as.list(allowed)),
                         reason = list(type = "string")),
       required = list("verdict", "reason"), additionalProperties = FALSE)
}

#' The two messages of one request.
#' @noRd
judge_messages <- function(cfg, text, perm, reference, allowed) {
  text <- vapply(text, judge_quote_headings, "", USE.NAMES = FALSE)
  parts <- c(sprintf("Rubric:\n%s", cfg$rubric))
  if (cfg$mode == "grade") {
    blocks <- c(sprintf("Reference answer:\n%s", reference),
                sprintf("Response to grade:\n%s", text[[1L]]))
    parts <- c(parts, blocks[perm])
    if (!is.null(allowed)) {
      parts <- c(parts, sprintf("Allowed grades: %s.", paste(allowed, collapse = ", ")))
    }
  } else {
    if (!is.null(reference)) parts <- c(parts, sprintf("Reference:\n%s", reference))
    parts <- c(parts, sprintf("Candidate %s:\n%s", LETTERS[seq_along(perm)], text[perm]))
  }
  list(list(role = "system", content = cfg$prompt),
       list(role = "user", content = paste(parts, collapse = "\n\n")))
}

#' An answer with `> ` before each line that starts like a heading of
#' judge_messages(), so none of its lines passes for a section of the prompt.
#' Any other answer comes back as it is.
#' @noRd
judge_quote_headings <- function(text) {
  heading <- paste0("(^|[\r\n])([ \t]*(?:rubric|reference(?: answer)?|response to grade|",
                    "candidate [a-z]|allowed grades)[ \t]*:)")
  if (!grepl(heading, text, ignore.case = TRUE, perl = TRUE, useBytes = TRUE)) return(text)
  if (!validUTF8(text)) text <- to_utf8(text)
  gsub(heading, "\\1> \\2", text, ignore.case = TRUE, perl = TRUE)
}

#' What the steps a judgement added to `jt`, after the first `from`, cost.
#' @noRd
judge_steps_cost <- function(jt, from) {
  n <- length(jt$steps)
  steps <- if (n > from) jt$steps[seq.int(from + 1L, n)] else list()
  tmp <- hr_trace()
  tmp$steps <- steps
  cost <- hr_trace_cost(tmp)
  # Summed in doubles: an integer sum past 2,147,483,647 is NA.
  tok <- function(f) token_count(sum(vapply(steps, function(s) as_num1(s$tokens[[f]], 0), numeric(1))))
  # A request that failed before it sent a token costs nothing whatever
  # its model (hr_trace_cost()), so a missing price on its model leaves
  # the cost known and is not counted as unpriced.
  billed <- !(cost$priced %in% FALSE & cost$usd %in% 0)
  prices <- price_summary(cost$model[billed])
  list(usd = if (nrow(cost)) sum(cost$usd) else 0, tokens_in = tok("input"),
       tokens_out = tok("output"), calls = length(steps),
       # Where the prices came from, and the model(s) priced.
       priced = prices$priced, as_of = prices$as_of, certain = prices$certain,
       models = cost$model)
}

#' @rdname hr_judge
#' @export
print.hr_judgement <- function(x, ...) {
  cat(sprintf("<hr_judgement> %s, %s: %s\n", x$mode, x$outcome,
              if (identical(x$outcome, "answered")) x$value else "no verdict"))
  for (i in seq_len(nrow(x$verdicts))) {
    v <- x$verdicts[i, ]
    cat(sprintf("  order %d [%s]: %s\n", v$order, v$shown,
                if (v$ok) sprintf("%s -> %s", v$verdict, v$value) else paste("failed:", v$error)))
  }
  if (!isTRUE(x$swap_checked)) cat("  one order only: no swap check\n")
  jc <- x$judge_cost
  usd <- jc$usd
  models <- jc[["models", exact = TRUE]] %||% character(0)
  dated <- if (isTRUE(jc$priced)) price_as_of_text(jc$as_of) else ""
  missing <- models[!price_status(models)$priced]
  shown <- if (!is.na(usd)) {
    paste0(sprintf("$%.6f", usd), if (nzchar(dated)) paste0(", ", dated))
  } else if (length(missing)) {
    paste("unknown:", price_missing_text(missing))
  } else "unknown"
  cat(sprintf("  judge cost: %d call(s), %s\n", jc$calls, shown))
  invisible(x)
}

#' Validate a judge against blind human labels
#'
#' Compares a judge's binary decisions with blind human labels on the same
#' items and records how far they agree, for one judge configuration.
#' [hr_scorer_judge()] scores with a judge only when such a record exists for
#' its configuration and [hr_judge_valid()] says it still holds.
#'
#' The record gives, over every item with a human label:
#' * Cohen's kappa between judge and human, with a percentile bootstrap
#'   interval, and the full [hr_agreement()] set beside it (kappa is never
#'   read alone);
#' * sensitivity (the share of human positives the judge called positive) and
#'   specificity, with Wilson intervals, and the half-width of the
#'   sensitivity interval;
#' * the swap-inconsistency rate: the share of judged items whose verdict
#'   changed with the presentation order, with a Wilson interval (`NA` for a
#'   one-order judge). Swap inconsistency measures position bias.
#'
#' At least 50 human-positive and 50 human-negative items are required, and a
#' smaller sample is refused with an error of class `hr_judge_too_few_labels`.
#' A bare total is not enough: at 10% prevalence 100 labels hold 10
#' positives, and the sensitivity interval is then about plus or minus 0.3.
#' The minimums cannot be set below 50.
#'
#' Items the judge left unresolved or failed on (`judge` is `NA`) are scored
#' as the judge not calling them positive, which is how [hr_scorer_judge()]
#' counts them: an unresolved verdict is a wrong run there. Kappa,
#' sensitivity and specificity therefore describe the judge as the scorer
#' uses it, and items the judge cannot settle lower them rather than drop
#' out. The rates' denominators are the class sizes the minimums are checked
#' against. These items also count in the swap-inconsistency rate and are
#' reported in `n_unresolved`.
#'
#' The record is keyed by the configuration's hash. `hr_judge_valid()` is
#' `FALSE`, with the reason in `attr(, "reason")`, when the configuration
#' differs in any keyed part (model, mode, rubric, the package's prompt,
#' schema, orders, aggregation, positive grade), or when the record was
#' changed after it was made. For a record made in your session, that check
#' covers the fields `hash` covers: the configuration, the statistics,
#' `conf` and `validated_at`, not `B`, `seed`, the minimums, `positive`,
#' `labels_sha256` or `task`. A record read from a file with
#' [hr_judge_validation_read()] has `origin = "file"`. `hr_judge_valid()`
#' checks it by its `record_sha256` in place of `hash`, since JSON does not
#' keep the R types `hash` covers, and then compares its `config_hash` with
#' the configuration's hash in the same way. Printing a record shows its
#' origin, its task, the start of its `labels_sha256` and the start of the
#' `record_sha256` its file has, or would have once saved.
#'
#' Validation is binary. A judge built from an ordinal [hr_rubric()] is
#' validated on the collapse of its levels to positive (the rubric's
#' `pass_levels`) and negative (every other level): the record's `positive`
#' and `config$pass_levels` name the positive levels, and the print says
#' the scale was collapsed. Agreement on the full ordinal scale is not
#' measured.
#'
#' Register the agreement a given use needs before labelling, with
#' [hr_judge_registration()]: for example lower bounds on sensitivity and specificity and a swap-inconsistency rate
#' of at most 10%. This function measures; [hr_judge_admit()] reads the
#' record against the registration and says whether the judge is admitted.
#'
#' @section Label table:
#' `labels_sha256` is the SHA-256 of the label table as canonical JSON (see
#' "Files harnessr writes" in `vignette("sharing")`): one object holding each of
#' the columns `judge`, `human`, `consistent`, `outcome` and `config_hash`
#' that `labels` has, each as an array of its values in row order, rows
#' without a human label included. Other columns are left out. A factor is
#' written as its text, so `TRUE` and `"TRUE"` are different values but a
#' factor and a character column with the same text are not.
#' [hr_judge_validation_check()] compares it with a table you are given.
#'
#' @section Weighted samples:
#' A review sample that gives some strata a larger share than others (an
#' equal allocation, or one weighted to the judge's rare verdicts) holds each
#' item with its own probability. The Wilson intervals count every labelled
#' item once, so they describe the sample. With `inclusion_prob` the record
#' also holds `sensitivity_weighted` and `specificity_weighted`: the
#' design-weighted ratio estimates of [hr_ht_estimate()] (`estimand =
#' "ratio"`), with a bootstrap interval under `B`, `conf` and `seed`, which
#' estimate the rates over the population the sample was drawn from. The
#' print labels them as weighted. When the judge is right, or wrong, on
#' every item of a class, every bootstrap replicate is the same and the
#' interval would have no width; the record then holds the Wilson interval
#' at the class's effective sample size, `sum(w)^2 / sum(w^2)` with
#' `w = 1 / inclusion_prob`.
#'
#' Constant probabilities weight every item alike, so the weighted ratios
#' equal the plain rates and the record is the one made without
#' `inclusion_prob`. A probability of `NA` marks a row from outside a
#' probability sample, such as an item a signal routed to a person, and is
#' refused with an error of class `hr_judge_triage_sample`: such labels can
#' show how a judge does on hard items, but they cannot be weighted to the
#' population.
#'
#' @section Human ceiling:
#' A claim that a judge can stand in for people needs to know how well people
#' agree with each other, the ceiling a judge is compared with. `ceiling`
#' holds people's scores; the items two or more raters scored are the
#' double-labelled subset, and items one rater scored are ignored. Each score
#' is collapsed to positive or negative as `labels` is (one of `positive`, or
#' of the rubric's pass levels), so the ceiling and the judge's kappa are on
#' one binary scale. The two kappas still use different labels and items: the
#' judge's `kappa` is against the `human` column over every labelled item,
#' often a consensus or adjudicated label, and the human kappa is one rater
#' against the other on the double-labelled items. Agreement with a cleaned
#' consensus label is usually higher than agreement between two people.
#'
#' - When one fixed pair of raters scored every double-labelled item, the
#'   record gains `human_kappa`, Cohen's kappa between the two with a
#'   bootstrap interval under `B`, `conf` and `seed`, from [hr_agreement()].
#' - When the raters rotate (a different pair on some items, or three or more
#'   on one), no kappa between one pair exists. The record gains
#'   `human_alpha`, Krippendorff's alpha among all of them, and the print
#'   labels it as alpha and says the ceiling is not tested.
#'
#' Either way the record gains `ceiling_design` (`"fixed pair"` or
#' `"rotating"`), `n_ceiling` (double-labelled items) and `ceiling_raters`
#' (the pair, or every rater of the subset, in the order they first appear).
#' Fewer than 30 double-labelled items are refused with an error of class
#' `hr_judge_ceiling_too_small`. Under 50, the size the ceiling design asks
#' for, the print flags the ceiling and shows the width of its interval:
#' about plus or minus 0.2 even at 50. With a rubric configuration the scores
#' must carry the same `rubric_sha256`, or the call stops with
#' `hr_scores_rubric_mismatch`.
#'
#' @param judge_config An [hr_judge_config()].
#' @param labels A data frame with one row per item and the columns
#' \describe{
#'   \item{`judge`}{The judge's decision: `positive` or another value, `NA`
#'     when it was unresolved or failed.}
#'   \item{`human`}{The blind human label on the same scale; rows with `NA`
#'     or a blank are left out. Labels given as grades that are not among the
#'     configuration's grades count as negative, with a warning.}
#'   \item{`consistent`}{Optional. `FALSE` where the judge's verdict changed
#'     with the order.}
#'   \item{`outcome`}{Optional, used when `consistent` is absent: the
#'     judgement's outcome; `"unresolved"` marks an inconsistent item and
#'     `"failed"` an item with no swap check. With neither column, every `NA`
#'     in `judge` is taken as inconsistent.}
#'   \item{`config_hash`}{Optional. If given, every row must carry the
#'     configuration's hash: labels on another configuration's outputs are
#'     refused.}
#' }
#'   Columns are matched by their exact names, and other columns are ignored:
#'   a column named `consistently_long` is not read as `consistent`.
#' @param n_pos_min,n_neg_min The fewest human-positive and human-negative
#'   items accepted; 50 or more.
#' @param positive The value of `judge` and `human` that counts as positive.
#'   Both columns must be on one scale: when no resolved `judge` value occurs
#'   in `human` (logical judge calls beside `"pass"`/`"fail"` labels, say),
#'   the call stops with `gr_bad_setting`.
#'   `NULL` (the default) takes the configuration's positive grade (such as
#'   `"pass"`), or every pass level of its rubric object, when the
#'   configuration is in mode `"grade"` and the `judge` or `human` column
#'   holds text, and `TRUE` otherwise. With a rubric object, a numeric
#'   column holds grades too, so integer grades read back with
#'   `utils::read.csv()` count every pass level as positive.
#' @param B Bootstrap resamples for the kappa interval.
#' @param conf Confidence level of every interval.
#' @param seed Seed for the bootstrap.
#' @param task Optional. One string naming the task the labels come from,
#'   stored in the record and printed. [hr_judge_valid()] does not compare
#'   it with anything: a record made on one task is accepted on another.
#' @param inclusion_prob Optional. The inclusion probability of each row of
#'   `labels`, in (0, 1], as [hr_review_sample()] draws them. See "Weighted
#'   samples".
#' @param ceiling Optional. An [hr_scores()] table of people's scores that
#'   holds the double-labelled items, on the scale of `labels`. See "Human
#'   ceiling".
#' @param registration Optional. The [hr_judge_registration()] made before
#'   the labelling. Its `record_sha256` is stored in the record as
#'   `registration_sha256`, so [hr_judge_admit()] can tell whether it is
#'   given the registration the record was made under. If `labels`
#'   carries the import time of its scores, as [hr_scores_judge_labels()]
#'   gives it, the record keeps it too, as `labels_imported_utc`, so
#'   admission can tell whether the registration came first. Without
#'   `registration` the record keeps no import time.
#' @param cluster Optional. The cluster of each row of `labels`, such as the
#'   document or repository an item comes from, with no `NA`. Items from one
#'   cluster are not independent, and intervals that treat them as
#'   independent are too narrow. With `cluster` the record gains
#'   `clustered`: kappa, sensitivity and specificity with percentile
#'   intervals from a bootstrap that resamples whole clusters (`B`
#'   resamples, `seed`), and the number of clusters. A statistic that is the
#'   same in every resample, such as the sensitivity of a judge with no
#'   misses, has `NA` bounds: the bootstrap gives no interval there. The other fields, and
#'   `hash`, which covers the fields from `config_hash` to `validated_at`,
#'   are as without it. [hr_judge_validation_save()] writes `clustered` to
#'   the file, so a record made with `cluster` has a different
#'   `record_sha256` from one made without it.
#' @param validation An `hr_judge_validation`.
#' @param x An `hr_judge_validation`.
#' @param ... Ignored.
#' @return `hr_judge_validate()` returns an object of class
#'   `hr_judge_validation`: a list of `config_hash`, `config` (the keyed
#'   parts), `n` (items with a human label), `n_pos`, `n_neg`, `n_unresolved`,
#'   `n_dropped` (rows without a human label), `kappa`, `sensitivity` and
#'   `specificity` (one-row data frames: `estimate`, `lower`, `upper`, and
#'   `n` for the rates), `sens_halfwidth`, `swap_inconsistency` (`x`, `n`,
#'   `estimate`, `lower`, `upper`), `agreement` (the [hr_agreement()]
#'   object), `conf`, `validated_at` (UTC), `B`, `seed`, `n_pos_min`,
#'   `n_neg_min`, `positive` (the value or values counted as positive, after
#'   the default is resolved), `labels_sha256` (the SHA-256 of the label
#'   table, see "Label table"), `task` when given, `sensitivity_weighted`
#'   and `specificity_weighted` when the inclusion probabilities vary (one-row
#'   data frames: `estimate`, `lower`, `upper` and `n`), with `ceiling`
#'   `ceiling_design`, `n_ceiling`, `ceiling_raters` and `human_kappa` or
#'   `human_alpha` (one-row data frames: `estimate`, `lower` and `upper`),
#'   `clustered` with `cluster` (a data frame: `statistic`, `estimate`,
#'   `lower`, `upper` and `clusters`),
#'   `registration_sha256` with `registration`, and with it
#'   `labels_imported_utc` when `labels` carries an `imported_utc` attribute
#'   (as [hr_scores_judge_labels()] gives it, from the scores), `origin`
#'   (`"session"`) and
#'   `hash`. `hash` covers the fields from `config_hash` to
#'   `validated_at`, as it did before the fields after `validated_at` were
#'   added. `hr_judge_valid()` returns `TRUE` or `FALSE`.
#' @references
#' Cohen, J. (1960). A coefficient of agreement for nominal scales.
#' *Educational and Psychological Measurement*, 20(1), 37-46.
#' \doi{10.1177/001316446002000104}
#'
#' Hayes, A. F. and Krippendorff, K. (2007). Answering the call for a
#' standard reliability measure for coding data. *Communication Methods and
#' Measures*, 1(1), 77-89. \doi{10.1080/19312450709336664}
#'
#' Wilson, E. B. (1927). Probable inference, the law of succession, and
#' statistical inference. *Journal of the American Statistical Association*,
#' 22(158), 209-212. \doi{10.1080/01621459.1927.10502953}
#' @seealso [hr_judge()], [hr_scorer_judge()], [hr_judge_ppi()],
#'   `vignette("judges")`, section "Validating a judge"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
#'                        mode = "grade")
#' set.seed(3)
#' human <- rep(c(TRUE, FALSE), c(60, 60))
#' judge <- ifelse(runif(120) < 0.9, human, !human)
#' judge[c(5, 70)] <- NA   # two items unresolved
#' v <- hr_judge_validate(cfg, data.frame(judge = judge, human = human), B = 200)
#' v
#' hr_judge_valid(v, cfg)
#' # A new rubric voids the record.
#' cfg2 <- hr_judge_config("mock-model", "Is the response right?", mode = "grade")
#' hr_judge_valid(v, cfg2)
hr_judge_validate <- function(judge_config, labels, n_pos_min = 50, n_neg_min = 50,
                              positive = NULL, B = 2000, conf = 0.95, seed = 1, task = NULL,
                              inclusion_prob = NULL, ceiling = NULL, registration = NULL,
                              cluster = NULL) {
  plain_args()
  check_judge_config(judge_config)
  cluster <- plain_int64(cluster)
  if (!is.null(cluster) && (!is.data.frame(labels) || length(cluster) != nrow(labels) ||
                            unnamed_cluster(cluster))) {
    gr_abort("`cluster` must give the cluster of every row of `labels`, with no NA or blank.",
             class = "gr_bad_setting")
  }
  if (!is.null(task) && (!is.character(task) || length(task) != 1L || is.na(task) ||
                         !nzchar(trimws(task)))) {
    gr_abort("`task` must be one non-blank string, or NULL.", class = "gr_bad_setting")
  }
  validation_check_pi(inclusion_prob, labels)
  if (!is.null(registration)) registration_check_intact(registration)
  parts <- list(mode = judge_config$mode, orders = judge_config$orders,
                positive = judge_config$positive,
                pass_levels = judge_config[["pass_levels", exact = TRUE]],
                levels = judge_config$rubric_object$levels, hash = judge_config$hash,
                grades = judge_config[["grades", exact = TRUE]])
  stats <- validation_stats(parts, labels, n_pos_min = n_pos_min, n_neg_min = n_neg_min,
                            positive = positive, B = B, conf = conf, seed = seed)
  rec <- c(list(config_hash = judge_config$hash,
                config = unclass(judge_config)[judge_key_parts(judge_config)]),
           stats$fields,
           list(validated_at = utc_stamp(Sys.time()),
                B = as.integer(B), seed = seed, n_pos_min = as.integer(n_pos_min),
                n_neg_min = as.integer(n_neg_min), positive = stats$positive,
                labels_sha256 = stats$labels_sha256))
  if (!is.null(task)) rec$task <- task
  if (!is.null(cluster)) {
    rec$clustered <- validation_clustered(cluster[stats$keep], stats$pos_j, stats$pos_h,
                                          B = B, conf = conf, seed = seed)
  }
  rec <- c(rec, validation_weighted(inclusion_prob, stats, B = B, conf = conf, seed = seed),
           validation_ceiling(ceiling, stats$positive, judge_config, B = B, conf = conf,
                              seed = seed))
  # The import time is kept only under a registration, the one case
  # admission compares it with, so a default record stays the one made
  # before the field existed.
  if (!is.null(registration)) {
    imported <- attr(labels, "imported_utc", exact = TRUE)
    if (is.character(imported) && length(imported) == 1L && !is.na(imported)) {
      rec$labels_imported_utc <- imported
    }
    rec$registration_sha256 <- registration$record_sha256
  }
  rec$origin <- "session"
  rec$hash <- validation_hash(rec)
  structure(rec, class = "hr_judge_validation")
}

#' Kappa, sensitivity and specificity with cluster bootstrap percentile
#' intervals: each resample draws whole clusters with replacement (as
#' cluster_counts() draws them) and recomputes the three from the 2 x 2
#' table of the drawn items. A resample with no positive or no negative item
#' gives NA for the rate it cannot compute and is left out of that rate's
#' interval. A statistic that is the same in every resample gets no interval
#' (NA): one with no width is no evidence that its value is known.
#' @noRd
validation_clustered <- function(cluster, pos_j, pos_h, B, conf, seed) {
  cl <- as.character(cluster)
  ids <- unique(cl)
  if (length(ids) < 2L) {
    gr_abort("`cluster` must hold at least two clusters among the labelled rows.",
             class = "gr_bad_setting")
  }
  cell <- cbind(tp = pos_j & pos_h, fn = !pos_j & pos_h, fp = pos_j & !pos_h,
                tn = !pos_j & !pos_h)
  sums <- rowsum(cell * 1, factor(cl, levels = ids))
  stats3 <- function(m) {
    tp <- m[, 1]; fn <- m[, 2]; fp <- m[, 3]; tn <- m[, 4]
    n <- tp + fn + fp + tn
    po <- (tp + tn) / n
    pe <- ((tp + fn) * (tp + fp) + (tn + fp) * (tn + fn)) / n^2
    cbind(kappa = ifelse(pe < 1, (po - pe) / (1 - pe), NA_real_),
          sensitivity = ifelse(tp + fn > 0, tp / (tp + fn), NA_real_),
          specificity = ifelse(tn + fp > 0, tn / (tn + fp), NA_real_))
  }
  est <- stats3(matrix(colSums(sums), nrow = 1L))
  counts <- with_private_rng(seed, cluster_counts(length(ids), B))
  boot <- stats3(counts %*% sums)
  alpha <- (1 + c(-conf, conf)) / 2
  rows <- lapply(colnames(est), function(s) {
    v <- boot[, s]
    q <- if (all(is.na(v)) || diff(range(v, na.rm = TRUE)) < 1e-12) c(NA_real_, NA_real_)
         else stats::quantile(v, alpha, names = FALSE, na.rm = TRUE, type = 7)
    data.frame(statistic = s, estimate = unname(est[1, s]), lower = q[1], upper = q[2],
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  out$clusters <- length(ids)
  out
}

#' The label columns a validation reads, by exact name, in this order.
#' @noRd
.hr_validation_label_cols <- c("judge", "human", "consistent", "outcome", "config_hash")

#' The label table a validation used, as canonical JSON writes it: an object
#' holding each column of `.hr_validation_label_cols` that `labels` has, as an
#' array of its values in row order. A factor or a classed column is written
#' as its text, and a number that is not finite as its text too, since
#' canonical JSON has no form for one. `labels_sha256` is its SHA-256.
#' @noRd
validation_label_table <- function(labels) {
  cols <- intersect(.hr_validation_label_cols, names(labels))
  out <- lapply(cols, function(nm) {
    v <- int64_text(labels[[nm]])
    if (is.factor(v) || !is.null(attr(v, "class", exact = TRUE)) ||
        !(is.logical(v) || is.numeric(v) || is.character(v)) ||
        (is.double(v) && any(is.nan(v) | is.infinite(v)))) {
      v <- as.character(v)
    }
    I(as.vector(unname(v)))
  })
  if (!length(out)) return(stats::setNames(list(), character(0)))
  stats::setNames(out, cols)
}

#' Stop unless the settings of a validation are usable: `conf` strictly
#' between 0 and 1, `B` a whole number of resamples, `seed` one number and
#' each minimum a whole number of at least 50.
#' @noRd
validation_check_settings <- function(n_pos_min, n_neg_min, B, conf, seed) {
  check_conf(conf)
  check_boot(B, seed)
  mins <- list(n_pos_min = n_pos_min, n_neg_min = n_neg_min)
  for (nm in names(mins)) {
    v <- mins[[nm]]
    if (!is.numeric(v) || length(v) != 1L || is.na(v) || v != round(v) || v < 50) {
      gr_abort(sprintf(paste0("`%s` must be a whole number of at least 50: fewer items per ",
                              "class leave the sensitivity and specificity intervals too ",
                              "wide to validate a judge."), nm), class = "gr_bad_setting")
    }
  }
  invisible(TRUE)
}

#' The statistics of a validation record from a label table: what
#' hr_judge_validate() records and hr_judge_validation_check() recomputes.
#'
#' `parts` names the configuration: `mode`, `orders`, `positive` (the
#' positive grade), `pass_levels` and `levels` (of a rubric object, or
#' `NULL`) and `hash`. `positive` is the caller's choice, `NULL` to resolve
#' it as hr_judge_validate() documents. `resolved`, when given, is the
#' positive value or values to use as they are, as a stored record holds
#' them.
#' @return A list of `fields` (the record's statistics, from `n` to `conf`),
#'   `positive` (the resolved value or values) and `labels_sha256`.
#' @noRd
validation_stats <- function(parts, labels, n_pos_min = 50, n_neg_min = 50, positive = NULL,
                             B = 2000, conf = 0.95, seed = 1, resolved = NULL) {
  validation_check_settings(n_pos_min, n_neg_min, B, conf, seed)
  n_pos_min <- as.integer(min(n_pos_min, .Machine$integer.max))
  n_neg_min <- as.integer(min(n_neg_min, .Machine$integer.max))
  if (!is.data.frame(labels) || !all(c("judge", "human") %in% names(labels))) {
    gr_abort("`labels` must be a data frame with columns `judge` and `human`.",
             class = "gr_bad_setting")
  }
  # Columns by exact name: `$` on a data frame would take `consistently_long`
  # for a missing `consistent`.
  column <- function(nm) if (nm %in% names(labels)) plain_int64(labels[[nm]]) else NULL
  pass_levels <- parts$pass_levels
  by_pass_levels <- by_grade <- FALSE
  if (!is.null(resolved)) {
    positive <- resolved
    by_pass_levels <- !is.null(pass_levels) && identical(as.character(positive),
                                                         as.character(pass_levels))
  } else if (is.null(positive)) {
    # Labels copied from grade-mode judgements carry the grade text, so the
    # configuration's positive grade is the natural default there.
    # With a rubric object, every pass level counts as positive, and
    # numeric grades (a 5:1 scale read back by read.csv()) are grades too.
    texty <- function(v) {
      is.character(v) || is.factor(v) || (!is.null(pass_levels) && is.numeric(v))
    }
    grade_text <- identical(parts$mode, "grade") &&
      (texty(column("judge")) || texty(column("human")))
    pass <- pass_levels %||% parts$positive
    positive <- if (grade_text && !is.null(pass)) pass else TRUE
    by_pass_levels <- grade_text && !is.null(pass_levels)
    by_grade <- grade_text && !is.null(pass)
  } else if (length(positive) != 1L || is.na(positive)) {
    gr_abort("`positive` must be one value.", class = "gr_bad_setting")
  } else {
    by_grade <- identical(parts$mode, "grade") && as.character(positive) %in% parts[["grades"]]
  }
  if (!is.null(column("config_hash"))) {
    h <- as.character(column("config_hash"))
    if (anyNA(h) || !all(vapply(unique(h), hash_same, NA, parts$hash))) {
      gr_abort(paste0("Some rows of `labels` were judged under another configuration (their ",
                      "`config_hash` differs). A validation holds for one configuration only."),
               class = "hr_judge_config_mismatch")
    }
  }
  human <- blank_label_na(column("human"))
  keep <- !is.na(human)
  n_dropped <- sum(!keep)
  pos_h <- as.character(human[keep]) %in% as.character(positive)
  judge <- blank_label_na(column("judge"))[keep]
  resolved_j <- !is.na(judge)
  # An unresolved or failed verdict is not a positive call, as in the scorer.
  pos_j <- resolved_j & as.character(judge) %in% as.character(positive)
  n_pos <- sum(pos_h); n_neg <- sum(!pos_h)
  if (n_pos == 0L && length(pos_h)) {
    seen <- unique(as.character(human[keep]))
    quoted <- function(v) paste(encodeString(as.character(v), quote = "\""), collapse = ", ")
    msg <- if (by_pass_levels) {
      sprintf(paste0("No `human` label is one of the rubric's pass levels (%s); the labels ",
                     "hold %s. Give `judge` and `human` as the rubric's levels, as text or ",
                     "numbers."), quoted(positive), quoted(utils::head(seen, 5)))
    } else if (!is.null(pass_levels)) {
      sprintf(paste0("No `human` label equals `positive` (%s); the labels hold %s. With a ",
                     "rubric object, give `judge` and `human` as the rubric's levels (%s) ",
                     "and leave `positive` `NULL`, so every pass level counts as positive."),
              quoted(positive), quoted(utils::head(seen, 5)),
              quoted(parts$levels %||% pass_levels))
    } else {
      sprintf(paste0("No `human` label equals `positive` (%s); the labels hold %s. ",
                     "Set `positive` to the value that marks a positive item."),
              quoted(positive), quoted(utils::head(seen, 5)))
    }
    # No positive label is also too few of them, which the check reports.
    gr_abort(msg, class = c("hr_judge_too_few_labels", "gr_bad_setting"))
  }
  # Read against the configuration's own grades, a label that is not one of
  # them ("Pass", "unclear", 7 on a scale of 5) counts as negative. That can
  # be what the person meant, so it is said and not refused.
  grades <- parts[["grades", exact = TRUE]]
  if (by_grade && !is.null(grades)) {
    off <- setdiff(as.character(human[keep]), as.character(grades))
    if (length(off)) {
      quoted <- function(v) paste(encodeString(as.character(v), quote = "\""), collapse = ", ")
      gr_warn(sprintf(paste0("%d `human` label(s) are not among the judge's grades (%s) and ",
                             "count as negative: %s. Correct the spelling, or set to `NA` a ",
                             "row no person decided."),
                      sum(as.character(human[keep]) %in% off), quoted(grades),
                      quoted(utils::head(off, 5))), class = "hr_label_off_scale")
    }
  }
  # A judge column on another scale than `human` (TRUE/FALSE beside
  # "pass"/"fail") would never equal `positive` and count as all negative.
  seen_j <- unique(as.character(judge[resolved_j]))
  seen_h <- unique(as.character(human[keep]))
  if (length(seen_j) && length(seen_h) && !any(seen_j %in% seen_h)) {
    gr_abort(sprintf(paste0("No resolved `judge` value occurs in `human`: the judge column ",
                            "holds %s and the human column %s. Put both columns on one ",
                            "scale."),
                     paste(encodeString(utils::head(seen_j, 5), quote = "\""), collapse = ", "),
                     paste(encodeString(utils::head(seen_h, 5), quote = "\""), collapse = ", ")),
             class = "gr_bad_setting")
  }
  if (n_pos < n_pos_min || n_neg < n_neg_min) {
    gr_abort(sprintf(paste0("A judge is validated on at least %d human-positive and %d ",
                            "human-negative items; `labels` has %d and %d. Label more items ",
                            "of the smaller class."), n_pos_min, n_neg_min, n_pos, n_neg),
             class = "hr_judge_too_few_labels")
  }
  if (sum(resolved_j) < 2L) {
    gr_abort("The judge resolved fewer than two of the labelled items.",
             class = "hr_judge_too_few_labels")
  }
  # Inconsistent items: from `consistent`, else from the outcome, else every
  # unresolved verdict. A one-order judge has no swap check at all.
  swap <- data.frame(x = NA_integer_, n = NA_integer_, estimate = NA_real_, lower = NA_real_,
                     upper = NA_real_)
  if (parts$orders >= 2L) {
    if (!is.null(column("consistent"))) {
      cons <- as.logical(column("consistent")[keep])
      checked <- !is.na(cons)
      bad <- !cons[checked]
    } else if (!is.null(column("outcome"))) {
      oc <- as.character(column("outcome")[keep])
      checked <- oc %in% c("answered", "unresolved")
      bad <- oc[checked] == "unresolved"
    } else {
      bad <- !resolved_j
    }
    if (length(bad)) {
      w <- hr_prop_ci(sum(bad), length(bad), conf = conf)
      swap <- data.frame(x = as.integer(sum(bad)), n = as.integer(length(bad)),
                         estimate = w$est, lower = w$lower, upper = w$upper)
    }
  }
  lv <- c("positive", "negative")
  as_class <- function(p) factor(ifelse(p, "positive", "negative"), levels = lv)
  ag <- hr_agreement(as_class(pos_j), as_class(pos_h),
                     positive = "positive", B = B, conf = conf, seed = seed)
  pick <- function(stat, n) {
    r <- ag$stats[ag$stats$statistic == stat, ]
    out <- data.frame(estimate = r$estimate, lower = r$lower, upper = r$upper)
    if (!missing(n)) out$n <- as.integer(n)
    out
  }
  sens <- pick("sensitivity", n_pos)
  fields <- list(
    n = as.integer(sum(keep)), n_pos = as.integer(n_pos), n_neg = as.integer(n_neg),
    n_unresolved = as.integer(sum(!resolved_j)), n_dropped = as.integer(n_dropped),
    kappa = pick("kappa"), sensitivity = sens,
    specificity = pick("specificity", n_neg),
    sens_halfwidth = (sens$upper - sens$lower) / 2,
    swap_inconsistency = swap, agreement = ag, conf = conf)
  list(fields = fields, positive = positive,
       labels_sha256 = canonical_sha256(validation_label_table(labels)),
       keep = keep, pos_h = pos_h, pos_j = pos_j)
}

#' Stop unless `inclusion_prob` is `NULL` or one probability in (0, 1] per
#' row of `labels`. An `NA` marks a row from outside a probability sample,
#' such as an item a signal routed to a person, and is refused.
#' @noRd
validation_check_pi <- function(inclusion_prob, labels) {
  if (is.null(inclusion_prob)) return(invisible(NULL))
  n <- if (is.data.frame(labels)) nrow(labels) else NA_integer_
  if (!is.numeric(inclusion_prob) || (!is.na(n) && length(inclusion_prob) != n)) {
    gr_abort(sprintf("`inclusion_prob` must be numeric with one value per row of `labels` (%s).",
                     if (is.na(n)) "a data frame" else n), class = "gr_bad_setting")
  }
  if (anyNA(inclusion_prob)) {
    gr_abort(sprintf(paste0("`inclusion_prob` is NA for %d row(s). A row without an inclusion ",
                            "probability did not come from a probability sample (a triage ",
                            "sample, say), and its labels cannot be weighted to the ",
                            "population. Validate on rows drawn with known probabilities."),
                     sum(is.na(inclusion_prob))),
             class = c("hr_judge_triage_sample", "gr_bad_setting"))
  }
  if (any(inclusion_prob <= 0 | inclusion_prob > 1)) {
    gr_abort("Every value of `inclusion_prob` must be in (0, 1].", class = "gr_bad_setting")
  }
  invisible(NULL)
}

#' The fewest double-labelled items a human ceiling is measured on, and the
#' number the ceiling design asks for. Below 30 an agreement coefficient is
#' too unstable to compare with (as for alpha, core-stats-alpha.R); at 50
#' the kappa interval is still about plus or minus 0.2.
#' @noRd
.hr_ceiling_min_items <- 30L
#' @noRd
.hr_ceiling_design_items <- 50L

#' The human ceiling of a validation: agreement between people on the
#' double-labelled items of `ceiling`, on the binary collapse the validation
#' uses (a score is positive when it is one of `positive`). One fixed pair of
#' raters gives Cohen's kappa; raters that rotate over the items give
#' Krippendorff's alpha, and no kappa.
#' @noRd
validation_ceiling <- function(ceiling, positive, judge_config, B, conf, seed) {
  if (is.null(ceiling)) return(list())
  if (!inherits(ceiling, "hr_scores")) {
    gr_abort(paste("`ceiling` must be an hr_scores() table holding the double-labelled",
                   "items, or NULL."), class = "gr_bad_setting")
  }
  scores_check_table(ceiling)
  cfg_sha <- judge_config[["rubric_sha256", exact = TRUE]]
  sc_sha <- attr(ceiling, "rubric_sha256", exact = TRUE)
  if (!is.null(cfg_sha) && !identical(sc_sha, cfg_sha)) {
    gr_abort(sprintf(paste("The judge grades against a rubric (rubric_sha256 %s), but the",
                           "`ceiling` scores were %s. Read them with hr_scores(scale = rubric)",
                           "using the same rubric."), substr(cfg_sha, 1, 12),
                     if (is.null(sc_sha)) "not checked against one" else
                       sprintf("given on another (%s)", substr(sc_sha, 1, 12))),
             class = c("hr_scores_rubric_mismatch", "gr_bad_setting"))
  }
  items <- unique(ceiling$item_id)
  raters_of <- split(ceiling$rater_id, factor(ceiling$item_id, levels = items))
  double <- items[lengths(raters_of) >= 2L]
  n_c <- length(double)
  if (n_c < .hr_ceiling_min_items) {
    gr_abort(sprintf(paste0("`ceiling` holds %d item(s) scored by two or more raters. The human ",
                            "ceiling needs at least %d, and the design asks for %d: fewer ",
                            "leave the agreement between people too uncertain to compare a ",
                            "judge with."), n_c, .hr_ceiling_min_items,
                     .hr_ceiling_design_items),
             class = c("hr_judge_ceiling_too_small", "gr_bad_setting"))
  }
  in_double <- ceiling$item_id %in% double
  pos <- as.character(ceiling$value[in_double]) %in% as.character(positive)
  if (!any(pos)) {
    gr_abort(sprintf(paste("No double-labelled score in `ceiling` is one of the positive values",
                           "the validation uses (%s). Give the ceiling on the scale of",
                           "`labels`."),
                     paste(encodeString(as.character(positive), quote = "\""), collapse = ", ")),
             class = "gr_bad_setting")
  }
  sets <- vapply(raters_of[double], function(r) paste(sort(r), collapse = "\r"), character(1))
  pairs <- all(lengths(raters_of[double]) == 2L) && length(unique(sets)) == 1L
  cls <- factor(ifelse(pos, "positive", "negative"), levels = c("positive", "negative"))
  ids <- ceiling$item_id[in_double]
  who <- ceiling$rater_id[in_double]
  raters <- unique(who)
  pick <- function(ag, stat) {
    r <- ag$stats[ag$stats$statistic == stat, ]
    data.frame(estimate = r$estimate, lower = r$lower, upper = r$upper)
  }
  if (pairs) {
    x <- cls[who == raters[1]][match(double, ids[who == raters[1]])]
    y <- cls[who == raters[2]][match(double, ids[who == raters[2]])]
    ag <- hr_agreement(x, y, B = B, conf = conf, seed = seed)
    return(list(ceiling_design = "fixed pair", n_ceiling = as.integer(n_c),
                ceiling_raters = raters, human_kappa = pick(ag, "kappa")))
  }
  m <- matrix(NA_character_, nrow = n_c, ncol = length(raters))
  m[cbind(match(ids, double), match(who, raters))] <- as.character(cls)
  ag <- hr_agreement(coders = m, B = B, conf = conf, seed = seed)
  list(ceiling_design = "rotating", n_ceiling = as.integer(n_c), ceiling_raters = raters,
       human_alpha = pick(ag, "Krippendorff's alpha"))
}

#' The design-weighted sensitivity and specificity, as ratios of
#' Horvitz-Thompson totals, when the inclusion probabilities vary over the
#' labelled rows. With `NULL` or constant probabilities every item has the
#' same weight, the weighted ratios equal the plain rates, and nothing is
#' added to the record.
#' @noRd
validation_weighted <- function(inclusion_prob, stats, B, conf, seed) {
  if (is.null(inclusion_prob)) return(list())
  pi <- inclusion_prob[stats$keep]
  if (length(unique(pi)) <= 1L) return(list())
  one <- function(y, den, n) {
    e <- hr_ht_estimate(as.numeric(y), pi, estimand = "ratio", den = as.numeric(den),
                        B = B, conf = conf, seed = seed)
    lower <- e$lower
    upper <- e$upper
    # A judge right, or wrong, on every item of the class gives the same
    # ratio in every bootstrap replicate, so hr_ht_estimate() gives no
    # interval: that is no evidence the rate is exactly 0 or 1. The interval is
    # then the Wilson one at the class's effective sample size (Kish), which
    # is never narrower than the plain Wilson interval of the same rate.
    if (B > 0 && is.finite(e$estimate) && is.na(lower)) {
      w <- 1 / pi[as.logical(den)]
      n_eff <- sum(w)^2 / sum(w^2)
      z2 <- stats::qnorm(1 - (1 - conf) / 2)^2
      mid <- (e$estimate + z2 / (2 * n_eff)) / (1 + z2 / n_eff)
      half <- sqrt(z2 * (e$estimate * (1 - e$estimate) / n_eff + z2 / (4 * n_eff^2))) /
        (1 + z2 / n_eff)
      lower <- max(0, mid - half)
      upper <- min(1, mid + half)
    }
    data.frame(estimate = e$estimate, lower = lower, upper = upper, n = as.integer(n))
  }
  pos_h <- stats$pos_h
  pos_j <- stats$pos_j
  list(sensitivity_weighted = one(pos_j & pos_h, pos_h, sum(pos_h)),
       specificity_weighted = one(!pos_j & !pos_h, !pos_h, sum(!pos_h)))
}

#' The content hash of a validation record: everything but the hash and the
#' agreement object, whose figures the record repeats.
#' @noRd
validation_hash <- function(rec) {
  x <- unclass(rec)[c("config_hash", "config", "n", "n_pos", "n_neg", "n_unresolved",
                      "n_dropped", "kappa", "sensitivity", "specificity", "sens_halfwidth",
                      "swap_inconsistency", "conf", "validated_at")]
  x <- lapply(x, function(v) if (is.data.frame(v)) as.list(v) else v)
  # Persisted validation records use the original numeric encoding. An integer64
  # was its raw bits in it when 'bit64' was not loaded: compare with hash_same().
  hr_hash(x, exact = FALSE)
}

#' @rdname hr_judge_validate
#' @export
hr_judge_valid <- function(validation, judge_config) {
  no <- function(why) structure(FALSE, reason = why)
  # A session record is checked by its hash, a record read from a file by its
  # record_sha256: JSON does not keep the R types the hash covers.
  intact <- validation_intact(validation)
  if (!isTRUE(intact)) return(no(intact))
  if (!inherits(judge_config, "hr_judge_config") ||
      !hash_same(judge_config_hash(judge_config), judge_config$hash)) {
    return(no("`judge_config` is not an unchanged hr_judge_config()"))
  }
  if (!hash_same(judge_config$hash, validation$config_hash)) {
    now <- unclass(judge_config)[judge_key_parts(judge_config)]
    then <- validation$config
    parts <- union(names(now), names(then))
    from_file <- identical(validation$origin, "file")
    same <- function(a, b) {
      if (!from_file) return(identical(hr_hash(a), hr_hash(b)))
      as_text <- function(v) {
        tryCatch(canonical_json(validation_plain(v)), error = function(e) NA_character_)
      }
      identical(as_text(a), as_text(b))
    }
    diff <- parts[!vapply(parts, function(p) same(now[[p]], then[[p]]), logical(1))]
    return(no(sprintf("the judge configuration changed since validation (%s)",
                      if (length(diff)) paste(diff, collapse = ", ") else "hash")))
  }
  TRUE
}

#' @rdname hr_judge_validate
#' @export
print.hr_judge_validation <- function(x, ...) {
  f <- function(r) sprintf("%.3f [%.3f, %.3f]", r$estimate, r$lower, r$upper)
  # A bootstrap interval can be missing; the line then says why.
  fb <- function(r) {
    if (!is.na(r$lower)) return(f(r))
    sprintf("%.3f, no interval %s", r$estimate, no_interval_why(x$B))
  }
  # A record read from a file can hold any text in these fields: show control
  # and bidi characters and line ends as escapes, so the header stays one line.
  one_line <- function(s) {
    if (!is.character(s) || length(s) != 1L || is.na(s)) {
      return(encodeString(paste(format(s), collapse = " ")))
    }
    gsub("\n", "\\n", rubric_show(s), fixed = TRUE)
  }
  cat(sprintf("<hr_judge_validation> config %s (%s, %s)\n",
              one_line(substr(x$config_hash, 1, 12)), one_line(x$config$mode),
              one_line(x$config$model)))
  origin <- x$origin %||% "session"
  sha <- x$record_sha256 %||% tryCatch(validation_record_sha256(x), error = function(e) NULL)
  cat(sprintf("  origin: %s, record_sha256 %s\n", origin,
              if (is.null(sha)) "none" else substr(sha, 1, 12)))
  cat(sprintf("  task: %s, labels_sha256 %s\n",
              if (is.null(x$task)) "not given" else rubric_show(x$task, "    "),
              if (is.null(x$labels_sha256)) "not recorded" else substr(x$labels_sha256, 1, 12)))
  if (!is.null(x$registration_sha256) || !is.null(x$labels_imported_utc)) {
    cat(sprintf("  registration: %s; labels imported: %s\n",
                if (is.null(x$registration_sha256)) "none" else
                  paste("record_sha256", substr(x$registration_sha256, 1, 12)),
                one_line(x$labels_imported_utc %||% "not recorded")))
  }
  cat(sprintf("  items: %d labelled (%d positive, %d negative), %d unresolved, %d dropped\n",
              x$n, x$n_pos, x$n_neg, x$n_unresolved, x$n_dropped))
  pl <- x$config[["pass_levels", exact = TRUE]]
  if (!is.null(pl)) {
    cat(sprintf(paste("  scale: binary collapse of the rubric's levels; positive = %s (its",
                      "pass levels), every other level negative\n"),
                paste(vapply(as.character(unlist(pl)), one_line, character(1)), collapse = ", ")))
  }
  cat(sprintf("  kappa:       %s\n", f(x$kappa)))
  cat(sprintf("  sensitivity: %s, n = %d, half-width %.3f\n", f(x$sensitivity),
              x$sensitivity$n, x$sens_halfwidth))
  cat(sprintf("  specificity: %s, n = %d\n", f(x$specificity), x$specificity$n))
  if (is.data.frame(x$clustered) && nrow(x$clustered)) {
    cat(sprintf("  clustered (%d clusters, whole clusters resampled):\n", x$clustered$clusters[1]))
    for (i in seq_len(nrow(x$clustered))) {
      cat(sprintf("    %-12s %s\n", paste0(x$clustered$statistic[i], ":"), fb(x$clustered[i, ])))
    }
  }
  if (!is.null(x$sensitivity_weighted)) {
    cat("  design-weighted (inclusion probabilities vary; the rates above are unweighted):\n")
    cat(sprintf("    sensitivity, weighted ratio: %s\n", fb(x$sensitivity_weighted)))
    cat(sprintf("    specificity, weighted ratio: %s\n", fb(x$specificity_weighted)))
  }
  if (!is.null(x$n_ceiling)) cat(validation_ceiling_text(x), sep = "\n")
  if (is.na(x$swap_inconsistency$n)) {
    cat(sprintf("  swap inconsistency: not measured (%s)\n",
                if (isTRUE(x$config$orders >= 2)) "no labelled row says whether the orders agreed"
                else "one order"))
  } else {
    cat(sprintf("  swap inconsistency: %s, %d of %d\n", f(x$swap_inconsistency),
                x$swap_inconsistency$x, x$swap_inconsistency$n))
  }
  if (isTRUE(x$agreement$paradox_flag)) {
    cat("  note: prevalence or bias is extreme; read kappa with the table (see $agreement)\n")
  }
  invisible(x)
}

#' Why an interval of a validation is `NA`: no resamples were asked for, or
#' the bootstrap gave none (every resample alike, say).
#' @noRd
no_interval_why <- function(B) {
  if (isTRUE(B == 0)) "(B = 0)" else "(the bootstrap gave no interval)"
}

#' The print lines of a validation's human ceiling.
#' @noRd
validation_ceiling_text <- function(x) {
  f <- function(r) sprintf("%.3f [%.3f, %.3f]", r$estimate, r$lower, r$upper)
  raters <- paste(rubric_show(as.character(x$ceiling_raters)), collapse = ", ")
  r <- x$human_kappa %||% x$human_alpha
  out <- if (identical(x$ceiling_design, "fixed pair")) {
    sprintf("  human ceiling: kappa %s between %s, %d double-labelled items", f(r), raters,
            x$n_ceiling)
  } else {
    c(sprintf(paste("  human ceiling: not tested. Raters rotate over the %d double-labelled",
                    "items, so no kappa between one pair is computed."), x$n_ceiling),
      sprintf("    Krippendorff's alpha (not kappa) among %s: %s", raters, f(r)))
  }
  if (x$n_ceiling < .hr_ceiling_design_items) {
    width <- if (is.na(r$lower)) paste("not computed", no_interval_why(x$B)) else
      sprintf("%.3f wide (plus or minus %.3f)", r$upper - r$lower, (r$upper - r$lower) / 2)
    out <- c(out, sprintf(paste("    flag: %d items is under the %d the ceiling design asks",
                                "for; the interval is %s."), x$n_ceiling,
                          .hr_ceiling_design_items, width))
  }
  out
}

#' Score benchmark runs with a validated judge
#'
#' An [hr_scorer()] that grades each run's output against the item's label
#' with a grade-mode judge. It is built only for a configuration that has a
#' validation record [hr_judge_valid()] accepts; without one it refuses with
#' an error of class `hr_judge_unvalidated`, since an unvalidated judge's
#' decisions are not evidence of accuracy.
#'
#' Each output is graded in the configuration's orders with the label as the
#' reference (several accepted answers are listed). A run is right when the
#' judgement is answered with the configuration's positive grade, or with
#' one of its rubric's `pass_levels` when it was built from an
#' [hr_rubric()]. A run the
#' judge left unresolved is wrong with outcome `"judge_unresolved"`, and one
#' it failed on is an `"error"` with outcome `"judge_failed"`: counting them
#' wrong keeps the arm's accuracy from rising on the items the judge could
#' not settle. Outputs that report their own failure, or have no text, are
#' sorted as [hr_scorer_exact()] sorts them, with no judge call. With
#' `hr_options(secret_guard = TRUE)`, a judge request that carries a
#' credential is not sent: its run is `"judge_failed"` as well, and the scorer
#' warns once (class `hr_judge_secret_outbound`), naming the variable and
#' never its value.
#'
#' The judge's requests are recorded in the scorer's own trace (`$trace`),
#' held to `governor`, and never in the runs' traces, so a benchmark's cost
#' columns leave judging out. That one trace lasts the whole benchmark, and
#' the `governor` given to [hr_benchmark()] does not reach it. With
#' `governor = NULL` the judge is held to the session's [hr_options()]
#' limits, which are set for one run of a reader: give a governor with
#' limits for every judge request of the benchmark (runs times orders). A
#' run whose judge request the governor refused is a `"budget_stop"` with
#' outcome `"judge_budget_stop"`, and the scorer warns once (class
#' `hr_judge_budget_stopped`) naming the limit. Report judge-estimated accuracy corrected
#' against human labels with [hr_judge_ppi()].
#'
#' @param judge_config A grade-mode [hr_judge_config()].
#' @param validation Its [hr_judge_validate()] record.
#' @param client The `gr_client` the judge calls.
#' @param governor Optional [hr_governor()] for the judge's requests.
#' @param draw_index Draw index passed to every judge request (see
#'   [hr_call()]). With a caching client and a fixed index, identical outputs
#'   graded against the same label reuse one cached verdict; give another
#'   index for a fresh judge draw.
#' @param judge_model The model the judge runs on, as the arms' traces would
#'   name it: by default the configuration's `model`. [hr_benchmark()]
#'   compares it with the model and served model of each run's requests and
#'   records the result as `self_judged`. Give the served model id when the
#'   provider names it differently from the configuration, so the comparison
#'   can match it. `NA` records no comparison.
#' @param trust `FALSE` (the default) refuses a validation record read from
#'   a file; `TRUE` accepts one and writes it to the scorer's trace. See
#'   "Records from files". Ignored for a record made in this session.
#' @param admission `NULL` (the default), or an [hr_judge_admit()] result for
#'   this judge's `validation` record. See "Admission".
#' @section Admission:
#' An admission from [hr_judge_admit()] decides whether the judge's scores
#' count as accuracy. With one that passed, [hr_benchmark()] keeps the rows
#' reportable. With one that did not pass, the judge is a triage tool: every
#' row of the benchmark gets `reportable = FALSE`, and `print()` shows their
#' accuracy in a `triage` column. [hr_report()] leaves triage rows out of
#' accuracy with a note when reportable rows sit beside them; since every
#' row of such a benchmark is triage, it stops there with an error of class
#' `hr_bench_triage`. An admission for either claim, `"scoring"` or
#' `"replacement"`, counts.
#'
#' The admission must be for this judge. One made for another configuration
#' (its `config_hash`) or from another validation record (its
#' `validation_record_sha256`, compared with the record's `record_sha256`)
#' stops with an error of class `hr_judge_admission_mismatch`. One changed
#' after it was made, so that its own `record_sha256` no longer matches,
#' stops with `hr_judge_admission_hash_mismatch`. The scorer's trace names
#' the admission in `meta$admission` (`record_sha256` and `admitted`).
#'
#' With `admission = NULL` the rows stay reportable, as before admission
#' existed, and the first judge scorer built that way in a session warns
#' with class `hr_judge_not_admitted`: the judge has no admission, so its
#' accuracy is triage. Later scorers in the session do not warn again. This
#' default is provisional: a measurement study now under way will inform it,
#' and any change will be announced in NEWS. See "Where defaults come from"
#' in `vignette("settings")`.
#' @section Records from files:
#' A record read with [hr_judge_validation_read()] (`origin = "file"`) is
#' refused by default with an error of class `hr_judge_unverified`, even when
#' [hr_judge_valid()] accepts it. Its `record_sha256` shows the file was not
#' changed. It does not show who made the record, that a judge gave those
#' verdicts or that people made the labels. Two routes take such a record:
#'
#' - `trust = TRUE` uses the record as it is. The scorer's trace then holds
#'   `meta$validation`, with `origin` `"file"`, `trusted` `TRUE` and the
#'   record's `record_sha256` and `labels_sha256`.
#' - [hr_judge_revalidate()] runs your judge again on the shared items
#'   against the shared human labels and returns a record made in your
#'   session, which this function accepts with no flag.
#'
#' [hr_judge_validation_check()] recomputes the figures from a shared label
#' table and makes no model calls; it does not stand in for either route.
#' @section Self-judging:
#' A model grading its own output can favour it. `hr_scorer_judge()` never
#' refuses such a pairing, since a provider may offer only one capable
#' model, but [hr_benchmark()] marks each run graded by a judge on the arm's
#' own model in `self_judged`, and [hr_report()] says so in its notes. The
#' match is exact: a model id that differs by a date or a version suffix is
#' a different model to it.
#' @return An `hr_scorer` with more elements: `trace`, the judge's
#'   `gr_trace`, `config_hash`, `judge_model`, `kind` (`"judge"`),
#'   `validation_sha256` (the validation record's `record_sha256`),
#'   `admission_sha256` (the admission's `record_sha256`, `NA` without one)
#'   and `admitted` (`TRUE` or `FALSE`, `NA` without an admission).
#'   [hr_benchmark()] records these in its `scorer_provenance` attribute.
#' @seealso [hr_judge_validate()], [hr_benchmark()], [hr_judge_ppi()],
#'   `vignette("judges")`, section "Scoring with a judge"
#' @family judges
#' @export
#' @examples
#' cfg <- hr_judge_config("mock-model", "Does the response give the reference's answer?",
#'                        mode = "grade")
#' try(hr_scorer_judge(cfg, NULL, hr_mock_client()))
#'
#' set.seed(3)
#' human <- rep(c(TRUE, FALSE), c(60, 60))
#' v <- hr_judge_validate(cfg, data.frame(judge = ifelse(runif(120) < 0.9, human, !human),
#'                                        human = human), B = 200)
#' grader <- hr_mock_client(function(messages, params) {
#'   txt <- messages[[2]]$content
#'   ok <- grepl("Response to grade:\nParis", txt, fixed = TRUE)
#'   sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
#' })
#' sc <- hr_scorer_judge(cfg, v, grader)
#' sc$fn("Capital of France?", "Paris", "Paris")$correct
#' sc$fn("Capital of France?", "Lyon", "Paris")$correct
#'
#' # A record read from a file is refused unless you trust it.
#' path <- tempfile(fileext = ".json")
#' hr_judge_validation_save(v, path)
#' shared <- hr_judge_validation_read(path)
#' try(hr_scorer_judge(cfg, shared, grader))
#' trusted <- hr_scorer_judge(cfg, shared, grader, trust = TRUE)
#' trusted$trace$meta$validation$trusted
#' unlink(path)
#'
#' # Admit the judge for scoring and score with it.
#' adm <- hr_judge_admit(v, sens_min = 0.75, spec_min = 0.70)
#' admitted <- hr_scorer_judge(cfg, v, grader, admission = adm)
#' admitted$admitted
hr_scorer_judge <- function(judge_config, validation, client, governor = NULL,
                            draw_index = 0L, judge_model = judge_config$model,
                            trust = FALSE, admission = NULL) {
  plain_args()
  check_judge_config(judge_config)
  if (length(judge_model) != 1L || !(is.character(judge_model) || is.na(judge_model)) ||
      (!is.na(judge_model) && !nzchar(trimws(judge_model)))) {
    gr_abort("`judge_model` must be one model id, or NA.", class = "gr_bad_setting")
  }
  draw_index <- check_draw_index(draw_index)
  if (missing(validation)) validation <- NULL
  ok <- hr_judge_valid(validation, judge_config)
  if (!isTRUE(ok)) {
    gr_abort(sprintf(paste0("This judge has no valid validation record: %s. Validate the ",
                            "configuration against blind human labels with ",
                            "hr_judge_validate() first."), attr(ok, "reason")),
             class = "hr_judge_unvalidated")
  }
  if (!is.logical(trust) || length(trust) != 1L || is.na(trust)) {
    gr_abort("`trust` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  from_file <- identical(validation$origin, "file")
  if (from_file && !trust) {
    gr_abort(paste0("This validation record was read from a file (record_sha256 ",
                    substr(validation$record_sha256, 1, 12), "). Its SHA-256 shows the ",
                    "file was not changed, not who made it or that a judge gave those ",
                    "verdicts. Run the judge again on the shared items with ",
                    "hr_judge_revalidate(), which gives a record of your own, or pass ",
                    "`trust = TRUE` to use the record as it is; the trace then says so."),
             class = "hr_judge_unverified")
  }
  if (!identical(judge_config$mode, "grade")) {
    gr_abort("hr_scorer_judge() needs a judge in mode \"grade\".", class = "gr_bad_setting")
  }
  if (!inherits(client, "gr_client")) {
    gr_abort("`client` must come from hr_client() or hr_mock_client().", class = "gr_bad_setting")
  }
  if (!is.null(governor) && !inherits(governor, "hr_governor")) {
    gr_abort("`governor` must come from hr_governor(), or be NULL.", class = "gr_bad_setting")
  }
  validation_sha256 <- validation$record_sha256 %||% validation_record_sha256(validation)
  admitted <- scorer_admission(admission, judge_config, validation_sha256)
  cfg <- judge_config
  meta <- list(judge = cfg$hash, scorer = TRUE)
  # A file record used on trust is named in the trace, so a reader of the
  # trace sees the scores rest on a record nobody here reproduced.
  if (from_file) {
    meta$validation <- list(origin = "file", trusted = TRUE,
                            record_sha256 = validation$record_sha256,
                            labels_sha256 = validation$labels_sha256 %||% NA_character_)
  }
  # An admission is named in the trace, so a reader of the trace sees which
  # admission the scores rest on and whether it passed.
  if (!is.null(admission)) {
    meta$admission <- list(record_sha256 = admission$record_sha256, admitted = admitted)
  }
  jt <- hr_trace(governor = governor, meta = meta)
  stop_warned <- FALSE
  secret_warned <- FALSE
  fn <- function(item, output, label) {
    given <- output_failure(output)
    if (!is.na(given)) return(list(correct = FALSE, outcome = NA_character_,
                                   failure_kind = given))
    text <- output_text(output)
    if (is.na(text) || !nzchar(trimws(text))) {
      return(list(correct = FALSE, outcome = NA_character_, failure_kind = "parse_failure"))
    }
    # A number in plain digits, as hr_scorer_exact() reads it, not "1e+05".
    # A blank label is no label, as hr_reference() says.
    accepted <- blank_label_na(label_text(label))
    accepted <- accepted[!is.na(accepted)]
    if (!length(accepted)) return(list(correct = NA, outcome = NA_character_,
                                       failure_kind = NA_character_))
    ref <- if (length(accepted) == 1L) accepted
           else paste(c("Any of these is right:", paste("-", accepted)), collapse = "\n")
    refused <- length(jt$refusals)
    # A request the secret guard held back is not sent and not judged. It
    # fails this run alone: the runs made before it are not lost.
    j <- tryCatch(judge_run(cfg, text, ref, client, jt, draw_index = draw_index),
                  hr_secret_outbound = function(e) e)
    if (inherits(j, "hr_secret_outbound")) {
      if (!secret_warned) {
        secret_warned <<- TRUE
        gr_warn(paste0("The secret guard held back a judge request. ", conditionMessage(j),
                       " This run, and every later one whose request it holds back, is recorded ",
                       "as `failure_kind = \"error\"` with outcome \"judge_failed\" and counted ",
                       "wrong. Shown once per scorer."), class = "hr_judge_secret_outbound")
      }
      return(list(correct = FALSE, outcome = "judge_failed", failure_kind = "error"))
    }
    # A judge request its governor refused is a budget stop, not a fault of
    # the judge or of the run: hr_benchmark() warns of those and hr_report()
    # counts them apart.
    if (length(jt$refusals) > refused) {
      if (!stop_warned) {
        stop_warned <<- TRUE
        gr_warn(judge_stop_message(jt, is.null(governor)), class = "hr_judge_budget_stopped")
      }
      return(list(correct = FALSE, outcome = "judge_budget_stop",
                  failure_kind = "budget_stop"))
    }
    pass <- judge_passes(cfg, j$value)
    switch(j$outcome,
      answered = list(correct = pass, outcome = j$value,
                      failure_kind = if (pass) NA_character_ else "wrong"),
      unresolved = list(correct = FALSE, outcome = "judge_unresolved", failure_kind = "wrong"),
      list(correct = FALSE, outcome = "judge_failed", failure_kind = "error"))
  }
  sc <- hr_scorer(fn, name = sprintf("judge_%s", substr(cfg$hash, 1, 12)))
  sc$trace <- jt
  sc$config_hash <- cfg$hash
  sc$judge_model <- as.character(judge_model)
  sc$kind <- "judge"
  sc$validation_sha256 <- validation_sha256
  sc$admission_sha256 <- if (is.null(admission)) NA_character_ else admission$record_sha256
  sc$admitted <- admitted
  if (is.null(admission) && judge_not_admitted_first()) {
    gr_warn(paste0(
      "This judge scorer has no admission, so its accuracy is triage: no registered ",
      "thresholds were checked against its validation record. Its rows stay reportable for ",
      "now; pass `admission = hr_judge_admit(...)` to hr_scorer_judge() to check them. ",
      "Shown once per session."), class = "hr_judge_not_admitted")
  }
  sc
}

#' The warning a judge scorer gives the first time its governor refuses a
#' request. It names the limit and its value, and, when the limits came from
#' hr_options(), says they are sized for one run of a reader.
#' @noRd
judge_stop_message <- function(jt, from_options) {
  last <- jt$refusals[[length(jt$refusals)]]
  limit <- as.character(last$limit %||% NA_character_)[1L]
  if (is.na(limit)) limit <- "unknown"
  msg <- sprintf(paste0(
    "The judge scorer's own limits stopped it after %s request(s) (limit: %s). This run and ",
    "every later one the judge cannot grade is recorded as `failure_kind = \"budget_stop\"` ",
    "with outcome \"judge_budget_stop\" and counted wrong. The judge keeps one trace for ",
    "the whole benchmark, and the `governor` given to hr_benchmark() does not reach it."),
    format(jt$calls %||% 0L, scientific = FALSE), limit)
  msg <- paste0(msg, if (from_options) {
    paste0(" Its limits came from hr_options(), whose call and spending limits are set for ",
           "one run of a reader; pass `governor = hr_governor(...)` to hr_scorer_judge() ",
           "with limits for every judge request of the benchmark.")
  } else {
    " Raise the limits of the `governor` given to hr_scorer_judge()."
  })
  paste(msg, "Shown once per scorer.")
}

#' Whether a judge scorer's admission passed: `TRUE` or `FALSE`, or `NA`
#' with no admission.
#' An admission must be unchanged since it was made or read, and made for
#' this judge: for the configuration the scorer uses (`config_hash`) and the
#' validation record it uses (`validation_record_sha256`).
#' @noRd
scorer_admission <- function(admission, judge_config, validation_sha256) {
  if (is.null(admission)) return(NA)
  admission_check_intact(admission)
  why <- c(
    if (!hash_same(judge_config$hash, admission$config_hash)) {
      sprintf("it was made for judge configuration %s, and this scorer uses %s",
              substr(as_chr1(admission$config_hash, "none"), 1, 12),
              substr(judge_config$hash, 1, 12))
    },
    if (!identical(admission$validation_record_sha256, validation_sha256)) {
      sprintf("it was made from validation record %s, and this scorer uses %s",
              substr(as_chr1(admission$validation_record_sha256, "none"), 1, 12),
              substr(validation_sha256, 1, 12))
    })
  if (length(why)) {
    gr_abort(sprintf(paste0("This admission is not for this judge: %s. Admit the ",
                            "validation record the scorer uses with hr_judge_admit()."),
                     paste(why, collapse = "; ")),
             class = "hr_judge_admission_mismatch")
  }
  isTRUE(admission$admitted)
}

#' Whether this is the first judge scorer built without an admission in the
#' session, which hr_scorer_judge() warns about (class hr_judge_not_admitted)
#' once. `hr_state$judge_not_admitted_warned` records that the warning was
#' given; the tests clear it to see the warning again.
#' @noRd
judge_not_admitted_first <- function() {
  if (isTRUE(hr_state$judge_not_admitted_warned)) return(FALSE)
  hr_state$judge_not_admitted_warned <- TRUE
  TRUE
}

#' Judge-scored accuracy corrected with human labels
#'
#' @description
#' A judge's own errors bias its accuracy figures. Given the judge's score on
#' every item and human labels on a sample of them, `hr_judge_ppi()` returns
#' the prediction-powered estimate of the human-scored mean, through
#' [hr_ppi()]:
#'
#'     estimate = mean(judge on unlabelled) + mean(human - judge on labelled)
#'
#' with PPI++ tuning by default.
#'
#' @details
#' If `inclusion_prob` varies, the labelled
#' items were drawn with unequal probabilities and the correction is
#' inverse-probability weighted, the design-based supervised learning form:
#'
#'     estimate = mean over all items of
#'                lambda * judge_i + R_i * (human_i - lambda * judge_i) / pi_i
#'
#' with R_i = 1 for labelled items. Equal probabilities give the plain form.
#'
#' The interval is a normal approximation and needs enough labelled items in
#' every inclusion stratum. Small inclusion probabilities with few labels
#' give intervals that are too narrow: with about 150 labels drawn at 0.05
#' and 0.4, a nominal 95% interval covered the true mean about 91% of the
#' time in simulation. A bound can lie below 0 or above 1 when the mean is near
#' the end of the scale, and is returned as computed (see [hr_ppi()]).
#'
#' @param judge_scores The judge's score for every item, numeric or logical
#'   (1 or `TRUE` for right), no `NA`.
#' @param human_labels The human score on the same scale, the same length,
#'   `NA` on the items no person labelled.
#' @param inclusion_prob `NULL`, or the probability with which each item was
#'   chosen for human labelling: one per item, or one per labelled item in
#'   the order the labelled items have in `human_labels`.
#' @param conf Confidence level.
#' @param tune `TRUE` to tune lambda (PPI++); see [hr_ppi()].
#' @param cluster `NULL`, or the cluster of every item (such as its
#'   document or repository), one per item, for a cluster-robust interval;
#'   see [hr_ppi()].
#' @return The one-row data frame of [hr_ppi()], its `note` included, with `judge_mean`, the
#'   uncorrected mean of `judge_scores`, added.
#' @references
#' Angelopoulos, A. N., Bates, S., Fannjiang, C., Jordan, M. I. and Zrnic, T.
#' (2023). Prediction-powered inference. *Science*, 382(6671), 669-674.
#' \doi{10.1126/science.adi6000}
#' @seealso [hr_ppi()], [hr_judge_validate()],
#'   `vignette("judges")`, section "Scoring with a judge"
#' @family judges
#' @export
#' @examples
#' set.seed(7)
#' truth <- rbinom(1000, 1, 0.6)
#' # A lenient judge: it passes 30% of wrong answers.
#' judge <- ifelse(truth == 1, rbinom(1000, 1, 0.95), rbinom(1000, 1, 0.3))
#' human <- rep(NA, 1000)
#' lab <- sample(1000, 150)
#' human[lab] <- truth[lab]
#' hr_judge_ppi(judge, human)
hr_judge_ppi <- function(judge_scores, human_labels, inclusion_prob = NULL, conf = 0.95,
                         tune = TRUE, cluster = NULL) {
  plain_args(amounts = c("judge_scores", "human_labels"))
  judge_scores <- int64_numbers(judge_scores)
  human_labels <- int64_numbers(human_labels)
  cluster <- plain_int64(cluster)
  if (is.logical(judge_scores)) judge_scores <- as.numeric(judge_scores)
  if (!is.numeric(judge_scores) || !length(judge_scores) || anyNA(judge_scores)) {
    gr_abort("`judge_scores` must be numeric (or logical) with no NA.", class = "gr_bad_setting")
  }
  N <- length(judge_scores)
  if (length(human_labels) != N) {
    gr_abort(sprintf("`human_labels` must have one entry per item (%d), with NA where unlabelled.",
                     N), class = "gr_bad_setting")
  }
  if (is.logical(human_labels)) human_labels <- as.numeric(human_labels)
  if (!is.numeric(human_labels)) {
    gr_abort("`human_labels` must be numeric (or logical).", class = "gr_bad_setting")
  }
  lab <- !is.na(human_labels)
  pi <- NULL
  if (!is.null(inclusion_prob)) {
    if (!is.numeric(inclusion_prob)) {
      gr_abort("`inclusion_prob` must be numeric.", class = "gr_bad_setting")
    }
    pi <- if (length(inclusion_prob) == N) inclusion_prob[lab]
          else if (length(inclusion_prob) == sum(lab)) inclusion_prob
          else if (length(inclusion_prob) == 1L) rep(inclusion_prob, sum(lab))
          else gr_abort(sprintf(paste0("`inclusion_prob` must have one value per item (%d) or ",
                                       "per labelled item (%d)."), N, sum(lab)),
                        class = "gr_bad_setting")
  }
  if (!is.null(cluster) && length(cluster) != N) {
    gr_abort(sprintf("`cluster` must give one cluster per item (%d).", N),
             class = "gr_bad_setting")
  }
  out <- hr_ppi(judge_scores[!lab], judge_scores[lab], human_labels[lab], pi = pi,
                conf = conf, tune = tune,
                cluster = if (!is.null(cluster)) c(cluster[!lab], cluster[lab]))
  out$judge_mean <- mean(judge_scores)
  out
}
