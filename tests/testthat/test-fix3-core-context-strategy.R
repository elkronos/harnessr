# test-fix3-core-context-strategy.R: a strategy run tokenises each message
# once; removed text with CRLF line ends is found in a run read back from a
# store; repeated call ids do not overstate what changed; a `recent` or
# `budget` past the integer range is taken.

fix3_ctx_history <- function(n, id = function(i) paste0("c", i), eol = "\n") {
  big <- paste(rep("output line of a tool that is long", 200), collapse = eol)
  m <- list(list(role = "system", content = "sys"), list(role = "user", content = "task"))
  for (i in seq_len(n)) {
    m <- c(m, list(
      list(role = "assistant", content = "",
           tool_calls = list(list(id = id(i), name = "view",
                                  arguments = sprintf("{\"path\":\"f%d.R\"}", i)))),
      list(role = "tool", tool_call_id = id(i), content = paste0(big, eol, "result ", i))))
  }
  m
}

# Runs `code` under a tokenizer that counts the strings it is given.
fix3_ctx_counted <- function(code) {
  seen <- 0L
  old <- hr_tokenizer()
  hr_set_tokenizer("fix3_counting", function(text) {
    seen <<- seen + length(text)
    as.integer(ceiling(nchar(text) / 4))
  })
  on.exit({
    hr_set_tokenizer(old)
    state <- harnessr:::hr_state
    state$tokenizers[["fix3_counting"]] <- NULL
  })
  value <- code()
  list(value = value, strings = seen)
}

test_that("a strategy run that changes nothing tokenises each message once", {
  m <- fix3_ctx_history(20)
  for (strategy in c("none", "clear_tool_outputs", "clear_then_summary", "state_snapshot")) {
    r <- fix3_ctx_counted(function() hr_context_apply(strategy, m, 1e6))
    expect_false(r$value$changed)
    expect_identical(r$value$tokens_after, r$value$tokens_before)
    expect_lte(r$strings, length(m))
  }
})

test_that("a strategy run that clears results gives the counts it gave before", {
  m <- fix3_ctx_history(10)
  r <- fix3_ctx_counted(function() hr_context_apply("clear_tool_outputs", m, 5000))
  out <- r$value
  expect_true(out$changed)
  # Each message once, each stub once: not once per pass over the history.
  expect_lte(r$strings, length(m) + length(out$changes) + 1L)
  # Under the default tokenizer, the counts are those of a plain count.
  out <- hr_context_apply("clear_tool_outputs", m, 5000)
  expect_identical(out$tokens_before, harnessr:::context_tokens(m, NULL))
  expect_identical(out$tokens_after, harnessr:::context_tokens(out$messages, NULL))
  expect_identical(vapply(out$changes, function(ch) ch$tokens, integer(1)),
                   vapply(out$changes, function(ch) {
                     harnessr:::context_tokens(m[ch$index], NULL)
                   }, integer(1)))
})

test_that("context_tokens() with the counts of a run equals the plain count", {
  m <- fix3_ctx_history(4)
  ctx <- harnessr:::context_ctx(1000, 0.7, 0.5, 2L, NULL, NULL, NULL, NULL)
  plain <- harnessr:::context_tokens(m, NULL)
  expect_identical(harnessr:::context_tokens(m, NULL, ctx$counts), plain)
  expect_identical(harnessr:::context_tokens(c(m, m[3:4]), NULL, ctx$counts),
                   harnessr:::context_tokens(c(m, m[3:4]), NULL))
  expect_identical(harnessr:::context_tokens(list(), NULL, ctx$counts), 0L)
})

test_that("removed text with CRLF line ends is found in a run read back from a store", {
  m <- fix3_ctx_history(10, eol = "\r\n")
  tr <- hr_trace()
  hr_call(hr_mock_client(), m, trace = tr, label = "agent.step.1")
  out <- hr_context_apply("clear_tool_outputs", m, 5000, trace = tr)
  live <- hr_context_removed(tr)
  expect_identical(nrow(live), length(out$changes))
  expect_true(all(live$found))
  expect_true(all(grepl("\r\n", live$text, fixed = TRUE)))
  s <- hr_store(tempfile("fix3-store-"))
  back <- hr_context_removed(hr_store_get(s, hr_store_put(s, tr)))
  expect_true(all(back$found))
  expect_true(all(is.na(back$why_missing)))
  expect_identical(back$text, gsub("\r\n", "\n", live$text, fixed = TRUE))
  f <- tempfile(fileext = ".json")
  hr_trace_save(tr, f)
  expect_true(all(hr_context_removed(hr_trace_read(f))$found))
})

