---
title: "Spec: Port Word Autocomplete to Pi"
date: 2026-12-02
tags:
  - pi-extension
  - word-autocomplete
  - ghost-text
  - dictionary-model
  - engine-choice
  - specification
---

# Spec: Port Word Autocomplete to Pi

This spec defines the architecture deltas to port Word Autocomplete to the Pi coding agent ([earendil-works/pi](https://github.com/earendil-works/pi)). It inherits [001-spec-word-autocomplete.md](001-spec-word-autocomplete.md) and lists only the differences. It uses the terms and the common rules in [000-composer-input-assist.md](000-composer-input-assist.md).

The current engine is the dictionary model of [005-spec-pi-dictionary-autocomplete.md](005-spec-pi-dictionary-autocomplete.md). Refer to [Current engine](#current-engine). The other sections of this spec describe the N-gram port. They stay as the reference design for a later switch to N-gram.

## Feasibility summary

Word Autocomplete can be implemented as a Pi extension without forking Pi:

- Pi lets an extension replace the composer with a custom editor.
- Pi exposes draft text, caret position, key input, and submitted interactive prompts.
- Pi runs on Node.js 22.19+ with no Rust native addon layer, so the engine is implemented in TypeScript.

This specification comes from a source-code study of Pi. The implementation is in `home-manager/config/pi/extensions/word-autocomplete/`.

## Current engine

The extension uses the dictionary model of [005-spec-pi-dictionary-autocomplete.md](005-spec-pi-dictionary-autocomplete.md). It does not use the N-gram engine, NSSpellChecker, or SmolLM.

| Item               | Current engine                                                                                        |
| ------------------ | ----------------------------------------------------------------------------------------------------- |
| Method             | A bigram model over a fixed English dictionary                                                        |
| Words              | SCOWLv2 size 70, American spelling, approximately 105,000 words                                       |
| Word frequencies   | wordfreq 3.1.1                                                                                        |
| Context            | The previous word (Norvig web bigrams), and the dictionary words earlier in the draft                 |
| Learning           | None. The model does not read the prompt history.                                                     |
| Data on disk       | `config.json` with the on or off choice. Optional `corpus.tsv.gz` from `just pi-corpus`, outside git. |
| Process            | The Pi process. A query takes less than 1 ms, so the extension does not use a worker thread.          |
| Platform           | All hosts. `pi.nix` installs the extension on the macOS hosts and on the x86_64-linux host.           |
| Load time at start | 199 ms                                                                                                |
| Memory             | 71 MB of JavaScript heap                                                                              |
| Time for one query | 147 µs median, 399 µs p90, 844 µs maximum                                                             |

Note: The measurement used Node.js 24.22.2 on the MacBook Pro host, on 2026-12-02. It made 2,000 `complete()` calls with short drafts and 1,700-character drafts.

Known limits:

- The model has no technical words outside SCOWL, such as `kubectl` or `OAuth`. Spec 005 makes this a non-goal.
- The web bigrams rank general English, not coding prompts. For example, `fix the bu` gives `but`, and `write a spec do` gives `don't`.
- The context is one previous word.
- No benchmark measures the keystrokes that this model saves. The replay benchmark of spec 001 does not include it.

### Why not NSSpellChecker

- Pi runs on Node.js with no native layer. A call to AppKit needs a native Objective-C addon or a helper process. [Scope of each part](#scope-of-each-part) rates this part "High (out of scope)".
- NSSpellChecker works on macOS only. The extension also runs on the x86_64-linux host. That host needs the dictionary model in any case.
- The API returns an ordered list with no score. The extension cannot mix the list with the word pairs or the prompt cache.
- With little context, the first word of the list often does not match a coding prompt. For example, `depl` gives `deplorable` before `deployment`.
- It hides a completion when the prefix is a finished word. For example, `the` does not complete to `there`. The current model shows `there` when its score is 0.15 or more.
- A query takes about 2 ms, plus the call to the native layer. A query of the current model takes 147 µs.
- It gives no advantage that the current model needs. Both engines suggest dictionary words only.

This spec does not count a shared vocabulary as a pro of NSSpellChecker. This setup does not use the macOS user dictionary.

### Why not SmolLM

- It needs a 147 MB download, `onnxruntime-node` or `transformers.js`, a tokenizer, token healing, and a best-first search. [Scope of each part](#scope-of-each-part) rates this part "High (deferred)".
- Pi has no shared background service. Thus each Pi process loads its own copy of the 145 MB weights. The current model uses 71 MB of heap.
- It has no dictionary check. It can suggest a word with a spelling error. This breaks the first goal of spec 005: every ghost text is a correctly spelled word.
- Its prompt memory keeps recent prompts in `memory.json`. This breaks the second goal of spec 005: the extension writes no data from the prompts to disk.
- The x86_64-linux host has no Metal GPU. On that host, the model runs on the CPU. Spec 001 gives no latency figure for the CPU or the GPU.
- Spec 001 measures 37.7 % keystrokes saved for SmolLM and 32.4 % for N-gram. It does not measure the current model. Thus the gain over the current model is not known.

### When to switch the engine

Before a switch, build a replay benchmark for the current model:

1. Collect a fixed set of test prompts. Do not use these prompts to build the dictionary files.
2. Measure the keystrokes saved and the wrong ghost texts for each 100 words.
3. Use the same set for each candidate engine.

Switch to NSSpellChecker only when all these conditions are true:

1. The user writes prompts in more than one language.
2. Pi has a native bridge to one dedicated AppKit thread.
3. On macOS, the benchmark shows more keystrokes saved than the current model.
4. The x86_64-linux host keeps the current model.

Switch to SmolLM only when all these conditions are true:

1. SmolLM with a dictionary filter saves 5 or more percentage points more keystrokes than the current model.
2. One model process serves all Pi processes, or the memory budget accepts approximately 150 MB for each Pi process.
3. The prompt memory stays in memory only. No prompt data goes to disk.
4. The p90 query time is 50 ms or less on each host, the CPU-only host included.

Switch to the N-gram engine of this spec only when all these conditions are true:

1. The user accepts prompt data on disk.
2. The benchmark shows that the learned words save more keystrokes than the current model.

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
