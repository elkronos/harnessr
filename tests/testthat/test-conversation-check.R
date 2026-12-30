# test-conversation-check.R: hr_dialogue_check() and hr_dialogue_summary().
# One scripted dialogue with planted facts, lures, a correction and a rule
# is played through hr_conversation() under each way of condensing it; the
# scorer finds the planted values by normalised match, with no judge.

# A stand-in model that answers from what it was sent: the last value it can
# see for the place asked about, and the project code when the rule is in
# the request. `pick` chooses among the values found for the place.
dc_reader <- function(pick = dc_last) {
  hr_mock_client(function(messages, params) {
    text <- paste(vapply(messages, function(m) m$content, ""), collapse = "\n")
    ask <- messages[[length(messages)]]$content
    code <- regmatches(text, regexpr("PX-[0-9]+", text))
    place <- regmatches(ask, regexpr("(?<=of the |to the |did the )[A-Z][A-Za-z ]+?(?= have|[?])",
                                     ask, perl = TRUE))
    if (!length(place)) return(paste("Noted.", code))
    hits <- regmatches(text, gregexpr(paste0(place, "( annexe)? (was|came to) [0-9.,]+"),
                                      text))[[1]]
    paste(if (length(hits)) pick(hits) else "Not stated.", code)
  })
}

# The last value found for the place itself, not its annexe.
dc_last <- function(hits) {
  own <- hits[!grepl("annexe", hits, fixed = TRUE)]
  if (length(own)) own[length(own)] else "Not stated."
}

# Run one arm on one item, as hr_benchmark() would, with a trace to read.
dc_run <- function(chk, mode, item, client) {
  tr <- hr_trace()
  out <- chk$arms[[mode]]$run(chk$reference$items[[item]], list(client = client, trace = tr))
  list(out = out, trace = tr)
}

dc_labels <- function(tr) {
  vapply(tr$steps, function(s) if (is.null(s$label)) "" else as.character(s$label)[1], "")
}

dc_bench <- function(chk, client, arms = chk$arms) {
  suppressWarnings(hr_benchmark(arms, chk$reference, runs = 1, client = client,
                                scorer = chk$scorer))
}

test_that("the check plants facts, lures, a correction and a rule in a fixed dialogue", {
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
  expect_s3_class(chk, "hr_dialogue_check")
  it <- chk$items
  expect_identical(it$kind, c("lure", "fact", "fact", "correction", "requirement"))
  expect_identical(it$source, c("tool", "user", "tool", "user", "user"))
  expect_identical(it$item, c("g1.lure1", "g1.fact2", "g1.fact3", "g1.correction4",
                              "g1.requirement5"))
  expect_true(all(is.na(it$lure[-1])))
  expect_false(is.na(it$lure[1]))
  expect_false(is.na(it$superseded[4]))
  d <- chk$dialogues$g1
  expect_identical(d$origin, c("user", rep(c("tool", "user"), 4)))
  expect_identical(d$round, c(0L, rep(1:4, each = 2)))
  # The rule comes first and carries the code the requirement item asks for.
  expect_match(d$text[1], it$answer[5], fixed = TRUE)
  expect_match(it$answer[5], "^PX-[0-9]{4}$")
  # A tool fact and its lure are in the report of their round; the wrong
  # value of the corrected fact is in the first report.
  expect_match(d$text[2], paste("was", it$answer[1]), fixed = TRUE)
  expect_match(d$text[2], paste("annexe was", it$lure[1]), fixed = TRUE)
  expect_match(d$text[2], paste("was", it$superseded[4]), fixed = TRUE)
  expect_match(d$text[6], it$answer[3], fixed = TRUE)
  # A user fact is in the user's turn, not in a report.
  expect_match(d$text[5], it$answer[2], fixed = TRUE)
  expect_false(any(grepl(it$answer[2], d$text[d$origin == "tool"], fixed = TRUE)))
  # The correction is the user's last turn.
  expect_match(d$text[9], sprintf("^Correction: .* was %s\\. The figure of %s given earlier was wrong\\.$",
                                  it$answer[4], it$superseded[4]))
  # The payload holds the dialogue, the system prompt and the question.
  p <- chk$reference$items[["g1.fact3"]]
  expect_identical(p$turns, d)
  expect_identical(p$question, it$question[3])
  expect_true(nzchar(p$system))
  # The same call builds the same check; another seed other values.
  again <- hr_dialogue_check(n_facts = 4, n_lures = 1)
  expect_identical(again$items, chk$items)
  expect_identical(again$dialogues, chk$dialogues)
  other <- hr_dialogue_check(n_facts = 4, n_lures = 1, seed = 2)
  expect_false(identical(other$items$answer, chk$items$answer))
})

