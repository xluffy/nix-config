---
title: "Spec: Composer Predictions"
date: 2026-12-01
tags:
  - composer
  - composer-predictions
  - prompt-cache
  - ghost-text
  - specification
---

# Spec: Composer Predictions

This spec uses the terms and the common rules in [000-composer-input-assist.md](000-composer-input-assist.md).

## Purpose

Composer Predictions guesses the next message of the user. After each completed turn, the agent sends one more request to the active model. The model writes the message that the user will probably send. The composer shows that message as ghost text in the empty composer. The user accepts it with one key and can edit it before the user sends it.

Each prediction is one more billed request over the full conversation. The usage statistics show this cost.

## User-visible behavior

- The prediction shows only in the main agent view. It does not show when the user views a subagent, because the "user" of a subagent is the parent agent.
- The composer shows the rest of the prediction when all of these conditions are true:
  - The draft has one line (contains no newline).
  - The caret is at the end of the draft.
  - The draft is a strict prefix of a prediction choice (case-sensitive).
  - No completion popup is open.
  - When multiple alternatives exist, the draft is not already equal to an inserted alternative (so accepting `"yes"` does not immediately extend into `"yes, also run tests"` instead of offering the alternatives list).
- Tab or Right (with no active selection) inserts the remaining suffix. The composer does not send the message.
- While a prediction shows, the composer hides its placeholder text and word completion.

**Alternatives.** The setting `composer.predictionAlternatives` (default off) asks for up to 4 distinct messages in the same request:

- The model lists the most probable message first.
- The ghost text shows the first alternative that starts with the draft.
- After the user inserts an alternative (or when the draft matches one of 2+ choices), the ghost text shows `Tab N more`, where `N` is `choices.length - 1`.
- Pressing Tab again opens a popup listing all alternatives with the current one selected.
- `Up`/`Down`/`PageUp`/`PageDown` move the selection; `Escape` closes the popup; `Tab`, `Enter`, or `Right` (at line end with no selection) replaces the full draft with the selected alternative without sending.

## Settings

| Setting                           | Default | Effect of a change                                                                                                         |
| --------------------------------- | ------- | -------------------------------------------------------------------------------------------------------------------------- |
| `composer.predictions`            | on      | Off: cancel the active request and remove the shown prediction. On: takes effect after the next completed turn.            |
| `composer.predictionAlternatives` | off     | Visible only when predictions are on. Off: cancel and remove the shown prediction if it carries more than one alternative. |

## Techniques

### Side-channel request

The agent sends the prediction request as an ephemeral side-channel turn:

- Sends the same system prompt, message history, and tool catalog as the main conversation so the prompt cache stays valid; tools are never executed.
- Appends two per-call messages at the end:
  1. A `developer` reminder stating that this is a side-channel turn with no tools available and instructing the model not to emit tool calls.
  2. The rendered prediction prompt as a `user` message.
- Reuses the main conversation's prompt cache key and parent session id (so provider request controls match the cached prefix).
- Uses a unique routing session id per request so provider-side append-only conversation state is isolated from the main turn, releasing that provider session state in `finally`.
- Aborts if the active model or session changes while preparing the request.
- Never mutates session message history, and strips any `toolCall` blocks from the reply.

### Reasoning effort and output limit

The agent must not alter request parameters that invalidate the prompt cache:

- If the model accepts per-message reasoning effort, request its lowest effort level (`minimizeEffort`).
- Otherwise, keep the session's current reasoning level so the cached prefix still hits.
- Send an output token cap of 4,096 tokens only when all of these hold:
  - The model supports output token limits without changing the cached request.
  - The model does not use budget thinking (`budget` / `anthropic-budget-effort`), or reasoning is disabled for the session (on budget-thinking models, an explicit cap forces thinking off, which would break the cache when the session is thinking).
  - The model does not reason, or reasoning is disabled, or the model supports per-message effort (at full session effort without per-message minimization, thinking could consume the cap and leave no reply).
- Otherwise omit `maxTokens`.

### The prediction prompt

Store the prompt in a static template file (`skip` and optional `choices` template variables). It instructs the model to:

