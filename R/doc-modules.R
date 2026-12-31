# doc-modules.R: the document layer's state, the kinds of module it brings,
# and the built-in segmenters and readers, registered when the package loads.

# The document layer's registries and its document cache. The core keeps its
# own state in hr_state and never reads this one; what it needs from here it
# gets through the hooks registered by register_doc_layer().
gr_state <- new.env(parent = emptyenv())

gr_state$extractors     <- list()

gr_state$cleaners       <- list()

gr_state$segmenters     <- list()

gr_state$readers        <- list()

gr_state$embedders      <- list()

gr_state$protocols      <- list()

gr_state$doc_cache      <- new.env(parent = emptyenv())

#' The registries a parallel worker needs to see the same modules as the
#' process that sent it the batch. Not the document cache, which holds whole
#' documents and would cost more to send than the work.
#' @noRd
.gr_module_slots <- c("extractors", "cleaners", "segmenters", "readers", "embedders",
                      "protocols")

#' @noRd
reader_registry <- function() gr_state$readers

#' Tell the core what the document layer brings: its six kinds of module,
#' how hr_register(), hr_modules() and check_kind() reach each kind's
#' registry and conformance check, and how a parallel worker gets this
#' layer's registries. Run by .onLoad() before the built-in modules are
#' registered.
#'
#' Each `set` goes through the kind's own gr_register_*() function, so
#' hr_register() runs the same checks and a cleaner or extractor gets its
#' registration stamp from the same place. It then keeps `version` and
#' `contract` on the entry (stamp_contract()). A segmenter's `set` also takes
#' `effort_label`, a function of the segment spec that returns the label the
#' segmenter's requests carry ("" for none); segment_effort() reads it.
#' @noRd
register_doc_layer <- function() {
  hr_register_kind("extractor", registry = "extractors",
                   get = function() gr_state$extractors,
                   set = function(name, fn, ..., description = "", calls = NULL,
                                  version = NULL, contract = NA_character_) {
                     no_calls("extractor", calls)
                     gr_register_extractor(name = name, fn = fn, ..., description = description)
                     stamp_contract("extractors", name, version, contract)
                   },
                   check = function(name, path = NULL, ...) check_extractor(name, path))
  hr_register_kind("cleaner", registry = "cleaners",
                   get = function() gr_state$cleaners,
                   set = function(name, fn, ..., description = "", calls = NULL,
                                  version = NULL, contract = NA_character_) {
                     no_calls("cleaner", calls)
                     gr_register_cleaner(name = name, fn = fn, ..., description = description)
                     stamp_contract("cleaners", name, version, contract)
                   },
                   check = function(name, ...) check_cleaner(name))
  hr_register_kind("segmenter", registry = "segmenters",
                   get = function() gr_state$segmenters,
                   set = function(name, fn, ..., description = "", calls = NULL,
                                  effort_label = NULL, version = NULL,
                                  contract = NA_character_) {
                     if (!is.null(effort_label) && !is.function(effort_label)) {
                       gr_abort("`effort_label` must be a function of the segment spec, or NULL.",
                                class = "gr_bad_setting")
                     }
                     gr_register_segmenter(name = name, fn = fn, ..., description = description,
                                           calls = calls)
                     if (!is.null(effort_label)) {
                       entry <- gr_state$segmenters[[name]]
                       entry$effort_label <- effort_label
                       registry_set("segmenters", name, entry, state = gr_state)
                     }
                     stamp_contract("segmenters", name, version, contract)
                   },
                   check = function(name, client = NULL, ...) gr_check_segmenter(name, client))
  hr_register_kind("reader", registry = "readers",
                   get = reader_registry,
                   set = function(name, fn, ..., description = "", calls = NULL,
                                  version = NULL, contract = NA_character_) {
                     gr_register_reader(name = name, fn = fn, ..., description = description,
                                        calls = calls)
                     stamp_contract("readers", name, version, contract)
                   },
                   check = function(name, client = NULL, ...) gr_check_reader(name, client))
  hr_register_kind("embedder", registry = "embedders",
                   get = function() gr_state$embedders,
                   set = function(name, fn, ..., description = "", calls = NULL,
                                  version = NULL, contract = NA_character_) {
                     no_calls("embedder", calls)
                     gr_register_embedder(name = name, fn = fn, ..., description = description)
                     stamp_contract("embedders", name, version, contract)
                   },
                   check = function(name, client = NULL, ...) check_embedder(name, client))
  hr_register_kind("protocol", registry = "protocols",
                   get = function() gr_state$protocols,
                   set = function(name, fn, ..., description = "", calls = NULL,
                                  version = NULL, contract = NA_character_) {
                     no_calls("protocol", calls)
                     if (...length()) {
                       gr_abort("A protocol takes no settings here; build it with gr_protocol().",
                                class = "gr_bad_setting")
                     }
                     if (!inherits(fn, "gr_protocol")) {
                       gr_abort("`fn` must be a protocol from gr_protocol().",
                                class = "gr_bad_protocol")
                     }
                     if (is_nonblank(description)) fn$description <- description
                     gr_register_protocol(name = name, protocol = fn)
                     stamp_contract("protocols", name, version, contract)
                   },
                   check = function(name, ...) check_protocol(name))
  hr_register_worker_state("doc", doc_worker_snapshot, doc_worker_restore)
  # What a run store keeps of this layer's objects. The core knows them only
  # through these registrations.
  hr_register_store_kind("gr_corpus", to_record = corpus_summary_rows, side = "runs",
                         name = "corpus_summary")
  hr_register_store_kind("data.frame", to_record = label_sheet_rows, side = "heldout",
                         name = "label_sheet", test = is_label_sheet)
  invisible(NULL)
}

