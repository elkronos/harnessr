# as_json() and the trace writers on text that is not valid UTF-8.

latin1_bytes <- function() rawToChar(as.raw(c(0x6c, 0x69, 0x6e, 0x65, 0x20, 0xe9, 0x20, 0x6f, 0x6b)))

test_that("as_json() writes a byte that is not UTF-8 as its hex code", {
  bad <- latin1_bytes()
  expect_false(validUTF8(bad))
  txt <- as.character(as_json(list(a = bad), pretty = FALSE))
  expect_true(validUTF8(txt))
  expect_identical(jsonlite::fromJSON(txt)$a, "line <e9> ok")
  # The object is left as it was.
  x <- list(a = bad)
  as_json(x)
  expect_identical(x$a, bad)
  expect_identical(Encoding(x$a), "unknown")
})

test_that("as_json() cleans names, factor levels, vectors and data frames too", {
  bad <- latin1_bytes()
  x <- list(key = structure(list(1), names = bad), f = factor(bad),
            v = c(bad, NA, "ok"), m = matrix(c(bad, "a"), 1), i = I(bad),
            d = data.frame(x = bad, stringsAsFactors = FALSE))
  txt <- as.character(as_json(x, pretty = FALSE))
  expect_true(validUTF8(txt))
  back <- jsonlite::parse_json(txt)
  expect_identical(names(back$key), "line <e9> ok")
  expect_identical(back$f, "line <e9> ok")
  expect_identical(back$v, list("line <e9> ok", NULL, "ok"))
  expect_identical(back$m, list(list("line <e9> ok", "a")))
  expect_identical(back$i, list("line <e9> ok"))
  expect_identical(back$d[[1]]$x, "line <e9> ok")
})

test_that("as_json() writes a string declared as bytes", {
  bad <- latin1_bytes()
  Encoding(bad) <- "bytes"
  good <- "café"
  Encoding(good) <- "bytes"
  back <- jsonlite::parse_json(as_json(list(a = bad, b = good, c = structure(list(1), names = bad))))
  expect_identical(back$a, "line <e9> ok")
  expect_identical(back$b, "café")
  expect_identical(names(back$c), "line <e9> ok")
})

test_that("as_json() leaves valid text and latin1 text as they were written before", {
  l1 <- latin1_bytes()
  Encoding(l1) <- "latin1"
  raw_utf8 <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  back <- jsonlite::parse_json(as_json(list(a = l1, b = raw_utf8, c = "plain <e9>", d = NA_character_)))
  expect_identical(back$a, "line é ok")
  expect_identical(back$b, "café")
  expect_identical(back$c, "plain <e9>")
  expect_null(back$d)
})

test_that("a trace holding such a byte is saved, read back, stored and reported", {
  bad <- latin1_bytes()
  tr <- hr_trace(meta = list(note = bad))
  hr_call(hr_mock_client(), list(
    list(role = "user", content = "run it"),
    list(role = "assistant", content = "",
         tool_calls = list(list(id = "c1", name = "bash", arguments = "{}"))),
    list(role = "tool", tool_call_id = "c1", content = bad)), trace = tr)
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  hr_trace_save(tr, f)
  expect_true(validUTF8(rawToChar(readBin(f, "raw", file.size(f)))))
  back <- hr_trace_read(f)
  expect_identical(back$meta$note, "line <e9> ok")
  expect_identical(back$run_id, tr$run_id)
  expect_length(back$steps, 1L)

  dir <- tempfile()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  s <- hr_store(dir)
  id <- hr_store_put(s, tr)
  expect_identical(hr_store_get(s, id)$meta$note, "line <e9> ok")

  h <- tempfile(fileext = ".html")
  on.exit(unlink(h), add = TRUE)
  hr_trace_html(tr, h)
  expect_true(file.exists(h))
  expect_true(validUTF8(rawToChar(readBin(h, "raw", file.size(h)))))
})

test_that("as_json() on a trace step's detail with such a byte parses", {
  bad <- latin1_bytes()
  tr <- hr_trace()
  tr$steps <- list(list(type = "local", label = "command", detail = list(output = bad)))
  back <- jsonlite::parse_json(as_json(tr))
  expect_identical(back$steps[[1]]$detail$output, "line <e9> ok")
})

