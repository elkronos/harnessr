# core-improve-design.R: a study designer. A model proposes a hypothesis and
# the arms to test it; code sizes the study, writes its specification and
# what it would cost; a person approves it or not, and the gate decides.
#
# The model chooses what to test, never how big the test is or what it may
# spend: the size comes from the margin and the measured rate at which runs
# disagree, and the budget is fixed by the caller. A design that would cost
# more than the budget allows says so and is not marked runnable.

#' Design a study: the model proposes, the code sizes and prices it
#'
#' `hr_design_study()` asks a model for one hypothesis about a change and
#' the two arms that test it, as a JSON object. The code then sizes the
#' study with [hr_n_needed()] from the margin and `p_disc`, the share of
#' tasks on which two runs disagree (measured beforehand, such as the flip
#' rate between reruns of the reference), and prices it at `run_usd` a run
#' for both arms over `seeds` seeds. It runs nothing: the result is a design
#' for a person to approve, with the [hr_propose()] call it would register.
#'
#' The design is `runnable` only when the tasks it needs are available and
#' its cost fits `max_usd`. A model's margin outside (0, 1) is replaced by
#' `margin`.
#'
#' @param client The client that proposes.
#' @param goal What the study should find out, in a sentence.
#' @param settings A named list of the settings the arms may differ in, with
#'   their allowed values: the model picks from these and nothing else.
#' @param p_disc The measured share of tasks on which runs disagree, in
#'   (0, 1).
#' @param tasks_available How many held-out tasks there are.
#' @param run_usd The most one run costs, in US dollars.
#' @param max_usd The budget of the study, in US dollars. Fixed here: the
#'   model cannot change it.
#' @param margin The margin when the model's is unusable.
#' @param seeds Seeds per arm and task.
#' @param model The model, or `NULL` for the client's.
#' @param trace A `gr_trace` to record the request in, or `NULL`.
#' @return An object of class `hr_study_design`: a list with `hypothesis`,
#'   `new` and `reference` (each a name and settings), `margin`, `n_tasks`,
#'   `seeds`, `runs`, `cost_usd`, `max_usd`, `runnable`, `why` (when not
#'   runnable) and `rationale`.
#' @seealso [hr_n_needed()], [hr_propose()], [hr_gate()], [hr_experiment()]
#' @family harness
#' @export
#' @examples
#' client <- hr_mock_client(function(messages, params) {
#'   '{"hypothesis": "A short prompt passes as often.",
#'     "new": {"name": "short", "settings": {"prompt": "short"}},
#'     "reference": {"name": "long", "settings": {"prompt": "long"}},
#'     "margin": 0.1, "rationale": "It costs less."}'
#' })
#' hr_design_study(client, "Is a short prompt enough?",
#'                 settings = list(prompt = list("short", "long")), p_disc = 0.15,
#'                 tasks_available = 300, run_usd = 0.2, max_usd = 100)
hr_design_study <- function(client, goal, settings, p_disc, tasks_available, run_usd, max_usd,
                            margin = 0.05, seeds = 1L, model = NULL, trace = NULL) {
  if (!is_nonblank(goal)) gr_abort("`goal` must say what the study should find out.",
                                   class = "gr_bad_setting")
  if (!is.list(settings) || !length(settings) || is.null(names(settings))) {
    gr_abort("`settings` must be a named list of settings and their allowed values.",
             class = "gr_bad_setting")
  }
  unit <- function(x, nm) {
    if (!is.numeric(x) || length(x) != 1L || is.na(x) || x <= 0 || x >= 1) {
      gr_abort(sprintf("`%s` must be a number in (0, 1).", nm), class = "gr_bad_setting")
    }
  }
  unit(p_disc, "p_disc")
  unit(margin, "margin")
  pos <- function(x, nm) {
    if (!is.numeric(x) || length(x) != 1L || is.na(x) || x <= 0 || !is.finite(x)) {
      gr_abort(sprintf("`%s` must be one positive, finite number.", nm), class = "gr_bad_setting")
    }
  }
  pos(tasks_available, "tasks_available")
  pos(run_usd, "run_usd")
  pos(max_usd, "max_usd")
  pos(seeds, "seeds")
  arm <- list(type = "object", additionalProperties = FALSE, required = list("name", "settings"),
              properties = list(name = list(type = "string"),
                                settings = list(type = "object")))
  schema <- list(type = "object", additionalProperties = FALSE,
                 required = list("hypothesis", "new", "reference", "margin", "rationale"),
                 properties = list(hypothesis = list(type = "string"), new = arm,
                                   reference = arm, margin = list(type = "number"),
                                   rationale = list(type = "string")))
  msgs <- list(
    list(role = "system", content = paste(
      "You design one experiment on a harness. Propose one hypothesis and two arms that test",
      "it: `new`, with the change, and `reference`, without it. Each arm's settings may use",
      "only the settings and values listed. Give the smallest difference in pass rate worth",
      "detecting as `margin`, a proportion. Do not choose the size or the budget.")),
    list(role = "user", content = paste0(
      "Goal: ", goal, "\n\nSettings and their allowed values:\n",
      as.character(jsonlite::toJSON(settings, auto_unbox = TRUE)))))
  res <- quiet_temperature_drop(
    gr_call_json(client, msgs, schema = schema, schema_name = "study", model = model,
                 trace = trace, label = "improve.design", temperature = 0))
  if (!isTRUE(res$ok)) {
    gr_abort(paste("The design could not be read:", as_chr1(res$problem, "the call failed")),
             class = "hr_design_failed")
  }
  v <- res$value
  arms <- lapply(list(new = v$new, reference = v$reference), function(a) {
    s <- as.list(a$settings %||% list())
    off <- setdiff(names(s), names(settings))
    if (length(off)) {
      gr_abort(sprintf("The design changes a setting it may not: %s.", paste(off, collapse = ", ")),
               class = "hr_design_failed")
    }
    for (k in names(s)) {
      if (!any(vapply(settings[[k]], function(ok) identical(ok, s[[k]]) ||
                        isTRUE(all.equal(ok, s[[k]])), logical(1)))) {
        gr_abort(sprintf("The design gives %s a value it may not take.", k), class = "hr_design_failed")
      }
    }
    list(name = as_chr1(a$name, ""), settings = s)
  })
  if (identical(arms$new$settings, arms$reference$settings)) {
    gr_abort("The design's two arms are the same.", class = "hr_design_failed")
  }
  m <- suppressWarnings(as.numeric(v$margin))
  if (length(m) != 1L || is.na(m) || m <= 0 || m >= 1) m <- margin
  need <- hr_n_needed(m, p_disc = p_disc)
  n_tasks <- as.integer(ceiling(need$n_items))
  runs <- n_tasks * 2L * as.integer(seeds)
  cost <- runs * run_usd
  why <- c(if (n_tasks > tasks_available)
             sprintf("it needs %d held-out tasks and %d are available", n_tasks, as.integer(tasks_available)),
           if (cost > max_usd)
             sprintf("it would cost up to %s US dollars, over the budget of %s",
                     format(signif(cost, 4)), format(max_usd)))
  structure(list(goal = goal, hypothesis = as_chr1(v$hypothesis, ""), new = arms$new,
                 reference = arms$reference, margin = m, p_disc = p_disc, n_tasks = n_tasks,
                 seeds = as.integer(seeds), runs = runs, cost_usd = cost, max_usd = max_usd,
                 runnable = !length(why), why = why, rationale = as_chr1(v$rationale, "")),
            class = "hr_study_design")
}

#' @export
print.hr_study_design <- function(x, ...) {
  cat(sprintf("<hr_study_design> %s vs %s, margin %s\n  %s\n", x$new$name, x$reference$name,
              format(x$margin), x$hypothesis))
  cat(sprintf("  %d task(s) x %d seed(s) x 2 arms = %d runs, up to %s US dollars (budget %s)\n",
              x$n_tasks, x$seeds, x$runs, format(signif(x$cost_usd, 4)), format(x$max_usd)))
  cat(if (x$runnable) "  Runnable once a person approves it.\n"
      else paste0("  Not runnable: ", paste(x$why, collapse = "; "), ".\n"))
  invisible(x)
}
