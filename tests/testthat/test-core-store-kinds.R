# test-core-store-kinds.R: kinds of object added to the run store with
# hr_register_store_kind(): put and read back, the side check, the hash
# check, and the registrations that are refused.

kinds_store <- function(holds = "runs", mask = FALSE, env = parent.frame()) {
  dir <- withr::local_tempdir("kinds", .local_envir = env)
  hr_store(file.path(dir, "s"), holds = holds, mask = mask)
}

# Registers a kind for the rest of the calling test and removes it after.
local_store_kind <- function(..., env = parent.frame()) {
  name <- hr_register_store_kind(...)
  withr::defer(hr_unregister_store_kind(name), envir = env)
  name
}

tally <- function(words = c("revenue", "costs"), n = c(3L, 1L)) {
  structure(list(rows = data.frame(word = words, n = n, stringsAsFactors = FALSE),
                 note = "not stored"),
            class = "test_tally")
}

tally_kind <- function(side = "runs", env = parent.frame()) {
  local_store_kind("test_tally", to_record = function(x) x$rows,
                   from_record = function(rows) structure(list(rows = rows),
                                                          class = "test_tally"),
                   side = side, name = "test_tally", env = env)
}

test_that("a registered kind is put, listed and read back from its rows", {
  tally_kind()
  s <- kinds_store()
  x <- tally()
  uid <- hr_store_put(s, x, name = "words")
  expect_match(uid, "^[0-9a-f]{64}$")
  expect_true(file.exists(file.path(s$path, "objects", "test_tally", paste0(uid, ".json"))))
  expect_identical(hr_store_put(s, x, name = "words"), uid)
  back <- hr_store_get(s, uid)
  expect_identical(back, structure(list(rows = x$rows), class = "test_tally"))
  objs <- hr_store_objects(s)
  expect_identical(objs$kind, "test_tally")
  expect_identical(objs$name, "words")
  expect_identical(hr_store_objects(s, kind = "test_tally")$uid, uid)
  # Only the rows are written: the rest of the object is not in the file.
  txt <- readLines(file.path(s$path, "objects", "test_tally", paste0(uid, ".json")))
  expect_false(any(grepl("not stored", txt, fixed = TRUE)))
})

test_that("without from_record the rows come back as they were put", {
  local_store_kind("test_rows", to_record = function(x) unclass(x)$rows, name = "test_rows")
  s <- kinds_store()
  rows <- data.frame(a = c(1.5, NA), b = c("x", NA), stringsAsFactors = FALSE)
  attr(rows, "made_by") <- "a test"
  uid <- hr_store_put(s, structure(list(rows = rows), class = "test_rows"))
  expect_identical(hr_store_get(s, uid), rows)
})

test_that("a registered kind keeps to its side", {
  tally_kind(side = "heldout")
  runs <- kinds_store()
  held <- kinds_store("heldout")
  expect_error(hr_store_put(runs, tally()), class = "hr_store_wrong_side")
  expect_length(list.files(runs$path, recursive = TRUE), 1L)
  uid <- hr_store_put(held, tally())
  expect_s3_class(hr_store_get(held, uid), "test_tally")
  # A file copied by hand into the other side is refused on the way out too.
  dir.create(file.path(runs$path, "objects", "test_tally"), recursive = TRUE)
  file.copy(file.path(held$path, "objects", "test_tally", paste0(uid, ".json")),
            file.path(runs$path, "objects", "test_tally"))
  expect_error(hr_store_get(runs, uid), class = "hr_store_wrong_side")
  expect_error(hr_store_objects(runs), class = "hr_store_wrong_side")
})

test_that("`test` decides which objects of the class are of the kind", {
  local_store_kind("test_marked", to_record = function(x) data.frame(a = unclass(x)$a),
                   name = "test_marked", test = function(x) identical(attr(x, "marked"), TRUE))
  s <- kinds_store()
  marked <- structure(list(a = 1:2), class = "test_marked", marked = TRUE)
  uid <- hr_store_put(s, marked)
  expect_identical(hr_store_get(s, uid), data.frame(a = 1:2))
  expect_error(hr_store_put(s, structure(list(a = 1:2), class = "test_marked")),
               class = "hr_store_unknown_kind")
  # A test that fails is a no, not an error from inside the store.
  local_store_kind("test_odd", to_record = function(x) data.frame(), name = "test_odd",
                   test = function(x) stop("no"))
  expect_error(hr_store_put(s, structure(list(), class = "test_odd")),
               class = "hr_store_unknown_kind")
})

