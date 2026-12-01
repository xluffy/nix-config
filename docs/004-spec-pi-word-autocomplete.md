---
title: "Spec: Port Word Autocomplete to Pi"
date: 2026-12-01
tags:
  - pi-extension
  - word-autocomplete
  - ghost-text
  - specification
---

# Spec: Port Word Autocomplete to Pi

This spec defines the architecture deltas to port Word Autocomplete to the Pi coding agent ([earendil-works/pi](https://github.com/earendil-works/pi)). It inherits [001-spec-word-autocomplete.md](001-spec-word-autocomplete.md) and lists only the differences. It uses the terms and the common rules in [000-composer-input-assist.md](000-composer-input-assist.md).

[005-spec-pi-dictionary-autocomplete.md](005-spec-pi-dictionary-autocomplete.md) replaces the N-gram engine of this spec with a dictionary model.

## Feasibility summary

Word Autocomplete can be implemented as a Pi extension without forking Pi:

- Pi lets an extension replace the composer with a custom editor.
- Pi exposes draft text, caret position, key input, and submitted interactive prompts.
- Pi runs on Node.js 22.19+ with no Rust native addon layer, so the engine is implemented in TypeScript.

This specification reflects a source-code study of Pi; no prototype exists yet.

## Pi extension points

| Need                            | Pi extension point                                                                                                                                       |
| ------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Replace the composer            | `ctx.ui.setEditorComponent()` with a subclass of `CustomEditor`                                                                                          |
| Read the draft and the caret    | `getText()`, `getLines()`, `getCursor()`                                                                                                                 |
| Insert an accepted word         | `insertTextAtCursor()`                                                                                                                                   |
| Intercept Tab and Right         | Override `handleInput(data)`                                                                                                                             |
| Detect an open completion popup | `isShowingAutocomplete()`                                                                                                                                |
| Render ghost text               | Override `render()`; locate `CURSOR_MARKER` (from `pi-tui`) in rendered lines                                                                            |
| Learn each submitted prompt     | `input` event (filtering to `source === "interactive"`)                                                                                                  |
| Bootstrap from past prompts     | JSONL session files under `~/.pi/agent/sessions/`, omp `history.db` files (default agent directory and each profile), plus Claude Code / Codex histories |
| Lifecycle hooks                 | `session_start` (start worker, mount editor) and `session_shutdown` (flush snapshot, stop worker)                                                        |

## Changes to the architecture

<!--
```mermaid
flowchart LR
  subgraph pi[Pi process]
    editor[Custom editor]
    provider[Word provider: cache and queue]
    hook[Input event handler]
  end
  subgraph worker[Worker thread]
    ngram[N-gram engine]
  end
  subgraph disk[Local disk]
    history[(Pi sessions, omp, Claude Code, and Codex history)]
    state[(Engine snapshot)]
  end
  editor --&gt; provider
  provider --&gt;|complete| ngram
  hook --&gt;|observe| ngram
  history --&gt;|first start| ngram
  ngram --&gt;|save| state
```
-->

![The architecture of Word Autocomplete in Pi](images/004-pi-word-autocomplete-architecture.png)

| Spec 001 design                                          | Pi design                                                            | Reason                                                                                                                                                      |
| -------------------------------------------------------- | -------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| One shared background service per user                   | One Node.js worker thread per Pi process                             | An extension cannot cleanly own a cross-process daemon; a per-process N-gram engine (~50 MB in Rust; use typed arrays in TS to stay compact) is acceptable. |
| Rust engines on native threads                           | TypeScript engine in a Node.js worker thread                         | Pi has no Rust native layer; the worker keeps the UI thread non-blocking.                                                                                   |
| Prompt history SQLite DB with row-id cursor              | Pi JSONL session files with per-file offset cursors                  | Pi persists prompts in per-session JSONL files.                                                                                                             |
| `sync` RPC after each prompt                             | `input` event sends `observe` directly to the worker                 | Engine lives in-process.                                                                                                                                    |
| Setting values `off`, `auto`, `ngram`, `smollm`, `apple` | First release: `off` and `ngram` (optional future `smollm` via ONNX) | Refer to [Scope of each part](#scope-of-each-part).                                                                                                         |

Unchanged from [001-spec-word-autocomplete.md](001-spec-word-autocomplete.md):

- Prose gate and non-prose mask.
- Word provider (256-entry cache, single active + single queued request, projection while typing through a shown word).
- Tab / Right acceptance and provisional space rules.
- N-gram model, case channel, ranking, `0.15` show threshold, and spelling hygiene.
- Persistence cadence (5-minute debounce, 15-minute max dirty age, plus flush on `session_shutdown`).

## Scope of each part

| Part                                          | Difficulty          | Notes                                                                                                  |
| --------------------------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------ |
| Prose gate and non-prose mask                 | Low                 | Plain TypeScript                                                                                       |
| Word provider                                 | Low                 | Plain TypeScript                                                                                       |
| Ghost text, Tab, Right, and provisional space | Medium              | Depends on Pi editor's internal `render()` output                                                      |
| N-gram engine                                 | Medium–High         | Largest component: model, range trees, case channel, hygiene, and snapshot in TypeScript               |
| Shared background service                     | Out of scope        | Replaced by a per-process worker thread                                                                |
| SmolLM engine + blend                         | High (deferred)     | Requires `onnxruntime-node` or `transformers.js`, 145 MB weights, token healing, and best-first search |
| Apple engine                                  | High (out of scope) | Requires a native Objective-C addon                                                                    |

## Risks

1. **Render-output coupling.** Ghost text injection relies on finding `CURSOR_MARKER`, the fake cursor cell, and trailing padding in `CustomEditor.render()`. Upstream changes to caret rendering can break it; guard with render snapshot tests.
2. **Tab contention.** Pi uses Tab for path completion. Intercept Tab only when ghost text is visible and `isShowingAutocomplete()` is false; delegate all other Tab presses to the base editor.
3. **Wrapped lines.** Show ghost text only when the caret is at line end and the suffix fits within the remaining trailing padding on that rendered line; never wrap ghost text onto a new line.
4. **Query latency.** TypeScript will be slower than Rust's 4–8 µs query time, but the word provider's single-flight queue and projection tolerate higher latency as long as the engine runs in a worker thread.
5. **Asset size.** Bundle the compressed ~2.6 MB web prior as a package asset.

## Ghost text rendering contract

1. Call `super.render()` to obtain the rendered lines.
2. Locate the line containing `CURSOR_MARKER`.
3. Proceed only if the caret is at the end of its logical line (where the fake cursor cell is a styled space).
4. Count the trailing padding spaces after the fake cursor cell.
5. If the ghost text display width exceeds the available trailing padding, return the unmodified base output.
6. Replace the leading spaces of that padding with the dim-styled ghost text while preserving total line width, and return the modified lines.
