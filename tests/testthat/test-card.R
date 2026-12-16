# test-card.R: module cards. The constructor checks each field, a carded
# module is held to the three card rules, the events a card declares are the
# ones the module records, and every built-in context strategy has a card.

ok_card <- function(...) {
  args <- list(purpose = "Does one thing.", trigger = "always", effect = "read_only",
               changes_requests = FALSE, extra_calls = FALSE, events = "guard",
               switch = "guards.empty_patch", default = "off")
  extra <- list(...)
  args[names(extra)] <- extra
  do.call(hr_card, args)
}

test_that("hr_card() checks each field", {
  card <- ok_card()
  expect_s3_class(card, "hr_card")
  expect_identical(card$egress, "none")
  expect_false(card$uses_hidden_tests)
  expect_identical(card$optimizer_scope, "none")
  expect_true(card$revalidate_on_model_change)
  expect_output(print(card), "Does one thing.", fixed = TRUE)
  bad <- list(purpose = "", trigger = "sometimes", effect = "writes", changes_requests = NA,
              extra_calls = "no", events = NA_character_, switch = 3, default = "maybe",
              out_of_scope = "", indicators = NA_character_, egress = c("none", "x.org"),
              untrusted_input = "yes", uses_hidden_tests = c(TRUE, FALSE),
              optimizer_scope = "all", revalidate_on_model_change = "yes", evidence = 1)
  for (nm in names(bad)) {
    args <- list()
    args[[nm]] <- bad[[nm]]
    expect_error(do.call(ok_card, args), class = "hr_bad_card", info = nm)
  }
  expect_error(ok_card(trigger = "condition"), "trigger_detail", class = "hr_bad_card")
  expect_s3_class(ok_card(trigger = "condition", trigger_detail = "when asked"), "hr_card")
  expect_s3_class(ok_card(events = character(0), switch = NA_character_), "hr_card")
})

test_that("hr_check_module() applies the three card rules", {
  fn <- function(x) x
  check <- function(card) {
    res <- hr_check_module(fn, function() fn(1), kind = "test", name = "t", card = card)
    stats::setNames(res$ok, res$rule)
  }
  plain <- hr_check_module(fn, function() fn(1))
  expect_false(any(startsWith(plain$rule, "card_")))
  good <- check(ok_card())
  expect_true(all(good[c("card_events_known", "card_default_quiet", "card_hidden_quiet")]))
  expect_false(check(ok_card(events = c("guard", "made_up")))[["card_events_known"]])
  expect_false(check(ok_card(default = "on", changes_requests = TRUE))[["card_default_quiet"]])
  expect_false(check(ok_card(default = "on", extra_calls = TRUE))[["card_default_quiet"]])
  expect_true(check(ok_card(default = "off", extra_calls = TRUE))[["card_default_quiet"]])
  expect_false(check(ok_card(uses_hidden_tests = TRUE,
                             changes_requests = TRUE))[["card_hidden_quiet"]])
  # Read from the card, so checked even when the module fails.
  res <- hr_check_module(fn, function() stop("no"), card = ok_card(events = "made_up"))
  expect_false(res$ok[res$rule == "card_events_known"])
  expect_error(hr_check_module(fn, function() 1, card = list()), class = "gr_bad_setting")
})

test_that("a card registered with a module is read back, listed and checked", {
  local_registries()
  hr_register("verifier", "carded_yes", fn = function(candidate, ctx) hr_verdict("passed", "ok"),
              card = ok_card(events = "guard"))
  expect_identical(hr_module_card("verifier", "carded_yes")$purpose, "Does one thing.")
  m <- hr_modules("verifier")
  expect_identical(utils::tail(names(m), 3), c("card", "version", "contract"))
  expect_s3_class(m$card[[which(m$name == "carded_yes")]], "hr_card")
  expect_null(m$card[[which(m$name == "tests")]])
  res <- hr_check_module(function(c, x) 1, function() 1, kind = "verifier", name = "carded_yes")
  expect_true("card_events_known" %in% res$rule)
  # Registered again without a card, it has none.
  hr_register("verifier", "carded_yes", fn = function(candidate, ctx) hr_verdict("passed", "ok"))
  expect_null(hr_module_card("verifier", "carded_yes"))
  expect_error(hr_module_card("verifier", "no_such"), class = "gr_bad_setting")
  expect_error(hr_module_card("ranker", "x"), class = "hr_unknown_kind")
  expect_error(hr_register("verifier", "x", fn = function(c, x) 1, card = list()),
               class = "gr_bad_setting")
})

test_that("every context strategy has a card, and each passes the card rules", {
  m <- hr_modules("context_strategy")
  expect_true(all(vapply(m$card, inherits, logical(1), "hr_card")))
  for (nm in m$name) {
    res <- harnessr:::card_rules(hr_module_card("context_strategy", nm))
    expect_true(all(vapply(res, function(r) r$ok, logical(1))), info = nm)
  }
  on <- m$name[vapply(m$card, function(cd) identical(cd$default, "on"), logical(1))]
  expect_identical(on, "clear_tool_outputs")
})

test_that("clear_tool_outputs records its events when on, and none when it is off", {
  msgs <- list(
    list(role = "user", content = "Fix the bug."),
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "c1", name = "read_file", arguments = "{}"))),
    list(role = "tool", tool_call_id = "c1", content = strrep("x <- 1\n", 200)),
    list(role = "assistant", content = "Found it."))
  run <- function(strategy) function() {
    tr <- hr_trace()
    hr_context_apply(strategy, msgs, budget = 400, recent = 1, trace = tr)
    tr
  }
  res <- hr_check_card_events("context_strategy", "clear_tool_outputs", run("clear_tool_outputs"),
                              run("none"))
  expect_true(res$ok)
  expect_identical(res$fired_on, 1L)
  expect_identical(res$fired_off, 0L)
  # Swapped, the check fails both ways.
  bad <- hr_check_card_events("context_strategy", "clear_tool_outputs", run("none"),
                              run("clear_tool_outputs"))
  expect_false(bad$ok)
  expect_identical(bad$missing_on, "compaction")
  expect_identical(bad$present_off, "compaction")
  expect_error(hr_check_card_events("context_strategy", "clear_tool_outputs", run("none"),
                                    function() 1), class = "gr_bad_setting")
})
