import { describe, expect, test } from "bun:test";
import { type Corpus, mixCorpus } from "../home-manager/config/pi/extensions/word-autocomplete/dictionary";
import { injectGhost } from "../home-manager/config/pi/extensions/word-autocomplete/ghost";
import { type Dictionary, WordModel } from "../home-manager/config/pi/extensions/word-autocomplete/model";
import { maskNonProse, ProseGate } from "../home-manager/config/pi/extensions/word-autocomplete/prose";
import { WordProvider } from "../home-manager/config/pi/extensions/word-autocomplete/provider";

const WORDS: [string, number][] = [
	["the", 1_000_000],
	["there", 50_000],
	["test", 40_000],
	["tests", 30_000],
	["receive", 20_000],
	["recipe", 5_000],
	["run", 10_000],
	["use", 8_000],
];

function model(extra: Partial<Dictionary> = {}): WordModel {
	return new WordModel({ words: WORDS, ...extra });
}

describe("prose gate", () => {
	test("masks code regions and keeps the text length", () => {
		const text = "see `foo bar` and <b>bold</b>\n```\ncode here\n```\nok";
		const masked = maskNonProse(text);
		expect(masked.length).toBe(text.length);
		expect(masked).not.toContain("foo");
		expect(masked).not.toContain("bold");
		expect(masked).not.toContain("code here");
		expect(masked).toContain("see");
		expect(masked.endsWith("ok")).toBe(true);
	});

	test("rejects paths, identifiers, camelCase, and slash commands", () => {
		const gate = new ProseGate();
		const at = (text: string, word: string) => gate.isProse(text, text.lastIndexOf(word), text.lastIndexOf(word) + word.length);
		expect(at("please refactor", "refactor")).toBe(true);
		expect(at("open src/parser", "parser")).toBe(false);
		expect(at("call my_func", "func")).toBe(false);
		expect(at("use fooBar", "fooBar")).toBe(false);
		expect(at("/model claude", "claude")).toBe(false);
		expect(at("!ls docs", "docs")).toBe(false);
	});
});

describe("word model", () => {
	test("completes to the more frequent dictionary word", () => {
		expect(model().complete("", "rec")?.suffix).toBe("eive");
		expect(model().complete("", "reci")?.suffix).toBe("pe");
		expect(model().complete("", "xyz")).toBeNull();
	});

	test("needs 2 or more letters", () => {
		expect(model().complete("", "r")).toBeNull();
		expect(model().complete("", "re")?.suffix).toBe("ceive");
	});

	test("does not extend a prefix that is already a more probable word", () => {
		expect(model().complete("", "the")).toBeNull();
		expect(model().complete("", "ther")?.suffix).toBe("e");
	});

	test("never suggests the previous word again", () => {
		expect(model().complete("run the ", "th")?.suffix).toBe("ere");
		expect(model().complete("the test and the ", "th")?.suffix).toBe("ere");
	});

	test("ranks words by the previous word", () => {
		const m = model({ bigrams: [["the", "tests", 0.5]] });
		expect(m.complete("", "te")?.suffix).toBe("st");
		expect(m.complete("run the ", "te")?.suffix).toBe("sts");
	});

	test("prefers the case form that the typed capitals match", () => {
		const lower: [string, number][] = ["national", "natural", "nature", "nation", "native", "navy"].map(w => [w, 5_000]);
		const m = model({ words: [...WORDS, ["name", 30_000], ...lower, ["nap", 500], ["NASA", 100], ["us", 100_000], ["USA", 1_000]] });
		expect(m.complete("from ", "NA")?.suffix).toBe("SA");
		expect(m.complete("a ", "na")?.suffix).toBe("me");
		// "US" is a finished word, so it does not become "USA".
		expect(m.complete("tell ", "US")).toBeNull();
		// No case form starts with "TES": the rest is in capitals.
		expect(m.complete("", "TES")?.suffix).toBe("T");
	});

	test("never lowers a capital of the case form", () => {
		const m = model({ words: [...WORDS, ["Monday", 10_000]] });
		expect(m.complete("on ", "Mond")?.suffix).toBe("ay");
		expect(m.complete("on ", "mond")).toBeNull();
	});

	test("keeps every word reachable after a word whose web followers cover all its share", () => {
		const m = model({ bigrams: [["use", "the", 1]] });
		expect(m.complete("please use ", "rec")?.suffix).toBe("eive");
	});
});

describe("corpus file", () => {
	test("adds corpus words and pairs to the base, which stays usable alone", () => {
		const base: Dictionary = { words: WORDS };
		const corpus: Corpus = {
			weight: 0.5,
			words: [
				["recipe", 0.6],
				["rebase", 0.4],
			],
			pairs: [["the", "tests", 0.8]],
		};
		const mixed = new WordModel(mixCorpus(base, corpus));
		expect(mixed.complete("", "rec")?.suffix).toBe("ipe");
		expect(mixed.complete("", "reb")?.suffix).toBe("ase");
		expect(mixed.complete("run the ", "te")?.suffix).toBe("sts");
		const plain = new WordModel(base);
		expect(plain.complete("", "rec")?.suffix).toBe("eive");
		expect(plain.complete("", "reb")).toBeNull();
		expect(plain.complete("run the ", "te")?.suffix).toBe("st");
	});
});

describe("ghost text", () => {
	const cursor = { start: "<fc>", end: "</fc>" };
	const width = (text: string) => text.length;

	test("fills the cursor cell and the padding without a change of width", () => {
		const [line] = injectGhost(["hel<fc> </fc>     "], "lo", cursor, width, 0);
		expect(line.replace(/\x1b\[\d+m/g, "")).toBe("hel<fc>l</fc>o    ");
	});

	test("shows nothing when the ghost text does not fit", () => {
		const lines = ["hel<fc> </fc>  "];
		expect(injectGhost(lines, "icopter", cursor, width, 0)).toBe(lines);
	});
});

describe("word provider", () => {
	test("runs one request, keeps only the newest waiting request, and projects the last word", async () => {
		const calls: string[] = [];
		const pending: ((value: string | null) => void)[] = [];
		const provider = new WordProvider((_before, prefix) => {
			calls.push(prefix);
			const { promise, resolve } = Promise.withResolvers<string | null>();
			pending.push(resolve);
			return promise;
		});
		const updated = Promise.withResolvers<void>();
		provider.onUpdate = () => updated.resolve();
		expect(provider.get("run ", "te")).toBeNull();
		provider.get("run ", "tes");
		provider.get("run ", "test");
		expect(calls).toEqual(["te"]);
		pending[0]("sts");
		await updated.promise;
		expect(provider.get("run ", "te")).toBe("sts");
		expect(calls).toEqual(["te", "test"]);
		// While "test" runs, the rest of the last shown word stays visible.
		expect(provider.get("run ", "tes")).toBe("ts");
		// The typed case must match the shown word.
		expect(provider.get("run ", "TES")).toBeNull();
	});
});
