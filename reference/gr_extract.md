# Extract a typed schema from many documents

The corpus counterpart to
[`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md):
applies one extraction schema to every document and returns a tidy
table, one row per document and one column per field, with a separate
long table saying where every value came from.

## Usage

``` r
gr_extract(
  sources,
  fields,
  goal = NULL,
  recipe = "research",
  client = NULL,
  store = NULL,
  resolve = c("first", "model", "vote"),
  require_quote = FALSE,
  on_error = c("continue", "stop"),
  max_total_usd = NULL,
  max_total_calls = NULL,
  keep_answers = FALSE,
  recursive = FALSE,
  trace = NULL,
  agreement_columns = FALSE,
  require_sign = FALSE,
  ...
)
```

## Arguments

- sources:

  As
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md):
  file paths, a directory, or raw text, and additionally a
  [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  result. Pass the screening object, not `screened$included`: only the
  object carries the search forward, so
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  can show it and the bibliographic fields the export supplied are
  joined to the table.

- fields:

  A
  [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  schema, or a
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md).
  A protocol carries its own schema, question and recipe, so passing one
  is the same as passing its three parts.

- goal:

  One sentence of context for the extraction, such as "screening trials
  for a review of statins in primary prevention". It sharpens judgement
  calls about what counts as the primary outcome; it does not decide
  what is collected, because `fields` does that. Defaults to a neutral
  instruction.

- recipe:

  The ingest and segmentation to use. The reader is always `extract`,
  whatever the recipe says, and a `reader =` override in `...` is an
  error. The default, `"research"`, cleans with the `"academic"` preset,
  which removes figure and table captions, and the reference list with
  all that follows it, before the model reads the text. A value stated
  only in a caption or in an appendix after the references then looks
  like one the document does not report. To keep them, pass
  `clean = "standard"`.

- client, store, on_error, max_total_usd, recursive:

  As
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
  Set `store` for a long run: an interrupted extraction resumes instead
  of restarting.

- resolve:

  What to do when two parts of one document give different values for
  the same field. `"first"` (default) takes the earlier one and records
  the disagreement in the `conflicts` column, costing nothing. `"model"`
  spends one extra call per disagreeing field to adjudicate, and the
  table gains a `model_picks` column naming each field whose value that
  call chose. A model's pick is advisory: no validation against people's
  judgements backs it, so check each one against its quote. If that call
  fails, or a request limit is reached before it can be made, the first
  value is kept, as with `"first"`, and a warning (in the row's
  `summary$warnings`) names the field. If it chooses none of the values,
  the first value is kept but is not verified, so `n_unverified` counts
  it and `require_quote` drops it. `"vote"` takes the value the most
  chunks gave, for no extra call; a tie goes to the earliest of the tied
  values, as `"first"` would choose, and the disagreement is still
  recorded. Two spellings of one string (case, quote marks, a trailing
  full stop) are one value, not a disagreement.

- require_quote:

  Discard any value that is not verified: one with no quote, a quote
  that is not verbatim in the chunk it cited, or a quote that does not
  state the value (see "Verifying it" below). Off by default: an
  extracted value is never thrown away unless you ask, and
  `n_unverified` counts the unverified values instead. Turn it on for a
  protocol that says no quote, no datum.

- max_total_calls, trace:

  As
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).

- keep_answers:

  Keep the underlying
  [gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)
  objects in `$answers`. They hold every chunk's source text, so for a
  large corpus they can exhaust memory; the tables do not need them.

- agreement_columns:

  Add two columns per field to `table`, after the field columns:
  `<field>_agreement`, how many of the chunks that reported the field
  give its most common value, of all that reported it (`"2/3"`), and
  `<field>_conflict`, `TRUE` when they gave more than one value. `FALSE`
  by default, which leaves the table as it was; it changes no request. A
  field no chunk reported has agreement `NA` and conflict `FALSE`.
  Untested.

- require_sign:

  Treat a number as not verified when its quote gives it with the other
  sign only, such as 0.41 for a quoted "-0.41". Off by default: the
  mismatch is then a warning in the row's `summary$warnings` (class
  `gr_extract_sign_mismatch`) and in the answer's `notes$sign_mismatch`,
  and the value still counts as verified. A quote that says in words
  that the figure is a fall ("fell by 0.41", "a reduction of 0.41") is
  no mismatch. A fall word said of something else ("lower back pain")
  excuses nothing.

- ...:

  Recipe overrides, as in
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).
  `max_tokens =` sets how many chunks each document is cut into, and so
  how many calls it costs.

## Value

An object of class `gr_extraction`:

- `table`:

  One row per document: `document`, one column per field in the schema
  and of that field's type, then `n_filled`, `n_unverified`,
  `unknown_fields`, `conflicts`, `status`, `duplicate_of`, `error` (with
  `agreement_columns = TRUE`, a `<field>_agreement` and a
  `<field>_conflict` column for each field after the field columns; with
  `resolve = "model"`, a `model_picks` column after `error`: the fields
  whose value a model call chose, comma-separated, or `NA` when none
  was). `unknown_fields` names the fields whose empty cell in that row
  is unknown and not a finding, comma-separated, or `NA` when there is
  none: a value was given that could not be read as the field's type
  ("120 (60 per arm)" in an integer field), or was discarded by
  `require_quote = TRUE`, or a request failed or was refused by a limit
  and the field may sit in the part that was not read.
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  leaves those cells out. `status` is the run status from `summary`,
  except that a document some of whose extraction requests failed is
  `"incomplete"` (or `"failed"` if all did), and one whose extraction
  requests all succeeded is not `"failed"` for another request's
  failure; see the section on `NA` below. A document whose cleaned text
  repeats one already read is not read again (see
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)),
  so `subset(x$table, is.na(duplicate_of))` is the set of distinct
  documents.

- `evidence`:

  Long form, one row per supported cell: `document`, `document_id`,
  `field`, `chunk_id`, `page`, `section`, `quote`, `verified`, `match`.

- `fields`:

  The schema, so the table can be read without it.

- `summary`:

  The per-document run summary from
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  including calls, tokens, cost and seconds.

- `answers`:

  The `gr_answer` objects, when `keep_answers = TRUE`.

- `trace`,`store`:

  As
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md).

- `max_total_usd`:

  Only when the total spending limit did not act: `Inf` when it was
  switched off, `NA` when the model has no price.

## NA means two different things

A cell is `NA` either because the document was looked at and does not
report that field, or because the document was never successfully read.
The `status` column tells them apart: "not reported" is a finding you
can publish, and "failed" is a job you have to redo. Filter an
extraction table without checking `status` and a failed read passes for
"not reported".

A document where some of the extraction requests failed is
`"incomplete"`, with the count in `error`: the values it has are real,
but an `NA` there may sit in a part of the document that was never read,
so it is unknown rather than not reported. A document where every
request failed is `"failed"`. A failed request outside extraction, such
as the adjudication `resolve = "model"` asks for (the first value is
then kept) or a `contextual` header (the excerpt is read without it),
leaves the document `"ok"`: every excerpt was read. `error` names such a
failure unless the pipeline recorded it as recovered.

## Cost

One call per chunk per document: every chunk is read, because a schema
field can be answered by a sentence anywhere in the paper and a
retrieval step that looked at the top eight chunks could miss it.
Reconciliation is free unless a document contradicts itself. Cut the
cost by segmenting more coarsely (`max_tokens =`), not by looking at
fewer chunks.

## Verifying it

`gr_extract()` asks the model for the sentence behind every filled cell
and checks that sentence against the text of the chunk it was attributed
to (the document's own text, never a header or rewrite a model added to
the chunk). It must also carry the value: a number must be one of the
numbers the sentence states, the sentence must not start or end inside a
word, and a one-word fragment supports only a value it spells. A number
counts when the sentence writes it in one of these forms: "1,204", "1
204", "0,45", a middle-dot decimal point (U+00B7, as the Lancet prints
"0.84"), "3.2 x 10^-5", "1.2 million" or "\$1.2 bn", "\$1.2 B" (a letter
after a number counts as a scale unless the field or the sentence shows
that it is a unit; see
[`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md)),
"half a million", "54%" or "Fifty-four percent" for 0.54, "a quarter",
"one in five", "two and a half", and English number words
("Twenty-four", "three"). One figure with a dot and three digits after
it, such as "1.204", can be read both ways: it supports 1.204 and, as
many European papers write thousands, 1204. Look at the quote where a
value could be a thousand times too large. A word that is not a numeral
counts only where it counts something: "no deaths" and "none" state
zero, "no difference" does not, and "the first visit" states no 1. A
quotation in Spanish, Portuguese, French, Italian, German or Dutch is
read with that language's number words instead ("veinticuatro",
"vierundzwanzig", "1,2 millions"). A quotation in a script whose number
words are not read (Cyrillic, Greek, Arabic and the like) that states no
number that can be read is only checked for being in the chunk. A
quotation made of several passages (separate lines, bullets,
"[...](https://rdrr.io/r/base/dots.html)") is checked passage by
passage, and what an elision leaves out, or what lies between two
passages that follow each other within one sentence, may not be a
negation. Unless `require_quote = TRUE`, a value that fails stays: a
paraphrase stays in `$evidence` with `verified = FALSE` and the fraction
of it that did match in `match`, and a real sentence that does not carry
the value shows `verified = FALSE` with `match = 1`. If several parts of
a document give the same value, it is cited with the best quote any of
them gave. A string field that comes back "None" or "N/A" is kept only
when its quote verifies and says so itself ("Conflicts of interest:
None."); otherwise it is the model reporting nothing, and so is not a
value, and a real value from another part of the document replaces it.

The check establishes that the sentence states the number. It does not
establish that the number counts what the field describes: "The dose was
240 mg daily." verifies `n = 240` as readily as "240 patients were
randomised." does, and so does a quotation that joins such a sentence to
another with "[...](https://rdrr.io/r/base/dots.html)". If that matters,
read the `quote` as well as `verified`.

A number that a scale follows ("\$1.2 B", "3.4 million", "12k") supports
a value only at the scale the field asks for, by `scale` of
[`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md)
or in its description: 1.2 for a field in billions, 1200 for one in
millions, and 1200000000 for one that names no scale. The same amount at
another scale, such as 1.2 or 1200 for that last field, stays,
unverified, and a warning (in the row's `summary$warnings`, class
`gr_extract_scale_mismatch`) names the field. A value that is the amount
at no scale, such as 120, stays unverified and is counted without that
warning. A letter that nothing shows to be a unit counts as a scale here
too. The check sees only a scale at the number: where it stands
elsewhere, as "USD millions" above a column of a table does, a quote of
"1.2" supports 1.2 whatever scale the field asks for.

`n_unverified` counts the cells in that row whose value could not be
tied to a verbatim span, either because no quote was given, or because
the quote is not in the chunk or does not carry the value. It also
counts a field left empty because the value given for it could not be
read as the field's type ("120 (60 per arm)" or "3 million" for an
integer, "unclear" for a boolean; see
[`gr_field()`](https://elkronos.github.io/harnessr/reference/gr_field.md)):
the document may well report it, so it is not listed as not reported.
Check that column before you rely on a table: `n_unverified` of zero
means every value in the row can be pointed at in the document. A row
where it is above zero may still be right; it is unaudited, and the
answer is marked `partial` to say so. `require_quote = TRUE` turns the
count into a policy and drops those values instead.

See
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
for the same check on a single answer.

## Citing a value

In descending order of how long it stays true: the `quote`, which is
verbatim text and findable in the document whatever anyone changes;
`page` and `section`, which come from the document itself and are
resolved per span, not per chunk, so a quote is credited to the page it
is on; `document_id`, the hash of the cleaned text, which is the same in
every run and on every machine.

`chunk_id` is none of those. It numbers the pieces the document was cut
into for *this* segmentation, so re-running with a different
`max_tokens` makes chunk 7 a different piece of text. It is a pointer
inside one run, useful for going back to `$answers`, and not a reference
to publish.

`gr_extract()` does not guess a document's title or authors from its
filename or first lines. Such a guess fails without warning on
preprints, reports and scanned documents. Ask for them the same way as
everything else: `gr_fields(title = , authors = , year = , doi = )`.
Each comes back with the sentence it was taken from and a check that the
sentence is in the document.

## See also

[`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
and
[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md)
for the schema,
[`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
to compare the table with another, such as a person's,
[`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md)
and
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
for the next stages,
[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
to show each value with its quote,
[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
[`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md),
[`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Extraction"

## Examples

``` r
fields <- gr_fields(
  design = "The study design",
  n      = gr_field("Number of participants", type = "integer")
)

# A mock that fills the form, so the example runs offline.
cl <- hr_mock_client(function(messages, params) {
  '{"design":"randomised controlled trial","n":120,
    "design__quote":"We ran a randomised controlled trial.",
    "n__quote":"We enrolled 120 participants."}'
})

f <- tempfile(fileext = ".txt")
writeLines("We ran a randomised controlled trial. We enrolled 120 participants.", f)

x <- gr_extract(f, fields, client = cl)
#> [1/1] file1b2649f76d17.txt
#> Extracting 'file1b2649f76d17.txt' with the 'txt' extractor.
#> Ingested 1 block(s), ~22 tokens (0 chars removed by cleaning).
#> Segmenting with 'structural' (cap 900 tokens, overlap 90).
#> Reading with 'extract' (all|N+conflicts|none) over 1 chunk(s).
x$table[, c("document", "design", "n", "n_unverified", "status")]
#>               document                      design   n n_unverified status
#> 1 file1b2649f76d17.txt randomised controlled trial 120            0     ok
x$evidence[, c("field", "quote", "verified")]
#>    field                                 quote verified
#> 1 design We ran a randomised controlled trial.     TRUE
#> 2      n         We enrolled 120 participants.     TRUE
```
