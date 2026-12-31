# core-improve-design.R: a study designer. A model proposes a hypothesis and
# the arms to test it; code sizes the study, writes its specification and
# what it would cost; the caller runs it or not, and the gate decides.
#
# The model chooses what to test, never how big the test is or what it may
# spend: the size comes from the margin, the measured rate at which runs
# disagree and the gate's own decision rule, and the budget is fixed by the
# caller. A design that would cost
# more than the budget allows says so and is not marked runnable.

#' Design a study: the model proposes, the code sizes and prices it
#'
#' `hr_design_study()` asks a model for one hypothesis about a change and
#' the two arms that test it, as a JSON object. The code then sizes the
#' study from the margin and `p_disc`, the share of
#' tasks on which two runs disagree (measured beforehand, such as the flip
#' rate between reruns of the reference), and prices it at `run_usd` a run
#' for both arms over `seeds` seeds. It runs nothing: the result is a design
#' to approve or not. With `base` it also carries the registered proposal and
#' the arguments of [hr_experiment()], so that a caller can run it as it is.
#'
#' The design is `runnable` only when the tasks it needs are available, its
#' cost fits `max_usd` and its two arms have names that differ, as
#' [hr_experiment()] needs. With `base` it must also state a hypothesis, and
#' with a `signoff_rule` its margin may not be wider than the rule's
#' `max_margin`. A model's margin outside (0, 1) is replaced by `margin`.
#'
#' The call sends the model a request, which a paid API bills. It makes no run
#' of the study. A reply it cannot use is an error of class `hr_design_failed`:
#' one it cannot read, one that changes a setting not in `settings` or gives it
#' a value not listed, or one whose two arms are the same. Call it again, or
#' narrow `settings`.
#'
#' @section How the study is sized:
#' With `size_by = "gate"`, the default, the number of tasks is the fewest
#' at which the accuracy test of [hr_gate()] with its defaults passes equal
#' arms with probability `power`. When the comparison also needs the new arm to
#' cost less (`cost_test`), that is a second condition, which `power` does not
#' cover: arms of equal accuracy and equal cost fail it.
#' The search starts at the larger of two bounds: the closed form
#' of [hr_n_needed()], and the tasks the gate needs for the margin when no
#' task differs (36 for a margin of 0.10 and 72 for 0.05), since the gate
#' never gives an interval narrower than that. From there the power is
#' computed exactly, not simulated: each task is taken as its own cluster
#' with one paired difference, discordant with probability `p_disc` and
#' then as often better as worse, and the gate's rule is applied to every
#' count of better and worse tasks. Tasks are added until the power
#' reaches `power` (one at a time, or 1% at a time above 100 tasks).
#' `set_by` says which bound set the size: `"formula"`, `"floor"`,
#' `"power"` or, below, `"rule"`. More than one seed a task makes the differences smaller than
#' this model takes them, so the size is then on the safe side.
#'
#' The closed form alone is far too small when the arms mostly agree: at a
#' margin of 0.10 and `p_disc = 0.02` it gives 18 tasks, with which the
#' gate passes equal arms about 1% of the time. `size_by = "formula"`
#' keeps that earlier sizing, to compare; the design then still reports
#' the gate's `power` at it. A design that expects fewer than 5 discordant
#' tasks carries a `note`.
#'
#' With a `signoff_rule` the study is sized so that the rule can sign it: at
#' the rule's `min_conf`, and on at least its `min_clusters` tasks, each taken
#' as its own cluster. When `min_clusters` raised the size, `set_by` is
#' `"rule"`. When `min_conf` is above 0.95, `note` says that the size is for
#' that level: give it to [hr_gate()] as `conf`. `size_by = "formula"` never
#' raises the size to `min_clusters`; a design with fewer tasks is then not
#' runnable. If your tasks share clusters, `min_clusters` needs more tasks.
#'
#' @param client The client that proposes.
#' @param goal What the study should find out, in a sentence.
#' @param settings A named list of the settings the arms may differ in, with
#'   their allowed values, each setting once: the model picks from these and
#'   nothing else.
#' @param p_disc The measured share of tasks on which runs disagree, in
#'   (0, 1).
#' @param tasks_available How many held-out tasks there are.
#' @param run_usd The most one run costs, in US dollars.
#' @param max_usd The budget of the study, in US dollars. Fixed here: the
#'   model cannot change it.
#' @param margin The margin when the model's is unusable.
#' @param seeds Seeds per arm and task, a whole number of 1 or more.
#' @param model The model, or `NULL` for the client's.
#' @param trace A `gr_trace` to record the request in, or `NULL`.
#' @param power The chance that the gate passes equal arms, in (0, 1).
#' @param size_by `"gate"` (the default) to size the study by the gate's
#'   own rule, or `"formula"` for the closed form of [hr_n_needed()] alone.
#' @param base An [hr_config()] both arms start from, or `NULL` (the
#'   default). With one, every name in `settings` must be a setting of
#'   [hr_config()], every value listed one it accepts, and a runnable design
#'   carries `spec`, ready to run.
#' @param search_tasks,signoff_rule Passed to [hr_propose()] for `spec`. A
#'   rule's `min_conf` and `min_clusters` also set the least size of the study.
#'   With a rule, `search_tasks` may not be empty and `settings` may list only
#'   what a profile may hold (see [hr_register_profile()]). Both are checked
#'   before the model is asked.
#' @param cost_test Whether the comparison registered in `spec` also needs the
#'   new arm to cost less per run than the reference, as in [hr_contrast()].
#'   `TRUE` is the default; the design's `note` then says so. Give `FALSE`
#'   when the goal is accuracy alone: a registered comparison cannot be
#'   changed once there are results. Only used with `base`.
#' @return An object of class `hr_study_design`: a list with `hypothesis`,
#'   `new` and `reference` (each a name and settings), `margin`, `n_tasks`,
#'   `seeds`, `runs`, `cost_usd`, `max_usd`, `runnable`, `why` (when not
#'   runnable) and `rationale`, then `size_by`, `set_by`, `n_formula` (the
#'   closed form, rounded up), `n_floor` (the tasks the gate needs for the
#'   margin when no task differs), `power` (the gate's exact power at
#'   `n_tasks` under the model above, `NA` when the design is too large to
#'   enumerate), `power_target`, `expected_discordant` and `note`. With
#'   `base` it also has `cost_test`, and `spec`, `NULL` when the design is not
#'   runnable: a list with `proposal` (the registered [hr_propose()] proposal,
#'   which records
#'   `n_tasks` and `seeds` as its planned size: run that many and gate them
#'   once, since a sign-off rule refuses any other number), `experiment`
#'   (the `arms`, `seeds`, `max_usd`, `run_usd` and `contrasts` of
#'   [hr_experiment()]) and `n_tasks`. Making it runs and spends nothing. Add
#'   your tasks, runner and folder:
#'   `do.call(hr_experiment, c(d$spec$experiment, list(tasks = , runner = , dir = )))`.
#' @seealso [hr_n_needed()], [hr_propose()], [hr_gate()], [hr_experiment()],
#'   `vignette("experiments")`, section "Designing a study"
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
                            margin = 0.05, seeds = 1L, model = NULL, trace = NULL,
                            power = 0.8, size_by = c("gate", "formula"),
                            base = NULL, search_tasks = character(0), signoff_rule = NULL,
                            cost_test = TRUE) {
  plain_args()
  size_by <- match.arg(size_by)
  if (!isTRUE(cost_test) && !isFALSE(cost_test)) {
    gr_abort("`cost_test` must be TRUE or FALSE.", class = "gr_bad_setting")
  }
  if (!is_nonblank(goal)) gr_abort("`goal` must say what the study should find out.",
                                   class = "gr_bad_setting")
  if (!is.list(settings) || !length(settings) || is.null(names(settings))) {
    gr_abort("`settings` must be a named list of settings and their allowed values.",
             class = "gr_bad_setting")
  }
  refuse_repeats(settings, "in `settings`", deep = TRUE)
  unit <- function(x, nm) {
    if (!is.numeric(x) || length(x) != 1L || is.na(x) || x <= 0 || x >= 1) {
      gr_abort(sprintf("`%s` must be a number in (0, 1).", nm), class = "gr_bad_setting")
    }
  }
  if (!is.null(base)) {
    config_check(base)
    unknown <- setdiff(names(settings), names(base$values))
    if (length(unknown)) {
      gr_abort(sprintf("With `base`, `settings` must name settings of hr_config(); these are not: %s.",
                       paste(unknown, collapse = ", ")), class = "gr_bad_setting")
    }
    # Asked before the request is paid for: the arms need the profile applied
    # to `base` as it was then, and it may be gone or registered anew.
    if (!is.null(base$applied_profile) &&
        !identical(hr_config_hash(design_arm(base)), hr_config_hash(base))) {
      gr_abort(sprintf(paste0("The registered profile '%s' has changed since it was applied to ",
                              "`base`. Apply it again with hr_config_profile_apply()."),
                       base$applied_profile), class = "gr_bad_setting")
    }
  } else if (length(search_tasks) || !is.null(signoff_rule)) {
    gr_abort("`search_tasks` and `signoff_rule` need `base`.", class = "gr_bad_setting")
  }
  if (!is.null(signoff_rule) && !inherits(signoff_rule, "hr_signoff_rule")) {
    gr_abort("`signoff_rule` must come from hr_signoff_rule().", class = "gr_bad_setting")
  }
  if (!is.null(base)) design_check_spec(base, settings, search_tasks, signoff_rule)
  unit(p_disc, "p_disc")
  unit(margin, "margin")
  unit(power, "power")
  pos <- function(x, nm) {
    if (!is.numeric(x) || length(x) != 1L || is.na(x) || x <= 0 || !is.finite(x)) {
      gr_abort(sprintf("`%s` must be one positive, finite number.", nm), class = "gr_bad_setting")
    }
  }
  pos(tasks_available, "tasks_available")
  pos(run_usd, "run_usd")
  pos(max_usd, "max_usd")
  pos(seeds, "seeds")
  # Half a seed is no run at all: as.integer() would price the study at 0.
  if (seeds < 1 || seeds != floor(seeds) || seeds > .Machine$integer.max) {
    gr_abort("`seeds` must be a whole number, 1 or more.", class = "gr_bad_setting")
  }
  arm <- list(type = "object", additionalProperties = FALSE, required = list("name", "settings"),
              properties = list(name = list(type = "string"),
                                settings = list(type = "object")))
  schema <- list(type = "object", additionalProperties = FALSE,
                 required = list("hypothesis", "new", "reference", "margin", "rationale"),
                 properties = list(hypothesis = list(type = "string"), new = arm,
                                   reference = arm, margin = list(type = "number"),
                                   rationale = list(type = "string")))
  # Four decimals, as every request had, unless a value would then not be the
  # one listed: the check below refuses a value that was not.
  short <- rapply(settings, function(x) {
    vapply(x, function(v) isTRUE(all.equal(v, round(v, 4))), logical(1))
  }, classes = "numeric", how = "unlist")
  listed <- jsonlite::toJSON(label_utf8_deep(settings), auto_unbox = TRUE,
                             digits = if (all(as.logical(unlist(short)))) 4 else NA)
  msgs <- list(
    list(role = "system", content = paste(
      "You design one experiment on a harness. Propose one hypothesis and two arms that test",
      "it: `new`, with the change, and `reference`, without it. Each arm's settings may use",
      "only the settings and values listed. Give the smallest difference in pass rate worth",
      "detecting as `margin`, a proportion. Do not choose the size or the budget.")),
    list(role = "user", content = paste0(
      "Goal: ", goal, "\n\nSettings and their allowed values:\n",
      as.character(listed))))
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
    refuse_repeats(s, "in the design's settings of one arm", class = "hr_design_failed")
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
  # The order of the settings says nothing.
  by_name <- function(s) s[order(names(s), method = "radix")]
  if (identical(by_name(arms$new$settings), by_name(arms$reference$settings))) {
    gr_abort("The design's two arms are the same.", class = "hr_design_failed")
  }
  m <- suppressWarnings(as.numeric(v$margin))
  if (length(m) != 1L || is.na(m) || m <= 0 || m >= 1) m <- margin
  size <- design_size(m, p_disc, power, size_by, conf = signoff_rule$min_conf %||% 0.95,
                      min_tasks = signoff_rule$min_clusters %||% 0)
  n_tasks <- size$n_tasks
  # Counted as a double first: a large study is past the largest integer.
  runs <- n_tasks * 2 * seeds
  if (runs <= .Machine$integer.max) runs <- as.integer(runs)
  cost <- runs * run_usd
  # hr_experiment() takes its arms by name, so two arms need two names.
  arm_names <- trimws(c(arms$new$name, arms$reference$name))
  why <- c(if (!all(nzchar(arm_names))) "an arm has no name",
           if (all(nzchar(arm_names)) && arm_names[1] == arm_names[2])
             sprintf("both arms are named %s", arm_names[1]),
           if (n_tasks > tasks_available)
             sprintf("it needs %d held-out tasks and %d are available", n_tasks, as.integer(tasks_available)),
           if (n_tasks < (signoff_rule$min_clusters %||% 0))
             sprintf("the sign-off rule asks for %s clusters and it has %d tasks",
                     format(signoff_rule$min_clusters), n_tasks),
           if (m > (signoff_rule$max_margin %||% 1))
             sprintf("its margin of %s is wider than the %s the sign-off rule allows",
                     format(m), format(signoff_rule$max_margin)),
           if (!is.null(base) && !is_nonblank(v$hypothesis)) "it states no hypothesis",
           if (cost > max_usd)
             sprintf("it would cost up to %s US dollars, over the budget of %s",
                     exp_usd_text(signif(cost, 4)), exp_usd_text(max_usd)))
  out <- list(goal = goal, hypothesis = as_chr1(v$hypothesis, ""), new = arms$new,
              reference = arms$reference, margin = m, p_disc = p_disc, n_tasks = n_tasks,
                 seeds = as.integer(seeds), runs = runs, cost_usd = cost, max_usd = max_usd,
                 runnable = !length(why), why = why, rationale = as_chr1(v$rationale, ""),
                 size_by = size_by, set_by = size$set_by, n_formula = size$n_formula,
                 n_floor = size$n_floor, power = size$power, power_target = power,
                 expected_discordant = n_tasks * p_disc, note = size$note)
  if (!is.null(base)) {
    out$cost_test <- cost_test
    # The registered comparison cannot be changed after the runs, so say it now.
    if (cost_test) {
      out$note <- paste(c(out$note[nzchar(out$note)], paste0(
        "the registered comparison also needs the new arm to cost less per run than the reference, or ",
        "the gate fails it; the power is of the accuracy test alone. Give cost_test = FALSE to ",
        "register the accuracy test alone")), collapse = "; ")
    }
    out["spec"] <- list(if (out$runnable) {
      design_spec(out, base, run_usd, search_tasks, signoff_rule, cost_test)
    })
  }
  structure(out, class = "hr_study_design")
}

