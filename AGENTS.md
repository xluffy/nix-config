# nix-config Architecture

Home Manager configuration for macOS (MacBook Pro, aarch64-darwin) and Ubuntu/NixOS (x86_64-linux) machines.

## Directory Structure

```
.
├── flake.nix                 # Entry point: inputs, mkHomeConfig, homeConfigurations, devShells
├── flake.lock
├── shell.nix                 # Dev shell (direnv-managed)
├── justfile                  # Task runner: switch, check, fix, update, gc
├── nix.conf                  # Nix daemon config
├── home-manager/
│   ├── home.nix              # Main HM config: programs, nix-index, llm-agents, pi-agent
│   ├── modules/
│   │   ├── core/             # ca.nix, dev.nix, cli.nix, gui.nix, font.nix, nix.nix, dev-php.nix, dev-llm.nix, dev-db.nix, dev-ops.nix, dev-terraform.nix
│   │   ├── programs/         # git.nix, tmux.nix, fzf.nix, ssh.nix, 1password.nix, common.nix, pi.nix, omp.nix, karabiner.nix, zed.nix
│   │   └── shell/            # bash.nix, function.sh, inputrc, prompt configs
│   └── config/               # Raw configs: .npmrc, iterm2.json, kube_config.age, pi/, nvim/, zed/
├── hosts/                    # Host-specific notes (README.md)
├── secrets/
│   ├── secrets.nix           # Agenix decryption mapping
│   ├── deepseek.age
│   └── README.md
├── bin/                      # bootstrap.sh, check-eval.sh
└── docs/                     # NNN-guide-*.md, NNN-notes-*.md, NNN-*-research.md, images/
                              # NNN-*.md: 000-* master docs, NNN-spec-* specs (composer input assist), images/NNN-*.png
```

## Key Dependencies (flake inputs)

- `nixpkgs` → `nixos-25.05` (stable)
- `nixpkgs-unstable` → `nixos-unstable` (for bleeding-edge packages)
- `home-manager` → `release-25.05`
- `agenix` — secret encryption/decryption
- `nix-index-database` — command-not-found lookup
- `llm-agents` (numtide/llm-agents.nix) — LLM agent packages
- `omp` (can1357/oh-my-pi) — omp coding agent (subscription)

## Hosts

| Host output name | System | User | GUI |
|---|---|---|---|
| `quang.van.nguyen@Nguyens-MacBook-Pro.local` | aarch64-darwin | quang.van.nguyen | yes |
| `quangne@Quangs-Mac-mini` | aarch64-darwin | quangne | yes |
| `xluffy-zzbot@elbaf-sky-n100` | x86_64-linux | xluffy-zzbot | no |

Each host has custom `extraSpecialArgs`: `pkgs-unstable`, `llm-agents`, `agenix-cli`, `hasGUI`.

## Common Commands

```bash
just switch   # Apply HM config (reads $HM_FLAKE_ATTR from .envrc.local)
just check    # Validate eval
just fix      # alejandra format + deadnix + statix
just update   # Update nixpkgs-unstable flake input
just gc       # Garbage collect profiles older than 2 days
just app-run  # Build and run oh-my-token from source (fast incremental SwiftPM build)
```

## Pi-Agent Configuration

Managed via `home-manager/modules/programs/pi.nix` and `home-manager/config/pi/`:
- `settings.json` — pi settings
- `models.json` — custom model definitions (deepseek, mimo, claude)
- `APPEND_SYSTEM.md` — system-level policy appended to every pi session (no em dashes, minimize semicolons)
- `cached-op.sh` — cached operation helper

### Profiles

Each pi profile has its own agent directory. Each directory keeps its own `auth.json` and sessions. HM links the same config files into both directories.

|Profile|Agent directory|Paths|
|---|---|---|
|personal|`~/.pi/profiles/personal/agent`|All paths except `~/code/work`|
|work|`~/.pi/profiles/work/agent`|`~/code/work`|

The `pi` function in `shell/function.sh` sets `PI_PROFILE` and `PI_CODING_AGENT_DIR`. Run `/login anthropic` one time in each profile. `minimal-footer.ts` shows the profile and the email of the Anthropic login.

