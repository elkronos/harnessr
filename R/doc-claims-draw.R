# doc-claims-draw.R: the layer between a table of studies and a write-up.
#
# WHY THIS FILE EXISTS
# `gr_synthesise()`'s unit is the SECTION, and sections come from an outline
# fixed before the reading. Each one is then drafted independently from the whole
# study table. Three things follow, and none of them can be repaired downstream:
#
#   1. The review's structure is the author's hypothesis rather than a finding.
#      Often the strongest sentence a review contains is structural ("the
#      disagreement about effect size is really a disagreement about
#      measurement"), and that can only come from the evidence.
#   2. Studies arrive as rows, so the model writes row by row: "Smith (2019)
#      found X. Garcia (2022) found Y." That enumeration is the clearest marker
#      of a weak review and it is a direct consequence of what the prompt holds.
#   3. Nothing computes relations between studies. Synthesis IS the claim about
#      relations, so without this layer "synthesise" concatenates.
#
# A claim here is checkable in exactly the way a citation already is. It names
# the studies it rests on, those numbers are verified against the table rather
# than trusted, and each study's values are backed by a quote that was checked
# against the page it came from. That extends the audit chain by one link
# (claim -> studies -> quotes -> pages) instead of stepping around it.

#' What a claim is about.
#' @noRd
.gr_claim_kinds <- c("finding", "method", "measurement", "gap")

#' Every property is in `required`, the optional ones written as "string or
#' null" or as an array that may be empty. That is not style: the schema is sent
#' with `strict = TRUE`, and OpenAI refuses a strict schema whose `required`
#' leaves a property out, with a 400 that is not retried. Leaving out
#' `contradicted_by`, `moderator` and `scope` made every claims call on the
#' default client fail, and gr_claims() report that no claims came back.
#' @noRd
.gr_claims_schema <- list(
  type = "object", additionalProperties = FALSE,
  required = list("claims"),
  properties = list(claims = list(
    type = "array",
    items = list(
      type = "object", additionalProperties = FALSE,
      required = list("claim", "kind", "supported_by", "contradicted_by", "moderator", "scope"),
      properties = list(
        claim = list(type = "string",
                     description = paste0("One sentence about the LITERATURE, not about one ",
                                          "study. State it plainly, without citations.")),
        kind = list(type = "string", enum = as.list(.gr_claim_kinds),
                    description = paste0("'finding' for what was found, 'method' for how it was ",
                                         "studied, 'measurement' for how the construct was ",
                                         "defined, 'gap' for what is missing.")),
        supported_by = list(type = "array", items = list(type = "integer"),
                            description = paste0("The [study N] numbers that support it. Use only ",
                                                 "numbers shown. At least one.")),
        contradicted_by = list(type = "array", items = list(type = "integer"),
                               description = paste0("The [study N] numbers that contradict it, ",
                                                    "or an empty array if none do.")),
        moderator = list(type = c("string", "null"),
                         description = paste0("The FIELD NAME from the table that distinguishes ",
                                              "the supporting studies from the contradicting ",
                                              "ones, copied exactly, or null if nothing in the ",
                                              "table explains the split.")),
        scope = list(type = c("string", "null"),
                     description = paste0("How far the claim reaches: the populations, designs ",
                                          "or measures it holds for. Say so if it rests on one ",
                                          "study.")))))))

#' @noRd
.gr_reconcile_schema <- list(
  type = "object", additionalProperties = FALSE,
  required = list("groups"),
  properties = list(groups = list(
    type = "array",
    items = list(type = "array", items = list(type = "integer")),
    description = paste0("One array per distinct claim, holding the numbers of the listed ",
                         "claims that say the same thing. Every number exactly once."))))

