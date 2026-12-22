# The module contract

A module is a function or object the package runs through a registry: an
extractor, cleaner, segmenter, reader, embedder, protocol, step,
verifier, context strategy, tool, sandbox or loop, or a module of your
own. The module contract is what the core requires of a module and what
a conformance check reports about it. Its version is what
`hr_contract_version()` returns (internal, in
`R/core-registry-contract.R`):

**Current version: 0.4**

## What the version covers

1.  **Kinds of module.** A layer tells the core about a kind with
    `hr_register_kind(name, ...)`. The core keeps `name` and whatever
    else is given (the document layer gives `registry`, the name of the
    registry its modules are kept in). The document layer registers six
    kinds at load: `extractor`, `cleaner`, `segmenter`, `reader`,
    `embedder` and `protocol`. The core then registers its own kinds,
    `step`, `verifier` and `context_strategy`, whose registries it keeps
    itself. Last, the coding-agent layer registers `tool`, `sandbox` and
    `loop`, whose registries it keeps in its own state. Any layer or
    package may register a tool into that registry through
    `hr_register("tool", ...)`. Models are not a kind: the model
    registry stays outside the module registry.

2.  **The entry fields.** An entry registered with
    [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
    has `version` and `contract`: the version you give (for a step, the
    step’s own version when you give none) and the contract version the
    package implements. An entry registered through a kind’s own
    function, such as
    [`gr_register_reader()`](https://elkronos.github.io/harnessr/reference/gr_register_reader.md),
    has neither, and every listing shows `NA` for it; its conformance
    check stays advisory. Each listing
    ([`gr_readers()`](https://elkronos.github.io/harnessr/reference/gr_readers.md),
    [`gr_segmenters()`](https://elkronos.github.io/harnessr/reference/gr_segmenters.md),
    [`gr_cleaners()`](https://elkronos.github.io/harnessr/reference/gr_cleaners.md),
    [`gr_extractors()`](https://elkronos.github.io/harnessr/reference/gr_extractors.md),
    [`gr_embedders()`](https://elkronos.github.io/harnessr/reference/gr_embedders.md),
    [`gr_protocols()`](https://elkronos.github.io/harnessr/reference/gr_protocols.md)
    and
    [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md))
    shows them as its last two columns, `version` then `contract`, and
    keeps its other columns, their types, their order and its row names.

3.  **The conformance report.**
    `hr_check_module(fn, run, rules, kind, name)` returns an
    `hr_conformance` data frame with the columns `rule`, `ok` (`TRUE`,
    `FALSE`, or `NA` for a rule not checked) and `detail` (one string,
    `""` when there is nothing to say), and the attributes `kind`,
    `name`, `contract` (this version) and `warnings`. The first two rows
    are always `is_function` and `runs`. A rule returns `TRUE`, `FALSE`
    or `NA`, or a list with `ok` and `detail`. A module with a card
    ([`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md))
    gets three more rows, which read the card: `card_events_known`,
    `card_default_quiet` and `card_hidden_quiet`.

4.  **The reader rules**
    ([`gr_check_reader()`](https://elkronos.github.io/harnessr/reference/gr_check_reader.md)):
    `answer_class`, `answer_fields` (the answer has `answer`, `reader`,
    `question`, `chunks_used`, `partial`, `notes`, `trace`, `warnings`
    and `signature`, and `partial` is one `TRUE` or `FALSE`),
    `answer_text`, `evidence`, `chunks_used`, `calls_declared` and
    `calls_within_cost`.

5.  **The segmenter rules**
    ([`gr_check_segmenter()`](https://elkronos.github.io/harnessr/reference/gr_check_segmenter.md)):
    `chunks_class`, `chunk_columns` (`chunk_id`, `text`, `tokens`,
    `chars`, `page`, `section` and `block_id`), `chunk_text`,
    `chunk_ids`, `within_cap` and `calls_declared`.

6.  **The rules for the other kinds** (internal; the conformance tests
    run them on every registered module): extractor `blocks_shape`,
    `block_text`, `block_columns`, `unread_pages`; cleaner `text_class`,
    `keeps_text`, `logged`, `deterministic`; embedder `matrix_shape`,
    `finite`, `unit_rows`, `source`, `deterministic`; protocol
    `protocol_class`, `name_matches`, `question`, `criteria`, `fields`,
    `outline`, `round_trip`; step `returns_value`, `declared_output`,
    `held_attached`; verifier `returns_verdict`, `passes_control`,
    `fails_control` (the verifier is run on a candidate it must pass and
    one it must fail); context strategy `returns_messages`,
    `events_shape`, `results_have_calls`, `keeps_system`,
    `restates_constraints` (the strategy is run on a coding history well
    over its trigger); tool `returns_observation`, `text_is_one_string`,
    `ok_is_logical`, `example_succeeds` (the tool is run on its example
    arguments in a sandbox made for the check); sandbox `is_sandbox`,
    `fresh_from_base`, `refuses_escape`, `write_shows_in_diff`,
    `exec_runs`; loop `returns_result`, `stops_at_cap`, `records_events`
    (the loop is run on a toy task with a scripted client); and, for a
    reader under a call cap, `within_max_calls`, `stops_cleanly`,
    `partial_when_capped`.

7.  **Module cards.** A module may carry a card, given to
    [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
    as `card` and read back with
    [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md);
    [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
    lists it in a `card` column just before `version`. A card has
    `purpose`, `out_of_scope`, `trigger` (`"always"`, `"condition"`,
    `"model"` or `"person"`), `trigger_detail`, `effect` (`"read_only"`
    or `"changes_state"`), `changes_requests`, `extra_calls`, `events`
    (the typed event types it records), `indicators`, `switch` (a
    setting, or `NA`), `requires` (other settings that must be set too),
    `switch_values` (the switch’s values at which it is on, when they do
    not simply name it), `default` (`"on"` or `"off"`), `egress`,
    `untrusted_input`, `uses_hidden_tests`, `optimizer_scope` (`"none"`,
    `"parameters"`, `"text"` or `"selection"`),
    `revalidate_on_model_change` and `evidence`. A carded module is held
    to three rules: `card_events_known` (its events are types
    [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
    takes), `card_default_quiet` (a module on by default neither changes
    requests nor makes extra calls) and `card_hidden_quiet` (a module
    that reads hidden tests does not change requests). A module without
    a card still conforms. The built-in context strategies carry cards.

The version is recorded where a result depends on it: in the `contract`
attribute of every conformance report, and in the `contract` field of
each module registered with
[`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md).

Signal calibrations keep a contract of their own. The `contract_version`
field of a calibration key
([`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md))
is filled with the signal contract version when the key leaves it out,
and that version stays at **0.1** (internal, `.hr_signal_contract` in
`R/core-signal-calibrate.R`). A record you saved under 0.1 stays valid,
and its key stays byte-identical, when the module contract moves.

## Rules for changing it

- Any change to the fields above (a kind added or removed, a column or
  attribute of the report, a rule added, removed, renamed or made
  stricter) bumps the minor version: 0.1 to 0.2. A change that touches
  none of them, such as a clearer `detail` message, does not.
- Each bump gets an entry below that lists every field that changed.
- The version is pinned in `tests/testthat/test-core-kinds.R`, and
  `tests/testthat/test-contract-files.R` checks that the current version
  at the top of this file is the one `hr_contract_version()` returns.
  Change all three together.
- Once the conformance checks have passed for two releases in a row, the
  fields are frozen, and 1.0 follows.

## Changelog

### 0.4 (2026-12-15)

- Module cards:
  [`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md),
  the `card` argument of
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
  [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md),
  and
  [`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md),
  which checks that a module records the events its card declares, on
  with the module on and off with it off.
- Rules: `card_events_known`, `card_default_quiet` and
  `card_hidden_quiet`, checked by
  [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
  for a module with a card. A module without one gets no new rows.
- Listings:
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  gains a `card` list column just before `version`. The six `gr_*()`
  listings are unchanged.
- The kinds, the entry fields and the other rules are unchanged; a
  report’s `contract` attribute and a module registered with
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  now say 0.4.

### 0.3 (2026-12-07)

- Kinds: `verifier` (registry `verifiers`) and `context_strategy`
  (registry `context_strategies`), both kept by the core, join the seven
  kinds of 0.2. A verifier is a function of `(candidate, ctx)` that
  returns an
  [`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md):
  `status` `"passed"`, `"failed"` or `"error"`, `detail` and `evidence`.
  Three are built in: `tests`, `quote` and `entailment`, whose verdict
  is advisory. A context strategy is a function of `(messages, ctx)`
  that returns a list with `messages` and `events`; three are built in,
  `none`, `clear_tool_outputs` and `clear_then_summary`, and a fourth,
  `summary`, serves conversations only. (A later release added
  `state_snapshot`, under the same rules;
  `hr_modules("context_strategy")` lists what is registered.) A strategy
  may carry a `conversation` packer, which
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  runs for its condense modes.
- Kinds: `tool` (registry `tools`), `sandbox` (registry `sandboxes`) and
  `loop` (registry `loops`), kept by the coding-agent layer, which
  registers them with
  [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md),
  now exported. A tool is a function of `(args, ctx)` that returns an
  observation (`text`, `ok`, `kind`, `data`) and carries its
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md)
  definition and whether it `mutates` the workspace. A tool from outside
  the agent layer may return its text as a character vector, or a list
  with `text` and `ok = FALSE` when it failed; its `ctx` has only `root`
  (the workspace), `path()` (a path relative to it, refusing one
  outside) and `timeout`. Such a tool is offered only when read-only and
  named in `tools.extra`. A sandbox is a function of `(repo, ...)` that
  returns an `ag_sandbox` and says whether it `isolates`. A loop is a
  function of `(state, ctx)` that runs a prepared task to a result.
- Entry fields: a verifier entry adds `has_controls`; a context strategy
  entry adds `messages` and `conversations`, whether it works on message
  lists and on conversations. Each is shown by `hr_modules(kind)`.
  Controls and packers are kept but not listed.
- Rules: the verifier, context strategy, tool, sandbox and loop rules
  listed above.
- Listings: the six `gr_*()` listings are unchanged.
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  gains the verifier, context strategy, tool, sandbox and loop rows.
- The conformance report, the entry fields of other kinds and the other
  rules are unchanged; a report’s `contract` attribute now says 0.3.

### 0.2 (2026-11-24)

- Kinds: `protocol` (registry `protocols`) and `step` (registry `steps`,
  kept by the core) join the five kinds of 0.1.
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  and
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  cover both, and each kind has a conformance check.
- Entry fields: `version` and `contract`, `NA` for an entry registered
  through a kind’s own function.
- Listings: the six `gr_*()` listings and
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  end with `version` and `contract`. No other column changed.
- Signal calibrations: their `contract_version` default is the signal
  contract, frozen at 0.1, instead of this version.
- Rules: the extractor, cleaner, embedder, protocol, step and call cap
  rules listed above, added on 2026-11-24 without a bump, now belong to
  the contract.
- The conformance report, the reader rules and the segmenter rules are
  unchanged; a report’s `contract` attribute now says 0.2.

### Earlier changes under 0.1

No field changes; the version stays 0.1. Checked on 2026-11-22 against
the commit that added the conformance checks (b40139e):
[`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md),
the report,
[`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md)
and the reader and segmenter rules are unchanged since. The calibration
key started recording `contract_version` in this period; that records
the version and does not change the contract.

### 0.1 (2026-11-05)

The first version, with the core’s own state and registry of kinds
(2184208). The conformance report and the reader and segmenter rules
followed on 2026-11-06 (b40139e), under the same version. All fields
above as listed.
