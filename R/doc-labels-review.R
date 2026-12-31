# doc-labels-review.R: a blind sheet for people to grade the outputs a
# review sample chose, and the file that says who grades what.
#
# hr_review_sample() draws benchmark runs and hr_bench_outputs() reads what
# each run said. The sheet shows a reviewer the response and what it is
# graded against, and nothing that would sway the grade: no arm, no judge
# verdict, no score, and no detail of the draw. Each row gets an opaque id;
# the assignment file written beside the sheets maps it back to the run and
# says which reviewer grades it, and gr_read_labels(assignment = ) checks
# the filled sheets against it.

#' Columns of a queue or of outputs that never reach a review sheet: how
#' the row was drawn and which run it is.
#' @noRd
.gr_review_hidden <- c("row", "ledger_id", "arm", "item", "run", "stratum", "inclusion_prob",
                       "draw_seed", "double_labelled", "priority", "correct", "verdict",
                       "judge", "score", "outcome", "output", "cluster", "split", "strata",
                       "weight", "frame_n", "screened_n", "sampled_from")

#' What a review sheet shows for a run that got no reply.
#' @noRd
.gr_review_no_reply <- "(no reply: the run made no model request, or its last request failed)"

#' Write blind sheets for people to grade a review sample
#'
#' Writes the outputs an [hr_review_sample()] chose as judge sheets for
#' people to grade, one CSV per reviewer, with an instructions file and an
#' assignment file beside them. Send each reviewer their own sheet and the
#' instructions file, and keep the assignment file from them, since it
#' unblinds the sheets. Read the filled sheets back with
#' `gr_read_labels(files, "judge", rubric = , assignment = )`, then turn them
#' into scores with [gr_labels_scores()].
#'
#' @section What the sheet shows:
#' One row per row of `queue`, with these columns: `item_id`, an opaque id
#' for the row; `reviewer`; `question`, `criterion`, `document` and
#' `document_id` when `outputs` has them; `candidate`, the run's output;
#' `reference` when `outputs` has it; `rubric_id` and `rubric_sha256` with a
#' rubric; then `verdict` and `note` for the reviewer to fill. A run that
#' got no reply (`output` is `NA`) shows the text
#' "(no reply: the run made no model request, or its last request failed)".
#'
#' `verdict` takes one of `rubric$levels`, or pass or fail without a rubric.
#' The instructions file gives the levels, the criterion, each level's
#' anchor, the pass levels, the worked examples and the rubric's
#' `rubric_sha256`, as [gr_label_sheet()] writes them for a judge sheet.
#' An [hr_rubric()] grades against a reference answer, so add a `reference`
#' column to `outputs`, such as the benchmark reference's label for each
#' item.
#'
#' @section Blind sheets:
#' With `blind = TRUE` (the default) the sheet carries no arm name, no
#' benchmark item id, run or ledger id, no judge verdict, score or
#' `correct`, and no column about the draw (`stratum`, `inclusion_prob`,
#' `draw_seed`, `double_labelled`, `priority`). The row id is a digest of
#' the run's ledger id and the seed, so it names nothing a reviewer can
#' look up. The rows are in an order drawn from `seed`. The reviewer grades
#' before seeing any verdict a model gave.
#'
#' With `blind = FALSE` the sheet also shows `arm`, `item` and `run`, and
#' the other columns of `outputs` as `model_<name>`; two that would get one
#' name are refused, as in [gr_label_sheet()]. Some columns stay off
#' the sheet even then: the judge's `verdict`, `judge`, `score`, `correct`
#' and `outcome`, the `row` and `ledger_id`, the draw's columns, and the
#' design columns `cluster`, `split`, `strata`, `weight`, `frame_n`,
#' `screened_n` and `sampled_from`. Use it to read through a triage queue,
#' where knowing the arm helps you find a fault. Labels from such a sheet
#' are not blind, so `blind = FALSE` is refused for an estimate sample
#' (`purpose = "estimate"`): those labels exist to validate a judge or
#' correct an estimate.
#'
#' @section Reviewers and the shared rows:
#' `reviewers` is a number or the reviewers' ids, as in [gr_label_sheet()].
#' Each reviewer gets a file of their own: `<name>.csv` for one reviewer
#' given as a number, `<name>_r1.csv` and so on for more, and
#' `<name>_<id>.csv` for ids. Unlike [gr_label_sheet()], every sheet has a
#' `reviewer` column, so a single reviewer's sheet reads back with the
#' reviewer `"1"`.
#'
#' Rows the queue marks `double_labelled` go to one fixed pair, the first
#' two reviewers, and each of them grades all of those rows. The other rows
#' are dealt out one at a time, in the drawn order, to whichever reviewer
#' has the fewest rows so far (the earlier reviewer on a tie), so each row
#' is graded once and the work is about even. A queue with double-labelled
#' rows needs at least two reviewers, and fewer stops with an error of
#' class `gr_review_overlap`. Nothing on a sheet marks a shared row, and
#' each sheet is in an order of its own, so a reviewer cannot tell which
#' rows another person grades too.
#'
#' @section The assignment file:
#' `<name>_assignment.csv`, written beside the sheets, has one row per
#' sheet row: `item_id`, `reviewer`, `sheet` (the file name), and the run
#' and draw behind the row: `row`, `item`, `arm`, `run`, `ledger_id`,
#' `stratum`, `inclusion_prob`, `draw_seed`, `double_labelled` and
#' `priority`. It unblinds the sheets, so keep it from the reviewers. Give
#' it to `gr_read_labels(assignment = )`: the read checks that each row was
#' assigned to the reviewer who filled it, warns with class
#' `gr_labels_missing` when an assigned row is missing, and joins these
#' columns back to the labels by `item_id`. The labels then carry `row` and
#' `inclusion_prob` for [hr_judge_ppi()].
#'
#' @section The order and the seed:
#' The order of the rows and the dealing of the unshared rows come from
#' `seed`, which defaults to the queue's `draw_seed`. The seed passes
#' through a SHA-256 digest first, so the order does not repeat the draw's
#' own random numbers. Writing the same queue with the same seed gives the
#' same files; another seed gives another order and other ids. Your random
#' state is left as it was.
#'
#' @section Writing a sheet again:
#' A sheet a person has begun to fill is never written over by chance: when a
#' file about to be written exists and holds text in any column a person
#' fills, or is not a sheet that can be read, the call stops with an error of
#' class `gr_bad_setting` that names it, and writes nothing. A sheet nobody has
#' filled is replaced. `overwrite = TRUE` replaces the file whatever it holds.
#'
#' @param queue An [hr_review_sample()].
#' @param outputs The outputs of the queue's runs: [hr_bench_outputs()] of
#'   the benchmark and the queue, with any columns you add (`question`,
#'   `criterion`, `document`, `document_id`, `reference`). Rows are matched
#'   to the queue by `ledger_id`; extra rows are ignored.
#' @param path Where to write the sheet: a `.csv` path whose stem names the
#'   reviewers' files, the instructions and the assignment file.
#' @param rubric `NULL` for pass or fail, or an [hr_rubric()] whose levels
#'   and text the sheet uses.
#' @param reviewers How many people grade, a whole number of at least 1, or
#'   their ids as a character vector; see "Reviewers and the shared rows". The
#'   id `assignment` is refused, since the assignment file has that name.
#' @param blind Leave the arm and the run out of the sheet; see "Blind
#'   sheets".
#' @param seed `NULL` for the queue's `draw_seed`, or a whole number; see
#'   "The order and the seed".
#' @param overwrite `TRUE` to replace a sheet that a person has filled in; the
#'   default stops instead. See "Writing a sheet again".
#' @return The sheets stacked as a data frame, one row per sheet row in
#'   file order, invisibly. Attributes: `label_kind` (`"judge"`), `paths`
#'   (the sheets, the instructions file and the assignment file) and
#'   `assignment` (the assignment as a data frame).
#' @section Errors:
#' A `queue` that is not an [hr_review_sample()], `outputs` without a row
#' for each run of the queue, and other bad settings stop with class
#' `gr_bad_setting`. Too few reviewers for the shared rows stop with class
#' `gr_review_overlap`, also a `gr_bad_setting`.
#' @seealso [hr_review_sample()], [hr_bench_outputs()], [gr_read_labels()],
#'   [gr_labels_scores()], [gr_label_sheet()],
#'   `vignette("judges")`, section "Review sheets"
#' @family reference sets
#' @export
#' @examples
#' ref <- hr_reference(items = list(q1 = "France", q2 = "Peru", q3 = "Chad", q4 = "Fiji"),
#'                     labels = c("Paris", "Lima", "N'Djamena", "Suva"),
#'                     cluster = c("a", "a", "b", "b"), split = "test")
#' capitals <- c(France = "Paris", Peru = "Lima", Chad = "Ndjamena", Fiji = "Suva")
#' cl <- hr_mock_client(function(messages, params) {
#'   capitals[[sub("Capital of ", "", messages[[1]]$content)]]
#' })
#' ask <- hr_arm("ask", function(item, ctx) ctx$call(paste0("Capital of ", item))$text)
#' bench <- hr_benchmark(ask, ref, runs = 5, client = cl)
#' queue <- hr_review_sample(bench, 8, overlap = 0.25, unit = "run", seed = 7)
#'
#' outputs <- hr_bench_outputs(bench, queue)
#' outputs$question <- paste0("What is the capital of ", unlist(ref$items)[outputs$item], "?")
#' outputs$reference <- unlist(ref$labels)[match(outputs$item, ref$ids)]
#' r <- hr_rubric("Does the response name the reference's city?")
#' path <- file.path(tempdir(), "capitals.csv")
#' sheet <- gr_review_sheet(queue, outputs, path, rubric = r, reviewers = c("r01", "r02"))
#' names(sheet)
#' basename(attr(sheet, "paths"))
#' head(attr(sheet, "assignment")[, c("item_id", "reviewer", "arm", "double_labelled")])
#' unlink(attr(sheet, "paths"))
gr_review_sheet <- function(queue, outputs, path, rubric = NULL, reviewers = 1, blind = TRUE,
                            seed = NULL, overwrite = FALSE) {
  whole_args()
  need_q <- c("row", "item", "arm", "run", "ledger_id", "double_labelled")
  if (!inherits(queue, "hr_review_sample") || !all(need_q %in% names(queue)) ||
      !nrow(queue) || is.null(attr(queue, "purpose"))) {
    gr_abort("`queue` must be an hr_review_sample() with at least one row.",
             class = "gr_bad_setting")
  }
  if (!isTRUE(blind) && !isFALSE(blind)) {
    gr_abort("`blind` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!blind && identical(attr(queue, "purpose"), "estimate")) {
    gr_abort(paste("`blind = FALSE` is refused for an estimate sample: its labels validate a",
                   "judge or correct an estimate, and a grader who sees the arm is no longer",
                   "blind. Use it with a triage sample."), class = "gr_bad_setting")
  }
  if (!isTRUE(overwrite) && !isFALSE(overwrite)) {
    gr_abort("`overwrite` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  rubric <- label_rubric(rubric, "judge")
  if (missing(path) || !is.character(path) || length(path) != 1L || is.na(path) ||
      !nzchar(path)) {
    gr_abort("`path` must be one file path: the review sheet is written to disk.",
             class = "gr_bad_setting")
  }
  rater_ids <- if (is.character(reviewers)) label_reviewer_ids(reviewers)
  # That reviewer's sheet would have the name of the assignment file.
  if (any(own <- tolower(rater_ids) %in% "assignment")) {
    gr_abort(sprintf("A reviewer cannot have the id '%s': the assignment file has that name.",
                     rater_ids[own]), class = "gr_bad_setting")
  }
  rv <- if (!is.null(rater_ids)) length(rater_ids) else suppressWarnings(as.numeric(reviewers))
  if (length(rv) != 1L || is.na(rv) || !is.finite(rv) || rv < 1 || rv != floor(rv)) {
    gr_abort(paste("`reviewers` must be a single whole number of at least 1, or the",
                   "reviewers' ids as a character vector."), class = "gr_bad_setting")
  }
  who <- rater_ids %||% as.character(seq_len(rv))
  shared <- queue$double_labelled %in% TRUE
  if (any(shared) && rv < 2) {
    gr_abort(sprintf(paste("The queue has %d double-labelled row(s), which one fixed pair of",
                           "reviewers grades, so `reviewers` must name at least two."),
                     sum(shared)), class = c("gr_review_overlap", "gr_bad_setting"))
  }
  seed <- seed %||% attr(queue, "seed") %||% queue$draw_seed[1]
  if (!is.numeric(seed) || length(seed) != 1L || is.na(seed) || !is.finite(seed) ||
      seed != round(seed)) {
    gr_abort("`seed` must be NULL or one whole number.", class = "gr_bad_setting")
  }

  if (!is.data.frame(outputs) || !all(c("ledger_id", "output") %in% names(outputs))) {
    gr_abort("`outputs` must be a data frame from hr_bench_outputs(), with `ledger_id` and `output`.",
             class = "gr_bad_setting")
  }
  out_id <- as.character(outputs$ledger_id)
  if (anyDuplicated(out_id)) {
    gr_abort(sprintf("`outputs` has run '%s' more than once.", out_id[anyDuplicated(out_id)]),
             class = "gr_bad_setting")
  }
  at <- match(as.character(queue$ledger_id), out_id)
  if (anyNA(at)) {
    i <- which(is.na(at))[1]
    gr_abort(sprintf("`outputs` has no row for run '%s' (row %d of the benchmark).",
                     queue$ledger_id[i], queue$row[i]), class = "gr_bad_setting")
  }
  out <- outputs[at, , drop = FALSE]
  if (!is.null(out$row) && any(as.integer(out$row) != as.integer(queue$row))) {
    gr_abort("`outputs` comes from another benchmark: its `row` does not match the queue's.",
             class = "gr_bad_setting")
  }

  # The seed goes through a digest, so the order does not reuse the draw's
  # own random numbers when the queue's seed is taken.
  mixed <- strtoi(substr(hr_hash(list("harnessr-review-sheet", format(seed, scientific = FALSE))),
                         1L, 7L), 16L)
  keys <- vapply(as.character(queue$ledger_id), function(id) {
    paste0("rv", substr(hr_hash(list("harnessr-review-key", id, mixed)), 1L, 12L))
  }, character(1), USE.NAMES = FALSE)
  if (anyDuplicated(keys)) {
    gr_abort("Two runs got the same row id; write the sheet with another `seed`.",
             class = "gr_bad_setting")
  }

  n <- nrow(queue)
  base <- data.frame(item_id = keys, stringsAsFactors = FALSE)
  for (col in intersect(c("document", "document_id", "question", "criterion"), names(out))) {
    base[[col]] <- as.character(out[[col]])
  }
  cand <- as.character(out$output)
  base$candidate <- ifelse(is.na(cand), .gr_review_no_reply, cand)
  has_ref <- "reference" %in% names(out)
  if (has_ref) base$reference <- as.character(out$reference)
  if (!blind) {
    base$arm <- as.character(queue$arm)
    base$item <- as.character(queue$item)
    base$run <- as.integer(queue$run)
    rest <- setdiff(names(out), c(names(base), .gr_review_hidden, "id"))
    named <- label_model_names(out, rest, "outputs")
    for (nm in setdiff(names(named), names(base))) base[[nm]] <- out[[named[[nm]]]]
  }
  if (!is.null(rubric)) {
    base$rubric_id <- rep(rubric$id %||% NA_character_, n)
    base$rubric_sha256 <- rep(rubric$rubric_sha256, n)
  }
  base$verdict <- NA_character_
  base$note <- NA_character_

  # One random stream for the whole layout: the drawn order of the rows,
  # then each sheet's own order.
  plan <- with_private_rng(mixed, {
    order_all <- sample.int(n)
    owner <- vector("list", n)
    load <- stats::setNames(integer(rv), who)
    for (i in order_all) {
      if (shared[i]) {
        owner[[i]] <- who[1:2]
      } else {
        k <- which.min(load)
        owner[[i]] <- who[k]
      }
      load[owner[[i]]] <- load[owner[[i]]] + 1L
    }
    rows_of <- lapply(who, function(w) {
      mine <- order_all[vapply(order_all, function(i) w %in% owner[[i]], logical(1))]
      mine[sample.int(length(mine))]
    })
    list(rows_of = rows_of)
  })

  stem <- sub("[.]csv$", "", path, ignore.case = TRUE)
  files <- if (!is.null(rater_ids)) sprintf("%s_%s.csv", stem, rater_ids)
           else if (rv == 1) paste0(stem, ".csv") else sprintf("%s_r%d.csv", stem, seq_len(rv))
  sheets <- lapply(seq_len(rv), function(k) {
    r <- plan$rows_of[[k]]
    s <- base[r, , drop = FALSE]
    s <- cbind(s[, "item_id", drop = FALSE], reviewer = rep(who[k], length(r)),
               s[, -1L, drop = FALSE], stringsAsFactors = FALSE)
    rownames(s) <- NULL
    s
  })
  assignment <- do.call(rbind, lapply(seq_len(rv), function(k) {
    r <- plan$rows_of[[k]]
    data.frame(item_id = keys[r], reviewer = rep(who[k], length(r)),
               sheet = rep(basename(files[k]), length(r)),
               row = as.integer(queue$row[r]), item = as.character(queue$item[r]),
               arm = as.character(queue$arm[r]), run = as.integer(queue$run[r]),
               ledger_id = as.character(queue$ledger_id[r]),
               stratum = as.character(queue$stratum[r] %||% rep(NA_character_, length(r))),
               inclusion_prob = as.numeric(queue$inclusion_prob[r] %||% rep(NA_real_, length(r))),
               draw_seed = as.numeric(queue$draw_seed[r] %||% rep(NA_real_, length(r))),
               double_labelled = shared[r],
               priority = as.numeric(queue$priority[r] %||% rep(NA_real_, length(r))),
               stringsAsFactors = FALSE)
  }))
  rownames(assignment) <- NULL

  if (!overwrite) check_unfilled(files, base, "judge", own = c("arm", "item", "run"))
  for (k in seq_len(rv)) write_reference_csv(sheets[[k]], files[k])
  guide <- paste0(stem, "_instructions.txt")
  writeLines(enc2utf8(review_instructions(blind, files, rubric, has_ref)), guide, useBytes = TRUE)
  assign_path <- paste0(stem, "_assignment.csv")
  write_reference_csv(assignment, assign_path)
  gr_msg(sprintf(paste("Wrote %d row(s) for %d reviewer(s) to %s, with instructions in '%s'",
                       "and the assignment in '%s'. Keep the assignment from the reviewers,",
                       "and read the filled sheets back with gr_read_labels(assignment = )."),
                 n, rv, paste(sprintf("'%s'", files), collapse = ", "), guide, assign_path))
  stacked <- do.call(rbind, sheets)
  rownames(stacked) <- NULL
  attr(stacked, "label_kind") <- "judge"
  attr(stacked, "paths") <- c(files, guide, assign_path)
  attr(stacked, "assignment") <- assignment
  invisible(stacked)
}

#' The instructions file of a review sheet, as lines of text. It says
#' nothing about which rows other reviewers grade.
#' @noRd
review_instructions <- function(blind, files, rubric, reference) {
  what <- if (!is.null(rubric)) {
    label_rubric_lines(rubric, reference)
  } else if (reference) {
    c("Each row is a response to grade against the reference answer in its `reference`",
      "column. Fill in:",
      "  verdict  pass or fail")
  } else {
    c("Each row is a response to judge against the question or criterion given. Fill in:",
      "  verdict  pass or fail")
  }
  c("Review instructions: judge sheet",
    "",
    what,
    "",
    "Use the `note` column for anything worth recording about a row.",
    "Leave a row's verdict empty only if you have not graded it yet.",
    "Do not change, add or delete `item_id` values or rows.",
    if (blind) {
      c("The sheet is blind: it does not say which configuration wrote a response, how any",
        "judge graded it, or how the rows were chosen. Do not look any of this up.")
    } else {
      c("The sheet shows which configuration wrote each response, in `arm`. Grade each",
        "response on its own merits.")
    },
    "The rows are in a random order.",
    if (length(files) > 1L) c("",
      sprintf("There is one sheet per reviewer (%s). Fill only your own and do not",
              paste(basename(files), collapse = ", ")),
      "compare verdicts until every sheet is done."),
    "",
    "Save the file as CSV UTF-8, keeping its name and columns.")
}

#' The assignment a review sheet wrote, read from its file or taken as a
#' data frame, checked: `item_id` and `reviewer` on every row, no pair
#' twice. Columns read from a file come back typed.
#' @noRd
label_assignment <- function(assignment) {
  if (is.character(assignment) && length(assignment) == 1L && !is.na(assignment)) {
    if (!file.exists(assignment)) {
      gr_abort(sprintf("No assignment file at '%s'.", assignment), class = "gr_bad_setting")
    }
    a <- read_reference_csv(assignment, na.strings = "", colClasses = "character",
                            check.names = FALSE)
    for (col in intersect(c("row", "run"), names(a))) a[[col]] <- as.integer(a[[col]])
    for (col in intersect(c("inclusion_prob", "draw_seed", "priority"), names(a))) {
      a[[col]] <- as.numeric(a[[col]])
    }
    if (!is.null(a$double_labelled)) {
      a$double_labelled <- toupper(trimws(a$double_labelled)) %in% "TRUE"
    }
  } else if (is.data.frame(assignment)) {
    a <- whole_columns(assignment)
  } else {
    gr_abort(paste("`assignment` must be the assignment file gr_review_sheet() wrote, or its",
                   "`assignment` attribute."), class = "gr_bad_setting")
  }
  if (!all(c("item_id", "reviewer") %in% names(a)) || !nrow(a)) {
    gr_abort("The assignment needs `item_id` and `reviewer` columns and at least one row.",
             class = "gr_bad_setting")
  }
  a$item_id <- trimws(as.character(a$item_id))
  a$reviewer <- trimws(as.character(a$reviewer))
  if (anyNA(a$item_id) || anyNA(a$reviewer) || !all(nzchar(a$item_id)) ||
      !all(nzchar(a$reviewer))) {
    gr_abort("The assignment has a row with no `item_id` or no `reviewer`.",
             class = "gr_bad_setting")
  }
  if (anyDuplicated(paste(a$reviewer, a$item_id, sep = "\u0001"))) {
    gr_abort("The assignment names one item for one reviewer more than once.",
             class = "gr_bad_setting")
  }
  a
}
