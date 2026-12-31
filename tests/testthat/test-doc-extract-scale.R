# The scale a number field asks for: gr_field(scale = ), what a description
# names, and which numbers a quotation with a scale then verifies.

# Is `value` verified by `quote`, which is the whole source?
scale_backs <- function(value, quote, field = "Revenue", scale = NULL, name = "x") {
  harnessr:::quote_backs_value(value, quote, quote, gr_field(field, type = "number", scale = scale), name)
}

# gr_extract() of one field `rev`, with the requests it sent.
scale_run <- function(value, quote, field, ...) {
  js <- as.character(jsonlite::toJSON(list(rev = value, rev__quote = quote), auto_unbox = TRUE, digits = NA))
  sent <- list()
  x <- suppressMessages(suppressWarnings(gr_extract(list(quote), gr_fields(rev = field), client = hr_mock_client(
    function(messages, params) {
      sent[[length(sent) + 1L]] <<- paste(vapply(messages, function(m) as.character(m$content), ""), collapse = "\n")
      js
    }), ...)))
  list(x = x, table = x$table, sent = sent)
}

test_that("gr_field() takes a scale for a number and refuses any other", {
  for (s in c("one", "thousand", "million", "billion", "trillion")) {
    expect_identical(gr_field("Revenue", type = "number", scale = s)$scale, s)
  }
  expect_identical(gr_field("Members", type = "integer", scale = "thousand")$scale, "thousand")
  for (bad in list("millions", "", NA_character_, 1e6, c("one", "million"), character(0), list("one"))) {
    expect_error(gr_field("Revenue", type = "number", scale = bad), class = "gr_bad_field")
  }
  for (type in c("string", "boolean")) {
    expect_error(gr_field("Revenue", type = type, scale = "million"), class = "gr_bad_field")
  }
  expect_error(gr_field("Kind", type = "enum", values = "a", scale = "one"), class = "gr_bad_field")
  expect_output(print(gr_field("Revenue", type = "number", scale = "million")), "scale million", fixed = TRUE)
})

test_that("a field without a scale is the object it was, and so is its request", {
  f <- gr_field("Revenue", type = "number")
  expect_identical(f, structure(list(description = "Revenue", type = "number", values = NULL), class = "gr_field"))
  sent <- scale_run(5, "Revenue was 5 dollars.", f)$sent[[1L]]
  expect_match(sent, "- rev (number): Revenue\n", fixed = TRUE)
  expect_no_match(sent, "Give the number", fixed = TRUE)
})

test_that("the model is told the scale a field declares", {
  sent <- function(scale) {
    scale_run(5, "Revenue was 5 dollars.", gr_field("Revenue.", type = "number", scale = scale))$sent[[1L]]
  }
  expect_match(sent("million"), "- rev (number): Revenue. Give the number in millions.\n", fixed = TRUE)
  expect_match(sent("one"), "- rev (number): Revenue. Give the number in full, with every zero.\n", fixed = TRUE)
  f <- gr_fields(rev = gr_field("Revenue", type = "number", scale = "billion"))
  expect_identical(harnessr:::fields_schema(f)$properties$rev$description, "Revenue. Give the number in billions.")
})

test_that("a number that drops its scale is verified only where the field asks for that scale", {
  quotes <- c("It was $1.2B in all.", "It was $1.2 bn in all.", "It was 1.2 billion there.", "It was 1.2bn there.",
              "It was a 1.2-billion sum.", "It was **1.2** billion there.", "It was $1.2\u00a0B there.")
  for (q in quotes) {
    expect_false(scale_backs(1.2, q), info = q)
    expect_true(scale_backs(1.2e9, q), info = q)
    expect_false(scale_backs(1.2, q, scale = "one"), info = q)
    expect_true(scale_backs(1.2e9, q, scale = "one"), info = q)
    expect_true(scale_backs(1.2, q, scale = "billion"), info = q)
    expect_true(scale_backs(1200, q, scale = "million"), info = q)
    expect_false(scale_backs(1.2, q, scale = "million"), info = q)
    expect_false(scale_backs(1.2e9, q, scale = "million"), info = q)
    expect_true(scale_backs(1.2, q, "Revenue in billions"), info = q)
    expect_false(scale_backs(1.2e9, q, "Revenue in billions"), info = q)
    expect_true(scale_backs(1200, q, "Revenue (USD m)"), info = q)
  }
  # What a field declares goes before what its description says.
  expect_true(scale_backs(1.2e9, quotes[1], "Revenue; the tables are in millions", scale = "one"))
  expect_true(scale_backs(-1.2, "The loss was -$1.2B there.", scale = "billion"))
  expect_false(scale_backs(-1.2, "The loss was -$1.2B there."))
  expect_true(scale_backs(1.2, "\u8425\u6536\u4e3a1.2\u4ebf\u5143\u3002", "\u8425\u6536\uff08\u4ebf\u5143\uff09"))
  expect_false(scale_backs(1.2, "\u8425\u6536\u4e3a1.2\u4ebf\u5143\u3002"))
})

