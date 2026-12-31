# test-core-json-schema.R: a JSON reply is checked against the request schema
# before it is accepted or cached.

js_schema <- list(
  type = "object", additionalProperties = FALSE,
  required = list("decision", "score", "tags", "detail"),
  properties = list(
    decision = list(type = "string", enum = list("include", "exclude")),
    score = list(type = "integer"),
    tags = list(type = "array", items = list(type = "string")),
    detail = list(type = "object", required = list("note"),
                  properties = list(note = list(type = c("string", "null")),
                                    ids = list(type = "array",
                                               items = list(type = "array",
                                                            items = list(type = "integer")))))))

js_good <- '{"decision":"include","score":3,"tags":["a","b"],"detail":{"note":null,"ids":[[1,2],[3]]}}'

js_problem <- function(txt, ...) harnessr:::json_reply(txt, js_schema, ...)$problem

test_that("a reply that meets the schema is accepted and simplified as before", {
  r <- harnessr:::json_reply(js_good, js_schema)
  expect_true(r$ok)
  expect_null(r$problem)
  expect_identical(r$value$tags, c("a", "b"))
  expect_identical(r$value$score, 3L)
  # 3.0 is an integer in JSON Schema.
  expect_true(harnessr:::json_reply(sub('"score":3', '"score":3.0', js_good, fixed = TRUE), js_schema)$ok)
})

test_that("type, enum, required and nested shapes are each checked", {
  expect_match(js_problem(sub('"include"', '"maybe"', js_good, fixed = TRUE)),
               "$.decision: the string \"maybe\" is not one of the allowed values", fixed = TRUE)
  expect_match(js_problem(sub('"score":3', '"score":"3"', js_good, fixed = TRUE)),
               "$.score: expected integer", fixed = TRUE)
  expect_match(js_problem(sub('"score":3', '"score":2.5', js_good, fixed = TRUE)),
               "$.score: expected integer", fixed = TRUE)
  expect_match(js_problem(sub('"score":3,', "", js_good, fixed = TRUE)),
               "$: missing required score", fixed = TRUE)
  expect_match(js_problem(sub('"note":null', '"other":1', js_good, fixed = TRUE)),
               "$.detail: missing required note", fixed = TRUE)
  expect_match(js_problem(sub('["a","b"]', '["a",2]', js_good, fixed = TRUE)),
               "$.tags[1]: expected string, got 2", fixed = TRUE)
  expect_match(js_problem(sub('[[1,2],[3]]', '[1,2,3]', js_good, fixed = TRUE)),
               "$.detail.ids[0]: expected array, got 1", fixed = TRUE)
  expect_match(js_problem(sub('"tags":["a","b"]', '"tags":{"a":1}', js_good, fixed = TRUE)),
               "$.tags: expected array, got an object", fixed = TRUE)
  expect_match(js_problem(sub('"decision":"include"', '"decision":null', js_good, fixed = TRUE)),
               "$.decision: expected string, got null", fixed = TRUE)
  # Not JSON and not an object keep their own reasons.
  expect_identical(js_problem("not json"), "not JSON")
  expect_identical(js_problem("[1, 2]"), "not an object")
})

test_that("enum values compare within one kind and NA marks null", {
  s <- list(type = "object", properties = list(
    k = list(type = c("string", "null"), enum = as.list(c("1", "null", NA)))))
  ok <- function(txt) harnessr:::json_reply(txt, s)$ok
  expect_true(ok('{"k":"1"}'))
  expect_true(ok('{"k":"null"}'))
  expect_true(ok('{"k":null}'))
  expect_false(ok('{"k":1}'))
  expect_false(ok('{"k":"2"}'))
})

test_that("allow_empty waives the top object's required fields only", {
  s <- list(type = "object", required = list("a", "b"),
            properties = list(a = list(type = "string"),
                              b = list(type = "object", required = list("c"),
                                       properties = list(c = list(type = "integer")))))
  ok <- function(txt) harnessr:::json_reply(txt, s, allow_empty = TRUE)$ok
  expect_true(ok("{}"))
  expect_true(ok('{"a":"x"}'))
  # A top-level null is "nothing here" too, as a field left out is.
  expect_true(ok('{"a":null}'))
  expect_false(ok('{"a":1}'))
  expect_false(ok('{"b":{}}'))
})

