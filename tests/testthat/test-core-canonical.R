# test-core-canonical.R: the canonical JSON writer, SHA-256 over it, the file
# envelope and the plain-data reader (R/core-util-canonical.R).
#
# The canonical text and SHA-256 of each vector below are literals. The hashes
# were computed apart from harnessr, with `printf '%s' '<text>' | sha256sum`
# on the canonical text. vignette("sharing") lists the same vectors under "Test
# vectors", and a test below checks the two lists agree. Non-ASCII characters
# are written as \u escapes so this file stays ASCII.

canonical_vectors <- list(
  list(name = "nested objects",
       input = 'list(b = list(z = TRUE, y = list(1L, "two")), a = "x")',
       json = '{"a":"x","b":{"y":[1,"two"],"z":true}}',
       sha256 = "2f9f93ece8a24b44224a0c7a4bc55a52b17c6f9469d44051fc2e4b7c5bf0f364"),
  list(name = "one-element arrays",
       input = 'list(tags = I("only"), ids = I(7L), none = character(0), scalar = "only")',
       json = '{"ids":[7],"none":[],"scalar":"only","tags":["only"]}',
       sha256 = "e41a830c6f955e535d8021d30aa533013aef0ba5a847325271489efe258502e4"),
  list(name = "integers",
       input = "list(count = 42L, neg = -7L, whole = 3, zero = -0, big = 2^53)",
       json = '{"big":9007199254740992,"count":42,"neg":-7,"whole":3,"zero":0}',
       sha256 = "4722b928eb89c377055a75d02d098584a2ffa5b735bebd3ec52eb94515d4e3f9"),
  list(name = "non-integer numbers",
       input = "list(p = 0.1, third = 1/3, small = 1e-7, mean = 2.5, large = 1e15)",
       json = '{"large":1e+15,"mean":2.5,"p":0.1,"small":1e-07,"third":0.3333333333333333}',
       sha256 = "c7e572cd9cb67b1e812a32f6d0ca1135b031e9b477aa85f2828380e47001d931"),
  list(name = "non-ASCII and escaped characters",
       input = paste0('list(text = "caf\u00e9 \u65e5\u672c", quote = "say \\"hi\\" \\\\ /", ',
                      'ctl = "tab\\there\\r\\nline\\u0001")'),
       json = paste0('{"ctl":"tab\\there\\nline\\u0001","quote":"say \\"hi\\" \\\\ /",',
                     '"text":"caf\u00e9 \u65e5\u672c"}'),
       sha256 = "ed70aa8f526b44eb9c6a5777bff14b157341b21c74d42d7e68f58da0a8b85116"),
  list(name = "a slash after <",
       input = 'list(tag = "<b>x</b>", end = "a / b <br/>")',
       json = '{"end":"a / b <br/>","tag":"<b>x<\\/b>"}',
       sha256 = "3893fe72e141ed58a44d872c4d7bc4e86d55be5d2653a3dab8b168cb1d180e5b"),
  list(name = "key order",
       input = 'list(b = 1L, a = 2L, B = 3L, "\u00e9" = 4L, Z = 5L, "a b" = 6L)',
       json = '{"B":3,"Z":5,"a":2,"a b":6,"b":1,"\u00e9":4}',
       sha256 = "c3ea39e19a92cc01c94c5ed1bf004ee41c38cb4878225082d5c87988364e19e7"),
  list(name = "missing values and empty containers",
       input = "list(missing = NA, none = NULL, empty = list(), obj = setNames(list(), character(0)))",
       json = '{"empty":[],"missing":null,"none":null,"obj":{}}',
       sha256 = "c1aacb504100f4547f348a663b1908dd8736f1464c4c4e2a9da52d8e220d6682"),
  list(name = "whole numbers by value",
       input = paste0("list(int = 7L, dbl = 7, max_int = 2147483647L, ",
                      "e15 = 1000000000000000, e15_plus_1 = 1000000000000001)"),
       json = '{"dbl":7,"e15":1e+15,"e15_plus_1":1000000000000001,"int":7,"max_int":2147483647}',
       sha256 = "9878408c5aa86562a27ec9c63c5e0fac2172466e9ccb731478e2e24c685763a9")
)

