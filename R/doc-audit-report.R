# doc-audit-report.R: the run, written out so somebody else can check it.
#
# WHY THIS FILE EXISTS
# Everything needed to audit a review is already recorded: the criteria that were
# fixed in advance, which documents were seen and what was decided about each,
# every extracted value with the sentence it came from and whether that sentence
# is really in the document, and what the whole thing cost. It is recorded across
# four objects and half a dozen data frames, which means that in practice nobody
# looks at it.
#
# This assembles it into one file. The person who ran it can index into
# `$evidence`. The file is for the reviewer, co-author or regulator who did
# not, and whose question is "how do you know?"
#
# THE REPORT MUST NOT FLATTER THE RUN. An audit that shows only the rows that
# worked is worse than no audit, because it looks like diligence. So the
# unverified quotes, the documents that could not be read, the screening calls
# the model would not make, the fields the extraction could not tie to a
# sentence, and the citations pointing at rows that do not exist are all in it,
# near the top, counted. If a run went badly, the report says so.
#
# And it states what the checking does NOT establish, because a verification
# column that a reader over-reads is a liability. Confirming that a quoted
# sentence appears in the document is not confirming that it supports the claim.

#' Write the run out as an auditable report
#'
#' One self-contained HTML file holding everything a reader needs to check the
#' work without running it: the protocol that was fixed in advance, what happened
#' to every document, every extracted value with the sentence and page it came
#' from, whether that sentence is in the document, what was written and which rows
#' each claim rests on, and what the run cost.
#'
#' Pass the stages you ran; the report leaves out what you omit. You must give
#' `path` and at least one of `screening`, `extraction`, `synthesis` and
#' `answer`. Without one of those four, or when a stage is not the object it
#' should be, the call stops with an error of class `gr_bad_audit_input`.
#'
#' @param path Where to write the HTML file. A file already there is replaced
#'   without asking. The report quotes passages from your documents, so check
#'   who may read them before you share it.
#' @param screening,extraction,synthesis The objects from [gr_screen()],
#'   [gr_extract()] and [gr_synthesise()].
#' @param protocol The [gr_protocol()] the run was made under. Worth passing even
#'   when the other objects carry its pieces: the criteria as *written* are what
#'   a reader checks the decisions against. The report compares it with what
#'   each stage recorded using (the screening's question and criteria, the
#'   extraction's schema, the write-up's question and outline). If they
#'   differ, as they do for a protocol edited after the run, the report says so at the
#'   top of the protocol section and shows what each stage used, so edited
#'   criteria do not appear as the ones fixed in advance.
#'   If no stage recorded anything to compare it with, the report says that too.
#' @param title A heading for the report.
#' @return `path`, invisibly.
#'
#' @section Readers of the report:
#' The report is for a reviewer, co-author or regulator who did not run the
#' work and asks how you know each value. You ran it, so you can index into
#' `$evidence` yourself. The report lays out this chain: a claim cites a study,
#' the study is a row,
#' the row's values each cite a sentence, and each sentence was checked against
#' the page it was attributed to.
#'
#' @section Limits of verification:
#' Verification means a quoted sentence occurs in the chunk it was credited
#' to. It does not show that the sentence supports the value extracted from
#' it, or that the value is right. A verified quote and a wrong reading of it
#' look identical here; the check rules out only an invented quote. The report
#' states this limit beside the column, so a reader does not take "verified"
#' to mean "correct".
#'
#' A page is given to a span found on one page of the document. A span found on
#' several pages, or not found at all, keeps the page of the chunk it was
#' credited to, so an unverified quote shown with a page was not found on it.
#'
#' @section Failures come first:
#' The report counts unverified quotes, documents that could not be read,
#' screening calls the model declined to make, fields nothing supported and
#' citations pointing at rows that do not exist near the top, before the
#' results.
#'
#' @param calibration A [gr_calibrate()] result, to add a section saying how good
#'   the screening is: sensitivity, specificity, kappa, and how many eligible
#'   studies the screener threw away. Without it the report describes the run
#'   but not how well the screener performed.
#' @param claims A [gr_claims()] result, or `NULL` to take the one the synthesis
#'   carries. It links the claim each sentence makes back to the studies meant
#'   to support it. No other section of the report makes that link.
#' @param records A [gr_records()]. Adds the search itself to the report
#'   (which sources, with what query, on what date) and starts the flow counts
#'   at identification. Without one the report states that no search was
#'   recorded, because a review has to report its search.
#' @param answer A [gr_answer] from [answer_document()], or a `gr_corpus` from
#'   [gr_read_many()]. Adds the question, the answer, whether it is complete,
#'   what it cost, and the passages it came from in document order; see "An
#'   answer" below.
#' @param open Open the report once it is written: in the RStudio viewer when
#'   the file is under [tempdir()], and otherwise in the web browser. By
#'   default only in an interactive session.
#' @param recall A [gr_search_recall()] result, to add how many of a set of
#'   papers already known to be relevant the search found, as relative
#'   recall with its interval, and which seeds it missed. It is the last
#'   argument, so calls that pass arguments by position keep working.
#'
#' @section Stage times and versions:
#' Under the title, the report gives the time it was written and the harnessr
#' version that wrote it, and then, for each stage passed, when that stage
#' ran and the version that ran it, from the stage's own trace. The times are
#' shown side by side and not compared: a reader sees from them how long after
#' the run the report was written. Only the version is checked: a stage whose
#' version differs from the report's is flagged. A stage saved without that
#' record says "not recorded".
#'
#' @section The checks behind "verified":
#' "What this report does not establish" says what each check behind a
#' "verified" or a count of failures looks at: the quote check (the quoted
#' sentence is in the chunk), the value check behind `n_unverified` (a number
#' is one the quote states), and, for a write-up, the citation check (the row
#' exists and the section was given it) and the figures check (the figure is
#' in what the writer was shown for that sentence). None of them confirms a
#' value or a sentence is right.
#'
#' @section Files and their records:
#' If the screening, the extraction or a `gr_corpus` was read from a
#' [gr_records()], a section says how many files name their record's title
#' or DOI in their opening text and lists those that do not (the `identity`
#' column of [gr_read_many()]).
#'
#' @section An answer:
#' With `answer`, the report shows the answer or says that it was not found,
#' whether it is partial and why, the recipe, reader, number of requests and
#' cost, and any warnings. Then the passages behind it, grouped by chunk and in
#' document order, each with its page, section and chunk number:
#' \itemize{
#'   \item A quotation a reader copied out (`skim`, `extract`) is highlighted in
#'     the chunk it came from. One that is not in that chunk is listed under it
#'     and flagged.
#'   \item A chunk a reader sent whole (`stuff`, `retrieve`, `rerank`) is shown
#'     with the numbers from the answer highlighted where they occur. The
#'     highlights show where to look; they do not show that the chunk supports
#'     the answer. A chunk the answer
#'     cites as `[chunk n]` is marked as cited.
#'   \item `map_reduce` answers each chunk and then combines the answers. Its
#'     answer from each chunk is shown as such: the model's words, not the
#'     document's. `refine` and `hierarchical` keep no passages, and the report
#'     says so.
#' }
#' A passage over 6,000 characters, such as a whole document sent in one
#' request, is cut to the text around what is highlighted, with each cut shown
#' as "\[...\]".
#' Last comes one row per request, from `as.data.frame()` on the answer's
#' trace (see [hr_trace()]), without the prompts and replies. If the answer
#' records which steps of a trace shared with other runs are its own, the
#' report limits the requests, the rows and the cost to those steps.
#'
#' A `gr_corpus` gives one row per document, then each document's answer and
#' passages. Answers are there only if the run kept them (`keep_answers`).
#'
#' The report says "not partial" only when the reader did not mark the answer partial
#' and no request on its trace failed. A failed request is flagged even when
#' the reader did not count it; a trace shared with other runs flags their
#' failures too, because an error cannot always be put in one run. An answer
#' that is "not found" because the request that would have given it failed is
#' shown as no answer, not as a finding about the document.
#'
#' @section Web addresses:
#' A document fetched from a web address is shown without the user name,
#' password, query string or fragment in the address, which is where presigned
#' and tokenised links carry their credentials. The query is replaced by a short
#' fingerprint, so two addresses that differ only there stay apart. This covers
#' the document names, the error and warning text the report shows, and the
#' answer's document. It does not change what the objects themselves hold.
#'
#' @section Claims and the write-up:
#' The claims table has a `section` column only when the synthesis recorded
#' which section each claim was given to. If a revision pass
#' (`coherence`) was kept, "What was written" shows the published text and the
#' studies each of its headings cites, then the sections as first drafted,
#' with their checks, under "Draft before revision", and the passes that ran,
#' with the words of prose each was given and gave back. If the outline was
#' one of several [gr_outline()] compared and chosen with [gr_outline_pick()],
#' "What was written" says which one, and how far its grouping of the claims
#' lies from the first proposal's.
#' The cost table includes the calls [gr_claims()] made and, when the
#' write-up's outline came from it, those [gr_outline()] made. If any request was sent
#' with a reasoning effort (`effort` in [gr_read_spec()]), the cost table says
#' which efforts each stage's requests carried, and the table of requests has
#' an `effort` column.
#' @references
#' Page, M. J. and others (2021). The PRISMA 2020 statement: an updated
#' guideline for reporting systematic reviews. *BMJ*, n71.
#' \doi{10.1136/bmj.n71}
#' @seealso [gr_flow()], [gr_screen()], [gr_extract()], [gr_synthesise()],
#'   [gr_verify_evidence()], [answer_document()], [gr_read_many()],
#'   `vignette("review")`, section "Counting and reporting the run"
#' @export
#' @examples
#' fields <- gr_fields(design = "The study design")
#' cl <- hr_mock_client(function(messages, params) {
#'   '{"design":"randomised trial","design__quote":"We ran a randomised trial."}'
#' })
#' f <- tempfile(fileext = ".txt"); writeLines("We ran a randomised trial.", f)
#' x <- gr_extract(f, fields, client = cl)
#'
#' out <- gr_audit_report(tempfile(fileext = ".html"), extraction = x, open = FALSE)
#' file.exists(out)
#'
#' # One answer and the passages behind it.
#' cl2 <- hr_mock_client(function(m, p) "Revenue was 45.2 million dollars.")
#' ans <- answer_document(gr_example(), "What was revenue?", "fast", client = cl2)
#' page <- gr_audit_report(tempfile(fileext = ".html"), answer = ans, open = FALSE)
gr_audit_report <- function(path, screening = NULL, extraction = NULL,
                            synthesis = NULL, protocol = NULL, title = NULL,
                            claims = NULL, records = NULL, calibration = NULL,
                            answer = NULL, open = interactive(), recall = NULL) {
  whole_args()
  # `claims` and `records` are APPENDED, not slotted in where they belong
  # thematically. Inserting `claims` fourth silently rebound the fourth
  # positional argument of every existing call: gr_audit_report(p, s, x, syn)
  # wrote a report with the synthesis filed as claims and no synthesis section
  # in it, and nothing said so. A new argument goes at the end.
  if (!is_nonblank(path)) gr_abort("`path` must be a file path.")
  for (pair in list(list(screening, "gr_screening", "screening"),
                    list(extraction, "gr_extraction", "extraction"),
                    list(synthesis, "gr_synthesis", "synthesis"),
                    list(protocol, "gr_protocol", "protocol"),
                    list(claims, "gr_claims", "claims"),
                    list(records, "gr_records", "records"),
                    list(calibration, "gr_calibration", "calibration"),
                    list(recall, "gr_search_recall", "recall"))) {
    if (!is.null(pair[[1]]) && !inherits(pair[[1]], pair[[2]])) {
      gr_abort(sprintf("`%s` must be a %s object.", pair[[3]], pair[[2]]),
               class = "gr_bad_audit_input")
    }
  }
  if (!is.null(answer) && !inherits(answer, c("gr_answer", "gr_corpus"))) {
    gr_abort("`answer` must be a gr_answer from answer_document() or a gr_corpus from gr_read_many().",
             class = "gr_bad_audit_input")
  }
  if (is.null(screening) && is.null(extraction) && is.null(synthesis) && is.null(answer)) {
    gr_abort(paste0("Nothing to report. Pass at least one of `screening`, `extraction`, ",
                    "`synthesis` or `answer`: a report of nothing is not evidence that nothing ",
                    "happened."),
             class = "gr_bad_audit_input")
  }
  # Objects saved by an earlier version get the fields added since.
  screening <- gr_upgrade_stage(screening)
  extraction <- gr_upgrade_stage(extraction)
  synthesis <- gr_upgrade_stage(synthesis)
  claims <- gr_upgrade_stage(claims)
  calibration <- gr_upgrade_stage(calibration)

  question <- as_chr1(protocol$question %||% synthesis$question %||% report_question(answer) %||%
                        screening$summary$document[0] %||% "", "")
  # The screening and extraction objects now carry the record set they were run
  # over, so the search reaches the report whether or not the caller remembered
  # to hand it over a second time at the end. Passing `records` still wins.
  # An extraction after a screening of abstracts knows more: which reports
  # were sought and found.
  records <- records %||%
    (if (identical(screening[["screen_on", exact = TRUE]], "abstracts")) extraction$records) %||%
    screening$records %||% extraction$records
  review <- !is.null(screening) || !is.null(extraction) || !is.null(synthesis)
  # Every number in the report has a point, whatever the session's options say.
  body <- doc_plain_numbers(c(
    audit_header(title, question, protocol, screening, extraction, synthesis, answer,
                 claims = claims %||% synthesis$claims),
    audit_answer(answer),
    audit_protocol(protocol, extraction, screening, synthesis),
    audit_flow(screening, extraction, records, claims %||% synthesis$claims),
    audit_unknown_rows(synthesis),
    audit_settings(screening = screening, extraction = extraction, claims = claims %||% synthesis$claims,
                   synthesis = synthesis),
    audit_identity(screening, extraction, answer),
    audit_screening(screening),
    audit_calibration(calibration),
    audit_extraction(extraction),
    audit_evidence(extraction),
    audit_claims(synthesis, claims),
    audit_synthesis(synthesis),
    # The search belongs to a review. A report on one answer has none to show.
    if (review || !is.null(records)) audit_search(records),
    audit_search_recall(recall),
    audit_cost(screening = screening, extraction = extraction, synthesis = synthesis,
               reading = answer, claims = claims %||% synthesis$claims),
    audit_caveats(screening = !is.null(screening), answer = !is.null(answer),
                  quotes = review || answer_has_quotes(answer),
                  values = !is.null(extraction), written = !is.null(synthesis))
  ))
  write_utf8_lines(c(audit_head(title), body, "</body>", "</html>"), path)
  gr_msg(sprintf("Audit report written to %s", path))
  if (isTRUE(open)) audit_open(path)
  invisible(path)
}