test_that("as_json() takes the arguments of toJSON() it has values of its own for", {
  txt <- function(...) as.character(as_json(..., pretty = FALSE))
  expect_identical(txt(list(a = NA), na = "string"), '{"a":"NA"}')
  expect_identical(txt(list(a = 1), auto_unbox = FALSE), '{"a":[1]}')
  expect_identical(txt(list(a = NULL), null = "null"), '{"a":null}')
  expect_identical(txt(list(a = NULL), null = "list"), '{"a":{}}')
  expect_identical(txt(list(a = 1), force = TRUE), '{"a":1}')
  # A number that needs a second pass gets the same arguments in it.
  expect_identical(txt(list(a = 1234567890123456), auto_unbox = FALSE), '{"a":[1234567890123456]}')
  # The defaults are what they were.
  expect_identical(txt(list(a = NA, b = NULL, c = 1)), '{"a":null,"b":null,"c":1}')
})

test_that("an object inside a list is written with the same arguments as on its own", {
  for (args in list(list(), list(auto_unbox = FALSE), list(na = "string"), list(null = "list"),
                    list(auto_unbox = FALSE, null = "list"), list(auto_unbox = FALSE, na = "string"))) {
    doc <- gr_ingest(gr_example())
    write <- function(x) as.character(do.call(as_json, c(list(x, pretty = FALSE), args)))
    expect_identical(write(list(d = doc)), paste0('{"d":', write(doc), "}"))
  }
})

test_that("a ledger proposal in an upper-case JSON fence is read", {
  text <- '{"deltas":[{"op":"drop","id":"x1"}]}'
  want <- harnessr:::conv_ledger_parse(text)
  expect_length(want, 1L)
  expect_identical(harnessr:::conv_ledger_parse(paste0("```JSON\n", text, "\n```")), want)
})

test_that("a 64-bit integer is written digit for digit, alone and beside a number that needs 17 digits", {
  ids <- c("9007199254740993", "12345678901234561", "9833717013100181", "-9007199254740995", "5")
  bare <- function(x) as.character(as_json(x, pretty = FALSE))
  expect_identical(bare(list(id = as_int64(ids[1]))), "{\"id\":9007199254740993}")
  expect_identical(bare(list(id = as_int64(ids), p = 1 / 3)),
                   paste0("{\"id\":[", paste(ids, collapse = ","), "],\"p\":0.3333333333333333}"))
  expect_match(bare(data.frame(id = as_int64(ids[1:2]), p = c(0.1, 0.1 + 0.2))),
               "\"id\":9007199254740993,\"p\":0.1.*\"id\":12345678901234561,\"p\":0.30000000000000004")
  # An ordinary number is written as before.
  expect_identical(bare(list(1e20, 1734307200123456, 1 / 3)), "[1e+20,1734307200123456,0.3333333333333333]")
  path <- withr::local_tempfile(fileext = ".json")
  hr_trace_save(hr_trace(meta = list(ticket = as_int64(ids[3]), share = 1 / 3)), path)
  expect_match(paste(readLines(path), collapse = ""), "\"ticket\": *9833717013100181[^0-9]")
  expect_identical(harnessr:::wire_json(list(id = as_int64(ids[1]), p = 1 / 3)),
                   "{\"id\":9007199254740993,\"p\":0.3333333333333333}")
  # Inside an object that is written by its own method, at any depth.
  tr <- hr_trace(meta = list(ticket = as_int64(ids[1]), share = 1 / 3))
  inside <- as_json(list(a = list(tr), b = "\u00e9", when = as.POSIXlt("2024-01-02", tz = "UTC")))
  expect_s3_class(inside, "json")
  expect_match(inside, "\"ticket\": *9007199254740993,\\s*\"share\": *0.3333333333333333\\s")
  expect_match(as_json(list(tr), auto_unbox = FALSE), "\"ticket\": *\\[9007199254740993\\],")
})

test_that("two calls whose long ids round to one number are two calls", {
  sig <- function(id) harnessr:::context_call_key(list(name = "look", arguments = sprintf('{"id":%s}', id)))$sig
  expect_false(sig("9007199254740993") == sig("9007199254740992"))
  expect_false(sig("9007199254740993") == sig('"9007199254740993"'))
  expect_identical(sig("9007199254740993"), sig(" 9007199254740993 "))
})