#' The claims a table of studies supports
#'
#' Turns an extraction table into statements about the *literature*, each naming
#' the studies it rests on. With these claims, [gr_synthesise()] writes each
#' section as an argument across studies and does not walk through the rows
#' one at a time.
#'
#' @section Checks on each claim:
#' Every study number a claim names is verified against the table, exactly as a
#' `[study N]` marker in finished prose already is, and against the batch the
#' claim was drawn from: a claim may only name studies its call was shown. A
#' number that fails either is dropped and counted in `$dropped`, a claim
#' left with no supporting study is dropped entirely, and a `moderator` naming a
#' column the model was not shown is cleared: it is an invented explanation for
#' a real disagreement. The check also clears a moderator that does not tell the two sides of a
#' contested claim apart by counting: a column the table does not report for
#' the studies on one side, a value reported on both sides, or numbers whose
#' ranges overlap. `$dropped` records each removal, so you can tell a claims
#' table that verification thinned from a thin literature.
#'
#' The study numbers are the same ones [gr_synthesise()] cites, because both
#' derive them from one function. A claim resting on study 3 and a sentence
#' citing `[study 3]` point at the same row by construction.
#'
#' @section Corpora too large for one prompt:
#' The studies are batched, and claims are then reconciled across batches in one
#' further call that sees only the text of each claim. Without it a claim holding across
#' the whole corpus comes back once per batch with disjoint support, which reads
#' as several narrow claims instead of one broad one. The reconcile pass may only
#' group claims that already exist: a claim it does not place stays as a claim
#' of its own. If it cannot run (a call or cost limit, a
#' failed or cut-off reply, a reply that is not a list of groups, or more claims
#' than fit one prompt), the claims are kept unmerged, with a warning, and
#' `$unmerged` is `TRUE`.
#'
#' The reconcile pass cannot check meaning. A merged claim keeps one
#' member's wording and the union of every member's studies, so if the model
#' groups two claims that say different things, the studies behind one are
#' listed as supporting the other's wording. `gr_claims()` refuses two such
#' errors by reading words: findings that point different ways, and claims naming
#' different populations (adults, children, adolescents, infants, older
#' people, women, men, students), read from the claim and its scope, are kept
#' apart whatever the reply grouped, with a warning (`gr_claims_kept_apart`)
#' and a `note`. A finding is read on three axes: whether it states no effect
#' ("has no effect on Y", "did not improve Y", "ineffective"), whether it
#' names a benefit or a harm ("improves", "harms"), and whether it names a
#' rise or a fall ("raises", "reduces"). Two findings are kept apart when one
#' states no effect and the other one, or when both speak to the same axis
#' and differ. "Improves depressive symptoms" and "reduces depressive
#' symptoms" stay together, since a fall can be a benefit; for the same
#' reason "improves Y" and "reduces Y" are not told apart. The words are
#' English and the lists short, and a population outside the list is not
#' recognised, so a merge they do not catch is still possible. The merged claim takes the wording of the member most
#' studies support, then the one fewest contradict, then the first in a
#' fixed order, not the longest, so the result does not depend on
#' the order of the table. Its `note` names every other wording it absorbed so
#' that it can be seen, and a group mixing claims of different `kind` is warned
#' about.
#'
#' A batch is limited by the reply as well as by the context window, because the
#' reply names every study it uses: with the default `max_claim_tokens` a batch
#' holds about 30 studies. A batch whose reply is cut off, or whose call fails,
#' is reported with the number of studies it held rather than passed over.
#'
#' @section Direction of effect:
#' A claim's tally is a direction-of-effect count: how many of the studies it
#' names point its way. Each claim carries the exact sign test of that count,
#' the binomial probability of a split at least as uneven if each study were
#' as likely to point either way (`sign_p`, two-sided), and claims are
#' ranked by it, lowest p first, wherever they are ranked (`print()`, and
#' the sentence budget [gr_synthesise()] gives each claim). A two-sided test
#' is as small for a tally against the claim as for one in its favour (1 of
#' 9 gives 0.039, below 5 of 5 at 0.0625), so a claim that more of its
#' studies contradict than support ranks after every other claim, the least
#' contradicted of those first. Ranking by the number of studies would put a
#' contested 3-to-3 claim above an agreed 5-of-5 one.
#' A sign test is weak: with 5 studies or fewer no split, however even or
#' uneven, can reach p < 0.05, and `print()` warns of low power. Read such a
#' tally as a count of directions, not as evidence of an effect or of none.
#' This is vote counting by direction of effect, with the sign test on the
#' direction tally.
#'
#' @section Moderators:
#' A moderator is kept only when it separates a claim's supporting studies
#' from its contradicting ones (see "Checks on each claim"). Kept, it
#' is tested. `fisher_p` is Fisher's exact test, two-sided, of the 2 x 2
#' table of side (supports, contradicts) against which side's values a study
#' has; `min_p` is the smallest p a table with those margins can give. Since a
#' kept moderator splits the studies perfectly, the two are equal: the test
#' says how much a split that clean can show with that few studies. One study
#' on each side gives p = 1, so a 1-vs-1 split is always "exploratory". For the
#' moderators named in `moderators`, `holm_p` adjusts `fisher_p` for their
#' number by Holm's method; an exploratory moderator has none, since the
#' number of columns the model looked through is not known. The writing
#' prompt marks an exploratory moderator as such.
#'
#' These are between-study comparisons of direction, not tests of an
#' interaction on effect sizes. Assess each moderator you rely on against the
#' ICEMAN items for effect modification; harnessr scores none of them, and
#' lists them, with what it
#' reports on each, in the audit report:
#' \itemize{
#'   \item Is the effect modification based on comparison within studies
#'     rather than between them? (Here it is between studies.)
#'   \item Was the moderator specified before the analysis? (`declared`.)
#'   \item Was the direction of the effect modification hypothesised in
#'     advance, and correctly?
#'   \item Does a test for interaction suggest that chance is an unlikely
#'     explanation? (`fisher_p` tests directions only.)
#'   \item Was only a small number of moderators tested, or was the number
#'     allowed for? (`holm_p`, over the declared ones.)
#'   \item For a continuous moderator, were arbitrary cut points avoided?
#'   \item Is the effect modification consistent across related outcomes?
#' }
#'
#' @param extraction A [gr_extract()] result, or a data frame shaped like its
#'   `$table`.
#' @param question The review question. Taken from `protocol` if omitted.
#' @param protocol A [gr_protocol()]; its `question` is used when `question` is
#'   not given.
#' @param client An [hr_client()]. One is built from `model` if omitted.
#' @param model,temperature,max_claim_tokens Passed to the model call.
#'   `max_claim_tokens` is the reply limit for each call, and it also sets how
#'   many studies go into one: about `(max_claim_tokens - 400) / 40`. Raise it
#'   for fewer, larger batches.
#' @param include_unclear Keep rows with nothing extracted. Off by default, the
#'   same as [gr_synthesise()].
#' @param trace An [hr_trace()] to add this stage's calls to, or `NULL`. The
#'   calls are recorded on a trace of the stage's own, returned as `$trace`,
#'   and folded into `trace` when the stage ends, as in [gr_read_many()] and
#'   [gr_synthesise()]. Its requests are held to the governor of `trace`, if
#'   it has one, less what `trace` has already spent (see [hr_governor()]).
#' @param bib Which columns carry bibliographic identity, as in
#'   [gr_synthesise()]: a named list of `citation`, `authors`, `year`, `title`,
#'   `venue`, `doi`. Those columns are withheld from the model, so a claim
#'   cannot attribute a finding to a name, and cannot be moderated by one.
#'   Omitted, only the conventional names are withheld. Pass the same `bib` to
#'   [gr_synthesise()] and [gr_gaps()].
#' @param effort Reasoning effort, or `NULL` (the default) to send none: one
#'   string, or a character vector named by stage, as `effort` in
#'   [gr_read_spec()]. The calls here are labelled `claims.draw` and
#'   `claims.reconcile`, so `c(claims = "high")` covers both. Drawing claims
#'   takes judgement, so a higher effort is likelier to help here than at a
#'   stage that copies values out. The reasoning counts
#'   against the same reply limit, so a high effort can leave a batch's reply
#'   cut off, which is reported as such (`gr_claims_truncated`).
#' @param unverified What the claims prompt does with an extracted value whose
#'   quote did not verify, or that came with no quote (see [gr_extract()],
#'   "Verifying it"). `"exclude"` (the default) leaves it out of the prompt, so
#'   no claim rests on it, and lists it in `$unverified`; `"include"` shows it,
#'   marked unverified with the quote that was given. Either way each value
#'   shown carries its check and its quote. Only a [gr_extract()] result
#'   carries the quotes: a bare table's values are shown as they are, with no
#'   check, and nothing is left out. The default is untested: it follows the
#'   rule that a claim should rest on what the documents were found to say,
#'   and no benchmark has compared the two.
#' @param moderators The columns you expected, before reading, to explain a
#'   disagreement between studies: a character vector of column names, or
#'   `NULL` (the default) for none. A claim's moderator is "declared" when it
#'   is one of these, and is then tested with the others for multiplicity
#'   (Holm). Any other moderator the model names is "exploratory", and so is
#'   any split of one study against one. See "Moderators" below. Naming a
#'   column changes nothing that is sent.
#' @return An object of class `gr_claims`:
#'   \describe{
#'     \item{`claims`}{One row per claim: `claim_id`, `claim`, `kind`,
#'       `moderator`, `moderator_status` (`"declared"`, `"exploratory"` or
#'       NA), `scope`, `n_support`, `n_contradict`, `sign_p`, `low_power`,
#'       `note`. `sign_p` is the exact two-sided sign test of the
#'       claim's direction tally, `n_support` of `n_support + n_contradict`
#'       studies: 5 of 5 gives 0.0625. `low_power` is `TRUE` when the tally is
#'       5 studies or fewer, so that no split of it can reach p < 0.05. See
#'       "Direction of effect" below.}
#'     \item{`support`}{Long: `claim_id`, `study`, `role` (`"supports"` or
#'       `"contradicts"`). Join it to `$studies` to reach documents and quotes.
#'       When the extraction carried its evidence, also `document_id`,
#'       `chunk_ids` and `pages`: where the study's verified values are in its
#'       document (chunk ids and pages comma-joined, or NA).}
#'     \item{`studies`}{The rows the claims were drawn from, numbered.}
#'     \item{`dropped`}{What verification removed, and why.}
#'     \item{`partial`}{`TRUE` when some studies contributed nothing because
#'       their batch was cut off at the reply limit, failed, or was not sent
#'       for a call or cost limit.}
#'     \item{`lost`}{The study numbers of those studies.}
#'     \item{`unmerged`}{`TRUE` when claims from several batches could not be
#'       reconciled, so one finding may appear as more than one claim.}
#'     \item{`hidden`}{The columns withheld from the model as bibliographic.}
#'     \item{`values`}{Each extracted value of the studies, one row per study
#'       and field: `study`, `document`, `field`, `value`, `status`
#'       (`"verified"`, `"unverified"`, `"not reported"`, or `"unknown"` for a
#'       cell in the extraction's `unknown_fields`), `quote` (the
#'       verified quote, else the closest one given, else `NA`), and
#'       `document_id`, `chunk_id` and `page`, where that quote is in the
#'       document. Empty for a bare table, which carries no quotes.}
#'     \item{`moderators`}{One row per claim that names a moderator:
#'       `claim_id`, `moderator`, `declared`, `exploratory`, `n_support` and
#'       `n_contradict` (the studies on each side that report it),
#'       `fisher_p`, `min_p` and `holm_p`. See "Moderators" below.}
#'     \item{`declared`}{The `moderators` named in advance that the model
#'       was shown.}
#'     \item{`categories`}{The categories the extraction's schema declares, a
#'       list by field. [gr_gaps()] reads a cell that holds one, such as
#'       `"not applicable"`, as a value. Empty for a bare table.}
#'     \item{`unverified`}{The unverified values, listed apart: `study`,
#'       `document`, `field`, `value`, `quote` and `shown`, whether the
#'       prompt showed them (`unverified = "include"`).}
#'   }
#' @references
#' Boon, M. H. and Thomson, H. (2021). The effect direction plot revisited:
#' application of the 2019 Cochrane Handbook guidance on alternative
#' synthesis methods. *Research Synthesis Methods*, 12(1), 29-33.
#' \doi{10.1002/jrsm.1458}
#'
#' Campbell, M. and others (2020). Synthesis without meta-analysis (SWiM) in
#' systematic reviews: reporting guideline. *BMJ*, l6890.
#' \doi{10.1136/bmj.l6890}
#'
#' Schandelmaier, S. and others (2020). Development of the Instrument to
#' assess the Credibility of Effect Modification Analyses (ICEMAN) in
#' randomized controlled trials and meta-analyses. *Canadian Medical
#' Association Journal*, 192(32), E901-E906. \doi{10.1503/cmaj.200077}
#' @seealso [gr_outline()] to derive sections from these claims,
#'   [gr_synthesise()] to write from them, [gr_gaps()] for what they do not
#'   cover, [gr_protocols()] for the `claims` schema they want as input
#' @export
#' @examples
#' tab <- data.frame(
#'   document = c("a.pdf", "b.pdf"), status = "ok", duplicate_of = NA_character_,
#'   n_filled = 2L, n_unverified = 0L, conflicts = NA_character_,
#'   design = c("randomised trial", "cross-sectional"),
#'   finding = c("supports", "contradicts"), stringsAsFactors = FALSE)
#'
#' cl <- hr_mock_client(function(messages, params) paste0(
#'   '{"claims":[{"claim":"The effect appears in trials but not in surveys.",',
#'   '"kind":"finding","supported_by":[1],"contradicted_by":[2],',
#'   '"moderator":"design","scope":"one trial, one survey"}]}'))
#'
#' cm <- gr_claims(tab, question = "Does it work?", client = cl)
#' cm$claims[, c("claim", "moderator", "n_support", "n_contradict")]
#' cm$support
gr_claims <- function(extraction, question = NULL, protocol = NULL, client = NULL,
                      model = NULL, temperature = NULL, max_claim_tokens = 1600L,
                      include_unclear = FALSE, trace = NULL, bib = NULL, effort = NULL,
                      unverified = c("exclude", "include"), moderators = NULL) {
  unverified <- match.arg(unverified)
  if (!is.null(moderators) && (!is.character(moderators) || anyNA(moderators))) {
    gr_abort("`moderators` must be NULL or a character vector of column names.",
             class = "gr_bad_setting")
  }
  if (inherits(extraction, "gr_extraction")) gr_validate_extraction(extraction)
  tab <- if (inherits(extraction, "gr_extraction")) extraction$table else extraction
  if (!is.data.frame(tab) || !nrow(tab)) {
    gr_abort("`extraction` must be a gr_extraction, or a data frame shaped like its $table.",
             class = "gr_no_studies")
  }
  if (!is.null(protocol)) {
    if (!inherits(protocol, "gr_protocol")) {
      gr_abort("`protocol` must come from gr_protocol().", class = "gr_bad_protocol")
    }
    check_protocol_edited(protocol, "draw claims against it")
    if (is.null(question)) question <- protocol$question
  }
  # Labelled UTF-8 here, where it enters. Under a non-UTF-8 locale a question
  # typed in a script is UTF-8 bytes marked "unknown"; it is kept on the
  # result, and gr_outline() and gr_synthesise() paste it to labelled text,
  # which paste() answers by escaping it to "<c3><a9>".
  if (is.character(question)) question <- mark_utf8(question)
  if (!is_nonblank(question)) {
    gr_abort(paste0("`question` must be a non-empty string. A claim is a statement about the ",
                    "literature RELATIVE TO a question, and without one there is nothing for a ",
                    "study to support or contradict."),
             class = "gr_no_question")
  }

  used <- synth_studies(tab, include_unclear)
  client <- client %||% hr_client(model = model %||% hr_options("model"))
  # This function's own default, range check and name, not gr_read_spec()'s;
  # and the budget reserves what the spec settled on. Passed through raw, an NA
  # reached hr_budget() as the output reserve while the spec said 1500.
  max_claim_tokens <- clamp_warn(na_default(max_claim_tokens, 1600L, "max_claim_tokens"),
                                 16, 1e6, "max_claim_tokens")
  spec <- gr_read_spec("stuff", model = model, temperature = temperature,
                       max_answer_tokens = max_claim_tokens, effort = effort)
  # One model for the batch sizing and the requests. Left NULL, hr_budget()
  # sized batches for hr_options("model") while hr_call() asked the client's.
  spec <- resolve_read_model(spec, client)
  ran <- function(x) {
    attr(x, "settings") <- stage_settings(
      list(model = spec$model, effort = effort, temperature = temperature,
           max_claim_tokens = max_claim_tokens, include_unclear = include_unclear,
           unverified = unverified, moderators = moderators),
      client = client, prompts = c("claims_system", "reconcile_system"))
    x
  }
  # The rule every corpus stage follows (as_parent_trace()): a given trace is
  # the parent this stage's accounting is folded into, and the stage records on
  # a trace of its own. Recording on the given trace charged an earlier stage's
  # calls against this one's call limit, so claims drawn after a large
  # screening came back empty and marked partial, and `$trace` reported the
  # whole review's cost as the claims'.
  parent <- as_parent_trace(trace)
  # Held to the parent's governor, less what the parent has spent, as in
  # gr_read_many() and gr_synthesise(). Without it the stage read the limits
  # from hr_options() and a governor's allowed models, spending limit and
  # token limit did not hold for its requests.
  trace <- hr_trace(meta = list(stage = "claims", question = question,
                                studies = nrow(used)),
                    governor = fork_governor(parent))
  # Each request is the draw of the run the parent is (trace_inherit_draw()).
  trace_inherit_draw(trace, parent)
  # on.exit, so calls made before an error still reach the parent.
  if (!is.null(parent)) on.exit(trace_absorb(parent, trace), add = TRUE)

  # Same withholding as the write-up: a model that can see who wrote a study
  # will attribute to the name rather than to the number, and a claim attributed
  # to a name is checked by nothing. With the write-up's `bib` too: without it a
  # `first_author` column reached this model, came back inside claim text and as
  # a moderator, and gr_synthesise(bib =) then pasted both into a prompt whose
  # studies block had withheld that column.
  hidden <- unlist(bib_columns(used, bib), use.names = FALSE)
  # Each value with its check and quote, and the unverified ones left out
  # unless asked for: a claim about the literature should rest on what the
  # documents were found to say. `shown` is the table as the model saw it, and
  # what a moderator is checked against.
  values <- value_status(extraction, used, study_fields(used, hide = hidden))
  withheld <- withheld_values(values, identical(unverified, "exclude"))
  shown <- blank_withheld(used, withheld)
  rendered <- render_studies(used, hide = hidden, values = values, withhold = withheld)
  # A moderator declared in advance must be a column the model is shown; one
  # that is not could never be named, and would read as tested and absent.
  declared <- unique(as.character(moderators))
  stray <- setdiff(declared, study_fields(used, hide = hidden))
  if (length(stray)) {
    gr_warn(sprintf(paste0("`moderators` names %s, which %s not a column the claims model is ",
                           "shown, so no claim can name %s; %s ignored."),
                    paste0("'", stray, "'", collapse = ", "),
                    if (length(stray) == 1L) "is" else "are",
                    if (length(stray) == 1L) "it" else "them",
                    if (length(stray) == 1L) "it is" else "they are"),
            class = "gr_moderator_unknown")
    declared <- setdiff(declared, stray)
  }
  # "never": claims_batch() sends the question once.
  overhead <- prompt_overhead(question, .gr_prompts$claims_system, "never")
  bud <- hr_budget(spec$model, reserve_output = spec$max_answer_tokens, overhead = overhead)
  # Sized by what comes BACK as well as by what goes in. The reply names every
  # study it uses and carries a claim, a scope and a moderator per claim, so it
  # grows with the batch while `max_claim_tokens` stays where it is. Sized by the
  # input window alone, a 128k model put 300 studies in one call with a
  # 1600-token reply; the JSON was cut off, did not parse, and every study in
  # the batch contributed nothing.
  # A study every one of whose values was left out shows the model a number
  # and nothing else, and a claim could cite it for anything. It is not sent;
  # a claim naming it is then dropped as naming a study its batch was not shown.
  sendable <- which(grepl("\n[^\n]", rendered))
  if (length(sendable) < nrow(used)) {
    gr_msg(sprintf(paste0("%d study/studies not shown to the claims model: every value of each ",
                          "was unverified and left out (see `$unverified`)."),
                   nrow(used) - length(sendable)))
  }
  groups <- synth_batches(rendered[sendable], bud$input, max_n = claims_per_batch(bud$output))
  index <- lapply(attr(groups, "index"), function(ix) sendable[ix])

  fields <- if (inherits(extraction, "gr_extraction")) extraction$fields
  raw <- list()
  not_sent <- 0L
  unsent <- integer(0)
  failed <- integer(0)
  cut_off <- integer(0)
  for (g in seq_along(groups)) {
    if (length(groups) > 1L) gr_msg(sprintf("Claims from batch %d of %d.", g, length(groups)))
    b <- claims_batch(groups[[g]], question, client, spec, trace, shown = used$study[index[[g]]])
    # A batch a limit stopped is not a batch the model found nothing in.
    if (identical(b$status, "not_sent")) {
      not_sent <- not_sent + 1L
      unsent <- c(unsent, g)
      next
    }
    if (identical(b$status, "cut_off")) cut_off <- c(cut_off, g)
    if (identical(b$status, "failed")) failed <- c(failed, g)
    raw[[g]] <- b$rows
  }
  if (not_sent > 0L) {
    gr_warn(sprintf(paste0("%d of %d batch(es) of studies were not sent: the run reached its %s. ",
                           "The studies in them contribute no claims. Raise the limit and run ",
                           "gr_claims() again."),
                    not_sent, length(groups), cap_name(trace)),
            class = "gr_claims_capped")
  }
  # A batch that was sent and came back with nothing usable. With one batch this
  # was only "every call failed"; with several, the survivors' claims hid the
  # loss entirely, and a review was written from the leftover batch.
  lost <- c(cut_off, failed)
  # The studies that contributed nothing, on the result as well as in the
  # warnings: a claims table missing a third of the corpus otherwise looks
  # exactly like a complete one to anything that reads it later.
  lost_studies <- sort(used$study[unlist(index[c(unsent, lost)], use.names = FALSE)])
  lost_msg <- if (!length(lost)) NULL else sprintf(paste0(
    "%d of %d batch(es) of studies, holding %d of %d studies, returned nothing usable (%s), ",
    "so those studies contribute no claims."),
    length(lost), length(groups), length(unlist(index[lost])), nrow(used),
    paste(c(if (length(cut_off)) sprintf(paste0(
              "%d cut off at the %d-token reply limit before the JSON closed; raise ",
              "`max_claim_tokens`"), length(cut_off), spec$max_answer_tokens),
            if (length(failed)) sprintf("%d call(s) failed", length(failed))),
          collapse = "; "))
  got <- do.call(rbind, raw[!vapply(raw, is.null, logical(1))])
  if (is.null(got) || !nrow(got)) {
    gr_warn(paste0("No claims came back. ",
                   if (!length(groups)) paste0(
                     "No study was sent: every value was unverified and left out of the ",
                     "prompt; `unverified = \"include\"` shows them, marked. ")
                   else if (not_sent == length(groups)) sprintf("No batch was sent: the run had reached its %s. ",
                                                           cap_name(trace))
                   else if (length(lost)) paste0(lost_msg, " ")
                   else "The model returned none. ",
                   "There is nothing for gr_outline() or gr_synthesise(claims = ) to work from."),
            class = "gr_no_claims")
    return(ran(new_claims(empty_claim_rows(), used, question, empty_dropped(), trace, lost_studies,
                      hidden = hidden, values = values, unverified = unverified,
                      declared = declared, fields = fields)))
  }
  if (length(lost)) {
    gr_warn(lost_msg, class = if (length(cut_off)) c("gr_claims_truncated", "gr_claims_batch_failed")
                              else "gr_claims_batch_failed")
  }

  # The columns the model was SHOWN, not every column in the table. The moderator
  # check used the reserved-field list, which leaves the bibliographic columns
  # in. A claim could then name `year` as the moderator of a disagreement, be
  # accepted, and carry an explanation drawn from a column render_studies()
  # withheld precisely so it could not be used. An invented explanation for a
  # real disagreement is the most convincing error this layer can make.
  checked <- claims_verify(got, shown, cols = study_fields(used, hide = hidden), fields = fields)
  if (!nrow(checked$claims)) {
    gr_warn(paste0("Every claim was dropped in verification; see `$dropped`. The usual cause is ",
                   "a model citing study numbers that are not in the table."),
            class = "gr_no_claims")
    return(ran(new_claims(empty_claim_rows(), used, question, checked$dropped, trace, lost_studies,
                      hidden = hidden, values = values, unverified = unverified,
                      declared = declared, fields = fields)))
  }
  # Claims can repeat only across batches that returned some.
  final <- if (sum(vapply(raw, function(r) NROW(r) > 0L, logical(1))) > 1L) {
    claims_reconcile(checked$claims, question, client, spec, trace)
  } else checked$claims
  # A merge changes which studies sit on each side of a claim, so a moderator
  # that told a member's two sides apart may not tell the merged claim's apart.
  # Checked again on what is actually returned.
  again <- claims_moderators(final, shown, fields)
  # Each moderator kept, tested: declared in advance or exploratory, with the
  # Fisher p of its split and the smallest p its margins allow.
  tests <- moderator_tests(again$claims, shown, declared, fields)
  again$claims$moderator_status <- moderator_status(again$claims, tests)
  ran(new_claims(again$claims, used, question, rbind(checked$dropped, again$dropped), trace,
             lost_studies, hidden = hidden, unmerged = isTRUE(attr(final, "unmerged")),
             values = values, unverified = unverified, declared = declared, moderators = tests,
             fields = fields))
}

