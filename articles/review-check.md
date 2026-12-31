# Checking a review against people

A model that screens a folder or fills a table gives you a decision for
each document. It does not tell you how often the decision is wrong. To
find that out, a person does part of the work again without seeing the
model’s answer, and you compare the two. harnessr has the parts for
that:

- a sheet for the screening, how large it must be, and what it lets you
  say about recall;
- a rule for stopping a ranked screening before the end;
- the work of several reviewers, and what to do where they disagree;
- a sheet for the extracted table, and its agreement with a person’s.

[`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md)
runs the review these checks belong to. The checks work on any table
with the right columns, so you can use them on a screener or an
extractor of your own as well.

## Check a review: the sheet a person fills in

These are the three steps for a screening of your own. `screened` is
what
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
returned:

``` r

# 1. Write a sheet: every record the screener kept, and 60 of those it excluded. "Recall
#    against a target" below says how many your target needs.
gr_reference(screened, n = 60, of = "stacked", seed = 1, path = "check.csv")

# 2. A person opens check.csv, reads each record and writes include or exclude in the
#    column human_decision.

# 3. Read the sheet and compare.
gr_calibrate(screened, "check.csv")
```

The sheet does not say what the screener decided, so the person cannot
follow it. Do not add the decision to the file, and do not sort the rows
by it.

The numbers below come from a made-up screening of 412 records, and the
people’s decisions are made up too. They show how to read the results
and say nothing about any model.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE)

# 340 records discarded, 60 included and 12 left unclear.
big <- structure(list(table = data.frame(
  document = sprintf("rec%03d.pdf", 1:412),
  decision = c(rep("exclude", 340), rep("include", 60), rep("unclear", 12)),
  stringsAsFactors = FALSE)), class = "gr_screening")
```

## What a sample can tell you

The frame you sample from limits what the sample can measure. A sample
of exclusions contains no kept records, so sensitivity would compute to
0% and specificity to 100%. Both figures come from the frame and say
nothing about the screener, so
[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
reports what the frame supports and refuses the rest.

[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
stores the frame as a column in the CSV. R attributes are lost when a
table is saved as CSV, and a column is still there when you read the
file back. In a blind sheet the column is an opaque key, so the person
filling it in cannot tell from it what the model decided. The CSV is
UTF-8 with a byte-order mark, so Excel opens accented names intact.

A sample drawn from everything screened (`of = "all"`) supports the
rest. This one is the eight-record example from
[`?gr_calibrate`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md):

``` r

tab <- data.frame(document = paste0("d", 1:8, ".pdf"),
                  decision = c("include", "include", "unclear", "exclude",
                               "exclude", "exclude", "include", "exclude"),
                  stringsAsFactors = FALSE)
ref <- data.frame(document = paste0("d", 1:8, ".pdf"),
                  human_decision = c("include", "exclude", "include", "exclude",
                                     "exclude", "include", "include", "exclude"),
                  stringsAsFactors = FALSE)
cal <- gr_calibrate(structure(list(table = tab), class = "gr_screening"), ref,
                    of = "all")
cal
#> <gr_calibration> 8 hand-screened row(s), 4 eligible
#>   sampled from: all (8 of 8 screened)
#>   sensitivity (as deployed)       75.0%  [30.1%, 95.4%]  n=4
#>   sensitivity (strict include)    50.0%  [15.0%, 85.0%]  n=4
#>   specificity                     75.0%  [30.1%, 95.4%]  n=4
#>   deferred to a person            12.5%  [2.2%, 47.1%]  n=8
#>   reading avoided                 50.0%  [21.5%, 78.5%]  n=8
#>   screener    eligible  not eligible
#>   include            2             1
#>   unclear            1             0
#>   exclude            1             3
#>   agreement, kept (include + unclear) vs excluded:
#>     kappa     0.50  [--, --]
#>     PABAK     0.50  [-0.18, 0.86]
#>     AC1       0.50  [--, --]
#>     PI 0.00, BI 0.00
#>     (no kappa or AC1 interval: Only 8 record(s); the kappa and AC1 intervals need at least 10.)
#>   agreement, strict include vs the rest:
#>     kappa     0.25  [--, --]
#>     PABAK     0.25  [-0.39, 0.73]
#>     AC1       0.26  [--, --]
#>     PI -0.12, BI -0.12
#>     (no kappa or AC1 interval: Only 8 record(s); the kappa and AC1 intervals need at least 10.)
#>   recall 75.0%  (exact: every screened record was judged)
#>   eligible records excluded: about 1 of 4; 95% upper bound 1
#>   recall target 95.0% at 95% confidence: not met
#>   (recall is relative to the reference: the share of the records the person
#>    judged eligible that the screener kept, not of every eligible study; a
#>    study the reference missed is not counted)
#>   ! 1 eligible study was excluded by the screener:
#>       d6.pdf
#>   ! only 4 eligible studies in the sample. Every rate above rests on
#>     those 4 observations, which is why the intervals are as wide as they are.
#>     Hand-screen more before quoting a figure.
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
counts `"unclear"` as a deferral to a person, not as a miss. A record
the screener could not settle goes to a person, and counting it as a
failure would penalise the screener for passing a hard case to a person.
It reports two sensitivities:

- Sensitivity as deployed is the share of eligible studies kept, by
  `"include"` or by `"unclear"`. A shortfall here is permanent.
- Strict sensitivity is the share actively included.

The gap between them is the reading you still have to do. The “deferred
to a person” line is the rate of `"unclear"` decisions, with its
interval, and `cal$decisions` holds the 3x2 counts behind all of it.

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
reports no accuracy, and kappa only beside other statistics. At a
realistic inclusion rate, a screener that excluded everything scores
about 95% accurate and finds nothing.

`cal$agreement$kept` measures agreement on the decision sensitivity
uses, kept (include or unclear) against excluded, and
`cal$agreement$strict` gives strict include against the rest. Each table
holds:

- Cohen’s kappa, which is agreement beyond what chance would give;
- PABAK and Gwet’s AC1, two versions of kappa that move less when one
  decision is rare. All three have intervals;
- the prevalence index, which says how uneven the two decisions are, and
  the bias index, which says how much more often one rater includes than
  the other;
- sensitivity and specificity;
- the share of the screener’s kept records (PPV) and excluded records
  (NPV) the person agrees with.

[`?hr_agreement`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
gives the formulas. With a few eligible records in a hundred, kappa
moves with prevalence as much as with agreement:

``` r

cal$agreement$kept$stats
#>             statistic estimate      lower     upper
#> 1  observed agreement     0.75  0.4092754 0.9285208
#> 2               kappa     0.50         NA        NA
#> 3               PABAK     0.50 -0.1814491 0.8570416
#> 4                 AC1     0.50         NA        NA
#> 5    prevalence index     0.00         NA        NA
#> 6          bias index     0.00         NA        NA
#> 7         sensitivity     0.75  0.3006418 0.9544127
#> 8         specificity     0.75  0.3006418 0.9544127
#> 9                 PPV     0.75  0.3006418 0.9544127
#> 10                NPV     0.75  0.3006418 0.9544127
```

`cal$agreement$kept$paradox` is `TRUE` when the prevalence index is
above 0.8 in absolute value. There, kappa reflects prevalence more than
agreement. The kappa interval is a percentile bootstrap over documents,
B = 2000, under a fixed seed, so the same sample gives the same interval
and the session’s random stream is untouched;
`cal$agreement$kept$bootstrap` holds B and the seed. The AC1 interval
uses Gwet’s variance for AC1. If the screener and the person agree on
every record, disagree on every record, or the sample holds fewer than
10 records, as here, the kappa and AC1 intervals are left empty with a
`note` saying why, instead of a zero-width interval such as \[1.00,
1.00\].

The intervals on the rates are Wilson score intervals, which stay
sensible at zero and one, where the Wald interval has no width.
`$adequate` says when the sample is too small to support a claim. The
bar depends on the frame:

- In a sample of everything screened, sensitivity needs enough eligible
  studies (`min_positives`, 10 by default).
- In a sample of one stratum (exclusions, or kept records), the interval
  must be no wider than 10 points, or the whole stratum judged.

`$missed` lists the studies the screener discarded and a person did not.
Read it before any rate: each row is a study the review would have lost.

## Recall against a target

Sensitivity as deployed is recall: the share of eligible studies the
screener kept. A review usually sets a target for it, such as 95%, and
claims that recall is at least the target at a stated confidence. A
sample of the exclusions alone cannot support that claim, because it
counts none of the eligible records that were kept. For that, judge
every record the screener kept and a sample of what it excluded, the
design reviewers already use. `of = "stacked"` draws both in one sheet.

Recall here is relative to the reference: the share of the records the
person judged eligible that the screener kept. An eligible study the
person also excluded is not counted against the screener, and
[`print()`](https://rdrr.io/r/base/print.html) and the audit report say
so wherever they give recall.

The target fixes how many exclusions to judge. Recall is K / (K + M),
with K the eligible records kept and M the eligible records excluded, so
a target is a cap on M. If a pilot suggests about 50 of the 72 kept
records are eligible, 95% recall allows floor(50 x 0.05 / 0.95) = 2
eligible records to have been lost among the exclusions.
[`gr_screen_sample_size()`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md)
gives the number of the 340 exclusions to judge so that, if none of them
turns out eligible, the bound on M is 2:

``` r

gr_screen_sample_size(frame = "stacked", max_lost = 2,
                      frame_n = 340)[, c("frame", "max_lost", "frame_n", "n", "n_binomial")]
#>     frame max_lost frame_n   n n_binomial
#> 1 stacked        2     340 215        508
```

215 is the exact size from the hypergeometric distribution of a frame of
340 records. The binomial rule, which ignores that the frame is finite,
asks for 508.

For a sample of everything screened (`frame = "all"`), the rule is k \>=
ln(alpha) / ln(T) eligible records with no miss: 59 for 95% recall at
95% confidence. At 5% prevalence that means drawing 1180 records. A
frame of 500 records at that prevalence holds about 25 eligible records,
too few for any sample of it to show the target. The size is then the
whole frame, and judged whole, recall is known exactly:

``` r

gr_screen_sample_size(0.95, 0.95, prevalence = 0.05,
                      frame_n = 500)[, c("positives", "n", "n_binomial")]
#>   positives   n n_binomial
#> 1        59 500       1180
```

For the stacked design, draw every kept record and 215 of the
exclusions:

``` r

stacked <- gr_reference(big, n = 215, of = "stacked", seed = 1)
nrow(stacked)
#> [1] 287

# ... a person judges every row, blind. Here 50 of the 72 kept records are
# eligible, and none of the 215 sampled exclusions.
kept <- big$table$decision[match(stacked$document, big$table$document)] != "exclude"
stacked$human_decision <- "exclude"
stacked$human_decision[which(kept)[1:50]] <- "include"

recall <- gr_calibrate(big, stacked)
unlist(recall$recall[c("estimate", "lower", "upper", "bound")])
#>  estimate     lower     upper     bound 
#> 1.0000000 0.9433962 1.0000000 0.9615385
unlist(recall$lost[c("estimate", "bound", "frame_n")])
#> estimate    bound  frame_n 
#>        0        2      340
recall$verdict$met
#> [1] TRUE
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
weights each stratum by how much of it was judged. All 72 kept records
count once, and each of the 215 sampled exclusions stands for 340 / 215
of them. Recall is the ratio of the weighted (Horvitz-Thompson) totals,
from
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md).
M is bounded exactly from the hypergeometric distribution of what the
sample found. The one-sided lower bound on recall is K / (K + M_U), here
50 / 52 = 0.962, above the target. There is no bootstrap: with no
eligible record in the sample, every resample would also find none and
give the interval \[1, 1\].

One eligible record among the sampled exclusions is enough to miss the
target. It stands for 340 / 215 records, and the bound must allow for
more than that:

``` r

one_miss <- stacked
one_miss$human_decision[which(!kept)[1]] <- "include"
missed <- gr_calibrate(big, one_miss)
round(missed$recall$bound, 3)
#> [1] 0.909
missed$verdict$met
#> [1] FALSE
```

A blind stacked sheet hides each row’s stratum and inclusion probability
inside its `sampled_from` key, one key per row, and lists the rows in
the run’s order instead of by stratum. The person filling it in cannot
tell which records the screener kept. If you draw a kept sheet and an
excluded sheet separately and join them with
[`rbind()`](https://rdrr.io/r/base/cbind.html),
`gr_calibrate(of = "stacked")` reads them the same way. On a stacked
reference the result also has `lost` (M with its bounds),
`false_exclusion`, `work_saved`, `unclear_rate`, `strata` and `verdict`.
It leaves out the agreement statistics, which unweighted would be
distorted the same way unweighted sensitivity is.

## Stopping prioritised screening early

By default
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
goes through every record, unless a spending limit stops it, so it has
no stopping point to choose. Screening in ranked order, most likely
relevant first, does: after enough irrelevant records in a row, the rest
are probably irrelevant too.
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
turns that into a test. After each screened record it gives the p-value
for recall still being below `target`, given how many records are left,
and the first point where screening may stop at `alpha`;
[`?gr_stop_test`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
gives the method’s source. Here 1,000 records are in ranked order: the
first 100 are relevant, the next 400 are not, and 500 are unread:

``` r

seen <- c(rep(1, 100), rep(0, 400), rep(NA, 500))
gr_stop_test(seen)
#> <gr_stop_test> recall target 0.95, alpha 0.05, 500 of 1000 records screened
#>   safe to stop after 453 records (100 relevant found), work saved 0.547
```

The test treats the last records screened as a random draw from those
left, and a ranking is not one. If the ranker works, the test is
cautious; if the ranker does worse than chance, you cannot trust the
test. It is also not corrected for checking after every record. Report
the rule and its settings with the result.
[`hr_baseline_ranker()`](https://elkronos.github.io/harnessr/reference/hr_baseline_ranker.md)
simulates such an order with a cheap model and no calls, and
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
accepts its result;
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
shows it.

Give
[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
sources in ranked order with `stop_rule = "act"`, and it runs this test
itself and stops once it holds (`stop_target`, 0.95, and `stop_alpha`,
0.05). A record left unclear or not read may be relevant or not, so the
test has to hold however many of them are relevant, and many such
records make it stop later. To stop sooner, screen in batches, settle
each batch’s unclear records and run
[`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
on the decisions so far. The records left are not dropped in silence:
each keeps a row marked `"skipped"`, and
[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
counts them as not screened. The caveats above hold here too, and nobody
reviews the stop.

## Several reviewers

One person’s decisions make an imperfect reference. Agreement between
two people is the yardstick for a screener’s agreement with either.
`gr_reference(reviewers = k)` writes one decision column per reviewer
and a `consensus` column for an adjudicator:

``` r

pair <- gr_reference(big, n = 40, of = "all", seed = 2, reviewers = 2)
names(pair)
#> [1] "document"         "human_decision_1" "human_decision_2" "consensus"       
#> [5] "human_note"       "sampled_from"

# ... two people screen the 40 records; the second includes three records the
# first excluded.
eligible <- big$table$decision[match(pair$document, big$table$document)] != "exclude"
pair$human_decision_1 <- ifelse(eligible, "include", "exclude")
pair$human_decision_2 <- pair$human_decision_1
pair$human_decision_2[c(3, 11, 25)] <- "include"
```

[`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md)
compares the screener with the reviewers’ consensus and does not guess
one. A disagreement nobody settled stops it with an error that says how
many there are:

``` r

tryCatch(gr_calibrate(big, pair), error = function(e) cat(conditionMessage(e)))
#> 3 of 40 document(s) were judged differently by the reviewers and have no `consensus` decision, starting with 'rec038.pdf'. Fill `consensus` where they disagree, or form one with gr_reference_consensus(rule = "majority") or rule = "any_include".
```

[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
forms one decision per document by a rule:

- `"majority"` takes the decision of more than half the reviewers. It
  settles a tie by the `consensus` column where that is filled, and
  otherwise as include, so a reference never excludes a record half its
  reviewers included. With two reviewers every disagreement is a tie.
- `"any_include"` carries a record forward unless every reviewer
  excluded it.
- `"adjudicated"` takes the `consensus` column and stops where it is
  empty.

`consensus_from` says how each row’s decision was reached:

``` r

table(gr_reference_consensus(pair, "majority")$consensus_from)
#> 
#>  tie kept unanimous 
#>         3        37
```

Here an adjudicator settles the three instead, and the calibration runs:

``` r

pair$consensus[c(3, 11, 25)] <- "exclude"
both <- gr_calibrate(big, pair)
both$reviewers$agreement[, c("statistic", "estimate", "lower", "upper")]
#>            statistic   estimate     lower     upper
#> 1 observed agreement  0.9250000 0.8013577 0.9741640
#> 2              kappa  0.8181818 0.5833333 1.0000000
#> 3              PABAK  0.8500000 0.6027153 0.9483279
#> 4                AC1  0.8729487 0.7245902 1.0000000
#> 5   prevalence index -0.4250000        NA        NA
#> 6         bias index -0.0750000        NA        NA
#> 7 positive agreement  0.8695652        NA        NA
#> 8 negative agreement  0.9473684        NA        NA
both$reviewers$sensitivity[, c("reviewer", "statistic", "estimate", "lower", "upper", "n")]
#>   reviewer   statistic estimate     lower     upper  n
#> 1        1 sensitivity      1.0 0.7224672 1.0000000 10
#> 2        1 specificity      1.0 0.8864866 1.0000000 30
#> 3        2 sensitivity      1.0 0.7224672 1.0000000 10
#> 4        2 specificity      0.9 0.7437892 0.9654001 30
```

The adjudicator settled the three conflicts as not eligible, and recall
is measured against that. `$worst_case` measures recall again with every
record the reviewers split on counted as eligible, the worst case for
the screener. [`print()`](https://rdrr.io/r/base/print.html) shows it
beside the main estimate:

``` r

unlist(both$recall[c("estimate", "lower", "upper")])
#>  estimate     lower     upper 
#> 1.0000000 0.6915029 1.0000000
both$worst_case[c("conflicts", "changed")]
#> $conflicts
#> [1] 3
#> 
#> $changed
#> [1] 3
unlist(both$worst_case$recall[c("estimate", "lower", "upper")])
#>  estimate     lower     upper 
#> 0.7692308 0.4618685 0.9496189
```

The screener excluded all three, so counted as eligible they are three
misses, and recall falls from 1 to 0.77. If the two figures lead to
different conclusions, the review’s claim rests on how the conflicts
were settled; say so in the report. Under `rule = "any_include"` the
consensus already counts conflicts as eligible, and the two agree.

For every pair of reviewers, `$reviewers` gives the observed agreement,
kappa, PABAK, AC1 and the prevalence and bias indices from
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md),
and with three reviewers or more, Krippendorff’s alpha over all of them.
It also gives each reviewer’s sensitivity and specificity against the
consensus: what one person screening alone would have missed. Each
reviewer is part of the consensus they are scored against, so these
figures run higher than they would against an independent reference, and
more so with fewer reviewers. On a stacked reference both are weighted
the way recall is.

## Agreement on extracted fields

`n_unverified` in the table of
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
says whether a value can be found in the document. To learn whether a
person would have taken the same value, have a person fill the same
fields for a sample of documents and compare.

`gr_label_sheet("extraction", ...)` writes the sheets, one per reviewer,
with a column for each field. `fields` takes a
[`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
schema or your
[`gr_protocol()`](https://elkronos.github.io/harnessr/reference/gr_protocol.md).
Here two fields are read from 40 studies by two reviewers:

``` r

fields <- gr_fields(
  design = gr_field("Study design", type = "enum", values = c("rct", "cohort", "case series")),
  n      = gr_field("Number randomised", type = "integer"))
studies_40 <- sprintf("s%02d.pdf", 1:40)

sheet <- gr_label_sheet("extraction", data.frame(item_id = studies_40, document = studies_40),
                        path = file.path(tempdir(), "extract-check.csv"),
                        fields = fields, reviewers = c("r01", "r02"))
names(sheet)
#> [1] "item_id"  "reviewer" "document" "design"   "n"        "note"
files <- attr(sheet, "paths")[1:2]
basename(files)
#> [1] "extract-check_r01.csv" "extract-check_r02.csv"
```

Each reviewer reads the documents and fills every field of a row, with
`not reported` where the document does not give it. The code below fills
the two sheets in their place:

``` r

design <- rep(c("rct", "cohort", "rct", "case series"), 10)
n <- as.character(30 + 7 * (1:40))
n[c(5, 30)] <- "not reported"
fill <- function(file, design, n) {
  s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$design <- design
  s$n <- n
  write.csv(s, file, row.names = FALSE, na = "")
}
fill(files[1], design, n)
fill(files[2], replace(design, 8, "cohort"), replace(n, 12, "141"))
```

[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
reads the sheets back and checks that each value fits its field:

``` r

read <- gr_read_labels(files, "extraction", fields = fields)
head(read[, c("document", "reviewer", "design", "n")], 3)
#>   document reviewer design  n
#> 1  s01.pdf      r01    rct 37
#> 2  s02.pdf      r01 cohort 44
#> 3  s03.pdf      r01    rct 51
```

Compare the model’s table with one reviewer. `model` stands for the
table you would take from
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md):

``` r

r01 <- read[read$reviewer == "r01", ]
model <- r01[, c("document", "design", "n")]
model$design[c(4, 17)] <- c("rct", "cohort")
model$n[c(9, 22, 31)] <- c(94, NA, 58)

ag <- gr_extract_agreement(model, r01, fields = fields, B = 200)
ag
#> <gr_extract_agreement> 2 field(s), 40 document(s) matched
#> 
#>   field     part    level  n percent_agreement alpha  lower upper
#>  design    value  nominal 40             0.950 0.921  0.807     1
#>       n reported  nominal 40             0.975 0.789 -0.013     1
#>       n    value interval 37             0.946 0.929  0.774     1
#>  not_reported_x not_reported_y unknown
#>               0              0       0
#>               3              2       0
#>               3              2       0
#> 
#> Alpha intervals at 95%; bootstrap over documents, B = 200, seed 1.
subset(ag$pairs, x != y)
#>    document  field            x           y      x_state y_state
#> 4   s04.pdf design          rct case series        value   value
#> 17  s17.pdf design       cohort         rct        value   value
#> 49  s09.pdf      n           94          93        value   value
#> 62  s22.pdf      n not reported         184 not reported   value
#> 71  s31.pdf      n           58         247        value   value
```

It matches rows on `document` and compares each field on its own, with
Krippendorff’s alpha at the field’s level of measurement: interval for
`integer` and `number` fields and nominal otherwise, unless `levels =`
names another. Alpha is 1 when the two tables agree fully and 0 when
they agree no more than chance would. It needs at least 30 documents, so
plan the sample for that.

The agreement between the two reviewers says how much two people differ
on the same fields. Read the model’s figure beside it:

``` r

r02 <- read[read$reviewer == "r02", ]
people <- gr_extract_agreement(r01, r02, fields = fields, B = 200)
people$table[, c("field", "part", "n", "percent_agreement", "alpha")]
#>    field     part  n percent_agreement     alpha
#> 1 design    value 40         0.9750000 0.9604802
#> 2      n reported 40         1.0000000 1.0000000
#> 3      n    value 38         0.9736842 0.9985237
```

A blank, `NA` or “not reported” cell means the document does not report
the field. In a nominal field that is one more category. A numeric field
cannot place it on its scale, so it gets two rows: whether the field is
reported at all, and the value where both tables report it. Alpha at the
interval level gives partial credit for a near miss, so 94 against 93
costs far less than 58 against 247; percent agreement counts both as
disagreements. Below 30 documents, or for a field that never varies,
alpha is `NA` and a note says why; read percent agreement there.

You can pass a
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
result in place of a data frame.
[`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
leaves a failed row out of every field. It also leaves out an empty cell
in a row read only in part, instead of taking it as not reported, so a
document it did not read never counts as reporting nothing. A value
[`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
was given but could not read as the field’s type leaves an empty cell
too; the table’s `unknown_fields` column names those cells, and they are
left out the same way. A result without that column (one from an earlier
version, say) and without the answers `keep_answers = TRUE` keeps counts
them as not reported, and `ag$notes` says how many there may be.

## Next

- [`vignette("review")`](https://elkronos.github.io/harnessr/articles/review.md):
  the review itself, and the settings of each stage.
- [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md):
  two values of a screening setting compared on labelled records
  (“Screening settings”).
- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md):
  how many items a comparison needs, and the statistics behind the
  intervals.
- [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md):
  people’s scores and a model judge checked against them.
- [`?gr_reference`](https://elkronos.github.io/harnessr/reference/gr_reference.md),
  [`?gr_calibrate`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md),
  [`?gr_screen_sample_size`](https://elkronos.github.io/harnessr/reference/gr_screen_sample_size.md),
  [`?gr_stop_test`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  and
  [`?gr_extract_agreement`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md):
  every argument, with the sources of the methods.
