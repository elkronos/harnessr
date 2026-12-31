# Articles

### Get started

Installing, the ideas, a first call, a first chain of your own, and a
first question about a document checked from start to finish. “All
articles” says what every guide covers. The map shows five things you
can build, step by step, and the main functions of each layer with the
guide that explains each.

- [Get started with
  harnessr](https://elkronos.github.io/harnessr/articles/harnessr.md):

  Install harnessr, make a first call and a first chain, and check a
  first answer about a document, all offline.

- [All
  articles](https://elkronos.github.io/harnessr/articles/articles.md):

  One paragraph for each guide: what it covers and which functions it
  shows.

- [Map of
  harnessr](https://elkronos.github.io/harnessr/articles/map.md):

  Five things you can build, with their steps, the parts you can
  exchange and the code. Then the main functions of each layer, grouped
  by what they do.

### Build your own

Build a harness from steps, starting with one call. Join steps into
chains and workflows, with checks, loops, agents and a person’s
approval. Replace a built-in part with one you wrote, and decide which
steps a rule or a model may take over from a person.

- [Your first harness: build it, change it, test
  it](https://elkronos.github.io/harnessr/articles/first-harness.md):

  Build a small harness from one call to a chain with a check, change a
  part, and compare the versions.

- [Building
  workflows](https://elkronos.github.io/harnessr/articles/workflows.md):

  Join steps with checks, loops, limits, agents and a person’s approval,
  and go on after a stop.

- [Composing steps into
  chains](https://elkronos.github.io/harnessr/articles/compose.md):

  Join your own and built-in steps into a chain, and make versions of it
  with other settings.

- [Extending
  harnessr](https://elkronos.github.io/harnessr/articles/extending.md):

  Replace a step, a reader, a tool or another part of harnessr with a
  function of your own.

- [Choosing how much to
  automate](https://elkronos.github.io/harnessr/articles/automate.md):

  See which steps wait for a person, which of them a rule or a model may
  take over, and which never may.

### Test what works

Find out which version works best for your work. Compare versions on
examples whose right answer you know, test a setting over tasks and
seeds before you adopt it, and check a model judge against people before
you rely on its grades.

- [Measuring and comparing
  configurations](https://elkronos.github.io/harnessr/articles/evaluate.md):

  Compare prompts, models or chains on examples whose right answer you
  know, and see what you may claim.

- [Experiments, calibration and
  proposals](https://elkronos.github.io/harnessr/articles/experiments.md):

  Compare settings over tasks and seeds, resume a study, and take a
  result to a signed change.

- [Judges and human
  review](https://elkronos.github.io/harnessr/articles/judges.md):

  Let a model grade answers, and check its grades against people before
  you rely on them.

### Core

Look up the parts each harness uses: a call and what it returns, models
and prices, spending limits, the cache and replay, reasoning effort,
room in the context window, reading back what a run did, and saving and
sharing runs.

- [The core: calls, clients and
  results](https://elkronos.github.io/harnessr/articles/core.md):

  Make calls through any kind of client, and read the result, the trace,
  structured replies and tool calls.

- [Models, prices and
  tokens](https://elkronos.github.io/harnessr/articles/models.md):

  See what harnessr knows about a model, set the prices you pay,
  estimate a cost and count tokens.

- [Limits, caching and
  replay](https://elkronos.github.io/harnessr/articles/runs.md):

  Hold a run to spending limits, pay once with a cache, follow or stop a
  run, and replay it offline.

- [Effort: how hard the model
  reasons](https://elkronos.github.io/harnessr/articles/effort.md):

  Set how much a model reasons before it replies, see what that costs,
  and test whether it pays.

- [Context: budgets, fitting and
  cutting](https://elkronos.github.io/harnessr/articles/context.md):

  Fit a long prompt or a long conversation into the model’s window, and
  see what was cut.

- [What a run
  did](https://elkronos.github.io/harnessr/articles/observe.md):

  Read back what a run did, what it cost, what each module changed and
  why it failed.

- [Saving and sharing
  runs](https://elkronos.github.io/harnessr/articles/sharing.md):

  Save a run or a benchmark as a file, show it as a web page, or keep
  many runs in a store.

### Documents

Ask questions of documents. Get text out of a file, cut it into chunks,
choose how the model reads them and compare the choices. Then review
many documents, from a search export to an audit report, and check the
review against people.

- [Getting text out of
  files](https://elkronos.github.io/harnessr/articles/ingest.md):

  Get text out of PDFs, Word files, web pages and scans, clean it, and
  check what was lost.

- [Cutting documents into
  chunks](https://elkronos.github.io/harnessr/articles/segment.md):

  Cut a document into chunks, choose their size, and compare ways of
  cutting before you pay.

- [Choosing how the model
  reads](https://elkronos.github.io/harnessr/articles/readers.md):

  Choose how the model works through a long document, and check what its
  answer rests on.

- [Comparing document methods and
  settings](https://elkronos.github.io/harnessr/articles/compare.md):

  Compare readers, chunk sizes, screening settings and a judge on
  labelled questions.

- [Many documents and literature
  reviews](https://elkronos.github.io/harnessr/articles/review.md):

  Search, screen, extract from and write up a folder of documents, and
  report how it was done.

- [Checking a review against
  people](https://elkronos.github.io/harnessr/articles/review-check.md):

  Check a review’s decisions against people, and see when screening may
  stop early.

### Coding agent

Give a model a coding task in a sandbox and get a tested patch back. See
how each stage works, set the caps and the rules a run must keep, and
run several agents at once.

- [Coding agent: runs from task to
  patch](https://elkronos.github.io/harnessr/articles/agent.md):

  Run a coding agent on a task from start to patch, with tests, limits,
  resuming and replay.

- [How the coding agent
  works](https://elkronos.github.io/harnessr/articles/agent-internals.md):

  Follow one coding run stage by stage, with a diagram of each and the
  settings that change it.

- [Run configuration: profiles, caps and who sets
  what](https://elkronos.github.io/harnessr/articles/configuration.md):

  Choose a profile for a coding run, change its settings and caps, and
  see who may change what.

- [Coding agent safety: policy, sandboxes and
  caps](https://elkronos.github.io/harnessr/articles/agent-safety.md):

  See what the policy refuses, what each sandbox isolates, and how to
  audit runs for leaks.

- [Swarms and teams of
  agents](https://elkronos.github.io/harnessr/articles/swarms.md):

  Have several agents work on one task: when to, how to divide it, what
  it costs and what goes wrong.

### Appendices

Look things up: each setting with its default, common classes of errors
and warnings, and the old names with their replacements for code written
for readgpt or an older harnessr.

- [Settings
  reference](https://elkronos.github.io/harnessr/articles/settings.md):

  Look up every setting with its default and, where declared, where that
  default came from.

- [Errors and warnings by
  class](https://elkronos.github.io/harnessr/articles/conditions.md):

  Look up common error and warning classes, and catch the one you
  expect.

- [Upgrading from older
  versions](https://elkronos.github.io/harnessr/articles/migrate.md):

  See which names and behaviour changed since your version, and what to
  change in your code.
