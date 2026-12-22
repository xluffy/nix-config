---
title: "Coding Agents"
date: 2026-11-06
tags:
  - coding-agents
  - omp
  - pi-agent
  - opencode
  - claudecode
---

# Coding Agents

All coding agents in this repo share a common writing policy: all markdown output must follow ASD-STE100 Simplified Technical English. This policy is enforced via `APPEND_SYSTEM.md` (pi-agent, opencode) and `CLAUDE.md` (claudecode).

The same files also contain a diagram rule. Write each diagram as Mermaid code in an HTML comment. Put an image link after the comment.
Run `mermaid-drawio <document>.md` to render the PNG files with the draw.io web theme. The package is in `pkgs/mermaid-drawio/`. Its `CHANGELOG.md` records the history.

You might be wondering why I have so many coding agents in this repo. I have `claudecode`, `pi-agent`, `opencode`,
and a few others (`codex`, `cursor`, `antigravity-cli`). The last three are mostly for testing and are used very rarely.

## Why so many?

**Claude Code** from Anthropic is a top-tier, market-leading coding agent, so there's no reason not to try it. My
company uses Anthropic models through Google Vertex AI. Personally, though, I don't like it because I think it's
a bit bloated. I also don't want to customize it, so I don't find its output particularly outstanding.

However, Anthropic currently has some of the best models in the world - Opus 4.8 and, more recently, Fable - both
of which are widely regarded as state-of-the-art for coding. Since we're not currently constrained by token usage
or budget, Claude Code paired with Opus still delivers excellent overall results.

## Pi

For personal projects, I use Chinese models such as DeepSeek or Xiaomi's MiMo Pro because they're much fucking cheaper
than Anthropic. I'm completely satisfied with the output - the quality is excellent. With Pi, I customize the
model selection based on the folder path, especially when I'm working on company projects.