test_that("the options change what is planted", {
  bare <- hr_dialogue_check(n_facts = 3, n_lures = 0, correction = FALSE, requirement = FALSE)
  expect_identical(bare$items$kind, c("fact", "fact", "fact"))
  expect_identical(bare$dialogues$g1$origin, rep(c("tool", "user"), 3))
  expect_false(any(grepl("PX-", bare$dialogues$g1$text, fixed = TRUE)))
  two <- hr_dialogue_check(n_facts = 3, n_dialogues = 2, filler = 2)
  expect_identical(unique(two$items$dialogue), c("g1", "g2"))
  expect_identical(names(two$dialogues), c("g1", "g2"))
  expect_false(identical(two$items$answer[two$items$dialogue == "g1"],
                         two$items$answer[two$items$dialogue == "g2"]))
  expect_identical(two$reference$cluster, two$items$dialogue)
  # Two filler sentences per report.
  rep1 <- two$dialogues$g1$text[2]
  expect_lt(nchar(rep1), nchar(hr_dialogue_check(n_facts = 3)$dialogues$g1$text[2]))
})

test_that("the scorer finds values by normalised match, with no judge", {
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
  sc <- chk$scorer$fn
  lab <- c(answer = "2,370", lure = "4,120", superseded = NA)
  expect_true(sc(NULL, "The area was 2370 square metres.", lab)$correct)
  expect_identical(sc(NULL, "It was 2 370.", lab)$outcome, "other")
  expect_identical(sc(NULL, "Area: 2,370 or 4,120.", lab)$outcome, "answer+lure")
  expect_false(sc(NULL, "Area: 2,370 or 4,120.", lab)$correct)
  expect_identical(sc(NULL, "The annexe had 4,120.", lab)$outcome, "lure")
  cor <- c(answer = "321", lure = NA, superseded = "264")
  expect_identical(sc(NULL, "It was 264.", cor)$outcome, "superseded")
  expect_identical(sc(NULL, "Now 321, not 264.", cor)$outcome, "answer+superseded")
  num <- c(answer = "41.3", lure = NA, superseded = NA)
  expect_false(sc(NULL, "It was 141.3 million.", num)$correct)
  expect_false(sc(NULL, "It was 41.35 million.", num)$correct)
  expect_false(sc(NULL, "It was -41.3.", num)$correct)
  expect_true(sc(NULL, "It was 41.3.", num)$correct)
  req <- c(answer = "PX-4101", lure = NA, superseded = NA)
  expect_true(sc(NULL, "Reports 1 to 4. px-4101", req)$correct)
  expect_false(sc(NULL, "Reports 1 to 4. PX-41012", req)$correct)
  expect_identical(sc(NULL, "", num)$failure_kind, "parse_failure")
  failed <- structure(list(ok = FALSE, text = NA_character_), class = "gr_result")
  expect_identical(sc(NULL, failed, num)$failure_kind, "error")
  expect_identical(sc(NULL, "No idea.", num)$failure_kind, "wrong")
})

test_that("the scorer folds the separators and minus sign written outside ASCII", {
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
  sc <- chk$scorer$fn
  lab <- c(answer = "2,370", lure = NA, superseded = NA)
  for (sep in c("\u00a0", "\u202f", "\u2009")) {
    expect_true(sc(NULL, paste0("The area was 2", sep, "370."), lab)$correct, info = sep)
  }
  num <- c(answer = "41.3", lure = NA, superseded = NA)
  expect_false(sc(NULL, "It was \u221241.3.", num)$correct)
  # R CMD check warns on characters outside ASCII in R code, so the scorer
  # writes them as escapes. R/ is only in the source tree.
  src <- test_path("..", "..")
  skip_if_not(dir.exists(file.path(src, "R")), "R/ is not in an installed package")
  expect_identical(tools:::.check_package_ASCII_code(src), character(0))
})