#' Refuse, before the request is paid for, what design_spec() would refuse
#' after it whatever the model answers: search tasks hr_propose() does not take,
#' and a listed value that the configuration, or a change a rule signs, may
#' not hold.
#' @noRd
design_check_spec <- function(base, settings, search_tasks, signoff_rule) {
  if (!is.character(search_tasks) || anyNA(search_tasks)) {
    gr_abort("`search_tasks` must be a character vector of task ids.", class = "gr_bad_setting")
  }
  if (!is.null(signoff_rule) && !length(search_tasks)) {
    gr_abort(paste("A rule signs only a held-out result: `search_tasks` must list the tasks",
                   "the change was found on."), class = "gr_bad_setting")
  }
  for (k in names(settings)) {
    for (value in as.list(settings[[k]])) {
      one <- stats::setNames(list(value), k)
      # Only errors matter here; a warning is given when the arm is made.
      suppressWarnings({
        if (!is.null(signoff_rule)) profile_check_values(one)
        design_arm(base, one)
      })
    }
  }
  invisible(TRUE)
}

#' An arm of a design: `base` with the arm's settings given over it, and the
#' registered profile applied to `base`, if any, laid under both again.
#' @noRd
design_arm <- function(base, settings = list()) {
  mine <- base$values[base$given %||% character(0)]
  mine[names(settings)] <- settings
  out <- do.call(hr_config, c(list(base$profile), mine, list(overlay = base$overlay)))
  if (is.null(base$applied_profile)) out else hr_config_profile_apply(out, base$applied_profile)
}

