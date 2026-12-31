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
  set -uo pipefail
  readonly PROFILE="${HOME}/.local/state/nix/profiles/home-manager"
  OLD_GEN="$(readlink -f "${PROFILE}" 2>/dev/null)"
  readonly OLD_GEN
  home-manager switch --flake ".#${HM_FLAKE_ATTR}" || exit
  NEW_GEN="$(readlink -f "${PROFILE}")" || exit
  readonly NEW_GEN
  if [[ -n "${OLD_GEN}" && "${OLD_GEN}" != "${NEW_GEN}" ]]; then
    printf '\n📦 Package changes:\n'
    nvd diff "${OLD_GEN}" "${NEW_GEN}"
  fi
  just fix-quicklook

# Re-register the FluxMarkdown QuickLook extension after a version bump.
# Nix installs each version in a new store path. macOS keeps the old
# registration, so Finder loads the old extension. This recipe removes the
# stale entries and registers the current app.
fix-quicklook:
  #!/usr/bin/env bash
  set -uo pipefail
  shopt -s nullglob
  readonly LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"
  readonly APPEX_PATH="Contents/PlugIns/MarkdownPreview.appex"
  APP="$(readlink -f "${HOME}/.nix-profile/Applications/FluxMarkdown.app" 2>/dev/null)"
  readonly APP
  if [[ -z "${APP}" || ! -d "${APP}" ]]; then
    printf '%s\n' "FluxMarkdown.app not found in the Nix profile. Skipping the QuickLook fix." >&2
    exit 0
  fi
  printf '🔗 Registering QuickLook extension: %s\n' "${APP}"
  for old_app in /nix/store/*flux-markdown-*/Applications/FluxMarkdown.app; do
    [[ -d "${old_app}" && "${old_app}" != "${APP}" ]] || continue
    "${LSREGISTER}" -u "${old_app}" >/dev/null 2>&1
    pluginkit -r "${old_app}/${APPEX_PATH}" >/dev/null 2>&1
  done
  "${LSREGISTER}" -f "${APP}" >/dev/null 2>&1
  pluginkit -r "${APP}/${APPEX_PATH}" >/dev/null 2>&1
  pluginkit -a "${APP}/${APPEX_PATH}" >/dev/null 2>&1
  qlmanage -r >/dev/null 2>&1
  qlmanage -r cache >/dev/null 2>&1
  killall QuickLookUIService >/dev/null 2>&1
  printf '✅ QuickLook now uses:\n'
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

# The host SSH key of the N100 lives outside git. agenix uses it on the N100 to decrypt secrets.
# Make the host SSH key of the N100 (one time). Add the public key to secrets/keys.nix.
n100-host-key:
  #!/usr/bin/env bash
  set -uo pipefail
  readonly KEY_DIR="${HOME}/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh"
  readonly KEY="${KEY_DIR}/ssh_host_ed25519_key"
  if [[ ! -f "${KEY}" ]]; then
    mkdir -p "${KEY_DIR}" || exit
    ssh-keygen -q -t ed25519 -N '' -C 'root@elbaf-sky-n100' -f "${KEY}" || exit
  fi
  chmod 600 "${KEY}" || exit
  cat "${KEY}.pub"

