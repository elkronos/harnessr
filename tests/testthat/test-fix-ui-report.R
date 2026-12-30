# test-fix-ui-report.R: hr_trace_html() (R/core-ui-report.R), three fixes.
#
# 1. Under text = "none" a withheld value that equals a structural token of
#    the trace (a step's kind, label or model) no longer changes the counts,
#    the cost or the event sections of the page.
# 2. The arm, item and run of a trace are read from meta by their exact
#    names, so `recipes`, `items` and `runs` are not taken for them.
# 3. A withheld value is replaced whatever its length; a value with no
#    letter or digit in it is not a value to withhold.

fur_page <- function(x, ...) {
  out <- withr::local_tempfile(fileext = ".html", .local_envir = parent.frame())
  suppressWarnings(hr_trace_html(x, out, ...))
  paste(readLines(out, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

fur_run <- function(owner) {
  tr <- hr_trace(owner = owner)
  invisible(hr_call(hr_mock_client(), "hi", trace = tr))
  hr_signal("demo.sure", TRUE, tr)
  hr_trace_event(tr, "tool", name = "grep", call_id = "c1", status = "ok")
  tr
}

test_that("an owner named as the kind of a local step leaves the counts and events as they are", {
  local_registries()
  suppressMessages({
    page <- fur_page(fur_run("local"))
    other <- fur_page(fur_run("someone"))
  })
  expect_match(page, "1 request(s)", fixed = TRUE)
  expect_false(grepl("3 request(s)", page, fixed = TRUE))
  expect_match(page, "Tool calls", fixed = TRUE)
  expect_false(grepl("No events: every step was a request", page, fixed = TRUE))
  expect_match(other, "1 request(s)", fixed = TRUE)
  expect_match(other, "Tool calls", fixed = TRUE)
})

test_that("an owner named as a label keeps the typed event sections", {
  local_registries()
  suppressMessages(page <- fur_page(fur_run("event.tool")))
  expect_match(page, "Tool calls", fixed = TRUE)
})

test_that("an owner named as the model leaves the cost and the models as recorded", {
  local_registries()
  suppressMessages({
    tr <- hr_trace(owner = "mock-model")
    invisible(hr_call(hr_mock_client(), "hi", trace = tr))
    cost <- hr_trace_cost(tr)
    page <- fur_page(tr)
  })
  expect_true(all(cost$priced))
  expect_false(grepl("no price set for [withheld]", page, fixed = TRUE))
  expect_false(grepl("cost unknown", page, fixed = TRUE))
  expect_match(page, "<dt>Models requested</dt><dd>mock-model</dd>", fixed = TRUE)
  expect_false(grepl("<td>[withheld]</td>", page, fixed = TRUE))
})

test_that("free text is still withheld when the value equals a structural token", {
  local_registries()
  suppressMessages({
    tr <- hr_trace(owner = "local")
    cl <- hr_mock_client(function(m, p) stop("the local copy of OWNERFILE is missing"))
    try(hr_call(cl, "hi", trace = tr), silent = TRUE)
    hr_trace_event(tr, "tool", name = "local", call_id = "c1", status = "ok")
    page <- fur_page(tr)
  })
  expect_match(page, "the [withheld] copy of OWNERFILE is missing", fixed = TRUE)
  expect_false(grepl("the local copy", page, fixed = TRUE))
  # The tool's name is free text of the event, so it is withheld; the
  # section is still there.
  expect_match(page, "Tool calls", fixed = TRUE)
  expect_match(page, "<td>[withheld]</td>", fixed = TRUE)
})

test_that("the arm, item and run come from meta by exact name only", {
  local_registries()
  suppressMessages({
    a <- hr_trace(meta = list(recipes = "deep", items = "all-items", runs = 7L))
    b <- hr_trace(meta = list(recipe = "quick", item = "q1", run = 2L))
    page <- fur_page(list(a, b))
  })
  expect_false(grepl("Arm deep", page, fixed = TRUE))
  expect_false(grepl("arm deep", page, fixed = TRUE))
  expect_false(grepl("item all-items", page, fixed = TRUE))
  expect_false(grepl("run 7", page, fixed = TRUE))
  expect_match(page, "No arm recorded", fixed = TRUE)
  expect_match(page, "<h2>Trace 1</h2>", fixed = TRUE)
  expect_match(page, "Arm quick", fixed = TRUE)
  expect_match(page, "Trace 2: arm quick, item q1, run 2", fixed = TRUE)
})

test_that("a short actor name is withheld as a whole word", {
  local_registries()
  suppressMessages({
    tr <- hr_trace(owner = "Ann", run_by = "ci")
    cl <- hr_mock_client(function(m, p) stop("Ann could not fetch the Annual file for ci, circa 5"))
    try(hr_call(cl, "hi", trace = tr), silent = TRUE)
    page <- fur_page(tr)
  })
  expect_false(grepl("Ann could", page, fixed = TRUE))
  expect_match(page, "[withheld] could not fetch the Annual file for [withheld], circa 5",
               fixed = TRUE)
})

test_that("a value with no letter or digit is not withheld, and nothing matches everywhere", {
  rp <- list(text = "none", withheld = "Li")
  expect_identical(report_withhold("Li wrote to Lima, not Li.", rp),
                   "[withheld] wrote to Lima, not [withheld].")
  local_registries()
  suppressMessages({
    tr <- hr_trace(owner = "/", run_by = "..")
    cl <- hr_mock_client(function(m, p) stop("no file at a/b/c .. so"))
    try(hr_call(cl, "hi", trace = tr), silent = TRUE)
    page <- fur_page(tr)
  })
  expect_match(page, "no file at a/b/c .. so", fixed = TRUE)
  # An empty or blank value is no value to withhold: it must not match
  # between every two characters of the page.
  suppressMessages({
    tr <- hr_trace(owner = "", run_by = " ")
    cl <- hr_mock_client(function(m, p) stop("no file at a b"))
    try(hr_call(cl, "hi", trace = tr), silent = TRUE)
    page <- fur_page(tr)
  })
  expect_match(page, "no file at a b", fixed = TRUE)
  expect_false(grepl("[withheld]", page, fixed = TRUE))
  # A one-letter value that is not ASCII is replaced as a whole word only.
  suppressMessages({
    tr <- hr_trace(owner = "\u00e9")
    cl <- hr_mock_client(function(m, p) stop("one for \u00e9 - in \u00e9t\u00e9"))
    try(hr_call(cl, "hi", trace = tr), silent = TRUE)
    page <- fur_page(tr)
  })
  expect_match(page, "one for [withheld] - in \u00e9t\u00e9", fixed = TRUE)
})

test_that("a label that only quotes a withheld value has the value replaced", {
  local_registries()
  suppressMessages({
    tr <- hr_trace(owner = "Annabel")
    invisible(hr_call(hr_mock_client(), "hi", trace = tr, label = "draft for Annabel"))
    cl <- hr_mock_client(function(m, p) stop("boom"))
    try(hr_call(cl, "hi", trace = tr, label = "retry for Annabel"), silent = TRUE)
    page <- fur_page(tr)
  })
  expect_match(page, "draft for [withheld]", fixed = TRUE)
  expect_match(page, "retry for [withheld]", fixed = TRUE)
  expect_false(grepl("for Annabel", page, fixed = TRUE))
  expect_false(grepl("Annabel", page, fixed = TRUE))
  # A label that is the whole of a withheld value is kept: the views branch
  # on it.
  rp <- list(text = "none", withheld = c("event.tool", "Annabel"))
  out <- report_withhold_trace(
    list(steps = list(list(kind = "local", label = "event.tool"),
                      list(kind = "local", label = "note by Annabel"),
                      list(kind = "local", label = c("Annabel", "x"))),
         errors = list(list(label = "Annabel", error = "Annabel"),
                       list(label = "by Annabel"))), rp)
  expect_identical(out$steps[[1]]$label, "event.tool")
  expect_identical(out$steps[[2]]$label, "note by [withheld]")
  expect_identical(out$steps[[3]]$label, c("[withheld]", "x"))
  expect_identical(out$errors[[1]]$label, "Annabel")
  expect_identical(out$errors[[1]]$error, "[withheld]")
  expect_identical(out$errors[[2]]$label, "by [withheld]")
})

test_that("an actor named as an event type or a tool status leaves the event as recorded", {
  local_registries()
  suppressMessages({
    page <- fur_page(fur_run("tool"))
    other <- fur_page(fur_run("someone"))
    ok <- fur_page(fur_run("ok"), timeline = TRUE)
    ok_other <- fur_page(fur_run("someone"), timeline = TRUE)
  })
  expect_match(other, "grep c1: ok", fixed = TRUE)
  expect_match(page, "grep c1: ok", fixed = TRUE)
  # Same marks in the failure colour whoever owns the run.
  n_bad <- function(p) lengths(regmatches(p, gregexpr("#9b1c1c", p, fixed = TRUE)))
  expect_identical(n_bad(ok), n_bad(ok_other))
  # Every other field of the detail is still withheld, and an `event` or a
  # `status` outside a typed event is free text.
  rp <- list(text = "none", withheld = c("tool", "ok", "grep"))
  out <- report_withhold_trace(
    list(steps = list(
      list(kind = "local", label = "event.tool",
           detail = list(event = "tool", name = "grep", status = "ok", observation = "ok then")),
      list(kind = "local", label = "event.guard",
           detail = list(event = "tool", guard = "grep", outcome = "ok")),
      list(kind = "local", label = "note", detail = list(event = "tool", status = "ok")),
      list(kind = "local", label = "event.tool", detail = "tool"))), rp)
  d <- out$steps[[1]]$detail
  expect_identical(d$event, "tool")
  expect_identical(d$status, "ok")
  expect_identical(d$name, "[withheld]")
  expect_identical(d$observation, "[withheld] then")
  expect_identical(out$steps[[2]]$detail,
                   list(event = "[withheld]", guard = "[withheld]", outcome = "[withheld]"))
  expect_identical(out$steps[[3]]$detail, list(event = "[withheld]", status = "[withheld]"))
  expect_identical(out$steps[[4]]$detail, "[withheld]")
})

test_that("private and malformed recipe values cannot enter the choice summary", {
  tr <- hr_trace(owner = "fast")
  note <- function(...) harnessr:::trace_note(tr, "auto_recipe", list(...))
  note(chose = "fast", tokens = 777, limit = 888)
  note(chose = "<private-recipe>")
  note(chose = list("fast", "thorough"))
  harnessr:::trace_note(tr, "auto_recipe", "legacy")
  page <- fur_page(tr)
  expect_false(grepl("Automatic reading choices|private-recipe|777 tokens", page))
  note(chose = "thorough", tokens = "secret-count", limit = "123")
  page <- fur_page(tr)
  expect_match(page, "unknown length, unknown limit", fixed = TRUE)
  expect_false(grepl("secret-count|limit 123|777 tokens|<td>fast</td>", page))
})

test_that("a named list of paths is several traces whatever its names start with", {
  dir <- withr::local_tempdir()
  files <- file.path(dir, c("a.json", "b.json"))
  for (f in files) {
    tr <- hr_trace()
    hr_call(hr_mock_client(function(m, p) "Fine."), "Hello?", trace = tr)
    quiet(hr_trace_save(tr, f))
  }
  for (nm in c("steps_a", "run_id_a")) {
    x <- stats::setNames(as.list(files), c(nm, "b"))
    out <- file.path(dir, paste0(nm, ".html"))
    quiet(hr_trace_html(x, out))
    page <- paste(readLines(out, encoding = "UTF-8", warn = FALSE), collapse = "\n")
    expect_match(page, "Trace 2: ", fixed = TRUE)
  }
})

test_that("a trace file that is not there is refused as the help says, and by its number", {
  gone <- file.path(withr::local_tempdir(), "gone.json")
  err <- tryCatch(hr_trace_html(gone), error = identity)
  expect_s3_class(err, "hr_report_unsupported")
  expect_s3_class(err, "gr_replay_unreadable")
  expect_s3_class(err, "gr_file_not_found")
  expect_match(conditionMessage(err), "gone.json", fixed = TRUE)
  err <- tryCatch(hr_trace_html(list(hr_trace(), gone)), error = identity)
  expect_s3_class(err, "hr_report_unsupported")
  expect_match(conditionMessage(err), "entry 2 of `x`", fixed = TRUE)
})