test_that("own_scalars leaves scalar values to the caller and checks the rest", {
  s <- list(type = "object", properties = list(
    n = list(type = c("integer", "null")),
    kind = list(type = "string", enum = list("x", "y")),
    list = list(type = "array", items = list(type = "integer"))))
  check <- function(txt) harnessr:::json_reply(txt, s, own_scalars = TRUE)$ok
  expect_true(check('{"n":"1,204","kind":"z"}'))
  expect_true(check('{"list":["a"]}'))
  expect_false(check('{"list":"a"}'))
})

test_that("a reply that breaks the schema fails the call and is never cached", {
  dir <- withr::local_tempdir()
  replies <- c(sub('"include"', '"maybe"', js_good, fixed = TRUE), js_good)
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; replies[min(sent, 2L)] })
  cl <- hr_cache_client(cl, hr_cache(dir))
  msgs <- list(list(role = "user", content = "Decide."))

  bad <- harnessr:::gr_call_json(cl, msgs, schema = js_schema)
  expect_false(bad$ok)
  expect_null(bad$value)
  expect_true(bad$result$ok)
  expect_match(bad$problem, "$.decision", fixed = TRUE)

  # Asked again: the broken reply was not stored, so the request is sent.
  good <- harnessr:::gr_call_json(cl, msgs, schema = js_schema)
  expect_true(good$ok)
  expect_identical(sent, 2L)

  # And the good reply was stored: a third call is served from the cache.
  again <- harnessr:::gr_call_json(cl, msgs, schema = js_schema)
  expect_true(again$ok)
  expect_identical(sent, 2L)
})

test_that("a cached reply that breaks the schema is asked again", {
  dir <- withr::local_tempdir()
  msgs <- list(list(role = "user", content = "Decide."))
  bad <- sub('"score":3', '"score":"three"', js_good, fixed = TRUE)
  # A plain hr_call() stores any reply, as an entry written before the check
  # existed would have been.
  old_client <- hr_cache_client(hr_mock_client(function(m, p) bad), hr_cache(dir))
  expect_true(hr_call(old_client, msgs, schema = js_schema, schema_name = "result")$ok)

  sent <- 0L
  cl <- hr_cache_client(hr_mock_client(function(m, p) { sent <<- sent + 1L; js_good }), hr_cache(dir))
  cl$.client_id <- old_client$.client_id
  out <- harnessr:::gr_call_json(cl, msgs, schema = js_schema)
  expect_true(out$ok)
  expect_identical(sent, 1L)
})

test_that("a lone surrogate in a value that breaks the schema is a problem, not an error", {
  # Half of a split emoji arrives as "\udc00". The value is repaired before it
  # is read, and the schema check has to see the repaired value too: on the raw
  # bytes it stopped with "invalid multibyte string" and took the document down.
  enum_schema <- list(type = "object",
                      properties = list(d = list(type = "string", enum = list("a"))))
  int_schema <- list(type = "object", properties = list(n = list(type = "integer")))
  for (case in list(list('{"d":"\\udc00"}', enum_schema),
                    list('{"d":"a\\udc00"}', enum_schema),
                    list('{"n":"\\udc00"}', int_schema))) {
    out <- harnessr:::json_reply(case[[1]], case[[2]])
    expect_false(out$ok)
    expect_type(out$problem, "character")
  }
  expect_true(harnessr:::json_reply('{"d":"a"}', enum_schema)$ok)

  cl <- hr_mock_client(function(messages, params)
    '{"decision":"\\udc00include","reason":"r","criterion":null,"quote":null}')
  f <- withr::local_tempfile(fileext = ".txt")
  writeLines("We randomly assigned 1,204 participants to two groups.", f)
  s <- quiet(gr_screen(f, question = "Q?", include = "Reports a randomised comparison",
                       client = cl))
  expect_identical(s$table$status, "failed")
  expect_match(s$table$error, "$.decision", fixed = TRUE)
  expect_false(grepl("multibyte", s$table$error))
})

test_that("a JSON reply in a code fence is read whatever the case of its label", {
  for (label in c("", "json", "JSON", "Json")) {
    got <- harnessr:::json_reply(paste0("```", label, "\n{\"a\":1}\n```"))
    expect_true(got$ok, info = label)
    expect_equal(got$value$a, 1, info = label)
  }
})