# encoding = "UTF-8", so the non-ASCII text in an input stays as it is in a
# session whose locale is not UTF-8. A non-ASCII argument name is the
# exception: R makes it a symbol in the session's encoding, so in the C locale
# "\u00e9" = 4L names the element "<U+00E9>". Such an input is built only in a
# UTF-8 session (NULL elsewhere); the key order test below builds the same
# value with [[<- in every locale.
vector_input <- function(v) {
  if (!isTRUE(l10n_info()[["UTF-8"]]) && grepl('"[^"]*[^ -~][^"]*" =', v$input)) return(NULL)
  eval(parse(text = v$input, keep.source = FALSE, encoding = "UTF-8"), globalenv())
}

test_that("each vector has its literal canonical text and SHA-256", {
  for (v in canonical_vectors) {
    expect_identical(harnessr:::sha256_hex(v$json), v$sha256, label = v$name)
    x <- vector_input(v)
    if (is.null(x)) next
    expect_identical(harnessr:::canonical_json(x), v$json, label = v$name)
    expect_identical(harnessr:::canonical_sha256(x), v$sha256, label = v$name)
    expect_identical(harnessr:::sha256_hex(charToRaw(enc2utf8(v$json))), v$sha256,
                     label = v$name)
  }
})

test_that("key order in the input does not change the output, at any depth", {
  a <- list(id = "r1", body = list(scale = list(lo = 1L, hi = 5L), name = "q"), tags = I("x"))
  b <- list(tags = I("x"), body = list(name = "q", scale = list(hi = 5L, lo = 1L)), id = "r1")
  expect_identical(harnessr:::canonical_json(a), harnessr:::canonical_json(b))
  expect_identical(harnessr:::canonical_json(a),
                   '{"body":{"name":"q","scale":{"hi":5,"lo":1}},"id":"r1","tags":["x"]}')
  # Array order is kept: an array is a sequence.
  expect_false(identical(harnessr:::canonical_json(list(1L, 2L)),
                         harnessr:::canonical_json(list(2L, 1L))))
})

test_that("keys sort by UTF-8 bytes whatever the session's collation", {
  x <- list(b = 1L, a = 2L, B = 3L, Z = 5L, "a b" = 6L)
  x[["\u00e9"]] <- 4L
  want <- '{"B":3,"Z":5,"a":2,"a b":6,"b":1,"\u00e9":4}'
  expect_identical(harnessr:::canonical_json(x), want)
  old <- Sys.getlocale("LC_COLLATE")
  on.exit(Sys.setlocale("LC_COLLATE", old), add = TRUE)
  for (loc in c("C", "en_US.UTF-8", "C.UTF-8")) {
    if (!nzchar(suppressWarnings(Sys.setlocale("LC_COLLATE", loc)))) next
    expect_identical(harnessr:::canonical_json(x), want, label = loc)
  }
})

test_that("whitespace in JSON input does not change the output", {
  spaced <- '{\n  "b" : { "z" : true ,\t"y" : [ 1 , "two" ] } ,\r\n  "a" : "x"\n}\n'
  x <- jsonlite::parse_json(spaced, simplifyVector = FALSE)
  expect_identical(harnessr:::canonical_json(x), canonical_vectors[[1]]$json)
})

test_that("canonical text read back as plain data gives the same text", {
  for (v in canonical_vectors) {
    back <- jsonlite::parse_json(v$json, simplifyVector = FALSE)
    expect_identical(harnessr:::canonical_json(back), v$json, label = v$name)
  }
})

test_that("strings are UTF-8 with LF line ends, whatever their declared encoding", {
  latin <- "caf\xe9"
  Encoding(latin) <- "latin1"
  expect_identical(harnessr:::canonical_json(latin), "\"caf\u00e9\"")
  expect_identical(harnessr:::canonical_json("caf\u00e9"), "\"caf\u00e9\"")
  expect_identical(harnessr:::canonical_json("a\r\nb\rc\nd"), '"a\\nb\\rc\\nd"')
  # The other control characters are \u00XX with lowercase hex; DEL, `/` and
  # U+2028 are written as they are.
  expect_identical(harnessr:::canonical_json(intToUtf8(c(8, 12, 31, 127, 47, 0x2028))),
                   paste0('"\\b\\f\\u001f', intToUtf8(c(127, 47, 0x2028)), '"'))
  # Keys get the same treatment.
  expect_identical(harnessr:::canonical_json(stats::setNames(list(1L), "a\r\nb")),
                   '{"a\\nb":1}')
})

