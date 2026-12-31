# core-bench-sweep.R: one arm per row of a grid of settings, the settings each
# arm records, and the check that a swept setting changed what was sent.
#
# An arm may carry these attributes besides its fields, which this file reads
# and hr_arm()'s hash leaves out: `hr_settings`, the named settings it was
# built with, which hr_benchmark() turns into param.<name> columns;
# `hr_setting_text`, set by hr_sweep(), the text of those settings that would
# read as another arm's does (sweep_texts());
# `hr_config`, a hash of what the arm will do whatever it is called, which two
# arms share only when they run the same configuration; and `hr_rebuild` with
# `hr_known`, a function that builds the arm again with some settings changed
# and the names it accepts. gr_arm() and hr_chain() set all but the text; an arm made
# by hr_arm() alone has none, and its configuration is its fields other than
# its name. `hr_hash_was` is hr_arm()'s own: what an earlier version made of
# the arm's hash, when that differs.

#' Build one arm per row of a grid of settings
#'
#' `hr_sweep()` turns a grid of settings into arms for [hr_benchmark()], one
#' per row, each named after its settings and recording them, so the
#' benchmark gets a `param.<name>` column per setting and a sweep is
#' summarised with [aggregate()] or [hr_report()] like any other comparison.
#'
#' `base` is either a function or an arm:
#' \describe{
#'   \item{A function}{Called once per row with the row's values as named
#'     arguments, and must return an [hr_arm()]. A column it has no argument
#'     for (and no `...` to take) is an error.}
#'   \item{An arm made by [gr_arm()]}{Each row's values replace the arm's
#'     settings of the same name, and the arm is built again with
#'     [gr_arm()]. A column may be any setting [answer_document()] takes as
#'     an override (see [gr_settings_table()]), or `recipe`. A name that is
#'     none of these is an error that lists the names that are.}
#'   \item{A chain made by [hr_chain()]}{Each column is a setting's path,
#'     `"step.setting"`, as [hr_settings()] lists them, and the chain is
#'     built again with the row's values by [hr_set()]:
#'     `hr_sweep(chain, data.frame(retrieve.top_k = c(2, 8)))`. A path that
#'     is not a setting of a step's schema is an error that lists the paths
#'     that are.}
#' }
#' An arm made by [hr_arm()] alone records no settings, so it cannot be
#' swept by name; give a function that builds it instead.
#'
#' Rows that build the same configuration are collapsed: the first is kept
#' and the others are dropped with a message of class `hr_sweep_collapsed`
#' naming them. Two arms from [gr_arm()] have the same configuration when
#' their recipes resolve to the same settings, so a row that sets a setting
#' to the recipe's own value is the base arm again. Any other two arms have
#' the same configuration when everything but their names is the same,
#' including the values their code reads and the values read by any helper
#' function it calls by name: a function that ignores one of its arguments
#' builds the same arm for every value of it. The unit of a time difference
#' counts as part of the value, and so does the time zone a date-time was
#' given in: one instant in two zones is two settings. A value held in an environment rather than read by
#' name is not compared, and neither is a helper reached through a list or
#' another object (`h$ask()`), whose code is compared but not the values it
#' reads. Two such arms can look like one
#' configuration here and still send different requests, and a sweep would
#' keep only one of them: call such helpers by name, or check with
#' [hr_sweep_check()], which compares what was sent.
#'
#' Sweeping one setting at a time on the dev split, then comparing the arm
#' chosen with the default on test, is the order `vignette("compare")`
#' follows. [hr_sweep_check()] then says which settings changed nothing
#' that was sent.
#'
#' @param base A function of the grid's columns that returns an
#'   [hr_arm()], an arm made by [gr_arm()], a chain made by [hr_chain()] or a
#'   flow made by [hr_flow()].
#' @param grid A data frame with one row per arm and one column per setting,
#'   or a named list of values, which is crossed with [expand.grid()]. A
#'   setting whose values are not single values (an `effort` map, a vector
#'   of cleaners) goes in a list column, for instance with [I()].
#' @param name `NULL` to name each arm after the base arm's name and its
#'   settings, as `"needle:top_k=2,max_tokens=200"`; one string to use in
#'   place of the base arm's name; or one string per row. A number is
#'   written to 7 significant digits, or more where two arms would else
#'   have the same name. Where the names are still the same, a `POSIXct`
#'   date-time gets its offset and the time zone it was declared in, as in
#'   `2026-01-01 12:00:00 +0800 Asia/Shanghai`, or the abbreviation of the
#'   session's zone when none was declared. Values that differ in something
#'   their text does not show (two functions, `1L` and `1`, 1 mg and 1 g) get
#'   the first six characters of the value's hash, as in `<function> #af2649`,
#'   in the name and in the `param.<name>` column. [hr_experiment()] names
#'   folders after its arms and refuses `:`, `=` and `,`: its error gives names
#'   to use there, or give your own here, one per row.
#' @return A list of [hr_arm()] objects named by arm, one per distinct row,
#'   each with its row's settings recorded.
#' @seealso [hr_benchmark()], [hr_sweep_check()], [gr_arm()], [hr_chain()],
#'   [hr_set()], [gr_settings_table()], `vignette("compare")`,
#'   `vignette("compose")`, section "Settings and sweeps"
#' @family harness
#' @export
#' @examples
#' # Sweep a recipe's settings by name.
#' arms <- hr_sweep(gr_arm("needle"), list(top_k = c(2, 4, 8)))
#' names(arms)
#'
#' # The same with a function, crossing two settings.
#' arms <- hr_sweep(function(top_k, max_tokens) {
#'   gr_arm("needle", list(top_k = top_k, max_tokens = max_tokens))
#' }, expand.grid(top_k = c(2, 8), max_tokens = c(200, 500)))
#' names(arms)
#'
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' ref <- gr_qa_reference(
#'   questions = c(revenue = "What was revenue in 2024?"),
#'   documents = gr_example(), answers = list("45.2 million"), split = "test")
#' old <- hr_options(verbose = FALSE, embedder = "lexical")
#' bench <- hr_benchmark(arms, ref, runs = 5, client = cl,
#'                       scorer = gr_scorer_answer())
#' aggregate(correct ~ param.top_k + param.max_tokens, bench, mean)
#' hr_options(old)
hr_sweep <- function(base, grid, name = NULL) {
  plain_args()
  grid <- sweep_grid(grid)
  n <- nrow(grid)
  if (!is.null(name) && (!is.character(name) || !(length(name) %in% c(1L, n)) ||
                         anyNA(name) || !all(nzchar(trimws(name))))) {
    gr_abort(sprintf("`name` must be NULL, one string, or one string per row (%d).", n),
             class = "hr_bad_arm")
  }
  if (inherits(base, "hr_arm")) {
    rebuild <- attr(base, "hr_rebuild", exact = TRUE)
    known <- attr(base, "hr_known", exact = TRUE)
    if (!is.function(rebuild)) {
      gr_abort(sprintf(paste0(
        "Arm '%s' records no settings to override: it was not built by gr_arm(), ",
        "hr_chain() or hr_flow(). Give hr_sweep() a function of the grid's columns that builds the ",
        "arm instead."),
        base$name), class = "hr_bad_arm")
    }
    sweep_check_names(names(grid), known, sprintf("arm '%s'", base$name))
    build <- function(row) rebuild(row, base$name)
  } else if (is.function(base)) {
    args <- names(formals(base))
    if (!"..." %in% args) sweep_check_names(names(grid), args, "`base`")
    build <- function(row) {
      arm <- do.call(base, row)
      if (!inherits(arm, "hr_arm")) {
        gr_abort("`base` must return an hr_arm(), such as one from gr_arm() or hr_chain().",
                 class = "hr_bad_arm")
      }
      own <- arm_settings(arm)
      arm_annotate(arm, settings = c(row, own[setdiff(names(own), names(row))]))
    }
  } else {
    gr_abort(paste("`base` must be an arm from gr_arm(), hr_chain() or hr_flow(), or a function that",
                   "returns an hr_arm()."),
             class = "hr_bad_arm")
  }
  named <- length(name) == n
  label <- function(arm, row, digits = 7L, text = format_setting_value, marked = NULL) {
    values <- vapply(row, text, "", digits = digits)
    values[names(marked)] <- marked
    paste0(if (is.null(name)) arm$name else name, ":",
           paste(sprintf("%s=%s", names(row), values), collapse = ","))
  }
  arms <- built <- rows <- vector("list", n)
  for (i in seq_len(n)) {
    rows[[i]] <- sweep_row(grid, i)
    built[[i]] <- build(rows[[i]])
    arms[[i]] <- arm_rename(built[[i]], if (named) name[[i]] else label(built[[i]], rows[[i]]))
  }
  config <- vapply(arms, arm_config, character(1))
  dup <- duplicated(config)
  if (any(dup)) {
    nms <- vapply(arms, function(a) a$name, character(1))
    kept <- nms[match(config[dup], config)]
    sweep_message(sprintf(paste0(
      "hr_sweep(): %d of %d rows build a configuration an earlier row already builds, and ",
      "were dropped: %s."), sum(dup), n,
      paste(sprintf("'%s' (same as '%s')", nms[dup], kept), collapse = ", ")))
    arms <- arms[!dup]
    built <- built[!dup]
    rows <- rows[!dup]
  }
  nms <- vapply(arms, function(a) a$name, character(1))
  # Values that agree to seven digits: only the arms whose names are alike get
  # more, since a name is part of its arm's hash.
  if (!named) for (digits in c(15L, 17L)) {
    for (i in which(nms %in% nms[duplicated(nms)])) {
      nms[i] <- label(built[[i]], rows[[i]], digits)
      arms[[i]] <- arm_rename(built[[i]], nms[i])
    }
  }
  # Still alike: the same clock time in two time zones, told apart by the zone.
  if (!named) for (i in which(nms %in% nms[duplicated(nms)])) {
    nms[i] <- label(built[[i]], rows[[i]], 17L, param_text)
    arms[[i]] <- arm_rename(built[[i]], nms[i])
  }
  # And then what no text of the value shows. What tells two arms apart goes in
  # their param columns as well, or those would pool the two.
  texts <- sweep_texts(rows)
  if (!named) for (i in which(nms %in% nms[duplicated(nms)])) {
    nms[i] <- label(built[[i]], rows[[i]], 17L, param_text, texts[[i]])
    arms[[i]] <- arm_rename(built[[i]], nms[i])
  }
  # Alike in every value: only the configurations differ.
  if (!named) for (i in which(nms %in% nms[duplicated(nms)])) {
    k <- names(rows[[i]])[length(rows[[i]])]
    text <- if (k %in% names(texts[[i]])) texts[[i]][[k]] else param_text(rows[[i]][[k]])
    texts[[i]][k] <- paste0(text, " #", substr(config[!dup][i], 1L, 6L))
    nms[i] <- label(built[[i]], rows[[i]], 17L, param_text, texts[[i]])
    arms[[i]] <- arm_rename(built[[i]], nms[i])
  }
  for (i in which(lengths(texts) > 0L)) attr(arms[[i]], "hr_setting_text") <- texts[[i]]
  repeated <- unique(nms[duplicated(nms)])
  if (length(repeated)) {
    gr_abort(sprintf("Arm names must be unique; repeated: %s. Give `name` one string per row.",
                     paste(repeated, collapse = ", ")), class = "hr_bad_arm")
  }
  stats::setNames(arms, nms)
}

