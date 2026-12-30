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
