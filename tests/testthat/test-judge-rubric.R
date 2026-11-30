# test-judge-rubric.R: hr_judge_config() with a rubric object, and the key
# parts and hashes of configurations that take the rubric as a string.

# Hashes of string-rubric configurations, recorded at 19921b1 before
# hr_judge_config() took a rubric object. A string rubric must keep these
# exactly, so validation records made before then stay valid.
test_that("string-rubric configurations keep their golden hashes and key parts", {
  r <- "Does the response give the reference's answer?"
  pick <- "Which candidate is right?"
  schema <- list(type = "object",
                 properties = list(verdict = list(type = "string", enum = list("yes", "no")),
                                   reason = list(type = "string")))
  golden <- list(
    list(hr_judge_config("mock-model", r, mode = "grade"),
         "76e45eaf9cc6a64276303986ef0047e925a74cf3f98cba9f1569d3cef014f258"),
    list(hr_judge_config("mock-model", r, mode = "grade", orders = 1, positive = "fail"),
         "d5b31e6f973b9ef6beba7b75c1d43d48c1a5bfdcf80b739a7c1185059403c479"),
    list(hr_judge_config("mock-model", pick, mode = "select"),
         "4feba0780acea7b5b51093c70f124a92fcbaac35bb416a2f5a066695b3a6742c"),
    list(hr_judge_config("mock-model", pick, mode = "select", orders = 3),
         "1fed7de0f77f0e388c49481bc20ba594092add4aeadf39106ccd39958b249feb"),
    list(hr_judge_config("mock-model", pick, mode = "pairwise"),
         "26f868667b30b1bcab6b2427bf9624682362a59066ffdaf30b0c30eeec931d07"),
    list(hr_judge_config("mock-model", r, mode = "grade", schema = schema),
         "0f641bfac12f6f16825068641acb29407ccf38eec40702f1af41168c3b7dc640"))
  for (g in golden) expect_identical(g[[1]]$hash, g[[2]])
  cfg <- golden[[1]][[1]]
  expect_identical(cfg$rubric, r)
  v <- hr_judge_validate(cfg, data.frame(judge = rep(c(TRUE, FALSE), each = 60),
                                         human = rep(c(TRUE, FALSE), each = 60)), B = 0)
  expect_identical(names(v$config), c("model", "mode", "rubric", "prompt", "schema", "orders",
                                      "aggregation", "positive"))
})

# The rubric from vignette("evaluate"), section "Rubrics".
guide_rubric <- function(...) {
  args <- utils::modifyList(list(
    "Does the response give the reference's answer?",
    anchors = c(pass = "States the same figure as the reference.",
                fail = "States another figure, or none."),
    examples = data.frame(input = "What was revenue in 2024?",
                          output = "Revenue came to 45.2 million.",
                          grade = "pass", why = "The figure matches."),
    id = "faithful-answer", version = 1, author = "A. Person"), list(...))
  do.call(hr_rubric, args)
}

# A five-point scale where a 5 or a 4 passes.
five_point <- function() {
  hr_rubric("How well does the summary keep the source's findings?",
            levels = 5:1, scale = "ordinal", pass_levels = c("5", "4"),
            anchors = c("5" = "Every finding, nothing added.", "4" = "Every main finding.",
                        "3" = "Most findings.", "2" = "Few findings.", "1" = "None."))
}

# A mock judge that records each request and grades by `rule(user text)`.
rubric_judge <- function(rule) {
  log <- new.env()
  log$sent <- list()
  cl <- hr_mock_client(function(messages, params) {
    log$sent[[length(log$sent) + 1L]] <- list(messages = messages, params = params)
    sprintf('{"verdict": "%s", "reason": "checked"}', rule(messages[[2]]$content))
  })
  list(client = cl, log = log)
}

test_that("a rubric object is rendered, criterion then anchors then examples", {
  cfg <- hr_judge_config("mock-model", guide_rubric(), mode = "grade")
  expect_identical(cfg$rubric, paste(
    "Does the response give the reference's answer?",
    "",
    "Grades:",
    "- pass: States the same figure as the reference.",
    "- fail: States another figure, or none.",
    "",
    "Example 1:",
    "Input: What was revenue in 2024?",
    "Output: Revenue came to 45.2 million.",
    "Grade: pass",
    "Why: The figure matches.", sep = "\n"))
  # Anchors come in level order and an ordinal scale says which grade is best.
  five <- hr_judge_config("mock-model", five_point(), mode = "grade")
  expect_match(five$rubric, paste("Grades, best first:", "- 5: Every finding, nothing added.",
                                  "- 4: Every main finding.", sep = "\n"), fixed = TRUE)
  # Without anchors or examples the criterion stands alone.
  bare <- hr_judge_config("mock-model", hr_rubric("Is the answer right?"), mode = "grade")
  expect_identical(bare$rubric, "Is the answer right?")
})

