# They Are Billions — Save Manager

A modern, lightweight WPF Save Manager for **They Are Billions** (**GOG** & **Steam** compatible) built with native Windows PowerShell — no external runtime or installation required.

---

## Features

* **Two Visual Themes:** Switch live between **They Are Billions (Steampunk)** (emerald, aged brass borders, Georgia serif headings & blueprint gear texture) and **Dark Modern**.
* **Real-Time Save Diagnostics:** Scans your `Saves` folder, validates `.zxsav` / `.zxcheck` pairs, checks encrypted ZIP integrity, and distinguishes active missions from defeat or campaign map files.
* **1-Click Defeat Recovery:** Instantly restore the game's `_Backup` auto-save or fall back to the campaign map (`~.zxcampaign`) with an automatic safety backup before any change.
* **In-Game Auto-Backup & History:** Watches your `Saves` folder every 5 seconds and backs up valid mission saves (ignoring ~12 KB defeat saves), with automatic rotation, custom labels/notes, and 1-click restore.
* **Custom Maps Manager (`CustomLevels`):** Paste a Steam Workshop URL/ID (auto-fetches the real map title & downloads `.TABLEVEL` maps via SteamCMD), import local `.tablevel` / `.zip` / `.zxsav` files, rename maps safely, or clean up installed maps in one place.
* **Permanent In-Game Health Bars:** Optional setting (with quick System Tray toggle) that holds your bound health-bar key (recommended: `F12` or `NumPad 1`) whenever *They Are Billions* is focused — surviving `Alt+Tab` and new games — and instantly releases it when switching back to Windows.
* **Windows Recycle Bin Recovery:** Scans your current session's Recycle Bin to recover accidentally deleted saves.
* **Emergency Kill:** Instantly terminates `TheyAreBillions.exe` before a defeat overwrites your save.
* **Full Automation, Taskbar Icon & Shortcuts:** Auto-detects **GOG** and **Steam** installations, uses the custom zombie icon in the System Tray and Windows taskbar, and lets you create Desktop / Start Menu shortcuts with 1 click in **Settings**.
* **100% Bilingual Interface (EN / FR):** English by default, switchable to French in **Settings** (saved automatically).
* **Built-in GitHub Auto-Updater:** Checks for new releases on startup (plus a clickable top-bar badge) and updates cleanly without touching your `config.json` or `_Backups_TAB`.

---

## Requirements

* **Windows 10 / 11**
* **Windows PowerShell 5.1** (built-in) or **PowerShell 7+**

---

## Installation & Usage

1. Download the latest `.zip` from the **[Releases](https://github.com/0Vendicator0/They-Are-Billions-Save-Manager/releases)** page.
2. Extract it into a dedicated folder **outside** your `Saves` folder (e.g., `Documents\My Games\They Are Billions\TAB Save Manager\`).
3. Double-click **`Start_TAB_SaveManager.vbs`** to launch silently (no PowerShell console window).
4. Open **Settings** to create a Desktop / Start Menu shortcut (with the zombie icon), customize theme, language (**EN / FR**), permanent health bars, and game automation.

> **Steam Tip:** Disable **Steam Cloud** in *They Are Billions* properties on Steam so it doesn't overwrite your restored local saves.

---

## Project Structure

```text
They-Are-Billions-Save-Manager/
├── Start_TAB_SaveManager.vbs   # Silent English launcher (double-click to run)
├── README.md
├── LICENSE
├── .gitignore
├── app/
│   ├── TAB_SaveManager.ps1     # Main WPF application
│   └── TAB_GameWatcher.ps1     # Lightweight background watcher for TheyAreBillions.exe
└── assets/
    ├── tab_zombie.ico          # Custom zombie icon (window, taskbar, tray, shortcuts)
    └── tab_theme_bg.png        # Steampunk blueprint & gear background texture
```

---

## License

MIT License — see `LICENSE` for details.