#' What a claims reply costs, for sizing batches by it.
#'
#' A base for the JSON around the claims plus a share per study: each study is
#' named at least once, and every few studies carry a claim sentence, a scope
#' and a moderator. Deliberately generous. A batch too large for its reply is
#' lost whole, while a batch smaller than it needed to be costs one more call.
#' @noRd
.gr_claims_reply_tokens <- c(base = 400L, per_study = 40L)

#' How many studies one claims call can take and still answer in `reply` tokens.
#' @noRd
claims_per_batch <- function(reply) {
  max(1L, as.integer(floor((reply - .gr_claims_reply_tokens[["base"]]) /
                             .gr_claims_reply_tokens[["per_study"]])))
}

#' What a reconcile reply for `n` claims can take: every claim number once, with
#' its comma and the brackets of its group. About two tokens a claim; six, to be
#' generous, since a reply cut off here leaves every claim unmerged.
#' @noRd
reconcile_reply_tokens <- function(n) {
  as.integer(200L + 6L * n)
}

#' What went wrong with a call that returned nothing usable, as a phrase
#' following "the ... call".
#'
#' Three causes that need three different remedies. hr_call() shrinks the reply
#' to whatever the context window leaves after the prompt, so a long prompt is
#' cut off below the limit it asked for, and "raise the limit" was advice that
#' could not help. `knob` names the argument that raises `cap`. `problem` is
#' gr_call_json()'s reason for refusing a reply that did arrive, which says
#' what to look at where "failed" alone does not.
#' @noRd
call_failure <- function(result, messages, model, cap, knob, problem = NULL) {
  if (reply_cut_off(result)) {
    info <- hr_model_info(model)
    prompt <- sum(hr_count_tokens(vapply(messages, function(m) as_chr1(m$content), character(1))))
    room <- as.integer(info$context_window - prompt - 32L)
    if (room < min(cap, info$max_output)) {
      return(sprintf(paste0("stopped short: its %d-token prompt left about %d tokens for the ",
                            "reply in '%s''s %d-token context window"),
                     prompt, max(room, 0L), as_chr1(model), as.integer(info$context_window)))
    }
    return(sprintf("stopped at the %d-token reply limit (raise %s)",
                   as.integer(min(cap, info$max_output)), knob))
  }
  if (isTRUE(result$incomplete)) {
    return(sprintf("was ended early by the provider (finish reason '%s')",
                   substr(as_chr1(result$finish_reason), 1L, 40L)))
  }
  # After the cut-off test: a reply stopped at the cap is also not JSON, and
  # the remedy for it is the limit, not the schema.
  if (isTRUE(result$ok) && length(problem)) {
    problem <- as_chr1(problem)
    return(if (problem %in% c("not JSON", "not an object")) "returned a reply that was not a JSON object"
           else sprintf("returned a reply that does not fit its schema (%s)",
                        substr(problem, 1L, 200L)))
  }
  err <- as_chr1(result$error, "")
  if (nzchar(err)) sprintf("failed (%s)", substr(err, 1L, 200L)) else "failed"
}