test_that("numbers are written as as_json() writes them", {
  x <- c(0.1, 1/3, 2/3, 1e-300, 123456.789, 1234567890123456, 1e21, 5e-324, -2.5)
  for (v in x) {
    expect_identical(harnessr:::canonical_json(v),
                     as.character(as_json(v, pretty = FALSE)), label = format(v, digits = 17))
    expect_identical(jsonlite::parse_json(harnessr:::canonical_json(v)), v)
  }
  expect_identical(harnessr:::canonical_json(3), "3")
  expect_identical(harnessr:::canonical_json(3L), "3")
  expect_identical(harnessr:::canonical_json(-0), "0")
  expect_identical(harnessr:::canonical_json(c(1, NA)), "[1,null]")
  expect_identical(harnessr:::canonical_json(c(TRUE, NA, FALSE)), "[true,null,false]")
  expect_identical(harnessr:::canonical_json(NA_character_), "null")
})

test_that("a whole number is written by its value, as another language writes it", {
  # A writer in another language writes these as integers; R reads them as
  # doubles. The canonical text and its SHA-256 are the same either way.
  txt <- '{"dbl":7,"e15":1000000000000000,"e15_plus_1":1000000000000001,"int":7,"max_int":2147483647}'
  v <- canonical_vectors[[9]]
  expect_identical(harnessr:::canonical_json(harnessr:::read_plain_json(txt)), v$json)
  expect_identical(harnessr:::canonical_sha256(harnessr:::read_plain_json(txt)), v$sha256)
  # A file whose SHA-256 a writer computed over that canonical text is read.
  h <- harnessr:::sha256_hex('{"format":"f","hr_schema_version":1,"n":1e+15}')
  env <- sprintf('{"format":"f","hr_schema_version":1,"harnessr":"1","n":1000000000000000,"s":"%s"}', h)
  expect_identical(harnessr:::envelope_read(env, "f", 1L, known = "n", sha256_field = "s")$n, 1e15)
})

test_that("values with no canonical form are refused with a class", {
  bad <- list(
    fun = list(f = function() 1),
    env = list(e = new.env()),
    factor = list(a = factor("a")),
    date = list(d = as.Date("2026-01-01")),
    frame = data.frame(a = 1),
    named_atomic = c(a = 1),
    part_named = list(1, a = 2),
    duplicate = list(a = 1, a = 2),
    inf = list(Inf),
    nan = NaN,
    complex = 1i,
    raw = as.raw(1),
    bytes = list(s = "\xff"),
    declared_bytes = list(s = `Encoding<-`("caf\xe9", "bytes")),
    # Attributes other than names would be dropped without notice.
    matrix = matrix(1:4, 2),
    array = list(a = array(1)),
    attr_atomic = structure(1, foo = "bar"),
    attr_list = structure(list(a = 1), foo = "bar")
  )
  for (n in names(bad)) {
    expect_error(harnessr:::canonical_json(bad[[n]]), class = "hr_canonical_unsupported",
                 label = n)
  }
  deep <- 1L
  for (i in 1:150) deep <- list(deep)
  expect_error(harnessr:::canonical_json(deep), class = "hr_canonical_unsupported")
})

# ---------------------------------------------------------------------------
# The envelope and the plain-data reader.
# ---------------------------------------------------------------------------

test_body <- function() {
  list(name = "clarity", levels = I(c("low", "high")), weight = 0.5,
       extra = list(note = "kept"))
}