#' Find the settings of a sweep that changed nothing that was sent
#'
#' A setting a reader does not use (`top_k` under a reader that sends every
#' chunk, `mmr` with `top_k` at or above the number of chunks) leaves the
#' requests as they were, and a sweep over it compares an arm with itself.
#' `hr_sweep_check()` finds such pairs in a benchmark: two arms that sent
#' byte-identical requests (the same model, prompts and request settings, in
#' the same order) on every item and run they share.
#'
#' An arm is reported once, against the first arm before it with the same
#' requests, so three arms that sent the same requests give two rows. Pairs
#' in which neither arm sent a request are left out, since requests
#' cannot tell them apart. A request answered from a cache counts as sent:
#' its prompt is recorded as it would have gone out.
#'
#' @param bench An `hr_bench` from [hr_benchmark()].
#' @return A data frame with one row per arm whose requests were identical
#'   to an earlier arm's: `arm` and `same_as` (the first earlier arm, in the
#'   benchmark's order, that sent the same requests), `runs` (the item and run pairs compared),
#'   `requests` (the requests `arm` sent over them), and `settings`, the
#'   recorded settings (`param.*` columns) that differ between the two, as
#'   `"top_k: 2 vs 8"`, which are the settings that changed nothing. No
#'   rows when every pair of arms sent different requests.
#' @seealso [hr_sweep()], [hr_benchmark()],
#'   `vignette("compose")`, section "Settings and sweeps"
#' @family harness
#' @export
#' @examples
#' cl <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' ref <- gr_qa_reference(
#'   questions = c(revenue = "What was revenue in 2024?"),
#'   documents = gr_example(), answers = list("45.2 million"), split = "test")
#' old <- hr_options(verbose = FALSE)
#' # `stuff` sends the whole document, so top_k changes nothing.
#' arms <- hr_sweep(gr_arm("fast"), list(top_k = c(2, 8)))
#' bench <- hr_benchmark(arms, ref, runs = 5, client = cl,
#'                       scorer = gr_scorer_answer())
#' hr_sweep_check(bench)
#' hr_options(old)
hr_sweep_check <- function(bench) {
  if (!inherits(bench, "hr_bench")) {
    gr_abort("`bench` must be an hr_bench from hr_benchmark().", class = "gr_bad_setting")
  }
  traces <- attr(bench, "traces", exact = TRUE)
  if (!is.list(traces) || !all(c("arm", "item", "run", "ledger_id") %in% names(bench))) {
    gr_abort("`bench` has lost the columns or traces hr_sweep_check() reads.",
             class = "gr_bad_setting")
  }
  rows <- as.data.frame(bench)[, c("arm", "item", "run", "ledger_id")]
  fp <- lapply(rows$ledger_id, function(id) request_fingerprints(traces[[id]]))
  rows$sig <- vapply(fp, function(x) hr_hash(x), character(1))
  rows$n <- vapply(fp, length, integer(1))
  rows$key <- paste(rows$item, rows$run, sep = "\r")
  arms <- unique(rows$arm)
  params <- grep("^param\\.", names(bench), value = TRUE)
  out <- list()
  for (j in seq_along(arms)) {
    for (i in seq_len(j - 1L)) {
      a <- rows[rows$arm == arms[j], ]
      b <- rows[rows$arm == arms[i], ]
      shared <- intersect(a$key, b$key)
      if (!length(shared)) next
      a <- a[match(shared, a$key), ]
      b <- b[match(shared, b$key), ]
      if (!sum(a$n) && !sum(b$n)) next
      if (!identical(a$sig, b$sig)) next
      out[[length(out) + 1L]] <- data.frame(
        arm = arms[j], same_as = arms[i], runs = length(shared), requests = sum(a$n),
        settings = sweep_setting_diff(bench, params, arms[j], arms[i]),
        stringsAsFactors = FALSE)
      break
    }
  }
  if (!length(out)) {
    return(data.frame(arm = character(0), same_as = character(0), runs = integer(0),
                      requests = integer(0), settings = character(0),
                      stringsAsFactors = FALSE))
  }
  do.call(rbind, out)
}