# --- internals -------------------------------------------------------------

#' @noRd
audit_head <- function(title) {
  c('<!DOCTYPE html>', '<html lang="en">', '<head>', '<meta charset="utf-8">',
    sprintf('<title>%s</title>', esc(title %||% "harnessr audit report")),
    '<style>',
    'body{font:15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Helvetica,Arial,sans-serif;',
    '  max-width:1100px;margin:2rem auto;padding:0 1.25rem;color:#1a1a1a}',
    'h1{font-size:1.6rem;margin-bottom:.2rem} h2{font-size:1.15rem;margin-top:2.2rem;',
    '  border-bottom:1px solid #ddd;padding-bottom:.3rem}',
    'table{border-collapse:collapse;width:100%;margin:.6rem 0;font-size:13px}',
    'th,td{border:1px solid #ddd;padding:.35rem .5rem;text-align:left;vertical-align:top}',
    'th{background:#f6f6f6;font-weight:600}',
    'td.num{text-align:right;font-variant-numeric:tabular-nums}',
    '.sub{color:#666} .flag{color:#a11;font-weight:600} .ok{color:#161}',
    'blockquote{margin:.4rem 0;padding:.3rem .8rem;border-left:3px solid #ccc;color:#333}',
    'code{background:#f4f4f4;padding:.05rem .3rem;border-radius:3px}',
    '.note{background:#fbfbf6;border:1px solid #e6e3cf;padding:.7rem 1rem;margin:1rem 0}',
    '.card{border:1px solid #ddd;border-radius:4px;padding:.5rem .9rem;margin:.9rem 0}',
    '.where{font-size:13px;color:#555;margin:.2rem 0 .4rem}',
    '.passage{white-space:pre-wrap;margin:.3rem 0;font-size:14px}',
    'mark{background:#fde68a;padding:0 .1rem}',
    '</style>', '</head>', '<body>')
}

#' The header: what ran, when each stage ran and on which version, and when
#' the report was written and by which version.
#'
#' The report is often written long after the run, by a later version, and a
#' header that gave only the report's own time and version stated those as
#' the run's. Each stage's time and version come from its trace, which records
#' both when it is made (hr_trace()).
#' @noRd
audit_header <- function(title, question, protocol, screening, extraction, synthesis,
                         answer = NULL, claims = NULL) {
  ran <- c(if (!is.null(screening)) "screened", if (!is.null(extraction)) "extracted",
           if (!is.null(synthesis)) "synthesised",
           if (inherits(answer, "gr_answer")) "answered",
           if (inherits(answer, "gr_corpus"))
             sprintf("answered across %d document(s)", NROW(answer$summary)))
  version <- as.character(utils::packageVersion("harnessr"))
  c(sprintf("<h1>%s</h1>", esc(title %||% "harnessr audit report")),
    if (nzchar(question)) sprintf("<p><strong>Question.</strong> %s</p>", esc(question)),
    sprintf("<p class='sub'>Stages run: %s. Report written %s by harnessr %s.</p>",
            esc(paste(ran, collapse = ", ")),
            esc(format(Sys.time(), "%Y-%m-%d %H:%M %Z")),
            esc(version)),
    audit_stage_runs(list(screening = screening, extraction = extraction, claims = claims,
                          synthesis = synthesis,
                          reading = if (inherits(answer, "gr_corpus")) answer,
                          answer = if (inherits(answer, "gr_answer")) answer),
                     version))
}

#' When each stage ran and the harnessr version that ran it, from its trace.
#'
#' `started` is when the stage's trace was made, shown in UTC, and the
#' version is the one hr_trace() records in `meta` (under its old name,
#' `readgpt`). A stage saved without a trace, or with one from before either
#' was recorded, says "not recorded". A version other than the report's is
#' flagged: prompts and readers change between versions.
#' @noRd
audit_stage_runs <- function(stages, version) {
  stages <- Filter(Negate(is.null), stages)
  if (!length(stages)) return(NULL)
  rows <- lapply(names(stages), function(nm) {
    tr <- tryCatch(stages[[nm]][["trace", exact = TRUE]], error = function(e) NULL)
    get <- function(f) {
      tryCatch(if (is.environment(tr) || is.list(tr)) tr[[f]], error = function(e) NULL)
    }
    started <- get("started")
    when <- if (inherits(started, "POSIXct") && length(started) == 1L && !is.na(started)) {
      format(started, "%Y-%m-%d %H:%M:%S UTC", tz = "UTC")
    } else if (is.character(started) && length(started) == 1L && !is.na(started)) {
      started
    } else NA_character_
    meta <- get("meta")
    ver <- if (is.list(meta)) as_chr1(meta[["readgpt", exact = TRUE]] %||%
                                        meta[["harnessr", exact = TRUE]], NA_character_)
           else NA_character_
    data.frame(stage = nm, started = when, harnessr = ver, stringsAsFactors = FALSE)
  })
  tab <- do.call(rbind, rows)
  differs <- !is.na(tab$harnessr) & tab$harnessr != version
  tab$started[is.na(tab$started)] <- "not recorded"
  tab$harnessr[is.na(tab$harnessr)] <- "not recorded"
  c("<p class='sub'>When each stage ran, and the harnessr version that ran it, from the stage's",
    "own trace. They can differ from the report's.</p>",
    html_table(tab, flag = list(harnessr = function(v) differs),
               caption = "When each stage ran, and its harnessr version", scope = TRUE),
    if (any(differs))
      sprintf(paste0("<p class='flag'>%s ran on a harnessr version other than this report's ",
                     "(%s). Prompts and readers change between versions, so read the run as ",
                     "that version made it.</p>"),
              esc(paste(tab$stage[differs], collapse = ", ")), esc(version)))
}

#' The protocol, checked against what the run recorded using.
#'
#' A protocol is a plain list anyone can edit after the run, and the report is
#' handed whichever one the caller has now. Rendered under "fixed before any
#' document was read" without a look at the stages, criteria added after seeing
#' the results were presented as the ones the decisions were made against.
#' That is the drift the protocol exists to rule out. The screening records its
#' question and criteria, the extraction its schema and the write-up its
#' question and outline, so each is compared, and a difference is said first.
#' @noRd
audit_protocol <- function(protocol, extraction, screening = NULL, synthesis = NULL) {
  screened <- inherits(screening, "gr_screening") &&
    (length(screening$include) || length(screening$exclude))
  fields <- protocol$fields %||% extraction$fields
  if (is.null(protocol) && is.null(fields) && !screened) return(NULL)
  if (is.null(protocol)) {
    return(c("<h2>The protocol</h2>",
             "<p class='sub'>No protocol was given with the report. These are the criteria and",
             "the schema the run recorded using.</p>",
             if (screened) c(protocol_criteria("Include only if all of:", screening$include),
                             protocol_criteria("Exclude if any of:", screening$exclude)),
             protocol_schema(fields)))
  }
  drift <- protocol_drift(protocol, screening, extraction, synthesis)
  intro <- if (length(drift$differ)) {
    sprintf(paste0("<p class='flag'>This is not the protocol the run was made under. %s The ",
                   "decisions below were made against what each stage recorded, shown after ",
                   "the protocol, not against this.</p>"),
            esc(paste(drift$differ, collapse = " ")))
  } else if (length(drift$checked)) {
    # Before THOSE stages read anything: that much the match establishes.
    sprintf(paste0("<p class='sub'>Fixed before %s read any document: %s recorded exactly ",
                   "these. They are what the decisions below are checked against.</p>"),
            esc(and_words(drift$checked)), if (length(drift$checked) == 1L) "it" else "each")
  } else {
    paste0("<p class='sub'>Given with the report. No stage passed to it recorded the criteria ",
           "it ran under, so the report cannot confirm these are the ones the run used.</p>")
  }
  c("<h2>The protocol</h2>", intro,
    protocol_criteria("Include only if all of:", protocol$include),
    protocol_criteria("Exclude if any of:", protocol$exclude),
    # The extraction's own schema when the protocol has none: labelled as
    # that, since the protocol cannot have fixed a schema it does not carry.
    protocol_schema(fields, if (is.null(protocol$fields))
      "Extraction schema (as the extraction recorded it; the protocol has none)"),
    protocol_outline(protocol$outline),
    drift$shown)
}

#' A list of criteria under a label, or nothing when there are none.
#' @noRd
protocol_criteria <- function(label, v) {
  if (!length(v)) return(NULL)
  c(sprintf("<p><strong>%s</strong></p><ul>", esc(label)), sprintf("<li>%s</li>", esc(v)), "</ul>")
}

#' @noRd
protocol_schema <- function(fields, label = "Extraction schema") {
  if (is.null(fields)) return(NULL)
  part <- function(key, none) vapply(fields, function(f) as_chr1(f[[key]], none), character(1))
  shown <- data.frame(field = names(fields), type = part("type", NA_character_), stringsAsFactors = FALSE)
  # Only where a field has one: most schemas have none.
  scale <- part("scale", "")
  if (any(nzchar(scale))) shown$scale <- scale
  shown$description <- part("description", NA_character_)
  c(sprintf("<p><strong>%s</strong></p>", esc(label)),
    html_table(shown, caption = label %||% "Extraction schema", scope = TRUE))
}

#' @noRd
protocol_outline <- function(outline, label = "Write-up outline") {
  if (!length(outline)) return(NULL)
  c(sprintf("<p><strong>%s</strong></p>", esc(label)),
    html_table(data.frame(section = names(outline), `must cover` = unname(outline),
                          check.names = FALSE, stringsAsFactors = FALSE),
               caption = label, scope = TRUE))
}

#' Where a protocol and the stages run under it disagree.
#'
#' `checked` names the stages that recorded something to compare, `differ`
#' says in a sentence each how one departs from the protocol, and `shown` is
#' what that stage used, for the report. Criteria are compared as
#' sets, after the trimming criteria_vector() gives both: order carries no
#' meaning in a list of criteria, and neither does space around one.
#' @noRd
protocol_drift <- function(protocol, screening = NULL, extraction = NULL, synthesis = NULL) {
  checked <- character(0); differ <- character(0); shown <- character(0)
  # Labelled UTF-8 on both sides first: the entry points label what they are
  # given, and a protocol typed in a C locale may not be, so the same bytes
  # compared unequal and a faithful run was reported as drifting.
  same_set <- function(a, b) setequal(to_utf8(criteria_vector(a, "")), to_utf8(criteria_vector(b, "")))
  words <- function(q) gsub("[[:space:]]+", " ", trimws(to_utf8(as_chr1(q, ""))))
  same_q <- function(q) is.null(q) || identical(words(q), words(protocol$question))
  if (inherits(screening, "gr_screening")) {
    checked <- c(checked, "the screening")
    # The question is on the trace gr_read_many() made for the screening.
    sq <- if (inherits(screening$trace, "gr_trace"))
      screening$trace$meta[["question", exact = TRUE]]
    bad <- c(if (!same_q(sq)) "question",
             if (!same_set(protocol$include, screening$include)) "inclusion criteria",
             if (!same_set(protocol$exclude, screening$exclude)) "exclusion criteria")
    if (length(bad)) {
      differ <- c(differ, sprintf("The screening differs from it in its %s.", and_words(bad)))
      shown <- c(shown, "<h3>What the screening was run against</h3>",
                 if (!same_q(sq)) sprintf("<p><strong>Question.</strong> %s</p>", esc(sq)),
                 protocol_criteria("Include only if all of:", screening$include),
                 protocol_criteria("Exclude if any of:", screening$exclude),
                 if (!length(screening$include) && !length(screening$exclude))
                   "<p class='sub'>(no criteria recorded)</p>")
    }
  }
  if (inherits(extraction, "gr_extraction") && !is.null(protocol$fields) &&
      !is.null(extraction$fields)) {
    checked <- c(checked, "the extraction")
    if (!same_fields(protocol$fields, extraction$fields)) {
      differ <- c(differ, "The extraction differs from it in its schema.")
      shown <- c(shown, "<h3>The schema the extraction used</h3>",
                 protocol_schema(extraction$fields,
                                 "Extraction schema, as the extraction recorded it"))
    }
  }
  if (inherits(synthesis, "gr_synthesis")) {
    checked <- c(checked, "the write-up")
    wq <- synthesis$question
    wo <- synthesis$outline
    # Only an outline the protocol has: without one, the write-up's outline
    # came from somewhere else by design (gr_outline(), or the caller).
    moved <- length(protocol$outline) &&
      !(identical(unname(words_each(names(wo))), unname(words_each(names(protocol$outline)))) &&
          identical(unname(words_each(wo)), unname(words_each(protocol$outline))))
    bad <- c(if (!same_q(wq)) "question", if (moved) "outline")
    if (length(bad)) {
      differ <- c(differ, sprintf("The write-up differs from it in its %s.", and_words(bad)))
      shown <- c(shown, "<h3>What the write-up was made with</h3>",
                 if (!same_q(wq)) sprintf("<p><strong>Question.</strong> %s</p>", esc(wq)),
                 if (moved) protocol_outline(wo, "Outline, as the write-up recorded it"))
    }
  }
  list(checked = checked, differ = differ, shown = shown)
}

#' Two schemas define the same fields: names, types, descriptions, allowed
#' values and scales alike, in any order.
#' @noRd
same_fields <- function(a, b) {
  key <- function(f) {
    if (!length(f)) return(character(0))
    vapply(seq_along(f), function(i) {
      g <- f[[i]]
      paste(names(f)[i], as_chr1(g$type, ""), trimws(as_chr1(g$description, "")),
            paste(sort(as.character(g$values %||% character(0))), collapse = "\u001f"),
            as_chr1(g$scale, ""), sep = "\u001e")
    }, character(1))
  }
  ka <- key(a); kb <- key(b)
  length(ka) == length(kb) && setequal(ka, kb)
}

#' Each string with its space runs made one space and its ends trimmed.
#' @noRd
words_each <- function(x) gsub("[[:space:]]+", " ", trimws(as.character(x %||% character(0))))

#' "a", "a and b", "a, b and c".
#' @noRd
and_words <- function(x) {
  if (length(x) <= 1L) return(paste(x, collapse = ""))
  paste(paste(x[-length(x)], collapse = ", "), "and", x[length(x)])
}

#' @noRd
audit_flow <- function(screening, extraction, records = NULL, claims = NULL) {
  fl <- gr_flow(screening, extraction, records, claims)
  if (!nrow(fl)) return(NULL)
  c("<h2>What happened to every document</h2>",
    "<p class='sub'>Every source is accounted for at every stage it reached.</p>",
    html_table(fl, numeric_cols = "n", caption = "Documents at each stage", scope = TRUE))
}