test_that("an envelope is written as canonical JSON and read back", {
  f <- withr::local_tempfile(fileext = ".json")
  harnessr:::envelope_write(f, "harnessr-test", 1L, test_body())
  bytes <- readBin(f, "raw", file.size(f))
  txt <- rawToChar(bytes)
  Encoding(txt) <- "UTF-8"
  expect_true(endsWith(txt, "}\n"))
  env <- harnessr:::envelope_read(f, "harnessr-test", 1L, known = c("name", "levels", "weight"))
  expect_identical(env$format, "harnessr-test")
  expect_identical(env$hr_schema_version, 1L)
  expect_identical(env$harnessr, as.character(utils::packageVersion("harnessr")))
  expect_identical(env$extra, list(note = "kept"))
  expect_identical(paste0(harnessr:::canonical_json(env), "\n"), txt)
  # Written, read and written again: the same bytes.
  g <- withr::local_tempfile(fileext = ".json")
  body <- env[setdiff(names(env), c("format", "hr_schema_version", "harnessr"))]
  harnessr:::envelope_write(g, "harnessr-test", 1L, body)
  expect_identical(readBin(g, "raw", file.size(g)), bytes)
  # No temporary file is left beside it.
  expect_identical(list.files(dirname(f), pattern = "^\\.tmp-"), character(0))
})

test_that("an envelope body cannot set the envelope's own fields", {
  expect_error(harnessr:::envelope_make("harnessr-test", 1L, list(format = "x")),
               class = "hr_canonical_unsupported")
  expect_error(harnessr:::envelope_make("harnessr-test", 1L, list(1)),
               class = "hr_canonical_unsupported")
})

test_that("a newer hr_schema_version is refused with hr_file_newer", {
  txt <- harnessr:::canonical_json(list(format = "harnessr-test", hr_schema_version = 3L,
                                        harnessr = "9.9.9", name = "x"))
  err <- expect_error(harnessr:::envelope_read(txt, "harnessr-test", 2L, known = "name"),
                      class = "hr_file_newer")
  expect_s3_class(err, "hr_file_error")
  expect_identical(err$found, 3L)
  expect_identical(err$known, 2L)
  # The same version and an older one are read.
  expect_identical(harnessr:::envelope_read(txt, "harnessr-test", 3L, known = "name")$name, "x")
  expect_identical(harnessr:::envelope_read(txt, "harnessr-test", 4L, known = "name")$name, "x")
})

test_that("an object that holds one key twice is refused at any depth", {
  dup_version <- '{"format":"f","hr_schema_version":1,"hr_schema_version":9,"harnessr":"0.7.0"}'
  err <- expect_error(harnessr:::envelope_read(dup_version, "f", 1L), class = "hr_file_invalid")
  expect_s3_class(err, "hr_file_error")
  expect_error(harnessr:::envelope_read('{"format":"f","format":"g","hr_schema_version":1,"harnessr":"1"}',
                                        "f", 1L),
               class = "hr_file_invalid")
  expect_error(harnessr:::read_plain_json('{"a":{"b":[{"c":1,"c":2}]}}'), class = "hr_file_invalid")
  # An extra copy of a hashed field does not get past the stored SHA-256.
  h <- harnessr:::canonical_sha256(list(format = "f", hr_schema_version = 1L, x = "safe"))
  tampered <- sprintf(paste0('{"format":"f","hr_schema_version":1,"harnessr":"1",',
                             '"x":"safe","x":"tampered","s":"%s"}'), h)
  expect_error(harnessr:::envelope_read(tampered, "f", 1L, known = "x", sha256_field = "s"),
               class = "hr_file_invalid")
  # The same file with one copy is read.
  ok <- sprintf('{"format":"f","hr_schema_version":1,"harnessr":"1","x":"safe","s":"%s"}', h)
  expect_identical(harnessr:::envelope_read(ok, "f", 1L, known = "x", sha256_field = "s")$x, "safe")
})

test_that("an hr_schema_version past R's integer range is refused as invalid", {
  for (v in c("3000000000", "1e10", "1e400")) {
    txt <- sprintf('{"format":"f","hr_schema_version":%s,"harnessr":"1"}', v)
    err <- expect_error(expect_no_warning(harnessr:::envelope_read(txt, "f", 1L)),
                        class = "hr_file_invalid", label = v)
    expect_s3_class(err, "hr_file_error")
    expect_false(grepl("NA", conditionMessage(err)), label = v)
  }
  txt <- '{"format":"f","hr_schema_version":2147483647,"harnessr":"1"}'
  err <- expect_error(harnessr:::envelope_read(txt, "f", 1L), class = "hr_file_newer")
  expect_identical(err$found, .Machine$integer.max)
})