#' One claims call over one batch of studies.
#'
#' Returns the rows and how the call went: "ok" (which may be no claims at
#' all), "cut_off" (the reply stopped at the limit and the JSON never closed) or
#' "failed". The caller has to tell those apart, because a batch the model
#' found nothing in and a batch whose answer was lost look identical as rows.
#' `shown` is the study numbers in the batch, which is what its claims may cite.
#' @noRd
claims_batch <- function(block, question, client, spec, trace, shown = NULL) {
  res <- gr_call_json(client, list(
    list(role = "system", content = .gr_prompts$claims_system),
    list(role = "user", content = paste0("Review question: ", question)),
    list(role = "user", content = paste0("<studies>\n", paste(block, collapse = "\n\n"),
                                         "\n</studies>"))
  ), schema = .gr_claims_schema, schema_name = "claims", model = spec$model,
     max_output = spec$max_answer_tokens, temperature = spec$temperature,
     trace = trace, label = "claims.draw", effort = spec$effort)
  if (is_refused(res$result)) return(list(rows = NULL, status = "not_sent"))
  if (!isTRUE(res$ok)) {
    return(list(rows = NULL, status = if (reply_cut_off(res$result)) "cut_off" else "failed"))
  }
  rows <- claim_rows(json_field(res$value, "claims", scalar = FALSE))
  if (!is.null(rows) && !is.null(shown)) rows$.shown <- rep(list(as.integer(shown)), nrow(rows))
  list(rows = rows, status = "ok")
}

#' Normalise whatever jsonlite made of the reply into a flat frame.
#'
#' `simplifyVector = TRUE` is not type-stable for an array of arrays: with equal
#' lengths it produces a matrix, with unequal lengths a list, and with a single
#' element a bare vector. A caller that assumes any one of those is broken by the
#' other two, and the failure is silent: the ids come out transposed or
#' recycled rather than absent.
#' @noRd
as_id_list <- function(x, n) {
  out <- rep(list(integer(0)), n)
  if (is.null(x) || !n) return(out)
  pick <- function(v) {
    v <- suppressWarnings(as.integer(unlist(v, use.names = FALSE)))
    v <- v[!is.na(v)]
    unique(v)
  }
  if (is.matrix(x)) {
    for (i in seq_len(min(n, nrow(x)))) out[[i]] <- pick(x[i, ])
    return(out)
  }
  if (is.list(x)) {
    for (i in seq_len(min(n, length(x)))) out[[i]] <- pick(x[[i]])
    return(out)
  }
  # One id per claim, arriving as a plain vector.
  v <- suppressWarnings(as.integer(x))
  for (i in seq_len(min(n, length(v)))) out[[i]] <- if (is.na(v[i])) integer(0) else v[i]
  out
}

