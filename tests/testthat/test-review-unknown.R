# What is not known must not read as what the document does not say.

outage <- function() hr_backend_client(function(m, p) stop("HTTP 500"), model = "mock-model")
hush <- function(e) suppressWarnings(suppressMessages(e))

test_that("a read whose every request failed is failed, whatever is on the trace", {
  withr::defer(hr_options(max_retries = old))
  old <- hr_options("max_retries")
  hr_options(max_retries = 0)
  txt <- paste(sprintf("Paragraph %d. Revenue in region %d was %d dollars last year.", 1:8, 1:8,
                       101:108), collapse = "\n\n")
  ch <- hush(gr_segment(gr_ingest(txt), list(method = "paragraph", max_tokens = 60)))
  for (r in c("skim", "refine", "hierarchical")) {
    tr <- hr_trace()
    hush(gr_read(ch, "Q?", hr_mock_client("101 dollars"), list(reader = "stuff"), trace = tr))
    a <- hush(gr_read(ch, "Revenue?", outage(), list(reader = r), trace = tr))
    expect_identical(a$outcome, "failed")
    expect_false(is_not_found(a))
    # A document that does not say is still not found on a shared trace.
    none <- hr_mock_client(function(m, p) "NOT_IN_DOCUMENT")
    expect_identical(hush(gr_read(ch, "Q?", none, list(reader = r), trace = tr))$outcome,
                     "not_found")
  }
  step <- gr_step_retrieve(top_k = 2)
  kept <- hush(step(list(chunks = ch, question = "Revenue?"),
                    list(client = outage(), trace = hr_trace())))$chunks
  a <- hush(gr_read(kept, "Revenue?", outage(), list(reader = "skim")))
  expect_identical(a$outcome, "failed")
  expect_identical(a$notes$retrieved_from, nrow(ch$chunks))
  # A segmenter's own requests went through; the read's did not.
  tr <- hr_trace()
  how <- list(method = "contextual", max_tokens = 60, context_source = "llm")
  seg <- hush(gr_segment(gr_ingest(txt), how, client = hr_mock_client("Context."), trace = tr))
  a <- hush(gr_read(seg, "Revenue?", outage(), list(reader = "refine"), trace = tr))
  expect_identical(a$outcome, "failed")
})

unread_extraction <- function(..., n = "\"120 (60 per arm)\"", quote = "In total 120 (60 per arm)") {
  d <- withr::local_tempdir(.local_envir = parent.frame())
  for (i in 1:4) {
    writeLines(sprintf("Study %d was a cohort. In total 120 (60 per arm) adults in site %d.", i, i),
               file.path(d, sprintf("s%d.txt", i)))
  }
  f <- gr_fields(design = gr_field("Design", type = "enum", values = c("cohort", "rct")),
                 n = gr_field("Number randomised", type = "integer"), dose = gr_field("Dose"))
  reply <- sprintf(paste0('{"design":"cohort","design__quote":"was a cohort","n":%s,',
                          '"n__quote":"%s","dose":null,"dose__quote":null}'), n, quote)
  hush(gr_extract(d, f, client = hr_mock_client(function(m, p) reply), ...))
}

test_that("a value that could not be read is unknown to the claims, the write-up and the gaps", {
  x <- unread_extraction()
  expect_equal(x$table$unknown_fields, rep("n", 4))
  seen <- character(0)
  listen <- function(reply) hr_mock_client(function(m, p) {
    seen <<- c(seen, paste(vapply(m, function(z) z$content, ""), collapse = "\n"))
    reply
  })
  claims <- '{"claims":[{"claim":"The studies are cohorts.","kind":"finding","supported_by":[1,2],"contradicted_by":[],"moderator":null,"scope":"all"}]}'
  cm <- hush(gr_claims(x, question = "How many?", client = listen(claims)))
  expect_match(seen[1], "n: unknown (", fixed = TRUE)
  expect_match(seen[1], "dose: not reported", fixed = TRUE)
  expect_no_match(seen[1], "\nn: not reported", fixed = TRUE)
  expect_equal(unique(cm$values$status[cm$values$field == "n"]), "unknown")
  expect_equal(unique(cm$values$status[cm$values$field == "dose"]), "not reported")
  g <- as.data.frame(gr_gaps(cm, x))
  low <- g[g$kind == "mostly not reported", ]
  expect_equal(low$dimension, "dose")
  expect_equal(low$detail, "4 of 4 studies do not report it")
  # From a bare table with the column too.
  seen <- character(0)
  hush(gr_claims(x$table, question = "How many?", client = listen(claims)))
  expect_match(seen[1], "n: unknown (", fixed = TRUE)
  seen <- character(0)
  hush(gr_synthesise(x, question = "How many?", outline = "Findings",
                     client = listen("The studies were cohorts [study 1].")))
  expect_false(any(grepl("\nn: not reported", seen, fixed = TRUE)))
})

