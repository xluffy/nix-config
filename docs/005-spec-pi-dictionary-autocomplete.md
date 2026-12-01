---
title: "Spec: Dictionary Word Autocomplete for Pi"
date: 2026-12-01
tags:
  - pi-extension
  - word-autocomplete
  - english-spelling
  - dictionary
  - specification
status: done
---

# Spec: Dictionary Word Autocomplete for Pi

This spec changes the engine of [004-spec-pi-word-autocomplete.md](004-spec-pi-word-autocomplete.md). It uses the terms and the common rules in [000-composer-input-assist.md](000-composer-input-assist.md). The implementation is in `home-manager/config/pi/extensions/word-autocomplete/`.

## Problem

The user writes prompts in English and wants to prevent spelling errors. The N-gram engine of spec 004 learns from the prompts of the user. This causes two problems:

- The engine can learn a typing error that the user types two times, and then suggest it.
- The learned state is a file with data from the prompts. This data is sensitive.

## Goals

- Every ghost text is a correctly spelled word.
- The extension writes no data from the prompts to disk.

## Non-goals

- Correction of words that the user already typed. Autocorrect and Typo Detection ([003-spec-autocorrect.md](003-spec-autocorrect.md)) do this.
- Learning from the prompts while Pi runs.
- Words outside the base dictionary, such as `kubectl` or `OAuth`.

## Dictionaries

| Dictionary      | Source                                                 | Content                                                                                  |
| --------------- | ------------------------------------------------------ | ---------------------------------------------------------------------------------------- |
| Base dictionary | SCOWLv2 release 2026.02.25, size 70, American spelling | The words. Only correct spellings. Contractions such as "don't" and "it's" are included. |
| Frequencies     | wordfreq 3.1.1                                         | The frequency of each word. Words without a frequency are removed.                       |
| Word pairs      | Norvig web bigram counts                               | P(word \| previous word), and P(word \| sentence start).                                 |

The build script `build-dictionary.sh` (recipe `just pi-dictionary`) makes the base dictionary files. The result has approximately 105,000 words. The script writes the gzip files with a fixed time stamp. Thus the same data gives the same files.

## Word model

1. Give each word its frequency share.
2. After a previous word `v`, mix the word pair probability with the frequency share: `q(w|v) = P(w|v) + (1 - S(v)) * p(w)`. `S(v)` is the sum of the word pair probabilities of `v`, at most 0.9.
3. Calculate the mass of all words under the prefix. The mass includes the prefix itself as a finished word. The mass does not include the previous word.
4. If the prefix has 2 or more capitals and a case form starts with the prefix, use only these words and the prefix itself. Thus "the NA" gives "the NASA", not "the NAME". "US" gives no ghost text, because "us" is a finished word.
5. Add the prompt cache: dictionary words earlier in the draft. The cache does not include the previous word.
6. Remove these words from the candidates:
   - The previous word. "the the" is a typing error.
   - A word whose case form has a capital where the prefix has a small letter. The ghost text cannot change the typed letters, so "monda" does not give "monday".
7. Show the best word only if its score is 0.15 or more.

The ghost text starts after 2 or more typed letters. One letter gives too many wrong words.

The suffix is the rest of the case form. After a prefix with only capitals, the suffix is in capitals, unless the case form starts with the prefix.

## Data on disk

| File                                  | Location                         | Content              |
| ------------------------------------- | -------------------------------- | -------------------- |
| `dictionary.tsv.gz`, `bigrams.tsv.gz` | Extension directory, in git      | Public data          |
| `config.json`                         | `~/.pi/agent/word-autocomplete/` | The on or off choice |

The extension writes no other file.

The N-gram engine of spec 004 kept data from the prompts in `ngram.json.gz` in the same directory. When Pi starts, the extension deletes this file.

## Changes to spec 004

| Spec 004                                   | This spec                                  |
| ------------------------------------------ | ------------------------------------------ |
| N-gram engine that learns from the prompts | Dictionary model that learns nothing       |
| Snapshot `ngram.json.gz` with cursors      | No snapshot                                |
| Web prior: Norvig top 40,000 words         | SCOWLv2 spelling with wordfreq frequencies |