#' Whether each file is the paper its record names, from the `identity`
#' column gr_read_many() adds when its sources carry a record set. One table
#' per stage that has the column; nothing for a run without records, or one
#' made before the check existed.
#' @noRd
audit_identity <- function(screening = NULL, extraction = NULL, answer = NULL) {
  stages <- list(screening = screening$summary, extraction = extraction$summary,
                 reading = if (inherits(answer, "gr_corpus")) answer$summary)
  stages <- Filter(function(s) is.data.frame(s) && !is.null(s[["identity"]]), stages)
  if (!length(stages)) return(NULL)
  per <- lapply(names(stages), function(nm) {
    s <- stages[[nm]]
    id <- as.logical(s$identity)
    wrong <- s[id %in% FALSE, intersect(c("document", "status"), names(s)), drop = FALSE]
    c(sprintf(paste0("<p><b>%s:</b> %d of %d document(s) name their record's title or DOI in ",
                     "their opening text, %s do not, %d could not be checked.</p>"),
              esc(nm), sum(id %in% TRUE), length(id),
              if (any(id %in% FALSE)) sprintf("<span class='flag'>%d</span>", sum(id %in% FALSE))
              else "0",
              sum(is.na(id))),
      if (nrow(wrong))
        html_table(wrong, scope = TRUE,
                   caption = sprintf("%s: documents that may not be the paper their record names",
                                     nm)))
  })
  c("<h2>Is each file the paper its record names?</h2>",
    paste0("<p class='sub'>The first 6,000 characters of each document's text are searched for ",
           "its record's DOI and title. A document that has neither may be another paper ",
           "matched to the record (by first author and year, say). It was read and kept, and the ",
           "counts above include it; check it by hand. A document could not be checked when it ",
           "had no text, was not read in this run, or its record has only a DOI the opening does ",
           "not print or a title too short to tell papers apart.</p>"),
    unlist(per, use.names = FALSE))
}

#' How many model calls the screening made, from its trace: draws, retries of
#' a reply that would not parse and documents restored from a store all make it
#' other than one a document.
#' @noRd
screening_calls_note <- function(screening) {
  tr <- screening[["trace", exact = TRUE]]
  n <- NROW(screening$table)
  draws <- screening[["sampling", exact = TRUE]]$samples %||% 1L
  if (!inherits(tr, "gr_trace")) {
    return(sprintf("%d document(s); the number of model calls was not recorded.", n))
  }
  sprintf("%s in this run for %d document(s)%s.", format_call_counts(tr), n,
          if (draws > 1L) sprintf(", %d draws each", draws) else "")
}

#' @noRd
audit_screening <- function(screening) {
  if (is.null(screening)) return(NULL)
  t <- screening$table
  # `criterion_valid` FALSE is a criterion the protocol does not list: an
  # exclusion on one was held back for a person, and the report showed the
  # criterion with nothing to say it was not the protocol's.
  # A decision a person made with gr_resolve() sits beside the screener's
  # reason and quote, so the row says who decided and what the screener said.
  keep <- c("document", "decision", "criterion", "criterion_valid", "reason", "quote",
            "verified", "error",
            intersect(c("screener_decision", "automatic_decision", "resolved_by",
                        "resolved_kind", "resolved_at", "resolved_reason"),
                      names(t)))
  c("<h2>Screening decisions</h2>",
    sprintf("<p class='sub'>%s%s</p>", screening_calls_note(screening),
            if (any(t$truncated, na.rm = TRUE))
              " Where a document did not fit one prompt the decision was made on its opening."
            else ""),
    html_table(t[, intersect(keep, names(t)), drop = FALSE],
               flag = list(decision = function(v) v %in% c("unclear", NA),
                           criterion_valid = function(v) !is.na(v) & !v,
                           verified = function(v) !is.na(v) & !v),
               caption = "The screening decision for each document", scope = TRUE))
}

#' @noRd
audit_extraction <- function(extraction) {
  if (is.null(extraction)) return(NULL)
  t <- extraction$table
  drop <- c("document_id", "duplicate_of", "conflicts")
  # The columns agreement_columns = TRUE adds say how a document agreed with
  # itself, not what it reported: a conflict is flagged, as n_unverified is,
  # and the sentence above the table says what the pair is.
  pairs <- agreement_pair_columns(names(t))
  conflict_cols <- pairs[endsWith(pairs, "_conflict")]
  flags <- list(n_unverified = function(v) !is.na(v) & v > 0,
                status = function(v) !v %in% c("ok", "restored", "duplicate"))
  for (cc in conflict_cols) flags[[cc]] <- function(v) !is.na(v) & as.logical(v)
  # A model's pick is advisory, so each one is flagged for a person to check.
  picks <- !is.null(t[["model_picks"]]) && any(!is.na(t[["model_picks"]]))
  if (picks) flags$model_picks <- function(v) !is.na(v)
  c("<h2>What was extracted</h2>",
    if (length(pairs)) paste0(
      "<p class='sub'>Each <code>_agreement</code> column is not a field: it gives how many ",
      "of the chunks that reported the field gave the value most of them gave, of all that ",
      "reported it, and the <code>_conflict</code> column beside it is TRUE when the chunks ",
      "disagreed.</p>"),
    if (picks) paste0(
      "<p class='sub'><strong>Values a model chose.</strong> <code>model_picks</code> names ",
      "the fields whose value a further call chose under <code>resolve = \"model\"</code>. ",
      "A model's pick is advisory: no validation against people's judgements backs it, so ",
      "check each one against its quote in the evidence below.</p>"),
    html_table(t[, setdiff(names(t), drop), drop = FALSE],
               numeric_cols = intersect(c("n_filled", "n_unverified"), names(t)),
               flag = flags, caption = "The values extracted from each document", scope = TRUE),
    if (any(!is.na(t$conflicts))) c(
      "<p class='sub'><strong>Documents that contradicted themselves.</strong> The field is named;",
      paste0("The value kept is the earlier one under <code>resolve = \"first\"</code> (the ",
             "default), the one most chunks gave under <code>resolve = \"vote\"</code> (the ",
             "earlier of a tie), and the one a further call chose under ",
             "<code>resolve = \"model\"</code> (an advisory pick, named in ",
             "<code>model_picks</code>), or the earlier one when that call did not settle it.</p>"),
      html_table(t[!is.na(t$conflicts), c("document", "conflicts"), drop = FALSE],
                 caption = "Documents whose chunks gave different values", scope = TRUE)))
}

#' @noRd
audit_evidence <- function(extraction) {
  ev <- extraction$evidence
  if (!is.data.frame(ev) || !nrow(ev)) return(NULL)
  # A duplicate's rows are its first copy's, repeated under its name: counted,
  # they doubled that copy's spans and its unverified ones, and the tally no
  # longer matched the flow's. Left out, and said so.
  t <- extraction$table
  copies <- if (is.data.frame(t) && !is.null(t[["document"]]) && !is.null(t[["duplicate_of"]]))
    as.character(t[["document"]][!is.na(t[["duplicate_of"]])]) else character(0)
  repeated <- if (is.null(ev[["document"]])) rep(FALSE, nrow(ev))
              else as.character(ev[["document"]]) %in% copies
  n_repeated <- sum(repeated)
  ev <- ev[!repeated, , drop = FALSE]
  if (!nrow(ev)) return(NULL)
  keep <- intersect(c("document", "field", "page", "section", "quote", "verified", "match"),
                    names(ev))
  unver <- !isTRUE_vec(ev$verified)
  # `verified` asks two things of a quote: that it is in the chunk cited, and
  # that it states the value. A sentence that is there word for word
  # (match = 1) and does not state it was reported as not found.
  there <- sum(unver & cited_verbatim(ev))
  gone <- sum(unver) - there
  c("<h2>Where every value came from</h2>",
    sprintf("<p class='sub'>%d span(s); %s%s</p>", nrow(ev),
            if (gone || there) sprintf("<span class='flag'>%s</span>.", paste(c(
              if (gone) sprintf("%d could not be found in the chunk cited", gone),
              if (there) sprintf(paste0("%d found in the chunk cited but not stating the value ",
                                        "cited in any form the check reads"), there)),
              collapse = "; "))
            else "<span class='ok'>every one was found in the chunk cited</span>.",
            if (n_repeated) sprintf(paste0(" %d more for duplicate documents are left out: they ",
                                           "repeat the spans of the copy each duplicates."),
                                    n_repeated)
            else ""),
    html_table(ev[, keep, drop = FALSE],
               numeric_cols = intersect(c("page", "match"), keep),
               flag = list(verified = function(v) !isTRUE_vec(v)),
               caption = "Each extracted value and the quote it came from", scope = TRUE))
}

#' Which evidence rows quote their chunk word for word (`match` 1) for the
#' value of a field.
#'
#' `verified` asks more of a quote cited for a field: that it state the value
#' (quote_backs_value()), so such a row can be `verified = FALSE` and still be
#' in the chunk. gr_verify_evidence() draws the same line. FALSE where `match`
#' or `field` is absent or NA. `[[`, not `$`: `$` on a data frame
#' partial-matches.
#' @noRd
cited_verbatim <- function(ev) {
  n <- nrow(ev)
  m <- if (is.null(ev[["match"]])) rep(NA_real_, n) else suppressWarnings(as.numeric(ev[["match"]]))
  f <- if (is.null(ev[["field"]])) rep(NA_character_, n) else as.character(ev[["field"]])
  !is.na(m) & m >= 1 & !is.na(f) & nzchar(f)
}

#' The claims, the studies behind them, and where each one ended up.
#'
#' This is the link that makes the layer defensible rather than merely present.
#' Without it a reader can walk a sentence back to a study and a study back to a
#' quote, but not the claim the sentence is making back to the studies that were
#' supposed to support it. That is the step where a synthesis is either right
#' or invented.
#' @noRd
audit_claims <- function(synthesis, claims = NULL) {
  cm <- claims %||% synthesis$claims
  if (!inherits(cm, "gr_claims")) return(NULL)
  lost <- cm$lost
  # The studies whose claims batch came back with nothing, counted against the
  # corpus: "over 90 studies" of a table drawn from 30 of them flattered the run.
  lost_note <- if (length(lost)) sprintf(paste0(
    "<p class='flag'>%d of the %d studies contributed nothing: their claims batch was cut off ",
    "at the reply limit, failed or was not sent, so no claim, and no part of the review ",
    "written from these claims, rests on them (study %s).</p>"),
    length(lost), nrow(cm$studies),
    paste(c(utils::head(lost, 20L), if (length(lost) > 20L) "..."), collapse = ", "))
  # Claims drawn in several batches and never reconciled: the table read as
  # one list of distinct findings, and the counts below as counts of them.
  unmerged_note <- if (isTRUE(cm$unmerged)) paste0(
    "<p class='flag'>The claims from different batches of studies were not reconciled: the ",
    "reconcile pass could not run, so one finding may appear below as more than one claim, ",
    "each resting on fewer studies than the finding does, and the counts of claims, of ",
    "contested claims and of claims on one study may count it more than once.</p>")
  if (!nrow(cm$claims)) {
    if (!length(lost)) return(NULL)
    return(c("<h2>What the review claims, and what each claim rests on</h2>",
             "<p class='flag'>No claims were drawn.</p>", lost_note))
  }
  # Which section each claim was given to. gr_synthesise() rebuilds the outline
  # with setNames(), which drops the "claims" attribute gr_outline() put on it,
  # so read from there alone the column was empty for every claim. A column
  # that is always empty says the claims went nowhere; left out instead, with
  # a line saying the assignment was not recorded.
  sec <- synthesis[["claim_sections", exact = TRUE]] %||% attr(synthesis$outline, "claims")
  sec_ok <- is.data.frame(sec) && all(c("section", "claim_id") %in% names(sec))
  tab <- cm$claims[, intersect(c("claim_id", "claim", "kind", "moderator", "scope",
                                 "n_support", "n_contradict", "sign_p"), names(cm$claims)),
                   drop = FALSE]
  if (!is.null(tab$sign_p)) tab$sign_p <- format_sign_p(tab$sign_p)
  low <- cm$claims$low_power %||% logical(0)
  if (sec_ok) tab$section <- as.character(sec$section)[match(tab$claim_id, sec$claim_id)]
  sup <- cm$support
  docs <- study_documents(cm$studies) %||% rep(NA_character_, NROW(cm$studies))
  docs <- docs[match(sup$study, cm$studies$study)]
  detail <- data.frame(claim_id = sup$claim_id, study = sup$study, role = sup$role,
                       document = docs, stringsAsFactors = FALSE)
  contested <- sum(tab$n_contradict > 0L)
  open <- sum(tab$n_contradict > 0L & is.na(tab$moderator))
  lone <- sum(tab$n_support == 1L)
  c("<h2>What the review claims, and what each claim rests on</h2>",
    sprintf(paste0("<p class='sub'>%d claim(s) over %s study/studies. %d contested, %s. ",
                   "%d resting on a single study.</p>"),
            nrow(tab),
            if (length(lost)) sprintf("%d of %d", nrow(cm$studies) - length(lost), nrow(cm$studies))
            else nrow(cm$studies),
            contested,
            if (open) sprintf("<span class='flag'>%d of those with nothing in the table to explain the disagreement</span>", open)
            else "<span class='ok'>each with a distinguishing field named</span>",
            lone),
    if (any(isTRUE_vec(low)))
      sprintf(paste0("<p class='sub'>sign_p is the exact sign test of each claim's direction ",
                     "tally. %d claim(s) rest on 5 studies or fewer, where no tally can reach ",
                     "p &lt; 0.05: read those as counts of directions, not as evidence of an ",
                     "effect.</p>"),
              sum(isTRUE_vec(low))),
    lost_note,
    unmerged_note,
    if (!is.null(synthesis) && !sec_ok)
      paste0("<p class='sub'>Which section each claim was given to was not recorded with this ",
             "synthesis, so it is not shown.</p>"),
    html_table(tab, numeric_cols = c("claim_id", "n_support", "n_contradict"),
               flag = list(n_support = function(v) suppressWarnings(as.numeric(v)) <= 1,
                           # A claim the outline gave to no section was not written up.
                           section = function(v) is.na(v)),
               caption = "Each claim and the studies behind it", scope = TRUE),
    "<h3>Every claim, study by study</h3>",
    html_table(detail, numeric_cols = c("claim_id", "study"),
               flag = list(role = function(v) v == "contradicts"),
               caption = "Each claim, study by study", scope = TRUE),
    audit_moderators(cm),
    audit_unverified(cm),
    if (nrow(cm$dropped))
      c("<h3>Removed or cleared in verification</h3>",
        sprintf(paste0("<p class='sub'>A claims table that looks thin has to be tellable from a ",
                       "literature that is, so what verification removed is printed too. Only a ",
                       "row whose reason is that no supporting study was left removed a claim; ",
                       "the others took a study number or a moderator off a claim that was ",
                       "kept.</p>")),
        html_table(cm$dropped, caption = "What verification removed", scope = TRUE)))
}