When using DeepSeek, I need a coding agent that supports it. DeepSeek doesn't have an official coding agent
(although recently there's Reasonix - a DeepSeek-native coding agent, though still not official). I chose Pi almost
randomly after spending about two minutes reading a comparison between Pi and OpenCode. I ended up choosing Pi
simply because I had a positive impression of it.

I've customized Pi to use Anthropic models through Google Vertex AI. Previously, it worked extremely well, and I
frequently used Pi + Opus 4.8 for company projects. Recently, however, the response speed and token throughput
have become strangely slow. I think Anthropic did something wrong - similar to issue
[#6278](https://github.com/earendil-works/pi/issues/6278) - because Claude Code still performs normally.

My initial experience with Pi was extremely good. The documentation is easy to understand - I only needed about
30 minutes to read through everything and understand how Pi works. Pi is also very lightweight (unlike Claude,
which I find rather bloated), and I really like Pi's prompt templates.

I actually know [Armin Ronacher](https://github.com/mitsuhiko), who is the second-largest contributor to the
project alongside [Mario Zechner](https://github.com/badlogic). I knew Armin from his work on Sentry and because
he's the creator of the Flask framework. I've also read many of his blog posts over the years, so I already had
a very positive impression of him.

I really love Pi. One feature I especially like is that whenever I want to customize something (themes, packages,
extensions, prompt templates, or skills), Pi automatically scans its own source code to find the relevant
implementation. I think that's incredibly cool.

Another thing - which I believe is Pi's biggest selling point, and something I haven't seen in other coding
agents - is how it reinterprets my prompts back to me. Even if my prompt is short, packed with keywords, or full
of typos, Pi rewrites it into a clear, structured form and shows it to me. That way I can read it and confirm
that the agent, the model, and I all share the same understanding. If Pi got it wrong, I just correct it in the
next prompt until we're aligned. I don't know what this soft skill is called, but it's excellent.

I honestly have nothing to complain about, and Pi remains my primary coding agent. That said, I'm always curious
to try new things - which brings me to OpenCode.

## OpenCode

I recently watched this video: [**OpenCode Creator: Why Open-Source AI Models
Dominate**](https://www.youtube.com/watch?v=3C2wWsKXY3c)

Madison (Baseten) interviewed Dax Raad, the co-founder of OpenCode.

I've actually followed both Madison and Dax on Twitter for quite some time and often read their posts.

I've known about Madison since before the AI era. I don't remember exactly when I started following her, but
my first impression was that she was a very talented engineer (and yes, she's also very pretty - I'm just being
honest 😄). I remember reading several of her engineering and product blog posts, which were very well written,
and that's what made me follow her on Twitter.

After watching the interview, I came away with a very positive impression of both Dax and OpenCode. I thought,
"Why not give OpenCode a try?" So I decided to onboard it.

My experience after about 30 minutes of reading the documentation, watching the interview, and using OpenCode:

- The documentation is more extensive than Pi's, but it's still easy enough to read. The configuration is a
  little more complicated.
- I prefer Pi's prompt-template system, while OpenCode seems to rely only on skills, like most other coding
  agents.
- I really like OpenCode's TUI. It looks modern, clean, and lightweight without being overly complicated.
- The animations are smooth and enjoyable.
- After watching the interview and browsing their website, I realized they're building more than just a coding
  agent. They also have projects like Zen and Go, and I think their product vision and business model are quite
  interesting.

## antigravity-cli

I have a Google AI Pro subscription, so I installed `antigravity-cli` here as well. I mainly use Gemini because
it can be shared with my family and includes 5 TB of Google Drive storage. However, my wife says that Gemini Pro
isn't as good as the free version of ChatGPT.

Sometimes I use `antigravity-cli` for code review with Gemini Pro - that's about the only case where I reach for it.

That's my current lineup. Pi for daily work, OpenCode for exploration, and the rest for specific needs. Different
tools for different jobs.

## OMP (oh-my-pi)

`omp` (oh-my-pi) is a fork of `pi` by can1357. The project lives at `github:can1357/oh-my-pi`. It adds LSP support,
a real debugger, and Python and Bun evaluation workers.

OMP uses the subscription for models and authentication. The Home Manager module also links a local profile indicator extension.

The extension shows the selected model's subscription email. It shows `API token` when an API key overrides the subscription.
It refreshes the account label after a model switch, even when the session is idle.

### Install

Add the `omp` input to `flake.nix`:

```nix
omp.url = "github:can1357/oh-my-pi";
```

Add `omp.homeManagerModules.default` to the module list in `mkHomeConfig`. The module provides `programs.omp`
with `enable`, `package`, and `settings`. The module writes `settings` to `~/.omp/agent/config.yml` as a
writable regular file.

The first build compiles the Rust core. The build takes a long time. The `nix-community` cachix in the omp
flake covers dependencies, not the omp package itself.

### Basic config

Create `home-manager/modules/programs/omp.nix`. Import it from `home-manager/home.nix`:

```nix
programs.omp = {
  enable = true;
  settings = {
    startup.quiet = true;
    theme.dark = "titanium";
    defaultThinkingLevel = "xhigh";
  };
};
```

Verify every key with `omp config list --json` after the first switch. Adjust the theme name to an available
omp theme.

### Minimal command menu

OMP 18.10.3 has no built-in command allowlist. Feature flags do not remove commands from the menu.
The [built-in registry](https://github.com/can1357/oh-my-pi/blob/81e1d8927a3c16cfaff2e9456baa8c060e1e0e9b/packages/coding-agent/src/slash-commands/builtin-registry.ts#L42-L78) registers disabled features too.

The local `minimal-commands.ts` extension uses an allowlist. Every unlisted slash command stays hidden and blocked.
New built-ins, extension commands, and `/skill:<name>` commands remain disabled until added.

| Group           | Enabled commands                                                                                                     |
| --------------- | -------------------------------------------------------------------------------------------------------------------- |
| Core            | `/login`, `/logout`, `/model`, `/switch`, `/effort`, `/settings`, `/setup`, `/hotkeys`, `/quit`, `/exit`, `/restart` |
| Sessions        | `/new`, `/clear`, `/resume`, `/session`, `/pin`, `/handoff`, `/export`                                               |
| Agents          | `/todo`, `/jobs`                                                                                                     |
| Diagnostics     | `/usage`, `/stats`                                                                                                   |
| Local templates | `/audit-me`, `/code-review`, `/git-ci`, `/grill-me`, `/manual-review`, `/show-me`, `/spec-quick`, `/spec-workflow`   |

The allowlist also accepts the aliases `/models`, `/providers`, and `/q`.
`/handoff` uses OMP's session-handoff command. Built-in `/review` stays disabled.
OMP runs its bundled `/review` command before it expands templates. Thus `/code-review` runs the pi `review.md` template.
The pi template files stay unchanged.

Edit `enabledCommands` in `home-manager/config/omp/minimal-commands.ts` to change the allowlist.
Use `builtin` for OMP commands and `prompt` for local templates.
For another local template, also add its name to `prompts` in `home-manager/modules/programs/omp.nix`.
Feature flags can still disable the underlying feature.

Completion matches enabled command-name prefixes. Disabled names cannot complete into unrelated enabled commands.
The [input hook](https://github.com/can1357/oh-my-pi/blob/81e1d8927a3c16cfaff2e9456baa8c060e1e0e9b/docs/extensions.md#L511-L541) blocks Enter and Ctrl+Enter submissions before built-in execution.
Normal absolute file paths remain prompt text.

Home Manager generates `~/.omp/minimal.yml`. The shell wrapper loads this overlay for both named profiles.
The overlay loads the three local extensions.
Bare slash commands stay disabled, so plain command names cannot bypass the input hook.
Feature flags disable plan, goal, security, computer use, ratchet, prewalk, extended context, and automatic collaboration.

Typo detection stays enabled on macOS. Word autocomplete uses `auto`, the cross-platform N-gram engine.
Tab accepts a word suggestion with a space. Right Arrow accepts it without a space.
Automatic spelling correction stays disabled by default.

Scope: the main-session TUI menu and submitted slash commands.
This does not restrict model tools, keyboard shortcuts, standalone CLI commands, settings pages, or programmatic entry points.
`--no-extensions` bypasses filtering.
To remove commands from the binary and every entry point, patch the upstream registry and rebuild OMP.

Run `just check`, then `just switch`.
Open a new shell, or source `~/.config/nix-config/function.sh`. Start a new OMP session.
Restart OMP after allowlist changes. `/reload-plugins` is intentionally disabled.

### Code search tools

The overlay enables the built-in `ast_grep` tool for structural code search. OMP disables it by default.

The local `repo-map.ts` extension adds the `repo_map` tool. The tool runs the `repo-map` command from `pkgs/repo-map/`.
The command imports `aider.repomap` from the nixpkgs `aider-chat` package. It does not load an LLM client.
The command ranks the source files with tree-sitter tags and PageRank. Then it prints the key signatures in the token budget.

- The tool is essential, so the model sees its full schema. The description tells the model to call it first when it explores a codebase.
- The default budget is 2048 tokens. Use `--focus FILE` and `--ident NAME` to rank related code higher.
- The command lists files with `git ls-files`. It keeps the tags cache in `~/.cache/repo-map/`, not in the repository.
- The first run on a repository parses all files. The next runs use the cache and parse only the changed files.
- Aider has no tags query for Nix. The map shows `.nix` files by name only.

Run `repo-map [DIR] [--tokens N]` in a shell to see the same map.

### Prompt sync

Home Manager links the five selected pi templates into all three OMP prompt directories:

- `~/.omp/agent/prompts/`
- `~/.omp/profiles/personal/agent/prompts/`
- `~/.omp/profiles/work/agent/prompts/`

Every link uses the same pi source file. Template content is not copied.
The unused OMP links for local `review` and `handoff` templates are removed because OMP commands shadow those names.

### System prompt

`home-manager/config/omp/APPEND_SYSTEM.md` is the OMP system prompt addition. It started as a copy of the pi file. Edit it separately from the pi file.
Home Manager links it to `APPEND_SYSTEM.md` in the same three agent directories as the prompt templates.

The OMP file adds a diagram rule. Write each diagram as Mermaid code in an HTML comment. Put an image link after the comment.
Run `mermaid-drawio <document>.md` to render the PNG files with the draw.io web theme. The package is in `pkgs/mermaid-drawio/`. Its `CHANGELOG.md` records the history.

### Auth

Run `/login` with the subscription account once. The session stores the auth. Then run a test session and
confirm the subscription models appear in the model selector.

The `work` and `personal` profiles store credentials separately. Log in to each profile to show its own email.
