# Tables, claims and outlines: column names matched in full, ages, headings,
# and the order of the gap report.

quietly <- function(x) suppressMessages(x)

one_claim <- '{"claims":[{"claim":"It works.","kind":"finding","supported_by":[1],"contradicted_by":[],"moderator":null,"scope":null}]}'

# A client for both stages, which keeps every prompt it is sent.
stage_client <- function() {
  hr_mock_client(function(m, p) {
    if (grepl("[study", paste(unlist(m), collapse = " "), fixed = TRUE)) "Five [study 1]. Nine [study 2]."
    else one_claim
  })
}
write_up <- function(tab, client = hr_mock_client(function(m, p) "Five [study 1]. Nine [study 2].")) {
  quietly(gr_synthesise(tab, question = "Q?", client = client, outline = c(A = "b")))
}
claim_up <- function(tab, client = hr_mock_client(function(m, p) one_claim)) {
  quietly(gr_claims(tab, question = "Q?", client = client))
}

test_that("a `study` column that is not the row number is warned about", {
  tab <- data.frame(document = c("p.pdf", "q.pdf"), study = c("Okoro 2018", "Diaz 2021"),
                    n = c(5L, 9L))
  expect_warning(s <- write_up(tab), class = "gr_study_column")
  expect_identical(s$studies$study, 1:2)
  expect_warning(claim_up(tab), class = "gr_study_column")

  plain <- tab[c("document", "n")]
  numbered <- tab
  numbered$study <- 1:2
  prompts <- lapply(list(tab, plain, numbered), function(d) {
    cl <- hr_mock_client(function(m, p) "Five [study 1]. Nine [study 2].")
    suppressWarnings(write_up(d, cl))
    unlist(cl$calls())
  })
  # The request is the one the table without the column makes.
  expect_identical(prompts[[1]], prompts[[2]])
  expect_identical(prompts[[3]], prompts[[2]])
  expect_no_warning(write_up(plain))
  expect_no_warning(write_up(numbered))
  expect_no_warning(claim_up(numbered))
})

test_that("a column whose name only starts like a bookkeeping one empties nothing", {
  for (nm in c("status_note", "duplicate_of_what", "n_filled_beds")) {
    tab <- data.frame(document = c("a", "b"), x = c("yes", "no"), k = 1:2)
    names(tab)[2] <- nm
    if (nm == "n_filled_beds") tab[[2]] <- 0L
    expect_identical(nrow(write_up(tab)$studies), 2L, info = nm)
    expect_identical(nrow(claim_up(tab)$studies), 2L, info = nm)
  }
  # The columns themselves still leave rows out.
  tab <- data.frame(document = c("a", "b", "c", "d"), status = c("ok", "failed", "ok", "ok"),
                    duplicate_of = c(NA, NA, "a", NA), n_filled = c(1L, 1L, 1L, 0L), k = 1:4)
  expect_identical(claim_up(tab)$studies$document, "a")
})

test_that("a `document_type` column is not taken for the document", {
  tab <- data.frame(document_type = c("journal article", "preprint"), n = c(5L, 9L))
  s <- write_up(tab)
  expect_true(all(is.na(s$citations$document)))
  expect_null(s$references)
  # One study cited, so that the other is listed as uncited.
  half <- write_up(tab, hr_mock_client(function(m, p) "Five [study 1]."))
  uncited <- gr_recheck(half, half$text_marked)$uncited
  expect_identical(nrow(uncited), 1L)
  expect_true(all(is.na(uncited$document)))
  page <- tempfile(fileext = ".html")
  on.exit(unlink(page))
  quietly(gr_audit_report(page, claims = claim_up(tab), synthesis = s, open = FALSE))
  html <- paste(readLines(page, warn = FALSE), collapse = "\n")
  expect_false(grepl("<td>journal article</td>", html, fixed = TRUE))

  # With a document, that is what is listed; with only an id, the id is.
  tab$document <- c("a.pdf", "b.pdf")
  expect_identical(write_up(tab)$citations$document, c("a.pdf", "b.pdf"))
  only_id <- data.frame(document_id = c("id-1", "id-2"), n = c(5L, 9L))
  s <- write_up(only_id)
  expect_identical(s$citations$document, c("id-1", "id-2"))
  expect_identical(s$citations$document_id, c("id-1", "id-2"))
})

test_that("only an age of 60 or more names older people", {
  pop <- function(x) harnessr:::claim_population(x)[[1]]
  expect_identical(pop("It helped children aged 6 to 12"), "children")
  expect_identical(pop("It helped adults aged 18 to 65"), "adults")
  expect_identical(pop("It helped boys aged 5"), "men")
  for (x in c("people aged 65 and over", "people aged 80", "those aged 60 to 75", "aged 100",
              "people aged 50 and over", "people aged 55 years or above", "the elderly")) {
    expect_identical(pop(x), "older", info = x)
  }
  expect_setequal(pop("older adults"), c("older", "adults"))
})