#' @noRd
claim_rows <- function(x) {
  # Exact reads throughout: this is a model's reply, and `$` let `claim_draft`
  # answer for `claim` and `headings` answer for `heading`. A key the schema
  # never defined produced a real row.
  fx <- function(o, nm) o[[nm, exact = TRUE]]
  if (is.null(x)) return(NULL)
  # A single claim can arrive as a bare named list rather than a one-row frame.
  if (!is.data.frame(x) && is.list(x) && !is.null(names(x))) x <- list(x)
  # Anything else the reply might be. A JSON array of strings parses to a list
  # of CHARACTERS, and `e$claim` on a character vector is an error, not a miss:
  # `$ operator is invalid for atomic vectors` came out of gr_claims() as a crash
  # rather than as "no claims came back". A bare vector reached the frame branch
  # and died in rep(NA, nrow(x)) on a NULL nrow.
  if (!is.data.frame(x) && !is.list(x)) return(NULL)
  if (is.list(x) && !is.data.frame(x)) {
    x <- x[vapply(x, function(e) is.list(e) && !is.null(names(e)), logical(1))]
    if (!length(x)) return(NULL)
    flat <- lapply(x, function(e) list(
      claim = as_chr1(fx(e, "claim")), kind = as_chr1(fx(e, "kind"), "finding"),
      moderator = as_chr1(fx(e, "moderator"), NA_character_), scope = as_chr1(fx(e, "scope"), NA_character_),
      supported_by = list(as_id_list(list(fx(e, "supported_by")), 1L)[[1]]),
      contradicted_by = list(as_id_list(list(fx(e, "contradicted_by")), 1L)[[1]])))
    x <- do.call(rbind, lapply(flat, function(e) data.frame(
      claim = fx(e, "claim"), kind = fx(e, "kind"), moderator = fx(e, "moderator"), scope = fx(e, "scope"),
      stringsAsFactors = FALSE)))
    sup <- lapply(flat, function(e) fx(e, "supported_by")[[1]])
    con <- lapply(flat, function(e) fx(e, "contradicted_by")[[1]])
  } else {
    n <- nrow(x)
    sup <- as_id_list(fx(x, "supported_by"), n)
    con <- as_id_list(fx(x, "contradicted_by"), n)
    # `%||%` on `claim` as well as the rest: a reply in which NO object carries
    # it gave vapply() a NULL, which is character(0), and data.frame() then died
    # with "arguments imply differing number of rows: 0, 2" instead of warning
    # that no claims came back.
    x <- data.frame(claim = vapply(fx(x, "claim") %||% rep(NA, n), as_chr1, character(1),
                                   USE.NAMES = FALSE),
                    kind = vapply(fx(x, "kind") %||% rep("finding", n), as_chr1, character(1),
                                  USE.NAMES = FALSE),
                    moderator = vapply(fx(x, "moderator") %||% rep(NA, n), as_chr1, character(1),
                                       USE.NAMES = FALSE),
                    scope = vapply(fx(x, "scope") %||% rep(NA, n), as_chr1, character(1),
                                   USE.NAMES = FALSE),
                    stringsAsFactors = FALSE)
  }
  if (is.null(x) || !nrow(x)) return(NULL)
  x$moderator[!nzchar(x$moderator)] <- NA_character_
  x$scope[!nzchar(x$scope)] <- NA_character_
  x$.support <- sup
  x$.contradict <- con
  # A claim with no text is not a claim. It used to survive to claims_verify(),
  # which drops it only if it also has no supporting study. So an entry that
  # was all ids and no sentence became a row in `$claims` with an empty claim,
  # and gr_outline() then wrote a section arguing it. outline_rows() has always
  # dropped blank headings; this is the same rule one file over.
  x <- x[nzchar(trimws(fx(x, "claim"))), , drop = FALSE]
  if (!nrow(x)) return(NULL)
  x
}

#' Group claims that say the same thing, across batches.
#'
#' The model is shown the claim texts only (no studies, no numbers to cite),
#' so it cannot invent a claim here, and every study a merged claim names was
#' verified before this ran. It can still group badly: a group's support
#' is the union of its members', under one member's wording, so two claims
#' that say different things grouped together list each other's studies as
#' support. Nothing here can check meaning, so the merged claim's `note` names
#' every other wording it absorbed, and a group mixing kinds is warned about.
#' A claim the reply fails to place keeps its own group, because dropping one
#' silently is the failure this whole file is built to avoid.
#'
#' Whenever the claims come back unmerged for a reason other than "nothing to
#' merge", the result carries `attr(, "unmerged") = TRUE`, which gr_claims()
#' records on the object.
#' @noRd
claims_reconcile <- function(claims, question, client, spec, trace) {
  n <- nrow(claims)
  if (n < 2L) return(reindex_claims(claims))
  unmerged <- function(why, class = "gr_claims_unmerged") {
    gr_warn(sprintf(paste0("Claims from different batches were not merged: %s, so one finding can ",
                           "appear as more than one claim."), why),
            class = class)
    out <- reindex_claims(claims)
    attr(out, "unmerged") <- TRUE
    out
  }
  listed <- paste(sprintf("%d. %s", seq_len(n), claims$claim), collapse = "\n")
  # Sized by the claims, as the draw is sized by its studies: the reply names
  # every claim once, so a fixed limit cut off the reply for a large corpus and
  # every claim came back unmerged. hr_call() clamps it to what the model can emit.
  cap <- max(as.integer(spec$max_answer_tokens), reconcile_reply_tokens(n))
  msgs <- list(
    list(role = "system", content = .gr_prompts$reconcile_system),
    list(role = "user", content = paste0("Review question: ", question)),
    list(role = "user", content = paste0("<claims>\n", listed, "\n</claims>")))
  res <- gr_call_json(client, msgs, schema = .gr_reconcile_schema, schema_name = "claim_groups",
                      model = spec$model, max_output = cap, temperature = spec$temperature,
                      trace = trace, label = "claims.reconcile", effort = spec$effort)
  if (is_refused(res$result)) {
    return(unmerged(sprintf("the run reached its %s", cap_name(trace)), class = "gr_claims_capped"))
  }
  if (!isTRUE(res$ok)) {
    # Said, as the capped case above is. Batches sized by their reply make this
    # pass the normal route for a large corpus, and its reply names every claim.
    return(unmerged(sprintf("the reconcile call %s", call_failure(res$result, msgs, spec$model, cap,
                                                                  "`max_claim_tokens`",
                                                                  res$problem))))
  }

  raw <- json_field(res$value, "groups", scalar = FALSE)
  # A flat array, `{"groups":[1,2,3]}`, is not one group of three: it is a reply
  # that ignored the schema. gr_call_json() now refuses such a reply, so this
  # guards only against the schema and this reader drifting apart. Read as one
  # group it merged every claim into the longest one's wording and handed it
  # every study, opposite findings included. Equal-length groups arrive as a
  # matrix and ragged ones as a list, so a bare vector is only ever this.
  if (!is.null(raw) && !is.list(raw) && !is.matrix(raw)) {
    return(unmerged("the reconcile reply was a flat list of numbers, not a list of groups"))
  }
  g <- as_id_list(raw, if (is.matrix(raw)) nrow(raw) else length(raw))
  # Defence in depth, not load-bearing: `claims[c(1, 99), ]` yields a row of NAs
  # rather than an error, and the merge below happens to absorb it: nchar(NA)
  # loses to any real claim text and NULL support unions to nothing. Mutating
  # this line away changes no output today. It stays because the next change to
  # the merge would not be so lucky, and because a reply naming a claim that was
  # never listed should not reach that code at all.
  g <- lapply(g, function(v) v[v >= 1L & v <= n])
  g <- g[vapply(g, length, integer(1)) > 0L]
  # A claim in two groups would be merged twice and counted twice.
  seen <- integer(0)
  clean <- list()
  for (v in g) {
    v <- setdiff(v, seen)
    if (!length(v)) next
    seen <- c(seen, v)
    clean[[length(clean) + 1L]] <- v
  }
  missed <- setdiff(seq_len(n), seen)
  if (length(missed)) {
    for (i in missed) clean[[length(clean) + 1L]] <- i
    gr_msg(sprintf("%d claim(s) were not placed by the reconcile pass and kept their own group.",
                   length(missed)))
  }
  # Claims that differ in direction or in population are different claims,
  # whatever the reply grouped: "improves Y in adults" and "does not improve Y"
  # or "improves Y in children" cannot share one wording. Enforced here, by
  # counting words, since the prompt saying so did not stop a merge.
  apart <- list()
  parts <- lapply(clean, function(v) {
    sp <- claim_split_group(claims, v)
    if (length(sp) > 1L) apart[[length(apart) + 1L]] <<- sp
    sp
  })
  clean <- unlist(parts, recursive = FALSE)
  kept_apart <- rep(NA_character_, n)
  for (sp in apart) {
    for (k in seq_along(sp)) {
      others <- unlist(sp[-k], use.names = FALSE)
      kept_apart[sp[[k]]] <- sprintf("kept apart from %s: differs in direction or population",
                                     paste(sprintf("'%s'", claims$claim[others]), collapse = "; "))
    }
  }
  if (length(apart)) {
    gr_warn(sprintf(paste0("The reconcile pass grouped claims that differ in direction or in ",
                           "population; %d group(s) were split so that each says one thing. ",
                           "Their `note` names the claims they were kept apart from."),
                    length(apart)),
            class = "gr_claims_kept_apart")
  }
  # A finding, a method and a gap cannot "say the same thing"; a group mixing
  # them is the model grouping by topic, and the merged claim keeps one kind.
  mixed <- vapply(clean, function(v) length(unique(claims$kind[v])) > 1L, logical(1))
  if (any(mixed)) {
    gr_warn(sprintf(paste0("The reconcile pass merged claims of different kinds into %d claim(s); ",
                           "a merged claim keeps one wording and every member's studies. Their ",
                           "`note` names the wordings merged in."), sum(mixed)),
            class = "gr_claims_merged")
  }
  norm <- function(s) lower_text(gsub("[[:space:]]+", " ", trimws(s)))
  merged <- lapply(clean, function(v) {
    # The wording of the member most studies support, not the longest: a
    # longer sentence is not a better-supported one, and the longest wording
    # depended on which batch a study fell in. Ties go to fewer contradicting
    # studies, then to the wording first in a fixed order, so the choice does
    # not depend on the order of the table or of the batches.
    keep <- wording_pick(claims, v)
    first <- claims[v[keep], , drop = FALSE]
    # Every other wording, so a merge can be read back. Without it one claim
    # absorbing an opposite one ("did not improve symptoms" taking in "improved
    # symptoms") left the first claim's studies supporting the second's words,
    # with nothing anywhere to show that a merge had happened.
    others <- claim_sort(claims$claim[v][-keep])
    others <- others[norm(others) != norm(first$claim)]
    absorbed <- if (length(others)) sprintf("merged with: %s", paste(sprintf(
      "'%s'", others), collapse = "; ")) else NULL
    mods <- claim_sort(claims$moderator[v])
    first$moderator <- if (!is.na(claims$moderator[v[keep]])) claims$moderator[v[keep]] else
      if (length(mods)) mods[1] else NA_character_
    sc <- claim_sort(claims$scope[v])
    first$scope <- if (length(sc)) sc[which.max(nchar(sc))] else NA_character_
    sup <- sort(unique(unlist(claims$.support[v], use.names = FALSE)))
    con <- sort(unique(unlist(claims$.contradict[v], use.names = FALSE)))
    # A study that supported one member of this group and contradicted another
    # is a DISAGREEMENT, and the setdiff below files it on the supporting side.
    # Silently: `n_contradict` went 1 -> 0 with nothing in `note`, so a merge
    # manufactured consensus that no study agreed to. The study still belongs on
    # the supporting side, since it does support the merged wording. The reader
    # has to be told, because this is exactly the kind of loss the claims layer
    # exists to make visible.
    flipped <- intersect(con, sup)
    nts <- c(stats::na.omit(claims$note[v]), absorbed, stats::na.omit(kept_apart[v]))
    if (length(flipped)) {
      nts <- c(nts, sprintf(paste0("study %s contradicted a claim merged into this one; ",
                                   "kept as supporting"), paste(flipped, collapse = ", ")))
    }
    first$note <- if (length(nts)) paste(unique(nts), collapse = "; ") else NA_character_
    first$.support <- list(sup)
    first$.contradict <- list(setdiff(con, sup))
    first
  })
  reindex_claims(do.call(rbind, merged))
}

