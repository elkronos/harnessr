# Version 0.5

## Version 0.5.0 (readgpt)

### New

- **[`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md):
  the run, written out so somebody else can check it.** One
  self-contained HTML file: the protocol as fixed in advance, what
  happened to every document, every extracted value with the sentence
  and page it came from and whether that sentence is really there, what
  was written and which rows each claim rests on, and what the whole
  thing cost. No new dependencies; pass whichever stages you ran.

  Everything in it was already recorded, across four objects and half a
  dozen data frames, which is why in practice nobody looked at it. This
  is not for the person who ran the review, who can index into
  `$evidence`. It is for the reviewer, co-author or regulator who did
  not, and whose question is “how do you know?”

  **It does not flatter the run.** Unverified quotes, documents that
  could not be read, screening calls the model declined to make, fields
  nothing supported and citations pointing at rows that do not exist are
  all counted near the top. An audit that showed only what worked would
  look like diligence and be the opposite of it.

  **And it says what the checking does not establish.** That a quoted
  sentence occurs in the chunk it was credited to is not evidence that
  it supports the value taken from it, nor that the value is right. What
  the check rules out is the quote having been invented, which is the
  failure that is otherwise invisible. A verification column a reader
  over-reads is worse than no column.

### Fixed

- **An unknown token count is no longer costed as a free one.**
  `gr_estimate_cost()` summed with `na.rm = TRUE`, so
  `gr_estimate_cost(model, NA, NA)` returned `0`: a run whose size
  nobody knew, reported as having cost nothing. That is the defect
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  was fixed for in 0.3.0, in a different function. Unknown now comes
  back `NA`, so a total cannot quietly omit it; `NULL` still means none,
  because a length-zero sum really is zero.

- **A provider that reports no usable token count falls back instead of
  reporting zero.** `gr_ellmer_client()` reads `chat$get_tokens()`,
  whose shape varies by provider. A column that was present but held
  `NA` (or text, which some providers give) summed with `na.rm = TRUE`
  to `0`, which is finite, so the fallback to the local estimate never
  fired and a real call went into the trace as having spent no tokens.

  Its two tests were also the only ones in the suite that always
  skipped, because CI never installed `ellmer`. It does now, and the
  first time they ran, one failed: its stub carried three of the five
  methods the adapter requires and its own comment said “the three
  methods”, a drift nothing could catch while the test skipped
  everywhere. The stub is now built against the requirement list, and a
  new test asks the real
  [`ellmer::Chat`](https://ellmer.tidyverse.org/reference/Chat.html)
  whether it has those methods rather than asking a stub written to
  match.

  Running it then surfaced a second fault in the same stub: its
  `clone()` copied the bindings but not the closures, so the copied
  methods still wrote to the *original*. `clone$set_turns()` emptied the
  caller’s turns and left the clone’s untouched. That is exactly
  backwards, and it made the adapter look as though it mutates a chat it
  does not. The stub is a factory now, so a clone is a new object whose
  methods close over itself, and it checks that isolation as it is built
  rather than leaving it to surface as a confusing expectation later.

- **Two more fixtures that could drift from the source, now guarded.**
  Sweeping for the same shape found the shared test mock branching on
  phrases lifted from three real prompts. Reword one and the mock
  silently stops matching, returns its generic answer, and the `rerank`
  and `iterative` tests keep passing against the *degraded* path,
  because both fall back gracefully on output they cannot parse. A test
  that quietly changes what it tests is worse than one that fails. The
  guard reads the phrases out of the fixture rather than repeating them,
  so it cannot fall behind what it guards.

  And `.gr_evidence_kind`, which decides whether a reader’s quotes are
  checked at all: a reader missing from it falls back to “verbatim”,
  meaning text copied out of the document and so never verified. Every
  reader was present, but nothing said so; now something does. A stale
  entry for `page`, which is a segmenter rather than a reader, is gone.

- **[`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)**
  returns the same counts as a data frame: sources given, duplicates
  removed, screened, included, excluded, unclear, unreadable, extracted,
  and values with no verbatim span. Every source is accounted for at
  every stage it reached, so the arithmetic closes.

## Version 0.5.1 (readgpt)

### New