test_that("select and pairwise judges refuse a rubric object", {
  r <- guide_rubric()
  for (m in c("select", "pairwise")) {
    expect_error(hr_judge_config("mock-model", r, mode = m), class = "hr_rubric_mode")
  }
  expect_error(hr_judge_config("mock-model", r), class = "hr_rubric_mode")
  expect_error(hr_judge(c("a", "b"), hr_mock_client(), rubric = r), class = "hr_rubric_mode")
  # The pass levels decide what passes, so `positive` is refused beside them.
  expect_error(hr_judge_config("mock-model", r, mode = "grade", positive = "pass"),
               class = "gr_bad_setting")
  # A rubric changed after it was built is refused.
  bent <- r
  bent$criterion <- "Is it right?"
  expect_error(hr_judge_config("mock-model", bent, mode = "grade"),
               class = "hr_rubric_hash_mismatch")
})

test_that("the key parts hold the rendered text, rubric_sha256 and the pass levels", {
  r <- guide_rubric()
  cfg <- hr_judge_config("mock-model", r, mode = "grade")
  v <- hr_judge_validate(cfg, data.frame(judge = rep(c(TRUE, FALSE), each = 60),
                                         human = rep(c(TRUE, FALSE), each = 60)), B = 0)
  expect_identical(names(v$config), c("model", "mode", "rubric", "rubric_sha256",
                                      "pass_levels", "prompt", "schema", "orders",
                                      "aggregation", "positive"))
  expect_identical(v$config$rubric_sha256, r$rubric_sha256)
  expect_identical(v$config$pass_levels, "pass")
  expect_null(v$config$positive)
  # The rendered text as a string is another configuration.
  expect_false(identical(hr_judge_config("mock-model", cfg$rubric, mode = "grade")$hash,
                         cfg$hash))
  # A new author or version leaves the configuration as it was.
  expect_identical(hr_judge_config("mock-model", guide_rubric(author = "B. Person", version = 2),
                                   mode = "grade")$hash, cfg$hash)
})

test_that("an anchor edit or a renderer change gives a new configuration hash", {
  cfg <- hr_judge_config("mock-model", guide_rubric(), mode = "grade")
  edited <- guide_rubric(anchors = c(pass = "States the same figure as the reference.",
                                     fail = "States another figure."))
  expect_false(identical(hr_judge_config("mock-model", edited, mode = "grade")$hash, cfg$hash))
  render <- harnessr:::rubric_render
  local_mocked_bindings(rubric_render = function(x) paste0(render(x), "\n"))
  changed <- hr_judge_config("mock-model", guide_rubric(), mode = "grade")
  expect_identical(changed$rubric_sha256, cfg$rubric_sha256)
  expect_false(identical(changed$hash, cfg$hash))
})

test_that("a rubric judge is asked for the rubric's levels and answers with them", {
  j <- rubric_judge(function(txt) "4")
  cfg <- hr_judge_config("mock-model", five_point(), mode = "grade")
  out <- hr_judge("The summary.", j$client, mode = "grade", reference = "The source.",
                  model = "mock-model", rubric = five_point())
  expect_identical(out$outcome, "answered")
  expect_identical(out$value, "4")
  expect_identical(out$config_hash, cfg$hash)
  expect_length(j$log$sent, 2L)
  for (s in j$log$sent) {
    enum <- unlist(s$params$schema$properties$verdict$enum)
    expect_identical(enum, c("5", "4", "3", "2", "1"))
    expect_match(s$messages[[2]]$content, "Allowed grades: 5, 4, 3, 2, 1.", fixed = TRUE)
    expect_match(s$messages[[2]]$content, cfg$rubric, fixed = TRUE)
  }
  # A verdict outside the levels fails as any disallowed verdict does.
  odd <- hr_judge("The summary.", rubric_judge(function(txt) "pass")$client, mode = "grade",
                  reference = "The source.", model = "mock-model", rubric = five_point())
  expect_identical(odd$outcome, "failed")
  expect_false(any(odd$verdicts$ok))
})

test_that("a schema of your own still wins, and the levels stay the only grades", {
  schema <- list(type = "object",
                 properties = list(verdict = list(type = "string",
                                                  enum = list("pass", "fail", "unsure")),
                                   reason = list(type = "string")))
  cfg <- hr_judge_config("mock-model", guide_rubric(), mode = "grade", schema = schema)
  expect_identical(cfg$grades, c("pass", "fail"))
  j <- rubric_judge(function(txt) "unsure")
  out <- hr_judge("x", j$client, mode = "grade", reference = "y", model = "mock-model",
                  rubric = guide_rubric(), schema = schema)
  expect_identical(j$log$sent[[1]]$params$schema, schema)
  expect_identical(out$outcome, "failed")
})

test_that("the scorer passes a verdict in pass_levels: a 4 of five is right, a 3 is not", {
  cfg <- hr_judge_config("mock-model", five_point(), mode = "grade")
  v <- hr_judge_validate(cfg, data.frame(judge = rep(c(TRUE, FALSE), each = 60),
                                         human = rep(c(TRUE, FALSE), each = 60)), B = 0)
  expect_true(hr_judge_valid(v, cfg))
  grade <- function(g) {
    hr_scorer_judge(cfg, v, rubric_judge(function(txt) g)$client)$fn("q", "an answer", "ref")
  }
  four <- grade("4")
  expect_true(four$correct)
  expect_identical(four$outcome, "4")
  three <- grade("3")
  expect_false(three$correct)
  expect_identical(three$failure_kind, "wrong")
  expect_true(grade("5")$correct)
  bad <- grade("six")
  expect_false(bad$correct)
  expect_identical(bad$outcome, "judge_failed")
})