test_that("the store's own kinds are matched before registered ones", {
  local_store_kind("test_extra", to_record = function(x) as.data.frame(x),
                   side = "heldout", name = "test_extra")
  held <- kinds_store("heldout")
  scores <- hr_scores(data.frame(item_id = c("a", "b"), rater_id = "r1",
                                 value = c("pass", "fail")))
  class(scores) <- c("hr_scores", "test_extra", "data.frame")
  uid <- hr_store_put(held, scores)
  expect_identical(hr_store_objects(held)$kind, "scores")
  expect_identical(hr_store_get(held, uid), scores)
})

test_that("registering a name or a class twice is refused", {
  tally_kind()
  before <- harnessr:::hr_state$store_kinds
  expect_error(hr_register_store_kind("test_other", to_record = function(x) data.frame(),
                                      name = "test_tally"),
               class = "hr_store_kind_exists")
  expect_error(hr_register_store_kind("test_tally", to_record = function(x) data.frame(),
                                      name = "test_tally_again"),
               class = "hr_store_kind_exists")
  expect_identical(harnessr:::hr_state$store_kinds, before)
})

test_that("a store's own kind cannot be replaced", {
  before <- harnessr:::hr_state$store_kinds
  expect_error(hr_register_store_kind("test_ref", to_record = function(x) data.frame(),
                                      side = "heldout", name = "reference"),
               class = "hr_store_kind_exists")
  expect_error(hr_register_store_kind("hr_reference", to_record = function(x) data.frame(),
                                      side = "heldout", name = "test_ref"),
               class = "hr_store_kind_exists")
  expect_error(hr_register_store_kind("gr_trace", to_record = function(x) data.frame(),
                                      name = "test_trace"),
               class = "hr_store_kind_exists")
  expect_error(hr_register_store_kind("test_bench", to_record = function(x) data.frame(),
                                      name = "bench"),
               class = "hr_store_kind_exists")
  expect_identical(harnessr:::hr_state$store_kinds, before)
  # The reference still goes where it went.
  held <- kinds_store("heldout")
  ref <- hr_reference(items = list(q1 = "France"), labels = "Paris", cluster = "a")
  uid <- hr_store_put(held, ref)
  expect_identical(hr_store_objects(held)$kind, "reference")
})

test_that("bad settings are refused", {
  f <- function(x) data.frame()
  expect_error(hr_register_store_kind(c("a", "b"), f, name = "test_x"), class = "gr_bad_setting")
  expect_error(hr_register_store_kind(NA_character_, f, name = "test_x"),
               class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", "f", name = "test_x"), class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", f, from_record = 1, name = "test_x"),
               class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", f, test = TRUE, name = "test_x"),
               class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", f), class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", f, name = "Test-X"), class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", f, name = "../x"), class = "gr_bad_setting")
  expect_error(hr_register_store_kind("test_x", f, side = "both", name = "test_x"))
  expect_null(harnessr:::hr_state$store_kinds[["test_x"]])
})

test_that("rows that are no table, or hold a function, are refused and nothing is written", {
  local_store_kind("test_bad", to_record = function(x) unclass(x), name = "test_bad")
  s <- kinds_store()
  expect_error(hr_store_put(s, structure(list(a = 1), class = "test_bad")),
               class = "hr_store_bad_record")
  local_store_kind("test_fn", to_record = function(x) {
    d <- data.frame(a = 1)
    attr(d, "fn") <- function() 1
    d
  }, name = "test_fn")
  expect_error(hr_store_put(s, structure(list(), class = "test_fn")),
               class = "hr_store_unsupported")
  expect_length(list.files(file.path(s$path, "objects"), recursive = TRUE), 0L)
})

