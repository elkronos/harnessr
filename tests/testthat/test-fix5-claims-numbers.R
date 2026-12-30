# Numbers in the gap report, whatever the session's print options are.

one_claim <- '{"claims":[{"claim":"It works.","kind":"finding","supported_by":[1],"contradicted_by":[],"moderator":null,"scope":null}]}'

test_that("a studied numeric category is not reported as unstudied under a decimal comma", {
  tab <- data.frame(document = c("p.pdf", "q.pdf"), status = "ok", dose = c(0.5, 100000))
  fields <- gr_fields(dose = gr_field("Dose", type = "enum", values = c(0.5, 100000, 2)))
  gaps <- function() {
    cm <- suppressMessages(gr_claims(tab, question = "Q?",
                                     client = hr_mock_client(function(m, p) one_claim)))
    g <- gr_gaps(cm, fields)
    g$detail[g$kind == "declared but unstudied"]
  }
  expect_identical(gaps(), "2")
  old <- options(OutDec = ",")
  on.exit(options(old))
  expect_identical(gaps(), "2")
})

test_that("a stated gap on one study is not also an unreplicated finding", {
  tab <- data.frame(document = c("p.pdf", "q.pdf"), status = "ok", design = c("rct", "cohort"))
  reply <- paste0('{"claims":[{"claim":"It works.","kind":"finding","supported_by":[1],',
                  '"contradicted_by":[],"moderator":null,"scope":null},{"claim":"No study tested kids.",',
                  '"kind":"gap","supported_by":[2],"contradicted_by":[],"moderator":null,"scope":null}]}')
  g <- gr_gaps(quiet(gr_claims(tab, question = "Q?", client = hr_mock_client(function(m, p) reply))))
  expect_identical(g$detail[g$kind == "unreplicated"], "It works.")
  expect_identical(g$detail[g$kind == "stated as a gap"], "No study tested kids.")
})

test_that("a declared category is studied whatever the case and outer space of the two spellings", {
  tab <- data.frame(document = paste0(letters[1:3], ".pdf"), status = "ok",
                    design = c("RCT", "Cohort", "RCT"), setting = c("home", "Clinic ", "clinic"))
  gaps <- function(design, setting = c("Home", "clinic"), tab. = tab) {
    cm <- quiet(gr_claims(tab., question = "Q?", client = hr_mock_client(function(m, p) one_claim)))
    gr_gaps(cm, gr_fields(design = gr_field("D", "enum", values = design),
                          setting = gr_field("S", "enum", values = setting)))
  }
  g <- gaps(c("rct", "cohort ", "case series"))
  expect_identical(g$detail[g$kind == "declared but unstudied"], "case series")
  pairs <- g$detail[g$kind == "combination unstudied"]
  expect_length(pairs, 3L)
  expect_true("design = 'cohort' with setting = 'Home'" %in% pairs)
  # Two declared values that differ in case alone stay two.
  g <- gaps(c("RCT", "rct", "Cohort"))
  expect_identical(g$detail[g$kind == "declared but unstudied"], "rct")
  # A declared "N/A" with a space is still a category.
  tab$design[2] <- "n/a"
  g <- gaps(c("rct", "N/A "), tab. = tab)
  expect_false("declared but unstudied" %in% g$kind)
})
