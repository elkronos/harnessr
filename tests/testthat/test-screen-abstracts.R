# test-screen-abstracts.R: screening the titles and abstracts of a record set,
# and what reaches the next stage from it.

flow_n <- function(fl, stage) fl$n[trimws(fl$stage) == stage]

test_that("each distinct record is screened on its title and abstract, and named by its id", {
  cl <- abstract_screener()
  s <- quiet(screen_abstracts(abstract_records(4), cl))
  expect_identical(s$table$record_id, 1:4)
  expect_identical(s$table$document, sprintf("record %d", 1:4))
  expect_identical(s$table$decision, c("include", "exclude", "include", "unclear"))
  expect_match(s$table$title[1], "Spacing trial number 1")
  expect_true(all(s$table$has_abstract))
  sent <- cl$calls()[[1]]$messages
  expect_match(sent[[length(sent)]]$content, "Title: Spacing trial number 1 of recall", fixed = TRUE)
  expect_match(sent[[length(sent)]]$content, "Abstract: We randomised 10 adults.", fixed = TRUE)
  expect_identical(s$screen_on, "abstracts")
})

test_that("two works with one title and no abstract stay two, and the model is told", {
  cl <- abstract_screener()
  s <- quiet(screen_abstracts(abstract_records(4, untitled_twins = TRUE), cl))
  expect_true(all(is.na(s$table$duplicate_of)))
  expect_length(cl$calls(), 4L)
  expect_identical(s$table$has_abstract, c(TRUE, FALSE, FALSE, TRUE))
  sent <- cl$calls()[[2]]$messages
  expect_match(sent[[length(sent)]]$content, "Abstract: (not in the export)", fixed = TRUE)
})

test_that("what is kept is a record set, and an abstract is never extracted from as a paper", {
  s <- quiet(screen_abstracts(abstract_records(4)))
  expect_s3_class(s$forward, "gr_records")
  expect_identical(s$forward$records$record_id, c(1L, 3L, 4L))
  expect_identical(s$included$records$record_id, c(1L, 3L))
  expect_identical(s$deferred$records$record_id, 4L)
  boom <- hr_mock_client(function(m, p) stop("a request was sent"))
  fields <- gr_fields(n = gr_field("How many?", type = "integer"))
  for (x in list(s, s$forward, s$included)) {
    expect_error(quiet(gr_extract(x, fields, client = boom)), "gr_records\\(records, files",
                 class = "gr_no_sources")
  }
  expect_error(quiet(gr_screen(abstract_records(2), question = "Q?", include = "A trial",
                               client = boom)), "screen_on", class = "gr_no_sources")
})

test_that("the full texts are matched to the kept records, and the counts carry on", {
  recs <- abstract_records(6)
  s <- quiet(screen_abstracts(recs))
  d <- tempfile("pdfs"); dir.create(d)
  for (i in c(1, 2, 3)) {
    writeLines(sprintf("Spacing trial number %d of recall. We randomised adults.", i),
               file.path(d, sprintf("abc%d.txt", 1000 + i)))
  }
  full <- gr_records(s$forward, files = d)
  n <- stats::setNames(full$counts$n, full$counts$stage)
  expect_identical(n[["records identified"]], 6L)
  expect_identical(n[["records excluded"]], 1L)
  expect_identical(n[["reports sought"]], 5L)
  expect_identical(n[["reports retrieved"]], 2L)
  expect_identical(n[["reports not retrieved"]], 3L)
  # The excluded record's file is not read, though it is in the folder.
  expect_identical(basename(full$unmatched_files), "abc1002.txt")
  s2 <- quiet(gr_screen(full, question = "Q?", include = "A trial", client = abstract_screener()))
  expect_identical(s2$table$document, c("abc1001.txt", "abc1003.txt"))
  fl <- gr_flow(s2, records = s2$records)
  expect_identical(flow_n(fl, "records excluded"), 1L)
  expect_identical(flow_n(fl, "screened"), 2L)

  # The abstracts' own flow: no report has been sought yet.
  fl <- gr_flow(s, records = recs)
  expect_false("reports sought" %in% fl$stage)
  expect_identical(flow_n(fl, "exclude"), 1L)
  fl <- gr_flow(s, records = full)
  expect_identical(utils::tail(fl$stage, 3),
                   c("reports sought", "reports retrieved", "reports not retrieved"))
  # Matching again with no new file keeps the ones found.
  expect_identical(gr_records(full, files = withr::local_tempdir())$records$file, full$records$file)
})

