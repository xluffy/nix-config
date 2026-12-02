/**
 * Prose gate: decides which words are natural-language prose.
 *
 * Word completion must never touch code, paths, or commands. The composer and
 * the model both use these rules, so the prompt cache counts only the words
 * that the composer can complete.
 */

export const MAX_BUFFER = 20_000;
export const MAX_LINE = 1_000;

/** One word: letters, combining marks, and inner apostrophes. */
export const WORD = /[\p{L}\p{M}][\p{L}\p{M}']*/gu;

const CODEISH = /[\\/@_=:{}[\]<>]/;
const CAMEL = /\p{Ll}\p{Lu}/u;
const DIGIT = /\p{Nd}/u;
const WHITESPACE = /\s/;

/** `!cmd`, `$ cmd`, `$$ cmd`: the draft runs a local shell command. */
export function isLocalExecutionDraft(text: string): boolean {
	return text.startsWith("!") || /^\$\$?(?:\s|$)/.test(text);
}

/**
 * Copy of `text` with the same length. Code regions become spaces. Newlines stay.
 * Code regions: fenced blocks, inline code spans, HTML comments, and HTML/XML
 * tags together with their content up to the matching close tag.
 */
export function maskNonProse(text: string): string {
	if (!/[`<~]/.test(text)) return text;
	const out = text.split("");
	const masked = new Uint8Array(text.length);
	const blank = (from: number, to: number) => {
		for (let i = from; i < to; i++) {
			masked[i] = 1;
			if (out[i] !== "\n") out[i] = " ";
		}
	};

	// Fenced code blocks, line by line.
	let fence: { ch: string; len: number } | null = null;
	let lineStart = 0;
	while (lineStart <= text.length) {
		let lineEnd = text.indexOf("\n", lineStart);
		if (lineEnd < 0) lineEnd = text.length;
		const line = text.slice(lineStart, lineEnd);
		if (fence) {
			blank(lineStart, lineEnd);
			const close = /^ {0,3}(`{3,}|~{3,})\s*$/.exec(line);
			if (close && close[1][0] === fence.ch && close[1].length >= fence.len) fence = null;
		} else {
			const open = /^ {0,3}(`{3,}|~{3,})/.exec(line);
			if (open) {
				fence = { ch: open[1][0], len: open[1].length };
				blank(lineStart, lineEnd);
			}
		}
		lineStart = lineEnd + 1;
	}

	// Inline code spans, HTML comments, and tags outside fences.
	let i = 0;
	while (i < text.length) {
		if (masked[i]) {
			i++;
			continue;
		}
		const ch = text[i];
		if (ch === "`") {
			let n = 1;
			while (text[i + n] === "`") n++;
			const close = findBacktickRun(text, masked, i + n, n);
			if (close >= 0) {
				blank(i, close + n);
				i = close + n;
			} else {
				i += n;
			}
			continue;
		}
		if (ch === "<") {
			if (text.startsWith("<!--", i)) {
				const end = text.indexOf("-->", i + 4);
				if (end >= 0) {
					blank(i, end + 3);
					i = end + 3;
					continue;
				}
			}
			const tag = /^<(\/?)([A-Za-z][\w:-]*)\b[^<>]*?(\/?)>/.exec(text.slice(i));
			if (tag) {
				const tagEnd = i + tag[0].length;
				if (tag[1] || tag[3]) {
					blank(i, tagEnd);
					i = tagEnd;
					continue;
				}
				const close = findCloseTag(text, tag[2], tagEnd);
				const end = close >= 0 ? close : tagEnd;
				blank(i, end);
				i = end;
				continue;
			}
		}
		i++;
	}
	return out.join("");
}

function findBacktickRun(text: string, masked: Uint8Array, from: number, n: number): number {
	let i = from;
	while (i < text.length) {
		if (text[i] !== "`" || masked[i]) {
			i++;
			continue;
		}
		let run = 1;
		while (text[i + run] === "`") run++;
		if (run === n) return i;
		i += run;
	}
	return -1;
}

/** End offset of the close tag that matches an open tag, or -1. */
function findCloseTag(text: string, name: string, from: number): number {
	const re = new RegExp(`<(\\/?)${name.replace(/[-:]/g, "\\$&")}\\b[^<>]*?(\\/?)>`, "gi");
	re.lastIndex = from;
	let depth = 1;
	for (let m = re.exec(text); m; m = re.exec(text)) {
		if (m[1]) depth--;
		else if (!m[2]) depth++;
		if (depth === 0) return m.index + m[0].length;
	}
	return -1;
}

function lineBounds(text: string, start: number, end: number): [number, number] {
	const from = text.lastIndexOf("\n", start - 1) + 1;
	const nl = text.indexOf("\n", end);
	return [from, nl < 0 ? text.length : nl];
}

/** The word rules: not code, no code-like token, and no command line. */
export function isProseWord(text: string, masked: string, start: number, end: number): boolean {
	if (masked.slice(start, end).trim() === "") return false;
	let tokenStart = start;
	while (tokenStart > 0 && !WHITESPACE.test(text[tokenStart - 1])) tokenStart--;
	let tokenEnd = end;
	while (tokenEnd < text.length && !WHITESPACE.test(text[tokenEnd])) tokenEnd++;
	const token = text.slice(tokenStart, tokenEnd);
	if (CODEISH.test(token) || CAMEL.test(token) || DIGIT.test(token)) return false;
	const [lineStart, lineEnd] = lineBounds(text, start, end);
	const line = text.slice(lineStart, lineEnd).trimStart();
	return !line.startsWith("/") && !line.startsWith("->") && !line.startsWith("=>");
}

/** The full prose gate for one word in the draft. Keeps the mask of the last draft. */
export class ProseGate {
	#text = "";
	#masked = "";

	isProse(text: string, start: number, end: number): boolean {
		if (text.length > MAX_BUFFER || isLocalExecutionDraft(text)) return false;
		const [lineStart, lineEnd] = lineBounds(text, start, end);
		if (lineEnd - lineStart > MAX_LINE) return false;
		if (text !== this.#text) {
			this.#text = text;
			this.#masked = maskNonProse(text);
		}
		return isProseWord(text, this.#masked, start, end);
	}
}