test_that("a trace that recorded the hash of CRLF text as sent still finds it", {
  m <- fix3_ctx_history(10, eol = "\r\n")
  tr <- hr_trace()
  hr_call(hr_mock_client(), m, trace = tr, label = "agent.step.1")
  hr_context_apply("clear_tool_outputs", m, 5000, trace = tr)
  at <- which(vapply(tr$steps, function(s) identical(s$label, "event.compaction"), logical(1)))
  for (k in seq_along(tr$steps[[at]]$detail$changes)) {
    i <- tr$steps[[at]]$detail$changes[[k]]$index
    tr$steps[[at]]$detail$changes[[k]]$sha256 <-
      digest::digest(m[[i]]$content, algo = "sha256", serialize = FALSE)
  }
  expect_true(all(hr_context_removed(tr)$found))
})

test_that("the recorded hash of text without CRLF is the hash of the text", {
  m <- fix3_ctx_history(10)
  out <- hr_context_apply("clear_tool_outputs", m, 5000)
  for (ch in out$changes) {
    expect_identical(ch$sha256, digest::digest(m[[ch$index]]$content, algo = "sha256",
                                               serialize = FALSE))
  }
})

test_that("results that share a call id are recorded as changed only when they changed", {
  m <- fix3_ctx_history(10, id = function(i) "call_0")
  out <- hr_context_apply("clear_tool_outputs", m, 5000)
  differ <- which(vapply(seq_along(m), function(i) {
    !identical(m[[i]]$content, out$messages[[i]]$content)
  }, logical(1)))
  expect_gt(length(differ), 0L)
  expect_lt(length(differ), 10L)
  expect_identical(vapply(out$changes, function(ch) ch$index, integer(1)), differ)
  expect_true(all(vapply(out$changes, function(ch) ch$action, "") == "stubbed"))
})

test_that("with a shared call id, a fold records the oldest results as gone", {
  m <- fix3_ctx_history(6, id = function(i) "call_0")
  before <- m
  after <- m[c(1:2, 9:14)]
  ch <- harnessr:::context_changes(before, after, NULL)
  expect_identical(vapply(ch, function(x) x$index, integer(1)), 3:8)
  expect_true(all(vapply(ch, function(x) x$action, "") == "removed"))
  # Two equal messages of which the older went: the older is the one named.
  same <- list(list(role = "user", content = "again"), list(role = "assistant", content = "ok"),
               list(role = "user", content = "again"))
  ch <- harnessr:::context_changes(same, same[2:3], NULL)
  expect_identical(vapply(ch, function(x) x$index, integer(1)), 1L)
})

test_that("state_snapshot stubs the stale result itself when calls share an id", {
  big <- function(tag) paste(c(tag, rep("output line of a tool that is long", 100)),
                             collapse = "\n")
  call <- function(path) {
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "x", name = "view",
                                arguments = sprintf("{\"path\":\"%s\"}", path))))
  }
  res <- function(tag) list(role = "tool", tool_call_id = "x", content = big(tag))
  m <- list(list(role = "user", content = "task"),
            call("a.R"), res("first a"),
            call("b.R"), res("first b"),
            call("b.R"), res("second b"),
            list(role = "assistant", content = "Done."))
  one <- harnessr:::context_tokens(m[3], NULL)
  out <- hr_context_apply("state_snapshot", m, budget = ceiling(4.2 * one), recent = 1)
  expect_true(out$changed)
  expect_true(startsWith(out$messages[[3]]$content, "first a"))
  expect_true(startsWith(out$messages[[5]]$content, "[Tool output cleared"))
  expect_true(startsWith(out$messages[[7]]$content, "second b"))
  expect_identical(vapply(out$changes, function(ch) ch$index, integer(1)), 5L)
})