#' The moderators the claims name, tested (moderator_tests()), and the ICEMAN
#' items a person should assess them against. NULL when no claim names one,
#' or for a claims table made before the test.
#' @noRd
audit_moderators <- function(cm) {
  mt <- cm$moderators %||% NULL
  if (!NROW(mt)) return(NULL)
  show <- mt
  for (col in c("fisher_p", "min_p", "holm_p")) show[[col]] <- format_sign_p(show[[col]])
  # A claim nothing contradicts may name a field too, which separates nothing.
  split <- isTRUE_vec(mt$n_contradict > 0L)
  c("<h3>Moderators</h3>",
    sprintf(paste0("<p class='sub'>%d claim(s) name a field that separates the supporting from ",
                   "the contradicting studies; %d of those fields were declared in advance. ",
                   "fisher_p is Fisher's exact test of the split, two-sided, and min_p the ",
                   "smallest p a split with those numbers of studies can give; holm_p adjusts ",
                   "the declared ones for their number. A moderator not declared, or splitting ",
                   "one study from one, is exploratory. These compare directions between ",
                   "studies; they are not tests of an interaction on effect sizes.%s</p>"),
            sum(split), sum(isTRUE_vec(mt$declared) & split),
            if (all(split)) "" else
              sprintf(paste0(" %d more name(s) a field although no study contradicts the claim, ",
                             "so there is nothing for it to separate."), sum(!split))),
    html_table(show, numeric_cols = c("claim_id", "n_support", "n_contradict"),
               flag = list(exploratory = function(v) v %in% c("TRUE", TRUE)),
               caption = "The moderators the claims name", scope = TRUE),
    paste0("<p class='sub'>Assess each moderator you rely on against these ICEMAN items ",
           "for effect modification. harnessr scores none of them; the last column says ",
           "what it reports that bears on each.</p>"),
    html_table(.gr_iceman_items, caption = "ICEMAN items for judging a moderator", scope = TRUE))
}

#' The extracted values whose quotes did not verify, as the claims stage
#' listed them: left out of its prompt, or shown marked. `%||%` for a claims
#' table made before the field existed.
#' @noRd
audit_unverified <- function(cm) {
  un <- cm$unverified %||% NULL
  if (!NROW(un)) return(NULL)
  c("<h3>Values whose quotes did not verify</h3>",
    sprintf(paste0("<p class='sub'>%d extracted value(s) came with no quote, or a quote that ",
                   "does not state them in the document. %s</p>"),
            nrow(un),
            if (all(isTRUE_vec(un$shown)))
              "They were shown to the claims model, each marked unverified."
            else "They were left out of the claims prompt, so no claim rests on them."),
    html_table(un[, intersect(c("study", "document", "field", "value", "quote", "shown"),
                              names(un)), drop = FALSE],
               numeric_cols = "study", caption = "Extracted values whose quotes did not verify",
               scope = TRUE))
}

#' The sentences of the published text that cite no verified record, from
#' `$sentences` (sentence_links()). NULL for a synthesis made before it.
#' @noRd
audit_sentences <- function(synthesis) {
  sl <- synthesis[["sentences", exact = TRUE]]
  if (!is.data.frame(sl) || !nrow(sl)) return(NULL)
  # Bold text that may be a heading is shown, and counted apart.
  bold <- sl$flag %in% .gr_emphasis_flag
  bad <- sl[!is.na(sl$flag), , drop = FALSE]
  n_bad <- nrow(bad) - sum(bold)
  c("<h3>Sentences and the records they rest on</h3>",
    sprintf(paste0("<p class='sub'>Each sentence of the text as published was linked to the ",
                   "studies it cites that are verified records: studies with at least one value ",
                   "whose quote verified. %d of %d sentence(s) are linked.%s</p>"),
            sum(isTRUE_vec(sl$linked)), nrow(sl),
            if (anyNA(sl$linked)) " For the rest, the table could not say which records are verified."
            else ""),
    if (n_bad)
      sprintf(paste0("<p class='flag'>%d sentence(s) cite no study, or only studies with no ",
                     "verified value. Nothing is marked partial for this; read them before ",
                     "relying on them.</p>"), n_bad),
    if (any(bold))
      sprintf(paste0("<p class='sub'>%d sentence(s) in bold or italics cite no study. Each may be a ",
                     "heading or a claim, which the check cannot tell.</p>"), sum(bold)),
    if (nrow(bad))
      html_table(bad[, c("section", "sentence", "studies", "flag"), drop = FALSE],
                 caption = "Sentences with no verified study behind them", scope = TRUE))
}

#' The studies the published text cites nowhere (`$uncited`), and whether
#' each was shown to a section. A count, not a quota. NULL for a synthesis
#' made before the field.
#' @noRd
audit_uncited <- function(synthesis) {
  un <- synthesis[["uncited", exact = TRUE]]
  if (!is.data.frame(un)) return(NULL)
  n <- nrow(synthesis$studies)
  if (!nrow(un)) {
    return(c("<h3>Studies the text does not cite</h3>",
             sprintf("<p class='ok'>The text cites every one of the %d studies.</p>", n)))
  }
  c("<h3>Studies the text does not cite</h3>",
    sprintf(paste0("<p class='sub'>%d of the %d studies are cited nowhere in the text as ",
                   "published; %d of them were shown to a section. This is a count, not a ",
                   "quota: a review need not cite every study, but one it was shown and passed ",
                   "over is worth a look.</p>"), nrow(un), n, sum(isTRUE_vec(un$shown))),
    html_table(un[, intersect(c("study", "document", "shown"), names(un)), drop = FALSE],
               numeric_cols = "study", caption = "Studies the published text cites nowhere",
               scope = TRUE))
}

#' How many citations in the write-up point at a row that does not exist, said
#' before the results. NULL when there are none, or when the synthesis was
#' saved without the count. The count is of the sections as drafted, which is
#' not the published text when a revision was kept.
#' @noRd
audit_unknown_rows <- function(synthesis) {
  n <- synthesis$sections[["n_unknown"]]
  n <- n[!is.na(n) & n > 0L]
  if (!length(n)) return(NULL)
  sprintf(paste0("<p class='flag'>%d citation(s) in %d section(s) of the write-up point at a row ",
                 "that does not exist. They are counted in the sections as first drafted; each ",
                 "section under \"What was written\" says its own.</p>"), as.integer(sum(n)), length(n))
}

#' Sentences that cite a study contradicting the claim they state, without a
#' hedge (`$contradictions`). NULL when there are none.
#' @noRd
audit_contradictions <- function(synthesis) {
  cf <- synthesis[["contradictions", exact = TRUE]]
  if (!is.data.frame(cf) || !nrow(cf)) return(NULL)
  c("<h3>Citations of a contradicting study, unhedged</h3>",
    sprintf(paste0("<p class='flag'>%d sentence(s) state a claim and cite a study that ",
                   "contradicts it, with no hedge and no word of contrast. Found by counting ",
                   "words, with no model: read each one.</p>"), length(unique(cf$sentence))),
    html_table(cf, numeric_cols = c("claim_id", "study"),
               caption = "Unhedged citations of a contradicting study", scope = TRUE))
}

#' What was written, and what each part of it rests on.
#'
#' The sections and their citation tables are the draft. A kept revision pass
#' (`coherence`) can merge, rename or cut sections and move a citation from one
#' to another while citing the same studies overall, and `$text` is then the
#' revision, not the sections. Shown as "what was written", the draft put
#' headings, text and citation placements in front of a reader that the
#' published review does not have. With a kept pass the published text
#' therefore comes first, with the studies each of its headings cites, and the draft
#' follows under its own heading with the checks that ran on it.
#' @noRd
audit_synthesis <- function(synthesis) {
  if (is.null(synthesis)) return(NULL)
  s <- synthesis$sections
  cites <- synthesis$citations
  rep_df <- synthesis$coherence
  revised <- is.data.frame(rep_df) && nrow(rep_df) && any(isTRUE_vec(rep_df$kept))
  history <- synthesis[["repair_history", exact = TRUE]]
  revised <- revised || length(history) > 0L
  lvl <- if (revised) "h4" else "h3"
  col <- function(nm, i) if (is.null(s[[nm]])) NA else s[[nm]][i]
  per <- function(i) {
    ci <- if (is.null(cites)) NULL else cites[cites$section == s$section[i], , drop = FALSE]
    blank <- !nzchar(trimws(as_chr1(s$text[i], "")))
    # Each flag below is one of the reasons synth_section() marks a section
    # partial, so a section marked partial with none of them in `fl` is
    # partial for a reason not recorded apart, and is flagged for that below.
    fl <- c(
      if (isTRUE(col("n_unknown", i) > 0L))
        sprintf("<p class='flag'>%d citation(s) point at a row that does not exist.</p>",
                s$n_unknown[i]),
      # A real row the section was never shown: the model cannot have read it
      # there, so the citation is as unsupported as one to no row at all. The
      # section is already partial for it; without this the report said nothing.
      if (isTRUE(s$n_unsupplied[i] > 0L))
        sprintf("<p class='flag'>%d citation(s) point at a study this section was not given.</p>",
                s$n_unsupplied[i]),
      # A bracket the citation check could not read names studies nobody checked.
      if (isTRUE(s$n_unparsed[i] > 0L))
        sprintf(paste0("<p class='flag'>%d citation(s) could not be read, so the studies they ",
                       "name were not checked.</p>"), s$n_unparsed[i]),
      if (isTRUE(s$n_truncated[i] > 0L))
        sprintf(paste0("<p class='flag'>%d response(s) for this section were cut off at the ",
                       "output cap or ended early by the provider, so the section may be incomplete.</p>"), s$n_truncated[i]),
      # An empty section is partial too, and "cites nothing" did not say why.
      if (blank)
        paste0("<p class='flag'>This section is empty: no usable reply came back for it, or ",
               "the run reached its call or cost ceiling before it.</p>"),
      if (isTRUE(col("claims_missed", i) > 0L))
        sprintf(paste0("<p class='flag'>%d of the %d claim(s) this section was given were not ",
                       "written up.</p>"), s$claims_missed[i], s$n_claims[i]),
      # The batch counts; 0 for a synthesis saved before they were kept.
      if (isTRUE(s$lost_batches[i] > 0L))
        sprintf(paste0("<p class='flag'>%d batch(es) of studies failed, so the studies in them ",
                       "are not in this section.</p>"), as.integer(s$lost_batches[i])),
      if (isTRUE(s$capped_batches[i] > 0L))
        sprintf(paste0("<p class='flag'>%d batch(es) of studies were not sent: the run reached ",
                       "its call or cost ceiling, so the studies in them are not in this ",
                       "section.</p>"), as.integer(s$capped_batches[i])),
      if (isTRUE(col("merge_failed", i)))
        paste0("<p class='flag'>The batches of studies were drafted but not merged, so this ",
               "section is those drafts joined end to end rather than one account.</p>"))
    # sections$partial also counts a batch of studies that failed or was never
    # sent, and a merge that failed, which a synthesis made before those were
    # recorded does not break out. Read alone, the flags above passed such a
    # section as clean while the run had warned that studies were missing.
    if (isTRUE(col("partial", i)) && !length(fl)) {
      fl <- paste0("<p class='flag'>This section is marked partial: a batch of the studies it ",
                   "was written from failed or was not sent, or the batches could not be merged, ",
                   "so studies may be missing from it. The warnings the run raised say which.</p>")
    }
    # Apart from `fl`: a figure no row states does not make a section partial,
    # and in `fl` it would have stood in for the reason a partial section has.
    unbacked <- if (isTRUE(s$n_unbacked[i] > 0L))
      sprintf(paste0("<p class='flag'>%d figure(s) in this section are not in the rows their ",
                     "sentence cites; they are listed under \"Figures checked against the ",
                     "rows\".</p>"), as.integer(s$n_unbacked[i]))
    c(sprintf("<%s>%s</%s>", lvl, esc(s$section[i]), lvl),
      sprintf("<p class='sub'>Must cover: %s</p>", esc(s$brief[i])),
      if (!blank) sprintf("<blockquote>%s</blockquote>", esc(s$text[i])),
      fl,
      unbacked,
      if (!blank && isTRUE(col("n_cited", i) == 0L))
        "<p class='flag'>This section cites nothing.</p>",
      if (!is.null(ci) && nrow(ci))
        html_table(ci[, intersect(c("study", "document"), names(ci)), drop = FALSE],
                   numeric_cols = "study",
                   caption = sprintf("Studies cited in %s", s$section[i]), scope = TRUE))
  }
  lost <- synthesis$claims$lost
  # Honest citations the revision left as markers; see gr_synthesise(). print()
  # and the gr_synth_unrendered warning say so, and the report did not.
  unrendered <- synthesis$unrendered
  drafts <- unlist(lapply(seq_len(nrow(s)), per), use.names = FALSE)
  # The sections below are one of several groupings gr_outline() proposed, and
  # which one is a choice the reader should be able to see was made. `[[`
  # exact, and data-frame-checked, for a synthesis made before the field.
  alt <- synthesis[["outline_alternative", exact = TRUE]]
  alt_note <- if (is.data.frame(alt) && nrow(alt)) {
    j <- as.integer(alt$alternative[1])
    sprintf(paste0("<p class='sub'>The sections follow outline %d of the %d gr_outline() was ",
                   "asked for, of which %d came back distinct.%s The outlines were compared by ",
                   "counting, and which one to write from was %s.</p>"),
            j, as.integer(alt$of[1]), as.integer(alt$distinct[1]),
            if (isTRUE(j > 1L))
              sprintf(paste0(" It groups the claims differently from the first proposal for %s ",
                             "of the pairs of claims."),
                      sprintf("%.0f%%", 100 * as.numeric(alt$distance[1])))
            else "",
            {
              by <- attr(synthesis, "settings", exact = TRUE)$outline_chosen_by
              if (grepl("^the (rule|model) ", as_chr1(by, ""))) paste("chosen by", esc(by))
              else "the author's choice"
            })
  }
  c(if (revised) "<h2>What was written, and what it rests on</h2>"
    else "<h2>What was written, and what each section rests on</h2>",
    alt_note,
    # Every section can be complete against claims that are not: claims drawn
    # from a third of the corpus give a review of a third of the corpus.
    if (length(lost))
      sprintf(paste0("<p class='flag'>Written from claims that %d of the %d studies contributed ",
                     "nothing to: their claims batch was cut off, failed or was not sent.</p>"),
              length(lost), nrow(synthesis$studies)),
    if (length(unrendered))
      sprintf(paste0("<p class='flag'>%s %s %s cited honestly but left as a [study N] marker ",
                     "in the revised text: the revision made that citation impossible to tell ",
                     "from one a section made without being given the study.</p>"),
              if (length(unrendered) == 1L) "Study" else "Studies",
              esc(and_words(as.character(unrendered))),
              if (length(unrendered) == 1L) "is" else "are"),
    if (revised) c(synthesis_published(synthesis),
                   if (length(history)) NULL else "<h3>Draft before revision</h3>",
                   paste0("<p class='sub'>The sections as first written, each with the checks ",
                          "that ran on it. The revision above was made from these.</p>"))
    else if (is.data.frame(rep_df) && nrow(rep_df))
      paste0("<p class='sub'>Revision passes ran and none was kept, so the sections below are ",
             "the text as published.</p>"),
    if (length(history)) audit_repairs(history),
    if (length(history)) "<h3>Original draft</h3>",
    drafts,
    if (is.data.frame(rep_df) && nrow(rep_df)) c(
      "<h3>Revision passes</h3>",
      # The word counts too: a kept pass that halved the review is no fault
      # any check refuses, and the reader is the one left to see it.
      html_table(rep_df[, intersect(c("pass", "ran", "kept", "words_before", "words_after",
                                      "reason"), names(rep_df)), drop = FALSE],
                 numeric_cols = c("words_before", "words_after"),
                 caption = "Revision passes", scope = TRUE)),
    audit_figures(synthesis, revised),
    audit_sentences(synthesis),
    audit_contradictions(synthesis),
    audit_uncited(synthesis),
    if (isTRUE(synthesis$skipped > 0L))
      sprintf(paste0("<p class='sub'>%d row(s) were left out of the write-up: a duplicate, a ",
                     "document that could not be read in full, or one with nothing ",
                     "extracted.</p>"),
              synthesis$skipped))
}

