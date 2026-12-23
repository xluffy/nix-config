/**
 * The composer editor: a rounded box with a prompt, and the ghost text of
 * word autocomplete (../word-autocomplete/).
 */
import { CustomEditor } from "@earendil-works/pi-coding-agent";
import {
	type AutocompleteProvider,
	getKeybindings,
	renderFakeCursor,
	type TuiMouseEvent,
	visibleWidth,
} from "@earendil-works/pi-tui";
import { injectGhost } from "../word-autocomplete/ghost.ts";
import { ProseGate } from "../word-autocomplete/prose.ts";
import { suggest } from "../word-autocomplete/state.ts";
import { FRAME_LEFT, FRAME_WIDTH, frame, MIN_WIDTH } from "./frame.ts";
import { BORDER_RGB, ICON, rgb } from "./icons.ts";

const border = (text: string) => rgb(text, BORDER_RGB);
const bold = (text: string) => `\x1b[1m${text}\x1b[22m`;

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

export class ComposerEditor extends CustomEditor {
	#gate = new ProseGate();
	#provisional: { line: number; col: number } | null = null;

	override render(width: number): string[] {
		const framed = width >= MIN_WIDTH;
		// Bash mode keeps the pi border color, so that a `!` command looks different.
		const bashMode = this.getText().trimStart().startsWith("!");
		const piColor = this.borderColor;
		const color = bashMode ? (text: string) => piColor(text) : border;
		// The editor draws the top and bottom borders with this.borderColor.
		this.borderColor = color;
		let lines: string[];
		try {
			lines = super.render(framed ? width - FRAME_WIDTH : width);
		} finally {
			this.borderColor = piColor;
		}
		const ghost = this.#ghost();
		if (ghost) lines = injectGhost(lines, ghost, { start: FAKE_START, end: FAKE_END }, visibleWidth, this.getPaddingX());
		if (!framed) return lines;
		return frame(lines, this.#rows(), color, color(bold(bashMode ? ICON.bash : ICON.prompt)));
	}

	/**
	 * Pi removes the `@` of a file completion from the text. The items carry `trigger: "@"`.
	 * Drop the trigger, so that `@file.md` + Tab keeps the `@`.
	 */
	override setAutocompleteProvider(provider: AutocompleteProvider): void {
		const wrapped: AutocompleteProvider = Object.create(provider);
		wrapped.getSuggestions = async (...args) => {
			const result = await provider.getSuggestions(...args);
			if (!result) return result;
			return { ...result, items: result.items.map(({ trigger: _, ...item }) => item) };
		};
		super.setAutocompleteProvider(wrapped);
	}

	override handleMouse(event: TuiMouseEvent) {
		if (event.width < MIN_WIDTH) return super.handleMouse(event);
		return super.handleMouse({
			...event,
			x: Math.max(0, event.x - FRAME_LEFT),
			width: event.width - FRAME_WIDTH,
		});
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

	/** The text rows of the last render. The Editor class keeps this count private. */
	#rows(): number {
		return (this as unknown as { renderedVisibleLineCount: number }).renderedVisibleLineCount;
	}

	#ghost(): string | null {
		if (this.isShowingAutocomplete()) return null;
		return suggest(this.getLines(), this.getCursor(), this.#gate);
	}
}
