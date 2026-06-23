# Kimi Coding Plan Status Item

A small native macOS menu bar widget for tracking Kimi Coding Plan usage.

It shows a tiny animated water indicator in the menu bar. The water level follows the weekly remaining quota: more remaining quota means higher water, and usage drains it down. The menu also opens a translucent detail panel with weekly usage, 5-hour usage, and reset times.

## Features

- Native macOS status item using `NSStatusItem`
- No Dock icon (`LSUIElement`)
- Animated water icon in the menu bar
- Detail panel with fade/slide animation
- Weekly quota percentage
- 5-hour rate-limit percentage
- Reset time display
- Manual refresh and quit actions
- Auto refresh every 5 minutes

## Install

Requires macOS command line tools because the installer compiles a tiny native app:

```bash
xcode-select --install
```

Then run:

```bash
./scripts/install.sh
```

The app is built into:

```text
~/Applications/KimiNativeStatus.app
```

To stop it:

```bash
./scripts/uninstall.sh
```

## API Key

This project does not store or ship any API key.

At runtime it reads the local Kimi Desktop config from:

```text
~/Library/Application Support/kimi-desktop/daimon-share/daimon/config.json
```

The expected key path is:

```text
credentials.kimiCode.apiKey
```

Do not commit that config file.

## Attribution

The usage-tracking idea and Kimi usage API shape were researched from the open-source project `ccswitch`.

This repository only contains the native macOS status item implementation and does not include any local API credentials.

## Notes

This is a personal utility and is currently focused on macOS. It uses Cocoa directly rather than PyQt tray APIs because `QSystemTrayIcon` can report as visible while failing to show up in the macOS menu bar in some environments.