# Each repair entry carries its own request costs, including a failed reply.
audit_repairs <- function(history) {
  c("<h3>Editorial repair</h3>", unlist(lapply(history, function(entry) {
    c(sprintf("<p>Mode %s. Flagged sentences before and after: %d and %d.</p>",
              esc(entry$mode), entry$flagged_before, entry$flagged_after),
      if (!is.null(entry$problem)) sprintf("<p class='flag'>%s</p>", esc(entry$problem)),
      if (!is.na(entry$effort)) sprintf("<p>Reasoning effort: %s</p>", esc(entry$effort)),
      if (nrow(entry$changes)) html_table(entry$changes, caption = "Proposed edits", scope = TRUE),
      if (nrow(entry$cost)) html_table(entry$cost, caption = "Repair requests", scope = TRUE))
  }), use.names = FALSE))
}

#' The published text of a synthesis whose revision was kept, and the studies
#' each of its headings cites, found again in the text the citation check
#' reads (`text_marked`), since no section's own table describes it.
#' @noRd
synthesis_published <- function(synthesis) {
  marked <- as_chr1(synthesis$text_marked, "")
  lines <- strsplit(marked, "\n", fixed = TRUE)[[1]]
  is_head <- grepl("^#{1,6}[[:space:]]", lines)
  group <- cumsum(is_head)
  heads <- c("(before the first heading)", trimws(sub("^#{1,6}[[:space:]]+", "", lines[is_head])))
  studies <- synthesis$studies
  rows <- lapply(sort(unique(group)), function(g) {
    ids <- cited_ids(paste(lines[group == g], collapse = "\n"), "study")
    if (!length(ids)) return(NULL)
    data.frame(heading = heads[g + 1L], study = ids,
               document = if (is.null(study_documents(studies))) NA_character_
                          else as.character(study_documents(studies))[match(ids, studies$study)],
               stringsAsFactors = FALSE)
  })
  tab <- do.call(rbind, rows)
  unknown <- if (is.null(tab)) 0L else sum(!tab$study %in% studies$study)
  c(if (length(synthesis[["repair_history", exact = TRUE]])) "<p>Current text after review</p>"
    else paste0("<p class='sub'>A revision pass was kept, so this is the text as published: the ",
           "draft below after revision. Its headings, and where each citation sits, are the ",
           "revision's.</p>"),
    sprintf("<blockquote class='passage'>%s</blockquote>", esc(as_chr1(synthesis$text, marked))),
    if (unknown)
      sprintf(paste0("<p class='flag'>%d citation(s) in the published text point at a row that ",
                     "does not exist.</p>"), unknown),
    if (is.null(tab)) "<p class='flag'>The published text cites nothing.</p>"
    else c("<p class='sub'>The studies each heading of the published text cites.</p>",
           html_table(tab, numeric_cols = "study",
                      flag = list(document = function(v) is.na(v)),
                      caption = "The studies each heading cites", scope = TRUE)))
}

#' The figures check of a synthesis (see synth_figures()): what the published
#' text's figures were found in, and every figure, draft or revision, found in
#' nothing its sentence was written from.
#'
#' The citation tables above show which rows a sentence rests on and say
#' nothing of what it says they found, so a review quoting 0.61 from a row of
#' 0.41 read as fully sourced here. `revised` is whether a revision was kept,
#' and so whether the published text is the "final" stage or the draft.
#' @noRd
audit_figures <- function(synthesis, revised = FALSE) {
  fig <- synthesis$figures
  # A synthesis made before the check has no `$figures`; nothing ran to report.
  if (!is.data.frame(fig)) return(NULL)
  # The text the check read as published, as it recorded it: a kept pass that
  # gave the draft back unchanged left no revision to check, and inferring it
  # from `revised` reported 0 figures checked.
  stage <- attr(fig, "published", exact = TRUE) %||% (if (isTRUE(revised)) "final" else "draft")
  pub <- fig[fig$stage == stage, , drop = FALSE]
  bad <- fig[!isTRUE_vec(fig$backed), , drop = FALSE]
  found <- if (nrow(pub) && any(isTRUE_vec(pub$backed)))
    as.data.frame(table(`found in` = pub$basis[isTRUE_vec(pub$backed)]),
                  responseName = "figures", stringsAsFactors = FALSE)
  c("<h3>Figures checked against the rows</h3>",
    sprintf(paste0("<p class='sub'>Every number in a sentence of the %s was looked for in the ",
                   "rows that sentence cites, as the writer was shown them (a sentence citing ",
                   "nothing: every row its section was shown, where a figure counts only if its ",
                   "chance of matching by coincidence is below 0.05 or the sentence names the ",
                   "field it matched), and in the question, the section's brief and, with ",
                   "claims, the claims behind those rows. %d figure(s) were checked%s. Found ",
                   "means copied, not right: a figure the row carries can still be the wrong ",
                   "one for the sentence. The check is diagnostic only: it marks nothing ",
                   "partial.</p>"),
            if (stage == "final") "published text" else "text", nrow(pub),
            if (!is.null(pub$field) && any(!is.na(pub$field)))
              sprintf(", %d of them linked to the field they report", sum(!is.na(pub$field)))
            else ""),
    if (!is.null(found))
      html_table(found, numeric_cols = "figures", caption = "Where the checked figures were found",
                 scope = TRUE),
    if (nrow(bad)) c(
      paste0("<p class='flag'>These figures are in nothing the sentence was written from. ",
             "Each is arithmetic the sentence does not show, or the writer's invention. The ",
             "sections are not marked partial for them: that is about citations.</p>"),
      html_table(figure_rows_shown(bad[, intersect(c("stage", "section", "number", "studies",
                                                     "pool", "chance", "sentence"),
                                                   names(bad)), drop = FALSE]),
                 numeric_cols = "pool", scope = TRUE,
                 caption = "Figures in nothing the sentence was written from"))
    else if (nrow(fig)) "<p class='ok'>Every figure was found in what its sentence was written from.</p>")
}

#' A figures table with `chance` as text, to two significant digits.
#' @noRd
figure_rows_shown <- function(x) {
  if (!is.null(x$chance)) {
    x$chance <- ifelse(is.na(x$chance), NA_character_,
                       formatC(signif(x$chance, 2), format = "g", decimal.mark = "."))
  }
  x
}

#' @noRd
audit_cost <- function(screening = NULL, extraction = NULL, synthesis = NULL, reading = NULL,
                       claims = NULL) {
  # One answer's own run (answer_trace()), as its summary and request table
  # count it: from a trace shared across runs, the row was every run's.
  if (inherits(reading, "gr_answer")) reading <- list(trace = answer_trace(reading))
  # Named for the reader, not after the class. "gr_screening" is what the object
  # is called in the code and means nothing to the person the report is for.
  stages <- list(screening = screening, extraction = extraction,
                 claims = claims_cost_stage(claims, synthesis$outline_trace),
                 synthesis = synthesis, answer = reading)
  traces <- Filter(function(x) inherits(x$trace, "gr_trace"), stages)
  if (!length(traces)) return(NULL)
  rows <- lapply(names(traces), function(nm) {
    x <- traces[[nm]]
    cost <- hr_trace_cost(x$trace)
    data.frame(stage = nm, calls = as.integer(x$trace$calls),
               cached = as.integer(x$trace$cached %||% 0L),
               tokens_in = doc_token_count(x$trace$tokens_in),
               tokens_out = doc_token_count(x$trace$tokens_out),
               usd = if (nrow(cost)) sum(cost$usd) else 0,
               prices = audit_prices_text(cost),
               stringsAsFactors = FALSE)
  })
  tab <- do.call(rbind, rows)
  # Where the prices came from, last, after any effort column.
  tab <- tab[c(setdiff(names(tab), "prices"), "prices")]
  # What reasoning effort each stage's requests carried, beside what the stage
  # cost, since that is the cost it changes. Only when some request carried
  # one, so a report on a run without the setting is the report it was.
  effort <- vapply(traces, function(x) trace_effort_text(x$trace), character(1))
  if (any(!is.na(effort))) tab$effort <- ifelse(is.na(effort), "none", unname(effort))
  c("<h2>What the run cost</h2>",
    if ("claims" %in% names(traces))
      paste0("<p class='sub'>The claims row is the calls gr_claims() made and, when the ",
             "write-up's outline came from gr_outline(), those it made.</p>"),
    "<p class='sub'>Only requests that were sent are counted. A reply served from a cache",
    "cost nothing, however large its prompt. A model with no price set makes its stage's",
    "cost unknown, shown as a dash, never as 0.</p>",
    html_table(tab, numeric_cols = c("calls", "cached", "tokens_in", "tokens_out", "usd"),
               caption = "What each stage cost", scope = TRUE),
    audit_unenforced(traces))
}

#' The dollar limits that could not act, stage by stage, or NULL for none: a
#' ceiling a stage recorded as not enforced (gr_read_many()), and a run's
#' max_cost_usd when a model it asked has no price.
#' @noRd
audit_unenforced <- function(traces) {
  one <- function(tr) {
    said <- unlist(lapply(tr$steps, function(s) {
      if (identical(s$label, "event.cap") && identical(s$detail$value, "not enforced")) s$detail$limit
    }))
    lim <- tr[["governor"]]$max_cost_usd
    cost <- hr_trace_cost(tr)
    blind <- is.numeric(lim) && length(lim) == 1L && is.finite(lim) && nrow(cost) && anyNA(cost$usd)
    unique(c(said, if (blind) "max_cost_usd"))
  }
  off <- Filter(length, lapply(traces, function(x) one(x$trace)))
  if (!length(off)) return(NULL)
  sprintf(paste0("<p class='flag'>A dollar limit was set and could not act, because a model has no ",
                 "registered price: %s. The run was not held to it.</p>"),
          esc(paste(sprintf("%s (%s)", vapply(off, paste, "", collapse = ", "), names(off)),
                    collapse = "; ")))
}

#' The prices column of the cost table: the month of the prices behind a
#' stage's cost, and each model with no price, named with the function that
#' sets one. Empty for a stage that paid for nothing.
#' @noRd
audit_prices_text <- function(cost) {
  if (!nrow(cost)) return("")
  months <- sort(unique(cost$as_of[cost$priced %in% TRUE & !is.na(cost$as_of)]))
  missing <- cost$model[!(cost$priced %in% TRUE) & is.na(cost$usd)]
  paste(c(if (length(months) == 1L) sprintf("as of %s", months)
          else if (length(months)) sprintf("as of %s to %s", months[1], months[length(months)]),
          if (length(missing)) sprintf(paste0("no price set for %s (set one with ",
                                              "hr_register_model() or hr_load_models())"),
                                       paste(missing, collapse = ", "))),
        collapse = "; ")
}

#' The claims stage of the cost table, as a stage audit_cost() can read: the
#' requests gr_claims() and gr_outline() made, or NULL when there are none.
#'
#' Each records on a trace of its own: `claims$trace`, and the outline's,
#' which gr_synthesise() keeps as `$outline_trace`. Steps are still picked out
#' by label, because a gr_claims result made before that rule recorded on the
#' caller's trace, which also held whatever else ran on it: a screening or
#' write-up already in the table, counted twice.
#'
#' With an outline trace, the outline's steps are read from it alone. A caller
#' who passes `trace = claims$trace` to gr_outline() folds the outline's calls
#' into the claims' trace as well, and that trace has a run id of its own, so
#' reading `outline.` steps from both would count them twice.
#' @noRd
claims_cost_stage <- function(claims, outline_trace = NULL) {
  claims_trace <- if (inherits(claims, "gr_claims") && inherits(claims$trace, "gr_trace")) {
    claims$trace
  }
  labelled <- function(t, pattern) {
    if (is.null(t)) return(list())
    Filter(function(st) grepl(pattern, as_chr1(st$label, "")), t$steps)
  }
  mine <- if (inherits(outline_trace, "gr_trace") &&
              !identical(outline_trace$run_id, claims_trace$run_id)) {
    c(labelled(claims_trace, "^claims\\."), labelled(outline_trace, "^outline\\."))
  } else {
    # No outline trace (a result made before the outline kept one), or the
    # claims' own trace given again: both labels come from the claims' trace.
    labelled(claims_trace, "^(claims|outline)\\.")
  }
  req <- Filter(function(st) !identical(st$kind, "local") && !is.null(st$tokens), mine)
  if (!length(req)) return(NULL)
  tr <- hr_trace(meta = list(stage = "claims"))
  tr$steps <- req
  tr$calls <- length(req)
  tr$cached <- sum(vapply(req, function(st) isTRUE(st$cached), logical(1)))
  model_call <- !vapply(req, function(st) identical(st$kind, "embedding"), logical(1))
  # Summed in doubles: an integer sum past 2,147,483,647 is NA.
  tok <- function(k) doc_token_count(sum(vapply(req[model_call], function(st) as_num1(st$tokens[[k]], 0),
                                            numeric(1))))
  tr$tokens_in <- tok("input")
  tr$tokens_out <- tok("output")
  list(trace = tr)
}

