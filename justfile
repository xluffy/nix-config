default: switch

alias b := bootstrap
alias s := switch
alias l := list
alias ls := list
alias f := fix
alias c := check
alias ql := fix-quicklook

bootstrap:
  nix develop

# Set HM_FLAKE_ATTR to your flake output name (user@hostname). Use .envrc.local (gitignored) or shell rc so each machine can differ without editing this file.
switch:
  #!/usr/bin/env bash
  set -euo pipefail
  profile="$HOME/.local/state/nix/profiles/home-manager"
  old_gen=$(readlink -f "$profile" 2>/dev/null || true)
  home-manager switch --flake ".#${HM_FLAKE_ATTR}"
  new_gen=$(readlink -f "$profile")
  if [ -n "$old_gen" ] && [ "$old_gen" != "$new_gen" ]; then
    echo ""
    echo "📦 Package changes:"
    nvd diff "$old_gen" "$new_gen"
  fi
  just fix-quicklook

# Re-register the FluxMarkdown QuickLook extension after a version bump.
# Nix installs each version in a new store path. macOS keeps the old
# registration, so Finder loads the old extension. This recipe removes the
# stale entries and registers the current app.
fix-quicklook:
  #!/usr/bin/env bash
  set -euo pipefail
  lsr="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"
  app="$(readlink -f "$HOME/.nix-profile/Applications/FluxMarkdown.app" 2>/dev/null || true)"
  if [ -z "$app" ] || [ ! -d "$app" ]; then
    echo "FluxMarkdown.app not found in the Nix profile. Skipping the QuickLook fix." >&2
    exit 0
  fi
  appex="$app/Contents/PlugIns/MarkdownPreview.appex"
  echo "🔗 Registering QuickLook extension: $app"
  for old in /nix/store/*flux-markdown-*/Applications/FluxMarkdown.app; do
    [ -d "$old" ] || continue
    [ "$old" = "$app" ] && continue
    "$lsr" -u "$old" >/dev/null 2>&1 || true
    pluginkit -r "$old/Contents/PlugIns/MarkdownPreview.appex" >/dev/null 2>&1 || true
  done
  "$lsr" -f "$app" >/dev/null 2>&1 || true
  pluginkit -r "$appex" >/dev/null 2>&1 || true
  pluginkit -a "$appex" >/dev/null 2>&1 || true
  qlmanage -r >/dev/null 2>&1 || true
  qlmanage -r cache >/dev/null 2>&1 || true
  killall QuickLookUIService >/dev/null 2>&1 || true
  echo "✅ QuickLook now uses:"
  pluginkit -m -v -p com.apple.quicklook.preview 2>/dev/null | grep -i markdown || true

# Build and run the oh-my-token app from source. Uses the SwiftPM build cache,
# so a rebuild after a small change takes a few seconds instead of about 45s.
# The -Xbuild-tools-swiftc target builds Package.swift for macOS 14. The
# default (macOS 12) conflicts with the macOS 14 SDK flags.
# The wait loop stops error -600: `open` fails while the old process still exits.
app-run:
  #!/usr/bin/env bash
  set -uo pipefail
  ROOT="$(git rev-parse --show-toplevel)" || exit
  ARCH="$(uname -m)"
  readonly ROOT ARCH
  readonly APP_DIR="${ROOT}/apps/oh-my-token"
  readonly BIN="${APP_DIR}/.build/${ARCH}-apple-macosx/debug/oh-my-token"
  readonly BUNDLE="${APP_DIR}/.build/oh-my-token.app"
  readonly PROCESS_PATTERN="oh-my-token.app/Contents/MacOS/oh-my-token"
  readonly MAX_WAIT_STEPS=50
  nix develop "${ROOT}#swift" --command \
    swift build --package-path "${APP_DIR}" -c debug --product oh-my-token \
      --disable-sandbox --disable-automatic-resolution \
      -Xbuild-tools-swiftc -target -Xbuild-tools-swiftc "${ARCH}-apple-macosx14.0" || exit
  rm -rf "${BUNDLE}" || exit
  mkdir -p "${BUNDLE}/Contents/MacOS" "${BUNDLE}/Contents/Resources" || exit
  cp "${APP_DIR}/Info.plist" "${BUNDLE}/Contents/Info.plist" || exit
  cp "${APP_DIR}/AppIcon.icns" "${BUNDLE}/Contents/Resources/AppIcon.icns" || exit
  cp "${BIN}" "${BUNDLE}/Contents/MacOS/oh-my-token" || exit
  pkill -f "${PROCESS_PATTERN}" 2>/dev/null
  for (( attempt = 0; attempt < MAX_WAIT_STEPS; attempt++ )); do
    pgrep -f "${PROCESS_PATTERN}" >/dev/null || break
    sleep 0.1
  done
  open "${BUNDLE}"

list:
  home-manager packages

gc-dry-run:
  nix-collect-garbage --delete-older-than 2d --dry-run

gc:
  nix-collect-garbage --delete-older-than 2d

check:
  just check-eval
  just test

check-eval:
  bash bin/check-eval.sh

test:
  bats tests/
  bun test tests/omp-commands.test.ts
  bun test tests/word-autocomplete.test.ts

fix:
  alejandra .
  deadnix --edit .
  statix fix .

update:
  nix flake update

# Build the extra corpus file of pi word autocomplete from your corpus.toml, outside git.
# The file goes to the personal pi profile unless PI_CODING_AGENT_DIR is set.
[positional-arguments]
pi-corpus *args:
  PI_CODING_AGENT_DIR="${PI_CODING_AGENT_DIR:-$HOME/.pi/profiles/personal/agent}" home-manager/config/pi/extensions/word-autocomplete/build-dictionary.py corpus "$@"

# Show the ghost text of sample drafts: the base, and the base plus a corpus file.
[positional-arguments]
pi-dictionary-preview *args:
  PI_CODING_AGENT_DIR="${PI_CODING_AGENT_DIR:-$HOME/.pi/profiles/personal/agent}" bun home-manager/config/pi/extensions/word-autocomplete/preview.ts "$@"
