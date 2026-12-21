/**
 * /account - keep more than one Anthropic login in one profile, and switch without /login.
 *
 * Setup, one time for each account:
 *   /login anthropic        (log in with account A)
 *   /account save pro
 *   /login anthropic        (log in with account B)
 *   /account save team
 *
 * Use:
 *   /account                select an account from a list that shows the usage of each account
 *   /account use <name>     switch to <name>
 *   /account rm <name>      forget <name>
 *
 * The saved logins live in <agent dir>/accounts.json (mode 0600). A switch writes the selected
 * login into the "anthropic" entry of auth.json. Pi reads auth.json again before each request,
 * so the switch applies to the next request in the same session.
 *
 * The extension reads the plan usage (5-hour and 7-day windows) after each agent run.
 * At PI_ACCOUNT_SWITCH_AT percent (default 98), it asks to switch to a different account.
 * It sends the active account and its usage on the "anthropic-account" event for the footer.
 */

import { chmodSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const PROVIDER = "anthropic";
const USAGE_URL = "https://api.anthropic.com/api/oauth/usage";
const PROFILE_URL = "https://api.anthropic.com/api/oauth/profile";
const OAUTH_BETA = "oauth-2025-04-20";
const SWITCH_AT = Number(process.env.PI_ACCOUNT_SWITCH_AT ?? 98);

type Credential = { type: string; access?: string; refresh?: string; expires?: number; [k: string]: unknown };
type Identity = { id: string; email?: string; org?: string };
type Saved = Partial<Identity> & { credential: Credential };
type Store = { active?: string; accounts: Record<string, Saved> };
type Window = { utilization: number; resets_at?: string };
export type Usage = { fiveHour?: Window; sevenDay?: Window; max: number; resetsAt?: string };
export type AccountEvent = { name?: string; email?: string; org?: string; usage?: Usage };

const agentDir = process.env.PI_CODING_AGENT_DIR ?? join(homedir(), ".pi", "agent");
const authPath = join(agentDir, "auth.json");
const storePath = join(agentDir, "accounts.json");

function readJson<T>(path: string, fallback: T): T {
  try {
    return JSON.parse(readFileSync(path, "utf-8")) as T;
  } catch {
    return fallback;
  }
}

function writeSecret(path: string, data: unknown) {
  writeFileSync(path, JSON.stringify(data, null, 2), { mode: 0o600 });
  chmodSync(path, 0o600);
}

const loadStore = (): Store => readJson<Store>(storePath, { accounts: {} });
const saveStore = (s: Store) => writeSecret(storePath, s);

/** Same lock directory as pi (proper-lockfile): "<auth.json>.lock". */
async function withAuthLock<T>(fn: () => T): Promise<T> {
  const lock = `${authPath}.lock`;
  for (let i = 0; ; i++) {
    try {
      mkdirSync(lock);
      break;
    } catch {
      try {
        if (Date.now() - statSync(lock).mtimeMs > 30_000) rmSync(lock, { recursive: true, force: true });
      } catch { /* the lock is gone */ }
      if (i >= 100) throw new Error("auth.json is locked");
      await new Promise((r) => setTimeout(r, 50));
    }
  }
  try {
    return fn();
  } finally {
    rmSync(lock, { recursive: true, force: true });
  }
}

const isOAuth = (token?: string) => !!token?.startsWith("sk-ant-oat");

async function getJson(url: string, token: string): Promise<any> {
  const res = await fetch(url, {
    headers: { Authorization: `Bearer ${token}`, "anthropic-beta": OAUTH_BETA },
    signal: AbortSignal.timeout(5000),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

/** The account and the organization of a login. One email can have a Pro plan and a Team seat. */
async function fetchIdentity(token?: string): Promise<Identity | undefined> {
  if (!isOAuth(token)) return undefined;
  try {
    const b = await getJson(PROFILE_URL, token!);
    if (!b?.account?.uuid) return undefined;
    return { id: `${b.account.uuid}/${b.organization?.uuid ?? ""}`, email: b.account.email, org: b.organization?.name };
  } catch {
    return undefined;
  }
}

const describe = (s?: Partial<Identity>) => [s?.email, s?.org].filter(Boolean).join(", ");

async function fetchUsage(token?: string): Promise<Usage | undefined> {
  if (!isOAuth(token)) return undefined;
  try {
    const body = await getJson(USAGE_URL, token!);
    const fiveHour: Window | undefined = body?.five_hour ?? undefined;
    const sevenDay: Window | undefined = body?.seven_day ?? undefined;
    const top = [fiveHour, sevenDay].filter(Boolean).sort((a, b) => b!.utilization - a!.utilization)[0];
    return { fiveHour, sevenDay, max: top?.utilization ?? 0, resetsAt: top?.resets_at };
  } catch {
    return undefined;
  }
}

/** Usage of a saved account. A token that expired gives no usage (pi refreshes it only when it is active). */
function savedUsage(s: Saved): Promise<Usage | undefined> {
  const c = s.credential;
  if (c.expires && c.expires < Date.now()) return Promise.resolve(undefined);
  return fetchUsage(c.access);
}

/** The usage from the "anthropic-ratelimit-unified-*" headers of an Anthropic answer. */
function usageFromHeaders(headers: Record<string, string>): Usage | undefined {
  const h = Object.fromEntries(Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]));
  const win = (w: string): Window | undefined => {
    const u = h[`anthropic-ratelimit-unified-${w}-utilization`];
    const r = Number(h[`anthropic-ratelimit-unified-${w}-reset`]);
    if (u === undefined) return undefined;
    return { utilization: Number(u) * 100, resets_at: r ? new Date(r * 1000).toISOString() : undefined };
  };
  const fiveHour = win("5h");
  const sevenDay = win("7d");
  if (!fiveHour && !sevenDay) return undefined;
  const top = [fiveHour, sevenDay].filter(Boolean).sort((a, b) => b!.utilization - a!.utilization)[0];
  return { fiveHour, sevenDay, max: top?.utilization ?? 0, resetsAt: top?.resets_at };
}

export function fmtUsage(u?: Usage): string {
  if (!u) return "usage ?";
  const parts = [];
  if (u.fiveHour) parts.push(`5h ${Math.round(u.fiveHour.utilization)}%`);
  if (u.sevenDay) parts.push(`7d ${Math.round(u.sevenDay.utilization)}%`);
  return parts.join(" ") || "usage ?";
}

function fmtReset(iso?: string): string {
  if (!iso) return "";
  const mins = Math.max(0, Math.round((Date.parse(iso) - Date.now()) / 60_000));
  return mins >= 60 ? ` (resets in ${Math.floor(mins / 60)}h${mins % 60}m)` : ` (resets in ${mins}m)`;
}

export default function (pi: ExtensionAPI) {
  let warned = ""; // "<account>@<resets_at>": warn one time for each limit window
  let asked = ""; // "<account>@<resets_at>": ask one time for each limit window
  let current: AccountEvent = {};

  const publish = (e: AccountEvent) => {
    current = e;
    pi.events.emit("anthropic-account", e);
  };

  /** Save the login that is now in auth.json under `name`. */
  async function save(name: string, ctx: ExtensionContext) {
    const token = await ctx.modelRegistry.getApiKeyForProvider(PROVIDER); // refreshes an old token
    const credential = readJson<Record<string, Credential>>(authPath, {})[PROVIDER];
    if (!credential || credential.type !== "oauth") {
      ctx.ui.notify("No Anthropic OAuth login in auth.json. Run /login anthropic first.", "error");
      return;
    }
    const store = loadStore();
    const who = await fetchIdentity(token);
    for (const [other, s] of Object.entries(store.accounts)) {
      if (other !== name && who && s.id === who.id) delete store.accounts[other];
    }
    store.accounts[name] = { ...who, credential };
    store.active = name;
    saveStore(store);
    ctx.ui.notify(`Saved the Anthropic login as "${name}"${who ? ` (${describe(who)})` : ""}.`, "info");
    await check(ctx);
  }

  /** Put the saved login `name` into auth.json. Keep the newest tokens of the active login first. */
  async function use(name: string, ctx: ExtensionContext) {
    const store = loadStore();
    const target = store.accounts[name];
    if (!target) {
      ctx.ui.notify(`No saved account "${name}". Use /account save ${name}.`, "error");
      return;
    }
    const liveId = (await fetchIdentity(await ctx.modelRegistry.getApiKeyForProvider(PROVIDER)))?.id;
    const ok = await withAuthLock(() => {
      const auth = readJson<Record<string, Credential>>(authPath, {});
      const live = auth[PROVIDER];
      if (live?.type === "oauth") {
        // Pi rotates the tokens in auth.json. Copy them back to the saved account of the same login.
        const owner = Object.values(store.accounts).find((s) => liveId && s.id === liveId)
          ?? (store.active ? store.accounts[store.active] : undefined);
        if (!owner || (liveId && owner.id && owner.id !== liveId)) return false;
        owner.credential = live;
      }
      auth[PROVIDER] = target.credential;
      writeSecret(authPath, auth);
      return true;
    });
    if (!ok) {
      ctx.ui.notify("The login in auth.json is not saved. Run /account save <name> first, or it is lost.", "error");
      return;
    }
    store.active = name;
    saveStore(store);
    warned = asked = "";
    ctx.ui.notify(`Anthropic account: ${name}${target.email ? ` (${describe(target)})` : ""}.`, "info");
    await check(ctx);
  }

  async function pick(ctx: ExtensionContext, title: string, skipActive: boolean): Promise<string | undefined> {
    const store = loadStore();
    const names = Object.keys(store.accounts).filter((n) => !(skipActive && n === store.active));
    if (names.length === 0) {
      ctx.ui.notify("No other saved account. Use /login anthropic, then /account save <name>.", "warning");
      return undefined;
    }
    const usages = await Promise.all(
      names.map((n) => (n === store.active ? Promise.resolve(current.usage) : savedUsage(store.accounts[n]))),
    );
    const labels = names.map((n, i) => {
      const s = store.accounts[n];
      return `${n === store.active ? "● " : "  "}${n}${s.email ? ` · ${describe(s)}` : ""} · ${fmtUsage(usages[i])}`;
    });
    const choice = await ctx.ui.select(title, skipActive ? [...labels, "  Stay on this account"] : labels);
    const i = choice ? labels.indexOf(choice) : -1;
    return i >= 0 ? names[i] : undefined;
  }

  /** Send the active account and its usage. Warn one time when the usage reaches SWITCH_AT. */
  function update(ctx: ExtensionContext, usage: Usage | undefined) {
    const store = loadStore();
    const name = store.active;
    const saved = name ? store.accounts[name] : undefined;
    publish({ name, email: saved?.email, org: saved?.org, usage: usage ?? (current.name === name ? current.usage : undefined) });
    if (!usage || usage.max < SWITCH_AT || !ctx.hasUI) return;
    const key = `${name}@${usage.resetsAt}`;
    if (warned === key) return;
    warned = key;
    ctx.ui.notify(`${limitMsg(name, usage)} Pi asks to switch when the agent stops. Or use /account.`, "warning");
  }

  const limitMsg = (name: string | undefined, u: Usage) =>
    `Anthropic account ${name ?? "(not saved)"} is at ${Math.round(u.max)}%${fmtReset(u.resetsAt)}.`;

  /** Ask for the usage endpoint. It has its own rate limit, so use it only at start and after a switch. */
  async function check(ctx: ExtensionContext) {
    if (ctx.model?.provider !== PROVIDER) return;
    update(ctx, await fetchUsage(await ctx.modelRegistry.getApiKeyForProvider(PROVIDER)));
  }

  /** At the limit, ask one time for each limit window to switch to a different account. */
  async function askToSwitch(ctx: ExtensionContext) {
    const usage = current.usage;
    if (ctx.model?.provider !== PROVIDER || !usage || usage.max < SWITCH_AT || !ctx.hasUI) return;
    const key = `${current.name}@${usage.resetsAt}`;
    if (asked === key) return;
    asked = warned = key;
    const next = await pick(ctx, `${limitMsg(current.name, usage)} Switch to:`, true);
    if (next) await use(next, ctx);
  }

  pi.registerCommand("account", {
    description: "Switch between saved Anthropic logins: /account [save|use|rm] <name>",
    getArgumentCompletions: (prefix) => {
      const [sub, arg = ""] = prefix.split(/\s+/, 2);
      if (!prefix.includes(" ")) {
        return ["save", "use", "rm"].filter((s) => s.startsWith(sub)).map((s) => ({ value: `${s} `, label: s }));
      }
      if (sub === "use" || sub === "rm") {
        return Object.keys(loadStore().accounts)
          .filter((n) => n.startsWith(arg))
          .map((n) => ({ value: `${sub} ${n}`, label: n }));
      }
      return null;
    },
    handler: async (args, ctx) => {
      const [sub, name] = args.trim().split(/\s+/);
      if (!sub) {
        const next = await pick(ctx, "Anthropic account:", false);
        if (next && next !== loadStore().active) await use(next, ctx);
        return;
      }
      if (!name || !/^[\w.-]+$/.test(name)) {
        ctx.ui.notify("Usage: /account [save|use|rm] <name>. A name has only letters, digits, '.', '_', '-'.", "error");
        return;
      }
      if (sub === "save") return save(name, ctx);
      if (sub === "use") return use(name, ctx);
      if (sub === "rm") {
        const store = loadStore();
        delete store.accounts[name];
        if (store.active === name) store.active = undefined;
        saveStore(store);
        ctx.ui.notify(`Removed the saved account "${name}". auth.json does not change.`, "info");
        return;
      }
      ctx.ui.notify(`Unknown subcommand "${sub}".`, "error");
    },
  });

  pi.on("session_start", async (_e, ctx) => void check(ctx));
  pi.on("model_select", async (e, ctx) => {
    if (e.model.provider === PROVIDER && !current.usage) void check(ctx);
  });
  // Each Anthropic answer has the usage of the active login in its headers. A 429 answer is a limit.
  pi.on("after_provider_response", async (e, ctx) => {
    const usage = usageFromHeaders(e.headers);
    if (usage) update(ctx, e.status === 429 ? { ...usage, max: Math.max(usage.max, 100) } : usage);
  });
  pi.on("agent_settled", async (_e, ctx) => askToSwitch(ctx));
}
