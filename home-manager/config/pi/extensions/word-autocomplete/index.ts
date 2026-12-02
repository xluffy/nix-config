/**
 * Word autocomplete: shows the rest of the English word that you type as dim
 * ghost text. Tab accepts the word with a space. Right accepts it without a space.
 *
 * Every suggestion is a correctly spelled word from the base English
 * dictionary. The extension does not learn from your prompts and writes
 * nothing about them to disk.
 *
 *   /autocomplete         show the status
 *   /autocomplete on|off  turn the ghost text on or off
 */
import * as fs from "node:fs/promises";
import * as path from "node:path";
import { fileURLToPath } from "node:url";
import { CustomEditor, type ExtensionAPI, getAgentDir } from "@earendil-works/pi-coding-agent";
import { getKeybindings, renderFakeCursor, visibleWidth } from "@earendil-works/pi-tui";
import { corpusPath, loadCorpus, loadDictionary, mixCorpus } from "./dictionary.ts";
import { injectGhost } from "./ghost.ts";
import { MIN_PREFIX, WordModel } from "./model.ts";
import { ProseGate } from "./prose.ts";
import { WordProvider } from "./provider.ts";

const BEFORE_LIMIT = 2_000;
/** Characters that replace the provisional space after Tab. */
const ABSORBERS: Record<string, true> = {
	"-": true,
	".": true,
	",": true,
	";": true,
	":": true,
	"!": true,
	"?": true,
	")": true,
	"]": true,
	"}": true,
};
const [FAKE_START, FAKE_END] = renderFakeCursor("\0").split("\0");
const HERE = path.dirname(fileURLToPath(import.meta.url));

interface State {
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

/** One model for the process. It survives session switches. */
function state(): State {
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

function configFile(): string {
	return path.join(getAgentDir(), "word-autocomplete", "config.json");
}

class WordEditor extends CustomEditor {
	#gate = new ProseGate();
	#provisional: { line: number; col: number } | null = null;

	override render(width: number): string[] {
		const lines = super.render(width);
		const ghost = this.#ghost();
		if (!ghost) return lines;
		return injectGhost(lines, ghost, { start: FAKE_START, end: FAKE_END }, visibleWidth, this.getPaddingX());
	}

	override handleInput(data: string): void {
		const kb = getKeybindings();
		const provisional = this.#provisional;
		this.#provisional = null;
		if (provisional) {
			const { line, col } = this.getCursor();
			if (line === provisional.line && col === provisional.col) {
				// The provisional space absorbs a typed space, and punctuation replaces it.
				if (data === " ") return;
				if (ABSORBERS[data]) {
					super.handleInput("\x7f");
					super.handleInput(data);
					return;
				}
			}
		}
		const tab = kb.matches(data, "tui.input.tab");
		if (tab || kb.matches(data, "tui.editor.cursorRight")) {
			const ghost = this.#ghost();
			if (ghost) {
				this.insertTextAtCursor(tab ? `${ghost} ` : ghost);
				if (tab) this.#provisional = this.getCursor();
				return;
			}
		}
		super.handleInput(data);
	}

	#ghost(): string | null {
		const s = state();
		if (!s.enabled || !s.model || this.isShowingAutocomplete()) return null;
		const lines = this.getLines();
		const { line, col } = this.getCursor();
		const text = lines[line] ?? "";
		if (col !== text.length) return null;
		const match = /[\p{L}\p{M}][\p{L}\p{M}']*$/u.exec(text);
		if (!match || match[0].length < MIN_PREFIX) return null;
		let start = match.index;
		for (let i = 0; i < line; i++) start += lines[i].length + 1;
		const full = lines.join("\n");
		if (!this.#gate.isProse(full, start, start + match[0].length)) return null;
		let from = Math.max(0, start - BEFORE_LIMIT);
		// Never start the context on the second half of a surrogate pair.
		if (/[\udc00-\udfff]/.test(full[from] ?? "")) from++;
		return s.provider.get(full.slice(from, start), match[0]);
	}
}

async function start(s: State): Promise<void> {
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

export default function (pi: ExtensionAPI) {
	pi.on("session_start", (_event, ctx) => {
		if (ctx.mode !== "tui") return;
		const s = state();
		s.startup ??= start(s).catch((error: unknown) => {
			// The model stays off for this process. The editor works without ghost text.
			s.error = error instanceof Error ? error.message : String(error);
		});
		ctx.ui.setEditorComponent((tui, theme, keybindings) => {
			s.provider.onUpdate = () => tui.requestRender();
			return new WordEditor(tui, theme, keybindings);
		});
	});

	pi.on("session_shutdown", event => {
		// A reload loads new extension code and a new dictionary.
		if (event.reason === "reload") delete globals[KEY];
	});

	pi.registerCommand("autocomplete", {
		description: "Word autocomplete: on, off, or status",
		getArgumentCompletions: prefix => {
			const items = ["on", "off"].filter(item => item.startsWith(prefix.trim()));
			return items.length > 0 ? items.map(item => ({ value: item, label: item })) : null;
		},
		handler: async (args, ctx) => {
			const s = state();
			const arg = args.trim();
			if (arg !== "" && arg !== "on" && arg !== "off") {
				ctx.ui.notify("Usage: /autocomplete [on|off]", "warning");
				return;
			}
			if (arg !== "") {
				s.enabled = arg === "on";
				await fs.mkdir(path.dirname(configFile()), { recursive: true });
				await fs.writeFile(configFile(), JSON.stringify({ enabled: s.enabled }));
			}
			const corpus = s.corpus ? (s.corpus.error ? `, corpus error: ${s.corpus.error}` : ", with corpus") : "";
			const model = s.model ? `${s.model.size} words${corpus}` : s.error ? `dictionary error: ${s.error}` : "loading";
			const warning = s.error !== undefined || s.corpus?.error !== undefined;
			ctx.ui.notify(`Word autocomplete: ${s.enabled ? "on" : "off"} (${model})`, warning ? "warning" : "info");
		},
	});
}
