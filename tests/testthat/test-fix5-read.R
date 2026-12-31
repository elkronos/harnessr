# What a reader says when its last request fails, what a scorer and a number
# field read, and what a stage records of its settings.

fix5_text <- function(n = 4L) {
  paste(sprintf(paste("# Part %d\n\nSection %d covers site %s, where staff planted %d trees in",
                      "spring and watered them weekly. The auditor visited the site and wrote a",
                      "short note about soil quality and drainage there."),
                seq_len(n), seq_len(n), LETTERS[seq_len(n)], 100L + seq_len(n)), collapse = "\n\n")
}

fix5_chunks <- function(n = 4L) {
  quiet(gr_segment(fix5_text(n), list(method = "paragraph", max_tokens = 60L)))
}

# A client whose requests before the answer are answered. `last` is what the
# k-th answering request gives, `skim` what an extraction request gives.
fix5_client <- function(last, plan = c("read", "skim", "read", "skim"),
                        skim = function() "where staff planted") {
  k <- 0L
  hr_mock_client(function(m, p) {
    fields <- names(p$schema$properties)
    said <- paste(vapply(m, function(x) paste(unlist(x$content), collapse = ""), ""),
                  collapse = "\n")
    if ("can_answer" %in% fields) return('{"can_answer":false,"answer":"","next_query":""}')
    if ("score" %in% fields) return('{"score":8,"reason":"r"}')
    if ("sections" %in% fields) {
      return(sprintf('{"sections":[%s]}',
                     paste(sprintf('{"id":%d,"treatment":"%s","reason":"r"}', seq_along(plan), plan),
                           collapse = ",")))
    }
    if (grepl("<excerpt>", said, fixed = TRUE)) return(skim())
    k <<- k + 1L
    last(k)
  })
}

fix5_fail <- function(...) stop("HTTP 500: server error")
fix5_none <- function(...) "NOT_IN_DOCUMENT"

fix5_right <- function(a) gr_scorer_answer()$fn(NULL, a, "NOT_IN_DOCUMENT")

fix5_specs <- list(rerank = list(reader = "rerank"), iterative = list(reader = "iterative"),
                   skim = list(reader = "skim"), preview = list(reader = "preview"),
                   ensemble = list(reader = "ensemble", members = c("retrieve", "rerank")))

test_that("a failed answer request is a failed read, not a document without the answer", {
  ch <- fix5_chunks()
  for (r in names(fix5_specs)) {
    for (bad in list(fix5_fail, function(k) "")) {
      a <- quiet(gr_read(ch, "Who chairs the board?", fix5_client(bad), fix5_specs[[r]]))
      expect_identical(a$outcome, "failed", info = r)
      expect_true(a$partial, info = r)
      expect_true(nzchar(a$notes$error), info = r)
      expect_false(is_not_found(a), info = r)
      got <- fix5_right(a)
      expect_false(got$correct, info = r)
      expect_identical(got$failure_kind, "error", info = r)
    }
    a <- quiet(gr_read(ch, "Who chairs the board?", fix5_client(fix5_none), fix5_specs[[r]]))
    expect_identical(a$outcome, "not_found", info = r)
    expect_false("error" %in% names(a$notes), info = r)
    expect_true(fix5_right(a)$correct, info = r)
  }
})

test_that("preview with every skim failed has read nothing", {
  ch <- fix5_chunks()
  skims <- rep("skim", 4)
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_none, skims, fix5_fail), "preview"))
  expect_identical(a$outcome, "failed")
  expect_match(a$notes$error, "HTTP 500", fixed = TRUE)
  # Skims that answered and found nothing, or a plan that skipped everything.
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_none, skims, function() "NONE"), "preview"))
  expect_identical(a$outcome, "not_found")
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_none, rep("skip", 4)), "preview"))
  expect_identical(a$outcome, "not_found")
  # One skim of four that came back is a reply.
  k <- 0L
  some <- function() { k <<- k + 1L; if (k == 1L) "NONE" else fix5_fail() }
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_none, skims, some), "preview"))
  expect_identical(a$outcome, "not_found")
  # A re-read that answered read the sections the skims did not.
  spec <- list(reader = "preview", reread_on = "not_found")
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_none, skims, fix5_fail), spec))
  expect_identical(a$outcome, "not_found")
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_fail, skims, fix5_fail), spec))
  expect_identical(a$outcome, "failed")
})