#' The rows a run store keeps of a gr_read_many() result: its summary, one
#' row per document. Not the answers, the sources or the corpus store's
#' entries, which stay in the corpus store under their own keys.
#' @noRd
corpus_summary_rows <- function(x) .subset2(x, "summary")

#' A label sheet from gr_label_sheet() or gr_read_labels(): a data frame
#' with one `label_kind`.
#' @noRd
is_label_sheet <- function(x) {
  k <- attr(x, "label_kind", exact = TRUE)
  is.data.frame(x) && is.character(k) && length(k) == 1L && !is.na(k)
}

#' A label sheet is stored whole: its rows and its attributes (the kind, the
#' sources it was read from, the rubric it was labelled under).
#' @noRd
label_sheet_rows <- function(x) x

#' Keep a module's `version` and `contract` on its registry entry, after its
#' kind's own registration function has filed it. A NULL `version` is kept as
#' NA.
#' @noRd
stamp_contract <- function(slot, name, version, contract) {
  entry <- gr_state[[slot]][[name]]
  entry$version <- as_chr1(version, NA_character_)
  entry$contract <- as_chr1(contract, NA_character_)
  registry_set(slot, name, entry, state = gr_state)
  invisible(name)
}

#' Refuse `calls` for a kind whose modules make no calls a trace labels.
#' @noRd
no_calls <- function(kind, calls) {
  if (!is.null(calls)) {
    gr_abort(sprintf("A %s declares no call stems; leave `calls` NULL.", kind),
             class = "gr_bad_setting")
  }
  invisible(NULL)
}

#' This layer's registries, as a worker needs them.
#' @noRd
doc_worker_snapshot <- function() {
  mget(.gr_module_slots, envir = gr_state, ifnotfound = list(NULL))
}

#' Put registries taken by doc_worker_snapshot() in place, in a worker. A
#' registry that was not there is left as the worker's own load made it.
#' @noRd
doc_worker_restore <- function(values) {
  for (nm in names(values)) if (!is.null(values[[nm]])) assign(nm, values[[nm]], envir = gr_state)
  invisible(NULL)
}