test_that("state_snapshot with distinct ids clears as before", {
  m <- fix3_ctx_history(3)
  m[[7]]$tool_calls[[1]]$arguments <- m[[3]]$tool_calls[[1]]$arguments
  m <- c(m, list(list(role = "assistant", content = "Done.")))
  one <- harnessr:::context_tokens(m[4], NULL)
  out <- hr_context_apply("state_snapshot", m, budget = ceiling(4.2 * one), recent = 1)
  expect_true(startsWith(out$messages[[4]]$content, "[Tool output cleared"))
  expect_identical(out$messages[[6]]$content, m[[6]]$content)
  expect_identical(out$messages[[8]]$content, m[[8]]$content)
})

test_that("`recent` and `budget` past the integer range are taken", {
  m <- list(list(role = "user", content = strrep("word ", 5000)),
            list(role = "assistant", content = "ok"))
  out <- expect_no_warning(hr_context_apply("clear_tool_outputs", m, 5000, recent = Inf))
  expect_false(out$changed)
  expect_no_warning(hr_context_apply("clear_tool_outputs", m, 5000, recent = 3e9))
  out <- expect_no_warning(hr_context_apply("clear_tool_outputs", m, 3e9))
  expect_false(out$changed)
  # Every message protected: nothing is cut, however far over the budget.
  h <- fix3_ctx_history(10)
  all_kept <- hr_context_apply("clear_tool_outputs", h, 5000, recent = Inf)
  expect_false(all_kept$changed)
  expect_identical(all_kept$messages, hr_context_apply("none", h, 5000)$messages)
  expect_error(hr_context_apply("clear_tool_outputs", m, Inf), class = "gr_bad_setting")
  expect_error(hr_context_apply("clear_tool_outputs", m, 5000, recent = -1),
               class = "gr_bad_setting")
})

test_that("in a C locale a call is told by its path and arguments as they are, marked as UTF-8 or not", {
  marked <- enc2utf8("{\"path\":\"caf\u00e9.R\",\"new\":\"\u00e9\"}")
  bare <- rawToChar(charToRaw(marked))
  key <- function(json) harnessr:::context_call_key(list(name = "edit", arguments = json))
  got <- withr::with_locale(c(LC_CTYPE = "C"), list(key(bare), key(marked)))
  for (k in got) {
    expect_identical(charToRaw(k$path), charToRaw(enc2utf8("caf\u00e9.R")))
    expect_false(grepl("<c3>", k$sig, fixed = TRUE))
  }
  expect_identical(charToRaw(got[[1]]$sig), charToRaw(got[[2]]$sig))
})

test_that("state_snapshot keeps a person's own message that opens like a snapshot", {
  task <- "State of the work so far: the parser is done. Your task: fix the lexer."
  h <- function(source = NULL) {
    c(list(c(list(role = "user", content = task), if (!is.null(source)) list(source = source))),
      fix3_ctx_history(6)[-1])
  }
  for (src in list("task", NULL)) {
    out <- hr_context_apply("state_snapshot", h(src), budget = 300, recent = 1)
    expect_true(out$changed)
    text <- vapply(out$messages, function(m) as.character(m$content), "")
    expect_identical(sum(text == task), 1L)
    expect_false(any(vapply(out$changes, function(ch) identical(ch$action, "removed"), TRUE)))
    # The package's own snapshot is still replaced, with its source or, as
    # in a recording, without: there is only ever one.
    strip <- function(m) m[setdiff(names(m), "source")]
    for (again in list(out$messages, lapply(out$messages, strip))) {
      again <- c(again, fix3_ctx_history(4)[-1])
      two <- hr_context_apply("state_snapshot", again, budget = 300, recent = 1)
      text <- vapply(two$messages, function(m) as.character(m$content), "")
      expect_identical(sum(startsWith(text, "State of the work so far:\n- ")), 1L)
      expect_identical(sum(text == task), 1L)
    }
  }
  # A replay reads recorded prompts, which carry no source.
  expect_false(harnessr:::ctx_replay_is_artifact(list(role = "user", content = task), first = TRUE))
})
