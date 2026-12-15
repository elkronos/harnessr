# A stable hash of an R value

The SHA-256 hash, as 64 hex digits, of a deterministic serialisation of
`x` that carries names at every depth. The same value gives the same
hash in every session, on every platform and in every locale, so it can
name a cache entry or version a set of tasks.

## Usage

``` r
hr_hash(x)
```

## Arguments

- x:

  Any R value.

## Value

One string of 64 hex digits.

## Details

The serialisation follows the package's older hash with two differences.
A function's environment goes in under its own name, so the package's
functions hash as harnessr's. And the digest is of the UTF-8 bytes of
the joined parts, so a string's declared encoding cannot change the
hash. xxhash64, the older key, was too short to rule out a collision
over a long-lived response cache. When digest is not installed a pure-R
hash is used instead. Never `NA`.

## See also

[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)

## Examples

``` r
hr_hash(list(a = 1, b = "x"))
#> [1] "b3fd7dc6a2430b1c04ea9130b7b95fada01f741dd5d6ba376a3c1dc2ce784eef"
identical(hr_hash(list(a = 1)), hr_hash(list(a = 1)))
#> [1] TRUE
```