test_that("a failed re-read is partial and carries its error", {
  ch <- fix5_chunks()
  spec <- list(reader = "preview", reread_on = "not_found")
  second <- function(then) function(k) if (k == 1L) "NOT_IN_DOCUMENT" else then()
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(second(fix5_fail)), spec))
  expect_identical(a$outcome, "failed")
  expect_true(a$partial)
  expect_match(paste(gr_answer_notes(a)$reasons, collapse = " "), "HTTP 500", fixed = TRUE)
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(second(fix5_none)), spec))
  expect_identical(a$outcome, "not_found")
  expect_false(a$partial)
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(second(function() "Ann chairs.")), spec))
  expect_identical(a$answer, "Ann chairs.")
})

test_that("an ensemble fails only when every member's read failed", {
  ch <- fix5_chunks()
  # `retrieve` answers first and `rerank` fails after it.
  one <- fix5_client(function(k) if (k == 1L) "NOT_IN_DOCUMENT" else fix5_fail())
  a <- quiet(gr_read(ch, "Who chairs?", one, fix5_specs$ensemble))
  expect_identical(a$outcome, "not_found")
  # `skim` has no reply at all and names no error; `rerank` got its scores.
  a <- quiet(gr_read(ch, "Who chairs?", fix5_client(fix5_fail, skim = fix5_fail),
                     list(reader = "ensemble", members = c("skim", "rerank"))))
  expect_identical(a$outcome, "failed")
  expect_match(a$notes$error, "HTTP 500", fixed = TRUE)
})

test_that("a marker carried past a failed answer request is not a not-found", {
  ch <- fix5_chunks()
  # Every request before the last gives the marker, as a summary or a finding.
  marked <- function(last) {
    hr_mock_client(function(m, p) {
      said <- paste(vapply(m, function(x) paste(unlist(x$content), collapse = ""), ""),
                    collapse = "\n")
      if (grepl("(empty)", said, fixed = TRUE)) return("ADD: NOT_IN_DOCUMENT")
      if (grepl("<ledger>", said, fixed = TRUE)) return("NONE")
      if (grepl("You compress text", said, fixed = TRUE)) return("NOT_IN_DOCUMENT")
      last()
    })
  }
  for (spec in list(list(reader = "hierarchical"),
                    list(reader = "refine", refine_state = "ledger"))) {
    a <- quiet(gr_read(ch, "Who chairs?", marked(fix5_fail), spec))
    expect_identical(a$outcome, "failed", info = spec$reader)
    expect_identical(fix5_right(a)$failure_kind, "error", info = spec$reader)
    a <- quiet(gr_read(ch, "Who chairs?", marked(fix5_none), spec))
    expect_identical(a$outcome, "not_found", info = spec$reader)
    expect_false("error" %in% names(a$notes), info = spec$reader)
  }
})

test_that("iterative with verify = TRUE says when its last step failed", {
  ch <- fix5_chunks()
  run <- function(second) {
    k <- 0L
    cl <- hr_mock_client(function(m, p) {
      k <<- k + 1L
      if (k == 1L) '{"can_answer":false,"answer":"","next_query":"board chair","quotes":[]}' else second()
    })
    quiet(gr_read(ch, "Who chairs?", cl, list(reader = "iterative", verify = TRUE, top_k = 1L)))
  }
  a <- run(fix5_fail)
  expect_identical(a$outcome, "failed")
  expect_match(a$notes$error, "HTTP 500", fixed = TRUE)
  expect_identical(run(function() '{"can_answer":false,"answer":"","next_query":"","quotes":[]}')$outcome,
                   "not_found")
})