#' A design as the arguments of hr_experiment() and a registered proposal.
#' @noRd
design_spec <- function(d, base, run_usd, search_tasks, signoff_rule, cost_test = TRUE) {
  arms <- list(design_arm(base, d$new$settings), design_arm(base, d$reference$settings))
  names(arms) <- c(d$new$name, d$reference$name)
  changed <- hr_config_diff(arms[[2]], arms[[1]])$setting
  if (!length(changed)) {
    gr_abort("The design's two arms are the same configuration.", class = "hr_design_failed")
  }
  contrast <- hr_contrast(d$new$name, d$reference$name, margin = d$margin, cost_test = cost_test)
  proposal <- hr_propose(d$new$name, contrast, change = arms[[1]]$values[changed],
                         hypothesis = d$hypothesis, search_tasks = search_tasks,
                         max_usd = d$max_usd, signoff_rule = signoff_rule)
  # The size is registered with the rest, so the gate can say when it decides
  # at another one.
  proposal$n_tasks <- d$n_tasks
  proposal$seeds <- d$seeds
  proposal$hash <- proposal_hash(proposal)
  list(proposal = proposal, n_tasks = d$n_tasks,
       experiment = list(arms = arms, seeds = seq_len(d$seeds), max_usd = d$max_usd,
                         run_usd = run_usd, contrasts = contrast))
}

