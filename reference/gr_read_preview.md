# Preview one document question without sending it

`gr_read_preview()` uses the saved source metadata and your settings. It
does not open the original file, read passages or call a model. Print
the result for a short explanation or inspect its fields.

## Usage

``` r
gr_read_preview(sources, source, question, spec)

gr_check_preview(
  preview,
  sources,
  source,
  question,
  spec,
  ...,
  allow_local = FALSE
)
```

## Arguments

- sources:

  An unchanged object from
  [`gr_prepare_sources()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  in a trusted R session. Use the same object for both steps.

- source:

  Name of one prepared source.

- question:

  One nonblank question.

- spec:

  A
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  for the built-in `"stuff"` reader. Set `model` and
  `on_overflow = "error"`. Use a plain text answer, the built-in
  heuristic tokenizer and at most one fixed effort.

- preview:

  The result of `gr_read_preview()` for these inputs.

- ...:

  Reserved. Name `allow_local` in full.

- allow_local:

  Set to `TRUE` to check the file and assemble the request locally this
  time. By default the check stops before reading the file.

## Value

A `gr_read_preview` list. The source, its location and question use
hashes. The model ID is visible. Keep the record private if these values
could identify your inputs. The `call` field is from
[`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md).
Only a local check fills in the request hash and input count. Missing
prices leave the estimate unknown. When an HTTP client would send a
reasoning model a higher output limit than the one you set, the printed
text gives that limit and, once checked, the cost at it.

## Details

`gr_check_preview()` needs fresh permission to read locally on every
call. It compares the preview with the current inputs, checks the
original file against the saved revision and assembles the prompt in
memory. It stops if any passage would be left out or the requested
output limit would have to shrink. The token count is an estimate.

Neither step takes a client, sends text, issues requests or grants
permission to
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md).
A separate read has its own client, budget and settings. An offline
check cannot predict provider behaviour, retries or whether a governor
will admit a request.

## See also

[`gr_prepare_sources()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
for the sources,
[`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
with the chunks of
[`gr_source_chunks()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
to send the question,
[`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md),
[`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md),
[`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md),
section "Check a question before sending any text"

## Examples

``` r
f <- tempfile(fileext = ".txt")
writeLines("Keep the leading zeros in 0017.", f)
sources <- gr_prepare_sources(c(invoices = f))
client <- hr_mock_client()
spec <- gr_read_spec("stuff", model = "mock-model", on_overflow = "error")
question <- "Which digits should I keep?"
plan <- gr_read_preview(sources, "invoices", question, spec)
print(plan)
#> One question and one prepared passage. Stop if they do not fit.
#> Fixed model mock-model, effort omitted, at most 1500 output tokens.
#> File and fit unchecked. Use gr_check_preview() to check locally.
#> Cost unknown until a local check.
#> Local only. Nothing sent. No spending approved.
check <- gr_check_preview(plan, sources, "invoices", question, spec, allow_local = TRUE)
print(check)
#> One question and one prepared passage. Stop if they do not fit.
#> Fixed model mock-model, effort omitted, at most 1500 output tokens.
#> Checked locally. About 99 input tokens.
#> Estimated cost at the output limit is 0 US dollars for one request.
#> Prices as of 2026-12.
#> Local only. Nothing sent. No spending approved.
length(client$calls())
#> [1] 0
unlink(f)
```
