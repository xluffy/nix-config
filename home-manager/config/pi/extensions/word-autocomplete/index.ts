/**
 * Word autocomplete: shows the rest of the English word that you type as dim
 * ghost text. Tab accepts the word with a space. Right accepts it without a space.
 *
 * Every suggestion is a correctly spelled word from the base English
 * dictionary. The extension does not learn from your prompts and writes
 * nothing about them to disk.
 *
 * The composer editor in ../editor/ draws the ghost text. This extension
 * loads the model and adds the command:
 *
 *   /autocomplete         show the status
 *   /autocomplete on|off  turn the ghost text on or off
 */
import * as fs from "node:fs/promises";
import * as path from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { configFile, resetState, startModel, state } from "./state.ts";

export default function (pi: ExtensionAPI) {
	pi.on("session_start", (_event, ctx) => {
		if (ctx.mode === "tui") void startModel();
	});

	pi.on("session_shutdown", event => {
		if (event.reason === "reload") resetState();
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
