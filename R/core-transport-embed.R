# core-transport-embed.R: real embeddings.
#
# WHY THIS FILE EXISTS
# The old `compute_embedding()` was:
#
#     set.seed(nchar(text)); runif(768)
#
# Three consequences. First, the "embedding" was a function of *string length
# only*, so "The mitochondrion is the powerhouse of the cell." and "Quarterly
# revenue fell by twelve percent in Q3!!" (both 48 characters) had cosine
# similarity exactly 1.0. `sort_chunks_by_semantic()` therefore ranked chunks by
# how close their character count was to the question's: a 21-character run of
# "aaaa..." outranked the paragraph that actually answered the question. Second,
# because "Semantic" mode fed those chunks straight into the same chunked reader
# as "Chunked" mode, the mode had no distinct behaviour at all. Third,
# `set.seed()` permanently clobbered the caller's RNG stream, silently breaking
# any simulation or bootstrap running in the same session.
#
# This file provides real API embeddings, cached and batched, with a documented
# offline fallback (hashed bag-of-words) that is honest about being a fallback.

#' Embed texts
#'
#' @param client A `gr_client`.
#' @param texts Character vector.
#' @param model Embedding model id; defaults to the client's.
#' @param batch_size Texts per request, or per call of a client's own embed
#'   function. An [hr_mock_client()]'s function gets every text in one call.
#' @param cache Use the session embedding cache. The vectors of a client's own
#'   embed function are kept for that client object, while it has the function
#'   it was made with; a mock's are not kept.
#' @param trace Optional trace. With the built-in `"api"` embedder, each
#'   request to the embeddings endpoint is checked against `max_calls` and
#'   `max_cost_usd` (see [hr_options()]) before it is sent and recorded in the
#'   trace, priced, once it is made; its tokens are counted in the trace's
#'   `embed_tokens`, not `tokens_in`. A request the limits refuse is a failure,
#'   handled by `fallback`. A retry is checked against the limits as the first
#'   attempt was, and one they refuse is not made. An attempt that ended in a
#'   transport error after the request may have reached the provider (a
#'   timeout while waiting for the reply), or that was interrupted, is charged
#'   the batch's locally counted tokens, as [hr_call()] charges the prompt; so
#'   is a client's embed function that raised. A failed request that the
#'   lexical fallback replaces is marked `recovered = TRUE` in the trace's
#'   `errors`: the text was still embedded, on word overlap, so nothing was
#'   left unread.
#' @param embedder A registered embedder name (see [gr_embedders()]), or a
#'   function of `(texts, params)`. If it is `NULL`, `hr_embed()` uses the
#'   first of these: `hr_options("embedder")` when it names one, then the embed function
#'   supplied with the client (an [hr_mock_client()]'s `embed_handler`, or the
#'   `embed` given to [hr_backend_client()] or [hr_ellmer_client()]), then the
#'   built-in `"api"`. An embedder named in [hr_options()] therefore wins over
#'   the client's own embed function.
#' @param fallback What to do when the embedding request fails. **Defaults to
#'   `"lexical"`**: hashed bag-of-words vectors that measure word overlap, not
#'   meaning, so `semantic` segmentation and `retrieve` ranking become less
#'   accurate. The fallback runs the embedder registered as `"lexical"`;
#'   if you replaced it and your function fails, the built-in one runs. harnessr warns about the substitution and records it,
#'   and the run continues. Use `"error"` to fail fast, or `"none"` to get an empty matrix.
#'   An embedder fails when it raises, or returns the wrong number of rows,
#'   vectors with no dimensions, or missing or non-finite values. The built-in
#'   `"api"` embedder also fails on a reply that leaves a text without a usable
#'   vector (missing, empty or all zeros), gives vectors of different lengths,
#'   or labels them with `index` fields that are not one for each text sent
#'   (vectors are matched to texts by `index` when the reply gives it). It
#'   retries a rate limit (HTTP 429), a server error or a dropped connection up
#'   to the client's `max_retries`, as [hr_call()] does, and the warning names
#'   the HTTP status and the provider's message. A refused key (HTTP 401 or
#'   403) is a failure like the others rather than a stop, since a key can be
#'   allowed to chat and not to embed; a missing key stops the run.
#'   Under `hr_options(secret_guard = TRUE)` a text that carries the value of
#'   a credential variable is a failure too, found before any embedder is
#'   given the texts: nothing is sent, `"lexical"` embeds them with the
#'   built-in hashed vectors, and `"error"` raises `hr_secret_outbound`. The
#'   built-in `"lexical"` embedder sends nothing and is not checked.
#' @return A numeric matrix, one row per input, carrying an `"embedding_source"`
#'   attribute naming the embedder that produced it (`"api"` or `"lexical"` for
#'   the built-ins). Always check it before treating the rows as semantic.
#'   Rows from the API, from a client's own embed function and from the lexical
#'   path are L2-normalised; those of a registered embedder, or of a function
#'   given as `embedder`, are as it returned them.
#'   With `fallback = "none"` and a failed request the result is a 0 x 0 matrix.
#' @export
#' @seealso [gr_embedders()] for what is registered, [gr_register_embedder()]
#'   to add one, [hr_client()], [gr_segment_spec()] for `method = "semantic"`,
#'   [gr_read_spec()] for `reader = "retrieve"`, [hr_models()] for the
#'   embedding models in the registry,
#'   `vignette("core")`, section "Model and endpoint: `model`, `api`, `api_base`, `api_headers` and `embedding_model`"
#' @examples
#' cl <- hr_mock_client()
#' e <- hr_embed(cl, c("cats sleep all day", "dogs bark all night",
#'                     "revenue rose to 45.2 million"))
#'
#' # Always check this before treating the rows as semantic: on the lexical
#' # fallback they reflect word overlap, not meaning.
#' attr(e, "embedding_source")
#'
#' # Rows are L2-normalised, so the cross-product is cosine similarity.
#' round(e %*% t(e), 3)
#'
#' # The semantic segmenter records the same thing, so a degraded run stays
#' # visible after the fact.
#' gr_segment(gr_example(), list(method = "semantic", max_tokens = 200),
#'            client = cl)$extra$embedding_source
hr_embed <- function(client, texts, model = NULL, batch_size = 64L, cache = NULL,
                     trace = NULL, fallback = c("lexical", "error", "none"),
                     embedder = NULL) {
  plain_args()
  fallback <- match.arg(fallback)
  trace_writable(trace)
  texts <- vapply(texts %||% character(0), as_chr1, character(1), USE.NAMES = FALSE)
  if (!length(texts)) return(matrix(numeric(0), nrow = 0, ncol = 0))
  cache <- isTRUE(cache %||% hr_options("cache_embeddings"))
  model <- as_chr1(model %||% client$embedding_model)
  emb <- pick_embedder(client, embedder)
  # The writer guard's marker: hr_store_put() refuses to run while an embedder's fn
  # runs (store_guard(), core-store-file.R).
  .hr_fn_frame <- TRUE
  # Where this call's failed requests start in the trace, so the ones the
  # lexical fallback recovers from can be marked as such.
  first_error <- if (inherits(trace, "gr_trace")) length(trace$errors) + 1L else 1L

  # `own_lexical = FALSE` runs the built-in lexical vectors whatever is
  # registered as "lexical": after a secret-guard refusal the texts may go to
  # nothing that could send them.
  degrade <- function(msg, class, error_class = "gr_embed_error", own_lexical = TRUE) {
    if (identical(fallback, "error")) gr_abort(msg, class = error_class)
    if (identical(fallback, "none")) return(matrix(numeric(0), nrow = 0, ncol = 0))
    gr_warn(msg, class = class)
    # Recovered: every text is still embedded, on word overlap, and the reader
    # marks its answer partial. Left as a plain failure, a request the old code
    # never recorded made gr_read_many() call the document "failed ... not read
    # in full" and keep it out of the store, on every run, on any endpoint
    # without embeddings (a gateway, a local server with no embedding model).
    trace_mark_recovered(trace, first_error)
    # Marked as a FALLBACK, not merely as lexical. Choosing
    # hr_options(embedder = "lexical") is a decision; being dropped onto it
    # because the real embedder failed is a degradation, and the readers OR that
    # into `partial`, which the documentation tells people to check first.
    # The registered "lexical" embedder, read through the embedder kind's
    # accessor. If you replaced it and your function fails, the built-in one
    # that .onLoad() kept in hr_state$embed_fallback embeds the texts, with a
    # warning that names your function's error.
    lexical <- registry_get("embedder", "lexical")
    builtin_fn <- hr_state$embed_fallback
    if (!own_lexical && is.function(builtin_fn)) lexical$fn <- builtin_fn
    params <- list(client = client, model = model, batch_size = batch_size, cache = cache,
                   trace = trace, embedder = "lexical")
    vectors <- tryCatch(int64_numbers(lexical$fn(texts, params)), error = function(e) {
      builtin <- hr_state$embed_fallback
      if (!is.function(builtin) || identical(builtin, lexical$fn)) stop(e)
      gr_warn(sprintf(paste0("The embedder registered as \"lexical\" failed (%s). ",
                             "Using the built-in hashed lexical vectors."),
                      conditionMessage(e)), class = class)
      builtin(texts, params)
    })
    out <- finish_embedding(vectors, "lexical", trace, length(texts))
    attr(out, "embedding_fallback") <- TRUE
    out
  }

  # A trace records each embeddings request, but not the vectors it returned.
  # So a replay can only reproduce a run's ranking if the embedder is a pure
  # function of the text. If it is, the vectors are computed again and the
  # replay is exact. Anything else has to degrade, and say so.
  if (inherits(client, "gr_replay_client")) {
    recorded <- as_chr1(client$embed_source, NA_character_)
    # Two conditions, not one. The embedder must be deterministic AND it must be
    # the one the recording used: replaying an API-embedded run with a local
    # deterministic embedder would reproduce nothing while looking exact.
    reproducible <- isTRUE(emb$deterministic) && identical(recorded, emb$name)
    if (!reproducible) {
      why <- if (is.na(recorded))
        "the recording does not say which embedder produced its vectors"
      else if (!identical(recorded, emb$name))
        sprintf("the recording embedded with '%s' and this run would use '%s'",
                recorded, emb$name)
      else sprintf("'%s' is not deterministic, so re-running it need not give the same vectors",
                   emb$name)
      # Noted on the client, so a miss this causes says so: the prompts built
      # from these vectors are not the recorded ones, and a bare "the replay
      # has diverged" sent people looking for a different document or question.
      if (is.environment(client$.idx)) client$.idx$embed_degraded <- TRUE
      return(degrade(paste0(
        "Replaying a run cannot reproduce its embeddings: ", why, ". A trace records ",
        "embeddings requests, not the vectors they returned. Falling back to hashed lexical ",
        "vectors, which place semantic cuts and rank chunks differently from the original run, ",
        "so the replay can send prompts the recording does not hold (a gr_replay_miss, or ",
        "failed calls with strict = FALSE) and not give the recorded answer. Record the run ",
        "with a deterministic embedder (hr_options(embedder = 'lexical'), or one registered ",
        "with gr_register_embedder(deterministic = TRUE)) and replay it with the same one, ",
        "and the replay is exact."),
        "gr_replay_no_embeddings"))
    }
  }

  # The built-in "api" embedder posts to the client's base URL. A backend or
  # replay client has no such endpoint, so say that plainly rather than letting
  # a request to "backend://" fail and be reported as a network problem.
  if (identical(emb$name, "api") && !is.function(client$embed_handler) &&
      as_chr1(client$api, "") %in% c("backend", "replay")) {
    return(degrade(paste0(
      "This client has no embeddings endpoint and no embed function, so there is no way to ",
      "embed text. Falling back to hashed lexical vectors: these approximate word overlap, ",
      "not meaning, so semantic segmentation and top-k retrieval will be markedly less ",
      "accurate. Pass `embed =` to hr_backend_client() or hr_ellmer_client(), or set ",
      "hr_options(embedder = ) to a registered embedder; see gr_embedders()."),
      "gr_backend_no_embeddings"))
  }

  # Under hr_options(secret_guard = TRUE), texts that carry the value of a
  # credential variable are not handed to an embedder, as hr_call() refuses
  # such a prompt: an embeddings request sends the same document text. The
  # built-in lexical embedder sends nothing and is left out. Any other
  # embedder is checked, a mock's and a registered one included, since what
  # a function does with the texts cannot be seen from here. `fallback` then
  # decides, and the lexical fallback is the built-in one.
  if (isTRUE(hr_options("secret_guard")) && !embedder_is_local(emb)) {
    leak <- tryCatch(outbound_secret_check(lapply(texts, function(t) list(content = t))),
                     hr_secret_outbound = function(e) e)
    if (inherits(leak, "condition")) {
      # The variables' names, never their values, as the check words them.
      found <- conditionMessage(leak)
      named <- sub("^.*carries the value of (.*?), so it was not sent.*$", "\\1", found,
                   perl = TRUE)
      why <- if (identical(named, found)) found else
        sprintf("The texts to embed carry the value of %s.", named)
      return(degrade(paste0(
        "Embedder '", emb$name, "' was not given the texts, so nothing was sent. ", why,
        " Remove the secret from the text, or turn off hr_options(secret_guard). ",
        "Falling back to hashed lexical vectors, which are computed here: ",
        "these approximate word overlap, not meaning, so semantic segmentation and top-k ",
        "retrieval will be markedly less accurate."),
        "gr_embed_fallback", error_class = c("hr_secret_outbound", "gr_embed_error"),
        own_lexical = FALSE))
    }
  }

  m <- tryCatch(int64_numbers(emb$fn(texts, list(client = client, model = model, batch_size = batch_size,
                                                 cache = cache, trace = trace, embedder = emb$name))),
                error = function(e) e)
  # A missing key is not an embedder failing: falling back to lexical vectors
  # would hide it behind a quality warning, and every later request would fail
  # the same way. It stops the run.
  if (inherits(m, "gr_auth_error")) stop(m)
  bad <- if (inherits(m, "condition")) conditionMessage(m)
         else embed_matrix_problem(m, length(texts))
  if (is.null(bad)) return(finish_embedding(m, emb$name, trace, length(texts)))

  degrade(sprintf(paste0("Embedder '%s' failed: %s. Falling back to hashed lexical vectors: ",
                         "these approximate word overlap, not meaning, so semantic ",
                         "segmentation and top-k retrieval will be markedly less accurate."),
                  emb$name, bad),
          "gr_embed_fallback")
}