test_that("a value require_quote discarded is unknown, not agreement on nothing", {
  x <- unread_extraction(n = "120", quote = "It recruited 120 grown-ups", require_quote = TRUE,
                         keep_answers = TRUE)
  expect_equal(x$table$n, rep(NA_integer_, 4))
  expect_equal(x$table$unknown_fields, rep("n", 4))
  expect_equal(x$table$n_unverified, rep(1L, 4))
  notes <- x$answers[[1]]$notes
  expect_false("n" %in% notes$not_reported)
  expect_true("dose" %in% notes$not_reported)
  person <- data.frame(document = x$table$document, n = NA_integer_, dose = NA_character_,
                       design = "cohort")
  ag <- hush(gr_extract_agreement(x, person, B = 0))$table
  expect_equal(ag$unknown[ag$field == "n"][1], 4)
})

test_that("a very long quotation does not fail its document", {
  long <- paste(sprintf("Sentence %d of the long passage gives 120 adults.", 1:300), collapse = " ")
  f <- withr::local_tempfile(lines = long, fileext = ".txt")
  cl <- hr_mock_client(function(m, p) {
    as.character(harnessr:::as_json(list(n = 120, n__quote = long)))
  })
  x <- hush(gr_extract(f, gr_fields(n = gr_field("Adults", type = "integer")), client = cl,
                       max_tokens = 8000))
  expect_equal(x$table$status, "ok")
  expect_equal(x$table$n, 120L)
})

test_that("judged records the screening never decided are counted, and hold back the verdict", {
  docs <- sprintf("d%03d", 1:100)
  truth <- rep(c("include", "exclude"), c(20, 80))
  ref <- data.frame(document = docs, human_decision = truth)
  full <- data.frame(document = docs, decision = truth)
  expect_no_warning(done <- gr_calibrate(full, ref, of = "all"))
  expect_identical(done$undecided$n, 0L)
  expect_true(done$verdict$met)

  part <- full
  part$decision[c(1:4, 90:95)] <- NA
  part0 <- part
  for (of in c("all", "stacked")) {
    expect_warning(cal <- gr_calibrate(part, ref, of = of), "10 judged record.*4 of them",
                   class = "gr_reference_undecided")
    expect_identical(cal$undecided[c("n", "eligible")], list(n = 10L, eligible = 4L))
    expect_identical(cal$recall$estimate, 1)
    expect_identical(nrow(cal$missed), 0L)
    expect_identical(cal$verdict$met, NA)
    expect_match(cal$verdict$note, "without a decision")
    expect_output(print(cal), "no screening decision, 4 of them")
  }
  # Few enough that the target holds with them counted as not kept.
  expect_warning(cal <- gr_calibrate(part, ref, of = "all", recall_target = 0.79),
                 class = "gr_reference_undecided")
  expect_true(cal$verdict$met)
  # None of them eligible: said, and the verdict stands.
  part$decision[1:4] <- "include"
  expect_warning(cal <- gr_calibrate(part, ref, of = "all"), "0 of them eligible",
                 class = "gr_reference_undecided")
  expect_true(cal$verdict$met)
  # A sample: each unread one stands for others, so nothing is called met.
  big <- data.frame(document = sprintf("s%04d", 1:4000),
                    decision = rep(c("include", "exclude"), c(400, 3600)))
  big$decision[c(1:100, 4000)] <- NA
  sheet <- big[c(seq(1, 400, 10), seq(401, 3900, 10)), "document", drop = FALSE]
  sheet$human_decision <- ifelse(match(sheet$document, big$document) <= 400, "include", "exclude")
  cal <- suppressWarnings(gr_calibrate(big, sheet, of = "all", max_lost = 60, recall_target = 0.8))
  expect_identical(cal$undecided$eligible, 10L)
  expect_identical(cal$verdict$met, NA)
  # Every decided record judged, but not every undecided one.
  most <- ref[-95, ]
  cal <- suppressWarnings(gr_calibrate(part0, most, of = "all", recall_target = 0.79))
  expect_identical(cal$verdict$met, NA)
  # Records lost: the unread eligible ones count against `max_lost`.
  part$decision[1:4] <- NA
  met <- function(k) suppressWarnings(gr_calibrate(part, ref, of = "all", max_lost = k))$verdict$met
  expect_identical(met(3), NA)
  expect_true(met(4))
})