#' The grid as a data frame with one row per arm: a named list is crossed,
#' factors become strings.
#' @noRd
sweep_grid <- function(grid) {
  if (is.list(grid) && !is.data.frame(grid)) {
    if (!length(grid) || is.null(names(grid))) {
      gr_abort("`grid` must be a data frame or a named list of values.", class = "hr_bad_arm")
    }
    grid <- expand.grid(lapply(grid, plain_int64), stringsAsFactors = FALSE, KEEP.OUT.ATTRS = FALSE)
  }
  if (!is.data.frame(grid) || !nrow(grid) || !ncol(grid)) {
    gr_abort("`grid` must be a data frame with at least one row and one column.",
             class = "hr_bad_arm")
  }
  grid <- int64_columns(grid)
  nms <- names(grid)
  if (anyNA(nms) || !all(nzchar(nms)) || anyDuplicated(nms)) {
    gr_abort("The columns of `grid` must have unique, non-empty names.", class = "hr_bad_arm")
  }
  for (k in nms) if (is.factor(grid[[k]])) grid[[k]] <- as.character(grid[[k]])
  grid
}

#' Row `i` of a grid as a named list; a list column gives its element. Any
#' other column is cut with `[`, which keeps the unit of a time difference:
#' `[[` has no method for one, and gave the bare number.
#' @noRd
sweep_row <- function(grid, i) {
  row <- lapply(grid, function(col) if (is.list(col)) col[[i]] else unname(col[i]))
  # I() leaves an AsIs class on what it wraps.
  lapply(row, function(v) { if (inherits(v, "AsIs")) class(v) <- setdiff(class(v), "AsIs"); v })
}