#' The distinct texts of a claims column, without NA, in byte order. A text
#' read from a file may carry no encoding mark, and a radix sort refuses one
#' that comes first and is not ASCII, so the keys are marked and the texts
#' stay as they are.
#' @noRd
claim_sort <- function(x) {
  x <- unique(x[!is.na(x)])
  x[order(to_utf8(x), method = "radix")]
}

#' Which member of a merge group gives the merged claim its wording: the one
#' with the most supporting studies, then the fewest contradicting, then the
#' first in a fixed order of the wordings. A position in `v`.
#' @noRd
wording_pick <- function(claims, v) {
  sup <- lengths(claims$.support[v])
  con <- lengths(claims$.contradict[v])
  key <- lower_text(gsub("[[:space:]]+", " ", trimws(claims$claim[v])))
  order(-sup, con, key, method = "radix")[1]
}

#' Words that say how a claim's effect points, in four lists and a rule for
#' a null finding.
#'
#' A claim is read on three axes, each from its own words, because the words
#' alone cannot say whether a decrease is good: "improves depressive
#' symptoms" and "reduces depressive symptoms" agree, and "improves" and
#' "reduces" cannot be put on one line. `null`: it states no effect ("no
#' effect", "did not improve", "ineffective", "unchanged"). `valence`: benefit
#' (1, "improves", "benefits") or harm (-1, "harms", "worsens", "impairs").
#' `change`: up (1, "raises", "increases", "higher") or down (-1, "reduces",
#' "lowers", "fewer"). A word of either side cancels one of the other, so a
#' text with as many of each is unknown on that axis (NA).
#'
#' A negation makes a null finding when an effect word follows it within two
#' words ("did not significantly improve"), and "no" before a word for an
#' effect, with any words that only qualify it between ("no effect", "no
#' additional benefit"): `.gr_claim_null`, read anywhere in the text but where
#' claim_own_negations() finds that it is about something else. Other wordings
#' of a null finding also describe what came with an effect ("no mood
#' changes"), so claim_null_open() reads them by what stands before them.
#' Neither reads the absence of a harm ("no side effects") as a null finding.
#' @noRd
.gr_claim_negation <- paste0("(?:(?:\\bnot\\b|\\bcannot\\b|n't\\b)(?!\\s+only\\b)|\\bnever\\b|",
                             "\\bfail(?:s|ed|ing)? to\\b|\\bneither\\b|\\bnor\\b)")
.gr_claim_effect_verb <- paste0("(?:improv|benefit|help|reduc|decreas|lower|increas|rais|affect|",
                                "alter|chang|differ|work|enhanc|harm|wors|impair|boost|predict|",
                                "associat|relat|link|influenc|impact|effective|significant|",
                                "protect|declin|diminish|elevat|prevent|shorten|lengthen)")
# The words for an effect that "no" may stand before.
.gr_claim_effect_noun <- paste0("(?:effects?|differences?|changes?|benefits?|improvements?|",
                                "associations?|impacts?|relationships?|reductions?|increases?|",
                                "gains?|advantages?|influence|evidence)\\b")
# Words that only qualify an effect, any number of which may stand between.
.gr_claim_qualifier <- paste0(
  "(?:statistically|clinically|or|and|significant|clear|measurable|meaningful|detectable|",
  "reliable|overall|net|consistent|real|discernible|appreciable|additional|added|extra|further|",
  "between-group|clinical|statistical|important|relevant|substantial|marked|major|notable|",
  "noticeable|apparent|lasting|long-term|short-term|such)")
.gr_claim_null <- c(
  paste0(.gr_claim_negation, "(?:\\s+[\\w-]+){0,2}?\\s+", .gr_claim_effect_verb),
  paste0("\\bno\\s+(?:", .gr_claim_qualifier, "\\s+)*", .gr_claim_effect_noun),
  paste0("\\b(?:ineffective|unchanged|unaffected|unrelated|null|non-?significant|",
         "insignificant|no better|no worse)\\b"))

# The other wordings (claim_null_open()). What may not stand between "no" and
# the effect or between a negation and a comparative: a harm, whose absence is
# no null finding, a trait of the people studied, a second negation, and a
# word that starts another phrase.
.gr_claim_no_null <- paste0(
  "(?!(?:side|adverse\\w*|harm\\w*|unwanted|undesir\\w*|untoward|unintended|negative|toxic\\w*|",
  "deleterious|detriment\\w*|ill|carry-?over|withdrawal|rebound|hangover|bleeding|weight|",
  "sex|gender|age|racial|ethnic|baseline|without|lack\\w*|fail\\w*|loss|doubt|longer|less|fewer|",
  "than|and|but|with|about|that|which|who|while|whereas|despite|to|by|of|for|in|from|at|on|as|",
  "because|due|when|if|until|after|before)\\b)")
.gr_claim_comparative <- "(?:better|worse|higher|lower|greater|longer|shorter|larger|smaller|fewer|less)"
# With a word of any kind between, "gain" and "increase" say too little: "no
# weight gain" is good news.
.gr_claim_null_no <- paste0(
  "\\bno\\s+(?:", .gr_claim_qualifier, "\\s+)*(?:", .gr_claim_no_null, "[\\w-]+\\s+){1,2}?",
  "(?:effects?|differences?|changes?|benefits?|improvements?|associations?|impacts?|",
  "relationships?|reductions?|advantages?|influence)\\b")
.gr_claim_null_not <- c(
  # The comparative ends its phrase, so "not restricted to higher-risk
  # patients" and "could not tolerate higher doses" are not among these.
  paste0(.gr_claim_negation, "(?:\\s+", .gr_claim_no_null, "[\\w-]+){0,3}?\\s+",
         .gr_claim_comparative, "\\b(?=\\s*(?:$|[^\\w\\s-]|(?:than|with|in|for|after|at|among|",
         "under|when|over|by|on|during|between|following|from|if|or|and|nor|overall|either|across|",
         "compared|relative|versus|vs|within|without|per|but|while)\\b))"),
  paste0(.gr_claim_negation, "(?:\\s+[\\w-]+ly)?\\s+(?:produce|give|yield|show|provide|have|achieve|",
         "deliver|offer|cause|bring|lead to|result in)\\s+(?:", .gr_claim_no_null,
         "[\\w-]+\\s+){0,2}?(?:", .gr_claim_comparative, "|rise|fall|drop)\\b"),
  paste0(.gr_claim_negation, "(?:\\s+", .gr_claim_no_null, "[\\w-]+){0,2}?\\s+",
         "(?:rise|fall|drop|grow|deteriorate)\\b",
         "(?!\\s*-?(?:asleep|outs?|ill|pregnant|short|over|behind)\\b)"))
