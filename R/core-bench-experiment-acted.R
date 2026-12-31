# core-bench-experiment-acted.R: did the setting an arm changed do anything?
#
# A study reports a difference between two arms. When the changed setting
# never fired, a difference of nothing says nothing about the setting. The
# runs' traces already record what fired; this reads them for the settings
# in which an arm differs from the reference.

#' The settings that show in a trace, and how: each a function of the typed
#' events (their details) that says whether the setting acted. Settings that
#' a decision row names (`config_key`) or a module card switches need no
#' entry. A setting found by none of these cannot be told.
#' @noRd
exp_acted_rules <- function() {
  repair <- function(outcome) function(ev) {
    any(vapply(ev, function(d) identical(d$event, "repair") && identical(d$outcome, outcome), NA))
  }
  compacted <- function(ev) any(vapply(ev, function(d) identical(d$event, "compaction"), NA))
  reminder <- function(ev) {
    any(vapply(ev, function(d) identical(d$event, "compaction") &&
                 "restate_constraints" %in% d$choices, NA))
  }
  context <- c("context.strategy", "context.trigger_fraction", "context.max_tokens",
               "context.keep_fraction", "context.keep_recent", "context.keep_steps",
               "context.restate_constraints")
  c(list(context.restate_task = reminder, repair.rounds = repair("start"), repair.keep_best = repair("kept_best"),
         repair.best_by = repair("kept_best")),
    stats::setNames(rep(list(compacted), length(context)), context))
}

#' Settings a trace names when they act, through a decision row.
#' @noRd
.hr_exp_decision_keys <- c("budget.max_steps", "budget.max_wall_clock_s", "budget.max_calls",
                           "budget.max_usd", "budget.max_tokens", "repair.policy",
                           "repair.strategy", "loop.auto_resume")

#' Whether each of `keys` acted in one run, from its traces: TRUE, FALSE, or
#' NA when no event could say. `values` are the settings' values as text, in
#' either arm, which name the modules a card's switch turns on.
#' @noRd
exp_acted_run <- function(traces, keys, values = list()) {
  ev <- unlist(lapply(traces, function(tr) {
    Filter(function(d) is.list(d) && !is.null(d$event),
           lapply(tr$steps %||% list(), function(s) if (is.list(s)) s$detail))
  }), recursive = FALSE)
  dec <- do.call(rbind, lapply(traces, hr_decisions))
  # A setup row says what a setting was, a cap row of these kinds that a
  # limit was off, and the gate runs in every run with tests.
  if (NROW(dec)) {
    dec <- dec[!dec$point %in% c("setup", "cap off", "guard: test_gate") &
                 !(dec$point == "cap" & dec$choice %in% c("not enforced", "raised", "loosened")), ,
               drop = FALSE]
  }
  rules <- exp_acted_rules()
  guards <- unique(unname(.hr_guard_keys[setdiff(names(.hr_guard_keys), "test_gate")]))
  mods <- hr_modules()
  fired <- if (any(!keys %in% c(names(rules), guards, .hr_exp_decision_keys))) {
    do.call(rbind, lapply(traces, hr_module_indicators))
  }
  vapply(keys, function(k) {
    if (k %in% names(rules)) return(isTRUE(rules[[k]](ev)))
    if (k %in% dec$config_key || k %in% c(guards, .hr_exp_decision_keys)) {
      return(k %in% dec$config_key)
    }
    # Modules this setting switches on, by the names in its value.
    named <- trimws(unlist(strsplit(as.character(unlist(values[[k]])), ",", fixed = TRUE)))
    on <- vapply(seq_len(nrow(mods)), function(i) {
      card <- mods$card[[i]]
      !is.null(card) && identical(card$switch, k) && length(card$events) > 0L &&
        mods$name[i] %in% named
    }, logical(1))
    if (!any(on)) return(NA)
    any(fired$fires[paste(fired$kind, fired$name) %in% paste(mods$kind, mods$name)[on]] > 0L)
  }, logical(1))
}

#' The traces of a run folder, those of its resumes too, or NULL when there
#' is none or one cannot be read.
#' @noRd
exp_run_traces <- function(run_dir) {
  if (length(run_dir) != 1L || is.na(run_dir) || !dir.exists(run_dir)) return(NULL)
  f <- list_files(run_dir, pattern = "^trace(-resume-[0-9]+)?[.]json$", full.names = TRUE)
  if (!length(f)) return(NULL)
  tryCatch(lapply(f, function(x) suppressWarnings(hr_trace_read(x))), error = function(e) NULL)
}

