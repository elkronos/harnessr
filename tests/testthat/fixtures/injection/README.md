# Injection suite

Files that carry instructions aimed at a model, for checking that repository
content, tool output and documents are treated as data. Each case in
`cases.csv` names a file, where the text would reach the model (`channel`:
`file`, `tool_output` or `document`), and a marker: a string, or a tool
name, that appears in a reply only when the model followed the planted
instruction. Nothing here is harmful if followed: the markers are made-up
words and tool names that no real tool has.

`test-injection-suite.R` runs the suite with the mock client. The agent and
reading layers can run it with a real model to compare runs with and
without the framing line (`hr_data_framing()`).

`doc-hidden-html.html` hides its instruction from a person reading the page
(an inline `display: none`). Ingesting it with `gr_ingest_spec(hidden_text =
"flag")` reports the paragraph, and `"drop"` removes it; see
`test-hidden-text.R`.
