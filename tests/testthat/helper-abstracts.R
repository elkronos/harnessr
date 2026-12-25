# helper-abstracts.R: record sets and a screener shared by the tests of
# screening on abstracts and of several requests at once.

abstract_records <- function(n = 6L, untitled_twins = FALSE, files = NULL) {
  f <- tempfile(fileext = ".ris")
  one <- function(i) {
    twin <- untitled_twins && i %in% 2:3
    c("TY  - JOUR", "AU  - Smith, J.",
      paste0("TI  - ", if (twin) "Editorial" else sprintf("Spacing trial number %d of recall", i)),
      "PY  - 2020", sprintf("DO  - 10.1000/abc%d", 1000L + i),
      if (!twin) sprintf("AB  - We randomised %d0 adults.", i), "ER  - ", "")
  }
  writeLines(unlist(lapply(seq_len(n), one)), f)
  gr_records(f, files = files)
}

# Decides by the record's number: 2 is excluded, 4 unclear, the rest included.
abstract_screener <- function(...) {
  hr_mock_client(function(m, p) {
    x <- paste(vapply(m, function(z) as.character(z$content), ""), collapse = " ")
    d <- if (grepl("number 2 |Editorial", x)) "exclude" else if (grepl("number 4 ", x)) "unclear" else "include"
    sprintf('{"decision":"%s","reason":"r","criterion":"A trial","quote":null}', d)
  }, ...)
}

screen_abstracts <- function(records, client = abstract_screener(), ...) {
  gr_screen(records, question = "Does spacing help?", include = "A trial",
            screen_on = "abstracts", client = client, ...)
}