#' The number of tasks of a study the gate decides, and what set it.
#'
#' `n_formula` is the closed form of hr_n_needed() without its own floor
#' (that one is hr_report()'s rule, not the gate's), and `n_floor` the
#' fewest clusters at which the gate's bound for no variation is inside
#' the margin. With size_by = "gate" the size starts at the larger of the
#' two and grows until gate_power() reaches `power`. A sign-off rule gives
#' `conf` and `min_tasks`, the fewest it signs on; a size at or above that
#' is left as it is.
#' @noRd
design_size <- function(margin, p_disc, power, size_by, conf = 0.95, min_tasks = 0) {
  tail <- (1 - conf) / 2
  n_formula <- ceiling(hr_n_needed(margin, p_disc = p_disc, power = power, alpha = tail,
                                   zero_floor = FALSE)$n_items)
  n_floor <- ceiling(log(tail) / log(1 - margin))
  # Refuse a size that cannot be counted before any power is computed.
  design_countable(c(n_formula, n_floor))
  while (!(1 - tail^(1 / n_floor) < margin)) n_floor <- n_floor + 1
  n <- max(n_formula, 2)
  set_by <- "formula"
  if (size_by == "gate") {
    if (n_floor > n) {
      n <- n_floor
      set_by <- "floor"
    }
    pw <- gate_power(n, p_disc, margin, conf)
    steps <- 0L
    repeat {
      while (!is.na(pw) && pw < power && steps < 5000L) {
        n <- n + max(1, n %/% 100)
        pw <- gate_power(n, p_disc, margin, conf)
        set_by <- "power"
        steps <- steps + 1L
      }
      if (n >= min_tasks) break
      # The power can dip as tasks are added, so it is reached again from here.
      n <- min_tasks
      pw <- gate_power(n, p_disc, margin, conf)
      set_by <- "rule"
    }
  } else {
    pw <- gate_power(n, p_disc, margin, conf)
  }
  design_countable(n)
  old <- options(.hr_number_options)
  on.exit(options(old), add = TRUE)
  notes <- c(
    if (conf > 0.95) sprintf(paste0(
      "the size is for the sign-off rule's confidence level, so give hr_gate() conf = %s"),
      format(conf)),
    if (is.na(pw)) paste0("the design is too large to enumerate, so the gate's power at it was ",
                          "not computed and the size is ",
                          if (set_by == "rule") "the fewest clusters the rule asks for"
                          else "the closed form"),
    if (!is.na(pw) && pw < power) sprintf(
      "the gate passes equal arms with probability %s at this size, below the %s asked for",
      format(round(pw, 3)), format(power)),
    if (n * p_disc < 5) sprintf(paste0(
      "about %s discordant tasks are expected, fewer than 5, so the normal closed form is not ",
      "reliable here"), format(signif(n * p_disc, 2))))
  list(n_tasks = as.integer(n), set_by = set_by, n_formula = as.integer(n_formula),
       n_floor = as.integer(n_floor), power = pw, note = paste(notes, collapse = "; "))
}

