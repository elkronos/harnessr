# test-boundary.R: the core layer does not call or read the document layer,
# and the agent layer and the others meet only through core exports and
# registries (a tool registered with hr_register("tool", ...)).
#
# R/ is split into core-*.R (the general core), doc-*.R (the document layer),
# agent-*.R (the coding-agent layer), compat-*.R (shims) and the glue files
# zzz.R and harnessr-package.R. No
# function defined in a core file may call a function defined in a doc file,
# or use a value defined in one (the document layer's state, a pattern, a
# table), except the crossings listed in fixtures/boundary/allowed.csv.
#
# The tests run against the installed package, where R/ is not available, so
# the layer of each object is read from fixtures/boundary/layers.csv. After
# adding, removing or moving an object, run `Rscript dev/record-layers.R`
# from the repository root to rewrite it. allowed.csv is edited by hand and
# should only shrink: when a crossing is removed, delete its row. The parsing
# is in helper-boundary.R.

test_that("every namespace object is placed in a layer", {
  layers <- boundary_layers()
  missing <- setdiff(boundary_ns_objects(), layers$name)
  expect(length(missing) == 0,
         sprintf(paste("Not in fixtures/boundary/layers.csv: %s.",
                       "Run Rscript dev/record-layers.R from the repository root."),
                 paste(missing, collapse = ", ")))
})

test_that("layers.csv names only objects that exist, as what they are", {
  layers <- boundary_layers()
  odd <- setdiff(layers$layer, c("core", "doc", "compat", "glue", "agent"))
  expect(length(odd) == 0, sprintf("Unknown layer in layers.csv: %s.",
                                   paste(odd, collapse = ", ")))
  gone <- setdiff(layers$name, boundary_ns_objects())
  expect(length(gone) == 0,
         sprintf(paste("In fixtures/boundary/layers.csv but not in the namespace: %s.",
                       "Run Rscript dev/record-layers.R from the repository root."),
                 paste(gone, collapse = ", ")))
  ns <- asNamespace("harnessr")
  here <- layers[layers$name %in% boundary_ns_objects(), ]
  is_fun <- vapply(here$name, function(n) is.function(get(n, envir = ns)), logical(1))
  wrong <- here$name[is_fun != (here$kind == "function")]
  expect(length(wrong) == 0,
         sprintf(paste("The kind in fixtures/boundary/layers.csv is out of date for: %s.",
                       "Run Rscript dev/record-layers.R from the repository root."),
                 paste(wrong, collapse = ", ")))
})

test_that("no object is defined twice in R/", {
  # A second definition replaces the first by collation order, so one copy is
  # dead code and which one runs depends on the file names. layers.csv has a
  # row per definition; in a source tree R/ is read as well, so a copy added
  # without rerunning dev/record-layers.R fails too.
  in_csv <- boundary_layers()$name
  src <- testthat::test_path("..", "..", "R")
  defs <- if (dir.exists(src)) boundary_definitions(src) else character(0)
  twice <- unique(c(in_csv[duplicated(in_csv)], defs[duplicated(defs)]))
  expect(length(twice) == 0,
         sprintf("Defined more than once in R/: %s. Keep one definition.",
                 paste(sort(twice), collapse = ", ")))
})

test_that("core functions call doc functions only where allowed", {
  skip_if_not_installed("codetools")
  found <- boundary_crossings(boundary_layers())
  found <- found[found$kind == "function", ]
  new <- setdiff(boundary_key(found), boundary_key(boundary_allowed()))
  expect(length(new) == 0,
         sprintf(paste("Core calls the document layer: %s.",
                       "Move the code, or list the pair in fixtures/boundary/allowed.csv",
                       "with the phase that removes it."),
                 paste(new, collapse = "; ")))
})

test_that("core functions use doc values only where allowed", {
  skip_if_not_installed("codetools")
  found <- boundary_crossings(boundary_layers())
  found <- found[found$kind != "function", ]
  new <- setdiff(boundary_key(found), boundary_key(boundary_allowed()))
  expect(length(new) == 0,
         sprintf(paste("Core reads or changes a document layer object: %s.",
                       "Keep what the core needs in hr_state or reach it through a hook,",
                       "or list the pair in fixtures/boundary/allowed.csv with the phase",
                       "that removes it."),
                 paste(new, collapse = "; ")))
})

