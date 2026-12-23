/**
 * Colorful footer
 *
 * Nerd Font glyphs (see editor/icons.ts):
 * Left:  <folder> ~/project <sep> <branch> main <dirty> <sep> <profile> work · pro · <email> me@company.com · <usage> 5h 45% 7d 12% · <model> Claude Opus 5.5 <bulb> high <sep> <up>1.2k <down>340 <db>5.1k <save>2.0k <sep> <$>0.03
 * Right: a progress bar of 10 glyphs, 40% (128K)
 *
 * The pi shell function sets PI_PROFILE and gives each profile its own agent directory,
 * so each profile has its own Anthropic login. The email belongs to that login.
 * accounts.ts sends the saved account name and the plan usage on the "anthropic-account" event.
 */

import type { AssistantMessage } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";
import { type AccountEvent, fmtUsage } from "./accounts.js";
import { ICON, progressBar } from "./editor/icons.ts";

type Rgb = { r: number; g: number; b: number };

// Ayu Dark: green #AAD94C, yellow #FFB454, orange #FF8F40, red #D95757.
const CTX_STOPS: Rgb[] = [
  { r: 170, g: 217, b: 76 },
  { r: 255, g: 180, b: 84 },
  { r: 255, g: 143, b: 64 },
  { r: 217, g: 87, b: 87 },
];

// Claude Code's account endpoint: answers an Anthropic OAuth token with its account.
const ANTHROPIC_PROFILE_URL = "https://api.anthropic.com/api/oauth/profile";

const rgb = (t: string, { r, g, b }: Rgb) => `\x1b[38;2;${r};${g};${b}m${t}\x1b[39m`;

function lerp(pct: number, stops: Rgb[]): Rgb {
  const p = Math.max(0, Math.min(1, pct)) * (stops.length - 1);
  const i = Math.floor(p);
  const j = Math.min(stops.length - 1, i + 1);
  const t = p - i;
  return {
    r: Math.round(stops[i].r + (stops[j].r - stops[i].r) * t),
    g: Math.round(stops[i].g + (stops[j].g - stops[i].g) * t),
    b: Math.round(stops[i].b + (stops[j].b - stops[i].b) * t),
  };
}

function fmtCtx(n: number | undefined): string {
  if (!n) return "";
  if (n >= 1e6) return `${(n / 1e6).toFixed(n % 1e6 === 0 ? 0 : 1)}M`;
  if (n >= 1e3) return `${(n / 1e3).toFixed(n % 1e3 === 0 ? 0 : 1)}K`;
  return `${n}`;
}

function shortenCwd(cwd: string): string {
  const home = process.env.HOME;
  let p = home && cwd.startsWith(home) ? "~" + cwd.slice(home.length) : cwd;
  if (visibleWidth(p) > 40) {
    const parts = p.split("/").filter(Boolean);
    p = (p.startsWith("~/") ? "~/" : "/") + parts[0] + "/.../" + parts[parts.length - 1];
  }
  return p;
}

/** Email of the Anthropic OAuth login; undefined for an API key, no login, or a failed request. Never rejects. */
async function anthropicEmail(ctx: ExtensionContext): Promise<string | undefined> {
  try {
    const token = await ctx.modelRegistry.getApiKeyForProvider("anthropic");
    if (!token?.startsWith("sk-ant-oat")) return undefined;
    const res = await fetch(ANTHROPIC_PROFILE_URL, {
      headers: { Authorization: `Bearer ${token}`, "anthropic-beta": "oauth-2025-04-20" },
      signal: AbortSignal.timeout(5000),
    });
    if (!res.ok) return undefined;
    const body = (await res.json()) as { account?: { email?: unknown } };
    return typeof body.account?.email === "string" ? body.account.email : undefined;
  } catch {
    return undefined;
  }
}