test_that("a run a limit stopped is refused, and the limit is named", {
  ch <- fix5_chunks()
  for (r in c("stuff", "retrieve", "map_reduce", "refine", "skim", "hierarchical", "iterative",
              "rerank", "preview", "ensemble")) {
    for (lim in list(list(hr_governor(max_tokens_total = 20), "stopped by the token limit"),
                     list(hr_governor(allowed_models = "other"),
                          "stopped by the list of allowed models"))) {
      a <- quiet(gr_read(ch, "Who chairs?", hr_mock_client("x"), list(reader = r),
                         trace = hr_trace(governor = lim[[1]])))
      expect_identical(a$outcome, "refused", info = r)
      expect_true(lim[[2]] %in% gr_answer_notes(a)$reasons, info = paste(r, lim[[2]]))
      expect_false("no chunk contained relevant evidence" %in% gr_answer_notes(a)$reasons)
    }
  }
  why <- function(v) {
    gr_answer_notes(new_answer("NOT_IN_DOCUMENT", "r", "q", 1L, hr_trace(), partial = TRUE,
                               notes = list(limit_refused = v)))$reasons
  }
  expect_identical(why(TRUE), "a limit stopped the run")
  expect_identical(why("some error text"), "a limit stopped the run")
  expect_identical(why("stopped"), "stopped on request")
  expect_identical(why("wall_clock"), "stopped by the time limit")
  expect_false(any(grepl("limit", why(NULL))))
})

test_that("not found after a retrieval step speaks of the part that was read", {
  read <- function(..., reader = "stuff") {
    ctx <- list(client = hr_mock_client("NOT_IN_DOCUMENT"), trace = hr_trace())
    steps <- list(gr_step("segment", method = "paragraph", max_tokens = 60L), ...,
                  gr_step("read", reader = reader))
    quiet(Reduce(function(x, s) s(x, ctx), steps,
                 list(document = fix5_text(6L), question = "Who audits site C?")))
  }
  part <- "Not found in the part of the document that was read."
  for (r in c("stuff", "map_reduce", "skim")) {
    a <- read(gr_step_retrieve(top_k = 2L), reader = r)
    expect_identical(gr_answer_notes(a)$not_found_wording, part, info = r)
    expect_false(a$partial, info = r)
    expect_match(a$signature, "^all[|]", info = r)
  }
  # A second retrieval that keeps all it was given still follows the first.
  a <- read(gr_step_retrieve(top_k = 2L), gr_step_retrieve(top_k = 2L))
  expect_identical(gr_answer_notes(a)$not_found_wording, part)
  for (a in list(read(), read(gr_step_retrieve(top_k = 50L)))) {
    expect_identical(gr_answer_notes(a)$not_found_wording, "Not found in the document.")
    expect_false("retrieved_from" %in% names(a$notes))
  }
})

test_that("a sign before a currency mark counts in a scored answer", {
  right <- function(label, reply) gr_scorer_answer()$fn(NULL, reply, label)$correct
  for (r in c("a loss of -$12", "change: \u2212\u20ac12", "change \u2013\u00a312", "net was -US$12",
              "net was -USD 12", "net was -$ 12", "net was $-12", "minus $12",
              "a change of minus $12", "Net income: minus USD 12")) {
    expect_false(right("12", r), info = r)
    expect_true(right("-12", r), info = r)
  }
  expect_false(right("$12", "a loss of -$12"))
  expect_true(right("-$12", "a loss of -$12"))
  expect_true(right("-$12", "net was $-12"))
  expect_true(right("$-12", "net was -$12"))
  expect_true(right("-3.4 million", "Net income was -$3.4 million"))
  for (r in c("between $10-$12", "\u20ac10\u2013\u20ac12", "10\u20ac-\u20ac12", "$10 - $12",
              "$10m-$12m", "10%-$12", "- $12", "($12)", "pre-$12 fee", "sub-$12 stocks", "US$12",
              "revenue\u2014$12", "It fell - $12", "It fell \u2013 $12", "$20 minus $12",
              "HIV-negative 12 patients", "It is $12.", "revenue--$12 million", "$10--$12",
              "$100 +/-$12")) {
    expect_true(right("12", r), info = r)
    expect_false(right("-12", r), info = r)
  }
  expect_true(right("10", "between $10-$12"))
  expect_true(right("5 million", "$3.4-$5 million"))
  expect_true(right("covid-19", "about COVID-19 cases"))
  expect_false(right("19", "COVID-19"))
  # The outcome is the reply as it was folded, not the form it is matched in.
  expect_identical(gr_scorer_answer()$fn(NULL, "a loss of -$12", "-12")$outcome, "a loss of -$12")
})

