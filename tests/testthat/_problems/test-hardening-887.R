# Extracted from test-hardening.R:887

# setup ------------------------------------------------------------------------
library(testthat)
test_env <- simulate_test_env(package = "harnessr", path = "..")
attach(test_env, warn.conflicts = FALSE)

# test -------------------------------------------------------------------------
all_exp <- getNamespaceExports("harnessr")
exports <- grep("^(print|as_json)\\.", all_exp, value = TRUE, invert = TRUE)
skip_if(!length(exports))
rd <- tools::Rd_db("harnessr")
amap <- do.call(rbind, lapply(names(rd), function(nm) {
    al <- unlist(lapply(rd[[nm]][vapply(rd[[nm]], function(e)
      identical(attr(e, "Rd_tag"), "\\alias"), logical(1))],
      function(e) trimws(paste(unlist(e), collapse = ""))))
    if (!length(al)) return(NULL)
    data.frame(alias = unname(al), topic = nm, stringsAsFactors = FALSE)
  }))
expect_setequal(setdiff(exports, amap$alias), character(0))
has_example <- vapply(rd, function(x)
    any(vapply(x, function(e) identical(attr(e, "Rd_tag"), "\\examples"), logical(1))), logical(1))
topics_for <- amap$topic[match(exports, amap$alias)]
expect_false(anyNA(has_example[topics_for[!is.na(topics_for)]]))
missing_ex <- exports[!is.na(topics_for) & !has_example[topics_for]]
expect_equal(missing_ex, character(0))