# What a result is compared with, and with it the words that compare or say
# where it was looked for: "no difference from placebo" is the finding itself.
.gr_claim_comparator <- paste0("\\b(?:placebo|controls?|comparators?|comparison|groups|arms|sham|",
                               "(?:usual|standard) care|wait(?:ing)?[ -]?list)\\b")
.gr_claim_compared <- paste0(.gr_claim_comparator,
                             "|\\b(?:between|compared|versus|vs|over|than|relative to|against|",
                             "analys[ie]s|sample|population|trials?|stud(?:y|ies)|follow-up)\\b")
.gr_claim_benefit <- paste0("\\b(?:improv\\w*|benefit\\w*|better|enhanc\\w*|help(?:s|ed|ful)?|",
                            "effective(?:ly|ness)?|protect\\w*|beneficial)\\b")
.gr_claim_harm <- paste0("\\b(?:harm\\w*|wors\\w*|impair\\w*|detriment\\w*|damag\\w*|adversely|",
                         "deteriorat\\w*)\\b")
.gr_claim_up <- paste0("\\b(?:increas\\w*|rais(?:e|es|ed|ing)|rises?|risen|rising|rose|higher|",
                       "boost\\w*|elevat\\w*|grow(?:s|n|ing)?|grew|greater|longer|larger)\\b")
.gr_claim_down <- paste0("\\b(?:decreas\\w*|reduc\\w*|lower(?:s|ed|ing)?|less|fewer|declin\\w*|",
                         "diminish\\w*|drop(?:s|ped|ping)?|fell|falling|shorter|smaller)\\b")

#' Whether a text, the part of a lower-case claim before some point, says that
#' something improved, worsened, rose or fell. Only a verb, a comparative or
#' "a reduction" says so. A noun or a modifier that names what was given does
#' not ("dose reduction", "enhanced feedback", "protective equipment", "higher
#' doses"), nor does an aim ("supplements to boost immunity").
#' @noRd
claim_states_effect <- function(x) {
  change <- "(?:increas|reduc|decreas|rais|elevat|lower|improv|enhanc|boost)ed"
  # "Reduced pain" is a finding, unless another verb follows: "reduced salt was".
  verb <- paste0("\\b(?:was|were|is|are|had|has|have|gave|gives?|did|does|do|show(?:s|ed)?|led|leads?|",
                 "produced?|yielded|offered|provided|made|brought|resulted|met|came)\\b")
  drop <- c(
    paste0("(?<!shown |found |seem |seems |seemed |appear |appears |appeared |tend |tends |tended |",
           "able |likely |lead |leads |led )\\bto\\s+(?:improve|enhance|help|protect|reduce|decrease|",
           "lower|increase|raise|boost|elevate|benefit)\\b"),
    paste0("(?:^|\\b(?:and|or)\\b)\\s*", change, "\\s+(?=[a-z].*", verb, ")"),
    paste0("\\b(?:with|of|the|an?)\\s+", change, "\\s+(?=[a-z])"),
    paste0("(?:^|\\b(?:and|or|with|of|the|an?)\\b)\\s*(?:higher|lower|greater|longer|shorter|larger|",
           "smaller|fewer|less|better)\\s+(?=[a-z])"))
  for (re in drop) x <- gsub(re, " ", x, perl = TRUE)
  states <- c(
    paste0("\\b(?:improve[sd]?|enhance[sd]?|protect(?:s|ed)|help(?:s|ed)|benefit(?:ed|ted)|better|",
           "harmed|worse|worsen(?:s|ed)?|impair(?:s|ed)?|deteriorated?|damaged|increased|raise[sd]?|",
           "rose|risen|boost(?:s|ed)|elevate[sd]?|grew|grown|higher|greater|longer|larger|decreased|",
           "reduce[sd]?|lower(?:s|ed)?|less|fewer|declined|diminish(?:es|ed)?|dropped|fell|fallen|",
           "shorter|smaller)\\b"),
    "\\b(?:was|were|is|are|be|been)\\s+(?:[\\w-]+\\s+)?(?:effective|beneficial|helpful|protective|harmful)\\b",
    # A noun as often as a verb: a verb between a subject and an object.
    paste0("\\w\\s+(?:increases?|decreases?|benefits?|help|protect|harms?|boost|rises?|falls?|drops?|",
           "declines?)\\s+(?!(?:in|of|for|from|with|to|and|or|by|on|at|can|could|may|might|would|will|",
           "was|were|is|are|had|has|have|gave|gives?|did|does|do|show(?:s|ed)?|led|leads?|produced?|",
           "yielded|offered|provided|made|brought|resulted|met|came)\\b)[a-z]"),
    paste0("\\b(?:an?|the)\\s+(?:", .gr_claim_qualifier, "\\s+)*(?:large|small|modest|moderate)?\\s*",
           "(?:improvement|benefit|reduction|decrease|increase|gain|rise|fall|drop|decline)s?\\b"))
  any(vapply(states, grepl, logical(1), x = x, perl = TRUE))
}

#' Whether what follows "with no" in a lower-case claim names something other
#' than the effect stated in `before`: another outcome ("change in weight",
#' "evidence of harm") or a trait ("difference by sex"). A bare effect
#' ("significant difference"), one on an outcome named before, and one that is
#' compared with something is the finding. A harm is another outcome even
#' where the groups are compared on it, when `before` does not name it.
#' @noRd
claim_names_other <- function(before, after) {
  start <- paste0("^\\s+(?:", .gr_claim_qualifier, "\\s+)*")
  # "No evidence of a benefit" is read as "no benefit" is.
  after <- sub(paste0(start, "evidence\\s+(?:of|for)\\s+(?:an?\\s+|any\\s+)?(?=(?:", .gr_claim_qualifier,
                      "\\s+)*", .gr_claim_effect_noun, ")"), " ", after, perl = TRUE)
  # What follows "no effect of" or "no benefit in" is what was given, or to
  # whom, not an outcome.
  head <- paste0(start, "(?:(?:differences?|changes?|improvements?|reductions?|increases?|gains?)",
                 "\\s+(?=(?:in|of|by)\\s)|(?:effects?|impacts?|influence)\\s+(?=on\\s)|",
                 "evidence\\s+(?=of\\s))")
  if (!grepl(head, after, perl = TRUE)) return(FALSE)
  rest <- sub(head, "", after, perl = TRUE)
  rest <- sub("(?s)(?:[,;:.()]|\\b(?:and|but|while|whereas|although)\\b).*$", "", rest, perl = TRUE)
  named <- sub(paste0("(?s)(?:", .gr_claim_compared, ").*$"), "", rest, perl = TRUE)
  words <- function(x) {
    w <- regmatches(x, gregexpr("[[:alnum:]][[:alnum:]-]*", x))[[1]]
    w <- w[!grepl(paste0("^(?:", .gr_claim_qualifier, "|", .gr_claim_effect_noun, ")$"), w, perl = TRUE)]
    substr(setdiff(w, .gr_claim_no_outcome), 1L, 5L)
  }
  named_words <- words(named)
  if (!length(named_words) || any(named_words %in% words(before))) return(FALSE)
  !grepl(.gr_claim_compared, rest, perl = TRUE) ||
    grepl("\\b(?:adverse|side[ -]effects?|harms?|safety|tolerability|toxicity|bleeding|dropouts?)\\b",
          named, perl = TRUE)
}
# Words after "no change in" that name no outcome of their own.
.gr_claim_no_outcome <- c(
  "in", "on", "of", "to", "for", "by", "the", "a", "an", "any", "all", "both", "either", "this",
  "that", "these", "those", "its", "their", "with", "from", "at", "outcome", "outcomes", "result",
  "results", "score", "scores", "response", "efficacy", "effectiveness", "treatment", "treatments",
  "intervention", "interventions", "therapy", "drug", "group", "arm", "patients", "participants",
  "people", "primary", "main", "endpoint", "endpoints", "measure", "measures", "time")

#' A lower-case claim without the negations that are not about its effect,
#' once an effect is stated before them: "with no ..." another outcome or
#' trait (claim_names_other()), and a clause about the people studied ("who
#' could not ..."). "Lowered HbA1c with no change in weight" states an effect;
#' "reduced in both groups with no difference between them" states none. Only
#' the negation is taken out, so one that follows it still counts.
#' @noRd
claim_own_negations <- function(x) {
  people <- paste0("(?:patients|participants|people|persons|individuals|adults|children|women|men|",
                   "those|trials|studies)\\s+(?:that|which)")
  re <- paste0("\\b(?:with|despite)\\s+(?:little or\\s+)?no\\b|",
               "\\b(?:who|whom|whose(?:\\s+[\\w-]+){1,3}?|", people, ")\\s+",
               "(?:(?:could|did|do|does|had|have|has|were|was|are|is|can|would|will|may|might|",
               "should|also|still|previously)\\s+)*(?:not|cannot|never|no|\\w+n't|failed to)\\b")
  at <- gregexpr(re, x, perl = TRUE)[[1]]
  if (at[1] < 0L) return(x)
  # From the last, so the places before it stay as they were found.
  for (k in rev(seq_along(at))) {
    end <- at[k] + attr(at, "match.length")[k]
    before <- substr(x, 1L, at[k] - 1L)
    after <- substr(x, end, nchar(x))
    own <- if (grepl("^(?:with|despite)\\b", substr(x, at[k], end), perl = TRUE)) {
      # "Associated with no change" is the finding, whatever it is a change in.
      grepl("\\b(?:associat\\w*|link\\w*|correlat\\w*|relat\\w*|met|c[ao]me|left)\\s+$", before,
            perl = TRUE) || !claim_names_other(before, after)
    } else {
      grepl(paste0("^\\s+(?:[\\w-]+\\s+)?differ[^,;.]*", .gr_claim_comparator), after, perl = TRUE)
    }
    if (!own && claim_states_effect(before)) x <- paste0(before, "...", after)
  }
  x
}