test_that("claims about adults of working age are merged when the reply groups them", {
  merged <- function(second) {
    tab <- data.frame(document = paste0("d", 1:30), status = "ok", duplicate_of = NA,
                      n_filled = 2L, n_unverified = 0L, n = 1:30 * 10L, design = "trial")
    k <- 0L
    cl <- hr_mock_client(function(messages, params) {
      if (grepl("Group the ones", messages[[1]]$content, fixed = TRUE)) {
        return('{"groups":[[1,2]]}')
      }
      k <<- k + 1L
      sprintf(paste0('{"claims":[{"claim":"%s","kind":"finding","supported_by":[%s],',
                     '"contradicted_by":[],"moderator":null,"scope":null}]}'),
              if (k == 1L) "Exercise improves sleep in adults." else second,
              if (k == 1L) "1,2" else "29,30")
    })
    cm <- suppressWarnings(quietly(gr_claims(tab, question = "Q?", client = cl,
                                             max_claim_tokens = 1000L)))
    cm$claims$n_support
  }
  expect_identical(merged("Exercise improves sleep in adults aged 25 to 50."), 4L)
  expect_identical(merged("Exercise improves sleep in adults aged 65 and over."), c(2L, 2L))
})

outline_of <- function(headings, ...) {
  tab <- data.frame(document = c("a", "b", "c"), n = 1:3)
  claims <- sprintf(paste0('{"claim":"Claim %d holds.","kind":"finding","supported_by":[%d],',
                           '"contradicted_by":[],"moderator":null,"scope":null}'), 1:3, 1:3)
  secs <- list(sections = lapply(seq_along(headings), function(i)
    list(heading = headings[i], brief = "b", rationale = "r", claims = I(i))))
  cl <- hr_mock_client(function(m, p) {
    if (grepl("<claims>", paste(unlist(m), collapse = " "), fixed = TRUE)) {
      as.character(jsonlite::toJSON(secs, auto_unbox = TRUE))
    } else sprintf('{"claims":[%s]}', paste(claims, collapse = ","))
  })
  cm <- quietly(gr_claims(tab, question = "Q?", client = cl))
  gr_outline(cm, client = cl, ...)
}

test_that("a heading is one clean line, and two that differ in spacing are one", {
  heads <- function(...) names(quietly(outline_of(c(...), closing = NULL)))
  expect_identical(heads("Results", " Results"), "Results")
  expect_identical(heads("What\u00a0works", "What works"), "What works")
  expect_identical(heads("Two\nlines", "B"), c("Two lines", "B"))
  expect_identical(heads("### Harms", "Benefits"), c("Harms", "Benefits"))
  # Left as written.
  for (h in c("C# tools", "#1 finding", "**Harms**", "#")) {
    expect_identical(heads(h, "B"), c(h, "B"), info = h)
  }
})

test_that("the message names the section unplaced claims went to", {
  # Another file of the same session may have turned messages off.
  old <- hr_options(verbose = TRUE)
  on.exit(hr_options(old))
  expect_message(o <- outline_of(c("A", "B"), closing = NULL), "went to the last section ('B')",
                 fixed = TRUE)
  expect_identical(attr(o, "claims")$section, c("A", "B", "B"))
  expect_message(outline_of(c("A", "B")), "went to the closing section", fixed = TRUE)
})

test_that("`max_sections` is checked before a call is made", {
  for (bad in list(NA, NULL, -1, 0, 2:3, "x", Inf)) {
    expect_error(quietly(outline_of(c("A", "B"), max_sections = bad)), class = "gr_bad_setting")
  }
  o <- quietly(outline_of(c("A", "B"), max_sections = 1, closing = NULL))
  expect_identical(names(o), "A")
})

test_that("gaps are listed in one order whatever the locale", {
  fields <- gr_fields(age_group = gr_field("a", type = "enum", values = c("k", "l")),
                      agecat = gr_field("z", type = "enum", values = c("k", "l")),
                      Design = gr_field("m", type = "enum", values = c("k", "l")))
  tab <- data.frame(document = c("a", "b"), age_group = "k", agecat = "k", Design = "k")
  cm <- claim_up(tab)
  first <- function() {
    g <- quietly(gr_gaps(cm, extraction = fields))
    g$dimension[g$kind == "combination unstudied"][1]
  }
  old <- Sys.getlocale("LC_COLLATE")
  on.exit(suppressWarnings(Sys.setlocale("LC_COLLATE", old)))
  for (loc in c("C", "en_US.UTF-8")) {
    if (!nzchar(suppressWarnings(Sys.setlocale("LC_COLLATE", loc)))) next
    expect_identical(first(), "Design x age_group", info = loc)
  }
})