#' Whether an embedder is the built-in lexical one, which computes its
#' vectors here and sends no text anywhere. A function registered over
#' "lexical" is not: what it does with the texts is its own business.
#' @noRd
embedder_is_local <- function(emb) {
  is.function(hr_state$embed_fallback) && identical(emb$fn, hr_state$embed_fallback)
}

#' Which embedder a call should use.
#'
#' Order: an explicit argument, then the `embedder` option, then an embed
#' function carried by the client, then `"api"`.
#'
#' The option's default is `NULL`, meaning "whatever the client brought". An
#' earlier version asked whether the option had been set, so that a value you
#' set could beat the handler `hr_mock_client()` makes whether or not you asked
#' for one. `hr_options(hr_options())`, which restores a saved option list as
#' the test helpers and `on.exit()` handlers do, sets every option, so that
#' check could not tell the two apart. The function reads the option's value:
#' `NULL` means the client's embedder.
#'
#' Lookups by name go through the embedder kind's accessor (registry_get()
#' with no state), so the core reads no registry of the document layer.
#' @noRd
pick_embedder <- function(client, embedder = NULL) {
  if (!is.null(embedder)) {
    if (is.function(embedder)) {
      return(list(name = "custom", fn = embedder, deterministic = FALSE))
    }
    return(registry_get("embedder", as_chr1(embedder)))
  }
  opt <- hr_options("embedder")
  if (!is.null(opt) && is_nonblank(as_chr1(opt))) {
    return(registry_get("embedder", as_chr1(opt)))
  }
  if (is.function(client$embed_handler)) {
    # Reported as "api" whatever supplied it: the distinction that matters
    # downstream is semantic vectors versus the lexical fallback, and a
    # client-supplied embedder is on the semantic side of it.
    return(list(name = "api", deterministic = FALSE,
                fn = embed_client))
  }
  registry_get("embedder", "api")
}

