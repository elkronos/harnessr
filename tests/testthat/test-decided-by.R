# Who made a decision: a person, a rule or a model, in the record and the
# report. A bare name is a person's, as before.

decided_screening <- function() {
  cl <- hr_mock_client(function(messages, params) {
    '{"decision":"unclear","reason":"Not said.","criterion":null,"quote":null}'
  })
  dir <- tempfile("decided-")
  dir.create(dir)
  f <- file.path(dir, paste0(c("a", "b", "c", "d"), ".txt"))
  for (i in seq_along(f)) {
    writeLines(paste("Study number", i, "enrolled forty adults in two arms."), f[i])
  }
  gr_screen(f, question = "Does it work?", include = "Randomised", client = cl)
}

test_that("hr_decider() reads a name as a person's and keeps a rule or a model", {
  p <- hr_decider("A. Person")
  expect_identical(p$decided_by, "person")
  expect_identical(format(p), "A. Person")
  r <- hr_decider("two-draws", "rule", reason = "They agree.")
  expect_identical(format(r), "the rule two-draws")
  expect_output(print(r), "rule: two-draws")
  expect_output(print(r), "They agree.")
  expect_identical(hr_decider(r), r)
  expect_error(hr_decider(""), class = "gr_bad_setting")
  expect_error(hr_decider("x", "robot"), class = "gr_bad_setting")
})

test_that("a resolved record says who resolved it, and the counts keep them apart", {
  s <- decided_screening()
  # The model was asked about each, and could not say.
  expect_identical(s$trace$calls, 4L)
  expect_identical(s$table$decision, rep("unclear", 4))
  s <- gr_resolve(s, "a.txt", "include", by = "AB")
  s <- gr_resolve(s, "b.txt", "include", by = hr_decider("two-draws", "rule", "They agree."))
  s <- gr_resolve(s, "c.txt", "exclude", by = hr_decider("m-2", "model"))
  expect_identical(s$table$resolved_kind, c("person", "rule", "model", NA))
  expect_identical(s$table$resolved_reason[2], "They agree.")
  fl <- gr_flow(s)
  n <- function(what) fl$n[trimws(fl$stage) == what]
  expect_identical(as.integer(n("resolved by a person")), 1L)
  expect_identical(as.integer(n("resolved by a rule")), 1L)
  expect_identical(as.integer(n("resolved by a model")), 1L)
  expect_output(print(s), "1 decided by a rule with gr_resolve()", fixed = TRUE)
  notes <- Filter(function(x) identical(x$label, "screen.resolve"), s$trace$steps)
  expect_identical(vapply(notes, function(x) x$detail$decided_by, ""),
                   c("person", "rule", "model"))
  # A table resolved before the kind was kept counts as a person's.
  s$table$resolved_kind <- NULL
  fl <- gr_flow(s)
  expect_identical(as.integer(n("resolved by a person")), 3L)
  expect_length(n("resolved by a rule"), 0L)
})

test_that("a sign-off says what kind of decider signed, inside its hash", {
  p <- hr_propose("short", hr_contrast("short", "long", margin = 0.1),
                  change = list(prompt = "short"), hypothesis = "As good.", max_usd = 5)
  runs <- data.frame(arm = rep(c("short", "long"), 40),
                     task = rep(paste0("h", 1:40), each = 2), correct = TRUE,
                     spent_usd = rep(c(0.01, 0.02), 40))
  g <- hr_gate(p, runs)
  a <- hr_signoff(g, by = "A. Person")
  expect_identical(a$decided_by, "person")
  b <- hr_signoff(g, by = hr_decider("registered-rule", "rule", "It held."))
  expect_identical(b$decided_by, "rule")
  expect_identical(b$reason, "It held.")
  expect_output(print(b), "signed by the rule registered-rule")
  bare <- unclass(b)
  bare$hash <- NULL
  expect_identical(hr_hash(bare), b$hash)
  bare$decided_by <- "person"
  expect_false(identical(hr_hash(bare), b$hash))
})

test_that("a profile records who registered it", {
  on.exit({
    hr_unregister_profile("decided-a")
    hr_unregister_profile("decided-b")
  })
  hr_register_profile("decided-a", list(context.strategy = "clear_then_summary"),
                      objective = "cost")
  hr_register_profile("decided-b", list(context.strategy = "clear_then_summary"),
                      objective = "cost", by = hr_decider("signed-gate", "rule"))
  p <- hr_profiles()
  expect_identical(p$decided_by[match(c("decided-a", "decided-b"), p$name)], c("person", "rule"))
  expect_identical(p$by[match(c("decided-a", "decided-b"), p$name)], c(NA, "signed-gate"))
})

test_that("a consensus counts what the adjudicator and the rule settled", {
  sheet <- data.frame(document = paste0("d", 1:4, ".pdf"),
                      human_decision_1 = c("include", "include", "exclude", "exclude"),
                      human_decision_2 = c("include", "exclude", "exclude", "include"),
                      consensus = c(NA, "exclude", NA, NA), stringsAsFactors = FALSE)
  expect_identical(attr(gr_reference_consensus(sheet, "majority"), "decided"),
                   c(person = 1L, rule = 1L))
  expect_identical(attr(gr_reference_consensus(sheet, "any_include"), "decided"),
                   c(person = 0L, rule = 2L))
})

test_that("an actor field or a trace's own field given twice is refused", {
  old <- hr_options("actor")
  on.exit(hr_options(actor = old), add = TRUE)
  expect_error(hr_options(actor = c(approved_by = "Ann", approved_by = "Bob")), "'approved_by'",
               class = "gr_bad_option")
  expect_error(hr_options(actor = list(owner = "Ann", owner = "Bob")), "'owner'",
               class = "gr_bad_option")
  expect_identical(hr_options("actor"), old)
  expect_error(hr_trace(meta = list(study = "a", study = "b")), "'study'", class = "gr_bad_setting")
})
