---
title: "Spec: Autocorrect and Typo Detection"
date: 2026-12-01
tags:
  - composer
  - autocorrect
  - typo-detection
  - macos-spell-checker
  - specification
---

# Spec: Autocorrect and Typo Detection

This spec uses the terms and the common rules in [000-composer-input-assist.md](000-composer-input-assist.md).

## Purpose

Autocorrect fixes typing errors in prose words. When the user completes a word, the composer asks the macOS spell checker for a correction. If the spell checker has a confident correction, the composer replaces the word immediately. For example, "teh " becomes "the ".

The feature is available on macOS only. On other platforms, the agent hides the setting.

## User-visible behavior

- Autocorrect operates only after the user types one word-end character after a prose word.
- These characters end a word and start a correction: whitespace, `. , ; ! ? " )`.
- The characters `: ] }` are also word-end characters. But the prose gate rejects a token that contains them, so they do not start a correction.
- A newline does not start a correction, because the caret moves to a new line.
- The composer replaces the word and keeps the word-end character. The caret stays after the word-end character.
- One Undo reverts the correction. It restores the old word and the old caret position.
- Backspace does not revert the correction. It deletes the word-end character only.
- Paste, delete, replace, and edits that the program makes never start a correction.
- Magic keywords, for example `ultrathink`, are never corrected.

## Typo Detection

Typo Detection (`spelling.typoDetection`, default on) is a companion macOS feature sharing the same spell checker, AppKit thread, and prose gate. The two settings are independent: Autocorrect does not require Typo Detection.

- Typo Detection underlines misspelled prose words (skipping magic keywords).
- Any typo range touching the word currently under the caret (`range.start <= typing.end && typing.start <= range.end`) is suppressed until the caret leaves that word.
- Lines are checked asynchronously in full (so render wrapping cannot alter word or prose boundaries), with a 256-line cache (cleared wholesale when full) and single-flight per-line queueing. While a newly edited line waits for its spell check, cached typo ranges from the closest previous line (within a 1-character edit via shared prefix/suffix alignment) are projected onto the current line to avoid flicker.
- Terminals supporting styled underlines render a curly underline in the error color; others render a plain underline.
- Pressing `ctrl+.` (only when `spelling.typoDetection` is on) opens a replacement popup with up to 10 deduplicated macOS guesses for the misspelled word at the caret. The word matches when the caret is inside the word, at its end, or 1 character past its end immediately after a word-boundary character (`\s.,;:!?"\])}`). Accepting a replacement verifies the original span text has not changed before applying it as one undo step.

## Techniques

### One AppKit thread

`NSSpellChecker` is a shared AppKit singleton that requires a stable thread identity:

- Lazily spawn one dedicated thread per process (`pi-native-spelling`) on the first spelling call.
- Dispatch all spelling calls through an unbounded job queue, each with a one-slot reply channel so the caller awaits asynchronously without blocking the JS thread.
- Wrap every job in an Objective-C autorelease pool; otherwise autoreleased AppKit/XPC objects leak for the process lifetime.
- Never initialize `NSApplication` (`NSApplicationLoad` / `sharedApplication`), which registers the process with LaunchServices and adds a duplicate Dock icon per session.
- Within a single process, all `NSSpellChecker` callers share this thread. In a split agent/daemon setup, the agent process's AppKit thread serves Typo Detection and Autocorrect while the daemon process's AppKit thread serves the Apple Word Autocomplete engine.

All ranges use UTF-16 code units, matching both `NSString` and JavaScript strings without remapping.

### A confident correction

For each completed word, the native side runs:

1. Acquire `NSSpellChecker.sharedSpellChecker()` and enable `automaticallyIdentifiesLanguages`.
2. Run a full spelling check on the entire logical line (including text after the caret).
3. If no misspelled range from that check overlaps the word range (`flagged.start < end && flagged.end > start`), return nothing. This guarantees Autocorrect only rewrites words that Typo Detection would flag, preventing dialect fallback from rewriting valid words (e.g., `"artifacts"` → `"artefacts"`).
4. Resolve the word's language:
   1. Identify the dominant script of the word via `NSTextCheckingType::Orthography`.
   2. Look up the dominant language for that script on the full line's orthography.
   3. If unknown or `"und"`, fall back to the spell checker's current language.
5. Query `correctionForWordRange` for the word in that language.
6. Return the correction if present (`null` otherwise). Thus "confident" means both flagged by the full-line spelling pass and returned by macOS's autocorrection API.

