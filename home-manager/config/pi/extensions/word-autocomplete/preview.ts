/**
 * Shows the ghost text for sample drafts, so that you can compare the base
 * dictionary with the base plus a corpus file. Each draft ends with the typed
 * part of a word. The first column is the base. Each --corpus adds one column.
 * Without --corpus, the second column uses the corpus file that the extension
 * reads, if it exists.
 *
 *   bun preview.ts
 *   bun preview.ts --corpus /tmp/corpus.tsv.gz "fix the bu" "write a spec do"
 */
import * as os from "node:os";
import * as path from "node:path";
import { fileURLToPath } from "node:url";
import { corpusPath, loadCorpus, loadDictionary, mixCorpus } from "./dictionary.ts";
import { WordModel } from "./model.ts";

const SAMPLES = [
	"fix the bu",
	"write a spec do",
	"we need to depl",
	"deploy the app to the clus",
	"check the container lo",
	"restart the serv",
	"add a new migra",
	"update the confi",
	"run the unit te",
	"open a pull req",
	"the build fai",
	"roll back the deplo",
];

const corpora: string[] = [];
const drafts: string[] = [];
const args = process.argv.slice(2);
for (let i = 0; i < args.length; i++) {
	if (args[i] === "--corpus") corpora.push(path.resolve(args[++i] ?? ""));
	else drafts.push(args[i]);
}
if (drafts.length === 0) drafts.push(...SAMPLES);

const base = await loadDictionary(path.dirname(fileURLToPath(import.meta.url)));
const columns = [{ label: "base", model: new WordModel(base) }];
if (corpora.length === 0) {
	const installed = corpusPath(process.env.PI_CODING_AGENT_DIR ?? path.join(os.homedir(), ".pi", "agent"));
	const corpus = await loadCorpus(installed);
	if (corpus) columns.push({ label: `base + ${installed}`, model: new WordModel(mixCorpus(base, corpus)) });
}
for (const file of corpora) {
	const corpus = await loadCorpus(file);
	if (!corpus) throw new Error(`no corpus file: ${file}`);
	columns.push({ label: `base + ${file}`, model: new WordModel(mixCorpus(base, corpus)) });
}

const rows = [
	["draft", ...columns.map(column => column.label)],
	...drafts.map(draft => {
		const prefix = /[\p{L}\p{M}][\p{L}\p{M}']*$/u.exec(draft)?.[0] ?? "";
		const before = draft.slice(0, draft.length - prefix.length);
		return [
			draft,
			...columns.map(({ model }) => {
				const suggestion = model.complete(before, prefix);
				return suggestion ? `${prefix}${suggestion.suffix} (${suggestion.confidence.toFixed(2)})` : "-";
			}),
		];
	}),
];
const widths = rows[0].map((_, column) => Math.max(...rows.map(row => row[column].length)));
for (const row of rows) console.log(row.map((cell, column) => cell.padEnd(widths[column])).join("  ").trimEnd());
