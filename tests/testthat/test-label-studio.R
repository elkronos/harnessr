# test-label-studio.R: gr_read_label_studio() (R/doc-labels-import.R).
#
# Fields checked against Label Studio's "Label Studio JSON format of annotated
# tasks" (docs/source/includes/task_format.md on the develop branch of
# HumanSignal/label-studio, read on 2026-12-01, SHA-256
# 192f17c90de52d3065b4ff9f4ecdfceaf9db478ad48c1cc8f1695e123d91051d):
#
# - read: task `id` and `annotations`; per annotation `id`, `completed_by`
#   (a user id, null, or on import an object with `email`), `completed_at`,
#   `updated_at`, `lead_time`, `was_cancelled` and `result`; per result
#   `from_name`, `type` and `value` (`value$choices` for a choices tag,
#   `value$rating` for a rating tag).
# - present in the fixture and never read: task `data`, `project`,
#   `created_at`, `updated_at`, `drafts` and `predictions` (with `score`,
#   `model_version` and `created_ago`); annotation `ground_truth`,
#   `created_at`, `result_count`, `task` and `reviews` (an enterprise field
#   whose `created_by` holds an email); result `id`, `to_name` and
#   `parentID`.
# - differences from the development plan: the property table lists
#   `annotations.completed_at`, but the page's example annotation leaves it
#   out, so `updated_at` stands in; the example writes an annotation `id` as
#   text ("1001"), so an id is read as a whole number or as text; the page
#   also lists `drafts` and enterprise `reviews`, which the plan does not
#   name, and neither is read.
#
# fixtures/label-studio/export.json holds every field above. Task 101 has two
# annotations, one without `completed_at`, plus a draft and a prediction whose
# values differ from every annotation; task 102 has a cancelled annotation and
# a reviewed one; task 103 has only a prediction. emails.json names raters by
# an email object, by email text and by a user id.

ls_fixture <- function(name) test_path("fixtures", "label-studio", name)

ls_bytes_hold <- function(obj, text) {
  length(grepRaw(text, serialize(obj, NULL), fixed = TRUE)) > 0L
}

# An annotation as Label Studio exports it, with one result for "grade".
ls_ann <- function(choices = "pass", by = 10L, cancelled = FALSE,
                   completed_at = "2026-12-01T10:00:00Z", updated_at = NULL, lead = 3,
                   id = NULL, result = NULL) {
  if (is.null(result)) {
    result <- list(list(from_name = "grade", to_name = "text", type = "choices",
                        value = list(choices = I(choices))))
  }
  a <- list(id = id, result = result, was_cancelled = cancelled, lead_time = lead,
            completed_by = by)
  if (!is.null(completed_at)) a$completed_at <- completed_at
  if (!is.null(updated_at)) a$updated_at <- updated_at
  a
}

