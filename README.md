# They Are Billions — Save Manager

A modern, lightweight WPF Save Manager for **They Are Billions** (**GOG** & **Steam** compatible) built with native Windows PowerShell — no external runtime or installation required.

---

## Features

* **Two Visual Themes:** Switch live between **They Are Billions (Steampunk)** (emerald, brass borders, Georgia serif headings & blueprint gear texture) and **Dark Modern**.
* **Real-Time Save Diagnostics:** Scans your `Saves` folder, validates `.zxsav` / `.zxcheck` pairs, checks encrypted ZIP integrity, and distinguishes active missions from defeat or campaign map files.
* **1-Click Defeat Recovery:** Instantly restore the game's `_Backup` auto-save or fall back to the campaign map (`~.zxcampaign`) with an automatic safety backup before any change.
* **In-Game Auto-Backup & History:** Watches your `Saves` folder every 5 seconds and backs up valid mission saves (ignoring ~12 KB defeat saves), with automatic rotation, custom labels/notes, and 1-click restore.
* **Custom Maps Importer (`CustomLevels`):** Paste a Steam Workshop URL/ID (downloads via SteamCMD) or import local `.zip` / `.zxsav` maps, and manage installed custom maps in one place.
* **Windows Recycle Bin Recovery:** Scans your current session's Recycle Bin to recover accidentally deleted saves.
* **Permanent In-Game Health Bars:** Optional setting that automatically holds your bound health-bar key (recommended: `F12` or `NumPad 1`) whenever *They Are Billions* is focused — surviving `Alt+Tab` and new games — and instantly releases it when you switch back to Windows.
* **Emergency Kill:** Instantly terminates `TheyAreBillions.exe` before a defeat overwrites your save.
* **Full Automation & System Tray:** Auto-detects **GOG** and **Steam** installations, optionally opens with the game, minimizes to the System Tray (custom zombie icon), and auto-closes after exiting the game.
* **Bilingual Interface (EN / FR):** English by default, switchable to French in **Settings** (saved automatically).
* **Built-in GitHub Auto-Updater:** Checks for new releases on startup (plus a clickable top-bar badge) and updates cleanly without touching your `config.json` or `_Backups_TAB`.

---

## Requirements

* **Windows 10 / 11**
* **Windows PowerShell 5.1** (built-in) or **PowerShell 7+**

---

## Installation & Usage

1. Download the latest `.zip` from the **[Releases](https://github.com/bcalvez29820-design/They-Are-Billions-Save-Manager/releases)** page.
2. Extract it into a dedicated folder **outside** your `Saves` folder (e.g., `Documents\My Games\They Are Billions\TAB Save Manager\`).
3. Double-click **`Lancer_TAB_SaveManager.vbs`** to launch silently (no PowerShell console window).
4. Open **Settings** to customize theme, language (**EN / FR**), game auto-launch, System Tray mode, and auto-updates.

> **Steam Tip:** Disable **Steam Cloud** in *They Are Billions* properties on Steam so it doesn't overwrite your restored local saves.

---

## Project Structure

| File | Description |
| :--- | :--- |
| `Lancer_TAB_SaveManager.vbs` | Silent launcher (hides the PowerShell console window on Windows 11). |
| `TAB_SaveManager.ps1` | Main WPF application (diagnostics, backups, custom maps, Recycle Bin, Tray, themes, updater). |
| `TAB_GameWatcher.ps1` | Lightweight background watcher that detects `TheyAreBillions.exe`. |
| `tab_zombie.ico` | Custom zombie icon for the window, taskbar, and System Tray. |
| `tab_theme_bg.png` | Subtle steampunk blueprint & gear background texture for the TAB theme. |

---

## License

MIT License — see `LICENSE` for details.
