import { describe, expect, test } from "bun:test";
import { FRAME_WIDTH, frame } from "../home-manager/config/pi/extensions/editor/frame";

const plain = (text: string) => text;
const strip = (text: string) => text.replace(/\x1b\[[0-9;]*m/g, "");

describe("frame", () => {
	const inner = ["─".repeat(6), "hello ", "world ", "─".repeat(6), "item"];
	const out = frame(inner, 2, plain, "❯").map(strip);

	test("draws rounded corners", () => {
		expect(out[0]).toBe("╭────────╮");
		expect(out[3]).toBe("╰────────╯");
	});

	test("puts the prompt on the first text row and indents the next rows", () => {
		expect(out[1]).toBe("│❯ hello │");
		expect(out[2]).toBe("│  world │");
	});

	test("keeps every box row at the full width", () => {
		for (const line of out.slice(0, 4)) expect(line.length).toBe(inner[0].length + FRAME_WIDTH);
	});

	test("aligns the autocomplete list with the text", () => {
		expect(out[4]).toBe("   item");
	});

	test("keeps the scroll text in the top border", () => {
		expect(strip(frame(["─── ↑ 3 more ─", "a", "─"], 1, plain, "❯")[0])).toBe("╭──── ↑ 3 more ──╮");
	});

	test("returns short input as it is", () => {
		expect(frame(["─"], 1, plain, "❯")).toEqual(["─"]);
	});
});
