<div align="center">

# 🐉 MHWildsSteamPresence

**Real-time Steam Friends Rich Status for Monster Hunter Wilds (REFramework)**  
*《怪物猎人：荒野》Steam 好友列表实时状态显示 Mod*

<p>
  <a href="https://github.com/Emptysky281/MHWildsSteamPresence/actions/workflows/build.yml">
    <img src="https://github.com/Emptysky281/MHWildsSteamPresence/actions/workflows/build.yml/badge.svg?branch=main" alt="Build Status">
  </a>
  <a href="https://github.com/Emptysky281/MHWildsSteamPresence/releases/latest">
    <img src="https://flat.badgen.net/github/release/Emptysky281/MHWildsSteamPresence?label=Release&color=blue" alt="Latest Release">
  </a>
  <a href="https://github.com/Emptysky281/MHWildsSteamPresence/releases">
    <img src="https://flat.badgen.net/github/assets-dl/Emptysky281/MHWildsSteamPresence?label=Downloads&color=green" alt="Downloads">
  </a>
  <img src="https://flat.badgen.net/static/Game/MH%20Wilds%20(2246340)/orange" alt="Monster Hunter Wilds">
  <img src="https://flat.badgen.net/static/Platform/Windows%20x64/0078D6" alt="Windows x64">
  <a href="https://www.nexusmods.com/monsterhunterwilds/mods/5791">
    <img src="https://flat.badgen.net/static/Nexus%20Mods/5791/da8e35" alt="Nexus Mods">
  </a>
  <a href="LICENSE">
    <img src="https://flat.badgen.net/static/License/MIT/green" alt="MIT License">
  </a>
</p>

<p>
  <a href="README.md">简体中文</a> • <b>English</b>
</p>

<p>
  <a href="#-preview">Preview</a> •
  <a href="#-features">Features</a> •
  <a href="#-installation">Installation</a> •
  <a href="#-configuration">Configuration</a> •
  <a href="#-changelog">Changelog</a> •
  <a href="#-build-from-source">Build from Source</a>
</p>

</div>

---

Let your Steam friends see exactly what you're doing in **Monster Hunter Wilds** in real time — **active quest title & quest type, target monster(s), live party size, equipped weapon, Grand Hub, locale exploration, base camp, training area, tent/activities, and open-world large monster combat**.

---

## ✨ Preview

```text
● Your Steam Name
  In-Game · MHWilds - Hunting Arkveld (4/4) · LS
```

| 🎮 In-Game Activity | 💬 Steam Friends Status |
| :--- | :--- |
| **Optional / Investigation Quest (with type prefix)** | `MHWilds - Optional: Roar of the Black Flame (2/4) · LS` |
| **Event Quest (prefix hidden by default)** | `MHWilds - Free from Solitude (1/4) · HH` |
| **Hunting Quest (`ReplaceQuestWithTarget=1`)** | `MHWilds - Hunting Arkveld (4/4) · CB` |
| **Open-World Large Monster Combat** | `MHWilds - Hunting Rey Dau (1/4) · Bow` |
| **Chilling in Grand Hub (`ST502`)** | `MHWilds - Chilling in Grand Hub · HH` |
| **Exploring a Locale** | `MHWilds - Exploring Windward Plains · GS` |
| **Training Area / Base Camp / Tent** | `MHWilds - Practicing in Training Area · IG` |
| **Title Screen / Character Select / Loading** | `Monster Hunter Wilds` |

> [!TIP]
> Steam caps `game_extra_info` at **63 UTF-8 bytes**. This mod safely truncates on UTF-8 character boundaries and displays a live byte counter (`XX / 63`) in the REFramework menu.

---

## 🌟 Features

