---
title: "oh-my-token Changelog"
date: 2026-12-30
tags:
  - oh-my-token
  - changelog
  - swift
  - swiftui
  - swiftui-macros
  - macos
  - usage-monitor
---

# oh-my-token Changelog

This file records the changes to the `oh-my-token` app.
It starts with the initial version and ends with the current state.
Read this file to understand the app and to build your own version.

## How to build

- The app needs macOS 14 or later.
- Nix supplies Swift 6.4 (nixos-26.11) and the macOS SDK. Xcode is not required.
- Do not use SwiftUI macros. See [SwiftUI macros and Swift 6.4](#swiftui-macros-and-swift-64).
- `nix build .#oh-my-token` builds the app.
- `just switch` installs the app through Home Manager.
- `just app-run` builds and runs the app from source with a fast cache.
- `nix-shell apps/oh-my-token/shell.nix` opens a shell with Swift 6.4 for `swift build`.
- The Swift package has no external dependencies.
- The Swift source lives in `apps/oh-my-token/Sources/OhMyToken/`.
- The Nix package lives in `pkgs/oh-my-token.nix`.

## Initial version

### Multi-account menu bar monitor

- The menu bar shows the usage of three accounts: Claude Personal, Claude Work, and ChatGPT Plus Personal.
- Each account uses a separate persistent WebKit data store.
- One account cannot overwrite the reading of another account.

### Separate website readers

- The Claude reader reads `/api/account`, `/api/organizations`, and the organization usage endpoint.
- The reader shows session, weekly, and model-specific percentages and reset times.
- The ChatGPT reader reads the session, the account check, and the dashboard usage endpoint.

### Sign-in and account checks

- The Accounts window has a Sign in action for each account.
- The Check account action reads the usage after sign-in.
- A failed request keeps the last reading with its original time and a stale marker.
- An authentication rejection clears the reading.

### Session import

- The Import session action accepts a website Cookie request header.
- The app stores the imported cookies in the local macOS Keychain.
- The import helps when Google sign-in or company SSO cannot run in the app browser.

### Nix packaging

- The app builds from source with Nix.
- Home Manager installs the app on GUI-enabled macOS hosts.
- Linux configurations do not include the package.

## Changes

### Work and Codex dashboard

- The ChatGPT reader now reads only the Work and Codex dashboard allowance.
- The dashboard shows a 5-hour window and a weekly window.
- An account with extra allowances shows one row for each allowance.

### Read-only guarantee

- The app never sends a prompt and never uses account tokens.
- The shared request helper sends GET requests only and accepts no request body.
- This rule applies to Claude and ChatGPT.
- The app removed the conversation initialization request.

### Nix overlay fix

- The overlay no longer forces stdenv during evaluation.
- The platform comes from the pre-overlay package set.
- The infinite recursion is gone and `just check` passes.

### Custom app icon

- The app has a gradient icon in `AppIcon.icns`.
- The icon contains all 10 standard sizes.
- Finder and the app window show the icon.

### Prominent controls

- The popover buttons have a visible resting surface.
- The Accounts window uses bordered buttons.
- Check account is prominent and Disconnect is red.

### Custom menu bar icon

- The menu bar shows a custom 18x18 template icon.
- The icon size matches the menu bar height of BetterDisplay and Clocker.
- The icon is monochrome and adapts to light and dark mode.

### Compact popover layout

- Each usage window is one line plus a thin progress bar.
- The reset countdown and the update time are inline.
- All accounts fit without scrolling.

### Faster builds

- The Nix derivation is split into a Swift binary step and a small app-bundle step.
- An icon or plist change rebuilds in about 3 seconds.
- A `.#swift` dev shell and `just app-run` give a fast incremental build.

### Focused Accounts window

- The Accounts window manages accounts only.
- It shows the connection status, the workspace picker, and the account actions.
- Usage stays in the menu bar and is not repeated in the window.

### Usage color thresholds

- Below 80 percent the progress bar uses the accent color.
- From 80 percent the bar turns orange. From 90 percent the bar turns red.
- The rule is the same for every provider.

### Account order

- The main screen sorts accounts by name.
- The name uses the form `Provider · Profile`.
- ChatGPT Plus · Personal comes first, then Claude · Personal, then Claude · Work.

### Workspace picker

- The picker now shows only when the account has more than one workspace.
- The Claude usage endpoint is per organization. The app must know the organization.
- One workspace is selected automatically, so no picker is needed.

### Security document

- `SECURITY.md` describes where the app stores cookies and sessions.
- It describes the Keychain service, the WebKit data folder, and the UserDefaults keys.
- It repeats the read-only rule and the Disconnect behavior.

### Audit fixes

- OMT-01: Disconnect is available when the account check failed or did not run.
- OMT-02: The sign-in window and the popups show the actual page origin and an external-site warning.
- OMT-02: The main window and the popups use one navigation rule. A clicked external link opens in the system browser.
- OMT-03: The Claude reader clears a saved workspace that is no longer available.
- OMT-03: One remaining workspace is selected again. More than one workspace shows the picker.
- OMT-04: An invalid reset time becomes unavailable. The other usage values stay.
- `SECURITY.md` now states that the ChatGPT reader uses the session token for authentication.

### Performance review fixes

- Finding 1: A usage read does not keep the full website loaded.
- Finding 1: Each read loads the provider `/robots.txt` file in a hidden page. The reader script runs on this page. The app closes the page after the read.
- Finding 1: The sign-in website exists only while the sign-in window is open. When the window closes, the app closes the website and its popups. The cookies stay.
- Finding 2: Refresh reads all connected accounts at the same time. A slow account does not delay the other accounts.
- Finding 3: Automatic refresh runs every 5 minutes. In Low Power Mode or at a serious thermal state, it runs every 15 minutes.
- Finding 3: The refresh timer has a tolerance of one fifth of the interval. macOS can group the wake-up with other timers.
- Finding 3: Manual refresh runs at once.
- Finding 4: The Nix package builds a release binary. `just app-run` keeps the fast debug build.

### Native, theme-aware popup

- The native menu bar window controls the popup corners and shadow.
- Opaque surfaces stay consistent above white and dark windows.
- The popup follows the macOS light or dark appearance.
- The app removed the custom blur view and its window-background changes.
- Each account shows its email below the account name.
- Larger usage text and more space improve readability.
- The Accounts window uses an opaque system background.
- Usage requests, refresh intervals, and account sessions are unchanged.

### Multiple accounts in each workspace

- The account list is not fixed. The app stores the list in UserDefaults.
- The Add account action adds an account. Choose the provider, the workspace, and an optional name.
- Each workspace accepts up to 5 accounts for each provider.
- The Accounts window groups the accounts by workspace.
- The Edit action (pencil button) opens the account editor.
- The editor changes the name, the workspace, and the Hide in menu bar setting.
- The editor cannot change the provider, because the website session belongs to one provider.
- A move to a full workspace is not possible. The Save button is disabled.
- The Remove action removes an account and deletes its website session.
- The first three accounts keep their IDs, so their sessions stay.

### Display email

- The account editor has an optional Display email field.
- The menu bar, the Accounts window, and the sign-in window show the display email instead of the signed-in email.
- The display email changes only the display. Sign-in, account checks, and sessions use the real email.
- An empty field shows the signed-in email again.
- The field placeholder shows the real email, so you can compare the two.

### Hidden accounts

- Each account has a Hide in menu bar checkbox.
- The Hide signed-out accounts in the menu bar setting hides each account without a session.
- Hidden accounts do not refresh automatically. Refresh in the Accounts window still works.
- When no account is visible, the menu bar shows a message.

### Clean app-run output

- The Swift dev shell suppresses the target warning of the Nix compiler wrapper.
- `just app-run` builds `Package.swift` for macOS 14. The linker warnings about macOS 12 are gone.
- `just app-run` waits for the old app process to exit before it opens the new app. This stops error -600.

### New screenshots

- `screenshot.png` shows the current menu bar popup.
- `screenshot-accounts.png` shows the Accounts window with workspace groups.
- The README shows both screenshots.

### Subscription plan

- Each account shows its subscription plan as a badge next to the account name.
- The menu bar popup and the Accounts window show the badge.
- The Claude reader gets the plan from `rate_limit_tier` and `capabilities` of the selected organization.
- Examples of Claude plans: Pro, Max 5x, Max 20x, Team, and Enterprise.
- The ChatGPT reader gets the plan from `plan_type` of the usage dashboard or the personal account.
- Examples of ChatGPT plans: Free, Plus, and Pro.
- The badge does not show when the website does not report a plan.

### Swift 5.10 in shell.nix

- `shell.nix` uses the nixpkgs input of the root flake in `flake.lock`.
- Before this change, `shell.nix` used the `<nixpkgs>` channel, which supplies Swift 5.8.
- `Package.swift` needs Swift 5.10. Thus `swift build` failed in the old shell.

### Start at login

- A Home Manager launchd agent starts the app at login.
- The agent lives in `home-manager/modules/core/gui.nix`.
- The agent runs `/usr/bin/open -a` on the app copy in `~/Applications/Home Manager Apps/`.
- The `copyApps` path stays the same after each rebuild.
- When the app already runs, `open` does not start a second instance.
- Only macOS hosts with a GUI get the agent.

### SwiftUI macros and Swift 6.4

- The repo moved to nixos-26.11. Swift changed from 5.10.1 to 6.4.2.
- Swift 6.4 always uses the macOS 27 SDK. In that SDK, SwiftUI `@State` is a macro.
- The macro plugin (`SwiftUIMacros`) comes only with Xcode. The Nix Swift toolchain does not have it, so the build failed.
- `State` is still a property wrapper type. `ViewState.swift` adds the alias `ViewState`, which does not use the macro.
- All views now use `@ViewState` instead of `@State`. The behavior is the same.
- Do not use these SwiftUI macros:
  - `@State`: use `@ViewState`.
  - `@Entry`, `@Animatable`, and `@AnimatableIgnored`.
  - `#Preview` and `@Previewable`.
- Property wrappers, for example `@Environment`, `@StateObject`, `@ObservedObject`, and `@Published`, do not need the plugin.
- The app still needs macOS 14 or later.

## Notes for your own build

- Change the first account list in `Sources/OhMyToken/Account.swift`. Add other accounts in the Accounts window.
- Change the reader scripts in `ClaudeUsageReader.swift` and `ChatGPTUsageReader.swift`.
- Keep the read-only rule. Do not add a request body or a prompt request.
- Use `@ViewState`, not `@State`. Do not use other SwiftUI macros.
- Use `just app-run` for fast iteration and `just switch` for the final install.