- **A review that reads like a review: citations by name, a reference
  list, and a coherence pass.**
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  produced prose citing `[study 3]`, with no reference list and no
  connective tissue between sections. It is now capable of the thing
  people need to publish.

  `cite_style` renders the markers as `(Smith & Okafor, 2019)`, merging
  adjacent markers into one citation, disambiguating a shared
  author-year as 2019a and 2019b, and handling the author-list shapes
  that turn up, including the lowercase particles (`van der Berg`,
  `de la Cruz`) that a requires-a-capital rule drops silently.
  `references = TRUE` appends a list built from the studies the finished
  text actually cites, alphabetical under author-year and numbered by
  study otherwise, because the list has to be labelled by whatever the
  prose uses to point into it.

  The writing model is never shown who wrote a study. Adding
  bibliographic fields to a schema put “authors: Smith, J., Okafor, A.”
  in front of a model asked to cite `[study 1]`, and a model that can
  see a name will write “Smith and Okafor (2019) found…” instead of the
  marker: a citation checked by nothing and rendered by nothing, which
  is the model asserting an attribution and the one thing this design
  exists to prevent. The document filename went the same way and for the
  same reason: academic PDFs are routinely called
  `Smith2019_CognitiveLoad.pdf`, which leaks an author and a year
  through the one field nobody thinks of as bibliographic. Both are
  withheld from the writing prompt and applied afterwards, so a model
  cannot misattribute a study whose authors it was never told. If a
  bibliographic value is also a finding, extract it a second time under
  a name of its own.

  The model still writes `[study 3]`, always, and rendering happens
  afterwards from the table. A marker can be checked exactly against the
  rows that exist; verifying “Smith & Okafor (2019)” would mean matching
  a name the model wrote against a name in the table, and near-misses
  (Smith for Smyth, 2019 for

  2018. are both the errors that matter and the ones fuzzy matching
        forgives. A rendered citation is therefore a fact about the
        extraction, and `$text_marked` keeps the marker form so the
        check can be re-run on what was published. A study that cannot
        be named makes the whole run fall back to markers rather than
        mixing names and numbers or inventing “n.d.”.

  `coherence = TRUE` runs one further call over the assembled draft, so
  the independently-written sections read as one argument. Its output is
  checked rather than trusted, because this is the one step that could
  quietly undo the guarantee the rest of the pipeline exists to give: a
  revision that added a citation, dropped one, or ran into the model’s
  output limit is discarded with a warning and `$draft` is what you get.
  It is budgeted for the whole document, which is what it rewrites,
  rather than for a section.

  `style` carries a register
  (`"formal academic; hedge claims; past tense for findings"`) into both
  the section and coherence prompts, appended rather than substituted,
  so the rules about citing every claim and inventing nothing hold
  whatever voice is asked for.

- **[`gr_inventory()`](https://elkronos.github.io/harnessr/reference/gr_inventory.md):
  what is in a folder, before you read any of it.** Every other pre-run
  check here is per document and happens once the run is already going:
  `preflight()` estimates a document’s cost as
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  is called, and `extract_pdf()` decides a page needs OCR while
  extracting that page. Both are the right check in the wrong place for
  a corpus. Point
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  at four hundred PDFs and you learn that a hundred and eighty are
  scans, and that tesseract is not installed, after paying for the two
  hundred and twenty that were not. This is the same discipline one
  level up, and deliberately not an LLM step: whether a page carries a
  text layer is a character count, whether a file has an extractor is a
  lookup, and asking a model either would be slower, cost money and be
  less accurate than the answer already on disk.

  One row per file **including** the ones that will not be read, because
  “180 of your files were skipped” is the finding and a table of
  survivors cannot report it. A file whose extractor’s package is absent
  is `needs_package`, not `ready`, and is left out of the token total
  and the cost floor, because sizing a run that cannot happen is worse
  than not sizing it. A file reachable by two paths (a `latest -> v3`
  symlink beside the versions it points at) is surveyed once. No file
  can stop the survey either: a corrupt PDF, a binary file wearing a
  `.txt` extension, a broken symlink or anything unforeseen becomes a
  row saying so, which is the contract
  \[[`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)\]
  has always given a corpus run.

  It chooses nothing for you: no automatic routing of files to recipes,
  because a router that reads one document with `retrieve` and another
  with `stuff` returns a plausible answer built on part of a file with
  nothing saying so, and it makes
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  meaningless: the corpus no longer had *a* configuration.

- **Three ways a directory could quietly read as less than you gave
  it.** Found while writing the above, all in `corpus_sources()` and all
  silent.

  Files whose extension no extractor claims were **dropped without a
  word**, so a folder of `.doc` files (not `.docx`) read as an empty
  corpus and a mixed folder read as however much of it happened to be
  supported. It now warns, counts them by extension, and carries the
  list on the result.

  A document **lost the folder it came from**:
  [`basename()`](https://rdrr.io/r/base/basename.html) turned
  `2019/report.txt` and `2020/report.txt` into one name, and
  [`make.unique()`](https://rdrr.io/r/base/make.unique.html) then
  separated them as `report.txt` and `report.txt#1`, discarding the
  meaningful half and replacing it with an index that depends on sort
  order. Somebody who had filed by year could not tell their own rows
  apart. Labels are now relative to the directory, so the folder
  survives into `$summary` and into the extraction table.

  And the empty-directory error **never mentioned `recursive`**, which
  is the commonest cause by far: the default does not descend, so a
  folder of subfolders looks empty. It now counts the readable files
  sitting below and says so.

- **`preview`: the reader that decides how to read before reading.**
  Every other reader treats all chunks alike: `stuff` sends them all,
  `map_reduce` answers from each in turn, `retrieve` ranks them by
  similarity. None of them plans. `preview` builds an outline from
  section labels, sizes and short excerpts, asks once which sections
  must be read in full, which are worth scanning, and which cannot bear
  on the question, then reads accordingly and answers. Its traversal
  signature is `planned|1+s+1|none` (`planned` is a selection mode no
  other reader has), and the plan comes back in `ans$notes$plan`, so
  “sections 3 and 5 were not read” is a finding you can see rather than
  a silent economy.

  Three things keep the planner honest, because it is itself an LLM call
  about a long document and so prone to exactly the degradation this
  package exists to manage. Its outline is built from metadata and
  excerpts, never the full text, and is capped by the new
  `preview_tokens` setting; per-section excerpts shrink until the whole
  outline fits, so no section is hidden from it by truncation. Its
  output is a fixed schema. And a section the plan does not mention
  defaults to **read**, never to skip, because silence must not be able
  to lose a document’s contents. When no usable plan comes back at all,
  the reader reads everything, warns `gr_preview_degraded`, and marks
  the answer partial.

  A plan that marks every section skip reads nothing, rather than the
  whole document, which is what an empty plan used to read.

  It is called `preview` and not `survey` because a recipe already owns
  `survey`, and `as_recipe()` resolves recipes before readers, so a
  reader of that name would have been silently unreachable by string. A
  name owned by both now warns (`gr_ambiguous_name`) instead of quietly
  resolving to one of its two meanings.

- **A trace records the configuration that produced it.** Trace meta
  carried the recipe’s *name* and nothing about how it was set up, so
  two runs of `"thorough"` with `top_k = 3` and `top_k = 8` produced
  traces (and a
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  summary) that could not be told apart. For a package whose point is
  comparing configurations, the configuration has to be in the record.
  The preflight and segment steps now carry whatever differs from the
  defaults, `gr_compare()$summary` gains a `settings` column naming it,
  and every trace stamps the readgpt version that wrote it. A run that
  changed nothing reports nothing: the record says what the run did, not
  thirty defaults.

- **[`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  and
  [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md):
  the review starts at the search, not at a folder.** Reads RIS and
  BibTeX exports from any number of databases, deduplicates by DOI,
  matches the surviving records to documents on disk, and reports the
  counts PRISMA item 16 asks for: identified, duplicates removed,
  screened, sought, retrieved, not retrieved.
  [`gr_flow()`](https://elkronos.github.io/harnessr/reference/gr_flow.md)
  and the audit report now begin at identification rather than at
  “sources given”, which was already past the step that decides whether
  a review can be repeated.
  [`gr_search()`](https://elkronos.github.io/harnessr/reference/gr_search.md)
  carries the databases, queries, dates, limits and registration (items
  6, 7 and 24), so what was searched travels with the run instead of
  living in a lab notebook.

  The records also supply the author and year that `cite_style` renders.
  From an export they are data, joined onto the extraction table by file
  path, rather than values a model read off a title page, which is the
  loosest guarantee in the pipeline, for the one part of a citation that
  must be exactly right. The writing model is still never shown them.

  No model is called. Which paper a record is, and whether two records
  are one paper, are questions a DOI answers exactly. Everything is base
  R: the parsing is not the hard part, the dialect drift between
  databases is, and a dependency would only move that somewhere this
  package cannot see it. `DP` alone is “database provider” in the RIS
  specification and “date of publication” in what PubMed exports; read
  as the former, every PubMed record loses its year.

  Two judgements can attribute one paper’s findings to another, and both
  refuse rather than guess. Two records that both carry DOIs are never
  merged on a title match. And a document is matched by the path the
  export gave, the DOI in the filename, the title, or
  first-author-and-year, but an author and year shared by two records
  matches nothing, so two Smith 2019 papers and one `smith2019.pdf`
  claim nothing at all.

- **[`gr_reference()`](https://elkronos.github.io/harnessr/reference/gr_reference.md)
  and
  [`gr_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_calibrate.md):
  how often the screener is wrong, measured rather than assumed.** Draw
  a sample of a screening run for a person to judge blind, read the
  completed CSV back, and get the rates that sample supports, each with
  a Wilson interval and each refused when the sample is too small. It is
  what turns “we used an LLM” into a claim with a number attached, and
  it is the number a methods section needs.

  Agreement between two model passes is not a substitute. Two passes
  share weights, priors and blind spots, so their errors are correlated:
  they agree most confidently where they are both wrong, and the figure
  would read as reliability while meaning self-consistency.

  **Which rows the sample came from decides which questions it can
  answer**, and computing the rest anyway is worse than computing
  nothing. A sample of exclusions contains no kept records, so
  sensitivity comes out 0% and specificity 100%, artifacts of the frame
  that look exactly like findings. That frame reports the false omission
  rate instead, projected across the whole discarded pile: “about 17
  eligible studies lost, 6 to 47”. The frame is written as a column in
  the CSV, because an attribute does not survive
  [`write.csv()`](https://rdrr.io/r/utils/write.table.html), Excel and a
  fortnight.

  `"unclear"` counts as kept, not as a miss. A deferral goes to a
  person, and penalising it would punish the behaviour that makes the
  screener safe. Two sensitivities are reported where the frame allows,
  as deployed and strict, and the gap is the human reading left.
  Accuracy is not reported at all: at a realistic inclusion rate a
  screener that excluded everything would score ~95%, so Cohen’s kappa
  is given instead. Intervals are Wilson rather than normal, because
  screening proportions sit at the ends of the scale where the textbook
  interval returns \[1, 1\] from five observations.

### Fixed

- **A provider that omits its usage block no longer makes the call
  free.** `parse_response()` collapsed a missing, null or non-numeric
  `usage` (several OpenAI-compatible local servers omit it, and a
  gateway can strip it) to 0 tokens in and 0 out, so a real call was
  recorded and costed as nothing. That is the same fault 0.5.0 fixed in
  `ellmer_usage()` and `gr_estimate_cost()`, still alive on the path
  every HTTP user takes. The parser now reports NA and the call settles
  NA against the local count, as the ellmer adapter already did: the
  prompt was measured before it was sent and the reply is in hand, and
  the local tokenizer is biased to over-count, so the substitute errs
  towards charging too much. A figure the provider did report is kept as
  reported, including a genuine zero.

  Two neighbours of the same shape: a handler-built `gr_result` that
  left `usage` out took `list(0, 0)` where a bare-string reply from the
  same handler was counted locally, and `gr_trace_cost()` turned an
  unknown step count into 0 before summing, so a trace read back from a
  file with one unknown step reported a confident, too-small dollar
  figure beside an NA token total. Both now say unknown; the report
  renders that as a dash, where zero rendered as a price.

- **The two readers whose distinctness is a loop were never tested
  looping.** Line coverage over the whole suite found every line after
  `iterative`’s retrieve-assess loop dead, and `hierarchical`’s
  reduction body never executed once. The cause was the shared test
  client: it answers the iterative prompt with `can_answer: true` on
  round one, so the loop always stopped immediately, and every fixture
  document was small enough that one summarise pass always fit. Under
  those conditions the two readers claiming the most in their registered
  signatures (`topk|rounds*2|forward` and `all|N+tree+1|tree`) behaved
  as `retrieve` and `map_reduce`. The existing call-count assertion for
  `hierarchical` was `n + 1`, which is the arithmetic of the
  non-recursive case: the expectation had been written around what the
  fixtures happened to produce.

  Driven by hand both paths were correct, so nothing shipped broken. But
  a signature is a claim about behaviour, and nothing was checking that
  the behaviour happened. Two steering clients now do: one that refuses
  to answer so the loop runs, one whose summaries stay over a small
  context window so the tree has to fan in. The new tests assert rounds,
  distinct queries, accumulated chunks, tree depth, the `max_levels` cap
  and its warning. Each was confirmed to fail against a deliberately
  broken build before being kept.

  Sweeping the same way found three settings that no test ever set to a
  non-default value: `skim_model` and `summary_model` (the routing that
  sends the cheap per-chunk pass to a cheaper model, which is a headline
  cost feature) and `rerank_min_score`. All three are now checked, and
  reader coverage rose from 75.1% to 82.5%.
