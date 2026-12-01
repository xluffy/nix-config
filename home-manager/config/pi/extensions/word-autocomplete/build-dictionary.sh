#!/usr/bin/env bash
# Build the base English dictionary for word autocomplete:
#   dictionary.tsv.gz  correctly spelled American English words with frequencies
#   bigrams.tsv.gz     word pairs of those words, with sentence-start (<S>) rows
#
# Spelling: SCOWLv2 (https://github.com/en-wl/wordlist), size 70, American,
#   MIT-like license. Only words in SCOWL are in the dictionary, so a ghost
#   text always shows a correct spelling.
# Frequency: wordfreq (https://github.com/rspeer/wordfreq), data CC BY-SA 4.0.
# Word pairs: Norvig web bigram counts (https://norvig.com/ngrams), MIT license.
#   They only rank words by the previous word.
#
# Needs: git, make, python3 with sqlite3, uvx, curl.
set -euo pipefail

SCOWL_TAG="rel-2026.02.25"
WORDFREQ="wordfreq==3.1.1"

out="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

git -c advice.detachedHead=false clone -q --depth 1 --branch "$SCOWL_TAG" https://github.com/en-wl/wordlist "$work/scowl"
make -C "$work/scowl" >"$work/make.log" 2>&1 || {
	cat "$work/make.log" >&2
	exit 1
}
(cd "$work/scowl" && ./scowl --db scowl.db word-list 70 A 1 2>/dev/null) >"$work/scowl.txt"
curl -fsSL --retry 3 -o "$work/count_1w.txt" https://www.norvig.com/ngrams/count_1w.txt
curl -fsSL --retry 3 -o "$work/count_2w.txt" https://www.norvig.com/ngrams/count_2w.txt

uvx --from "$WORDFREQ" python - "$work/scowl.txt" "$work/count_1w.txt" "$work/count_2w.txt" "$out" <<'PY'
import gzip
import io
import re
import sys

from wordfreq import word_frequency

scowl_file, unigram_file, bigram_file, out = sys.argv[1:]
# Letters and inner apostrophes only: "don't" and "it's" are words, "e-mail" is not.
word = re.compile(r"^[^\W\d_](?:[^\W\d_']|'(?=[^\W\d_]))*$")


def gz_writer(name):
    # mtime=0: the same data gives the same bytes, so git shows no false change.
    return io.TextIOWrapper(gzip.GzipFile(f"{out}/{name}", "wb", compresslevel=9, mtime=0), encoding="utf-8")


counts = {}
forms = {}
for line in open(scowl_file, encoding="utf-8"):
    form = line.strip()
    if not word.match(form):
        continue
    key = form.lower()
    frequency = word_frequency(key, "en")
    if frequency <= 0:
        continue
    counts[key] = max(1, round(frequency * 1e9))
    # Keep the lowercase form when SCOWL has more than one case form.
    if key not in forms or form == key:
        forms[key] = form

with gz_writer("dictionary.tsv.gz") as f:
    for key in sorted(counts, key=lambda k: (-counts[k], k)):
        f.write(f"{forms[key]}\t{counts[key]}\n")

# P(w | v) = c(v w) / c(v), both from the Norvig web counts. A sentence start
# has no unigram count: the <S> rows cover about 60 % of all sentence starts.
SENTENCE_COVERAGE = 0.6
unigrams = {}
for line in open(unigram_file, encoding="utf-8"):
    w, _, count = line.rstrip("\n").partition("\t")
    unigrams[w] = int(count)
rows = []
for line in open(bigram_file, encoding="utf-8"):
    pair, _, count = line.rstrip("\n").partition("\t")
    v, _, w = pair.partition(" ")
    if (v == "<S>" or v in counts) and w in counts:
        rows.append((v, w, int(count)))
unigrams["<S>"] = sum(c for v, _, c in rows if v == "<S>") / SENTENCE_COVERAGE

with gz_writer("bigrams.tsv.gz") as f:
    for v, w, count in rows:
        if unigrams.get(v):
            f.write(f"{v}\t{w}\t{min(1.0, count / unigrams[v]):.4g}\n")

print(f"{len(counts)} words", file=sys.stderr)
PY
