# Installing & Uninstalling The Great War V2

> **Pre-release — Not Released Yet (v0.32 in development)**
>
> **The Great War V2 has not been publicly released yet.** There is no public Steam Workshop page or finished installer download yet, and the native add-on's public release activation mode is still in progress. This guide describes the planned player install, update, and clean-removal steps for today's v0.32 design and will be updated with final download links and checksums when v1.0 releases.

---

## Overview: Two Parts

When released, The Great War V2 consists of two parts:

1. **The Mod Package (`V2`, v0.32)** — installed via Steam Workshop (or extracted into the game's mods folder) and enabled in the in-game **Mod Manager**. This provides the campaigns, Enemy Commander AI, custom battlefields, campaign rules, skirmishes, and `Options → MODS` menu.
2. **The Optional Native Add-On (`TGWV2-Setup`)** — a small companion installer that places `version.dll` and `tgwv2_modules/` in your game folder. It enables Deep Front battlefield loading and trench carry-over, Held Ground sector rules, Colour Look, Battlefield Remains, and cross-restart settings persistence. Without the native add-on, skirmishes and basic campaign scripts still run, but Deep Front, Colour Look, Battlefield Remains, and saved settings across restarts are inactive.

> **Do not mix mods that conflict with `version.dll`, `SetupEmptyUI.lua`, `AIDefaultPersonalities.xml`, or campaign scripts.** See the [Compatibility section in README.md](README.md#mod-compatibility--conflicts).

---

## Prerequisites

- *The Great War: Western Front* on Steam (currently targeting Steam build **17044257**).
- **Single-player, new campaigns only.** Do not load an unmodded save or an older V2 preview save with the mod-mismatch override enabled.
- Windows 10/11 (64-bit) or Linux / Steam Deck (via Steam Proton).

---

## Installing (Windows)

1. **Enable the Mod Package:** Subscribe to **The Great War V2** on Steam Workshop (once published), launch the game, open **Mod Manager**, enable **The Great War V2**, and confirm.
2. **Verify Checksums (Unsigned Build Note):** Pre-release and unsigned community executables can trigger Windows SmartScreen or antivirus warnings. Once official releases are published, always verify the download against the published `SHA256SUMS` file before running `TGWV2-Setup.exe`.
3. **Install the Native Add-On:** Extract the installer archive and run:
   ```cmd
   TGWV2-Setup.exe install
   ```
   (Or run `TGWV2-Setup.exe` with no arguments for the interactive menu. If Steam has multiple libraries, pass `--game-dir "C:\Path\To\The Great War Western Front"`.)
4. **Check Status:** Confirm the target build matches and files are verified:
   ```cmd
   TGWV2-Setup.exe status
   ```
5. **Start a New Campaign:** Launch the game, start a **new 1916 or 1914 campaign** (Allies or Central Powers), and check **Options → MODS** to configure AI Cheats, Colour Look, and Battlefield Remains.

---

## Installing (Linux & Steam Deck / Proton)

1. **Enable the Mod Package** in the in-game **Mod Manager** (same as Windows).
2. **Install the Native Add-On:** From Desktop Mode, run the Linux wrapper script or binary:
   ```bash
   ./install-linux.sh install
   ```
   (Pass `--game-dir "/path/to/The Great War Western Front"` if your Steam library is not auto-detected.)
3. **Set the Required Proton Launch Option in Steam:**
   - Right-click *The Great War: Western Front* in Steam → **Properties** → **General** → **Launch Options**.
   - Enter exactly:
     ```text
     WINEDLLOVERRIDES="version=n,b" %command%
     ```
   - Without this launch option, Proton ignores the mod's `version.dll` proxy and native add-on features stay inactive.

---

## What Happens When the Game Updates

The native add-on verifies the exact game build before loading any hooks. If Steam updates *The Great War: Western Front* to a newer build:

- **No crash:** The native add-on detects the build mismatch and disarms itself cleanly so the game can still start.
- **Check status:** Run `TGWV2-Setup.exe status` (or `./tgwv2-setup-linux status`) to see if a build mismatch is reported.
- **Avoid overwriting your V2 campaign save** while the native add-on is dormant, as Deep Front battlefield state is inactive until a matching add-on update is installed.

---

## Uninstalling & Clean Restoration

### 1. Restore the Game Folder (Byte-for-Byte to Stock)

Run the installer's uninstall command:

- **Windows:** `TGWV2-Setup.exe uninstall`
- **Linux / Steam Deck:** `./tgwv2-setup-linux uninstall`

The uninstaller verifies the SHA-256 hash of every installed file, removes `version.dll` **first**, deletes all files in `tgwv2_modules/`, removes `TGWV2/tgwv2_install_journal.json`, and deletes empty folders it created. Your game install directory is restored byte-for-byte to stock. *(If a file was modified externally, the uninstaller stops safely; pass `--force` only if you want to remove modified V2 files anyway.)*

### 2. Clean Up Remaining User & Steam Files (Left Behind by Design)

Uninstalling the native add-on intentionally leaves user data and Steam settings untouched. To remove every trace of the mod, also clean up these items manually:

1. **Mod Manager & Steam Workshop:** Open the in-game **Mod Manager**, turn off **The Great War V2**, confirm, and unsubscribe on Steam Workshop (or delete the local `V2` folder from your mods directory).
2. **User Settings & Logs Folder:** Delete the V2 settings directory if you do not want to keep your saved preferences (`mod_settings.json`, `enabled_dlls.json`, `loader-report.txt`, and crash-stop files):
   - **Windows:** `%LOCALAPPDATA%\TGWV2`
   - **Linux / Steam Deck:** `~/.local/share/TGWV2` (inside your Proton prefix `AppData\Local\TGWV2` if run under Proton)
3. **Linux / Steam Deck Launch Option:** Remove `WINEDLLOVERRIDES="version=n,b" %command%` from Steam → **Properties → General → Launch Options**. *(Leaving it is harmless once `version.dll` is removed, as Proton falls back to its built-in `version.dll`.)*
4. **Campaign Saves:** Saves created while playing Great War V2 cannot be loaded cleanly in the unmodded game; start a new campaign after returning to stock.

---

## Credits & Licences

See [CREDITS.md](CREDITS.md), [LICENSE](LICENSE), [NOTICE.md](NOTICE.md), and [engine/graphics/THIRD_PARTY_NOTICES.md](engine/graphics/THIRD_PARTY_NOTICES.md).
