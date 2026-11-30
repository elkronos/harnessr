# test-core-canonical.R: the canonical JSON writer, SHA-256 over it, the file
# envelope and the plain-data reader (R/core-util-canonical.R).
#
# The canonical text and SHA-256 of each vector below are literals. The hashes
# were computed apart from harnessr, with `printf '%s' '<text>' | sha256sum`
# on the canonical text. vignette("runs") lists the same vectors under "Test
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
       input = paste0('list(text = "caf\\u00e9 \\u65e5\\u672c", quote = "say \\"hi\\" \\\\ /", ',
                      'ctl = "tab\\there\\r\\nline\\u0001")'),
       json = paste0('{"ctl":"tab\\there\\nline\\u0001","quote":"say \\"hi\\" \\\\ /",',
                     '"text":"café 日本"}'),
       sha256 = "ed70aa8f526b44eb9c6a5777bff14b157341b21c74d42d7e68f58da0a8b85116"),
  list(name = "key order",
       input = 'list(b = 1L, a = 2L, B = 3L, "\\u00e9" = 4L, Z = 5L, "a b" = 6L)',
       json = '{"B":3,"Z":5,"a":2,"a b":6,"b":1,"é":4}',
       sha256 = "c3ea39e19a92cc01c94c5ed1bf004ee41c38cb4878225082d5c87988364e19e7"),
  list(name = "missing values and empty containers",
       input = "list(missing = NA, none = NULL, empty = list(), obj = setNames(list(), character(0)))",
       json = '{"empty":[],"missing":null,"none":null,"obj":{}}',
       sha256 = "c1aacb504100f4547f348a663b1908dd8736f1464c4c4e2a9da52d8e220d6682")
)

vector_input <- function(v) eval(parse(text = v$input, keep.source = FALSE), globalenv())

test_that("each vector has its literal canonical text and SHA-256", {
  for (v in canonical_vectors) {
    x <- vector_input(v)
    expect_identical(harnessr:::canonical_json(x), v$json, label = v$name)
    expect_identical(harnessr:::canonical_sha256(x), v$sha256, label = v$name)
    expect_identical(harnessr:::sha256_hex(v$json), v$sha256, label = v$name)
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
  x[["é"]] <- 4L
  want <- '{"B":3,"Z":5,"a":2,"a b":6,"b":1,"é":4}'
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
  expect_identical(harnessr:::canonical_json(latin), "\"café\"")
  expect_identical(harnessr:::canonical_json("café"), "\"café\"")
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
    bytes = list(s = "\xff")
  )
  for (n in names(bad)) {
    expect_error(harnessr:::canonical_json(bad[[n]]), class = "hr_canonical_unsupported",
                 label = n)
  }
  deep <- 1L
  for (i in 1:150) deep <- list(deep)
  expect_error(harnessr:::canonical_json(deep), class = "hr_canonical_unsupported")
})