test_that("a fraction is part of its number, and a power of ten has one form", {
  right <- function(label, reply) gr_scorer_answer()$fn(NULL, reply, label)$correct
  for (r in c("5\u00bd", "5 \u00bd hours", "5\u2153")) expect_false(right("5", r), info = r)
  expect_true(right("5\u00bd", "5\u00bd hours"))
  expect_true(right("5 x 10^3", "about 5 \u00d7 10^3 cells"))
  expect_true(right("5 \u00d7 10^3", "about 5 x 10^3 cells"))
  for (r in c("5 m\u00b2", "5m\u00b2", "5\u00b0C", "5\u00b2", "5\u00b9", "5 \u00d7 10 cm")) {
    expect_true(right("5", r), info = r)
  }
  expect_true(right("10", "10\u00b3 in all"))
  expect_true(right("2", "m\u00b2 2"))
})

test_that("a bound written after a unit is a miss, and a plain value is not", {
  num <- function(x) harnessr:::numeric_token(x, exponent = TRUE)
  for (x in c("30 USD or more", "30% or more", "30 % or more", "30 percent or more",
              "30 mg or more", "30 patients or more", "30 mg/day or more", "30%+", "30\u20ac+",
              "30 years and over", "30 mg or above", "30 days or less", "30 or higher",
              "30 or older", "30% or higher", "30 years or older", "aged 30 and older",
              "30% and over", "$30 or more", "$30+", "30+", "30 or more", "30 or fewer")) {
    expect_null(num(x), info = x)
  }
  for (x in c("30 mg + placebo", "30% + placebo", "30 mg or placebo", "30 patients and more visits",
              "30 men and fewer women", "30 sites and over a year", "30%, or more than planned",
              "30 or so", "30% and fewer events", "30 labor more", "30 USD", "30%", "30 mg", "30 and older data", "30 or moreover")) {
    expect_identical(num(x), 30, info = x)
  }
  # The two other readers of a number: a sample-size column and the sign check.
  expect_identical(harnessr:::n_column(c("30 patients or more", "30 patients")), c(NA, 30))
  turned <- function(v, q) harnessr:::sign_mismatch(v, q, list(type = "number"))
  expect_false(turned(-30, "-30% or more"))
  expect_true(turned(30, "-30% or more"))
  expect_false(turned(30, "30 mg or more"))
})

test_that("gr_extract() names a field whose bound it could not take as a value", {
  run <- function(v) {
    f <- withr::local_tempfile(fileext = ".txt", lines = paste("The dose was", v, "in all arms."))
    js <- as.character(jsonlite::toJSON(list(x = v, x__quote = v), auto_unbox = TRUE))
    quiet(gr_extract(f, gr_fields(x = gr_field("Dose", type = "number")), recipe = "fast",
                     client = hr_mock_client(function(m, p) js)))$table
  }
  got <- run("30 mg or more")
  expect_identical(got$x, NA_real_)
  expect_identical(got$unknown_fields, "x")
  expect_identical(run("30 mg")$x, 30)
})

