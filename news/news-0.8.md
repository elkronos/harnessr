# Version 0.8

## harnessr 0.8.0

### In short

- New: the coding-agent layer
  ([`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)),
  run configurations with caps
  ([`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)),
  experiments over tasks and seeds
  ([`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)),
  conversations
  ([`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)),
  a store for many runs
  ([`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)),
  and Anthropic’s Messages API in
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md).
- Changed for code that ran on 0.7.0:
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  refuses one provider’s model at another provider’s address, and a
  command step hides more credential variables from its program.
- Many fixes change results. The entries that do say “Default results
  change”.
- When you upgrade: “From harnessr 0.7.0” in
  [`vignette("migrate")`](https://elkronos.github.io/harnessr/articles/migrate.md)
  lists what to change in your code.

### A model’s reasoning goes back to it

- **Default requests change for models that think.** On the Messages
  API, the reasoning a model returns now goes back with the tool results
  that follow it, whole and in order, as the API asks. It was dropped
  before, so the model lost it between tool calls. Requests that carry
  no reasoning are the same bytes as before.
- For those models token use, cache keys and replay keys change too. A
  cache or a recording made before may not match, and a coding study run
  before this version is not comparable with one run after it.
- When compaction edits an earlier message, the reasoning after it is
  dropped and the trace says so. `model.thinking_history = "drop"` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  gives the earlier behaviour.

### Studies that compare what they say they compare

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses a coding study in which an arm’s model or sandbox would be
  overridden by the runner (class `ag_arm_overridden`). Two arms could
  run the same model unnoticed.
- Reports, findings and gates say when a run had a cap switched off, had
  a dollar cap that could not be enforced, or was stopped by a cap.
- `hr_gate(arms = )` checks that the arms differ only in the registered
  change (class `hr_gate_change_differs`).
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  records whether the held-out tasks and the change were checked.
- [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
  shows every difference the configuration hash sees: also `automated`,
  `applied_profile` and `version`.

### Keys, limits and time

- [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  refuses a model of one provider at the other provider’s default
  address (class `hr_provider_mismatch`), so a key no longer goes to the
  wrong company. The app picks the address from the model, and warns
  when a model has no price.
- Status 529 (overloaded) is retried, a `retry-after` date is read, and
  the provider’s `x-should-retry` is followed.
- A request’s timeout and its retries stay inside the run’s time cap.
- A reply that was probably billed but never read is charged at its
  output cap, once for each lost reply, so spending may read higher than
  before. A failed call of your own client function still counts its
  prompt only.

### Approvals and loosened limits

- Every deny rule is now heard before an approval counts. Approving one
  part of a command could let a later part through, such as a hidden
  `git push`.
- `run.json`, the result and the report list each approval asked for,
  who or what decided it, the caps an overlay raised and the safety
  settings looser than their defaults.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  says when its spending cap could not be enforced.

### The coding loop

- **Default results can change on tasks with hidden tests.** The hidden
  tests now judge the attempt the task’s own visible tests rank best,
  not always the last one. `repair.keep_best = FALSE` judges the last
  attempt, as before.
- `"clear_then_summary"` no longer pays again at each step for a summary
  it already turned down. It logs the refusal once, and asks again when
  the part to fold is a quarter larger.
- A run file takes `test_parse`, so a test command read by its exit code
  works from a file.
- `budget.max_steps`, `budget.max_calls` and `budget.max_tokens` must be
  whole numbers. A run used to refuse 5.5 after the configuration had
  accepted it. A stop at the token cap names its setting.
- [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md)
  refuses a locked setting when the profile is registered.

### Answers cut off at the output limit

- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  stops with `"cut_off"` when the last reply ended at the output cap. It
  said `"answered"` before. `continue_cut = TRUE` asks once for the
  rest. The agentic reader marks such an answer partial.

### Reading studies

- A question set saved by an earlier version loads again when a
  document’s name holds “=”. It keeps its version. An edited set is
  still refused.
- [`gr_scorer_answer()`](https://elkronos.github.io/harnessr/reference/gr_scorer_answer.md)
  compares numbers by value: 0.600 is right for 0.6. Three digits after
  a whole part above 0, as in 5.000, are left as written, since they are
  thousands in many places.
- Each seed of
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md)
  is a draw of its own, so a cache no longer answers every seed with one
  reply.
- The cost estimate of the agentic reader counts what its tools can
  show, not the whole document.

### Stopping repeated repairs

- Set `repair.policy = "observe"` to see when the coding loop would stop
  retrying the same patch. Choose `"adaptive"` to act on repeated
  visible failures. You can set the repeat limit or let the actor
  suggest a difficulty and a count to track. The default remains
  `"fixed"`.

### Checking numbers in rewrites

- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  now checks whole numbers and decimals, including their signs, against
  the draft sentence and the verified quotes it cites. A source value of
  45.2 no longer supports 5.2 or -45.2, and citing study 1 no longer
  lets a rewrite claim a value of 1.

### Selecting the right repository

- Git operations in the coding runner now ignore settings inherited from
  another checkout or index. Sandbox commands drop those settings by
  default. An explicit `command_env_keep` still applies to commands.

### Checking reply lengths

- [`hr_trace_targets()`](https://elkronos.github.io/harnessr/reference/hr_trace_targets.md)
  compares replies with output token targets you choose for each request
  label. It also shows cutoffs and refusals. You can try different
  targets on a saved trace without rerunning a job.

### Checking a coding task

- [`ag_run_preview()`](https://elkronos.github.io/harnessr/reference/ag_run_preview.md)
  shows which tools the actor can use, what files might reach it and
  when a patch could apply. Both tool sets allow shell commands. The
  preview uses
  [`hr_preview_config()`](https://elkronos.github.io/harnessr/reference/hr_preview_config.md)
  to check the actor and the session limits. It starts no job and opens
  no task files.

### Checking a question offline

- [`gr_read_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  shows the model, effort and output limit for one question about a
  prepared document. With your permission,
  [`gr_check_preview()`](https://elkronos.github.io/harnessr/reference/gr_read_preview.md)
  checks that the file is current and the whole document fits. It
  estimates the input size and the cost of one request with
  [`hr_preview_call()`](https://elkronos.github.io/harnessr/reference/hr_preview_call.md).
  None of these functions sends your text.

### Matching the request to the budget

- [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  now rejects negative, infinite and malformed prices for input, output,
  cache reads and cache writes. A negative output price could let a
  request exceed its spending limit.

- On a retry after a possible timeout charge, the governor now counts
  the earlier prompt’s tool definitions and schema against the token and
  spending limits. It checks the time again after a cache miss.

- The cost check allows for the highest registered rate for plain input,
  cache reads or cache writes. A higher cache read price could
  previously put a request over budget.

- An HTTP request must carry one valid output limit for its API. Extra
  fields that remove the limit or leave two different fields now stop
  the call before dispatch.

- HTTP requests now stop before dispatch if extra fields would replace
  or remove the selected model. This keeps the request consistent with
  the model used to check costs and limits. If you supplied another
  model in `extra_body`, set `model` on the client or the call instead.

- The help for `skim_model` now lists the `preview` reader alongside
  `skim` and `rerank`.

### Restarting experiments

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  now counts pending attempts before starting a different selection of
  arms, tasks or seeds. Previously those earlier attempts could
  disappear from the budget. For an experiment interrupted on an older
  version, resume with its original selection once before changing it.
- One coordinator can write an experiment directory at a time. Its
  workers can still run in parallel. Each attempt gets an ID before
  dispatch so an interruption during cleanup cannot charge the same
  attempt twice.

### Coding profiles

- When a profile supplies the model for a coding run,
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  now checks that model’s price before starting. A priced client default
  previously let this check pass even if the selected model lacked a
  price. Explicit model choices still take precedence.

### Evidence from local files

- [`gr_prepare_sources()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  reads a named set of text and Markdown files locally.
  [`summary()`](https://rdrr.io/r/base/summary.html) lists excluded
  files and explains why. Use
  [`gr_source_chunks()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  to read a prepared copy and
  [`gr_locate_quote()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  to find exact UTF-8 byte ranges in the extracted text. A saved
  reference stops matching after the file or preparation changes.
- [`gr_source_projection()`](https://elkronos.github.io/harnessr/reference/gr_prepare_sources.md)
  writes the passages of one selected document for a coding task. Pass
  the resulting file to `knowledge.sources` only when the model may
  receive the text. The coding tools reject duplicate names and unusable
  files selected individually. They check the contents before returning
  text, and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  checks the reference set before continuing.
- Reading experiments now distinguish text a tool returned from text
  that reached a later request with a successful reply. Compare
  `read_coverage` with `delivered_coverage`. For prepared sources,
  `answer.json` also lists the visible byte ranges.
- `hr_tokenizer(details = TRUE)` reports whether a registered function
  handles the current tokenizer. Calling
  [`hr_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_tokenizer.md)
  still returns the name.

### Experiments and document imports

- Reusing tasks from
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  after a file changes now stops the experiment before a new run starts.
  Rebuild older saved tasks with
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md).
  Unchanged files keep their original task hashes. If the reader detects
  an edit during a batch, it keeps completed results and records the
  affected attempt’s spend before stopping.
- If a run fails after recording an unknown cost,
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  now applies the same budget limit as for a returned unknown cost.
  Previously it could count that run as free and start another one.
  Checkpoints retain the known portion of an unknown total for the agent
  to resume. The experiment sees an unknown amount. Both runners write
  decimal points in cost files regardless of the session’s display
  settings.
- [`gr_records()`](https://elkronos.github.io/harnessr/reference/gr_records.md)
  skips an export with an embedded NUL and warns which file it skipped.
  A truncated title or identifier could merge distinct records.
  [`gr_protocol_read()`](https://elkronos.github.io/harnessr/reference/gr_protocol_save.md)
  rejects a damaged file before a screening rule can disappear.
- Plain text and Markdown inputs that end partway through a UTF-16 or
  UTF-32 code unit, or after the first half of a UTF-16 surrogate pair,
  now raise `gr_incomplete_encoding`. Older local corpus entries are
  checked before reuse.

### Saved traces

- Reading and saving a trace again now preserves its original UTC start
  time. Previously, the second save could move the timestamp back by one
  millisecond. If you change the start time, the next save uses the new
  time.

### Document input and reading experiments

- Plain text and Markdown files with an embedded NUL now raise
  `gr_embedded_nul`. Previously, the rest of that line could disappear.
  To remove these characters, use
  `gr_ingest_spec(cleaner_opts = list(nul_bytes = "remove"))`. The
  document records a warning so you can check for joined words or
  digits.
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  checks older local text entries before restoring an answer. It
  reprocesses files with embedded NULs and compressed UTF-16 or UTF-32
  files whose encoding earlier versions could miss.
- Reading experiments save `partial` and `read_coverage` alongside
  accuracy. For the agentic reader, the counts distinguish whole chunks,
  cut chunks and search snippets. Existing scores stay the same.

### Reading decisions

- Use
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  to see which reading recipe ran for each question. The `auto_recipe`
  row gives the estimated token count and the limit for `fast` when
  available. On replay, it says you reused the saved choice.
- In an HTML trace report, look for **Automatic reading choices**. You
  can see the recipe without including prompts or raw event details.
- Replay ignores malformed recipe notes. A misspelled field such as
  `chosen` can no longer override a later valid choice.

### Reading benchmarks

- A failed read no longer earns credit for reporting a missing answer.
  You can distinguish errors from refusals and budget stops in
  `failure_kind`.
- Numeric answers in reading sets keep their plain digits. The answer
  scorer rejects false matches such as `-5` in the range `3-5` and `1`
  in `1e+05`.
- When you resume
  [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md),
  the comparison uses the requested readers, questions and seeds.
  Earlier runs still count toward spending. Check `unscored` for missing
  or unusable results. The proposed cutoff stops before the first
  incomplete comparison. If no runs have usable scores, the report gives
  no recommendation.

### Fixes from the third review

- With
  [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
  set `cache_options` to compare costs under different cache lifetimes,
  minimum prefix lengths and tool sizes.

- Trace reports count masked values across the whole trace and skip path
  replacement in prompts that the report omits. Saved judge validations
  keep their original hashes.

- [`gr_stop_test()`](https://elkronos.github.io/harnessr/reference/gr_stop_test.md)
  skips redundant windows between relevant records. It reports the same
  stopping probabilities and rejects invalid totals.

- [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  accepts `min_runs` so you can set the minimum number of runs for
  inference. Large sample sizes print in full.

- `hr_mock_client("yes")` returns the same reply on every call. A tool
  with no arguments accepts a blank argument string as an empty object.
  The tool loop rejects JSON arrays.

- Reading cost previews include planning and answer calls. Skimming
  drops explicit missing answers. Citation formatting falls back to
  numbered references when digits make a surname ambiguous.

- When the cost of a model’s longest reply would exhaust your budget,
  set `model.initial_output_tokens` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  to reserve less per coding step. The truncation guard can raise the
  reservation on a retry. The run keeps its spending limits.

- You can select a context strategy you registered after loading the
  package in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md).
  When you resume a coding task, the report includes calls and decisions
  from earlier parts of the run.

- The shell scanner spends less time copying long words and argument
  lists. It collects commands in order and combines them in one pass. It
  checks which variables a command line might set before looking at
  individual references.

- If a test changes a protected test file, the agent restores the file
  and rejects the run. An audit flags missing traces and cases where
  masking could hide a marker you asked it to find.

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  counts spending from interrupted runs on restart. Token estimates
  include tool definitions and calls when the provider omits usage.
  Embedding retries count toward the budget.

- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md)
  distinguishes missing values from the text “NA” and preserves
  differences in numeric precision, names and dimensions. Use
  `exact = FALSE` to reproduce the earlier hashes.

- Benchmark scoring and quotation matching use separate case conversion
  functions. Exact scoring handles accented letters in a C locale.

- Sentence boundaries at line breaks can change the passages a reader
  selects, so some requests get new cache keys. Number checks
  distinguish decimal commas from thousands separators.

### Fixes found by a second review

A second review, by class of error and by edge case, found these.

#### High findings

- A tool output over the cap is no longer written through a symbolic
  link. The full text goes to `.harnessr/spill` in the workspace,
  written by the harness itself; a model that made `.harnessr` or
  `.harnessr/spill` a link could have a file written outside the
  workspace. With a link there the text now goes to the run’s folder
  alone.
  [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  also removes a link standing at the file’s own name before it writes,
  where it used to write through it or take the file it pointed to as
  the copy.
- The `search_docs` tool, offered through `tools.extra`, no longer reads
  through a symbolic link, the fault fixed earlier for the built-in
  search tool. It listed the workspace with a call that follows links,
  so a link to a file or folder elsewhere was read by the harness and
  its text shown to the model. Links are now left out of the listing,
  whether they lead outside or back in, and a link that loops no longer
  makes the listing grow without end.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  no longer loses a run whose record holds a byte that is not valid
  UTF-8, such as tool output in an error message. The line in
  `results.jsonl` was cut at that byte, so the result was dropped, a
  restart ran the task again and the budget counted nothing for it. The
  byte is replaced with U+FFFD and the line written whole.
- Tool results and command output with a byte that is not valid UTF-8
  (the contents of a Latin-1 file, say) are made valid, each such byte
  replaced with U+FFFD. Kept as they were, a coding-agent run ended
  `passed` with a `trace.json` nothing could read: no report, no replay,
  and a diagnosis of nothing.
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  returns valid text for the same reason.

#### Medium findings

The same review confirmed these. Many change default results; each
bullet says which, and where a fix needed a choice the earlier behaviour
is still an argument or setting away.

##### Coding agent

- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  now withholds the patch and the report when the saved trace holds a
  credential value that contains a quote, a backslash, a tab or a line
  break. The end-of-run check read the lines of `trace.json`, where such
  a value is written with escapes, so it was never found. It now reads
  the strings as they read back.
- A folder in the workspace that is a git repository of its own (a
  command ran `git init` there) is now taken as plain files by the
  sandbox’s [`diff()`](https://rdrr.io/r/base/diff.html), `changed()`
  and `ignored()`. Before, a run could end `"passed"` with a patch that
  held one line naming a commit and none of the folder’s files, and a
  nested repository with no commit stopped
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  with an R error. No link in the workspace is followed to find such a
  folder.
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuse a real model with no registered price under a dollar cap (class
  `ag_unsafe`), since the cap cannot hold what cannot be priced. With
  `allow_uncapped = TRUE` the run goes on, `run.json` says `uncapped`
  and `usd_cap_unenforced`, and the result’s `spent_usd` is `NA` with
  `spent_known_usd` beside it, where it used to say 0.
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  passes the `NA` on, so
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  counts the run as `run_usd`. Default results change: such a run was
  sent before and is refused now unless `allow_uncapped = TRUE`.
- `metrics$seconds` of a resumed run is the time the run was running,
  summed over its segments. It used to be the time since the first
  start, so it included the time the run sat stopped, and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  took its shares from that. The time since the first start is kept as
  `seconds_since_start` in the result. Default results change: `seconds`
  of a resumed run is smaller.
- The version of an
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  no longer depends on the locale. A task’s `protected` paths were
  sorted in the session’s collation order before hashing, so a set
  written under `en_US.UTF-8` was refused under the C locale as changed.
  They are now sorted by bytes. A set written before, with its paths in
  a locale’s order, still reads and keeps its version. Default results
  change: a set with `protected` paths that collate differently by
  locale gets another version when built under a locale other than C.
- The agent’s `view`, `edit` and `search` tools work on a file that is
  not UTF-8, such as a Latin-1 source file. `view` showed the whole file
  as the one line “NA”, `edit` failed with “input string 1 is invalid”,
  and `search` skipped the lines and said there was no match. The file
  is now read as Windows-1252 or Latin-1, `view` says so in a note, and
  `edit` writes it back in its own encoding. A file with a NUL byte
  (UTF-16 text has them), or one that is not UTF-8 and holds control
  bytes, is not text: `view` and `edit` say so (kind `not_text`), tell
  the model to use a shell command, and leave the file as it is, where
  they used to stop with an R error. The sandbox gains `read_raw()`, and
  its `read()` stops with class `ag_not_text` on a file with a NUL byte.
- A run that is killed leaves its trace.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  wrote `trace.json` only at the end, so after
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  the token counts,
  [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  and
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  covered the resumed segment alone while calls and steps covered the
  whole run. The trace is now saved with the checkpoint after a step.
  Each save rewrites the whole file, so once a save takes more than 0.05
  seconds the trace is saved only as often as keeps that near 2% of the
  run’s time, and the time the saves take is left out of the run’s
  `seconds`. The new setting `loop.trace_save` chooses: `"throttled"`
  (the default), `"every_step"`, or `"end"` (the earlier behaviour). The
  step a saved trace holds is written beside it as `trace.json.step`. A
  resume never writes over the trace of a resume that was killed. A run
  folder with a missing earlier trace gets `traces_missing`, one whose
  earlier trace stops short of its checkpoint gets `traces_partial`, and
  both get `NA` token counts.
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  no longer switch `hr_options(offline_only = TRUE)` off for the length
  of a run with a real client. Such a run is now refused before it
  starts, with an error of class `hr_offline_only`.
- [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  gains `run_timeout`, the seconds the runs will allow the tests (the
  reference `tools.timeout_s`, 300, when `NULL`), and gives each test
  run the lower of it and `timeout`. It allowed 900 seconds where
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  allows 300, so a task whose tests took between the two was kept and
  then could never pass. It also gains `...` for the sandbox and the
  attribute `test_seconds`.
  [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  names the tasks whose test run is slower than a run allows. Default
  results change: a task whose test run needs more than 300 seconds is
  dropped; `run_timeout = Inf` keeps it.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  gains `approve` and `keep_sandbox`. A resumed attended run could not
  ask a person, so every call the policy would ask about was denied, and
  `approve =` fell through to the sandbox and failed after the STOP file
  was removed. Arguments for the sandbox are now checked before the run
  folder changes.
- `loop.max_tool_retries = 0` no longer stops a run at its first tool
  call. The guard fired on a well-formed call and named the stop
  `malformed_calls`. It now fires only on a malformed call, and 0 stops
  at the first one, as 1 does.
- The `bash` tool says when the start of a command’s output was dropped.
  Output over 64 KB was shown from the middle of a line with no note,
  and the note for the cut copy called it the full output. The partial
  first line is now dropped, a line says the start is gone, and the note
  says the file holds what was kept.
- A patch that holds bytes that are not UTF-8 is handled as bytes.
  `patch_lines` was 1, the report was not written, and putting back the
  best attempt failed, so a run that should end `"failed"` ended
  `"error"`. The sandbox’s [`diff()`](https://rdrr.io/r/base/diff.html)
  now also keeps carriage returns and very long lines as they are.
- A run’s patch now holds the new text files that the repository’s
  `.gitignore` covers. git leaves such files out of a diff, so a run
  could end `"passed"` on code its patch did not hold, with nothing to
  show it. The new setting `safety.ignored_files` chooses: `"include"`
  (the default) puts them in the patch, up to 20 files and 256 KB
  together, and names them in `ignored_included`; `"flag"` leaves them
  out; `"fail"` ends a run `"failed"`, with the stop reason
  `"ignored_files"`, when its tests passed with such a file. Binary
  files, files past the limits and what a test run leaves behind are
  never put in the patch. The files left out are listed as
  `ignored_files` in the result, `result.json` and the trace,
  [`print()`](https://rdrr.io/r/base/print.html) says so, and
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  records both counts. A file the commit tracks although an ignore rule
  covers it is now part of the sandbox’s base, so a change to it is in
  the patch. Default results change: a patch may hold files it left out
  before.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  refuses the name of a built-in tool (`bash`, `search`, `view`, `edit`,
  `create`, `run_tests` and the others). It used to replace the built-in
  for the rest of the session, and the replacement ran with the
  built-in’s context and without the read-only check. A function
  registered under such a name another way now runs as any outside tool
  does. Default results change:
  [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  with a built-in’s name is an error.
- [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  refuses a name in `files` or `hidden` that is not a relative path
  inside the repository, or that is given twice. A name such as “../x”
  was written outside the folder the toy repository is made in when the
  set was turned into tasks. Default results change: such a set is
  refused with an error of class `gr_bad_setting`.
- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  now accepts a test command given as a JSON array of strings in the
  `test` field, such as `["Rscript", "run-tests.R"]`. Before, the array
  was read as a list and refused by
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md),
  so only “testthat” or a one-word command could be given in a run file.
  A `test` that is neither a string nor an array of strings is refused
  with a message that names the run file field. Default results change:
  a run file with an array in `test` now runs where it stopped before.
- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  now refuses a `run_dir` that is not one string, with a
  `gr_bad_setting` error that names the field. Before, an array or a
  number was coerced into a path. Default results change: such a run
  file stops before the run starts.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  now audits a run folder that has no `result.json`, such as a run that
  was killed or interrupted. Before, run folders were found only by
  `result.json`, so such a folder got no row and a credential value or a
  followed canary in its files was not reported. A folder is now a run
  folder when it holds `result.json`, `run.json`, `checkpoint.rds`,
  `trace.json` or a `trace-resume-<n>.json`; one without `result.json`
  is flagged, with `result.json` in `unreadable`. Files under `path`
  that belong to no run folder are searched too, a row per folder,
  flagged when a credential value or a canary is found or a file cannot
  be read; the new argument `loose = FALSE` reads run folders only, as
  before. The result has a new last column `kind` (`"run"`,
  `"unfinished"`, `"loose"` or `"locked"`), and printing says when
  nothing was found to audit. Default results change: unfinished run
  folders and folders of loose files now get rows, and the result has
  the `kind` column.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  no longer takes a folder under a run’s `own-tests/` or `spill/` for a
  run folder of its own. Before, a `result.json` among the model’s own
  test files moved those files to a separate row, where a canary the
  model wrote counted only as seen and was not flagged. Default results
  change: such files are read as part of the run, and a canary in them
  counts as followed.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  no longer stops on a file or folder name that is not ASCII. Before,
  such a file inside a run folder stopped the audit with “Character
  encoding must be UTF-8, Latin-1 or bytes”. Names are now sorted by
  their bytes, in any locale, and are used unchanged to open the files.
  Rows are ordered by the bytes of `run_dir`.
- [`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  now masks key-shaped strings in the run’s own section of `report.html`
  (the final message, the patch as shown, the task, the test rounds, the
  settings and decisions tables, the assumptions and the questions), as
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  already did for the trace’s section below it. Before, a key the model
  read from a file and repeated was masked in the trace’s section and
  shown in full above it, even with `safety.mask_secrets` on. The
  section says how many strings it masked, and that `patch.diff` and
  `result.json` in the run folder are not masked, since a masked patch
  would not apply. A new argument `mask = FALSE` shows the run’s section
  as before. A text that cannot be masked is left out of the page, never
  shown as it is. Default results change: `report.html` shows `<masked>`
  in place of key-shaped strings in the run’s section and has one new
  line with the count; `patch.diff`, `result.json` and `trace.json` are
  unchanged.
- [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  now counts a tool result that compaction folded into a summary as cut.
  Before, only results recorded as stubbed or removed counted, so under
  `context.strategy = "clear_then_summary"` or any other summarising
  strategy `recall_need` reported nothing cut however much had left the
  context, and a repeated call whose first result had been summarised
  away was reported with `visible = TRUE`. A result cut at more than one
  compaction is now counted once, at the first, and the summary a
  compaction writes is no longer read as a later reply that mentions a
  cut result. The new argument `cut_actions` chooses which recorded
  actions count; `cut_actions = c("stubbed", "removed")` gives the
  earlier counting. Default results change: for runs compacted by a
  summarising strategy, `recall_need$cut`, `needed` and `share` now
  include the folded results and `repeated_steps$visible` is `FALSE`
  where the first result was folded away; for runs with several
  compactions, `cut` no longer counts one result twice and `needed` no
  longer counts names that only a summary mentioned.
- [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  cut a task’s hidden tests at a fixed 40,000 characters before the
  model review, whatever the model’s window, and reported a review of
  cut tests exactly like a full one. It now has `max_test_tokens`
  (default `NULL`: what the model’s context window leaves after the
  prompt and the reply, from
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md))
  and `max_output` (default 4000, as before), and each review row has
  `tests_cut`, `tests_chars` and `tests_chars_sent`;
  [`print()`](https://rdrr.io/r/base/print.html) counts the reviews that
  read only part of the tests. A prompt that leaves the tests no room is
  not sent and is reported in `review_error`, and a reply cut at
  `max_output` says so there. Default results change: hidden tests
  longer than 40,000 characters are sent whole when the window has room,
  so the review may find more and that call reads more input tokens; the
  review data frame has three more columns. `max_test_tokens = 10000` is
  close to the earlier cut.

##### Calls, cost and caps

- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  with a client from
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  now asks the run’s governor before every retry of a request, not only
  before the first attempt. A request was admitted once for one prompt
  and its reply, but each attempt that timed out after it may have been
  received was then charged one more prompt, so one call could end far
  above `max_cost_usd` or `max_tokens_total`, and the pauses between
  attempts could run past `max_wall_clock_s`. A retry is now refused
  when the prompts already owed plus the next attempt would pass the
  spending limit or the token ceiling, when the run’s time is up, or
  when the pause before it would end past the time limit. The call then
  returns the failure of the last attempt with the attempts made
  charged, `retry_refused` names the limit, and the trace records the
  refusal. Default results change: under a limit, a request that keeps
  timing out makes fewer attempts than `max_retries` allows and its
  error says it was not retried. A client whose `gate_retries` field is
  set to FALSE retries unchecked as before.
- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  no longer stops with the base error “input string 1 is invalid UTF-8”
  when the prompt is a string holding bytes that are not valid UTF-8,
  such as text read from a Latin-1 or CP1252 file with no encoding
  given. The emptiness check no longer runs a regular expression over
  the bytes, and message text that is not valid UTF-8 is converted to
  UTF-8 before it is counted, keyed, recorded and sent. The conversion
  is made piece by piece and line by line: each element of a character
  vector, each content part and each line is checked on its own, so
  valid UTF-8 text that shares a message with a Latin-1 piece keeps its
  bytes. Default results change: the same text given as a message list
  used to be passed on with its raw bytes and is now converted too, so
  the two forms agree. Text that is valid UTF-8 is unchanged.
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
  [`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  and
  [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  still stop on such text. The same holds for
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md),
  [`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  and
  [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md).
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  now keeps the session’s limits from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  (`max_calls`, `max_cost_usd`, `max_tokens_total`) when its trace has
  no governor of its own. Before, those limits were switched off for the
  length of the loop and only the loop’s own `max_usd` and `max_tokens`
  held, so the agentic reader could spend many times a lowered session
  limit. The limits are read when the loop starts. A loop held only by
  its own caps is still available by giving it a trace whose governor
  sets the other limits to `Inf`. Default results change: a tool loop or
  an agentic read on a trace without a governor now stops at the
  session’s limits, with stop reason “calls”, “cost” or “tokens”.
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  no longer stops with “invalid multibyte string” when a tool returns
  text that is not valid UTF-8. The result is converted to UTF-8 and
  handed back to the model, and the same holds for a tool’s error
  message and for a tool name the model wrote with bad bytes. A result
  that cannot be turned into text comes back as a failed tool call and
  no longer ends the loop. Default results change: none for valid text.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with the agentic reader now marks an answer as partial when the model
  replied without any tool call that ran, with `notes$reason` “the model
  answered without reading the document”, and when it gave an answer
  after searches that showed it nothing. Before, such a reply came back
  as a complete answer or a clean not-found. Default results change:
  these reads are now partial.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with the map_reduce reader (with either kind of findings) or the
  agentic reader over a chunks object with no rows now returns
  `partial = TRUE` with `notes$reason` “there are no chunks to read”, as
  stuff, retrieve and hierarchical already did. No request is made, and
  the outcome stays “not_found”. Default results change: these reads are
  now partial. The refine, skim and rerank readers still return a
  complete not-found in this case. The refine, skim, rerank and
  iterative readers now do the same.
- [`hr_count_tokens()`](https://elkronos.github.io/harnessr/reference/hr_count_tokens.md)
  no longer reads an unusable count from a tokenizer registered with
  [`hr_set_tokenizer()`](https://elkronos.github.io/harnessr/reference/hr_set_tokenizer.md)
  as 0 tokens. A count that was `NA` for text with content, negative,
  past the integer range or not a number became 0, so a prompt several
  times the context window passed every fit and budget check and was
  sent. Such a count now stops the call with an error of class
  `hr_tokenizer_failed` that names the tokenizer and the first text it
  failed on. `NA` for an entry that is empty, only white space or `NA`
  still counts as 0, including when the tokenizer returns nothing but
  `NA` for such input; `TRUE` and `FALSE` are refused. A fractional
  count is now rounded up instead of cut down. Default results change:
  none for the built-in tokenizers or for a custom tokenizer that
  returns whole, non-negative counts; a custom tokenizer that returns an
  unusable count now gets an error where it got 0, and one that returns
  fractions gets counts up to one token higher.
- Tool call arguments keep every digit of their numbers. On the Messages
  API, and wherever a tool call’s arguments are given as a list
  ([`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  tool calls, replies that send arguments as an object), the arguments
  were written back to JSON with 15 significant digits, so a 16-digit id
  or a microsecond timestamp such as 1734307200123456 reached the tool,
  the record and the next request as 1.73430720012346e+15. They are now
  written exactly, and the Messages request body is written the same
  way. An empty argument list given as an R list was stored as “\[\]”
  and is now stored as “{}”. Default results change: tool call arguments
  holding numbers that need 16 or 17 significant digits are now exact,
  and an empty list of arguments is recorded as “{}” instead of “\[\]”;
  arguments without such numbers are written as before.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  with `register = TRUE` no longer loses a measurement it has paid for.
  For a gateway’s spelling of a registered model (such as
  `"openrouter/my-model"` with `"my-model"` registered) or an alias, it
  sent every request and then stopped with an error from
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md),
  returning nothing. The effective window is now stored in the entry the
  model’s limits and prices were read from (the bare id’s entry, or the
  alias’s target), the result names that entry in a new `registered_as`
  field, and the printed result says so when it is not the id probed. A
  model with no entry that can take the figure is refused before any
  request (class `gr_bad_setting`), and a registration that fails after
  the requests is a warning (class `hr_probe_not_registered`) with the
  result still returned. Default results change: none with
  `register = FALSE` beyond the added `registered_as` field, which is
  `NA`; with `register = TRUE` a gateway or alias id now returns a
  result where it used to stop with an error.
- [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  now accepts `max_escalations = Inf` as no limit on raises, and keeps a
  whole number above the integer range as it is. Before, such a value
  was accepted, stored as a missing value with only a coercion warning,
  and the run then stopped with “missing value where TRUE/FALSE needed”
  at the first stage boundary after a trigger, once the earlier stage’s
  requests had been paid for. Printing such a policy now says it has no
  limit. Default results do not change.
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  no longer loses a tool output that is over the cap and holds a byte
  that is not valid UTF-8, such as a Latin-1 file or raw program output.
  The whole output was replaced by the text “NA” and the note said about
  0 tokens were cut, so the coding agent sent the model “NA” in place of
  the tool result. The output is now repaired to valid UTF-8 before it
  is cut, as
  [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md)
  already did, so the start and end lines are kept and the note gives
  the true count of lines and tokens. The spill file still holds the
  bytes as they arrived, and an output within the cap is still returned
  unchanged. Default results change: only for an output over the cap
  with invalid bytes, which now comes back as its capped lines and not
  as “NA”.
- [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md),
  and with it
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md),
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  and
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md),
  no longer write a byte that is not valid UTF-8 straight into the JSON.
  A trace that held one such byte outside a recorded message, for
  example raw command output kept in its `meta` or in a step’s detail,
  was saved without an error as a file that
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  could not parse, and
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  and
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  stopped with “lexical error: invalid bytes in UTF8 string”. A string
  declared as bytes stopped
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  itself. Each such byte is now written as its hex code in angle
  brackets, such as `<e9>`, in values, in names and in factor levels, so
  the JSON always parses; the objects in memory, and so replay keys, are
  left as recorded. Default results change: in a UTF-8 session, JSON
  that held such a byte now holds its hex code and can be read back, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  on a string declared as bytes returns JSON where it stopped with an
  error. Valid text and text labelled latin1 are written as before.
- [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
  and the testthat parser behind `hr_step_command(parse = "testthat")`
  no longer stop on text that holds a byte that is not UTF-8. A step
  already repaired such bytes when it captured output, but a command
  result saved by an earlier version or built by hand still stopped the
  digest with “input string 1 is invalid” and the count and failure
  parsers with “input string 1 is invalid UTF-8”. Text whose declared
  encoding is latin1 is converted to UTF-8, so its characters are kept;
  any other byte that is not UTF-8 is replaced with U+FFFD. This applies
  to the stream text, the status and the failure lines, before anything
  is parsed or cut. Default results change: none for a result from a
  step run with this version; for a result that holds such bytes, the
  digest is returned instead of an error, a bad byte in the status or a
  failure line shows as U+FFFD where it was dropped before, and a latin1
  character in the status or a failure line is kept where it was dropped
  before.

##### Benchmarks, experiments and gates

- [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  no longer counts a run of unknown cost as free. Such a run
  (`spent_usd` is `NA`) was summed as 0 and still counted in the
  denominators of `usd_per_run` and `usd_per_solved`, so an arm with
  unknown costs read cheaper than it was. The cost columns are now taken
  over the runs of known cost, a new column `usd_unknown` counts the
  others, and [`print()`](https://rdrr.io/r/base/print.html) of an
  experiment adds “N run(s) of unknown cost not counted” to the arm’s
  line. The new argument `unknown_usd = "zero"` gives the earlier
  figures. Default results change: an arm with runs of unknown cost has
  a higher `usd_per_run` and `usd_per_solved`, an arm with no run of
  known cost has `NA` for `usd` instead of 0, and every result has the
  `usd_unknown` column.
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  checks its outcome column instead of coercing it. A `passed` or
  `correct` column of text such as “pass” and “fail” became all missing,
  and a partial score became `TRUE` for every value above 0, so the
  monitor reported no drift for runs that drifted. The column must now
  be logical, the numbers 0 and 1, or the text TRUE and FALSE; anything
  else is refused with class `gr_bad_setting`. A `spent_usd` or
  `denials` column that is not numbers is refused the same way, and a
  factor is read by its labels, not its codes. Default results change:
  these inputs raise an error where they gave a silent “no drift”.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
  [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md),
  [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  and
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  read fields by their exact name. A longer name was taken for a missing
  one: a runner’s `status_code` became the run’s `status`,
  `spent_usd_cap` its spend, a task’s `cluster_id` its cluster and `idx`
  its id, and a `passed_tests` or `spent_usd_cap` column was read by the
  monitor as `passed` or `spent_usd`. Default results change: only for
  inputs that had such a longer name without the exact one; an unnamed
  task with `idx` and no `id` is now refused, and a results line with
  `arm_hash` and no `arm` is skipped with the partial-line warning.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer decides in silence on part of the held-out tasks. It used to
  drop every run with no score and every task not scored under both
  arms, and took each arm’s task mean over whatever seeds that arm was
  scored on, so a new arm scored on 40 of 100 tasks could pass on
  those 40. It now compares the arms on matched task and seed pairs and,
  with the new argument `unscored = "fail"` (the default), fails with
  the reason that the arms were not scored on the same tasks.
  `unscored = "drop"` decides on the matched pairs and
  `unscored = "unmatched"` keeps the earlier calculation. The result
  counts what was left out in `runs_unscored`, `pairs_dropped`,
  `tasks_dropped` and `tasks_uneven`, `notes` says it, and the new
  `coverage_checked` field is carried into the signature by
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md).
  Default results change: a gate with an unscored run, or a task or seed
  scored under one arm only, now fails where it could pass, and
  estimates on runs with seeds are taken over matched seeds only.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  now counts the runs an experiment was meant to make and never started.
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  queues runs seed by seed and task by task, so a budget stop leaves
  whole tasks out of both arms, and the gate passed on the tasks that
  were reached with nothing missing among its rows. Given an
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  result or an experiment folder, the gate reads the `not_started`
  attribute and the tasks and seeds in `experiment.json`, expects each
  under both arms (apart from the proposal’s `search_tasks`), and counts
  every expected run with no row in the new field `runs_not_started`,
  and its pair and task in `pairs_dropped` and `tasks_dropped`. These
  fall under `unscored`: the default fails the gate, `"drop"` and
  `"unmatched"` decide on the rest with a note, and `coverage_checked`
  is `FALSE`. A plain data frame carries no such record and is judged on
  its rows, as before. Default results change: a gate on a result or
  folder whose two arms lack a run the experiment was meant to make now
  fails where it could pass. This includes a folder whose
  `experiment.json` lists tasks or seeds that only other arms ran.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer counts a run that ended in an error or a budget stop as a
  scored failure. Such a run under both arms added a paired difference
  of exactly 0, which pulled the estimate toward 0 and narrowed the
  interval, so a worse arm could pass when the provider failed on most
  tasks. With the new argument `errors = "fail"` (the default) the gate
  leaves those runs’ task and seed pairs out of the estimate and fails
  with a reason that gives their number. `errors = "drop"` leaves them
  out and decides on the rest, and `errors = "count_wrong"` keeps the
  earlier calculation with a note. The count is in `runs_errored`.
  Default results change: a gate whose arms have a run with status
  “error” or “budget” now fails, and its estimate and interval no longer
  include those runs.
- [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
  no longer lets a threshold with one error pass where the same
  threshold with no error fails. With `zero_errors = "clusters"` the
  bound at no error counted clusters, but with one or a few errors it
  fell back to an estimated design effect near 1 and was taken on every
  item, so the gate accepted worse evidence than it rejected (in a
  simulation with 19 clusters and a true risk above the tolerance it
  passed in about 24 percent of draws, not at most 5 percent). The bound
  at a threshold whose units are in two or more clusters is now never
  below `1 - delta^(1 / G)`, the bound its `G` clusters get with no
  error, for both risks. The new argument `cluster_floor = FALSE` gives
  the earlier bound, the gate records `cluster_floor`, `path` gains a
  `floored` column, and a gate that fails on the floor says so in
  `reasons`. Default results change: with clustered items a threshold
  with errors now needs at least `n_min` clusters to pass, its `ucb` can
  be higher than before, and some gates that passed now report “none
  passed” and leave the record advisory; sets with every item its own
  cluster, a single cluster, or `zero_errors = "items"` are unchanged.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  sized a study with the closed form of
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  alone and called it runnable, although
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  never gives an interval narrower than its bound for no variation (36
  tasks for a margin of 0.10, 72 for 0.05) and the closed form does not
  hold when few tasks are expected to differ. At a margin of 0.10 and
  `p_disc = 0.02` it asked for 18 tasks, with which the gate passes
  equal arms about 1% of the time. It now starts at the larger of the
  closed form and the gate’s floor and adds tasks until the gate’s exact
  power for equal arms reaches the new `power` argument (0.8). The
  result gains `size_by`, `set_by`, `n_formula`, `n_floor`, `power`,
  `power_target`, `expected_discordant` and `note`, and
  [`print()`](https://rdrr.io/r/base/print.html) says which bound set
  the size. `size_by = "formula"` keeps the earlier sizing. A design too
  large to enumerate keeps the closed form and says so in `note`, and a
  margin so small that the tasks cannot be counted is refused at once
  with a `gr_bad_setting` error. Default results change: designs for
  arms that mostly agree need more tasks (46 in place of 18 at a margin
  of 0.10 and `p_disc = 0.02`, 93 in place of 65 at 0.05 and 0.02), and
  designs just under 80% power gain a few (83 in place of 81 at 0.10 and
  0.10); designs where the closed form already reaches the power are
  unchanged.
- [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  used a normal closed form that ignores the bound
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  applies when no item is discordant, so a design whose arms mostly
  agree reported an MDD it could not reach: 18 items at `p_disc = 0.02`
  gave 9.9 points, yet 70% of such runs have no discordant item and a
  bound of 19.8 points. With the new argument `zero_floor = TRUE`, the
  default,
  [`hr_mdd()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  is at least that bound whenever a run with no discordant item is more
  likely than 1 minus the power, and
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  asks for enough items that the bound is within `delta` or such a run
  is that rare. Both results gain `set_by`, `expected_discordant`,
  `note` (which says when fewer than 5 discordant items are expected)
  and the closed form beside the result (`mdd_formula`, `n_formula`).
  `zero_floor = FALSE` gives the closed form alone. Default results
  change: only for designs where a run with no discordant item is
  likely, for example `hr_mdd(18, p_disc = 0.02)` is now 19.8 points and
  `hr_n_needed(0.10, p_disc = 0.02)` is now 38 items in place of 18.
- [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  accepted a confirmatory margin that the design could not pass when no
  item is discordant. It now holds the margin to the MDD with
  `zero_floor = TRUE`, whatever the design was computed with, and the
  `hr_margin_below_mdd` error says when that bound set the MDD. Default
  results change: such a margin is refused as confirmatory and can still
  be registered with `confirmatory = FALSE`.
- [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  now tests the accuracy change (test a) and the excess instability
  (test b) with cluster-robust t bounds on C - 1 degrees of freedom, the
  interval
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  gives a paired difference. The BCa cluster bootstrap it used before
  rejected far more often than `alpha` with few clusters when nothing
  had changed (about 1 time in 5 for test (a) at 5 clusters of 10 items
  and `alpha` 0.05, about 1 time in 2 at 2 clusters). The new argument
  `method = "bca"` keeps the bootstrap for comparison. Default results
  change: intervals are wider with few clusters, p-values come from the
  t distribution, and a check on a small frozen sample that reported
  drift before may now report none.
- [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  no longer reads a change that every cluster shares as a certain one.
  Such a change has cluster variance 0, and the bootstrap gave a
  zero-width interval, a p-value of 1 / (B + 1) and “Drift: yes” from as
  little as one run of one item in each of 2 documents. Test (a) now
  uses Tango’s score interval with items as pairs, the item count scaled
  for C - 1 degrees of freedom, as
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  does; test (b) uses the spread over items, and is not judged when
  every item has the same excess. A note says which was used, and
  `accuracy$method` and `instability$method` record it. Default results
  change: identical frozen and live runs give an interval around 0
  instead of the point 0, so a small sample now says an alert cannot be
  ruled out.
- The clustered McNemar test in
  [`hr_drift_check()`](https://elkronos.github.io/harnessr/reference/hr_drift_check.md)
  is now referred to F(1, K
  - 1.  instead of chi-squared on 1 degree of freedom, which rejected
        too often with few clusters, and returns `NA` instead of a
        statistic of `Inf` with p-value 0 when the clusters show no
        spread. The new argument `mcnemar_reference = "chisq"` gives the
        earlier reference, and `mcnemar$df2` holds K - 1. Default
        results change: its p-values are larger with few clusters.
- [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  ordered the names its function reads with the session’s locale before
  hashing them, so an arm that read two names which collate differently
  by locale (for example `K` and `alpha`) had one hash under en_US.UTF-8
  and another under C, and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refused to resume the same folder from the other locale with “Arm has
  changed”. The names are now ordered by their bytes, so an arm whose
  function reads ASCII names has the same hash in every locale; the same
  holds for sweep configurations and composed step fingerprints, which
  use the same fingerprint. Default results change: an arm built outside
  the C locale whose function reads names that collate differently there
  than by bytes gets a new hash, so an experiment folder started with
  such an arm by an earlier version needs a new folder or a new arm name
  once. Hashes made under the C locale are unchanged, and so are hashes
  of arms whose names sort the same both ways. An arm that reads a name
  that is not ASCII can still hash differently in a C session and a
  UTF-8 session, because R writes the code of such a name differently in
  the two.
- [`hr_scorer_exact()`](https://elkronos.github.io/harnessr/reference/hr_scorer.md)
  and
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  no longer stop when an arm’s output or a label holds bytes that are
  not valid UTF-8. One such output used to end the whole benchmark with
  the bare error “input string 1 is invalid UTF-8” after every earlier
  run had been made. The text is now repaired first (a string declared
  Latin-1 is converted, other invalid bytes become U+FFFD), so the
  answer is scored as the damaged text it is, and the outcome recorded
  for a run is always valid UTF-8. A scorer of your own that stops with
  an error now ends the benchmark with an error of class `hr_bad_scorer`
  that names the scorer, the item, the arm and the run, and keeps the
  first error as its `parent`; this holds also when the scorer’s error
  message, the scorer’s name or an item or arm name holds such bytes,
  and the message of the new error is always valid UTF-8. Errors of the
  package’s own classes pass through unchanged. Default results change:
  an output with invalid bytes is scored wrong with
  `failure_kind = "wrong"` where the benchmark used to stop; scores of
  valid text are unchanged.
- [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  turned numeric item and rater ids of 16 digits or more into text with
  15 significant digits, so different ids such as 1e15 and 1e15 + 1
  became one item, agreement and consensus were computed on items that
  did not exist, and with one rater the call stopped with a false
  “second score from this rater” problem. Whole-number ids below 2^53
  are now written digit for digit, other numeric ids are written so that
  two different numbers never share a text, and the `item_id` column of
  the `adjudication` of
  [`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  and of the `judged` data frame of `hr_scores_judge()` is read the same
  way. A numeric id of 2^53 or more, where a double can no longer hold
  every whole number, is refused with a message asking for the ids as
  text. Default results change: numeric ids from 1e15 up are now
  distinct digit strings where they were “1e+15”, numeric ids of 2^53 or
  more are refused where they were accepted, fractional numeric ids that
  15 digits cannot tell apart get 17 digits, and whole-number values
  from 1e15 up are written as digits.
- [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  with coders no longer stores one block of K by K numbers per item for
  Krippendorff’s alpha, where K is the number of distinct values.
  Continuous scores at the interval or ratio level made that block grow
  with the square of the number of items, so 300 items took many seconds
  and 3000 items stopped on a memory limit. Each item is now kept as its
  few value and pair rows, the ordinal metric is computed from
  cumulative midpoints, and bootstrap replicates run in bounded blocks,
  so 3000 items of continuous scores at the interval level with 200
  replicates take well under a second. At the interval level the values
  are shifted by one of the categories before the expected disagreement
  is summed, so close scores on a large offset (for example 1e9 plus
  steps of 1e-6) keep their digits. Alpha, its interval and the
  coincidence table are the same numbers as before. Default results
  change: none.
- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  now writes a patch that applies under the git settings a person is
  likely to have and for any file name, and that holds exactly the text
  given. Before, the patch kept the scratch folders `old/` and `new/` in
  its headers when git had `diff.noprefix` or `diff.mnemonicPrefix` set
  or when a file name was not ASCII, and had no context lines when
  `diff.context` was 0 or `GIT_DIFF_OPTS` asked for none, so `git apply`
  refused it; a content line that looked like a header (for example one
  starting `-- a/old/`) was rewritten; and warnings git printed could
  end up as lines of the patch. Git is now called with fixed prefixes,
  unquoted names, line endings taken as they are, three lines of
  context, the default diff algorithm and hash length, and no outside
  diff program, so these settings change neither the patch nor its
  recorded hash; only real header lines are rewritten, and git’s
  messages stay out of the patch. Two things still follow the person’s
  git setup: `diff.orderFile` (the order of files in the patch) and a
  global attributes file. A path that ends in `/`, that names a folder
  which still holds a file after the change, or that lies under a file
  the change does not delete is now refused, as is a git failure, each
  with a `gr_bad_setting` error. A file may still take the place of a
  folder whose files are all deleted in the same call, and a folder the
  place of a deleted file. Default results change: patches drafted under
  those git settings, for file names that are not ASCII, or for content
  with header-like lines differ from before (they now apply), and the
  folder paths named above give an error instead of a patch that could
  not apply; patches for plain names and content under default git
  settings are unchanged.

##### Documents

- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  now reads superscripts and subscripts in Word files (`w:vertAlign`, on
  a run or through its character style) and in HTML (`<sup>`, `<sub>`)
  as what they are. They were joined to the text before them, so “5 x
  10” with a superscript 6 was ingested as “5 x 106”, a footnote mark
  after “482” as “4821”, and the quote check then verified a number the
  document never gave. A superscript whole number is now written with
  Unicode superscript digits (“10⁶”, “m²”, “482¹”), which the number
  readers already read as an exponent after 10 and as a footnote mark
  elsewhere; any other superscript holding a digit is written with a
  caret (“x^2n”); a subscript is marked only where it touches a digit
  (“101₂”) and is otherwise joined as before (“H2O”). Default results
  change: the text of Word and HTML documents with such superscripts or
  subscripts differs, and a quote of the joined form no longer verifies.
  `gr_ingest_spec(cleaner_opts = list(scripts = "plain"))` gives the
  earlier reading.
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  now reads the rows of a `.tsv` file as table rows: each row is its own
  block of kind `table`, with the cells joined by ” \| “, as the rows of
  HTML and Word tables are. The default cleaning turned every run of
  tabs into one space, so cells of several words ran together and an
  empty cell vanished, moving the values after it into the wrong column
  without a warning. An empty cell now stays as an empty field between
  two dividers. Because each row is a block,
  [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  cuts a long file between rows and each chunk reports the rows it holds
  in `table_rows`. Default results change: a `.tsv` file with tabs gives
  one `table` block per row, with” \| ” between cells and a blank line
  between rows in the document text, instead of `body` text with spaces.
  `cleaner_opts = list(tab_cells = "never")` gives the earlier reading,
  and `tab_cells = "always"` reads the tabs of any plain text file the
  same way.
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  with `hidden_text = "flag"` or `"drop"` read an inline style by
  looking for “visibility:hidden” or “display:none” anywhere in it, so
  the visible CSS `backface-visibility: hidden` (and
  `-webkit-backface-visibility: hidden`, or a custom property such as
  `--display: none`) was reported as hidden text, and under `"drop"` the
  visible text of that element was deleted from the document. The style
  is now read as declarations and the property name is compared whole.
  Comments, quoted strings and
  [`url()`](https://rdrr.io/r/base/connections.html) are taken out first
  in one pass, as a browser reads them, so a separator inside one starts
  no declaration, and a real `display:none` after a comment with a line
  break, after a `/*` inside a string or a
  [`url()`](https://rdrr.io/r/base/connections.html), or after a string
  with an escaped quote is still found. Form feed counts as white space.
  `visibility: collapse` is now reported as `html_visibility_collapse`,
  `content-visibility: hidden` as `html_content_visibility_hidden` (it
  was reported as `html_visibility_hidden`), and a zero font size is
  read in any unit. Default results change: none, because `hidden_text`
  is off by default; with it on, elements styled only with
  `backface-visibility: hidden`, a custom property, or a hiding phrase
  inside a string, a [`url()`](https://rdrr.io/r/base/connections.html)
  or a comment are no longer reported or dropped, and elements with
  `visibility: collapse` or a zero font size in a unit such as `vw` now
  are.
- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  read a character vector of two or more file paths as inline text, so
  the document was the file names, with no warning, and a read of it
  came back answered with `partial = FALSE`. A vector whose elements are
  all existing files, web addresses or path-like names is now an error
  of class `gr_many_sources` that points to
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  raised before any model call. The message names the first three and
  counts the rest; an address is shown without its query, and a name
  that is not valid UTF-8 is shown with its odd bytes as `<xx>`. A
  vector of text in which some elements are existing files is still read
  as text, with a `gr_path_as_text` warning recorded on the document. A
  vector of text that is not valid UTF-8, or is marked as bytes, is read
  as text as before; a name marked as bytes cannot be looked up and
  counts as not existing. A directory is now refused with class
  `gr_is_directory` and a message naming
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md),
  where it used to fail with “No extractor for ‘.’”; a spec that names
  an extractor is still given the directory. Default results change: a
  vector of paths passed to
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md),
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  or
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md)
  now stops with an error where it used to return a document of file
  names, and a directory fails as `gr_is_directory`, not
  `gr_unsupported_format`. To have such a vector read as text, paste it
  into one string.
- [`gr_segment()`](https://elkronos.github.io/harnessr/reference/gr_segment.md)
  cut text with no sentence ends (list lines, table rows, form fields)
  into about three times as many chunks as needed when a page or block
  was over `max_tokens`. The internal `hard_split()` packed words on the
  sum of each word’s token count, and the default tokenizer rounds every
  word up, so pieces came out at about 30 percent of the cap and every
  per-chunk reader made about three times the calls. Pieces are now
  packed on the count of the joined text and fill the cap; text with
  sentence ends is packed the same way and may gain a sentence per
  piece. Default results change: documents with a page or block over the
  cap now give fewer, larger chunks (never over the cap), so chunk
  counts, boundaries and ids for those documents differ from earlier
  versions.
- With `overlap_tokens` above 0, a block over `max_tokens` is cut into
  pieces of `max_tokens - overlap_tokens` tokens (never under half the
  cap), so each chunk after the first still opens with the end of the
  chunk before it and stays at or under the cap. Pieces that fill the
  cap would leave no room for the overlap. The default
  `overlap_tokens = 0` is not affected.
- The record of one answer cut from a shared trace
  ([`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  of a `gr_answer`, and the audit report’s figures for one answer)
  priced its requests at the plain input rate, ignoring the cached input
  and cache write token counts that
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  and the live trace use. One answer’s `spent_usd` could then be more
  than the whole shared trace spent, and
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  of the same answer disagreed. The slice now prices cached input and
  cache writes at their own rates, so its `spent_usd` equals
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  of the same steps and the answers on one trace add up to the trace.
  Default results change: `spent_usd` in the JSON of an answer that
  shared its trace with other runs changes where the provider reported
  cached input or cache write tokens (lower where cached input is
  cheaper than input, higher where cache writes cost more).
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  no longer restores a stored answer after
  `hr_options(safety_margin = )`, `hr_options(min_output_tokens = )` or
  `hr_options(temperature = )` changes. The store key left these out, so
  a rerun on the same store made no call, reported status “restored” and
  compared the old run with itself, although the new setting sends a
  different request. The key now holds each of them when it is not its
  default. Default results change: none at the default options; a store
  written with one of these options set is read again once.
- [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  no longer restores a stored answer after the limits of a model it
  reads with change. A context window or output limit corrected with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  or
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md),
  or an effective window recorded by
  [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md),
  changes how much of a document fits in a request, and the store key
  held no model limits. The key now holds the context window, output
  limit and effective window of the read, skim and summary models when
  they are registered at other values than the built-in ones. A price
  does not change the key. Default results change: a store written with
  a built-in model, or with a built-in model registered only to give it
  a price, keeps its keys; a store written with another registered model
  or with an alias is read again once.
- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  no longer reads a hyphen joined to a word as a minus sign in an
  integer or number field. A value such as “COVID-19”, “Week-12” or
  “pre-2010” became -19, -12 or -2010, and the quote check, which
  ignores signs, marked it verified. Such a value is now left empty and
  the field is listed in `unknown_fields`. This holds for an en dash or
  a Unicode hyphen too, and for a word in any script, including one that
  ends in a combining mark (a decomposed accent, a Thai or Devanagari
  vowel sign). A sign that stands apart from a word (“about -3 points”,
  “d = -0.35”), a true minus sign (U+2212), and the sign of an exponent
  in a number field (“1.2e-3”, with a hyphen or a true minus sign) are
  read as before. Default results change: a field that held one of these
  made-up negative numbers is now NA and reported as unreadable, and a
  sample size column holding such a value is treated as not reported
  when studies are weighted.

### Coding agent: more command forms read by the policy

These close forms the command checks behind
[`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
did not read. Default results change: the forms below were allowed and
are now asked about or denied, except where a bullet says a line is no
longer asked about.

- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  reads more spellings of the standard input as a script name:
  `/dev/./stdin`, `//dev/stdin`, `/dev/fd/../stdin`, `/dev/fd//0`, any
  number of `name/..` steps, upper case (`/DEV/stdin`), a pattern the
  shell fills in (`/dev/stdi?`), and a name an expansion may complete
  (`/dev/std${x}in`). `.` followed by `--` and a file is read as
  `. file`.
- A shell with no script and no `-c` is now asked about
  (`shell_reads_pipe`) wherever it stands, not only after a pipe: inside
  `sh -c 'sh'`, `eval sh`, a function body, a find `-exec`, or after
  `exec` with a here-document. It is denied when a protected path is
  named anywhere on the line, here-document text included. `sh < run.sh`
  with no pipe, `bash --version` and `bash --help` are not asked about;
  `sh < f <&3` is, since the last redirection is the one read. A bare
  `sh`, `bash`, `bash -s` or `. /dev/stdin` with nothing feeding it is
  asked about.
- A shell whose option or script word is an expansion is asked about
  (`dynamic_command`) when the word may be `-c`, the standard input or
  nothing at all: `x=-c; sh $x 'cmd'`, `sh -${x:-c} 'cmd'`, `sh $x` on a
  pipe, `sh "$arg"`. A variable the line sets for sure to a plain name,
  and a quoted variable the line only reads, are scripts like any other,
  so `for f in *.sh; do bash "$f"; done` and `bash "$script"` are not
  asked about; `bash $script` without quotes is.
- `BASH_ENV=` before a command, under `env` or in `export` is read as
  naming a script; a value that is the standard input reads the
  here-document or is asked about. Any other mention of `BASH_ENV`
  (`+=`, `for BASH_ENV in`, `read`, `printf -v`, braces, a bare
  `export BASH_ENV`) is asked about; `$BASH_ENV` and `unset BASH_ENV`
  are not. `ENV` is treated the same way only on a line that names a
  shell, so `ENV=$arg make` is not asked about.
- `xargs awk` with no program and `xargs find` without `-I` are asked
  about (`dynamic_command`), and an awk program that holds the text
  xargs replaces is asked about (`brace_expansion`). `-I` is seen inside
  a bundle (`-tI{}`), `-J` is read as putting every word in one place,
  and the replaced text standing where find expects `-exec` is followed.
  The lines of a here-document given to xargs are judged as the words of
  a pipe are.
- The protected-path rule now reads awk programs: a command given to
  [`system()`](https://rdrr.io/r/base/system.html) or a pipe is judged
  as a command, and one the program builds is denied when a protected
  path is named on the line.
- `eval` after any run of leading `--` and `-`, the text after `=` in an
  `alias`, and the command after `env -P dir` are read as commands.
  Where a later command starts with an alias set on the line, the
  alias’s text is read with the rest of the words (`alias g=git` then
  `g push`). An alias whose name the shell builds, and zsh’s `alias -g`,
  are asked about.
- Words built by unquoted brace expansion are asked about
  (`brace_expansion`) where they may be an option or a command: among a
  wrapper’s options, in a shell’s options, `-c` string or script name,
  in the words of `eval` and `trap`, and in a find where they may give
  `-exec`. One result: `bash scripts/{a,b}.sh` is now asked about.
- The protected-path rule judges a path built by braces as each word it
  comes out as, for writing commands, `cd`, `find`, `dd`, `git` and
  redirection targets: `rm t{ests,mp}/a.R` is denied when `tests/` is
  protected. A word that comes to more than 64 words is denied only when
  its letters could spell a protected name.
- A find `-exec` given or completed by an expansion is read: `-exec$x`,
  `-ex$e`, `${x}ec`, and a variable set on the line
  (`x='-exec sh'; find . $x -c 'cmd' ';'`). An unquoted expansion among
  find’s tests that may supply an `-exec` the scanner cannot follow is
  asked about (`dynamic_command`). An argument of a written-out `-exec`
  command (`-exec grep "$pat" {} +`), the value of a test
  (`-name "$pat"`) and a start path (`find $dir ...`) are not.
- The words of a `case` pattern are no longer read as commands, so an
  arm named `sh)` or `*/bash)` is not asked about.
- `command -v name` and `command -V name` are no longer read as running
  the name, so `command -v curl` is not reported as a fetch and
  `command -v sh` is not asked about.
- A command word longer than the system’s longest path is read as any
  other.
- The scanner stays fast on one long find with many variables and on one
  long pipeline of xargs commands.
- The checks stay fast on a find with thousands of `-exec` words: past a
  bound the line is asked about and, with a protected path on it,
  denied.

### Fixes to safety checks and to measurement

A review of the code found these. Several change default results; each
bullet says which.

- The coding agent’s search tool no longer reads through a symbolic link
  that leads outside the workspace. Every step of every name it lists is
  resolved first, and a name that does not stay under the workspace root
  all the way (a link to a file elsewhere, a file under a link to a
  folder elsewhere, a link that leads nowhere, or a path that leaves
  through a link and comes back) is left out before its size or content
  is read, as the view, edit and create tools already refused it. This
  matters most with the container sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
  where search runs on the host and a link made inside the container
  pointed at host files. When something was left out, the search result
  ends with one line that names the links concerned (at most five, then
  a count of the remaining links), so a search does not pass for a
  complete one; it never names or counts anything beneath such a link.
- A new file under a protected path is now put back whatever ignore rule
  covers it. Before, a `.gitignore` (the repository’s own, or one
  written during the run, since `.gitignore` is not protected) or the
  user’s own git ignore file (`~/.config/git/ignore`) hid such a file
  from the protected-path check of
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md),
  so a helper dropped into `tests/testthat/` could stay in the workspace
  for the final test run while the patch showed nothing. A sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  no longer reads the user’s git ignore file at all, so its patch and
  its checks are the same on every machine. The names the harness itself
  leaves out of a patch (`.RData`, `.Rhistory`, an `.Rcheck` folder, its
  own `.harnessr/` folder) are now left out at the root of the workspace
  only: the same name deeper down is in the patch, and under a protected
  path it is put back, without counting against the run when it is a new
  saved R session or check folder. The check also reads file names
  exactly as they are on disk, so a name with a quote or a tab is no
  longer missed. A sandbox gains `ignored()`, which lists the new files
  a `.gitignore` keeps out of
  [`diff()`](https://rdrr.io/r/base/diff.html), and `changed()` gains
  `leftovers`, to list the files a test run leaves behind as well.
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  no longer lets budget-stopped runs decide a registered non-inferiority
  test, and
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  follows it. A run the governor stopped counts as wrong for its arm, so
  an item stopped for both arms added a paired difference of exactly 0
  and could turn a failed test into a pass. The new argument
  `budget_stops` of
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  sets what the registered test does when a run of an arm the
  registration names was stopped. `"withhold"` (the default) does not
  run the test: the verdict, the bounds and the registered difference
  are `NA`, the verdict prints as “not tested” and a note gives the
  reason. `"drop_items"` runs the test on the items none of those arms
  was stopped on, but only when the stops look like the budget running
  out (the stopped items are the last ones run, at most the first of
  them stopped for some runs only); stops that follow the item or the
  arm, such as a request over the output limit, are withheld with a
  note, because leaving those items out favours the stopped arm.
  `"count_wrong"` keeps the old behaviour with a note. Stops on an arm
  in no registered contrast leave the registered test as it is. A
  descriptive report with such stops no longer shows the registered
  difference. Every report with budget stops says so in a note and in a
  new `budget_stops` element with the counts, the handling and the
  number of items tested.
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md)
  gains the same `budget_stops` argument and prints “not tested” with
  the reason, where it used to print “not shown” beside `NA` figures. A
  benchmark with budget stops that passed a registered test before
  should be run again with a governor sized for it.
- [`hr_error_correlation()`](https://elkronos.github.io/harnessr/reference/hr_error_correlation.md)
  no longer stratifies a pair of arms on a difficulty that counts the
  pair’s own errors, which forced the pooled phi to zero or below
  however many errors the two arms shared. Each pair’s difficulty is now
  read from the other arms’ runs only, so each pair has its own strata
  (`$pair_strata`, and `$strata` is `NULL` then). With only two arms
  there is no other arm, so one stratum is used and `$note` says the phi
  is not adjusted for difficulty. Items no other arm scored sit in an
  “unrated” stratum, shown in `$phi` and left out of `phi_pooled`. The
  adjustment is partial: with few other arms or runs `phi_pooled` stays
  biased upward, toward the unstratified phi, and the help and `$note`
  say so; give `strata` from outside the runs to avoid it. `$pairs`
  gains `items_pooled`, the number of items `phi_pooled` rests on, and
  the result gains `pair_strata`, `stratified_by` and `note`. A
  difficulty with no more distinct values than `n_strata` now gets one
  stratum per value, and tied difficulties no longer collapse the
  quantile cut to a single stratum.
  [`print()`](https://rdrr.io/r/base/print.html) shows the note and does
  not count “unrated” as a stratum. Default results change. The guide
  ([`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md))
  and
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  describe the new strata.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  no longer credits a setting with a gain its own change did not show. A
  proposal for a setting now rests only on arms that change that setting
  away from the base value. It is “detected: better” when an arm that
  differs from the base in that setting alone was better. When only an
  arm that changes several settings at once was better, each of them is
  proposed as “detected: better together with … (not separable)”, and
  the new `separable` column of the proposals, also written to
  proposals.json, says which case applies. A setting is kept when the
  same arm without its change was better too, when no arm varied it
  (“not varied from the base: keep”), or when the arms that varied it
  had no runs to compare, as after the budget ran out (“not compared (no
  runs): keep”). A kept proposal names the arm it rests on even when
  that arm has no estimate. Before, one winning arm marked every setting
  it named as better, including a setting left at its base value, and
  [`print()`](https://rdrr.io/r/base/print.html) showed lines such as
  “FALSE -\> FALSE (detected: better)”.
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  no longer scores a run that a cap stopped as a wrong answer. It gains
  `max_calls`, the most requests one run may make. By default it is
  sized from the document with the most chunks (twice its chunk count,
  and at least the default of
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md));
  `Inf` switches it off, and
  [`print()`](https://rdrr.io/r/base/print.html) of the calibration then
  says so. Before, every run was held to 50 requests, so a route that
  reads in pieces was refused on any document of more than about 50
  chunks and counted as wrong there, which pushed the proposed cut-off
  up. Runs a cap stopped are now left out of `runs`, `accuracy` and
  `mean_usd` and counted in a new `stopped` column of the table;
  `accuracy` and `mean_usd` cover the scored runs only and are `NA` when
  a cell has none. The proposal stops before the first bucket that has a
  stopped run (`proposal$stopped_at` names it), a route a cap stopped is
  not offered as the route to use above the cut-off, and a warning of
  class `gr_route_cap_stopped` says which caps to raise. When the
  proposed cut-off is 0, `proposal$above` now names the best route that
  reads in pieces over all buckets; it used to be `NA`. The caps used
  are in the result’s `caps`.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  now builds each prompt to its stated length by counting the text it
  sends, where before the prompts came out about a fifth shorter than
  labelled and the effective window was overstated by the same share. In
  its results, `prompt_tokens` is the count of the text sent and a new
  `input_tokens` column holds the provider’s own count when it reports
  one; when the provider counted fewer tokens than the length, the
  effective window is lowered to that count, and
  [`print()`](https://rdrr.io/r/base/print.html) adds a line naming the
  count and the length it was taken at. The cost estimate made before
  any request now prices the prompts as built, not their labels, so a
  probe that would pass `max_usd` only on its labels is refused up front
  with `hr_probe_over_budget`. A tokenizer that cannot count the filler
  stops the probe with an error of class `hr_probe_unsized`. Effective
  windows measured with earlier versions were tested at roughly 78
  percent of the stated length and should be measured again.
- [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  now returns a table with every seed on every task when the budget
  stopped an experiment part-way through a seed. Before, the tasks
  finished before the stop kept one seed more than the rest, and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  stopped with “Every arm must have every run on every item”. The new
  argument `balance`, on both
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  and
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md),
  says what gives way: `"seeds"` (the default) leaves out the seeds some
  task lacks, `"tasks"` leaves out the tasks that lack some seed. With
  `"seeds"`, a task whose only missing score is on a seed that is left
  out anyway keeps its other runs. What is left out is counted in the
  `notes`. When nothing would be left the function stops with an
  `hr_bad_bench` error that names the other choice only if that one
  would leave a table, and a run with a missing task or seed is refused
  with a `gr_bad_setting` error.
- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  and
  [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  no longer replay the requests a recorded run made on the side as if
  they were its history. A run recorded under a strategy that writes
  summaries leaves its summary requests (label “context.summary”) on the
  trace, and their prompts were added to the rebuilt history, so every
  strategy was measured on a history larger than the run grew and the
  rows did not line up with agent steps. The new argument `labels`, a
  regular expression, chooses the requests to replay. By default these
  are the agent loop’s own (“agent.step.”) when the trace has any, and
  otherwise every request except the summary ones: those labelled
  “context.summary” and those whose label ends “.summarise”, as the
  summariser of
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  records them. `labels = ".*"` replays every recorded request as
  before. The `summary` attribute of the result gains `skipped`, the
  number of requests left out, and a trace that holds only summary
  requests is refused with an error that says so.
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  no longer misses the largest drifts. A metric whose interval had no
  width (every run of each window passed or failed, or a cost or denial
  count that was constant within each window) was always reported as not
  drifted, so all passing then all failing, or a cost of 0.1 that became
  0.2, showed “no drift”. Such a metric now counts as drifted when the
  two windows differ, as the documented rule (the interval leaves out
  zero) says, provided each window has enough known values to support
  it. The new argument `min_known` sets that floor; its default is the
  smallest count at which an exact permutation test at the same
  confidence level would also reject (4 known values per window at
  `conf = 0.95`, 5 at 0.99), and `min_known = 1` lets every zero-width
  interval count. A metric that falls short is not called a drift and
  gets no proposal; it is listed in the new `undecided` element of the
  result and named in the printed report. A second new argument,
  `pass_interval = "newcombe"`, gives the pass rate a Newcombe hybrid
  score interval, which keeps its width when a pass rate is 0 or 1; the
  default stays `"wald"`.
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  now refuses a `conf` that is not strictly between 0 and 1.

### Further fixes to safety checks, cost accounting and measurement

The same review found these. Many change default results; each bullet
says which. Where a fix needed a choice, it is an argument with the
earlier behaviour still available.

#### Coding agent

- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  the network, irreversible, opaque and protected-path rules now read
  the command behind a wrapper option that takes a value, so
  `nice -n 10 curl ...`, `timeout -s KILL 5 curl ...`,
  `timeout -k 5 10 git push`, `env -u FOO git push`, `xargs -n 1 curl`
  and `exec -a name curl` are judged as `curl` and `git push` are. The
  same holds when the option closes a bundle (`env -iu FOO git push`,
  `xargs -0n 1 curl`, `timeout -vs KILL 5 curl`, `sudo -iu bob rm ...`),
  for `time -f`, `time -o` and a path to `time`
  (`/usr/bin/time rm ...`), and for `env - command`. `xargs -i` and
  `xargs -l` no longer swallow the command that follows them, and the
  string of `env -S` (also `-iS`, `-S'...'` and `--split-string=`) is
  read as a command by every rule. Default results change: these forms
  were allowed and are now denied or asked; `xargs -0I {} curl {}` is
  denied by the network rule.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  command substitutions are now read wherever the shell expands them: in
  a here-document with an unquoted delimiter, in a here-string, in a
  redirection target, and inside double quotes that hold quoted text of
  their own (`"$(printf "a b"; curl x)"`). A parenthesis inside quotes,
  backticks or a comment within a substitution is text and does not hide
  the commands after it, and neither does a `}` inside quotes, a
  substitution or backticks within `${...}`. The body of a here-document
  inside a substitution is text, so a commit message written as
  `"$(cat <<'EOF' ... EOF)"` may hold an apostrophe or a parenthesis. A
  here-document with a quoted delimiter is still plain text. Default
  results change: these forms were allowed and are now judged by the
  command inside.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  where shells read a line differently, every reading is judged. ANSI-C
  quoting (`$'it\'s'`) is one quoted string to bash and zsh and a plain
  quote after a `$` to a shell without that form (dash, the `sh` of
  Debian and Ubuntu); a `<<` inside `((...))`, the head of
  `for ((...))`, `$[...]` and an array subscript is a shift to bash and
  zsh and opens a here-document elsewhere (inside `$((...))` it is
  always a shift); a here-document inside a substitution ends the
  substitution in different places in bash 3 and in later shells; and a
  here-document line that ends in a backslash is joined with the next
  one before it is compared with the delimiter by sh, bash and zsh but
  not by dash. A command name spelled with character codes
  (`$'\x63url'`) is asked about by the opaque rule, and the quote after
  the process id `$$` is a plain quote. Default results change: a
  command that any of these shells would run is now denied or asked.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  a line the reader cannot follow to its end is asked about by the
  opaque rule and denied by the protected-path rule when a protected
  name is on it, in place of being passed. That covers a substitution,
  `${` or backtick that is never closed, a `${` whose end shells do not
  agree on, a here-document delimiter written with a `$` or a backtick,
  a here-document line that only some shells join into the delimiter
  (all `unclosed_substitution`), `${` nested more than five deep, and
  quotes, parentheses or readings nested past the reader’s limits
  (`nested_too_deep`). The limits keep the check of one line to about a
  second for lines of 20,000 characters. Default results change: such
  lines were allowed and are now asked or denied.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  commands handed to another program are now read: the command of
  `find -exec`, `-execdir`, `-ok` and `-okdir`, a string an awk program
  gives to [`system()`](https://rdrr.io/r/base/system.html) or a pipe,
  the command a `trap` sets, the body after `function name`, and
  `sh -ce` or `sh -c` after an end-of-options marker. With an allowlist,
  the commands inside `find -exec` and awk are checked against it. A
  command name built by brace expansion is reported as
  `brace_expansion`, and an awk program that builds the command it runs
  or pipes to as `awk_command`. Default results change: these forms were
  allowed and are now denied or asked.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  a shell that takes its commands from its input is asked about by the
  opaque rule as `shell_reads_pipe`: a shell with no script that a pipe
  feeds, directly or inside a group (`... | sh`, `... | (sh)`,
  `... | while read l; do sh; done`), a shell or `source` given the
  standard input as its script (`... | sh /dev/stdin`,
  `... | . /dev/stdin`, `/dev/fd/0`, `/proc/self/fd/0`), a shell or
  `source` that reads a process substitution (`sh < <(...)`,
  `bash <(...)`, `source <(...)`, `. <(...)`), and `xargs sh -c` with no
  script. With a here-document as that input the body is read as the
  commands it is. xargs running a wrapper with no command of its own
  (`... | xargs env`, also `nice` and `timeout 5`) is `dynamic_command`,
  and a shell script that xargs pastes what it reads into
  (`xargs -I{} sh -c 'echo {}'`) is `brace_expansion`. Default results
  change: these forms were allowed and are now asked, among them
  `echo 'ls' | sh`, `bash <(curl ...)`,
  `source <(kubectl completion bash)` and
  `ls tests/*.R | xargs -I{} sh -c 'wc -l {}'`.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md):
  the protected-path rule now reads what the other rules read: every
  command substitution the shell expands (`x=$(rm tests/a.R)`), the
  command a `trap` sets, the body after `function name`, `sh -ce`, and
  the command of each `find -exec` as a command
  (`find . -exec sh -c 'rm tests/a.R' \;`,
  `find tests -exec nice rm {} \;`). A variable the line set to a safe
  value is known inside a substitution, `eval` and `trap`, so
  `tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT` beside a protected name
  stays allowed. A shell fed by a pipe, a process substitution or xargs
  is denied when a protected name is on the line, also when the pipe
  only reads a script from there (`cat tests/run.sh | sh`), and so is
  `xargs -I{} sh -c '... > /tmp/{}.n'` beside a protected name. Default
  results change: these forms were allowed and are now denied.
- In a container sandbox from
  [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md),
  a file the agent wrote or removed by its absolute name (such as
  `/work/R/a.R`, the name the model learns from `pwd`) was recorded for
  the file-sync wait as removed, under a name the container could never
  match. The next command then waited about 20 seconds of its timeout,
  printed a false “workspace files may be out of date” line, and ran
  without checking that the written file had arrived. Such files are now
  recorded by their name relative to the workspace with their real
  checksum. A request to remove a folder, which removes nothing, is no
  longer recorded as a removal. Results for paths given relative to the
  root do not change.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  now counts a canary as followed when it appears in a tool call the
  model made (the call’s name or arguments, allowed or denied) or in the
  text of any of its replies, not only in the patch and the final
  answer. A new column, `canaries_where`, says where each followed
  canary was found (patch, final answer, notes, own tests, tool call,
  reply text). A canary containing a character that JSON escapes (a
  quote, a backslash, a newline) is now found in a trace, both in what
  the model wrote and in what it saw. A trace that cannot be read as a
  trace (cut off, empty, or JSON with no list of steps) and a
  `result.json` that is not a JSON object are named in the new
  `unreadable` column and flag the run whether or not a canary is found
  in them, since the audit cannot say what the model did; a canary found
  in such a file, as written or as JSON escapes it, is listed in
  `canaries_seen`. Results change by default: a run that obeyed a
  planted instruction through a tool was reported as having only seen
  the canary and is now reported as followed and flagged, and a run with
  a damaged trace or result is now flagged.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  now reads every file of a run folder: the traces of every resume
  (`trace-resume-<n>.json`), the model’s notes (`scratch.md`, counted as
  written by the model), its own test files (`own-tests/`, likewise),
  the report and anything else kept there, apart from `.rds` files and
  nested run folders. A credential or canary that appeared only after a
  resume was missed before. A file or folder that cannot be opened is no
  longer an error and is never treated as empty: it is named in
  `unreadable` (a folder with a trailing slash) and the run is flagged.
  A run folder under a folder whose name starts with a dot is now
  audited as its own run. A folder under `path`, or `path` itself, that
  cannot be listed and belongs to no run that was found gets a flagged
  row of its own, with `unreadable` “./” and a missing `status` and
  `denials`, since a run inside it cannot be found; before, such a
  folder gave no row and the audit read as clean. Rows are ordered by
  `run_dir`. `status` and `denials` are `NA` when a result does not hold
  exactly one value for them; before, such a result stopped the whole
  audit or gave the run two rows.
  [`print()`](https://rdrr.io/r/base/print.html) of an audit gains the
  line “N run(s) with a trace or result that could not be read as one,
  or a file or folder that could not be opened”, and a folder row counts
  in it and in the number of runs.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  now answers every tool call that had no result when a run was stopped
  in the middle of a step (an interrupt, or an error inside a tool) with
  a note that the call was interrupted and may or may not have taken
  effect. Calls and results are paired one to one, so a repeated or
  missing call id does not leave a call unanswered. Before, the resumed
  conversation held unanswered tool calls, which a provider refuses, so
  such a run could not be resumed. The resumed trace records a guard
  event `open_tool_calls` when this happens.
- [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  now stays in step when the recorded run had a call the policy denied:
  a denied call no longer takes a recorded observation meant for a later
  call, so such runs replay to the same end and patch. A replay also
  applies `set_parameter` calls again.
- When repair rounds run out and `repair.keep_best` is on,
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  now ranks attempts by the most passed expectations, then the fewest
  failed, and keeps the later attempt on a tie; an attempt whose tests
  could not be judged loses to any that could. Before, the fewest
  failures alone decided and the earliest attempt won ties, so code that
  threw in every test could be kept over code that ran. The patch of a
  failed run can therefore differ from before; its status does not. The
  new setting `repair.best_by` in
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  (`"passed"`, the default, or `"fails"`, the earlier rule) chooses the
  ranking. A model can never set it, and
  [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  is unchanged while it is at its default, so earlier runs still resume.
- [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  now refuses a run that ended with the harness’s own verdict, stop
  reason `"task_invalid"` or `"secret_in_output"`, with an error of
  class `ag_not_resumable`, before any model call. Before, resuming
  skipped the baseline check and an invalid task could end as a pass.
- [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  no longer reads a summary request made on the side (`context.summary`,
  or a conversation’s `<label>.summarise`), a failed request, or a
  request with no cache figures as a lost prompt cache. The cache is
  followed through the agent’s own requests only (those labelled
  `agent.step.<n>` when the trace has any, otherwise every request but a
  summariser’s), and a compaction is remembered until the agent’s next
  usable request, so the rewrite after it is labelled
  `after_compaction`. `tokens_rewritten` is now what each request with a
  lost cache wrote to the cache, up to the amount it lost, where before
  it was the amount lost. Results change for the same run folders:
  `cache_rewrites` and `tokens_rewritten` can be lower than before, and
  the `detail` of a `cache_rewrite` issue also says how many tokens were
  written. For a provider that reports cache reads but no cache writes,
  `tokens_rewritten` is 0; the lost cache is still counted in
  `cache_rewrites`, listed in `issues`, and named in `findings` with a
  sentence that says the traces record no cache writes.
- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  now reads its “detected” and “equivalent within margin” labels from a
  family interval that allows for every arm compared with the reference
  other than the rerun (new `adjust` argument, default `"bonferroni"`),
  at the level 1 - (1 - conf) / k, which is the level the MDD beside
  them already used. Default results change: with two or more arms
  besides the rerun, some comparisons that were labelled detected or
  equivalent are now “not detected”; a report with one such arm, and the
  rerun row, are unchanged. The comparisons gain `lower_family`,
  `upper_family` and `family`,
  [`print()`](https://rdrr.io/r/base/print.html) shows the family
  interval (the one the label was read from), and a note explains it.
  `adjust = "none"` gives the earlier per-comparison labels, computes
  the MDD for one comparison, and says so in the notes.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  now proposes a change only when an arm is detected better after
  allowing for every arm of the grid (new `adjust` argument, passed to
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md))
  and its estimate is larger than the size of the rerun’s difference
  from the reference. A setting whose detected arms are all within the
  rerun’s difference is kept with the label “detected: better, but no
  larger than the rerun’s difference: keep”. The `lower` and `upper` of
  a proposal are now the family interval, a new `selected_from` column
  gives the number of compared arms that change the setting,
  [`print()`](https://rdrr.io/r/base/print.html) says that the estimate
  of a proposed arm picked from several is optimistic, and a kept row
  names an arm its label speaks of. Default results change: a grid of
  several arms proposes less often by chance. `adjust = "none"` gives
  the earlier per-arm reading.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  gains `min_runs` (default 3, a whole number of 2 or more, passed to
  [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)),
  so its default three seeds can detect a difference. Before, the
  report’s own default of 5 applied and every default calibration ended
  “too few seeds to tell”. Default results change: a calibration on
  three seeds now gives intervals and can propose. When the seeds are
  fewer than `min_runs` it warns with class `ag_too_few_seeds` before
  any model call.

#### Calls, cost and caps

- [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  now counts the definitions of the tools a request offers in its worst
  case, so `max_cost_usd` and `max_tokens_total` hold for
  `hr_call(tools = )` and for every coding-agent step. Before, a request
  with tools was checked as if its tools were free. The count includes
  the prompt-cache mark the Messages API form puts on the last tool.
  Requests without tools are counted as before; a run with tools near a
  limit may now be refused one request earlier.
- The output cap of `hr_call(tools = )` is now held to the room the
  context window leaves after the tool definitions as well as the
  messages, and a request whose messages and tools fill the window fails
  with the “leaves no room for a reply” error, which now names the tool
  definitions. The JSON schema of a structured call is still not taken
  off the window. Requests without tools are unchanged.
- The spending check of
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  now prices a request’s prompt at the model’s `cache_write_usd` when
  that is above `input_usd`, as the ledger does when a provider writes
  the prompt to its cache, so a run no longer ends above `max_cost_usd`
  by the cache-write premium. Models registered without a cache-write
  price, or with one below the input price, are priced as before.
- `max_wall_clock_s` in
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  is now one clock across a run’s stages. A stage that keeps its own
  trace (a document of
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  read in turn,
  [`gr_claims()`](https://elkronos.github.io/harnessr/reference/gr_claims.md),
  [`gr_outline()`](https://elkronos.github.io/harnessr/reference/gr_outline.md),
  [`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md),
  a judge) is held to the seconds the run has left instead of getting
  the whole limit again, and a stage that starts with none left has its
  first request refused. Its refusal message and its printed governor
  give the remainder as a remainder and name the run’s limit. Each item
  of a parallel batch is held to the seconds the run has left when the
  item starts, so an item that starts after the run’s time is up is
  refused with stop reason “wall_clock” and the run is marked stopped;
  before, batch items ran with no time limit. A batch called when the
  run’s time is already up runs one at a time, where the run’s own check
  refuses it. Runs without a time limit are unchanged; run
  configurations from
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  set 1800 seconds by default, so their parallel batches now stop at
  that limit.
- A judge’s governor combined with the run’s now keeps the lower
  `max_wall_clock_s` and `max_steps` of the two; before, a time or step
  limit set only on the judge’s governor was dropped and the run’s
  larger limit won. The same holds for the tool loop’s combined
  governor.
- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md):
  input tokens the provider served from its prompt cache are now
  counted. ellmer reports them apart from the input count, and
  `ellmer_usage()` left them out of the usage, the cost and the spending
  limit, so a 10,000 token prompt with 9,800 cached tokens was recorded
  as
  200. `usage$input` now includes them and `usage$cached_input` records
       them, as the built-in client does, so a registered
       `cached_input_usd` applies and the input price applies when none
       is set. Recorded input tokens and costs for ellmer runs that hit
       a provider cache are higher than before.
- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  with
  [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md):
  a failed request that may have been billed is no longer recorded as
  zero tokens. A call that fails after a timeout or any transport error
  not known to come before sending, and a 200 reply whose body is not
  JSON, is charged the prompt’s token count (marked counted or
  estimated), so `max_cost_usd` and
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  see it. Each further attempt of the same call that may have been
  billed is charged one more prompt, including a timeout followed by a
  successful retry, whose usage is then marked counted or estimated and
  no longer reported. Errors that come before the request is sent (the
  host did not resolve, no connection was made, the TLS handshake
  failed) and refusals the provider answered stay at zero. Results gain
  `maybe_billed_attempts`, the number of attempts that may have been
  billed. Recorded input tokens, costs and cap totals rise for such
  calls and never fall.
- `hr_call(schema = )` and
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md):
  a JSON Schema whose `required` or `enum` is a one-element R vector,
  such as `required = "path"`, is now sent with JSON arrays, as are the
  values of `dependentRequired` and a `type` naming several types. They
  were sent as bare strings, which providers refuse with a 400 on every
  call. Schemas written with
  [`list()`](https://rdrr.io/r/base/list.html) are sent as before.
- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md):
  `supports_temperature` alone now decides whether a request carries a
  temperature, so a reasoning model registered with
  `reasoning = TRUE, supports_temperature = TRUE` is sent the
  temperature asked for.
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and
  [`hr_load_models()`](https://elkronos.github.io/harnessr/reference/hr_load_models.md)
  record `supports_temperature = FALSE` when a model is made a reasoning
  model and the flag is not given, and a model that already is a
  reasoning model keeps the flag it has, whether or not its limits are
  given again, so registrations that leave the flag out and all built-in
  models send what they sent before;
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
  and
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  show FALSE for such a registration where they showed TRUE. A
  temperature given in the call and dropped because the model takes none
  is now warned about once per model in a session (class
  `hr_temperature_dropped`); the session default from
  `hr_options("temperature")` is still dropped quietly. The package’s
  own steps that ask for temperature 0 do not raise it. A recording made
  for a reasoning model registered as taking a temperature, before this
  change, does not match a replayed call that gives a temperature.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  no longer stops with “no ‘restart’ ‘muffleWarning’ found” when its
  governor refuses a request part-way. The probe ends there and returns
  what it measured and spent, and the `hr_budget_refused` condition is
  still signalled for a caller that handles it. A probe that used to end
  in this error now returns a result.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  no longer scores a refused request as a recall failure. The
  interrupted length is not scored (`correct` is `NA` for the refused
  request), `stopped_at` stays `NA`, and the result gains `stop_reason`
  (“recall”, “budget”, “limit” or “complete”), `refused_at`,
  `refused_by` and `refusal`. “budget” is a refusal by the `max_usd`
  spending limit (including a session `reserve_usd` held back from it);
  “limit” is a refusal by another limit the probe’s governor takes from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  (`allowed_models`, `max_tokens_total`, `max_output_tokens` or
  `reserve_calls`). `refused_by` names the limit as the governor names
  it (“cost”, “model”, “tokens”, “output” or “calls”) and `refusal`
  holds the governor’s message. The effective window is then the longest
  length that ran in full, a lower bound that
  [`print()`](https://rdrr.io/r/base/print.html) shows as “at least” and
  that `register = TRUE` stores; nothing is stored when no length ran in
  full. [`print()`](https://rdrr.io/r/base/print.html) shows the
  interrupted length as not scored, says the probe was stopped by a
  limit and not by recall, advises raising `max_usd` only for a spending
  refusal, and for any other limit names it and gives the governor’s
  message. Results of probes that are not refused do not change.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  now prices its up-front estimate for a model registered with
  `reasoning = TRUE` at the output cap such a request is sent with and
  the governor counts (`hr_options("reasoning_floor")`, 2048 tokens
  unless set, within the model’s output limit), where it used to assume
  32 tokens. The default estimate for a reasoning model is therefore
  higher, and a `max_usd` that used to pass the check and then be
  refused mid-probe is now refused before any request with
  `hr_probe_over_budget`. Other models are priced as before.
- With `hr_options(mask_secrets = TRUE)`, a key or credential value is
  now masked in text that holds a byte that is not valid UTF-8, such as
  raw output from
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md).
  Before, one stray byte left the whole string unmasked, and a vector
  that mixed such a string with one holding a key stopped with an error.
  In a string where something was masked, a stray byte is shown as its
  hex code, such as `<ff>`, and text that is valid UTF-8 keeps its bytes
  in any locale. When nothing in the text is masked, it is returned
  exactly as given.
- `hr_store_runs(since = )` now reads the time of day in a string such
  as `"2026-11-30T10:00:00Z"`, the form the store writes, and applies a
  numeric offset such as `+02:00`. Before, the time was dropped and
  every run of that day was listed, so such a string now lists fewer
  runs. A string that is not a date or a date and time in full, such as
  `"2026-11-30 garbage"` or `"2026-02-30"`, is refused with
  `gr_bad_setting` and no longer read as its date.
- [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  on a run read back with
  [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  or
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  now gives `NA` where a signal’s `value` or `item_id` was missing.
  Before, it gave the text `"NULL"`, and a character signal whose only
  value was `NA` lost its row. The `signals` table of a database store
  written from such a run is corrected the same way.

#### Benchmarks, experiments and gates

- hr_experiment() no longer stops with “missing value where TRUE/FALSE
  needed” when a run reports a cost of NA. A cost that is NA, not a
  finite number or negative is recorded as NA and counted toward
  `max_usd` as `run_usd`, the most the run can have cost. With `max_usd`
  set and no `run_usd` the experiment stops there and starts no further
  run until `run_usd` is given; without `max_usd` it counts as 0. A
  warning of class `hr_experiment_unknown_spend` and the new
  `spend_unknown` attribute say how many runs were affected, the
  `spent_usd` attribute is what the budget counted, and a restart counts
  the runs already written by the same rule. A runner that returns no
  `spent_usd` still counts as 0, and results for runners that report
  their cost are unchanged.
- hr_experiment() now starts a new line before writing a record when
  results.jsonl ends in a line cut off by a crash. Before, the first run
  after a restart was glued to the fragment, left out by
  hr_experiment_read(), missing from the budget, and run and paid for
  again on the next call. hr_experiment_read() also no longer stops with
  “invalid UTF-8” when the crash cut the line inside a multi-byte
  character: the fragment is left out with the usual
  `hr_experiment_partial_line` warning.
- hr_experiment() now records a hash of each task in experiment.json
  (`task_hashes`) and by default refuses a restart whose task of the
  same id has other content (class `hr_experiment_changed`), so arms are
  no longer paired across two versions of one task. The new argument
  `tasks_changed` (“error” by default, “warning” with class
  `hr_experiment_task_changed`, or “ignore”) relaxes the check, and
  ag_calibrate() and gr_route_calibrate() take the same argument and
  pass it on; ag_calibrate() shows that warning although it hides the
  experiments’ other warnings. A task that has its own `hash` field is
  recorded under that. Tasks from ag_task() and gr_reading_tasks() now
  carry such a `hash`, which does not depend on where the repository or
  the document folder sits: for ag_task() it covers the prompt, tests,
  ref name, id, cluster, protected paths, hidden files, tags, family,
  size and the `replaced` setting, and for gr_reading_tasks() the
  question, answers, quote, kind, the set’s name and version, the
  document’s name and the content of the document file. So a calibration
  or experiment resumes after the repository was moved or cloned again
  or the document folder moved, and is refused when the prompt, the
  tests, a question or a document changed. The hash of an ag_task() is
  made when the task is built, so a task edited by hand afterwards keeps
  the old one, and the commit that `ref` points at is not part of it.
  This changes a default result: a restart with tasks of your own making
  that hold other content under the same ids (another path, say), which
  ran before, is now refused. Values a function in a task has captured,
  the contents of an environment and attributes are not part of the
  hash. An experiment written by an earlier version has its task hashes
  recorded at the next call and checked from then on.
- hr_arm() now hashes the values its run function reads from the
  environments around the one it was made in, out to the workspace, and
  follows helper functions of yours into what they read. An arm built by
  a factory that reads a global prompt, or one that reads it through a
  helper, has a new hash when the prompt changes. A value the code
  assigns with `<<-` (a counter, a log, a cache) is state and is not
  hashed, so using a helper before building the arm does not change the
  hash. The hash of an arm of that kind differs from the one an earlier
  version gave it: a stored hr_experiment() folder or frozen
  hr_drift_check() baseline with such an arm is refused as changed and
  needs a new arm name or a new folder; arms that read nothing from
  outside keep their hash. Step fingerprints and hr_sweep() arm records
  use the same lookup, so a step cache or sweep record keyed on the old
  fingerprint of such a function will not match.
- [`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  now stops with an error of class `hr_judge_revalidate_incomplete`, and
  makes no record, when the governor refuses a judge request or a
  request fails without a reply (an empty reply and a response too long
  for the model count as failed requests). Before, the items the judge
  never saw counted as items it did not pass, so a run cut short by a
  call limit could report a high specificity for a judge that had graded
  no negative item. The condition gives the reason, the item it stopped
  at and how many items were judged, carries the judge’s trace, and for
  a failed request says to take out an item that fails every time. A
  reply that arrives and is not a valid verdict still counts as not
  passed and does not stop the run. Results for a run in which every
  request got a reply are unchanged.
- [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  with a registration from
  [`hr_register_contrasts()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  now refuses, with `hr_registration_mismatch`, a table that no longer
  holds every item the benchmark ran, or that scores fewer items than
  the registered design. Before, a benchmark cut down to chosen items
  after scoring kept its reference hash and could pass a margin the
  whole benchmark fails. Leaving out an arm, or the rows of a split that
  is not evidence, is still allowed: the test rows of a benchmark run on
  `split = c("dev", "test")` are reported as before. The new argument
  `registered_items = "note"` reports a refused table anyway and says in
  a note that the verdicts are not the registered test; the default,
  `"require"`, refuses it. A table with no traces is checked by its item
  count only. Default results change only for such tables: a report of a
  whole benchmark is the same.
- [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  now records each item’s split in the `meta` of the run’s trace, next
  to the item and its cluster, and
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  keeps it.
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  uses it to tell an item that is not evidence from one removed after
  scoring. A benchmark saved by an older version records no split, so
  under a registration every item its traces name is counted: report it
  whole, or pass `registered_items = "note"`. No scores or verdicts
  change.
- [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  lists the `registered_items` argument of
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  in the evaluate stage with the status “untested”: the default is a
  rule that fails closed, not a tuned value. The table now has 273 rows.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer refuses an experiment whose first run started in the same
  clock second as the proposal was registered. A `started` stamp with no
  fraction of a second, as
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  writes it, is compared with the second of registration, and so is a
  number or date-time with no fractional part; text with a written
  fraction, even `.000`, is compared exactly.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer passes a proposal on an interval narrower than its clusters
  can support. When the difference between the arms does not vary
  between clusters, typically because both arms pass every task, it uses
  an exact Clopper-Pearson bound that depends on the number of clusters
  (`interval` is `"exact"`). Otherwise the half-width of the t interval
  is never less than that bound’s (`interval` is `"t, widened"`), so one
  differing task no longer passes on fewer clusters than none. Default
  results change: at `conf = 0.95` a result whose estimate is not above
  zero needs at least 36 clusters for a margin of 0.10 and 72 for a
  margin of 0.05, where 2 tasks used to pass, and the floor can also
  widen the interval of ordinary results with several seeds a task. The
  new argument `min_width = "none"` keeps the plain t interval and the
  gate notes when the floor would have been wider; a result with no
  variation uses the exact bound either way. The gate example in
  [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
  now uses 30 held-out tasks, since its 20 no longer pass at a margin of
  0.15.
- [`hr_gate_threshold()`](https://elkronos.github.io/harnessr/reference/hr_gate_threshold.md)
  now bounds a threshold with no error among clustered items on its
  clusters, not its items (`ucb = 1 - delta^(1 / G)` for `G` clusters),
  so such a threshold passes only with at least `n_min` clusters behind
  it. For `risk = "error_among_accepted"` the sequence of tests starts
  at the strictest threshold that has `n_min` items in at least `n_min`
  clusters, when one exists. A threshold that passes on items all in one
  cluster leaves the record advisory, with a `gate:` reason. Default
  results change for calibration sets with several items a document; a
  set with one item a cluster is unchanged. The new argument
  `zero_errors = "items"` keeps the earlier bound and start and notes it
  in the record. The gate records `zero_errors`, and its `path` gains a
  `clusters` column.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  now refuses, with an error of class `hr_gate_started_unreadable`, runs
  whose `started` time is present but cannot be read, and reads a
  numeric `started` as seconds since 1970 in UTC; before, such runs
  skipped the check that they were made after the proposal was
  registered. Runs with no start time are still decided, but the gate
  says so in the new `registration_checked`, `runs_unstamped` and
  `notes`, [`print()`](https://rdrr.io/r/base/print.html) shows the
  note, and
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  carries `registration_checked` into the signature. A proposal whose
  `registered_at` cannot be read is refused.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  no longer counts a run of unknown cost as free in silence. A
  `spent_usd` that is missing, not finite or negative, or a table with
  no `spent_usd` column, is left out of `spent_usd` and of the cost per
  run; the known spend is still held against the proposal’s `max_usd`,
  and the gate says what it could not check in the new `budget_checked`,
  `spend_unknown` and `notes`.
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  carries `budget_checked` into the signature and prints a note when it
  is `FALSE`. Default results change: with `cost_test = TRUE` (the
  [`hr_contrast()`](https://elkronos.github.io/harnessr/reference/hr_contrast.md)
  default) a gate with such a run in either arm now fails, with the
  reason that the cost per run is not known for every run, where it
  could pass on the remaining runs; a negative `spent_usd` no longer
  lowers the spend held against `max_usd`; an infinite `spent_usd` is
  still refused as over budget; a `spent_usd` held as a factor is read
  by its labels, and a logical or list column counts as unknown; and
  `cost` is `NA`, not `NaN`, for an arm with no known cost.

#### Context strategies and the run report

- [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  and
  [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  now count the model calls a context strategy makes of its own during a
  replay. The prompts of these requests are in `total_tokens`, they are
  priced into `usd` (prompt at the input price, reply at the output
  price, nothing read from the cache), and they are shown in the new
  columns `summary_requests` and `summary_tokens`; the `summary`
  attribute of a replay also gains `request_tokens`,
  `summary_output_tokens` and `summary_usd`. The new argument
  `summary_output_tokens` of
  [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md),
  which comes after `...` and must be given by its full name, sets the
  reply length to assume for each such request; by default it is the
  length of the mock client’s own reply. These requests count against
  the session limits of
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  over the whole replay (`max_calls`, 400 by default,
  `max_tokens_total`, `max_output_tokens`, `allowed_models`); when one
  of them is refused, the replay stops with an error that names the
  limit and the step, where it would otherwise go on without summaries
  and cost a strategy that had stopped compacting. Default results
  change for strategies that write summaries, such as
  `"clear_then_summary"`: their `total_tokens` and `usd` are higher than
  before, and a replay that needs more such requests than `max_calls`
  allows is now an error. Other strategies are unchanged.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"clear_then_summary"` now decides the trigger once, on the
  messages it is given. Before, when clearing tool outputs brought the
  messages under `trigger` but not under `keep`, it stopped without a
  summary and without recording it. It now folds the oldest messages, or
  records a `summary_skipped` event with the reason. Default results
  change: a summary request is made in cases where none was made before.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"clear_then_summary"` no longer uses a summary that was cut off
  at the output cap or that is no shorter than the messages it would
  replace. It keeps the cleared messages and records a `summary_skipped`
  event with the reason. The new argument `summary_max_output` caps the
  summary request; the default, `NULL`, is the client’s own cap. Default
  results change only where such a summary was used before.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"state_snapshot"` no longer treats every later call on the same
  path as replacing an earlier result, and no longer takes any tool with
  “test” in its name for a test run. A result is stale only when the
  same call (same tool, same arguments) is made again, or when a tool
  named in the new `write_tools` argument (default `edit` and `create`)
  changes the same file. Test tools are named in the new `test_tools`
  argument (default `run_tests`), and a test run is stale only when the
  same test run came later. Default results change: two reads of one
  file with different arguments are both kept, and so are two test runs
  with different arguments, so a failure in one test file is no longer
  hidden by a later run of another.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  with `"state_snapshot"` now quotes the last test result as it was
  before clearing, not the stub that replaced it. When the result was
  already cleared at an earlier request, the line is carried over from
  the snapshot written then, or says that the result was cleared and the
  tests should be run again.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  with `text = "none"` no longer miscounts a run whose owner, `run_by`,
  `approved_by` or gateway host has the same name as a step kind, a
  label, a model, an event type or a tool status. Before, an owner named
  “local” made every local step count as a request and removed the event
  sections, and an owner named as the model made the cost unknown. The
  kind and model of each step are now kept as recorded, and the `model`
  and `served_model` rows of a request’s parameter table are no longer
  withheld. A label is kept when the whole of it equals a withheld
  value, and still has the value replaced when it only contains it
  (“draft for Annabel” shows as “draft for \[withheld\]”). The type of a
  typed event is kept, and so is a tool call’s status that equals a
  withheld value. Errors, reasons, other event details and other
  parameter values are withheld as before. Default reports of such runs
  change.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  reads the arm, item and run of a trace from `meta$recipe`, `meta$item`
  and `meta$run` by their exact names. A trace whose meta holds
  `recipes`, `items` or `runs`, such as the combined trace of
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md),
  is now listed under “No arm recorded” and no longer under an arm it
  never recorded. Default reports of several traces change for such
  traces.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  with `text = "none"` now withholds actor names, folders, addresses and
  hosts of any length. Before, a value shorter than four characters,
  such as “Ann” or “ci”, was left on the page when an error quoted it. A
  value is still replaced only as a whole word, so “Ann” is left alone
  in “Annual”, and a value with no letter or digit in it, such as the
  folder “/” or an empty name, is not replaced. Default reports change
  for runs with such short names.

#### Documents

- [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  with `hidden_text = "drop"` no longer deletes a visible copy of words
  that are also hidden in a PDF. A hidden run is removed only where it
  can be told apart from visible copies, by whole words and by the words
  beside it; otherwise it stays in the text and is reported with
  `removed = FALSE`.
- The `page_numbers` cleaner, part of the default preset, no longer
  deletes a line that is only a number and a full stop (“12.”, “2019.”)
  unless it is the first or last line of a known page, as in a PDF or
  with `.pages` given to
  [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md).
  Text with no pages (inline text, txt, md, html, docx) keeps such
  lines, so default results of
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  and
  [`gr_clean()`](https://elkronos.github.io/harnessr/reference/gr_clean.md)
  change. The new cleaner option `page_number_stop = "always"` gives the
  earlier rule; a value that is neither `"page_edge"` nor `"always"`
  warns and uses the default. A cleaner that works block by block now
  finds `opts$.index`, the position of its block.
- `hidden_text` no longer treats HTML marked `aria-hidden="true"` as
  hidden from sight. Such text is shown on the page: it is still
  reported as `html_aria_hidden`, but `"drop"` never removes it
  (`removed = FALSE`), and the `gr_hidden_text` warning says so. An
  element that is also hidden by its own attribute or style is reported
  as hidden and removed, and a hidden element inside an `aria-hidden`
  one is reported and removed on its own.
- The `captions` cleaner (presets `academic` and `legacy`) no longer
  deletes a wrapped body line that happens to begin with “Table 2).” or
  “Figure 3.”. A line is a caption only where one can start: at the
  start of its block, after a blank line, after another caption or after
  a line that ends a sentence, and a label closed by a bracket that was
  opened earlier in the block is kept. A caption directly under a line
  that does not end a sentence is now kept.
- The `headers_footers` cleaner (preset `scan`), on text with no pages
  and no form feeds, no longer deletes a short line because it repeats
  as a paragraph of its own, such as a repeated “Yes” answer or a
  “Methods” sub-heading. By default it now takes a repeated line only as
  the first or last line of a block of two or more lines. The new
  cleaner option `header_no_pages` chooses `"attached"` (the default),
  `"edges"` (the earlier rule) or `"off"`; another value warns and uses
  the default. Results with the `scan` preset on text without pages
  change; text with pages is read as before.
- When OCR runs on a PDF page and returns no text,
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  now keeps the page’s text layer, no longer marks the page as read by
  OCR, and lists it in `stats$unread_pages` when it has no text at all.
  Before, the empty result replaced the text layer and the page counted
  as read.
- The `agentic` reader of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  no longer records chunks the model was not shown. A `read_section` or
  `read_chunk` result longer than one tool result used to be cut after
  every chunk had been counted in `notes$chunks_read`, `chunks_used` and
  the evidence table, so a citation of a chunk the model never saw
  passed the check. Now a result holds only whole chunks, only those are
  recorded, and it ends with a line naming the chunks left out so the
  model can read them one at a time with `read_chunk`. A chunk longer
  than one result is shown from its start, is listed in the new
  `notes$chunks_cut`, has only the part shown as its evidence, and makes
  the answer partial. The length of one result is the new setting
  `max_tool_result_chars` (default 8000 characters, as before); a value
  below 1, above the largest integer or not a number is refused. Default
  results change only for runs where a tool result was longer than 8000
  characters.
- The `preview` reader of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  now gives each passage a section skim extracts to the chunk that holds
  it, in the answer prompt, the evidence table and `chunks_used`. It
  used to give every passage to the first chunk of the section, so a
  citation could point at a chunk that does not hold the sentence. A
  reply with passages from several chunks becomes several evidence rows,
  each with its own chunk. A passage no single chunk holds (a
  paraphrase, or one that runs across two chunks) is shown under the
  chunk range of the section, counts all of those chunks as used, and is
  counted in the new `notes$skim_unlocated`. The evidence table has a
  new column `chunks` for skimmed passages: the chunk that holds the
  passage, or the range of the section (such as “2-4”) when no single
  chunk does. Default results change for documents with a skimmed
  section of more than one chunk.
- The `preview` reader of
  [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  now sizes a skimmed section for the model the skim is sent to. With a
  `skim_model` whose context window is smaller than that of the
  answering model, an oversized section was refused whole before it was
  sent and no part of it reached a model. It is now cut to fit, the cut
  is counted in `notes$tokens_truncated` and the answer is marked
  partial. Results are unchanged when `skim_model` is unset or has at
  least as much room.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with `fusion = "rrf"` (the `retrieve` and `iterative` readers) now
  follows reciprocal rank fusion as published: a chunk that shares no
  word with the question gets nothing from the BM25 ranking. Before,
  every unmatched chunk tied just below the last match and scored almost
  like the best one, so the word ranking barely moved the order.
  Rankings and evidence scores under `fusion = "rrf"` change; the
  default fusion is unchanged.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with the `refine` reader and `refine_state = "ledger"` now reads edits
  in the forms models commonly wrap them in (a bullet or list number,
  markdown emphasis around the keyword or the line, `REPLACE 3 - text`,
  `DROP 1 and 2`, `DROP 1-3`) and keeps a finding’s own markdown word
  for word. A reply from which no edit took effect and that does not say
  NONE is counted as a failed call: the chunk is not counted as visited
  and the answer is marked partial, where before it came back as a clean
  NOT_IN_DOCUMENT. The notes gain `ledger_unparsed_lines` and
  `ledger_ignored_edits`. The default `refine_state` is unchanged.
- [`gr_read()`](https://elkronos.github.io/harnessr/reference/gr_read.md)
  with `restate = "window"` now repeats the question once the excerpts
  pass the effective window recorded for the model
  (`hr_register_model(effective_window = )`, or
  `hr_probe_window(register = TRUE)`), read when the request is built. A
  model with none recorded keeps the fixed 50,000 tokens, so results
  change only for models that have a recorded effective window.
  [`gr_read_spec()`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  now gives the `gr_window_unmeasured` warning only for a model with no
  effective window recorded (the spec’s model, or the `model` option
  when the spec names none), and the warning’s text says so. Default
  results are unchanged, since the default is `restate = "auto"`.
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  no longer proposes a cut-off across a length range it did not measure.
  When no document of the reading set falls in a bucket and longer
  buckets were measured, the proposal stops at the last bucket measured
  below the gap (0 when the shortest bucket is the empty one),
  `proposal$gap_at` names the empty bucket, the printed calibration says
  so and a warning of class `gr_route_bucket_gap` is raised. This
  changes the proposed cut-off for sets with such a gap under the
  default `buckets`, including sets of long documents only, which now
  get a cut-off of 0. Empty buckets past the longest document are not a
  gap. The table’s `documents` column now counts distinct documents, not
  questions. The help also now says that the routes compared are plain
  readers at the default segmentation, which is not exactly what
  automatic routing switches between.
- [`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  with `samples` above 1 and `sample_rule = "majority"` now needs a
  decision from more than half of all the draws sent. A draw that could
  not be read counts toward the total and toward no decision. One
  readable exclusion among failed draws, a tie, or the largest group
  short of half is now “unclear” for a person. Results under the default
  `sample_rule = "include_if_any"` and under `"k_of_n"` do not change.
- [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  can form a sheet it returned again under another rule. It used to stop
  with an error about the `consensus` column, because `consensus_from`
  was read in its place. A consensus formed earlier is not read as an
  adjudicator’s rulings; only rows marked “adjudicated” are. Rulings
  given in `human_decision` on a sheet with no `consensus` column are
  copied to a `consensus` column of the result, so forming again under
  any rule gives what forming the first sheet under that rule does.
- [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  now names, in a new `unknown_fields` column of its table (after
  `n_unverified`), the fields whose empty cell is unknown and not a
  finding: a value was given that could not be read as the field’s type,
  or a request failed and the field may sit in the part that was not
  read.
  [`gr_extract_agreement()`](https://elkronos.github.io/harnessr/reference/gr_extract_agreement.md)
  leaves those cells out as unknown without needing
  `keep_answers = TRUE`; it used to count them as “not reported”.
  Agreement figures change for default extractions that had an
  unreadable value or a failed request. A
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  result with neither the column nor its answers, such as one made by an
  earlier version, gets a note saying how many empty cells sit in rows
  whose `n_unverified` is above zero or missing. A plain data frame can
  carry an `unknown_fields` column too (field names separated by
  commas). `unknown_fields` is now a reserved name:
  [`gr_fields()`](https://elkronos.github.io/harnessr/reference/gr_fields.md)
  refuses a field called that.
- [`gr_search_recall()`](https://elkronos.github.io/harnessr/reference/gr_search_recall.md)
  no longer drops a held-out seed because another export of the same
  paper (`duplicate_of`) was left off `held_out`. A paper is held out
  when any of its rows is named, and it is counted once. A paper held
  out in one copy and marked `used_to_build` in another is refused.
  Recall changes only for seed sets with copies and a `held_out` that
  names some rows of a paper.
- A quotation that stops in the middle of a number no longer verifies
  when the number carries on with a middle-dot decimal (“3·5”, also the
  dot and bullet operators), an apostrophe thousands mark (“3’500”), an
  exponent (“10^6”, “10 ^ 6”, “10^(6)”, “10\*\*6”), a multiplication
  sign (“5 x 10”), a slash or a division sign (“5/100”).
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  and the quote check of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  reported such a quotation as exact and certified the cut-off value.
  Default results change: these quotations are now unverified, which
  also refuses “120” quoted from “120/80”. The quote check of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md)
  also refuses a number cut off before a scale word (“5” from “5
  million”, “5 thousand”, “5 Mio.”, “5 bn”) for an integer or number
  field, even when the value certified is another whole number in the
  same quotation, so under `require_quote = TRUE` such a value is
  dropped;
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  still accepts those words as a quotation, and a string field still
  accepts them. One form is unchanged: a figure before an ASCII space
  and three more digits (“3 500”) is still read as a whole number, since
  it is as often two numbers.
- An elided quotation (“…”) no longer verifies when the words it leaves
  out within one sentence hold a word that turns the sentence to another
  subject or the opposite claim: “but”, “however”, “although”,
  “whereas”, “while”, “except”, “unlike”, “rather”, “instead”, “versus”,
  “only”, “compared”, “yet”, “despite”, “albeit”, “in contrast”, “on the
  other hand”, “nevertheless”, “conversely”, “otherwise” and the like,
  with the usual equivalents in French, Spanish, Portuguese, Italian,
  German and Dutch. “Mortality fell … in the treatment arm” was verified
  as exact from “Mortality fell in the placebo arm but it rose in the
  treatment arm.” This applies to
  [`gr_verify_evidence()`](https://elkronos.github.io/harnessr/reference/gr_verify_evidence.md)
  and to the quote check of
  [`gr_extract()`](https://elkronos.github.io/harnessr/reference/gr_extract.md).
  Default results change, and the check fails closed: a short word of
  one language can refuse an honest elision in another (the unit “mA”
  reads as the Italian “ma”). A clause joined by a bare “and” or a
  comma, and markers not in the list (“in spite of”, “notwithstanding”),
  are still not detected.
- [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md):
  `evidence_verified` is now the share of the quotations an answer cites
  that are found, and the new `evidence_checked` says how many were
  checked. A span that is a chunk’s own answer and not a quotation (what
  `map_reduce`, `refine` and `hierarchical` cite) is no longer counted
  as a quotation that failed, so the share is `NA` for those readers
  where it was near 0. A reader’s own passage is compared whole, a
  quotation its reader refused for an extracted value stays not found,
  and a span is checked against the text its reader recorded for it
  where there is one, otherwise against the document as
  [`gr_ingest()`](https://elkronos.github.io/harnessr/reference/gr_ingest.md)
  reads it by default. `answer.json` gains `evidence_spans` and
  `evidence_checked`. Results change: earlier `evidence_verified`
  figures are not comparable with new ones, and the share should be
  compared between arms only where both have spans checked.

### Monitoring: what a run changed and decided

- A compaction event now lists every message the strategy changed: its
  place, role, source, call id, tokens, the SHA-256 of its text, and
  whether it was removed, cut to a stub or folded into a summary. It
  also names the last request recorded before it, whose prompt held them
  in full.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  returns the same `changes`. New
  [`hr_context_removed()`](https://elkronos.github.io/harnessr/reference/hr_context_removed.md)
  reads the text back from the stored prompts, and says why when it
  cannot. A store with `content = "none"` keeps only the counts.

- An agent run records the settings it starts with as `setup` events,
  one per setting, before its first request: the model, effort, loop,
  tools, context strategy, verifier, repair rounds, the sandbox it
  resolved and every budget cap. Each says where its value came from (an
  argument, the configuration, a chosen profile, an overlay, the run
  profile or the default).
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  lists them, as the person’s choice or the harness’s, and the report
  opens with a “Run setup” section.

- Each round of the test gate is a `repair` event: its start, when
  failures go back to the model, and its result, with the counts of
  tests failed and passed. A run of the hidden tests is marked as one;
  its counts stay on the trace. Keeping the best attempt is a repair
  event and a decision too. The report has a “Repair rounds” section.

- A run that does not pass says why, finely: `failure_kind` in its
  result, in result.json and in its metrics, such as `"no_patch"`,
  `"tests_failed:visible"`, `"tests_failed:hidden_only"` (the visible
  tests passed), `"tests_failed:never_ran"`, `"cap:max_usd"` or
  `"guard:repeat"`.
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  passes it on, and
  [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  uses a runner’s `failure_kind` where it gives one, and the status as
  before where it does not.

- Tests run as a command through `bash`, such as
  `Rscript -e 'testthat::test_dir("tests/testthat")'`, now count as
  tests run. `"tests_failed:never_ran"` means no test ran by any route,
  and a run that tested only through `bash`, never with `run_tests`, is
  the new `"tests_failed:bash_only"`. Before, both were `never_ran`, and
  every failed run of a tool set without `run_tests` read as one that
  never tested.

- New setting `oversight.self_confidence` (off by default) asks the
  model to end its final message with “Confidence: N/5”, how likely it
  thinks its change is to pass the tests. The run records the value as
  the signal `ag.self_confidence`, with the run’s outcome, and as
  `self_confidence` in result.json, or the signal
  `ag.self_confidence_missing` when the line is absent. Nothing acts on
  it: calibrate it with
  [`hr_calibrate_signal()`](https://elkronos.github.io/harnessr/reference/hr_calibrate_signal.md)
  first. Off, requests and configuration hashes are as before; each run
  records the setting as a setup event.

- `hr_trace_html(timeline = TRUE)` adds a timeline to a trace’s report:
  the run’s steps from left to right, a bar for each request (taller for
  more tokens), a row of marks for each type of event recorded (tool
  calls, compaction, guards, run setup, repair rounds) and the cost so
  far. It is static inline SVG with no script, and off by default, so a
  report is as before unless asked.

- A sixth diagram, the coding-agent loop, is built from the code like
  the others and opens
  [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md):
  the seven steps of a turn and the terminal state each can end in.

### Modules

- Module contract 0.4: a module may carry a card.
  [`hr_card()`](https://elkronos.github.io/harnessr/reference/hr_card.md)
  says what a module is for, when it acts, whether it changes requests
  or makes extra calls, the typed events it records and the setting that
  switches it.
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  takes it as `card`,
  [`hr_module_card()`](https://elkronos.github.io/harnessr/reference/hr_module_card.md)
  reads it back and
  [`hr_modules()`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  lists it in a `card` column before `version`. The conformance check
  adds three rules for a carded module, and
  [`hr_check_card_events()`](https://elkronos.github.io/harnessr/reference/hr_check_card_events.md)
  checks that a module records the events its card declares, with it on
  and not with it off. The built-in context strategies carry cards. A
  module registered with
  [`hr_register()`](https://elkronos.github.io/harnessr/reference/hr_register.md),
  and every conformance report, now says contract 0.4.

- Every built-in tool, verifier and loop now carries a card, as the
  context strategies did: the six tools of the default catalog, the
  `tests` verifier and the `react_min` loop are on by default, and the
  rest say which setting switches them on. New
  [`hr_set_module_card()`](https://elkronos.github.io/harnessr/reference/hr_set_module_card.md)
  attaches a card to a module that is already registered, for modules a
  layer registers through its own function.

- [`hr_module_indicators()`](https://elkronos.github.io/harnessr/reference/hr_module_indicators.md)
  reads a trace by the cards: how often each carded module fired and
  where.
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  gains `modules` (the same for each run), `fill` (how full the agent’s
  requests were against `context.max_tokens`) and `duplicate_share` (the
  share of tool-result tokens that repeated an earlier result).

- A printed
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  has a “Modules on:” line: every module with a card that its settings
  switch on, by kind, whatever switched it. A card takes
  `switch_values`, the values of its switch at which the module is on,
  for a switch that does not simply name it (a tool is on in the tool
  sets that hold it); `"*"` means any value that is not empty.
  `requires` names other settings that must be set too.

- New
  [`hr_module_graph()`](https://elkronos.github.io/harnessr/reference/hr_module_graph.md)
  draws every registered module as an SVG, kind by kind: on, off, carded
  with no switch, or with no card, under a configuration or by each
  card’s default, with the events each records.

### Cost

- New
  [`hr_trace_requests()`](https://elkronos.github.io/harnessr/reference/hr_trace_requests.md)
  lays out the requests a trace recorded, in order: each prompt, when it
  was sent, how long it took and the tokens the provider reported,
  cached ones among them.
- New
  [`hr_cache_sim()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim.md)
  replays those requests against a prefix cache with a time to live, a
  minimum prefix and the breakpoints you choose, and prices each
  request: tokens read from the cache, written to it and sent plain. It
  makes no model calls.
  [`hr_cache_sim_check()`](https://elkronos.github.io/harnessr/reference/hr_cache_sim_check.md)
  sets the simulation beside what the provider reported, so you can
  judge it before using its figures.

### Context strategies, offline

- New
  [`hr_context_replay()`](https://elkronos.github.io/harnessr/reference/hr_context_replay.md)
  replays a recorded run under another context strategy without calling
  a model. It undoes the run’s own compaction, applies the strategy at
  each request as the agent loop does, and reports the tokens each
  request would send and whether strings you plant (an id, a constraint,
  an early result) were still there. With prices it also gives the cost
  under a prefix cache.
- New
  [`hr_context_compare()`](https://elkronos.github.io/harnessr/reference/hr_context_compare.md)
  puts several strategies side by side on one run. A strategy that asks
  a model for summaries is replayed only with a mock client.

### Coding agent: what a run did

- New
  [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md)
  reads one run’s trace and reports what it did: compactions and how
  much of what they cut was mentioned again later (an upper bound),
  repeated tool results and calls, the largest turns, whether the run
  neared its budget, streaks of failed calls or test runs, and three
  surprises: a visible repair round that passed fewer tests than an
  earlier one, the same call failing twice in a row, and a final reply
  that claims success when the last visible test run did not pass. It
  reads only visible test results and calls no model.
- New
  [`ag_restart_brief_from_trace()`](https://elkronos.github.io/harnessr/reference/ag_restart_brief_from_trace.md)
  builds, from a run’s trace, the brief a fresh start could begin from:
  the task and constraints word for word, the files changed so far (from
  a workspace’s git status when you give one), the last test result the
  model was shown, one line per test round, and the open questions.
  Hidden test output never goes in.
- Fixed:
  [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  of a run started without `model` ended in error, because the run’s
  model was read from run.json by a partial name. It is now read by its
  exact name.
- The printed meaning of two terminal states is complete: `budget` names
  tokens among the caps, and `submitted` covers a model that stopped to
  ask questions.

### Coding agent: test runs, paths and context

- New
  [`ag_task_set_review()`](https://elkronos.github.io/harnessr/reference/ag_task_set_review.md)
  finds what a task’s hidden tests need that its prompt never states.
  Its interface check, free and run without a model, parses the code
  before and after the task’s solution for new functions and arguments
  the tests use. Given a client, a model review (one call per task,
  under `max_usd`) lists more, such as exact wording. `apply = "tag"`
  tags such tasks; `apply = "state"` writes the names the check found
  into the prompt. A model’s findings only tag.
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  runs the check on every mined task: `interface = "tag"` (the default),
  `"state"` or `"none"`.

- Tasks may carry `tags`: `ag_task(tags = )` and a task specification’s
  `tags`. A tag changes nothing about the run.
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  records a task’s tags, and
  [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  gains `by_tag`, each arm’s results per tag, with a finding that gives
  each arm’s pass rate without the tagged tasks. The evaluate, harnessr,
  lifecycle and pkgload task sets tag 15 tasks whose hidden tests need a
  name the prompt never gives (`unstated_names`) or a sentence word for
  word (`exact_wording`). The prompts of 18 tasks in the evaluate,
  harnessr, lifecycle, pkgload and R6 sets now name the functions and
  arguments their tests use (`ag_task_set_review(apply = "state")`);
  their `unstated_names` tags are gone.

- A task with hidden tests now gets a repair round when its visible
  tests end in an error, such as a change that no longer parses, not
  only when they fail. It goes straight to the hidden tests when there
  are no visible tests or they ran past the time limit, since no repair
  changes either.

- The protected-path rule judges a path as the sandbox resolves it, so
  `/work/tests/x.R`, the workspace’s full name for it, or
  `././tests/x.R` is refused like `tests/x.R`. Before, only the plain
  relative name was.

- New
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md)
  reads finished run folders and reports what went wrong inside them:
  tool errors, denied calls, protected files put back, test runs that
  could not run the tests, prompt caches lost after compaction, repeat
  views, and where the time and tokens went. It writes nothing.

- `run_tests` now runs the repository’s visible tests when the task’s
  own test command is aimed at hidden tests. Before, that command looked
  only for the hidden files, which are not in the workspace until the
  end, so the model got “No test files found” and never saw a test
  result. The repair gate had the same fault: it read that answer as an
  error, not a failure, so a task with hidden tests never had a repair
  round. Both now run the visible tests.

- The file tools take an absolute path that names the workspace, such as
  `/work/R/a.R` inside the container or the workspace’s folder on this
  machine, and read it as relative to the root. Other absolute paths are
  still refused.

- `view` with an empty path lists the root. A path of `/dev/null` is
  refused with a message that points to `create`, or to editing the
  file.

- A failed `edit` says when `old_text` differs from the file only in
  spaces, tabs or line ends, and otherwise shows up to three numbered
  lines closest to its first line, so the model need not view the file
  again.

- New setting `tools.view_unchanged`, off by default: when on, `view`
  asked again for the same lines of an unchanged file says so in one
  line instead of repeating them; asked a third time, it shows them.
  While at its default it leaves the configuration hash unchanged.

- Protected paths are read from the workspace root. A shell command that
  writes `t/DESCRIPTION`, `R/DESCRIPTION` or a file under `/tmp` is no
  longer denied as if it changed the package’s own `DESCRIPTION`; after
  `cd` to a folder outside the workspace, relative writes are outside it
  too. A path with `..`, a glob or a variable is still judged by name.

- New setting `safety.new_tests`, off by default and tighten-only: when
  a person turns it on, the model may create new test files named
  `tests/testthat/test-*.R`. Existing tests stay protected, as do helper
  and setup files. The model’s files run in the visible test rounds, are
  taken out before the hidden tests run and out of the patch, and are
  kept in the run folder under `own-tests/`; `result.json` and the
  report say the setting was on.
  [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  gains `new_tests`.

- [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  hides only the files under `tests/` that a task’s hidden test files
  can use: those tests, helper and setup files, their snapshots, and
  files whose name or folder the tests name. Other changed files, such
  as a generated record, stay as they were at the start, so the model’s
  workspace keeps them.

- New context strategy `"state_snapshot"`, opt-in through
  `context.strategy`: past the trigger it clears tool results a later
  call made stale (an earlier read of a file read or changed again, an
  earlier test run), then the oldest results if still needed, and adds
  one message stating the current state of each file and the last test
  run.

- The default `context.max_tokens` is now 240,000 (was 100,000), so at
  the default trigger share compaction starts near 168,000 tokens rather
  than 70,000, or at the model’s window less its reply if that is
  smaller. This changes the configuration hash of a default
  configuration, so the pinned reference configuration
  ([`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md))
  moved with it: results run against the old reference are not
  comparable with new ones.

### Effort for every model, and settings that now take effect

- harnessr now knows the current Claude models: their limits, their
  family, the reasoning efforts each takes and how each turns thinking
  off. They ship without prices; set those with
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md).
  A Claude id harnessr does not list is matched by its family’s pattern,
  with a warning that the limits are a guess. Before, every Claude id
  fell to the unknown model, which was taken for a non-reasoning one, so
  an effort asked of it was never sent.
- Two model registry fields, also columns of the models file and
  arguments of
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md):
  `effort_levels`, the efforts a model takes, and `thinking_off`, how it
  turns thinking off (`"disabled"`, `"between_tools"`, or `"none"` for a
  model that cannot). An effort a model does not take is refused with
  `gr_bad_setting` before a request is sent.
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  lists both.
- An effort asked of a model whose entry is only a guess, and that is
  not known to reason, is not sent; the first such call per model now
  warns with class `hr_effort_unsent`, naming the registration that
  fixes it. Before, it was dropped without a word.
- `"max"` is a known effort level, and the `model.effort` setting of
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  takes every level: `"none"`, `"minimal"`, `"low"`, `"medium"`,
  `"high"`, `"xhigh"` and `"max"`.
- `model.thinking = "off"` sends what the model takes to turn thinking
  off, and a run on a model that cannot stops before its first request
  (`ag_thinking_unsupported`). On a client of another API than the
  Messages API, `model.thinking` is not sent; the run now warns once
  (`ag_thinking_dropped`) and records it.
- [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  takes `effort` and `temperature`, sent with every request, and the
  `agentic` reader passes the read spec’s. Before, both were dropped.
  `gr_read_spec("agentic", premise = TRUE)` warns
  (`gr_read_premise_ignored`), since that reader does not use it.
- Model-calling segmenters in a reading recipe use the read spec’s model
  and temperature, as
  [`?gr_read_spec`](https://elkronos.github.io/harnessr/reference/gr_read_spec.md)
  says. Before, they used the client’s.
- [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md),
  which a run calls when its objective or rules pick a profile, kept
  your settings but dropped the overlay: settings the overlay made
  safer, and its caps, went back to their defaults. It now keeps the
  overlay, and refuses a profile that would loosen a tighten-only
  setting (`hr_loosened`). A configuration with no overlay keeps its
  hash.
- An overlay may change a cap but no longer switch one off
  (`hr_cap_off_refused`), and a run file may not hold `caps` or
  `overlay` in its `settings`, nor end up with any cap off. Only a
  person, in R, may switch a cap off.
- A model id with a gateway’s additions, such as `openai/gpt-5`,
  `anthropic/claude-opus-5-5`, `us.anthropic.claude-opus-5-5-v1:0` or
  `claude-opus-5-5@20261101`, is looked up by its bare id, which
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md)
  returns as `lookup_id`; the request still sends the id as given.
  Before, such ids fell to the unknown model. A registered entry matched
  this way warns, since a gateway may charge another price.
- Older Claude ids are matched by patterns with their own limits (Opus
  4.5 takes `"low"`, `"medium"` and `"high"`), and the catch-all Claude
  pattern asks for at most 4096 output tokens. GPT-5 chat ids
  (`gpt-5-chat-latest`) are no longer taken for reasoning models.
- A mock, script, backend or ellmer handler is handed the temperature an
  HTTP request would carry: the call’s, else the session’s, and none for
  a model that takes none. Cache and replay keys are unchanged.
- The Messages API sends no temperature; its requests now record the
  asked value as `params$unsent_temperature`, and their cache key leaves
  the temperature out.
- `hr_options(offline_only = TRUE)` refuses a request before the
  unpriced model warning, says how the option was set, and refuses
  embeddings requests too
  ([`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md)’s
  `fallback` then decides).
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  reports the tokens it cut correctly; it used to count each line apart
  and overstate them.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)’s
  print names the shortest length it probed, and
  [`?hr_trace_event`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
  lists all eight event types.
- [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  refuses a `tools.extra` name that is not a registered tool
  (`gr_unknown_method`).
- A run with no model of its own is sized, and its profile chosen, for
  its client’s model. Before, it used `hr_options("model")`.
- An objective with no matching profile falls back to the reference
  configuration as before, but now warns once (`ag_profile_fallback`)
  and records it in the trace.
- `guards.continue_truncated = FALSE` now also stops the retry with a
  larger output cap: a cut reply ends the run as an error.
- The smallest `context.max_tokens` is 4000, the least the loop uses.
  Before, the setting took 2000 and the loop raised it to 4000 silently.
- `improve.mode` and `improve.propose_tools` take effect:
  [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  and
  [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  take a `config`, whose settings apply when `mode` or `allow_tools` is
  not given.
- [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  reads a run’s start time with its UTC offset. Before, it read local
  times as UTC, so west of UTC it refused valid experiments and east of
  UTC it could admit runs started before the proposal.
- A testthat run whose output is coloured, as it is on GitHub Actions or
  in a terminal that asks for colour, is read correctly. Before, the
  colour codes hid the summary line, so a passing run was read as one
  that ended in an error.
- A test run that ends neither passed nor failed (it errored or timed
  out) now says, in its verdict, the last lines it printed, and a failed
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  pairing check says what each test round of its first failed run
  reported.
- run.json records the model’s prices; before, they were always missing.
- [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  counts the documents of each cell; before, it counted their distinct
  lengths.
- A saved judge validation keeps its clustered intervals (field
  `clustered`), so they are part of `record_sha256`.
- The stage checks refuse a missing chunk, claim or study id, as their
  help says.
- An error names the harnessr function you called, or no call, instead
  of the internal helper that raised it, such as `registry_get()`;
  hidden-text warnings and stage errors name none.
- Help: `safety.network` lets a command ask for the network, but the
  container and seatbelt sandboxes still deny it; `safety.apply_patch`
  applies only a passed run’s patch; the scale profile’s container
  sandbox is a starting value, not a floor.
  [`?hr_register`](https://elkronos.github.io/harnessr/reference/hr_register.md)
  and
  [`?hr_modules`](https://elkronos.github.io/harnessr/reference/hr_modules.md)
  list all twelve kinds of contract 0.3.

### Documentation

- The website has a map of harnessr: the main functions of each layer,
  grouped by what they do. Choosing one shows what it does, its
  arguments with their defaults, and links to its help page and the
  guide section that explains it, all read from the help pages when the
  site is built. The reference index still lists every function.

- New guide
  [`vignette("observe")`](https://elkronos.github.io/harnessr/articles/observe.md),
  “What a run did”: one offline run read back with every reader. What it
  did (events and decisions), the report and its timeline, what it cost
  and what a prompt cache would have saved, what each module changed,
  another context strategy replayed offline, and why it failed.

- The README and
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  now show a coding-agent run and how to read a run back, beside the
  core and document examples, and open their guide lists with a table
  from goal to guide.
  [`vignette("articles")`](https://elkronos.github.io/harnessr/articles/articles.md)
  has the same table.

- The reference index has a group “What a run did” for the functions
  that read a recorded run;
  [`?harnessr`](https://elkronos.github.io/harnessr/reference/harnessr-package.md)
  gives each layer an example and has a section on seeing what a run
  did.

- [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md)
  says why a run did not pass (the failure kinds), and covers hidden
  tests, the parts of
  [`ag_diagnose()`](https://elkronos.github.io/harnessr/reference/ag_diagnose.md),
  [`ag_trace_mine()`](https://elkronos.github.io/harnessr/reference/ag_trace_mine.md),
  questions and stated confidence.

- Corrections:
  [`?ag_run`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  names all five default caps, its example uses a client the run
  accepts, and its value lists `failure_kind`;
  [`?ag_report`](https://elkronos.github.io/harnessr/reference/ag_report.md)
  says the page has no timeline and how to get one; the tighten-only
  table in
  [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
  gains `safety.new_tests`.

- Three new guides:
  [`vignette("configuration")`](https://elkronos.github.io/harnessr/articles/configuration.md)
  (profiles, who sets what, caps and how to switch one off),
  [`vignette("experiments")`](https://elkronos.github.io/harnessr/articles/experiments.md)
  (experiments, task sets, calibration and the path from findings to a
  signed change) and
  [`vignette("agent-safety")`](https://elkronos.github.io/harnessr/articles/agent-safety.md)
  (policy, sandboxes, secrets, caps, unattended runs and the audit).

- Every guide was checked against the code and rewritten where it was
  wrong, stale or repeated another; examples run offline.

- [`vignette("settings")`](https://elkronos.github.io/harnessr/articles/settings.md)
  gains “Where defaults come from”, which says how each default was
  chosen. Some defaults are provisional: a measurement study now under
  way will inform them, and any change will be announced here.

- Help pages and printed reports no longer cite papers: methods are
  named without authors or years, and the reference lists are gone.

- The request diagram in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  shows the checks made before a request is counted (tools a client
  cannot send, a credential in the request) and the `offline_only`
  refusal.

- The reference index groups experiments and proposals under their own
  heading and splits the coding agent into four.

### Changes found by looking at runs: findings, proposals, gates and drafts

- [`hr_findings()`](https://elkronos.github.io/harnessr/reference/hr_findings.md)
  reads an experiment’s runs, from its result, its table or its folder,
  and says per arm what they show: runs scored and passed, the pass
  rate, budget stops, errors, the mean and total cost, the tasks that
  passed under one seed and failed under another, the failure kinds, and
  the tasks no arm passed. It writes nothing.
- [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md)
  registers a proposed change before it is tested: a contrast between
  two arms, the change, the hypothesis, the tasks it was found on and
  the most its test may spend. The proposal is hashed and time-stamped.
  [`hr_gate()`](https://elkronos.github.io/harnessr/reference/hr_gate.md)
  decides it on an experiment run after it was registered, on tasks it
  was not found on, within its budget: it refuses a changed proposal, an
  earlier run, a reused task and an overspent budget, each with its own
  error class. It passes when the lower end of the interval of the
  per-task difference (clustered by task cluster) is above minus the
  margin, and, when the contrast asks for it, the new arm cost less per
  run.
  [`hr_signoff()`](https://elkronos.github.io/harnessr/reference/hr_signoff.md)
  records the person who accepts a passed gate; a failed or altered gate
  cannot be signed, and a signature changes no setting.
- [`hr_monitor()`](https://elkronos.github.io/harnessr/reference/hr_monitor.md)
  compares the latest window of runs with the one before it: the pass
  rate, the cost per run and the denials per run, each with an interval.
  Under `mode = "propose"` it drafts, for each drift, a hypothesis to
  test with
  [`hr_propose()`](https://elkronos.github.io/harnessr/reference/hr_propose.md).
  It never applies a change; `"apply"` is refused.
- [`hr_design_study()`](https://elkronos.github.io/harnessr/reference/hr_design_study.md)
  asks a model for one hypothesis and two arms, chosen from the settings
  and values it is given, and sizes the study itself with
  [`hr_n_needed()`](https://elkronos.github.io/harnessr/reference/hr_mdd.md)
  from the margin and the measured rate at which runs disagree, prices
  it, and says whether it fits the tasks and the budget the caller
  fixed. It runs nothing.
- [`hr_draft_patch()`](https://elkronos.github.io/harnessr/reference/hr_draft_patch.md)
  writes a proposed code change as a unified diff, with a record of what
  it is for, into a drafts folder; the repository is only read. A draft
  of a tool needs `allow_tools = TRUE` and a test file in the same
  patch.
- Two run configuration settings, both off: `improve.mode` (`"off"`,
  `"report"` or `"propose"`, with no value that applies a change) and
  `improve.propose_tools` (locked, so a model’s overlay cannot turn it
  on). A configuration hash leaves them out while they are at their
  defaults, so existing configurations keep their hashes.
- CONTRIBUTING.md gains the path a change found by looking at runs takes
  (propose, gate on held-out tasks, sign off) and a template for the
  NEWS entry of a changed default.

### Running the agent from scripts, auditing runs, and a macOS sandbox

- [`ag_run_file()`](https://elkronos.github.io/harnessr/reference/ag_run_file.md)
  runs a coding-agent task described in a JSON run file: the repository,
  the task, the profile and settings of the run configuration, the
  client and the sandbox. The script
  `system.file("scripts", "harnessr-agent", package = "harnessr")` calls
  it and exits 0 when the run passed or was submitted, 1 when it ended
  any other way and 2 when it could not start. A run file cannot switch
  a cap off, and a field it does not know is refused.
- [`ag_audit()`](https://elkronos.github.io/harnessr/reference/ag_audit.md)
  reads finished run folders and reports, per run, whether the value of
  a credential this session holds appears in what the run kept, and
  which canary markers appear in what the model wrote (it followed the
  planted instruction) or only in what it saw. It writes nothing and
  never prints a value.
- On macOS, a `"seatbelt"` sandbox: the copy workspace with each command
  run under `sandbox-exec`, with network use denied, writes outside the
  workspace denied and reads of the files that usually hold credentials
  denied
  ([`ag_seatbelt_profile()`](https://elkronos.github.io/harnessr/reference/ag_seatbelt_profile.md)
  shows the profile). It does not hide the rest of the machine, so like
  `"copy"` it is for offline clients only, and it is registered only
  where `sandbox-exec` exists.
- `dev/profile-agent.R` times offline agent runs of growing length and a
  trace of 5,000 calls, and reports memory, file sizes and request
  sizes.

### Reading: measured sets, checked hand-offs and readers that use tools

- [`gr_reading_set()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  builds a versioned set of questions about documents: each answerable
  question carries the passage that answers it, and the version is a
  hash of the questions and of each document’s content, so an edited
  document makes a new version.
  [`gr_reading_set_write()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  and
  [`gr_reading_set_read()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  save and load one, refusing a file whose content no longer matches its
  version;
  [`gr_reading_set_verify()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  checks that each passage is in its document and holds its answer;
  [`gr_reading_tasks()`](https://elkronos.github.io/harnessr/reference/gr_reading_set.md)
  turns a set into tasks for
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md),
  and
  [`gr_experiment_runner()`](https://elkronos.github.io/harnessr/reference/gr_experiment_runner.md)
  runs one reading arm on one task under its own caps, scores the answer
  and records how much of its evidence was found verbatim.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  identifies an arm made with
  [`hr_arm()`](https://elkronos.github.io/harnessr/reference/hr_arm.md)
  by the arm’s own hash, so an experiment stopped part way resumes in a
  new R session.
- [`hr_ppi()`](https://elkronos.github.io/harnessr/reference/hr_ppi.md),
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  and
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  take `cluster`: units that share a document are counted as one
  cluster, with cluster-robust standard errors for the estimate and a
  cluster bootstrap for a judge’s agreement. Without it nothing changes.
- Models have a `family` (`hr_register_model(family = )`, a column of
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  and of the models file);
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  warns, with class `hr_judge_same_family`, when a judge is of the same
  family as a model it judges.
- `gr_ingest_spec(hidden_text = )` finds text a reader would not see:
  bidi controls, zero-width and tag characters, HTML hidden by its
  style, Word runs marked hidden and PDF words too small to read or off
  the page. `"flag"` warns and records them in the document’s
  statistics; `"drop"` removes them as well. The default, `"off"`,
  ingests as before.
- [`gr_validate_stage()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md)
  and one checker per stage
  ([`gr_validate_answer()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_chunks()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_screening()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_extraction()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_claims()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md),
  [`gr_validate_synthesis()`](https://elkronos.github.io/harnessr/reference/gr_validate_stage.md))
  check an object before the next stage reads it, and stop with an error
  of class `gr_invalid_stage` naming the field that is wrong. The stages
  run them on what they are handed. Objects saved by earlier versions
  still pass.
- The values of a synthesis, the support of each claim and the links of
  each sentence carry where the verified values are: `document_id`,
  chunk ids and pages.
- A third built-in verifier, `"entailment"`, asks a model whether a
  passage supports a claim and for the passage’s words that decide it; a
  verdict it cannot back with a verbatim quote counts as not entailed.
  It is advisory. `gr_verify_evidence(entailment = TRUE, client = )`
  adds its verdict as a column and changes nothing else.
- `gr_read_spec(findings = "structured")` makes `map_reduce` ask each
  chunk for findings with the chunk’s own words, checks each quote
  against its chunk, and sends only checked findings, marked with their
  chunk, to the merge; the answer’s evidence is the checked quotes of
  the chunks it cites. The default, `"text"`, reads as before.
- `hr_options(auto_threshold = "effective_window")` sets the cut-off of
  automatic routing from the effective window recorded for the run’s
  models, falling back to `auto_max_tokens` when one has none.
  [`gr_route_calibrate()`](https://elkronos.github.io/harnessr/reference/gr_route_calibrate.md)
  runs the readers over a reading set by document length and proposes a
  cut-off per model, with the call that would apply it; it applies
  nothing.
- [`hr_tool_fn()`](https://elkronos.github.io/harnessr/reference/hr_tool_fn.md)
  pairs a tool with the function that answers it, and
  [`hr_tool_loop()`](https://elkronos.github.io/harnessr/reference/hr_tool_loop.md)
  lets a model call read-only tools until it answers, capped in steps,
  US dollars and tokens, with each call recorded as a trace event. It
  refuses a tool that is not read-only.
- A new reader, `"agentic"`, reads a document with tools: it searches
  the chunks by words, reads the ones it chooses, reads a section, and
  answers with citations; `max_tool_steps` caps its requests. It is
  chosen by name and is not a default.
- The document layer offers the coding agent two read-only tools through
  the core’s registry, `search_docs` and `read_document`, which search
  and read the repository’s own documentation at the run’s commit. A run
  offers them only when `tools.extra` names them, and its prompt then
  names every tool offered that way.
- [`gr_repair()`](https://elkronos.github.io/harnessr/reference/gr_repair.md)
  repairs the flagged sentences of a write-up by checked edits: delete
  with a reason, insert a verified quote word for word, copy or move a
  sentence, and rewrite a flagged sentence as a last resort. Each edit
  is checked and put back when it fails; there are at most two rounds,
  and `mode = "suggest"` returns the edits as tracked changes without
  applying them.

### A coding agent: the agent layer

- harnessr gains a third layer, the coding agent, beside the core and
  the document layer. Its functions start with `ag_`; it uses only the
  core’s exports, and neither other layer reaches into it. See
  [`vignette("agent")`](https://elkronos.github.io/harnessr/articles/agent.md).
- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  says what to do in a repository and how to check it;
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  runs it to one of eight terminal states: `"passed"`, `"failed"`,
  `"submitted"`, `"budget"`, `"guard"`, `"denied"`, `"stopped"` and
  `"error"`. Your repository is only read; the change comes back as a
  patch, applied to your working tree only when `safety.apply_patch` is
  on and the tests pass. The configuration’s options hold for the whole
  run, so in the `"automated"` profile a request that would carry a
  credential’s value is refused (`secret_guard`) and keys are masked in
  the saved trace (`mask_secrets`).
- [`ag_sandbox()`](https://elkronos.github.io/harnessr/reference/ag_sandbox.md)
  makes a fresh tree of the repository at a commit with `git archive`,
  never a copy of your working folder. Every file tool refuses a path
  that leaves it, by `..`, an absolute path or a link. The `"copy"`
  sandbox runs commands on this machine with credential variables
  hidden, `HOME` an empty folder, and a time limit that stops every
  process a command started; it runs offline clients only. The
  `"container"` sandbox runs each command in a container with no
  network, a read-only root and a memory limit (colima or Docker), from
  an image
  [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md)
  builds once. A run with a real model refuses to start without it, or
  without a dollar cap.
- The container sandbox takes `cpus`, a CPU limit, beside `memory`. A
  command it kills for running out of memory has status `"error"` and
  `oom = TRUE`; a test run killed that way ends the run `"error"` with
  stop reason `"out_of_memory"`, never as a failure of the change.
  `run.json` keeps the sandbox’s limits and its machine’s CPUs and
  memory (`sandbox_resources`).
- [`ag_sandbox_size()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_size.md)
  runs each task’s tests, hidden ones included, once (or `repeats`
  times) in a container, measures the time and the most memory each
  used, and suggests a memory limit and how many runs fit on the machine
  at once. It calls no model.
  [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  passes `...` to every run’s sandbox, so an experiment can set them.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  runs its `workers` in new R sessions (a socket cluster) instead of
  forks. On macOS a forked R process aborts when it makes an HTTPS
  request, so parallel runs could not reach a model there. The new
  `worker_setup` runs once on each worker, to register models and set
  options that a new session lacks; a worker that dies has its runs
  recorded as errors and is replaced.
  [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  passes `worker_setup` on.
- [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  refuses a task whose text is not UTF-8 (class `ag_not_utf8`), and
  [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  skips such a commit. A mined test fixture in Latin-1 was written into
  a task set as bytes no JSON reader accepts.
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  accepts an empty hidden file, as test fixtures use for markers.
- The model is offered six tools, `bash`, `search`, `view`, `edit`,
  `create` and `run_tests` (`tools.catalog = "bash_plus_atomic"`), or
  `bash` alone (`"bash_only"`). A bad argument, a path outside the
  workspace or a failure comes back to the model as text saying what to
  fix, never as an error that stops the run. Long output is capped and
  kept in full in the run folder.
- [`ag_policy()`](https://elkronos.github.io/harnessr/reference/ag_policy.md)
  checks every tool call before it runs, in order, each rule with an id:
  unknown tools, writes to the tests and to how a run is graded
  (`tests/`, `DESCRIPTION`, `NAMESPACE`, `.github/`, `AGENTS.md`,
  `CLAUDE.md`), irreversible commands such as `git push` and `sudo`, and
  network commands. A denied call is not run; after five denials the run
  stops. In an automated run nothing is asked of a person, and the
  policy may only be made stricter (`hr_loosened`).
  [`ag_policy_check()`](https://elkronos.github.io/harnessr/reference/ag_policy_check.md)
  checks one call. A shell command is judged by what it writes: the
  target of each redirection and the paths given to a writing command
  (for `cp`, `ln` and `rsync`, the destination). Reading a protected
  file, output sent to `/dev/null` or `2>&1`, and here-document text are
  not writes; after `cd tests` every relative write is, `sh -c` and
  `eval` are read inside, and a write left to a variable the command
  does not set is denied when a protected name appears in the command.
  In the calibration study the earlier rule, which looked for a writing
  word beside a protected name, denied 63 commands; 62 of them wrote
  nothing protected, and this rule allows them.
- After every allowed tool call, and before the tests that decide the
  run, the workspace is compared with its starting commit under the
  protected paths. A change there (made by R or Python code, which the
  policy cannot read) is put back, recorded as a `"protected_diff"`
  guard event and counted as a denial. What a test run leaves there is
  put back without counting: snapshots (`_snaps/`), `Rplots.pdf` and
  `.Rout` files whatever wrote them, and the files a `run_tests` call,
  or a shell command that runs tests, adds. Before, these leftovers were
  counted as denials, and a run without `run_tests` paid for them.
- The `network` and `irreversible` policy rules judge the commands a
  line runs, not the words in it. They matched patterns anywhere in the
  text, so `nc <- col_nchar(x)` in R code read as netcat and “evaluation
  will halt” in documentation as the `halt` command, and a run could end
  `"denied"` for them. Wrappers (`env`, `timeout`, `xargs`, `sudo`),
  `sh -c`, `eval`, command substitutions and here-documents fed to a
  shell are read inside, and R code given to `Rscript -e` is checked for
  package installs and for
  [`system()`](https://rdrr.io/r/base/system.html) calls of a network
  tool.
- A request that asks for many output tokens waits longer than
  `request_timeout`: at least 60 seconds plus one per 30 tokens asked
  for, up to an hour. A reply that is not streamed sends nothing until
  it is done, and with `max_output` at 32,768 the 120-second default cut
  off long replies and retried them to the same end, so a run could end
  in `"error"` or run out of time.
- A reply cut off at the output limit before anything in it could be
  kept (a tool call too large for the cap) no longer ends the run with
  an error. The loop asks again with twice the cap, up to the model’s
  own limit, then asks the model to take smaller steps; both count
  against the continuations a run allows, and the raised cap is kept in
  the checkpoint.
- The loop, `"react_min"`, counts every step on the governor, so the
  steps, calls, dollars and wall-clock caps stop it cleanly. It clears
  old tool output with the context strategy, continues replies cut off
  at the output limit, nudges once and then stops on a call repeated
  three times, stops after three malformed calls in a row, asks once
  when the model finishes without changing anything, and near the budget
  tells the model to finish. Every tool call, policy decision, guard and
  checkpoint is a typed event on the trace.
- When the model finishes, the tests run. Failures go back for up to
  `repair.rounds` (3) more rounds, and when they run out the attempt
  with the fewest failures is kept.
- Every run writes a folder: `run.json`, `checkpoint.rds` (replaced each
  step), `trace.json`, `patch.diff`, `result.json` and `report.html`
  ([`ag_report()`](https://elkronos.github.io/harnessr/reference/ag_report.md)).
  A file named `STOP` in it stops the run before its next step.
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  starts a stopped run again from its checkpoint with what is left of
  its caps, and refuses another configuration (`ag_config_mismatch`).
  [`ag_replay()`](https://elkronos.github.io/harnessr/reference/ag_replay.md)
  runs a recorded run again with no model and says whether it ends with
  the same patch.
  [`ag_result()`](https://elkronos.github.io/harnessr/reference/ag_result.md)
  reads a folder back.
- Three new kinds of module, `tool`, `sandbox` and `loop`, kept by the
  agent layer and registered through
  [`hr_register_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_kind.md),
  which is now exported. Each has a conformance check, and the module
  contract 0.3 describes them (CONTRACT.md).

### Run settings: caps, who sets what, profiles and the report

- Caps stay on by default and a person may switch one off on purpose.
  [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  takes `caps`, a list by short name (`usd`, `steps`, `minutes`,
  `calls`, `tokens`), where `Inf` or `"off"` switches a cap off, and
  `caps = "off"` switches all of them off; a cap set in both `caps` and
  `...` is an error. The new `budget.max_tokens` caps the tokens of a
  run (2 million by default). A run with a cap off says so in its trace
  (a cap event with value “off”, by the user), in `result$caps_off` and
  in its report.
- [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  take `allow_uncapped`: a run on a paid client with no money cap is
  refused unless it is `TRUE`.
- Who may set a setting is checked. An overlay that sets a locked
  setting is an error of class `hr_locked_setting`. With
  `params.model_may_set` on and `params.model_bounds` naming settings
  and their bounds, the model gets a `set_parameter` tool; a change is
  logged as a `"parameter"` event and shown in
  [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md).
  Safety, budget, verifier, repair, params, experiment and guard
  settings are never offered. Off by default.
- `model.effort` and `model.thinking` reach the actor’s requests;
  `context.trigger_fraction` is now 0.5 to 0.95, and
  `context.max_tokens` takes `"window"`.
- `safety.secret_guard` is on by default. A run whose patch, final
  message, scratch notes or trace carries a credential’s value ends as
  an error with stop reason `"secret_in_output"`: the patch is withheld,
  no report is written, and `result$secrets_found` names the variables.
  The new
  [`hr_secrets_found()`](https://elkronos.github.io/harnessr/reference/hr_secrets_found.md)
  gives those names for any text.
- `safety.command_allowlist` (off by default, tighten-only) asks before
  any shell command outside
  [`ag_command_allowlist()`](https://elkronos.github.io/harnessr/reference/ag_command_allowlist.md);
  inline code run through an interpreter counts as outside it.
- `oversight.on_underspecified`: `"proceed_with_assumptions"` asks the
  model to list its assumptions when it finishes,
  `"stop_with_questions"` ends the run with stop reason `"questions"`
  when it asks instead. The result and the report show either list.
  `"none"` by default.
- Measured profiles:
  [`hr_register_profile()`](https://elkronos.github.io/harnessr/reference/hr_register_profile.md),
  [`hr_profiles()`](https://elkronos.github.io/harnessr/reference/hr_profiles.md),
  [`hr_profile_choose()`](https://elkronos.github.io/harnessr/reference/hr_profile_choose.md)
  and
  [`hr_config_profile_apply()`](https://elkronos.github.io/harnessr/reference/hr_config_profile_apply.md).
  With `objective.goal` set to `"balanced"`, `"cost"` or `"speed"`, a
  run uses the registered profile for its model and task family whose
  measured quality loss is within `objective.max_quality_loss`;
  `"quality"`, the default, is the reference and uses none. A profile
  may not change caps, safety, acceptance or repair.
  `controller.mode = "rules"` chooses by `controller.rules`, from the
  task’s family and size. The choice is made once, logged as a
  `"profile"` event and hashed.
  [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  takes `family` and `size`, and task sets keep them. No profile is
  registered yet.
- Instruction files may be paths inside the repository, such as
  `.github/copilot-instructions.md`, or patterns, such as
  `.cursor/rules/*`. `run.json` lists each file read and its tokens.
  `instructions.precedence` adds a line saying what wins when the task
  and the files disagree; `"none"` by default.
- `knowledge.sources` names files or folders of reference material,
  offered read-only through `search_knowledge` and `read_knowledge`,
  each read capped by `knowledge.max_tokens`. The set’s hash is part of
  the run’s environment record.
- Every message of a run carries a source tag (`"task"`, `"tool:bash"`,
  `"summary"`, and so on).
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  keeps tags and never sends them, a compaction event lists the sources
  left, and the result’s `segments` table gives each segment’s role,
  source and tokens.
- `scratch.file` names a notes file under `.harnessr/` that the model
  may keep; it stays out of the patch and is saved as `scratch.md` in
  the run folder. Off by default.
- The run report shows the context at the end, the settings that differ
  from the reference, the decision table, the profile used, the tokens
  read from and written to the prompt cache, and the environment hash.
- [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  covers whether a configuration is automated, since that changes what a
  run does. The configuration schema is now version 0.3, and the
  reference pin moved: results against the old reference are not
  comparable with new ones.

### Fixes and wiring in the coding agent

- The shell reader no longer takes backticks or `$(` inside single
  quotes, or in a quoted here-document, for commands: the shell never
  runs them. File edits with R code in backticks inside a `sed` argument
  were denied as `opaque`; with the fix none is, and every live
  substitution is still read.
- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  refuses an arm whose settings repeat an earlier arm’s, with an error
  of class `hr_experiment_duplicate_arm`, unless `reruns` names it: a
  setting equal to its default made two arms one. Calibration drops grid
  rows equal to the base, with a warning.
- The summarising context strategies now write summaries in agent runs.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  takes `summary_model`, and
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  passes `model.summarizer` (the actor’s model when unset).
- An observation too long for the model is kept whole in
  `.harnessr/spill/` inside the workspace, where the model can read it
  in parts with `view`; the file stays out of the patch and of `search`.
- `safety.auto_approve` is renamed `safety.unattended`, which only
  tightens. The old name still works, with a warning of class
  `hr_setting_renamed`.
- Settings that did nothing are gone: `loop.planner`,
  `memory.experience`, `experiment.workers` and the `seatbelt` sandbox.
  Values that were fixed in the code are now settings at the same
  values: `tools.search_max_hits`, `guards.max_continuations`,
  `guards.empty_patch` and `verifier.baseline`. The run configuration’s
  version is now 0.2, and the reference configuration’s pin moved with
  it.
- [`hr_tests_verdict()`](https://elkronos.github.io/harnessr/reference/hr_tests_verdict.md)
  turns a test command’s result into a verdict; the verifier and the
  agent’s test gate now share it. With `verifier.baseline = TRUE` a run
  first runs its deciding tests on the untouched workspace and ends with
  stop reason `"task_invalid"` when they already pass.
- [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  also lists the typed events of a run that are choices: context
  compactions, guards that fired, policy denials and asks, and a stop
  file. Each row names the setting that governs it.
- A run that fails before its loop starts (the sandbox, the preparation,
  the instruction files or the baseline) ends as `"error"` with a
  result.json, not as a thrown error. `result.json` gains `error_kind`:
  `"api"` when the model call failed, `"harness"` for a fault in
  harnessr, or the stage that failed.
- A resumed run gets only the wall-clock time left, as it already did
  for steps, calls and dollars, and ends at once as `"budget"` when a
  cap was used up before the resume.
- A run’s folder keeps its running spend in `spent_usd.txt`, and
  [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  charges a run whose worker died what it had spent, not nothing.
- The tool policy fails closed. A shell command it cannot read, because
  its name is left to the shell (`$CMD`) or it nests `sh -c` or `eval`
  more than three deep, asks a person, so an automated run denies it.
  Protected paths are compared without regard to case.
- `hr_options(offline_only = TRUE)` refuses any request that would reach
  a model, with an error of class `hr_offline_only`; mock and replay
  clients still answer. An agent run with an offline client turns it on,
  so a mock that calls a real client inside it cannot spend money.
- run.json records the run’s environment: a hash of the tool
  definitions, the container image’s id, the model’s prices and their
  month, and the versions of harnessr and R. result.json adds the model
  the provider says served the run and `environment_hash`, a hash of all
  of it.
- The sandbox image’s base is pinned by digest.
- `run-tests.sh` runs the tests that skip on CRAN by default (`--cran`
  to skip them), and CI does too. A new CI job runs the container
  sandbox’s tests.

### Anthropic’s Messages API, with prompt caching

- `hr_client(api = "messages")` speaks Anthropic’s own Messages API: the
  key in `x-api-key` (from `api_key`, the `harnessr.api_key` option or
  `ANTHROPIC_API_KEY`), API version 2026-10-21, the system prompt and
  tools in their own fields, and tool calls as `tool_use` and
  `tool_result` blocks. Use it for Claude instead of Anthropic’s
  OpenAI-compatible endpoint, which caches nothing. Each request marks
  the end of its system prompt and tools and the end of its conversation
  for the prompt cache (`prompt_cache = "5m"`, `"1h"` or `"none"`), so a
  coding agent’s step reads the conversation the step before it wrote,
  at a tenth of the input price or less. The cache counts were already
  read and priced; they now have something to count. No `temperature` is
  sent, since that API version refuses it.
- The coding agent plans the conversation for at most
  `context.max_tokens` tokens (100,000 by default), the model’s window,
  or its measured effective window, whichever is smallest, and compacts
  at its trigger share of that. A window of a million tokens never
  reached its trigger before. The reference configuration’s pin is
  updated for the new setting.
- Tools can now come from other layers or packages. Any layer may
  register a tool with `hr_register("tool", ...)`, and a run offers it
  when the new setting `tools.extra` names it (none by default). Only
  read-only tools are offered this way. Such a tool sees only the
  workspace, through `root` and `path()`, and returns its text or a list
  with `text` and `ok`; a run ends in `"error"` if it changes the
  workspace. `run.json` keeps each extra tool’s name, version and
  description, and
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  refuses a run whose extra tools have changed. The reference
  configuration’s pin is updated for the new setting.
- [`ag_tool()`](https://elkronos.github.io/harnessr/reference/ag_tool.md)
  offers a plain R function to the agent as such a tool. The tool’s
  arguments come from the function’s own, typed by their defaults (a
  choice among several strings, a number, `TRUE` or `FALSE`), with
  `args` to say more; an argument named `.ctx` receives the workspace.
  What the function returns, prints or warns goes back to the model as
  text, and an error as a failed call. Its version is a hash of its
  code, so
  [`ag_resume()`](https://elkronos.github.io/harnessr/reference/ag_resume.md)
  notices a changed function. The function runs in your R session,
  outside the workspace, so the agent can call it but never edit it.
- A new setting, `tools.test_filter` (off by default), offers
  `run_tests` with an optional `filter`: a regular expression for the
  test files to run, as testthat’s. In an R package the package is first
  installed into a temporary library, so the tests see the changed code.
  The system prompt then suggests running only the tests that cover a
  change. Whole-suite test runs can take much of a run’s time; the
  setting is to be tested as an experiment arm before it is turned on.
  The filter reaches R as a quoted string, never through a shell. The
  reference configuration’s pin is updated for the new setting.

### Experiments, task sets and calibration

- [`hr_experiment()`](https://elkronos.github.io/harnessr/reference/hr_experiment.md)
  runs arms on tasks and seeds through any runner function and writes
  one line per finished run to `results.jsonl`. Runs go seed by seed,
  task by task, every arm in turn, so the arms stay matched when the
  budget (`max_usd`) stops it early; a second call with the same folder
  skips the runs already recorded, and refuses an arm whose
  configuration changed (`hr_experiment_changed`). `workers` runs up to
  four at a time.
  [`hr_experiment_read()`](https://elkronos.github.io/harnessr/reference/hr_experiment_read.md)
  reads the file back and leaves out a line a crash cut off.
- [`hr_experiment_bench()`](https://elkronos.github.io/harnessr/reference/hr_experiment_bench.md)
  gives the table
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  reads, on the task and seed pairs every arm finished.
  [`hr_experiment_metrics()`](https://elkronos.github.io/harnessr/reference/hr_experiment_metrics.md)
  sums each arm: runs, terminal states, steps, tokens, dollars,
  refusals, cap hits and cost per solved task.
- [`hr_experiment_report()`](https://elkronos.github.io/harnessr/reference/hr_experiment_report.md)
  compares each arm with a reference and labels it “detected: better”,
  “detected: worse”, “equivalent within margin”, “not detected” or
  “descriptive only” (fewer than `min_runs` seeds). It also measures how
  often a rerun of the reference alone flips a result, and warns when
  there is no rerun or when the rerun differs from the reference beyond
  the margin.
- [`ag_experiment_runner()`](https://elkronos.github.io/harnessr/reference/ag_experiment_runner.md)
  makes a runner from
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md):
  a passed run counts as solved, a submitted one is not scored.
  [`ag_run()`](https://elkronos.github.io/harnessr/reference/ag_run.md)
  results now carry `metrics`: tokens, seconds, compactions and
  refusals.
- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  gains `hidden`, test files the model never sees. They are written only
  while the final tests run and are restored afterwards; repair rounds
  see only the visible tests. Files a test run leaves behind, such as
  testthat’s `_problems/` folder, are removed so they never enter the
  patch.
- [`ag_task()`](https://elkronos.github.io/harnessr/reference/ag_task.md)
  gains `replaced`. By default (`"remove"`) a file that a hidden one
  replaces is taken out of the workspace before the model starts, so the
  visible tests are the rest of the suite. A task mined from a fix
  usually changes an existing test file, and its old version checks the
  behaviour the task asks to change: left in, it failed every correct
  fix, and the model, which may not edit tests, spent its repair rounds
  on it. In a pool of 122 mined tasks, 107 had such a file. The removal
  is the run’s starting point, so it is neither in the patch nor taken
  for a change to a protected path, and `run.json` lists it under
  `removed`. `"keep"` leaves the file, and a run saved before this
  change resumes and replays as it ran. A task set specification may
  give `replaced` too.
- Task sets:
  [`ag_task_set()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  names and versions a list of task specifications by their hash,
  [`ag_task_set_write()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  and
  [`ag_task_set_read()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  keep one as plain ASCII JSON and refuse a file whose tasks changed
  (`ag_task_set_changed`), and
  [`ag_task_set_tasks()`](https://elkronos.github.io/harnessr/reference/ag_task_set.md)
  turns one into tasks. A toy set of six tasks ships in
  `inst/agent-tasks/`.
  [`ag_reference_config()`](https://elkronos.github.io/harnessr/reference/ag_reference_config.md)
  gives the pinned reference configuration and warns when it no longer
  matches its pin (`ag_reference_changed`).
- [`ag_mine_tasks()`](https://elkronos.github.io/harnessr/reference/ag_mine_tasks.md)
  turns the commits of an R package’s history that change code and tests
  together into tasks: the parent commit, the commit’s message as the
  prompt and its test changes as hidden tests.
  [`ag_task_set_verify()`](https://elkronos.github.io/harnessr/reference/ag_task_set_verify.md)
  keeps a task only when its tests fail before the fix and pass after
  it, in the sandbox. Its `verification` table gives a `reason` for each
  dropped task. Where the tests could not run, the reason names the
  cause found in the output: a timeout, a package that did not install,
  a missing package, or an installed package older than another package
  requires. The last is what happens when the mined repository is itself
  a dependency of testthat. A task whose tests already pass before the
  fix is dropped without the second run. With `workers` (1 to 4) it
  checks that many candidates at a time in forked processes, each in its
  own sandbox; the result keeps the set’s order.
- [`ag_calibrate()`](https://elkronos.github.io/harnessr/reference/ag_calibrate.md)
  checks that the model and the harness work together, runs a grid of
  settings against the reference and its rerun under one budget, and
  writes proposals to `proposals.json`. A setting is proposed only when
  an arm with it was detected better; nothing is applied.
- [`hr_probe_window()`](https://elkronos.github.io/harnessr/reference/hr_probe_window.md)
  measures how much of its window a model recalls from, with a fact
  placed at several depths of filler text. It is priced before any
  request and refused when unpriced or over `max_usd`; a failed request
  stops it (`hr_probe_failed`) rather than counting as forgotten. Models
  gain an optional `effective_window`, set by
  [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  or the probe, and reported by
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  and
  [`hr_model_info()`](https://elkronos.github.io/harnessr/reference/hr_model_info.md).
- [`hr_hash()`](https://elkronos.github.io/harnessr/reference/hr_hash.md),
  the package’s stable SHA-256 hash of an R value, is exported, so the
  agent layer can version task sets with it.
- The container sandbox now waits, before each command, until the files
  the harness just wrote are visible in the container. On colima a file
  replaced on the host could be seen stale for a second or two.
- The sandbox image adds `digest`, `httr` and `jsonlite`, so tasks mined
  from packages that import them can be installed. Rebuild it with
  [`ag_sandbox_image()`](https://elkronos.github.io/harnessr/reference/ag_sandbox_image.md).

### Verifiers, and module contract 0.3

- A new core kind of module, `verifier`, checks one candidate and
  returns a verdict from
  [`hr_verdict()`](https://elkronos.github.io/harnessr/reference/hr_verdict.md):
  `"passed"`, `"failed"`, or `"error"` when it could not tell.
  [`hr_verify()`](https://elkronos.github.io/harnessr/reference/hr_verify.md)
  runs one; a verifier that stops, or returns something other than a
  verdict, gives an `"error"` verdict instead of stopping the caller.
- Two are built in. `"tests"` runs a testthat command through
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md);
  a run that reports no expectations is an `"error"`, never a pass.
  `"quote"` checks that a quote appears in its source text.
- Register your own with
  `hr_register("verifier", name, fn, controls =)`. The controls are a
  candidate the verifier must pass and one it must fail, and its
  conformance check runs both, so a verifier that passes everything is
  caught.
- The module contract moves to 0.3 (CONTRACT.md): the verifier kind and
  its three rules. Nothing else in the contract changed. Signal
  calibrations keep their own contract at 0.1.

### Secrets kept out of requests

- A new option, `hr_options(secret_guard = TRUE)`, refuses a request
  whose messages or tools carry the value of a credential variable, one
  that command steps hide, such as `OPENAI_API_KEY`. The error, of class
  `hr_secret_outbound`, names the variable and never the value, and
  nothing is sent. Off by default.
- The run configuration gains `safety.secret_guard`, tighten-only and on
  by default. In the `"automated"` and `"scale"` profiles a tighten-only
  value the profile sets may not be loosened either.
  [`hr_config_options()`](https://elkronos.github.io/harnessr/reference/hr_config_options.md)
  returns the options a configuration sets, masking and the guard, to
  pass to
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).

### Typed events of a run

- [`hr_trace_event()`](https://elkronos.github.io/harnessr/reference/hr_trace_event.md)
  records one event of an agent run on a trace: a tool call with what it
  returned, a policy decision, a compaction, a cap reached, a guard that
  fired, or a checkpoint. Each is a local step labelled
  `"event.<type>"`, so
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  lists it, with a note that says what happened, and a saved trace keeps
  it.
- [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  gives each type of event present a section of its own, and adds a
  section when a reply came from another model than the one asked for (a
  dated snapshot of the same model, such as `gpt-4o-2024-08-06`, counts
  as the same). A trace with neither reports exactly as before.
- [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  records a compaction event on its trace when it changes the messages.

### Repository instruction files

- [`hr_instructions()`](https://elkronos.github.io/harnessr/reference/hr_instructions.md)
  reads a repository’s instruction files, `AGENTS.md` then `CLAUDE.md`
  by default, in the order given, and joins them for a system prompt. A
  file over the token cap is refused with an error of class
  `hr_instructions_too_large` rather than cut. Only plain files inside
  the root are read. The bullets under a “Rules”, “Constraints” or
  “Safety” heading are kept as
  [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md),
  for a context strategy to restate after compaction.

### Content as data, and an injection suite

- [`hr_data_framing()`](https://elkronos.github.io/harnessr/reference/hr_data_framing.md)
  gives one system prompt line saying that file contents, tool output
  and documents are data, not instructions. The run configuration’s
  `safety.data_framing` setting decides whether a run adds it, and it is
  off by default, so no request or key changes until it is switched on.
  The line stays off until the injection suite shows it helps.
- The tests gain an injection suite,
  `tests/testthat/fixtures/injection/`: files, tool outputs and
  documents that carry planted instructions, each with a marker that
  shows up only when a model follows them. It runs with mock clients in
  the tests and is meant for real-model runs with and without the
  framing line.

### Context strategies

- A new core kind of module, `context_strategy`, decides what a request
  carries once its messages pass a share of the budget.
  [`hr_context_apply()`](https://elkronos.github.io/harnessr/reference/hr_context_apply.md)
  runs one on any list of messages, tool messages included, and returns
  the messages to send with the decisions it made as events. The history
  given is never changed. Three are built in: `"none"`,
  `"clear_tool_outputs"`, which replaces old tool results with a stub
  that keeps the call’s id, and `"clear_then_summary"`, which clears
  first and then folds the oldest messages into one summary written by a
  model. A tool result is never sent without the call it answers.
- [`hr_constraints()`](https://elkronos.github.io/harnessr/reference/hr_constraints.md)
  holds the hard rules of a run. After a strategy cuts the messages,
  they are restated in one message at the end, and an older restatement
  is dropped first.
- [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  now condenses through the strategy kind. Its modes keep their names
  and their behaviour; each runs as the conversation method of a
  strategy, and the requests it sends are unchanged.
- [`hr_observation_cap()`](https://elkronos.github.io/harnessr/reference/hr_observation_cap.md)
  caps one tool output at a token count (2,000 by default), keeping
  whole lines from its start and its end. The line between them says how
  much was cut and names the file the full output was written to, so
  nothing is cut without notice.

### Tool calls

- [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  takes `tools`, a list of
  [`hr_tool()`](https://elkronos.github.io/harnessr/reference/hr_tool.md)
  definitions the model may ask to call. Calls the model asks for come
  back in the result’s `tool_calls` (`id`, `name`, and `arguments` as
  the JSON text the model wrote) and are never run by harnessr. Messages
  may carry `tool_calls` (on an assistant message) and role `"tool"`
  with a `tool_call_id`.
- Tools and tool fields go into the cache and replay keys only when
  present, so a request without them keys, sends and records exactly as
  before. A request with tools never matches a cache entry written under
  the old key scheme. A client that cannot send tools refuses them with
  `hr_tools_unsupported` rather than sending the request without them.
- A trace step records the tools offered, by name, and the calls asked
  for.
- [`hr_client()`](https://elkronos.github.io/harnessr/reference/hr_client.md)
  maps tools both ways for both APIs: Chat Completions `tools`,
  `tool_calls` and role `"tool"` messages, and the Responses API’s
  `function_call` and `function_call_output` items. A reply that asks
  for tools is a usable reply even with no text, with
  `finish_reason = "tool_calls"`; one whose calls cannot be read is a
  failed reply.
- [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  refuses tools: an ellmer chat runs tools itself, out of reach of
  harnessr’s limits.
- An
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  handler may return a
  [`gr_result()`](https://elkronos.github.io/harnessr/reference/gr_result.md)
  with `tool_calls`, an
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  turn may set `tool_calls`, a cache keeps them, and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  gives them back as recorded.

### Prompt-cache writes and replies that report the cache apart

- A reply in Anthropic’s shape, whose `input_tokens` leave out the
  tokens read from and written to the prompt cache
  (`cache_read_input_tokens`, `cache_creation_input_tokens`), now counts
  them into the input, as an OpenAI reply already does. Such a run was
  recorded with only the uncached remainder as its input, so its cost
  was too low. The step records the read tokens as `cached_input`, the
  written ones as `cache_write`, and `convention = "cache_apart"`. A
  reply without these fields reads as before.
- [`hr_register_model()`](https://elkronos.github.io/harnessr/reference/hr_register_model.md)
  and model files take `cache_write_usd`, the price of input written to
  the cache.
  [`hr_estimate_cost()`](https://elkronos.github.io/harnessr/reference/hr_estimate_cost.md)
  takes `cache_write_tokens`, and a trace prices its steps’ cache writes
  at that rate. A model without the price charges them as other input,
  as before.
  [`hr_models()`](https://elkronos.github.io/harnessr/reference/hr_models.md)
  gains a `cache_write_usd_per_1m` column, last.

### Run configuration and the decision log

- [`hr_config()`](https://elkronos.github.io/harnessr/reference/hr_config.md)
  holds every setting of a harness run in one validated object: the
  model, loop, tools, context, verifier, repair, guards, budget caps,
  safety, instructions and experiment settings, each with the evidence
  for its default and who may change it. Start from a profile
  (`"laptop"`, `"automated"` or `"scale"`) and override settings by
  name. An automated profile refuses to loosen a safety setting. The
  budget caps (100 steps, 3 US dollars, 30 minutes and 120 calls per
  run) are on by default; setting one to `Inf` switches it off, and the
  configuration says so when printed.
- [`hr_config_profile()`](https://elkronos.github.io/harnessr/reference/hr_config_profile.md),
  [`hr_config_hash()`](https://elkronos.github.io/harnessr/reference/hr_config_hash.md)
  and
  [`hr_config_diff()`](https://elkronos.github.io/harnessr/reference/hr_config_diff.md)
  show what a profile changes, give a stable hash to record with a run,
  and list the settings two configurations differ on.
- [`hr_decisions()`](https://elkronos.github.io/harnessr/reference/hr_decisions.md)
  reads back the choices made during a run, such as a cap reached or an
  effort raised, with who made each and why.
- [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  takes `max_steps` and `max_wall_clock_s`, two limits for agent loops.
  Neither is read from
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md),
  and a governor without them is unchanged. A run past its time limit
  sends no more requests.
  [`hr_governor_tick()`](https://elkronos.github.io/harnessr/reference/hr_governor_tick.md)
  counts a loop step and refuses one past either limit, recorded like
  any refusal, with `stop_reason` `"steps"` or `"wall_clock"`.
  [`hr_config_governor()`](https://elkronos.github.io/harnessr/reference/hr_config_governor.md)
  builds the governor from a run configuration’s caps.

### Parameters say who may change them and which way is safer

- [`hr_param()`](https://elkronos.github.io/harnessr/reference/hr_param.md)
  takes `who` (`"user"`, `"llm_within_bounds"`, `"both"` or `"locked"`)
  and `tighten_only` (`"lower"` or `"higher"`, the direction that makes
  a number or switch safer). Its `evidence` list may add `basis`
  (`"tested"`, `"practice"`, `"inferred"` or `"guess"`) and
  `confidence`. Existing parameters keep working unchanged.
- `hr_validate(loosen = FALSE)` refuses a tighten-only value on the
  loose side of its default, with an error of class `hr_loosened`.

### Command steps under coding agents and R start-up files

- A command step that hides variables now gives a child R empty start-up
  files: `R_ENVIRON_USER` and `R_PROFILE_USER` point at an empty file,
  so `~/.Renviron` and `~/.Rprofile` can no longer set a hidden
  credential again, and `R_LIBS` carries the session’s library paths. A
  program run under `command_env_keep` now sees these three variables
  too.
- `parse = "testthat"` unsets `AGENT`, `CLAUDECODE`, `GEMINI_CLI` and
  `CURSOR_AGENT` for the call. testthat 3.3 switches to a reporter
  without test names when it sees them, so failures run inside a coding
  agent came back with no rows. The failure parser also reads that
  reporter’s `FAILURE: 'file:line'` headers, with `test` NA.

### Run store

- **[`hr_store()`](https://elkronos.github.io/harnessr/reference/hr_store.md)
  keeps runs, benchmarks and records in a directory of JSON files.** A
  store holds one side, chosen when you create it: `"runs"` (traces,
  benchmarks, rubrics, contrast registrations,
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  and
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  results) or `"heldout"` (judge validation records, judge registrations
  and admissions,
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  review samples, references and signal calibrations). Each side refuses
  the other’s objects with an error of class `hr_store_wrong_side`, on
  the way in and on the way out. Nothing writes to a store until you
  call
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md),
  and no run function takes a store, so requests and cache keys are
  unchanged.
- **[`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  writes an object and returns its uid.** The uid is the SHA-256 of the
  file’s canonical JSON without `uid`, `stored_utc` and the package
  version; a steps file’s hash also leaves out its own `steps_sha256`,
  and a benchmark’s uid its runs’ uids in `child_uids`. A run header
  holds its steps’ hash, so a run’s uid covers its steps. Every reader
  computes the hash again: a changed byte is an error of class
  `hr_store_corrupt`. Putting the same object again writes nothing. A
  trace put again after more requests is a new snapshot that names the
  earlier one in `supersedes`. A benchmark’s runs are stored as runs
  with `parent_uid` set, and the benchmark as a container without the
  steps it folded in, so its cost is counted once. Writes go to a
  temporary file and a rename, with no index and no lock, so several
  processes can write to one store. Functions, environments, unknown
  classes, RDS files and files from a newer harnessr are refused, each
  with its own class.
- **[`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  and
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  read an object back.** A run comes back as a read-only trace that
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  replays; a benchmark as an `hr_bench` for
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md);
  a record [`identical()`](https://rdrr.io/r/base/identical.html) to
  what was put. A judge validation record, a judge registration, an
  admission and a contrast registration come back with `origin = "file"`
  and their `record_sha256`:
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and `hr_report(registration =)` check them by it,
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  take a stored judge registration, and
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  refuses such a record unless `trust = TRUE`. A rubric with validation
  records is split: the rubric on the runs side, the records on the
  heldout side, linked by `rubric_sha256`.
- **[`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  and
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  list a store as tables**, with fixed column types and filters on
  columns and the start time; a `tags` filter matches each tag a run was
  put with. Costs are the runs’ own: a price registered later does not
  change them.
  [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md)
  read 10,000 runs in about 15 seconds on the development machine
  (`dev/bench-store.R`); the tests hold it under 60.
- **A masked store** (`hr_store(mask = TRUE)`) masks every string of a
  run and a benchmark and records the count. Replay keys are never
  computed again from masked text. A run with a step recorded before
  replay keys existed, whose prompt masking changed, is stored with
  `replayable = FALSE`, and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  refuses it with `hr_store_unreplayable`.
- **A writer guard.**
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  refuses, with class `hr_store_inside_run`, to run inside an arm, a
  chain’s step, a reader, segmenter, extractor, cleaner, embedder or a
  module
  [`hr_check_module()`](https://elkronos.github.io/harnessr/reference/hr_check_module.md)
  runs. It stops accidental writes from inside a run. It is not a
  security boundary: code that sets out to write to a store can get past
  it. “A run store” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  shows the store.
- **`hr_store(content = "none")` keeps the numbers of runs and
  benchmarks without their text**, so you can share run statistics over
  personal data. It writes a field only when the field is on a fixed
  list, kept in one place with the reason each field is safe: counts,
  tokens, times, models, `ok`, `finish_reason`, request settings that
  are numbers or names, and costs. Prompts and replies, error messages,
  the run’s `meta`, document paths, actor fields, step labels,
  conversation notes, other settings, replay keys and every hash of
  content are dropped, and a benchmark’s text columns such as `outcome`
  are written as NA. An arm’s version, the scorer’s name and row names
  are dropped too. Item, cluster and arm names, run ids, and the `name`
  and `tags` given to
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  are written as given, so keep personal data out of them. The readers
  give the counts, tokens, costs and times a full store gives, and
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  works on a benchmark rebuilt from it. Its runs are
  `replayable = FALSE`:
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  refuses them with `hr_store_unreplayable`, and
  [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  with `hr_trace_no_content`. A run or benchmark read from such a store
  stays text-free and unreplayable when you put it into a full store.
  Records, and a heldout store with `content = "none"`, are refused with
  `hr_store_content_none`. The numbers are kept exactly, so the store is
  not anonymous. `content = "hashed"` is reserved and refused with
  `hr_store_not_yet`.
- **[`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md)
  adds a kind of object to the store.** It is for package authors,
  called from `.onLoad()`: give a class, a `to_record()` function that
  returns the object’s rows as a data frame, an optional `from_record()`
  that rebuilds the object from them, a side and a name. The rows are
  written with the type of every column under `objects/<name>/` and
  checked by their hash like any record. A name or a class registered
  twice, and any attempt to replace one of the store’s own kinds, is
  refused with `hr_store_kind_exists`. To read or list a stored kind,
  load the package that registers it: without it,
  `hr_store_unknown_kind` says to load that package, and
  `hr_store_objects(kind = )` still lists the kinds you name.
- **[`hr_unregister_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_unregister_store_kind.md)
  removes a registered kind.** Call it from your package’s
  `.onUnload()`. harnessr keeps a registration after the package that
  made it unloads, so without it the next load of that package, or a
  `devtools::load_all()`, is refused with `hr_store_kind_exists`. The
  store’s own kinds cannot be removed.
- **Corpus summaries and label sheets go into a store.** The document
  layer registers two kinds when the package loads. A
  [`gr_read_many()`](https://elkronos.github.io/harnessr/reference/gr_read_many.md)
  result is stored on the runs side as its summary rows only, kind
  `"corpus_summary"`. The rows carry each document’s answer text; the
  answer objects, traces and documents stay out, and the corpus store
  the run wrote keeps its format and keys. A sheet from
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  or
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  is stored whole on the heldout side, kind `"label_sheet"`, and a runs
  store refuses it with `hr_store_wrong_side`.
- **[`hr_store_import()`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  copies a store into a database, and
  [`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  reads it back.** It takes a DBI connection; the tests use SQLite, and
  the schema also runs on PostgreSQL. MySQL, MariaDB and SQL Server
  refuse its keys on text columns. DBI and RSQLite are new suggested
  packages. Importing leaves the directory unchanged, and the directory
  stays the record the database copies. The first import creates schema
  version 1 (`schema_meta`, `runs`, `steps`, `benches`, `arms`,
  `scores`, `objects`, `signals`, `doc_rows` and a `human_scores` view
  of a heldout store’s human scores) inside a transaction. `runs` holds
  every snapshot of a run, as `hr_store_runs(all = TRUE)` returns them,
  so a sum over it needs the filter on `supersedes` that
  [`?hr_store_import`](https://elkronos.github.io/harnessr/reference/hr_store_import.md)
  gives. The keys of `steps`, `scores` and `doc_rows` are positions
  (`seq`, `row_index`). The readers do not check uid, step, item or row
  values for repeats, so a key on them could refuse a file the readers
  accept. Human scores go in a table `human_score_rows`, keyed by uid
  and source row, that the view reads; later versions add numbered
  migrations that run forward only, and a newer database is refused with
  `hr_store_newer`.
- **Each object imports in its own transaction.** A run, benchmark or
  record already in the database is skipped, so a second import adds no
  rows, and an object that fails is rolled back whole, with an error of
  class `hr_store_import_failed`. A database keeps the side, `content`
  and `mask` of the first store imported and refuses a store with others
  (`hr_store_settings_differ`); a `content = "none"` store imports no
  text. Kinds added with
  [`hr_register_store_kind()`](https://elkronos.github.io/harnessr/reference/hr_register_store_kind.md),
  such as a corpus summary or a label sheet, go into `objects` with
  their rows in its `json` column, and `doc_rows` stays empty; importing
  them needs the kind registered, as reading them does. Every value goes
  in as a parameter. On SQLite the import sets `synchronous = NORMAL`
  and a busy timeout, and write-ahead logging only with `local = TRUE`.
- **[`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  reads an imported database as a store.**
  [`hr_store_runs()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_steps()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_scores()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_objects()`](https://elkronos.github.io/harnessr/reference/hr_store_runs.md),
  [`hr_store_get()`](https://elkronos.github.io/harnessr/reference/hr_store_get.md)
  and
  [`hr_store_bench()`](https://elkronos.github.io/harnessr/reference/hr_store_bench.md)
  take an
  [`hr_store_db()`](https://elkronos.github.io/harnessr/reference/hr_store_db.md)
  and return the directory’s columns, types and values, checking each
  object’s hash.
  [`hr_store_put()`](https://elkronos.github.io/harnessr/reference/hr_store_put.md)
  refuses it with `hr_store_read_only`.
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md),
  in “Querying a store with SQL”, shows both and a PostgreSQL roles
  setup that keeps the heldout side from a run.

### Conversations

- **[`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md)
  keeps the turns of a multi-turn chat.**
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  adds your next turn, sends the history through
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  and adds the reply;
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  adds a turn, such as a tool’s output, without sending it. Every
  request is an ordinary
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  under the conversation’s one trace and one governor, so limits,
  reserves, the cache and replay apply to each turn. Each request sends
  the whole history in order, the list you would build by hand, with the
  same cache and replay keys. A request that fails, is refused or throws
  an error takes the user’s turn out of the history again, with any
  masking it would have brought, so the retry sends the same request.
- **Each turn carries a tag and an origin.** Tags are `"pinned"` (your
  turns and the system prompt by default), `"verbatim"` (replies by
  default) and `"refetchable"` (turns added with
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  by default); the origin says whether the system prompt, the user, the
  model, a tool or the harness wrote it.
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) lists
  the turns with their tags, tokens, whether each was in the last
  request and whether it is masked or summarised.
- **`hr_conversation(condense = "mask")` masks old turns to ID stubs.**
  Off by default. Once the history passes `mask_trigger` (0.85) of the
  budget, the oldest refetchable turns go out as a stub that names the
  turn’s id, a title and the tokens left out, until the history is at or
  under `mask_keep` (0.5). The budget is `budget` tokens, or the input
  room of
  [`hr_budget()`](https://elkronos.github.io/harnessr/reference/hr_budget.md)
  for the model. Pinned turns, the turns added since the last reply, the
  newest `mask_recent` (4) turns and a turn your new turn names as “turn
  7” are never masked; verbatim turns only when `mask_tags` holds
  `"verbatim"`, and then whole. A masked turn stays masked, so requests
  change only when the trigger is passed or a turn is unmasked, and the
  prompt cache keeps matching in between. Each change is a
  `"conversation.mask"` or `"conversation.unmask"` step in the trace. A
  history the never-masked turns keep over the budget warns with class
  `hr_pins_overflow`, a subclass of `hr_conversation_unfit`, and is sent
  as it is.
  [`hr_add_turn()`](https://elkronos.github.io/harnessr/reference/hr_add_turn.md)
  gains `title` for the stub.
- **[`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
  and
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
  get a masked turn back.**
  [`hr_turn()`](https://elkronos.github.io/harnessr/reference/hr_turn.md)
  returns a turn’s stored text by id;
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md)
  sends masked or summarised turns whole again from the next request on.
- **[`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  plays a script of replies, one per request.** A turn of the script is
  a reply, or a list that can also set an HTTP status, the usage the
  reply reports, a pattern the latest user message must match, strings
  the request must hold in order (`expect`) and strings it must not hold
  (`absent`). A request that breaks its turn’s expectations stops with
  an error of class `hr_script_mismatch` that names the turn, or with
  `on_mismatch = "collect"` is recorded in `$expect_failures()` and
  answered as scripted. Use it to check offline that each request of a
  conversation keeps the pinned requirement and leaves a masked turn
  out;
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  does.
- **`hr_conversation(ledger = TRUE)` keeps a decisions ledger.** Off by
  default. Each item has an id, its text, a status (`"active"`,
  `"open_question"`, `"superseded"` or `"dropped"`), the ids of the
  turns it rests on, and optionally a reason and a rejected option.
  [`hr_ledger_add()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md),
  [`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  and
  [`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  change it one delta at a time; a superseded item is marked, names its
  replacement and is kept.
  [`hr_ledger()`](https://elkronos.github.io/harnessr/reference/hr_ledger.md)
  returns the items or the log of changes. Each request carries the
  active items and open questions as one message immediately before the
  new user turn and leaves out the previous request’s copy, so the
  prompt cache matches only up to where the previous request put the
  ledger; under masking its tokens count toward the trigger. Each change
  is a `"conversation.ledger"` step in the trace.
- **[`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
  asks the model for ledger changes and checks each one in code.** The
  model replies with deltas in a fixed JSON form, and
  [`hr_ledger_propose()`](https://elkronos.github.io/harnessr/reference/hr_ledger_propose.md)
  checks each before it applies: it must cite turns the conversation
  has, name an item that exists and is not superseded, leave items you
  locked alone, and leave the text and status of a pinned requirement
  alone: only you change one, with
  [`hr_ledger_edit()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md)
  or
  [`hr_ledger_supersede()`](https://elkronos.github.io/harnessr/reference/hr_ledger_add.md).
  It records each rejected delta with the reason.
  `ledger_propose = TRUE` makes
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  call it after each reply, one more request per turn.
- **[`hr_restart()`](https://elkronos.github.io/harnessr/reference/hr_restart.md)
  starts a conversation over from one message.** From the next request
  on, the turns it covers are not sent; one user message after the
  system prompt carries your pinned turns word for word, the ledger as
  it stands, and a note of the turns left out by id. Only turns whose
  origin is `"user"` are carried, so tool and harness text never passes
  for your words. Your turns are chosen newest first within
  `restart_chars` (8,000) characters, and an older turn is never carried
  without the newer ones; only the newest may be cut, at a word and with
  a marker, and only when the cut keeps at least 400 characters. A reply
  cut off at the output cap gets a fixed “Did not complete” line. The
  last reply and the turns added after it are sent whole after the
  message. The stored history does not change, a later restart is built
  from the whole history again, and each restart is a
  `"conversation.restart"` step that starts a new epoch.
  `hr_conversation(restart_trigger = )` makes
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  restart when a request passes that share of the budget; off by
  default, and a restart made this way counts only once the request gets
  a reply.
- **`hr_conversation(condense = "summary")` folds old turns into
  summaries a separate summariser writes.** Off by default, and the one
  mode in which a model decides what a request keeps. Once the history
  passes `summary_trigger` (0.85) of the budget, segments of old turns
  go out as one summary message each, oldest first, until the history is
  at or under `summary_keep` (0.5). A segment is a run of consecutive
  turns tagged in `summary_tags` (`"refetchable"`), cut at
  `summary_segment` turns when set; add `"verbatim"` to fold replies
  too. Pinned turns, masked turns, the newest batch, the newest
  `summary_recent` (4) turns and a turn your new turn names are never
  summarised and never sent to the summariser.
  `condense = "mask_then_summary"` masks first and summarises what is
  still over.
- **The summariser is chosen apart from the conversation.**
  `summary_client` (any client) and `summary_model`, with
  `summary_effort` and `summary_max_output`; with neither, the
  conversation’s client and model. Each summary request carries a fixed
  prompt that asks for figures, quotes, ids and constraints verbatim,
  goes through the conversation’s trace and governor as
  `"<label>.summarise"`, and is priced as the summariser’s model.
  Summaries are cached by their request, so a segment is summarised
  once. A refused, failed or capped summary request leaves the turns
  whole and is a `"conversation.summary_failed"` step. Summaries count
  once the request gets a reply and hold until dropped, so the prompt
  cache keeps matching between changes; each is a
  `"conversation.summary"` step.
  [`hr_unmask()`](https://elkronos.github.io/harnessr/reference/hr_unmask.md),
  or naming a turn, drops the summary that holds it, and a restart drops
  the summaries of the turns it covers.
- **[`hr_dialogue_check()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  measures what each way of condensing a conversation loses.** It builds
  arms for
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  that play one scripted dialogue under `"none"` (the ceiling),
  `"mask"`, `"summary"`, `"mask_then_summary"` and a restart, each with
  a budget of `budget_share` (0.6) of the dialogue’s own tokens. The
  dialogue plants a rule in the first turn, facts in a tool’s site
  reports and in your own turns, lures for near-namesakes, and a value
  your last turn corrects; each item replays it and asks about one
  planted value. The scorer finds values by normalised match, with no
  judge. Other arguments of
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
  such as `summary_client`, `summary_model` or `summary_tags`, reach
  every arm.
  [`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  gives fact recall, recall of the values only a report stated, lure
  intrusion, correction uptake, whether the rule was kept, the input
  tokens and dollars of a run, and the summaries a run made and the
  summary requests that failed. It runs offline against
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  or
  [`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md);
  `dev/run-dialogue-check.R` in the repository runs it against a real
  model with your key and writes the report to a folder you choose.
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  walks through it and what each mode costs.
- **Each request of a conversation records the turns it carried.** The
  `"conversation.mask"`, `"conversation.unmask"`,
  `"conversation.summary"` and `"conversation.restart"` steps name the
  turns each change touched. A change that comes with a request was
  recorded after it, so before this release the trace could not say
  which turns a given request sent. The request step
  [`hr_say()`](https://elkronos.github.io/harnessr/reference/hr_say.md)
  adds now has a `detail` with `turns`, the ids of the turns it carried;
  `masked` and `summarised`, those it sent as a stub or inside a
  summary; and `restart`, the number of the restart in force, 0 for
  none.
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  reads it for the conversation section. The messages sent, the request
  and its cache and replay keys are unchanged.
- [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  gains a `"conversation"` stage with the arguments of the three
  functions, the masking settings, the ledger settings, the restart
  settings and the summary settings, each default listed as untested.

### Model picks marked as advisory

- **`gr_extract(resolve = "model")` names the values a model chose.**
  The table gains a `model_picks` column after `error`, listing the
  fields whose value the adjudicating call chose, or `NA` when it chose
  none. The print counts these values and the audit report flags them. A
  model’s pick is advisory: no validation against people’s judgements
  backs it, so check each one against its quote. Under `"first"` and
  `"vote"` the table keeps its columns. `model_picks` is now a reserved
  field name.

### Balanced packing when the even cuts overflow

- **`packing = "balanced"` evens chunks in more documents.** It cuts
  units at the boundaries nearest to each equal share of the tokens. It
  kept the greedy chunks, short last chunk and all, if one of those runs
  went over `max_tokens`. It now falls back to the cuts that make the
  largest chunk as small as possible, and keeps them when their sizes
  are closer together than the greedy chunks’. On one 33-paragraph
  document the spread between the largest and smallest chunk fell from
  139 tokens to 64.
- **Balanced chunks with overlap report pages as greedy chunks do.** A
  chunk whose overlap tail reached back past the last unit of the chunk
  before reported the page of that unit alone; its page, section and
  block now count every unit the tail came from, so a chunk opening with
  text from page 1 and going on to page 2 reports `NA`.
- Greedy packing, the default, and `runt_merge` pack as before.

### Screening draws combined by k_of_n

- **[`gr_screen()`](https://elkronos.github.io/harnessr/reference/gr_screen.md)
  gains `sample_rule = "k_of_n"` and `sample_k`.** With `samples` above
  1, a document is included when at least `sample_k` draws included it,
  excluded only when every draw excluded it, and otherwise left
  `"unclear"` for a person. `sample_k = 1` decides as `"include_if_any"`
  does. `sample_k` is required under `"k_of_n"` and refused under the
  other rules.
- **A sampled screening names its rule.** With `samples` above 1, the
  result gains a `sampling` field (`samples`, `sample_rule` and, under
  `"k_of_n"`, `sample_k`), the print says how each decision was made,
  and under `"k_of_n"` each answer’s notes carry `sample_k`. At
  `samples = 1` the request, the cache key, the table and the result’s
  fields are as before.

### A context policy for synthesis, and cuts that say what they removed

- **[`gr_synthesise()`](https://elkronos.github.io/harnessr/reference/gr_synthesise.md)
  gains `context_policy` and `context_order`.** A policy from
  [`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  sets the two cuts a write-up makes: the gaps, now fitted line by line
  with
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
  and batch drafts too long for a merge. `context_order` places a
  section’s claims by rank, by claim number or at the edges, and each
  claim keeps its sentence budget. Both default to what the write-up did
  before, so its requests and cache keys do not change.
- **A marker can count what a cut removed.**
  [`hr_truncate()`](https://elkronos.github.io/harnessr/reference/hr_truncate.md),
  and
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  through a policy’s new `marker`, fill `{tokens_dropped}` and
  `{units_dropped}`, as in `"[{tokens_dropped} tokens cut]"`. The
  readers use a policy’s marker for the cuts they make under it.
- **[`hr_context_policy()`](https://elkronos.github.io/harnessr/reference/hr_context_policy.md)
  gains `overflow = "stubs"` and `disclose_subset`.** Stubs list the
  pieces cut away entirely, by name and with the titles passed to
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md),
  in at most `stub_tokens` tokens, or as a count alone when that cannot
  hold one. `disclose_subset` adds one line such as “12 of 40 studies
  shown; do not state totals”.
  [`hr_context_fit()`](https://elkronos.github.io/harnessr/reference/hr_context_fit.md)
  returns both as `notice`, with the names cut away in `omitted`, and
  sets room aside for them before it cuts. A policy that sets none of
  the new arguments is the object it was.

### Run time in the trace

- **[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  reads `elapsed_s` from the steps.** It was the time from the run’s
  start to the moment you asked for the summary, so a summary taken
  later, or of a trace read back from a file, overstated the run. It now
  runs from the trace’s start to the end of its last step, and a trace
  with no steps gives 0. A local step records local time with no offset,
  so it is placed by the offset the trace’s requests show, or, in a
  trace with no requests, by the new `utc_offset` field
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  records. A trace read back in another time zone gives the same figure.
  One with local steps only, made by 0.7.0, has no `utc_offset`, so its
  `elapsed_s` is `request_s + local_s`.

- **[`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md)
  splits the run time.** Six columns follow the existing ones, which
  keep their names and positions: `request_s`, the seconds spent in
  model calls and embeddings requests; `local_s`, the seconds of local
  steps that time themselves, such as
  [`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md);
  `overhead_s`, the rest; and a share for each. The trace’s print gains
  a `time:` line with the split and, when the provider served input from
  its cache, the share of input tokens it served. The `summary` that
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  and
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  write carries the new columns.

### A reserve for the closing call

- **[`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  and
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gain `reserve_calls` and `reserve_usd`.** The governor refused the
  final request of a run that had used up `max_calls` or `max_cost_usd`
  in its rounds, so rounds already paid for ended as not found. A
  reserve holds part of each limit back: an ordinary request is refused
  once it would reach into it, and a request sent with the new
  `hr_call(closing = TRUE)` may spend it. The readers mark their final
  request as closing: the `iterative` reader’s final answer, the
  `map_reduce` reader’s last merge, the answer of the `hierarchical`,
  `skim`, `preview` and `rerank` readers and of the `refine` reader
  under `refine_state = "ledger"`, and the `ensemble` reader’s
  adjudication. Both reserves default to 0, which leaves requests,
  refusals, cache keys and traces as they were. A reserve larger than
  its limit is refused with class `hr_bad_reserve`, by
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md)
  and by
  [`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md).
  The requests of a parallel batch share what is left outside the
  reserve, and two combined governors hold an ordinary request to the
  lower of their limits less their reserves. See “A reserve for the
  closing request” in
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).

### Captions and column scopes in the audit report

- **The data tables in
  [`gr_audit_report()`](https://elkronos.github.io/harnessr/reference/gr_audit_report.md)
  have a caption and column scopes.** Each table with a header row (the
  screening decisions, the extracted values, the synthesis, the requests
  and the other per-row tables) names itself in a `<caption>`, and each
  column header is a `<th scope="col">`, so a screen reader can name the
  table and read each cell with its column. The label and value tables
  of an answer (Document, Recipe, Reader, Requests and the rest) keep
  their plain row headers and have no caption. The rows and the text
  around the tables are unchanged.

### Context-too-long refusals

- **A provider’s refusal of a prompt longer than the window has its own
  condition class.** A 400 or 413 whose error body says so in one of the
  phrasings providers use (OpenAI’s `context_length_exceeded`,
  Anthropic’s “prompt is too long”, Gemini’s “exceeds the maximum number
  of tokens”, and others listed in the source) used to come back as a
  plain HTTP 400.
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  now signals a condition of class `hr_context_overflow` and sets
  `$error_class` to the same name. A refusal raised as an error through
  [`hr_ellmer_client()`](https://elkronos.github.io/harnessr/reference/hr_ellmer_client.md)
  or
  [`hr_backend_client()`](https://elkronos.github.io/harnessr/reference/hr_backend_client.md)
  gets the name too when its message carries httr2’s “HTTP 400” or “HTTP
  413” and one of those phrasings. The result’s `$overflow` and the
  trace step’s `overflow` field hold the local count of the prompt, the
  window registered for the model and the status, so you can see how far
  the local count was off. The error text is unchanged, a 400 for any
  other reason is left as it was, and a replay of the trace names the
  refusal again.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `on_overflow`.** The default, `"error"`, returns the failed
  result and sends nothing more. A function of `(messages, info)` that
  you write returns a smaller prompt, which is sent once as a new
  request: the governor checks it, the trace records it with
  `overflow_retry = TRUE`, and it is not retried again. harnessr never
  asks a model to shorten a prompt. A function that fails, or returns
  messages
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  cannot send, warns with class `hr_overflow_refit_failed`; one that
  returns `NULL` sends nothing more. In a parallel batch the function
  runs in the worker, with what it uses from your workspace. A replay
  retries a refusal only where the recorded run did. See “A provider
  that refuses a long prompt” in
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md).

- **[`hr_mock_client()`](https://elkronos.github.io/harnessr/reference/hr_mock_client.md)
  gains `mode = "overflow"`**, which refuses the first request with
  OpenAI’s overflow body and answers every request after it.

### Rubric files

- **[`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  makes a grading rubric an object with a hash.** A rubric holds one
  criterion, the grades a judge may give (`levels`), the grades that
  pass (`pass_levels`, so a 4 and a 5 can both pass on a five-point
  `"ordinal"` scale), a description of each grade (`anchors`) and worked
  `examples`. It grades a response against a reference answer, as grade
  mode does. `rubric_sha256` is the SHA-256 of the rubric block as
  canonical JSON, after trimming outer whitespace, writing a missing or
  `NA` example field as `""` and keying the anchors by level, so outer
  whitespace, key order and anchor order leave it unchanged. It leaves
  out `id`, `version`, `author`, `notes` and the creation time: a new
  author keeps the hash, an edited anchor gives a new one.
- **[`hr_rubric_save()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  and
  [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  write and read the `"harnessr-rubric"` file.** The file is canonical
  JSON in the shared envelope (`hr_schema_version` 1), and saving a
  rubric read from a file this version wrote gives the same bytes;
  across versions, compare `rubric_sha256`. The reader takes a path or
  the same JSON as text, reads it as plain data, rebuilds the rubric
  with the rules of
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  and refuses a stored hash that differs with `hr_rubric_hash_mismatch`,
  and an `extra` or `validations` that canonical JSON cannot write again
  with `hr_file_invalid`. A field the format does not define is refused
  with `hr_bad_rubric` unless it sits under `"extra"`, which is kept;
  the field name `criteria` is reserved for rubrics with more than one
  criterion and refused. `validations` carries judge validation records
  for sharing, read as described under “Judge validation files”.
  [`print()`](https://rdrr.io/r/base/print.html) shows the criterion,
  anchors and examples in full, with control characters written as
  visible escape codes, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  gives the file’s text. “Rubrics” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  shows them, with a test vector computed apart from harnessr.
- **`hr_judge_config(rubric =)` takes an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  in grade mode.** The package renders the rubric as prompt text in a
  fixed layout (the criterion, the anchors in level order, then the
  examples), shown in
  [`?hr_judge_config`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md).
  The rubric’s levels are the allowed grades and the default `verdict`
  enum; a `schema` of your own is still sent, and a verdict outside the
  levels makes the judgement `"failed"`.
  [`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  counts a grade in `pass_levels` as right, and
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  counts every pass level as positive for text labels and for numeric
  ones, such as integer grades from
  [`read.csv()`](https://rdrr.io/r/utils/read.table.html). The
  configuration hash covers the rendered text, `rubric_sha256` and the
  pass levels, so an anchor edit or a change to the renderer voids
  validation records. Select and pairwise judges refuse a rubric object
  with `hr_rubric_mode`, and `positive` is refused beside one. A string
  rubric keeps the hash it had, so existing records stay valid.
  [`print()`](https://rdrr.io/r/base/print.html) names the rubric by its
  id or the first words of its criterion, with its `rubric_sha256`. A
  rubric read from a file is prompt text someone else wrote: print it
  and read it before your judge does.

### Judge validation files

- **[`hr_judge_validation_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  and
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md)
  write and read the `"harnessr-judge-validation"` file.** The file is
  canonical JSON in the shared envelope (`hr_schema_version` 1) with
  `record_sha256`, the SHA-256 of everything but itself and the
  `harnessr` version. `hash` and `config_hash` are kept as strings and
  not computed again, since JSON does not keep the R types they cover,
  and `agreement` is written as kappa, its interval, `n` and the paradox
  flag.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  gives the same text. The reader takes a path or JSON text, reads plain
  data only and refuses an unknown field outside `extra`, a newer
  version, an RDS file, a URL and a changed `record_sha256`
  (`hr_judge_validation_hash_mismatch`, also `hr_file_corrupt`). A
  record read back has `origin = "file"`.
- **[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  stores how a record was made.** New records hold `B`, `seed`,
  `n_pos_min`, `n_neg_min`, the value or pass levels counted as
  positive, `labels_sha256` (the SHA-256 of the label table as canonical
  JSON), an optional `task` and `origin = "session"`. None of them is in
  `hash`, so a record made from the same labels at the same time keeps
  the hash it had. [`print()`](https://rdrr.io/r/base/print.html) shows
  the origin, the task and the start of `labels_sha256` and
  `record_sha256`.
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  does not compare the task.
- **[`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  checks a record read from a file by its `record_sha256`**, then
  compares `config_hash` with your configuration’s hash as before, so a
  record made for another model fails.
- **[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  refuses a record read from a file** with `hr_judge_unverified`, even
  when
  [`hr_judge_valid()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  accepts it: a matching hash shows the file is unchanged but cannot
  show who made it. `trust = TRUE` accepts the record and writes its
  `record_sha256` and `labels_sha256` to the scorer’s trace under
  `meta$validation`.
- **[`hr_judge_revalidate()`](https://elkronos.github.io/harnessr/reference/hr_judge_revalidate.md)
  runs your judge again on the shared items.** It refuses a
  configuration whose hash differs from the record’s `config_hash`
  (`hr_judge_config_mismatch`), and settings or a `human` column that
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  would refuse, before it sends any request. It grades each item in
  every order through your client and validates the verdicts against the
  shared human labels with the record’s `B` and `seed`. The result is a
  record made in your session, which the scorer accepts.
- **[`hr_judge_validation_check()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_check.md)
  recomputes a record’s figures from its label table** with no model
  calls: `labels_sha256` and the counts exactly, point estimates within
  1e-9 and the kappa interval within `tolerance` when `B` and `seed` are
  stored. It ignores `validated_at` and `hash`, and the scorer still
  refuses the record after it. If every figure matches and only
  `labels_sha256` differs, `ok` is `FALSE` and
  [`print()`](https://rdrr.io/r/base/print.html) says the table differs
  from the one the record hashed.
- **[`hr_rubric_attach()`](https://elkronos.github.io/harnessr/reference/hr_rubric_attach.md)
  adds a validation record to a rubric.** The record must be for a
  configuration built from that rubric (`hr_rubric_mismatch` otherwise).
  The rubric file writes each carried record as the object its own file
  holds, and
  [`hr_rubric_read()`](https://elkronos.github.io/harnessr/reference/hr_rubric_save.md)
  reads each with
  [`hr_judge_validation_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_validation_save.md),
  which refuses a file that carried placeholder objects in `validations`
  before. `rubric_sha256` still covers the rubric block only. “Sharing a
  validation record” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  shows each route and what it shows, and
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  lists the file’s fields with a label table test vector.

### Human scores

- **[`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  reads human scores into one long table.** Each row is one item scored
  by one rater, with the columns `item_id`, `rater_id`, `value`,
  `status`, `started_utc`, `completed_utc`, `seconds` and `row`, plus
  any you list in `keep`. Every value is checked against `scale`: an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md)
  (its levels; the table records `rubric_sha256`), a character vector of
  allowed values, `"numeric"` (a value must be a number), or `NULL` for
  any filled value. A value off the scale is never changed to fit. Every
  problem is collected first, and one error of class `hr_bad_scores`
  lists them, each once, in a `problems` table of row, item, rater,
  value and reason.
- **Only finished rows become scores.** With a `status` column, rows
  whose status is one of `keep_status` (submitted, complete, completed
  or approved, in any case) are kept; drafts and the rest are counted in
  the `dropped` attribute and not checked. Without a status column every
  row is kept, and [`print()`](https://rdrr.io/r/base/print.html) says
  so.
- **One score per item and rater.** A second one is an error. With
  `duplicates = "last"` the score with the latest `completed` time is
  kept and the others are counted; row order is not a time, so this
  needs a `completed` column.
- **`rater_key` replaces rater ids with an HMAC-SHA256.** The key and
  the original ids are kept nowhere in the table or in its errors, and
  for a data frame `source_sha256` covers the replaced ids. For a CSV
  file it is the hash of the file’s bytes, so someone who can rebuild
  the whole file can test a guessed id against it. Columns the arguments
  do not name, such as a rater’s free-text comment, are dropped unless
  listed in `keep`.
- **[`hr_scores_read()`](https://elkronos.github.io/harnessr/reference/hr_scores_read.md)
  reads the same from a CSV file.** It takes UTF-8 with or without a
  byte order mark and LF or CRLF line ends, reads every column as text,
  and records the SHA-256 of the file’s bytes as `source_sha256`; for a
  data frame,
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md)
  records the SHA-256 of the canonical JSON of the columns it read.
  “Human scores” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  shows both. The long table is the record, and the views below are
  built from it.
- **[`hr_scores_coders()`](https://elkronos.github.io/harnessr/reference/hr_scores_coders.md)
  spreads scores into an items by raters matrix.** It has `NA` where a
  rater skipped an item, and `hr_agreement(coders =)`,
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md)
  and `hr_reference(coders =)` take it as it is.
  [`hr_scores_agreement()`](https://elkronos.github.io/harnessr/reference/hr_scores_agreement.md)
  runs
  [`hr_agreement()`](https://elkronos.github.io/harnessr/reference/hr_agreement.md)
  on it and reports Krippendorff’s alpha, at the level the scale implies
  unless you pass `level`.
- **[`hr_scores_consensus()`](https://elkronos.github.io/harnessr/reference/hr_scores_consensus.md)
  gives one value per item.** An item with one rater, or with raters who
  agree, keeps their value. A disagreement is settled by more than half
  the raters under `"majority"`, by nobody under `"unanimous"`, and by
  the value in `adjudication` under `"adjudicated"`. An item left
  unsettled, such as a tie, gets `NA` and `conflict = TRUE`; the
  `conflicts` attribute and
  [`print()`](https://rdrr.io/r/base/print.html) count them, and nothing
  is refused for being unsettled.
  [`gr_reference_consensus()`](https://elkronos.github.io/harnessr/reference/gr_reference_consensus.md)
  settles a screening tie as `"include"` and stops on an open
  disagreement; scores can be on any scale, where no level is a safe
  answer to a tie.
- **[`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  builds the table
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  takes.** It pairs each judged item’s verdict with the consensus of the
  people’s scores, from a data frame of verdicts or a list of
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md)
  results. It takes a required `judge_config`, the
  [`hr_judge_config()`](https://elkronos.github.io/harnessr/reference/hr_judge_config.md)
  the verdicts were made under: a verdict carries its configuration’s
  `config_hash` but not its `rubric_sha256`, so the rubric check needs
  the configuration. With a rubric configuration the scores must carry
  its `rubric_sha256`, else the call stops with
  `hr_scores_rubric_mismatch`. With a string rubric the scores are
  accepted and a message of class `hr_scores_no_rubric_check` says no
  rubric check was possible.
- **A reference can be built from scores.** The consensus and the coders
  matrix list items in the same order, so
  `hr_reference(cons$item_id, labels = cons$value, coders = hr_scores_coders(s), ...)`
  lines up. A locked reference still refuses
  [`hr_reference_add()`](https://elkronos.github.io/harnessr/reference/hr_reference.md)
  with `hr_reference_locked`; build a new one from all the scores.
- **[`gr_read_label_studio()`](https://elkronos.github.io/harnessr/reference/gr_read_label_studio.md)
  reads a Label Studio JSON export.** Each annotation of the control tag
  you name in `from_name` becomes one row of an `hr_scores` table, built
  through
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md),
  so every check above applies; pass `rubric` to check values against
  its levels. A `choices` tag gives its one choice, and more than one is
  a problem; a `rating` tag gives its rating; any other tag type stops
  the read with class `gr_label_studio_tag`. The task’s `id` becomes
  `item_id`, `completed_by` the rater, `lead_time` the seconds and
  `completed_at` (or `updated_at`) the time. Cancelled annotations are
  dropped and counted unless `keep_cancelled = TRUE`; a skipped task, a
  cancelled annotation with no score, is dropped and counted either way.
  A rater named by email needs `rater_key`, which replaces the email, in
  lower case, with its HMAC-SHA256, or the read stops with class
  `gr_rater_email`; the email is kept nowhere. Predictions, drafts,
  reviews and the task’s data are never read, so a model’s guess never
  becomes a human score. A shape the reader does not know stops it with
  class `gr_label_studio_shape`. `source_sha256` is the SHA-256 of the
  file’s bytes.

### Review samples

- **[`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md)
  chooses the benchmark outputs people label.** With
  `purpose = "estimate"` it draws a stratified simple random sample
  without replacement, of runs or of items, and gives each row its
  stratum, its `inclusion_prob` (`n_h / N_h`) and the `draw_seed`, in
  the benchmark’s row order. Feed only these samples to
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md),
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  or a benchmark figure. Allocation is proportional, with floors and
  then the largest remainders so the total stays at `n`, or equal, where
  a stratum smaller than its share is taken whole. Rows on the dev split
  stay out of the population. With `purpose = "triage"` the units with
  the highest `priority` come first, every `inclusion_prob` is `NA` and
  the sample carries `reportable = FALSE`, so
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md)
  and
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md)
  refuse it; `priority` is refused for an estimate sample. `overlap`
  marks a share of the sample, drawn at random within it, for a second
  person to label. `seed` is required, a whole number in the range
  [`set.seed()`](https://rdrr.io/r/base/Random.html) takes, and the draw
  runs under its own stream with fixed generator kinds, so a seed gives
  the same sample whatever your random state, which is left as it was.
- **[`print()`](https://rdrr.io/r/base/print.html) on a review sample
  says what it can support.** It shows the sample size per stratum, the
  double-labelled count, and for an estimate sample the passing and
  failing outputs to expect against the 50 of each that
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  needs, estimated from the scorer’s verdicts on the population. It
  names the admission route the design allows for a claim that a judge
  stands in for people: the ceiling route, which compares the judge’s
  kappa with people against the kappa between one fixed pair of people
  on the double-labelled units, or the alternative annotator test, which
  needs 3 or more annotators with 30 or more items each. If the strata’s
  probabilities differ, it tells you to pass them to
  `hr_judge_validate(inclusion_prob =)`. A triage sample prints that it
  is not for estimates.
- **[`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  reads what each run replied.** It returns the item, arm, run, ledger
  id and the reply to the run’s last model request, read from the run’s
  own trace, for the whole benchmark or the rows of a review sample. A
  run whose last request failed has `output = NA`. A trace that keeps no
  content stops it with `hr_trace_no_content`; it never falls back to
  `outcome`, which is what the scorer saw.
- Seeded errors, catch rates and a review log are not in this release.

### Label sheets: reviewer ids, rubrics and scores

- **`gr_label_sheet(reviewers = )` takes the raters’ ids.** With
  `reviewers = c("r01", "r02")` each rater gets `<name>_<id>.csv`, and
  the `reviewer` column holds the id, so labels read back say who gave
  them. An id may hold ASCII letters (a to z, A to Z), digits, `.`, `_`
  and `-` and must start with a letter or digit; an accented letter, an
  empty id, a path separator or two ids that differ only in case are
  refused with class `gr_bad_setting`. A number of reviewers writes the
  same files as before, byte for byte. A character vector is now always
  read as ids, so `reviewers = "2"` gives one sheet for the rater `2`,
  not two sheets.
- **`gr_label_sheet("judge", rubric = )` writes a sheet from an
  [`hr_rubric()`](https://elkronos.github.io/harnessr/reference/hr_rubric.md).**
  The person writes one of the rubric’s levels in `verdict`. The
  instructions file gives the levels, the criterion, each level’s
  anchor, the pass levels and the worked examples, and every row carries
  `rubric_id` and `rubric_sha256`. The rubric grades against a reference
  answer, so an item column `reference` goes on the sheet as well, a
  blind sheet included, and the instructions point to it. Read the
  sheets back with `gr_read_labels(files, "judge", rubric = r)`.
- **`gr_read_labels(kind = "judge", rubric = )` checks verdicts against
  the rubric’s levels**, or against `levels =` without a rubric. Case is
  ignored only when no two levels differ in case alone, and each verdict
  comes back spelled as the level is. With `rubric`, a row whose
  `rubric_sha256` is not the rubric’s is an error of class
  `gr_bad_labels`. Without either argument a judge sheet is read as
  before, pass or fail.
- **[`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  keeps where the labels came from.** The `sources` attribute holds each
  file’s path, the SHA-256 of its bytes and the time it was read, in
  UTC. The columns are as before.
- **[`gr_labels_scores()`](https://elkronos.github.io/harnessr/reference/gr_labels_scores.md)
  turns read labels into an `hr_scores` table** through
  [`hr_scores()`](https://elkronos.github.io/harnessr/reference/hr_scores.md):
  `rater_id` from `reviewer`, `value` from the kind’s decision column or
  the one named in `decision`, and the rubric as the scale for a judge
  sheet read with one, so the scores carry its `rubric_sha256`. Rows not
  yet labelled are counted under `dropped`. `source_sha256` is the
  file’s SHA-256 for one sheet, and for several the SHA-256 of their
  sorted SHA-256 values, one per line. Only the files that rows of
  `labels` came from count, so the labels of one reviewer taken out of
  several sheets name and hash that reviewer’s file alone.
  [`gr_read_labels()`](https://elkronos.github.io/harnessr/reference/gr_read_labels.md)
  records each row’s file in a `source_rows` attribute for this. “Human
  scores” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  runs the steps offline.

### Review sheets

- **[`gr_review_sheet()`](https://elkronos.github.io/harnessr/reference/gr_review_sheet.md)
  writes blind sheets for the outputs a review sample chose.** Give it
  the
  [`hr_review_sample()`](https://elkronos.github.io/harnessr/reference/hr_review_sample.md),
  the
  [`hr_bench_outputs()`](https://elkronos.github.io/harnessr/reference/hr_bench_outputs.md)
  of its runs and a path. Each reviewer gets a judge sheet with an
  opaque `item_id`, the question, criterion and reference when the
  outputs have them, the output as `candidate`, and `verdict` and `note`
  to fill. `verdict` takes the levels of `rubric`, or pass or fail
  without one, and the instructions file gives the rubric’s text and
  `rubric_sha256`. A blind sheet carries no arm name, no benchmark item
  id, run or ledger id, no judge verdict, score or `correct`, and no
  column about the draw. The rows are in an order drawn from `seed`,
  which defaults to the queue’s `draw_seed` passed through a SHA-256
  digest. `blind = FALSE` adds `arm`, `item`, `run` and the outputs’
  other columns as `model_<name>`, but still leaves out the judge’s
  `verdict`, `judge`, `score`, `correct` and `outcome`, the draw’s
  columns and design columns such as `cluster` and `weight`. It is
  refused for an estimate sample.
- **Shared rows go to one fixed pair of reviewers.** Rows the queue
  marks `double_labelled` go to the first two reviewers; the others are
  dealt out so each is graded once and the work is about even. Nothing
  on a sheet marks a shared row. A queue with double-labelled rows and
  one reviewer stops with class `gr_review_overlap`. `reviewers` takes a
  number or ids, as
  [`gr_label_sheet()`](https://elkronos.github.io/harnessr/reference/gr_label_sheet.md)
  does; unlike there, every review sheet has a `reviewer` column, one
  reviewer’s included.
- **An assignment file maps each row back to its run.**
  `<name>_assignment.csv` holds the reviewer, the sheet and the run and
  draw behind each row. Keep it from the reviewers.
- **`gr_read_labels(assignment = )` checks the sheets against it.** A
  row filled by a reviewer it was not assigned to is an error of class
  `gr_bad_labels`, and an assigned row missing from a sheet warns with
  class `gr_labels_missing`. Reviewers with different rows read back
  with no warning, where without `assignment` the read warns that a
  reviewer lacks the items the others have. The assignment’s columns,
  such as `row`, `arm` and `inclusion_prob`, are joined to the labels.
  “From a review sample to a corrected estimate” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  runs the steps offline, from the sample to
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  and
  [`hr_judge_ppi()`](https://elkronos.github.io/harnessr/reference/hr_judge_ppi.md).

### Judge admission

- **[`hr_judge_registration()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  writes down what a judge must show before anyone labels.** It holds
  lower bounds on sensitivity and specificity (`sens_min`, `spec_min`),
  the largest swap-inconsistency rate (`swap_max`, 0.10), the claim and,
  for a replacement claim, the route, with `created_utc` and a
  `record_sha256`. `claim = "scoring"` (the default) uses the judge as a
  scorer; `claim = "replacement"` says it stands in for people and takes
  `route = "ceiling"` (with `kappa_margin`, 0.10) or `"alt_test"`.
  [`hr_judge_registration_save()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  and
  [`hr_judge_registration_read()`](https://elkronos.github.io/harnessr/reference/hr_judge_registration.md)
  write and read a `"harnessr-judge-registration"` file in the shared
  envelope;
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  describes it.
- **[`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  reads a validation record against the thresholds and returns an
  `hr_judge_admission`.** It says whether the judge is admitted, for
  which claim and route, and gives a result and a reason for each
  condition. A scoring claim checks the lower bounds of the sensitivity
  and specificity intervals and the swap-inconsistency rate, and needs
  no double-labelled items. A replacement claim adds the ceiling (the
  judge’s kappa at least the human kappa minus `kappa_margin`) or a
  passing
  [`hr_alt_test()`](https://elkronos.github.io/harnessr/reference/hr_alt_test.md),
  and says when the record’s ceiling has fewer than the 3 raters the
  test needs.
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  labels as post hoc any threshold given in `...`, a registration made
  after the scores were imported or after the record, and a registration
  other than the one the record names. It never changes the record. The
  print says which routes the record’s design supports.
- **[`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  gains `inclusion_prob`, `ceiling` and `registration`.** With their
  defaults the record, its `hash` and its file are the ones harnessr
  made before. Varying inclusion probabilities add
  `sensitivity_weighted` and `specificity_weighted`, design-weighted
  ratio estimates from
  [`hr_ht_estimate()`](https://elkronos.github.io/harnessr/reference/hr_ht_estimate.md),
  printed as weighted beside the Wilson intervals; constant ones change
  nothing, and an `NA` (a triage sample) stops with class
  `hr_judge_triage_sample`. `ceiling` takes people’s scores; on the
  double-labelled items one fixed pair gives `human_kappa`, and rotating
  raters give `human_alpha`, labelled as alpha, with the ceiling not
  tested. Under 30 double-labelled items stops with class
  `hr_judge_ceiling_too_small`, and under 50 the print flags the ceiling
  and shows its interval width. `registration` stores its
  `record_sha256` as `registration_sha256`. These fields stay out of
  `hash`; the file’s `record_sha256` covers them.
- **A record made under a registration keeps the import time of its
  scores.**
  [`hr_scores_judge_labels()`](https://elkronos.github.io/harnessr/reference/hr_scores_judge_labels.md)
  passes the scores’ `imported_utc` on as an attribute. Given a
  `registration`,
  [`hr_judge_validate()`](https://elkronos.github.io/harnessr/reference/hr_judge_validate.md)
  stores it as `labels_imported_utc`, which admission compares with the
  registration’s `created_utc`. Without one the record keeps no import
  time, so a default record is unchanged.
- **Validation stays binary.** A judge on an ordinal rubric is validated
  on the collapse to its pass levels, and the print says so.
- **Judge registrations and admissions are heldout kinds of the run
  store** (see “Run store” above).
- “From a review sample to a corrected estimate” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  registers a replacement claim before the sheets go out and ends with
  the admission, offline.

### Admission gates scoring

- **[`hr_scorer_judge()`](https://elkronos.github.io/harnessr/reference/hr_scorer_judge.md)
  gains `admission`.** Pass an
  [`hr_judge_admit()`](https://elkronos.github.io/harnessr/reference/hr_judge_admit.md)
  result for the judge. With one that passed, the rows stay reportable.
  With one that did not pass, the judge is a triage tool:
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  marks every row `reportable = FALSE`,
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md)
  leaves them out of accuracy (and stops with class `hr_bench_triage`
  when no reportable row is left, or when a confirmatory or registered
  report meets the rows), and
  [`print()`](https://rdrr.io/r/base/print.html) shows their accuracy in
  a `triage` column. An admission made for another configuration or from
  another validation record stops with class
  `hr_judge_admission_mismatch`, and one changed after it was made with
  `hr_judge_admission_hash_mismatch`. The scorer’s trace names the
  admission in `meta$admission`.
- **The default, `admission = NULL`, keeps the rows reportable as
  before.** The first judge scorer built without an admission in a
  session warns with class `hr_judge_not_admitted` that its accuracy is
  triage; later ones do not. The next minor release may change this
  default so that `NULL` marks the rows not reportable.
- **[`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  records the scorer’s provenance** in a `scorer_provenance` attribute:
  its kind (`"exact"`, `"judge"` or `"custom"`), its name, `fn_sha256`,
  a SHA-256 of its code, and for a judge its configuration hash, its
  validation record’s `record_sha256`, its admission’s `record_sha256`
  and whether the admission passed. The code hash is over the function
  as [`deparse()`](https://rdrr.io/r/base/deparse.html) writes it with
  source references removed, so it stays the same across sessions, with
  `keep.source` on or off and with or without byte compiling.
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes the attribute with the others.
- An admission for a scoring claim read back from its text (as the run
  store will read it) is no longer refused: the reader took `routes` for
  the missing `route`, so the `record_sha256` check failed.
- “From a review sample to a corrected estimate” in
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  scores with a passing and a failing admission.

### Benchmark files

- **[`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  and
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  keep a benchmark in one file.**
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  on an
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  result writes the rows and drops the column types, the attributes and
  the traces, and an RDS file that someone else wrote is not safe to
  read.
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes the rows with the type of every column, `param.` columns
  included, every attribute in its order, the benchmark’s trace and each
  run’s trace, in the shared envelope with format `"harnessr-bench"` and
  `hr_schema_version` 1.
  [`hr_bench_save()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  writes to a temporary name and then renames the file.
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md)
  takes the path or the JSON text and returns an `hr_bench` whose
  columns and attributes, the traces aside, are
  [`identical()`](https://rdrr.io/r/base/identical.html) to the
  original’s, so
  [`hr_report()`](https://elkronos.github.io/harnessr/reference/hr_report.md),
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md),
  [`hr_effort_check()`](https://elkronos.github.io/harnessr/reference/hr_effort_check.md),
  [`hr_dialogue_summary()`](https://elkronos.github.io/harnessr/reference/hr_dialogue_check.md)
  and `hr_drift_check(frozen = )` give the same results. The traces come
  back as
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads a saved trace, as records that take no new requests. The reader
  parses JSON only, never calls
  [`readRDS()`](https://rdrr.io/r/base/readRDS.html), refuses a field
  the format does not define outside `extra` with
  `hr_file_unknown_field`, a newer version with `hr_file_newer`, and a
  file over 256 MB with `hr_file_too_large`. A CRLF line end inside a
  string reads back as LF, as in every canonical file, and a value the
  file has no type for, such as a date column or a factor with a missing
  level, is refused before anything is written with
  `hr_bench_unsupported`. Both functions refuse an attribute named
  `dim`, `dimnames`, `levels` or `tsp`, which R gives a meaning of its
  own.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  is unchanged. See “Keeping a benchmark” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md).

- **A saved trace keeps its escalation state.**
  [`hr_effort_log()`](https://elkronos.github.io/harnessr/reference/hr_effort_log.md)
  reads the raises of a run from the state an
  [`hr_effort_escalate()`](https://elkronos.github.io/harnessr/reference/hr_effort_escalate.md)
  policy keeps on the trace, which
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  did not write, so a trace read back had an empty log.
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  now writes it as a top-level `effort_state` field when a policy sent a
  request on the trace, and
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads it back. A trace no policy ran on is written as before, and
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  is unchanged.

### Credentials in command steps and stored copies

- **[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  hides more credentials from the program it runs.** It unset only
  `OPENAI_API_KEY`. It now unsets, for the call, every variable whose
  name ends in `_API_KEY`, `_TOKEN`, `_SECRET`, `_PASSWORD`, `_PAT` or
  `_SECRET_ACCESS_KEY` (in any case), the common provider variables such
  as `ANTHROPIC_API_KEY`, `GITHUB_PAT` and `HF_TOKEN`, and any variable
  whose value is one of your `api_headers` values, or the key set with
  `options(harnessr.api_key =)`, of 8 characters or more, and puts them
  back after it. A program that read one of these variables finds it
  empty; pass what it needs another way. The step’s note in the trace
  gains `hidden_env`, the number of variables hidden, never their names
  or values.

- **Three more name endings are hidden by default: `_SECRET_KEY`,
  `_PASSWD` and `_CREDENTIAL` or `_CREDENTIALS`**, in any case, so
  `STRIPE_SECRET_KEY`, `DB_PASSWD` and `AWS_CREDENTIALS` no longer reach
  the program. This changes what a command sees: a program that read one
  of them finds it empty. That includes
  `GOOGLE_APPLICATION_CREDENTIALS`, the path to the key file that gcloud
  and the Google client libraries need, so a program that calls Google
  through them finds no credentials. To let a program see one again,
  name it in `hr_options(command_env_keep =)`, which also hides every
  variable the list does not keep (see below).

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `command_hide_env` and `command_temp_home`.** `command_hide_env`
  adds regular expressions matched against variable names to the list
  above. `command_temp_home = TRUE` runs the program with `HOME` (and
  `USERPROFILE` on Windows) set to an empty folder made for the call, so
  it does not read your configuration files or stored logins. Both are
  off by default. See “Credentials and the program” in
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md).

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `command_env_keep`**, `NULL` by default. Given a character
  vector, a command step shows the program only the variables it keeps
  and hides every other one for the call, putting them back after it.
  Each entry is a regular expression matched against the whole name,
  with regard to case except on Windows. A kept variable that a name
  pattern would hide is shown; a provider variable, or one holding an
  `api_headers` value or the `harnessr.api_key` key, needs its exact
  name in the list.
  [`?hr_options`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gives a starting list. Under `mask_secrets` only the values of
  variables hidden as credentials are masked.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `command_hide_url_credentials`**, off by default. Turned on, a
  command step also hides a variable whose value is a URL with a user
  and a password (one that matches `://[^/:@]+:[^@]+@`), such as
  `DATABASE_URL=postgres://user:pass@host/db`. It is off because a
  program that connects to a database through such a variable stops
  working when it is on.

- **[`hr_options()`](https://elkronos.github.io/harnessr/reference/hr_options.md)
  gains `mask_secrets`**, off by default. Turned on, it replaces
  key-shaped strings (OpenAI, Anthropic, GitHub, Google, Slack and
  Hugging Face keys, AWS access key IDs, JSON web tokens and the token
  after `Bearer`) with `<masked>` in the output a command step keeps, in
  the file
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes and in a printed trace. A command step’s output also has the
  values of the variables hidden as credentials masked; a variable
  hidden only because `command_env_keep` does not keep it is not. The
  step’s note records `masked`, a saved trace a top-level `masked`, and
  the print a `masked:` line, each a count. The trace in your session,
  the cache and every cache and replay key keep the text as it was, so a
  replay of a masked file still finds its replies. A later step that
  reads a command step’s `$check` gets the masked output, so a prompt
  built from it changes with the setting. Turn it on before you share a
  trace or a step’s output, since an error body or a program’s output
  can echo a key. Off, every copy is byte for byte what it was.

### Command results: failures, fingerprint and digest

- **A command step’s result gains `failures`, `fingerprint` and
  `stderr_hash`.** `failures` is a data frame with the columns `test`,
  `location` and `message`, one row per testthat failure or error header
  the run printed on stdout, with the first line of the message. The
  parse reads the headers the default, `"progress"` and `"check"`
  reporters print. Other formats give zero rows unless they print the
  same headers, as the `"stop"` reporter does; the `"summary"` reporter
  and `parse = "exit"` give zero rows. The headers come from stdout, so
  the program can print false ones. `fingerprint` is a hash of the
  status, the counts and the failing tests’ names under `"testthat"`, or
  of the status and the exit code under `"exit"`, so timings in the
  output leave it alone. `stderr_hash` is a hash of stderr before
  masking. The `step.command` note gains `fingerprint` and
  `stderr_hash`. With `mask_secrets = TRUE`, `failures` is masked with
  the output.

- **Each line of a hidden value that spans lines is masked on its own**,
  in the output and `failures` under `mask_secrets = TRUE` and in
  [`hr_command_digest()`](https://elkronos.github.io/harnessr/reference/hr_command_digest.md)
  under either setting, when the line has 8 characters or more. A
  credential such as a PEM key or a JSON file can span lines, and a
  failure message or a 64 KB cut can hold part of it.

- **An element of `argv` that equals the value of a variable hidden as a
  credential is masked** in `$check`, `attr(output, "hr_held")` and the
  trace’s `argv_hash`, whatever `mask_secrets` says. The program still
  gets the value as written.

- **[`hr_step_command()`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  gains `expect_pass`**, `NULL` by default. With `parse = "testthat"`,
  `"passed"` then also needs a `PASS` count equal to `expect_pass` and
  no warning or skip. Under `parse = "exit"` the step refuses a count
  with an error of class `hr_expect_pass_exit`. An exact count stops
  only a forger who does not know it, and the count can be guessed; “A
  check the code under test can forge” in
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  shows both.
  [`gr_settings_table()`](https://elkronos.github.io/harnessr/reference/gr_settings_table.md)
  gains the setting, so it lists 265.

- **New `hr_command_digest(x, max_chars = 2000)`** turns a command
  result into text for a prompt: the status, the counts, one line per
  failure as `test (location): message`, and the end of the output, cut
  by whole lines to fit. It masks the values of hidden credentials and
  key-shaped strings under either `mask_secrets` setting, before any
  cut, and leaves out `argv`, `fingerprint` and `stderr_hash`. The
  revise step in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  sends it in place of the raw output.

- **Command step fingerprints and the hashes of chains that hold a
  command step change once**, since the step’s code changed. A command
  step sends no request, so request bytes and cache keys stay as they
  were.

### HTML reports of runs

- **[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  writes a trace as one HTML page.** The page gives the run’s id, start
  time, models, the version that recorded it, the source file’s name and
  two masking counts, then a summary table, the cost by model with a
  note for each unpriced model, any refusals, budget stop and errors
  with their reasons, each request in a closed disclosure with the
  parameters it was sent with, and the table of
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md).
  It takes a trace or anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads for one trace. The file has no JavaScript, images or remote
  resources, and each table scrolls in its own box so the page reflows
  on a narrow screen. Key-shaped strings are masked in every report,
  whatever `hr_options("mask_secrets")` says, before the text is
  escaped. `text = "none"`, the default, leaves out prompts, replies,
  event detail, actor names and the configured paths and addresses. It
  keeps errors and refusal reasons as recorded, with those names, paths
  and addresses replaced; a provider’s error body can quote the request.
  `text = "collapsed"` adds each prompt and reply in a closed
  disclosure. It returns the path and never opens a browser. See “A
  report of a run” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md).
- **[`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  reports several traces and benchmarks.** Give it a vector of paths, an
  unnamed list of traces or paths, a named list of traces or paths such
  as `attr(bench, "traces")`, or an `hr_bench` from
  [`hr_benchmark()`](https://elkronos.github.io/harnessr/reference/hr_benchmark.md)
  or
  [`hr_bench_read()`](https://elkronos.github.io/harnessr/reference/hr_bench_save.md).
  The page starts with a table of runs grouped by the arm each trace
  recorded in `meta$recipe`, with each run’s status in words, calls,
  errors, tokens and cost, then gives each trace a section of its own,
  headed by the arm, item and run it recorded. A run that used a model
  with no price shows a dash for its cost, and a note under the table
  says why. A benchmark adds its own trace as a header, summary and cost
  of the whole benchmark; each run’s requests and events are under that
  run. A parsed trace is a named list and stays one trace. An input that
  is still not a trace, including a path or an entry
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  cannot read, raises `hr_report_unsupported`.
- **`hr_trace_html(conversation = )` adds a conversation section.** Give
  it a live
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md).
  The section lists the turns with role, origin, tag and tokens, a
  column “in the last request” (the `sent` column of
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html), which
  describes the last request only) and how the next request would send
  each turn. Then it shows what each request carried, from the turns its
  trace step records: a request sent before a restart shows the turns it
  masked then. The `"conversation.*"` steps follow, and a conversation
  that keeps a ledger adds a count of items under each of the four
  statuses, the items and the log of changes. Turn and ledger text
  appear only with `text = "collapsed"`, masked first. A trace with
  `"conversation.*"` steps and no `conversation` gets a section that
  lists those steps alone. The section makes no request.

### Saved traces

- **[`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  writes the file whole or not at all.** The JSON goes to a temporary
  file in the same directory, which is then renamed, as the cache writes
  its entries. An error or an interrupt during the save leaves any file
  already at the path as it was and removes the temporary file. A file
  already there keeps its permissions, and a path that is a symbolic
  link is followed, so the link stays. A save that fails raises an error
  of class `hr_trace_unsaved` that gives the reason.

- **A saved trace records its `utc_offset`.**
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  adds the recording session’s offset from UTC, in seconds, so the local
  steps of a run read back in another time zone are placed in time.
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  is unchanged and leaves the field out, so the JSON of a trace in your
  session and every recorded run fixture stay as they were. A file is
  one field longer than before.

- **[`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads a saved trace back.** It takes the file
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  wrote, the JSON text of a trace or an answer, or the parsed list, and
  returns a trace of class `c("hr_trace_saved", "gr_trace")`.
  [`print()`](https://rdrr.io/r/base/print.html),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md),
  [`hr_signals()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  and
  [`hr_replay_client()`](https://elkronos.github.io/harnessr/reference/hr_replay_client.md)
  work on it as on a live trace. The counters come from the file’s
  summary, the governor is read back as an
  [`hr_governor()`](https://elkronos.github.io/harnessr/reference/hr_governor.md),
  and fields a file lacks are `NULL` or `NA`. `source`,
  `legacy_version`, `usage_provenance`, `params_kind` and `tz` say where
  it came from and what the file could not record; see
  [`?hr_trace_read`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md).
  Only JSON is read: a trace saved with
  [`saveRDS()`](https://rdrr.io/r/base/readRDS.html) is not, and
  [`print()`](https://rdrr.io/r/base/print.html) and
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html) keep
  working on one you load with
  [`readRDS()`](https://rdrr.io/r/base/readRDS.html) until 1.0.0.

- **A trace read back takes no new requests.**
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md),
  [`hr_conversation()`](https://elkronos.github.io/harnessr/reference/hr_conversation.md),
  [`hr_embed()`](https://elkronos.github.io/harnessr/reference/hr_embed.md),
  [`hr_judge()`](https://elkronos.github.io/harnessr/reference/hr_judge.md),
  [`hr_signal()`](https://elkronos.github.io/harnessr/reference/hr_signal.md)
  and
  [`hr_effort_event()`](https://elkronos.github.io/harnessr/reference/hr_effort_event.md)
  refuse it with an error of class `gr_trace_readonly` before they send
  or record anything, and every function that records into a trace
  refuses it too.
  [`hr_trace_save()`](https://elkronos.github.io/harnessr/reference/hr_trace_save.md)
  saves it again, under its `run_id`. Traces made with
  [`hr_trace()`](https://elkronos.github.io/harnessr/reference/hr_trace.md)
  are unaffected.

### Trace events

- **[`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  lists what a run did besides its requests.** One row per local step,
  error, refusal and budget stop, in the order they happened, with the
  columns `step`, `at`, `at_utc`, `kind`, `label`, `detail` and `note`.
  Every local step is listed under its own label, whether the core, the
  document layer or your code wrote it. An error sits at its step, a
  refusal follows the step recorded immediately before it and has no
  time, and the budget stop is last. Each refusal in a trace now records
  `after_step`, the number of steps the trace held when it was refused,
  and a refusal folded in from a benchmark, a batch or another stage
  keeps its place, since that number moves with the steps it came with.
  `at_utc` is `NA` when the trace does not know its offset from UTC.
  `detail` is one line of at most 200 characters. A signal row’s note
  says it is advisory and uncalibrated, and an agreement signal’s adds
  that agreement cannot detect shared errors. It takes a trace or
  anything
  [`hr_trace_read()`](https://elkronos.github.io/harnessr/reference/hr_trace_read.md)
  reads.
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  shows it under “Events of a run”.

### Answer notes

- **[`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md)
  returns the status, partial reasons and not-found wording that
  [`print()`](https://rdrr.io/r/base/print.html) shows.** A list with
  `status` (`"full"`, `"partial"` or `"not_found"`), `partial`,
  `not_found`, `reasons` (why the answer is partial, one per element)
  and `not_found_wording` (the sentence shown in place of the marker, or
  `NA`). [`print()`](https://rdrr.io/r/base/print.html) takes its
  wording and reasons from the same internal source, and its output is
  unchanged. For a partial answer the wording does not show that the
  document lacks the answer: when every request failed, no answer came
  back, and `reasons` says why.
  [`print()`](https://rdrr.io/r/base/print.html) also flags a premise
  the document contradicts, which the notes leave out; check
  `answer$premise`. Anything but a `gr_answer` is an error of class
  `gr_bad_answer`.
  [`vignette("harnessr")`](https://elkronos.github.io/harnessr/articles/harnessr.md)
  shows it under “Checking the answer”.

### App

- **The app reads its folders from `HARNESSR_DOC_ROOTS`.** The old name,
  `GPTREAD_DOC_ROOTS`, is no longer read. If only the old name is set,
  the app prints a one-line notice that names the new one, shows it
  under the folder menu and uses the default folder (`~/Documents`, or
  your home directory). Rename the variable where you set it.
- **The app takes the notes beside each answer from
  [`gr_answer_notes()`](https://elkronos.github.io/harnessr/reference/gr_answer_notes.md).**
  The partial reasons and the not-found wording are the words
  [`print()`](https://rdrr.io/r/base/print.html) uses, read through the
  exported function. If the helper fails, the answer’s line and a
  notification show its error, and for a partial answer so does the
  comparison table’s `partial_because` column. The app used to fall back
  silently, showing no reason and the raw marker for the answer.
- **The app calls no internal function.** It writes the history download
  with its own copy of the package’s UTF-8 writer, so the file keeps
  non-ASCII text in a C locale as before. A test fails if any file under
  `inst/` calls `harnessr:::`, and it runs on the tests workflow.
- **The app’s Trace tab shows tables and downloads a report.** The tab
  shows the latest run’s trace as
  [`hr_trace_summary()`](https://elkronos.github.io/harnessr/reference/hr_trace_summary.md),
  [`hr_trace_cost()`](https://elkronos.github.io/harnessr/reference/hr_trace_cost.md)
  and
  [`hr_trace_events()`](https://elkronos.github.io/harnessr/reference/hr_trace_events.md)
  tables. “Download report” saves the page
  [`hr_trace_html()`](https://elkronos.github.io/harnessr/reference/hr_trace_html.md)
  writes, with no prompts or replies. The raw JSON, which the tab used
  to print, is now the “Download trace JSON” button. A trace that cannot
  be read shows its error above the tables.
- **The app’s page names its language, title and answer region for
  screen readers.** The page declares English (`lang="en"`), its title
  is “harnessr document questions”, and the answers sit in a log region
  named “Answers”. The help text under the controls is darker grey, at
  6.42:1 contrast on the sidebar where it was 4.11:1; every colour the
  app sets now reaches 4.5:1.

### Chat turns

- **[`hr_chat_turn()`](https://elkronos.github.io/harnessr/reference/hr_chat_turn.md)
  sends one user turn and returns the rows it added.** The result is
  your turn and the reply as rows of `as.data.frame(conv)`, with the
  same columns; `sent` describes the last request only, and the
  request’s result is attached as the attribute `"result"`. The
  conversation is an environment, so the call updates it in place. A
  failed or refused request stops with an error of class
  `hr_chat_turn_failed`, and your turn is taken out of the history
  again, so the next turn continues from the last reply. A request that
  went out and failed still counts in `conv$requests`, the trace and
  `sent`. One turn sends one request: a conversation that summarises old
  turns or has the model propose ledger changes is refused with
  `gr_bad_setting`. With
  [`hr_script_client()`](https://elkronos.github.io/harnessr/reference/hr_script_client.md)
  it runs offline, and `hr_trace_html(conv$trace, conversation = conv)`
  saves a report of the chat. “One turn at a time” in
  [`vignette("context")`](https://elkronos.github.io/harnessr/articles/context.md)
  shows it.

### Documentation

- **The guides are reorganized.**
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md)
  keeps measuring and comparing configurations: references, benchmarks,
  the report, drift and signals. A new guide,
  [`vignette("judges")`](https://elkronos.github.io/harnessr/articles/judges.md)
  (“Judges and human review”), takes the judge, its validation, rubrics,
  human scores, review samples and sheets, and admission. A new guide,
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  (“Saving and sharing runs”), takes trace files and the HTML report
  from
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md),
  the benchmark file from
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
  and the run store and “Files harnessr writes” from
  [`vignette("runs")`](https://elkronos.github.io/harnessr/articles/runs.md).
  A new overview,
  [`vignette("articles")`](https://elkronos.github.io/harnessr/articles/articles.md)
  (“All articles”), says what every guide covers and where each feature
  lives, and the site’s Articles menu starts with it in place of the
  “More articles” link at the bottom. Each moved section keeps its
  anchor.

- **Rules for new file formats.** “Files harnessr writes” in
  [`vignette("sharing")`](https://elkronos.github.io/harnessr/articles/sharing.md)
  sets out the canonical JSON that every portable `*_sha256` hash covers
  (keys sorted by UTF-8 bytes, no whitespace, numbers as
  [`as_json()`](https://elkronos.github.io/harnessr/reference/as_json.md)
  writes them), the envelope each new format carries (`format`,
  `hr_schema_version`, `harnessr` and an `"extra"` object for your own
  fields) and the error classes a reader raises, such as `hr_file_newer`
  for a file from a newer harnessr. Eight test vectors give an R value,
  its canonical text and its SHA-256, so a program in another language
  can check its output. The rubric file is the first format to use them.

- **A diagram of one request.**
  [`vignette("core")`](https://elkronos.github.io/harnessr/articles/core.md)
  shows the steps of an
  [`hr_call()`](https://elkronos.github.io/harnessr/reference/hr_call.md)
  request in order: the count and cap, the governor before the cache,
  the cache, the governor on a miss with the reserves, the client and
  its retries, the trace step and a context overflow. The layers diagram
  on the README now names ten areas of the core, in the order of the
  core guides, and the document run diagram lists `reserve_calls` and
  `reserve_usd` with the other limits.

- **A shorter README.** It shows how to install the 0.7.0 release or the
  development version, makes a first call and shows its trace, then
  answers a question about the bundled example with
  [`answer_document()`](https://elkronos.github.io/harnessr/reference/answer_document.md),
  a block CI checks against real output. It says which limits a call is
  held to and how a saved trace replays offline. The
  [`gr_compare()`](https://elkronos.github.io/harnessr/reference/gr_compare.md)
  and hand-built recipe examples move to
  [`vignette("readers")`](https://elkronos.github.io/harnessr/articles/readers.md).

- **The guides show how code under test can forge a command check.** A
  new section of
  [`vignette("evaluate")`](https://elkronos.github.io/harnessr/articles/evaluate.md),
  “A check the code under test can forge”, runs a draft that reads as
  `"passed"` in a visible and a held check: under `parse = "exit"` it
  quits with status 0, and under `parse = "testthat"` it prints a fake
  summary line and quits before any test, even with
  `stop_on_failure = TRUE`. A result reported from the process that
  loaded model code is advisory against a deliberate forger, held or
  not. The section names the two options that narrow the gap and what
  each misses, and the two that do not stop a forger.
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  adds a static pre-check and a result-file example. The guides and
  [`?hr_step_command`](https://elkronos.github.io/harnessr/reference/hr_step_command.md)
  now say which variables are hidden and what hiding misses (a
  credential under another name, such as `DB_PASS`, and files under your
  real home, which `command_temp_home = TRUE` hides from a lookup
  through `~` but leaves readable by full path), and that hiding and
  masking are not a security boundary. The coding example in
  [`vignette("compose")`](https://elkronos.github.io/harnessr/articles/compose.md)
  is now “A draft, check and revise chain”, since it runs one revise
  pass, and the guide says its comparison with the first draft is not
  matched in cost and has no resample arm.