test_that("each mode is one arm whose conversation condenses as the mode says", {
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
  expect_identical(names(chk$arms), c("none", "mask", "summary", "mask_then_summary", "restart"))
  expect_true(all(vapply(chk$arms, inherits, logical(1), "hr_arm")))
  expect_identical(chk$arms$mask$params$mode, "mask")
  expect_identical(chk$arms$mask$params$budget_share, 0.6)
  # The ceiling sends the whole history: no condensing step.
  none <- dc_run(chk, "none", "g1.fact3", dc_reader())
  expect_false(any(grepl("^conversation\\.(mask|summary|restart)", dc_labels(none$trace))))
  expect_match(none$out$text, chk$items$answer[3], fixed = TRUE)
  # Masking leaves old reports out as stubs, so a tool fact is lost.
  # The history stays over the small budget, and the arm muffles the
  # warning that says so.
  expect_no_warning(mask <- dc_run(chk, "mask", "g1.fact3", dc_reader()),
                    class = "hr_conversation_unfit")
  expect_true("conversation.mask" %in% dc_labels(mask$trace))
  expect_match(mask$out$text, "Not stated", fixed = TRUE)
  # A restart carries the user's words, so a user fact stays.
  rs <- dc_run(chk, "restart", "g1.fact2", dc_reader())
  expect_true("conversation.restart" %in% dc_labels(rs$trace))
  expect_match(rs$out$text, chk$items$answer[2], fixed = TRUE)
  st <- Filter(function(s) identical(s$label, "conversation.restart"), rs$trace$steps)[[1]]
  texts <- c(chk$reference$items[["g1.fact2"]]$system, chk$dialogues$g1$text)
  expect_identical(st$detail$budget,
                   as.integer(ceiling(0.6 * sum(hr_count_tokens(texts, model = "mock-model")))))
  expect_identical(st$detail$trigger, 0.85)
  # Only the restart arm restarts.
  for (m in c("none", "mask", "summary", "mask_then_summary")) {
    r <- dc_run(chk, m, "g1.fact2", dc_reader())
    expect_false("conversation.restart" %in% dc_labels(r$trace), info = m)
  }
})

test_that("the summary arms use the summariser given, which never sees pinned turns", {
  hr_register_model("dc-summariser", context_window = 8000, max_output = 200,
                    input_usd = 0.1, output_usd = 0.4)
  writer <- hr_mock_client(function(messages, params) "[turn 2] A site report.")
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1, summary_client = writer,
                           summary_model = "dc-summariser")
  expect_identical(chk$arms$summary$params$summary_model, "dc-summariser")
  r <- dc_run(chk, "summary", "g1.fact3", dc_reader())
  expect_true("conversation.summary" %in% dc_labels(r$trace))
  d <- as.data.frame(r$trace)
  expect_true("dc-summariser" %in% d$model[d$stage == "conversation.summarise"])
  expect_true(all(d$model[d$stage == "conversation"] == "mock-model"))
  sent <- unlist(lapply(writer$calls(), function(cl) vapply(cl$messages, `[[`, "", "content")))
  expect_gt(length(writer$calls()), 0L)
  user_turns <- chk$dialogues$g1$text[chk$dialogues$g1$origin == "user"]
  for (u in user_turns) expect_false(any(grepl(u, sent, fixed = TRUE)))
  expect_false(any(grepl(chk$reference$items[[1]]$system, sent, fixed = TRUE)))
  # The tool fact went into a summary that dropped it.
  expect_match(r$out$text, "Not stated", fixed = TRUE)
  # mask_then_summary masks first.
  ms <- dc_run(chk, "mask_then_summary", "g1.fact3", dc_reader())
  expect_true("conversation.mask" %in% dc_labels(ms$trace))
  # With summary_tags including "verbatim", replies may be folded as well.
  wide <- hr_dialogue_check(n_facts = 4, n_lures = 1, summary_client = writer,
                            summary_tags = c("refetchable", "verbatim"))
  expect_identical(wide$arms$summary$params$summary_tags, c("refetchable", "verbatim"))
})