The composer discards any correction that is empty or identical to the original word.

### Spelling check details

- Request `NSTextCheckingType::Spelling` on the full line and filter returned results strictly to `resultType == Spelling`. With automatic language identification enabled, AppKit also returns a full-line `Orthography` result; treating it as a typo range corrupts rendering.
- Ignore zero-length ranges and ranges with `location >= NSNotFound`.
- On the composer side, keep only non-overlapping, in-bounds ranges whose text passes the prose gate and is not a magic keyword.

### Protection against a stale edit

Because the spelling lookup is asynchronous, the user may keep typing while it runs:

1. Capture the draft text and caret offset before starting the lookup.
2. When the correction returns, compare the current draft text and caret offset against the captured snapshot.
3. If either changed, discard the correction without retrying.

### Undo

- Autocorrect applies via `replaceRange`, which pushes a separate undo step holding the pre-correction text and caret (while typed characters merge into word-level undo steps).
- Resetting the typing-merge cursor ensures the next typed character starts a fresh undo step.
- `replaceRange` does not emit a typed edit event, so a correction can never trigger a second correction.

### Time limit and disable

- Availability is checked lazily the first time either `spelling.typoDetection` or `spelling.autocorrect` is enabled.
- Every native spelling call is wrapped in a 2-second timeout on the JS side (the native reply channel waits indefinitely).
- On any native error or timeout, the provider disables all spelling assistance (both Typo Detection and Autocorrect) for the remainder of the process, clears all caches, and logs one warning. Re-enabling requires restarting the process.

### Learning

Autocorrect learns nothing, writes nothing to the user dictionary, keeps no ignore list, and does not cache corrections. Every completed prose word makes a fresh lookup.

## Runtime flow

<!--
```mermaid
flowchart LR
  type[User types a word-end character] --&gt; gate[Word, prose, and keyword checks]
  gate --&gt;|fail| skip[No correction]
  gate --&gt;|pass| native[AppKit: misspelled word and confident correction]
  native --&gt;|none| skip
  native --&gt;|correction| same[Stale-edit check]
  same --&gt;|changed| skip
  same --&gt;|unchanged| apply[Replace word as one undo step]
```
-->

![The runtime flow of Autocorrect](images/003-autocorrect-flow.png)

1. The user types one character; the composer applies the edit.
2. The composer marks the edit as `typed` only if all of these hold:
   - Not a paste.
   - Pure insertion (`from === to`, no deleted text).
   - Exactly one grapheme inserted.
   - Caret lands immediately after the inserted text.
3. If `!typed` or the inserted character does not match `/^[\s.,;:!?"\])}]$/u`, stop.
4. Capture the draft text and caret offset.
5. Match the word immediately preceding the word-end character on the current line (`/([\p{L}\p{M}']+)([\s.,;:!?"\])}])$/u`). If none matches (including after a newline, where the caret moved to column 0 of the next line), stop.
6. Stop if `spelling.autocorrect` is off or the spelling service is unavailable.
7. Stop if the word is a magic keyword.
8. Run the line-level and whole-draft prose gate on the word; if it fails, stop.
9. Send `(full logical line, word start, word length)` to the AppKit thread with a 2-second timeout.
10. The AppKit thread executes [A confident correction](#a-confident-correction).
11. If the result is `null`, empty, or equal to the original word, stop.
12. Run the stale-edit check ([Protection against a stale edit](#protection-against-a-stale-edit)); if the draft or caret moved, stop.
13. Replace `(word + boundary)` with `(correction + boundary)` via `replaceRange`, closing any open completion popup and recording a separate undo step.
14. Typo Detection underlines refresh on the next render.

## Constants

| Name                                             | Value                             |
| ------------------------------------------------ | --------------------------------- |
| Default values (`autocorrect` / `typoDetection`) | off / on (macOS only)             |
| Word-end characters                              | whitespace, `. , ; : ! ? " ) ] }` |
| Spelling call timeout                            | 2 seconds                         |
| Typo cache size                                  | 256 lines (clear all when full)   |
| Maximum replacement guesses                      | 10                                |
| Replacement key                                  | `ctrl+.`                          |
| Undo key                                         | `ctrl+-`, `ctrl+_`                |
| AppKit thread name                               | `pi-native-spelling`              |
| Maximum draft length                             | 20,000 UTF-16 code units          |
| Maximum line length                              | 1,000 UTF-16 code units           |