#' @noRd
audit_caveats <- function(screening = TRUE, answer = FALSE, quotes = TRUE, values = FALSE,
                          written = FALSE) {
  c("<h2>What this report does not establish</h2>",
    "<div class='note'>",
    if (quotes) c(
      "<p><strong>A verified quote is one that is in the document.</strong> The check confirms",
      "that the sentence credited with a value occurs in the chunk it was attributed to. It does",
      "not confirm that the sentence supports the value, and it does not confirm the value is",
      "right. A correct quote read wrongly looks exactly like a correct quote read rightly. What",
      "the check rules out is the quote having been invented, which is the failure that is",
      "otherwise invisible.</p>"),
    # Each check the report calls verified, and what it looks at, so that no
    # column is read as more than its check.
    if (values || written) c(
      "<p><strong>What each check looks at.</strong></p>", "<ul>",
      if (quotes)
        "<li>Quote: the quoted sentence occurs in the chunk it was credited to.</li>",
      if (values) c(
        "<li>Value (<code>n_unverified</code> counts the values that fail it): for a number or",
        "whole-number field, the value is one of the numbers its quote states, in digits or",
        "words; for any other field, the quote is a passage of two words or more, or the value",
        "itself. It does not confirm the value answers the field's question.</li>"),
      if (written) c(
        "<li>Citation: each <code>[study n]</code> names a row that exists and that the section",
        "was given. It does not confirm the row says what the sentence says.</li>",
        "<li>Figure: each figure in the write-up is found, at the precision it was written to, in",
        "what the writer was shown for that sentence (the rows it cites, the question, the",
        "section's brief and the claims resting on those rows). It checks that the figure was",
        "copied, not that it is the right figure for the sentence or that the row is right.</li>"),
      "</ul>"),
    # What resolve_evidence_pages() does: it leaves the chunk's page on a span
    # it cannot place on one page. Said as it is: "left without one" was
    # printed above a fabricated quote listed with page 1.
    "<p><strong>A page number is where the sentence is, not where the reasoning is.</strong>",
    "A span found on one page of the document is given that page. One found on several pages,",
    "or not found at all, keeps the page of the chunk it was credited to, which says where",
    "that chunk is, not where the sentence is: an unverified quote shown with a page was not",
    "found on it. A span from a chunk that runs across pages, and not placed, has no page.</p>",
    if (screening) c(
      "<p><strong>Screening saw what the excerpt showed.</strong> Where a document was",
      "truncated the decision was made on its opening; the screening table says which.</p>"),
    if (answer) c(
      "<p><strong>A passage shows where an answer came from, not that it is right.</strong>",
      "The passages are the ones the reader used. A highlighted number is a number from the",
      "answer found in the passage: it shows where to look, not that the passage supports the",
      "answer. An answer a reader wrote for one chunk is the model's account of that chunk,",
      "which is why it is labelled and not highlighted.</p>",
      "<p><strong>Not found means not found in what was read.</strong> A reader that picks a",
      "few chunks reports on those chunks, not on the whole document.</p>"),
    "</div>")
}

#' How good the screening is, when somebody measured it.
#'
#' gr_calibrate() computed sensitivity, specificity and kappa and there was
#' nowhere to put them. The number a reviewer asks about (how many
#' eligible studies the screener threw away) had to be copied into a methods
#' section by hand, which is the one place it cannot be checked against the run.
#' @noRd
audit_calibration <- function(calibration) {
  if (!inherits(calibration, "gr_calibration")) return(character(0))
  m <- calibration$metrics
  tab <- data.frame(
    measure = m$metric,
    estimate = ifelse(is.na(m$estimate), "--", sprintf("%.1f%%", 100 * m$estimate)),
    interval = ifelse(is.na(m$lower) | is.na(m$upper), "--",
                      sprintf("%.1f%% to %.1f%%", 100 * m$lower, 100 * m$upper)),
    n = m$n, stringsAsFactors = FALSE)
  head <- sprintf(paste0("<p class='sub'>%d record(s) screened by hand, %d of them eligible, ",
                         "sampled from: %s.</p>"),
                  calibration$n, calibration$n_positives, esc(as_chr1(calibration$frame$of, "all")))
  # The calibration's own sentence for why the sample fell short. Adequacy is
  # judged per frame: a sample of one stratum by its interval, not by how many
  # eligible records it holds, and one short on that was reported as "Only 0
  # eligible record(s) ... below the 10", a bar it was never held to.
  # gr_upgrade_stage() gives a calibration saved before the note existed the
  # count sentence as its note.
  warn <- if (!isTRUE(calibration$adequate)) {
    sprintf("<p class='flag'>%s</p>", esc(calibration$adequacy$note))
  }
  # Kappa beside PABAK and AC1, never alone: at screening prevalence it moves
  # with the marginals, and printed on its own it read as the verdict. A
  # calibration saved before the agreement set existed has only `kappa`, which
  # was the three-label figure, and is shown as that.
  ag <- calibration[["agreement", exact = TRUE]]
  kap <- if (is.list(ag) && !is.null(ag$kept)) {
    one <- function(a, label) {
      st <- a$stats
      st <- st[st$statistic %in% c("kappa", "PABAK", "AC1", "prevalence index", "bias index",
                                   "sensitivity", "specificity", "PPV", "NPV"), ]
      data.frame(table = label, statistic = st$statistic,
                 estimate = ifelse(is.na(st$estimate), "--", sprintf("%.2f", st$estimate)),
                 interval = ifelse(is.na(st$lower) | is.na(st$upper), "--",
                                   sprintf("%.2f to %.2f", st$lower, st$upper)),
                 stringsAsFactors = FALSE)
    }
    rows <- rbind(one(ag$kept, "kept (include + unclear) vs excluded"),
                  if (!is.null(ag$strict)) one(ag$strict, "strict include vs the rest"))
    notes <- unique(stats::na.omit(vapply(list(ag$kept, ag$strict), function(a) {
      n <- if (is.list(a)) a[["note", exact = TRUE]]
      if (is.character(n) && length(n) == 1L) n else NA_character_
    }, "")))
    c("<p><b>Agreement with the person</b></p>",
      html_table(rows, caption = "Agreement with the person", scope = TRUE),
      if (length(notes))
        sprintf("<p class='sub'>No kappa or AC1 interval: %s</p>", esc(paste(notes, collapse = " "))),
      if (isTRUE(ag$kept$paradox))
        paste0("<p class='flag'>The prevalence index is above 0.8 in absolute value, so ",
               "kappa here reflects prevalence as much as agreement. Read it beside PABAK ",
               "and AC1.</p>"))
  } else if (!is.na(calibration$kappa %||% NA_real_)) {
    sprintf("<p><b>Cohen's kappa (include, unclear and exclude against eligible):</b> %.2f</p>",
            calibration$kappa)
  }
  # The 3x2 counts every rate and agreement figure above is made from, shown
  # on every sample, one stratum included.
  d <- calibration[["decisions", exact = TRUE]]
  counts <- if (!is.null(d) && length(dim(d)) == 2L) {
    c("<p><b>The screener's decisions against the person's</b></p>",
      html_table(data.frame(screener = rownames(d),
                            eligible = as.integer(d[, "eligible"]),
                            `not eligible` = as.integer(d[, "not eligible"]),
                            check.names = FALSE, stringsAsFactors = FALSE),
                 numeric_cols = c("eligible", "not eligible"),
                 caption = "The screener's decisions against the person's", scope = TRUE))
  }
  proj <- if (!is.null(calibration$projected)) {
    pr <- calibration$projected
    sprintf(paste0("<p class='flag'>Across all %s excluded record(s), that rate implies about ",
                   "%.0f eligible stud%s lost (%.0f to %.0f).</p>"),
            format(pr$frame_n), pr$lost, if (round(pr$lost) == 1) "y" else "ies",
            pr$lower, pr$upper)
  }
  miss <- if (nrow(calibration$missed)) sprintf(
    "<p class='flag'>%d eligible stud%s excluded by the screener: %s.</p>",
    nrow(calibration$missed), if (nrow(calibration$missed) == 1L) "y was" else "ies were",
    esc(paste(report_url(utils::head(calibration$missed$document, 8)), collapse = ", ")))
  c("<h2>How good the screening is</h2>", head,
    html_table(tab, caption = "The screener's accuracy against the person", scope = TRUE),
    counts, kap, proj,
    audit_calibration_recall(calibration), warn, miss)
}

#' Recall from a calibration, the worst case beside it when several reviewers
#' judged the sample, and what recall is relative to. Nothing for a
#' calibration saved before these fields existed, or one whose frame gives no
#' recall.
#' @noRd
audit_calibration_recall <- function(calibration) {
  pct <- function(v) if (is.null(v) || is.na(v)) "--" else sprintf("%.1f%%", 100 * v)
  # The worst case is worked out from the same judged records.
  full <- calibration_is_full_count(calibration)
  exact <- "(exact: every screened record was judged)"
  r <- calibration[["recall", exact = TRUE]]
  main <- if (is.list(r) && !is.na(r$estimate)) {
    if (full) sprintf("<p><b>Recall:</b> %s %s.</p>", pct(r$estimate), exact)
    else sprintf(paste0("<p><b>Recall:</b> %s (%s to %s, %.0f%%); one-sided lower bound %s.</p>"),
            pct(r$estimate), pct(r$lower), pct(r$upper), 100 * r$conf, pct(r$bound))
  }
  w <- calibration[["worst_case", exact = TRUE]]
  worst <- if (is.list(w) && !is.null(calibration[["reviewers", exact = TRUE]])) {
    wr <- w$recall; wl <- w$lost
    figs <- c(if (is.list(wr) && !is.na(wr$estimate)) {
                if (full) sprintf("recall %s %s", pct(wr$estimate), exact)
                else sprintf("recall %s (%s to %s), one-sided lower bound %s", pct(wr$estimate),
                             pct(wr$lower), pct(wr$upper), pct(wr$bound))
              },
              if (is.list(wl) && !is.na(wl$bound))
                sprintf("about %.0f eligible record(s) excluded, upper bound %.0f",
                        wl$estimate, wl$bound),
              if (is.list(w$verdict) && !is.na(w$verdict$met))
                sprintf("recall target %s", if (w$verdict$met) "met" else "not met"))
    sprintf("<p><b>Worst case, %s:</b> %s. %s</p>", esc(w$rule),
            if (length(figs)) esc(paste(figs, collapse = "; ")) else "no recall figure",
            esc(w$note))
  }
  caveat <- if (calibration_reports_recall(calibration)) {
    paste0("<p class='sub'>Recall is relative to the reference: the share of the records the ",
           "person judged eligible that the screener kept, not of every eligible study. A study ",
           "the reference missed is not counted.</p>")
  }
  und <- calibration_undecided_text(calibration)
  c(main, if (!is.null(und)) sprintf("<p class='flag'>%s</p>", esc(und)), worst, caveat)
}

#' The search, as the review has to report it.
#'
#' PRISMA items 6 and 7, and item 7 asks for the full strategy for at least one
#' database *so that it could be repeated*. Printing it beside the results is
#' the difference between a report a reader can check and one they must take on
#' trust. When it is absent, saying so is more useful than leaving the
#' section out, because a missing search is a defect in the review rather than
#' in the report.
#' @noRd
audit_search <- function(records) {
  se <- if (inherits(records, "gr_records")) records$search else NULL
  if (is.null(se)) {
    return(c("<h2>The search</h2>",
             "<p class='sub'>Not recorded. A systematic review must state which sources were",
             "searched, with what query and on what date (PRISMA items 6 and 7); attach a",
             "<code>gr_search()</code> to <code>gr_records()</code> and it appears here.</p>"))
  }
  tab <- data.frame(source = names(se$databases), query = unname(se$databases),
                    searched = se$dates, stringsAsFactors = FALSE)
  extra <- c(if (!all(is.na(se$limits))) sprintf("<p><b>Limits:</b> %s</p>",
                                                 esc(paste(se$limits, collapse = "; "))),
             if (length(se$other)) sprintf("<p><b>Other sources:</b> %s</p>",
                                           esc(paste(se$other, collapse = "; "))),
             sprintf("<p><b>Registration:</b> %s</p>",
                     if (is.na(se$registration))
                       "<span class='flag'>not registered</span>" else esc(se$registration)),
             if (!is.na(se$notes)) sprintf("<p>%s</p>", esc(se$notes)))
  c("<h2>The search</h2>",
    "<p class='sub'>What was searched, with what query and when. Reproducing the review",
    "starts here.</p>",
    html_table(tab, caption = "What was searched", scope = TRUE), extra)
}

#' How much of a seed set of known papers the search found: the figure from
#' gr_search_recall(), what it is relative to, and the seeds missed, with
#' those the matching rules refused apart.
#' @noRd
audit_search_recall <- function(recall) {
  if (!inherits(recall, "gr_search_recall")) return(NULL)
  pct <- function(v) ifelse(is.na(v), "--", sprintf("%.1f%%", 100 * v))
  r <- recall$recall
  tab <- data.frame(tier = r$tier, found = r$found, seeds = r$n, recall = pct(r$estimate),
                    interval = sprintf("%s to %s", pct(r$lower), pct(r$upper)),
                    stringsAsFactors = FALSE)
  show <- function(df) {
    df[, intersect(c("seed", "label", "tier", "reason"), names(df)), drop = FALSE]
  }
  c("<h2>Known papers the search found</h2>",
    sprintf(paste0("<p class='sub'>Known-item recall against %d seed paper(s), with %.0f%% ",
                   "Clopper-Pearson intervals. %s</p>"),
            nrow(recall$seeds), 100 * r$conf[1], esc(recall$note)),
    html_table(tab, numeric_cols = c("found", "seeds"), caption = "Known-item recall",
               scope = TRUE),
    if (nrow(recall$excluded))
      c(sprintf(paste0("<p class='sub'>%d seed(s) used to build the search are left out of the ",
                       "figure: the search was written to find them.</p>"),
                nrow(recall$excluded)),
        html_table(show(recall$excluded), caption = "Seeds used to build the search",
                   scope = TRUE)),
    if (nrow(recall$refused))
      c(sprintf(paste0("<p class='flag'>%d missed seed(s) were refused by the matching rules ",
                       "rather than absent: check them by hand before reporting the ",
                       "figure.</p>"), nrow(recall$refused))),
    if (nrow(recall$missed))
      c("<p><b>Seeds the search did not find</b></p>",
        html_table(show(recall$missed),
                   flag = list(reason = function(v) v %in% c("short_title", "multi_doi",
                                                               "not_confirmed")),
                   caption = "Seeds the search did not find", scope = TRUE)))
}

# --- an answer, and the passages behind it --------------------------------

