# test-propose-gate.R: proposals registered before they are tested, a gate
# on held-out tasks, and a sign-off that changes nothing.

gate_runs <- function(n_tasks = 72, new_rate = 1, ref_rate = 1, new_usd = 0.01, ref_usd = 0.02,
                      started = format(Sys.time() + 5, "%Y-%m-%dT%H:%M:%OS3Z", tz = "UTC"),
                      prefix = "h") {
  set.seed(1)
  rows <- lapply(seq_len(n_tasks), function(i) {
    t <- sprintf("%s%02d", prefix, i)
    data.frame(arm = c("new", "reference"), task = t, cluster = paste0("c", (i - 1) %/% 2),
               seed = 1L, correct = c(i / n_tasks <= new_rate, i / n_tasks <= ref_rate),
               status = "passed", spent_usd = c(new_usd, ref_usd), started = started,
               stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}
prop <- function(...) {
  hr_propose("cheaper", hr_contrast("new", "reference", margin = 0.1),
             change = list(prompt = "short"), hypothesis = "Shorter prompts pass as often.",
             search_tasks = c("s01", "s02"), max_usd = 5, ...)
}

test_that("a proposal is hashed and time-stamped, and checks its arguments", {
  p <- prop()
  expect_s3_class(p, "hr_proposal")
  expect_match(p$hash, "^[0-9a-f]+$")
  expect_output(print(p), "new vs reference, margin 0.1")
  expect_error(hr_propose("x", list(), "c", "h", max_usd = 1), class = "gr_bad_setting")
  expect_error(hr_propose("x", hr_contrast("a", "b", 0.1), "c", "", max_usd = 1),
               class = "gr_bad_setting")
  expect_error(hr_propose("x", hr_contrast("a", "b", 0.1), "c", "h", max_usd = Inf),
               class = "gr_bad_setting")
})

test_that("a held-out experiment that holds up passes, and a sign-off records it", {
  p <- prop()
  g <- hr_gate(p, gate_runs(new_rate = 1, ref_rate = 1))
  expect_s3_class(g, "hr_gate")
  expect_identical(g$verdict, "pass")
  expect_identical(g$tasks, 72L)
  expect_identical(g$clusters, 36L)
  expect_equal(g$cost[["new"]], 0.01)
  expect_output(print(g), "PASS")
  s <- hr_signoff(g, by = "A. Person", note = "Read the runs.")
  expect_s3_class(s, "hr_signoff")
  expect_identical(s$gate_hash, g$hash)
  expect_identical(s$proposal_hash, p$hash)
  expect_error(hr_signoff(g, by = ""), class = "gr_bad_setting")
})

test_that("a worse or dearer arm fails, and a failed gate cannot be signed", {
  p <- prop()
  worse <- hr_gate(p, gate_runs(new_rate = 0.5, ref_rate = 1))
  expect_identical(worse$verdict, "fail")
  expect_match(worse$reasons[1], "lower end")
  expect_error(hr_signoff(worse, by = "A. Person"), class = "hr_gate_failed")
  dear <- hr_gate(p, gate_runs(new_usd = 0.04))
  expect_identical(dear$verdict, "fail")
  expect_match(dear$reasons, "did not cost less")
  tampered <- dear
  tampered$verdict <- "pass"
  expect_error(hr_signoff(tampered, by = "A. Person"), class = "hr_gate_changed")
})

test_that("the gate refuses what would make its verdict meaningless", {
  p <- prop()
  changed <- p
  changed$contrast$margin <- 0.5
  expect_error(hr_gate(changed, gate_runs()), class = "hr_proposal_changed")
  early <- gate_runs(started = "2000-01-01T00:00:00.000Z")
  expect_error(hr_gate(p, early), class = "hr_registration_after_scoring")
  reused <- gate_runs(prefix = "s")
  expect_error(hr_gate(p, reused), class = "hr_gate_not_heldout")
  costly <- gate_runs(new_usd = 1, ref_usd = 1)
  expect_error(hr_gate(p, costly), class = "hr_gate_over_budget")
  one_arm <- gate_runs()
  one_arm <- one_arm[one_arm$arm == "new", ]
  expect_error(hr_gate(p, one_arm), class = "gr_bad_setting")
})