#' Stop when a number of tasks is not finite or is past the largest integer.
#' @noRd
design_countable <- function(n) {
  if (any(!is.finite(n)) || any(n > .Machine$integer.max)) {
    gr_abort("The study would need more tasks than can be counted; widen the margin.",
             class = "gr_bad_setting")
  }
  invisible(TRUE)
}

#' The exact chance that hr_gate(), with its defaults, passes the accuracy
#' test for equal arms on `n` tasks.
#'
#' Each task is its own cluster with one paired difference: -1 or 1 with
#' probability p_disc / 2 each, else 0. With b tasks better and c worse of
#' D discordant, the estimate is (b - c) / n and the standard error
#' sqrt((D - n est^2) / (n (n - 1))), and the gate's rule follows: the t
#' interval on n - 1 degrees of freedom, never narrower than the bound for
#' no variation (`min_width = "exact"`), or the Clopper-Pearson bound on
#' the share of worse tasks when the standard error is 0. The chance sums
#' the binomial weights of every (D, b) that passes, leaving out tails of
#' D and of b that weigh under 1e-10 each. `NA` when more than 5e6 pairs
#' would be needed, decided from the ends of the range of D before any
#' vector is built.
#' @noRd
gate_power <- function(n, p_disc, margin, conf = 0.95, min_width = "exact") {
  tail <- (1 - conf) / 2
  eps <- 1e-10
  # Size the enumeration from its two ends first: building D for a huge n
  # takes minutes and gigabytes before the exact count below can refuse it.
  d_lo <- stats::qbinom(eps, n, p_disc)
  d_hi <- stats::qbinom(eps, n, p_disc, lower.tail = FALSE)
  if (!is.finite(d_lo) || !is.finite(d_hi)) return(NA_real_)
  len_lo <- stats::qbinom(eps, d_lo, 0.5, lower.tail = FALSE) - stats::qbinom(eps, d_lo, 0.5) + 1
  if ((d_hi - d_lo + 1) * max(len_lo - 2, 1) > 5e6) return(NA_real_)
  D <- seq(d_lo, d_hi)
  b_lo <- stats::qbinom(eps, D, 0.5)
  b_hi <- stats::qbinom(eps, D, 0.5, lower.tail = FALSE)
  len <- b_hi - b_lo + 1
  if (sum(len) > 5e6) return(NA_real_)
  Dv <- rep(D, len)
  b <- sequence(len, from = b_lo)
  worse <- Dv - b
  est <- (b - worse) / n
  se <- sqrt(pmax(Dv - n * est^2, 0) / (n * (n - 1)))
  floor_w <- 1 - tail^(1 / n)
  tq <- stats::qt(1 - tail, df = n - 1)
  half <- if (min_width == "exact") pmax(tq * se, floor_w) else tq * se
  lower <- pmax(-1, est - half)
  exact <- !(se > sqrt(.Machine$double.eps))
  if (any(exact)) {
    x <- worse[exact]
    lower[exact] <- -ifelse(x >= n, 1, stats::qbeta(1 - tail, x + 1, pmax(n - x, 1e-12)))
  }
  w <- stats::dbinom(Dv, n, p_disc) * stats::dbinom(b, Dv, 0.5)
  sum(w[lower > -margin])
}

