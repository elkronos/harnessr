-- harnessr run store, database schema version 1.
--
-- hr_store_import() runs this file inside one transaction when a database
-- holds no harnessr schema yet, then records version 1 in schema_meta. A
-- later version adds 002.sql and so on; each runs once, forward only.
--
-- The store's directory is the record. These tables index it: the file_json,
-- steps_file_json and json columns hold each store file's text as it was
-- written, and the readers read those, so their hashes are checked as on
-- disk. The other columns copy values out of the files for SQL filters.
-- Times are UTC text, flags are 0 or 1, and JSON stays text.
-- The script runs on SQLite and PostgreSQL: no statement holds a semicolon
-- inside it, so the runner splits the file on semicolons.
-- The keys of steps, scores, doc_rows and human_score_rows are positions in
-- the store file (seq, row_index, source_row). The readers do not check step
-- numbers or a score's (cluster, item, arm, run) for repeats, so a key on
-- those values could refuse a file the readers accept.

CREATE TABLE schema_meta (
  hr_schema_version INTEGER NOT NULL,
  harnessr_version TEXT,
  created_utc TEXT,
  content TEXT,
  mask INTEGER,
  holds TEXT
);

CREATE TABLE runs (
  uid TEXT PRIMARY KEY,
  run_id TEXT,
  parent_uid TEXT,
  supersedes TEXT,
  container INTEGER NOT NULL,
  name TEXT,
  tags TEXT,
  started_utc TEXT,
  utc_offset DOUBLE PRECISION,
  system TEXT,
  owner TEXT,
  run_by TEXT,
  purpose TEXT,
  approved_by TEXT,
  calls INTEGER,
  cached INTEGER,
  tokens_in INTEGER,
  tokens_out INTEGER,
  embed_tokens INTEGER,
  errors INTEGER,
  budget_stop INTEGER,
  stop_reason TEXT,
  spent_usd DOUBLE PRECISION,
  replayed_usd DOUBLE PRECISION,
  prices_as_of TEXT,
  n_steps INTEGER,
  content TEXT,
  mask INTEGER,
  masked INTEGER,
  replayable INTEGER,
  config_json TEXT,
  meta_json TEXT,
  stored_utc TEXT,
  file_json TEXT NOT NULL,
  steps_file_json TEXT NOT NULL
);

CREATE INDEX runs_parent_uid ON runs (parent_uid);

CREATE INDEX runs_run_id ON runs (run_id);

CREATE INDEX runs_started_utc ON runs (started_utc);

CREATE TABLE steps (
  uid TEXT NOT NULL,
  seq INTEGER NOT NULL,
  step INTEGER,
  label TEXT,
  kind TEXT,
  ok INTEGER,
  cached INTEGER,
  model TEXT,
  served_model TEXT,
  response_id TEXT,
  finish_reason TEXT,
  started_utc TEXT,
  ended_utc TEXT,
  seconds DOUBLE PRECISION,
  attempts INTEGER,
  tokens_in INTEGER,
  tokens_out INTEGER,
  tokens_json TEXT,
  params_sent_json TEXT,
  budget_usd DOUBLE PRECISION,
  draw_scope TEXT,
  ledger_id TEXT,
  replay_key TEXT,
  prompt_json TEXT,
  response_text TEXT,
  error TEXT,
  detail_json TEXT,
  PRIMARY KEY (uid, seq)
);

CREATE TABLE benches (
  uid TEXT PRIMARY KEY,
  name TEXT,
  tags TEXT,
  parent_container_json TEXT,
  reference_hash TEXT,
  runs INTEGER,
  split TEXT,
  seed DOUBLE PRECISION,
  scorer TEXT,
  column_types_json TEXT,
  n_rows INTEGER,
  content TEXT,
  mask INTEGER,
  masked INTEGER,
  stored_utc TEXT,
  file_json TEXT NOT NULL
);

CREATE TABLE arms (
  bench_uid TEXT NOT NULL,
  arm TEXT NOT NULL,
  version TEXT,
  hash TEXT,
  derived_from TEXT,
  params_json TEXT,
  PRIMARY KEY (bench_uid, arm)
);

CREATE TABLE scores (
  bench_uid TEXT NOT NULL,
  row_index INTEGER NOT NULL,
  scorer TEXT,
  cluster TEXT,
  item TEXT,
  arm TEXT,
  run INTEGER,
  draw_index INTEGER,
  split TEXT,
  correct INTEGER,
  outcome TEXT,
  failure_kind TEXT,
  tokens_in INTEGER,
  tokens_out INTEGER,
  tokens_reasoning INTEGER,
  tokens_cached INTEGER,
  usd DOUBLE PRECISION,
  usd_provenance TEXT,
  seconds DOUBLE PRECISION,
  ledger_id TEXT,
  self_judged INTEGER,
  reportable INTEGER,
  priced INTEGER,
  as_of TEXT,
  certain INTEGER,
  PRIMARY KEY (bench_uid, row_index)
);

CREATE INDEX scores_arm ON scores (bench_uid, arm);

CREATE TABLE objects (
  uid TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  name TEXT,
  tags TEXT,
  portable_sha256 TEXT,
  rubric_sha256 TEXT,
  stored_utc TEXT,
  json TEXT NOT NULL
);

CREATE INDEX objects_kind ON objects (kind);

CREATE TABLE signals (
  uid TEXT NOT NULL,
  step INTEGER NOT NULL,
  signal TEXT NOT NULL,
  signal_index INTEGER NOT NULL,
  run_id TEXT,
  source TEXT,
  recipe TEXT,
  type TEXT,
  item_id TEXT,
  value TEXT,
  score DOUBLE PRECISION,
  refs TEXT,
  PRIMARY KEY (uid, step, signal, signal_index)
);

CREATE TABLE doc_rows (
  uid TEXT NOT NULL,
  row_index INTEGER NOT NULL,
  kind TEXT,
  json TEXT,
  PRIMARY KEY (uid, row_index)
);

CREATE TABLE human_score_rows (
  uid TEXT NOT NULL,
  source_row INTEGER NOT NULL,
  item_id TEXT,
  rater_id TEXT,
  value TEXT,
  value_num DOUBLE PRECISION,
  status TEXT,
  started_utc TEXT,
  completed_utc TEXT,
  seconds DOUBLE PRECISION,
  rubric_sha256 TEXT,
  source_sha256 TEXT,
  PRIMARY KEY (uid, source_row)
);

CREATE VIEW human_scores AS
SELECT r.item_id, r.rater_id, r.value, r.value_num, r.status, r.started_utc,
       r.completed_utc, r.seconds, r.rubric_sha256, r.source_sha256,
       r.uid AS object_uid, r.source_row
FROM human_score_rows r
JOIN objects o ON o.uid = r.uid
WHERE o.kind = 'scores';
