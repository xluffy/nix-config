---
title: "Composer Input Assist: Word Autocomplete, Composer Predictions, and Autocorrect"
date: 2026-12-02
tags:
  - composer
  - word-autocomplete
  - composer-predictions
  - autocorrect
  - ghost-text
  - n-gram
  - smollm
  - nsspellchecker
  - engine-comparison
  - specification
---

# Composer Input Assist

This document is the master document for the prose-assistance features of the prompt composer: Word Autocomplete, Composer Predictions, and Autocorrect (with its companion, Typo Detection). It holds the shared terms and rules. Each feature has its own spec document. The specs define the user-visible contracts, algorithms, runtime flows, failure modes, and constants needed to re-implement these features in another codebase.

| Feature              | Setting                  | Default | Platform                           | Source of the suggestion                 |
| -------------------- | ------------------------ | ------- | ---------------------------------- | ---------------------------------------- |
| Word Autocomplete    | `spelling.autocomplete`  | `auto`  | All (`apple` engine is macOS only) | Local engines that learn from the user   |
| Composer Predictions | `composer.predictions`   | on      | All                                | The active language model of the session |
| Autocorrect          | `spelling.autocorrect`   | off     | macOS only                         | The macOS spell checker                  |
| Typo Detection       | `spelling.typoDetection` | on      | macOS only                         | The macOS spell checker                  |

## Documents

| Document                                                                         | Content                                                                        |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| [001-spec-word-autocomplete.md](001-spec-word-autocomplete.md)                   | Word Autocomplete: engines, word provider, background service, learning        |
| [002-spec-composer-predictions.md](002-spec-composer-predictions.md)             | Composer Predictions: side-channel request, reply processing, restore          |
| [003-spec-autocorrect.md](003-spec-autocorrect.md)                               | Autocorrect and Typo Detection: the macOS spell checker                        |
| [004-spec-pi-word-autocomplete.md](004-spec-pi-word-autocomplete.md)             | The port of Word Autocomplete to the Pi coding agent                           |
| [005-spec-pi-dictionary-autocomplete.md](005-spec-pi-dictionary-autocomplete.md) | The Pi word autocomplete with an English dictionary only, for correct spelling |

## Terms

This document uses these terms with one meaning only:

