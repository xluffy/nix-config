/**
 * Dictionary word model.
 *
 * Every suggestion is a word from the base English dictionary: correct
 * spellings with frequencies. The model learns nothing from your prompts, so
 * it never suggests your typing errors.
 *
 * Each word gets a score from its frequency, mixed with the web bigram share
 * after the previous word:
 *
 *   p(w)   = frequency share of w
 *   q(w|v) = pweb(w|v) + (1 - S(v)) * p(w)
 *
 * S(v) is the share of the followers of v that the bigram table covers. The
 * score of a word is q divided by the mass of all words under the prefix. The
 * mass includes the prefix itself as a finished word: "the|re" shows only when
 * "there" clearly beats "the". The previous word is never a suggestion and
 * takes no mass: "the the" is a typing error.
 */
import { isProseWord, maskNonProse, WORD } from "./prose.ts";

const TOP_K = 6;
const SHOW_THRESHOLD = 0.15;
const CACHE_WEIGHT = 0.5;
const CACHE_DECAY = 500;
const CACHE_CONTEXT_BOOST = 4;
const MAX_GAP = 64;
/**
 * The most share that the bigram table can take from the frequency share. The
 * rest keeps every word reachable after any previous word.
 */
const MAX_COVER = 0.9;
/** The fewest typed letters that get a ghost text. One letter gives too many wrong words. */
export const MIN_PREFIX = 2;
/** The id of the sentence start in the bigram table. */
const BOS = 0;

