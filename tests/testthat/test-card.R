# test-card.R: module cards. The constructor checks each field, a carded
# module is held to the three card rules, the events a card declares are the
# ones the module records, and every built-in context strategy, tool,
# verifier and loop has a card.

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
  expect_identical(m$card[[which(m$name == "tests")]]$switch, "verifier.kind")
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

test_that("every built-in tool, verifier and loop has a card that keeps the card rules", {
  m <- hr_modules()
  m <- m[m$kind %in% c("tool", "verifier", "loop", "context_strategy"), ]
  expect_identical(sum(m$kind == "tool"), 11L)
  expect_identical(sum(m$kind == "verifier"), 3L)
  expect_identical(sum(m$kind == "loop"), 1L)
  has <- !vapply(m$card, is.null, logical(1))
  expect_true(all(has), info = paste(m$name[!has], collapse = ", "))
  for (i in seq_len(nrow(m))) {
    rules <- harnessr:::card_rules(m$card[[i]])
    for (r in rules) expect_true(r$ok, info = paste(m$kind[i], m$name[i], r$rule))
  }
  on <- function(kind) {
    k <- m[m$kind == kind, ]
    sort(k$name[vapply(k$card, function(cd) identical(cd$default, "on"), logical(1))])
  }
  # On by default: the default catalog's six tools, the tests verifier and
  # the loop.
  expect_identical(on("tool"), sort(c("bash", "create", "edit", "run_tests", "search", "view")))
  expect_identical(on("verifier"), "tests")
  expect_identical(on("loop"), "react_min")
  expect_true(hr_module_card("verifier", "tests")$uses_hidden_tests)
  expect_true(hr_module_card("verifier", "entailment")$extra_calls)
  expect_identical(hr_module_card("tool", "search_docs")$switch, "tools.extra")
})

test_that("hr_set_module_card() attaches a card to a registered module, and takes it away", {
  local_registries()
  hr_register("step", "shout", fn = function(input, ctx) toupper(input), input = "answer",
              output = "state")
  expect_null(hr_module_card("step", "shout"))
  expect_identical(hr_set_module_card("step", "shout", ok_card()), "shout")
  expect_identical(hr_module_card("step", "shout")$purpose, "Does one thing.")
  hr_set_module_card("step", "shout", NULL)
  expect_null(hr_module_card("step", "shout"))
  expect_error(hr_set_module_card("step", "nobody", ok_card()), class = "gr_bad_setting")
  expect_error(hr_set_module_card("step", "shout", list()), class = "gr_bad_setting")
  expect_error(hr_set_module_card("ranker", "x", ok_card()), class = "hr_unknown_kind")
})