#' For each row of a sweep, the settings that its param.<name> column would give
#' the same value as another row's though they differ, each as its text with the
#' first characters of a hash of the value: a named character vector.
#' @noRd
sweep_texts <- function(rows) {
  out <- lapply(rows, function(r) character())
  for (k in names(rows[[1L]])) {
    vals <- lapply(rows, `[[`, k)
    col <- param_values(vals)
    for (g in split(seq_along(col), match(col, col))) {
      if (length(g) < 2L || is.na(col[g[1L]])) next
      ids <- vapply(vals[g], setting_id, "")
      if (length(unique(ids)) < 2L) next
      for (i in seq_along(g)) {
        out[[g[i]]][k] <- paste0(param_text(vals[[g[i]]]), " #", substr(ids[i], 1L, 6L))
      }
    }
  }
  out
}

#' A hash of one setting's value: with what its functions read, its attributes,
#' its unit and its time zone, and nothing of the arm it is in.
#' @noRd
setting_id <- function(v) {
  x <- fingerprint_value(v, follow = TRUE)
  hr_hash(list(x, setting_units(x)))
}

#' Stop when a grid has a column the base cannot take, naming the ones it can.
#' @noRd
sweep_check_names <- function(given, known, what) {
  unknown <- setdiff(given, known)
  if (length(unknown)) {
    gr_abort(sprintf("%s %s not a setting of %s. Known settings: %s.",
                     paste0("'", unknown, "'", collapse = ", "),
                     if (length(unknown) == 1L) "is" else "are", what,
                     paste(known, collapse = ", ")),
             class = c("hr_unknown_setting", "hr_bad_arm"))
  }
  invisible(NULL)
}