const SOFT_GAP = /^[ \t,;\-\u2013\u2014()"*\u201c\u201d\u2018\u2019\n.!?:]*$/u;
const SENTENCE_GAP = /[\n.!?:]/;

export interface Suggestion {
	suffix: string;
	confidence: number;
}

export interface Dictionary {
	/** Word (in its usual case form) to frequency count. */
	words: [string, number][];
	/** Previous word (`<S>` for a sentence start), word, P(word | previous word). */
	bigrams?: [string, string, number][];
}

interface Entry {
	key: string;
	/** The usual case form. */
	form: string;
	share: number;
}

interface Followers {
	/** S(v): the summed probability of the listed followers. */
	cover: number;
	next: Map<number, number>;
}

interface Token {
	id: number;
	end: number;
	v?: number;
}

export class WordModel {
	#entries: Entry[] = [{ key: "<s>", form: "", share: 0 }];
	#ids = new Map<string, number>();
	#bigrams = new Map<number, Followers>();
	#sorted: string[];
	#sortedIds: number[];
	#cumShare: Float64Array;

	constructor(dictionary: Dictionary) {
		let total = 0;
		for (const [, count] of dictionary.words) total += count;
		for (const [form, count] of dictionary.words) {
			const key = form.toLowerCase();
			if (this.#ids.has(key)) continue;
			this.#ids.set(key, this.#entries.length);
			this.#entries.push({ key, form, share: count / total });
		}

		for (const [vWord, wWord, probability] of dictionary.bigrams ?? []) {
			const v = vWord === "<S>" ? BOS : this.#ids.get(vWord);
			const w = this.#ids.get(wWord);
			if (v === undefined || w === undefined) continue;
			let followers = this.#bigrams.get(v);
			if (!followers) {
				followers = { cover: 0, next: new Map() };
				this.#bigrams.set(v, followers);
			}
			followers.next.set(w, probability);
			followers.cover = Math.min(MAX_COVER, followers.cover + probability);
		}

		this.#sortedIds = this.#entries.map((_, id) => id).filter(id => id !== BOS);
		this.#sortedIds.sort((a, b) => {
			const ka = this.#entries[a].key;
			const kb = this.#entries[b].key;
			return ka < kb ? -1 : ka > kb ? 1 : 0;
		});
		this.#sorted = this.#sortedIds.map(id => this.#entries[id].key);
		this.#cumShare = new Float64Array(this.#sortedIds.length + 1);
		for (let i = 0; i < this.#sortedIds.length; i++) {
			this.#cumShare[i + 1] = this.#cumShare[i] + this.#entries[this.#sortedIds[i]].share;
		}
	}

	get size(): number {
		return this.#entries.length - 1;
	}

	/** The rest of the word that the user types, or null. */
	complete(before: string, prefix: string): Suggestion | null {
		const lower = prefix.toLowerCase();
		if (lower.length !== prefix.length || lower.length < MIN_PREFIX) return null;
		const lo = lowerBound(this.#sorted, lower);
		const hi = lowerBound(this.#sorted, `${lower}\uffff`);
		if (lo >= hi) return null;
		const inRange = (id: number) => this.#entries[id].key.startsWith(lower);

		// The previous word and the prompt cache: dictionary words earlier in this draft.
		// The previous word is no completion, so the cache skips it.
		const { tokens, v } = this.#scan(before);
		const cache = new Map<number, number>();
		for (const token of tokens) {
			if (token.id === v) continue;
			let boost = Math.exp(-(before.length - token.end) / CACHE_DECAY);
			if (v !== undefined && token.v === v) boost *= 1 + CACHE_CONTEXT_BOOST;
			cache.set(token.id, (cache.get(token.id) ?? 0) + boost);
		}

		// Two or more capitals ask for a case form such as "NASA". When a case form
		// starts with the prefix, only such words and the typed word itself count.
		const capitals = (prefix.match(/\p{Lu}/gu) ?? []).length >= 2;
		let caseOnly = false;
		for (let i = lo; capitals && !caseOnly && i < hi; i++) {
			const entry = this.#entries[this.#sortedIds[i]];
			caseOnly = entry.key !== lower && entry.form.startsWith(prefix);
		}

		const followers = v === undefined ? undefined : this.#bigrams.get(v);
		const score = (id: number) => {
			const entry = this.#entries[id];
			if (caseOnly && entry.key !== lower && !entry.form.startsWith(prefix)) return 0;
			return followers ? (followers.next.get(id) ?? 0) + (1 - followers.cover) * entry.share : entry.share;
		};

		// Mass of every word under the prefix, the prefix itself included.
		const candidates = new Set<number>();
		let mass = 0;
		if (caseOnly) {
			// The prefix has 2 or more letters, so the range is short. Every case match is a candidate.
			for (let i = lo; i < hi; i++) {
				const id = this.#sortedIds[i];
				const value = score(id);
				if (value <= 0) continue;
				mass += value;
				candidates.add(id);
			}
		} else {
			mass = this.#cumShare[hi] - this.#cumShare[lo];
			if (followers) {
				let web = 0;
				for (const [id, share] of followers.next) if (inRange(id)) web += share;
				mass = web + (1 - followers.cover) * mass;
				const top = [...followers.next].filter(([id]) => inRange(id)).sort((a, b) => b[1] - a[1]);
				for (const [id] of top.slice(0, TOP_K)) candidates.add(id);
			}
			for (const id of this.#topWords(lo, hi)) candidates.add(id);
			for (const id of cache.keys()) if (inRange(id)) candidates.add(id);
		}
		if (v !== undefined && v !== BOS && inRange(v)) mass -= score(v);
		if (mass <= 0) return null;
		let cacheTotal = 0;
		for (const [id, value] of cache) if (inRange(id) && score(id) > 0) cacheTotal += value;
		const norm = 1 + CACHE_WEIGHT * cacheTotal;

		let best: { id: number; score: number } | null = null;
		for (const id of candidates) {
			const entry = this.#entries[id];
			if (id === v || entry.key.length <= lower.length || !fits(entry.form, prefix)) continue;
			const value = (score(id) / mass + CACHE_WEIGHT * (cache.get(id) ?? 0)) / norm;
			if (!best || value > best.score) best = { id, score: value };
		}
		if (!best || best.score < SHOW_THRESHOLD) return null;
		return { suffix: suffixFor(this.#entries[best.id], prefix), confidence: Math.min(1, best.score) };
	}

	/**
	 * Dictionary words in prose, with the previous word of each, and the
	 * previous word of the word that starts at the end of the text.
	 */
	#scan(text: string): { tokens: Token[]; v?: number } {
		const masked = maskNonProse(text);
		const tokens: Token[] = [];
		let prev: number | undefined = BOS;
		let prevEnd = 0;
		for (const m of text.matchAll(WORD)) {
			const start = m.index;
			const end = start + m[0].length;
			prev = afterGap(prev, text.slice(prevEnd, start));
			prevEnd = end;
			const id = isProseWord(text, masked, start, end) ? this.#ids.get(m[0].toLowerCase()) : undefined;
			if (id !== undefined) tokens.push({ id, end, v: prev });
			prev = id;
		}
		return { tokens, v: afterGap(prev, text.slice(prevEnd)) };
	}

	*#topWords(lo: number, hi: number): Generator<number> {
		const top: { id: number; share: number }[] = [];
		for (let i = lo; i < hi; i++) {
			const id = this.#sortedIds[i];
			const share = this.#entries[id].share;
			if (top.length === TOP_K && share <= top[TOP_K - 1].share) continue;
			if (top.length === TOP_K) top.pop();
			top.push({ id, share });
			top.sort((a, b) => b.share - a.share);
		}
		for (const item of top) yield item.id;
	}
}

/** The previous word after the gap between two words, or undefined when the gap breaks the context. */
function afterGap(prev: number | undefined, gap: string): number | undefined {
	if (gap.length > MAX_GAP || !SOFT_GAP.test(gap)) return undefined;
	return SENTENCE_GAP.test(gap) ? BOS : prev;
}

/**
 * False when the prefix has a small letter where the case form has a capital.
 * The ghost text cannot change typed letters, so "monda" never gives "monday".
 */
function fits(form: string, prefix: string): boolean {
	for (let i = 0; i < prefix.length; i++) {
		if (form[i] !== prefix[i] && form[i] !== form[i].toLowerCase()) return false;
	}
	return true;
}

/**
 * The rest of the case form. After a prefix in capitals only, the rest is in
 * capitals too, unless the case form itself starts with the prefix.
 */
function suffixFor(entry: Entry, prefix: string): string {
	const rest = entry.form.slice(prefix.length);
	if (entry.form.startsWith(prefix)) return rest;
	return prefix === prefix.toUpperCase() && prefix !== prefix.toLowerCase() ? rest.toUpperCase() : rest;
}

function lowerBound(sorted: string[], key: string): number {
	let lo = 0;
	let hi = sorted.length;
	while (lo < hi) {
		const mid = (lo + hi) >>> 1;
		if (sorted[mid] < key) lo = mid + 1;
		else hi = mid;
	}
	return lo;
}