#' Whether a lower-case claim states no effect in a wording beyond
#' `.gr_claim_null`: "no mood benefit", "did not make sleep better", "was not
#' shorter", "did not rise". Such words also describe what came with an
#' effect, so they count only where no clause before their own states one. In
#' their own clause "gave no mood benefit" is the finding whatever its subject
#' is called, and "improved sleep with no mood changes" is not. When the
#' subject of a negated verb is the effect itself ("the benefit was not
#' smaller in women"), it is there, unless a comparator is named.
#' @noRd
claim_null_open <- function(x) {
  # A clause cut from its sentence: what stood before it is not known.
  if (grepl("^\\s*with\\s+no\\b", x, perl = TRUE)) return(FALSE)
  cut <- paste0("(?s)^.*(?:[,;:.()]|\\b(?:and|but|while|whereas|although|though|because|when|if|where|",
                "unless|until)\\b)")
  gives <- paste0("\\b(?:g[ai]ve|gives|ha[ds]|have|show(?:s|ed)?|produce[sd]?|provide[sd]?|yield(?:s|ed)?|",
                  "offer(?:s|ed)?|found|saw|reported|ma[dk]e|makes|brought|cause[sd]?|conferred|achieved|",
                  "le(?:d|ads?) to|resulted in|associated with|linked to|there (?:is|was|are|were))\\s+$")
  subject <- paste0("\\b(?:benefit|effect|advantage|improvement)s?\\s+(?:$|(?:was|were|is|are|did|does|do|",
                    "has|have|had|could|can|may|might|would|will|of|in|on|for|from|with|at|after|seen|",
                    "found)\\b)")
  for (re in c(.gr_claim_null_no, .gr_claim_null_not)) {
    at <- gregexpr(re, x, perl = TRUE)[[1]]
    for (i in at[at > 0L]) {
      before <- substr(x, 1L, i - 1L)
      own <- sub(cut, "", before, perl = TRUE)
      if (claim_states_effect(substr(before, 1L, nchar(before) - nchar(own)))) next
      came_with <- if (identical(re, .gr_claim_null_no)) {
        !grepl(gives, own, perl = TRUE) && claim_states_effect(own)
      } else {
        grepl(subject, own, perl = TRUE) &&
          !grepl(.gr_claim_comparator, substr(x, i, nchar(x)), perl = TRUE)
      }
      if (!came_with) return(TRUE)
    }
  }
  FALSE
}

#' How a claim's text points, read from its words (see `.gr_claim_null`): a
#' data frame of `null` (logical), `valence` and `change` (1, -1 or NA), one
#' row per text.
#' @noRd
claim_polarity <- function(text) {
  low <- lower_text(as.character(text))
  low[is.na(low)] <- ""
  # "doesn\u2019t", as typeset text and many replies write it.
  low <- gsub("\u2019", "'", low, fixed = TRUE)
  count <- function(re) vapply(gregexpr(re, low, perl = TRUE),
                               function(m) sum(m > 0L), integer(1))
  main <- vapply(low, claim_own_negations, character(1), USE.NAMES = FALSE)
  null <- Reduce(`|`, lapply(.gr_claim_null, function(re) grepl(re, main, perl = TRUE))) |
    vapply(main, claim_null_open, logical(1), USE.NAMES = FALSE)
  axis <- function(up, down) {
    d <- sign(count(up) - count(down))
    out <- as.integer(d)
    out[d == 0] <- NA_integer_
    out
  }
  data.frame(null = null, valence = axis(.gr_claim_benefit, .gr_claim_harm),
             change = axis(.gr_claim_up, .gr_claim_down), stringsAsFactors = FALSE)
}

#' Whether two readings of claim_polarity() can be one claim: not when one
#' states no effect and the other an effect, nor when both name a benefit or
#' a harm and differ, nor when both name a rise or a fall and differ. An axis
#' one of them does not speak to agrees with anything. `a` and `b` are
#' one-row data frames.
#' @noRd
polarity_agree <- function(a, b) {
  if (!identical(a$null, b$null)) return(FALSE)
  if (isTRUE(a$null)) return(TRUE)
  differ <- function(x, y) !is.na(x) && !is.na(y) && x != y
  !differ(a$valence, b$valence) && !differ(a$change, b$change)
}

#' Whether a reading of claim_polarity() says anything about direction.
#' @noRd
polarity_known <- function(p) isTRUE(p$null) || !is.na(p$valence) || !is.na(p$change)

#' The direction a claim's text points, as one number: 0 for a null finding,
#' else its valence (1 benefit, -1 harm), else its change (1 up, -1 down),
#' else NA. A label, for reading and for tests: two claims are compared by
#' polarity_agree(), since "improves symptoms" (1) and "reduces symptoms"
#' (-1) agree.
#' @noRd
claim_direction <- function(text) {
  p <- claim_polarity(text)
  out <- ifelse(p$null, 0L, ifelse(!is.na(p$valence), p$valence, p$change))
  as.integer(out)
}

#' Populations a claim may be about, each with the stems that name it.
#' @noRd
.gr_claim_populations <- list(
  children = paste0("\\b(?:school|pre-?school|grand)?(?:child|children|kids?)\\b|",
                    "\\b(?:paediatric|pediatric|pupils?)\\b"),
  adolescents = "\\b(?:adolescen\\w*|teen\\w*|youth)\\b",
  infants = "\\b(?:infants?|newborns?|neonat\\w*|toddlers?|babies|baby)\\b",
  # "aged 65", not "children aged 6 to 12" or "adults aged 18 to 65".
  older = paste0("\\b(?:older|elderly|geriatric|aged (?:[6-9]\\d|1[0-2]\\d)|",
                 "aged 5\\d (?:years )?(?:and|or) (?:over|above))\\b"),
  adults = "\\badults?\\b",
  women = "\\b(?:women|woman|female|females|(?:school)?girls?|mothers?|pregnan\\w*)\\b",
  men = "\\b(?:men|man|male|males|(?:school)?boys?|fathers?)\\b",
  students = "\\b(?:students?|undergraduates?)\\b")

#' The populations a claim's text and scope name, as the names of
#' `.gr_claim_populations`, sorted. "older adults" is "older" and "adults".
#' @noRd
claim_population <- function(text) {
  low <- lower_text(as.character(text))
  lapply(low, function(x) {
    if (is.na(x)) return(character(0))
    names(.gr_claim_populations)[vapply(.gr_claim_populations, grepl, logical(1), x = x,
                                        perl = TRUE)]
  })
}

#' A reconcile group split so that no two members of a part differ in
#' direction (between two findings) or in population (both naming one, and
#' not the same). Members are placed in a fixed order of their wording, each
#' into the first part it agrees with, so the split does not depend on the
#' order of the table. Returns a list of the parts, as row numbers.
#' @noRd
claim_split_group <- function(claims, v) {
  if (length(v) < 2L) return(list(v))
  v <- v[order(lower_text(gsub("[[:space:]]+", " ", trimws(claims$claim[v]))),
               lengths(claims$.support[v]), method = "radix")]
  pol <- claim_polarity(claims$claim[v])
  pop <- claim_population(paste(claims$claim[v], ifelse(is.na(claims$scope[v]), "",
                                                        claims$scope[v])))
  finding <- claims$kind[v] == "finding"
  agree <- function(i, j) {
    if (finding[i] && finding[j] && !polarity_agree(pol[i, ], pol[j, ])) return(FALSE)
    if (length(pop[[i]]) && length(pop[[j]]) && !identical(pop[[i]], pop[[j]])) return(FALSE)
    TRUE
  }
  parts <- list()
  for (i in seq_along(v)) {
    placed <- FALSE
    for (k in seq_along(parts)) {
      if (all(vapply(parts[[k]], agree, logical(1), j = i))) {
        parts[[k]] <- c(parts[[k]], i)
        placed <- TRUE
        break
      }
    }
    if (!placed) parts[[length(parts) + 1L]] <- i
  }
  lapply(parts, function(p) v[p])
}

#' @noRd
reindex_claims <- function(claims) {
  claims$claim_id <- seq_len(nrow(claims))
  rownames(claims) <- NULL
  claims
}

#' @noRd
empty_claim_rows <- function() {
  out <- data.frame(claim = character(0), kind = character(0), moderator = character(0),
                    scope = character(0), note = character(0), claim_id = integer(0),
                    stringsAsFactors = FALSE)
  out$.support <- list(); out$.contradict <- list()
  out
}
