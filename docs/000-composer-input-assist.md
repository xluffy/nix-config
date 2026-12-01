---
title: "Composer Input Assist: Word Autocomplete, Composer Predictions, and Autocorrect"
date: 2026-12-01
tags:
  - composer
  - word-autocomplete
  - composer-predictions
  - autocorrect
  - ghost-text
  - specification
---

# Composer Input Assist

This document is the master document for the prose-assistance features of the prompt composer: Word Autocomplete, Composer Predictions, and Autocorrect (with its companion, Typo Detection). It holds the shared terms and rules. Each feature has its own spec document. The specs define the user-visible contracts, algorithms, runtime flows, failure modes, and constants needed to re-implement these features in another codebase.

| Feature | Setting | Default | Platform | Source of the suggestion |
|---|---|---|---|---|
| Word Autocomplete | `spelling.autocomplete` | `auto` | All (`apple` engine is macOS only) | Local engines that learn from the user |
| Composer Predictions | `composer.predictions` | on | All | The active language model of the session |
| Autocorrect | `spelling.autocorrect` | off | macOS only | The macOS spell checker |
| Typo Detection | `spelling.typoDetection` | on | macOS only | The macOS spell checker |

## Documents

| Document | Content |
|---|---|
| [001-spec-word-autocomplete.md](001-spec-word-autocomplete.md) | Word Autocomplete: engines, word provider, background service, learning |
| [002-spec-composer-predictions.md](002-spec-composer-predictions.md) | Composer Predictions: side-channel request, reply processing, restore |
| [003-spec-autocorrect.md](003-spec-autocorrect.md) | Autocorrect and Typo Detection: the macOS spell checker |
| [004-spec-pi-word-autocomplete.md](004-spec-pi-word-autocomplete.md) | The port of Word Autocomplete to the Pi coding agent |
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

| Key | Default binding | Action |
|---|---|---|
| Tab | `tab` | Accept the composer prediction, open the prediction-alternatives popup (when the draft already matches one of multiple choices), or accept the word completion with a provisional space. |
| Right | `right`, `ctrl+f` | When no text selection is active, accept the composer prediction or accept the word completion without a space. |
| Spelling replacements | `ctrl+.` | List up to 10 macOS spelling replacement candidates for the misspelled word at the caret (requires `spelling.typoDetection`). |
| Undo | `ctrl+-`, `ctrl+_` | Revert the last edit, including an autocorrection or spelling replacement. |