#' A client's own embed function, batched and cached as embed_api() is.
#'
#' It used to be handed every text in one call and its vectors were not
#' kept, so `cache` and `batch_size` did nothing and the same texts were paid
#' for again. Each batch is a request like any other, so it answers to
#' hr_options(offline_only) and the run's limits and goes in the ledger. A
#' mock makes no requests: it is given all the texts at once, and nothing of
#' it is checked, recorded or cached.
#' @noRd
embed_client <- function(texts, params) {
  client <- params$client
  model <- params$model
  mock <- inherits(client, "gr_mock_client")
  cache <- isTRUE(params$cache) && !mock
  out <- vector("list", length(texts))
  todo <- seq_along(texts)
  if (cache) {
    keys <- vapply(texts, function(t) embed_cache_key("client", model, t, client),
                   character(1), USE.NAMES = FALSE)
    cache <- !anyNA(keys)
  }
  if (cache) {
    out <- embed_cache_get(keys)
    todo <- which(vapply(out, is.null, logical(1)))
  }
  batch <- if (mock) max(length(texts), 1L) else as.integer(clamp(params$batch_size %||% 64L, 1, 2048))
  groups <- split(todo, (seq_along(todo) - 1L) %/% batch)
  for (b in seq_along(groups)) {
    idx <- groups[[b]]
    m <- embed_client_batch(client, texts[idx], model, params$trace, b, length(groups))
    # Refused here, so that no bad vector is cached. A mock's one answer goes
    # to hr_embed() as it is, which asks the same.
    bad <- embed_matrix_problem(m, length(idx))
    if (mock) return(if (is.null(bad)) embed_unit_rows(m) else m)
    if (!is.null(bad)) gr_abort(bad, class = "gr_embed_error")
    m <- embed_unit_rows(unname(if (is.matrix(m)) m else matrix(m, nrow = length(idx))))
    out[idx] <- lapply(seq_along(idx), function(j) as.numeric(m[j, ]))
    if (cache) embed_cache_put(keys[idx], out[idx], keep = keys)
  }
  embed_bind(out, model)
}