test_that("a stage records how its documents were ingested", {
  f <- withr::local_tempfile(fileext = ".txt", lines = fix5_text(2L))
  ex <- function(...) attr(quiet(gr_extract(f, gr_fields(x = "a word"), recipe = "fast",
                                            client = hr_mock_client('{"x":null,"x__quote":null}'),
                                            ...)), "settings")
  sc <- function(...) attr(quiet(gr_screen(
    f, question = "q", include = "trees",
    client = hr_mock_client('{"decision":"include","criterion":"trees","reason":"r","quote":""}'),
    ...)), "settings")
  for (stage in list(ex, sc)) {
    base <- stage()
    expect_identical(base[["ingest ocr"]], "auto")
    raw <- stage(clean = FALSE, cleaner_opts = list(references_after = 0.5))
    expect_identical(raw[["ingest clean"]], "FALSE")
    expect_identical(raw[["ingest cleaner_opts.references_after"]], "0.5")
    seg <- function(s) s[startsWith(names(s), "segment ")]
    expect_identical(seg(raw), seg(base))
    # A setting the spec leaves out at its default is recorded when it is set.
    expect_false("segment runt_merge" %in% names(base))
    set <- eval(formals(gr_segment_spec)$packing)
    expect_true("segment packing" %in% names(stage(packing = set[length(set)])))
  }
})

test_that("documents match on a numeric id however it is stored", {
  id <- c(100000, 200000, 123456)
  tables <- lapply(list(id, as.integer(id), c("100000", "200000", "123456")),
                   function(v) data.frame(id = v, n = 1:3))
  for (y in tables) {
    got <- quiet(gr_extract_agreement(tables[[1]], y, by = "id", B = 0))
    expect_identical(sum(lengths(got$unmatched)), 0L)
  }
  text <- harnessr:::row_id_text
  expect_identical(text(c(0.5, NA, -3, 1e5)), c("0.5", NA, "-3", "100000"))
  expect_identical(text(factor(c("b", "a"))), c("b", "a"))
  expect_identical(text(as.Date("2024-01-02")), "2024-01-02")
  expect_identical(text(c("1e5", "x")), c("1e5", "x"))
})

test_that("the document tools list files in byte order and take any whole number", {
  root <- withr::local_tempdir()
  for (f in c("alpha.md", "Zeta.md", "beta.md")) {
    writeLines(c("tree planting guide", "second line"), file.path(root, f))
  }
  expect_identical(harnessr:::doc_tool_files(root), c("Zeta.md", "alpha.md", "beta.md"))
  ctx <- list(root = root, path = function(p) file.path(root, p))
  find <- function(k) harnessr:::doc_tool_search(list(query = "tree planting", k = k), ctx)$text
  expect_identical(find(1e11), find(3))
  expect_identical(find(-1e11), find(1))
  read <- function(...) harnessr:::doc_tool_read(list(path = "alpha.md", ...), ctx)
  expect_identical(read(from = 1e11)$text, "alpha.md has 2 lines.")
  expect_identical(read(lines = 1e11), read())
  expect_match(read(from = 2)$text, "    2  second line", fixed = TRUE)
  # The agentic reader's own search.
  d <- fix5_chunks()$chunks
  tools <- harnessr:::agentic_tools(d, gr_read_spec("agentic"), new.env())
  search <- Filter(function(t) identical(t$tool$name, "search_document"), tools)[[1]]$fn
  expect_identical(search(list(query = "trees", k = 1e11)), search(list(query = "trees", k = 10)))
})