test_that("switch_values say when a module is on, where its switch does not name it", {
  card <- function(...) hr_card("p", "model", "read_only", FALSE, FALSE, character(0), ...)
  on <- harnessr:::card_is_on
  expect_identical(card("a.b", "off")$switch_values, character(0))
  expect_error(card("a.b", "off", switch_values = c("*", "x")), class = "hr_bad_card")
  expect_error(card("a.b", "off", switch_values = NA_character_), class = "hr_bad_card")
  expect_error(card("a.b", "off", switch_values = 1), class = "hr_bad_card")
  # No switch: neither on nor off. A setting the values do not hold: the default.
  expect_true(is.na(on(card(NA, "off"), "m", list())))
  expect_true(on(card("a.b", "on"), "m", list()))
  expect_false(on(card("a.b", "off"), "m", list()))
  # A flag; a value that names the module; the card's own values; any value.
  expect_true(on(card("a.b", "off"), "m", list(a.b = TRUE)))
  expect_false(on(card("a.b", "off"), "m", list(a.b = FALSE)))
  expect_true(on(card("a.b", "off"), "m", list(a.b = c("x", "m"))))
  expect_false(on(card("a.b", "off"), "m", list(a.b = "x")))
  expect_false(on(card("a.b", "off"), "m", list(a.b = character(0))))
  expect_true(on(card("a.b", "off", switch_values = c("s1", "s2")), "m", list(a.b = "s2")))
  expect_false(on(card("a.b", "off", switch_values = "s1"), "m", list(a.b = "m")))
  expect_true(on(card("a.b", "off", switch_values = "*"), "m", list(a.b = "anything")))
  expect_false(on(card("a.b", "off", switch_values = "*"), "m", list(a.b = character(0))))
  expect_false(on(card("a.b", "off", switch_values = "*"), "m", list(a.b = FALSE)))
  expect_false(on(card("a.b", "off", switch_values = "*"), "m", list(a.b = "")))
  expect_false(on(card("a.b", "off", switch_values = "*"), "m", list(a.b = NA)))
  expect_true(on(card("a.b", "off", switch_values = "*"), "m", list(a.b = list(x = c(1, 2)))))
  # A second setting the card requires must be set too.
  need <- card("a.b", "off", requires = "c.d")
  expect_identical(need$requires, "c.d")
  expect_false(on(need, "m", list(a.b = TRUE)))
  expect_false(on(need, "m", list(a.b = TRUE, c.d = list())))
  expect_true(on(need, "m", list(a.b = TRUE, c.d = list(k = 1))))
  expect_false(on(need, "m", list(a.b = FALSE, c.d = list(k = 1))))
  expect_error(card("a.b", "off", requires = ""), class = "hr_bad_card")
  expect_error(card("a.b", "off", requires = 1), class = "hr_bad_card")
  expect_identical(hr_module_card("tool", "set_parameter")$requires, "params.model_bounds")
  # Each built-in card agrees with its own default under the default configuration.
  m <- hr_modules()
  values <- hr_config("laptop")$values
  for (i in which(!vapply(m$card, is.null, logical(1)))) {
    c0 <- m$card[[i]]
    if (is.na(c0$switch)) next
    expect_identical(on(c0, m$name[i], values), identical(c0$default, "on"),
                     info = paste(m$kind[i], m$name[i]))
  }
  # A tool of the catalog is on in the tool sets that hold it.
  expect_setequal(hr_module_card("tool", "bash")$switch_values, c("bash_plus_atomic", "bash_only"))
  expect_identical(hr_module_card("tool", "view")$switch_values, "bash_plus_atomic")
})

