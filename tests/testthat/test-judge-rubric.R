# test-judge-rubric.R: hr_judge_config() with a rubric object, and the key
# parts and hashes of configurations that take the rubric as a string.

# Hashes of string-rubric configurations, recorded at 19921b1 before
# hr_judge_config() took a rubric object. A string rubric must keep these
# exactly, so validation records made before then stay valid.
test_that("string-rubric configurations keep their golden hashes and key parts", {
  skip_if_not_installed("digest")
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
