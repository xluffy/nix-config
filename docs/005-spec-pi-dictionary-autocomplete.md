---
title: "Spec: Dictionary Word Autocomplete for Pi"
date: 2026-12-02
tags:
  - pi-extension
  - word-autocomplete
  - english-spelling
  - dictionary
  - corpus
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

| Dictionary             | Source                                                                                   | Content                                                                                  |
| ---------------------- | ---------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| Base dictionary        | SCOWLv2 release 2026.02.25, size 70, American spelling                                   | The words. Only correct spellings. Contractions such as "don't" and "it's" are included. |
| Frequencies            | wordfreq 3.1.1                                                                           | The frequency of each word. Words without a frequency are removed.                       |
| Word pairs             | Norvig web bigram counts                                                                 | P(word \| previous word), and P(word \| sentence start).                                 |
| Corpus file (optional) | The sources in a corpus file of the user, in the groups `infra`, `technical`, and `mine` | Shares of SCOWL words and word pair probabilities from prose. The file is not in git.    |

The base dictionary is always present. The corpus file is optional. When the corpus file exists, the extension adds it to the base at load time. The base files do not change.

The build script `build-dictionary.py` is one Python script, and `uv` runs it. The script writes the gzip files with a fixed time stamp. Thus the same data gives the same files. The script keeps the downloads in `~/.cache/pi-word-autocomplete/`. Pi does not read this directory. The script has two commands:

| Command       | Recipe                                                             | Output                                                                                                    |
| ------------- | ------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------- |
| `base`        | None. Run `./build-dictionary.py base` in the extension directory. | `dictionary.tsv.gz` and `bigrams.tsv.gz` in the extension directory, in git. Approximately 105,000 words. |
| `corpus FILE` | `just pi-corpus FILE`                                              | `corpus.tsv.gz` in `~/.pi/agent/word-autocomplete/`, outside git.                                         |

The `corpus.toml` in the extension directory is a placeholder with no sources. The user keeps the real corpus file outside git.

### Corpus file

The `corpus` command counts the sources with the rules of the prose gate and of the model scan:

1. Remove the front matter, template tags, images, and link targets from Markdown. From HTML, take the visible text of `<article>`, of `<main>`, or of the page.
2. Mask the code regions: fenced code blocks, inline code spans, HTML comments, and tags.
3. Count each prose word that is in SCOWL. Multiply the count by the weight of its group.
4. Count each pair of a previous word (or the sentence start) and a word. Use the gap rules of the model.

The file `corpus.tsv.gz` has three kinds of rows:

| Row       | Columns                          | Value                                                                                      |
| --------- | -------------------------------- | ------------------------------------------------------------------------------------------ |
| Weight    | `#corpus_weight`, `s`            | `corpus_weight` from the corpus file, from 0 to 1                                          |
| Word      | case form, share                 | The share of the word in the corpus counts                                                 |
| Word pair | previous word, word, probability | `c(v w) / (c(v) + pair_floor)`, only for pairs with a weighted count of `min_pair` or more |

When Pi starts, the extension adds the corpus file to the base:

```text
p(w)   = (1 - s) * base share of w + s * corpus share of w
P(w|v) = (1 - s) * base P(w|v)     + s * corpus P(w|v)
```

- A SCOWL word that is not in the base gets into the model when the corpus has it.
- If the corpus file is broken, the extension uses the base only. `/autocomplete` shows the error.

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

| File                                  | Location                         | Content                            |
| ------------------------------------- | -------------------------------- | ---------------------------------- |
| `dictionary.tsv.gz`, `bigrams.tsv.gz` | Extension directory, in git      | Public data                        |
| `config.json`                         | `~/.pi/agent/word-autocomplete/` | The on or off choice               |
| `corpus.tsv.gz` (optional)            | `~/.pi/agent/word-autocomplete/` | Counts from the corpus of the user |

The extension writes only `config.json`. The user builds `corpus.tsv.gz` with `just pi-corpus`.

The N-gram engine of spec 004 kept data from the prompts in `ngram.json.gz` in the same directory. When Pi starts, the extension deletes this file.

## Changes to spec 004

| Spec 004                                   | This spec                                  |
| ------------------------------------------ | ------------------------------------------ |
| N-gram engine that learns from the prompts | Dictionary model that learns nothing       |
| Snapshot `ngram.json.gz` with cursors      | No snapshot                                |
| Web prior: Norvig top 40,000 words         | SCOWLv2 spelling with wordfreq frequencies |

## Planned improvements

Do the steps in this order. Each step after step 1 needs a gain in the benchmark of step 1.

1. **Replay benchmark.** Status: not started.
   - Collect a fixed set of test prompts. Do not put these prompts in the corpus.
   - Measure the keystrokes saved and the wrong ghost texts for each 100 words.
   - Until the benchmark exists, use `just pi-dictionary-preview` for a quick check of sample drafts.
2. **Corpus file.** Status: `just pi-corpus` builds `corpus.tsv.gz`, and the extension adds it to the base. The base files do not change.
   - Build a test corpus file into `/tmp`, and compare it with the base in `just pi-dictionary-preview`.
   - Tune `corpus_weight` and the group weights with the benchmark.
   - Install the corpus file only when the benchmark shows a gain.
3. **Tune `MAX_COVER`.** Status: not started.
   - `MAX_COVER = 0.9` keeps 10 % or more of the frequency share after each previous word.
   - This can let a frequent word win against the word pairs. For example, `fix the bu` gives `but`.
   - Try other values with the benchmark.
4. **Trigram.** Status: deferred until steps 1 and 2 are complete.
   - Norvig has no word trigram counts. Thus the trigrams must come from the corpus.
   - Back off from the trigram to the word pair, then to the frequency share, as in spec 001.
   - Accept the trigram only if the benchmark shows a gain.
   - Keep the load time at 500 ms or less and the heap at 150 MB or less. The current values are 199 ms and 71 MB (spec 004).
5. **Technical word list.** Status: needs a decision of the user.
   - Add a hand-checked list of words outside SCOWL, such as `kubectl` and `OAuth`.
   - This changes a non-goal of this spec.
