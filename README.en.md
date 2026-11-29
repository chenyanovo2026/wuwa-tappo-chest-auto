# Wuwa Tappo Chest Auto-Claimer

[![release](https://img.shields.io/github/v/release/chenyanovo2026/wuwa-tappo-chest-auto?label=release&color=orange)](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest) [![license](https://img.shields.io/badge/license-MIT-blue)](LICENSE) [![platform](https://img.shields.io/badge/platform-Windows-lightgrey)](#)

**English** | [中文](README.md)

> ### 🖱️ [Download WuwaTappoChestAuto-Setup.exe](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest/download/WuwaTappoChestAuto-Setup.exe)
>
> **Double-click the exe and press "Install"** — no unzipping, no .bat files, no administrator rights.
> It installs to `%LOCALAPPDATA%\WuwaTappoChestAuto`, registers the logon autostart, and can be removed with the same window's "Uninstall" button.
>
> ⚠️ The exe is unsigned, so Windows SmartScreen may say "Windows protected your PC": click **More info → Run anyway**.
>
> The installer lets you **pick the install folder** (default `%LOCALAPPDATA%\WuwaTappoChestAuto`) and **switch between Chinese and English**; both choices are remembered.
> Silent mode: `WuwaTappoChestAuto-Setup.exe /silent /dir:"D:\tools\WuwaTappoChestAuto" /lang:en`
>
> Prefer a portable copy: download [wuwa-tappo-chest-auto.zip](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest/download/wuwa-tappo-chest-auto.zip), extract it somewhere permanent and double-click `install.bat`.
>
> **Direct link failing?** (`objects.githubusercontent.com` is often unreachable from mainland China.) Prefix the URL with a mirror:
> <https://gh-proxy.com/https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest/download/WuwaTappoChestAuto-Setup.exe>
> Alternatives: swap `gh-proxy.com` for `ghfast.top` or `ghproxy.net`.
>
> Also: [repository](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto) · [Releases page](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/releases/latest) · [source zip](https://github.com/chenyanovo2026/wuwa-tappo-chest-auto/archive/refs/heads/main.zip) · [deployment steps](#deployment-from-scratch)

A tiny Windows-only helper for the **Wuwa Tappo** desktop pet (Tauri 2 + WebView2): when the 30-minute chest cooldown expires, the chest is claimed automatically — no more clicking.

- No administrator rights (UIA can invoke elements of an elevated window, which is the whole trick — see below)
- No cursor movement, no focus stealing, no popups: it runs invisibly and does not get in your way
- One PowerShell script, a few dozen lines of logic, easy to read and change

---

## Disclaimer

- **Unofficial.** Not affiliated with Kuro Games or the Wuwa Tappo developers.
- "Wuthering Waves", "Wuwa Tappo" and all related names, icons and artwork belong to their owners. **This repository contains no game assets**, only automation scripts.
- This tool **reproduces normal user input**. Using third-party tools may violate the terms of service. **Use at your own risk**, including account risk. The author takes no responsibility for any consequences.
- Provided mainly as a reference for how to drive a WebView2 app with Windows UI Automation.

---

## Requirements

- Windows 10 / 11, PowerShell 5.1 (built in — nothing to install)
- Wuwa Tappo installed and logged in, the pet visible on screen (this tool does not start it)
- **No administrator rights needed**

## Deployment from scratch

### 1. Make sure the pet works

Start Wuwa Tappo and click the pet once: two countdown bubbles (`12:34` style) appear next to it. That means the chest mechanism is alive.

### 2. Download into a permanent folder

```powershell
git clone https://github.com/chenyanovo2026/wuwa-tappo-chest-auto.git D:\tools\wuwa-tappo-chest-auto
```

No git? Use **Code → Download ZIP** and extract to a **permanent** path such as `D:\tools\wuwa-tappo-chest-auto`.

> ⚠️ Do not keep it in `Downloads` or a temp folder: the autostart entry stores this path. Move or delete the folder and autostart breaks.

### 3. Unblock the downloaded files (ZIP only)

Right-click the ZIP → **Properties** → tick **Unblock** → OK, *then* extract. Already extracted? Run once inside the folder:

```powershell
Get-ChildItem -Recurse | Unblock-File
```

Otherwise the "downloaded from the Internet" mark may stop Windows from running the scripts.

### 4. Install (pick one)

**A. Easiest: double-click `install.bat`**

**B. Command line:**

```powershell
cd D:\tools\wuwa-tappo-chest-auto
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

It writes a startup entry to `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\WuwaTappoChestAuto.vbs`, stops any older instance and starts a fresh hidden one right away. From then on it starts with every logon; the pet does not even have to be running yet (the script waits).

> Why not a scheduled task: without admin rights `schtasks /create` returns `Access is denied`, while the Startup folder needs no privileges at all.

### 5. Verify

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\chest_auto.ps1 -Once
Get-Content .\chest_auto.log -Tail 5
```

`IDLE no chest button` means the pet was found and chests are on cooldown (normal). Then just wait: within 8 seconds after a cooldown expires the log shows

```
[2026-11-29 14:26:11] CLAIM via=uia cls=reward-btn center=2513,1272 attempt=1
```

### 6. Day to day

- Nothing to do. Check the log for `CLAIM` / `IDLE` if you are curious.
- Stop and remove autostart: double-click `uninstall.bat` (or `install.ps1 -Uninstall`).
- Temporarily stop: end that `powershell.exe` in Task Manager, or create a `stop.flag` file in the folder — the loop exits on its next round.
- Run in the foreground only: `install.ps1 -Uninstall`, then run `chest_auto.ps1`; closing the window stops it.

### 7. Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| `install.bat` flashes and closes | Run `install.ps1` from a PowerShell window to see the error; usually an incomplete extraction |
| Autostart does nothing and no `chest_auto.log` is created | v1.0.0 bug: when the install path contains non-ASCII or spaces, the Startup VBS was written as ASCII and the path turned into `??`. Upgrade to v1.0.1, or move the folder to an ASCII-only path and reinstall |
| Log says `PET_NOT_RUNNING` | The pet is not running, or its process name changed (`-ProcessName`) |
| Log says `PET_WINDOW_NOT_FOUND` | The pet is hidden by game mode, or the window title changed after an update (`-WindowTitle`) |
| Always `IDLE` although a chest is clickable | The accessibility tree is not readable (major version change) — open an issue with the log |
| `WARN countdown=00:0x ... no claim button` | Class name changed; the mouse fallback already kicked in — still worth an issue |
| `HIDDEN pet is not shown ...` | The pet is hidden (tray menu / hotkey / the "hide pet" setting). A hidden pet stops exposing its UI to accessibility, so nothing can be pressed. Claiming pauses until it is shown again — the log then says `VISIBLE ... resumed`, and anything that finished cooling down meanwhile is claimed at once |
| Antivirus complains | Everything is plain-text PowerShell plus one VBS launcher, audit it yourself |
| New PC / another Windows user | Install once per user (the Startup folder is per-user) |

---

## How it works

Wuwa Tappo is a Tauri 2 + WebView2 app, so the chest UI is plain DOM. Two findings matter:

**1. Mouse injection does not work (unless you are elevated)**

The pet is started by a scheduled task with `RunLevel=Highest`, i.e. it runs **as administrator**. While an elevated window owns the foreground, a medium-integrity process sees:

- `SetCursorPos()` returns `False`, `GetLastError() = 203 (ERROR_ACCESS_DENIED)`, the cursor does not move
- `SendInput()` reports success but the events are silently dropped by UIPI
- `AttachThreadInput()` fails across integrity levels

So "screenshot → find coordinates → click" is a dead end at normal privileges.

**2. UI Automation can read *and* press**

UIA lets a lower-privilege client read and `Invoke` elements of a higher-privilege window. Dumping the pet's WebView2 accessibility tree shows the chest in one of three states:

| State | DOM |
| --- | --- |
| Cooling down | `Group.reward-anchor` contains `Image.reward-countdown`; the element's **Name is the remaining time** (`12:34`) |
| **Claimable** | The same spot becomes `Button.reward-btn` |
| Claimed | `Image.chest-reward-popup … playing` appears, `reward-countdown` resets to `29:59` |

Every 8 seconds the script walks the pet window's raw tree by hand and, when it finds a button whose class mentions `reward`/`chest`/`treasure`, calls `InvokePattern.Invoke()`.

> Why walk manually: `FindAll(Descendants, …)` uses the Control View, which filters out elements like `setting-switch` and `reward-btn` and returns zero results. Only `TreeWalker.RawViewWalker` shows them.

## Parameters

| Parameter | Default | Meaning |
| --- | --- | --- |
| `-IntervalSec` | `8` | Scan interval in seconds |
| `-LogPath` | `<script folder>\chest_auto.log` | Log file, rotated above 512 KB |
| `-ProcessName` | `WuwaTappo` | Process name without `.exe` |
| `-WindowClass` | `Tauri Window` | Pet top-level window class |
| `-WindowTitle` | `Wuwa Tappo` | Pet top-level window title |
| `-Once` | off | Scan once and exit (handy for testing) |

## Reading the log

```
[2026-11-29 13:57:24] START interval=8s once=False pid=5352 match=(?i)(reward|chest|treasure)
[2026-11-29 14:26:11] CLAIM via=uia cls=reward-btn center=2513,1272 attempt=1
[2026-11-29 14:26:12] IDLE no chest button
```

| Line | Meaning |
| --- | --- |
| `CLAIM via=uia` | Claimed successfully (confirmed by the server) |
| `CLAIM via=click` | UIA failed, the mouse fallback worked |
| `IDLE no chest button` | Heartbeat every 5 minutes, nothing claimable |
| `HIDDEN pet is not shown ...` | Pet is hidden, claiming paused (resumes by itself once shown) |
| `WARN countdown=00:00 … no claim button` | Countdown hit zero and stayed there for three scans (~24 s) without a button: usually a renamed class after an app update; only then a fallback click is attempted |
| `PET_NOT_RUNNING` / `PET_WINDOW_NOT_FOUND` | Pet not running, or hidden (e.g. game mode) |

## FAQ

**Does an app update break it?**
Usually not. The script re-resolves the window every round by process name + window class + title, so restarts and PID changes are fine. The real risk is the `reward-btn` class being renamed, which is why matching is a loose "button whose class mentions `reward`/`chest`/`treasure`", with a `WARN` + fallback click when a countdown hits zero and no button shows up.

**Will I get banned?**
The tool does one thing: press a normal button in a normal UI, roughly once every 30 minutes. It does not touch game memory, inject code or modify client files. Third-party tool risk cannot be guaranteed by the author — judge for yourself.

**I do not want to see the pet but still want chests claimed - what do I do? Use opacity, not "hide".**

These are two different mechanisms and give opposite results:

| How | Is the UI still there | Can it still claim |
|---|---|---|
| Tray menu -> hide pet | No - the whole UI leaves the accessibility tree | No - the log says `HIDDEN` until it is shown again |
| Tray menu -> window opacity -> 25% (lowest tray step) / the opacity slider in settings -> 0% | Yes - only the rendering is transparent | Yes, unchanged |

Measured on v1.0.3: with `windowOpacity = 0` the tree still exposes all 29 nodes (`pet-dock`, `chest-reward-popup-layer`, `pet-toolbar`...), so claiming works exactly as before. Set the opacity to 0% if you want an invisible pet that never misses a chest.

Two caveats:

- Transparent is not click-through: the window is still there, so clicks on that corner are still swallowed by the pet (emote bubbles may pop up). Turn on "window passthrough" if that bothers you - this tool presses buttons through UI Automation rather than the mouse, so it keeps working.
- Chests that finish cooling down while the pet is hidden are **not lost**: hiding for a while and showing it again claimed both accumulated chests within 8 seconds (two consecutive `CLAIM via=uia ... attempt=1` lines in the log).

**One-click 0 % (the tray menu has no 0 %)**

The four tray steps (25 / 50 / 75 / 100) are compiled into the pet's exe and cannot be extended from outside, so a fully invisible pet normally means opening the settings panel. `set-opacity.ps1` does that for you over UI Automation - no mouse movement, no focus stealing, no admin rights:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1 -Percent 0    # invisible
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1 -Percent 100  # visible
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1               # print current value
powershell -NoProfile -ExecutionPolicy Bypass -File .\set-opacity.ps1 -Toggle       # flip 0 % <-> 100 %
```

`install.bat` / `install.ps1` also drops a desktop shortcut that toggles 0 % <-> 100 % with a double click (no console window), and removes it again on uninstall.

Output looks like `opacity 0 -> 100`. Exit codes: `2` = pet not running, `3` = settings panel unavailable, `4` = slider not found (usually the pet is in the "hidden" state - press F9 first).

**Why does it skip chests during "game mode"?**
In game mode, or when fullscreen detection kicks in, the pet hides and the chest UI is not rendered at all, so the log shows `IDLE` / `PET_WINDOW_NOT_FOUND`. That is app behaviour, not a bug. You can turn off "enter game mode on fullscreen" in the pet's settings.

**Two chests?**
There is a `reward-anchor` on each side of the pet with independent cooldowns; both are handled.

**Multiple monitors / display scaling?**
UIA returns physical pixels and no DPI conversion is needed; coordinates are only used for the log and the mouse fallback, so scaling does not affect detection.

## Known limitations

- Windows only (UIA + WebView2)
- Depends on WebView2 exposing its accessibility tree. If a future build disables that, UIA sees nothing (the log then stays at `IDLE`) — the only "silent failure" mode
- Class names are implementation details; a major redesign may need the match pattern updated (one regex)

## Releasing

The version lives in one place: `version.txt`. After changing code:

```powershell
"1.0.1" | Set-Content version.txt   # 1. pick the version
.\release.ps1                       # 2. build + tag + upload assets
git add version.txt; git commit -m "chore: release v1.0.1"; git push
```

Each release uploads two identical zips: `wuwa-tappo-chest-auto.zip` (no version in the
name, linked via `/releases/latest/download/`, never rots) and
`wuwa-tappo-chest-auto-v1.0.1.zip` (versioned, for archives and old links).
No README edit is needed when releasing.

## License

MIT, see [LICENSE](LICENSE).
