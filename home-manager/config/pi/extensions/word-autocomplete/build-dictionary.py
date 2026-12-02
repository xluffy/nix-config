#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["regex", "wordfreq==3.1.1"]
# ///
"""Build the word data of pi word autocomplete.

base: the base English dictionary, in git, next to this script.
  dictionary.tsv.gz  correctly spelled American English words with frequencies
  bigrams.tsv.gz     word pairs of those words, with sentence-start (<S>) rows

  Spelling    SCOWLv2 (https://github.com/en-wl/wordlist), size 70, American,
              MIT-like license. Only SCOWL words go into the output, so a
              ghost text always shows a correct spelling.
  Frequency   wordfreq (https://github.com/rspeer/wordfreq), data CC BY-SA 4.0.
  Word pairs  Norvig web bigram counts (https://norvig.com/ngrams), MIT license.

corpus: an extra file, outside git, from the text sources in your corpus file.
  corpus.tsv.gz      corpus weight, word shares, and word pair probabilities,
                     in ~/.pi/agent/word-autocomplete/ ($PI_CODING_AGENT_DIR)

  The script counts SCOWL words in prose only, with the rules of prose.ts.
  Only counts go into the output, never the text. The extension loads the
  base files and adds this file when it exists. The base files do not change.

Usage:
  ./build-dictionary.py base                                 rebuild the base files
  ./build-dictionary.py corpus ~/corpus.toml                 build corpus.tsv.gz
  ./build-dictionary.py corpus F --group mine                one group (repeat for more)
  ./build-dictionary.py corpus F --out /tmp/corpus.tsv.gz    write somewhere else

Needs: uv and git. Downloads stay in $XDG_CACHE_HOME/pi-word-autocomplete
(default ~/.cache/pi-word-autocomplete). A second run uses the cache.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import tomllib
import urllib.request
from bisect import bisect_right
from collections import Counter
from collections.abc import Iterator
from contextlib import contextmanager
from functools import lru_cache
from html.parser import HTMLParser
from pathlib import Path
from typing import TextIO

import regex
from wordfreq import word_frequency

HERE = Path(__file__).resolve().parent
SCOWL_REPO = "https://github.com/en-wl/wordlist"
SCOWL_TAG = "rel-2026.02.25"
NORVIG = "https://www.norvig.com/ngrams"
BOS = "<S>"
# A sentence start has no unigram count: the <S> rows cover about 60 % of all sentence starts.
SENTENCE_COVERAGE = 0.6
SETTINGS = ("corpus_weight", "min_pair", "pair_floor")

# Letters and inner apostrophes only: "don't" and "it's" are words, "e-mail" is not.
SCOWL_WORD = re.compile(r"^[^\W\d_](?:[^\W\d_']|'(?=[^\W\d_]))*$")

# The word and gap rules of prose.ts and model.ts.
WORD = regex.compile(r"[\p{L}\p{M}][\p{L}\p{M}']*")
TOKEN = regex.compile(r"\S+")
CODEISH = regex.compile(r"[\\/@_=:{}\[\]<>]")
CAMEL = regex.compile(r"\p{Ll}\p{Lu}")
DIGIT = regex.compile(r"\p{Nd}")
SOFT_GAP = regex.compile(r"[ \t,;\-\u2013\u2014()\"*\u201c\u201d\u2018\u2019\n.!?:]*")
SENTENCE_GAP = regex.compile(r"[\n.!?:]")
MAX_GAP = 64

# The code regions of maskNonProse in prose.ts.
FENCE_OPEN = re.compile(r" {0,3}(`{3,}|~{3,})")
FENCE_CLOSE = re.compile(r" {0,3}(`{3,}|~{3,})\s*$")
TAG = re.compile(r"<(/?)([A-Za-z][\w:-]*)\b[^<>]*?(/?)>", re.ASCII)
BACKTICKS = re.compile(r"`+")
SPECIAL = re.compile(r"[`<]")

# Markdown parts that are not prose.
FRONT_MATTER = re.compile(r"\A(?:---|\+\+\+)\n.*?\n(?:---|\+\+\+)[ \t]*(?:\n|\Z)", re.S)
TEMPLATE = re.compile(r"\{\{.{0,500}?\}\}|\{%.{0,500}?%\}", re.S)
IMAGE = re.compile(r"!\[[^\]\n]*\]\([^)\n]*\)")
LINK = re.compile(r"\[([^\]\n]+)\]\([^)\n]*\)")
REFERENCE = re.compile(r"\[([^\]\n]+)\]\[[^\]\n]*\]")
LINK_DEFINITION = re.compile(r"^ {0,3}\[[^\]\n]+\]:.*$", re.M)
MARKDOWN = {".md", ".markdown", ".mdx"}
PLAIN = {".txt"}


def log(message: str) -> None:
    print(message, file=sys.stderr)


def run(command: list[str], cwd: Path | None = None) -> str:
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, encoding="utf-8")
    if result.returncode != 0:
        sys.exit(f"failed: {' '.join(command)}\n{result.stderr.strip() or result.stdout.strip()}")
    return result.stdout


def write_atomic(path: Path, data: str | bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + ".tmp")
    if isinstance(data, str):
        temporary.write_text(data, encoding="utf-8")
    else:
        temporary.write_bytes(data)
    temporary.replace(path)


def download(url: str, target: Path) -> Path:
    """Downloads a URL once. Later runs read the cached file."""
    if target.exists():
        return target
    log(f"downloading {url}")
    request = urllib.request.Request(url, headers={"User-Agent": "pi-word-autocomplete-build"})
    for attempt in range(1, 4):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                write_atomic(target, response.read())
            return target
        except OSError as error:
            if attempt == 3:
                sys.exit(f"download failed: {url}: {error}")
            time.sleep(2 * attempt)
    return target


def scowl_forms(cache: Path) -> dict[str, str]:
    """Lowercase key to case form, for each SCOWL size 70 American word."""
    target = cache / f"scowl-{SCOWL_TAG}-70-A.txt"
    if not target.exists():
        log(f"building the SCOWL word list {SCOWL_TAG}")
        with tempfile.TemporaryDirectory() as work:
            repo = Path(work)
            run(["git", "-c", "advice.detachedHead=false", "clone", "-q", "--depth", "1",
                 "--branch", SCOWL_TAG, SCOWL_REPO, str(repo)])
            run([sys.executable, "combine.py", "create-db", "scowl.db"], cwd=repo)
            words = run([sys.executable, "scowl", "--db", "scowl.db", "word-list", "70", "A", "1"], cwd=repo)
            write_atomic(target, words)
    forms: dict[str, str] = {}
    for line in target.read_text(encoding="utf-8").splitlines():
        form = line.strip()
        if not SCOWL_WORD.match(form):
            continue
        key = form.lower()
        # Keep the lowercase form when SCOWL has more than one case form.
        if key not in forms or form == key:
            forms[key] = form
    return forms


def glob_root(pattern: str) -> str:
    """The directory part of a glob pattern before the first wildcard."""
    parts: list[str] = []
    for part in pattern.split("/")[:-1]:
        if any(ch in part for ch in "*?["):
            break
        parts.append(part)
    return "/".join(parts)


def git_checkout(url: str, rev: str, include: list[str], cache: Path) -> Path:
    """A sparse checkout of the include directories at one revision, kept in the cache."""
    owner, repo = url.rstrip("/").removesuffix(".git").split("/")[-2:]
    dirs = sorted({glob_root(pattern) for pattern in include} - {""})
    key = hashlib.sha256("\n".join(dirs).encode()).hexdigest()[:8]
    target = cache / "git" / f"{owner}-{repo}-{rev[:12]}-{key}"
    if target.is_dir():
        return target
    log(f"fetching {owner}/{repo} at {rev[:12]}")
    work = target.with_name(target.name + ".tmp")
    shutil.rmtree(work, ignore_errors=True)
    work.mkdir(parents=True)

    def git(*args: str) -> None:
        run(["git", *args], cwd=work)

    git("init", "-q")
    git("remote", "add", "origin", url)
    git("sparse-checkout", "set", "--cone", *dirs)
    git("fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", rev)
    git("-c", "advice.detachedHead=false", "checkout", "-q", "FETCH_HEAD")
    work.rename(target)
    return target


class HtmlText(HTMLParser):
    """The visible prose of a web page: <article>, else <main>, else the whole page."""

    SKIP = frozenset({"aside", "button", "code", "footer", "form", "header", "kbd", "nav", "noscript",
                      "pre", "samp", "script", "select", "style", "svg", "template"})
    BLOCK = frozenset({"address", "article", "blockquote", "br", "dd", "div", "dl", "dt", "figcaption",
                       "h1", "h2", "h3", "h4", "h5", "h6", "hr", "li", "main", "ol", "p", "section",
                       "table", "td", "th", "tr", "ul"})

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.parts: dict[str, list[str]] = {"article": [], "main": [], "page": []}
        self.depth: Counter[str] = Counter()

    def emit(self, text: str) -> None:
        if self.depth["skip"]:
            return
        self.parts["page"].append(text)
        for name in ("article", "main"):
            if self.depth[name]:
                self.parts[name].append(text)

    def handle_starttag(self, tag: str, attrs: list) -> None:
        if tag in self.SKIP or tag in self.BLOCK:
            self.emit("\n")
        if tag in self.SKIP:
            self.depth["skip"] += 1
        if tag in ("article", "main"):
            self.depth[tag] += 1

    def handle_endtag(self, tag: str) -> None:
        if tag in self.SKIP:
            self.depth["skip"] = max(0, self.depth["skip"] - 1)
        if tag in ("article", "main"):
            self.depth[tag] = max(0, self.depth[tag] - 1)
        if tag in self.SKIP or tag in self.BLOCK:
            self.emit("\n")

    def handle_data(self, data: str) -> None:
        # Line breaks in HTML source are spaces. Only block tags end a line.
        self.emit(re.sub(r"\s+", " ", data))

    def text(self) -> str:
        for name in ("article", "main"):
            text = "".join(self.parts[name])
            if len(text.split()) >= 50:
                return text
        return "".join(self.parts["page"])


def html_text(raw: str) -> str:
    parser = HtmlText()
    parser.feed(raw)
    parser.close()
    return parser.text()


def markdown_text(raw: str) -> str:
    """Markdown without front matter, templates, images, and link targets.

    Removed parts become a line break, so the words on each side never form a pair.
    """
    text = FRONT_MATTER.sub("", raw, count=1)
    text = TEMPLATE.sub("\n", text)
    text = IMAGE.sub("\n", text)
    text = LINK.sub(r"\1", text)
    text = REFERENCE.sub(r"\1", text)
    return LINK_DEFINITION.sub("", text)


def prose_text(name: str, raw: str, web: bool) -> str:
    suffix = Path(name.split("?")[0]).suffix.lower()
    if suffix in MARKDOWN:
        return markdown_text(raw)
    if suffix in PLAIN:
        return raw
    if web or suffix in {".html", ".htm"}:
        return html_text(raw)
    return raw


def mask_non_prose(text: str) -> bytearray:
    """1 for each character in a code region, as maskNonProse in prose.ts."""
    masked = bytearray(len(text))
    if not re.search(r"[`<~]", text):
        return masked

    def blank(start: int, end: int) -> None:
        masked[start:end] = b"\x01" * (end - start)

    # Fenced code blocks, line by line.
    fence: tuple[str, int] | None = None
    start = 0
    for line in text.split("\n"):
        end = start + len(line)
        if fence:
            blank(start, end)
            close = FENCE_CLOSE.match(line)
            if close and close[1][0] == fence[0] and len(close[1]) >= fence[1]:
                fence = None
        elif opening := FENCE_OPEN.match(line):
            fence = (opening[1][0], len(opening[1]))
            blank(start, end)
        start = end + 1

    # Inline code spans, HTML comments, and tags outside fences.
    i = 0
    while (found := SPECIAL.search(text, i)) is not None:
        i = found.start()
        if masked[i]:
            i += 1
            continue
        if text[i] == "`":
            count = BACKTICKS.match(text, i).end() - i
            close = find_backtick_run(text, masked, i + count, count)
            if close >= 0:
                blank(i, close + count)
                i = close + count
            else:
                i += count
            continue
        if text.startswith("<!--", i) and (end := text.find("-->", i + 4)) >= 0:
            blank(i, end + 3)
            i = end + 3
            continue
        tag = TAG.match(text, i)
        if tag:
            end = tag.end() if tag[1] or tag[3] else max(find_close_tag(text, tag[2], tag.end()), tag.end())
            blank(i, end)
            i = end
            continue
        i += 1
    return masked


def find_backtick_run(text: str, masked: bytearray, start: int, count: int) -> int:
    i = start
    while (i := text.find("`", i)) >= 0:
        if masked[i]:
            i += 1
            continue
        run_length = BACKTICKS.match(text, i).end() - i
        if run_length == count:
            return i
        i += run_length
    return -1


@lru_cache(maxsize=256)
def close_tag_pattern(name: str) -> re.Pattern[str]:
    return re.compile(rf"<(/?){re.escape(name)}\b[^<>]*?(/?)>", re.IGNORECASE | re.ASCII)


def find_close_tag(text: str, name: str, start: int) -> int:
    """End offset of the close tag that matches an open tag, or -1."""
    depth = 1
    for match in close_tag_pattern(name.lower()).finditer(text, start):
        if match[1]:
            depth -= 1
        elif not match[2]:
            depth += 1
        if depth == 0:
            return match.end()
    return -1


def after_gap(prev: str | None, gap: str) -> str | None:
    """The previous word after the gap between two words, or None when the gap breaks the context."""
    if len(gap) > MAX_GAP or not SOFT_GAP.fullmatch(gap):
        return None
    return BOS if SENTENCE_GAP.search(gap) else prev


def count_prose(text: str, keys: dict[str, str], words: Counter, pairs: Counter, weight: float) -> int:
    """Counts the dictionary words in prose and their pairs, as the scan in model.ts. Returns the word count."""
    masked = mask_non_prose(text)
    line_starts: list[int] = []
    line_ok: list[bool] = []
    start = 0
    for line in text.split("\n"):
        line_starts.append(start)
        line_ok.append(not line.lstrip().startswith(("/", "->", "=>")))
        start += len(line) + 1
    token_starts: list[int] = []
    token_ok: list[bool] = []
    for token in TOKEN.finditer(text):
        token_starts.append(token.start())
        token_ok.append(not (CODEISH.search(token[0]) or CAMEL.search(token[0]) or DIGIT.search(token[0])))

    counted = 0
    prev: str | None = BOS
    prev_end = 0
    for match in WORD.finditer(text):
        start, end = match.span()
        prev = after_gap(prev, text[prev_end:start])
        prev_end = end
        key = match[0].lower()
        prose = (key in keys and masked.find(0, start, end) >= 0
                 and token_ok[bisect_right(token_starts, start) - 1]
                 and line_ok[bisect_right(line_starts, start) - 1])
        word = key if prose else None
        if word is not None:
            counted += 1
            words[word] += weight
            if prev is not None:
                pairs[prev, word] += weight
        prev = word
    return counted


def source_documents(source: dict, base: Path, cache: Path) -> Iterator[tuple[str, str]]:
    if "url" in source:
        url = source["url"]
        target = cache / "url" / hashlib.sha256(url.encode()).hexdigest()[:16]
        yield url, download(url, target).read_text(encoding="utf-8", errors="replace")
        return
    include = source.get("include", ["**/*.md"])
    if "git" in source:
        root = git_checkout(source["git"], source["rev"], include, cache)
    else:
        root = (base / Path(source["path"]).expanduser()).resolve()
    if not root.is_dir():
        sys.exit(f"not a directory: {root}")
    for path in sorted({p for pattern in include for p in root.glob(pattern) if p.is_file()}):
        yield str(path), path.read_text(encoding="utf-8", errors="replace")


def load_manifest(path: Path, only: list[str]) -> tuple[dict, dict[str, float], list[dict]]:
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    settings = data.get("settings", {})
    missing = [name for name in SETTINGS if name not in settings]
    if missing:
        sys.exit(f"{path}: [settings] needs {', '.join(missing)}")
    groups = data.get("groups", {})
    unknown = sorted(set(only) - set(groups))
    if unknown:
        sys.exit(f"{path}: unknown group {', '.join(unknown)}")
    sources = []
    for source in data.get("source", []):
        label = source.get("name", "?")
        if source.get("group") not in groups:
            sys.exit(f"{path}: source {label}: unknown group {source.get('group')!r}")
        if sum(kind in source for kind in ("git", "path", "url")) != 1:
            sys.exit(f"{path}: source {label}: needs exactly one of git, path, or url")
        if "git" in source and "rev" not in source:
            sys.exit(f"{path}: source {label}: a git source needs rev")
        if (not only or source["group"] in only) and groups[source["group"]] > 0:
            sources.append(source)
    return settings, groups, sources


def count_corpus(sources: list[dict], groups: dict[str, float], base: Path, cache: Path,
                 keys: dict[str, str]) -> tuple[Counter, Counter]:
    """Weighted word counts and word pair counts of all sources. A group weight multiplies its counts."""
    words: Counter = Counter()
    pairs: Counter = Counter()
    for source in sources:
        weight = groups[source["group"]]
        files = counted = 0
        for name, raw in source_documents(source, base, cache):
            counted += count_prose(prose_text(name, raw, "url" in source), keys, words, pairs, weight)
            files += 1
        label = source.get("name") or source.get("git") or source.get("path") or source.get("url")
        log(f"{source['group']:<10} {label}: {files} files, {counted} words")
    return words, pairs


@contextmanager
def gz_writer(target: Path) -> Iterator[TextIO]:
    """Writes target through a temporary file. mtime=0: the same data gives the same bytes."""
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as work:
        path = Path(work) / target.name
        with io.TextIOWrapper(gzip.GzipFile(str(path), "wb", compresslevel=9, mtime=0), encoding="utf-8") as f:
            yield f
        os.replace(path, target)


def default_cache() -> Path:
    return Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "pi-word-autocomplete"


def default_corpus_file() -> Path:
    """The file that the extension reads: <agent dir>/word-autocomplete/corpus.tsv.gz."""
    agent = Path(os.environ.get("PI_CODING_AGENT_DIR") or Path.home() / ".pi" / "agent").expanduser()
    return agent / "word-autocomplete" / "corpus.tsv.gz"


def build_base(out: Path, cache: Path) -> None:
    """dictionary.tsv.gz and bigrams.tsv.gz from SCOWL, wordfreq, and Norvig."""
    forms = scowl_forms(cache)
    counts: dict[str, int] = {}
    for key in forms:
        frequency = word_frequency(key, "en")
        if frequency > 0:
            counts[key] = max(1, round(frequency * 1e9))
    with gz_writer(out / "dictionary.tsv.gz") as f:
        for key in sorted(counts, key=lambda k: (-counts[k], k)):
            f.write(f"{forms[key]}\t{counts[key]}\n")

    # P(w | v) = c(v w) / c(v), both from the Norvig web counts.
    unigram_file = download(f"{NORVIG}/count_1w.txt", cache / "norvig" / "count_1w.txt")
    bigram_file = download(f"{NORVIG}/count_2w.txt", cache / "norvig" / "count_2w.txt")
    unigrams: dict[str, float] = {}
    for line in unigram_file.read_text(encoding="utf-8").splitlines():
        w, _, count = line.partition("\t")
        unigrams[w] = int(count)
    rows = []
    for line in bigram_file.read_text(encoding="utf-8").splitlines():
        pair, _, count = line.partition("\t")
        v, _, w = pair.partition(" ")
        if (v == BOS or v in counts) and w in counts:
            rows.append((v, w, int(count)))
    unigrams[BOS] = sum(c for v, _, c in rows if v == BOS) / SENTENCE_COVERAGE

    written = 0
    with gz_writer(out / "bigrams.tsv.gz") as f:
        for v, w, count in rows:
            if unigrams.get(v):
                f.write(f"{v}\t{w}\t{min(1.0, count / unigrams[v]):.4g}\n")
                written += 1
    log(f"{len(counts)} words, {written} word pairs -> {out}")


def build_corpus(manifest: Path, only: list[str], out: Path, cache: Path) -> None:
    """corpus.tsv.gz: one #corpus_weight row, word rows (form, share), and pair rows (v, w, P(w | v))."""
    settings, groups, sources = load_manifest(manifest, only)
    weight = float(settings["corpus_weight"])
    if not 0 <= weight <= 1:
        sys.exit(f"{manifest}: corpus_weight must be from 0 to 1")
    forms = scowl_forms(cache)
    words, pairs = count_corpus(sources, groups, manifest.parent, cache, forms)
    total = sum(words.values())
    if not total:
        sys.exit(f"{manifest}: the sources have no words to count")

    # P(w | v) = c(v w) / (c(v) + pair_floor). The floor gives a rare previous word little pair mass.
    context: Counter = Counter()
    for (v, _), count in pairs.items():
        context[v] += count
    kept = sorted(
        ((v, w), count / (context[v] + settings["pair_floor"]))
        for (v, w), count in pairs.items()
        if count >= settings["min_pair"]
    )
    with gz_writer(out) as f:
        f.write(f"#corpus_weight\t{weight}\n")
        for key in sorted(words, key=lambda k: (-words[k], k)):
            f.write(f"{forms[key]}\t{words[key] / total:.6g}\n")
        for (v, w), value in kept:
            f.write(f"{v}\t{w}\t{value:.4g}\n")
    log(f"{len(words)} words, {len(kept)} word pairs, corpus weight {weight} -> {out}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--cache", type=Path, default=default_cache(), help="the download cache")
    commands = parser.add_subparsers(dest="command", required=True)
    base = commands.add_parser("base", parents=[common], help="rebuild dictionary.tsv.gz and bigrams.tsv.gz")
    base.add_argument("--out", type=Path, default=HERE, help="the output directory (default: next to this script)")
    corpus = commands.add_parser("corpus", parents=[common], help="build corpus.tsv.gz from your corpus file")
    corpus.add_argument("manifest", type=Path, help="your corpus file (format: corpus.toml)")
    corpus.add_argument("--group", action="append", default=[], help="use only this group (repeat for more)")
    corpus.add_argument("--out", type=Path, default=default_corpus_file(),
                        help="the output file (default: the file that the extension reads)")
    args = parser.parse_args()
    if args.command == "base":
        build_base(args.out, args.cache)
    else:
        build_corpus(args.manifest.expanduser().resolve(), args.group, args.out.expanduser(), args.cache)


if __name__ == "__main__":
    main()
