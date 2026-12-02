/**
 * Draws ghost text into the rendered lines of the Pi editor.
 *
 * When the caret is at the end of a line, the editor draws the caret as a fake
 * cursor cell that holds one space, followed by padding spaces. The first ghost
 * character goes into the cursor cell. The rest replaces padding spaces, so the
 * line width does not change.
 */

const DIM = "\x1b[2m";
const UNDIM = "\x1b[22m";

export interface FakeCursor {
	start: string;
	end: string;
}

export function injectGhost(
	lines: string[],
	ghost: string,
	cursor: FakeCursor,
	width: (text: string) => number,
	reserve: number,
): string[] {
	const cell = `${cursor.start} ${cursor.end}`;
	const row = lines.findIndex(line => line.includes(cell));
	if (row < 0) return lines;
	const line = lines[row];
	const at = line.indexOf(cell);
	const tail = line.slice(at + cell.length);
	const room = (/^ */.exec(tail)?.[0].length ?? 0) - reserve;
	const [first = "", ...rest] = Array.from(new Intl.Segmenter().segment(ghost), s => s.segment);
	const restText = rest.join("");
	const restWidth = width(restText);
	if (width(first) !== 1 || restWidth > room) return lines;
	const out = lines.slice();
	out[row] =
		line.slice(0, at) +
		`${cursor.start}${DIM}${first}${UNDIM}${cursor.end}` +
		(restText ? `${DIM}${restText}${UNDIM}` : "") +
		tail.slice(restWidth);
	return out;
}
