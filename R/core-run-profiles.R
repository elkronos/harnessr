# core-run-profiles.R: measured profiles, chosen by objective.
#
# A profile is a set of settings that measurement showed suits a model and a
# kind of task for an objective (cost, speed, or a balance), at a stated
# loss of quality against the reference. hr_register_profile() records one;
# hr_profile_choose() picks the one a run should use; hr_config_profile_apply()
# lays it under the settings a person gave. The reference (objective
# "quality") uses no profile. A profile never changes a cap, a safety
# setting, acceptance or who may set what.

#' Prefixes of the settings no profile may change.
#' @noRd
.hr_profile_never <- c("safety.", "budget.", "verifier.", "repair.", "params.", "objective.",
                       "controller.")

#' Register a measured profile
#'
#' `hr_register_profile()` records a set of run settings that measurement
#' showed suits a model and a kind of task for an objective. A run whose
#' configuration asks for that objective (`objective.goal` in
#' [hr_config()]) uses the profile when its measured quality loss is within
#' `objective.max_quality_loss`. A profile may not change caps, safety,
#' acceptance, repair or who may set what: objectives never trade those. A
#' setting marked locked (see [hr_config()]) is refused too (class
#' `hr_locked_setting`).
#'
#' @param name The profile's name.
#' @param values A named list of [hr_config()] settings, or an
#'   [hr_signoff()] made by a rule: the profile then holds the change it
#'   accepted, with the gate's measured quality loss as `evidence` and the
#'   rule as `by`. It lasts for the session, like any registered profile, and
#'   may not replace one a person registered.
#' @param model The model it was measured on, or `"*"` for any.
#' @param task_family The kind of task it was measured on (see the `family`
#'   of the coding layer's tasks), or `"*"` for any.
#' @param objective What it is for: `"balanced"`, `"cost"` or `"speed"`.
#' @param evidence A list with `quality_loss`, the share of the reference's
#'   pass rate the profile gave up when measured (0.02 is 2 points in 100),
#'   and `source`, where that was measured. A profile with no
#'   `quality_loss` is never chosen.
#' @param by Who decided to register it: a person's name, or an
#'   [hr_decider()]. `NULL` (the default) records a person without a name.
#' @return The profile's name, invisibly.
#' @seealso [hr_profiles()], [hr_profile_choose()], [hr_config_profile_apply()],
#'   `vignette("configuration")`, section "Objectives and measured profiles"
#' @family harness
#' @export
#' @examples
#' hr_register_profile("cheap-summaries", list(context.strategy = "clear_then_summary"),
#'                     objective = "cost",
#'                     evidence = list(quality_loss = 0.01, source = "example"))
#' hr_profiles()
#' hr_unregister_profile("cheap-summaries")
hr_register_profile <- function(name, values, model = "*", task_family = "*",
                                objective = c("balanced", "cost", "speed"), evidence = list(),
                                by = NULL) {
  plain_args()
  if (!is_nonblank(name)) gr_abort("`name` must be one non-empty string.", class = "gr_bad_setting")
  if (!is_nonblank(model)) gr_abort("`model` must be a model id or \"*\".", class = "gr_bad_setting")
  if (!is_nonblank(task_family)) {
    gr_abort("`task_family` must be a family name or \"*\".", class = "gr_bad_setting")
  }
  objective <- tryCatch(match.arg(objective), error = function(e) {
    gr_abort("`objective` must be \"balanced\", \"cost\" or \"speed\".", class = "gr_bad_setting")
  })
  signed <- NULL
  if (inherits(values, "hr_signoff")) {
    signed <- profile_signed(values, by)
    before <- hr_state$profiles[[name]]
    if (!is.null(before) && identical(before$decided_by, "person")) {
      gr_abort(sprintf(paste("A person registered the profile '%s'; a signed result may not",
                             "replace it. Choose another name."), name), class = "gr_bad_setting")
    }
    evidence <- utils::modifyList(evidence, signed$evidence)
    values <- signed$values
    by <- signed$by
  }
  profile_check_values(values)
  refuse_repeats(evidence, "in `evidence`")
  # By exact name: `$` would read `quality_loss_upper` for a missing `quality_loss`.
  loss <- evidence[["quality_loss", exact = TRUE]]
  if (!is.null(loss) && (!is.numeric(loss) || length(loss) != 1L || is.na(loss) ||
                         loss < 0 || loss > 1)) {
    gr_abort("`evidence$quality_loss` must be one number from 0 to 1.", class = "gr_bad_setting")
  }
  who <- if (is.null(by)) list(decided_by = "person", id = NA_character_) else hr_decider(by)
  profiles <- hr_state$profiles %||% list()
  profiles[[name]] <- list(name = name, values = values, model = model,
                           task_family = task_family, objective = objective,
                           evidence = evidence, decided_by = who$decided_by, by = who$id,
                           registered_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  hr_state$profiles <- profiles
  invisible(name)
}

#' @rdname hr_register_profile
#' @export
hr_unregister_profile <- function(name) {
  profiles <- hr_state$profiles %||% list()
  profiles[[name]] <- NULL
  hr_state$profiles <- profiles
  invisible(name)
}

#' Refuse settings a profile may not hold, or that hr_config() refuses.
#' @noRd
profile_check_values <- function(values) {
  if (!is.list(values) || !length(values) || is.null(names(values)) ||
      any(!nzchar(names(values)))) {
    gr_abort("`values` must be a named list of settings.", class = "gr_bad_setting")
  }
  barred <- names(values)[vapply(names(values), function(k) {
    any(startsWith(k, .hr_profile_never))
  }, logical(1))]
  if (length(barred)) {
    gr_abort(sprintf(paste("A profile may not change %s: objectives never trade caps, safety,",
                           "acceptance, repair or who may set what."),
                     paste(barred, collapse = ", ")), class = "gr_bad_setting")
  }
  # A profile is laid on as an overlay, which may not set a locked setting:
  # refused here, not at the run that chooses it.
  config_check_who(values)
  # Each value must be one the configuration accepts.
  do.call(hr_config, c(list("laptop"), values))
  invisible(TRUE)
}

#' The values, evidence and decider of a sign-off a rule made. A person's
#' sign-off does not hold its change, so the person gives the values.
#' @noRd
profile_signed <- function(signoff, by) {
  s <- unclass(signoff)
  h <- s$hash
  s$hash <- NULL
  if (!hash_same(hr_hash(s), h)) {
    gr_abort("The sign-off changed after it was signed.", class = "gr_bad_setting")
  }
  if (!is.null(by)) {
    gr_abort("Leave `by` out: the sign-off says who decided.", class = "gr_bad_setting")
  }
  if (!identical(s$decided_by, "rule") || is.null(s$rule) || !is.list(s[["change"]])) {
    gr_abort(paste("Only a sign-off made by a rule holds the settings it accepted. For another,",
                   "give `values` as a named list and `by`."), class = "gr_bad_setting")
  }
  list(values = s[["change"]], by = hr_decider(s$by, "rule", reason = s$reason),
       evidence = list(quality_loss = s$quality_loss, quality_loss_upper = s$quality_loss_upper,
                       source = sprintf("gate %s of proposal %s", substr(s$gate_hash, 1, 12),
                                        s$proposal), signoff = h))
}

#' The registered profiles
#'
#' @return A data frame, one row per profile: `name`, `model`,
#'   `task_family`, `objective`, `quality_loss` (NA when not measured),
#'   `source`, `settings` (the settings it changes), `decided_by`
#'   (`"person"`, `"rule"` or `"model"`) and `by` (who registered it, NA when
#'   not given).
#' @seealso [hr_register_profile()],
#'   `vignette("configuration")`, section "Objectives and measured profiles"
#' @family harness
#' @export
#' @examples
#' hr_profiles()
hr_profiles <- function() {
  p <- hr_state$profiles %||% list()
  data.frame(
    name = vapply(p, function(x) x$name, ""),
    model = vapply(p, function(x) x$model, ""),
    task_family = vapply(p, function(x) x$task_family, ""),
    objective = vapply(p, function(x) x$objective, ""),
    quality_loss = vapply(p, function(x) {
      as_num1(x$evidence[["quality_loss", exact = TRUE]], NA_real_)
    }, 0),
    source = vapply(p, function(x) {
      as_chr1(x$evidence[["source", exact = TRUE]], NA_character_)
    }, ""),
    settings = vapply(p, function(x) paste(names(x$values), collapse = ", "), ""),
    decided_by = vapply(p, function(x) as_chr1(x$decided_by, "person"), ""),
    by = vapply(p, function(x) as_chr1(x$by, NA_character_), ""),
    stringsAsFactors = FALSE, row.names = NULL)
}

#' Choose a registered profile
#'
#' The profile a run with `model` on a task of `task_family` should use for
#' `objective`: among the profiles registered for that objective whose
#' measured quality loss is at most `max_quality_loss`, the most specific
#' (this model and family, then this model, then this family, then any),
#' and among those the one that lost least. Profiles alike in all of that are
#' taken in the order of their names, the same in every locale. `NULL` for the `"quality"`
#' objective, which is the reference, and when none qualifies: a run then
#' uses the reference settings. [ag_run()] records that fallback as a
#' `"profile"` trace event named `"none"` and warns once per session for
#' each objective, model and task family.
#'
#' @param model The run's model, or `NULL`.
#' @param task_family The task's family, or `NULL`.
#' @param objective `"quality"`, `"balanced"`, `"cost"` or `"speed"`.
#' @param max_quality_loss The most quality loss accepted, from 0 to 1.
#' @return A profile name, or `NULL`.
#' @seealso [hr_register_profile()], [hr_config_profile_apply()],
#'   `vignette("configuration")`, section "Objectives and measured profiles"
#' @family harness
#' @export
#' @examples
#' hr_register_profile("cheap", list(context.strategy = "clear_then_summary"),
#'                     objective = "cost",
#'                     evidence = list(quality_loss = 0.01, source = "example"))
#' hr_profile_choose("any-model", "bugfix", "cost", 0.02)
#'
#' # NULL when no profile has a loss that small.
#' hr_profile_choose("any-model", "bugfix", "cost", 0.005)
#' hr_unregister_profile("cheap")
hr_profile_choose <- function(model, task_family, objective, max_quality_loss) {
  plain_args()
  if (identical(objective, "quality")) return(NULL)
  p <- Filter(function(x) {
    loss <- as_num1(x$evidence[["quality_loss", exact = TRUE]], NA_real_)
    identical(x$objective, objective) && !is.na(loss) && loss <= max_quality_loss &&
      x$model %in% c("*", model %||% "") && x$task_family %in% c("*", task_family %||% "")
  }, hr_state$profiles %||% list())
  if (!length(p)) return(NULL)
  rank <- vapply(p, function(x) (x$model != "*") * 2 + (x$task_family != "*"), 0)
  loss <- vapply(p, function(x) as.numeric(x$evidence[["quality_loss", exact = TRUE]]), 0)
  nm <- vapply(p, function(x) x$name, "")
  unname(nm[order(-rank, loss, enc2utf8(label_utf8(nm)), method = "radix")][1])
}

#' Use a registered profile in a run configuration
#'
#' `hr_config_profile_apply()` lays a registered profile's settings under
#' the ones you gave [hr_config()] by name: a setting you set yourself
#' stays as you set it. The configuration's overlay (see [hr_config()]) is
#' laid on again over the profile's settings, so the order is the run
#' profile, the registered profile, the overlay, then your settings and
#' caps. A tighten-only setting may not end looser than it was before: such
#' a profile is an error of class `hr_loosened`. The result records the
#' profile in `$applied_profile`, which [hr_config_hash()] includes.
#'
#' @param config An `hr_config`.
#' @param name A registered profile's name.
#' @return An `hr_config`.
#' @seealso [hr_profile_choose()], [hr_register_profile()],
#'   `vignette("configuration")`, section "Objectives and measured profiles"
#' @family harness
#' @export
#' @examples
#' hr_register_profile("cheap-summaries", list(context.strategy = "clear_then_summary"),
#'                     objective = "cost", evidence = list(quality_loss = 0.01))
#' cfg <- hr_config_profile_apply(hr_config(), "cheap-summaries")
#' cfg$values$context.strategy
#' hr_unregister_profile("cheap-summaries")
hr_config_profile_apply <- function(config, name) {
  config_check(config)
  prof <- (hr_state$profiles %||% list())[[name]]
  if (is.null(prof)) {
    gr_abort(sprintf("No profile named '%s' is registered.", name), class = "gr_bad_setting")
  }
  given <- config$given %||% character(0)
  mine <- config$values[given]
  # The layers as hr_config() lays them: the run profile, the registered
  # profile's values, the model's overlay, then what the person gave (the
  # caps given by short name are among `given`). The overlay comes after the
  # registered profile, so what it tightened stays tightened.
  layer <- prof$values[setdiff(names(prof$values), given)]
  for (nm in names(config$overlay)) layer[nm] <- list(config$overlay[[nm]])
  out <- do.call(hr_config, c(list(config$profile), mine, list(overlay = layer)))
  out$overlay <- config$overlay
  out$given <- given
  # What lowered the caps says how much of them may be held back.
  out$reserve <- config$reserve
  out$set_by <- config$set_by
  # No tighten-only setting may end looser than it was before the profile.
  for (p in config_schema()) {
    if (is.null(p$tighten_only)) next
    before <- p
    before$default <- config$values[[p$name]]
    if (param_looser(out$values[[p$name]], before)) {
      gr_abort(sprintf(paste0("Profile '%s' would make `%s` %s than the configuration sets ",
                              "it (%s); a profile may not loosen a tighten-only setting."),
                       name, p$name, if (identical(p$tighten_only, "lower")) "higher" else "lower",
                       plain_show(config$values[[p$name]])),
               class = c("hr_loosened", "gr_bad_setting"))
    }
  }
  out$applied_profile <- name
  out
}