`cached-op.sh` is shared. HM links it to `~/.pi/cached-op.sh`.

### Prompt Templates

Live in `home-manager/config/pi/prompts/` (HM links them into the `prompts/` directory of each profile):
- `spec-workflow.md` — Full spec → plan → phased execution → pair review
- `spec-quick.md` — Lightweight spec for small changes
- `review.md` — Code review against specs and best practices
- `git-ci.md` — Conventional commit messages and PR workflow
- `grill-me.md` — Stress-test a plan/design/document through relentless Q&A
- `audit-me.md` — Audit code/documents against defined criteria
- `handoff.md` — Handoff context between sessions
- `arch-map.md` — Deep scan the repo and build an interactive HTML page of its architecture

### Skills

Domain-specific knowledge in `home-manager/config/pi/skills/`:
- `nix-helper` — Nix, NixOS, Home Manager configurations
- `nix-config-helper` — This repo's structure, modules, tasks, and secrets
- `bash-scripting` — Clean, maintainable bash/shell scripts
- `data-charts` - Rules to pick, build, and review data charts: chart type, metrics, color, titles, labels, hover, zoom, views
- `laravel-helper` — Laravel >=10.x coding conventions and patterns
- `laravel-best-practices` — Impact-prioritized Laravel rules by topic (Eloquent, caching, queues, security, etc.)

### Extensions

Minimal custom extensions in `home-manager/config/pi/extensions/`:
- `company-provider.ts` — Custom model provider
- `accounts.ts` — `/account`: more than one Anthropic login in one profile. It switches the login without `/login` and asks to switch at 98% plan usage
- `minimal-footer.ts` — Minimal TUI footer with Nerd Font glyphs
- `context.ts` — `/context` command: a grid of the context window usage and the estimated tokens for each category
- `editor/` — The composer editor: a rounded mauve box with a Nerd Font prompt, and the ghost text of `word-autocomplete/`. Pi allows only one editor component, so all editor changes go here. `editor/icons.ts` holds the Nerd Font glyphs for the editor and the footer. The terminal font must be a Nerd Font
- `word-autocomplete/` — Ghost-text English word completion from a base dictionary (SCOWL + wordfreq) plus an optional corpus file outside git (`/autocomplete`, `just pi-corpus`, `just pi-dictionary-preview`)

### Policy

- All markdown output (docs, specs, implementation plans, tasks, README files) must follow ASD-STE100 Simplified Technical English: short sentences (max 20/25 words), active voice, approved verb forms only, no em dashes, minimize semicolons, one topic per sentence, consistent terminology
- This policy is enforced via `APPEND_SYSTEM.md` (pi, opencode, omp)
- Prompts stay under 200 lines. Skills only for recurring, narrow, well-defined problems
- No third-party extensions — if it's not in this repo, it's not needed

## OMP Configuration

Managed via `home-manager/modules/programs/omp.nix` and the `omp` flake input:
- `programs.omp.settings` — written to `~/.omp/agent/config.yml` (startup.quiet, theme.dark, defaultThinkingLevel)
- Prompt templates — synced from `config/pi/prompts/` to `~/.omp/agent/prompts/`
- System prompt — `config/omp/APPEND_SYSTEM.md`, a copy of the pi file plus a diagram rule, linked to `APPEND_SYSTEM.md` in all three OMP agent directories. Diagrams: Mermaid code in an HTML comment, then an image link to a PNG file that `mermaid-drawio` renders (`pkgs/mermaid-drawio/`)
- Code search: `astGrep.enabled` turns on the built-in `ast_grep` tool. `config/omp/repo-map.ts` adds the `repo_map` tool, which runs `repo-map` (`pkgs/repo-map/`, a wrapper around `aider.repomap`)
- Auth — subscription login via `/login` inside a session
- Models, skills, extensions, and API keys are not configured: the subscription provides them

## Secrets

Encrypted with `agenix`. Host SSH keys are used for decryption. `secrets.nix` maps secret files to host public keys.

## Coding Conventions

- Nix formatting: alejandra
- Dead code removal: deadnix
- Static analysis: statix
- All changes go through `just check` before `just switch`
- Host-specific overrides use `extraModules` in `flake.nix`, not inline conditionals
