#!/usr/bin/env bash
# Apply macOS defaults. Install Nix first. See docs/007-guide-macos.md.

defaults write com.apple.screencapture type jpg
# do not open previous previewed files (e.g. PDFs) when opening a new one
defaults write com.apple.Preview ApplePersistenceIgnoreState YES

# show Library folder
chflags nohidden ~/Library

# show hidden files
defaults write com.apple.finder AppleShowAllFiles NO

# show path bar
defaults write com.apple.finder ShowPathbar -bool true

# show status bar
defaults write com.apple.finder ShowStatusBar -bool true

killall Finder;

defaults write -g InitialKeyRepeat -float 10.0 # normal minimum is 15 (225 ms)
defaults write -g KeyRepeat -float 1.0 # normal minimum is 2 (30 ms)

# Cmd+Space opens Tinycast: turn off the Spotlight shortcut (symbolic hotkey 64).
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
  '<dict><key>enabled</key><false/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>1048576</integer></array></dict></dict>'
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

# Tinycast launcher shortcut: key code 49 (Space) with Carbon cmdKey (256).
killall Tinycast 2>/dev/null
defaults write com.abueammar.tinycast hotkey.togglePalette \
  -string '{"combo":{"_0":{"carbonKeyCode":49,"carbonModifiers":256}}}'
# Launch Services does not always know the Home Manager copy yet, so open it by path.
open "$HOME/Applications/Home Manager Apps/Tinycast.app"