test_that("a value with no canonical form under a stored SHA-256 is refused as hr_file_error", {
  env <- harnessr:::envelope_make("f", 1L, list(x = 1L), sha256_field = "s")
  txt <- harnessr:::canonical_json(env)
  expect_identical(harnessr:::envelope_read(txt, "f", 1L, known = "x", sha256_field = "s")$x, 1L)
  for (bad in c('"x":1e400', '"x":{"":1}')) {
    t2 <- sub('"x":1', bad, txt, fixed = TRUE)
    err <- expect_error(harnessr:::envelope_read(t2, "f", 1L, known = "x", sha256_field = "s"),
                        class = "hr_file_invalid", label = bad)
    expect_s3_class(err, "hr_file_error")
  }
})

test_that("a NUL byte is refused with hr_file_unreadable", {
  for (b in list(as.raw(c(0x7b, 0x00, 0x7d)), as.raw(c(0x7b, 0x7d, 0x00)))) {
    err <- expect_error(harnessr:::read_plain_json(b), class = "hr_file_unreadable")
    expect_s3_class(err, "hr_file_error")
    f <- withr::local_tempfile(fileext = ".json")
    writeBin(b, f)
    expect_error(harnessr:::read_plain_json(f), class = "hr_file_unreadable")
    expect_error(harnessr:::envelope_read(f, "f", 1L), class = "hr_file_unreadable")
  }
})

test_that("the envelope's fields are checked, each with its class", {
  ok <- list(format = "harnessr-test", hr_schema_version = 1L, harnessr = "0.7.0", name = "x")
  read <- function(x, ...) {
    harnessr:::envelope_read(harnessr:::canonical_json(x), "harnessr-test", 1L,
                             known = "name", ...)
  }
  expect_identical(read(ok)$name, "x")
  expect_error(read(utils::modifyList(ok, list(format = "harnessr-other"))),
               class = "hr_file_wrong_format")
  expect_error(read(ok[setdiff(names(ok), "format")]), class = "hr_file_wrong_format")
  expect_error(read(utils::modifyList(ok, list(hr_schema_version = 1.5))),
               class = "hr_file_invalid")
  expect_error(read(utils::modifyList(ok, list(hr_schema_version = "1"))),
               class = "hr_file_invalid")
  expect_error(read(ok[setdiff(names(ok), "harnessr")]), class = "hr_file_invalid")
  expect_error(read(list(1, 2)), class = "hr_file_invalid")
  err <- expect_error(read(c(ok, list(surprise = 1L))), class = "hr_file_unknown_field")
  expect_identical(err$fields, "surprise")
  expect_identical(read(c(ok, list(extra = list(surprise = 1L))))$extra, list(surprise = 1L))
  expect_error(read(c(ok, list(extra = "text"))), class = "hr_file_invalid")
  expect_error(read(c(ok, list(extra = list(1L)))), class = "hr_file_invalid")
})

test_that("a stored SHA-256 is computed again on reading", {
  f <- withr::local_tempfile(fileext = ".json")
  harnessr:::envelope_write(f, "harnessr-test", 1L, test_body(), sha256_field = "body_sha256")
  known <- c("name", "levels", "weight")
  env <- harnessr:::envelope_read(f, "harnessr-test", 1L, known = known,
                                  sha256_field = "body_sha256")
  # The hash covers the envelope without the hash and the package version.
  want <- harnessr:::canonical_sha256(
    list(format = "harnessr-test", hr_schema_version = 1L, name = "clarity",
         levels = I(c("low", "high")), weight = 0.5, extra = list(note = "kept")))
  expect_identical(env$body_sha256, want)
  txt <- readLines(f, encoding = "UTF-8")
  # Another package version wrote it: the hash still holds.
  writeLines(sub(env$harnessr, "0.0.1", txt, fixed = TRUE), f, useBytes = TRUE)
  expect_silent(harnessr:::envelope_read(f, "harnessr-test", 1L, known = known,
                                         sha256_field = "body_sha256"))
  # One byte of the content changed.
  writeLines(sub('"clarity"', '"clarify"', txt, fixed = TRUE), f, useBytes = TRUE)
  err <- expect_error(harnessr:::envelope_read(f, "harnessr-test", 1L, known = known,
                                               sha256_field = "body_sha256"),
                      class = "hr_file_corrupt")
  expect_s3_class(err, "hr_file_error")
  # A missing or malformed hash.
  writeLines(sub(env$body_sha256, "abc", txt, fixed = TRUE), f, useBytes = TRUE)
  expect_error(harnessr:::envelope_read(f, "harnessr-test", 1L, known = known,
                                        sha256_field = "body_sha256"),
               class = "hr_file_invalid")
  # A format can say what its hash covers.
  harnessr:::envelope_write(f, "harnessr-test", 1L, test_body(), sha256_field = "name_sha256",
                            sha256_of = function(obj) obj["name"])
  env <- harnessr:::envelope_read(f, "harnessr-test", 1L, known = known,
                                  sha256_field = "name_sha256",
                                  sha256_of = function(obj) obj["name"])
  expect_identical(env$name_sha256, harnessr:::canonical_sha256(list(name = "clarity")))
})