test_that("a changed byte in a registered kind's file is hr_store_corrupt", {
  tally_kind()
  s <- kinds_store()
  uid <- hr_store_put(s, tally())
  path <- file.path(s$path, "objects", "test_tally", paste0(uid, ".json"))
  txt <- rawToChar(readBin(path, "raw", file.size(path)))
  writeBin(charToRaw(sub("revenue", "Revenue", txt, fixed = TRUE)), path)
  expect_error(hr_store_get(s, uid), class = "hr_store_corrupt")
  expect_error(hr_store_objects(s), class = "hr_store_corrupt")
})

test_that("a masked store refuses rows that hold a key", {
  tally_kind()
  s <- kinds_store(mask = TRUE)
  key <- paste0("sk-", strrep("a1B2", 10))
  expect_error(hr_store_put(s, tally(words = c(key, "costs"))), class = "hr_store_unmaskable")
  uid <- hr_store_put(s, tally())
  expect_identical(hr_store_get(s, uid)$rows, tally()$rows)
})

test_that("an unknown object names the registered kinds", {
  tally_kind()
  s <- kinds_store()
  expect_error(hr_store_put(s, list(1)), "registered kinds .*test_tally",
               class = "hr_store_unknown_kind")
})

test_that("a kind not registered in this session points at the package that adds it", {
  tally_kind()
  s <- kinds_store()
  uid <- hr_store_put(s, tally())
  rub <- hr_rubric("Is the answer right?",
                   anchors = c(pass = "Gives the figure.", fail = "Gives another figure."))
  rub_uid <- hr_store_put(s, rub)
  # As when the package that registered the kind is not loaded.
  hr_unregister_store_kind("test_tally")
  msg <- "load that package.*update harnessr"
  expect_error(hr_store_get(s, uid), msg, class = "hr_store_unknown_kind")
  expect_error(hr_store_objects(s), msg, class = "hr_store_unknown_kind")
  # The kinds you name are still listed and read.
  expect_identical(hr_store_objects(s, kind = "rubric")$uid, rub_uid)
  expect_s3_class(hr_store_get(s, rub_uid), "hr_rubric")
  # Registered again, the object reads back.
  tally_kind()
  expect_identical(hr_store_get(s, uid), structure(list(rows = tally()$rows),
                                                   class = "test_tally"))
  expect_setequal(hr_store_objects(s)$kind, c("rubric", "test_tally"))
})

test_that("a package that registers in .onLoad() and removes in .onUnload() loads again", {
  # The pair a package's zzz.R holds, as the help shows it.
  on_load <- function() {
    hr_register_store_kind("test_tally", to_record = function(x) x$rows,
                           side = "runs", name = "test_tally")
  }
  on_unload <- function() hr_unregister_store_kind("test_tally")
  withr::defer(hr_unregister_store_kind("test_tally"))
  on_load()
  s <- kinds_store()
  uid <- hr_store_put(s, tally())
  expect_true(on_unload())
  expect_null(harnessr:::hr_state$store_kinds[["test_tally"]])
  # A second unload finds nothing to remove and is no error.
  expect_false(hr_unregister_store_kind("test_tally"))
  expect_identical(on_load(), "test_tally")
  expect_identical(hr_store_get(s, uid), tally()$rows)
  # Without the unload, the second load is refused, as the help says.
  expect_error(on_load(), class = "hr_store_kind_exists")
})

test_that("the store's own kinds cannot be removed", {
  before <- harnessr:::hr_state$store_kinds
  expect_error(hr_unregister_store_kind("reference"), class = "hr_store_kind_exists")
  expect_error(hr_unregister_store_kind("run"), class = "hr_store_kind_exists")
  expect_error(hr_unregister_store_kind(c("a", "b")), class = "gr_bad_setting")
  expect_error(hr_unregister_store_kind(NA_character_), class = "gr_bad_setting")
  expect_identical(harnessr:::hr_state$store_kinds, before)
  held <- kinds_store("heldout")
  ref <- hr_reference(items = list(q1 = "France"), labels = "Paris", cluster = "a")
  uid <- hr_store_put(held, ref)
  expect_identical(hr_store_objects(held)$uid, uid)
})