#' Vectors with each row scaled to length 1, as embed_api() returns them, so
#' that their cross-product is cosine similarity. A row of zeros has no
#' direction and stays, and one of length 1 already is not touched, so its
#' last digits do not change.
#' @noRd
embed_unit_rows <- function(m) {
  if (!is.matrix(m)) m <- matrix(m, nrow = NROW(m))
  len <- sqrt(rowSums(m^2))
  off <- is.finite(len) & len > 0 & abs(len - 1) > 1e-12
  if (any(off)) m[off, ] <- m[off, , drop = FALSE] / len[off]
  m
}

#' One batch of texts through a client's own embed function.
#' @noRd
embed_client_batch <- function(client, texts, model, trace, i, n) {
  mock <- inherits(client, "gr_mock_client")
  if (!mock) {
    offline_refuse(client, model)
    embed_governor_check(trace, model, texts, i, n)
    watch_request(trace, "embed.request")
  }
  started <- Sys.time()
  flight <- list2env(list(open = !mock, owed = 0L), parent = emptyenv())
  m <- withCallingHandlers(
    tryCatch(int64_numbers(client$embed_handler(texts, list(model = model))), error = function(e) e),
    interrupt = function(c) embed_interrupted(trace, model, texts, flight, started))
  if (!mock) {
    failed <- inherits(m, "condition")
    # A function that raised was handed the texts first. Whether a provider
    # billed them is not knowable from here, so they are charged once, as
    # hr_call() charges the prompt of a handler that raised.
    embed_record(trace, model, texts, NULL, if (!failed) list(data = list()),
                 problem = if (failed) conditionMessage(m),
                 seconds = as.numeric(difftime(Sys.time(), started, units = "secs")),
                 maybe_billed = if (failed) 1L else 0L)
  }
  if (inherits(m, "condition")) stop(m)
  if (!is.null(client$.log)) {
    client$.log$embeds <- c(client$.log$embeds, list(list(texts = texts, model = model)))
  }
  m
}

#' What is wrong with the vectors an embedder returned for `n` texts, or NULL.
#' @noRd
embed_matrix_problem <- function(m, n) {
  if (!is.numeric(m)) return("it did not return a numeric matrix")
  if (NROW(m) != n) return(sprintf("it returned %d row(s) for %d text(s)", NROW(m), n))
  # Vectors with no dimensions, or with holes, rank nothing: every cosine came
  # out 0 (or NA), and a reader took the first chunk as the best one while the
  # matrix passed for a good one.
  if (length(m) == 0L || (is.matrix(m) && ncol(m) == 0L)) {
    return("it returned vectors with no dimensions")
  }
  if (!all(is.finite(m))) return("it returned missing or non-finite values")
  NULL
}

#' The vectors of one call as a matrix, one row each.
#'
#' One vector space. Rows of different lengths (a cached vector from before
#' the endpoint changed its model, say) used to be padded with zeros to the
#' longest and ranked against each other, which means nothing.
#' @noRd
embed_bind <- function(vectors, model) {
  d <- unique(lengths(vectors))
  if (length(d) != 1L) {
    gr_abort(sprintf("the embeddings for '%s' have different lengths (%s)", model,
                     paste(sort(d), collapse = ", ")),
             class = "gr_embed_error")
  }
  matrix(unlist(vectors, use.names = FALSE), nrow = length(vectors), byrow = TRUE)
}

