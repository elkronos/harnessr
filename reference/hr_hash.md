# A stable hash of an R value

The SHA-256 hash, as 64 hex digits, of a deterministic serialisation of
`x` that carries names at every depth. The same value gives the same
hash in every session, on every platform and in every locale, so it can
name a cache entry or version a set of tasks.

## Usage

``` r
hr_hash(x, exact = TRUE)
```

## Arguments

- x:

  Any R value.

- exact:

  `TRUE`, the default, tells apart the values described above. `FALSE`
  hashes as earlier versions did.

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

Values that differ hash apart. A missing string is not the text `"NA"`,
a double is written in full where 15 digits do not give it back, an
empty vector is not an empty string, and names, dimensions and factor
levels all count. Each of these is written in a form that no other value
can spell, and a value that needed none of them hashes as it did before,
so keys made by an earlier version are still found. `exact = FALSE`
gives the earlier serialisation, in which those pairs shared a hash: use
it only to recompute a key that was stored before the change.

Attributes other than names, dimensions and factor levels are not
hashed, and a classed value such as a date goes in as
[`as.character()`](https://rdrr.io/r/base/character.html) prints it. An
environment, an S4 object or an external pointer goes in by its class
only, so two of one class hash alike: what one holds may change as it is
used, and a stored hash must not. Put what matters of it in a list. A
list is read at any depth. A 64-bit integer (class `integer64`) goes in
with every digit, whether or not 'bit64' is loaded and whatever `exact`
is. A date-time goes in as its instant, in UTC, whatever its time zone
or the session's. Numbers are written the same whatever
`options(OutDec)` and `options(scipen)` are, and text with no declared
encoding whose bytes are valid UTF-8 is read as UTF-8. The code of a
function goes in as [`deparse()`](https://rdrr.io/r/base/deparse.html)
writes it, with its numbers in full, which depends on the locale when
the code holds text that is not ASCII. A call, a formula or an
expression goes in as its code too, the same in every locale and whether
or not `options(keep.source)` is on.

The functions that take data turn 64-bit integers into ordinary numbers,
or into text when a number could not hold every digit. A value of that
class that an arm's function finds in its own surroundings is left as it
is, so convert it there.

## See also

[`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)

## Examples

``` r
hr_hash(list(a = 1, b = "x"))
#> [1] "b3fd7dc6a2430b1c04ea9130b7b95fada01f741dd5d6ba376a3c1dc2ce784eef"
identical(hr_hash(list(a = 1)), hr_hash(list(a = 1)))
#> [1] TRUE
```
