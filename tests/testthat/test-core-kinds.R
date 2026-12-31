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

test_that("every registry of a registered kind reaches a parallel worker, with the profiles, cards and prompt sets", {
  local_registries()
  ag <- harnessr:::ag_state
  before <- mget(c("tools", "sandboxes", "loops", "prompt_sets"), envir = ag, ifnotfound = list(NULL))
  withr::defer(list2env(before, envir = ag))
  hr_register("verifier", "mine", fn = function(candidate, ctx) hr_verdict("passed", "ok"), description = "Mine.")
  hr_register("context_strategy", "own", fn = function(messages, ctx) list(messages = messages), description = "Mine.")
  hr_register("tool", "peek", fn = function(args, ctx) "x", description = "Mine.",
              tool = hr_tool("peek", "Look.", hr_schema(hr_param("path", "string"))))
  hr_register_profile("p1", list(context.strategy = "own"), objective = "cost")
  withr::defer(hr_unregister_profile("p1"))

  sent <- harnessr:::worker_state()
  held <- c(names(sent$core), unlist(lapply(sent$layers, function(l) names(l$values)), use.names = FALSE))
  expect_identical(setdiff(vapply(harnessr:::hr_kinds(), `[[`, "", "registry"), held), character(0))
  expect_true(all(c("profiles", "cards", "prompt_sets") %in% held))

  # As in a worker, whose own registries hold the built-in modules alone.
  ctx <- harnessr:::new_hr_ctx(regs = unserialize(serialize(sent, NULL)))
  st <- harnessr:::hr_state
  st$verifiers$mine <- st$context_strategies$own <- ag$tools$peek <- NULL
  hr_unregister_profile("p1")
  has <- function(item, trace) {
    c("mine" %in% hr_modules("verifier")$name, "own" %in% hr_modules("context_strategy")$name,
      "peek" %in% hr_modules("tool")$name, "p1" %in% hr_profiles()$name)
  }
  expect_identical(has(), rep(FALSE, 4))
  expect_identical(harnessr:::worker_item(has, ctx, NULL)(1)$value, rep(TRUE, 4))
})

test_that("what a registered module reads in the workspace goes along with steps, and not with other work", {
  local_registries()
  mine <- function(candidate, ctx) hr_verdict("passed", "ok")
  hr_register("verifier", "mine", fn = mine, description = "Mine.")
  of <- function(uses) harnessr:::worker_functions(hr_mock_client("x"), hr_options(), uses)$modules$verifier$mine$fn
  expect_identical(of(list(identity)), mine)
  expect_null(of(NULL))
})