# Boot the N100 from the NixOS minimal ISO, join the Wi-Fi, and add your SSH key for the nixos user first.
# The N100 builds the system, so the Mac does not need a Linux builder.
# Phase 1: install the minimum system (hosts/elbaf-sky-n100/base.nix). This ERASES the disk in 01-disk.nix.
# Then the N100 needs no screen, keyboard, or USB stick. Run `just n100-deploy` on a fast network.
n100-install ip:
  #!/usr/bin/env bash
  set -uo pipefail
  readonly TARGET="nixos@{{ip}}"
  readonly HW_FILE="hosts/elbaf-sky-n100/02-hardware-configuration.nix"
  readonly EXTRA_FILES="${HOME}/.config/nix-config/elbaf-sky-n100/extra-files"
  if [[ ! -f "${EXTRA_FILES}/etc/ssh/ssh_host_ed25519_key" ]]; then
    printf '%s\n' "No host key. Run 'just n100-host-key' first." >&2
    exit 1
  fi
  if [[ -z "${N100_WIFI_SSID:-}" ]]; then
    printf '%s\n' "Set N100_WIFI_SSID in .envrc.local first." >&2
    exit 1
  fi
  # Phase 1 takes the packages from the ISO only when the nixpkgs revisions are the same.
  iso_rev="$(ssh "${TARGET}" nixos-version --revision)" || exit
  lock_rev="$(jq -r '.nodes."nixpkgs-iso".locked.rev' flake.lock)" || exit
  if [[ "${iso_rev}" != "${lock_rev}" ]]; then
    printf '%s\n' "The ISO has nixpkgs ${iso_rev}. The input nixpkgs-iso in flake.nix has ${lock_rev}." >&2
    printf '%s\n' "Set nixpkgs-iso to the ISO revision, then run 'nix flake lock'." >&2
    exit 1
  fi
  printf '%s\n' "Disks on ${TARGET}:"
  ssh "${TARGET}" lsblk -d -o NAME,SIZE,MODEL || exit
  printf '%s\n' "01-disk.nix uses: $(grep -o '/dev/[a-z0-9]*' hosts/elbaf-sky-n100/01-disk.nix)"
  read -r -p "ERASE this disk and install NixOS on ${TARGET}? Type 'yes': " answer
  [[ "${answer}" == "yes" ]] || { printf '%s\n' "Stopped." >&2; exit 1; }
  # Measure the time from the disk erase to the end of phase 1. SECONDS is a bash built-in.
  SECONDS=0
  printf '%s\n' "Start: $(date '+%H:%M:%S')"
  trap 'printf "%s\n" "End: $(date +%H:%M:%S). Phase 1 took $((SECONDS / 60))m $((SECONDS % 60))s."' EXIT
  nix run --inputs-from . nixpkgs#nixos-anywhere -- \
    --flake ".#elbaf-sky-n100-base" \
    --target-host "${TARGET}" \
    --build-on remote \
    --option pure-eval false \
    --extra-files "${EXTRA_FILES}" \
    --generate-hardware-config nixos-generate-config "${HW_FILE}" || exit
  printf '\n%s\n' "Done. Commit ${HW_FILE}, then remove the USB stick."
  printf '%s\n' "Phase 2: on a fast network, run 'just n100-deploy elbaf-sky-n100.local'."

# Edit my own AdGuard Home rules (secrets/n100-adguard-user-rules.age). They are a secret, not plain text in git.
# Weekly: read the query log in the web UI, add rules here, then run `just n100-deploy elbaf-sky-n100.local`.
n100-rules:
  cd secrets && agenix -e n100-adguard-user-rules.age -i "${HOME}/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key"

# Set the password of the AdGuard Home web UI (user admin). The recipe asks for the password and writes
# its bcrypt hash to secrets/n100-adguard-password.age. agenix reads the hash from the pipe, so you copy nothing.
# Then run `just n100-deploy elbaf-sky-n100.local`.
n100-password:
  #!/usr/bin/env bash
  set -uo pipefail
  read -r -s -p "New web UI password: " password; printf '\n'
  read -r -s -p "Type it again: " again; printf '\n'
  if [[ -z "${password}" || "${password}" != "${again}" ]]; then
    printf '%s\n' "The passwords are empty or not the same." >&2
    exit 1
  fi
  hash="$(nix shell nixpkgs#apacheHttpd -c htpasswd -nbBC 10 "" "${password}" | tr -d ':\n')" || exit
  if [[ ! "${hash}" =~ ^\$2[aby]\$[0-9]{2}\$.{53}$ ]]; then
    printf '%s\n' "htpasswd did not make a bcrypt hash." >&2
    exit 1
  fi
  cd secrets || exit
  printf '%s' "${hash}" | agenix -e n100-adguard-password.age -i "${HOME}/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key"
  printf '%s\n' "Done. Run 'just n100-deploy elbaf-sky-n100.local'."

# Phase 2: apply the full NixOS configuration to the N100. The N100 builds the system.
# Use the IP address or elbaf-sky-n100.local (mDNS).
# N100_WIFI_SSID and the addresses (hosts/elbaf-sky-n100/addresses.nix) come from .envrc.local.
# --impure lets the eval read them. A missing address can lock SSH out, so the recipe stops first.
n100-deploy ip:
  #!/usr/bin/env bash
  set -uo pipefail
  readonly TARGET="root@{{ip}}"
  for var in N100_WIFI_SSID N100_LAN_IP N100_LAN_SUBNET N100_TAILSCALE_IP; do
    if [[ -z "${!var:-}" ]]; then
      printf '%s\n' "Set ${var} in .envrc.local first." >&2
      exit 1
    fi
  done
  # Measure the time of the deploy. SECONDS is a bash built-in.
  SECONDS=0
  printf '%s\n' "Start: $(date '+%H:%M:%S')"
  trap 'printf "%s\n" "End: $(date +%H:%M:%S). Phase 2 took $((SECONDS / 60))m $((SECONDS % 60))s."' EXIT
  nix run --inputs-from . nixpkgs#nixos-rebuild -- switch \
    --impure \
    --flake ".#elbaf-sky-n100" \
    --target-host "${TARGET}" \
    --build-host "${TARGET}"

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
  bun test tests/word-autocomplete.test.ts tests/editor-frame.test.ts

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