#' The question a gr_answer or gr_corpus was asked, or NULL.
#' @noRd
report_question <- function(x) {
  if (inherits(x, "gr_answer")) return(x$question)
  if (inherits(x, "gr_corpus")) return(x$trace$meta[["question", exact = TRUE]])
  NULL
}

#' Does an answer, or any answer in a corpus, rest on quotations a reader
#' copied out? Only then does the report explain what verifying one means.
#' @noRd
answer_has_quotes <- function(x) {
  has <- function(a) inherits(a, "gr_answer") && is.data.frame(a$evidence) &&
    any(as.character(a$evidence$kind) %in% "extracted")
  if (inherits(x, "gr_corpus")) return(any(vapply(x$answers %||% list(), has, logical(1))))
  has(x)
}

#' The answer sections: one answer, or every document of a corpus.
#' @noRd
audit_answer <- function(x) {
  if (inherits(x, "gr_corpus")) return(audit_corpus(x))
  if (!inherits(x, "gr_answer")) return(NULL)
  # This run's requests only (answer_trace()): with a trace the caller shared
  # across runs, the table listed every other run's requests, prompts' costs
  # and errors under this answer.
  c("<h2>The answer</h2>", answer_summary(x),
    "<h2>Where it came from</h2>", answer_passages(x),
    "<h2>Every request</h2>", request_table(answer_trace(x)))
}

#' A document's name for the report: the file name, not the folders above it,
#' which say nothing about the answer and may say something about the machine.
#' @noRd
report_doc_name <- function(src) {
  src <- as_chr1(src, NA_character_)
  if (is.na(src) || identical(src, "<inline text>")) return(src)
  # A web address in full, since its host and path are what name it, but not
  # its credentials; see report_url().
  if (is_url(src)) return(report_url(src))
  basename(src)
}

#' Rows of label and value, leaving out values nobody recorded.
#' @noRd
fact_table <- function(labels, values) {
  keep <- !is.na(values) & nzchar(values)
  if (!any(keep)) return(NULL)
  c("<table>", sprintf("<tr><th>%s</th><td>%s</td></tr>", esc(labels[keep]), esc(values[keep])),
    "</table>")
}

#' The failed requests behind an answer, counted as failed_note() counts them
#' for a corpus row: the reader's own counts or the trace's failures, whichever
#' is larger, since the two overlap, and not the ones a fallback recovered.
#'
#' `answer_error` is the reader's record that its answering request failed or
#' was never sent (`notes$error`), and `any_ok` whether any model request of
#' this run (answer_trace()) came back at all. The trace may hold other runs
#' when the caller shared one; their failures are counted too, since an error
#' recorded without its step cannot be put in either run, and a false flag is
#' the safe side of that doubt. Their successful requests are not: counted,
#' one other run's reply said a run whose every request failed had read
#' something, and its "not found" was reported as a finding.
#' @noRd
answer_failures <- function(x) {
  n <- as.list(x$notes %||% list())
  num <- function(k) as_num1(n[[k, exact = TRUE]], 0)
  tr <- if (inherits(x$trace, "gr_trace")) x$trace else NULL
  errs <- if (is.null(tr)) list() else tr$errors
  open <- Filter(Negate(is_recovered_error), errs)
  err <- as_chr1(n[["error", exact = TRUE]], "")
  own <- answer_trace(x)
  steps <- if (!inherits(own, "gr_trace")) list() else
    Filter(function(st) !identical(st$kind, "local") && !identical(st$kind, "embedding") &&
             !is.null(st$tokens), own$steps)
  list(failed = max(num("failed_calls") + num("scoring_failures") + num("failed_summaries") +
                      isTRUE(n[["failed_call", exact = TRUE]]), length(open)),
       recovered = length(errs) - length(open),
       first = if (nzchar(err) || !length(open)) err else as_chr1(open[[1]]$error, ""),
       answer_error = nzchar(err),
       any_steps = length(steps) > 0L,
       any_ok = any(vapply(steps, function(st) isTRUE(st$ok), logical(1))))
}

#' The answer, whether it is complete, and what it took. `listed` when the
#' page goes on to list the requests, as it does for one answer.
#' @noRd
answer_summary <- function(x, listed = TRUE) {
  f <- answer_failures(x)
  # The requests and cost are this run's own (answer_trace()); the failures
  # are counted over the whole trace by answer_failures(), the safe side of
  # not knowing which run an error belonged to. `shared` when the two differ.
  tr <- answer_trace(x)
  shared <- inherits(tr, "gr_trace") && !identical(tr, x$trace)
  # "Not found" is a finding about the document only when something was read.
  # When the request that would have answered failed or was never sent, the
  # reader's sentinel is no answer at all, and the page said "Not found in the
  # part of the document that was read" of a document nothing had read.
  said <- if (is_not_found(x$answer) && (f$answer_error || (f$any_steps && !f$any_ok))) {
    paste0("<p><strong>No answer: the request that would have given one failed or was not ",
           "sent, so this says nothing about whether the document holds one.</strong></p>")
  } else if (is_not_found(x$answer)) {
    sprintf("<p><strong>%s</strong></p>", esc(not_found_wording(x)))
  } else if (premise_flagged(x)) {
    # The model's reading, said to be one: the answer is a correction of the
    # question, and nothing here checked it against the document.
    paste0("<p><strong>The model reports that the document contradicts an assumption in ",
           "the question.</strong> What it says the document states instead:</p>",
           sprintf("<blockquote class='passage'>%s</blockquote>", esc(x$answer)))
  } else sprintf("<blockquote class='passage'>%s</blockquote>", esc(x$answer))
  # Not from `partial` alone. Several readers leave it FALSE after a request
  # failed, and the green "every request succeeded" line then sat above the
  # table flagging the failed request. The trace is what says whether one did.
  status <- if (isTRUE(x$partial)) {
    why <- partial_reasons(x)
    sprintf("<p class='flag'>Partial: %s.</p>",
            esc(report_url_text(if (length(why)) paste(why, collapse = "; ")
                                else "see the answer's notes")))
  } else if (f$failed > 0) {
    sprintf(paste0("<p class='flag'>The reader did not mark this answer partial, but %s ",
                   "request(s) failed%s, so it may rest on less than the reader meant to ",
                   "use.%s</p>"),
            format(f$failed, scientific = FALSE),
            # Masked, then cut: an address cut before its "@" is no longer read
            # as one with a password.
            if (nzchar(f$first)) esc(sprintf(" (first error: %s)",
                                             substr(report_url_text(f$first), 1, 200))) else "",
            if (!listed) ""
            else if (shared) paste0(" The requests of this run are listed below. The failures ",
                                    "are counted over the whole trace, which other runs share.")
            else " Each request is listed below.")
  } else if (f$recovered > 0) {
    sprintf(paste0("<p class='ok'>Not partial: the reader reported nothing it chose to read as ",
                   "left out, and the %d request(s) that failed were recovered by a ",
                   "fallback.</p>"), as.integer(f$recovered))
  } else {
    paste0("<p class='ok'>Not partial: no request failed, and the reader reported nothing it ",
           "chose to read as left out.</p>")
  }
  recipe <- as_chr1(x$recipe, NA_character_)
  auto <- as.list(x$notes %||% list())[["auto_recipe", exact = TRUE]]
  if (!is.na(recipe) && !is.null(auto)) recipe <- sprintf("%s (chosen by \"auto\")", recipe)
  used <- unique(x$chunks_used %||% integer(0))
  # A row only for an answer whose reader was asked to check the premise, so a
  # page about one that was not asked says what it always said.
  checked <- !is.null(x[["premise", exact = TRUE]])
  # The chunks or members whose own reply said the question is contradicted,
  # which the notes keep when a merge or adjudication failed or overruled
  # them. Left out, the row said the model reported nothing contradicting the
  # question, of an answer whose text might open with the model saying so.
  pn <- as.list(x$notes %||% list())
  reported <- function(field, what, fmt) {
    ids <- as.character(unlist(pn[[field, exact = TRUE]]))
    if (length(ids)) sprintf("%s %s", what, paste(c(sprintf(fmt, utils::head(ids, 20L)),
                                                    if (length(ids) > 20L) "..."),
                                                  collapse = ", "))
  }
  who <- c(reported("premise_chunks", "chunk(s)", "%s"),
           reported("premise_members", "member(s)", "'%s'"))
  facts <- fact_table(
    c("Document", "Recipe", "Reader", "Chunks", "Chunks used", "Requests", "Cost",
      if (checked) "Premise"),
    c(report_doc_name(x$document$source), recipe, as_chr1(x$reader, NA_character_),
      as_chr1(x$segmentation$n, NA_character_),
      as.character(length(used)),
      if (inherits(tr, "gr_trace"))
        sprintf("%d%s", as.integer(tr$calls),
                if (isTRUE(tr$cached > 0L)) sprintf(" (%d from a cache)", as.integer(tr$cached))
                else "")
      else NA_character_,
      if (inherits(tr, "gr_trace")) format_trace_cost(tr) else NA_character_,
      if (checked) {
        if (premise_flagged(x)) "checked; the model reports the document contradicts it"
        else if (length(who)) sprintf(paste0("checked; no overall verdict that it is ",
                                             "contradicted, but %s reported that the document ",
                                             "contradicts it"), paste(who, collapse = " and "))
        else "checked; the model reported nothing contradicting it"
      }))
  w <- x[["warnings", exact = TRUE]] %||% character(0)
  c(said, status, facts,
    if (length(w)) c(sprintf("<p class='flag'>%d warning(s) while reading:</p>", length(w)),
                     "<ul>", sprintf("<li>%s</li>", esc(report_url_text(unname(w)))), "</ul>"))
}

#' The passages behind an answer, grouped by chunk, in document order.
#' @noRd
answer_passages <- function(x) {
  ev <- x$evidence
  if (!is.data.frame(ev) || !nrow(ev)) {
    return("<p class='sub'>The reader recorded no passages for this answer.</p>")
  }
  col <- function(nm) if (is.null(ev[[nm]])) rep(NA, nrow(ev)) else ev[[nm]]
  page <- suppressWarnings(as.numeric(col("page")))
  chunk <- suppressWarnings(as.numeric(col("chunk_id")))
  # By chunk, which segmenters number in reading order, then by page. Not page
  # first: a chunk that runs across a page break has no single page, and would
  # be put after every chunk that has one. A row with neither keeps the place
  # the reader gave it, after the rest.
  o <- order(is.na(chunk), chunk, is.na(page), page, seq_len(nrow(ev)))
  key <- ifelse(is.na(chunk), paste0("row", seq_len(nrow(ev))), paste0("chunk", chunk))
  groups <- unique(key[o])
  cited <- cited_chunks(x$answer)
  nums <- answer_numbers(x$answer)
  kind <- as.character(col("kind"))
  quoted <- !is.na(kind) & kind == "extracted"
  unver <- quoted & !is.na(col("verified")) & !isTRUE_vec(col("verified"))
  # An extracted value's quote can be in the chunk word for word and still not
  # verify, by not stating the value (cited_verbatim()): not "not found".
  there <- sum(unver & cited_verbatim(ev))
  bad <- sum(unver) - there
  c(sprintf("<p class='sub'>%d passage(s) from %d chunk(s), in the order they appear in the document.%s%s</p>",
            nrow(ev), length(groups),
            if (bad) sprintf(" <span class='flag'>%d quotation(s) could not be found in the chunk they cite.</span>", bad)
            else "",
            if (there) sprintf(paste0(" <span class='flag'>%d quotation(s) found in the chunk they ",
                                      "cite do not state the value they are cited for.</span>"), there)
            else ""),
    unlist(lapply(groups, function(g) {
      rows <- ev[o[key[o] == g], , drop = FALSE]
      evidence_card(rows, cited, nums)
    }), use.names = FALSE))
}

#' One chunk's passages: where it is, the text with what supports the answer
#' marked, and anything that could not be placed.
#' @noRd
evidence_card <- function(rows, cited, nums) {
  get <- function(nm) if (is.null(rows[[nm]])) rep(NA, nrow(rows)) else rows[[nm]]
  kind <- as.character(get("kind"))
  kind[is.na(kind)] <- "verbatim"
  text <- vapply(get("text"), function(t) as_chr1(t, ""), character(1), USE.NAMES = FALSE)
  id <- suppressWarnings(as.integer(get("chunk_id")[1]))
  pages <- sort(unique(stats::na.omit(suppressWarnings(as.numeric(get("page"))))))
  secs <- unique(stats::na.omit(as.character(get("section"))))
  secs <- secs[nzchar(trimws(secs))]
  score <- suppressWarnings(as.numeric(get("score")))
  score <- if (any(!is.na(score))) max(score, na.rm = TRUE) else NA_real_
  where <- c(if (length(pages)) sprintf("%s %s", if (length(pages) == 1L) "page" else "pages",
                                        paste(format(pages, trim = TRUE), collapse = ", ")),
             if (length(secs)) sprintf("section \"%s\"", paste(secs, collapse = "\", \"")),
             if (!is.na(id)) sprintf("chunk %d", id),
             if (!is.na(score)) sprintf("relevance %.2f", score),
             if (!is.na(id) && id %in% cited) "cited in the answer")
  where <- paste(where, collapse = ", ")
  if (nzchar(where)) where <- paste0(toupper(substr(where, 1, 1)), substring(where, 2))

  quoted <- kind == "extracted"
  src <- vapply(get("source_text"), function(t) as_chr1(t, NA_character_), character(1),
                USE.NAMES = FALSE)
  passage <- if (any(quoted & !is.na(src))) src[quoted & !is.na(src)][1]
             else if (any(kind == "verbatim")) text[kind == "verbatim"][1]
             else NA_character_
  # One encoding for the searches and the cuts made at the positions they find,
  # and accents composed, as normalise_for_match() composes them: folded one
  # character for one (normalised_with_map()), a decomposed passage never held
  # the composed quotation the check had found in it, and a verified quote was
  # listed as "not placed". The composed text looks the same.
  if (!is.na(passage)) passage <- compose_marks(to_utf8(passage))
  spans <- list()
  unplaced <- character(0)
  if (any(quoted)) {
    verified <- as.logical(get("verified"))
    match <- suppressWarnings(as.numeric(get("match")))
    unstated <- cited_verbatim(rows)
    folded <- if (!is.na(passage)) normalised_with_map(passage)
    for (i in which(quoted)) {
      # Only a quotation the check found is marked, so the page and
      # gr_verify_evidence() cannot disagree about which ones are there.
      sp <- if (isTRUE(verified[i])) quote_span(text[i], folded)
      if (!is.null(sp)) { spans[[length(spans) + 1L]] <- sp; next }
      unplaced <- c(unplaced, if (isTRUE(verified[i]))
        sprintf("<p class='sub'>Quoted, and found in this chunk, but not placed in the text shown: &ldquo;%s&rdquo;</p>",
                esc(text[i]))
      # In the chunk word for word, and not verified: an extracted value its
      # quote does not state. "Not found ... 100%" said the opposite of both.
      else if (identical(verified[i], FALSE) && unstated[i])
        sprintf(paste0("<p class='flag'>Quoted, and found in this chunk, but it does not state ",
                       "the value it is cited for: &ldquo;%s&rdquo; (not in any form the check ",
                       "reads)</p>"),
                esc(text[i]))
      else if (identical(verified[i], FALSE))
        sprintf("<p class='flag'>Quoted, but not found in this chunk%s: &ldquo;%s&rdquo;</p>",
                if (!is.na(match[i])) sprintf(" (the longest run of its words that is: %d%%)",
                                              as.integer(round(100 * match[i]))) else "",
                esc(text[i]))
      else sprintf("<p class='sub'>Quoted, not checked against the document: &ldquo;%s&rdquo;</p>",
                   esc(text[i])))
    }
  }
  # Numbers only where nothing was quoted: a quotation already says which part
  # of the chunk the answer rests on.
  if (!length(spans) && !any(quoted)) spans <- number_spans(passage, nums)
  said <- text[kind == "answer" & nzchar(text)]
  c("<div class='card'>",
    if (nzchar(where)) sprintf("<p class='where'>%s</p>", esc(where)),
    if (!is.na(passage)) sprintf("<div class='passage'>%s</div>", excerpt_html(passage, spans)),
    unplaced,
    if (length(said)) c(
      "<p class='sub'>The reader's answer from this chunk. These are the model's words, not the document's.</p>",
      sprintf("<blockquote class='passage'>%s</blockquote>", esc(said))),
    "</div>")
}