#' The built-in embeddings-endpoint backend.
#'
#' Batched and cached. Raises on failure: what to do about a failed embedding is
#' the caller's `fallback` policy, not this function's business, and the branch
#' that used to decide it here had to be duplicated for every other path.
#' @noRd
embed_api <- function(texts, params) {
  client <- params$client
  model <- params$model
  cache <- isTRUE(params$cache)
  endpoint <- paste0(as_chr1(client$base_url, "?"), "|",
                     as_chr1(client$.client_id, "<url-addressed>"))
  keys <- vapply(texts, function(t) embed_cache_key(params$embedder, model, t, endpoint),
                 character(1), USE.NAMES = FALSE)
  out <- vector("list", length(texts))
  todo <- seq_along(texts)
  if (cache) {
    out <- embed_cache_get(keys)
    todo <- which(vapply(out, is.null, logical(1)))
  }

  if (length(todo)) {
    # Past the cache, so about to be sent: refused under
    # hr_options(offline_only), as a chat request is. hr_embed()'s `fallback`
    # then decides, and the lexical fallback sends nothing.
    offline_refuse(client, model)
    limit <- hr_model_info(model)$context_window
    # A text longer than the embedding model's window is cut to fit, and the
    # cut goes into the trace: a vector of the opening alone ranks the chunk
    # by its opening alone.
    payload <- vapply(seq_along(todo), function(k) {
      truncate_logged(texts[todo[k]], max(limit - 16L, 16L), "embed.input", params$trace,
                      marker = "", input = todo[k])$text
    }, character(1), USE.NAMES = FALSE)
    batch <- as.integer(clamp(params$batch_size %||% 64L, 1, 2048))
    starts <- seq(1, length(todo), by = batch)
    trace <- params$trace
    for (b in seq_along(starts)) {
      start <- starts[b]
      idx <- todo[start:min(start + batch - 1L, length(todo))]
      texts_b <- payload[match(idx, todo)]
      # Repaired and labelled as a chat message is: bytes that are not valid
      # UTF-8 made the request invalid JSON, or in a C locale sent the text
      # "<e9>" for an accented letter. Valid text goes out as it came.
      body <- list(model = model, input = as.list(sendable_utf8(texts_b)))
      # Same auth path as hr_call(), deliberately: a gateway that needs an
      # `api-key` header for chat needs it for embeddings too, and two copies of
      # the header logic is how one of them ends up a release behind.
      headers <- request_headers(client)
      if (is.null(headers)) no_credentials_error(client)
      # An embeddings request is billed like any other request, so it answers
      # to the same limits and goes in the same ledger. It used to do neither:
      # semantic segmentation, retrieve and iterative spent outside
      # max_calls and max_cost_usd (even `max_calls = 0` sent them), and the
      # trace and hr_trace_cost() said the run cost nothing. A refusal raises
      # like any other failure here, so hr_embed()'s `fallback` decides what
      # happens next; cache hits never get this far and stay free. The
      # governor checks it as it checks a model call, against its worst case:
      # every input token at the model's price (an embedding has no reply). An
      # embedding model with no price is not refused: it costs about a
      # hundredth of a chat model, and gr_read_many() already says when its
      # spend is left out of the ceiling.
      embed_governor_check(trace, model, texts_b, b, length(starts))
      # A retry is asked of the governor as the first attempt was, with one
      # more batch of tokens for each earlier attempt that may have been
      # billed, and with the pause before it (retry_check(), as hr_call()'s
      # retries are). A client whose `gate_retries` field was set to FALSE by
      # hand retries unchecked, as before.
      admit <- if (!identical(client[["gate_retries", exact = TRUE]], FALSE)) {
        local({
          gate <- embed_gate(model, texts_b)
          req <- list(params = list(prompt_tokens = gate$input_tokens))
          function(owed = 0L, wait = 0) retry_check(trace, gate, req, owed, wait)
        })
      }
      client[[".time_left"]] <- function() run_time_left(trace)
      flight <- new.env(parent = emptyenv())
      client[[".flight"]] <- flight
      watch_request(trace, "embed.request")
      started <- Sys.time()
      resp <- withCallingHandlers(
        embed_post(client, paste0(client$base_url, "/embeddings"), headers, body, admit),
        interrupt = function(c) embed_interrupted(trace, model, texts_b, flight, started))
      retry_refusal <- attr(resp, "retry_refusal", exact = TRUE)
      parsed <- if (inherits(resp, "condition") || httr::status_code(resp) >= 300) NULL else
        tryCatch(httr::content(resp, as = "parsed", type = "application/json"),
                 error = function(e) NULL)
      got <- embed_vectors(parsed, length(idx))
      problem <- if (is.null(parsed)) embed_http_problem(resp) else got$problem
      if (!is.null(retry_refusal) && !is.null(problem)) {
        problem <- paste0(problem, " (not retried: ",
                          as_chr1(retry_refusal$message, "a run limit"), ")")
      }
      embed_record(trace, model, texts_b, resp, parsed, problem,
                   seconds = as.numeric(difftime(Sys.time(), started, units = "secs")))
      # After the step, so the refusal's record of the spend includes what
      # the attempts made were charged.
      if (!is.null(retry_refusal)) governor_refuse(trace, retry_refusal)
      if (!is.null(problem)) {
        gr_abort(sprintf("the request to '%s' failed: %s", model, problem),
                 class = "gr_embed_error")
      }
      for (j in seq_along(idx)) {
        v <- got$vectors[[j]]
        out[[idx[j]]] <- v / sqrt(sum(v^2))
      }
      # Every key of this call is kept, the ones it found as well as the ones
      # it stores, so a call never pushes out what it is about to return.
      if (cache) embed_cache_put(keys[idx], out[idx], keep = keys)
    }
  }
  embed_bind(out, model)
}