test_that("a scale is both ends' of a range, and number words have one", {
  for (q in c("Sales were $3.1-3.3B this year.", "Sales were $3.1 to $3.3 billion this year.",
              "Sales were between $3.1 and $3.3 billion.")) for (v in c(3.1, 3.3)) {
    expect_false(scale_backs(v, q), info = q)
    expect_true(scale_backs(v * 1e9, q), info = q)
    expect_true(scale_backs(v, q, scale = "billion"), info = q)
  }
  # A range goes up: a first number that is the larger has no part in the scale.
  up <- list(list(600, 2000, "between six hundred and two thousand adults"),
             list(6e5, 1.2e6, "between 600,000 and 1.2 million adults"),
             list(10, 4.7e12, "from $10 to $4.7 trillion"), list(800, 1.5e3, "800 - 1.5 thousand adults"))
  for (r in up) {
    expect_true(scale_backs(r[[1L]], r[[3L]]), info = r[[3L]])
    expect_true(scale_backs(r[[2L]], r[[3L]]), info = r[[3L]])
    expect_false(scale_backs(r[[1L]] * 1e3, r[[3L]]), info = r[[3L]])
  }
  expect_false(scale_backs(1.2, "between 600,000 and 1.2 million adults"))
  expect_false(scale_backs(4.7, "from $10 to $4.7 trillion"))
  expect_false(scale_backs(1, "between one and two thousand adults"))
  expect_true(scale_backs(1000, "between one and two thousand adults"))
  expect_false(scale_backs(2.5, "It had two and a half million users."))
  expect_true(scale_backs(2.5, "It had two and a half million users.", scale = "million"))
  expect_true(scale_backs(2, "It had two million users.", scale = "million"))
  expect_true(scale_backs(500, "It had half a million users.", scale = "thousand"))
})

test_that("a number with no scale beside it is verified as before", {
  same <- list(
    list(1.2, "USD millions: 1.2 in 2023.", "Revenue"), list(1.2, "USD millions: 1.2 in 2023.", "Revenue in billions"),
    list(1.2e6, "It earned 1,200,000 dollars.", "Revenue in millions"),
    list(1.2e6, "It earned 1,200,000 dollars ($1.2M).", "Revenue"),
    list(1.2, "Revenue was $1.2B, up from 1.2 a year ago.", "Revenue"),
    list(2020, "Founded in 2020, 5 million users.", "Year"),
    list(2020, "Since 2020 - 5 million users joined it.", "Year"),
    list(1.5, "He is 1.5m tall now.", "Height in metres"), list(3, "At 3 T it was better.", "Field strength"),
    list(40, "We saw 40 B cells there.", "Count of B cells"), list(5, "A film 5 mil thick was used.", "Thickness"),
    list(120, "We enrolled one hundred and twenty patients.", "Patients"),
    list(5.6, "The count was 5.6 x 10^9/L there.", "Count"), list(54, "About 54% of 2 million came.", "Share"))
  for (x in same) expect_true(scale_backs(x[[1]], x[[2]], x[[3]]), info = paste(x, collapse = " | "))
  expect_false(scale_backs(1.2, "It earned 1,200,000 dollars.", scale = "million"))
  expect_false(scale_backs(4e6, "It was 3/4 million there."))
})

