# test-core-kinds.R: the kinds of module the core is told about, and the
# version of the module contract it implements.

test_that("the contract version is 0.3, and signal calibrations keep 0.1", {
  expect_identical(harnessr:::hr_contract_version(), "0.4")
  expect_identical(harnessr:::.hr_signal_contract, "0.1")
})

test_that("the document layer registers its six kinds at load, the core its step, verifier and context strategy kinds, and the agent layer its tool, sandbox and loop kinds", {
  kinds <- harnessr:::hr_kinds()
  expect_identical(names(kinds),
                   c("extractor", "cleaner", "segmenter", "reader", "embedder", "protocol",
                     "step", "verifier", "context_strategy", "tool", "sandbox", "loop"))
  expect_identical(vapply(kinds, `[[`, "", "registry"),
                   c(extractor = "extractors", cleaner = "cleaners",
                     segmenter = "segmenters", reader = "readers",
                     embedder = "embedders", protocol = "protocols", step = "steps",
                     verifier = "verifiers", context_strategy = "context_strategies",
                     tool = "tools", sandbox = "sandboxes", loop = "loops"))
  # The model registry stays outside the module registry.
  expect_false("model" %in% names(kinds))
})

test_that("a registered kind can be read back", {
  st <- harnessr:::hr_state
  old <- st$kinds
  withr::defer(st$kinds <- old)
  harnessr:::hr_register_kind("probe", registry = "probes", note = "x")
  expect_identical(harnessr:::hr_kinds()$probe,
                   list(name = "probe", registry = "probes", note = "x"))
  expect_identical(names(harnessr:::hr_kinds())[seq_along(old)], names(old))
})

test_that("bad kinds and worker providers are refused", {
  expect_error(harnessr:::hr_register_kind(""), "non-empty")
  expect_error(harnessr:::hr_register_kind(NA_character_), "non-empty")
  expect_error(harnessr:::hr_register_worker_state("x", 1, identity), "functions")
  expect_error(harnessr:::hr_register_worker_state("", identity, identity), "name")
  expect_identical(names(harnessr:::hr_state$worker_providers), "doc")
})

test_that("a kind's own setting given twice is refused", {
  expect_error(hr_register_kind("twice", registry = "a", registry = "b"), "'registry'",
               class = "gr_bad_setting")
  expect_false("twice" %in% names(harnessr:::hr_kinds()))
})