test_that("a protocol file with a misspelt key is refused, not read without its criteria", {
  text <- function(...) as.character(jsonlite::toJSON(list(name = "p", question = "q?", ...),
                                                      auto_unbox = TRUE))
  f <- withr::local_tempfile(fileext = ".json")
  for (key in c("exclusion", "Exclude", "excludes", "exclusion_criteria")) {
    txt <- text(include = list("a"), x = list("no data"))
    txt <- sub('"x"', sprintf('"%s"', key), txt, fixed = TRUE)
    expect_error(gr_protocol_read(txt), key, class = "gr_bad_protocol")
    writeLines(txt, f)
    expect_error(gr_protocol_read(f), key, class = "gr_bad_protocol")
  }
  expect_error(gr_protocol_read(text(fields = list(n = list(description = "Number", typ = "integer")))),
               "Field 'n'.*typ", class = "gr_bad_protocol")
  db <- list(source = "PubMed", query = "x", date = "2026-01-01")
  expect_error(gr_protocol_read(text(search = list(databases = list(db), limitsx = "English"))),
               "search.*limitsx", class = "gr_bad_protocol")
  names(db)[3] <- "datex"
  expect_error(gr_protocol_read(text(search = list(databases = list(db)))), "datex",
               class = "gr_bad_protocol")
  expect_identical(gr_protocol_read(text(exclude = list("no data")))$exclude, "no data")
})

test_that("a sheet's text cannot run as a formula, and reads back as it was", {
  f <- withr::local_tempfile(fileext = ".csv")
  d <- data.frame(text = c("=HYPERLINK(\"http://x\")", "+1 (555) 01", "@me", "-5", "- a point",
                           "'quoted'", "'=kept", "''", "plain", "-1,200.5%"),
                  n = c(-1.5, 2:10))
  harnessr:::write_reference_csv(d, f)
  raw <- utils::read.csv(f, fileEncoding = "UTF-8-BOM")
  expect_false(any(grepl("^[=@]", raw$text)))
  expect_identical(raw$text[c(1, 4, 6, 7, 10)],
                   c(paste0("'", d$text[1]), "-5", "'quoted'", "''=kept", "-1,200.5%"))
  expect_equal(harnessr:::read_reference_csv(f), d)

  # A file whose name begins so still matches when its sheet comes back.
  screen <- data.frame(document = c("=a.pdf", "b.pdf"), decision = c("include", "exclude"))
  sheet <- gr_reference(structure(list(table = screen), class = "gr_screening"), n = 2,
                        of = "all", seed = 1)
  sheet$human_decision <- screen$decision[match(sheet$document, screen$document)]
  harnessr:::write_reference_csv(sheet, f)
  expect_identical(gr_calibrate(screen, f)$n, 2L)
  back <- utils::read.csv(f, fileEncoding = "UTF-8-BOM")
  expect_identical(gr_calibrate(screen, back)$n, 2L)
  back$document <- factor(back$document)
  expect_identical(gr_calibrate(screen, back)$n, 2L)
  # A name that really starts with an apostrophe is not a sheet's.
  odd <- data.frame(document = c("'=c.pdf", "b.pdf"), decision = c("include", "exclude"))
  ref <- data.frame(document = odd$document, human_decision = odd$decision)
  expect_identical(suppressWarnings(gr_calibrate(odd, ref))$n, 2L)
})