#' @export
print.hr_study_design <- function(x, ...) {
  cat(sprintf("<hr_study_design> %s vs %s, margin %s\n  %s\n", x$new$name, x$reference$name,
              format(x$margin), x$hypothesis))
  cat(sprintf("  %d task(s) x %d seed(s) x 2 arms = %.0f runs, up to %s US dollars (budget %s)\n",
              x$n_tasks, x$seeds, x$runs, exp_usd_text(signif(x$cost_usd, 4)),
              exp_usd_text(x$max_usd)))
  if (!is.null(x$set_by)) {
    cat(sprintf("  Size set by %s%s\n", switch(x$set_by,
      formula = "the closed form of hr_n_needed()",
      floor = sprintf("the tasks the gate needs when no task differs (closed form: %d)",
                      x$n_formula),
      rule = "the fewest clusters the sign-off rule asks for",
      power = sprintf("the gate's power (closed form: %d, no task differing: %d)",
                      x$n_formula, x$n_floor)),
      if (is.na(x$power)) "" else sprintf("; %s equal arms %.0f%% of the time",
                                           if (isTRUE(x$cost_test)) "the gate's accuracy test passes"
                                           else "the gate passes",
                                           100 * x$power)))
    if (nzchar(x$note)) cat(sprintf("  Note: %s.\n", x$note))
  }
  cat(if (x$runnable) "  Runnable once a person approves it.\n"
      else paste0("  Not runnable: ", paste(x$why, collapse = "; "), ".\n"))
  invisible(x)
}