test_that("the reader refuses functions and other values that are not plain data", {
  bad <- list(
    fun = list(name = "x", f = function() 1),
    env = list(name = "x", e = globalenv()),
    s4 = list(methods::getClass("numeric")),
    classed = list(name = "x", d = as.Date("2026-01-01")),
    nested_fun = list(a = list(b = list(c = sum))),
    attr = list(a = structure(1, dim = 1L))
  )
  for (n in names(bad)) {
    err <- expect_error(harnessr:::read_plain_json(bad[[n]]), class = "hr_file_not_plain",
                        label = n)
    expect_s3_class(err, "hr_file_error")
  }
  expect_error(harnessr:::read_plain_json(function() 1), class = "hr_file_not_plain")
  expect_error(harnessr:::envelope_read(list(format = "harnessr-test", hr_schema_version = 1L,
                                             harnessr = "0.7.0", name = identity),
                                        "harnessr-test", 1L, known = "name"),
               class = "hr_file_not_plain")
  plain <- list(a = list(1L, "b", NULL, TRUE), b = 2.5)
  expect_identical(harnessr:::read_plain_json(plain), plain)
})

test_that("the reader refuses RDS and RData files and serialised bytes", {
  obj <- list(format = "harnessr-test", hr_schema_version = 1L, harnessr = "0.7.0",
              name = "x")
  dir <- withr::local_tempdir()
  files <- c(gzip = "gz.rds", plain = "plain.rds", bzip2 = "bz.rds", xz = "xz.rds",
             ascii = "ascii.rds", rdata = "obj.RData", rdata_plain = "plain.RData")
  saveRDS(obj, file.path(dir, files[["gzip"]]))
  saveRDS(obj, file.path(dir, files[["plain"]]), compress = FALSE)
  saveRDS(obj, file.path(dir, files[["bzip2"]]), compress = "bzip2")
  saveRDS(obj, file.path(dir, files[["xz"]]), compress = "xz")
  saveRDS(obj, file.path(dir, files[["ascii"]]), ascii = TRUE)
  save(obj, file = file.path(dir, files[["rdata"]]))
  save(obj, file = file.path(dir, files[["rdata_plain"]]), compress = FALSE)
  for (n in names(files)) {
    err <- expect_error(harnessr:::read_plain_json(file.path(dir, files[[n]])),
                        class = "hr_file_rds", label = n)
    expect_s3_class(err, "hr_file_error")
    expect_error(harnessr:::envelope_read(file.path(dir, files[[n]]), "harnessr-test", 1L,
                                          known = "name"),
                 class = "hr_file_rds", label = n)
  }
  expect_error(harnessr:::read_plain_json(serialize(obj, NULL)), class = "hr_file_rds")
  expect_error(harnessr:::read_plain_json(serialize(obj, NULL, xdr = FALSE)),
               class = "hr_file_rds")
  expect_error(harnessr:::read_plain_json(serialize(obj, NULL, ascii = TRUE)),
               class = "hr_file_rds")
})

