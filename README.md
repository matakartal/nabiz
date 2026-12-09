<div align="center">
<img src="Resources/AppIcon-1024.png" width="96" alt="Nabız app icon">

# Nabız

**System monitor, developer tools and quick actions in your Mac menu bar.**

See what's slowing down your Mac, find what's running on a port, and check how much AI usage you have left. Capture a screen recording, sign a PDF or get to your notes from the same app.

<a href="../../releases/latest"><img src="docs/download.svg" width="240" alt="Download Nabız for macOS"></a>

**Free and open source · macOS 14+ · Apple silicon and Intel**

[Install](#install) · [Features](#what-you-can-do) · [Privacy](#privacy) · [Türkçe](README.tr.md) · [简体中文](README.zh-CN.md)

<img src="docs/hero.jpg" alt="Nabız system panel, menu bar, AI chat and keyboard launcher">
</div>

## Install

Download the DMG from [the latest release](../../releases/latest) and drag Nabız into Applications. Release builds are signed and notarized. Updates appear in the menu bar panel.

With Homebrew:

```bash
brew tap matakartal/nabiz https://github.com/matakartal/nabiz
brew trust matakartal/nabiz
brew install --cask matakartal/nabiz/nabiz
```

Open Nabız and click its menu bar icon. Try **⌃⌥Space**, then type `:3000` to find the process using that port or `5 km mi` to convert a distance. Shortcuts are configurable in Settings.

## What you can do

| When you want to… | Open… |
| --- | --- |
| Find what's using CPU or memory | **System panel.** See live CPU, memory, GPU, network, disk and battery readings. Review suggested fixes for issues like idle simulators or high memory use. |
| See what's running on your Mac | **Developer tools.** Find ports and dev servers by project, check Git branches and unpushed commits, review old build files before cleaning up, and manage Homebrew updates. |
| Check AI limits or active sessions | **AI Limits.** Track Claude, Codex and Gemini usage windows. See active Claude Code sessions, including ones waiting for your approval, and review token counts and estimated API costs. |
| Find an app, file or copied snippet | **Launcher and clipboard.** Open apps, files and shortcuts, convert units, format JSON, compare copied text or recall a clipboard item. |
| Show someone how something works | **Screenshot and recording tools.** Add arrows, numbered steps or blur to screenshots. Record a window or area with audio and camera, add click zooms or captions, and export MP4 or GIF. |
| Work with PDFs, images or video | **Finder → Services → Edit with Nabız.** Edit and sign PDFs, make scans searchable, convert or resize images, trim videos, or preview a batch rename and undo it. |
| Plan your day | **Komuta.** Keep your calendar, Markdown notes, to-dos, company records, habits and reading in one window. Open it from the four-square button in the panel. |

The panel also has weather, exchange rates and optional read-only Hyperliquid positions. Everyday tools include a Pomodoro timer, window layouts, keep awake, floating notes and text recognition. Open **What can it do?** in the panel for the full list.

| Launcher | Screenshot editor |
| --- | --- |
| ![Launcher showing developer tools](docs/launcher-dev.png) | ![Screenshot editor with annotation tools](docs/screenshot-editor.png) |

## AI chat

Press **⌃⌥I** to open chat in Komuta. On a Mac with Apple Intelligence enabled and macOS 26 or later, Apple's on-device model can answer offline. You can also choose Claude, Codex, Grok or Gemini through the CLI and account you already use. Claude, Codex and Grok chat can search the web and cite sources.

The **Nabız** toggle in Claude and Codex chat gives the selected provider read-only access to relevant app data, such as notes, calendar entries or project status. Chats support attachments, search, folders and pinned conversations.

## Claude Code and Cursor

Enable MCP in **Settings → MCP**. Claude Code, Claude Desktop and Cursor can use it to check local ports, reuse dev servers and see project status. To add it to Claude Code manually:

```bash
claude mcp add --scope user nabiz -- /Applications/Nabiz.app/Contents/MacOS/Nabiz --mcp
```

For the Claude Code status line, enable Claude under **Settings → AI Limits**, choose **Copy setup**, and add the copied configuration to `~/.claude/settings.json`. It shows the 5-hour and weekly limits and usage estimates from the running app's local cache.

## Shortcuts

| Keys | Action | Keys | Action |
| --- | --- | --- | --- |
| ⌃⌥Space | Launcher | ⌃⌥V | Clipboard history |
| ⌃⌥S | Screenshot | ⌃⌥R | Screen recording |
| ⌃⌥I | AI chat | ⌃⌥A | Quick AI question |
| ⌃⌥M | Floating notes | ⌃⌥D | Dictation |

## Privacy

System readings and file processing happen on your Mac. Nabız has no analytics or required account. Clipboard history and AI chats are encrypted on disk using a Keychain-backed key. The local MCP socket is restricted to your macOS user. Crash reports stay local until you choose to send one.

| Feature | What connects to the internet |
| --- | --- |
| Updates and reading downloads | GitHub Releases serves update checks and reading files you request. |
| Weather, rates and markets | Open-Meteo receives the selected city's coordinates. Frankfurter provides exchange rates. Hyperliquid provides market data and read-only positions for a public address you enter. |
| AI limits and cloud chat | Enabled providers receive usage requests through your CLI sign-in. Cloud chat sends your inputs to the provider you select, along with any reading context you ask about or app context you enable. |
| Homebrew and other online tools | Homebrew runs when requested or when you enable daily checks. Web search, speed tests and media downloads run on request. |

macOS may ask for permission when you use features such as screen recording, Accessibility, microphone, speech, calendar or System Events. Nabız runs without administrator privileges.

## Build and contribute

Build with Xcode 27+ (Swift 6.4). The app uses SwiftUI and AppKit and runs on macOS 14+.

```bash
./build.sh      # build/Nabiz.app
swift test
```

- [What's new](CHANGELOG.md) lists releases and changes.
- [Support](SUPPORT.md) explains how to get help, report bugs or request a feature.
- [Contributing](CONTRIBUTING.md) and [design guidelines](docs/DESIGN.md) explain how to work on the project.
- [Security policy](SECURITY.md) explains where to report a vulnerability privately.

Nabız is developed by [Mehmet Ata Kartal](https://x.com/mehmetatakartal). The source is licensed under the [GNU GPL v3 or later](LICENSE). See the [trademark guidelines](TRADEMARK.md) for use of the Nabız name and icon.

You can support development through the author’s [Bybit referral link](https://www.bybit.com/register?affiliate_id=971&group_id=971&group_type=1).

© 2026 Mehmet Ata Kartal.