#' A message of class hr_sweep_collapsed, shown whatever `verbose` says.
#' @noRd
sweep_message <- function(msg) {
  message(structure(class = c("hr_sweep_collapsed", "message", "condition"),
                    list(message = paste0(msg, "\n"), call = NULL)))
}

#' One setting's value as short text, for an arm's name and a summary. The
#' name is part of the arm's hash, so it does not follow the session's
#' number options. `digits` above 7 tells apart two values that read alike.
#' @noRd
format_setting_value <- function(v, digits = 7L) {
  if (is.null(v)) return("NULL")
  if (is.function(v)) return("<function>")
  if (is.atomic(v) && length(v) == 1L && is.null(names(v))) {
    return(if (is.na(v)) "NA" else {
      with_plain_numbers(format(v, trim = TRUE, scientific = FALSE, digits = digits))
    })
  }
  control <- c("keepNA", "keepInteger", "niceNames", "showAttributes", if (digits > 15L) "digits17")
  paste(with_plain_numbers(deparse(v, width.cutoff = 500L, control = control)), collapse = "")
}

#' The settings an arm records, a named list; empty for an arm that records
#' none.
#' @noRd
arm_settings <- function(arm) {
  s <- attr(arm, "hr_settings", exact = TRUE)
  if (is.list(s)) s else list()
}

