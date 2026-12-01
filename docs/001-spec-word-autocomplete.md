---
title: "Spec: Word Autocomplete"
date: 2026-12-01
tags:
  - composer
  - word-autocomplete
  - n-gram
  - smollm
  - ghost-text
  - specification
---

# Spec: Word Autocomplete

This spec uses the terms and the common rules in [000-composer-input-assist.md](000-composer-input-assist.md).

## Purpose

Word Autocomplete completes the word that the user types. The composer shows the rest of the word as ghost text after the caret. The user accepts the word with one key. This decreases the number of keystrokes for each prompt.

The feature learns the vocabulary of the user. It reads the prompts that the user sent before. It also reads the prompt history of other coding agents (Claude Code and Codex) one time, when its learned state is empty.

## User-visible behavior

- The composer shows a word completion only when all of these conditions are true:
  - The caret is at the end of its logical line (the underlying provider itself checks only that the character immediately after the caret is not a word character, so non-line-end callers such as RPC can still query it).
  - A prose word ends at the caret. One letter is sufficient on the composer side; each engine enforces its own minimum prefix length.
  - No completion popup is open.
  - No composer prediction is shown.
- Tab inserts the suffix and a provisional space.
- The provisional space is tracked against the current draft revision and caret offset and obeys these rules on the next single-grapheme typed insertion:
  - If the next typed character is a space, the composer swallows it without modifying the draft (avoiding a double space).
  - If the next typed character is one of `- . , ; : ! ? ) ] }` or a newline, that character replaces the provisional space.
  - Quote characters do not replace the provisional space, because a quote can open a quotation.
  - Any other edit, caret move, or exit from Vim insert mode clears the provisional marker and leaves the space permanent.
- Right inserts the suffix without a space (when no text selection is active).
- While the user types more letters of a shown word, the provider continues to project the remaining suffix of that word until the engine returns a different answer. This prevents flicker.

## Setting values

| Value    | Engine                     | Notes                                                                              |
| -------- | -------------------------- | ---------------------------------------------------------------------------------- |
| `off`    | None                       | The composer shows no word completion.                                             |
| `auto`   | N-gram                     | The default value. It needs no download.                                           |
| `ngram`  | N-gram                     | Learns the vocabulary from the prompt history.                                     |
| `smollm` | SmolLM blended with N-gram | Downloads ~147 MB total (145 MB weights + 2.1 MB tokenizer + config) on first use. |
| `apple`  | macOS dictionary           | macOS only. On other platforms, the client falls back to N-gram.                   |

A change of the setting takes effect immediately. The provider bumps its generation counter (discarding in-flight replies) and clears its cache, queue, and projected word.

## Architecture

The feature has four layers.

<!--
```mermaid
flowchart LR
  subgraph agent[Agent process]
    composer[Composer]
    provider[Word provider: cache and queue]
    client[Prediction client]
  end
  subgraph daemon[Shared background service]
    unit[Predict unit for one agent directory]
    ngram[N-gram engine thread]
    smollm[SmolLM engine thread]
    apple[Apple engine thread]
  end
  subgraph disk[Local disk]
    history[(Prompt history database)]
    state[(Learned state files)]
  end
  composer --&gt; provider
  provider --&gt; client
  client --&gt;|JSON lines on a local socket| unit
  unit --&gt; ngram
  unit --&gt; smollm
  unit --&gt; apple
  history --&gt;|new rows| unit
  ngram --&gt;|save| state
  smollm --&gt;|save| state
```
-->

![The layers of Word Autocomplete](images/001-word-autocomplete-architecture.png)