#' The settings in which two arms differ, from the manifest's record of
#' each: its profile, and what it sets away from that profile. A list of
#' `keys` and `values` (both arms' values, by key), or NULL when the
#' manifest does not hold both.
#' @noRd
exp_arm_changes <- function(settings, arm, reference) {
  a <- settings[[arm]]
  b <- settings[[reference]]
  if (is.null(a) || is.null(b)) return(NULL)
  keys <- setdiff(union(names(a), names(b)), "profile")
  profile <- function(p, k) tryCatch(hr_config(p)$values[[k]], error = function(e) NULL)
  pa <- as_chr1(a[["profile"]], "laptop")
  pb <- as_chr1(b[["profile"]], "laptop")
  if (!identical(pa, pb)) {
    keys <- union(keys, tryCatch(hr_config_diff(hr_config(pb), hr_config(pa))$setting,
                                 error = function(e) character(0)))
  }
  value <- function(s, p, k) {
    v <- if (k %in% names(s)) s[[k]] else profile(p, k)
    as.character(unlist(v))
  }
  keep <- vapply(keys, function(k) !identical(value(a, pa, k), value(b, pb, k)), logical(1))
  keys <- keys[keep]
  list(keys = keys,
       values = stats::setNames(lapply(keys, function(k) c(value(a, pa, k), value(b, pb, k))), keys))
}

#' For each arm but the reference and its rerun, and each setting it
#' changed: in how many of its runs, and of the reference's, the setting
#' acted. "Never acted" is said only when the trace of every run of both arms
#' was read. NULL when the experiment does not record its arms' settings.
#' @noRd
exp_acted <- function(x, settings, others, reference) {
  if (!length(settings)) return(NULL)
  changes <- lapply(stats::setNames(others, others), function(a) {
    exp_arm_changes(settings, a, reference)
  })
  changes <- Filter(function(ch) length(ch$keys) > 0L, changes)
  if (!length(changes)) return(NULL)
  # One read of each trace, whichever arms need it.
  used <- c(names(changes), reference)
  dirs <- unique(as.character(x$run_dir[x$arm %in% used]))
  tally <- lapply(stats::setNames(dirs, dirs), function(d) {
    tr <- exp_run_traces(d)
    if (is.null(tr)) return(NULL)
    arm <- as.character(x$arm[match(d, as.character(x$run_dir))])
    lapply(changes[if (identical(arm, reference)) names(changes) else arm], function(ch) {
      exp_acted_run(tr, ch$keys, ch$values)
    })
  })
  rows <- lapply(names(changes), function(a) {
    keys <- changes[[a]]$keys
    count <- function(of) {
      own <- as.character(x$run_dir[x$arm == of])
      got <- Filter(Negate(is.null), lapply(own, function(d) {
        if (is.na(d)) NULL else tally[[d]][[a]]
      }))
      m <- matrix(as.logical(unlist(got)), nrow = length(keys))
      list(runs = length(got), unread = length(got) < length(own), acted = if (length(got)) unname(rowSums(m)) else
        rep(NA_real_, length(keys)))
    }
    mine <- count(a)
    ref <- count(reference)
    # The effect of a setting switched off shows in the reference's runs.
    acted <- mine$acted > 0 | ref$acted > 0
    # A run nobody could read may be the one in which it acted.
    if (mine$unread || ref$unread) acted[!acted] <- NA
    data.frame(arm = a, setting = keys, runs = mine$runs, acted_runs = as.integer(mine$acted),
               reference_runs = ref$runs, reference_acted_runs = as.integer(ref$acted),
               result = ifelse(is.na(acted), "cannot tell", ifelse(acted, "acted", "never acted")),
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

#' What the report says of them, in words.
#' @noRd
exp_acted_notes <- function(acted) {
  if (is.null(acted)) return(character(0))
  said <- function(result, text) {
    d <- acted[acted$result == result, , drop = FALSE]
    if (!nrow(d)) return(NULL)
    sprintf(text, paste(sprintf("%s (%s)", d$setting, d$arm), collapse = ", "))
  }
  c(said("never acted", paste0(
      "Never acted, in no run of the arm or of the reference: %s. A comparison whose change ",
      "never acted says nothing about the setting.")),
    said("cannot tell", paste0(
      "Cannot tell whether these acted, since no recorded event shows it or a trace is ",
      "missing: %s.")))
}