test_that("hr_judge_valid voids a record when the rubric changes", {
  cfg <- hr_judge_config("mock-model", guide_rubric(), mode = "grade")
  v <- hr_judge_validate(cfg, data.frame(judge = rep(c(TRUE, FALSE), each = 60),
                                         human = rep(c(TRUE, FALSE), each = 60)), B = 0)
  expect_true(hr_judge_valid(v, cfg))
  edited <- guide_rubric(anchors = c(pass = "States the same figure as the reference.",
                                     fail = "States another figure."))
  ok <- hr_judge_valid(v, hr_judge_config("mock-model", edited, mode = "grade"))
  expect_false(ok)
  expect_match(attr(ok, "reason"), "rubric, rubric_sha256")
  # A record made with the string rubric does not hold for the rubric object.
  s <- hr_judge_config("mock-model", guide_rubric()$criterion, mode = "grade")
  vs <- hr_judge_validate(s, data.frame(judge = rep(c(TRUE, FALSE), each = 60),
                                        human = rep(c(TRUE, FALSE), each = 60)), B = 0)
  expect_false(hr_judge_valid(vs, cfg))
  expect_error(hr_scorer_judge(cfg, vs, hr_mock_client()), class = "hr_judge_unvalidated")
})

test_that("print names the rubric and its hash", {
  r <- guide_rubric()
  out <- capture.output(print(hr_judge_config("mock-model", r, mode = "grade")))
  expect_match(out, "grades: pass, fail (pass: pass)", fixed = TRUE, all = FALSE)
  expect_match(out, sprintf("rubric: faithful-answer, rubric_sha256 %s",
                            substr(r$rubric_sha256, 1, 12)), fixed = TRUE, all = FALSE)
  out5 <- capture.output(print(hr_judge_config("mock-model", five_point(), mode = "grade")))
  expect_match(out5, "grades: 5, 4, 3, 2, 1 (pass: 5, 4)", fixed = TRUE, all = FALSE)
  expect_match(out5, "rubric: How well does the summary keep the source's ..., rubric_sha256",
               fixed = TRUE, all = FALSE)
  long <- hr_rubric("One two three four five six seven eight nine ten.")
  outl <- capture.output(print(hr_judge_config("mock-model", long, mode = "grade")))
  expect_match(outl, "rubric: One two three four five six seven eight ..., rubric_sha256",
               fixed = TRUE, all = FALSE)
})

test_that("hr_judge_validate counts every pass level of a rubric as positive", {
  cfg <- hr_judge_config("mock-model", five_point(), mode = "grade")
  lab <- data.frame(judge = rep(c("5", "4", "3", "2"), each = 30),
                    human = rep(c("5", "4", "3", "2"), each = 30))
  v <- hr_judge_validate(cfg, lab, B = 0)
  expect_identical(c(v$n_pos, v$n_neg), c(60L, 60L))
  expect_equal(v$sensitivity$estimate, 1)
  expect_equal(v$specificity$estimate, 1)
  # A judge that calls a 3 a 4 passes items a person failed.
  lab$judge[lab$human == "3"] <- "4"
  expect_equal(hr_judge_validate(cfg, lab, B = 0)$specificity$estimate, 0.5)
  # A `positive` given by hand counts that one grade only: 30 items of 5.
  expect_error(hr_judge_validate(cfg, lab, positive = "5", B = 0),
               "30 and 90", class = "hr_judge_too_few_labels")
})

test_that("hr_judge_validate reads integer grades as rubric levels", {
  cfg <- hr_judge_config("mock-model", five_point(), mode = "grade")
  # read.csv() gives integer columns for grades on a 5:1 scale.
  lab <- data.frame(judge = rep(5:2, each = 30), human = rep(5:2, each = 30))
  v <- hr_judge_validate(cfg, lab, B = 0)
  expect_identical(c(v$n_pos, v$n_neg), c(60L, 60L))
  expect_equal(v$sensitivity$estimate, 1)
  # Integer grades with no pass level among them name the pass levels.
  low <- data.frame(judge = rep(3:2, each = 60), human = rep(3:2, each = 60))
  err <- expect_error(hr_judge_validate(cfg, low, B = 0), class = "gr_bad_setting")
  expect_match(conditionMessage(err), "pass levels (\"5\", \"4\")", fixed = TRUE)
  expect_no_match(conditionMessage(err), "Set `positive`", fixed = TRUE)
  # Logical labels beside a rubric object point to the levels, not to `positive`.
  tf <- data.frame(judge = rep(c(TRUE, FALSE), 60), human = rep(c(TRUE, FALSE), 60))
  err <- expect_error(hr_judge_validate(cfg, tf, positive = "5", B = 0),
                      class = "gr_bad_setting")
  expect_match(conditionMessage(err), "leave `positive` `NULL`", fixed = TRUE)
})