# Readers: AXIS 3, the reading strategies.
#
# Each reader below has a distinct TRAVERSAL SIGNATURE, declared in its
# registration. The signature is `select|calls|state`; the values in use are
# exactly those in `gr_readers()$signature`, and nothing else is accepted:
#
#   select : all | topk | ensemble          (which chunks reach the model)
#   calls  : 1 | N | N+1 | N+logN | m+1 | N+tree+1 | rounds*2 | sum+1
#   state  : none | forward | tree          (how information flows between calls)
#
# Run `gr_readers()` for the authoritative table; the enumeration above is a
# summary of it and the registry is what is checked.
#
# Two readers that would resolve to the same signature on the same inputs are
# the same methodology wearing two names, exactly the "Chunked" vs "Semantic"
# situation in the previous release. `gr_compare()` checks this and refuses to
# bill you twice for it.

# Segmenters: AXIS 2, the segmentation strategies themselves.
#
# Each segmenter is a genuinely different *hypothesis about where meaning
# breaks*:
#
# PROVENANCE: `paragraph`, `sentence`, `structural`, `page`, `semantic` and
# `contextual` carry each chunk's page/section/block through to `gr_chunks`, so
# citations can point back at the source. `fixed`, `recursive` and `proposition`
# do not: the first two work on the concatenated document text by design, and
# `proposition` REWRITES the text, so no chunk corresponds to any source block.
# That is the cost of ignoring (or rewriting) structure, and it is reported as
# NA rather than guessed at. What `proposition` and `contextual` do keep is the
# document text behind each chunk, in `source_text`, because their chunk text
# holds words that are not the document's (a model's rewrite, a context line),
# and a quote has to be checked against the document.
#
#   fixed:         meaning is uniform; cut on a ruler. The control condition.
#   paragraph:     the author's paragraph breaks are the real boundaries.
#   sentence:      sentences are atomic; pack them tightly.
#   recursive:     respect the strongest separator that still fits (the
#                  LangChain-style cascade).
#   structural:    headings are the boundaries; never merge across sections.
#   page:          the page is the unit (forms, invoices, scanned records).
#   semantic:      boundaries are where the embedding of the text *shifts*.
#   contextual:    like paragraph, but each chunk is prefixed with where it sits,
#                  so a chunk read in isolation still knows what it is about.
#   proposition:   an LLM rewrites the text into standalone factual statements.
#                  Because the text is rewritten, these chunks carry no
#                  provenance back to a source block.
#
# They differ in cost too, which is stated in `cost` so the UI can warn:
# `fixed`/`paragraph`/`sentence`/`recursive`/`structural`/`page`/`contextual`
# are free; `semantic` costs one embedding pass; `proposition` costs one model
# call per `proposition_batch_tokens`-sized batch of blocks (default 900), not
# one per block.

