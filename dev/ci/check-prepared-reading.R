# Run against an installed harnessr with Rscript dev/ci/check-prepared-reading.R.
# All files and all Git commands belong to the disposable synthetic fixture.
suppressPackageStartupMessages(library(harnessr))

check_prepared_reading <- function() {
  old <- hr_options(verbose = FALSE, offline_only = TRUE)
  on.exit(hr_options(old), add = TRUE)
  work <- tempfile("prepared-reading-")
  dir.create(work, mode = "0700")
  on.exit(unlink(work, recursive = TRUE), add = TRUE)
  folder <- function(name) {
    path <- file.path(work, name)
    dir.create(path, mode = "0700", recursive = TRUE)
    path
  }
  call <- function(id, tool, args, expect = NULL) {
    list(reply = "", expect = expect,
         tool_calls = list(list(id = id, name = tool, arguments = args)))
  }
  refused <- function(expr, reason) {
    err <- tryCatch({ force(expr); NULL }, error = identity)
    stopifnot(inherits(err, "error"), grepl(reason, conditionMessage(err), fixed = TRUE))
  }
  offered <- function(client) {
    vapply(client$calls()[[1L]]$params$tools, `[[`, character(1), "name")
  }

  retain <- "Preserve leading zeros in invoice identifiers."
  remove <- "Remove leading zeros from invoice identifiers."
  unrelated <- "The invoice footer displays the currency."
  files <- c(active = file.path(folder("active"), "policy.md"),
             draft = file.path(folder("draft"), "policy.md"),
             other = file.path(folder("other"), "notes.md"))
  writeLines(paste("Version caf\u00e9.", retain), files[["active"]])
  writeLines(remove, files[["draft"]])
  writeLines(unrelated, files[["other"]])
  prepared <- gr_prepare_sources(files, work_dir = folder("prepared"))

  # Each agentic reader gets just one prepared document. A scripted
  # reply can cite the clause only after seeing it in a read_chunk result.
  read_rule <- function(source, text, missing = FALSE) {
    chunks <- gr_source_chunks(prepared, source)
    view <- gr_locate_quote(prepared, source, text)
    stopifnot(nrow(view) == 1L, nrow(chunks$chunks) == 1L)
    id <- view$chunk_id[[1L]]
    # In this one-passage fixture the chunk is the entire representation.
    # The accent before the active clause makes byte and character starts differ.
    bytes <- charToRaw(enc2utf8(chunks$chunks$text[[1L]]))
    stopifnot(identical(bytes[seq.int(view$first, view$last)], charToRaw(enc2utf8(text))))
    citation <- sprintf("[chunk %d]", id)
    client <- hr_script_client(list(
      call("read", "read_chunk", list(chunk_id = id)),
      list(expect = text, reply = if (missing) "NOT_IN_DOCUMENT" else paste(text, citation))
    ))
    ans <- gr_read(chunks, "How should the parser handle invoice identifier formatting?",
                   client, "agentic")
    stopifnot(setequal(offered(client), c("search_document", "read_chunk", "read_section")),
              identical(ans$notes$chunks_read, as.integer(id)), !isTRUE(ans$partial),
              identical(is_not_found(ans), missing))
    if (missing) return(NULL)
    shown <- gr_locate_quote(prepared, source, text, reference = view, answer = ans)
    stopifnot(identical(view, shown), identical(attr(shown, "status"), "located"))
    stopifnot(grepl(text, ans$answer, fixed = TRUE), grepl(citation, ans$answer, fixed = TRUE))
    list(source = source, quote = text, view = view, answer = ans$answer)
  }
  active <- read_rule("active", retain)
  draft <- read_rule("draft", remove)
  absent <- read_rule("other", unrelated, missing = TRUE)
  stopifnot(active$view$revision != draft$view$revision)

  repo <- folder("repository")
  dir.create(file.path(repo, "R"))
  parser <- file.path("R", "invoice.R")
  original <- "parse_invoice_id <- function(x) as.character(as.integer(x))"
  correction <- "parse_invoice_id <- function(x) as.character(x)"
  writeLines(original, file.path(repo, parser))
  writeLines(c("source('R/invoice.R')", "stopifnot(identical(parse_invoice_id('27'), '27'))"),
             file.path(repo, "smoke.R"))
  git <- function(args) {
    out <- system2("git", c("-C", shQuote(repo), "-c", "core.hooksPath=/dev/null",
                            "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                            args), stdout = TRUE, stderr = TRUE)
    if (!is.null(attr(out, "status"))) stop(paste(out, collapse = "\n"))
    out
  }
  git("init")
  git(c("add", "--", "R/invoice.R", "smoke.R"))
  git(c("-c", "commit.gpgsign=false", "commit", "-qm", "fixture"))
  base_commit <- git(c("rev-parse", "HEAD"))
  # This independent assertion and its input never enter the repository
  # or the coding client's messages. The visible smoke test uses another ID.
  invoice_result <- function(path) {
    e <- new.env(parent = baseenv())
    sys.source(file.path(path, parser), envir = e)
    e$parse_invoice_id("0017")
  }
  before <- invoice_result(repo)
  stopifnot(identical(before, "17"))

  task <- ag_task(repo, paste("Read the authorized reference, then update the invoice parser",
                              "to follow its identifier formatting rule."),
                  id = "invoice", test = c("Rscript", "--vanilla", "smoke.R"), test_parse = "exit")
  # A normal catalog still lacks the opt-in knowledge and document tools.
  ordinary <- hr_script_client(list("No change requested."))
  ag_run(ag_task(repo, "Finish without changing any files.", id = "catalog", test = NULL),
         ordinary, hr_config("automated"), model = "mock-model", run_dir = file.path(work, "catalog"))
  stopifnot(!any(c("search_knowledge", "read_knowledge", "read_chunk") %in% offered(ordinary)))

  # Only this fixture's two exact and opposed clauses are considered.
  # A missing or conflicting requirement stops before a coding client exists.
  select_rule <- function(reads) {
    known <- Filter(Negate(is.null), reads)
    if (!length(known)) stop("Missing identifier requirement.")
    if (length(unique(vapply(known, `[[`, character(1), "quote"))) != 1L) {
      stop("Conflicting identifier requirements.")
    }
    known[[1L]]
  }
  out_dir <- folder("one-granted-projection")
  grants <- 0L
  repair <- function(reads) {
    rule <- select_rule(reads)
    projection <- gr_source_projection(prepared, rule$source, out_dir)
    name <- basename(projection)
    id <- rule$view$passage_id[[1L]]
    hash <- function() digest::digest(file = projection, algo = "sha256", serialize = FALSE)
    check_grant <- function() {
      current <- gr_locate_quote(prepared, rule$source, rule$quote)
      if (!identical(current, rule$view) || !identical(hash(), digest)) {
        stop("The granted evidence changed.")
      }
    }
    digest <- hash()
    stopifnot(length(projection) == 1L, file.exists(projection), !is.na(digest),
              identical(normalizePath(dirname(projection)), normalizePath(out_dir)))
    check_grant()
    client <- hr_script_client(list(
      call("search", "search_knowledge", list(pattern = "invoice")),
      call("reference", "read_knowledge", list(path = name), expect = name),
      call("view", "view", list(path = "R/invoice.R"), expect = c(id, rule$quote)),
      call("edit", "edit", list(path = "R/invoice.R", old_text = original, new_text = correction),
           expect = original),
      list(reply = paste("Implemented the requirement in passage", id))
    ))
    grants <<- grants + 1L
    result <- ag_run(task, client, hr_config("automated", knowledge.sources = projection),
                     model = "mock-model", run_dir = file.path(work, "repair"))
    stopifnot(result$status == "passed", nrow(client$expect_failures()) == 0L)
    calls <- client$calls()
    shown <- Filter(function(m) identical(m$role, "tool") && identical(m$tool_call_id, "reference"),
                    calls[[3L]]$messages)
    stopifnot(length(shown) == 1L, grepl(id, shown[[1L]]$content, fixed = TRUE),
              grepl(rule$quote, shown[[1L]]$content, fixed = TRUE))
    messages <- unlist(lapply(calls, `[[`, "messages"), use.names = FALSE)
    for (private in c(unname(files), projection, "0017", unrelated, remove)) {
      stopifnot(!any(grepl(private, messages, fixed = TRUE)))
    }
    list(result = result, projection = projection, check_grant = check_grant)
  }
  refused(repair(list(absent)), "Missing identifier requirement.")
  refused(repair(list(active, draft)), "Conflicting identifier requirements.")
  stopifnot(grants == 0L)
  run <- repair(list(active))
  stopifnot(grants == 1L, grepl(paste0("-", original), run$result$patch, fixed = TRUE),
            grepl(paste0("+", correction), run$result$patch, fixed = TRUE))

  # Apply the actual returned patch to a fresh copy for the independent
  # check. The original fixture must still fail and have a clean Git status.
  checked <- ag_sandbox(repo, kind = "copy")
  on.exit(checked$dispose(), add = TRUE)
  checked$reset(run$result$patch)
  after <- invoice_result(checked$root)
  stopifnot(identical(after, "0017"), identical(invoice_result(repo), before),
            identical(git(c("rev-parse", "HEAD")), base_commit),
            !length(git(c("status", "--porcelain", "--untracked-files=all"))))
  cat(active$answer, "\n")
  print(active$view[, c("source_id", "revision", "passage_id", "first", "last")],
        row.names = FALSE)
  cat(run$result$patch, sprintf("\nIndependent check for 0017: before %s, after %s.\n", before, after))

  # Recheck the pinned evidence immediately before any continuation.
  projection_bytes <- readBin(run$projection, "raw", file.size(run$projection))
  writeLines("Changed projection.", run$projection)
  refused(run$check_grant(), "The granted evidence changed.")
  writeBin(projection_bytes, run$projection)
  run$check_grant()
  writeLines(c(paste("Version caf\u00e9.", retain), "", "Revision two."), files[["active"]])
  stale <- tryCatch({ run$check_grant(); NULL }, error = identity)
  stopifnot(inherits(stale, "gr_stale_source"))
  next_set <- gr_prepare_sources(files, work_dir = folder("next-prepared"))
  next_view <- gr_locate_quote(next_set, "active", retain)
  stopifnot(nrow(next_view) == 1L, active$view$source_id == next_view$source_id,
            active$view$revision != next_view$revision, grants == 1L)
  invisible(TRUE)
}

check_prepared_reading()