test_that("a reply is held to the long 64-bit integers of a schema digit for digit", {
  ask <- function(reply, enum) {
    harnessr:::gr_call_json(hr_mock_client(function(m, p) reply), "q",
                            schema = list(type = "object", properties = list(n = list(type = "integer", enum = enum))))
  }
  ids <- as_int64(c("9007199254740993", "1152921504606846976", "5"))
  for (enum in list(ids, list(as_int64("9007199254740993"), as_int64("1152921504606846976"), as_int64(5)))) {
    got <- ask("{\"n\":9007199254740993}", enum)
    expect_true(got$ok)
    expect_identical(got$value$n, "9007199254740993")
    expect_true(ask("{\"n\":1152921504606846976}", enum)$ok)
    expect_true(ask("{\"n\":5}", enum)$ok)
    # A number next to one of them, and its digits as a string, are not it.
    expect_identical(ask("{\"n\":9007199254740995}", enum)$problem,
                     "$.n: 9007199254740995 is not one of the allowed values")
    expect_false(ask("{\"n\":9007199254740992}", enum)$ok)
    expect_match(ask("{\"n\":\"9007199254740993\"}", enum)$problem, "expected integer, got the string", fixed = TRUE)
  }
  # An ordinary number is compared as before.
  expect_true(ask("{\"n\":9007199254740993}", 2^53)$ok)
})

test_that("a handler gets a schema and tools it can write as JSON, with long 64-bit integers as numbers", {
  seen <- character(0)
  cl <- hr_mock_client(function(m, p) {
    write <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE, digits = NA))
    seen <<- c(seen, write(p$schema), if (length(p$tools)) write(p$tools[[1]]$parameters))
    "{}"
  })
  limits <- function(top) list(type = "object", properties = list(n = list(minimum = as_int64(2), maximum = top)))
  schema <- limits(as_int64("9007199254740993"))
  tr <- hr_trace()
  hr_call(cl, "q", schema = schema, tools = hr_tool("t", "A tool.", schema), trace = tr)
  want <- "{\"type\":\"object\",\"properties\":{\"n\":{\"minimum\":2,\"maximum\":9007199254740993}}}"
  expect_identical(seen, c(want, want))
  # The record of the request is of the same JSON.
  expect_identical(tr$steps[[1]]$params_sent$schema_hash, digest::digest(want, "sha256", serialize = FALSE))
  # A number and its digits as text are two schemas to a cache.
  key <- function(top) {
    tr <- hr_trace()
    hr_call(cl, "q", schema = limits(top), trace = tr)
    tr$steps[[1]]$replay_key
  }
  expect_false(identical(key(as_int64("9007199254740993")), key("9007199254740993")))
  expect_identical(key(as_int64(7)), key(7))
})

test_that("a schema in the settings of an arm or a step reaches the model with long 64-bit integers as numbers", {
  schema <- list(type = "object", properties = list(n = list(type = "integer", maximum = as_int64("9007199254740993"))))
  params <- list(schema = schema, id = as_int64("9007199254740993"), k = as_int64(5))
  sent <- character()
  client <- hr_mock_client(function(messages, params) {
    sent <<- c(sent, as.character(jsonlite::toJSON(params$schema, auto_unbox = TRUE, digits = NA)))
    '{"n": 5}'
  })
  ref <- hr_reference(list(q1 = "a"), labels = "5", cluster = "a", split = "test")
  arm <- hr_arm("a", function(item, ctx) as.character(ctx$call_json("q", ctx$params$schema)$value$n), params = params)
  suppressWarnings(hr_benchmark(arm, ref, runs = 1, client = client))
  step <- hr_step("s", function(input, ctx) hr_call(client, "q", schema = ctx$step_params$schema)$text, params = params)
  step("x", list(step_params = attr(step, "resolved")))
  expect_length(sent, 2L)
  expect_match(sent, '"maximum":9007199254740993', fixed = TRUE)
  # Any other setting is read as before.
  expect_identical(arm$params[c("id", "k")], list(id = "9007199254740993", k = 5))
  expect_identical(attr(step, "resolved")[c("id", "k")], list(id = "9007199254740993", k = 5))
})