- Write in the user's voice, language, tone, and typical length, judged strictly from messages the user typed themselves.
- Follow up on the latest assistant reply (approve, redirect, ask for the next step, or report a result).
- Write one plain line with no quotes, preamble, or markdown (or up to 4 unnumbered lines of distinct intent in alternatives mode, most likely first).
- Keep each message short, usually under 20 words.
- Never predict relayed messages (e.g., inter-agent `<irc>` blocks or pasted notes headed with a sender name).
- Reply with exactly `NO_PREDICTION` when there is no confident guess.

### Reply processing

First, normalize the raw ephemeral reply:

1. Trim leading and trailing whitespace.
2. Collapse any run of more than 3 identical lines to the first copy followed by a single `[…N×]` marker line.
3. If UTF-8 byte length exceeds 4,096 bytes, truncate on a UTF-8 character boundary and append `\n[…truncated]` so total UTF-8 length is at most 4,096 bytes.

For a single prediction:

1. Strip control characters, collapse each whitespace run to a single space, and trim.
2. Unwrap one outer pair of straight double quotes `"..."`, curly double quotes `“...”`, or backticks `` `...` `` (not single quotes), then trim again.
3. Reject the result if it is empty, contains `NO_PREDICTION`, or exceeds 500 characters.

For alternatives:

1. Split on line breaks, strip leading list markers (`/^\s*(?:[-*•]|\d{1,2}[.)])\s+/`), and drop blank lines.
2. If `NO_PREDICTION` appears before any valid alternative has been accepted, reject the entire reply.
3. Apply the single-prediction normalization to each remaining line (dropping invalid lines).
4. If the first line ends with `:` and more lines follow, drop it as a preamble.
5. Deduplicate by comparing `line.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim()` (or verbatim if that folds to empty, e.g. emoji or `?`).
6. Keep at most 4 distinct lines.

### Validity of a prediction

A prediction is valid only for the conversation state that produced it. Capture with each request:

- the viewed session object,
- the session id,
- the anchor message: the last message in the session that reaches the model, skipping silent advisor cards, entries marked `excludeFromContext`, and eval runtime state snapshots,
- for a restored prediction, the journal entry id and active branch leaf id (rechecking branch membership whenever the active leaf changes).

Each reactive read of `choices` validates these fields and returns `undefined` if any changed.

### Usage records and restore

Each billed attempt is journaled as a `model_usage` entry with:

- purpose `composer-prediction`,
- provider, model, API, token usage, stop reason, error message, duration, and TTFT,
- on `stopReason === "stop"`, an `offered` boolean and (when offered and ≤ 4,000 characters) the normalized reply text (never truncated; omitted if longer).

Do not store the static prompt template. Attach the entry with `parentId` set to the branch leaf when the request started: if the active leaf has not moved, the entry joins the active branch; if the active leaf already moved, store `activeLeafId` on the entry and leave the active leaf untouched. Session usage totals and `/stats` include these records.

On session startup/load, restore the latest journaled prediction without issuing any network call:

1. Check the same preconditions as a new request (setting on, main agent view, not streaming/compacting, empty composer).
2. Walk backward along the active branch from the current leaf.
3. Skip non-context rows (advisor cards, `excludeFromContext`, eval state).
4. Stop on the first real context message, compaction, branch summary, or reset boundary.
5. If a `composer-prediction` usage record is found before stopping, restore it only if:
   - `stopReason === "stop"`,
   - `activeLeafId` is unset (the conversation had not moved on),
   - `completion.offered !== false` (missing `offered` is accepted for legacy records),
   - `completion.reply` is non-empty,
   - if `composer.predictionAlternatives` is off, the trimmed reply contains no newlines (so legacy multi-line records are not misread as one line).
6. Re-parse the stored reply under the current alternatives setting and offer the result.

### Metrics

Record low-cardinality, content-free OpenTelemetry metrics (no-op unless an OTLP metrics provider is registered; never record prompt or prediction text):

