/**
 * The word model of the process, shared by the /autocomplete command and the
 * composer editor (../editor/). It survives session switches.
 */
import * as fs from "node:fs/promises";
import * as path from "node:path";
import { fileURLToPath } from "node:url";
import { getAgentDir } from "@earendil-works/pi-coding-agent";
import { corpusPath, loadCorpus, loadDictionary, mixCorpus } from "./dictionary.ts";
import { MIN_PREFIX, WordModel } from "./model.ts";
import type { ProseGate } from "./prose.ts";
import { WordProvider } from "./provider.ts";

const BEFORE_LIMIT = 2_000;
const HERE = path.dirname(fileURLToPath(import.meta.url));

export interface State {
	enabled: boolean;
	model: WordModel | null;
	provider: WordProvider;
	startup?: Promise<void>;
	/** Why the dictionary did not load. */
	error?: string;
	/** Set when a corpus file exists, with the error when it did not load. */
	corpus?: { error?: string };
}

const KEY = Symbol.for("pi.word-autocomplete");
const globals = globalThis as { [KEY]?: State };

/** One model for the process. */
export function state(): State {
	let s = globals[KEY];
	if (!s) {
		const created: State = {
			enabled: true,
			model: null,
			provider: new WordProvider(async (before, prefix) => created.model?.complete(before, prefix)?.suffix ?? null),
		};
		s = globals[KEY] = created;
	}
	return s;
}

/** A reload loads new extension code and a new dictionary. */
export function resetState(): void {
	delete globals[KEY];
}

export function configFile(): string {
	return path.join(getAgentDir(), "word-autocomplete", "config.json");
}

/** Loads the config and the dictionary one time for the process. */
export function startModel(): Promise<void> {
	const s = state();
	s.startup ??= load(s).catch((error: unknown) => {
		// The model stays off for this process. The editor works without ghost text.
		s.error = error instanceof Error ? error.message : String(error);
	});
	return s.startup;
}

async function load(s: State): Promise<void> {
	try {
		const config = JSON.parse(await fs.readFile(configFile(), "utf8")) as { enabled?: boolean };
		s.enabled = config.enabled ?? true;
	} catch {
		// No config file: the ghost text is on.
	}
	// Spec 004 kept data from the prompts in this file. This engine writes no such file.
	await fs.rm(path.join(path.dirname(configFile()), "ngram.json.gz"), { force: true }).catch(() => undefined);
	const base = await loadDictionary(HERE);
	const corpus = await loadCorpus(corpusPath(getAgentDir())).catch((error: unknown) => {
		// A broken corpus file never turns off the base dictionary.
		s.corpus = { error: error instanceof Error ? error.message : String(error) };
		return null;
	});
	if (corpus) s.corpus = {};
	s.model = new WordModel(corpus ? mixCorpus(base, corpus) : base);
	s.provider.reset();
}

/** The ghost text for the caret, or null. The caret must be at the end of a prose word. */
export function suggest(lines: string[], cursor: { line: number; col: number }, gate: ProseGate): string | null {
	const s = state();
	if (!s.enabled || !s.model) return null;
	const { line, col } = cursor;
	const text = lines[line] ?? "";
	if (col !== text.length) return null;
	const match = /[\p{L}\p{M}][\p{L}\p{M}']*$/u.exec(text);
	if (!match || match[0].length < MIN_PREFIX) return null;
	let start = match.index;
	for (let i = 0; i < line; i++) start += lines[i].length + 1;
	const full = lines.join("\n");
	if (!gate.isProse(full, start, start + match[0].length)) return null;
	let from = Math.max(0, start - BEFORE_LIMIT);
	// Never start the context on the second half of a surrogate pair.
	if (/[\udc00-\udfff]/.test(full[from] ?? "")) from++;
	return s.provider.get(full.slice(from, start), match[0]);
}