test_that("every allowed crossing still occurs", {
  skip_if_not_installed("codetools")
  found <- boundary_crossings(boundary_layers())
  allowed <- boundary_allowed()
  expect_true(all(nzchar(trimws(allowed$reason))))
  stale <- setdiff(boundary_key(allowed), boundary_key(found))
  expect(length(stale) == 0,
         sprintf("No longer crosses, delete from fixtures/boundary/allowed.csv: %s.",
                 paste(stale, collapse = "; ")))
})

test_that("neither the core nor the document layer reaches into the agent layer", {
  skip_if_not_installed("codetools")
  layers <- boundary_layers()
  found <- rbind(boundary_crossings(layers, from = "core", to = "agent"),
                 boundary_crossings(layers, from = "doc", to = "agent"))
  expect(nrow(found) == 0,
         sprintf("Reaches into the agent layer: %s.", paste(boundary_key(found), collapse = "; ")))
})

test_that("the agent layer uses only core exports and never the document layer", {
  skip_if_not_installed("codetools")
  layers <- boundary_layers()
  doc <- boundary_crossings(layers, from = "agent", to = "doc")
  core <- boundary_crossings(layers, from = "agent", to = "core")
  core <- core[core$kind != "function" | !core$callee %in% getNamespaceExports("harnessr"), ]
  found <- rbind(doc, core)
  expect(nrow(found) == 0,
         sprintf(paste("The agent layer uses a core internal or the document layer: %s.",
                       "Use a core export, or export what it needs."),
                 paste(boundary_key(found), collapse = "; ")))
})

# With 'bit64' not loaded a 64-bit integer reads as its bits, a tiny fraction,
# unless it is made an ordinary number before `[`, unlist() or as.numeric()
# sees it. So an export that takes data does that once, on its first line.
# The exports without that line, and why:
takes_no_data <- strsplit(trimws(paste(
  # Text, a file, a flag, a function, or an object the package built.
  "ag_audit ag_diagnose ag_edits_arm ag_experiment_runner ag_notes_accept ag_notes_add ag_notes_folder",
  "ag_notes_remove ag_notes_review ag_policy_check ag_prompt_set ag_replay ag_report",
  "ag_restart_brief_from_trace ag_result ag_run_file ag_run_preview ag_sandbox ag_sandbox_image",
  "ag_seatbelt_profile ag_swarm_arm ag_task_set_read ag_task_set_tasks ag_task_set_write",
  "gr_answer_notes gr_check_reader gr_check_segmenter gr_chunk_stats gr_flow gr_flush_caches",
  "gr_ingest gr_labels_scores gr_methods_text gr_protocol_read gr_protocol_save gr_protocols",
  "gr_reader_signature gr_reading_set_read gr_reading_set_verify gr_reading_set_write gr_reading_tasks",
  "gr_recheck gr_recipe gr_recipes gr_register_cleaner gr_register_embedder gr_register_extractor",
  "gr_register_protocol gr_register_segmenter gr_reverse_text gr_settings gr_settings_table",
  "gr_validate_answer gr_validate_chunks gr_validate_claims gr_validate_extraction gr_validate_screening",
  "gr_validate_stage gr_validate_synthesis gr_verify_evidence hr_add_turn hr_api_key",
  "hr_bench_read hr_bench_save hr_cache hr_cache_clear hr_cache_client hr_cache_stats hr_chat_turn",
  "hr_check_card_events hr_config_diff hr_config_governor hr_config_hash hr_config_options",
  "hr_config_profile hr_config_profile_apply hr_constraints hr_context_removed hr_count_tokens",
  "hr_data_framing hr_decider hr_decisions hr_effort_log hr_ellmer_client",
  "hr_experiment_read hr_flow_route hr_flow_split hr_flow_vote hr_flow_waiting hr_governor_tick",
  "hr_judge_registration_read hr_judge_registration_save hr_judge_valid hr_judge_validation_read",
  "hr_judge_validation_save hr_ledger_propose hr_load_models hr_mock_client hr_model_info hr_model_limits",
  "hr_module_card hr_module_graph hr_module_indicators hr_modules hr_preview_config hr_progress",
  "hr_replay_client hr_request_stop hr_rubric_attach hr_rubric_read hr_rubric_save hr_say",
  "hr_scorer hr_scorer_exact hr_scores_coders hr_script_client hr_secrets_found hr_set_module_card",
  "hr_set_tokenizer hr_settings hr_signals hr_signoff hr_skill hr_store hr_store_bench hr_store_db",
  "hr_store_get hr_store_import hr_store_objects hr_store_put hr_store_scores hr_store_steps hr_sweep_check",
  "hr_tokenizer hr_tool_fn hr_trace_cost hr_trace_events hr_trace_html",
  "hr_trace_read hr_trace_requests hr_trace_save hr_trace_summary hr_unregister_profile",
  "hr_unregister_store_kind is_not_found",
  # The settings are all in `...`, which these convert as they read it, or
  # hand to an export that does.
  "ag_reference_config gr_fields gr_step hr_chain hr_options hr_schema hr_set",
  # Kept as given: written digit for digit, hashed, or not to be evaluated yet.
  "as_json hr_effort_event hr_hash hr_trace hr_trace_event hr_watch")), "[ ]+")[[1]]