test_that("a target met on a run cut short says how many records it never read", {
  run <- data.frame(document = sprintf("d%02d", 1:40),
                    decision = rep(c("include", "exclude", NA), c(15, 5, 20)))
  sheet <- data.frame(document = run$document[1:20], human_decision = run$decision[1:20])
  expect_warning(cal <- gr_calibrate(run, sheet, of = "all", recall_target = 0.9),
                 "20 record.s. of the run have no screening decision",
                 class = "gr_reference_undecided")
  expect_true(cal$verdict$met)
  expect_identical(as.integer(cal$undecided$not_judged), 20L)
  expect_match(paste(capture.output(print(cal)), collapse = " "), "say nothing of them")
  expect_no_warning(cal <- gr_calibrate(run[1:20, ], sheet, of = "all", recall_target = 0.9))
  expect_identical(as.integer(cal$undecided$not_judged), 0L)
})

test_that("the decisions of a flow count a copied document once", {
  d <- withr::local_tempdir()
  body <- function(x) strrep(paste0("A trial of ", x, " in wheat plots over two seasons. "), 30)
  for (f in c("a.txt", "b.txt")) writeLines(body("spacing"), file.path(d, f))
  writeLines(body("pots"), file.path(d, "c.txt"))
  cl <- hr_mock_client(function(m, p) '{"decision":"include","reason":"r","criterion":"A trial","quote":null}')
  s <- suppressWarnings(gr_screen(list.files(d, full.names = TRUE), question = "Q?",
                                  include = "A trial", client = cl))
  expect_identical(s$table$decision, rep("include", 3))
  n <- function(flow, stage) flow$n[trimws(flow$stage) == stage]
  f <- gr_flow(screening = s)
  expect_equal(n(f, "duplicates removed"), 1)
  expect_equal(n(f, "include"), 2)
})

test_that("a document with pages that could not be read is no copy of one read in full", {
  # As a reader leaves them: the same text, one with two pages it could not read.
  full <- list(text = "Twelve patients improved.", stats = list())
  part <- list(text = full$text, stats = list(unread_pages = c(2L, 3L)))
  other <- list(text = full$text, stats = list(unread_pages = 4L))
  h <- vapply(list(full, part, other), corpus_text_hash, "")
  expect_length(unique(h), 3L)
  expect_identical(corpus_text_hash(full), h[1])
})

test_that("a concurrent screening reserves the dollars of every sample", {
  local_registries()
  hr_register_model("priced-m", context_window = 100000, max_output = 1000,
                    input_usd = 10, output_usd = 20)
  cl <- hr_mock_client("x")
  ch <- list(chunks = data.frame(tokens = 50))
  worst <- function(n) {
    screen_worst(ch, "Eligible?", cl, list(model = "priced-m", samples = n, max_answer_tokens = 100L,
                                           include = "adults"))
  }
  expect_gt(worst(1L)[["usd"]], 0)
  expect_equal(worst(3L), 3 * worst(1L))
})

test_that("a command that writes a protected file by the container's name for it is refused", {
  ask <- function(cmd, aliases) {
    ctx <- list(root = "/tmp/run/workspace", sandbox = list(aliases = aliases),
                tool_names = "bash")
    args <- as.character(jsonlite::toJSON(list(command = cmd), auto_unbox = TRUE))
    ag_policy_check(ag_policy(), list(id = "x", name = "bash", arguments = args), ctx)$decision
  }
  cmd <- "echo 1 > /work/tests/testthat/test-a.R"
  expect_identical(ask(cmd, "/work"), "deny")
  expect_identical(ask("echo 1 > /work/R/a.R", "/work"), "allow")
})
