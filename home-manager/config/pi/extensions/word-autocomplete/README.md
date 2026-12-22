---
title: "Word Autocomplete Extension for Pi"
date: 2026-12-02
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

| Input                                     | Result                                                                                                        |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Tab                                       | Insert the word and a provisional space.                                                                      |
| Right                                     | Insert the word without a space.                                                                              |
| Space after Tab                           | The provisional space absorbs it.                                                                             |
| `- . , ; : ! ? ) ] }` after Tab           | The character replaces the provisional space.                                                                 |
| `/autocomplete`                           | Show the status, the dictionary size, and the corpus file. If a file did not load, show the error.            |
| `/autocomplete on` or `/autocomplete off` | Turn the ghost text on or off. The extension keeps the choice in `word-autocomplete/config.json` in the agent directory of the profile. |

The ghost text shows only for prose words at the end of a line, after 2 or more letters. It does not show in code spans, code blocks, tags, paths, identifiers, words with digits, camelCase words, slash commands, or `!` shell commands.

The ghost text never changes the letters that you typed. Thus it shows no word that needs a capital where you typed a small letter. For example, "monda" shows nothing, but "Monda" shows "Monday". Two or more capitals select a case form: "the NA" shows "the NASA".

## Dictionary

The extension loads two kinds of word data when Pi starts:

| Data                     | Files                                 | Location                         | In git |
| ------------------------ | ------------------------------------- | -------------------------------- | ------ |
| Base dictionary (always) | `dictionary.tsv.gz`, `bigrams.tsv.gz` | This directory                   | Yes    |
| Corpus file (optional)   | `corpus.tsv.gz`                       | `word-autocomplete/` in the agent directory of the profile | No     |

The base dictionary has approximately 105,000 American English words with frequencies, and word pairs to rank words by the previous word. It comes from these sources:

- Spelling: [SCOWLv2](https://github.com/en-wl/wordlist), release 2026.02.25, size 70, American English. MIT-like license. Only SCOWL words are in the dictionary.
- Frequency: [wordfreq](https://github.com/rspeer/wordfreq) 3.1.1. The data has the CC BY-SA 4.0 license.
- Word pairs: [Norvig web bigram counts](https://norvig.com/ngrams). MIT license. They only change the order of words after a previous word.

The corpus file has word counts and word pair counts from your text sources. When the file exists, the extension adds it to the base. The base files do not change. When you delete the corpus file, the extension uses the base only.

The build counts only SCOWL words in prose, so a ghost text keeps a correct spelling. Only the counts go into the corpus file, never the text.

## Improve the data

`build-dictionary.py` is one Python script, and `uv` runs it. It needs `uv` and `git`. The first run builds the SCOWL word list and downloads the sources. It keeps them in `~/.cache/pi-word-autocomplete/`, so the next runs use no network.

1. Copy `corpus.toml` to a file outside git, for example `~/.config/pi-word-autocomplete/corpus.toml`. Add sources to the groups `infra`, `technical`, or `mine`. A source is a git repository at a fixed commit, a local directory, or a web page.
2. Build a test corpus file:

   ```bash
   just pi-corpus ~/.config/pi-word-autocomplete/corpus.toml --out /tmp/corpus.tsv.gz
   ```

   To build with some groups only, add `--group` one time for each group, for example `--group mine`.

3. Compare the ghost text of the base and of the base with the test corpus file:

   ```bash
   just pi-dictionary-preview --corpus /tmp/corpus.tsv.gz
   ```

   Without drafts, the preview uses its sample drafts. To use your drafts, add them at the end, for example `"fix the bu" "write a spec do"`.

4. Change `corpus_weight` or a group weight in your corpus file. Then do steps 2 and 3 again.
5. When the test file gives better ghost text, run the command of step 2 without `--out`. It writes `~/.pi/profiles/personal/agent/word-autocomplete/corpus.tsv.gz`. To write into another profile, set `PI_CODING_AGENT_DIR`.
6. Run `/reload` in Pi. Then `/autocomplete` shows "with corpus".

Notes:

- The corpus file and your `corpus.toml` stay outside git. You do not run `just switch` for a new corpus file.
- `corpus_weight` is the share of the corpus when the extension adds it to the base, from 0 to 1.
- A `path` source is relative to the corpus file. `~` is your home directory.
- Add only text that you may use. Check the license of each source.
- To pin a git source to a new commit, change `rev`. The build then fetches the new commit.
- To rebuild the base files in this directory, run `./build-dictionary.py base`. Do this only for a new SCOWL, wordfreq, or Norvig version.

## Files

| File                  | Content                                                                                    |
| --------------------- | ------------------------------------------------------------------------------------------ |
| `index.ts`            | The extension: it loads the model and adds `/autocomplete`.                                |
| `state.ts`            | The model of the process, and the ghost text for the caret.                                |
| `model.ts`            | The word model: dictionary, word pairs, and the words earlier in the draft.                |
| `dictionary.ts`       | Loads the base files and the corpus file, and adds the corpus to the base.                 |
| `prose.ts`            | The prose gate and the code-region mask.                                                   |
| `provider.ts`         | The word provider: cache, one active request, one waiting request, and the projected word. |
| `ghost.ts`            | Draws the ghost text into the rendered editor lines.                                       |
| `build-dictionary.py` | The tool for `just pi-corpus` (corpus file) and `./build-dictionary.py base` (base files).  |
| `corpus.toml`         | A placeholder corpus file: the format, the settings, and the groups. It has no sources.    |
| `preview.ts`          | The tool for `just pi-dictionary-preview`.                                                 |

The composer editor in `../editor/composer.ts` draws the ghost text and handles Tab and Right. Pi allows only one editor component, so the editor is in a separate directory.

## Tests

Run the tests from the repository root:

```bash
bun test tests/word-autocomplete.test.ts
```