export default function (pi: ExtensionAPI) {
  const profile = process.env.PI_PROFILE ?? "default";
  let thinking = "off";
  let dirty = false;
  let email: string | undefined;
  let lookingUp = false;
  let requestRender = () => {};
  let account: AccountEvent = {};

  pi.events.on("anthropic-account", (data) => {
    account = data as AccountEvent;
    if (account.email) email = account.email;
    requestRender();
  });

  // Look up only while an Anthropic model is active, and keep trying until an email is found.
  // Thus a /login during the session shows its email at the next model select or turn.
  const loadEmail = (provider: string | undefined, ctx: ExtensionContext) => {
    if (provider !== "anthropic" || email || lookingUp) return;
    lookingUp = true;
    void anthropicEmail(ctx).then((e) => {
      email = e;
      lookingUp = false;
      requestRender();
    });
  };

  pi.on("thinking_level_select", async (e) => { thinking = e.level; });

  pi.on("model_select", async (e, ctx) => loadEmail(e.model.provider, ctx));

  pi.on("turn_end", async (_e, ctx) => {
    loadEmail(ctx.model?.provider, ctx);
    const r = await pi.exec("git", ["status", "--porcelain"], { cwd: pi.cwd }).catch(() => null);
    dirty = (r?.stdout.trim().length ?? 0) > 0;
  });

  pi.on("session_start", async (_e, ctx) => {
    thinking = pi.getThinkingLevel();
    email = undefined;
    loadEmail(ctx.model?.provider, ctx);
    const r = await pi.exec("git", ["status", "--porcelain"], { cwd: pi.cwd }).catch(() => null);
    dirty = (r?.stdout.trim().length ?? 0) > 0;

    ctx.ui.setFooter((tui, theme, footerData) => {
      const unsub = footerData.onBranchChange(() => tui.requestRender());
      requestRender = () => tui.requestRender();

      return {
        dispose() {
          unsub();
          requestRender = () => {};
        },
        invalidate() {},
        render(width: number): string[] {
          const sep = theme.fg("dim", ` ${ICON.separator} `);

          // -- Left: path + git + profile/account/model + tokens + cost --
          const cwd = shortenCwd(ctx.cwd);
          const slash = cwd.lastIndexOf("/");
          const pathStr = theme.fg("accent", `${ICON.folder} `) + (slash >= 0
            ? theme.fg("dim", cwd.slice(0, slash + 1)) + theme.fg("accent", theme.bold(cwd.slice(slash + 1)))
            : theme.fg("accent", theme.bold(cwd)));

          const branch = footerData.getGitBranch();
          const branchStr = branch
            ? theme.fg(dirty ? "warning" : "success", `${ICON.branch} ${branch}${dirty ? ` ${ICON.dirty}` : ""}`)
            : "";

          const model = ctx.model;
          const isAnthropic = model?.provider === "anthropic";
          const modelLabel = `${ICON.model} ${model ? `${model.name}${thinking !== "off" ? ` ${ICON.thinking} ${thinking}` : ""}` : "none"}`;
          const profileIcon = profile === "work" ? ICON.work : profile === "personal" ? ICON.personal : ICON.user;
          const profileColor = profile === "work" ? "warning" : "success";
          const planPct = account.usage?.max ?? 0;
          const usageStr = isAnthropic && account.usage
            ? theme.bold(theme.fg(planPct >= 98 ? "error" : planPct >= 80 ? "warning" : "dim", `${ICON.usage} ${fmtUsage(account.usage)}`))
            : "";
          const profileStr = [
            theme.bold(theme.fg(profileColor, [
              `${profileIcon} ${profile}`,
              isAnthropic ? account.name : undefined,
              isAnthropic && email ? `${ICON.email} ${email}` : undefined,
            ].filter(Boolean).join(" · "))),
            usageStr,
            theme.bold(theme.fg(profileColor, modelLabel)),
          ].filter(Boolean).join(theme.fg(profileColor, " · "));

          // -- Token stats --
          const fmt = (n: number) => (n < 1000 ? `${n}` : `${(n / 1000).toFixed(1)}k`);
          let tokIn = 0, tokOut = 0, cacheR = 0, cacheW = 0, cost = 0;
          for (const e of ctx.sessionManager.getBranch()) {
            if (e.type === "message" && e.message.role === "assistant") {
              const m = e.message as AssistantMessage;
              tokIn += m.usage.input;
              tokOut += m.usage.output;
              cacheR += m.usage.cacheRead ?? 0;
              cacheW += m.usage.cacheWrite ?? 0;
              cost += m.usage.cost.total;
            }
          }
          const tokParts = [
            theme.fg("syntaxKeyword", `${ICON.input} ${fmt(tokIn)}`),
            theme.fg("syntaxFunction", `${ICON.output} ${fmt(tokOut)}`),
          ];
          if (cacheR > 0) tokParts.push(theme.fg("syntaxVariable", `${ICON.cacheRead} ${fmt(cacheR)}`));
          if (cacheW > 0) tokParts.push(theme.fg("syntaxType", `${ICON.cacheWrite} ${fmt(cacheW)}`));
          const tokStr = tokParts.join(" ");

          const costStr = theme.fg("warning", `${ICON.cost} ${cost < 0.01 ? cost.toFixed(4) : cost.toFixed(2)}`);

          const left = [pathStr, branchStr, profileStr, tokStr, costStr].filter(Boolean).join(sep);

          // -- Right: context bar --
          const usage = ctx.getContextUsage();
          const pct = usage?.percent ?? 0;
          const color = lerp(pct / 100, CTX_STOPS);
          const bar = progressBar(pct / 100, 10, (t) => rgb(t, color), (t) => theme.fg("dim", t))
            + rgb(` ${Math.round(pct)}%`, color);
          const ctxWin = model?.contextWindow ? theme.fg("dim", ` (${fmtCtx(model.contextWindow)})`) : "";
          const right = bar + ctxWin;

          // -- Layout --
          const lw = visibleWidth(left);
          const rw = visibleWidth(right);
          if (lw + rw <= width) {
            return [truncateToWidth(left + " ".repeat(width - lw - rw) + right, width)];
          }
          return [truncateToWidth(left, width), truncateToWidth(right, width)];
        },
      };
    });
  });
}