#' POST one embeddings request, retrying a transient failure as hr_call() does.
#'
#' It used to be one attempt: a single 429 on any batch of a long document sent
#' every row of the matrix to the lexical fallback, although the client's
#' `max_retries` promised otherwise, and the next call, made a moment later,
#' got real vectors. The statuses retried, the backoff and a server's
#' Retry-After are http_call()'s. Returns the last response, or the transport
#' error once the retries are spent, with these attributes for the ledger:
#' `attempts`, the number of requests sent, and `maybe_billed`, how many of
#' them ended in a transport error after the request may have reached the
#' provider (see transport_error_unsent()).
#'
#' `admit`, when it is a function of `(owed, wait)`, is asked before each
#' further attempt, as http_call() asks its own: with the number of earlier
#' attempts that may have been billed and the pause about to be taken, and
#' again after the pause. A retry it refuses is not made: the last failure
#' is returned with the refusal as its `retry_refusal` attribute.
#' @noRd
embed_post <- function(client, url, headers, body, admit = NULL) {
  retries <- as_int1(client$max_retries, 0L)
  attempt <- 0L
  maybe_billed <- 0L
  done <- function(resp, refusal = NULL) {
    structure(resp, attempts = attempt, maybe_billed = maybe_billed, retry_refusal = refusal)
  }
  may_retry <- function(wait) {
    if (!is.function(admit)) return(NULL)
    admit(maybe_billed, wait)
  }
  # Where the request is, for embed_interrupted(), as http_call() keeps it.
  flight <- client[[".flight", exact = TRUE]]
  track <- function(open) {
    if (is.environment(flight)) {
      flight$open <- open
      flight$owed <- maybe_billed
    }
  }
  repeat {
    attempt <- attempt + 1L
    track(TRUE)
    resp <- tryCatch(
      client_post(url,
                  httr::content_type_json(),
                  httr::add_headers(.headers = headers),
                  httr::timeout(timeout_within_run(client$timeout, client)),
                  body = body, encode = "json"),
      error = function(e) e)
    if (inherits(resp, "condition")) {
      if (!transport_error_unsent(conditionMessage(resp))) maybe_billed <- maybe_billed + 1L
      track(FALSE)
      if (attempt > retries) return(done(resp))
      wait <- backoff_delay(as_num1(client$retry_pause_base, 0), attempt)
    } else {
      status <- httr::status_code(resp)
      if (!retryable_response(resp, status) || attempt > retries) return(done(resp))
      track(FALSE)
      wait <- retry_after(resp) %||% backoff_delay(as_num1(client$retry_pause_base, 0), attempt)
    }
    refusal <- may_retry(wait)
    if (!is.null(refusal)) return(done(resp, refusal))
    if (!inherits(resp, "condition")) {
      gr_msg(sprintf("Embeddings request: HTTP %d; retrying in %.1fs (attempt %d/%d).",
                     status, wait, attempt, retries + 1L))
    }
    Sys.sleep(wait)
    refusal <- if (wait > 0) may_retry(0)
    if (!is.null(refusal)) return(done(resp, refusal))
  }
}

#' Why an embeddings request that got no usable body failed: the transport
#' error, or the HTTP status with the provider's own message, so a rate limit,
#' a bad request and a bad key no longer read alike.
#' @noRd
embed_http_problem <- function(resp) {
  if (inherits(resp, "condition")) return(paste0("Transport error: ", conditionMessage(resp)))
  status <- as_int1(httr::status_code(resp), NA_integer_)
  if (is.na(status) || status < 300L) return("the response was not readable JSON")
  moved <- redirect_problem(resp)
  if (!is.null(moved)) return(sprintf("HTTP %d: %s", status, moved))
  body <- tryCatch(httr::content(resp, as = "text", encoding = "UTF-8"), error = function(e) "")
  msg <- tryCatch({
    js <- jsonlite::parse_json(body)
    err <- if (is.list(js)) js[["error"]] else NULL
    if (is.list(err)) as_chr1(err[["message"]], "") else as_chr1(err, "")
  }, error = function(e) "")
  if (!nzchar(msg)) msg <- trimws(substr(as_chr1(body, ""), 1, 300))
  if (nzchar(msg)) sprintf("HTTP %d: %s", status, msg) else sprintf("HTTP %d", status)
}

#' The vectors in an embeddings response, in the order of the texts sent, or
#' why the response cannot be used.
#'
#' Checked rather than trusted. Each element was taken to be the text at its
#' position, but the API says which text a vector is for in its `index`, and
#' a gateway that gathers a batch out of order gave every text another text's
#' vector with nothing to show for it. An element with no embedding (`null`,
#' `[]`) became an empty vector, padded with zeros: a whole batch of them made
#' an n x 0 matrix that hr_embed() returned as good "api" vectors, and one of
#' them made a text no query could ever reach. Either is a failed request now,
#' and hr_embed()'s `fallback` decides what happens next.
#' @return `list(vectors =)` or `list(problem =)`.
#' @noRd
embed_vectors <- function(parsed, n) {
  data <- if (is.list(parsed)) parsed[["data"]] else NULL
  if (!is.list(data) || !length(data)) return(list(problem = "the response held no embeddings"))
  if (length(data) != n) {
    return(list(problem = sprintf("the response held %d embedding(s) for %d text(s)",
                                  length(data), n)))
  }
  index <- lapply(data, function(el) if (is.list(el)) el[["index"]] else NULL)
  given <- !vapply(index, is.null, logical(1))
  if (any(given)) {
    pos <- vapply(index, function(i) as_num1(i, NA_real_), numeric(1))
    if (!all(given) || anyNA(pos) || !setequal(pos, seq_len(n) - 1L) || anyDuplicated(pos)) {
      return(list(problem = sprintf(paste0("the response's `index` fields are not the numbers ",
                                           "0 to %d, one for each text sent"), n - 1L)))
    }
    data <- data[order(pos)]
  }
  vectors <- lapply(data, function(el) {
    e <- if (is.list(el)) el[["embedding"]] else NULL
    v <- unlist(e, use.names = FALSE)
    # A null inside the array is dropped by unlist(), so the lengths disagree.
    if (!is.numeric(v) || length(v) != length(e)) numeric(0) else as.numeric(v)
  })
  len <- lengths(vectors)
  bad <- len == 0L | !vapply(vectors, function(v) all(is.finite(v)) && any(v != 0), logical(1))
  if (any(bad)) {
    return(list(problem = sprintf(paste0("the response held no usable embedding (missing, empty, ",
                                         "non-numeric or all zeros) for %d of %d text(s)"),
                                  sum(bad), n)))
  }
  if (length(unique(len)) != 1L) {
    return(list(problem = sprintf("the response held embeddings of different lengths (%s)",
                                  paste(sort(unique(len)), collapse = ", "))))
  }
  list(vectors = vectors)
}

