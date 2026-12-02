# helper-judge-admission.R: the once-per-session warning hr_scorer_judge()
# gives for a judge scorer built without an admission.
#
# Whether a test sees the warning depends on what ran before it in the
# session. The suite marks it as given before any test runs, so the tests of
# other behaviour that build such a scorer see no warning whatever the file
# order. test-admission-gate.R tests the warning itself.
local({
  st <- harnessr:::hr_state
  st$judge_not_admitted_warned <- TRUE
})

# Clear the record of the warning for the rest of the calling test, so the
# test sees the first warning, and put the record back afterwards.
local_judge_admission_warning <- function(env = parent.frame()) {
  st <- harnessr:::hr_state
  old <- st$judge_not_admitted_warned
  st$judge_not_admitted_warned <- NULL
  withr::defer(st$judge_not_admitted_warned <- old, envir = env)
  invisible(NULL)
}