test_that("the reader holds to its size limit", {
  f <- withr::local_tempfile(fileext = ".json")
  harnessr:::envelope_write(f, "harnessr-test", 1L, list(name = strrep("a", 2000)))
  err <- expect_error(harnessr:::read_plain_json(f, max_bytes = 1000), class = "hr_file_too_large")
  expect_s3_class(err, "hr_file_error")
  expect_identical(err$max_bytes, 1000)
  expect_error(harnessr:::envelope_read(f, "harnessr-test", 1L, known = "name", max_bytes = 1000),
               class = "hr_file_too_large")
  txt <- paste(readLines(f), collapse = "\n")
  expect_error(harnessr:::read_plain_json(txt, max_bytes = 1000), class = "hr_file_too_large")
  expect_error(harnessr:::read_plain_json(charToRaw(txt), max_bytes = 1000),
               class = "hr_file_too_large")
  expect_identical(nchar(harnessr:::read_plain_json(f)$name), 2000L)
  expect_identical(formals(harnessr:::read_plain_json)$max_bytes, quote(5 * 1024^2))
})

test_that("the writer refuses a file over its limit and leaves the path as it was", {
  f <- withr::local_tempfile(fileext = ".json")
  body <- list(name = strrep("a", 2000))
  err <- expect_error(harnessr:::envelope_write(f, "harnessr-test", 1L, body, max_bytes = 1000),
                      class = "hr_file_too_large")
  expect_s3_class(err, "hr_file_error")
  expect_identical(err$max_bytes, 1000)
  expect_false(file.exists(f))
  harnessr:::envelope_write(f, "harnessr-test", 1L, list(name = "old"))
  expect_error(harnessr:::envelope_write(f, "harnessr-test", 1L, body, max_bytes = 1000),
               class = "hr_file_too_large")
  expect_identical(harnessr:::envelope_read(f, "harnessr-test", 1L, known = "name")$name, "old")
  expect_identical(length(list.files(dirname(f), pattern = "^\\.tmp-")), 0L)
  # At the limit, and with no limit, it is written.
  size <- file.size(f)
  harnessr:::envelope_write(f, "harnessr-test", 1L, list(name = "new"), max_bytes = size)
  expect_identical(harnessr:::envelope_read(f, "harnessr-test", 1L, known = "name")$name, "new")
  harnessr:::envelope_write(f, "harnessr-test", 1L, body)
  expect_identical(nchar(harnessr:::envelope_read(f, "harnessr-test", 1L, known = "name")$name),
                   2000L)
})

test_that("the reader fetches no URL and runs nothing it reads", {
  expect_error(harnessr:::read_plain_json("https://example.org/rubric.json"),
               class = "hr_file_url")
  expect_error(harnessr:::read_plain_json("file:///tmp/rubric.json"), class = "hr_file_url")
  expect_error(harnessr:::read_plain_json(file.path(tempdir(), "no-such-file.json")),
               class = "hr_file_unreadable")
  expect_error(harnessr:::read_plain_json(tempdir()), class = "hr_file_unreadable")
  f <- withr::local_tempfile(fileext = ".R")
  writeLines("stop('ran')", f)
  expect_error(harnessr:::read_plain_json(f), class = "hr_file_unreadable")
  expect_error(harnessr:::read_plain_json("{\"a\": 1"), class = "hr_file_unreadable")
  expect_error(harnessr:::read_plain_json(as.raw(c(0x7b, 0x22, 0xff, 0x22, 0x7d))),
               class = "hr_file_unreadable")
  # Code and paths inside a file stay strings.
  x <- harnessr:::read_plain_json('{"code": "stop(\'ran\')", "path": "other.json"}')
  expect_identical(x, list(code = "stop('ran')", path = "other.json"))
})

test_that("the reader reads paths, text and bytes alike, and drops a byte order mark", {
  txt <- canonical_vectors[[5]]$json
  f <- withr::local_tempfile(fileext = ".json")
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw(enc2utf8(txt))), f)
  from_file <- harnessr:::read_plain_json(f)
  expect_identical(from_file, harnessr:::read_plain_json(txt))
  expect_identical(from_file, harnessr:::read_plain_json(charToRaw(enc2utf8(txt))))
  expect_identical(harnessr:::canonical_json(from_file), txt)
  expect_identical(Encoding(from_file$text), "UTF-8")
  # Text with a byte order mark is still text, not a path.
  expect_identical(harnessr:::read_plain_json(paste0("\ufeff", txt)), from_file)
})

