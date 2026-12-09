<div align="center">

<img src="Resources/AppIcon-1024.png" width="112" alt="Nabız icon">

# Nabız

**A free, open-source macOS menu bar app for system monitoring and developer tools.**

See what is using your Mac, find a process by port, and check your Claude, Codex or Gemini limits.
Nabız also includes a launcher, clipboard history, screenshot editing and screen recording.

<a href="../../releases/latest"><img src="docs/download.svg" width="272" alt="Download Nabız free"></a>

<img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white" alt="macOS 14+">
<img src="https://img.shields.io/github/downloads/matakartal/nabiz/total?label=downloads&color=1DB954" alt="Downloads">
<img src="https://img.shields.io/badge/license-GPLv3-blue" alt="GPLv3">
<a href="https://x.com/mehmetatakartal"><img src="https://img.shields.io/badge/follow-%40mehmetatakartal-000?logo=x&logoColor=white" alt="Follow @mehmetatakartal on X"></a>

[Features](#features) · [Komuta](#komuta--your-day-in-one-window) · [Install](#install) · [MCP setup](#use-it-from-claude-code-and-cursor) · [Privacy](#privacy) · [Türkçe](README.tr.md) · [简体中文](README.zh-CN.md)

<br>

<img src="docs/hero.jpg" alt="Nabız: the menu bar item, its panel, the AI chat window and the launcher">

</div>

## Try it in a minute

1. [Download the latest DMG](../../releases/latest) or [install with Homebrew](#install). Nabız runs on macOS 14+ on Apple silicon and Intel.
2. Click the Nabız icon in the menu bar to see CPU, memory, battery and suggested fixes.
3. Press **⌃⌥Space** and type `:3000` to see which process is using that port. Press **⌃⌥S** to capture and annotate a screenshot.

Use Claude Code or Cursor? [Connect Nabız via MCP](#use-it-from-claude-code-and-cursor) so your agent can find existing dev servers and ports.

## Why Nabız

<table>
<tr>
<td width="25%" valign="top"><b>Native and light</b><br>SwiftUI + AppKit, the system's own menu material and grid. Uses macOS controls and keeps background work light.</td>
<td width="25%" valign="top"><b>Fixes, not just numbers</b><br>When memory runs out it says why and offers the one step that frees the most.</td>
<td width="25%" valign="top"><b>AI that can stay on your Mac</b><br>Apple's on-device model is free, private and works offline — or bring Claude, Codex, Grok or Gemini.</td>
<td width="25%" valign="top"><b>Open and private</b><br>No analytics, no account. Open source, so you can see exactly what it does.</td>
</tr>
</table>

## Built for people who ship with AI

You prompt, agents build, and your Mac quietly fills up. Nabız keeps up with how you work now:

- **Forgotten dev servers and port clashes:** every server an agent started, with its project and port — stop it in
  one click, or ask `:3000` who holds a port. AI apps can ask Nabız over **MCP** too, so Claude Code and Cursor reuse
  a running server instead of starting a second one.
- **Your AI limits before you hit them:** Claude, Codex and Gemini windows in the menu bar, with a warning when one
  burns fast. When one account is nearly out and another has room, open a new CLI session with the other in one click.
- **Every Claude Code session at a glance:** the ones waiting for your permission first, with a notification when one
  starts waiting, and what you used today and this week in tokens and at API prices — per session, project and model.
- **The mess agents leave behind:** finished worktrees, build folders, idle `node_modules`, extra simulators — sized,
  listed and cleaned only after asking. Unpushed commits and projects show at a glance.
- **Ship and show it:** notarization finishes as a notification, screenshots get arrows and steps, and recordings come
  out launch-ready with smooth zooms — for your demo, README or post on X.
- **No context switching:** ask a quick question (⌃⌥A), dictate a prompt (⌃⌥D), keep notes over your editor (⌃⌥M) and
  find anything from the launcher (⌃⌥Space).

## Features

<table>
<tr>
<td width="44%"><img src="docs/panel.png" alt="The panel"></td>
<td valign="top">

### A panel that tells you what to do

- **Menu bar:** CPU, RAM, GPU, network, disk, battery, an AI limit, a market price or an exchange rate — two lines
  or one.
- **Live meters** with a two-minute graph, and a fourth one for a market's last 24 hours (BTC by default); memory pressure, swap, battery health, heat and security.
- **Suggestions with one-tap fixes:** shut down idle simulators, quit the biggest app, push forgotten commits, clear
  gigabytes of developer leftovers.
- **Weather** for your city — now, rain on the way, sunrise or sunset and the coming days — with no location
  permission; the temperature can sit in the menu bar too.
- **Top apps**, a week of **history**, **external display brightness**, **calendar** with one-click join,
  **Hyperliquid markets**, read-only **Hyperliquid positions** from a public address (with a near-liquidation
  warning) and **exchange rates**.
- **Habits** you tick each day and **today's reading**, right in the panel; their pages live in [Komuta](#komuta--your-day-in-one-window).
- Sections fold to a one-line summary; hide crowded menu bar icons; optionally show in the Dock.

</td>
</tr>
</table>

<table>
<tr>
<td valign="top">

### Komuta — your day in one window

Open it from the panel's four-squares button, the menu bar icon's right-click menu, "komuta" in the launcher or the
Dock icon — or let it open each morning.

- **Overview:** the day in a few sentences, quick tools (Pomodoro, Keep awake, Screenshot, Clipboard…), "Needs you"
  with one-tap fixes, and life, companies, the Mac, money, AI and projects side by side.
- **Companies** with their products: work with due dates, meetings and decisions, documents from their own folder
  (with expiry dates), tax number and IBANs copied in one click, links, people and notes — on the Mac, encrypted.
- **Notes and to-dos:** Markdown notes that read like Bear, and every checklist line in one place, with days, times
  and priority typed in words ("pay the bill tomorrow 10:00 !") and reminders.
- **Calendar:** day and week on an hour grid, month and list, with free time and quick add in words.
- **Health:** your habits with a year of days each, beside screen time, sleep, water and weight; a weekly report.
- **Reading:** the Quran, the Tevrat and the İncil with a daily plan. It opens on the verse you left off at; highlight
  in four colours, underline, bookmark and add notes, gather them on "My notes", and talk a passage over with the AI
  beside the page.
- **Tools** from the menu bar's grid, and **search** that finds anything on any page.

</td>
<td width="56%"><img src="docs/komuta.png" alt="Komuta: a company page"></td>
</tr>
</table>

<table>
<tr>
<td valign="top">

### AI chat — on your Mac or on your own subscriptions

- **Apple's on-device model** is the default: free, no account, nothing leaves the Mac, and it works offline
  (Apple Intelligence, macOS 26). It also names your chats and suggests your next message.
- **⌃⌥I** opens the chat in Komuta, like the providers' own apps. Switch to Claude, Codex, Grok or Gemini through the
  CLIs you already use — each with its real models and thinking levels, on your own plan.
- **Web search** with sources for Claude, Codex and Grok — and no other tools, no files, no commands. Your own CLI
  setup (MCP servers, plugins, hooks) stays out of the chat.
- **Your Nabız data, on or off:** the **Nabız** button beside the model lets Claude or Codex read your companies,
  notes, to-dos, calendar, habits and this Mac when a question is about them — read-only. Off, it answers like any AI.
- Pinned chats, folders, search (⌘K), images and PDFs, side chats (⌥⌘S), quoting, branching, a queue while it
  writes, "Summarize and continue", and a ring that shows how full the chat is.
- **Quick questions** (⌃⌥A), your own AI commands on selected text, **dictation** (⌃⌥D) and **AI limits** with a
  warning before they run out. Chats are stored encrypted.

</td>
<td width="56%"><img src="docs/ai-chat.png" alt="AI chat"></td>
</tr>
</table>

<table>
<tr>
<td width="56%"><img src="docs/screenshot-editor.png" alt="Screenshot editor"></td>
<td valign="top">

### Screenshots and recordings

- **⌃⌥S:** area, window or screen, then arrows, boxes, text, numbered steps, blur, spotlight, crop and a gradient
  frame. Copy the text in it, pin it over every app, drag it out.
- **⌃⌥R:** record the screen, a window or an area with sound and your camera. The editor draws a smooth pointer,
  rings each click and zooms where you clicked; add backgrounds, captions made on this Mac, cuts and speed-ups.
  Export MP4 up to 4K or GIF.

</td>
</tr>
</table>

<table>
<tr>
<td valign="top">

### A launcher for everything

**⌃⌥Space**, keyboard first, ⌘K for every action on a row.

- Apps, files, notes, emoji, Shortcuts, scripts and system commands.
- Maths, money and units: `20% of 150`, `100 usd`, `0.5 btc`, `5 km mi`, `tokyo`, `today + 30 days`.
- Quicklinks, snippets, clipboard history (⌃⌥V), sound output and Bluetooth, video links via yt-dlp.
- Your own shortcut or alias for any row.

</td>
<td width="56%"><img src="docs/launcher.png" alt="Launcher"></td>
</tr>
</table>

<table>
<tr>
<td width="56%"><img src="docs/launcher-dev.png" alt="Listening ports in the launcher"></td>
<td valign="top">

### Made for developers

- **Ports:** `:3000` tells you who holds it and lets you stop or open it.
- **Dev servers** with their project and uptime — open one on your phone with a QR code.
- **Projects** with branch, changes and unpushed commits; open in your editor, start Claude Code, run scripts.
- **Homebrew** updates in one tap, without opening Terminal.
- **Docker**, **simulator** tools, careful **clean-up** that shows what it frees, and **notarization** in the panel.
- **MCP server:** Claude Code, Claude Desktop and Cursor read your Mac's status, ports and projects.
- Launcher answers: JWT, Unix time, hashes, UUIDs, colours, cron, HTTP codes, Base64, JSON (check, format,
  TypeScript), regex, links without tracking and comparing two copied texts.

</td>
</tr>
</table>

<table>
<tr>
<td valign="top">

### And the everyday tools

Pomodoro and focus mode (with website blocking), keep awake, timers, notes that float over every app (⌃⌥M), window
layouts (halves, quarters and thirds from the keyboard, or every window arranged at once), Caps Lock as a Hyper key, a
bar over selected text, a file shelf you shake open while dragging, PDF and picture tools (right-click → Services → Edit with Nabız: edit a PDF (change its text, write, highlight, draw, sign, black out), merge, arrange pages by dragging, shrink, pick pages, make scans searchable, watermark, page numbers, lock, convert, resize, get under a size, join pictures, hide faces, remove the location or the background; videos: make smaller, get under a size, GIF, save or remove the sound; any file: SHA-256 and checking it against a hash), 2FA codes from a setup key or QR code, pick a colour, read text or QR on screen, speed test, password and UUID, eject disks, cache cleaners,
hidden files, desktop icons, schedules and a one-file backup.

Settings has a searchable sidebar in Turkish and English, and **What can it do?** lists every shortcut and tool.

</td>
<td width="34%"><img src="docs/tools.png" alt="Tools grid"></td>
</tr>
</table>

## Install

**Homebrew:**

```bash
brew tap matakartal/nabiz https://github.com/matakartal/nabiz && brew trust matakartal/nabiz && brew install --cask matakartal/nabiz/nabiz
```

**Or download** `Nabiz-x.y.z.dmg` from [Releases](../../releases/latest), open it and drag Nabız to Applications.

Builds are universal (Apple silicon and Intel), signed with a Developer ID and notarized by Apple, so Nabız opens
without warnings. macOS 14 or later. A short welcome shows where things are, and new versions update themselves from
the panel's **Update** button.

## Use it from Claude Code and Cursor

Turn on Settings → MCP (one click adds it to Claude Code and Claude Desktop), or add it yourself:

```bash
claude mcp add --scope user nabiz -- /Applications/Nabiz.app/Contents/MacOS/Nabiz --mcp
```

Your agents can then see this Mac's status, the dev servers and ports already running (so they reuse a server
instead of starting a second one), your projects, Docker, AI limits and where they're heading, Claude Code's usage
and running sessions, calendar and notes — and start timers, focus mode or a screen recording.

### Claude Code's status line

Nabız can fill Claude Code's status line with the current account's 5-hour and weekly limits, what today's Claude
Code use would cost at API prices, and this session's cost:

```text
5h 78% left · week 59% left · today $162.38 · session $1.23
```

Settings → AI Limits → **Copy setup** copies the lines below with your app's path; add them to
`~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "'/Applications/Nabiz.app/Contents/MacOS/Nabiz' --statusline"
  }
}
```

The command reads a small file the running app keeps up to date, so it answers in milliseconds and never goes to the
network. It follows the account in `CLAUDE_CONFIG_DIR`; limits need Claude turned on in Settings → AI Limits.

## Shortcuts

| Keys | What | Keys | What |
| --- | --- | --- | --- |
| ⌃⌥Space | Launcher | ⌃⌥I | AI chat |
| ⌃⌥V | Clipboard history | ⌃⌥A | Ask AI |
| ⌃⌥M | Notes | ⌃⌥D | Dictation |
| ⌃⌥S | Screenshot | ⌃⌥R | Screen recording |

Every shortcut can be changed or turned off in Settings → Shortcuts, and any launcher row can get its own.

## Privacy

Everything about your Mac is measured locally. Nabız has no analytics and no account. It goes online only for:

| What | Where | When |
| --- | --- | --- |
| Exchange rates | [frankfurter.dev](https://frankfurter.dev) (ECB daily rates) | When rates are shown |
| Market prices | `api.hyperliquid.xyz` | When markets are shown or alerts are set |
| Hyperliquid positions | `api.hyperliquid.xyz` — only the wallet address you enter, read-only | Only after you enter an address |
| Weather | `open-meteo.com` — only the chosen city's coordinates | When the weather is shown |
| Updates | GitHub releases | Periodically |
| Books for reading | GitHub releases (Nabız's own) — only the file is asked for, and it is checked before opening | Only when you press Download |
| AI limits | Each provider's own usage endpoint, with the sign-in its CLI already keeps | Only for providers you turn on |
| AI chat | The provider you pick, through its own CLI | When you chat; Apple's on-device model never leaves the Mac |
| Reading with the AI | The passage, the words you picked and your notes on it go to the AI you chose | Only when you ask about a passage |
| AI chat reading your Nabız data | What Nabız's read-only tools return (companies, notes, to-dos, calendar, system status, projects…) goes to that provider | Only while the **Nabız** button in the chat is on (Claude and Codex) |
| Homebrew updates | Homebrew's own servers, through your `brew` | When you press Check now or Update, or once a day if you turn that on |
| Your requests | Web search, yt-dlp, speed test | Only when you ask |

Nabız reads only your own user's processes and never asks for administrator rights. Some tools ask macOS once for
screen recording, Accessibility, the microphone, speech, the calendar or System Events. Clipboard history and AI
chats are encrypted on disk with a key in your Keychain; the MCP server listens on a socket only your user can open;
crash reports stay on your Mac until you choose to send one.

## Build and contribute

Xcode 27 or later (Swift 6.4) to build; the app itself runs on macOS 14 or later.

```bash
./build.sh            # build/Nabiz.app, universal
./build.sh install    # also copies it to ~/Applications and opens it
./build.sh dmg        # also packages build/Nabiz-<version>.dmg
swift test            # unit tests
./release.sh publish  # test, sign, notarize, staple and publish the GitHub release
```

<details>
<summary><b>Development helpers</b></summary>

- `Nabiz --snapshot out.png [--dark]` renders the panel with live data. Add `--settings --page general`,
  `--launcher "100 usd"`, `--ai-window "question"`, `--shot image.png --seed` or `--help` for other windows, and
  `--chrome` for a real titled window. The screenshots here are made this way; `swift scripts/make-hero.swift`
  builds the cover image from them.
- `Nabiz --snapshot out.png --komuta overview|company|notes|calendar|… [--demo-companies --demo-life]` renders a Komuta
  page (with made-up data), and `--reader today|chapter|notes [--reader-chat]` the reading page.
- `Nabiz --ask "question" [--engine claude|codex|grok|gemini|onDevice]` prints the AI's answer, to check each engine.
- `python3 scripts/check-columns.py` checks that side-by-side columns line up on every two-column page.
- `Nabiz --calc "5 km mi"` prints what the calculator would show.
- `Nabiz --mcp` runs the MCP server for AI apps.
- `swift scripts/make-icon.swift` regenerates the app icon.
- Signing for releases: `xcrun notarytool store-credentials nabiz` once, then `./release.sh publish`.

</details>

<details>
<summary><b>Project layout</b></summary>

| Path | What |
| --- | --- |
| `Sources/Nabiz/App.swift` | Status item, panel window, menus, snapshot renderer |
| `Sources/Nabiz/Views/` | Panel, launcher, AI chat, reading, Settings, help, notes and welcome windows |
| `Sources/Nabiz/Monitor/` | CPU, memory, GPU, process, network, battery, simulator, dev server and Docker samplers |
| `Sources/Nabiz/Tools/` | Launcher, calculator, AI, clipboard, markets, rates, developer tools, MCP server |
| `Sources/Nabiz/Tools/Komuta/` | Komuta: overview, companies, notes, to-dos, calendar, health, reports |
| `Sources/Nabiz/Tools/Shot/`, `Tools/Rec/` | Screenshot editor and screen recorder |
| `Sources/Nabiz/Support/` | Settings keys, the `L("tr", "en")` helper, menu bar text, updates |
| `Sources/Nabiz/DesignSystem/Theme.swift` | Colours, type, spacing, menu grid |

Every user-facing string is written in both languages side by side: `L("Türkçe", "English")`.

</details>

- [Report a bug or suggest a feature](../../issues/new/choose).
- [Ask a question or share how you use Nabız](../../discussions).
- [Contribute a change](CONTRIBUTING.md) or [report a security issue privately](SECURITY.md).

## Author

Made by **Mehmet Ata Kartal** — follow [@mehmetatakartal on X](https://x.com/mehmetatakartal) for updates.

Nabız is free. If you trade crypto, signing up on [Bybit with my referral link](https://www.bybit.com/register?affiliate_id=971&group_id=971&group_type=1) supports its development
(it's a referral link; you pay nothing extra).

## License

Nabız is free software under the [GNU GPL v3 or later](LICENSE): use it, study it, change it and share it — and
anything you distribute that is based on it stays open under the GPL too. The name and icon are not part of the
licence; forks use their own (see [TRADEMARK.md](TRADEMARK.md)).

© 2026 Mehmet Ata Kartal.