#' `passage` folded the way normalise_for_match() folds text, with a map from
#' each folded character back to the character it came from.
#'
#' `passage` is composed already (compose_marks(), which evidence_card()
#' applies): composing is the one step of normalise_for_match() that changes
#' the number of characters. Folding keeps each character one character, and
#' a run of space becomes one space whose place is the run's first character.
#' `src` is the match_source() the check searches, whose text is the folded
#' text. A quotation found in it is therefore found exactly where
#' gr_verify_evidence() found it, and the map gives its place in the original.
#' @noRd
normalised_with_map <- function(passage) {
  ch <- strsplit(to_utf8(passage), "", fixed = TRUE)[[1]]
  if (!length(ch)) return(list(text = "", map = integer(0)))
  ch <- fold_for_match(ch)
  sp <- grepl("[[:space:]]", ch, perl = TRUE)
  keep <- !(sp & c(FALSE, sp[-length(sp)]))
  out <- ch[keep]
  out[sp[keep]] <- " "
  map <- which(keep)
  # No space at either end, as in the source the check reads.
  inner <- seq_along(out)
  if (out[1L] == " ") inner <- inner[-1L]
  if (length(inner) && out[length(out)] == " ") inner <- inner[-length(inner)]
  list(text = paste(out[inner], collapse = ""), map = map[inner], src = match_source(passage))
}

#' Where a quotation sits in the passage `folded` came from, as c(start, end)
#' in characters, or NULL when it is not there.
#' @noRd
quote_span <- function(quote, folded) {
  if (is.null(folded) || !nzchar(folded$text)) return(NULL)
  q <- trim_quote_edges(normalise_for_match(as_chr1(quote, "")))
  if (!nzchar(q)) return(NULL)
  # As the check finds it, as whole words and numbers: "4% in adults" is not
  # in "14% in adults".
  at <- found_at(q, folded$src)
  if (is.na(at)) return(NULL)
  c(folded$map[at], folded$map[at + nchar(q) - 1L])
}

#' The numbers an answer states, longest first, leaving out single digits and
#' the chunk numbers in its citations.
#' @noRd
answer_numbers <- function(text) {
  text <- as_chr1(text, "")
  if (is_not_found(text)) return(character(0))
  text <- gsub(cite_pattern("chunk"), " ", text, perl = TRUE, ignore.case = TRUE)
  m <- regmatches(text, gregexpr("[0-9]+(?:[.,][0-9]+)*", text, perl = TRUE))[[1]]
  m <- unique(m[nchar(m) >= 2L])
  m[order(-nchar(m), m)]
}

#' Where those numbers occur in `passage`, whole: 45.2 is not marked inside
#' 145.2 or 45.25.
#' @noRd
number_spans <- function(passage, nums) {
  passage <- as_chr1(passage, NA_character_)
  if (!length(nums) || is.na(passage) || !nzchar(passage)) return(list())
  alt <- paste(gsub(".", "\\.", nums, fixed = TRUE), collapse = "|")
  pat <- sprintf("(?<![0-9])(?<![0-9][.,])(?:%s)(?![0-9]|[.,][0-9])", alt)
  m <- tryCatch(gregexpr(pat, passage, perl = TRUE)[[1]], error = function(e) -1L)
  if (m[1] < 1L) return(list())
  len <- attr(m, "match.length")
  lapply(seq_along(m), function(i) c(as.integer(m[i]), as.integer(m[i] + len[i] - 1L)))
}

#' `text` as HTML with the character ranges in `spans` wrapped in <mark>.
#' Overlapping ranges are merged; everything is escaped.
#' @noRd
mark_html <- function(text, spans) {
  if (!length(spans)) return(esc(text))
  s <- vapply(spans, `[[`, integer(1), 1L)
  e <- vapply(spans, `[[`, integer(1), 2L)
  o <- order(s)
  s <- s[o]; e <- e[o]
  out <- character(0)
  pos <- 1L
  i <- 1L
  while (i <= length(s)) {
    start <- s[i]; end <- e[i]
    while (i < length(s) && s[i + 1L] <= end + 1L) { i <- i + 1L; end <- max(end, e[i]) }
    out <- c(out, esc(substr(text, pos, start - 1L)), "<mark>", esc(substr(text, start, end)),
             "</mark>")
    pos <- end + 1L
    i <- i + 1L
  }
  paste0(c(out, esc(substr(text, pos, nchar(text)))), collapse = "")
}

#' A passage as HTML, cut to the parts around what is marked when it is long.
#'
#' A recipe that sends the whole document in one request has the whole document
#' as its one passage. Shown in full, the report would repeat the document; so a
#' long passage keeps `context` characters either side of each mark, and one
#' with nothing marked keeps its opening. Cuts are shown as "[...]".
#' @noRd
excerpt_html <- function(text, spans, limit = 6000L, context = 400L) {
  n <- nchar(text)
  if (n <= limit) return(mark_html(text, spans))
  gap <- "<span class='sub'> [...] </span>"
  if (!length(spans)) {
    return(paste0(esc(substr(text, 1L, limit)),
                  sprintf("<span class='sub'> [... %d more characters]</span>", n - limit)))
  }
  s <- vapply(spans, `[[`, integer(1), 1L)
  e <- vapply(spans, `[[`, integer(1), 2L)
  o <- order(s)
  s <- s[o]; e <- e[o]
  ws <- pmax(1L, s - as.integer(context))
  we <- pmin(n, e + as.integer(context))
  wins <- list()
  cs <- ws[1]; ce <- we[1]
  for (i in seq_along(ws)[-1]) {
    if (ws[i] <= ce + 1L) ce <- max(ce, we[i])
    else { wins[[length(wins) + 1L]] <- c(cs, ce); cs <- ws[i]; ce <- we[i] }
  }
  wins[[length(wins) + 1L]] <- c(cs, ce)
  parts <- vapply(wins, function(w) {
    inside <- which(s >= w[1] & e <= w[2])
    mark_html(substr(text, w[1], w[2]),
              lapply(inside, function(k) c(s[k] - w[1] + 1L, e[k] - w[1] + 1L)))
  }, character(1))
  paste0(if (wins[[1]][1] > 1L) gap, paste(parts, collapse = gap),
         if (wins[[length(wins)]][2] < n) gap)
}

#' One row per request, from as.data.frame() on the trace, without the prompts
#' and replies, which would put the document in the report again.
#' @noRd
request_table <- function(trace) {
  if (!inherits(trace, "gr_trace")) return("<p class='sub'>No trace was kept.</p>")
  df <- as.data.frame(trace)
  if (!nrow(df)) return("<p class='sub'>No requests were made.</p>")
  # A trace written before requests were timed has no times: say so rather
  # than add them up to nothing.
  timed <- !is.na(df$seconds)
  took <- if (!any(timed)) "their times were not recorded"
          else sprintf("%s seconds in all%s",
                       format(round(sum(df$seconds[timed]), 1), nsmall = 1, decimal.mark = "."),
                       if (all(timed)) "" else sprintf(" for the %d that were timed", sum(timed)))
  df$usd <- ifelse(is.na(df$usd), NA_character_,
                   formatC(df$usd, format = "f", digits = 6, decimal.mark = "."))
  df$seconds <- round(df$seconds, 2)
  # `effort` is there only when a request carried one (as.data.frame.gr_trace).
  keep <- intersect(c("step", "stage", "model", "effort", "ok", "cached", "tokens_in",
                      "tokens_out", "usd", "seconds", "error"), names(df))
  c(sprintf(paste0("<p class='sub'>%d request(s), %s. The prompts and replies ",
                   "are in <code>as.data.frame(answer$trace)</code>.</p>"),
            nrow(df), took),
    html_table(df[, keep, drop = FALSE],
               numeric_cols = c("step", "tokens_in", "tokens_out", "usd", "seconds"),
               flag = list(ok = function(v) !v, error = function(v) !is.na(v)),
               caption = "Every request", scope = TRUE))
}

#' Every document of a corpus: one row each, then each answer and its passages.
#' @noRd
audit_corpus <- function(x) {
  s <- x$summary
  if (!is.data.frame(s) || !nrow(s)) return(NULL)
  # A copy found on a resumed run is "restored", not "duplicate"; `duplicate_of`
  # is what says it is a copy either way.
  dup_of <- if (is.null(s$duplicate_of)) rep(NA_character_, nrow(s)) else as.character(s$duplicate_of)
  keep <- intersect(c("document", "status", if (any(!is.na(dup_of))) "duplicate_of", "answer",
                      "partial", "reader", "calls", "cost_usd", "seconds", "error", "warnings",
                      "identity"),
                    names(s))
  tab <- s[, keep, drop = FALSE]
  if (!is.null(tab$answer)) {
    nf <- if (is.null(s$not_found)) rep(FALSE, nrow(s)) else isTRUE_vec(s$not_found)
    a <- as.character(tab$answer)
    a <- ifelse(!is.na(a) & nchar(a) > 200L, paste0(substr(a, 1, 200), " [...]"), a)
    # A correction of the question reads as an answer to it unless the cell
    # says what it is.
    contra <- if (is.null(s[["premise"]])) rep(FALSE, nrow(s)) else !is.na(s$premise)
    a <- ifelse(contra & !is.na(a), paste0("premise contradicted, per the model: ", a), a)
    tab$answer <- ifelse(nf, "not found", a)
  }
  if (!is.null(tab$cost_usd)) {
    tab$cost_usd <- ifelse(is.na(tab$cost_usd), NA_character_,
                           formatC(as.numeric(tab$cost_usd), format = "f", digits = 4, decimal.mark = "."))
    # Where each cost's prices came from, next to it, as in the cost table.
    if (!is.null(s[["priced"]])) {
      prices <- ifelse(s$priced %in% TRUE,
                       ifelse(is.na(s$as_of), NA_character_, paste("as of", s$as_of)),
                       ifelse(s$priced %in% FALSE, "no price set", NA_character_))
      at <- match("cost_usd", names(tab))
      tab <- cbind(tab[seq_len(at)], data.frame(prices = prices, stringsAsFactors = FALSE),
                   tab[-seq_len(at)])
    }
  }
  answers <- x$answers %||% list()
  per <- function(i) {
    lab <- as.character(s$document[i])
    head <- sprintf("<h3>%s</h3>", esc(report_url(lab)))
    status <- as.character(s$status[i])
    if (identical(status, "duplicate") || !is.na(dup_of[i])) {
      return(c(head, sprintf("<p class='sub'>Same text as %s, which is shown there.</p>",
                             esc(report_url(as_chr1(dup_of[i], "an earlier document"))))))
    }
    a <- answers[[lab]]
    if (!inherits(a, "gr_answer")) {
      return(c(head, sprintf("<p class='sub'>No answer: %s.</p>", esc(switch(status,
        skipped = "the run's ceiling was reached before this document",
        failed = report_url_text(as_chr1(s$error[i], "it could not be read")),
        "none was kept")))))
    }
    c(head, answer_summary(a, listed = FALSE), "<h4>Where it came from</h4>", answer_passages(a))
  }
  c("<h2>Every document</h2>",
    sprintf("<p class='sub'>%d document(s). Costs are what each document cost when it was read; a restored row keeps the figure from the run that read it.</p>",
            nrow(s)),
    html_table(tab, numeric_cols = intersect(c("calls", "cost_usd", "seconds"), names(tab)),
               flag = list(status = function(v) v %in% c("failed", "skipped"),
                           partial = function(v) isTRUE_vec(v),
                           identity = function(v) v %in% FALSE),
               caption = "Every document", scope = TRUE),
    # Said only when there were answers to keep: a run in which every document
    # failed has none either way, and each row says why.
    if (!length(answers) && any(s$status %in% c("ok", "restored", "duplicate")))
      "<p class='sub'>The answers were not kept (<code>keep_answers = FALSE</code>), so their passages cannot be shown.</p>"
    else c("<h2>Each answer and where it came from</h2>",
           unlist(lapply(seq_len(nrow(s)), per), use.names = FALSE)))
}

#' Show the report: the RStudio viewer can display files under tempdir(), and a
#' browser the rest.
#' @noRd
audit_open <- function(path) {
  full <- normalizePath(path, winslash = "/", mustWork = FALSE)
  tmp <- normalizePath(tempdir(), winslash = "/", mustWork = FALSE)
  viewer <- getOption("viewer")
  if (is.function(viewer) && startsWith(full, paste0(tmp, "/"))) viewer(full)
  else open_in_browser(full)
  invisible(NULL)
}

#' Open a file in the browser. In a C locale R refuses to start a program with a
#' letter that is not ASCII in its command, so such a path goes as a file address
#' that is all ASCII.
#' @noRd
open_in_browser <- function(path) {
  c_locale <- .Platform$OS.type != "windows" && Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")
  b <- charToRaw(path)
  if (c_locale && any(b > as.raw(0x7fL))) {
    kept <- b %in% charToRaw("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/._~-")
    path <- paste0("file://", paste(ifelse(kept, rawToChar(b, multiple = TRUE), sprintf("%%%02X", as.integer(b))),
                                    collapse = ""))
  }
  utils::browseURL(path) # checked: ASCII by now in a C locale
}
