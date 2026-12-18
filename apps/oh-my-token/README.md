---
title: "oh-my-token"
date: 2026-12-18
tags:
  - oh-my-token
  - macos
  - menu-bar-app
  - usage-monitor
---

# oh-my-token

A read-only macOS menu bar app that shows Claude and ChatGPT usage across multiple accounts.

## Screenshots

The menu bar popup shows the usage of each visible account.

<img src="screenshot.png" alt="oh-my-token menu bar popup" width="400">

The Accounts window adds, edits, hides, and removes accounts. It groups the accounts by workspace.

<img src="screenshot-accounts.png" alt="oh-my-token Accounts window" width="540">

## Purpose

Track usage limits and reset times in one place, without opening each provider website.
Keep usage monitoring separate from the coding agent that sends requests.

## Main features

- Monitor many Claude and ChatGPT accounts at the same time.
- Add up to 5 accounts for each provider in each workspace, for example 5 Claude accounts in Personal.
- Edit the name, the workspace, or the visibility of an account. Remove an account in the Accounts window.
- Hide signed-out accounts in the menu bar with one setting.
- Show a display email instead of the real login email. The login does not change.
- Show Claude session, weekly, and model-specific usage.
- Show ChatGPT Work and Codex dashboard allowances, including 5-hour and weekly windows.
- Show usage bars, reset countdowns, and the last update time.
- Follow the macOS light or dark appearance with an opaque popup background.
- Refresh connected accounts automatically or with the Refresh button.
- Use WebKit to sign in to provider websites and read usage with each account's website session.
- Keep each account's cookies and session separate.
- Import a website session instead of signing in through the Accounts window.
- Select a Claude workspace when an account has more than one.

## Read-only usage

The app reads account details and usage through GET requests.
It never sends prompts or conversation requests.
It does not run a coding agent.

See [SECURITY.md](SECURITY.md) for session storage and authentication details.

## Out of scope

The app will not automatically switch accounts when an account reaches its usage limit.
I use another coding agent, so this app only monitors usage.
Account selection stays outside this app.

See [CHANGELOG.md](CHANGELOG.md) for build instructions and the change history.
