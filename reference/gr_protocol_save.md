# Save a protocol to a file, and read one back

Write a protocol down before the reading starts, share it with whoever
checks the work, and cite it with the results. `gr_protocol_save()`
writes it as JSON, which is exact and needs no extra package.

## Usage

``` r
gr_protocol_save(protocol, path)

gr_protocol_read(path)
```

## Arguments

- protocol:

  A
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md).

- path:

  File path. `gr_protocol_save()` replaces a file already there without
  asking, so give each version of a protocol its own file.
  `gr_protocol_read()` also accepts a JSON string.

## Value

`gr_protocol_save()` returns `path` invisibly; `gr_protocol_read()`
returns a `gr_protocol`.

## Details

The round trip is lossless for everything a protocol *is*, the search
included when one was given to
[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md).
`recipe` is the one thing it may not be: a `gr_recipe` object is written
as its name, because a file that pinned every clean and segmentation
setting would pin them, unannounced, for a reader on a different
version. Two outline sections with one heading cannot both be keys of
the file's outline, so the second is written as "Findings.1", with a
warning; give each section its own heading. Anything else attached to
the object (`p$notes <- ...`) is not written, and saving warns that it
is not.

The file is UTF-8 whatever the session's encoding, and is read as UTF-8.
A criterion with an accent or a symbol in it (the greater-than-or-equal
sign of "aged 18 or over") therefore survives a C locale or a Windows
session in a single-byte code page: in the file, in the criteria sent to
the screening model and in the audit report. If the decoded file
contains a NUL character, `gr_protocol_read()` stops with
`gr_bad_protocol` because cutting a line short could lose a criterion.
It stops the same way on a key a protocol does not have, such as
"exclusion" for "exclude".

## See also

[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md),
[`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md),
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "The protocol"

## Examples

``` r
p <- gr_protocols("bibliography")
f <- tempfile(fileext = ".json")
gr_protocol_save(p, f)
identical(gr_protocol_read(f)$question, p$question)
#> [1] TRUE
```