- **Composer**: the text area where the user writes a prompt.
- **Draft**: the text in the composer that the user did not send yet.
- **Caret**: the text cursor position in the draft.
- **Ghost text**: dim text that the composer shows after the caret. Ghost text is not part of the draft until the user accepts it.
- **Word**: a sequence of Unicode letters, combining marks, and apostrophes (`[\p{L}\p{M}']+`). Digits, hyphens, and underscores end a word.
- **Prose word**: a word that the prose gate accepts. Refer to [The prose gate](#the-prose-gate).
- **Engine**: a component that calculates a word completion.
- **Turn**: one cycle in which the user sends a prompt and the agent replies.

## Common rules

### The prose gate

Word Autocomplete, Typo Detection, and Autocorrect operate only on prose words. They must not change code, paths, or commands. The prose gate decides whether a word is a prose word. A word is a prose word only if all of these conditions are true:

1. The full draft is 20,000 UTF-16 code units or less.
2. The line that contains the word is 1,000 UTF-16 code units or less.
3. On the composer side, the draft is not a local execution command. Ignoring leading whitespace, a local execution command starts with `!`, or starts with `$` or `$$` followed by whitespace (`space`, `tab`, `LF`, `CR`) or end-of-text (never `${...}`).
4. The word is not in a code or markup region. Non-prose regions are:
   - **fenced code blocks**: opened by 0–3 leading spaces plus 3 or more backticks (whose info string contains no backtick) or 3 or more tildes, and closed by a line with 0–3 leading spaces, at least as many of the same fence character, and only trailing whitespace (spanning multiple lines),
   - **inline code spans**: opened by a run of `k` backticks and closed by the next unmasked run of exactly `k` backticks (an unmatched run is literal text),
   - **HTML comments**: `<!--` through `-->` (or end of text if unclosed),
   - **HTML or XML tags**: tag names matching `[A-Za-z][A-Za-z0-9-]*`, matched case-insensitively with nesting depth; an opening tag masks through its matching close tag, whereas self-closing (`<tag/>`), closing (`</tag>`), or unclosed opening tags mask only the tag itself so an unclosed tag never swallows the rest of the draft.
5. The whitespace-delimited token that contains the word has none of these characters: `\ / @ _ = : { } [ ] < >`. This rule excludes paths, URLs, mentions, identifiers, and `key=value` text.
6. The token has no ASCII digit (`0–9`).
7. The token has no lowercase letter immediately followed by an uppercase letter (camelCase).
8. The line does not start with `/` (ignoring leading whitespace), `->` (at column 0), or `=>` (at column 0).

To find non-prose regions, build a length-preserving mask of the draft (first masking fenced code blocks line by line, then inline code spans and HTML/XML tags over unmasked text). Replace each masked character with a space and keep newline characters unchanged. A word is inside a non-prose region if its range in the mask contains only whitespace. Memoize the mask per draft text.

Use the same prose gate on the engine side when learning from history (all rules above except the composer-only local-execution draft check in rule 3), so engines learn the same words the composer queries.

### The ghost text priority

The composer shows one ghost text at a time. When more than one source has a ghost text, the composer shows the first one in this list:

1. The hint of the selected item in an open completion popup (excluding the prediction-alternatives and spelling-replacement popups).
2. The rest of a composer prediction.
3. The hint `Tab N more` (using the active Tab binding label), when the draft equals one of several composer predictions.
4. The inline hint of a command argument.
5. The rest of a word completion.

### The accept keys

| Key                   | Default binding    | Action                                                                                                                                                                                   |
| --------------------- | ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Tab                   | `tab`              | Accept the composer prediction, open the prediction-alternatives popup (when the draft already matches one of multiple choices), or accept the word completion with a provisional space. |
| Right                 | `right`, `ctrl+f`  | When no text selection is active, accept the composer prediction or accept the word completion without a space.                                                                          |
| Spelling replacements | `ctrl+.`           | List up to 10 macOS spelling replacement candidates for the misspelled word at the caret (requires `spelling.typoDetection`).                                                            |
| Undo                  | `ctrl+-`, `ctrl+_` | Revert the last edit, including an autocorrection or spelling replacement.                                                                                                               |

## Comparison of the Word Autocomplete engines

This section compares the three engines of Word Autocomplete. For the full engine specs, refer to [001-spec-word-autocomplete.md](001-spec-word-autocomplete.md#engines).

- The NSSpellChecker column describes the `apple` engine. This engine calls `completionsForPartialWordRange:inString:language:inSpellDocumentWithTag:`.
- The SmolLM column describes SmolLM alone. The `smollm` setting blends SmolLM with N-gram.

| Criterion                                         | N-gram (`ngram`, `auto`)                                                                             | NSSpellChecker (`apple`)                                                                                                                            | SmolLM (`smollm`)                                                                                             |
| ------------------------------------------------- | ---------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Method                                            | A word trigram model. It blends counts from the prompt history with a static web prior.              | The macOS spell checker returns an ordered list of dictionary words for the prefix. The engine shows the first word that is longer than the prefix. | A local language model (SmolLM2-135M, `Q8_0`). A best-first search over tokens finds the most probable word.  |
| Time for one query                                | Less than 10 µs (design target).                                                                     | 1.8 ms median, 3.2 ms p90, 7.2 ms maximum (measured, refer to the note below).                                                                      | Up to 20 single-token forward passes, plus a prefill of new context tokens. The spec gives no latency figure. |
| Money cost                                        | None. It runs locally.                                                                               | None. It is part of macOS.                                                                                                                          | None. It runs locally. The model has the Apache-2.0 license.                                                  |
| Download                                          | None. The web prior (~2.6 MB, zstd) is in the binary.                                                | None.                                                                                                                                               | ~147 MB from Hugging Face on first use.                                                                       |
| Memory                                            | ~50 MB for each engine instance (estimate from spec 004).                                            | No dictionary in the agent process. The macOS spelling service holds the dictionary.                                                                | ~145 MB of weights, plus the KV cache. The blend also loads N-gram.                                           |
| CPU and GPU                                       | One engine thread.                                                                                   | One AppKit thread. Each query is an XPC call to the macOS spelling service.                                                                         | The Metal GPU on macOS. On other platforms, a pool of up to 8 CPU threads.                                    |
| Data on disk                                      | A snapshot of word counts from the prompts, and `cursor.json`.                                       | None.                                                                                                                                               | `memory.json` with the text of recent prompts, and the model files.                                           |
| Platform                                          | All.                                                                                                 | macOS only. Other platforms fall back to N-gram.                                                                                                    | All.                                                                                                          |
| Ready at first use                                | Yes. The first open also reads the prompt history.                                                   | Yes.                                                                                                                                                | No. N-gram serves until the download is complete and verified.                                                |
| Context                                           | The two words before the prefix, plus recency caches over the draft and the last 20 prompts.         | The current line up to the caret. The list order changes with the words before the prefix (observed, not documented by Apple).                      | Up to 656 UTF-16 units of the draft, plus up to 2,500 UTF-16 units of recent prompts.                         |
| Vocabulary of the user                            | Learned from the prompt history. A first open also reads the Claude Code and Codex history one time. | Not learned. Technical words get no completion (observed: `kube` and `lara` return an empty list).                                                  | The weights do not change. Recent prompts in the context give some user words to the model.                   |
| Spelling of the suggestion                        | The engine can learn repeated typing errors. Spelling hygiene decreases this risk.                   | Dictionary words only.                                                                                                                              | No dictionary check. The model can complete a word that is not in a dictionary.                               |
| Confidence score                                  | A calibrated probability. The show threshold is `0.15`.                                              | The API returns no score. The engine sets `1.0`, or `0.25` for a finished word.                                                                     | The probability of the word among all completions of the prefix. The show threshold is `0.15`.                |
| Keystrokes saved (replay of 400 held-out prompts) | 32.4 %                                                                                               | Not measured.                                                                                                                                       | 37.7 % alone. 39.6 % in the blend.                                                                            |
| Wrong ghost texts for each 100 words              | 88.3 at the threshold `0.15`.                                                                        | Not measured.                                                                                                                                       | Not measured.                                                                                                 |
| Languages                                         | The web prior is English. Personal counts accept all scripts.                                        | All languages of the macOS spell checker.                                                                                                           | Mainly English.                                                                                               |
| Size of the implementation                        | Medium to high: model, range trees, case channel, hygiene, and snapshot.                             | Low: a native wrapper and one AppKit thread.                                                                                                        | High: tokenizer, inference runtime, token healing, search, and verified download.                             |

Note: The NSSpellChecker times come from 200 calls with 4-letter and 5-letter prefixes on the MacBook Pro host (aarch64-darwin), on 2026-12-02. A JXA script made the calls. Thus the times include the overhead of the JXA bridge.

### N-gram: pros and cons

Pros:

- A query takes less than 10 µs.
- It needs no download and no GPU.
- It learns project words, names, and the phrases of the user.
- It works on all platforms.
- The calibrated confidence lets the show threshold control the number of wrong ghost texts.

Cons:

- The model uses only the two words before the prefix. The meaning of a long sentence has no effect.
- It can offer a typing error that the user repeats. Spelling hygiene decreases this risk.
- At the default threshold, it shows 88.3 wrong ghost texts for each 100 words.
- It keeps word counts from the prompts on disk.
- The implementation is large.

### NSSpellChecker: pros and cons

Pros:

- It suggests dictionary words only. A completion never has a spelling error.
- It needs no download, no model, and no learned state.
- It is ready on first use.
- It writes nothing to disk.
- The implementation is small.
- It supports all languages of the macOS spell checker.

Cons:

- It works on macOS only.
- It does not learn the vocabulary of the user. Technical words such as `kubectl` or `Laravel` get no completion.
- The API returns an ordered list with no score. The engine cannot compare candidates or tune a threshold.
- The first word of the list often does not match a coding prompt. With no context, `depl` gives `deplorable` before `deployment`.
- It hides completions for a finished word. For example, `the` does not complete to `there`.
- It needs a prefix of 2 or more characters.
- A query takes about 2 ms. This time is more than 100 times the N-gram time.
- The engine needs one dedicated AppKit thread with an autorelease pool. The process must not initialize `NSApplication`.
- The replay benchmark does not measure its accuracy.

This comparison does not count a shared vocabulary as a pro of NSSpellChecker. This setup does not use the macOS user dictionary.

### SmolLM: pros and cons

Pros:

- It saves the most keystrokes: 37.7 % alone and 39.6 % in the blend.
- It uses the longest context: the draft and the recent prompts.
- It knows general English from pretraining. It gives completions with no prompt history.
- It runs locally. The model has the Apache-2.0 license.

Cons:

- It needs a ~147 MB download and keeps ~145 MB of weights in memory.
- It uses the Metal GPU on macOS, or up to 8 CPU threads on other platforms.
- It gives no completion until the download is complete and verified.
- It has no dictionary check. It can complete a word that is not in a dictionary.
- It keeps the text of recent prompts in `memory.json`.
- It knows mainly English.
- The implementation is the largest of the three engines.
- The spec gives no latency figure.