#' @noRd
register_builtin_readers <- function() {
  gr_register_reader("stuff", read_stuff,
    calls = "stuff.answer", cost = cost_stuff,
    signature = "all|1|none", cost_calls = "1",
    description = "Whole document in one prompt. The baseline; errors or truncates if it does not fit.")
  gr_register_reader("map_reduce", read_map_reduce,
    calls = c("map.answer", "map.findings", "reduce"), cost = cost_map_reduce,
    signature = "all|N+logN|tree", cost_calls = "N + merges",
    description = "Answer each chunk independently, then tree-reduce. Parallel, order-independent.")
  gr_register_reader("refine", read_refine,
    calls = c("refine.draft", "refine.revise", "refine.answer"), cost = cost_refine,
    signature = "all|N|forward", cost_calls = "N",
    description = "Sequential draft-and-revise down the document. Order matters; not parallelisable.")
  gr_register_reader("skim", read_skim,
    calls = c("skim.extract", "skim.consolidate", "skim.answer"), cost = cost_skim,
    signature = "all|N+1|none", cost_calls = "N + 1",
    description = "Extract verbatim evidence per chunk, then answer once from the evidence.")
  gr_register_reader("retrieve", read_retrieve,
    calls = "retrieve.answer", cost = cost_retrieve,
    signature = "topk|1|none", cost_calls = "1 + embeddings",
    description = paste("Embed, rank by cosine similarity, answer from the top k. One answer request,",
                        "whose size does not grow with the document; every chunk is embedded."))
  gr_register_reader("rerank", read_rerank,
    calls = c("rerank.score", "rerank.answer"), cost = cost_rerank,
    signature = "topk|m+1|none", cost_calls = "m + 1",
    description = "BM25 prefilter, then the model scores candidates, then answer from the winners.")
  gr_register_reader("hierarchical", read_hierarchical,
    calls = c("hier.summarise", "hier.answer"), cost = cost_hierarchical,
    signature = "all|N+tree+1|tree",
    cost_calls = "N + fan-in levels + 1",
    description = "Recursively summarise until the summaries fit, then answer. Truly recursive.")
  gr_register_reader("agentic", read_agentic,
    calls = "agentic.step", cost = cost_agentic,
    signature = "tools|steps|forward", cost_calls = "up to max_tool_steps",
    description = paste0("The model reads the document with tools: it searches the chunks, ",
                         "reads the ones it chooses, and answers. Untested; off unless chosen."))
  gr_register_reader("iterative", read_iterative,
    calls = c("iterative.step", "iterative.final"), cost = cost_iterative,
    signature = "topk|rounds*2|forward",
    cost_calls = "up to 2 x max_rounds",
    description = "Agentic loop: the model names what it still needs and that drives the next retrieval.")
  gr_register_reader("extract", read_extract,
    calls = c("extract.chunk", "extract.resolve"), cost = cost_extract,
    signature = "all|N+conflicts|none",
    cost_calls = "N (+1 per conflict with resolve = 'model')",
    description = "Fill a typed schema from every chunk, then reconcile. Needs `fields`.")
  gr_register_reader("screen", read_screen,
    calls = "screen.decide", cost = cost_screen,
    signature = "head|1|none", cost_calls = "1",
    description = paste0("Decide whether one document meets a review's criteria, from its ",
                         "opening. Needs `include`/`exclude`."))
  gr_register_reader("preview", read_preview,
    calls = c("preview.plan", "preview.skim", "preview.answer"), cost = cost_preview,
    signature = "planned|1+s+1|none",
    cost_calls = "1 + skimmed sections + 1",
    description = paste0("Plan from an outline first, then read only what the plan says to. ",
                         "Sections it skips are named."))
  gr_register_reader("ensemble", read_ensemble,
    calls = "ensemble.adjudicate", cost = cost_ensemble,
    signature = "ensemble|sum+1|none",
    cost_calls = "sum of members + 1",
    description = "Run several distinct readers and adjudicate. Members must have different signatures.")
  invisible(NULL)
}

#' @noRd
register_builtin_segmenters <- function() {
  # effort_label gives the label a segmenter's requests carry for a spec: ""
  # for none. segment_effort() hands the segmenter only the effort that label
  # resolves to. gr_register_segmenter() sets no label, so another function
  # registered under one of these names gets the whole effort map.
  silent <- function(spec) ""
  hr_register("segmenter", "fixed", seg_fixed, calls = character(0), cost = "free",
    effort_label = silent,
    description = "Uniform token windows, ignoring structure. The control condition.")
  hr_register("segmenter", "paragraph", seg_paragraph, calls = character(0), cost = "free",
    effort_label = silent,
    description = "Greedy packing of the author's paragraphs up to the cap.")
  hr_register("segmenter", "sentence", seg_sentence, calls = character(0), cost = "free",
    effort_label = silent,
    description = "Sentence-boundary packing; tighter, more chunks, cleaner edges.")
  hr_register("segmenter", "recursive", seg_recursive, calls = character(0), cost = "free",
    effort_label = silent,
    description = "Cascade through separators, using the strongest one that fits.")
  hr_register("segmenter", "structural", seg_structural, calls = character(0), cost = "free",
    effort_label = silent,
    description = "Never merge across headings; each chunk keeps its section title.")
  hr_register("segmenter", "page", seg_page, calls = character(0), cost = "free",
    effort_label = silent,
    description = "One chunk per page. For forms, invoices and scanned records.")
  # needs_client = TRUE because seg_semantic falls back to `paragraph` without
  # one. Declaring FALSE made `gr_segmenters()` disagree with the behaviour, so
  # the one column a UI would check before offering the strategy was wrong.
  hr_register("segmenter", "semantic", seg_semantic, calls = character(0), cost = "embedding",
    needs_client = TRUE, effort_label = silent,
    description = "Cut where consecutive embeddings diverge most. One embedding pass.")
  # The context blurb is a request only when context_source = "llm".
  hr_register("segmenter", "contextual", seg_contextual, calls = "segment.context",
    cost = "free", needs_client = FALSE,
    effort_label = function(spec) {
      if (identical(as_chr1(spec$context_source, ""), "llm")) "segment.context" else ""
    },
    description = paste0("Paragraph chunks prefixed with where they sit; context_source='llm' ",
                         "writes it per chunk, one request each (calls_max = chunks)."))
  hr_register("segmenter", "proposition", seg_proposition, calls = "segment.proposition",
    cost = "llm", needs_client = TRUE, effort_label = function(spec) "segment.proposition",
    description = "Rewrite into standalone factual statements. Expensive; made for dense factual text.")
  invisible(NULL)
}

