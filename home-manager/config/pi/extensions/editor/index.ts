/**
 * Sets the composer editor of Pi: a rounded box with a Nerd Font prompt, and the
 * ghost text of word autocomplete. Pi allows only one editor component, so
 * all editor changes go in this directory.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { state } from "../word-autocomplete/state.ts";
import { ComposerEditor } from "./composer.ts";

export default function (pi: ExtensionAPI) {
	pi.on("session_start", (_event, ctx) => {
		if (ctx.mode !== "tui") return;
		ctx.ui.setEditorComponent((tui, theme, keybindings) => {
			state().provider.onUpdate = () => tui.requestRender();
			return new ComposerEditor(tui, theme, keybindings);
		});
	});
}