test_that("a description names a scale only where it asks for one", {
  asks <- function(x, name = "x") harnessr:::field_scale(name, gr_field(x, type = "number"))
  named <- list(
    list(1e3, c("Thousands of members", "Revenue (\u20ack)", "Revenue, TEUR", "Members ('000)", "Revenue ($000s)",
                "Employees (thousands)", "Revenue in US dollars, in thousands")),
    list(1e6, c("Revenue in millions of dollars", "Revenue, US$ million", "Revenue ($M)", "Revenue in MEUR",
                "Production, million tonnes", "Umsatz in Mio. EUR", "Revenue in USD (m)", "Unit: millions")),
    list(1e9, c("Revenue in billions", "Revenue (USD bn)", "Chiffre d'affaires en milliards d'euros")),
    list(1e7, "Revenue in crores"),
    list(1, c("Annual revenue", "Deaths per million people", "Price per million tokens, USD", "Height in m",
              "Homes sold to million-dollar buyers", "Companies above 1 billion dollars", "Dose in mm", "Weight (t)",
              "Revenue in full, not in millions", "Tens of thousands of users", "Revenue in thousands or millions",
              "Deaths per 1,000 live births", "Users, e.g. 1200000 for 1.2 million", "Field strength in T")))
  for (x in named) for (d in x[[2]]) expect_equal(asks(d), x[[1]], info = d)
  expect_equal(asks("Total", "revenue_bn"), 1e9)
  expect_equal(asks("Total", "cost_per_million"), 1)
})

test_that("gr_extract() keeps a value at another scale, counts it and says why", {
  q <- "Revenue was $1.2B in 2023."
  got <- scale_run(1.2, q, gr_field("Annual revenue", type = "number"))
  expect_identical(got$table$rev, 1.2)
  expect_identical(got$table$n_unverified, 1L)
  expect_false(got$x$evidence$verified)
  expect_match(paste(unlist(got$x$summary$warnings), collapse = " "), "'rev'.*`scale` in gr_field\\(\\)")
  strict <- scale_run(1.2, q, gr_field("Annual revenue", type = "number"), require_quote = TRUE)
  expect_true(is.na(strict$table$rev))
  expect_identical(strict$table$n_unverified, 1L)
  for (f in list(gr_field("Annual revenue", type = "number", scale = "billion"),
                 gr_field("Annual revenue, in billions", type = "number"))) {
    got <- scale_run(1.2, q, f, require_quote = TRUE)
    expect_identical(got$table$rev, 1.2)
    expect_identical(got$table$n_unverified, 0L)
    expect_no_match(paste(unlist(got$x$summary$warnings), collapse = " "), "scale", fixed = TRUE)
  }
})

# Does gr_extract() warn that `value` is at another scale than the field asks
# for? The value is kept and counted wherever it does.
scale_warns <- function(value, quote, field = "Net sales", scale = NULL) {
  got <- scale_run(value, quote, gr_field(field, type = "number", scale = scale))
  warned <- grepl("not at the scale the field asks for", paste(unlist(got$x$summary$warnings), collapse = " "),
                  fixed = TRUE)
  expect_equal(got$table$rev, value, info = quote)
  if (warned) expect_identical(got$table$n_unverified, 1L, info = quote)
  warned
}

test_that("a value converted to a scale the field does not ask for is warned about", {
  sales <- "Net sales reached $4.7 billion in fiscal 2022."
  people <- "The city has 68.3 million people."
  loss <- "The net result was -$4.7 billion that year."
  at_another <- list(
    list(4.7, sales), list(4700, sales), list(4.7e6, sales), list(0.0047, sales), list(4700, sales, scale = "one"),
    list(4700, sales, scale = "billion"), list(4.7e6, sales, scale = "million"),
    list(4700, sales, "Net sales in billions"), list(4.7e9, sales, scale = "million"),
    list(68300, people, "Population in millions"), list(68300, people, "Population"),
    list(0.0683, people, "Population"), list(-4700, loss), list(-4.7e6, loss),
    list(-4700, loss, scale = "billion"), list(3300, "Sales were $3.1-3.3B this year."),
    list(2500, "It had two and a half million users.", "Users"),
    list(4.7e6, "Its 4700 shops sold for $4.7 billion."))
  for (x in at_another) expect_true(do.call(scale_warns, x), info = paste(x, collapse = " | "))
})

