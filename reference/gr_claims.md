# The claims a table of studies supports

Turns an extraction table into statements about the *literature*, each
naming the studies it rests on. With these claims,
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
writes each section as an argument across studies and does not walk
through the rows one at a time.

## Usage

``` r
gr_claims(
  extraction,
  question = NULL,
  protocol = NULL,
  client = NULL,
  model = NULL,
  temperature = NULL,
  max_claim_tokens = 1600L,
  include_unclear = FALSE,
  trace = NULL,
  bib = NULL,
  effort = NULL,
  unverified = c("exclude", "include"),
  moderators = NULL,
  state_direction = FALSE
)
```

## Arguments

- extraction:

  A
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result, or a data frame shaped like its `$table`.

- question:

  The review question. Taken from `protocol` if omitted.

- protocol:

  A
  [`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md);
  its `question` is used when `question` is not given.

- client:

  An
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md).
  One is built from `model` if omitted.

- model, temperature, max_claim_tokens:

  Passed to the model call. `max_claim_tokens` is the reply limit for
  each call, and it also sets how many studies go into one: about
  `(max_claim_tokens - 400) / 40`. Raise it for fewer, larger batches.

- include_unclear:

  Keep rows with nothing extracted, and rows whose extraction was
  incomplete (status `"incomplete"`). Off by default, the same as
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).

- trace:

  An
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  to add this stage's calls to, or `NULL`. The calls are recorded on a
  trace of the stage's own, returned as `$trace`, and folded into
  `trace` when the stage ends, as in
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  and
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md).
  Its requests are held to the governor of `trace`, if it has one, less
  what `trace` has already spent (see
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)).

- bib:

  Which columns carry bibliographic identity, as in
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md):
  a named list of `citation`, `authors`, `year`, `title`, `venue`,
  `doi`. Those columns are withheld from the model, so a claim cannot
  attribute a finding to a name, and cannot be moderated by one.
  Omitted, only the conventional names are withheld. Pass the same `bib`
  to
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  and
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md).

- effort:

  Reasoning effort, or `NULL` (the default) to send none: one string, or
  a character vector named by stage, as `effort` in
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md).
  The calls here are labelled `claims.draw` and `claims.reconcile`, so
  `c(claims = "high")` covers both. Drawing claims takes judgement, so a
  higher effort is likelier to help here than at a stage that copies
  values out. The reasoning counts against the same reply limit, so a
  high effort can leave a batch's reply cut off, which is reported as
  such (`gr_claims_truncated`).

- unverified:

  What the claims prompt does with an extracted value whose quote did
  not verify, or that came with no quote (see
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md),
  "Verifying it"). `"exclude"` (the default) leaves it out of the
  prompt, so no claim rests on it, and lists it in `$unverified`;
  `"include"` shows it, marked unverified with the quote that was given.
  Either way each value shown carries its check and its quote. Only a
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result carries the quotes: a bare table's values are shown as they
  are, with no check, and nothing is left out. The default is untested:
  it follows the rule that a claim should rest on what the documents
  were found to say, and no benchmark has compared the two.

- moderators:

  The columns you expected, before reading, to explain a disagreement
  between studies: a character vector of column names, or `NULL` (the
  default) for none. A claim's moderator is "declared" when it is one of
  these, and is then tested with the others for multiplicity (Holm). Any
  other moderator the model names is "exploratory", and so is any split
  of one study against one. See "Moderators" below. Naming a column
  changes nothing that is sent.

- state_direction:

  `TRUE` to have the model state each claim's direction of effect when
  claims from several batches are reconciled, and to keep findings that
  differ in it apart. `FALSE` (the default) reads the direction from
  common English wordings only, and sends what was sent before the
  setting existed. See "Corpora too large for one prompt".

## Value

An object of class `gr_claims`:

- `claims`:

  One row per claim: `claim_id`, `claim`, `kind`, `moderator`,
  `moderator_status` (`"declared"`, `"exploratory"` or NA), `scope`,
  `n_support`, `n_contradict`, `sign_p`, `low_power`, `note`. `sign_p`
  is the exact two-sided sign test of the claim's direction tally,
  `n_support` of `n_support + n_contradict` studies: 5 of 5 gives
  0.0625. `low_power` is `TRUE` when the tally is 5 studies or fewer, so
  that no split of it can reach p \< 0.05. See "Direction of effect"
  below.

- `support`:

  Long: `claim_id`, `study`, `role` (`"supports"` or `"contradicts"`).
  Join it to `$studies` to reach documents and quotes. When the
  extraction carried its evidence, also `document_id`, `chunk_ids` and
  `pages`: where the study's verified values are in its document (chunk
  ids and pages comma-joined, or NA).

- `studies`:

  The rows the claims were drawn from, numbered.

- `dropped`:

  What verification removed, and why.

- `partial`:

  `TRUE` when some studies contributed nothing because their batch was
  cut off at the reply limit, failed, or was not sent for a call or cost
  limit.

- `lost`:

  The study numbers of those studies.

- `unmerged`:

  `TRUE` when claims from several batches could not be reconciled, so
  one finding may appear as more than one claim.

- `hidden`:

  The columns withheld from the model as bibliographic.

- `values`:

  Each extracted value of the studies, one row per study and field:
  `study`, `document`, `field`, `value`, `status` (`"verified"`,
  `"unverified"`, `"not reported"`, or `"unknown"` for a cell in the
  extraction's `unknown_fields`), `quote` (the verified quote, else the
  closest one given, else `NA`), and `document_id`, `chunk_id` and
  `page`, where that quote is in the document. Empty for a bare table,
  which carries no quotes.

- `moderators`:

  One row per claim that names a moderator: `claim_id`, `moderator`,
  `declared`, `exploratory`, `n_support` and `n_contradict` (the studies
  on each side that report it), `fisher_p`, `min_p` and `holm_p`. See
  "Moderators" below.

- `declared`:

  The `moderators` named in advance that the model was shown.

- `categories`:

  The categories the extraction's schema declares, a list by field.
  [`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
  reads a cell that holds one, such as `"not applicable"`, as a value.
  Empty for a bare table.

- `unverified`:

  The unverified values, listed apart: `study`, `document`, `field`,
  `value`, `quote` and `shown`, whether the prompt showed them
  (`unverified = "include"`).

## Checks on each claim

Every study number a claim names is verified against the table, exactly
as a `[study N]` marker in finished prose already is, and against the
batch the claim was drawn from: a claim may only name studies its call
was shown. A number that fails either is dropped and counted in
`$dropped`, a claim left with no supporting study is dropped entirely,
and a `moderator` naming a column the model was not shown is cleared: it
is an invented explanation for a real disagreement. The check also
clears a moderator that does not tell the two sides of a contested claim
apart by counting: a column the table does not report for the studies on
one side, a value reported on both sides, or numbers whose ranges
overlap. `$dropped` records each removal, so you can tell a claims table
that verification thinned from a thin literature.

The study numbers are the same ones
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
cites, because both derive them from one function. A claim resting on
study 3 and a sentence citing `[study 3]` point at the same row by
construction.

## Corpora too large for one prompt

The studies are batched, and claims are then reconciled across batches
in one further call that sees only the text of each claim. Without it a
claim holding across the whole corpus comes back once per batch with
disjoint support, which reads as several narrow claims instead of one
broad one. The reconcile pass may only group claims that already exist:
a claim it does not place stays as a claim of its own. If it cannot run
(a call or cost limit, a failed or cut-off reply, a reply that is not a
list of groups, or more claims than fit one prompt), the claims are kept
unmerged, with a warning, and `$unmerged` is `TRUE`.

The reconcile pass cannot check meaning. A merged claim keeps one
member's wording and the union of every member's studies, so if the
model groups two claims that say different things, the studies behind
one are listed as supporting the other's wording. `gr_claims()` refuses
two such errors by reading words: findings that point different ways,
and claims naming different populations (adults, children, adolescents,
infants, older people, women, men, students), read from the claim and
its scope, are kept apart whatever the reply grouped, with a warning
(`gr_claims_kept_apart`) and a `note`. A finding is read on three axes:
whether it states no effect ("has no effect on Y", "did not improve Y",
"ineffective"), whether it names a benefit or a harm ("improves",
"harms"), and whether it names a rise or a fall ("raises", "reduces").
Two findings are kept apart when one states no effect and the other one,
or when both speak to the same axis and differ. "Improves depressive
symptoms" and "reduces depressive symptoms" stay together, since a fall
can be a benefit; for the same reason "improves Y" and "reduces Y" are
not told apart. The words are English and the lists short: they read
common wordings only. "Gave no additional benefit" or "was the same with
or without it" is not read as no effect, and a population outside the
list is not recognised, so a merge they do not catch is still possible,
and opposite findings can end up under one wording. Look for
`merged with` in `note` to see what was merged. The merged claim takes
the wording of the member most studies support, then the one fewest
contradict, then the first in a fixed order, not the longest, so the
result does not depend on the order of the table. Its `note` names every
other wording it absorbed so that it can be seen, and a group mixing
claims of different `kind` is warned about.

With `state_direction = TRUE` the reconcile reply also states how each
claim's effect points: a benefit, a harm, a rise, a fall, none, mixed or
unclear. Two findings with different readings are kept apart, whatever
their wording, and two with the same reading are not parted by the words
they use. A benefit or a harm beside a rise or a fall can be one
finding, so there the words decide, as above. A finding whose reading is
unclear, missing or given twice with two answers is merged only with one
worded the same. Claims of other kinds have no direction, and are merged
as before. The reading is the model's own: nothing checks it, and how
often it is right has not been measured. It adds no request, only a
longer reply to the one that reconciles the batches, so with a single
batch the setting does nothing. The check for contradicted citations
(`$contradictions` of
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md))
reads the write-up's sentences by the word lists alone, with or without
it.