1. **The composer** asks for a word completion after each change of the draft or the caret. It shows the answer as ghost text.
2. **The word provider** is in the agent process. It answers synchronously from a memory cache. On a cache miss, it schedules a background request and returns the projected word. Refer to [Runtime flow](#runtime-flow).
3. **The prediction client** connects to a shared background service. The service has one process per user, shared by all agent processes. The client starts the service if none answers.
4. **The predict unit** lives in the background service, keyed by a hash of the resolved agent directory (one global unit per agent directory). A unit lazily opens each engine on its first request; each engine runs on its own dedicated native thread.

Use a shared background service for these reasons:

- All agent processes share one learned model. A prompt sent in one terminal improves completions in all terminals.
- The service loads SmolLM weights once instead of once per terminal.
- The composer UI thread never blocks on inference or disk I/O.

The transport between the client and the service has these properties:

- It uses a Unix domain socket on POSIX, a named pipe on Windows (or loopback TCP when explicitly configured).
- Each control message is one LF-delimited JSON line.
- The first message (`hello`) carries a protocol version and a shared secret token stored in a user-only file (`0600`).
- The client holds a connection-bound lease on the unit for the process lifetime. When the connection closes, the lease ends; after a reconnect, the next call opens the unit again.
- The unit flushes and stops 15 minutes after its last lease ends and last call finishes.
- The service exits 3 seconds after the last connection closes and no unit remains.

The unit accepts three calls:

| Call       | Input                                                                | Output                                                      |
| ---------- | -------------------------------------------------------------------- | ----------------------------------------------------------- |
| `complete` | engine, text before the word, word prefix                            | completion suffix and confidence, or `null`                 |
| `feedback` | engine, text before the word, word prefix, suggestion, accepted flag | `null`                                                      |
| `sync`     | empty object                                                         | the number of new history rows ingested across open engines |

Each call resolves to `{ ok: true, value }` or `{ ok: false, error }` for engine and validation errors. Only a transport failure or a stopped unit rejects a call.

## Engines

All engines implement the same interface:

- `complete(query)` returns a suffix and a confidence in `[0, 1]`, or nothing. The engine applies its own show threshold (unless overridden at open time).
- `observe(prompt)` learns from one submitted prompt.
- `feedback(query, suggestion, accepted)` receives user accept/reject events. The composer currently sends `accepted = true` on accept (and the provider drops its projection if notified with `accepted = false`). All three built-in engines ignore `feedback` (N-gram learns accepted words on prompt submission; SmolLM tracks typed-past words internally from consecutive `complete` queries).
- `persist()` saves learned state to disk.

A query has two parts:

- **before**: the draft text before the word, capped to the last 2,000 UTF-16 code units (never cutting in the middle of a surrogate pair).
- **prefix**: the word characters typed so far (`[\p{L}\p{M}']+`).

### N-gram engine

The N-gram engine is the default engine (`auto`). It requires no download and answers in microseconds.

**Language model.** The engine is a word trigram model with interpolated absolute discounting and Dirichlet-style floors (`mu`). It blends two count sources:

- personal counts learned from the user's prompt history,
- an embedded static web prior of unigram and bigram counts.

The model has four levels, each linear in the level below:

```text
p0(w)     = web unigram share of w (0 if outside the web vocabulary)
p1(w)     = (c(w) + mu1 * p0(w)) / (N + mu1)
q2(w|v)   = lw * pweb(w|v) + (1 - lw * S(v)) * p1(w)       (or p1(w) when v has no web bigram slot)
p2(w|v)   = (max(c(v w) - d2, 0) + (d2 * T(v) + mu2) * q2(w|v)) / (c(v) + mu2)
p3(w|u,v) = (max(c(u v w) - d3, 0) + (d3 * T(u v) + mu3) * p2(w|v)) / (c(u v) + mu3)
```

- `c(...)` is a weighted personal count; `N` is the total weighted personal word count.
- `T(...)` is the number of distinct word types observed after a context.
- `S(v) = min(sum_w pweb(w|v), 1.0)` is the web bigram probability mass covered for `v`. For the sentence-start context `<s>`, `pweb(w|<s>) = count(<S>, w) / (sentence_total / 0.6)`.
- When `c(v) = 0`, `p2(w|v) = q2(w|v)`; when `c(u v) = 0`, `p3(w|u,v) = p2(w|v)`.
- Parameters: `mu1 = 10,000`, `d2 = d3 = 0.9`, `mu2 = mu3 = 2.0`, `lw = 1.0`.

Because every level is linear in the level below, the total probability mass `M_base` of all words under a prefix can be evaluated with the same recursion over prefix range sums instead of scanning every matching word.

**The web prior.** Built offline once and embedded in the binary (~2.6 MB compressed with zstd):

1. Take Norvig's unigram (`count_1w`) and bigram (`count_2w`) counts, lowercasing and merging case variants of valid words.
2. Keep the top 150,000 lowercase word forms in UTF-8 byte order (so word ids are lexicographic ranks).
3. Keep bigrams whose words are in the vocabulary, plus `<S>` sentence-start rows (recording the total `<S>` count over all valid Norvig unigrams).
4. Record dictionary membership from the system word list in two parts: a bitset for the 150,000 web words, plus a sorted list of lowercase dictionary words outside the top 150,000.
5. Compress with zstd.

A word is **trusted** if it is in the dictionary (bitset or dictionary-only list) or its web count is 200,000 or more.

**Context.** The left context `(u, v)` is the one or two prose words immediately preceding the current word:

- Text start (no preceding word) sets `v = <s>` (and `u = <s>` when `v` is the first word of a prompt or sentence).
- The gap between words is scanned backwards for at most 64 non-word characters:
  - Join characters: space, tab, `,`, `;`, `-`, `–`, `—`, `(`, `)`, `"`, `*`, `“`, `”`, `‘`, `’` (straight `'` is a word character, not a gap character).
  - Sentence-stop characters: newline, `.`, `!`, `?`, `:`. Any stop character turns the slot into `<s>`.
  - Any other character (or hitting the 64-character limit without reaching a word or sentence stop) breaks the context (`None`).
- A preceding word is rejected (breaking context) if it contains ASCII camelCase or if the character immediately before it is not space, tab, newline, `-`, or a soft-wrap character `( ) " * “ ” ‘ ’` (so `foo_bar`, `a/b`, `@user` break context).

**Case channel.** Words are keyed in lowercase. Because sentence-initial capitalization is positional, the engine defines a word's **case tail** as the word with its first character lowercased (e.g., `API` → `aPI`, `PRs` → `pRs`, `OAuth` → `oAuth`) and records weighted counts of non-plain case tails alongside `c(w)`.

- Let `tail_prefix` be the typed prefix with its first letter lowercased, and `plain = (tail_prefix == lowercase(prefix))`.
- Set `prior = 0.97` if `plain`, else `0.03` (`case_prior = 0.97`, `case_strength = 2.0`).
- Let `compatible` be the weighted count of occurrences of `w` whose case tail starts with `tail_prefix` (when `plain`, this includes all plain-lowercase occurrences `c(w) - sum(tail_counts)`).
- Then `P(case | w) = (compatible + 2.0 * prior) / (c(w) + 2.0)`.
- For surface output, compare the plain count (when `plain`) against compatible recorded non-plain tails and return the remaining characters of the highest-count form. If none matches, return the lowercase remainder. Uppercase it when the typed prefix has 2+ characters, at least one letter, and no lowercase letters.

**Ranking.**

1. Collect vocabulary candidates under `lowercase(prefix)` from:
   - personal bigram followers of `v`,
   - web bigram followers of `v`,
   - the top 6 unigram words (`count + mu1 * p0`) in the sorted base prefix range, plus all matching overflow words,
   - eligible words longer than the prefix in the session cache (last 20 learnable prompts),
   - words matching the prefix in the prompt-local cache (which may include words outside the vocabulary).
2. Compute `s(w) = p3(w|u,v) * P(case|w)` for each vocabulary candidate, and adjust the total prefix mass `M_base` (which includes the prefix itself if it is a finished word, so `"the"` competes with `"there"`):
   `M = max(prior * M_base + sum_cand(p3(cand) * (P(case|cand) - prior)), sum_cand(s(cand)))`.
3. Compute the model posterior `post(w) = s(w) / M` (`0` for prompt-local-only words).
4. Compute two recency caches:
   - **Prompt-local cache**: scans the last 4,000 bytes of `before` for word-bounded prefix matches (skipping tokens followed by `_` or an ASCII digit, and stripping trailing apostrophes). Each occurrence at byte distance `d` adds `exp(-d / 500)`, multiplied by `5` (`1 + 4.0`) when its preceding word `v` matches the query's `v`. All matches (including exact prefix matches) contribute to total cache mass `C`.
   - **Session cache**: counts occurrences across the last 20 learnable prompts. All matching words (including exact prefix matches) contribute to total session mass `S`.
5. Compute the final confidence:
   `final(w) = (post(w) + 0.5 * cache(w) + 0.02 * session(w)) / (1 + 0.5 * C + 0.02 * S)`.
6. Exclude candidates whose lowercase length equals the prefix, and exclude ineligible vocabulary words unless `cache(w) > 0` (words typed earlier in the current prompt are always allowed, preserving their prompt-local casing).
7. Return the highest-scoring candidate only if `final(w) >= 0.15`.

Typing additional letters of the shown word (with matching case) narrows the prefix mass `M` and generally keeps the winning completion stable under the user's fingers.

**Data structures.** To keep `complete` under 10 microseconds:

- Assign base word ids in UTF-8 byte order so every prefix is one contiguous id range `[lo, hi)`.
- Keep newly interned words in an overflow table (with a sorted index); once overflow reaches 4,096 words, merge into the sorted base, remap all tables, and rebuild range trees.
- Use a Fenwick tree for base unigram count sums over `[lo, hi)`, and cumulative `p0` sums for web unigram mass.
- Use a max segment tree over `count + mu1 * p0` to extract the top 6 unigram candidates in `[lo, hi)`.
- Use id-sorted follower lists per bigram context (and a CSR-like sorted array for web bigrams) to merge-join followers in `[lo, hi)`.
- Use open-addressing hash tables for trigram context pairs `(u, v)` and trigram counts `(pair, w)`.

**Learning.** Each submitted prompt is filtered through the prose gate and classified by two shape checks (both require ≤ 25 lines, ≤ 600 UTF-16 units per line, not a slash command, and ≥ 60% non-whitespace prose by UTF-16 length):

- **Typed-like (`8–1,500` UTF-16 units)**: updates n-gram counts and case-tail counts with weight `1.0`. Prompts outside this shape (e.g., pasted logs or very long prompts) update n-gram counts and case-tail counts with weight `0.25`.
- **Learnable (`8–5,000` UTF-16 units)**: additionally applies misspelling folding (canonicalization), increments raw typed occurrence counts (`raw`), updates spelling hygiene flags, and pushes the prompt's canonical words into the 20-prompt session cache. Non-learnable prompts never increment `raw`, never enter the session cache, and never make an unknown word eligible.

**Spelling hygiene.** Prevents the model from offering the user's typing errors:

- **Eligibility**: a `trusted` word is always eligible (never shadowed). An untrusted word is eligible if and only if it is not `shadowed` AND (it is in the web vocabulary OR `raw >= 2`).
- **Canonicalization (folding at learn time)**: for an untrusted word `w` of 5 or more characters in a learnable prompt, enumerate Damerau edit-distance-1 neighbours over ASCII `a–z` (inner deletion `1..n-1`, inner substitution `1..n-1`, inner insertion `1..n`, or adjacent transposition of two distinct characters `0..n-1`; never touching an apostrophe):
  - A personal neighbour (`other_raw > 0`) qualifies if `other_raw >= 3 * (raw[w] + 1)` AND (`other` is `trusted` OR `other_raw >= 10`), scored by `other_raw * 1e12 + web_count` (always preferred over web-only neighbours).
  - A web-only neighbour (`other_raw == 0`) qualifies only while `raw[w] < 3` (`canon_max_count = 3`) and `other` is `trusted` and in the web vocabulary, scored by `web_count`.
  - When `w` folds into a canonical target, n-gram counts, later left-context lookups within the same prompt, and the session cache record the target, while `raw` is incremented for both `w` and the target.
- **Habitual slip shadowing**: a **slip** (symmetric relation) is an adjacent transposition of two distinct non-apostrophe letters (`0..n-1`), or a doubled/undoubled strictly inner non-apostrophe letter (touching neither the first nor last letter). An untrusted word `w` (≥ 5 characters) is marked `shadowed` if and only if any `trusted` word one slip away has `raw[trusted] >= max(3, raw[w] / 3)`.

**Persistence.** On `persist()`:

1. Prune trigrams with weighted count `< 1.0` (seen only in pastes) and drop trigram contexts left empty, keeping unpruned totals on surviving contexts.
2. Write magic header (`PINGRAM\0`), little-endian `u32` version (`1`), and one zstd frame with content checksum storing total count, word strings with `(count, raw)`, bigram follower lists, trigram pairs and counts, case tails, and the session cache prompts.
3. Store words as UTF-8 strings (not ids) so snapshots survive web-prior updates.
4. Write to a temp file in the same directory, `fsync`, and atomically rename.

On load, rebuild the range trees and sweep all hygiene flags. Reject any snapshot with an unknown version or invalid checksum so the caller can wipe and re-ingest from history.

**Operating point.** Replay benchmark over 400 held-out single-line typed prompts (Tab accepts with space; wrong ghost counted once per word):

| Show threshold (`τ`) | Net keystrokes saved (always accept / accept half) | Wrong ghost texts per 100 words |
| -------------------- | -------------------------------------------------- | ------------------------------- |
| `0.00`               | 33.1 % / 22.7 %                                    | 103.4                           |
| **`0.15` (default)** | **32.4 % / 22.1 %**                                | **88.3**                        |
| `0.30`               | 30.3 % / 20.6 %                                    | 54.5                            |
| `0.45`               | 27.0 % / 18.3 %                                    | 30.0                            |

### SmolLM engine

The SmolLM engine runs a small pretrained language model locally, zero-shot, for stronger contextual completions in longer sentences.

**Model files.** Uses SmolLM2-135M (Apache-2.0 license):

| File                               | Source                           | Size   |
| ---------------------------------- | -------------------------------- | ------ |
| Model config (`config.json`)       | `HuggingFaceTB/SmolLM2-135M`     | 704 B  |
| Tokenizer (`tokenizer.json`)       | `HuggingFaceTB/SmolLM2-135M`     | 2.1 MB |
| Weights (`SmolLM2-135M.Q8_0.gguf`) | `QuantFactory/SmolLM2-135M-GGUF` | 145 MB |

- Pin every file to a fixed repository revision and verify exact byte size and SHA-256 digest.
- The interactive agent process downloads the files (showing download progress), not the background service. The background service only checks readiness and serves N-gram until verified files appear.
- Guard downloads with an OS file lock so concurrent agent processes do not race.
- After a failed download, back off for 10 minutes before retrying, staying on N-gram in the meantime.

**Runtime.**

- On macOS with a Metal GPU, run on Metal with `Q8_0` block weights and `f32` activations.
- Elsewhere (or when overridden with `PI_SMOLLM_DEVICE=cpu`), run on CPU using a private thread pool of `clamp(available_parallelism, 1, 8)` threads (`4` fallback).

**Context.** Build the token sequence from four parts:

1. BOS start token (`bos_token_id`, default `0`).
2. Fixed preamble: `"The following is a message that a software engineer typed to an AI coding assistant in a terminal chat.\n"`.
3. Recent typed-like prompt memory (prompts matching the `8–1,500` unit typed-like filter, separated by blank lines `\n\n`, oldest first). Appends grow the window without invalidating the cached KV prefix until total length exceeds 2,500 UTF-16 units, at which point oldest prompts are dropped until ≤ 1,500 UTF-16 units remain (always keeping at least one prompt).
4. Context window over `before`: the last 400 UTF-16 units, extended backward by up to 256 units to the latest anchor word starting after whitespace (an anchor word is one whose FNV-1a hash is divisible by 16, roughly 1 in 16 words). If no anchor falls in that band, cut forward from the 400-unit mark to the next whitespace (or keep the raw tail if no whitespace exists). Anchoring keeps the context start stable across ~16 words so the KV cache stays valid.

**Token healing.** Because BPE tokenizers often merge a leading space with the start of a word (e.g., `" dep"`), the context cannot simply end at the word start:

1. Tokenize `context + prefix` together.
2. Cut at the first token whose end offset exceeds `context.len()`.
3. The tokens before the cut become the model context; the removed tail of `context` (usually a space) is prepended to `prefix` as the search `target`. If the cut offset is not a UTF-8 character boundary, fall back to tokenizing `context` alone with an empty lead.
4. While typing further letters of the same word (`context` unchanged), reuse the cached context tokens and healed lead without re-healing.

**Search.** Uniform-cost best-first search over joint token log-probability:

1. While remaining `target` (`r`) is non-empty:
   - Consider tokens that are proper prefixes of `r`, and tokens starting with `r` whose remainder continues with a word character (or is empty). Keep the top 6 by log-probability.
   - Tokens starting with `r` whose remainder starts with a non-word boundary character are not expanded, but their mass is included in `Z` (accounting for "the prefix is already a finished word").
   - If a covering token contains a word boundary after extending `r`, emit that node as a terminal finished word.
2. Once `r` is fully spelled:
   - If any suffix characters (`out`) have been produced, enqueue a "stop here" terminal candidate with cost `node.cost - log(sum_{b in boundary_ids} P(b))`.
   - If `out` is shorter than 24 characters, expand the top 3 word-continuation tokens (`cont_ids`), marking any token that hits an internal boundary character as terminal.
3. The first terminal node popped from the min-cost queue is the most probable completion. Continue up to `n = 3` distinct completions or until the node-expansion budget (`12 + 4 * (n - 1)`, i.e., `20` for 3 candidates) is spent; if the budget expires, drain already-queued terminal nodes to top up to `n`.

| Search parameter                          | Value         |
| ----------------------------------------- | ------------- |
| Node expansions for the best word         | 12            |
| Extra expansions per additional candidate | 4             |
| Children kept while spelling the target   | 6             |
| Children kept after the target            | 3             |
| Maximum completion length beyond prefix   | 24 characters |

**Confidence.** `min(P(word) / Z, 1.0)`, where `Z` is the prefix-consistent probability mass (starting at `1.0` and refined downward at each target-spelling expansion as `Z += P(node) * (P(consistent_children | node) - 1)`), giving a conservative upper bound on `Z` that includes stopping at the prefix itself.

**Typed-past rule.** For each word, the engine searches for `3` candidates and tracks every word offered with confidence `>= 0.15` (even when `show_threshold` is overridden to `0` for the blend). On later growing prefixes of the same word (`before` unchanged and `utf16_len(prefix)` strictly increasing), previously offered words are skipped so the next candidate is offered instead. Changing `before` or shrinking/retyping `prefix` clears the exclusion set.

**Cache.** Maintain one KV cache over `head + context + search_path`, reusing the longest common token prefix across queries, plus per-node log-prob memos and KV snapshots within a word so branching search costs one single-token forward per node.

**Learning.** Adds each typed-like prompt (`8–1,500` UTF-16 units) to the recent-prompt memory and persists the memory list as a versioned JSON file (`memory.json`, atomic temp-write + rename).

### Blend of SmolLM and N-gram

When the setting is `smollm`, the predict unit queries both N-gram and SmolLM in parallel and blends their answers:

1. Open N-gram with its default show threshold (`0.15`) and SmolLM with show threshold `0` (SmolLM's internal typed-past exclusion still uses `0.15`; the blend applies the final show threshold).
2. If SmolLM fails or its weights are not ready, blend with `smollm = null` (so N-gram passes the blend at `0.3 * c_ngram >= 0.05`, i.e. `c_ngram >= 0.167`).
3. If both engines return the same suffix (case-insensitive), the score is `0.3 * c_ngram + 0.7 * c_smollm`.
4. If the suffixes differ, the N-gram score is `0.3 * c_ngram` and the SmolLM score is `0.7 * c_smollm`.
5. Pick the higher score (ties go to N-gram).
6. Show the completion only if the winning score is `>= 0.05`.

In a replay of 400 held-out prompts, the blend saved 39.6 % of keystrokes, compared to 37.7 % for SmolLM alone and 32.4 % for N-gram alone.

### Apple engine

The Apple engine wraps macOS `NSSpellChecker` completions (macOS only; errors on other platforms):

- Inspects only the current logical line up to the caret.
- Requires a prefix of at least 2 characters (single-character prefixes return nothing).
- Selects the first dictionary completion that is longer than the prefix and case-insensitively starts with it.
- Assigns confidence `1.0`, or `0.25` if the prefix is already a known dictionary word (`the|re`, `is|sue`). With the default show threshold `1.0`, completions on already-finished words are hidden.
- Learns nothing and persists nothing.
- Runs on the daemon process's single AppKit spelling thread (or shares the single process-wide AppKit thread with Autocorrect if both run in the same process). Refer to [One AppKit thread](003-spec-autocorrect.md#one-appkit-thread).

## Runtime flow

<!--
```mermaid
flowchart LR
  key[User types a key] --&gt; gate[Prose gate]
  gate --&gt;|fail| none[No ghost text]
  gate --&gt;|pass| cache[Cache lookup]
  cache --&gt;|hit| show[Show ghost text]
  cache --&gt;|miss| project[Show projected word]
  project --&gt; engine[Background service and engine]
  engine --&gt;|cache the answer| show
  show --&gt;|Tab| tab[Insert word and provisional space]
  show --&gt;|Right| right[Insert word only]
```
-->

![The runtime flow of Word Autocomplete](images/001-word-autocomplete-flow.png)

1. The user edits the draft or moves the caret.
2. The composer checks the conditions in [User-visible behavior](#user-visible-behavior); if any fails, it shows no word completion.
3. The word provider runs the prose gate. If it fails, the provider returns nothing.
4. The provider forms a cache key from `(method, prefix, before)`.
5. On a cache hit, the provider returns the cached suffix (including cached `null` misses). The cache holds up to 256 entries and clears wholesale when full.
6. On a cache miss, the provider schedules a background request using single-flight flow control (no debounce timer):
   - At most one request is active and at most one latest request is queued.
   - A newer miss replaces the queued request.
   - Duplicate keys matching the active or queued request are ignored.
7. While the request is in flight, the provider returns the projected remainder of the last shown word if `before` is unchanged and the last shown word case-insensitively starts with (and is longer than) `prefix`.
8. The client sends `complete` to the daemon unit (30-second timeout, accommodating first-open history ingestion; `feedback` and `sync` use a 10-second timeout). For `smollm`, the client also kicks off non-blocking weight prefetching in the interactive process.
9. If the requested engine is not yet open, the unit lazily opens it:
   1. Create the engine's state directory and spawn its dedicated native thread.
   2. Load persisted state; if corrupt or version-mismatched, wipe the state directory and reopen empty.
   3. Read the history cursor file (`cursor.json`).
   4. If the engine started from empty state (no cursor file), seed it once from Claude Code and Codex `history.jsonl` files (skipping lines starting with `/` and replacing `[Pasted text #N…]` / `[Image #N…]` placeholders with spaces).
   5. Ingest all `history.db` text rows with `id > cursor` in batches of 1,000.
10. The engine computes and returns `(suffix, confidence)` or `null`.
11. The provider stores the answer in the cache (unless the setting generation changed while in flight) and starts any queued request.
12. If the answer changes what the composer last displayed for the active key, the provider bumps its reactive revision so the composer repaints the ghost text.
13. When the user accepts with Tab or Right, the composer inserts the suffix (plus a provisional space on Tab) and sends a fire-and-forget `feedback(..., accepted = true)` call.
14. When the user submits a prompt, the agent writes it to `history.db` and sends a fire-and-forget `sync` call so all open learning engines ingest the new row.

## Learning and persistence

- Each engine has a dedicated state directory per agent directory, plus a `cursor.json` storing the highest ingested `history.db` row id.
- Persistence uses a trailing debounce capped by a maximum dirty age: flush 5 minutes after the last change, or at latest 15 minutes after the first unpersisted change under continuous activity.
- The unit also persists on explicit flush and on stop (including idle shutdown).
- A save writes the engine snapshot first, then updates `cursor.json`.
- After a crash, the next open re-ingests all `history.db` rows past the last persisted cursor, losing no submitted prompts.

## Failure handling

| Failure                                                 | Response                                                                                                        |
| ------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| The service does not answer, or the unit fails to open. | The client fails fast for 30 seconds, logs one warning, and the composer shows no ghost text.                   |
| The connection drops or the unit stopped.               | The client drops its session handle and releases any stale lease; the next call reopens the unit.               |
| A call times out.                                       | The client keeps its session; the composer shows no ghost text.                                                 |
| An engine fails to open.                                | The unit caches the failure for 60 seconds before retrying.                                                     |
| SmolLM weights are not downloaded yet.                  | Not treated as a load failure: the unit rechecks readiness every 5 seconds while the blend serves N-gram alone. |
| A SmolLM forward pass fails.                            | The engine resets its KV cache, marks memory dirty, and returns nothing.                                        |
| Saved engine state is corrupt or version-mismatched.    | The unit deletes the engine's state directory, reopens empty, and re-ingests foreign and local histories.       |
| `cursor.json` is unreadable.                            | The unit resets the cursor to `0` and re-ingests local history (without re-seeding foreign histories).          |

## Constants

| Name                                                                                            | Value                                                              |
| ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| Default setting (`spelling.autocomplete`)                                                       | `auto` (resolves to `ngram`)                                       |
| Context `before` cap                                                                            | 2,000 UTF-16 code units                                            |
| Provider cache limit                                                                            | 256 entries (clear all when full)                                  |
| Client timeouts                                                                                 | `complete`: 30 s; `feedback` / `sync`: 10 s                        |
| Client daemon-unavailable backoff                                                               | 30 s                                                               |
| Unit idle flush-stop / daemon idle exit                                                         | 15 min / 3 s                                                       |
| Persist debounce / max dirty age                                                                | 5 min / 15 min                                                     |
| History ingest batch size                                                                       | 1,000 rows                                                         |
| Engine open retry / SmolLM weights recheck                                                      | 60 s / 5 s                                                         |
| SmolLM download failure backoff                                                                 | 10 min                                                             |
| N-gram smoothing (`mu1`, `d2`/`d3`, `mu2`/`mu3`, `lw`)                                          | `10,000`, `0.9`, `2.0`, `1.0`                                      |
| N-gram web prior size / trusted web count / BOS coverage                                        | 150,000 words / `200,000` / `0.6`                                  |
| N-gram case channel (`case_prior`, `case_strength`)                                             | `0.97`, `2.0`                                                      |
| N-gram caches (`cache_weight`, `decay`, `boost`, `window`, `session_weight`, `session_prompts`) | `0.5`, 500 B, `×5` (`+4.0`), 4,000 B, `0.02`, 20 prompts           |
| N-gram learning caps (`typed_like`, `learnable`, `paste_weight`, `compact_at`)                  | `8–1,500` units, `8–5,000` units, `0.25`, 4,096 overflow words     |
| N-gram hygiene (`min_chars`, `min_count`, `canon_max_count`, `canon_ratio`)                     | `5`, `2`, `3`, `3`                                                 |
| N-gram show threshold                                                                           | `0.15`                                                             |
| SmolLM context / slack / anchor rate / memory trim                                              | 400 / 256 UTF-16 units / 1-in-16 / trim 2,500 → 1,500 UTF-16 units |
| SmolLM search (`max_expand`, `+per_alt`, `top_prefix`, `top_free`, `max_chars`, `alternatives`) | `12`, `4`, `6`, `3`, `24`, `3`                                     |
| SmolLM show / typed-past threshold                                                              | `0.15` (`0` show threshold in blend; typed-past stays `0.15`)      |
| Blend weights (`ngram` / `smollm`) and show threshold                                           | `0.3` / `0.7` and `0.05`                                           |
| Apple min prefix / show threshold                                                               | 2 characters / `1.0` (`0.25` for finished words)                   |