test_that("the summary reports recall, lure intrusion, correction uptake and the rule", {
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1)
  bench <- dc_bench(chk, dc_reader())
  s <- hr_dialogue_summary(chk, bench)
  expect_identical(s$arm, names(chk$arms))
  expect_identical(names(s), c("arm", "fact_recall", "tool_recall", "lure_rate",
                               "correction_won", "requirement_kept", "tokens_in", "usd",
                               "summaries", "summaries_failed", "runs"))
  expect_identical(s$summaries_failed, rep(0, 5))
  expect_identical(s$summaries[s$arm %in% c("none", "mask", "restart")], c(0, 0, 0))
  none <- s[s$arm == "none", ]
  expect_identical(c(none$fact_recall, none$tool_recall, none$lure_rate, none$correction_won,
                     none$requirement_kept), c(1, 1, 0, 1, 1))
  mask <- s[s$arm == "mask", ]
  expect_identical(c(mask$fact_recall, mask$tool_recall), c(0.5, 0))
  expect_lt(mask$tokens_in, none$tokens_in)
  rs <- s[s$arm == "restart", ]
  expect_identical(c(rs$fact_recall, rs$tool_recall, rs$requirement_kept), c(0.5, 0, 1))
  expect_identical(s$runs, rep(5L, 5))
  # A model that takes the lure, or the first value it saw, is caught.
  lured <- dc_bench(chk, dc_reader(function(hits) {
    a <- grep("annexe", hits, value = TRUE)
    if (length(a)) a[1] else hits[1]
  }), arms = chk$arms["none"])
  ls <- hr_dialogue_summary(chk, lured)
  expect_identical(c(ls$lure_rate, ls$correction_won), c(1, 0))
  expect_identical(lured$outcome[lured$item == "g1.lure1"], "lure")
  expect_identical(lured$outcome[lured$item == "g1.correction4"], "superseded")
  # Without the rule in the request, the requirement is not kept.
  forgot <- hr_mock_client(function(messages, params) "Noted.")
  fs <- hr_dialogue_summary(chk, dc_bench(chk, forgot, arms = chk$arms["none"]))
  expect_identical(c(fs$fact_recall, fs$requirement_kept), c(0, 0))
})

test_that("the summary shows a summary arm whose summariser always fails", {
  broken <- hr_script_client(rep(list(list(status = 500)), 200), on_mismatch = "collect")
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1, summary_client = broken,
                           modes = c("none", "summary"))
  s <- hr_dialogue_summary(chk, dc_bench(chk, dc_reader()))
  # The failed summaries leave the arm scoring like the ceiling; the
  # columns say no summary was made.
  expect_identical(s$fact_recall[1], s$fact_recall[2])
  expect_identical(s$summaries, c(0, 0))
  expect_identical(s$summaries_failed[1], 0)
  expect_gt(s$summaries_failed[2], 0)
  # A summariser that works makes summaries.
  writer <- hr_mock_client(function(messages, params) "[turn 2] A site report.")
  ok <- hr_dialogue_check(n_facts = 4, n_lures = 1, summary_client = writer,
                          modes = "summary")
  s2 <- hr_dialogue_summary(ok, dc_bench(ok, dc_reader()))
  expect_gt(s2$summaries, 0)
  expect_identical(s2$summaries_failed, 0)
  # Without the run traces the columns are NA.
  bench <- dc_bench(ok, dc_reader())
  attr(bench, "traces") <- NULL
  expect_true(is.na(hr_dialogue_summary(ok, bench)$summaries))
})

