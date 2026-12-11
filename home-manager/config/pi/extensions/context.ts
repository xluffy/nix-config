/**
 * /context - context window usage, like Claude Code's /context.
 *
 * A 10x10 grid (1 cell = 1% of the window) plus estimated tokens by category.
 * Estimates use 4 chars per token. The total comes from ctx.getContextUsage().
 * Press any key to close.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { truncateToWidth } from "@earendil-works/pi-tui";

// Keep in sync with compaction.reserveTokens in settings.json.
const RESERVE_TOKENS = 16384;

const est = (s: string) => Math.ceil(s.length / 4);
const fmt = (n: number) => (n < 1000 ? `${n}` : `${(n / 1000).toFixed(1)}k`);
const pct = (n: number, of: number) => `${((n / of) * 100).toFixed(n / of < 0.01 ? 1 : 0)}%`;

export default function (pi: ExtensionAPI) {
  pi.registerCommand("context", {
    description: "Show context window usage",
    handler: async (_args, ctx) => {
      const model = ctx.model;
      const window = model?.contextWindow;
      if (!model || !window) {
        ctx.ui.notify("No model or context window", "warning");
        return;
      }

      const files = ctx.getSystemPromptOptions().contextFiles ?? [];
      const filesTok = files.reduce((n, f) => n + est(f.content), 0);
      const sysTok = Math.max(0, est(ctx.getSystemPrompt()) - filesTok);
      const active = new Set(pi.getActiveTools());
      const toolsTok = pi.getAllTools()
        .filter((t) => active.has(t.name))
        .reduce((n, t) => n + est(JSON.stringify({ name: t.name, description: t.description, parameters: t.parameters })), 0);

      const overhead = sysTok + toolsTok + filesTok;
      const used = Math.max(ctx.getContextUsage()?.tokens ?? 0, overhead);
      const reserve = Math.min(RESERVE_TOKENS, window - used);
      const free = Math.max(0, window - used - reserve);

      // [glyph, color, label, tokens]
      const cats: [string, string, string, number][] = [
        ["⛁", "muted", "System prompt", sysTok],
        ["⛁", "syntaxFunction", "System tools", toolsTok],
        ["⛁", "warning", "Context files", filesTok],
        ["⛁", "accent", "Messages", used - overhead],
        ["⛶", "dim", "Free space", free],
        ["⛝", "dim", "Autocompact buffer", reserve],
      ];

      // 100 cells. Each used category gets at least one cell. The buffer fills the last cells.
      const cells: string[] = [];
      for (const [glyph, color, , tok] of cats) {
        const n = tok > 0 ? Math.max(1, Math.round((tok / window) * 100)) : 0;
        for (let i = 0; i < n; i++) cells.push(`${color}:${glyph}`);
      }
      const bufCells = cells.filter((c) => c.endsWith("⛝")).length;
      const grid = cells.filter((c) => !c.endsWith("⛝")).slice(0, 100 - bufCells);
      while (grid.length < 100 - bufCells) grid.push("dim:⛶");
      grid.push(...cells.filter((c) => c.endsWith("⛝")));

      await ctx.ui.custom<void>((_tui, theme, _kb, done) => {
        const cell = (c: string) => {
          const [color, glyph] = c.split(":");
          return theme.fg(color as never, glyph);
        };
        const right = [
          theme.bold(model.name),
          theme.fg("dim", model.id),
          theme.fg("dim", `${fmt(used)}/${fmt(window)} tokens (${pct(used, window)})`),
          "",
          theme.fg("dim", "Estimated tokens by category"),
          ...cats.map(([glyph, color, label, tok]) =>
            `${theme.fg(color as never, glyph)} ${label}: ${theme.fg("dim", `${fmt(tok)} (${pct(tok, window)})`)}`),
        ];
        return {
          render(width: number): string[] {
            const lines = [theme.bold("Context usage")];
            for (let r = 0; r < 10; r++) {
              const row = grid.slice(r * 10, r * 10 + 10).map(cell).join(" ");
              lines.push(truncateToWidth(`  ${row}   ${right[r] ?? ""}`, width));
            }
            for (const f of files) lines.push(truncateToWidth(theme.fg("dim", `  ${f.path}: ${fmt(est(f.content))}`), width));
            lines.push(theme.fg("dim", "  Press any key to close"));
            return lines;
          },
          handleInput: () => done(),
          invalidate() {},
        };
      });
    },
  });
}
