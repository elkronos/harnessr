# The notes to show beside an answer

Returns the status, the reasons an answer is partial and the not-found
wording that [`print()`](https://rdrr.io/r/base/print.html) shows:
whether the answer is full, partial or not found, why it is partial, and
the sentence shown in place of the not-found marker.
[`print()`](https://rdrr.io/r/base/print.html) takes these words from
the same internal source, so the two agree. Use it where you show an
answer outside the console, in an app or a report.

## Usage

``` r
gr_answer_notes(answer)
```

## Arguments

- answer:

  A
  [gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md),
  from
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  or
  [`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md).
  Anything else is an error of class `gr_bad_answer`.

## Value

A list with these five elements, in this order:

- `status`:

  Character(1). `"partial"` when the answer is partial, else
  `"not_found"` when its text is the not-found marker, else `"full"`. A
  partial answer can be not found too: `not_found` says so.

- `partial`:

  Logical(1). `TRUE` when `answer$partial` is.

- `not_found`:

  Logical(1).
  [`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md)
  of the answer's text, the test
  [`print()`](https://rdrr.io/r/base/print.html) uses.

- `reasons`:

  Character. Why the answer is partial, one reason per element, as
  [`print()`](https://rdrr.io/r/base/print.html) lists them after
  "Partial because:". Empty for an answer that is not partial, and for a
  partial answer whose notes give no reason, where
  [`print()`](https://rdrr.io/r/base/print.html) says "see \$notes".

- `not_found_wording`:

  Character(1). The sentence
  [`print()`](https://rdrr.io/r/base/print.html) shows in place of the
  marker. It is "Not found in the document." only when the answer is not
  partial, its `signature` starts with `"all|"`, the mark of a strategy
  that reads every chunk (see
  [`gr_reader_signature()`](https://elkronos.github.io/harnessr/reference/gr_reader_signature.md)),
  and no
  [`gr_step_retrieve()`](https://elkronos.github.io/harnessr/reference/gr_step.md)
  left chunks out before the reader. Otherwise it is "Not found in the
  part of the document that was read." An answer from
  [`new_answer()`](https://elkronos.github.io/harnessr/reference/new_answer.md)
  has no signature unless you set one, so it always gets the second
  sentence. `NA` when the answer was found. The sentence does not say
  that the document lacks the answer when `partial` is `TRUE`. There the
  marker can mean that no answer came back at all, for example when
  every request failed (see `reasons`). Show the reasons in that case,
  not this sentence alone.

## Details

[`print()`](https://rdrr.io/r/base/print.html) also shows more than the
notes hold. When the model reports that the document contradicts an
assumption in the question,
[`print()`](https://rdrr.io/r/base/print.html) says so above the answer,
and the answer text is then the model's correction, not an answer to the
question. Check `answer$premise` for that (see
[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)).
The calls, cost, evidence locations and warnings are in the answer's own
fields.

## See also

[gr_answer](https://elkronos.github.io/harnessr/reference/gr_answer.md)
for the fields the notes come from,
[`is_not_found()`](https://elkronos.github.io/harnessr/reference/is_not_found.md),
[`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
[`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md),
section "Checking the answer"

## Examples

``` r
tr <- hr_trace()
full <- new_answer("Revenue was 45.2 million.", "my_reader", "What was revenue?",
                   chunks_used = 1L, trace = tr)
gr_answer_notes(full)$status
#> [1] "full"

# The model replied with the marker. With no signature set, the wording
# says only that the part read did not hold the answer.
none <- new_answer("NOT_IN_DOCUMENT", "my_reader", "What was revenue?",
                   chunks_used = 1:3, trace = tr)
gr_answer_notes(none)$not_found_wording
#> [1] "Not found in the part of the document that was read."

# A read whose every request failed: partial, with the marker for an answer.
# Here the marker means no answer came back, so show the reasons.
ch <- gr_segment(gr_example(), list(method = "sentence", max_tokens = 400))
#> Using cached ingestion for this document + settings.
#> Segmenting with 'sentence' (cap 400 tokens, overlap 0).
broken <- hr_mock_client(function(m, p) stop("no connection"))
bad <- gr_read(ch, "What was revenue?", broken, "stuff")
#> Reading with 'stuff' (all|1|none) over 2 chunk(s).
notes <- gr_answer_notes(bad)
notes$status
#> [1] "partial"
notes$reasons
#> [1] "first error: no connection"
```