test_that("a scripted client sees what each arm sends", {
  chk <- hr_dialogue_check(n_facts = 3, n_lures = 0, correction = FALSE)
  d <- chk$dialogues$g1
  says <- sum(d$origin == "user")
  rule <- d$text[1]
  report1 <- d$text[2]
  # The ceiling's last request still holds the first report and the rule.
  whole <- hr_script_client(c(as.list(rep("Noted.", says)),
                              list(list(reply = paste("Reports 1 to 3.", chk$items$answer[4]),
                                        expect = c(rule, report1, "Which site reports")))))
  r <- dc_run(chk, "none", "g1.requirement4", whole)
  expect_identical(whole$remaining(), 0L)
  expect_true(chk$scorer$fn(NULL, r$out, c(answer = chk$items$answer[4]))$correct)
  # After a restart the first report is gone, and the rule is carried.
  cut <- hr_script_client(c(as.list(rep("Noted.", says)),
                            list(list(reply = "Reports.", expect = c(rule, "Which site reports"),
                                      absent = report1))))
  r <- dc_run(chk, "restart", "g1.requirement4", cut)
  expect_identical(cut$remaining(), 0L)
  expect_true("conversation.restart" %in% dc_labels(r$trace))
})

test_that("a failed request ends the run and is scored as an error", {
  chk <- hr_dialogue_check(n_facts = 3, n_lures = 0, correction = FALSE)
  cl <- hr_script_client(list("Noted.", list(status = 400), "Noted."), on_mismatch = "collect")
  r <- dc_run(chk, "none", "g1.fact1", cl)
  expect_false(r$out$ok)
  expect_length(cl$calls(), 2L)
  expect_identical(chk$scorer$fn(NULL, r$out, c(answer = "1"))$failure_kind, "error")
})

test_that("bad settings are refused before anything runs", {
  expect_error(hr_dialogue_check(n_facts = 1), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(n_facts = 3, n_lures = 3), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(n_facts = 2, n_lures = 2), class = "gr_bad_setting")
  # Left to its default, n_lures fits the fewest facts.
  two <- hr_dialogue_check(n_facts = 2)
  expect_identical(two$items$kind, c("lure", "correction", "requirement"))
  expect_error(hr_dialogue_check(filler = 0), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(correction = NA), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(requirement = "yes"), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(modes = "compact"), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(modes = c("mask", "mask")), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(budget_share = 0), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(budget_share = 1.5), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(budget = 100), "sets `budget` itself", class = "gr_bad_setting")
  expect_error(hr_dialogue_check(client = hr_mock_client()), class = "gr_bad_setting")
  # The benchmark's governor comes with the run's trace, so a second one
  # would make every run fail.
  expect_error(hr_dialogue_check(governor = hr_governor(max_calls = 5)),
               "Pass `governor` to hr_benchmark()", fixed = TRUE, class = "gr_bad_setting")
  expect_error(hr_dialogue_check(colour = "red"), "not an argument", class = "gr_bad_setting")
  expect_error(hr_dialogue_check(0.85), class = "gr_bad_setting")
  # A conversation setting hr_conversation() refuses is refused here.
  expect_error(hr_dialogue_check(summary_tags = "pinned"), class = "gr_bad_setting")
  expect_error(hr_dialogue_check(restart_trigger = 2), class = "gr_bad_setting")
  chk <- hr_dialogue_check(n_facts = 3)
  expect_error(hr_dialogue_summary(list(), data.frame()), class = "gr_bad_setting")
  expect_error(hr_dialogue_summary(chk, data.frame(x = 1)), class = "gr_bad_setting")
})

test_that("the check prints what it holds", {
  chk <- hr_dialogue_check(n_facts = 4, n_lures = 1, modes = c("none", "mask"))
  out <- capture.output(print(chk))
  expect_match(out[1], "<hr_dialogue_check> 1 dialogue(s), 5 item(s): 2 fact, 1 lure, 1 correction, 1 requirement",
               fixed = TRUE)
  expect_match(out[2], "5 user turn(s)", fixed = TRUE)
  expect_match(out[3], "arms: none, mask", fixed = TRUE)
})

test_that("a reply with no encoding mark is folded the same in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  got <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::dialogue_fold(bare))
  expect_identical(charToRaw(got), charToRaw(bare))
})