| Metric                                                    | Type           | Attributes / Bucket boundaries                                                                                                                               |
| --------------------------------------------------------- | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Requests (`omp.composer.prediction.requests`)             | counter        | `outcome` (`offered`, `skipped`, `stale`, `cancelled`, `timeout`, `error`), `model`, `choices` (when offered)                                                |
| Request duration (`omp.composer.prediction.duration`)     | histogram (ms) | Same attributes; buckets: `[250, 500, 1000, 2000, 3000, 5000, 8000, 12000, 15000, 20000]`                                                                    |
| Predictions shown (`omp.composer.prediction.shown`)       | counter        | `model`, `choices`; counted once on the first frame that paints the ghost                                                                                    |
| Predictions resolved (`omp.composer.prediction.resolved`) | counter        | `result` (`accepted` with 0-based `rank`, or `ignored`), `model`, `choices`; counted once on retirement                                                      |
| Delay to accept (`omp.composer.prediction.accept.delay`)  | histogram (ms) | `model`, `choices`; recorded on accepted retirement (first display → first insert); buckets: `[500, 1000, 2000, 5000, 10000, 30000, 60000, 300000, 1800000]` |

Acceptance rate is `resolved{accepted} / shown`. A prediction accepted before any frame painted it is excluded from both `shown` and `resolved`. If the user inserts one alternative and later switches to another via the popup, `rank` records the last alternative kept while `accept.delay` keeps the delay to the first insert.

## Runtime flow

<!--
```mermaid
flowchart LR
  turn[Turn ends normally] --&gt; checks[Request checks]
  checks --&gt;|fail| stop[No request]
  checks --&gt;|pass| send[Side-channel turn]
  send --&gt; usage[Write usage record]
  send --&gt; reply[Process the reply]
  reply --&gt; valid[Validity check]
  valid --&gt;|stale| drop[Discard]
  valid --&gt;|valid| ghost[Show ghost text]
  ghost --&gt;|Tab or Right| insert[Insert into draft]
  ghost --&gt;|new turn| cancel[Record as ignored]
```
-->

![The runtime flow of Composer Predictions](images/002-composer-predictions-flow.png)

1. The agent turn ends. Continue only if the turn settled as `done`:
   - The user did not interrupt the turn.
   - No automatic retry is pending.
   - The turn produced at least one assistant message and the last assistant message did not end with `error` or `aborted`.
2. Cancel any previous prediction.
3. Verify preconditions (abort if any fails):
   - `composer.predictions` is on.
   - The user is viewing the main agent (not a focused subagent).
   - The session has an active model.
   - The session is neither streaming nor compacting.
   - The composer draft is completely empty (even whitespace skips the billed request).
4. Snapshot validity state ([Validity of a prediction](#validity-of-a-prediction)).
5. Start the ephemeral side-channel turn asynchronously with a 15-second deadline (no debounce, as requests fire at most once per turn).
6. Journal usage:
   - Failed/incomplete attempts are journaled immediately as they arrive.
   - A `stop` attempt is held until reply processing settles so `offered` and normalized `reply` are recorded accurately.
7. Normalize and parse the reply ([Reply processing](#reply-processing)).
8. Settle the request into one outcome:
   - **cancelled**: superseded or cancelled before settlement.
   - **stale**: conversation anchor, session, or view changed before arrival.
   - **skipped**: reply declined (`NO_PREDICTION`) or yielded no usable text.
   - **offered**: stored reactively for the composer to display.
   - **timeout** / **error**: failed silently (logged at debug level only).
9. On the first frame the composer paints the ghost, mark it `shown` and capture `shownAt`.
10. Typing while the request is in flight does not cancel it; when it arrives, the ghost shows if the draft is a strict prefix of a choice.
11. Accepting with Tab or Right inserts the suffix (without sending) and records the accepted `rank` (and `acceptDelayMs` on first accept).
12. Retire and cancel the prediction on any of:
    - a new turn starting,
    - a newer prediction request starting,
    - automatic compaction starting,
    - switching session or focused agent view,
    - turning `composer.predictions` off (or turning `composer.predictionAlternatives` off while a multi-choice prediction is offered),
    - disposing/closing the interactive session.

    Retiring a shown prediction emits its final `resolved` metric (`accepted` with final `rank`, or `ignored`).

## Constants

| Name                           | Value                       |
| ------------------------------ | --------------------------- |
| Skip sentinel                  | `NO_PREDICTION`             |
| Maximum prediction length      | 500 characters              |
| Maximum alternatives           | 4                           |
| Output limit (when cache-safe) | 4,096 tokens                |
| Request deadline               | 15 seconds                  |
| Raw ephemeral reply byte limit | 4,096 bytes                 |
| Journaled reply limit          | 4,000 characters            |
| Model                          | Active model of the session |