test_that("an ensemble judges citations by the chunks its members sent", {
  local_registries()
  # Both send every chunk; only chunk 1 gives them anything.
  for (nm in c("left", "right")) local({
    who <- nm
    gr_register_reader(who, function(chunks, question, client, spec, trace) {
      new_answer(paste(who, "says revenue rose [chunk 1, 2]."), who, question, 1L, trace,
                 chunks_sent = 1:3)
    }, signature = paste0(who, "|1|none"), cost_calls = "0", description = who)
  })
  gr_register_reader("silent", function(chunks, question, client, spec, trace) {
    new_answer("NOT_IN_DOCUMENT", "silent", question, integer(0), trace)
  }, signature = "silent|1|none", cost_calls = "0", description = "finds nothing")
  # A reader that does not say what it sent: what it used stands for that.
  gr_register_reader("terse", function(chunks, question, client, spec, trace) {
    new_answer("Terse says revenue rose [chunk 4].", "terse", question, 4L, trace)
  }, signature = "terse|1|none", cost_calls = "0", description = "names no chunks sent")
  ch <- new_chunks(paste("Paragraph", 1:5, "says something of its own."), "precomputed",
                   gr_segment_spec(max_tokens = 32L))
  read <- function(members, reply = "unused") {
    quiet(gr_read(ch, "Did revenue rise?", hr_mock_client(function(m, p) reply),
                  gr_read_spec("ensemble", members = members, cite = TRUE)))
  }
  a <- read(c("left", "right"), "Revenue rose [chunk 1]; chunk 2 is silent [chunk 2].")
  expect_null(a$notes$cited_unknown)
  expect_false(a$partial)
  # The one member that answered cites a chunk it was sent.
  one <- read(c("left", "silent"))
  expect_identical(one$notes$answered_by, "left")
  expect_null(one$notes$cited_unknown)
  # A chunk no member was sent is still caught, and one `terse` used is not.
  b <- read(c("left", "terse"), "Revenue rose [chunk 3, 4, 5].")
  expect_identical(b$notes$cited_unknown, 5L)
  expect_true(b$partial)
})

test_that("a chunk that only preview's re-read sent is a chunk it sent", {
  local_registries()
  for (nm in c("silent", "left")) local({
    who <- nm
    gr_register_reader(who, function(chunks, question, client, spec, trace) {
      if (who == "silent") return(new_answer("NOT_IN_DOCUMENT", who, question, integer(0), trace))
      new_answer("45.2 million [chunk 2].", who, question, 2L, trace, chunks_sent = 2:3)
    }, signature = paste0(who, "|1|none"), cost_calls = "0", description = who)
  })
  # Uses a chunk that its own list of what it sent leaves out.
  gr_register_reader("forgets", function(chunks, question, client, spec, trace) {
    new_answer("45.2 million.", "forgets", question, 1L, trace, chunks_sent = 3L)
  }, signature = "forgets|1|none", cost_calls = "0", description = "leaves out a chunk")
  ch <- new_chunks(paste("Paragraph", 1:3, "says something of its own."), "precomputed",
                   gr_segment_spec(max_tokens = 32L), section = c("One", "Two", "Three"))
  # The plan skips section 1 and the two skims find nothing, so the re-read is
  # the first request to show chunk 1.
  read <- function(reader, answer = "45.2 million [chunk 1].", ...) {
    client <- hr_mock_client(function(messages, params) {
      said <- paste(vapply(messages, function(m) as.character(m$content), ""), collapse = "\n")
      if (grepl("You plan how to read a document", said, fixed = TRUE)) {
        return(preview_plan_json(c("skip", "skim", "skim")))
      }
      if (grepl("extract evidence, not answers", said, fixed = TRUE)) return("NONE")
      answer
    })
    quiet(gr_read(ch, "What was revenue?", client,
                  gr_read_spec(reader, reread_on = "not_found", cite = TRUE, ...)))
  }
  a <- read("preview")
  expect_identical(a$notes$plan$treatment, c("skip", "skim", "skim"))
  expect_true(1L %in% a$chunks_used)
  expect_null(a$notes$cited_unknown)
  for (members in list(c("preview", "silent"), c("preview", "left"), c("forgets", "left"))) {
    b <- read("ensemble", members = members)
    expect_true(1L %in% b$chunks_used)
    expect_null(b$notes$cited_unknown, label = paste(members, collapse = " and "))
  }
  # One that no request showed is still caught.
  expect_identical(read("preview", "45.2 million [chunk 9].")$notes$cited_unknown, 9L)
})