test_that("a value that is right, or wrong at every scale, has no warning of the scale", {
  sales <- "Net sales reached $4.7 billion in fiscal 2022."
  people <- "The city has 68.3 million people."
  loss <- "The net result was -$4.7 billion that year."
  quiet_at <- list(
    list(4.7e9, sales), list(4.7e9, sales, scale = "one"), list(4700, sales, scale = "million"),
    list(4.7e6, sales, scale = "thousand"), list(4.7, sales, "Net sales in billions"),
    list(68300, people, "Population", "thousand"), list(68.3, people, "Population in millions"),
    list(68.3e6, people, "Population"), list(-4.7e9, loss), list(-4700, loss, scale = "million"),
    # Another number of the quotation, as it stands or at the field's scale.
    list(4700, "Its 4700 shops sold for $4.7 billion.", "Shops"), list(2022, sales, "Year"),
    list(4700, "It sold 4,700,000 cars for $4.7 billion.", "Cars sold", "thousand"),
    # The number beside one scale is also an amount in full, or is zero.
    list(1000, "It rose from 1 thousand to 1000 thousand.", "Users"),
    list(1, "It rose from 1 thousand to 1000 thousand.", "Users", "thousand"),
    list(0, "There were 0 million users.", "Users"),
    list(470, sales), list(47, sales), list(470, sales, scale = "million"), list(6830, people, "Population"),
    list(-470, loss))
  for (x in quiet_at) expect_false(do.call(scale_warns, x), info = paste(x, collapse = " | "))
  expect_true(scale_backs(1000, "It rose from 1 thousand to 1000 thousand."))
  expect_true(scale_backs(0, "There were 0 million users.", scale = "million"))
  expect_false(scale_backs(4700, "It sold 4,700,000 cars for $4.7 billion.", scale = "thousand"))
})

test_that("a protocol keeps the scale of a field, and one without is written as before", {
  p <- gr_protocol("p", "What was earned?", fields = gr_fields(
    a = gr_field("Revenue", type = "number", scale = "million"), b = gr_field("Staff", type = "integer")))
  path <- withr::local_tempfile(fileext = ".json")
  gr_protocol_save(p, path)
  expect_identical(gr_protocol_read(path)$fields, p$fields)
  raw <- jsonlite::fromJSON(path, simplifyVector = FALSE)$fields
  expect_identical(raw$a$scale, "million")
  expect_named(raw$b, c("description", "type"))
})

test_that("the audit report shows a field's scale and says where the run used another", {
  field <- function(scale) gr_field("Annual revenue", type = "number", scale = scale)
  page <- function(planned, used) {
    p <- gr_protocol("p", "What was earned?", fields = gr_fields(rev = field(planned)))
    x <- scale_run(1.2, "Revenue was $1.2B in 2023.", field(used))$x
    path <- withr::local_tempfile(fileext = ".html")
    suppressMessages(gr_audit_report(path, extraction = x, protocol = p))
    paste(readLines(path, encoding = "UTF-8"), collapse = "\n")
  }
  drift <- "The extraction differs from it in its schema."
  cell <- function(scale) sprintf("<td>number</td><td>%s</td>", scale)
  other <- page("million", "billion")
  expect_match(other, drift, fixed = TRUE)
  expect_match(other, cell("million"), fixed = TRUE)
  expect_match(other, cell("billion"), fixed = TRUE)
  expect_match(page("million", NULL), drift, fixed = TRUE)
  expect_match(page(NULL, "one"), drift, fixed = TRUE)
  same <- page("billion", "billion")
  expect_no_match(same, drift, fixed = TRUE)
  expect_match(same, cell("billion"), fixed = TRUE)
  # Without a scale the table is as it was.
  none <- page(NULL, NULL)
  expect_no_match(none, drift, fixed = TRUE)
  expect_match(none, "<td>number</td><td>Annual revenue</td>", fixed = TRUE)
})
