# claude-usage-swift

Native macOS menubar app that shows your Claude.ai session and weekly usage in real time.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange)

## What it looks like

```
✳ 23%                              ← menubar title (session %)

Session (5h)   ▓▓▓▁▁▁▁▁▁▁  23%   ← click → add Calendar reminder
  📅  Resets in 2h  ·  Mon 10:30 AM

Weekly · all models   ▓▓▓▓▓▓▓▁▁▁  75% ⚠
  📅  Resets in 5d  ·  Sun 12:00 AM

Usage credits: off
Updated 10:30 AM

Open Claude.ai Usage
Refresh
────
Quit
```

## Features

- **Real usage data** — reads from `claude.ai/api/organizations/{uuid}/usage`, the same source as the Claude settings page
- **Auto-refresh** — fetches on every menu open + every 5 minutes in the background
- **Calendar reminders** — click any session or weekly row to open a `.ics` in Calendar.app with two alarms (at reset time and 10 min before)
- **Single instance** — `flock` prevents duplicate processes
- **Launches at login** — via a LaunchAgent
- **No Dock icon** — `LSUIElement = true`, lives entirely in the menubar

## How it works

### Auth
Claude's desktop app is an Electron app that stores session cookies in a SQLite database at:
```
~/Library/Application Support/Claude/Cookies
```
The cookies are AES-128-CBC encrypted with a key derived via PBKDF2-SHA1 from a password stored in the macOS Keychain under `Claude Safe Storage`. The app:
1. Reads the keychain password via `SecItemCopyMatching`
2. Derives the 16-byte AES key: `PBKDF2(password, salt="saltysalt", iterations=1003, dklen=16)`
3. Decrypts each cookie: `v10` prefix + 16-byte IV + ciphertext → skip first 16-byte nonce → UTF-8 value
4. Extracts `lastActiveOrg`, `sessionKey`, `anthropic-device-id`

### API
```
GET https://claude.ai/api/organizations/{lastActiveOrg}/usage
Cookie: sessionKey=...; anthropic-device-id=...
```
Response fields used:
- `five_hour.utilization` — session usage % (0–100)
- `five_hour.resets_at` — ISO 8601 reset timestamp
- `seven_day.utilization` — weekly usage %
- `seven_day.resets_at` — weekly reset timestamp
- `extra_usage.is_enabled` / `used_credits` / `monthly_limit` — usage credits info

## Project structure

```
Sources/ClaudeUsage/
├── ClaudeUsageApp.swift   @main App + single-instance flock lock
├── CookieStore.swift      Keychain → PBKDF2 → SQLite → AES-CBC cookie decrypt
├── UsageMonitor.swift     @MainActor ObservableObject, URLSession API, 5-min Timer
└── MenuView.swift         SwiftUI MenuBarExtra(.menu) content
build.sh                   swift build → .app bundle → codesign → install
```

## Build & install

Requires Xcode Command Line Tools.

```bash
git clone https://github.com/mwchief/claude-usage-swift
cd claude-usage-swift
./build.sh
```

This builds a release binary, bundles it as `Claude Usage.app`, signs it ad-hoc, and installs to `/Applications/`.

### Launch at login

```bash
cp com.viktor.claude-usage-bar.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.viktor.claude-usage-bar.plist
```

A sample plist is in the repo root.

## Notes

- **No entitlements needed** — not sandboxed, accesses keychain and Claude's cookie DB directly
- **CommonCrypto** — imported via `-Xcc -I$(SDKROOT)/usr/include` in `Package.swift`; `SDKROOT` is set automatically by `swift build`
- **`ProgressView` doesn't work** in `MenuBarExtra(.menu)` — SwiftUI can't map it to an `NSMenuItem`, so the progress bar uses Unicode block characters (`▓▁`) instead
- Tested on macOS 15 / Apple Silicon
