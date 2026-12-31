# Judges and human review

Some outputs have no exact answer to match: a summary, an explanation,
an answer that is right in other words. A model judge can score them,
and its scores then carry the judge’s own errors. You validate a judge
against blind human labels, score with it, and correct its accuracy
figure with people’s grades. Rubrics, validation records and human
scores from a spreadsheet, a label sheet or Label Studio make that work
checkable. An admission then tests the judge against bounds you
registered before anyone graded.

The judge scores a benchmark. If you have not built one yet, read
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
first.

## Setting up

Every example runs offline.
[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
stands in for the judge and for the arms it scores, and
`embedder = "lexical"` keeps retrieval free and deterministic.

``` r

library(harnessr)
old <- hr_options(verbose = FALSE, embedder = "lexical")
```

## Asking a judge

[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
asks a model to choose between candidates (`"select"`), compare two
(`"pairwise"`) or grade one against a reference (`"grade"`). The model
sees the candidates under the letters A, B and so on, never their names,
and gets each item in two orders. A verdict that changes with the order,
once mapped back to the candidate it names, is `"unresolved"`, never a
pick. This stand-in always picks whatever is shown first:

``` r

first <- hr_mock_client(function(messages, params) '{"verdict": "A", "reason": "It is first."}')
j <- hr_judge(c(short = "Revenue was 45.2 million.", long = "Revenue was 51.8 million."),
              first, mode = "select", rubric = "Which candidate gives fiscal 2024 revenue?")
j$outcome
#> [1] "unresolved"
j$verdicts[, c("order", "shown", "verdict", "value")]
#>   order      shown verdict value
#> 1     1 short,long       A short
#> 2     2 long,short       A  long
```

The judge’s requests pass the same check as
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
under the labels `judge.<mode>.o<k>`, and go into a trace of the judge’s
own. Their cost is in `j$judge_cost` and never in the trace of the run
being judged.

`effort` sets how hard a reasoning model thinks about each verdict, as
in
[`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
and is part of the judge’s hash.
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
has no such argument, so a judge you validate and score with runs at the
model’s own effort.

### The order of the work

A judge’s scores mean something only after these steps:

1.  Draw a sample of the runs to be scored
    ([`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)).
2.  People grade the sample without seeing what the judge said
    ([`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)).
3.  Validate the judge against those grades
    ([`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)).
4.  Score all the runs with the judge
    ([`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)).
5.  Correct its figure with the people’s grades
    ([`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)).

The next two sections show steps 3 to 5 one at a time on made-up data.
“From a review sample to a corrected estimate” below goes through all of
them on one benchmark; start there if you want code to change for your
own work.

## Validating a judge

[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
holds everything that decides a judge’s answers (model, mode, rubric,
the package’s instructions, reply schema, orders, how verdicts are
combined, the positive grade) with a hash of it.
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
compares the judge’s decisions with blind human labels for one
configuration. It refuses fewer than 50 human-positive or 50
human-negative items, with class `hr_judge_too_few_labels`, and you
cannot lower those minimums. The record gives the judge’s sensitivity
(the share of the answers people passed that the judge passed too), its
specificity (the share of the answers people failed that the judge
failed too) and kappa (agreement beyond what chance would give). If
people pass 10% of the answers, 100 labels hold 10 positives, and
sensitivity then has an interval of about plus or minus 0.3.

Both columns below are simulated: no person graded anything, and no
judge was asked. [`runif()`](https://rdrr.io/r/stats/Uniform.html) makes
the judge’s decision equal to the person’s 90% of the time. In your own
work, `judge` holds what
[`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
returned and `human` what people wrote:

``` r

# Illustrative prices for a stand-in model. For a real model, use your
# provider's current prices.
hr_register_model("mock-judge", context_window = 128000, max_output = 4096,
                  input_usd = 1, output_usd = 4)
cfg <- hr_judge_config("mock-judge", "Does the response give the reference's answer?",
                       mode = "grade")

set.seed(3)
human <- rep(c(TRUE, FALSE), c(60, 60))
judged <- ifelse(runif(120) < 0.9, human, !human)
judged[c(5, 70)] <- NA       # unresolved by the judge
v <- hr_judge_validate(cfg, data.frame(judge = judged, human = human), B = 200)
v
#> <hr_judge_validation> config e9b61470aa4b (grade, mock-judge)
#>   origin: session, record_sha256 7bd9f09a4ad7
#>   task: not given, labels_sha256 882720647ca0
#>   items: 120 labelled (60 positive, 60 negative), 2 unresolved, 0 dropped
#>   kappa:       0.850 [0.750, 0.950]
#>   sensitivity: 0.933 [0.841, 0.974], n = 60, half-width 0.067
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.017 [0.005, 0.059], 2 of 120
```

Items the judge left unresolved count as not called positive, as the
scorer will count them, so the figures describe the judge as you will
use it. Decide before labelling what figures are good enough for your
purpose: the function measures the judge and does not approve it. The
record is keyed by the configuration’s hash, and
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
tells you when it no longer holds:

``` r

hr_judge_valid(v, cfg)
#> [1] TRUE
hr_judge_valid(v, hr_judge_config("mock-judge", "Is the response right?", mode = "grade"))
#> [1] FALSE
#> attr(,"reason")
#> [1] "the judge configuration changed since validation (rubric)"
```

## Scoring with a judge

[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
is a benchmark scorer that grades each output against its label with a
grade-mode judge. Without a valid record it refuses to build (class
`hr_judge_unvalidated`). An unresolved judgement counts as wrong and a
failed one as an error, so an arm’s accuracy cannot rise on the items
the judge could not settle. The judge’s requests stay in the scorer’s
own trace, out of the benchmark’s cost columns:

``` r

grader_judge <- hr_mock_client(function(messages, params) {
  shown <- sub(".*Response to grade:", "", messages[[2]]$content)
  ok <- grepl("45.2 million", shown, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "Compared."}', if (ok) "pass" else "fail")
})
judge_scorer <- hr_scorer_judge(cfg, v, grader_judge)
#> Warning in hr_scorer_judge(cfg, v, grader_judge): This judge scorer has no
#> admission, so its accuracy is triage: no registered thresholds were checked
#> against its validation record. Its rows stay reportable for now; pass
#> `admission = hr_judge_admit(...)` to hr_scorer_judge() to check them. Shown
#> once per session.
judge_scorer$fn("What was revenue?", "It came to 45.2 million dollars.", "45.2 million")$correct
#> [1] TRUE
```

The warning comes once per session: this scorer has no admission, so its
rows count as accuracy only because the default keeps them reportable.
“From a review sample to a corrected estimate” below admits a judge and
scores with the admission.

A judge grading its own model’s answers is a weaker check.
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
marks each run `self_judged = TRUE` when the scorer’s `judge_model`
equals a model the run called, and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
adds a note about such runs. A model registered with `family` in
[`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
belongs to a family, and a judge from the family of a model it judges
makes
[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
warn once, with class `hr_judge_same_family`. Choose a judge from
another family, or report the judge’s family with its validation.

Accuracy scored by a judge carries the judge’s own errors.
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
corrects judge-scored accuracy with human labels on a sample, by
prediction-powered inference (PPI++ by default). Here a lenient judge
passes 30% of wrong answers on 1000 items, and people label 150 of them:

``` r

set.seed(7)
truth <- rbinom(1000, 1, 0.6)
lenient <- ifelse(truth == 1, rbinom(1000, 1, 0.95), rbinom(1000, 1, 0.3))
labelled <- rep(NA, 1000)
picked <- sample(1000, 150)
labelled[picked] <- truth[picked]
hr_judge_ppi(lenient, labelled)[, c("estimate", "lower", "upper", "judge_mean")]
#>    estimate     lower     upper judge_mean
#> 1 0.5668593 0.5053991 0.6283196      0.698
mean(truth)
#> [1] 0.594
```

The judge alone gives 0.698. Corrected with the 150 labels, the estimate
is 0.567, and its interval, 0.505 to 0.628, holds the true share of
0.594. If the labelled items were drawn with unequal probabilities, pass
`inclusion_prob` and the correction is inverse probability weighted. The
interval is a normal approximation and runs narrow with few labels at
small inclusion probabilities.

Items from one document share its quirks, as
[`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
explains. Give `cluster`, one value per item, and
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
takes a cluster-robust interval.
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
with `cluster` adds a `clustered` part to the record: kappa, sensitivity
and specificity with intervals from a bootstrap that resamples whole
clusters. The record’s other figures and its `hash` stay as they are
without it.
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
writes `clustered` to the file, so the record’s `record_sha256` differs
from that of a record made without clusters.

## Choosing items for people to review

[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
picks the benchmark outputs people label for
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
and
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
for one of two purposes.

An estimate sample (`purpose = "estimate"`, the default) is a stratified
random draw. Each row carries its `inclusion_prob`, so
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
and
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
can weight it. Use only these samples for those two or any figure you
report. The plain sensitivity and specificity of
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
count every labelled item once, so they hold for the population only
with an equal-probability sample: one stratum, or proportional
allocation. Proportional allocation rounds each stratum’s size to a
whole number, so with a small `n` over many strata the probabilities can
still differ; the print says so when they do. Oversampling a rare
verdict with `allocation = "equal"` to reach 50 of each class biases the
plain rates. Pass the sample’s probabilities as
`hr_judge_validate(inclusion_prob =)` and the record adds
design-weighted rates beside them, which admission reads in their place.

A triage sample (`purpose = "triage"`) puts the outputs you most want a
person to see first, by a `priority` you give, such as the runs where a
judge and an exact match disagree. Its probabilities are `NA`.
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
and
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
refuse `NA`, and
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
refuses it with class `hr_judge_triage_sample`, so a triage sample
cannot turn into an accuracy figure through them.

``` r

yes_no <- hr_reference(items = setNames(as.list(1:40), sprintf("q%02d", 1:40)),
                       labels = rep(c("yes", "no"), 20),
                       cluster = rep(letters[1:8], each = 5), split = "test")
always_yes <- hr_arm("always_yes", function(item, ctx) "yes")
thirds <- hr_arm("thirds", function(item, ctx) if (item %% 3 == 0) "no" else "yes")
yn_bench <- hr_benchmark(list(always_yes, thirds), yes_no, runs = 5, client = NULL)

to_label <- hr_review_sample(yn_bench, 120, strata = "arm", overlap = 0.25,
                             unit = "run", seed = 2026)
to_label
#> <hr_review_sample> estimate: 120 run(s), 120 row(s); seed 2026; proportional allocation
#>  stratum    N   n  inclusion_prob
#>  always_yes 200 60 0.3000        
#>  thirds     200 60 0.3000        
#>   Double-labelled: 30 run(s) (overlap 0.25).
#>   Expected rows per class in the sample, estimated from the scorer's verdicts (`correct`) on the population:
#>     pass: 58.5 expected (195 in the population)
#>     fail: 61.5 expected (205 in the population)
#>   Admission route for a claim that a judge stands in for people (a scoring claim needs none):
#>     (ceiling route: the judge's kappa with people against the kappa between one fixed pair of people on the double-labelled units)
#>     ceiling route supported with one fixed pair of raters, but 30 double-labelled runs is under 50, where the kappa interval is about plus or minus 0.2.
#>     alternative annotator test possible if 3 or more annotators each label 30 or more of these 120 runs.
```

The print says how many passing and failing outputs to expect, against
the 50 of each that
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
needs, and which admission route the double-labelled share supports if
you claim the judge can stand in for people.
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
checks that claim later; the route says which evidence the sample can
hold. The ceiling route compares the judge’s kappa with people against
the kappa between one fixed pair of people on the double-labelled runs,
and needs 30 of them; under 50 the kappa interval is about plus or minus
0.2. For arms that call a model,
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
returns the reply each sampled run got, read from the run’s trace, and
[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
writes those replies as blind sheets for people to grade. These stand-in
arms call none; “From a review sample to a corrected estimate” below
runs the whole loop with arms that do.

The weighting works only if you pass the sample’s probabilities on. Give
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
one value per benchmark row, `NA` off the sample, next to the labels on
the same rows:

``` r

labels <- rep(NA, nrow(yn_bench))
labels[to_label$row] <- human_labels   # one per sampled row, from the sheet
pi <- rep(NA, nrow(yn_bench))
pi[to_label$row] <- to_label$inclusion_prob
keep <- yn_bench$reportable   # the rows the sample was drawn from
hr_judge_ppi(yn_bench$correct[keep], labels[keep], inclusion_prob = pi[keep])
```

The sample is drawn from the reportable rows only. Every row here is
one, but a benchmark that also ran the `dev` split has rows that are
not: left in, they would count as items the sample could never draw, and
bias the estimate.

Nothing stops you from giving
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
or
[`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
a constant of your own, or no probabilities at all; the figure then
rests on your claim about how the labelled items were chosen.

## Rubrics

A rubric passed to
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
as a string has no version, no author and no hash of its own, so two
people cannot tell whether they graded with the same one.
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
makes it an object: one criterion, the grades a judge may give, the
grades that pass, a description of each grade (its anchor) and worked
examples. Its `rubric_sha256` is a SHA-256 over what the judge reads, so
the same rubric has the same hash on any machine and in any language:

``` r

rubric <- hr_rubric("Does the response give the reference's answer?",
                    anchors = c(pass = "States the same figure as the reference.",
                                fail = "States another figure, or none."),
                    examples = data.frame(input = "What was revenue in 2024?",
                                          output = "Revenue came to 45.2 million.",
                                          grade = "pass", why = "The figure matches."),
                    id = "faithful-answer", version = 1, author = "A. Person")
rubric
#> <hr_rubric db80a095c2be> faithful-answer version 1, nominal scale, reference required
#>   criterion: Does the response give the reference's answer?
#>   levels: pass, fail (pass: pass)
#>   anchors:
#>     pass: States the same figure as the reference.
#>     fail: States another figure, or none.
#>   examples: 1
#>     1. grade: pass
#>        input: What was revenue in 2024?
#>        output: Revenue came to 45.2 million.
#>        why: The figure matches.
#>   author: A. Person
#>   validations: 0 carried, each for one judge configuration
```

The hash covers the criterion, the reference rule, the scale, the
levels, the pass levels, the anchors and the examples. It leaves out the
id, the version, the author, the notes and the creation time. A new
author or version label keeps the hash, and any change to what the judge
reads gives a new one. Spaces and line ends around the text and the
order of the anchors do not count:

``` r

relabelled <- hr_rubric("Does the response give the reference's answer?\n",
                        anchors = c(fail = "States another figure, or none.",
                                    pass = "States the same figure as the reference."),
                        examples = rubric$examples, author = "B. Person")
identical(relabelled$rubric_sha256, rubric$rubric_sha256)
#> [1] TRUE
```

A rubric judges a response against a reference answer, as grade mode
does; every rubric file says `"reference": "required"`. On a ranked
scale, `pass_levels` names every grade that passes, so with 4 and 5
passing a 4 counts as a pass. List the grades best first:

``` r

hr_rubric("How well does the summary keep the source's findings?",
          levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))$pass_levels
#> [1] "5" "4"
```

[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
writes the rubric as a `"harnessr-rubric"` file in the envelope “Files
harnessr writes” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
describes, and
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
reads a file, or the same JSON as text, back:

``` r

path <- tempfile(fileext = ".json")
hr_rubric_save(rubric, path)
back <- hr_rubric_read(path)
identical(back$rubric_sha256, rubric$rubric_sha256)
#> [1] TRUE
as_json(back)
#> {
#>   "author": "A. Person",
#>   "created_utc": "2026-12-31T16:36:07Z",
#>   "format": "harnessr-rubric",
#>   "harnessr": "0.9.0.9001",
#>   "hr_schema_version": 1,
#>   "id": "faithful-answer",
#>   "rubric": {
#>     "anchors": {
#>       "fail": "States another figure, or none.",
#>       "pass": "States the same figure as the reference."
#>     },
#>     "criterion": "Does the response give the reference's answer?",
#>     "examples": [
#>       {
#>         "grade": "pass",
#>         "input": "What was revenue in 2024?",
#>         "output": "Revenue came to 45.2 million.",
#>         "why": "The figure matches."
#>       }
#>     ],
#>     "levels": [
#>       "pass",
#>       "fail"
#>     ],
#>     "pass_levels": [
#>       "pass"
#>     ],
#>     "reference": "required",
#>     "scale": "nominal"
#>   },
#>   "rubric_sha256": "db80a095c2be029eec56658dea5a9e5325a30166c65d50bac9f22e6868494bf5",
#>   "validations": [],
#>   "version": "1"
#> }
#> 
```

Saving a rubric you read from a file this version of harnessr wrote
gives the same bytes again. A file from another version comes back with
this version in its `harnessr` field, so compare `rubric_sha256`, not
the bytes, across versions. The reader rebuilds the rubric with the
rules of
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
and computes `rubric_sha256` again, so an edit to the rubric block that
kept the old hash is refused with `hr_rubric_hash_mismatch`:

``` r

edited <- sub("States the same figure", "States any figure",
              as_json(rubric, pretty = FALSE), fixed = TRUE)
tryCatch(hr_rubric_read(edited), hr_rubric_hash_mismatch = conditionMessage)
#> [1] "The file's rubric does not match its `rubric_sha256`: it was changed or damaged, or written by a program that hashes it another way. To change a rubric, read it, build it again with hr_rubric() and save that."
```

To change a rubric you were sent, read it, build it again with
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
from its parts and your change, and save the new one. It gets a new
hash:

``` r

anchors <- back$anchors
anchors[["fail"]] <- "States another figure."
changed <- hr_rubric(back$criterion, anchors = anchors, examples = back$examples,
                     id = back$id, version = 2, author = back$author)
changed$rubric_sha256 == back$rubric_sha256
#> [1] FALSE
```

A field the format does not define is refused with `hr_bad_rubric`; put
fields of your own under a top-level `"extra"` object, which the reader
keeps. The name `criteria` is reserved for rubrics with more than one
criterion and refused. `validations` carries judge validation records
for sharing:
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
adds one, and “Sharing a validation record” below shows how a record is
read and what it proves. Each record holds for the one judge
configuration, model included, that it was made for. A record never
makes the rubric itself “validated”.

A rubric someone sends you is prompt text a stranger wrote. Print it and
read the criterion, the anchors and the examples before your judge reads
them. Printing shows all three in full and writes control characters as
visible escape codes, so a terminal cannot hide part of the text.

A grade-mode judge takes the rubric object in place of a string.
[`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
renders it as text in a fixed layout, the criterion, then the anchors in
level order, then the examples, and the judge reads that text after
`Rubric:`:

``` r

graded <- hr_judge_config("mock-judge", rubric, mode = "grade")
graded
#> <hr_judge_config 6ee3f529e08f> grade, 2 order(s), unanimous
#>   model: mock-judge
#>   grades: pass, fail (pass: pass)
#>   rubric: faithful-answer, rubric_sha256 db80a095c2be
cat(graded$rubric)
#> Does the response give the reference's answer?
#> 
#> Grades:
#> - pass: States the same figure as the reference.
#> - fail: States another figure, or none.
#> 
#> Example 1:
#> Input: What was revenue in 2024?
#> Output: Revenue came to 45.2 million.
#> Grade: pass
#> Why: The figure matches.
```

The rubric’s levels become the only grades the judge may give, and the
reply schema asks for one of them. The hash covers the rendered text,
the `rubric_sha256` and the pass levels. An edited anchor gives a new
configuration, and so would a harnessr version that renders rubrics
another way, so
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
drops the records made for the old one. A string rubric keeps the hash
it had before. Select and pairwise verdicts are not grades, so those
modes refuse a rubric object with `hr_rubric_mode`:

``` r

tryCatch(hr_judge_config("mock-judge", rubric, mode = "select"),
         hr_rubric_mode = conditionMessage)
#> [1] "A rubric object works with mode \"grade\" only: a select verdict is not a grade. Give mode \"grade\", or a string rubric."
```

[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
counts a run as right when the judge’s grade is one of the pass levels.
On the five-point scale, where 5 and 4 pass, a 4 is right and a 3 is
not:

``` r

five <- hr_rubric("How well does the summary keep the source's findings?",
                  levels = 5:1, scale = "ordinal", pass_levels = c(5, 4))
five_cfg <- hr_judge_config("mock-judge", five, mode = "grade")
set.seed(3)
human5 <- rep(c(TRUE, FALSE), c(60, 60))
v5 <- hr_judge_validate(five_cfg, data.frame(judge = ifelse(runif(120) < 0.9, human5, !human5),
                                             human = human5), B = 200)
grade_with <- function(g) {
  hr_mock_client(function(messages, params) sprintf('{"verdict": "%s", "reason": "."}', g))
}
hr_scorer_judge(five_cfg, v5, grade_with("4"))$fn("q", "A summary.", "The source.")$correct
#> [1] TRUE
hr_scorer_judge(five_cfg, v5, grade_with("3"))$fn("q", "A summary.", "The source.")$correct
#> [1] FALSE
```

With grade labels as text,
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
counts every pass level as positive in the same way.

## Human scores

People who grade the items a judge grades produce a table: who scored
which item, with what grade, and whether they finished.
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
reads that table, one row per item and rater, into fixed columns and
checks every value against a scale. Pass the rubric as the scale, and
the scores carry its `rubric_sha256`:

``` r

raw <- data.frame(
  task = c("q1", "q1", "q2", "q2", "q3"),
  annotator = c("ana", "ben", "ana", "ben", "ana"),
  grade = c("pass", "fail", "pass", "pass", ""),
  state = c("submitted", "submitted", "submitted", "submitted", "draft"),
  comment = c("", "Too short.", "", "", "")
)
scores <- hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                    scale = rubric, status = "state", rater_key = "a key kept elsewhere",
                    source = "example sheet")
scores
#> <hr_scores> 4 scores from 2 raters on 2 items
#>   scale: rubric faithful-answer, rubric_sha256 db80a095c2be
#>   status: column `state`, kept submitted, complete, completed, approved; dropped 1 (draft 1)
#>   rater ids: HMAC-SHA256 under a key not stored
#>   source: "example sheet", source_sha256 73663031b4e1
#>  item_id                                                         rater_id value
#>       q1 9285a1daa4578f50a9a08a688bf3774bf17e9e6d9e18eff7e47efddb9d3eaf5a  pass
#>       q1 bbee694b73be52979fb824dbeae6139e6585059b5a37d32682e58ad1c9a16969  fail
#>       q2 9285a1daa4578f50a9a08a688bf3774bf17e9e6d9e18eff7e47efddb9d3eaf5a  pass
#>       q2 bbee694b73be52979fb824dbeae6139e6585059b5a37d32682e58ad1c9a16969  pass
#>     status started_utc completed_utc seconds row
#>  submitted        <NA>          <NA>      NA   1
#>  submitted        <NA>          <NA>      NA   2
#>  submitted        <NA>          <NA>      NA   3
#>  submitted        <NA>          <NA>      NA   4
```

The draft row is counted under `dropped` and not checked. The comment
column is gone:
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
keeps the columns its arguments name and any you list in `keep`, so free
text a rater wrote leaves only when you ask. `rater_key` replaces each
rater id with an HMAC-SHA256 under the key, and the key is stored
nowhere in the result. Keep it outside the data and use the same key for
every file, so a rater keeps one id across files.

A value off the scale stops the import, with every problem listed once:

``` r

raw$grade[2] <- "unsure"
tryCatch(hr_scores(raw, item = "task", rater = "annotator", value = "grade",
                   scale = rubric, status = "state"),
         hr_bad_scores = function(e) e$problems)
#>   row item rater  value                                                  reason
#> 1   2   q1   ben unsure 'unsure' is not a level of the rubric ("pass", "fail").
```

[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
does the same from a CSV file, as a spreadsheet saves “CSV UTF-8”, and
records the SHA-256 of the file’s bytes as `source_sha256`. A second
score from one rater for one item is an error, unless you pass
`duplicates = "last"` with a `completed` column; then the score
completed last is kept and the others are counted.

### Label Studio exports

[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
reads a Label Studio project exported as JSON and returns the same
`hr_scores` table. Name the control tag that holds the grade with
`from_name`. Each annotation becomes one row: the task’s `id` is the
item, `completed_by` the rater, `lead_time` the seconds, and
`completed_at`, or `updated_at` when it is missing, the time. A
`choices` tag must hold one choice and a `rating` tag gives its number;
other tags stop the read. Cancelled annotations are counted under
`dropped` unless you pass `keep_cancelled = TRUE`.

``` r

ls_path <- tempfile(fileext = ".json")
writeLines('[
  {"id": 1, "data": {"text": "Revenue came to 45.2 million."},
   "annotations": [
     {"id": 11, "completed_by": 10, "was_cancelled": false, "lead_time": 6.5,
      "completed_at": "2026-12-01T10:00:00Z",
      "result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["pass"]}}]},
     {"id": 12, "completed_by": {"email": "ana@example.org"}, "was_cancelled": false,
      "lead_time": 9, "updated_at": "2026-12-01T10:04:00Z",
      "result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["fail"]}}]}],
   "predictions": [
     {"result": [{"from_name": "grade", "to_name": "text", "type": "choices",
                  "value": {"choices": ["fail"]}}]}]}
]', ls_path)
ls_scores <- gr_read_label_studio(ls_path, from_name = "grade", rubric = rubric,
                                  rater_key = "a key kept elsewhere")
unlink(ls_path)
ls_scores
#> <hr_scores> 2 scores from 2 raters on 1 item
#>   scale: rubric faithful-answer, rubric_sha256 db80a095c2be
#>   status: column `was_cancelled`, kept submitted; dropped none
#>   rater ids: HMAC-SHA256 under a key not stored
#>   source: "/tmp/Rtmp6J5MXL/file1abbe780c8fb3.json", source_sha256 af5165d53d5e
#>  item_id                                                         rater_id value
#>        1 0345b64b4f441fc964e49d80250f1930027a633a606b8c970c4f6b6f204d3a78  pass
#>        1 4ae4d09c3afe10f3984fef1d8f909c8d84ed2b6a35943065f312cb8e139ebc66  fail
#>     status started_utc       completed_utc seconds row annotation_id
#>  submitted        <NA> 2026-12-01 10:00:00     6.5   1            11
#>  submitted        <NA> 2026-12-01 10:04:00     9.0   2            12
```

The second rater is named by email, so the read needs `rater_key`;
without it, it stops with class `gr_rater_email`. The email is put in
lower case, replaced by its HMAC and kept nowhere, and with a key every
rater id is replaced.
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
keeps the case of an id, so a CSV of scores gets the same ids under the
same key only when its emails are in lower case. Predictions are model
guesses, so the reader never reads them, and the task’s `data` is
dropped. `source_sha256` is the SHA-256 of the file’s bytes.

### Views of the scores

This long table is the record of what people said. The functions below
build views from it and leave it unchanged. Take three raters who scored
120 answers on the rubric, each missing a few:

``` r

set.seed(8)
panel_ids <- sprintf("a%03d", 1:120)
panel_truth <- rep(c("pass", "fail"), 60)
panel_flip <- function(p) ifelse(runif(120) < p, panel_truth, rev(panel_truth))
panel_raw <- data.frame(item_id = rep(panel_ids, 3),
                        rater_id = rep(c("r1", "r2", "r3"), each = 120),
                        value = c(panel_flip(0.95), panel_flip(0.9), panel_flip(0.9)))
# r3 skipped the first ten answers.
panel_raw <- panel_raw[!(panel_raw$rater_id == "r3" & panel_raw$item_id %in% panel_ids[1:10]), ]
panel <- hr_scores(panel_raw, scale = rubric)
```

[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
spreads the table into a matrix, one row per item and one column per
rater, with `NA` where a rater skipped an item.
`hr_agreement(coders =)`,
[`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
and `hr_reference(coders =)` take it as it is.
[`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
runs
[`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
on that matrix and reports Krippendorff’s alpha, at the rubric’s level
of measurement unless you pass `level`:

``` r

head(hr_scores_coders(panel), 3)
#>      r1     r2     r3
#> a001 "pass" "pass" NA
#> a002 "fail" "fail" NA
#> a003 "pass" "pass" NA
hr_scores_agreement(panel, B = 200)
#> <hr_agreement> 3 coders, nominal, 120 pairable item(s)
#> 
#> Coincidence matrix:
#>      fail pass
#> fail  139   32
#> pass   32  147
#> 
#>             statistic estimate se lower upper
#>     percent agreement    0.817 NA    NA    NA
#>  Krippendorff's alpha    0.635 NA 0.514 0.727
#> 
#> Intervals at 95%; bootstrap B = 200, seed 1.
```

[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
gives each item one value. An item one rater scored keeps that score,
and so does an item its raters agree on. If they disagree, `"majority"`
takes the value more than half of them gave, `"unanimous"` takes none,
and `"adjudicated"` takes the value an adjudicator gave. An item without
a value gets `NA` and `conflict = TRUE`, and the print counts those
items:

``` r

panel_cons <- hr_scores_consensus(panel)
panel_cons
#> <hr_scores_consensus> 120 items, rule "majority"
#>   raters disagreed on 32; 1 left NA as a conflict
#>  item_id value n_raters consensus_from conflict
#>     a001  pass        2      unanimous    FALSE
#>     a002  fail        2      unanimous    FALSE
#>     a003  pass        2      unanimous    FALSE
#>     a004  fail        2      unanimous    FALSE
#>     a005  pass        2      unanimous    FALSE
#>     a006  fail        2      unanimous    FALSE
#> ... and 114 more row(s)
```

A tie stays `NA`: two raters who split on an item leave no majority, and
neither grade is a safe guess on an arbitrary scale.
[`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
in the document layer settles a screening tie as `"include"` and stops
on an unsettled disagreement. Scores here can be on any scale, so the
conflicts are counted and left for you to settle.

Under `"adjudicated"` every disagreement goes to an adjudicator,
including one a majority would settle. Without an adjudication each of
them is a conflict, which gives you the list to send. Pass the grades
that come back in `adjudication`; an item the adjudicator left out stays
`NA`:

``` r

to_settle <- hr_scores_consensus(panel, "adjudicated")
open_items <- to_settle$item_id[to_settle$conflict]
length(open_items)
#> [1] 32
settled <- hr_scores_consensus(panel, "adjudicated",
                               adjudication = data.frame(
                                 item_id = open_items,
                                 value = panel_truth[match(open_items, panel_ids)]))
attr(settled, "conflicts")
#> [1] 0
```

[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
puts the judge’s verdict on each item beside the consensus, in the
columns
[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
takes. A configuration built from a rubric grades against that rubric,
so the scores must carry the same `rubric_sha256`. Scores read against
another rubric, or against no rubric, are refused with class
`hr_scores_rubric_mismatch`:

``` r

panel_verdicts <- data.frame(item_id = panel_ids,
                             judge = ifelse(runif(120) < 0.9, panel_truth, rev(panel_truth)))
panel_labels <- hr_scores_judge_labels(panel, panel_verdicts, consensus = settled,
                                       judge_config = graded)
hr_judge_validate(graded, panel_labels, B = 200)
#> <hr_judge_validation> config 6ee3f529e08f (grade, mock-judge)
#>   origin: session, record_sha256 3def1a27d2ba
#>   task: not given, labels_sha256 58ed7f31721a
#>   items: 120 labelled (60 positive, 60 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.767 [0.649, 0.883]
#>   sensitivity: 0.883 [0.778, 0.942], n = 60, half-width 0.082
#>   specificity: 0.883 [0.778, 0.942], n = 60
#>   swap inconsistency: 0.000 [0.000, 0.031], 0 of 120
```

A configuration with a string rubric has no `rubric_sha256` to compare.
The scores are accepted, a message says no rubric check was possible,
and the `rubric_check` attribute of the result is `"none"`.

A reference set built from scores takes the consensus as its labels and
the matrix as its coders. Both list the items in the order they first
appear in the scores, so their rows line up:

``` r

panel_ref <- hr_reference(settled$item_id, labels = settled$value,
                          cluster = settled$item_id, split = "test",
                          coders = hr_scores_coders(panel))
panel_ref
#> <hr_reference> 120 item(s) in 120 cluster(s)
#>   splits: test 120 
#>   coders: r1, r2, r3
#>   hash: cdb67f63247b
```

Once a benchmark has scored a reference,
[`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
refuses new items with class `hr_reference_locked`, scores or not. If
more scores come in later, read them with the earlier ones and build a
new reference from the whole table.

### Scores from label sheets

Labels people write on
[`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
sheets become scores too. Give `reviewers` the raters’ ids in place of a
count: each rater gets `<name>_<id>.csv`, and the `reviewer` column
holds the id. Use codes such as `r01` rather than names; an id becomes
part of a file name, so it may hold only ASCII letters (a to z, A to Z),
digits, `.`, `_` and `-`. A judge sheet written with `rubric` takes its
verdicts from the rubric’s levels and puts the criterion, the anchors
and the worked examples in the instructions file. The rubric grades
against a reference answer, so give the items a `reference` column: it
goes on the sheet beside the candidate, blind or not. Every row carries
`rubric_id` and `rubric_sha256`, so a sheet says which rubric it was
labelled under:

``` r

answers <- data.frame(item_id = c("q1", "q2", "q3"),
                      question = "What was revenue?",
                      candidate = c("Revenue came to 45.2 million.", "Revenue rose.",
                                    "Revenue was 52 million."),
                      reference = "45.2 million")
judge_path <- file.path(tempdir(), "graded.csv")
judge_sheet <- gr_label_sheet("judge", answers, path = judge_path, rubric = rubric,
                              reviewers = c("r01", "r02"))
unique(judge_sheet[, c("reviewer", "rubric_id")])
#>   reviewer       rubric_id
#> 1      r01 faithful-answer
#> 4      r02 faithful-answer
names(judge_sheet)
#> [1] "item_id"       "reviewer"      "question"      "candidate"    
#> [5] "reference"     "rubric_id"     "rubric_sha256" "verdict"      
#> [9] "note"
judge_files <- attr(judge_sheet, "paths")[1:2]
basename(judge_files)
#> [1] "graded_r01.csv" "graded_r02.csv"
```

Each rater fills `verdict` with `pass` or `fail`. Here the filling is
simulated, and `r02` has not reached the last answer yet.
`gr_read_labels(judge_files, "judge", rubric = rubric)` checks every
verdict against the rubric’s levels and every row’s hash against the
rubric. Its `sources` attribute keeps each file’s path, the SHA-256 of
its bytes and when it was read:

``` r

fill <- function(file, verdicts) {
  s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- verdicts
  write.csv(s, file, row.names = FALSE, na = "")
}
fill(judge_files[1], c("pass", "fail", "fail"))
fill(judge_files[2], c("pass", "fail", ""))
sheet_labels <- gr_read_labels(judge_files, "judge", rubric = rubric)
src <- attr(sheet_labels, "sources")
data.frame(file = basename(src$path), sha256 = substr(src$sha256, 1, 16))
#>             file           sha256
#> 1 graded_r01.csv 49f3e120a0b090b8
#> 2 graded_r02.csv 833a7e5010228906
```

[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
turns the labels into an `hr_scores` table through
[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
with the reviewer as `rater_id` and the rubric as the scale. The row not
yet labelled is counted under `dropped`, and `source_sha256` comes from
the two files’ hashes:

``` r

sheet_scores <- gr_labels_scores(sheet_labels)
sheet_scores
#> <hr_scores> 5 scores from 2 raters on 3 items
#>   scale: rubric faithful-answer, rubric_sha256 db80a095c2be
#>   status: column `status`, kept labelled; dropped 1 (not labelled 1)
#>   source: "judge label sheets: graded_r01.csv, graded_r02.csv", source_sha256 5dbefc56c024
#>  item_id rater_id value   status started_utc completed_utc seconds row
#>       q1      r01  pass labelled        <NA>          <NA>      NA   1
#>       q2      r01  fail labelled        <NA>          <NA>      NA   2
#>       q3      r01  fail labelled        <NA>          <NA>      NA   3
#>       q1      r02  pass labelled        <NA>          <NA>      NA   4
#>       q2      r02  fail labelled        <NA>          <NA>      NA   5
identical(attr(sheet_scores, "rubric_sha256"), rubric$rubric_sha256)
#> [1] TRUE
```

## From a review sample to a corrected estimate

The steps above meet in one loop: draw the runs people grade, write them
blind sheets, read the sheets back, and use the grades to validate a
judge and correct its accuracy figure. Here two arms add numbers through
a stand-in model. `careful` gets 9 sums in 10 right and `hasty` 1 in 5:

``` r

sums <- hr_reference(items = setNames(as.list(sprintf("What is %d plus %d?", 1:40, 1:40)),
                                      sprintf("s%02d", 1:40)),
                     labels = as.character(2 * (1:40)),
                     cluster = rep(sprintf("c%d", 1:10), each = 4), split = "test")
adder <- hr_mock_client(function(messages, params) {
  ask <- messages[[1]]$content
  k <- as.integer(sub(".*What is ([0-9]+) plus.*", "\\1", ask))
  right <- if (startsWith(ask, "Careful")) k %% 10 != 0 else k %% 5 == 0
  as.character(if (right) 2 * k else 2 * k + 1)
})
careful <- hr_arm("careful", function(item, ctx) ctx$call(paste("Careful:", item))$text)
hasty <- hr_arm("hasty", function(item, ctx) ctx$call(paste("Quick:", item))$text)
sum_bench <- hr_benchmark(list(careful, hasty), sums, runs = 5, client = adder)
queue <- hr_review_sample(sum_bench, 160, overlap = 0.25, unit = "run", seed = 31)
queue
#> <hr_review_sample> estimate: 160 run(s), 160 row(s); seed 31; proportional allocation
#>  stratum N   n   inclusion_prob
#>  all     400 160 0.4000        
#>   Double-labelled: 40 run(s) (overlap 0.25).
#>   Expected rows per class in the sample, estimated from the scorer's verdicts (`correct`) on the population:
#>     pass: 88.0 expected (220 in the population)
#>     fail: 72.0 expected (180 in the population)
#>   Admission route for a claim that a judge stands in for people (a scoring claim needs none):
#>     (ceiling route: the judge's kappa with people against the kappa between one fixed pair of people on the double-labelled units)
#>     ceiling route supported with one fixed pair of raters, but 40 double-labelled runs is under 50, where the kappa interval is about plus or minus 0.2.
#>     alternative annotator test possible if 3 or more annotators each label 30 or more of these 160 runs.
```

### Registering the claim

Before anyone grades, register what the judge must show.
[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
writes down the bounds and the claim with the time it was made and a
SHA-256. A scoring claim uses the judge as a scorer whose figure
people’s grades correct, and needs only sensitivity, specificity and
swap inconsistency, the share of items whose verdict changed when the
order did. A replacement claim says the judge stands in for the people,
and adds a route. The queue supports the ceiling route: its 40
double-labelled runs go to one fixed pair, though 40 is under the 50 the
design asks for.

``` r

sums_registration <- hr_judge_registration(sens_min = 0.85, spec_min = 0.50,
                                           claim = "replacement", route = "ceiling",
                                           task = "sums")
sums_registration
#> <hr_judge_registration> replacement claim, route ceiling
#>   origin: session, record_sha256 d85a12a25da3, created 2026-12-31T16:36:12.427Z
#>   task: sums
#>   sensitivity lower bound >= 0.85, specificity lower bound >= 0.50
#>   swap inconsistency <= 0.10
#>   judge kappa within 0.10 of the human kappa (one fixed pair)
registration_path <- file.path(tempdir(), "sums-registration.json")
hr_judge_registration_save(sums_registration, registration_path)
```

Keep the file with the queue, or send it to whoever checks the claim,
before the sheets go out. Its `created_utc` then comes before the time
the grades are read in.

### Review sheets

[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
writes the sample as judge sheets, one per reviewer. Give it the outputs
[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
reads from the traces, with the question and the reference answer added,
since the rubric grades against a reference. The sheet has no arm, no
run, no judge verdict and nothing about the draw. Each row has an opaque
`item_id`, and the rows are in an order drawn from the seed, by default
the queue’s own:

``` r

queue_out <- hr_bench_outputs(sum_bench, queue)
queue_out$question <- unlist(sums$items)[queue_out$item]
queue_out$reference <- unlist(sums$labels)[queue_out$item]
review_path <- file.path(tempdir(), "sums.csv")
review <- gr_review_sheet(queue, queue_out, review_path, rubric = rubric,
                          reviewers = c("r01", "r02", "r03"))
names(review)
#> [1] "item_id"       "reviewer"      "question"      "candidate"    
#> [5] "reference"     "rubric_id"     "rubric_sha256" "verdict"      
#> [9] "note"
basename(attr(review, "paths"))
#> [1] "sums_r01.csv"          "sums_r02.csv"          "sums_r03.csv"         
#> [4] "sums_instructions.txt" "sums_assignment.csv"
```

The 40 double-labelled runs go to one fixed pair, the first two
reviewers, and the other 120 are dealt out so that each is graded once
and the work is about even. Nothing on a sheet marks a shared run. The
assignment file says who grades what and which run each row is; it
unblinds the sheets, so keep it from the reviewers. Send each reviewer
their own sheet, `sums_<id>.csv`, and the shared
`sums_instructions.txt`, which gives the levels, the anchors and the
rubric’s `rubric_sha256`. A queue with double-labelled runs and one
reviewer stops with class `gr_review_overlap`.

``` r

review_assignment <- attr(review, "paths")[5]
assigned <- read.csv(review_assignment, fileEncoding = "UTF-8-BOM")
table(assigned$reviewer, shared = assigned$double_labelled)
#>      shared
#>       FALSE TRUE
#>   r01    27   40
#>   r02    27   40
#>   r03    66    0
```

Each reviewer writes `pass` or `fail` in `verdict`. Here the grading is
simulated: a reviewer passes a sum that matches the reference, and `r02`
slips on every twelfth row:

``` r

grade_sheet <- function(file, slip = 0) {
  s <- read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character")
  s$verdict <- ifelse(s$candidate == s$reference, "pass", "fail")
  if (slip) {
    off <- seq(slip, nrow(s), by = slip)
    s$verdict[off] <- ifelse(s$verdict[off] == "pass", "fail", "pass")
  }
  write.csv(s, file, row.names = FALSE, na = "")
}
review_files <- attr(review, "paths")[1:3]
grade_sheet(review_files[1])
grade_sheet(review_files[2], slip = 12)
grade_sheet(review_files[3])
```

Read the sheets back with the rubric and the assignment. Without the
assignment, three reviewers with different rows would look incomplete
and warn with class `gr_labels_missing`. With it, the read checks each
row against the reviewer it was given to, warns only when an assigned
row is missing, and joins the run and draw back to each label:

``` r

review_labels <- gr_read_labels(review_files, "judge", rubric = rubric,
                                assignment = review_assignment)
head(review_labels[, c("reviewer", "verdict", "arm", "row", "inclusion_prob")], 3)
#>   reviewer verdict     arm row inclusion_prob
#> 1      r01    pass careful 303            0.4
#> 2      r01    pass careful 383            0.4
#> 3      r01    pass careful 173            0.4
```

[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
turns the labels into scores on the rubric. If the pair disagree on a
shared run, an adjudicator settles it, simulated here as before:

``` r

review_scores <- gr_labels_scores(review_labels)
to_settle <- hr_scores_consensus(review_scores, "adjudicated")
open_rows <- to_settle$item_id[to_settle$conflict]
open_label <- review_labels[match(open_rows, review_labels$item_id), ]
review_settled <- hr_scores_consensus(review_scores, "adjudicated",
  adjudication = data.frame(item_id = open_rows,
                            value = ifelse(open_label$candidate == open_label$reference,
                                           "pass", "fail")))
attr(review_settled, "conflicts")
#> [1] 0
```

### Validating and correcting the judge

The judge grades every run of the benchmark. This one is lenient: it
also passes a sum one off the reference when the reference is a multiple
of 8. Each verdict is named by the run’s ledger id, and the assignment
turns the sampled runs’ ids into the sheet’s:

``` r

lenient <- hr_mock_client(function(messages, params) {
  shown <- messages[[2]]$content
  response <- as.integer(sub("(?s).*Response to grade:\\s*([0-9]+).*", "\\1", shown,
                             perl = TRUE))
  reference <- as.integer(sub("(?s).*Reference answer:\\s*([0-9]+).*", "\\1", shown,
                              perl = TRUE))
  ok <- response == reference || (abs(response - reference) == 1 && reference %% 8 == 0)
  sprintf('{"verdict": "%s", "reason": "Compared."}', if (ok) "pass" else "fail")
})
all_out <- hr_bench_outputs(sum_bench)
all_ref <- unlist(sums$labels)[all_out$item]
run_verdicts <- lapply(seq_len(nrow(all_out)), function(i) {
  hr_judge(all_out$output[i], lenient, mode = "grade", reference = all_ref[i],
           model = "mock-judge", rubric = rubric)
})
names(run_verdicts) <- all_out$ledger_id
sheet_id <- assigned$item_id[match(names(run_verdicts), assigned$ledger_id)]
on_sheet <- run_verdicts[!is.na(sheet_id)]
names(on_sheet) <- sheet_id[!is.na(sheet_id)]
review_pairs <- hr_scores_judge_labels(review_scores, on_sheet, consensus = review_settled,
                                       judge_config = graded)
hr_judge_validate(graded, review_pairs, B = 200)
#> <hr_judge_validation> config 6ee3f529e08f (grade, mock-judge)
#>   origin: session, record_sha256 97dbb6b107d5
#>   task: not given, labels_sha256 e2450ec010f3
#>   items: 160 labelled (89 positive, 71 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.713 [0.598, 0.807]
#>   sensitivity: 0.989 [0.939, 0.998], n = 89, half-width 0.029
#>   specificity: 0.704 [0.590, 0.798], n = 71
#>   swap inconsistency: 0.000 [0.000, 0.023], 0 of 160
```

The judge passes about 3 in 10 failing sums.
[`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
corrects its accuracy figure with the people’s grades. It takes one
value per benchmark row, `NA` off the sample, and the sample’s inclusion
probabilities from the labels:

``` r

judge_pass <- vapply(run_verdicts, function(j) j$value %in% rubric$pass_levels, logical(1))
at <- match(review_settled$item_id, review_labels$item_id)
human_pass <- rep(NA, nrow(sum_bench))
human_pass[review_labels$row[at]] <- review_settled$value == "pass"
review_pi <- rep(NA, nrow(sum_bench))
review_pi[review_labels$row[at]] <- review_labels$inclusion_prob[at]
```

You want a figure for each arm, so call it once per arm and take the
same rows from every argument. The 200 rows of an arm fall in 10
clusters of four sums, so they are not independent; `cluster` widens the
interval to allow for that:

``` r

corrected <- do.call(rbind, lapply(c("careful", "hasty"), function(a) {
  rows <- sum_bench$arm == a
  one <- hr_judge_ppi(judge_pass[rows], human_pass[rows], inclusion_prob = review_pi[rows],
                      cluster = sum_bench$cluster[rows])
  data.frame(arm = a, graded = sum(!is.na(human_pass[rows])),
             one[, c("judge_mean", "estimate", "lower", "upper")],
             truth = mean(sum_bench$correct[rows]))
}))
corrected
#>       arm graded judge_mean  estimate     lower     upper truth
#> 1 careful     82       0.95 0.8787500 0.7551103 1.0023897   0.9
#> 2   hasty     78       0.40 0.2053483 0.1089581 0.3017386   0.2
```

The judge alone puts `careful` at 0.950 and `hasty` at 0.400, because it
is lenient and `hasty` gives it more wrong sums to pass. With the graded
runs the estimates are 0.879 and 0.205. Both intervals hold the true
shares, 0.90 and 0.20, which you see here only because each sum has an
exact answer. The interval is a normal approximation, so its end can
pass 1, as it does for `careful`.

These are two separate intervals. harnessr gives none for the corrected
difference between the arms, so do not read one from these two.

### Admission

The correction works for a poor judge too. Admission tests whether the
judge meets the bounds you registered for a claim. Validate again with
the registration, and pass the people’s scores as the ceiling. The 40
runs both `r01` and `r02` graded give the kappa between them, on the
same pass and fail collapse as the judge’s. The two kappas use different
labels and runs. The judge’s is against the settled label in
`review_pairs`, the adjudicated consensus, over all 160 runs. The
people’s is `r01` against `r02` on the 40 shared runs. A settled label
holds less noise than one reviewer’s grade, which tends to favour the
judge.

``` r

admit_validation <- hr_judge_validate(graded, review_pairs, B = 200, ceiling = review_scores,
                                      registration = sums_registration)
admit_validation
#> <hr_judge_validation> config 6ee3f529e08f (grade, mock-judge)
#>   origin: session, record_sha256 ab53f0d88532
#>   task: not given, labels_sha256 e2450ec010f3
#>   registration: record_sha256 d85a12a25da3; labels imported: 2026-12-31T16:36:12Z
#>   items: 160 labelled (89 positive, 71 negative), 0 unresolved, 0 dropped
#>   scale: binary collapse of the rubric's levels; positive = pass (its pass levels), every other level negative
#>   kappa:       0.713 [0.598, 0.807]
#>   sensitivity: 0.989 [0.939, 0.998], n = 89, half-width 0.029
#>   specificity: 0.704 [0.590, 0.798], n = 71
#>   human ceiling: kappa 0.899 [0.750, 1.000] between r01, r02, 40 double-labelled items
#>     flag: 40 items is under the 50 the ceiling design asks for; the interval is 0.250 wide (plus or minus 0.125).
#>   swap inconsistency: 0.000 [0.000, 0.023], 0 of 160
```

The print flags the ceiling: 40 runs is under the 50 the design asks
for, and the kappa between the two people has an interval 0.25 wide.
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
reads the record against the registration, gives a reason for each
condition, and leaves the record as it was:

``` r

hr_judge_admit(admit_validation, hr_judge_registration_read(registration_path))
#> <hr_judge_admission> not admitted for a replacement claim by the ceiling route
#>   thresholds: registered (from the registration); the registration was made at 2026-12-31T16:36:12.427Z, in the second the scores were imported (2026-12-31T16:36:12Z, kept to the second); their order within that second is not shown
#>   record: config 6ee3f529e08f, record_sha256 ab53f0d88532, task sums
#>   sensitivity pass       lower bound of the Wilson interval 0.939 is at or above 0.85
#>   specificity pass       lower bound of the Wilson interval 0.590 is at or above 0.50
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   ceiling     fail       judge kappa 0.713 is below the human kappa 0.899 by 0.186, outside the margin 0.10; the ceiling rests on 40 items, under the 50 the design asks for
#>   Routes the record supports for a replacement claim:
#>     ceiling: supported, one fixed pair on 40 items, under the 50 the design asks for
#>     alternative annotator test: not supported (2 rater(s); it needs 3 or more)
```

The judge meets the bounds on sensitivity, specificity and swap
inconsistency and fails the ceiling. Its kappa with the settled labels,
0.713, is 0.186 below the kappa between `r01` and `r02`, outside the
registered margin of 0.10, so it is not admitted to stand in for them.
The last two lines say which routes this design supports: the ceiling,
on fewer runs than it asks for, and not the alternative annotator test,
which needs three or more raters on the double-labelled runs.

A scoring claim with the same bounds needs no ceiling, and passes. Given
to
[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
directly, with the record at hand, the bounds are labelled post hoc:

``` r

hr_judge_admit(admit_validation, sens_min = 0.85, spec_min = 0.50)
#> <hr_judge_admission> admitted for a scoring claim
#>   thresholds: post hoc (from the arguments); the thresholds were given to hr_judge_admit(), with the record at hand
#>   record: config 6ee3f529e08f, record_sha256 ab53f0d88532
#>   sensitivity pass       lower bound of the Wilson interval 0.939 is at or above 0.85
#>   specificity pass       lower bound of the Wilson interval 0.590 is at or above 0.50
#>   swap        pass       swap inconsistency 0.000 is at or below 0.10
#>   Routes the record supports for a replacement claim:
#>     ceiling: supported, one fixed pair on 40 items, under the 50 the design asks for
#>     alternative annotator test: not supported (2 rater(s); it needs 3 or more)
```

For the label to read “registered”, register the scoring claim before
the sheets go out, as the replacement claim was here.

### The admission gate

An admission decides whether the judge’s scores count as accuracy. Pass
it to
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
with the record it was made from. The judge grades each of the 400 runs
in two orders, so give it a governor with room for 800 calls. With the
scoring admission, which passed, the benchmark’s rows stay reportable:

``` r

judge_limits <- function() hr_governor(max_calls = 800)
scoring <- hr_judge_admit(admit_validation, sens_min = 0.85, spec_min = 0.50)
admitted_judge <- hr_scorer_judge(graded, admit_validation, lenient,
                                  governor = judge_limits(), admission = scoring)
hr_benchmark(list(careful, hasty), sums, runs = 5, client = adder, scorer = admitted_judge)
#> <hr_bench> 2 arm(s) x 40 item(s) in 10 cluster(s) x 5 run(s); split test; scorer judge_6ee3f529e08f
#>  arm     accuracy runs wrong failed budget_stop usd   
#>  careful 0.950    200   10   0      0           0.0000
#>  hasty   0.400    200  120   0      0           0.0000
#>   cost: $0.0000 across mock-model, prices as of 2026-12
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
```

With the replacement admission, which failed, the judge is a triage
tool. Every row gets `reportable = FALSE`, the print moves the accuracy
to a `triage` column, and
[`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
refuses a benchmark with no reportable rows:

``` r

replacement <- hr_judge_admit(admit_validation,
                              hr_judge_registration_read(registration_path))
triage_judge <- hr_scorer_judge(graded, admit_validation, lenient,
                                governor = judge_limits(), admission = replacement)
triage_bench <- hr_benchmark(list(careful, hasty), sums, runs = 5, client = adder,
                             scorer = triage_judge)
triage_bench
#> <hr_bench> 2 arm(s) x 40 item(s) in 10 cluster(s) x 5 run(s); split test; scorer judge_6ee3f529e08f
#>  arm     accuracy triage runs wrong failed budget_stop usd   
#>  careful -        0.950  200   10   0      0           0.0000
#>  hasty   -        0.400  200  120   0      0           0.0000
#>   cost: $0.0000 across mock-model, prices as of 2026-12
#>   400 row(s) were scored by a judge that failed admission (admission c691bf58ea86): their accuracy is triage, the triage column alone, and is not reportable.
#>   Descriptive only: accuracy is the mean over runs within each item, then over labelled items, with no interval.
try(hr_report(triage_bench, B = 200))
#> Error in hr_report(triage_bench, B = 200) : 
#>   `bench` has no reportable rows: its judge failed admission, so its scores are triage, not evidence. Score with an admitted judge to report accuracy.
```

An admission made from another record or for another configuration stops
with class `hr_judge_admission_mismatch`, and one changed after it was
made with `hr_judge_admission_hash_mismatch`. Without an admission the
rows stay reportable, and the first such scorer in a session warns with
class `hr_judge_not_admitted` that its accuracy is triage. This default
is provisional; see “Where defaults come from” in
[`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md).
The benchmark keeps the scorer’s kind, the hash of its code, and the
judge’s configuration, validation and admission hashes in its
`scorer_provenance` attribute:

``` r

str(attr(triage_bench, "scorer_provenance"))
#> List of 8
#>  $ kind             : chr "judge"
#>  $ name             : chr "judge_6ee3f529e08f"
#>  $ fn_sha256        : chr "2a3d0d5815e55aa5d1edf528b52a4239f5f726424293a1acee34a8cf2bf8cc75"
#>  $ fn_hash_method   : chr "deparse"
#>  $ config_hash      : chr "6ee3f529e08f95cd589b87f48ce52fcdb122d1890fb91913f3f92e89ca889d78"
#>  $ validation_sha256: chr "ab53f0d8853285439158c13603e25ffd4eded3f6ef32a984ebe0c8e125d978ae"
#>  $ admission_sha256 : chr "c691bf58ea860b9d206d89293fb730fc30a4f5e590bd2aecfc116f1ec4ad4bd2"
#>  $ admitted         : logi FALSE
```

## Sharing a validation record

A validation record holds for one judge configuration, and anyone who
runs that configuration can use it.
[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
writes the record `v` from above as a `"harnessr-judge-validation"`
file, and
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
reads it back:

``` r

labels <- data.frame(judge = judged, human = human)
record_path <- tempfile(fileext = ".json")
hr_judge_validation_save(v, record_path)
shared <- hr_judge_validation_read(record_path)
shared
#> <hr_judge_validation> config e9b61470aa4b (grade, mock-judge)
#>   origin: file, record_sha256 7bd9f09a4ad7
#>   task: not given, labels_sha256 882720647ca0
#>   items: 120 labelled (60 positive, 60 negative), 2 unresolved, 0 dropped
#>   kappa:       0.850 [0.750, 0.950]
#>   sensitivity: 0.933 [0.841, 0.974], n = 60, half-width 0.067
#>   specificity: 0.917 [0.819, 0.964], n = 60
#>   swap inconsistency: 0.017 [0.005, 0.059], 2 of 120
hr_judge_valid(shared, cfg)
#> [1] TRUE
```

The file is canonical JSON in the envelope “Files harnessr writes” in
[`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
describes. Beside the figures it stores how they were made: `B` and
`seed` of the bootstrap, the minimums per class, the value counted as
positive, an optional `task` and `labels_sha256`, the SHA-256 of the
label table. `record_sha256` is the SHA-256 of the file’s canonical JSON
without `record_sha256` and `harnessr`. The reader computes it again and
refuses a file that has changed since it was written, with
`hr_judge_validation_hash_mismatch`:

``` r

bent <- sub('"n_pos":60', '"n_pos":61', as_json(v, pretty = FALSE), fixed = TRUE)
tryCatch(hr_judge_validation_read(bent), hr_judge_validation_hash_mismatch = conditionMessage)
#> [1] "The file's content does not match its `record_sha256`: it was changed or damaged after it was written."
```

A record read from a file has `origin = "file"`.
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
checks it by its `record_sha256`, then compares its `config_hash` with
your configuration’s hash as it does for a record of your own. A record
made for another model fails:

``` r

hr_judge_valid(shared, hr_judge_config("other-judge", cfg$rubric, mode = "grade"))
#> [1] FALSE
#> attr(,"reason")
#> [1] "the judge configuration changed since validation (model)"
```

`task` names the task the labels came from.
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
does not compare it with anything, so a record made on one task passes
on another. Print the record and read its task before you rely on it.

`record_sha256` shows the file has not changed since someone wrote it.
It cannot show who wrote it, that a judge gave those verdicts or that
people made the labels: anyone can write a record with good figures and
a label table that gives them.
[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
therefore refuses a record read from a file, with class
`hr_judge_unverified`, even when
[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
accepts it:

``` r

tryCatch(hr_scorer_judge(cfg, shared, grader_judge),
         hr_judge_unverified = function(e) "refused")
#> [1] "refused"
```

You can go on in three ways, and each proves a different, limited thing:

- [`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  recomputes the figures from the label table you were sent and makes no
  model calls. A match shows the table gives the record’s counts and
  estimates. It cannot show that a judge gave the `judge` column or that
  people gave the `human` column. The scorer still refuses the record
  after a check.
- `trust = TRUE` in
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  uses the record as it is. The scorer’s trace names the record by its
  `record_sha256` under `meta$validation`, so a reader of the trace sees
  that the scores rest on a record nobody reproduced. It adds no
  evidence about the record.
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  runs your judge on the shared items through your client, one request
  per item and order, and validates its verdicts against the shared
  human labels with the record’s `B` and `seed`. The result is a record
  made in your session, which the scorer accepts. It shows what your
  judge says on those items. It cannot show that people made the labels.

The check compares counts exactly, point estimates within 1e-9 and the
kappa interval within `tolerance` (0.01), and leaves out `validated_at`
and `hash`. One changed label fails it:

``` r

hr_judge_validation_check(shared, labels)
#> <hr_judge_validation_check> the labels give the record's figures
#>   labels_sha256: matches (882720647ca0)
#>   A match shows the labels give these figures, not who made the labels.
changed <- labels
changed$human[1] <- !changed$human[1]
hr_judge_validation_check(shared, changed)$ok
#> [1] FALSE
```

Trusting the record writes it to the trace:

``` r

trusted <- hr_scorer_judge(cfg, shared, grader_judge, trust = TRUE)
trusted$trace$meta$validation[c("origin", "trusted")]
#> $origin
#> [1] "file"
#> 
#> $trusted
#> [1] TRUE
```

To revalidate, you need the items the labels were made on. Here each
item’s response states the right figure where the simulated judge passed
it, and a stand-in judge reads the response:

``` r

items <- data.frame(response = ifelse(judged %in% TRUE, "Revenue was 45.2 million.",
                                      "Revenue was 51.8 million."),
                    reference = "45.2 million")
revenue_judge <- hr_mock_client(function(messages, params) {
  response <- sub(".*Response to grade:\n([^\n]*).*", "\\1", messages[[2]]$content)
  ok <- grepl("45.2 million", response, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "Compared."}', if (ok) "pass" else "fail")
})
mine <- hr_judge_revalidate(shared, cfg, items, human, revenue_judge)
mine$origin
#> [1] "session"
attr(mine, "trace")$calls
#> [1] 240
rbind(shared = shared$kappa, mine = mine$kappa)
#>        estimate     lower     upper
#> shared     0.85 0.7497045 0.9497235
#> mine       0.85 0.7497045 0.9497235
inherits(hr_scorer_judge(cfg, mine, revenue_judge), "hr_scorer")
#> [1] TRUE
```

The kappa figures match: the stand-in gives the verdicts the simulated
judge gave, and the two items that judge left unresolved now fail, which
counts the same way. The swap inconsistency differs, since the stand-in
never changes its verdict with the order. A large gap between a shared
record and yours means the judge, the items or the labels are not what
the record says.

A rubric file carries records in its `validations` array, each the
object a validation file holds.
[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
adds one made for a configuration built from that rubric, and
[`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
reads each with
[`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
so they come back with `origin = "file"`. Attaching a record leaves
`rubric_sha256` as it was:

``` r

graded_v <- hr_judge_validate(graded, data.frame(judge = ifelse(judged %in% TRUE, "pass", "fail"),
                                                 human = ifelse(human, "pass", "fail")),
                              B = 200)
with_record <- hr_rubric_attach(rubric, graded_v)
identical(with_record$rubric_sha256, rubric$rubric_sha256)
#> [1] TRUE
rubric_path <- tempfile(fileext = ".json")
hr_rubric_save(with_record, rubric_path)
hr_rubric_read(rubric_path)$validations[[1]]$origin
#> [1] "file"
```

### The rubric test vector

Below are the rubric block of the small rubric in the code, written as
canonical JSON, and its SHA-256. Before writing it,
[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
trims each string, writes a missing or `NA` example field as `""`, keeps
the levels in their order and puts the pass levels in that order. The
package’s authors computed the hash outside harnessr, with `sha256sum`
on the text and with Python’s
`json.dumps(block, sort_keys=True, separators=(",", ":"), ensure_ascii=False)`
and `hashlib.sha256`, and the package’s tests check the same vector.

``` r

hr_rubric("Does the response give the reference's answer?",
          anchors = c(fail = "States another figure, or none.",
                      pass = "States the same figure as the reference."),
          examples = data.frame(input = "What was revenue in 2024?",
                                output = "Revenue came to 45.2 million.",
                                grade = "pass", why = NA))
```

``` json
{"anchors":{"fail":"States another figure, or none.","pass":"States the same figure as the reference."},"criterion":"Does the response give the reference's answer?","examples":[{"grade":"pass","input":"What was revenue in 2024?","output":"Revenue came to 45.2 million.","why":""}],"levels":["pass","fail"],"pass_levels":["pass"],"reference":"required","scale":"nominal"}
```

SHA-256:
`20817ad5f397b96432f5adb271cadf23c85d3889d223c95af3e8f2ed1b2c7d91`

## Next

- [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md):
  references, arms, scorers, the report and its intervals, and the
  statistics functions
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  rests on.
- [`vignette("compare")`](https://elkronos.github.io/harnessr/articles/compare.md):
  a judge compared against labels, with its report.
- [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md):
  the rubric, validation and registration file formats, and a store that
  keeps validation records, registrations and human scores on its
  heldout side.
- [`vignette("review-check")`](https://elkronos.github.io/harnessr/articles/review-check.md):
  several reviewers and agreement on a literature review.
- [`?hr_judge_validate`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md),
  [`?hr_judge_admit`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  and
  [`?hr_scores`](https://elkronos.github.io/harnessr/reference/hr_scores.md):
  every rule, with its references.