#' Record one embeddings request in the trace, priced like a model call.
#'
#' It has no prompt messages, so a replay passes over it (a trace does not
#' record vectors; see hr_embed()), while hr_trace_cost(), `spent_usd` and
#' `as.data.frame()` count it like any other request. Tokens are the provider's
#' `usage.prompt_tokens`, or a local count when it reports none (see
#' settle_usage()), and go to the trace's `embed_tokens`. hr_embed() marks a
#' failed request recovered when its fallback replaces it.
#'
#' A failed request is charged what it may have been billed, as hr_call()
#' charges a failed call. One the provider answered (a 2xx reply, whatever
#' its body held) is charged its tokens. One that never got an answer is
#' charged nothing, and its zero is ours: "counted". On top of either, each
#' attempt that ended in a transport error after the request may have reached
#' the provider (`maybe_billed`, embed_post()'s count unless given) is
#' charged the batch's locally counted tokens: a timeout is cut off on this
#' side while the provider finishes and bills the request. Recorded with no
#' tokens, such requests passed a spending limit with the trace showing no
#' spend.
#' @noRd
embed_record <- function(trace, model, texts, resp, parsed, problem = NULL, seconds = NA_real_,
                         maybe_billed = NULL) {
  if (!inherits(trace, "gr_trace")) return(invisible(NULL))
  status <- if (inherits(resp, "condition")) 0L
            else if (inherits(resp, "response")) as_int1(httr::status_code(resp), NA_integer_)
            else NA_integer_
  attempts <- as_int1(attr(resp, "attempts", exact = TRUE), NA_integer_)
  owed <- as_int1(maybe_billed %||% attr(resp, "maybe_billed", exact = TRUE), 0L)
  if (is.na(owed) || owed < 0L) owed <- 0L
  local_tokens <- sum(hr_count_tokens(texts))
  has_data <- is.list(parsed) && !is.null(parsed[["data"]])
  answered <- has_data || (!is.na(status) && status >= 200L && status < 300L)
  usage <- if (answered) {
    ug <- if (is.list(parsed) && is.list(parsed[["usage"]])) parsed[["usage"]] else list()
    settle_usage(list(input = ug[["prompt_tokens"]] %||% ug[["input_tokens"]], output = 0L),
                 local_tokens, "")
  } else {
    usage_record(0L, 0L, "counted")
  }
  if (owed > 0L) {
    usage$input <- as.integer(usage$input + owed * local_tokens)
    usage$provenance <- weaker_provenance(usage$provenance, local_provenance())
  }
  served <- if (is.list(parsed)) as_chr1(parsed[["model"]], NA_character_) else NA_character_
  res <- if (has_data && is.null(problem)) {
    gr_result(TRUE, model = model, usage = usage, served_model = served, attempts = attempts)
  } else {
    # A reply that held embeddings the checks refused was still answered, and
    # billed, so its tokens stay on the step; only its vectors are unusable.
    gr_result(FALSE, model = model, status = status, usage = usage,
              served_model = served, attempts = attempts,
              error = sprintf("Embeddings request to '%s' failed: %s", model,
                              problem %||% embed_http_problem(resp)))
  }
  trace_record(trace, "embed.request", list(), res,
               params = list(model = model, texts = length(texts)), seconds = seconds,
               embedding = TRUE)
}

#' Record an embeddings request an interrupt cut off, as record_interrupted()
#' does a model call: the batch's tokens for each attempt that may have been
#' billed, and nothing when none had been sent. `flight` says which.
#' @noRd
embed_interrupted <- function(trace, model, texts, flight, started) {
  n <- as_int1(flight$owed, 0L) + isTRUE(flight$open)
  if (n < 1L) return(invisible(NULL))
  # Not twice, should the interrupt be signalled again on its way out.
  flight$open <- FALSE
  flight$owed <- 0L
  tryCatch(embed_record(trace, model, texts, structure(list(), attempts = n), NULL,
                        problem = paste("it was interrupted. It may have been billed, so its",
                                        "texts are counted."),
                        seconds = as.numeric(difftime(Sys.time(), started, units = "secs")),
                        maybe_billed = n),
           error = function(e) NULL)
  invisible(NULL)
}

#' Check one embeddings request against the governor, and raise if it is
#' refused.
#'
#' The prompt is counted as governor_input_tokens() counts a request's prompt,
#' with `safety_margin` on top: the provider bills the prompt tokens it
#' counts, and a batch counted at the local figure alone could be admitted
#' and leave the run over its limit. A refusal raises with the classes
#' hr_embed() expects, so its `fallback` decides what happens next.
#' @noRd
embed_governor_check <- function(trace, model, texts, i = 1L, n = 1L) {
  refusal <- governor_check(trace, embed_gate(model, texts), "both")
  if (is.null(refusal)) return(invisible(NULL))
  governor_refuse(trace, refusal)
  gr_abort(embed_cap_message(refusal, i, n),
           class = c(if (refusal$limit %in% c("cost", "unpriced")) "gr_cost_cap"
                     else if (identical(refusal$limit, "calls")) "gr_call_cap",
                     "gr_embed_error"))
}

