# core-compose-flow-wait.R: a step of a flow that waits for a person.
#
# A flow that reaches such a step saves the question, what the step would be
# given, and ends. The person's answer is a file beside it, and the next run of
# the flow on the same item reads it. No process waits in between.

#' Steps of flows that wait for a person
#'
#' A flow stops before a step wired with `hr_node(wait_for = "person")`, with an
#' error of class `hr_flow_waits`. Steps that do not depend on it run first.
#' `hr_flow_waiting()` lists what waits, with what each step would be given.
#' `hr_flow_answer()` answers one. Run the flow on the same item again, and it
#' goes on from there.
#'
#' An answer holds for exactly what was asked. When the step, or what it would be
#' given, has changed since, the flow asks again. After `approve = FALSE` the run
#' is an error of class `hr_flow_refused`, until you answer again.
#'
#' The answer is a file in the flow's `save_dir`. Whoever can write there can
#' answer, so do not give an agent that folder.
#'
#' @param save_dir The flow's `save_dir`.
#' @param step The name of the step.
#' @param approve `TRUE` to let the step run, `FALSE` to end the run.
#' @param value Given, it replaces the step's input: a draft you corrected, say.
#' @param note Why, one string. It is in the error of a run you refused.
#' @param run Which run, from the column `run`, when several wait at `step`.
#' @return `hr_flow_waiting()` returns a data frame with one row for each
#'   question that has no answer: `flow`, `run`, `step`, `asked` (when) and
#'   `input` (a list column). `hr_flow_answer()` returns its row, invisibly.
#' @seealso [hr_node()], [hr_flow()],
#'   `vignette("workflows")`, section "Ask a person first"
#' @family harness
#' @export
#' @examples
#' folder <- tempfile("flow-")
#' flow <- hr_flow(
#'   draft = hr_step("draft", function(input, ctx) paste("Dear", input)),
#'   send = hr_node(hr_step("send", function(input, ctx) paste("sent:", input)),
#'                  wait_for = "person"),
#'   name = "letter", save_dir = folder)
#' try(flow$run("Ada", list()))
#' hr_flow_waiting(folder)$input[[1]]
#' hr_flow_answer(folder, "send", value = "Dear Ada,")
#' flow$run("Ada", list())
hr_flow_waiting <- function(save_dir) {
  if (!is_bench_string(save_dir)) gr_abort("`save_dir` must be one folder.", class = "gr_bad_setting")
  flow_asked(Filter(function(q) is.null(q$answer), flow_questions(save_dir)))
}

#' The questions in a folder, each with its file and its answer, if any.
#' @noRd
flow_questions <- function(dir) {
  files <- list_files(dir, "^ask-.*[.]rds$", recursive = TRUE, full.names = TRUE)
  got <- lapply(files, function(f) {
    q <- flow_question_read(f)
    if (is.null(q)) return(NULL)
    # Arms of a benchmark may ask from one folder.
    run <- paste0(basename(dirname(f)), if (nzchar(q$arm)) paste0("/", q$arm))
    c(q, list(file = f, run = run, answer = flow_answer_read(f)))
  })
  Filter(Negate(is.null), got)
}

#' One question, or NULL when it is not there or cannot be read.
#' @noRd
flow_question_read <- function(file) {
  if (!file.exists(file)) return(NULL)
  q <- tryCatch(suppressWarnings(readRDS(file)), error = function(e) NULL)
  if (is.list(q) && identical(names(q), c("flow", "step", "asked", "input", "arm"))) q
}

#' Questions as the rows of a data frame.
#' @noRd
flow_asked <- function(qs) {
  text <- function(f) vapply(qs, function(q) f(q), "")
  out <- data.frame(flow = text(function(q) q$flow), run = text(function(q) q$run),
                    step = text(function(q) q$step),
                    asked = as.POSIXct(vapply(qs, function(q) as.numeric(q$asked), 0),
                                       origin = "1970-01-01"),
                    stringsAsFactors = FALSE)
  out$input <- lapply(qs, `[[`, "input")
  out
}

#' @rdname hr_flow_waiting
#' @export
hr_flow_answer <- function(save_dir, step, approve = TRUE, value, note = "", run = NULL) {
  plain_args()
  if (!is.logical(approve) || length(approve) != 1L || is.na(approve)) {
    gr_abort("`approve` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is.character(note) || length(note) != 1L || is.na(note)) {
    gr_abort("`note` must be one string.", class = "gr_bad_setting")
  }
  if (!is_bench_string(save_dir)) gr_abort("`save_dir` must be one folder.", class = "gr_bad_setting")
  all <- Filter(function(q) {
    q$step %in% step && (is.null(run) || q$run %in% run)
  }, flow_questions(save_dir))
  # What has no answer comes first. Without any, a refusal can be changed.
  hit <- Filter(function(q) is.null(q$answer), all)
  if (!length(hit)) hit <- Filter(function(q) isFALSE(q$answer$approve), all)
  if (length(hit) != 1L) {
    gr_abort(if (length(hit)) {
      sprintf("%d questions wait at step '%s'. Say which with `run`: %s.", length(hit), step,
              paste(flow_asked(hit)$run, collapse = ", "))
    } else sprintf("Nothing waits at step '%s' in '%s'.", paste(step, collapse = ", "), save_dir),
    class = "gr_bad_setting")
  }
  answer <- list(approve = approve, note = note, value = if (missing(value)) list() else list(value),
                 at = Sys.time())
  if (flow_has_secret(flow_bytes(answer))) {
    gr_abort("The answer holds the value of a credential, so it was not saved.", class = "gr_bad_setting")
  }
  if (!flow_put(answer, flow_answer_file(hit[[1]]$file))) gr_abort("The answer could not be saved.", class = "gr_bad_setting")
  invisible(flow_asked(hit))
}

#' @noRd
flow_answer_file <- function(question) {
  file.path(dirname(question), sub("^ask-", "answer-", basename(question)))
}

#' The answer to a question, with a print of what it changes, or NULL.
#' @noRd
flow_answer_read <- function(question) {
  file <- flow_answer_file(question)
  if (!file.exists(file)) return(NULL)
  got <- tryCatch(suppressWarnings(readRDS(file)), error = function(e) NULL)
  if (!is.list(got) || !(isTRUE(got$approve) || isFALSE(got$approve)) || !is.list(got$value)) return(NULL)
  got$print <- flow_print(got$value)
  got
}