test_that("text with no declared encoding reads and hashes alike in any locale", {
  # UTF-8 bytes in a string with no declared encoding, as readLines() or a
  # script literal gives them. In the C locale enc2utf8() would turn the
  # bytes c3 a9 into the text "<c3><a9>".
  bytes <- charToRaw('{"k":"caf\u00e9"}')
  txt <- rawToChar(bytes)
  Encoding(txt) <- "unknown"
  word <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  f <- withr::local_tempfile(fileext = ".json")
  writeBin(bytes, f)
  old <- Sys.getlocale("LC_CTYPE")
  withr::defer(suppressWarnings(Sys.setlocale("LC_CTYPE", old)))
  for (loc in c("C", "C.UTF-8", "en_US.UTF-8")) {
    if (!nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", loc)))) next
    from_text <- harnessr:::read_plain_json(txt)
    expect_identical(charToRaw(from_text$k), as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)), label = loc)
    expect_identical(from_text, harnessr:::read_plain_json(bytes), label = loc)
    expect_identical(from_text, harnessr:::read_plain_json(f), label = loc)
    expect_identical(harnessr:::canonical_json(from_text), '{"k":"caf\u00e9"}', label = loc)
    # sha256sum of the five bytes 63 61 66 c3 a9.
    expect_identical(harnessr:::sha256_hex(word),
                     "850f7dc43910ff890f8879c0ed26fe697c93a067ad93a7d50f466a7028a9bf4e", label = loc)
  }
  # A string that is not UTF-8 has no UTF-8 bytes to hash.
  expect_error(harnessr:::sha256_hex(`Encoding<-`("caf\xe9", "bytes")),
               class = "hr_canonical_unsupported")
})

# ---------------------------------------------------------------------------
# The guide's test vectors.
# ---------------------------------------------------------------------------

# The lines of vignettes/sharing.Rmd from the source tree, or from the copy a
# built package installs in doc/. An install without vignettes skips.
sharing_guide_lines <- function() {
  path <- test_path("..", "..", "vignettes", "sharing.Rmd")
  if (!file.exists(path)) path <- system.file("doc", "sharing.Rmd", package = "harnessr")
  skip_if_not(nzchar(path) && file.exists(path), "sharing.Rmd is not installed")
  readLines(path, warn = FALSE, encoding = "UTF-8")
}

# Each vector under "### Test vectors": the ```r block, the ```json block and
# the "SHA-256:" line, in order.
guide_vectors <- function(lines) {
  start <- grep("^### Test vectors\\s*$", lines)
  expect_length(start, 1L)
  ends <- grep("^##? ", lines)
  end <- c(ends[ends > start], length(lines) + 1L)[1]
  sec <- lines[seq(start + 1L, end - 1L)]
  blocks <- function(lang) {
    open <- which(sec == paste0("```", lang))
    vapply(open, function(i) {
      close <- which(sec == "```" & seq_along(sec) > i)[1]
      paste(sec[seq(i + 1L, close - 1L)], collapse = "\n")
    }, character(1))
  }
  sha <- sub("^SHA-256: `([0-9a-f]+)`\\s*$", "\\1", grep("^SHA-256: ", sec, value = TRUE))
  list(input = blocks("r"), json = blocks("json"), sha256 = sha)
}

test_that("the test vectors in vignette('sharing') equal the literals here", {
  g <- guide_vectors(sharing_guide_lines())
  expect_identical(g$input, vapply(canonical_vectors, `[[`, "", "input"))
  expect_identical(enc2utf8(g$json), vapply(canonical_vectors, `[[`, "", "json"))
  expect_identical(g$sha256, vapply(canonical_vectors, `[[`, "", "sha256"))
  # And each holds for the guide's own text.
  for (i in seq_along(g$input)) {
    x <- vector_input(list(input = g$input[i]))
    if (is.null(x)) next
    expect_identical(harnessr:::canonical_json(x), enc2utf8(g$json[i]))
    expect_identical(harnessr:::sha256_hex(g$json[i]), g$sha256[i])
  }
})