test_that("a failed screening call is not counted as an exclusion", {
  bad <- hr_mock_client(function(m, p) {
    if (grepl("number 1 ", m[[length(m)]]$content)) "not json" else
      '{"decision":"exclude","reason":"r","criterion":"A trial","quote":null}'
  })
  s <- quiet(screen_abstracts(abstract_records(3), bad))
  n <- stats::setNames(s$forward$counts$n, s$forward$counts$stage)
  expect_identical(n[["records excluded"]], 2L)
  expect_identical(n[["records with no decision"]], 1L)
  # `included` leaves the unclear ones out, and does not call them excluded.
  s <- quiet(screen_abstracts(abstract_records(4)))
  n <- stats::setNames(s$included$counts$n, s$included$counts$stage)
  expect_identical(n[["records excluded"]], 1L)
  expect_identical(n[["records left unclear"]], 1L)
})

test_that("a person's decision and a second look both reach the record sets", {
  s <- quiet(screen_abstracts(abstract_records(4)))
  r <- gr_resolve(s, "record 4", "exclude", by = "AB")
  expect_identical(r$forward$records$record_id, c(1L, 3L))
  expect_identical(nrow(r$deferred$records), 0L)

  n <- 0
  twice <- hr_mock_client(function(m, p) {
    n <<- n + 1
    sprintf('{"decision":"%s","reason":"r","criterion":null,"quote":null}',
            if (n == 1) "unclear" else "include")
  })
  s <- quiet(screen_abstracts(abstract_records(2), twice, unclear = "redraw"))
  expect_identical(s$second_look$settled, 1L)
  expect_identical(s$included$records$record_id, 1:2)
})

test_that("abstracts need a record set, and a report can be made of the screening", {
  expect_error(gr_screen("some text", question = "Q?", include = "A trial",
                         screen_on = "abstracts", client = abstract_screener()),
               class = "gr_bad_setting")
  s <- quiet(screen_abstracts(abstract_records(4)))
  out <- tempfile(fileext = ".html")
  quiet(gr_audit_report(screening = s, path = out))
  expect_match(paste(readLines(out, warn = FALSE), collapse = " "), "records identified")
})

test_that("the file of an excluded record does not go to a kept one", {
  ris <- withr::local_tempfile(fileext = ".ris")
  rec <- function(title, author, doi = NULL) {
    c("TY  - JOUR", paste0("AU  - ", author), paste0("TI  - ", title), "PY  - 2019",
      "AB  - An abstract.", if (!is.null(doi)) paste0("DO  - ", doi), "ER  - ")
  }
  writeLines(c(rec("Cognitive load during driving", "Smith, J."),
               rec("Cardiac output in rats", "Smith, B.", "10.1000/rats.2019.77")), ris)
  cl <- hr_mock_client(function(m, p) {
    out <- grepl("rats", m[[length(m)]]$content)
    sprintf('{"decision":"%s","reason":"r","criterion":"A trial","quote":null}',
            if (out) "exclude" else "include")
  })
  s <- suppressWarnings(suppressMessages(
    gr_screen(gr_records(ris), question = "Q?", include = "A trial", screen_on = "abstracts",
              client = cl)))
  expect_equal(s$forward$records$record_id, 1L)
  folder <- function(name) {
    d <- withr::local_tempdir(.local_envir = parent.frame())
    writeLines("text", file.path(d, name))
    d
  }
  # Its DOI is in the name, so the file is the excluded paper.
  expect_no_warning(r <- gr_records(s$forward, files = folder("Smith 2019 - rats.2019.77.txt")))
  expect_true(is.na(r$records$file))
  expect_length(r$unmatched_files, 1L)
  # The name fits both: kept, since only kept papers may be there, and said.
  expect_warning(r <- gr_records(s$forward, files = folder("smith2019.txt")), "record 1",
                 class = "gr_file_contested")
  expect_equal(basename(r$records$file), "smith2019.txt")
  # And no word where the name says which.
  expect_no_warning(r <- gr_records(s$forward, files = folder("Cognitive load during driving.txt")))
  expect_false(is.na(r$records$file))
})