#' What the governor is asked about one embeddings request, for the first
#' attempt (embed_governor_check()) and for each retry (embed_api()).
#' @noRd
embed_gate <- function(model, texts) {
  margin <- max(as_num1(hr_options("safety_margin"), 0.1), 0)
  list(model = model, label = "embed.request",
       input_tokens = ceiling(sum(hr_count_tokens(texts)) * (1 + margin)),
       output_tokens = 0, unpriced_ok = TRUE)
}

#' Why an embeddings request was not sent: the governor's reason, and which
#' request of the batch it was.
#' @noRd
embed_cap_message <- function(refusal, i, n) {
  what <- if (n > 1L) sprintf("embeddings request %d of %d", i, n) else "the embeddings request"
  sprintf("%s: %s", what, conditionMessage(refusal))
}

#' Key for one cached embedding.
#'
#' The embedder name is part of it. Without that, switching embedders returned
#' the previous one's vectors for the same text and model: two different vector
#' spaces silently mixed in one matrix, and a cosine similarity computed across
#' them means nothing at all.
#' @noRd
embed_cache_key <- function(embedder, model, text, endpoint = "") {
  # A client with its own embed function has no endpoint. Its vectors are filed
  # under the id made with that function: two clients with one `id` can carry
  # different functions, and a client is a plain list, so the function can be
  # replaced. NA (nothing to file them under) once it was, or without an id.
  if (is.list(endpoint)) {
    own <- endpoint[[".embed_own", exact = TRUE]]
    if (is.null(own) || !identical(own$fn, endpoint$embed_handler)) return(NA_character_)
    endpoint <- own$id
  }
  # The endpoint, because `embedder` is the literal "api" for every
  # URL-addressed client: two clients with different `base_url` and the same
  # model id shared one entry, and the second one's vectors were the first
  # one's. The embedder name was added to prevent that failure ("two different
  # vector spaces silently mixed in one matrix"). The model id reintroduced it
  # one field over, where a cosine similarity is meaningless and looks fine.
  gr_hash(list("readgpt-embed-v2", as_chr1(embedder, "?"), as_chr1(model, "?"),
               as_chr1(endpoint, ""), key_text(as_chr1(text))))
}

#' How much the session's embedding cache holds, in bytes, before the vectors
#' used least recently are dropped from it. About 10,000 vectors of 1,536
#' dimensions.
#' @noRd
.gr_embed_cache_bytes <- 128 * 1024^2

#' The session's embedding cache, kept within .gr_embed_cache_bytes.
#'
#' It kept every vector the "api" embedder returned for the life of the R
#' process, so a long session, or a Shiny server that ranks the chunks of one
#' document after another, only ever grew. The vectors used least recently are
#' now dropped once the ones held come to more than the budget, as the document
#' cache drops documents (doc_cache_put()). Dropping one costs an embeddings
#' request again, never a wrong vector: the key is unchanged. The order of use
#' and the sizes are kept in the cache itself, under names ls() does not list,
#' so gr_flush_caches() clears them with it.
#' @return A list with the cached vector for each key, NULL where there is none.
#' @noRd
embed_cache_get <- function(keys) {
  cache <- hr_state$embed_cache
  out <- lapply(keys, function(k) cache[[k]])
  hit <- unique(keys[!vapply(out, is.null, logical(1))])
  if (length(hit)) cache$.order <- c(setdiff(cache$.order %||% character(0), hit), hit)
  out
}

#' Store `vectors` under `keys`, then drop the vectors used least recently
#' until what is held fits `budget`. Nothing in `keep` is dropped (the call
#' storing these passes every key it is about to return), so one call larger
#' than the budget is kept whole and trimmed by the next.
#' @noRd
embed_cache_put <- function(keys, vectors, keep = keys, budget = .gr_embed_cache_bytes) {
  cache <- hr_state$embed_cache
  for (i in seq_along(keys)) assign(keys[i], vectors[[i]], envir = cache)
  order <- c(setdiff(cache$.order %||% character(0), keys), unique(keys))
  sizes <- cache$.sizes %||% numeric(0)
  # A vector stored some other way has its size taken here, so it is counted.
  measure <- unique(c(keys, setdiff(order, names(sizes))))
  sizes[measure] <- vapply(measure, function(k) as.numeric(utils::object.size(cache[[k]])),
                           numeric(1))
  sizes <- sizes[order]
  over <- sum(sizes) - budget
  if (over > 0) {
    old <- which(!order %in% keep)
    n <- match(TRUE, cumsum(sizes[old]) >= over, nomatch = length(old))
    if (n > 0L) {
      gone <- order[old[seq_len(n)]]
      rm(list = gone[vapply(gone, exists, logical(1), envir = cache, inherits = FALSE)],
         envir = cache)
      order <- order[-old[seq_len(n)]]
      sizes <- sizes[order]
    }
  }
  cache$.order <- order
  cache$.sizes <- sizes
  invisible(NULL)
}

#' @noRd
finish_embedding <- function(m, source, trace, n) {
  if (!is.matrix(m)) m <- matrix(m, nrow = n)
  attr(m, "embedding_source") <- source
  trace_note(trace, "embed", list(n = n, dim = ncol(m), source = source))
  m
}
