# Subsetting a reference frame gives a plain data frame

The default `[` on a data frame subclass keeps the class and drops every
other attribute, so a subset would claim to be a `gr_reference_frame`
without its `of`, `frame_n`, `screened_n` and `seed`. This method
returns a plain data frame, so
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
cannot mistake a subset for a full reference frame.

## Usage

``` r
# S3 method for class 'gr_reference_frame'
x[...]
```

## Arguments

- x:

  A `gr_reference_frame`.

- ...:

  Passed to the data frame method.

## Value

A plain data frame.

## Examples

``` r
tab <- data.frame(document = c("a.pdf", "b.pdf"),
                  decision = c("include", "exclude"), reason = "screened")
screening <- structure(list(table = tab), class = "gr_screening")
ref <- gr_reference(screening, n = 2, of = "all", seed = 1)
first <- ref[1, , drop = FALSE]
# The original sample size describes the complete frame only.
stopifnot(inherits(ref, "gr_reference_frame"), attr(ref, "frame_n") == 2L,
          identical(class(first), "data.frame"), is.null(attr(first, "frame_n")))
```