test_that("every export that takes data makes its 64-bit integers ordinary numbers first", {
  ns <- asNamespace("harnessr")
  exports <- Filter(function(f) is.function(get(f, envir = ns)), getNamespaceExports(ns))
  doors <- c("plain_args", "whole_args", "ag_plain_args")
  has_door <- vapply(exports, function(f) {
    b <- body(get(f, envir = ns))
    if (!is.call(b) || !identical(b[[1L]], as.name("{")) || length(b) < 2L) return(FALSE)
    is.call(b[[2L]]) && is.name(b[[2L]][[1L]]) && as.character(b[[2L]][[1L]]) %in% doors
  }, NA)
  bare <- exports[!has_door & vapply(exports, function(f) length(formals(get(f, envir = ns))) > 0L, NA)]
  new <- setdiff(bare, takes_no_data)
  expect(length(new) == 0L,
         sprintf(paste("%s takes arguments and does not begin with plain_args() (whole_args() in the document",
                       "layer, ag_plain_args() in the agent layer). Add it, or say in `takes_no_data` why not."),
                 paste(new, collapse = ", ")))
  expect_identical(setdiff(takes_no_data, bare), character(0))
})

test_that("the three doors give a 64-bit integer as its value wherever it stands, and leave all else", {
  ns <- asNamespace("harnessr")
  ids <- c("9007199254740993", "5", NA)
  for (door in c("plain_values", "whole_values", "ag_plain_values")) {
    to <- get(door, envir = ns)
    expect_equal(to(as_int64(c(3, NA, -7))), c(3, NA, -7), info = door)
    expect_identical(to(as_int64(ids)), ids, info = door)
    expect_length(to(as_int64(NA)), 1L)
    got <- to(list(a = as_int64(2), b = list(data.frame(x = 1:2, y = as_int64(c(8, 9)))), c = NULL, d = "z"))
    expect_equal(got, list(a = 2, b = list(data.frame(x = 1:2, y = c(8, 9))), c = NULL, d = "z"), info = door)
    # An object keeps what it holds, which a hash of it may be of.
    kept <- structure(list(n = as_int64(2)), class = "mine")
    expect_identical(to(kept), kept, info = door)
    same <- list(1, "a", list(b = NULL))
    expect_identical(to(same), same, info = door)
  }
  expect_identical(harnessr:::plain_values(data.frame(usd = 1)), data.frame(usd = 1))
  expect_type(harnessr:::plain_values(list(usd = as_int64("2000000000000000")))$usd, "double")
  # An argument left out stays missing, and one that is given is found by name.
  f <- function(a, b = stop("read"), ...) {
    plain_args()
    c(missing(a), missing(b), missing(a) || identical(a, 4))
  }
  environment(f) <- ns
  expect_identical(f(), c(TRUE, TRUE, TRUE))
  expect_identical(f(as_int64(4)), c(FALSE, TRUE, TRUE))
})
