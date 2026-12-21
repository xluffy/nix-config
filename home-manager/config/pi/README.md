# Pi Agent Configuration

Personal pi coding agent setup. Minimal, intentional, software-engineering focused.

## Philosophy

- **KISS** - Keep it simple. No bloat, no magic, no fancy abstractions.
- **Prompts over skills** - Custom prompt templates are the primary interface. Skills are only for narrow, repeatable domain knowledge (nix, bash, laravel, data charts).
- **No internet copy-paste** - Most skills, prompts, and extensions here are hand-written for real workflows. One exception: `pi-usage-widget` is vendored from an upstream MIT project, with license and attribution kept.
- **Software engineering focus** - Spec-driven development, code review, git workflows. Not a general-purpose chatbot.
- **Minimal extensions** - Five extensions: a model provider, a footer, an account switcher, a vendored usage dashboard, and word autocomplete. No bloat.

## Structure

```
pi/
├── APPEND_SYSTEM.md       # System policy: ASD-STE100 Simplified Technical English + no em dashes, minimize semicolons
├── prompts/               # Core: custom prompt templates
│   ├── spec-workflow.md   # Full spec → plan → implement → review
│   ├── spec-quick.md      # Lightweight spec for small changes
│   ├── review.md          # Code review against specs & best practices
│   ├── git-ci.md          # Git commit & CI pipeline guidance
│   ├── grill-me.md        # Stress-test a plan/design through Q&A
│   ├── audit-me.md        # Audit code/documents against criteria
│   └── handoff.md         # Handoff context between sessions
├── skills/                # Narrow, repeatable domain knowledge
│   ├── nix-helper/
│   ├── nix-config-helper/
│   ├── bash-scripting/
│   ├── data-charts/
│   ├── laravel-helper/
│   └── laravel-best-practices/
├── extensions/            # Pi extensions
│   ├── accounts.ts        # More than one Anthropic login in one profile (/account)
│   ├── company-provider.ts
│   ├── minimal-footer.ts
│   ├── pi-usage-widget/   # Vendored usage dashboard (/usage), MIT
│   └── word-autocomplete/ # Ghost-text word completion (/autocomplete)
├── models.json            # Model definitions (deepseek, mimo, claude)
├── settings.json          # Pi agent settings
└── cached-op.sh           # Cached operation helper
```

## Profiles

Each profile has its own agent directory. Thus each profile keeps its own Anthropic login (`auth.json`) and its own sessions.

- `personal`: `~/.pi/profiles/personal/agent`. The `pi` shell function uses it outside `~/code/work`.
- `work`: `~/.pi/profiles/work/agent`. The `pi` shell function uses it in `~/code/work`.

Home Manager links the same files from this directory into both agent directories. `cached-op.sh` is shared, so Home Manager links it one time to `~/.pi/cached-op.sh`. Run `/login anthropic` one time in each profile. The footer shows the profile and the email of the active Anthropic login.

`settings.json` puts all `enabledModels` into one glob pattern. Pi shows a warning for each pattern that matches no model with credentials. A profile without a Claude or Codex login gets one warning for each of those models. The DeepSeek models always have credentials, so the one pattern always matches. Pi then shows no warning. Pi also shows no warning for a misspelled model ID.

### Migrate from `~/.pi/agent`

Older setups keep all pi data in `~/.pi/agent`. Do these steps one time on each host:

1. Stop all pi sessions.
2. Run `just switch`.
3. Move the data. Sessions from `~/code/work` go to the work profile. All other data goes to the personal profile:

   ```bash
   old=~/.pi/agent
   personal=~/.pi/profiles/personal/agent
   work=~/.pi/profiles/work/agent
   mkdir -p "$personal/sessions" "$work/sessions"
   for d in "$old/sessions/-${HOME//\//-}-code-work"{--,-*}; do
     [ -e "$d" ] && mv -n "$d" "$work/sessions/"
   done
   for d in "$old"/sessions/*; do
     [ -e "$d" ] && mv -n "$d" "$personal/sessions/"
   done
   for f in auth.json config git litellm-models.json models-store.json npm tmp trust.json word-autocomplete; do
     [ -e "$old/$f" ] && mv -n "$old/$f" "$personal/"
   done
   for f in models-store.json trust.json word-autocomplete; do
     [ -e "$personal/$f" ] && cp -Rn "$personal/$f" "$work/"
   done
   find "$old" -name .DS_Store -delete
   find "$old" -depth -type d -empty -delete
   ```

4. Run `pi` in `~/code/work`. Then run `/login anthropic` with the company account.

### More than one Anthropic account in one profile

`extensions/accounts.ts` keeps more than one Anthropic login in one profile. Example: a Pro plan and a Team seat. Do these steps one time for each account:

1. Run `/login anthropic`. Log in with the account.
2. Run `/account save <name>`. Example: `/account save pro`.

The extension keeps the saved logins in `<agent dir>/accounts.json`. This file has mode 0600 and is not in git.

Commands:

- `/account`: select an account from a list. The list shows the 5-hour and 7-day usage of each account.
- `/account use <name>`: switch to the account `<name>`. The next request uses it. No `/login` is necessary.
- `/account rm <name>`: remove the saved account `<name>`.

The footer shows the account name and the usage of the active login. Each Anthropic answer has this usage in its headers. At 98%, the extension shows a warning. When the agent stops, it asks to switch to a different account. Set `PI_ACCOUNT_SWITCH_AT` to change the 98% limit.

A switch writes the selected login into `auth.json`. Before that, the extension copies the newest tokens of the active login back into `accounts.json`. Pi refreshes and rotates these tokens. If the login in `auth.json` is not saved, the switch stops. Then run `/account save <name>` first.

## Rules

1. No new skill unless it solves a **recurring, narrow, well-defined** problem.
2. New prompts must stay under 200 lines. If it's longer, split it or simplify.
3. No third-party extensions unless vendored into this repo with license and attribution. If it is not in this repo, it is not needed.
4. All prompt templates, skills, and markdown output (docs, specs, plans, tasks) must follow `APPEND_SYSTEM.md` (ASD-STE100 Simplified Technical English: short sentences, active voice, approved verb forms, no em dashes, minimize semicolons).
5. All changes go through `just check` before `just switch`.