test_that("hr_module_graph() draws every module, and marks those a configuration switches on", {
  skip_if_not_installed("xml2")
  m <- hr_modules()
  svg <- hr_module_graph()
  expect_type(svg, "character")
  expect_length(svg, 1L)
  doc <- xml2::xml_ns_strip(xml2::read_xml(svg))
  expect_identical(xml2::xml_name(doc), "svg")
  expect_identical(xml2::xml_name(xml2::xml_children(doc)[1:2]), c("title", "desc"))
  expect_length(xml2::xml_find_all(doc, "//script|//a|//image|//foreignObject"), 0L)
  texts <- xml2::xml_text(xml2::xml_find_all(doc, "//text"))
  expect_true(all(m$name %in% texts))
  expect_true(all(unique(m$kind) %in% texts))
  # One box per module: the background and one rect each.
  expect_length(xml2::xml_find_all(doc, "//rect"), nrow(m) + 1L)
  state <- function(svg, name) {
    t <- xml2::xml_text(xml2::xml_find_all(xml2::xml_ns_strip(xml2::read_xml(svg)), "//text"))
    sub(":.*$", "", t[which(t == name)[1] + 1L])
  }
  expect_identical(state(svg, "clear_tool_outputs"), "on")
  expect_identical(state(svg, "state_snapshot"), "off")
  expect_identical(state(svg, "quote"), "no switch")
  expect_identical(state(svg, "copy"), "no card")
  # Under a configuration, by its settings.
  cfg <- hr_config("laptop", context.strategy = "state_snapshot", tools.catalog = "bash_only")
  under <- hr_module_graph(cfg)
  expect_identical(state(under, "state_snapshot"), "on")
  expect_identical(state(under, "clear_tool_outputs"), "off")
  expect_identical(state(under, "bash"), "on")
  expect_identical(state(under, "view"), "off")
  expect_match(under, substr(hr_config_hash(cfg), 1, 12), fixed = TRUE)
  # The same modules as the printed configuration's line.
  on <- harnessr:::config_modules_on(cfg$values)
  expect_match(under, sprintf("%d on under", nrow(on)), fixed = TRUE)
  # One kind, a file, and bad arguments.
  one <- hr_module_graph(kind = "verifier")
  expect_false(grepl("clear_tool_outputs", one, fixed = TRUE))
  one_text <- xml2::xml_text(xml2::xml_find_all(xml2::xml_ns_strip(xml2::read_xml(one)), "//text"))
  expect_true(all(m$name[m$kind == "verifier"] %in% one_text))
  expect_match(one, sprintf("%d modules of 1 kinds", sum(m$kind == "verifier")), fixed = TRUE)
  expect_error(hr_module_graph(kind = character(0)), class = "gr_bad_setting")
  f <- withr::local_tempfile(fileext = ".svg")
  expect_identical(hr_module_graph(path = f), f)
  expect_identical(xml2::xml_name(xml2::read_xml(f)), "svg")
  expect_error(hr_module_graph(kind = "nope"), class = "gr_bad_setting")
  expect_error(hr_module_graph(config = list()), class = "gr_bad_setting")
  expect_error(hr_module_graph(path = ""), class = "gr_bad_setting")
  # A module's name is text, never markup.
  local_registries()
  hr_register("verifier", "a<b&\"c", function(candidate, ctx) NULL)
  expect_match(hr_module_graph(kind = "verifier"), "a&lt;b&amp;&quot;c", fixed = TRUE)
  # A control character XML forbids is dropped, and a very long name is cut
  # to fit: the drawing stays well formed and inside its width.
  hr_register("verifier", "x\001y", function(candidate, ctx) NULL)
  hr_register("verifier", strrep("n", 300), function(candidate, ctx) NULL)
  doc <- xml2::xml_ns_strip(xml2::read_xml(hr_module_graph(kind = "verifier")))
  r <- xml2::xml_find_all(doc, "//rect")
  right <- as.numeric(xml2::xml_attr(r, "x")) + as.numeric(xml2::xml_attr(r, "width"))
  expect_true(all(right <= 1000))
  expect_true("x y" %in% xml2::xml_text(xml2::xml_find_all(doc, "//text")))
})

test_that("a module registered again through its kind's own function has no old card", {
  local_registries()
  card <- hr_card(purpose = "Reads it all.", trigger = "always", effect = "read_only",
                  changes_requests = FALSE, extra_calls = FALSE, events = character(0),
                  switch = NA, default = "off")
  read <- function(chunks, question, spec, client, trace) NULL
  add <- function() gr_register_reader("carded", read, signature = "all|1|none")
  add()
  hr_set_module_card("reader", "carded", card)
  hr_set_module_card("reader", "stuff", card)
  add()
  expect_null(hr_module_card("reader", "carded"))
  expect_identical(hr_module_card("reader", "stuff"), card)
  gr_register_cleaner("carded", function(text) text)
  hr_set_module_card("cleaner", "carded", card)
  gr_register_cleaner("carded", function(text) text)
  expect_null(hr_module_card("cleaner", "carded"))
  # hr_register() still sets the card it is given.
  hr_register("reader", "carded", read, signature = "all|1|none", card = card)
  expect_identical(hr_module_card("reader", "carded"), card)
})

test_that("a card's print says what its comparison is with", {
  out <- capture.output(print(hr_module_card("context_strategy", "clear_tool_outputs")))
  expect_match(out, "against the defaults, changes requests: no", fixed = TRUE, all = FALSE)
})

test_that("the start-up message names only what the missing packages are for", {
  text <- harnessr:::missing_packages_text
  expect_match(text(c("pdftools", "tesseract", "magick")), "Needed for: PDF, OCR.", fixed = TRUE)
  expect_match(text("xml2"), "Needed for: HTML and Word files.", fixed = TRUE)
})

test_that("the listing says where the summary strategy works", {
  m <- hr_modules()
  about <- m$description[m$kind == "context_strategy" & m$name == "summary"]
  expect_match(about, "hr_conversation(condense = \"summary\")", fixed = TRUE)
  expect_error(hr_config("laptop", context.strategy = "summary"), class = "gr_bad_setting")
})