- **Full Live Status Tracking**: Main / Optional / Investigation / Field Survey / Event (`STREAM_EVENTQUEST`) / Arena / Challenge / Side quests, target monsters, live party count (`players/maxPlayers`), main & secondary weapons, Grand Hub (`ST502`), all locales & base camps, Training Area, Tent, Fishing, Barrel Bowling, Dining, Poogie, and open-world large monster combat.
- **Native English & Chinese Editions (`v1.3.0`)**: Dedicated `MHWildsSteamPresence-EN.zip` and `MHWildsSteamPresence-ZH.zip` packages sharing the same core DLL/Lua, with a 1-click `English (EN)` / `Chinese (ZH)` switcher right in the in-game menu.
- **In-Game Visual Customizers**: Press `Insert` → `Script Generated UI` → `MHWilds Steam Presence` to customize display names for **ALL regions/locales**, **ALL large monsters**, **ALL 14 weapons**, and **ALL quest type prefixes** (leave any quest type blank to hide its prefix).
- **Preserves Steam Lobby Online/Joinable State**: Automatically preserves your Steam `lobby_steam_id` (`game_data_blob`), `game_flags`, `owner_id`, and native Steam Rich Presence (`ClearRichPresence=0` by default) so friends can search and join your lobby without interference.
- **Zero Extra Mod Dependencies**: Only requires [REFramework](https://github.com/praydog/REFramework) (no `_CatLib` or `reframework-d2d` needed).

---

## 📦 Installation

### Requirements
- Steam version of **Monster Hunter Wilds** (AppID `2246340`)
- [REFramework](https://github.com/praydog/REFramework) (`dinput8.dll` in your game root folder)

### Quick Install
1. Download **`MHWildsSteamPresence-EN.zip`** (or `MHWildsSteamPresence-ZH.zip` for Chinese) from [**GitHub Releases**](https://github.com/Emptysky281/MHWildsSteamPresence/releases/latest) or [**Nexus Mods**](https://www.nexusmods.com/monsterhunterwilds/mods/5791).
2. Extract the archive directly into your `MonsterHunterWilds` root directory (next to `MonsterHunterWilds.exe`):

```text
MonsterHunterWilds/
├── dinput8.dll
├── MonsterHunterWilds.exe
└── reframework/
    ├── autorun/
    │   └── MHWildsSteamPresence.lua
    ├── data/
    │   └── MHWildsSteamPresence/
    │       └── MHWildsSteamPresence.ini
    └── plugins/
        └── MHWildsSteamPresence.dll
```

3. Launch the game! Press `Insert` → `Script Generated UI` → `MHWilds Steam Presence` to preview and customize everything in-game.

---

## ⚙️ Configuration

Edit `reframework/data/MHWildsSteamPresence/MHWildsSteamPresence.ini` (UTF-8) — changes hot-reload in 1–2 seconds without restarting — or edit everything visually inside the REFramework menu.

| Key | Default (`EN`) | Description |
| :--- | :--- | :--- |
| `Language` | `en` | `en` (English) or `zh` (Simplified Chinese) |
| `Enabled` | `1` | `1` enabled, `0` restores default game title |
| `PollMs` | `500` | Polling interval in ms (`200..10000`) |
| `ClearRichPresence` | `0` | Keep `0` to preserve native Steam lobby/join Rich Presence |
| `InQuestFormat` | `MHWilds - {quest} ({players}/{maxPlayers})` | In-quest template |
| `ReplaceQuestWithTarget` | `0` | `1` replaces `{quest}` with `Hunting {targets}` |
| `ShowQuestType` | `0` | `1` prepends `{questType}: ` when non-empty |
| `ShowFieldCombat` | `1` | Show target monster during open-world boss combat |
| `FieldCombatFormat` | `MHWilds - Hunting {targets} ({players}/{maxPlayers})` | Open-world combat template |
| `ShowLocation` | `1` | Show Grand Hub / locale / base camp outside quests |
| `ShowActivity` | `1` | Show Tent / Fishing / Barrel Bowling / Dining / Poogie |
| `LocationFormat` | `MHWilds - {location}` | Outside-quest location template |
| `ShowWeapon` | `1` | Appends ` · {weapon}` automatically |
| `IdleText` | `Monster Hunter Wilds` | Title screen / loading text |

---

## 📝 Changelog

- **v1.3.0**: Added native English Edition (`MHWildsSteamPresence-EN.zip`) alongside Chinese Edition (`MHWildsSteamPresence-ZH.zip`), `Language=en/zh` config & 1-click in-game switcher, and Nexus Mods integration.
- **v1.2.1**: Preserved Steam `lobby_steam_id` (`game_data_blob`), `game_flags`, `owner_id`, and `client_os_type` in `CMsgClientGamesPlayed`; defaulted `ClearRichPresence=0` so Steam lobby search/join remains unaffected.
- **v1.2.0**: Type-safe multi-path quest title extraction (including streamed Event Quests), blank prefix support for quest types (Event Quest hidden by default), and unified INI path under `reframework/data/MHWildsSteamPresence/`.
- **v1.1.0**: Fixed Grand Hub (`ST502`) vs Training Area detection; added in-game visual custom editors for all regions, all large monsters, and all 14 weapons.
- **v1.0.0**: Initial open-source release.

---

## 🛠️ Build from Source

Requires Windows x64 and Visual Studio 2022/2026 (MSVC x64) or CMake 3.20+:

```powershell
# Builds DLL + read-only Steam IPC test tool + packages both EN & ZH release zips
.\scripts\build.ps1

# Read-only local Steam IPC verification (does not modify your Steam status)
.\build\test_steam_ipc.exe
```

---

<div align="center">

Open-sourced under the [MIT License](LICENSE). Stars ⭐, Issues, and PRs are welcome!

</div>