#' What an arm will do whatever it is called: its recorded configuration
#' hash, else a hash of its fields other than its name. The run function is
#' hashed with the values its code reads and, for a helper function among
#' them, the values the helper reads, so two arms whose helpers hold
#' different prompts are different configurations. A hash leaves out the unit
#' of a time difference, so an arm that holds a number with a class has its
#' text beside it (setting_units()).
#' @noRd
arm_config <- function(arm) {
  cfg <- attr(arm, "hr_config", exact = TRUE)
  parts <- arm_parts(arm, values = TRUE)[c("run", "params", "derived_from", "version")]
  if (is.character(cfg) && length(cfg) == 1L && !is.na(cfg)) {
    # Not `params`: a setting given at its default is the same configuration.
    parts <- parts["run"]
  } else {
    cfg <- hr_hash(parts)
  }
  units <- setting_units(parts)
  if (length(units)) hr_hash(list(config = cfg, units = units)) else cfg
}

#' The numbers with a class in `x`, a list at any depth, as text that has what
#' hr_hash() leaves out: "1 mins" and "1 hours" are both the number 1 to it.
#' NULL when there is none. A POSIXct gives its offset and its zone's
#' abbreviation only, since the hash has its instant. A POSIXlt is a POSIXct
#' here: fingerprint_value() has made it one, with its zone.
#' @noRd
setting_units <- function(x) {
  if (is.list(x)) return(unlist(lapply(unclass(x), setting_units), use.names = FALSE))
  if (!is.object(x) || is.factor(x) || !typeof(x) %in% c("double", "integer")) return(NULL)
  tryCatch(with_plain_numbers(if (inherits(x, "POSIXct")) format(x, "%z %Z") else {
    as.character(format(x, digits = 15L))
  }), error = function(e) NULL)
}

#' Attach what hr_sweep() and hr_benchmark() read to an arm. Arguments left
#' NULL keep what the arm has.
#' @noRd
arm_annotate <- function(arm, settings = NULL, config = NULL, rebuild = NULL, known = NULL) {
  if (!is.null(settings)) attr(arm, "hr_settings") <- settings
  if (!is.null(config)) attr(arm, "hr_config") <- config
  if (!is.null(rebuild)) attr(arm, "hr_rebuild") <- rebuild
  if (!is.null(known)) attr(arm, "hr_known") <- known
  arm
}

#' The same arm under another name: built again by hr_arm(), so its hash is
#' its own, with the attributes it carried, a chain's steps among them.
#' @noRd
arm_rename <- function(arm, name) {
  if (identical(arm$name, name)) return(arm)
  out <- hr_arm(name, arm$run, params = arm$params, derived_from = arm$derived_from,
                version = arm$version)
  for (a in c("hr_settings", "hr_setting_text", "hr_config", "hr_rebuild", "hr_known", "hr_steps", "hr_flow")) {
    attr(out, a) <- attr(arm, a, exact = TRUE)
  }
  out
}

#' The param.<name> columns of a benchmark, one value per row: each arm's
#' recorded setting, NA for an arm that does not record it. A setting that
#' hr_sweep() marked (sweep_texts()) is written as its text there.
#' @noRd
bench_param_columns <- function(out, arms) {
  sets <- lapply(arms, arm_settings)
  keys <- unique(unlist(lapply(sets, names), use.names = FALSE))
  at <- match(out$arm, names(arms))
  for (k in keys) {
    vals <- lapply(sets, function(s) s[[k]])
    marked <- lapply(arms, function(a) {
      text <- attr(a, "hr_setting_text", exact = TRUE)
      if (k %in% names(text)) text[[k]]
    })
    has <- which(lengths(marked) > 0L)
    col <- param_values(vals, text = length(has) > 0L)
    col[has] <- unlist(marked[has], use.names = FALSE)
    out[[paste0("param.", k)]] <- col[at]
  }
  out
}

