# Repair the flagged sentences of a write-up

`gr_repair()` asks a model for edits to the sentences of a write-up that
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
flagged. It checks missing citations, citations without verified
evidence, unbacked figures in the published version and possible
contradictions. Each sentence counts once.
[`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md)
checks each candidate. A flag is a reason to inspect a passage. Clearing
it does not prove the claim. The function uses the supplied evidence
snapshot. Update the extraction first if a source file has changed.

## Usage

``` r
gr_repair(
  synthesis,
  client,
  mode = c("verbatim", "rewrite_flagged", "second_pass", "suggest"),
  max_rounds = 2L,
  model = NULL,
  trace = NULL,
  effort = NULL
)

gr_accept_repairs(repair, synthesis, rows)
```

## Arguments

- synthesis:

  The current
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  result.

- client:

  The client that proposes the edits.

- mode:

  `"verbatim"`: all operations, on flagged sentences.
  `"rewrite_flagged"`: rewrite only, on flagged sentences.
  `"second_pass"`: all operations on any sentence in one pass with the
  flag labels hidden. `"suggest"`: the edits are checked as for
  `"verbatim"` and returned as tracked changes, and nothing is changed.

- max_rounds:

  One or two rounds. `"second_pass"` and `"suggest"` always stop after
  the first request for proposals.

- model:

  The model, or `NULL` for the client's.

- trace:

  An
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  to record the requests in, or `NULL` to start a separate trace. The
  returned cost covers only this repair.

- effort:

  Optional reasoning effort passed to
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md).

- repair:

  A `gr_repair()` result with `mode = "suggest"`.

- rows:

  The row numbers in `repair$changes` selected by the reader. Use
  [`integer()`](https://rdrr.io/r/base/integer.html) to leave the
  write-up unchanged.

## Value

`gr_accept_repairs()` returns the rechecked `gr_synthesis` with the
chosen edits and a record of the proposals in `repair_history`.
`gr_repair()` returns an object of class `gr_repair`, a list with:

- `synthesis`:

  The repaired write-up, rechecked; under `"suggest"`, the write-up as
  it was. Applied rounds are logged in `repair_history` and appear in
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md).

- `changes`:

  One row per proposed edit: `round`, `op`, `sentence` (its number in
  that round's list), `status` (`"applied"`, `"reverted"` or
  `"suggested"`), `check` (why an edit was reverted, or `NA`), `before`,
  `after` and `reason`.

- `flagged_before`, `flagged_after`:

  The number of flagged sentences before and after.

- `rounds`, `mode`:

  The rounds run and the mode.

- `cost`, `effort`:

  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  for the repair requests and the effort they used. An unknown price
  stays missing.

- `problem`:

  `NULL` on success. A failed request or unreadable proposal stops the
  round with a warning and records `"request_failed"` or `"unreadable"`.
  Earlier successful edits remain in the result.

- `revision`, `operations`, `proposal_id`:

  The reviewed revision, exact suggestions and their identifier for
  `gr_accept_repairs()`.

- `shared_window`:

  Positions and a fingerprint of any suggestion requests recorded on the
  original synthesis trace.

## Details

A sentence wholly in bold or italics that opens or stands inside a
paragraph and cites nothing may be a heading or a claim. `$sentences`
shows it as `"bold or italic text, cites no study"`. It is not counted
as flagged and not repaired, so read it yourself.

The edits are operations on whole sentences, which cannot corrupt the
text they move:

- `delete`:

  Remove a flagged sentence, with a stated reason. Refused for a
  sentence that cites a verified record.

- `insert_quote`:

  Insert, after a flagged sentence, a quotation from a study's verified
  evidence, word for word, with its citation. Refused unless the quote
  is found in that study's verified values and starts and ends on whole
  words and whole numbers, with their signs. One sentence at a time: a
  longer quotation is refused.

- `copy`, `move`:

  Copy or move one exact sentence to after another.

- `rewrite`:

  Replace a flagged sentence with new words: the last resort. Refused
  unless the new sentence cites only verified records, cites at least
  one, and each recognized numeric figure occurs in the old sentence or
  the verified quotes of the cited studies. A figure may not change its
  percent sign or its scale, as from million to billion. This checks
  written figures. It cannot confirm units, quantities spelled out in
  words or the meaning of a claim. A spaced hyphen in `12 - 15`
  separates two values. In `2024 -3.5` the minus belongs to the second
  value.

After each edit the write-up is checked as a whole: no verified record
is cited less often, no heading or table line is lost, and no claim is
made stronger (the check
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
applies to a revision: no new universal words or boosters, no dropped
hedging).

`gr_accept_repairs()` applies the reader's selection in proposal order
without a new request. If the draft or its evidence changed, or the
selected edits conflict, no changes are applied. Request new suggestions
after revising the text.

## See also

[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
[`gr_recheck()`](https://elkronos.github.io/harnessr/reference/gr_recheck.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "The write-up"

Other corpus functions:
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md),
[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md),
[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md),
[`gr_resolve()`](https://elkronos.github.io/harnessr/reference/gr_resolve.md),
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md),
[`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md),
[`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md),
[`gr_validate_stage()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)

## Examples

``` r
fields <- gr_fields(design = "The study design",
                    n = gr_field("Participants", type = "integer"))
cl <- hr_mock_client(function(messages, params) {
  seen <- paste(vapply(messages, function(m) as.character(m$content), character(1)),
                collapse = " ")
  if (grepl("<studies>", seen, fixed = TRUE)) {
    "One randomised trial of 120 people [study 1]. Most people improved."
  } else {
    '{"design":"randomised trial","n":120,
      "design__quote":"We ran a randomised trial.",
      "n__quote":"We enrolled 120 people."}'
  }
})
f <- tempfile(fileext = ".txt")
writeLines("We ran a randomised trial. We enrolled 120 people.", f)
syn <- gr_synthesise(gr_extract(f, fields, client = cl), question = "Does it work?",
                     outline = c("Included studies" = "How many, of what design"),
                     client = cl)
#> [1/1] file1b0356b2d6f9.txt
#> Extracting 'file1b0356b2d6f9.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~18 tokens (0 chars removed by cleaning).
#> Segmenting with 'structural' (cap 900 tokens, overlap 90).
#> Reading with 'extract' (all|N+conflicts|none) over 1 chunk(s).
#> [1/1] Included studies

# "Most people improved." cites no study, so the check flags it. The model
# proposes to delete it, and the edit is kept because the text then passes.
editor <- hr_mock_client('{"edits": [{"op": "delete", "sentence": 3,
                                      "reason": "No study says it."}]}')
fixed <- gr_repair(syn, editor, max_rounds = 1)
fixed$changes[, c("op", "sentence", "status")]
#>       op sentence  status
#> 1 delete        3 applied
c(before = fixed$flagged_before, after = fixed$flagged_after)
#> before  after 
#>      1      0 
proposed <- gr_repair(syn, editor, mode = "suggest")
proposed$changes
#>   round     op sentence    status check                before after
#> 1     1 delete        3 suggested  <NA> Most people improved.  <NA>
#>              reason
#> 1 No study says it.
if (identical(proposed$changes$status, "suggested")) {
  accepted <- gr_accept_repairs(proposed, syn, rows = 1)
  accepted$text
}
#> [1] "## Included studies\n\nOne randomised trial of 120 people [study 1]. "
```