# The call stems of the document layer's stages that are not registered as
# modules yet: gr_claims(), gr_outline() and gr_synthesise() make their own
# calls under these labels. "outline.derive.alt2", "synthesise.merge.level1"
# and "synthesise.revise.cut" are labels under them.
.gr_stage_calls <- list(
  claims = c("claims.draw", "claims.reconcile"),
  outline = "outline.derive",
  synthesise = c("synthesise.section", "synthesise.batch", "synthesise.merge",
                 "synthesise.revise"))

#' Every call stem declared by a registered reader or segmenter, or by one of
#' the stages above: the names an effort map may use (check_effort_stems()).
#' Read from the registries when asked, so a reader registered in this session
#' adds its stems, and a parallel worker, which is sent the registries, sees
#' the same ones.
#' @noRd
declared_call_stems <- function() {
  of <- function(reg) unlist(lapply(reg, function(e) e$calls), use.names = FALSE)
  unique(c(of(registry_get("reader")), of(registry_get("segmenter")),
           unlist(.gr_stage_calls, use.names = FALSE)))
}

#' Check the call stems a module declares: a character vector of labels, none
#' blank. NULL means the module declared none, and its name stands in, since
#' a reader or segmenter registered before stems were declared labels its
#' calls after itself as the built-ins do ("longest.answer" for "longest").
#' @noRd
check_calls <- function(calls, name) {
  if (is.null(calls)) return(name)
  if (!is.character(calls) || anyNA(calls) || !all(has_visible(calls)) ||
      any(grepl("\\s", calls))) {
    gr_abort(paste0("`calls` must be a character vector of call label stems, such as ",
                    "c(\"mine.score\", \"mine.answer\"), with no blanks or spaces."),
             class = "gr_bad_setting")
  }
  unique(calls)
}

#' The settings of a read, segment or ingest spec
#'
#' Returns the schema [gr_read_spec()], [gr_segment_spec()] or
#' [gr_ingest_spec()] checks its arguments against: every setting with its
#' type, default, range, tier and where its default came from. Printed, it
#' lists each setting's tier (`basic` for the few most runs change,
#' `advanced` for the rest) and evidence status (`"measured"`, `"cited"` or
#' `"untested"`); `as.data.frame()` adds the default, the help line and the
#' source the status rests on. Use it to see what a comparison can vary
#' before building arms with [gr_arm()].
#'
#' @param module `"read"`, `"segment"` or `"ingest"`.
#' @return An [hr_schema()].
#' @seealso [gr_read_spec()], [gr_segment_spec()], [gr_ingest_spec()],
#'   [hr_param()], [gr_arm()],
#'   `vignette("compare")`, section "The settings you can compare"
#' @export
#' @examples
#' gr_settings("segment")
#' s <- as.data.frame(gr_settings("read"))
#' s[s$tier == "basic", c("name", "default", "status")]
gr_settings <- function(module = c("read", "segment", "ingest")) {
  module <- match.arg(module)
  switch(module, read = .gr_read_schema, segment = .gr_segment_schema,
         ingest = .gr_ingest_schema)
}