A batch is limited by the reply as well as by the context window,
because the reply names every study it uses: with the default
`max_claim_tokens` a batch holds about 30 studies. A batch whose reply
is cut off, or whose call fails, is reported with the number of studies
it held rather than passed over.

## Direction of effect

A claim's tally is a direction-of-effect count: how many of the studies
it names point its way. Each claim carries the exact sign test of that
count, the binomial probability of a split at least as uneven if each
study were as likely to point either way (`sign_p`, two-sided), and
claims are ranked by it, lowest p first, wherever they are ranked
([`print()`](https://rdrr.io/r/base/print.html), and the sentence budget
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
gives each claim). A two-sided test is as small for a tally against the
claim as for one in its favour (1 of 9 gives 0.039, below 5 of 5 at
0.0625), so a claim that more of its studies contradict than support
ranks after every other claim, the least contradicted of those first.
Ranking by the number of studies would put a contested 3-to-3 claim
above an agreed 5-of-5 one. A sign test is weak: with 5 studies or fewer
no split, however even or uneven, can reach p \< 0.05, and
[`print()`](https://rdrr.io/r/base/print.html) warns of low power. Read
such a tally as a count of directions, not as evidence of an effect or
of none. This is vote counting by direction of effect, with the sign
test on the direction tally.

## Moderators

A moderator is kept only when it separates a claim's supporting studies
from its contradicting ones (see "Checks on each claim"). Kept, it is
tested. `fisher_p` is Fisher's exact test, two-sided, of the 2 x 2 table
of side (supports, contradicts) against which side's values a study has;
`min_p` is the smallest p a table with those margins can give. Since a
kept moderator splits the studies perfectly, the two are equal: the test
says how much a split that clean can show with that few studies. One
study on each side gives p = 1, so a 1-vs-1 split is always
"exploratory". For the moderators named in `moderators`, `holm_p`
adjusts `fisher_p` for their number by Holm's method; an exploratory
moderator has none, since the number of columns the model looked through
is not known. The writing prompt marks an exploratory moderator as such.

These are between-study comparisons of direction, not tests of an
interaction on effect sizes. Assess each moderator you rely on against
the ICEMAN items for effect modification; harnessr scores none of them,
and lists them, with what it reports on each, in the audit report:

- Is the effect modification based on comparison within studies rather
  than between them? (Here it is between studies.)

- Was the moderator specified before the analysis? (`declared`.)

- Was the direction of the effect modification hypothesised in advance,
  and correctly?

- Does a test for interaction suggest that chance is an unlikely
  explanation? (`fisher_p` tests directions only.)

- Was only a small number of moderators tested, or was the number
  allowed for? (`holm_p`, over the declared ones.)

- For a continuous moderator, were arbitrary cut points avoided?

- Is the effect modification consistent across related outcomes?

## References

Boon, M. H. and Thomson, H. (2021). The effect direction plot revisited:
application of the 2019 Cochrane Handbook guidance on alternative
synthesis methods. *Research Synthesis Methods*, 12(1), 29-33.
[doi:10.1002/jrsm.1458](https://doi.org/10.1002/jrsm.1458)

Campbell, M. and others (2020). Synthesis without meta-analysis (SWiM)
in systematic reviews: reporting guideline. *BMJ*, l6890.
[doi:10.1136/bmj.l6890](https://doi.org/10.1136/bmj.l6890)

Schandelmaier, S. and others (2020). Development of the Instrument to
assess the Credibility of Effect Modification Analyses (ICEMAN) in
randomized controlled trials and meta-analyses. *Canadian Medical
Association Journal*, 192(32), E901-E906.
[doi:10.1503/cmaj.200077](https://doi.org/10.1503/cmaj.200077)

## See also

[`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md)
to derive sections from these claims,
[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
to write from them,
[`gr_gaps()`](https://elkronos.github.io/harnessr/reference/gr_gaps.md)
for what they do not cover,
[`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
for the `claims` schema they want as input,
[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md),
section "Writing from claims instead of from rows"

## Examples

``` r
tab <- data.frame(
  document = c("a.pdf", "b.pdf"), status = "ok", duplicate_of = NA_character_,
  n_filled = 2L, n_unverified = 0L, conflicts = NA_character_,
  design = c("randomised trial", "cross-sectional"),
  finding = c("supports", "contradicts"), stringsAsFactors = FALSE)

cl <- hr_mock_client(function(messages, params) paste0(
  '{"claims":[{"claim":"The effect appears in trials but not in surveys.",',
  '"kind":"finding","supported_by":[1],"contradicted_by":[2],',
  '"moderator":"design","scope":"one trial, one survey"}]}'))

cm <- gr_claims(tab, question = "Does it work?", client = cl)
cm$claims[, c("claim", "moderator", "n_support", "n_contradict")]
#>                                              claim moderator n_support
#> 1 The effect appears in trials but not in surveys.    design         1
#>   n_contradict
#> 1            1
cm$support
#>   claim_id study        role
#> 1        1     1    supports
#> 2        1     2 contradicts
```
