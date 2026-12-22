/**
 * Nerd Font glyphs (Nerd Fonts v3) for the composer editor and the footer.
 * The terminal font must be a Nerd Font, for example JetBrainsMono Nerd Font.
 * Each glyph is 1 column wide.
 */
export const ICON = {
	prompt: "❯", // U+276F, not a Nerd Font glyph: it shows in all fonts
	bash: "\uf489", // nf-oct-terminal
	folder: "\uf07c", // nf-fa-folder_open
	branch: "\ue0a0", // nf-pl-branch
	dirty: "\uf040", // nf-fa-pencil
	work: "\uf0b1", // nf-fa-briefcase
	personal: "\uf015", // nf-fa-home
	user: "\uf007", // nf-fa-user
	email: "\uf0e0", // nf-fa-envelope
	usage: "\uf0e4", // nf-fa-tachometer
	model: "\uf2db", // nf-fa-microchip
	thinking: "\uf0eb", // nf-fa-lightbulb_o
	input: "\uf062", // nf-fa-arrow_up
	output: "\uf063", // nf-fa-arrow_down
	cacheRead: "\uf1c0", // nf-fa-database
	cacheWrite: "\uf0c7", // nf-fa-floppy_o
	cost: "\uf155", // nf-fa-usd
	separator: "\ue0b1", // nf-pl-left_soft_divider
} as const;

/** The progress bar glyphs of Nerd Fonts v3 (from Fira Code). */
export const BAR = {
	leftEmpty: "\uee00",
	midEmpty: "\uee01",
	rightEmpty: "\uee02",
	leftFull: "\uee03",
	midFull: "\uee04",
	rightFull: "\uee05",
} as const;

/** The border color of the composer editor: Catppuccin Mocha mauve (#cba6f7). */
export const BORDER_RGB = { r: 203, g: 166, b: 247 };

export const rgb = (text: string, { r, g, b }: { r: number; g: number; b: number }) =>
	`\x1b[38;2;${r};${g};${b}m${text}\x1b[39m`;

/** A bar of `cells` glyphs. `full(text)` colors the filled part, `empty(text)` the rest. */
export function progressBar(
	fraction: number,
	cells: number,
	full: (text: string) => string,
	empty: (text: string) => string,
): string {
	const filled = Math.round(Math.max(0, Math.min(1, fraction)) * cells);
	let out = "";
	for (let i = 0; i < cells; i++) {
		const on = i < filled;
		const glyph =
			i === 0
				? on ? BAR.leftFull : BAR.leftEmpty
				: i === cells - 1
					? on ? BAR.rightFull : BAR.rightEmpty
					: on ? BAR.midFull : BAR.midEmpty;
		out += on ? full(glyph) : empty(glyph);
	}
	return out;
}