ls_write <- function(tasks) {
  path <- tempfile(fileext = ".json")
  txt <- if (is.character(tasks)) tasks else {
    jsonlite::toJSON(tasks, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
  }
  writeLines(txt, path, useBytes = TRUE)
  path
}

# The condition itself, without the call trace expect_error() adds, whose
# frames hold the function's local values.
ls_catch <- function(expr, class) {
  e <- tryCatch(expr, error = function(e) e)
  expect_s3_class(e, class)
  e
}

ls_task <- function(id, ...) list(id = id, data = list(text = "TASK DATA TEXT"),
                                  annotations = list(...))

test_that("the export fixture maps every documented field to the long table", {
  path <- ls_fixture("export.json")
  s <- gr_read_label_studio(path, from_name = "grade")
  expect_s3_class(s, "hr_scores")
  expect_named(s, c("item_id", "rater_id", "value", "status", "started_utc",
                    "completed_utc", "seconds", "row", "annotation_id"))
  expect_identical(s$item_id, c("101", "101", "102"))
  expect_identical(s$rater_id, c("10", "11", "11"))
  expect_identical(s$value, c("pass", "fail", "pass"))
  expect_identical(s$status, rep("submitted", 3L))
  expect_true(all(is.na(s$started_utc)))
  expect_equal(as.numeric(s$completed_utc),
               as.numeric(as.POSIXct(c("2026-12-01 10:01:30.25", "2026-12-01 10:12:00",
                                       "2026-12-01 10:42:00"), tz = "UTC")))
  expect_identical(s$seconds, c(4.288, 12.5, 30))
  # Annotations are numbered in file order across tasks; the cancelled one is
  # number 3.
  expect_identical(s$row, c(1L, 2L, 4L))
  expect_identical(s$annotation_id, c("1001", "1002", "1004"))
  expect_identical(attr(s, "dropped"), c(cancelled = 1L))
  expect_identical(attr(s, "source"), path)
  expect_identical(attr(s, "source_sha256"),
                   digest::digest(file = path, algo = "sha256"))
  expect_identical(attr(s, "from_name"), "grade")
  expect_false(attr(s, "rater_hmac"))
  expect_output(print(s), "dropped 1 (cancelled 1)", fixed = TRUE)
})

test_that("the time comes from completed_at, else from updated_at", {
  path <- ls_write(list(ls_task(1,
    ls_ann(by = 1L, completed_at = "2026-12-01T10:00:00Z", updated_at = "2026-12-02T10:00:00Z"),
    ls_ann(by = 2L, completed_at = NULL, updated_at = "2026-12-03T08:30:00Z"),
    c(ls_ann(by = 3L, completed_at = NULL, updated_at = "2026-12-04T08:30:00Z"),
      list(completed_at = NULL)),
    ls_ann(by = 4L, completed_at = NULL, updated_at = NULL))))
  on.exit(unlink(path))
  s <- gr_read_label_studio(path, "grade")
  expect_identical(format(s$completed_utc, "%Y-%m-%d %H:%M", tz = "UTC"),
                   c("2026-12-01 10:00", "2026-12-03 08:30", "2026-12-04 08:30", NA))
})

test_that("a choices tag gives its one choice and a rating tag its rating", {
  s <- gr_read_label_studio(ls_fixture("export.json"), from_name = "stars")
  expect_identical(s$value, c("4", "2", "5"))
  expect_identical(s$item_id, c("101", "101", "102"))
  path <- ls_write(list(ls_task(1, ls_ann(result = list(list(
    from_name = "stars", to_name = "text", type = "rating", value = list(rating = 3.5)))))))
  on.exit(unlink(path))
  expect_identical(gr_read_label_studio(path, "stars")$value, "3.5")
})

test_that("with a rubric, values are checked against its levels", {
  rubric <- hr_rubric("Is the answer right?")
  s <- gr_read_label_studio(ls_fixture("export.json"), "grade", rubric = rubric)
  expect_identical(attr(s, "rubric_sha256"), rubric$rubric_sha256)
  path <- ls_write(list(ls_task(5, ls_ann("pass", by = 1L), ls_ann("maybe", by = 2L))))
  on.exit(unlink(path))
  e <- expect_error(gr_read_label_studio(path, "grade", rubric = rubric),
                    class = "hr_bad_scores")
  expect_identical(e$problems$row, 2L)
  expect_identical(e$problems$value, "maybe")
  expect_match(e$problems$reason, "not a level of the rubric", fixed = TRUE)
  # Without a rubric any value is kept, as text.
  expect_identical(gr_read_label_studio(path, "grade")$value, c("pass", "maybe"))
  expect_error(gr_read_label_studio(path, "grade", rubric = c("pass", "fail")),
               class = "gr_bad_setting")
})

test_that("more than one choice, or none, is a problem listed with the others", {
  path <- ls_write(list(
    ls_task(1, ls_ann(c("pass", "fail"), by = 1L), ls_ann("pass", by = 2L)),
    ls_task(2, ls_ann(character(0), by = 1L), ls_ann("odd", by = 2L, lead = -1))))
  on.exit(unlink(path))
  e <- expect_error(gr_read_label_studio(path, "grade"), class = "hr_bad_scores")
  expect_identical(e$problems$row, c(1L, 3L, 4L))
  expect_identical(e$problems$item, c("1", "2", "2"))
  expect_identical(e$problems$value, c("pass, fail", NA, "odd"))
  expect_match(e$problems$reason[1], "2 choices are made; a score is one choice.", fixed = TRUE)
  expect_match(e$problems$reason[2], "No choice is made.", fixed = TRUE)
  expect_match(e$problems$reason[3], "`lead_time` '-1'", fixed = TRUE)
  expect_match(conditionMessage(e), "annotation 1 (task '1', rater '1')", fixed = TRUE)
})

test_that("an annotation without a result for from_name, or with two, is a problem", {
  two <- list(list(from_name = "grade", to_name = "text", type = "choices",
                   value = list(choices = I("pass"))),
              list(from_name = "grade", to_name = "text", type = "choices",
                   value = list(choices = I("fail"))))
  other <- list(list(from_name = "note", to_name = "text", type = "choices",
                     value = list(choices = I("x"))))
  path <- ls_write(list(ls_task(1, ls_ann(by = 1L, result = two),
                                ls_ann(by = 2L, result = other))))
  on.exit(unlink(path))
  e <- expect_error(gr_read_label_studio(path, "grade"), class = "hr_bad_scores")
  expect_identical(e$problems$row, 1:2)
  expect_match(e$problems$reason[1], "2 results for `from_name` \"grade\"", fixed = TRUE)
  expect_match(e$problems$reason[2], "no result for `from_name` \"grade\"", fixed = TRUE)
})

test_that("a tag other than choices or rating stops the read with a class", {
  e <- expect_error(gr_read_label_studio(ls_fixture("export.json"), from_name = "span"),
                    class = "gr_label_studio_tag")
  expect_match(conditionMessage(e), "type \"labels\"", fixed = TRUE)
  path <- ls_write(list(ls_task(1, ls_ann(result = list(list(
    from_name = "grade", to_name = "text", type = "textarea",
    value = list(text = I("free text"))))))))
  on.exit(unlink(path))
  expect_error(gr_read_label_studio(path, "grade"), class = "gr_label_studio_tag")
})

test_that("a rater named by email needs rater_key, and the email is kept nowhere", {
  path <- ls_fixture("emails.json")
  e <- ls_catch(gr_read_label_studio(path, "grade"), "gr_rater_email")
  expect_match(conditionMessage(e), "2 annotations name the rater by email", fixed = TRUE)
  for (part in c("Ana.Rater", "ana.rater", "ben.rater", "example.org", "Example.org")) {
    expect_false(grepl(part, conditionMessage(e), fixed = TRUE))
    expect_false(ls_bytes_hold(e, part))
  }

  key <- "Jefe"
  s <- gr_read_label_studio(path, "grade", rater_key = key)
  # The email is trimmed and put in lower case before the HMAC; a user id is
  # replaced as hr_scores() replaces it.
  expected <- vapply(c("ana.rater@example.org", "ben.rater@example.org", "42"),
                     function(id) digest::hmac(key, id, algo = "sha256", serialize = FALSE),
                     character(1), USE.NAMES = FALSE)
  expect_identical(s$rater_id, expected)
  expect_true(attr(s, "rater_hmac"))
  out <- capture.output(print(s))
  for (part in c("Ana.Rater", "ana.rater", "ben.rater", "example.org", "Example.org", "Jefe")) {
    expect_false(ls_bytes_hold(s, part))
    expect_false(any(grepl(part, out, fixed = TRUE)))
  }
})

test_that("the email error names the annotation and the task id as written", {
  path <- ls_write(list(ls_task("TaskA", ls_ann(by = 1L),
                                ls_ann(by = list(email = "z.person@example.org")))))
  on.exit(unlink(path))
  e <- ls_catch(gr_read_label_studio(path, "grade"), "gr_rater_email")
  expect_match(conditionMessage(e), "the first is annotation 2 (task TaskA)", fixed = TRUE)
  expect_false(ls_bytes_hold(e, "z.person"))
})

test_that("with rater_key, an error about an email rater shows only the HMAC", {
  txt <- readLines(ls_fixture("emails.json"))
  txt <- sub("\"choices\": [\"fail\"]", "\"choices\": [\"fail\", \"pass\"]", txt, fixed = TRUE)
  txt <- sub("\"choices\": [\"pass\"]}}", "\"choices\": [\"maybe\"]}}", txt, fixed = TRUE)
  path <- ls_write(paste(txt, collapse = "\n"))
  on.exit(unlink(path))
  e <- ls_catch(gr_read_label_studio(path, "grade", rater_key = "Jefe",
                                     rubric = hr_rubric("Right?")),
                "hr_bad_scores")
  expect_identical(e$problems$row, 1:3)
  expect_identical(e$problems$rater[2],
                   digest::hmac("Jefe", "ben.rater@example.org", algo = "sha256",
                                serialize = FALSE))
  for (part in c("Ana.Rater", "ana.rater", "ben.rater", "example.org", "Jefe")) {
    expect_false(ls_bytes_hold(e, part))
    expect_false(grepl(part, conditionMessage(e), fixed = TRUE))
  }
})

test_that("the task data and the emails of reviews are not kept", {
  s <- gr_read_label_studio(ls_fixture("export.json"), "grade")
  expect_false(ls_bytes_hold(s, "TASK DATA TEXT"))
  expect_false(ls_bytes_hold(s, "reviewer.person"))
  expect_false(ls_bytes_hold(s, "Rita"))
})

test_that("cancelled annotations are dropped and counted, or kept on request", {
  path <- ls_fixture("export.json")
  s <- gr_read_label_studio(path, "grade")
  expect_false("1003" %in% s$annotation_id)
  expect_identical(attr(s, "dropped"), c(cancelled = 1L))
  k <- gr_read_label_studio(path, "grade", keep_cancelled = TRUE)
  expect_identical(k$annotation_id, c("1001", "1002", "1003", "1004"))
  expect_identical(k$status, c("submitted", "submitted", "cancelled", "submitted"))
  expect_identical(k$value[3], "fail")
  expect_identical(k$row, 1:4)
  expect_length(attr(k, "dropped"), 0L)
  # A cancelled annotation is not checked unless it is kept.
  bad <- ls_write(list(ls_task(1, ls_ann(c("a", "b"), cancelled = TRUE, by = NULL),
                               ls_ann("pass", by = 2L))))
  on.exit(unlink(bad))
  expect_identical(gr_read_label_studio(bad, "grade")$row, 2L)
  e <- expect_error(gr_read_label_studio(bad, "grade", keep_cancelled = TRUE),
                    class = "hr_bad_scores")
  expect_identical(e$problems$row, 1L)
})

test_that("predictions and drafts never become scores", {
  path <- ls_fixture("export.json")
  for (from in c("grade", "stars")) {
    for (kc in c(FALSE, TRUE)) {
      s <- gr_read_label_studio(path, from, keep_cancelled = kc)
      expect_false(any(s$value %in% c("modelguess", "draftlevel", "1")))
      expect_false("103" %in% s$item_id)
      expect_false("12" %in% s$rater_id)
      expect_false(ls_bytes_hold(s, "modelguess"))
      expect_false(ls_bytes_hold(s, "draftlevel"))
    }
  }
  # A from_name found only in predictions is not found at all.
  only <- ls_write(paste0('[{"id": 1, "annotations": [], "predictions": [{"result": [',
                          '{"from_name": "grade", "type": "choices",',
                          ' "value": {"choices": ["pass"]}}]}]}]'))
  on.exit(unlink(only))
  expect_identical(nrow(gr_read_label_studio(only, "grade")), 0L)
})

test_that("a null completed_by is a problem row", {
  path <- ls_write(list(ls_task(7, ls_ann("pass", by = NULL), ls_ann("fail", by = 3L))))
  on.exit(unlink(path))
  e <- expect_error(gr_read_label_studio(path, "grade"), class = "hr_bad_scores")
  expect_identical(e$problems$row, 1L)
  expect_identical(e$problems$item, "7")
  expect_true(is.na(e$problems$rater))
  expect_match(e$problems$reason, "`completed_by` is null", fixed = TRUE)
})

test_that("a rater scoring one task twice is an error that names both rows", {
  path <- ls_write(list(ls_task(1, ls_ann("pass", by = 1L), ls_ann("fail", by = 2L)),
                        ls_task(2, ls_ann("pass", by = 1L), ls_ann("fail", by = 1L))))
  on.exit(unlink(path))
  e <- expect_error(gr_read_label_studio(path, "grade"), class = "hr_bad_scores")
  expect_identical(e$problems$row, 4L)
  expect_match(e$problems$reason, "Keep one annotation per rater for each task.", fixed = TRUE)
  expect_false(grepl("duplicates", e$problems$reason, fixed = TRUE))
})

test_that("a duplicate names the first score by its annotation in the export", {
  # Annotation 1 is a problem and is not handed to hr_scores(), so its rows
  # and the export's annotations are counted differently.
  path <- ls_write(list(ls_task(1, ls_ann("pass", by = NULL), ls_ann("pass", by = 5L)),
                        ls_task(2, ls_ann("pass", by = 7L), ls_ann("fail", by = 7L))))
  on.exit(unlink(path))
  e <- ls_catch(gr_read_label_studio(path, "grade"), "hr_bad_scores")
  expect_identical(e$problems$row, c(1L, 4L))
  expect_match(e$problems$reason[2], "the first is annotation 3.", fixed = TRUE)
  expect_false(grepl("at row", e$problems$reason[2], fixed = TRUE))
  expect_match(conditionMessage(e), "annotation 4 (task '2', rater '7'): item '2'",
               fixed = TRUE)
})

test_that("a skipped task is dropped and counted even when cancelled ones are kept", {
  # Label Studio writes a skip as a cancelled annotation with an empty result.
  skip <- ls_ann(cancelled = TRUE, by = 9L, result = list())
  none <- ls_ann(character(0), cancelled = TRUE, by = 8L)
  path <- ls_write(list(ls_task(1, ls_ann("pass", by = 5L), skip),
                        ls_task(2, ls_ann("fail", cancelled = TRUE, by = 5L), none)))
  on.exit(unlink(path))
  s <- gr_read_label_studio(path, "grade")
  expect_identical(s$row, 1L)
  expect_identical(attr(s, "dropped"), c(cancelled = 3L))
  k <- gr_read_label_studio(path, "grade", keep_cancelled = TRUE, rater_key = "k")
  expect_identical(k$row, c(1L, 3L))
  expect_identical(k$status, c("submitted", "cancelled"))
  expect_identical(k$value, c("pass", "fail"))
  expect_identical(attr(k, "dropped"), c(cancelled = 2L))
  # A submitted annotation with no result is still a problem.
  bad <- ls_write(list(ls_task(1, ls_ann(by = 5L, result = list()), skip)))
  on.exit(unlink(bad), add = TRUE)
  e <- ls_catch(gr_read_label_studio(bad, "grade", keep_cancelled = TRUE), "hr_bad_scores")
  expect_identical(e$problems$row, 1L)
  expect_identical(e$dropped, c(cancelled = 1L))
})

test_that("unknown shapes stop the read with a class", {
  shape <- function(txt) {
    path <- ls_write(txt)
    on.exit(unlink(path))
    expect_error(gr_read_label_studio(path, "grade"), class = "gr_label_studio_shape")
  }
  shape('{"id": 1, "annotations": []}')
  shape('[{"id": 1, "annotations": [], ')
  shape("")
  shape('[1, 2]')
  shape('[{"annotations": []}]')
  shape('[{"id": 1.5, "annotations": []}]')
  shape('[{"id": 1, "annotations": {"a": 1}}]')
  shape('[{"id": 1, "annotations": [{"completed_by": "ana", "result": []}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": {"id": 3}, "result": []}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": true, "result": []}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": 1, "was_cancelled": "no", "result": []}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": 1, "lead_time": "4", "result": []}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": 1, "completed_at": 5, "result": []}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": 1, "result": {"a": 1}}]}]')
  shape('[{"id": 1, "annotations": [{"completed_by": 1, "result": [{"type": "choices"}]}]}]')
  shape(paste0('[{"id": 1, "annotations": [{"completed_by": 1, "result": [',
               '{"from_name": "grade", "value": {"choices": ["a"]}}]}]}]'))
  shape(paste0('[{"id": 1, "annotations": [{"completed_by": 1, "result": [',
               '{"from_name": "grade", "type": "choices", "value": {"choices": "a"}}]}]}]'))
  shape(paste0('[{"id": 1, "annotations": [{"completed_by": 1, "result": [',
               '{"from_name": "grade", "type": "rating", "value": {"rating": "high"}}]}]}]'))
  # The parser's message is not passed on, so an email in a broken file is
  # not shown.
  path <- ls_write('[{"id": 1, "annotations": [{"completed_by": {"email": "x.y@example.org"},,')
  on.exit(unlink(path))
  e <- ls_catch(gr_read_label_studio(path, "grade"), "gr_label_studio_shape")
  expect_false(grepl("example.org", conditionMessage(e), fixed = TRUE))
  expect_false(ls_bytes_hold(e, "example.org"))
})

test_that("a file that is not UTF-8 is refused", {
  path <- tempfile(fileext = ".json")
  on.exit(unlink(path))
  writeBin(c(charToRaw('[{"id": 1, "data": {"t": "'), as.raw(0xE9), charToRaw('"}}]')), path)
  expect_error(gr_read_label_studio(path, "grade"), class = "gr_label_studio_shape")
})

test_that("a from_name no result has is refused with the names found", {
  e <- expect_error(gr_read_label_studio(ls_fixture("export.json"), "grades"),
                    class = "gr_bad_setting")
  expect_match(conditionMessage(e), "\"grade\", \"stars\", \"span\"", fixed = TRUE)
})

test_that("arguments of the wrong form are refused", {
  path <- ls_fixture("export.json")
  expect_error(gr_read_label_studio(c(path, path), "grade"), class = "gr_bad_setting")
  expect_error(gr_read_label_studio(tempfile(), "grade"), class = "gr_bad_setting")
  expect_error(gr_read_label_studio(path, ""), class = "gr_bad_setting")
  expect_error(gr_read_label_studio(path, c("grade", "stars")), class = "gr_bad_setting")
  expect_error(gr_read_label_studio(path, "grade", keep_cancelled = NA),
               class = "gr_bad_setting")
  expect_error(gr_read_label_studio(path, "grade", rater_key = ""), class = "gr_bad_setting")
  e <- expect_error(gr_read_label_studio(path, "grade", rater_key = c("a", "b")),
                    class = "gr_bad_setting")
  expect_null(conditionCall(e))
})

test_that("an empty export gives an empty table", {
  path <- ls_write("[]")
  on.exit(unlink(path))
  s <- gr_read_label_studio(path, "grade")
  expect_identical(nrow(s), 0L)
  expect_identical(attr(s, "source_sha256"), digest::digest(file = path, algo = "sha256"))
})

test_that("a rater's id and the key are hashed the same in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::ls_hmac(bare, harnessr:::ls_key(bare)))
  expect_identical(got, digest::hmac(charToRaw(bare), charToRaw(bare), algo = "sha256", serialize = FALSE))
})

test_that("ids above 2^53 stay apart", {
  one <- function(id, by, choice) {
    sprintf(paste0("{\"id\": %s, \"annotations\": [{\"id\": %s, \"completed_by\": %s, \"lead_time\": 6.5, ",
                   "\"result\": [{\"from_name\": \"grade\", \"type\": \"choices\", ",
                   "\"value\": {\"choices\": [\"%s\"]}}]}]}"), id, id, by, choice)
  }
  path <- tempfile(fileext = ".json")
  on.exit(unlink(path, expand = FALSE))
  ids <- c("9007199254740993", "9007199254740992", "12")
  writeLines(paste0("[", paste(one(ids, c("10", "10", "9007199254740993"), c("pass", "fail", "pass")),
                               collapse = ", "), "]"), path)
  s <- gr_read_label_studio(path, "grade")
  expect_setequal(s$item_id, ids)
  expect_identical(s$value[match(ids, s$item_id)], c("pass", "fail", "pass"))
  expect_identical(s$rater_id[match(ids, s$item_id)], c("10", "10", "9007199254740993"))
})
