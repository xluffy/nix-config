---
title: "Word Autocomplete Extension for Pi"
date: 2026-12-01
tags:
  - pi-extension
  - word-autocomplete
  - english-spelling
  - ghost-text
---

# Word Autocomplete

This extension completes the English word that you type in the Pi composer. It shows the rest of the word as dim ghost text after the caret. Each suggestion is a correctly spelled word from a dictionary, so the ghost text helps you to type English words without spelling errors.

The extension does not learn from your prompts. It writes nothing about your prompts to disk. When Pi starts, it deletes `ngram.json.gz`, the prompt data of the old N-gram engine. The specification is `docs/005-spec-pi-dictionary-autocomplete.md` in this repository.

## Usage

| Input | Result |
|---|---|
| Tab | Insert the word and a provisional space. |
| Right | Insert the word without a space. |
| Space after Tab | The provisional space absorbs it. |
| `- . , ; : ! ? ) ] }` after Tab | The character replaces the provisional space. |
| `/autocomplete` | Show the status and the dictionary size. If the dictionary did not load, show the error. |
| `/autocomplete on` or `/autocomplete off` | Turn the ghost text on or off. The extension keeps the choice in `~/.pi/agent/word-autocomplete/config.json`. |

The ghost text shows only for prose words at the end of a line, after 2 or more letters. It does not show in code spans, code blocks, tags, paths, identifiers, words with digits, camelCase words, slash commands, or `!` shell commands.

The ghost text never changes the letters that you typed. Thus it shows no word that needs a capital where you typed a small letter. For example, "monda" shows nothing, but "Monda" shows "Monday". Two or more capitals select a case form: "the NA" shows "the NASA".

## Dictionary

The extension loads the base English dictionary when Pi starts: `dictionary.tsv.gz` and `bigrams.tsv.gz`. The dictionary has approximately 105,000 American English words with frequencies, and word pairs to rank words by the previous word.

The dictionary comes from these sources:

- Spelling: [SCOWLv2](https://github.com/en-wl/wordlist), release 2026.02.25, size 70, American English. MIT-like license. Only SCOWL words are in the dictionary.
- Frequency: [wordfreq](https://github.com/rspeer/wordfreq) 3.1.1. The data has the CC BY-SA 4.0 license.
- Word pairs: [Norvig web bigram counts](https://norvig.com/ngrams). MIT license. They only change the order of words after a previous word.

To build the dictionary again, run `just pi-dictionary`.

## Files

| File | Content |
|---|---|
| `index.ts` | The extension and the custom editor. |
| `model.ts` | The word model: dictionary, word pairs, and the words earlier in the draft. |
| `prose.ts` | The prose gate and the code-region mask. |
| `provider.ts` | The word provider: cache, one active request, one waiting request, and the projected word. |
| `ghost.ts` | Draws the ghost text into the rendered editor lines. |
| `build-dictionary.sh` | The tool for `just pi-dictionary`. |

## Tests

Run the tests from the repository root:

```bash
bun test tests/word-autocomplete.test.ts
```
