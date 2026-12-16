# Claude Usage Meter

A tiny always-on-top desktop widget for Windows that shows your **Claude plan usage** – the current 5-hour window and the weekly limit – plus what **Claude Code** is doing right now.

Inspired by the ESP32 desk gadgets for Claude Code token usage, but it runs right on your PC screen – no extra hardware.

<p align="center"><img src="docs/clawd.png" width="360" alt="Claude Usage Meter"></p>

## Features

- **Current & weekly usage** with reset countdowns, colour-coded bars (green < 50 %, orange < 80 %, red ≥ 80 %)
- **Live Claude Code status** read from the local session files: *Reading file…*, *Running command…*, *Thinking…*, *Waiting for your answer*, *Done · waiting for you*
- **6 themes**: Clawd, Paper, Neon, Terminal, Nord, Midnight
- **Always on top**, size (75–200 %), opacity, **click-through** mode
- **English / German** UI, switchable in the context menu
- Tray icon, drag to move, double-click to refresh, settings are remembered
- **Starts with Windows** (optional), no console window
- Single small `.exe` – no installation, no dependencies beyond Windows PowerShell 5.1 (built into Windows)

<p align="center"><img src="docs/themes.png" alt="Themes"></p>

## Getting started

1. Download or clone this repo.
2. Run `Install.ps1` – it creates a Start-menu and autostart shortcut and starts the widget:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\Install.ps1
   ```

   Or just double-click `ClaudeUsageMeter.exe`.
3. If the widget says *Not signed in*: right-click → **Sign in to Claude…**. This runs `claude auth login` (it also finds the Claude Code bundled with the Claude desktop app).

Right-click the widget for all options. When click-through is on, turn it off via the tray icon.

## How it works

- **Usage** comes from the same endpoint Claude Code uses (`api.anthropic.com/api/oauth/usage`), authenticated with the Claude Code OAuth token in `%USERPROFILE%\.claude\.credentials.json`. The widget refreshes the token itself when it expires. Polled every 2 minutes.
- **Status** comes from the newest Claude Code transcript in `%USERPROFILE%\.claude\projects\**\*.jsonl` (last assistant/user entry → tool name → label). Nothing leaves your machine except the usage request to Anthropic.
- The `.exe` is a small C# launcher with the PowerShell/WPF script embedded; it extracts it to `%LOCALAPPDATA%\ClaudeUsageMeter` and runs it hidden. Settings live in `settings.json` next to the exe.

> **Note:** the usage endpoint is not an officially documented public API and may change.

## Building

```powershell
powershell -ExecutionPolicy Bypass -File .\Build.ps1
```

Uses the `csc.exe` that ships with .NET Framework 4 – no SDK needed. `ClaudeUsageMeter.ps1 -Demo` shows sample data, `-Snapshot <folder>` renders all themes to PNG.

## Files

| File | Purpose |
|---|---|
| `ClaudeUsageMeter.ps1` | The widget (WPF UI, usage polling, status detection) |
| `src/Launcher.cs` | EXE wrapper that embeds and starts the script |
| `Build.ps1` | Builds `ClaudeUsageMeter.exe` incl. icon |
| `Install.ps1` | Shortcuts (Start menu + autostart) and start |

## Disclaimer

Unofficial hobby project, not affiliated with or endorsed by Anthropic.

## License

MIT