test_that("hierarchical does not list a chunk whose summary failed as used", {
  ch <- new_chunks(sprintf("Paragraph %d says something of its own.", 1:3), "precomputed",
                   gr_segment_spec(max_tokens = 32L))
  read <- function(fail, answer = "It rose.") {
    quiet(gr_read(ch, "Did revenue rise?", hr_mock_client(function(m, p) {
      said <- paste(vapply(m, function(x) as.character(x$content), ""), collapse = "\n")
      if (grepl("<text>", said, fixed = TRUE)) {
        if (grepl(fail, said, fixed = TRUE)) stop("outage")
        return("A summary.")
      }
      answer
    }), "hierarchical"))
  }
  a <- read("Paragraph 2")
  expect_identical(a$notes$failed_summaries, 1L)
  expect_identical(a$chunks_used, c(1L, 3L))
  # The chunk was sent all the same, so naming it is not an invention.
  expect_null(read("Paragraph 2", "It rose [chunk 2].")$notes$cited_unknown)
  expect_identical(read("no such text")$chunks_used, 1:3)
})

test_that("rerank takes a score outside 0 to 10 for no score", {
  ch <- new_chunks(paste("Revenue was high in region", 1:4), "precomputed", gr_segment_spec())
  read <- function(first, rest) {
    n <- new.env(parent = emptyenv()); n$asked <- 0L
    client <- hr_mock_client(function(messages, params) {
      if (!grepl("Rate how useful", messages[[1]]$content, fixed = TRUE)) return("High.")
      n$asked <- n$asked + 1L
      sprintf('{"score": %s, "reason": "r"}', if (n$asked == 1L) first else rest)
    })
    quiet(gr_read(ch, "What was revenue?", client, gr_read_spec("rerank", top_k = 4)))
  }
  a <- read(90, 8)
  expect_identical(a$notes$unscorable, 1L)
  expect_true(a$partial)
  expect_equal(a$evidence$score, rep(8, 3))
  # The two ends of the scale are scores.
  expect_identical(read(10, 0)$notes$unscorable, 0L)
  # No score on the scale at all: the word-matching order, and a warning.
  b <- read(-3, -3)
  expect_identical(b$notes$unscorable, 4L)
  expect_true(b$notes$degraded_to_bm25)
})

test_that("a read of no chunks reports no failed request", {
  ch <- new_chunks(character(0), "precomputed", gr_segment_spec())
  for (reader in c("rerank", "preview", "hierarchical")) {
    client <- mock_echo()
    said <- character(0)
    a <- withCallingHandlers(suppressMessages(gr_read(ch, "What was revenue?", client, reader)),
                             warning = function(w) {
                               said <<- c(said, conditionMessage(w))
                               invokeRestart("muffleWarning")
                             })
    expect_length(client$calls(), 0L)
    expect_identical(said, character(0), label = reader)
    expect_true(a$partial)
    expect_identical(a$notes$reason, "there are no chunks to read", label = reader)
  }
})

test_that("the signature of a default ensemble names the members it runs", {
  expect_identical(gr_reader_signature(gr_read_spec("ensemble")),
                   gr_reader_signature(gr_read_spec("ensemble", members = c("retrieve", "map_reduce"))))
  expect_match(gr_reader_signature(gr_read_spec("ensemble")), "{map_reduce+retrieve}", fixed = TRUE)
})

test_that("the help of max_merge_levels counts the level past the cap", {
  p <- as.data.frame(gr_settings("read"))
  expect_match(p$help[p$name == "max_merge_levels"], "one more", fixed = TRUE)
})

test_that("a chunk id past the integer range is named in the refusal, with no warning", {
  tools <- harnessr:::agentic_tools(fix5_chunks()$chunks, gr_read_spec("agentic"), new.env())
  read <- Filter(function(t) identical(t$tool$name, "read_chunk"), tools)[[1]]$fn
  expect_no_warning(expect_error(read(list(chunk_id = 3e9)), "there is no chunk 3000000000; ids run from 1 to",
                                 fixed = TRUE))
  expect_error(read(list(chunk_id = 999)), "there is no chunk 999;", fixed = TRUE)
  expect_error(read(list(chunk_id = "none")), "there is no chunk NA;", fixed = TRUE)
  expect_match(read(list(chunk_id = 2)), "^\\[chunk 2\\]")
  # A fraction is still read as the whole number before it.
  expect_identical(read(list(chunk_id = 2.7)), read(list(chunk_id = 2)))
})