#' Values of one setting as a param.<name> column has them. Single values that
#' are all numbers, or all of one other type, keep their type; any others are
#' written as text, a date or another value with a class among them. `text`
#' writes them so in any case.
#' @noRd
param_values <- function(vals, text = FALSE) {
  simple <- vapply(vals, function(v) is.null(v) ||
                     (is.atomic(v) && length(v) == 1L && is.null(names(v)) &&
                        !is.object(v)), logical(1))
  if (!all(simple)) return(vapply(vals, param_text, character(1), USE.NAMES = FALSE))
  vals <- lapply(vals, function(v) if (is.null(v)) NA else v)
  gone <- vapply(vals, is.na, NA)
  kind <- vapply(vals[!gone], function(v) if (is.numeric(v)) "number" else typeof(v), "")
  if (!text && length(unique(kind)) < 2L) return(unlist(vals, use.names = FALSE))
  # Not as unlist() joins them, which writes 100000 as "1e+05".
  out <- rep(NA_character_, length(vals))
  out[!gone] <- vapply(vals[!gone], param_text, character(1))
  out
}

#' One setting's value as the text of a param.<name> column: a number to 15
#' digits, where an arm's name has 7, and a POSIXct with its offset and the zone
#' it was declared in, which an arm's name has only where names would else be
#' alike. A zone's abbreviation is written when that is the zone's name (UTC),
#' or when none was declared: two zones can share one (CST).
#' @noRd
param_text <- function(v, digits = 15L) {
  if (is.null(v)) return(NA_character_)
  if (is.object(v) && is.atomic(v) && length(v) == 1L) {
    if (is.na(v)) return(NA_character_)
    if (inherits(v, "POSIXct")) {
      zone <- attr(v, "tzone", exact = TRUE)[1L]
      short <- format(v, "%Z")
      declared <- is_nonblank(zone) && !identical(zone, short)
      return(paste(format_setting_value(v), if (declared) paste(format(v, "%z"), zone) else short))
    }
  }
  format_setting_value(v, digits = digits)
}

#' Warn, with class hr_same_config, when two arms of a benchmark resolve to
#' the same configuration.
#' @noRd
warn_same_config <- function(arms) {
  config <- vapply(arms, arm_config, character(1))
  dup <- duplicated(config)
  if (!any(dup)) return(invisible(NULL))
  nms <- names(arms)
  pairs <- sprintf("'%s' and '%s'", nms[match(config[dup], config)], nms[dup])
  gr_warn(sprintf(paste0(
    "Arms %s resolve to the same configuration, so their differences are run-to-run spread ",
    "and nothing else. Change a setting that the configuration uses, or drop one of them."),
    paste(pairs, collapse = "; ")), class = "hr_same_config")
}

#' One fingerprint per request a run sent, in order: its kind, model,
#' prompt and the request settings, without anything that differs between
#' arms by construction (the arm's draw scope) or between sends (timings,
#' replies).
#' @noRd
request_fingerprints <- function(trace) {
  if (is.null(trace)) return(list())
  lapply(request_steps(trace$steps), function(s) {
    hr_hash(list(kind = as_chr1(s$kind, "call"), model = as_chr1(s$model, NA_character_),
                 prompt = s$prompt, params = s$params, sent = s[["params_sent", exact = TRUE]]))
  })
}

#' The recorded settings that differ between two arms of a benchmark, as
#' "top_k: 2 vs 8; mmr: 1 vs 0.5".
#' @noRd
sweep_setting_diff <- function(bench, params, a, b) {
  if (!length(params)) return("")
  d <- bench
  class(d) <- "data.frame"
  va <- as.list(d[match(a, d$arm), params, drop = FALSE])
  vb <- as.list(d[match(b, d$arm), params, drop = FALSE])
  show <- function(v, digits) {
    if (length(v) == 1L && is.na(v)) "unset" else format_setting_value(v, digits)
  }
  diff <- vapply(params, function(p) !identical(va[[p]], vb[[p]]), logical(1))
  if (!any(diff)) return("")
  one <- function(p) {
    # More digits for two values that agree to seven.
    for (digits in c(7L, 15L, 17L)) {
      text <- c(show(vb[[p]], digits), show(va[[p]], digits))
      if (text[1] != text[2]) break
    }
    sprintf("%s: %s vs %s", sub("^param\\.", "", p), text[1], text[2])
  }
  paste(vapply(params[diff], one, ""), collapse = "; ")
}
