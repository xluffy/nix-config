/**
 * Draws a rounded box and a prompt around the rendered lines of the Pi editor.
 *
 *   ╭──────────────╮
 *   │ first row    │
 *   │  second row  │
 *   ╰──────────────╯
 *
 * The editor renders at `width - FRAME_WIDTH`. Each row then gets 3 columns at
 * the left (the side and the prompt) and 1 column at the right (the side).
 */

/** The columns that the frame adds to each row. */
export const FRAME_WIDTH = 4;
/** The columns at the left of the text: the side and the prompt. */
export const FRAME_LEFT = 3;
/** The frame is not drawn below this terminal width. */
export const MIN_WIDTH = 12;

const INDENT = "  ";

/**
 * @param lines   the lines from the editor, rendered at `width - FRAME_WIDTH`
 * @param rows    the number of text rows between the top and the bottom border
 * @param border  colors a border string
 * @param prompt  the prompt glyph, 1 column wide, with its color
 */
export function frame(
	lines: string[],
	rows: number,
	border: (text: string) => string,
	prompt: string,
): string[] {
	const bottom = rows + 1;
	if (lines.length <= bottom) return lines;
	const side = border("│");
	return lines.map((line, i) => {
		if (i === 0) return `${border("╭─")}${line}${border("─╮")}`;
		if (i === bottom) return `${border("╰─")}${line}${border("─╯")}`;
		if (i < bottom) return `${side}${i === 1 ? `${prompt} ` : INDENT}${line}${side}`;
		// The autocomplete list: align it with the text.
		return `${" ".repeat(FRAME_LEFT)}${line}`;
	});
}
