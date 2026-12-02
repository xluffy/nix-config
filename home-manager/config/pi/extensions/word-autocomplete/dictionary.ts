import * as fs from "node:fs/promises";
import * as path from "node:path";
import { gunzipSync } from "node:zlib";
import type { Dictionary } from "./model.ts";

/** The extra word data from `build-dictionary.py corpus`. */
export interface Corpus {
	/** The share of the corpus in the mix, from 0 to 1. */
	weight: number;
	/** Case form, share of the word in the corpus. */
	words: [string, number][];
	/** Previous word (`<S>` for a sentence start), word, P(word | previous word). */
	pairs: [string, string, number][];
}

async function rows(file: string): Promise<string[][]> {
	return gunzipSync(await fs.readFile(file))
		.toString("utf8")
		.split("\n")
		.filter(Boolean)
		.map(row => row.split("\t"));
}

/** Loads the base dictionary: `dictionary.tsv.gz` and `bigrams.tsv.gz` in a directory. */
export async function loadDictionary(dir: string): Promise<Dictionary> {
	const words: [string, number][] = (await rows(path.join(dir, "dictionary.tsv.gz"))).map(([w, count]) => [
		w,
		Number(count),
	]);
	const bigrams: [string, string, number][] = (await rows(path.join(dir, "bigrams.tsv.gz"))).map(([v, w, p]) => [
		v,
		w,
		Number(p),
	]);
	return { words, bigrams };
}

/** The corpus file that the extension reads, in the agent directory. */
export function corpusPath(agentDir: string): string {
	return path.join(agentDir, "word-autocomplete", "corpus.tsv.gz");
}

/** Loads a corpus file, or null when the file does not exist. */
export async function loadCorpus(file: string): Promise<Corpus | null> {
	let lines: string[][];
	try {
		lines = await rows(file);
	} catch (error) {
		if ((error as NodeJS.ErrnoException).code === "ENOENT") return null;
		throw error;
	}
	const corpus: Corpus = { weight: Number.NaN, words: [], pairs: [] };
	for (const cells of lines) {
		if (cells[0] === "#corpus_weight") corpus.weight = Number(cells[1]);
		else if (cells.length === 2) corpus.words.push([cells[0], Number(cells[1])]);
		else if (cells.length === 3) corpus.pairs.push([cells[0], cells[1], Number(cells[2])]);
	}
	if (!(corpus.weight >= 0 && corpus.weight <= 1)) throw new Error(`${file}: no valid #corpus_weight row`);
	return corpus;
}

/**
 * The base dictionary with the corpus added. The base stays unchanged.
 *
 *   p(w)   = (1 - s) * base share of w + s * corpus share of w
 *   P(w|v) = (1 - s) * base P(w|v)     + s * corpus P(w|v)
 */
export function mixCorpus(base: Dictionary, corpus: Corpus): Dictionary {
	const s = corpus.weight;
	let total = 0;
	for (const [, count] of base.words) total += count;
	const words = new Map<string, [string, number]>();
	for (const [form, count] of base.words) {
		const key = form.toLowerCase();
		if (!words.has(key)) words.set(key, [form, (1 - s) * (count / total)]);
	}
	for (const [form, share] of corpus.words) {
		const key = form.toLowerCase();
		const entry = words.get(key);
		if (entry) entry[1] += s * share;
		else words.set(key, [form, s * share]);
	}
	const pairs = new Map<string, [string, string, number]>();
	for (const [v, w, p] of base.bigrams ?? []) pairs.set(`${v}\t${w}`, [v, w, (1 - s) * p]);
	for (const [v, w, p] of corpus.pairs) {
		const entry = pairs.get(`${v}\t${w}`);
		if (entry) entry[2] += s * p;
		else pairs.set(`${v}\t${w}`, [v, w, s * p]);
	}
	return { words: [...words.values()], bigrams: [...pairs.values()] };
}
